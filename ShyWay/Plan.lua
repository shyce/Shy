-- Works a whole route out ahead, for Shy.Work.Plan (ShyCore's Work.lua describes the request and the result), and
-- joins ShyWay's work to Shy.Work's "route".
--
-- A plan asks for the same ways as a trail, with separate lists of asks and waiters (Tier.Apart), so it doesn't change
-- the trail that's shown. It also runs while "route" is held. A plan for another level holds "route" until it's done:
-- one world has one set of searches, and they depend on your level.

local Shy = Shy
local T = Shy.Way
local Tier = T.Tier
if not Shy.Work then return end

-- Walks longer than T.REACH go from stop to stop, as in Trail.lua.
local ON_FOOT = { flight = false, boat = false, zeppelin = false, airboat = false, tram = false, portal = false }
local ROUNDS = 5000          -- turns of an "all of it now" plan before it's given up
local SLICE = 50             -- milliseconds a turn of those
local SAME = 0.5             -- yards between two points that are the same place
local count = 0              -- plans for another level so far, for their holds' names

-- Adds a point, unless the route already ends there.
local function Add(route, north, west, up, water, look, lift, drop)
	local points = route.points
	local n = #points
	if n > 0 and (points[n - 2] - north) ^ 2 + (points[n - 1] - west) ^ 2 < SAME * SAME and not lift and not drop then return end
	points[n + 1], points[n + 2], points[n + 3] = north, west, up or false
	local i = n / 3 + 1
	if water then route.water[i] = true end
	if look and look ~= 0 then route.look[i] = look end
	if lift then route.lift[i] = true end
	if drop then route.drop[i] = true end
end

local function Append(route, way)
	for i = 1, way.n do
		Add(route, way[i * 3 - 2], way[i * 3 - 1], way.up and way.up[i], way[i * 3] == true, way.look and way.look[i],
			way.lift and way.lift[i], way.drop and way.drop[i])
	end
	route.seconds = route.seconds + (way.seconds or 0)
end

-- The places to walk to in turn, or nil and "working".
local function Stops(job)
	local from, to = job.from, job.to
	if not T.REACH or (from.north - to.north) ^ 2 + (from.west - to.west) ^ 2 <= T.REACH * T.REACH then return { to } end
	job.journeyed = true
	local journey, state = T.Journey(from, to, { by = ON_FOOT, now = job.now })
	if state == "working" then return nil, state end
	local stops = {}
	for index = 1, journey and journey.n or 0 do
		local leg = journey[index]
		for _, stop in ipairs(leg.via or {}) do stops[#stops + 1] = stop end
		if index < journey.n then stops[#stops + 1] = leg.to end
	end
	stops[#stops + 1] = to
	return stops
end

-- Asks for what's missing. Returns true once the plan is over, then the route, or nil and why.
local function Ask(job)
	local held, why = T.Held()
	if held then return true, nil, why end
	local state
	if not job.stops then
		job.stops, state = Stops(job)
		if not job.stops then return false end
	end
	local route = job.route
	while job.stops[job.leg] do
		local stop = job.stops[job.leg]
		local way
		way, state = T.AskWay(job.from.world, job.north, job.west, stop.north, stop.west, nil, stop.level, true, stop.up)
		if state == "working" then return false end
		if way then
			Append(route, way)
			job.north, job.west = stop.north, stop.west
		elseif job.leg == #job.stops then
			return true, nil, state == "far" and "too far" or "no way"
		end
		-- A stop on the way that can't be reached is left out.
		job.leg = job.leg + 1
	end
	Add(route, job.to.north, job.to.west, job.to.up)
	if #route.points < 6 then return true, nil, "already there" end
	for _, field in ipairs({ "water", "look", "lift", "drop" }) do
		if next(route[field]) == nil then route[field] = nil end
	end
	return true, route
end

local function Step(job, ms)
	job.now = ms == nil
	local over, route, why = Ask(job)
	if over or not job.now then
		if not over then T.Work(ms) end
		return over, route, why
	end
	for _ = 1, ROUNDS do
		T.Work(SLICE)
		over, route, why = Ask(job)
		if over then return over, route, why end
	end
	return true, nil, "no way"
end

local function Start(ask)
	if T.asleep then return nil, "ways are turned off" end
	if ask.from.world ~= ask.to.world then return nil, "on another continent" end
	if not T.Has(ask.from.world) then return nil, "no ground data" end
	local job = { from = ask.from, to = ask.to, north = ask.from.north, west = ask.from.west, leg = 1,
		apart = { level = ask.level, asks = { MOST = Tier.asks.MOST, n = 0, queued = 0 }, waiting = {} },
		route = { world = ask.from.world, level = ask.level or UnitLevel("player"), points = {}, seconds = 0, water = {}, look = {},
			lift = {}, drop = {} } }
	local holds
	if ask.level then
		count = count + 1
		holds = ("route %d, for level %d"):format(count, ask.level)
		Shy.Work.Hold(holds, "route")
	end
	function job.Step(ms) return T.Unhalted(Tier.Apart, job.apart, Step, job, ms) end
	function job.End()
		if not holds then return end
		Shy.Work.Release(holds)
		-- The journey's walks were kept, and they're for the other level.
		if job.journeyed then T.News("roads") end
	end
	return job
end

Shy.Work.Kind("route", {
	hold = function(on) T.Halt(on) end,
	busy = function() return Tier.Working() and "ways" or nil end,
	plan = Start,
})
