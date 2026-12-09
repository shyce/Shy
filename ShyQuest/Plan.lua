-- Your route: the places you send yourself to, ahead of everything else the card would lead to. It is a
-- stack: what you added last is where you are taken first, but a stop on the way to it or right by it is
-- taken in passing (Order), unless you put them in an order of your own. Any place is a stop: a Find result
-- or service (Find.lua), a spot set on the world map (the game's own waypoint), a /way, and a quest picked on
-- the card or a map (Route.lua, R.Go), which goes wherever its quest's work is until it is done. The route
-- leads the card as a guide does (Route.lua puts its stops first: a place as kind "way", a quest as its own
-- stop, picked; with the rides on the way to each before it); both maps draw ShyWay's one trail to the stop
-- that leads, and the arrow follows it. A stop reached leaves the route and the next leads; with none left,
-- what led before leads again (the card's heading says your guide comes after your route).
--
--   Plan.List() -> { stop, ... }       { id, title, where, map, x, y (0-9999), from = "find" | "map" | "way" | "quest",
--                                      mark, by, class (who suggested it, and their class: its trail's color),
--                                      farm (an item ShyFarm farms there: its ground is lit, and it stays
--                                      while you are there, until the farming ends: Plan.EndFarm),
--                                      quest, pickup (a quest picked: its ID; picked to take it: it goes once
--                                      accepted, else once the quest leaves the log),
--                                      along (taken in passing: { how = "way" | "near", of = the title of
--                                      the stop it is on the way to, or right by }) }
--   Plan.EndFarm([item])               the farming of an item (any, with none) ends: its stop goes
-- Bus: SHY_FARM_GROUND (item, on) as you step onto or off the ground where you farm an item (ShyFarm starts and
-- pauses on it).
--   Plan.Add(place [, at])             onto the route, on top (where it leads), or before its `at`th stop
--   Plan.Go(place)                     the same: what you added last leads (a spot set on the map does this)
--   Plan.Pick(quest, place [, pickup]) a quest onto the route (place: where its stop is now); Plan.Unpick(quest)
--   Plan.Picked(quest) -> index        the quest's stop on the route, if picked
--   Plan.Remove(i), Plan.Move(from, to), Plan.Clear(), Plan.IndexOf(entry) -> i
--   Plan.Auto([on]) -> on              the route keeps its own order (newest first, stops on the way in
--                                      passing; the default), or the one you put it in by hand
--   Plan.Has(map, x, y) -> index       the stop at that place, if any
--   Plan.Stops(live) -> { route stop, ... }   for Route.lua: a place as kind "way", numbered, the route's caption
--                                      and menu; a quest as live(entry) gives its stop now (none: left out this
--                                      time); a place the player has reached leaves the route as it is asked
--   Plan.Watch(fn)                     fn() whenever the route changes (Find draws it)
--
-- A tour is one stop that goes round several places of one map, a place at a time (a rare creature's places, from
-- ShyMaps). Within TOUR.reach of the place it is at, that place is checked: its next place leads, and past the last
-- the tour is over. Its card says which place it is at, and its menu goes on to the next or stops looking.
--   Plan.Tour(place)                   place: { map, title, tour = { places = { x, y, ... } (0-9999, in the order
--                                      gone to), npc (the creature looked for), walks (they run along its path) } }.
--                                      One tour at a time: another ends the one before
--   Plan.Touring() -> stop             the tour's stop (stop.tour.at: the place it is at), or nil
--   Plan.TourNext()                    on to its next place; past the last, it ends
--   Plan.TourEnd([why])                it leaves the route ("stopped" unless told: "found")
-- Bus: SHY_ROUTE_TOUR (why, title, places, walks) as a tour starts ("start"), goes on ("next") or ends: "checked"
-- (every place), "found", "stopped", "left" (its stop was taken off the route by hand).
--
-- A stop another addon leads you to holds its owner's name: one for each owner, always first. It wears the color
-- of its `ink` (a key of Shy.Theme.SIGN) on its row, its rides, its trail and the arrow. It never merges with
-- another stop, never moves the map's waypoint and never reorders the rest: dropped, the route is as it was.
--   Plan.Lead(place) -> id             place: { map, x, y (0-9999), title, owner, ink, caption, line }. A second
--                                      by the same owner replaces the first
--   Plan.LetGo(id [, why])             that stop off the route; why is told on the bus ("back": Back to guide)
--   Plan.Led(owner) -> stop            the owner's stop, if it has one
-- Bus: SHY_ROUTE_LEFT (id, owner, why) as an owned stop leaves: "reached", "back", "removed" (by hand), "replaced".
-- Kept per character (ns.char.plan).

local ADDON, ns = ...
local W, R = ns.World, ns.Route

local Plan = {}
ns.Plan = Plan

local UNITS = 10000
local ARRIVE = 8             -- yards from a stop at which it is reached
-- Yards (straight): a stop that adds no more than `detour` to the walk to the one ahead is on the way to it,
-- and one within `near` of it is right by it (Order).
local WAY = { detour = 150, near = 60 }
local SAME = 3               -- map units (of 10000): two stops this near on one map are the same place
local TOUR = { reach = 30 }  -- yards from a place of a tour at which it is checked: near enough to see who is there
local watchers = {}
-- Where you farm (ShyFarm): on its ground within `on` yards of a spawn of it, off it past `off` (the gap keeps the
-- edge from flickering); `was` by item, what was said last (bus SHY_FARM_GROUND (item, on) when it changes).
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

-- (The rest of the route is left as it was: only what draws it hears.)
local function Told()
	ns.Refresh()
	for _, fn in ipairs(watchers) do fn() end
end

local function Changed()
	if Plan.Auto() then
		Order()
	else
		-- (In your own order nothing is taken in passing.)
		for _, each in ipairs(Saved().stops) do if not each.owner then each.along = nil end end
	end
	Told()
end

-- How many owned stops lead the route: whatever else is put on it goes under them.
local function Owned(stops)
	local n = 0
	while stops[n + 1] and stops[n + 1].owner do n = n + 1 end
	return n
end

-- An owned stop that leaves says so, with why.
local function Left(stop, why)
	if stop and stop.owner then Shy:Fire("SHY_ROUTE_LEFT", stop.id, stop.owner, why) end
end

-- Where a stop is, in words: the place's own, else its map's name and where on it.
local function Where(place)
	if place.where then return place.where end
	local name = W.MapName(place.map) or "Map"
	return ("%s %.1f, %.1f"):format(name, place.x / 100, place.y / 100)
end

-- (A quest's stop moves with its work: it is no place of the route's. An owned stop is its owner's.)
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

-- "Send this place to", in any menu of a place: a submenu of who it can go to (your group, friends online). They
-- get it as a route they can take (Shy.Way.Share). The words say "place" so the row is not taken for sharing a
-- quest with your group ("Share quest", Card.lua).
-- place: { map, x, y (0-9999), title }, or a function that returns one when the row is clicked.
-- No row while ShyWay is off, and none while there is nobody to send it to: a row that can do nothing is not shown.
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

-- The game's own waypoint, set by this addon to point somewhere (Route.lua), is no stop of the route.
-- (Kept with the route: the game keeps its waypoint across a reload and a login, and says so then.)
function Plan.OwnWaypoint(map, x, y)
	if not ns.char then return end
	Saved().own = map and { map = map, x = x, y = y } or nil
end

-- The game's waypoint goes when its stop leaves the route.
local clearing = false
local function ClearMapWaypoint()
	if Shy.Waypoint.Has() then
		clearing = true
		Shy.Waypoint.Clear()
		clearing = false
	end
end

-- The arrow's target a stop owns (a /way: Plan.Way, Arrow.lua) goes with the stop, however it leaves the route.
function Plan.Owner(stop)
	return "plan:" .. tostring(stop.id)
end
local function Toured(why, stop)
	Shy:Fire("SHY_ROUTE_TOUR", why, stop.title, #stop.tour.places / 2, stop.tour.walks or false)
end

local function Gone(stop)
	-- (A tour taken off the route by any hand but its own: it is over, and whoever began it is told.)
	if stop and stop.tour and not stop.tour.over then
		stop.tour.over = "left"
		Toured("left", stop)
	end
	if not (stop and ns.Arrow and ns.Arrow.Let) then return end
	clearing = true   -- (the pin it takes with it is this stop's: nothing more goes for it)
	ns.Arrow.Let(Plan.Owner(stop))
	clearing = false
end

-- The stop a place makes, put into the route at `at` (none: on top, where it leads), without telling anyone yet.
local function Put(place, at)
	local plan = Saved()
	local stops = plan.stops
	local was = Plan.Has(place.map, place.x, place.y)
	if was then Gone(table.remove(stops, was)) end
	-- (The world map holds one waypoint: setting another moves its stop.)
	if place.from == "map" then
		for i = #stops, 1, -1 do
			if stops[i].from == "map" then Gone(table.remove(stops, i)) end
		end
	end
	local stop = { id = plan.next or 1, title = place.title or "Waypoint", where = Where(place), map = place.map,
		x = math.floor(place.x + 0.5), y = math.floor(place.y + 0.5), from = place.from or "find", mark = place.mark,
		by = place.by, class = place.class, farm = place.farm, quest = place.quest, pickup = place.pickup, tour = place.tour }
	plan.next = stop.id + 1
	table.insert(stops, math.max(Owned(stops) + 1, math.min(at or 1, #stops + 1)), stop)
	return stop
end

function Plan.Led(owner)
	for _, stop in ipairs(Plan.List()) do
		if stop.owner == owner then return stop end
	end
end

-- (Its id is its owner's, never one of the route's own numbers: the saved route is left exactly as it was.)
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
	-- (Put before a stop of your choosing: the order is yours from then on.)
	if at then Saved().byHand = true end
	local stop = Put(place, at)
	Changed()
	return stop
end

-- (The newest leads: going there now is putting it on the route. Kept apart for what the callers mean.)
function Plan.Go(place)
	return Plan.Add(place)
end

function Plan.Touring()
	for _, stop in ipairs(Plan.List()) do
		if stop.tour then return stop end
	end
end

-- The tour's stop moved to its next place. False at its last.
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

-- The stop with this id leaves the route (the arrow's waypoint for it taken away: Arrow.lua).
function Plan.Drop(id)
	for i, stop in ipairs(Plan.List()) do
		if stop.id == id then return Plan.Remove(i) end
	end
end

-- A /way: the place on your route as the map's waypoint (a new one moves it), the pin set there first, so the
-- game's word of it finds the stop already made. The arrow points at it, owned by the stop (Plan.Owner).
function Plan.Way(place)
	if not (place and place.map and place.x and place.y) then return nil end
	if C_Map.CanSetUserWaypointOnMap(place.map) then
		clearing = true
		Shy.Waypoint.Set(place.map, place.x / UNITS, place.y / UNITS)
		clearing = false
	end
	return Plan.Go({ map = place.map, x = place.x, y = place.y, title = place.title, from = "map" })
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

-- A stop in the world: its continent, north, west (nil where its map isn't on one).
local function Placed(stop)
	local continent, north, west = W.ToWorld(stop.map, stop.x, stop.y)
	return continent, north, west
end

-- How each stop is got to from the one before it (the first from where the player stands), as ShyWay goes:
-- { seconds (nil where no way is known), rides = { "Fly to Orgrimmar", "Zeppelin to Grom'gol", ... } } a
-- stop, and the seconds of them all. Without ShyWay: the walk, on one continent (R.Travel).
-- A leg whose journey stopped on its own time (ShyWay's `paused`) is asked again a beat later, and again, until
-- none is: then whoever draws the route draws it again (Plan.Watch). Nothing else would ask it while you stand.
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

-- The stops in the order you go to them: the newest first, as a stack (the last place you sent yourself to is
-- where you are taken first), unless you put them in an order of your own (Plan.Move, Plan.Add's `at`). In
-- that, a stop on the way to the one ahead (it adds little to the walk there) is taken in passing before it,
-- and one right by it just after it: entry.along says so ({ how = "way" | "near", of = the other's title }),
-- and the card with it.
function Order()
	local stops = Plan.List()
	-- (An owned stop leads and is never ordered: the rest are, under it.)
	local owned = Owned(stops)
	local left = {}
	for i = owned + 1, #stops do
		stops[i].along = nil
		left[#left + 1] = stops[i]
	end
	if #left < 2 then return end
	-- (The newest first: ids are given in the order stops are put on the route.)
	table.sort(left, function(a, b) return (a.id or 0) > (b.id or 0) end)
	local at = {}
	for _, each in ipairs(left) do at[each] = { Placed(each) } end
	-- Yards between two stops (or from where you stand: `from` a { continent, north, west }), nil across the sea.
	local function Apart(from, to)
		if not (from[1] and from[1] == to[1]) then return nil end
		return W.Between(from[2], from[3], to[2], to[3])
	end
	local out = {}
	local here = { W.continent, W.north, W.west }
	while #left > 0 do
		local target = left[1]
		local to = at[target]
		-- On the way: the one the walk to the target bends least for, within WAY.detour; nearest you first.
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
			-- Right by it: taken while you are there, nearest first.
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

-- The route's stops for Route.lua. A stop the player stands at leaves the route first (and the game's
-- waypoint with it, where it was one).
function Plan.Stops(live)
	local stops = Plan.List()
	local lead = stops[1]
	-- (Where you farm stays while you are there: it goes when the farming ends. A quest goes when it is done,
	-- unless the route has no stop for it, when it is the place it was picked at: reached, it goes.)
	if lead and not lead.farm and not (lead.quest and live and live(lead)) and W.Known() then
		local continent, north, west = Placed(lead)
		local yards = continent == W.continent and W.Between(W.north, W.west, north, west) or nil
		if yards and lead.tour and yards <= TOUR.reach then
			-- (A place of a tour is checked from where you can see it: its next place leads, or the tour is over.)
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
		-- A quest: its stop as the route has it now, wherever its work has gone (where it is kept for the order).
		local stop = each.quest and live and live(each)
		if stop and not given[stop] then
			given[stop] = true
			stop.chosen, stop.picked = true, each
			if stop.map and stop.x then each.map, each.x, each.y = stop.map, stop.x, stop.y end
			out[#out + 1] = stop
		elseif not stop then
			-- (A place, or a quest the route has no stop for: one it leaves out, too high or gray, not on your guide's
			-- way, or one your guide's step has. It is the place it was picked at, under its name.)
			out[#out + 1] = each
		end
	end
	local count = #out
	for i, each in ipairs(out) do
		if each.picked then
			-- (A picked quest is said to be yours as a place of your route is; its own words are the quest's.)
			each.number, each.caption, each.along = i, Plan.Caption(each.picked, i, count), Plan.Along(each.picked)
		else
			out[i] = Plan.Place(each, i, count)
		end
	end
	return out
end

-- What the card says of a stop of your route, the `i`th of `count`: its caption ("YOUR ROUTE  ·  2 OF 3"; one
-- taken in passing, "ON YOUR WAY" or "WHILE YOU'RE THERE"), and the line that says why, or nil.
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

-- A place of the route as Route.lua's stop: the `i`th of `count`.
function Plan.Place(each, i, count)
	local continent, north, west = Placed(each)
	-- (Its key is its own: the maps keep what they gathered for a stop by it, so two stops never share one.)
	local stop = {
		key = "way" .. each.id .. (each.farm and (":farm" .. each.farm) or ""),
		kind = "way", way = each, number = i, title = each.title, lines = { each.where }, map = each.map, x = each.x, y = each.y,
		continent = continent, north = north, west = west, mark = "go", actions = {},
		caption = Plan.Caption(each, i, count), along = Plan.Along(each),
	}
	-- A place someone suggested: the route says whose it is, and its trail wears their class's color.
	if each.by then
		stop.by = each.by
		stop.color = Shy.Way.Share and Shy.Way.Share.Color(each.class) or nil
		stop.caption = ("SHARED WITH YOU  \194\183  %d OF %d"):format(i, count)
		stop.lines = { each.where, "From " .. each.by }
	end
	-- A stop another addon leads you to: its caption and line, in its owner's color.
	if each.owner then
		stop.color = each.ink and Shy.Theme.SIGN[each.ink] or nil
		stop.caption = ("%s  \194\183  %d OF %d"):format(each.caption or "YOUR ROUTE", i, count)
		stop.lines = { each.where, each.line }
		stop.owner = each.owner
		-- (What the arrow says under its name, in place of the zone: its caption as words.)
		stop.say = each.caption and (each.caption:lower():gsub("^%l", string.upper)) or nil
	end
	-- A tour: which of its places this is, and what happens if nobody is there. (Its key is the place's: the maps
	-- keep what they gathered for a stop by it, and this stop moves.)
	local tour = each.tour
	if tour then
		local at, of = tour.at, #tour.places / 2
		stop.key = stop.key .. ":" .. at
		stop.caption = ((tour.walks and "ALONG ITS PATH" or "LOOKING FOR IT") .. "  \194\183  PLACE %d OF %d"):format(at, of)
		stop.lines = { each.where, at < of and (tour.walks and "Not there? You're led on along its path."
			or "Not there? Its next place leads.") or "The last place to look." }
	end
	stop.yards = continent and continent == W.continent and W.WalkTo(north, west) or nil
	stop.click = function() ns.ShowOnMap(each.title, { { map = each.map, x = each.x, y = each.y } }, true) end
	-- Where you farm (ShyFarm): an item, the ground of what you farm it from; a creature ("n" and its ID), its own.
	-- Lit in the finder's color, the stop at the heart of the camp chosen in it; a click shows it all on the map.
	if each.farm and R.FarmGround then
		local ground = R.FarmGround(each.farm)
		if #ground > 0 then
			-- (Marked as an objective of the farm's kind: the loot's bag in its turquoise. Standing on its ground,
			-- the work is where you are, as a quest's camp: the minimap shows the creatures as dots, the arrow
			-- leads nowhere.)
			stop.ground, stop.who, stop.farm, stop.tone = ground, each.title, each.farm, "farm"
			-- On its ground: what is found here is what you farm (the arrow's and the card's emblem and words,
			-- as a quest's camp), and the one judge of it tells ShyFarm, which starts or pauses on it.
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
	-- The stop's rows in its menu in the quest window (Card.lua, StopMenu), in ns.SAY's words. A place that is one of
	-- several to look in (a tour) goes on to the next or stops looking. Any other comes off your route. Then moving
	-- it to the top, and the planner, where the whole route is put in order.
	-- (The stop is found again by its entry when clicked: a quest with no stop now is left out of the numbers.)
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
	-- Written last in that menu, after a divider: clearing the whole route. It is in the warning color and asks for a
	-- second click, since nothing brings a cleared route back.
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

-- A farm's stop is ShyFarm's to end. With ShyFarm off (turned off now, or gone at a reload) nothing would: it
-- goes with it.
Shy:On("SHY_SLEPT", function(a)
	if a and a.suffix == "Farm" and ns.char then Plan.EndFarm() end
end)
Shy:On("SHY_LOGIN", function()
	if not Shy.addons.Farm and ns.char then Plan.EndFarm() end
end)

-- The game's own waypoint: set on the world map (or by /way) it leads now; cleared, its stop goes.
-- A quest picked goes once it is done with: taken, where it was picked to be taken; else gone from the log
-- (handed in or abandoned).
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
	-- (A pin borrowed for its chat link is no waypoint of the player's.)
	if clearing or Shy.UI.PinBorrowed() then return end
	local point = C_Map.HasUserWaypoint() and C_Map.GetUserWaypoint()
	-- (A pin set from a chat link has a plain { x, y } position, not a vector: read the fields.)
	local x, y = point and point.position and point.position.x, point and point.position and point.position.y
	if point and point.uiMapID and x and y then
		x, y = x * UNITS, y * UNITS
		local own = Saved().own
		if own and own.map == point.uiMapID and math.abs(own.x - x) <= SAME and math.abs(own.y - y) <= SAME then return end
		-- (Already a stop: the same pin said again, as the game does at login or when a borrowed pin is put back.)
		if Plan.Has(point.uiMapID, x, y) then return end
		Plan.Go({ map = point.uiMapID, x = x, y = y, title = "Waypoint", from = "map" })
		return
	end
	-- Cleared: its stop goes.
	local stops = Plan.List()
	for i = #stops, 1, -1 do
		if stops[i].from == "map" then
			Gone(table.remove(stops, i))
			Changed()
		end
	end
end)
