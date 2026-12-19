-- The farm finder: every creature you could farm, ranked by gold an hour. A kill is worth its coin and everything it
-- drops at your prices (Worth.lua); a camp gives kills as fast as you fight, or as its spawns stand again (ShyQuest's
-- camps, from no one place); the way there, by the flights you know (ShyWay's journeys), is taken out of an hour.
-- A creature is weighed at its camps on your continent; one with none there only if a way there is known (never a
-- farm across the sea you couldn't be led to), and a way not yet known on your continent is reckoned as a run there.
-- Worked out over frames, a few creatures a frame.
--
--   F.Rank([item], [level])  weighs every farm again (only those that drop `item`, given); SHY_FARM ("farms") as it goes.
--                      Asked with nothing changed that it was weighed by (Holds), the farms kept are said at once
--   F.List()           the farms, best first, and how the work stands: "working" | "done" | "missing" (no ShyQuest)
--   F.For([item])      the farms last weighed for `item` (nil: for gold), or nil; and whether a weighing is under way.
--                      Each weighing's answer is kept apart, so the finder and the auction house never undo the other
--     farm = { npc, name, low, high (levels), worth (copper a kill), kills (an hour), gross (copper an hour there),
--              net (copper an hour with the way there), trip (seconds there, or nil), going ("working" while the way
--              is worked out), camp = { map, x, y, continent, north, west, supply }, chance (how many of `item` a kill),
--              items (how many of `item` an hour with the way there) }; for one item, best by how many of it an hour
--   F.Pace()           seconds a kill takes you: your sessions' own, else ShyQuest's; and whether it is your own
--   F.K                the numbers it weighs by

local ADDON, ns = ...
local T = ns.T
local W = ns.Worth

local F = {}
ns.Farms = F

local K = {
	above = 3,       -- levels over yours a creature may be (ShyQuest's own farm rule)
	spread = 5,      -- levels a creature's range may span: wider is one that grows with the zone, its loot a high one's
	fight = 45,      -- seconds a kill takes when your sessions don't say (ShyQuest's FIGHT)
	session = 3600,  -- seconds of farming the way there is spread over
	ask = 25,        -- the best this many by gold an hour there are asked the way to
	show = 15,       -- ... and this many kept
	near = 0.5,      -- camps at least this share as thick as the thickest are asked the way to
	rare = 0.01,     -- for one item: creatures giving under this share of what its best dropper gives are left out
	viable = 0.1,    -- of an item, the least its best dropper gives a kill for creatures to be a way to get it
	budget = 3,      -- ms a frame the weighing takes
	settle = 12,     -- seconds the list waits for the ways there before it is said
	cut = true,      -- the way isn't asked to a farm that can't make the list anyway (Outdone)
	run = 7,         -- yards a second you run, for a way there that isn't known
	detour = 1.4,    -- ... and how much longer than a straight line the way round is taken to be
	fewest = 20,     -- kills your sessions must hold before their pace counts
	quickest = 12,   -- seconds a kill, at the quickest and slowest a pace is taken as
	slowest = 120,
}
F.K = K

local list, state, item = {}, nil, nil
local job                   -- the weighing under way: { i, keys, level, pace, near, away, one (Weigh's table) }
local weighed = {}          -- [item, or 0 for gold] = the farms that weighing found
local asOf = {}             -- ... and the facts they were weighed by (Facts)
local known = 0             -- moves as new ways come to light
local GOLD = 0
local driver = CreateFrame("Frame")
driver:Hide()

local keys                  -- every creature the data has, by ID
local function Keys()
	if not keys then
		keys = {}
		for id in pairs(ns.loot and ns.loot.creatures or {}) do keys[#keys + 1] = id end
		table.sort(keys)
	end
	return keys
end

function F.Pace()
	local seconds, kills = 0, 0
	for _, s in ipairs(ns.char and ns.char.history or {}) do
		local n = math.max(s.kills or 0, s.corpses or 0)
		if n > 0 and (s.catches or 0) == 0 then seconds, kills = seconds + (s.seconds or 0), kills + n end
	end
	if kills < K.fewest then return K.fight, false end
	return math.min(K.slowest, math.max(K.quickest, seconds / kills)), true
end

-- Asking which creatures drop an item reads the data's text directly without substring copies
-- (Data/Loot.lua format: "coin^respawn^drops^rolls", where drops/rolls hold "id:chance[:count]" entries).
local SCALE = 10000                 -- the data's chances are in hundredths of a percent
local byte, sfind = string.byte, string.find
local B_COLON, B_COMMA, B_ZERO, B_NINE = 58, 44, 48, 57

-- Returns the byte range of field `field` (3 = drops, 4 = rolls) in a "^"-separated creature string.
local function FieldSpan(text, field)
	local len = #text
	local s1 = sfind(text, "^", 1, true)
	if not s1 then return 1, 0 end
	local s2 = sfind(text, "^", s1 + 1, true)
	if not s2 then return 1, 0 end
	local s3 = sfind(text, "^", s2 + 1, true)
	if field == 3 then return s2 + 1, (s3 and s3 - 1 or len) end
	if not s3 then return 1, 0 end
	return s3 + 1, len
end

-- Scans "id:chance[:count]" entries in `text[pos..stop]` for `want` without allocating substrings.
local function RateIn(text, pos, stop, want, whole)
	if pos > stop then return 0 end
	local p = pos
	while p <= stop do
		local id, start = 0, p
		while p <= stop do
			local b = byte(text, p)
			if b < B_ZERO or b > B_NINE then break end
			id, p = id * 10 + (b - B_ZERO), p + 1
		end
		if p == start or p > stop or byte(text, p) ~= B_COLON then return 0 end
		p = p + 1
		if id == want then
			local chance = 0
			while p <= stop do
				local b = byte(text, p)
				if b < B_ZERO or b > B_NINE then break end
				chance, p = chance * 10 + (b - B_ZERO), p + 1
			end
			local mult = 1
			if p <= stop and byte(text, p) == B_COLON then
				p = p + 1
				local cnt, cstart = 0, p
				while p <= stop do
					local b = byte(text, p)
					if b < B_ZERO or b > B_NINE then break end
					cnt, p = cnt * 10 + (b - B_ZERO), p + 1
				end
				if p > cstart then mult = whole and cnt or (cnt / 10) end
			end
			return (chance / SCALE) * mult
		end
		local c = sfind(text, ",", p, true)
		if not c or c > stop then return 0 end
		p = c + 1
	end
	return 0
end

-- Which creatures roll each shared table: { [table] = { npc, ... } }, read once without gmatch allocations.
local rollers
local function Rollers()
	if rollers then return rollers end
	rollers = {}
	for npc, text in pairs(ns.loot.creatures) do
		local p, stop = FieldSpan(text, 4)
		while p <= stop do
			local id, start = 0, p
			while p <= stop do
				local b = byte(text, p)
				if b < B_ZERO or b > B_NINE then break end
				id, p = id * 10 + (b - B_ZERO), p + 1
			end
			if p == start or p > stop or byte(text, p) ~= B_COLON then break end
			local who = rollers[id]
			if not who then
				who = {}
				rollers[id] = who
			end
			who[#who + 1] = npc
			local c = sfind(text, ",", p + 1, true)
			if not c or c > stop then break end
			p = c + 1
		end
	end
	return rollers
end

-- The creatures that drop an item, and how many of it a kill gives: { [npc] = per }.
local function Droppers(want)
	local out = {}
	local loot = ns.loot
	local first, after, opens = want .. ":", "," .. want .. ":", "^" .. want .. ":"
	-- Its own drop: a creature whose drops name it.
	for npc, text in pairs(loot.creatures) do
		if sfind(text, after, 1, true) or sfind(text, opens, 1, true) then
			local p, stop = FieldSpan(text, 3)
			local per = RateIn(text, p, stop, want, false)
			if per > 0 then out[npc] = per end
		end
	end
	-- Through a shared table that holds it: every creature that rolls it.
	for id, text in pairs(loot.tables) do
		if sfind(text, after, 1, true) or sfind(text, first, 1, true) == 1 then
			local each = RateIn(text, 1, #text, want, false)
			if each > 0 then
				local list = Rollers()[id]
				if list then
					for i = 1, #list do
						local npc = list[i]
						local p, stop = FieldSpan(loot.creatures[npc], 4)
						local roll = RateIn(loot.creatures[npc], p, stop, id, true)
						if roll > 0 then out[npc] = (out[npc] or 0) + roll * each end
					end
				end
			end
		end
	end
	return out
end

-- The most of an item one kill gives, of every creature that drops it (0: none does). Kept by item.
local most = {}
function F.Most(want)
	local kept = most[want]
	if kept then return kept end
	kept = 0
	if ns.loot then
		for _, per in pairs(Droppers(want)) do kept = math.max(kept, per) end
	end
	most[want] = kept
	return kept
end

-- Whether creatures are a way to get an item: one of them drops it at least once in ten kills.
function F.Farmable(want)
	return F.Most(want) >= K.viable
end

-- Filters camps already measured by Weighed to those on the player's continent (`camp.yards ~= nil`);
-- reuses `buf` when given to avoid transient camp list allocations.
local function Home(camps, buf)
	local home, n
	for i = 1, #camps do
		local camp = camps[i]
		if camp.yards then
			if not home then
				home = buf or {}
				n = 0
			end
			n = n + 1
			home[n] = camp
		end
	end
	if home then
		for i = #home, n + 1, -1 do home[i] = nil end
		return home, false
	end
	return camps, true
end

-- Cached per-creature farm eligibility from ShyQuest in two flat tables (levels packed into low*256 + high).
-- fitName[npc] == false marks creatures that can never be farms (titled, quest givers, or wide level spread).
local fitName, fitLvl, fits = {}, {}, 0
local function Fit(quest, npc)
	local name = fitName[npc]
	if name == nil then
		local qName, low, high, title, quests
		if quest.NpcBrief then
			qName, low, high, _, title, quests = quest:NpcBrief(npc)
		else
			local who = quest:Npc(npc)
			if who then
				qName, low, high, title, quests = who.name, who.minLevel, who.maxLevel, who.title, who.quests
			end
		end
		if not qName or title or quests or (high or 0) - (low or 0) > K.spread then
			fitName[npc] = false
			name = false
		else
			name = qName
			fitName[npc] = name
			fitLvl[npc] = (low or 0) * 256 + (high or 0)
		end
		fits = fits + 1
	end
	if not name then return nil end
	local packed = fitLvl[npc]
	local low = math.floor(packed / 256)
	return name, low, packed - low * 256
end
if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("farm: creatures that could be farms", function()
		wipe(fitName)
		wipe(fitLvl)
		fits = 0
	end, function() return fits end)
end

-- True when creature `npc` is eligible to farm at `level`.
local function Farmer(quest, npc, level)
	local name, low = Fit(quest, npc)
	return name ~= nil and (low or 0) <= level + K.above
end

-- A farm at one of its camps: kills an hour as fast as you fight or as its spawns stand again, whichever is slower.
function F.Camp(farm, camp)
	farm.camp = camp
	farm.kills = 3600 / math.max(farm.pace, farm.respawn / math.max(1, camp.supply))
	farm.gross = farm.kills * farm.worth
	local share = K.session / (K.session + (farm.trip or 0))
	farm.net = farm.gross * share
	if farm.chance then farm.items = farm.kills * farm.chance * share end
end

-- Cached Way.Place handles per camp (weak-keyed so camps GC with ShyQuest's cache) and completed travel times
-- while standing near the same origin with unchanged terrain knowledge.
local campPlace = setmetatable({}, { __mode = "k" })
local tripCache = { by = {}, n = 0, known = -1, stale = -1 }

local function ClearTrips()
	if tripCache.n > 0 then
		wipe(tripCache.by)
		tripCache.n = 0
	end
	tripCache.continent, tripCache.north, tripCache.west = nil, nil, nil
end

local function SyncTripOrigin(facts)
	local stale = W.StaleCount and W.StaleCount() or 0
	if not facts or facts.continent == nil then
		ClearTrips()
		return false
	end
	if tripCache.known == known and tripCache.stale == stale and tripCache.continent == facts.continent
		and tripCache.north ~= nil and ((tripCache.north - facts.north) ^ 2 + (tripCache.west - facts.west) ^ 2) <= 10000 then
		return true
	end
	ClearTrips()
	tripCache.known, tripCache.stale = known, stale
	tripCache.continent, tripCache.north, tripCache.west = facts.continent, facts.north, facts.west
	return true
end

if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("farm: cached trips", ClearTrips, function() return tripCache.n end)
end

-- The way to a farm's thicker camps by every ride you know: the quickest of them, its time taken out of an hour.
-- `here` is fetched once per turn by the caller to avoid redundant Way.Here() allocations.
local function Trip(farm, here)
	local Way = Shy.Way
	if Way.missing then return end
	local cached = tripCache.by[farm.npc]
	if cached then
		farm.trip, farm.known, farm.going, farm.paused = cached.trip, true, nil, nil
		F.Camp(farm, cached.camp or farm.camp)
		return
	end
	if not here then here = Way.Here() end
	if not here then return end
	if not farm.places then
		farm.places, farm.of = {}, {}
		local least = farm.camps[1].supply * K.near
		for _, camp in ipairs(farm.camps) do
			if camp.supply >= least then
				local place = campPlace[camp]
				if not place then
					place = Way.Place(camp.continent, camp.north, camp.west)
					campPlace[camp] = place
				end
				farm.places[#farm.places + 1] = place
				farm.of[place] = camp
			end
		end
	end
	-- (Paused: the way stopped on its own time, and goes on only when asked again. Working: the ground is still
	-- being read, and says so with SHY_TERRAIN.)
	local journey, going, paused = Way.Journey(here, farm.places)
	farm.going, farm.paused = going, going == "working" and paused or nil
	if journey then
		local chosen = farm.of[journey.goal] or farm.camp
		farm.trip, farm.known = journey.seconds, true
		F.Camp(farm, chosen)
		if going ~= "working" and tripCache.continent ~= nil then
			local rec = tripCache.by[farm.npc]
			if not rec then
				rec = {}
				tripCache.by[farm.npc] = rec
				tripCache.n = tripCache.n + 1
			end
			rec.trip, rec.camp = journey.seconds, chosen
		end
	end
end

-- A farm whose way there isn't known once the wait is up: on your continent, a run there in a straight line with
-- room for the way round (K.detour) at K.run yards a second; on another continent, nowhere you could be sent (nil).
local function Reckon(farm)
	if farm.known then return farm end
	if farm.away then return nil end
	local camp = farm.camps[1]
	if not camp.yards then return nil end
	farm.trip = camp.yards * K.detour / K.run
	F.Camp(farm, camp)
	return farm
end

-- Best first: by gold an hour, or for one item by how many of it an hour.
local function Order(a, b)
	if a.items and b.items and a.items ~= b.items then return a.items > b.items end
	if a.net ~= b.net then return a.net > b.net end
	return a.npc < b.npc
end

-- The ways there come back one by one, each moving a farm's gold an hour and its place. Nothing is shown of them
-- until they are in, or K.settle seconds have gone (a way not known by then is reckoned, Reckon): the list is said
-- once, whole and in order, and then holds until it is weighed again.
local settling   -- { farms, since, facts, at (the next to ask again), due (new ways came to light) } while they come in

-- A turn's stopwatch.
local turn = { started = 0 }
local function Over()
	return debugprofilestop() - turn.started > K.budget
end

local function Publish()
	local farms = settling and settling.farms
	if not farms then return end
	local mine = settling.facts
	settling = nil
	local kept = {}
	for _, farm in ipairs(farms) do
		if farm.going == "working" then farm.going, farm.paused = nil, nil end
		if not farm.cut and Reckon(farm) then kept[#kept + 1] = farm end
	end
	farms = kept
	table.sort(farms, Order)
	for i = #farms, K.show + 1, -1 do farms[i] = nil end
	list, state = farms, "done"
	weighed[item or GOLD] = farms
	asOf[item or GOLD] = mine
	ns.Changed("farms")
end

-- As the weighing goes, the best K.ask by gold an hour are kept, those on your continent apart from the rest (Keep).
-- Weighed, they are asked the way (Trip, in turns of their own) and said once the ways are in. Those on your continent
-- come first: one elsewhere fills the list only where they don't.

-- Whether one can't make the list: those on your continent fill it, and the last of them does better.
local function Beaten(job, one)
	local near = job.near
	return #near >= K.ask and not Order(one, near[K.ask])
end

-- Candidates by their bound (what each could make at most), in a flat parallel max-heap ordered by Order.
-- Avoids allocating 1,500+ per-creature record tables on cold weighings.
local heapNpc, heapNet, heapItems = {}, {}, {}
local popped = {}

local function HeapBetter(a, b)
	local ia, ib = heapItems[a], heapItems[b]
	if ia and ib and ia ~= ib then return ia > ib end
	local na, nb = heapNet[a], heapNet[b]
	if na ~= nb then return na > nb end
	return heapNpc[a] < heapNpc[b]
end

local function Push(job, npc, net, items)
	local n = job.n + 1
	job.n = n
	heapNpc[n], heapNet[n], heapItems[n] = npc, net, items
	local i = n
	while i > 1 do
		local up = math.floor(i / 2)
		if not HeapBetter(i, up) then break end
		heapNpc[i], heapNpc[up] = heapNpc[up], heapNpc[i]
		heapNet[i], heapNet[up] = heapNet[up], heapNet[i]
		heapItems[i], heapItems[up] = heapItems[up], heapItems[i]
		i = up
	end
end

local function Pop(job)
	local n = job.n
	popped.npc, popped.net, popped.items = heapNpc[1], heapNet[1], heapItems[1]
	heapNpc[1], heapNet[1], heapItems[1] = heapNpc[n], heapNet[n], heapItems[n]
	heapNpc[n], heapNet[n], heapItems[n] = nil, nil, nil
	n = n - 1
	job.n = n
	local i = 1
	while true do
		local l, r, best = i * 2, i * 2 + 1, i
		if l <= n and HeapBetter(l, best) then best = l end
		if r <= n and HeapBetter(r, best) then best = r end
		if best == i then break end
		heapNpc[i], heapNpc[best] = heapNpc[best], heapNpc[i]
		heapNet[i], heapNet[best] = heapNet[best], heapNet[i]
		heapItems[i], heapItems[best] = heapItems[best], heapItems[i]
		i = best
	end
	return popped
end

-- What a creature could make at most, at your pace with its spawns never short: net, items; nil when it brings nothing.
local function Bound(job, npc)
	local worth = W.Worth(npc)
	if not worth or worth <= 0 then return nil end
	local chance = job.droppers and job.droppers[npc]
	local most = 3600 / job.pace
	return most * worth, chance and most * chance or nil
end

-- Evaluates one creature popped from the heap at its thickest camp on the player's continent into `job.one`.
local function Weighed(quest, npc, job)
	local name, low, high = Fit(quest, npc)
	local worth = name and W.Worth(npc)
	if not worth or worth <= 0 then return nil end
	local all = quest:CampsOf(npc)
	if not all[1] then return nil end
	local first
	for _, camp in ipairs(all) do
		local yards = quest.Yards and quest:Yards(camp.map, camp.x, camp.y)
		camp.yards = yards
		if yards and not first then first = camp end
	end
	local one = job.one
	one.npc, one.name, one.low, one.high, one.all = npc, name, low, high, all
	one.worth, one.pace, one.chance = worth, job.pace, job.droppers and job.droppers[npc]
	one.respawn, one.away, one.trip, one.items = W.Respawn(npc), first == nil, nil, nil
	F.Camp(one, first or all[1])
	return one
end

-- Copies a kept candidate into a farm record, reusing an evicted candidate table when available.
local function Make(one, reuse)
	local campBuf = reuse and not reuse.away and reuse.camps or nil
	local camps, away = Home(one.all, campBuf)
	local farm = reuse or {}
	farm.npc, farm.name, farm.low, farm.high, farm.worth = one.npc, one.name, one.low, one.high, one.worth
	farm.respawn, farm.camps, farm.away, farm.pace, farm.chance = one.respawn, camps, away, one.pace, one.chance
	farm.trip, farm.items, farm.known, farm.going, farm.paused, farm.cut, farm.places, farm.of = nil, nil, nil, nil, nil, nil, nil, nil
	F.Camp(farm, camps[1])
	return farm
end

local function Keep(job, one)
	if one.away and #job.near >= K.ask then return end
	local best = one.away and job.away or job.near
	local at = #best + 1
	while at > 1 and Order(one, best[at - 1]) do at = at - 1 end
	if at > K.ask then return end
	local evicted = best[K.ask]
	if evicted then best[K.ask] = nil end
	table.insert(best, at, Make(one, evicted))
end
local jobScratch = { away = {}, one = {}, known = {} }
local function Cut(job)
	local farms = job.near
	for _, farm in ipairs(job.away) do
		if #farms >= K.ask then break end
		farms[#farms + 1] = farm
	end
	wipe(jobScratch.known)
	job.known = jobScratch.known
	return farms
end

-- The way there only takes from a farm (net = gross × session / (session + trip), the trip never under nothing), and
-- its camp is the thickest one it could stand at: as weighed, before its way is asked, a farm is at its best. So once
-- K.show farms have their ways in, a farm whose best can't beat the last of them never makes the list, and its way
-- isn't asked (cut). The list is said in that order whichever continent each is on, so the bound holds for those on
-- yours and those elsewhere alike; elsewhere only decides who is asked at all (Cut).
--   Known(job, farm)     a farm whose way is in, done (not still being worked on): kept among the K.show best of
--                        those (job.known)
--   Outdone(job, farm)   whether it can't make the list
local function Known(job, farm)
	local best = job.known
	local at = #best + 1
	while at > 1 and Order(farm, best[at - 1]) do at = at - 1 end
	if at > K.show then return end
	table.insert(best, at, farm)
	best[K.show + 1] = nil
end
local function Outdone(job, farm)
	local best = job.known
	return K.cut and #best >= K.show and not Order(farm, best[K.show])
end
local function Finish(farms, facts)
	local mine = { farms = farms, since = GetTime(), facts = facts, at = 1, due = false }
	settling = mine
	C_Timer.After(K.settle, function() if settling == mine then Publish() end end)
end

-- New ways came to light: the farms still waiting for theirs are asked again, in the driver's turns.
function F.Terrain()
	if settling then
		settling.due = true
		driver:Show()
	end
end

-- One turn of asking again: a way that paused on its own time is asked on every pass; one the ground is still being
-- read for, only once new ways came to light. Said once every way is in; at rest while only the ground is awaited.
local function Settle()
	local farms = settling.farms
	local Way = Shy.Way
	local here = (Way and not Way.missing) and Way.Here() or nil
	while settling.at <= #farms do
		local farm = farms[settling.at]
		if farm.going == "working" and (farm.paused or settling.due) then
			if Over() then return end
			Trip(farm, here)
		end
		settling.at = settling.at + 1
	end
	settling.at, settling.due = 1, false
	local waiting, paused = false, false
	for _, farm in ipairs(farms) do
		if farm.going == "working" then
			waiting = true
			if farm.paused then paused = true end
		end
	end
	if not waiting then
		Publish()
		driver:Hide()
	elseif not paused then
		driver:Hide()
	end
end

driver:SetScript("OnUpdate", Shy.Clocked("farm: farms weighed", function()
	local quest = Shy.addons.Quest
	turn.started = debugprofilestop()
	if not job then
		if settling then Settle() else driver:Hide() end
		return
	end
	-- (ShyQuest went to sleep: the weighing stops and says so. It starts again as ShyQuest comes back.)
	if not quest then
		job, list, state = nil, {}, "missing"
		driver:Hide()
		ns.Changed("farms")
		return
	end
	local keys = job.keys
	if not job.ways then
		-- Every creature you could farm goes on the heap by its bound. (What its worth reads is reckoned first, a thing
		-- at a time: a creature that drops hundreds of things takes several turns, none of them long.)
		while job.i <= #keys do
			local npc = keys[job.i]
			local who = Farmer(quest, npc, job.level)
			if who and not W.Ready(npc, Over) then return end
			job.i = job.i + 1
			if who then
				local net, items = Bound(job, npc)
				if net then Push(job, npc, net, items) end
			end
			if Over() then return end
		end
		-- Then the best bounds first, camps read only for those. A worth that moved since the bounds were taken is
		-- bounded again as it is popped, and the order no longer proves the rest beaten: they are each looked at.
		if job.n > 0 and Over() then return end
		while job.n > 0 do
			local top = Pop(job)
			local npc, fresh = top.npc, W.Stamp() == job.stamp
			local ok = fresh
			if not fresh then
				local net, items = Bound(job, npc)
				if net then top.net, top.items, ok = net, items, true end
			end
			if ok then
				if Beaten(job, top) then
					if fresh then job.n = 0 end
				else
					local one = Weighed(quest, npc, job)
					if one then Keep(job, one) end
				end
			end
			if Over() then return end
		end
		job.ways, job.w = Cut(job), 1
		return
	end
	local ways = job.ways
	SyncTripOrigin(job.facts)
	local Way = Shy.Way
	local here
	while job.w <= #ways do
		if Over() then return end
		local farm = ways[job.w]
		job.w = job.w + 1
		if Outdone(job, farm) then
			farm.cut = true
		else
			if not tripCache.by[farm.npc] and not here and Way and not Way.missing then here = Way.Here() end
			Trip(farm, here)
			if farm.known and farm.going ~= "working" then Known(job, farm) end
		end
		if Over() then return end
	end
	local facts = job.facts
	job = nil
	Finish(ways, facts)
	if Over() then return end
	Settle()
end))

-- What a weighing's answer holds for: your level and pace, what kills are worth (Worth's stamp: prices and your own
-- corpses), the ways known, and where you stand. Asked again with all of it the same, the answer kept is the answer.
-- Prices move all the time at the auction house: an answer that only they made old is weighed again at most once a
-- settle (K.settle), never for each price.
local MOVED = 100           -- yards you may go from where a weighing stood and still keep its answer
local function Facts(level, pace)
	local continent, north, west = Shy.Here(true)
	return { level = level, pace = pace, stamp = W.Stamp(), known = known, at = GetTime(),
		continent = continent, north = north, west = west }
end
local function Holds(was, now)
	if not was or was.continent == nil or now.continent == nil then return false end
	if was.level ~= now.level or was.pace ~= now.pace or was.known ~= now.known or was.continent ~= now.continent then
		return false
	end
	if was.stamp ~= now.stamp and now.at - (was.at or 0) >= K.settle then return false end
	return (was.north - now.north) ^ 2 + (was.west - now.west) ^ 2 <= MOVED * MOVED
end

function F.Rank(want, level)
	item = want
	if not (Shy.addons.Quest and Shy.addons.Quest.CampsOf) then
		job, settling = nil, nil
		list, state = {}, "missing"
		ns.Changed("farms")
		return
	end
	settling = nil   -- (a weighing begun again: the old one's ways no longer matter)
	level = level or UnitLevel("player")
	local pace = F.Pace()
	local facts = Facts(level, pace)
	if weighed[want or GOLD] and Holds(asOf[want or GOLD], facts) then
		job = nil
		driver:Hide()
		list, state = weighed[want or GOLD], "done"
		ns.Changed("farms")
		return
	end
	local droppers = want and Droppers(want)
	local pick = Keys()
	if droppers then
		local most = 0
		for _, per in pairs(droppers) do most = math.max(most, per) end
		pick = {}
		for npc, per in pairs(droppers) do
			if per >= most * K.rare then pick[#pick + 1] = npc end
		end
		table.sort(pick)
	end
	wipe(jobScratch.away)
	wipe(jobScratch.one)
	job = { i = 1, n = 0, stamp = W.Stamp(), keys = pick, level = level, pace = pace, near = {}, away = jobScratch.away,
		one = jobScratch.one, droppers = droppers, facts = facts }
	state = "working"
	driver:Show()
	ns.Changed("farms")
end

function F.List()
	return list, state, item
end

function F.For(want)
	return weighed[want or GOLD], state == "working"
end

-- (A level gained: the farms you could farm are others, every answer kept is old. New ways: the trips worked out.)
Shy:On("SHY_TERRAIN", function()
	known = known + 1
	ClearTrips()
	F.Terrain()
end)
-- (The auction house saw a price or scan: queued lazily in O(1) so AH bursts never stall the frame.)
Shy:On("SHY_AUCTION", function(why, item)
	if why == "price" and item then W.Defer(item) elseif why == "scan" or why == "price" then W.Defer() end
end)
-- (ShyQuest back: a weighing that couldn't start is done now.)
Shy:On("SHY_JOINED", function()
	if state == "missing" and not T.asleep and Shy.addons.Quest then F.Rank(item) end
end)
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent", Shy.Clocked("farm: a level gained", function(_, _, level)
	wipe(weighed)
	wipe(asOf)
	ClearTrips()
	if state == "done" then F.Rank(item, level) end
end))
