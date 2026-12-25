-- Adds a stop for a flight master nearby or on the way when you don't have the flight path yet. It works with or
-- without a guide. Guide.lua counts a guide's "get the flight path" steps as done because this covers them.
--
-- ShyWay knows which flight points you have. It learns them all from a flight master's map, so until one was opened
-- on this continent, the stop asks you to talk to the nearest flight master.

local ADDON, ns = ...
local T = ns.T
local W, R = ns.World, ns.Route

local Flights = {}
ns.Flights = Flights

T.defaults.flights = { on = true }

local LISTED = 600           -- yards: closer than this it's listed even if it's off the way
-- Yards of extra walk it's worth (R.Passing). `unread` is higher: no flight can be planned until that first talk.
local WORTH = { unread = 900, new = 400 }
local WORDS = {
	unread = {
		title = "Talk to the flight master: %s",
		line = "Talk to them once so the guide knows your flight paths",
		caption = "FLIGHT PATHS  \194\183  NOT KNOWN YET",
		tip = "Until then the guide won't plan flights for you here.",
	},
	new = {
		title = "Get the flight path: %s",
		line = "You don't have this one yet",
		caption = "FLIGHT POINT  \194\183  NEW TO YOU",
		tip = "Talk to the flight master to learn it.",
	},
	maybe = {
		title = "Get the flight path: %s",
		line = "You may have it. Your flight map can't reach it",
		caption = "FLIGHT POINT  \194\183  MAYBE NEW",
		tip = "Talk to the flight master to learn it, or to show the guide you have it.",
	},
}

-- Flight points you said "Not this one" to: [point.key] = true.
local function Skipped()
	ns.char.noFlights = ns.char.noFlights or {}
	return ns.char.noFlights
end

-- The nearest flight point you don't have: the point, its flight master ({ npc, map, x, y }) and the yards to it.
-- One in an area too high for you (R.Risky) is only picked when there's no safe one.
local function Missing()
	local known, skipped = Shy.Way.Flights(), Skipped()
	local best, master, least, risky
	for _, point in ipairs(R.FlightPoints()) do
		if point.continent == W.continent and not known[point.node] and not skipped[point.key] then
			local yards = W.Between(W.north, W.west, point.north, point.west)
			local nearer = not least or yards < least
			if risky or nearer then
				local high = R.Risky(point.continent, point.north, point.west) ~= nil
				if (risky and not high) or (nearer and (high == risky or not best)) then
					local at = R.FlightMaster(point)
					if at then best, master, least, risky = point, at, yards, high end
				end
			end
		end
	end
	return best, master, least
end

-- The errand for R.AddErrand (see there for the fields), or nil.
local function Find(lead)
	if not T.db.flights.on or not ns.char or not W.Known() then return nil end
	local point, at, yards = Missing()
	if not point then return nil end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	-- "maybe": a flight map only shows points you can reach from there, so you may already have this one.
	local words = not Shy.Way.FlightsRead(W.continent) and WORDS.unread or Shy.Way.FlightNew(point.node) and WORDS.new
		or WORDS.maybe
	local passing = not busy and R.Passing("flightpath", at.map, at.x, at.y, lead, nil, words == WORDS.unread and WORTH.unread or WORTH.new)
	if not passing and yards > LISTED then return nil end
	return {
		title = words.title:format(point.town),
		lines = { at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name, words.line },
		caption = words.caption,
		mark = "flight",
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		first = passing or nil,
		route = true,            -- can lead: it replaces the guide's flight path steps
		tip = function(tip) tip:AddLine(words.tip, 0.6, 0.6, 0.6, true) end,
		menu = words ~= WORDS.unread and function(root)
			root:CreateButton("Not this one", function()
				Skipped()[point.key] = true
				ns.Refresh()
			end):SetDetail("won't be suggested again")
		end or nil,
	}
end

ns.CardSwitch("way", function(root)
	if Shy.Way.missing then return end
	root:CreateCheckbox("New flight paths", function() return T.db.flights.on end, function()
		Shy.Settings.Change("Quest", "flights.on", not T.db.flights.on)
	end):SetDetail("when one is near your way")
end)

R.AddErrand("flightpath", Find, "New flight paths", { bags = false })
