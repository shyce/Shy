-- Your route: the places and quests you choose to go to. They come before your guide on the card, maps and arrow.
-- The newest stop leads, with stops on the way to it or right by it fitted in (Order), until you reorder them by
-- hand. Reaching a stop removes it. Saved per character (ns.char.plan). All x and y are 0-9999.
--
--   Plan.List() -> { stop, ... }       stop: id, title, where, map, x, y, mark, and
--                                        from = "find" | "map" (the game's waypoint) | "way" | "quest" | "own"
--                                        by, class      who shared it, and their class
--                                        farm           what you farm there. It stays until Plan.EndFarm
--                                        quest, pickup  a picked quest's ID. With pickup, it's removed on accept
--                                        pinless        a /way on a map that can't hold the game's waypoint
--                                        along          why it was fitted in: { how = "way" | "near", of = title }
--   Plan.Add(place [, at])             adds a stop first, or before the `at`th stop
--   Plan.Go(place)                     adds it first
--   Plan.Pick(quest, place [, pickup]) adds a quest. `place` is where its stop is now. Plan.Unpick(quest) removes it
--   Plan.Picked(quest) -> index
--   Plan.Remove(i), Plan.Move(from, to), Plan.Clear(), Plan.IndexOf(entry) -> i
--   Plan.EndFarm([item])               removes the stop for that farm, or for all
--   Plan.Auto([on]) -> on              whether the stops are ordered for you. Off keeps the order you made
--   Plan.Has(map, x, y) -> index
--   Plan.Stops(live) -> { route stop, ... }   for Route.lua. live(entry) returns a picked quest's route stop.
--                                      Also removes the first stop if you've reached it
--   Plan.Watch(fn)                     calls fn() when the route changes
-- Bus: SHY_FARM_GROUND (item, on) as you enter or leave the area you farm.
--
-- A tour is one stop that takes you to several places in turn, such as a rare's spawns.
--   Plan.Tour(place)                   place: { map, title, tour = { places = { x, y, ... }, npc, walks (the places
--                                      are along the NPC's path) } }. Ends any other tour
--   Plan.Touring() -> stop             stop.tour.at is the number of the current place
--   Plan.TourNext()                    goes to the next place, or ends after the last
--   Plan.TourEnd([why])                `why` is "stopped" by default
-- Bus: SHY_ROUTE_TOUR (why, title, places, walks). why: "start", "next", "checked" (all places), "found",
-- "stopped", "left" (you removed the stop).
--
-- An owned stop is one another addon leads you to. Each owner has one, and they're always first. It doesn't change
-- the rest of the route.
--   Plan.Lead(place) -> id             place: { map, x, y, title, owner, ink (a key of Shy.Theme.SIGN), caption, line }
--   Plan.LetGo(id [, why])             removes it
--   Plan.Led(owner) -> stop
-- Bus: SHY_ROUTE_LEFT (id, owner, why) when it's removed. why: "reached", "back" (Back to guide), "removed",
-- "replaced".

local ADDON, ns = ...
local W, R = ns.World, ns.Route

local Plan = {}
ns.Plan = Plan

local UNITS = 10000
local ARRIVE = 8             -- yards from a stop that count as reached
-- Straight-line yards. Order fits in a stop that adds at most `detour` to the walk, or is within `near` of the next.
local WAY = { detour = 150, near = 60 }
local SAME = 3               -- map units (of 10000) apart that still count as the same place
local TOUR = { reach = 30 }  -- yards from a tour's place that count as checked. You can see it from there
local watchers = {}
-- You're on the farm's ground within `on` yards of a spawn, and off it past `off`, so the edge doesn't flicker.
-- `was` is the last state sent on the bus, by item.
local FARM = { on = 40, off = 60, was = {} }

local function Saved()
	local plan = ns.char.plan
	if type(plan) ~= "table" or type(plan.stops) ~= "table" then
		plan = { stops = {}, next = 1 }
		ns.char.plan = plan
	end
	return plan
end

function Plan.List()
	return Saved().stops
end

function Plan.Watch(fn)
	watchers[#watchers + 1] = fn
end

local Order

-- Redraws without reordering.
local function Told()
	ns.Refresh()
	for _, fn in ipairs(watchers) do fn() end
end

local function Changed()
	if Plan.Auto() then
		Order()
	else
		for _, each in ipairs(Saved().stops) do if not each.owner then each.along = nil end end
	end
	Told()
end

-- The number of owned stops, which are always first.
local function Owned(stops)
	local n = 0
	while stops[n + 1] and stops[n + 1].owner do n = n + 1 end
	return n
end

local function Left(stop, why)
	if stop and stop.owner then Shy:Fire("SHY_ROUTE_LEFT", stop.id, stop.owner, why) end
end

local function Where(place)
	if place.where then return place.where end
	local name = W.MapName(place.map) or "Map"
	return ("%s %.1f, %.1f"):format(name, place.x / 100, place.y / 100)
end

-- Skips quests, because their stops move, and owned stops.
function Plan.Has(map, x, y)
	for i, stop in ipairs(Plan.List()) do
		if not stop.quest and not stop.owner and stop.map == map and math.abs(stop.x - x) <= SAME and math.abs(stop.y - y) <= SAME then return i end
	end
end

function Plan.Picked(quest)
	for i, stop in ipairs(Plan.List()) do
		if stop.quest == quest then return i end
	end
end

-- Adds a menu row that sends a place to your group or a friend. `place` is { map, x, y (0-9999), title }, or a
-- function that returns one on click. Adds nothing if ShyWay is off or there's nobody to send it to.
function ns.ShareMenu(root, place)
	local share = Shy.Way.Share
	if Shy.Way.missing or not (share and share.Write) then return nil end
	if share.Targets and #share.Targets() == 0 then return nil end
	return share.Write(root, function()
		local at = type(place) == "function" and place() or place
		if not (at and at.map and at.x and at.y) then return nil end
		return { map = at.map, x = at.x / UNITS, y = at.y / UNITS, title = at.title }
	end, ns.SAY.send)
end

-- True while this file changes the waypoint, so the event below ignores it.
local clearing = false
local function ClearMapWaypoint()
	if Shy.Waypoint.Has() then
		clearing = true
		Shy.Waypoint.Clear()
		clearing = false
	end
end

-- The name Arrow.lua keeps a stop's target under.
function Plan.Owner(stop)
	return "plan:" .. tostring(stop.id)
end
local function Toured(why, stop)
	Shy:Fire("SHY_ROUTE_TOUR", why, stop.title, #stop.tour.places / 2, stop.tour.walks or false)
end

-- Call after removing a stop. Ends its tour and removes the arrow's target for it.
local function Gone(stop)
	if stop and stop.tour and not stop.tour.over then
		stop.tour.over = "left"
		Toured("left", stop)
	end
	if not (stop and ns.Arrow and ns.Arrow.Let) then return end
	clearing = true   -- Let can clear the waypoint too
	ns.Arrow.Let(Plan.Owner(stop))
	clearing = false
end

-- Adds a stop at `at`, or first. The caller redraws.
local function Put(place, at)
	local plan = Saved()
	local stops = plan.stops
	local was = Plan.Has(place.map, place.x, place.y)
	if was then
		Gone(table.remove(stops, was))
		if at and was < at then at = at - 1 end
	end
	-- The game has only one waypoint, so a new one replaces the old stop.
	if place.from == "map" then
		for i = #stops, 1, -1 do
			if stops[i].from == "map" then Gone(table.remove(stops, i)) end
		end
	end
	local stop = { id = plan.next or 1, title = place.title or "Waypoint", where = Where(place), map = place.map,
		x = math.floor(place.x + 0.5), y = math.floor(place.y + 0.5), from = place.from or "find", mark = place.mark,
		by = place.by, class = place.class, farm = place.farm, quest = place.quest, pickup = place.pickup, tour = place.tour,
		pinless = place.pinless }
	plan.next = stop.id + 1
	table.insert(stops, math.max(Owned(stops) + 1, math.min(at or 1, #stops + 1)), stop)
	return stop
end

function Plan.Led(owner)
	for _, stop in ipairs(Plan.List()) do
		if stop.owner == owner then return stop end
	end
end

function Plan.Lead(place)
	if not (ns.char and place and place.owner and place.map and place.x and place.y) then return nil end
	local stops = Plan.List()
	local was = Plan.Led(place.owner)
	if was then
		table.remove(stops, Plan.IndexOf(was))
		Gone(was)
		Left(was, "replaced")
	end
	local stop = { id = "own:" .. tostring(place.owner), owner = place.owner, ink = place.ink, caption = place.caption,
		line = place.line, title = place.title or "Waypoint", where = Where(place), map = place.map,
		x = math.floor(place.x + 0.5), y = math.floor(place.y + 0.5), from = "own" }
	table.insert(stops, 1, stop)
	Told()
	return stop.id
end

function Plan.LetGo(id, why)
	for i, stop in ipairs(Plan.List()) do
		if stop.id == id and stop.owner then
			table.remove(Plan.List(), i)
			Gone(stop)
			Left(stop, why)
			Told()
			return true
		end
	end
	return false
end

function Plan.Add(place, at)
	if not (place and place.map and place.x and place.y) then return end
	if at then Saved().byHand = true end
	local stop = Put(place, at)
	Changed()
	return stop
end

function Plan.Go(place)
	return Plan.Add(place)
end

function Plan.Touring()
	for _, stop in ipairs(Plan.List()) do
		if stop.tour then return stop end
	end
end

-- Moves the tour's stop to its next place. Returns false if it was at the last.
local function TourMove(stop)
	local tour = stop.tour
	if tour.at * 2 >= #tour.places then return false end
	tour.at = tour.at + 1
	stop.x, stop.y = math.floor(tour.places[tour.at * 2 - 1] + 0.5), math.floor(tour.places[tour.at * 2] + 0.5)
	stop.where = Where({ map = stop.map, x = stop.x, y = stop.y })
	return true
end

function Plan.TourEnd(why)
	local stop = Plan.Touring()
	if not stop then return end
	stop.tour.over = why or "stopped"
	Plan.Remove(Plan.IndexOf(stop))
	Toured(stop.tour.over, stop)
end

function Plan.TourNext()
	local stop = Plan.Touring()
	if not stop then return end
	if not TourMove(stop) then return Plan.TourEnd("checked") end
	Changed()
	Toured("next", stop)
end

function Plan.Tour(place)
	local tour = place and place.tour
	if not (place and place.map and tour and tour.places and #tour.places >= 2) then return end
	Plan.TourEnd()
	local stop = Put({ map = place.map, x = tour.places[1], y = tour.places[2], title = place.title, from = "way",
		tour = { places = tour.places, at = 1, npc = tour.npc, walks = tour.walks and true or nil } })
	Changed()
	Toured("start", stop)
	return stop
end

function Plan.Pick(quest, place, pickup)
	if not (quest and place and place.map and place.x and place.y) then return end
	local was = Plan.Picked(quest)
	if was then return Plan.List()[was] end
	local stop = Put({ map = place.map, x = place.x, y = place.y, title = place.title, where = place.where,
		from = "quest", quest = quest, pickup = pickup or nil })
	Changed()
	return stop
end

function Plan.Unpick(quest)
	local i = Plan.Picked(quest)
	if i then Plan.Remove(i) end
end

function Plan.Remove(i)
	local stops = Plan.List()
	local stop = stops[i]
	if not stop then return end
	table.remove(stops, i)
	if stop.from == "map" then ClearMapWaypoint() end
	Gone(stop)
	if stop.owner then
		Left(stop, "removed")
		return Told()
	end
	Changed()
end

-- Plan.Remove by id. Arrow.lua calls it when you clear a stop's arrow.
function Plan.Drop(id)
	for i, stop in ipairs(Plan.List()) do
		if stop.id == id then return Plan.Remove(i) end
	end
end

-- /way: sets the game's waypoint and adds a stop for it.
function Plan.Way(place)
	if not (place and place.map and place.x and place.y) then return nil end
	local pinless = not C_Map.CanSetUserWaypointOnMap(place.map) or nil
	if pinless then
		ClearMapWaypoint()   -- it belongs to the stop this one replaces
	else
		clearing = true
		Shy.Waypoint.Set(place.map, place.x / UNITS, place.y / UNITS)
		clearing = false
	end
	return Plan.Go({ map = place.map, x = place.x, y = place.y, title = place.title, from = "map", pinless = pinless })
end

function Plan.Move(from, to)
	local stops = Plan.List()
	local stop = stops[from]
	if not stop or from == to or stop.owner then return end
	table.remove(stops, from)
	table.insert(stops, math.max(Owned(stops) + 1, math.min(to, #stops + 1)), stop)
	Saved().byHand = true
	Changed()
end

function Plan.Clear()
	local had = false
	local was = {}
	for i, stop in ipairs(Plan.List()) do
		if stop.from == "map" then had = true end
		was[i] = stop
	end
	wipe(Plan.List())
	if had then ClearMapWaypoint() end
	for _, stop in ipairs(was) do
		Gone(stop)
		Left(stop, "removed")
	end
	Changed()
end

function Plan.Auto(on)
	if on ~= nil then
		Saved().byHand = not on or nil
		Changed()
	end
	return not Saved().byHand
end

-- Returns continent, north, west, or nil if the map isn't on a continent.
local function Placed(stop)
	local continent, north, west = W.ToWorld(stop.map, stop.x, stop.y)
	return continent, north, west
end

-- Asks ShyWay again for the legs it paused on, every BEAT seconds and at most MOST times, then redraws.
local again = { list = {}, tries = 0, MOST = 40, BEAT = 0.25 }
function again.Run()
	again.due = false
	local list, still = again.list, false
	for i = 1, #list, 2 do
		local _, state, paused = Shy.Way.Journey(list[i], list[i + 1])
		if state == "working" and paused then still = true end
	end
	again.tries = again.tries + 1
	if still and again.tries < again.MOST then
		again.due = true
		C_Timer.After(again.BEAT, again.Run)
		return
	end
	wipe(list)
	for _, fn in ipairs(watchers) do fn() end
end
function again.Note(from, to)
	local list = again.list
	list[#list + 1], list[#list + 2] = from, to
	if not again.due then
		again.due, again.tries = true, 0
		C_Timer.After(again.BEAT, again.Run)
	end
end

-- How you get to each stop from the one before: { { seconds, rides = { "Fly to Orgrimmar", ... } }, ... }. Then the
-- total seconds. Seconds are nil while a leg isn't known.
function Plan.Legs()
	local out, total = {}, 0
	local continent, north, west = W.continent, W.north, W.west
	wipe(again.list)
	for i, stop in ipairs(Plan.List()) do
		local leg = { rides = {} }
		local to, toNorth, toWest = Placed(stop)
		local journey, state, paused
		if continent and to then
			local from, there = Shy.Way.Place(continent, north, west), Shy.Way.Place(to, toNorth, toWest)
			journey, state, paused = Shy.Way.Journey(from, there)
			if state == "working" and paused then again.Note(from, there) end
		end
		if journey then
			leg.seconds = journey.seconds
			if total then total = total + journey.seconds end
			for k = 1, journey.n do
				local part = journey[k]
				if part.by ~= "walk" then
					local look = Shy.Way.RIDES[part.by]
					local where = (part.to.name or ""):match("^[^,]+") or ""
					leg.rides[#leg.rides + 1] = (part.by == "flight" and "Fly" or look and look.word or "Ride") .. " to " .. where
				end
			end
		elseif Shy.Way.missing and continent and continent == to then
			leg.seconds = R.Travel(continent, north, west, toNorth, toWest)
			if total then total = total + leg.seconds end
		else
			total = nil
		end
		out[i] = leg
		continent, north, west = to, toNorth, toWest
	end
	return out, total
end

-- Sorts the stops newest first, then fits in others: one on the way goes before that stop, one right by it after.
function Order()
	local stops = Plan.List()
	local owned = Owned(stops)
	local left = {}
	for i = owned + 1, #stops do
		stops[i].along = nil
		left[#left + 1] = stops[i]
	end
	if #left < 2 then return end
	-- A higher id is newer.
	table.sort(left, function(a, b) return (a.id or 0) > (b.id or 0) end)
	local at = {}
	for _, each in ipairs(left) do at[each] = { Placed(each) } end
	-- Yards between two { continent, north, west }, or nil on different continents.
	local function Apart(from, to)
		if not (from[1] and from[1] == to[1]) then return nil end
		return W.Between(from[2], from[3], to[2], to[3])
	end
	local out = {}
	local here = { W.continent, W.north, W.west }
	while #left > 0 do
		local target = left[1]
		local to = at[target]
		-- On the way: the one nearest you that adds at most WAY.detour.
		local pick, least
		local straight = Apart(here, to)
		for i = 2, #left do
			local by = at[left[i]]
			local there, on = Apart(here, by), Apart(by, to)
			if straight and there and on and on > WAY.near and there + on - straight <= WAY.detour and (not least or there < least) then
				pick, least = i, there
			end
		end
		if pick then
			local stop = table.remove(left, pick)
			stop.along = { how = "way", of = target.title }
			out[#out + 1] = stop
			here = at[stop]
		else
			table.remove(left, 1)
			out[#out + 1] = target
			here = to
			-- Right by it, nearest first.
			local near = {}
			for i = #left, 1, -1 do
				local yards = Apart(to, at[left[i]])
				if yards and yards <= WAY.near then
					local stop = table.remove(left, i)
					stop.along = { how = "near", of = target.title }
					near[#near + 1] = { stop = stop, yards = yards }
				end
			end
			table.sort(near, function(a, b) return a.yards < b.yards end)
			for _, each in ipairs(near) do
				out[#out + 1] = each.stop
				here = at[each.stop]
			end
		end
	end
	for i, stop in ipairs(out) do stops[owned + i] = stop end
end

function Plan.Stops(live)
	local stops = Plan.List()
	local lead = stops[1]
	-- Reaching a farm doesn't remove it, or a quest that still has a route stop. A quest without one is only the place
	-- you picked it at, so reaching that removes it.
	if lead and not lead.farm and not (lead.quest and live and live(lead)) and W.Known() then
		local continent, north, west = Placed(lead)
		local yards = continent == W.continent and W.Between(W.north, W.west, north, west) or nil
		if yards and lead.tour and yards <= TOUR.reach then
			local on = TourMove(lead)
			if not on then
				lead.tour.over = "checked"
				table.remove(stops, 1)
				Gone(lead)
			end
			for _, fn in ipairs(watchers) do fn() end
			Toured(on and "next" or "checked", lead)
		elseif yards and yards <= ARRIVE then
			table.remove(stops, 1)
			if lead.from == "map" then ClearMapWaypoint() end
			Gone(lead)
			Left(lead, "reached")
			for _, fn in ipairs(watchers) do fn() end
		end
	end
	local out, given = {}, {}
	for _, each in ipairs(stops) do
		-- A quest's stop can move, so save where it is now for Order.
		local stop = each.quest and live and live(each)
		if stop and not given[stop] then
			given[stop] = true
			stop.chosen, stop.picked = true, each
			if stop.map and stop.x then each.map, each.x, each.y = stop.map, stop.x, stop.y end
			out[#out + 1] = stop
		elseif not stop then
			-- A place, or a quest the route leaves out (too high or gray, say). That one leads to where you picked it.
			out[#out + 1] = each
		end
	end
	local count = #out
	for i, each in ipairs(out) do
		if each.picked then
			each.number, each.caption, each.along = i, Plan.Caption(each.picked, i, count), Plan.Along(each.picked)
		else
			out[i] = Plan.Place(each, i, count)
		end
	end
	return out
end

-- The card's caption and line for a stop that was fitted in.
local ALONG = {
	way = { caption = "ON YOUR WAY", line = "On your way to %s" },
	near = { caption = "WHILE YOU'RE THERE", line = "Right by %s" },
}
function Plan.Caption(entry, i, count)
	local along = entry.along and ALONG[entry.along.how]
	return ("%s  \194\183  %d OF %d"):format(along and along.caption or "YOUR ROUTE", i, count)
end
function Plan.Along(entry)
	local along = entry.along and ALONG[entry.along.how]
	return along and along.line:format(entry.along.of or "your next stop") or nil
end

-- The route stop for a place, the `i`th of `count`.
function Plan.Place(each, i, count)
	local continent, north, west = Placed(each)
	-- The maps cache by `key`, so no two stops may share one.
	local stop = {
		key = "way" .. each.id .. (each.farm and (":farm" .. each.farm) or ""),
		kind = "way", way = each, number = i, title = each.title, lines = { each.where }, map = each.map, x = each.x, y = each.y,
		continent = continent, north = north, west = west, mark = "go", actions = {},
		caption = Plan.Caption(each, i, count), along = Plan.Along(each),
	}
	if each.by then
		stop.by = each.by
		stop.color = Shy.Way.Share and Shy.Way.Share.Color(each.class) or nil
		stop.caption = ("SHARED WITH YOU  \194\183  %d OF %d"):format(i, count)
		stop.lines = { each.where, "From " .. each.by }
	end
	if each.owner then
		stop.color = each.ink and Shy.Theme.SIGN[each.ink] or nil
		stop.caption = ("%s  \194\183  %d OF %d"):format(each.caption or "YOUR ROUTE", i, count)
		stop.lines = { each.where, each.line }
		stop.owner = each.owner
		-- The arrow shows this instead of the zone.
		stop.say = each.caption and (each.caption:lower():gsub("^%l", string.upper)) or nil
	end
	-- A tour's stop moves, so each place needs a separate key.
	local tour = each.tour
	if tour then
		local at, of = tour.at, #tour.places / 2
		stop.key = stop.key .. ":" .. at
		stop.caption = ((tour.walks and "ALONG ITS PATH" or "LOOKING FOR IT") .. "  \194\183  PLACE %d OF %d"):format(at, of)
		stop.lines = { each.where, at < of and (tour.walks and "Not there? Follow its path."
			or "Not there? Its next place leads.") or "The last place to look." }
	end
	stop.yards = continent and continent == W.continent and W.WalkTo(north, west) or nil
	stop.click = function() ns.ShowOnMap(each.title, { { map = each.map, x = each.x, y = each.y } }, true) end
	-- `farm` is an item ID, or "n" and an NPC ID.
	if each.farm and R.FarmGround then
		local ground = R.FarmGround(each.farm)
		if #ground > 0 then
			stop.ground, stop.who, stop.farm, stop.tone = ground, each.title, each.farm, "farm"
			local yards = R.FarmGroundYards and R.FarmGroundYards(each.farm)
			local was = FARM.was[each.farm]
			local on = yards ~= nil and (yards <= FARM.on or (was == true and yards <= FARM.off))
			if on ~= was then
				FARM.was[each.farm] = on
				Shy:Fire("SHY_FARM_GROUND", each.farm, on)
			end
			local npc = R.FarmCreature and R.FarmCreature(each.farm)
			local thing = npc and ns.Data.Npc(npc) or (type(each.farm) == "number" and ns.Data.Item(each.farm))
			stop.among = on and "farm" or nil
			stop.found = ("Farm %s here"):format(thing and thing.name or "it")
			stop.caption = ("WHERE YOU FARM  \194\183  %d OF %d"):format(i, count)
			stop.click = function()
				ns.ShowOnMap(each.title, { { map = each.map, x = each.x, y = each.y } }, false, ground)
			end
		end
	end
	-- The stop's menu rows (Card.lua, StopMenu). Find the entry again on click: `i` can be out of date, and Stops
	-- numbers only the stops it shows.
	stop.menu = function(root)
		local SAY, Glyph = ns.SAY, Shy.UI.MenuGlyph
		if tour then
			if tour.at * 2 < #tour.places then
				local onward = root:CreateButton("Next place", function() Plan.TourNext() end)
				onward:SetIcon(Glyph("route"))
				onward:SetPrimary()
			end
			root:CreateButton("Stop looking", function() Plan.TourEnd() end):SetIcon(Glyph("back"))
		else
			root:CreateButton(SAY.untake, function() Plan.Remove(Plan.IndexOf(each)) end):SetIcon(Glyph("back"))
		end
		if i > 1 and not each.owner then root:CreateButton(SAY.top, function() Plan.Move(Plan.IndexOf(each), 1) end):SetIcon(Glyph("first")) end
		if ns.Find then root:CreateButton("Plan my route", function() ns.Find.Toggle(true) end):SetIcon(Glyph("guide")) end
	end
	-- The last row of that menu. It asks for a second click, since a cleared route can't be brought back.
	stop.menuEnd = function(root)
		local clear = root:CreateButton(ns.SAY.clear, function() Plan.Clear() end)
		clear:SetDanger()
		clear:SetConfirm(ns.SAY.clearSure)
	end
	return stop
end

function Plan.IndexOf(entry)
	for i, each in ipairs(Plan.List()) do
		if each == entry then return i end
	end
end

function Plan.EndFarm(item)
	if item then FARM.was[item] = nil else wipe(FARM.was) end
	local stops = Saved().stops
	local gone = false
	for i = #stops, 1, -1 do
		local stop = stops[i]
		if stop.farm and (item == nil or stop.farm == item) then
			table.remove(stops, i)
			gone = true
			if stop.from == "map" then ClearMapWaypoint() end
			Gone(stop)
		end
	end
	if gone then Changed() end
end

-- Only ShyFarm ends a farm, so remove its stop when ShyFarm is off.
Shy:On("SHY_SLEPT", function(a)
	if a and a.suffix == "Farm" and ns.char then Plan.EndFarm() end
end)
Shy:On("SHY_LOGIN", function()
	if not Shy.addons.Farm and ns.char then Plan.EndFarm() end
end)

-- A new game waypoint becomes the first stop, and clearing it removes that stop. A picked quest is removed when it
-- leaves the log, or on accept if you picked it to accept it.
local events = CreateFrame("Frame")
events:RegisterEvent("USER_WAYPOINT_UPDATED")
events:RegisterEvent("QUEST_ACCEPTED")
events:RegisterEvent("QUEST_REMOVED")
events:SetScript("OnEvent", function(_, event, quest)
	if not ns.char then return end
	if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
		local i = quest and Plan.Picked(quest)
		if i and (event == "QUEST_REMOVED" or Plan.List()[i].pickup) then Plan.Remove(i) end
		return
	end
	-- ShyCore borrows the waypoint for a moment to make a chat link.
	if clearing or Shy.UI.PinBorrowed() then return end
	local point = C_Map.HasUserWaypoint() and C_Map.GetUserWaypoint()
	-- Read x and y directly. A waypoint set from a chat link has a plain table here, without GetXY.
	local x, y = point and point.position and point.position.x, point and point.position and point.position.y
	if point and point.uiMapID and x and y then
		x, y = x * UNITS, y * UNITS
		-- The game reports the same waypoint again at login.
		if Plan.Has(point.uiMapID, x, y) then return end
		Plan.Go({ map = point.uiMapID, x = x, y = y, title = "Waypoint", from = "map" })
		return
	end
	local stops = Plan.List()
	for i = #stops, 1, -1 do
		if stops[i].from == "map" and not stops[i].pinless then
			Gone(table.remove(stops, i))
			Changed()
		end
	end
end)
