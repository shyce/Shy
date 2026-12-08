-- Every item by character and place: built lazily from the store, in memory only.
--   entry = { guid, source, item, id, count, name, bound, quest, starter, at, exp }
--   source is "bags", "keys", "bank", "mail" or "auction"; exp is the earliest expiry (mail, auctions)

local ADDON, ns = ...
local Store = ns.Store

local Index = {}
ns.Index = Index

local KEYS = Enum.BagIndex.Keyring
-- A character's entries are kept by where they are (its bags and key ring, bank, mailbox, auctions), so what a scan
-- read again is built again alone. guid -> { all = every part's entries in that order, [part] = entries }; a part
-- or `all` missing is built again as it is asked for.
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
		-- (The key ring's own entries apart from the bags': `found` by where an item is too.)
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

-- One part of a character's entries.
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

-- A part's entries by item: made once a list (a part's list is made anew when what it holds changes), so counting
-- one item is a look in each part, not a walk through all a character holds.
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

-- What one bag holds, item -> how many: counted once a bag's list. A bag read again is a list of its own, and one
-- that read the same keeps its list (Scan.lua), so a count asks nothing again of the bags that didn't change.
local counted = setmetatable({}, { __mode = "k" })
local COUNTED = { "bags", "bank" }   -- where a character's lists are counted so
local function Counts(list)
	local counts = counted[list]
	if not counts then
		counts = {}
		for _, slot in ipairs(list) do
			local id, n = slot:match("^(%d+)[^;]*;(%d+)")
			if id then
				id = tonumber(id)
				counts[id] = (counts[id] or 0) + tonumber(n)
			end
		end
		counted[list] = counts
	end
	return counts
end

-- How many of an item a character's bags or bank hold, by its bags' counts: bags, keys (KEYS) or the bank's.
local function InBags(bags, id, keys)
	local n = 0
	for bag, list in pairs(bags or NONE) do
		if type(list) == "table" and (bag == KEYS) == keys then n = n + (Counts(list)[id] or 0) end
	end
	return n
end

-- Returns the total and { guid, char, name, bags, keys, bank, mail, auction, at } per character.
-- (Bags and bank by their bags' counts; mail and auctions, few and rarely read, by their entries.)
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

-- For other addons: what this character's mailbox held when it was last read, item -> how many (letters one of
-- your other characters sent, not yet seen arriving, among them); and the same of its bank. One table each,
-- written again when the place is read: not to keep or change.
-- (The bank's from its bags' counts: a bank read again counts only the bags that changed.)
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
			for _, e in ipairs(Part(Store.Guid(), source)) do
				if e.id then counts[e.id] = (counts[e.id] or 0) + e.count end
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

-- For other addons: totals over your characters on this realm, each kept until ShyBags reads something again.
--   :Gold()          { hand, mail, sold, chars }: copper carried, waiting in mailboxes, and from auctions sold
--   :Currency(id)    how many of a currency they hold
--   :Total(ids)      how many of these items they hold, everywhere ShyBags reads (ids: a set, { [itemID] = true })
local stamp = 0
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

-- For other addons: a currency by character, the most first: the total and { { name, class, n } }.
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
	if kept and kept.at == stamp then return kept.n end
	local n = 0
	for _, entry in ipairs(Store.List()) do
		for _, part in ipairs(PARTS) do
			local by = ById(Part(entry.guid, part))
			for id in pairs(ids) do
				for _, e in ipairs(by[id] or NONE) do n = n + e.count end
			end
		end
	end
	if kept then
		kept.at, kept.n = stamp, n
	else
		totals[ids] = { at = stamp, n = n }
	end
	return n
end

-- (Gold, currencies, the ledger and professions hold no items: the totals move, the items stay as counted.)
local NO_ITEMS = { money = true, currency = true, ledger = true, professions = true }
Shy:On("SHY_BAGS_SCANNED", function(guid, source)
	stamp = stamp + 1
	if NO_ITEMS[source] then return end
	local part = PART[source]
	if source == "sent" then
		-- (A letter sent lands in another character's mailbox: which one isn't said, so every mailbox is counted again.)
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
		-- (Your own bags and bank are read into new lists as they change: Scan.lua. Another character's are counted
		-- again whole.)
		local c = Store.Char(guid)
		for _, place in ipairs(COUNTED) do
			for _, list in pairs(c and c[place] or NONE) do
				if type(list) == "table" then counted[list] = nil end
			end
		end
	end
end)
