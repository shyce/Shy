-- The side panels of the window (gold, search results, mail, auctions, make room). Their data and their rows.
--   Views.Gold()            { hand, mail, sold, today, week, ever, rows = { { guid, char, hand, mail, sold, note } } }
--   Views.Results(text)     { { item, id, name, quality, total, places = n, chips = { { who, class, text, soon } } } }
--   Views.Left(when)        "2 days left", and whether that is soon
--   Views.Currencies()      your currencies on this realm, most held first: { { id, name, icon, total,
--                           rows = { { guid, char, n } } } }
--   Views.Carried(c, most)  the currencies a character's footer shows: those shown on its backpack, else its
--                           largest, at most `most`: { { id, icon, n } }

local ADDON, ns = ...
local Store = ns.Store

local Views = {}
ns.Views = Views

local SOON = 3 * 86400

local function Count(n, one)
	return n .. " " .. one .. (n == 1 and "" or "s")
end

function Views.Left(when)
	local left = when - ns.Now()
	if left <= 0 then return "gone", true end
	if left < 3600 then return "under an hour left", true end
	if left < 86400 then return Count(math.floor(left / 3600), "hour") .. " left", true end
	return Count(math.floor(left / 86400), "day") .. " left", left < SOON
end

function Views.Currencies()
	local by, out = {}, {}
	for _, entry in ipairs(Store.List()) do
		local c = entry.char
		if not c.skip then
			for id, n in pairs(c.currencies or {}) do
				local cur = by[id]
				if not cur then
					local info = C_CurrencyInfo.GetCurrencyInfo(id)
					cur = { id = id, name = info and info.name or ("Currency " .. id), icon = info and info.iconFileID, total = 0, rows = {} }
					by[id] = cur
					out[#out + 1] = cur
				end
				cur.total = cur.total + n
				cur.rows[#cur.rows + 1] = { guid = entry.guid, char = c, n = n }
			end
		end
	end
	table.sort(out, function(a, b)
		if a.total ~= b.total then return a.total > b.total end
		return a.id < b.id
	end)
	for _, cur in ipairs(out) do table.sort(cur.rows, function(a, b) return a.n > b.n end) end
	return out
end

function Views.Carried(c, most)
	local out, mine = {}, c and c.currencies or {}
	local shown = c and c.backpack or {}
	local any = next(shown) ~= nil
	for id, n in pairs(mine) do
		if not any or shown[id] then
			local info = C_CurrencyInfo.GetCurrencyInfo(id)
			out[#out + 1] = { id = id, icon = info and info.iconFileID, n = n }
		end
	end
	table.sort(out, function(a, b)
		if a.n ~= b.n then return a.n > b.n end
		return a.id < b.id
	end)
	for i = most + 1, #out do out[i] = nil end
	return out
end

function Views.Gold()
	local out = { hand = 0, mail = 0, sold = 0, today = 0, week = 0, ever = 0, rows = {} }
	for _, entry in ipairs(Store.List()) do
		local c = entry.char
		if not c.skip then
			local mail, sold = ns.Ledger.Waiting(c)
			local row = { guid = entry.guid, char = c, hand = c.money or 0, mail = mail, sold = sold }
			if not c.mail and not c.auctions then
				row.note = "mailbox and auctions not seen yet"
			elseif not c.mail then
				row.note = "mailbox not seen yet"
			end
			out.rows[#out.rows + 1] = row
			out.hand, out.mail, out.sold = out.hand + row.hand, out.mail + mail, out.sold + sold
			out.today = out.today + (ns.Ledger.Made(c, 1))
			out.week = out.week + (ns.Ledger.Made(c, 7))
			out.ever = out.ever + (ns.Ledger.Made(c))
		end
	end
	return out
end

local WHERE = { bags = "bags", keys = "keys", bank = "bank", mail = "mail", auction = "auction" }

local function Chip(place)
	local c = place.char
	local chip = { who = c and Store.Name(c) or "?", class = c and c.class, guid = place.guid, source = place.source }
	local text = WHERE[place.source] .. " " .. place.count
	if (place.source == "mail" or place.source == "auction") and place.exp then
		local left, soon = Views.Left(place.exp)
		text, chip.soon = text .. " \194\183 " .. left, soon
	elseif place.at and not (place.guid == Store.Guid() and (place.source == "bags" or place.source == "keys")) then
		text = text .. " \194\183 " .. ns.Ago(place.at)
	end
	chip.text = text
	return chip
end

function Views.Results(text)
	local rows = ns.Search.Run(text)
	for _, row in ipairs(rows) do
		row.chips = {}
		for index, place in ipairs(row.places) do row.chips[index] = Chip(place) end
		row.summary = row.total .. " in " .. Count(#row.places, "place")
	end
	return rows
end

-- Wings: each is a list panel beside the bags. Window.lua builds and shows them.
--   wing.Build(parent)
--   wing.Show(c, guid, isMe, rows) returns width, title, detail, right, least
-- least: { width, height } the wing can't be sized under, measured from what it shows now: every number, name and
-- heading whole, none over another. A line marked `shortens` may end in "..." there; it keeps room for its first word.

local UI = Shy.UI
local C = UI.colors
local WIDTH = 256
local GAP = 10        -- between two things on one line
local LIST_L, LIST_R = 6, 9   -- a listed row's insets in its plate (Shell; the right one holds the scroll thumb)

-- How wide a text is in the font a font string wears (its own text is put back).
local function Wide(fs, text)
	local was = fs:GetText()
	fs:SetText(text or "")
	local w = fs:GetUnboundedStringWidth()
	fs:SetText(was)
	return math.ceil(w)
end

-- The room a shortening line keeps: its first word and the dots.
local function Lead(fs, text)
	return Wide(fs, ((text or ""):match("%S+") or "") .. "...")
end

-- The widest of a list of texts in a font string's font.
local function Widest(fs, texts)
	local most = 0
	for _, text in ipairs(texts) do most = math.max(most, Wide(fs, text)) end
	return most
end

-- How a wrapping line of text sits in `width`, wrapped a word at a time as the game wraps it: its longest word,
-- and how tall it is.
local function Wrapped(fs, text, width)
	text = text or ""
	if not text:find("%S") then return 0, 0 end
	local space, line, lines, widest = Wide(fs, " "), 0, 1, 0
	for word in text:gmatch("%S+") do
		local w = Wide(fs, word)
		widest = math.max(widest, w)
		if line > 0 and line + space + w > width then
			lines, line = lines + 1, w
		else
			line = line + (line > 0 and space or 0) + w
		end
	end
	local _, size = fs:GetFont()
	return widest, lines * math.ceil(size or 12)
end
Views.Wide, Views.Lead, Views.Wrapped = Wide, Lead, Wrapped

local function Coins(copper)
	return UI.Money(copper, false, 11)
end

-- Player names need a font family covering every alphabet.
local function Name(parent, size)
	return UI.Words(parent, UI.NameFont(size or UI.TYPE.body), nil, { wrap = false })
end
local STEP = 42   -- one row of slots with its gap; must match the window's grid

Views.Wings = {}
Views.query = ""   -- the search text, set by Window.lua
Views.test = nil

local function Rounded(parent, size, color)
	return UI.Words(parent, size, color, { justify = "CENTER" })
end

local function ClassColor(fs, class)
	local color = class and Shy.ClassColor(class)
	if color then fs:SetTextColor(color.r, color.g, color.b) else UI.Ink(fs, C.text) end
end

local function QualityColor(fs, quality)
	local color = quality and ColorManager.GetColorDataForItemQuality(quality)
	if color then fs:SetTextColor(color.r, color.g, color.b) else UI.Ink(fs, C.text) end
end

local function Icon(id)
	local _, _, _, _, icon = C_Item.GetItemInfoInstant(id or 0)
	return icon
end

local function Pic(parent)
	local pic = parent:CreateTexture(nil, "ARTWORK")
	pic:SetSize(17, 17)
	pic.count = Rounded(parent, 9)
	pic.count:SetFont(Shy.FONT_ROUNDED, 9, "OUTLINE")
	pic.count:SetPoint("BOTTOMRIGHT", pic, "BOTTOMRIGHT", 2, -2)
	function pic:Set(id, count)
		self:SetTexture(Icon(id))
		self:SetShown(id ~= nil)
		self.count:SetText((count and count > 1) and count or "")
		self.count:SetShown(id ~= nil)
	end
	return pic
end

-- A panel with a list and an empty-state line.
local function Shell(parent, rowHeight, make, fill)
	local plate = CreateFrame("Frame", nil, parent)
	plate:SetAllPoints(parent)
	UI.Skin(plate, C.bg, C.border)
	plate:Hide()
	plate.none = UI.Text(plate, "", UI.TYPE.note, false, C.dim)
	plate.none:SetPoint("TOPLEFT", 10, -8)
	plate.none:SetPoint("RIGHT", plate, "RIGHT", -10, 0)
	plate.none:SetWordWrap(true)
	plate.list = ns.Rows.New(plate, rowHeight, make, fill)
	plate.list:SetPoint("TOPLEFT", 6, -3)
	plate.list:SetPoint("RIGHT", plate, "RIGHT", -3, 0)
	plate.rowHeight = rowHeight
	-- Rulers: hidden font strings, one for each kind of line the rows show, to measure what isn't drawn yet.
	plate.rulers = {}
	function plate:Ruler(name, make)
		local fs = self.rulers[name]
		if not fs then
			fs = make(self)
			fs:Hide()
			self.rulers[name] = fs
		end
		return fs
	end
	-- none is the empty-state text. head is the height reserved above the list.
	-- The least it can be for the empty-state words, wrapped (they stand 10 in from each side, 8 under `head`):
	-- as wide as their longest word, and as tall as they wrap at `width`, the plate's.
	function plate:Empty(width)
		local w, h = Wrapped(self.none, self.none:GetText(), width - 20)
		if h == 0 then return 0, 0 end
		return w + 20, h
	end
	-- A wing's least (wing.Show) with room for the empty-state words too. (The plate stands a tile's gap short of the
	-- rows' height: Window.lua's LayWing.)
	function plate:Least(width, height)
		local w, h = self:Empty(width)
		return { math.max(width, w), math.max(height, (self.noneTop or 8) + h + 4 + ns.Tile.GAP) }
	end
	function plate:List(things, none, rows, head)
		self.none:SetText(#things == 0 and none or "")
		self.list:SetShownRows(math.max(1, (rows * STEP - 5 - 6 - (head or 0)) / self.rowHeight))
		self.list:SetThings(things)
	end
	return plate
end

local function Parted(row)
	local line = row:CreateTexture(nil, "BACKGROUND")
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	line:SetHeight(1)
	UI.Paint(line, C.border, UI.RULE.faint)
end

local function Seen(source)
	return (source and source.at) and ("seen " .. ns.Ago(source.at)) or ""
end

-- True when a search is active and none of the slots match it.
local function Misses(slots, guid, source)
	local test = Views.test
	if not test then return false end
	for _, slot in ipairs(slots) do
		local item = ns.Marks.Remembered(slot, guid, source)
		if item and test(item) then return false end
	end
	return true
end

do
	local wing, plate, owner = {}, nil, nil
	Views.Wings.mail = wing
	local HEAD = 40     -- height above the rows: two lines and a rule
	local ROW = 40
	local LEAD = 26     -- size of the first item's picture
	local MORE = 3      -- the other items, smaller, beside the gold
	local COIN = "Interface\\Icons\\INV_Misc_Coin_01"
	local mine = {}     -- your characters' names -> their class, to color senders

	-- Quest items sort first so they land among the few pictures a row has room for.
	local RANK = { quest = 1, needed = 1, starter = 1, ahead = 2 }
	local function Held(mail)
		local out = {}
		for i, slot in ipairs(mail.items) do
			local item, count = ns.Store.Unpack(slot)
			local known = ns.Marks.Remembered(slot, owner.guid, "mail")
			local hit = known and ns.Marks.For(known).tr
			out[i] = { id = item and ns.Store.ItemID(item), count = count, mark = hit and hit.id or nil, at = i }
		end
		table.sort(out, function(a, b)
			local ra, rb = RANK[a.mark] or 3, RANK[b.mark] or 3
			if ra ~= rb then return ra < rb end
			return a.at < b.at
		end)
		return out
	end

	local function Make(row)
		Parted(row)
		row:EnableMouse(true)
		row.fill = row:CreateTexture(nil, "BACKGROUND")
		row.fill:SetAllPoints()
		UI.Paint(row.fill, C.row)
		row.fill:Hide()
		row.lead = Pic(row)
		row.lead:SetSize(LEAD, LEAD)
		row.lead:SetPoint("LEFT", 2, 0)
		row.lead.pin = Shy.Slot.Pin(row, row.lead, "TOPRIGHT", 11)
		row.letter = row:CreateTexture(nil, "ARTWORK")
		row.letter:SetSize(18, 18)
		row.letter:SetPoint("CENTER", row.lead, "CENTER")
		row.letter:SetTexture(ns.MEDIA .. "DoorMail")
		Shy.Theme.Tint(row.letter, C.dim)
		row.left = Rounded(row, 10.5, C.dim)
		row.left:SetPoint("TOPRIGHT", 0, -5)
		row.from = Name(row, 12)
		row.from:SetPoint("TOPLEFT", row.lead, "TOPRIGHT", 7, 1)
		row.from:SetPoint("RIGHT", row.left, "LEFT", -6, 0)
		row.gold = Rounded(row, 10.5)
		row.gold:SetPoint("BOTTOMRIGHT", 0, 6)
		row.pics = {}
		for i = 1, MORE do
			row.pics[i] = Pic(row)
			row.pics[i]:SetPoint("BOTTOMRIGHT", row.gold, "BOTTOMLEFT", -4 - (i - 1) * 20, -3)
			row.pics[i].pin = Shy.Slot.Pin(row, row.pics[i], "TOPRIGHT", 10)
		end
		row.subject = UI.Text(row, "", UI.TYPE.detail, false, C.dim)
		row.subject:SetPoint("BOTTOMLEFT", row.lead, "BOTTOMRIGHT", 7, -1)
		row.subject:SetWordWrap(false)
		row.subject.shortens = true   -- (a sender's words: it may end in "...")
		row:SetScript("OnEnter", function(self) self.fill:Show() end)
		row:SetScript("OnLeave", function(self) self.fill:Hide() end)
	end

	local function Fill(row, mail)
		local from = mail.from ~= "" and mail.from or "The game"
		row.from:SetText(from)
		local class = mail.sent and ns.Store.Me() and ns.Store.Me().class or mine[from]
		if class then ClassColor(row.from, class) else UI.Ink(row.from, mail.sys and C.dim or C.text) end
		if mail.sent then
			row.left:SetText("on its way")
			UI.Ink(row.left, C.dim)
		else
			local left, soon = Views.Left(mail.exp)
			row.left:SetText(left)
			UI.Ink(row.left, soon and C.alert or C.dim)
		end
		row.subject:SetText(mail.ret and ("Returned \194\183 " .. mail.subj) or mail.subj)
		if mail.cod then
			row.gold:SetText("COD " .. Coins(mail.cod))
			UI.Ink(row.gold, C.bad)
		else
			row.gold:SetText(mail.money > 0 and Coins(mail.money) or "")
			UI.Ink(row.gold, C.text)
		end
		local held = Held(mail)
		local first = held[1]
		if first and first.id then
			row.lead:Set(first.id, first.count)
			row.lead.pin:Set(Shy.Slot.PINS[first.mark] and first.mark or nil)
		elseif mail.money > 0 then
			row.lead:SetTexture(COIN)
			row.lead:Show()
			row.lead.count:SetText("")
			row.lead.pin:Set(nil)
		else
			row.lead:Hide()
			row.lead.count:SetText("")
			row.lead.pin:Set(nil)
		end
		row.letter:SetShown(not row.lead:IsShown())
		local last
		for i, pic in ipairs(row.pics) do
			local one = held[i + 1]
			pic:Set(one and one.id, one and one.count)
			pic.pin:Set(one and one.id and Shy.Slot.PINS[one.mark] and one.mark or nil)
			if one and one.id then last = pic end
		end
		-- The subject reaches to the last picture beside the gold, or the gold, whichever is there.
		row.subject:SetPoint("RIGHT", last or (row.gold:GetText() ~= "" and row.gold) or row, last and "LEFT"
			or (row.gold:GetText() ~= "" and "LEFT") or "RIGHT", last and -6 or (row.gold:GetText() ~= "" and -GAP or 0), 0)
		row:SetAlpha(Misses(mail.items, owner.guid, "mail") and 0.3 or 1)
	end

	function wing.Build(parent)
		plate = Shell(parent, ROW, Make, Fill)
		wing.frame = plate
		plate.none:ClearAllPoints()
		plate.none:SetPoint("TOPLEFT", 10, -(HEAD + 4))
		plate.none:SetPoint("RIGHT", plate, "RIGHT", -10, 0)
		plate.noneTop = HEAD + 4
		plate.list:ClearAllPoints()
		plate.list:SetPoint("TOPLEFT", 6, -HEAD)
		plate.list:SetPoint("RIGHT", plate, "RIGHT", -3, 0)
		plate.gold = Rounded(plate, 12)
		plate.gold:SetPoint("TOPLEFT", 8, -7)
		plate.things = Rounded(plate, 10.5, C.dim)
		plate.things:SetPoint("TOPRIGHT", -8, -8)
		plate.soon = Rounded(plate, 10.5, C.dim)
		plate.soon:SetPoint("TOPLEFT", 8, -22)
		local rule = plate:CreateTexture(nil, "ARTWORK")
		rule:SetPoint("TOPLEFT", 6, -(HEAD - 3))
		rule:SetPoint("TOPRIGHT", -6, -(HEAD - 3))
		rule:SetHeight(1)
		UI.Paint(rule, C.border, UI.RULE.faint)
	end

	function wing.Show(c, guid, _, rows)
		owner = { char = c, guid = guid }
		wipe(mine)
		for _, entry in ipairs(ns.Store.List()) do
			if entry.char.class then mine[ns.Store.Name(entry.char)] = entry.char.class end
		end
		local list = c.mail and c.mail.rows or {}
		local gold, items, first = 0, 0, nil
		for _, mail in ipairs(list) do
			if not mail.ret then gold = gold + (mail.money or 0) end
			items = items + #mail.items
			if not mail.sent and (not first or mail.exp < first) then first = mail.exp end
		end
		plate.gold:SetText(gold > 0 and (Coins(gold) .. Shy.Theme.Wrap(C.dim, "  waiting")) or Shy.Theme.Wrap(C.dim, "No gold waiting"))
		plate.things:SetText(items > 0 and Count(items, "item") or "")
		if first then
			local left, soon = Views.Left(first)
			plate.soon:SetText("First to go back: " .. left)
			UI.Ink(plate.soon, soon and C.alert or C.dim)
		else
			plate.soon:SetText(#list > 0 and "Nothing expiring" or "")
			UI.Ink(plate.soon, C.dim)
		end
		local none = c.mail and "The mailbox was empty."
			or ("You haven't opened a mailbox on " .. ns.Store.Name(c) .. " yet.")
		plate:List(list, none, rows, HEAD)
		-- Least: the head's lines, and each letter's: sender and time left over its subject, pictures and gold.
		local need = 8 + Wide(plate.gold, plate.gold:GetText()) + (items > 0 and (GAP + Wide(plate.things, plate.things:GetText())) or 0) + 8
		need = math.max(need, 8 + Wide(plate.soon, plate.soon:GetText()) + 8)
		local from = plate:Ruler("from", function(p) return Name(p, 12) end)
		local words = plate:Ruler("words", function(p) return UI.Text(p, "", UI.TYPE.detail, false, C.dim) end)
		local money = plate:Ruler("money", function(p) return Rounded(p, 10.5) end)
		for _, mail in ipairs(list) do
			local left = mail.sent and "on its way" or Views.Left(mail.exp)
			local top = Wide(from, mail.from ~= "" and mail.from or "The game") + 6 + Wide(money, left)
			local gold = mail.cod and ("COD " .. Coins(mail.cod)) or (mail.money > 0 and Coins(mail.money) or "")
			local pics = math.min(MORE, math.max(0, #mail.items - 1))
			local beside = pics > 0 and (4 + (pics - 1) * 20 + 17 + 6) or (gold ~= "" and GAP or 0)
			local bottom = Lead(words, mail.subj) + beside + (gold ~= "" and Wide(money, gold) or 0)
			need = math.max(need, LIST_L + 2 + LEAD + 7 + math.max(top, bottom) + LIST_R)
		end
		return WIDTH, "Mail", Count(#list, "letter"), Seen(c.mail), plate:Least(need, 11 + HEAD + ROW)
	end
end

do
	local wing, plate, owner = {}, nil, nil
	Views.Wings.auctions = wing

	local function Make(row)
		row.pic = Pic(row)
		row.pic:SetPoint("LEFT", 0, 0)
		row.state = Rounded(row, 10.5, C.dim)
		row.state:SetPoint("RIGHT", 0, 0)
		row.name = UI.Text(row, "", UI.TYPE.body, true)
		row.name:SetPoint("LEFT", row.pic, "RIGHT", 6, 0)
		row.name:SetPoint("RIGHT", row.state, "LEFT", -6, 0)
		row.name:SetWordWrap(false)
		row.name.shortens = true
	end

	-- What became of it, and whether it's gone back.
	local function State(auction)
		local price = auction.buyout or auction.bid or 0
		local gone = not auction.sold and auction.exp ~= nil and auction.exp <= ns.Now()
		if auction.sold then return "sold, " .. Coins(price) .. " on its way", gone end
		if gone then return "expired, in the mailbox", gone end
		return Coins(price) .. (auction.exp and ("  " .. Views.Left(auction.exp)) or ""), gone
	end

	local function Fill(row, auction)
		local id = ns.Store.ItemID(auction.item)
		local quality, _, _, name = ns.Store.Fact(id or 0)
		row.pic:Set(id, auction.n)
		row.name:SetText(name or ("item " .. tostring(id)))
		QualityColor(row.name, quality)
		local state, gone = State(auction)
		row.state:SetText(state)
		if auction.sold then
			UI.Ink(row.state, C.alert)
		else
			UI.Ink(row.state, gone and C.dim or C.text)
		end
		local miss = Misses({ ns.Store.Pack(auction.item, auction.n) }, owner.guid, "auction")
		row:SetAlpha(miss and 0.3 or (gone and 0.55 or 1))
	end

	function wing.Build(parent)
		plate = Shell(parent, 22, Make, Fill)
		wing.frame = plate
	end

	function wing.Show(c, guid, _, rows)
		owner = { char = c, guid = guid }
		local list, up, sold = {}, 0, 0
		for _, auction in ipairs(c.auctions or {}) do
			list[#list + 1] = auction
			if auction.sold then sold = sold + 1 else up = up + 1 end
		end
		local none = c.auctions and "No auctions."
			or ("You haven't visited an auctioneer on " .. ns.Store.Name(c) .. " yet.")
		plate:List(list, none, rows)
		local detail = up .. " up" .. (sold > 0 and (", " .. Shy.Theme.Wrap(C.alert, sold .. " sold")) or "")
		-- Least: each auction's name (it may shorten) beside what became of it.
		local name = plate:Ruler("name", function(p) return UI.Text(p, "", UI.TYPE.body, true) end)
		local money = plate:Ruler("money", function(p) return Rounded(p, 10.5) end)
		local need = 0
		for _, auction in ipairs(list) do
			local _, _, _, known = ns.Store.Fact(ns.Store.ItemID(auction.item) or 0)
			need = math.max(need, LIST_L + 17 + 6 + Lead(name, known or "item") + 6 + Wide(money, (State(auction))) + LIST_R)
		end
		return WIDTH, "Auctions", detail, Seen(c.auctions), plate:Least(need, 11 + 22)
	end
end

do
	local wing, plate = {}, nil
	Views.Wings.gold = wing

	local GOLD = 360                       -- width it's made at, when what it shows fits
	local CUR, CURHEAD = 17, 22            -- a currency's line, and its heading's height (rule included)
	local HEAD = 44                        -- height above the rows (total, headings)
	local FOOT = 6 + CUR + CURHEAD         -- below the rows: the auctions made, one line under its heading
	local ROW_H = 18

	-- The money columns, from the right: in hand, sold but unpaid, in mail. Each is as wide as the widest it holds
	-- (its headings too), GAP apart. cols[i] lists every font string in column i, to place them all again.
	local cols = { {}, {}, {} }
	local widths = { 86, 80, 70 }

	local function Right(i)
		local right = 2
		for j = 1, i - 1 do right = right + widths[j] + GAP end
		return right
	end

	local function Place(fs)
		local i = fs.col
		local width = fs.span and (widths[i] + GAP + widths[i + 1]) or widths[i]
		fs:ClearAllPoints()
		fs:SetPoint("RIGHT", fs.on, "RIGHT", -Right(i), 0)
		fs:SetWidth(width)
	end

	local function Column(parent, size, color, i, span)
		local fs = Rounded(parent, size, color)
		fs.col, fs.on, fs.span = i, parent, span
		fs:SetJustifyH("RIGHT")
		fs:SetWordWrap(false)
		Place(fs)
		local list = cols[i]
		list[#list + 1] = fs
		return fs
	end

	local function Columns()
		for _, list in ipairs(cols) do
			for _, fs in ipairs(list) do Place(fs) end
		end
	end

	local function Make(row)
		row:EnableMouse(true)
		row.fill = row:CreateTexture(nil, "BACKGROUND")
		row.fill:SetAllPoints()
		UI.Paint(row.fill, C.row)
		row.fill:Hide()
		row.hand = Column(row, 10.5, C.text, 1)
		row.sold = Column(row, 10.5, C.alert, 2)
		row.mail = Column(row, 10.5, C.alert, 3)
		row.note = Column(row, 10, C.dim, 2, true)
		row.note:SetJustifyH("CENTER")   -- spans both columns
		row.name = Name(row, 12)
		row.name:SetPoint("LEFT", 2, 0)
		row.name:SetPoint("RIGHT", row.mail, "LEFT", -6, 0)
		row:SetScript("OnEnter", function(self)
			self.fill:Show()
			if not self.guid then return end
			local c = Store.Char(self.guid)
			UI.Tip(self, c and Store.Name(c) or "A character", self.unseen
				and "Mail and auctions show after this character opens a mailbox and visits an auctioneer." or nil,
				{ side = "RIGHT", hints = { { "left", "Show bags" } } })
		end)
		row:SetScript("OnLeave", function(self)
			self.fill:Hide()
			UI.TipHide(self)
		end)
		row:SetScript("OnMouseUp", function(self)
			if self.guid then ns.Window.Look(self.guid) end
		end)
	end

	local function Fill(row, entry)
		local c = entry.char
		row.guid, row.unseen = entry.guid, entry.note ~= nil
		row.name:SetText(ns.Store.Name(c))
		ClassColor(row.name, c.class)
		row.hand:SetText(Coins(entry.hand))
		row.mail:SetText(entry.mail > 0 and Coins(entry.mail) or "")
		row.sold:SetText(entry.sold > 0 and Coins(entry.sold) or "")
		row.note:SetText((entry.note and entry.mail + entry.sold == 0) and "not seen yet" or "")
	end

	local function Line(parent, point, y)
		local rule = parent:CreateTexture(nil, "ARTWORK")
		rule:SetPoint(point .. "LEFT", 6, y)
		rule:SetPoint(point .. "RIGHT", -6, y)
		rule:SetHeight(1)
		UI.Paint(rule, C.border, UI.RULE.faint)
	end

	function wing.Build(parent)
		plate = Shell(parent, ROW_H, Make, Fill)
		wing.frame = plate
		plate.list:ClearAllPoints()
		plate.list:SetPoint("TOPLEFT", 6, -HEAD)
		plate.list:SetPoint("RIGHT", plate, "RIGHT", -3, 0)
		plate.none:ClearAllPoints()
		plate.none:SetPoint("TOPLEFT", 10, -(HEAD + 4))
		plate.none:SetPoint("RIGHT", plate, "RIGHT", -10, 0)
		plate.noneTop = HEAD + 4

		plate.realm = Rounded(plate, 9, C.dim)
		plate.realm:SetPoint("TOPLEFT", 8, -9)
		plate.realm:SetText("ON THIS REALM")
		plate.total = Rounded(plate, 12)
		plate.total:SetPoint("LEFT", plate.realm, "RIGHT", 8, 0)
		plate.waiting = Rounded(plate, 10.5, C.alert)
		plate.waiting:SetPoint("TOPRIGHT", -8, -9)
		Line(plate, "TOP", -25)

		-- Insets match the list's: 6 left, 9 right (scroll thumb included).
		local heads = CreateFrame("Frame", nil, plate)
		heads:SetPoint("TOPLEFT", 6, -29)
		heads:SetPoint("TOPRIGHT", -9, -29)
		heads:SetHeight(12)
		plate.heads = {
			Column(heads, 8.5, C.dim, 1), Column(heads, 8.5, C.dim, 2), Column(heads, 8.5, C.dim, 3),
		}
		plate.heads[1]:SetText("IN HAND")
		plate.heads[2]:SetText("SOLD, UNPAID")
		plate.heads[3]:SetText("IN MAIL")

		-- The auction sums line up under the list's money columns.
		Line(plate, "BOTTOM", FOOT - 1)
		local sumHeads = CreateFrame("Frame", nil, plate)
		sumHeads:SetPoint("BOTTOMLEFT", 6, 5 + CUR + 2)
		sumHeads:SetPoint("BOTTOMRIGHT", -9, 5 + CUR + 2)
		sumHeads:SetHeight(12)
		plate.sumTitle = Rounded(sumHeads, 9, C.dim)
		plate.sumTitle:SetPoint("LEFT", 2, 0)
		plate.sumTitle:SetText("AUCTIONS MADE")
		plate.sumHeads = {
			Column(sumHeads, 8.5, C.dim, 1), Column(sumHeads, 8.5, C.dim, 2), Column(sumHeads, 8.5, C.dim, 3),
		}
		plate.sumHeads[1]:SetText("ALL TIME")
		plate.sumHeads[2]:SetText("7 DAYS")
		plate.sumHeads[3]:SetText("TODAY")
		local sums = CreateFrame("Frame", nil, plate)
		sums:SetPoint("BOTTOMLEFT", 6, 5)
		sums:SetPoint("BOTTOMRIGHT", -9, 5)
		sums:SetHeight(CUR)
		plate.ever = Column(sums, 10.5, C.text, 1)
		plate.week = Column(sums, 10.5, C.text, 2)
		plate.today = Column(sums, 10.5, C.text, 3)
		plate.names = Name(plate, 12)   -- measures names: the rows' own come and go as the list scrolls
		plate.names:Hide()

		plate.curRule = plate:CreateTexture(nil, "ARTWORK")
		plate.curRule:SetHeight(1)
		UI.Paint(plate.curRule, C.border, UI.RULE.faint)
		plate.curHead = Rounded(plate, 9, C.dim)
		plate.curHead:SetText("CURRENCIES")
		plate.curLines = {}
	end

	local function CurrencyLine(i)
		local line = plate.curLines[i]
		if line then return line end
		line = CreateFrame("Frame", nil, plate)
		line:SetHeight(CUR)
		line:EnableMouse(true)
		line.fill = line:CreateTexture(nil, "BACKGROUND")
		line.fill:SetAllPoints()
		UI.Paint(line.fill, C.row)
		line.fill:Hide()
		line.icon = line:CreateTexture(nil, "ARTWORK")
		line.icon:SetSize(12, 12)
		line.icon:SetPoint("LEFT", 2, 0)
		line.total = Column(line, 10.5, C.text, 1)
		line.name = Rounded(line, 10.5)
		line.name:SetJustifyH("LEFT")
		line.name:SetPoint("LEFT", line.icon, "RIGHT", 6, 0)
		line.name:SetPoint("RIGHT", line.total, "LEFT", -6, 0)
		line:SetScript("OnEnter", function(self)
			self.fill:Show()
			local rows = {}
			for _, held in ipairs(self.cur.rows) do
				local class = held.char.class and Shy.ClassColor(held.char.class)
				rows[#rows + 1] = { text = Store.Name(held.char), color = class and { class.r, class.g, class.b } or C.text,
					right = BreakUpLargeNumbers(held.n), rightColor = C.text }
			end
			UI.Tip(self, self.cur.name, nil, { side = "RIGHT", note = BreakUpLargeNumbers(self.cur.total), sections = { { rows = rows } } })
		end)
		line:SetScript("OnLeave", function(self)
			self.fill:Hide()
			UI.TipHide(self)
		end)
		UI.PadStop(line)   -- its hover says who holds it
		plate.curLines[i] = line
		return line
	end

	-- Lays out the currencies above the footer, bottom up. Returns their height.
	local function DrawCurrencies(list)
		local n = #list
		plate.curRule:SetShown(n > 0)
		plate.curHead:SetShown(n > 0)
		for i = 1, math.max(n, #plate.curLines) do
			local line = i <= n and CurrencyLine(i) or plate.curLines[i]
			if i <= n then
				local cur = list[i]
				line.cur = cur
				line.icon:SetTexture(cur.icon or 134400)
				line.name:SetText(cur.name)
				line.total:SetText(BreakUpLargeNumbers(cur.total))
				line:ClearAllPoints()
				line:SetPoint("BOTTOMLEFT", plate, "BOTTOMLEFT", 6, FOOT + 2 + (n - i) * CUR)
				line:SetPoint("RIGHT", plate, "RIGHT", -9, 0)
				line:Show()
			else
				line:Hide()
			end
		end
		if n == 0 then return 0 end
		local top = FOOT + 2 + n * CUR
		plate.curHead:ClearAllPoints()
		plate.curHead:SetPoint("BOTTOMLEFT", plate, "BOTTOMLEFT", 8, top + 3)
		plate.curRule:ClearAllPoints()
		plate.curRule:SetPoint("BOTTOMLEFT", plate, "BOTTOMLEFT", 6, top + CURHEAD - 2)
		plate.curRule:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -6, top + CURHEAD - 2)
		return n * CUR + CURHEAD
	end

	-- Each money column as wide as the most it holds; returns the least width and height the plate can be.
	local function Measure(gold, currencies)
		local money = plate.today
		local held = { {}, {}, {} }
		local names = {}
		for _, entry in ipairs(gold.rows) do
			held[1][#held[1] + 1] = Coins(entry.hand)
			if entry.sold > 0 then held[2][#held[2] + 1] = Coins(entry.sold) end
			if entry.mail > 0 then held[3][#held[3] + 1] = Coins(entry.mail) end
			names[#names + 1] = ns.Store.Name(entry.char)
		end
		held[1][#held[1] + 1] = Coins(gold.ever)
		held[2][#held[2] + 1] = Coins(gold.week)
		held[3][#held[3] + 1] = Coins(gold.today)
		for _, cur in ipairs(currencies) do held[1][#held[1] + 1] = BreakUpLargeNumbers(cur.total) end
		local across = 0
		for i = 1, 3 do
			widths[i] = math.max(Widest(money, held[i]), Wide(plate.heads[i], plate.heads[i]:GetText()),
				Wide(plate.sumHeads[i], plate.sumHeads[i]:GetText()))
			across = across + widths[i] + (i > 1 and GAP or 0)
		end
		-- (The note spans the two columns left of in hand.)
		widths[2] = math.max(widths[2], Wide(money, "not seen yet") - GAP - widths[3])
		across = widths[1] + GAP + widths[2] + GAP + widths[3]
		Columns()
		local cols = 2 + across + LIST_R
		-- A row: its name, then the columns.
		local need = LIST_L + 2 + Widest(plate.names, names) + 6 + cols
		-- The head: the realm's gold, and what waits beside it.
		need = math.max(need, 8 + Wide(plate.realm, plate.realm:GetText()) + 8 + Wide(plate.total, plate.total:GetText())
			+ (plate.waiting:GetText() ~= "" and (GAP + Wide(plate.waiting, plate.waiting:GetText())) or 0) + 8)
		-- The foot: its title, then the sums under the columns.
		need = math.max(need, LIST_L + 2 + Wide(plate.sumTitle, plate.sumTitle:GetText()) + 6 + cols)
		-- A currency: its icon and name, then its total under in hand.
		for _, cur in ipairs(currencies) do
			local line = CurrencyLine(1)
			need = math.max(need, LIST_L + 2 + 12 + 6 + Wide(line.name, cur.name) + 6 + 2 + widths[1] + LIST_R)
		end
		-- One row at least between the head and what's under the rows (as the plate lists them: Shell's List).
		local tall = 11 + HEAD + FOOT + (#currencies > 0 and (#currencies * CUR + CURHEAD) or 0) - 3 + ROW_H
		return need, tall
	end

	function wing.Show(_, _, _, rows)
		local gold = Views.Gold()
		local waiting = gold.mail + gold.sold
		plate.total:SetText(Coins(gold.hand))
		plate.waiting:SetText(waiting > 0 and ("+ " .. Coins(waiting) .. " waiting") or "")
		plate.today:SetText(Coins(gold.today))
		plate.week:SetText(Coins(gold.week))
		plate.ever:SetText(Coins(gold.ever))
		local list = Views.Currencies()
		local need, tall = Measure(gold, list)
		local currencies = DrawCurrencies(list)
		plate:List(gold.rows, "No characters on this realm yet.", rows, HEAD + FOOT + currencies - 3)
		return math.max(GOLD, need), "Gold", Count(#gold.rows, "character"), "", plate:Least(need, tall)
	end
end

do
	local wing, plate = {}, nil
	Views.Wings.results = wing

	local function Make(row)
		row.pic = Pic(row)
		row.pic:SetPoint("LEFT", 0, 0)
		row.right = Rounded(row, 10.5, C.dim)
		row.right:SetPoint("RIGHT", 0, 0)
		row.name = UI.Text(row, "", UI.TYPE.body, true)
		row.name:SetPoint("LEFT", 23, 0)
		row.name:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
		row.name:SetWordWrap(false)
		row.name.shortens = true
		row.who = Name(row, 11)
		row.who:SetPoint("LEFT", 23, 0)
		row.where = Rounded(row, 10.5, C.dim)
		row.where:SetPoint("LEFT", row.who, "RIGHT", 5, 0)
	end

	local function Fill(row, line)
		local head = line.chip == nil
		row.pic:Set(head and line.id or nil)
		row.name:SetShown(head)
		row.right:SetShown(head)
		row.who:SetShown(not head)
		row.where:SetShown(not head)
		if head then
			row.name:SetText(line.name)
			QualityColor(row.name, line.quality)
			row.right:SetText(line.summary)
		else
			row.who:SetText(line.chip.who)
			ClassColor(row.who, line.chip.class)
			row.where:SetText(line.chip.text)
			UI.Ink(row.where, line.chip.soon and C.alert or C.dim)
		end
	end

	function wing.Build(parent)
		plate = Shell(parent, 18, Make, Fill)
		wing.frame = plate
	end

	function wing.Show(_, _, _, rows)
		local found = Views.Results(Views.query)
		local lines = {}
		for _, row in ipairs(found) do
			lines[#lines + 1] = row
			for _, chip in ipairs(row.chips) do lines[#lines + 1] = { chip = chip } end
		end
		plate:List(lines, Views.query == "" and "Type to search every character." or "No matches.", rows)
		-- Least: an item's name (it may shorten) beside how many there are; under it, who holds them and where.
		local name = plate:Ruler("name", function(p) return UI.Text(p, "", UI.TYPE.body, true) end)
		local small = plate:Ruler("small", function(p) return Rounded(p, 10.5) end)
		local who = plate:Ruler("who", function(p) return Name(p, 11) end)
		local need = 0
		for _, line in ipairs(lines) do
			local across = line.chip and (Wide(who, line.chip.who) + 5 + Wide(small, line.chip.text))
				or (Lead(name, line.name) + 6 + Wide(small, line.summary))
			need = math.max(need, LIST_L + 23 + across + LIST_R)
		end
		return WIDTH, "Results", Count(#found, "item"), "", plate:Least(need, 11 + 18)
	end
end

do
	local wing, plate = {}, nil
	Views.Wings.room = wing
	local HEAD = 40                -- height above the rows: two lines and a rule
	local ROW = 28
	local PIC = 22
	local KEY = { w = 54, h = 20 }  -- the Drop key in the head
	local KIND = { "Junk", "Plain materials", "Outgrown gear" }
	local shown = {}               -- the rows as last listed, captions among them
	local picked                   -- { bag, slot, id } of the row you picked
	local at = 1                   -- the pick's index in the list, used once it's gone

	local function Items()
		local out = {}
		for _, thing in ipairs(shown) do
			if not thing.caption then out[#out + 1] = thing end
		end
		return out
	end

	-- Returns the picked row if it's still there. If it's gone, the row now at its index. Otherwise the cheapest.
	local function Picked()
		local items = Items()
		for index, entry in ipairs(items) do
			if picked and entry.bag == picked[1] and entry.slot == picked[2] and entry.id == picked[3] then
				at = index
				return entry
			end
		end
		return items[math.min(at, #items)] or items[1]
	end

	local function Pick(entry)
		picked = entry and { entry.bag, entry.slot, entry.id } or nil
		if plate then plate.list:Refresh() end
		if ns.Window.Point then
			local now = Picked()
			ns.Window.Point(now and now.bag, now and now.slot)
		end
		if wing.Head then wing.Head() end
	end

	local function Vendor() return MerchantFrame ~= nil and MerchantFrame:IsShown() end

	local function Make(row)
		row:EnableMouse(true)
		row.fill = row:CreateTexture(nil, "BACKGROUND")
		row.fill:SetAllPoints()
		UI.Paint(row.fill, C.row)
		row.fill:Hide()
		row.pick = row:CreateTexture(nil, "BACKGROUND", nil, 1)
		row.pick:SetAllPoints()
		UI.Paint(row.pick, C.pick)
		row.edges = {}
		for i, side in ipairs({ "TOP", "BOTTOM" }) do
			local t = row:CreateTexture(nil, "BORDER")
			t:SetPoint(side .. "LEFT")
			t:SetPoint(side .. "RIGHT")
			t:SetHeight(1)
			UI.Paint(t, C.hot, 0.8)
			row.edges[i] = t
		end
		-- Marks what has to go for the room asked.
		row.lead = row:CreateTexture(nil, "ARTWORK")
		row.lead:SetPoint("TOPLEFT", 0, -3)
		row.lead:SetPoint("BOTTOMLEFT", 0, 3)
		row.lead:SetWidth(2)
		UI.Paint(row.lead, C.alert)
		row.pic = Pic(row)
		row.pic:SetSize(PIC, PIC)
		row.pic:SetPoint("LEFT", 6, 0)
		row.worth = Rounded(row, 11)
		row.worth:SetPoint("TOPRIGHT", -4, -3)
		row.name = UI.Text(row, "", UI.TYPE.body, true)
		row.name:SetPoint("TOPLEFT", row.pic, "TOPRIGHT", 6, 2)
		row.name:SetPoint("RIGHT", row.worth, "LEFT", -6, 0)
		row.name:SetWordWrap(false)
		row.name.shortens = true
		row.each = Rounded(row, 10, C.dim)
		row.each:SetPoint("BOTTOMLEFT", row.pic, "BOTTOMRIGHT", 6, -1)
		row.caption = UI.Text(row, "", UI.TYPE.small, true, C.dim)
		row.caption:SetPoint("BOTTOMLEFT", 6, 5)
		row.total = Rounded(row, 10, C.dim)
		row.total:SetPoint("BOTTOMRIGHT", -4, 5)
		row.rule = row:CreateTexture(nil, "ARTWORK")
		row.rule:SetPoint("BOTTOMLEFT", 6, 2)
		row.rule:SetPoint("BOTTOMRIGHT", -4, 2)
		row.rule:SetHeight(1)
		UI.Paint(row.rule, C.border, UI.RULE.faint)
		row:SetScript("OnEnter", function(self)
			local entry = self.entry
			if not entry then return end
			self.fill:Show()
			-- Anchor the tooltip off the slot's corner so the list and the bags stay in view.
			if ns.Window.Point then ns.Window.Point(entry.bag, entry.slot) end
			ns.Window.TipAt(self, entry.bag, entry.slot)
		end)
		row:SetScript("OnLeave", function(self)
			self.fill:Hide()
			GameTooltip:Hide()
			local now = Picked()
			if ns.Window.Point then ns.Window.Point(now and now.bag, now and now.slot) end
		end)
		row:SetScript("OnMouseUp", function(self, button)
			if button == "LeftButton" and self.entry then Pick(self.entry) end
		end)
	end

	-- The line under an item's name.
	local function Each(thing)
		if thing.over then return "Its quest is done" end
		if thing.count > 1 then
			return ("%d \195\151 %s each"):format(thing.count, ns.Room.Coins(math.floor(thing.value / thing.count)))
		end
		if thing.tier == 3 then return "Worse than what you wear" end
		return thing.value > 0 and "One" or "No vendor buys it"
	end

	local function Fill(row, thing)
		local caption = thing.caption ~= nil
		row.entry = not caption and thing or nil
		row.heading = caption
		row:EnableMouse(not caption)
		row.caption:SetShown(caption)
		row.total:SetShown(caption)
		row.rule:SetShown(caption)
		for _, part in ipairs({ row.pic, row.pic.count, row.name, row.worth, row.each }) do part:SetShown(not caption) end
		if caption then
			row.caption:SetText(thing.caption:upper())
			row.total:SetText(ns.Room.Coins(thing.value))
			row.lead:Hide()
			row.pick:Hide()
			for _, t in ipairs(row.edges) do t:Hide() end
			row.fill:Hide()
			return
		end
		row.pic:Set(thing.id, thing.count)
		row.name:SetText(thing.name or ("item " .. tostring(thing.id)))
		QualityColor(row.name, thing.quality)
		row.worth:SetText(ns.Room.Coins(thing.value))
		row.each:SetText(Each(thing))
		row.lead:SetShown(thing.lead == true)
		local now = Picked()
		local on = now == thing
		row.pick:SetShown(on)
		for _, t in ipairs(row.edges) do t:SetShown(on) end
	end

	-- Picks up the listed item and destroys it, or sells it at a vendor. Never in combat: our pickup makes the game
	-- show empty action bar buttons, which it can't do in combat.
	local function Act()
		local entry = Picked()
		if not entry or C_Container.GetContainerItemID(entry.bag, entry.slot) ~= entry.id then return end
		if Vendor() then
			C_Container.UseContainerItem(entry.bag, entry.slot)
			return
		end
		if InCombatLockdown() then return end
		ClearCursor()
		C_Container.PickupContainerItem(entry.bag, entry.slot)
		local kind, id = GetCursorInfo()
		if kind == "item" and id == entry.id then DeleteCursorItem() else ClearCursor() end
	end

	function wing.Build(parent)
		plate = Shell(parent, ROW, Make, Fill)
		wing.frame = plate
		plate.none:ClearAllPoints()
		plate.none:SetPoint("TOPLEFT", 10, -(HEAD + 4))
		plate.none:SetPoint("RIGHT", plate, "RIGHT", -10, 0)
		plate.noneTop = HEAD + 4
		plate.list:ClearAllPoints()
		plate.list:SetPoint("TOPLEFT", 6, -HEAD)
		plate.list:SetPoint("RIGHT", plate, "RIGHT", -3, 0)
		plate.key = UI.Button(plate, "Drop", KEY.w, Act)
		plate.key:SetHeight(KEY.h)
		plate.key:SetPoint("TOPRIGHT", -6, -(HEAD - KEY.h) / 2 + 1)
		plate.key:HookScript("OnEnter", function(self)
			local entry = Picked()
			if not entry then return end
			local what = entry.count > 1 and ("%s \195\151%d"):format(entry.name or "it", entry.count) or (entry.name or "it")
			UI.Tip(self, Vendor() and "Sell" or "Drop", (Vendor() and "Sells %s for %s." or "Destroys %s, worth %s."):format(what,
				ns.Room.Coins(entry.value)), { side = "TOP" })
		end)
		plate.key:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		-- One line each, never wrapped. Another addon's reason gets cut at the wing's edge.
		plate.why = UI.Text(plate, "", UI.TYPE.body, true, C.alert)
		plate.why:SetPoint("TOPLEFT", 8, -7)
		plate.why:SetPoint("RIGHT", plate.key, "LEFT", -6, 0)
		plate.why:SetJustifyH("LEFT")
		plate.why:SetWordWrap(false)
		plate.why.shortens = true
		plate.how = Rounded(plate, 10.5, C.dim)
		plate.how:SetPoint("TOPLEFT", 8, -22)
		plate.how:SetPoint("RIGHT", plate.key, "LEFT", -6, 0)
		plate.how:SetJustifyH("LEFT")
		plate.how:SetWordWrap(false)
		local rule = plate:CreateTexture(nil, "ARTWORK")
		rule:SetPoint("TOPLEFT", 6, -(HEAD - 3))
		rule:SetPoint("TOPRIGHT", -6, -(HEAD - 3))
		rule:SetHeight(1)
		UI.Paint(rule, C.border, UI.RULE.faint)
		plate:HookScript("OnHide", function()
			picked, at = nil, 1
			if ns.Window.Point then ns.Window.Point(nil) end
		end)
	end

	-- On a gamepad, focus starts on Drop. The cheapest is already picked, so one press makes room.
	function wing.PadFirst() return plate and plate.key end

	-- The head says what the key will do to the picked row. Drop is off during combat.
	function wing.Head()
		local entry = Picked()
		local vendor = Vendor()
		local fight = not vendor and InCombatLockdown()
		plate.key:SetLabel(vendor and "Sell" or "Drop")
		plate.key:SetUsable(entry ~= nil and not fight, fight and "Not in a fight." or "Nothing is safe to drop.")
		if entry then
			plate.how:SetText(vendor and "Click a row, then Sell." or "Click a row, then Drop.")
		end
	end

	function wing.Show(_, _, _, rows)
		local room = ns.Room
		if not room then
			shown = {}
			plate:List(shown, "", rows, HEAD)
			return WIDTH, "Make room", "", "", { 0, 11 + HEAD + ROW }
		end
		local things, why, how, pressing = room.Told()
		-- Room.lua ranks the kinds.
		shown = {}
		local total, head = 0, nil
		for _, entry in ipairs(things) do
			if not head or entry.tier ~= head.tier then
				head = { caption = KIND[entry.tier] or "Other", tier = entry.tier, value = 0 }
				shown[#shown + 1] = head
			end
			head.value = head.value + entry.value
			total = total + entry.value
			shown[#shown + 1] = entry
		end
		plate.why:SetText(why)
		plate.how:SetText(how)
		UI.Ink(plate.how, pressing and C.alert or C.dim)
		plate:List(shown, "Nothing is safe to drop. It's all quest items, soulbound, in use or worth more than a vendor pays.", rows, HEAD)
		wing.Head()
		local now = Picked()
		if ns.Window.Point then ns.Window.Point(now and now.bag, now and now.slot) end
		local count = #things
		-- Least: the head's lines (the reason may shorten) beside the key; each item's name (it may too) beside its
		-- worth, and the line under it; each kind's caption beside its sum.
		local need = 8 + math.max(Lead(plate.why, why), Wide(plate.how, plate.how:GetText())) + 6 + KEY.w + 6
		local name = plate:Ruler("name", function(p) return UI.Text(p, "", UI.TYPE.body, true) end)
		local worth = plate:Ruler("worth", function(p) return Rounded(p, 11) end)
		local small = plate:Ruler("small", function(p) return Rounded(p, 10) end)
		local caption = plate:Ruler("caption", function(p) return UI.Text(p, "", UI.TYPE.small, true) end)
		for _, thing in ipairs(shown) do
			local across = thing.caption and (Wide(caption, thing.caption:upper()) + GAP + Wide(small, ns.Room.Coins(thing.value)))
				or (PIC + 6 + math.max(Lead(name, thing.name or "item") + 6 + Wide(worth, ns.Room.Coins(thing.value)), Wide(small, Each(thing))))
			need = math.max(need, LIST_L + 6 + across + 4 + LIST_R)
		end
		return WIDTH, "Make room", count == 0 and "" or Count(count, "item"), count == 0 and "" or ns.Room.Coins(total),
			plate:Least(need, 11 + HEAD + ROW)
	end
end
