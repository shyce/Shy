-- The cooldown manager (Blizzard_CooldownViewer): every icon in its four viewers a slot, tracked bars hatched.
-- Item state is never queried: Blizzard's own textures (out of range, debuff border, pandemic) are restyled.
-- Items are pooled, so painting follows OnAcquireItemFrame and AnchorPandemicStateFrame.
-- Nothing is drawn on the viewers themselves (they lay out their items) and no item is moved, sized or shown;
-- only a tracked bar is anchored against its icon (AlignBar), and Clear puts Blizzard's anchors back.
-- A cooldown's swipe texture can't be read back and texture scales aren't tracked by the kit: Clear restores both.
-- A tracked bar's time is ours, drawn over the game's (Clock).
-- Tracked bars in a housing of ShyDock's (Dock:BarsHousing) wear it as their one frame, in every look (HousedBar).

local ADDON, ns = ...
local UI, Skin, Theme = Shy.UI, Shy.Skin, Shy.Theme
local C = Skin.colors

local SWIPE = "Interface\\AddOns\\ShySkin\\Media\\Swipe"
local BLIZZARD_SWIPE = "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe"   -- from CooldownViewer.xml
local OVERLAY = "ui-hud-cooldownmanager-iconoverlay"                        -- atlas of the soft border round an icon

local BUTTON = 45    -- action button size the slot's frame is drawn for
local RIM = 3        -- how far the frame covers the icon
local GLOSS = 0.8    -- gloss alpha, as on the action bars
local WOVEN = { tile = true }   -- unit frames tile the hatch along the bar (UnitFrames.lua)
local RIMLESS = UI.ICON_TRIM   -- an icon without its dark rim

local viewers             -- { frame =, size =, paint =, bars = }
local borders             -- debuff border atlas -> color
local dressed = {}        -- items skinned since the last restore
local hooked = {}         -- items with a debuff border hook
local tiles = {}          -- tracked buff or bar -> its icon's slot
local swiped = {}         -- cooldown with our swipe -> its item
local scaled = {}         -- Blizzard textures we rescaled
local drained = setmetatable({}, { __mode = "k" })   -- status bar -> clipped hatch fill, kept across Clear
local aligned = {}        -- tracked bar -> Blizzard's anchors, while it stands against its icon
local found = setmetatable({}, { __mode = "k" })   -- icon holder -> { mask, overlay }
local clocks = {}         -- tracked bar item -> its time of ours (Clock)
local worded = {}         -- tracked bar item -> the size its words were laid at (Words)
local wasGameArt, wasHoused, wasGloss

-- Shared scratch tables reused across Paint/Recolor to avoid per-item garbage.
local ACCENT = { 0, 0, 0 }
local TILE_OPTS = { hover = false }
local GLOSS_OPTS = { sublevel = 1, alpha = GLOSS }
local BARE_GLOSS_OPTS = { sublevel = 1, alpha = GLOSS }
local PANDEMIC_OPTS = { slice = Skin.FRAME_SLICE, color = UI.colors.alert }
local PT1, PT2 = {}, {}

local function Accent()
	ACCENT[1], ACCENT[2], ACCENT[3] = Theme.Accent()
	return ACCENT
end

local function Pt(t, a, b, c, d, e)
	t[1], t[2], t[3], t[4], t[5] = a, b, c, d, e
	return t
end

-- Blizzard's rounded mask and soft border are unnamed: found once, by GetMaskTexture and by atlas.
local function FindOverlay(parts, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if not issecretvalue(region) and region:IsObjectType("Texture") then
			local atlas = region:GetAtlas()
			if not issecretvalue(atlas) and type(atlas) == "string" and atlas:lower() == OVERLAY then
				parts.overlay = region
				return
			end
		end
	end
end

local function Unnamed(holder, icon)
	local parts = found[holder]
	if parts then return parts end
	parts = {}
	found[holder] = parts
	local masks = icon:GetNumMaskTextures()
	if not issecretvalue(masks) and masks > 0 then
		local mask = icon:GetMaskTexture(1)
		if not issecretvalue(mask) then parts.mask = mask end
	end
	FindOverlay(parts, holder:GetRegions())
	return parts
end

-- Scales our art so the frame is as thick as on an action button of this size.
local function Fine(regions, scale)
	for _, region in ipairs(regions) do region:SetScale(scale) end
end

-- The same for a Blizzard texture carrying our art; remembered for Clear.
local function FineArt(texture, scale)
	scaled[texture] = true
	texture:SetScale(scale)
end

-- Durations carry a localized letter ("5 m"), so they need a font family.
local function Face(fontString)
	local _, size = fontString:GetFont()
	return UI.NameFont(math.floor((size or UI.TYPE.body) + 0.5), "OUTLINE")
end

-- holder: the frame the icon is drawn on (the item, or a bar's icon box).
local function PaintIcon(m, kit, holder, icon, scale)
	local parts = Unnamed(holder, icon)
	kit:Unmask(icon, parts.mask)
	kit:Hide(parts.overlay)
	TILE_OPTS.icon = icon
	local tile = kit:Tile(holder, TILE_OPTS)
	Fine(tile, scale)
	if m.opt.gloss then
		GLOSS_OPTS.x, GLOSS_OPTS.y = RIM * scale, RIM * scale
		ns.Gloss(kit, holder, GLOSS_OPTS)
	end
	return tile
end

-- A housed bar's icon: a bare square on its holder, its rim cropped. The housing is its frame.
local function BareIcon(m, kit, holder, icon)
	local parts = Unnamed(holder, icon)
	kit:Unmask(icon, parts.mask)
	kit:Hide(parts.overlay)
	kit:Crop(icon, unpack(RIMLESS))
	if m.opt.gloss then ns.Gloss(kit, holder, BARE_GLOSS_OPTS) end
end

-- The housing the tracked bars stand in (ShyDock's flap, or their home of their own); nil while they stand loose.
local function Housing()
	return Shy.Console.BarsHousing()
end

-- The swipe color Blizzard last set; tracked buffs always use the default.
local function SwipeColor(item)
	local c = item.cooldownSwipeColor
	if issecretvalue(c) or type(c) ~= "table" then c = CooldownViewerConstants.ITEM_COOLDOWN_COLOR end
	return c.r, c.g, c.b, c.a
end

local function PaintCooldown(kit, item)
	local cooldown = item.Cooldown
	if not swiped[cooldown] then
		swiped[cooldown] = item
		-- Ours, in the color the game gave it.
		Shy.Slot.Swipe(cooldown, { color = { SwipeColor(item) }, square = SWIPE })
	end
	local numbers = cooldown:GetCountdownFontString()
	if numbers then kit:FontObject(numbers, Face(numbers)) end
end

-- A texture Blizzard shows and hides itself, as the slot's glow. x, y: its outset past the slot.
local function Lit(kit, texture, color, scale, x, y)
	kit:Lit(texture, texture:GetParent(), color, (x or 0) / scale, (y or 0) / scale)
	FineArt(texture, scale)
end

-- Debuff type (tracked buffs and bars)

-- Returns the debuff type's color, false for no border, or nil when the atlas is secret or unknown.
local function Kind(border)
	local art = border.Texture
	local frame, shown, atlas = border:IsShown(), art:IsShown(), art:GetAtlas()
	if issecretvalue(frame) or issecretvalue(shown) or issecretvalue(atlas) then return nil end
	if not (frame and shown) or type(atlas) ~= "string" or atlas == "" then return false end
	return borders[atlas:lower()]
end

-- An unreadable border stays Blizzard's, with our frame hidden.
local function ShowKind(kit, item)
	local tile, border = tiles[item], item.DebuffBorder
	if not tile then return end
	local kind = Kind(border)
	kit:Fade(border.Texture, kind == nil and 1 or 0)
	tile:Bare(kind == nil)
	if kind then tile:Mark(kind:GetRGB()) else tile:Mark() end
end

local function FollowKind(m, item)
	if hooked[item] then return end
	hooked[item] = true
	hooksecurefunc(item.DebuffBorder, "UpdateFromAuraData", function()
		if m.on then ShowKind(m.kit, item) end
	end)
end

-- The bar's text and light, lifted over the hatch (a child frame draws over its parent's own regions).
local function LiftBar(bar, parent)
	if bar.Name then bar.Name:SetParent(parent) end
	if bar.Duration then bar.Duration:SetParent(parent) end
	if bar.Pip then bar.Pip:SetParent(parent) end
end

-- Made once per bar and kept, so turning the look off and on again makes nothing new. What is lifted is clipped to
-- the bar: the light at the fill's end is taller than the bar, and nothing of it shows past it.
local function BarDrain(kit, bar, tall)
	local d = drained[bar]
	if not d then
		d = Skin.BarDrain(bar, tall)
		d.front = CreateFrame("Frame", nil, bar)
		d.front:SetAllPoints(bar)
		d.front:EnableMouse(false)
		d.front:SetClipsChildren(true)
		drained[bar] = d
	end
	local level = bar:GetFrameLevel()
	d:SetFrameLevel(level + 1)
	d.front:SetFrameLevel(level + 4)
	kit:Art(d.fill, tall and Skin.HATCH_TALL or Skin.HATCH, WOVEN)
	kit:Tint(d.fill, Accent(), true)
	LiftBar(bar, d.front)
	d:AttachPip(bar.Pip, -1)
	d:Show()
	d.front:Show()
	return d
end

-- The three kinds of item

local function PaintSpell(m, kit, item, scale)
	PaintIcon(m, kit, item, item.Icon, scale)
	PaintCooldown(kit, item)
	ns.Number(kit, item.ChargeCount.Current)
	Lit(kit, item.OutOfRange, UI.colors.bad, scale)
end

local function PaintBuff(m, kit, item, scale)
	tiles[item] = PaintIcon(m, kit, item, item.Icon, scale)
	PaintCooldown(kit, item)
	ns.Number(kit, item.Applications.Applications)
	FollowKind(m, item)
	ShowKind(kit, item)
end

-- A tracked bar's time. The game writes it every frame in whole seconds ("3031"), from values that are secret in a
-- fight, so its words can't be changed. Ours stands over it instead, the way an aura's time reads everywhere else
-- ("50m": UI.AuraTime), run by the game's own binding from the aura's or totem's duration. Where that can't be read
-- (an aura in a fight, an edit mode sample) the game's own time shows. Made once per bar and kept.
local function Clock(item)
	local c = clocks[item]
	if c then return c end
	local bar = item.Bar
	c = { frame = CreateFrame("Frame", nil, bar) }
	c.frame:SetAllPoints(bar)
	c.frame:EnableMouse(false)
	c.frame:Hide()
	c.text = c.frame:CreateFontString(nil, "OVERLAY")
	c.text:SetJustifyH("RIGHT")
	c.text:SetWordWrap(false)
	c.binding = C_DurationUtil.CreateDurationTextBinding()
	c.binding:SetFontString(c.text)
	c.binding:SetFormatter(UI.AuraTime())
	c.binding:SetZeroDurationText("")
	c.binding:SetExpiredText("")
	clocks[item] = c
	return c
end

-- Ours in the time's face and color, where the game's stands, over the bar's words.
local function DressClock(item, size)
	local bar, c = item.Bar, Clock(item)
	c.frame:SetFrameLevel(bar:GetFrameLevel() + 5)
	c.text:SetFont(Shy.FONT_ROUNDED, size, "OUTLINE")
	c.text:SetTextColor(bar.Duration:GetTextColor())
	c.text:ClearAllPoints()
	c.text:SetPoint("RIGHT", bar.Duration, "RIGHT", 0, 0)
end

-- What the bar counts down, or nil where it can't be read. (A fight refuses an aura's; one gone by now errors.)
local function Running(item)
	if item:HasEditModeData() then return nil end
	local slot = item:GetTotemSlot()
	if issecretvalue(slot) then return nil end
	local ok, duration
	if slot then
		ok, duration = pcall(GetTotemDuration, slot)
	else
		local unit, id = item:GetAuraDataUnit(), item:GetAuraSpellInstanceID()
		if issecretvalue(unit) or issecretvalue(id) or not (unit and id) then return nil end
		ok, duration = pcall(C_UnitAuras.GetAuraDuration, unit, id)
	end
	if ok and not issecretvalue(duration) then return duration end
end

-- Ours, or the game's, as the bar stands now. Asked again whenever the game refreshes the bar or shows its time.
local function Wind(m, item)
	local c = clocks[item]
	if not c then return end
	if not c.heard then
		c.heard = true
		local function Again() if m.on then Wind(m, item) end end
		hooksecurefunc(item, "RefreshData", Again)
		hooksecurefunc(item, "SetTimerShown", Again)
	end
	local words = item.Bar.Duration
	local shown = words:IsShown()
	local duration = m.on and dressed[item] and not issecretvalue(shown) and shown and Running(item) or nil
	if duration then
		c.binding:SetDuration(duration)
		c.binding:SetEnabled(true)
		c.frame:Show()
		m.kit:Fade(words, 0)
	else
		c.binding:SetEnabled(false)
		c.frame:Hide()
		if m.on then m.kit:Fade(words, 1) end
	end
end

-- The template leaves the bar 19 tall and 2 short of its icon. The icon is the slot: the bar meets it,
-- top, foot and the line between them, so the two borders are one. With the icon hidden (name only) the bar
-- takes the icon's place, as Blizzard's does. In the game's own art the bar keeps the game's gap and is as tall as
-- its icon, its art grown with it (GameBar). Housed, neither wears a frame: the bar stands the game's gap off its
-- icon, rounded to whole pixels and never under one, so a seam of the housing's ground shows between them.
-- The template's measures (CooldownViewer.xml): the bar's height and its gap from the icon; its track's art laid round
-- it (`track`: left, top, right, foot past the bar, its shadow falling under it); the light at the fill's end (`pip`:
-- its atlas size, a unit under the end's middle).
-- Its words' size (NumberFontNormal) is `text`.
local GAME = { BAR = 19, GAP = 2, TRACK = { 2, 2, 4, 7 }, PIP = { 10, 46, -1 }, TEXT = 14 }
local function Seam(item)
	if Housing() then return UI.Px(GAME.GAP, Shy.Per(item), 1) end
	return ns.GameArt() and GAME.GAP or 0
end

local function AlignBar(item)
	local box, bar = item.Icon, item.Bar
	if not (box and bar) then return end
	local shown = box:IsShown()
	if issecretvalue(shown) then return end
	if not aligned[bar] then
		local points = {}
		for i = 1, bar:GetNumPoints() do points[i] = { bar:GetPoint(i) } end
		aligned[bar] = points
	end
	bar:ClearAllPoints()
	bar:SetPoint("TOPLEFT", box, shown and "TOPRIGHT" or "TOPLEFT", shown and Seam(item) or 0, 0)
	bar:SetPoint("BOTTOMRIGHT", item, "BOTTOMRIGHT", 0, 0)
end

local function UnalignBar(bar)
	local points = aligned[bar]
	if not points then return end
	aligned[bar] = nil
	bar:ClearAllPoints()
	for _, point in ipairs(points) do bar:SetPoint(unpack(point)) end
end

-- The bar's height for its words, in the item's units: the item's own (the template's 30), which the bar meets top
-- and foot (AlignBar). The bar's own may not be laid out yet when an item is first handed out.
local function LineH(item)
	local h = item:GetHeight()
	return (not issecretvalue(h) and type(h) == "number" and h >= 18) and h or 30
end

-- A bar's words for its height (`lineH`, the 30 template's local height): two thirds of it, as 10 on a 15 bar is
-- the resource display's text. That reads right where the console shrinks the bars to its health bar. Never larger on
-- screen than the game's own words on its own bar (GAME.TEXT): loose at the game's size, two thirds of 30 is twice
-- the text round it.
local function WordSize(item, lineH)
	local size = lineH * 2 / 3
	local mine, ui = item:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if not (issecretvalue(mine) or issecretvalue(ui)) and mine > 0 and ui > 0 then
		size = math.min(size, GAME.TEXT * ui / mine)
	end
	return math.max(8, math.floor(size + 0.5))
end

-- On the bar's middle, half the words' size in from its ends, the name leaving the time its room.
local function Words(kit, item, lineH)
	local box, bar = item.Icon, item.Bar
	local size = WordSize(item, lineH)
	worded[item] = size
	local inset = math.max(4, math.floor(size / 2 + 0.5))
	kit:Font(box.Applications, Shy.FONT_ROUNDED, math.max(8, size - 4), "OUTLINE")
	kit:FontObject(bar.Name, UI.NameFont(size, "OUTLINE"))
	kit:Font(bar.Duration, Shy.FONT_ROUNDED, size, "OUTLINE")
	kit:Place(bar.Name, nil, size, Pt(PT1, "LEFT", bar, "LEFT", inset, 0), Pt(PT2, "RIGHT", bar, "RIGHT", -(inset + size), 0))
	kit:Place(bar.Duration, nil, size, Pt(PT1, "RIGHT", bar, "RIGHT", -inset, 0))
	DressClock(item, size)
end

-- Our fill in the accent over the look's track, both on the bar's own rect. The game's track, which reaches past the
-- bar, is put away.
local function Fill(kit, bar, tall)
	local set = kit:Bar(bar)
	kit:Art(set.track, tall and Skin.HATCH_TALL or Skin.HATCH, WOVEN)
	kit:Tint(set.track, C.well, true)
	kit:Tint(bar:GetStatusBarTexture(), Accent(), true)
	bar:GetStatusBarTexture():SetAlpha(0)   -- the cropped fill only marks the edge; BarDrain draws the hatch
	BarDrain(kit, bar, tall)
	kit:Hide(bar.BarBG)
	kit:Tint(bar.Pip, Theme.light)
	kit:Text(bar.Name, UI.colors.text)
end

local function PaintBar(m, kit, item, scale)
	local box, bar = item.Icon, item.Bar
	AlignBar(item)
	tiles[item] = PaintIcon(m, kit, box, box.Icon, scale)
	local lineH = LineH(item)
	Fill(kit, bar, lineH >= 26)
	-- On the bar, as the slot is on the icon: the borders share a top, a foot and the join.
	Fine(kit:Frame(bar), scale)
	Words(kit, item, lineH)
	FollowKind(m, item)
	ShowKind(kit, item)
end

-- A bar in its housing, the same in every look. The housing is the one frame round it: the icon is a bare square as
-- tall as the bar, the bar our fill, neither framed. Nothing reaches past the item, so its housing's line and cut
-- corners stand clear of all of it: the light at the fill's end is clipped to the bar (BarDrain), and a harmful
-- effect's border, which the game lays round the icon, lies on the icon itself (in the kind's own color: no slot
-- here to take it).
local function HousedBar(m, kit, item)
	local box, bar = item.Icon, item.Bar
	AlignBar(item)
	tiles[item] = nil
	BareIcon(m, kit, box, box.Icon)
	local lineH = LineH(item)
	Fill(kit, bar, lineH >= 26)
	Words(kit, item, lineH)
	local border = item.DebuffBorder
	if border and border.Texture then
		kit:Place(border.Texture, nil, nil, Pt(PT1, "TOPLEFT", box, "TOPLEFT", 0, 0), Pt(PT2, "BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, 0))
	end
	FollowKind(m, item)
end

-- In a look that wears the game's art a tracked bar stays the game's (its fill, track and icon), as tall as its icon
-- (AlignBar): the game's own bar is too small to read in the console, which shows the manager at half the game's size.
-- Its art grows with it, top to foot alike: the track and the light at the fill's end are laid as the template lays
-- them, their heights and the track's reach above and below the bar scaled by the bar's. (Stretching the bar alone
-- left the track's lines off the bar's.) Its name and time are set as PaintBar sets them (Words).
local function GameBar(kit, item)
	local bar = item.Bar
	local lineH = LineH(item)
	local k = lineH / GAME.BAR
	local T, pip = GAME.TRACK, GAME.PIP
	kit:Place(bar.BarBG, nil, nil, Pt(PT1, "TOPLEFT", bar, "TOPLEFT", -T[1], T[2] * k),
		Pt(PT2, "BOTTOMRIGHT", bar, "BOTTOMRIGHT", T[3], -T[4] * k))
	kit:Place(bar.Pip, pip[1] * k, pip[2] * k, Pt(PT1, "CENTER", bar:GetStatusBarTexture(), "RIGHT", 0, pip[3] * k))
	Words(kit, item, lineH)
end

-- Handed out again at another size (Edit Mode's icon size, the console's): its words laid for it.
local function Reword(kit, item)
	local lineH = LineH(item)
	if worded[item] ~= WordSize(item, lineH) then Words(kit, item, lineH) end
end

local function MarkFrame(f)
	if type(f) == "table" and f.HookScript then Shy.Scriptless(f) end
end

local function MarkScriptless(item)
	Shy.Scriptless(item)
	MarkFrame(item.Icon)
	MarkFrame(item.Bar)
	MarkFrame(item.Cooldown)
	MarkFrame(item.DebuffBorder)
	MarkFrame(item.ChargeCount)
	MarkFrame(item.Applications)
end

local function PaintItem(m, kit, v, item)
	MarkScriptless(item)
	local housed = v.bars and Housing() ~= nil
	if ns.GameArt() and not housed then
		if v.bars then
			AlignBar(item)
			if dressed[item] then Reword(kit, item) else GameBar(kit, item) end
		end
		dressed[item] = true
	elseif dressed[item] then
		-- Handed out again: Blizzard has just anchored the bar past its icon and may have a new fill.
		if v.bars then
			AlignBar(item)
			Reword(kit, item)
			local drain = drained[item.Bar]
			if drain then drain:Bind() end
		end
	else
		dressed[item] = true
		local paint = housed and HousedBar or v.paint
		paint(m, kit, item, v.size / BUTTON)
	end
	if v.bars then Wind(m, item) end
end

-- Whether the time to refresh wears our light: in our looks, and on housed bars in every look (the game's own
-- reaches past the bar).
local function Pandemic(v)
	return not ns.GameArt() or (v.bars and Housing() ~= nil)
end

-- The pandemic border sits 6 outside an icon (CooldownViewerMixin) and 9 by 10 outside a bar (BuffBarCooldownViewerMixin).
local function PaintPandemic(kit, v, frame)
	Shy.Scriptless(frame)
	if frame.Border then Shy.Scriptless(frame.Border) end
	local scale = v.size / BUTTON
	local border = frame.Border.Border
	if v.bars then
		PANDEMIC_OPTS.fit, PANDEMIC_OPTS.x, PANDEMIC_OPTS.y = frame.Border, 9 / scale, 10 / scale
		kit:Art(border, Skin.FRAME, PANDEMIC_OPTS)
		FineArt(border, scale)
		kit:Hide(frame.Texture)
	else
		Lit(kit, border, UI.colors.alert, scale, 6, 6)
		kit:Hide(frame.FX)
	end
end

local cooldowns = ns.Module({
	id = "cooldowns",
	title = "Cooldown manager",
	desc = "The game's cooldown manager wears your icon frames, with its bars in your color.",
	group = "screen",
	-- (A piece of the console: dressed whenever its layout, or our cooldown manager alone, is in use, the game restyled
	-- or not. In the game's own look only its tracked bars' words, unless they stand in a housing of ours: PaintItem.)
	console = true, plate = true,
	fills = true,
	words = "tracked buffs",
	options = {
		{ key = "gloss", label = "Glossy icons", default = true,
			desc = "A soft highlight runs across the top of each icon." },
	},

	Ready = function()
		local _, loaded = C_AddOns.IsAddOnLoaded("Blizzard_CooldownViewer")
		return loaded
	end,

	Hook = function(m)
		viewers = {
			{ frame = EssentialCooldownViewer, size = 50, paint = PaintSpell },
			{ frame = UtilityCooldownViewer, size = 30, paint = PaintSpell },
			{ frame = BuffIconCooldownViewer, size = 40, paint = PaintBuff },
			{ frame = BuffBarCooldownViewer, size = 30, paint = PaintBar, bars = true },
		}
		borders = {}
		for _, info in pairs(AuraUtil.GetDebuffDisplayInfoTable()) do
			borders[info.basicAtlas:lower()] = info.color
			if info.dispelAtlas then borders[info.dispelAtlas:lower()] = info.color end
		end
		for _, v in ipairs(viewers) do
			Shy.Scriptless(v.frame)
			hooksecurefunc(v.frame, "OnAcquireItemFrame", function(_, item)
				if not issecretvalue(item) then
					MarkScriptless(item)
					if m.on then PaintItem(m, m.kit, v, item) end
				end
			end)
			hooksecurefunc(v.frame, "AnchorPandemicStateFrame", function(_, frame)
				if not issecretvalue(frame) then
					Shy.Scriptless(frame)
					if frame.Border then Shy.Scriptless(frame.Border) end
					if m.on and Pandemic(v) then PaintPandemic(m.kit, v, frame) end
				end
			end)
		end
		-- The viewer's SetBarContent anchors every bar 2 past its icon (or on it, name only): against the icon again.
		hooksecurefunc(BuffBarCooldownViewer, "SetBarContent", function(viewer)
			if not m.on then return end
			for item in viewer.itemFramePool:EnumerateActive() do
				if not issecretvalue(item) and dressed[item] then AlignBar(item) end
			end
		end)
		-- A fight over, its auras can be read again: a bar showing the game's time takes ours back.
		local after = CreateFrame("Frame")
		after:RegisterEvent("PLAYER_REGEN_ENABLED")
		after:SetScript("OnEvent", function()
			if not m.on then return end
			for item in BuffBarCooldownViewer.itemFramePool:EnumerateActive() do
				if not issecretvalue(item) then Wind(m, item) end
			end
		end)
	end,

	Paint = function(m, kit)
		wasGameArt = ns.GameArt()
		wasHoused = Housing() ~= nil
		wasGloss = m.opt.gloss == true
		for _, v in ipairs(viewers) do
			for item in v.frame.itemFramePool:EnumerateActive() do PaintItem(m, kit, v, item) end
			if Pandemic(v) then
				for frame in v.frame.pandemicIconPool:EnumerateActive() do PaintPandemic(kit, v, frame) end
			end
		end
	end,

	Recolors = function(m)
		return wasGameArt == ns.GameArt() and wasHoused == (Housing() ~= nil) and wasGloss == (m.opt.gloss == true)
	end,

	-- Theme and bar-fill updates: icon slots update themselves via Skin.lua; only active tracked bars re-tint here.
	Recolor = function(m, kit)
		if wasGameArt and not wasHoused then return end
		local v = viewers and viewers[4]
		if not v then return end
		local scale = v.size / BUTTON
		local acc = Accent()
		for item in v.frame.itemFramePool:EnumerateActive() do
			if not issecretvalue(item) then
				if not dressed[item] then
					PaintItem(m, kit, v, item)
				else
					local bar = item.Bar
					local hatch = LineH(item) >= 26 and Skin.HATCH_TALL or Skin.HATCH
					local set = kit:Bar(bar)
					kit:Art(set.track, hatch, WOVEN)
					kit:Tint(set.track, C.well, true)
					kit:Tint(bar:GetStatusBarTexture(), acc, true)
					bar:GetStatusBarTexture():SetAlpha(0)
					local d = drained[bar]
					if d then
						kit:Art(d.fill, hatch, WOVEN)
						kit:Tint(d.fill, acc, true)
					end
					kit:Tint(bar.Pip, Theme.light)
					kit:Text(bar.Name, UI.colors.text)
					if not wasHoused then Fine(kit:Frame(bar), scale) end
					local c = clocks[item]
					if c then c.text:SetTextColor(bar.Duration:GetTextColor()) end
				end
			end
		end
	end,

	Clear = function()
		for cooldown, item in pairs(swiped) do
			Shy.Slot.Unswipe(cooldown)
			cooldown:SetSwipeTexture(BLIZZARD_SWIPE, SwipeColor(item))
		end
		for texture in pairs(scaled) do texture:SetScale(1) end
		for bar, drain in pairs(drained) do
			LiftBar(bar, bar)
			drain.front:Hide()
			drain:Hide()
			bar:GetStatusBarTexture():SetAlpha(1)
		end
		for bar in pairs(aligned) do UnalignBar(bar) end
		for _, c in pairs(clocks) do
			c.binding:SetEnabled(false)
			c.frame:Hide()
		end
		wipe(swiped)
		wipe(scaled)
		wipe(dressed)
		wipe(worded)
	end,
})

-- (The tracked bars' housing came or went, or their scale in it changed: ShyDock's. Dressed again for it, and once
-- more against their icons when the new scale is on them, so the seam stays on whole pixels and the words fit it.)
local function Realign()
	if not (cooldowns.on and BuffBarCooldownViewer) then return end
	for item in BuffBarCooldownViewer.itemFramePool:EnumerateActive() do
		if not issecretvalue(item) and dressed[item] then
			AlignBar(item)
			Reword(cooldowns.kit, item)
		end
	end
end
Shy:On("SHY_TRACKED_HOUSING", function()
	if not cooldowns.on then return end
	cooldowns:Refresh()
	C_Timer.After(0, Realign)
end)
