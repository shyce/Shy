-- The places that matter on a map, each kind with its own switch: flight points (those not yet found
-- faded, with whose they are; one you know says how long the flight there takes from the one nearest you, and
-- lights its way), dungeon entrances (the hover with the levels the Group Finder suggests and what
-- the dungeon journal has of it; a click goes in: the window turns to its dungeons, on that one). Every door
-- wears the family's painted way in, a stone arch with a light inside, lit for one at your level: at the game's
-- own entrance where its map has one, else at the journal's door (Journal.Door: ShyQuest's word for it), on its
-- zone's map and on the continent's. Town services (ShyQuest's, a click puts one on your route), points of
-- interest, and the ways to other maps (a click goes there).

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI

-- A picture's side by what it marks, so what is drawn of it is its class's size (ns.MarkSide): a point of interest
-- from the minimap's icon sheet or a town service, a flight master, the place a guard pointed out, a door.
local DRAWN = { glyph = ns.MarkSide("glyph"), flight = ns.MarkSide("flight"), way = ns.MarkSide("way"), door = ns.MarkSide("door") }
local MOST = 30             -- no atlas of the game's is drawn larger than this
-- A dungeon's door: a stone arch with a light inside, a raid's darker and horned; one away from your level
-- stands paler.
local DOOR = { pale = 0.62 }
local ASKED = 3            -- seconds after picking a gossip choice that a place it marks opens the map

local NONE = {}
local pools = {}            -- kind -> pins
local shown = {}            -- kind -> how many are up
local stood = {}            -- scratch set of dungeon instance maps placed by the game's own entrances

-- A flight point you know: the flight there from the one you know nearest you (ShyWay's flights), how long
-- it takes and how many stops it makes, the way it flies lit on the map. One not yet found says so.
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

local function FlightTip(pin)
	local content = { title = pin.name or "" }
	local rows = {}
	local flight = Shy.Way.Flight
	if pin.text then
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

-- A town service: who they are and what they do; a click puts them on your route, or takes them off.
local function ServiceTip(pin)
	local quest = Shy.addons.Quest
	local going = quest and quest.Going and quest:Going(pin.map, pin.service.x, pin.service.y)
	UI.Tip(pin, pin.name or "", pin.text, { hints = { { "left", going and "Remove from my route" or "Go here next" } } })
end

local function Tip(pin)
	if pin.node then return FlightTip(pin) end
	if pin.service then return ServiceTip(pin) end
	local hints
	if pin.link then
		hints = { { "left", "Open this map" } }
	elseif pin.goal then
		hints = { { "left", "Lead me there" } }
	elseif pin.dungeon then
		hints = { { "left", "Go in" } }
	end
	local levels, color
	if pin.low then levels, color = ns.Levels(pin.low, pin.high, true) end
	if not levels and not pin.dungeon then
		UI.Tip(pin, pin.name or "", pin.text, { hints = hints })
		return
	end
	local lines = UI.Lines()
	lines:AddLine(pin.name or "")
	if levels then lines:AddLine(levels, color.r, color.g, color.b) end
	if pin.text then lines:AddLine(pin.text) end
	-- A dungeon the journal has: how much is in it, and what of it is yours.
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
			lines:AddLine(("%d of %d quests handed in"):format(done, #quests), C.text[1], C.text[2], C.text[3])
		end
		local wanted = #ns.Dungeons.WantedIn(pin.dungeon)
		if wanted > 0 then
			lines:AddLine(wanted == 1 and "A drop you starred is in here" or ("%d drops you starred are in here"):format(wanted),
				C.alert[1], C.alert[2], C.alert[3])
		end
	end
	UI.Tip(pin, lines, { hints = hints })
end

-- The levels the Group Finder suggests for each dungeon, by its journal entry (the entrances name theirs)
-- and by name: { low, high }. Read once the finder has its activities.
local ranges
local rangesAsked = false   -- a door asked for its levels since the marks were last laid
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

-- Puts the game's pin on a place and has its arrow lead there.
-- Where ShyQuest is loaded the place goes first in the route under its name and the arrow points the way
-- (ShyWay draws it); without it the game's own waypoint arrow leads.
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
		-- In through the door: the window turns to its dungeons, on this one.
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.Sides.Enter(pin.dungeon, pin.x, pin.y)
	end
end

local SVC                   -- forward declaration for shared pin pooling

local function ResetPinIcon(pin)
	if pin._dirtyIcon then
		pin._dirtyIcon = nil
		pin.icon:SetDesaturated(false)
		pin.icon:SetAlpha(1)
		pin.icon:SetVertexColor(1, 1, 1, 1)
		pin.icon:SetTexCoord(0, 1, 0, 1)
	end
end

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
	pin.link, pin.goal, pin.text, pin.low, pin.high, pin.dungeon, pin.node, pin.service = nil, nil, nil, nil, nil, nil, nil, nil
	-- (Out of sight until it is stood: one whose sign the game doesn't have stays so.)
	pin.x, pin.y = nil, nil
	if pin:IsShown() then pin:Hide() end
	ResetPinIcon(pin)
	return pin
end

-- An atlas at its own size, kept within MOST.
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

-- Whether a numbered pin of ShyQuest's route stands on x, y of the map: the pin's badge wears what is there, and
-- nothing is drawn under it.
local function Under(map, x, y)
	local quest = Shy.addons.Quest
	return quest ~= nil and quest.PinOn ~= nil and x ~= nil and quest:PinOn(map, x, y) == true
end

-- A flight point not found yet: faded, and says whose it is.
local function Unfound(pin, neutral, horde)
	pin._dirtyIcon = true
	pin.icon:SetDesaturated(true)
	pin.icon:SetAlpha(0.65)
	pin.text = neutral and UNDISCOVERED_NEUTRAL_FLIGHTPOINT
		or UNDISCOVERED_FACTION_FLIGHTPOINT:format(horde and FACTION_HORDE or FACTION_ALLIANCE)
end

local SIDE = { Alliance = "A", Horde = "H" }

-- A flight master's picture: the family's wing.
local function FlightSign(pin)
	if not pin.winged then
		pin.winged = true
		Shy.Art.Set(pin.icon, "flight")
		pin.icon:SetSize(DRAWN.flight, DRAWN.flight)
		pin:SetSize(DRAWN.flight, DRAWN.flight)
	end
end

-- The game's flight points where its map has them. Where it gives none (this client's zone maps), ShyWay's flight
-- masters on that map: the same pin, its hover and its lit way.
-- Time-sliced under SVC.BUDGET ms when `timed` so cold continent pin creation never hitches or bursts in one frame.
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
			-- (Pale only where you surely lack it. One not read yet, with no flight map opened since, stands whole.)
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

-- Where a door (a map and its shares of it) lies on the map shown: its own map's, or through the world they
-- both lie in (a zone's door on its continent); nil off it.
local function Spot(map, door)
	if door.map == map then return door.x, door.y end
	local world, n0, w0, n1, w1 = View.World(door.map)
	if not world then return nil end
	local x, y = ns.OnMap(map, world, n0 + door.y * (n1 - n0), w0 + door.x * (w1 - w0))
	if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then return x, y end
end

-- A door's pin: the painted way in, a dungeon's or a raid's (kind), bright for one at your level.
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

-- Once its levels are known: pale away from yours.
local function Light(pin)
	local level = UnitLevel("player")
	local yours = not pin.low or (level >= pin.low and (not pin.high or pin.high == 0 or level <= pin.high))
	local light = yours and 1 or DOOR.pale
	if not yours then pin._dirtyIcon = true end
	pin.icon:SetVertexColor(light, light, light, 1)
	pin.icon:SetDesaturated(not yours)
end

-- Every door wears the same picture: the game's own entrances where its map has them, then every other dungeon
-- the journal has, at its door.
local function Dungeons(map)
	wipe(stood)
	local entrances = C_EncounterJournal.GetDungeonEntrancesForMap(map) or NONE
	for i = 1, #entrances do
		local door = entrances[i]
		-- (The journal's dungeon of that name: a click goes in.)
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

-- Where a guard or a city's official pointed you: the one place the game marks for the map shown
-- (the answer to "What do you need directions to?"), drawn from the minimap's icon sheet.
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

-- Town services: ShyQuest's, of the kinds switched on there, drawn as the map's other places. Flight masters and
-- spirit healers are the map's own layers, while they show any here. Each stands on its own place: nothing moves as
-- others come and go.
-- A city has 150 with every kind on, so only those in view and SVC.margin views round it are laid (the window). A
-- pan or a zoom nearing the window's edge (SVC.near views of it left) lays a new window round the view: the services
-- coming into it get a pin, those gone out give theirs back, and one still in keeps its pin as it is.
-- Cold laying is time-sliced under SVC.BUDGET ms and at most SVC.MAKE new frames per turn (viewport pass
-- first, then margin) so cold openings, zooms, pans, and resizes never hitch or burst allocations in one frame.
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

local function BorrowPin(level)
	for kind, pool in pairs(pools) do
		local used = shown[kind] or 0
		local n = #pool
		if n > used and not pool[n]:IsShown() then
			local pin = table.remove(pool)
			pin.winged, pin.door, pin.picture = nil, nil, nil
			ResetPinIcon(pin)
			if pin._level ~= level then
				pin._level = level
				pin:SetFrameLevel(View.Level(level))
			end
			return pin
		end
	end
	return nil
end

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

-- Lays one service pin; returns true if a new frame was created.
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

-- Lays the window round the view on `map`. whole: everything laid anew; timed: yield when SVC.BUDGET ms
-- or SVC.MAKE new pins are spent; fresh: false resumes an in-progress timed pass. Returns true while more turns remain.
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

-- ShyQuest's list for the map, asked a turn ahead of the laying: the first ask of a map gathers it, and that is
-- a frame's work of its own.
local function AskServices(map)
	local quest = Shy.addons.Quest
	if quest and quest.Services then quest:Services(map) end
end

-- Hidden when idle (0 per-frame work); shown only while a timed window pass has remaining services,
-- so continuation runs strictly once per render frame with zero timer allocations.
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

-- A pan, resize, or zoom step: a new time-sliced window once the view nears the edge of the one laid.
local function Window()
	if not SVC.map or SVC.map ~= View.Map() or not View.IsOpen() then return end
	local l, r, t, b = Shy.Maps.Seen(SVC.near)
	if l and (l < SVC.l or r > SVC.r or t < SVC.t or b > SVC.b) then
		SVC.pending = LayWindow(SVC.map, false, true, true) == true
		if SVC.pending then ScheduleWindow() end
	end
end
Shy.Maps.OnPan(Window)

-- on: whether the kind is switched on (none: its own key in the settings).
local KINDS = {
	{ key = "directions", pool = "directions", fill = Directions },
	{ key = "flights", pool = "flights", fill = Flights },
	{ key = "services", clock = "services asked", fill = AskServices, on = function() return Shy.addons.Quest ~= nil end },
	{ key = "services", fill = Services, on = function() return Shy.addons.Quest ~= nil end },
	{ key = "dungeons", pool = "doors", fill = Dungeons },
	{ key = "places", pool = "places", fill = Points },
	{ key = "links", pool = "links", fill = Links },
}
-- (Each kind laid on a clock of its own: the task manager says which one a slow lay was.)
for _, kind in ipairs(KINDS) do kind.fill = Shy.Clocked("maps: places laid, " .. (kind.clock or kind.key), kind.fill) end

-- What the marks say beyond the map and the settings: your level (a door's light) and the flight points you know.
local function Sign()
	local known = 0
	for _ in pairs(Shy.Way.Flights()) do known = known + 1 end
	-- (ShyWay off or on is another sign: its flight points go or come. So is ShyQuest: its town services.)
	return (UnitLevel("player") or 0) * 4096 + known + (Shy.Way.missing and 0.5 or 0) + (Shy.addons.Quest and 0.25 or 0)
end

-- Where ShyQuest's numbered pins stand (nothing is drawn under them: Under).
local function Placed()
	local quest = Shy.addons.Quest
	return quest and quest.PinsSaid and quest:PinsSaid() or 0
end

local run = 0               -- the laying under way: one begun again ends the last
local signed                -- Sign() as the marks were laid
local placed                -- Placed() as they were

-- Lays the first kind, and returns what lays the next (nil once all are in): the view gives each a turn as
-- the map opens.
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
		-- (The level ranges not in yet: the doors' lights are laid again once they are.)
		signed = (ranges or not rangesAsked) and Sign() or nil
		placed = Placed()
		return nil
	end
	if not (map and View.IsOpen()) or C_Map.GetMapDisplayInfo(map) then return Done() end
	local moreKind = nil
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
		local ok, more = pcall(kind.fill, map, true, fresh)
		if not ok then
			moreKind = nil
			geterrorhandler()(more)
		else
			moreKind = more == true and kind or nil
		end
		-- Hide excess pins of this kind as soon as it finishes so subsequent kinds (like services) can BorrowPin them.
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

-- Refreshes a single place kind when an event only affects that kind.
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

-- ... and all of them at once.
local function RefreshNow()
	local more = Refresh()
	while more do more = more() end
end

-- (Each mark on its own place, at every zoom: none stands for another. A zoom out may near the services' window's
-- edge: Window.)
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

-- (Kept while the map is closed: laid again only for another map, or once something of theirs changed.)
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

-- The town services switched on changed (ShyQuest's finder or this map's menu).
Shy:On("SHY_TOWN_SERVICES", function()
	if View.Again(layer) then RefreshNow() end
end)

-- (A part turned off or on while the map is open: ShyQuest's town services, ShyWay's flight points.)
local function Joined()
	if signed ~= Sign() and View.Again(layer) then RefreshNow() end
end
Shy:On("SHY_SLEPT", Joined)
Shy:On("SHY_JOINED", Joined)

-- ShyQuest drew your route again: laid again only where its numbered pins moved, while the map is up.
Shy:On("SHY_QUEST_PLACES", function()
	if View.IsOpen() and placed ~= Placed() and View.Again(layer) then RefreshNow() end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("TAXI_NODE_STATUS_CHANGED")
events:RegisterEvent("AREA_POIS_UPDATED")
events:RegisterEvent("DYNAMIC_GOSSIP_POI_UPDATED")
-- (A loading screen: a dungeon's door may have been learned.)
events:RegisterEvent("PLAYER_ENTERING_WORLD")

-- A choice picked in a talk (the guard's list of places among them) is what a new marked place answers.
local askedAt = 0
local function Asked() askedAt = GetTime() end
hooksecurefunc(C_GossipInfo, "SelectOption", Asked)
hooksecurefunc(C_GossipInfo, "SelectOptionByIndex", Asked)

-- The talk shows itself again after a choice and would cover the map. So the map waits on the talk's own
-- events: a marked place waits for the talk to come back (GOSSIP_SHOW), which ends it, and the map opens
-- once the talk is closed (GOSSIP_CLOSED).
local toOpen, toOpenAt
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
			-- Asking the way is going there: the arrow leads at once.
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
	elseif event == "PLAYER_ENTERING_WORLD" then
		rangesAsked = false
		RefreshKind("doors", 5)
		signed = (ranges or not rangesAsked) and Sign() or nil
	else
		RefreshNow()
	end
end))
