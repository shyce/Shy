-- Shy.Zone: finds a zone by its name, and how far away it is.
--
-- The names come from the game (/who, group leaders, chat channels, friends) in your language. A zone has two, its
-- map's and its area's, which differ in some languages. Either works here.
--
--   Shy.Zone.Named(name) -> map            nil if it isn't a zone
--   Shy.Zone.Near(name) -> tier, gap, place
--       tier   HERE (your zone), NEXT (its map comes within NEXT_DOOR yards of you), LAND (your continent), AWAY
--              (another continent) or INSIDE (an instance), all on Shy.Zone. nil if the name is unknown.
--       gap    yards to the edge of its map: 0 in your zone, math.huge if unknown. For sorting, not for showing.
--       place  { tier, gap, name, map, zone (its map's name), land (the continent's name, AWAY only), kind
--              ("dungeon", "raid" or "pvp", INSIDE only) }. Cached: don't change it.
--   Shy.Zone.Inside(name) -> kind          an instance's kind, false if the name is unknown, nil if it's a zone
--   All three return nil for an empty or secret name.
--   Shy.Zone.Forget([quiet])               drops the cached distances. quiet: without firing SHY_ZONE_NEAR.
--
-- Event: SHY_ZONE_NEAR when the cached distances are dropped, because you changed zone or moved WALK yards from where
-- they were measured. Call Near again.

local Shy = Shy

local Z = { HERE = 1, NEXT = 2, LAND = 3, AWAY = 4, INSIDE = 5 }
Shy.Zone = Z
Z.NEXT_DOOR = 400   -- yards
Z.MOST = 300        -- places cached. One more empties the cache.
Z.WALK = 150        -- yards
Z.LOOK = 2          -- seconds between checks of how far you've moved

local FAR = math.huge
local ZONE, CONTINENT = Enum.UIMapType.Zone, Enum.UIMapType.Continent
local CLIMB = 8     -- parent maps tried when looking for your zone

local named, inside   -- name -> zone map, name -> instance kind
local near, kept = {}, 0    -- the cache (name -> place), and its size
local mine            -- your zone and position when the cache was filled
local looked = -math.huge   -- when Walked was last checked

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
	-- Sorted, so a name that two maps share always finds the same one.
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
	-- Zones the game has and our data doesn't.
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

-- The zone a map is in: itself, or the first parent that's a zone.
local function ZoneOf(map)
	for _ = 1, CLIMB do
		local info = map and Shy.MapInfo(map)
		if not info then return nil end
		if info.mapType == ZONE then return map end
		map = info.parentMapID
	end
end

-- The name of a zone's continent.
local function LandOf(map)
	local info = Shy.MapInfo(map)
	local parent = info and Shy.MapInfo(info.parentMapID)
	return parent and parent.mapType == CONTINENT and parent.name or nil
end

local function Mine()
	if not mine then
		-- true: not this frame's cached position, which may still be in the zone you left.
		local map = Shy.HereOn(true)
		local continent, north, west = Shy.Here()
		mine = { map = ZoneOf(map), continent = continent, north = north, west = west }
	end
	return mine
end

-- How far `at` is outside the range that starts at `from` and is `span` long (it can be negative). 0 if it's inside.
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

local function Forget(quiet)
	local had = kept > 0
	wipe(near)
	kept, mine = 0, nil
	if had and quiet ~= true then Shy:Fire("SHY_ZONE_NEAR") end
end
Z.Forget = Forget

-- Whether you've moved far enough to measure again: WALK yards, or to another continent. Shy.Here gives nothing in an
-- instance, so moving inside one doesn't count.
local function Walked()
	if not mine then return false end
	local continent, north, west = Shy.Here()
	if continent ~= mine.continent then return true end
	if not (north and mine.north) then return false end
	local dn, dw = north - mine.north, west - mine.west
	return dn * dn + dw * dw > Z.WALK * Z.WALK
end

-- Checks again in LOOK seconds, while you're moving and something is cached.
local looking = false
local Look
local function Watch()
	if looking or kept == 0 or not Shy.Moving() then return end
	looking = true
	C_Timer.After(Z.LOOK, Look)
end
Look = Shy.Clocked("zone: a look at how far you walked", function()
	looking = false
	if kept == 0 then return end
	looked = GetTime()
	if Walked() then Forget() end
	Watch()   -- a SHY_ZONE_NEAR listener may have filled the cache again
end)
Shy:On("SHY_MOVING", function(moving)
	if moving then Watch() else Look() end
end)

function Z.Near(name)
	if not Readable(name) then return nil end
	-- GetTime doesn't change within a frame, so a whole list is measured from one position.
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
		Watch()
	end
	return place.tier, place.gap, place
end

local events = CreateFrame("Frame")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", Shy.Clocked("zone: a new zone", function() Forget() end))

if Shy.Memory then
	Shy.Memory.Cache("zone: how near each place is", function() Forget() end, function() return kept end)
end
