-- The route: an ordered list of stops (R.stops) that the card, arrow and map pins all read.
-- A stop is a turn-in, a pickup or the nearest place to work on a quest, ordered nearest-first.
-- A singled-out quest leads; a followed guide's live steps lead as kind "guide"; other kinds are
-- "zone" (suggestions when little is in reach), "fly" (a ride on the way: a flight, a boat, a zeppelin, the
-- tram or a portal, WithJourneys)
-- and "errand" (R.AddErrand).
-- Positions of quests in the log come from the client where it knows them; the data fills in the rest.

local ADDON, ns = ...
local T = ns.T
local D, W, L, Z, G = ns.Data, ns.World, ns.Log, ns.Zones, ns.Guide

local R = {}
ns.Route = R

R.stops = {}
R.offered = {}               -- catch-up steps that are off the way: stops, but not on the route (GuideStops)
R.watched = {}               -- quests whose creature ShyScanner watches for: on the card, not on the route (stop.watched)
-- Why an earlier guide step is offered again (Guide.lua, Catchup), for the card and tooltips.
ns.CATCH_WHY = {
	carried = "Optional: you passed this one earlier.",
	ahead = "Optional: a later step needs it.",
	easy = "Optional: close by and worth it.",
	dungeon = "For a dungeon you can run now.",
	leaving = "Your guide won't be back in this zone, so this is your last chance.",
}
local UNITS = 10000
-- What goes before the guide's own step, and when the order holds (yards, unless said).
local RULES = {
	atHand = 4,  -- with fewer steps than this in reach, suggest zones
	handInReach = 1500,  -- yards: a turn-in this near goes before a guide's grind
	handInNear = 600,  -- ... and this near before a guide step with no position
	workReach = 200,  -- an objective this near goes before the guide's step
	ownReach = 150,  -- a class quest this near is picked up before the guide's step
	onTheWay = 300,  -- yards a stop may add to the walk to the guide's step and still be on the way
	inPassing = 60,  -- ... and an objective the guide has a step for among its next few: only in passing
	stay = 1.3,  -- a stop that led stays first until it is this much farther than the nearest
	atWork = 90,  -- yards: within this of the objective being worked on, it keeps the lead (stops flip-flopping between mixed mobs)
	buyNear = 1000,  -- yards: a vendor this near is where a quest item is bought
	grindReach = 3000,  -- instead of a grind: a quest to pick up, work on or turn in this near
	untangle = 14,  -- stops from the head of the route whose order is straightened out
	ownHere = 40,  -- yards: an errand this near is done before your own route's first stop (YourWay)
	ownWay = 60,  -- ... and one that adds no more than this to the walk to it
	above = 2,  -- ... when it is no more than this many levels above the player
	shop = { sells = true, auction = true },  -- how a place gives a thing you pay for there: someone to go to, never ground
	house = "the auction house",  -- what an auctioneer's list is named for: any of them will do
}

-- The singled-out quest

-- The client super-tracks every newly accepted quest on its own, and keeps that across a reload,
-- so the player's choice is stored when made (ns.char.singled) and never read off the arrow.
local AUTO = 1               -- seconds within which super-tracking after an accept counts as the client's
local took, pointed = {}, {} -- quest -> when it was accepted, and when it was last super-tracked
local ours = {}              -- quest -> when we restored super-tracking to it (R.Repoint)
local quiet                  -- quest super-tracked only to show the way (R.Go): not a choice
local lost, lostAt           -- the choice in force when super-tracking was last cleared, and when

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
			-- Our own restore (R.Repoint): no choice changed.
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

-- A choice made on the card or the map.
local function Choose(id)
	quiet = nil
	ns.char.singled = id
	Shy.Waypoint.Quest(id)
end

-- Restores super-tracking after the watch list was reordered, keeping any choice on it.
function R.Repoint(id)
	if lost == id and GetTime() - lostAt <= AUTO then ns.char.singled = id end
	-- (Marked ours as it is set: in a fight with the map open that waits, Shy.Waypoint.)
	Shy.Waypoint.Quest(id, function() ours[id] = GetTime() end)
end

-- Finding places

-- The nearest usable quest giver or ender.
local function NearestGiver(tokens)
	local best
	for _, token in ipairs(tokens) do
		if token.kind == "n" or token.kind == "o" then
			local thing = D.Thing(token.kind, token.id)
			if thing and (token.kind == "o" or L.Friendly(thing)) then
				-- A patrolling NPC has several places: the key keeps the chosen one steady.
				local map, x, y, yards, dungeon = W.Nearest(thing.places, "who" .. token.kind .. token.id)
				if map and (not best or (yards or math.huge) < (best.yards or math.huge)) then
					best = { thing = thing, kind = token.kind, map = map, x = x, y = y, yards = yards, dungeon = dungeon }
				end
			end
		end
	end
	return best
end

-- Which of a quest's givers or takers (`tokens`) this character goes to: the nearest it can use, else the
-- first it can use (where the nearest can't be told), else the first of any kind (a start item). A quest
-- both sides have lists each side's own person: the other side's is never the one.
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

-- Nearest source of an item that starts a quest: { thing, from = "n" drops | "o" holds | "v" sells,
-- item, chance, map, x, y, yards, dungeon }. Only sources that can be counted on (D.Sure): a long-shot
-- drop or a rare spawn is no trip to make, so an item with nothing better is no stop until it drops
-- (L.Carried), and the creature's hover says what it may drop meanwhile.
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
-- An available quest is a stop only if it isn't far above the player and its XP beats grinding
-- for the time its trip (giver, each objective, ender) takes. Others keep their map pin.

local TRIP = {
	hard = 2,  -- a quest more than this many levels above the player is left for later: what it sends you to
	           -- fight is about its level, and three above is no fight to send anyone to (RULES.above)
	long = 5000,  -- yards: too far for a quest of unknown XP
}
-- Yards a minute the character covers of a trip (Shy.Way.Pace: on foot, or riding once they ride).
function TRIP.Walk() return Shy.Way.Pace() * 60 end
local trips = {}             -- quest .. giver -> yards, or false for one that leaves the continent

-- Nearest of `lists` of places to a world point: yards, north, west.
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

-- Yards a quest takes from its giver; nil when part of it is on another continent.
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

-- XP a minute from grinding, estimated conservatively.
local function Fighting()
	return 45 + 5 * L.Level()
end

-- Returns true, or false, reason, and "level" when the reason is the quest's level.
function R.Worth(quest, giver)
	if quest.level > L.Level() + TRIP.hard then return false, "Level " .. quest.level .. ": too high for now", "level" end
	-- An escort through elites your level or higher waits until you outlevel them (Escort.Perilous).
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
	-- A quest that unlocks others is worth it regardless.
	if pays < trip / TRIP.Walk() * Fighting() and not L.Opens(quest) then
		return false, ("About %s of travel for %d XP"):format(W.Yards(trip), pays)
	end
	return true
end

function R.WorthOffer(quest)
	return R.Worth(quest, NearestGiver(quest.starts))
end

-- Catching up a chain: a quest whose earlier quests aren't done (L.Owed) is worth going back for when those and
-- the quest itself pay at least what fighting would in the time they take. Only a chain that reaches back below
-- the player's level is weighed: one that pays its full XP is the guide's own way on.
local CATCH_MINUTES = 2      -- each quest's talk, fights and hand-in, besides its walk
local catching = { key = nil }

-- XP and minutes a quest takes; nil XP when the data doesn't say.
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
		-- (XP the data doesn't give: not judged.)
		worth = pays == nil or pays >= minutes * Fighting()
	end
	catching[quest.id] = worth
	return worth
end

-- Appends to `out` each list of places a goal can be worked on. `ground`: actual spawn points
-- (D.Ground) instead, for shading the map. `from`: filled with from[n] = { name, id,
-- how = "kill" | "use" | "sells" | "holds" | "drops" | "gives", quest } for out[n].
-- A creature listed with no drop chance that gives or takes quests hands the item over (a quest's
-- reward, or a word with them): "gives", never something to kill. Where the item is had only as the
-- reward of a quest they take (item.given), `quest` is that quest. With that quest in your log and not done,
-- they're left out, unless `owed`.
-- `needs`: the list is of an item the quest needs and doesn't count, by its name.
-- An item's lists say which item (`item`). One bought at auction (R.Bought) has the auctioneers' places and no
-- others: how = "auction", id the auctioneer, `count` how many are still to buy. `farmed`: where it is fought
-- for or found, whatever is bought (what farming it would take is reckoned from those).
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

-- (What a call works out on the way is kept here, not made anew: GoalPlaces never calls itself. A `from` with
-- `pooled` set has its records filled again in place: one that is only read before the next call, Effort's.)
local GP = { found = {}, n = 0, NONE = {}, depth = 0, pools = {}, DEEPEST = 8, steep = { lists = {}, from = { pooled = true } } }
-- chance: the percent of kills an item drops from, where the data says.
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
function GP.Stands(how, chance) return how ~= "drops" or not GP.measured or (chance ~= nil and chance > 0) end
-- One way to the item, noted in `found` (six to a way: thing, how, chance, quest, above, ranked).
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

-- (also: the same lists' spawn points, into a list of its own: one call for both.)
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
			-- Bought at auction: the auctioneers are where it is had.
			local bought, count = false, nil
			if item.hands and not every and not farmed then
				bought, count = R.Bought(item.id)
				-- (What it reckons may ask for places of its own.)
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
			-- A dropper the data gives no chance for, where others of the item have one, is taken to drop it as
			-- seldom as the least of those: a guess must not make it the quickest way to the item.
			local least
			for _, source in ipairs(item.sources) do
				if source.chance and (not least or source.chance < least) then least = source.chance end
			end
			-- Every source, not only the best dropper: the nearest one is where to go. But not a creature three or
			-- more levels above the player while anything in reach gives it: however often it drops it, it is no
			-- place to fight (with none in reach, all stay: the quest is too high for now, and the route says so).
			-- Nor an elite, a rare or a boss while an ordinary one drops it (a rare stands up again a day after it
			-- falls).
			GP.n, GP.near, GP.known = 0, false, false
			-- What is in reach (ordinary, and no more than RULES.above over the player) stands in for those too
			-- high by their level whatever is known of its chance, wherever it stands (`near`): it is listed as
			-- giving the thing, and the others can't be fought at all. (Kept where they stand nearer, they win:
			-- a 38 among the Badlands' Buzzards was sent to its Giant Buzzards, and with those out, to the Black
			-- Slayers of the Blasted Lands.) For an elite, a rare or a boss it stands in only where it is known
			-- to drop the thing (`known`): a chance measured, however small, where any dropper has one. One
			-- listed with no chance is a guess, and a guess sends nobody away from a fight they can have:
			-- Teremus the Devourer stays for the sphere no ogre is measured dropping, once he is in reach.
			GP.measured = false
			for _, source in ipairs(item.sources) do
				if source.kind == "n" and source.chance then GP.measured = true end
			end
			local found = GP.found
			for _, source in ipairs(item.sources) do
				local thing = D.Thing(source.kind, source.id)
				-- (Not a vendor seen with none left, or not to sell it: Stock.lua.)
				local out = source.kind == "v" and ns.Stock ~= nil and ns.Stock.Out(source.id, item.id)
				if out and GP.watch and ns.Stock.OutUntil then
					local back = ns.Stock.OutUntil(source.id, item.id)
					if back and (not GP.watch.back or back < GP.watch.back) then GP.watch.back = back end
				end
				if thing and not out and (source.kind ~= "v" or L.Friendly(thing)) and not (source.kind == "n" and D.Dropless(source.id, item.id)) then
					local gives = source.kind == "n" and not source.chance and (thing.gives or thing.takes) ~= nil
					local how = source.kind == "v" and "sells" or source.kind == "o" and "holds" or gives and "gives" or "drops"
					local reward = gives and RewardOf(item, source.id) or nil
					-- Their quest in your log and not done: they can't hand it over yet. That quest's own stops are the way,
					-- and its hand-in is where you get it. (`owed`: kept, for what that quest still costs.)
					local entry = reward and not owed and L.entries[reward]
					if not (entry and not entry.complete) then
						-- (A creature is in reach by its level whatever it is said to give; only a shop is not fought.)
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
			-- (Let go of what it found: the creatures are the data's, and kept here they would stay.)
			for i = 1, GP.n do found[i] = false end
			GP.n = 0
		end
	end
end

-- How high what a stop's work is done on stands, when that is a fight out of the player's reach: a creature three
-- or more levels above them (RULES.above), by the higher of the levels it comes in. nil for what is in reach, and
-- for someone to talk to: one of the player's own side alone, or one who gives or takes quests (the data has a
-- goal to "speak with" someone as a creature like any other, and Tirion Fordring is 61), or one the quest only
-- sends you to (D.Visits: a guard to stand by is no fight).
local function Steep(source, quest)
	if not source or not source.id or (source.how ~= "kill" and source.how ~= "drops") then return nil end
	if source.how == "kill" and D.Visits(quest, source.id) then return nil end
	local npc = D.Npc(source.id)
	if not npc or (npc.maxLevel or 0) <= L.Level() + RULES.above then return nil end
	if npc.gives or npc.takes or (npc.side ~= "" and npc.side == L.Side()) then return nil end
	return npc.maxLevel
end
-- (Where such a stop leads all the same, nothing else being left to do, the card's leading row says what it is.)
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, function(stop)
	if stop.steep then return ("Level %d fight: %d above you"):format(stop.steep, stop.steep - L.Level()) end
	-- (A camp worked now with one too high among it: SteepAt.)
	if stop.later then return ("Leave %s for later: level %d"):format(stop.later.name, stop.later.level) end
end)
-- A fight at spots shared with creatures nothing asks for (Index.lua, I.Rivals): kill those too.
table.insert(ns.cardNotes, function(stop)
	local source = stop.source
	if not source or not source.id or (source.how ~= "kill" and source.how ~= "drops") then return nil end
	local I = ns.Index
	if not (I and I.Rivals) then return nil end
	local rivals, wanted = I.Rivals(source.id), D.Npc(source.id)
	if not (rivals and wanted) then return nil end
	-- (One kind is named on the line; the hover names them all.)
	local kinds = I.Kinds(rivals)
	return { text = #rivals == 1 and ("Kill %s too"):format(kinds) or "Kill the others here too", tip = { title = "Shared spawns",
		text = ("%s share these spots with %s. Kill those too. Each one frees a spot for yours."):format(Shy.Plural(wanted.name), kinds) } }
end)

-- Areas
-- A thing's spawns stand in areas, as the map circles them: spawns within AREA.link yards of one
-- another are one area. Kills, loot and gathering are done anywhere in an area, so the stop for
-- them stands at the heart of the best camp, not on one spawn picked out of the lot:
--   * a camp is where the spawns are thick (Camps): its heart the spawn with the most others round
--     it, and no two hearts of an area nearer than AREA.camp. A long area (spawns strung along a road)
--     has several, a lone spawn is one of its own. On the game's own area, the camps are of the data's
--     spawns on it, or its middle where it has none;
--   * the best camp is the one where what is asked is had soonest (Takes): the walk there, and where
--     it has fewer than are asked, the wait for them to stand again (beyond what the thickest camp of
--     the same would take: each of a step's tasks is done in the end, so the one quick to do is no
--     reason to go to it first). A lone spawn by the quest giver loses to a camp down the road; one
--     kill left, it wins;
--   * standing on an area's ground (as the map draws it), the work is done there (`among`: the card
--     and the arrow then show that instead of a way), with the thickest of its camps near (AREA.stay)
--     reckoned as where the player is; unless a camp of the same elsewhere costs under half of
--     staying (AREA.leave): one spawn underfoot is no place to wait for ten;
--   * walking from one camp to another, the first is kept until the player is past halfway
--     (AREA.better), so the way does not flip between two that are about as good.
-- Where the game has an area of its own for a quest, that is the ground (Ground.Known).
-- Not everything asked for is ground: an objective found only at exact places (Exact, Pinned: three
-- valves round a console, a wardrobe, a creature with a name) is a spot to be led to, to the yard,
-- like someone to talk to. Its stop never says the thing is "here" and puts the arrow away, and the
-- game's area doesn't stand in for it.
local AREA = { link = 300,   -- yards: spawns this near one another are one area
	cellsPerLink = 1.5,      -- (cells this many to a link: any two spawns in one are within a link, Areas)
	radius = 40,             -- yards: a spawn's ground reaches this far round it (Ground.lua's RADIUS)
	better = 0.85,           -- another camp wins once its total cost is under this share of the kept one's
	heart = 120,             -- yards: the spawns this near one count toward how thick the work is round it
	camp = 150,              -- yards: a camp is worked this far round its heart, and hearts stand this far apart
	respawn = 300,           -- seconds before a spawn killed or picked stands again
	stay = 450,              -- yards: standing on an area's ground, its camps this near are where the player is
	leave = 0.5,             -- ... and a camp of the same elsewhere leads once it costs under this share of staying
	walked = 3,              -- the cheapest camps whose way over the ground is asked for (W.Walked)
	none = {} }              -- (an empty square, read and never written)
-- What a second's work or waiting is worth in yards of the way there: the character's pace (Shy.Way.Pace: a
-- runner's, or their mount's once they ride, when a longer way round is worth more of a wait).
-- (Asked at every weighing: kept until the ground says the pace changed, or the way is another's.)
function AREA.Stride()
	local way = Shy.Way
	if not AREA.pace or AREA.paceOf ~= way then AREA.pace, AREA.paceOf = (way.Pace()), way end
	return AREA.pace
end
Shy:On("SHY_TERRAIN", function() AREA.pace = nil end)
-- (Seconds a kill takes, and a thing used, picked up or bought; kills an item is reckoned at, at most.
-- What work takes, below, reckons with the same.)
-- What a goal costs: seconds, and how many of a thing.
local EFFORT = {
	fight = 45,
	handle = 20,
	most = 40,
	-- What work takes
	-- Seconds to do what an objective asks, for whoever weighs time ahead (Hearth.lua): how many are
	-- still needed; a kill at EFFORT.fight seconds, a thing used or picked up at EFFORT.handle; the way from one
	-- to the next, which is how far apart the spawns stand, EFFORT.crowd times as long because others are
	-- after the same ones; and for an item that drops, as many kills as its chance asks for, EFFORT.most
	-- at most (EFFORT.fight, EFFORT.handle and EFFORT.most stand with the areas, above). The quickest of an objective's
	-- sources is the one reckoned with.
	crowd = 1.5,  -- times as long to find the next one, with other players about
	asked = 8,  -- how many a quest not in the log is taken to ask of each (one of a creature that stands alone)
	stride = 7,  -- yards a second on foot (from one spawn to the next nobody rides)
	apart = 300,  -- yards from one spawn to the next, at most: farther is another place
}
-- Seconds a kill takes you: by your level and class where the data has it, else EFFORT.fight.
function EFFORT.Fight()
	return D.KillSeconds(L.Level(), L.Class()) or EFFORT.fight
end

-- What getting `left` of what a list's spawns give asks for: { need = how many of them, each = seconds
-- a one }. As many as are left; for an item that drops, as many kills as its chance asks for.
local function Asks(how, chance, left)
	local need = math.max(1, left or 1)
	if how == "drops" then need = math.min(EFFORT.most, need / (math.max(1, chance or 100) / 100)) end
	local fight = how == "kill" or how == "drops" or how == "loot"
	return { need = need, each = fight and EFFORT.Fight() or EFFORT.handle, fight = fight }
end

-- Seconds to get `need` from a camp of `supply` spawns at `each` seconds a one: the camp once over,
-- then each as it stands again, or as fast as they fall where that is slower.
local function Takes(supply, need, each)
	supply = math.max(1, supply)
	if need <= supply then return need * each end
	return supply * each + (need - supply) * math.max(each, AREA.respawn / supply)
end
local areaSets = setmetatable({}, { __mode = "k" })   -- a thing's spawns -> their areas, on areasOn
local areasOn                -- the continent those are on
local stood, standing = {}, 0   -- by key: the choice kept ({ ground, area, spot }), and how many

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

-- A thing's spawns on the player's continent, in areas: .n of them (north, west, map, x, y), .area[i]
-- the area spawn i is in, .areas how many areas, .radius how far a spawn's ground reaches.
--   on: a continent to build them on instead (reuses AREA.tempSet for R.CampsOf).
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
	-- Joined through cells small enough that any two spawns in one are within a link of each other: a cell is one
	-- area at once, and two cells near enough are joined at the first pair of theirs within a link.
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

-- Whether the data has spawns of a thing on the player's continent. Where it has, they are the ground:
-- the game's own area for a quest is a rough shape round them, often far wider than where anything
-- stands, and stands in only for what the data knows no spawns of (Ground.lua's Prepare does the same).
local function Spawned(ground)
	return ground ~= nil and Areas(ground).n > 0
end

-- Whether a place is on an area's ground: within a radius of one of its spawns, as the map's outline
-- runs (Ground.lua, "Outlines").
local function OnGround(set, area, north, west)
	local reach = set.radius ^ 2
	for i = 1, set.n do
		if set.area[i] == area and (set.north[i] - north) ^ 2 + (set.west[i] - west) ^ 2 <= reach then return true end
	end
	return false
end

-- The area of `set` whose ground a place is on (that of its nearest spawn within a radius), or nil.
-- Looks only at the spawns in reach, through squares a radius wide (set.squares, made once).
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

-- Where the work is thick on a set's ground: its camps, a list of { map, x, y, north, west, area, dense,
-- supply, members, middle }, with camps.Count(area, north, west): how many of its spawns stand within
-- AREA.camp of a place. A camp's heart is its spawn with the most others round it (dense: each within
-- AREA.heart yards counting less the farther it is; alone, 1), taken densest first, and none within
-- AREA.camp of another of its area's; supply is how many stand within AREA.camp of the heart, members
-- the set's spawns that are the camp's ground (those within AREA.camp; on the game's own area, all of it).
--   inner: other spawn lists that say where on the ground the work is (on the game's own area, the
--   data's spawns of what it asks for): the camps are then of those on the area, and an area with
--   none of them on it has its middle for its one camp, as thin as one spawn.
-- Worked out once for each set and inner.
AREA.campScratch = {
	c = { n = 0, north = {}, west = {}, map = {}, x = {}, y = {}, area = {} },
	near = {}, wide = {}, dense = {}, order = {}, taken = {}, pool = {}, out = {}, outPool = {},
}
function AREA.CampsByDense(a, b)
	local d = AREA.campScratch.dense
	if d[a] ~= d[b] then return d[a] > d[b] end
	return a < b
end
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

-- campsOnly: true for R.CampsOf, which needs only camp coords and supply (no members, no Count closure,
-- no caching on set.camps; reuses AREA.campScratch.out).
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
		-- Without `inner`, candidates are identical to `set`.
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
		-- On the game's own area its whole ground is each camp's, and an area with nothing on it has
		-- the spawn of its own nearest its middle.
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
	made.most = 1                -- the most any camp of the set has
	for _, one in ipairs(made) do made.most = math.max(made.most, one.supply) end
	-- (Round's own look, counted where it stands: asked at every weighing, it makes nothing.)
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

-- How many of a set's spawns are worked from a place on its ground: those round it, or the thickest
-- of its camps near it (AREA.stay: all one ground, gone about without being led). 0 off its ground.
--   area: the area whose ground it is, where known.
local function Supply(set, camps, north, west, area)
	area = area or AreaAt(set, north, west)
	if not area then return 0 end
	local most = camps.Count(area, north, west)
	for _, camp in ipairs(camps) do
		if camp.area == area and (camp.north - north) ^ 2 + (camp.west - west) ^ 2 <= AREA.stay ^ 2 then most = math.max(most, camp.supply) end
	end
	return most
end

-- How long what a list's spawns give takes at its thickest camp (Takes), in seconds: nil with none of its
-- spawns on this continent. Several lists that give one thing (creatures that drop one item) are weighed by
-- it against one another: a common creature dropping it 1 in 20 beats a nearer one dropping it 1 in 100,
-- and a lone rare (one camp of one, the wait for it to stand again each time) beats a camp only when it
-- really is quicker.
--   Yields(lists, solid, inner, asks, groups): by list, the yards (as walking) its work takes over the best
--   of its group's (groups: by list, what it gives; lists with none are 0). Ground and the fights and loot at
--   exact places alike (two Fey Dragons and a rare among them are each a spawn or two, and the rare drops it 1 in
--   100); not someone to buy from or talk to.
local function Base(ground, inner, ask)
	local set = Areas(ground)
	if set.n == 0 then return nil end
	ask = ask or AREA.defaultAsk
	return Takes(Camps(set, inner).most, ask.need, ask.each)
end
-- (Its tables are written over at each call: what it says is read before the next.)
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
		-- (Of what is not ground, only work at exact places: the fights and loot there. Someone to buy it from or
		-- talk to is no work of that kind, and is weighed by the walk alone, as ever.)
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

-- Where to stand a stop for what is found at any of `lists` (each a thing's spawns, as D.Ground has
-- them): { map, x, y, yards, list = which of them, among = the work is done where the player stands,
-- on = the player stands on the ground of the area it is in, areas = how many areas there are to
-- choose from, set, area }. nil with none of them on this continent.
-- Ground is stood on at the best camp's heart (Camps, Takes); someone or somewhere at the nearest spot.
--   key: what the choice is kept under.
--   solid: by list, true where its spawns are ground to stand on (kills, loot, gathering). The others
--   are people and places: a spot each, never stood "in", and gone to once nearer than any ground.
--   inner: by list, the spawn lists that say where on that ground the work is (Camps), if any.
--   asks: by list, what getting the rest of it asks for (Asks); one of them where it doesn't say.
--   groups: by list, what it gives (an objective): lists that give one thing are weighed by how long each
--   takes (Yields), not by the walk alone; others are each done in the end, so only the walk counts.
-- (Every camp of every list is weighed at each build, some hundreds for a full log: each is written into a
-- table kept for it, AREA.weighed, not a new one. Nothing of one outlasts the call but what Stand copies out.)
-- So too what is worked out on the way, by list (AREA.lists: each spawn's distance, each area's nearest spawn and
-- cheapest camp, the thickest camp you are at, and what its camps are priced by), and the choice's makings.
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
-- What working where `supply` stand costs over the thickest camp: the time its work takes beyond, as yards of walking.
local function Over(ask, base, stride, supply) return (Takes(supply, ask.need, ask.each) - base) * stride end
-- What a camp or a spot is weighed by against someone or somewhere: its walk and its work over the best of its kind.
local function Weighed(each, extra) return each.yards + (extra[each.list] or 0) end
--   brief: only the choice is wanted, read at once (map, x, y, yards, list, among, camp): Stand's own table for it.
local function Stand(lists, key, solid, inner, asks, groups, brief)
	if not W.Known() then return nil end
	local north, west = W.north, W.west
	local hold = stood[key]
	local extra = Yields(lists, solid, inner, asks, groups)
	local stride = AREA.Stride()
	local all = AREA.weighed     -- of the ground: each camp as it would be gone to, and what it costs
	local spare = AREA.spare
	for index = #all, 1, -1 do
		spare[#spare + 1], all[index] = all[index], nil
	end
	local near, kept, here       -- the best camp, the kept one, and working where the player stands
	local point, wasPoint        -- the nearest spot of the others, and whether a spot was the choice kept
	local areas = 0
	local on = AREA.on           -- the lists with ground the player stands on, by list and in order
	wipe(on)
	for index, ground in ipairs(lists) do
		local set = Areas(ground)
		local reach = set.radius ^ 2  -- (on an area's ground: within this of its nearest spawn)
		local s = Scratch(index, set.areas)
		local spot, far, apart = s.spot, s.far, s.apart
		for i = 1, set.n do
			local area = set.area[i]
			apart[i] = (set.north[i] - north) ^ 2 + (set.west[i] - west) ^ 2
			if not far[area] or apart[i] < far[area] then spot[area], far[area] = i, apart[i] end
		end
		local camps = solid[index] and Camps(set, inner and inner[index])
		if camps then
			-- What a camp costs over the best of them: the time its work takes beyond what the thickest
			-- camp's would, as yards of walking. Each of a step's tasks is done somewhere in the end, so
			-- the one quick to do is no reason to go to it first: only the walk and the waiting are.
			local ask = asks and asks[index] or AREA.defaultAsk
			local base = Takes(camps.most, ask.need, ask.each)
			s.set, s.camps, s.ask, s.base = set, camps, ask, base
			local best = s.best      -- by area: its cheapest camp
			areas = areas + set.areas
			local from = #all + 1    -- (this list's camps are those from here on)
			for _, camp in ipairs(camps) do
				-- The stop stands at the heart; how far it is is how far its ground is (the camp's nearest
				-- spawn), where the work begins.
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
			-- Working where the player stands, with no walk: on the thickest camp of the ground stood on
			-- that is near (AREA.stay: it is all one ground, gone about without being led), or on what is
			-- round them. A camp far along a long area is somewhere to be led to. The area the kept camp
			-- is in before any other.
			local at = s.at          -- by area: the thickest camp the player is at
			for i = from, #all do
				local each = all[i]
				local camp = each.camp
				if each.on and (camp.north - north) ^ 2 + (camp.west - west) ^ 2 <= AREA.stay ^ 2
					and (not at[each.area] or camp.supply > at[each.area].camp.supply) then
					at[each.area] = each
				end
			end
			for area = 1, set.areas do
				-- Spatial hysteresis on entering vs staying in a camp's ground:
				-- stay on the kept area out to full radius, but only pull a
				-- traveller heading elsewhere into a new area once well inside
				-- it (0.75 * radius) so crossing a camp's 40 yd edge never
				-- ping-pongs between two camps.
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
			-- (Someone or somewhere: the nearest, its work over its group's best as walking, Yields.)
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
	-- The best camp, the cheapest first: the way over the ground is asked for the few cheapest (a
	-- straight line says little in hills), and each of those costs the more for the way round. One
	-- that costs more than the best already does, even as the crow flies, is not looked at.
	-- (Only the walked + 1 cheapest can be the best: past the first whose way isn't asked for, none costs
	-- less than the best so far. They are picked out in one look over the lot, cheapest first; the whole
	-- lot is never sorted.)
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
	-- Standing on ground, it is left only for a camp of the same that has the work done in a share of
	-- the time; never for another task's, which is quick to do but is to be done anyway.
	local same
	if here then
		for _, each in ipairs(all) do
			-- (Of the same: any list that gives what the one stood on gives, groups.)
			local alike = each.list == here.at.list or (groups ~= nil and groups[each.list] ~= nil and groups[each.list] == groups[here.at.list])
			if alike and (not same or each.cost < same.cost) then same = each end
		end
	end
	local pick = near
	local stayHere = here and same.cost >= here.cost * AREA.leave * (here.mine and AREA.better or 1)
	if stayHere and kept and not here.mine then
		local alikeKept = kept.list == here.at.list or (groups ~= nil and groups[kept.list] ~= nil and groups[kept.list] == groups[here.at.list])
		if alikeKept and here.at.cost >= kept.cost * AREA.better then
			-- Already travelling to a better camp of the same task (`kept`): compare the actual
			-- camp cost (`here.at.cost`, not `here.cost` which omits walk yards)
			-- so a stray spawn of a weaker camp cannot hijack the arrow back.
			stayHere = false
		end
	end
	if stayHere then
		-- The work is done here: the stop says so, at the heart of the camp of the ground stood on.
		-- (Leaving it for a camp elsewhere asks a little more of that camp than coming back does.)
		local at = here.at
		pick = AREA.among
		pick.list, pick.ground, pick.set, pick.area, pick.camp, pick.solid = at.list, at.ground, at.set, at.area, at.camp, true
		pick.map, pick.x, pick.y, pick.yards, pick.on, pick.among, pick.cost = at.map, at.x, at.y, here.yards, true, true, here.cost
		pick.entryNorth, pick.entryWest = here.entryNorth, here.entryWest
	elseif kept and near.cost >= kept.cost * AREA.better then
		-- (Another wins once it beats the kept one's total cost by AREA.better,
		-- preventing camp-edge flips when kept.yards is small.)
		pick = kept
	end
	-- Someone or somewhere nearer than the ground is where to go (kept, as a camp is).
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
	-- also: the other lists whose ground the player stands on as well (grounds lie over one another).
	local also = AREA.none
	if pick.among then
		for _, index in ipairs(on) do
			if index ~= pick.list then
				if also == AREA.none then also = {} end
				also[#also + 1] = index
			end
		end
	end
	-- cost: what the choice costs, as AREA.PriceOf has it.
	local onGround = pick.solid
	local priced = onGround and AREA.lists[pick.list]
	local entry = pick.entryNorth and { north = pick.entryNorth, west = pick.entryWest } or nil
	return { map = pick.map, x = pick.x, y = pick.y, yards = pick.yards, list = pick.list, among = pick.among or false, on = pick.on or false,
		areas = areas, solid = pick.solid, set = pick.set, area = pick.area, also = also, entry = entry, cost = pick.cost or pick.yards,
		supply = pick.camp and pick.camp.supply,
		_camps = priced and priced.camps or nil, _ask = priced and priced.ask or nil,
		_base = priced and priced.base or nil, _stride = onGround and stride or nil }
end
function AREA.PriceOf(spot, at, atWest, yards)
	return yards + (spot.solid and Over(spot._ask, spot._base, spot._stride, Supply(spot.set, spot._camps, at, atWest)) or 0)
end

-- A stop as the route weighs it: one at the heart of ground (Stand) is reached where its ground begins,
-- at the area's nearest spawn, so it is that far and there; any other is as it is.
-- (The stand-in is kept with its stop: the route's order asks it of every stop for every place it fills.)
local entered = setmetatable({}, { __mode = "k" })   -- stop -> its stand-in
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

-- Whether a kind of mark (Marks.lua's KIND) is of ground to stand on: kills, loot and gathering are
-- done anywhere on it.
local function Solid(kind)
	return kind == "kill" or kind == "loot" or kind == "gather"
end

-- Whether a thing is found at its exact places: one or two spawns, or a few nearly every one a place
-- of its own (the map stands a pointer on each: Ground.lua). A valve, a wardrobe, a creature with a
-- name: somewhere to be led to, never ground to be "in".
AREA.few = 12
local function Exact(ground)
	local set = Areas(ground)
	return set.n > 0 and (set.n <= 2 or (set.n <= AREA.few and set.areas >= set.n - 1))
end

-- Whether everything lists[first..last] has is found at its exact places (vendors aside, who are
-- someone to go to anyway): what they are for is then pinned to those places, and neither their
-- kind nor the game's own area for the quest makes ground of it. from: what each list is.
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

-- What is found on the ground a stop stands on (Stand), as its mark's kind, while the player is on it:
-- "kill", "loot" or "gather". nil off it, and for a person or a place, which are one spot to go to.
--   game: the ground is the game's own area for the quest, which the data may know nothing of ("go").
local function Among(spot, kind, game)
	if not (spot and spot.among) then return nil end
	return Solid(kind) and kind or (game and not kind and "go") or nil
end

-- The game's own area for a quest on the player's map, where it is known (Ground.lua; never asked for here).
local function GameArea(id)
	return ns.Ground and W.map and ns.Ground.Known(id, W.map) or nil
end

-- Whether the stop the route leads with wants choosing again before the player has walked far enough
-- for a rebuild: they stepped onto the ground of the area it stands in, or off it.
-- Whether the player stands on the ground of the area the leading stop is in: what there is to do is here,
-- and only stepping off it (R.Wandered) changes what leads.
function R.OnLead()
	local lead = R.Lead()
	local at = lead and lead.stands
	return at ~= nil and at.solid == true and at.on == true and W.Known() and W.continent == areasOn
end

function R.Wandered()
	local lead = R.Lead()
	local at = lead and lead.stands
	if not (at and at.solid) or not W.Known() or W.continent ~= areasOn then return false end
	return OnGround(at.set, at.area, W.north, W.west) ~= (at.on == true)
end

-- The objective at hand among several on one ground (NearestGoal): by quest, the one that led last; another
-- takes over once its nearest spawn is this share of the kept one's distance.
local HAND = { kept = {}, swap = 0.7 }

-- What a quest's objectives are got from, and where (GoalPlaces), hangs on the log, who drops what, your level,
-- what you set aside, the ground's news, the vendors' stock and what you buy at auction: never on where you stand.
-- SOURCES keeps it, for the route's goals (by quest) and R.Best (by what is asked), until one of those changes.
-- (fresh: counts those changes. bought: what each kept list read of the auction house, asked again before use.)
local SOURCES = { terrain = 0, fresh = 0, goals = {}, asked = {} }
local function Sourced()
	local at, S = SOURCES, ns.Stock
	local said = S and S.version
	-- (expires: a vendor found out of something is a place for it again then.)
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
-- Of the goal tokens: each item sold at auction, whether it is bought and how many (R.Bought), into `out`.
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
-- Whether what is bought is as it was.
function SOURCES.Same(bought)
	for _, each in ipairs(bought) do
		local buy, count = R.Bought(each.item)
		if buy ~= each.buy or count ~= each.count then return false end
	end
	return true
end
-- (Let go of all of it: as memory is tidied.)
function R.ForgetSources()
	wipe(SOURCES.goals)
	wipe(SOURCES.asked)
	SOURCES.fresh = SOURCES.fresh + 1
end
if Shy.Memory then Shy.Memory.Cache("route: what each objective is got from", R.ForgetSources) end

-- A quest's open objectives, as GoalPlaces has them: { lists, grounds (their spawns), sources (what each is),
-- whose (by list, its objective), pinned (by objective, found only at exact places: Pinned), loose (something of
-- the quest's is not: the game's area is where that is), lacking (an objective waits for an item it can't be done
-- without), bought }.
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
			-- Nowhere known for what it asks: where it was seen to advance in this game (D.GoalSeen).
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

-- Nearest known place for a quest's unfinished objectives, with `objective` (which one it is for)
-- and `source` so the stop names the right thing. Out in the world that is the nearest area of what
-- they ask for (Stand), with `stands` and, standing in it, `among`; `game`: the area is the game's own.
local function NearestGoal(id, quest)
	local kept = Sourced().goals
	local made = kept[id]
	if not (made and SOURCES.Same(made.bought)) then
		made = GoalSources(id, quest)
		kept[id] = made
	end
	local lists, whose, sources, grounds = made.lists, made.whose, made.sources, made.grounds
	local pinned, loose, lacking = made.pinned, made.loose, made.lacking
	-- Held steady (W.Steady): the nearest spawn in a camp changes every few yards.
	local key = "goal" .. id
	local hold = W.Kept(key)
	local found, sold = {}, {}       -- sold: by objective, yards to the nearest vendor of it
	for i, places in ipairs(lists) do
		local map, x, y, yards, dungeon = W.Nearest(places, key .. ":" .. i)
		if map then
			local each = { map = map, x = x, y = y, yards = yards, dungeon = dungeon, objective = whose[i], source = sources[i] }
			found[#found + 1] = each
			if whose[i] and sources[i] and sources[i].how == "sells" and yards and (not sold[whose[i]] or yards < sold[whose[i]]) then
				sold[whose[i]] = yards
			end
		end
		-- (A goal worked out in a build's turns stops here when the turn is spent: R.Prepare.)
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
	-- Out in the world: the nearest area of the same things. The game's own area for the quest stands
	-- in for everything of the quest's that isn't someone who sells it; not while an objective waits
	-- for an item (the game's area is where that objective is done, not where the item is had).
	-- Nor for an objective found at its exact places, which stay the places to go to: an area round
	-- three valves says they are in it, and not where. Nor for one the data has spawns of (Spawned):
	-- the area stands in only while some objective has none.
	local spawned, bare = {}, false   -- by objective: some of what it asks for has spawns here
	for i, ground in ipairs(grounds) do
		if whose[i] and not (sources[i] and RULES.shop[sources[i].how]) and Spawned(ground) then spawned[whose[i]] = true end
	end
	for index, goal in ipairs(L.Goals(id)) do
		if not goal.finished and not pinned[index] and not spawned[index] then bare = true end
	end
	local game = not lacking and loose and bare and GameArea(id)
	local open, which, solid = {}, {}, {}   -- which: the list each one is
	local within = {}            -- the data's spawns of what the game's area stands in for: where on it the work is
	local asks, most = {}, nil   -- by list, what the rest of its objective asks of it (Asks); most: of those within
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
	-- (The sources of one objective are weighed by how long each takes: Stand's groups.)
	local groups = {}
	for k in ipairs(open) do groups[k] = which[k] and whose[which[k]] or nil end
	local spot = Stand(open, key, solid, inner, asks, groups)
	-- (A way into a dungeon that is nearer than any of it stays the place.)
	if not spot or (best and best.dungeon and best.yards and best.yards < spot.yards) then return best end
	local i = which[spot.list]
	local goal = { map = spot.map, x = spot.x, y = spot.y, yards = spot.yards, objective = i and whose[i], source = i and sources[i],
		stands = spot, game = i == nil, pinned = pinned }
	if i then goal.among = Among(spot, sources[i] and ns.HOW[sources[i].how]) end
	-- What else of the quest's the player stands on the ground of ({ kind, name }).
	goal.also = {}
	for _, index in ipairs(spot.also) do
		local source = which[index] and sources[which[index]]
		local kind = source and ns.HOW[source.how]
		if Solid(kind) then goal.also[#goal.also + 1] = { kind = kind, name = source.name, objective = whose[which[index]] } end
	end
	-- Standing where several of its objectives are done at once, the one that leads is the one at hand: its
	-- own nearest spawn is the nearest (on the game's own area, of every objective it stands in for), held
	-- until another's is clearly nearer (HAND.swap), so the card, the arrow and the lit ground name the
	-- thing in front of the player rather than whichever list the camp came from.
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
		-- Of each objective, only what the card names it from (R.Objectives: the source quickest to have it
		-- from), so the card, the arrow and its portrait name one creature; any of it where none of that is
		-- underfoot.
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

-- The line under a stop's name while the player stands on the ground where what it asks for is found
-- (the card and the arrow): what is here, by name, never how many things are.
--   * What it is got from: "From Bael'dun Digger"; got from more than one kind on this ground (stop.also,
--     the same objective's other grounds under the player), each once, "From Bael'dun Digger or
--     Appraiser" (words the names share at either end said once: "Adult or Elder Plainstrider"); kills
--     "Kill Defias Thug or Smuggler". A name the objective's own words already say (the arrow names the
--     objective in a quest of several: "Bael'dun Digger slain") is not said again; with nothing to
--     name, "Found around here".
--   * Another quest whose ground lies over this one (stop.amongAll, Build: the leading stop alone knows
--     them): after the lead's own words, with its kind's mark, "The Zhevra here too". More than one, or
--     one the line has no room to name: their kinds' marks and "also here" (the card names them).
-- One line, fitted to the head's plate (Fits): past its room the other quests are their marks and "also
-- here", then the marks alone, then what it is got from is counted past the first name ("or 2 more").
-- Whether a line fits the head's plate: measured there, in its own font, said in capitals as the head says
-- it (Shy.Notices.Fits); LINE letters (a mark two) where there is no head to ask.
local LINE = 47
local function Plain(text) return (text:gsub("|T.-|t", "xx"):gsub("·", "-")) end
local function Fits(line)
	if Shy.Notices and Shy.Notices.Fits and ns.Upper then return Shy.Notices.Fits(ns.Upper(line)) end
	return #Plain(line) <= LINE
end

-- Words every name shares at its start or its end are said once, so long as each keeps a word of its own:
-- "Bael'dun Digger or Appraiser", "Adult or Elder Plainstrider".
local function Shorten(names)
	local words = {}
	for i, name in ipairs(names) do
		words[i] = {}
		for word in name:gmatch("%S+") do words[i][#words[i] + 1] = word end
	end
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
		-- The first keeps the shared start, the last the shared end; each keeps a word of its own.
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

-- Names as one of them is meant: "Blackrock Grunt or Outrunner" (the card's count, for who it is got from).
function R.Either(names) return Listed(Shorten(names), "or") end

function R.Found(stop)
	-- (An errand says it in its own words.)
	if stop.found then return stop.found end
	-- What it is got from here: the stop's own source and its objective's other grounds under the player.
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
	-- The other quests found here.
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
	-- (The names before the words: the marks alone, then the names counted past the first.)
	if not Fits(line) then line = own .. "  ·  " .. marks end
	if #names > 1 and not Fits(line) then
		line = verb .. " " .. names[1] .. " or " .. (#names - 1) .. " more  ·  " .. marks .. " also here"
	end
	return line
end

-- Which objective a client-marked quest position is for (the nearest within SAME_PLACE), and its source.
--   skip: by objective, the ones it can't be for (those found at exact places are no part of an area).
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
				-- Vendors and auctioneers are skipped: the client marks kill and gather areas.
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

-- How high the fight out of reach at a quest's stop stands (Steep), and who to leave for later there.
-- A stop that is no fight itself is as high as what else of the quest is fought right there: The Affray's stop
-- is where its challengers come, and Big Will after them. A camp isn't held back: you work what's in reach, and
-- the one too high among it waits for its own stop. The second return names that one for the card.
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
			-- (Of several creatures that count, the lowest is the fight.)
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

-- How high the fight for one thing a quest asks stands, when every way to it is a fight out of reach (Steep):
-- the lowest of them. nil when any of it is in reach, or is no fight.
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

-- The same for an objective of a quest (without `index`: the highest of those still open), and the level it
-- is in reach from. nil: in reach, or no fight. Choice.lua has the guide wait for that level.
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

-- ... for an item, whatever it is for, and for one creature.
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

-- Place lists and names for a quest's objectives: what is left for a quest in the log (or only
-- `objective`), everything for one not yet accepted. R.Where flattens them to points and drops
-- dungeon places; R.Ground returns the raw spawn lists ({ map, dungeon, points }) for shading.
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
				-- Nowhere known for what it asks: where it was seen to advance in this game (D.GoalSeen), as ground
				-- it is looted on.
				local seen = #lists == before and D.GoalSeen(id, index)
				if seen and #seen > 0 then
					lists[#lists + 1] = seen
					if from then from[#lists] = { name = (goal.text or ""):gsub(":?%s*%d+/%d+%s*$", ""), how = "loot", quest = id } end
				end
				-- Each list knows its quest and objective (Ground.lua keys a row of its key by them), and
				-- whether the objective is found only at exact places (pinned: the map then stands a
				-- pointer on each and draws no ground round them).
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

-- Third result: what each list is (GoalPlaces' `from`; a place the quest sends you to is how = "go").
-- Kept by quest and objective, shared by every caller (none writes into it), while what it is made of stands: the
-- log as read (L.stamp: goals, counts, what you carry for them), your level, what is known not to drop, what you
-- said of buying, the continent (its auction houses), each answer of buying at auction it read (gold moves those),
-- a vendor out of it until it isn't, and for a quest with a place to go, whether it's done. What is kept of where
-- things are got (R.ForgetSources) let go, it goes too.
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
	-- (Read before it is worked out: a quest's goals are read again as the log moves.)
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

-- For one goal token ({ kind, id }): the lists, no names, and what each list is. every: droppers of any level (the
-- farm's own rule weighs them: Farmables), not only those in the player's reach (GoalPlaces).
function R.GroundOf(token, every)
	local lists, from = {}, {}
	GoalPlaces(token, lists, true, from, every)
	local pinned = Pinned(lists, from, 1, #lists) or nil
	for i = 1, #lists do from[i].pinned = pinned end
	return lists, {}, from
end

-- The best place on the player's continent to work on what `lists` hold (each a thing's spawns, `from`
-- what each is, as R.Ground and R.GroundOf give them), as a stop for it stands: at the heart of the
-- best camp of what is killed, looted or gathered (Stand), at the nearest spot of anything else.
-- { map, x, y, yards, among = the work is done where the player stands }, or nil with none of it on
-- this continent.
--   key: what the choice is kept under, so it holds still as the player walks.
--   left: how many are still wanted, of all of it or by list (one where it doesn't say).
-- (What the lists are weighed by, from what each is and how many are left, as a table: by list, whether it is ground,
-- what the rest asks and what it gives. groups: its objective; one thing for a goal token's own lists, which carry
-- no quest. R.Best keeps it with the lists.)
local function Weights(from, left)
	local solid, asks, groups = {}, {}, {}
	for i, what in ipairs(from) do
		solid[i] = not what.pinned and Solid(ns.HOW[what.how])
		asks[i] = Asks(what.how, what.chance, type(left) == "table" and left[i] or left)
		groups[i] = what.objective or (what.quest == nil and 0) or nil
	end
	return { solid = solid, asks = asks, groups = groups }
end
function R.BestOf(lists, from, key, left, weights)
	if #lists == 0 then return nil end
	local by = weights or Weights(from, left)
	local spot = Stand(lists, key, by.solid, nil, by.asks, by.groups, true)
	return spot and { map = spot.map, x = spot.x, y = spot.y, yards = spot.yards, among = spot.among or false, source = from[spot.list],
		supply = spot.camp and spot.camp.supply } or nil
end

-- Where to farm an item (ShyFarm): R.BestOf over what you can farm it from. Creatures that drop it first: no one with
-- a title or quests (a town's people), none more than FARM.above levels over yours, and no elite, rare or boss while
-- a plain one drops it too; things that hold it (herbs, ore, crates) only where no creature you could farm drops
-- it; never a vendor (buying). The best camp is where the rest of it (left) is had soonest: its spawns, how often
-- they drop it, the walk there over the ground, the camp you stand in first. { map, x, y (shares of the map),
-- yards, among, name, chance, id, how ("drops" | "holds"), supply (the camp's spawns) }, or nil with nowhere on this
-- continent.
-- (Farming is many of it: asked for fewer than `least`, a lone spawn nearby would win, the way one quest kill left
-- goes to the nearest. The camp's thickness weighs once the wait for one spawn to stand again does.)
local FARM = { above = 3, least = 25, hard = { [1] = true, [2] = true, [3] = true, [4] = true } }
-- What you could farm an item from, at a pass: 1 plain creatures, 2 hard ones too, 3 things that hold it. Its
-- spawn lists and what each is (as R.GroundOf gives them).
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

-- What is farmed, as a key: an item's ID (anywhere it is had), or "n" and a creature's ID (that creature, all it
-- drops). R.FarmCreature reads the creature's back out of a key, or nil for an item's.
function R.FarmKey(item, npc)
	if npc then return "n" .. npc end
	return item
end
function R.FarmCreature(key)
	return type(key) == "string" and tonumber(key:match("^n(%d+)$")) or nil
end

-- The ground you farm on: an item's, the spawns of what R.FarmSpot chooses among (the first pass that has any); a
-- creature's, its own spawns. As the maps shade it (ShyFarm's farm stop, lit in the finder's color). Kept by key
-- and level: the route asks it at every build.
local farmGround = {}
function R.FarmGround(key)
	local kept = farmGround[key]
	if kept and kept.level == L.Level() then return kept.lists end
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
	farmGround[key] = { level = L.Level(), lists = lists }
	return lists
end

-- How far you are from the nearest spawn of that ground, in yards (straight), or nil off its continent or where the
-- game won't say. The spawns' places in the world are worked out once (by item, continent and level), so asking is
-- a look over plain numbers.
local farmWorld = {}
function R.FarmGroundYards(key)
	if not W.Update() then return nil end
	local kept = farmWorld[key]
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
		farmWorld[key] = kept
	end
	local least
	local n, w = W.north, W.west
	for i = 1, #kept.north do
		local d = (kept.north[i] - n) ^ 2 + (kept.west[i] - w) ^ 2
		if not least or d < least then least = d end
	end
	return least and math.sqrt(least) or nil
end

-- Every camp of a creature on every continent, weighed from nowhere in particular (ShyFarm's farm finder ranks the
-- world's farms, then asks the way to the best): { map, x, y (shares of the map), continent, north, west, supply (its
-- spawns there), spawns (all of the creature's on that continent) } each, thickest first. Kept by creature.
-- (Kept for FARM.CAMPS creatures at most, then let go all at once: the finder asks a hundred or so.)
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

-- npc: farm that creature (all it drops, or `item` of it): its best camp, by the same weighing as a quest's kills.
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
		return { map = spot.map, x = spot.x / 10000, y = spot.y / 10000, yards = spot.yards, among = spot.among,
			name = spot.source and spot.source.name, chance = chance, id = npc, how = "drops", supply = spot.supply }
	end
	for pass = 1, 3 do
		local keep, kept = Farmables(item, pass)
		local spot = #keep > 0 and R.BestOf(keep, kept, "farm:" .. item, left)
		if spot then
			return { map = spot.map, x = spot.x / 10000, y = spot.y / 10000, yards = spot.yards, among = spot.among,
				name = spot.source and spot.source.name, chance = spot.source and spot.source.chance,
				id = spot.source and spot.source.id, how = spot.source and spot.source.how, supply = spot.supply }
		end
	end
	return nil
end

-- R.BestOf for a quest's open objectives, or one of them, with as many left of each as the log says.
-- (The maps ask it for every objective each time they gather, the card and the route as they are built. What an
-- objective is got from, and what each list is weighed by, is kept in SOURCES. Where you stand only weighs those
-- lists again: the best is worked out once for each spot.)
local bested, bestedAt = {}, {}
-- (The ground's news, and a setting changed: either can change what is best.)
local function Rebest() SOURCES.terrain = SOURCES.terrain + 1 end
Shy:On("SHY_TERRAIN", Rebest)
ns.OnApply(Rebest)
if Shy.Memory then Shy.Memory.Cache("route: the best place for each objective", function() wipe(bested) end) end
-- What objective `objective` of quest `id` (all of them without one) is got from: its lists, what each is, what
-- they are weighed by, and what of it is bought (SOURCES.Note).
local function Sources(id, objective)
	local lists, _, from = Whereabouts(id, objective, true)
	local goals, left = L.Has(id) and L.Goals(id) or {}, {}
	for i, what in ipairs(from) do
		local goal = goals[what.objective or objective or 0]
		left[i] = goal and (goal.need or 1) - (goal.have or 0) or 1
	end
	-- (As Whereabouts reads the goals: the log's open ones, or the quest's own while it isn't in the log.)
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
-- The same, worked out from nothing kept.
function R.Choose(id, objective, key)
	local sources = Sources(id, objective)
	return R.BestOf(sources.lists, sources.from, key, nil, sources.weights)
end

-- Each open objective of a quest in the log, as the card's rows say it: by objective index, { here (the
-- player stands on its ground), yards and way (to its best camp, as the maps mark it: "S", "NE"), source
-- (what it is got from there: GoalPlaces' { name, how, id }) }. Worked out once a route build, where the maps
-- choose their objective marks (the same keys, so all of them agree).
local COMPASS = { "N", "NW", "W", "SW", "S", "SE", "E", "NE" }
-- (By the build they are for, R.Making: the route that stands keeps its own while the next one is built in turns.)
local objectivesBy = {}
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

-- What an objective is got from, quickest first: by source id, its rank, by Stand's own measure (the time
-- its thickest camp takes, as yards, and the walk to its nearest spawn). For a hover's list.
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

-- Where the guide's live step already stands for objective `index` of quest `id` (NearerPlace's choice
-- of camp), as R.Best gives it, or nil. The maps mark this spot, so the card, the arrow and every map
-- agree on one place; the choice is made once, here, and read by the rest.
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

-- R.Where's points on one map ({ x, y } each), kept while the log and the bags say the same of the quest
-- (L.version, L.stamp) and nothing new is known of who drops what (D.dropsVersion): the maps ask it for
-- every objective each time they gather, and it is the same.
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
		-- (Its places worked out once for every map asked of.)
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

-- The client's distance to a quest that has no known position.
local function GameYards(id)
	local squared, onContinent = C_QuestLog.GetDistanceSqToQuest(id)
	if squared and onContinent then return math.sqrt(squared) end
end

local goalStops = {}   -- quest id -> the goal stop last built, while its objectives are the same ones
-- (The route's stops kept from one build to the next: Keeping stops, below. keep.wiped counts the kept journeys let go.)
local keep = { wiped = 0 }

-- A stop of the route that stands is a build's to write only as a copy of its own: the card, the arrow and the maps
-- read the one that stands until the build is in place, and Keep then pours the copy back into it.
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

-- What a build does with a quest of the log: its shape (which objectives are finished, not the counts: a drop
-- that is not the last one leaves the camp where it was; the last one makes the quest ready, and that stop is
-- chosen again, the turn-in), the stop kept from the last build (R.reuse), what is bought for it, and whether it
-- is left out (away).
local function Planned(entry, quest, zoneMode)
	local id = entry.id
	local shape
	if not entry.complete and not entry.failed then
		local parts = {}
		for i, goal in ipairs(entry.goals or {}) do parts[i] = goal.finished and "1" or "0" end
		shape = table.concat(parts, "")
	end
	local kept = shape and R.reuse and goalStops[id]
	-- (Not one sent for an item first, R.Needs: the loot may be that item, and the stop goes on. Nor one
	-- that says what else is found on its ground, stop.also: that may be another quest's, gone since.)
	if kept and (kept.needs or (kept.source and kept.source.needs) or (kept.also and #kept.also > 0)) then kept = nil end
	-- (Nor one whose quest has something else bought at auction than when it was made: R.Bought.)
	local buying = shape and EFFORT.Buying(id)
	if kept and kept.buying ~= buying then kept = nil end
	-- (A dungeon quest's work is left to its dungeon run: only its hand-in is a stop. With a guide too, until
	-- you added that dungeon to it when asked, ns.DungeonWaits: two quests in the log led into the Hall of
	-- Thanes "on your way" to a boat.)
	local away = not entry.complete and ((zoneMode and quest ~= nil and quest.flags:find("d", 1, true) ~= nil) or ns.DungeonWaits(id, quest))
	return shape, kept, buying, away
end

-- A build in turns (ShyQuest.lua) works each quest's goal out before the route: R.Prepare(over) goes on from where
-- it left off, a quest at a time until over() says the turn is spent, and is true once every one is done. The
-- build then takes each from what was prepared, where what it hangs on is the same (Sourced), and works out the
-- rest itself. Nothing here touches a stop: every goal is a table of its own. R.Prepare(nil) lets it all go.
-- (R.making: the build they are for, while it is under way. Caches kept by the build go by it: R.Making.)
-- A build that finds nothing moved (R.Same): what every stage reads, as versions that move only on a real change,
-- held against the last build put in place. The same, and that build was sure of its ways: only the errands are
-- asked again (R.Probe), on the route as that build gave it to them, and the route stands when they say the same.
-- (next: read as a build begins, kept once it is put in place. bags: the bags, the bank and what you wear changed.
-- applies: a setting changed. pending: read for the build under way. sets: two copies of what the errands were
-- given and said, one the last build's and one for the build under way. timed: a quest's clock is read.)
local SAME = { bags = 0, applies = 0, next = {}, was = {}, sure = false, pending = false, worked = 0,
	KEY = { "stamp", "version", "level", "guide", "current", "continent", "map", "north", "west", "known", "aloft", "carried",
		"fight", "dead", "money", "bags", "singled", "following", "drops", "said", "fresh", "applies", "built", "held",
		"reuse", "party", "group", "area" } }
local PREP = { at = 0, goals = {}, made = {}, held = {}, n = 0, MOST = 200, worked = 0, tag = "goal", every = 2 }
function R.Making()
	return R.making or R.built or 0
end
-- Each quest's goal is kept from one build to the next while nothing it reads has moved (PREP.Held): what its
-- objectives are got from (Sourced, by its own versions: the log, drops, stock, the ground's news, settings, what
-- is bought), where you stand to the yard and on what map, your level, the game's own area for it, and every way
-- it weighed being the ground's last word (W.unsure: one still worked out, or left to the straight line for want
-- of time, is worked out again).
function PREP.Held(id)
	local k = PREP.held[id]
	if not k then return nil end
	local at = Sourced()
	if k.fresh ~= at.fresh or k.made ~= at.goals[id] or k.continent ~= W.continent or k.map ~= W.map
		or k.north ~= W.north or k.west ~= W.west or k.level ~= L.Level() or k.known ~= W.Known()
		or k.game ~= (GameArea(id) or false) or not SOURCES.Same(k.made.bought) then return nil end
	return k
end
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
-- The goal, as kept or worked out now. With over (R.Prepare), it may stop partway when the turn is spent: then
-- nothing and true, and the next call for the same quest goes on with it (ns.Turned).
function PREP.Goal(id, quest, over)
	-- (One left waiting by R.Prepare is for its own quest: a call without over works out its own.)
	if not over then PREP.co = nil end
	if not PREP.co then
		local k = PREP.Held(id)
		if k then return k.goal or nil end
		PREP.unsure = 0
		PREP.worked = PREP.worked + 1
	end
	-- (Only the unsure ways of its own count: between turns others ask the ground too.)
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
-- (Each prepared goal is used once. One whose sources were worked out again since is worked out again too.)
local function Prepared(id, quest)
	local goal = PREP.goals[id]
	if goal ~= nil then
		PREP.goals[id] = nil
		local made = Sourced().goals[id]
		if made ~= nil and made == PREP.made[id] and SOURCES.Same(made.bought) then return goal or nil end
	end
	return PREP.Goal(id, quest)
end

-- In a build in turns (b: where it is; over: whether the turn is spent) a quest at a time: nil until done.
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

	-- The client's position for a quest: on the player's map, else on the quest's own map.
	b.marks = b.marks or {}
	local marks = b.marks        -- map -> quest -> the client's POI for it there
	local function Mark(map, id)
		local list = marks[map]
		if not list then
			list = {}
			for _, poi in ipairs(C_QuestLog.GetQuestsOnMap(map) or AREA.none) do list[poi.questID] = poi end
			marks[map] = list
		end
		return list[id]
	end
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

	-- (The quests as the build began: the log may move between its turns.)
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
			-- The data's nearest area (NearestGoal) where the client has no place, where its place
			-- is one of the data's own (the nearest of those is as good, and nearer), where the game
			-- has an area for the quest, or where what is left is bought from a vendor or at auction
			-- (the client never marks those).
			-- ... or where it is an item the quest can't go on without (the client marks where the
			-- objective is done, never where that is had).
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
				-- Standing where several are done: the one at hand (NearestGoal).
				if goal.hand then
					stop.objective, stop.source = goal.hand.objective, goal.hand.source
					stop.among = Among(goal.stands, ns.HOW[stop.source.how], goal.game)
				end
			end
			-- A vendor stop gets the "buy" mark (Marks.lua); `seller` is the vendor's id (Plates.lua). An
			-- auctioneer's the same; `buys` is all of the quest's that is bought there (Stock.lua).
			if stop.source and RULES.shop[stop.source.how] then stop.mark, stop.seller = "buy", stop.source.id end
			if stop.source and stop.source.how == "auction" then stop.buys = ns.Stock.Buys({ kind = "goal", actions = { action } }) end
			-- A fight out of the player's reach waits behind the rest of the route (R.Build): how high it is.
			-- (The stop has no actions yet: they are given once it is placed. The quest is this one.)
			stop.steep, stop.later = SteepAt(id, stop)
			stop.shape, stop.buying = shape, buying
			Attach(nil, action, stop)
		else
			-- A failed quest must be abandoned and picked up again from its giver, unless the guide's
			-- live step already says how (Guide.lua: line.failed on the accept step).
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
		-- Guide-only mode drops non-class pickups in WithoutExtras; skip measuring their givers and sources.
		if not b.offGuide or quest.classes ~= nil then
			local giver = NearestGiver(quest.starts)
			-- Only reachable ones that are worth the walk (R.Worth). Class quests (`own`) always count.
			local own = quest.classes ~= nil or nil
			-- (Zone mode leaves out the gray quests to pick up too, but a class quest.)
			local gray = not own and T.db.track == "zone" and not T.db.grayZone and L.Trivial(quest.level)
			-- (No dungeon quest is offered: those are for a dungeon run, or a dungeon you added to your guide when
			-- asked. Nor is one of a dungeon that is put off.)
			local dungeon = (zoneMode and quest.flags:find("d", 1, true) ~= nil) or ns.DungeonWaits(quest.id, quest)
				-- (Nor a PvP quest: a battleground's, or the arena's fought-over chest. A guide's own step still takes one.)
				or quest.flags:find("p", 1, true) ~= nil
			-- (A class quest its own row covers, this version or another town's, is taken from the row: ClassQuests.lua.)
			local row = own and ns.ClassQuests and ns.ClassQuests.Covers(quest.id)
			if dungeon or row then
				-- left out
			elseif giver and giver.yards and not gray and (own or R.Worth(quest, giver)) then
				local action = { kind = "pickup", id = quest.id, title = quest.name, level = quest.level, own = own }
				AddAt(giver.kind .. giver.thing.id, action, giver.thing, giver.map, giver.x, giver.y, giver.yards, giver.dungeon)
			elseif not giver and not gray and (own or R.Worth(quest)) then
				-- Starts from an item: go to its nearest source. (Held to the same level as a giver's quest.)
				-- One ShyScanner watches for is no stop of the route: the card lists it apart (keep.Collect).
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
	-- A quest-starting item already in the bags: a stop with no position. The head says to use it (deed), as a
	-- guide's step does.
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

-- Timed quests go before nearer stops and before the guide's order. Returns the title, seconds
-- left and fraction left of the stop's soonest-ending timed quest, or nil.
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

-- led: quests of the guide's live steps; singling one of those out changes nothing.
local working                -- quest whose objective led last time (RULES.atWork)
local LEAD = {
	turned = 150,  -- yards the player may drift from the stop that leads before it is let go
	handIn = 0.5,  -- a hand-in this share of the way to the lead (or less) goes first
	jump = 400,    -- yards moved between two builds that no walk covers (the route is built every 150 at most)
}
-- The stop that led last time: .key, .least (the nearest the player came), and .north, .west (where the player
-- stood then).
local holding = {}

local function LeadKey(stop)
	local action = stop.actions and stop.actions[1]
	return stop.kind .. (action and action.id or "") .. (stop.thing and tostring(stop.thing) or "")
end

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

	-- Nearest neighbour from here on.
	local north, west = W.north, W.west
	if route[1] and route[1].north then north, west = route[1].north, route[1].west end
	-- Timed stops first, least time left first.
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
	-- (Where each stop's ground begins, read once: the yards are W.Between's, worked out in place.)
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
		-- The stop that led keeps the lead while the player is on the way to it. It is let go only for a
		-- reason: it is done or gone, the player has turned away from it, or a hand-in is right here. Ground
		-- underfoot is no reason: another quest's work there never takes the lead from it.
		if #route == 0 then
			-- A new zone is a new start: nothing is held across it. So is a jump (a teleport, a hearth, a
			-- flight landed): the hold is for a way walked.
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
					-- Once there (RULES.atWork), the nearest goes first as before: the hold is for the way.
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
		-- On the ground of the objective that led, a turn-in just outside it does not take the lead.
		-- The pin stays. The way there is walked once the work is done, not every step around the area.
		-- (Only the one that led: another quest's ground keeps nothing.)
		if #route == 0 and near[pick].kind == "turnin" then
			for i, stop in ipairs(near) do
				if stop.kind == "goal" and stop.among and stop.actions[1].id == working then pick = i end
			end
		end
		-- The objective that led keeps the lead while within RULES.atWork; a turn-in or pickup can still go first.
		if #route == 0 and near[pick].kind == "goal" then
			for i, stop in ipairs(near) do
				local at = Entered(stop)
				if stop.kind == "goal" and stop.actions[1].id == working and (stop.among or (at.yards and at.yards <= RULES.atWork)) then pick = i end
			end
		end
		-- (Whatever else leads, no objective is being worked on.)
		if #route == 0 then working = near[pick].kind == "goal" and near[pick].actions[1].id or nil end
		table.remove(en, pick)
		table.remove(ew, pick)
		local stop = table.remove(near, pick)
		route[#route + 1] = stop
		north, west = stop.north, stop.west
	end

	-- 2-opt pass over the head of the route; the first stop stays first.
	-- (The stops' places in two lists, reversed with them: the yards are W.Between's, worked out in place.)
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

	-- Unreachable stops: by the client's distance, then by quest id.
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

-- Zone suggestions after the real stops. A zone the player chose leads until they arrive.
local function AddZones(route)
	local reach = 0
	for _, stop in ipairs(route) do
		if stop.north and stop.continent == W.continent then reach = reach + 1 end
	end
	-- None while the position is unknown (in a dungeon) or a guide leads.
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

-- When all a guide step still needs is kills, loot or gathering, its stop stands on the best camp
-- of what it asks for (Stand) instead of the guide's own spot: while the player is on that camp's
-- ground, or once it is the better of the two, the guide's spot weighed as the ground it is (the
-- walk to it, and the waiting where few stand round it). The choice is held (AIM.keep) so the pin
-- doesn't jump back and forth.
local AIM = {
	reach = 1500,  -- yards: an area farther off than this is left to the guide's spot
	keep = 1.4,  -- slack for a step already redirected
}
local aimedNear = {}         -- steps redirected last time, by step index

-- An accept that waits for the item starting the quest, none in the bags: nothing to do for it yet.
local function Unstarted(line)
	if line.command ~= "accept" or not line.id then return false end
	local quest = D.Quest(line.id)
	if not (quest and quest.starts[1]) then return false end
	for _, token in ipairs(quest.starts) do
		if token.kind ~= "i" or C_Item.GetItemCount(token.id) > 0 then return false end
	end
	return true
end

-- Where a step's open kills, loot and gathering can be done: lists of places, the step task each
-- is for, and whether a task was left out for naming an NPC (a vendor to buy from). Nothing when
-- the step asks for anything else.
--   ground: every spawn instead of the places gathered from them, the game's own area for a quest
--   where it is known, and a fourth result: what each list is to its task (GoalPlaces' `from`; an
--   area of the game's has the quest's `kind` instead of a `how`).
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
				local left           -- how many the line still wants, where it says
				if line.command == "complete" and line.id and L.Has(line.id) then
					local index = line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1
					local goal = L.Goals(line.id)[index]
					left = goal and (goal.need or 1) - (goal.have or 0)
					for _, token in ipairs(goal and not goal.finished and L.Asked(goal) or {}) do GoalPlaces(token, lists, ground, from) end
					-- The game's area stands in for them where the data has no spawns of them (Spawned). (Not
					-- waiting for an item the objective can't be done without: it is where that is had. Nor for
					-- what is found at its exact places.)
					local spawned = false
					for i = before + 1, ground and #lists or 0 do
						-- (Bought at auction: the auctioneers are its place, whatever area the game has.)
						if from[i].how == "auction" or (not RULES.shop[from[i].how] and Spawned(lists[i])) then spawned = true end
					end
					local game = ground and goal and not goal.finished and not goal.lacks and not spawned and GameArea(line.id)
					if game and not Pinned(lists, from, before + 1, #lists) then
						-- (Their spawns still say where on the area the work is: Hearts.)
						-- (And what the rest asks: of the source that asks the most.)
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

-- yards: how far the guide's own spot for the step is. only: nothing but an item a task waits for
-- moves the step (the "nearest area" setting is off).
local function NearerPlace(view, yards, only)
	-- A task that names an NPC is never redirected.
	local lists, whose, _, from = Work(view, true)
	if not lists then return nil end
	-- What the step has you buy at auction waits for its other work: the step stands at the auctioneer once
	-- that is all there is left of it, however far, whatever place the guide wrote for it.
	local bought, rest = 0, 0
	local moved = false          -- the guide's own spot is no place for what is left: another leads, however far
	for i in ipairs(lists) do
		if from[i].how == "auction" then
			bought = bought + 1
			-- (The spot is where the task that is bought was fought for.)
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
		-- (Left out of the weighing: no camp is passed by for a walk to town.)
		local keptLists, keptWhose, keptFrom = {}, {}, {}
		for i in ipairs(lists) do
			if from[i].how ~= "auction" then
				keptLists[#keptLists + 1] = lists[i]
				keptWhose[#keptLists], keptFrom[#keptLists] = whose[i], from[i]
			end
		end
		lists, whose, from = keptLists, keptWhose, keptFrom
	end
	-- The guide wrote the step's place at an auctioneer, and what it asks is not bought (someone who plays
	-- without the auction house, or said to farm it): where it is fought for leads, however far.
	if rest > 0 and ns.Stock and ns.Stock.Beside(view) then moved = true end
	local kinds, solid, exact = {}, {}, {}
	-- A task found only at exact places (Pinned) is somewhere to go to, whatever its kind.
	local head = 1
	while head <= #lists do
		local last = head
		while last < #lists and whose[last + 1] == whose[head] do last = last + 1 end
		local pinned = Pinned(lists, from, head, last)
		for i = head, last do exact[i] = pinned and not RULES.shop[from[i].how] end
		head = last + 1
	end
	local asks = {}              -- by list, what the rest of its task asks of it (Asks)
	for i in ipairs(lists) do
		kinds[i] = from[i].kind or ns.HOW[from[i].how]
		-- (An area of the game's is ground whatever the data makes of the quest.)
		solid[i] = (Solid(kinds[i]) and not exact[i]) or from[i].game == true
		asks[i] = from[i].asks or Asks(from[i].how, from[i].chance, from[i].left)
	end
	-- The task the guide's own spot is for waits for an item it can't be done without (L.Asked): the
	-- step stands where that is had, however far. The guide's spot is no place to go without it.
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
	-- What else of the step's the player stands on the ground of ({ kind, name }).
	spot.others = {}
	for _, index in ipairs(spot.also) do
		if Solid(kinds[index]) then spot.others[#spot.others + 1] = { kind = kinds[index], name = from[index].name } end
	end
	-- An exact place beside the guide's own spot is that spot said better, however near the guide's is:
	-- three valves round a console have one spot in the guide, and each has its own here.
	if exact[spot.list] and view.north and view.continent == W.continent then
		local _, north, west = W.ToWorld(spot.map, spot.x, spot.y)
		if north and W.Between(view.north, view.west, north, west) <= RULES.atWork then
			spot.beside = true
			return spot
		end
	end
	local wasNear = aimedNear[view.step.index] == true
	local ease = wasNear and AIM.keep or 1
	-- The guide's own spot is weighed as the ground it is (Price): a spot by one spawn, where ten
	-- kills are a long wait for it to stand again, loses to a camp down the road.
	local own = yards
	if yards and spot.solid and view.north and view.continent == W.continent then own = AREA.PriceOf(spot, view.north, view.west, yards) end
	local better = spot.yards <= AIM.reach * ease and (not own or spot.cost < own * AREA.better * ease)
	if (spot.found and (wasNear or not own or spot.cost <= own)) or moved or better then return spot end
	-- Left at the guide's spot: clear stood["aim"..index] so the rejected camp
	-- isn't treated as `kept`/`mine` on the next rebuild (prevents ping-pong).
	stood["aim" .. view.step.index] = nil
	return nil, spot
end

-- The highest quest level of a stop when it is STEEP or more above the player, else nil.
local STEEP = 3
local function TooHigh(stop)
	local high
	for _, action in ipairs(stop.actions) do
		local level = action.level or 0
		if action.kind ~= "pickup" and level >= L.Level() + STEEP and (not high or level > high) then high = level end
	end
	return high
end

-- The guide's live steps as stops. With `offered`: the off-route catch-up steps (R.offered),
-- which the map marks but the route doesn't lead to.
local aim                    -- { step, number }: the step task the player asked the way to (R.Aim)

-- `taken`: the steps you took (R.StepsTaken). Each one the guide isn't on, behind or ahead, joins its live steps
-- first, in the order you took them.
-- Returns the stops, and those held off the route because ShyScanner watches for their creature (stop.watched:
-- Scanner.lua). The card lists these apart (R.watched); one you took is a stop like any other.
local function GuideStops(offered, taken)
	local stops, held, mine = {}, {}, {}
	local kept = false       -- the aimed task is still to do
	local near = {}          -- steps redirected this time (NearerPlace)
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
		-- (Done where you stand, a quest to accept from your bags: the head's name and line for it.)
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
				-- beside: it is the guide's own spot still, said to the yard (the card has nothing to say of it).
				stop.beside = nearer.beside
				-- needs: what it is sent for first ({ needs = the item, name, how }; R.Needs says it).
				stop.needs = nearer.needs
				if nearer.number then stop.led, stop.who = nearer.number, G.Who(view, nearer.number) end
				-- buys: it stands at an auctioneer, for what the step has you buy there (Stock.lua), as a quest's
				-- own stop does (`source`, `seller`).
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

-- Points the route at one task of a multi-task step until it is done; again to clear.
function R.Aim(stop, number)
	local index = stop.view.step.index
	if aim and aim.step == index and aim.number == number then aim = nil else aim = { step = index, number = number } end
	ns.Refresh()
end

-- The steps of the guide you took (R.TakeStep), in the order they lead: { { guide, index, from }, ... }, empty for
-- none. Kept for the character (ns.char.taken: the guide's key, and each step's id with where the guide was), so
-- they outlast a reload and an update of the guide. A dungeon run keeps them for after. Another guide lets them all
-- go; a step gone from it goes alone.
local NONE = {}
local function Kept()
	local kept = ns.char and ns.char.taken
	if type(kept) ~= "table" then return nil end
	-- (Saved before steps could stack: the one step it held.)
	if kept.id then
		kept.steps, kept.id, kept.from = { { id = kept.id, from = kept.from } }, nil, nil
	end
	if type(kept.steps) ~= "table" or not kept.steps[1] then
		ns.char.taken = nil
		return nil
	end
	return kept
end

function R.StepsTaken()
	local kept = Kept()
	if not kept then return NONE end
	local guide = G.current
	if not guide or guide.run then return NONE end
	-- (A step along the way can be an earlier guide's: G.active has it.)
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
			-- (from: the guide was on it already when you took it, over an errand or a quest on the way.)
			table.insert(out, 1, { guide = guide, index = index, from = step.from == step.id, id = step.id })
		else
			table.remove(kept.steps, i)
		end
	end
	if not out[1] then ns.char.taken = nil end
	return out
end

-- The step you took that leads now: the first of them. nil: none.
function R.StepTaken()
	return R.StepsTaken()[1]
end

-- Whether that step of the guide is one you took, and where in the order: its place, and how many there are.
function R.TakenAt(index, guide)
	local taken = R.StepsTaken()
	for at, took in ipairs(taken) do
		if took.index == index and took.guide == (guide or G.current) then return at, #taken end
	end
	return nil, #taken
end

-- Lets one step you took go, by its id. The last one gone, the guide's order is back.
local function Forget(id)
	local kept = Kept()
	if not kept then return end
	for i = #kept.steps, 1, -1 do
		if kept.steps[i].id == id then table.remove(kept.steps, i) end
	end
	if not kept.steps[1] then ns.char.taken = nil end
end

-- The step your guide is on itself, whatever leads: its first live step that isn't along the way. nil: none.
function R.GuidePlace()
	for _, entry in ipairs(G.active) do
		if not entry.side then return entry.step.index, entry.guide or G.current end
	end
end

-- The steps you took lead the guide's steps, in your order, and go before any quest on the way. One done, skipped,
-- or come to by the guide itself goes from the order; with none left the guide's order is back.
local function TakenFirst(guided, taken)
	if not taken[1] then return end
	-- (The guide's own first step: the first not put before it for being taken, GuideStops.)
	local own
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

-- Taking a step of the guide (taken false: letting it go). It goes after the steps you took already, and the route
-- leads to the first of them, the arrow and both maps with it. An errand you took or a quest you singled out lets
-- go: you're doing these now.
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

-- Moves a step you took up (-1) or down (1) the order, or to its top (true).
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

-- Every step you took let go: back to the guide's order.
function R.LetGoTaken()
	if not ns.char.taken then return end
	ns.char.taken = nil
	ns.Refresh()
	if ns.ApplyPins then ns.ApplyPins(true) end
end

-- Removes from the nearby stops what the guide's live steps already cover.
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

-- True when all the step still needs is XP.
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

-- Detours: a nearby stop that goes before the guide's lead step (Detour, below).
--   * a turn-in nearer than the step or hardly off the way, and an objective the player is standing in;
--   * not a turn-in the guide itself makes later, unless the extra walk is small (nearer isn't on the way);
--   * with guide.nearby off, only a turn-in before a grind;
--   * when the step is only a grind, any turn-in, objective or worthwhile pickup within RULES.grindReach.
local detoured = {}          -- stops that detoured last time: kind .. quest

-- A pickup worth doing instead of a grind: not a dungeon quest, and doable at this level.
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
-- The guide's order is planned from where its steps stand, but kills and loot end wherever the
-- player found them. An objective the guide gets to within its next FORWARD.steps steps goes first when
-- the walk through those steps is shorter that way from where the player is.
-- Bringing a later step's objective forward.
local FORWARD = {
	steps = 6,  -- guide steps looked at
	reach = 800,  -- yards: an objective farther off is never brought forward
	gain = 120,  -- yards the walk has to get shorter by
	aside = 0.5,  -- ... for no more than this share of the way to the guide's step added to it
	back = 20,  -- guide steps searched for one that comes back to the place (G.ComesBack)
	camp = 300,  -- yards within which the rest of the quest has to be doable (Camped)
}
local spots = setmetatable({}, { __mode = "k" })   -- a record's places -> { north, west, ... } on spotsOn
local spotsOn                -- the continent those are on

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

local hops = setmetatable({}, { __mode = "k" })   -- a record's spawns -> yards from one to its nearest neighbour, on average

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

-- Seconds for `count` of what a goal token asks, whether its creature stands alone, and the
-- fights that takes. A thing had as another quest's reward costs that quest, where it isn't done yet
-- (`inner`: this is that quest's own cost, and a reward it needs in turn is not followed).
-- Bought at auction (R.Bought), it is a handle each and a walk to the mailbox, with nothing to fight. `farmed`:
-- what fighting for it or finding it takes, whatever is bought.
local function Effort(token, count, inner, farmed)
	if not farmed and token.kind ~= "c" and token.kind ~= "o" and token.kind ~= "k" and R.Bought(token.id, nil, count) then
		return count * EFFORT.handle + EFFORT.mail, false, 0
	end
	-- (A quest's reward costs that quest: Owed comes back here, a level deeper, with lists of its own.)
	local depth = GP.depth + 1
	-- (An error part way leaves the depth high: what it left is no longer in use.)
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

-- Seconds and fights for objective `index` of a quest: what is left of it for one in the log, all of
-- it for one not taken (EFFORT.asked of each, one of a creature that stands alone). `inner`: as Effort's.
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
	-- (How many it asks, where the data knows: Data/Facts.lua.)
	local asked = D.Asked(id, index)
	local seconds, alone, fights = Effort(token, asked or EFFORT.asked, inner)
	if alone and not asked then
		local one, _, few = Effort(token, 1, inner)
		seconds, fights = one, few
	end
	return seconds, fights
end

-- (The last asked is kept for the one asked next: what it takes, then the fights in it, are asked of each in turn.
-- Kept in the frame it was worked out in, while the log, your level, the drops, the vendors and the build are the same.)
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

function R.Effort(id, index)
	return (EFFORT.Owed(id, index))
end

-- Fights the objective still asks for: kills, and kills for what drops.
function R.Fights(id, index)
	local _, fights = EFFORT.Owed(id, index)
	return fights
end

-- For `count` of an item, whatever quest it is for.
function R.EffortOf(item, count)
	return (Effort({ kind = "i", id = item }, count or 1))
end

function R.FightsOf(item, count)
	return select(3, Effort({ kind = "i", id = item }, count or 1))
end

-- Bought at auction
-- Something players sell that is slow to fight for is bought at the auction house: its place is the nearest
-- auctioneer (GoalPlaces), its stop one like any other, in the route's own order. Stock.lua has the auctioneers,
-- the price book and what you said of it.
--   R.Bought(item[, quest[, count]]) -> true and how many are still to buy, when all of this holds; else false
--   and why not:
--     "bound"      it doesn't change hands (Data.lua: an item's `hands`)
--     "selfFound"  you play without the auction house (the guide's setting)
--     "nowhere"    no auctioneer you can use stands on this continent
--     "early"      you are under Weights.lua's buy_from: early gold is the trainer's
--     "farm"       you said to farm it instead; "none": nobody was selling one a moment ago, and you said later
--     "quick"      fighting for what is left takes no longer than Weights.lua's buy_over seconds a one, by where it
--                  drops (never by the auction itself)
--     "short"      your gold to spare doesn't cover what is left: your gold less what the class trainer is owed
--                  (Train.Reserve), against the price book's price, or buy_spare each while nobody knows one. With
--                  it: the copper you lack (nil with no price known), and what the trainer is owed
--   Something nothing drops, holds or sells is never early or quick: only players have it (Rough Dynamite). It is
--   bought whenever your gold covers it: buy_crafted each while nobody knows its price.
--   count: how many, where the caller knows; else what `quest` still lacks of it, else what the log does, else one.
--   R.Sold(item): it changes hands at all.
-- Worked out once for each item between two builds of the route. R.buys counts the answers that changed.
EFFORT.mail = 90         -- seconds: the walk to a mailbox for what was bought, and the taking
EFFORT.known = 400       -- answers remembered from one build to the next, at most
EFFORT.bought = { built = -1 }
R.buys = 0
function R.Sold(item)
	local data = D.Item(item)
	return data ~= nil and data.hands == true
end
-- Whether only players have an item: nothing drops it, holds it or sells it.
function R.Crafted(item)
	local data = D.Item(item)
	return data ~= nil and not data.sources[1] and not (data.more and data.more[1])
end
-- Seconds fighting for `count` of an item takes, whatever is bought.
function R.Farming(item, count)
	return (Effort({ kind = "i", id = item }, count or 1, nil, true))
end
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
-- Which of a quest's open objectives are bought, as a word: a kept stop stands while it says the same.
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
function R.Bought(item, quest, count)
	local S = ns.Stock
	if not (S and R.Sold(item)) then return false, "bound" end
	-- (By the build they are for, R.Making: while the next is built in turns, the one that stands keeps its own, other.)
	local making = R.Making()
	local kept = EFFORT.bought
	if kept.built ~= making and EFFORT.other and EFFORT.other.built == making then kept = EFFORT.other end
	local uses = S.UsesAuctions()
	if kept.built ~= making or kept.stamp ~= L.stamp or kept.continent ~= W.continent or kept.uses ~= uses
		or kept.said ~= S.version or kept.drops ~= D.dropsVersion or kept.level ~= L.Level() then
		-- (was: each answer as it last stood, a few hundred at most. costs: what your gold is held against.
		-- reserve: what the trainer is owed, asked once, and only where something comes down to gold.)
		-- (Each build's own copy: the one that stands keeps answering with its own meanwhile.)
		local last = EFFORT.bought
		local was, known = last.was or {}, last.known or 0
		if known > EFFORT.known then was, known = {}, 0 else was = keep.Copy(was) end
		kept = { built = making, stamp = L.stamp, continent = W.continent, uses = uses, said = S.version, drops = D.dropsVersion,
			level = L.Level(), answers = {}, was = was, known = known, costs = {} }
		EFFORT.other = last.built == R.built and making ~= R.built and last or nil
		EFFORT.bought = kept
		Shy.MoneyEdges("ShyQuest auction", EFFORT.Gold)
	end
	-- (One number for the three: an item, a quest and a count each have room in it.)
	local key = (item * 1000000 + (quest or 0)) * 1000 + math.min(count or 0, 999)
	local answer = kept.answers[key]
	if not answer then
		local left = count or EFFORT.Left(item, quest)
		local said = S.Said(item)
		local weights = ns.data.weights or NONE
		local crafted = R.Crafted(item)
		-- (Kept before it is reckoned: what it is a reward of may ask for it again.)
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
			-- What it comes to: the book's price, or what the weights say to have spare while nobody knows one.
			local each = S.Cost(item)
			answer.why, answer.priced = nil, each ~= nil
			answer.cost = (each or crafted and weights.buy_crafted or weights.buy_spare or 0) * left
			if kept.reserve == nil then kept.reserve = EFFORT.Reserve() end
			if not kept.costs[answer.cost] then
				-- Your gold crossing that, over what the trainer is owed, is heard: the list is told whole, so the core
				-- weighs it again.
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
		-- (A build's own count is told with it, as it is put in place: keep.Publish.)
		if making == R.built then R.buys = R.buys + 1 else EFFORT.owed = (EFFORT.owed or 0) + 1 end
	end
	if why then return false, why, short, owed end
	return true, answer.left
end
-- Copper kept for the class trainer (Train.lua): the spells due now, and the next level's once it is near.
function EFFORT.Reserve()
	local train = ns.Train
	return train and train.Reserve and train.Reserve() or 0
end
-- What the trainer is owed may have moved (a spell learned, or come due): where your gold was weighed against it,
-- it is weighed again.
function R.Owing()
	local reserve = EFFORT.bought.reserve
	if reserve ~= nil and EFFORT.Reserve() ~= reserve then ns.Refresh(nil, "trainer") end
end
-- (Gold that crosses what one costs: bought, or farmed after all.)
function EFFORT.Gold() ns.Refresh(nil, "gold") end

-- The guide's next steps, live one first, as a walk sees them: { index, north, west, lists =
-- where its work can be done when that is all it asks (Work), whose = the step task each of
-- those is for }. `of`: the first of them with an open action, by kind .. quest ("goal933");
-- `all`: every one of them with it. Lazy, reset on every build.
local ahead
-- (One step of it into `into`: a build in turns walks them a turn at a time, keep.Walked.)
function keep.AheadStep(into, view)
	local step = { index = view.step.index }
	if view.continent == W.continent then step.north, step.west = view.north, view.west end
	local lists, whose, tied = Work(view)
	if lists and #lists > 0 and not tied then step.lists, step.whose = lists, whose end
	-- carried: it ends in a flight or the hearthstone, so the way to the next step is not walked.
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

-- Yards from the player through those steps in order, each piece of work at the place that
-- lengthens the way from the step before to the step after least. `first`: a stop gone to
-- before them; `without`: the step done there.
local function Through(lead, first, without)
	local steps = Ahead()
	local total, north, west = 0, W.north, W.west
	local carried = false        -- the step before flew or hearthed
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
			-- Where the walk goes next: the following step that has a place.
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

-- True when working on a stop's objective now, instead of at the guide's step for it (`at`),
-- shortens the walk through the guide's next steps.
local function Shorter(stop, lead, at, hold)
	if at < 2 or Ahead()[1].index ~= lead.view.step.index then return false end
	return Through(lead) - Through(lead, stop, at) >= FORWARD.gain / hold
end

-- The guide's step among its next few that a stop for a quest's objective stands in for: the
-- first with that quest's work whose every task can be done within FORWARD.camp yards of the stop,
-- so that one visit there sees the step through. nil when there is none. (A step for creatures
-- spread over a zone is not done where the first of them stands, nor is one for another of the
-- quest's objectives somewhere else.)
local function Camped(stop)
	local steps = Ahead()
	for _, at in ipairs(steps.all["goal" .. stop.actions[1].id] or {}) do
		local step, fits = steps[at], true
		if not step.lists then
			fits = step.north ~= nil and W.Between(stop.north, stop.west, step.north, step.west) <= FORWARD.camp
		else
			local near = {}              -- by task: one of its places is this near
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

-- The steps the walk above reckons with, by index (for G.ComesBack: the steps after them).
local function Reckoned()
	local seen = {}
	for _, step in ipairs(Ahead()) do seen[step.index] = true end
	return seen
end

local function Detour(stop, lead, grind)
	stop, lead = Entered(stop), Entered(lead)
	-- (A fight out of reach never goes before the guide's step: Steep.)
	if stop.steep then return false end
	local strict = T.db.guide.nearby == false
	if grind and not strict and stop.kind == "pickup" and stop.actions[1].held then return true end   -- in the bags already
	if not stop.yards or not stop.north then return false end
	-- Timed quests always detour (R.Clock).
	if stop.clock then return true, "clock" end
	-- So does re-taking a failed quest that the lead step needs.
	for _, action in ipairs(stop.actions) do
		for _, asked in ipairs(action.failed and lead.view.actions or {}) do
			if asked.id == action.id and not asked.done then return true, "failed" end
		end
	end
	if strict and not (grind and stop.kind == "turnin") then return false end
	-- Quests to take a short walk off go before work on one already taken, its creatures maybe the very ones
	-- a quest there wants too; something done in a moment (a well to fill) still goes in passing.
	if stop.kind == "goal" and not grind and lead.yards and lead.yards <= RULES.onTheWay then
		local takes, works = false, false
		for _, line in ipairs(lead.view.lines) do
			if line.can and not line.done then
				if line.command == "accept" then takes = true end
				if line.command == "complete" or line.command == "collect" then works = true end
			end
		end
		if takes and not works then
			-- (Once begun a quest is seen through: what all of it still asks.)
			local id, seconds = stop.actions[1].id, 0
			for index in ipairs(L.Goals(id)) do seconds = seconds + R.Effort(id, index) end
			if seconds > 2 * EFFORT.handle then return false end
		end
	end
	-- Hysteresis (RULES.atWork): a detoured objective keeps the lead while the player is at it, as long as
	-- one of the guide's next few steps still has it. None takes it while the player is working on the
	-- guide's own step.
	if stop.kind == "goal" and not grind then
		if detoured["goal" .. stop.actions[1].id] then
			if (stop.among or stop.yards <= RULES.atWork) and Ahead().of["goal" .. stop.actions[1].id] then return true end
		elseif ledStep == lead.view.step.index and (lead.among or (lead.yards and lead.yards <= RULES.atWork)) and AtWork(lead) then
			return false
		end
	end
	local hold = detoured[stop.kind .. stop.actions[1].id] and RULES.stay or 1
	-- A class quest right here or hardly off the way is picked up in passing.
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
	-- sooner: the guide has a step for the objective among its next few, and the walk through
	-- them is shorter with the objective first (Shorter). Not one too high for now. It begins only
	-- with an objective nearer than the guide's step and not far off the way to it, and not where
	-- the guide comes again for a quest still to take; once begun the quest is seen through.
	local soon, sooner
	if stop.kind == "turnin" then
		reach = (grind or placed) and RULES.handInReach or RULES.handInNear
	elseif stop.kind == "goal" then
		reach = RULES.workReach
		local begun = detoured["goal" .. stop.actions[1].id]
		local fair = placed and stop.yards <= FORWARD.reach * hold and (begun or (stop.yards <= lead.yards and extra <= lead.yards * FORWARD.aside))
		-- (The guide's next steps are read only where they can matter.)
		if fair or stop.yards <= reach * hold then soon = Ahead().of["goal" .. stop.actions[1].id] end
		-- Only the guide's own work goes before its step: an objective one of its next few steps has. Walking
		-- over the ground of any other quest never takes the lead, however near.
		if not soon then return false end
		if placed and not grind then
			-- The step the stop stands in for; once begun, the quest's first step ahead will do.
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
		-- The guide's step goes first when it is nearer and the objective is in reach from it. Otherwise the
		-- objective detours in passing, or as the shorter walk.
		local behind = lead.yards * hold < stop.yards and apart <= reach
		return sooner or (not behind and extra <= RULES.inPassing * hold)
	elseif stop.kind == "turnin" and lead.yards <= RULES.atWork and lead.yards * hold < stop.yards then
		-- With the guide's step right here, a turn-in the guide makes later waits.
		local guides = true
		for _, action in ipairs(stop.actions) do
			if action.kind == "turnin" and not G.HandsIn(action.id) then guides = false end
		end
		if guides then return false end
	end
	if extra <= RULES.onTheWay * hold then return true end
	if stop.yards > lead.yards * hold then return false end
	-- Nearer but off the way: a turn-in the guide makes later detours only if it no more than
	-- doubles the walk to the guide's step.
	if stop.kind == "turnin" and extra > lead.yards * hold then
		for _, action in ipairs(stop.actions) do
			if action.kind == "turnin" and not G.HandsIn(action.id) then return true end
		end
		return false
	end
	return true
end

-- A side step ("along the way") leads while the player is where it is done: right there, or
-- nearer than the main step and hardly off the way. The card reads `stop.here`.
local wasHere = {}           -- step indexes that led this way last time

local function Here(stop, lead)
	if not stop.side or not stop.yards or not stop.north or T.db.guide.nearby == false then return false end
	local hold = wasHere[stop.view.step.index] and RULES.stay or 1
	if not lead or not lead.yards or not lead.north then return stop.yards <= RULES.workReach * hold end
	if stop.yards > lead.yards * hold then return false end
	if stop.yards <= RULES.workReach * hold then return true end
	local extra = stop.yards + W.Between(stop.north, stop.west, lead.north, lead.west) - lead.yards
	return extra <= RULES.onTheWay * hold
end

-- Orders the live steps: side steps that are here (nearest first), then the rest.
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

-- Guide-only mode: removes pickups the guide doesn't use from the route (their pins fade,
-- Pins.lua). Failed quests, items already in the bags and class quests stay.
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

-- True when the player chose to also quest in this zone (ns.char.zones, asked by Notice.lua).
function R.Extras(map)
	return ns.char.zones[map or W.map or 0] == true
end

-- Quests in the log the guide doesn't use, less those kept (ns.char.kept), in a chosen zone, or complete.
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
-- Where the way to the next stop rides (a flight, a boat, a zeppelin, the Skyborne's airboat, the tram, a
-- portal), each ride comes before it as a stop of kind "fly": the flight master, the dock or the tower, the
-- tram's door, the portal; `ferry` says which for any but a flight, and `land` where it lands. The way is
-- ShyWay's (Shy.Way.Journey: on foot over the ground, and by every ride there is), the one the arrow
-- and the maps show. Only from the player to the lead stop or the guide's step, and on from where its rides
-- land; rides between guide steps are the guide's. The journey to a stop is kept while it is about as quick
-- as any other (Journey's lead), so the card doesn't turn from one way to another and back.
local FLIGHT = {
	walkSpeed = 7,  -- yards a second on foot, where no way over the ground is known
	masterReach = 150,  -- yards from a flight point within which its flight master is looked for
}

local points, pointsFor, pointsFrom   -- flight points of the player's faction, which faction, and of what stops

-- The flight points (ShyWay's stops, Shy.Way.Stops): { name, town, key, continent, north, west, node }.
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

-- The flight master at a flight point: { npc, map, x, y }.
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
-- (For whoever sends the character to a flight master: Flights.lua.)
R.FlightPoints, R.FlightMaster = Points, Master

-- Seconds from one place to another: the quickest way there is (on foot, flying, sailing), as ShyWay
-- finds it; the walk over the ground (W.Walked) while that is still being worked out.
-- Then whether that is final: the journey is known (not still being worked out, nor the walk reckoned instead).
-- And whether it is settled: nothing more is being worked out for it (a walk too long to work out, or no way
-- known at all, stays as it is reckoned), so asking again gives the same.
-- Last, whether it stopped on its own time (ShyWay's `paused`): nothing goes on with it but asking again, so the
-- errands are fitted again on the next beat (R.Paused). A caller that keeps an answer keeps none that paused.
function R.Travel(continent, north, west, toNorth, toWest, done)
	local journey, state, paused = Shy.Way.Journey(Shy.Way.Place(continent, north, west), Shy.Way.Place(continent, toNorth, toWest),
		done and { done = done } or nil)
	paused = state == "working" and paused == true
	if paused then R.Paused() end
	if journey then return journey.seconds, state == nil, state ~= "working", paused end
	-- (No journey: the walk's yards, as the character goes them.)
	return Shy.Way.Paced(W.Walked(continent, north, west, toNorth, toWest) / FLIGHT.walkSpeed), false, state ~= "working", paused
end
-- A journey an errand asked for stopped on its own time: it is asked again when the errands are fitted, a beat on.
function R.Paused()
	if ns.RefreshErrands then ns.RefreshErrands() end
end

-- How a ride's stop reads on the card: where it is boarded, its heading and its strip. What each is called
-- and its sign are ShyWay's (Shy.Way.RIDES).
local RIDE = {
	-- (An airboat: the Skyborne's airship, to and from their isle; players call it an airship.)
	places = { boat = "Dock", zeppelin = "Zeppelin tower", airboat = "Airship landing", tram = "Deeprun Tram", portal = "Portal" },
	headings = { boat = "SAIL THERE", zeppelin = "FLY THERE", airboat = "FLY THERE", tram = "RIDE THERE", portal = "STEP THROUGH" },
	strips = { boat = "Sail there", zeppelin = "Fly there", airboat = "Fly there", tram = "Ride there", portal = "Step through" },
}
local journeys = {}          -- the journey to each stop on the last route, by the stop's key (Key)

-- What a ride is called ("Boat") and its sign ("sail": Marks.lua; nil for one with none of its own).
local function RideLook(by)
	local look = Shy.Way.RIDES[by]
	return look and look.word or "Boat", look and look.sign ~= "flight" and look.sign or nil
end

-- What a stop of ShyWay's is called on the card: a flight point by its town, a portal by the map it is on.
local function Town(stop)
	if stop.by == "flight" then return (stop.name or ""):match("^[^,]+") end
	if stop.by == "portal" and stop.map then return W.MapName(stop.map) end
	return stop.name
end

-- The flight point of a flight master stop, for its master.
local function PointOf(stop)
	for _, point in ipairs(Points()) do
		if point.node == stop.node then return point end
	end
end

-- A place of ShyWay's (a stop of a journey) as a stop's place: map, x, y in UNITS, and where it is.
local function Spot(stop, place)
	stop.continent, stop.north, stop.west = place.world, place.north, place.west
	if place.map then stop.map, stop.x, stop.y = place.map, math.floor(place.x * UNITS + 0.5), math.floor(place.y * UNITS + 0.5) end
	return stop
end

-- The stop of kind "fly" for a ride of a journey (leg): the flight master to talk to, the dock, the tower,
-- the tram's door or the portal. aloft, timed: its seconds (a crossing's with the wait), and whether they
-- were kept from riding it. land: where it lands.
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
		-- (Half a round is the wait on average: a boat leaves each dock once a round.)
		local every = leg.every and math.max(1, math.floor(leg.every / 60 + 0.5)) or nil
		stop.ferry, stop.leg, stop.crossing, stop.aloft = leg.by, "ferry" .. leg.ride, leg.ride, leg.seconds
		-- (Its own height: a road runs over Stormwind's tram hall, and the way must end in the hall.)
		stop.up = from.up
		stop.heading, stop.strip, stop.mark = RIDE.headings[leg.by], RIDE.strips[leg.by], select(2, RideLook(leg.by))
		stop.note = every and ("Leaves about every %d min"):format(every) or nil
	end
	-- (A ride after a crossing leaves from another continent: no distance to it from here.)
	stop.yards = stop.continent == W.continent and W.WalkTo(stop.north, stop.west) or nil
	return stop
end

-- What a journey still being found waits on, as the head says it: the walk the ground is timing, by the stop at
-- one end ("Timing the walk to Ironforge").
-- best: with the quickest found so far ("Timing the walk from Thelsamar  ·  so far 21 min").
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

-- What a stop is from one route to the next: its kind and its quest, the guide's step, or the zone.
local function Key(stop)
	local first = stop.actions and stop.actions[1]
	return stop.kind .. ":" .. tostring((stop.way and stop.way.id) or (first and first.id) or (stop.view and stop.view.step and stop.view.step.index)
		or (stop.zone and stop.zone.name) or "")
end

R.ERRAND_FLY = 800   -- yards (straight): a leading errand farther than this is given a journey (a flight)
R.journeyKept = {}   -- by stop (Key): { journey, the place it is to, its level and height, where it was from }
R.finds = {}         -- by stop (Key): when its journey began to be found, while it still is
R.journeysOpen = nil -- true while a journey of the route as last built was still being worked out (ShyQuest.lua builds it again)
R.JOURNEY_SLACK = 100 -- yards farther from the stop than when its journey was worked out before it is again
R.JUMP = 60          -- yards between two pulses that nobody runs: a hearthstone, a portal
R.JOURNEY_PAUSES = 20  -- a journey asked again this often at most in a build, where it stopped on its own time
R.FIND_MOST = 60     -- seconds a stop's journey may be worked out before it is given up for now

-- Where a journey first boards a ride, on the continent it sets out on. Nil where it walks all the way.
local function Boards(journey, world)
	for i = 1, journey and journey.n or 0 do
		local leg = journey[i]
		if leg.by ~= "walk" then
			return leg.from and leg.from.world == world and leg.from.north and leg.from or nil
		end
	end
end

-- Told where you are at every pulse (ShyQuest.lua). A kept journey sets out from where you walked. Carried by
-- a flight or a boat, or moved further than anyone runs, you're somewhere else, and each is worked out again.
-- Being flown nearer to the stop isn't walking along its journey. ("Fly to Ironforge" stayed after landing there.)
function R.Moved(carried, north, west)
	local wasNorth, wasWest = R.movedNorth, R.movedWest
	R.movedNorth, R.movedWest = north, west
	local jumped = north and wasNorth and (north - wasNorth) ^ 2 + (west - wasWest) ^ 2 > R.JUMP * R.JUMP
	if (carried or jumped) and next(R.journeyKept) then
		wipe(R.journeyKept)
		keep.wiped = keep.wiped + 1
	end
end
-- In a build in turns (s: where it is; over: whether the turn is spent) a stop at a time: nil until done.
local function WithJourneys(route, s, over)
	s = s or {}
	if not s.out then
		R.journeysOpen = nil
		-- (Under a loading screen or in a dungeon no way is worked out, Shy.Way.Held: none is asked for, and the
		-- head finds nothing.)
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
		-- (The quests you picked still ahead: the way goes on through each of them, and stops after the last.)
		s.picks = 0
		for _, stop in ipairs(route) do
			if stop.picked then s.picks = s.picks + 1 end
		end
		s.here = Shy.Way.Place(W.continent, W.north, W.west)
		s.on, s.at = true, 0   -- still before the lead; s.last: the kind of the previous stop
		-- (s.origin: the stop the way on starts from, its ident; nil: where the character stands. s.carried: that
		-- stop carries the character off, the hearthstone: the way on starts where it lands.)
		if over and #route > 0 and over() then return nil end
	end
	local guided, out, now = s.guided, s.out, s.now
	local picks, here, on, last, origin, carried = s.picks, s.here, s.on, s.last, s.origin, s.carried
	local didWork = false
	while s.at < #route do
		s.at = s.at + 1
		local stop = route[s.at]
		-- Not to an unchosen zone, an errand, or a second guide step in a row. (But an errand that leads,
		-- nothing before it: a trainer a city away is flown to like anything else, not run to.)
		-- (Only one a good way off: working a journey out asks the ground of every flight point near, and
		-- an errand near enough to walk to is walked to.)
		local leadingErrand = stop.kind == "errand" and #out == 0 and stop.north
			and W.Between(W.north, W.west, stop.north, stop.west) > R.ERRAND_FLY
		-- (stop.finding: its way is still being worked out. The arrow says so in the head.)
		stop.finding, stop.doing, stop.noWay = nil, nil, nil
		if on and stop.north and (stop.kind ~= "zone" or stop.chosen) and (stop.kind ~= "errand" or leadingErrand)
			and not (stop.kind == "guide" and last == "guide") then
			local from = debugprofilestop()
			local level, up = W.Prefer(stop)
			local key = Key(stop)
			-- Whether to fly or walk is worked out once for a stop and kept (R.journeyKept): the same stop to the
			-- same place is the same journey however you walk, until the route leads somewhere else, or a flight
			-- point is learned or what you can do changes (SHY_TERRAIN, below).
			local fromN, fromW = here.north or W.north, here.west or W.west
			local kept = R.journeyKept[key]
			local journey, state
			-- (Walking along it only brings you nearer; farther from the stop than when it was worked out, you
			-- were carried off or went the other way, and it is worked out again.)
			local away = W.Between(fromN, fromW, stop.north, stop.west)
			-- (Nearer the stop isn't enough where it rides. Walking along it also brings you nearer its first ride.
			-- Farther from that, you took another way there, by the road or a swim. "Fly to Menethil Harbor"
			-- stayed after you'd walked into Menethil.)
			local board = kept and kept.board
			local strayed = board and W.Between(fromN, fromW, board.north, board.west) > kept.boarding + R.JOURNEY_SLACK
			-- (Kept only through a walk: a route chosen again for anything else, a quest or a setting, works it
			-- out again; those are seldom, a walk's every few dozen yards.)
			-- (And only from the same start: a journey from here is not the one from where an errand before it
			-- leaves the character, a bank or where the hearthstone lands.)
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
				-- (Stopped on its own time, it goes on when asked again: now while the turn lasts, else the build's next
				-- turn. One that waits on the ground is not asked again: `done` says when.)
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
				-- (One still being worked out is the quickest known so far, not yet the journey: never kept, never
				-- shown as the way, and the route is built again once more is known, R.journeysOpen. The journey
				-- last found to this stop stands meanwhile, or none: the stop itself, saying what is worked out.)
				-- (Still not known R.FIND_MOST seconds on: given up for now. The stop is led to as it stands, the
				-- straight line, and the journey is only taken if it comes to be known.)
				R.finds[key] = state == "working" and (R.finds[key] or GetTime()) or nil
				if state == "working" and GetTime() - R.finds[key] > R.FIND_MOST then
					R.journeyKept[key] = nil
					journey = journeys[key]
				elseif state == "working" then
					R.journeyKept[key], R.journeysOpen = nil, true
					-- A first finding says so in the head and holds the walk back a moment (W.Finding). Found again with
					-- one already known (the paths changed, a flight point learned), that one stays the way: the head
					-- and both maps keep it until the new one is known, so they never go blank together or apart.
					if not journeys[key] then
						stop.finding, stop.doing = true, R.Doing(journey)
						-- (Since when: the walk there is held back only a moment, W.Finding.)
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
			-- The lead's way while the hearthstone is still weighed against it, with no way shown yet (Hearth.lua):
			-- held back, so a flight never leads a moment before the stone does. The head says what is worked out.
			if #out == 0 and not journeys[key] and ns.Hearth and ns.Hearth.Weighing and ns.Hearth.Weighing(stop) then
				journey, state, R.journeysOpen = nil, "working", true
				stop.finding, stop.doing = true, "Weighing your hearthstone"
				stop.findingSince = R.finds[key] or GetTime()
			end
			if state ~= "working" then R.finds[key] = nil end
			-- (No path at all on this continent: the best guess at why, for the head and the card. NoPath.lua.)
			if not journey and state ~= "working" and here.world == stop.continent then
				stop.noWay = Shy.Way.NoWay(here.world, here.north, here.west, stop.north, stop.west)
			end
			Shy.Clock("route: journeys"):Lap(debugprofilestop() - from)
			if journey then
				-- (One still being worked out is no way followed yet: the last one known stays the lead.)
				now[key] = state ~= "working" and journey or journeys[key]
				for i = 1, journey.n do
					if journey[i].by ~= "walk" then
						local ride = RideStop(journey[i])
						-- (A ride on the way to a stop of your own route says whose way it is.)
						if stop.kind == "way" or stop.picked then
							local whose = stop.owner and stop.way and stop.way.caption or "YOUR ROUTE"
							ride.heading = whose .. "  \194\183  " .. (ride.heading or "FLY THERE")
						end
						-- (... and wears its trail's color: a place someone suggested.)
						ride.color = stop.color
						-- (Whose ride it is: R.RefitErrands keeps it with that stop.)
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
			-- (Carried off: the way on is from where it sets the character down, so no flight from here follows
			-- the hearthstone to the same place.)
			here, origin, carried = Shy.Way.Place(stop.lands.continent, stop.lands.north, stop.lands.west), R.Ident(stop), true
		end
		last = stop.kind
		-- No more after the guide's step, or without a guide after the lead stop. (Your route's stops are
		-- each gone to in turn: the rides between them too.)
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

-- A journey still open is asked again a second on, news or none. The ground tells only of a walk it was working
-- out; one it had no room for is waited on by nobody, and the stop stood "finding" until you walked on.
function R.Recheck()
	if R.rechecking then return end
	R.rechecking = true
	C_Timer.After(1, function()
		R.rechecking = nil
		if ns.JourneyKnown then ns.JourneyKnown() end
	end)
end

-- The flight points the character knew before ShyWay kept them (ns.char.flights, by name): ShyWay's now,
-- once, and this addon's list let go. (Kept while ShyWay is off: there is no one to hand it to.)
Shy:On("SHY_LOGIN", function()
	if Shy.Way.missing or not (ns.char and ns.char.flights) then return end
	for _, point in ipairs(Points()) do
		if point.node and ns.char.flights[point.key] then Shy.Way.Learn(point.node, true) end
	end
	ns.char.flights = nil
end)

-- Errands
-- Stops that aren't quests (trainer, vendor, talents), found at run time by Train.lua, Bags.lua
-- and Spec.lua. An errand never blocks the guide and can't be singled out.
--
--   R.AddErrand(id, find)    find(lead, route) runs on every build and returns a stop or nil:
--         title         row title, one line
--         lines         lines under it when it leads the card: { text, ... }
--         caption       card heading when it leads
--         rows()        the same lines laid out, for the card when it leads: Card.lua's entries ({ text,
--                       color, right, rightColor, icon }), in place of `lines` there
--         map, x, y     position (none: nothing to walk to)
--         deed          with no position, what to do where you stand, as the head says it while it leads:
--                       { text, picture } (picture: a Shy.Art subject, shown before the text)
--         thing, who    the NPC, for the map
--         with          other NPCs to speak to at the same place: { npc, ... }, marked and targeted too
--         mark          the NPC's sign (Marks.lua SIGN: "sell", "train"), also on their nameplate
--         first         worth doing now (see R.Passing, which says when a place is worth going to):
--                       it heads the card's errands. It never moves the route. Only an errand you
--                       take (R.Take) goes before the guide's step.
--         route         part of the way, not a suggestion: worth doing now (`first`), it leads as if taken. For
--                       what stands in for a guide's own step (the hearthstone, a home inn, a flight path:
--                       their steps count as done meanwhile), and what the lead can't be done without (a quest
--                       item in the bank, a class quest in the town you're in)
--         yours         you chose it in its own menu (Stock.lua: the auction house): it leads as if taken
--         waits         never before what leads this time, though you took it: it waits for what is
--                       done right where the player stands (Stash.lua: a trip to the bank)
--         away          it carries the character off (the hearthstone): among those that go first it is
--                       the last, after everything there is to do on this side of it
--         lands         where it sets the character down ({ continent, north, west }): the rides to what
--                       comes after it are worked out from there
--         urgent        leads the whole route, before a singled-out stop, a flight or a zone, and has
--                       the lit mark and the trail on the maps, where no ground is lit meanwhile
--                       (Death.lua: nothing else can be done)
--         tone          a kind of its own to show (Marks.lua KIND) in place of a sign: its mark's
--                       emblem and color; among: that kind while the player stands where it is done,
--                       and found: what the card and the arrow say then
--         strip         its hover's heading, in place of "On your way"
--         tip(tip), menu(root), click()    tooltip extras, menu extras, row click (default: point the way)
--       lead: the stop that would lead otherwise. route: the stops of this build, its errands aside.
--     name: what it is called where it can be turned back on ("Class trainer"); one with no name (getting
--       back to life) can't be put away.
--     reads: { bags = false } for a finder that reads nothing in the bags. A fitting asked only by the bags
--       (R.bagsOnly) gives it the answer it gave last time.
local ERRAND_NEAR = 120      -- yards: an errand this near is done now
local errands, errandIds, errandNames = {}, {}, {}
local ranFirst = {}          -- errand ids that were worth doing now last time
local errandsFound = false   -- the last build had an errand: a fight can hold it back or take it off

keep.bagless, keep.answers = {}, {}   -- id -> true: reads no bags; id -> the stop it found last (false: none)
keep.askedAt = { continent = {}, north = {}, west = {} }   -- id -> where you stood when it was found
keep.STILL = 2   -- yards: standing where an errand was found
-- (`continent`, `north`, `west`: where it was asked, for a build's answers put in place as it ends.)
function keep.Asked(id, continent, north, west)
	local at = keep.askedAt
	if continent == nil then continent, north, west = W.continent, W.north, W.west end
	at.continent[id], at.north[id], at.west[id] = continent, north, west
end
-- A build in turns keeps its answers on its own (E.answers) until it is put in place: a refit between turns reads
-- the last ones still. keep.FORGET: one to let go of.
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

-- Errands put away from a row's menu with one click: off for this character, across reloads, until
-- turned back on in the card's menu (Errands). ns.char.hushed: id -> true.
function R.Hushed(id)
	local hushed = ns.char and ns.char.hushed
	return hushed ~= nil and hushed[id] == true
end

function R.CanHush(id)
	return id ~= nil and errandNames[id] ~= nil
end

-- What an errand is called where it can be turned back on ("Class trainer"), or nil.
function R.ErrandName(id)
	return errandNames[id]
end

function R.Hush(id, hushed)
	if not ns.char or not errandNames[id] then return end
	ns.char.hushed = ns.char.hushed or {}
	ns.char.hushed[id] = hushed and true or nil
	ns.Refresh()
end

-- Errands that serve the quests you have, or getting back to life: kept without levelling help (ns.Levelling).
local ALWAYS = { death = true, bank = true, mailbox = true }

-- The errands you turned off from their own row's menu ("Turn this errand off"), each as a checkbox to tick back
-- on. They are the last section of the Errands list (Card.lua, ns.ERRAND_SECTIONS: "off"). With none turned off,
-- the section has no rows and the menu leaves its heading out.
ns.CardSwitch("off", function(root)
	local levelling = ns.Levelling()
	for _, id in ipairs(errandIds) do
		if R.Hushed(id) and errandNames[id] and (levelling or ALWAYS[id]) then
			root:CreateCheckbox(errandNames[id], function() return not R.Hushed(id) end, function() R.Hush(id, not R.Hushed(id)) end)
		end
	end
end, true)

-- Whether a fight can change the route as last built. A fight only ever holds an errand back (a finder's
-- `busy`) or takes it off (none in a fight); nothing else in a build asks about one.
function R.FightMatters()
	return errandsFound
end

-- Too high for you: the level of what ordinarily lives round a place (Shy.Way.Danger) where that is 10 levels over
-- you or more, the gap at which the game shows them as skulls. An errand there is never suggested, nor on the way:
-- its row stays, dim, and goes only when you take it. Not where you stand among the same or worse already. nil:
-- it isn't, or nothing is known there.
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
-- An errand off the way is weighed against the guide's way ahead: the walk it adds now, against
-- the least it adds between two of the guide's next places. Looked at as far as WAIT.soon yards on,
-- and no farther than a step that flies or hearths (the way after it is not walked). Kept while
-- the guide's place stays where it is, for WAIT.again seconds at most, as Hearth.lua keeps its own.
local WAIT = {
	soon = 1500,  -- yards of the guide's way that count as soon
	steps = 12,  -- its places looked at, at most
	nearer = 2 / 3,  -- a place ahead is waited for when it adds no more than this share of the walk added now
	again = 30,
}
local soon = {}

local function Soon()
	local main = G.active and G.active[1]
	local key = main and (tostring(G.current) .. ":" .. main.step.index) or nil
	if not key then return nil end
	if soon.key ~= key or GetTime() - soon.at > WAIT.again then soon = { key = key, at = GetTime(), places = G.Places(WAIT.steps) } end
	return soon.places
end

-- The least walk a place adds anywhere on that way, in a straight line, or nil when the way does
-- not come by. `strong`: only before the guide's next fight (what makes the character stronger
-- is not put off past one).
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

-- Where the walk to what leads goes: where its journey is boarded (the flight master, the dock) when it is ridden
-- to, else the stop itself. Then whether that is known: its journey is worked out (WithJourneys keeps it), or
-- it is a stop no journey is worked out for. nil: what leads has no place on this continent, or the hearthstone
-- takes you toward it.
local function WalkTarget(lead)
	if not (lead and lead.north and lead.continent == W.continent) then return nil end
	-- (As WithJourneys has it: a zone only once chosen, an errand only a good way off.)
	local ridden = not Shy.Way.missing and (lead.kind ~= "zone" or lead.chosen)
		and (lead.kind ~= "errand" or W.Between(W.north, W.west, lead.north, lead.west) > R.ERRAND_FLY)
	if not ridden then return lead.continent, lead.north, lead.west, true end
	local kept = R.journeyKept[Key(lead)]
	if not (kept and kept.toN == lead.north and kept.toW == lead.west) then return lead.continent, lead.north, lead.west, false end
	-- (Its journey sets out where the hearthstone lands: nothing is walked from here toward it, so nothing is
	-- on the way to it. Read as a walk from here, a far camp looked on the way.)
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

-- What R.Passing last said of each errand from ways that were known: { key = the place and where the walk
-- goes, passing }. Asked while a way is still being worked out, or with no time left in the build to ask it,
-- it says that again: a guess never decides, and a guess that differs never takes an answer back.
local passed = {}

-- True when a place is to be gone to now, with RULES.stay hysteresis; also returns the distance.
--   Within `reach` yards (default ERRAND_NEAR), or nearer than where the walk to what leads goes (WalkTarget:
--   the flight master, for a flight) and within RULES.onTheWay of the path to it: in passing.
--   `worth`: yards of walk the errand may add when it is not in passing. It goes when the walk it
--   adds now is within that and the guide's way soon (Least) does not come a good deal nearer
--   (WAIT.nearer); `strong` as there. Without `worth` an errand only ever goes in passing, so one that
--   matters has to say what it is worth: a trainer 400 yards off every way was never led to.
-- An errand you took is always on the way. One where what lives is far over you never is (R.Risky).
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
		-- The walk it adds: there and on to where the walk goes, less the way to that. With nowhere to go on to,
		-- the walk there.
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
			-- (Straight lines against a straight line: the way ahead is not asked of the ground.)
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
			-- Replace rather than mutate in place so a build's shallow copy of `passed` never alters the standing route.
			passed[id] = { map = map, x = rx, y = ry, toC = toCVal, toN = rtn, toW = rtw, passing = passing }
		end
		return passing, yards
	end
	return same and rec.passing, yards
end

-- Returns the errands that go first, the rest, and those that lead everything.
-- Only what you took or asked for goes first. The rest are the card's errands: what is worth doing now
-- on top, then the nearest. R.held: the route is chosen again only for a walk (ShyQuest.lua). Then what
-- was worth doing now still is, so two near ones don't trade places at every step.
-- Without levelling help only the ALWAYS errands are asked for.
-- In a build in turns (E: where it is, over: whether the turn is spent) each finder is a step of its own, and what a
-- finder works out over turns (R.AddWarm) is worked out first. nil until it is done.
keep.warmers = {}
function R.AddWarm(fn) keep.warmers[#keep.warmers + 1] = fn end
function keep.SortRest(a, b)
	if (a.soon == true) ~= (b.soon == true) then return a.soon == true end
	local ay, by = a.yards or 0, b.yards or 0
	if ay ~= by then return ay < by end
	return keep.sortOrder[a] < keep.sortOrder[b]
end
function keep.SortFirst(a, b)
	-- (What carries the character off waits for every other errand that goes first: they are on this
	-- side of it, and gone or a journey back once it is used. Not even one that led stays ahead of them.)
	if (a.away == true) ~= (b.away == true) then return b.away == true end
	local led = keep.sortLed
	if led and (a.errand == led) ~= (b.errand == led) then return a.errand == led end
	return (a.yards or 0) < (b.yards or 0)
end
local function Errands(lead, route, E, over)
	E = E or {}
	if not E.order then
		E.first, E.rest, E.now, E.urgent = {}, {}, {}, {}
		E.was, E.held = ranFirst, R.held and ranFirst ~= nil
		E.stepTaken = R.StepTaken() ~= nil   -- (a step you took goes before what leads only for being worth it)
		E.levelling = ns.Levelling()
		E.order, E.count = {}, 0   -- stop -> the order found in; id -> true: found
		-- (What each costs: gold that crosses one fits the errands again, so a grey row turns ready and back.)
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
		-- pcall: one finder's error must not break the route. (Each timed on its own: the task manager names the slow one.)
		local tick = debugprofilestop()
		local ok, stop = true, nil
		local answers, staged = keep.answers, E.answers
		if not R.Hushed(id) and not R.errandAside[tostring(id)] and (levelling or ALWAYS[id]) then
			-- (Only the bags changed, and you stand where it was asked: what reads none of them says what it said.)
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
			-- Short of gold for it: still a row, grey, and its menu says so (Card.lua). It's never on the way, and it
			-- never leads unless you take it.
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
			-- Too high for you there (R.Risky): a dim row that's never on the way, and its card line says why. It
			-- goes only if you take it. (Getting back to life goes anywhere.)
			stop.risky = not stop.urgent and R.Risky(stop.continent, stop.north, stop.west) or nil
			if stop.risky and not (stop.yours or R.errandLed == id) then stop.first = nil end
			local soon = stop.first == true
			if held then soon = was[id] == true end
			if stop.short or (stop.risky and not stop.yours) then soon = false end
			if soon then now[id] = true end
			stop.soon = soon or nil
			-- (What you took leads until it is done or no longer offered. So does what is part of the way while it is
			-- worth doing now.)
			-- (A step of the guide you took goes before what would lead only for being worth it.)
			local taken = stop.yours or R.errandLed == id or (stop.route and soon and not stepTaken)
			-- (One that waits for what is done right here stands behind it.)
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
	-- (What you took is let go once its finder has nothing more: it's done. Not in a fight, where most have nothing.)
	if led and not order[led] and not InCombatLockdown() then R.errandLed = nil end
	return first, rest, urgent
end

-- The first stop that isn't a flight or an errand.
function R.Lead()
	for i, stop in ipairs(R.stops) do
		if stop.kind ~= "fly" and stop.kind ~= "errand" then return stop, i end
	end
end

-- Where the route takes you now: its first stop that isn't a ride on the way (an errand that goes first is it).
function R.Heading()
	for _, stop in ipairs(R.stops) do
		if stop.kind ~= "fly" then return stop end
	end
end

-- Positioned stops before the guide's step, for the map to number (Pins.lua). Without a guide:
-- only when a flight or an errand comes before the lead stop.
function R.Before()
	local list, guided = {}, false
	for _, stop in ipairs(R.stops) do
		if stop.kind == "guide" then guided = true end
	end
	for _, stop in ipairs(R.stops) do
		if stop.kind == "guide" or stop.kind == "zone" then break end
		-- (An urgent stop is no numbered place: it has the lit mark.)
		if stop.north and not stop.urgent then list[#list + 1] = stop end
		if not guided and stop.kind ~= "fly" and stop.kind ~= "errand" and stop.kind ~= "way" and not stop.picked then break end
	end
	-- (Your route's stops are numbered always, the quests you picked with them: the map's numbers are its order.)
	local first = list[1]
	if not guided and not (first and (first.kind == "fly" or first.kind == "errand" or first.kind == "way" or first.picked)) then return {} end
	return list
end

-- Keeping stops
-- A stop that is the same stop from one build to the next keeps its table: the build's fresh one is
-- poured into it, so whoever holds it sees it as it now is and knows it for the same. What it is (its
-- ident): the NPC or quest a quest stop is for, the guide's step, the errand, the ride, the zone, your
-- route's place. What it shows is a print of what the build wrote into it and of the log's word on its
-- quests: its version counts up exactly when one of those changes. R.changes says what came, went, changed
-- and whether the order moved: { built, added, removed, changed, moved, same }; offeredSame: the catch-up steps
-- are as they were. `recolored`: only the theme changed (R.Recolor), so the stops in `changed` show new colors
-- and nothing was chosen again. `whole`: what shows changed though the stops didn't (a setting, a landing).
-- (Each print is the values themselves, one after another, held by the stop's ident and written over in
-- place as the next build's is walked: a stop the same as last time makes nothing.)
keep.stops, keep.offered, keep.MOST, keep.prints, keep.n = {}, {}, 600, { stops = {}, offered = {} }, 0
-- (One print a stop on the route. Let go, the next build tells every stop as changed once.)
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

-- A stop's key: what its pin, the ground's ask for it and what was picked on the map know it by. Kept on the stop.
-- as: the stop of the route (nil), a catch-up step ("catch"), an errand's own pin ("errand"), a zone's ("zone"), or the
-- leading pin's, where the stop has no key yet ("lead"). (A stop of your route keeps the key Plan gave it.)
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

-- Fields a stop is kept by, not what it shows; and tables that are the data's, known by themselves.
-- (And what its readers note on it as they draw it: the vendor near it, Pins.lua.)
keep.SKIP = { yards = true, ident = true, version = true, index = true, key = true, aside = true, unfolded = true,
	serviceAt = true, serviceMap = true, atService = true }
keep.SAME = { guide = true, step = true, parts = true, thing = true, npc = true, zone = true, places = true, ground = true,
	points = true, way = true, ghosts = true, entry = true, quest = true, members = true }
-- Where the route stood a stop (Stand's spot, with what it cost from here): its place is the stop's own.
keep.THERE = { stands = true }

-- One value of the print, at the next place in it (keep.print, keep.n): written over where it differs, and the
-- first place that did noted (keep.differs, with the field it was under).
function keep.Mark(value)
	local n = keep.n + 1
	keep.n = n
	local print = keep.print
	if print[n] ~= value then
		if not keep.differs then keep.differs, keep.at = true, keep.field end
		print[n] = value
	end
end

-- What a value says, at most keep.MOST values in all (past that, a table is itself: a stop that says that much
-- is taken to have changed). A table the data's, or deep, is itself; a number past a whole one is as printed.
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
	-- (Its fields in one order whatever the table's own: a stop kept from the last build, poured into and grown
	-- since, walks its fields in another order than a fresh one, and read so it was told as changed every time.)
	local keys = keep.keys[depth]
	-- (Numbers, then names, each sorted as the language sorts them: a sort that calls back for every two keys is most of
	-- what a print costs. Keys of any other kind are rare: those go by keep.Before.)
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
-- The order a print walks a table's fields in: numbers, then names, each in their own order.
keep.keys = { [0] = { n = 0 }, { n = 0 }, { n = 0 }, { n = 0 } }
keep.names = { [0] = { n = 0 }, { n = 0 }, { n = 0 }, { n = 0 } }
keep.RANK = { number = 1, string = 2 }
function keep.Before(a, b)
	local ta, tb = type(a), type(b)
	if ta == tb then return (ta == "number" or ta == "string") and a < b end
	return (keep.RANK[ta] or 3) < (keep.RANK[tb] or 3)
end

-- The log's word on a quest a stop is about: its counts and whether it is done.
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

-- Walks `stop` over `print` (the last build's for its ident): written over with what it says now. Whether it
-- says anything otherwise, and the first field that does.
-- (print.put: how much of it is the stop's own fields, before the log's word.)
function keep.Print(stop, print)
	keep.print, keep.n, keep.differs, keep.at, keep.field = print, 0, false, nil, nil
	keep.Put(stop, 0)
	print.put = keep.n
	return keep.Logged(stop, print)
end
-- A stop that is the very table its print was made from, and that nothing has built into since (a fitting of the
-- errands leaves the other stops as they stand): its fields print as they did, so only the log's word is walked.
function keep.Reprint(stop, print)
	keep.print, keep.n, keep.differs, keep.at, keep.field = print, print.put, false, nil, nil
	return keep.Logged(stop, print)
end
-- The log's word on the stop's quests, after its fields, and the print cut to its length.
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

-- The print as words, for finding faults.
function R.Version(stop)
	local print = {}
	keep.Print(stop, print)
	for i = 1, print.n do print[i] = tostring(print[i]) end
	return table.concat(print, " ")
end

-- Pours `fresh` into `kept`: nothing of the old is left, all of the new is there.
local function Pour(kept, fresh)
	for k in pairs(kept) do kept[k] = nil end
	for k, v in pairs(fresh) do kept[k] = v end
end
-- A stop that says the same as it did stays as it stands, with what its readers hung on it (its key, the pins' notes).
-- Only what the print doesn't hold is taken from the build: how far it is, where the route stood it, its functions.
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

-- The list made by this build, with each stop that was there last time in the table it had; `was`: the
-- last build's by ident, made over to this one's. Returns what came, went and changed, and whether the
-- order of what stayed moved.
-- A stop's ident in a list: a second stop of the same one is "#2". seen: the idents so far.
function keep.Ident(stop, seen)
	local ident = R.Ident(stop)
	seen[ident] = (seen[ident] or 0) + 1
	if seen[ident] > 1 then ident = ident .. " #" .. seen[ident] end
	return ident
end
-- What Keep makes of a list's stops, worked out before it in turns (made: one { ident, print, differs, field } a stop,
-- and made.seen). Each print is a copy of the last build's, walked over: the last build's stay as they are until Keep
-- takes these in their place. True once every stop has its print.
-- (The print a stop had before its last, and each stop's record, are kept to be written over: keep.Worn.)
keep.worn = setmetatable({}, { __mode = "k" })   -- prints -> { spare = { ident -> print }, records = { record, ... } }
function keep.Worn(prints)
	local worn = keep.worn[prints]
	if not worn then
		worn = { spare = {}, records = {} }
		keep.worn[prints] = worn
	end
	return worn
end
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

-- `made`: each stop's ident and print worked out before (keep.Printed), in the list's order. `stood`: the stops that
-- are the tables kept last time were not built into since (R.RefitErrands): keep.Reprint.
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
				-- (Where the first one to change first differs, for the timing's note: what a walk changes.)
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

-- Looking ahead of a change
-- What a likely next route needs is worked out in quiet frames (ns.Idle), so the route that comes finds it
-- made: the minimap's ground for the stops after the lead (what it lights once the lead is done), the way to
-- where a quest a count short of done is handed in, and the way to the guide's next place. Only ever warmed,
-- never a route of its own: a wrong guess is let go of with everything else not asked for.
keep.SHORT = 1               -- counts short of done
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
	if ns.warmOff then return end
	local Ground = ns.Ground
	for i = 1, math.min(#R.stops, 4) do
		local stop = R.stops[i]
		if stop.kind ~= "zone" and stop.kind ~= "fly" and stop.kind ~= "errand" then
			if i > 1 and Ground and Ground.Warm then ns.Idle(function() Ground.Warm(stop) end) end
			for _, action in ipairs(stop.actions or {}) do
				local quest = action.kind == "goal" and keep.Short(action.id) and D.Quest(action.id)
				-- (Each of its givers asked of the ground, as the route will ask once it is done.)
				if quest then ns.Idle(function() NearestGiver(quest.ends) end) end
			end
		end
	end
	-- (What the route already worked out of the guide's next steps: nothing more is asked of the guide.)
	local next_ = ahead and ahead[2]
	if next_ and next_.north then ns.Idle(function() W.WalkTo(next_.north, next_.west) end) end
end

-- Skipped (a kept hover's Skip, CardHover.lua). A quest's stop is left out of the route: in zone mode it is set
-- aside, its mark resting in a look of its own on the maps (Marks.lua's "aside") and its hover offering it back
-- (R.Include); following a guide it is gone, its marks with it. Kept for the character (ns.char.aside: quest ID ->
-- "aside" | "gone"). Picked onto your route again (R.Go), a quest comes back. An errand waits until a reload.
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

-- A stop without its skipped quests (R.Skip): itself where none is, a copy with the rest, or nil where all are.
-- `how`: only those skipped so ("gone"); nil: any.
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

-- Errands that go first (`now`, nearest first), split for your own route, whose first stop is `lead`: those
-- you stand at (RULES.ownHere) or pass on the way to it (adding no more than RULES.ownWay to the walk), which go
-- before your route, and the rest, which wait for it. What carries you off (the hearthstone) always waits: your
-- route is on this side of it. Returns the rest, then those first.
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
		-- (Said on the card: what it is done on the way to.)
		if mine then
			stop.along = ("On your way to %s"):format(lead.title or lead.who or "your next stop")
			first[#first + 1] = stop
		else
			rest[#rest + 1] = stop
		end
	end
	return rest, first
end

-- The stops of the quests you picked (Plan.lua), taken out of `stops`: by quest, the nearest stop for it (a
-- stop for two picked quests stands for both).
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

-- A dungeon run leads (Run.lua): the route is its steps, and where you send yourself (R.Build).
function R.Running()
	local G = ns.Guide
	return G.current ~= nil and G.current.run ~= nil and ns.Following()
end

-- A build as a job, worked out in turns (ShyQuest.lua). R.Assembly(rides) begins one; R.Assemble(A, over) goes on with it
-- until over() says the turn is spent, and is true once all that is left is to put it in place; R.Build(A) does whatever
-- is left and puts it in place, and R.Build() is all of it at once. rides: only the rides are worked out again, on the
-- stops as they were chosen last (R.Rejourney). What a build writes besides its own stops is its own until it is in
-- place (keep.Enter): the route that stands keeps what it was built with, and a pulse or a fit of the errands between
-- two turns reads only that. Its stops are its own too (keep.Own).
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
-- The build's own in place for its turn (R.making: the build it is), the route that stands's kept in A.stood.
-- (A table written in place is the build's as a copy. A whole build lets go of the guide's way ahead and of the errands.)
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

-- The steps of a build, each fn(A, over): true once done.
-- The guide's live steps, and the quests nearby as stops.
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
	-- (What the finders work out over turns is worked out before the nearby quests too: these ask some of it, the
	-- class quests' row. A warmer that needs the lead says it is done without one: Errands asks it again.)
	A.warm = A.warm or (over and 1 or #keep.warmers + 1)
	while A.warm <= #keep.warmers do
		if not keep.warmers[A.warm](over) then return false end
		A.warm = A.warm + 1
		if over() then return false end
		tick = debugprofilestop()
	end
	local guided = A.guided
	-- Quests of the live steps: super-tracking one must not add a second stop above the step.
	local led = {}
	for _, stop in ipairs(guided) do
		for _, action in ipairs(stop.view.actions) do led[action.id] = true end
	end
	-- A dungeon run (Run.lua) is a mode of its own: its steps, where you send yourself (your own route, Plan.lua:
	-- the way to the dungeon's door, something found, a spot set on the map, a quest picked; and the quest you
	-- singled out) and what can't wait
	-- (the way back to your body, a flight under way, the legs of a journey). No quest nearby, errand or zone
	-- joins it.
	local run = R.Running()
	-- (A quest you picked or singled out is found among the nearby stops: during a run they are worked out only
	-- for one, and of them only that quest's stop stays, below.)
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
	-- The quests you picked (Plan.lua) go with your route, in its order: their stops leave the rest's.
	local picks = Picks(nearby)
	-- (During a run, the rest of them only for Order to find the one you singled out among.)
	if run and R.Singled() == 0 then nearby = {} end
	-- (What you set aside is left out until a reload: R.Skip.)
	for i = #nearby, 1, -1 do
		local kept = R.Unskipped(nearby[i])
		if kept then nearby[i] = kept else table.remove(nearby, i) end
	end
	-- R.offGuide: guide-only mode is in force. R.skipped: available quests on this map left out by it.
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
		-- With no guide and nothing else to do in this zone, you would be sent on to another: they are gone for first.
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
-- Their order: nearest on from here.
function keep.Ordered(A)
	local tick = debugprofilestop()
	local route = Order(A.nearby, A.led)
	-- A fight out of the player's reach (Steep) waits behind everything else the route has, in the order it had:
	-- nobody is led to what is three or more levels above them while there is anything else to do. One the
	-- player singled out is theirs to judge.
	local waits = {}
	for i = #route, 1, -1 do
		if route[i].steep and not route[i].chosen then table.insert(waits, 1, table.remove(route, i)) end
	end
	for _, stop in ipairs(waits) do route[#route + 1] = stop end
	if A.run then
		-- (Of the quests nearby a run keeps the one you singled out, where it leads.)
		for i = #route, 1, -1 do
			if not route[i].chosen then table.remove(route, i) end
		end
	end
	A.route = route
	Shy.Clock("route: nearby order"):Lap(debugprofilestop() - tick)
	return true
end
-- The guide's way ahead, which the detours weigh against (Ahead), walked a place at a time. (All at once, only where a
-- detour asks for it.)
function keep.Walked(A, over)
	local lead = A.guided[1]
	if not over or ahead or not (lead and not lead.side and not lead.taken) then return true end
	A.walked = A.walked or 0
	while A.walked < FORWARD.steps do
		-- (A place can be many steps on: the walk to it stops on the turn's time too.)
		local places = G.Upcoming(A.walked + 1, false, over)
		if not places then return false end
		A.walked = A.walked + 1
		-- (The guide has no more places: the walk is done.)
		if #places < A.walked then A.walked = FORWARD.steps end
		if over() then return false end
	end
	-- (Then what each of those steps asks for, a step a turn.)
	local views = G.Upcoming(FORWARD.steps, false)
	A.ahead = A.ahead or { of = {}, all = {} }
	while #A.ahead < #views do
		keep.AheadStep(A.ahead, views[#A.ahead + 1])
		if #A.ahead < #views and over() then return false end
	end
	ahead = A.ahead
	return true
end
-- The guide leads, after a singled-out stop and any detours.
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
				-- The reason, for the card's heading: "clock", "failed", "class", "grind", or true (on the way).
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
	-- With only side steps live, timed stops still go before them.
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
-- Errands on the way go right after a singled-out stop; the rest after the guide's steps, or without a guide after the
-- lead stop.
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
-- Your own route, the errands in place, and the zones.
function keep.Planned(A)
	local route, head, lead = A.route, A.head, A.guided[1]
	local now, later = A.now, A.later
	-- (After the guide's steps, wherever they stand now. Kept so a fight or a loot can put the errands
	-- back without building the route again: only they come and go then.)
	local after = math.min(#route + 1, head + 1)
	for i, stop in ipairs(#A.steps > 0 and route or {}) do
		if stop.kind == "guide" then after = i + 1 end
	end
	keep.errandHead = route[head] and R.Ident(route[head]) or false
	keep.errandAfter = after > 1 and route[after - 1] and R.Ident(route[after - 1]) or false
	-- Your own route (Plan.lua) leads everything but what can't wait: the places you sent yourself to. The errands
	-- were weighed against what the guide or the nearest stop would lead to; ahead of your route goes only one
	-- you stand at or pass on the way to its first stop (YourWay), the rest after it.
	local tick = debugprofilestop()
	-- (During a dungeon run too: where you send yourself leads whatever the card is showing.)
	local picks = A.picks
	local own = keep.OwnAll(ns.Plan and ns.Plan.Stops(function(entry) return picks[entry.quest] end) or {})
	local first = {}
	if own[1] then now, first = YourWay(now, own[1]) end
	for i, stop in ipairs(later) do table.insert(route, after + i - 1, stop) end
	for i, stop in ipairs(now) do table.insert(route, head + i - 1, stop) end
	-- (A step of the guide you took is the latest choice: your route goes on after it.)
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
	-- (Kept for a build that only works the rides out again: R.Rejourney.)
	keep.zoned, keep.urgent = zoned, A.urgent
	return true
end
-- The rides to the stops chosen (keep.zoned), what can't wait (keep.urgent), the guide's steps to catch up on, and what
-- is found with the lead.
function keep.Journeys(A, over)
	if not A.riding then A.riding, A.ridden = keep.OwnAll({ unpack(keep.zoned) }), {} end
	if not A.stops then
		local stops = WithJourneys(A.riding, A.ridden, over)
		if not stops then return false end
		-- What can't wait leads everything: a singled-out stop, a flight, a zone to go to.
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
	-- Standing on more than one ground at once (one lies inside another): the leading stop knows what
	-- else is found here (R.Found names it, the card's caption says the kinds): its own ({ kind, name =
	-- what it is got from }), then each other quest's stop ({ kind, name = the quest, quest = true }).
	-- (A stop is the table it was last build: what was found with it then is not what is found now.)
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
-- What each stop shows, against what it showed last (Keep). (All at once, Keep walks them itself.)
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

-- The build put in place, and what the card and the maps are told. Returns the stops.
function keep.Publish(A)
	-- (Worked out against prints a fit of the errands has since written over: worked out again.)
	local fresh = A.printedFor == R.built
	R.built = (R.built or 0) + 1
	R.making = A.making
	if EFFORT.owed then R.buys, EFFORT.owed = R.buys + EFFORT.owed, nil end
	-- (Every kept journey let go meanwhile: so are the build's.)
	if A.wiped ~= keep.wiped then wipe(R.journeyKept) end
	keep.TakeAnswers(A.errands)
	R.stops, R.offered = A.stops, A.offered
	-- (Only the rides worked out again, R.Rejourney: what is watched for is as it was.)
	R.watched = A.watched or R.watched
	-- (Last: every stop kept is the table it was, holding what this build made of it.)
	local tick = debugprofilestop()
	local added, removed, changed, moved, why = Keep(R.stops, keep.stops, keep.prints.stops, fresh and A.made or nil)
	-- (The catch-up steps are drawn on both maps too: one that came, went or changed is a change.)
	local offeredAdded, offeredRemoved, offeredChanged, offeredMoved = Keep(R.offered, keep.offered, keep.prints.offered,
		fresh and A.offeredMade or nil)
	local offeredSame = #offeredAdded == 0 and #offeredRemoved == 0 and #offeredChanged == 0 and not offeredMoved
	-- (Each with its key from the first, map drawn or not. One kept with a key keeps it.)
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

-- What a build reads, read now into k (SAME.KEY; J: the build in turns, what it was asked for).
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
	-- (A guide that asks for an area by name reads the part of the zone you stand in: GetSubZoneText's, ShyQuest.lua's within.)
	k.area = G.readsArea == true and GetSubZoneText() or false
	k.timed = false
	for _, entry in ipairs(L.order) do
		if entry.ends then k.timed = true end
	end
end
-- The first of SAME.KEY that differs, or nil. (a: now, b: the last build's.)
-- SAME.LEAN: a flag that only tells the build to keep what the last build chose (held: what leads; reuse: each quest's
-- stop). On the same inputs that build's choice is what a free one makes, so the flag turned on changes nothing.
-- Turned off, the last build may have kept something a free choice would not: that differs.
SAME.LEAN = { held = true, reuse = true }
function SAME.Moved(a, b)
	local lean = SAME.LEAN
	for _, name in ipairs(SAME.KEY) do
		local now, was = a[name], b[name]
		if now ~= was and not (lean[name] and now == true and was == false) then return name end
	end
end
-- Whether nothing the build in turns J reads has moved since the last build put in place. Read for it either way.
function R.Same(J)
	local k = SAME.next
	SAME.Read(k, J)
	SAME.pending, SAME.unsure = true, W.unsure
	return SAME.sure and not k.timed and SAME.Moved(k, SAME.was) == nil
end
-- The build put in place: what it read is the last build's, and it is sure of it while every way it weighed was the
-- ground's last word and no journey is still worked out.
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

-- What the errands were given (copies of the route's stops as they stood) and what they said (by list: each stop's
-- ident and print), in the set the last build put in place doesn't hold.
SAME.sets = {}
for i = 1, 2 do
	SAME.sets[i] = { n = 0, head = 1, stops = {}, lists = {}, route = {}, out = {} }
	for _, name in ipairs({ "first", "rest", "urgent" }) do SAME.sets[i].out[name] = { n = 0, stops = {}, lists = {}, route = {} } end
end
-- Copies of a list's stops into `into` (its own tables, written over each time), as they stand now: what is done to
-- the stops after leaves them as they were.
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
-- Whether a list says what it said (SAME.Note): each stop the same one, its print the same. (Printed only here, as the
-- errands are asked again: a build that moved pays for none of it.)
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
-- The errands asked again, in a build's turns (A.probed: true once they said the same, false where anything differs).
function keep.Probe(A, over)
	local set = SAME.snap
	if not A.errands then
		A.errands, A.unsure = {}, W.unsure
		A.route = { unpack(set.route, 1, set.n) }
		SAME.worked = SAME.worked + 1
	end
	local first, rest, urgent = Errands(A.route[set.head], A.route, A.errands, over)
	if not first then return end
	local out = set.out
	A.probed = W.unsure == A.unsure and SAME.Says(out.first, first) and SAME.Says(out.rest, rest) and SAME.Says(out.urgent, urgent)
	-- (What they said is written over where it differs: nothing is kept on it until a build is put in place.)
	-- (The build that follows is sure or not of its own ways, from here.)
	if not A.probed then SAME.sure, SAME.unsure = false, W.unsure end
end
function R.Probe(A, over)
	keep.Enter(A)
	local ok, err = pcall(keep.Probe, A, over)
	keep.Leave(A)
	if not ok then error(err, 0) end
	return A.probed ~= nil
end
-- Whether the probe said the same: the route stands, the errands' answers taken as they were found.
function R.Kept(A)
	if not A.probed then return false end
	keep.TakeAnswers(A.errands)
	return true
end
SAME.watch = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }) do SAME.watch:RegisterEvent(event) end
SAME.watch:SetScript("OnEvent", function() SAME.bags = SAME.bags + 1 end)
ns.OnApply(function() SAME.applies = SAME.applies + 1 end)
-- (For a test: how many builds were asked, and kept the route as it stood.)
function R.SameCounts() return SAME.worked, PREP.worked end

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
-- What is left of a build, and the build put in place.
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

-- Only a journey came to be known since the last build (ShyQuest.lua): the rides are worked out again on the stops
-- as they were chosen then. Nothing else is chosen again. With no build to go on from, a whole one.
function R.Rejourney(A)
	A = A or R.Assembly(true)
	if not A.rides then return R.Build(A) end
	return keep.Whole(A)
end

-- Another theme: the guide's steps on the route colored again (Guide.lua, G.Recolor), the stops left standing.
-- Those whose words changed are told as changed, their prints written over; the route is the same otherwise.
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
	-- (No words took another color: there is nothing to tell.)
	if #changed == 0 and #offered == 0 then return false end
	R.built = (R.built or 0) + 1
	R.changes = { built = R.built, added = {}, removed = {}, changed = changed, moved = false, same = false, recolored = true }
	return true
end

-- The errand that leads a list of stops, by its ident: the first one before any stop that is neither an
-- errand nor a ride. nil: none does.
function keep.Leading(stops)
	for _, stop in ipairs(stops) do
		if stop.kind == "errand" then return R.Ident(stop) end
		if stop.kind ~= "fly" then return nil end
	end
end

-- Errands only, on the route as it stands: a fight holds them back, and a loot may bring one on.
-- The stops beside them are not chosen again, and the rides stay as they were worked out: an errand that
-- goes first goes before the rides to what it goes ahead of (it is done on this side of them), and a ride
-- to an errand stays with its errand, or goes with it.
-- Refit errands in turns: RefitBegin creates state, RefitStep slices warmers/finders across turns, and
-- RefitErrands commits once (or runs synchronously when called with no state).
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
	-- One you stand at, or pass on the way to your route's first stop: before it, and before the rides to it.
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
	-- The rides were worked out for what led then. Another errand at the head (or none now) where there are
	-- rides, or one far enough to be flown to: the whole route is built again on the next pulse, and they
	-- with it. Seldom: an errand come or gone from the lead, not every fight.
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
	-- (The same stops, in the same order, each showing what it did: the route as it was told. Nothing is told
	-- again, and R.built stands, so what is kept by it stays.)
	if #added > 0 or #removed > 0 or #changed > 0 or moved then
		R.built = (R.built or 0) + 1
		R.changes = { built = R.built, added = added, removed = removed, changed = changed, moved = moved, same = false }
	end
	Shy.Clock("route: errands only"):Lap(s.spent + (debugprofilestop() - tick))
	return R.stops
end

-- Refreshes distances only; the order changes on the next Build. Each stop is a way asked of the ground,
-- so a walk measures them a few at a time: `from` (the first stop, counting the route's then the offered
-- ones) and `count` of them. Returns where the next slice begins, or nil once all are measured. With
-- neither, all at once.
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
-- most: only the first `most` of the route's stops (a walk: only those that may come to lead are asked;
-- the rest, and the offered ones, are measured when the route is built).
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
	-- (Bought at auction: so said, with what the price book says it goes for.)
	if source and source.how == "auction" then return ns.Stock.Words(source.item) end
	if not source or source.name == "" or not FROM[source.how] then return nil end
	local quest = source.quest and D.Quest(source.quest)
	if quest then return FROM.reward:format(source.name, quest.name) end
	return FROM[source.how]:format(source.name)
end

-- The nearest source of an objective as text ("Sold by Narret Shadowgrove"), or nil. A vendor in reach wins.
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

-- What a stop is sent for before its own task, and where that is had ("Needs Flawed Power Stone",
-- "Found in Flawed Power Stones"): a guide's step moved there (stop.needs), or a quest's own stop
-- standing on it. nil for a stop that waits for nothing.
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

-- Returns title, lines, and a place name when the stop isn't simply a distance away.
function R.Describe(stop)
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
		-- "Zeppelin to Undercity": where it leaves from, and how long it takes with the wait.
		local lines = { ("%s, %s"):format(RIDE.places[stop.ferry] or RIDE.places.boat, stop.from) }
		if stop.aloft then
			local minutes = math.max(1, math.floor(stop.aloft / 60 + 0.5))
			lines[2] = (stop.timed and "%d min with the wait" or "About %d min with the wait"):format(minutes)
		end
		local where = not stop.yards and stop.continent ~= W.continent and W.MapName(stop.map) or nil
		return (RideLook(stop.ferry)) .. " to " .. stop.fly, lines, where
	end
	if stop.kind == "fly" then
		-- (How long it is in the air is the flight's own to show, once aboard.)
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

-- The arrow points at a stop (Arrow.lua). The game's own map pin is not set: it would stand over the stop's mark
-- and take its clicks (a click on the game's pin clears it), and the route's numbered places, its trail and the
-- arrow say all it would. Your own pin, set on the map, is yours (Plan.lua).
-- owner, release: as Arrow.lua's A.Let has them (a waypoint the route set, and what taking it away lets go).
local function Waypoint(stop, owner, release)
	if stop.map and ns.Arrow and ns.Arrow.ToStop then ns.Arrow.ToStop(stop, owner, release) end
end

-- The quest a stop puts on your route (R.Go): its first that isn't one to pick up, else its first. nil: none.
function R.PickOf(stop)
	local actions = stop and stop.actions or {}
	for _, action in ipairs(actions) do
		if action.kind ~= "pickup" then return action end
	end
	return actions[1]
end

-- Taking an errand: it leads the route until it's done, or you let it go (taken false). The arrow points there, by a
-- waypoint the errand owns: taken away (the arrow's "Remove waypoint", hiding it, /way clear), the errand is let go
-- too; let go here, its waypoint goes, and a waypoint of yours stays. The maps' trail follows (Pins.lua).
function R.Take(stop, taken)
	if not (stop and stop.kind == "errand") then return end
	local id = stop.errand
	local owner = "errand:" .. tostring(id)
	if taken ~= false then
		R.errandLed = id
		if stop.map then
			Waypoint(stop, owner, function()
				-- (The waypoint is gone already: only the route lets go.)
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

-- What R.Go would do with a quest's stop or a zone's, for the row and the hint that call it:
--   "heading"  the route takes you there already. R.Go only points the arrow.
--   "mine"     you put it on your route. R.Go takes it off.
--   nil        R.Go puts it on your route.
-- ns.GoWords gives the words for it (ns.SAY): the same on a menu row, a hover hint and a button.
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

-- A click on a quest's stop puts it on your route, on top (Plan.lua). A second click takes it off. The stop that
-- leads, guide steps, flights and errands are never put there: a click only points the arrow or runs them.
function R.Go(stop)
	-- (Your own pick goes before the errand you took. A click on an errand only points the way: R.Take leads.)
	if stop.kind == "guide" then
		local tracked = false
		for _, action in ipairs(stop.actions) do
			if action.kind ~= "pickup" and L.Has(action.id) then
				-- `quiet`: shows the way without counting as a choice.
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
	-- (The arrow shows the way there without counting as a choice.)
	local function Point()
		if action.kind ~= "pickup" then
			quiet = action.id
			Shy.Waypoint.Quest(action.id)
		else
			Waypoint(stop)
		end
	end
	-- (Only the stop you are taken to now is pointed at alone: one behind an errand that goes first is put on
	-- your route, and so goes before that errand.)
	-- (On your route already, as its own stop or as the place it was picked at: a click takes it off.)
	local picked = ns.Plan and ns.Plan.Picked(action.id)
	if stop == R.Heading() and not stop.chosen and not picked then
		Point()
		return
	end
	if stop.chosen or picked then
		-- Off your route (a quest you picked), or no longer the one the game's arrow was turned to.
		if ns.Plan then
			ns.Plan.Unpick(action.id)
			if stop.picked then ns.Plan.Unpick(stop.picked.quest) end
		end
		ns.char.singled = nil
		Shy.Waypoint.Quest(0)
	elseif ns.Plan and stop.map and stop.x then
		if R.Aside(action.id) then SetAside()[action.id] = nil end
		-- Onto your route, on top: what you picked last leads, unless it is taken in passing (Plan.lua). The
		-- arrow points there where it goes first.
		-- (Named for the quest, its giver or where it is under it: where the route has no stop for it, that is the
		-- stop you see.)
		local where = stop.who and W.MapName(stop.map) and (stop.who .. ", " .. W.MapName(stop.map)) or stop.who
		ns.Plan.Pick(action.id, { map = stop.map, x = stop.x, y = stop.y, title = action.title or R.Describe(stop), where = where },
			action.kind == "pickup")
		local first = ns.Plan.List()[1]
		if first and first.quest == action.id then Point() end
	else
		-- (Nowhere on a map, inside a dungeon: the one quest heads the rest.)
		Choose(action.id)
	end
	ns.Refresh()
end

-- A journey kept (R.journeyKept) is of the flights known and what the character can do: a flight point
-- learned, a fall that can be slowed or water walked on, or the roads kept to make it another one.
Shy:On("SHY_TERRAIN", function(why)
	if why == "flights" or why == "moves" or why == "roads" or why == "pace" or why == "way" then R.Forget() end
	-- A flight point learned: the stop sending you for it goes, and the ways by it are built (on the next pulse).
	-- (The character's pace changed, a first mount: a flight their riding beats goes as well. ShyWay turned off
	-- or on: every journey is another.)
	if why == "flights" or why == "pace" or why == "way" then ns.RefreshRoute() end
end)
-- ... and of where you are: a loading screen, or somewhere else at once (the stone, a portal: R.LEAP yards
-- between two looks) makes every kept journey and nearest place another one. Walking on into the next zone
-- along the line is no reason: what was worked out for it still stands.
R.LEAP = 500
R.forgotten = 0   -- counts R.Forget: what others keep of where you were (Hearth.lua) says which it was of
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
	-- (Looked at once a second while you move, and once more after you stop: standing, your place can't change. A
	-- stone or a portal moves you with no key held, which the core sees as moving too.)
	local lastN, lastW, lastC, looking, Again
	local Look = Shy.Clocked("route: a leap looked for", function()
		local n, w, c = W.north, W.west, W.continent
		if n and lastN and (c ~= lastC or W.Between(n, w, lastN, lastW) > R.LEAP) then R.Forget() end
		lastN, lastW, lastC = n, w, c
	end)
	-- (A flight is no leap: it rests from take-off, and where it lands is where the route stood on. Looked for anew
	-- from there.)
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
