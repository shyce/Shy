-- A plate: everything drawn on one unit frame. The secure unit buttons and the options preview each carry one.
-- It never touches the host frame's position, size or visibility, so it is safe on a secure button in combat.
-- Nothing is measured: positions come from Layout.lua, and texts truncate through their anchors.
-- With secret values: combo blades are lit through a curve (no flash or gleam), and the mana spark is hidden.
-- P.LEVELS: the frame levels of a plate's pieces over its host frame, for whoever stands something among them.

local ADDON, ns = ...
local L, Texts, Units = ns.Layout, ns.Texts, ns.Units
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local Secret = Units.Secret

local P = {}
ns.Plate = P

local Plate = {}
Plate.__index = Plate

local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local LEADER_ICON = "Interface\\GroupFrame\\UI-Group-LeaderIcon"
-- Not referenced by Blizzard's code on this client; unverified in game.
local LOOTER_ICON = "Interface\\GroupFrame\\UI-Group-MasterLooter"
local SPEAKER, SPEAKING = "Interface\\Common\\VoiceChat-Speaker", "Interface\\Common\\VoiceChat-On"

local READY_LINGER = 8.5   -- seconds the marks stay after a ready check ends
local FLASH = 0.7          -- one pulse of the voice mark
local GLOW = 0.55          -- strength of a lit combo blade's glow
local GAIN = 0.35          -- seconds a blade flashes when its combo point arrives
local GLEAM = 2.4          -- seconds between gleams at full combo points
local POLL = 0.25          -- seconds between updates of a unit with no events (target's target)

local EMBER = { 0.96, 0.40, 0.22 }    -- edge color round a party member an enemy is on
-- A shield's bar: the game's own shield art (its nameplates' and raid frames'), a pale fill under slanted
-- stripes that tile every `tile` units.
local SHIELD = { fill = "Interface\\RaidFrame\\Shield-Fill", stripes = "Interface\\RaidFrame\\Shield-Overlay",
	tile = 20, alpha = 0.9, stripe = 0.85 }
-- A plate's pieces by frame level over the host frame, bottom to top: the bars; a heal on its way and healing
-- over time past the health's end; your own heal there, and a shield's fill over the health; the fold (healing
-- to come that has no room past the end, back over the health and a shield); a shield's stripes, and damage
-- to come on an enemy; the marks; the words.
local LEVELS = { heal = 2, own = 3, shield = 3, fold = 4, stripes = 5, doom = 5, stop = 5, marks = 6, texts = 7 }
P.LEVELS = LEVELS
-- Your own heal on its way: what lands past the health's end, what would be wasted back over it. The bar's end
-- lights gold once more than `half` of it would be wasted: a light `width` long, ending in a `line`.
local OWN = { lands = 0.9, wasted = 0.85 }
local STOP = { half = 0.5, width = 12, line = 3, glow = 0.6 }
local SOLID = "Interface\\Buttons\\WHITE8X8"

-- Fonts: both are font families (UI.NameFont), so every alphabet renders.

-- A name in the plates' own face; in a look that letters our words its way (UI.LookLetters: the game's), in its face
-- at the game's smaller size, as its frames letter theirs.
local GAME_NAME = 0.78   -- the game's name size to ours
-- How many points larger names and numbers are drawn than their layout says: Name size (or Theme.NameBoost),
-- Number size, and Number outline. Worked out when any changes (P.Reboost), not for each string.
local OUTLINE_FLAGS = { outline = "OUTLINE", shadow = "", thick = "THICKOUTLINE" }
local boost, numBoost, numFlags
function P.Reboost()
	local db = ns.T.db
	local own = db.nameSize
	local was, wasNum, wasFlags = boost, numBoost, numFlags
	if type(own) == "number" then
		boost = own
	else
		boost = Shy.Theme.NameBoost and Shy.Theme.NameBoost() or 0
	end
	numBoost = type(db.numberSize) == "number" and db.numberSize or 0
	numFlags = OUTLINE_FLAGS[db.numberOutline] or "OUTLINE"
	return boost ~= was or numBoost ~= wasNum or numFlags ~= wasFlags
end
function P.NameBoost()
	if boost == nil then P.Reboost() end
	return boost
end
function P.NumberBoost()
	if numBoost == nil then P.Reboost() end
	return numBoost
end
function P.NumberFlags()
	if numFlags == nil then P.Reboost() end
	return numFlags
end

-- `band`: a name in its band over the bars, at the game's small size. The plates' face is a titling face that
-- reads only large, so there it is the family's name face. `cap`: the largest size a tight cell's numbers take.
local function Font(kind, size, exact, cap)
	if kind == "name" or kind == "band" then
		size = size + P.NameBoost()
		local letters = UI.LookLetters()
		if letters then
			if not exact then size = math.floor(size * GAME_NAME + 0.5) end
			return UI.NameFont(size, "OUTLINE", { roman = letters.file, russian = Shy.FONT_ROUNDED }, "plateGame")
		end
		if kind == "band" then return UI.NameFont(size, "OUTLINE") end
		return UI.NameFont(size, "OUTLINE", { roman = L.NAME_FONT, russian = Shy.FONT_ROUNDED }, "plate")
	end
	local numSize = math.max(6, size + P.NumberBoost())
	if cap and numSize > cap then numSize = cap end
	return UI.NameFont(numSize, P.NumberFlags())
end

local function NewText(parent, def, cap)
	local fs = UI.Words(parent, Font(def.font, def.size, nil, cap), nil, { world = true, justify = "CENTER" })
	fs:SetNonSpaceWrap(false)
	return fs
end

-- Words are placed by their ink, not by their string's box. The box also holds the outline's room and the room under
-- the line, so a string centred by its box shows its letters off the middle. A number goes by its figures and a
-- name by its capitals (Theme.InkIn).
--   LEAST: the smallest size a word is lettered at. EDGE: an outline's width in screen pixels, by its flags.
local Ink = { LEAST = 6, EDGE = { OUTLINE = 1, THICKOUTLINE = 2 } }

-- The file a kind of word is lettered in (as Font picks it).
function Ink.File(kind)
	if kind == "name" or kind == "band" then
		local letters = UI.LookLetters()
		if letters and letters.file then return letters.file end
		return kind == "band" and Shy.FONT_ROUNDED or L.NAME_FONT
	end
	return Shy.FONT_ROUNDED
end

-- Theme.InkIn's answers, kept by file, flags, scale and size (capitals under the size's negative): a frame laid again
-- as it stands asks for nothing and makes nothing.
Ink.kept = {}
function Ink.Of(file, size, flags, scale, capitals)
	if type(scale) ~= "number" or Secret(scale) then return Theme.InkIn(file, size, flags, nil, capitals) end
	scale = math.floor(scale * 1000 + 0.5) / 1000
	local by = Ink.kept
	for i = 1, 3 do
		local key = i == 1 and file or i == 2 and flags or scale
		local nextBy = by[key]
		if not nextBy then
			nextBy = {}
			by[key] = nextBy
		end
		by = nextBy
	end
	local slot = capitals and -size or size
	local m = by[slot]
	if not m then
		m = { Theme.InkIn(file, size, flags, scale, capitals) }
		by[slot] = m
	end
	return m[1], m[2], m[3], m[4]
end

-- The largest size up to `want` whose ink and outline are no taller than `room`. `tall` is the ink's height at
-- `want`. Counted in whole screen pixels where `per` is known. Never under Ink.LEAST.
-- -> the size, and whether it fits (false: the smallest size, which is still too tall with its outline).
function Ink.Fit(want, tall, flags, room, per)
	if tall <= 0 then return want, true end
	local edge, each = Ink.EDGE[flags] or 0, tall / want
	for size = want, Ink.LEAST, -1 do
		if per then
			if UI.Pixels(each * size, per) + 2 * edge <= UI.Pixels(room, per) then return size, true end
		elseif each * size + 2 * edge <= room then
			return size, true
		end
	end
	return math.min(want, Ink.LEAST), false
end

-- The middle of a line's ink, `middle` under the frame's top, moved so the ink's top is on a whole pixel. An odd
-- pixel of room goes under the ink. `from`: how far under the pixel grid's origin the frame's top is.
function Ink.Snap(middle, from, tall, per)
	if not per or tall <= 0 then return middle end
	local ink = UI.Pixels(tall, per, 1)
	local top = math.ceil((from + middle) * per - ink / 2 - 0.5 - 1e-4)
	return (top + ink / 2) / per - from
end

-- How far over a bar's middle a line is pinned so its ink is on the middle of the bar's window, `lift` over it.
-- `rect`: the bar's, with `show` where the game's art leaves less of it. under, tall: Theme.InkIn's.
function Ink.Rise(rect, from, lift, under, tall, per)
	local show = rect.show
	local top, foot = show and show[2] or 0, show and show[4] or 0
	local middle = Ink.Snap(rect[2] + top + (rect[4] - top - foot) / 2 - lift, from, tall, per)
	return rect[2] + rect[4] / 2 - middle + under
end

-- How far in from a bar's left and right ends a line is pinned so its ink stops L.TEXT_INSET inside the bar's window,
-- and `clearL`, `clearR` more at an end a ring covers. lead, trail: Theme.InkIn's.
function Ink.Ends(rect, clearL, clearR, lead, trail, per)
	local show = rect.show
	local inset = UI.Px(L.TEXT_INSET, per)
	return inset + (show and show[1] or 0) + clearL - lead, inset + (show and show[3] or 0) + clearR - trail
end

-- Bars

local function NewBar(owner)
	local bar = CreateFrame("StatusBar", nil, owner)
	Shy.Skin.HatchBar(bar)
	bar.fill = bar:GetStatusBarTexture()
	bar.trough = bar:CreateTexture(nil, "BACKGROUND")
	bar.trough:SetAllPoints()
	Shy.Skin.Hatch(bar.trough)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	return bar
end

-- value and max can be secret: they go straight to the bar, which does the division.
-- `glide`: the fill eases to the value instead of jumping (the game's own easing; it takes secrets too).
local function Fill(bar, value, max, glide)
	if not Secret(max) and max == 0 then
		bar:SetMinMaxValues(0, 1)
		bar:SetValue(0)
	else
		bar:SetMinMaxValues(0, max)
		if glide then
			bar:SetValue(value, Enum.StatusBarInterpolation.ExponentialEaseOut)
		else
			bar:SetValue(value)
		end
	end
end

-- The same for a bar nothing else writes (health, power): plain numbers it already shows are not told again.
local function Tell(bar, value, max, glide)
	if value ~= nil and not Secret(value, max) then
		if bar.shyValue == value and bar.shyMax == max then return end
		bar.shyValue, bar.shyMax = value, max
	else
		bar.shyValue = nil
	end
	Fill(bar, value, max, glide)
end

-- A bar's color, told only when it is another. A new fill forgets it (Plate:FillWith, Plate:DressFill).
local function Hue(bar, r, g, b)
	if bar.shyR == r and bar.shyG == g and bar.shyB == b then return end
	bar.shyR, bar.shyG, bar.shyB = r, g, b
	bar:SetStatusBarColor(r, g, b)
end

-- The game's power fill by its frame's art and the power's kind (its PowerBarColor's), its mana's where it has none
-- of its own. Worked out once a pair: the frames know five arts and a handful of powers.
local powerFills = {}
local function PowerFill(name, token)
	local byArt = powerFills[name]
	if not byArt then
		byArt = {}
		powerFills[name] = byArt
	end
	local atlas = byArt[token]
	if atlas then return atlas end
	local info = PowerBarColor[token]
	local kind = info and info.atlasElementName
	atlas = kind and L.GAME_FILL:format(name, kind)
	if not (atlas and L.AtlasSize(atlas)) then atlas = L.GAME_FILL:format(name, "Mana") end
	byArt[token] = atlas
	return atlas
end

-- A region's point and its size, told only when they are others: what it was last given is kept on it, so a frame
-- laid again as it stands tells the game nothing. `Hung`: the region hangs another way from now on (by other points):
-- the points it had are let go.
local function Pin(region, point, to, toPoint, x, y)
	local pins = region.shyPins
	if not pins then
		pins = {}
		region.shyPins = pins
	end
	local pin = pins[point]
	if not pin then
		pin = {}
		pins[point] = pin
	elseif pin[1] == to and pin[2] == toPoint and pin[3] == x and pin[4] == y then
		return
	end
	pin[1], pin[2], pin[3], pin[4] = to, toPoint, x, y
	region:SetPoint(point, to, toPoint, x, y)
end

local function Hung(region, way)
	if region.shyWay == way then return end
	region.shyWay = way
	region:ClearAllPoints()
	local pins = region.shyPins
	if pins then
		for _, pin in pairs(pins) do pin[1] = nil end
	end
end

local function Sized(region, width, height)
	if region.shyW == width and region.shyH == height then return end
	region.shyW, region.shyH = width, height
	region:SetSize(width, height)
end

-- A plate listens only while its frame is on screen (Plate:Wake, Plate:Sleep): a hidden frame's unit says nothing
-- to anyone. What the game says of your group and target is heard once, by one listener (Plate.World), and handed
-- to the plates awake.
local plates = {}   -- every plate and sliver, in the order made
local Heard = Shy.Clocked("frames: a unit's events", function(events, event, ...)
	events.plate:OnEvent(event, ...)
end)

-- Building

local playerClass

function P.Create(owner, kind)
	local self = setmetatable({ owner = owner, kind = kind, memory = {}, present = {}, marks = {} }, Plate)
	owner.shyPlate = self
	local layout = L.Of(kind)
	self.layout, self.width = layout, (L.Size(kind))
	playerClass = playerClass or UnitClassBase("player")

	-- The housing, on a frame of its own over the host's rect (under the bars), so a portrait like the game's can
	-- stand it back behind its circle (Portrait.lua). No accent line along its top: the look's own border is the
	-- frame. Every unit's wears the look's mini make, its thin companion, as a nameplate does: a window's frame would
	-- leave the bars no room.
	local house = CreateFrame("Frame", nil, owner)
	house:SetAllPoints()
	house:SetFrameLevel(owner:GetFrameLevel())
	self.house = house
	UI.Panel(house, { brackets = false, line = false, hud = true, mini = true })

	local shapes = { L.Of(kind) }
	self.bars = {}
	for _, shape in ipairs(shapes) do
		for _, bar in ipairs(shape.bars) do
			if not self.bars[bar.id] and (bar.id ~= "druid" or (kind == "player" and playerClass == "DRUID")) then
				self.bars[bar.id] = NewBar(owner)
			end
		end
	end
	local health, power = self.bars.health, self.bars.power
	-- Health takes its unit's color (UpdateTone), told outside the theme.
	local track = UI.colors.track
	health.trough:SetVertexColor(track[1], track[2], track[3], 0.9)
	self:BuildChip()
	if power and layout.powerLine then
		-- A line in its kind's color (UpdatePower).
		UI.Tint(power.trough, UI.colors.track, 0.9)
	elseif power then
		UI.Tint(power.fill, Theme.Accent)
		UI.Tint(power.trough, UI.colors.fill, 0.7)
	end
	if self.bars.druid then
		local r, g, b = Units.ManaColor()
		self.bars.druid.fill:SetVertexColor(r, g, b)
		self.bars.druid.trough:SetVertexColor(r * 0.3, g * 0.3, b * 0.3, 0.8)
	end
	health:SetClipsChildren(true)   -- an incoming heal stops at the bar's end
	local level = owner:GetFrameLevel()

	-- The fold: a window that is the health's own fill, for the twins of the bars of healing to come (NewHeal).
	local fold = CreateFrame("Frame", nil, health)
	fold:SetAllPoints(health.fill)
	fold:SetClipsChildren(true)
	fold:SetFrameLevel(level + LEVELS.fold)
	self.fold = fold

	-- Incoming heals: others' in pale mint, then your own, each starting where the last ends.
	self.heals = {}
	for i = 1, 2 do self.heals[i] = self:NewHeal() end
	local others, mine = self.heals[1], self.heals[2]
	self:ToneHeal(others, 0.40, 1.00, 0.78, 0.40)
	mine:SetFrameLevel(level + LEVELS.own)
	mine.stops = true
	self:ToneOwn()

	-- A shield (what will be absorbed before any health is lost: a Power Word: Shield, a ward): on the end of
	-- the health they have, wherever that is: its far edge is the fill's own, and it reaches back over the fill
	-- as far as the shield is of the unit's whole health, drawing in toward the fill's end as the shield is
	-- spent and going with that end as health comes and goes: at half health it ends where the life ends, never
	-- at the bar's far end, off in the missing part. In the game's
	-- own shield art, the pale fill and the slanted stripes its nameplates and raid frames wear, so it reads as
	-- a shield at once and as nothing else on the bar (a pale line along the top reads as trim, a golden bar as
	-- more health). Over the fill rather than past it, as the heals
	-- are: a shield is mostly worn at full health, where past the fill there is no room. The game may keep
	-- both numbers: the bar takes the shield unread and hangs from the fill's corners, which nothing reads; a
	-- bar of nothing draws nothing.
	local shield = CreateFrame("StatusBar", nil, health)
	shield:SetStatusBarTexture(SHIELD.fill)
	shield:SetReverseFill(true)
	shield:SetStatusBarColor(1, 1, 1, SHIELD.alpha)
	-- As wide as the health bar (Arrange), so a shield is to the same measure as the health under it; its far
	-- edge on the fill's. What reaches back past the bar's start is cut by the bar.
	shield:SetPoint("TOPRIGHT", health.fill, "TOPRIGHT", 0, 0)
	shield:SetPoint("BOTTOMRIGHT", health.fill, "BOTTOMRIGHT", 0, 0)
	shield:SetFrameLevel(level + LEVELS.shield)   -- over the fill and a heal on its way, under the fold, the marks and the words
	shield:SetMinMaxValues(0, 1)
	shield:SetValue(0)
	shield:Hide()
	-- The stripes, and a line of light on the shield's leading edge: both drawn the whole bar's size (the
	-- stripes tile by it, Arrange) and seen through a window that is the shield's own extent, which can't be
	-- read. A shield of nothing is a window of no width.
	local window = CreateFrame("Frame", nil, shield)
	window:SetAllPoints(shield:GetStatusBarTexture())
	window:SetClipsChildren(true)
	window:SetFrameLevel(level + LEVELS.stripes)   -- over the fold: healing to come tints a shield, its stripes stay
	local stripes = window:CreateTexture(nil, "ARTWORK")
	stripes:SetTexture(SHIELD.stripes, true, true)
	stripes:SetAllPoints(health)
	stripes:SetAlpha(SHIELD.stripe)
	local lead = window:CreateTexture(nil, "OVERLAY")
	lead:SetPoint("TOPLEFT", shield:GetStatusBarTexture(), "TOPLEFT", 0, 0)
	lead:SetPoint("BOTTOMLEFT", shield:GetStatusBarTexture(), "BOTTOMLEFT", 0, 0)
	lead:SetWidth(2)
	lead:SetColorTexture(1, 1, 1, 0.9)
	P.Over(health, shield:GetStatusBarTexture(), stripes, lead)
	shield.stripes = stripes
	self.shield = shield

	-- Marks and texts over everything on the bars (LEVELS).
	local marks = CreateFrame("Frame", nil, owner)
	marks:SetAllPoints()
	marks:SetFrameLevel(level + LEVELS.marks)
	self.markLayer = marks
	local overlay = CreateFrame("Frame", nil, owner)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(level + LEVELS.texts)
	self.overlay = overlay

	self.texts = {}
	-- The health's words on a frame of their own: one alpha hides them all at full health (HurtOnly).
	local said = CreateFrame("Frame", nil, overlay)
	said:SetAllPoints()
	said:SetFrameLevel(level + LEVELS.texts)
	self.said = said
	for _, shape in ipairs(shapes) do
		for id, def in pairs(shape.texts) do
			if id == "health" then
				if not self.healthSegs then
					self.healthSegs = {}
					for i = 1, Texts.SEGMENTS do self.healthSegs[i] = NewText(said, def) end
				end
			elseif not self.texts[id] and (id ~= "druid" or self.bars.druid) then
				self.texts[id] = NewText(overlay, def)
			end
		end
	end
	for _, id in ipairs({ "name", "class" }) do
		if self.texts[id] then
			self.texts[id]:SetWordWrap(false)
			self.texts[id]:SetJustifyH("LEFT")
		end
	end
	self.wants = {}   -- the marks this layout has a place for
	for _, mark in ipairs(layout.marks) do self.wants[mark.id] = true end
	if #layout.marks > 0 then self:BuildMarks() end
	if layout.signals then self:BuildSignals() end
	if layout.role then self:BuildRole() end
	-- On your power bar, the core's own: the five second rule's spark, and the mark at what your next ability costs.
	if kind == "player" and self.bars.power then
		local level = owner:GetFrameLevel()
		local function Wear(piece, at)
			if piece then piece.frame:SetFrameLevel(level + at) end
			return piece
		end
		if Shy.Regen then
			self.spark = Wear(Shy.Regen.Spark(self.bars.power), LEVELS.texts)
			if self.bars.druid then
				self.druidSpark = Wear(Shy.Regen.Spark(self.bars.druid, { mana = function() return true end }), LEVELS.texts)
			end
		end
		if Shy.Cost then
			self.cost = Wear(Shy.Cost.Mark(self.bars.power), LEVELS.marks)
			if self.bars.druid then
				self.druidCost = Wear(Shy.Cost.Mark(self.bars.druid, { power = Enum.PowerType.Mana }), LEVELS.marks)
			end
		end
	end

	self.events = CreateFrame("Frame", nil, owner)
	self.events.plate = self
	self.events:SetScript("OnEvent", Heard)
	plates[#plates + 1] = self
	self:Arrange()
	return self
end

function Plate:BuildMarks()
	local layer, m = self.markLayer, self.marks
	local function Icon(file)
		local t = layer:CreateTexture(nil, "ARTWORK")
		if file then t:SetTexture(file) end
		t:Hide()
		return t
	end
	m.raidTarget = Icon(RAID_ICONS)
	m.masterLooter = Icon(LOOTER_ICON)
	m.masterLooter:SetTexCoord(0.15, 0.9, 0.15, 0.9)
	m.readyCheck = Icon()
	-- (One of a raid's many cells has these and no more: who leads is said by what leads the name, UpdateRole.)
	if self.layout.cell then return end
	m.leader = Icon(LEADER_ICON)
	m.leader:SetTexCoord(0.1, 0.84, 0.14, 0.88)
	local voice = CreateFrame("Frame", nil, layer)
	voice:Hide()
	voice.base = voice:CreateTexture(nil, "ARTWORK")
	voice.base:SetAllPoints()
	voice.base:SetTexture(SPEAKER)
	voice.base:SetTexCoord(0.04, 0.96, 0.04, 0.96)
	voice.noise = voice:CreateTexture(nil, "ARTWORK", nil, 1)
	voice.noise:SetAllPoints()
	voice.noise:SetTexture(SPEAKING)
	voice.noise:SetTexCoord(0.04, 0.96, 0.04, 0.96)
	voice:SetScript("OnShow", function(f) f.elapsed = 0 end)
	voice:SetScript("OnUpdate", function(f, elapsed)
		f.elapsed = (f.elapsed or 0) + elapsed
		local alpha = (f.elapsed % FLASH) / (FLASH / 2)
		f.noise:SetAlpha(alpha > 1 and 2 - alpha or alpha)
	end)
	m.voice = voice
	self.combo = self:BuildCombo(layer)
end

-- A riser: a housing of the look's mini make standing on the plate's top edge, `rise` over it, rising from behind
-- the plate (a level under it, reaching under its edge by the look's border, so its foot is hidden).
local risers = {}   -- every riser made: { frame, owner, rise }, laid again on a change of look

-- It stands on the housing's top, which a round portrait stands in from the frame's (plate.drop). It hangs by the
-- same two corners always: each is told only when it is another place. `again`: the look's border is asked anew
-- (a frame laid whole, another look); else what it was serves.
local MINI = { mini = true }
local ASKED = {}   -- what the look in use said (under: its border under a riser's top); forgotten with the theme
local function Seat(riser, again)
	local frame = riser.frame
	if again or not riser.under then
		-- (Asked of the look by name with the mini flag: a housing not yet dressed doesn't know its look. Asked once a
		-- look: every riser reads the same.)
		local look = Theme.Look()
		if ASKED.look ~= look or not ASKED.under then
			MINI.look = look
			local _, _, _, under = UI.LookBorder(MINI)
			ASKED.look, ASKED.under = look, math.max(1, under)
		end
		riser.under = ASKED.under
	end
	local under = riser.under
	local plate = riser.plate
	local y = -under - (plate and plate.drop or 0)
	-- (Over the bars only: clear of a portrait standing at an end, a round one's ring included. Plate:ComboSpan.)
	local left = plate and plate.comboL or 0
	local right = plate and plate.comboR and (plate.width - plate.comboR) or 0
	if riser.left ~= left or riser.leftY ~= y then
		riser.left, riser.leftY = left, y
		frame:SetPoint("BOTTOMLEFT", riser.owner, "TOPLEFT", left, y)
	end
	if riser.right ~= right or riser.rightY ~= y then
		riser.right, riser.rightY = right, y
		frame:SetPoint("BOTTOMRIGHT", riser.owner, "TOPRIGHT", -right, y)
	end
	if riser.tall ~= riser.rise + under then
		riser.tall = riser.rise + under
		frame:SetHeight(riser.tall)
	end
end

local function Riser(frame, owner, rise, plate)
	frame:SetFrameLevel(math.max(0, owner:GetFrameLevel() - 1))
	UI.Panel(frame, { hud = true, mini = true, brackets = false, line = false })
	local riser = { frame = frame, owner = owner, rise = rise, plate = plate }
	if plate then plate.riser = riser end
	risers[#risers + 1] = riser
	if not plate then Seat(riser, true) end   -- (a plate's is seated as the plate is laid out, over its bars)
end

Shy:On("SHY_THEME", function()
	P.Reboost()   -- (another theme, another name size: each plate's names made again as it is arranged)
	ASKED.under = nil
	-- (A plate's riser is seated as the plate is laid; one standing alone, here.)
	for _, riser in ipairs(risers) do
		if not riser.plate then Seat(riser, true) end
	end
	-- Another look, another border: the bars' room again (Plate:Pad). Out of a fight only: a portrait's cover waits.
	-- Laid now where it is in sight, else as it shows.
	if ns.Frames and ns.Frames.list then
		for _, frame in ipairs(ns.Frames.list) do
			local plate = ns.Frames.Built(frame)
			if plate then plate:ArrangeSeen() end
		end
	end
	if ns.Raid then ns.Raid.Redraw() end
end)

-- The plate's riser seated again: its housing's top moved (a round portrait).
function Plate:SeatRiser()
	if self.riser then Seat(self.riser) end
end

-- An empty blade's color: nearly black, with a trace of the lit color.
function P.ComboDull(i)
	local r, g, b = Theme.Combo(i, L.COMBO.count)
	return 0.04 + r * 0.24, 0.04 + g * 0.24, 0.04 + b * 0.24
end

-- Combo points: a plate-wide riser with five blades. Each blade is four textures:
-- well (always shown), fill and glow (lit by a point), and a white flash on top.
function Plate:BuildCombo(layer)
	local def = L.COMBO
	local combo = CreateFrame("Frame", nil, layer)
	combo:Hide()
	Riser(combo, self.owner, def.rise, self)
	combo.segs, combo.flashes, combo.gleam = {}, {}, 0
	for i = 1, def.count do
		local r, g, b = Theme.Combo(i, def.count)
		local seg = {}
		seg.well = combo:CreateTexture(nil, "ARTWORK")
		UI.Mipped(seg.well, L.BLADE_WELL)
		seg.well:SetVertexColor(P.ComboDull(i))
		seg.glow = combo:CreateTexture(nil, "ARTWORK", nil, 1)
		seg.glow:SetPoint("TOPLEFT", seg.well, "TOPLEFT", -def.glow, def.glow)
		seg.glow:SetPoint("BOTTOMRIGHT", seg.well, "BOTTOMRIGHT", def.glow, -def.glow)
		UI.Mipped(seg.glow, L.BLADE_GLOW)
		seg.glow:SetBlendMode("ADD")
		seg.glow:SetVertexColor(r * GLOW, g * GLOW, b * GLOW)   -- ADD blend: darker means fainter
		seg.glow:SetAlpha(0)
		seg.fill = combo:CreateTexture(nil, "ARTWORK", nil, 2)
		seg.fill:SetAllPoints(seg.well)
		UI.Mipped(seg.fill, L.BLADE)
		seg.fill:SetVertexColor(r, g, b)
		seg.fill:SetAlpha(0)
		seg.flash = combo:CreateTexture(nil, "OVERLAY")
		seg.flash:SetAllPoints(seg.well)
		UI.Mipped(seg.flash, L.BLADE)
		seg.flash:SetBlendMode("ADD")
		seg.flash:SetAlpha(0)
		combo.segs[i] = seg
	end
	return combo   -- (its blades laid with the plate: Plate:LayCombo)
end

-- Where the combo row stands across the plate: over its bars, from the leftmost bar's start to the rightmost's end
-- (a portrait at an end, round or square, keeps its room), or the plate whole before its bars are laid.
function Plate:ComboSpan()
	local left, right
	for _, rect in pairs(self.rects or {}) do
		if type(rect) == "table" and rect[1] and rect[3] then
			left = math.min(left or rect[1], rect[1])
			right = math.max(right or (rect[1] + rect[3]), rect[1] + rect[3])
		end
	end
	return left or 0, right or self.width
end

-- The blades across the row as wide as it stands now, inside the riser's frame: in from its ends and top by where the
-- look's mini frame ends (L.EDGE at most, as the bars) and the plate's gap (UI.LookFlush), never nearer than L.COMBO's
-- own; as tall as the room left above the plate's edge allows, never taller than L.COMBO's. Laid again whenever the
-- row's width or the look changes (a layout's size, a party cell's, a portrait's room).
function Plate:LayCombo(combo)
	combo = combo or self.combo
	if not combo then return end
	local def = L.COMBO
	local span = (self.comboR or self.width) - (self.comboL or 0)
	-- (Asked of the look by name with the mini flag, as the riser is seated: Seat.)
	MINI.look = Theme.Look()
	local l, t, r = UI.LookFlush(MINI, UI.Per(self.owner), L.GAP, true, L.EDGE)
	local _, frame = UI.LookInside(MINI)
	frame = math.min(frame, L.EDGE)
	local inset, top = math.max(def.inset, l, r), math.max(def.top, t)
	-- (Over the plate's edge by the gap that stands under the riser's frame: t less the frame's own.)
	local height = math.min(def.height, def.rise - top - (t - frame))
	if combo.laidSpan == span and combo.laidInset == inset and combo.laidTop == top and combo.laidHeight == height then return end
	combo.laidSpan, combo.laidInset, combo.laidTop, combo.laidHeight = span, inset, top, height
	local width = (span - inset * 2 - def.gap * (def.count - 1)) / def.count
	for i, seg in ipairs(combo.segs) do
		seg.well:SetPoint("TOPLEFT", combo, "TOPLEFT", inset + (i - 1) * (width + def.gap), -top)   -- (its one anchor, set anew)
		seg.well:SetSize(width, height)
	end
end

-- Layout

-- The bars' room in from the housing's edges: where the look's own frame ends on each side (L.EDGE at most: the rim's
-- own width, so a mini look's wider border for words never leaves a gap), and inside it the same gap of whole screen
-- pixels all round (L.GAP), so the gap reads the same at the top, the foot and the ends. The layout's own room where
-- the screen's pixels can't be read. Kept while the look, the scale and the layout stand.
local PIXEL_PAD = {}
local BAR_IDS = { "health", "power" }   -- the bars the game's art has windows for
function Plate:Pad(layout)
	local per = UI.Per(self.owner)   -- screen pixels a unit
	if not per then return L.Pad(layout) end
	-- (Where the frame's art ends and the gap, each a whole number of pixels from the edge: UI.LookFlush, asked of the
	-- housing, whose make (a mini one) answers for itself.)
	local l, t, r, b = UI.LookFlush(self.house.shyLook, per, L.GAP, true, L.EDGE)
	local key = Theme.Look() .. ":" .. per .. ":" .. l .. ":" .. t .. ":" .. r .. ":" .. b
	local pad = PIXEL_PAD[key]
	if not pad then
		pad = { top = t, bottom = b, side = math.max(l, r) }
		PIXEL_PAD[key] = pad
	end
	return pad
end

-- Which bars are shown now: the druid mana bar comes and goes with the form.
function Plate:Present()
	local present, bars = self.present, self.bars
	present.health = true
	present.power = self:Earned()
	present.druid = bars.druid ~= nil and UnitPowerType("player") ~= Enum.PowerType.Mana
	return present
end

-- Whether the frame has its power bar. A group member's cell has its line by T.db.cell.power: everyone's, no
-- one's, or ("auto") all of a party's and a raid's healers': by the role their group gave them, else a class that
-- heals. A healer's mana is the raid's; forty lines of rage and energy tell nobody anything.
local HEALS = { PRIEST = true, DRUID = true, SHAMAN = true, PALADIN = true }
function Plate:Earned()
	if not self.bars.power then return false end
	local layout = self.layout
	if not layout.short then return true end
	local rule = ns.T.db.cell.power
	if rule == "all" then return true end
	if rule == "none" then return false end
	if not layout.cell then return true end
	local unit, s = self.unit, self.sample
	if s and not (unit and UnitExists(unit)) then return s.role == "HEALER" end
	if not unit then return false end
	local role = UnitGroupRolesAssigned(unit)
	if not Secret(role) and (role == "TANK" or role == "HEALER" or role == "DAMAGER") then return role == "HEALER" end
	local _, class = UnitClass(unit)
	return not Secret(class) and HEALS[class] == true
end

-- A part of the frame as it is worn (T.db.border, T.db.fill): "game", "theme" or "none". The game's only on a kind it
-- has art for; "look", the game's while the look wears the game's art. -> what is worn, and the game's frame's name in
-- its art (nil: none here).
function Plate:Worn(part)
	local name = L.GAME_FRAMES[self.kind]
	if not name then return "theme", nil end   -- (the choices are for frames shaped as the game's)
	return UI.LookPart(ns.T.db[part]), name
end

-- The game's frame's measures against this frame's: its art (L.GameArt: turned where ours is), and how many of ours a
-- unit of the game's is. (By the shape the frame takes now, not the one it was last drawn in: as you log in the frames
-- are measured to place them before they are drawn in the game's shapes.)
function Plate:GameScale()
	local layout = L.Of(self.kind)
	local rows = L.GAME_ROWS[layout.key]
	return L.GameArt(self.kind), layout.height / rows.art, rows
end

-- In the game's frame art, every piece of it is measured from one origin: the game's whole frame, where it stands
-- round ours, laid out to whole pixels as the game's own frame is. So the art, its bars, the name, the portrait and the
-- glows fall on the pixels the game's do, and the art's fine lines stay crisp. (Measured from our frame's corner,
-- the art's span, they fell between pixels and blurred.)
function Plate:Origin(art, k)
	if not art then
		self.useOrigin = false
		return
	end
	local origin = self.gameOrigin
	if not origin then
		origin = CreateFrame("Frame", nil, self.owner)
		self.gameOrigin = origin
	end
	origin:SetRoundLayoutToNearestPixel(art.round == true)
	origin:ClearAllPoints()
	origin:SetPoint("TOPLEFT", self.owner, "TOPLEFT", -art.at[1] * k, art.at[2] * k)
	origin:SetSize(art.frame[1] * k, art.frame[2] * k)
	self.originX, self.originY, self.useOrigin = art.at[1] * k, art.at[2] * k, true
end

-- A region's `point` at (x, y) from our frame's top left (y up, as SetPoint's): from the game frame's origin while
-- there is one (Plate:Origin), else from our frame.
function Plate:At(region, point, x, y)
	if self.useOrigin then
		region:SetPoint(point, self.gameOrigin, "TOPLEFT", x + self.originX, y - self.originY)
	else
		region:SetPoint(point, self.owner, "TOPLEFT", x, y)
	end
end

-- The same for a region hung by that point alone, told only when it is another place (Pin).
function Plate:PinAt(region, point, x, y)
	if self.useOrigin then
		Pin(region, point, self.gameOrigin, "TOPLEFT", x + self.originX, y - self.originY)
	else
		Pin(region, point, self.owner, "TOPLEFT", x, y)
	end
end

-- Laid whole now if its frame is in sight (one the game won't tell of is taken for in sight), else the moment it
-- shows (Plate:Seen): a look or a size changed for frames nobody sees costs nothing until one comes. -> laid now.
function Plate:ArrangeSeen()
	local shown = self.owner:IsVisible()
	if not Secret(shown) and not shown then
		self.stale = true
		return false
	end
	self:Arrange()
	return true
end

-- Its frame came on screen: laid whole first if that waited for it. -> laid now (a test member it wears is worn
-- again by the caller, once its unit is read).
function Plate:Seen()
	if not self.stale then return false end
	self:Arrange()
	return true
end

-- The frame laid whole: what it is made of decided (its layout, its letters, the room its edge and its portrait
-- take, which bars it has, the game's art or ours), then everything put where that says. What only a size changes
-- is in Plate:LayBars and Plate:HangWords, which Plate:Flow uses too.
function Plate:Arrange()
	self.stale = nil
	local layout, owner, bars, texts = L.Of(self.kind), self.owner, self.bars, self.texts
	-- A party cell is the row's or the healing grid's: the same pieces, at the other's measures and sizes. Its words
	-- are made again in another look's letters too.
	local letters = UI.LookLetters()
	local lettered = letters and letters.file or false
	local boost, nBoost, nFlags = P.NameBoost(), P.NumberBoost(), P.NumberFlags()
	local numCap = layout.cell and (layout.texts.name.size + 1) or nil
	-- (A raid's cells made another size letter themselves again: their layout's `stamp`.)
	if layout ~= self.layout or lettered ~= self.lettered or boost ~= self.boost or nBoost ~= self.numBoost
		or nFlags ~= self.numFlags or layout.stamp ~= self.stamp then
		if layout ~= self.layout then self.rects = nil end   -- (another make's bars: worked out afresh)
		self.layout, self.lettered, self.boost, self.stamp = layout, lettered, boost, layout.stamp
		self.numBoost, self.numFlags = nBoost, nFlags
		-- (A bar's numbers are lettered where they are hung, at the size the bar has room for: Plate:Lettered.)
		for id, def in pairs(layout.texts) do
			if id ~= "health" and id ~= "power" and texts[id] then
				texts[id]:SetFontObject(Font(def.font, def.size, nil, id ~= "name" and numCap or nil))
			end
		end
		if texts.name then texts.name.shyBand = nil end
		wipe(self.memory)   -- what was written was cut to the other's room
		if self.role then self.role:Hide() end   -- seated and shown again by UpdateRole
	end
	-- (What Plate:Flow goes by: the sizes the words are lettered at, and how many letters the name has room for.)
	self.nameSize, self.healthSize, self.nameLimit = layout.texts.name.size, layout.texts.health.size, layout.nameLimit
	-- (A party cell's width follows the plates under it. A lone frame's is its box's, on whole pixels: Place's Fit.)
	local size, fitted = (L.Size(self.kind)), self.owner:GetWidth()
	self.width = (fitted > 0 and math.abs(fitted - size) < 1) and fitted or size
	local trim = self:PetTrim()
	self.trim, self.trimmed = trim, trim ~= nil
	-- The room a portrait takes from the bars (Portrait.lua): their width, their foot, or a ring they start under.
	self.pad = self:Pad(layout)
	local on, give, mirrored, inset, ring = false, 0, false, 0, 0
	if ns.Portrait then on, give, mirrored, inset, ring = ns.Portrait.Room(self) end
	local rects = L.Bars(layout, self.width, self:Present(), trim, give, mirrored, inset, ring, self.pad, self.rects)
	self.rects = rects
	-- (In a look's own frame the bars stand on whole pixels. In the game's art they stand where its art has them.)
	-- (The pixels a unit are read here and kept for Plate:Flow, which asks the game nothing.)
	local border, game = self:Worn("border")
	self.per = UI.Per(owner)
	if border ~= "game" then self:SnapBars(rects, self.per) end
	-- The combo row over the plate, clear of a portrait standing at an end (Plate:ComboSpan): its housing seated again
	-- and its blades laid only as that changes.
	if self.combo then
		local l, r = 0, self.width
		if on then l, r = self:ComboSpan() end
		if l ~= self.comboL or r ~= self.comboR then
			self.comboL, self.comboR = l, r
			if self.riser then Seat(self.riser, true) end
		end
		self:LayCombo()   -- (the row's width or the look's border changed: laid again; else nothing)
	end
	-- (In the game's frame, its bars where its own stand, in its art's windows: from its frame file.)
	self:Origin(nil)
	if border == "game" then
		local art, k = self:GameScale()
		self:Origin(art, k)
		for _, id in ipairs(BAR_IDS) do
			local rect, at = rects[id], art[id]
			if rect and at then
				rect[1], rect[2], rect[3], rect[4], rect.clear = (at[1] - art.at[1]) * k, (at.y - art.at[2]) * k, at[2] * k, at.h * k, 0
				-- (The window the art leaves of the bar: its words keep to it.)
				local s, show = at.show, rect.window or {}
				rect.window = show
				if s then
					show[1], show[2], show[3], show[4] = s[1] * k, s[2] * k, s[3] * k, s[4] * k
					rect.show = show
				end
			end
		end
		-- (Its name on the band the art draws for it, else in the game's own box for it.)
		local n, band = art.plaque or art.name, self.artBand or {}
		self.artBand = band
		band.x, band.w, band.y, band.h, band.v = (n.x - art.at[1]) * k, n.w * k, (n.y - art.at[2]) * k, n.h * k, nil
		band.font, band.inset = L.GAME_NAME * k, art.plaque and L.BAND_INSET * k or 0
		rects.band = band
	end
	self:LayBars()
	self:HangWords(mirrored)
	if ns.Portrait then ns.Portrait.Arrange(self, on, mirrored) end
	self:DressGame(border, game)
	if ns.Rest then ns.Rest.Seat(self) end
	self:LaySignals()
	self.markBits = nil   -- laid out again whatever shows
	self:ArrangeMarks()
end

-- The bars moved to whole screen pixels, in a look's own frame: each edge on a pixel, and the same count of pixels
-- between two bars all the way down. What that adds past the last bar's foot is taken off the health bar. Left as
-- worked out where the screen's pixels can't be read (`per` nil). `per`: screen pixels a unit where the frame is.
function Plate:SnapBars(rects, per)
	if not per then return end
	local order = self.layout.bars
	local foot, was, limit
	for _, bar in ipairs(order) do
		local rect = rects[bar.id]
		if rect then
			local top = UI.Pixels(rect[2], per)
			if foot then top = foot + UI.Pixels(rect[2] - was, per, 1) end
			local tall = UI.Pixels(rect[4], per, 1)
			local left, right = UI.Pixels(rect[1], per), UI.Pixels(rect[1] + rect[3], per)
			was, limit, foot = rect[2] + rect[4], UI.Pixels(rect[2] + rect[4], per), top + tall
			rect[1], rect[2], rect[3], rect[4] = left / per, top / per, math.max(1, right - left) / per, tall / per
		end
	end
	local health = rects.health
	local over = foot and foot - limit or 0
	if over > 0 and health and health[4] * per - over >= 1 then
		health[4] = health[4] - over / per
		for _, bar in ipairs(order) do
			local rect = rects[bar.id]
			if rect and rect ~= health then rect[2] = rect[2] - over / per end
		end
	end
	-- (The name's band stays as wide as the health bar under it.)
	if rects.band and health then rects.band.x, rects.band.w = health[1], health[3] end
end

-- A bar's numbers lettered at the largest size its window has room for, up to the size its layout asks (Ink.Fit).
-- Their font is set only when it is another. -> where their ink lies in their strings (Theme.InkIn).
function Plate:Lettered(id, rect)
	local layout = self.layout
	local want = math.max(Ink.LEAST, layout.texts[id].size + P.NumberBoost())
	local cap = layout.cell and (layout.texts.name.size + 1) or nil
	if cap and want > cap then want = cap end
	local file, flags = Ink.File("value"), P.NumberFlags()
	-- (The scale the frame stands at, from the pixels a unit read when it was laid: the game is asked nothing here.)
	local per = self.per
	local scale = per and per * PixelUtil.GetPixelToUIUnitFactor()
	local show = rect.show
	local room = rect[4] - (show and show[2] + show[4] or 0)
	local lead, trail, under, tall = Ink.Of(file, want, flags, scale)
	local size, fits = Ink.Fit(want, tall, flags, room, per)
	-- (A window too low for an outline at any size: the smallest letters without one, so nothing lies on its border.)
	if not fits then flags = "" end
	if size ~= want or not fits then lead, trail, under, tall = Ink.Of(file, size, flags, scale) end
	-- (The font worn is kept by the bar's id: self.healthFont, self.powerFont.)
	local health = id == "health"
	local kept = health and "healthFont" or "powerFont"
	local font = UI.NameFont(size, flags)
	if self[kept] ~= font then
		self[kept] = font
		local segs, split = self.healthSegs, self.healthSplit
		if not health then segs, split = self.powerSegs, self.powerSplit end
		if segs then
			for _, seg in ipairs(segs) do seg:SetFontObject(font) end
		elseif self.texts[id] then
			self.texts[id]:SetFontObject(font)
		end
		if split then split:SetFontObject(font) end
	end
	return lead, trail, under, tall
end

-- The bars where their rects say (self.rects), and what is measured by the health bar: healing to come and a shield,
-- each told only while it shows. A bar is told its place and its size only when they are others.
function Plate:LayBars()
	local rects = self.rects
	for id, bar in pairs(self.bars) do
		local rect = rects[id]
		local on = rect ~= nil
		if bar.shyOn ~= on then
			bar.shyOn = on
			bar:SetShown(on)
		end
		if rect then
			self:PinAt(bar, "TOPLEFT", rect[1], -rect[2])
			Sized(bar, rect[3], rect[4])
		end
	end
	for _, heal in ipairs(self.heals) do self:SizeHeal(heal, rects.health) end
	self:SizeShield()
	self:Fitted()
end

-- What else is as wide as the health bar is fitted here (Hots.lua, Dots.lua).
function Plate:Fitted()
end

-- Resolves T.db.barAlign ("right", "center", "left", "outer", "inner", "split") into the primary side and whether a
-- secondary split string stands at the opposite end. Group cells with names on the bar stay right-aligned.
local function ResolveAlign(layout, mirrored)
	if layout.short then return "right", false end
	local pick = ns.T.db.barAlign or "right"
	if pick == "split" then return mirrored and "left" or "right", true end
	if pick == "outer" then return mirrored and "left" or "right", false end
	if pick == "inner" then return mirrored and "right" or "left", false end
	if pick == "left" or pick == "center" then return pick, false end
	return "right", false
end

local function Justify(fs, way)
	if fs.shyJustify == way then return end
	fs.shyJustify = way
	fs:SetJustifyH(way)
end

local function AnchorSegs(segs, bar, side, leftInset, rightInset, lift)
	local was = segs.way
	if was and was ~= side then
		for i = 1, #segs do Hung(segs[i], side) end
	end
	segs.way = side
	if side == "left" then
		Justify(segs[1], "LEFT")
		Pin(segs[1], "LEFT", bar, "LEFT", leftInset, lift)
		for i = 2, #segs do
			Justify(segs[i], "LEFT")
			Pin(segs[i], "LEFT", segs[i - 1], "RIGHT", 0, 0)
		end
	elseif side == "center" then
		Justify(segs[1], "CENTER")
		Pin(segs[1], "CENTER", bar, "CENTER", (leftInset - rightInset) / 2, lift)
		for i = 2, #segs do
			Justify(segs[i], "RIGHT")
			Pin(segs[i], "RIGHT", segs[i - 1], "LEFT", 0, 0)
		end
	else
		if was and was ~= "right" then Justify(segs[1], "RIGHT") end
		Pin(segs[1], "RIGHT", bar, "RIGHT", -rightInset, lift)
		for i = 2, #segs do
			if was and was ~= "right" then Justify(segs[i], "RIGHT") end
			Pin(segs[i], "RIGHT", segs[i - 1], "LEFT", 0, 0)
		end
	end
end

local function AnchorSingle(fs, bar, side, leftInset, rightInset, lift)
	local was = fs.shyWay
	if was and was ~= side then Hung(fs, side) else fs.shyWay = side end
	if side == "left" then
		Justify(fs, "LEFT")
		Pin(fs, "LEFT", bar, "LEFT", leftInset, lift)
	elseif side == "center" then
		Justify(fs, "CENTER")
		Pin(fs, "CENTER", bar, "CENTER", (leftInset - rightInset) / 2, lift)
	else
		if was and was ~= "right" then Justify(fs, "RIGHT") end
		Pin(fs, "RIGHT", bar, "RIGHT", -rightInset, lift)
	end
end

-- Extra segments on the power bar, built only if a secret multi-part power mode ever asks for them.
function Plate:EnsurePowerSegs()
	if self.powerSegs then return self.powerSegs end
	local def = self.layout.texts.power
	if not (def and self.texts.power and self.bars.power) then return nil end
	local segs = { self.texts.power }
	local numCap = self.layout.cell and (self.layout.texts.name.size + 1) or nil
	local font = self.powerFont   -- (the size the bar has room for: Plate:Lettered)
	for i = 2, Texts.SEGMENTS do
		segs[i] = NewText(self.overlay, def, numCap)
		if font then segs[i]:SetFontObject(font) end
	end
	self.powerSegs = segs
	segs.way = self.texts.power.shyWay
	AnchorSegs(segs, self.bars.power, self.powerSide or "right", self:Seated("power", L.Mirrored(self.kind)))
	return segs
end

-- Where a bar's numbers hang, lettered at the size the bar has room for (Plate:Lettered): how far in from the bar's
-- left and right ends, and how far over its middle (Ink.Ends, Ink.Rise). `ringRight`: a ring over the bar's end is
-- at its right. A bar not laid, or with no numbers in this layout: L.TEXT_INSET in, on its middle.
function Plate:Seated(id, ringRight)
	local rect = self.rects and self.rects[id]
	local clear = rect and rect.clear or 0
	local clearL, clearR = ringRight and 0 or clear, ringRight and clear or 0
	if not (rect and self.layout.texts[id]) then return L.TEXT_INSET + clearL, L.TEXT_INSET + clearR, 0 end
	local per, from = self.per, self.useOrigin and self.originY or 0
	local lead, trail, under, tall = self:Lettered(id, rect)
	local left, right = Ink.Ends(rect, clearL, clearR, lead, trail, per)
	return left, right, Ink.Rise(rect, from, id == "health" and (self.layout.lift or 0) or 0, under, tall, per)
end

function Plate:EnsureSplit(which, mirrored)
	local isHealth = which == "health"
	local field = isHealth and "healthSplit" or "powerSplit"
	local fs = self[field]
	if not fs then
		local def = self.layout.texts[which]
		if not def then return nil end
		fs = NewText(isHealth and self.said or self.overlay, def)
		self[field] = fs
		local font = self.powerFont   -- (the size the bar has room for: Plate:Lettered)
		if isHealth then font = self.healthFont end
		if font then fs:SetFontObject(font) end
	end
	local bar = self.bars[which]
	local side = (isHealth and self.healthSide or self.powerSide) == "left" and "right" or "left"
	AnchorSingle(fs, bar, side, self:Seated(which, mirrored))
	fs:Show()
	return fs
end

-- The words hung from the bars, so they go where the bars go: what is missing at the health's end, the name from
-- its start to that, power's on its own bar. Each keeps clear of a ring lying over a bar's end (its rect's `clear`,
-- at the end the ring is), and stands `lift` over the health bar's middle.
-- A bar's numbers are placed by their ink in the bar's window (Ink.Ends, Ink.Rise): the same room from the window's
-- end in every look, and on its middle in whole pixels (Plate:Seated, which the strings made later ask too:
-- Plate:EnsureSplit, Plate:EnsurePowerSegs).
function Plate:HangWords(mirrored)
	local layout, rects, bars, texts = self.layout, self.rects, self.bars, self.texts
	local segs = self.healthSegs
	local health, power = rects.health, rects.power
	local healthClear, powerClear = health.clear, power and power.clear or 0
	local lift = layout.lift or 0
	local frameMirrored = L.Mirrored(self.kind)
	self.clearL = mirrored and 0 or healthClear
	self.hungLift, self.hungClear, self.hungPower = lift, healthClear, powerClear
	local side, split = ResolveAlign(layout, frameMirrored)
	self.healthSide, self.powerSide, self.splitOn = side, side, split

	AnchorSegs(segs, bars.health, side, self:Seated("health", mirrored))
	if split then
		self:EnsureSplit("health", mirrored)
	elseif self.healthSplit then
		self.healthSplit:SetText("")
		self.healthSplit:Hide()
	end
	self:ArrangeName()

	-- (A word the shape worn has no place for stays out of sight: the other shape's.)
	for id, text in pairs(texts) do
		local seen = layout.texts[id] ~= nil
		if text.shySeen ~= seen then
			text.shySeen = seen
			text:SetAlpha(seen and 1 or 0)
		end
	end
	local pLeft, pRight, pRise = L.TEXT_INSET + (mirrored and 0 or powerClear), L.TEXT_INSET + (mirrored and powerClear or 0), 0
	if power and texts.power then pLeft, pRight, pRise = self:Seated("power", mirrored) end
	if texts.power and bars.power then
		if self.powerSegs then
			AnchorSegs(self.powerSegs, bars.power, side, pLeft, pRight, pRise)
		else
			AnchorSingle(texts.power, bars.power, side, pLeft, pRight, pRise)
		end
		if split and not layout.powerLine then
			self:EnsureSplit("power", mirrored)
		elseif self.powerSplit then
			self.powerSplit:SetText("")
			self.powerSplit:Hide()
		end
	end
	if texts.class and bars.power then
		-- (Cut to the game's art: no line the game's frame doesn't have.)
		local classShown = not rects.band and layout.texts.class ~= nil
		texts.class:SetAlpha(classShown and 1 or 0)
		if classShown then
			Hung(texts.class, side == "left" and "right" or "left")
			if side == "left" then
				Pin(texts.class, "LEFT", texts.power, "RIGHT", L.TEXT_SPACING, 0)
				Pin(texts.class, "RIGHT", bars.power, "RIGHT", -pRight, 0)
			else
				Pin(texts.class, "LEFT", bars.power, "LEFT", pLeft, 0)
				Pin(texts.class, "RIGHT", texts.power, "LEFT", -L.TEXT_SPACING, 0)
			end
		end
	end
	if texts.druid and bars.power then
		-- On the power row: the druid mana bar is too thin for text. Keeps clear of the power readout in any alignment.
		texts.druid:SetShown(rects.druid ~= nil)
		local druidSide = "center"
		if side == "center" then
			druidSide = "left"
		elseif side == "left" and not split then
			druidSide = "right"
		end
		AnchorSingle(texts.druid, bars.power, druidSide, pLeft, pRight, pRise)
	end
end

-- The frame was given another size and nothing else changed (a cell's, while a handle sizes the party or the raid).
-- Only what cannot follow by itself is told, and only where it is another: the bars' rects are worked out again in
-- the tables they have and the bars sized by them. The words hang from the bars and the marks from the frame's
-- corners, so they follow untold; healing to come, a shield and the alarm's light are told only while they show;
-- a portrait is scaled as it was last drawn. Nothing is made, dressed or read from the game. Two things a size
-- can change besides: a cell that crosses a height where its words are lettered another size is laid whole, and
-- one whose name has room for more letters or fewer has its name written again. Plate:Arrange lays it whole once
-- the size is kept.
function Plate:Flow()
	local layout = self.layout
	-- (Never laid, another make of cell, or cut to the game's art: laid whole.)
	if not self.rects or layout ~= L.Of(self.kind) or self.useOrigin then return self:Relay() end
	local words = layout.texts
	if words.name.size ~= self.nameSize or words.health.size ~= self.healthSize then return self:Relay() end
	if layout.nameLimit ~= self.nameLimit then
		self.nameLimit = layout.nameLimit
		self:Rename()
	end
	self.width = (L.Size(self.kind))
	local on, give, mirrored, inset, ring = false, 0, false, 0, 0
	if ns.Portrait then on, give, mirrored, inset, ring = ns.Portrait.Room(self) end
	local rects = L.Bars(layout, self.width, self.present, self.trim, give, mirrored, inset, ring, self.pad, self.rects)
	self:SnapBars(rects, self.per)
	self:LayBars()
	-- (The words follow the bars as they hang. Their seat to the pixel is found again once the size is kept:
	-- Plate:Arrange.)
	if (layout.lift or 0) ~= self.hungLift or rects.health.clear ~= self.hungClear
		or (rects.power and rects.power.clear or 0) ~= self.hungPower then
		self:HangWords(mirrored)
	end
	if ns.Portrait then ns.Portrait.Flow(self, on, mirrored) end
	if self.alarm and self.alarm.on then self:SpanAlarm() end
end

-- Laid whole and written again, a sample's words too.
function Plate:Relay()
	self:Arrange()
	self:Update()
	if self.sample then self:Sample(self.sample) end
end

-- The name written again: it has room for more letters, or fewer.
function Plate:Rename()
	local unit, s = self.unit, self.sample
	if s and not (unit and UnitExists(unit)) then
		Texts.WriteSampleName(self.texts.name, s, self.layout.nameLimit)
	elseif unit and UnitExists(unit) then
		self:UpdateName()
	end
end

-- A texture or mask drawn turned left for right, or as it comes. Set before its atlas, which keeps it (as the game's
-- own borders turn theirs: NineSlice).
function P.Turn(t, flip)
	if flip then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
end

-- The frame as its parts are worn (Plate:Worn): our housing only while the border is ours; the game's frame's art on
-- the game's frame's middle (worked out from its measures, L.GAME_ART), at the frame's own level: under the bars, which
-- stand in its windows as the game's do, and under the portrait's picture, which sits in its ring; then the fills.
function Plate:DressGame(border, game)
	self.house:SetAlpha(border == "theme" and 1 or 0)
	local framed = border == "game"
	if framed then
		local atlas = L.GAME_FRAME:format(L.Atlas(game))
		local width, height = L.AtlasSize(atlas)
		if width then
			local art, k, rows = self:GameScale()
			local t = self.gameArt
			if not t then
				local holder = CreateFrame("Frame", nil, self.owner)
				holder:SetAllPoints()
				holder:SetFrameLevel(self.owner:GetFrameLevel())
				t = holder:CreateTexture(nil, "ARTWORK")
				self.gameArt, self.gameHolder = t, holder
			end
			-- (On the game's frame's middle, from the corner the bars stand from: the frame's middle less where the
			-- span starts in it. Turned with its art: L.GameArt.)
			P.Turn(t, art.flip)
			t:SetAtlas(atlas)
			t:SetSize(width * k, height * k)
			-- (Greyed and lit in your color, as every look wears Forever's art: UI.ForeverMetal.)
			local metal = UI.ForeverMetal and UI.ForeverMetal()
			t:SetDesaturated(metal ~= nil)
			if metal then t:SetVertexColor(metal[1], metal[2], metal[3]) else t:SetVertexColor(1, 1, 1) end
			-- (Snapped as the game's own: your frame's and your target's art unsnapped, as their files set it; your
			-- pet's left as its file leaves it.)
			if art.round then
				t:SetSnapToPixelGrid(false)
				t:SetTexelSnappingBias(0)
			end
			t:ClearAllPoints()
			self:At(t, "CENTER", (art.frame[1] / 2 - art.at[1]) * k, -(art.frame[2] / 2 - art.at[2]) * k)
		else
			framed = false
		end
	end
	if self.gameArt then self.gameArt:SetShown(framed) end
	local def = framed and self:GameScale()
	-- (Its faction's badge by the portrait, where the game's own has one: yours, your target's, your focus's.)
	if def and def.level and UnitFrameUtil and UnitFrameUtil.UpdateUnitPvPIndicator then
		if not self.gamePvp then self.gamePvp = self.gameHolder:CreateTexture(nil, "OVERLAY", nil, 2) end
		self.gamePvpAt = def
	elseif self.gamePvp then
		self.gamePvpAt = nil
		self.gamePvp:Hide()
	end
	-- (Its band behind the name, where the game's own has one: your target's frame, your focus's.)
	local bandW, bandH
	if def and def.band then bandW, bandH = L.AtlasSize(L.GAME_BAND.atlas) end
	if bandW then
		local _, k = self:GameScale()
		if not self.gameBand then self.gameBand = self.gameHolder:CreateTexture(nil, "BACKGROUND") end
		local band = self.gameBand
		P.Turn(band, def.flip)
		band:SetAtlas(L.GAME_BAND.atlas)
		band:SetSize(bandW * k, bandH * k)
		band:ClearAllPoints()
		local top = -(L.GAME_BAND.top - def.at[2]) * k
		if def.flip then
			self:At(band, "TOPLEFT", (L.GAME_BAND.right - def.at[1]) * k, top)
		else
			self:At(band, "TOPRIGHT", (def.frame[1] - L.GAME_BAND.right - def.at[1]) * k, top)
		end
		band:Show()
	elseif self.gameBand then
		self.gameBand:Hide()
	end
	-- (Each bar cut to its window by the game's own mask, as the game's: unmasked, its rect covers the art's lines.)
	local art, k = nil, 1
	if framed then art, k = self:GameScale() end
	self.gameDef, self.gameK = art, k   -- (the portrait reads them: Portrait.Framed)
	for _, id in ipairs(BAR_IDS) do
		local bar = self.bars[id]
		if bar then self:MaskBar(bar, art and art[id], k, art and art.flip) end
	end
	local was = self.gameFramed
	self.gameFramed = framed
	if self.cost then self.cost:SetShown(not framed) end   -- (the game's art has no room for the mark)
	if was ~= framed and self.unit then self:UpdateName() end   -- (its name whole in the game's art, ours cut)
	if ns.Portrait then ns.Portrait.Framed(self) end
	if ns.Glow then ns.Glow.Dress(self, framed, art, k) end
	self:DressFill()
end

-- A bar's fill and track cut by the game's mask, or let go of it (nil). `at` is the bar's measures in the game's art,
-- its mask { atlas, x, y } from the bar's top left, in the game's units; k of ours a unit.
-- On art turned left for right (`flip`: L.GameArt) the mask isn't turned: a mirrored mask on a bar cut the bar away
-- whole in game. Where its solid part is a plain rectangle (`window`), a plain rectangle of ours stands for it, as
-- far in from the bar's right end as the window is from its left unturned: it cuts the mirror of what the game's
-- cuts. Else the game's mask stands that far in, whole.
function Plate:MaskBar(bar, at, k, flip)
	local def = at and at.mask
	local width, height, file
	if def then width, height, file = L.AtlasSize(def[1]) end
	local mask = bar.gameMask
	if width then
		if not mask then
			mask = bar:CreateMaskTexture()
			bar.gameMask = mask
		end
		local w, window = def.w or width, def.window
		mask:ClearAllPoints()
		if flip and window then
			-- (Turned, a mask whose window is a plain rectangle: a plain rectangle of ours, the mirror of that window.
			-- The game's own file, stood for the mirror, cut the health bar short of its window's start in game.)
			mask:SetTexture(SOLID, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetTexCoord(0, 1, 0, 1)
			mask:SetSize((window[2] - window[1]) * k, (window[4] - window[3]) * k)
			mask:SetPoint("TOPLEFT", bar, "TOPLEFT", (at[2] - def[2] - window[2]) * k, (def[3] - window[3]) * k)
		else
			-- (As the game makes its masks: past the mask's edge everything is cut, CLAMPTOBLACKADDITIVE, set with its
			-- file; then its atlas, which cuts its own part of the file. Sized as the game sizes it where it does.)
			mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAtlas(def[1])
			mask:SetSize(w * k, (def.h or height) * k)
			mask:SetPoint("TOPLEFT", bar, "TOPLEFT", (flip and at[2] - def[2] - w or def[2]) * k, def[3] * k)
		end
		if not bar.masked then
			bar.masked = true
			bar.fill:AddMaskTexture(mask)
			bar.trough:AddMaskTexture(mask)
			for _, t in ipairs(bar.over or {}) do t:AddMaskTexture(mask) end
		end
	elseif mask and bar.masked then
		bar.masked = false
		bar.fill:RemoveMaskTexture(mask)
		bar.trough:RemoveMaskTexture(mask)
		for _, t in ipairs(bar.over or {}) do t:RemoveMaskTexture(mask) end
	end
end

-- What is drawn over a bar (healing to come, a shield, a hit's flash) wears the bar's mask too, as the game's own heal
-- prediction wears its health's: never over the art's lines or the shadow inside them.
function P.Over(bar, ...)
	local list = bar.over or {}
	bar.over = list
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		list[#list + 1] = t
		if bar.masked then t:AddMaskTexture(bar.gameMask) end
	end
end

-- A bar wearing the game's fill `atlas` (one picture: never tiled across).
function Plate:FillWith(bar, atlas)
	if bar.atlas == atlas then return end
	bar.atlas, bar.shyR = atlas, nil
	bar:SetStatusBarTexture(atlas)
	bar.fill = bar:GetStatusBarTexture()
	bar.fill:SetHorizTile(false)
end

-- The bars' fill as worn: the game's (its frame's own health fill, and its power's by kind: UpdatePower) in their own
-- colors, or ours (the hatch; the power in your color).
function Plate:DressFill()
	local fill, game = self:Worn("fill")
	local want = fill == "game" and game or false
	if self.gameFill == want then return end
	self.gameFill = want
	for _, id in ipairs(BAR_IDS) do
		local bar = self.bars[id]
		if bar then
			bar.atlas, bar.shyR = nil, nil
			-- (The game's bars have no track: what is missing shows the art's window behind.)
			bar.trough:SetShown(not want)
			if want then
				Skin.Unhatch(bar)
				if id == "health" then self:FillWith(bar, L.GAME_FILL:format(L.Atlas(want), "Health")) end
			else
				Skin.HatchBar(bar)
				bar.fill = bar:GetStatusBarTexture()
				if id == "power" and not self.layout.powerLine then UI.Tint(bar.fill, Theme.Accent) end
			end
		end
	end
	if self.toned then self.toned[1] = nil end   -- (another fill: told its color whatever the last wore)
	if self.unit and UnitExists(self.unit) then
		self:UpdateTone()
		self:UpdatePower()
	end
end

local ON_COMBO = { raidTarget = L.COMBO.rise }   -- lifts the raid mark onto the combo riser
local MARK_BITS = { raidTarget = 1, leader = 2, masterLooter = 4, readyCheck = 8, voice = 16 }
-- Where on a round portrait's ring a mark sits (Portrait.Spot): the crown on its upper side toward the frame's end, as
-- the level's circle is on its foot; the looter's mark beside it, toward the top.
local ON_RING = { leader = 135, masterLooter = 103 }
local NO_RING = {}
-- A place's corner of the frame: its point, and how far across and down the frame that is (a share). A mark on a
-- portrait's ring goes by the frame's top left, as the ring is placed.
local CORNER = {
	edge_top = { "TOP", 0.5, 0 }, edge_top_left = { "TOPLEFT", 0, 0 }, edge_top_right = { "TOPRIGHT", 1, 0 },
	edge_bottom = { "BOTTOM", 0.5, 1 }, edge_bottom_left = { "BOTTOMLEFT", 0, 1 }, edge_bottom_right = { "BOTTOMRIGHT", 1, 1 },
	center = { "CENTER", 0.5, 0.5 }, ring = { "TOPLEFT", 0, 0 },
}

-- Laid out only when the marks shown, the combo riser or the width changed since the last time.
function Plate:ArrangeMarks()
	local m, owner = self.marks, self.owner
	if not m.raidTarget then return end
	local combo = self.combo ~= nil and self.combo:IsShown()
	local bits = combo and 32 or 0
	for id, mark in pairs(m) do
		if mark:IsShown() then bits = bits + (MARK_BITS[id] or 64) end
	end
	if bits == self.markBits and self.width == self.markWidth then return end
	self.markBits, self.markWidth = bits, self.width
	local present = self.markPresent or {}
	self.markPresent = present
	wipe(present)
	for id, mark in pairs(m) do
		if mark:IsShown() then present[id] = mark.aspect or 1 end
	end
	local spots = L.Marks(self.layout, self.width, present, nil, combo and ON_COMBO or nil)
	-- On a round portrait the crown and the looter's mark sit on its ring, as the game's frames of old held them.
	local spot = ns.Portrait and ns.Portrait.Spot
	for id, degrees in pairs(spot and ON_RING or NO_RING) do
		local at = spots[id]
		local x, y = nil, nil
		if at then x, y = spot(self, degrees, true) end
		if x then at[1], at[2], at.ring = x, y, true end
	end
	-- (Each from the corner of the frame it stands by, so it keeps its place there as the frame is sized.)
	local width, height = self.width, self.layout.height
	for _, def in ipairs(self.layout.marks) do
		local at, mark = spots[def.id], m[def.id]
		if at and mark then
			local corner = at.ring and CORNER.ring or CORNER[def.location]
			mark:ClearAllPoints()
			mark:SetPoint("CENTER", owner, corner[1], at[1] - corner[2] * width, corner[3] * height - at[2])
			mark:SetSize(at[3], at[4])
		end
	end
end

-- Showing a unit

-- (UNIT_AURA is heard only for a unit whose class line may say a form: Plate:WatchAuras.)
local UNIT_EVENTS = {
	"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
	"UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_CLASSIFICATION_CHANGED", "UNIT_FACTION", "UNIT_CONNECTION",
	"UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_FLAGS", "INCOMING_RESURRECT_CHANGED",
}
-- For a layout with signals.
local SIGNAL_EVENTS = { "UNIT_THREAT_SITUATION_UPDATE", "UNIT_IN_RANGE_UPDATE" }
-- For one of a raid's cells: its health's words say who is away.
local CELL_EVENTS = { "PLAYER_FLAGS_CHANGED" }
-- Events that can change who the frame shows, or its marks.
local WORLD_EVENTS = {
	"PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_PET", "GROUP_ROSTER_UPDATE",
	"PARTY_LEADER_CHANGED", "PARTY_LOOT_METHOD_CHANGED", "RAID_TARGET_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_ROLES_ASSIGNED",
	"READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED",
}
-- The unit may be someone else after these: per-unit memory is cleared.
local NEW_UNIT = {
	PLAYER_ENTERING_WORLD = true, PLAYER_TARGET_CHANGED = true, PLAYER_FOCUS_CHANGED = true, UNIT_PET = true,
	GROUP_ROSTER_UPDATE = true,
}
-- A new target or focus is someone else only on the frames that follow it; on the others only the
-- brackets round your target among the party can change.
local FOLLOWS = {
	PLAYER_TARGET_CHANGED = { target = true, targettarget = true },
	PLAYER_FOCUS_CHANGED = { focus = true },
	UNIT_TARGET = { targettarget = true },   -- your target turned to someone else
}

-- The game's own events, heard once for every plate: each goes to the plates awake that it can change. A pet
-- come or gone goes to its owner's plate and its own (`master`), nobody else's.
local world
local World = Shy.Clocked("frames: your group and target", function(_, event, arg1, arg2, arg3)
	if event == "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED" then P.Heard(arg1, arg2, arg3) end
	local whose = event == "UNIT_PET" and not Secret(arg1) and arg1 or nil
	for i = 1, #plates do
		local plate = plates[i]
		if plate.awake and (not whose or plate.unit == whose or plate.master == whose) then
			plate:OnEvent(event, arg1, arg2, arg3)
		end
	end
end)

-- No unit events fire for "targettarget": while its frame is up its health and power are read a few times a second.
-- Someone else there is drawn whole (UNIT_TARGET says so at once; this is for whoever turns unsaid).
local function Poll(self)
	local unit = self.unit
	if not (self.awake and unit and UnitExists(unit)) then return end
	-- (Who it is kept from us: drawn whole once, then only its numbers. UNIT_TARGET still says when it turns.)
	local guid = UnitGUID(unit)
	if Secret(guid) then guid = false end
	if guid ~= self.polledAs then
		self.polledAs = guid
		self:Update()
		return
	end
	self:UpdateHealth()
	self:UpdatePower()
end

-- `unit` nil: nobody (a raid's cell the game has handed to no one). It listens to nothing until it has someone.
function Plate:SetUnit(unit)
	self:Sleep()
	self.unit = unit
	self.guid, self.me = nil, nil
	if not unit then
		self.petUnit, self.master = nil, nil
		return
	end
	local seat = unit:match("^party(%d)$")
	self.petUnit = seat and "partypet" .. seat or nil
	self.master = unit == "pet" and "player" or nil
	if not world then
		world = CreateFrame("Frame")
		for _, event in ipairs(WORLD_EVENTS) do world:RegisterEvent(event) end
		world:SetScript("OnEvent", World)
		Shy.Entered(world)
	end
	-- (A frame the game won't tell of is taken for shown.)
	local shown = self.owner:IsVisible()
	if Secret(shown) or shown then self:Wake() end
	self:Update(true)
end

-- Its frame came on screen: its unit's events are listened for.
function Plate:Wake()
	local unit = self.unit
	if self.awake or not unit then return end
	self.awake = true
	local events = self.events
	for _, event in ipairs(UNIT_EVENTS) do events:RegisterUnitEvent(event, unit) end
	if self.layout.signals then
		for _, event in ipairs(SIGNAL_EVENTS) do events:RegisterUnitEvent(event, unit) end
	end
	if self.layout.cell then
		for _, event in ipairs(CELL_EVENTS) do events:RegisterUnitEvent(event, unit) end
	end
	if unit == "target" then
		-- Combo points are the player's power, shown on the target.
		events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "target", "player")
		events:RegisterUnitEvent("UNIT_DISPLAYPOWER", "target", "player")   -- a druid entering or leaving cat form
	end
	-- Who your target's target is the game does say: UNIT_TARGET on your target draws the new one at once.
	if unit == "targettarget" then
		events:RegisterUnitEvent("UNIT_TARGET", "target")
		local read = self.pollRead
		if not read then
			read = Shy.Clocked("frames: your target's target", function() Poll(self) end)
			self.pollRead = read
		end
		self.polledAs = nil
		self.poll = C_Timer.NewTicker(POLL, read)
	end
	self.aurasHeard = nil
	self:WatchAuras()
end

-- Its frame went: nothing is listened for until it is back (it is drawn anew then).
function Plate:Sleep()
	if self.hoveredBar then self:SetHoveredBar(nil) end
	if not self.awake then return end
	self.awake = nil
	self.aurasHeard = nil
	self.events:UnregisterAllEvents()
	if self.poll then
		self.poll:Cancel()
		self.poll = nil
	end
end

-- A druid's form is a buff, and the class line says it: the unit's buffs are listened to only for a druid.
function Plate:WatchAuras()
	if not self.awake then return end
	local want = false
	if self.texts.class then
		local _, class = UnitClass(self.unit)
		want = not Secret(class) and class == "DRUID"   -- (a class the game keeps says no form: Units.DruidForm)
	end
	if want == (self.aurasHeard == true) then return end
	self.aurasHeard = want
	if want then
		self.events:RegisterUnitEvent("UNIT_AURA", self.unit)
	else
		self.events:UnregisterEvent("UNIT_AURA")
	end
end

-- Shown this very moment and drawn for it (the frame's OnShow): the game's word of the same new unit, a moment
-- later, has nothing to add.
function Plate:Shown()
	local guid = self.unit and UnitGUID(self.unit)
	self.shownAt = GetTime()
	if Secret(guid) then self.shownAs = nil else self.shownAs = guid end
end

local HANDLERS = {
	UNIT_HEALTH = "UpdateHealth", UNIT_MAXHEALTH = "UpdateHealth", UNIT_CONNECTION = "UpdateHealth",
	UNIT_FLAGS = "UpdateHealth", INCOMING_RESURRECT_CHANGED = "UpdateHealth", PLAYER_FLAGS_CHANGED = "UpdateHealth",
	UNIT_HEAL_PREDICTION = "UpdateHeals", UNIT_ABSORB_AMOUNT_CHANGED = "UpdateShield",
	UNIT_THREAT_SITUATION_UPDATE = "UpdateEdge", UNIT_IN_RANGE_UPDATE = "UpdateReach",
	UNIT_POWER_UPDATE = "UpdatePower", UNIT_POWER_FREQUENT = "UpdatePower", UNIT_MAXPOWER = "UpdatePower",
	UNIT_NAME_UPDATE = "UpdateName",
	UNIT_LEVEL = "UpdateClass", UNIT_CLASSIFICATION_CHANGED = "UpdateClass",
}

function Plate:OnEvent(event, arg1, arg2, arg3)
	local unit = self.unit
	if event == "READY_CHECK" or event == "READY_CHECK_CONFIRM" then
		self:ReadReady()
		if UnitExists(unit) then self:UpdateMarks() end
	elseif event == "READY_CHECK_FINISHED" then
		C_Timer.After(READY_LINGER, function()
			if not self.unit then return end
			self:ReadReady()
			if UnitExists(self.unit) then self:UpdateMarks() end
		end)
	elseif event == "VOICE_CHAT_CHANNEL_MEMBER_SPEAKING_STATE_CHANGED" then
		-- (Who speaks is kept once for all: World. One of a raid's cells has no mark for it.)
		if self.marks.voice and UnitExists(unit) then self:UpdateMarks() end
	elseif not UnitExists(unit) then
		-- Whoever held the seat left: the test party's member has it again.
		if self.sample then self:Sample(self.sample) end
		return
	elseif event == "UNIT_POWER_FREQUENT" and arg1 == "player" and unit == "target" then
		-- Your energy or mana moving changes nothing on the target: only a combo point does.
		if Secret(arg2) or arg2 == "COMBO_POINTS" then self:UpdateMarks() end
	elseif FOLLOWS[event] then
		if FOLLOWS[event][unit] then
			-- (Its frame came on screen for this very unit a moment ago, and drew it: once is enough.)
			local drawn = false
			if self.shownAt == GetTime() then
				local guid = UnitGUID(unit)
				drawn = not Secret(guid) and guid ~= nil and guid == self.shownAs
			end
			self.shownAt = nil
			if not drawn then self:Update(true) end
		elseif event == "PLAYER_TARGET_CHANGED" then
			self:UpdateBrackets()
		end
	elseif event == "RAID_TARGET_UPDATE" then
		self:UpdateMarks()
	elseif event == "PLAYER_LEVEL_UP" then
		self:UpdateClass()   -- your level, and so every level's color in the class line
	elseif HANDLERS[event] then
		self[HANDLERS[event]](self)
		if event == "UNIT_CLASSIFICATION_CHANGED" then self:UpdateEdge() end
	elseif event == "UNIT_DISPLAYPOWER" then
		self:UpdateForm()
		self:UpdatePower()
		self:UpdateClass()
		if unit == "target" then self:UpdateMarks() end
	elseif event == "UNIT_FACTION" then
		self:Update()   -- friend or foe changed: colors, health text format
	elseif event == "UNIT_AURA" then
		self:Soon()
	elseif event == "GROUP_ROSTER_UPDATE" and self:Same() then
		-- A group's roster changes often, and mostly elsewhere: a frame that holds who it held reads only what the
		-- roster can change on them (their role, the marks of who leads, a group's number by your name).
		self:UpdateRole()
		if not self.layout.cell then self:UpdateName() end
		self:UpdateMarks()
		if self.petUnit and (self:PetTrim() ~= nil) ~= (self.trimmed == true) then self:Arrange() end
		if (self.layout.short or self.layout.cell) and self:Earned() ~= (self.rects.power ~= nil) then self:Arrange() end
	else
		self:Update(NEW_UNIT[event])
	end
end

-- Whether the cell holds who it was last drawn for (never told for someone the game keeps to itself).
function Plate:Same()
	local guid = UnitGUID(self.unit)
	return not Secret(guid) and guid ~= nil and guid == self.guid
end

-- UNIT_AURA fires in bursts: read once, on the next frame. A druid's form is a buff.
-- The read is one function made once a plate: a fight brings a burst every frame.
function Plate:Soon()
	if self.soon or not self.texts.class then return end
	self.soon = true
	local read = self.soonRead
	if not read then
		read = Shy.Clocked("frames: a druid's form", function()
			self.soon = nil
			if UnitExists(self.unit) then self:UpdateClass() end
		end)
		self.soonRead = read
	end
	C_Timer.After(0, read)
end

function Plate:Update(newUnit)
	local unit = self.unit
	if not unit or not UnitExists(unit) then return end
	if newUnit then
		wipe(self.memory)
		self:WatchAuras()
		self:ReadReady()
		if self.combo then self.combo.points = nil end   -- so points already on a new target don't flash
		if self.portrait and ns.Portrait then ns.Portrait.Draw(self) end
		-- Who it holds (Plate:Same); for a raid's cell, whether that is you too (never out of your own reach).
		local guid = UnitGUID(unit)
		self.guid = not Secret(guid) and guid or nil
		if self.layout.cell then
			local me = UnitIsUnit(unit, "player")
			self.me = not Secret(me) and me == true
		end
		-- The mouse on it: keep its hovered bar current for the new unit.
		local frames = ns.Frames
		if frames and frames.hovered == self.owner and frames.hovered:IsMouseOver() then frames.SyncHover() end
	end
	self:UpdateForm()
	-- A pet's bar takes the end of its owner's health bar, or has given it back.
	if self.petUnit and (self:PetTrim() ~= nil) ~= (self.trimmed == true) then self:Arrange() end
	-- A group member's power line comes and goes with who they are (Plate:Earned).
	if self.layout.short and self.bars.power and self:Earned() ~= (self.rects.power ~= nil) then self:Arrange() end
	self:UpdateRole()
	self:UpdateName()
	self:UpdateHealth()
	self:UpdatePower()
	self:UpdateClass()
	self:UpdateEdge()
	self:UpdateReach()
	self:UpdateMarks()
end

function Plate:UpdateName()
	Texts.WriteName(self.texts.name, self.unit, self.layout.nameLimit, self.layout.first, self.gameFramed)
	self:UpdatePvP()
	-- (The game's band behind your target's name: in the unit's color as the game tints it.)
	local band = self.gameBand
	if band and band:IsShown() then
		local unit = self.unit
		-- (As the game's: told when the unit or its faction changes, so one that dies keeps its color; another unit
		-- in the frame, dead or not, is told afresh.)
		local guid = unit and UnitGUID(unit)
		local same = guid ~= nil and not issecretvalue(guid) and guid == band.guid
		band.guid = (guid ~= nil and not issecretvalue(guid)) and guid or nil
		local dead = same and UI.UnitDead(unit, true)
		local tapped = unit and not dead and UnitIsTapDenied(unit)
		if dead then
			-- left as it was
		elseif tapped and not issecretvalue(tapped) then
			local c = L.GAME_BAND.tapped
			band:SetVertexColor(c[1], c[2], c[3])
		elseif UnitSelectionColor and unit and UnitExists(unit) then
			local r, g, b = UnitSelectionColor(unit)
			if not issecretvalue(r) then band:SetVertexColor(r, g, b) end
		end
	end
end

-- The faction's badge as the game's own frame shows it (L.GAME_PVP): the game's call picks the art and shows it or
-- not; it stands where the game's does, at the game's size.
function Plate:UpdatePvP()
	local t, def = self.gamePvp, self.gamePvpAt
	if not (t and def and self.gameFramed and self.unit and UnitExists(self.unit)) then
		if t then t:Hide() end
		return
	end
	local elements = self.gamePvpElements
	if not elements or elements.pvpIcon ~= t then
		elements = { pvpIcon = t }
		self.gamePvpElements = elements
	end
	UnitFrameUtil.UpdateUnitPvPIndicator(elements, self.unit)
	local G = L.GAME_PVP
	local _, k = self:GameScale()
	-- (Its atlas's own size, the one the game's call picked: at the game's scale for the badge, and ours. A secret
	-- unit's badge keeps the size the call gave it.)
	local atlas = t:GetAtlas()
	local width, height
	if atlas and not issecretvalue(atlas) then width, height = L.AtlasSize(atlas) end
	if width then t:SetSize(width * G.scale * k, height * G.scale * k) end
	local x = def.level == "left" and G.side.left * G.scale or def.frame[1] - G.side.right * G.scale
	t:ClearAllPoints()
	self:At(t, "TOP", (x - def.at[1]) * k, -(G.top * G.scale - def.at[2]) * k)
end

-- Hover state per bar (health, power, druid, or "frame" when hoverScope == "frame").
local HEALTH_OPTS, POWER_OPTS = {}, {}

local function MouseOverRegion(region)
	if not region then return false end
	local shown = region:IsShown()
	if Secret(shown) or not shown then return false end
	local over = region:IsMouseOver()
	return not Secret(over) and over == true
end

function Plate:HealthHovered()
	local bar = self.hoveredBar
	return bar == "health" or bar == "frame"
end

function Plate:PowerHovered()
	local bar = self.hoveredBar
	return bar == "power" or bar == "frame"
end

function Plate:DruidHovered()
	local bar = self.hoveredBar
	return bar == "druid" or bar == "frame"
end

function Plate:SyncHover()
	local rects, bars = self.rects, self.bars
	local bar = nil
	if rects then
		if ns.T.db.hoverScope == "frame" then
			if MouseOverRegion(self.owner) or (rects.health and MouseOverRegion(bars.health))
				or (rects.power and MouseOverRegion(bars.power)) or (rects.druid and MouseOverRegion(bars.druid)) then
				bar = "frame"
			end
		else
			if rects.druid and MouseOverRegion(bars.druid) then
				bar = "druid"
			elseif rects.power and MouseOverRegion(bars.power) then
				bar = "power"
			elseif rects.health and MouseOverRegion(bars.health) then
				bar = "health"
			end
		end
	end
	self:SetHoveredBar(bar)
end

function Plate:SetHoveredBar(bar)
	local was = self.hoveredBar
	if bar == was then return end
	self.hoveredBar = bar
	local unit, s = self.unit, self.sample
	if (s and not (unit and UnitExists(unit))) or self.layout.short or was == "frame" or bar == "frame" then
		self:RefreshTexts()
		return
	end
	if not (unit and UnitExists(unit)) then return end
	if was == "health" or bar == "health" then
		self:WriteHealthWords()
		self:HurtOnly()
	end
	if was == "power" or bar == "power" or was == "druid" or bar == "druid" then
		self:WritePowerWords()
	end
end

-- What a frame says of health, for a unit and for an example alike: Health text on a frame (or healthHover while
-- pointed at), and in a group member's cell what T.db.cell.text / cell.hover asks.
function Plate:Says()
	local db = ns.T.db
	local short, mode = self.layout.short == true, db.healthText
	if short then
		if self:HealthHovered() and db.cell.hover and db.cell.hover ~= "off" then
			return false, db.cell.hover
		end
		local text = db.cell.text
		if text ~= "missing" then short, mode = false, text end
		return short, mode
	end
	if self:HealthHovered() and db.healthHover and db.healthHover ~= "off" then
		mode = db.healthHover
	end
	return false, mode
end

function Plate:WriteHealthWords()
	local unit = self.unit
	local db = ns.T.db
	local powerPreview = self.layout.short == true and self.hoveredBar == "power" and db.powerHover ~= "off"
	if powerPreview ~= (self.powerInHealth == true) then
		self.powerInHealth = powerPreview
		if self.healthSegs.told then self.healthSegs.told.hp = nil end
		self.healthSegs[1].shyPower = nil
	end
	if powerPreview then
		local opts = POWER_OPTS
		opts.mode, opts.hovered, opts.idle = db.powerHover, true, false
		opts.inkMode, opts.side, opts.splitFs, opts.restingMode, opts.segsFn = "power", "right", nil, nil, nil
		Texts.WritePower(self.healthSegs, unit, opts)
		return
	end
	local short, mode = self:Says()
	local opts = HEALTH_OPTS
	opts.side = self.healthSide or "right"
	opts.splitFs = self.splitOn and self.healthSplit or nil
	opts.restingMode = db.healthText
	Texts.WriteHealth(self.healthSegs, unit, short, mode, self.layout.cell, opts)
end

function Plate:WritePowerWords()
	local unit = self.unit
	local db = ns.T.db
	if self.rects and self.rects.power and not self.layout.powerLine and self.texts.power then
		local hovered = self:PowerHovered() and db.powerHover ~= "off"
		local opts = POWER_OPTS
		opts.mode = hovered and db.powerHover or db.powerText
		opts.hovered = hovered
		opts.idle = db.powerIdle
		opts.inkMode = db.powerInk
		opts.side = self.powerSide or "right"
		opts.splitFs = self.splitOn and self.powerSplit or nil
		opts.restingMode = db.powerText
		opts.segsFn = self.powerSegsFn
		if not opts.segsFn then
			opts.segsFn = function() return self:EnsurePowerSegs() end
			self.powerSegsFn = opts.segsFn
		end
		Texts.WritePower(self.powerSegs or self.texts.power, unit, opts)
	end
	if self.rects and self.rects.druid and self.texts.druid then
		Texts.WriteDruid(self.texts.druid, self:DruidHovered())
	end
end

function Plate:RefreshTexts()
	local unit, s = self.unit, self.sample
	if s and not (unit and UnitExists(unit)) then
		local db = ns.T.db
		if self.layout.short and self.hoveredBar == "power" and db.powerHover ~= "off" then
			Texts.WriteSamplePower(self.healthSegs, s, db.powerHover)
			if self.saidHidden ~= false then
				self.said:SetAlpha(1)
				self.saidHidden = false
			end
		else
			local short, mode = self:Says()
			Texts.WriteSampleHealth(self.healthSegs, s, short, mode, self.layout.cell)
			local hovered = self:HealthHovered() and (self.layout.short and db.cell.hover ~= "off" or db.healthHover ~= "off")
			local hidden = db.hurtOnly == true and not hovered and not self.layout.short and s.hp >= s.max
			if self.saidHidden ~= hidden then
				self.said:SetAlpha(hidden and 0 or 1)
				self.saidHidden = hidden
			end
		end
		return
	end
	if not (unit and UnitExists(unit)) then return end
	self:WriteHealthWords()
	self:HurtOnly()
	self:WritePowerWords()
end

-- (Healing to come and a shield go with it: what of them is wasted is measured against the health itself.)
function Plate:UpdateHealth()
	local unit = self.unit
	local hp, max = UnitHealth(unit), UnitHealthMax(unit)
	-- A layout may have health glide (`smooth`); never from whoever was in the frame before (`shown`: cleared
	-- with the plate's memory when the unit may be someone else).
	Tell(self.bars.health, hp, max, self.layout.smooth and self.memory.shown == true)
	self.memory.shown = true
	self:UpdateTone()
	self:Flash(hp, max)
	Texts.InkName(self.texts.name, unit, self.gameFramed)
	self:WriteHealthWords()
	self:HurtOnly()
	self:UpdateHeals()
	self:UpdateShield()
end

function Plate:UpdatePower()
	local unit, bar = self.unit, self.bars.power
	if bar and self.rects.power then
		Tell(bar, UnitPower(unit), UnitPowerMax(unit))
		if self.gameFill then
			-- The game's fill for the power's kind. (A kind the game keeps wears its mana's.)
			local _, token = UnitPowerType(unit)
			if Secret(token) or not token then token = "MANA" end
			self:FillWith(bar, PowerFill(L.Atlas(self.gameFill), token))
			Hue(bar, 1, 1, 1)
		elseif self.layout.powerLine then
			local kind = UnitPowerType(unit)
			if Secret(kind) then kind = nil end
			Hue(bar, Theme.Power(kind))
		end
	end
	if self.rects.druid then
		Tell(self.bars.druid, UnitPower("player", Enum.PowerType.Mana), UnitPowerMax("player", Enum.PowerType.Mana))
	end
	self:WritePowerWords()
	if self.layout.short and self.hoveredBar == "power" then self:WriteHealthWords() end
end

-- A druid changed form: lay out again if the mana bar came or went.
function Plate:UpdateForm()
	if self.bars.druid and self:Present().druid ~= (self.rects.druid ~= nil) then self:Arrange() end
end

function Plate:UpdateClass()
	-- (A portrait that holds the level in a circle of its own keeps it off the class line.)
	local apart = ns.Portrait and ns.Portrait.Level and ns.Portrait.Level(self) or false
	if self.texts.class then Texts.WriteClass(self.texts.class, self.unit, apart) end
end

-- Your health's numbers only once you're hurt (T.db.hurtOnly): the words' alpha from how full the health is,
-- set unread, since it may be secret. Hovering the bar reveals them even at full health; dead and offline always show.
function Plate:HurtOnly()
	local unit, said = self.unit, self.said
	local db = ns.T.db
	local hovered = (self:HealthHovered() and db.healthHover ~= "off")
		or (self.layout.short and self.hoveredBar == "power" and db.powerHover ~= "off")
	local hide = db.hurtOnly and not hovered and not self.layout.short and unit ~= nil
	if hide then
		local dead, offline = UI.UnitDead(unit, true), Units.Offline(unit)
		hide = not (Secret(dead) or dead or Secret(offline) or offline)
	end
	if hide then
		local hp, max, secret = Units.Health(unit)
		if secret then
			said:SetAlpha(UnitHealthPercent(unit, true, UI.HurtCurve()))
			self.saidHidden = true
		else
			local hidden = type(hp) == "number" and type(max) == "number" and max > 0 and hp >= max
			if self.saidHidden ~= hidden then
				said:SetAlpha(hidden and 0 or 1)
				self.saidHidden = hidden
			end
		end
	elseif self.saidHidden ~= false then
		said:SetAlpha(1)
		self.saidHidden = false
	end
	-- In the game's own art the dead say so as its frames do: its word on the health bar's middle, in its small gold
	-- letters (TargetFrame's DeadText), our words aside. (Dead is never secret.)
	local dead = self.gameFramed and unit ~= nil and UI.UnitDead(unit, true)
	if dead then
		local word = self.gameDead
		if not word then
			word = self.overlay:CreateFontString(nil, "OVERLAY")
			word:SetPoint("CENTER", self.bars.health, "CENTER")
			self.gameDead = word
		end
		-- (Dressed as it comes, and again only at another size: each health event while dead finds it so.)
		local k = self.gameK or 1
		if not word.on or word.k ~= k then
			local font = GameFontNormalSmall
			local file, size, flags
			if font then file, size, flags = font:GetFont() end
			if file and size then word:SetFont(file, size * k, flags or "") end
			word:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
			word:SetText(DEAD)
			word:Show()
			word.on, word.k = true, k
		end
		said:SetAlpha(0)
		self.saidHidden = nil   -- (given back by the next look at it)
	elseif self.gameDead and self.gameDead.on then
		self.gameDead.on = false
		self.gameDead:Hide()
	end
end

-- Edge color: a rank's own (gold for an elite or boss, silver for a rare, as the level's tab), and ember with a
-- light crossing it round a party member an enemy is on. The combo riser's edge matches.
function Plate:UpdateEdge()
	local kind = UnitClassification(self.unit)
	local color = Theme.CLASSIFICATION[kind == "worldboss" and "elite" or kind] or Skin.colors.metal
	if self.alarm then
		local hunted = self:Hunted()
		if hunted then color = EMBER end
		-- (A raid's tank is hunted all fight long: its edge says so, and the light is kept for whoever shouldn't be.)
		self:Alarm((hunted and not (self.layout.cell and self.tank)) and true or false)
	end
	-- The palette's tables change in place with the theme, so the same table needs no second telling.
	if color == self.edgeColor then return end
	self.edgeColor = color
	UI.SetBorder(self.house, color)
	if self.combo then UI.SetBorder(self.combo, color) end   -- the riser is the plate's: its edge too
end

-- Healing to come: a bar past the end of the health someone has, and its twin in the fold, told the same.
-- The fold is the room there isn't: what a bar has no room left for past the health's end is cut by the
-- bar's own end, and that much shows back over the health instead, from the bar's far end toward its start
-- (the fold's bars run the other way, in a window that is the health's own fill). So healing to come is
-- always as long as it is, wherever the health stands, and always on the health's end: at half health all
-- of it past the fill, at full health all of it back over the end of the health, and in between some of each,
-- to either side of that end. What is over the health is what would be wasted. The game may keep every
-- number: the bars take them unread.
-- `texture`: the bar's own (nil: the hatched one every bar here wears).

function Plate:NewHeal(texture)
	local level = self.owner:GetFrameLevel()
	local bar = CreateFrame("StatusBar", nil, self.bars.health)
	local back = CreateFrame("StatusBar", nil, self.fold)
	for _, b in ipairs({ bar, back }) do
		if texture then b:SetStatusBarTexture(texture) else Skin.HatchBar(b) end
		b.fill = b:GetStatusBarTexture()
		b:SetMinMaxValues(0, 1)
		b:SetValue(0)
		b:Hide()
		P.Over(self.bars.health, b.fill)
	end
	back:SetReverseFill(true)
	bar:SetFrameLevel(level + LEVELS.heal)
	back:SetFrameLevel(level + LEVELS.fold)
	bar.back = back
	return bar
end

-- As wide and tall as the health bar, so a share of health is as long on it. One out of sight waits: it is sized
-- as it comes (`now`: Plate:FillHeal).
function Plate:SizeHeal(bar, rect, now)
	if not (bar.on or now) then return end
	local width, height = rect[3], rect[4]
	if bar.shyW == width and bar.shyH == height then return end
	bar.shyW, bar.shyH = width, height
	bar:SetSize(width, height)
	bar.back:SetSize(width, height)
	if bar.half then bar.half:SetSize(width * STOP.half, height) end
end

-- Where a bar starts: on the end of the one before it (`after`; nil: the health's own end). Its twin, from
-- the bar's far end or on the one before's twin. Told again only when that changes.
function Plate:HangHeal(bar, after)
	local was = bar.after
	if was == (after or false) then return end
	bar.after = after or false
	local health = self.bars.health
	bar:ClearAllPoints()
	bar:SetPoint("LEFT", after and after.fill or health.fill, "RIGHT", 0, 0)
	bar.back:ClearAllPoints()
	bar.back:SetPoint("RIGHT", after and after.back.fill or health, after and "LEFT" or "RIGHT", 0, 0)
	if bar.half then self:HangHalf(bar) end
end

function Plate:HangHalf(bar)
	local after = bar.after
	bar.half:ClearAllPoints()
	bar.half:SetPoint("LEFT", after and after.fill or self.bars.health.fill, "RIGHT", 0, 0)
end

-- `glide`: the bar eases to the value (the game's own easing; it takes secrets too). `on`: shown, so a bar
-- told again as it stands costs nothing more.
function Plate:FillHeal(bar, value, max, glide)
	if bar.stops and not bar.half then self:BuildStop(bar) end
	Fill(bar, value, max, glide)
	Fill(bar.back, value, max, glide)
	if bar.half then Fill(bar.half, value, max, glide) end
	if bar.on then return end
	bar.on = true
	self:SizeHeal(bar, self.rects.health, true)
	bar:Show()
	bar.back:Show()
end

function Plate:ToneHeal(bar, r, g, b, a)
	bar:SetStatusBarColor(r, g, b, a)
	bar.back:SetStatusBarColor(r, g, b, a)
end

-- Your own: mint where it lands, soft red where it would be wasted.
function Plate:ToneOwn()
	local mine, good, bad = self.heals[2], UI.colors.good, UI.colors.bad
	mine:SetStatusBarColor(good[1], good[2], good[3], OWN.lands)
	mine.back:SetStatusBarColor(bad[1], bad[2], bad[3], OWN.wasted)
end

function Plate:DropHeal(bar)
	if not bar.on then return end
	bar.on = false
	bar:Hide()
	bar.back:Hide()
	if bar.half then bar.half:SetValue(0) end
end

-- Too much wasted: the bar's end lights gold. Nothing is compared, the frames do it. A bar `half` as wide as
-- your heal's, hung where it is, ends half way along it. A window from the bar's start to a little short of
-- that end holds a light standing on the bar's own end. So the light shows only once half way along your heal
-- is past the end of the health: once more than half of it would be wasted. The line comes first; the glow
-- behind it, in a window cut shorter by its width, comes in as more of it would be wasted. Built when your own
-- heal first lands on the frame (`stops`): a frame you never heal pays nothing.
local function Gate(self, half, short)
	local health = self.bars.health
	local gate = CreateFrame("Frame", nil, health)
	gate:SetClipsChildren(true)
	gate:SetFrameLevel(self.owner:GetFrameLevel() + LEVELS.stop)
	gate:SetPoint("TOPRIGHT", half:GetStatusBarTexture(), "TOPRIGHT", -short, 0)
	-- (from before the bar's start, so the window is never turned inside out)
	gate:SetPoint("BOTTOMLEFT", health, "BOTTOMLEFT", -(short + 1), 0)
	return gate
end

local function Light(gate, health, width)
	local light = gate:CreateTexture(nil, "ARTWORK")
	light:SetPoint("TOPRIGHT", health, "TOPRIGHT", 0, 0)
	light:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 0, 0)
	light:SetWidth(width)
	return light
end

function Plate:BuildStop(mine)
	local health = self.bars.health
	local half = CreateFrame("StatusBar", nil, health)
	half:SetStatusBarTexture(SOLID)
	half:SetAlpha(0)
	half:SetMinMaxValues(0, 1)
	half:SetValue(0)
	mine.half = half
	local rect = self.rects and self.rects.health
	if rect then half:SetSize(rect[3] * STOP.half, rect[4]) end
	self:HangHalf(mine)
	local gold = UI.colors.alert
	local line = Light(Gate(self, half, STOP.line + 1), health, STOP.line)
	line:SetColorTexture(gold[1], gold[2], gold[3], 1)
	local glowGate = Gate(self, half, STOP.width + 1)
	local glow = Light(glowGate, health, STOP.width)
	glow:SetColorTexture(1, 1, 1, 1)
	glow:SetGradient("HORIZONTAL", CreateColor(gold[1], gold[2], gold[3], 0), CreateColor(gold[1], gold[2], gold[3], STOP.glow))
	P.Over(health, line, glow)
	self.stop, self.stopGlow = line:GetParent(), glowGate
end

-- What a sample `s` wears that nobody else may have asked for yet, made ahead at rest (Frames.lua, in its turn):
-- your own heal's stop, and the heals over time (Hots.lua). The screen arranged then makes none of it.
function Plate:SampleAhead(s)
	local mine = self.heals and self.heals[2]
	if s.mine and mine and mine.stops and not mine.half then self:BuildStop(mine) end
	if s.hots and self.MendAhead then self:MendAhead() end
end

-- Incoming heals: others' first, then your own. They start where what stands before them ends (`healStart`:
-- the last segment of healing over time, Hots.lua, which always starts on the health's own end so nothing
-- stands between the health and it; nil: the health's own end). `healChain`: your own starts on the end of
-- others' (else where theirs does).

function Plate:HangHeals()
	local others, mine = self.heals[1], self.heals[2]
	local start = self.healStart
	self:HangHeal(others, start)
	self:HangHeal(mine, self.healChain and others or start)
end

-- The game splits what is coming into yours and others', even when it keeps the numbers: no arithmetic here.
local predict
local function Coming(unit)
	if not predict then
		predict = CreateUnitHealPredictionCalculator()
		predict:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MaximumHealth)
	end
	UnitGetDetailedHealPrediction(unit, "player", predict)
	local _, own, rest = predict:GetIncomingHeals()
	return own, rest
end

function Plate:UpdateHeals()
	local unit = self.unit
	local others, mine = self.heals[1], self.heals[2]
	local own, rest = Coming(unit)
	local max = UnitHealthMax(unit)
	if Secret(own, rest, max) then
		-- A heal of nothing draws nothing.
		self.healChain = true
		self:HangHeals()
		self:FillHeal(others, rest, max)
		self:FillHeal(mine, own, max)
		return
	end
	self.healChain = rest > 0
	if max <= 0 or own + rest <= 0 then
		self:DropHeal(others)
		self:DropHeal(mine)
		return
	end
	self:HangHeals()
	if rest > 0 then self:FillHeal(others, rest, max) else self:DropHeal(others) end
	if own > 0 then self:FillHeal(mine, own, max) else self:DropHeal(mine) end
end

-- The shield left on them, against their whole health. Both numbers may be the game's to keep: they go to the
-- bar unread.
-- The shield, told only when what it shows changed (a secret is always told: it can't be compared).
-- No shield, no bar: an empty bar still draws its leading line a pixel wide on the health's end.
local function Shield(shield, value, most)
	shield:SetMinMaxValues(0, most)
	shield:SetValue(value)
	shield.on = Secret(value) or value > 0
	shield:SetShown(shield.on)
end

-- The shield is the health bar's width, and its stripes tile by the bar's own size. Told while there is one.
function Plate:SizeShield()
	local shield, rect = self.shield, self.rects and self.rects.health
	if not (shield.on and rect) then return end
	local width, height = rect[3], rect[4]
	if shield.shyW == width and shield.shyH == height then return end
	shield.shyW, shield.shyH = width, height
	shield:SetWidth(width)
	shield.stripes:SetTexCoord(0, width / SHIELD.tile, 0, height / SHIELD.tile)
end

function Plate:TellShield(value, most)
	Shield(self.shield, value, most)
	self:SizeShield()
end

function Plate:UpdateShield()
	local unit, shield = self.unit, self.shield
	local absorb, max = UnitGetTotalAbsorbs(unit), UnitHealthMax(unit)
	if Secret(absorb, max) then
		self.shieldAt, self.shieldOf = nil, nil
		self:TellShield(absorb, max)
		return
	end
	if absorb == nil or max == nil or max <= 0 then absorb, max = 0, 1 end
	if absorb == self.shieldAt and max == self.shieldOf then return end
	self.shieldAt, self.shieldOf = absorb, max
	self:TellShield(absorb, max)
end

-- Marks on the edges

local speaking = {}   -- GUID -> speaking in voice chat now

function P.Heard(member, channel, isSpeaking)
	if Secret(member, channel, isSpeaking) then return end
	local guid = C_VoiceChat.GetMemberGUID(member, channel)
	if not Secret(guid) and guid then speaking[guid] = isSpeaking or nil end
end

-- Ready check marks show only to a leader or assistant.
function Plate:ReadReady()
	self.ready = nil
	local leads, assists = UnitIsGroupLeader("player"), UnitIsGroupAssistant("player")
	if not Secret(leads, assists) and (leads or assists) then
		local status = GetReadyCheckStatus(self.unit)
		if not Secret(status) then self.ready = status end
	end
end

local READY_ART = { ready = READY_CHECK_READY_TEXTURE, notready = READY_CHECK_NOT_READY_TEXTURE, waiting = READY_CHECK_WAITING_TEXTURE }

-- 0 for you, 1-4 for party members, nil for anyone else (matches GetLootMethod's party index).
local function GroupSeat(unit)
	if unit == "player" then return 0 end
	return tonumber(unit:match("^party(%d)$"))
end

-- 0 below the i-th of five points, 1 from it on.
local comboCurves = {}
local function ComboCurve(i)
	if not comboCurves[i] then
		local curve = C_CurveUtil.CreateCurve()
		curve:SetType(Enum.LuaCurveType.Linear)
		local at = (i - 0.5) / L.COMBO.count
		curve:AddPoint(0, 0)
		curve:AddPoint(at - 0.001, 0)
		curve:AddPoint(at, 1)
		curve:AddPoint(1, 1)
		comboCurves[i] = curve
	end
	return comboCurves[i]
end

-- OnUpdate while anything is animating: a fading flash on a new point, and a gleam crossing the row at full points.
local function ComboLight(combo, elapsed)
	local count = L.COMBO.count
	local full = combo.points == count
	local busy = full
	local at
	if full then
		combo.gleam = (combo.gleam + elapsed) % GLEAM
		at = combo.gleam / GLEAM * count * 3 - 1   -- crosses in the first third of the cycle
	end
	for i, seg in ipairs(combo.segs) do
		local light = 0
		local left = combo.flashes[i]
		if left then
			left = left - elapsed
			combo.flashes[i] = left > 0 and left or nil
			if left > 0 then
				light = 0.8 * left / GAIN
				busy = true
			end
		end
		if full then
			local off = (at - (i - 0.5)) / 0.7
			light = math.max(light, 0.5 * math.exp(-off * off))
		end
		seg.flash:SetAlpha(light)
	end
	if not busy then combo:SetScript("OnUpdate", nil) end
end

-- Shown with points on the target, or empty on any attackable target while your power is energy, or on any
-- target while ShyBuffs' icons stand on it (ns.Plinth). A secret count lights the blades through a curve.
function Plate:UpdateCombo(points, source)
	local combo = self.combo
	local secret = Secret(points)
	local ready = self.unit == "target" and (ns.Plinth()
		or UnitPowerType("player") == Enum.PowerType.Energy and UnitCanAttack("player", "target"))
	local up = (secret or points > 0 or ready) and true or false
	if up ~= combo.up then
		combo.up = up
		combo:SetShown(up)
	end
	for i, seg in ipairs(combo.segs) do
		-- Branch written out: `secret and x or y` would truth-test a secret percent.
		if secret then
			local lit = UnitPowerPercent(source, Enum.PowerType.ComboPoints, false, ComboCurve(i))
			seg.fill:SetAlpha(lit)
			seg.glow:SetAlpha(lit)
			seg.lit = nil
		else
			local lit = i <= points and 1 or 0
			if lit ~= seg.lit then
				seg.lit = lit
				seg.fill:SetAlpha(lit)
				seg.glow:SetAlpha(lit)
			end
		end
	end
	local was = combo.points
	combo.points = not secret and points or nil
	if secret then return end
	if was and points > was then
		for i = was + 1, points do combo.flashes[i] = GAIN end
	end
	if next(combo.flashes) or points == L.COMBO.count then
		combo:SetScript("OnUpdate", ComboLight)
	end
end

-- Your target among the party: brackets at its corners. The game may keep the answer and set the alpha itself.
function Plate:UpdateBrackets()
	local brackets = self.brackets
	if not brackets then return end
	local mine = UnitIsUnit(self.unit, "target")
	-- (A plain answer the brackets already show is not told again; a kept one always is.)
	if Secret(mine) then
		self.bracketLit = nil
		for _, bracket in ipairs(brackets) do bracket:SetAlphaFromBoolean(mine, 1, 0) end
		return
	end
	mine = mine == true
	if self.bracketLit == mine then return end
	self.bracketLit = mine
	for _, bracket in ipairs(brackets) do bracket:SetAlpha(mine and 1 or 0) end
end

-- A mark shown or put away, told only when that changes (region.on: what it was last told here).
local function Mark(region, on)
	if region.on == on then return end
	region.on = on
	region:SetShown(on)
end

function Plate:UpdateMarks()
	local m, unit = self.marks, self.unit
	if not m.raidTarget then return end
	local seat = GroupSeat(unit)

	local index = GetRaidTargetIndex(unit)
	local marked = Secret(index) or index ~= nil
	Mark(m.raidTarget, marked)
	-- (The mark it already wears is not drawn again; one the game keeps always is.)
	if Secret(index) then
		self.markIndex = nil
		SetRaidTargetIconTexture(m.raidTarget, index)
	elseif marked and self.markIndex ~= index then
		self.markIndex = index
		SetRaidTargetIconTexture(m.raidTarget, index)
	end

	self:UpdateBrackets()

	-- Leader and master looter: on your own frame and your party's. A party cell says who leads with the role's picture.
	if m.leader then
		local leads = self.wants.leader and seat ~= nil and IsInGroup() and UnitIsGroupLeader(unit)
		if Secret(leads) then
			m.leader:Show()
			m.leader:SetAlphaFromBoolean(leads)
		else
			m.leader:SetAlpha(1)
			m.leader:SetShown(leads and true or false)
		end
	end
	if self.layout.cell then
		-- (A raid's master looter, as its roster says.)
		local _, loots = Units.Standing(unit)
		Mark(m.masterLooter, loots)
	else
		local method, looter = C_PartyInfo.GetLootMethod()
		Mark(m.masterLooter, seat ~= nil and method == Enum.LootMethod.Masterlooter and looter == seat)
	end

	local art = READY_ART[self.ready]
	Mark(m.readyCheck, art ~= nil)
	if art and m.readyCheck.art ~= art then
		m.readyCheck.art = art
		m.readyCheck:SetAtlas(art)
	end

	if m.voice then
		local guid = UnitGUID(unit)
		m.voice:SetShown(not Secret(guid) and guid ~= nil and speaking[guid] == true)
	end

	if self.combo then
		local source = UnitHasVehicleUI("player") and "vehicle" or "player"
		self:UpdateCombo(unit == "target" and GetComboPoints(source, "target") or 0, source)
	end
	self:ArrangeMarks()
end

-- Health: who it is, and what was just lost

local MISSING = UI.colors.track         -- the missing part when the fill's color can't be worked on
local MISSING_ALPHA = 0.9
local CHIP, CHIP_LIGHT = 0.6, 0.85      -- seconds the part just lost stays lit, and how bright it starts

-- The fill in the unit's color, the missing part in the same hue, deep.
-- Your own frame's health wears the color picked for your health (Shy.Skin.HealthRGB), toned as every
-- health fill is; the cockpit's bar under your character wears the same (T:HealthFill).
-- (Your health's color is read once until it is picked again or your color changes: the game hands out a new
-- color at every read of a class's.)
local own = {}
function P.ForgetTone() own[1] = nil end
local function OwnTone()
	if not own[1] then own[1], own[2], own[3] = Shy.Skin.HealthRGB() end
	return own[1], own[2], own[3]
end

function Plate:UpdateTone()
	local health = self.bars.health
	local r, g, b, mr, mg, mb
	if self.unit == "player" then
		r, g, b, mr, mg, mb = Units.Tone(OwnTone())
	else
		r, g, b, mr, mg, mb = Units.BarColors(self.unit)
	end
	-- Plain colors the bar already wears are not told again (self.toned; a secret one always is).
	local toned, game = self.toned, self.gameFill and true or false
	local dark = self:Dark()
	if Secret(r, g, b) then
		if toned then toned[1] = nil end
	else
		if not toned then
			toned = {}
			self.toned = toned
		end
		if toned[1] == r and toned[2] == g and toned[3] == b and toned[4] == mr and toned[5] == mg and toned[6] == mb
			and toned[7] == game and toned[8] == dark then return end
		toned[1], toned[2], toned[3], toned[4], toned[5], toned[6], toned[7], toned[8] = r, g, b, mr, mg, mb, game, dark
	end
	if dark then
		self:WearDark(r, g, b)
		return
	end
	-- (The game's fill is in its own colors.)
	if self.gameFill then health:SetStatusBarColor(1, 1, 1) else health:SetStatusBarColor(r, g, b) end
	if mr then
		health.trough:SetVertexColor(mr, mg, mb, MISSING_ALPHA)
	else
		health.trough:SetVertexColor(MISSING[1], MISSING[2], MISSING[3], MISSING_ALPHA)
	end
end

-- A group member's cell worn dark (T.db.cell.fill): the health they have is graphite and what they are missing is
-- their class's color, so a group at full health is calm and whoever is hurt lights up by how much.
local DARK = { 0.17, 0.17, 0.185 }
P.DARK = DARK   -- (the raid's arrangement cards draw it too)
function Plate:Dark()
	return self.layout.short == true and ns.T.db.cell.fill == "dark"
end

function Plate:WearDark(r, g, b)
	local health = self.bars.health
	health:SetStatusBarColor(DARK[1], DARK[2], DARK[3])
	health.trough:SetVertexColor(r, g, b, 1)
end

function Plate:BuildChip()
	local health = self.bars.health
	local chip = health:CreateTexture(nil, "ARTWORK", nil, 3)
	chip:SetColorTexture(1, 1, 1)
	chip:SetPoint("TOPLEFT", health.fill, "TOPRIGHT", 0, 0)
	chip:SetPoint("BOTTOMLEFT", health.fill, "BOTTOMRIGHT", 0, 0)
	chip:Hide()
	P.Over(health, chip)
	chip.fade = chip:CreateAnimationGroup()
	local alpha = chip.fade:CreateAnimation("Alpha")
	alpha:SetFromAlpha(CHIP_LIGHT)
	alpha:SetToAlpha(0)
	alpha:SetDuration(CHIP)
	alpha:SetSmoothing("OUT")
	chip.fade:SetScript("OnFinished", function() chip:Hide() end)
	self.chip = chip
end

-- A hit: the part just lost flashes before it is gone. Secret health can't be compared, so nothing flashes.
function Plate:Flash(hp, max)
	local memory = self.memory
	local was = memory.health
	if Secret(hp, max) then
		memory.health = nil
		return
	end
	memory.health = hp
	if not was or hp >= was or max <= 0 then return end
	local chip = self.chip
	chip:SetWidth(math.max(1, (was - hp) / max * self.rects.health[3]))
	chip:Show()
	chip.fade:Stop()
	chip.fade:Play()
end

-- A party member: reach, an enemy on them, your target, their role

local FAR = 0.42                     -- a member out of your reach
-- The alarm's light: seconds it takes to cross, its width and its glow's height, how tall a strip of it shows, its
-- color. The brackets stand this far past the look's frame.
local ALARM = { cross = 2.2, width = 60, glow = 10, tall = 2, color = { 1, 0.89, 0.77 } }
local BRACKET = { off = 2 }
local GLYPH = 10                     -- the role's picture
local GOLD = UI.colors.alert
local ROLE_ART = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }
local DUTY_ART = { MAINTANK = "RaidFrame-Icon-MainTank", MAINASSIST = "RaidFrame-Icon-MainAssist" }
local ASSIST_ICON = "Interface\\GroupFrame\\UI-Group-AssistantIcon"

function Plate:BuildSignals()
	local owner = self.owner
	-- Your target: a bracket in your color at each corner, outside the frame (Plate:LaySignals). One of a raid's
	-- cells has a neighbour a seam away: a line in your color round it, inside its own edge.
	self.brackets = {}
	if self.layout.cell then
		local t = self.markLayer:CreateTexture(nil, "OVERLAY")
		t:SetAllPoints(self.house)
		t:SetTexture(Skin.FRAME)
		t:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
		UI.Tint(t, Theme.Accent)
		t:SetAlpha(0)
		self.brackets[1] = t
	end
	for i, def in ipairs(self.layout.cell and {} or UI.BRACKETS) do
		local t = self.markLayer:CreateTexture(nil, "OVERLAY")
		UI.Mipped(t, UI.BRACKET)
		t:SetTexCoord(def[2], def[3], def[4], def[5])
		t:SetSize(UI.BRACKET_SIZE, UI.BRACKET_SIZE)
		UI.Tint(t, Theme.Accent)
		t:SetAlpha(0)
		self.brackets[i] = t
	end
	-- An enemy on them: the edge turns ember and a light runs along the top of their health, inside the frame. The
	-- game runs it (a looping move), so nothing of ours runs a frame while it shows.
	local alarm = CreateFrame("Frame", nil, self.house)
	alarm:SetHeight(ALARM.tall)
	alarm:SetFrameLevel(owner:GetFrameLevel() + LEVELS.stripes)
	alarm:SetClipsChildren(true)
	alarm:Hide()
	local light = alarm:CreateTexture(nil, "OVERLAY")
	light:SetTexture(Shy.Brand.GLOW)
	light:SetBlendMode("ADD")
	light:SetVertexColor(ALARM.color[1], ALARM.color[2], ALARM.color[3])
	light:SetSize(ALARM.width, ALARM.glow)
	light:SetPoint("CENTER", alarm, "LEFT", -ALARM.width / 2, 0)
	local run = light:CreateAnimationGroup()
	run:SetLooping("REPEAT")
	alarm.move = run:CreateAnimation("Translation")
	alarm.move:SetDuration(ALARM.cross)
	alarm:SetScript("OnShow", function() run:Play() end)
	alarm:SetScript("OnHide", function() run:Stop() end)
	alarm.run, alarm.light = run, light
	self.alarm = alarm
end

-- The signals laid with the frame: the brackets just past the look's frame, its art clear of them (UI.LookOut); the
-- alarm's light along the health's top, crossing it from end to end.
function Plate:LaySignals()
	if not self.brackets then return end
	local out = BRACKET.off + UI.LookOut(self.house.shyLook)
	if self.bracketOut ~= out and not self.layout.cell then
		self.bracketOut = out
		for i, def in ipairs(UI.BRACKETS) do
			local t = self.brackets[i]
			t:ClearAllPoints()
			t:SetPoint(def[1], self.house, def[1], (def[2] == 0) and -out or out, (def[4] == 0) and out or -out)
		end
	end
	local alarm, health = self.alarm, self.bars.health
	if not alarm.hung then
		alarm.hung = true
		alarm:SetPoint("TOPLEFT", health, "TOPLEFT", 0, 0)
		alarm:SetPoint("TOPRIGHT", health, "TOPRIGHT", 0, 0)
	end
	self:SpanAlarm()
end

-- How far the alarm's light runs: the health bar's width, and its own.
function Plate:SpanAlarm()
	local alarm, span = self.alarm, self.rects.health[3]
	if alarm.span == span then return end
	alarm.span = span
	alarm.move:SetOffset(span + ALARM.width, 0)
end

-- The alarm's light shown or not. Sized again while it shows (Plate:Flow), so it is told its run as it comes.
function Plate:Alarm(on)
	local alarm = self.alarm
	alarm.on = on
	if on and self.rects then self:SpanAlarm() end
	alarm:SetShown(on)
end

function Plate:BuildRole()
	local glyph = self.overlay:CreateTexture(nil, "OVERLAY")
	glyph:SetSize(GLYPH, GLYPH)
	glyph:Hide()
	self.role = glyph
end

-- The name starts after what leads it when that shows: the role's picture, or a pet's mood (`lead`, Mood.lua).
-- Both stand on the texts' line (a layout's `lift` over the health bar's middle).
function Plate:ArrangeName()
	local name, segs = self.texts.name, self.healthSegs
	local lift = self.layout.lift or 0
	local lead = self.lead or self.role
	-- (Standing in for the game's frames, your pet's mood stands past its frame's right end, as the game's does: the
	-- name has the whole bar.)
	local outside = self.rects ~= nil and self.rects.band ~= nil and self.moodHit ~= nil and lead == self.lead
	if lead then
		Hung(lead, outside and "out" or "in")
		if outside then
			-- (In the game's units, scaled as the frame is: its art's height to the game's.)
			local rows = L.GAME_ROWS.small
			local k = self.layout.height / rows.art
			local bars = (rows.health[1] + rows.power[1] + rows.power[2]) / 2   -- the middle of its two bars
			ns.Mood.Seat(lead, true)
			-- (The ring's outer edge `gap` past the housing: its middle half the ring and a line further.)
			Pin(lead, "CENTER", self.owner, "RIGHT", L.MOOD_OUT.gap * k + lead.ring / 2 + 0.41, (rows.art / 2 - bars) * k)
		else
			if self.moodHit and lead == self.lead then ns.Mood.Seat(lead, false) end
			Pin(lead, "LEFT", self.bars.health, "LEFT", L.TEXT_INSET + (self.clearL or 0), lift)
		end
	end
	-- (Cut to the game's art: the name on the middle of its own band over the bars, as the game's.)
	local band = self.rects and self.rects.band
	Hung(name, band and "band" or "line")
	if band then
		-- (At the game's size: its name, scaled as the frame is to the game's. Smaller where a larger name's capitals
		-- and outline would not fit the band: Ink.Fit.)
		local boost = P.NameBoost()
		local per, file = self.per, Ink.File("band")
		local scale = per and per * PixelUtil.GetPixelToUIUnitFactor()
		local want = math.max(Ink.LEAST, math.floor(band.font + 0.5) + boost)
		local inkLead, trail, under, tall = Ink.Of(file, want, "OUTLINE", scale, true)
		local size = Ink.Fit(want, tall, "OUTLINE", band.h, per)
		if size ~= want then inkLead, trail, under, tall = Ink.Of(file, size, "OUTLINE", scale, true) end
		if name.shyBand ~= size or name.shyBandLettered ~= self.lettered then
			name.shyBand, name.shyBandLettered = size, self.lettered
			name:SetFontObject(Font("band", size - boost, true))
		end
		-- (Its capitals on the band's middle in whole pixels, its letters on the band's middle across: a string's box
		-- keeps more room after its letters than before them.)
		local from = self.useOrigin and self.originY or 0
		local y = under - Ink.Snap(band.y + band.h / 2, from, tall, per)
		local inset, across = band.inset or L.TEXT_INSET, (trail - inkLead) / 2
		self:At(name, "LEFT", band.x + inset + across, y)
		self:At(name, "RIGHT", band.x + band.w - inset + across, y)
		if name.shyJustify ~= "CENTER" then
			name.shyJustify = "CENTER"
			name:SetJustifyH("CENTER")
			name:SetJustifyV("MIDDLE")
		end
		return
	end
	if name.shyBand then
		name.shyBand = nil
		local def = self.layout.texts.name
		name:SetFontObject(Font(def.font, def.size))
	end
	if lead and lead:IsShown() and not outside then
		Pin(name, "LEFT", lead, "RIGHT", 3, 0)
	else
		Pin(name, "LEFT", self.bars.health, "LEFT", L.TEXT_INSET + (self.clearL or 0), lift)
	end
	Pin(name, "RIGHT", segs[#segs], "LEFT", -L.TEXT_SPACING, 0)
	if name.shyJustify ~= "LEFT" then
		name.shyJustify = "LEFT"
		name:SetJustifyH("LEFT")
	end
end

-- The role's picture, gold on whoever leads; a leader with no role wears the crown there.
function Plate:UpdateRole()
	local glyph = self.role
	if not glyph then return end
	local unit = self.unit
	local role, leads = UnitGroupRolesAssigned(unit), UnitIsGroupLeader(unit)
	if Secret(role) then role = nil end
	if Secret(leads) then leads = false end
	local art = role and ROLE_ART[role]
	-- A layout may keep the picture to some roles (`roles`): the rest, and a leader with none, wear nothing.
	local only = self.layout.roles
	local cell = self.layout.cell
	if only then
		if not (role and only[role]) then art = nil end
		if not art and not cell then leads = false end
	end
	-- One of a raid's cells: its main tank and main assist wear the game's sign for it over their role's; whoever
	-- leads with no sign wears the crown, an assistant the game's mark for one.
	local assists = false
	if cell then
		local duty = Units.Standing(unit)
		if duty then art = DUTY_ART[duty] end
		self.tank = duty == "MAINTANK" or role == "TANK"
		if not art and not leads then
			assists = UnitIsGroupAssistant(unit)
			if Secret(assists) then assists = false end
		end
	end
	-- (The sign it already wears, in the ink it has, is not dressed again: a raid's roster tells every cell often.)
	if art then
		local ink = leads and GOLD or Texts.INK
		if glyph.art ~= art then
			glyph.art = art
			glyph:SetAtlas(art)
			glyph:SetDesaturated(true)
		end
		if glyph.r ~= ink[1] or glyph.g ~= ink[2] or glyph.b ~= ink[3] then
			glyph.r, glyph.g, glyph.b = ink[1], ink[2], ink[3]
			glyph:SetVertexColor(ink[1], ink[2], ink[3])
		end
	elseif leads or assists then
		local icon = leads and LEADER_ICON or ASSIST_ICON
		if glyph.art ~= icon then
			glyph.art, glyph.r = icon, nil
			glyph:SetTexture(icon)
			glyph:SetTexCoord(0.1, 0.84, 0.14, 0.88)
			glyph:SetDesaturated(false)
			glyph:SetVertexColor(1, 1, 1)
		end
	end
	local shown = (art ~= nil or leads or assists) and true or false
	if shown ~= glyph:IsShown() then
		glyph:SetShown(shown)
		self:ArrangeName()
	end
end

-- Faded while out of your reach. The game answers with a secret in a fight: it sets the alpha itself.
function Plate:UpdateReach()
	if not self.layout.signals then return end
	local owner = self.owner
	-- Your own cell in the grid: you are never out of your own reach (the game answers "not in range" for you).
	if self.unit == "player" or self.me then
		owner:SetAlpha(1)
		return
	end
	local near, checked = UnitInRange(self.unit)
	if Secret(near, checked) then
		owner:SetAlphaFromBoolean(near, 1, FAR)
	else
		owner:SetAlpha((checked and not near) and FAR or 1)
	end
end

-- An enemy is on them: the game's threat standing of 2 or 3.
function Plate:Hunted()
	if not self.alarm then return false end
	local threat = UnitThreatSituation(self.unit)
	return not Secret(threat) and threat ~= nil and threat >= 2
end

-- The test party: a seat nobody holds shows a sample member (`s`: Frames.lua's F.SAMPLES; nil ends it), drawn
-- with the plate's own pieces as a member would be, so a cell can be judged without a group. A seat someone
-- holds shows them. Only our own regions are told anything: safe at any time.
function Plate:Sample(s)
	self.sample = s
	if not s or (self.unit and UnitExists(self.unit)) then return end
	local bars, cell = self.bars, self.layout.cell
	-- (One of a raid's cells: its power line by who the sample is, as a member's.)
	if cell and bars.power and self:Earned() ~= (self.rects.power ~= nil) then self:Arrange() end
	Tell(bars.health, s.hp, s.max)
	local r, g, b, mr, mg, mb = Units.Tone(Units.ClassRGB(s.class))
	if self.toned then self.toned[1] = nil end   -- (whoever comes next is toned afresh)
	if self:Dark() then
		self:WearDark(r, g, b)
	else
		bars.health:SetStatusBarColor(r, g, b)
		bars.health.trough:SetVertexColor(mr, mg, mb, MISSING_ALPHA)
	end
	if bars.power and self.rects.power then
		Tell(bars.power, s.power or 0, s.powerMax or 1)
		Hue(bars.power, Theme.Power(s.powerType or 0))
	end
	self.shieldAt, self.shieldOf = nil, nil   -- whoever comes next is told afresh
	self:TellShield(s.shield or 0, s.max)
	if self.role then
		-- (A sample wears its role's sign as a member would, gold on whoever leads; one who leads with no sign the
		-- crown. A layout keeping the sign to some roles keeps it from the rest.)
		local only = self.layout.roles
		local art = s.role and (not only or only[s.role]) and ROLE_ART[s.role] or nil
		local leads = s.leads and (art or not only or cell) and true or false
		if art then
			self.role:SetAtlas(art)
			self.role:SetDesaturated(true)
			local ink = leads and GOLD or Texts.INK
			self.role:SetVertexColor(ink[1], ink[2], ink[3])
		elseif leads then
			self.role:SetTexture(LEADER_ICON)
			self.role:SetTexCoord(0.1, 0.84, 0.14, 0.88)
			self.role:SetDesaturated(false)
			self.role:SetVertexColor(1, 1, 1)
		end
		local shown = art ~= nil or leads
		self.role.art, self.role.r = nil, nil   -- (whoever comes next is dressed afresh)
		if shown ~= self.role:IsShown() then
			self.role:SetShown(shown)
			self:ArrangeName()
		end
	end
	self.tank = cell and s.role == "TANK" or nil
	local short, mode = self:Says()
	Texts.WriteSample(self.texts.name, self.healthSegs, s, self.layout.nameLimit, short, mode, cell)
	if self.layout.short and self.hoveredBar == "power" and ns.T.db.powerHover ~= "off" then
		Texts.WriteSamplePower(self.healthSegs, s, ns.T.db.powerHover)
	end
	-- (Health when hurt, as Plate:HurtOnly has it for a unit; hovering reveals it.)
	local hovered = (self:HealthHovered() and (self.layout.short and ns.T.db.cell.hover ~= "off" or ns.T.db.healthHover ~= "off"))
		or (self.layout.short and self.hoveredBar == "power" and ns.T.db.powerHover ~= "off")
	local hidden = ns.T.db.hurtOnly == true and not hovered and not self.layout.short and s.hp >= s.max
	if self.saidHidden ~= hidden then
		self.said:SetAlpha(hidden and 0 or 1)
		self.saidHidden = hidden
	end
	-- A heal on its way to them, as one would stand: others' (`heal`), then your own (`mine`).
	local others, mine = self.heals[1], self.heals[2]
	self.healChain = s.heal ~= nil
	self:HangHeals()
	if s.heal then self:FillHeal(others, s.heal, s.max) else self:DropHeal(others) end
	if s.mine then
		self:FillHeal(mine, s.mine, s.max)
	else
		self:DropHeal(mine)
	end
	-- Nothing of whoever was last in the seat: no marks, no alarm, in reach.
	self.chip:Hide()
	self.memory.health, self.memory.shown = nil, nil   -- whoever comes next starts afresh
	for _, mark in pairs(self.marks) do
		mark.on = false
		mark:Hide()
	end
	self.markIndex = nil
	-- One of a raid's samples may be what a fight brings: marked, hunted, out of your reach.
	local m = self.marks
	if cell and m.raidTarget and s.mark then
		SetRaidTargetIconTexture(m.raidTarget, s.mark)
		m.raidTarget.on = true
		m.raidTarget:Show()
	end
	if cell and m.raidTarget then
		self.markBits = nil
		self:ArrangeMarks()
	end
	local hunted = s.threat == true
	if self.alarm then self:Alarm(hunted and not self.tank) end
	local edge = hunted and EMBER or Skin.colors.metal
	if self.edgeColor ~= edge then
		self.edgeColor = edge
		UI.SetBorder(self.house, edge)
	end
	if self.brackets then
		self.bracketLit = nil
		for _, bracket in ipairs(self.brackets) do bracket:SetAlpha(0) end
	end
	self.owner:SetAlpha(s.far and FAR or 1)
	if self.portrait and ns.Portrait then ns.Portrait.Draw(self) end
end

-- Room at the health bar's end for a party member's pet.
function Plate:PetTrim()
	local pet = self.petUnit
	if pet and ns.T.db.units.partypet and UnitExists(pet) then
		local sliver = L.LAYOUTS.sliver
		return sliver.width + sliver.gap
	end
	return nil
end

-- A party member's pet: a bar of its health at the end of its owner's cell, and a button to target it.

local Sliver = {}
Sliver.__index = Sliver

local PET = Units.FRIENDLY   -- a friend's pet, as a friendly unit's bar

function P.CreateSliver(owner)
	local self = setmetatable({ owner = owner }, Sliver)
	local bar = CreateFrame("StatusBar", nil, owner)
	bar:SetAllPoints()
	bar:SetOrientation("VERTICAL")
	bar:SetStatusBarTexture(SOLID)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	local r, g, b, mr, mg, mb = Units.Tone(PET[1], PET[2], PET[3])
	bar:SetStatusBarColor(r, g, b)
	bar.trough = bar:CreateTexture(nil, "BACKGROUND")
	bar.trough:SetAllPoints()
	bar.trough:SetColorTexture(mr, mg, mb, MISSING_ALPHA)
	self.bar = bar
	self.owner = owner
	self.events = CreateFrame("Frame", nil, owner)
	self.events.plate = self
	self.events:SetScript("OnEvent", Heard)
	plates[#plates + 1] = self
	return self
end

-- Its health, and from the one listener for all (World) its owner's pet come or gone and the group's changes.
local SLIVER = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_PET = true, GROUP_ROSTER_UPDATE = true }

function Sliver:SetUnit(unit)
	self:Sleep()
	self.unit = unit
	local seat = unit:match("^partypet(%d)$")
	self.master = seat and "party" .. seat or nil
	local shown = self.owner:IsVisible()
	if Secret(shown) or shown then self:Wake() end
	self:Update()
end

function Sliver:Wake()
	local unit = self.unit
	if self.awake or not unit then return end
	self.awake = true
	self.events:RegisterUnitEvent("UNIT_HEALTH", unit)
	self.events:RegisterUnitEvent("UNIT_MAXHEALTH", unit)
end

function Sliver:Sleep()
	if not self.awake then return end
	self.awake = nil
	self.events:UnregisterAllEvents()
end

function Sliver:Shown()
end

function Sliver:OnEvent(event)
	if SLIVER[event] then self:Update() end
end

function Sliver:Update()
	local unit = self.unit
	if not unit or not UnitExists(unit) then return end
	Tell(self.bar, UnitHealth(unit), UnitHealthMax(unit))
end

function Sliver:Arrange()
end

function Sliver:ArrangeSeen()
	return true
end

function Sliver:Seen()
end
