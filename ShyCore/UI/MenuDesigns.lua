-- The menu design of each theme preset: the marks of picked rows, the submenu arrow, headings, dividers and the row
-- highlight. UI.Menu uses it, and so does ShySkin on Blizzard's menus.
--
--   UI.MenuStyle() -> style   how menus look in the current theme. In a look that copies Blizzard's menus it's the look's
--                             `menu` table (UI.LookKind). In the others it's a design, and style.design is true.
--
-- A design has:
--   file, period, own         its texture (Media/Menu<Preset>), how often the highlight's pattern repeats in units (nil: it
--                             stretches), and whether the texture has parts with fixed colors
--   SIDE, MARK, WORDS         from a row's end to its content (a heading's text too), to the middle of its mark, and to its
--                             text beside a mark
--   HEAD, divider.tall        height of a heading and of a divider
--   gap                       space between the header and the first row
--   mark, more.size           size of a mark, and of the submenu arrow
--   inks                      text colors: text, title
--
-- The texture, 512 x 128 texels:
--   y 0-40     the highlight: 256 units long. Its ends are 32 units each
--   y 40-60    a rule, 256 units long. It's cropped, not stretched
--   y 60-80    the rule's fixed-color part
--   y 80-128   cells of 48 texels (CELLS)

local UI, Theme, C = Shy.UI, Shy.Theme, Shy.UI.colors
local floor, min, max = math.floor, math.min, math.max

local FILE = { wide = 512, tall = 128, cell = 48, cells = 80, band = 40, rule = 40, own = 60, ruleTall = 20 }
local BAND = { long = 256, tall = 20, cap = 32 }   -- in units
BAND.middle = BAND.long - 2 * BAND.cap
local RULE = { long = 256, tall = 10, alpha = 0.85, gap = 6, trim = 32 }   -- in units. gap: from a divider's middle to its lines
local CELLS = { off = { 0, 1 }, on = { 1, 1 }, onOwn = { 2, 1 }, arrow = { 3, 1 },
	trim = { 6, 2 }, trimOwn = { 8, 2 } }   -- name -> first cell, number of cells

-- Preset -> true, or the period of its highlight's pattern in units.
local DESIGNS = { shy = true, gilded = true, dusk = true, ironclad = true, gunmetal = true, dwarven = true, forgefire = true,
	midnight = true, molten = true, arctic = true, aurora = true, emerald = true, spellglass = true, monster = 6.4,
	saddle = 4.8, oxblood = true, felfire = true, grunge = true, junkyard = true, toxic = true, hellfire = true,
	felwood = true, cinder = true, comic = true, noir = true, hero = true, terminal = true, grove = true, deepwood = true,
	bloom = true, geode = true, moonwell = true, arcanegarden = true, twilight = true, felbloom = true, galaxy = true,
	supernova = true, cosmos = true, winterveil = true, fairylights = true, glassbaubles = true, candycane = 16,
	deckthehalls = true, sweetheart = true, heartstrings = true, fireworks = true, bubbly = true, countdown = 24,
	heritage = true, royal = true, rainbowroad = 19.2, bronze = true, silver = true }
local OWN = { candycane = true }   -- designs with fixed-color parts
local GAP = 3   -- space between a header's line and the first row, before the look's `lineUnder`

local styles = {}   -- preset -> design
local function Design(key)
	local style = styles[key]
	if not style then
		style = { design = true, key = key, file = Shy.MEDIA .. "Menu" .. key:sub(1, 1):upper() .. key:sub(2),
			period = type(DESIGNS[key]) == "number" and DESIGNS[key] or nil, own = OWN[key],
			SIDE = 9, MARK = 12, WORDS = 24, HEAD = 22,
			divider = { tall = 15 }, more = { size = 18 }, mark = 16, inks = { text = C.text, title = C.text } }
		styles[key] = style
	end
	return style
end

-- The preset closest to the current theme. A player can change a preset's options and colors, so it goes by how many match.
-- The look has to be the same.
local function Closest(look, pick, ramp)
	local best, most = "shy", -1
	for _, preset in ipairs(Theme.PRESETS) do
		if preset.look == look and DESIGNS[preset.key] then
			local score = (preset.accent == pick and 2 or 0) + (preset.gradient == ramp and 1 or 0)
			for key, value in pairs(Theme.PresetParts(preset.key).options) do
				if Theme.LookOption(look, key) == value then score = score + 3 end
			end
			if score > most then best, most = preset.key, score end
		end
	end
	return best
end

local now = {}   -- the theme `now.style` was chosen for
function UI.MenuStyle()
	local look = Theme.Look()
	local game = UI.LookSays("menu", look)
	if game then return game end
	local stamp, pick, ramp = Theme.LookStamp(), Theme.Pick(), Theme.GradientPick()
	if not now.style or now.look ~= look or now.stamp ~= stamp or now.pick ~= pick or now.ramp ~= ramp then
		now.look, now.stamp, now.pick, now.ramp = look, stamp, pick, ramp
		now.style = Design(Closest(look, pick, ramp))
		now.style.gap = GAP + (UI.LookSays("lineUnder", look) or 0)
	end
	return now.style
end

-- UI.MenuCell(t, style, name, size): puts a cell on a texture, `size` units high. The caller tints it. name: see CELLS.
function UI.MenuCell(t, style, name, size)
	local cell = CELLS[name]
	local x = cell[1] * FILE.cell
	UI.Mipped(t, style.file)
	t:SetTexCoord(x / FILE.wide, (x + cell[2] * FILE.cell) / FILE.wide, FILE.cells / FILE.tall, 1)
	t:SetSize(size * cell[2], size)
end

-- UI.MenuBand(parent, layer, sublevel) -> a row highlight.
--   band:On(region)                  covers the region
--   band:Fit(style, wide, tall)      wide, tall: the region's size in units, or nil if it's secret
--   band:Light(alpha, color)         alpha 0 hides it. color: Theme.Accent if nil
do
	local Band = {}
	Band.__index = Band

	function Band:On(region)
		if self.region == region then return end
		self.region = region
		local left, middle, right = self[1], self[2], self[3]
		for i = 1, 3 do self[i]:ClearAllPoints() end
		left:SetPoint("TOPLEFT", region)
		left:SetPoint("BOTTOMLEFT", region)
		right:SetPoint("TOPRIGHT", region)
		right:SetPoint("BOTTOMRIGHT", region)
		middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
		middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	end

	function Band:Fit(style, wide, tall)
		if self.style == style and self.wide == wide and self.tall == tall then return end
		if self.style ~= style then
			for i = 1, 3 do UI.Mipped(self[i], style.file) end
		end
		self.style, self.wide, self.tall = style, wide, tall
		-- The ends keep their proportions in a taller row.
		local k = (tall or BAND.tall) / BAND.tall
		local cap = BAND.cap * k
		local shown = BAND.middle
		if wide then
			cap = min(cap, wide / 2)
			if style.period then
				local periods = floor((wide - 2 * cap) / k / style.period + 0.5)
				shown = min(BAND.middle, max(1, periods) * style.period)
			end
		end
		local foot = FILE.band / FILE.tall
		self[1]:SetWidth(cap)
		self[3]:SetWidth(cap)
		self[1]:SetTexCoord(0, BAND.cap / BAND.long, 0, foot)
		self[2]:SetTexCoord(BAND.cap / BAND.long, (BAND.cap + shown) / BAND.long, 0, foot)
		self[3]:SetTexCoord(1 - BAND.cap / BAND.long, 1, 0, foot)
	end

	function Band:Light(alpha, color)
		color = color or Theme.Accent
		if self.alpha == alpha and self.color == color then return end
		self.alpha, self.color = alpha, color
		for i = 1, 3 do
			if alpha > 0 then Theme.Tint(self[i], color, alpha) end
			self[i]:SetShown(alpha > 0)
		end
	end

	function UI.MenuBand(parent, layer, sublevel)
		local band = setmetatable({}, Band)
		for i = 1, 3 do band[i] = parent:CreateTexture(nil, layer, nil, sublevel) end
		band:Light(0)
		return band
	end
end

-- UI.MenuRule(parent) -> the line of a divider or a heading.
--   rule:Art(row, art)                          the divider of a look that copies Blizzard's menus. art: { file, tall }
--   rule:Divide(row, style, wide, side, plain, at)   a divider. wide: the row's width in units, or nil if it's secret.
--                                               side: space at both ends. plain: no ornament. at: "TOP" for the row's top
--                                               edge instead of its middle
--   rule:After(row, style, wide, left, right)   a heading's line, from `left` to `right` units from the row's ends
--   rule:SetShown(on)   rule:Hide()
do
	local Rule = {}
	Rule.__index = Rule

	local function Texture(self, name, sublevel)
		local t = self[name]
		if not t then
			t = self.parent:CreateTexture(nil, "ARTWORK", nil, sublevel)
			self[name] = t
		end
		self.used[name] = true
		t:Show()
		return t
	end

	local function Reset(self, art)
		for name in pairs(self.used) do self[name]:Hide() end
		wipe(self.used)
		if self.art and self.art ~= art then UI.GameTint(self.line, false) end
		self.art = art
	end

	-- A line `long` units long that fades out away from its start. from: its start, { point, region, relative point, x }.
	-- back: it runs to the left.
	local function Line(self, name, style, from, long, back)
		local r, g, b = Theme.Accent()
		for i = 1, style.own and 2 or 1 do
			local own = i == 2
			local t = Texture(self, own and name .. "Own" or name, own and 1 or 0)
			local top = (own and FILE.own or FILE.rule) / FILE.tall
			local far = min(1, long / RULE.long)
			UI.Mipped(t, style.file)
			t:SetTexCoord(back and far or 0, back and 0 or far, top, top + FILE.ruleTall / FILE.tall)
			t:ClearAllPoints()
			t:SetPoint(from[1], from[2], from[3], from[4], 0)
			t:SetSize(max(1, long), RULE.tall)
			if own then r, g, b = 1, 1, 1 end
			Shy.Gradient(t, "HORIZONTAL", r, g, b, back and 0 or RULE.alpha, r, g, b, back and RULE.alpha or 0)
		end
	end

	function Rule:Art(row, art)
		Reset(self, art)
		local t = Texture(self, "line", 0)
		t:SetTexture(art.file)
		t:SetTexCoord(0, 1, 0, 1)
		UI.GameTint(t)
		t:ClearAllPoints()
		t:SetPoint("LEFT", row, "LEFT")
		t:SetPoint("RIGHT", row, "RIGHT")
		t:SetHeight(art.tall)
	end

	function Rule:Divide(row, style, wide, side, plain, at)
		Reset(self)
		at = at or "CENTER"
		local gap = plain and 0 or RULE.gap
		local long = (wide or RULE.long) / 2 - side - gap
		Line(self, "line", style, { "LEFT", row, at, gap }, long)
		Line(self, "back", style, { "RIGHT", row, at, -gap }, long, true)
		if plain then return end
		for i = 1, style.own and 2 or 1 do
			local t = Texture(self, i == 2 and "trimOwn" or "trim", 1 + i)
			UI.MenuCell(t, style, i == 2 and "trimOwn" or "trim", RULE.trim / 2)
			t:ClearAllPoints()
			t:SetPoint("CENTER", row, at)
			if i == 1 then Theme.Tint(t, Theme.Accent) end
		end
	end

	function Rule:After(row, style, wide, left, right)
		Reset(self)
		Line(self, "line", style, { "LEFT", row, "LEFT", left }, wide - left - right)
	end

	function Rule:SetShown(on)
		for name in pairs(self.used) do self[name]:SetShown(on) end
	end
	function Rule:Hide() self:SetShown(false) end

	function UI.MenuRule(parent)
		return setmetatable({ parent = parent, used = {} }, Rule)
	end
end
