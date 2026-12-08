-- Shy.Zone: which zone a place's name says, and how near it is to you. The names come from the game in your
-- language (Who, a Group Finder leader, a chat channel, the friends list), and a zone goes by two of them: its map's
-- and its area's, which differ in some languages. Both are known here.
--
--   Shy.Zone.Named(name) -> map | nil      a zone of the world map, by either name; nil for anything else
--   Shy.Zone.Near(name) -> tier, gap, place | nil
--       tier   Shy.Zone.HERE (your zone), NEXT (a zone reaching within NEXT_DOOR yards of you), LAND (elsewhere on
--              your continent), AWAY (another continent), INSIDE (an instance the data knows by that name); nil for a
--              name that is neither a zone nor a known instance (a place between zones, a sea): nothing is claimed
--       gap    yards from you to the nearest edge of their zone: 0 in yours, math.huge where it can't be told.
--              For ordering only, never shown
--       place  { tier, gap, name, map, zone (its map's name), land (the continent's name, AWAY only), kind
--              ("dungeon", "raid", "pvp": INSIDE only) }: shared, read only
--   An empty or secret name says nothing (nil).
--   Shy.Zone.Inside(name) -> kind | false | nil    an instance's kind, false for a name not known, nil for a zone
--   bus SHY_ZONE_NEAR   the answers were let go (a new zone, or you walked WALK yards): ask again
--
-- The names are read once a session. The answers are kept until you change zone or walk WALK yards from where they
-- were measured. Where you stand is looked at no more than once a LOOK: as an answer is asked for, and while you move.

local Shy = Shy

local Z = { HERE = 1, NEXT = 2, LAND = 3, AWAY = 4, INSIDE = 5 }
Shy.Zone = Z
Z.NEXT_DOOR = 400   -- yards: a zone whose map reaches this near you is next door
Z.MOST = 300        -- names kept at once; past it the answers start again
Z.WALK = 150        -- yards walked from where the answers were measured before they are let go
Z.LOOK = 2          -- seconds between two looks at where you stand

local FAR = math.huge
local ZONE, CONTINENT = Enum.UIMapType.Zone, Enum.UIMapType.Continent
local CLIMB = 8     -- maps climbed from where you stand to its zone, at most

local named, inside   -- name -> zone map; name -> instance kind (read once a session)
local near, kept = {}, 0
local mine            -- your zone and where you stood as the answers were measured
local looked = -math.huge   -- when where you stand was last looked at

local function Readable(name)
	return name ~= nil and not issecretvalue(name) and type(name) == "string" and name ~= ""
end

local function Index()
	named, inside = {}, {}
	local data = Shy.ZoneAreas or {}
	local zones = data.zones or {}
	local function Add(name, map)
		if Readable(name) and not named[name] then named[name] = map end
	end
	-- (In order, so a name two maps share goes to the same one every session.)
	local maps, lands, landSeen = {}, {}, {}
	for map in pairs(zones) do maps[#maps + 1] = map end
	table.sort(maps)
	for _, map in ipairs(maps) do
		local info = Shy.MapInfo(map)
		if info then
			Add(info.name, map)
			local land = info.parentMapID
			if land and land > 0 and not landSeen[land] then
				landSeen[land] = true
				lands[#lands + 1] = land
			end
		end
	end
	for _, map in ipairs(maps) do Add(C_Map.GetAreaInfo(zones[map]), map) end
	-- A zone the client has that the data doesn't yet: its continent's own children.
	table.sort(lands)
	for _, land in ipairs(lands) do
		for _, child in ipairs(C_Map.GetMapChildrenInfo(land, ZONE) or {}) do
			if child.mapType == ZONE then Add(child.name, child.mapID) end
		end
	end
	for area, kind in pairs(data.inside or {}) do
		local name = C_Map.GetAreaInfo(area)
		if Readable(name) and not named[name] then inside[name] = kind end
	end
end

function Z.Named(name)
	if not Readable(name) then return nil end
	if not named then Index() end
	return named[name]
end

function Z.Inside(name)
	if not Readable(name) then return nil end
	if not named then Index() end
	if named[name] then return nil end
	return inside[name] or false
end

-- The zone a map lies in: the map itself, or the first zone above it.
local function ZoneOf(map)
	for _ = 1, CLIMB do
		local info = map and Shy.MapInfo(map)
		if not info then return nil end
		if info.mapType == ZONE then return map end
		map = info.parentMapID
	end
end

-- The continent a zone lies on, by name.
local function LandOf(map)
	local info = Shy.MapInfo(map)
	local parent = info and Shy.MapInfo(info.parentMapID)
	return parent and parent.mapType == CONTINENT and parent.name or nil
end

local function Mine()
	if not mine then
		-- (Read fresh: once a measuring, and a reading kept from earlier this frame may be the zone left.)
		local map = Shy.HereOn(true)
		local continent, north, west = Shy.Here()
		mine = { map = ZoneOf(map), continent = continent, north = north, west = west }
	end
	return mine
end

-- How far `at` lies outside the run from `from` going `span` (either way): 0 inside it.
local function Outside(from, span, at)
	local lo, hi = from, from + span
	if lo > hi then lo, hi = hi, lo end
	if at < lo then return lo - at end
	if at > hi then return at - hi end
	return 0
end

local function Measure(name)
	local map = Z.Named(name)
	if not map then
		-- (Only a name the data knows is called an instance. Anything else is told as it came, claiming nothing.)
		local kind = inside[name]
		return { tier = kind and Z.INSIDE or nil, gap = FAR, name = name, kind = kind }
	end
	local info = Shy.MapInfo(map)
	local place = { tier = Z.LAND, gap = FAR, name = name, map = map, zone = info and info.name or name }
	local me = Mine()
	if me.map == map then
		place.tier, place.gap = Z.HERE, 0
		return place
	end
	local frame = Shy.MapFrame(map)
	if not (frame and me.continent) then return place end
	if frame[1] ~= me.continent then
		place.tier, place.land = Z.AWAY, LandOf(map)
		return place
	end
	local north, west = Outside(frame[2], frame[4], me.north), Outside(frame[3], frame[5], me.west)
	place.gap = math.sqrt(north * north + west * west)
	if place.gap <= Z.NEXT_DOOR then place.tier = Z.NEXT end
	return place
end

-- Every answer let go. quiet: whoever asks is measuring anew right now, so nobody needs telling.
local function Forget(quiet)
	local had = kept > 0
	wipe(near)
	kept, mine = 0, nil
	if had and quiet ~= true then Shy:Fire("SHY_ZONE_NEAR") end
end
Z.Forget = Forget

-- Whether you stand far enough from where the answers were measured that they are stale: another continent, or WALK
-- yards on. Where the game says nothing (an instance), nothing can be seen to have moved.
local function Walked()
	if not mine then return false end
	local continent, north, west = Shy.Here()
	if continent ~= mine.continent then return continent ~= nil or mine.continent ~= nil end
	if not (north and mine.north) then return false end
	local dn, dw = north - mine.north, west - mine.west
	return dn * dn + dw * dw > Z.WALK * Z.WALK
end

function Z.Near(name)
	if not Readable(name) then return nil end
	-- (At most once a LOOK; GetTime stands still through a frame, so a whole list is measured from one place.)
	local now = GetTime()
	if kept > 0 and now - looked >= Z.LOOK then
		looked = now
		if Walked() then Forget(true) end
	end
	local place = near[name]
	if not place then
		if kept >= Z.MOST then
			wipe(near)
			kept = 0
		end
		if kept == 0 then looked = now end
		place = Measure(name)
		near[name] = place
		kept = kept + 1
	end
	return place.tier, place.gap, place
end

-- While you move and answers are kept, a look every LOOK seconds; one more as you stop. Nothing while you stand, or
-- while nothing is kept.
local looking = false
local Look
Look = Shy.Clocked("zone: a look at how far you walked", function()
	looking = false
	if kept == 0 then return end
	looked = GetTime()
	if Walked() then Forget() return end
	if Shy.Moving and Shy.Moving() then
		looking = true
		C_Timer.After(Z.LOOK, Look)
	end
end)
Shy:On("SHY_MOVING", function(moving)
	if kept == 0 then return end
	if not moving then
		Look()
	elseif not looking then
		looking = true
		C_Timer.After(Z.LOOK, Look)
	end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", Shy.Clocked("zone: a new zone", function() Forget() end))

if Shy.Memory then
	Shy.Memory.Cache("zone: how near each place is", function() Forget() end, function() return kept end)
end
