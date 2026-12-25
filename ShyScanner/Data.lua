-- Reads rare creatures from Data/Creatures.lua when they're needed, so zones you never visit cost no tables.
--
-- The data is a list of strings sorted by creature ID, with one creature per line:
--   id^name^min level^max level^rank^side^display^drops^places^paths
--   side     factions it's friendly to: "A", "H" or both
--   drops    item:quality:chance, separated by commas. chance is a percent and can be missing. An "s" after it means
--            the item starts a quest
--   places, paths   map:XXXXYYYYXXXXYYYY..., in ten-thousandths of the map, separated by semicolons

local _, ns = ...

local D = {}
ns.Data = D

local data = ns.data or {}
local chunks = data.creatures or {}
local firstIds                    -- first creature ID of each string chunk
local cache = {}                  -- npcID -> parsed creature, or false when there's no record
local byMap = {}                  -- uiMapID -> list of parsed creatures
local byName = {}                 -- uiMapID -> { [lowerName] = creature }

local RANKS = { [1] = "elite", [2] = "rare elite", [3] = "boss", [4] = "rare" }

local function BuildChunkIndex()
	firstIds = {}
	for i, chunk in ipairs(chunks) do
		firstIds[i] = tonumber(chunk:match("^(%d+)%^")) or 0
	end
end

local function FindRaw(id)
	if not firstIds then BuildChunkIndex() end
	local lo, hi, at = 1, #firstIds, nil
	while lo <= hi do
		local mid = math.floor((lo + hi) / 2)
		if firstIds[mid] <= id then
			at, lo = mid, mid + 1
		else
			hi = mid - 1
		end
	end
	local chunk = at and chunks[at]
	if not chunk then return nil end
	local prefix = "\n" .. id .. "^"
	local pos
	if chunk:sub(1, #prefix - 1) == prefix:sub(2) then
		pos = #prefix
	else
		local start = chunk:find(prefix, 1, true)
		if not start then return nil end
		pos = start + #prefix
	end
	local lineEnd = chunk:find("\n", pos, true)
	return chunk:sub(pos, lineEnd and (lineEnd - 1) or #chunk)
end

local function ParseCoords(raw)
	if not raw or raw == "" then return nil end
	local out = {}
	for group in raw:gmatch("[^;]+") do
		local mapStr, digits = group:match("^(%d+):(%d+)$")
		local map = tonumber(mapStr)
		if map and digits and #digits >= 8 then
			local pts = out[map]
			if not pts then
				pts = {}
				out[map] = pts
			end
			for i = 1, #digits - 7, 8 do
				pts[#pts + 1] = tonumber(digits:sub(i, i + 3)) / 10000
				pts[#pts + 1] = tonumber(digits:sub(i + 4, i + 7)) / 10000
			end
		end
	end
	return out
end

local function ParseDrops(raw)
	if not raw or raw == "" then return nil end
	local out = {}
	for part in raw:gmatch("[^,]+") do
		local itemStr, qualStr, rest = part:match("^(%d+):(%d+):?(.*)$")
		local item = tonumber(itemStr)
		if item then
			local starter = rest and rest:find("s", 1, true) ~= nil
			local chance = rest and tonumber(rest:match("^(%d+)")) or nil
			out[#out + 1] = { id = item, quality = tonumber(qualStr) or 1, chance = chance, starter = starter or nil }
		end
	end
	return #out > 0 and out or nil
end

function D.LevelText(c)
	local hi = c and (c.maxLevel or 0) or 0
	local lo = c and (c.minLevel and c.minLevel > 0 and c.minLevel or hi) or 0
	if hi <= 0 then return nil end
	local lvl = lo == hi and tostring(hi) or (lo .. "-" .. hi)
	local rank = RANKS[c.rank]
	return "Level " .. lvl .. (rank and (" " .. rank) or "")
end

function D.ShortLevel(c)
	local hi = c and (c.maxLevel or 0) or 0
	if hi <= 0 then return nil end
	local lo = c.minLevel and c.minLevel > 0 and c.minLevel or hi
	local lvl = lo == hi and tostring(hi) or (lo .. "-" .. hi)
	if c.rank == 2 or c.rank == 1 or c.rank == 3 then lvl = lvl .. "+" end
	return lvl
end

function D.Creature(id)
	if not id then return nil end
	local hit = cache[id]
	if hit ~= nil then return hit or nil end
	local raw = FindRaw(id)
	if not raw then
		cache[id] = false
		return nil
	end
	local name, minL, maxL, rank, side, display, drops, places, paths =
		raw:match("^([^%^]*)%^([^%^]*)%^([^%^]*)%^([^%^]*)%^([^%^]*)%^([^%^]*)%^([^%^]*)%^([^%^]*)%^?(.*)$")
	local c = {
		id = id,
		name = name,
		minLevel = tonumber(minL) or 0,
		maxLevel = tonumber(maxL) or 0,
		rank = tonumber(rank) or 4,
		side = side ~= "" and side or nil,
		display = tonumber(display),
		drops = ParseDrops(drops),
		places = ParseCoords(places),
		paths = ParseCoords(paths),
		kind = "rare",
	}
	cache[id] = c
	return c
end

-- False for a creature that's friendly to your faction, like a rare NPC in a town.
function D.HostileToPlayer(c)
	if not c or not c.side then return true end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	if issecretvalue(faction) or type(faction) ~= "string" then return true end
	local letter = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
	if not letter then return true end
	return not c.side:find(letter, 1, true)
end

function D.ByMap(map)
	if not map then return {} end
	local list = byMap[map]
	if list then return list end
	list = {}
	local raw = data.byMap and data.byMap[map]
	if raw then
		for idStr in raw:gmatch("%d+") do
			local c = D.Creature(tonumber(idStr))
			if c then list[#list + 1] = c end
		end
	end
	byMap[map] = list
	return list
end

function D.ByName(map)
	if not map then return {} end
	local tbl = byName[map]
	if tbl then return tbl end
	tbl = {}
	for _, c in ipairs(D.ByMap(map)) do
		if c.name then tbl[c.name:lower()] = c end
	end
	byName[map] = tbl
	return tbl
end

function D.Wipe()
	wipe(cache)
	wipe(byMap)
	wipe(byName)
end

if Shy.Memory then
	Shy.Memory.Cache("scanner: creatures", D.Wipe, function()
		local n = 0
		for _, v in pairs(cache) do if v then n = n + 1 end end
		return n
	end)
end
