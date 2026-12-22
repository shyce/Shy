-- Shy.Way: how to get anywhere, for every Shy addon. The quickest way from a place to another on foot over
-- the ground itself (Ground.lua: stairs, lifts, drops, the floor that high, walls, water swum; Trail.lua:
-- the one way the player is led along, kept for every map and arrow), and by
-- every ride there is (Journey.lua: flights, boats, zeppelins, the airboat, the tram, portals); the ride
-- the character is on, noticed as it happens (Ride.lua, Flight.lua); and the flight master's times
-- (Aloft.lua). Each file says its part of the API; this one makes the table they share, in place of
-- ShyCore's (the same questions, "not known" for every answer, while ShyWay is off).
--
--   Shy.Way.data          what ships: nodes, floors and roads (by world, from ShyWay_Ground_<world>, loaded on
--                         demand), lifts, falls, flightPaths, flightWays, transit (Data\*.lua)
--   Shy.Way.Saved()       what this account keeps (ShyWayDB): lifts ridden, flight and ride times, flight
--                         points known, the ride being taken, each character's pace
--   Shy.Way.Pace()        -> yards a second the character travels over open ground, and true where that is
--                         riding: a runner's pace until they are seen on a mount, their mount's from then on
--   Shy.Way.Paced(seconds) -> the seconds a walk the ground reckons on foot takes them: ridden, the mounting
--                         in it, where that is the quicker
--   Shy.Way.SetPace(pace) the character was seen riding at that pace (kept, by character); nil or a runner's
--                         pace: they go on foot again
--   Shy.Way.Held()        -> true and why ("loading", "dungeon") while nothing is worked out: a loading screen
--                         is up, or you're in a dungeon or a raid. Every asking is held then, whoever asks.
--
-- Bus: SHY_TERRAIN (a way being worked out is known; "pace": the character's pace changed), SHY_FLIGHT,
-- SHY_RIDE: each file says when. SHY_WAY_HELD (held, why): the hold began or ended.

local Way = {
	data = { nodes = {}, floors = {}, roads = {}, lifts = {}, doors = {}, falls = { speed = 7, safe = 14, spells = {} }, flightPaths = {}, flightWays = {} },
}
local none = Shy.Way   -- ShyCore's: "not known" for every answer
Shy.Way = Way

-- Held ---------------------------------------------------------------------------------------------------
-- No way is worked out while a loading screen is up, or inside a dungeon or a raid: where you stand isn't known
-- until the world is, and nobody sees a way then. The hold is here, not with whoever asks: every asking that
-- works a way out is named in ASKS and wrapped as its file makes it, so none can be asked round the hold, on the
-- spot or frame by frame. Held, each answers as it does while a way is still worked out (ASKS says how).
-- SHY_WAY_HELD (held, why) says when the hold begins and ends. As it ends, SHY_TERRAIN "found" has whoever
-- asked ask again.
-- (A battleground is out of doors, with quests of its own: ways are worked out there as anywhere.)
--   Shy.Way.Held() -> true, "loading" | "dungeon"; false
local HOLD = { party = true, raid = true }
local function Inside()
	local inside, kind = IsInInstance()
	return inside == true and HOLD[kind] == true
end
local inside = Inside()

-- (Before the game says you're logged in, nobody asks.)
function Way.Held()
	if inside then return true, "dungeon" end
	if Shy.Loading() and IsLoggedIn() then return true, "loading" end
	return false
end

-- What an asking answers while held: nil and "working"; nil alone; or no time spent.
local function Working() return nil, "working" end
local function Unknown() return nil end
local function Idle() return 0, 0 end
local ASKS = { Journey = Working, Ask = Working, AskWay = Working, With = Working, Without = Working, Seconds = Working,
	Way = Working, Trail = Working, Sealed = Unknown, NoWay = Unknown, Work = Idle }
setmetatable(Way, { __newindex = function(self, key, value)
	local held = ASKS[key]
	if held and type(value) == "function" then
		local ask, Held = value, Way.Held
		value = function(...)
			if Held() then return held() end
			return ask(...)
		end
	end
	rawset(self, key, value)
end })

-- The hold began or ended: said once each time.
local said = Way.Held()
local function Tell()
	local held, why = Way.Held()
	if held == said then return end
	said = held
	Shy:Fire("SHY_WAY_HELD", held, why)
	if not held and not Way.asleep then
		if Way.News then Way.News("found") else Shy:Fire("SHY_TERRAIN", "found") end
	end
end
Shy:On("SHY_LOADING", function(up)
	if not up then inside = Inside() end
	Tell()
end)

-- Turned off with no reload (Share.lua's OnSleep): Shy.Way is ShyCore's again, so the family asks as it would
-- with ShyWay gone. Way.asleep tells ShyWay's own pieces to stand down. Woken, it's ShyWay's again. Either way
-- SHY_TERRAIN "way": every answer may be another one now. (ShyWay's files keep their own Way, never Shy.Way.)
function Way.Sleep(asleep)
	Way.asleep = asleep or nil
	Shy.Way = asleep and none or Way
	Shy:Fire("SHY_TERRAIN", "way")
end

-- (What ShyCore kept before there was a ShyWay is ShyWay's from the first time it loads.)
local ADOPTED = { "lifts", "air", "flightPoints", "riding", "flying" }

function Way.Saved()
	if type(ShyWayDB) ~= "table" then ShyWayDB = {} end
	return ShyWayDB
end

-- The character's pace ---------------------------------------------------------------------------------
-- The ground reckons every walk at a runner's pace (FOOT). Someone with a mount rides the long ones: once
-- they are seen on one, the run speed the game gives them there is their pace (ShyWayDB.pace, by character:
-- the speed of the mount they have and the riding they know, which nothing else tells), and whoever weighs a
-- walk against a ride, a flight or a wait reads it here. A walk is ridden where that is the quicker with the
-- mounting in it, so a few steps stay a few steps.
local PACE = {
	FOOT = 7,                -- yards a second: a runner's
	MOUNTING = 3,            -- seconds to be on a mount
	LEAST = 1.1,             -- a pace under this many times a runner's is no mount's
	MOST = 3,                -- ... nor one over this many: something else carried them
}

local function Paces()
	local saved = Way.Saved()
	if type(saved.pace) ~= "table" then saved.pace = {} end
	return saved.pace
end

function Way.Pace()
	local pace = Paces()[UnitGUID("player") or "?"]
	if pace then return pace, true end
	return PACE.FOOT, false
end

-- (pace, riding: Way.Pace()'s, for one who reckons many walks at once.)
function Way.Paced(seconds, pace, riding)
	if not pace then pace, riding = Way.Pace() end
	if not riding then return seconds end
	return math.min(seconds, PACE.MOUNTING + seconds * PACE.FOOT / pace)
end

function Way.SetPace(pace)
	local guid = UnitGUID("player") or "?"
	if not pace or pace < PACE.FOOT * PACE.LEAST then
		pace = nil
	elseif pace > PACE.FOOT * PACE.MOST then
		return
	end
	local paces = Paces()
	local was = paces[guid]
	if was == pace or (was and pace and math.abs(was - pace) < 0.05) then return end
	paces[guid] = pace
	Shy:Fire("SHY_TERRAIN", "pace")
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:SetScript("OnEvent", function(_, event, name)
	-- (The world you came into is known by now: a dungeon holds every way from here on.)
	if event == "PLAYER_ENTERING_WORLD" then
		inside = Inside()
		Tell()
	end
	if event ~= "ADDON_LOADED" then
		-- (On a mount, not carried by a flight: the run speed the game gives them now is their mount's. One no
		-- quicker than a runner's says nothing: the mount's speed may not be theirs yet as the event comes.)
		if not IsMounted() or UnitOnTaxi("player") then return end
		local _, run = GetUnitSpeed("player")
		if run and not issecretvalue(run) and run >= PACE.FOOT * PACE.LEAST then Way.SetPace(run) end
		return
	end
	if name ~= "ShyWay" then return end
	events:UnregisterEvent("ADDON_LOADED")
	local saved, older = Way.Saved(), type(ShyCoreDB) == "table" and ShyCoreDB or nil
	for _, key in ipairs(ADOPTED) do
		if older and older[key] ~= nil then
			if saved[key] == nil then saved[key] = older[key] end
			older[key] = nil
		end
	end
end)
