-- The Thanks room of the /shy window: a thank-you at the top, then the patrons, then the people from Discord. Credits.lua
-- adds the third-party sources below them.
--
-- The people are in Data\Thanks.lua (its fields are described there). A listed player is recognized by character, or by
-- having logged in on a listed character of the same account before. That player gets the thank-you in person. Everyone else
-- sees a different patron thanked each day.

local Shy = Shy
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme
local C = UI.colors
local max, min, ceil, floor = math.max, math.min, math.ceil, math.floor

local Thanks = {}
Shy.Thanks = Thanks

Thanks.PATRONS_HEAD, Thanks.HELPERS_HEAD = "Patrons", "From the Discord"
Thanks.DISCORD = "https://discord.gg/tuJ8EbDdSU"   -- the server's invite link. nil: no box for it on the page

local TIERS = { "Artifact", "Legendary", "Epic", "Rare", "Uncommon" }   -- highest first
local TIER_COLOR = { Artifact = "E6CC80", Legendary = "FF8000", Epic = "A335EE", Rare = "0070DD", Uncommon = "1EFF00" }

-- Sizes in units.
--   HERO      the least height of the box at the top. HERO_OVER: the gap above it. PAD: from its edges to what's inside
--   FOX       the fox's side. FOX_X: its left edge. GLOW: the light behind it. TEXT: where the words start
--   NARROW    a page narrower than this has no fox
--   LEAST     the smallest size of the thank-you, for long names. READ: the greatest width of the words
--   RULE      the height of the line under it. Then the gaps above the line, the words and the tag
--   HEAD      a heading's height. HEAD_OVER: the gap above it, HEAD_UNDER below it
--   GAP       between boxes. IN: from a box's left edge to its text, or END from its right edge
--   PATRON, HELPER, LINK   the boxes' heights, and WIDE_ the least width for one before there are fewer columns
--   CROWD     with more patrons than this, their names are lines without boxes: SLIM high, at least WIDE_SLIM wide
local L = {
	HERO = 160, HERO_OVER = 14, PAD = 20, FOX = 104, FOX_X = 26, GLOW = 190, TEXT = 154, NARROW = 460, LEAST = 20, READ = 440,
	RULE = 2, RULE_OVER = 5, WORDS_OVER = 11, TAG_OVER = 12, TAG = 21,
	HEAD = 18, HEAD_OVER = 17, HEAD_UNDER = 9, GAP = 4, IN = 11, END = 10,
	PATRON = 36, WIDE_PATRON = 215, STAR = 11, STAR_X = 16, NAME_X = 28,
	HELPER = 44, WIDE_HELPER = 300, LINE_OVER = 4, LINK = 42,
	CLASS = Shy.Slot.SIZES.compact, CLASS_GAP = 9, CROP = 0.018,   -- a helper's class icon, and what is cut off its edges
	CROWD = 36, SLIM = 22, WIDE_SLIM = 150,
}

-- Recognizing the player

-- The number that stands for a character in Data\Thanks.lua: 32-bit FNV-1a.
local function Number(text)
	local h = 2166136261
	for i = 1, #text do
		h = bit.bxor(h, text:byte(i)) % 4294967296
		-- Times 16777619, which is 2^24 + 403, in two parts: the whole product doesn't fit a double exactly.
		h = (h * 403 + (h % 256) * 16777216) % 4294967296
	end
	return h
end

local function Lower(text) return (text:gsub("[A-Z]", string.lower)) end

-- The numbers of a character: by name alone, and by name and realm (nil if the realm isn't known yet). name: "First
-- Surname", or the first name alone.
function Thanks.Numbers(name, realm)
	name = Lower(name)
	realm = realm and Lower(realm:gsub("\226\128\153", ""):gsub("[ '%-]", "")) or ""
	return Number(name), realm ~= "" and Number(name .. "-" .. realm) or nil
end

-- Everyone in the data by character number: { person, tier }. tier: nil for someone who isn't a patron.
local function Listed()
	local by = {}
	local function Add(person, tier)
		for _, n in ipairs(person.me or {}) do
			if not by[n] then by[n] = { person = person, tier = tier } end
		end
	end
	for _, tier in ipairs(TIERS) do
		for _, person in ipairs(Shy.ThanksData.patrons[tier] or {}) do Add(person, tier) end
	end
	for _, person in ipairs(Shy.ThanksData.helpers) do Add(person) end
	return by
end

-- Returns the player's entry { person, tier }, or nil if the player isn't thanked on this page. The number that matched is
-- saved in ShyCoreDB.thanked, so the account's other characters are recognized too.
local mine   -- the entry, or false once it's known that there is none
function Thanks.Mine()
	if mine ~= nil then return mine or nil end
	local name, db = Shy.Name.Unit("player"), ShyCoreDB
	if not name then return nil end
	local by, realm = Listed(), Shy.Realm(true)
	local found
	-- First with the surname, because many characters can have the same first name.
	for _, known in ipairs({ name, (Shy.Name.Split(name)) }) do
		local short, full = Thanks.Numbers(known, realm)
		found = found or full and by[full] and full or by[short] and short or nil
	end
	if found and db then db.thanked = found end
	found = found or db and db.thanked
	local entry = found and by[found] or nil
	if realm or entry then mine = entry or false end   -- without the realm, it's looked up again next time
	return entry
end

-- Pieces

-- A name's color on Discord. A patron who isn't on Discord gets the color of the tier's role there. nil: neither.
local function DiscordColor(person, tier)
	return person.color or TIER_COLOR[tier]
end

-- A name's color on the page: the class color or the one from Discord, adjusted so it reads on a box, or the normal text
-- color.
local function NameColor(person, tier)
	if person.anonymous then return C.dim end
	local class, hex = person.class and Shy.ClassColor(person.class), DiscordColor(person, tier)
	if not (class or hex) then return C.text end
	local r, g, b
	if class then
		r, g, b = class.r, class.g, class.b
	else
		r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
	end
	return function() return Theme.Vivid(r, g, b, C.row[1], C.row[2], C.row[3], Theme.LC_LARGE) end
end

-- The font for a person's name, which looks like the name on Discord. The files have every character of the names in
-- Data\Thanks.lua, so they are set for every alphabet.
local function NameFont(person, size)
	local name = "ThanksNames" .. (person.font or "")
	local file = Shy.MEDIA .. name .. ".ttf"
	return UI.NameFont(size, nil, { roman = file, russian = file, korean = file, simplifiedchinese = file,
		traditionalchinese = file }, name)
end

-- tier: the person's. nil for someone who isn't a patron.
local function Name(parent, person, tier)
	local fs = UI.Words(parent, NameFont(person, UI.TYPE.label), NameColor(person, tier), { wrap = false })
	fs:SetText(person.name or "Anonymous")
	return fs
end

local function Star(parent, color)
	local t = parent:CreateTexture(nil, "OVERLAY")
	UI.Mipped(t, Shy.MEDIA .. "GlyphStar")
	t:SetSize(L.STAR, L.STAR)
	Theme.Tint(t, color)
	return t
end

-- class: as in Data\Thanks.lua.
local function ClassIcon(parent, class)
	local f, at = CreateFrame("Frame", nil, parent), CLASS_ICON_TCOORDS[class]
	f:SetSize(L.CLASS, L.CLASS)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()
	f.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
	f.icon:SetTexCoord(at[1] + L.CROP, at[2] - L.CROP, at[3] + L.CROP, at[4] - L.CROP)
	f.slot = Shy.Slot.New(f, { to = f.icon, size = L.CLASS, slim = true, hover = false })
	return f
end

-- you: the box of the player, with a gold edge and "You" at the right.
local function Box(parent, width, height, you)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	UI.Skin(f, C.row, C.border)
	if you then
		for _, edge in ipairs(f.shyEdges) do Theme.Paint(edge, C.alert, 0.8) end
		local wash = f:CreateTexture(nil, "BACKGROUND", nil, 1)
		wash:SetPoint("TOPLEFT", 1, -1)
		wash:SetPoint("BOTTOMRIGHT", -1, 1)
		Theme.Paint(wash, Theme.AccentSolid, 0.12)
		f.you = UI.Words(f, UI.NameFont(UI.TYPE.note), C.alert, { wrap = false })
		f.you:SetText("You")
	end
	return f
end

-- A section's heading with a rule. It's listed under the room on the rail too.
function Thanks.Head(page, top, text)
	local f = CreateFrame("Frame", nil, page)
	f:SetSize(page.width, L.HEAD)
	f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -L.HEAD_OVER)
	f.words = UI.Text(f, text, UI.TYPE.lead, true, C.head)
	UI.HeadInk(f.words, "header")
	f.words:SetPoint("LEFT")
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.line)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", f.words, "RIGHT", 10, 0)
	rule:SetPoint("RIGHT")
	page.heads = page.heads or {}
	page.heads[#page.heads + 1] = { key = "head" .. (#page.heads + 1), label = text, frame = f }
	return f
end

-- How many boxes at least `least` wide fit side by side, and the width of each.
local function Columns(width, least)
	local count = max(1, floor((width + L.GAP) / (least + L.GAP)))
	return count, (width - (count - 1) * L.GAP) / count
end

-- Every patron with a name, the highest tier first, by name within a tier. The player comes before everyone. Returns the
-- list, whether the player is in it, and each person's tier.
local function Sorted()
	local entry = Thanks.Mine()
	local list, rank, tiers = {}, {}, {}
	for at, tier in ipairs(TIERS) do
		for _, person in ipairs(Shy.ThanksData.patrons[tier] or {}) do
			list[#list + 1] = person
			rank[person], tiers[person] = entry and entry.person == person and 0 or at, tier
		end
	end
	-- Names often begin with symbols on Discord. The first letter counts, except in a name without any (A to Z).
	local function Key(name) return Lower(name:match("[A-Za-z].*") or name) end
	table.sort(list, function(a, b)
		if rank[a] ~= rank[b] then return rank[a] < rank[b] end
		local x, y = Key(a.name), Key(b.name)
		if x ~= y then return x < y end
		return a.name < b.name
	end)
	return list, entry ~= nil and entry.tier ~= nil, tiers
end

-- The thank-you

-- Returns who is thanked (nil for nobody by name), the words, and the tag's text and glyph (nil for no tag).
local function Spoken()
	local entry = Thanks.Mine()
	if entry and entry.tier then
		return entry.person, Shy.ThanksData.note, "Patron", "GlyphStar"
	elseif entry then
		return entry.person, "You helped me make " .. B.FAMILY .. " better.", "Helper", "GlyphBug"
	end
	local patrons = Sorted()
	if not patrons[1] then return nil, "To everyone who's helped me with " .. B.FAMILY .. "." end
	local person = patrons[floor(GetServerTime() / 86400) % #patrons + 1]
	return person, "Their support helps me keep working on " .. B.FAMILY .. ".", "Patron", "GlyphStar"
end

-- Writes the words and places everything. Runs again when the theme changes, because fonts have different widths, and the
-- colors in the text and on the line are fixed once set.
local function LayHero(f)
	local person, words, tag, glyph = Spoken()
	local narrow = f.width < L.NARROW
	local x = narrow and L.PAD or L.TEXT
	local room = f.width - x - L.PAD
	for _, t in ipairs(f.fox) do t:SetShown(not narrow) end
	f.glow:SetShown(not narrow)
	-- A name with characters that the theme's lettering can't show, or with a Discord name style, is a second font string.
	local apart = person ~= nil and (person.font ~= nil or person.name:find("[\128-\255]") ~= nil)
	if apart and not f.name then
		f.name = UI.Words(f, NameFont(person, UI.TYPE.hero), C.text, { wrap = false })
	end
	if f.name then
		f.name:SetShown(apart)
		f.name:SetText(apart and person.name .. "." or "")
	end
	f.thanks:SetText(not person and B.Gradient("Thank you.")
		or apart and B.Gradient("Thank you,")
		or B.Gradient("Thank you, ") .. UI.Wrap(C.text, person.name .. "."))
	local size = UI.TYPE.hero
	while true do
		Theme.Face(f.thanks, size)
		local wide = f.thanks:GetUnboundedStringWidth() or 0
		if apart then
			f.name:SetFontObject(NameFont(person, size))
			UI.Ink(f.name, C.text)   -- a font object also sets the color
			local space = floor(size * 0.25)
			f.name:SetPoint("LEFT", f.thanks, "RIGHT", space, 0)
			wide = wide + space + (f.name:GetUnboundedStringWidth() or 0)
		end
		if wide <= room or size <= L.LEAST then break end
		size = max(L.LEAST, size - 2)
	end
	f.words:SetText(words)
	f.words:SetWidth(min(room, L.READ))
	local high = ceil(f.thanks:GetStringHeight() or 0)
	local tall = high + L.RULE_OVER + L.RULE + L.WORDS_OVER + ceil(f.words:GetStringHeight() or 0)
		+ (tag and L.TAG_OVER + L.TAG or 0)
	f:SetHeight(max(L.HERO, tall + 2 * L.PAD))
	local y = floor((f:GetHeight() - tall) / 2)
	f.thanks:SetPoint("TOPLEFT", x, -y)
	f.rule:SetPoint("TOPLEFT", x, -(y + high + L.RULE_OVER))
	f.rule:SetWidth(room)
	local r, g, b = Theme.Accent()
	Shy.Gradient(f.rule, "HORIZONTAL", r, g, b, 1, r, g, b, 0)
	f.tag:SetShown(tag ~= nil)
	if tag then
		UI.Mipped(f.tag.glyph, Shy.MEDIA .. glyph)
		f.tag.words:SetText(tag)
		f.tag:SetWidth(7 + L.STAR + 6 + ceil(f.tag.words:GetUnboundedStringWidth() or 0) + 9)
	end
end

local heroes = setmetatable({}, { __mode = "k" })   -- one for each width the window's pages were built for
local function Hero(page)
	local f = Box(page, page.width, L.HERO)
	f.width = page.width
	-- The glow reaches past the box, so it's clipped.
	local clip = CreateFrame("Frame", nil, f)
	clip:SetPoint("TOPLEFT", 1, -1)
	clip:SetPoint("BOTTOMRIGHT", -1, 1)
	clip:SetClipsChildren(true)
	clip:SetFrameLevel(f:GetFrameLevel())
	f.glow = clip:CreateTexture(nil, "BACKGROUND", nil, 2)
	f.glow:SetTexture(B.GLOW)
	f.glow:SetBlendMode("ADD")
	f.glow:SetSize(L.GLOW, L.GLOW)
	Theme.Tint(f.glow, Theme.AccentSolid, 0.34)
	-- The fox: its fur in the accent's dark and light tones, and the rest in its real colors.
	f.fox = {}
	for i, layer in ipairs({ { "Deep", Theme.ramp[1] }, { "Lit", Theme.ramp[3] }, { "Top" } }) do
		local t = f:CreateTexture(nil, "ARTWORK", nil, i)
		UI.Mipped(t, Shy.MEDIA .. "ThanksFox" .. layer[1])
		t:SetSize(L.FOX, L.FOX)
		t:SetPoint("LEFT", L.FOX_X, 0)
		if layer[2] then Theme.Tint(t, layer[2]) end
		f.fox[i] = t
	end
	f.glow:SetPoint("CENTER", f.fox[1])

	f.thanks = UI.Text(f, "", UI.TYPE.hero, true)
	f.thanks:SetWordWrap(false)
	f.rule = f:CreateTexture(nil, "ARTWORK")
	f.rule:SetColorTexture(1, 1, 1, 1)
	f.rule:SetHeight(L.RULE)
	f.words = UI.Text(f, "", UI.TYPE.label, false, C.text)
	f.words:SetWordWrap(true)
	f.words:SetSpacing(4)
	f.words:SetPoint("TOPLEFT", f.rule, "BOTTOMLEFT", 0, -L.WORDS_OVER)
	f.tag = CreateFrame("Frame", nil, f)
	f.tag:SetHeight(L.TAG)
	f.tag:SetPoint("TOPLEFT", f.words, "BOTTOMLEFT", 0, -L.TAG_OVER)
	local fill = f.tag:CreateTexture(nil, "BACKGROUND")
	fill:SetAllPoints()
	Theme.Paint(fill, C.alert)
	f.tag.glyph = Star(f.tag, C.onAlert)
	f.tag.glyph:SetPoint("LEFT", 7, 0)
	f.tag.words = UI.Words(f.tag, UI.NameFont(UI.TYPE.note), C.onAlert, { wrap = false })
	f.tag.words:SetPoint("LEFT", f.tag.glyph, "RIGHT", 6, 0)
	LayHero(f)
	heroes[f] = true
	return f
end

-- The lists

local function PatronBox(parent, person, tier, width, you)
	local box = Box(parent, width, L.PATRON, you)
	box.star = Star(box, C.alert)
	box.star:SetPoint("CENTER", box, "LEFT", L.STAR_X, 0)
	box.name = Name(box, person, tier)
	box.name:SetPoint("LEFT", L.NAME_X, 0)
	if you then
		box.you:SetPoint("RIGHT", -L.END, 0)
		box.name:SetPoint("RIGHT", box.you, "LEFT", -8, 0)
	else
		box.name:SetPoint("RIGHT", -L.END, 0)
	end
	return box
end

-- known: the first in the list is the player. tiers: each person's tier.
local function Patrons(page, list, known, tiers)
	local f = CreateFrame("Frame", nil, page)
	f.names = {}
	local crowd = #list > L.CROWD
	local count, wide = Columns(page.width, crowd and L.WIDE_SLIM or L.WIDE_PATRON)
	local step = crowd and L.SLIM or L.PATRON + L.GAP
	-- In a crowd the player has the only box, on a row above the names.
	local first, top = 1, 0
	if crowd and known then
		local box = PatronBox(f, list[1], tiers[list[1]], select(2, Columns(page.width, L.WIDE_PATRON)), true)
		box:SetPoint("TOPLEFT")
		f.names[1] = box.name
		first, top = 2, L.PATRON + L.GAP
	end
	for i = first, #list do
		if Shy.HubTurn then Shy.HubTurn() end
		local at = i - first
		local x, y = at % count * (wide + L.GAP), top + floor(at / count) * step
		if crowd then
			local star = Star(f, C.alert)
			star:SetPoint("CENTER", f, "TOPLEFT", x + L.STAR_X, -(y + L.SLIM / 2))
			f.names[i] = Name(f, list[i], tiers[list[i]])
			f.names[i]:SetPoint("LEFT", star, "CENTER", L.NAME_X - L.STAR_X, 0)
			f.names[i]:SetWidth(wide - L.NAME_X)
		else
			local box = PatronBox(f, list[i], tiers[list[i]], wide, known and i == 1)
			box:SetPoint("TOPLEFT", x, -y)
			f.names[i] = box.name
		end
	end
	local rows = ceil((#list - first + 1) / count)
	f:SetSize(page.width, max(1, top + rows * step - (crowd and 0 or L.GAP)))
	return f
end

-- What a helper is thanked for: the line about them, or how much they sent.
local function For(helper)
	if helper.line then return helper.line end
	local parts = {}
	if helper.bugs then parts[#parts + 1] = Shy.Count(helper.bugs, "bug report") end
	if helper.ideas then parts[#parts + 1] = Shy.Count(helper.ideas, "idea") end
	return table.concat(parts, ", ")
end

local function Helpers(page)
	local f = CreateFrame("Frame", nil, page)
	f.boxes = {}
	local entry = Thanks.Mine()
	local patrons, _, tiers = Sorted()
	local tierOf = {}   -- by name
	for _, person in ipairs(patrons) do tierOf[person.name] = tiers[person] end
	local count, wide = Columns(page.width, L.WIDE_HELPER)
	local y, tallest, row = 0, 0, {}
	local function EndRow()   -- the boxes of a row are as high as its highest
		for _, box in ipairs(row) do box:SetHeight(tallest) end
		y, tallest, row = y + tallest + L.GAP, 0, {}
	end
	for i, helper in ipairs(Shy.ThanksData.helpers) do
		if Shy.HubTurn then Shy.HubTurn() end
		local column = (i - 1) % count
		if column == 0 and i > 1 then EndRow() end
		-- By name, because a patron who also sent reports is a separate entry in each list.
		local you = entry ~= nil and not helper.anonymous and entry.person.name == helper.name
		local box = Box(f, wide, L.HELPER, you)
		box:SetPoint("TOPLEFT", column * (wide + L.GAP), -y)
		box.name = Name(box, helper, helper.name and tierOf[helper.name])
		local x = L.IN
		if helper.class then
			box.class = ClassIcon(box, helper.class)
			box.class:SetPoint("TOPLEFT", x, -(L.HELPER - L.CLASS) / 2)
			x = x + L.CLASS + L.CLASS_GAP
		end
		box.name:SetPoint("TOPLEFT", x, -7)
		if you then box.you:SetPoint("TOPRIGHT", -L.END, -8) end
		box.line = UI.Text(box, For(helper), UI.TYPE.note, false, C.dim)
		box.line:SetPoint("TOPLEFT", box.name, "BOTTOMLEFT", 0, -L.LINE_OVER)
		box.line:SetWidth(wide - x - L.END)
		box.line:SetWordWrap(true)
		box.line:SetSpacing(2)
		tallest = max(tallest, L.HELPER, 7 + ceil(box.name:GetStringHeight() or 0) + L.LINE_OVER
			+ ceil(box.line:GetStringHeight() or 0) + 8)
		row[#row + 1], f.boxes[i] = box, box
	end
	EndRow()
	f:SetSize(page.width, max(1, y - L.GAP))
	return f
end

-- The Discord server's box. A click shows the link in a field to copy.
local function Link(page)
	local _, wide = Columns(page.width, L.WIDE_HELPER)
	local f = CreateFrame("Button", nil, page)
	f:SetSize(wide, L.LINK)
	local name = UI.Words(f, UI.NameFont(UI.TYPE.body), C.text, { wrap = false })
	name:SetText("Discord")
	name:SetPoint("TOPLEFT", L.IN, -7)
	local words = UI.Text(f, "Bug reports, questions and what's next", UI.TYPE.note, false, C.dim)
	words:SetPoint("BOTTOMLEFT", L.IN, 8)
	local glyph = f:CreateTexture(nil, "OVERLAY")
	UI.GlyphArt(glyph, "link")
	glyph:SetPoint("RIGHT", -L.END, 0)
	Theme.Tint(glyph, C.dim)
	f:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		UI.CopyField(self, Thanks.DISCORD)
	end)
	UI.Press(f, { sink = { name, words, glyph } })
	return f
end

-- The sections

Shy.HubSection("thanks", function(page, top)
	local f = Hero(page)
	f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -L.HERO_OVER)
	Thanks.hero = f
	return f, function() LayHero(f) end
end, 10)

Shy.HubSection("thanks", function(page, top)
	local list, known, tiers = Sorted()
	-- Patrons who don't want to be named are only a number in the data. They share one entry at the end.
	local unnamed = Shy.ThanksData.anonymous or 0
	if unnamed > 0 then list[#list + 1] = { name = Shy.Count(unnamed, "anonymous patron"), anonymous = true } end
	if not list[1] then return top end
	local head = Thanks.Head(page, top, Thanks.PATRONS_HEAD)
	local f = Patrons(page, list, known, tiers)
	f:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -L.HEAD_UNDER)
	Thanks.patrons = f
	return f
end, 20)

Shy.HubSection("thanks", function(page, top)
	if not Shy.ThanksData.helpers[1] then return top end
	local head = Thanks.Head(page, top, Thanks.HELPERS_HEAD)
	local f = Helpers(page)
	f:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -L.HEAD_UNDER)
	Thanks.helpers = f
	return f
end, 30)

Shy.HubSection("thanks", function(page, top)
	if not Thanks.DISCORD then return top end
	local f = Link(page)
	f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -L.HEAD_OVER)
	return f
end, 40)

Shy:On("SHY_THEME", function()
	Shy.EachSeen(heroes, LayHero)
	Shy.HubBriefStale("thanks")   -- its words have a color code in them
end)

Shy.HubBrief("thanks", function()
	return Thanks.Mine() and UI.Wrap(C.alert, "You're on the list") or "Patrons and helpers"
end, true)
