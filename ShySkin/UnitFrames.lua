-- The game's unit frames: player, target, focus, their targets, pet and party. Our panel replaces their art.
--
-- Only change textures and text here, never a frame. That keeps it safe in combat.
-- Blizzard sets the default art again in many places, so the Hook function follows each one. Its last three hooks run
-- every frame for a target's target: keep them cheap.
-- A unit's class and classification can be secret. Then the name, bar and dragon keep Blizzard's look.
--
-- Each frame is described by a "spec" (PlayerSpec and the ones after it).

local ADDON, ns = ...
local UI, Skin = Shy.UI, Shy.Skin
local C = Skin.colors

local CLASSES = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"   -- square class icons on one sheet
local CROP = 0.018      -- trims each icon's rim
local PLAIN = {}
local WOVEN = { tile = true }
local WELL = { 0, 0, 0, 0.55 }
local NO_INSET = { 0, 0, 0, 0 }
local BAND = { 1, 1, 1, 0.38 }          -- white, because Blizzard colors it
local TINY = 0.01                       -- size of a hidden portrait
local TALL = 11                         -- extra height for a second power bar (activeAlternatePowerBar)
local SPARE = 8                         -- how far our power bar mask overshoots an end it doesn't cut

local HEALTH = { yours = {}, theirs = {} }   -- reused by Health
local OFFLINE = { 0.50, 0.50, 0.52 }

-- Classification -> { label, color }. The label replaces Blizzard's dragon.
local RANK = Shy.Theme.CLASSIFICATION
local RANKS = {
	worldboss = { BOSS, RANK.worldboss },
	elite = { ELITE, RANK.elite },
	rare = { ITEM_QUALITY3_DESC, RANK.rare },
	rareelite = { ITEM_QUALITY3_DESC .. " " .. ELITE, RANK.rareelite },
}

local specs, list = {}, {}   -- unit frame -> its spec
local powers = {}            -- power bar -> its frame's spec
local clipped = {}           -- power bar fill -> our mask on it
local moved = {}             -- font string -> Blizzard's anchors
local movedPool = {}         -- font string -> its table in `moved`, kept after Clear for reuse
local classColors, powerColors = {}, {}
local hatch                  -- the fill art last used
local PT1, PT2 = {}, {}      -- reused by Pt
local GLOW_OPTS = { slice = Skin.GLOW_SLICE, blend = "ADD" }

local function Pt(t, a, b, c, d, e)
	t[1], t[2], t[3], t[4], t[5] = a, b, c, d, e
	return t
end

local function Add(s)
	specs[s.frame] = s
	list[#list + 1] = s
	if s.power then powers[s.power] = s end
	if s.box then s.well = { -1, -1, -1, -(s.powerHeight + 2) } end   -- one background for both bars
	return s
end

-- Returns the texture's atlas or nil. The second value is true when it's secret.
local function AtlasOf(texture)
	local atlas = texture:GetAtlas()
	if issecretvalue(atlas) then return nil, true end
	if atlas and atlas ~= "" then return atlas end
end

-- Nil when the unit isn't a player, or its class is secret.
local function ClassColor(unit)
	local isPlayer = UnitIsPlayer(unit)
	if issecretvalue(isPlayer) or not isPlayer then return end
	local class = UnitClassBase(unit)
	if not class or issecretvalue(class) then return end
	local color = classColors[class]
	if color == nil then
		local c = Shy.ClassColor(class)
		color = c and { c:GetRGB() } or false
		classColors[class] = color
	end
	return color or nil
end

-- Returns one of RANKS, nil for a normal unit, or false when the classification is secret.
local function RankOf(unit)
	local kind = UnitClassification(unit)
	if issecretvalue(kind) then return false end
	local boss = UnitIsBossMob(unit)
	if not issecretvalue(boss) and boss then return RANKS.worldboss end
	return RANKS[kind]
end

-- False when the region's anchors are secret: it couldn't be put back. In combat even their number can be.
local function CanPlace(region)
	local points = region:GetNumPoints()
	if not canaccessvalue(points) then return false end
	for i = 1, points do
		if not canaccessvalue(region:GetPoint(i)) then return false end
	end
	return canaccessvalue(region:GetSize())
end

local function Place(kit, region, ...)
	if not (region and CanPlace(region)) then return false end
	kit:Place(region, ...)
	return true
end

-- Moves text that sizes itself (a level). kit:Place would give it a fixed size when it's put back.
local function Move(fontString, ...)
	if not moved[fontString] then
		local n = fontString:GetNumPoints()
		if not canaccessvalue(n) then return end
		local points = movedPool[fontString]
		if not points then
			points = {}
			movedPool[fontString] = points
		end
		for i = 1, n do
			local a, b, c, d, e = fontString:GetPoint(i)
			if not canaccessvalue(a, b, c, d, e) then return end
			local pt = points[i]
			if not pt then
				pt = {}
				points[i] = pt
			end
			pt[1], pt[2], pt[3], pt[4], pt[5] = a, b, c, d, e
		end
		for i = n + 1, #points do points[i] = nil end
		moved[fontString] = points
	end
	fontString:ClearAllPoints()
	for i = 1, select("#", ...) do
		local p = select(i, ...)
		fontString:SetPoint(p[1], p[2], p[3], p[4], p[5])
	end
end

local function MakeBounds(owner)
	local t = owner:CreateTexture(nil, "BACKGROUND")
	t:SetColorTexture(0, 0, 0, 0)
	return t
end

-- Places the invisible region that the panel, glows and badges are anchored to.
local function Bound(m, kit, s)
	local bounds = ns.Own(kit, s.owner, "bounds", MakeBounds)
	local inset = m.opt.portraits and s.wide or s.slim
	local foot = inset[4]
	if s.frame.activeAlternatePowerBar then foot = foot - TALL end
	bounds:ClearAllPoints()
	bounds:SetPoint("TOPLEFT", s.owner, "TOPLEFT", inset[1], -inset[2])
	bounds:SetPoint("BOTTOMRIGHT", s.owner, "BOTTOMRIGHT", -inset[3], foot)
	s.bounds = bounds
end

local tileSpec
local function MakeTile(owner)
	local t = owner:CreateTexture(nil, "OVERLAY")
	t:SetTexture(Skin.FRAME)
	t:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
	t:SetPoint("TOPLEFT", tileSpec.portrait, "TOPLEFT", -tileSpec.tile, tileSpec.tile)
	t:SetPoint("BOTTOMRIGHT", tileSpec.portrait, "BOTTOMRIGHT", tileSpec.tile, -tileSpec.tile)
	return t
end

-- Draws the panel and the frame around the portrait. `color` is a rank's, or nil for the normal metal.
-- `looked`: only the theme changed. A look's panel follows that by itself, so it's skipped.
-- The kit keeps the options table and reads it again when the look changes, so don't share it.
local function Edge(m, kit, s, color, looked)
	local opts = s.plate
	if not opts then
		opts = { to = s.bounds, hud = true, inset = NO_INSET }
		if not s.flat then opts.panel, opts.brackets = true, s.big and UI.BRACKET_SIZE or false end
		s.plate = opts
	end
	if not s.flat then opts.border = color end
	if not (looked and not s.flat) then kit:Plate(s.owner, opts) end
	if not (s.tile and m.opt.portraits) then return end
	local tile = looked and s.tileTex
	if not tile then
		tileSpec = s
		tile = ns.Own(kit, s.owner, "tile", MakeTile)
		s.tileTex = tile
	end
	local c = color or C.metal
	tile:SetVertexColor(c[1], c[2], c[3])
end

-- Makes a round portrait square. A class icon portrait (atlas "classicon-<class>") becomes that class's square icon.
-- `fresh`: Blizzard has just drawn it again.
local function Square(s, fresh)
	local portrait = s.portrait
	local atlas, hidden = AtlasOf(portrait)
	if hidden then return end
	if atlas then
		local class = atlas:lower():match("^classicon%-(%a+)$")
		local at = class and CLASS_ICON_TCOORDS[class:upper()]
		if at then
			portrait:SetTexture(CLASSES)
			portrait:SetTexCoord(at[1] + CROP, at[2] - CROP, at[3] + CROP, at[4] - CROP)
			s.emblem = atlas
		end
		return
	end
	if s.emblem then
		if not fresh then return end   -- still our square icon
		portrait:SetTexCoord(0, 1, 0, 1)
		s.emblem = nil
	end
	-- With disablePortraitMask it's square already (the player frame).
	if s.frame.disablePortraitMask or not UnitExists(s.frame.unit) then return end
	SetPortraitTexture(portrait, s.frame.unit, true)
	s.squared = true
end

local function Face(m, kit, s)
	local portrait = s.portrait
	if not portrait then return end
	if not m.opt.portraits then
		-- Shrunk rather than faded, because Blizzard sets its alpha. The pet's bars are anchored to its portrait, so
		-- that one can only fade.
		if s.gone then
			Place(kit, portrait, TINY, TINY, Pt(PT1, "CENTER", s.owner, "TOPLEFT", s.gone[1], -s.gone[2]))
		else
			kit:Hide(portrait)
		end
		return
	end
	kit:Unmask(portrait, s.mask)
	if s.face then
		Place(kit, portrait, s.face[1], s.face[1], Pt(PT1, "CENTER", s.owner, "TOPLEFT", s.face[2], -s.face[3]))
	end
	Square(s)
end

-- Blizzard changes a bar's art now and then. The kit saves the current one each time, so it can put that back.
local function Fill(kit, bar)
	local fill = bar:GetStatusBarTexture()
	kit:Art(fill, Skin.HATCH, WOVEN)
	return fill
end

-- Your health bar uses the color you picked. Everyone else's is the game's green.
local function Health(own)
	local c = own and HEALTH.yours or HEALTH.theirs
	c[1], c[2], c[3] = Skin.HealthRGB(not own and "game" or nil)
	return c
end

local function ColorHealth(m, kit, s)
	if not s.box then return end   -- Blizzard colors a party pet's bar
	local unit = s.frame.unit
	local own = s.frame == PlayerFrame   -- UnitIsUnit can be secret
	local color = Health(own)
	local online = UnitIsConnected(unit)
	if not issecretvalue(online) and online == false then
		color = OFFLINE
	elseif m.opt.classHealth then
		color = ClassColor(unit) or color
	end
	kit:Tint(s.health:GetStatusBarTexture(), color, true)
end

-- Our fill in the power type's color. Blizzard's color is part of its art, so ours has to be set.
local function Power(kit, bar)
	local fill = Fill(kit, bar)
	local token = bar.powerToken
	if token == nil or issecretvalue(token) then return end
	local color = powerColors[token]
	if color == nil then
		local info = PowerBarColor[token]
		color = info and info.r and { info.r, info.g, info.b } or false
		powerColors[token] = color
	end
	-- Blizzard desaturates the bar while you're dead.
	local grey = fill:IsDesaturated()
	if not issecretvalue(grey) and grey then color = OFFLINE end
	if color then kit:Tint(fill, color, true) end
end

-- Cuts a power bar where the health bar ends. Blizzard's are longer (s.runs: at which end), which Blizzard's mask hid.
-- A mask's edge is soft, so ours overshoots an end that needs no cut.
local function Clip(s)
	if not s.runs then return end
	local fill = s.power:GetStatusBarTexture()
	if clipped[fill] then return end
	local mask = s.clip
	if not mask then
		local left, right = s.runs == "RIGHT" and -SPARE or 0, s.runs == "LEFT" and SPARE or 0
		if s.runs == "BOTH" then left, right = 0, 0 end
		mask = s.power:CreateMaskTexture()
		mask:SetTexture(Skin.BAR, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")   -- any fully opaque texture
		mask:SetPoint("TOPLEFT", s.box, "BOTTOMLEFT", left, 0)
		mask:SetPoint("BOTTOMRIGHT", s.box, "BOTTOMRIGHT", right, -(s.powerHeight + 4))
		s.clip = mask
	end
	fill:AddMaskTexture(mask)
	clipped[fill] = mask
end

-- The background behind both bars.
local function Well(kit, s)
	if not s.box then return end
	local opts = s.wellPlate
	if not opts then
		opts = { key = "well", inset = s.well, fill = WELL }
		s.wellPlate = opts
	end
	opts.border = C.edge
	kit:Plate(s.box, opts)
end

local function Bars(m, kit, s)
	kit:Unmask(Fill(kit, s.health), s.healthMask)
	ColorHealth(m, kit, s)
	Well(kit, s)
	if s.power then
		kit:Unmask(s.power:GetStatusBarTexture(), s.powerMask)
		Clip(s)
		Power(kit, s.power)
	end
	for _, fontString in ipairs(s.numbers) do ns.Number(kit, fontString) end
end

local function LabelFont()
	return UI.TitleFont(UI.TYPE.small, "OUTLINE")
end

local function ColorName(kit, s)
	if not s.plain then return end
	kit:Text(s.name, s.mine and C.text or (s.classy and ClassColor(s.frame.unit)) or s.plain)
end

local function Name(kit, s)
	local name = s.name
	if not name then return end
	local r, g, b = name:GetTextColor()
	if not canaccessvalue(r, g, b) then
		s.plain = nil
		return
	end
	local plain = s.plain
	if not plain then
		plain = {}
		s.plain = plain
	end
	plain[1], plain[2], plain[3] = r, g, b
	-- Must come before the font, which also sets a color: the kit saves the current color.
	kit:Text(name, plain)
	kit:FontObject(name, UI.NameFont(s.nameSize, "OUTLINE"))
	ColorName(kit, s)
end

-- Places the name row above the bars. A target's sits on Blizzard's reaction-colored band, with the level at the right.
local function Row(kit, s)
	local level, band = s.level, s.band
	if not band then
		if level then Move(level, Pt(PT1, "BOTTOMRIGHT", s.box, "TOPRIGHT", -2, 3)) end
		-- A target's target has its name anchored to the portrait, which has moved.
		if s.nameAt then Place(kit, s.name, nil, nil, Pt(PT1, "TOPLEFT", s.owner, "TOPLEFT", s.nameAt[1], -s.nameAt[2])) end
		return
	end
	kit:Art(band, BAND, PLAIN)
	-- The name is anchored to the band, so both move or neither.
	s.rowed = CanPlace(s.name) and Place(kit, band, nil, 14,
		Pt(PT1, "BOTTOMLEFT", s.box, "TOPLEFT", 0, 1), Pt(PT2, "BOTTOMRIGHT", s.box, "TOPRIGHT", 0, 1))
	Move(level, Pt(PT1, "RIGHT", band, "RIGHT", -4, 0))
	Place(kit, s.skull, nil, nil, Pt(PT1, "RIGHT", band, "RIGHT", -4, 0))
end

local function MakeRank(owner)
	return UI.Words(owner, LabelFont())
end

-- Labels a boss, elite or rare, and colors the panel to match.
local function Mark(m, kit, s)
	local rank = RankOf(s.frame.unit)
	-- The dragon stays when the classification is secret.
	kit:Fade(s.dragon, rank == false and 1 or 0)
	Edge(m, kit, s, rank and rank[2] or nil)
	-- The game shows a skull when the level is too high to tell.
	local right = s.level
	local numbered = right:IsShown()
	if not issecretvalue(numbered) and not numbered then right = s.skull end
	if rank then
		local label = ns.Own(kit, s.labelOn, "rank", MakeRank)
		label:ClearAllPoints()
		label:SetPoint("RIGHT", right, "LEFT", -4, 0)
		label:SetText(rank[1])
		label:SetTextColor(rank[2][1], rank[2][2], rank[2][3])
		s.label, right = label, label
	elseif s.label then
		s.label:Hide()
	end
	if s.rowed then
		Place(kit, s.name, nil, 12, Pt(PT1, "LEFT", s.band, "LEFT", 4, 0), Pt(PT2, "RIGHT", right, "LEFT", -4, 0))
	end
end

-- Only changes the art and anchors. Blizzard still shows, colors and pulses it. `out`: how far it reaches past `around`.
local function Glow(kit, texture, around, out)
	if not texture then return end
	GLOW_OPTS.fit, GLOW_OPTS.x, GLOW_OPTS.y = around, -out, -out
	kit:Art(texture, Skin.GLOW, GLOW_OPTS)
end

local function Glows(m, kit, s)
	Glow(kit, s.flash, s.bounds, s.big and 3 or 2)
	if s.tile and m.opt.portraits then
		Glow(kit, s.status, s.portrait, s.tile)
	else
		Glow(kit, s.status, s.bounds, -1)
	end
end

-- For when a frame changes kind (vehicle, elite) and Blizzard puts its health fill and glows back.
local function Refit(m, kit, s)
	Bound(m, kit, s)
	Fill(kit, s.health)
	Glows(m, kit, s)
	if s.dragon then Mark(m, kit, s) end
end

local function Dress(m, kit, s)
	for _, region in ipairs(s.hide) do kit:Hide(region) end
	Bound(m, kit, s)
	Face(m, kit, s)
	Bars(m, kit, s)
	Name(kit, s)
	Row(kit, s)
	Glows(m, kit, s)
	Place(kit, s.pvp, nil, nil, Pt(PT1, "CENTER", s.bounds, s.pvpSide, 0, 0))
	Place(kit, s.attack, nil, nil, Pt(PT1, "CENTER", s.bounds, "BOTTOMLEFT", 3, 3))
	if s.dragon then Mark(m, kit, s) else Edge(m, kit, s) end
end

-- The specs. Most fields are Blizzard's regions. The rest:
--   owner         the frame our art is drawn on
--   wide, slim    the panel's insets { left, top, right, bottom }, with and without a portrait
--   face          the portrait's size, then its center's x and y from the top left
--   gone          where a hidden portrait goes, as x and y (icons anchored to it follow)
--   tile          how far the portrait's frame reaches past it
--   box           the frame the bars' background is drawn on
--   big, flat     the panel has corner brackets, or no beveled edge
--   mine, classy  the name in our text color, or in the unit's class color
--   runs          see Clip
-- The measures come from Blizzard_UnitFrame's XML and its Camelot overrides.

local function PlayerSpec()
	local f = PlayerFrame
	local art, main = f.PlayerFrameContainer, f.PlayerFrameContent.PlayerFrameContentMain
	local context = f.PlayerFrameContent.PlayerFrameContentContextual
	local box, power = main.HealthBarsContainer, main.ManaBarArea.ManaBar
	Add({
		frame = f, owner = art, big = true,
		wide = { 32, 21, 18, 25 }, slim = { 80, 21, 18, 25 },
		hide = { art.FrameTexture, art.VehicleFrameTexture, art.AlternatePowerFrameTexture,
			main.LevelBackgroundCircle, context.PlayerPortraitCornerIcon },
		portrait = art.PlayerPortrait, mask = art.PlayerPortraitMask, face = { 42, 59, 48 }, gone = { 54, 49 }, tile = 2,
		name = PlayerName, nameSize = 12, mine = true, level = PlayerLevelText,
		box = box, health = box.HealthBar, healthMask = box.HealthBarMask,
		power = power, powerMask = power.ManaBarMask, powerHeight = 10,
		numbers = { box.HealthBarText, box.LeftText, box.RightText,
			power.ManaBarText, power.LeftText, power.RightText, PlayerLevelText },
		flash = art.FrameFlash, status = main.StatusTexture,
		pvp = main.PvpBackgroundIcon, pvpSide = "LEFT", attack = context.AttackIcon,
	})
end

-- The target's and the focus's.
local function TargetSpec(f)
	local art, main = f.TargetFrameContainer, f.TargetFrameContent.TargetFrameContentMain
	local context = f.TargetFrameContent.TargetFrameContentContextual
	local box, power = main.HealthBarsContainer, main.ManaBar
	Add({
		frame = f, owner = art, big = true,
		wide = { 18, 21, 30, 25 }, slim = { 18, 21, 78, 25 },
		hide = { art.FrameTexture, main.LevelBackgroundCircle },
		portrait = art.Portrait, mask = art.PortraitMask, face = { 42, 175, 48 }, gone = { 154, 21 }, tile = 2,
		name = main.Name, nameSize = 12, classy = true,
		level = main.LevelText, skull = context.HighLevelTexture, band = main.ReputationColor, labelOn = main,
		box = box, health = box.HealthBar, healthMask = box.HealthBarMask,
		power = power, powerMask = power.ManaBarMask, powerHeight = 10, runs = "RIGHT",
		numbers = { box.HealthBarText, box.LeftText, box.RightText,
			power.ManaBarText, power.LeftText, power.RightText, main.LevelText },
		flash = art.Flash, dragon = art.BossPortraitFrameTexture,
		pvp = context.PvpBackgroundIcon, pvpSide = "RIGHT",
	})
end

local function TargetOfTargetSpec(f)
	Add({
		frame = f, owner = f,
		wide = { 6, 1, 1, 9 }, slim = { 39, 1, 1, 9 },
		hide = { f.FrameTexture },
		portrait = f.Portrait, mask = f.PortraitMask, face = { 27, 25.5, 20.5 }, gone = { 39, 20 }, tile = 2,
		name = f.Name, nameSize = 10, classy = true, nameAt = { 44, 5 },
		box = f.HealthBar, health = f.HealthBar, healthMask = f.HealthBar.HealthBarMask,
		power = f.ManaBar, powerMask = f.ManaBar.ManaBarMask, powerHeight = 7, runs = "BOTH",
		numbers = {},
	})
end

-- The name and bars are anchored to the portrait, so it keeps Blizzard's place and size.
local function PetSpec()
	Add({
		frame = PetFrame, owner = PetFrame,
		wide = { 1, 1, 1, 3 }, slim = { 39, 1, 1, 9 },
		hide = { PetFrameTexture },
		portrait = PetFrame.Portrait, mask = PetFrame.PortraitMask, tile = 0,
		name = PetName, nameSize = 10,
		box = PetFrameHealthBar, health = PetFrameHealthBar, healthMask = PetFrameHealthBarMask,
		power = PetFrameManaBar, powerMask = PetFrameManaBarMask, powerHeight = 7, runs = "BOTH",
		numbers = { PetFrameHealthBarText, PetFrameHealthBarTextLeft, PetFrameHealthBarTextRight,
			PetFrameManaBarText, PetFrameManaBarTextLeft, PetFrameManaBarTextRight },
		flash = PetFrameFlash, status = PetAttackModeTexture,
	})
end

-- The ready check is anchored to the portrait's center, so keep that close to Blizzard's.
local function PartySpec(m, f)
	local box, power, pet = f.HealthBarContainer, f.ManaBar, f.PetFrame
	local s = Add({
		frame = f, owner = f,
		wide = { 6, 2, 0, 11 }, slim = { 40, 2, 0, 11 },
		hide = { f.Texture, f.VehicleTexture },
		portrait = f.Portrait, mask = f.PortraitMask, face = { 28, 26, 22 }, gone = { 25.5, 24.5 }, tile = 2,
		name = f.Name, nameSize = 10, classy = true,
		box = box, health = box.HealthBar, healthMask = box.HealthBarMask,
		power = power, powerMask = power.ManaBarMask, powerHeight = 7, runs = "LEFT",
		numbers = { box.CenterText, box.LeftText, box.RightText, power.CenterText, power.LeftText, power.RightText },
		flash = f.Flash, status = f.PartyMemberOverlay.Status,
	})
	-- Its pet, too small for a beveled edge or a frame around the portrait.
	Add({
		frame = pet, owner = pet, flat = true,
		wide = { 1, 1, 5, 0 }, slim = { 19, 6, 5, 6 },
		hide = { pet.Texture },
		portrait = pet.Portrait, mask = pet.PortraitMask,
		health = pet.HealthBar, numbers = {},
		flash = pet.Flash,
	})
	for _, method in ipairs({ "ToPlayerArt", "ToVehicleArt", "ToCharacterStyleArt" }) do
		hooksecurefunc(f, method, function()
			if m.on then Refit(m, m.kit, s) end
		end)
	end
end

ns.Module({
	id = "units",
	title = "Unit frames",
	desc = "The game's unit frames get dark panels, square portraits and class-colored names.",
	group = "screen",
	made = true,
	keepsGameArt = true,   -- off in a look that keeps the game's art
	fills = true,
	words = "player target focus pet party",
	shown = function() return ns.Theirs(PlayerFrame, PetFrame, TargetFrame, FocusFrame, PartyFrame) end,
	options = {
		{ key = "portraits", label = "Portraits", default = true,
			desc = "Each frame shows its portrait. With this off, you get a slim frame with the name and bars." },
		{ key = "classHealth", label = "Class-colored health", default = false,
			desc = "Players' health bars take their class color, yours too. NPCs stay green." },
	},

	Hook = function(m)
		PlayerSpec()
		PetSpec()
		Shy:On("SHY_HEALTH", function()
			local s = specs[PlayerFrame]
			if m.on and s then ColorHealth(m, m.kit, s) end
		end)
		for _, f in ipairs({ TargetFrame, FocusFrame }) do
			TargetSpec(f)
			TargetOfTargetSpec(f.totFrame)
			hooksecurefunc(f, "CheckClassification", function(self)
				if m.on then Refit(m, m.kit, specs[self]) end
			end)
		end
		for f in PartyFrame.PartyMemberFramePool:EnumerateActive() do PartySpec(m, f) end
		-- Party frames are pooled and set up again each time the party frame shows.
		hooksecurefunc(PartyFrame, "InitializePartyMemberFrames", function(self)
			for f in self.PartyMemberFramePool:EnumerateActive() do
				if not specs[f] then PartySpec(m, f) end
				if m.on then
					Dress(m, m.kit, specs[f])
					Dress(m, m.kit, specs[f.PetFrame])
				end
			end
		end)

		local function PlayerArt()
			if m.on then Refit(m, m.kit, specs[PlayerFrame]) end
		end
		hooksecurefunc("PlayerFrame_ToPlayerArt", PlayerArt)
		hooksecurefunc("PlayerFrame_ToVehicleArt", PlayerArt)

		-- Every frame for a target's target.
		hooksecurefunc("UnitFrame_Update", function(frame)
			local s = m.on and specs[frame]
			if not s then return end
			ColorName(m.kit, s)
			ColorHealth(m, m.kit, s)
		end)
		hooksecurefunc("UnitFramePortrait_Update", function(frame)
			local s = m.on and specs[frame]
			if s and s.portrait and m.opt.portraits then Square(s, true) end
		end)
		hooksecurefunc("UnitFrameManaBar_UpdateType", function(bar)
			if m.on and bar and powers[bar] then Power(m.kit, bar) end
		end)
	end,

	Paint = function(m, kit)
		hatch = Skin.HATCH
		for _, s in ipairs(list) do Dress(m, kit, s) end
	end,

	-- Panels follow a new theme by themselves, so only colors are set here, and fills when their art changed.
	Recolor = function(m, kit)
		local refill = Skin.HATCH ~= hatch
		hatch = Skin.HATCH
		for _, s in ipairs(list) do
			local rank = s.dragon and RankOf(s.frame.unit)
			Edge(m, kit, s, rank and rank[2] or nil, true)
			if refill then
				Fill(kit, s.health)
				if s.power then Power(kit, s.power) end
			end
			if s.frame == PlayerFrame then ColorHealth(m, kit, s) end
			Well(kit, s)
			if s.mine then ColorName(kit, s) end
		end
	end,

	-- Our masks, the moved levels and the square portraits. The kit doesn't undo those.
	Clear = function(m)
		for fill, mask in pairs(clipped) do
			fill:RemoveMaskTexture(mask)
			clipped[fill] = nil
		end
		for fontString, points in pairs(moved) do
			fontString:ClearAllPoints()
			for _, p in ipairs(points) do fontString:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
			moved[fontString] = nil
		end
		for _, s in ipairs(list) do
			if s.emblem then
				s.portrait:SetAtlas(s.emblem)
				s.emblem = nil
			elseif s.squared and not m.on and UnitExists(s.frame.unit) and not AtlasOf(s.portrait) then
				SetPortraitTexture(s.portrait, s.frame.unit)   -- round again
			end
			s.squared = nil
		end
	end,
})
