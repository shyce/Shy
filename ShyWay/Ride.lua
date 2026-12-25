-- Detects the boat, zeppelin, airboat or tram you're on, follows it, and times it.
--
-- The game doesn't tell us. You're on a ride when you're near its line (Data\Transit.lua) and either:
--   - carried: moving much faster than your own speed. In combat your speed is secret, so it only counts while
--     you aren't moving yourself.
--   - on a deck: standing on open water where a boat stops
-- The tram has a map to itself without positions. Being on that map is the ride.
--
-- "Leg" is a boat's trip from one stop to the next. Most boats have two stops, Southshore's has three. If you're
-- following a journey (Shy.Way.Following), you get off where it says, and the ride continues through the stops
-- before that. A leg's line is in "stretches", one for each part between loading screens.
--
-- Finished rides are saved (Shy.Way.Kept) twice: with the wait at the dock, for planning, and without it, for the
-- countdown.
--
--   Shy.Way.Riding() -> ride or nil        { by, from, to (the next stop), goal (where you get off, if known),
--                                          boat, leg, key, since }
--   Shy.Way.RideStops() -> list or nil     the trip's stops in order, nil for the tram. The list is reused:
--                                          { stop, state ("past", "here", "next" or "later"),
--                                          goal (you get off there), seconds (from now) }
--   Shy.Way.RideNext() -> stop, seconds    the next stop, only if you get off after it
--   Shy.Way.RideHalt() -> halt or nil      when stopped: { stop, off (you get off here), onward (where the boat
--                                          takes you if you stay), goal }. Reused.
--   Shy.Way.RideLeft() -> label, left, share, said   the same as Shy.Way.Flight.Left
--   Shy.Way.Landing() -> place or nil      where your ride or flight takes you. For flights, place.map, x and y are
--                                          its spot on the zone map, if known.
--   Shy.Way.RIDES[by] = { word, sign, color }
--
-- Event: SHY_RIDE (ride or nil) when a ride starts, stops, leaves again or ends.

local T = Shy.Way
local Maps = Shy.Maps

-- Distances are in yards, speeds in yards a second, times in seconds.
local EVERY = 0.25           -- between checks near a ride
local FAR = 1                -- between checks anywhere else
local NEAR = 400             -- from a ride's line or stop. No ride can start further away.
local PATCH = 200            -- grid size for Near
local HISTORY = 1.5          -- speed is measured over this long
local CARRIED = 5            -- this much faster than your own speed counts as carried
local CONFIRM = 25           -- how far you must be carried before it counts. Stumbling at a dock's edge isn't a ride.
local FROM_START = 100       -- only a ride joined this close to its start is timed
local FASTEST = 80           -- anything faster is a teleport
local ON_LINE = 45           -- close enough to a line to start a ride
local OFF_LINE = 80          -- far enough from it to have left
local OFF_FOR = 3            -- off the line this long ends the ride
local OFF_DECK = 40          -- this far from where it stopped means you walked off
local FALLING = 1.2          -- falling this long means you jumped off. A jump on deck is shorter.
local HALTED = 1.5           -- stopped at its end this long ends the ride
local STAYED = 120           -- how long a ride's deck is ignored after it ends
local ENDS = 60              -- this close to a line's end counts as arrived
local BEND = 15              -- the lines are smoothed into pieces of at most this
local SEEK = 80              -- how many points ahead to search for your position
local LOST = 120             -- without a position this long (a loading screen) ends the ride
local DOOR = 400             -- how close to a tram door you must have been to have used it
local ARRIVED = 300          -- how close to the other door you must come out
local SETTLE = 20            -- how long to wait for your position after the tram
local AT_DECK = 25           -- from where a boat stops, for standing on water to mean its deck
local AT_DOCK = 60           -- waiting starts this close to a stop
local LEFT_DOCK = 250        -- and is over this far away
local HALT = 150             -- rides may be slow this close to a stop
local FASTER = 16            -- what a ride must do anywhere else. Fast mounts run 14, and roads pass under the lines.

local COLOR = Shy.Theme.TRAVEL
T.RIDES = {
	boat = { word = "Boat", sign = "sail", color = COLOR.boat },
	zeppelin = { word = "Zeppelin", sign = "zeppelin", color = COLOR.zeppelin },
	airboat = { word = "Airship", sign = "zeppelin", color = COLOR.airboat },
	tram = { word = "Tram", sign = "tram", color = COLOR.tram },
	portal = { word = "Portal", color = COLOR.portal },
}

local lines = {}             -- leg -> { yards, [k] = smoothed stretch k }
local trail = {}             -- your recent positions: { time, world, north, west }
local spare = {}             -- used position tables, for reuse
-- The current ride. Besides what Riding() documents:
--   line, k, at      Line(leg), the stretch you're on and your point on it (nil until found)
--   sure             false until carried CONFIRM yards. Other addons don't see it before that.
--   sailed, landed   when it left the dock, and when it arrived
--   halted           when it stopped moving after arriving, nil if it's moving again
--   stood            true once it has stopped there
--   boarded, passed  where you got on, and every stop left since (that one included)
--   docked           when you started waiting for it
--   off, lost, fell  off its line since, no position, falling since
local aboard
local trip                   -- its line on the maps (Shy.Maps.Trip)
local last                   -- your last position outside the tram
local out                    -- set on leaving the tram, until you're seen at the other door: { ride, took, at }
local arrived                -- where and when the last ride ended: { world, north, west, at }
local log = {}               -- the last NOTES events, for the task manager
local NOTES = 60
local speed = 0              -- how fast you were carried at the last check
local near = true            -- whether you were within NEAR of a ride

local function Note(what, world, north, west, carried)
	log[#log + 1] = { GetTime(), what, world, north, west, carried }
	while #log > NOTES do table.remove(log, 1) end
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

local function Position()
	return Shy.Here(true)
end

-- Smooths a leg's line. Cached.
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

-- Yards left from point `at` of stretch `k`.
local function Ahead(made, k, at)
	local stretch = made[k]
	local yards = stretch.along[stretch.n] - stretch.along[at]
	for later = k + 1, #made do yards = yards + made[later].along[made[later].n] end
	return yards
end

local function Forget()
	for i = #trail, 1, -1 do
		spare[#spare + 1], trail[i] = trail[i], nil
	end
end

-- Returns how much faster you're moving than your own speed, and the direction (north, west).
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
	if speed > FASTEST then
		trail[#trail] = nil
		Forget()
		trail[1] = entry
		return 0, 0, 0
	end
	local own = GetUnitSpeed("player")
	if issecretvalue(own) then
		if IsPlayerMoving() then return 0, dn, dw end
		own = 0
	end
	return speed - (own or 0), dn, dw
end

-- How fast you must be carried here to be on a ride.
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

-- Each character's current tram ride, so a reload doesn't lose it.
local function Saved()
	local saved = T.Saved()
	saved.riding = saved.riding or {}
	return saved.riding
end

local docked = {}            -- stop -> when you started waiting there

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

-- Where the journey you're following gets off this boat. nil if you follow none or it doesn't use this boat.
-- While you're aboard, the journey can start from either end of the leg.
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

-- Whether the ride may go on past the next stop. If we don't know where you get off, a boat with three stops may.
local function Stays(a)
	local boat = a.boat
	if not boat then return false end
	if a.goal then return a.goal ~= a.to end
	return #boat.calls > 2
end

-- Seconds a leg takes, without the wait: timed if possible, else an estimate.
local function LegSeconds(leg)
	if leg.ride then
		local seconds = T.RideSeconds(leg.ride, true)
		if seconds then return seconds end
	end
	return leg.aboard or 0
end

-- sailing: you were carried, so it isn't sure yet. Standing on a deck is.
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

-- The whole ride from where you boarded to here, which can be several legs.
local function Through(a)
	if #a.passed <= 1 then return a.ride end
	for _, ride in ipairs(T.Rides()) do
		if ride.boat == a.boat and ride.from == a.boarded and ride.to == a.to then return ride end
	end
	return nil
end

local function End(now, why, world, north, west, carried)
	-- Only a ride taken from dock to dock is saved.
	local made = aboard.line
	local ride = Through(aboard)
	if ride and aboard.sure and aboard.sailed and aboard.fromStart and made and aboard.k == #made and Ahead(made, aboard.k, aboard.at) <= ENDS then
		local landed = aboard.landed or now
		T.Kept(ride, landed - aboard.docked)
		T.Kept(ride, landed - aboard.sailed, true)
	end
	Note(("end %s: %s"):format(aboard.key or "?", why or "?"), world, north, west, carried)
	-- You're still on its deck: don't start the ride back (STAYED).
	local last = made and made[#made]
	if aboard.sure and last and aboard.k == #made and aboard.at and Ahead(made, aboard.k, aboard.at) <= ENDS then
		arrived = { world = last.continent, north = last.north[last.n], west = last.west[last.n], at = now }
	end
	for _, stop in ipairs(aboard.passed) do docked[stop] = nil end
	local told = aboard.sure
	aboard = nil
	if told then Told() end
end

-- Whether a leg starts here. Uses its line's first point, where the boat stops. The stop itself is on the pier.
local function Halted(leg, world, north, west)
	local halt = leg.line and leg.line[1]
	return halt ~= nil and halt[1] == world and math.sqrt((halt[2] - north) ^ 2 + (halt[3] - west) ^ 2) <= AT_DECK
end
local function AtHalt(world, north, west)
	for _, ride in ipairs(T.Legs()) do
		if ride.line and ride.by == "boat" and Halted(ride, world, north, west) then return true end
	end
	return false
end
-- Finds the leg you're on, its stretch and your point on it. Two boats can share a line (Auberdine to Menethil Harbor),
-- so a boat that goes where your journey does comes first, then the one with the least left to go. Never returns one
-- that ends here. dn, dw is the direction you're carried in (0, 0 if you aren't).
-- decked: you're standing on open water, so only a boat that stops here fits.
local function Which(world, north, west, dn, dw, decked)
	local best, bestK, bestAt, bestYards, bestGoal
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
						if yards > ENDS and along >= 0 then
							local goal = Goal(ride.boat, ride.from, ride.to) ~= nil
							if not best or (goal and not bestGoal) or (goal == bestGoal and yards < bestYards) then
								best, bestK, bestAt, bestYards, bestGoal = ride, k, at, yards, goal
							end
						end
					end
				end
			end
		end
	end
	return best, bestK, bestAt
end

-- Whether you're within about NEAR yards of a ride. Uses a grid of PATCH yards, filled once: every patch with a line
-- or stop in it is marked, with the patches around it.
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
		-- Uses the raw points: smoothing every line just for this is slow.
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

-- The boat leaves a stop you stayed aboard at: switch to its next leg.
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
	-- Without a goal the countdown is for one leg at a time, so its bar starts full again.
	if not aboard.goal then aboard.span = nil end
	Note(("on to %s"):format(aboard.key or "?"), world, north, west, carried)
	Told()
end

-- Moves you along the current ride, and ends it when you're off.
local function Follow(now, world, north, west, carried)
	local made = aboard.line
	-- A loading screen took you to another world.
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
		-- Some loading screens stay on the same world, like the zeppelin from Grom'gol to the Undercity.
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
		if carried < Pace(world, north, west) then return End(now, "not carried on: no ride", world, north, west, carried) end
		local gone = aboard.k > aboard.beganOn and math.huge or stretch.along[aboard.at] - stretch.along[aboard.began]
		if gone < CONFIRM then return end
		aboard.sure = true
		Note(("sure: carried %.0f yards along"):format(gone == math.huge and 0 or gone), world, north, west, carried)
		Told()
	end
	-- The journey may not be worked out yet when you board.
	if aboard.boat and not aboard.goal then
		aboard.goal = Goal(aboard.boat, aboard.from, aboard.to)
		if aboard.goal then Told() end
	end
	-- It stopped here and is leaving again with you on it. Without `stood` it's still coming in.
	if aboard.landed and aboard.stood and carried >= CARRIED then
		if Stays(aboard) then return Onward(now, world, north, west, carried) end
		return End(now, "landed and carried on", world, north, west, carried)
	end
	if carried >= CARRIED and not aboard.sailed then
		aboard.sailed = now
		Note("set off", world, north, west, carried)
		Told()
	end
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

-- Finds a tram ride by its key, or by the door nearest to a place.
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

-- The tram ride in the journey you're following.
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
	-- `entered` is from time(), `since` has to be from GetTime().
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

-- Saves the tram's time once you're seen at the other door.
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

-- The check -------------------------------------------------------------------------------------------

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
		-- Probably a loading screen during the ride, so don't end it yet.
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
		if IsSwimming() then return End(now, "swimming", world, north, west, carried) end
		if IsFalling() then
			aboard.fell = aboard.fell or now
			if now - aboard.fell >= FALLING then return End(now, "falling", world, north, west, carried) end
		else
			aboard.fell = nil
		end
		return Follow(now, world, north, west, carried)
	end
	-- A ride just ended here. Don't start another one until you leave or STAYED seconds pass.
	if arrived then
		local yards = arrived.world == world and math.sqrt((arrived.north - north) ^ 2 + (arrived.west - west) ^ 2) or math.huge
		if yards > LEFT_DOCK or now - arrived.at > STAYED then
			arrived = nil
		elseif yards <= HALT then
			return
		end
	end
	-- Falls are fast too, and just after jumping off a boat the measured speed is still the boat's.
	if IsFalling() or IsSwimming() then return end
	local moving = carried >= CARRIED
	-- T.Water is slow, so check that a boat stops here first.
	local decked = not moving and not IsSwimming() and AtHalt(world, north, west) and T.Water(world, north, west) == true
	if not moving and not decked then return end
	local ride, k, at = Which(world, north, west, moving and dn or 0, moving and dw or 0, decked)
	if ride and (decked or carried >= Pace(world, north, west)) then Start(ride, k, at, now, moving, world, north, west, carried) end
end

function T.Riding()
	if aboard and aboard.sure then return aboard end
	return nil
end

-- Debugging info for the task manager.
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
		-- We don't know which end you got on at.
		return "Deeprun Tram", 0, 0, Clock(GetTime() - aboard.since) .. " so far"
	end
	local look = T.RIDES[aboard.by] or T.RIDES.boat
	local label = look.word .. " to " .. (aboard.to.name or "")
	local sure
	if aboard.tram then
		local whole
		whole, sure = T.RideSeconds(aboard.ride)
		local left = whole - (GetTime() - aboard.since)
		-- It has arrived. You can stay on this map without riding, so stop here.
		if left <= 1 then return nil end
		return label, left, math.min(1, left / whole), (sure and "" or "about ") .. Clock(left)
	end
	-- Counts down to where you get off, or to the next stop if we don't know.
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
	if aboard.landed and goal.state == "here" then return label, 0, 0, "at the dock" end
	aboard.span = math.max(aboard.span or 0, left)   -- the full time, for the bar
	if left <= 1 then return label, 0, 0, "landing" end
	local timed = aboard.ride ~= nil and select(2, T.RideSeconds(aboard.ride, true)) == true
	sure = timed and goal.state ~= "later"
	return label, left, math.min(1, left / aboard.span), (sure and "" or "about ") .. Clock(left)
end

-- Called many times a second, so the list and its entries are reused.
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
		-- The stops after it, up to where you get off, or back around to where you boarded.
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

-- Where your flight lands, with its zone map. The game only gives zones by map position, so this goes through the
-- continent's map.
local landed = {}   -- the last result: { key, place }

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

-- The line on the maps: only the stretch on the world you're on. Runs every frame.
local function TripLine(world, north, west)
	if T.asleep or not aboard or not aboard.sure or not aboard.line then return nil end
	local stretch = aboard.line[aboard.k]
	if not stretch or stretch.continent ~= world then return nil end
	local from = aboard.at or 1
	local at = Maps.Nearest(stretch, north, west, from, aboard.at and math.min(stretch.n, from + SEEK) or stretch.n)
	return stretch, math.min(at + 1, stretch.n), stretch.n
end

-- The stops for the map mark's tooltip. A trip with only two doesn't need them.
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
		-- ShyWay was turned off or on: hide or show the line.
		Shy:On("SHY_TERRAIN", function(why)
			if why == "way" then trip:Update() end
		end)
	end
	-- The ticker only runs while a ride could start or end (Watching). It checks every EVERY seconds near a ride,
	-- else every FAR.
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
	events:SetScript("OnEvent", function(_, event)
		Look()
		-- A saved tram ride is only for a reload on the tram. Left over, it would be taken for your next one.
		if event == "PLAYER_ENTERING_WORLD" and not (aboard and aboard.tram) then
			Saved()[UnitGUID("player") or "?"] = nil
		end
		Wake()
	end)
	Shy:On("SHY_MOVING", function(moving)
		if not moving then Look() end
		Wake()
	end)
	Shy:On("SHY_FLIGHT", Wake)
	Wake()
end)
