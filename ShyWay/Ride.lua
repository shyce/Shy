-- Shy.Way rides: the boat, zeppelin, airboat or tram the character is on, noticed as it happens, for
-- every addon; on the maps as a flight is; and timed, so the next journey takes the time it took.
--
-- The game says nothing of being aboard. Two things do: standing (not swimming) where the ground is open
-- water, as on a ship's deck at the dock; and being carried, the character's place moving much faster than
-- the character moves itself. (The game hides your own speed in a fight. Then carried means moving while you
-- stand still.) Either, near a ride's line (Data\Transit.lua's, the client's own), makes the
-- ride being taken the one that line leads to soonest: the next stop, not one past it, and never one that
-- ends here. Roads run under these lines. Away from a stop, a ride must go faster than anyone runs or rides.
-- The ride is followed along its line until it halts at its end, or the character is off it (walked
-- off, jumped, or off its line for a few seconds). Just off a ride at its end, its deck is no ride of theirs:
-- an arriving passenger stands on it as one waiting for the way back does, and only being carried off again
-- is a ride. The tram has no world map and no place the game tells: being in its own map
-- is the ride, from the door the character was last seen at (else the one the journey they follow goes
-- by: Shy.Way.Following) to the other city's.
--
-- A boat is followed a leg at a time (Shy.Way.Legs): from each stop it calls at to the next. Most go back
-- and forth between two; Southshore's calls at three. Where you get off is the stop the journey you follow
-- takes you to on it (Shy.Way.Following); with none, a boat's other end, and on a boat of three every stop
-- is yours to choose. Halted at a stop that isn't where you get off, you stay aboard: the ride goes on with
-- the next leg once the boat carries you off again, and only walking off ends it.
--
-- A ride taken from its stop to where it lands is timed (Shy.Way.Kept): from when the character came to
-- stand at its stop, the wait in it, for the journeys; and from when it set off, for the countdown aboard.
-- Untimed it is its line at a transport's speed and the wait for it (the generator's).
--
--   Shy.Way.Riding() -> ride or nil        { by, from, to (stops: to is where it lands next), goal (where you
--                                              get off, when known), boat, leg, key, since }
--   Shy.Way.RideStops() -> list or nil     the stops of the trip in order: { stop, state ("past", "here":
--                                              halted there, "next", "later"), goal (you get off there),
--                                              seconds (from now till there) }; nil off a boat
--   Shy.Way.RideNext() -> stop, seconds    the next stop, while you get off further on
--   Shy.Way.RideHalt() -> halt or nil      halted at a stop: { stop, off (it's where you get off), onward
--                                              (where staying on takes you next) }
--   Shy.Way.RideLeft() -> label, left, share, said   the countdown, as Shy.Way.Flight.Left: "Boat to
--                                              Auberdine", seconds left, the share left, the time in words
--   Shy.Way.Landing() -> place or nil      where you get off the ride (else where it lands next), or where the
--                                              flight lands; with the zone map it is
--                                              on and where on it (place.map, x, y: 0 to 1) where known
--   Shy.Way.RIDES[by] = { word, sign, color }   how each way of riding is called and drawn
--
-- Bus: SHY_RIDE (ride or nil), when a ride begins, halts at a stop, sails on and ends.

local T = Shy.Way
local Maps = Shy.Maps

local EVERY = 0.25           -- seconds between looks
local FAR = 1                -- ... and between looks NEAR yards or more from any ride's line or stop: none can begin there
local NEAR = 400
local PATCH = 200            -- yards a side of the patches the ground near rides is kept in (Near)
local HISTORY = 1.5          -- seconds of places the speed is reckoned over
local CARRIED = 5            -- yards a second faster than the character moves itself: carried
local CONFIRM = 25           -- yards carried along a line before the ride is sure (a step at a dock's end is not one)
local FROM_START = 100       -- yards from a line's start within which a ride began at its dock: its time is kept
local FASTEST = 80           -- yards a second: faster than this was no ride but a jump (a hearthstone, a portal)
local ON_LINE = 45           -- yards from a ride's line within which the character may be on it
local OFF_LINE = 80          -- yards: further than this, they are off it
local OFF_FOR = 3            -- seconds off it before the ride is over
local OFF_DECK = 40          -- yards from where a ride halts: landed and this far from it on foot, they are off
local FALLING = 1.2          -- seconds falling: jumped off (a jump on deck is shorter)
local HALTED = 1.5           -- seconds landed and not carried: halted at its end, the ride is over
local STAYED = 120           -- seconds after a ride ended at its end in which its deck is no ride of theirs
local ENDS = 60              -- yards from a line's end: a ride that ends here is not the one being taken
local BEND = 15              -- yards: the lines are smoothed in pieces no longer than this
local SEEK = 80              -- points looked over past the last one passed
local LOST = 120             -- seconds with no place (a loading screen) before a ride is given up
local DOOR = 400             -- yards from a tram door within which the last place seen is where the ride began
local ARRIVED = 300          -- yards from the far door within which, out of the tram, the ride is over
local SETTLE = 20            -- seconds after coming out of the tram in which the far door is looked for
local AT_DECK = 25           -- yards from where a boat halts within which standing on open water is its deck
local AT_DOCK = 60           -- yards from a ride's stop where the wait for it begins
local LEFT_DOCK = 250        -- yards from it beyond which that wait is over (gone off elsewhere)
local HALT = 150             -- yards from a stop where a ride may still be slow
local FASTER = 16            -- yards a second a ride must carry you anywhere else: a fast mount runs 14

-- Each way of riding: what it is called, its sign (Shy.Maps.SIGNS; an airboat is an airship, and wears the
-- zeppelin's; a portal has none), its color (Shy.Theme.TRAVEL).
local COLOR = Shy.Theme.TRAVEL
T.RIDES = {
	boat = { word = "Boat", sign = "sail", color = COLOR.boat },
	zeppelin = { word = "Zeppelin", sign = "zeppelin", color = COLOR.zeppelin },
	airboat = { word = "Airship", sign = "zeppelin", color = COLOR.airboat },
	tram = { word = "Tram", sign = "tram", color = COLOR.tram },
	portal = { word = "Portal", color = COLOR.portal },
}

local lines = {}             -- by ride: { yards, [k] = smoothed stretch k }
local trail = {}             -- recent places: { at, world, north, west }
local spare = {}             -- places let go of, filled again (a look is four a second)
local aboard                 -- the ride being taken
local trip                   -- what the maps show of it
local last                   -- where the character was last seen out of the tram: a place
local out                    -- just out of the tram: { ride, took, at }, until the far door is seen
local arrived                -- where the last ride ended at its end: { world, north, west, at }, while near it
local log = {}               -- what was noticed, last NOTES of it, for the task manager's counters
local NOTES = 60
local speed = 0              -- yards a second carried, as last looked
local near = true            -- within NEAR yards of a ride's line or stop, as last looked

local function Note(what, world, north, west, carried)
	log[#log + 1] = { GetTime(), what, world, north, west, carried }
	while #log > NOTES do table.remove(log, 1) end
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

-- Where the character really is.
local function Position()
	return Shy.Here(true)
end

-- A leg's line: each of its stretches (one for each piece it sails: a new one after every loading screen)
-- smoothed, with its world; and its yards.
local function Line(leg)
	local made = lines[leg]
	if made then return made end
	made = { yards = 0 }
	for k, stretch in ipairs(leg.line or {}) do
		local flat = {}
		for i = 2, #stretch do flat[i - 1] = stretch[i] end
		local smooth = Maps.Smooth(flat, BEND)
		if smooth then
			smooth.continent = stretch[1]
			made[k] = smooth
			made.yards = made.yards + smooth.along[smooth.n]
		end
	end
	lines[leg] = made
	return made
end

-- Yards of a ride still ahead from point `at` of stretch `k`.
local function Ahead(made, k, at)
	local stretch = made[k]
	local yards = stretch.along[stretch.n] - stretch.along[at]
	for later = k + 1, #made do yards = yards + made[later].along[made[later].n] end
	return yards
end

-- The places looked at so far let go of.
local function Forget()
	for i = #trail, 1, -1 do
		spare[#spare + 1], trail[i] = trail[i], nil
	end
end

-- Yards a second the character has been carried over the last few looks, with which way (north, west).
local function Carried(now, world, north, west)
	local entry = spare[#spare] or {}
	spare[#spare] = nil
	entry[1], entry[2], entry[3], entry[4] = now, world, north, west
	trail[#trail + 1] = entry
	while trail[1] and (now - trail[1][1] > HISTORY or trail[1][2] ~= world) do spare[#spare + 1] = table.remove(trail, 1) end
	local first = trail[1]
	if not first or now - first[1] < 0.5 then return 0, 0, 0 end
	local dn, dw = north - first[3], west - first[4]
	local speed = math.sqrt(dn * dn + dw * dw) / (now - first[1])
	-- (Faster than anything sails or flies: a hearthstone, a portal. Reckoned afresh from here.)
	if speed > FASTEST then
		trail[#trail] = nil
		Forget()
		trail[1] = entry
		return 0, 0, 0
	end
	local own = GetUnitSpeed("player")
	if issecretvalue(own) then
		-- (Hidden in a fight. While they move themselves we can't tell what carries them.)
		if IsPlayerMoving() then return 0, dn, dw end
		own = 0
	end
	return speed - (own or 0), dn, dw
end

-- The speed a ride must carry you at here. CARRIED near any ride's stop, FASTER anywhere else.
local function Pace(world, north, west)
	for _, other in ipairs(T.Rides()) do
		local from, to = other.from, other.to
		if from and from.world == world and (from.north - north) ^ 2 + (from.west - west) ^ 2 <= HALT * HALT then return CARRIED end
		if to and to.world == world and (to.north - north) ^ 2 + (to.west - west) ^ 2 <= HALT * HALT then return CARRIED end
	end
	return FASTER
end

local function Told()
	if trip then
		local look = aboard and T.RIDES[aboard.by] or T.RIDES.boat
		trip:Look(look.sign or "flight", look.color, look.word)
		trip:Update()
	end
	Shy:Fire("SHY_RIDE", aboard)
end

-- Riding, kept for the character so a reload in the tram still knows which ride it is.
local function Saved()
	local saved = T.Saved()
	saved.riding = saved.riding or {}
	return saved.riding
end

-- When the character came to stand at each stop a ride leaves from (AT_DOCK yards), while they stay by it
-- (LEFT_DOCK): the wait for a ride counts from there.
local docked = {}

local function Docks(now, world, north, west)
	for _, ride in ipairs(T.Rides()) do
		local stop = ride.from
		if ride.line and stop.world == world then
			local yards = math.sqrt((stop.north - north) ^ 2 + (stop.west - west) ^ 2)
			if yards <= AT_DOCK then
				docked[stop] = docked[stop] or now
			elseif yards > LEFT_DOCK then
				docked[stop] = nil
			end
		end
	end
end

-- Where you get off a boat: the stop the journey you follow takes you to on it, from the stop it left or the
-- one ahead (the journey is asked from there while aboard). nil when no journey says, or it goes elsewhere.
local function Goal(boat, from, to)
	local journey = T.Following and T.Following()
	if not (boat and journey) then return nil end
	for index = 1, journey.n or 0 do
		local leg = journey[index]
		if leg.by ~= "walk" then
			if leg.from ~= from and leg.from ~= to then return nil end
			for _, call in ipairs(boat.calls) do
				if call.stop == leg.to then return leg.to end
			end
			return nil
		end
	end
	return nil
end

-- Whether you stay aboard at the stop the boat comes to: it isn't where you get off. With no stop known for
-- that, a boat of three stops leaves it to you; one of two takes you to its other end.
local function Stays(a)
	local boat = a.boat
	if not boat then return false end
	if a.goal then return a.goal ~= a.to end
	return #boat.calls > 2
end

-- Seconds aboard a leg: its ride's as timed, else its line at a transport's speed.
local function LegSeconds(leg)
	if leg.ride then
		local seconds = T.RideSeconds(leg.ride, true)
		if seconds then return seconds end
	end
	return leg.aboard or 0
end

-- Standing on a deck at the dock the ride is sure. Carried, it is sure once the character has gone CONFIRM
-- yards along its line (Follow): a step or a stumble at a dock's end is no ride, and no one is told of it.
local function Start(leg, k, at, now, sailing, world, north, west, carried)
	local made = Line(leg)
	aboard = { by = leg.by, from = leg.from, to = leg.to, key = leg.ride and leg.ride.key or leg.key, ride = leg.ride,
		leg = leg, boat = leg.boat, line = made, boarded = leg.from, passed = { leg.from },
		k = k, at = at, since = now, seen = now, sailed = sailing and now or nil, docked = docked[leg.from] or now,
		sure = not sailing, began = at, beganOn = k, fromStart = k == 1 and made[1] ~= nil and made[1].along[at] <= FROM_START }
	aboard.goal = Goal(leg.boat, leg.from, leg.to)
	Note(("start %s, stretch %d point %d, %s%s"):format(aboard.key or "?", k, at, sailing and "carried" or "decked",
		aboard.sure and "" or " (not sure yet)"), world, north, west, carried)
	if aboard.sure then Told() end
end

-- The ride on the boat from where you boarded to where it lands now (the leg's own, for one leg).
local function Through(a)
	if #a.passed <= 1 then return a.ride end
	for _, ride in ipairs(T.Rides()) do
		if ride.boat == a.boat and ride.from == a.boarded and ride.to == a.to then return ride end
	end
	return nil
end

local function End(now, why, world, north, west, carried)
	-- Ridden from its dock to its end and off: how long that took is kept, from the dock with the wait, and
	-- aboard. (Never from a ride joined short of its end: that time would be no ride's.)
	local made = aboard.line
	local ride = Through(aboard)
	if ride and aboard.sure and aboard.sailed and aboard.fromStart and made and aboard.k == #made and Ahead(made, aboard.k, aboard.at) <= ENDS then
		local landed = aboard.landed or now
		T.Kept(ride, landed - aboard.docked)
		T.Kept(ride, landed - aboard.sailed, true)
	end
	Note(("end %s: %s"):format(aboard.key or "?", why or "?"), world, north, west, carried)
	-- (Ended at its end: where it halts is no ride's to begin from until it carries them off. STAYED.)
	local last = made and made[#made]
	if aboard.sure and last and aboard.k == #made and aboard.at and Ahead(made, aboard.k, aboard.at) <= ENDS then
		arrived = { world = last.continent, north = last.north[last.n], west = last.west[last.n], at = now }
	end
	docked[aboard.from] = nil
	local told = aboard.sure
	aboard = nil
	if told then Told() end
end

-- Which leg's line the character at (north, west) on `world` is on: the one that leads to its end soonest
-- from there, of those that don't end here (and, carried, of those that run the way they go). Standing
-- on open water (decked), only a boat's, and only within a ship's length of where it halts (its line's
-- first point: its stop is on the pier): a pier's end stands over water too, and no one stands on open
-- water under a zeppelin.
local function Halted(leg, world, north, west)
	local halt = leg.line and leg.line[1]
	return halt ~= nil and halt[1] == world and math.sqrt((halt[2] - north) ^ 2 + (halt[3] - west) ^ 2) <= AT_DECK
end
-- Whether a boat halts here (Halted), for one of its legs with a line.
local function AtHalt(world, north, west)
	for _, ride in ipairs(T.Legs()) do
		if ride.line and ride.by == "boat" and Halted(ride, world, north, west) then return true end
	end
	return false
end
local function Which(world, north, west, dn, dw, decked)
	local best, bestK, bestAt, bestYards
	for _, ride in ipairs(T.Legs()) do
		local deck = not decked or (ride.by == "boat" and Halted(ride, world, north, west))
		if ride.line and deck then
			local made = Line(ride)
			for k, stretch in ipairs(made) do
				if stretch.continent == world then
					local at, away = Maps.Nearest(stretch, north, west)
					if away <= ON_LINE then
						local yards = Ahead(made, k, at)
						local nextAt = math.min(at + 1, stretch.n)
						local along = (stretch.north[nextAt] - stretch.north[at]) * dn + (stretch.west[nextAt] - stretch.west[at]) * dw
						if yards > ENDS and along >= 0 and (not bestYards or yards < bestYards) then
							best, bestK, bestAt, bestYards = ride, k, at, yards
						end
					end
				end
			end
		end
	end
	return best, bestK, bestAt
end

-- Whether a place is within NEAR yards of a ride's line or stop (a ride begins nowhere else): by patches of
-- PATCH yards, marked once for the rides there are, each patch a line or a stop is in with those round it.
local patches, patchesFor = {}, nil
local function Patch(world, north, west)
	return world * 2 ^ 40 + (math.floor(north / PATCH) + 2 ^ 19) * 2 ^ 20 + math.floor(west / PATCH) + 2 ^ 19
end
local function Near(world, north, west)
	local rides, legs = T.Rides(), T.Legs()
	if patchesFor ~= legs then
		patchesFor = legs
		wipe(patches)
		local round, prev = math.ceil(NEAR / PATCH), nil
		local function Mark(on, n, w)
			local here = Patch(on, n, w)
			if here == prev then return end
			prev = here
			for dr = -round, round do
				for dc = -round, round do patches[here + dr * 2 ^ 20 + dc] = true end
			end
		end
		for _, ride in ipairs(rides) do
			for _, stop in ipairs({ ride.from, ride.to }) do
				if stop and stop.world then Mark(stop.world, stop.north, stop.west) end
			end
		end
		-- (Along each leg's points as they are, a mark at most half a patch apart: smoothing every line of the
		-- world just to mark the ground near them cost most of a first look.)
		local step = PATCH / 2
		for _, leg in ipairs(legs) do
			for _, stretch in ipairs(leg.line or {}) do
				local on = stretch[1]
				for i = 2, #stretch - 1, 2 do
					local n, w = stretch[i], stretch[i + 1]
					if i > 2 then
						local pn, pw = stretch[i - 2], stretch[i - 1]
						local pieces = math.ceil(math.sqrt((n - pn) ^ 2 + (w - pw) ^ 2) / step)
						for p = 1, pieces - 1 do Mark(on, pn + (n - pn) * p / pieces, pw + (w - pw) * p / pieces) end
					end
					Mark(on, n, w)
				end
			end
		end
	end
	return patches[Patch(world, north, west)] == true
end

-- Carried on from a stop you stay aboard at: the boat's next leg, the same ride.
local function Onward(now, world, north, west, carried)
	local leg = aboard.leg
	local boat = leg.boat
	local onward = boat and boat.legs and boat.legs[leg.call % #boat.calls + 1]
	if not onward then return End(now, "landed and carried on", world, north, west, carried) end
	aboard.passed[#aboard.passed + 1] = onward.from
	aboard.leg, aboard.from, aboard.to, aboard.ride = onward, onward.from, onward.to, onward.ride
	aboard.key = onward.ride and onward.ride.key or onward.key
	aboard.line = Line(onward)
	aboard.k, aboard.at, aboard.landed, aboard.halted, aboard.stood, aboard.off = 1, nil, nil, nil, nil, nil
	Note(("on to %s"):format(aboard.key or "?"), world, north, west, carried)
	Told()
end

-- Following the ride being taken: onto its stretch on this world, onward along it.
local function Follow(now, world, north, west, carried)
	local made = aboard.line
	-- (Through a loading screen onto another world: onto the line's stretch there, from wherever on it.)
	if made[aboard.k].continent ~= world then
		for k = aboard.k + 1, #made do
			if made[k].continent == world then
				aboard.k, aboard.at = k, nil
				Note(("onto stretch %d"):format(k), world, north, west, carried)
				Told()
				break
			end
		end
	end
	local stretch = made[aboard.k]
	local away = math.huge
	if stretch.continent == world then
		local from = aboard.at or 1
		aboard.at, away = Maps.Nearest(stretch, north, west, from, aboard.at and math.min(stretch.n, from + SEEK) or stretch.n)
		-- (Through a loading screen that stays on this world, where a line jumps within it, as the zeppelin
		-- between Grom'gol and the Undercity does: onto its next stretch, from wherever on it.)
		local later = away > OFF_LINE and made[aboard.k + 1]
		if later and later.continent == world then
			local at, far = Maps.Nearest(later, north, west)
			if far <= OFF_LINE then
				aboard.k, aboard.at, away, stretch = aboard.k + 1, at, far, later
				Note(("onto stretch %d"):format(aboard.k), world, north, west, carried)
				Told()
			end
		end
	end
	if away > OFF_LINE then
		if not aboard.off then
			aboard.off = now
			Note(("off the line, %.0f yards"):format(away == math.huge and -1 or away), world, north, west, carried)
		end
		if now - aboard.off >= OFF_FOR then End(now, "off the line for " .. OFF_FOR .. " s", world, north, west, carried) end
		return
	end
	aboard.off = nil
	if not aboard.sure then
		-- (Noticed carried: a ride once carried CONFIRM yards along its line; a step at a dock's end is dropped.)
		if carried < Pace(world, north, west) then return End(now, "not carried on: no ride", world, north, west, carried) end
		local gone = aboard.k > aboard.beganOn and math.huge or stretch.along[aboard.at] - stretch.along[aboard.began]
		if gone < CONFIRM then return end
		aboard.sure = true
		Note(("sure: carried %.0f yards along"):format(gone == math.huge and 0 or gone), world, north, west, carried)
		Told()
	end
	-- (Where you get off, once the journey you follow says: asked again until it does.)
	if aboard.boat and not aboard.goal then
		aboard.goal = Goal(aboard.boat, aboard.from, aboard.to)
		if aboard.goal then Told() end
	end
	-- (Landed, stood still there and carried off again, still aboard: at a stop you stay aboard at, the boat's
	-- next leg; else that is the next ride, looked for afresh once it has carried them away from where this one
	-- halts. Carried on before it stood still is the boat coming in to its halt.)
	if aboard.landed and aboard.stood and carried >= CARRIED then
		if Stays(aboard) then return Onward(now, world, north, west, carried) end
		return End(now, "landed and carried on", world, north, west, carried)
	end
	if carried >= CARRIED and not aboard.sailed then
		aboard.sailed = now
		Note("set off", world, north, west, carried)
		Told()
	end
	-- (At its end: landed. Halted there, or walked off it onto the pier or the tower, the ride is over: HALTED
	-- seconds not carried, or OFF_DECK yards from where it halts, moving on their own. At a stop you stay
	-- aboard at, only walking off ends it.)
	if aboard.k == #made and Ahead(made, aboard.k, aboard.at) <= ENDS and not aboard.landed then
		aboard.landed = now
		Note("landed", world, north, west, carried)
		Told()
	end
	if aboard.landed and carried < CARRIED and stretch.continent == world then
		local far = math.sqrt((stretch.north[stretch.n] - north) ^ 2 + (stretch.west[stretch.n] - west) ^ 2)
		if far > OFF_DECK then return End(now, ("walked off, %.0f yards from the halt"):format(far), world, north, west, carried) end
		aboard.halted, aboard.stood = aboard.halted or now, true
		if not Stays(aboard) and now - aboard.halted >= HALTED then End(now, ("halted at its end for %.1f s"):format(HALTED), world, north, west, carried) end
	elseif aboard.halted then
		aboard.halted = nil
	end
end

-- The tram -------------------------------------------------------------------------------------------

local function InTram()
	local tram = T.data.transit and T.data.transit.tram
	if not tram then return false end
	local id = select(8, GetInstanceInfo())
	if id == nil or issecretvalue(id) then return false end
	return id == tram.map
end

-- The tram ride by its key, or the one from the door nearest a place (within DOOR yards).
local function TramRide(key, place)
	local best, least
	for _, ride in ipairs(T.Rides()) do
		if ride.by == "tram" then
			if key and ride.key == key then return ride end
			if place and ride.from.world == place.world then
				local yards = math.sqrt((ride.from.north - place.north) ^ 2 + (ride.from.west - place.west) ^ 2)
				if yards <= DOOR and (not least or yards < least) then best, least = ride, yards end
			end
		end
	end
	return best
end

-- The tram ride on the journey the player follows (T.Following), if any.
local function Followed()
	local journey = T.Following()
	for index = 1, journey and journey.n or 0 do
		if journey[index].by == "tram" then return TramRide(journey[index].ride) end
	end
end

local function Board()
	local who = UnitGUID("player") or "?"
	local saved = Saved()[who]
	local ride, entered
	if type(saved) == "table" and saved.key and type(saved.at) == "number" then ride, entered = TramRide(saved.key), saved.at end
	if not ride then
		ride = TramRide(nil, last) or Followed()
		entered = time()
	end
	Saved()[who] = { key = ride and ride.key, at = entered }
	-- (GetTime runs smoothly; time() outlives a reload.)
	aboard = { by = "tram", ride = ride, key = ride and ride.key, from = ride and ride.from, to = ride and ride.to,
		since = GetTime() - (time() - entered), tram = true, sure = true }
	Told()
end

local function Alight()
	if aboard.ride then out = { ride = aboard.ride, took = GetTime() - aboard.since, at = GetTime() } end
	aboard = nil
	Saved()[UnitGUID("player") or "?"] = nil
	Told()
end

-- Out of the tram at the far door: how long it took is kept.
local function Arrived(world, north, west)
	if not out then return end
	local door = out.ride.to
	if world == door.world and math.sqrt((north - door.north) ^ 2 + (west - door.west) ^ 2) <= ARRIVED then
		T.Kept(out.ride, out.took)
		out = nil
	elseif GetTime() - out.at > SETTLE then
		out = nil
	end
end

-- Looking ---------------------------------------------------------------------------------------------

local function Watch()
	local now = GetTime()
	if InTram() then
		if not aboard then Board() end
		return
	end
	if aboard and aboard.tram then Alight() end
	if UnitOnTaxi("player") or UnitIsDeadOrGhost("player") then
		Forget()
		if aboard then End(now, UnitOnTaxi("player") and "on a flight" or "dead") end
		return
	end
	local world, north, west = Position()
	if not world then
		-- (The loading screen of a ride onto another world, or anywhere the game won't say where the
		-- character is: the ride goes on, and is followed again where the game says.)
		Forget()
		if aboard and not aboard.lost then
			aboard.lost = true
			Note("nowhere: no place from the game")
		end
		if aboard and now - (aboard.seen or now) > LOST then End(now, "nowhere for " .. LOST .. " s") end
		return
	end
	last = last or {}
	last.world, last.north, last.west = world, north, west
	Arrived(world, north, west)
	-- (Far from every ride: none begins here, and none was waited for.)
	near = aboard ~= nil or Near(world, north, west)
	if not near then
		Forget()
		wipe(docked)
		return
	end
	if not aboard then Docks(now, world, north, west) end
	if aboard then
		if aboard.lost then Note("a place again", world, north, west) end
		aboard.seen, aboard.lost = now, nil
	end
	local carried, dn, dw = Carried(now, world, north, west)
	speed = carried
	if aboard then
		-- (Over the side: no one swims on a deck. Falling longer than a jump on deck lasts: jumped off.)
		if IsSwimming() then return End(now, "swimming", world, north, west, carried) end
		if IsFalling() then
			aboard.fell = aboard.fell or now
			if now - aboard.fell >= FALLING then return End(now, "falling", world, north, west, carried) end
		else
			aboard.fell = nil
		end
		return Follow(now, world, north, west, carried)
	end
	-- (Just off a ride at its end and still by where it halts: the deck they stand on, and the boat it is, are no
	-- ride of theirs until it carries them off. Gone off on foot, or long after, it is a dock like any other.)
	if arrived then
		local yards = arrived.world == world and math.sqrt((arrived.north - north) ^ 2 + (arrived.west - west) ^ 2) or math.huge
		if yards > LEFT_DOCK or now - arrived.at > STAYED then
			arrived = nil
		elseif yards <= HALT then
			return
		end
	end
	-- (A jump or a fall carries no one aboard: off a tower's edge or a pier's end is not a ride. Nor does the sea:
	-- gone over the side, the speed the boat carried them at a moment ago is no ride of theirs.)
	if IsFalling() or IsSwimming() then return end
	local moving = carried >= CARRIED
	-- (Standing on a deck counts only where a boat halts: the ground is read for water there alone. Read anywhere
	-- near a ride, it was a city's floors unpacked again to answer no.)
	local decked = not moving and not IsSwimming() and AtHalt(world, north, west) and T.Water(world, north, west) == true
	if not moving and not decked then return end
	local ride, k, at = Which(world, north, west, moving and dn or 0, moving and dw or 0, decked)
	if ride and (decked or carried >= Pace(world, north, west)) then Start(ride, k, at, now, moving, world, north, west, carried) end
end

function T.Riding()
	if aboard and aboard.sure then return aboard end
	return nil
end

-- The ride being taken and what was noticed lately, as the task manager's counters under this addon.
local function Ago(now, at)
	return at and ("%.0f s ago"):format(now - at) or "no"
end
if Shy.Counters then Shy.Counters("Rides", function(row)
	local now = GetTime()
	local world, north, west = Position()
	row("Where", ("%s, %s on world %s"):format(north and ("%.0f"):format(north) or "?", west and ("%.0f"):format(west) or "?", tostring(world)))
	row("Carried, yards a second", speed)
	row("Swimming", IsSwimming() and "yes" or "no")
	row("Falling", IsFalling() and "yes" or "no")
	row("On a flight", UnitOnTaxi("player") and "yes" or "no")
	if aboard then
		local made = aboard.line
		local stretch = made and made[aboard.k]
		row("Aboard", ("%s (%s to %s)"):format(aboard.key or "?", aboard.by, aboard.to and aboard.to.name or "?"))
		row("Stretch", ("%s of %s on world %s"):format(tostring(aboard.k), tostring(made and #made), tostring(stretch and stretch.continent)))
		row("Point", ("%s of %s, %.0f yards ahead"):format(tostring(aboard.at), tostring(stretch and stretch.n),
			made and stretch and Ahead(made, aboard.k, aboard.at or 1) or 0))
		row("Since", ("%.0f s; set off %s; landed %s; off the line %s; docked %.0f s before"):format(now - aboard.since,
			Ago(now, aboard.sailed), Ago(now, aboard.landed), Ago(now, aboard.off), aboard.since - (aboard.docked or aboard.since)))
		local label, left, share, said = T.RideLeft()
		row("Countdown", ("%s, %.0f s left, share %.2f, \"%s\""):format(tostring(label), left or 0, share or 0, tostring(said)))
	else
		row("Aboard", "nothing")
	end
	for i = #log, 1, -1 do
		local note = log[i]
		row(("%.1f s ago"):format(now - note[1]), ("%s  %s %s %s  %s"):format(note[2], tostring(note[3]),
			note[4] and ("%.0f"):format(note[4]) or "-", note[5] and ("%.0f"):format(note[5]) or "-",
			note[6] and ("%.1f"):format(note[6]) or "-"))
	end
end) end

function T.RideLeft()
	if not aboard or not aboard.sure then return nil end
	if aboard.tram and not aboard.ride then
		-- (Into the tram with nothing to say where from: how long so far.)
		return "Deeprun Tram", 0, 0, Clock(GetTime() - aboard.since) .. " so far"
	end
	local look = T.RIDES[aboard.by] or T.RIDES.boat
	local label = look.word .. " to " .. (aboard.to.name or "")
	local sure
	if aboard.tram then
		local whole
		whole, sure = T.RideSeconds(aboard.ride)
		local left = whole - (GetTime() - aboard.since)
		-- Past its time the tram has come in: nothing is left to count, and standing on the platform (or
		-- at someone down there) says nothing of a ride at all.
		if left <= 1 then return nil end
		return label, left, math.min(1, left / whole), (sure and "" or "about ") .. Clock(left)
	end
	-- (A boat's: the time aboard, the wait gone once it sets off. Landed where you get off, it stays landed.
	-- Counted to where you get off; with that not known, to where it lands next.)
	local stops = T.RideStops()
	if not stops then return label, 0, 0, "aboard" end
	local goal
	for _, entry in ipairs(stops) do
		if entry.goal then goal = entry end
		if not goal and entry.state ~= "past" then goal = entry end
	end
	label = look.word .. " to " .. (goal.stop.name or "")
	if aboard.landed and not Stays(aboard) then return label, 0, 0, "landed" end
	local left = goal.seconds or 0
	-- (Halted at a stop with nowhere known to get off: it's yours to choose, and there's nothing to count.)
	if aboard.landed and goal.state == "here" then return label, 0, 0, "at the dock" end
	aboard.span = math.max(aboard.span or 0, left)
	-- (At the dock it holds still: the time is the whole ride until it sets off.)
	if left <= 1 then return label, 0, 0, "landing" end
	local timed = aboard.ride ~= nil and select(2, T.RideSeconds(aboard.ride, true)) == true
	sure = timed and goal.state ~= "later"
	return label, left, math.min(1, left / aboard.span), (sure and "" or "about ") .. Clock(left)
end

-- The stops of the trip: those passed, then from where it lands next on round the boat to where you get off
-- (with none known, a boat of three's every stop before where you boarded), each with its seconds from now.
-- (Asked many times a second: the list and its rows are kept and filled again.)
local trip_, rows_ = {}, {}
local function Put(stop, state, seconds, goal)
	local n = #trip_ + 1
	local entry = rows_[n] or {}
	rows_[n] = entry
	entry.stop, entry.state, entry.seconds, entry.goal = stop, state, seconds, goal or false
	trip_[n] = entry
end
function T.RideStops()
	local a = aboard
	if not (a and a.sure and a.leg and a.line) then return nil end
	local leg, made = a.leg, a.line
	local whole = LegSeconds(leg)
	local seconds = whole
	if a.landed then
		seconds = 0
	elseif made.yards > 0 then
		seconds = Ahead(made, a.k, a.at or 1) * whole / made.yards
	end
	wipe(trip_)
	for _, stop in ipairs(a.passed) do Put(stop, "past") end
	local stays = Stays(a)
	Put(a.to, a.landed and "here" or "next", seconds, not stays)
	local boat = leg.boat
	if boat and stays then
		local count, n = #boat.calls, leg.call
		local spent = a.landed and (GetTime() - a.landed) or 0
		for _ = 1, count - 1 do
			n = n % count + 1
			local onward = boat.legs[n]
			if not a.goal and onward.to == a.boarded then break end
			seconds = seconds + math.max(0, (boat.calls[n].halted or 0) - spent) + LegSeconds(onward)
			spent = 0
			Put(onward.to, "later", seconds, onward.to == a.goal)
			if onward.to == a.goal then break end
		end
	end
	return trip_
end

-- The next stop, while you get off further on.
function T.RideNext()
	local stops = T.RideStops()
	if not stops then return nil end
	for i, entry in ipairs(stops) do
		if entry.state ~= "past" then
			if entry.goal or i == #stops then return nil end
			return entry.stop, entry.seconds
		end
	end
	return nil
end

-- Halted at a stop: whether you get off there, else where staying on takes you next (and whether that is
-- where you get off).
local halt_ = {}
function T.RideHalt()
	local a = aboard
	if not (a and a.sure and a.landed and a.to and a.leg) then return nil end
	halt_.stop, halt_.off, halt_.onward, halt_.goal = a.to, not Stays(a), nil, nil
	if not halt_.off then
		local boat = a.leg.boat
		local onward = boat.legs[a.leg.call % #boat.calls + 1]
		halt_.onward = a.goal or (onward and onward.to)
		halt_.goal = a.goal
	end
	return halt_
end

-- Where a flight lands, on a zone map: the continent's map up from the player's own, and on it the zone the
-- place is in. Worked out once a landing.
local landed = {}

local function FlightLanding()
	local world, north, west = T.Flight.Landing()
	if not world then return nil end
	local key = world .. ":" .. north .. ":" .. west
	if landed.key == key then return landed.place end
	landed.key, landed.place = key, T.Place(world, north, west)
	local map = C_Map.GetBestMapForUnit("player")
	local info = map and C_Map.GetMapInfo(map)
	while info and info.mapType ~= Enum.UIMapType.Continent and info.parentMapID and info.parentMapID > 0 do
		info = C_Map.GetMapInfo(info.parentMapID)
	end
	if info and info.mapType == Enum.UIMapType.Continent then
		local vector = CreateVector2D(north, west)
		local _, spot = C_Map.GetMapPosFromWorldPos(world, vector, info.mapID)
		local zone = spot and C_Map.GetMapInfoAtPosition(info.mapID, spot:GetXY())
		local zoneMap = zone and zone.mapID or info.mapID
		local _, there = C_Map.GetMapPosFromWorldPos(world, vector, zoneMap)
		if there then landed.place.map, landed.place.x, landed.place.y = zoneMap, there:GetXY() end
	end
	return landed.place
end

function T.Landing()
	if aboard and aboard.sure then return aboard.goal or aboard.to end
	if UnitOnTaxi("player") then return FlightLanding() end
	return nil
end

-- What the maps show: the stretch on the character's world, from where they are on it to where it ends.
-- (Asked every frame, from where they were last seen on it: never a point passed since the last look.)
local function TripLine(world, north, west)
	if not aboard or not aboard.sure or not aboard.line then return nil end
	local stretch = aboard.line[aboard.k]
	if not stretch or stretch.continent ~= world then return nil end
	local from = aboard.at or 1
	local at = Maps.Nearest(stretch, north, west, from, aboard.at and math.min(stretch.n, from + SEEK) or stretch.n)
	return stretch, math.min(at + 1, stretch.n), stretch.n
end

-- The stops of a trip past one, for the hover on its mark: those passed ticked, where it halts now or lands
-- next lit, then the rest with their times; where you get off said under it.
local function TripRows()
	local stops = T.RideStops()
	if not stops or #stops < 3 then return nil end
	local rows = {}
	for _, entry in ipairs(stops) do
		local row = { glyph = "go", text = entry.stop.name, name = true }
		if entry.state == "past" then
			row.glyph, row.done = "check", true
		elseif entry.state == "here" then
			row.lit, row.right = true, "Here"
		else
			row.lit = entry.state == "next"
			row.right = entry.seconds and Clock(entry.seconds) or nil
		end
		rows[#rows + 1] = row
		if entry.goal and entry.state ~= "past" then rows[#rows + 1] = { text = "You get off here", quiet = true, indent = 1 } end
	end
	return rows
end

Shy:On("SHY_LOGIN", function()
	if Maps and Maps.Trip then
		local look = T.RIDES.boat
		trip = Maps.Trip({ color = look.color, sign = look.sign, strip = look.word, Line = TripLine, Left = T.RideLeft,
			To = function()
				local to = aboard and (aboard.goal or aboard.to)
				return to and to.name
			end, Rows = TripRows, aboard = true })
	end
	-- The game tells no move of a place, so the character is looked at: every EVERY seconds aboard, in the
	-- tram or within NEAR yards of a ride's line or stop, where a ride can begin; else every FAR seconds. Only
	-- while you move or are carried (ShyCore's motion), aboard, or just off a ride: standing still, no ride
	-- begins. Once more as you stop.
	local events = CreateFrame("Frame")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	local due, ticker = 0, nil
	local function Look()
		local ok, err = pcall(Watch)
		if not ok then geterrorhandler()(err) end
		due = (aboard or out or near) and 0 or GetTime() + FAR
	end
	-- (On a flight no ride begins: it rests from take-off to landing, SHY_FLIGHT.)
	local function Watching()
		if aboard == nil and UnitOnTaxi("player") then return false end
		return not Shy.Moving or Shy.Moving() or aboard ~= nil or out ~= nil or arrived ~= nil
	end
	local Tick = Shy.Clocked("ride: a look", function()
		if GetTime() >= due then Look() end
		if ticker and not Watching() then
			ticker:Cancel()
			ticker = nil
		end
	end)
	local function Wake()
		if not ticker and Watching() then ticker = C_Timer.NewTicker(EVERY, Tick) end
	end
	events:SetScript("OnEvent", function()
		Look()
		Wake()
	end)
	Shy:On("SHY_MOVING", function(moving)
		if not moving then Look() end
		Wake()
	end)
	Shy:On("SHY_FLIGHT", Wake)
	Wake()
end)
