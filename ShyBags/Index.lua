-- Every item by character and place. Built lazily from the store and kept in memory only.
--   entry = { guid, source, item, id, count, name, bound, quest, starter, at, exp }
--   source is "bags", "keys", "bank", "mail" or "auction". exp is the earliest expiry (mail, auctions).

local ADDON, ns = ...
local Store = ns.Store

local Index = {}
ns.Index = Index

local KEYS = Enum.BagIndex.Keyring
-- Entries are kept by part, so a scan rebuilds only the part it read.
-- guid -> { all = every part's entries in order, [part] = entries }. A missing part or `all` is rebuilt on demand.
local PARTS = { "bags", "bank", "mail", "auctions" }
local PART = { bags = "bags", bank = "bank", mail = "mail", auctions = "auctions", sent = "mail" }   -- a scan's source -> its part
local byChar = {}

local function Add(entries, found, guid, source, slot, at, exp)
	local item, count, flags, name = Store.Unpack(slot)
	if not item then return end
	local entry = found[item]
	if not entry then
		entry = { guid = guid, source = source, item = item, id = Store.ItemID(item), count = 0, name = name, at = at,
			bound = flags:find("b", 1, true) ~= nil, quest = flags:find("[qs]") ~= nil, starter = flags:find("s", 1, true) ~= nil }
		found[item] = entry
		entries[#entries + 1] = entry
	end
	entry.count = entry.count + count
	if exp and (not entry.exp or exp < entry.exp) then entry.exp = exp end
end

local function Build(guid, c, part)
	local entries = {}
	if part == "bags" then
		local bags, keys = {}, {}
		for bag, list in pairs(c.bags or {}) do
			if type(list) == "table" then
				local key = bag == KEYS
				for _, slot in ipairs(list) do Add(entries, key and keys or bags, guid, key and "keys" or "bags", slot, c.bags.at) end
			end
		end
	elseif part == "bank" then
		local found = {}
		for _, list in pairs(c.bank or {}) do
			if type(list) == "table" then
				for _, slot in ipairs(list) do Add(entries, found, guid, "bank", slot, c.bank.at) end
			end
		end
	elseif part == "mail" then
		local found = {}
		for _, row in ipairs(c.mail and c.mail.rows or {}) do
			for _, slot in ipairs(row.items) do Add(entries, found, guid, "mail", slot, c.mail.at, row.exp) end
		end
	else
		local found = {}
		for _, auction in ipairs(c.auctions or {}) do
			if not auction.sold then
				Add(entries, found, guid, "auction", Store.Pack(auction.item, auction.n), c.auctions.at, auction.exp)
			end
		end
	end
	return entries
end

local NONE = {}
local function Kept(guid)
	local kept = byChar[guid]
	if not kept then
		kept = {}
		byChar[guid] = kept
	end
	return kept
end

local function Part(guid, part)
	local kept = Kept(guid)
	local entries = kept[part]
	if not entries then
		local c = Store.Char(guid)
		entries = c and Build(guid, c, part) or NONE
		kept[part] = entries
	end
	return entries
end

function Index.Of(guid)
	local kept = Kept(guid)
	local all = kept.all
	if not all then
		all = {}
		for _, part in ipairs(PARTS) do
			for _, e in ipairs(Part(guid, part)) do all[#all + 1] = e end
		end
		kept.all = all
	end
	return all
end

function Index.All()
	local all = {}
	for _, entry in ipairs(Store.List()) do
		for _, e in ipairs(Index.Of(entry.guid)) do all[#all + 1] = e end
	end
	return all
end

-- A part's entries by item, cached per list. A part gets a new list whenever what it holds changes.
local idsOf = setmetatable({}, { __mode = "k" })   -- entries -> item id -> its entries
local function ById(entries)
	local by = idsOf[entries]
	if not by then
		by = {}
		for _, e in ipairs(entries) do
			if e.id then
				local list = by[e.id]
				if not list then
					list = {}
					by[e.id] = list
				end
				list[#list + 1] = e
			end
		end
		idsOf[entries] = by
	end
	return by
end

local byte = string.byte
local ZERO, NINE, SEMI = 48, 57, 59
local function ParseItemID(text)
	if type(text) ~= "string" then return nil end
	local b = byte(text, 1)
	if not b or b < ZERO or b > NINE then return nil end
	local id, i = 0, 1
	repeat
		id = id * 10 + b - ZERO
		i = i + 1
		b = byte(text, i)
	until not b or b < ZERO or b > NINE
	return id, i
end

local function ParseSlot(slot)
	local id, i = ParseItemID(slot)
	if not id then return nil end
	local b = byte(slot, i)
	while b and b ~= SEMI do
		i = i + 1
		b = byte(slot, i)
	end
	if b ~= SEMI then return nil end
	i = i + 1
	b = byte(slot, i)
	if not b or b < ZERO or b > NINE then return nil end
	local n = 0
	repeat
		n = n * 10 + b - ZERO
		i = i + 1
		b = byte(slot, i)
	until not b or b < ZERO or b > NINE
	return id, n
end

-- item -> count per bag list. A bag that reads the same keeps its old list (Scan.lua), so it isn't recounted.
local counted = setmetatable({}, { __mode = "k" })
local COUNTED = { "bags", "bank" }   -- counted per bag list
local function Counts(list)
	local counts = counted[list]
	if not counts then
		counts = {}
		for _, slot in ipairs(list) do
			local id, n = ParseSlot(slot)
			if id then counts[id] = (counts[id] or 0) + n end
		end
		counted[list] = counts
	end
	return counts
end

-- Counts one item over bag lists: the key ring when keys is true, every other bag when not.
local function InBags(bags, id, keys)
	local n = 0
	for bag, list in pairs(bags or NONE) do
		if type(list) == "table" and (bag == KEYS) == keys then n = n + (Counts(list)[id] or 0) end
	end
	return n
end

-- Returns the total and { guid, char, name, bags, keys, bank, mail, auction, at } per character.
-- Bags and bank use the bag counts. Mail and auctions are few and rarely read, so they use their entries.
local AWAY = { "mail", "auctions" }
function Index.Count(id)
	local total, places = 0, {}
	for _, entry in ipairs(Store.List()) do
		local c, place = entry.char, nil
		local bags, keys = InBags(c.bags, id, false), InBags(c.bags, id, true)
		local bank = InBags(c.bank, id, false)
		if bags + keys + bank > 0 then
			place = { guid = entry.guid, char = c, name = Store.Name(c), bags = bags, keys = keys, bank = bank, mail = 0, auction = 0 }
			if bags + keys > 0 then place.at = c.bags.at end
			if bank > 0 and c.bank.at and (not place.at or c.bank.at < place.at) then place.at = c.bank.at end
			total = total + bags + keys + bank
		end
		for _, part in ipairs(AWAY) do
			for _, e in ipairs(ById(Part(entry.guid, part))[id] or NONE) do
				place = place or { guid = entry.guid, char = c, name = Store.Name(c), bags = 0, keys = 0, bank = 0, mail = 0, auction = 0 }
				place[e.source] = place[e.source] + e.count
				if e.at and (not place.at or e.at < place.at) then place.at = e.at end
				total = total + e.count
			end
		end
		if place then places[#places + 1] = place end
	end
	return total, places
end

-- For other addons.
function ns.T:Count(id)
	return Index.Count(id)
end

-- For other addons. item -> count in this character's mailbox (with letters from alts not yet seen) or bank, as
-- last read. One shared table per place, rewritten on each read. Don't keep or change it.
local held, stale = { bank = {}, mail = {} }, { bank = true, mail = true }
local function Held(source)
	local counts = held[source]
	if stale[source] then
		stale[source] = false
		wipe(counts)
		if source == "bank" then
			local c = Store.Me()
			for _, list in pairs(c and c.bank or NONE) do
				if type(list) == "table" then
					for id, n in pairs(Counts(list)) do counts[id] = (counts[id] or 0) + n end
				end
			end
		else
			local c = Store.Me()
			for _, row in ipairs(c and c.mail and c.mail.rows or NONE) do
				for _, slot in ipairs(row.items or NONE) do
					local id, n = ParseSlot(slot)
					if id then counts[id] = (counts[id] or 0) + n end
				end
			end
		end
	end
	return counts
end

function ns.T:Mailed()
	return Held("mail")
end

function ns.T:Banked()
	return Held("bank")
end

-- For other addons. Totals over your characters on this realm, each kept until ShyBags reads something again.
--   :Gold()          { hand, mail, sold, chars }: copper carried, waiting in mailboxes, and from auctions sold
--   :Currency(id)    how many of a currency they hold
--   :Total(ids)      how many of these items they hold, everywhere ShyBags reads (ids: a set, { [itemID] = true })
local stamp, itemStamp = 0, 0
local gold, goldAt
local currencies, currenciesAt = {}, nil
local totals = setmetatable({}, { __mode = "k" })   -- ids -> { at = stamp, n }

function ns.T:Gold()
	if goldAt ~= stamp then
		gold = gold or {}
		gold.hand, gold.mail, gold.sold, gold.chars = 0, 0, 0, 0
		for _, entry in ipairs(Store.List()) do
			local c = entry.char
			if not c.skip then
				local mail, sold = ns.Ledger.Waiting(c)
				gold.hand, gold.mail, gold.sold = gold.hand + (c.money or 0), gold.mail + mail, gold.sold + sold
				gold.chars = gold.chars + 1
			end
		end
		goldAt = stamp
	end
	return gold
end

-- For other addons. A currency by character, most first. Returns the total and { { name, class, n } }.
function ns.T:CurrencyBy(id)
	local total, rows = 0, {}
	for _, entry in ipairs(Store.List()) do
		local c = entry.char
		local n = not c.skip and c.currencies and c.currencies[id]
		if n and n > 0 then
			total = total + n
			rows[#rows + 1] = { name = Store.Name(c), class = c.class, n = n }
		end
	end
	table.sort(rows, function(a, b) return a.n > b.n end)
	return total, rows
end

function ns.T:Currency(id)
	if currenciesAt ~= stamp then
		wipe(currencies)
		for _, entry in ipairs(Store.List()) do
			if not entry.char.skip then
				for each, n in pairs(entry.char.currencies or NONE) do currencies[each] = (currencies[each] or 0) + n end
			end
		end
		currenciesAt = stamp
	end
	return currencies[id] or 0
end

function ns.T:Total(ids)
	local kept = totals[ids]
	if kept and kept.at == itemStamp then return kept.n end
	local n = 0
	for _, entry in ipairs(Store.List()) do
		local c = entry.char
		for _, list in pairs(c.bags or NONE) do
			if type(list) == "table" then
				for id, count in pairs(Counts(list)) do
					if ids[id] then n = n + count end
				end
			end
		end
		for _, list in pairs(c.bank or NONE) do
			if type(list) == "table" then
				for id, count in pairs(Counts(list)) do
					if ids[id] then n = n + count end
				end
			end
		end
		if c.mail and c.mail.rows then
			for _, row in ipairs(c.mail.rows) do
				for _, slot in ipairs(row.items or NONE) do
					local id, count = ParseSlot(slot)
					if id and ids[id] then n = n + count end
				end
			end
		end
		if c.auctions then
			for _, auction in ipairs(c.auctions) do
				if not auction.sold then
					local id = ParseItemID(auction.item)
					if id and ids[id] then n = n + (auction.n or 1) end
				end
			end
		end
	end
	if kept then
		kept.at, kept.n = itemStamp, n
	else
		totals[ids] = { at = itemStamp, n = n }
	end
	return n
end

-- These hold no items. The totals change but item counts stay.
local NO_ITEMS = { money = true, currency = true, ledger = true, professions = true }
Shy:On("SHY_BAGS_SCANNED", function(guid, source)
	stamp = stamp + 1
	if NO_ITEMS[source] then return end
	itemStamp = itemStamp + 1
	local part = PART[source]
	if source == "sent" then
		-- A sent letter lands in another character's mailbox. We don't know which, so every mailbox is recounted.
		for _, kept in pairs(byChar) do kept.mail, kept.all = nil, nil end
	elseif part and byChar[guid] then
		byChar[guid][part], byChar[guid].all = nil, nil
	else
		byChar[guid] = nil
	end
	if guid == Store.Guid() then
		if part then
			if stale[part] ~= nil then stale[part] = true end
		else
			stale.bank, stale.mail = true, true
		end
	else
		-- Your own bags and bank get new lists as they change (Scan.lua). Another character's are recounted in full.
		local c = Store.Char(guid)
		for _, place in ipairs(COUNTED) do
			for _, list in pairs(c and c[place] or NONE) do
				if type(list) == "table" then counted[list] = nil end
			end
		end
	end
end)
