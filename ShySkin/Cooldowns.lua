-- The cooldown manager (Blizzard_CooldownViewer): slots on the icons in its four viewers, and our fill on tracked bars.
--
-- Items are pooled, so each is painted as the game hands it out. Don't draw on the viewers: they lay out what's on them.
-- The game shows an item's state with separate textures: out of range, debuff type, pandemic (time to refresh).
-- Those only get new art, because the state behind them can be secret.
-- The kit can't undo swipe textures, texture scales or moved bars, so Clear does.
--
-- "Housed" bars are inside ShyDock's frame for tracked bars. They get no other frame, in any look.

local ADDON, ns = ...
local UI, Skin, Theme = Shy.UI, Shy.Skin, Shy.Theme
local C = Skin.colors

local SWIPE = "Interface\\AddOns\\ShySkin\\Media\\Swipe"
local BLIZZARD_SWIPE = "Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe"   -- from CooldownViewer.xml
local OVERLAY = "ui-hud-cooldownmanager-iconoverlay"                        -- atlas of the soft border around an icon

local BUTTON = 45    -- the button size our frame art is drawn for
local RIM = 3        -- how far the frame covers the icon
local GLOSS = 0.8    -- gloss alpha
local WOVEN = { tile = true }
local RIMLESS = UI.ICON_TRIM   -- crops an icon's dark rim
local WHITE = { 1, 1, 1 }

local viewers             -- { frame =, size =, paint =, bars = }
local borders             -- debuff border atlas -> color
local dressed = {}        -- items painted since the last Clear
local hooked = {}         -- items with a debuff border hook
local tiles = {}          -- tracked buff or bar -> its icon's slot
local swiped = {}         -- cooldown with our swipe -> its item
local scaled = {}         -- Blizzard textures we rescaled
local drained = setmetatable({}, { __mode = "k" })   -- status bar -> its BarDrain, kept after Clear
local aligned = {}        -- tracked bar -> its item, while AlignBar has moved it
local found = setmetatable({}, { __mode = "k" })   -- icon holder -> { mask, overlay }
local clocks = {}         -- tracked bar item -> our countdown on it (Clock)
local worded = {}         -- tracked bar item -> the text size last used on it
-- What the last Paint used. Recolors compares them.
local wasGameArt, wasHoused, wasGloss, wasTimer, wasRows

-- Reused, to avoid garbage for each item.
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

-- Finds the soft border by its atlas. It has no key.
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

-- Returns an icon's rounded mask and soft border, as { mask, overlay }. Either can be nil.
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

-- Scales our art, so a small icon gets a thinner frame.
local function Fine(regions, scale)
	for _, region in ipairs(regions) do region:SetScale(scale) end
end

-- The same for a Blizzard texture with our art on it. Clear undoes it.
local function FineArt(texture, scale)
	scaled[texture] = true
	texture:SetScale(scale)
end

-- The countdown can have a letter in it ("5 m"), so it needs a font that covers every alphabet.
local function Face(fontString)
	local _, size = fontString:GetFont()
	return UI.NameFont(math.floor((size or UI.TYPE.body) + 0.5), "OUTLINE")
end

-- Puts an icon in a slot, and returns the slot. `holder` is the frame the icon is on: the item, or a bar's icon box.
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

-- An icon with no slot, for bars that have another frame.
local function BareIcon(m, kit, holder, icon)
	local parts = Unnamed(holder, icon)
	kit:Unmask(icon, parts.mask)
	kit:Hide(parts.overlay)
	kit:Crop(icon, unpack(RIMLESS))
	if m.opt.gloss then ns.Gloss(kit, holder, BARE_GLOSS_OPTS) end
end

-- Returns the look's measures for a tracked bar (`timer` in the look), or nil when it has none.
local function OwnTimer()
	local timer = UI.LookSays("timer")
	return type(timer) == "table" and timer or nil
end

-- Returns the housing the tracked bars are in, or nil. Always nil in a look with a `timer`, which ignores the housing.
local function Housing()
	if UI.LookSays("timer") then return nil end
	return Shy.Console.BarsHousing()
end

-- The swipe color Blizzard last set. Tracked buffs don't store one: theirs is always the default.
local function SwipeColor(item)
	local c = item.cooldownSwipeColor
	if issecretvalue(c) or type(c) ~= "table" then c = CooldownViewerConstants.ITEM_COOLDOWN_COLOR end
	return c.r, c.g, c.b, c.a
end

local function PaintCooldown(kit, item)
	local cooldown = item.Cooldown
	if not swiped[cooldown] then
		swiped[cooldown] = item
		Shy.Slot.Swipe(cooldown, { color = { SwipeColor(item) }, square = SWIPE })
	end
	local numbers = cooldown:GetCountdownFontString()
	if numbers then kit:FontObject(numbers, Face(numbers)) end
end

-- Turns a texture Blizzard shows and hides into the slot's glow. x, y: how far it reaches past the slot.
local function Lit(kit, texture, color, scale, x, y)
	kit:Lit(texture, texture:GetParent(), color, (x or 0) / scale, (y or 0) / scale)
	FineArt(texture, scale)
end

-- Returns the debuff type's color, false when there's no border, or nil when the atlas is secret or unknown.
local function Kind(border)
	local art = border.Texture
	local frame, shown, atlas = border:IsShown(), art:IsShown(), art:GetAtlas()
	if issecretvalue(frame) or issecretvalue(shown) or issecretvalue(atlas) then return nil end
	if not (frame and shown) or type(atlas) ~= "string" or atlas == "" then return false end
	return borders[atlas:lower()]
end

-- Colors the slot by debuff type. When that can't be read, Blizzard's border shows instead of our frame.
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

-- Moves the bar's text and spark (Pip) to another frame. BarDrain's fill is a child frame, so it would cover them.
local function LiftBar(bar, parent)
	if bar.Name then bar.Name:SetParent(parent) end
	if bar.Duration then bar.Duration:SetParent(parent) end
	if bar.Pip then bar.Pip:SetParent(parent) end
end

-- Our fill for a bar, made once. `front` holds the text and spark, clipped to the bar because the spark is taller.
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

-- A countdown that covers the game's on a tracked bar, made once. The game writes whole seconds ("3031") every
-- frame, from values that are secret in combat, so its text can't be changed. Ours reads "50m".
-- A duration binding updates it.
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

-- Styles our countdown and puts it where the game's is.
local function DressClock(item, size)
	local bar, c = item.Bar, Clock(item)
	c.frame:SetFrameLevel(bar:GetFrameLevel() + 5)
	local rows = UI.LookSays("rows")
	if rows and rows.font then
		c.text:SetFontObject(UI.BarFont(size))
	else
		c.text:SetFont(Shy.FONT_ROUNDED, size, "OUTLINE")
	end
	UI.BarShadow(c.text)
	c.text:SetTextColor(bar.Duration:GetTextColor())
	c.text:ClearAllPoints()
	c.text:SetPoint("RIGHT", bar.Duration, "RIGHT", 0, 0)
end

-- Returns the duration the bar counts down, or nil if it can't be read. In combat the game refuses an aura's, and an
-- aura that's already gone errors.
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

-- Shows our countdown, or the game's when ours can't run. Hooks the bar once, to run again when the game updates it.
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

-- Measures from CooldownViewer.xml. GAP: between icon and bar. TRACK: how far the background reaches past the bar (left,
-- top, right, bottom). PIP: the spark's width, height and y offset. TEXT: the size of NumberFontNormal.
local GAME = { BAR = 19, GAP = 2, TRACK = { 2, 2, 4, 7 }, PIP = { 10, 46, -1 }, TEXT = 14 }

-- The gap between a bar and its icon. With our slot and frame there's none, so their borders share a line.
local function Seam(item)
	if Housing() then return UI.Px(GAME.GAP, Shy.Per(item), 1) end
	local own = OwnTimer()
	if own then return own.SEAM end
	return ns.GameArt() and GAME.GAP or 0
end

-- The height AlignBar gives a bar: the item's. The bar itself may not be laid out yet on a new item.
local function LineH(item)
	local h = item:GetHeight()
	return (not issecretvalue(h) and type(h) == "number" and h >= 18) and h or 30
end

-- Makes the bar as tall as its icon and closes the gap between them. When the icon is hidden (name only), the bar
-- takes its place.
local function AlignBar(item)
	local box, bar = item.Icon, item.Bar
	if not (box and bar) then return end
	local shown = box:IsShown()
	if issecretvalue(shown) then return end
	aligned[bar] = item
	-- A look's bar (OwnTimer) is thinner than the icon, to leave room for its ring.
	local own = OwnTimer()
	local inset = own and LineH(item) * own.IN or 0
	bar:ClearAllPoints()
	bar:SetPoint("TOPLEFT", box, shown and "TOPRIGHT" or "TOPLEFT", shown and Seam(item) or 0, -inset)
	bar:SetPoint("BOTTOMRIGHT", item, "BOTTOMRIGHT", own and -own.ring.x or 0, inset)
end

-- Sets the anchors Blizzard would (SetBarContent). They depend on whether the icon shows, so saved ones could be stale.
local function UnalignBar(bar)
	local item = aligned[bar]
	if not item then return end
	aligned[bar] = nil
	local shown = item.Icon:IsShown()
	local beside = issecretvalue(shown) or shown
	bar:ClearAllPoints()
	bar:SetPoint("LEFT", item.Icon, beside and "RIGHT" or "LEFT", beside and GAME.GAP or 0, 0)
	bar:SetPoint("RIGHT", item, "RIGHT", 0, 0)
end

-- Text size for a bar `lineH` tall: two thirds of it, so it stays readable where a layout shrinks the bars. Never
-- larger on screen than the game's text there.
local function WordSize(item, lineH)
	local size = lineH * 2 / 3
	local mine, ui = item:GetEffectiveScale(), UIParent:GetEffectiveScale()
	if not (issecretvalue(mine) or issecretvalue(ui)) and mine > 0 and ui > 0 then
		size = math.min(size, GAME.TEXT * ui / mine)
	end
	return math.max(8, math.floor(size + 0.5))
end

-- Sets the bar's fonts, and places the name on the left and the time on the right.
local function Words(kit, item, lineH)
	local box, bar = item.Icon, item.Bar
	local size = WordSize(item, lineH)
	worded[item] = size
	local inset = math.max(4, math.floor(size / 2 + 0.5))
	kit:Font(box.Applications, Shy.FONT_ROUNDED, math.max(8, size - 4), "OUTLINE")
	-- BarWords is false unless the look has a bar font.
	if not kit:BarWords(bar.Name, size) then
		kit:FontObject(bar.Name, UI.NameFont(size, "OUTLINE"))
	end
	if not kit:BarWords(bar.Duration, size) then
		kit:Font(bar.Duration, Shy.FONT_ROUNDED, size, "OUTLINE")
	end
	kit:Place(bar.Name, nil, size, Pt(PT1, "LEFT", bar, "LEFT", inset, 0), Pt(PT2, "RIGHT", bar, "RIGHT", -(inset + size), 0))
	kit:Place(bar.Duration, nil, size, Pt(PT1, "RIGHT", bar, "RIGHT", -inset, 0))
	DressClock(item, size)
end

-- Our fill and track in place of the game's. `tall` picks the hatch drawn for tall bars.
local function Fill(kit, bar, tall)
	local set = kit:Bar(bar)
	kit:Art(set.track, tall and Skin.HATCH_TALL or Skin.HATCH, WOVEN)
	kit:Tint(set.track, C.well, true)
	kit:Tint(bar:GetStatusBarTexture(), Accent(), true)
	bar:GetStatusBarTexture():SetAlpha(0)   -- BarDrain draws the fill, and only needs this one's edge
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
	Fine(kit:Frame(bar), scale)
	Words(kit, item, lineH)
	FollowKind(m, item)
	ShowKind(kit, item)
end

-- A bar in ShyDock's housing. There's no slot to color by debuff type, so the game's border shows, pulled in to the
-- icon's edge: nothing may reach past the item, or it would cover the housing's frame.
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

-- A bar in a look that keeps the game's art. AlignBar makes it taller, since the game's is too thin to read in a layout
-- that shrinks it, so the track and spark have to grow with it.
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

-- The border around a look's bar (OwnTimer): two ends and a stretched middle, drawn at `k` times their size.
local function Ring(kit, bar, own, k)
	local says = own.ring
	local ring = ns.Own(kit, bar, "ring", function(owner)
		local f = CreateFrame("Frame", nil, owner)
		f:EnableMouse(false)
		f.left, f.run, f.right = f:CreateTexture(nil, "ARTWORK"), f:CreateTexture(nil, "ARTWORK"), f:CreateTexture(nil, "ARTWORK")
		for _, end_ in ipairs({ { f.left, "LEFT" }, { f.right, "RIGHT" } }) do
			end_[1]:SetPoint("TOP" .. end_[2])
			end_[1]:SetPoint("BOTTOM" .. end_[2])
		end
		f.run:SetPoint("TOPLEFT", f.left, "TOPRIGHT")
		f.run:SetPoint("BOTTOMRIGHT", f.right, "BOTTOMLEFT")
		return f
	end)
	local wide = UI.DressCut(ring.left, own, says.art, 0, says.ends)
	if not wide then return ring:Hide() end
	UI.DressCut(ring.run, own, says.art, says.ends, wide - says.ends)
	UI.DressCut(ring.right, own, says.art, wide - says.ends, wide)
	ring.left:SetWidth(says.ends * k)
	ring.right:SetWidth(says.ends * k)
	ring:ClearAllPoints()
	ring:SetPoint("TOPLEFT", bar, "TOPLEFT", -says.x * k, says.y * k)
	ring:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", says.x * k, (says.y + 10 - says.tall) * k)
end

local PIP_ART = { coords = {}, blend = "ADD" }

-- Paints a bar with the look's measures. `own` comes from OwnTimer.
local function OwnBar(m, kit, item, own)
	local box, bar = item.Icon, item.Bar
	AlignBar(item)
	tiles[item] = nil
	BareIcon(m, kit, box, box.Icon)
	local lineH = LineH(item)
	local k = lineH * (1 - 2 * own.IN) / 10   -- the look's measures are for a bar 10 tall
	kit:Bar(bar, { track = own.ground })
	kit:Tint(bar:GetStatusBarTexture(), own.fill, true)
	kit:Hide(bar.BarBG)
	Ring(kit, bar, own, k)
	local light = UI.GamePiece(own.spark.art, own.look)
	if light and bar.Pip then
		local at = PIP_ART.coords
		at[1], at[2], at[3], at[4] = light.leftTexCoord, light.rightTexCoord, light.topTexCoord, light.bottomTexCoord
		kit:Art(bar.Pip, light.file, PIP_ART)
		local metal = UI.NativeMetal()
		if metal then kit:Tint(bar.Pip, metal) end
		kit:Place(bar.Pip, own.spark.size * k, own.spark.size * k, Pt(PT1, "CENTER", bar:GetStatusBarTexture(), "RIGHT", 0, 0))
	end
	kit:Text(bar.Name, WHITE)
	kit:Text(bar.Duration, WHITE)
	Words(kit, item, lineH)
end

-- Sets the text again if the bar's size on screen changed (Edit Mode's icon size, or a layout's).
local function Reword(kit, item)
	local lineH = LineH(item)
	if worded[item] ~= WordSize(item, lineH) then Words(kit, item, lineH) end
end

local function MarkFrame(f)
	if type(f) == "table" and f.HookScript then Shy.Scriptless(f) end
end

-- The game refuses to show or hide these with secret values once they carry an addon's script (Shy.Scriptless).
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
	local own = v.bars and OwnTimer() or nil
	if own then
		dressed[item] = true
		OwnBar(m, kit, item, own)
	elseif ns.GameArt() and not housed then
		if v.bars then
			AlignBar(item)
			if dressed[item] then Reword(kit, item) else GameBar(kit, item) end
		end
		dressed[item] = true
	elseif dressed[item] then
		-- Handed out again: Blizzard has just moved the bar, and may have given it a new fill.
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

-- True when the pandemic border gets our art. Housed bars always do: the game's reaches too far past the bar.
local function Pandemic(v)
	return not ns.GameArt() or (v.bars and Housing() ~= nil)
end

-- Blizzard puts the pandemic border 6 outside an icon, and 9 by 10 outside a bar.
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
	desc = "The game's cooldown manager gets your icon frames, with its bars in your color.",
	group = "screen",
	console = true, plate = true,   -- also on with one of our layouts, or our cooldown manager alone (ModuleMixin:IsOn)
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
		-- SetBarContent moves every bar.
		hooksecurefunc(BuffBarCooldownViewer, "SetBarContent", function(viewer)
			if not m.on then return end
			for item in viewer.itemFramePool:EnumerateActive() do
				if not issecretvalue(item) and dressed[item] then AlignBar(item) end
			end
		end)
		-- Auras can be read again after combat, so our countdown can come back.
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
		wasTimer, wasRows = UI.LookSays("timer"), UI.LookSays("rows")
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
		return wasTimer == UI.LookSays("timer") and wasRows == UI.LookSays("rows") and wasGameArt == ns.GameArt() and wasHoused == (Housing() ~= nil) and wasGloss == (m.opt.gloss == true)
	end,

	-- Slots follow the theme by themselves, so only the tracked bars need it.
	Recolor = function(m, kit)
		if wasTimer or (wasGameArt and not wasHoused) then return end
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

-- The bars were put in the housing, taken out, or rescaled in it. The new scale is only set after the event, so the gap
-- and text size are done again a frame later.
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
