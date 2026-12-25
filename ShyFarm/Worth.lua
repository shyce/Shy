-- What a kill is worth on average: the creature's coin, plus each drop's value times how often it drops.
--
-- Drop rates come from Data/Loot.lua, blended with your own loot (T.db.seen). Records are strings:
--   creatures[id]   "coin^respawn^drops^tables"
--   drops           "item:chance[:count],..."    chance in 1/10000, average count in tenths
--   tables          "table:chance[:times],..."   loot tables several creatures share, with whole times
--   items[id]       "sell^quality[^b]"           b: binds on pickup
-- A ranking reads over a thousand of these, so SumDrops and ComputeWorth parse them byte by byte: matching patterns
-- would make garbage for every number.
--
-- Item values, table values and creature worths are cached. A changed item value clears all table values and worths.
--
--   K.Creature(id)     { coin, respawn, drops = { { item, chance, count } }, tables = { { table, chance, times } } }, or
--                      nil for an unknown creature
--   K.Table(id)        a shared table's drops, for one roll: { { item, chance, count } }
--   K.Item(id)         { sell, quality, bound } or nil
--   K.Worth(id)        copper a kill, or nil the same way
--   K.Best(id, n)      the most valuable drops: { { item, per = how many a kill, copper = their value } }. Cached, so
--                      don't change it
--   K.Ready(id, over)  works out a creature's worth in steps. Stops and returns false when over() is true. Call it
--                      again to go on
--   K.Priced(item)     call when an item's price may have changed
--   K.Recheck()        the same for every item
--   K.Defer([item])    the same for one or all, but checks when a worth is next needed. A scan reports many at once
--   K.Seen(id)         call when your own loot from a creature changed
--   K.Stale()          clears everything
--   K.Stamp()          a number that changes whenever a worth may have
--   K.StaleCount()     how many times K.Stale ran

local ADDON, ns = ...
local T = ns.T

local K = {}
ns.Worth = K

local SCALE = 10000          -- a chance of 1 in the data
local TRUST = 20             -- after this many corpses, your own loot counts as much as the data
local byte, find = string.byte, string.find
local B_SEP, B_COLON, B_COMMA, B_ZERO, B_NINE, B_LOWER_B = 94, 58, 44, 48, 57, 98
local loot = ns.loot or { creatures = {}, tables = {}, items = {} }
local creatures, tables, items = {}, {}, {}
local stamp, staleCount = 0, 0
local values = {}            -- item -> copper (0 when unknown)
local rolls = {}             -- table -> copper a roll
local worths = {}            -- creature -> copper a kill
local pendingItems = {}      -- queued by K.Defer
local pendingAll, hasPending = false, false
local kept = 0               -- how many `values`

-- Reads the whole number at `pos`. Returns it (nil without one) and the position after it.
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

-- Returns the positions of the three "^" in a creature's record, or len + 1 for a missing one.
local function CreatureSeps(text, len)
	local s1 = find(text, "^", 1, true)
	if not s1 then return len + 1, len + 1, len + 1 end
	local s2 = find(text, "^", s1 + 1, true)
	if not s2 then return s1, len + 1, len + 1 end
	local s3 = find(text, "^", s2 + 1, true)
	return s1, s2, s3 or (len + 1)
end

-- Splits a record at "^", up to four fields.
local function Fields(text)
	return text:match("^([^^]*)%^?([^^]*)%^?([^^]*)%^?([^^]*)")
end

-- whole: counts are whole numbers, not tenths.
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

-- Seconds. 300 when unknown.
function K.Respawn(id)
	local text = loot.creatures[id]
	if not text then return 300 end
	local s1 = find(text, "^", 1, true)
	if not s1 then return 300 end
	return ReadInt(text, s1 + 1, #text) or 300
end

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

-- The same as K.Item without making a table. Returns quality, vendor price and whether it binds on pickup.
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

-- Returns the average value of the drops in text[pos..stop], or nil if over() came true first. The item values found
-- so far stay cached, so the next call gets further.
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

-- Returns nil for an unknown creature, or if over() came true first (see SumDrops).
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

local bests, bestsKept = {}, 0   -- creature -> [n] = K.Best's list
local BESTS = 300                -- most creatures in `bests`

-- Clears everything worked out from item values, but not the values.
local function InvalidateWorths()
	if next(rolls) ~= nil then wipe(rolls) end
	if next(worths) ~= nil then wipe(worths) end
	if bestsKept > 0 then
		wipe(bests)
		bestsKept = 0
	end
	stamp = stamp + 1
end

-- Does the checks K.Defer queued.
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

function K.Ready(id, over)
	Flush()
	if worths[id] or not loot.creatures[id] then return true end
	return ComputeWorth(id, over) ~= nil
end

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

function K.Best(id, most)
	Flush()
	most = most or 5
	local c = K.Creature(id)
	if not c then return {} end
	-- The list is only cached if the worth is.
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

-- K.Best without the cache. c: from K.Creature.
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
