-- Shy.Instances: the dungeons and raids in the Group Finder. `one` below is a record from List.
--   Shy.Instances.List()            dungeons by level, then raids. Each is { map, name, kind ("dungeon" | "raid"), low,
--                                   high, players, file (its loading screen, 0 if none), cut = { left, top, right,
--                                   bottom } (the 2:1 part of the picture to show, nil if none) }. low, high and
--                                   players are 0 if unknown.
--   Shy.Instances.ByMap(map)        the record for an instance map, or nil
--   Shy.Instances.Theme(map)        its color and look from Theme.PLACES: { color = { r, g, b }, look }, or nil
--   Shy.Instances.Levels(one)       "17-26", and its lowest level
--   Shy.Instances.Picture(texture, one)   puts its loading screen on a texture. Without one the texture is a plain
--                                   color, and this returns false.
--   Shy.Instances.Card(parent, width, one)   a Button half as tall as it's wide: the picture with the name, a line of
--                                   text and a checkmark on a dark band. Set OnClick, OnEnter and OnLeave yourself,
--                                   and card.hover while the mouse is over it (Lit reads it).
--     card:Say(words)               the line of text (card.levels)
--     card:Lit(on, dimmed [, ticked])   on: in color. dimmed: faded, for one you can't pick. ticked: shows the
--                                   checkmark (same as `on` if nil).

local Shy = Shy
local UI = Shy.UI
local C = UI.colors

local Instances = {}
Shy.Instances = Instances

local BAND = 44          -- the dark band behind the text
local CHECK = 14         -- the checkmark
local SIGN = 0.26        -- the sword on a card without a picture, as a share of the card's width

local list, byMap
-- Patterns for one line of Data/Instances.lua, without and with the four numbers of `cut`.
local FIELDS = { plain = "^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)$" }
FIELDS.cut = FIELDS.plain:sub(1, -2) .. "%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)$"

local function Read()
	list, byMap = {}, {}
	for _, record in ipairs(Shy.InstanceData or {}) do
		local map, name, kind, low, high, players, file, left, top, right, bottom = record:match(FIELDS.cut)
		if not map then map, name, kind, low, high, players, file = record:match(FIELDS.plain) end
		local one = { map = tonumber(map), name = name, kind = kind, low = tonumber(low) or 0, high = tonumber(high) or 0,
			players = tonumber(players) or 0, file = tonumber(file) or 0 }
		if left then one.cut = { tonumber(left), tonumber(top), tonumber(right), tonumber(bottom) } end
		list[#list + 1] = one
		byMap[one.map] = one
	end
end

function Instances.List()
	if not list then Read() end
	return list
end

function Instances.ByMap(map)
	if not list then Read() end
	return map and byMap[map] or nil
end

function Instances.Theme(map)
	return map and Shy.Theme.PLACES[map] or nil
end

function Instances.Levels(one)
	local low, high = one.low, one.high
	return high > 0 and high ~= low and (low .. "-" .. high) or tostring(low), low
end

function Instances.Picture(texture, one)
	if one.file > 0 and one.cut then
		texture:SetTexture(one.file)
		texture:SetTexCoord(one.cut[1], one.cut[3], one.cut[2], one.cut[4])
		return true
	end
	UI.Paint(texture, C.fill, 0.5)
	return false
end

function Instances.Card(parent, width, one)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, math.floor(width / 2 + 0.5))
	UI.Skin(b)
	b.picture = b:CreateTexture(nil, "ARTWORK")
	b.picture:SetPoint("TOPLEFT", 1, -1)
	b.picture:SetPoint("BOTTOMRIGHT", -1, 1)
	if not Instances.Picture(b.picture, one) then
		-- No loading screen: a large, faint sword on a dark surface that's lit from above.
		UI.Paint(b.picture, C.panel, 1)
		b.light = b:CreateTexture(nil, "ARTWORK", nil, 1)
		b.light:SetAllPoints(b.picture)
		b.light:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(b.light, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, 0.06)
		b.sign = b:CreateTexture(nil, "ARTWORK", nil, 2)
		b.sign:SetSize(width * SIGN, width * SIGN)
		b.sign:SetPoint("CENTER", 0, width * 0.06)
		Shy.Hover.Glyph(b.sign, "kill")
		UI.Tint(b.sign, Shy.Theme.Accent, 0.3)
	end
	b.band = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.band:SetPoint("BOTTOMLEFT", 1, 1)
	b.band:SetPoint("BOTTOMRIGHT", -1, 1)
	b.band:SetHeight(BAND + 16)
	b.band:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(b.band, "VERTICAL", 0, 0, 0, UI.UNDER_WORDS, 0, 0, 0, 0)
	b.name = UI.Text(b, one.name, UI.TYPE.label, true, C.head)
	b.name:SetPoint("BOTTOMLEFT", 10, 21)
	b.name:SetPoint("RIGHT", -(CHECK + 16), 0)
	b.name:SetWordWrap(false)
	b.levels = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.levels:SetPoint("BOTTOMLEFT", 10, 7)
	b.levels:SetPoint("RIGHT", -(CHECK + 16), 0)
	b.levels:SetWordWrap(false)
	b.check = b:CreateTexture(nil, "OVERLAY")
	b.check:SetSize(CHECK, CHECK)
	b.check:SetPoint("BOTTOMRIGHT", -10, 14)
	Shy.Hover.Glyph(b.check, "check")
	UI.Tint(b.check, C.good)
	b.check:Hide()
	b.instance = one

	function b:Say(words)
		self.levels:SetText(words or "")
	end
	function b:Lit(on, dimmed, ticked)
		self.on, self.dimmed = on, dimmed
		self:SetAlpha(dimmed and 0.45 or 1)
		self.check:SetShown(ticked == nil and on or ticked == true)
		self.picture:SetDesaturated(not on)
		UI.SetBorder(self, (on or self.hover) and C.hot or C.border)
		UI.Ink(self.name, on and C.head or C.text)
		UI.Ink(self.levels, on and C.text or C.dim)
	end
	return b
end
