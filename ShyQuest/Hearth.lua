-- The hearthstone as part of the route. When to use it and where to set it are decided here, live,
-- from where the character is and where the guide goes next. A guide's own "hearth to" and "set
-- your hearthstone" steps count as done while this is on (Guide.lua).
--   What lies ahead: the guide's next steps that have a place (G.Places), with a clock run along
--     them. The clock adds the way from one to the next (R.Travel) and what each takes (R.Effort:
--     how many, the drop chance, how far apart the spawns are, other players). Only the steps
--     within the stone's hour count. What comes after is another use.
--   Using it: a row that leads when home is the quicker way to what comes next. If a step within
--     that hour is a use that saves a good deal more, the card says to save it instead.
--   Nearly ready: with a few minutes left on the stone and a use worth the wait, the row says so.
--   Setting it: a stop at an inn the character is in or passes, when the stone would save a good
--     deal more from there than from home on the way ahead, or when several of the log's quests
--     are turned in around it.
--   Where home is: the game names it (GetBindLocation) but not its place. The place is noted when
--     the stone is set, and whenever the character rests where the name says (ns.char.home).
-- The stone is never used for you. Setting it is: talking to the inn row's innkeeper picks the
-- bind line and answers the game's question (GuideTalk.lua, under "Auto set hearthstone").

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide

local Hearth = {}
ns.Hearth = Hearth

T.defaults.hearth = { on = true }     -- the hearthstone as rows on the card

local STONE = 6948
local GLOBAL = 2              -- seconds: a cooldown no longer than this is the global one
local SAVES = 90             -- seconds of travel the stone has to save
local CAST = 10              -- seconds it takes to use
local BETTER = 0.5           -- used now when that saves at least this share of the best use ahead
local WAIT = 300             -- seconds: a stone this near ready is waited for
local HOUR = 3600            -- seconds the stone cools down for
local AHEAD = 40             -- guide steps looked at, at most, for the uses within that hour
local TALKS = 20             -- seconds a step takes besides its kills and gathering
local REHOME = 120           -- seconds more the stone has to save from an inn for it to be worth making home
local INN = 150              -- yards, straight: an innkeeper this near is the inn the character stands in
local HUB = 400              -- yards: a hand-in this near brings the character back to the inn
local BACK = 3               -- hand-ins to come back for that make an inn worth being home
local SAME = 300             -- yards: home this near an inn is that inn
local REDO = 400             -- yards walked before what the stone saves is worked out whole again

local put                    -- "Not now": what the stone was not used for

-- This character's: home = { name, map, x, y }, inns = { [innkeeper] = true } not wanted as home.
local function Inns()
	ns.char.inns = ns.char.inns or {}
	return ns.char.inns
end

local function Busy()
	return InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
end

-- Seconds from one place to another, a journey worked out whole once and kept while the journeys stand (R.forgotten
-- counts a flight learned, a fall or water walked, the roads kept to, a carrying off). The same legs come round at
-- every refresh of the guide's places. A journey that is settled is kept; one still being worked out is kept LOOSE
-- seconds as it stands, then asked again. Then whether it was settled, and whether it is known: the journey's
-- own seconds, not the least a walk too long to work out can take (a leg's rough) nor a guess where there is no way.
-- (legs.from[from][to]: a leg by its two ends as numbers (Ends), { seconds, kept: settled, rough, at, paused }.)
local legs = { gen = -1, n = 0, from = {} }
local LEGS_MOST = 600
local LOOSE = 5
local WEIGH_MOST = 5         -- seconds at most the route is held back waiting on the stone
-- A leg's two ends as numbers, each to the yard: where from (with its continent) and where to. (A string made for
-- every leg asked was most of what the way ahead made a frame.)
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
-- urgent: for the stop that leads now (LeadSaving). Its walks get the ground's whole frame share and wake us as soon
-- as they finish, never sleeping LOOSE seconds between hops.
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
	-- (One that stopped on its own time is asked again at the next fitting, not kept for LOOSE.)
	if leg then
		leg.seconds, leg.at, leg.paused = seconds, now, paused or nil
	else
		row[to] = { seconds = seconds, at = now, paused = paused or nil }
		legs.n = legs.n + 1
	end
	return seconds, false, false
end

-- The nearest innkeeper of the character's side: { npc, map, x, y, yards, inside: within INN }. Every innkeeper of the data is
-- asked how far, so the answer is kept until the character has walked INN_REDO yards from where it was found
-- (or been carried off, R.forgotten), when an inn too far to matter then can't have come within INN.
local innkeeper = { gen = -1 }
local INN_REDO = 100             -- yards walked before the nearest inn is looked for again, when none is near
local INN_ROUND = INN * 3 + INN_REDO * 3   -- yards: with one near, the innkeepers this near are asked again until then; the rest can't be the nearest
local function Innkeeper()
	local kept = innkeeper
	local same = kept.gen == R.forgotten and kept.continent == W.continent and kept.north
		and W.Between(W.north, W.west, kept.north, kept.west) < INN_REDO
	if same and (not kept.best or kept.best.yards > INN * 3) then return kept.best end
	local best
	-- (One near: how far it is now is asked at every build, of the few round here and not of every inn there is.)
	for _, npc in ipairs(same and kept.near or NONE) do
		local map, x, y, yards, dungeon = W.Nearest(npc.places)
		if map and yards and not dungeon and (not best or yards < best.yards) then
			best = { npc = npc, map = map, x = x, y = y, yards = yards, inside = W.Distance(map, x, y) <= INN }
		end
	end
	if best then return best end
	-- (The ground is asked nearest by the line first. The way over the ground is never shorter than the line, so once
	-- an inn is farther by the line than INN_ROUND and than the nearest found, it and the rest can't be near nor the
	-- nearest: they aren't asked. What is near and the nearest come out as asking all would have them, in the data's order.)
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

-- Whether the place the game names as home is where the character stands.
local function Here(name)
	return name ~= nil and name ~= "" and (name == GetSubZoneText() or name == GetMinimapZoneText() or name == GetZoneText())
end

-- Home as a place, when it is known; and the game's name for it.
local function Home()
	local name, home = GetBindLocation(), ns.char.home
	if home and home.name == name then return home, name end
	return nil, name
end

-- A place as the reckoning below takes it: { name, continent, north, west }, or nil off this continent.
local function Spot(name, map, x, y)
	local spot = { name = name }
	spot.continent, spot.north, spot.west = W.ToWorld(map, x, y)
	if spot.north and spot.continent == W.continent then return spot end
end

-- Notes where home is: at the inn the character stands in, when it was just set there (`set`) or
-- the game's name for home says here.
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

-- Whether home is the inn the character stands in already: talking to its innkeeper again, to
-- sell or for a quest, does not set it again (GuideTalk.lua).
function Hearth.AtHome()
	local noted, name = Home()
	if Here(name) then return true end
	local home = noted and Spot(noted.name, noted.map, noted.x, noted.y)
	return home ~= nil and W.north ~= nil and W.Between(home.north, home.west, W.north, W.west) <= SAME
end

-- The stone's cooldown as last read out of a fight: { start, lasts } (the events below keep it).
local stone = {}
-- Seconds until the stone can be used again; nil when it can be now.
local function Cooling()
	local start, duration = C_Container.GetItemCooldown(STONE)
	-- (Secret in a fight: the last one read stands.)
	if issecretvalue(start) or issecretvalue(duration) then start, duration = stone.start, stone.lasts end
	if not start or start == 0 or not duration or duration == 0 then return nil end
	local left = start + duration - GetTime()
	return left > 0 and left or nil
end

-- "4 min", "under a minute".
local function Minutes(seconds)
	if seconds < 60 then return "under a minute" end
	return ("%d min"):format(math.floor(seconds / 60 + 0.5))
end
Hearth.Cooling, Hearth.Minutes, Hearth.STONE = Cooling, Minutes, STONE   -- (NoPath.lua: the stone as a way out)

-- What the stone saves
-- Seconds sooner a place is reached from home than from another place, the cast taken off. Then whether that
-- is known: both journeys settled, and the one from home its own seconds (the least it can take, taken from a
-- walk that is known, is a saving nobody has). And whether both are settled: asking again gives the same.
-- The least a trip on this continent can take, worked out at once, with no ground asked: on your own feet (or
-- mount) as the crow flies to any flight point or ride, between any two flight points by air as the crow flies,
-- each other ride (a boat, the tram, a portal) by its time aboard, and on foot again from where it ends. Every
-- real way is at least that long, so a stone that beats it wins before the slow walks are known.
-- Kept by where from and to, until R.Forget.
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

-- The stone's side first: its walk from home is short and found at once. While the way from here is still being
-- worked out, the least it can take stands in for it: a stone that beats even that saves at least so much.
-- The other way round: while the way from home is still being worked out, even the least it can take may already
-- prove the stone can't save enough, so the route isn't held back for it.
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
-- What the stone saves on the way to the stop that leads, worked out once for that stop and home: each is two
-- journeys worked out whole, and it was asked at every errand fitting (a kill, a loot). Again only for another
-- stop or home, somewhere else at once (R.Forget), or a good walk nearer or farther. Then whether it is known
-- (Saving): while a journey of it is being worked out it is not, nor kept, and is asked again (leadOpen).
local leadSaved = {}
local leadOpen
-- The stop whose saving is still open with nothing known of it yet, and since when: meanwhile the route
-- holds back that stop's way (Hearth.Weighing), so a flight never leads a moment before the stone does.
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
	-- (Walking nearer or farther moves what the stone saves by the seconds of the walk: it is worked out whole,
	-- two journeys, again every REDO yards, and between them moved by the walk.)
	-- (... at the character's pace: Shy.Way.Pace.)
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
		-- (Worked out again while its journeys are still being worked out: what was known stands until they are.)
		return moved, kept.known
	end
	return saved, known
end

-- The way ahead's work runs BUDGET milliseconds a frame, inside a build or on the worker's frames after it: every
-- asking in one frame (the stone's row, the inn's, the card's note, the worker) shares the one deadline.
local BUDGET = 3
local worker = CreateFrame("Frame")
worker:Hide()
local frameBudget = { at = nil, upTo = 0 }
-- A build in turns works the way ahead out before its errands ask (Warm): warm.over says when its turn is spent, and
-- warm.waits that something stopped for it, to go on in its next turn. The worker is left alone meanwhile.
local warm = { over = nil, waits = false }
local function Deadline()
	local now = GetTime()
	if frameBudget.at ~= now then frameBudget.at, frameBudget.upTo = now, debugprofilestop() + BUDGET end
	return frameBudget.upTo
end

-- What lies ahead: the guide's next places, each with the seconds it takes. Read again whenever the guide is
-- (G.asked: every route asked for) or you are somewhere else at once (R.forgotten), but what was worked out for it
-- stands while it reads the same: the same places in the same order, each taking as long.
-- (What each place takes asks the route what every task there costs: as much work as a build's own goals. It is read
-- a place at a time until `upTo`, and on the worker's frames after that. Meanwhile the way as it read before stands,
-- as it does while its uses are worked out: reading.)
local way = {}
local reading                -- the way being read again: { ..., places, at, seconds }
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
-- True once it is read whole (then true again where it reads otherwise than before); false when the clock ran to
-- `upTo` first, or over() said the build's turn is spent.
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
	-- What was worked out for the way as it read before stands while the new one is worked out (before): a
	-- kill moves what each place takes, and the inn's row or the stone's must not go and come back meanwhile.
	-- Not across a journey forgotten, another guide or another home.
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
-- (With over, a build's warming: nil, nil and true while it waits for the next turn.)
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
			-- (Only the way of this guide and these journeys stands meanwhile.)
			if not (way.places and way.forgotten == forgotten and way.guide == guide) then return nil end
		end
	end
	return way, main
end

-- The best use of the stone with home at `home`, among the places within the stone's hour (only what comes within
-- the hour is lost by using the stone now). Worked out in two passes, BUDGET milliseconds at a go and the rest over
-- the frames after (the route is told once it is known):
--   the walks: from each place to the next, on the way's own clock, up to the hour
--   the uses: a use saves the walk to a place less the way there from home, so never more than that walk less the
--     cast. The longest walks are asked first, and the rest left as soon as none of them can beat the best found:
--     a few journeys from home instead of one for every place.
-- A journey still being worked out makes the answer loose: it is worked out again LOOSE seconds on.

local function Longest(a, b)
	if a.walk ~= b.walk then return a.walk > b.walk end
	return a.order < b.order
end

-- True once `best` is worked out whole; false when the clock ran to `upTo` first, or over() said the build's turn is
-- spent.
local stepPool = {}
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
		-- (Only a way from home that is known is a use of the stone: Saving.)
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

-- A loose answer is worked out again behind what shows (best.redo: the same two passes, afresh), LOOSE seconds on
-- when it is next asked for or the ground says ways were found, and takes the answer's place when it is done.
-- The route hears of it only where the answer is another one: its errand rows are fitted again, never the
-- whole route built (a build for every pass of every loose journey was a hitch every few seconds of a walk).
local function Redo(best)
	if best.redo or not (best.done and best.loose) or GetTime() - best.since < LOOSE then return false end
	best.redo = { home = best.home, at = 2, clock = 0, steps = {}, next = 1 }
	worker:Show()
	return true
end

worker:SetScript("OnUpdate", Shy.Clocked("hearth: the way ahead", function(self)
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
do
	local waiting = false
	local function Again()
		waiting = false
		for _, best in pairs(way.best or {}) do Redo(best) end
		-- (What the stone saves on the way to what leads was asked before its journeys were known: asked again.)
		if leadOpen then
			leadOpen = nil
			ns.RefreshErrands()
		end
	end
	Shy:On("SHY_TERRAIN", function(why)
		if why ~= "found" then return end
		-- (What the stone saves on the way to what leads: asked again right away, not LOOSE seconds on.)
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

-- Seconds saved, the step it is before, and how many of the character's steps on that is; nil while it is being
-- worked out, and where no place ahead has a way from home that is known. Then whether the answer is loose: made
-- of journeys still being worked out (after a reload, rough walks where a flight will be found), and worked out
-- again behind what shows. And true once it is worked out.
-- (While a build warms it, warm.over: the build's turn, not the worker's frames, and warm.waits when it stops.)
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
			-- (Meanwhile, what was worked out for the way as it read before: Way.)
			best = found.before and found.before[home.name]
			if not best then return nil end
		end
	else
		Redo(best)
	end
	local away = best.index and (G.Number(best.index) or 0) - (G.Number(main.step.index) or 0) or nil
	-- (Worked out, with nothing saved: no place ahead has a way from home that is known. The last result says
	-- it was worked out.)
	return best.saved, best.index, away, best.loose == true, true
end

-- What to do with the stone now, for what leads:
--   "use", saved, what            it is ready and home is the quicker way
--   "wait", saved, what, left     it is ready in `left` seconds, and worth that wait
--   "keep", saved, what, index, away    a step `away` steps on saves a good deal more: `saved` there
--   nil                           nothing to say
-- All three only when the stone would save time on the way to what leads: with home no quicker
-- (what leads is near home, or you are), there is nothing to use it for and nothing to keep it from.
local function Plan(lead)
	if not T.db.hearth.on or not ns.char or not W.Known() or C_Item.GetItemCount(STONE) == 0 then return nil end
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
		-- (Said only while the stone is ready: a stone that is cooling is not being kept.)
		if not left then return "keep", best, what, index, away end
		return nil
	end
	if saved >= SAVES and not left then return "use", saved, what end
	if left and saved - left >= SAVES then return "wait", saved, what, left end
	return nil
end

-- (For a class's teleport, which is offered only when it beats the stone: Teleport.lua.)
Hearth.Plan, Hearth.Minutes = Plan, Minutes

-- True while the stone is still being weighed against the way to `stop`, with nothing known of it yet, for up
-- to WEIGH_MOST seconds (a slow search doesn't hold the stop for long).
function Hearth.Weighing(stop)
	if not (blindHome and stop and stop.north) then return false end
	local noted = Home()
	if not noted or blindHome ~= noted.name or blindSpot ~= SpotKey(stop.north, stop.west) then return false end
	return GetTime() - blindSince <= WEIGH_MOST
end

-- Using it, as a route errand with nowhere to go (R.AddErrand), or nil.
local function Use(lead)
	local plan, saved, what, left = Plan(lead)
	if (plan ~= "use" and plan ~= "wait") or put == what then return nil end
	local home = Home()
	local waiting = plan == "wait"
	-- (Where it sets the character down: the way on to what comes next is from there, not from here.)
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
		route = true,            -- (The guide's own "hearth" steps count as done: this is the way now.)
		away = true,             -- (Whatever else goes first is done before it: a bank, a trainer, a vendor here.)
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

-- The card's note under the stop that leads (ns.cardNotes): the stone is kept for a step ahead.
local function Kept(stop)
	if stop.kind == "errand" or stop.kind == "fly" then return nil end
	local plan, saved, _, index, away = Plan(stop)
	if plan ~= "keep" then return nil end
	local view = G.View(index)
	local who = view and view.who
	-- A row of its own under the hearthstone's emblem, so it is never read as the step's: what to do
	-- and what it saves on one line; what it is kept for on its hover.
	local at = away == 1 and "at the next step" or ("%d steps on"):format(away)
	local travel = ns.SignColor("home")
	return { text = "Don't hearth yet", color = Shy.UI.colors.text, sign = "home",
		right = "saves " .. Minutes(saved), rightColor = travel,
		tip = { "Your hearthstone", ("Save it for %s, %s. It saves you about %s there."):format(who or "later", at, Minutes(saved)) } }
end

-- How many of the log's unfinished quests are handed in within HUB yards of here.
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

-- Making an inn home, as a route errand (R.AddErrand), or nil: the inn the character stands in
-- or passes (R.Passing), when on the guide's way ahead the stone would save REHOME seconds more
-- from there than from where home is now; or, standing in it, when BACK or more of the log's
-- quests come back to it. Not the inn that is home already, nor one turned down.
-- The inn Set weighs as home: the inn, it and home as places, whether you pass it, and the game's name for home.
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
local function Set(lead)
	local inn, there, home, passing, busy, name = Candidate(lead)
	if not inn then return nil end
	-- What the stone would save on the way ahead from here, over what it saves from home. Only on two whole
	-- answers: with either still being worked out, or made of journeys that are (just after a reload), the
	-- one that is ready would stand against nothing, and an inn be offered as home for a few seconds.
	local fromHere, _, _, hereLoose, hereDone = Ahead(there)
	local fromHome, homeLoose, homeDone
	if home then fromHome, _, _, homeLoose, homeDone = Ahead(home) end
	local sure = hereDone and not hereLoose and (not home or (homeDone and not homeLoose))
	-- (From either, nothing where no way ahead is known from it: a home too far to reckon from saves nothing known.)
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
		-- (In passing or standing in it: part of the way, as the guide's "set your hearthstone" steps were.)
		first = (not busy and (passing or inn.inside)) or nil,
		route = true,
		tip = function(tip)
			tip:AddLine((name and name ~= "") and ("Your hearthstone is set to %s."):format(name) or "Your hearthstone isn't set.",
				0.6, 0.6, 0.6, true)
		end,
		menu = function(root)
			-- (For good: nothing suggests this inn again. The row says so.)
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
-- The game says its cooldowns changed after every spell and potion: only the stone's own matters here.
local resting
events:SetScript("OnEvent", function(_, event)
	if not ns.char then return end
	if event == "BAG_UPDATE_COOLDOWN" then
		local start, duration = C_Container.GetItemCooldown(STONE)
		-- (Secret in a fight: read again at the next event out of one.)
		if issecretvalue(start) or issecretvalue(duration) then return end
		-- (A global cooldown, which every spell cast begins, is the stone ready: it is a cooldown worth waiting
		-- for only when it is more than that.)
		if not duration or duration <= GLOBAL then start, duration = 0, 0 end
		if start == stone.start and duration == stone.lasts then return end
		stone.start, stone.lasts = start, duration
		-- Only the stone's errand rows read its cooldown. A guide step that waits on a cooldown is refreshed by
		-- GuideChecks.lua, so the stops and the guide are not built again here.
		ns.RefreshErrands()
		return
	end
	if event == "HEARTHSTONE_BOUND" then
		W.Update()
		Note(true)
		-- (What the stone saves from home is reckoned again.)
		way = {}
		ns.Refresh()
		return
	end
	local noted = Note(false)
	-- (Resting come or gone is read by the errands alone: the stops and the guide stand.)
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
		T.db.hearth.on = not T.db.hearth.on
		ns.Apply()
	end):SetDetail("when it saves time")
end)
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, Kept)

R.AddErrand("hearth", Use, "Using your hearthstone")
R.AddErrand("sethome", Set, "Setting your home inn")
-- What the two errands ask of the way ahead, worked out over a build's turns before they ask it (R.AddWarm): the
-- stone's use for what leads (Plan), then the inn's against home (Set). True once it is. Without the lead (the
-- warmers asked before the route is ordered) there is nothing to weigh yet.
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
