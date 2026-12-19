-- What a kill is worth: the coin a creature carries and everything it drops, each by how often (Data/Loot.lua), at
-- what you value each thing (Prices.lua). Your own corpses (T.db.seen) weigh in as you loot more of a creature.
-- Each thing's value is kept, and each table's and creature's worth from them. A price that moves lets go of only
-- the worths that hold that thing, and only when its number changed.
--
--   K.Creature(id)     { coin, respawn, drops = { { item, chance, count } }, tables = { { table, chance, times } } } or nil
--   K.Table(id)        a shared table's drops, each given it is rolled once: { { item, chance, count } }
--   K.Item(id)         { sell, quality, bound } from the data, or nil
--   K.Worth(id)        copper a kill brings on average (coin, then loot at your prices), or nil for no creature we know
--   K.Best(id, n)      what brings most of it: { { item, per (how many a kill), copper (a kill's share) } }, best first;
--                      kept while its worth holds and shared: read only
--   K.Ready(id, over)  every value a creature's worth reads, reckoned until over() says the time is up: true once all are
--   K.Priced(item)     a thing's price may have moved: invalidates cached worths if its value changed
--   K.Defer([item])    queues a price/scan check to run lazily when worths are next queried (O(1) on AH bursts)
--   K.Recheck()        every price may have moved (a scan, a setting): each value looked at again, the same way
--   K.Seen(id)         your own corpses of a creature changed
--   K.Stale()          everything reckoned again
--   K.Stamp()          moves when a worth kept changes: an answer weighed by the same stamp holds
--   K.StaleCount()     increments on full K.Stale() resets

local ADDON, ns = ...
local T = ns.T

local K = {}
ns.Worth = K

local SCALE = 10000          -- the data's chances are in hundredths of a percent
local TRUST = 20             -- corpses of your own that weigh as much as the data's word
local byte, find = string.byte, string.find
local B_SEP, B_COLON, B_COMMA, B_ZERO, B_NINE, B_LOWER_B = 94, 58, 44, 48, 57, 98
local loot = ns.loot or { creatures = {}, tables = {}, items = {} }
local creatures, tables, items = {}, {}, {}
local stamp, staleCount = 0, 0
local values = {}            -- thing -> copper (0: none), as last reckoned
local rolls = {}             -- table -> copper a roll
local worths = {}            -- creature -> copper a kill
local pendingItems = {}      -- items queued by K.Defer for lazy price check
local pendingAll, hasPending = false, false
local kept = 0

-- Parses unsigned integer at `pos..stop`; returns number (or nil) and next position.
local function ReadInt(text, pos, stop)
	local n, p = 0, pos
	while p <= stop do
		local b = byte(text, p)
		if b < B_ZERO or b > B_NINE then break end
		n, p = n * 10 + (b - B_ZERO), p + 1
	end
	if p == pos then return nil, pos end
	return n, p
end

-- Returns the byte offsets of the three `^` separators in a creature record (or `len + 1` when absent).
local function CreatureSeps(text, len)
	local s1 = find(text, "^", 1, true)
	if not s1 then return len + 1, len + 1, len + 1 end
	local s2 = find(text, "^", s1 + 1, true)
	if not s2 then return s1, len + 1, len + 1 end
	local s3 = find(text, "^", s2 + 1, true)
	return s1, s2, s3 or (len + 1)
end

-- A record's fields, "a^b^c": the first four.
local function Fields(text)
	return text:match("^([^^]*)%^?([^^]*)%^?([^^]*)%^?([^^]*)")
end

local function Drops(text, whole)
	local out = {}
	for id, chance, count in (text or ""):gmatch("(%d+):(%d+):?(%d*)") do
		local n = tonumber(count)
		out[#out + 1] = { item = tonumber(id), chance = tonumber(chance) / SCALE, count = n and (whole and n or n / 10) or 1 }
	end
	return out
end

function K.Creature(id)
	local c = creatures[id]
	if c == nil then
		local text = loot.creatures[id]
		if text then
			local coin, respawn, drops, rolled = Fields(text)
			local tbls = {}
			if rolled and rolled ~= "" then
				for tid, chance, times in rolled:gmatch("(%d+):(%d+):?(%d*)") do
					tbls[#tbls + 1] = { table = tonumber(tid), chance = tonumber(chance) / SCALE, times = tonumber(times) or 1 }
				end
			end
			c = { coin = tonumber(coin) or 0, respawn = tonumber(respawn) or 300, drops = Drops(drops), tables = tbls }
		end
		creatures[id] = c or false
	end
	return c or nil
end

function K.Respawn(id)
	local text = loot.creatures[id]
	if not text then return 300 end
	local s1 = find(text, "^", 1, true)
	if not s1 then return 300 end
	return ReadInt(text, s1 + 1, #text) or 300
end

-- A shared table's drops, each given the table is rolled once: { { item, chance, count } }.
local function Table(id)
	local t = tables[id]
	if not t then
		t = Drops(loot.tables[id])
		tables[id] = t
	end
	return t
end

K.Table = Table

function K.Item(id)
	local item = items[id]
	if item == nil then
		local text = loot.items[id]
		if text then
			local sell, quality, bound = Fields(text)
			item = { sell = tonumber(sell) or 0, quality = tonumber(quality) or 1, bound = bound == "b" }
		end
		items[id] = item or false
	end
	return item or nil
end

function K.ItemFacts(id)
	local text = loot.items[id]
	if not text then return nil end
	local len = #text
	local sell, p = ReadInt(text, 1, len)
	local quality, bound = 1, false
	if p <= len and byte(text, p) == B_SEP then
		local q, p2 = ReadInt(text, p + 1, len)
		if q then quality = q end
		if p2 <= len and byte(text, p2) == B_SEP and p2 + 1 == len then
			bound = byte(text, p2 + 1) == B_LOWER_B
		end
	end
	return quality, sell or 0, bound
end

local function Value(item)
	local copper = values[item]
	if copper == nil then
		copper = ns.Prices.Value(item) or 0
		values[item] = copper
		kept = kept + 1
	end
	return copper
end

-- Sums "id:chance[:count]" entries in `text[pos..stop]` directly without allocations.
-- When `over` is given, yields `nil` if `over()` trips while priming an uncached item value.
local function SumDrops(text, pos, stop, over)
	local total = 0
	while pos <= stop do
		local id = 0
		local start = pos
		while pos <= stop do
			local b = byte(text, pos)
			if b < B_ZERO or b > B_NINE then break end
			id, pos = id * 10 + (b - B_ZERO), pos + 1
		end
		if pos == start or pos > stop or byte(text, pos) ~= B_COLON then break end
		pos = pos + 1
		local chance = 0
		while pos <= stop do
			local b = byte(text, pos)
			if b < B_ZERO or b > B_NINE then break end
			chance, pos = chance * 10 + (b - B_ZERO), pos + 1
		end
		local mult = 1
		if pos <= stop and byte(text, pos) == B_COLON then
			pos = pos + 1
			local cnt = 0
			local cstart = pos
			while pos <= stop do
				local b = byte(text, pos)
				if b < B_ZERO or b > B_NINE then break end
				cnt, pos = cnt * 10 + (b - B_ZERO), pos + 1
			end
			if pos > cstart then mult = cnt / 10 end
		end
		if pos <= stop and byte(text, pos) == B_COMMA then pos = pos + 1 end
		local v = values[id]
		if v == nil then
			v = Value(id)
			if over and over() then return nil end
		end
		total = total + (chance / SCALE) * mult * v
	end
	return total
end

local function RollWorth(id, over)
	local copper = rolls[id]
	if copper then return copper end
	local text = loot.tables[id]
	if not text then
		rolls[id] = 0
		return 0
	end
	copper = SumDrops(text, 1, #text, over)
	if not copper then return nil end
	rolls[id] = copper
	return copper
end

-- Computes and caches `worths[id]` directly from raw strings. When `over` is provided, stops and returns nil if
-- `over()` trips while priming item values.
local function ComputeWorth(id, over)
	local copper = worths[id]
	if copper then return copper end
	local text = loot.creatures[id]
	if not text then return nil end
	local len = #text
	local sep1, sep2, sep3 = CreatureSeps(text, len)
	local coin = ReadInt(text, 1, sep1 - 1) or 0
	local made = SumDrops(text, sep2 + 1, sep3 - 1, over)
	if not made then return nil end
	local pos = sep3 + 1
	while pos <= len do
		local tbl = 0
		local start = pos
		while pos <= len do
			local b = byte(text, pos)
			if b < B_ZERO or b > B_NINE then break end
			tbl, pos = tbl * 10 + (b - B_ZERO), pos + 1
		end
		if pos == start or pos > len or byte(text, pos) ~= B_COLON then break end
		pos = pos + 1
		local chance = 0
		while pos <= len do
			local b = byte(text, pos)
			if b < B_ZERO or b > B_NINE then break end
			chance, pos = chance * 10 + (b - B_ZERO), pos + 1
		end
		local times = 1
		if pos <= len and byte(text, pos) == B_COLON then
			pos = pos + 1
			local cnt = 0
			local cstart = pos
			while pos <= len do
				local b = byte(text, pos)
				if b < B_ZERO or b > B_NINE then break end
				cnt, pos = cnt * 10 + (b - B_ZERO), pos + 1
			end
			if pos > cstart then times = cnt end
		end
		if pos <= len and byte(text, pos) == B_COMMA then pos = pos + 1 end
		local rw = RollWorth(tbl, over)
		if not rw then return nil end
		made = made + (chance / SCALE) * times * rw
	end
	local seen = T.db.seen[id]
	if seen and seen.n and seen.n > 0 then
		local own = 0
		if seen.i then
			for item, count in pairs(seen.i) do own = own + count * Value(item) end
		end
		made = (made * TRUST + own) / (TRUST + seen.n)
	end
	copper = coin + made
	worths[id] = copper
	return copper
end

local bests, bestsKept = {}, 0
local BESTS = 300            -- creatures whose best drops are kept at most

-- Clears cached roll/creature worths while preserving cached item values (re-summed on demand in sliced turns).
local function InvalidateWorths()
	if next(rolls) ~= nil then wipe(rolls) end
	if next(worths) ~= nil then wipe(worths) end
	if bestsKept > 0 then
		wipe(bests)
		bestsKept = 0
	end
	stamp = stamp + 1
end

-- Applies any price/scan updates deferred from SHY_AUCTION before answering worth or stamp queries.
local function Flush()
	if not hasPending then return end
	hasPending = false
	local moved = false
	if pendingAll then
		pendingAll = false
		if next(pendingItems) ~= nil then wipe(pendingItems) end
		for item, was in pairs(values) do
			local now = ns.Prices.Value(item) or 0
			if now ~= was then
				values[item] = now
				moved = true
			end
		end
	else
		for item in pairs(pendingItems) do
			local was = values[item]
			if was ~= nil then
				local now = ns.Prices.Value(item) or 0
				if now ~= was then
					values[item] = now
					moved = true
				end
			end
		end
		wipe(pendingItems)
	end
	if moved then InvalidateWorths() end
end

function K.Worth(id)
	Flush()
	return ComputeWorth(id)
end

-- Primes item values, shared tables, and the creature's cached worth in one pass, yielding false when `over()` trips.
function K.Ready(id, over)
	Flush()
	if worths[id] or not loot.creatures[id] then return true end
	return ComputeWorth(id, over) ~= nil
end

-- A creature's worth let go: the answers weighed by it are old.
local function Forget(id)
	if worths[id] then
		worths[id] = nil
		stamp = stamp + 1
	end
	if bests[id] then
		bests[id] = nil
		bestsKept = bestsKept - 1
	end
end

-- Queues an auction price or scan update without scanning creatures synchronously during AH bursts.
function K.Defer(item)
	if item then
		if values[item] == nil or pendingAll then return end
		pendingItems[item] = true
		hasPending = true
	elseif kept > 0 then
		pendingAll = true
		hasPending = true
	end
end

function K.Priced(item)
	local was = values[item]
	if was == nil then return false end
	local now = ns.Prices.Value(item) or 0
	if now == was then return false end
	values[item] = now
	InvalidateWorths()
	return true
end

function K.Recheck()
	pendingAll, hasPending = false, false
	if next(pendingItems) ~= nil then wipe(pendingItems) end
	local moved = false
	for item, was in pairs(values) do
		local now = ns.Prices.Value(item) or 0
		if now ~= was then
			values[item] = now
			moved = true
		end
	end
	if moved then InvalidateWorths() end
end

function K.Seen(id)
	Forget(id)
end

function K.Stale()
	pendingAll, hasPending = false, false
	if next(pendingItems) ~= nil then wipe(pendingItems) end
	wipe(values)
	wipe(rolls)
	wipe(worths)
	wipe(bests)
	kept, bestsKept = 0, 0
	stamp = stamp + 1
	staleCount = staleCount + 1
end

function K.Stamp()
	Flush()
	return stamp
end

function K.StaleCount()
	return staleCount
end

if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("farm: what things are worth", K.Stale, function() return kept + bestsKept end)
end

local function ByCopper(a, b)
	if a.copper ~= b.copper then return a.copper > b.copper end
	return a.item < b.item
end

-- (Reckoned once while the creature's worth holds: a list redrawn row by row asks again and again.)
function K.Best(id, most)
	Flush()
	most = most or 5
	local c = K.Creature(id)
	if not c then return {} end
	-- (Its worth reckoned first notes which things it reads, so a price that moves lets this go too.)
	if not worths[id] then K.Worth(id) end
	local byMost = bests[id]
	local list = byMost and byMost[most]
	if list then return list end
	local out = K.BestOf(c, most)
	if worths[id] then
		if not byMost then
			if bestsKept >= BESTS then
				wipe(bests)
				bestsKept = 0
			end
			byMost = {}
			bests[id] = byMost
			bestsKept = bestsKept + 1
		end
		byMost[most] = out
	end
	return out
end

function K.BestOf(c, most)
	local per = {}
	for _, drop in ipairs(c.drops) do per[drop.item] = (per[drop.item] or 0) + drop.chance * drop.count end
	for _, roll in ipairs(c.tables) do
		for _, drop in ipairs(Table(roll.table)) do
			per[drop.item] = (per[drop.item] or 0) + roll.chance * roll.times * drop.chance * drop.count
		end
	end
	local out = {}
	for item, n in pairs(per) do
		local copper = n * Value(item)
		if copper > 0 then out[#out + 1] = { item = item, per = n, copper = copper } end
	end
	table.sort(out, ByCopper)
	for i = #out, (most or 5) + 1, -1 do out[i] = nil end
	return out
end
