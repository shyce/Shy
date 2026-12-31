-- Ranks creatures to farm, by gold an hour or by how many of one item an hour.
--
-- An hour is worth the kills you'd make times what each brings (Worth.lua), less the travel time. Kills are limited by
-- how fast you fight and how fast the camp respawns. Camps come from ShyQuest, travel times from ShyWay.
--
-- There are over a thousand creatures, so a ranking is a job that runs for K.budget ms a frame:
--   1. Work out what each creature could make at best, and put them in a heap (Bound, Push).
--   2. Take the best first and look at its camps (Weighed). Keep the top K.ask. Stop once the rest can't beat them.
--   3. Ask for the travel times of those (Trip).
--   4. Wait up to K.settle seconds for the times still being worked out (Settle), then show the top K.show (Publish).
--
--   F.Rank([item], [level])  starts a ranking, or reuses the last one if nothing changed. Fires SHY_FARM "farms" at
--                      the start and when done
--   F.List()           the last ranking, best first, its state ("working" | "done" | "missing": ShyQuest is off), and
--                      its item
--   F.For([item])      the last ranking for that item, or for gold. Also whether any is running
--   F.Pace()           seconds a kill takes, and whether that comes from your sessions
--   F.K                the numbers below
--
-- A farm:
--   npc, name, low, high (levels)
--   worth              copper a kill
--   kills, gross       kills and copper an hour, once there
--   net                copper an hour with travel taken off
--   trip               seconds to get there
--   camp               { map, x, y, continent, north, west, supply = its spawns }
--   chance, items      for an item: how many a kill, and how many an hour with travel taken off

local ADDON, ns = ...
local T = ns.T
local W = ns.Worth

local F = {}
ns.Farms = F

local K = {
	above = 3,       -- how many levels over you a creature may be. ShyQuest's FarmSpot uses the same
	spread = 5,      -- widest level range. Creatures with wider ones scale with the zone
	fight = 45,      -- seconds a kill takes until your sessions tell. ShyQuest uses the same
	session = 3600,  -- seconds of farming the travel time is spread over
	ask = 25,        -- how many farms get a travel time
	show = 15,       -- how many are listed
	near = 0.5,      -- camps with at least this share of the biggest one's spawns get a travel time
	rare = 0.01,     -- for an item: skip creatures that drop less than this share of what the best one does
	viable = 0.1,    -- fewest a kill for an item to be worth farming (F.Farmable)
	budget = 3,      -- ms a frame
	settle = 12,     -- seconds to wait for travel times
	cut = true,      -- skip travel times for farms that can't make the list (Outdone)
	run = 7,         -- running speed in yards a second, for guessing an unknown travel time
	detour = 1.4,    -- the same: how much longer the way is than a straight line
	fewest = 20,     -- kills needed before your own pace is used
	quickest = 12,   -- limits for your pace, in seconds a kill
	slowest = 120,
}
F.K = K

local list, state, item = {}, nil, nil
local job                   -- the ranking being worked out (F.Rank makes it)
local weighed = {}          -- [item or GOLD] = finished ranking
local asOf = {}             -- [item or GOLD] = what it was based on (Facts). guessed: some travel times were missing
local known = 0             -- goes up when travel times may have changed
local GOLD = 0
local driver = CreateFrame("Frame")
driver:Hide()

-- Every creature ID in the loot data, sorted.
local keys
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

-- Finding what drops an item. Reads the loot data's strings byte by byte to avoid garbage. Worth.lua describes the
-- format.
local SCALE = 10000
local byte, sfind = string.byte, string.find
local B_COLON, B_ZERO, B_NINE = 58, 48, 57

-- Returns where a creature's drops (field 3) or shared tables (field 4) start and end. 1, 0 when there are none.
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

-- Returns how many of `want` (an item or table ID) one kill or roll gives on average, from text[pos..stop].
-- whole: counts are whole numbers, not tenths.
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

-- Returns which creatures use each shared table: { [table] = { npc, ... } }.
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

-- Returns the creatures that drop an item, and how many a kill gives: { [npc] = per }.
local function Droppers(want)
	local out = {}
	local loot = ns.loot
	local first, after, opens = want .. ":", "," .. want .. ":", "^" .. want .. ":"
	-- A plain text search is quick, so it picks which records to read.
	for npc, text in pairs(loot.creatures) do
		if sfind(text, after, 1, true) or sfind(text, opens, 1, true) then
			local p, stop = FieldSpan(text, 3)
			local per = RateIn(text, p, stop, want, false)
			if per > 0 then out[npc] = per end
		end
	end
	-- Then through shared tables.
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

-- Returns how many of an item its best dropper gives a kill, or 0. Cached.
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

function F.Farmable(want)
	return F.Most(want) >= K.viable
end

-- Returns the camps on your continent and false, or all of them and true when there are none. Weighed has set
-- camp.yards, which is nil on other continents. buf: an old list to reuse.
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

-- Returns a creature's name and level range, or nil if it's no farm at any level: townsfolk (a title or quests) and
-- wide level ranges (K.spread). Cached: fitName is false for those, fitLvl packs the levels as low * 256 + high.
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

-- Whether you could farm it at `level`.
local function Farmer(quest, npc, level)
	local name, low = Fit(quest, npc)
	return name ~= nil and (low or 0) <= level + K.above
end

-- Puts a farm at one of its camps and works out its numbers there.
function F.Camp(farm, camp)
	farm.camp = camp
	farm.kills = 3600 / math.max(farm.pace, farm.respawn / math.max(1, camp.supply))
	farm.gross = farm.kills * farm.worth
	local share = K.session / (K.session + (farm.trip or 0))
	farm.net = farm.gross * share
	if farm.chance then farm.items = farm.kills * farm.chance * share end
end

-- ShyWay's place for each camp. Weak keys, so ShyQuest can still free its camps.
local campPlace = setmetatable({}, { __mode = "k" })
-- Travel times already known: by[npc] = { trip, camp }, `n` of them. They hold while you stay within 100 yards of
-- `north`, `west` and `known` and `stale` don't change (SyncTripOrigin).
local tripCache = { by = {}, n = 0, known = -1, stale = -1 }

local function ClearTrips()
	if tripCache.n > 0 then
		wipe(tripCache.by)
		tripCache.n = 0
	end
	tripCache.continent, tripCache.north, tripCache.west = nil, nil, nil
end

-- Clears the travel times if they no longer hold for where you are (`facts`, from Facts). Call before using them.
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

-- Asks ShyWay for the quickest way to one of a farm's bigger camps, and puts the farm there. It may need asking again:
--   farm.going    "working" while the answer isn't final
--   farm.paused   ShyWay used up its time for now, so ask again soon. When nil it's still loading terrain, and
--                 SHY_TERRAIN says when to ask
--   farm.known    there's a travel time
-- here: Way.Here(), which callers fetch once for all farms.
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
				local index = #farm.places + 1   -- what a journey's goal gives
				farm.places[index] = place
				farm.of[index] = camp
			end
		end
	end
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

-- Guesses the travel time of a farm that still has none. Returns nil to drop one on another continent, since you might
-- have no way there.
local function Reckon(farm)
	if farm.known then return farm end
	if farm.away then return nil end
	local camp = farm.camps[1]
	if not camp.yards then return nil end
	farm.trip = camp.yards * K.detour / K.run
	F.Camp(farm, camp)
	return farm
end

-- Whether `a` ranks above `b`: more of the item an hour, or more gold an hour.
local function Order(a, b)
	if a.items and b.items and a.items ~= b.items then return a.items > b.items end
	if a.net ~= b.net then return a.net > b.net end
	return a.npc < b.npc
end

-- The ranking while its travel times come in, or nil: { farms, facts, since, at = next farm to ask, due = terrain has
-- loaded }. Each time can change the order, so nothing is shown until they're all in or K.settle is up.
local settling

-- When this frame's work started, and whether it has used its time.
local turn = { started = 0 }
local function Over()
	return debugprofilestop() - turn.started > K.budget
end

-- Finishes the ranking and tells everyone.
local function Publish()
	local farms = settling and settling.farms
	if not farms then return end
	local mine = settling.facts
	settling = nil
	local kept = {}
	for _, farm in ipairs(farms) do
		if farm.going == "working" then farm.going, farm.paused, mine.guessed = nil, nil, true end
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

-- The top K.ask are kept in two lists: job.near on your continent, job.away elsewhere. Away ones are only used when
-- there aren't enough near ones (Cut).

-- Whether `one` can't make the top K.ask.
local function Beaten(job, one)
	local near = job.near
	return #near >= K.ask and not Order(one, near[K.ask])
end

-- A max-heap of creatures by the most they could make (Bound), in the same order as Order. job.n is its size. Three
-- plain arrays, because a table for each of 1,500 creatures would be a lot of garbage.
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

-- Returns the best one as { npc, net, items }. It's the same table every time.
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

-- Returns the most copper and items an hour a creature could make: endless spawns and no travel. nil when it's worth
-- nothing.
local function Bound(job, npc)
	local worth = W.Worth(npc)
	if not worth or worth <= 0 then return nil end
	local chance = job.droppers and job.droppers[npc]
	local most = 3600 / job.pace
	return most * worth, chance and most * chance or nil
end

-- Works out a creature at its biggest camp, on your continent if it has one there. Returns nil without any camp.
-- The result is job.one, reused every time. Keep copies it.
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

-- Copies job.one into a farm. reuse: a farm that dropped off the list, to fill again.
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

-- Adds a farm to its list if it makes the top K.ask.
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
local jobScratch = { away = {}, one = {}, known = {} }   -- tables each job reuses
-- Returns the farms that get a travel time.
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

-- Travel times are slow to work out, so farms that can't make the list are skipped. A travel time only ever lowers a
-- farm, and it already sits at its biggest camp. So once K.show farms have theirs, one that ranks below all of those
-- without a travel time will still be below them with one.

-- Adds a farm with a final travel time to job.known, the best K.show of them.
local function Known(job, farm)
	local best = job.known
	local at = #best + 1
	while at > 1 and Order(farm, best[at - 1]) do at = at - 1 end
	if at > K.show then return end
	table.insert(best, at, farm)
	best[K.show + 1] = nil
end
-- Whether a farm without a travel time can't make the list.
local function Outdone(job, farm)
	local best = job.known
	return K.cut and #best >= K.show and not Order(farm, best[K.show])
end
local function Finish(farms, facts)
	local mine = { farms = farms, since = GetTime(), facts = facts, at = 1, due = false }
	settling = mine
	C_Timer.After(K.settle, function() if settling == mine then Publish() end end)
end

-- Terrain loaded, or you learned a flight path: asks again for the travel times still missing.
function F.Terrain()
	if settling then
		settling.due = true
		driver:Show()
	end
end

-- One frame of asking again for travel times (see Trip). Publishes when none are left. When only terrain is missing,
-- the driver stops until F.Terrain.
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
	-- ShyQuest was turned off halfway. SHY_JOINED starts the ranking again.
	if not quest then
		job, list, state = nil, {}, "missing"
		driver:Hide()
		ns.Changed("farms")
		return
	end
	local keys = job.keys
	if not job.ways then
		-- Step 1: put every creature in the heap. W.Ready first, since one that drops hundreds of items can take
		-- several frames.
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
		-- Step 2: best first, until the next can't make the top K.ask. If prices changed since step 1 (`fresh` is
		-- false) the heap's order is out of date, so it can't stop early.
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
	-- Step 3: travel times.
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
if Shy.Work then Shy.Work.Frame("scan", driver, "farms") end

-- Everything a ranking depends on. While it's the same (Holds), the last ranking is reused.
local MOVED = 100           -- yards you can move and still reuse it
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
	-- Prices change constantly at the auction house, so a ranking stays good for K.settle seconds whatever they do.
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
	settling = nil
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

Shy:On("SHY_TERRAIN", function(why)
	-- "found" answers what was still being worked out, and "floor" is only about where you are. Neither changes a travel
	-- time that's final, so only the rankings that were done without some of theirs are out of date.
	if why == "found" then
		for want, facts in pairs(asOf) do
			if facts.guessed then asOf[want] = nil end
		end
	elseif why ~= "floor" then
		known = known + 1
		ClearTrips()
	end
	F.Terrain()
end)
-- From ShyAuction. Prices come in bursts, so they're only queued here.
Shy:On("SHY_AUCTION", function(why, item)
	if why == "price" and item then W.Defer(item) elseif why == "scan" or why == "price" then W.Defer() end
end)
-- ShyQuest was turned on: starts the ranking that couldn't run without it.
Shy:On("SHY_JOINED", function()
	if state == "missing" and not T.asleep and Shy.addons.Quest then F.Rank(item) end
end)
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent", Shy.Clocked("farm: a level gained", function(_, _, level)
	wipe(weighed)
	wipe(asOf)
	ClearTrips()
	if state == "done" or state == "working" then F.Rank(item, level) end
end))
