-- When to use your hearthstone and where to set it. It replaces a guide's hearth steps (Guide.lua counts them as
-- done).
--
--   Use it   A step when hearthing is the quicker way to the next stop, or will be within a few minutes. If it would
--            save a lot more later on, the card says to keep it.
--   Set it   A stop at an inn you're in or pass, if the stone would save more from there or you turn in several quests
--            nearby. GuideTalk.lua sets it when you talk to the innkeeper, if that setting is on.
--
-- To see what's ahead, it walks through the guide's next steps (G.Places) and adds up travel and work, up to the hour
-- the stone is on cooldown.
--
-- GetBindLocation only gives home's name, not where it is. The position is saved in ns.char.home when you set the
-- stone, or when you rest at a place with that name. "Home" below means that spot.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide

local Hearth = {}
ns.Hearth = Hearth

T.defaults.hearth = { on = true }

-- Seconds.
local STONE = 6948           -- item id
local GLOBAL = 2             -- a cooldown this short is only the global cooldown
local SAVES = 90             -- least it must save to be used
local CAST = 10
local BETTER = 0.5           -- use it now if that saves at least this share of the best use ahead
local WAIT = 300             -- wait for it if it's ready within this
local HOUR = 3600            -- its cooldown
local AHEAD = 40             -- most guide steps to look through
local TALKS = 20             -- what a step takes besides killing and gathering
local REHOME = 120           -- how much more it must save from an inn than from home
-- Yards.
local INN = 150              -- this close to the innkeeper you're in the inn (straight line)
local HUB = 400              -- a turn-in this close counts as at the inn
local BACK = 3               -- turn-ins that make an inn worth it (a count)
local SAME = 300             -- home this close to an inn is that inn
local REDO = 400             -- walk this far and the saving is recomputed

local put                    -- the stop you clicked "Not now" for

-- Innkeepers you said "Not this inn" to: [npc id] = true.
local function Inns()
	ns.char.inns = ns.char.inns or {}
	return ns.char.inns
end

local function Busy()
	return InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
end

-- Travel's cache: legs.from[from][to] = { seconds, kept, rough, at, paused }, keyed by Ends. It's cleared when R.Forget
-- runs, which changes R.forgotten.
--   kept    final, so it's never asked again. Otherwise it's asked again LOOSE seconds after `at`
--   rough   final, but only an estimate
--   paused  ShyWay ran out of time, so ask again right away
local legs = { gen = -1, n = 0, from = {} }
local LEGS_MOST = 600
local LOOSE = 5
local WEIGH_MOST = 5         -- see Hearth.Weighing (seconds)
-- Two numbers as the key for a leg, to the yard. Strings here made a lot of garbage.
local function Ends(continent, north, west, toNorth, toWest)
	local floor = math.floor
	return (continent * 65536 + floor(north + 0.5) + 32768) * 65536 + floor(west + 0.5) + 32768,
		(floor(toNorth + 0.5) + 32768) * 65536 + floor(toWest + 0.5) + 32768
end
local NONE = {}
local leadDue = false
local function RunLeadReady()
	leadDue = false
	ns.RefreshErrands()
end
local function LeadReady()
	if leadDue then return end
	leadDue = true
	C_Timer.After(0, RunLeadReady)
end
-- Returns
--   seconds   how long the trip takes, so far
--   settled   nothing more is being worked out, so asking again gives the same
--   known     it's a real journey, not an estimate
-- `urgent` is for the next stop: it runs LeadReady when done instead of waiting LOOSE seconds.
local function Travel(continent, north, west, toNorth, toWest, urgent)
	if legs.gen ~= R.forgotten or legs.n > LEGS_MOST then legs = { gen = R.forgotten, n = 0, from = {} } end
	local from, to = Ends(continent, north, west, toNorth, toWest)
	local row = legs.from[from]
	if not row then
		row = {}
		legs.from[from] = row
	end
	local leg = row[to]
	if leg and leg.kept then return leg.seconds, true, not leg.rough end
	local now = GetTime()
	if leg and not leg.paused and (urgent and leg.at == now or not urgent and now - leg.at < LOOSE) then
		return leg.seconds, false, false
	end
	local seconds, final, settled, paused = R.Travel(continent, north, west, toNorth, toWest, urgent and LeadReady or nil)
	if final or settled then
		if not leg then
			leg = {}
			row[to] = leg
			legs.n = legs.n + 1
		end
		leg.seconds, leg.kept, leg.rough, leg.at, leg.paused = seconds, true, not final or nil, nil, nil
		return seconds, true, final == true
	end
	if leg then
		leg.seconds, leg.at, leg.paused = seconds, now, paused or nil
	else
		row[to] = { seconds = seconds, at = now, paused = paused or nil }
		legs.n = legs.n + 1
	end
	return seconds, false, false
end

-- The nearest friendly innkeeper: { npc, map, x, y, yards, inside }, or nil. `inside` is within INN yards.
--
-- Checking every inn is slow, so a full search only runs every INN_REDO yards. In between, a far answer is kept as it
-- is, and a near one is updated from the inns within INN_ROUND.
local innkeeper = { gen = -1 }
local INN_REDO = 100
local INN_ROUND = INN * 3 + INN_REDO * 3   -- far enough that no other inn can become the nearest before the next search
local function Innkeeper()
	local kept = innkeeper
	local same = kept.gen == R.forgotten and kept.continent == W.continent and kept.north
		and W.Between(W.north, W.west, kept.north, kept.west) < INN_REDO
	if same and (not kept.best or kept.best.yards > INN * 3) then return kept.best end
	local best
	for _, npc in ipairs(same and kept.near or NONE) do
		local map, x, y, yards, dungeon = W.Nearest(npc.places)
		if map and yards and not dungeon and (not best or yards < best.yards) then
			best = { npc = npc, map = map, x = x, y = y, yards = yards, inside = W.Distance(map, x, y) <= INN }
		end
	end
	if best then return best end
	-- Go by straight-line distance, nearest first. Walking is never shorter than that, so stop once an inn's straight
	-- line is longer than INN_ROUND and the best walk found. Ties go by data order, as if every inn was checked.
	local inns, lines = {}, {}
	for _, id in ipairs(D.Town("inn")) do
		local npc = D.Npc(id)
		local line = npc and L.Friendly(npc) and W.Straight(npc.places)
		if line then
			inns[#inns + 1] = npc
			lines[npc] = line
		end
	end
	local byLine = {}
	for i, npc in ipairs(inns) do byLine[i] = npc end
	table.sort(byLine, function(a, b) return lines[a] < lines[b] end)
	local found, least = {}, nil
	for _, npc in ipairs(byLine) do
		if lines[npc] > math.max(INN_ROUND, least or 0) and least then break end
		local map, x, y, yards, dungeon = W.Nearest(npc.places)
		if map and yards and not dungeon then
			found[npc] = { map, x, y, yards }
			if not least or yards < least then least = yards end
		end
	end
	local near = {}
	for _, npc in ipairs(inns) do
		local at = found[npc]
		if at then
			local map, x, y, yards = at[1], at[2], at[3], at[4]
			if yards <= INN_ROUND then near[#near + 1] = npc end
			if not best or yards < best.yards then best = { npc = npc, map = map, x = x, y = y, yards = yards, inside = W.Distance(map, x, y) <= INN } end
		end
	end
	innkeeper = { gen = R.forgotten, continent = W.continent, north = W.north, west = W.west, best = best, near = near }
	return best
end

-- Whether you're at the place called `name`.
local function Here(name)
	return name ~= nil and name ~= "" and (name == GetSubZoneText() or name == GetMinimapZoneText() or name == GetZoneText())
end

-- Returns ns.char.home (nil if its position isn't known) and home's name.
local function Home()
	local name, home = GetBindLocation(), ns.char.home
	if home and home.name == name then return home, name end
	return nil, name
end

-- Returns { name, continent, north, west }, or nil if it's on another continent.
local function Spot(name, map, x, y)
	local spot = { name = name }
	spot.continent, spot.north, spot.west = W.ToWorld(map, x, y)
	if spot.north and spot.continent == W.continent then return spot end
end

-- Saves home's position if you're there. `set`: you just set your hearthstone. Returns true if it saved.
local function Note(set)
	local home, name = Home()
	if home and not set then return false end
	if not name or name == "" or not W.Known() or not (set or Here(name)) then return false end
	local inn = Innkeeper()
	if inn and inn.inside then
		ns.char.home = { name = name, map = inn.map, x = inn.x, y = inn.y }
		return true
	elseif set then
		ns.char.home = { name = name, map = W.map, x = W.x, y = W.y }
		return true
	end
	return false
end

-- True if this inn is already home. GuideTalk.lua checks it so talking to the innkeeper doesn't set it again.
function Hearth.AtHome()
	local noted, name = Home()
	if Here(name) then return true end
	local home = noted and Spot(noted.name, noted.map, noted.x, noted.y)
	return home ~= nil and W.north ~= nil and W.Between(home.north, home.west, W.north, W.west) <= SAME
end

-- The last cooldown read outside combat: { start, lasts }. In combat it's a secret value.
local stone = {}
-- Seconds until the stone is ready, or nil if it is.
local function Cooling()
	local start, duration = C_Container.GetItemCooldown(STONE)
	if issecretvalue(start) or issecretvalue(duration) then start, duration = stone.start, stone.lasts end
	if not start or start == 0 or not duration or duration <= GLOBAL then return nil end
	local left = start + duration - GetTime()
	return left > 0 and left or nil
end

local function Minutes(seconds)
	if seconds < 60 then return "under a minute" end
	return ("%d min"):format(math.floor(seconds / 60 + 0.5))
end
Hearth.Cooling, Hearth.Minutes, Hearth.STONE = Cooling, Minutes, STONE

-- What the stone saves

-- Least returns the fewest seconds a trip on this continent could possibly take. It uses straight lines for walks and
-- flights, and the time aboard for other rides, so it's instant and never more than the real time. Saving uses it to
-- decide before the real journeys are known. Cached until R.Forget.
--
-- It's Dijkstra's shortest path over `s`, whose places are numbered: 1 is the start, 2 the goal, the rest are stops.
--   n, w    a place's north and west          flies   true for a flight point
--   at      stop -> number                    rides   from, to and seconds of each ride, one after another
--   best    seconds to reach a place so far   done    true once that's final
local least = {}
local leastScratch = { n = {}, w = {}, flies = {}, at = {}, rides = {}, best = {}, done = {} }
local function LeastPlace(s, stop)
	local idx = s.at[stop]
	if not idx then
		idx = #s.n + 1
		s.n[idx], s.w[idx] = stop.north, stop.west
		s.at[stop] = idx
	end
	return idx
end
local function Least(continent, north, west, toNorth, toWest)
	if least.gen ~= R.forgotten then least = { gen = R.forgotten, from = {} } end
	local from, to = Ends(continent, north, west, toNorth, toWest)
	local row = least.from[from]
	if not row then
		row = {}
		least.from[from] = row
	end
	if row[to] then return row[to] end
	local foot, air = Shy.Way.Pace(), Shy.Way.Flight.Speed()
	local s = leastScratch
	local n, w, flies, at, rides, best, done = wipe(s.n), wipe(s.w), wipe(s.flies), wipe(s.at), wipe(s.rides), wipe(s.best), wipe(s.done)
	n[1], n[2], w[1], w[2] = north, toNorth, west, toWest
	for _, stop in ipairs(Shy.Way.Stops()) do
		if stop.by == "flight" and stop.world == continent then flies[LeastPlace(s, stop)] = true end
	end
	local rn = 0
	for _, ride in ipairs(Shy.Way.Rides()) do
		if ride.by ~= "flight" and ride.from.world == continent and ride.to.world == continent then
			rides[rn + 1], rides[rn + 2], rides[rn + 3] = LeastPlace(s, ride.from), LeastPlace(s, ride.to), ride.aboard or 0
			rn = rn + 3
		end
	end
	local count = #n
	for i = 1, count do best[i] = W.Between(north, west, n[i], w[i]) / foot end
	local airSpeed = math.max(air, foot)
	for _ = 1, count do
		local here
		for i = 1, count do
			if not done[i] and (not here or best[i] < best[here]) then here = i end
		end
		if not here or here == 2 then break end
		done[here] = true
		local hereFlies = flies[here]
		for i = 1, count do
			if not done[i] then
				local speed = hereFlies and flies[i] and airSpeed or foot
				local by = best[here] + W.Between(n[here], w[here], n[i], w[i]) / speed
				if by < best[i] then best[i] = by end
			end
		end
		for i = 1, rn, 3 do
			if rides[i] == here and best[here] + rides[i + 2] < best[rides[i + 1]] then
				best[rides[i + 1]] = best[here] + rides[i + 2]
			end
		end
	end
	row[to] = best[2]
	return best[2]
end

-- Seconds saved by hearthing first, cast included. Returns
--   saved     negative if hearthing is slower
--   known     you can act on it
--   settled   asking again gives the same
-- While one of the two journeys is still being worked out, Least stands in for it. That can already prove the stone
-- saves enough, or can't.
local function Saving(home, north, west, toNorth, toWest)
	local hearthed, landed, known = Travel(home.continent, home.north, home.west, toNorth, toWest, true)
	local walked, settled = Travel(home.continent, north, west, toNorth, toWest, true)
	if landed and known and not settled then
		local floor = Least(home.continent, north, west, toNorth, toWest) - hearthed - CAST
		if floor >= SAVES then return math.max(floor, walked - hearthed - CAST), true, false end
	elseif settled and not landed then
		if walked - CAST < SAVES then return walked - CAST, true, false end
		local ceiling = walked - Least(home.continent, home.north, home.west, toNorth, toWest) - CAST
		if ceiling < SAVES then return ceiling, true, false end
	end
	settled = settled and landed
	return walked - hearthed - CAST, settled and known, settled
end
-- Saving for the next stop, cached: leadSaved[home name][SpotKey] = { saved, away, known }.
local leadSaved = {}
local leadOpen               -- true while a journey for it is still being worked out
-- The home and stop we know nothing about yet, and since when (Hearth.Weighing).
local blindHome, blindSpot, blindKeyHome, blindKeySpot, blindSince
local function SpotKey(north, west)
	return (math.floor(north + 0.5) + 32768) * 65536 + math.floor(west + 0.5) + 32768
end
local function LeadSaving(home, lead)
	local hName = home.name
	local spot = SpotKey(lead.north, lead.west)
	local away = W.Between(W.north, W.west, lead.north, lead.west)
	if leadSaved.gen ~= R.forgotten then leadSaved = { gen = R.forgotten } end
	local byHome = leadSaved[hName]
	local kept = byHome and byHome[spot]
	-- Up to REDO yards, just adjust the cached saving by the time you walked.
	local moved = kept and kept.saved - (kept.away - away) / Shy.Way.Pace()
	if kept and math.abs(away - kept.away) <= REDO then return moved, kept.known end
	local saved, known, settled = Saving(home, W.north, W.west, lead.north, lead.west)
	leadOpen = not settled or nil
	if not known and not settled and not kept then
		blindHome, blindSpot = hName, spot
		if blindKeyHome ~= hName or blindKeySpot ~= spot then
			blindKeyHome, blindKeySpot, blindSince = hName, spot, GetTime()
		end
	else
		blindHome, blindSpot = nil, nil
	end
	if settled then
		if not byHome then
			byHome = {}
			leadSaved[hName] = byHome
		end
		if kept then
			kept.saved, kept.away, kept.known = saved, away, known
		else
			byHome[spot] = { saved = saved, away = away, known = known }
		end
	elseif kept then
		-- Use the old answer until the new one is ready.
		return moved, kept.known
	end
	return saved, known
end

-- Looking ahead
--
-- Working through the steps ahead takes too long for one frame. All callers in a frame share BUDGET, and `worker`
-- finishes the rest over the next frames.
local BUDGET = 3             -- milliseconds a frame
local worker = CreateFrame("Frame")
worker:Hide()
local frameBudget = { at = nil, upTo = 0 }
-- When the route is built over several frames, R.AddWarm (at the end of this file) runs this work in the build's turns
-- instead of the worker's frames. over() is true once the turn's time is up, and `waits` means there's more to do.
local warm = { over = nil, waits = false }
local function Deadline()
	local now = GetTime()
	if frameBudget.at ~= now then frameBudget.at, frameBudget.upTo = now, debugprofilestop() + BUDGET end
	return frameBudget.upTo
end

-- `way` holds the guide's next places, the seconds each takes, and the answers worked out from them:
--   places   from G.Places, with `seconds` added
--   best     [home name] = the best use of the stone from there (see Work)
--   before   the last finished answers, used until `best` is ready so the steps don't flicker
-- The other fields are what it was made from (SameInputs).
local way = {}
local reading                -- the next `way`, while its places are being timed. The current one stays in use.
local function SameInputs(a, guide, step, gStamp, lStamp, level, drops, stock, forgotten)
	return a.guide == guide and a.step == step and a.gStamp == gStamp and a.lStamp == lStamp
		and a.level == level and a.drops == drops and a.stock == stock and a.forgotten == forgotten
end
local function SamePlaces(old, places, seconds)
	if not old or #old ~= #places then return false end
	local floor = math.floor
	for i = 1, #places do
		local a, b = old[i], places[i]
		if a.index ~= b.index or a.continent ~= b.continent
			or floor(a.north + 0.5) ~= floor(b.north + 0.5)
			or floor(a.west + 0.5) ~= floor(b.west + 0.5)
			or floor((a.seconds or 0) + 0.5) ~= floor(seconds[i] + 0.5) then
			return false
		end
	end
	return true
end
-- Finishes `reading` and makes it `way`. Returns false if it ran out of time, else true and whether anything changed.
--   upTo   debugprofilestop() time to stop at
--   over   see `warm`; stops when it returns true
local function Read(upTo, over)
	local r = reading
	local places = r.places
	while r.at <= #places do
		local place = places[r.at]
		local seconds = TALKS
		for _, task in ipairs(place.tasks) do
			seconds = seconds + (task.quest and R.Effort(task.quest, task.objective) or R.EffortOf(task.item, task.need))
		end
		r.seconds[r.at] = seconds
		r.at = r.at + 1
		if r.at <= #places and (debugprofilestop() >= upTo or (over and over())) then return false end
	end
	reading = nil
	if way.guide == r.guide and way.forgotten == r.forgotten and SamePlaces(way.places, places, r.seconds) then
		way.step, way.gStamp, way.lStamp, way.level, way.drops, way.stock = r.step, r.gStamp, r.lStamp, r.level, r.drops, r.stock
		return true
	end
	for i, place in ipairs(places) do place.seconds = r.seconds[i] end
	local before = {}
	if way.forgotten == r.forgotten and way.guide == r.guide then
		for name, best in pairs(way.best or NONE) do
			before[name] = best.done and best or (way.before and way.before[name]) or nil
		end
	end
	way = { guide = r.guide, step = r.step, gStamp = r.gStamp, lStamp = r.lStamp, level = r.level, drops = r.drops,
		stock = r.stock, forgotten = r.forgotten, at = GetTime(), places = places, best = {}, before = before }
	return true, true
end
-- Returns `way` and the guide's live step, or nil if it isn't ready. A third value, true, means it needs another turn
-- (only with `over`).
local function Way(upTo, over)
	local main = G.active[1]
	if not main then return nil end
	local guide, step = G.current, main.step.index
	local gStamp, lStamp, level = G.stamp, L.stamp, L.Level()
	local drops = D.dropsVersion
	local stock = ns.Stock and ns.Stock.version or 0
	local forgotten = R.forgotten
	if not SameInputs(way, guide, step, gStamp, lStamp, level, drops, stock, forgotten) then
		if not (reading and SameInputs(reading, guide, step, gStamp, lStamp, level, drops, stock, forgotten)) then
			local places = G.Places(AHEAD, over)
			if not places then return nil, nil, true end
			reading = { guide = guide, step = step, gStamp = gStamp, lStamp = lStamp, level = level, drops = drops,
				stock = stock, forgotten = forgotten, places = places, at = 1, seconds = {} }
		end
		if not Read(upTo or Deadline(), over) then
			if over then return nil, nil, true end
			worker:Show()
			if not (way.places and way.forgotten == forgotten and way.guide == guide) then return nil end
		end
	end
	return way, main
end

local function Longest(a, b)
	if a.walk ~= b.walk then return a.walk > b.walk end
	return a.order < b.order
end

-- Finds where on the way ahead the stone would save the most if home were `home`. Only places reached within the hour
-- count, because using it now only costs you those. Fills in `best`, and returns false if it ran out of time.
--
-- First it times the walk to each place. Then it checks the way there from home, longest walk first. Hearthing can't
-- save more than the walk itself, so it stops once the walks left are shorter than the best saving.
--
--   best.saved, index    seconds saved (can be negative), and the guide step it's before. nil if no way is known yet
--   best.loose           a journey wasn't final, so Redo works it out again later
local stepPool = {}          -- reused `steps` entries
local function Work(best, found, home, upTo, over)
	local places = found.places
	while not best.walked do
		local i = best.at
		if i > #places or best.clock >= HOUR then
			table.sort(best.steps, Longest)
			best.walked = true
			break
		end
		local from, to = places[i - 1], places[i]
		if from.continent == home.continent and to.continent == home.continent then
			local walk, settled = Travel(home.continent, from.north, from.west, to.north, to.west)
			if not settled then best.loose = true end
			local entry = table.remove(stepPool) or {}
			entry.walk, entry.to, entry.order = walk, to, i
			best.steps[#best.steps + 1] = entry
			best.clock = best.clock + walk
		end
		best.clock = best.clock + to.seconds
		best.at = i + 1
		if debugprofilestop() >= upTo or (over and over()) then return false end
	end
	local steps = best.steps
	while best.next <= #steps do
		local step = steps[best.next]
		if best.saved and step.walk - CAST < best.saved then break end
		local hearthed, settled, known = Travel(home.continent, home.north, home.west, step.to.north, step.to.west)
		if not settled then best.loose = true end
		local saved = step.walk - hearthed - CAST
		if known and (not best.saved or saved > best.saved or (saved == best.saved and step.order < best.order)) then
			best.saved, best.index, best.order = saved, step.to.index, step.order
		end
		best.next = best.next + 1
		if best.next <= #steps and (debugprofilestop() >= upTo or (over and over())) then return false end
	end
	for i = 1, #steps do
		local entry = steps[i]
		entry.to = nil
		stepPool[#stepPool + 1] = entry
		steps[i] = nil
	end
	best.steps, best.done, best.since = nil, true, GetTime()
	return true
end

-- Works a loose answer out again on the worker, at most every LOOSE seconds. The old answer stays until the new one is
-- done, and the errands only refresh if it changed.
local function Redo(best)
	if best.redo or not (best.done and best.loose) or GetTime() - best.since < LOOSE then return false end
	best.redo = { home = best.home, at = 2, clock = 0, steps = {}, next = 1 }
	worker:Show()
	return true
end

worker:SetScript("OnUpdate", Shy.Clocked("hearth: the way ahead", function(self)
	-- Continues once ShyWay works out ways again.
	if Shy.Way.Held() then return end
	local upTo, open = Deadline(), false
	if reading then
		local done, changed = Read(upTo)
		if not done then return end
		if changed then worker.news = true end
	end
	local found = way
	for _, best in pairs(found.best or NONE) do
		local redo = best.redo
		if not best.done then
			if not Work(best, found, best.home, upTo) then
				open = true
				break
			end
			worker.news = true
		elseif redo then
			if not Work(redo, found, best.home, upTo) then
				open = true
				break
			end
			if redo.saved ~= best.saved or redo.index ~= best.index then worker.news = true end
			best.saved, best.index, best.order, best.loose, best.since, best.redo = redo.saved, redo.index, redo.order, redo.loose, redo.since, nil
		end
	end
	if not open then
		self:Hide()
		if worker.news then
			worker.news = nil
			ns.RefreshErrands()
		end
	end
end))
if Shy.Work then Shy.Work.Frame("guide", worker, "the way home") end
do
	local waiting = false
	local function Again()
		waiting = false
		for _, best in pairs(way.best or {}) do Redo(best) end
		if leadOpen then
			leadOpen = nil
			ns.RefreshErrands()
		end
	end
	Shy:On("SHY_TERRAIN", function(why)
		if why ~= "found" then return end
		-- The next stop's saving doesn't wait LOOSE seconds.
		if leadOpen then
			leadOpen = nil
			LeadReady()
		end
		if waiting then return end
		for _, best in pairs(way.best or {}) do
			if best.done and best.loose and not best.redo then
				waiting = true
				C_Timer.After(LOOSE, Again)
				return
			end
		end
	end)
end

-- The best use of the stone ahead if home were `home`. Returns
--   saved   seconds (can be negative), or nil if it isn't ready or no way from home is known
--   index   the guide step it's before
--   away    how many steps from now that is
--   loose   the answer may still change
--   done    true once it's worked out, even if `saved` is nil
local function Ahead(home)
	local over = warm.over
	local upTo = over and math.huge or Deadline()
	local found, main, waits = Way(upTo, over)
	if waits then warm.waits = true end
	if not found then return nil end
	local best = found.best[home.name]
	if not best then
		best = { home = home, at = 2, clock = 0, steps = {}, next = 1 }
		found.best[home.name] = best
	end
	if not best.done then
		if not Work(best, found, home, upTo, over) then
			if over then
				warm.waits = true
				return nil
			end
			worker:Show()
			best = found.before and found.before[home.name]
			if not best then return nil end
		end
	else
		Redo(best)
	end
	local away = best.index and (G.Number(best.index) or 0) - (G.Number(main.step.index) or 0) or nil
	return best.saved, best.index, away, best.loose == true, true
end

-- What to do with the stone on the way to the next stop. Returns nil if it wouldn't save time there, else
--   "use", saved, what                    use it now
--   "wait", saved, what, left             it's ready in `left` seconds, and that's still quicker
--   "keep", saved, what, index, away      it saves a lot more (`saved`) at guide step `index`, `away` steps on
-- `what` names the next stop.
local function Plan(lead)
	if not T.db.hearth.on or not ns.char or not W.Known() or Shy.Way.Held() or C_Item.GetItemCount(STONE) == 0 then return nil end
	local noted = Home()
	local home = noted and Spot(noted.name, noted.map, noted.x, noted.y)
	if not home then return nil end
	local left = Cooling()
	if left and left > WAIT then return nil end
	if not (lead and lead.north and lead.continent == W.continent) then return nil end
	local saved, known = LeadSaving(home, lead)
	if not known or saved < SAVES then return nil end
	local what = lead and lead.who or "what comes next"
	local best, index, away = Ahead(home)
	if best and best >= SAVES and away and away > 0 and saved < best * BETTER then
		if not left then return "keep", best, what, index, away end
		return nil
	end
	if saved >= SAVES and not left then return "use", saved, what end
	if left and saved - left >= SAVES then return "wait", saved, what, left end
	return nil
end

Hearth.Plan, Hearth.Minutes = Plan, Minutes

-- True while we don't know yet if hearthing beats the way to `stop`, for WEIGH_MOST seconds at most. Route.lua holds
-- the stop back meanwhile, so you don't see a flight first and then the hearthstone.
function Hearth.Weighing(stop)
	if not (blindHome and stop and stop.north) then return false end
	local noted = Home()
	if not noted or blindHome ~= noted.name or blindSpot ~= SpotKey(stop.north, stop.west) then return false end
	return GetTime() - blindSince <= WEIGH_MOST
end

-- The "use it" errand for R.AddErrand (see there for the fields), or nil. It has no place to walk to.
local function Use(lead)
	local plan, saved, what, left = Plan(lead)
	if (plan ~= "use" and plan ~= "wait") or put == what then return nil end
	local home = Home()
	local waiting = plan == "wait"
	-- The route continues from here.
	local lands = not waiting and Spot(home.name, home.map, home.x, home.y) or nil
	return {
		title = waiting and ("Hearth to %s in %s"):format(home.name, Minutes(left)) or ("Hearth to " .. home.name),
		lines = { ("About %s sooner to %s"):format(Minutes(saved - (waiting and left or 0)), what),
			waiting and "Finish up here while it's on cooldown" or nil },
		caption = waiting and "HEARTHSTONE  \194\183  NEARLY READY" or "HEARTHSTONE  \194\183  THE SHORT WAY",
		mark = "home",
		deed = { picture = "home", text = waiting and "Finish up here first"
			or ("Use your hearthstone  \194\183  %s sooner"):format(Minutes(saved)) },
		first = not Busy() or nil,
		route = true,            -- can lead: it replaces the guide's hearth steps
		away = true,             -- goes after the other errands that lead, since you leave the area
		lands = lands,
		wait = waiting and left or nil,
		tip = function(tip)
			tip:AddLine(waiting and "Waiting for your hearthstone beats walking. Do what's nearby first."
				or "Your hearthstone is ready. Nothing ahead needs it more.", 0.6, 0.6, 0.6, true)
		end,
		menu = function(root)
			ns.NotNow(root, "for this trip", function()
				put = what
				ns.Refresh()
			end)
		end,
	}
end

-- The card's note when you should keep the stone for later.
local function Kept(stop)
	if stop.kind == "errand" or stop.kind == "fly" then return nil end
	local plan, saved, _, index, away = Plan(stop)
	if plan ~= "keep" then return nil end
	local view = G.View(index)
	local who = view and view.who
	local at = away == 1 and "at the next step" or ("%d steps on"):format(away)
	local travel = ns.SignColor("home")
	return { text = "Don't hearth yet", color = Shy.UI.colors.text, sign = "home",
		right = "saves " .. Minutes(saved), rightColor = travel,
		tip = { "Your hearthstone", ("Save it for %s, %s. It saves you about %s there."):format(who or "later", at, Minutes(saved)) } }
end

-- How many unfinished quests in your log are turned in within HUB yards.
local function Returns()
	local back = 0
	for _, entry in ipairs(L.order) do
		local quest = not entry.complete and not entry.failed and D.Quest(entry.id)
		for _, token in ipairs(quest and quest.ends or NONE) do
			local thing = (token.kind == "n" or token.kind == "o") and D.Thing(token.kind, token.id)
			if thing and (token.kind == "o" or L.Friendly(thing)) then
				local _, _, _, yards, dungeon = W.Nearest(thing.places)
				if yards and not dungeon and yards <= HUB then
					back = back + 1
					break
				end
			end
		end
	end
	return back
end

-- An inn that could become home: one you're in or pass that isn't home and wasn't turned down. nil if there's none.
-- Returns the inn (from Innkeeper), the inn and home as spots, whether you pass it, Busy(), and home's name.
local function Candidate(lead)
	if not T.db.hearth.on or not ns.char or not W.Known() or C_Item.GetItemCount(STONE) == 0 then return nil end
	local inn = Innkeeper()
	if not inn or Inns()[inn.npc.id] then return nil end
	local busy = Busy()
	local passing = not busy and R.Passing("sethome", inn.map, inn.x, inn.y, lead, INN)
	if not passing and not inn.inside then return nil end
	local noted, name = Home()
	if Here(name) then return nil end
	local there = Spot("inn" .. inn.npc.id, inn.map, inn.x, inn.y)
	local home = noted and Spot(noted.name, noted.map, noted.x, noted.y)
	if not there or (home and W.Between(home.north, home.west, there.north, there.west) <= SAME) then return nil end
	return inn, there, home, passing, busy, name
end
-- The "set it" errand for R.AddErrand, or nil.
local function Set(lead)
	local inn, there, home, passing, busy, name = Candidate(lead)
	if not inn then return nil end
	-- Compare only two final answers. Otherwise an inn shows up as home for a few seconds after a reload.
	local fromHere, _, _, hereLoose, hereDone = Ahead(there)
	local fromHome, homeLoose, homeDone
	if home then fromHome, _, _, homeLoose, homeDone = Ahead(home) end
	local sure = hereDone and not hereLoose and (not home or (homeDone and not homeLoose))
	local gain = sure and math.max(0, fromHere or 0) - math.max(0, fromHome or 0) or 0
	local back = inn.inside and Returns() or 0
	if gain < REHOME and back < BACK then return nil end
	return {
		title = "Make this inn your home",
		lines = { inn.npc.title and ("%s, %s"):format(inn.npc.name, inn.npc.title) or inn.npc.name,
			back >= BACK and ("You turn in %d quests here"):format(back)
				or ("Your hearthstone saves about %s more from here"):format(Minutes(gain)) },
		caption = "INN  \194\183  SET YOUR HEARTHSTONE",
		mark = "home",
		map = inn.map, x = inn.x, y = inn.y, thing = inn.npc, who = inn.npc.name,
		first = (not busy and (passing or inn.inside)) or nil,
		route = true,
		tip = function(tip)
			tip:AddLine((name and name ~= "") and ("Your hearthstone is set to %s."):format(name) or "Your hearthstone isn't set.",
				0.6, 0.6, 0.6, true)
		end,
		menu = function(root)
			root:CreateButton("Not this inn", function()
				Inns()[inn.npc.id] = true
				ns.Refresh()
			end):SetDetail("won't be suggested again")
		end,
	}
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "HEARTHSTONE_BOUND", "PLAYER_UPDATE_RESTING", "BAG_UPDATE_COOLDOWN" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
local resting
events:SetScript("OnEvent", function(_, event)
	if not ns.char then return end
	if event == "BAG_UPDATE_COOLDOWN" then
		local start, duration = C_Container.GetItemCooldown(STONE)
		-- Fires for every cooldown, including the global one after each spell. Secret in combat.
		if issecretvalue(start) or issecretvalue(duration) then return end
		if not duration or duration <= GLOBAL then start, duration = 0, 0 end
		if start == stone.start and duration == stone.lasts then return end
		stone.start, stone.lasts = start, duration
		-- Guide steps that wait on a cooldown refresh through GuideChecks.lua.
		ns.RefreshErrands()
		return
	end
	if event == "HEARTHSTONE_BOUND" then
		W.Update()
		Note(true)
		way = {}
		ns.Refresh()
		return
	end
	local noted = Note(false)
	if event == "PLAYER_UPDATE_RESTING" then
		local now = IsResting() == true
		if now == resting and not noted then return end
		resting = now
		ns.RefreshErrands()
		return
	end
	if noted then ns.Refresh() end
end)

ns.CardSwitch("way", function(root)
	root:CreateCheckbox("Hearthstone", function() return T.db.hearth.on end, function()
		Shy.Settings.Change("Quest", "hearth.on", not T.db.hearth.on)
	end):SetDetail("when it saves time")
end)
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, Kept)

R.AddErrand("hearth", Use, "Using your hearthstone")
R.AddErrand("sethome", Set, "Setting your home inn")
-- Runs the work both errands need ahead of time, over a build's turns (see `warm`). The function given to R.AddWarm
-- returns true when it's done.
local function Warmed(lead)
	Plan(lead)
	if warm.waits then return end
	local inn, there, home = Candidate(lead)
	if not inn then return end
	Ahead(there)
	if warm.waits or not home then return end
	Ahead(home)
end
R.AddWarm(function(over, lead)
	if not lead or not T.db.hearth.on then return true end
	warm.over, warm.waits = over, false
	local ok, err = pcall(Warmed, lead)
	warm.over = nil
	if not ok then error(err, 0) end
	return not warm.waits
end)
