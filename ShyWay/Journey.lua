-- Shy.Way journeys: the quickest way from one place to another by every way there is. On foot over
-- the ground itself (Ground.lua: stairs, lifts, drops, the floor that high), and by every ride the game
-- has: a flight between flight points the character knows, a boat, a zeppelin, the Skyborne's airboat, the
-- tram, a portal. One question, one answer, the same for every addon: the card, the arrow, the maps and
-- the guides never disagree about the way.
--
--   local T = Shy.Way
--   T.Place(world, north, west [, opts]) -> place      a place: { world, north, west, up, level, name }
--        opts.up: the height the place stands at (the top of a tower, not the hall at its foot);
--        opts.level: T.GROUND, T.UNDER or T.ABOVE; opts.name: what it is called. Make a place once and
--        ask with it as often as wanted.
--   T.OnMap(map, x, y [, opts]) -> place or nil        the same from a map position (x, y: 0 to 1)
--   T.Here() -> place or nil                           where the player stands; aboard a flight, a boat, a
--                                                      zeppelin or the tram, where it lands (place.aboard: how)
--   T.Journey(from, to [, opts]) -> journey, state, paused
--   T.Journey(from, { place, place, ... } [, opts])    to the quickest reached of several (journey.goal)
--        journey = { seconds =, goal =, key =, n =, [1..n] = leg }; a walk's seconds are as the character
--        goes (Shy.Way.Pace: ridden where they ride)
--        leg = { by = "walk" | "flight" | "boat" | "zeppelin" | "airboat" | "tram" | "portal",
--                from = place, to = place, seconds = the whole leg (a ride's wait and talk in it),
--                aboard = seconds riding, wait = seconds waited on average, every = seconds between two
--                departures, sure = the time was kept from riding it (not reckoned), ride = its key,
--                far = a walk too long to work out, reckoned at least this long }
--        A ride's ends are stops: places with by, name, whose ("A", "H", "" anyone's) and, for a flight
--        point, node.
--        state: nil, known. "working": being worked out; journey is the quickest found so far (or nil; a
--        walk that is known rather than a ride whose walks are not yet), a reckoning and not yet the way:
--        journey.doing = { from = place, to = place } is the walk on it the ground is working out, and
--        SHY_TERRAIN is sent when there is more. SHY_JOURNEY (to, journey, state) is sent when the walk being
--        timed or the best so far changes, and once it is known: what shows the way can say so at once. "far": a walk on it is too long to work out, and no
--        other way reaches. A nil
--        journey with a nil state: no way at all is known (a place the ground doesn't reach).
--        paused: true with "working" where the journey stopped on its own time (PLAN): asked again, at once or
--        on the next turn, it goes on from there. nil with "working": it waits on the ground, and is told by
--        `done` or SHY_TERRAIN; asking again before then finds the same.
--        opts.lead: the journey being followed; it is kept until another is clearly quicker (STAY)
--        opts.by: { flight = false, boat = false, ... }: ways not to take
--        opts.now: worked out on the spot (a test, a generator), never "working"
--        Under a loading screen or in a dungeon (T.Held, Way.lua) every journey is nil and "working", one asked
--        on the spot too: SHY_TERRAIN says when to ask again.
--        opts.done: called once when a walk this journey waits on is known (Shy.Way.Ask's `done`): whoever
--        asked asks again then, in that frame, and need not wait for the news, which comes a second apart
--   T.Follow(journey), T.Following() -> journey        the journey the player follows now, as whoever leads them
--                                                      says (one at a time; nil: none)
--   T.Flights() -> { [node] = true }                   the flight points the character knows
--   T.KnowsFlight(name) -> bool                        ... one by its name or a part of it ("Crossroads")
--   T.FlightsRead([world]) -> bool                     whether those are known at all in that world (default: here):
--                                                      a flight master's map opened there, or they began at level 1
--   T.FlightNew(node) -> bool                          a point they lack is surely new: a known point flies to it
--                                                      straight, so it would have shown (a map shows only what it reaches)
--   T.CanFly(from, to) -> bool or nil                  whether the character can take a flight to the point named
--        `to` (its name or a part of it): one of their side they know, reached over points they know from the
--        point at the place `from` (the one beside it, theirs by talking to its master); from nil: from anywhere.
--        nil where that can't be told: `to` is no flight point of their side
--   T.Learn(node [, quiet])                            ... one more (the flight master's map teaches them);
--                                                      quiet: no SHY_TERRAIN (many at once)
--   T.Kept(ride, seconds [, aboard])                   a ride timed from its stop to where it lands (aboard: from
--                                                      setting off); each the mean of the last few (Ride.lua times them)
--   T.Rides(), T.Stops()                               every ride ({ from, to, by, aboard, wait, whose, key, line,
--                                                      boat }) and every stop
--   T.Boats(), T.Legs()                                every boat (the stops it calls at, in order) and every leg
--                                                      of one (its way from a stop to the next)
--   T.Via(ride) -> { stop, ... }                       the stops its boat calls at on the way
--   T.RideSeconds(ride [, aboard]) -> seconds, sure    a ride as the character takes it, its wait in it (aboard: none)
--
-- How: two levels. The stops (every flight point, dock, zeppelin tower, airboat landing, tram door and
-- portal) are a graph, shipped (Data\Transit.lua): the rides between them, and the seconds on foot between
-- two stops of one ground up to REACH yards apart, worked out over its floors when the ground was made. That
-- graph carries every long way, by ride, flight or foot, and costs nothing to look up. The ground itself
-- (Ground.lua) is asked only for the short walks at the ends: from the place a journey starts to the stops
-- within REACH of it, from those within REACH of where it ends, and straight there where the two are that
-- near. A place with no stop so near is joined to its NEAREST few. Each of those walks starts as the
-- straight line at a runner's best pace, which no walk beats; the quickest way is found, each walk on it is
-- asked of the ground, and the way is found again, until the quickest is walked all over ground known. Only
-- the few walks that could have been quicker are asked. A walk the ground can't work out (too far, round
-- a mountain) is a last resort: taken only where no other way reaches at all. One longer than REACH is
-- searched only where it is the walk from where someone stands, straight to the goal or to a stop of theirs:
-- the next one walked. Any other is reckoned at its least and never searched (it would run across the
-- continent for a walk nobody takes yet), and searched once it is the next. A walk from where someone
-- stands to a stop is searched from the stop, and a walk to the goal from the goal, so each search is kept
-- however the player moves, and shared by every journey to that goal.
--
-- Far apart on foot, a journey walks from stop to stop (journey legs of walks one after another): each a
-- chunk the ground finds quickly, and a trail leads along them one at a time (Trail.lua).

local _, ns = ...
local T = Shy.Way
local Flight = T.Flight

local FOOT = 7               -- yards a second: a runner's pace, as the ground reckons every walk
local BOUND = 1.05           -- no walk is quicker than the character's pace times this (a little over it: a lower bound)
local PACE = FOOT            -- yards a second: the character's pace (T.Pace: a runner's, or their mount's), read as a
local RUN = PACE * BOUND     -- journey is asked for; and what no walk is quicker than
local TALK = 10              -- seconds at a flight master before a flight
local STAY = 1.2             -- the journey being followed is kept until another takes less than its time over this
local LEAD_NEAR = 40         -- yards: ... while it ends this near the place asked for (a camp's middle moves a little)
local GAIN = 0.9             -- a ride is taken where it takes no more than this share of the walk ...
local SPARE = 45             -- ... and spares this many seconds of it
local LONGEST = 1800         -- seconds: a ride timed longer than this was something else
local RUNS = 5               -- rides a kept time is the mean of
local BIG = 1e12
-- Yards: the longest walk asked of the ground. The shipped walks between stops reach as far, and the ground
-- finds most walks this long in a few thousand nodes. Further goes from stop to stop.
T.REACH = 4000
local NEAREST = 3            -- stops a place is joined to on foot where none is within REACH
local LANDMARK = 1500        -- yards: ends further apart than this have the walk to their nearest stop asked first
-- Milliseconds a journey goes on asking the walks on its way, finding it again after each. Past them it is the
-- quickest found so far, "working": what was asked stays known, and the next ask goes on from there.
local PLAN = 1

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
	-- (Aboard a boat, a zeppelin or the tram: where you get off, else where it lands next, Ride.lua.)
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
			-- You'll land beside the flight master, at his height.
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
-- Shy.Way.data.transit (Data\Transit.lua): stops { by, world, north, west, up, whose, name, id, node, map, x, y }
-- (x, y in hundredths of a percent; a stop's place has them 0 to 1, as T.OnMap's), rides { from,
-- to, by, seconds aboard, seconds waited, whose }, walks [stop] = { stop, seconds, ... }. A ride's key (its
-- kept time) is by its stops' ids, the same from one build to the next.

local made                   -- the stops and rides as places, made from Shy.Way.data.transit once
local version = 0            -- what is known has changed: flight points learned, a ride timed

-- The walks between stops as the data has them, less those that can't be walks: an end that is no stop or is
-- on another world, further apart than any is worked out (WALK.far), or quicker than a runner over the
-- straight line (less the world's longest lift: a portal carries you most of the way). Such a walk is a
-- fault in the data. Left out it costs a link; left in it sends you the wrong way round. Counted in
-- made.dropped.
local WALK = { far = 4000, slack = 5 }
local function Walks(made, data)
	local reach = {}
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
	-- (walkTo[from][to]: the same walks looked up by their ends, a runner's seconds.)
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
	-- Each boat's legs, from each stop it calls at to the next: the ride there where one is on that boat. With
	-- no boats known, each ride with a line is a leg of its own.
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

-- What the character has: their side, the flight points they know.
local function Side()
	return SIDE[UnitFactionGroup("player") or ""] or ""
end

local function Mine(whose, side)
	return whose == "" or side == "" or whose:find(side, 1, true) ~= nil
end

-- The flight points this character knows (ShyWayDB.flightPoints, by character: [node] = true). Lists kept before
-- they were learned from the flight master's map alone held points nobody had found (the world map calls every
-- point found): they are dropped once (flightPointsKept), and the next flight map teaches them again.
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

-- Where this character's flight points have been read (ShyWayDB.flightsRead[guid]: { [world] = true, seen =
-- { [node] = true }: the points a map showed }, or born = true: met at level 1, so nothing was missed). A flight
-- master's map reads its own world only. Until then an empty list means "not known yet", not "none".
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

-- Whether a flight point the character lacks is surely theirs to find. A map shows every point you know that it
-- can reach from where you stand, and only those, so one cut off from them may be known all the same. One that a
-- point a map showed flies to straight would have shown too: that one is surely new. (A point learned with no map
-- open says nothing of its neighbours.)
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

-- Whether the character knows a flight point by its name or a part of it, any case ("Crossroads" is
-- "The Crossroads, The Barrens").
function T.KnowsFlight(name)
	local m = Made()
	if not (m and name and name:find("%w")) then return false end
	local known, wanted = Known(), name:upper()
	for _, stop in ipairs(m.flights) do
		if known[stop.node] and stop.name and stop.name:upper():find(wanted, 1, true) then return true end
	end
	return false
end

-- Whether a flight can be taken, as the journeys take them (Graph): to a point the character knows, from any point
-- of their side (talking to its master gives it), over the points they know between (Shy.Way.Flight.Route).
local BESIDE = 150           -- yards: a flight point this near a place is the one its flight master gives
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

-- Every ride there is: { from, to (stops), by, aboard, wait, whose, key, line }; and every stop.
function T.Rides()
	local m = Made()
	return m and m.rides or {}
end

-- (And how many of the data's walks were left out as none anyone could walk: Walks. 0 in a sound file.)
function T.Stops()
	local m = Made()
	if not m then return {}, 0 end
	return m.stops, m.dropped
end

-- Every boat, zeppelin and airboat ({ by, whose, calls = { { stop, halted, sailed, line }, ... }, legs, index }),
-- the stops it calls at in the order it sails them; and every leg ({ from, to, by, whose, line, boat, call,
-- aboard, ride, key }), a boat's way from one stop to the next (boat.legs[n] leaves from boat.calls[n]).
function T.Boats()
	local m = Made()
	return m and m.boats or {}
end

function T.Legs()
	local m = Made()
	return m and m.legs or {}
end

-- The stops a ride's boat calls at on the way, after where it leaves and before where it lands: { stop, ... }
-- (none for a boat that goes straight there).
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
	-- The other side's points are never the character's.
	local stop = node and m and m.byNode[node]
	if stop and not Mine(stop.whose, Side()) then return end
	if node and not known[node] then
		known[node] = true
		version = version + 1
		if not quiet then Shy:Fire("SHY_TERRAIN", "flights") end
	end
end

-- Only invalidate cached graphs when a landing actually recorded a new flight time.
local lastFlightTimed = ns and ns.flightTimedVersion or 0
Shy:On("SHY_FLIGHT", function(flight)
	if flight then return end
	local tv = ns and ns.flightTimedVersion
	if tv == nil or tv ~= lastFlightTimed then
		lastFlightTimed = tv or lastFlightTimed
		version = version + 1
	end
end)

-- The rides timed on this account (ShyWayDB.air.rides: [ride's key] = { s = seconds from its stop to where it
-- lands, the wait in them, n = runs; a = seconds aboard, from setting off, an = runs }).
local function Timed()
	local saved = T.Saved()
	saved.air = saved.air or {}
	saved.air.rides = saved.air.rides or {}
	return saved.air.rides
end

-- No ride takes less than this share of its line at a transport's speed (ride.aboard): a time under it was
-- no ride's (a ride joined short of its end). Nor more than RIDE.most times the ride and a whole round of
-- waiting: a time over that had something else in it (a stand in the tram's hall, a logout aboard). Neither
-- is kept or used.
local SHORTEST = 0.4
local RIDE = {
	most = 2,                -- times the ride and a round of waiting
	least = 60,              -- seconds any ride may take: a portal's loading screen
}
local function Plausible(ride, seconds)
	if seconds == nil or seconds < (ride.aboard or 0) * SHORTEST then return false end
	return not ride.aboard or seconds <= math.max(RIDE.least, (ride.aboard + 2 * (ride.wait or 0)) * RIDE.most)
end

-- A ride's seconds, its wait in them (aboard: from setting off), and whether that was timed.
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

-- A ride's seconds as the character will take it (kept, else reckoned with the wait; aboard: from setting off,
-- no wait), and whether timed.
function T.RideSeconds(ride, aboard)
	return RideSeconds(ride, aboard)
end

-- The graph ---------------------------------------------------------------------------------------
-- Made again when what is known changes (side, flight points, kept times, what may be ridden): the links
-- out of each stop, { to, seconds, kind, ride } where kind is "walk", "ride" or "flight".

-- (One kept for each way of travelling asked, GRAPHS at most: a route asks both on foot alone and by every ride,
-- turn about.)
local graphs, graphCount, GRAPHS = {}, 0, 4
local walked = {}   -- the walks between stops, by stop: { m, key, lists }
local baseCache = {}
local scratch = {
	single = {}, ends = {}, direct = {}, directTo = {}, straightTo = {}, firsts = {}, path = {}, parts = {}, oweParts = {}, nearSpare = {},
	walkLink = { kind = "walk", exact = true }, walkPath = {},
}
scratch.walkPath[1] = scratch.walkLink

-- Cache the base and walks keys until side, pace, version, or known-flight count changes.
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

local function Graph(by)
	local m = Made()
	if not m then return nil end
	local base, known, walksKey = Base()
	local side = Side()
	local byBits = ByBits(by)
	-- Drop graphs built for an older base so stale graphs and their trees are freed together.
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
	-- (Made once for every graph they are the same in: each graph lists them.)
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
	-- Flights: from any flight point of the character's side (they learn it there, talking to its master)
	-- to every one they know.
	if Flight and not (by and by.flight == false) then
		-- (Those known and theirs first: few, where every flight point is many.)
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

-- A heap of { seconds, node } pairs kept in two arrays. (Of two as quick, the lower node first: what is reached
-- first never hangs on the order things were found in.)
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

-- Of two ways to node `to` as quick, whether the one of `links` links on from node `from` is taken over the one it
-- has (legs, back: the search's tables): the one of fewer links, then the one on from the lower node. The same way
-- however the search came to them. (Asked only on a tie: a way quicker is taken, one slower isn't.)
local function Wins(legs, back, links, from, to)
	local was = legs[to]
	return links < was or (links == was and from < back[to])
end

-- Walks asked of the ground ---------------------------------------------------------------------------

-- Seconds over the ground from one place to another, as the character goes (T.Paced: ridden where they ride):
-- seconds; or nil and "working"; or the least it can be and "far"; or nil (no way).
local function Walk(from, to, now, done)
	if from.world ~= to.world then return nil end
	-- A walk from a stop starts at the stop's height (from.up). Where you stand has none.
	local seconds, state, least
	if now then
		seconds, state, least = T.Seconds(from.world, from.north, from.west, to.north, to.west, to.level, to.up, from.up)
	else
		seconds, state, least = T.Ask(from.world, from.north, from.west, to.north, to.west, to.level, to.up, done, from.up)
	end
	if seconds then return T.Paced(seconds) end
	if state == "far" then return least and T.Paced(least) or Straight(from, to) / RUN, "far" end
	if state == "working" then return nil, "working" end
	-- No ground kept for that world: the straight line at a runner's pace, as anyone would reckon it.
	if not T.Has(from.world) then return T.Paced(Straight(from, to) / FOOT) end
	return nil
end

-- The journey ---------------------------------------------------------------------------------------

-- The ends' links: from the start to the stops near it (Near), from the stops near each goal to that goal, and
-- from the start straight to each goal of its world: { kind = "walk", from, to, seconds, exact, state }. A
-- walk longer than REACH (beyond) is never asked of the ground while another way reaches.
-- Found over the graph with every walk not yet asked at its least; each walk on the quickest way is asked;
-- again, until the quickest is all known (or what is left on it is being worked out).
-- The links out of a start and into a goal are kept, on the graph they were made on: a route asks a journey to
-- each of its stops at once, all from where the player stands, and the same journeys again at every build, so
-- each walk on them is asked of the ground once, and nothing is made again for every stop or every build. A
-- walk the ground knows (its seconds, or that it is too far to work out) stays as it was told until the ground
-- says what ways there are changed (SHY_TERRAIN for anything but ways found); one it said has no way is asked
-- again once it tells anything at all (link.told: ways found may open one). A search refused room answers
-- "working", never "no way". STARTS and ENDS places are kept at the most: someone walking asks from a new place
-- at every look.
local linked = { starts = {}, ends = {}, feet = {}, nStarts = 0, nEnds = 0, nFeet = 0, footed = 0, STARTS = 96, ENDS = 384, told = 0 }
-- (Shared by every graph of the same walks: whatever rides are left out or known.)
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
	-- (Taken for another floor where you stand: the links between places are the same.)
	if why ~= "found" and why ~= "floor" then linked.stale = true end
end)

-- (One search at a time: what it reached, by what link, from where and in how many links, in tables kept for it.
-- A kept search over the stops, Grow, has its own: cold, the ones a search asked anew has.)
local best, via, back, legs = {}, {}, {}, {}
local cold = { best = best, via = via, back = back, legs = legs, heapS = heapS, heapN = heapN }
local NONE = {}

-- A walk the ground said has no way, with news from it since: to be asked again, at its least. Asked again every
-- frame instead, a goal no stop can walk to never settles: each frame learns a few of its walks in its time and
-- forgets them by the next.
local function Fresh(link)
	if link.exact and not link.seconds and link.told ~= linked.told then
		link.exact, link.state, link.seconds, link.boundAt = nil, nil, Straight(link.from, link.to) / RUN, nil
	end
	return link
end

-- Whether a walk is longer than the ground is asked for (REACH), on a world whose ground is kept. (With no ground
-- every walk is the straight line, and costs nothing.)
local function Beyond(a, b)
	return Straight(a, b) > T.REACH and T.Has(a.world)
end

-- A walk taken only where no other way reaches: beyond REACH, or asked and too far to work out.
local function Last(link)
	return link.beyond or link.state == "far" or (link.spared and not link.exact) or false
end

-- Whether a walk is asked of the ground at all: within REACH, or beyond it where it is the one walked next
-- (link.ahead: from the start, straight to a goal or to a stop). Else it is known at once at its least, too
-- far to work out.
local function Searched(link)
	return not link.beyond or link.ahead == true
end
-- (Each walk learned moves bounds.learned on: a bound worked out before is kept until then. Bound, below.)
local bounds = { learned = 0 }
local function Reckoned(link)
	link.exact, link.state, link.told = true, "far", linked.told
	bounds.learned = bounds.learned + 1
end

-- Stops of the player's faction joined to `place` on foot (within REACH, or the NEAREST nearest).
-- needSet / needEvery control whether the lookup set or full same-world stop list are built.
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

-- The nearest of a place's stops (Near): its walk is asked first, and is the place's landmark (Bound).
local function Nearest(list, place)
	local best, least
	for _, stop in ipairs(list) do
		local yards = Straight(stop, place)
		if not least or yards < least then best, least = stop, yards end
	end
	return best
end

-- The least a walk not yet asked of the ground can take, from the shipped walks. A walk from S to X is no
-- longer than S to the start and on from there, so the start to X takes at least S to X less S to the start; and
-- the start to S no longer than the start to X and on to S, so at least the start to S less X to S. Each stop near
-- the start whose walk from it is known is such an S; and so for a goal, by the stops near it whose walk to it is
-- known. (A walk one way is taken for the walk back: SURE of a shipped walk is counted, for the slopes.) These
-- bounds sit far closer than the straight line: a stop round a mountain is known to be, and isn't asked.
local SURE = 0.9
local function Shipped(m, a, b)
	local row = m.walkTo[a]
	local seconds = row and row[b]
	return seconds and T.Paced(seconds) * SURE
end
-- least: what the walk is known to take at least so far; side: the links known at one end (starts, or a goal's into); out: whether the walk leaves that
-- end (from the start) or comes into it (into a goal). other: the stop at the walk's other end, if it is one.
-- Returns the least, and whether the walk is spared: the way by such a stop (the shipped walk and the known one)
-- takes no more than SPARED seconds, or SPARED_SHARE of it, over that least. Asking the ground could gain no more:
-- the way goes by the stop, and the ground is never asked.
local SPARED, SPARED_SHARE = 60, 0.15
local function Bound(m, least, side, out, other)
	-- (No ground kept there: every walk is the straight line, known at once.)
	if not (m and other and T.Has(other.world)) then return least end
	local most
	for _, landmark in ipairs(side.list) do
		local known = side[landmark.index]
		local w = known and known.exact and known.seconds
		if w and landmark ~= other then
			local a, b = landmark.index, other.index
			-- (Out of the start: start to X >= S to X - S to start, and >= start to S - X to S. Into a goal: X to goal
			-- >= X to G - goal to G, and >= G to goal - G to X.)
			local through = out and Shipped(m, a, b) or Shipped(m, b, a)
			local back = out and Shipped(m, b, a) or Shipped(m, a, b)
			if through and through - w > least then least = through - w end
			if back and w - back > least then least = w - back end
			if through and (not most or through / SURE + w < most) then most = through / SURE + w end
		end
	end
	return least, most ~= nil and most - least <= math.max(SPARED, SPARED_SHARE * most) or nil
end
-- A link's own bound, its seconds and spared: worked out again only once a walk is learned or the pace changes.
-- (A route asks a journey from the same place to one goal after another: each bounded every stop round it anew.)
-- base: the least it is bounded from, where that isn't its seconds (a stop with no link yet: the straight line).
local function Bounded(m, link, side, out, other, base)
	if link.boundAt ~= bounds.learned or link.boundPace ~= PACE or (base and link.boundBase ~= base) then
		link.seconds, link.spared = Bound(m, base or link.seconds, side, out, other)
		link.boundAt, link.boundPace, link.boundBase = bounds.learned, PACE, base
	end
	return link.seconds, link.spared
end

-- A journey whose time was spent, for someone who waits to be told (opts.done), goes on by itself in the ground's
-- frame work (Tier.GoOn), a turn a frame, and done is called once it has gone as far as planning takes it: known, or
-- waiting on a walk on the ground. (No walk was left on the ground for it, so no news would come.) Kept by where it
-- goes, whoever asked: one done may wait on many journeys asked over many frames. Each is told: none is let go
-- untold. Past MOST, or WAIT seconds on, one is told as it is and let go: its asker asks again if it still cares.
local owed = { list = {}, told = {}, queue = {}, n = 0, seq = 0, MOST = 32, WAIT = 30 }
local function OwedOrder(a, b) return a.order < b.order end
local function Owe(done, from, goals, opts)
	if not done then return end
	-- (Going on by itself: still paused, it stays.)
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
-- On with each, for up to `ms`: one at the least. True while any is still paused.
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

-- The search over the stops from a start, kept. A route asks a journey to each of its stops, a farm weighing one
-- to each farm, all from where you stand: each searched the stops anew, and for goals far apart nearly all of
-- them. Kept, it is searched once and whole (no goal ends it), and each asking reads its goals off it: straight
-- there from the start, or by a stop near each. One for each way of travelling (a graph: GRAPHS at most), from one
-- start: while the walks out of that start are as it had them (one learned: it is searched again). It is grown in
-- what each asking leaves of its PLAN, and goes on at the next; meanwhile each asking is searched anew, as ever.
-- Begun at the second asking from a start (asked once from each step of a way, a hop's search ends early: cheaper
-- anew), once the walks out of it are as they were at the asking before; never with last resorts (rare, and asked
-- anew).
-- (For a test to compare the two: Tree.cold, every asking searched anew; Tree.eager, the kept search taken at every
-- asking, begun and grown whole there and then. Counted: Tree.planted, searches begun; Tree.grown, grown whole;
-- Tree.read, rounds read off one; Tree.anew, rounds searched anew.)
Tree = { cold = false, eager = false, planted = 0, grown = 0, read = 0, anew = 0 }
if T.Tier then T.Tier.Tree = Tree end
trees = setmetatable({}, { __mode = "k" })   -- [graph] = { starts, sig, best, via, back, heapS, heapN, heapCount, done, goals }

-- A walk out of the start to a stop near it, as the search over the stops takes it: its link (made where there is
-- none), and what it is reckoned at.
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

-- Begun anew from the start: its walks out to the stops near it, each as it is reckoned now (t.sig).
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

-- Whether the walks out of the start are as the kept search had them.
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

-- On with the search over the stops, as Solve's (with no goal to end it), until `till`. True once it is whole.
-- (t.spent: its milliseconds so far. Tree.whole: what the last grown whole took in all.)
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

-- The kept searches still growing, grown in the ground's frame work for up to `ms`: true while any is left.
Tree.waiting = setmetatable({}, { __mode = "k" })
Tree.Work = Shy.Clocked("journey: searches kept", function(ms)
	local till = debugprofilestop() + ms
	for t in pairs(Tree.waiting) do
		if t.done or Grow(t, t.links, t.count, till) then Tree.waiting[t] = nil else return true end
	end
	return false
end)

-- The kept search for this graph and start, whole; nil where it isn't yet (searched anew meanwhile). Begun once the
-- walks out of the start are as they were at the asking before (while they are learned, it would begin again at
-- every asking). Grown whole in place of an asking's first search where that search last took as long (whole), or
-- where it is asked on the spot; else a SLICE in each asking's first round, and in what an asking leaves
-- (Tree.growing) and the ground's frame work (Tree.Work). An asking never waits on it: till it is whole, it is
-- searched anew.
Tree.SLICE = 0.2               -- milliseconds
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

-- The goals read off a kept search (as Solve's would reach them: straight there, or from a stop near each), into
-- its own tables. Returns the goal reached first, if any.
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
			-- (No quicker than a stop near the start to the goal, less the start to that stop.)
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
	-- (Only the goal reached first is wanted: a stop from which a goal can't be reached sooner than one already is,
	-- by the least its walk can take, is passed by. A walk's bound only ever rises.)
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
				-- (Walked here with no ride yet: on to a goal only where the walk straight there is a last resort.)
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

-- Returns the path (links), its seconds, which goal, whether a walk on it is still worked out, whether one is
-- too far to work out, and the first walk being worked out (a link).
local function Solve(from, goals, opts)
	local now, done = opts and opts.now, opts and opts.done
	local till = not now and debugprofilestop() + PLAN
	best, via, back, legs = cold.best, cold.via, cold.back, cold.legs
	heapS, heapN, heapCount = cold.heapS, cold.heapN, 0
	Tree.till, Tree.growing = till, nil
	local g, fresh = Graph(opts and opts.by)
	-- (Made now and the time spent on it: found on the next ask.)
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
	-- The links out of the start, by stop, and into each goal: each made when a search first takes it (a hop
	-- between two places near each other takes few of them, and a journey is asked for every place of a way).
	local starts = kept.starts[fromKey]
	if not starts then
		-- least: the straight line to each stop, in seconds, kept for the ones not taken. near: the stops it is
		-- joined to on foot. asked: journeys asked from it.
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
	-- Node numbers: stops 1..count; the same stops count + 1..2 * count as landed at by a flight (from which
	-- no flight leads on: the flight there would have flown on through it, with no landing and no word with
	-- the flight master between); and 2 * count + 1..3 * count as walked to from the start with no ride yet
	-- (from which a walk leads to a goal only where the walk straight there is a last resort: else a walk
	-- there and a walk on is no quicker, and each would be a search of its own over the ground); the start
	-- 3 * count + 1; goal i 3 * count + 1 + i.
	local START = 3 * count + 1
	local WALKED = 2 * count
	local working, far = false, false
	-- The walks to the nearest stop at each end first, where the ends are far apart: each is short, and once known
	-- it bounds every other walk at that end (Bound). Until they are, no other walk is asked.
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
	-- (Last resorts are left out until nothing else reaches: lastly, they are taken too.)
	local lastly = false
	-- (The search over the stops kept, where it is taken: Grown.)
	local keep = g and count > 0 and not Tree.cold and (starts.asked > 1 or Tree.eager)
	for round = 1, 64 do
		local reached
		-- (In the first round, which is searched whatever the time: grown whole where this start's search anew took
		-- as long the last time, starts.anew. Grown.)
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
					-- From the start: straight to each goal, and to every stop nearer than the nearest of them (a
					-- way by a stop no nearer than a goal is no quicker than the straight line to that goal).
					local bound = BIG
					for at, link in ipairs(direct) do
						if link.seconds and not link.exact then
							-- (No quicker than a stop near the start to the goal, less the start to that stop.)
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
					-- (Lastly, every stop of its world: beyond REACH, each a last resort.)
					for _, at in ipairs(lastly and starts.every or near) do
						local link = starts[at.index]
						local walk
						if link then
							walk = Fresh(link).seconds
							if walk and not link.exact then walk = Bounded(m, link, starts, true, at) end
						else
							-- (Its bound kept as a link's is, Bounded: on its own record until one is made.)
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
						-- (Walked here with no ride yet: on to a goal only where the walk straight there is a last resort.)
						local straight = straightTo[index]
						if not walked or not straight or Last(straight) then
							local link = into[stop]
							if link == nil then
								-- (A stop it isn't joined to is lastly, as a last resort: until then, none, and not kept.)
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
			-- (Nothing reached without the last resorts: once more with them.)
			if lastly then return nil end
			lastly = true
		else
			-- The walks on it not yet asked of the ground: ask them; found again when any was longer.
			local asked, open, held = false, false, false
			-- (Its time spent: what isn't asked yet waits for the next ask. The first round always asks, so each
			-- ask gets further.)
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
					-- (Being worked out when last asked, in this frame and with no work done on the ground since:
					-- still so. A route's journeys cross the same few walks dozens of times a build.)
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
				-- Time budget reached before re-solving: return the path as found so far.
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
				-- All known except walks still working: return the fastest path found so far.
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
				-- (Too far to work out from here, while a stop nearer is known to have no way to it at all: the
				-- ground has them nowhere real. No way, not one by a far town and back.)
				local first = path[1]
				if first.from == from and first.state == "far" then
					local reach = Straight(from, first.to)
					for _, at in ipairs(near) do
						local link = starts[at.index]
						if link and link.exact and not link.seconds and not link.state and Straight(from, at) < reach then return nil end
					end
				end
				-- (The walk being worked out nearest the start: what the journey waits on first. The walks to the
				-- nearest stops come before any.)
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

-- The seconds a path of links takes, and a key that says which way it is.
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

-- Walks one after another are one leg while it is no longer than REACH, straight: the stops between are only
-- places on the way. Further, each is a leg of its own, a chunk to be led along in turn (leg.chain: one of a
-- walk's chunks; leg.via: the stops a leg of several walks goes by, leg.parts: each walk's seconds).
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
				leg.wait = link.sure and nil or ride.wait
				leg.aboard = link.sure and link.seconds or ride.aboard
				leg.every = ride.wait > 0 and ride.wait * 2 or nil
			end
		end
	end
	-- (Walks one after another left as chunks: each is one of a long walk's.)
	for index = 1, journey.n do
		local leg, after = journey[index], journey[index + 1]
		if leg.by == "walk" and after and after.by == "walk" then leg.chain, after.chain = true, true end
	end
	return journey
end

-- A journey as it is now from `from` to `goal`: the same legs, each timed again (its first walk from here,
-- its last to the goal as it stands now, a ride as it is now kept); nil where it ended elsewhere (the place
-- moved: LEAD_NEAR), or one of its legs is gone, not known now, or no longer to be taken (another side's, or
-- a way left out). Then whether a walk on it is too long to work out: its seconds are the least it can take.
local function Ahead(a, b, next, opts)
	if not next and Beyond(a, b) then return Straight(a, b) / RUN, "far" end
	return Walk(a, b, opts and opts.now, opts and opts.done)
end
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
				-- (Only the walk of it whose end moved: one by stops goes by them as it did.)
				local via, parts = leg.via, leg.parts
				local count = parts and #parts or 1
				local at = index == 1 and 1 or count
				local a = at == 1 and leg.from or via[at - 1]
				local b = at == count and leg.to or via[at]
				-- (Past REACH, only the walk from here is searched, and only where it was found before. Solve.)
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

-- A path that takes a ride, against walking all the way: the walk wins unless the ride is clearly quicker.
local function Ridden(path)
	for _, link in ipairs(path) do
		if link.kind ~= "walk" then return true end
	end
	return false
end

-- The goals as a journey goes to them: a place nobody can walk to (a ledge) by the foot of the way up instead
-- (T.Sealed), the foot's place.sealed the place itself. Asking every walk into a ledge only learns, a stop at a
-- time, that none reaches it, and a walk too far to ask is counted as if it did. Then which goal each is
-- ([index] = the goal's index), or nil where none is sealed; and true where a foot was found just now.
-- look: asked of the ground, for a journey that came out too far or with no way; "idle": asked too, but no step
-- of the ground's search, for one still working (each call would step it); else only feet known already.
-- What it said is kept by the goal (linked.feet) until the ground has news. (The foot is the one nearest the
-- start it was first looked for from: a ledge's feet are near each other.)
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
			-- (Sealed, its foot not found yet: nothing kept, looked for again.)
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

-- Whoever shows the way hears how its working out goes: SHY_JOURNEY (to, journey, state) each time the walk being
-- timed or the best so far changes, and once when it is known. Told by the place it goes to, so the same news isn't
-- sent twice. (TOLD: places kept before the list starts again.)
local told, toldCount, TOLD = {}, 0, 200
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
	-- (Too far, no way, or still working: a walk into a goal may have shown it sealed. Then once more, to its foot.
	-- Not only once all is asked: the other walks of a journey to a knob kept it working for minutes, and the walk
	-- into the knob itself was counted by its straight line.)
	if far or not path or working then
		local footed, footedBack, found = Footed(from, asked, (far or not path) or "idle")
		if found then
			goals, back = footed, footedBack
			path, seconds, goal, working, far, doing, paused = Solve(from, goals, opts)
		end
	end
	-- (The search kept for the next asking grown in what is left of this one's time.)
	local growing = Tree.growing
	if growing then
		Tree.growing = nil
		if not growing.done and Grow(growing, growing.links, growing.count, Tree.till) then Tree.waiting[growing] = nil end
	end
	if not path then return nil, working and "working" or nil, working and paused or nil end
	-- Walking all the way, where that is known and the ride spares too little of it.
	if Ridden(path) then
		-- (A way by a ride with a walk on it still being worked out, or too long to work out, takes at least its
		-- seconds: the least it can be is no time to hold against a walk that is known.)
		local least = working or far
		local walked, which
		-- (Only a walk that could win is asked of the ground: one whose straight line, at a pace no walk beats,
		-- already takes too long would be a search across the continent for nothing.)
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
	-- (Which of the goals asked it reached, and the place it stands short of where that is a ledge.)
	if back and goal then
		journey.goal = back[goal]
		if goals[goal].sealed then journey.sealed = asked[back[goal]] end
	end
	-- The journey being followed, while it is about as quick.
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
		-- (The least a walk can take is no time to hold against a journey that is known.)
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

-- The journey the player follows now, as whoever leads them says (ShyQuest's lead stop): which way a ride
-- with no other sign of it goes (the tram, gone into with no door seen: Ride.lua).
local followed

function T.Follow(journey)
	followed = journey
end

function T.Following()
	return followed
end

-- Flight points learned: every one the flight master's map shows that can be flown to; and the one beside
-- the player (BESIDE yards) when that map opens (it opens only at a flight master, whose point talking to
-- them gives, whatever the map calls it) or the game says a flight path was found.
local function LearnBeside()
	local here, m = T.Here(), Made()
	for _, stop in ipairs(here and m and m.flights or {}) do
		if stop.world == here.world and Straight(stop, here) <= BESIDE then T.Learn(stop.node) end
	end
end
-- The world map is not asked: it shows every point, both sides', as found.

local events = CreateFrame("Frame")
events:RegisterEvent("TAXIMAP_OPENED")
events:RegisterEvent("UI_INFO_MESSAGE")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:SetScript("OnEvent", function(_, event, _, message)
	if event == "PLAYER_ENTERING_WORLD" then
		-- A character met at level 1 knows only what they start with: nothing is missing.
		local read = Read()
		if UnitLevel("player") == 1 and not read.born and next(Known()) == nil then
			read.born = true
			Shy:Fire("SHY_TERRAIN", "flights")
		end
		return
	end
	if event == "TAXIMAP_OPENED" then
		-- The map reads the world of the master you stand at.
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
