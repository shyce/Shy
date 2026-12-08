-- Shy.Instances: the dungeons and raids the Group Finder lists, for every addon that shows one.
--   Shy.Instances.List()            each as { map, name, kind ("dungeon" | "raid"), low, high, players,
--                                   file (its loading screen's, 0 for none), cut = { left, top, right, bottom } },
--                                   dungeons by level, then raids
--   Shy.Instances.ByMap(map)        one of them, by its instance map
--   Shy.Instances.Theme(map)        its own color and look (Theme.PLACES): { color = { r, g, b }, look }, or nil
--   Shy.Instances.Levels(one)       "17-26", and its lowest level
--   Shy.Instances.Card(parent, width, one)
--                                   its picture card, 2:1: the game's loading screen cut to the card, the name
--                                   over a line of words on a dark band at its foot, a tick at the band's right.
--                                   A Button with .picture, .band, .name, .levels, .check and .instance; the
--                                   owner says what it shows (card:Say(words), card:Lit(on, dimmed)).

local Shy = Shy
local UI = Shy.UI
local C = UI.colors

local Instances = {}
Shy.Instances = Instances

local BAND = 44          -- the glass at a picture's foot: the name over the levels
local CHECK = 14         -- the tick at the band's right

local list, byMap
-- A record's fields: seven, and the four of its picture's cut where it has one.
local FIELDS = { plain = "^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)$" }
FIELDS.cut = FIELDS.plain:sub(1, -2) .. "%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)$"

local function Read()
	list, byMap = {}, {}
	-- (Each record's fields straight from the string: nothing made but what is kept.)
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

-- The picture of one on a texture: its loading screen cut 2:1, or a plain plate where this build has none.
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
	Instances.Picture(b.picture, one)
	b.band = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.band:SetPoint("BOTTOMLEFT", 1, 1)
	b.band:SetPoint("BOTTOMRIGHT", -1, 1)
	b.band:SetHeight(BAND + 16)
	b.band:SetColorTexture(1, 1, 1, 1)
	b.band:SetGradient("VERTICAL", CreateColor(0, 0, 0, UI.UNDER_WORDS), CreateColor(0, 0, 0, 0))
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
	Shy.Hover.Glyph(b.check, "check", CHECK)
	UI.Tint(b.check, C.good)
	b.check:Hide()
	b.instance = one

	function b:Say(words)
		self.levels:SetText(words or "")
	end
	-- on: in color with its tick; dimmed: nothing to choose here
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
