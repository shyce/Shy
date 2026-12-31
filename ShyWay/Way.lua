-- Creates Shy.Way, the API other Shy addons use to find and time a way somewhere. The other files add to it:
--   Ground.lua   ways on foot
--   Trail.lua    the way you're being led along, shared by the maps and the arrow
--   Journey.lua  ways that use flights, boats, zeppelins, the tram and portals
--   Flight.lua, Ride.lua   the flight or ride you're on
--   Share.lua    pins shared with other players
--
-- ShyCore has a Shy.Way too, which answers "not known" to everything. This one replaces it, and Way.Sleep puts
-- ShyCore's back while ShyWay is off. ShyWay's files must keep a local copy of this table instead of reading
-- Shy.Way later.
--
--   Shy.Way.data           shipped data. nodes, floors and roads are by world, from ShyWay_Ground_<world>, which
--                          loads on demand.
--   Shy.Way.Saved()        ShyWayDB, saved for the account
--   Shy.Way.Pace()         -> yards a second over open ground, and true if that's mounted. It's running speed until
--                          you've been seen on a mount.
--   Shy.Way.Paced(seconds) -> how long a walk of that many seconds on foot really takes you. Mounted if that's
--                          quicker, with the time to mount included.
--   Shy.Way.SetPace(pace)  saves this character's mounted speed. nil or running speed clears it.
--   Shy.Way.Held()         -> true and "loading", "dungeon", "tram" or "held" while no way is worked out. "held":
--                          another addon holds background work (Shy.Work)
--
-- Events:
--   SHY_TERRAIN (reason)       answers may have changed. "pace": your speed changed. "way": ShyWay was turned off or
--                              on. The other reasons are in Ground.lua.
--   SHY_WAY_HELD (held, why)   Held() changed

local Way = {
	data = { nodes = {}, floors = {}, roads = {}, lifts = {}, doors = {}, falls = { speed = 7, safe = 14, spells = {} }, flightPaths = {}, flightWays = {} },
}
local none = Shy.Way   -- ShyCore's version
Shy.Way = Way
if Shy.Work then Shy.Work.Ways(Way) end

-- Held ---------------------------------------------------------------------------------------------------
-- Nothing is worked out during a loading screen (your position isn't known yet), in a dungeon or raid (there's no way
-- to show), in the tram (the game gives no position there), or while Shy.Work holds "route". The metatable below wraps
-- every function named in ASKS as its file defines it, so callers don't have to check. SHY_TERRAIN "found" fires when
-- it ends, so they ask again.
local HOLD = { party = true, raid = true }   -- battlegrounds aren't held: they have quests outdoors
-- Returns "dungeon", "tram" or false.
local function Inside()
	local inside, kind = IsInInstance()
	if inside == true and HOLD[kind] then return "dungeon" end
	-- The tram's instance type is "none", so only its map ID tells. Data\Transit.lua loads after this file.
	local tram = Way.data.transit and Way.data.transit.tram
	local map = tram and select(8, GetInstanceInfo())
	if map == nil or issecretvalue(map) then return false end
	return map == tram.map and "tram"
end
local halted = false         -- Shy.Work holds "route"
local inside                 -- why no way is worked out, besides a loading screen: Inside(), or "held"
local function Look() inside = Inside() or (halted and "held") end
Look()

function Way.Held()
	if inside then return true, inside end
	if Shy.Loading() and IsLoggedIn() then return true, "loading" end
	return false
end

-- What each function returns while held. "working" is also what they return while a way is being worked out.
local function Working() return nil, "working" end
-- A trail that's already known stays while work is held.
local function Kept(world, north, west, toNorth, toWest)
	if inside == "held" then
		local way, at, short = Way.Trailed(world, toNorth, toWest, north, west)
		if way then return way, at, short end
	end
	return nil, "working"
end
local function Unknown() return nil end
local function Idle() return 0, 0 end
local ASKS = { Journey = Working, Ask = Working, AskWay = Working, With = Working, Without = Working, Seconds = Working,
	Way = Working, Trail = Kept, Sealed = Unknown, NoWay = Unknown, Work = Idle }
setmetatable(Way, { __newindex = function(self, key, value)
	local held = ASKS[key]
	if held and type(value) == "function" then
		local ask, Held = value, Way.Held
		value = function(...)
			if Held() then return held(...) end
			return ask(...)
		end
	end
	rawset(self, key, value)
end })

local said = Way.Held()   -- the last state fired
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
	if not up then Look() end
	Tell()
end)
-- ShyWay can also be loaded after the loading screen, when setup turns it on.
Shy:On("SHY_LOGIN", function()
	Look()
	Tell()
end)

-- Shy.Work's hold on "route". Unhalted runs fn as if there were none, for the routes worked out inside a hold (Plan.lua).
function Way.Halt(on)
	halted = on
	Look()
	Tell()
end
function Way.Unhalted(fn, ...)
	local was = halted
	halted = false
	Look()
	local ok, a, b, c, d = pcall(fn, ...)
	halted = was
	Look()
	if not ok then error(a, 0) end
	return a, b, c, d
end

-- Turns ShyWay off or on without a reload. ShyWay's files check Way.asleep.
function Way.Sleep(asleep)
	Way.asleep = asleep or nil
	Shy.Way = asleep and none or Way
	Shy:Fire("SHY_TERRAIN", "way")
end

-- Keys moved from ShyCoreDB, where they used to be saved.
local ADOPTED = { "lifts", "air", "flightPoints", "riding", "flying" }

function Way.Saved()
	if type(ShyWayDB) ~= "table" then ShyWayDB = {} end
	return ShyWayDB
end

-- Your speed --------------------------------------------------------------------------------------------
-- Ways on foot are timed at running speed (FOOT). Your mounted speed is learned the first time you're on a mount
-- and saved by character (ShyWayDB.pace).
local PACE = {
	FOOT = 7,                -- running speed, yards a second
	MOUNTING = 3,            -- seconds it takes to mount
	-- Slower or faster than these multiples of FOOT isn't a mount.
	LEAST = 1.1,
	MOST = 3,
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

-- pace, riding: optional results of Way.Pace(), to save calling it for each of many walks.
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
	if event == "PLAYER_ENTERING_WORLD" then
		Look()
		Tell()
	end
	if event ~= "ADDON_LOADED" then
		-- The mounted speed may not apply yet when the event fires, so running speed is ignored here.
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
