-- Countdowns on the card for waits in a guide step ("timer 14,RP"), and the card's line for when to get off the tram.
-- A timer is armed while its task is open, and starts once that's done.
-- The card shows no flights or rides. ShyWay times those, and the minimap shows them.

local ADDON, ns = ...
local T = ns.T
local G, R = ns.Guide, ns.Route

local armed = {}      -- "guide:step:element" -> { guide, index, number, seconds, label }
local armedFor        -- G.current when they were armed
local running = {}    -- { label, started, seconds }, the first to end first

local function Start(seconds, label)
	local now = GetTime()
	for _, timer in ipairs(running) do
		if timer.label == label and now - timer.started < 2 then return end
	end
	running[#running + 1] = { label = label, started = now, seconds = seconds }
	table.sort(running, function(a, b) return a.started + a.seconds < b.started + b.seconds end)
	ns.Refresh()
	C_Timer.After(seconds + 0.1, function() ns.Refresh() end)
end

-- Returns the label, seconds left and fraction left (0 to 1) of the guide timer that ends first, or nil. `waits` is
-- false when the card's first row isn't a guide step.
local function Running(waits)
	if not waits then return nil end
	local now = GetTime()
	while running[1] and now >= running[1].started + running[1].seconds do table.remove(running, 1) end
	local timer = running[1]
	if not timer then return nil end
	local left = timer.started + timer.seconds - now
	return timer.label, left, left / timer.seconds
end

-- A line under the card's first row that says where to get off the tram, as the game doesn't. It's the end nearest
-- your next place to go. If your route is to take the tram again, it's the end that ride goes to.
local function OffAt(stop)
	local ride = Shy.Way.Riding()
	if not (ride and ride.tram) or stop ~= R.stops[1] then return nil end
	local there
	for _, each in ipairs(R.stops) do
		if each.kind ~= "errand" and each.north then
			there = each.ferry == "tram" and each.land or each
			break
		end
	end
	if not (there and there.north and there.continent) then return nil end
	local door, least
	for _, each in ipairs(Shy.Way.Stops()) do
		if each.by == "tram" and each.name and each.world == there.continent then
			local far = (each.north - there.north) ^ 2 + (each.west - there.west) ^ 2
			if not least or far < least then door, least = each, far end
		end
	end
	if not door then return nil end
	return ("Get off the tram in %s"):format(door.name), ns.SignColor("tram"), "tram"
end
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, OffAt)

-- Starts the timers whose task is done, and arms those of the guide steps on the route.
local function Watch()
	if armedFor ~= G.current then
		wipe(armed)
		armedFor = G.current
	end
	for key, timer in pairs(armed) do
		if G.PartDone(timer.guide, timer.index, timer.number) then
			armed[key] = nil
			Start(timer.seconds, timer.label)
		end
	end
	for _, stop in ipairs(R.stops) do
		local view = stop.kind == "guide" and stop.view
		if view and view.timers then
			for _, timer in ipairs(view.timers) do
				if not timer.done then
					-- An earlier guide's step can be on the route too.
					armed[view.guide.name .. ":" .. view.step.index .. ":" .. timer.number] = { guide = view.guide,
						index = view.step.index, number = timer.number, seconds = timer.seconds, label = timer.label or "Wait" }
				end
			end
		end
	end
end

Shy:On("SHY_LOGIN", function()
	-- Older versions saved flight and ride times here. ShyWay takes the flights over the first time it's on. The rides
	-- are of no use to it, so they're cleared.
	local air = T.db.air
	if air and air.times and not Shy.Way.missing then
		Shy.Way.Flight.Adopt(air)
		air.times, air.timed, air.reckoned = nil, nil, nil
	end
	if air then air.ferries, air.rides, air.rideRuns = nil, nil, nil end
	ns.char.flying, ns.char.ride = nil, nil
	-- ShyQuest.lua does the same for flights.
	Shy:On("SHY_RIDE", function() ns.Refresh(nil, "a ride began or ended") end)
	ns.OnRoute(function(rebuilt)
		if rebuilt then Watch() end
	end, true)
end)

ns.GuideTimers = { Running = Running }
