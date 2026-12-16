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
--   K.Priced(item)     a thing's price may have moved: what holds it is reckoned again if its value did
--   K.Recheck()        every price may have moved (a scan, a setting): each value looked at again, the same way
--   K.Seen(id)         your own corpses of a creature changed
--   K.Stale()          everything reckoned again
--   K.Stamp()          moves when a worth kept changes: an answer weighed by the same stamp holds

local ADDON, ns = ...
local T = ns.T

local K = {}
ns.Worth = K

local SCALE = 10000          -- the data's chances are in hundredths of a percent
local TRUST = 20             -- corpses of your own that weigh as much as the data's word
local loot = ns.loot or { creatures = {}, tables = {}, items = {} }
local creatures, tables, items = {}, {}, {}
local stamp = 0
local values = {}            -- thing -> copper (0: none), as last reckoned
local rolls = {}             -- table -> copper a roll
local worths = {}            -- creature -> copper a kill
-- Who reads what, learned as each worth is reckoned: a thing's tables and creatures, and a table's creatures.
local inTables, inCreatures, rolledBy = {}, {}, {}
local kept = 0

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
			c = { coin = tonumber(coin) or 0, respawn = tonumber(respawn) or 300, drops = Drops(drops), tables = {} }
			for _, roll in ipairs(Drops(rolled, true)) do
				c.tables[#c.tables + 1] = { table = roll.item, chance = roll.chance, times = roll.count }
			end
		end
		creatures[id] = c or false
	end
	return c or nil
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

local function Value(item)
	local copper = values[item]
	if copper == nil then
		copper = ns.Prices.Value(item) or 0
		values[item] = copper
		kept = kept + 1
	end
	return copper
end

local function Note(by, key, who)
	local set = by[key]
	if not set then
		set = {}
		by[key] = set
	end
	set[who] = true
end

local function RollWorth(id)
	local copper = rolls[id]
	if copper then return copper end
	copper = 0
	for _, drop in ipairs(Table(id)) do
		copper = copper + drop.chance * drop.count * Value(drop.item)
		Note(inTables, drop.item, id)
	end
	rolls[id] = copper
	return copper
end

function K.Worth(id)
	local copper = worths[id]
	if copper then return copper end
	local c = K.Creature(id)
	if not c then return nil end
	local made = 0
	for _, drop in ipairs(c.drops) do
		made = made + drop.chance * drop.count * Value(drop.item)
		Note(inCreatures, drop.item, id)
	end
	for _, roll in ipairs(c.tables) do
		made = made + roll.chance * roll.times * RollWorth(roll.table)
		Note(rolledBy, roll.table, id)
	end
	local seen = T.db.seen[id]
	if seen and seen.n and seen.n > 0 then
		local own = 0
		for item, count in pairs(seen.i or {}) do own = own + count * Value(item) end
		made = (made * TRUST + own) / (TRUST + seen.n)
	end
	copper = c.coin + made
	worths[id] = copper
	return copper
end

-- Each value a creature's worth reads, reckoned one at a time while there is time: a creature that drops hundreds of
-- things is worked out over turns, never in one long one.
function K.Ready(id, over)
	if worths[id] then return true end
	local c = K.Creature(id)
	if not c then return true end
	for _, drop in ipairs(c.drops) do
		if values[drop.item] == nil then
			Value(drop.item)
			if over() then return false end
		end
	end
	for _, roll in ipairs(c.tables) do
		if not rolls[roll.table] then
			for _, drop in ipairs(Table(roll.table)) do
				if values[drop.item] == nil then
					Value(drop.item)
					if over() then return false end
				end
			end
		end
	end
	return true
end

-- Each creature's best drops (K.Best), by how many were asked for: kept while its worth is kept, since both read the
-- same values. Shared with every caller: read only.
local bests, bestsKept = {}, 0
local BESTS = 300            -- creatures whose best drops are kept at most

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

function K.Priced(item)
	local was = values[item]
	if was == nil then return end
	local now = ns.Prices.Value(item) or 0
	if now == was then return end
	values[item] = now
	for id in pairs(inTables[item] or {}) do
		if rolls[id] then
			rolls[id] = nil
			for npc in pairs(rolledBy[id] or {}) do Forget(npc) end
		end
	end
	for npc in pairs(inCreatures[item] or {}) do Forget(npc) end
	-- (Your own corpses count it too.)
	for npc in pairs(worths) do
		local seen = T.db.seen[npc]
		if seen and seen.i and seen.i[item] then Forget(npc) end
	end
end

function K.Recheck()
	for item in pairs(values) do K.Priced(item) end
end

function K.Seen(id)
	Forget(id)
end

function K.Stale()
	wipe(values)
	wipe(rolls)
	wipe(worths)
	wipe(bests)
	kept, bestsKept = 0, 0
	stamp = stamp + 1
end

function K.Stamp() return stamp end

if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("farm: what things are worth", K.Stale, function() return kept + bestsKept end)
end

local function ByCopper(a, b)
	if a.copper ~= b.copper then return a.copper > b.copper end
	return a.item < b.item
end

-- (Reckoned once while the creature's worth holds: a list redrawn row by row asks again and again.)
function K.Best(id, most)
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
