-- The places that matter on a map, each kind with its own switch: flight points (those not yet found
-- faded, with whose they are; one you know says how long the flight there takes from the one nearest you, and
-- lights its way), dungeon entrances (the hover with the levels the Group Finder suggests and what
-- the dungeon journal has of it; a click goes in: the window turns to its dungeons, on that one). Every door
-- wears the game's swirling sign of a way in, lit for one at your level: at the game's own entrance where its
-- map has one, else at the journal's door (Journal.Door: ShyQuest's word for it), on its zone's map and on the
-- continent's. Town services (ShyQuest's, a click puts one on your route), points of interest, and the ways to
-- other maps (a click goes there).

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI

local POI = 18              -- a point of interest drawn from the minimap's icon sheet
local MOST = 30             -- no place's icon is drawn larger than this
local DIRECTIONS = 26       -- the place a guard pointed out
-- A dungeon's door: the game's own swirling way in (its dungeon and raid signs, the ones its newer maps wear),
-- turning slowly, quicker under the mouse; one away from your level stands paler.
local DOOR = { size = 30, turn = 14, quick = 3.5, pale = 0.62, sign = { dungeon = "Dungeon", raid = "Raid" } }
local ASKED = 3            -- seconds after picking a gossip choice that a place it marks opens the map

local pools = {}            -- kind -> pins
local shown = {}            -- kind -> how many are up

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

-- Town marks that sit on one another (flight points and services) are one: the first of them on its own place, how
-- many at its corner, until the zoom has them clear of each other. Nothing moves. Worked out again only once the zoom
-- has moved GROUP.step from where it was last. A click on one zooms in until they part; where the map can't go deep
-- enough for that, it fans them out round their spot instead (FAN), each its own mark with a fine line back to where
-- it stands. A click on the map, a zoom or another map folds them again.
local GROUP = { kinds = { "flights", "services" }, near = 1.15, step = 0.04, deeper = 1.3 }   -- near: a mark's width, apart
local FAN = { ring = 1.35, each = 1.3, thick = 1.5, alpha = 0.7 }   -- ring: least radius, each: room per mark (marks)
local grouped = { s = nil }
local fan = nil             -- the marks fanned out: { lead, members, s }
local fanSheet              -- their lines, on the canvas
local Group, Badge          -- (below)

-- How near two marks may stand at this zoom before they're one (art units).
local function Reach()
	return POI * GROUP.near * View.Grow() / View.Scale()
end

-- Each one here once, with what they do (one person may do two jobs).
local function GroupTip(pin)
	local names, does = {}, {}
	for _, one in ipairs(pin.group) do
		local name = one.name or ""
		if not does[name] then
			names[#names + 1] = name
			does[name] = {}
		end
		if one.text and one.text ~= name then does[name][#does[name] + 1] = one.text end
	end
	local lines = UI.Lines()
	lines:AddLine(#names == 1 and names[1] or ("%d here"):format(#names))
	local C = UI.colors
	for _, name in ipairs(names) do
		local what = table.concat(does[name], ", ")
		local line = #names == 1 and what or (what ~= "" and (name .. "  \194\183  " .. what) or name)
		if line ~= "" then lines:AddLine(line, C.text[1], C.text[2], C.text[3]) end
	end
	local deep = View.Deep()
	local opens = deep and View.Scale() >= deep * 0.98
	UI.Tip(pin, lines, { hints = { { "left", opens and "Show each" or "Zoom in" } } })
end

-- The marks fanned out folded back: each where it was, joined as the zoom has them (quiet: the map is laid anew,
-- which joins them).
local function Fold(quiet)
	if not fan then return end
	fan = nil
	if fanSheet then
		for _, line in ipairs(fanSheet.lines) do line:Hide() end
	end
	if quiet ~= true then Group(true) end
end

-- A group's marks round its spot, far enough apart to tell and click each, a fine line from each back to the spot.
-- Placed by View.Place, not stood: what they stand for stays where it is.
local function Open(lead)
	local members = lead.group
	if not members then return end
	Fold()
	local w, h = View.Size()
	local s = View.Scale()
	if not fanSheet then
		fanSheet = CreateFrame("Frame", nil, View.Canvas())
		fanSheet:SetAllPoints()
		fanSheet:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_AREA_POI") - 1)
		fanSheet.lines = {}
		-- (A click on the map folds them: the port is ours.)
		View.Port():HookScript("OnMouseDown", Fold)
	end
	fan = { lead = lead, members = members, s = s }
	lead.group = nil
	Badge(lead, nil)
	local size = POI * View.Grow()
	local radius = math.max(size * FAN.ring, #members * size * FAN.each / (2 * math.pi))
	local C = UI.colors.text
	for i, pin in ipairs(members) do
		local angle = math.pi / 2 - (i - 1) * 2 * math.pi / #members
		local x = lead.x + radius * math.cos(angle) / (w * s)
		local y = lead.y - radius * math.sin(angle) / (h * s)
		View.Place(pin, x, y, 1)
		pin:Show()
		local line = fanSheet.lines[i]
		if not line then
			line = fanSheet:CreateLine(nil, "ARTWORK")
			line:SetColorTexture(1, 1, 1, 1)
			fanSheet.lines[i] = line
		end
		line:SetStartPoint("TOPLEFT", fanSheet, lead.x * w, -lead.y * h)
		line:SetEndPoint("TOPLEFT", fanSheet, x * w, -y * h)
		line:SetThickness(FAN.thick / s)
		line:SetVertexColor(C[1], C[2], C[3], FAN.alpha)
		line:Show()
	end
	for i = #members + 1, #fanSheet.lines do fanSheet.lines[i]:Hide() end
end

-- In close enough that the nearest two of them stand apart, at most as deep as the map goes.
local function Part(pin)
	local w, h = View.Size()
	local least = math.huge
	for a = 1, #pin.group - 1 do
		for b = a + 1, #pin.group do
			local one, other = pin.group[a], pin.group[b]
			least = math.min(least, math.sqrt(((other.x - one.x) * w) ^ 2 + ((other.y - one.y) * h) ^ 2))
		end
	end
	local s = View.Scale()
	local want = s * GROUP.deeper * Reach() / math.max(least, 1e-3)
	View.Glide(pin.x, pin.y, math.min(want, View.Deep() or want) / View.Fit())
end

-- A town service: who they are and what they do; a click puts them on your route, or takes them off.
local function ServiceTip(pin)
	local quest = Shy.addons.Quest
	local going = quest and quest.Going and quest:Going(pin.map, pin.service.x, pin.service.y)
	UI.Tip(pin, pin.name or "", pin.text, { hints = { { "left", going and "Remove from my route" or "Go here next" } } })
end

local function Tip(pin)
	if pin.group then return GroupTip(pin) end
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
local function Ranges()
	if ranges then return ranges end
	local found, any = { journal = {}, name = {} }, false
	for _, category in ipairs(C_LFGList.GetAvailableCategories() or {}) do
		for _, id in ipairs(C_LFGList.GetAvailableActivities(category) or {}) do
			local info = C_LFGList.GetActivityInfoTable(id)
			if info and info.mapID and info.mapID > 0 and (info.maxLevelSuggestion or 0) > 0 then
				local low = (info.minLevelSuggestion or 0) > 0 and info.minLevelSuggestion or info.minLevel or 0
				local high = info.maxLevelSuggestion
				local journal = C_EncounterJournal.GetInstanceForGameMap(info.mapID)
				for _, where in ipairs({ { found.journal, journal }, { found.name, info.shortName }, { found.name, info.fullName } }) do
					local list, key = where[1], where[2]
					if key and key ~= "" then
						local have = list[key]
						if have then
							have[1], have[2] = math.min(have[1], low), math.max(have[2], high)
						else
							list[key] = { low, high }
						end
					end
				end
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
	if pin.group then
		Shy.UI.TipHide(pin)
		-- (Deep enough to part them: in. Else they fan out where they are.)
		local deep = View.Deep()
		if deep and View.Scale() >= deep * 0.98 then Open(pin) else Part(pin) end
	elseif pin.service and quest and quest.Going then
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

local function Take(kind, level)
	local pool = pools[kind]
	if not pool then
		pool = {}
		pools[kind] = pool
	end
	shown[kind] = (shown[kind] or 0) + 1
	local pin = pool[shown[kind]]
	if not pin then
		pin = View.Pin(level, 20, Tip, Click)
		pin:SetScript("OnLeave", Leave)
		pin.icon:ClearAllPoints()
		pin.icon:SetPoint("CENTER")
		pool[shown[kind]] = pin
	end
	pin.link, pin.goal, pin.text, pin.low, pin.high, pin.dungeon, pin.node, pin.service = nil, nil, nil, nil, nil, nil, nil, nil
	-- (Out of sight until it is stood: one whose sign the game doesn't have stays so.)
	pin.x, pin.y, pin.group, pin.lead = nil, nil, nil, nil
	pin:Hide()
	pin.icon:SetDesaturated(false)
	pin.icon:SetAlpha(1)
	pin.icon:SetTexCoord(0, 1, 0, 1)
	return pin
end

-- How many a joined mark stands for, at its corner (nil: none).
function Badge(pin, n)
	if not n then
		if pin.count then
			pin.count:Hide()
			pin.countBack:Hide()
		end
		return
	end
	if not pin.count then
		pin.countBack = pin:CreateTexture(nil, "OVERLAY", nil, 1)
		pin.countBack:SetTexture(Shy.MEDIA .. "Glow")
		pin.countBack:SetVertexColor(0, 0, 0, 0.8)
		pin.countBack:SetSize(20, 16)
		pin.countBack:SetPoint("CENTER", pin, "TOPRIGHT", 1, 0)
		pin.count = UI.Words(pin, UI.NameFont(9, "OUTLINE"), nil, { world = true, justify = "CENTER" })
		pin.count:SetDrawLayer("OVERLAY", 2)
		Shy.Theme.Centre(pin.count, pin.countBack)
	end
	pin.count:SetText(("%d"):format(n))
	pin.count:Show()
	pin.countBack:Show()
end

-- The town marks joined at this zoom (GROUP). In a fixed order, each not yet joined takes in every later one within
-- reach of it; it stands for them all where it is, they wait out of sight.
function Group(force)
	local s = View.Scale()
	local w, h = View.Size()
	if not (w and s and s > 0) then return end
	if not force and grouped.s and math.abs(s / grouped.s - 1) <= GROUP.step then return end
	grouped.s = s
	local reach = Reach()
	local list = {}
	for _, kind in ipairs(GROUP.kinds) do
		local pool = pools[kind]
		for i = 1, shown[kind] or 0 do
			local pin = pool[i]
			pin.group, pin.lead = nil, nil
			if pin.x then list[#list + 1] = pin end
		end
	end
	for i, pin in ipairs(list) do
		if not pin.lead then
			pin.lead = pin
			local members
			for j = i + 1, #list do
				local other = list[j]
				if not other.lead and ((other.x - pin.x) * w) ^ 2 + ((other.y - pin.y) * h) ^ 2 < reach * reach then
					members = members or { pin }
					members[#members + 1] = other
					other.lead = pin
				end
			end
			pin.group = members
		end
	end
	for _, pin in ipairs(list) do
		if pin.lead == pin then
			View.Stand(pin, pin.x, pin.y)
		else
			pin:Hide()
		end
		Badge(pin, pin.group and #pin.group)
	end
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

-- A flight point not found yet: faded, and says whose it is.
local function Unfound(pin, neutral, horde)
	pin.icon:SetDesaturated(true)
	pin.icon:SetAlpha(0.65)
	pin.text = neutral and UNDISCOVERED_NEUTRAL_FLIGHTPOINT
		or UNDISCOVERED_FACTION_FLIGHTPOINT:format(horde and FACTION_HORDE or FACTION_ALLIANCE)
end

local FLIGHT = "FlightPath"   -- the game's flight master sign (its map legend's), where the tracking has none
local SIDE = { Alliance = "A", Horde = "H" }

-- The flight master's sign: the minimap tracking's, as the town services wear theirs; else the game's map sign.
local flightFile
local function FlightSign(pin)
	if flightFile == nil then
		flightFile = false
		for index = 1, C_Minimap.GetNumTrackingTypes() do
			local filter = C_Minimap.GetTrackingFilter(index)
			if filter and filter.filterID == Enum.MinimapTrackingFilter.TaxiNode then
				local info = C_Minimap.GetTrackingInfo(index)
				flightFile = info and info.texture or false
			end
		end
	end
	if not flightFile then return Atlas(pin, FLIGHT) end
	pin.icon:SetTexture(flightFile)
	pin.icon:SetSize(POI, POI)
	pin:SetSize(POI, POI)
	return true
end

-- The game's flight points where its map has them. Where it gives none (this client's zone maps), ShyWay's flight
-- masters on that map, in the game's sign: the same pin, its hover and its lit way.
local function Flights(map)
	local drawn = 0
	if C_TaxiMap.ShouldMapShowTaxiNodes(map) then
		for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(map) or {}) do
			if ns.Ours(node) and node.atlasName then
				local pin = Take("flights", "PIN_FRAME_LEVEL_FLIGHT_POINT")
				local atlas = node.textureKit and (node.textureKit .. "-" .. node.atlasName) or node.atlasName
				if Atlas(pin, atlas) then
					if node.isUndiscovered then
						Unfound(pin, node.faction == Enum.FlightPathFaction.Neutral, node.faction == Enum.FlightPathFaction.Horde)
					end
					pin.node = node.nodeID
					Put(pin, node.position, node.name)
					drawn = drawn + 1
				end
			end
		end
	end
	if drawn > 0 then return end
	local side = SIDE[UnitFactionGroup("player")]
	local known = Shy.Way.Flights()
	for _, stop in ipairs(Shy.Way.Stops()) do
		if stop.by == "flight" and stop.node and stop.map == map and stop.x and (stop.whose == "" or stop.whose == side) then
			local pin = Take("flights", "PIN_FRAME_LEVEL_FLIGHT_POINT")
			if FlightSign(pin) then
				if not known[stop.node] then Unfound(pin, stop.whose == "", stop.whose == "H") end
				pin.node, pin.name = stop.node, stop.name
				View.Stand(pin, stop.x, stop.y)
			end
		end
	end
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

-- A door's pin: the swirling sign of a way in, a dungeon's or a raid's (kind), bright for one at your level.
local function Door(kind)
	local pin = Take("doors", "PIN_FRAME_LEVEL_AREA_POI")
	if not pin.portal then
		-- (The swirl turns about its middle: slowly, and quicker while the mouse is on it.)
		pin.portal = pin.icon:CreateAnimationGroup()
		pin.portal:SetLooping("REPEAT")
		pin.portal.turn = pin.portal:CreateAnimation("Rotation")
		pin.portal.turn:SetDegrees(-360)
		pin.portal.turn:SetDuration(DOOR.turn)
		pin:HookScript("OnEnter", function(self)
			if self.portal then self.portal.turn:SetDuration(DOOR.quick) end
		end)
		pin:HookScript("OnLeave", function(self)
			if self.portal then self.portal.turn:SetDuration(DOOR.turn) end
		end)
	end
	pin.icon:SetAtlas(DOOR.sign[kind] or DOOR.sign.dungeon)
	pin.icon:SetSize(DOOR.size, DOOR.size)
	pin.icon:Show()
	pin:SetSize(DOOR.size, DOOR.size)
	return pin
end

-- Once its levels are known: pale away from yours, and turning.
local function Light(pin)
	local level = UnitLevel("player")
	local yours = not pin.low or (level >= pin.low and (not pin.high or pin.high == 0 or level <= pin.high))
	local light = yours and 1 or DOOR.pale
	pin.icon:SetVertexColor(light, light, light, 1)
	pin.icon:SetDesaturated(not yours)
	if not pin.portal:IsPlaying() then pin.portal:Play() end
end

-- Every door wears the same swirl: the game's own entrances where its map has them, then every other dungeon the
-- journal has, at its door.
local function Dungeons(map)
	local stood = {}        -- the dungeons the game's own entrances stand for
	for _, door in ipairs(C_EncounterJournal.GetDungeonEntrancesForMap(map) or {}) do
		local raid = door.atlasName and door.atlasName:find("Raid", 1, true)
		local pin = Door(raid and "raid" or "dungeon")
		pin.text = door.description ~= "" and door.description or nil
		pin.low, pin.high = DungeonLevels(door)
		-- (The journal's dungeon of that name: a click goes in.)
		pin.dungeon = ns.Dungeons and ns.Dungeons.ByName and ns.Dungeons.ByName(door.name) or nil
		if pin.dungeon then stood[pin.dungeon] = true end
		if pin.dungeon and not pin.low then
			local one = Shy.Instances.ByMap(pin.dungeon)
			pin.low, pin.high = one.low, one.high
		end
		Light(pin)
		Put(pin, door.position, door.name)
	end
	local J, journal = ns.Dungeons, ns.Journal
	if not (J and journal and journal.Door) then return end
	for _, one in ipairs(J.List()) do
		local door = not stood[one.map] and journal.Door(one.map)
		local x, y
		if door then x, y = Spot(map, door) end
		if x then
			local pin = Door(one.kind)
			pin.dungeon, pin.low, pin.high, pin.name = one.map, one.low, one.high, one.name
			Light(pin)
			View.Stand(pin, x, y)
		end
	end
end

local function Points(map)
	for _, id in ipairs(C_AreaPoiInfo.GetAreaPOIForMap(map) or {}) do
		local info = C_AreaPoiInfo.GetAreaPOIInfo(map, id)
		if info then
			local pin = Take("places", "PIN_FRAME_LEVEL_AREA_POI")
			local drawn = false
			if info.atlasName then
				drawn = Atlas(pin, info.atlasName)
			elseif info.textureIndex then
				local x1, x2, y1, y2 = C_Minimap.GetPOITextureCoords(info.textureIndex)
				if x1 then
					pin.icon:SetTexture("Interface\\Minimap\\POIIcons")
					pin.icon:SetTexCoord(x1, x2, y1, y2)
					pin.icon:SetSize(POI, POI)
					pin:SetSize(POI, POI)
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
	for _, link in ipairs(C_Map.GetMapLinksForMap(map) or {}) do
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
	pin.icon:SetTexture("Interface\\Minimap\\POIIcons")
	pin.icon:SetTexCoord(x1, x2, y1, y2)
	pin.icon:SetSize(DIRECTIONS, DIRECTIONS)
	pin:SetSize(DIRECTIONS, DIRECTIONS)
	local x, y = info.position:GetXY()
	pin.goal = { map = map, x = x, y = y, name = info.name }
	Put(pin, info.position, info.name)
end

-- Town services: ShyQuest's, of the kinds switched on there, drawn as the map's other places. Flight masters and
-- spirit healers are the map's own layers, while they show any here. Each stands on its own place: nothing moves as
-- others come and go.
local function Services(map)
	local quest = Shy.addons.Quest
	if not (quest and quest.Services) then return end
	-- (Flight points stood on this map: drawn before these, KINDS.)
	local flights = false
	for i = 1, shown.flights or 0 do
		if pools.flights[i].x then flights = true end
	end
	for _, one in ipairs(quest:Services(map)) do
		local own = ns.OWN_SERVICES[one.kind] and (one.kind ~= "flight" or flights or not T.db.flights)
		if one.picture and not own then
			local pin = Take("services", "PIN_FRAME_LEVEL_AREA_POI")
			pin.icon:SetTexture(one.picture)
			pin.icon:SetSize(POI, POI)
			pin:SetSize(POI, POI)
			pin.service, pin.name, pin.text, pin.map = one, one.name, one.what, map
			View.Stand(pin, one.x, one.y)
		end
	end
end

-- on: whether the kind is switched on (none: its own key in the settings).
local KINDS = {
	{ key = "directions", fill = Directions },
	{ key = "flights", fill = Flights },
	{ key = "services", fill = Services, on = function() return Shy.addons.Quest ~= nil end },
	{ key = "dungeons", fill = Dungeons },
	{ key = "places", fill = Points },
	{ key = "links", fill = Links },
}

-- What the marks say beyond the map and the settings: your level (a door's light) and the flight points you know.
local function Sign()
	local known = 0
	for _ in pairs(Shy.Way.Flights()) do known = known + 1 end
	return (UnitLevel("player") or 0) * 4096 + known
end

local run = 0               -- the laying under way: one begun again ends the last
local signed                -- Sign() as the marks were laid

-- Lays the first kind, and returns what lays the next (nil once all are in): the view gives each a turn as
-- the map opens.
local function Refresh()
	local map = View.Map()
	Fold(true)
	wipe(shown)
	rangesAsked = false
	run = run + 1
	local mine, at = run, 0
	local function Done()
		for kind, pool in pairs(pools) do
			for i = (shown[kind] or 0) + 1, #pool do pool[i]:Hide() end
		end
		Group(true)
		-- (The level ranges not in yet: the doors' lights are laid again once they are.)
		signed = (ranges or not rangesAsked) and Sign() or nil
		return nil
	end
	if not (map and View.IsOpen()) or C_Map.GetMapDisplayInfo(map) then return Done() end
	local function Next()
		if mine ~= run then return nil end
		local kind
		repeat
			at = at + 1
			kind = KINDS[at]
		until not kind or (kind.on and kind.on() or not kind.on and T.db[kind.key])
		if not kind then return Done() end
		local ok, err = pcall(kind.fill, map)
		if not ok then geterrorhandler()(err) end
		return Next
	end
	return Next()
end

-- ... and all of them at once.
local function RefreshNow()
	local more = Refresh()
	while more do more = more() end
end

local function Restand()
	-- (A zoom folds a fan: every mark joined anew. While one is out, its marks keep where they were fanned.)
	local folded = fan ~= nil and View.Scale() ~= fan.s
	if folded then Fold(true) end
	local fanned = {}
	if fan then
		for _, pin in ipairs(fan.members) do fanned[pin] = true end
	else
		Group(folded)
	end
	for kind, pool in pairs(pools) do
		for i = 1, shown[kind] or 0 do
			local pin = pool[i]
			if pin:IsShown() and not fanned[pin] then View.Stand(pin, pin.x, pin.y) end
		end
	end
end

-- (Kept while the map is closed: laid again only for another map, or once something of theirs changed.)
local layer = ns.Layer({
	id = "places",
	later = true,
	keep = true,
	Kept = function() return signed ~= nil and signed == Sign() end,
	Map = Refresh,
	Scale = Restand,
	Close = function() Fold() end,
	Use = function(on) if not on then RefreshNow() end end,
})

ns.OnApply(function()
	if View.Again(layer) then RefreshNow() end
end)

-- The town services switched on changed (ShyQuest's finder or this map's menu).
Shy:On("SHY_TOWN_SERVICES", function()
	if View.Again(layer) then RefreshNow() end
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
events:SetScript("OnEvent", function(_, event)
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
	if View.Again(layer) then RefreshNow() end
end)
