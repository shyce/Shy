-- Finds the quickest way between two places, on foot and by flight, boat, zeppelin, airboat, tram and portal.
--
-- Data\Transit.lua has every "stop" (flight point, dock, tower, tram door, portal), the "rides" between them, and
-- how long the walks between nearby stops take. That's a graph, and searching it is fast. Only the walks at both
-- ends need Ground.lua, which is slow. So:
--   1. Each of those walks starts at the least it can take: a straight line.
--   2. The quickest way is found, and Ground.lua is asked about the walks on it.
--   3. That repeats until every walk on the quickest way is known.
-- Walks over T.REACH yards are only asked about when they're the first one you'd walk. Far places on the same
-- ground are walked from stop to stop.
--
--   local T = Shy.Way
--   T.Place(world, north, west [, opts]) -> place      { world, north, west, up, level, name }
--        opts.up: its height, to tell the top of a tower from its foot. opts.level: T.GROUND, T.UNDER or T.ABOVE.
--   T.OnMap(map, x, y [, opts]) -> place or nil        x and y are 0 to 1
--   T.Here() -> place or nil                           your position, or where your ride or flight lands
--                                                      (place.aboard says which kind)
--   T.Journey(from, to [, opts]) -> journey, state, paused
--   T.Journey(from, { place, place, ... } [, opts])    to whichever is reached first (journey.goal)
--        journey = { seconds, goal, key, n, [1..n] = leg }
--        leg = { by = "walk" | "flight" | "boat" | "zeppelin" | "airboat" | "tram" | "portal",
--                from, to = places. For a ride they're stops, which also have by, name, whose ("A", "H" or "" for
--                     both) and node (flight points)
--                seconds = the whole leg, waiting included
--                aboard = seconds riding, wait = average seconds waiting, every = seconds between departures
--                sure = the time comes from riding it before, ride = its key
--                far = true: a walk too long to work out. seconds is the least it can take. }
--        state: nil when done. nil without a journey: there's no way.
--               "far": it has a walk too long to work out, and there's no other way.
--               "working": not done. journey is the best so far, or nil. journey.doing = { from, to } is the walk
--               being worked out. SHY_TERRAIN fires when there's more.
--        paused: with "working", it only ran out of time (PLAN) and continues when you call again. Without paused,
--               calling again before SHY_TERRAIN or opts.done changes nothing.
--        opts.lead: the journey you're following. It's kept until another is clearly quicker (STAY).
--        opts.by: { flight = false, boat = false, ... }: rides not to use
--        opts.now: don't return until it's done. Slow, for tools only.
--        opts.done: called once when a walk it's waiting for is known, so you can call again without waiting for
--               SHY_TERRAIN
--        While T.Held() (Way.lua) it's always nil, "working".
--   T.Follow(journey), T.Following() -> journey        the journey you're being led along, or nil
--   T.Flights() -> { [node] = true }                   the flight points this character knows
--   T.KnowsFlight(name) -> bool                        name can be a part of it ("Crossroads")
--   T.FlightsRead([world]) -> bool                     whether we know which ones they know in that world (default:
--                                                      here). True after opening a flight master's map there.
--   T.FlightNew(node) -> bool                          true if we're sure they don't know it
--   T.CanFly(from, to) -> bool or nil                  whether they can fly to the point named `to` (or a part of its
--                                                      name) from the flight master near the place `from`, or from
--                                                      anywhere if that's nil. nil if their side has no such point.
--   T.Learn(node [, quiet])                            adds a flight point. quiet: don't fire SHY_TERRAIN.
--   T.Kept(ride, seconds [, aboard])                   saves how long a ride took, with the wait, or without it if
--                                                      aboard is true. Averages the last few.
--   T.Rides(), T.Stops()                               rides: { from, to, by, aboard, wait, whose, key, line, boat }
--   T.Boats(), T.Legs()                                see their definitions
--   T.Via(ride) -> { stop, ... }                       the stops on the way
--   T.RideSeconds(ride [, aboard]) -> seconds, sure    how long it takes, with the wait, or without it if aboard is
--                                                      true
--
-- Event: SHY_JOURNEY (to, journey, state) when a journey being worked out changes, and when it's done.

local _, ns = ...
local T = Shy.Way
local Flight = T.Flight

local FOOT = 7               -- running speed, yards a second
local BOUND = 1.05           -- nobody walks a straight line faster than your speed times this
local PACE = FOOT            -- your speed (T.Pace), updated by T.Journey
local RUN = PACE * BOUND
local TALK = 10              -- seconds spent at the flight master
local STAY = 1.2             -- a new journey must be this many times quicker to replace the one you follow
local LEAD_NEAR = 40         -- that one still counts if it ends within this many yards of the new destination
-- A ride is only used if it takes at most GAIN times as long as walking, and saves SPARE seconds.
local GAIN = 0.9
local SPARE = 45
local LONGEST = 1800         -- seconds. A longer time wasn't just the ride, so it isn't saved.
local RUNS = 5               -- saved times average this many rides
local BIG = 1e12
-- The longest walk Ground.lua is asked about, in yards. The walks in Transit.lua go up to the same distance.
T.REACH = 4000
local NEAREST = 3            -- how many stops to use if none is within REACH
local LANDMARK = 1500        -- if the ends are further apart than this, ask about the walk to the nearest stop first
local PLAN = 1               -- milliseconds T.Journey may take per call

local SIDE = { Alliance = "A", Horde = "H" }

-- Places ------------------------------------------------------------------------------------------

function T.Place(world, north, west, opts)
	local place = { world = world, north = north, west = west }
	if opts then place.up, place.level, place.name = opts.up, opts.level, opts.name end
	return place
end

local mapVec
function T.OnMap(map, x, y, opts)
	if not mapVec then
		mapVec = CreateVector2D(x, y)
	elseif mapVec.SetXY then
		mapVec:SetXY(x, y)
	else
		mapVec.x, mapVec.y = x, y
	end
	local world, spot = C_Map.GetWorldPosFromMapPos(map, mapVec)
	if not world or not spot then return nil end
	local north, west = spot:GetXY()
	local place = T.Place(world, north, west, opts)
	place.map, place.x, place.y = map, x, y
	return place
end

function T.Here()
	local ride = T.Riding and T.Riding()
	if ride then
		local to = ride.goal or ride.to
		if not to then return nil end
		local place = T.Place(to.world, to.north, to.west, { up = to.up, name = to.name })
		place.map, place.x, place.y, place.aboard = to.map, to.x, to.y, ride.by
		return place
	end
	if UnitOnTaxi("player") and Flight then
		local world, north, west = Flight.Landing()
		if world then
			-- The height of the flight master you'll land next to.
			local up = T.Tier.LandedAt(world, north, west)
			local place = T.Place(world, north, west, { up = type(up) == "number" and up or nil })
			place.aboard = "flight"
			return place
		end
		return nil
	end
	local world, north, west = Shy.Here(true)
	if not world then return nil end
	return T.Place(world, north, west)
end

local function Straight(a, b)
	return math.sqrt((a.north - b.north) ^ 2 + (a.west - b.west) ^ 2)
end

-- The stops ---------------------------------------------------------------------------------------
-- Shy.Way.data.transit (Data\Transit.lua). `from`, `to` and `stop` are indexes into stops.
--   stops   { by, world, north, west, up, whose, name, id, node, map, x, y }. x and y go to 10000.
--   rides   { from, to, by, seconds aboard, seconds waiting, whose, boat }
--   boats   { by, whose, stop, seconds stopped, seconds to the next, stop, ... }. legs has their lines.
--   walks   [from] = { stop, seconds, stop, seconds, ... }

local made                   -- that data as stops, rides, boats and legs (Made)
local version = 0            -- goes up when a flight point or a ride's time is learned

-- Adds the walks between stops to `made`, without the ones that can't be right: too far apart, or faster than
-- running in a straight line (allowing for the world's longest lift). One bad walk could send you the wrong way.
-- made.dropped counts them. made.walkTo[from][to] has the same seconds for looking one up.
local WALK = { far = 4000, slack = 5 }   -- yards, seconds
local function Walks(made, data)
	local reach = {}   -- world -> yards covered by its longest lift
	local function Reach(world)
		local far = reach[world]
		if not far then
			far = 0
			local lifts = T.data.lifts and T.data.lifts[world]
			for at = 1, lifts and #lifts - 4 or 0, 5 do
				local yards = math.sqrt((lifts[at] - lifts[at + 2]) ^ 2 + (lifts[at + 1] - lifts[at + 3]) ^ 2)
				if yards > far then far = yards end
			end
			reach[world] = far
		end
		return far
	end
	local walks, walkTo, dropped = {}, {}, 0
	for index, list in pairs(data.walks or {}) do
		local from, out, n, to_ = made.stops[index], {}, 0, {}
		for at = 1, #list, 2 do
			local to, seconds = made.stops[list[at]], list[at + 1]
			local yards = from and to and from.world == to.world and Straight(from, to)
			if yards and yards <= WALK.far and seconds + WALK.slack >= (yards - Reach(from.world)) / (FOOT * BOUND) then
				out[n + 1], out[n + 2] = list[at], seconds
				n = n + 2
				to_[list[at]] = seconds
			else
				dropped = dropped + 1
			end
		end
		if n > 0 then walks[index], walkTo[index] = out, to_ end
	end
	made.walks, made.walkTo, made.dropped = walks, walkTo, dropped
end

local function Made()
	local data = T.data.transit
	if not data then return nil end
	if made and made.data == data then return made end
	made = { data = data, stops = {}, rides = {}, out = {}, byWorld = {}, flights = {}, byNode = {}, byKey = {} }
	for index, raw in ipairs(data.stops) do
		local stop = T.Place(raw[2], raw[3], raw[4], { up = raw[5] ~= false and raw[5] or nil, name = raw[7] })
		stop.by, stop.whose, stop.id, stop.index = raw[1], raw[6] or "", raw[8] or tostring(index), index
		stop.node = raw[9] ~= false and raw[9] or nil
		if raw[10] then stop.map, stop.x, stop.y = raw[10], raw[11] / 10000, raw[12] / 10000 end
		made.stops[index] = stop
		made.out[index] = {}
		local here = made.byWorld[stop.world] or {}
		made.byWorld[stop.world] = here
		here[#here + 1] = stop
		if stop.by == "flight" and stop.node then
			made.flights[#made.flights + 1] = stop
			made.byNode[stop.node] = stop
		end
	end
	made.boats, made.legs = {}, {}
	for index, raw in ipairs(data.boats or {}) do
		local boat = { by = raw[1], whose = raw[2] or "", calls = {}, index = index }
		local lines = data.legs and data.legs[index] or {}
		for k = 3, #raw - 2, 3 do
			local n = #boat.calls + 1
			boat.calls[n] = { stop = made.stops[raw[k]], halted = raw[k + 1], sailed = raw[k + 2], line = lines[n] }
		end
		made.boats[index] = boat
	end
	for index, raw in ipairs(data.rides) do
		local from, to = made.stops[raw[1]], made.stops[raw[2]]
		local ride = { from = from, to = to, by = raw[3], aboard = raw[4], wait = raw[5] or 0, whose = raw[6] or "",
			key = raw[3] .. ":" .. from.id .. ">" .. to.id, line = data.lines and data.lines[index] or nil,
			boat = raw[7] and made.boats[raw[7]] or nil }
		made.rides[#made.rides + 1] = ride
		made.byKey[ride.key] = ride
		local out = made.out[raw[1]]
		out[#out + 1] = ride
	end
	-- A leg goes from one of a boat's stops to the next. If the data has no boats, every ride with a line is a leg.
	for _, boat in ipairs(made.boats) do
		local count = #boat.calls
		boat.legs = {}
		for n, call in ipairs(boat.calls) do
			local nextCall = boat.calls[n % count + 1]
			local leg = { from = call.stop, to = nextCall.stop, by = boat.by, whose = boat.whose, line = call.line,
				boat = boat, call = n, aboard = call.sailed,
				key = boat.by .. ":" .. call.stop.id .. ">" .. nextCall.stop.id .. "@" .. boat.index }
			for _, ride in ipairs(made.out[call.stop.index]) do
				if ride.boat == boat and ride.to == nextCall.stop then leg.ride = ride end
			end
			made.legs[#made.legs + 1] = leg
			boat.legs[n] = leg
		end
	end
	if #made.boats == 0 then
		for _, ride in ipairs(made.rides) do
			if ride.line then
				made.legs[#made.legs + 1] = { from = ride.from, to = ride.to, by = ride.by, whose = ride.whose, line = ride.line,
					aboard = ride.aboard, ride = ride, key = ride.key }
			end
		end
	end
	Walks(made, data)
	return made
end

-- "A", "H", or "" for a character that hasn't picked one.
local function Side()
	return SIDE[UnitFactionGroup("player") or ""] or ""
end

local function Mine(whose, side)
	return whose == "" or side == "" or whose:find(side, 1, true) ~= nil
end

-- The flight points this character knows (ShyWayDB.flightPoints[guid] = { [node] = true }). Lists saved before
-- version 2 had points they didn't know, so they're cleared.
local KEPT = 2
local function Known()
	local saved = T.Saved()
	if saved.flightPointsKept ~= KEPT then
		saved.flightPoints, saved.flightPointsKept = {}, KEPT
	end
	saved.flightPoints = saved.flightPoints or {}
	local who = UnitGUID("player") or "?"
	local known = saved.flightPoints[who]
	if not known then
		known = {}
		saved.flightPoints[who] = known
	end
	return known
end

function T.Flights()
	return Known()
end

-- What we've read of this character's flight points (ShyWayDB.flightsRead[guid]):
--   [world] = true           a flight master's map was open there. It only shows that world.
--   seen = { [node] = true } points a map showed
--   born = true              we've had them since level 1, so we haven't missed any
local function Read()
	local saved = T.Saved()
	saved.flightsRead = saved.flightsRead or {}
	local who = UnitGUID("player") or "?"
	local mine = saved.flightsRead[who]
	if type(mine) ~= "table" then
		mine = {}
		saved.flightsRead[who] = mine
	end
	return mine
end

function T.FlightsRead(world)
	local read = Read()
	if read.born then return true end
	if world == nil then
		local here = T.Here()
		world = here and here.world
	end
	return world ~= nil and read[world] == true
end

-- A flight master's map only shows the points you know and can reach from there, so one it didn't show may still be
-- known. But if it has a direct flight to a point the map did show, it would have been shown too.
function T.FlightNew(node)
	if Known()[node] then return false end
	local read = Read()
	if read.born then return true end
	local paths, shown = T.data.flightPaths or {}, read.seen or {}
	for other in pairs(shown) do
		if (paths[node] and paths[node][other]) or (paths[other] and paths[other][node]) then return true end
	end
	return false
end

function T.KnowsFlight(name)
	local m = Made()
	if not (m and name and name:find("%w")) then return false end
	local known, wanted = Known(), name:upper()
	for _, stop in ipairs(m.flights) do
		if known[stop.node] and stop.name and stop.name:upper():find(wanted, 1, true) then return true end
	end
	return false
end

local BESIDE = 150           -- a flight master is within this many yards of their flight point
local function Beside(m, place, side)
	local best, least
	for _, stop in ipairs(m.flights) do
		if stop.world == place.world and Mine(stop.whose, side) then
			local yards = Straight(stop, place)
			if yards <= BESIDE and (not least or yards < least) then best, least = stop, yards end
		end
	end
	return best
end

-- They don't have to know the point they start at: talking to its flight master teaches it.
function T.CanFly(from, to)
	local m = Made()
	if not (m and type(to) == "string" and to:find("%w")) then return nil end
	local side, known, wanted = Side(), Known(), to:upper()
	local start = from and Beside(m, from, side)
	local named = false
	for _, stop in ipairs(m.flights) do
		if Mine(stop.whose, side) and stop.name and stop.name:upper():find(wanted, 1, true) then
			named = true
			if known[stop.node] and (not start or (start ~= stop and start.world == stop.world
				and (not (Flight and T.data.flightPaths) or Flight.Route(start.node, stop.node, known) ~= nil))) then
				return true
			end
		end
	end
	if not named then return nil end
	return false
end

function T.Rides()
	local m = Made()
	return m and m.rides or {}
end

-- Also returns how many bad walks the data has (Walks).
function T.Stops()
	local m = Made()
	if not m then return {}, 0 end
	return m.stops, m.dropped
end

-- Boats, zeppelins and airboats: { by, whose, calls, legs, index }.
--   calls   its stops in order: { stop, halted = seconds it waits there, sailed = seconds to the next, line }
--   legs    boat.legs[n] leaves from boat.calls[n]: { from, to, by, whose, line, boat, call = n, aboard = seconds,
--           ride, key }
function T.Boats()
	local m = Made()
	return m and m.boats or {}
end

function T.Legs()
	local m = Made()
	return m and m.legs or {}
end

local NONE = {}
function T.Via(ride)
	local boat = ride and ride.boat
	if not boat then return NONE end
	local calls, count = boat.calls, #boat.calls
	for n, call in ipairs(calls) do
		if call.stop == ride.from then
			local out = {}
			for k = 1, count - 1 do
				local stop = calls[(n + k - 1) % count + 1].stop
				if stop == ride.to then return out end
				out[#out + 1] = stop
			end
		end
	end
	return NONE
end

function T.Learn(node, quiet)
	local known, m = Known(), Made()
	local stop = node and m and m.byNode[node]
	if stop and not Mine(stop.whose, Side()) then return end
	if node and not known[node] then
		known[node] = true
		version = version + 1
		if not quiet then Shy:Fire("SHY_TERRAIN", "flights") end
	end
end

-- Only rebuild the graphs if the landing saved a new flight time.
local lastFlightTimed = ns and ns.flightTimedVersion or 0
Shy:On("SHY_FLIGHT", function(flight)
	if flight then return end
	local tv = ns and ns.flightTimedVersion
	if tv == nil or tv ~= lastFlightTimed then
		lastFlightTimed = tv or lastFlightTimed
		version = version + 1
	end
end)

-- Saved ride times (ShyWayDB.air.rides): [ride key] = { s, n, a, an }. s: seconds with the wait. a: without it.
-- n and an: how many rides each averages.
local function Timed()
	local saved = T.Saved()
	saved.air = saved.air or {}
	saved.air.rides = saved.air.rides or {}
	return saved.air.rides
end

-- Times that can't be right aren't saved or used: you joined late, stood around in the tram station, or logged out
-- on the way.
local SHORTEST = 0.4         -- of ride.aboard
local RIDE = {
	most = 2,                -- times the ride plus the longest wait
	least = 60,              -- seconds. Any ride may take this long: a portal has a loading screen.
}
local function Plausible(ride, seconds)
	if seconds == nil or seconds < (ride.aboard or 0) * SHORTEST then return false end
	return not ride.aboard or seconds <= math.max(RIDE.least, (ride.aboard + 2 * (ride.wait or 0)) * RIDE.most)
end

local function RideSeconds(ride, aboard)
	local kept = Timed()[ride.key]
	if kept and kept.a and not Plausible(ride, kept.a) then kept.a, kept.an = nil, nil end
	if kept and kept.s and not Plausible(ride, kept.s) then kept.s, kept.n = nil, nil end
	if aboard then
		if kept and kept.a and (kept.an or 0) > 0 then return kept.a, true end
		return ride.aboard, false
	end
	if kept and kept.s and (kept.n or 0) > 0 then return kept.s, true end
	return ride.aboard + ride.wait, false
end

function T.Kept(ride, seconds, aboard)
	if not ride or not ride.key or not seconds or seconds <= 0 or seconds > LONGEST or not Plausible(ride, seconds) then return end
	local all = Timed()
	local kept = all[ride.key] or {}
	local s, n = aboard and "a" or "s", aboard and "an" or "n"
	local runs = math.min(kept[n] or 0, RUNS - 1)
	kept[s], kept[n] = ((kept[s] or 0) * runs + seconds) / (runs + 1), runs + 1
	all[ride.key] = kept
	version = version + 1
end

function T.RideSeconds(ride, aboard)
	return RideSeconds(ride, aboard)
end

-- The graph ---------------------------------------------------------------------------------------
-- graph.links[stop index] = every "link" out of that stop: { from, to, seconds, kind = "walk", "ride" or "flight" }.
-- A graph is rebuilt when your side, speed, flight points or saved times change.

local graphs, graphCount, GRAPHS = {}, 0, 4   -- one for each opts.by asked for (ByBits), at most GRAPHS
local walked = {}   -- the walks between stops, shared by the graphs: { m, key, lists }
local baseCache = {}
-- Tables reused between calls.
local scratch = {
	single = {}, ends = {}, direct = {}, directTo = {}, straightTo = {}, firsts = {}, path = {}, parts = {}, oweParts = {}, nearSpare = {},
	walkLink = { kind = "walk", exact = true }, walkPath = {},
}
scratch.walkPath[1] = scratch.walkLink

-- Returns a key that changes when the graphs have to be rebuilt, the flight points you know, and the same kind of key
-- for just the walks.
local function Base()
	local known = Known()
	local count = 0
	for _ in pairs(known) do count = count + 1 end
	local side = Side()
	if baseCache.side ~= side or baseCache.pace ~= PACE or baseCache.version ~= version or baseCache.count ~= count then
		local walks = side .. ":" .. PACE
		baseCache.side, baseCache.pace, baseCache.version, baseCache.count = side, PACE, version, count
		baseCache.walks, baseCache.base = walks, walks .. ":" .. version .. ":" .. count
	end
	return baseCache.base, known, baseCache.walks
end

local function ByBits(by)
	if not by then return 0 end
	local bits = 0
	if by.flight == false then bits = bits + 1 end
	if by.boat == false then bits = bits + 2 end
	if by.zeppelin == false then bits = bits + 4 end
	if by.airboat == false then bits = bits + 8 end
	if by.tram == false then bits = bits + 16 end
	if by.portal == false then bits = bits + 32 end
	return bits
end

local trees, Tree

-- Returns the graph for opts.by, and true if it was just built.
local function Graph(by)
	local m = Made()
	if not m then return nil end
	local base, known, walksKey = Base()
	local side = Side()
	local byBits = ByBits(by)
	if graphs.base ~= base then
		wipe(graphs)
		if trees then wipe(trees) end
		if Tree and Tree.waiting then wipe(Tree.waiting) end
		graphs.base, graphCount = base, 0
	end
	local graph = graphs[byBits]
	if graph and graph.m == m then return graph end
	if not graph and graphCount >= GRAPHS then
		wipe(graphs)
		if trees then wipe(trees) end
		if Tree and Tree.waiting then wipe(Tree.waiting) end
		graphs.base, graphCount = base, 0
	end
	if not graph then graphCount = graphCount + 1 end
	graph = { m = m, stamp = byBits, walks = walksKey, links = {} }
	graphs[byBits] = graph
	local links = graph.links
	local walks = walked.m == m and walked.key == walksKey and walked.lists
	if not walks then
		walks = {}
		local pace, riding = T.Pace()
		local mine = {}
		for index, stop in ipairs(m.stops) do mine[index] = Mine(stop.whose, side) end
		for index, list in pairs(m.walks) do
			local from = m.stops[index]
			if from and mine[index] then
				local out = {}
				walks[index] = out
				for at = 1, #list, 2 do
					local to = m.stops[list[at]]
					if to and mine[list[at]] then
						out[#out + 1] = { from = from, to = to, seconds = T.Paced(list[at + 1], pace, riding), kind = "walk", exact = true }
					end
				end
			end
		end
		walked.m, walked.key, walked.lists = m, walksKey, walks
	end
	for index = 1, #m.stops do
		local out, list = {}, walks[index]
		for at = 1, list and #list or 0 do out[at] = list[at] end
		links[index] = out
	end
	for _, ride in ipairs(m.rides) do
		if Mine(ride.whose, side) and not (by and by[ride.by] == false) then
			local seconds, sure = RideSeconds(ride)
			local out = links[ride.from.index]
			out[#out + 1] = { from = ride.from, to = ride.to, seconds = seconds, kind = "ride", ride = ride, sure = sure }
		end
	end
	-- You can fly from any point of your side, because talking to the flight master teaches it, but only to one you
	-- already know.
	if Flight and not (by and by.flight == false) then
		local ends = {}
		for _, to in ipairs(m.flights) do
			if known[to.node] and Mine(to.whose, side) then ends[#ends + 1] = to end
		end
		for _, from in ipairs(m.flights) do
			if Mine(from.whose, side) then
				for _, to in ipairs(ends) do
					if to ~= from and to.world == from.world then
						local seconds, sure = Flight.Seconds(from.node, to.node, known, base)
						if seconds then
							local out = links[from.index]
							out[#out + 1] = { from = from, to = to, seconds = seconds + TALK, aboard = seconds, kind = "flight", sure = sure }
						end
					end
				end
			end
		end
	end
	return graph, true
end

-- A binary heap of { seconds, node }, in two arrays. Ties go to the lower node, so the result doesn't depend on the
-- order things were added.
local heapS, heapN, heapCount = {}, {}, 0
local function Push(seconds, node)
	heapCount = heapCount + 1
	local at = heapCount
	while at > 1 do
		local up = math.floor(at / 2)
		local s = heapS[up]
		if s < seconds or (s == seconds and heapN[up] <= node) then break end
		heapS[at], heapN[at] = s, heapN[up]
		at = up
	end
	heapS[at], heapN[at] = seconds, node
end
local function Pop()
	local seconds, node = heapS[1], heapN[1]
	local lastS, lastN = heapS[heapCount], heapN[heapCount]
	heapS[heapCount], heapN[heapCount] = nil, nil
	heapCount = heapCount - 1
	local at, count = 1, heapCount
	while true do
		local child = at * 2
		if child > count then break end
		local s = heapS[child]
		if child < count then
			local t = heapS[child + 1]
			if t < s or (t == s and heapN[child + 1] < heapN[child]) then
				child, s = child + 1, t
			end
		end
		if s > lastS or (s == lastS and heapN[child] >= lastN) then break end
		heapS[at], heapN[at] = s, heapN[child]
		at = child
	end
	if count > 0 then heapS[at], heapN[at] = lastS, lastN end
	return seconds, node
end

-- Breaks a tie between two equally quick ways to `to`: whether a new one, with `links` links and coming from `from`,
-- replaces the one found. Fewer links win, then the lower node, so the same search always gives the same way.
local function Wins(legs, back, links, from, to)
	local was = legs[to]
	return links < was or (links == was and from < back[to])
end

-- Walks -------------------------------------------------------------------------------------------------

-- Asks Ground.lua how long a walk takes you. Returns seconds; nil, "working"; the least it can take, "far"; or nil if
-- there's no way. now and done: see T.Journey.
local function Walk(from, to, now, done)
	if from.world ~= to.world then return nil end
	-- from.up is only known for stops, not for your position.
	local seconds, state, least
	if now then
		seconds, state, least = T.Seconds(from.world, from.north, from.west, to.north, to.west, to.level, to.up, from.up)
	else
		seconds, state, least = T.Ask(from.world, from.north, from.west, to.north, to.west, to.level, to.up, done, from.up)
	end
	if seconds then return T.Paced(seconds) end
	if state == "far" then return least and T.Paced(least) or Straight(from, to) / RUN, "far" end
	if state == "working" then return nil, "working" end
	-- No ground data: use a straight line.
	if not T.Has(from.world) then return T.Paced(Straight(from, to) / FOOT) end
	return nil
end

-- The journey ---------------------------------------------------------------------------------------

-- Besides the graph's links there are walks from the start to the stops near it, from the stops near each goal to that
-- goal, and straight from the start to each goal. Those links have more fields:
--   seconds    the least it can take, until exact. nil if there's no way.
--   exact      true: Ground.lua has answered, or won't be asked
--   state      "far" if it's too long to work out
--   told       linked.told when it was answered
--   beyond     longer than T.REACH
--   ahead      it leaves from the start, so it may be worked out even if it's beyond
--   spared     not worth asking about (Bound)
--   boundAt, boundPace, boundBase   what its last Bound was worked out with
--   open, turn   the frame and the state of Ground.lua's work when it last answered "working"
--
-- They're cached by place, because a route asks for many journeys from the same spot. Fields of `linked`:
--   starts, ends   by place, at most STARTS and ENDS of them, with their counts nStarts and nEnds
--   feet, nFeet    see Footed. footed: how many places have a foot.
--   told           goes up with every SHY_TERRAIN
--   stale          the ways changed: clear everything
local linked = { starts = {}, ends = {}, feet = {}, nStarts = 0, nEnds = 0, nFeet = 0, footed = 0, STARTS = 96, ENDS = 384, told = 0 }
-- Returns `linked`, cleared if it's outdated or too large.
local function Linked(g)
	local m, walks = g and g.m, g and g.walks
	if linked.m ~= m or linked.walks ~= walks or linked.stale then
		linked.m, linked.walks, linked.stale, linked.nStarts, linked.nEnds = m, walks, nil, 0, 0
		wipe(linked.starts)
		wipe(linked.ends)
		wipe(linked.feet)
		linked.nFeet, linked.footed = 0, 0
	end
	if linked.nStarts > linked.STARTS then
		linked.nStarts = 0
		wipe(linked.starts)
	end
	if linked.nEnds > linked.ENDS then
		linked.nEnds = 0
		wipe(linked.ends)
	end
	if linked.nFeet > linked.ENDS then
		linked.nFeet, linked.footed = 0, 0
		wipe(linked.feet)
	end
	return linked
end
Shy:On("SHY_TERRAIN", function(why)
	linked.told = linked.told + 1
	-- "found" adds ways without changing any. "floor" is only about where you are.
	if why ~= "found" and why ~= "floor" then linked.stale = true end
end)

-- The search's tables, by node (Solve numbers them): the seconds to reach it, the link that did, the node before it,
-- and how many links it took. These and the heap point at either `cold`, or a tree's tables (see Tree).
local best, via, back, legs = {}, {}, {}, {}
local cold = { best = best, via = via, back = back, legs = legs, heapS = heapS, heapN = heapN }

-- If a walk had no way but the ground has changed since, resets it so it's asked about again. Doing that every frame
-- instead would never finish.
local function Fresh(link)
	if link.exact and not link.seconds and link.told ~= linked.told then
		link.exact, link.state, link.seconds, link.boundAt = nil, nil, Straight(link.from, link.to) / RUN, nil
	end
	return link
end

-- Too long to ask Ground.lua about. Without ground data every walk is a straight line, which is never too long.
local function Beyond(a, b)
	return Straight(a, b) > T.REACH and T.Has(a.world)
end

-- A last resort: a walk only used if there's no other way.
local function Last(link)
	return link.beyond or link.state == "far" or (link.spared and not link.exact) or false
end

-- Whether to ask Ground.lua about a walk. If not, Reckoned marks it as "far" with the least it can take.
local function Searched(link)
	return not link.beyond or link.ahead == true
end
local bounds = { learned = 0 }   -- learned: goes up with each answered walk, so Bounded knows when to recalculate
local function Reckoned(link)
	link.exact, link.state, link.told = true, "far", linked.told
	bounds.learned = bounds.learned + 1
end

-- Returns your side's stops within REACH of a place, or the NEAREST ones if there are none. needSet: also return them
-- as a set by index. needEvery: also return all stops in that world.
local nearTarget
local function NearOrder(a, b) return Straight(a, nearTarget) < Straight(b, nearTarget) end
local function Near(m, place, side, needSet, needEvery)
	local out, every = {}, needEvery and {} or nil
	local spare, sn = scratch.nearSpare, 0
	for _, stop in ipairs(m and m.byWorld[place.world] or NONE) do
		if Mine(stop.whose, side) then
			if every then every[#every + 1] = stop end
			if not Beyond(stop, place) then
				out[#out + 1] = stop
			elseif #out == 0 then
				sn = sn + 1
				spare[sn] = stop
			end
		end
	end
	if #out == 0 and sn > 0 then
		nearTarget = place
		table.sort(spare, NearOrder)
		for index = 1, math.min(NEAREST, sn) do out[index] = spare[index] end
	end
	for index = sn, 1, -1 do spare[index] = nil end
	local near
	if needSet then
		near = {}
		for _, stop in ipairs(out) do near[stop.index] = true end
	end
	return out, near, every
end

local function Nearest(list, place)
	local best, least
	for _, stop in ipairs(list) do
		local yards = Straight(stop, place)
		if not least or yards < least then best, least = stop, yards end
	end
	return best
end

-- Works out a better minimum for a walk than its straight line, so fewer have to be asked about. If the walk from the
-- start to stop S is known, and the data has the walk between S and stop X, then the start to X takes at least the
-- difference between the two. The same goes for walks into a goal.
local SURE = 0.9             -- the walk back can be a little quicker (slopes), so only count this much of one
local function Shipped(m, a, b)
	local row = m.walkTo[a]
	local seconds = row and row[b]
	return seconds and T.Paced(seconds) * SURE
end
-- If going through S takes at most this many seconds, or this share, longer than the minimum, the walk is "spared":
-- asking about it can't gain much.
local SPARED, SPARED_SHARE = 60, 0.15
-- Returns the minimum, and true if the walk is spared.
--   least   the minimum so far
--   side    the links at one end of the walk (starts or into, see Solve)
--   out     true if that end is the start, false if it's a goal
--   other   the stop at the walk's other end
local function Bound(m, least, side, out, other)
	-- Without ground data a straight line is already the answer.
	if not (m and other and T.Has(other.world)) then return least end
	local most
	for _, landmark in ipairs(side.list) do
		local known = side[landmark.index]
		local w = known and known.exact and known.seconds
		if w and landmark ~= other then
			local a, b = landmark.index, other.index
			local through = out and Shipped(m, a, b) or Shipped(m, b, a)
			local back = out and Shipped(m, b, a) or Shipped(m, a, b)
			if through and through - w > least then least = through - w end
			if back and w - back > least then least = w - back end
			if through and (not most or through / SURE + w < most) then most = through / SURE + w end
		end
	end
	return least, most ~= nil and most - least <= math.max(SPARED, SPARED_SHARE * most) or nil
end
-- Bound for a link, cached until another walk is answered or your speed changes. base: the minimum to start from, if
-- that isn't link.seconds.
local function Bounded(m, link, side, out, other, base)
	if link.boundAt ~= bounds.learned or link.boundPace ~= PACE or (base and link.boundBase ~= base) then
		link.seconds, link.spared = Bound(m, base or link.seconds, side, out, other)
		link.boundAt, link.boundPace, link.boundBase = bounds.learned, PACE, base
	end
	return link.seconds, link.spared
end

-- A journey that ran out of time (PLAN) isn't waiting for any walk, so nothing would ever call its opts.done. Those are
-- continued here, a little each frame in Ground.lua's share (Tier.GoOn), until they're finished or wait for a walk.
-- Then done is called. That also happens after WAIT seconds, or if there are more than MOST: the caller can ask again.
--   list   the journeys by their ends (Owe's key). told: the done functions to call. going: the one being continued.
local owed = { list = {}, told = {}, queue = {}, n = 0, seq = 0, MOST = 32, WAIT = 30 }
local function OwedOrder(a, b) return a.order < b.order end
local function Owe(done, from, goals, opts)
	if not done then return end
	-- owed.Work is calling, and it ran out of time again.
	local going = owed.going
	if going then
		going.paused = true
		return
	end
	local parts = scratch.oweParts
	local pn = 1
	parts[1] = from.world .. ":" .. from.north .. ":" .. from.west
	for _, goal in ipairs(goals) do
		pn = pn + 1
		parts[pn] = goal.world .. ":" .. goal.north .. ":" .. goal.west .. ":" .. tostring(goal.level)
	end
	local key = table.concat(parts, ">", 1, pn)
	local storedGoals = goals == scratch.single and { goals[1] } or goals
	local list = owed.list
	local order = list[key] and list[key].order
	if not order then
		if owed.n >= owed.MOST then
			local oldest
			for each, entry in pairs(list) do
				if not oldest or entry.since < list[oldest].since then oldest = each end
			end
			owed.told[list[oldest].opts.done] = true
			list[oldest] = nil
		else
			owed.n = owed.n + 1
		end
		owed.seq = owed.seq + 1
		order = owed.seq
	end
	list[key] = { key = key, order = order, from = from, goals = storedGoals, since = GetTime(), opts = { by = opts.by, lead = opts.lead, done = done } }
	if T.Tier then T.Tier.GoOn(owed.Work) end
end
-- Continues them, oldest first, for up to `ms`, but at least one. Returns true if any are left.
owed.Work = Shy.Clocked("journey: asked again", function(ms)
	local began, now, told, list, queue = debugprofilestop(), GetTime(), owed.told, owed.list, owed.queue
	local count = 0
	for _, entry in pairs(list) do
		count = count + 1
		queue[count] = entry
	end
	if count > 1 then table.sort(queue, OwedOrder) end
	local served = false
	for index = 1, count do
		local entry = queue[index]
		queue[index] = nil
		local key = entry.key
		if list[key] == entry then
			local done = entry.opts.done
			if now - entry.since > owed.WAIT then
				list[key], owed.n, told[done] = nil, owed.n - 1, true
			elseif not served or debugprofilestop() - began < ms then
				served = true
				owed.going, entry.paused = entry, false
				local ok, err = pcall(T.Journey, entry.from, entry.goals, entry.opts)
				owed.going = nil
				if not ok then
					list[key], owed.n, told[done] = nil, owed.n - 1, true
					geterrorhandler()(err)
				elseif not entry.paused then
					list[key], owed.n, told[done] = nil, owed.n - 1, true
				end
			end
		end
	end
	for done in pairs(told) do
		told[done] = nil
		local ok, err = pcall(done)
		if not ok then geterrorhandler()(err) end
	end
	return owed.n > 0
end)

-- Many journeys are asked for from the same spot, and each would search the whole graph. A "tree" is that search,
-- saved: the quickest way from one start to every stop, so a journey only has to look up its goals. There's one per
-- graph. It's started at the second journey from the same start, built with whatever time is left over (Tree.Work),
-- and started again when a walk from the start changes. Until it's done, journeys search the graph themselves (`cold`).
-- Last resorts aren't in it.
--
-- For testing: Tree.cold turns trees off, and Tree.eager builds one completely for every journey. planted, grown, read
-- and anew count trees started, trees finished, searches that used one, and searches that didn't.
Tree = { cold = false, eager = false, planted = 0, grown = 0, read = 0, anew = 0 }
if T.Tier then T.Tier.Tree = Tree end
-- graph -> { starts, sig (the walks it was started with), best, via, back, legs, heapS, heapN, heapCount, done, goals }
trees = setmetatable({}, { __mode = "k" })

-- Returns the link from the start to a stop near it, creating it if needed, and its seconds.
local function StartWalk(m, starts, from, at, frame)
	local link = starts[at.index]
	if link then
		local walk = Fresh(link).seconds
		if walk and not link.exact then walk = Bounded(m, link, starts, true, at) end
		return link, walk
	end
	local least, lower = starts.least, starts.lower[at.index]
	local base = least[at.index]
	if not base then
		base = Straight(from, at) / RUN
		least[at.index] = base
	end
	local walk, spared
	if lower then
		walk, spared = Bounded(m, lower, starts, true, at, base)
		starts.lower[at.index] = nil
	else
		walk, spared = Bound(m, base, starts, true, at)
	end
	link = { from = from, to = at, seconds = walk, kind = "walk", beyond = Beyond(from, at) or nil, spared = spared, ahead = true,
		boundAt = bounds.learned, boundPace = PACE }
	starts[at.index] = link
	return link, walk
end

-- Starts a tree with the walks to the stops near the start. Nodes are numbered as in Solve.
local function Plant(t, m, starts, from, frame, count)
	local START, WALKED = 3 * count + 1, 2 * count
	local near, sig = starts.near, t.sig
	t.starts, t.done, t.goals, t.spent = starts, false, 0, 0
	Tree.planted = Tree.planted + 1
	wipe(t.best)
	wipe(t.via)
	wipe(t.back)
	wipe(t.legs)
	heapS, heapN, heapCount = t.heapS, t.heapN, 0
	local best, via, back, legs = t.best, t.via, t.back, t.legs
	best[START], legs[START] = 0, 0
	sig.n = #near
	for index, at in ipairs(near) do
		local link, walk = StartWalk(m, starts, from, at, frame)
		local last = Last(link)
		sig[index * 2 - 1], sig[index * 2] = walk or false, last
		local to = WALKED + at.index
		local had = best[to]
		if walk and not last and (not had or walk < had or walk == had and Wins(legs, back, 1, START, to)) then
			best[to], via[to], back[to], legs[to] = walk, link, START, 1
			Push(walk, to)
		end
	end
	t.heapCount = heapCount
	heapS, heapN, heapCount = cold.heapS, cold.heapN, 0
end

-- Whether the walks from the start are still the ones the tree was started with.
local function Same(t, m, starts, from, frame)
	if t.starts ~= starts then return false end
	local near, sig = starts.near, t.sig
	if sig.n ~= #near then return false end
	for index, at in ipairs(near) do
		local link, walk = StartWalk(m, starts, from, at, frame)
		if sig[index * 2 - 1] ~= (walk or false) or sig[index * 2] ~= Last(link) then return false end
	end
	return true
end

-- Continues a tree until the time `till`. Returns true once it's finished. It's the same search as Solve's, without
-- goals. t.spent: milliseconds spent on it. Tree.whole: what the last finished one took.
local function Grow(t, links, count, till)
	local began = debugprofilestop()
	if till and began >= till then return false end
	local WALKED = 2 * count
	local best, via, back, legs = t.best, t.via, t.back, t.legs
	heapS, heapN, heapCount = t.heapS, t.heapN, t.heapCount
	local popped = 0
	while heapCount > 0 do
		popped = popped + 1
		if till and popped % 16 == 0 and debugprofilestop() >= till then
			t.heapCount = heapCount
			heapS, heapN, heapCount = cold.heapS, cold.heapN, 0
			t.spent = t.spent + debugprofilestop() - began
			return false
		end
		local seconds, node = Pop()
		if seconds <= (best[node] or BIG) then
			local walked, on = node > WALKED, legs[node] + 1
			for _, link in ipairs(links[(node - 1) % count + 1]) do
				if link.seconds and not (node > count and not walked and link.kind == "flight") then
					local to = link.to.index + (link.kind == "flight" and count or (walked and link.kind == "walk") and WALKED or 0)
					local total, had = seconds + link.seconds, best[to]
					if not had or total < had or total == had and Wins(legs, back, on, node, to) then
						best[to], via[to], back[to], legs[to] = total, link, node, on
						Push(total, to)
					end
				end
			end
		end
	end
	t.heapCount, t.done = 0, true
	heapS, heapN, heapCount = cold.heapS, cold.heapN, 0
	Tree.grown, Tree.whole = Tree.grown + 1, t.spent + debugprofilestop() - began
	return true
end

-- Continues the unfinished trees for up to `ms`. Returns true if any are left. Runs in Ground.lua's share (Tier.GoOn).
Tree.waiting = setmetatable({}, { __mode = "k" })
Tree.Work = Shy.Clocked("journey: searches kept", function(ms)
	local till = debugprofilestop() + ms
	for t in pairs(Tree.waiting) do
		if t.done or Grow(t, t.links, t.count, till) then Tree.waiting[t] = nil else return true end
	end
	return false
end)

-- Returns the finished tree for this graph and start, or nil if it isn't finished. Works on it for SLICE milliseconds
-- in each journey's first round (first). whole: finish it now, because it takes no longer than searching without it.
Tree.SLICE = 0.2
local function Grown(g, m, starts, from, frame, count, till, first, whole)
	local t = trees[g]
	if not t then
		t = { best = {}, via = {}, back = {}, legs = {}, heapS = {}, heapN = {}, heapCount = 0, sig = {}, goals = 0, spent = 0 }
		trees[g] = t
	end
	if not Same(t, m, starts, from, frame) then
		Plant(t, m, starts, from, frame, count)
		if not Tree.eager then return nil end
	end
	if not t.done then
		t.links, t.count = g.links, count
		local now = not till or Tree.eager or whole
		if not ((now or first) and Grow(t, g.links, count, not now and debugprofilestop() + Tree.SLICE)) then
			Tree.growing = t
			Tree.waiting[t] = true
			if T.Tier then T.Tier.GoOn(Tree.Work) end
			return nil
		end
	end
	Tree.read = Tree.read + 1
	return t
end

-- Finds the goals in a finished tree, going straight there or through a stop near each, and stores them in its tables.
-- Returns the node of the quickest one, or nil. Must give the same result as the search in Solve.
local function Reached(t, goals, ends, direct, directTo, straightTo, starts, frame, m, count)
	local START, WALKED = 3 * count + 1, 2 * count
	local best, via, back, legs = t.best, t.via, t.back, t.legs
	for index = 1, t.goals do
		local node = START + index
		best[node], via[node], back[node], legs[node] = nil, nil, nil, nil
	end
	t.goals = #goals
	local near = starts.near
	for at, link in ipairs(direct) do
		if link.seconds and not link.exact then
			-- Raise the minimum with the known walks through each stop, like Bound.
			local into = ends[directTo[at]]
			for _, s in ipairs(near) do
				local a, b = starts[s.index], into[s.index]
				if a and b and a.exact and b.exact and a.seconds and b.seconds and b.seconds - a.seconds > link.seconds then
					link.seconds = b.seconds - a.seconds
				end
			end
		end
		if link.seconds and not Last(link) then
			local to = START + directTo[at]
			local had = best[to]
			if not had or link.seconds < had or link.seconds == had and Wins(legs, back, 1, START, to) then
				best[to], via[to], back[to], legs[to] = link.seconds, link, START, 1
			end
		end
	end
	-- `most` is the quickest goal so far. Skip anything that can't beat it.
	local reached, most = nil, BIG
	for index = 1, #goals do
		local each = best[START + index]
		if each and each < most then most = each end
	end
	for index, into in ipairs(ends) do
		local goal, straight, to = goals[index], straightTo[index], START + index
		for _, at in ipairs(into.list) do
			local stop = at.index
			for node = stop, WALKED + stop, count do
				local seconds = best[node]
				-- If you only walked here, walking straight to the goal is quicker, unless that's a last resort.
				if seconds and seconds <= most and not (node > WALKED and straight and not Last(straight)) then
					local link = into[stop]
					if link == nil then
						local straightSec = Straight(at, goal) / RUN
						if seconds + straightSec <= most then
							link = { from = at, to = goal, seconds = straightSec, kind = "walk", beyond = Beyond(at, goal) or nil }
							into[stop] = link
						end
					end
					if link and Fresh(link).seconds and seconds + link.seconds <= most then
						if not link.exact then Bounded(m, link, into, false, at) end
						if not Last(link) then
							local total, on, had = seconds + link.seconds, legs[node] + 1, best[to]
							if not had or total < had or total == had and Wins(legs, back, on, node, to) then
								best[to], via[to], back[to], legs[to] = total, link, node, on
								if total < most then most = total end
							end
						end
					end
				end
			end
		end
		if best[to] and (not reached or best[to] < best[reached]) then reached = to end
	end
	return reached
end

-- Finds the quickest way. Returns:
--   path      its links, in a reused table. nil: no way.
--   seconds
--   goal      the index of the goal it reaches
--   working   a walk on it is still being worked out
--   far       a walk on it is too long to work out
--   doing     the walk being worked out (a link)
--   paused    it ran out of time (PLAN)
local function Solve(from, goals, opts)
	local now, done = opts and opts.now, opts and opts.done
	local till = not now and debugprofilestop() + PLAN
	best, via, back, legs = cold.best, cold.via, cold.back, cold.legs
	heapS, heapN, heapCount = cold.heapS, cold.heapN, 0
	Tree.till, Tree.growing = till, nil
	local g, fresh = Graph(opts and opts.by)
	-- Building the graph may have used up all the time.
	if fresh and till and debugprofilestop() >= till then
		Owe(done, from, goals, opts)
		return nil, nil, nil, true, nil, nil, true
	end
	local m = g and g.m
	local side = Side()
	local kept = Linked(g)
	local frame, turn = GetTime(), T.worked or 0
	local ends = scratch.ends
	for i = #ends, 1, -1 do ends[i] = nil end
	local fromUp = not from.up and T.Up(from.world) or false
	local fromKey
	if scratch.fromWorld == from.world and scratch.fromNorth == from.north and scratch.fromWest == from.west and scratch.fromUp == fromUp then
		fromKey = scratch.fromKey
	else
		fromKey = from.world .. ":" .. from.north .. ":" .. from.west
		if not from.up then fromKey = fromKey .. "^" .. tostring(fromUp or nil) end
		scratch.fromWorld, scratch.fromNorth, scratch.fromWest, scratch.fromUp, scratch.fromKey = from.world, from.north, from.west, fromUp, fromKey
	end
	-- starts: the links from the start, by stop index. They're only created when a search needs them. Plus:
	--   direct      the walk straight to each goal, by the goal's key
	--   near, list  the stops near it (Near). every: all stops in that world.
	--   least       the straight line to each stop, in seconds
	--   lower       better minimums for stops without a link yet (Bounded)
	--   asked       how many journeys started here
	--   anew        milliseconds the last search without a tree took
	-- into: the same for the links to a goal, by stop index, with only list and near (a set).
	local starts = kept.starts[fromKey]
	if not starts then
		local list, _, every = Near(m, from, side, false, true)
		starts = { least = {}, lower = {}, direct = {}, near = list, list = list, every = every, asked = 0 }
		kept.starts[fromKey] = starts
		kept.nStarts = kept.nStarts + 1
	end
	starts.asked = starts.asked + 1
	local least, near = starts.least, starts.near
	local direct, directTo, straightTo = scratch.direct, scratch.directTo, scratch.straightTo
	for i = #direct, 1, -1 do direct[i], directTo[i] = nil, nil end
	wipe(straightTo)
	for index, goal in ipairs(goals) do
		local goalKey = goal._gk
		if not goalKey or goal._gn ~= goal.north or goal._gw ~= goal.west or goal._gl ~= goal.level or goal._gu ~= goal.up then
			goalKey = goal.world .. ":" .. goal.north .. ":" .. goal.west
			if goal.level ~= nil or goal.up ~= nil or goal.name ~= nil then
				goalKey = goalKey .. ":" .. tostring(goal.level) .. ":" .. tostring(goal.up) .. ":" .. tostring(goal.name)
			end
			goal._gk, goal._gn, goal._gw, goal._gl, goal._gu = goalKey, goal.north, goal.west, goal.level, goal.up
		end
		if goal.world == from.world then
			local link = starts.direct[goalKey]
			if not link then
				link = { from = from, to = goal, seconds = Straight(from, goal) / RUN, kind = "walk", beyond = Beyond(from, goal) or nil, ahead = true }
				starts.direct[goalKey] = link
			end
			direct[#direct + 1], directTo[#direct + 1] = Fresh(link), index
			straightTo[index] = link
		end
		local into = kept.ends[goalKey]
		if not into then
			local list = Near(m, goal, side, false, false)
			into = { list = list }
			kept.ends[goalKey] = into
			kept.nEnds = kept.nEnds + 1
		end
		ends[index] = into
	end
	local links = g and g.links or NONE
	local all = m and m.stops or NONE
	local count = #all
	-- Each stop is three nodes, by how you got there:
	--   1 to count                    any other way
	--   count + 1 to 2 * count        by flight. You can't fly on from here: that would have been one flight.
	--   2 * count + 1 to 3 * count    only on foot so far. Walking on to a goal is pointless, unless walking straight
	--                                 there is a last resort.
	-- Then the start (START), and the goals after it (START + index).
	local START = 3 * count + 1
	local WALKED = 2 * count
	local working, far = false, false
	-- If the ends are far apart, ask about the walk to the nearest stop at each end before anything else. It's short,
	-- and gives all other walks there a better minimum (Bound).
	local firsts = scratch.firsts
	for i = #firsts, 1, -1 do firsts[i] = nil end
	local farApart = false
	for _, goal in ipairs(goals) do
		if goal.world ~= from.world or Straight(from, goal) > LANDMARK then farApart = true end
	end
	if farApart then
		local stop = T.Has(from.world) and Nearest(near, from)
		if stop then
			local link = starts[stop.index]
			if not link then
				link = { from = from, to = stop, seconds = Straight(from, stop) / RUN, kind = "walk", beyond = Beyond(from, stop) or nil, ahead = true }
				starts[stop.index] = link
			end
			firsts[#firsts + 1] = Fresh(link)
		end
		for index, into in ipairs(ends) do
			stop = T.Has(goals[index].world) and Nearest(into.list, goals[index])
			if stop then
				local link = into[stop.index]
				if link == nil then
					link = { from = stop, to = goals[index], seconds = Straight(stop, goals[index]) / RUN, kind = "walk", beyond = Beyond(stop, goals[index]) or nil }
					into[stop.index] = link
				end
				if link then firsts[#firsts + 1] = Fresh(link) end
			end
		end
	end
	local waiting = false
	for _, link in ipairs(firsts) do
		if not link.exact and not link.beyond then
			local seconds, state
			if link.open == frame and link.turn == turn then
				state = "working"
			else
				seconds, state = Walk(link.from, link.to, now, done)
			end
			if state == "working" then
				link.open, link.turn, waiting = frame, turn, true
			else
				link.exact, link.state, link.seconds, link.told = true, state, seconds, linked.told
				bounds.learned = bounds.learned + 1
			end
		end
	end
	local lastly = false   -- nothing else reaches a goal, so use last resorts too
	local keep = g and count > 0 and not Tree.cold and (starts.asked > 1 or Tree.eager)   -- use a tree
	-- Each round finds the quickest way and asks about the walks on it that aren't known.
	for round = 1, 64 do
		local reached
		local t = keep and not lastly and Grown(g, m, starts, from, frame, count, till, round == 1,
			round == 1 and Tree.whole and starts.anew and Tree.whole <= starts.anew)
		local began = not t and round == 1 and debugprofilestop()
		if t then
			best, via, back, legs = t.best, t.via, t.back, t.legs
			reached = Reached(t, goals, ends, direct, directTo, straightTo, starts, frame, m, count)
		else
			Tree.anew = Tree.anew + 1
			best, via, back, legs = cold.best, cold.via, cold.back, cold.legs
			wipe(best)
			wipe(via)
			wipe(back)
			wipe(legs)
			heapCount = 0
			best[START], legs[START] = 0, 0
			Push(0, START)
		end
		while not t and heapCount > 0 do
			local seconds, node = Pop()
			if seconds <= (best[node] or BIG) then
				if node > START and node <= START + #goals then
					reached = node
					break
				end
				local stop = count > 0 and (node - 1) % count + 1 or node
				local walked, on = node > WALKED, legs[node] + 1
				if node == START then
					-- Straight to each goal, and to every stop that's nearer than the nearest goal (bound).
					local bound = BIG
					for at, link in ipairs(direct) do
						if link.seconds and not link.exact then
							-- The same as in Reached.
							local into = ends[directTo[at]]
							for _, s in ipairs(near) do
								local a, b = starts[s.index], into[s.index]
								if a and b and a.exact and b.exact and a.seconds and b.seconds and b.seconds - a.seconds > link.seconds then
									link.seconds = b.seconds - a.seconds
								end
							end
						end
						if link.seconds then
							if not Last(link) or lastly then
								if link.seconds < bound then bound = link.seconds end
								local to = START + directTo[at]
								local had = best[to]
								if not had or link.seconds < had or link.seconds == had and Wins(legs, back, on, node, to) then
									best[to], via[to], back[to], legs[to] = link.seconds, link, node, on
									Push(link.seconds, to)
								end
							end
						end
					end
					for _, at in ipairs(lastly and starts.every or near) do
						local link = starts[at.index]
						local walk
						if link then
							walk = Fresh(link).seconds
							if walk and not link.exact then walk = Bounded(m, link, starts, true, at) end
						else
							local lower = starts.lower[at.index]
							if not lower then
								lower = {}
								starts.lower[at.index] = lower
							end
							if not least[at.index] then least[at.index] = Straight(from, at) / RUN end
							local spared
							walk, spared = Bounded(m, lower, starts, true, at, least[at.index])
							if walk < bound then
								link = { from = from, to = at, seconds = walk, kind = "walk", beyond = Beyond(from, at) or nil, spared = spared,
									ahead = true, boundAt = bounds.learned, boundPace = PACE }
								starts[at.index] = link
								starts.lower[at.index] = nil
							end
						end
						local to = WALKED + at.index
						local had = best[to]
						if link and walk and walk < bound and (not had or walk < had or walk == had and Wins(legs, back, on, node, to)) then
							if not Last(link) or lastly then
								best[to], via[to], back[to], legs[to] = walk, link, node, on
								Push(walk, to)
							end
						end
					end
				else
					for _, link in ipairs(links[stop]) do
						if link.seconds and not (node > count and not walked and link.kind == "flight") then
							local to = link.to.index + (link.kind == "flight" and count or (walked and link.kind == "walk") and WALKED or 0)
							local total, had = seconds + link.seconds, best[to]
							if not had or total < had or total == had and Wins(legs, back, on, node, to) then
								best[to], via[to], back[to], legs[to] = total, link, node, on
								Push(total, to)
							end
						end
					end
					for index, into in ipairs(ends) do
						local straight = straightTo[index]
						if not walked or not straight or Last(straight) then
							local link = into[stop]
							if link == nil then
								-- false: never possible. A stop that isn't near the goal is only a last resort.
								local at, goal = all[stop], goals[index]
								if at.world ~= goal.world then
									link = false
									into[stop] = link
								else
									local nearSet = into.near
									if not nearSet then
										nearSet = {}
										for _, s in ipairs(into.list) do nearSet[s.index] = true end
										into.near = nearSet
									end
									if nearSet[stop] or lastly then
										local straightSec = Straight(at, goal) / RUN
										local had = best[START + index]
										if not had or seconds + straightSec <= had then
											link = { from = at, to = goal, seconds = straightSec, kind = "walk", beyond = Beyond(at, goal) or nil }
											into[stop] = link
										end
									end
								end
							end
							if link and Fresh(link).seconds then
								if not link.exact then Bounded(m, link, into, false, all[stop]) end
								if not Last(link) or lastly then
									local to, total = START + index, seconds + link.seconds
									local had = best[to]
									if not had or total < had or total == had and Wins(legs, back, on, node, to) then
										best[to], via[to], back[to], legs[to] = total, link, node, on
										Push(total, to)
									end
								end
							end
						end
					end
				end
			end
		end
		if began then starts.anew = debugprofilestop() - began end
		if not reached then
			if lastly then return nil end
			lastly = true
		else
			-- Ask about the walks on it. asked: one was answered, so search again. open: one is still being worked
			-- out. held: one wasn't asked about, because the time is up (spent). The first round always asks, so
			-- every call gets further.
			local asked, open, held = false, false, false
			local spent = till and round > 1 and not waiting and debugprofilestop() >= till
			local node = reached
			while node ~= START do
				local link = via[node]
				if link.kind == "walk" and not link.exact and not Searched(link) then
					Reckoned(link)
				elseif link.kind == "walk" and not link.exact and spent and not link.beyond then
					open, held = link, true
				elseif link.kind == "walk" and not link.exact then
					local seconds, state
					-- Already asked this frame, and Ground.lua hasn't worked since: it's still "working".
					if (link.open == frame and link.turn == turn) or (waiting and not link.beyond) then
						state = "working"
					else
						seconds, state = Walk(link.from, link.to, now, done)
					end
					if state == "working" then
						open = link
						link.open, link.turn = frame, turn
					else
						link.exact, link.state, link.seconds, link.told = true, state, seconds, linked.told
						bounds.learned = bounds.learned + 1
						asked = true
					end
				end
				node = back[node]
			end
			if asked and till and debugprofilestop() >= till then
				-- No time to search again. Return the way as it is.
				Owe(done, from, goals, opts)
				local path, pn, total = scratch.path, 0, 0
				for i = #path, 1, -1 do path[i] = nil end
				node = reached
				while node ~= START do
					local link = via[node]
					if not link.seconds then return nil, nil, nil, true, nil, nil, true end
					pn = pn + 1
					path[pn] = link
					total = total + link.seconds
					if link.state == "far" then far = true end
					node = back[node]
				end
				for i = 1, math.floor(pn / 2) do path[i], path[pn - i + 1] = path[pn - i + 1], path[i] end
				return path, total, reached - START, true, far, nil, true
			end
			if not asked then
				-- Nothing new to search with, so this is the quickest way.
				working = open ~= false
				if held then Owe(done, from, goals, opts) end
				local path, pn = scratch.path, 0
				for i = #path, 1, -1 do path[i] = nil end
				node = reached
				while node ~= START do
					local link = via[node]
					pn = pn + 1
					path[pn] = link
					if link.state == "far" then far = true end
					node = back[node]
				end
				for i = 1, math.floor(pn / 2) do path[i], path[pn - i + 1] = path[pn - i + 1], path[i] end
				-- The first walk is too far to work out, but a nearer stop can't be reached at all. Then you're
				-- somewhere the ground data doesn't cover, so say there's no way.
				local first = path[1]
				if first.from == from and first.state == "far" then
					local reach = Straight(from, first.to)
					for _, at in ipairs(near) do
						local link = starts[at.index]
						if link and link.exact and not link.seconds and not link.state and Straight(from, at) < reach then return nil end
					end
				end
				-- What it's waiting for: one of `firsts`, or the first such walk on the way.
				local doing
				for _, link in ipairs(firsts) do
					if link.open == frame and link.turn == turn and not link.exact then
						doing = link
						break
					end
				end
				for _, link in ipairs(doing and NONE or path) do
					if link.open == frame and link.turn == turn and not link.exact then
						doing = link
						break
					end
				end
				return path, best[reached], reached - START, working, far, doing, held or nil
			end
		end
	end
	return nil
end

-- A key made of the rides and flights a path uses, or "walk".
local function Keyed(path)
	local parts, pn = scratch.parts, 0
	for _, link in ipairs(path) do
		if link.kind ~= "walk" then
			pn = pn + 1
			local key = link.ride and link.ride.key
			if not key then
				key = link._key
				if not key then
					key = "flight:" .. link.from.node .. ">" .. link.to.node
					link._key = key
				end
			end
			parts[pn] = key
		end
	end
	if pn == 0 then return "walk" end
	if pn == 1 then return parts[1] end
	return table.concat(parts, ",", 1, pn)
end

-- Turns a path into a journey. Walks in a row become one leg, up to T.REACH yards. Such a leg has via (the stops
-- between) and parts (each walk's seconds). If it's longer, the walk stays in several legs with chain = true.
local function Legs(path, seconds, goal)
	local journey = { seconds = seconds, goal = goal, key = Keyed(path), n = 0 }
	local last
	for _, link in ipairs(path) do
		if link.kind == "walk" and last and last.by == "walk" and not last.far and link.state ~= "far"
			and not Beyond(last.from, link.to) then
			last.via = last.via or {}
			last.via[#last.via + 1] = last.to
			if not last.parts then last.parts = { last.seconds } end
			last.parts[#last.parts + 1] = link.seconds
			last.to, last.seconds = link.to, last.seconds + link.seconds
		else
			last = nil
		end
		if not last then
			local leg = { from = link.from, to = link.to, seconds = link.seconds }
			journey.n = journey.n + 1
			journey[journey.n] = leg
			last = leg
			if link.kind == "walk" then
				leg.by = "walk"
				if link.state == "far" then leg.far = true end
			elseif link.kind == "flight" then
				leg.by, leg.aboard, leg.wait, leg.sure = "flight", link.aboard, 0, link.sure
			else
				local ride = link.ride
				leg.by, leg.ride, leg.sure = ride.by, ride.key, link.sure
				leg.wait = not link.sure and ride.wait or nil
				leg.aboard = link.sure and link.seconds or ride.aboard
				leg.every = ride.wait > 0 and ride.wait * 2 or nil
			end
		end
	end
	for index = 1, journey.n do
		local leg, after = journey[index], journey[index + 1]
		if leg.by == "walk" and after and after.by == "walk" then leg.chain, after.chain = true, true end
	end
	return journey
end

-- Walk for Again. next: it's the next walk you'd take, so it may be over T.REACH.
local function Ahead(a, b, next, opts)
	if not next and Beyond(a, b) then return Straight(a, b) / RUN, "far" end
	return Walk(a, b, opts and opts.now, opts and opts.done)
end
-- Times a journey again from your position. Returns the new one, and true if it has a walk too long to work out. nil if
-- it can't be used: it ends elsewhere, a walk isn't known, or you can't take one of its rides.
local function Again(from, goal, journey, opts)
	local last = journey[journey.n]
	if not goal or not last or last.to.world ~= goal.world or Straight(last.to, goal) > LEAD_NEAR then return nil end
	local m = Made()
	local known, side, by = Known(), Side(), opts and opts.by
	local out = { goal = journey.goal, key = journey.key, n = journey.n, seconds = 0 }
	local least = false
	for index = 1, journey.n do
		local leg = {}
		for key, value in pairs(journey[index]) do leg[key] = value end
		if leg.by == "walk" then
			if index == 1 then leg.from = from end
			if index == journey.n then leg.to = goal end
			if index == 1 or index == journey.n then
				-- Only the first and last walk can have changed, not the ones between stops.
				local via, parts = leg.via, leg.parts
				local count = parts and #parts or 1
				local at = index == 1 and 1 or count
				local a = at == 1 and leg.from or via[at - 1]
				local b = at == count and leg.to or via[at]
				local seconds, state = Ahead(a, b, index == 1 and at == 1 and not leg.far, opts)
				if not seconds then return nil end
				if parts and count > 1 then
					parts = { unpack(parts) }
					parts[at] = seconds
					if index == 1 and index == journey.n and count > 1 then
						local tail, tailState = Ahead(via[count - 1], leg.to, false, opts)
						if not tail then return nil end
						parts[count] = tail
						if tailState == "far" then state = "far" end
					end
					seconds = 0
					for _, each in ipairs(parts) do seconds = seconds + each end
					leg.parts = parts
				end
				leg.seconds, leg.far = seconds, state == "far" or nil
				if leg.far then least = true end
			end
		elseif leg.by == "flight" then
			if not (Flight and leg.from.node and known[leg.to.node]) or (by and by.flight == false)
				or not Mine(leg.from.whose, side) or not Mine(leg.to.whose, side) then
				return nil
			end
			local aboard, sure = Flight.Seconds(leg.from.node, leg.to.node, known, (Base()))
			if not aboard then return nil end
			leg.seconds, leg.aboard, leg.sure = aboard + TALK, aboard, sure
		else
			local ride = m and m.byKey[leg.ride]
			if not ride or not Mine(ride.whose, side) or (by and by[ride.by] == false) then return nil end
			local seconds, sure = RideSeconds(ride)
			leg.seconds, leg.sure = seconds, sure
			leg.wait = not sure and ride.wait or nil
			leg.aboard = sure and seconds or ride.aboard
		end
		out[index] = leg
		out.seconds = out.seconds + leg.seconds
	end
	return out, least
end

local function Ridden(path)
	for _, link in ipairs(path) do
		if link.kind ~= "walk" then return true end
	end
	return false
end

-- Replaces the goals you can't walk to, like a ledge, with their "foot": where the climb up to them starts (T.Sealed).
-- The foot's `sealed` is the real goal. Returns the goals, a table from their new indexes to the old ones (nil if none
-- was replaced), and true if a foot was found just now.
--   look   false: only use the feet we know. true: ask Ground.lua. "idle": ask, but don't make it do any work.
-- Results are cached by goal in linked.feet: { foot = place or false, sure, told }. One that isn't sure is checked
-- again after the next SHY_TERRAIN.
local function Footed(from, goals, look)
	if not look and linked.footed == 0 then return goals end
	local feet = linked.feet
	local out, back, found
	for index, place in ipairs(goals) do
		local key = place._fk
		if not key or place._fn ~= place.north or place._fw ~= place.west or place._fl ~= place.level or place._fu ~= place.up then
			key = place.world .. ":" .. place.north .. ":" .. place.west
			if place.level ~= nil or place.up ~= nil then
				key = key .. ":" .. tostring(place.level) .. ":" .. tostring(place.up)
			end
			place._fk, place._fn, place._fw, place._fl, place._fu = key, place.north, place.west, place.level, place.up
		end
		local known = feet[key]
		if look and (not known or (not known.sure and known.told ~= linked.told)) and T.Has(place.world) then
			local near = place.world == from.world and from or place
			local sealed, north, west = T.Sealed(place.world, near.north, near.west, place.north, place.west, place.level, place.up,
				look == "idle")
			if not sealed then
				if not known or known.foot then known = { foot = false } end
				known.told, known.sure = linked.told, north == true
			elseif north then
				known = { told = linked.told, sure = true, foot = T.Place(place.world, north, west, { name = place.name }) }
				known.foot.sealed, found = place, true
				linked.footed = linked.footed + 1
			else
				known = nil
			end
			if known and feet[key] ~= known then
				if not feet[key] then linked.nFeet = linked.nFeet + 1 end
				feet[key] = known
			end
		end
		local foot = known and known.foot
		if foot and not out then
			out, back = {}, {}
			for earlier = 1, index - 1 do out[earlier], back[earlier] = goals[earlier], earlier end
		end
		if out then out[#out + 1], back[#out + 1] = foot or place, index end
	end
	return out or goals, back, found
end

-- Fires SHY_JOURNEY, but only if the state, the time (in steps of 10 seconds) or the walk being worked out changed
-- since the last time for that destination.
local told, toldCount, TOLD = {}, 0, 200   -- destination -> what was last fired. Cleared after TOLD of them.
local function Tell(to, journey, state)
	if not (to and to.world) then return end
	local key = to._tk
	if not key or to._tn ~= to.north or to._tw ~= to.west then
		local wn = math.floor(to.north + 0.5) + 32768
		local ww = math.floor(to.west + 0.5) + 32768
		if to.world >= 0 and to.world < 65536 and wn >= 0 and wn < 65536 and ww >= 0 and ww < 65536 then
			key = (to.world * 65536 + wn) * 65536 + ww
		else
			key = ("%d:%.0f:%.0f"):format(to.world, to.north, to.west)
		end
		to._tk, to._tn, to._tw = key, to.north, to.west
	end
	local doing = journey and journey.doing
	local df, dt = doing and doing.from, doing and doing.to
	local fn = df and dt and math.floor(df.north + 0.5) or nil
	local fw = df and dt and math.floor(df.west + 0.5) or nil
	local tn = df and dt and math.floor(dt.north + 0.5) or nil
	local tw = df and dt and math.floor(dt.west + 0.5) or nil
	local st = state or "known"
	local s10 = journey and journey.seconds and math.floor(journey.seconds / 10) or -1
	local prev = told[key]
	if prev and prev[1] == st and prev[2] == s10 and prev[3] == fn and prev[4] == fw and prev[5] == tn and prev[6] == tw then
		return
	end
	if not prev then
		toldCount = toldCount + 1
		if toldCount > TOLD then
			wipe(told)
			toldCount = 1
		end
		prev = {}
		told[key] = prev
	end
	prev[1], prev[2], prev[3], prev[4], prev[5], prev[6] = st, s10, fn, fw, tn, tw
	Shy:Fire("SHY_JOURNEY", to, journey, state)
end

function T.Journey(from, to, opts)
	if not from or not to then return nil end
	PACE = T.Pace()
	RUN = PACE * BOUND
	local asked
	if to.world then
		scratch.single[1] = to
		asked = scratch.single
	else
		asked = to
	end
	local goals, back = Footed(from, asked, false)
	local path, seconds, goal, working, far, doing, paused = Solve(from, goals, opts)
	-- Maybe you can't walk to the goal. If we just learned that, search again to its foot. Don't wait until nothing is
	-- "working": that can take minutes.
	if far or not path or working then
		local footed, footedBack, found = Footed(from, asked, (far or not path) or "idle")
		if found then
			goals, back = footed, footedBack
			path, seconds, goal, working, far, doing, paused = Solve(from, goals, opts)
		end
	end
	-- Use the rest of the time for the tree.
	local growing = Tree.growing
	if growing then
		Tree.growing = nil
		if not growing.done and Grow(growing, growing.links, growing.count, Tree.till) then Tree.waiting[growing] = nil end
	end
	if not path then return nil, working and "working" or nil, working and paused or nil end
	-- Walk all the way if the ride doesn't save enough (GAIN, SPARE).
	if Ridden(path) then
		-- `seconds` is only a minimum then, so a walk we know wins.
		local least = working or far
		local walked, which
		-- Don't ask about a walk whose straight line already takes longer than this.
		local worth = math.max(seconds / GAIN, seconds + SPARE)
		for index, place in ipairs(goals) do
			if place.world == from.world and Straight(from, place) / RUN < worth and not Beyond(from, place) then
				local s, state = Walk(from, place, opts and opts.now, opts and opts.done)
				if state == "working" then working = true end
				if s and not state and (not walked or s < walked) then walked, which = s, index end
			end
		end
		if walked and (least or seconds > walked * GAIN or walked - seconds < SPARE) then
			local wl = scratch.walkLink
			wl.from, wl.to, wl.seconds = from, goals[which], walked
			path = scratch.walkPath
			seconds, goal, far = walked, which, false
		end
	end
	local journey = Legs(path, seconds, goal)
	-- journey.sealed: the goal you can't walk to. The journey ends at its foot.
	if back and goal then
		journey.goal = back[goal]
		if goals[goal].sealed then journey.sealed = asked[back[goal]] end
	end
	-- Keep the journey you're following if it's about as quick.
	local lead = opts and opts.lead
	if lead and lead.key ~= journey.key and lead.n and lead.n > 0 then
		local at = lead.goal or 1
		if back then
			at = nil
			for index, was in ipairs(back) do
				if was == (lead.goal or 1) then at = index end
			end
		end
		local held, least
		if at then held, least = Again(from, goals[at], lead, opts) end
		-- With `least`, its time is only a minimum, so it can't be compared to a known one.
		if held and held.seconds <= journey.seconds * STAY and (far or not least) then
			journey = held
			if back and goals[at].sealed then journey.sealed = asked[back[at]] end
		end
	end
	local state = (working and "working") or (far and "far") or nil
	if working and doing then journey.doing = { from = doing.from, to = doing.to } end
	Tell(to, journey, state)
	return journey, state, working and paused or nil
end

local followed   -- Ride.lua uses it to tell where you'll get off

function T.Follow(journey)
	followed = journey
end

function T.Following()
	return followed
end

-- Flight points come from the flight master's map, not the world map: that shows all of them as known, also the other
-- side's.

-- Learns the flight point you're at.
local function LearnBeside()
	local here, m = T.Here(), Made()
	for _, stop in ipairs(here and m and m.flights or {}) do
		if stop.world == here.world and Straight(stop, here) <= BESIDE then T.Learn(stop.node) end
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("TAXIMAP_OPENED")
events:RegisterEvent("UI_INFO_MESSAGE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:SetScript("OnEvent", function(_, event, _, message)
	if event == "PLAYER_ENTERING_WORLD" then
		local read = Read()
		if UnitLevel("player") == 1 and not read.born and next(Known()) == nil then
			read.born = true
			Shy:Fire("SHY_TERRAIN", "flights")
		end
		return
	end
	if event == "TAXIMAP_OPENED" then
		local here = T.Here()
		local read, first = Read(), false
		if here and here.world ~= nil and not read[here.world] then
			read[here.world], first = true, true
		end
		local nodes = C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID())
		for _, node in ipairs(nodes or {}) do
			if node.nodeID and node.state ~= Enum.FlightPathState.Unreachable then
				T.Learn(node.nodeID)
				read.seen = read.seen or {}
				read.seen[node.nodeID] = true
			end
		end
		LearnBeside()
		if first then Shy:Fire("SHY_TERRAIN", "flights") end
		return
	end
	if issecretvalue(message) or message ~= ERR_NEWTAXIPATH then return end
	LearnBeside()
end)

if Shy.Memory then
	Shy.Memory.Cache("Journey: cached graphs and links", function()
		wipe(graphs)
		graphs.base, graphCount = nil, 0
		wipe(walked)
		wipe(trees)
		wipe(Tree.waiting)
		wipe(linked.starts)
		wipe(linked.ends)
		wipe(linked.feet)
		linked.nStarts, linked.nEnds, linked.nFeet, linked.footed = 0, 0, 0, 0
		wipe(told)
		toldCount = 0
		wipe(baseCache)
		scratch.fromKey = nil
	end, function()
		return graphCount + linked.nStarts + linked.nEnds + linked.nFeet
	end)
end
