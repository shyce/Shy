-- Shy.Way while ShyWay isn't installed or is turned off: the same functions, all answering "unknown".
--
-- ShyWay replaces this table when it loads, and puts it back while it's turned off. Callers use Shy.Way without
-- checking which one it is. nil means unknown, and ShyWay's table returns it too where it has no ground data, so
-- callers fall back to a straight line. Here lists are empty and setters do nothing.
-- SHY_TERRAIN, SHY_FLIGHT and SHY_RIDE never fire without ShyWay loaded. If it's loaded but turned off, SHY_FLIGHT
-- and SHY_RIDE still do.
--
-- Shy.Way.missing is true here and nil in ShyWay's table. Check it for things that only make sense with ShyWay, like
-- its settings, and before handing over data to save, which this table would drop.

local function Nothing(...) return nil end
local function Ignored(...) end
local function Empty(...) return {} end

Shy.Way = {
	missing = true,
	GROUND = 0, UNDER = 1, ABOVE = 2, NOWHERE = 3,
	data = {},
	RIDES = {},

	-- On foot
	Has = function(...) return false end,
	Grounds = function(...) return false end,
	Held = function(...) return false end,
	Ask = Nothing,
	AskWay = Nothing,
	Without = Nothing,
	With = Nothing,
	Levels = Nothing,
	Danger = Nothing,
	Water = Nothing,
	Ledge = function(...) return false end,
	Up = Nothing,
	Moves = function(...) return 0, nil, false, nil, 0, nil end,
	Paths = Nothing,
	SetPaths = Ignored,
	PATHS = {},
	-- Always running speed: only ShyWay learns your mounted speed.
	Pace = function(...) return 7, false end,
	Paced = function(seconds) return seconds end,
	SetPace = Ignored,
	Roads = function(...) return false end,
	SetGuess = Ignored,
	Floor = Nothing,
	Level = Nothing,
	Many = function(...) return false end,
	Pick = Ignored,
	Sighted = Ignored,
	Mark = function(into)
		into.tiles, into.inflates, into.floorMs, into.step = 0, 0, 0, 0
		return into
	end,

	-- Journeys
	Place = function(world, north, west, opts)
		local place = { world = world, north = north, west = west }
		if opts then place.up, place.level, place.name = opts.up, opts.level, opts.name end
		return place
	end,
	OnMap = Nothing,
	Here = Nothing,
	Journey = Nothing,
	Follow = Ignored,
	Following = Nothing,
	Flights = Empty,
	KnowsFlight = function(...) return false end,
	FlightsRead = function(...) return false end,
	FlightNew = function(...) return false end,
	CanFly = Nothing,
	Learn = Ignored,
	Rides = Empty,
	Stops = Empty,
	Boats = Empty,
	Legs = Empty,
	Via = Empty,
	RideSeconds = Nothing,

	-- Trails
	Trail = Nothing,
	Trailed = Nothing,
	Trailing = function(...) return false end,
	Along = Nothing,
	Jumps = Nothing,
	Lever = Nothing,
	NoWay = Nothing,

	-- Rides and flights
	Riding = Nothing,
	RideLeft = Nothing,
	RideStops = Nothing,
	RideNext = Nothing,
	RideHalt = Nothing,
	Landing = Nothing,
	Flight = {
		Now = Nothing,
		Left = Nothing,
		Line = Nothing,
		Landing = Nothing,
		Offer = Nothing,
		Route = Nothing,
		Path = Nothing,
		Adopt = Ignored,
	},

	-- Suggested routes, sent to and from other players
	Share = {
		On = function(...) return false end,
		SetOn = Ignored,
		Pin = Nothing,
		Here = Nothing,
		Send = Nothing,
		Targets = Empty,
		Write = Nothing,
		Offers = Empty,
		Accept = function(...) return false end,
		Decline = function(...) return false end,
		Away = Nothing,
		Color = Nothing,
		Ping = Nothing,
		Pings = Empty,
		Lead = function(...) return false end,
	},
}
if Shy.Work then Shy.Work.Ways(Shy.Way) end
