-- The route: an ordered list of stops (R.stops) that the card, arrow and map pins all read.
--
-- stop.kind is "turnin", "pickup", "goal" (work on a quest), "guide" (a followed guide's live step), "zone" (a
-- suggestion when little is in reach), "fly" (a ride: flight, boat, zeppelin, tram or portal) or "errand"
-- (R.AddErrand). Nearest first, except that a quest the player singled out leads, then the guide's steps.
--
-- For quests in the log, the client's position is used where it has one, and our data otherwise.

local ADDON, ns = ...
local T = ns.T
local D, W, L, Z, G = ns.Data, ns.World, ns.Log, ns.Zones, ns.Guide

local R = {}
ns.Route = R

R.stops = {}
R.offered = {}               -- optional catch-up steps, off the route (GuideStops)
R.watched = {}               -- quests whose creature ShyScanner watches for: on the card, off the route
-- Why an earlier guide step is offered again, by stop.catch.
ns.CATCH_WHY = {
	carried = "Optional: you passed this one earlier.",
	ahead = "Optional: a later step needs it.",
	easy = "Optional: close by and worth it.",
	dungeon = "For a dungeon you can run now.",
	leaving = "Your guide won't be back in this zone, so this is your last chance.",
}
local UNITS = 10000          -- the data's map coordinates run 0 to this
-- What goes before the guide's step, and when the order holds. Distances are in yards.
local RULES = {
	atHand = 4,  -- with fewer steps than this in reach, suggest zones
	handInReach = 1500,  -- a turn-in this near goes before a guide's grind
	handInNear = 600,  -- ... and this near before a guide step with no position
	workReach = 200,  -- an objective this near goes before the guide's step
	ownReach = 150,  -- a class quest this near is picked up before the guide's step
	onTheWay = 300,  -- a stop may add this much to the walk to the guide's step
	inPassing = 60,  -- ... but only this much when the guide has a step for that objective soon
	stay = 1.3,  -- a stop that led stays first until it's this many times farther than the nearest
	atWork = 90,  -- this near the objective being worked on, it keeps the lead (mixed mobs would swap it)
	buyNear = 1000,  -- a quest item is bought from a vendor this near
	grindReach = 3000,  -- a quest this near to pick up, work on or turn in replaces a grind
	untangle = 14,  -- how many stops from the first have their order improved
	ownHere = 40,  -- an errand this near goes before the first stop the player added (YourWay)
	ownWay = 60,  -- ... or one that adds no more than this to the walk there
	above = 2,  -- levels above the player that a fight can be and still be in reach
	shop = { sells = true, auction = true },  -- source.how of things you pay for: a person to go to, not an area
	house = "the auction house",
}

-- The singled-out quest

-- The client super-tracks every quest you accept, and keeps that across a reload. So the player's choice is
-- saved when it's made (ns.char.singled), not read from super-tracking.
local AUTO = 1               -- seconds after an accept in which super-tracking counts as the client's doing
local took, pointed = {}, {} -- quest -> when it was accepted, and when it was last super-tracked
local ours = {}              -- quest -> when we restored super-tracking to it (R.Repoint)
local quiet                  -- quest super-tracked only to show the way (R.Go), not a choice
local lost, lostAt           -- the choice when super-tracking was last cleared, and when

function R.Heard(event, id)
	if event == "QUEST_ACCEPTED" then
		took[id] = GetTime()
		-- SUPER_TRACKING_CHANGED can arrive before QUEST_ACCEPTED.
		if ns.char.singled == id and pointed[id] and took[id] - pointed[id] <= AUTO then ns.char.singled = nil end
	elseif event == "QUEST_REMOVED" then
		took[id], pointed[id], ours[id] = nil, nil, nil
		if quiet == id then quiet = nil end
		if ns.char.singled == id then ns.char.singled = nil end
	elseif event == "SUPER_TRACKING_CHANGED" then
		local quest = C_SuperTrack.GetSuperTrackedQuestID() or 0
		if quest ~= quiet then quiet = nil end
		if quest ~= 0 and ours[quest] and GetTime() - ours[quest] <= AUTO then
			-- Set by R.Repoint, so no choice changed.
			ours[quest] = nil
		elseif quest == 0 then
			lost, lostAt = ns.char.singled, GetTime()
			ns.char.singled = nil
		elseif quest == quiet then
			ns.char.singled = nil
		else
			pointed[quest] = GetTime()
			local auto = took[quest] ~= nil and pointed[quest] - took[quest] <= AUTO
			ns.char.singled = not auto and quest or nil
		end
	end
end

-- The quest the player chose to super-track, or 0.
function R.Singled()
	local id = Shy.Waypoint.QuestID()
	if quiet and id ~= quiet then quiet = nil end
	if id ~= 0 and id == ns.char.singled then return id end
	return 0
end

-- Singles out a quest picked on the card or the map.
local function Choose(id)
	quiet = nil
	ns.char.singled = id
	Shy.Waypoint.Quest(id)
end

-- Restores super-tracking after the watch list was reordered, keeping the player's choice.
function R.Repoint(id)
	if lost == id and GetTime() - lostAt <= AUTO then ns.char.singled = id end
	-- In combat with the map open, Shy.Waypoint sets it later, so the time is noted then.
	Shy.Waypoint.Quest(id, function() ours[id] = GetTime() end)
end

-- Finding places

-- The nearest quest giver or ender the player can use. A token is { kind, id }, with kind "n" (NPC), "o" (object)
-- or "i" (item that starts a quest).
local function NearestGiver(tokens)
	local best
	for _, token in ipairs(tokens) do
		if token.kind == "n" or token.kind == "o" then
			local thing = D.Thing(token.kind, token.id)
			if thing and (token.kind == "o" or L.Friendly(thing)) then
				-- A patrolling NPC has several places. The key keeps the same one chosen.
				local map, x, y, yards, dungeon = W.Nearest(thing.places, "who" .. token.kind .. token.id)
				if map and (not best or (yards or math.huge) < (best.yards or math.huge)) then
					best = { thing = thing, kind = token.kind, map = map, x = x, y = y, yards = yards, dungeon = dungeon }
				end
			end
		end
	end
	return best
end

-- Which giver or ender to go to: the nearest usable one, or the first usable one if no distance is known, or a
-- start item. Quests for both factions list both factions' NPCs, and the other faction's is never returned.
function R.Usable(tokens)
	if not tokens then return nil end
	local near = NearestGiver(tokens)
	for _, token in ipairs(tokens) do
		if near and token.kind == near.kind and token.id == near.thing.id then return token end
	end
	for _, token in ipairs(tokens) do
		if token.kind == "o" or token.kind == "n" then
			local thing = D.Thing(token.kind, token.id)
			if thing and (token.kind == "o" or L.Friendly(thing)) then return token end
		end
	end
	for _, token in ipairs(tokens) do
		if token.kind ~= "n" and token.kind ~= "o" then return token end
	end
end

-- Nearest source of an item that starts a quest. from = "n" (drops), "o" (holds) or "v" (sells). Unlikely drops and
-- rare spawns don't count (D.Sure), so an item with no better source is only a stop once you carry it.
local function NearestSource(quest)
	local best
	for _, token in ipairs(quest.starts) do
		local start = token.kind == "i" and D.StartItem(token.id)
		local least = start and D.Least(start.sources)
		for _, source in ipairs(start and start.sources or {}) do
			local thing = D.Thing(source.kind, source.id)
			if thing and (source.kind ~= "v" or L.Friendly(thing)) and D.Sure(source, least) then
				local map, x, y, yards, dungeon = W.Nearest(thing.places)
				if map and (not best or (yards or math.huge) < (best.yards or math.huge)) then
					best = { thing = thing, from = source.kind, item = token.id, chance = source.chance,
						map = map, x = x, y = y, yards = yards, dungeon = dungeon }
				end
			end
		end
	end
	return best
end
R.NearestSource = NearestSource

-- Is a quest worth the walk
-- An available quest is a stop only if it isn't too high and its XP beats grinding for the time its trip (giver,
-- each objective, ender) takes. Others keep their map pin.

local TRIP = {
	hard = 2,  -- levels above the player a quest can be: what you fight for it is about its level (RULES.above)
	long = 5000,  -- yards: too far for a quest of unknown XP
}
-- Yards a minute, on foot or mounted.
function TRIP.Walk() return Shy.Way.Pace() * 60 end
local trips = {}             -- quest .. giver -> yards, or false when it leaves the continent

-- Returns yards, north and west of the nearest place in `lists` to a world point.
local function From(lists, continent, north, west)
	local least, n, w
	for _, places in ipairs(lists) do
		for _, place in ipairs(places) do
			for i = 1, #place.points, 2 do
				local c, pn, pw = W.ToWorld(place.map, place.points[i], place.points[i + 1])
				if c == continent and pn then
					local yards = W.Between(north, west, pn, pw)
					if not least or yards < least then least, n, w = yards, pn, pw end
				end
			end
		end
	end
	return least, n, w
end

-- Yards a quest takes from its giver, or nil when part of it is on another continent.
local GoalPlaces   -- below
local function Trip(quest, giver)
	local key = quest.id .. giver.kind .. giver.thing.id
	local trip = trips[key]
	if trip == nil then
		local continent, north, west = W.ToWorld(giver.map, giver.x, giver.y)
		trip = 0
		for _, token in ipairs(quest.goals) do
			local lists = {}
			GoalPlaces(token, lists)
			if #lists > 0 and trip then
				local yards, n, w = From(lists, continent, north, west)
				if yards then trip, north, west = trip + yards, n, w else trip = false end
			end
		end
		if trip then
			local lists = {}
			for _, token in ipairs(quest.ends) do
				local thing = D.Thing(token.kind, token.id)
				if thing and (token.kind == "o" or L.Friendly(thing)) then lists[#lists + 1] = thing.places end
			end
			local yards = #lists > 0 and From(lists, continent, north, west)
			if #lists > 0 then trip = yards and trip + yards or false end
		end
		trips[key] = trip
	end
	return trip or nil
end

-- XP a minute from grinding, estimated low.
local function Fighting()
	return 45 + 5 * L.Level()
end

-- Returns true, or false, the reason as text, and "level" or "elite" for those two reasons.
function R.Worth(quest, giver)
	if quest.level > L.Level() + TRIP.hard then return false, "Level " .. quest.level .. ": too high for now", "level" end
	-- An escort past elites waits until you outlevel them.
	local elite = ns.Escort and ns.Escort.Perilous(quest.id)
	if elite then return false, ("The walk passes elite %s, level %d"):format(elite.name, elite.maxLevel), "elite" end
	if not giver then return true end
	local trip = Trip(quest, giver)
	if not trip then return false, "Part of it is on another continent" end
	local pays = L.Pays(quest)
	if not pays then
		if trip > TRIP.long then return false, ("About %s of travel"):format(W.Yards(trip)) end
		return true
	end
	-- A quest that unlocks others is always worth it.
	if pays < trip / TRIP.Walk() * Fighting() and not L.Opens(quest) then
		return false, ("About %s of travel for %d XP"):format(W.Yards(trip), pays)
	end
	return true
end

function R.WorthOffer(quest)
	return R.Worth(quest, NearestGiver(quest.starts))
end

-- Catching up a chain. A quest whose earlier quests aren't done (L.Owed) is worth going back for when the whole
-- chain pays at least what grinding would in the same time. This is only checked when one of the earlier quests
-- pays reduced XP. Otherwise the chain is always worth it.
local CATCH_MINUTES = 2      -- a quest's talking, fighting and turn-in, besides the walk
local catching = { key = nil }

-- XP a quest gives (nil if unknown) and the minutes it takes.
local function Takes(quest)
	local giver = NearestGiver(quest.starts)
	local trip = giver and Trip(quest, giver) or 0
	return L.Pays(quest), trip / TRIP.Walk() + CATCH_MINUTES
end

function R.Catching(quest)
	local key = L.ChainsKey()
	if catching.key ~= key then
		catching = { key = key }
	end
	local known = catching[quest.id]
	if known ~= nil then return known end
	local owed, low = L.Owed(quest.id), false
	for _, id in ipairs(owed) do
		local before = D.Quest(id)
		if before and L.Share(before.level) < 1 then low = true end
	end
	local worth = true
	if low then
		local pays, minutes = Takes(quest)
		for _, id in ipairs(owed) do
			local before = D.Quest(id)
			local xp, more = Takes(before)
			if xp == nil or pays == nil then
				pays = nil
				break
			end
			pays, minutes = pays + xp, minutes + more
		end
		-- Unknown XP counts as worth it.
		worth = pays == nil or pays >= minutes * Fighting()
	end
	catching[quest.id] = worth
	return worth
end

-- The quest that gives `item` as its reward and is turned in to `npc`, or nil.
local function RewardOf(item, npc)
	if not item.given then return nil end
	for _, quest in ipairs(item.given) do
		local data = D.Quest(quest)
		if data then
			for _, ender in ipairs(data.ends) do
				if ender.kind == "n" and ender.id == npc then return quest end
			end
		end
	end
	return nil
end

-- GoalPlaces' working state and helpers. It's reused between calls to save garbage, which works because GoalPlaces
-- never calls itself. A `from` with `pooled` set has its records reused too, so read it before the next call.
local GP = { found = {}, n = 0, NONE = {}, depth = 0, pools = {}, DEEPEST = 8, steep = { lists = {}, from = { pooled = true } } }
-- chance: percent of kills that drop the item, or nil if unknown.
function GP.Add(out, ground, from, thing, how, chance, quest)
	out[#out + 1] = ground and D.Ground(thing) or thing.places
	if GP.also then GP.also[#GP.also + 1] = D.Ground(thing) end
	if from then
		local record = from.pooled and from[#out]
		if record then
			record.name, record.how, record.id, record.chance = thing.name, how, thing.id, chance
			record.needs, record.quest, record.item, record.who, record.count = GP.needs, quest, GP.wanted, nil, nil
		else
			from[#out] = { name = thing.name, how = how, id = thing.id, chance = chance, needs = GP.needs, quest = quest, item = GP.wanted }
		end
	end
end
function GP.Above(thing) return (thing.maxLevel or 0) > L.Level() + RULES.above end
function GP.Ranked(thing) return (thing.rank or 0) > 0 end
-- False for a drop with no known chance when another creature has one.
function GP.Stands(how, chance) return how ~= "drops" or not GP.measured or (chance ~= nil and chance > 0) end
-- Adds one source of the item to `found`, a flat list with six values each: thing, how, chance, quest, above, ranked.
function GP.Found(thing, how, chance, quest, fought)
	local above, ranked = fought and GP.Above(thing), fought and GP.Ranked(thing)
	local found, at = GP.found, GP.n
	found[at + 1], found[at + 2], found[at + 3], found[at + 4], found[at + 5], found[at + 6] = thing, how, chance, quest, above, ranked
	GP.n = at + 6
	if not above and not ranked then
		GP.near = true
		GP.known = GP.known or GP.Stands(how, how == "drops" and chance or nil)
	end
end

-- Appends to `out` a list of places for each way to work on a goal.
--   token   kind "c" creature, "o" object, "k" any of several creatures, "s" an item the quest needs but doesn't
--           count, anything else an item it counts
--   ground  true for the spawn points (D.Ground) instead of thing.places
--   from    filled so from[n] describes out[n]: { name, id, how, chance, item, needs, quest, who, count }
--             how    "kill", "use", "sells", "holds", "drops", "gives" (hands it over) or "auction"
--             quest  for "gives", the quest that rewards the item
--             needs  the item's name, for kind "s"
--             count  for "auction", how many are still to buy (`who` is the auctioneer)
--   every   keep sources that are too high, elite or rare, and don't use the auction house
--   owed    keep an NPC whose quest gives the item while that quest is in the log and not done
--   farmed  where the item is farmed, even if it would be bought at auction
--   also    also filled with the spawn points of each list in `out`
function GoalPlaces(token, out, ground, from, every, owed, farmed, also)
	GP.needs, GP.wanted, GP.also = nil, nil, also
	if token.kind == "c" or token.kind == "o" then
		local thing = D.Thing(token.kind, token.id)
		if thing then GP.Add(out, ground, from, thing, token.kind == "c" and "kill" or "use") end
	elseif token.kind == "k" then
		for _, id in ipairs(token.ids) do
			local npc = D.Npc(id)
			if npc then GP.Add(out, ground, from, npc, "kill") end
		end
	else
		local item = D.Item(token.id)
		if item then
			GP.wanted = item.id
			if token.kind == "s" then GP.needs = item.name end
			local bought, count = false, nil
			if item.hands and not every and not farmed then
				bought, count = R.Bought(item.id)
				-- R.Bought can call GoalPlaces, which clears this.
				GP.also = also
				local watch = GP.watch
				if watch then watch[#watch + 1], watch[#watch + 2], watch[#watch + 3] = item.id, bought, count or false end
			end
			if bought then
				for _, npc in ipairs(ns.Stock.Auctioneers(true)) do
					GP.Add(out, ground, from, npc, "auction")
					if from then from[#out].name, from[#out].who, from[#out].count = RULES.house, npc.name, count end
				end
				return
			end
			-- A creature with no known chance gets the lowest known one, so a guess never looks like the quickest way.
			local least
			for _, source in ipairs(item.sources) do
				if source.chance and (not least or source.chance < least) then least = source.chance end
			end
			-- Every source is listed, since the nearest is usually best, with two exceptions:
			--   Creatures too high for the player are dropped if any ordinary source is in reach (GP.near), however
			--   far away and whatever its chance. With none in reach they all stay, and the stop says it's too high.
			--   Elites, rares and bosses are dropped only if an ordinary source is known to give it (GP.known). A
			--   creature listed without a chance may never drop it.
			GP.n, GP.near, GP.known = 0, false, false
			GP.measured = false      -- whether any creature has a known chance
			for _, source in ipairs(item.sources) do
				if source.kind == "n" and source.chance then GP.measured = true end
			end
			local found = GP.found
			for _, source in ipairs(item.sources) do
				local thing = D.Thing(source.kind, source.id)
				-- A vendor seen without it (Stock.lua).
				local out = source.kind == "v" and ns.Stock ~= nil and ns.Stock.Out(source.id, item.id)
				if out and GP.watch and ns.Stock.OutUntil then
					local back = ns.Stock.OutUntil(source.id, item.id)
					if back and (not GP.watch.back or back < GP.watch.back) then GP.watch.back = back end
				end
				if thing and not out and (source.kind ~= "v" or L.Friendly(thing)) and not (source.kind == "n" and D.Dropless(source.id, item.id)) then
					-- A quest NPC listed without a drop chance hands the item over. Never something to kill.
					local gives = source.kind == "n" and not source.chance and (thing.gives or thing.takes) ~= nil
					local how = source.kind == "v" and "sells" or source.kind == "o" and "holds" or gives and "gives" or "drops"
					local reward = gives and RewardOf(item, source.id) or nil
					-- With that quest in the log and not done, the quest's stops lead to the item.
					local entry = reward and not owed and L.entries[reward]
					if not (entry and not entry.complete) then
						GP.Found(thing, how, source.chance, reward, source.kind == "n" and how ~= "sells")
						if how == "drops" and not source.chance then found[GP.n - 3] = least end
					end
				end
			end
			for _, id in ipairs(item.more or GP.NONE) do
				local npc = not D.Dropless(id, item.id) and D.Npc(id)
				if npc then
					GP.Found(npc, "drops", nil, nil, true)
					found[GP.n - 3] = least
				end
			end
			local near, known = GP.near, GP.known
			for at = 0, GP.n - 6, 6 do
				if every or not ((near and found[at + 5]) or (known and found[at + 6])) then
					GP.Add(out, ground, from, found[at + 1], found[at + 2], found[at + 3], found[at + 4])
				end
			end
			-- Cleared so the data's records can be collected.
			for i = 1, GP.n do found[i] = false end
			GP.n = 0
		end
	end
end

-- The highest level of a creature that's too high for the player (RULES.above), or nil. NPCs you only talk to or
-- visit are nil too: the data lists those goals as creatures, like kills.
local function Steep(source, quest)
	if not source or not source.id or (source.how ~= "kill" and source.how ~= "drops") then return nil end
	if source.how == "kill" and D.Visits(quest, source.id) then return nil end
	local npc = D.Npc(source.id)
	if not npc or (npc.maxLevel or 0) <= L.Level() + RULES.above then return nil end
	if npc.gives or npc.takes or (npc.side ~= "" and npc.side == L.Side()) then return nil end
	return npc.maxLevel
end
-- Notes on the card's first row.
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, function(stop)
	if stop.steep then return ("Level %d fight: %d above you"):format(stop.steep, stop.steep - L.Level()) end
	-- A camp in reach, with one creature in it that's too high (SteepAt).
	if stop.later then return ("Leave %s for later: level %d"):format(stop.later.name, stop.later.level) end
end)
-- Other creatures can take the same spawn points (I.Rivals), so killing them helps.
table.insert(ns.cardNotes, function(stop)
	local source = stop.source
	if not source or not source.id or (source.how ~= "kill" and source.how ~= "drops") then return nil end
	local I = ns.Index
	if not (I and I.Rivals) then return nil end
	local rivals, wanted = I.Rivals(source.id), D.Npc(source.id)
	if not (rivals and wanted) then return nil end
	local kinds = I.Kinds(rivals)
	return { text = #rivals == 1 and ("Kill %s too"):format(kinds) or "Kill the others here too", tip = { title = "Shared spawns",
		text = ("%s share these spots with %s. Kill those too. Each one frees a spot for yours."):format(Shy.Plural(wanted.name), kinds) } }
end)

-- Areas
-- Where to work on something with many spawns. Terms used in the rest of the file:
--   ground  a list of spawn points (D.Ground), or the circles drawn round them (set.radius)
--   area    a group of spawns with no gap over AREA.link
--   camp    a dense spot in an area. Its heart is the spawn with the most others near it, and the stop goes there.
--           An area can have several.
--   exact   something with only a few set spawns, like a named creature or a lever (Exact, Pinned). The stop leads
--           right to it, and it's never treated as an area.
--   among   the player is already in the area, so the card and arrow say "here" instead of giving directions
--
-- Stand picks the camp where the work is done soonest: the walk, plus the wait for respawns when there aren't enough
-- spawns. Once the player is in an area it keeps them there, unless another camp costs less than AREA.leave of
-- staying. AREA.better keeps it from flipping between two similar camps.
--
-- The client also has rough areas for some quests (GameArea). They're used only for objectives our data has no
-- spawns for.
local AREA = { link = 300,   -- yards between spawns of one area, at most
	cellsPerLink = 1.5,      -- grid cells per link, so any two spawns in a cell are within a link (Areas)
	radius = 40,             -- yards round a spawn that count as its ground (the same as Ground.lua's RADIUS)
	better = 0.85,           -- another camp wins once it costs less than this share of the kept one
	heart = 120,             -- yards: spawns this near count toward how dense a spot is
	camp = 150,              -- yards: a camp's radius, and the least distance between two hearts
	respawn = 300,           -- seconds before a spawn is back
	stay = 450,              -- yards: camps this near, in the same area, count as where the player is
	leave = 0.5,             -- another camp leads once it costs less than this share of staying
	walked = 3,              -- how many of the cheapest camps get their real walking distance (W.Walked)
	none = {} }              -- an empty list. Never write to it
-- Yards per second on foot or mounted. Turns seconds of work into yards of walking. Cached, since every comparison
-- of camps asks for it.
function AREA.Stride()
	local way = Shy.Way
	if not AREA.pace or AREA.paceOf ~= way then AREA.pace, AREA.paceOf = (way.Pace()), way end
	return AREA.pace
end
Shy:On("SHY_TERRAIN", function() AREA.pace = nil end)
-- How long an objective takes. Used here and by the time estimates further down (Effort).
local EFFORT = {
	fight = 45,  -- seconds a kill takes when the data doesn't say
	handle = 20,  -- seconds to use, pick up or buy something
	most = 40,  -- kills to count for one dropped item, at most
	crowd = 1.5,  -- finding the next one takes this many times as long, with other players around
	asked = 8,  -- how many of each a quest not in the log is assumed to need
	stride = 7,  -- yards a second on foot, for walking between spawns
	apart = 300,  -- yards between two spawns, at most. Farther is another place
}
-- Seconds a kill takes at the player's level and class.
function EFFORT.Fight()
	return D.KillSeconds(L.Level(), L.Class()) or EFFORT.fight
end

-- The work left for `left` of something: need = how many spawns to kill or use, each = seconds per spawn.
local function Asks(how, chance, left)
	local need = math.max(1, left or 1)
	if how == "drops" then need = math.min(EFFORT.most, need / (math.max(1, chance or 100) / 100)) end
	local fight = how == "kill" or how == "drops" or how == "loot"
	return { need = need, each = fight and EFFORT.Fight() or EFFORT.handle, fight = fight }
end

-- Seconds to get `need` from a camp of `supply` spawns, `each` seconds apiece. After clearing the camp once, the
-- respawns set the pace if they're slower.
local function CampTime(supply, need, each)
	supply = math.max(1, supply)
	if need <= supply then return need * each end
	return supply * each + (need - supply) * math.max(each, AREA.respawn / supply)
end
local areaSets = setmetatable({}, { __mode = "k" })   -- ground -> its areas on areasOn (Areas)
local areasOn                -- the continent areaSets is for
local stood, standing = {}, 0   -- Stand's last choice by key ({ ground, area, camp }), and how many

AREA.defaultAsk = { need = 1, each = EFFORT.handle, fight = false }
AREA.areaScratch = { parent = {}, cells = {}, order = {}, named = {}, pool = {} }
AREA.tempSet = { n = 0, north = {}, west = {}, map = {}, x = {}, y = {}, area = {}, areas = 0, radius = AREA.radius }
function AREA.AreaRoot(parent, i)
	while parent[i] ~= i do
		parent[i] = parent[parent[i]]
		i = parent[i]
	end
	return i
end

-- Groups a ground's spawns on the player's continent into areas. Returns a set: n spawns in parallel lists (north,
-- west, map, x, y), area[i] the area spawn i is in, areas how many there are, radius in yards. Dungeons are left out.
--   on  another continent to use instead. Returns the shared AREA.tempSet, so read it before the next call.
local function Areas(ground, on)
	local set
	if not on then
		if areasOn ~= W.continent then
			wipe(areaSets)
			areasOn = W.continent
		end
		set = areaSets[ground]
		if set then return set end
		set = { n = 0, north = {}, west = {}, map = {}, x = {}, y = {}, area = {}, areas = 0, radius = ground.radius or AREA.radius }
	else
		set = AREA.tempSet
		set.n, set.areas, set.radius, set.squares, set.camps = 0, 0, ground.radius or AREA.radius, nil, nil
	end
	local want = on or areasOn
	local sn, sw, sm, sx, sy = set.north, set.west, set.map, set.x, set.y
	local total = 0
	for _, place in ipairs(ground) do
		local points = place.points
		for i = 1, place.dungeon and 0 or #points, 2 do
			local continent, north, west = W.ToWorld(place.map, points[i], points[i + 1])
			if north and continent == want then
				total = total + 1
				sn[total], sw[total], sm[total], sx[total], sy[total] = north, west, place.map, points[i], points[i + 1]
			end
		end
	end
	set.n = total
	if total == 0 then
		if not on then areaSets[ground] = set end
		return set
	end
	-- Union-find over a grid. A cell is small enough to be one area, so only the first close pair between two
	-- neighboring cells is needed to join them.
	local link = math.max(AREA.link, set.radius * 3)
	local size, reach = link / AREA.cellsPerLink, link * link
	local scratch = AREA.areaScratch
	local parent, cells, order, named, pool = scratch.parent, scratch.cells, scratch.order, scratch.named, scratch.pool
	wipe(cells)
	wipe(named)
	local Root = AREA.AreaRoot
	local floor = math.floor
	local cellCount = 0
	for i = 1, total do
		local column, row = floor(sn[i] / size), floor(sw[i] / size)
		local key = column * 100000 + row
		local cell = cells[key]
		if not cell then
			cell = table.remove(pool) or {}
			cell.column, cell.row, cell.n = column, row, 0
			cells[key] = cell
			cellCount = cellCount + 1
			order[cellCount] = cell
		end
		local cn = cell.n + 1
		cell.n = cn
		cell[cn] = i
		parent[i] = cell[1]
	end
	local span = math.ceil(AREA.cellsPerLink)
	for ci = 1, cellCount do
		local cell = order[ci]
		local cCol, cRow, cLen, cFirst = cell.column, cell.row, cell.n, cell[1]
		for dc = 0, span do
			for dr = dc == 0 and 1 or -span, span do
				local other = cells[(cCol + dc) * 100000 + cRow + dr]
				if other and Root(parent, cFirst) ~= Root(parent, other[1]) then
					local joined = false
					local oLen = other.n
					for a = 1, cLen do
						local i = cell[a]
						local n, w = sn[i], sw[i]
						for b = 1, oLen do
							local k = other[b]
							if (sn[k] - n) ^ 2 + (sw[k] - w) ^ 2 <= reach then
								parent[Root(parent, k)] = Root(parent, i)
								joined = true
								break
							end
						end
						if joined then break end
					end
				end
			end
		end
	end
	for ci = 1, cellCount do
		local cell = order[ci]
		order[ci] = nil
		pool[#pool + 1] = cell
	end
	local areas = 0
	local sa = set.area
	for i = 1, total do
		local root = Root(parent, i)
		local id = named[root]
		if not id then
			areas = areas + 1
			id = areas
			named[root] = id
		end
		sa[i] = id
	end
	set.areas = areas
	if not on then areaSets[ground] = set end
	return set
end

-- True when the data has spawns on the player's continent. If so they're used instead of the client's quest area,
-- which is often far too wide.
local function Spawned(ground)
	return ground ~= nil and Areas(ground).n > 0
end

-- True when a place is within set.radius of one of an area's spawns, the same outline the map draws.
local function OnGround(set, area, north, west)
	local reach = set.radius ^ 2
	for i = 1, set.n do
		if set.area[i] == area and (set.north[i] - north) ^ 2 + (set.west[i] - west) ^ 2 <= reach then return true end
	end
	return false
end

-- The area a place is in, or nil. set.squares is a grid that keeps it to nearby spawns.
local function AreaAt(set, north, west)
	local reach = set.radius
	local squares = set.squares
	if not squares then
		squares = {}
		for i = 1, set.n do
			local cell = math.floor(set.north[i] / reach) * 100000 + math.floor(set.west[i] / reach)
			local list = squares[cell]
			if not list then
				list = {}
				squares[cell] = list
			end
			list[#list + 1] = i
		end
		set.squares = squares
	end
	local column, row = math.floor(north / reach), math.floor(west / reach)
	local least, best = reach * reach, nil
	for c = column - 1, column + 1 do
		for r = row - 1, row + 1 do
			for _, i in ipairs(squares[c * 100000 + r] or AREA.none) do
				local apart = (set.north[i] - north) ^ 2 + (set.west[i] - west) ^ 2
				if apart <= least then least, best = apart, set.area[i] end
			end
		end
	end
	return best
end

-- Working tables for Camps, reused between calls.
AREA.campScratch = {
	c = { n = 0, north = {}, west = {}, map = {}, x = {}, y = {}, area = {} },
	near = {}, wide = {}, dense = {}, order = {}, taken = {}, pool = {}, out = {}, outPool = {},
}
function AREA.CampsByDense(a, b)
	local d = AREA.campScratch.dense
	if d[a] ~= d[b] then return d[a] > d[b] end
	return a < b
end
-- Spawn indexes by grid cell, `reach` yards wide. With `pool`, lists are reused and their length is in .n.
function AREA.BuildSquares(c, reach, into, pool)
	local squares = into and wipe(into) or {}
	local floor = math.floor
	local cn, cw = c.north, c.west
	for i = 1, c.n do
		local cell = floor(cn[i] / reach) * 100000 + floor(cw[i] / reach)
		local list = squares[cell]
		if not list then
			if pool then
				list = table.remove(pool) or {}
				list.n = 0
			else
				list = {}
			end
			squares[cell] = list
		end
		if pool then
			local n = list.n + 1
			list.n = n
			list[n] = i
		else
			list[#list + 1] = i
		end
	end
	return squares
end

-- Finds a set's camps, densest first. Each one has its heart's position, area, and:
--   dense    how many spawns are near the heart, closer ones counting more (1 when alone)
--   supply   how many are within AREA.camp of it
--   members  their indexes in the set
-- The result also has most (the largest supply) and Count(area, north, west), the spawns within AREA.camp of a place.
--   inner      spawn lists to find the camps from instead, for a client quest area. Its camps then have the whole
--              area as members, and an area with none of those spawns gets one camp in its middle.
--   campsOnly  for R.CampsOf: no members or Count, and a shared result that the next call overwrites
-- Cached on the set, except with campsOnly.
local function Camps(set, inner, campsOnly)
	local key = ""
	if not campsOnly then
		for _, ground in ipairs(inner or AREA.none) do key = key .. tostring(ground) end
		set.camps = set.camps or {}
		local made = set.camps[key]
		if made then return made end
	end
	local scratch = AREA.campScratch
	local c
	if key ~= "" then
		c = { n = 0, north = {}, west = {}, map = {}, x = {}, y = {}, area = {} }
		local cn, cw, cm, cx, cy, ca = c.north, c.west, c.map, c.x, c.y, c.area
		local total = 0
		for _, ground in ipairs(inner) do
			local from = Areas(ground)
			for i = 1, from.n do
				local area = AreaAt(set, from.north[i], from.west[i])
				if area then
					total = total + 1
					cn[total], cw[total], cm[total], cx[total], cy[total], ca[total] =
						from.north[i], from.west[i], from.map[i], from.x[i], from.y[i], area
				end
			end
		end
		c.n = total
	else
		c = set
	end
	local heart = AREA.heart
	local pool = scratch.pool
	local near = AREA.BuildSquares(c, heart, scratch.near, pool)
	local dense, order = scratch.dense, scratch.order
	local cn, cw, ca, reach = c.north, c.west, c.area, heart * heart
	local floor = math.floor
	local count = c.n
	for i = 1, count do
		local thick = 0
		local north, west, area = cn[i], cw[i], ca[i]
		local column, row = floor(north / heart), floor(west / heart)
		for cc = column - 1, column + 1 do
			for r = row - 1, row + 1 do
				local square = near[cc * 100000 + r]
				if square then
					for s = 1, square.n do
						local k = square[s]
						local apart = (cn[k] - north) ^ 2 + (cw[k] - west) ^ 2
						if ca[k] == area and apart <= reach then thick = thick + (1 - apart / reach) ^ 2 end
					end
				end
			end
		end
		dense[i], order[i] = thick, i
	end
	for k, list in pairs(near) do
		pool[#pool + 1] = list
		near[k] = nil
	end
	for i = count + 1, #order do order[i] = nil end
	table.sort(order, AREA.CampsByDense)
	local camp = AREA.camp
	local campSq = camp * camp
	local wide = campsOnly and AREA.BuildSquares(c, camp, scratch.wide, pool) or AREA.BuildSquares(c, camp)
	local taken = wipe(scratch.taken)
	local made
	if campsOnly then
		made = scratch.out
		local outPool = scratch.outPool
		for i = #made, 1, -1 do
			outPool[#outPool + 1] = made[i]
			made[i] = nil
		end
	else
		made = {}
	end
	local cm, cx, cy = c.map, c.x, c.y
	for idx = 1, count do
		local i = order[idx]
		if not taken[i] then
			local oneN, oneW, oneArea = cn[i], cw[i], ca[i]
			local supply = 0
			local members = not campsOnly and {} or nil
			local column, row = floor(oneN / camp), floor(oneW / camp)
			for cc = column - 1, column + 1 do
				for r = row - 1, row + 1 do
					local square = wide[cc * 100000 + r]
					if square then
						local slen = campsOnly and square.n or #square
						for s = 1, slen do
							local k = square[s]
							if ca[k] == oneArea and (cn[k] - oneN) ^ 2 + (cw[k] - oneW) ^ 2 <= campSq then
								taken[k] = true
								supply = supply + 1
								if members then members[supply] = k end
							end
						end
					end
				end
			end
			if campsOnly then
				local one = table.remove(scratch.outPool) or {}
				one.map, one.x, one.y, one.north, one.west, one.area, one.dense, one.supply =
					cm[i], cx[i], cy[i], oneN, oneW, oneArea, dense[i], supply
				made[#made + 1] = one
			else
				made[#made + 1] = { map = cm[i], x = cx[i], y = cy[i], north = oneN, west = oneW, area = oneArea,
					dense = dense[i], supply = supply, members = members }
			end
		end
	end
	if campsOnly then
		for k, list in pairs(wide) do
			pool[#pool + 1] = list
			wide[k] = nil
		end
		return made
	end
	if key ~= "" then
		-- With `inner`: whole areas as members, and a camp in the middle of an area that has none.
		local whole, has = {}, {}
		for _, one in ipairs(made) do has[one.area] = true end
		local sumN, sumW = {}, {}
		for i = 1, set.n do
			local area = set.area[i]
			whole[area] = whole[area] or {}
			whole[area][#whole[area] + 1] = i
			sumN[area], sumW[area] = (sumN[area] or 0) + set.north[i], (sumW[area] or 0) + set.west[i]
		end
		for _, one in ipairs(made) do one.members = whole[one.area] end
		for area = 1, set.areas do
			if not has[area] and whole[area] then
				local wCount = #whole[area]
				local best, least
				for _, i in ipairs(whole[area]) do
					local apart = (set.north[i] - sumN[area] / wCount) ^ 2 + (set.west[i] - sumW[area] / wCount) ^ 2
					if not least or apart < least then best, least = i, apart end
				end
				made[#made + 1] = { map = set.map[best], x = set.x[best], y = set.y[best], north = set.north[best], west = set.west[best],
					area = area, dense = 1, supply = 1, members = whole[area], middle = true }
			end
		end
	end
	made.most = 1
	for _, one in ipairs(made) do made.most = math.max(made.most, one.supply) end
	-- Called for every comparison, so it must not create tables.
	function made.Count(area, north, west)
		local found = 0
		local column, row = floor(north / camp), floor(west / camp)
		for cc = column - 1, column + 1 do
			for r = row - 1, row + 1 do
				for _, k in ipairs(wide[cc * 100000 + r] or AREA.none) do
					if ca[k] == area and (cn[k] - north) ^ 2 + (cw[k] - west) ^ 2 <= campSq then found = found + 1 end
				end
			end
		end
		return found
	end
	set.camps[key] = made
	return made
end

-- How many spawns can be worked from a place in an area: those round it, or the largest camp within AREA.stay.
-- 0 outside every area. `area` is found from the place if not given.
local function Supply(set, camps, north, west, area)
	area = area or AreaAt(set, north, west)
	if not area then return 0 end
	local most = camps.Count(area, north, west)
	for _, camp in ipairs(camps) do
		if camp.area == area and (camp.north - north) ^ 2 + (camp.west - west) ^ 2 <= AREA.stay ^ 2 then most = math.max(most, camp.supply) end
	end
	return most
end

-- Seconds the work takes at a ground's largest camp, or nil with no spawns on this continent.
local function Base(ground, inner, ask)
	local set = Areas(ground)
	if set.n == 0 then return nil end
	ask = ask or AREA.defaultAsk
	return CampTime(Camps(set, inner).most, ask.need, ask.each)
end
-- Compares sources of the same thing by how long they take, so a creature that drops an item 1 in 20 beats a nearer
-- one that drops it 1 in 100. Returns, by list, the extra time over the best of its group, as yards of walking.
-- Takes the same arguments as Stand. The result is overwritten by the next call.
AREA.yields = { extra = {}, bases = {}, best = {} }
local function Yields(lists, solid, inner, asks, groups)
	local kept = AREA.yields
	local extra, bases, best = kept.extra, kept.bases, kept.best
	wipe(extra)
	if not groups then return extra end
	wipe(bases)
	wipe(best)
	for index, ground in ipairs(lists) do
		local group = groups[index]
		-- People to talk to or buy from are left out. Only their distance counts.
		local ask = asks and asks[index]
		if group ~= nil and (solid[index] or (ask and ask.fight)) then
			local base = Base(ground, solid[index] and inner and inner[index] or nil, ask)
			bases[index] = base
			if base and (not best[group] or base < best[group]) then best[group] = base end
		end
	end
	local stride = AREA.Stride()
	for index, base in pairs(bases) do extra[index] = (base - best[groups[index]]) * stride end
	return extra
end

-- Working tables for Stand. It compares hundreds of camps in one build, so they're reused: weighed (every camp),
-- spare (unused entries of it), lists (per list: distances, nearest spawn and cheapest camp by area).
AREA.weighed, AREA.spare, AREA.lists = {}, {}, {}
AREA.on, AREA.cheap, AREA.here, AREA.point, AREA.among = {}, {}, {}, {}, {}
local function Scratch(index, areas)
	local s = AREA.lists[index]
	if not s then
		s = { apart = {}, spot = {}, far = {}, best = {}, at = {} }
		AREA.lists[index] = s
	end
	local spot, far, best, at = s.spot, s.far, s.best, s.at
	for area = 1, areas do spot[area], far[area], best[area], at[area] = nil, nil, nil, nil end
	s.set, s.camps, s.ask, s.base = nil, nil, nil, nil
	return s
end
-- Extra time at a camp of `supply` spawns compared to the largest one (`base` seconds), as yards of walking.
local function Over(ask, base, stride, supply) return (CampTime(supply, ask.need, ask.each) - base) * stride end
-- What a camp or person costs when the two are compared: the walk, plus the extra from Yields.
local function Weighed(each, extra) return each.yards + (extra[each.list] or 0) end
-- Picks where a stop goes for something found in any of `lists` (grounds). Areas use the best camp's heart, people
-- and exact places the nearest spot. Returns nil with none on this continent, or a table with map, x, y, yards and:
--   list    index of the ground it picked
--   among   the player is already where the work is
--   on      the player is in the area it's in
--   areas   how many areas there were to choose from
--   also    other lists whose areas the player is in too
--   entry   the area's nearest spawn, where the work starts
--   cost    yards, counting extra work time (AREA.PriceOf gives it from another place)
-- Arguments, by list where noted:
--   key     remembers the choice under this name, to keep it steady
--   solid   by list: true for an area to work in, false for a person or exact place
--   inner   by list: where the work is inside a client quest area (Camps)
--   asks    by list: the work left (Asks)
--   groups  by list: what it gives. Lists in one group are compared by work time too (Yields). Different groups all
--           have to be done anyway, so only the walk counts.
--   brief   returns a shared table without `also` and `entry`. Read it before the next call.
local function Stand(lists, key, solid, inner, asks, groups, brief)
	if not W.Known() then return nil end
	local north, west = W.north, W.west
	local hold = stood[key]
	local extra = Yields(lists, solid, inner, asks, groups)
	local stride = AREA.Stride()
	local all = AREA.weighed     -- every camp, with its cost
	local spare = AREA.spare
	for index = #all, 1, -1 do
		spare[#spare + 1], all[index] = all[index], nil
	end
	local near, kept, here       -- the best camp, the last choice, and staying where the player is
	local point, wasPoint        -- the nearest person or exact place, and whether one was the last choice
	local areas = 0
	local on = AREA.on           -- lists whose area the player is in: on[list] = true, and the lists in order
	wipe(on)
	for index, ground in ipairs(lists) do
		local set = Areas(ground)
		local reach = set.radius ^ 2  -- distances here are squared yards
		local s = Scratch(index, set.areas)
		local spot, far, apart = s.spot, s.far, s.apart
		for i = 1, set.n do
			local area = set.area[i]
			apart[i] = (set.north[i] - north) ^ 2 + (set.west[i] - west) ^ 2
			if not far[area] or apart[i] < far[area] then spot[area], far[area] = i, apart[i] end
		end
		local camps = solid[index] and Camps(set, inner and inner[index])
		if camps then
			-- A camp's cost is the walk plus its extra time over the largest camp. The full work time isn't
			-- counted: it has to be done anyway, so a quick task shouldn't go first for being quick.
			local ask = asks and asks[index] or AREA.defaultAsk
			local base = CampTime(camps.most, ask.need, ask.each)
			s.set, s.camps, s.ask, s.base = set, camps, ask, base
			local best = s.best      -- by area: its cheapest camp
			areas = areas + set.areas
			local from = #all + 1    -- where this list's camps start in `all`
			for _, camp in ipairs(camps) do
				-- The stop is at the heart, but its distance is to the nearest spawn, where the work starts.
				local first
				for _, i in ipairs(camp.members) do
					if not first or apart[i] < apart[first] then first = i end
				end
				local area = camp.area
				local each = spare[#spare] or { solid = true }
				spare[#spare] = nil
				each.list, each.ground, each.set, each.area, each.camp = index, ground, set, area, camp
				each.map, each.x, each.y, each.yards = camp.map, camp.x, camp.y, math.sqrt(apart[first])
				each.entryNorth, each.entryWest, each.on = set.north[first], set.west[first], far[area] <= reach
				each.cost = each.yards + Over(ask, base, stride, camp.supply) + (extra[index] or 0)
				all[#all + 1] = each
				if not best[area] or each.cost < best[area].cost then best[area] = each end
				if hold and hold.ground == ground and hold.camp == camp then kept = each end
			end
			-- Staying here: the largest camp within AREA.stay, with no walk. A camp farther along a long area
			-- still needs directions. The last choice's area goes before any other.
			local at = s.at          -- by area: the largest camp near the player
			for i = from, #all do
				local each = all[i]
				local camp = each.camp
				if each.on and (camp.north - north) ^ 2 + (camp.west - west) ^ 2 <= AREA.stay ^ 2
					and (not at[each.area] or camp.supply > at[each.area].camp.supply) then
					at[each.area] = each
				end
			end
			for area = 1, set.areas do
				-- The last choice's area holds the player out to its full radius. Another one takes over only at
				-- 0.75 of the radius (0.5625 squared), so walking along an edge doesn't flip between them.
				local mine = kept ~= nil and kept.ground == ground and kept.area == area
				local onArea = best[area] and (mine and best[area].on or far[area] <= reach * 0.5625)
				if onArea then
					if not on[index] then
						on[index] = true
						on[#on + 1] = index
					end
					local cost = Over(ask, base, stride, Supply(set, camps, north, west, area)) + (extra[index] or 0)
					if not here or (mine and not here.mine) or (mine == here.mine and cost < here.cost) then
						here = AREA.here
						here.at, here.cost, here.mine, here.yards = (mine and kept) or at[area] or best[area], cost, mine, math.sqrt(far[area])
						here.entryNorth, here.entryWest = set.north[spot[area]], set.west[spot[area]]
					end
				end
			end
		else
			-- A person or an exact place.
			for area = 1, set.areas do
				local yards = math.sqrt(far[area])
				local cost = yards + (extra[index] or 0)
				if not point or cost < point.cost then
					local i = spot[area]
					point = AREA.point
					point.list, point.ground, point.set, point.area, point.map, point.x, point.y = index, ground, set, area, set.map[i], set.x[i], set.y[i]
					point.yards, point.cost = yards, cost
				end
				wasPoint = wasPoint or (hold ~= nil and hold.ground == ground and hold.area == area and not hold.camp)
			end
		end
	end
	-- The best camp. The AREA.walked cheapest get the extra yards of their real walking route added, since a straight
	-- line says little in hills. One more is looked at with its straight distance: anything after that costs more.
	local take, cheap = AREA.walked + 1, AREA.cheap
	wipe(cheap)
	for _, each in ipairs(all) do
		local cost, n = each.cost, #cheap
		if n < take or cost < cheap[n].cost then
			local at = n < take and n + 1 or n
			while at > 1 and cheap[at - 1].cost > cost do
				cheap[at] = cheap[at - 1]
				at = at - 1
			end
			cheap[at] = each
		end
	end
	for i, each in ipairs(cheap) do
		if near and each.cost >= near.cost then break end
		if i <= AREA.walked and #all > 1 then
			local camp = each.camp
			local straight = W.Between(north, west, camp.north, camp.west)
			each.cost = each.cost + math.max(0, W.Walked(W.continent, north, west, camp.north, camp.west) - straight)
		end
		if not near or each.cost < near.cost then near = each end
	end
	-- The player only leaves for a much cheaper camp of the same thing (AREA.leave), never for another task.
	local same
	if here then
		for _, each in ipairs(all) do
			local alike = each.list == here.at.list or (groups ~= nil and groups[each.list] ~= nil and groups[each.list] == groups[here.at.list])
			if alike and (not same or each.cost < same.cost) then same = each end
		end
	end
	local pick = near
	local stayHere = here and same.cost >= here.cost * AREA.leave * (here.mine and AREA.better or 1)
	if stayHere and kept and not here.mine then
		local alikeKept = kept.list == here.at.list or (groups ~= nil and groups[kept.list] ~= nil and groups[kept.list] == groups[here.at.list])
		if alikeKept and here.at.cost >= kept.cost * AREA.better then
			-- On the way to a better camp of the same thing, a stray spawn of a worse one doesn't stop them.
			-- here.at.cost includes the walk and here.cost doesn't.
			stayHere = false
		end
	end
	if stayHere then
		local at = here.at
		pick = AREA.among
		pick.list, pick.ground, pick.set, pick.area, pick.camp, pick.solid = at.list, at.ground, at.set, at.area, at.camp, true
		pick.map, pick.x, pick.y, pick.yards, pick.on, pick.among, pick.cost = at.map, at.x, at.y, here.yards, true, true, here.cost
		pick.entryNorth, pick.entryWest = here.entryNorth, here.entryWest
	elseif kept and near.cost >= kept.cost * AREA.better then
		pick = kept
	end
	-- A person or exact place that costs less than the camp wins, with the same bias toward the last choice.
	if point and (not pick or Weighed(point, extra) * (wasPoint and AREA.better or 1) < Weighed(pick, extra) * (wasPoint and 1 or AREA.better)) then
		pick = point
	end
	if not pick then return nil end
	if not hold then
		if standing > 400 then
			wipe(stood)
			standing = 0
		end
		standing = standing + 1
		stood[key] = { ground = pick.ground, area = pick.area, camp = pick.camp }
	else
		hold.ground, hold.area, hold.camp = pick.ground, pick.area, pick.camp
	end
	if brief then return pick end
	local also = AREA.none
	if pick.among then
		for _, index in ipairs(on) do
			if index ~= pick.list then
				if also == AREA.none then also = {} end
				also[#also + 1] = index
			end
		end
	end
	-- The fields with an underscore are for AREA.PriceOf.
	local onGround = pick.solid
	local priced = onGround and AREA.lists[pick.list]
	local entry = pick.entryNorth and { north = pick.entryNorth, west = pick.entryWest } or nil
	return { map = pick.map, x = pick.x, y = pick.y, yards = pick.yards, list = pick.list, among = pick.among or false, on = pick.on or false,
		areas = areas, solid = pick.solid, set = pick.set, area = pick.area, also = also, entry = entry, cost = pick.cost or pick.yards,
		supply = pick.camp and pick.camp.supply,
		_camps = priced and priced.camps or nil, _ask = priced and priced.ask or nil,
		_base = priced and priced.base or nil, _stride = onGround and stride or nil }
end
-- A choice's cost for a player at another place, `yards` away from it.
function AREA.PriceOf(spot, at, atWest, yards)
	return yards + (spot.solid and Over(spot._ask, spot._base, spot._stride, Supply(spot.set, spot._camps, at, atWest)) or 0)
end

-- The stop as the route's order measures it. A stop at a camp's heart is measured to where its area starts, through a
-- copy that falls back to the stop. Cached, since ordering asks for every stop many times.
-- The values have to be weak too: each copy points to its stop, and Lua 5.1 would then never free either.
local entered = setmetatable({}, { __mode = "kv" })   -- stop -> its copy
local function Entered(stop)
	local at = stop and stop.stands
	if not (at and at.entry and at.x == stop.x and at.y == stop.y and at.map == stop.map) then return stop end
	local made = entered[stop]
	if not made then
		made = setmetatable({}, { __index = stop })
		entered[stop] = made
	end
	made.north, made.west, made.yards = at.entry.north, at.entry.west, at.yards
	return made
end
if Shy.Memory then Shy.Memory.Cache("route: where a stop's ground begins", function() wipe(entered) end, function()
	local n = 0
	for _ in pairs(entered) do n = n + 1 end
	return n
end) end

-- True for the kinds (ns.HOW) that are done anywhere in an area.
local function Solid(kind)
	return kind == "kill" or kind == "loot" or kind == "gather"
end

-- True for one or two spawns, or up to AREA.few that are nearly all far apart.
AREA.few = 12
local function Exact(ground)
	local set = Areas(ground)
	return set.n > 0 and (set.n <= 2 or (set.n <= AREA.few and set.areas >= set.n - 1))
end

-- True when everything in lists[first..last] is at exact places, not counting vendors. `from` is GoalPlaces' list of
-- sources.
local function Pinned(lists, from, first, last)
	local any = false
	for i = first, last do
		local what = from[i]
		if not (what and RULES.shop[what.how]) then
			if (what and what.game) or not Exact(lists[i]) then return false end
			any = true
		end
	end
	return any
end

-- The value for stop.among: "kill", "loot" or "gather" while the player is in the area, otherwise nil.
--   game  the area is the client's, which our data may know nothing about. Gives "go" when `kind` is nil.
local function Among(spot, kind, game)
	if not (spot and spot.among) then return nil end
	return Solid(kind) and kind or (game and not kind and "go") or nil
end

-- The client's area for a quest on the player's map, if Ground.lua has already loaded it.
local function GameArea(id)
	return ns.Ground and W.map and ns.Ground.Known(id, W.map) or nil
end

-- True while the player is in the first stop's area. Only leaving it (R.Wandered) can change what leads.
function R.OnLead()
	local lead = R.Lead()
	local at = lead and lead.stands
	return at ~= nil and at.solid == true and at.on == true and W.Known() and W.continent == areasOn
end

-- True when the player has entered or left the first stop's area since the route was built, so it needs a rebuild.
function R.Wandered()
	local lead = R.Lead()
	local at = lead and lead.stands
	if not (at and at.solid) or not W.Known() or W.continent ~= areasOn then return false end
	return OnGround(at.set, at.area, W.north, W.west) ~= (at.on == true)
end

-- With several objectives in one area, which one the stop names (NearestGoal). kept: the last one, by quest. Another
-- takes over once its nearest spawn is closer than `swap` times the kept one's.
local HAND = { kept = {}, swap = 0.7 }

-- Caches GoalPlaces' results, which don't depend on where the player is.
--   goals    by quest, from GoalSources
--   asked    by objective, for R.Best
--   terrain  goes up on SHY_TERRAIN and when a setting changes
--   fresh    goes up whenever the cache is cleared
-- Entries also have a `bought` list of auction house decisions, checked again before use (Same).
local SOURCES = { terrain = 0, fresh = 0, goals = {}, asked = {} }
local function Sourced()
	local at, S = SOURCES, ns.Stock
	local said = S and S.version
	-- expires: when a sold-out vendor is worth trying again.
	if at.stamp ~= L.stamp or at.version ~= L.version or at.drops ~= D.dropsVersion or at.forgotten ~= R.forgotten
		or at.heard ~= at.terrain or at.continent ~= W.continent or at.said ~= said or (at.expires and time() >= at.expires) then
		wipe(at.goals)
		wipe(at.asked)
		at.stamp, at.version, at.drops, at.forgotten = L.stamp, L.version, D.dropsVersion, R.forgotten
		at.heard, at.continent, at.said = at.terrain, W.continent, said
		at.expires = S and S.Expires and S.Expires() or nil
		at.fresh = at.fresh + 1
	end
	return at
end
-- Appends to `out` whether each tradeable item among the tokens is bought at auction, and how many.
function SOURCES.Note(out, tokens)
	for _, token in ipairs(tokens) do
		local item = (token.kind == "i" or token.kind == "s") and D.Item(token.id)
		if item and item.hands then
			local buy, count = R.Bought(item.id)
			out[#out + 1] = { item = item.id, buy = buy, count = count }
		end
	end
	return out
end
-- True when those decisions haven't changed.
function SOURCES.Same(bought)
	for _, each in ipairs(bought) do
		local buy, count = R.Bought(each.item)
		if buy ~= each.buy or count ~= each.count then return false end
	end
	return true
end
function R.ForgetSources()
	wipe(SOURCES.goals)
	wipe(SOURCES.asked)
	SOURCES.fresh = SOURCES.fresh + 1
end
if Shy.Memory then Shy.Memory.Cache("route: what each objective is got from", R.ForgetSources) end

-- Where a quest's open objectives can be worked on. Returns, by list:
--   lists, grounds, sources  from GoalPlaces (places, spawn points, what each one is)
--   whose                    its objective's index
-- and for the quest:
--   pinned   by objective: true when it's only at exact places
--   loose    some objective isn't
--   lacking  an objective needs an item the player doesn't have yet
--   bought   see SOURCES
local function GoalSources(id, quest)
	local lists, whose, sources, grounds = {}, {}, {}, {}
	local lacking = false
	local pinned = {}
	local loose = false
	local bought = {}
	for index, goal in ipairs(L.Goals(id)) do
		if not goal.finished then
			local from = #lists
			if goal.lacks then lacking = true end
			SOURCES.Note(bought, L.Asked(goal))
			for _, token in ipairs(L.Asked(goal)) do GoalPlaces(token, lists, nil, sources, nil, nil, nil, grounds) end
			-- With no known place, use where players have been seen making progress.
			local seen = #lists == from and D.GoalSeen(id, index)
			if seen and #seen > 0 then
				lists[#lists + 1] = seen
				grounds[#lists] = seen
				sources[#lists] = { name = (goal.text or ""):gsub(":?%s*%d+/%d+%s*$", ""), how = "loot", quest = id }
			end
			for i = from + 1, #lists do whose[i] = index end
			pinned[index] = Pinned(grounds, sources, from + 1, #lists)
			if not pinned[index] then loose = true end
		end
	end
	if quest and #quest.trigger > 0 then
		lists[#lists + 1] = quest.trigger
		grounds[#lists] = quest.trigger
		loose = true
	end
	return { lists = lists, whose = whose, sources = sources, grounds = grounds, pinned = pinned, loose = loose, lacking = lacking,
		bought = bought }
end

-- The best place to work on a quest's open objectives. Returns map, x, y, yards and:
--   objective, source  what's done there
--   dungeon            set for a dungeon entrance
--   stands             Stand's result, if it's out in the world, and `among` when the player is there
--   also               other things of this quest in the same area: { kind, name, objective }
--   hand               with several objectives here, the one the nearest spawn is for
--   game               the area is the client's quest area
local function NearestGoal(id, quest)
	local kept = Sourced().goals
	local made = kept[id]
	if not (made and SOURCES.Same(made.bought)) then
		made = GoalSources(id, quest)
		kept[id] = made
	end
	local lists, whose, sources, grounds = made.lists, made.whose, made.sources, made.grounds
	local pinned, loose, lacking = made.pinned, made.loose, made.lacking
	-- The nearest spawn changes every few yards, so the last choice is remembered (W.Steady).
	local key = "goal" .. id
	local hold = W.Kept(key)
	local found, sold = {}, {}       -- sold: by objective, yards to the nearest vendor
	for i, places in ipairs(lists) do
		local map, x, y, yards, dungeon = W.Nearest(places, key .. ":" .. i)
		if map then
			local each = { map = map, x = x, y = y, yards = yards, dungeon = dungeon, objective = whose[i], source = sources[i] }
			found[#found + 1] = each
			if whose[i] and sources[i] and sources[i].how == "sells" and yards and (not sold[whose[i]] or yards < sold[whose[i]]) then
				sold[whose[i]] = yards
			end
		end
		-- May yield here during a build that's spread over frames (R.Prepare).
		ns.Pause("goal")
	end
	local best, was
	for _, each in ipairs(found) do
		-- With a vendor near, other sources of that objective are ignored.
		local near = each.objective and sold[each.objective]
		if not (near and near <= RULES.buyNear and each.source and each.source.how ~= "sells") then
			if not best or (each.yards or math.huge) < (best.yards or math.huge) then best = each end
			if hold and hold.map == each.map and hold.x == each.x and hold.y == each.y then was = was or each end
		end
	end
	best = W.Steady(key, best, was, nil, RULES.atWork)
	-- The client's quest area is used when some objective has no known spawns here and isn't at exact places. It's not
	-- used while an item is lacking: the area is where the item is used, not where it's found.
	local spawned, bare = {}, false   -- spawned: by objective. bare: some open objective has none
	for i, ground in ipairs(grounds) do
		if whose[i] and not (sources[i] and RULES.shop[sources[i].how]) and Spawned(ground) then spawned[whose[i]] = true end
	end
	for index, goal in ipairs(L.Goals(id)) do
		if not goal.finished and not pinned[index] and not spawned[index] then bare = true end
	end
	local game = not lacking and loose and bare and GameArea(id)
	local open, which, solid = {}, {}, {}   -- open: grounds for Stand. which: open's index -> index in `lists`
	local within = {}            -- grounds the client's area replaces. They say where in it the work is
	local asks, most = {}, nil   -- asks: work left, by ground. most: the largest among `within`
	local goals = L.Goals(id)
	for i, ground in ipairs(grounds) do
		local near = whose[i] and sold[whose[i]]
		local sells = sources[i] ~= nil and RULES.shop[sources[i].how] == true
		local exact = not sells and whose[i] ~= nil and pinned[whose[i]] == true
		local goal = whose[i] and goals[whose[i]]
		local ask = sources[i] and Asks(sources[i].how, sources[i].chance, goal and (goal.need or 1) - (goal.have or 0))
		if (sells or exact or not game or (whose[i] and spawned[whose[i]])) and not (near and near <= RULES.buyNear and not sells) then
			open[#open + 1] = ground
			which[#open], solid[#open], asks[#open] = i, sources[i] ~= nil and not exact and Solid(ns.HOW[sources[i].how]), ask
		elseif game and not sells and not exact and sources[i] and Solid(ns.HOW[sources[i].how]) then
			within[#within + 1] = ground
			if ask and (not most or ask.need * ask.each > most.need * most.each) then most = ask end
		end
	end
	local inner = {}
	if game then
		open[#open + 1] = game
		solid[#open], inner[#open], asks[#open] = true, within, most
	end
	local groups = {}
	for k in ipairs(open) do groups[k] = which[k] and whose[which[k]] or nil end
	local spot = Stand(open, key, solid, inner, asks, groups)
	-- A nearer dungeon entrance wins.
	if not spot or (best and best.dungeon and best.yards and best.yards < spot.yards) then return best end
	local i = which[spot.list]
	local goal = { map = spot.map, x = spot.x, y = spot.y, yards = spot.yards, objective = i and whose[i], source = i and sources[i],
		stands = spot, game = i == nil, pinned = pinned }
	if i then goal.among = Among(spot, sources[i] and ns.HOW[sources[i].how]) end
	goal.also = {}
	for _, index in ipairs(spot.also) do
		local source = which[index] and sources[which[index]]
		local kind = source and ns.HOW[source.how]
		if Solid(kind) then goal.also[#goal.also + 1] = { kind = kind, name = source.name, objective = whose[which[index]] } end
	end
	-- With several objectives in one area, the card and arrow name the one with the nearest spawn (HAND).
	if spot.among then
		local candidates = {}
		if goal.game then
			for i in ipairs(grounds) do
				local source = sources[i]
				if whose[i] and source and source.how ~= "sells" and not pinned[whose[i]] and Solid(ns.HOW[source.how]) then
					candidates[#candidates + 1] = i
				end
			end
		else
			candidates[1] = which[spot.list]
			for _, index in ipairs(spot.also) do candidates[#candidates + 1] = which[index] end
		end
		local near, north, west = {}, W.north, W.west
		-- Prefer the source the card names for each objective (R.Objectives), so the card and arrow agree.
		local named = R.Objectives(id)
		local function Named(i)
			local want = named[whose[i]] and named[whose[i]].source
			return not want or not sources[i] or sources[i].id == want.id
		end
		local chosen = {}
		for _, i in ipairs(candidates) do
			if whose[i] and Named(i) then chosen[#chosen + 1] = i end
		end
		if #chosen > 0 then candidates = chosen end
		for _, i in ipairs(candidates) do
			local set = whose[i] and Areas(grounds[i])
			for k = 1, set and set.n or 0 do
				local d = (set.north[k] - north) ^ 2 + (set.west[k] - west) ^ 2
				local was = near[whose[i]]
				if not was or d < was.d then near[whose[i]] = { d = d, i = i } end
			end
		end
		local best
		for _, each in pairs(near) do
			if not best or each.d < best.d then best = each end
		end
		local kept = near[HAND.kept[id] or 0]
		if best and kept and best.d >= HAND.swap * HAND.swap * kept.d then best = kept end
		if best then
			HAND.kept[id] = whose[best.i]
			goal.hand = { objective = whose[best.i], source = sources[best.i] }
		end
	end
	return goal
end

-- True when a line fits the banner. Without a banner to measure with, it counts letters, with an icon as two.
local LINE = 47
local function Plain(text) return (text:gsub("|T.-|t", "xx"):gsub("·", "-")) end
local function Fits(line)
	if Shy.Notices and Shy.Notices.Fits and ns.Upper then return Shy.Notices.Fits(ns.Upper(line)) end
	return #Plain(line) <= LINE
end

-- Drops words that every name starts or ends with from all but one: "Bael'dun Digger or Appraiser", "Adult or Elder
-- Plainstrider". Each name keeps at least one word.
local function Shorten(names)
	local words = {}
	for i, name in ipairs(names) do
		words[i] = {}
		for word in name:gmatch("%S+") do words[i][#words[i] + 1] = word end
	end
	-- How many words they share at the start (1) or the end (-1).
	local function Shared(from)
		local n = 0
		while true do
			local word
			for i, list in ipairs(words) do
				local at = from > 0 and n + 1 or #list - n
				if at < 1 or at > #list then return n end
				if i == 1 then word = list[at] elseif list[at] ~= word then return n end
			end
			n = n + 1
		end
	end
	local head, tail = Shared(1), Shared(-1)
	local out = {}
	for i, list in ipairs(words) do
		-- The first name keeps the shared start, the last one the shared end.
		local from = i == 1 and 1 or 1 + math.min(head, #list - 1)
		local to = #list - (i == #names and 0 or math.min(tail, #list - from))
		out[i] = table.concat(list, " ", from, to)
	end
	return out
end

local function Listed(names, last)
	if #names == 1 then return names[1] end
	return table.concat(names, ", ", 1, #names - 1) .. " " .. last .. " " .. names[#names]
end

-- "Blackrock Grunt or Outrunner"
function R.Either(names) return Listed(Shorten(names), "or") end

-- The line under a stop's name while the player is in its area. It names what the objective comes from, "Kill Defias
-- Thug or Smuggler" or "From Bael'dun Digger", unless the objective's text already does. Then comes another quest
-- that's done here too (stop.amongAll, only set on the first stop). If that doesn't fit, it's cut down in steps.
function R.Found(stop)
	-- An errand sets this text itself.
	if stop.found then return stop.found end
	local names, seen, kill = {}, {}, true
	local function Add(kind, name)
		if not name or name == "" or seen[name] then return end
		seen[name] = true
		if kind ~= "kill" then kill = false end
		names[#names + 1] = name
	end
	if stop.source and not RULES.shop[stop.source.how] then Add(stop.among, stop.source.name) end
	for _, each in ipairs(stop.also or {}) do
		if each.objective == nil or stop.objective == nil or each.objective == stop.objective then Add(each.kind, each.name) end
	end
	local action = stop.actions and stop.actions[1]
	if #names == 1 and action and stop.objective and ns.Objective(action.id, stop.objective) then
		local goal = L.Goals(action.id)[stop.objective]
		if goal and L.Names(goal.text, names[1]) then names = {} end
	end
	local verb = kill and "Kill" or "From"
	local own = #names > 0 and (verb .. " " .. Listed(Shorten(names), "or")) or "Found around here"
	-- Other quests here.
	local quests, kinds, marks = {}, {}, ""
	for _, each in ipairs(stop.amongAll or {}) do
		if each.quest and each.name and not seen[each.name] then
			seen[each.name] = true
			quests[#quests + 1] = ns.MarkText("goal", 12, each.kind) .. " " .. each.name
			if not kinds[each.kind] then
				kinds[each.kind] = true
				marks = marks .. ns.MarkText("goal", 12, each.kind)
			end
		end
	end
	if #quests == 0 then return own end
	local line = own .. "  ·  " .. quests[1] .. " here too"
	if #quests > 1 or not Fits(line) then line = own .. "  ·  " .. marks .. " also here" end
	if not Fits(line) then line = own .. "  ·  " .. marks end
	if #names > 1 and not Fits(line) then
		line = verb .. " " .. names[1] .. " or " .. (#names - 1) .. " more  ·  " .. marks .. " also here"
	end
	return line
end

-- Which objective the client's marker for a quest is for (the nearest within SAME_PLACE), and its source.
--   skip  by objective, true for ones it can't be
local SAME_PLACE = 250       -- yards
AREA.objLists, AREA.objSources = {}, {}
local function ObjectiveAt(id, stop, skip)
	if not stop.north then return nil end
	local best, least, what
	local lists, sources = AREA.objLists, AREA.objSources
	for index, goal in ipairs(L.Goals(id)) do
		if not goal.finished and not (skip and skip[index]) then
			for i = #lists, 1, -1 do lists[i], sources[i] = nil, nil end
			for _, token in ipairs(L.Asked(goal)) do GoalPlaces(token, lists, nil, sources) end
			for n = 1, #lists do
				local places = lists[n]
				-- The client marks where to kill or gather, never vendors or auctioneers.
				if not (sources[n] and RULES.shop[sources[n].how]) then
					for _, place in ipairs(places) do
						for i = 1, #place.points, 2 do
							local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
							if continent == stop.continent and north then
								local yards = W.Between(stop.north, stop.west, north, west)
								if not least or yards < least then best, least, what = index, yards, sources[n] end
							end
						end
					end
				end
			end
		end
	end
	if least and least <= SAME_PLACE then return best, what end
end

-- Returns the level of a fight at a stop that's too high for the player (Steep), or nil. A stop that isn't a fight
-- also counts the quest's other fights within SAME_PLACE. At a camp those don't hold the stop back: the second value
-- names the creature to leave for later, as { name, level }.
local function SteepAt(id, stop)
	local steep = Steep(stop.source, id)
	if not stop.north then return steep end
	local camp = stop.source and (stop.source.how == "kill" or stop.source.how == "drops")
	local later
	local reach = L.Level() + RULES.above
	for index, goal in ipairs(L.Goals(id)) do
		local count = (goal.finished or index == stop.objective) and 0 or #L.Asked(goal)
		for n = 1, count do
			local token = L.Asked(goal)[n]
			-- When any of several creatures counts, only the lowest matters.
			local ids = token.kind == "k" and token.ids or nil
			local low, who
			for n = 1, ids and #ids or (token.kind == "c" and 1 or 0) do
				local npc = ids and ids[n] or token.id
				local data = D.Npc(npc)
				local high = data and (data.maxLevel or 0) > reach and Steep({ id = npc, how = "kill" }, id) or 0
				if not low or high < low then low, who = high, data end
			end
			if low and low > reach and low > (steep or 0) then
				local lists = {}
				GoalPlaces(token, lists)
				for _, places in ipairs(lists) do
					for _, place in ipairs(places) do
						for i = 1, #place.points, 2 do
							local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
							if continent == stop.continent and north and W.Between(stop.north, stop.west, north, west) <= SAME_PLACE then
								if camp then later = { name = who.name, level = low } else steep = low end
							end
						end
					end
				end
			end
		end
	end
	return steep, not steep and later or nil
end

-- The lowest level among the fights for one goal, if they're all too high (Steep). nil if any source is in reach or
-- isn't a fight.
local function SteepToken(token, id)
	local lists, sources = GP.steep.lists, GP.steep.from
	for i = #lists, 1, -1 do lists[i] = nil end
	GoalPlaces(token, lists, nil, sources)
	local low
	for n = 1, #lists do
		local high = Steep(sources[n], id)
		if not high then return nil end
		if not low or high < low then low = high end
	end
	return low
end

-- The same for a quest's objective, or the highest of its open ones without `index`. The second value is the level
-- the player needs.
function R.SteepOf(id, index)
	local steep
	local function Read(tokens)
		local low
		for _, token in ipairs(tokens) do
			local high = token.kind ~= "s" and SteepToken(token, id)
			if not high then return end
			if not low or high < low then low = high end
		end
		if low and (not steep or low > steep) then steep = low end
	end
	if L.Has(id) then
		for at, goal in ipairs(L.Goals(id)) do
			if (not index or at == index) and not goal.finished then Read(L.Asked(goal)) end
		end
	else
		local quest = D.Quest(id)
		for at, token in ipairs(quest and quest.goals or {}) do
			if not index or at == index then Read({ token }) end
		end
	end
	if steep then return steep, steep - RULES.above end
end

-- The same for an item, and for one creature (level only).
function R.SteepFor(item, quest)
	local steep = SteepToken({ kind = "i", id = item }, quest)
	if steep then return steep, steep - RULES.above end
end

function R.SteepKill(npc)
	return Steep({ id = npc, how = "kill" }, 0)
end

local function GoalNames(token, out)
	if token.kind == "k" then
		for _, id in ipairs(token.ids) do
			local npc = D.Npc(id)
			if npc and npc.name ~= "" then out[#out + 1] = npc.name end
		end
	else
		local thing
		if token.kind == "c" or token.kind == "o" then thing = D.Thing(token.kind, token.id) else thing = D.Item(token.id) end
		if thing and thing.name and thing.name ~= "" then out[#out + 1] = thing.name end
	end
end

-- Place lists and names for what's left of a quest (or of one `objective`), or for all of a quest that isn't in the
-- log. With `ground`, the lists are spawn points and the third value says what each one is.
local function Whereabouts(id, objective, ground)
	local lists, names = {}, {}
	local from = ground and {} or nil
	local quest = D.Quest(id)
	if L.Has(id) then
		for index, goal in ipairs(L.Goals(id)) do
			if not goal.finished and (not objective or objective == index) then
				local before = #lists
				for _, token in ipairs(L.Asked(goal)) do
					GoalPlaces(token, lists, ground, from)
					GoalNames(token, names)
				end
				-- With no known place, use where players have been seen making progress, shown as loot.
				local seen = #lists == before and D.GoalSeen(id, index)
				if seen and #seen > 0 then
					lists[#lists + 1] = seen
					if from then from[#lists] = { name = (goal.text or ""):gsub(":?%s*%d+/%d+%s*$", ""), how = "loot", quest = id } end
				end
				-- For Ground.lua. Pinned objectives get a pointer on each spot instead of a shaded area.
				local pinned = from and Pinned(lists, from, before + 1, #lists) or nil
				for i = before + 1, from and #lists or 0 do
					from[i].quest, from[i].objective, from[i].pinned = id, index, pinned
				end
			end
		end
	elseif quest then
		for _, token in ipairs(quest.goals) do
			local before = #lists
			GoalPlaces(token, lists, ground, from)
			GoalNames(token, names)
			local pinned = from and Pinned(lists, from, before + 1, #lists) or nil
			for i = before + 1, from and #lists or 0 do from[i].quest, from[i].pinned = id, pinned end
		end
	end
	if quest and #quest.trigger > 0 and not L.Done(id) then
		lists[#lists + 1] = quest.trigger
		-- A place to go to, or to walk someone to.
		if from then from[#lists] = { name = quest.name, how = D.Escort(id) and "escort" or "go", quest = id } end
	end
	return lists, names, from
end

-- Spawn lists for a quest's objectives, for shading the map. Returns lists, names and what each list is (GoalPlaces'
-- `from`, with quest, objective and pinned added). A place the quest sends you to has how = "go" or "escort".
-- Results are cached and shared, so don't write to them. GROUND.Holds says when an entry is still good. watch has the
-- auction house decisions it read, three values each: item, bought, count.
local GROUND = { kept = {}, n = 0, MOST = 400 }
function GROUND.Holds(k, id)
	if k.stamp ~= L.stamp or k.level ~= L.Level() or k.drops ~= D.dropsVersion or k.continent ~= W.continent or k.fresh ~= SOURCES.fresh
		or k.said ~= (ns.Stock and ns.Stock.version) or (k.back and time() >= k.back) then return false end
	if k.done ~= nil and k.done ~= (L.Done(id) == true) then return false end
	local watch = k.watch
	for i = 1, #watch, 3 do
		local bought, count = R.Bought(watch[i])
		if bought ~= watch[i + 1] or (count or false) ~= watch[i + 2] then return false end
	end
	return true
end
function R.Ground(id, objective)
	local key = id * 100 + (objective or 0)
	local k = GROUND.kept[key]
	if k and GROUND.Holds(k, id) then return k.lists, k.names, k.from end
	if not k then
		if GROUND.n >= GROUND.MOST then
			wipe(GROUND.kept)
			GROUND.n = 0
		end
		k = { watch = {} }
		GROUND.kept[key] = k
		GROUND.n = GROUND.n + 1
	end
	-- Noted before the work, so a change to the log during it makes the entry stale.
	local watch = k.watch
	for i = #watch, 1, -1 do watch[i] = nil end
	watch.back = nil
	k.stamp, k.level, k.drops, k.continent = L.stamp, L.Level(), D.dropsVersion, W.continent
	k.said, k.fresh = ns.Stock and ns.Stock.version, SOURCES.fresh
	local was = GP.watch
	GP.watch = watch
	local ok, lists, names, from = pcall(Whereabouts, id, objective, true)
	GP.watch = was
	if not ok then
		GROUND.kept[key], GROUND.n = nil, GROUND.n - 1
		error(lists, 0)
	end
	k.back = watch.back
	local quest = D.Quest(id)
	k.done = nil
	if quest and #quest.trigger > 0 then k.done = L.Done(id) == true end
	k.lists, k.names, k.from = lists, names, from
	return lists, names, from
end
if Shy.Memory then
	Shy.Memory.Cache("route: each quest's ground", function()
		wipe(GROUND.kept)
		GROUND.n = 0
	end, function() return GROUND.n end)
end

-- R.Ground for one goal token, without names. `every` keeps creatures that are too high or elite (GoalPlaces).
function R.GroundOf(token, every)
	local lists, from = {}, {}
	GoalPlaces(token, lists, true, from, every)
	local pinned = Pinned(lists, from, 1, #lists) or nil
	for i = 1, #lists do from[i].pinned = pinned end
	return lists, {}, from
end

-- Stand's solid, asks and groups for lists from R.Ground or R.GroundOf. `left` is how many are still needed, as one
-- number or by list. R.GroundOf's lists have no quest, so they're all one group.
local function Weights(from, left)
	local solid, asks, groups = {}, {}, {}
	for i, what in ipairs(from) do
		solid[i] = not what.pinned and Solid(ns.HOW[what.how])
		asks[i] = Asks(what.how, what.chance, type(left) == "table" and left[i] or left)
		groups[i] = what.objective or (what.quest == nil and 0) or nil
	end
	return { solid = solid, asks = asks, groups = groups }
end
-- The best place on this continent to work on lists from R.Ground or R.GroundOf, or nil. Returns map, x, y, yards,
-- among, source and the camp's supply (see Stand). `key` keeps the choice steady as the player walks. `weights` is
-- Weights' result, if the caller has it.
function R.BestOf(lists, from, key, left, weights)
	if #lists == 0 then return nil end
	local by = weights or Weights(from, left)
	local spot = Stand(lists, key, by.solid, nil, by.asks, by.groups, true)
	return spot and { map = spot.map, x = spot.x, y = spot.y, yards = spot.yards, among = spot.among or false, source = from[spot.list],
		supply = spot.camp and spot.camp.supply } or nil
end

-- Farming, for ShyFarm.
--   above  levels over the player a creature can be
--   least  how many to plan for, at least. With fewer, a lone spawn nearby would beat a good camp
--   hard   creature ranks that are elite, rare or boss
local FARM = { above = 3, least = 25, hard = { [1] = true, [2] = true, [3] = true, [4] = true } }
-- What an item can be farmed from: spawn lists, and what each one is. Pass 1 is ordinary creatures, 2 adds elites and
-- rares, 3 is objects that hold it. NPCs with a title or quests are left out.
local function Farmables(item, pass)
	local lists, _, from = R.GroundOf({ kind = "i", id = item }, true)
	local level = L.Level()
	local keep, kept = {}, {}
	for i, what in ipairs(from) do
		local ok
		if what.how == "holds" then
			ok = pass == 3
		elseif what.how == "drops" and pass < 3 then
			local npc = D.Npc(what.id)
			ok = npc ~= nil and not npc.title and not (npc.gives and #npc.gives > 0) and not (npc.takes and #npc.takes > 0)
				and npc.minLevel <= level + FARM.above and (pass == 2 or not FARM.hard[npc.rank])
		end
		if ok then keep[#keep + 1], kept[#kept + 1] = lists[i], what end
	end
	return keep, kept
end

-- The key for a farm: an item's ID, or "n" and a creature's ID. R.FarmCreature returns the creature's ID, or nil.
function R.FarmKey(item, npc)
	if npc then return "n" .. npc end
	return item
end
function R.FarmCreature(key)
	return type(key) == "string" and tonumber(key:match("^n(%d+)$")) or nil
end

-- FARM.ground caches R.FarmGround and FARM.world caches R.FarmGroundYards, both by R.FarmKey. After FARM.GROUNDS farms
-- both are cleared.
FARM.ground, FARM.world, FARM.groundsKept, FARM.GROUNDS = {}, {}, 0, 40
function FARM.Forget()
	wipe(FARM.ground)
	wipe(FARM.world)
	FARM.groundsKept = 0
end
if Shy.Memory then
	Shy.Memory.Cache("route: where a farm's spawns are", FARM.Forget, function() return FARM.groundsKept end)
end
-- Spawn lists for a farm, for shading the map. An item uses the first pass of Farmables that finds any.
function R.FarmGround(key)
	local kept = FARM.ground[key]
	if kept and kept.level == L.Level() then return kept.lists end
	if not kept then
		if FARM.groundsKept >= FARM.GROUNDS then FARM.Forget() end
		FARM.groundsKept = FARM.groundsKept + 1
	end
	local lists = {}
	local npc = R.FarmCreature(key)
	if npc then
		lists = R.GroundOf({ kind = "c", id = npc })
	elseif type(key) == "number" then
		for pass = 1, 3 do
			lists = Farmables(key, pass)
			if #lists > 0 then break end
		end
	end
	FARM.ground[key] = { level = L.Level(), lists = lists }
	return lists
end

-- Yards in a straight line to a farm's nearest spawn, or nil when it's on another continent or the player's position
-- isn't known.
function R.FarmGroundYards(key)
	if not W.Update() then return nil end
	local kept = FARM.world[key]
	if not (kept and kept.continent == W.continent and kept.level == L.Level()) then
		kept = { continent = W.continent, level = L.Level(), north = {}, west = {} }
		for _, list in ipairs(R.FarmGround(key)) do
			for _, place in ipairs(list) do
				if not place.dungeon then
					for i = 1, #place.points, 2 do
						local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
						if continent == W.continent and north then
							kept.north[#kept.north + 1], kept.west[#kept.west + 1] = north, west
						end
					end
				end
			end
		end
		FARM.world[key] = kept
	end
	local least
	local n, w = W.north, W.west
	for i = 1, #kept.north do
		local d = (kept.north[i] - n) ^ 2 + (kept.west[i] - w) ^ 2
		if not least or d < least then least = d end
	end
	return least and math.sqrt(least) or nil
end

-- FARM.CAMPS is how many creatures R.CampsOf caches before it clears them all.
FARM.camps, FARM.campsKept, FARM.CAMPS = {}, 0, 400
if Shy.Memory then
	Shy.Memory.Cache("route: every camp of a creature", function()
		wipe(FARM.camps)
		FARM.campsKept = 0
	end, function() return FARM.campsKept end)
end
function FARM.Thicker(a, b)
	if a.supply ~= b.supply then return a.supply > b.supply end
	return a.spawns > b.spawns
end
FARM.seen = {}
-- Every camp of a creature on every continent, largest first: { map, x, y (0 to 1), continent, north, west, supply (its
-- spawns), spawns (all on that continent) }. ShyFarm's farm finder ranks these.
function R.CampsOf(npc)
	local kept = FARM.camps[npc]
	if kept then return kept end
	local from = debugprofilestop()
	if FARM.campsKept >= FARM.CAMPS then
		wipe(FARM.camps)
		FARM.campsKept = 0
	end
	kept = {}
	local thing = D.Npc(npc)
	local ground = thing and D.Ground(thing)
	local seen = wipe(FARM.seen)
	for _, place in ipairs(ground or AREA.none) do
		local continent = not place.dungeon and W.ToWorld(place.map, 0, 0)
		if continent and not seen[continent] then
			seen[continent] = true
			local set = Areas(ground, continent)
			local spawns = set.n
			for _, camp in ipairs(spawns > 0 and Camps(set, nil, true) or AREA.none) do
				kept[#kept + 1] = { map = camp.map, x = camp.x / UNITS, y = camp.y / UNITS, continent = continent, north = camp.north,
					west = camp.west, supply = camp.supply, spawns = spawns }
			end
		end
	end
	if #kept > 1 then table.sort(kept, FARM.Thicker) end
	FARM.camps[npc] = kept
	FARM.campsKept = FARM.campsKept + 1
	Shy.Clock("route: a creature's camps"):Lap(debugprofilestop() - from)
	return kept
end

-- The best camp on this continent to farm `left` of an item, or a creature if `npc` is given. Returns nil, or { map, x,
-- y (0 to 1), yards, among, name, chance, id, how, supply }.
function R.FarmSpot(item, left, npc)
	left = math.max(left or 0, FARM.least)
	if npc then
		local lists, _, from = R.GroundOf({ kind = "c", id = npc })
		local spot = R.BestOf(lists, from, "farm:n" .. npc, left)
		if not spot then return nil end
		local chance
		for _, source in ipairs(item and D.Item(item) and D.Item(item).sources or AREA.none) do
			if source.kind == "n" and source.id == npc then chance = source.chance end
		end
		return { map = spot.map, x = spot.x / UNITS, y = spot.y / UNITS, yards = spot.yards, among = spot.among,
			name = spot.source and spot.source.name, chance = chance, id = npc, how = "drops", supply = spot.supply }
	end
	for pass = 1, 3 do
		local keep, kept = Farmables(item, pass)
		local spot = #keep > 0 and R.BestOf(keep, kept, "farm:" .. item, left)
		if spot then
			return { map = spot.map, x = spot.x / UNITS, y = spot.y / UNITS, yards = spot.yards, among = spot.among,
				name = spot.source and spot.source.name, chance = spot.source and spot.source.chance,
				id = spot.source and spot.source.id, how = spot.source and spot.source.how, supply = spot.supply }
		end
	end
	return nil
end

-- R.Best is R.BestOf for a quest's open objectives, or for one of them. It's asked for often, so the results are kept
-- until the player moves (bested), and the lists behind them longer (SOURCES.asked).
local bested, bestedAt = {}, {}
local function Rebest() SOURCES.terrain = SOURCES.terrain + 1 end
Shy:On("SHY_TERRAIN", Rebest)
ns.OnApply(Rebest)
if Shy.Memory then Shy.Memory.Cache("route: the best place for each objective", function() wipe(bested) end) end
-- What R.BestOf needs for one objective of a quest, or for all of them, plus `bought` (SOURCES.Note).
local function Sources(id, objective)
	local lists, _, from = Whereabouts(id, objective, true)
	local goals, left = L.Has(id) and L.Goals(id) or {}, {}
	for i, what in ipairs(from) do
		local goal = goals[what.objective or objective or 0]
		left[i] = goal and (goal.need or 1) - (goal.have or 0) or 1
	end
	-- Must cover the same goals as Whereabouts.
	local bought = {}
	if L.Has(id) then
		for index, goal in ipairs(goals) do
			if not goal.finished and (not objective or objective == index) then SOURCES.Note(bought, L.Asked(goal)) end
		end
	else
		local quest = D.Quest(id)
		SOURCES.Note(bought, quest and quest.goals or {})
	end
	return { lists = lists, from = from, weights = Weights(from, left), bought = bought }
end
function R.Best(id, objective, key)
	local at = Sourced()
	if bestedAt.fresh ~= at.fresh or bestedAt.north ~= W.north or bestedAt.west ~= W.west then
		wipe(bested)
		bestedAt.fresh, bestedAt.north, bestedAt.west = at.fresh, W.north, W.west
	end
	local asked = id .. ":" .. tostring(objective) .. ":" .. tostring(key)
	local best = bested[asked]
	local sources = at.asked[asked]
	if sources and not SOURCES.Same(sources.bought) then sources, best = nil, nil end
	if best == nil then
		if not sources then
			sources = Sources(id, objective)
			at.asked[asked] = sources
		end
		best = R.BestOf(sources.lists, sources.from, key, nil, sources.weights) or false
		bested[asked] = best
	end
	return best or nil
end
-- R.Best without the caches.
function R.Choose(id, objective, key)
	local sources = Sources(id, objective)
	return R.BestOf(sources.lists, sources.from, key, nil, sources.weights)
end

local COMPASS = { "N", "NW", "W", "SW", "S", "SE", "E", "NE" }   -- counterclockwise, like the world's west axis
-- By build (R.Making), so the shown route's entry stays valid while the next one is being built.
local objectivesBy = {}
-- A quest's open objectives for the card, by index: here (the player is in its area), yards, way ("S", "NE"), and
-- source from GoalPlaces. It uses the same "pin:" keys as the maps, so they all pick the same camp.
function R.Objectives(id)
	local making = R.Making()
	local objectivesOf = objectivesBy[making]
	if not objectivesOf then
		for built in pairs(objectivesBy) do
			if built ~= R.built then objectivesBy[built] = nil end
		end
		objectivesOf = {}
		objectivesBy[making] = objectivesOf
	end
	local kept = objectivesOf[id]
	if kept then return kept end
	kept = {}
	objectivesOf[id] = kept
	local started = debugprofilestop()
	for index, goal in ipairs(L.Has(id) and L.Goals(id) or {}) do
		if not goal.finished and #goal.tokens > 0 then
			local key = "pin:" .. id .. ":" .. index
			local best = R.Best(id, index, key)
			local place = R.Aimed(id, index) or best
			local each = { source = best and best.source, here = place ~= nil and place.among == true }
			if place and not each.here then
				each.yards = place.yards
				local continent, north, west = W.ToWorld(place.map, place.x, place.y)
				if north and W.Known() and continent == W.continent then
					each.yards = each.yards or W.Between(W.north, W.west, north, west)
					local turn = math.atan2(west - W.west, north - W.north)
					each.way = COMPASS[math.floor(turn / (math.pi / 4) + 0.5) % 8 + 1]
				end
			end
			kept[index] = each
		end
	end
	Shy.Clock("card: objectives"):Lap(debugprofilestop() - started)
	return kept
end

-- Ranks an objective's sources for a hover's list, by id, with 1 the quickest: work time plus the walk.
function R.SourceRanks(id, index)
	local lists, _, from = Whereabouts(id, index, true)
	local goal = L.Has(id) and L.Goals(id)[index]
	local left = goal and (goal.need or 1) - (goal.have or 0) or 1
	local costs = {}
	for i, ground in ipairs(lists) do
		local what = from[i]
		local base = what and what.id and Base(ground, nil, Asks(what.how, what.chance, left))
		if base then
			local set, least = Areas(ground), math.huge
			for k = 1, set.n do least = math.min(least, (set.north[k] - W.north) ^ 2 + (set.west[k] - W.west) ^ 2) end
			local cost = base * AREA.Stride() + (W.Known() and math.sqrt(least) or 0)
			if not costs[what.id] or cost < costs[what.id] then costs[what.id] = cost end
		end
	end
	local order = {}
	for each in pairs(costs) do order[#order + 1] = each end
	table.sort(order, function(a, b) return costs[a] < costs[b] end)
	local ranks = {}
	for rank, each in ipairs(order) do ranks[each] = rank end
	return ranks
end

-- Where the guide's live step already goes for an objective (NearerPlace), or nil. The maps and card use it so they
-- agree with the arrow.
function R.Aimed(id, index)
	for _, stop in ipairs(R.stops or {}) do
		local at = stop.kind == "guide" and stop.nearer and stop.stands
		if at and stop.map and stop.x and at.number and not stop.aimed then
			for _, line in ipairs(stop.view.lines) do
				if line.number == at.number and line.id == id and (not index or not line.objective or line.objective == index) then
					return { map = stop.map, x = stop.x, y = stop.y, yards = stop.yards, among = stop.among }
				end
			end
		end
	end
	return nil
end

-- Every place for a quest's objectives as { map, x, y }, without dungeons, and their names.
function R.Where(id, objective)
	local lists, names = Whereabouts(id, objective)
	local points = {}
	for _, places in ipairs(lists) do
		for _, place in ipairs(places) do
			if not place.dungeon then
				for i = 1, #place.points, 2 do
					points[#points + 1] = { map = place.map, x = place.points[i], y = place.points[i + 1] }
				end
			end
		end
	end
	return points, names
end

-- R.Where's points on one map, as { x, y }. Cached, since the maps ask often. Don't write to the result.
local whereOn = { version = -1, stamp = -1, drops = -1 }
function R.WhereOn(id, objective, map)
	if whereOn.version ~= L.version or whereOn.stamp ~= L.stamp or whereOn.drops ~= D.dropsVersion then
		whereOn = { version = L.version, stamp = L.stamp, drops = D.dropsVersion }
	end
	local of = id .. ":" .. (objective or 0)
	local key = of .. ":" .. map
	local kept = whereOn[key]
	if not kept then
		kept = {}
		-- The lists are shared by every map.
		local lists = whereOn[of]
		if not lists then
			lists = Whereabouts(id, objective)
			whereOn[of] = lists
		end
		for _, places in ipairs(lists) do
			for _, place in ipairs(places) do
				if not place.dungeon and place.map == map then
					for i = 1, #place.points, 2 do kept[#kept + 1] = { x = place.points[i], y = place.points[i + 1] } end
				end
			end
		end
		whereOn[key] = kept
	end
	return kept
end

-- Building the stops

local function Place(stop, map, x, y, yards, dungeon)
	stop.map, stop.x, stop.y, stop.yards, stop.dungeon = map, x, y, yards, dungeon
	if map then stop.continent, stop.north, stop.west = W.ToWorld(map, x, y) end
	return stop
end

-- The client's distance to a quest, for one with no known position. nil if there is none, or while the player's
-- position is unknown: addons can't call GetDistanceSqToQuest in dungeons.
local function GameYards(id)
	if not W.Known() then return nil end
	local squared, onContinent = C_QuestLog.GetDistanceSqToQuest(id)
	if issecretvalue(squared) or issecretvalue(onContinent) then return nil end
	if squared and onContinent then return math.sqrt(squared) end
end

local goalStops = {}   -- quest id -> its goal stop from the last build
-- Stops kept between builds ("Keeping stops", below). wiped counts how often the kept journeys were cleared.
local keep = { wiped = 0 }

-- A copy of a stop that's on the shown route. The card, arrow and maps read the original until the build is done, so a
-- build must only write to a copy. Keep then copies it back. Any other stop is returned as it is.
function keep.Own(stop)
	local ident = stop.ident
	if not (ident and (keep.stops[ident] == stop or keep.offered[ident] == stop)) then return stop end
	local copy = {}
	for k, v in pairs(stop) do copy[k] = v end
	if stop.actions then
		copy.actions = {}
		for i, action in ipairs(stop.actions) do copy.actions[i] = action end
	end
	return copy
end
function keep.OwnAll(list)
	for i, stop in ipairs(list) do list[i] = keep.Own(stop) end
	return list
end

-- What a build should do with a quest in the log. Returns:
--   shape   which objectives are finished, as "101". Counts are left out, so a kill doesn't move the stop
--   kept    its stop from the last build, if it can be used again (R.reuse)
--   buying  what's bought at auction for it (EFFORT.Buying)
--   away    true to leave the quest out
local function Planned(entry, quest, zoneMode)
	local id = entry.id
	local shape
	if not entry.complete and not entry.failed then
		local parts = {}
		for i, goal in ipairs(entry.goals or {}) do parts[i] = goal.finished and "1" or "0" end
		shape = table.concat(parts, "")
	end
	local kept = shape and R.reuse and goalStops[id]
	-- Not a stop for an item that's needed first, since the player may have looted it by now. Not one with stop.also
	-- either, since that can be out of date.
	if kept and (kept.needs or (kept.source and kept.source.needs) or (kept.also and #kept.also > 0)) then kept = nil end
	local buying = shape and EFFORT.Buying(id)
	if kept and kept.buying ~= buying then kept = nil end
	-- Work inside a dungeon is left to the dungeon run, so only the turn-in is a stop. With a guide, that holds until
	-- the player adds the dungeon to it (ns.DungeonWaits).
	local away = not entry.complete and ((zoneMode and quest ~= nil and quest.flags:find("d", 1, true) ~= nil) or ns.DungeonWaits(id, quest))
	return shape, kept, buying, away
end

-- A route build is spread over frames (ShyQuest.lua). `over` is passed through all of it: over() is true when this
-- frame's time is used up. The steps are R.Prepare, which finds each quest's goal without touching a stop, then Build.
--
-- SAME is for skipping a build when nothing it reads has changed (R.Same). KEY lists what's compared. If it's all the
-- same, only the errands are checked again (R.Probe).
--   next, was  the values for the build under way, and for the last finished one
--   pending    `next` has been read for this build
--   sure       the last build knew every walking distance, with none still being worked out
--   bags       counts changes to the bags, bank or worn gear
--   applies    counts setting changes
local SAME = { bags = 0, applies = 0, next = {}, was = {}, sure = false, pending = false,
	KEY = { "stamp", "version", "level", "guide", "current", "continent", "map", "north", "west", "known", "aloft", "carried",
		"fight", "dead", "money", "bags", "singled", "following", "drops", "said", "fresh", "applies", "built", "held",
		"reuse", "party", "group", "area" } }
local PREP = { at = 0, goals = {}, made = {}, held = {}, n = 0, MOST = 200, tag = "goal", every = 2 }
-- The number of the build under way, or of the last one. Caches made for one build are keyed by it.
function R.Making()
	return R.making or R.built or 0
end
-- A quest's goal from the last build, if nothing it depends on has changed.
function PREP.Held(id)
	local k = PREP.held[id]
	if not k then return nil end
	local at = Sourced()
	if k.fresh ~= at.fresh or k.made ~= at.goals[id] or k.continent ~= W.continent or k.map ~= W.map
		or k.north ~= W.north or k.west ~= W.west or k.level ~= L.Level() or k.known ~= W.Known()
		or k.game ~= (GameArea(id) or false) or not SOURCES.Same(k.made.bought) then return nil end
	return k
end
-- Keeps it. `sure` is false when some walking distance was only an estimate, and then it isn't kept.
function PREP.Hold(id, goal, sure)
	local made = SOURCES.goals[id]
	if not (sure and made) then
		if PREP.held[id] then PREP.held[id], PREP.n = nil, PREP.n - 1 end
		return
	end
	local k = PREP.held[id]
	if not k then
		if PREP.n >= PREP.MOST then
			wipe(PREP.held)
			PREP.n = 0
		end
		k = {}
		PREP.held[id], PREP.n = k, PREP.n + 1
	end
	k.goal, k.made, k.fresh = goal or false, made, SOURCES.fresh
	k.continent, k.map, k.north, k.west, k.level, k.known = W.continent, W.map, W.north, W.west, L.Level(), W.Known()
	k.game = GameArea(id) or false
end
-- A quest's goal, kept or found now. With `over` it can stop partway and return nil, true. The next call for the same
-- quest then goes on from there (ns.Turned).
function PREP.Goal(id, quest, over)
	-- Without `over`, drop a half-done goal: it may be for another quest.
	if not over then PREP.co = nil end
	if not PREP.co then
		local k = PREP.Held(id)
		if k then return k.goal or nil end
		PREP.unsure = 0
	end
	-- W.unsure counts estimated distances. Others add to it between frames, so only this call's share counts.
	local unsure = W.unsure
	local done, goal = ns.Turned(PREP, over, NearestGoal, id, quest)
	PREP.unsure = PREP.unsure + W.unsure - unsure
	if not done then return nil, true end
	PREP.Hold(id, goal, PREP.unsure == 0)
	return goal
end
if Shy.Memory then
	Shy.Memory.Cache("route: each quest's goal, kept", function()
		wipe(PREP.held)
		PREP.n = 0
	end, function() return PREP.n end)
end
-- Finds the goals of every quest a build will need. Returns true when done, or false when out of time: call it again
-- next frame. R.Prepare(nil) throws the work away.
function R.Prepare(over)
	if not over then
		PREP.list, PREP.co = nil, nil
		wipe(PREP.goals)
		wipe(PREP.made)
		SAME.pending = false
		return true
	end
	local list = PREP.list
	if not list then
		list = {}
		PREP.list, PREP.at = list, 0
		local zoneMode = not ns.Following()
		for _, entry in ipairs(L.order) do
			if not entry.complete and not entry.failed then
				local shape, kept, _, away = Planned(entry, D.Quest(entry.id), zoneMode)
				if not away and not (kept and kept.shape == shape) then list[#list + 1] = entry.id end
			end
		end
	end
	while PREP.at < #list do
		local id = list[PREP.at + 1]
		local ok, goal, paused = pcall(PREP.Goal, id, D.Quest(id), over)
		if ok and paused then return false end
		PREP.at = PREP.at + 1
		if ok then
			PREP.goals[id], PREP.made[id] = goal or false, SOURCES.goals[id]
		else
			geterrorhandler()(goal)
		end
		if PREP.at < #list and over() then return false end
	end
	return true
end
-- A quest's goal from R.Prepare, which can be used once, or found now if its sources have changed since.
local function Prepared(id, quest)
	local goal = PREP.goals[id]
	if goal ~= nil then
		PREP.goals[id] = nil
		local made = Sourced().goals[id]
		if made ~= nil and made == PREP.made[id] and SOURCES.Same(made.bought) then return goal or nil end
	end
	return PREP.Goal(id, quest)
end

-- Builds the stops for the quests in the log and those to pick up. `b` holds its progress. With `over`, it returns nil
-- until done.
local function Build(b, over)
	b = b or {}
	if not b.stops then b.stops, b.at = {}, {} end
	local stops, at = b.stops, b.at

	-- One stop per NPC, shared by all its quests.
	local function Attach(key, action, stop)
		stop.actions = stop.actions or {}
		if not stop.ident then
			stop.kind = action.kind
			stop.ident = key and ("at " .. key) or (action.kind .. " " .. action.id)
			stops[#stops + 1] = stop
			if key then at[key] = stop end
		end
		stop.actions[#stop.actions + 1] = action
		if action.kind == "turnin" then stop.kind = "turnin" end
		return stop
	end
	local function AddAt(key, action, thing, map, x, y, yards, dungeon)
		local stop = key and at[key]
		if not stop then
			stop = Place({ who = thing.name, thing = thing }, map, x, y, yards, dungeon)
		end
		return Attach(key, action, stop)
	end

	b.marks = b.marks or {}
	local marks = b.marks        -- map -> quest -> the client's position for it there
	local function Mark(map, id)
		local list = marks[map]
		if not list then
			list = {}
			for _, poi in ipairs(C_QuestLog.GetQuestsOnMap(map) or AREA.none) do list[poi.questID] = poi end
			marks[map] = list
		end
		return list[id]
	end
	-- Places a stop where the client has the quest, on the player's map or the quest's.
	local function FromGame(stop, id)
		local map = W.map
		local poi = map and Mark(map, id)
		if not poi then
			map = GetQuestUiMapID(id, true)
			poi = map and map ~= 0 and Mark(map, id) or nil
		end
		if poi then
			local x, y = math.floor(poi.x * UNITS + 0.5), math.floor(poi.y * UNITS + 0.5)
			return Place(stop, map, x, y, W.Walk(map, x, y))
		end
		stop.yards = GameYards(id)
		return stop
	end

	-- A copy, since the log can change between frames.
	if not b.order then b.order, b.i, b.zoneMode = { unpack(L.order) }, 0, not ns.Following() end
	local zoneMode = b.zoneMode
	while b.i < #b.order do
		b.i = b.i + 1
		local entry = b.order[b.i]
		local id = entry.id
		local quest = D.Quest(id)
		local shape, kept, buying, away = Planned(entry, quest, zoneMode)
		if away then
			-- left out
		elseif kept and kept.shape == shape then
			stops[#stops + 1] = keep.Own(kept)
		elseif entry.complete then
			local action = { kind = "turnin", id = id, title = entry.title, level = entry.level }
			local giver = quest and NearestGiver(quest.ends)
			if giver then
				AddAt(giver.kind .. giver.thing.id, action, giver.thing, giver.map, giver.x, giver.y, giver.yards, giver.dungeon)
			else
				Attach(nil, action, FromGame({}, id))
			end
		elseif not entry.failed then
			local action = { kind = "goal", id = id, title = entry.title, level = entry.level }
			local stop = FromGame({}, id)
			if stop.map then stop.objective, stop.source = ObjectiveAt(id, stop) end
			-- Our place (NearestGoal) replaces the client's when:
			--   the client has none, or its place matches one of ours
			--   the client has an area for the quest
			--   what's left is bought, or is an item that's needed first. The client marks neither.
			local goal = Prepared(id, quest)
			if goal and (goal.yards or not stop.map)
				and (not stop.map or stop.objective or goal.game
					or (goal.source and (RULES.shop[goal.source.how] or goal.source.needs ~= nil))) then
				Place(stop, goal.map, goal.x, goal.y, goal.yards or stop.yards, goal.dungeon)
				stop.objective, stop.source, stop.stands, stop.among = goal.objective, goal.source, goal.stands, goal.among
				stop.also = goal.also
				if goal.game then
					stop.objective, stop.source = ObjectiveAt(id, stop, goal.pinned)
					stop.among = Among(goal.stands, stop.source and ns.HOW[stop.source.how] or ns.QuestKind(id, stop.objective), true)
				end
				if goal.hand then
					stop.objective, stop.source = goal.hand.objective, goal.hand.source
					stop.among = Among(goal.stands, ns.HOW[stop.source.how], goal.game)
				end
			end
			-- seller: the vendor's or auctioneer's ID. buys: everything to buy at auction for this quest.
			if stop.source and RULES.shop[stop.source.how] then stop.mark, stop.seller = "buy", stop.source.id end
			if stop.source and stop.source.how == "auction" then stop.buys = ns.Stock.Buys({ kind = "goal", actions = { action } }) end
			-- A stop with `steep` goes behind the rest of the route.
			stop.steep, stop.later = SteepAt(id, stop)
			stop.shape, stop.buying = shape, buying
			Attach(nil, action, stop)
		else
			-- A failed quest has to be abandoned and picked up again. That's a stop unless the guide's live step
			-- already covers it (line.failed).
			local giver = quest and NearestGiver(quest.starts)
			local guided
			local retakeSkipped = false
			if ns.Following() and G.current then
				local guide, saved = G.current, G.lib.Saved(G.current)
				for index = 1, #guide.raw do
					local step = G.lib.Step(guide, index)
					for _, element in ipairs(step.elements) do
						if element.command == "accept" and G.lib.Ids(element)[1] == id and saved.done[index] == "skip" then
							retakeSkipped = true
						end
					end
				end
				for _, live in ipairs(G.active) do
					local own = live.guide or guide
					if G.lib.Saved(own).done[live.step.index] ~= "skip" then
						local view = G.Describe(own, live.step, live.parts)
						for _, line in ipairs(view.lines or AREA.none) do
							if line.failed == id then guided = true end
						end
					end
				end
			end
			if giver and (not guided or retakeSkipped) then
				AddAt(giver.kind .. giver.thing.id, { kind = "pickup", id = id, title = entry.title, level = entry.level, failed = true },
					giver.thing, giver.map, giver.x, giver.y, giver.yards, giver.dungeon)
			end
		end
		if over and over() then return nil end
	end

	if not b.starts then b.starts, b.s = ns.Pickups() and W.map and { unpack(L.StartsOn(W.map)) } or AREA.none, 0 end
	while b.s < #b.starts do
		b.s = b.s + 1
		local quest = b.starts[b.s]
		-- With only the guide's stops shown, WithoutExtras drops these later, so don't measure them.
		if not b.offGuide or quest.classes ~= nil then
			local giver = NearestGiver(quest.starts)
			local own = quest.classes ~= nil or nil   -- class quests are always worth the walk
			local gray = not own and T.db.track == "zone" and not T.db.grayZone and L.Trivial(quest.level)
			-- Dungeon and PvP quests aren't offered. A dungeon run or a guide step can still lead to them.
			local dungeon = (zoneMode and quest.flags:find("d", 1, true) ~= nil) or ns.DungeonWaits(quest.id, quest)
				or quest.flags:find("p", 1, true) ~= nil
			-- A class quest that already has an errand row (ClassQuests.lua).
			local row = own and ns.ClassQuests and ns.ClassQuests.Covers(quest.id)
			if dungeon or row then
				-- left out
			elseif giver and giver.yards and not gray and (own or R.Worth(quest, giver)) then
				local action = { kind = "pickup", id = quest.id, title = quest.name, level = quest.level, own = own }
				AddAt(giver.kind .. giver.thing.id, action, giver.thing, giver.map, giver.x, giver.y, giver.yards, giver.dungeon)
			elseif not giver and not gray and (own or R.Worth(quest)) then
				-- It starts from an item, so go to the nearest source. If ShyScanner watches for that creature, it's
				-- listed apart instead (R.watched).
				local source = NearestSource(quest)
				local watched = ns.elusiveActive and ns.ElusivePickup(quest)
				local action = source and { kind = "pickup", id = quest.id, title = quest.name, level = quest.level,
					item = source.item, from = source.from, chance = source.chance }
				if watched then
					if source then
						b.watched = b.watched or {}
						b.watched[#b.watched + 1] = Place({ kind = "pickup", who = source.thing.name, thing = source.thing,
							ident = "at d" .. source.from .. source.thing.id, actions = { action }, watched = watched }, source.map, source.x, source.y, source.yards, source.dungeon)
					end
				elseif source and source.yards then
					AddAt("d" .. source.from .. source.thing.id, action, source.thing, source.map, source.x, source.y, source.yards, source.dungeon)
				end
			end
		end
		if over and over() then return nil end
	end
	-- Quest items already in the bags are stops with no position. `deed` is the instruction in the banner.
	if ns.Pickups() then
		for _, held in ipairs(L.Carried()) do
			local quest = held.quest
			local known = C_Item.GetItemNameByID(held.item) or (D.Item(held.item) or AREA.none).name
			local name = known or "In your bags"
			local key = "h" .. held.item
			local stop = at[key] or { who = name, title = "Accept " .. quest.name, deed = { picture = "!",
				text = known and ("Use %s from your bags"):format(known) or "Use it from your bags" } }
			Attach(key, { kind = "pickup", id = quest.id, title = quest.name, level = quest.level, item = held.item, held = true }, stop)
		end
	end
	return stops
end

-- Ordering

local function Involves(stop, id)
	for _, action in ipairs(stop.actions) do
		if action.id == id then return true end
	end
	return false
end

-- The title, seconds left and share of time left of a stop's most urgent timed quest, or nil. Timed quests go before
-- everything else.
function R.Clock(stop)
	local title, least, share
	for _, action in ipairs(stop.view and stop.view.actions or stop.actions) do
		if action.kind ~= "pickup" and not action.done then
			local left, time = L.Clock(action.id)
			if left and (not least or left < least) then title, least, share = action.title, left, left / time end
		end
	end
	return title, least, share
end

local working                -- quest whose objective led last time (RULES.atWork)
local LEAD = {
	turned = 150,  -- yards the player can get farther from the first stop before another may take its place
	handIn = 0.5,  -- a turn-in closer than this share of the way to the first stop goes before it
	jump = 400,    -- yards between two builds that mean a teleport or flight (a walk is at most 150)
}
-- The stop that led last time: key, least (the closest the player got to it), map, and north and west (where the
-- player was).
local holding = {}

local function LeadKey(stop)
	local action = stop.actions and stop.actions[1]
	return stop.kind .. (action and action.id or "") .. (stop.thing and tostring(stop.thing) or "")
end

-- Puts stops in order: the singled-out quest, timed quests by time left, then nearest to nearest, and those on other
-- continents or with no position last. `led` has the quests of the guide's live steps, which are never singled out.
local function Order(stops, led)
	local route, near, far = {}, {}, {}
	for _, stop in ipairs(stops) do
		if stop.north and stop.continent == W.continent then
			near[#near + 1] = stop
		else
			far[#far + 1] = stop
		end
	end

	local first = R.Singled()
	if first ~= 0 and not led[first] then
		for _, list in ipairs({ near, far }) do
			for i, stop in ipairs(list) do
				if Involves(stop, first) then
					stop.chosen = true
					route[1] = table.remove(list, i)
					break
				end
			end
			if route[1] then break end
		end
	end

	local north, west = W.north, W.west
	if route[1] and route[1].north then north, west = route[1].north, route[1].west end
	local timed = {}
	for i = #near, 1, -1 do
		local _, left = R.Clock(near[i])
		if left then
			near[i].clock = left
			timed[#timed + 1] = table.remove(near, i)
		end
	end
	table.sort(timed, function(a, b) return a.clock < b.clock end)
	for _, stop in ipairs(timed) do
		route[#route + 1] = stop
		north, west = stop.north, stop.west
	end
	local head = #route
	-- Distances are worked out inline here for speed, the same way as W.Between.
	local sqrt, en, ew = math.sqrt, {}, {}
	for i, stop in ipairs(near) do
		local at = Entered(stop)
		en[i], ew[i] = at.north, at.west
	end
	while #near > 0 do
		local pick, least
		for i = 1, #near do
			local dn, dw = north - en[i], west - ew[i]
			local yards = sqrt(dn * dn + dw * dw)
			if not least or yards < least then pick, least = i, yards end
		end
		-- The stop that led stays first while the player walks to it. It loses that when it's gone, when the player
		-- turns away from it, or when a turn-in is much closer. Walking through another quest's area isn't enough.
		if #route == 0 then
			-- A new zone, a teleport or a flight starts over.
			local jumped = holding.north ~= nil and W.Between(W.north, W.west, holding.north, holding.west) > LEAD.jump
			if holding.map ~= W.map or jumped then holding.key, holding.least, holding.map = nil, nil, W.map end
			holding.north, holding.west = W.north, W.west
			local at, own
			for i, stop in ipairs(near) do
				if LeadKey(stop) == holding.key then at, own = i, stop end
			end
			if at then
				local yards = Entered(own).yards
				if yards then
					if not holding.least or yards < holding.least then holding.least = yards end
					local turned = yards > holding.least + LEAD.turned
					local handIn = near[pick].kind == "turnin" and own.kind ~= "turnin" and near[pick].yards
						and near[pick].yards < yards * LEAD.handIn
					-- Once there, the nearest goes first again.
					turned = turned or yards <= RULES.atWork
					if at ~= pick and not turned and not handIn then
						pick = at
					elseif at ~= pick then
						if yards > RULES.atWork then near[pick].switched = handIn and "handin" or "turned" end
						holding.least = nil
					end
				end
			else
				holding.least = nil
			end
			holding.key = LeadKey(near[pick])
		end
		-- In the area of the objective that led, a nearby turn-in doesn't take the lead until the work is done.
		if #route == 0 and near[pick].kind == "turnin" then
			for i, stop in ipairs(near) do
				if stop.kind == "goal" and stop.among and stop.actions[1].id == working then pick = i end
			end
		end
		-- The objective that led stays ahead of other objectives within RULES.atWork.
		if #route == 0 and near[pick].kind == "goal" then
			for i, stop in ipairs(near) do
				local at = Entered(stop)
				if stop.kind == "goal" and stop.actions[1].id == working and (stop.among or (at.yards and at.yards <= RULES.atWork)) then pick = i end
			end
		end
		if #route == 0 then working = near[pick].kind == "goal" and near[pick].actions[1].id or nil end
		table.remove(en, pick)
		table.remove(ew, pick)
		local stop = table.remove(near, pick)
		route[#route + 1] = stop
		north, west = stop.north, stop.west
	end

	-- 2-opt: reverse stretches of the route where that makes it shorter. The first stop stays first. rn and rw are the
	-- stops' positions, reversed along with them.
	local last = math.min(#route, head + RULES.untangle)
	local rn, rw = {}, {}
	for k = head + 1, math.min(#route, last + 1) do rn[k], rw[k] = route[k].north, route[k].west end
	local function Apart(a, b)
		local dn, dw = rn[a] - rn[b], rw[a] - rw[b]
		return sqrt(dn * dn + dw * dw)
	end
	local turned, passes = true, 0
	while turned and passes < 4 do
		turned, passes = false, passes + 1
		for i = head + 2, last - 1 do
			for j = i + 1, last do
				local after = route[j + 1] ~= nil
				local was = Apart(i - 1, i) + (after and Apart(j, j + 1) or 0)
				local now = Apart(i - 1, j) + (after and Apart(i, j + 1) or 0)
				if now + 1 < was then
					local a, b = i, j
					while a < b do
						route[a], route[b] = route[b], route[a]
						rn[a], rn[b], rw[a], rw[b] = rn[b], rn[a], rw[b], rw[a]
						a, b = a + 1, b - 1
					end
					turned = true
				end
			end
		end
	end

	-- By the client's distance, then by quest ID.
	table.sort(far, function(a, b)
		if (a.yards ~= nil) ~= (b.yards ~= nil) then return a.yards ~= nil end
		if a.yards and b.yards and a.yards ~= b.yards then return a.yards < b.yards end
		return a.actions[1].id < b.actions[1].id
	end)
	for _, stop in ipairs(far) do route[#route + 1] = stop end
	return route
end

local function ZoneStop(zone)
	local stop = { kind = "zone", who = zone.name, zone = zone, actions = {} }
	return Place(stop, zone.map, zone.hub.x, zone.hub.y, W.Walk(zone.map, zone.hub.x, zone.hub.y))
end
R.ZoneStop = ZoneStop

-- Adds zone suggestions at the end. A zone the player picked goes first until they arrive.
local function AddZones(route)
	local reach = 0
	for _, stop in ipairs(route) do
		if stop.north and stop.continent == W.continent then reach = reach + 1 end
	end
	-- None while the position is unknown (in a dungeon), or while a guide leads unless they're set to always show.
	local want = 0
	local guided = false
	for _, stop in ipairs(route) do
		if stop.kind == "guide" and not stop.side then guided = true end
	end
	if not W.Known() or not ns.Levelling() or (guided and T.db.zones ~= "always") then
		want = 0
	elseif T.db.zones == "always" then
		want = 2
	elseif T.db.zones == "short" and reach < RULES.atHand then
		want = reach == 0 and 3 or 2
	end
	-- The last guide is finished.
	if G.finished and W.Known() and T.db.zones ~= "never" and want < 2 then want = 2 end

	if R.pinnedZone == W.map or R.Singled() ~= 0 then R.pinnedZone = nil end
	local chosen = R.pinnedZone and Z.Get(R.pinnedZone)
	if chosen then
		local stop = ZoneStop(chosen)
		stop.chosen = true
		table.insert(route, 1, stop)
	else
		R.pinnedZone = nil
	end
	if want > 0 then
		local added = chosen and 1 or 0
		for _, zone in ipairs(Z.Best(want + 1)) do
			if added < want and zone ~= chosen then
				route[#route + 1] = ZoneStop(zone)
				added = added + 1
			end
		end
	end
	return route
end

-- Redirecting guide steps. When all a step still needs is kills, loot or gathering, its stop moves from the guide's
-- spot to the best camp (Stand), if the player is in that camp's area or the camp costs less.
local AIM = {
	reach = 1500,  -- yards: a camp farther than this isn't used
	keep = 1.4,  -- how much worse a camp may get before a redirected step goes back to the guide's spot
}
local aimedNear = {}         -- steps redirected last time, by step index

-- True for a step to accept a quest that starts from an item the player doesn't have yet.
local function Unstarted(line)
	if line.command ~= "accept" or not line.id then return false end
	local quest = D.Quest(line.id)
	if not (quest and quest.starts[1]) then return false end
	for _, token in ipairs(quest.starts) do
		if token.kind ~= "i" or C_Item.GetItemCount(token.id) > 0 then return false end
	end
	return true
end

-- Where a guide step's open kills, loot and gathering can be done, or nil if the step asks for anything else. Returns
-- the lists of places, the step's line number for each, whether a line was left out because it names an NPC, and with
-- `ground` (spawn points instead) what each list is: GoalPlaces' `from`, with `left` added. A client quest area has
-- `kind`, `game`, `inner` and `asks` instead (see Stand).
local function Work(view, ground)
	local lists, whose, tied = {}, {}, false
	local from = ground and {} or nil
	local person = {}
	for _, named in ipairs(view.names or {}) do
		if named.kind == "target" and named.task then person[named.task] = true end
	end
	for _, line in ipairs(view.lines) do
		if line.can and not line.done and not Unstarted(line) then
			if person[line.number] then
				tied = true
			else
				local before = #lists
				local left           -- how many the line still needs, if known
				if line.command == "complete" and line.id and L.Has(line.id) then
					local index = line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1
					local goal = L.Goals(line.id)[index]
					left = goal and (goal.need or 1) - (goal.have or 0)
					for _, token in ipairs(goal and not goal.finished and L.Asked(goal) or {}) do GoalPlaces(token, lists, ground, from) end
					-- The client's quest area replaces them under the same rules as in NearestGoal.
					local spawned = false
					for i = before + 1, ground and #lists or 0 do
						if from[i].how == "auction" or (not RULES.shop[from[i].how] and Spawned(lists[i])) then spawned = true end
					end
					local game = ground and goal and not goal.finished and not goal.lacks and not spawned and GameArea(line.id)
					if game and not Pinned(lists, from, before + 1, #lists) then
						local inner, most = {}, nil
						for i = #lists, before + 1, -1 do
							if not RULES.shop[from[i].how] and Solid(ns.HOW[from[i].how]) then
								inner[#inner + 1] = lists[i]
								local ask = Asks(from[i].how, from[i].chance, left)
								if not most or ask.need * ask.each > most.need * most.each then most = ask end
							end
							lists[i], from[i] = nil, nil
						end
						lists[#lists + 1] = game
						from[#lists] = { kind = ns.QuestKind(line.id, index), game = true, inner = inner, asks = most }
					end
				elseif line.command == "collect" and line.id then
					GoalPlaces({ kind = "i", id = line.id }, lists, ground, from)
					left = (tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1) - C_Item.GetItemCount(line.id)
				elseif line.command ~= "goto" then
					return nil
				end
				for i = before + 1, #lists do
					whose[i] = line.number
					if from then from[i].left = left end
				end
			end
		end
	end
	return lists, whose, tied, from
end

-- A better place for a guide step than the guide's spot, or nil. It's Stand's result with:
--   number  the step's line it's for
--   found   the value for stop.among
--   others  other things in the same area: { kind, name }
--   buys    set when it's an auctioneer
--   needs   set when it's for an item that's needed first
--   beside  it's an exact place next to the guide's spot
-- When it returns nil because the guide's spot is better, the second value is the camp that lost.
--   yards  the distance to the guide's spot
--   only   the "nearest area" setting is off, so only move the step when the guide's spot is no use
local function NearerPlace(view, yards, only)
	local lists, whose, _, from = Work(view, true)
	if not lists then return nil end
	-- Buying at auction waits until it's all that's left of the step.
	local bought, rest = 0, 0
	local moved = false          -- the guide's spot is no use for what's left, so use another however far it is
	for i in ipairs(lists) do
		if from[i].how == "auction" then
			bought = bought + 1
			-- The guide's spot is for the item that's now bought.
			if view.led ~= nil and whose[i] == view.led then moved = true end
		else
			rest = rest + 1
		end
	end
	if bought > 0 and rest == 0 then
		local spot = Stand(lists, "buy" .. view.step.index, {})
		if not spot then return nil end
		spot.number, spot.buys, spot.others = whose[spot.list], from[spot.list], {}
		return spot
	elseif bought > 0 then
		local keptLists, keptWhose, keptFrom = {}, {}, {}
		for i in ipairs(lists) do
			if from[i].how ~= "auction" then
				keptLists[#keptLists + 1] = lists[i]
				keptWhose[#keptLists], keptFrom[#keptLists] = whose[i], from[i]
			end
		end
		lists, whose, from = keptLists, keptWhose, keptFrom
	end
	-- The guide's spot is an auctioneer, but the player farms the item instead.
	if rest > 0 and ns.Stock and ns.Stock.Beside(view) then moved = true end
	local kinds, solid, exact = {}, {}, {}
	-- Check each line's lists together for being at exact places only.
	local head = 1
	while head <= #lists do
		local last = head
		while last < #lists and whose[last + 1] == whose[head] do last = last + 1 end
		local pinned = Pinned(lists, from, head, last)
		for i = head, last do exact[i] = pinned and not RULES.shop[from[i].how] end
		head = last + 1
	end
	local asks = {}
	for i in ipairs(lists) do
		kinds[i] = from[i].kind or ns.HOW[from[i].how]
		solid[i] = (Solid(kinds[i]) and not exact[i]) or from[i].game == true
		asks[i] = from[i].asks or Asks(from[i].how, from[i].chance, from[i].left)
	end
	-- If the guide's spot is for a line that needs an item first, go where that item is, however far.
	local wanting, which, firm, once = {}, {}, {}, {}
	for i, places in ipairs(lists) do
		if from[i].needs and (view.led == nil or whose[i] == view.led) then
			wanting[#wanting + 1] = places
			which[#wanting], firm[#wanting], once[#wanting] = i, solid[i], Asks(from[i].how, from[i].chance, 1)
		end
	end
	local first = #wanting > 0 and Stand(wanting, "need" .. view.step.index, firm, nil, once)
	if first then
		local i = which[first.list]
		first.number, first.needs, first.others = whose[i], from[i], {}
		first.found = Among(first, kinds[i])
		return first
	end
	if only and not moved then return nil end
	local inner = {}
	for i in ipairs(lists) do inner[i] = from[i].inner end
	local spot = Stand(lists, "aim" .. view.step.index, solid, inner, asks)
	if not spot then return nil end
	spot.number = whose[spot.list]
	spot.found = Among(spot, kinds[spot.list], from[spot.list].game)
	spot.others = {}
	for _, index in ipairs(spot.also) do
		if Solid(kinds[index]) then spot.others[#spot.others + 1] = { kind = kinds[index], name = from[index].name } end
	end
	-- An exact place next to the guide's spot always wins. The guide may give one spot for three levers, and we know
	-- where each one is.
	if exact[spot.list] and view.north and view.continent == W.continent then
		local _, north, west = W.ToWorld(spot.map, spot.x, spot.y)
		if north and W.Between(view.north, view.west, north, west) <= RULES.atWork then
			spot.beside = true
			return spot
		end
	end
	local wasNear = aimedNear[view.step.index] == true
	local ease = wasNear and AIM.keep or 1
	-- The guide's spot also counts the wait for respawns, so a spot with one spawn loses to a camp farther away.
	local own = yards
	if yards and spot.solid and view.north and view.continent == W.continent then own = AREA.PriceOf(spot, view.north, view.west, yards) end
	local better = spot.yards <= AIM.reach * ease and (not own or spot.cost < own * AREA.better * ease)
	if (spot.found and (wasNear or not own or spot.cost <= own)) or moved or better then return spot end
	-- Forget the losing camp, so the next build doesn't favor it as Stand's last choice.
	stood["aim" .. view.step.index] = nil
	return nil, spot
end

-- The highest quest level at a stop, if it's STEEP or more above the player.
local STEEP = 3
local function TooHigh(stop)
	local high
	for _, action in ipairs(stop.actions) do
		local level = action.level or 0
		if action.kind ~= "pickup" and level >= L.Level() + STEEP and (not high or level > high) then high = level end
	end
	return high
end

local aim                    -- { step, number }: the line of a step the player asked the way to (R.Aim)

-- The guide's live steps as stops. The second value is the stops held off the route because ShyScanner watches for
-- their creature (stop.watched). A step the player took is never held.
--   offered  true for the optional catch-up steps instead (R.offered)
--   taken    steps the player took (R.StepsTaken). Those that aren't live are added in front
local function GuideStops(offered, taken)
	local stops, held, mine = {}, {}, {}
	local kept = false       -- the aimed line is still open
	local near = {}          -- becomes aimedNear
	local entries = offered and G.offered or G.active
	if not offered and taken and taken[1] then
		local extras = {}
		for _, took in ipairs(taken) do
			local live = false
			for _, entry in ipairs(entries) do
				if entry.step.index == took.index and (entry.guide or G.current) == took.guide then live, mine[entry] = true, true end
			end
			local extra = not live and took.guide == G.current and G.Entry(took.index)
			if extra then
				extra.taken = true
				extras[#extras + 1] = extra
			end
		end
		if extras[1] then
			for _, entry in ipairs(G.active) do extras[#extras + 1] = entry end
			entries = extras
		end
	end
	for _, entry in ipairs(entries) do
		local view = G.Describe(entry.guide or G.current, entry.step, entry.parts, nil, entry.ghosts)
		local watched = ns.elusiveActive and not offered and entry.side and not (entry.taken or mine[entry]) and ns.ElusiveDeferStop(view)
		local stop = { kind = "guide", view = view, who = view.who, side = entry.side, manual = entry.manual, first = entry.first,
			needed = entry.needed, catch = entry.catch, offered = offered or nil, taken = entry.taken, actions = {} }
		for _, action in ipairs(view.actions) do
			if not action.done then stop.actions[#stop.actions + 1] = action end
		end
		stop.map, stop.x, stop.y = view.map, view.x, view.y
		stop.continent, stop.north, stop.west, stop.up = view.continent, view.north, view.west, view.up
		-- Something done on the spot, like accepting a quest from an item in the bags.
		if view.deed then stop.deed, stop.title = view.deed, view.deed.title end
		if watched then
			stop.watched = watched
			held[#held + 1] = stop
		else
		local task = not offered and aim and aim.step == entry.step.index and aim.number
		for _, line in ipairs(task and view.lines or {}) do
			if line.number == task and line.at and line.can and not line.done then
				local at = line.at
				stop.map, stop.x, stop.y = at.map, at.x, at.y
				stop.continent, stop.north, stop.west, stop.up = at.continent, at.north, at.west, at.up
				stop.aimed = task
				stop.led, stop.who = task, G.Who(view, task)
			end
		end
		if task then kept = kept or stop.aimed ~= nil end
		if stop.north and stop.continent == W.continent and W.Known() then
			stop.yards = W.WalkTo(stop.north, stop.west)
		end
		if W.Known() and not offered and not stop.aimed then
			local nearer, watched = NearerPlace(view, stop.yards, T.db.guide.nearby == false)
			stop.stands = watched
			if nearer then
				Place(stop, nearer.map, nearer.x, nearer.y, nearer.yards)
				stop.nearer, stop.stands, stop.among, stop.also = true, nearer, nearer.found, nearer.others
				stop.beside = nearer.beside
				stop.needs = nearer.needs
				if nearer.number then stop.led, stop.who = nearer.number, G.Who(view, nearer.number) end
				if nearer.buys then
					stop.source, stop.seller, stop.who = nearer.buys, nearer.buys.id, nearer.buys.who
					stop.buys = ns.Stock.Buys(stop)
				end
				near[entry.step.index] = true
			end
		end
		stop.high = TooHigh(stop)
		stops[#stops + 1] = stop
		end
	end
	if not offered then aimedNear = near end
	if not offered and not kept then aim = nil end
	return stops, held
end

-- Points the route at one line of a guide step until it's done. Calling it again clears it.
function R.Aim(stop, number)
	local index = stop.view.step.index
	if aim and aim.step == index and aim.number == number then aim = nil else aim = { step = index, number = number } end
	ns.Refresh()
end

-- Taken steps: guide steps the player chose to do first (R.TakeStep). Saved in ns.char.taken as { key = the guide's
-- key, steps = { { id, from }, ... } }, where `from` is the step the guide was on then. Changing guides clears them.
local NONE = {}
local function Kept()
	local kept = ns.char and ns.char.taken
	if type(kept) ~= "table" then return nil end
	-- The old format, with a single step.
	if kept.id then
		kept.steps, kept.id, kept.from = { { id = kept.id, from = kept.from } }, nil, nil
	end
	if type(kept.steps) ~= "table" or not kept.steps[1] then
		ns.char.taken = nil
		return nil
	end
	return kept
end

-- The taken steps in order, as { guide, index, from, id }. Empty during a dungeon run, but they're kept for after.
function R.StepsTaken()
	local kept = Kept()
	if not kept then return NONE end
	local guide = G.current
	if not guide or guide.run then return NONE end
	-- A step along the way can belong to an earlier guide.
	if G.KeyOf(guide) ~= kept.key then
		for _, entry in ipairs(G.active) do
			if entry.guide and G.KeyOf(entry.guide) == kept.key then guide = entry.guide break end
		end
	end
	if G.KeyOf(guide) ~= kept.key then
		ns.char.taken = nil
		return NONE
	end
	local out = {}
	for i = #kept.steps, 1, -1 do
		local step = kept.steps[i]
		local index = G.StepOf(step.id, guide)
		if index then
			-- from: true if the guide was already on this step when it was taken.
			table.insert(out, 1, { guide = guide, index = index, from = step.from == step.id, id = step.id })
		else
			table.remove(kept.steps, i)
		end
	end
	if not out[1] then ns.char.taken = nil end
	return out
end

-- The first taken step, or nil.
function R.StepTaken()
	return R.StepsTaken()[1]
end

-- A step's place among the taken ones (nil if it isn't one), and how many there are.
function R.TakenAt(index, guide)
	local taken = R.StepsTaken()
	for at, took in ipairs(taken) do
		if took.index == index and took.guide == (guide or G.current) then return at, #taken end
	end
	return nil, #taken
end

local function Forget(id)
	local kept = Kept()
	if not kept then return end
	for i = #kept.steps, 1, -1 do
		if kept.steps[i].id == id then table.remove(kept.steps, i) end
	end
	if not kept.steps[1] then ns.char.taken = nil end
end

-- The step the guide is on, whatever leads the route: the index and guide of its first live step that isn't along the
-- way, or nil.
function R.GuidePlace()
	for _, entry in ipairs(G.active) do
		if not entry.side then return entry.step.index, entry.guide or G.current end
	end
end

-- Moves the taken steps to the front of `guided`, in the player's order. A taken step is forgotten once it's done or
-- skipped, or when the guide itself reaches it.
local function TakenFirst(guided, taken)
	if not taken[1] then return end
	local own                    -- the guide's first step
	for _, stop in ipairs(guided) do
		if not stop.taken then own = stop break end
	end
	local front = {}
	for _, took in ipairs(taken) do
		local found
		for i, stop in ipairs(guided) do
			if stop.view.step.index == took.index and (stop.view.guide or G.current) == took.guide then
				found = i
				break
			end
		end
		local stop = found and guided[found]
		if not stop or (stop == own and not stop.side and not took.from) then
			Forget(took.id)
		else
			stop.taken = true
			front[#front + 1] = table.remove(guided, found)
		end
	end
	for i, stop in ipairs(front) do table.insert(guided, i, stop) end
end

-- Takes a guide step, after those already taken, or lets it go if `taken` is false. Taking one also lets go of a taken
-- errand and the singled-out quest.
function R.TakeStep(stop, taken)
	if not (stop and stop.kind == "guide") then return end
	local guide = stop.view.guide or G.current
	local id = G.StepId(stop.view.step.index, guide)
	if not id then return end
	if taken == false then
		Forget(id)
	else
		local kept = Kept()
		if kept and kept.key ~= G.KeyOf(guide) then kept = nil end
		if not kept then
			kept = { key = G.KeyOf(guide), steps = {} }
			ns.char.taken = kept
		end
		for _, step in ipairs(kept.steps) do
			if step.id == id then return end
		end
		local place, of = R.GuidePlace()
		kept.steps[#kept.steps + 1] = { id = id, from = place and G.StepId(place, of) or nil }
		local errand = R.errandLed
		if errand then
			R.errandLed = nil
			if ns.Arrow and ns.Arrow.Let then ns.Arrow.Let("errand:" .. tostring(errand)) end
		end
		ns.char.singled = nil
	end
	ns.Refresh()
	if ns.ApplyPins then ns.ApplyPins(true) end
end

-- Moves a taken step up (-1), down (1) or to the top (true).
function R.MoveTaken(stop, by)
	local kept = Kept()
	local id = kept and stop and stop.view and G.StepId(stop.view.step.index, stop.view.guide or G.current)
	if not id then return end
	local steps = kept.steps
	for i, step in ipairs(steps) do
		if step.id == id then
			local to = by == true and 1 or math.max(1, math.min(#steps, i + by))
			if to == i then return end
			table.insert(steps, to, table.remove(steps, i))
			ns.Refresh()
			if ns.ApplyPins then ns.ApplyPins(true) end
			return
		end
	end
end

-- Lets go of every taken step.
function R.LetGoTaken()
	if not ns.char.taken then return end
	ns.char.taken = nil
	ns.Refresh()
	if ns.ApplyPins then ns.ApplyPins(true) end
end

-- Removes what the guide's live steps already cover from the other stops.
local function WithoutGuided(stops, guided)
	local covered = {}
	for _, stop in ipairs(guided) do
		for _, action in ipairs(stop.actions) do covered[action.kind .. action.id] = true end
	end
	local kept = {}
	for _, stop in ipairs(stops) do
		for i = #stop.actions, 1, -1 do
			local action = stop.actions[i]
			if covered[action.kind .. action.id] then table.remove(stop.actions, i) end
		end
		if #stop.actions > 0 then
			stop.kind = stop.actions[1].kind
			for _, action in ipairs(stop.actions) do
				if action.kind == "turnin" then stop.kind = "turnin" end
			end
			kept[#kept + 1] = stop
		end
	end
	return kept
end

-- True when all a guide step still needs is XP.
local function OnlyGrind(stop)
	local asks = false
	for _, line in ipairs(stop.view.lines) do
		if line.can and not line.done then
			if line.command ~= "xp" then return false end
			asks = true
		end
	end
	return asks
end

-- Detours: nearby stops that go before the guide's first step (Detour, below).
local detoured = {}          -- stops that detoured last time, by kind .. quest

-- True for a pickup that's better than grinding: not a dungeon quest, and doable at this level.
local function WorthTaking(stop)
	for _, action in ipairs(stop.actions) do
		local quest = action.kind == "pickup" and D.Quest(action.id)
		if quest and not quest.flags:find("d", 1, true)
			and (quest.level == 0 or (quest.level <= L.Level() + RULES.above and not L.Outgrown(quest))) then
			return true
		end
	end
	return false
end

local ledStep                -- index of the guide step that led last time

-- True when the step has kills or gathering left.
local function AtWork(stop)
	for _, line in ipairs(stop.view.lines) do
		if line.can and not line.done and (line.command == "complete" or line.command == "collect") then return true end
	end
	return false
end

-- Looking ahead
-- A guide's order assumes the player is where each step is, but kills and loot can end anywhere. So an objective from
-- one of the next few steps goes first when that makes the walk through them shorter.
local FORWARD = {
	steps = 6,  -- how many guide steps to look at
	reach = 800,  -- yards: an objective farther away is never brought forward
	gain = 120,  -- yards it has to save
	aside = 0.5,  -- it may add no more than this share of the way to the guide's step
	back = 20,  -- guide steps searched for one that comes back here (G.ComesBack)
	camp = 300,  -- yards within which the rest of that step has to be doable (Camped)
}
local spots = setmetatable({}, { __mode = "k" })   -- Spots' cache
local spotsOn                -- the continent it's for

-- A list of places as world positions on this continent: { north, west, north, west, ... }.
local function Spots(places)
	if spotsOn ~= W.continent then
		wipe(spots)
		spotsOn = W.continent
	end
	local list = spots[places]
	if not list then
		list = {}
		for _, place in ipairs(places) do
			for i = 1, place.dungeon and 0 or #place.points, 2 do
				local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
				if north and continent == spotsOn then
					list[#list + 1] = north
					list[#list + 1] = west
				end
			end
		end
		spots[places] = list
	end
	return list
end

-- Average yards from a spawn to its nearest neighbor. Looks at the first 40 spawns.
local hops = setmetatable({}, { __mode = "k" })
local function Hop(places)
	local hop = hops[places]
	if not hop then
		local list = Spots(places)
		local all = #list / 2
		local count, total = math.min(all, 40), 0
		for i = 1, count do
			local least
			for j = 1, all do
				if j ~= i then
					local yards = W.Between(list[i * 2 - 1], list[i * 2], list[j * 2 - 1], list[j * 2])
					if not least or yards < least then least = yards end
				end
			end
			total = total + math.min(least or 0, EFFORT.apart)
		end
		hop = count > 0 and total / count or 0
		hops[places] = hop
	end
	return hop
end

local Owed   -- below

-- Returns the seconds to get `count` of a goal from its quickest source, whether that source has only one or two
-- spawns, and the number of fights. An item that's another quest's reward costs that whole quest, if it isn't done.
--   inner   this is already that other quest, so don't follow a reward it needs
--   farmed  as if nothing is bought at auction
local function Effort(token, count, inner, farmed)
	if not farmed and token.kind ~= "c" and token.kind ~= "o" and token.kind ~= "k" and R.Bought(token.id, nil, count) then
		return count * EFFORT.handle + EFFORT.mail, false, 0
	end
	-- Owed can call back into this, so there is one set of lists per depth.
	local depth = GP.depth + 1
	-- An error partway leaves the depth too high. Starting over is safe.
	if depth > GP.DEEPEST then depth = 1 end
	local pool = GP.pools[depth]
	if not pool then
		pool = { lists = {}, from = { pooled = true } }
		GP.pools[depth] = pool
	end
	local lists, from = pool.lists, pool.from
	for i = #lists, 1, -1 do lists[i] = nil end
	GP.depth = depth
	GoalPlaces(token, lists, true, from, nil, true, true)
	local best, alone, fights
	for i = 1, #lists do
		local places = lists[i]
		local how, chance, quest = from[i].how, from[i].chance, from[i].quest
		local seconds, units = EFFORT.handle, 0
		if how ~= "sells" and how ~= "gives" then
			units = count
			if how == "drops" then units = math.min(EFFORT.most, count / (math.max(1, chance or 100) / 100)) end
			seconds = units * (((how == "kill" or how == "drops") and EFFORT.Fight() or EFFORT.handle) + Hop(places) / EFFORT.stride * EFFORT.crowd)
			if how ~= "kill" and how ~= "drops" then units = 0 end
		elseif quest and not inner and not L.Done(quest) then
			local data = D.Quest(quest)
			for index = 1, data and #data.goals or 0 do
				local more, few = Owed(quest, index, true)
				seconds, units = seconds + more, units + few
			end
		end
		if not best or seconds < best then best, alone, fights = seconds, #Spots(places) <= 2, units end
	end
	GP.depth = depth - 1
	return best or count * EFFORT.handle, alone == true, fights or 0
end

-- Seconds and fights left for a quest's objective, or for all of it if the quest isn't in the log. When the data
-- doesn't say how many it needs, that's one of a lone creature and EFFORT.asked of anything else.
function Owed(id, index, inner)
	if L.Has(id) then
		local goal = L.Goals(id)[index]
		if not goal or goal.finished then return 0, 0 end
		local left = math.max(1, (goal.need or 1) - (goal.have or 0))
		local least, fights
		for _, token in ipairs(goal.tokens) do
			local seconds, _, units = Effort(token, left, inner)
			if not least or seconds < least then least, fights = seconds, units end
		end
		return least or left * EFFORT.handle, fights or 0
	end
	local quest = D.Quest(id)
	local token = quest and quest.goals[index]
	if not token or token.kind == "s" then return 0, 0 end
	local asked = D.Asked(id, index)
	local seconds, alone, fights = Effort(token, asked or EFFORT.asked, inner)
	if alone and not asked then
		local one, _, few = Effort(token, 1, inner)
		seconds, fights = one, few
	end
	return seconds, fights
end

-- Owed, with the last answer kept for this frame: callers ask for the seconds and then for the fights.
EFFORT.last = {}
function EFFORT.Owed(id, index)
	local last, stock = EFFORT.last, ns.Stock
	local said = stock and stock.version
	if last.id ~= id or last.index ~= index or last.stamp ~= L.stamp or last.level ~= L.Level() or last.drops ~= D.dropsVersion
		or last.making ~= R.Making() or last.said ~= said or last.at ~= GetTime() then
		last.seconds, last.fights = Owed(id, index)
		last.id, last.index, last.stamp, last.level, last.drops, last.making = id, index, L.stamp, L.Level(), D.dropsVersion, R.Making()
		last.said, last.at = said, GetTime()
	end
	return last.seconds, last.fights
end

-- Seconds left for a quest's objective.
function R.Effort(id, index)
	return (EFFORT.Owed(id, index))
end

-- Kills left for a quest's objective.
function R.Fights(id, index)
	local _, fights = EFFORT.Owed(id, index)
	return fights
end

-- The same two for `count` of an item.
function R.EffortOf(item, count)
	return (Effort({ kind = "i", id = item }, count or 1))
end

function R.FightsOf(item, count)
	return select(3, Effort({ kind = "i", id = item }, count or 1))
end

-- Bought at auction
-- Tradeable items that are slow to farm are bought at the auction house, and the stop is then the nearest auctioneer.
-- Stock.lua has the auctioneers, the prices, and what the player said about buying an item.
EFFORT.mail = 90         -- seconds to collect what was bought from a mailbox
EFFORT.known = 400       -- answers remembered between builds, at most
EFFORT.bought = { built = -1 }
R.buys = 0               -- goes up whenever an answer from R.Bought changes
-- True for an item that can be traded.
function R.Sold(item)
	local data = D.Item(item)
	return data ~= nil and data.hands == true
end
-- True for an item only players have: nothing drops, holds or sells it.
function R.Crafted(item)
	local data = D.Item(item)
	return data ~= nil and not data.sources[1] and not (data.more and data.more[1])
end
-- Seconds to farm `count` of an item, even if it would be bought.
function R.Farming(item, count)
	return (Effort({ kind = "i", id = item }, count or 1, nil, true))
end
-- How many of an item `quest` still needs, or the whole log, or 1.
function EFFORT.Left(item, quest)
	for _, goal in ipairs(quest and L.Has(quest) and L.Goals(quest) or {}) do
		for _, token in ipairs(goal.finished and {} or goal.tokens) do
			if token.id == item and token.kind ~= "c" and token.kind ~= "o" and token.kind ~= "k" then
				return math.max(1, (goal.need or 1) - (goal.have or 0))
			end
		end
	end
	return T.Wanted and T:Wanted(item) or 1
end
-- Which of a quest's open objectives are bought and which are farmed, as a string to compare ("1b2f").
function EFFORT.Buying(id)
	local word = ""
	for index, goal in ipairs(L.Has(id) and L.Goals(id) or {}) do
		for _, token in ipairs(goal.finished and {} or L.Asked(goal)) do
			if (token.kind == "i" or token.kind == "s") and R.Sold(token.id) then
				word = word .. index .. (R.Bought(token.id) and "b" or "f")
			end
		end
	end
	return word
end
-- Whether to buy an item at auction: true and how many, or false and why not. `count` is how many are needed, and
-- otherwise it comes from EFFORT.Left. The reasons, with the limits from the weights in Data:
--   "bound"      it can't be traded
--   "selfFound"  the player doesn't use the auction house
--   "nowhere"    no usable auctioneer on this continent
--   "early"      the player is under level buy_from
--   "farm"       the player chose to farm it
--   "none"       nobody was selling one a moment ago
--   "quick"      farming takes no more than buy_over seconds each
--   "short"      not enough gold after setting some aside for the class trainer. Also returns the copper missing (nil
--                if no price is known) and the copper set aside
-- "early" and "quick" don't apply to items only players have. With no known price, each is taken to cost buy_spare, or
-- buy_crafted for those.
function R.Bought(item, quest, count)
	local S = ns.Stock
	if not (S and R.Sold(item)) then return false, "bound" end
	-- Answers are cached per build. EFFORT.other has the shown route's while the next one is being built.
	local making = R.Making()
	local kept = EFFORT.bought
	if kept.built ~= making and EFFORT.other and EFFORT.other.built == making then kept = EFFORT.other end
	local uses = S.UsesAuctions()
	if kept.built ~= making or kept.stamp ~= L.stamp or kept.continent ~= W.continent or kept.uses ~= uses
		or kept.said ~= S.version or kept.drops ~= D.dropsVersion or kept.level ~= L.Level() then
		-- was: the last answers, to see what changed. costs: amounts of gold to be told about.
		local last = EFFORT.bought
		local was, known = last.was or {}, last.known or 0
		if known > EFFORT.known then was, known = {}, 0 else was = keep.Copy(was) end
		kept = { built = making, stamp = L.stamp, continent = W.continent, uses = uses, said = S.version, drops = D.dropsVersion,
			level = L.Level(), answers = {}, was = was, known = known, costs = {} }
		EFFORT.other = last.built == R.built and making ~= R.built and last or nil
		EFFORT.bought = kept
		Shy.MoneyEdges("ShyQuest auction", EFFORT.Gold)
	end
	-- Item, quest and count packed into one number.
	local key = (item * 1000000 + (quest or 0)) * 1000 + math.min(count or 0, 999)
	local answer = kept.answers[key]
	if not answer then
		local left = count or EFFORT.Left(item, quest)
		local said = S.Said(item)
		local weights = ns.data.weights or NONE
		local crafted = R.Crafted(item)
		-- Saved first, because Effort can ask for the same item again.
		answer = { left = left, why = "quick" }
		kept.answers[key] = answer
		if not uses then
			answer.why = "selfFound"
		elseif not S.AuctionHere() then
			answer.why = "nowhere"
		elseif weights.buy_from and kept.level < weights.buy_from and not crafted then
			answer.why = "early"
		elseif said then
			answer.why = said
		elseif weights.buy_over and (crafted or Effort({ kind = "i", id = item }, left, nil, true) > weights.buy_over * left) then
			local each = S.Cost(item)
			answer.why, answer.priced = nil, each ~= nil
			answer.cost = (each or crafted and weights.buy_crafted or weights.buy_spare or 0) * left
			if kept.reserve == nil then kept.reserve = EFFORT.Reserve() end
			if not kept.costs[answer.cost] then
				-- Rebuild when the player's gold crosses this. MoneyEdges needs the whole list each time.
				kept.costs[answer.cost] = true
				local edges = Shy.MoneyEdges("ShyQuest auction", EFFORT.Gold)
				for cost in pairs(kept.costs) do edges[#edges + 1] = cost + kept.reserve end
			end
		end
	end
	local why, short, owed = answer.why, nil, nil
	if not why and answer.cost then
		local spare = Shy.Money() - kept.reserve
		if answer.cost > spare then why, short, owed = "short", answer.priced and answer.cost - spare or nil, kept.reserve end
	end
	local now = why or true
	if kept.was[key] ~= now then
		if kept.was[key] == nil then kept.known = kept.known + 1 end
		kept.was[key] = now
		-- Changes during a build are added to R.buys when it's done (keep.Publish).
		if making == R.built then R.buys = R.buys + 1 else EFFORT.owed = (EFFORT.owed or 0) + 1 end
	end
	if why then return false, why, short, owed end
	return true, answer.left
end
-- Copper set aside for the class trainer.
function EFFORT.Reserve()
	local train = ns.Train
	return train and train.Reserve and train.Reserve() or 0
end
-- Rebuilds the route if that amount has changed since it was used.
function R.Owing()
	local reserve = EFFORT.bought.reserve
	if reserve ~= nil and EFFORT.Reserve() ~= reserve then ns.Refresh(nil, "trainer") end
end
function EFFORT.Gold() ns.Refresh(nil, "gold") end

-- The guide's next steps, the live one first, for measuring the walk through them. Each has index, north, west,
-- lists and whose (from Work, if that's all it needs), and carried (it ends in a flight or hearth, so the way to the
-- next one isn't walked). Also has `of`, the first step with an open action by kind .. quest ("goal933"), and `all`,
-- every step with it. Made when first needed and reset on every build.
local ahead
-- Adds one step to it. A build spread over frames calls this itself (keep.Walked).
function keep.AheadStep(into, view)
	local step = { index = view.step.index }
	if view.continent == W.continent then step.north, step.west = view.north, view.west end
	local lists, whose, tied = Work(view)
	if lists and #lists > 0 and not tied then step.lists, step.whose = lists, whose end
	for _, line in ipairs(view.lines) do
		if (line.command == "fly" or line.command == "hs") and not line.done then step.carried = true end
	end
	into[#into + 1] = step
	for _, action in ipairs(view.actions) do
		local key = action.kind .. action.id
		if not action.done then
			into.of[key] = into.of[key] or #into
			into.all[key] = into.all[key] or {}
			table.insert(into.all[key], #into)
		end
	end
end
local function Ahead()
	if not ahead then
		local into = { of = {}, all = {} }
		for _, view in ipairs(G.Upcoming(FORWARD.steps, false)) do keep.AheadStep(into, view) end
		ahead = into
	end
	return ahead
end

-- Yards from the player through those steps in order. Work that can be done in many places uses the one that adds the
-- least. `first` is a stop to visit before them, and `without` the index of the step that gets done there.
local function Through(lead, first, without)
	local steps = Ahead()
	local total, north, west = 0, W.north, W.west
	local carried = false        -- the last step ended in a flight or hearth
	if first then
		total = W.Between(north, west, first.north, first.west)
		north, west = first.north, first.west
	end
	for i, step in ipairs(steps) do
		local n, w = step.north, step.west
		if i == without then
			n = nil
		elseif i == 1 then
			n, w = lead.north, lead.west
		elseif step.lists then
			-- The next step that has a place.
			local on
			for later = i + 1, #steps do
				if later ~= without and steps[later].north then
					on = steps[later]
					break
				end
			end
			local least
			for _, places in ipairs(step.lists) do
				local list = Spots(places)
				for p = 1, #list, 2 do
					local yards = (carried and 0 or W.Between(north, west, list[p], list[p + 1]))
						+ (on and W.Between(list[p], list[p + 1], on.north, on.west) or 0)
					if not least or yards < least then least, n, w = yards, list[p], list[p + 1] end
				end
			end
		end
		if n then
			if not carried then total = total + W.Between(north, west, n, w) end
			north, west, carried = n, w, false
		end
		if i ~= without and step.carried then carried = true end
	end
	return total
end

-- True when doing a stop now, instead of at the guide's step for it (`at`), saves enough walking.
local function Shorter(stop, lead, at, hold)
	if at < 2 or Ahead()[1].index ~= lead.view.step.index then return false end
	return Through(lead) - Through(lead, stop, at) >= FORWARD.gain / hold
end

-- The first of those steps that a visit to a stop would finish: it's for the same quest, and all of its work can be
-- done within FORWARD.camp of the stop. Returns its index, or nil.
local function Camped(stop)
	local steps = Ahead()
	for _, at in ipairs(steps.all["goal" .. stop.actions[1].id] or {}) do
		local step, fits = steps[at], true
		if not step.lists then
			fits = step.north ~= nil and W.Between(stop.north, stop.west, step.north, step.west) <= FORWARD.camp
		else
			local near = {}              -- by line: true if it can be done near the stop
			for i, places in ipairs(step.lists) do
				local task = step.whose[i] or 0
				near[task] = near[task] or false
				local list = Spots(places)
				for p = 1, near[task] and 0 or #list, 2 do
					if W.Between(stop.north, stop.west, list[p], list[p + 1]) <= FORWARD.camp then near[task] = true end
				end
			end
			for _, found in pairs(near) do fits = fits and found end
		end
		if fits then return at end
	end
end

-- The steps looked at above, by index, for G.ComesBack to skip.
local function Reckoned()
	local seen = {}
	for _, step in ipairs(Ahead()) do seen[step.index] = true end
	return seen
end

-- True if a stop goes before the guide's first step (`lead`). The second value can be "clock", "failed" or "class", for
-- the reason. `grind` means the step only needs XP. In short:
--   always  timed quests, and a failed quest the step needs
--   turn-in  when it's near, or hardly off the way
--   goal     only one the guide needs soon, in passing or when it saves walking
--   pickup   only class quests on the way
--   grind    any of the three within RULES.grindReach, instead of the grind
-- With guide.nearby off, only the first line and a turn-in before a grind apply.
-- RULES.stay makes one that detoured last time easier to keep.
local function Detour(stop, lead, grind)
	stop, lead = Entered(stop), Entered(lead)
	if stop.steep then return false end
	local strict = T.db.guide.nearby == false
	if grind and not strict and stop.kind == "pickup" and stop.actions[1].held then return true end   -- in the bags already
	if not stop.yards or not stop.north then return false end
	if stop.clock then return true, "clock" end
	for _, action in ipairs(stop.actions) do
		for _, asked in ipairs(action.failed and lead.view.actions or {}) do
			if asked.id == action.id and not asked.done then return true, "failed" end
		end
	end
	if strict and not (grind and stop.kind == "turnin") then return false end
	-- With quests to accept close by, work on another quest waits, since a new one may need the same creatures. Quick
	-- things still go in passing.
	if stop.kind == "goal" and not grind and lead.yards and lead.yards <= RULES.onTheWay then
		local takes, works = false, false
		for _, line in ipairs(lead.view.lines) do
			if line.can and not line.done then
				if line.command == "accept" then takes = true end
				if line.command == "complete" or line.command == "collect" then works = true end
			end
		end
		if takes and not works then
			local id, seconds = stop.actions[1].id, 0
			for index in ipairs(L.Goals(id)) do seconds = seconds + R.Effort(id, index) end
			if seconds > 2 * EFFORT.handle then return false end
		end
	end
	-- An objective that detoured stays first while the player is there, as long as the guide still needs it soon. No
	-- other takes over while the player is working on the guide's step.
	if stop.kind == "goal" and not grind then
		if detoured["goal" .. stop.actions[1].id] then
			if (stop.among or stop.yards <= RULES.atWork) and Ahead().of["goal" .. stop.actions[1].id] then return true end
		elseif ledStep == lead.view.step.index and (lead.among or (lead.yards and lead.yards <= RULES.atWork)) and AtWork(lead) then
			return false
		end
	end
	local hold = detoured[stop.kind .. stop.actions[1].id] and RULES.stay or 1
	if stop.kind == "pickup" and not strict then
		local own = false
		for _, action in ipairs(stop.actions) do own = own or action.own == true end
		if own then
			if stop.yards <= RULES.ownReach * hold then return true, "class" end
			if lead.yards and lead.north and stop.yards <= lead.yards * hold
				and stop.yards + W.Between(stop.north, stop.west, lead.north, lead.west) - lead.yards <= RULES.onTheWay * hold then
				return true, "class"
			end
		end
	end
	if grind and not strict then
		if stop.kind == "pickup" then
			if not WorthTaking(stop) then return false end
		elseif stop.kind ~= "turnin" and stop.kind ~= "goal" then
			return false
		end
		return stop.yards <= RULES.grindReach * hold
	end
	local placed = lead.yards ~= nil and lead.north ~= nil
	local apart = placed and W.Between(stop.north, stop.west, lead.north, lead.west) or nil
	local extra = placed and stop.yards + apart - lead.yards or nil
	local reach
	-- soon: index of the guide's step for this objective, among its next few.
	-- sooner: doing it first makes the walk through those steps shorter (Shorter).
	local soon, sooner
	if stop.kind == "turnin" then
		reach = (grind or placed) and RULES.handInReach or RULES.handInNear
	elseif stop.kind == "goal" then
		reach = RULES.workReach
		local begun = detoured["goal" .. stop.actions[1].id]
		-- fair: it's worth checking `sooner`. It has to be nearer than the guide's step and not far off the way, but
		-- once begun only near.
		local fair = placed and stop.yards <= FORWARD.reach * hold and (begun or (stop.yards <= lead.yards and extra <= lead.yards * FORWARD.aside))
		-- Ahead() is slow, so only ask when it can matter.
		if fair or stop.yards <= reach * hold then soon = Ahead().of["goal" .. stop.actions[1].id] end
		if not soon then return false end
		if placed and not grind then
			-- The step it would finish. Once begun, any step for that quest is enough.
			local at = fair and not TooHigh(stop) and (Camped(stop) or (begun and soon)) or nil
			sooner = at ~= nil and Shorter(stop, lead, at, hold)
				and (begun or not G.ComesBack(stop.north, stop.west, RULES.onTheWay, FORWARD.back, Reckoned()))
		end
	else
		return false
	end
	if stop.yards > reach * hold then return sooner == true end
	if grind or not placed then return true end
	if stop.kind == "goal" then
		-- behind: the guide's step is nearer, and the objective is close to it, so do that one after.
		local behind = lead.yards * hold < stop.yards and apart <= reach
		return sooner or (not behind and extra <= RULES.inPassing * hold)
	elseif stop.kind == "turnin" and lead.yards <= RULES.atWork and lead.yards * hold < stop.yards then
		-- With the guide's step right here, a turn-in that has a guide step later waits for it.
		local guides = true
		for _, action in ipairs(stop.actions) do
			if action.kind == "turnin" and not G.HandsIn(action.id) then guides = false end
		end
		if guides then return false end
	end
	if extra <= RULES.onTheWay * hold then return true end
	if stop.yards > lead.yards * hold then return false end
	-- If it more than doubles the walk to the guide's step, only a turn-in without a guide step goes first.
	if stop.kind == "turnin" and extra > lead.yards * hold then
		for _, action in ipairs(stop.actions) do
			if action.kind == "turnin" and not G.HandsIn(action.id) then return true end
		end
		return false
	end
	return true
end

local wasHere = {}           -- step indexes for which Here was true last time

-- True when an "along the way" step should lead: the player is right there, or it's nearer than the main step and
-- hardly off the way. Such stops get stop.here for the card.
local function Here(stop, lead)
	if not stop.side or not stop.yards or not stop.north or T.db.guide.nearby == false then return false end
	local hold = wasHere[stop.view.step.index] and RULES.stay or 1
	if not lead or not lead.yards or not lead.north then return stop.yards <= RULES.workReach * hold end
	if stop.yards > lead.yards * hold then return false end
	if stop.yards <= RULES.workReach * hold then return true end
	local extra = stop.yards + W.Between(stop.north, stop.west, lead.north, lead.west) - lead.yards
	return extra <= RULES.onTheWay * hold
end

-- Puts those steps first, nearest first. The others keep their order.
local function HereFirst(guided)
	local lead = guided[1]
	local first, rest, now = {}, {}, {}
	for i, stop in ipairs(guided) do
		if i > 1 and not lead.taken and Here(stop, lead) then
			stop.here = true
			now[stop.view.step.index] = true
			first[#first + 1] = stop
		else
			rest[#rest + 1] = stop
		end
	end
	wasHere = now
	table.sort(first, function(a, b) return a.yards < b.yards end)
	for _, stop in ipairs(rest) do first[#first + 1] = stop end
	return first
end

-- With only the guide's stops shown, removes pickups the guide doesn't use. Failed quests, quest items in the bags and
-- class quests stay.
local function WithoutExtras(stops)
	local kept = {}
	for _, stop in ipairs(stops) do
		for i = #stop.actions, 1, -1 do
			local action = stop.actions[i]
			if action.kind == "pickup" and not action.failed and not action.held and not action.own then table.remove(stop.actions, i) end
		end
		if #stop.actions > 0 then
			stop.kind = stop.actions[1].kind
			for _, action in ipairs(stop.actions) do
				if action.kind == "turnin" then stop.kind = "turnin" end
			end
			kept[#kept + 1] = stop
		end
	end
	return kept
end

-- True when the player chose to do this zone's other quests too (asked by Notice.lua).
function R.Extras(map)
	return ns.char.zones[map or W.map or 0] == true
end

-- Quests in the log that the guide doesn't use, except complete ones, ones the player kept, and those of a zone the
-- player chose to quest in.
function R.Strays()
	local list = {}
	if not ns.Following() or not G.current or G.finished then return list end
	local chosen = {}
	for map, on in pairs(ns.char.zones) do
		if on then chosen[W.MapName(map) or ""] = true end
	end
	for _, entry in ipairs(L.order) do
		if not entry.complete and not ns.char.kept[entry.id] and not chosen[entry.header or ""] and not G.Uses(entry.id)
			and C_QuestLog.CanAbandonQuest(entry.id) then
			list[#list + 1] = entry
		end
	end
	return list
end

-- True when the route currently has a pickup for this quest.
function R.Takes(id)
	for _, list in ipairs({ R.stops, R.offered }) do
		for _, stop in ipairs(list) do
			for _, action in ipairs(stop.view and stop.view.actions or stop.actions) do
				if action.kind == "pickup" and action.id == id then return true end
			end
		end
	end
	return false
end

-- Journeys
-- When the quickest way to a stop uses a ride (flight, boat, zeppelin, airship, tram or portal), that ride becomes a
-- stop of kind "fly" before it. The way comes from Shy.Way.Journey, which the arrow and maps show too. This covers the
-- way to the first stop or the guide's step. Rides between guide steps are left to the guide.
local FLIGHT = {
	walkSpeed = 7,  -- yards a second on foot, for when no journey is known
	masterReach = 150,  -- yards from a flight point to its flight master, at most
}

local points, pointsFor, pointsFrom   -- Points' result, and the faction and stop list it's from

-- The flight points the player's faction can use.
local function Points()
	local side, stops = L.Side(), Shy.Way.Stops()
	if pointsFor ~= side or pointsFrom ~= stops then
		points, pointsFor, pointsFrom = {}, side, stops
		for _, stop in ipairs(stops) do
			if stop.by == "flight" and (side == "" or stop.whose == "" or stop.whose:find(side, 1, true)) then
				points[#points + 1] = { name = stop.name, town = stop.name:match("^[^,]+"), key = stop.name:upper(),
					continent = stop.world, north = stop.north, west = stop.west, node = stop.node }
			end
		end
	end
	return points
end

-- The flight master at a flight point, as { npc, map, x, y }, or nil.
local function Master(point)
	if point.master == nil then
		point.master = false
		local least
		for _, id in ipairs(D.Town("flight")) do
			local npc = D.Npc(id)
			for _, place in ipairs(npc and L.Friendly(npc) and npc.places or {}) do
				for i = 1, #place.points, 2 do
					local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
					local yards = continent == point.continent and W.Between(point.north, point.west, north, west)
					if yards and yards <= FLIGHT.masterReach and (not least or yards < least) then
						least = yards
						point.master = { npc = npc, map = place.map, x = place.points[i], y = place.points[i + 1] }
					end
				end
			end
		end
	end
	return point.master or nil
end
R.FlightPoints, R.FlightMaster = Points, Master

-- Seconds from one place to another by the quickest way, or the walk if that isn't known yet. Also returns:
--   final    the journey is known, so it isn't the walk instead
--   settled  nothing more is being worked out, so asking again gives the same
--   paused   ShyWay ran out of time and only goes on when asked again. Don't cache this answer
function R.Travel(continent, north, west, toNorth, toWest, done)
	local journey, state, paused = Shy.Way.Journey(Shy.Way.Place(continent, north, west), Shy.Way.Place(continent, toNorth, toWest),
		done and { done = done } or nil)
	paused = state == "working" and paused == true
	if paused then R.Paused() end
	if journey then return journey.seconds, state == nil, state ~= "working", paused end
	return Shy.Way.Paced(W.Walked(continent, north, west, toNorth, toWest) / FLIGHT.walkSpeed), false, state ~= "working", paused
end
-- Updates the errands soon, which asks for a paused journey again.
function R.Paused()
	if ns.RefreshErrands then ns.RefreshErrands() end
end

-- Card text for each kind of ride: where it's boarded, the heading, and the hover's heading. "airboat" is the Skyborne
-- airship.
local RIDE = {
	places = { boat = "Dock", zeppelin = "Zeppelin tower", airboat = "Airship landing", tram = "Deeprun Tram", portal = "Portal" },
	headings = { boat = "SAIL THERE", zeppelin = "FLY THERE", airboat = "FLY THERE", tram = "RIDE THERE", portal = "STEP THROUGH" },
	strips = { boat = "Sail there", zeppelin = "Fly there", airboat = "Fly there", tram = "Ride there", portal = "Step through" },
}
local journeys = {}          -- the journey to each stop on the last route, by Key

-- A ride's name ("Boat") and its mark in Marks.lua ("sail", or nil if it has none).
local function RideLook(by)
	local look = Shy.Way.RIDES[by]
	return look and look.word or "Boat", look and look.sign ~= "flight" and look.sign or nil
end

-- What to call a stop on a journey: a flight point's town, or the map a portal is on.
local function Town(stop)
	if stop.by == "flight" then return (stop.name or ""):match("^[^,]+") end
	if stop.by == "portal" and stop.map then return W.MapName(stop.map) end
	return stop.name
end

local function PointOf(stop)
	for _, point in ipairs(Points()) do
		if point.node == stop.node then return point end
	end
end

-- Gives a stop the position of a ShyWay place.
local function Spot(stop, place)
	stop.continent, stop.north, stop.west = place.world, place.north, place.west
	if place.map then stop.map, stop.x, stop.y = place.map, math.floor(place.x * UNITS + 0.5), math.floor(place.y * UNITS + 0.5) end
	return stop
end

-- The "fly" stop for one ride of a journey (leg), placed where it's boarded. Its fields:
--   aloft  seconds it takes, with the wait for anything but a flight
--   timed  true when those are measured from an earlier ride
--   land   where it lands
--   ferry  the kind of ride, for anything but a flight
local function RideStop(leg)
	local from, to = leg.from, leg.to
	local stop = Spot({ kind = "fly", actions = {}, fly = Town(to), from = Town(from), timed = leg.sure }, from)
	stop.land = Spot({ town = Town(to) }, to)
	if leg.by == "flight" then
		local point = PointOf(from)
		local master = point and Master(point)
		stop.who, stop.thing = master and master.npc.name, master and master.npc
		stop.leg, stop.aloft = "flight" .. from.node .. ">" .. to.node, leg.aboard
		if master then Place(stop, master.map, master.x, master.y) end
	else
		local every = leg.every and math.max(1, math.floor(leg.every / 60 + 0.5)) or nil
		stop.ferry, stop.leg, stop.crossing, stop.aloft = leg.by, "ferry" .. leg.ride, leg.ride, leg.seconds
		-- The height matters: Stormwind's tram is below a road.
		stop.up = from.up
		stop.heading, stop.strip, stop.mark = RIDE.headings[leg.by], RIDE.strips[leg.by], select(2, RideLook(leg.by))
		stop.note = every and ("Leaves about every %d min"):format(every) or nil
	end
	stop.yards = stop.continent == W.continent and W.WalkTo(stop.north, stop.west) or nil
	return stop
end

-- The banner's text while a journey is being found: "Timing the walk to Ironforge". `best` adds the quickest so far:
-- "Timing the walk from Thelsamar  ·  so far 21 min".
function R.Doing(journey, best)
	local doing = journey and journey.doing
	local from, to = doing and doing.from, doing and doing.to
	local said
	if from and from.by then said = "Timing the walk from " .. Town(from)
	elseif to and to.by then said = "Timing the walk to " .. Town(to)
	elseif doing then said = "Timing the walk there"
	else said = "Finding the quickest way" end
	local seconds = best and journey and journey.seconds
	if not seconds then return said end
	return ("%s  \194\183  so far %d min"):format(said, math.max(1, math.floor(seconds / 60 + 0.5)))
end

-- Identifies a stop from one route to the next, for its journey.
local function Key(stop)
	local first = stop.actions and stop.actions[1]
	return stop.kind .. ":" .. tostring((stop.way and stop.way.id) or (first and first.id) or (stop.view and stop.view.step and stop.view.step.index)
		or (stop.zone and stop.zone.name) or "")
end

R.ERRAND_FLY = 800   -- yards in a straight line: a leading errand farther than this gets a journey
R.journeyKept = {}   -- by Key: a found journey, and where it was from and to (WithJourneys)
R.finds = {}         -- by Key: when we started looking for a journey that isn't found yet
R.journeysOpen = nil -- true while the last route still waits for a journey. ShyQuest.lua then builds it again
R.JOURNEY_SLACK = 100 -- yards farther from the stop than when its journey was found, before it's found again
R.JUMP = 60          -- yards between two updates that mean a teleport
R.JOURNEY_PAUSES = 20  -- times a paused journey is asked for again in one build, at most
R.FIND_MOST = 60     -- seconds to look for a journey before giving up for now

-- Where a journey boards its first ride, or nil if that's on another continent or it walks all the way.
local function Boards(journey, world)
	for i = 1, journey and journey.n or 0 do
		local leg = journey[i]
		if leg.by ~= "walk" then
			return leg.from and leg.from.world == world and leg.from.north and leg.from or nil
		end
	end
end

-- Called with the player's position on every update (ShyQuest.lua). After a ride or a teleport, the kept journeys start
-- from the wrong place, so they're cleared.
function R.Moved(carried, north, west)
	local wasNorth, wasWest = R.movedNorth, R.movedWest
	R.movedNorth, R.movedWest = north, west
	local jumped = north and wasNorth and (north - wasNorth) ^ 2 + (west - wasWest) ^ 2 > R.JUMP * R.JUMP
	if (carried or jumped) and next(R.journeyKept) then
		wipe(R.journeyKept)
		keep.wiped = keep.wiped + 1
	end
end
-- Returns the route with its rides added. `s` holds the progress. With `over`, it returns nil until done.
--   s.on       still adding rides. Stops after the first stop or the guide's step
--   s.last     the previous stop's kind
--   s.origin   Ident of the stop the next journey starts from, or nil for the player's position
--   s.carried  that stop is a hearthstone, so the start is where it lands
--   s.picks    how many of the stops the player added are still ahead. Each of those gets its rides
local function WithJourneys(route, s, over)
	s = s or {}
	if not s.out then
		R.journeysOpen = nil
		if not W.Known() or UnitOnTaxi("player") or Shy.Way.Held() then
			journeys = {}
			for _, stop in ipairs(route) do stop.finding, stop.doing = nil, nil end
			return route
		end
		s.guided = false
		for _, stop in ipairs(route) do
			if stop.kind == "guide" and not stop.side then s.guided = true end
		end
		s.out, s.now = {}, {}
		s.picks = 0
		for _, stop in ipairs(route) do
			if stop.picked then s.picks = s.picks + 1 end
		end
		s.here = Shy.Way.Place(W.continent, W.north, W.west)
		s.on, s.at = true, 0
		if over and #route > 0 and over() then return nil end
	end
	local guided, out, now = s.guided, s.out, s.now
	local picks, here, on, last, origin, carried = s.picks, s.here, s.on, s.last, s.origin, s.carried
	local didWork = false
	while s.at < #route do
		s.at = s.at + 1
		local stop = route[s.at]
		-- No journey to a suggested zone, a second guide step in a row, or an errand, unless the errand is first and
		-- far away.
		local leadingErrand = stop.kind == "errand" and #out == 0 and stop.north
			and W.Between(W.north, W.west, stop.north, stop.west) > R.ERRAND_FLY
		-- For the arrow and banner: finding is true while the journey isn't known, and doing is the text for it.
		stop.finding, stop.doing, stop.noWay = nil, nil, nil
		if on and stop.north and (stop.kind ~= "zone" or stop.chosen) and (stop.kind ~= "errand" or leadingErrand)
			and not (stop.kind == "guide" and last == "guide") then
			local from = debugprofilestop()
			local level, up = W.Prefer(stop)
			local key = Key(stop)
			local fromN, fromW = here.north or W.north, here.west or W.west
			local kept = R.journeyKept[key]
			local journey, state
			-- A kept journey is used again only when the route is rebuilt because the player walked (R.held). Walking
			-- along it brings them nearer to the stop and to the first ride. If either got farther away, they went
			-- another way, so find it again.
			local away = W.Between(fromN, fromW, stop.north, stop.west)
			local board = kept and kept.board
			local strayed = board and W.Between(fromN, fromW, board.north, board.west) > kept.boarding + R.JOURNEY_SLACK
			if R.held and kept and kept.toN == stop.north and kept.toW == stop.west and kept.level == level and kept.up == up
				and kept.origin == origin and away <= (kept.away or 0) + R.JOURNEY_SLACK and not strayed then
				journey = kept.journey
			else
				if didWork and over and over() then
					s.at = s.at - 1
					s.picks, s.here, s.on, s.last, s.origin, s.carried = picks, here, on, last, origin, carried
					return nil
				end
				didWork = true
				local to = Shy.Way.Place(stop.continent, stop.north, stop.west, { level = level, up = up })
				local asked = { lead = journeys[key], done = ns.JourneyKnown }
				local paused
				journey, state, paused = Shy.Way.Journey(here, to, asked)
				-- A paused journey only goes on when asked again. One that waits for ground data calls `done` later.
				local again = 0
				while state == "working" and paused and again < R.JOURNEY_PAUSES do
					if over and over() then
						s.at = s.at - 1
						s.picks, s.here, s.on, s.last, s.origin, s.carried = picks, here, on, last, origin, carried
						return nil
					end
					again = again + 1
					journey, state, paused = Shy.Way.Journey(here, to, asked)
				end
				-- While "working", `journey` is only the best so far. Don't show it: use the last known one, or none.
				-- After R.FIND_MOST seconds, stop saying we're looking and lead straight to the stop.
				R.finds[key] = state == "working" and (R.finds[key] or GetTime()) or nil
				if state == "working" and GetTime() - R.finds[key] > R.FIND_MOST then
					R.journeyKept[key] = nil
					journey = journeys[key]
				elseif state == "working" then
					R.journeyKept[key], R.journeysOpen = nil, true
					-- Only say so when there's no earlier journey to show.
					if not journeys[key] then
						stop.finding, stop.doing = true, R.Doing(journey)
						stop.findingSince = R.finds[key]
					end
					journey = journeys[key]
				else
					board = Boards(journey, here.world)
					R.journeyKept[key] = { journey = journey, toN = stop.north, toW = stop.west, level = level, up = up,
						fromN = fromN, fromW = fromW, away = away, origin = origin, carried = carried, board = board,
						boarding = board and W.Between(fromN, fromW, board.north, board.west) }
				end
			end
			-- While Hearth.lua still compares the hearthstone with this way, wait, so a flight doesn't show for a moment
			-- before it.
			if #out == 0 and not journeys[key] and ns.Hearth and ns.Hearth.Weighing and ns.Hearth.Weighing(stop) then
				journey, state, R.journeysOpen = nil, "working", true
				stop.finding, stop.doing = true, "Checking your hearthstone"
				stop.findingSince = R.finds[key] or GetTime()
			end
			if state ~= "working" then R.finds[key] = nil end
			-- No way there on this continent: the likely reason, for NoPath.lua.
			if not journey and state ~= "working" and here.world == stop.continent then
				stop.noWay = Shy.Way.NoWay(here.world, here.north, here.west, stop.north, stop.west)
			end
			Shy.Clock("route: journeys"):Lap(debugprofilestop() - from)
			if journey then
				now[key] = state ~= "working" and journey or journeys[key]
				for i = 1, journey.n do
					if journey[i].by ~= "walk" then
						local ride = RideStop(journey[i])
						-- For a route added by the player or another addon, the heading names who added it.
						if stop.kind == "way" or stop.picked then
							local whose = stop.owner and stop.way and stop.way.caption or "YOUR ROUTE"
							ride.heading = whose .. "  \194\183  " .. (ride.heading or "FLY THERE")
						end
						ride.color = stop.color
						-- The stop it's for, so R.RefitErrands can keep them together.
						ride.toward = R.Ident(stop)
						ride.finding, ride.findingSince, ride.doing = stop.finding, stop.findingSince, stop.doing
						out[#out + 1] = ride
					end
				end
			end
		end
		out[#out + 1] = stop
		if stop.north then
			here, origin, carried = Shy.Way.Place(stop.continent, stop.north, stop.west), R.Ident(stop), nil
		elseif stop.away and stop.lands then
			-- A hearthstone: go on from where it lands.
			here, origin, carried = Shy.Way.Place(stop.lands.continent, stop.lands.north, stop.lands.west), R.Ident(stop), true
		end
		last = stop.kind
		-- No more rides after the guide's step, or after the first stop when there's no guide.
		if stop.picked then picks = picks - 1 end
		if stop.kind ~= "errand" and stop.kind ~= "way" and not (stop.picked and picks > 0) and ((stop.kind == "guide" and not stop.side) or not guided or (stop.kind == "zone" and not stop.chosen)) then
			on = false
		end
		s.picks, s.here, s.on, s.last, s.origin, s.carried = picks, here, on, last, origin, carried
		if over and s.at < #route and over() then return nil end
	end
	journeys = now
	return out
end

-- Asks again for an unfinished journey in a second. ShyWay only calls back for walks it had room to work on, so without
-- this a stop could say "finding" until the player moves.
function R.Recheck()
	if R.rechecking then return end
	R.rechecking = true
	C_Timer.After(1, function()
		R.rechecking = nil
		if ns.JourneyKnown then ns.JourneyKnown() end
	end)
end

-- Known flight points used to be saved here. They're moved to ShyWay once, or kept until it's switched on.
Shy:On("SHY_LOGIN", function()
	if Shy.Way.missing or not (ns.char and ns.char.flights) then return end
	for _, point in ipairs(Points()) do
		if point.node and ns.char.flights[point.key] then Shy.Way.Learn(point.node, true) end
	end
	ns.char.flights = nil
end)

-- Errands
-- Stops that aren't quests, like a trainer or vendor. An errand never blocks the guide and can't be singled out.
--
-- R.AddErrand(id, find, name, reads)
--   find   find(lead, route) runs on every build and returns a stop (below) or nil. `lead` is the stop that would be
--          first otherwise, `route` this build's stops without errands
--   name   what it's called in the menu to turn it back on ("Class trainer"). Without one it can't be turned off
--   reads  { bags = false } if `find` doesn't look in the bags, so a bag change needn't call it again
--
-- The stop's fields. When it goes:
--   first    worth doing now (see R.Passing). It's listed first among the errands, but doesn't lead the route
--   route    part of the way, so with `first` it leads as if the player took it. For a hearthstone, inn or flight path
--            that replaces a guide step, and for things the first stop needs
--   yours    the player chose it in another menu. Leads as if taken
--   waits    never goes before this build's first stop, even if taken
--   away     it takes the player somewhere else (the hearthstone), so it goes last of those that lead
--   lands    where `away` ends: { continent, north, west }
--   urgent   leads the whole route, for when nothing else can be done (Death.lua)
-- Where it is:
--   map, x, y   its position, if it has one
--   deed        without a position, what to do on the spot: { text, picture (a Shy.Art name) }
--   thing, who  the NPC
--   with        other NPCs to talk to in the same place
-- How it looks:
--   title, caption, strip  the row, the card's heading when it leads, and the hover's heading
--   lines, rows()          text under it when it leads. `rows` returns Card.lua entries, and is used instead of `lines`
--   mark                   the NPC's sign (Marks.lua SIGN)
--   tone                   a kind from Marks.lua KIND to use instead
--   among, found           that kind, and the text, while the player is where it's done
--   tip(tip), menu(root), click()  extra tooltip lines, extra menu entries, and a row click other than showing the way
local ERRAND_NEAR = 120      -- yards: an errand this near is done now
local errands, errandIds, errandNames = {}, {}, {}
local ranFirst = {}          -- errand ids that were worth doing now last time
local errandsFound = false   -- the last build had an errand

keep.bagless, keep.answers = {}, {}   -- by id: true if it doesn't read the bags, and the last stop it found or false
keep.askedAt = { continent = {}, north = {}, west = {} }   -- by id: where the player was then
keep.STILL = 2   -- yards that count as not having moved
-- Notes where an errand's answer is from: the player's position, or where the build started.
function keep.Asked(id, continent, north, west)
	local at = keep.askedAt
	if continent == nil then continent, north, west = W.continent, W.north, W.west end
	at.continent[id], at.north[id], at.west[id] = continent, north, west
end
-- A build holds its answers in E.answers until it's done, so R.RefitErrands can still use the old ones meanwhile.
-- keep.FORGET marks an answer to remove.
keep.FORGET = {}
function keep.TakeAnswers(E)
	local staged = E and E.answers
	if not staged then return end
	for id, stop in pairs(staged) do
		if stop == keep.FORGET then
			keep.answers[id] = nil
		else
			keep.answers[id] = stop
			keep.Asked(id, E.continent, E.north, E.west)
		end
	end
	E.answers = nil
end
-- True if the player hasn't moved since.
function keep.Still(id)
	local at = keep.askedAt
	local north = at.north[id]
	return north ~= nil and W.north ~= nil and at.continent[id] == W.continent
		and W.Between(W.north, W.west, north, at.west[id]) <= keep.STILL
end
function R.AddErrand(id, find, name, reads)
	if not errands[id] then errandIds[#errandIds + 1] = id end
	errands[id], errandNames[id] = find, name
	keep.bagless[id] = reads ~= nil and reads.bags == false or nil
	keep.answers[id] = nil
end

-- True for an errand the player turned off from its menu. Saved per character.
function R.Hushed(id)
	local hushed = ns.char and ns.char.hushed
	return hushed ~= nil and hushed[id] == true
end

function R.CanHush(id)
	return id ~= nil and errandNames[id] ~= nil
end

function R.ErrandName(id)
	return errandNames[id]
end

function R.Hush(id, hushed)
	if not ns.char or not errandNames[id] then return end
	ns.char.hushed = ns.char.hushed or {}
	ns.char.hushed[id] = hushed and true or nil
	ns.Refresh()
end

-- Errands that are kept even without leveling help (ns.Levelling).
local ALWAYS = { death = true, bank = true, mailbox = true }

-- Menu checkboxes to turn those errands back on.
ns.CardSwitch("off", function(root)
	local levelling = ns.Levelling()
	for _, id in ipairs(errandIds) do
		if R.Hushed(id) and errandNames[id] and (levelling or ALWAYS[id]) then
			root:CreateCheckbox(errandNames[id], function() return not R.Hushed(id) end, function() R.Hush(id, not R.Hushed(id)) end)
		end
	end
end, true)

-- Whether entering or leaving combat can change the route. Only errands depend on it.
function R.FightMatters()
	return errandsFound
end

-- The usual creature level around a place, if that's dangerous for the player (Shy.Way.Danger: 10 or more levels
-- higher). nil if it isn't, if it's unknown, or if it's at least as bad where the player is. An errand there is never
-- suggested and its row is dimmed.
function R.Risky(continent, north, west)
	if not north then return nil end
	local level, danger = Shy.Way.Danger(continent, north, west)
	if not danger then return nil end
	if continent == W.continent and W.north then
		local here = Shy.Way.Danger(continent, W.north, W.west)
		if here and here >= level then return nil end
	end
	return level
end

-- The way soon
-- An errand off the way can wait if the guide is about to pass closer to it. So the walk it adds now is compared with
-- the least it adds between two of the guide's next places.
local WAIT = {
	soon = 1500,  -- yards of the guide's way to look at
	steps = 12,  -- places of it to look at, at most
	nearer = 2 / 3,  -- wait if it adds no more than this share later
	again = 30,  -- seconds the list of places is kept
}
local soon = {}

-- The guide's next places (G.Places), or nil without a guide.
local function Soon()
	local main = G.active and G.active[1]
	local key = main and (tostring(G.current) .. ":" .. main.step.index) or nil
	if not key then return nil end
	if soon.key ~= key or GetTime() - soon.at > WAIT.again then soon = { key = key, at = GetTime(), places = G.Places(WAIT.steps) } end
	return soon.places
end

-- The fewest yards a place adds anywhere on that way, in straight lines, or nil. It stops at a flight or hearth. With
-- `strong` it also stops at the first fight: use it for errands that make the player stronger.
local function Least(continent, north, west, strong)
	local least
	local places, walked = Soon() or {}, 0
	for i = 1, #places - 1 do
		local from, to = places[i], places[i + 1]
		if (strong and #from.tasks > 0) or from.carried or from.continent ~= continent or to.continent ~= continent then break end
		local leg = W.Between(from.north, from.west, to.north, to.west)
		if walked > WAIT.soon or leg > WAIT.soon then break end
		local extra = W.Between(from.north, from.west, north, west) + W.Between(north, west, to.north, to.west) - leg
		if not least or extra < least then least = extra end
		walked = walked + leg
	end
	return least
end

-- Where the player walks next to reach the first stop: its first ride, or the stop itself. Returns continent, north,
-- west, and whether that's certain (its journey is known). nil if the stop isn't on this continent or a hearthstone
-- leads there.
local function WalkTarget(lead)
	if not (lead and lead.north and lead.continent == W.continent) then return nil end
	-- The same condition as in WithJourneys.
	local ridden = not Shy.Way.missing and (lead.kind ~= "zone" or lead.chosen)
		and (lead.kind ~= "errand" or W.Between(W.north, W.west, lead.north, lead.west) > R.ERRAND_FLY)
	if not ridden then return lead.continent, lead.north, lead.west, true end
	local kept = R.journeyKept[Key(lead)]
	if not (kept and kept.toN == lead.north and kept.toW == lead.west) then return lead.continent, lead.north, lead.west, false end
	if kept.carried then return nil end
	local journey = kept.journey
	for i = 1, journey and journey.n or 0 do
		local leg = journey[i]
		if leg.by ~= "walk" then
			local from = leg.from
			if from.world ~= W.continent or not from.north then return lead.continent, lead.north, lead.west, false end
			return from.world, from.north, from.west, true
		end
	end
	return lead.continent, lead.north, lead.west, true
end

-- R.Passing's last certain answer for each errand, and the positions it was for. While a distance is only an estimate,
-- that answer is given again.
local passed = {}

-- True when an errand's place is worth going to now, and the yards to it. That's when it's within `reach`
-- (ERRAND_NEAR by default), or nearer than the next walk (WalkTarget) and hardly off the way.
--   worth   yards it may add otherwise, unless the guide soon passes much closer (Least). Without it, an errand only
--           ever goes in passing, so give one to any that matters
--   strong  for Least
-- An errand the player took is always true, and one in a dangerous place never is (R.Risky).
function R.Passing(id, map, x, y, lead, reach, worth, strong)
	if not map or not W.Known() then return false end
	local yards, known = W.WalkSure(map, x, y)
	if not yards then return false end
	if R.errandLed == id then return true, yards end
	local continent, north, west = W.ToWorld(map, x, y)
	if not north or continent ~= W.continent then return false, yards end
	if R.Risky(continent, north, west) then return false, yards end
	local hold = ranFirst[id] and RULES.stay or 1
	local toC, toN, toW, toKnown = WalkTarget(lead)
	local placed = toN ~= nil and toC == continent
	local passing = yards <= (reach or ERRAND_NEAR) * hold
	if not passing then
		local extra = yards
		if placed then
			local to, _, toSure = W.Walked(continent, W.north, W.west, toN, toW)
			local on, _, onSure = W.Walked(continent, north, west, toN, toW)
			known = known and toKnown and toSure and onSure
			extra = yards + on - to
			passing = yards <= to * hold and extra <= RULES.onTheWay * hold
		end
		if not passing and worth and extra <= worth * hold then
			local least = Least(continent, north, west, strong)
			-- Least uses straight lines, so compare it with straight lines.
			local flat = W.Between(W.north, W.west, north, west)
			if placed then flat = flat + W.Between(north, west, toN, toW) - W.Between(W.north, W.west, toN, toW) end
			passing = not least or least * hold > flat * WAIT.nearer
		end
	end
	local floor = math.floor
	local rx, ry = floor(x + 0.5), floor(y + 0.5)
	local toCVal = toC or false
	local rtn, rtw = floor((toN or 0) + 0.5), floor((toW or 0) + 0.5)
	local rec = passed[id]
	local same = rec ~= nil and rec.map == map and rec.x == rx and rec.y == ry
		and rec.toC == toCVal and rec.toN == rtn and rec.toW == rtw
	if known then
		if not (same and rec.passing == passing) then
			-- Always a new table: a build works on a shallow copy of `passed`.
			passed[id] = { map = map, x = rx, y = ry, toC = toCVal, toN = rtn, toW = rtw, passing = passing }
		end
		return passing, yards
	end
	return same and rec.passing, yards
end

keep.warmers = {}
-- fn(over, lead) does an errand's slow work before the finders run. It returns true when done, or is called again.
function R.AddWarm(fn) keep.warmers[#keep.warmers + 1] = fn end
-- Errands worth doing now first, then the nearest.
function keep.SortRest(a, b)
	if (a.soon == true) ~= (b.soon == true) then return a.soon == true end
	local ay, by = a.yards or 0, b.yards or 0
	if ay ~= by then return ay < by end
	return keep.sortOrder[a] < keep.sortOrder[b]
end
-- The one the player took first, then the nearest. An `away` errand goes last, since the others are on this side of it.
function keep.SortFirst(a, b)
	if (a.away == true) ~= (b.away == true) then return b.away == true end
	local led = keep.sortLed
	if led and (a.errand == led) ~= (b.errand == led) then return a.errand == led end
	return (a.yards or 0) < (b.yards or 0)
end
-- Finds this build's errands. Returns those that lead the route (taken, or asked for), the rest for the card's list,
-- and the urgent ones. `E` holds the progress. With `over`, it returns nil until done.
local function Errands(lead, route, E, over)
	E = E or {}
	if not E.order then
		E.first, E.rest, E.now, E.urgent = {}, {}, {}, {}
		-- When only walking caused this build (R.held), `first` stays as it was, so near errands don't swap places.
		E.was, E.held = ranFirst, R.held and ranFirst ~= nil
		E.stepTaken = R.StepTaken() ~= nil
		E.levelling = ns.Levelling()
		E.order, E.count = {}, 0   -- order[stop] is the order found in, order[id] is true for a found errand
		-- The prices to watch: the errands update when the player's gold crosses one.
		E.costs = ns.Weighed("errand costs")
		E.money = Shy.Money()
		E.at, E.warm = 0, over and 1 or #keep.warmers + 1
		E.bagsOnly = R.bagsOnly
		if over then E.answers, E.continent, E.north, E.west = {}, W.continent, W.north, W.west end
	end
	local warmed = false
	while E.warm <= #keep.warmers do
		warmed = true
		if not keep.warmers[E.warm](over, lead) then return nil end
		E.warm = E.warm + 1
		if over and over() then return nil end
	end
	if warmed and over and over() then return nil end
	local first, rest, now, urgent = E.first, E.rest, E.now, E.urgent
	local was, held, stepTaken, levelling, order, costs, money = E.was, E.held, E.stepTaken, E.levelling, E.order, E.costs, E.money
	while E.at < #errandIds do
		E.at = E.at + 1
		local id = errandIds[E.at]
		-- pcall, so an error in one finder doesn't break the route.
		local tick = debugprofilestop()
		local ok, stop = true, nil
		local answers, staged = keep.answers, E.answers
		if not R.Hushed(id) and not R.errandAside[tostring(id)] and (levelling or ALWAYS[id]) then
			-- Only the bags changed, this finder doesn't read them and the player hasn't moved: use its last answer.
			if E.bagsOnly and keep.bagless[id] and answers[id] ~= nil and keep.Still(id) then
				stop = answers[id] or nil
			else
				ok, stop = pcall(errands[id], lead, route)
				if staged then
					if ok then staged[id] = stop or false else staged[id] = keep.FORGET end
				else
					if ok then answers[id] = stop or false else answers[id] = nil end
					keep.Asked(id)
				end
				Shy.Clock("errand: " .. tostring(id)):Lap(debugprofilestop() - tick)
			end
		elseif staged then
			staged[id] = keep.FORGET
		else
			answers[id] = nil
		end
		if not ok then
			geterrorhandler()(stop)
		elseif stop then
			errandsFound = true
			stop = keep.Own(stop)
			stop.kind, stop.errand, stop.actions = "errand", id, {}
			-- Not enough gold: Card.lua grays the row, and it only leads if the player takes it.
			stop.short = nil
			if stop.cost and stop.cost > 0 then
				costs[#costs + 1] = stop.cost
				if money < stop.cost then
					stop.short = stop.cost - money
					stop.first, stop.urgent = nil, nil
					stop.caption = "NOT ENOUGH GOLD  \194\183  CAN'T BUY YET"
				end
			end
			if stop.map then
				Place(stop, stop.map, stop.x, stop.y, W.Known() and W.Walk(stop.map, stop.x, stop.y) or nil)
			end
			-- In a dangerous place: the same. Urgent errands ignore it.
			stop.risky = not stop.urgent and R.Risky(stop.continent, stop.north, stop.west) or nil
			if stop.risky and not (stop.yours or R.errandLed == id) then stop.first = nil end
			local soon = stop.first == true
			if held then soon = was[id] == true end
			if stop.short or (stop.risky and not stop.yours) then soon = false end
			if soon then now[id] = true end
			stop.soon = soon or nil
			-- A `route` errand leads by itself, unless the player took a guide step.
			local taken = stop.yours or R.errandLed == id or (stop.route and soon and not stepTaken)
			if stop.waits then taken = false end
			stop.taken = taken or nil
			E.count = E.count + 1
			order[stop], order[id] = E.count, true
			if stop.urgent then
				urgent[#urgent + 1] = stop
			elseif taken then
				first[#first + 1] = stop
			else
				rest[#rest + 1] = stop
			end
		end
		if over and E.at < #errandIds and over() then return nil end
	end
	ranFirst = now
	keep.sortOrder = order
	if #rest > 1 then table.sort(rest, keep.SortRest) end
	keep.sortOrder = nil
	local led = R.errandLed
	keep.sortLed = led
	if #first > 1 then table.sort(first, keep.SortFirst) end
	-- A taken errand that isn't found anymore is done. In combat most finders return nothing, so wait until after.
	if led and not order[led] and not InCombatLockdown() then R.errandLed = nil end
	return first, rest, urgent
end

-- The first stop that isn't a ride or an errand, and its index.
function R.Lead()
	for i, stop in ipairs(R.stops) do
		if stop.kind ~= "fly" and stop.kind ~= "errand" then return stop, i end
	end
end

-- The first stop that isn't a ride. It can be an errand.
function R.Heading()
	for _, stop in ipairs(R.stops) do
		if stop.kind ~= "fly" then return stop end
	end
end

-- The stops the map numbers (Pins.lua): those with a position before the guide's step. Without a guide, up to the first
-- quest stop, and only if a ride, an errand or the player's route (Plan.lua) comes before it.
function R.Before()
	local list, guided = {}, false
	for _, stop in ipairs(R.stops) do
		if stop.kind == "guide" then guided = true end
	end
	for _, stop in ipairs(R.stops) do
		if stop.kind == "guide" or stop.kind == "zone" then break end
		if stop.north and not stop.urgent then list[#list + 1] = stop end
		if not guided and stop.kind ~= "fly" and stop.kind ~= "errand" and stop.kind ~= "way" and not stop.picked then break end
	end
	local first = list[1]
	if not guided and not (first and (first.kind == "fly" or first.kind == "errand" or first.kind == "way" or first.picked)) then return {} end
	return list
end

-- Keeping stops
-- A stop that's on the route again after a build keeps its table, and the new values are copied into it. So the card
-- and pins can hold on to a stop and only redraw it when stop.version goes up.
--   ident  which stop it is: its quest or NPC, guide step, errand, ride, zone or place (R.Ident)
--   print  a flat list of every value the stop shows, plus its quests' progress. Each build writes over the last one
--          and notes the first difference, so an unchanged stop makes no garbage
--
-- R.changes describes the last build:
--   built                    its number
--   added, removed, changed  lists of stops
--   moved                    the order changed
--   same                     none of these happened
--   offeredSame              the catch-up steps (R.offered) didn't change
--   recolored                only the theme's colors changed (R.Recolor). `changed` has the stops to redraw
--   whole                    redraw everything, even with the same stops, like after a setting change
--
-- keep.stops and keep.offered hold the stops by ident, and keep.prints their prints. keep.MOST is the most values read
-- into a print, and keep.n the current position in it.
keep.stops, keep.offered, keep.MOST, keep.prints, keep.n = {}, {}, 600, { stops = {}, offered = {} }, 0
-- After a wipe, the next build reports every stop as changed once.
if Shy.Memory then
	Shy.Memory.Cache("route: what each stop shows", function()
		wipe(keep.prints.stops)
		wipe(keep.prints.offered)
		wipe(keep.worn)
	end, function() return #(R.stops or NONE) + #(R.offered or NONE) end)
end
R.changes = { built = 0, added = {}, removed = {}, changed = {}, moved = false, same = false }

function R.Ident(stop)
	if stop.ident then return stop.ident end
	local kind = stop.kind
	if kind == "guide" and stop.view then
		return ("guide %d%s"):format(stop.view.step.index, stop.side and " side" or "")
	elseif kind == "errand" then
		return "errand " .. tostring(stop.errand)
	elseif kind == "zone" then
		return "zone " .. tostring(stop.zone and (stop.zone.map or stop.zone.name) or stop.who)
	elseif kind == "fly" then
		return "ride " .. tostring(stop.leg or ((stop.from or "") .. ">" .. (stop.fly or "")))
	elseif kind == "way" then
		return "way " .. tostring(stop.way and stop.way.id or stop.number)
	end
	return Key(stop)
end

-- Sets and returns stop.key, which pins and ground areas are found by. `as` is nil for a stop on the route, or "catch"
-- for a catch-up step, "errand", "zone", or "lead" for the first stop's pin. Places the player added already
-- have a key from Plan.lua.
local KEYS = {
	catch = function(stop) return "catch" .. stop.view.step.index end,
	errand = function(stop) return "errand" .. stop.errand end,
	zone = function(stop) return "zone" .. stop.zone.map end,
	lead = function(stop)
		local first = stop.actions and stop.actions[1]
		return stop.key or ("lead" .. stop.kind .. (first and first.id or ""))
	end,
}
function ns.StopKey(stop, as)
	local make = as and KEYS[as]
	if make then
		stop.key = make(stop)
	elseif not (stop.kind == "way" and stop.key) then
		local first = stop.actions and stop.actions[1]
		stop.key = "way" .. stop.kind .. (first and first.id or stop.fly or stop.errand or "")
	end
	return stop.key
end

-- How the print treats some fields.
-- SKIP: left out. They aren't shown, or were added by Pins.lua while drawing.
-- SAME: shared tables, compared by reference instead of by content.
-- THERE: only whether it's set. It holds where Stand placed the stop, and the walk there, which changes all the time.
keep.SKIP = { yards = true, ident = true, version = true, index = true, key = true, aside = true, unfolded = true,
	serviceAt = true, serviceMap = true, atService = true }
keep.SAME = { guide = true, step = true, parts = true, thing = true, npc = true, zone = true, places = true, ground = true,
	points = true, way = true, ghosts = true, entry = true, quest = true, members = true }
keep.THERE = { stands = true }

-- Writes one value at the next position of the current print. On the first difference, sets keep.differs, and keep.at
-- to the field it's in.
function keep.Mark(value)
	local n = keep.n + 1
	keep.n = n
	local print = keep.print
	if print[n] ~= value then
		if not keep.differs then keep.differs, keep.at = true, keep.field end
		print[n] = value
	end
end

-- Writes a value, going into tables. Tables too deep, or after keep.MOST values, are written as a reference. That
-- counts as a change whenever the build made a new table. Fractions are written as text to ignore rounding differences.
function keep.Put(value, depth, name)
	local kind = type(value)
	if kind == "function" then return end
	if kind == "number" then
		keep.Mark(value % 1 == 0 and value or tostring(value))
		return
	end
	if kind ~= "table" then
		keep.Mark(value)
		return
	end
	if name and keep.THERE[name] then
		keep.Mark("+")
		return
	end
	if (name and keep.SAME[name]) or depth > 3 or keep.n > keep.MOST then
		keep.Mark(value)
		return
	end
	-- pairs() can give equal tables' fields in a different order, so sort them: numbers first, then names. They're sorted
	-- apart because a sort without a compare function is much faster. keep.Before is only for other kinds of keys.
	local keys = keep.keys[depth]
	local names, n, named, odd = keep.names[depth], 0, 0, false
	for k, v in pairs(value) do
		if type(v) ~= "function" and not (depth == 0 and keep.SKIP[k]) then
			local kind = type(k)
			if kind == "string" then
				named = named + 1
				names[named] = k
			else
				n = n + 1
				keys[n] = k
				if kind ~= "number" then odd = true end
			end
		end
	end
	for i = named + 1, names.n do names[i] = nil end
	names.n = named
	if odd then
		for i = 1, named do keys[n + i] = names[i] end
		n = n + named
		for i = n + 1, keys.n do keys[i] = nil end
		keys.n = n
		if n > 1 then table.sort(keys, keep.Before) end
	else
		for i = n + 1, keys.n do keys[i] = nil end
		if n > 1 then table.sort(keys) end
		if named > 1 then table.sort(names) end
		for i = 1, named do keys[n + i] = names[i] end
		n = n + named
		keys.n = n
	end
	keep.Mark("{")
	for i = 1, n do
		local k = keys[i]
		if depth == 0 then keep.field = k end
		keep.Mark(k)
		keep.Put(value[k], depth + 1, k)
	end
	keep.Mark("}")
end
-- Reused lists for sorting, one for each depth. `n` is how many entries are in use.
keep.keys = { [0] = { n = 0 }, { n = 0 }, { n = 0 }, { n = 0 } }
keep.names = { [0] = { n = 0 }, { n = 0 }, { n = 0 }, { n = 0 } }
keep.RANK = { number = 1, string = 2 }
function keep.Before(a, b)
	local ta, tb = type(a), type(b)
	if ta == tb then return (ta == "number" or ta == "string") and a < b end
	return (keep.RANK[ta] or 3) < (keep.RANK[tb] or 3)
end

-- Writes a quest's progress from the quest log.
function keep.Log(id)
	local entry = id and L.entries[id]
	if not entry then return end
	keep.field = "log"
	keep.Mark(entry.complete and "c" or entry.failed and "f" or "o")
	for _, goal in ipairs(entry.goals or NONE) do
		keep.Mark(goal.have or false)
		keep.Mark(goal.need or false)
		keep.Mark(goal.finished and true or false)
	end
end

-- Updates `print` to what the stop shows now. Returns whether anything differs, and the first field that does.
-- print.put is where the stop's fields end and the quest log's part begins.
function keep.Print(stop, print)
	keep.print, keep.n, keep.differs, keep.at, keep.field = print, 0, false, nil, nil
	keep.Put(stop, 0)
	print.put = keep.n
	return keep.Logged(stop, print)
end
-- The same, for a stop whose own fields can't have changed since. Only reads the quest log's part.
function keep.Reprint(stop, print)
	keep.print, keep.n, keep.differs, keep.at, keep.field = print, print.put, false, nil, nil
	return keep.Logged(stop, print)
end
-- Writes the quest log's part and cuts off what's left from before.
function keep.Logged(stop, print)
	for _, action in ipairs(stop.actions or NONE) do keep.Log(action.id) end
	for _, line in ipairs(stop.view and stop.view.lines or NONE) do keep.Log(line.id) end
	local n, was = keep.n, print.n or 0
	if n ~= was then
		if not keep.differs then keep.differs, keep.at = true, "length" end
		for i = n + 1, was do print[i] = nil end
		print.n = n
	end
	keep.print = nil
	return keep.differs, keep.at
end

-- The print as text, for debugging.
function R.Version(stop)
	local print = {}
	keep.Print(stop, print)
	for i = 1, print.n do print[i] = tostring(print[i]) end
	return table.concat(print, " ")
end

-- Replaces everything in `kept` with what's in `fresh`.
local function Pour(kept, fresh)
	for k in pairs(kept) do kept[k] = nil end
	for k, v in pairs(fresh) do kept[k] = v end
end
-- For an unchanged stop. Only copies what the print doesn't cover, and leaves fields other files added (like its key).
function keep.Moves(k, v)
	return k == "yards" or keep.THERE[k] or type(v) == "function"
end
function keep.Refit(kept, fresh)
	for k, v in pairs(kept) do
		if fresh[k] == nil and keep.Moves(k, v) then kept[k] = nil end
	end
	for k, v in pairs(fresh) do
		if keep.Moves(k, v) then kept[k] = v end
	end
end

-- A stop's ident in a list, with " #2" for a second one with the same ident. `seen` counts them.
function keep.Ident(stop, seen)
	local ident = R.Ident(stop)
	seen[ident] = (seen[ident] or 0) + 1
	if seen[ident] > 1 then ident = ident .. " #" .. seen[ident] end
	return ident
end
-- Old tables for keep.Printed to reuse, for each set of prints: `spare` prints by ident, and `records`.
keep.worn = setmetatable({}, { __mode = "k" })
function keep.Worn(prints)
	local worn = keep.worn[prints]
	if not worn then
		worn = { spare = {}, records = {} }
		keep.worn[prints] = worn
	end
	return worn
end
-- Makes the prints for Keep ahead of time, over several turns. Fills `made` with { ident, print, differs, field } for
-- each stop and returns true when done. It works on copies, so the shown route's prints stay right until Keep swaps
-- them.
function keep.Printed(list, prints, made, over)
	made.seen = made.seen or {}
	local worn = keep.Worn(prints)
	while #made < #list do
		local stop = list[#made + 1]
		local ident = keep.Ident(stop, made.seen)
		local old, print = prints[ident], worn.spare[ident]
		if print then
			worn.spare[ident] = nil
			for i = (old and old.n or 0) + 1, print.n or 0 do print[i] = nil end
		else
			print = {}
		end
		if old then
			for i = 1, old.n or 0 do print[i] = old[i] end
		end
		print.n = old and old.n or nil
		local differs, field = keep.Print(stop, print)
		local record = worn.records[#made + 1]
		if not record then
			record = {}
			worn.records[#made + 1] = record
		end
		record.ident, record.print, record.differs, record.field = ident, print, differs, field
		made[#made + 1] = record
		if over and #made < #list and over() then return false end
	end
	return true
end

-- Puts the last build's tables back into `list` for stops that are still there. Returns the lists added, removed and
-- changed, whether the order moved, and the first change as text, for the timing note.
--   was     the last build's stops by ident. Updated to this build's
--   prints  their prints. Updated too
--   made    keep.Printed's result, if it ran
--   stood   true if stops that are still the same table weren't changed since, so keep.Reprint is enough
keep.now, keep.seen, keep.order = {}, {}, {}
local function Keep(list, was, prints, made, stood)
	local now, seen, order = keep.now, keep.seen, keep.order
	wipe(now)
	wipe(seen)
	wipe(order)
	local added, changed = {}, {}
	local why
	for i, stop in ipairs(list) do
		local ident, print, differs, field
		local pre = made and made[i]
		if pre then
			ident, print, differs, field = pre.ident, pre.print, pre.differs, pre.field
			local was = prints[ident]
			if was and was ~= print then keep.Worn(prints).spare[ident] = was end
			prints[ident] = print
		else
			ident = keep.Ident(stop, seen)
			print = prints[ident]
			if not print then
				print = {}
				prints[ident] = print
			end
			if stood and was[ident] == stop and print.put then
				differs, field = keep.Reprint(stop, print)
			else
				differs, field = keep.Print(stop, print)
			end
		end
		local old = was[ident]
		local version = 1
		if old then
			local at = old.index
			version = differs and (old.version or 0) + 1 or old.version
			if old ~= stop then
				if differs then Pour(old, stop) else keep.Refit(old, stop) end
				list[i], stop = old, old
			end
			if differs then
				changed[#changed + 1] = stop
				why = why or (ident .. ": " .. tostring(field))
			end
			order[#order + 1] = at or i
		else
			added[#added + 1] = stop
		end
		stop.ident, stop.version, stop.index = ident, version, i
		now[ident] = stop
	end
	local removed = {}
	for ident, stop in pairs(was) do
		if now[ident] == nil then
			removed[#removed + 1] = stop
			prints[ident] = nil
			keep.Worn(prints).spare[ident] = nil
		end
	end
	local moved = false
	for i = 2, #order do
		if order[i] < order[i - 1] then moved = true end
	end
	for k in pairs(was) do was[k] = nil end
	for k, v in pairs(now) do was[k] = v end
	return added, removed, changed, moved, why
end

-- Preparing the next route
-- In quiet frames (ns.Idle), keep.Ahead fills caches the next route will likely need: the minimap ground for the next
-- stops, the walk to the turn-in of an almost finished quest, and the walk to the guide's next step.
-- The jobs run after the build, when W holds the player's real position again. During a ride the walks have to start at
-- the landing, like the route, so they go through W.FromLanding. W.north is nil until the game has given a position.
keep.SHORT = 1               -- objective counts left, at most, for an almost finished quest
function keep.Short(id)
	local entry = L.entries[id]
	if not entry or entry.complete then return false end
	local left = 0
	for _, goal in ipairs(entry.goals or {}) do
		if not goal.finished then left = left + math.max(1, (goal.need or 1) - (goal.have or 0)) end
	end
	return left > 0 and left <= keep.SHORT
end
function keep.Ahead()
	if not ns.Idle then return end
	ns.Idle(nil)
	if ns.warmOff or Shy.Way.Held() then return end
	local Ground = ns.Ground
	for i = 1, math.min(#R.stops, 4) do
		local stop = R.stops[i]
		if stop.kind ~= "zone" and stop.kind ~= "fly" and stop.kind ~= "errand" then
			if i > 1 and Ground and Ground.Warm then ns.Idle(function() Ground.Warm(stop) end) end
			for _, action in ipairs(stop.actions or {}) do
				local quest = action.kind == "goal" and keep.Short(action.id) and D.Quest(action.id)
				if quest then
					ns.Idle(function() W.FromLanding(function() NearestGiver(quest.ends) end) end)
				end
			end
		end
	end
	-- `ahead` directly, since Ahead() would make the list if there's none.
	local next_ = ahead and ahead[2]
	if not (next_ and next_.north) then return end
	-- next_ has no continent field. Its position is only set on the continent of the build.
	local continent = W.continent
	ns.Idle(function()
		W.FromLanding(function()
			if W.Known() and W.continent == continent then W.WalkTo(next_.north, next_.west) end
		end)
	end)
end

-- Skipping stops
-- Skip on a hover (CardHover.lua) takes a stop's quests off the route. ns.char.aside saves how, by quest ID:
--   "gone"   skipped while following a guide. It has no marks either
--   "aside"  otherwise. Its dimmed mark can bring it back (R.Include)
-- Adding the quest to the player's route (R.Go) brings it back too. A skipped errand is back after a reload.
R.errandAside = {}           -- errand id -> true
local function SetAside()
	ns.char.aside = type(ns.char.aside) == "table" and ns.char.aside or {}
	return ns.char.aside
end
function R.Skip(stop)
	if stop.kind == "errand" then
		R.errandAside[tostring(stop.errand)] = true
	else
		local aside, how = SetAside(), ns.Following() and "gone" or "aside"
		for _, action in ipairs(stop.actions or {}) do
			if action.id then
				aside[action.id] = how
				if ns.Plan then ns.Plan.Unpick(action.id) end
			end
		end
	end
	ns.Refresh()
end
function R.Include(stop)
	local aside = SetAside()
	for _, action in ipairs(stop.actions or {}) do
		if action.id then aside[action.id] = nil end
	end
	ns.Refresh()
end
-- How a quest was skipped: "aside", "gone", or nil.
function R.Aside(id)
	local aside = ns.char and ns.char.aside
	return type(aside) == "table" and aside[id] or nil
end

-- A stop without its skipped quests: the same table if none are, a copy with the rest, or nil if all are. `how` limits
-- it to quests skipped that way.
function R.Unskipped(stop, how)
	local keep, dropped = {}, false
	for _, action in ipairs(stop.actions or {}) do
		local aside = R.Aside(action.id)
		if aside and (not how or aside == how) then dropped = true else keep[#keep + 1] = action end
	end
	if not dropped then return stop end
	if #keep == 0 then return nil end
	local copy = {}
	for k, v in pairs(stop) do copy[k] = v end
	copy.actions = keep
	return copy
end

-- For the player's route, starting at `lead`: splits the leading errands into those that wait for it and those that
-- go before it, and returns both. Before it go errands right here (RULES.ownHere) or hardly off the way (RULES.ownWay).
-- `away` errands always wait.
local function YourWay(now, lead)
	local rest, first = {}, {}
	local placed = lead.north and lead.yards and lead.continent == W.continent
	for _, stop in ipairs(now) do
		local yards = not stop.away and stop.north and stop.continent == W.continent and stop.yards or nil
		local mine = false
		if yards then
			mine = yards <= RULES.ownHere
			if not mine and placed and yards <= lead.yards then
				local extra = yards + (W.Walked(W.continent, stop.north, stop.west, lead.north, lead.west) or math.huge) - lead.yards
				mine = extra <= RULES.ownWay
			end
		end
		if mine then
			stop.along = ("On your way to %s"):format(lead.title or lead.who or "your next stop")
			first[#first + 1] = stop
		else
			rest[#rest + 1] = stop
		end
	end
	return rest, first
end

-- Takes the stops for quests on the player's route (Plan.lua) out of `stops`. Returns the nearest one for each
-- quest, by quest ID. Two quests can share a stop.
local function Picks(stops)
	local out = {}
	if not ns.Plan then return out end
	for _, entry in ipairs(ns.Plan.List and ns.Plan.List() or {}) do
		local id = entry.quest
		if id and not out[id] then
			local best, at
			for i, stop in ipairs(stops) do
				if Involves(stop, id) and (not best or (stop.yards or math.huge) < (best.yards or math.huge)) then best, at = stop, i end
			end
			if best then
				table.remove(stops, at)
				for _, action in ipairs(best.actions) do out[action.id] = out[action.id] or best end
			end
		end
	end
	return out
end

-- True while following a dungeon run (Run.lua).
function R.Running()
	local G = ns.Guide
	return G.current ~= nil and G.current.run ~= nil and ns.Following()
end

-- Building
-- A build can be spread over several frames (ShyQuest.lua):
--   R.Assembly(rides)    starts one. With `rides`, only the rides are found again, for the stops chosen last time
--   R.Assemble(A, over)  goes on until over() is true. Returns true when only showing it is left
--   R.Build(A)           finishes it and makes it the shown route. Without A, does the whole build at once
-- Between those turns, other code still reads the shown route. So the state a build changes (the locals and R fields
-- below) is swapped: keep.Enter puts the build's in and keep.Leave puts the shown route's back.
function keep.Get(t)
	t.ahead, t.detoured, t.ledStep, t.wasHere, t.journeys, t.errandsFound = ahead, detoured, ledStep, wasHere, journeys, errandsFound
	t.ranFirst, t.passed, t.holding, t.working = ranFirst, passed, holding, working
	t.offGuide, t.skipped, t.journeysOpen, t.journeyKept, t.finds = R.offGuide, R.skipped, R.journeysOpen, R.journeyKept, R.finds
	t.errandHead, t.errandAfter, t.zoned, t.urgent = keep.errandHead, keep.errandAfter, keep.zoned, keep.urgent
	return t
end
function keep.Set(t)
	ahead, detoured, ledStep, wasHere, journeys, errandsFound = t.ahead, t.detoured, t.ledStep, t.wasHere, t.journeys, t.errandsFound
	ranFirst, passed, holding, working = t.ranFirst, t.passed, t.holding, t.working
	R.offGuide, R.skipped, R.journeysOpen, R.journeyKept, R.finds = t.offGuide, t.skipped, t.journeysOpen, t.journeyKept, t.finds
	keep.errandHead, keep.errandAfter, keep.zoned, keep.urgent = t.errandHead, t.errandAfter, t.zoned, t.urgent
end
function keep.Copy(t)
	local copy = {}
	for k, v in pairs(t) do copy[k] = v end
	return copy
end
-- The first time, the build gets copies of the tables that are changed in place. R.making is the number of the build
-- under way, or nil between turns.
function keep.Enter(A)
	A.making = R.making
	R.making = R.making or (R.built or 0) + 1
	keep.Get(A.stood)
	if not A.own then
		local own = keep.Get({})
		own.journeyKept, own.finds, own.passed, own.holding = keep.Copy(R.journeyKept), keep.Copy(R.finds), keep.Copy(passed), keep.Copy(holding)
		if not A.rides then own.ahead, own.errandsFound = nil, false end
		A.own, A.wiped = own, keep.wiped
	end
	keep.Set(A.own)
end
function keep.Leave(A)
	keep.Get(A.own)
	keep.Set(A.stood)
	R.making = A.making
end

-- The stages of a build follow, in order. Each is fn(A, over) and returns true when done, or false to go on next turn.

-- Collects the guide's live steps (A.guided), the quests nearby (A.nearby) and those the player added in Plan.lua
-- (A.picks).
function keep.Collect(A, over)
	local tick = debugprofilestop()
	if not A.guided then
		local took = R.StepsTaken()
		local live, held = GuideStops(false, took)
		A.guided, A.held = keep.OwnAll(live), held
		TakenFirst(A.guided, took)
		Shy.Clock("route: guide stops"):Lap(debugprofilestop() - tick)
		A.sub = "quests"
		if over and over() then return false end
		tick = debugprofilestop()
	end
	-- Run the warmers (R.AddWarm) already, since the nearby quests use some of their results. There's no lead yet, so one
	-- that needs it returns true here and does its work in Errands.
	A.warm = A.warm or (over and 1 or #keep.warmers + 1)
	while A.warm <= #keep.warmers do
		if not keep.warmers[A.warm](over) then return false end
		A.warm = A.warm + 1
		if over() then return false end
		tick = debugprofilestop()
	end
	local guided = A.guided
	-- led: quests of the live steps. Singling one out must not add a second stop for it.
	local led = {}
	for _, stop in ipairs(guided) do
		for _, action in ipairs(stop.view.actions) do led[action.id] = true end
	end
	-- A dungeon run only shows the run's steps, the player's route, the singled-out quest and urgent stops. The nearby
	-- quests are only needed then to find a singled-out quest or one on the player's route.
	local run = R.Running()
	local hasPlan = false
	for _, entry in ipairs(ns.Plan and ns.Plan.List and ns.Plan.List() or AREA.none) do
		if entry.quest then hasPlan = true break end
	end
	local quests = not run or R.Singled() ~= 0 or hasPlan
	local leading = guided[1]
	local offGuide = not run and leading and not leading.side and not OnlyGrind(leading) and ns.Pickups() and not R.Extras()
	local built = AREA.none
	if quests then
		A.building = A.building or { offGuide = offGuide and not hasPlan and R.Singled() == 0 or nil }
		built = Build(A.building, over)
		A.nearbyMs = (A.nearbyMs or 0) + debugprofilestop() - tick
		if not built then return false end
		tick = debugprofilestop()
	end
	local nearby = keep.OwnAll(quests and WithoutGuided(built, guided) or AREA.none)
	local picks = Picks(nearby)
	if run and R.Singled() == 0 then nearby = {} end
	for i = #nearby, 1, -1 do
		local kept = R.Unskipped(nearby[i])
		if kept then nearby[i] = kept else table.remove(nearby, i) end
	end
	-- R.offGuide: quests outside the guide are left out. R.skipped: how many of those can be accepted on this map.
	R.offGuide, R.skipped = nil, 0
	if offGuide then
		R.offGuide = true
		for _, quest in ipairs(W.map and L.StartsOn(W.map) or AREA.none) do
			if not led[quest.id] and not G.Uses(quest.id) then R.skipped = R.skipped + 1 end
		end
		nearby = WithoutExtras(nearby)
	end
	-- The quests held off the route while ShyScanner watches for their creature: the guide's, then this zone's where
	-- quests outside the guide are offered at all. None during a dungeon run.
	A.watched = run and {} or A.held
	if not run and not R.offGuide then
		local listed = {}
		for _, stop in ipairs(A.watched) do listed[stop.watched.quest] = true end
		for _, stop in ipairs(A.building and A.building.watched or NONE) do
			local quest = stop.watched.quest
			if not listed[quest] and not led[quest] and R.Unskipped(stop) then A.watched[#A.watched + 1] = stop end
		end
		-- With no guide and nothing else to do in this zone, go for them now instead of on to another zone.
		local busy = guided[1] ~= nil or next(picks) ~= nil
		for _, stop in ipairs(nearby) do busy = busy or stop.map == W.map end
		if not busy then
			for i = #A.watched, 1, -1 do
				local stop = A.watched[i]
				if stop.yards then
					stop.watched = nil
					nearby[#nearby + 1] = table.remove(A.watched, i)
				end
			end
		end
	end
	Shy.Clock("route: nearby stops"):Lap((A.nearbyMs or 0) + debugprofilestop() - tick)
	A.led, A.run, A.nearby, A.picks, A.sub = led, run, nearby, picks, nil
	return true
end
-- Orders the nearby stops into A.route. Fights that are too high go last, unless singled out.
function keep.Ordered(A)
	local tick = debugprofilestop()
	local route = Order(A.nearby, A.led)
	local waits = {}
	for i = #route, 1, -1 do
		if route[i].steep and not route[i].chosen then table.insert(waits, 1, table.remove(route, i)) end
	end
	for _, stop in ipairs(waits) do route[#route + 1] = stop end
	if A.run then
		for i = #route, 1, -1 do
			if not route[i].chosen then table.remove(route, i) end
		end
	end
	A.route = route
	Shy.Clock("route: nearby order"):Lap(debugprofilestop() - tick)
	return true
end
-- Fills `ahead` (the guide's next steps) over several turns, for Detour. Without `over`, Ahead() makes it when needed.
function keep.Walked(A, over)
	local lead = A.guided[1]
	if not over or ahead or not (lead and not lead.side and not lead.taken) then return true end
	A.walked = A.walked or 0
	while A.walked < FORWARD.steps do
		-- Ask for one place more each time. Upcoming returns nil when it runs out of time, and fewer at the guide's end.
		local places = G.Upcoming(A.walked + 1, false, over)
		if not places then return false end
		A.walked = A.walked + 1
		if #places < A.walked then A.walked = FORWARD.steps end
		if over() then return false end
	end
	local views = G.Upcoming(FORWARD.steps, false)
	A.ahead = A.ahead or { of = {}, all = {} }
	while #A.ahead < #views do
		keep.AheadStep(A.ahead, views[#A.ahead + 1])
		if #A.ahead < #views and over() then return false end
	end
	ahead = A.ahead
	return true
end
-- Puts the guide's steps into the route, after a singled-out stop and the stops that detour.
function keep.Detours(A, over)
	local route, lead = A.route, A.guided[1]
	if not A.went then
		A.went, A.first, A.rest, A.detourMs = {}, {}, {}, 0
		A.at = (route[1] and route[1].chosen) and 2 or 1
		A.next = A.at
		A.detouring = lead and not lead.side and not lead.taken
		A.grind = A.detouring and OnlyGrind(lead)
	end
	if A.detouring then
		while A.next <= #route do
			local tick = debugprofilestop()
			local stop = route[A.next]
			A.next = A.next + 1
			local goes, why = Detour(stop, lead, A.grind)
			if goes then
				-- For the card's heading: "clock", "failed", "class", "grind", or true when it's on the way.
				stop.detour = why or (A.grind and "grind") or true
				A.went[stop.kind .. stop.actions[1].id] = true
				A.first[#A.first + 1] = stop
			else
				A.rest[#A.rest + 1] = stop
			end
			A.detourMs = A.detourMs + debugprofilestop() - tick
			if over and A.next <= #route and over() then return false end
		end
	end
	local tick = debugprofilestop()
	local at = A.at
	if A.detouring then
		for i = #route, at, -1 do route[i] = nil end
		for _, stop in ipairs(A.first) do route[#route + 1] = stop end
		at = #route + 1
		for _, stop in ipairs(A.rest) do route[#route + 1] = stop end
	end
	detoured = A.went
	-- With only side steps, nothing detoured, but timed stops still go first.
	if not (lead and not lead.side) then
		while route[at] and route[at].clock do at = at + 1 end
	end
	local steps = HereFirst(A.guided)
	for i, stop in ipairs(steps) do table.insert(route, at + i - 1, stop) end
	ledStep = route[1] and route[1].kind == "guide" and route[1].view.step.index or nil
	A.steps = steps
	Shy.Clock("route: the guide's detours"):Lap(A.detourMs + debugprofilestop() - tick)
	return true
end
-- Finds the errands: A.now leads the route, A.later follows it. A.snap keeps the stops they were compared with, so a
-- later build can check if the errands are still the same (SAME). A.head is the first index after a singled-out stop.
function keep.Errands(A, over)
	local route = A.route
	if not A.errands then
		A.head = (route[1] and route[1].chosen) and 2 or 1
		A.errands, A.errandMs = {}, 0
		A.snap = SAME.Snap(route, A.head)
	end
	local tick = debugprofilestop()
	local now, later, urgent = Errands(route[A.head], route, A.errands, over)
	A.errandMs = A.errandMs + debugprofilestop() - tick
	if not now then return false end
	SAME.Note(A.snap.out.first, now)
	SAME.Note(A.snap.out.rest, later)
	SAME.Note(A.snap.out.urgent, urgent)
	Shy.Clock("route: errands"):Lap(A.errandMs)
	if A.run then now, later = {}, {} end
	A.now, A.later, A.urgent = now, later, urgent
	return true
end
-- Adds the errands, the player's route and the suggested zones. From the top: a guide step the player took, errands
-- on the way to the player's route, that route, a singled-out stop, the leading errands, and the rest.
function keep.Planned(A)
	local route, head, lead = A.route, A.head, A.guided[1]
	local now, later = A.now, A.later
	-- after: where A.later goes, behind the guide's steps, or behind the first stop without a guide. R.RefitErrands uses
	-- errandHead and errandAfter to find both places again.
	local after = math.min(#route + 1, head + 1)
	for i, stop in ipairs(#A.steps > 0 and route or {}) do
		if stop.kind == "guide" then after = i + 1 end
	end
	keep.errandHead = route[head] and R.Ident(route[head]) or false
	keep.errandAfter = after > 1 and route[after - 1] and R.Ident(route[after - 1]) or false
	local tick = debugprofilestop()
	local picks = A.picks
	local own = keep.OwnAll(ns.Plan and ns.Plan.Stops(function(entry) return picks[entry.quest] end) or {})
	local first = {}
	if own[1] then now, first = YourWay(now, own[1]) end
	for i, stop in ipairs(later) do table.insert(route, after + i - 1, stop) end
	for i, stop in ipairs(now) do table.insert(route, head + i - 1, stop) end
	-- A guide step the player took stays first, since they chose it last.
	local base = 0
	for i, stop in ipairs(lead and lead.taken and route or {}) do
		if stop == lead then base = i break end
	end
	for i, stop in ipairs(own) do table.insert(route, base + i, stop) end
	for i, stop in ipairs(first) do table.insert(route, base + i, stop) end
	Shy.Clock("route: your plan"):Lap(debugprofilestop() - tick)
	tick = debugprofilestop()
	local zoned = keep.OwnAll(A.run and route or AddZones(route))
	Shy.Clock("route: zones"):Lap(debugprofilestop() - tick)
	-- Kept for R.Rejourney, which starts from here.
	keep.zoned, keep.urgent = zoned, A.urgent
	return true
end
-- Adds the rides and the urgent errands, collects the catch-up steps (A.offered), and notes what else is found where
-- the first stop is done.
function keep.Journeys(A, over)
	if not A.riding then A.riding, A.ridden = keep.OwnAll({ unpack(keep.zoned) }), {} end
	if not A.stops then
		local stops = WithJourneys(A.riding, A.ridden, over)
		if not stops then return false end
		for i, stop in ipairs(keep.urgent) do table.insert(stops, i, keep.Own(stop)) end
		A.stops, A.sub = stops, "offered"
		if over and over() then return false end
	end
	local stops = A.stops
	local tick = debugprofilestop()
	if not A.offered then
		A.offered = keep.OwnAll(GuideStops(true))
		Shy.Clock("route: offered steps"):Lap(debugprofilestop() - tick)
		A.sub = "found"
		if over and over() then return false end
	end
	-- When the player is in several areas at once, lead.amongAll lists what's found there, for R.Found and the card:
	-- { kind, name } for the first stop's sources, and { kind, name, quest = true } for other quests, with the quest's
	-- name.
	for _, stop in ipairs(stops) do stop.amongAll = nil end
	tick = debugprofilestop()
	local lead
	for _, stop in ipairs(stops) do
		if stop.kind ~= "fly" and stop.kind ~= "errand" then
			lead = stop
			break
		end
	end
	if lead and lead.among then
		local all, seen = { { kind = lead.among, name = lead.source and lead.source.name } }, {}
		local function Add(kind, name, quest)
			local key = kind .. (name or "")
			if not seen[key] then
				seen[key] = true
				all[#all + 1] = { kind = kind, name = name, quest = quest }
			end
		end
		for _, each in ipairs(lead.also or {}) do Add(each.kind, each.name) end
		for _, stop in ipairs(stops) do
			if stop ~= lead and stop.among and stop.kind ~= "errand" then
				Add(stop.among, stop.actions[1] and stop.actions[1].title, true)
				for _, each in ipairs(stop.also or {}) do Add(each.kind, stop.actions[1] and stop.actions[1].title, true) end
			end
		end
		if #all > 1 then lead.amongAll = all end
	end
	Shy.Clock("route: what is found with the lead"):Lap(debugprofilestop() - tick)
	A.stops = stops
	return true
end
-- Makes the prints for Keep over several turns. Without `over`, Keep makes them itself.
function keep.Prints(A, over)
	if not over then return true end
	local tick = debugprofilestop()
	if not A.made then A.made, A.offeredMade, A.printedFor = {}, {}, R.built end
	local done = keep.Printed(A.stops, keep.prints.stops, A.made, over)
	if done then done = keep.Printed(A.offered, keep.prints.offered, A.offeredMade, over) end
	A.keepMs = (A.keepMs or 0) + debugprofilestop() - tick
	return done
end
keep.STAGES = { keep.Collect, keep.Ordered, keep.Walked, keep.Detours, keep.Errands, keep.Planned, keep.Journeys, keep.Prints }
keep.JOURNEYS = 7

-- Makes a finished build the shown route and fills R.changes. Returns the stops.
function keep.Publish(A)
	-- If the errands were refitted since the prints were made, the prints are out of date, so Keep makes them again.
	local fresh = A.printedFor == R.built
	R.built = (R.built or 0) + 1
	R.making = A.making
	if EFFORT.owed then R.buys, EFFORT.owed = R.buys + EFFORT.owed, nil end
	-- The kept journeys were cleared while this build ran, so clear its copy too.
	if A.wiped ~= keep.wiped then wipe(R.journeyKept) end
	keep.TakeAnswers(A.errands)
	R.stops, R.offered = A.stops, A.offered
	-- A.watched is nil when only the rides were found again.
	R.watched = A.watched or R.watched
	local tick = debugprofilestop()
	local added, removed, changed, moved, why = Keep(R.stops, keep.stops, keep.prints.stops, fresh and A.made or nil)
	local offeredAdded, offeredRemoved, offeredChanged, offeredMoved = Keep(R.offered, keep.offered, keep.prints.offered,
		fresh and A.offeredMade or nil)
	local offeredSame = #offeredAdded == 0 and #offeredRemoved == 0 and #offeredChanged == 0 and not offeredMoved
	for _, stop in ipairs(R.stops) do
		if stop.key == nil then ns.StopKey(stop) end
	end
	for _, stop in ipairs(R.offered or NONE) do
		if stop.key == nil and stop.view then ns.StopKey(stop, "catch") end
	end
	Shy.Clock("route: keeping stops"):Lap((A.keepMs or 0) + debugprofilestop() - tick)
	R.changes = { built = R.built, added = added, removed = removed, changed = changed, moved = moved, why = why,
		same = #added == 0 and #removed == 0 and #changed == 0 and not moved and offeredSame, offeredSame = offeredSame }
	tick = debugprofilestop()
	if not R.changes.same then keep.Ahead() end
	Shy.Clock("route: ahead"):Lap(debugprofilestop() - tick)
	wipe(goalStops)
	for _, stop in ipairs(R.stops) do
		local action = stop.actions and stop.actions[1]
		if stop.shape and action and action.kind == "goal" then goalStops[action.id] = stop end
	end
	if R.journeysOpen then R.Recheck() end
	SAME.Published(A)
	return R.stops
end

-- Skipping a build when nothing changed (see SAME)

-- Reads the current value of everything in SAME.KEY into `k`. J is ShyQuest.lua's record of the build.
function SAME.Read(k, J)
	local stock = ns.Stock
	k.stamp, k.version, k.level = L.stamp, L.version, L.Level()
	k.guide, k.current = G.stamp, G.current or false
	k.continent, k.map, k.north, k.west = W.continent or false, W.map or false, W.north or false, W.west or false
	k.known, k.aloft, k.carried = W.Known() == true, W.aloft == true, ns.Carried() and true or false
	k.fight, k.dead = InCombatLockdown() and true or false, UnitIsDeadOrGhost("player") and true or false
	k.money, k.bags, k.singled, k.following = Shy.Money(), SAME.bags, R.Singled(), ns.Following() and true or false
	k.drops, k.said, k.fresh, k.applies = D.dropsVersion, stock and stock.version or false, Sourced().fresh, SAME.applies
	k.built, k.held, k.reuse = R.built or 0, J.held and true or false, J.reuse and true or false
	k.party = ns.Party and ns.Party.Version() or false
	k.group = GetNumGroupMembers()
	-- The subzone only matters if the guide checks for one.
	k.area = G.readsArea == true and GetSubZoneText() or false
	-- With a timed quest, always build.
	k.timed = false
	for _, entry in ipairs(L.order) do
		if entry.ends then k.timed = true end
	end
end
-- The first name in SAME.KEY whose value differs between a (now) and b (the last build), or nil.
-- `held` and `reuse` let a build keep the last one's choices. Turning one on changes nothing, since that build already
-- made those choices from the same values. Turning one off can.
SAME.LEAN = { held = true, reuse = true }
function SAME.Moved(a, b)
	local lean = SAME.LEAN
	for _, name in ipairs(SAME.KEY) do
		local now, was = a[name], b[name]
		if now ~= was and not (lean[name] and now == true and was == false) then return name end
	end
end
-- True if build J would read the same values as the last one. Call it at the start of every build, since it also notes
-- the values for SAME.Published.
function R.Same(J)
	local k = SAME.next
	SAME.Read(k, J)
	SAME.pending, SAME.unsure = true, W.unsure
	return SAME.sure and not k.timed and SAME.Moved(k, SAME.was) == nil
end
-- After a build is shown: its values become the ones to compare with.
function SAME.Published(A)
	if SAME.pending and A.snap and not A.rides then
		SAME.was, SAME.next = SAME.next, SAME.was
		SAME.was.built = R.built
		SAME.snap = A.snap
		SAME.sure = W.unsure == SAME.unsure and not R.journeysOpen
	else
		SAME.sure = false
	end
	SAME.pending = false
end

-- Two sets of copies: the stops the errands were found with (`route`), and the errands found (`out`). SAME.snap is the
-- last build's set, and the next build writes to the other. `stops` and `lists` are tables to reuse.
SAME.sets = {}
for i = 1, 2 do
	SAME.sets[i] = { n = 0, head = 1, stops = {}, lists = {}, route = {}, out = {} }
	for _, name in ipairs({ "first", "rest", "urgent" }) do SAME.sets[i].out[name] = { n = 0, stops = {}, lists = {}, route = {} } end
end
-- Copies a list's stops into into.route, so later changes to the stops don't affect them.
function SAME.Copy(into, list)
	local n = #list
	for i = 1, n do
		local stop, copy = list[i], into.stops[i]
		if not copy then
			copy = {}
			into.stops[i] = copy
		end
		wipe(copy)
		for key, value in pairs(stop) do copy[key] = value end
		if stop.actions then
			local actions = into.lists[i] or {}
			into.lists[i] = actions
			wipe(actions)
			for j, action in ipairs(stop.actions) do actions[j] = action end
			copy.actions = actions
		end
		into.route[i] = copy
	end
	for i = n + 1, #into.stops do
		wipe(into.stops[i])
		into.route[i] = nil
	end
	into.n = n
end
function SAME.Snap(route, head)
	local set = SAME.sets[1] ~= SAME.snap and SAME.sets[1] or SAME.sets[2]
	SAME.Copy(set, route)
	set.head = head
	return set
end
SAME.Note = SAME.Copy
-- True if `list` has the same errands as the noted ones, showing the same.
SAME.print, SAME.seen, SAME.seenWas = {}, {}, {}
function SAME.Says(out, list)
	if out.n ~= #list then return false end
	local print, seen, seenWas = SAME.print, SAME.seen, SAME.seenWas
	wipe(seen)
	wipe(seenWas)
	for i, stop in ipairs(list) do
		local was = out.route[i]
		if keep.Ident(stop, seen) ~= keep.Ident(was, seenWas) then return false end
		print.n = nil
		keep.Print(was, print)
		if keep.Print(stop, print) then return false end
	end
	return true
end
-- Finds the errands again, over several turns. A.probed becomes true if they're all the same, or false.
function keep.Probe(A, over)
	local set = SAME.snap
	if not A.errands then
		A.errands, A.unsure = {}, W.unsure
		A.route = { unpack(set.route, 1, set.n) }
	end
	local first, rest, urgent = Errands(A.route[set.head], A.route, A.errands, over)
	if not first then return end
	local out = set.out
	A.probed = W.unsure == A.unsure and SAME.Says(out.first, first) and SAME.Says(out.rest, rest) and SAME.Says(out.urgent, urgent)
	-- If not, a full build follows. Count its estimated distances from here.
	if not A.probed then SAME.sure, SAME.unsure = false, W.unsure end
end
-- Returns true when done. R.Kept then says whether the route can stay as it is.
function R.Probe(A, over)
	keep.Enter(A)
	local ok, err = pcall(keep.Probe, A, over)
	keep.Leave(A)
	if not ok then error(err, 0) end
	return A.probed ~= nil
end
function R.Kept(A)
	if not A.probed then return false end
	keep.TakeAnswers(A.errands)
	return true
end
SAME.watch = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }) do SAME.watch:RegisterEvent(event) end
SAME.watch:SetScript("OnEvent", function() SAME.bags = SAME.bags + 1 end)
ns.OnApply(function() SAME.applies = SAME.applies + 1 end)

function keep.Run(A, over)
	local stages = keep.STAGES
	while A.stage <= #stages do
		if stages[A.stage](A, over) then A.stage = A.stage + 1 end
		if over and A.stage <= #stages and over() then return end
	end
end
function R.Assembly(rides)
	local A = { stage = 1, stood = {} }
	if rides and keep.zoned then A.rides, A.stage = true, keep.JOURNEYS end
	return A
end
function R.Assemble(A, over)
	keep.Enter(A)
	local ok, err = pcall(keep.Run, A, over)
	keep.Leave(A)
	if not ok then error(err, 0) end
	return A.stage > #keep.STAGES
end
-- Finishes a build and shows it.
function keep.Whole(A)
	keep.Enter(A)
	local ok, err = pcall(keep.Run, A)
	if not ok then
		keep.Leave(A)
		error(err, 0)
	end
	return keep.Publish(A)
end

function R.Build(A)
	return keep.Whole(A or R.Assembly())
end

-- For when only a journey became known since the last build: finds the rides again and keeps everything else. After a
-- refit there's nothing to start from, so it does a full build.
function R.Rejourney(A)
	A = A or R.Assembly(true)
	if not A.rides then return R.Build(A) end
	return keep.Whole(A)
end

-- After a theme change: updates the colors in the guide steps' text (G.Recolor). R.Recolor returns true if any changed.
function keep.Recolored(list, prints, changed)
	for _, stop in ipairs(list or NONE) do
		if stop.view and ns.Guide.Recolor(stop.view) then
			local print = stop.ident and prints[stop.ident]
			if print then keep.Print(stop, print) end
			stop.version = (stop.version or 0) + 1
			changed[#changed + 1] = stop
		end
	end
end
function R.Recolor()
	if not (ns.Guide and ns.Guide.Recolor and R.stops) then return false end
	local changed, offered = {}, {}
	keep.Recolored(R.stops, keep.prints.stops, changed)
	keep.Recolored(R.offered, keep.prints.offered, offered)
	if #changed == 0 and #offered == 0 then return false end
	R.built = (R.built or 0) + 1
	R.changes = { built = R.built, added = {}, removed = {}, changed = changed, moved = false, same = false, recolored = true }
	return true
end

-- The ident of the errand that leads a list of stops, or nil.
function keep.Leading(stops)
	for _, stop in ipairs(stops) do
		if stop.kind == "errand" then return R.Ident(stop) end
		if stop.kind ~= "fly" then return nil end
	end
end

-- Refitting the errands
-- Finds only the errands again and leaves the other stops, like after looting or a fight. That's much cheaper than a
-- build. s = R.RefitBegin(), then R.RefitStep(s, over) until it returns true, then R.RefitErrands(s) to show it. Or
-- R.RefitErrands() alone, all at once.
-- The rides aren't found again. Leading errands go before the rides to the next stop, and a ride to an errand stays
-- with it or is removed with it.
function R.RefitBegin()
	keep.zoned = nil
	local route, at, rides = {}, {}, {}
	for _, stop in ipairs(R.stops) do
		local toward = stop.kind == "fly" and stop.toward
		if toward and toward:find("^errand ") then
			rides[toward] = rides[toward] or {}
			table.insert(rides[toward], stop)
		elseif stop.kind ~= "errand" then
			route[#route + 1] = stop
			at[R.Ident(stop)] = #route
		end
	end
	local ownFirst, ownLast
	for i, stop in ipairs(route) do
		if stop.kind == "way" or stop.picked then
			ownFirst, ownLast = ownFirst or i, i
		end
	end
	local head = keep.errandHead and at[keep.errandHead] or 1
	if not head or head < 1 then head = 1 end
	if ownLast and head <= ownLast then head = ownLast + 1 end
	local after = keep.errandAfter and at[keep.errandAfter]
	after = after and after + 1 or math.min(#route + 1, head + 1)
	if ownLast and after <= ownLast then after = ownLast + 1 end
	errandsFound = false
	return { route = route, rides = rides, ownFirst = ownFirst, ownLast = ownLast, head = head, after = after, E = {}, spent = 0 }
end

function R.RefitStep(s, over)
	local tick = debugprofilestop()
	local now, later, urgent = Errands(s.route[s.head], s.route, s.E, over)
	s.spent = s.spent + (debugprofilestop() - tick)
	if not now then return false end
	s.now, s.later, s.urgent = now, later, urgent
	return true
end

function R.RefitErrands(s)
	local tick = debugprofilestop()
	if not s then
		s = R.RefitBegin()
		R.RefitStep(s)
	end
	if s.E.answers then keep.TakeAnswers(s.E) end
	local now, later, urgent = s.now, s.later, s.urgent
	local route, rides, ownFirst, ownLast, head, after = s.route, s.rides, s.ownFirst, s.ownLast, s.head, s.after
	if R.Running() then now, later = AREA.none, AREA.none end
	local ahead = AREA.none
	if ownFirst then now, ahead = YourWay(now, route[ownFirst]) end
	for i, stop in ipairs(later) do table.insert(route, after + i - 1, stop) end
	local nowAt = head + ((after <= head) and #later or 0)
	while nowAt > (ownLast or 0) + 1 and route[nowAt - 1].kind == "fly" do nowAt = nowAt - 1 end
	for _, stop in ipairs(now) do
		for _, ride in ipairs(rides[R.Ident(stop)] or AREA.none) do
			table.insert(route, nowAt, ride)
			nowAt = nowAt + 1
		end
		table.insert(route, nowAt, stop)
		nowAt = nowAt + 1
	end
	-- Errands on the way to the player's route go before it and its rides.
	if #ahead > 0 then
		local spot = ownFirst
		while spot > 1 and route[spot - 1].kind == "fly" do spot = spot - 1 end
		for _, stop in ipairs(ahead) do
			for _, ride in ipairs(rides[R.Ident(stop)] or AREA.none) do
				table.insert(route, spot, ride)
				spot = spot + 1
			end
			table.insert(route, spot, stop)
			spot = spot + 1
		end
	end
	for i, stop in ipairs(urgent) do table.insert(route, i, stop) end
	-- If another errand leads now, the rides may be wrong or missing, so do a full build soon.
	local led, leads = keep.Leading(R.stops), keep.Leading(route)
	if led ~= leads then
		local ridden = next(rides) ~= nil
		for _, stop in ipairs(route) do
			if stop.kind == "fly" then ridden = true end
		end
		local first = now[1]
		local far = first and first.north and first.continent == W.continent
			and W.Between(W.north, W.west, first.north, first.west) > R.ERRAND_FLY
		if (ridden or far) and ns.RefreshRoute then ns.RefreshRoute() end
	end
	R.stops = route
	local added, removed, changed, moved = Keep(R.stops, keep.stops, keep.prints.stops, nil, true)
	-- If nothing changed, R.built stays the same, so caches keyed by it stay valid.
	if #added > 0 or #removed > 0 or #changed > 0 or moved then
		R.built = (R.built or 0) + 1
		-- The catch-up steps aren't touched here. offeredSame lets the card redraw only the rows that changed.
		R.changes = { built = R.built, added = added, removed = removed, changed = changed, moved = moved, same = false, offeredSame = true }
	end
	Shy.Clock("route: errands only"):Lap(s.spent + (debugprofilestop() - tick))
	return R.stops
end

local function MeasureOne(stop)
	if stop.kind == "guide" or stop.kind == "fly" then
		if stop.north and stop.continent == W.continent and W.Known() then
			stop.yards = W.WalkTo(stop.north, stop.west)
		end
	elseif stop.map then
		local yards = W.Walk(stop.map, stop.x, stop.y)
		if yards or W.Known() then stop.yards = yards end
	end
end
-- Updates stop.yards without changing the order. Measuring is slow, so it can be done in parts.
--   from, count  which stops to measure, counting through R.stops and then R.offered. All by default
--   most         only the first `most` stops of the route, and none of R.offered
-- Returns the index to go on from, or nil when done.
function R.Measure(from, count, most)
	from = from or 1
	local last = count and from + count - 1 or math.huge
	local stops, offered = R.stops, R.offered
	local route = #stops
	local whole = most and math.min(route, most) or route + #offered
	for index = from, math.min(last, whole) do
		MeasureOne(index <= route and stops[index] or offered[index - route])
	end
	if last < whole then return last + 1 end
	return nil
end

-- Describing a stop

local VERBS = { turnin = "Turn in", pickup = "Pick up" }
-- Where an objective's item comes from, when the objective text doesn't name it.
local FROM = { sells = "Sold by %s", holds = "Found in %s", drops = "Dropped by %s", gives = "From %s",
	reward = "%s gives it for %s", auction = "Buy at auction" }
-- A source as text ("Sold by Narret Shadowgrove"; "Grimbooze Thunderbrew gives it for Thunderbrew"), or nil.
function FROM.Text(source)
	if source and source.how == "auction" then return ns.Stock.Words(source.item) end
	if not source or source.name == "" or not FROM[source.how] then return nil end
	local quest = source.quest and D.Quest(source.quest)
	if quest then return FROM.reward:format(source.name, quest.name) end
	return FROM[source.how]:format(source.name)
end

-- The nearest source of an objective as text, or nil. A vendor within RULES.buyNear goes before nearer sources.
function R.From(id, index)
	local goal = L.Goals(id)[index]
	if not goal or goal.finished then return nil end
	local lists, sources = {}, {}
	for _, token in ipairs(L.Asked(goal)) do GoalPlaces(token, lists, nil, sources) end
	local best, least, sells
	for i, places in ipairs(lists) do
		local source = sources[i]
		local map, _, _, yards = W.Nearest(places)
		if map and source and source.name ~= "" and FROM[source.how] then
			yards = yards or math.huge
			local seller = source.how == "sells" and yards <= RULES.buyNear
			if not best or (seller and not sells) or (seller == sells and yards < least) then best, least, sells = source, yards, seller end
		end
	end
	return FROM.Text(best)
end

-- For a stop that goes for an item its task needs first: "Needs Flawed Power Stone" and "Found in Flawed Power Stones".
-- nil for other stops.
function R.Needs(stop)
	local source = stop.needs or (stop.source and stop.source.needs and stop.source) or nil
	if not source then return nil end
	return "Needs " .. source.needs, FROM.Text(source)
end

-- Text of the first unfinished objective, preferring `index`.
local function NextObjective(id, index)
	local objectives = C_QuestLog.GetQuestObjectives(id) or {}
	local own = index and objectives[index]
	if own and not own.finished and own.text and own.text ~= "" then return own.text end
	for _, objective in ipairs(objectives) do
		if not objective.finished and objective.text and objective.text ~= "" then return objective.text end
	end
end

-- Returns a stop's title, its lines, and where it is ("inside The Deadmines") if a distance wouldn't say enough.
function R.Describe(stop)
	if stop.staged then return stop.title, stop.lines end   -- Staged.lua
	if stop.kind == "guide" then
		-- Title: the step's NPC, else the first open line of the task its position is for.
		local view, lines, title, own = stop.view, {}, nil, nil
		local led = stop.led or view.led
		for _, line in ipairs(view.lines) do
			if not line.done then
				lines[#lines + 1] = Shy.UI.PlainText(line.text)
				title = title or lines[#lines]
				if led and line.of == led then own = own or lines[#lines] end
			end
		end
		if #lines == 0 then lines[1] = "Step " .. view.step.index end
		local who = view.who
		if stop.led then who = stop.who end
		return who or own or title or lines[1], lines
	end
	if stop.kind == "zone" then
		local zone = stop.zone
		return zone.name, { Z.Summary(zone), "Start with " .. zone.hub.thing.name },
			not stop.yards and "On another continent" or nil
	end
	if stop.kind == "fly" and stop.ferry then
		local lines = { ("%s, %s"):format(RIDE.places[stop.ferry] or RIDE.places.boat, stop.from) }
		if stop.aloft then
			local minutes = math.max(1, math.floor(stop.aloft / 60 + 0.5))
			lines[2] = (stop.timed and "%d min with the wait" or "About %d min with the wait"):format(minutes)
		end
		local where = not stop.yards and stop.continent ~= W.continent and W.MapName(stop.map) or nil
		return (RideLook(stop.ferry)) .. " to " .. stop.fly, lines, where
	end
	if stop.kind == "fly" then
		return "Fly to " .. stop.fly, { stop.who and ("%s, %s"):format(stop.who, stop.from) or ("Flight master in " .. stop.from) }
	end
	if stop.kind == "errand" or stop.kind == "way" then
		return stop.title or stop.who or "Something to do", stop.lines or {}
	end
	local first = stop.actions[1]
	local title = stop.who or first.title
	local lines = {}
	for _, action in ipairs(stop.actions) do
		if action.kind == "goal" then
			lines[#lines + 1] = NextObjective(action.id, stop.objective) or "Continue this quest"
			local from = FROM.Text(stop.source)
			if from and #stop.actions == 1 then
				if stop.source.needs then lines[#lines + 1] = "Needs " .. stop.source.needs end
				lines[#lines + 1] = from
			end
		elseif action.failed then
			lines[#lines + 1] = "Failed: abandon and retake " .. action.title
		elseif action.held then
			lines[#lines + 1] = "Start " .. action.title .. " from your bags"
		elseif action.item then
			local item = C_Item.GetItemNameByID(action.item) or (D.Item(action.item) or {}).name or "an item"
			local how = action.from == "o" and "Holds " or action.from == "v" and "Sells " or "Drops "
			lines[#lines + 1] = ("%s%s%s: starts %s"):format(how, item,
				action.chance and (" (" .. action.chance .. "%)") or "", action.title)
		elseif stop.who then
			lines[#lines + 1] = VERBS[action.kind] .. " " .. action.title
		else
			lines[#lines + 1] = "Ready to turn in"
		end
	end
	local where
	if stop.dungeon then
		where = "inside " .. (D.DungeonName(stop.dungeon) or "a dungeon")
	elseif stop.map and stop.map ~= W.map and not stop.yards then
		where = W.MapName(stop.map)
	end
	return title, lines, where
end

-- Pointing at a stop

-- Points the arrow at a stop. Doesn't use the game's map pin, which would cover the stop's mark and take its clicks.
-- For `owner` and `release`, see A.Let in Arrow.lua.
local function Waypoint(stop, owner, release)
	if stop.map and ns.Arrow and ns.Arrow.ToStop then ns.Arrow.ToStop(stop, owner, release) end
end

-- The action whose quest R.Go adds to the player's route: the first one already in the log, or else the first. nil for
-- a stop without quests.
function R.PickOf(stop)
	local actions = stop and stop.actions or {}
	for _, action in ipairs(actions) do
		if action.kind ~= "pickup" then return action end
	end
	return actions[1]
end

-- Makes an errand lead the route until it's done. With `taken` false, stops that. The errand's waypoint goes with it,
-- and if the player removes the waypoint, the errand stops leading too.
function R.Take(stop, taken)
	if not (stop and stop.kind == "errand") then return end
	local id = stop.errand
	local owner = "errand:" .. tostring(id)
	if taken ~= false then
		R.errandLed = id
		if stop.map then
			Waypoint(stop, owner, function()
				if R.errandLed == id then
					R.errandLed = nil
					ns.Refresh()
					if ns.ApplyPins then ns.ApplyPins(true) end
				end
			end)
		end
	else
		if R.errandLed == id then R.errandLed = nil end
		if ns.Arrow and ns.Arrow.Let then ns.Arrow.Let(owner) end
	end
	ns.Refresh()
	if ns.ApplyPins then ns.ApplyPins(true) end
end

-- What you chose to go to outside of your guide and Plan.lua's route: returns a function that undoes it, or nil.
-- `leading`: only an errand that leads the route now.
function R.LetGoChosen(leading)
	local heading = R.Heading()
	local errand = heading and heading.kind == "errand" and not heading.urgent and heading or nil
	local led = R.errandLed
	if led and (not leading or errand and errand.errand == led) then
		return function() R.Take({ kind = "errand", errand = led }, false) end
	end
	if errand and errand.yours and errand.letGo then return errand.letGo end
	if leading then return nil end
	if R.pinnedZone then
		return function()
			R.pinnedZone = nil
			if ns.Arrow then ns.Arrow.Back() end
			ns.Refresh()
			if ns.ApplyPins then ns.ApplyPins(true) end
		end
	end
	-- A quest you super-track comes first, even one your guide doesn't have.
	if ns.Following() and heading and heading.kind ~= "guide" and heading.chosen and R.Singled() ~= 0 then
		return function()
			ns.char.singled = nil
			Shy.Waypoint.Quest(0)
			ns.Refresh()
			if ns.ApplyPins then ns.ApplyPins(true) end
		end
	end
	return nil
end

-- What R.Go would do with a quest or zone stop:
--   "heading"  only point the arrow, since the route already leads there
--   "mine"     take it off the player's route
--   nil        add it to the player's route
-- ns.GoWords is the label for that, for menus and buttons.
function R.Going(stop)
	if not stop then return nil end
	if stop.kind == "zone" then return stop.chosen and "mine" or nil end
	local action = R.PickOf(stop)
	local mine = stop.chosen == true or (action ~= nil and ns.Plan ~= nil and ns.Plan.Picked(action.id) ~= nil)
	if mine then return "mine" end
	return stop == R.Heading() and "heading" or nil
end
function ns.GoWords(stop)
	return R.Going(stop) == "mine" and ns.SAY.untake or ns.SAY.take
end

-- Runs when a stop is clicked. A quest is put first on the player's route (Plan.lua), or taken off if it's already
-- there. A zone is chosen, or not anymore. The first stop, guide steps, rides and errands only point the arrow, or call
-- the errand's click().
function R.Go(stop)
	if stop.kind == "guide" then
		local tracked = false
		for _, action in ipairs(stop.actions) do
			if action.kind ~= "pickup" and L.Has(action.id) then
				-- `quiet`: point the arrow there without singling the quest out.
				if ns.char.singled ~= action.id then quiet = action.id end
				Shy.Waypoint.Quest(action.id)
				tracked = true
				break
			end
		end
		if not tracked and stop.x then Waypoint(stop) end
		return
	end
	if stop.kind == "fly" then
		if stop.map then Waypoint(stop) end
		return
	end
	if stop.kind == "errand" or stop.kind == "way" then
		if stop.click then stop.click() elseif stop.map then Waypoint(stop) end
		return
	end
	if stop.kind == "zone" then
		if stop.chosen then
			R.pinnedZone = nil
		else
			R.pinnedZone = stop.zone.map
			Shy.Waypoint.Quest(0)
			Waypoint(stop)
		end
		ns.Refresh()
		return
	end
	R.pinnedZone = nil
	local action = R.PickOf(stop)
	if not action then return end
	-- mine: its stop on the player's route. The arrow's target is then removed together with it.
	local function Point(mine)
		if action.kind ~= "pickup" then
			quiet = action.id
			Shy.Waypoint.Quest(action.id)
		elseif mine then
			Waypoint(stop, ns.Plan.Owner(mine), function() ns.Plan.Unpick(action.id) end)
		else
			Waypoint(stop)
		end
	end
	local picked = ns.Plan and ns.Plan.Picked(action.id)
	if stop == R.Heading() and not stop.chosen and not picked then
		Point()
		return
	end
	if stop.chosen or picked then
		if ns.Plan then
			ns.Plan.Unpick(action.id)
			if stop.picked then ns.Plan.Unpick(stop.picked.quest) end
		end
		ns.char.singled = nil
		Shy.Waypoint.Quest(0)
	elseif ns.Plan and stop.map and stop.x then
		if R.Aside(action.id) then SetAside()[action.id] = nil end
		-- The position and names are for when the route has no stop for this quest.
		local where = stop.who and W.MapName(stop.map) and (stop.who .. ", " .. W.MapName(stop.map)) or stop.who
		ns.Plan.Pick(action.id, { map = stop.map, x = stop.x, y = stop.y, title = action.title or R.Describe(stop), where = where },
			action.kind == "pickup")
		local first = ns.Plan.List()[1]
		if first and first.quest == action.id then Point(first) end
	else
		-- No position, like inside a dungeon. It can't be on the player's route, so single it out.
		Choose(action.id)
	end
	ns.Refresh()
end

-- Forgetting kept journeys
-- They're wrong once a flight point is learned ("flights"), the player gets water walking or slow fall ("moves"), the
-- roads setting ("roads") or the player's speed changes ("pace"), or ShyWay is switched on or off ("way"). Then those
-- that can change the route's stops also build it again. So does dying or coming back, which is sent as "moves".
R.wasDead = false   -- whether the player was dead at the last "moves"
Shy:On("SHY_TERRAIN", function(why)
	if why == "flights" or why == "moves" or why == "roads" or why == "pace" or why == "way" then R.Forget() end
	local died = false
	if why == "moves" then
		local dead = UnitIsDeadOrGhost("player") == true
		died, R.wasDead = dead ~= R.wasDead, dead
	end
	if died or why == "flights" or why == "pace" or why == "way" then ns.RefreshRoute() end
end)
-- They're also wrong after a loading screen or a teleport. The position is checked once a second for that.
R.LEAP = 500      -- yards moved in that second that mean a teleport
R.forgotten = 0   -- counts R.Forget calls, so other files can check whether their caches are out of date (Hearth.lua)
function R.Forget()
	R.forgotten = R.forgotten + 1
	wipe(R.journeyKept)
	keep.wiped = keep.wiped + 1
	if W.ForgetNearest then W.ForgetNearest() end
end
do
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(watch)
	watch:SetScript("OnEvent", R.Forget)
	-- Only checked while moving, and once after. Shy.Moving() is also true for a teleport.
	local lastN, lastW, lastC, looking, Again
	local Look = Shy.Clocked("route: a leap looked for", function()
		local n, w, c = W.north, W.west, W.continent
		if n and lastN and (c ~= lastC or W.Between(n, w, lastN, lastW) > R.LEAP) then R.Forget() end
		lastN, lastW, lastC = n, w, c
	end)
	-- Not during a flight, which moves that fast too. It starts over after landing.
	function Again()
		if ns.Flying() then
			lastN, looking = nil, false
			return
		end
		Look()
		if Shy.Moving() then
			C_Timer.After(1, Again)
		else
			looking = false
		end
	end
	local function Moving(moving)
		if moving and not looking then
			looking = true
			C_Timer.After(1, Again)
		end
	end
	Shy:On("SHY_MOVING", Moving)
	ns.OnFlight(function() Moving(Shy.Moving()) end)
end
