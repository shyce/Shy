-- Pins for flight points, dungeon entrances, town services, points of interest, guard directions and links to other
-- maps. Each kind has a setting.
--
-- Town services come from ShyQuest and flight times from ShyWay, so those need the other addon. A city can have 150
-- services, so they're only created around the view (see SVC).
--
-- A map's pins are created over several frames. See Refresh.

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI

-- Texture sizes (ns.MarkSide). `glyph` is for points of interest and services, `way` for guard directions.
local DRAWN = { glyph = ns.MarkSide("glyph"), flight = ns.MarkSide("flight"), way = ns.MarkSide("way"), door = ns.MarkSide("door") }
local MOST = 30             -- largest size for one of Blizzard's atlases
local DOOR = { pale = 0.62 }   -- brightness of a dungeon that isn't at your level
local ASKED = 3            -- after you ask a guard, seconds to wait for the place to be marked

local NONE = {}
local pools = {}            -- pins by kind. The first `shown[kind]` are in use.
local shown = {}
local stood = {}            -- dungeons that already have a pin at one of Blizzard's entrances, by instance map ID

-- Returns the flight point you know that's closest to you.
local function Nearest(known)
	local continent, north, west = Shy.Here()
	if not continent then return nil end
	local best, least
	for _, stop in ipairs(Shy.Way.Stops()) do
		if stop.by == "flight" and stop.node and known[stop.node] and stop.world == continent then
			local d = (stop.north - north) ^ 2 + (stop.west - west) ^ 2
			if not least or d < least then best, least = stop, d end
		end
	end
	return best
end

local function Count(set)
	local n = 0
	for _ in pairs(set) do n = n + 1 end
	return n
end

-- Shows how long the flight takes from the point nearest you, and draws its path until the mouse leaves the pin.
local function FlightTip(pin)
	local content = { title = pin.name or "" }
	local rows = {}
	local flight = Shy.Way.Flight
	if pin.text then   -- not discovered yet (Unfound)
		rows[1] = { text = pin.text, quiet = true }
	elseif not Shy.Way.missing and flight and flight.Route then
		local known = Shy.Way.Flights()
		local from = Nearest(known)
		if from and from.node == pin.node then
			rows[1] = { glyph = "home", text = "Nearest to you" }
		elseif from then
			local hops = flight.Route(from.node, pin.node, known)
			if hops then
				local seconds, sure = flight.Seconds(from.node, pin.node, known, Count(known))
				rows[#rows + 1] = { glyph = "fly", text = "From " .. (from.name or "?"), name = true,
					right = seconds and ((sure and "" or "about ") .. flight.Clock(seconds)) or nil }
				rows[#rows + 1] = { glyph = "go", text = #hops <= 2 and "Direct" or (#hops - 2 == 1 and "1 stop" or ("%d stops"):format(#hops - 2)) }
				local line = flight.Path(hops)
				if line and ns.Travel then ns.Travel.Light(pin, Shy.Theme.TRAVEL.flight, { { line } }) end
			end
		end
	end
	if #rows > 0 then content.sections = { { rows = rows } } end
	Shy.Hover.Show(pin, content)
end

local function Leave(pin)
	Shy.Hover.Hide(pin)
	if ns.Travel then ns.Travel.Unlight(pin) end
end

local function ServiceTip(pin)
	UI.Tip(pin, pin.name or "", pin.text)
end

local function Tip(pin)
	if pin.node then return FlightTip(pin) end
	if pin.service then return ServiceTip(pin) end
	local levels, color
	if pin.low then levels, color = ns.Levels(pin.low, pin.high, true) end
	if not levels and not pin.dungeon then
		UI.Tip(pin, pin.name or "", pin.text)
		return
	end
	local lines = UI.Lines()
	lines:AddLine(pin.name or "")
	if levels then lines:AddLine(levels, color.r, color.g, color.b) end
	if pin.text then lines:AddLine(pin.text) end
	-- Bosses, your quests and your starred drops, if the dungeon journal has it.
	local book = pin.dungeon and ns.Dungeons.Book(pin.dungeon)
	if book then
		local C = UI.colors
		lines:AddLine(("%d bosses"):format(#book.bosses), C.text[1], C.text[2], C.text[3])
		local quest = Shy.addons.Quest
		local quests = quest and quest.DungeonQuests and quest:DungeonQuests(pin.dungeon)
		if quests and #quests > 0 then
			local done = 0
			for _, one in ipairs(quests) do
				if one.state == "done" then done = done + 1 end
			end
			lines:AddLine(("%d of %d quests turned in"):format(done, #quests), C.text[1], C.text[2], C.text[3])
		end
		local wanted = #ns.Dungeons.WantedIn(pin.dungeon)
		if wanted > 0 then
			lines:AddLine(wanted == 1 and "A drop you starred is in here" or ("%d drops you starred are in here"):format(wanted),
				C.alert[1], C.alert[2], C.alert[3])
		end
	end
	UI.Tip(pin, lines)
end

-- Suggested levels from the Group Finder, as { low, high } by journal instance ID and by name. nil until the Group
-- Finder has loaded its list.
local ranges
local rangesAsked = false   -- the last Refresh needed `ranges`
local function PutRange(list, key, low, high)
	if not (key and key ~= "") then return end
	local have = list[key]
	if have then
		if low < have[1] then have[1] = low end
		if high > have[2] then have[2] = high end
	else
		list[key] = { low, high }
	end
end

local function Ranges()
	if ranges then return ranges end
	local found, any = { journal = {}, name = {} }, false
	for _, category in ipairs(C_LFGList.GetAvailableCategories() or NONE) do
		for _, id in ipairs(C_LFGList.GetAvailableActivities(category) or NONE) do
			local info = C_LFGList.GetActivityInfoTable(id)
			if info and info.mapID and info.mapID > 0 and (info.maxLevelSuggestion or 0) > 0 then
				local low = (info.minLevelSuggestion or 0) > 0 and info.minLevelSuggestion or info.minLevel or 0
				local high = info.maxLevelSuggestion
				local journal = C_EncounterJournal.GetInstanceForGameMap(info.mapID)
				PutRange(found.journal, journal, low, high)
				PutRange(found.name, info.shortName, low, high)
				PutRange(found.name, info.fullName, low, high)
				any = true
			end
		end
	end
	if any then ranges = found end
	return found
end

local function DungeonLevels(door)
	rangesAsked = true
	local all = Ranges()
	local range = all.journal[door.journalInstanceID] or all.name[door.name]
	if range then return range[1], range[2] end
end

-- Leads you to a place. ShyQuest adds it to your route. Without ShyQuest, it sets the game's map pin.
local function Track(goal)
	if not C_Map.CanSetUserWaypointOnMap(goal.map) then
		UIErrorsFrame:AddMessage(MAP_PIN_INVALID_MAP, RED_FONT_COLOR:GetRGBA())
		return
	end
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE)
	local quest = Shy.addons.Quest
	if quest and quest.Go and quest:Go(goal.map, goal.x, goal.y, goal.name) then return end
	Shy.Waypoint.Set(goal.map, goal.x, goal.y, true)
end

local function Click(pin, button)
	if button ~= "LeftButton" then return end
	local quest = Shy.addons.Quest
	if pin.service and quest and quest.Going then
		local service = pin.service
		if quest:Going(pin.map, service.x, service.y) then
			quest:Ungo(pin.map, service.x, service.y)
		else
			PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE)
			quest:Go(pin.map, service.x, service.y, service.name)
		end
		ServiceTip(pin)
	elseif pin.link then
		View.Show(pin.link, "into")
	elseif pin.goal then
		Track(pin.goal)
	elseif pin.dungeon and ns.Sides and ns.Sides.Enter then
		-- Opens the dungeon journal on this dungeon.
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.Sides.Enter(pin.dungeon, pin.x, pin.y)
	end
end

local SVC                   -- town services, set below

-- Pins are shared between kinds, so each reused pin has to be cleaned first. `winged`, `door` and `picture` remember
-- which icon it has, so the same one isn't set twice. `_dirtyIcon` means the icon's color or crop was changed.
local function Clean(pin)
	pin.link, pin.goal, pin.text, pin.low, pin.high, pin.dungeon, pin.node, pin.service = nil, nil, nil, nil, nil, nil, nil, nil
	if pin._dirtyIcon then
		pin._dirtyIcon = nil
		pin.icon:SetDesaturated(false)
		pin.icon:SetAlpha(1)
		pin.icon:SetVertexColor(1, 1, 1, 1)
		pin.icon:SetTexCoord(0, 1, 0, 1)
	end
end

-- Returns the next pin of a kind, hidden. `level` is one of Blizzard's pin frame level types.
local function Take(kind, level)
	local pool = pools[kind]
	if not pool then
		pool = {}
		pools[kind] = pool
	end
	shown[kind] = (shown[kind] or 0) + 1
	local pin = pool[shown[kind]]
	if not pin then
		pin = SVC and table.remove(SVC.spare)
		if pin then
			pin.winged, pin.door, pin.picture = nil, nil, nil
			if pin._level ~= level then
				pin._level = level
				pin:SetFrameLevel(View.Level(level))
			end
		else
			pin = View.Pin(level, 20, Tip, Click)
			pin._level = level
			pin:SetScript("OnLeave", Leave)
			pin.icon:ClearAllPoints()
			pin.icon:SetPoint("CENTER")
		end
		pool[shown[kind]] = pin
	end
	-- View.Stand shows it. A pin with no icon is never placed, so it stays hidden.
	pin.x, pin.y = nil, nil
	if pin:IsShown() then pin:Hide() end
	Clean(pin)
	return pin
end

-- Sets one of Blizzard's atlases, at most MOST in size. Returns false if it doesn't exist.
local function Atlas(pin, name)
	local info = C_Texture.GetAtlasInfo(name)
	if not info then return false end
	pin.icon:SetAtlas(name)
	local w, h = info.width, info.height
	local k = math.min(1, MOST / math.max(w, h, 1))
	pin.icon:SetSize(w * k, h * k)
	pin:SetSize(w * k, h * k)
	return true
end

local function Put(pin, position, name)
	pin.name = name
	local x, y = position:GetXY()
	View.Stand(pin, x, y)
end

-- True if one of ShyQuest's route pins is at this spot. That pin already shows what's there, so skip ours.
local function Under(map, x, y)
	local quest = Shy.addons.Quest
	return quest ~= nil and quest.PinOn ~= nil and x ~= nil and quest:PinOn(map, x, y) == true
end

-- Marks a flight point as undiscovered.
local function Unfound(pin, neutral, horde)
	pin._dirtyIcon = true
	pin.icon:SetDesaturated(true)
	pin.icon:SetAlpha(0.65)
	pin.text = neutral and UNDISCOVERED_NEUTRAL_FLIGHTPOINT
		or UNDISCOVERED_FACTION_FLIGHTPOINT:format(horde and FACTION_HORDE or FACTION_ALLIANCE)
end

local SIDE = { Alliance = "A", Horde = "H" }

local function FlightSign(pin)
	if not pin.winged then
		pin.winged = true
		Shy.Art.Set(pin.icon, "flight")
		pin.icon:SetSize(DRAWN.flight, DRAWN.flight)
		pin:SetSize(DRAWN.flight, DRAWN.flight)
	end
end

-- Flight points from the game, or from ShyWay's data on maps where the game returns none (this client's zone maps).
--
-- With `timed`, it stops after SVC.BUDGET milliseconds and returns true. Call it again with fresh = false to go on.
-- FLT is where it left off: `at` is the next index, and `useStops` means `nodes` is ShyWay's list.
local FLT = { map = nil, nodes = nil, at = nil, drawn = 0, useStops = false, side = nil }
local function Flights(map, timed, fresh)
	local resuming = timed and fresh == false
	if resuming and (FLT.at == nil or FLT.map ~= map) then return false end
	local from = timed and debugprofilestop() or nil
	if not resuming then
		FLT.map, FLT.at, FLT.drawn, FLT.useStops = map, 1, 0, false
		if C_TaxiMap.ShouldMapShowTaxiNodes(map) then
			FLT.nodes = C_TaxiMap.GetTaxiNodesForMap(map) or NONE
		else
			FLT.nodes = NONE
		end
		if #FLT.nodes == 0 then
			FLT.useStops = true
			FLT.nodes = Shy.Way.Stops()
			FLT.side = SIDE[UnitFactionGroup("player")]
		end
	end
	local list, total = FLT.nodes, #(FLT.nodes or NONE)
	local i = FLT.at or 1
	if not FLT.useStops then
		while i <= total do
			local node = list[i]
			if ns.Ours(node) and node.atlasName then
				FLT.drawn = FLT.drawn + 1
				if not Under(map, node.position:GetXY()) then
					local pin = Take("flights", "PIN_FRAME_LEVEL_FLIGHT_POINT")
					FlightSign(pin)
					if node.isUndiscovered then
						Unfound(pin, node.faction == Enum.FlightPathFaction.Neutral, node.faction == Enum.FlightPathFaction.Horde)
					end
					pin.node = node.nodeID
					Put(pin, node.position, node.name)
					if timed and debugprofilestop() - from >= SVC.BUDGET then
						FLT.at = i + 1
						return true
					end
				end
			end
			i = i + 1
		end
		if FLT.drawn == 0 then
			FLT.useStops = true
			FLT.nodes = Shy.Way.Stops()
			FLT.side = SIDE[UnitFactionGroup("player")]
			list, total, i = FLT.nodes, #(FLT.nodes or NONE), 1
		else
			FLT.at, FLT.nodes = nil, nil
			return false
		end
	end
	local side = FLT.side
	while i <= total do
		local stop = list[i]
		if stop.by == "flight" and stop.node and stop.map == map and stop.x and (stop.whose == "" or stop.whose == side)
			and not Under(map, stop.x, stop.y) then
			local pin = Take("flights", "PIN_FRAME_LEVEL_FLIGHT_POINT")
			FlightSign(pin)
			-- FlightNew is only true if you surely don't have it. We can't tell until you've opened a flight map.
			if Shy.Way.FlightNew(stop.node) then Unfound(pin, stop.whose == "", stop.whose == "H") end
			pin.node, pin.name = stop.node, stop.name
			View.Stand(pin, stop.x, stop.y)
			if timed and debugprofilestop() - from >= SVC.BUDGET then
				FLT.at = i + 1
				return true
			end
		end
		i = i + 1
	end
	FLT.at, FLT.nodes = nil, nil
	return false
end

-- Returns a door's position on `map`, converted if the door is on another map. nil if it's outside.
local function Spot(map, door)
	if door.map == map then return door.x, door.y end
	local world, n0, w0, n1, w1 = View.World(door.map)
	if not world then return nil end
	local x, y = ns.OnMap(map, world, n0 + door.y * (n1 - n0), w0 + door.x * (w1 - w0))
	if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

local function Door(kind)
	local pin = Take("doors", "PIN_FRAME_LEVEL_AREA_POI")
	kind = kind == "raid" and kind or "dungeon"
	if pin.door ~= kind then
		pin.door = kind
		Shy.Art.Set(pin.icon, kind)
		pin.icon:SetSize(DRAWN.door, DRAWN.door)
		pin:SetSize(DRAWN.door, DRAWN.door)
	end
	return pin
end

-- Dims a door that isn't at your level. Set pin.low and pin.high first.
local function Light(pin)
	local level = UnitLevel("player")
	local yours = not pin.low or (level >= pin.low and (not pin.high or pin.high == 0 or level <= pin.high))
	local light = yours and 1 or DOOR.pale
	if not yours then pin._dirtyIcon = true end
	pin.icon:SetVertexColor(light, light, light, 1)
	pin.icon:SetDesaturated(not yours)
end

-- Entrances from the game first, then the dungeons it doesn't list, from our journal.
local function Dungeons(map)
	wipe(stood)
	local entrances = C_EncounterJournal.GetDungeonEntrancesForMap(map) or NONE
	for i = 1, #entrances do
		local door = entrances[i]
		local dungeon = ns.Dungeons and ns.Dungeons.ByName and ns.Dungeons.ByName(door.name) or nil
		if dungeon then stood[dungeon] = true end
		if not Under(map, door.position:GetXY()) then
			local raid = door.atlasName and door.atlasName:find("Raid", 1, true)
			local pin = Door(raid and "raid" or "dungeon")
			pin.text = door.description ~= "" and door.description or nil
			pin.low, pin.high = DungeonLevels(door)
			pin.dungeon = dungeon
			if pin.dungeon and not pin.low then
				local one = Shy.Instances.ByMap(pin.dungeon)
				pin.low, pin.high = one.low, one.high
			end
			Light(pin)
			Put(pin, door.position, door.name)
		end
	end
	local J, journal = ns.Dungeons, ns.Journal
	if not (J and journal and journal.Door) then return end
	local list = J.List()
	for i = 1, #list do
		local one = list[i]
		local door = not stood[one.map] and journal.Door(one.map)
		local x, y
		if door then x, y = Spot(map, door) end
		if x and not Under(map, x, y) then
			local pin = Door(one.kind)
			pin.dungeon, pin.low, pin.high, pin.name = one.map, one.low, one.high, one.name
			Light(pin)
			View.Stand(pin, x, y)
		end
	end
end

local function Points(map)
	for _, id in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(map) or NONE) do
		local info = C_AreaPoiInfo.GetAreaPOIInfo(map, id)
		if info then
			local pin = Take("places", "PIN_FRAME_LEVEL_AREA_POI")
			local drawn = false
			if info.atlasName then
				drawn = Atlas(pin, info.atlasName)
			elseif info.textureIndex then
				local x1, x2, y1, y2 = C_Minimap.GetPOITextureCoords(info.textureIndex)
				if x1 then
					pin._dirtyIcon = true
					pin.icon:SetTexture("Interface\\Minimap\\POIIcons")
					pin.icon:SetTexCoord(x1, x2, y1, y2)
					pin.icon:SetSize(DRAWN.glyph, DRAWN.glyph)
					pin:SetSize(DRAWN.glyph, DRAWN.glyph)
					drawn = true
				end
			end
			if drawn then
				pin.text = info.description ~= "" and info.description or nil
				pin.link = info.linkedUiMapID
				Put(pin, info.position, info.name)
			end
		end
	end
end

local function Links(map)
	for _, link in ipairs(C_Map.GetMapLinksForMap(map) or NONE) do
		local pin = Take("links", "PIN_FRAME_LEVEL_MAP_LINK")
		if link.atlasName and Atlas(pin, link.atlasName) then
			pin.link = link.linkedUiMapID
			Put(pin, link.position, link.name)
		end
	end
end

-- The place a guard marked when you asked for directions. The game only keeps one per map.
local function Directions(map)
	local id = C_GossipInfo.GetPoiForUiMapID(map)
	local info = id and C_GossipInfo.GetPoiInfo(map, id)
	if not info then return end
	local x1, x2, y1, y2 = C_Minimap.GetPOITextureCoords(info.textureIndex)
	if not x1 then return end
	local pin = Take("directions", "PIN_FRAME_LEVEL_ACTIVE_QUEST")
	pin._dirtyIcon = true
	pin.icon:SetTexture("Interface\\Minimap\\POIIcons")
	pin.icon:SetTexCoord(x1, x2, y1, y2)
	pin.icon:SetSize(DRAWN.way, DRAWN.way)
	pin:SetSize(DRAWN.way, DRAWN.way)
	local x, y = info.position:GetXY()
	local g = pin._goal
	if not g then
		g = {}
		pin._goal = g
	end
	g.map, g.x, g.y, g.name = map, x, y, info.name
	pin.goal = g
	Put(pin, info.position, info.name)
end

-- Town services
--
-- Only services in or near the view get a pin. That area ("the window") goes `margin` views past each edge. When the
-- view gets within `near` views of the window's edge, the window moves: new services get a pin, services left outside
-- give theirs back, and the rest keep the one they have.
--
-- One turn stops after BUDGET milliseconds or MAKE new frames. The first pass does what's in view, the second the rest.
--
--   pins, spare       pins in use, by service, and pins to reuse
--   map               the map the window is on, or false
--   l, r, t, b        the window's edges
--   vl, vr, vt, vb    the view's edges when the window was placed
--   list, at, pass    where an unfinished turn left off
--   pending, runner   true while the window needs more turns, and the frame that runs them
--   flights           flight pins are shown, so flight masters are skipped here
SVC = { margin = 0.4, near = 0.18, BUDGET = 2, MAKE = 8, pins = {}, spare = {}, map = false, l = 0, r = 0, t = 0, b = 0,
	vl = 0, vr = 0, vt = 0, vb = 0, at = nil, pass = 1, list = nil, flights = false, pending = false, runner = nil }

local function Release(service)
	local pin = SVC.pins[service]
	SVC.pins[service] = nil
	pin:Hide()
	pin.service = nil
	SVC.spare[#SVC.spare + 1] = pin
end

local function ReleaseServices()
	for service in pairs(SVC.pins) do Release(service) end
	SVC.map, SVC.at, SVC.list, SVC.pass, SVC.pending = false, nil, nil, 1, false
	if SVC.runner then SVC.runner:Hide() end
end

-- Takes an unused pin from another kind's pool, or returns nil.
local function BorrowPin(level)
	for kind, pool in pairs(pools) do
		local used = shown[kind] or 0
		local n = #pool
		if n > used and not pool[n]:IsShown() then
			local pin = table.remove(pool)
			pin.winged, pin.door, pin.picture = nil, nil, nil
			Clean(pin)
			if pin._level ~= level then
				pin._level = level
				pin:SetFrameLevel(View.Level(level))
			end
			return pin
		end
	end
	return nil
end

-- Returns a pin, and true if it had to be created.
local function ServicePin()
	local pin = table.remove(SVC.spare) or BorrowPin("PIN_FRAME_LEVEL_AREA_POI")
	if not pin then
		pin = View.Pin("PIN_FRAME_LEVEL_AREA_POI", 20, Tip, Click)
		pin._level = "PIN_FRAME_LEVEL_AREA_POI"
		pin:SetScript("OnLeave", Leave)
		pin.icon:ClearAllPoints()
		pin.icon:SetPoint("CENTER")
		return pin, true
	end
	return pin, false
end

local function HasFlights()
	for i = 1, shown.flights or 0 do
		if pools.flights[i].x then return true end
	end
	return false
end

-- Returns true if it had to create a frame.
local function PlaceService(map, one)
	local pin, made = ServicePin()
	if pin.picture ~= one.kind then
		pin.picture = one.kind
		if not Shy.Art.Set(pin.icon, one.kind) then UI.Mipped(pin.icon, one.picture) end
		pin.icon:SetSize(DRAWN.glyph, DRAWN.glyph)
		pin:SetSize(DRAWN.glyph, DRAWN.glyph)
	end
	pin.service, pin.name, pin.text, pin.map = one, one.name, one.what, map
	SVC.pins[one] = pin
	View.Stand(pin, one.x, one.y)
	return made
end

-- Places the window around the view.
--   whole    remove every pin first
--   timed    stop when the turn's budget is used up. Returns true if there's more to do.
--   fresh    false continues an unfinished timed turn
local function LayServices(map, whole, timed, fresh)
	local quest = Shy.addons.Quest
	if not (map and quest and quest.Services) then
		if whole then ReleaseServices() end
		return false
	end
	local resuming = timed and not whole and fresh == false
	if resuming and (SVC.at == nil or SVC.map ~= map) then return false end
	if whole then ReleaseServices() end
	local from = timed and debugprofilestop() or nil
	if not resuming then
		local l, r, t, b = Shy.Maps.Seen(SVC.margin)
		if not l then l, r, t, b = -math.huge, math.huge, -math.huge, math.huge end
		local vl, vr, vt, vb = Shy.Maps.Seen(0)
		if not vl then vl, vr, vt, vb = l, r, t, b end
		SVC.map, SVC.l, SVC.r, SVC.t, SVC.b = map, l, r, t, b
		SVC.vl, SVC.vr, SVC.vt, SVC.vb = vl, vr, vt, vb
		for service in pairs(SVC.pins) do
			if service.x < l or service.x > r or service.y < t or service.y > b then Release(service) end
		end
		SVC.flights = HasFlights()
		SVC.list = quest:Services(map)
		SVC.at, SVC.pass = 1, timed and 1 or 2
	end
	local list = SVC.list
	if not list then
		SVC.at = nil
		return false
	end
	local flights = SVC.flights
	local placedCount, madeCount = 0, 0
	local total = #list
	while SVC.pass <= 2 do
		local pass = SVC.pass
		local l, r, t, b = SVC.l, SVC.r, SVC.t, SVC.b
		if pass == 1 then l, r, t, b = SVC.vl, SVC.vr, SVC.vt, SVC.vb end
		local i = SVC.at or 1
		while i <= total do
			local one = list[i]
			if not SVC.pins[one] and one.x >= l and one.x <= r and one.y >= t and one.y <= b and one.picture
				and not (ns.OWN_SERVICES[one.kind] and (one.kind ~= "flight" or flights or not T.db.flights))
				and not Under(map, one.x, one.y) then
				local made = PlaceService(map, one)
				placedCount = placedCount + 1
				if made then madeCount = madeCount + 1 end
				if timed and ((made and (madeCount >= SVC.MAKE or debugprofilestop() - from >= SVC.BUDGET))
					or (placedCount % 16 == 0 and debugprofilestop() - from >= SVC.BUDGET)) then
					SVC.at = i + 1
					return true
				end
			end
			i = i + 1
		end
		SVC.pass, SVC.at = pass + 1, 1
	end
	SVC.at, SVC.list, SVC.pass = nil, nil, 1
	return false
end
local LayWindow = Shy.Clocked("maps: places laid, services' window", LayServices)

local function Services(map, timed, fresh)
	return LayServices(map, fresh ~= false, timed, fresh)
end

-- The first call for a map is slow because ShyQuest builds and caches the list. It runs as a separate step (KINDS).
local function AskServices(map)
	local quest = Shy.addons.Quest
	if quest and quest.Services then quest:Services(map) end
end

-- OnUpdate of SVC.runner, one turn per frame. The runner is hidden when there's nothing left.
local function ResumeWindow(self)
	if not (SVC.pending and SVC.map and SVC.map == View.Map() and View.IsOpen()) then
		SVC.pending = false
		self:Hide()
		return
	end
	SVC.pending = LayWindow(SVC.map, false, true, false) == true
	if not SVC.pending then self:Hide() end
end

local function ScheduleWindow()
	if not SVC.runner then
		local f = CreateFrame("Frame")
		f:Hide()
		f:SetScript("OnUpdate", ResumeWindow)
		SVC.runner = f
	end
	SVC.runner:Show()
end

-- Runs on every pan, zoom and resize step. Moves the window if the view is close to its edge.
local function Window()
	if not SVC.map or SVC.map ~= View.Map() or not View.IsOpen() then return end
	local l, r, t, b = Shy.Maps.Seen(SVC.near)
	if l and (l < SVC.l or r > SVC.r or t < SVC.t or b > SVC.b) then
		SVC.pending = LayWindow(SVC.map, false, true, true) == true
		if SVC.pending then ScheduleWindow() end
	end
end
Shy.Maps.OnPan(Window)

-- The kinds in the order they're created. `on` replaces the setting named by `key`. RefreshKind uses the indexes.
local KINDS = {
	{ key = "directions", pool = "directions", fill = Directions },
	{ key = "flights", pool = "flights", fill = Flights },
	{ key = "services", clock = "services asked", fill = AskServices, on = function() return Shy.addons.Quest ~= nil end },
	{ key = "services", fill = Services, on = function() return Shy.addons.Quest ~= nil end },
	{ key = "dungeons", pool = "doors", fill = Dungeons },
	{ key = "places", pool = "places", fill = Points },
	{ key = "links", pool = "links", fill = Links },
}
for _, kind in ipairs(KINDS) do kind.fill = Shy.Clocked("maps: places laid, " .. (kind.clock or kind.key), kind.fill) end

-- Returns a number that changes when the pins have to be redone: your level, the flight points you know, and whether
-- ShyWay and ShyQuest are on.
local function Sign()
	local known = 0
	for _ in pairs(Shy.Way.Flights()) do known = known + 1 end
	return (UnitLevel("player") or 0) * 4096 + known + (Shy.Way.missing and 0.5 or 0) + (Shy.addons.Quest and 0.25 or 0)
end

-- Returns a number that changes when ShyQuest's route pins move (Under).
local function Placed()
	local quest = Shy.addons.Quest
	return quest and quest.PinsSaid and quest:PinsSaid() or 0
end

local run = 0               -- goes up with every Refresh, which stops the previous one
local signed                -- Sign() and Placed() when the pins were last finished
local placed

-- Creates all pins for the map, one step per call. Does the first step and returns a function for the next, or nil
-- when it's finished. The view calls that function over the following frames.
local function Refresh()
	local map = View.Map()
	wipe(shown)
	ReleaseServices()
	rangesAsked = false
	run = run + 1
	local mine, at = run, 0
	local function Done()
		for kind, pool in pairs(pools) do
			for i = (shown[kind] or 0) + 1, #pool do pool[i]:Hide() end
		end
		-- nil if the dungeon levels hadn't loaded yet, so the next opening tries again.
		signed = (ranges or not rangesAsked) and Sign() or nil
		placed = Placed()
		return nil
	end
	if not (map and View.IsOpen()) or C_Map.GetMapDisplayInfo(map) then return Done() end
	local moreKind = nil   -- the kind that stopped partway
	local function Next()
		if mine ~= run then return nil end
		local kind = moreKind
		if not kind then
			repeat
				at = at + 1
				kind = KINDS[at]
			until not kind or (kind.on and kind.on() or not kind.on and T.db[kind.key])
		end
		if not kind then return Done() end
		local fresh = moreKind ~= kind
		-- An event may have run RefreshKind for it already. Start over, or it would get every pin twice.
		if fresh and kind.pool then shown[kind.pool] = 0 end
		local ok, more = pcall(kind.fill, map, true, fresh)
		if not ok then
			moreKind = nil
			geterrorhandler()(more)
		else
			moreKind = more == true and kind or nil
		end
		-- Hide what's left over now, so the services can borrow those pins (BorrowPin).
		if not moreKind and kind.pool then
			local pool = pools[kind.pool]
			if pool then
				for i = (shown[kind.pool] or 0) + 1, #pool do pool[i]:Hide() end
			end
		end
		return Next
	end
	return Next()
end

-- Redoes one kind, all at once. `kindIndex` is its place in KINDS.
local function RefreshKind(poolKey, kindIndex)
	local map = View.Map()
	if not (map and View.IsOpen()) or C_Map.GetMapDisplayInfo(map) then return end
	local kind = KINDS[kindIndex]
	shown[poolKey] = 0
	if kind.on and kind.on() or not kind.on and T.db[kind.key] then
		local ok, err = pcall(kind.fill, map)
		if not ok then geterrorhandler()(err) end
	end
	local pool = pools[poolKey]
	if pool then
		for i = (shown[poolKey] or 0) + 1, #pool do pool[i]:Hide() end
	end
end

-- Runs a whole Refresh in one go.
local function RefreshNow()
	local more = Refresh()
	while more do more = more() end
end

-- After a zoom, places the pins again so they keep their size on screen.
local function Restand()
	for kind, pool in pairs(pools) do
		for i = 1, shown[kind] or 0 do
			local pin = pool[i]
			if pin:IsShown() then View.Stand(pin, pin.x, pin.y) end
		end
	end
	for _, pin in pairs(SVC.pins) do View.Stand(pin, pin.x, pin.y) end
	Window()
end

-- `keep` leaves the pins as they are while the map is closed. They're only redone on opening if Kept returns false.
local layer = ns.Layer({
	id = "places",
	later = true,
	keep = true,
	Kept = function() return signed ~= nil and signed == Sign() and placed == Placed() end,
	Map = Refresh,
	Scale = Restand,
	Use = function(on) if not on then RefreshNow() end end,
})

ns.OnApply(function()
	if View.Again(layer) then RefreshNow() end
end)

-- Someone switched a kind of town service on or off.
Shy:On("SHY_TOWN_SERVICES", function()
	if View.Again(layer) then RefreshNow() end
end)

-- One of our addons was turned on or off.
local function Joined()
	if signed ~= Sign() and View.Again(layer) then RefreshNow() end
end
Shy:On("SHY_SLEPT", Joined)
Shy:On("SHY_JOINED", Joined)

-- ShyQuest redrew your route. Only matters if its pins moved.
Shy:On("SHY_QUEST_PLACES", function()
	if View.IsOpen() and placed ~= Placed() and View.Again(layer) then RefreshNow() end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("TAXI_NODE_STATUS_CHANGED")
events:RegisterEvent("AREA_POIS_UPDATED")
events:RegisterEvent("DYNAMIC_GOSSIP_POI_UPDATED")
-- Walking into a dungeon teaches us where its door is.
events:RegisterEvent("PLAYER_ENTERING_WORLD")
-- Entrances are dimmed by your level.
events:RegisterEvent("PLAYER_LEVEL_UP")

local function Doors()
	rangesAsked = false
	RefreshKind("doors", 5)
	signed = (ranges or not rangesAsked) and Sign() or nil
end

-- When you last picked a gossip option. If a place gets marked soon after, you asked a guard for directions.
local askedAt = 0
local function Asked() askedAt = GetTime() end
hooksecurefunc(C_GossipInfo, "SelectOption", Asked)
hooksecurefunc(C_GossipInfo, "SelectOptionByIndex", Asked)

-- After you ask a guard, the gossip window opens again and would cover the map. So wait for that (GOSSIP_SHOW), close
-- it, and open the map when it's gone (GOSSIP_CLOSED).
local toOpen, toOpenAt   -- the map ID to open, and when you asked
events:RegisterEvent("GOSSIP_SHOW")
events:RegisterEvent("GOSSIP_CLOSED")
events:SetScript("OnEvent", Shy.Clocked("places: game event", function(_, event)
	if event == "GOSSIP_SHOW" or event == "GOSSIP_CLOSED" then
		local map = toOpen
		if map and GetTime() - toOpenAt > ASKED then
			toOpen = nil
			map = nil
		end
		if not map then return end
		if event == "GOSSIP_SHOW" then
			C_GossipInfo.CloseGossip()
		else
			toOpen = nil
			Shy.Maps.Open(map)
		end
		return
	end
	if event == "DYNAMIC_GOSSIP_POI_UPDATED" and T.db.directions and T.db.on
		and GetTime() - askedAt <= ASKED and not InCombatLockdown() then
		local map = C_Map.GetBestMapForUnit("player")
		local id = map and C_GossipInfo.GetPoiForUiMapID(map)
		local info = id and C_GossipInfo.GetPoiInfo(map, id)
		if info then
			askedAt = 0
			toOpen, toOpenAt = map, GetTime()
			local x, y = info.position:GetXY()
			Track({ map = map, x = x, y = y, name = info.name })
		end
	end
	if not View.Again(layer) then return end
	if event == "AREA_POIS_UPDATED" then
		RefreshKind("places", 6)
	elseif event == "DYNAMIC_GOSSIP_POI_UPDATED" then
		RefreshKind("directions", 1)
	elseif event == "TAXI_NODE_STATUS_CHANGED" then
		local hadFlights = HasFlights()
		RefreshKind("flights", 2)
		signed = (ranges or not rangesAsked) and Sign() or nil
		if hadFlights ~= HasFlights() then
			local map = View.Map()
			if map and not C_Map.GetMapDisplayInfo(map) then
				SVC.pending = LayWindow(map, true, true, true) == true
				if SVC.pending then ScheduleWindow() end
			end
		end
	elseif event == "PLAYER_LEVEL_UP" then
		-- UnitLevel can still return the old level when this event fires.
		C_Timer.After(0.2, function() if View.IsOpen() then Doors() end end)
	else
		Doors()
	end
end))
