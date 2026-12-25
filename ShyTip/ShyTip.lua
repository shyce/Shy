-- Places the default tooltips at the cursor, hides them without a fade, and colors them.
--
-- With "Tooltips as cards" on, Wing.lua makes the default tooltip invisible and shows its content on a card. The
-- tooltip still exists underneath, and the card takes a unit's colors from it (ns.LookOf).
--
-- Blizzard resets a tooltip's colors every time it hides or changes style, so ours are applied again after
-- SharedTooltip_SetBackdropStyle.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyTip\\Media\\"
local UI, Skin = Shy.UI, Shy.Skin

local T = Shy:NewAddon(ADDON, {
	suffix = "Tip",
	category = "interface",
	icon = MEDIA .. "ShyTip",
	smallIcon = MEDIA .. "ShyTipSmall",
	savedVariables = "ShyTipDB",
	-- Settings included when you share your setup.
	share = { settings = "bgTint colorBorder colorBy colorHealth colorName colors customBg danger emotes enabled follow font grayTapped "
		.. "hideInCombat hideOnTarget instantHide point replace scale shyLook specialBorder strip theme x y" },
	-- Applied when the addon is turned off without a reload. Together they leave the default tooltips untouched.
	rest = { enabled = false, replace = false, shyLook = false, customBg = false, theme = false, danger = false,
		instantHide = false, hideInCombat = false, hideOnTarget = false, font = "default", scale = 1 },
	defaults = {
		-- position
		enabled = true,          -- anchor default tooltips to the cursor
		follow = true,           -- keep tracking the cursor while shown
		point = "BOTTOMLEFT",    -- which corner of the tooltip sits at the cursor
		x = 16,
		y = 8,
		scale = 1,
		-- hiding
		instantHide = true,      -- no fade out when the mouse leaves a unit
		hideInCombat = false,
		hideOnTarget = true,     -- no tooltip in the world for the unit you have targeted
		-- look
		replace = true,          -- cards instead of default tooltips (Wing.lua)
		emotes = true,           -- emotes in unit right-click menus (Unit.lua)
		strip = false,           -- pings and raid markers while Shift is held (Strip.lua)
		shyLook = true,          -- dark background and steel border on default tooltips
		customBg = false,        -- use colors.background instead
		font = "default",
		-- unit colors
		theme = true,
		colorBy = "smart",       -- smart | reaction | class
		colorBorder = true,
		colorName = true,
		colorHealth = true,
		bgTint = 0.15,
		specialBorder = true,    -- a different border for elites, rares and bosses
		grayTapped = true,
		danger = true,           -- mark dangerous mobs
		-- Copies, because players can change them.
		colors = {
			hostile   = Shy.CopyTable(Shy.Theme.REACTION.hostile),
			neutral   = Shy.CopyTable(Shy.Theme.REACTION.neutral),
			friendly  = Shy.CopyTable(Shy.Theme.REACTION.friendly),
			tapped    = Shy.CopyTable(Shy.Theme.REACTION.tapped),
			elite     = Shy.CopyTable(Shy.Theme.CLASSIFICATION.elite),
			rare      = Shy.CopyTable(Shy.Theme.CLASSIFICATION.rare),
			rareelite = { 0.72, 0.45, 1.00 },   -- the theme uses the rare color for these
			worldboss = Shy.CopyTable(Shy.Theme.CLASSIFICATION.worldboss),
			background = { 0, 0, 0 },
		},
	},
})
ns.T = T

-- Returns ShyGear if it's loaded and its "In item tooltips" setting is on, otherwise nil.
function ns.GearSays()
	local gear = Shy.addons.Gear
	return gear ~= nil and gear.db ~= nil and gear.db.tooltip == true and gear or nil
end

ns.POINTS = {
	"TOPLEFT", "TOP", "TOPRIGHT",
	"LEFT", "CENTER", "RIGHT",
	"BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT",
}
ns.OFFSET = 100   -- the largest offset from the cursor

-- `font` is the file for Latin text. Fonts without a `cyrillic` file use the game's (Family).
ns.FONTS = {
	{ value = "default",  text = "Game default" },
	{ value = "shy",      text = "Lilita One",       font = Shy.FONT, cyrillic = Shy.FONT_ROUNDED },
	{ value = "friz",     text = "Friz Quadrata",    font = "Fonts\\FRIZQT__.TTF", cyrillic = "Fonts\\FRIZQT___CYR.TTF" },
	{ value = "arialn",   text = "Arial Narrow",     font = "Fonts\\ARIALN.TTF", cyrillic = "Fonts\\ARIALN.TTF" },
	{ value = "morpheus", text = "Morpheus",         font = "Fonts\\MORPHEUS.TTF", cyrillic = "Fonts\\MORPHEUS_CYR.ttf" },
	{ value = "skurri",   text = "Skurri",           font = "Fonts\\SKURRI.TTF" },
}

-- Restyled from load. Other tooltips are picked up the first time the game styles them (Adopt).
local DRESSED = {
	"GameTooltip", "ItemRefTooltip",
	"ShoppingTooltip1", "ShoppingTooltip2", "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2",
}

local db
local defaultAnchored = setmetatable({}, { __mode = "k" })  -- tooltips placed by GameTooltip_SetDefaultAnchor
local hooked = {}
-- tooltip -> its colors:
--   center, border                      Blizzard's, to restore
--   dressed                             the background or border has our colors
--   based                               ResetLook has run and nothing has changed since
--   unit                                it has unit colors
--   edge, wash, health, class, danger   the unit colors, for the card
--   frost, frosted, frostColor          the Frost texture and the color it was last painted for
--   mark                                the danger mark's frame
local looks = setmetatable({}, { __mode = "k" })

-- Position

local placed = setmetatable({}, { __mode = "k" })   -- tooltip -> { x, y, scale, point, dx, dy } from the last move

-- A unit's card goes below and right of the cursor, so neither the cursor nor the unit is covered. The corner and
-- offset settings don't apply to it. These are fractions of the cursor's size.
local UNDER = { across = 0.4, down = 0.85 }
local underCursor = setmetatable({}, { __mode = "k" })   -- tooltip showing a unit's card -> cursor size in screen units

-- Does nothing if the position hasn't changed. `again` moves it anyway, for when the game has just placed it.
local function PlaceAtCursor(tip, again)
	local x, y = GetCursorPosition()
	local scale = tip:GetEffectiveScale()
	local point, dx, dy = db.point, db.x, db.y
	local side = underCursor[tip]
	if side then point, dx, dy = "TOPLEFT", side * UNDER.across / scale, -side * UNDER.down / scale end
	local at = placed[tip]
	if not again and at and at[1] == x and at[2] == y and at[3] == scale and at[4] == point and at[5] == dx and at[6] == dy then
		return
	end
	if not at then
		at = {}
		placed[tip] = at
	end
	at[1], at[2], at[3], at[4], at[5], at[6] = x, y, scale, point, dx, dy
	tip:ClearAllPoints()
	tip:SetPoint(point, UIParent, "BOTTOMLEFT", x / scale + dx, y / scale + dy)
end

-- Runs while the game fills in the tooltip, before the card is anchored to it.
local function UnderCursor(tip)
	if not (db.enabled and db.replace and defaultAnchored[tip]) then return end
	underCursor[tip] = UI.CursorSide() * UIParent:GetEffectiveScale()
	PlaceAtCursor(tip, true)
end

-- Look: border, background, name and health bar colors

local function SetBorder(tip, r, g, b, a)
	tip.NineSlice:SetBorderColor(r, g, b, a or 1)
end

local function SetCenter(tip, r, g, b, a)
	tip.NineSlice:SetCenterColor(r, g, b, a or 1)
end

-- Returns the tooltip's entry in `looks`. The first call saves Blizzard's colors, so make it before recoloring.
local function Look(tip)
	local l = looks[tip]
	if not l then
		local nine = tip.NineSlice
		l = { center = { nine:GetCenterColor() }, border = { nine:GetBorderColor() } }
		looks[tip] = l
	end
	return l
end

-- Your own background color, the theme's, or nil for Blizzard's.
local function BaseColor()
	return (db.customBg and db.colors.background) or (db.shyLook and UI.colors.panel) or nil
end

local function BaseCenter(l)
	local c = BaseColor()
	if c then return c[1], c[2], c[3], Shy.Theme.TipStrength() end
	return unpack(l.center)
end

local FROST_INSET = 4   -- keeps it inside the border

-- Adds a texture behind the background so text underneath the tooltip doesn't show through. Clear l.frosted to
-- repaint it when a color table's values have changed.
local function Frost(tip, l)
	local c = BaseColor()
	if not c then
		if l.frost then l.frost:Hide() end
		l.frosted = nil
		return
	end
	if not l.frost then
		l.frost = tip:CreateTexture(nil, "BACKGROUND", nil, -8)
		l.frost:SetPoint("TOPLEFT", FROST_INSET, -FROST_INSET)
		l.frost:SetPoint("BOTTOMRIGHT", -FROST_INSET, FROST_INSET)
	end
	if l.frosted ~= c then
		local fc = l.frostColor
		if not fc then
			fc = { 0, 0, 0 }
			l.frostColor = fc
		end
		fc[1], fc[2], fc[3] = c[1], c[2], c[3]
		UI.Frost(l.frost, fc)
		l.frosted = c
	end
	l.frost:Show()
end

-- True when a card is shown instead and the tooltip can't be seen, so styling it would be wasted work.
local function Replaced(tip)
	return ns.Wing ~= nil and db ~= nil and db.replace == true and (tip:GetAlpha() == 0 or not tip:IsShown())
end

local function BaseBorder(l)
	if db.shyLook then
		local c = Skin.colors.metal
		return c[1], c[2], c[3], 1
	end
	return unpack(l.border)
end

-- Removes unit colors and applies the base background and border. The game clears a tooltip five times a second
-- while you point at a button, so l.based skips the work when nothing has changed. `force` runs it regardless, even
-- on a tooltip you can't see.
local function ResetLook(tip, force)
	local l = Look(tip)
	if l.based and not force then return end
	l.unit, l.health, l.class = nil, nil, nil
	l.edge, l.wash, l.danger = nil, nil, nil
	if l.mark then l.mark:Hide() end
	if not force and Replaced(tip) then
		l.based = nil
		return
	end
	local ours = db.shyLook or db.customBg
	if ours or l.dressed then
		SetBorder(tip, BaseBorder(l))
		SetCenter(tip, BaseCenter(l))
		Frost(tip, l)
		l.dressed = ours or nil
	end
	l.based = true
end

-- Makes the next ResetLook run. `painted` repaints the frost too, for a theme or setting change.
local function Unbased(tip, painted)
	local l = Look(tip)
	l.based = nil
	if painted then l.frosted = nil end
end

local function Color(key)
	local c = db.colors[key]
	return c[1], c[2], c[3]
end

local function ReactionColor(unit)
	local reaction = UnitReaction(unit, "player")
	if not reaction then return end
	if reaction <= 3 then return Color("hostile") end
	if reaction == 4 then return Color("neutral") end
	return Color("friendly")
end

-- Returns a class's color as { r, g, b }, cached. nil for an unknown or secret class.
local classColors = {}
function ns.ClassColor(class)
	if type(class) ~= "string" or issecretvalue(class) then return nil end
	local kept = classColors[class]
	if kept == nil then
		local color = Shy.ClassColor(class)
		kept = color and { color:GetRGB() } or false
		classColors[class] = kept
	end
	return kept or nil
end

local function ClassColor(unit)
	local _, class = UnitClass(unit)
	local c = ns.ClassColor(class)
	if c then return c[1], c[2], c[3] end
end

-- Returns r, g, b, and true if it's a class color. Returns nothing when the unit gets no color.
local function UnitColor(unit)
	if db.grayTapped and UnitIsTapDenied(unit) then return Color("tapped") end
	local isPlayer = UnitIsPlayer(unit)
	if db.colorBy == "reaction" then return ReactionColor(unit) end
	if isPlayer then
		local r, g, b = ClassColor(unit)
		if r then return r, g, b, true end
	end
	if db.colorBy == "smart" then return ReactionColor(unit) end
end

local SPECIAL = { elite = true, rare = true, rareelite = true, worldboss = true }

-- Returns { r, g, b, a }, the same table each time for the same color. A unit's tooltip is rewritten constantly, and
-- this avoids making garbage. Never change the table. The cache is emptied when it reaches MOST.
local inks = { by = {}, n = 0, MOST = 64 }
local function Same(r, g, b, a)
	-- Secret values and NaN can't be table keys.
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) or issecretvalue(a) then return { r, g, b, a } end
	if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" or r ~= r or g ~= g or b ~= b or a ~= a then
		return { r, g, b, a }
	end
	local byR = inks.by[r]
	if not byR then
		byR = {}
		inks.by[r] = byR
	end
	local byG = byR[g]
	if not byG then
		byG = {}
		byR[g] = byG
	end
	local byB = byG[b]
	if not byB then
		byB = {}
		byG[b] = byB
	end
	local t = byB[a or false]
	if not t then
		if inks.n >= inks.MOST then
			inks.by, inks.n = {}, 0
		end
		t = { r, g, b, a }
		byB[a or false], inks.n = t, inks.n + 1
	end
	return t
end
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("tip: a unit's colors", function() inks.by, inks.n = {}, 0 end, function() return inks.n end)
end

local function StyleUnit(tip, unit)
	local l = Look(tip)
	l.unit, l.based = true, nil
	local r, g, b, classed = UnitColor(unit)
	l.class = classed and Same(r, g, b) or nil

	local br, bg, bb
	if db.colorBorder then br, bg, bb = r, g, b end
	local class = UnitClassification(unit)
	if db.specialBorder and SPECIAL[class] then br, bg, bb = Color(class) end
	if br then
		SetBorder(tip, br, bg, bb, 1)
		l.dressed = true
		l.edge = Same(br, bg, bb)
	end

	if not r then return end
	if db.colorName then tip.TextLeft1:SetTextColor(r, g, b) end
	if db.bgTint > 0 then
		local cr, cg, cb, ca = BaseCenter(l)
		local t = db.bgTint
		SetCenter(tip, cr + (r - cr) * t, cg + (g - cg) * t, cb + (b - cb) * t, ca)
		l.dressed = true
		l.wash = Same(r, g, b, t)
	end
	if db.colorHealth then
		l.health = Same(r, g, b)
		tip.StatusBar:SetStatusBarColor(r, g, b)
	end
end

-- Danger mark: brackets in the corners of a dangerous mob's tooltip and a light that crosses its top edge. The level
-- is colored too, with how far it is above yours beside it.

-- Grade 1 starts STEEP levels above you and grade 2 DIRE levels above. Elites and rares go up a grade, but aren't
-- marked once they're OUTGROWN levels below you. World bosses are always grade 3.
local STEEP, DIRE, OUTGROWN = 3, 5, 5
local CAUTION, DANGER = { 1.00, 0.54, 0.24 }, { 1.00, 0.23, 0.18 }
local PACE = { { 3.4, 1.9 }, { 2.0, 1.1 }, { 1.5, 0.8 } }   -- by grade: seconds between crossings, seconds each takes
local BRACKET, THICK, INSET = 9, 1.6, 0.4   -- arm length, thickness, distance from the corner
local LIGHT_W = 40
local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local SKULL = "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:0|t"

-- Returns the grade (1 to 3, nil for no danger), the level, and how many levels above you it is. Grade 3 is a boss or
-- a level the game hides ("??"), and has no third value.
local function Danger(unit)
	local can, dead = UnitCanAttack("player", unit), UI.UnitDead(unit)
	if issecretvalue(can) or issecretvalue(dead) or not can or dead then return end
	local level, class = UnitLevel(unit), UnitClassification(unit)
	if issecretvalue(level) or issecretvalue(class) or type(level) ~= "number" then return end
	if level <= 0 or class == "worldboss" then return 3, level end
	local above = level - UnitLevel("player")
	if above <= -OUTGROWN then return end
	local special = SPECIAL[class]
	if above >= DIRE or (special and above >= STEEP) then return 2, level, above end
	if above >= STEEP or special then return 1, level, above end
end

-- Mixes a color with white, from 0 (none) to 1 (all white).
local function Lit(c, white)
	return c[1] + (1 - c[1]) * white, c[2] + (1 - c[2]) * white, c[3] + (1 - c[3]) * white
end

-- Moves the light across the top edge. Between crossings it waits past the end, where the clip frame hides it.
local function Run(self)
	local t = (GetTime() - self.since) % self.cycle
	local span = self.clip:GetWidth() + LIGHT_W
	self.light:SetPoint("LEFT", self.clip, "LEFT", math.min(t / self.crossing, 1) * span - LIGHT_W, 0)
end

-- Sizes the bars to whole pixels when the tooltip's scale changes, so they stay crisp.
local function Thick(m, tip)
	local scale = tip:GetEffectiveScale()
	if m.scale == scale then return end
	m.scale = scale
	local thick = PixelUtil.GetNearestPixelSize(THICK, scale, 1)
	for i, bar in ipairs(m.brackets) do
		if i % 2 == 1 then bar:SetSize(BRACKET, thick) else bar:SetSize(thick, BRACKET) end
	end
	m.clip:SetHeight(thick)
	m.light:SetSize(LIGHT_W, thick)
end

-- Returns the tooltip's mark, building it the first time.
local function Mark(tip)
	local l = Look(tip)
	if l.mark then return l.mark end
	local m = CreateFrame("Frame", nil, tip)
	m:SetAllPoints()
	m.scale = tip:GetEffectiveScale()
	local thick = PixelUtil.GetNearestPixelSize(THICK, m.scale, 1)
	m.brackets = {}
	for i, corner in ipairs(CORNERS) do
		local x, y = i % 2 == 1 and INSET or -INSET, i <= 2 and -INSET or INSET
		local across, down = m:CreateTexture(nil, "OVERLAY"), m:CreateTexture(nil, "OVERLAY")
		across:SetSize(BRACKET, thick)
		down:SetSize(thick, BRACKET)
		across:SetPoint(corner, x, y)
		down:SetPoint(corner, x, y)
		m.brackets[#m.brackets + 1] = across
		m.brackets[#m.brackets + 1] = down
	end
	m.clip = CreateFrame("Frame", nil, m)
	m.clip:SetPoint("TOPLEFT", BRACKET + INSET, -INSET)
	m.clip:SetPoint("TOPRIGHT", -BRACKET - INSET, -INSET)
	m.clip:SetHeight(thick)
	m.clip:SetClipsChildren(true)
	m.light = CreateFrame("Frame", nil, m.clip)
	m.light:SetSize(LIGHT_W, thick)
	m.light:SetPoint("LEFT", m.clip, "LEFT", -LIGHT_W, 0)
	-- Two halves, so the light fades out at both ends.
	m.rise, m.fall = m.light:CreateTexture(nil, "OVERLAY"), m.light:CreateTexture(nil, "OVERLAY")
	m.rise:SetPoint("TOPLEFT")
	m.rise:SetPoint("BOTTOMRIGHT", m.light, "BOTTOM")
	m.fall:SetPoint("TOPLEFT", m.light, "TOP")
	m.fall:SetPoint("BOTTOMRIGHT")
	for _, t in ipairs({ m.rise, m.fall }) do
		t:SetColorTexture(1, 1, 1)
		t:SetBlendMode("ADD")
	end
	m.hid = -1
	m:Hide()
	m:SetScript("OnHide", function(self) self.hid = GetTime() end)
	m:SetScript("OnUpdate", Shy.Clocked("tip: a danger mark's light", Run))
	l.mark = m
	return m
end

-- Shows the mark and returns its color. Runs every time the game rewrites the tooltip.
local function Arm(tip, grade)
	local m = Mark(tip)
	local c = grade == 1 and CAUTION or DANGER
	Thick(m, tip)
	if m.grade ~= grade then
		m.grade = grade
		local r, g, b = Lit(c, 0.3)
		for _, t in ipairs(m.brackets) do t:SetColorTexture(r, g, b) end
		r, g, b = Lit(c, 0.6)
		Shy.Gradient(m.rise, "HORIZONTAL", c[1], c[2], c[3], 0, r, g, b, 1)
		Shy.Gradient(m.fall, "HORIZONTAL", r, g, b, 1, c[1], c[2], c[3], 0)
	end
	m.cycle, m.crossing = PACE[grade][1], PACE[grade][2]
	-- A rewrite hides the mark for a moment. Don't restart the light for that.
	if not m:IsShown() and GetTime() - m.hid > 0.1 then m.since = GetTime() end
	m:Show()
	return c
end

-- Colors the level in the tooltip's "Level 12" line and puts "+5" or a skull at the right.
local function LevelLine(tip, level, above, color)
	local name = tip:GetName()
	local text = level > 0 and tostring(level) or "??"
	local find = TOOLTIP_UNIT_LEVEL:format(text)
	for i = 2, tip:NumLines() do
		local left = _G[name .. "TextLeft" .. i]
		local said = left and left:GetText()
		if not issecretvalue(said) and said then
			local from, to = said:find(find, 1, true)
			if from then
				left:SetText(said:sub(1, from - 1) .. TOOLTIP_UNIT_LEVEL:format(UI.Wrap(color, text)) .. said:sub(to + 1))
				local gap = (level <= 0 and SKULL) or (above and above > 0 and ("+" .. above))
				local right = gap and _G[name .. "TextRight" .. i]
				if right then
					right:SetText(gap)
					right:SetTextColor(color[1], color[2], color[3])
					right:Show()
				end
				return
			end
		end
	end
end

local function Warn(tip, unit)
	local grade, level, above = Danger(unit)
	if not grade then return end
	local l = Look(tip)
	l.unit, l.based = true, nil
	local color = Arm(tip, grade)
	local d = l.dangerKept
	if not (d and d.base == color and d.above == above and d.pace == PACE[grade][1]) then
		d = { color = { Lit(color, 0.3) }, pace = PACE[grade][1], base = color, above = above }
		l.dangerKept = d
	end
	l.danger = d
	LevelLine(tip, level, above, color)
end

function ns.LookOf(tip)
	return looks[tip]
end

-- True for your target's tooltip in the world, when that should stay hidden. The target frame's tooltip uses another
-- unit token, so it still shows.
local function OverTarget(tip)
	if not db.hideOnTarget then return false end
	local _, unit = tip:GetUnit()
	if issecretvalue(unit) or unit ~= "mouseover" then return false end
	local same = UnitIsUnit("mouseover", "target")
	return not issecretvalue(same) and same == true
end

-- Whether the hide settings keep this tooltip hidden right now.
function ns.Hushed(tip)
	if db == nil or defaultAnchored[tip] ~= true then return false end
	return (db.hideInCombat and InCombatLockdown()) or OverTarget(tip)
end

-- tooltip -> { tag }: a unit's nameplate mark (ShyPlates' tag format), so Unit.lua can show it on the card. Set by
-- other addons through Shy.Tip.Glance and dropped when the tooltip is cleared.
local glances = setmetatable({}, { __mode = "k" })

function ns.GlanceOf(tip)
	return glances[tip]
end

-- For other addons:
--   MarksDanger()       ShyQuest leaves out its danger warning when this is true
--   Compares()          ShyGear leaves out its list of stats when this is true (Compare.lua lists them)
--   Glance(tip, about)  see `glances`
Shy.Tip = {
	MarksDanger = function() return db ~= nil and db.danger == true end,
	Compares = function() return db ~= nil and db.replace == true and ns.Compare ~= nil end,
	Glance = function(tip, about) glances[tip] = about end,
}

local function OnTooltipUnit(tip)
	if tip ~= GameTooltip or not db then return end
	UnderCursor(tip)
	if not (db.theme or db.danger) then return end
	local _, unit = tip:GetUnit()
	-- pcall, because unit functions can error even when the unit isn't secret.
	if issecretvalue(unit) or not unit then return end
	if db.theme then pcall(StyleUnit, tip, unit) end
	if db.danger then pcall(Warn, tip, unit) end
end

-- Fonts and scale

-- The tooltip's font objects have one file per alphabet. Setting a single file would break Cyrillic, Korean and
-- Chinese names, so a chosen font becomes a family too, with the game's files for the alphabets it lacks.
local FONT_OBJECTS = { "GameTooltipHeaderText", "GameTooltipText", "GameTooltipTextSmall" }
local CYRILLIC = "Fonts\\FRIZQT___CYR.TTF"
local kept = {}   -- name -> a copy of Blizzard's font object, for "Game default"

local function Family(choice, original)
	local _, height, flags = original:GetFont()
	local files = { roman = choice.font, russian = choice.cyrillic or CYRILLIC }
	return UI.NameFont(math.floor(height + 0.5), flags, files, "tip_" .. choice.value)
end

-- Applies the font setting.
function ns.Fonts()
	local choice
	for _, f in ipairs(ns.FONTS) do
		if f.value == db.font then choice = f end
	end
	for _, name in ipairs(FONT_OBJECTS) do
		local fo = _G[name]
		if fo then
			if not kept[name] then
				kept[name] = CreateFont("ShyTipKept" .. name)
				kept[name]:CopyFontObject(fo)
			end
			if choice and choice.font then
				-- SetFontObject changes the alignment and color too, so put them back.
				local justify = fo:GetJustifyH()
				local r, g, b, a = fo:GetTextColor()
				fo:SetFontObject(Family(choice, kept[name]))
				fo:SetJustifyH(justify)
				fo:SetTextColor(r, g, b, a)
			else
				fo:CopyFontObject(kept[name])
			end
		end
	end
end

-- Applies the look settings to every tooltip and card. Unit colors return the next time one shows.
function ns.Looks()
	for tip in pairs(looks) do
		Unbased(tip, true)
		ResetLook(tip, not (ns.Wing and db and db.replace))
	end
	if ns.Wing then ns.Wing.Apply() end
end

function T:Apply()
	ns.Fonts()
	GameTooltip:SetScale(db.scale)
	ns.Looks()
	if ns.Strip then ns.Strip.Apply() end
end

function ns.Reset()
	T:ResetDB()
	db.stripFound = true   -- or the next login would turn pings and markers off again (OnLoad)
	T:Apply()
end

-- Tooltips showing a unit are skipped. They get the new colors the next time they show.
Shy:On("SHY_THEME", function()
	if not db then return end
	for tip, l in pairs(looks) do
		l.frosted = nil
		if not l.unit then
			l.based = nil
			ResetLook(tip)
		end
	end
end)

-- Hooks

-- Moves or hides a tooltip that follows the cursor. Runs when the mouse moves, and when your target or the unit under
-- the mouse changes.
local function Watch(tip)
	if OverTarget(tip) then
		tip:Hide()
		return
	end
	if db.enabled and db.follow then PlaceAtCursor(tip) end
	if db.instantHide then
		-- In instances and combat the unit can be secret. The tooltip fades as usual then.
		local _, unit = tip:GetUnit()
		if not issecretvalue(unit) and unit == "mouseover" then
			local exists = UnitExists("mouseover")
			if not issecretvalue(exists) and not exists then tip:Hide() end
		end
	end
end
local Watched = Shy.Clocked("tip: tooltips at the cursor", function()
	if not db then return end
	for tip in pairs(defaultAnchored) do
		if tip:IsShown() then Watch(tip) end
	end
end)
local function CursorMoved()
	if next(defaultAnchored) ~= nil then Watched() end
end
Shy.Hover.OnCursor(CursorMoved)
local told = CreateFrame("Frame")
told:RegisterEvent("PLAYER_TARGET_CHANGED")
told:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
-- A frame later, because the event fires before the tooltip has the new unit.
told:SetScript("OnEvent", function() if next(defaultAnchored) then C_Timer.After(0, Watched) end end)

local function HookTooltip(tip)
	if hooked[tip] then return end
	hooked[tip] = true
	-- A later SetOwner means the tooltip was anchored somewhere else.
	hooksecurefunc(tip, "SetOwner", function(self) defaultAnchored[self] = nil end)
	tip:HookScript("OnShow", function(self)
		if ns.Hushed(self) then self:Hide() end
	end)
	tip:HookScript("OnHide", function(self) defaultAnchored[self] = nil end)
end

-- GameTooltip_SetDefaultAnchor calls SetOwner itself, which clears defaultAnchored. This hook sets it afterwards.
hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tip)
	if not db then return end
	HookTooltip(tip)
	defaultAnchored[tip] = true
	if db.enabled then PlaceAtCursor(tip, true) end
end)

function T:OnLoad()
	db = self.db
	-- Hides the default tooltip position in Edit Mode while tooltips show at the cursor instead.
	Shy.HUD.StandIn("game.GameTooltipDefaultContainer", function() return db.enabled == true and not Shy.Asleep(T) end)
	-- Pings and markers used to be on by default. Older saved settings still have them on, so turn them off once.
	if not db.stripFound then
		db.strip = false
		db.stripFound = true
	end

	local function Adopt(tip)
		Look(tip)
		-- Blizzard may have reset the colors while it was hidden.
		tip:HookScript("OnShow", function(self)
			if not looks[self].unit and not Replaced(self) then
				Unbased(self)
				ResetLook(self)
			end
		end)
	end
	for _, name in ipairs(DRESSED) do Adopt(_G[name]) end
	-- Also picks up tooltips that aren't in DRESSED. Embedded ones are skipped because they have no border.
	hooksecurefunc("SharedTooltip_SetBackdropStyle", function(tip, _, embedded)
		local l = looks[tip]
		if not l then
			if tip:IsForbidden() or embedded or tip.IsEmbedded or not tip.NineSlice then return end
			Adopt(tip)
			l = looks[tip]
		end
		if Replaced(tip) then
			l.based = nil
			if l.unit then ResetLook(tip) end
			return
		end
		Unbased(tip)
		ResetLook(tip)
	end)

	Shy.OnTip(Enum.TooltipDataType.Unit, "a unit", OnTooltipUnit)
	GameTooltip:HookScript("OnTooltipCleared", function(tip)
		glances[tip] = nil
		underCursor[tip] = nil
		ResetLook(tip)
	end)
	-- Blizzard turns the health bar green on every update.
	GameTooltip.StatusBar:HookScript("OnValueChanged", function(bar)
		local c = looks[GameTooltip].health
		if c then bar:SetStatusBarColor(c[1], c[2], c[3]) end
	end)
	hooksecurefunc(GameTooltip, "FadeOut", function(self)
		if db.instantHide then self:Hide() end
	end)

	if ns.Wing then ns.Wing.Start() end
	if ns.Unit then ns.Unit.Start() end
	if ns.Strip then ns.Strip.Start() end
	self:Apply()
end

-- Builds the danger mark now, so the first dangerous mob you point at doesn't cause a hitch.
function T:OnLogin()
	if db.danger then pcall(Mark, GameTooltip) end
end

-- Commands: /shy tip <word>

local CORNER = {}
for _, p in ipairs(ns.POINTS) do CORNER[p] = true end

local function OnOff(v) return v and "|cff40ff40on|r" or "|cffff4040off|r" end

-- Turns a setting on or off and prints the result. Without `to`, it toggles. Settings.Change applies it too.
local function Switch(key, name, to)
	if to == nil then to = not db[key] end
	Shy.Settings.Change("Tip", key, to)
	T:Print(name .. " " .. OnOff(to))
end

local function Reach(v)
	return math.max(-ns.OFFSET, math.min(ns.OFFSET, math.floor(v + 0.5)))
end

T:Command("on", "tooltips show at your cursor", function() Switch("enabled", "cursor tooltips", true) end)
T:Command("off", "tooltips show in the screen corner", function() Switch("enabled", "cursor tooltips", false) end)
T:Command("toggle", nil, function() Switch("enabled", "cursor tooltips") end)
T:Command("follow", "the tooltip follows your cursor, or stays put", function() Switch("follow", "follow cursor") end)
T:Command("fade", "tooltips go at once, or fade out", function() Switch("instantHide", "instant hide") end)
T:Command("replace", "cards, or the default tooltips", function() Switch("replace", "cards") end)
T:Command("look", "dark default tooltips, on or off", function() Switch("shyLook", "dark tooltips") end)
T:Command("theme", "unit colors, on or off", function() Switch("theme", "unit colors") end)
T:Command("danger", "the mark on dangerous mobs, on or off", function() Switch("danger", "danger mark") end)
T:Command("anchor", "the corner that sits on your cursor, like: anchor topleft", function(rest)
	local point = rest:upper()
	if not CORNER[point] then
		T:Print("corners: " .. table.concat(ns.POINTS, ", "):lower())
		return
	end
	Shy.Settings.Change("Tip", "point", point)
	T:Print("anchor set to " .. point:lower())
end)
T:Command("offset", "how far from your cursor, across and up, like: offset 16 8", function(rest)
	local x, y = rest:match("^(%S+)%s+(%S+)$")
	x, y = tonumber(x), tonumber(y)
	if not (x and y) then
		T:Print("give two numbers, across and up: /shy tip offset 16 8")
		return
	end
	Shy.Settings.Change("Tip", "x", Reach(x))
	Shy.Settings.Change("Tip", "y", Reach(y))
	T:Print(("offset set to %d, %d"):format(db.x, db.y))
end)
T:Command("reset", "every tooltip setting back to default", function()
	ns.Reset()
	T:Print("settings reset.")
	Shy.Settings.Refresh()
end)
