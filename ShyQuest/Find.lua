-- The finder window, in two panes.
-- Left, what to find:
--   a zone's quests, by how they stand with you (Why.lua), under what is worth doing anywhere (Must.lua):
--     MUST DO, a row a goal with its steps, and LATER, a line a goal by the level it opens at
--   your friends online, as ShyMaps knows them
--   with ShyFarm, what to farm: the best farms for you and your favorites
--   the nearest of each town service: innkeeper, flight master, trainers, vendors, spirit healers ...
--     Each service has the game's own picture and a star that keeps it on the map.
-- Right, what was found, under a search box that looks everything up by name (a number is a quest's
-- ID), and quests by their words too: rewards, givers, places, what the giver says (Seek.lua). A search
-- that asks more (reward:bag, level:20-30, is:available, -not, a|b, "a phrase") lists quests alone. A
-- quest found by its words says what was found in its row, and its hover what it gives and the giver's
-- words. On the farm side it only searches what you could farm.
-- Click shows a result on the world map (ns.ShowOnMap). Right-click points the arrow at it. On the
-- farm side a click farms it. /shy quest find [name].

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Tips
local UI = Shy.UI
local C = UI.colors

local F = {}
ns.Find = F

local WIDTH, HEIGHT, PAD = 660, 620, 14   -- (tall enough for every row of the left pane: it never scrolls as made)
local HEADER = UI.HEAD.window.line + UI.LINE   -- the header, down to its line's foot
local ROW, SHOWN = 36, 40    -- row height; most rows listed for a search or a service
local HEAD, ZONE = 24, 30    -- a heading's height in the list, and the zone's
local SIDE = 196             -- the left pane: what to find
local SIDE_ROW, SIDE_HEAD = 24, 22   -- a category's row, and a section's heading over its rows
local TILE = 20              -- a category's picture
local GLYPH_IN = 3           -- a glyph's room inside its tile's frame, a side
local STAR = 14              -- the star that keeps a service on the map
local SEARCH = 30            -- the search box's row, over the list
local MARK = 18              -- a row's mark
local RAIL = 17              -- the middle of the marks, from a row's left: a fold's caret stands there too
local NAMES = 34             -- where names begin, from a row's left
local EACH = 14              -- most results per kind when searching
local SPREAD = 4             -- a service that stands in more places than this is a row per place (spirit healers)
local STOP = 34              -- a stop of your route's row height
-- An item's picture in a result's row; a favorite's row (ShyFarm), its picture and its graph; a creature's sign.
local FAV = { ICON = 22, ROW = 64, BIG = 36, GRAPH_W = 132, GRAPH_H = 42, SIGN = 16 }
local KINDS = { "quests", "npcs", "objects", "items" }
-- Each service's glyph (Shy.Hover's sheet): a bed for the inn, a wing for flights, a book for your trainer ...
local SIGNS = {
	inn = "inn", flight = "fly", repair = "repair", mail = "mail", bank = "bank", auction = "auction", stable = "stable",
	trainer = "book", food = "food", reagents = "reagents", poisons = "poisons", ammo = "ammo", bags = "bag",
	trade = "trade", spirit = "spirit", stone = "stone", profession = "profession", trainers = "trainers", battle = "kill",
}
local WORD = { quests = "Quest", npcs = "Creature", objects = "Object", items = "Item" }

-- Places, found by name before anything else: every zone and city and the continents (the map opens on one), every
-- dungeon and raid at its way in, and every flight point by its name. Read once, the first time a search asks.
local places
local function Places()
	if places then return places end
	places = {}
	local function Add(name, words, map, x, y, whole, sign)
		if not (name and map) then return end
		places[#places + 1] = { name = name, lower = name:lower(), words = words, whole = whole, sign = sign or "zone",
			points = { { map = map, x = math.floor((x or 0.5) * 9999 + 0.5), y = math.floor((y or 0.5) * 9999 + 0.5) } } }
	end
	local world = C_Map.GetFallbackWorldMapID()
	for _, continent in ipairs(C_Map.GetMapChildrenInfo(world, Enum.UIMapType.Continent) or {}) do
		if continent.mapType == Enum.UIMapType.Continent then
			Add(continent.name, "Continent", continent.mapID, 0.5, 0.5, true)
			for _, zone in ipairs(C_Map.GetMapChildrenInfo(continent.mapID, Enum.UIMapType.Zone) or {}) do
				if zone.mapType == Enum.UIMapType.Zone then Add(zone.name, "Zone, " .. continent.name, zone.mapID, 0.5, 0.5, true) end
			end
		end
	end
	for _, one in ipairs(Shy.Instances and Shy.Instances.List() or {}) do
		local door = ns.Run and ns.Run.Door and ns.Run.Door(one.map)
		if door then
			local info = Shy.MapInfo(door.map)
			local levels = Shy.Instances.Levels(one)
			Add(one.name, (one.kind == "raid" and "Raid" or "Dungeon") .. (levels and (", levels " .. levels) or "")
				.. (info and (", " .. info.name) or ""), door.map, door.x, door.y, nil, "dungeon")
		end
	end
	for _, stop in ipairs(Shy.Way.Stops and Shy.Way.Stops() or {}) do
		if stop.by == "flight" and stop.map and stop.name then Add(stop.name, "Flight point", stop.map, stop.x, stop.y, nil, "fly") end
	end
	return places
end
-- (ShyWay turned off or on: its flight points go or come.)
Shy:On("SHY_TERRAIN", function(why) if why == "way" then places = nil end end)

local box, input, scroll, empty, zoneButton
local side, rule             -- the left pane, and the hairline between the panes
local wide = WIDTH - SIDE - PAD   -- the list's share of the window's width (its rows are wide - PAD * 2 across): it flows (Lay)
local cats = {}              -- the left pane's rows, in order
local chosen = "quests"      -- the row lit: a category's key, or nil while a search is typed
local rows, heads = {}, {}   -- the list's rows, and its headings
local results = {}           -- what the list holds: results, and { head } / { fold } / { zone } entries
local open, heading = false, nil
local query = ""             -- the search box's text
local town                   -- the service listed, as its chip asked: { key }
local browsed, picked        -- the zone listed when nothing is asked; picked: by the player, not followed
local shownSig               -- what the zone list said when the rows were made (ListSig)
local folded = { missed = true, done = true }   -- headings folded shut
-- Your route (Plan.lua) heads the list: its heading, then its stops. While you search it folds to the heading
-- alone; adding a stop, or a click on its heading, opens it.
local routeHead, stopRows, routeShut = nil, {}, false
-- What the list was last said from, so a pulse of your route that changed none of it does nothing: the log, your
-- level and zone (what the rows say), where you stood (their distances), the rows and stops laid.
local said = { rows = 0, stops = 0 }

-- Words and ink set only where they differ from what the region was last given. (Every writer of a region kept
-- this way goes through these.)
local function Say(region, text)
	if region.shySaid ~= text then
		region.shySaid = text
		region:SetText(text)
	end
end
local function InkOnce(region, color)
	if region.shyInk ~= color then
		region.shyInk = color
		UI.Ink(region, color)
	end
end

-- Locations

-- A record's places as points: { { map, x, y }, ... }. Places inside a dungeon are skipped.
local function Points(places, out)
	for _, place in ipairs(places or {}) do
		if not place.dungeon then
			for i = 1, #place.points, 2 do
				out[#out + 1] = { map = place.map, x = place.points[i], y = place.points[i + 1] }
			end
		end
	end
	return out
end

local function ThingPoints(kind, ids)
	local out = {}
	for _, id in ipairs(ids) do
		local thing = D.Thing(kind == "objects" and "o" or "n", id)
		if thing then Points(thing.places, out) end
	end
	return out
end

local function ItemPoints(id)
	local out = {}
	local item = D.Item(id)
	for _, source in ipairs(item and item.sources or {}) do
		local thing = D.Thing(source.kind, source.id)
		if thing and (source.kind ~= "v" or L.Friendly(thing)) then Points(thing.places, out) end
	end
	return out
end

-- A quest's remaining objectives if it is in the log, else its turn-in or quest giver.
local function QuestPoints(id)
	if L.Has(id) and not L.entries[id].complete then return (R.Where(id)) end
	local quest = D.Quest(id)
	local out = {}
	for _, token in ipairs(quest and (L.Has(id) and quest.ends or quest.starts) or {}) do
		if token.kind == "n" or token.kind == "o" then
			local thing = D.Thing(token.kind, token.id)
			if thing and (token.kind == "o" or L.Friendly(thing)) then Points(thing.places, out) end
		end
	end
	return out
end

-- The nearest point and its distance (nil when none can be measured).
local function Nearest(points)
	local best, least
	for _, point in ipairs(points) do
		local yards = W.Distance(point.map, point.x, point.y)
		if not best or (yards and (not least or yards < least)) then best, least = point, yards or least end
	end
	return best, least
end

-- Results

-- A quest's state for this character, and its mark, when Why.lua isn't loaded (a new file waits for a
-- client restart).
local function Standing(id)
	local entry = L.entries[id]
	if entry then return entry.complete and "ready to turn in" or "in your log", entry.complete and "turnin" or "goal" end
	if L.Done(id) then return "done" end
	local quest = D.Quest(id)
	if quest and L.CanStart(quest) then return "available", "pickup" end
	return "not available yet"
end

-- "2 of 3 done", or "ready to turn in", for a quest in the log.
local function Progress(id)
	local entry = L.entries[id]
	if not entry or entry.complete then return "ready to turn in" end
	local done, all = 0, 0
	for _, goal in ipairs(entry.goals or {}) do
		all = all + 1
		if goal.finished then done = done + 1 end
	end
	return all > 0 and ("%d of %d done"):format(done, all) or "in your log"
end

-- A quest's detail line and mark. In a zone's list (result.browse) every row is a quest under a heading that
-- says how it stands, so the line says what that heading doesn't: who gives it, how far along it is, what
-- it waits on. A search says how it stands.
local function QuestDetail(result, quest)
	local Why = ns.Why
	local level = quest.level > 0 and (" " .. quest.level) or ""
	if not Why then
		local standing, mark = Standing(quest.id)
		result.mark = mark
		return ("%s%s, %s"):format(WORD.quests, level, standing)
	end
	local line, state = Why.Line(quest)
	result.state, result.mark = state, Why.MarkOf(quest, state)
	result.quiet = state == "done" or state == "missed" or state == "skip"
	if not result.browse then return ("%s%s, %s"):format(WORD.quests, level, line) end
	local words = line
	if state == "available" then
		local start = Why.Starts(quest)
		words = start and (start.item and ("from " .. start.name) or Why.StartsWords(start)) or line
	elseif state == "log" then
		words = Progress(quest.id)
	elseif state == "done" then
		words = nil
	end
	return (quest.level > 0 and ("Level " .. quest.level) or "Any level") .. (words and (", " .. words) or "")
end

-- The glyph a result wears where it has no mark or picture of its own: a service's, a place's, a creature's
-- (one to talk to, or one to fight), an object's. nil: none (a quest, an item, a friend).
local function Sign(result)
	if result.sign then return result.sign end
	local kind = result.kind
	if kind == "places" then return result.place.sign end
	if kind == "objects" then return "object" end
	if kind == "npcs" then
		local npc = D.Npc(result.ids[1])
		return npc and L.Friendly(npc) and "talk" or "kill"
	end
end

-- A zone's levels as the game gives them: ", levels 30-45". None where it gives none (a city).
local function ZoneLevels(map)
	local low, high = C_Map.GetMapLevels(map)
	if type(low) ~= "number" or type(high) ~= "number" or high <= 0 then return "" end
	return low == high and (", level " .. low) or (", levels " .. low .. "-" .. high)
end

-- Reusable buffers and helpers kept in one table to stay within Lua 5.1 local limits.
local scratch = { ids = {}, named = {}, worded = {}, starts = {}, has = {}, words = {} }

-- Finds the nearest non-dungeon spawn in `list` without allocating point tables.
function scratch.NearestInPlaces(list, bm, bx, by, least, count)
	if not list then return bm, bx, by, least, count end
	count = count or 0
	for i = 1, #list do
		local place = list[i]
		if not place.dungeon then
			local pts, map = place.points, place.map
			for j = 1, #pts, 2 do
				count = count + 1
				local x, y = pts[j], pts[j + 1]
				local yards = W.Distance(map, x, y)
				if not bm or (yards and (not least or yards < least)) then
					bm, bx, by, least = map, x, y, yards or least
				end
			end
		end
	end
	return bm, bx, by, least, count
end

-- Computes result.nearest and result.yards directly from records without building a full points list.
function scratch.Locate(result)
	if result.points then
		local nearest, yards = Nearest(result.points)
		return nearest, yards, #result.points
	end
	local kind, id = result.kind, result.ids[1]
	local bm, bx, by, least, count = nil, nil, nil, nil, 0
	if kind == "quests" then
		if L.Has(id) and not L.entries[id].complete then
			local best = R.Best(id, nil, "find" .. id)
			if best then return best, best.yards, 1 end
			local pts = R.Where(id)
			local nearest, yards = Nearest(pts)
			return nearest, yards, #pts
		end
		local quest = D.Quest(id)
		local tokens = quest and (L.Has(id) and quest.ends or quest.starts)
		if tokens then
			for i = 1, #tokens do
				local token = tokens[i]
				if token.kind == "n" or token.kind == "o" then
					local thing = D.Thing(token.kind, token.id)
					if thing and (token.kind == "o" or L.Friendly(thing)) then
						bm, bx, by, least, count = scratch.NearestInPlaces(thing.places, bm, bx, by, least, count)
					end
				end
			end
		end
	elseif kind == "items" then
		local item = D.Item(id)
		local sources = item and item.sources
		if sources then
			for i = 1, #sources do
				local source = sources[i]
				local thing = D.Thing(source.kind, source.id)
				if thing and (source.kind ~= "v" or L.Friendly(thing)) then
					bm, bx, by, least, count = scratch.NearestInPlaces(thing.places, bm, bx, by, least, count)
				end
			end
		end
	else
		local of = kind == "objects" and "o" or "n"
		local ids = result.ids
		for i = 1, #ids do
			local thing = D.Thing(of, ids[i])
			if thing then
				bm, bx, by, least, count = scratch.NearestInPlaces(thing.places, bm, bx, by, least, count)
			end
		end
	end
	if not bm then return nil, nil, count end
	local nearest = result.nearest
	if nearest then
		nearest.map, nearest.x, nearest.y = bm, bx, by
	else
		nearest = { map = bm, x = bx, y = by }
	end
	return nearest, least, count
end

-- Materializes result.points lazily when a result is shown on the map.
function scratch.Points(result)
	if result.points then return result.points end
	local kind, id = result.kind, result.ids[1]
	if kind == "quests" then
		result.points = QuestPoints(id)
	elseif kind == "items" then
		result.points = ItemPoints(id)
	elseif kind == "places" then
		result.points = result.place.points
	else
		result.points = ThingPoints(kind, result.ids)
	end
	return result.points
end

function scratch.Take(from, into, cap, taken)
	for i = 1, #from do
		if taken >= EACH or #into >= cap then break end
		taken = taken + 1
		into[#into + 1] = from[i]
	end
	return taken
end

function scratch.SortSources(a, b)
	if (a.yards ~= nil) ~= (b.yards ~= nil) then return a.yards ~= nil end
	if a.yards and a.yards ~= b.yards then return a.yards < b.yards end
	if (a.map ~= nil) ~= (b.map ~= nil) then return a.map ~= nil end
	return a.id < b.id
end
function scratch.SortTown(a, b)
	if (a.yards ~= nil) ~= (b.yards ~= nil) then return a.yards ~= nil end
	if a.yards and a.yards ~= b.yards then return a.yards < b.yards end
	return a.ids[1] < b.ids[1]
end
function scratch.SortFriends(a, b)
	if a.placed ~= b.placed then return a.placed end
	if (a.yards ~= nil) ~= (b.yards ~= nil) then return a.yards ~= nil end
	if a.yards and a.yards ~= b.yards then return a.yards < b.yards end
	return a.name < b.name
end

-- A result is { kind, name, ids, detail, points, exact, mark }; detail and nearest are filled in when it is
-- first listed. Full points lists are built lazily when shown on the map unless supplied up front (split, places).
local Made
local function Finish(result)
	if not result.finished then Made(result) end
	if result.told ~= result.why then
		result.told = result.why
		result.detail = result.why and (result.base .. "  \194\183  " .. result.why) or result.base
	end
	return result
end
function Made(result)
	result.finished, result.north, result.west = true, W.north, W.west
	local kind, id = result.kind, result.ids[1]
	if kind == "places" then
		local place = result.place
		result.detail, result.points, result.exact = place.words, place.points, true
	elseif kind == "quests" then
		local quest = D.Quest(id)
		result.detail = QuestDetail(result, quest)
	elseif kind == "items" then
		local item = D.Item(id)
		local first = item.sources[1]
		local from = first and D.Thing(first.kind, first.id)
		local how = first and (first.kind == "v" and "sold by " or first.kind == "o" and "in " or "from ") or ""
		result.detail = WORD[kind] .. (from and (", " .. how .. from.name .. (first.chance and (" " .. first.chance .. "%") or "")) or "")
	else
		local thing = D.Thing(kind == "objects" and "o" or "n", id)
		local words, wn = scratch.words, 1
		words[1] = result.word or WORD[kind]
		if kind == "npcs" then
			if thing.title and not result.word then
				wn = wn + 1
				words[wn] = thing.title
			end
			-- (A town service says its zone instead, below: its own level tells you nothing.)
			local level = D.LevelText(thing)
			if level and not result.split and not result.town then
				wn = wn + 1
				words[wn] = level
			end
		end
		result.detail = table.concat(words, ", ", 1, wn)
	end
	local nearest, yards, count = scratch.Locate(result)
	if kind ~= "places" and kind ~= "quests" and kind ~= "items" then
		result.exact = result.split or count <= 4
	end
	result.nearest, result.yards = nearest, yards
	-- A town service names its zone and the zone's levels, so the nearest one in a zone above you is plain.
	local zone = result.town and nearest and W.MapName(nearest.map)
	if zone then
		result.detail = result.detail .. ", " .. zone .. ZoneLevels(nearest.map)
	elseif nearest and not yards then
		result.detail = result.detail .. ", " .. (W.MapName(nearest.map) or "far away")
	end
	-- (A quest found by its words: what was found of it, lit, after the rest. Said by Finish.)
	result.base, result.told = result.detail, nil
end

-- A search's results, kept while nothing they say could change (the log, your level and zone as they were): typed
-- again, a thing's row is the one made before, its places and words not made again. by[kind][id]; KEPT at most.
local kept = { by = {}, n = 0, KEPT = 1024 }
local function Forget()
	for _, each in pairs(kept.by) do wipe(each) end
	kept.n = 0
end
if Shy.Memory then Shy.Memory.Cache("quest finder: results kept", Forget, function() return kept.n end) end
local function Fresh()
	local level = L.Level()
	if kept.version ~= L.version or kept.stamp ~= L.stamp or kept.level ~= level or kept.map ~= W.map then
		Forget()
		kept.version, kept.stamp, kept.level, kept.map = L.version, L.stamp, level, W.map
	end
end
-- The result kept for a thing, as no search found it yet: nil, none.
local function Kept(kind, id)
	local each = kept.by[kind]
	local result = each and each[id]
	if not result then return nil end
	result.found, result.why = nil, nil
	-- (You moved since: recompute nearest/yards without rebuilding detail when base is already known.)
	if result.finished and (result.north ~= W.north or result.west ~= W.west) then
		if result.base and not result.town then
			result.north, result.west = W.north, W.west
			result.nearest, result.yards = scratch.Locate(result)
			if result.nearest and not result.yards then
				result.finished = nil
			end
		else
			result.finished = nil
		end
	end
	return result
end
local function Keep(result, id, bucket)
	if kept.n >= kept.KEPT then Forget() end
	local kind = bucket or result.kind
	local each = kept.by[kind]
	if not each then
		each = {}
		kept.by[kind] = each
	end
	each[id], kept.n = result, kept.n + 1
	return result
end

-- A quest the words found (Seek.lua): what was found of it, unless that is its name.
local function Found(id, field)
	local Seek = ns.Seek
	if field == nil then field = Seek.Field(id) end
	local result = Kept("quests", id) or Keep({ kind = "quests", name = D.Name("quests", id), ids = { id } }, id)
	result.found, result.why = field or true, Seek.Why(id, field)
	return result
end

-- One kind's names holding `text` (D.NameHit), as results added to `into` until it holds EACH. begins: true, only
-- names that begin with it; false, only those with it further in; nil, either. Creatures and objects of one name
-- are one result; quests and items one an ID, each as `ok(id)` lets it.
local function Named(kind, needle, into, begins, ok)
	local merge = kind == "npcs" or kind == "objects"
	local from, idBuf = 1, scratch.ids
	while #into < EACH do
		local on, first, last, starts = D.NameHit(kind, needle, from)
		if not on then return end
		from = on
		if begins ~= false or not starts then
			local ids, n = D.NameIds(kind, first, last, idBuf)
			if merge then
				local result = Kept(kind, ids[1])
				if not result then
					local all = {}
					for i = 1, n do all[i] = ids[i] end
					result = Keep({ kind = kind, name = D.Name(kind, all[1]), ids = all }, all[1])
				end
				into[#into + 1] = result
			else
				for i = 1, n do
					local id = ids[i]
					if #into < EACH and (not ok or ok(id)) then
						into[#into + 1] = Kept(kind, id) or Keep({ kind = kind, name = D.Name(kind, id), ids = { id } }, id)
					end
				end
			end
		end
	end
end

-- Everything whose name contains `text`: prefix matches first, up to EACH per kind,
-- creatures and objects of one name merged. A number is a quest's ID ("#" before it or not).
-- Quests are found by their words too (Seek.lua). Those with every word in their name stand with the other names;
-- the rest, found in their rewards, their objectives or their giver's words, come last, under QUEST TEXT. A search
-- that asks for more than words (reward:bag, level:20-30, -not, a|b, "a phrase") lists quests alone, the best
-- SHOWN under a heading that says how many there are.
-- quick: the words of every quest aren't waited for while they are being read (Seek.Ready). The names are listed
-- now, and the second result says the rest is to come. found, n: the quests' search already made (Seek.Go's).
local function Unseen(id) return not ns.Seek.Listed(id) and ns.Seek.Yours(id) end
local function Yours(id) return not ns.Seek or ns.Seek.Yours(id) end
function F.Search(text, quick, found, count)
	Fresh()
	local list = {}
	local typed = strtrim(text or "")
	text = typed:lower()
	local id = tonumber(text:match("^#?(%d+)$") or "")
	if id then
		local quest = D.Quest(id)
		if quest then list[1] = { kind = "quests", name = quest.name, ids = { id } } end
		return list
	end
	local Seek = ns.Seek
	local waits = quick and Seek and not Seek.Ready()
	if Seek and Seek.Asks(typed) then
		if waits then return list, true end
		local ids, n = found, count
		if not ids then ids, n = Seek.Find(typed) end
		if n == 0 then return list end
		list[1] = { head = n > SHOWN and ("THE %d BEST"):format(SHOWN) or "QUESTS", key = "found", count = n }
		for i = 1, math.min(n, SHOWN) do list[#list + 1] = Found(ids[i]) end
		return list
	end
	-- (Tabs and line breaks stand between the names: a name holds none.)
	if #text < 2 or text:find("[\t\n]") then return list end
	-- Quests by their words: by name, and by the rest.
	-- (Every one is counted. Only the first EACH of each are made rows, and they stand first in the order found.)
	local named, worded = scratch.named, scratch.worded
	wipe(named)
	wipe(worded)
	local words, searched = 0, Seek and not waits
	if searched then
		local ids, n = found, count
		if not ids then ids, n = Seek.Find(typed) end
		local byName = Seek.ByName()
		words = n - byName
		local wantNamed, wantWorded = math.min(EACH, byName), math.min(EACH, words)
		for i = 1, n do
			if #named >= wantNamed and #worded >= wantWorded then break end
			local field, all = Seek.Field(ids[i])
			local into = field == "name" and all and named or worded
			if #into < EACH then into[#into + 1] = Found(ids[i], field) end
		end
	end
	-- (Room is kept for the quest text's rows and their heading.)
	local cap = SHOWN - (#worded > 0 and #worded + 1 or 0)
	-- (Places first: "Westfall" is the zone before anyone named for it.)
	local starts, has = scratch.starts, scratch.has
	wipe(starts)
	wipe(has)
	local allPlaces = Places()
	for i = 1, #allPlaces do
		local place = allPlaces[i]
		local at = place.lower:find(text, 1, true)
		if at then
			local into = at == 1 and starts or has
			into[#into + 1] = Kept("places", place) or Keep({ kind = "places", name = place.name, ids = { place.name },
				place = place }, place)
		end
	end
	local taken = scratch.Take(starts, list, cap, 0)
	scratch.Take(has, list, cap, taken)
	local prefixNeedle = "\n" .. text
	for k = 1, #KINDS do
		local kind = KINDS[k]
		wipe(starts)
		wipe(has)
		local firstList = starts
		if kind == "quests" then
			-- (Quests found by their name lead; then any with the text inside a word of it. One the words left out
			-- isn't yours: another side's, or never offered.)
			firstList = named
			Named(kind, text, has, nil, searched and Unseen or Yours)
		else
			Named(kind, prefixNeedle, starts, true)
			Named(kind, text, has, false)
		end
		taken = scratch.Take(firstList, list, cap, 0)
		scratch.Take(has, list, cap, taken)
	end
	if #worded > 0 then
		list[#list + 1] = { head = "QUEST TEXT", key = "words", count = words }
		for i = 1, #worded do list[#list + 1] = worded[i] end
	end
	return list, waits
end

-- The finder's search for another addon, each result placed: your route's stops first, then places, quests,
-- creatures, objects and items, as F.Search finds them. { group, kind, name, detail, map, x, y (shares of the map),
-- yards } each; one with no place on any map is left out. Asked, it searches once; unasked it costs nothing.
local GROUP = { stops = "Your stops", places = "Places", quests = "Quests", npcs = "Creatures", objects = "Objects",
	items = "Items" }
function F.Places(text)
	local out = {}
	local typed = strtrim(text or ""):lower()
	if #typed < 2 then return out end
	for _, stop in ipairs(ns.Plan and ns.char and ns.Plan.List() or {}) do
		if (stop.title or ""):lower():find(typed, 1, true) and stop.map and stop.x then
			out[#out + 1] = { group = GROUP.stops, kind = "stops", name = stop.title, detail = stop.where, map = stop.map,
				x = stop.x / 10000, y = stop.y / 10000, yards = W.Distance(stop.map, stop.x, stop.y) }
		end
	end
	for _, result in ipairs((F.Search(text, true))) do
		if result.kind and result.ids then
			Finish(result)
			local at = result.nearest
			if at and at.map and at.x then
				out[#out + 1] = { group = GROUP[result.kind] or result.kind, kind = result.kind, name = result.name,
					detail = result.detail, map = at.map, x = at.x / 10000, y = at.y / 10000, yards = result.yards,
					id = result.ids[1] }
			end
		end
	end
	return out
end

-- Where an item comes from, nearest first (no place known last): { kind = "npc" | "object" | "vendor", id, name,
-- chance, level, map, x, y (shares of the map), yards } each; nil for an item the data doesn't know.
local SOURCE_KIND = { n = "npc", o = "object", v = "vendor" }
function F.Sources(id)
	local item = D.Item(id)
	if not item then return nil end
	local out = {}
	for _, source in ipairs(item.sources) do
		local thing = SOURCE_KIND[source.kind] and not (source.kind == "n" and D.Dropless(source.id, id))
			and D.Thing(source.kind, source.id)
		if thing and (source.kind ~= "v" or L.Friendly(thing)) then
			local bm, bx, by, yards = scratch.NearestInPlaces(thing.places)
			out[#out + 1] = { kind = SOURCE_KIND[source.kind], id = source.id, name = thing.name, chance = source.chance,
				level = source.kind == "n" and D.LevelText(thing) or nil, map = bm,
				x = bm and bx / 10000, y = bm and by / 10000, yards = yards }
		end
	end
	table.sort(out, scratch.SortSources)
	return out
end

-- The nearest town service of a kind the finder lists (D.Town's: "auction", "repair", "inn" ...): { name, map, x, y
-- (shares of the map), yards }, or nil with none on this continent.
function F.Nearest(kind)
	local first = F.Town(kind)[1]
	local at = first and first.nearest
	if not at then return nil end
	return { name = first.name, map = at.map, x = at.x / 10000, y = at.y / 10000, yards = first.yards }
end

-- Town services of `kind` (D.Town), the trainers titled `title`, or the trainers of `profession`: friendly
-- ones, nearest first. Someone who stands in many places (a spirit healer) is a row for each place.
function F.Town(kind, title, word, profession)
	local list = {}
	local sign = profession and SIGNS.profession or kind and SIGNS[kind] or SIGNS.trainer
	local ids = profession and D.ProfessionTrainers(profession) or D.Town(kind, title)
	local objects = kind == "mail" or kind == "stone"
	for _, id in ipairs(ids) do
		local thing = D.Thing(objects and "o" or "n", id)
		if thing and (objects or L.Friendly(thing)) then
			local kindOf = objects and "objects" or "npcs"
			local points = Points(thing.places, {})
			if #points > SPREAD then
				for _, point in ipairs(points) do
					local result = Finish({ kind = kindOf, name = thing.name, ids = { id }, word = word, points = { point }, split = true,
						sign = sign, town = true })
					if result.nearest then list[#list + 1] = result end
				end
			else
				local result = Finish({ kind = kindOf, name = thing.name, ids = { id }, word = word, sign = sign, town = true })
				if result.nearest then list[#list + 1] = result end
			end
		end
	end
	table.sort(list, scratch.SortTown)
	for i = #list, SHOWN + 1, -1 do list[i] = nil end
	return list
end

-- A zone's quests as the list shows them: first what is worth doing wherever it is (Must.lua), the next step of
-- each under MUST DO and those still levels away folded under MUST DO LATER; then the zone's own row, and a
-- heading over each group of its quests that has any. In your log and available now are always open; not yet,
-- missed and done fold.
local GROUPS = {
	{ "log", "IN YOUR LOG" }, { "available", "AVAILABLE NOW" }, { "yet", "NOT YET" },
	{ "missed", "MISSED", true }, { "done", "DONE", true },
}
function scratch.BrowseQuest(id, name)
	local result = Kept("browse", id)
	if not result then
		result = Keep({ kind = "quests", name = name or D.Name("quests", id), ids = { id }, browse = true }, id, "browse")
	end
	return result
end
function scratch.AddMust(list, entries, key, words, as, folds)
	if #entries == 0 then return end
	local shut = folds and folded[key]
	list[#list + 1] = { head = words, key = key, count = #entries, fold = folds, shut = shut }
	if not shut then
		for i = 1, #entries do
			local each = entries[i]
			list[#list + 1] = { [as] = each, result = scratch.BrowseQuest(each.id) }
		end
	end
end
function scratch.FoldMask()
	return (folded.mustLater and 1 or 0) + (folded.missed and 2 or 0) + (folded.done and 4 or 0)
end
local function MustDo(list)
	local Must = ns.Must
	if not Must then return end
	local soon, later = Must.List()
	scratch.AddMust(list, soon, "must", "MUST DO", "goal", false)
	scratch.AddMust(list, later, "mustLater", "LATER", "later", true)
end

-- What the list says, so a change to it is seen: the zone's quests and the must-do goals.
local function ListSig(map)
	return (ns.Why and ns.Why.Zone(map).sig or "") .. "/" .. (ns.Must and ns.Must.Sig() or "")
end

function F.Zone(map)
	-- (No map, as in the tram between cities: nothing to list, not even the zone's row.)
	if not map then return {} end
	Fresh()
	local list = {}
	MustDo(list)
	list[#list + 1] = { zone = map }
	local Why = ns.Why
	if not Why then return list end
	local zone = Why.Zone(map)
	shownSig = ListSig(map)
	for _, group in ipairs(GROUPS) do
		local key, words, folds = group[1], group[2], group[3]
		local quests = zone[key]
		if #quests > 0 then
			local shut = folds and folded[key]
			list[#list + 1] = { head = words, key = key, count = #quests, fold = folds, shut = shut }
			if not shut then
				for _, each in ipairs(quests) do
					list[#list + 1] = scratch.BrowseQuest(each.quest.id, each.quest.name)
				end
			end
		end
	end
	return list
end

-- Your friends online, as ShyMaps knows them (Shy.addons.Maps:Friends()): those on the map first, the
-- nearest first; one the friends list alone places stands at the middle of their zone. Nothing without
-- ShyMaps.
function F.Friends()
	local list = {}
	local maps = Shy.addons.Maps
	for _, friend in ipairs(maps and maps.Friends and maps:Friends() or {}) do
		local points = friend.map and { { map = friend.map, x = friend.x, y = friend.y } } or {}
		local who = friend.level and friend.className and ("Level %d %s"):format(friend.level, friend.className) or "Friend"
		local where = friend.zone and ((friend.placed and ", " or ", somewhere in ") .. friend.zone) or ""
		local result = { kind = "friends", name = friend.name, ids = { friend.name }, detail = who .. where, points = points,
			exact = friend.placed == true, placed = friend.placed == true, says = friend.says, class = friend.class, finished = true }
		result.nearest, result.yards = Nearest(points)
		list[#list + 1] = result
	end
	table.sort(list, scratch.SortFriends)
	return list
end

-- Clicks and hover

-- A result's spawn lists for the map to shade (Ground.lua). nil for a quest giver, for one place of many, or
-- when D.Ground isn't loaded: the map then uses the result's points.
local function Ground(result)
	local kind, lists = result.kind, {}
	if not D.Ground or result.split or kind == "places" then return nil end
	if kind == "quests" then
		local id = result.ids[1]
		if R.Ground and L.Has(id) and not L.entries[id].complete then return (R.Ground(id)) end
		return nil
	elseif kind == "items" then
		local item = D.Item(result.ids[1])
		for _, source in ipairs(item and item.sources or {}) do
			local thing = D.Thing(source.kind, source.id)
			if thing and (source.kind ~= "v" or L.Friendly(thing)) then lists[#lists + 1] = D.Ground(thing) end
		end
	else
		for _, id in ipairs(result.ids) do
			local thing = D.Thing(kind == "objects" and "o" or "n", id)
			if thing then lists[#lists + 1] = D.Ground(thing) end
		end
	end
	return #lists > 0 and lists or nil
end

local function Show(result)
	Finish(result)
	-- A zone or a continent: the map opens on it, whole.
	if result.kind == "places" and result.place.whole then
		local map = result.place.points[1].map
		local maps = Shy.addons.Maps
		if maps and maps.IsOn and maps:IsOn() then maps:Open(map) end
		Shy.Maps.Open(map)
		return
	end
	local points = scratch.Points(result)
	if #points == 0 then
		T:Print(("|cffffffff%s|r is in a dungeon or isn't on any map."):format(result.name))
		return
	end
	ns.ShowOnMap(result.name, points, result.exact, Ground(result))
end

-- A result as a stop of your route (Plan.lua): its nearest place, what it is.
local function Place(result)
	Finish(result)
	local nearest = result.nearest
	if not nearest then
		T:Print(("|cffffffff%s|r is in a dungeon or isn't on any map."):format(result.name))
		return nil
	end
	return { map = nearest.map, x = nearest.x, y = nearest.y, title = result.name, where = result.detail, mark = result.mark, from = "find" }
end

-- Puts a result on your route: on top, where you go next (Plan.lua's stack), or before its `at`th stop.
-- The route opens to show it.
local function Add(result, at)
	local place = Place(result)
	if not place then return end
	routeShut = false
	ns.Plan.Add(place, at)
end

-- A result's menu, in the words of every other ShyQuest menu (ns.SAY): being taken there is the main action (it
-- goes on top of your route), then adding it before one of your route's stops, showing it on the map, and sending
-- the place to someone.
local function Route(owner, result)
	Shy.UI.DropMenu(owner, function(root)
		local SAY = ns.SAY
		root:CreateTitle(result.name)
		local take = root:CreateButton(SAY.take, function() Add(result) end)
		take:SetIcon(UI.MenuGlyph("route"))
		take:SetPrimary()
		local stops = ns.Plan.List()
		if #stops > 0 then
			local before = root:CreateButton("Add before a stop")
			before:SetIcon(UI.MenuGlyph("first"))
			for i, stop in ipairs(stops) do
				before:CreateButton(("%d. %s"):format(i, stop.title), function() Add(result, i) end)
			end
		end
		root:CreateButton(SAY.map, function() Show(result) end):SetIcon(UI.MenuGlyph("point"))
		if ns.ShareMenu then ns.ShareMenu(root, function() return Place(result) end) end
		-- (An item can be farmed: ShyFarm's rows.)
		local farm = Shy.addons.Farm
		if result.kind == "items" and farm and farm.FarmMenu then farm:FarmMenu(root, result.ids[1]) end
	end, { row = owner })   -- (owner: the whole result row, so the menu opens from it)
end

-- A result row's mouse hints: a click opens what it is in the window beside this one, a right click opens its menu.
local HINTS = { { "left", "More about it" }, { "right", ns.SAY.options } }
local function Hints() return HINTS end

-- A click on a row: what it is, in the window beside this one (Detail.lua), with the ways on from there: onto your
-- route, onto the map, and for a chain of quests, your guide stepping aside for it.
local ACT = { show = Show, go = Add }
local function Open(result, goal)
	Finish(result)
	if not ns.Detail then return Show(result) end
	ns.Detail.Open(result, goal, ACT)
	if F.Picked then F.Picked() end
end
local function Is(result, goal)
	return ns.Detail ~= nil and ns.Detail.Is(result, goal)
end

-- A quest its words found: what it gives, and its giver's words, opened where they were found.
local function Told(content, id)
	local offer, itemRow, sections = D.Offer(id), ns.Offer and ns.Offer.ItemRow, content.sections
	if offer and itemRow then
		local choices, rows = offer.choices, {}
		if #choices > 1 then
			for _, each in ipairs(choices) do rows[#rows + 1] = itemRow(each) end
			sections[#sections + 1] = { title = "Choose one", rows = rows }
			rows = {}
		elseif choices[1] then
			rows[1] = itemRow(choices[1])
		end
		for _, each in ipairs(offer.items) do rows[#rows + 1] = itemRow(each) end
		if offer.spell then
			rows[#rows + 1] = { icon = C_Spell.GetSpellTexture(offer.spell), text = C_Spell.GetSpellName(offer.spell) or "A spell",
				right = "You learn it", rightColor = C.dim }
		end
		if #rows > 0 then sections[#sections + 1] = { title = #choices > 1 and "And you get" or "Gives", rows = rows } end
	end
	local story, at = ns.Seek.Story(id)
	if story then sections[#sections + 1] = { title = "Description", story = story, at = at } end
end

local function Tip(row)
	local result = row.result
	local id = result.ids[1]
	if result.kind == "quests" and not L.Has(id) and ns.Why then
		local content = ns.Why.Content(id, Hints())
		if content then
			if result.found and ns.Seek then Told(content, id) end
			Shy.Hover.Show(row, content)
			return
		end
	end
	local lines = Tips.Lines()
	if result.kind == "quests" then
		local quest = D.Quest(id)
		if L.Has(id) then
			Tips.Quest(lines, id, true)
		else
			Tips.Offer(lines, quest)
			for _, token in ipairs(quest.starts) do
				local thing = token.kind == "i" and D.Item(token.id) or D.Thing(token.kind, token.id)
				if thing then Tips.Line(lines, "Starts with |cffffffff" .. thing.name .. "|r", C.alert) end
			end
			for _, before in ipairs(quest.preSingle or quest.preGroup or {}) do
				if not L.Done(before) then
					Tips.Line(lines, "First: " .. (D.Name("quests", before) or "another quest"), C.dim)
				end
			end
			Tips.Line(lines, ("You: %s"):format((Standing(id))), C.dim)
		end
	else
		Tips.Double(lines, result.name, W.Yards(result.yards), C.text, C.hot)
		Tips.Line(lines, result.detail, C.dim)
		if result.kind == "friends" then
			-- (Why they aren't on the map, where their copy's own word, or its silence when asked, says it.)
			if not result.placed and result.says then Tips.Line(lines, result.says, C.dim, true) end
		elseif result.kind == "items" then
			for i, source in ipairs(D.Item(id).sources) do
				local thing = i <= 6 and D.Thing(source.kind, source.id)
				if thing then
					local how = source.kind == "v" and "Sold by " or source.kind == "o" and "In " or ""
					Tips.Double(lines, how .. thing.name, source.chance and (source.chance .. "%") or "", C.text, C.hot, true)
				end
			end
			-- What it is worth to you and what you have looted of it yourself (ShyFarm).
			local farm = Shy.addons.Farm
			if farm and farm.ItemLines then
				farm:ItemLines(id, function(left, right) Tips.Double(lines, left, right, C.dim, C.alert, true) end)
			end
		elseif result.kind == "npcs" then
			local npc = D.Npc(id)
			for i, quest in ipairs(npc.gives or {}) do
				if i <= 5 then Tips.Line(lines, "Gives " .. (D.Name("quests", quest) or "a quest"), C.dim, true) end
			end
		end
		if #result.ids > 1 then Tips.Line(lines, ("%d with that name"):format(#result.ids), C.dim) end
	end
	Tips.Open(row, lines, { hints = Hints() })
end

-- The window

local Fill
local Light   -- the left pane's chosen row lit and its counts said (set below)
local Lit     -- ... the row lit alone, its counts as they were

-- A row's edge, set only where it changes. (Every writer of a result row's edge goes through this.)
local function Edge(row, color)
	if row.edge ~= color then
		row.edge = color
		UI.SetBorder(row, color)
	end
end

local FarmTip, FarmMenu, Pick   -- something to farm: its hover, its menu, and farming it (the farm side, below)

-- Farms an item (ShyFarm): the session is set up for it (it asks to start where it drops), to `goal` if given, and
-- the best camp to farm it (R.FarmSpot) is your active waypoint. (A favorite farmed again goes as any pick does: to
-- the picker, when the window was opened as one.)
local function FarmIt(result, goal)
	return Pick({ farm = { kind = "item", id = result.ids[1] } }, nil, goal)
end

-- Your favorites (ShyFarm's): a row each, taller than a result, with the item's picture, how your farming of it
-- went, and a graph of your sessions at the right (a click on it shows the other figure). A click farms it again,
-- to the goal you last farmed it to.
local favRows = {}

local function FavTip(row)
	local farm, entry = Shy.addons.Farm, row.entry
	if not (farm and entry) then return end
	UI.Tip(row, entry.name, nil, { sections = { { title = "Your farming", rows = farm:StatRows(entry.item) } },
		hints = { { "left", entry.goal and ("Farm " .. entry.goal .. " again") or "Farm it again" }, { "right", ns.SAY.options } },
		at = UI.Beside(box, row) })
end

local function FavMenu(row)
	local farm, entry = Shy.addons.Farm, row.entry
	if not (farm and entry) then return end
	Shy.UI.DropMenu(row, function(root)
		root:CreateTitle(entry.name)
		root:CreateButton(entry.goal and ("Farm " .. entry.goal .. " again") or "Farm it again", function() FarmIt(entry, entry.goal) end):SetPrimary()
		local count = root:CreateButton("Farm this many")
		for _, n in ipairs({ 5, 10, 20, 40 }) do count:CreateButton(tostring(n), function() FarmIt(entry, n) end) end
		root:CreateButton(ns.SAY.map, function()
			Show({ kind = "items", name = entry.name, ids = entry.ids, points = entry.points, exact = entry.exact })
		end):SetIcon(UI.MenuGlyph("point"))
		root:CreateDivider()
		root:CreateButton("Remove from favorites", function()
			local now = Shy.addons.Farm
			if now then now:Favorite(entry.item, false) end
		end)
	end, { row = row })
end

function scratch.FavEnter(self)
	UI.SetBorder(self, C.hot)
	FavTip(self)
end
function scratch.FavLeave(self)
	UI.SetBorder(self, C.rowEdge)
	UI.TipHide(self)
end
function scratch.FavMouseUp(self, button)
	if button == "RightButton" then FavMenu(self) else FarmIt(self.entry, self.entry.goal) end
end

local function FavRow(i)
	local row = favRows[i]
	if row then return row end
	local farm = Shy.addons.Farm
	row = CreateFrame("Frame", nil, scroll.content)
	row:SetSize(wide - PAD * 2 - 14, FAV.ROW - 4)
	UI.Skin(row, C.row, C.rowEdge)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(FAV.BIG, FAV.BIG)
	row.icon:SetPoint("LEFT", 10, 0)
	row.slot = Shy.Slot.New(row, { to = row.icon, icon = row.icon, size = FAV.BIG, hover = false })
	row.name = UI.Text(row, "", UI.TYPE.label, false, C.text)
	row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 10 + FAV.BIG + 10, -7)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.line = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.line:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
	row.line:SetJustifyH("LEFT")
	row.line:SetWordWrap(false)
	row.more = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.more:SetPoint("TOPLEFT", row.line, "BOTTOMLEFT", 0, -3)
	row.more:SetJustifyH("LEFT")
	row.more:SetWordWrap(false)
	row.graph = farm:Graph(row, FAV.GRAPH_W, FAV.GRAPH_H)
	row.graph:SetPoint("RIGHT", -10, -1)
	row:EnableMouse(true)
	row:SetScript("OnEnter", scratch.FavEnter)
	row:SetScript("OnLeave", scratch.FavLeave)
	row:SetScript("OnMouseUp", scratch.FavMouseUp)
	UI.PadMouse(row, "Farm", "Menu")
	favRows[i] = row
	return row
end

local function Each(n, one, many) return ("%d %s"):format(n, n == 1 and one or many) end

local function PaintFav(row, entry)
	row.entry = entry
	local st = entry.stats
	row.icon:SetTexture(C_Item.GetItemIconByID(entry.item))
	row.name:SetText(entry.name)
	local line = st.sessions > 0 and { Each(st.sessions, "session", "sessions"), st.looted .. " looted" } or { "Not farmed yet" }
	if st.odds then line[#line + 1] = st.odds end
	row.line:SetText(table.concat(line, "  \194\183  "))
	local more = {}
	if st.best > 0 then more[#more + 1] = ("best %d an hour"):format(math.floor(st.best + 0.5)) end
	if st.worth and st.worth > 0 then more[#more + 1] = UI.Money(st.worth, true, 11) .. " each" end
	if entry.goal then more[#more + 1] = "to " .. entry.goal end
	local yards = entry.yards and W.Yards(entry.yards)
	if yards and yards ~= "" then more[#more + 1] = yards end
	row.more:SetText(table.concat(more, "  \194\183  "))
	local room = row:GetWidth() - FAV.BIG - 30 - FAV.GRAPH_W - 14
	row.name:SetWidth(room)
	row.line:SetWidth(room)
	row.more:SetWidth(room)
	row.graph:Show(entry.item)
end

-- Your favorites as the list shows them, with the nearest place each drops.
function F.Favorites()
	local farm = Shy.addons.Farm
	local list = {}
	for _, fav in ipairs(farm and farm.Favorites and farm:Favorites() or {}) do
		local entry = { kind = "farm", item = fav.item, ids = { fav.item }, goal = fav.goal, stats = fav.stats, detail = "Item",
			name = fav.name or D.Name("items", fav.item) or ("Item " .. fav.item), finished = true, points = ItemPoints(fav.item) }
		entry.nearest, entry.yards = Nearest(entry.points)
		entry.exact = #entry.points <= 4
		list[#list + 1] = entry
	end
	return list
end

-- Hoisted result-row handlers; hover-only action buttons are created lazily on first OnEnter.
function scratch.AddClick(self) Add(self:GetParent().result) end
function scratch.AddEnter(self)
	UI.Tint(self.glyph, C.text)
	UI.Tip(self, ns.SAY.take, nil, { side = "CURSOR" })
end
function scratch.AddLeave(self)
	UI.Tint(self.glyph, C.hot)
	UI.TipHide(self)
	if not self:GetParent():IsMouseOver() then scratch.RowLeave(self:GetParent()) end
end
function scratch.FarmClick(self)
	local result = self:GetParent().result
	if result and result.kind == "items" then FarmIt(result) end
end
function scratch.FarmEnter(self)
	UI.Tint(self.glyph, C.text)
	UI.Tip(self, "Farm this", "Takes you to the best camp to farm it, then counts what you loot, what it's worth and how fast you get it.", { side = "CURSOR" })
end
function scratch.FarmLeave(self)
	UI.Tint(self.glyph, C.alert)
	UI.TipHide(self)
	if not self:GetParent():IsMouseOver() then scratch.RowLeave(self:GetParent()) end
end
function scratch.Starred(self)
	local farm, result = Shy.addons.Farm, self:GetParent().result
	local on = farm and farm.IsFavorite and result and farm:IsFavorite(result.ids[1])
	UI.Tint(self.glyph, on and C.alert or C.dim, on and 1 or 0.6)
	return on
end
function scratch.StarClick(self)
	local farm, result = Shy.addons.Farm, self:GetParent().result
	if not (farm and farm.Favorite and result) then return end
	farm:Favorite(result.ids[1])
	scratch.Starred(self)
	Light()
end
function scratch.StarEnter(self)
	UI.Tint(self.glyph, C.alert, 1)
	UI.Tip(self, scratch.Starred(self) and "A favorite" or "Keep as a favorite",
		"You'll find your favorites under Farm, with how each one went. Click one to farm it again.", { side = "CURSOR" })
end
function scratch.StarLeave(self)
	scratch.Starred(self)
	UI.TipHide(self)
	if not self:GetParent():IsMouseOver() then scratch.RowLeave(self:GetParent()) end
end
function scratch.EnsureRowButtons(row)
	if row.farm then return end
	row.farm = CreateFrame("Button", nil, row)
	row.farm:SetSize(20, 20)
	row.farm:SetPoint("RIGHT", row.add, "LEFT", -6, 0)
	row.farm.glyph = row.farm:CreateTexture(nil, "ARTWORK")
	row.farm.glyph:SetSize(16, 16)
	row.farm.glyph:SetPoint("CENTER")
	Shy.Hover.Glyph(row.farm.glyph, "coin", 16)
	UI.Tint(row.farm.glyph, C.alert)
	row.farm:Hide()
	row.farm:SetScript("OnClick", scratch.FarmClick)
	row.farm:SetScript("OnEnter", scratch.FarmEnter)
	row.farm:SetScript("OnLeave", scratch.FarmLeave)
	row.star = CreateFrame("Button", nil, row)
	row.star:SetSize(20, 20)
	row.star:SetPoint("RIGHT", row.farm, "LEFT", -4, 0)
	row.star.glyph = row.star:CreateTexture(nil, "ARTWORK")
	row.star.glyph:SetSize(STAR, STAR)
	row.star.glyph:SetPoint("CENTER")
	UI.Mipped(row.star.glyph, Shy.MEDIA .. "GlyphStar")
	row.star:Hide()
	row.star:SetScript("OnClick", scratch.StarClick)
	row.star:SetScript("OnEnter", scratch.StarEnter)
	row.star:SetScript("OnLeave", scratch.StarLeave)
	row.star.Starred = scratch.Starred
end
function scratch.RowEnter(self)
	Edge(self, C.hot)
	scratch.EnsureRowButtons(self)
	local farm = Shy.addons.Farm
	if self.result and self.result.farm then
		self.star:ClearAllPoints()
		self.star:SetPoint("RIGHT", -8, 0)
		local item = self.result.farm.kind == "item" and farm ~= nil and farm.Favorite ~= nil
		self.star:SetShown(item)
		if item then
			scratch.Starred(self.star)
			self.far:Hide()
			if self.sub then self.sub:Hide() end
		end
		FarmTip(self)
		return
	end
	self.star:ClearAllPoints()
	self.star:SetPoint("RIGHT", self.farm, "LEFT", -4, 0)
	self.add:Show()
	self.farm:SetShown(self.result ~= nil and self.result.kind == "items" and farm ~= nil and farm.Farm ~= nil)
	self.star:SetShown(self.farm:IsShown() and farm.Favorite ~= nil)
	if self.star:IsShown() then scratch.Starred(self.star) end
	self.far:Hide()
	Tip(self)
end
function scratch.RowLeave(self)
	if self.add:IsMouseOver() or (self.farm and (self.farm:IsMouseOver() or self.star:IsMouseOver())) then return end
	Edge(self, Is(self.result) and C.hot or C.rowEdge)
	self.add:Hide()
	if self.farm then
		self.farm:Hide()
		self.star:Hide()
	end
	self.far:Show()
	if self.sub then self.sub:SetShown(self.result ~= nil and self.result.farm ~= nil) end
	Tips.Close(self)
end
-- On the gamepad: what A (the left button) and X (the right) do on a row.
function scratch.RowA(_, row)
	if not row.result then return false end
	return row.result.farm and "Pick" or "Open"
end
function scratch.RowX(_, row)
	if not row.result then return false end
	return row.result.farm and "Menu" or "Route"
end
function scratch.RowMouseUp(self, button)
	if self.result and self.result.farm then
		if button == "RightButton" then FarmMenu(self, self.result) else Pick(self.result) end
		return
	end
	if button == "RightButton" then Route(self, self.result) else Open(self.result) end
end

-- Reusable item-slot frames pooled across rows so quest-heavy zones never create per-row slots.
scratch.slotPool = {}
scratch.slotOpts = { size = FAV.ICON, hover = false }
function scratch.NewSlot()
	local sf = CreateFrame("Frame", nil, scroll.content)
	sf:SetSize(FAV.ICON, FAV.ICON)
	local icon = sf:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	scratch.slotOpts.to, scratch.slotOpts.icon = icon, icon
	local slot = Shy.Slot.New(sf, scratch.slotOpts)
	slot:Empty(false)
	sf.icon, sf.slot = icon, slot
	sf:Hide()
	return sf
end
function scratch.EnsureSlot(row)
	local sf = row.slotFrame
	if sf then return end
	local pool = scratch.slotPool
	local n = #pool
	if n > 0 then
		sf = pool[n]
		pool[n] = nil
	else
		sf = scratch.NewSlot()
	end
	sf:SetParent(row)
	sf:ClearAllPoints()
	sf:SetPoint("CENTER", row, "LEFT", RAIL, 0)
	sf:Show()
	row.slotFrame, row.icon, row.slot = sf, sf.icon, sf.slot
end
function scratch.ReleaseSlot(row)
	local sf = row.slotFrame
	if not sf then return end
	sf:Hide()
	scratch.slotPool[#scratch.slotPool + 1] = sf
	row.slotFrame, row.icon, row.slot, row.iconTex, row.pictured = nil, nil, nil, nil, nil
end
function scratch.EnsureSign(row)
	if row.sign then return end
	row.sign = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.sign:SetSize(FAV.SIGN, FAV.SIGN)
	row.sign:SetPoint("CENTER", row, "LEFT", RAIL, 0)
	row.sign:Hide()
end
function scratch.EnsureDot(row)
	if row.dot then return end
	row.dot = row:CreateTexture(nil, "ARTWORK")
	row.dot:SetAtlas("WhiteCircle-RaidBlips")
	row.dot:SetSize(12, 12)
	row.dot:SetPoint("CENTER", row, "LEFT", RAIL, 0)
	row.dot:Hide()
end
function scratch.EnsureSub(row)
	if row.sub then return end
	row.sub = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.sub:SetPoint("TOPRIGHT", -10, -19)
	row.sub:SetJustifyH("RIGHT")
	row.sub:Hide()
end
function scratch.SetPic(row, kind)
	local was = row.picKind
	if was == kind then return end
	if was == "mark" then
		row.mark:Hide()
	elseif was == "slot" then
		scratch.ReleaseSlot(row)
	elseif was == "sign" then
		if row.sign then row.sign:Hide() end
	elseif was == "dot" then
		if row.dot then row.dot:Hide() end
	end
	row.picKind = kind
end

local function Row(i)
	local row = rows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, scroll.content)
	row:SetSize(wide - PAD * 2 - 14, ROW - 2)
	UI.Skin(row, C.row, C.rowEdge)
	row.edge = C.rowEdge
	row.mark = ns.CreateMark(row, MARK)
	row.mark:SetPoint("CENTER", row, "LEFT", RAIL, 0)
	-- (A list's mark is its emblem alone: the ring is the map's.)
	row.mark:SetFlat(true)
	row.picKind = "mark"
	row.name = UI.Text(row, "", UI.TYPE.label, false, C.text)
	row.name:SetPoint("TOPLEFT", NAMES, -4)
	row.name:SetWidth(wide - PAD * 2 - 120)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.detail = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.detail:SetPoint("TOPLEFT", NAMES, -19)
	row.detail:SetWidth(wide - PAD * 2 - 70)
	row.detail:SetJustifyH("LEFT")
	row.detail:SetWordWrap(false)
	row.far = UI.Text(row, "", UI.TYPE.body, false, C.hot)
	row.far:SetPoint("TOPRIGHT", -10, -5)
	row.add = CreateFrame("Button", nil, row)
	row.add:SetSize(20, 20)
	row.add:SetPoint("RIGHT", -8, 0)
	row.add.glyph = row.add:CreateTexture(nil, "ARTWORK")
	row.add.glyph:SetAllPoints()
	UI.Mipped(row.add.glyph, Shy.Skin.GLYPH.plus)
	UI.Tint(row.add.glyph, C.hot)
	row.add:Hide()
	row.add:SetScript("OnClick", scratch.AddClick)
	row.add:SetScript("OnEnter", scratch.AddEnter)
	row.add:SetScript("OnLeave", scratch.AddLeave)
	row:EnableMouse(true)
	row:SetScript("OnEnter", scratch.RowEnter)
	row:SetScript("OnLeave", scratch.RowLeave)
	row:SetScript("OnMouseUp", scratch.RowMouseUp)
	UI.PadMouse(row, scratch.RowA, scratch.RowX)
	rows[i] = row
	return row
end

function scratch.HeadEnter(self)
	UI.Ink(self.text, C.hot)
	UI.Tint(self.caret, C.hot)
end
function scratch.HeadLeave(self)
	UI.Ink(self.text, C.dim)
	UI.Tint(self.caret, C.text, 0.85)
end
function scratch.HeadA(_, head)
	local entry = head.entry
	if not (entry and entry.fold) then return false end
	return folded[entry.key] and "Open" or "Fold"
end
function scratch.HeadMouseUp(self, button)
	if button ~= "LeftButton" or not self.entry or not self.entry.fold then return end
	folded[self.entry.key] = not folded[self.entry.key]
	said.browseMap = nil
	results = F.Zone(browsed)
	Fill()
end

-- A heading in the list: what the rows under it are, and how many. One that folds has the caret on the
-- marks' rail and opens or shuts on a click.
local function Head(i)
	local head = heads[i]
	if head then return head end
	head = CreateFrame("Frame", nil, scroll.content)
	head:SetSize(wide - PAD * 2 - 14, HEAD)
	head.caret = head:CreateTexture(nil, "ARTWORK")
	head.caret:SetSize(13, 13)
	head.caret:SetPoint("CENTER", head, "LEFT", RAIL, -1)
	UI.Mipped(head.caret, Shy.Skin.GLYPH.caret)
	UI.Tint(head.caret, C.text, 0.85)
	head.text = UI.Text(head, "", UI.TYPE.small, false, C.dim)
	head.text:SetPoint("BOTTOMLEFT", NAMES, 6)
	head.text:SetWordWrap(false)
	head.count = UI.Text(head, "", UI.TYPE.note, false, C.dim)
	head.count:SetPoint("BOTTOMRIGHT", -10, 6)
	head:SetScript("OnEnter", scratch.HeadEnter)
	head:SetScript("OnLeave", scratch.HeadLeave)
	head:SetScript("OnMouseUp", scratch.HeadMouseUp)
	UI.PadMouse(head, scratch.HeadA)
	heads[i] = head
	return head
end

local function PaintHead(head, entry)
	head.entry = entry
	head.text:SetText(entry.fold and ("%d %s"):format(entry.count, entry.head) or entry.head)
	head.count:SetText(entry.fold and "" or tostring(entry.count))
	head.caret:SetShown(entry.fold == true)
	head.caret:SetRotation(entry.shut and math.pi / 2 or math.pi)
	head:EnableMouse(entry.fold == true)
end

local PaintFarm   -- something to farm's row (below)

-- A row's right: how far, or its number on your route where it is a stop of it already.
local function Far(row, result)
	local nearest = result.nearest
	local routed = nearest and ns.Plan.Has(nearest.map, nearest.x, nearest.y)
	Say(row.far, routed and ("Stop " .. routed) or result.quiet and "" or W.Yards(result.yards))
	InkOnce(row.far, routed and C.good or C.hot)
end

local function PaintRow(row, result)
	if result.farm and PaintFarm then return PaintFarm(row, result) end
	Finish(result)
	-- (The same thing said as it was, at the same width: only its lit edge and how far, which change by themselves.)
	local width = row:GetWidth()
	-- (An item's picture the game hadn't yet is asked for again.)
	if row.result == result and row.sized == width and row.painted == result.detail and row.paintedMark == result.mark
		and row.paintedQuiet == result.quiet and (result.kind ~= "items" or row.pictured) then
		Edge(row, Is(result) and C.hot or C.rowEdge)
		Far(row, result)
		return
	end
	row.painted, row.paintedMark, row.paintedQuiet = result.detail, result.mark, result.quiet
	if row.subShown then
		row.subShown = false
		row.sub:Hide()
	end
	-- (Widths as a quest's row has them, said again only after something else sized them: the window, a farm's row.)
	if row.sized ~= width then
		row.sized = width
		row.name:SetWidth(width - 106)
		row.detail:SetWidth(width - 56)
	end
	row.result = result
	-- (The one the window beside this shows stays lit.)
	Edge(row, Is(result) and C.hot or C.rowEdge)
	Say(row.name, result.name)
	InkOnce(row.name, result.quiet and C.dim or C.text)
	Say(row.detail, result.detail)
	Far(row, result)
	if result.kind == "friends" then
		local wasDot = row.picKind == "dot"
		scratch.SetPic(row, "dot")
		scratch.EnsureDot(row)
		local color = result.class and Shy.ClassColor(result.class)
		local r, g, b = 1, 1, 1
		if color then r, g, b = color.r, color.g, color.b end
		row.dot:SetVertexColor(r, g, b, result.placed and 1 or 0.45)
		if not wasDot then row.dot:Show() end
		row.name:SetTextColor(r, g, b)
		row.name.shyInk = nil
		return
	end
	local picture = result.kind == "items" and C_Item.GetItemIconByID(result.ids[1])
	row.pictured = picture
	if picture then
		scratch.SetPic(row, "slot")
		scratch.EnsureSlot(row)
		if row.iconTex ~= picture then
			row.iconTex = picture
			row.icon:SetTexture(picture)
		end
		return
	end
	row.iconTex = nil
	local sign = not result.mark and Sign(result)
	if sign then
		-- (Anything not a quest or an item wears the family's glyph for what it is, in an empty slot.)
		local wasSign = row.picKind == "sign"
		scratch.SetPic(row, "sign")
		scratch.EnsureSign(row)
		if row.signName ~= sign then
			row.signName = sign
			Shy.Hover.Glyph(row.sign, sign, FAV.SIGN)
		end
		local quiet = result.quiet == true
		if row.signQuiet ~= quiet then
			row.signQuiet = quiet
			UI.Tint(row.sign, quiet and C.dim or C.hot, quiet and 0.7 or 1)
		end
		if not wasSign then row.sign:Show() end
		return
	end
	if result.mark then
		local wasMark = row.picKind == "mark"
		scratch.SetPic(row, "mark")
		local id = result.kind == "quests" and result.ids[1]
		local sub = id and result.mark == "goal" and ns.QuestKind(id) or nil
		-- A quest in the log wears what it asks for next, as on the map.
		if row.markKind ~= result.mark or row.markSub ~= sub then
			row.markKind, row.markSub = result.mark, sub
			row.mark:Set(result.mark, nil, nil, sub)
		end
		if row.markMood ~= nil then
			row.markMood = nil
			row.mark:SetMood(nil)
		end
		if not wasMark then row.mark:Show() end
	elseif result.kind == "quests" then
		local wasMark = row.picKind == "mark"
		scratch.SetPic(row, "mark")
		-- One you can't take now still reads as a quest: its mark in pewter.
		if row.markKind ~= "pickup" or row.markSub ~= nil then
			row.markKind, row.markSub = "pickup", nil
			row.mark:Set("pickup")
		end
		if row.markMood ~= "trivial" then
			row.markMood = "trivial"
			row.mark:SetMood("trivial")
		end
		if not wasMark then row.mark:Show() end
	else
		scratch.SetPic(row, nil)
	end
end

-- Must do

-- A goal worth doing anywhere (Must.lua) as a row of its own, borderless: a gold bar at its left and a wash of gold
-- fading across set it apart from the quests under it. Its glyph and name in gold; at the right the track of its
-- steps, linked (done in mint, the one now in gold and larger, those to come faint; past GOAL.TRACK_MOST, a bar and
-- "3 of 16"); then the quest to do next and how far it is; under that where you take it, or how far along it is.
-- A later goal is one line: the level it opens at in the marks' column, its glyph, its name, its steps.
-- The mouse, a click and a right click are a quest row's: its hover (with what the goal is for), the map, your route.
local GOAL = {
	ROW = 58, GAP = 4,                    -- a goal's row, and the room under it
	SIGN = 18, SMALL = 13,                -- the goal's glyph; a later one's
	BAR = 2, WASH = 0.11, LIT = 0.2,      -- the gold bar; the wash's gold at its left, and under the mouse
	PIP = 6, NOW = 9, STEP = 13, LINK = 1, MOST = 10,   -- the track: a step, the one now, apart, their link, most shown
	TRACK_W = 64, TRACK_H = 3,            -- past MOST: the bar
	NEXT = 32,                            -- the quest's words, in from the names' edge (past "Next")
	LATER = 22,                           -- a later goal's line
}
local goalRows, laterRows = {}, {}

-- Where you take a goal's next quest, or how far along it is: "Burned-Out Remains, Westfall", "needs level 14".
local function Where(goal)
	local quest = D.Quest(goal.id)
	if not quest then return "" end
	if goal.state == "log" then return Progress(goal.id) end
	local Why = ns.Why
	local start = Why and Why.Starts(quest)
	local from = start and (start.item and ("From " .. start.name)
		or (start.name .. (start.map and not start.yards and (", " .. (W.MapName(start.map) or "")) or "")))
	if goal.state == "yet" and Why then
		local line = Why.Line(quest)
		return from and (from .. "  \194\183  " .. line) or line
	end
	return from or ""
end

local function Wash(row, lit)
	local gold = C.alert
	Shy.Gradient(row.wash, "HORIZONTAL", gold[1], gold[2], gold[3], lit and GOAL.LIT or GOAL.WASH, gold[1], gold[2], gold[3], 0)
end

-- Its hover: the quest's, headed by what the goal is and how far along it you are, with why it matters.
local function GoalTip(row, words)
	local goal, id = row.goal, row.goal.id
	local content = not L.Has(id) and ns.Why and ns.Why.Content(id, Hints())
	if not content then return Tip(row) end
	content.strip = goal.words
	content.note = goal.steps > 1 and ("Step %d of %d"):format(goal.step, goal.steps) or words
	content.text = goal.why
	Shy.Hover.Show(row, content)
end

function scratch.PointedMouseUp(self, button)
	if button == "RightButton" then Route(self, self.result) else Open(self.result, self.goal) end
end
local function Pointed(row)
	row:EnableMouse(true)
	row:SetScript("OnMouseUp", scratch.PointedMouseUp)
	UI.PadMouse(row, "Open", "Route")
end

-- A goal whose chain your guide has stepped aside for (Chain.lua).
local function Followed(goal)
	return ns.Chain ~= nil and ns.Chain.Doing() == goal.words
end

local function Dot(row, layer)
	local dot = row:CreateTexture(nil, layer or "ARTWORK")
	UI.Mipped(dot, Shy.MEDIA .. "GlyphDot")
	return dot
end

function scratch.GoalEnter(self)
	Wash(self, true)
	GoalTip(self)
end
function scratch.GoalLeave(self)
	Wash(self, Is(self.result, self.goal) or Followed(self.goal))
	Tips.Close(self)
end

local function GoalRow(i)
	local row = goalRows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, scroll.content)
	row:SetHeight(GOAL.ROW)
	row.wash = row:CreateTexture(nil, "BACKGROUND")
	row.wash:SetAllPoints()
	row.wash:SetColorTexture(1, 1, 1, 1)
	Wash(row, false)
	row.bar = row:CreateTexture(nil, "ARTWORK")
	row.bar:SetPoint("TOPLEFT")
	row.bar:SetPoint("BOTTOMLEFT")
	row.bar:SetWidth(GOAL.BAR)
	UI.Paint(row.bar, C.alert)
	row.sign = row:CreateTexture(nil, "ARTWORK")
	row.sign:SetSize(GOAL.SIGN, GOAL.SIGN)
	row.sign:SetPoint("CENTER", row, "TOPLEFT", RAIL, -16)
	row.title = UI.Text(row, "", UI.TYPE.title, true, C.alert)
	row.title:SetPoint("TOPLEFT", NAMES, -8)
	row.title:SetPoint("RIGHT", row, "RIGHT", -(GOAL.MOST * GOAL.STEP + 18), 0)
	row.title:SetJustifyH("LEFT")
	row.title:SetWordWrap(false)
	row.next = UI.Text(row, "Next", UI.TYPE.small, false, C.dim)
	row.next:SetPoint("TOPLEFT", NAMES, -29)
	row.quest = UI.Text(row, "", UI.TYPE.body, false, C.text)
	row.quest:SetPoint("TOPLEFT", NAMES + GOAL.NEXT, -27)
	row.quest:SetPoint("RIGHT", row, "RIGHT", -64, 0)
	row.quest:SetJustifyH("LEFT")
	row.quest:SetWordWrap(false)
	row.where = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.where:SetPoint("TOPLEFT", NAMES + GOAL.NEXT, -42)
	row.where:SetPoint("RIGHT", row, "RIGHT", -10, 0)
	row.where:SetJustifyH("LEFT")
	row.where:SetWordWrap(false)
	row.far = UI.Text(row, "", UI.TYPE.body, false, C.hot)
	row.far:SetPoint("TOPRIGHT", -10, -27)
	row.pips, row.links = {}, {}
	row.count = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.trackBack = row:CreateTexture(nil, "ARTWORK")
	row.trackBack:SetSize(GOAL.TRACK_W, GOAL.TRACK_H)
	row.trackBack:SetPoint("TOPRIGHT", -10, -15)
	UI.Paint(row.trackBack, C.dim)
	row.trackBack:SetAlpha(0.35)
	row.trackFill = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.trackFill:SetHeight(GOAL.TRACK_H)
	row.trackFill:SetPoint("TOPLEFT", row.trackBack, "TOPLEFT")
	UI.Paint(row.trackFill, C.good)
	row.count:SetPoint("RIGHT", row.trackBack, "LEFT", -6, 0)
	Pointed(row)
	row:SetScript("OnEnter", scratch.GoalEnter)
	row:SetScript("OnLeave", scratch.GoalLeave)
	goalRows[i] = row
	return row
end

-- The steps as linked dots at the row's top right, or past GOAL.MOST a bar and "3 of 16". Nothing for one step.
local function Track(row, step, steps)
	for _, each in ipairs(row.pips) do each:Hide() end
	for _, each in ipairs(row.links) do each:Hide() end
	row.count:Hide()
	row.trackBack:Hide()
	row.trackFill:Hide()
	if steps <= 1 then return end
	if steps > GOAL.MOST then
		row.trackBack:Show()
		local done = step - 1
		row.trackFill:SetShown(done > 0)
		row.trackFill:SetWidth(math.max(1, GOAL.TRACK_W * done / steps))
		row.count:SetText(("%d of %d"):format(step, steps))
		row.count:Show()
		return
	end
	local y = -16
	for k = 1, steps do
		local pip = row.pips[k] or Dot(row, "OVERLAY")
		row.pips[k] = pip
		local x = -(10 + GOAL.NOW / 2) - (steps - k) * GOAL.STEP
		local size = k == step and GOAL.NOW or GOAL.PIP
		pip:ClearAllPoints()
		pip:SetPoint("CENTER", row, "TOPRIGHT", x, y)
		pip:SetSize(size, size)
		if k < step then
			UI.Tint(pip, C.good, 1)
		elseif k == step then
			UI.Tint(pip, C.alert, 1)
		else
			UI.Tint(pip, C.dim, 0.4)
		end
		pip:Show()
		if k < steps then
			local link = row.links[k] or row:CreateTexture(nil, "ARTWORK")
			row.links[k] = link
			link:ClearAllPoints()
			link:SetSize(GOAL.STEP, GOAL.LINK)
			link:SetPoint("LEFT", row, "TOPRIGHT", x, y)
			link:SetColorTexture(1, 1, 1, 1)
			UI.Tint(link, k < step and C.good or C.dim, k < step and 0.7 or 0.3)
			link:Show()
		end
	end
end

local function PaintGoal(row, entry)
	local goal, result = entry.goal, Finish(entry.result)
	row.goal, row.result = goal, result
	Shy.Hover.Glyph(row.sign, goal.sign, GOAL.SIGN)
	UI.Tint(row.sign, C.alert, 1)
	row.title:SetText(goal.words)
	row.quest:SetText(result.name)
	UI.Ink(row.quest, goal.state == "yet" and C.dim or C.text)
	-- (The chain you follow now says so, and stays lit.)
	local followed, where = Followed(goal), Where(goal)
	row.where:SetText(followed and ("Following now  \194\183  " .. where) or where)
	UI.Ink(row.where, followed and C.alert or C.dim)
	local nearest = result.nearest
	local routed = nearest and ns.Plan.Has(nearest.map, nearest.x, nearest.y)
	row.far:SetText(routed and ("Stop " .. routed) or W.Yards(result.yards))
	UI.Ink(row.far, routed and C.good or C.hot)
	Track(row, goal.step, goal.steps)
	Wash(row, followed or Is(result, goal))
end

function scratch.LaterEnter(self)
	self.lit:Show()
	GoalTip(self, ("Opens at level %d"):format(self.goal.opens))
end
function scratch.LaterLeave(self)
	self.lit:SetShown(Is(self.result, self.goal))
	Tips.Close(self)
end

local function LaterRow(i)
	local row = laterRows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, scroll.content)
	row:SetHeight(GOAL.LATER)
	row.lit = row:CreateTexture(nil, "BACKGROUND")
	row.lit:SetAllPoints()
	row.lit:SetColorTexture(1, 1, 1, 1)
	UI.Tint(row.lit, C.alert, 0.08)
	row.lit:Hide()
	-- (The level it opens at stands in the marks' column: when, where the goals above show what.)
	row.level = UI.Text(row, "", UI.TYPE.body, false, C.hot)
	Shy.Theme.Centre(row.level, row, RAIL, 0, "LEFT")
	row.sign = row:CreateTexture(nil, "ARTWORK")
	row.sign:SetSize(GOAL.SMALL, GOAL.SMALL)
	row.sign:SetPoint("LEFT", NAMES, 0)
	row.name = UI.Text(row, "", UI.TYPE.body, false, C.text)
	row.name:SetPoint("LEFT", NAMES + GOAL.SMALL + 8, 0)
	row.name:SetPoint("RIGHT", row, "RIGHT", -70, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.steps = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.steps:SetPoint("RIGHT", -10, 0)
	Pointed(row)
	row:SetScript("OnEnter", scratch.LaterEnter)
	row:SetScript("OnLeave", scratch.LaterLeave)
	laterRows[i] = row
	return row
end

local function PaintLater(row, entry)
	local goal = entry.later
	row.goal, row.result = goal, entry.result
	row.level:SetText(tostring(goal.opens))
	Shy.Hover.Glyph(row.sign, goal.sign, GOAL.SMALL)
	UI.Tint(row.sign, C.dim, 0.9)
	row.name:SetText(goal.words)
	row.steps:SetText(goal.steps > 1 and ("%d steps"):format(goal.steps) or "")
	row.lit:SetShown(Is(row.result, goal))
end

-- Your route

-- Minutes in a few letters: "4 min", "<1 min"; nothing where no way is known.
local function Minutes(seconds)
	if not seconds then return "" end
	if seconds < 60 then return "<1 min" end
	return ("%d min"):format(math.floor(seconds / 60 + 0.5))
end

-- The route's heading: its name, how many stops and how long, the newest-first switch and Clear. A
-- click on it (not on a button) folds the stops away or opens them.
local function RouteHead()
	if routeHead then return routeHead end
	local head = CreateFrame("Frame", nil, scroll.content)
	head:SetSize(wide - PAD * 2 - 14, HEAD + 6)
	head.caret = head:CreateTexture(nil, "ARTWORK")
	head.caret:SetSize(13, 13)
	head.caret:SetPoint("CENTER", head, "LEFT", RAIL, -1)
	UI.Mipped(head.caret, Shy.Skin.GLYPH.caret)
	UI.Tint(head.caret, C.text, 0.85)
	head.text = UI.Text(head, "YOUR ROUTE", UI.TYPE.small, false, C.text)
	head.text:SetPoint("LEFT", NAMES, 0)
	head.count = UI.Text(head, "", UI.TYPE.note, false, C.hot)
	head.count:SetPoint("LEFT", head.text, "RIGHT", 8, 0)
	head.clear = UI.Button(head, "Clear", 50, function() ns.Plan.Clear() end)
	head.clear:SetHeight(20)
	head.clear:SetPoint("RIGHT", -2, 0)
	head.quick = UI.Checkbox(head, "Newest first", function() return ns.Plan.Auto() end, function(on) ns.Plan.Auto(on) end,
		{ desc = "Takes you to what you added last, and to other stops as you pass them. When this is off, your stops stay in the order you set." })
	head.quick:SetPoint("RIGHT", head.clear, "LEFT", -10, 0)
	head:EnableMouse(true)
	head:SetScript("OnEnter", function(self)
		UI.Ink(self.text, C.hot)
		UI.Tint(self.caret, C.hot)
	end)
	head:SetScript("OnLeave", function(self)
		UI.Ink(self.text, C.text)
		UI.Tint(self.caret, C.text, 0.85)
	end)
	head:SetScript("OnMouseUp", function(_, button)
		if button ~= "LeftButton" then return end
		routeShut = not routeShut
		Fill()
	end)
	UI.PadMouse(head, function() return routeShut and "Open" or "Fold" end)
	routeHead = head
	return head
end

-- What a stop's hover says: where it is, how long to get there and the rides on the way.
local function StopTip(row)
	local stop, leg = row.stop, row.leg
	local lines = Tips.Lines()
	Tips.Double(lines, stop.title, Minutes(leg and leg.seconds), C.text, C.hot)
	Tips.Line(lines, stop.where, C.dim)
	for _, ride in ipairs(leg and leg.rides or {}) do Tips.Line(lines, ride, C.text) end
	Tips.Open(row, lines, { hints = { { "left", ns.SAY.map .. ", or drag to reorder" }, { "right", ns.SAY.options } } })
end

-- The menu of one stop of your route, in the route planner: moving it in the order (the same words as the taken
-- guide steps' menu, ns.SAY), taking it off, sending the place to someone. Clearing the whole route is last, in the
-- warning color, and asks for a second click: nothing brings a cleared route back.
local function StopMenu(row)
	local i = row.index
	Shy.UI.DropMenu(row, function(root)
		local SAY = ns.SAY
		root:CreateTitle(row.stop.title)
		if i > 1 then
			root:CreateButton(SAY.top, function() ns.Plan.Move(i, 1) end):SetIcon(UI.MenuGlyph("first"))
			root:CreateButton(SAY.up, function() ns.Plan.Move(i, i - 1) end):SetIcon(UI.MenuGlyph("route"))
		end
		if i < #ns.Plan.List() then
			root:CreateButton(SAY.down, function() ns.Plan.Move(i, i + 1) end):SetIcon(UI.MenuGlyph("later"))
		end
		root:CreateButton(SAY.untake, function() ns.Plan.Remove(i) end):SetIcon(UI.MenuGlyph("back"))
		if ns.ShareMenu then ns.ShareMenu(root, row.stop) end
		root:CreateDivider()
		local clear = root:CreateButton(SAY.clear, function() ns.Plan.Clear() end)
		clear:SetDanger()
		clear:SetConfirm(SAY.clearSure)
	end, { row = row })
end

function scratch.StopEnter(self)
	UI.SetBorder(self, C.hot)
	StopTip(self)
end
function scratch.StopLeave(self)
	UI.SetBorder(self, C.rowEdge)
	Tips.Close(self)
end
function scratch.StopDragStart(self)
	self.dragged = true
	self:SetAlpha(0.6)
	Tips.Close(self)
end
function scratch.StopDragStop(self)
	self:SetAlpha(1)
	local first = stopRows[1]
	local _, cursor = GetCursorPosition()
	local top = first:GetTop() * first:GetEffectiveScale()
	local to = math.floor((top - cursor) / (STOP * first:GetEffectiveScale())) + 1
	ns.Plan.Move(self.index, math.max(1, math.min(to, #ns.Plan.List())))
end
function scratch.StopUp(_, row)
	return row.index and row.index > 1 and "Up" or nil
end
function scratch.StopDown(_, row)
	return row.index and row.index < #ns.Plan.List() and "Down" or nil
end
-- (The pad goes with the stop: the row that shows it once the route is laid again.)
function scratch.StopMove(row, by)
	local to = row.index + by
	ns.Plan.Move(row.index, to)
	UI.PadAim(box, function() return stopRows[to] end)
end
function scratch.StopMoveUp(_, row) scratch.StopMove(row, -1) end
function scratch.StopMoveDown(_, row) scratch.StopMove(row, 1) end
function scratch.StopMouseUp(self, button)
	if self.dragged then
		self.dragged = false
		return
	end
	if button == "RightButton" then
		StopMenu(self)
	else
		ns.ShowOnMap(self.stop.title, { { map = self.stop.map, x = self.stop.x, y = self.stop.y } }, true)
	end
end

-- A stop of the route: its number on the route's mark, its name, where it is and the rides to it, the
-- minutes from the stop before. Dragged up or down it moves there.
local function StopRow(i)
	local row = stopRows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, scroll.content)
	row:SetSize(wide - PAD * 2 - 14, STOP - 2)
	UI.Skin(row, C.row, C.rowEdge)
	row.mark = ns.CreateMark(row, MARK)
	row.mark:SetPoint("CENTER", row, "LEFT", RAIL, 0)
	-- (A list's mark is its emblem alone: the ring is the map's.)
	row.mark:SetFlat(true)
	row.picKind = "mark"
	row.name = UI.Text(row, "", UI.TYPE.label, false, C.text)
	row.name:SetPoint("TOPLEFT", NAMES, -4)
	row.name:SetWidth(wide - PAD * 2 - 120)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.detail = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.detail:SetPoint("TOPLEFT", NAMES, -19)
	row.detail:SetWidth(wide - PAD * 2 - 70)
	row.detail:SetJustifyH("LEFT")
	row.detail:SetWordWrap(false)
	row.far = UI.Text(row, "", UI.TYPE.body, false, C.hot)
	row.far:SetPoint("TOPRIGHT", -10, -5)
	row:EnableMouse(true)
	row:RegisterForDrag("LeftButton")
	row:SetScript("OnEnter", scratch.StopEnter)
	row:SetScript("OnLeave", scratch.StopLeave)
	row:SetScript("OnDragStart", scratch.StopDragStart)
	row:SetScript("OnDragStop", scratch.StopDragStop)
	row:SetScript("OnMouseUp", scratch.StopMouseUp)
	-- On the gamepad: A shows it on the map, X its menu, and the shoulders move it up or down the route (a drag's job).
	UI.PadMouse(row, "Show", "Menu")
	UI.PadAction(row, "LB", { pair = "Move", text = scratch.StopUp, run = scratch.StopMoveUp })
	UI.PadAction(row, "RB", { pair = "Move", text = scratch.StopDown, run = scratch.StopMoveDown })
	stopRows[i] = row
	return row
end

-- A stop's words that hang on where you stand: where it is and the rides there ("Orgrimmar  ·  Fly to
-- Orgrimmar"), and the minutes to it.
local function StopTimes(row, stop, leg)
	local rides = leg and #leg.rides > 0 and ("  \194\183  " .. table.concat(leg.rides, ", ")) or ""
	Say(row.detail, stop.where .. rides)
	Say(row.far, Minutes(leg and leg.seconds))
end

-- Your route's times said again from where you stand now, the stops left where they are laid.
local function RouteTimes()
	local stops = ns.Plan.List()
	if said.stops == 0 or #stops ~= said.stops then return end
	local legs, total = ns.Plan.Legs()
	Say(routeHead.count, ("%d %s%s"):format(#stops, #stops == 1 and "stop" or "stops", total and ("  \194\183  " .. Minutes(total)) or ""))
	if routeShut then return end
	for i, stop in ipairs(stops) do StopTimes(stopRows[i], stop, legs[i]) end
end

-- Lays your route at the list's head from `y`; returns where the list goes on.
local function LayRoute(y)
	if routeHead then routeHead:Hide() end
	for _, row in ipairs(stopRows) do row:Hide() end
	local stops = ns.Plan.List()
	said.stops = #stops
	if #stops == 0 then return y end
	local legs, total = ns.Plan.Legs()
	local head = RouteHead()
	Say(head.count, ("%d %s%s"):format(#stops, #stops == 1 and "stop" or "stops", total and ("  \194\183  " .. Minutes(total)) or ""))
	head.caret:SetRotation(routeShut and math.pi / 2 or math.pi)
	head.quick:Refresh()
	head:ClearAllPoints()
	head:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", 0, -y)
	head:Show()
	y = y + HEAD + 6
	if not routeShut then
		for i, stop in ipairs(stops) do
			local row, leg = StopRow(i), legs[i]
			row.index, row.stop, row.leg = i, stop, leg
			row.mark:Set("way", nil, i)
			row.name:SetText(stop.title)
			StopTimes(row, stop, leg)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", 0, -y)
			row:Show()
			y = y + STOP
		end
	end
	return y + 8
end

-- Paints rows from `results`. When `from` is given, paints the visible viewport first and yields off-screen rows
-- to the next frame past `PAINT_MS` (or `COLD_ROWS` new frames / `RESUME_MS` on continuation turns). Returns true once all entries are laid.
scratch.PAINT_MS, scratch.RESUME_MS, scratch.VIEWPORT, scratch.COLD_ROWS = 2.0, 1.2, 15, 4
function Fill(from, resume)
	if not box then return true end
	local at, y, used, headsUsed, favUsed, goalsUsed, laterUsed, routed, created
	if resume and said.fill then
		local st = said.fill
		at, y, used, headsUsed = st.at, st.y, st.used, st.headsUsed
		favUsed, goalsUsed, laterUsed, routed = st.favUsed, st.goalsUsed, st.laterUsed, st.routed
		said.fill = nil
	else
		said.fill = nil
		at, y, used, headsUsed, favUsed, goalsUsed, laterUsed = 1, LayRoute(0), 0, 0, 0, 0, 0
		routed = y > 0
		zoneButton:Hide()
	end
	created = 0
	local total = #results
	for idx = at, total do
		local entry = results[idx]
		if entry.zone then
			zoneButton:ClearAllPoints()
			zoneButton:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", 0, -y)
			zoneButton:SetLabel(W.MapName(entry.zone) or "This zone")
			zoneButton:Show()
			y = y + ZONE
		elseif entry.head then
			headsUsed = headsUsed + 1
			if not heads[headsUsed] then created = created + 1 end
			local head = Head(headsUsed)
			PaintHead(head, entry)
			head:ClearAllPoints()
			head:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", 0, -y)
			head:Show()
			y = y + HEAD
		elseif entry.goal or entry.later then
			local row
			if entry.goal then
				goalsUsed = goalsUsed + 1
				if not goalRows[goalsUsed] then created = created + 1 end
				row = GoalRow(goalsUsed)
				PaintGoal(row, entry)
			else
				laterUsed = laterUsed + 1
				if not laterRows[laterUsed] then created = created + 1 end
				row = LaterRow(laterUsed)
				PaintLater(row, entry)
			end
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", 0, -y)
			row:SetPoint("RIGHT", scroll.content, "RIGHT", 0, 0)
			row:Show()
			y = y + (entry.goal and GOAL.ROW + GOAL.GAP or GOAL.LATER)
		elseif entry.kind == "farm" then
			favUsed = favUsed + 1
			if not favRows[favUsed] then created = created + 1 end
			local row = FavRow(favUsed)
			row:SetWidth(scroll.content:GetWidth())
			PaintFav(row, entry)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", 0, -y)
			row:Show()
			y = y + FAV.ROW
		else
			used = used + 1
			if not rows[used] then created = created + 1 end
			local row = Row(used)
			PaintRow(row, entry)
			-- (Only Fill places, shows and hides these rows: what it last did to each stands.)
			if row.at ~= y then
				row.at = y
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", scroll.content, "TOPLEFT", 0, -y)
			end
			if used > said.rows then row:Show() end
			y = y + ROW
		end
		if from and idx < total and idx >= scratch.VIEWPORT then
			local elapsed = debugprofilestop() - from
			if elapsed > (resume and scratch.RESUME_MS or scratch.PAINT_MS) or (resume and elapsed > 0 and created >= scratch.COLD_ROWS) then
				if not resume then
					for i = used + 1, said.rows do
						local r = rows[i]
						if r.picKind == "slot" then scratch.SetPic(r, nil) end
						r:Hide()
					end
					for i = headsUsed + 1, #heads do heads[i]:Hide() end
					for i = favUsed + 1, #favRows do favRows[i]:Hide() end
					for i = goalsUsed + 1, #goalRows do goalRows[i]:Hide() end
					for i = laterUsed + 1, #laterRows do laterRows[i]:Hide() end
					scroll.content:SetHeight(math.max(1, y + (total - idx) * ROW))
					scroll:Update()
					empty:Hide()
				end
				said.rows = used
				local st = said.fillState
				if not st then
					st = {}
					said.fillState = st
				end
				st.at, st.y, st.used, st.headsUsed = idx + 1, y, used, headsUsed
				st.favUsed, st.goalsUsed, st.laterUsed, st.routed = favUsed, goalsUsed, laterUsed, routed
				said.fill = st
				return false
			end
		end
	end
	for i = used + 1, said.rows do
		local r = rows[i]
		if r.picKind == "slot" then scratch.SetPic(r, nil) end
		r:Hide()
	end
	said.rows = used
	for i = headsUsed + 1, #heads do heads[i]:Hide() end
	for i = favUsed + 1, #favRows do favRows[i]:Hide() end
	for i = goalsUsed + 1, #goalRows do goalRows[i]:Hide() end
	for i = laterUsed + 1, #laterRows do laterRows[i]:Hide() end
	scroll.content:SetHeight(math.max(1, y))
	scroll:Update()
	-- (With your route at the list's head, a list of nothing says nothing under it.)
	if used > 0 or headsUsed > 0 or favUsed > 0 or goalsUsed > 0 or laterUsed > 0 or routed then
		empty:Hide()
	else
		empty:SetText(heading or "Type part of a name, or pick what to find on the left.")
		empty:Show()
	end
	if not farmSide and not town and query == "" then
		said.browseMap, said.browseSig, said.browseFold = browsed, shownSig, scratch.FoldMask()
		said.browsePlan = ns.Plan and #ns.Plan.List() or 0
	end
	return true
end

-- The farm side (ShyFarm): picked under Farm on the left, the list is the best farms for you or your favorites, and
-- the search box looks only for what you could farm (Farmable.lua): creatures, then items, each with what it is
-- worth. A click farms it: an item, wherever it is best had; a creature, all it drops (its menu: one of them).
-- Opened by T:FindFarm as a picker, a pick goes to whoever asked and the window closes.
local farmSide = false
local picker               -- T:FindFarm's opts while the window is open for them
local SEP = "  \194\183  "

-- How often a kill gives something: "1 in 8", "35%", "1.4 a kill".
local function Per(per)
	if per >= 1 then return ("%.1f a kill"):format(per) end
	if per >= 0.1 then return ("%d%%"):format(math.floor(per * 100 + 0.5)) end
	return ("1 in %d"):format(math.floor(1 / per + 0.5))
end

local function ItemName(id)
	return D.Name("items", id) or C_Item.GetItemNameByID(id) or ("Item " .. id)
end

local function Capital(text)
	return text and (text:gsub("^%l", string.upper)) or nil
end

-- What is farmed now (ShyFarm's session): the creature, and the item counted.
local function Farming()
	local farm = Shy.addons.Farm
	local s = farm and farm.Session and farm:Session()
	return s and s.mob, s and s.want
end

local function FarmDetail(result)
	local f = result.farm
	if f.best then
		local b = f.best
		local words = { b.low and ((b.high and b.high ~= b.low) and ("Level %d-%d"):format(b.low, b.high) or ("Level %d"):format(b.low)) or nil }
		local info = b.camp and Shy.MapInfo(b.camp.map)
		if info then words[#words + 1] = info.name end
		if b.going == "working" then
			words[#words + 1] = "finding the way there"
		elseif b.trip then
			words[#words + 1] = ("%d min away"):format(math.max(1, math.floor(b.trip / 60 + 0.5)))
		end
		return table.concat(words, SEP)
	end
	if f.kind == "creature" then
		local thing = D.Npc(f.id)
		local words = { Capital(thing and D.LevelText(thing)) or "Creature" }
		local farm = Shy.addons.Farm
		local best = farm and farm.KillWorth and select(2, farm:KillWorth(f.id))
		if best and best[1] then
			words[#words + 1] = "drops " .. ItemName(best[1].item) .. (best[2] and (", " .. ItemName(best[2].item)) or "")
		end
		return table.concat(words, SEP)
	end
	if not f.from then return "Item" end
	if f.node then return "Gathered from " .. f.from end
	return "From " .. f.from .. (f.chance and (SEP .. f.chance .. "%") or "")
end

-- Where it stands: the camp a best farm was weighed at; a creature's spawns; the spawns of the creatures you could
-- farm an item from and the nodes that hold it.
local function FarmFinish(result)
	if result.finished then return result end
	result.finished = true
	local f, out = result.farm, result.points
	if f.kind == "any" then
		result.points, result.detail = {}, "No need to pick anything. Everything you loot counts."
		return result
	end
	if not out then
		out = {}
		if f.kind == "creature" then
			out = ThingPoints("npcs", result.ids)
		else
			local item, Fa = D.Item(f.id), ns.Farmable
			for _, source in ipairs(item and item.sources or {}) do
				local ok = source.kind == "o" or (source.kind == "n" and Fa ~= nil and Fa.Creature(source.id))
				local thing = ok and D.Thing(source.kind, source.id)
				if thing then Points(thing.places, out) end
			end
		end
	end
	result.points, result.exact = out, f.best ~= nil or #out <= 4
	result.nearest, result.yards = Nearest(out)
	result.detail = FarmDetail(result)
	return result
end

-- The row's right: what it is worth (one, a kill, an hour there) over what that is of and how far; "farming now"
-- for what you farm.
local function FarmRight(row, result)
	scratch.EnsureSub(row)
	local f, farm = result.farm, Shy.addons.Farm
	if f.kind == "any" then
		Say(row.far, "")
		Say(row.sub, "")
		row.sized = nil
		row.name:SetWidth(row:GetWidth() - NAMES - 20)
		row.detail:SetWidth(row:GetWidth() - NAMES - 20)
		return
	end
	local copper, what
	if f.best then
		copper, what = f.best.net, "an hour"
	elseif f.kind == "creature" then
		copper, what = farm and farm.KillWorth and farm:KillWorth(f.id), "a kill"
	else
		copper, what = farm and farm.Worth and farm:Worth(f.id), "each"
	end
	local mob, want = Farming()
	local now = (f.kind == "creature" and mob == f.id) or (f.kind == "item" and want == f.id)
	local far = f.best and "" or W.Yards(result.yards)
	if copper and copper > 0 then
		Say(row.far, UI.Money(math.floor(copper + 0.5), true, 12, row.far))
		InkOnce(row.far, C.text)
		Say(row.sub, now and "farming now" or (far ~= "" and (what .. SEP .. far) or what))
	else
		Say(row.far, now and "" or far)
		InkOnce(row.far, C.hot)
		Say(row.sub, now and "farming now" or "")
	end
	InkOnce(row.sub, now and C.good or C.dim)
	row.sub:Show()
	row.subShown = true
	-- (The name and the line under it give way to the figures at the right.)
	local width = row:GetWidth() - NAMES
	row.sized = nil
	row.name:SetWidth(math.max(40, width - row.far:GetStringWidth() - 20))
	row.detail:SetWidth(math.max(40, width - row.sub:GetStringWidth() - 20))
end

PaintFarm = function(row, result)
	FarmFinish(result)
	row.result = result
	local f = result.farm
	Say(row.name, result.name)
	Say(row.detail, result.detail)
	if f.kind == "item" then
		scratch.SetPic(row, "slot")
		scratch.EnsureSlot(row)
		local tex = C_Item.GetItemIconByID(f.id) or QUESTION_MARK_ICON
		row.iconTex = tex
		row.icon:SetTexture(tex)
		local quality = C_Item.GetItemQualityByID(f.id)
		if quality then
			row.name:SetTextColor(C_Item.GetItemQualityColor(quality))
			row.name.shyInk = nil
		else
			InkOnce(row.name, C.text)
		end
	else
		local wasSign = row.picKind == "sign"
		scratch.SetPic(row, "sign")
		scratch.EnsureSign(row)
		local glyph = f.kind == "any" and "bag" or "kill"
		row.signName, row.signQuiet = glyph, nil
		-- (Record everything wears the bag's sign, a creature the kill's. The best of the best farms in gold, as the
		-- auction house's farm page lights it.)
		Shy.Hover.Glyph(row.sign, glyph, FAV.SIGN)
		UI.Tint(row.sign, (f.rank == 1 or f.kind == "any") and C.alert or C.text, (f.rank == 1 or f.kind == "any") and 1 or 0.85)
		if not wasSign then row.sign:Show() end
		InkOnce(row.name, C.text)
	end
	FarmRight(row, result)
end

-- Farms it (or tells the picker): a creature, all it drops or `item` of it; an item, `goal` of it.
Pick = function(result, item, goal)
	local f, farm = result.farm, Shy.addons.Farm
	local opts = picker
	if opts and (opts.pick or opts.close) then F.Toggle(false) end
	if opts and opts.pick then
		if item then opts.pick("item", item) else opts.pick(f.kind, f.id) end
		return
	end
	if not farm then return end
	if f.kind == "any" then
		if farm.FarmAnything then farm:FarmAnything() end
	elseif f.kind == "creature" then
		if farm.FarmMob then farm:FarmMob(f.id, item, goal) end
	elseif farm.Farm then
		farm:Farm(f.id, goal)
	end
end

FarmTip = function(row)
	local result = row.result
	local f, farm = result.farm, Shy.addons.Farm
	local lines = Tips.Lines()
	if f.kind == "any" then
		Tips.Line(lines, result.name, C.text)
		Tips.Line(lines, "The clock starts now. Everything you loot counts, wherever you go.", C.dim, true)
		Tips.Open(row, lines, { hints = { { "left", "Start recording" } } })
		return
	end
	Tips.Double(lines, result.name, W.Yards(result.yards), C.text, C.hot)
	if f.kind == "creature" then
		local thing = D.Npc(f.id)
		local level = thing and D.LevelText(thing)
		if level then Tips.Line(lines, Capital(level), C.dim) end
		if f.best then
			Tips.Double(lines, "Kills an hour", tostring(math.floor(f.best.kills + 0.5)), C.dim, C.text)
		end
		local copper, best
		if farm and farm.KillWorth then copper, best = farm:KillWorth(f.id) end
		if copper then Tips.Double(lines, "Each kill is worth", UI.Money(math.floor(copper + 0.5), true), C.dim, C.text) end
		for _, drop in ipairs(best or {}) do
			Tips.Double(lines, ItemName(drop.item), Per(drop.per), C.text, C.hot, true)
		end
	else
		local item, Fa = D.Item(f.id), ns.Farmable
		local n = 0
		for _, source in ipairs(item and item.sources or {}) do
			local ok = source.kind == "o" or (source.kind == "n" and Fa ~= nil and Fa.Creature(source.id))
			local thing = ok and n < 6 and D.Thing(source.kind, source.id)
			if thing then
				n = n + 1
				Tips.Double(lines, (source.kind == "o" and "In " or "") .. thing.name, source.chance and (source.chance .. "%") or "",
					C.text, C.hot, true)
			end
		end
		if farm and farm.ItemLines then
			farm:ItemLines(f.id, function(left, right) Tips.Double(lines, left, right, C.dim, C.alert, true) end)
		end
	end
	Tips.Open(row, lines, { hints = { { "left", picker and picker.pick and "Pick this" or "Farm it" }, { "right", ns.SAY.options } } })
end

FarmMenu = function(row, result)
	local f, farm = result.farm, Shy.addons.Farm
	if f.kind == "any" then return Pick(result) end
	Shy.UI.DropMenu(row, function(root)
		root:CreateTitle(result.name)
		if picker and picker.pick then
			root:CreateButton("Pick this", function() Pick(result) end):SetPrimary()
		elseif f.kind == "creature" then
			root:CreateButton("Farm it", function() Pick(result) end):SetPrimary()
			local best = farm and farm.KillWorth and select(2, farm:KillWorth(f.id, 8))
			if best and #best > 0 then
				local one = root:CreateButton("Just one of its drops")
				for _, drop in ipairs(best) do
					one:CreateButton(ItemName(drop.item), function() Pick(result, drop.item) end):SetDetail(Per(drop.per))
				end
			end
		else
			root:CreateButton("Farm it", function() Pick(result) end):SetPrimary()
			local count = root:CreateButton("Farm this many")
			for _, n in ipairs({ 5, 10, 20, 40 }) do count:CreateButton(tostring(n), function() Pick(result, nil, n) end) end
			if farm and farm.Favorite then
				root:CreateCheckbox("Favorite", function() return farm:IsFavorite(f.id) end, function()
					farm:Favorite(f.id)
					Light()
				end)
			end
		end
		root:CreateDivider()
		root:CreateButton(ns.SAY.take, function() Add(result) end):SetIcon(UI.MenuGlyph("route"))
		root:CreateButton(ns.SAY.map, function() Show(result) end):SetIcon(UI.MenuGlyph("point"))
	end, { row = row })
end

-- The quests' words are searched in turns (Seek.Start, Seek.Go), a little a frame. The rows of the last answer stay
-- until the new one is whole, and it lands whole: the rows and order of a search made at once. A quick one lands in
-- the frame it was typed in; one that took more of its frame than LAND, in the next (listing it is a frame's work of
-- its own). The box tells what you typed once your keys rest (UI.Settle); a newer text meanwhile drops the search
-- under way for its own. Past a fifth of a second the list says it is still searching.
local TURNS = {
	TURN = 1,      -- ms of a frame's search
	LAND = 0.2,    -- ... past this much of it, what was found is made rows in the next frame
	SHOW = 0.8,    -- ... and past this much of the frame, they are shown in the next
	SAY = 0.2,     -- seconds before the list says it is still searching
}
local searching = {}   -- typed: the search under way; since; said: the list says so; ids, n: its answer, to list
local searchDriver

-- A search under way is dropped: the list is going to show something else, or none.
local function Halt()
	said.fill = nil
	said.query = nil
	if not searching.typed then return end
	searching.typed, searching.ids, searching.list = nil, nil, nil
	if ns.Seek then ns.Seek.Stop() end
end

-- The best farms for you (ShyFarm's, weighed over a few frames the first time): a creature each, best first.
-- Second: "working" while they are weighed (ShyFarm says them once, settled). Once shown the list keeps its order
-- while it stays on screen, its rows said again in place; picked again, it is weighed again and its order taken anew.
local BEST = {}   -- order: { [npc] = place } as first shown
function scratch.SortBestFarms(a, b)
	local x, y = BEST.order[a.npc] or math.huge, BEST.order[b.npc] or math.huge
	if x ~= y then return x < y end
	return a.npc < b.npc
end
function F.BestFarms()
	local farm = Shy.addons.Farm
	if not (farm and farm.FarmsFor) then return {}, nil end
	local list, working = farm:FarmsFor(nil)
	if not list and not working then
		farm:RankFarms()
		list, working = farm:FarmsFor(nil)
	end
	if not list then return {}, "working" end
	if not BEST.order then
		BEST.order = {}
		for i, each in ipairs(list) do BEST.order[each.npc] = i end
	end
	local held = {}
	for _, each in ipairs(list) do held[#held + 1] = each end
	table.sort(held, scratch.SortBestFarms)
	list = held
	local out = {}
	for i, each in ipairs(list) do
		local camp = each.camp
		out[i] = { kind = "npcs", name = each.name, ids = { each.npc }, farm = { kind = "creature", id = each.npc, best = each, rank = i },
			points = camp and { { map = camp.map, x = math.floor(camp.x * 10000 + 0.5), y = math.floor(camp.y * 10000 + 0.5) } } or nil }
	end
	return out, working and "working" or nil
end

-- What you could farm by name, creatures first, each kind under its heading.
function F.FarmSearch(text)
	local out, under = {}, {}
	for _, each in ipairs(ns.Farmable and ns.Farmable.Search(text) or {}) do
		local kind = each.kind == "item" and "items" or "npcs"
		if not under[kind] then
			under[kind] = { head = kind == "items" and "ITEMS" or "CREATURES", count = 0 }
			out[#out + 1] = under[kind]
		end
		under[kind].count = under[kind].count + 1
		out[#out + 1] = { kind = kind, name = each.name, ids = each.ids, farm = each }
	end
	return out
end

local NO_FAVORITES = "No favorites yet. Find something you farm and click its star."

-- The list the farm side shows with nothing typed: your favorites, or the best farms.
local function FarmList()
	if chosen == "favorites" then
		results = F.Favorites()
		heading = NO_FAVORITES
		return
	end
	local state, farms
	farms, state = F.BestFarms()
	heading = state == "working" and "Finding the best farms for you..." or "Nothing to farm at your level yet."
	-- Record everything first (nothing in particular, all your loot counts), unless another window is picking one;
	-- the best farms under their heading, which says so while they are found.
	local farm = Shy.addons.Farm
	if (picker and picker.pick) or not (farm and farm.FarmAnything) then
		results = farms
		return
	end
	results = { { kind = "npcs", name = "Record everything", ids = { 0 }, farm = { kind = "any" } } }
	results[2] = { head = #farms > 0 and "BEST FARMS FOR YOU" or (state == "working" and "FINDING THE BEST FARMS FOR YOU..."
		or "NOTHING TO FARM AT YOUR LEVEL YET"), count = #farms > 0 and #farms or "" }
	for _, each in ipairs(farms) do results[#results + 1] = each end
end

-- A list just made, its counts said: what it was made from, kept (said).
local function Stated()
	said.version, said.stamp, said.level, said.map = L.version, L.stamp, L.Level(), W.map
end

-- Picks a Farm row on the left: its list, the search box looking only for what you could farm. (The best farms
-- picked again: weighed again, their order taken anew.)
local function FarmSide(key)
	if key == "best" then
		local farm = Shy.addons.Farm
		local _, working = farm and farm.FarmsFor and farm:FarmsFor(nil)
		if BEST.order and farm and farm.RankFarms and not working then farm:RankFarms() end
		BEST.order = nil
	end
	Halt()
	said.browseMap = nil
	query = ""
	if not town then routeShut = true end
	farmSide, town, chosen = true, { key = key }, key
	if input then input:Refresh() end
	FarmList()
	Light()
	Stated()
	Fill()
end

-- Nothing asked: the zone's quests, the one you are in unless another was picked.
function scratch.FillTimed()
	if not Fill(debugprofilestop()) and searchDriver then searchDriver:Wake() end
end

local function Browse()
	local target = (picked and browsed) or W.map
	local foldMask = scratch.FoldMask()
	local planCount = ns.Plan and #ns.Plan.List() or 0
	if target and not farmSide and not town and query == "" and not said.fill and not searching.typed
		and said.browseMap == target and said.browseSig == ListSig(target)
		and said.browseFold == foldMask and said.browsePlan == planCount
		and said.version == L.version and said.stamp == L.stamp and said.level == L.Level() and said.map == W.map then
		if W.north ~= said.north or W.west ~= said.west then
			said.north, said.west = W.north, W.west
			RouteTimes()
			for i = 1, said.rows do
				local row = rows[i]
				local result = row.result
				if result then
					result.nearest, result.yards = scratch.Locate(result)
					Far(row, result)
				end
			end
		end
		return
	end
	Halt()
	said.browseMap = nil
	query, town, routeShut, chosen = "", nil, false, "quests"
	farmSide, picker = false, nil
	if input then input:Refresh() end
	if not picked or not browsed then browsed = W.map end
	results = F.Zone(browsed)
	heading = browsed and "No quests start here." or nil
	Light()
	Stated()
	scratch.FillTimed()
end

local SEARCHING_ROW = { head = "SEARCHING QUESTS...", count = "" }

-- True when F.Search would search the quests' words for `typed` (their words ready).
local function Seeks(typed)
	local Seek = ns.Seek
	if not (Seek and Seek.Ready()) then return false end
	local text = typed:lower()
	if tonumber(text:match("^#?(%d+)$") or "") then return false end
	return Seek.Asks(typed) or (#text >= 2 and not text:find("[\t\n]"))
end

-- What the list says of what was found: nothing, or that nothing was.
local function Heading(waits)
	return waits and "Searching quests..."
		or (#strtrim(query) >= 2 or tonumber(strtrim(query):match("^#?(%d+)$") or "")) and "No matches." or nil
end

-- What was found, on the screen whole (off-screen rows finish on the next turn past PAINT_MS).
local function Show(list, from)
	said.query = searching.typed
	Stated()
	searching.typed, searching.ids, searching.list = nil, nil, nil
	results = list
	heading = Heading(false)
	Lit()
	return Fill(from or debugprofilestop())
end

-- What was found, made rows: shown now if the frame (begun at `from`) has room left for it, else in the next.
-- True once shown whole.
local function Land(ids, n, from)
	local list = F.Search(query, true, ids, n)
	if debugprofilestop() - from <= TURNS.SHOW then
		return Show(list, from)
	end
	searching.ids, searching.list = nil, list
	return false
end

local Look
-- A frame of the search under way; false once there is none.
local function SearchTurn()
	if said.fill then
		if not Fill(debugprofilestop(), true) then return true end
		if not searching.typed then return false end
	end
	local typed = searching.typed
	if not typed then return false end
	if searching.list then return not Show(searching.list, debugprofilestop()) end
	if searching.ids then return not Land(searching.ids, searching.n, debugprofilestop()) end
	local Seek = ns.Seek
	if not Seek.Ready() then
		-- (The words were let go of: searched for again once they are in.)
		searching.typed = nil
		Look(query)
		return false
	end
	local from = debugprofilestop()
	local ids, n = Seek.Go(TURNS.TURN)
	if ids then
		searching.ids, searching.n = ids, n
		if debugprofilestop() - from <= TURNS.LAND then return not Land(ids, n, from) end
		return true
	end
	if n == nil then Seek.Start(typed) end   -- (dropped by a search made at once meanwhile: begun again)
	if not searching.said and GetTime() - searching.since >= TURNS.SAY then
		searching.said = true
		if #results > 0 then
			table.insert(results, 1, SEARCHING_ROW)
		else
			heading = "Searching quests..."
		end
		Fill()
	end
	return true
end

local Relook
function Look(text)
	if farmSide then
		Halt()
		query = text or ""
		local typed = strtrim(query)
		if typed == "" then
			FarmList()
		else
			results = F.FarmSearch(typed)
			heading = #typed >= 2 and "Nothing to farm by that name." or nil
		end
		-- (Typing changes no count: the pane's counts stand as they were.)
		Lit()
		Fill()
		return
	end
	-- (A search begun folds your route to its heading: the results get the room.)
	if strtrim(query) == "" and not town then routeShut = true end
	query = text or ""
	if strtrim(query) == "" then
		Browse()
		return
	end
	town, chosen = nil, nil
	said.browseMap = nil
	local typed = strtrim(query)
	if typed == said.query and not searching.typed and not said.fill and (not ns.Seek or ns.Seek.Ready())
		and said.version == L.version and said.stamp == L.stamp and said.level == L.Level() and said.map == W.map then
		return
	end
	if Seeks(typed) then
		local from = debugprofilestop()
		ns.Seek.Start(typed)
		local ids, n = ns.Seek.Go(TURNS.TURN)
		if not searching.typed then searching.since, searching.said = GetTime(), false end
		searching.typed, searching.ids, searching.n, searching.list = typed, ids, n, nil
		if ids and debugprofilestop() - from <= TURNS.LAND and Land(ids, n, from) then return end
		searchDriver:Wake()
		return
	end
	Halt()
	local waits
	results, waits = F.Search(query, true)
	if not waits then
		said.query = typed
		Stated()
	end
	-- (The quests' words come a little a frame: this search is made again once they are in.)
	if waits then ns.Seek.Warm(Relook) end
	heading = Heading(waits)
	Lit()
	scratch.FillTimed()
end

function Relook()
	if open and not farmSide and not town and strtrim(query) ~= "" then Look(query) end
end

-- Lists a service (or, "friends", your friends online).
local function Nearby(key, kind, title, word, nothing, profession)
	Halt()
	said.browseMap = nil
	query = ""
	farmSide, picker = false, nil
	if input then input:Refresh() end
	if not town then routeShut = true end
	town, chosen = { key = key }, key
	if key == "friends" then
		results = F.Friends()
		heading = Shy.addons.Maps and nothing or "Friends come with ShyMaps."
	else
		results = F.Town(kind, title, word, profession)
		heading = nothing
	end
	Light()
	Stated()
	scratch.FillTimed()
end

local NONE = "None of those on this continent."

local function ClassTrainer()
	local _, token = UnitClass("player")
	return token and (token:sub(1, 1) .. token:sub(2):lower() .. " Trainer") or nil
end
F.ClassTrainer = ClassTrainer

-- The professions' menu, and every trainer's, from the left pane's last two rows.
local function ProfessionMenu(root)
	root:CreateTitle("Profession trainers")
	root:CreateButton("Any profession", function() Nearby("profession", "profession", nil, nil, NONE) end)
	for _, name in ipairs(D.Professions()) do
		root:CreateButton(name, function() Nearby("p:" .. name, nil, nil, nil, NONE, name) end)
	end
end

local function TrainerMenu(root)
	root:CreateTitle("Trainers")
	for _, called in ipairs(D.TrainerTitles()) do
		root:CreateButton(called, function() Nearby("t:" .. called, nil, called, nil, NONE) end)
	end
end

-- What to find, down the left pane: { key, label, word (what a result is called) | title (the trainers
-- so titled) | menu, help, sign }. A service's key is its D.Town kind and its sign the family's glyph for it
-- (SIGNS, Shy.Hover's); the ones Pins.lua can keep on the map (ns.SERVICES) get the star.
local SECTIONS = {
	{ head = "FIND", rows = {
		{ key = "quests", label = "Quests", mark = "pickup", help = "Quests in your zone, or any zone you pick at the top of the list.",
			count = function() return W.map and #L.StartsOn(W.map) or 0 end },
		{ key = "friends", label = "Friends", glyph = Shy.MEDIA .. "GlyphPeople", help = "Where your friends online are, if they use ShyMaps.",
			count = function() return #F.Friends() end },
	} },
	{ head = "FARM", when = function() local farm = Shy.addons.Farm; return farm ~= nil and farm.Favorites ~= nil end, rows = {
		{ key = "best", label = "Best farms", sign = "gold",
			help = "Where you'd make the most gold an hour right now, travel time included. Search for any item or creature to farm.",
			count = function()
				local farm = Shy.addons.Farm
				local list = farm and farm.FarmsFor and farm:FarmsFor(nil)
				return list and #list or 0
			end },
		{ key = "favorites", label = "Favorites", glyph = Shy.MEDIA .. "GlyphStar",
			help = "The things you farm most, with how each one went and a graph of your sessions. Click one to farm it again.",
			count = function() local farm = Shy.addons.Farm; return farm and farm.Favorites and #farm:Favorites() or 0 end },
	} },
	{ head = "NEARBY", rows = {
		{ key = "inn", label = "Innkeeper", word = "Innkeeper", sign = SIGNS.inn },
		{ key = "flight", label = "Flight master", word = "Flight master", sign = SIGNS.flight },
		{ key = "repair", label = "Repairs", word = "Repair vendor", sign = SIGNS.repair },
		{ key = "mail", label = "Mailbox", word = "Mailbox", sign = SIGNS.mail },
		{ key = "bank", label = "Bank", word = "Banker", sign = SIGNS.bank },
		{ key = "auction", label = "Auction house", word = "Auctioneer", sign = SIGNS.auction },
		{ key = "stable", label = "Stable master", word = "Stable master", sign = SIGNS.stable },
		{ key = "trainer", label = "Class trainer", title = ClassTrainer, nothing = "No trainer for your class on this continent.", sign = SIGNS.trainer },
		{ key = "food", label = "Food and drink", word = "Sells food and drink", sign = SIGNS.food },
		{ key = "reagents", label = "Reagents", word = "Sells reagents", sign = SIGNS.reagents },
		{ key = "poisons", label = "Poisons", word = "Sells poisons", sign = SIGNS.poisons },
		{ key = "ammo", label = "Ammunition", word = "Sells ammunition", sign = SIGNS.ammo },
		{ key = "bags", label = "Bags", word = "Sells bags", sign = SIGNS.bags },
		{ key = "trade", label = "Trade goods", word = "Sells trade goods", sign = SIGNS.trade },
		{ key = "battle", label = "Battlemaster", word = "Battlemaster", sign = SIGNS.battle },
		{ key = "spirit", label = "Spirit healer", word = "Spirit healer", sign = SIGNS.spirit },
		{ key = "stone", label = "Meeting stone", word = "Meeting stone", sign = SIGNS.stone },
		{ key = "profession", label = "Professions", menu = ProfessionMenu, help = "Profession trainers.", sign = SIGNS.profession },
		{ key = "trainers", label = "All trainers", menu = TrainerMenu, help = "Every kind of trainer, by title.", sign = SIGNS.trainers },
	} },
}

-- Menu names of the services that can stay on the map (Pins.lua draws them).
local KEPT = { inn = "Innkeepers", flight = "Flight masters", repair = "Repair vendors", mail = "Mailboxes", bank = "Bankers",
	auction = "Auctioneers", stable = "Stable masters", trainer = "Trainers for your class", profession = "Profession trainers",
	battle = "Battlemasters", spirit = "Spirit healers", stone = "Meeting stones", food = "Food and drink", reagents = "Reagent vendors",
	poisons = "Poison vendors", ammo = "Ammunition vendors", trade = "Trade goods" }
ns.KEPT = KEPT   -- the map's own menu lists them too (LogRows.lua)

-- Whether Pins.lua can keep a service on the map (ns.SERVICES).
local function CanKeep(key)
	for _, kind in ipairs(ns.SERVICES or {}) do
		if kind == key then return true end
	end
	return false
end

-- The zone picker's menu: where you are, then every zone with quests by continent, each with how many you
-- could take there now.
local function ZoneMenu(root)
	local Why = ns.Why
	if not Why then return end
	if W.map and browsed ~= W.map then
		root:CreateButton("Where you are", function()
			picked = false
			Browse()
		end):SetDetail(W.MapName(W.map) or "")
	end
	for _, group in ipairs(Why.Zones()) do
		local sub = root:CreateButton(group.name)
		sub:SetScrollMode(360)
		for _, each in ipairs(group.maps) do
			local map = each.map
			local entry = sub:CreateRadio(each.name, function() return browsed == map end, function()
				browsed, picked = map, true
				Browse()
			end)
			local now = #L.StartsOn(map)
			if now > 0 then entry:SetDetail(tostring(now)) end
		end
	end
end

-- The left pane

-- A row of what to find: its picture in a tile, its name, and at the right its count, its caret (a
-- menu) or the star that keeps the service on the map. Lit as a pressed row while it is what the list
-- shows, in the family's own look (UI.Press).
local function Category(spec, y)
	local row = CreateFrame("Button", nil, side.content)
	row:SetSize(SIDE - 14, SIDE_ROW)
	row:SetPoint("TOPLEFT", 0, -y)
	row.key, row.spec = spec.key, spec
	local tile = CreateFrame("Frame", nil, row)
	tile:SetSize(TILE, TILE)
	tile:SetPoint("LEFT", 8, 0)
	if spec.mark then
		row.mark = ns.CreateMark(tile, TILE - 2)
		row.mark:SetPoint("CENTER")
		row.mark:SetFlat(true)
		row.mark:Set(spec.mark)
	else
		-- (Every other row wears a glyph of the family's, in your color, in an empty slot: inside its frame, drawn
		-- for the size it stands at.)
		tile.icon = tile:CreateTexture(nil, "ARTWORK")
		tile.icon:SetSize(TILE - GLYPH_IN * 2, TILE - GLYPH_IN * 2)
		tile.icon:SetPoint("CENTER")
		if spec.sign then Shy.Hover.Glyph(tile.icon, spec.sign, TILE - GLYPH_IN * 2) else UI.Mipped(tile.icon, spec.glyph) end
		UI.Tint(tile.icon, C.hot, 1)
		tile.slot = Shy.Slot.New(tile, { size = TILE, well = false })
		tile.slot:Empty(true)
	end
	row.tile = tile
	row.label = UI.Text(row, spec.label, UI.TYPE.label, false, C.text)
	row.label:SetPoint("LEFT", tile, "RIGHT", 10, 0)
	row.label:SetWidth(SIDE - 14 - 8 - TILE - 10 - 44)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)
	row.right = UI.Text(row, "", UI.TYPE.note, false, C.hot)
	row.right:SetPoint("RIGHT", -10, 0)
	if spec.menu then
		row.caret = row:CreateTexture(nil, "ARTWORK")
		row.caret:SetSize(10, 10)
		row.caret:SetPoint("RIGHT", -10, 0)
		UI.Mipped(row.caret, Shy.Skin.GLYPH.caret)
		row.caret:SetRotation(math.pi / 2)
		UI.Tint(row.caret, C.text, 0.85)
	end
	if CanKeep(spec.key) then
		local star = CreateFrame("Button", nil, row)
		star:SetSize(STAR + 8, STAR + 8)
		star:SetPoint("RIGHT", -6, 0)
		star.glyph = star:CreateTexture(nil, "ARTWORK")
		star.glyph:SetSize(STAR, STAR)
		star.glyph:SetPoint("CENTER")
		UI.Mipped(star.glyph, Shy.MEDIA .. "GlyphStar")
		star:SetScript("OnClick", function()
			T.db.services[spec.key] = not T.db.services[spec.key]
			ns.Apply()
			Light()
		end)
		star:SetScript("OnEnter", function(self)
			UI.Tint(self.glyph, C.alert, 1)
			self.kept = nil
			UI.Tip(self, "Keep on the map", ("%s stay on the map no matter what you search for."):format(KEPT[spec.key] or spec.label), { side = "CURSOR" })
		end)
		star:SetScript("OnLeave", function(self)
			UI.TipHide(self)
			Light()
		end)
		row.star = star
	end
	UI.Press(row, { fill = C.row, bare = true, sink = { tile, row.label, row.right } })
	function row:OnLook(s)
		if s.on and not s.down then UI.Paint(self.shyBg, C.fill) end
	end
	row:SetOn(false)
	row:SetScript("OnClick", function(self)
		if spec.menu then
			Shy.UI.DropMenu(self, spec.menu)
		elseif spec.key == "quests" then
			Browse()
		elseif spec.key == "friends" then
			Nearby("friends", nil, nil, nil, "Nobody on your friends list is online.")
		elseif spec.key == "favorites" or spec.key == "best" then
			FarmSide(spec.key)
		else
			Nearby(spec.key, spec.title and nil or spec.key, spec.title and spec.title() or nil, spec.word, spec.nothing or NONE)
		end
	end)
	if spec.help then UI.Help(row, spec.label, spec.help, { side = "CURSOR" }) end
	cats[#cats + 1] = row
	return row
end

-- Each section made the first time it stands, and laid again whenever asked: a section another addon answers
-- for stands only while it's on (ShyFarm's favorites), so the pane follows it turned off or on.
local function BuildSide()
	local y = 4
	for _, section in ipairs(SECTIONS) do
		local shown = not section.when or section.when()
		if shown and not section.made then
			section.made = { head = UI.Text(side.content, section.head, UI.TYPE.small, false, C.dim) }
			for i, spec in ipairs(section.rows) do section.made[i] = Category(spec, 0) end
		end
		local made = section.made
		if made then
			made.head:SetShown(shown)
			for i = 1, #section.rows do made[i]:SetShown(shown) end
		end
		if shown then
			made.head:ClearAllPoints()
			made.head:SetPoint("TOPLEFT", 8, -y - (SIDE_HEAD - 12))
			y = y + SIDE_HEAD
			for i = 1, #section.rows do
				made[i]:ClearAllPoints()
				made[i]:SetPoint("TOPLEFT", 0, -y)
				y = y + SIDE_ROW
			end
			y = y + 6
		end
	end
	side.content:SetHeight(y)
	side:Update()
end

-- The chosen row lit (the professions' and trainers' rows for any of theirs), every star as kept or not,
-- and the counts.
-- (Each set only where it changed: typing a search lights nothing again.)
Lit = function()
	for _, row in ipairs(cats) do
		local key = row.key
		local on = chosen == key
		if chosen and key == "profession" and chosen:sub(1, 2) == "p:" then on = true end
		if chosen and key == "trainers" and chosen:sub(1, 2) == "t:" then on = true end
		if row.lit ~= on then
			row.lit = on
			row:SetOn(on)
		end
		local star = row.star
		if star then
			local kept = T.db.services[key] == true
			if star.kept ~= kept then
				star.kept = kept
				UI.Tint(star.glyph, kept and C.alert or C.dim, kept and 1 or 0.35)
			end
		end
	end
end
Light = function()
	Lit()
	for _, row in ipairs(cats) do
		if row.spec.count then
			local n = row.spec.count()
			Say(row.right, n > 0 and tostring(n) or "")
		end
	end
end

-- For tests and other addons: the left pane's row for a category.
function F.Category(key)
	for _, row in ipairs(cats) do
		if row.key == key then return row end
	end
end

-- The window flows: wider, the list is (the left pane keeps its width); taller, both panes are.
local function Lay(_, width, height)
	wide = width - SIDE - PAD
	local listW = width - PAD * 3 - SIDE
	local tall = height - HEADER - PAD - 8
	side:SetSize(SIDE, tall)
	rule:SetHeight(tall)
	input:SetWidth(listW)
	scroll:SetSize(listW, height - HEADER - 10 - SEARCH - 10 - PAD)
	scroll.content:SetWidth(listW - 14)
	for _, row in ipairs(rows) do
		row:SetWidth(listW - 14)
		row.name:SetWidth(listW - 120)
		row.detail:SetWidth(listW - 70)
		row.sized = nil
	end
	for _, head in ipairs(heads) do head:SetWidth(listW - 14) end
	if routeHead then routeHead:SetWidth(listW - 14) end
	for _, row in ipairs(stopRows) do
		row:SetWidth(listW - 14)
		row.name:SetWidth(listW - 120)
		row.detail:SetWidth(listW - 70)
	end
	zoneButton:SetWidth(listW - 14)
	zoneButton.text:SetWidth(listW - 14 - 31)
	empty:SetWidth(listW - 40)
	scroll:Update()
end

local function Create()
	box = UI.Window({
		id = "shyquest.find", portrait = "Interface\\Icons\\INV_Misc_Spyglass_02",
		name = "ShyQuestFinder",
		title = "Quest finder",
		width = WIDTH,
		height = HEIGHT,
		point = { "CENTER", "CENTER", 260, 20 },
		shown = function() return open end,
		grip = { flow = Lay, max = { 640 } },
		strata = "HIGH",
		onClose = function() open = false end,
		close = function() F.Toggle(false) end,
		head = { size = "window", icon = T.mark, title = "Find" },
	})
	-- On the gamepad the pad starts on the first thing found, else as the window reads.
	UI.PadFirst(box, function()
		for _, row in ipairs(rows) do
			if row:IsVisible() and row.result then return row end
		end
	end)
	-- Open or shut, however it happened (its lens, Esc, its ×, a command): the quest card's lens stays lit with it.
	box:HookScript("OnShow", function()
		Shy:Fire("SHYQUEST_FINDER", true)
	end)
	box:HookScript("OnHide", function()
		-- (Shut, it was a picker for nobody any more, and a search under way is for nobody either.)
		picker = nil
		Halt()
		Shy:Fire("SHYQUEST_FINDER", false)
	end)

	local listW = WIDTH - PAD * 3 - SIDE
	local listX = PAD + SIDE + PAD
	-- Everything under the header stands on the body: clear of the look's work round the edge (UI.Body).
	local body = UI.Body(box)

	-- The left pane: what to find, with a hairline between it and the list.
	side = UI.ScrollArea(body, SIDE, HEIGHT - HEADER - PAD - 8)
	side:SetPoint("TOPLEFT", PAD, -HEADER - 8)
	rule = box:CreateTexture(nil, "ARTWORK")
	rule:SetWidth(1)
	rule:SetPoint("TOPLEFT", side, "TOPRIGHT", PAD / 2, 0)
	UI.Paint(rule, C.border)
	BuildSide()

	-- The right pane: the search box over the list.
	input = UI.Input(body, nil, function() return query end, function(text) Look(text) end,
		{ width = listW, live = true, maxLetters = 80,
		placeholder = function() return farmSide and "Search for an item or creature to farm" or "Quest, reward, creature, item or friend" end })
	input:SetPoint("TOPLEFT", listX, -HEADER - 10)
	-- What can be typed to find quests, which the box can't show.
	input.box:HookScript("OnEnter", function(self)
		if farmSide or not ns.Seek then return end
		UI.Tip(self, "Find quests by their words", nil, { sections = { { rows = ns.Seek.HELP } } })
	end)
	input.box:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- (Every quest's words are made a little a frame from the moment you go to type: a list browsed needs none.)
	input.box:HookScript("OnEditFocusGained", function()
		if not farmSide and ns.Seek then ns.Seek.Warm() end
	end)
	input:Refresh()
	scroll = UI.ScrollArea(body, listW, HEIGHT - HEADER - 10 - SEARCH - 10 - PAD)
	scroll:SetPoint("TOPLEFT", listX, -HEADER - 10 - SEARCH - 10)
	for i = 1, 8 do scratch.slotPool[i] = scratch.NewSlot() end
	-- The zone the list is of, in the list's head: its caret picks another.
	zoneButton = UI.MenuButton(scroll.content, { write = ZoneMenu, width = listW - 14, height = ZONE - 6,
		font = UI.NameFont(UI.TYPE.label), caretY = 1, inset = NAMES, menu = { fit = true } })
	zoneButton:Hide()
	empty = UI.Text(body, "", UI.TYPE.label, false, C.dim)
	empty:SetPoint("TOP", scroll, "TOP", 0, -40)
	empty:SetWidth(listW - 40)
	empty:SetJustifyH("CENTER")
	Lay(box, WIDTH, HEIGHT)
	searchDriver = Shy.Driver(box, "frame: quest finder search", SearchTurn)

	-- Your farming changed (ShyFarm): the farm side's list again (the best farms as they are weighed, the favorites
	-- with their stats, what you farm now), and the counts.
	-- What the window beside this one shows, or the chain you follow, changed: the rows are lit anew.
	F.Picked = function()
		said.browseMap = nil
		if open then Fill() end
	end
	Shy:On("SHY_QUEST_CHAIN", F.Picked)

	Shy:On("SHY_FARM", function()
		if not open then return end
		if farmSide then
			if strtrim(query) == "" then FarmList() end
			Fill()
		end
		Light()
	end)

	-- Your route changed (here, on the card, on the map): it is laid again.
	ns.Plan.Watch(function()
		said.browseMap = nil
		if open then Fill() end
	end)
	-- Told of your route, a build or a pulse between: what the list says hangs on the log, your level and your zone,
	-- its distances and your route's times on where you stand. A telling that moved none of those does nothing.
	ns.OnRoute(function()
		if not open then return end
		if said.version ~= L.version or said.stamp ~= L.stamp or said.level ~= L.Level() or said.map ~= W.map then
			Stated()
			Light()
			-- The zone's list again when how its quests stand has changed, or you walked into another zone.
			if query == "" and not town and ns.Why then
				local map = picked and browsed or W.map
				if map ~= browsed or (map and ListSig(map) ~= shownSig) then
					Browse()
					return
				end
				-- How far along a quest in the log is isn't in the list's sig: those rows are said again.
				for i = 1, said.rows do
					local row = rows[i]
					local result = row.result
					if result and result.state == "log" then
						result.finished = nil
						PaintRow(row, result)
					end
				end
			end
		end
		if W.north == said.north and W.west == said.west then return end
		said.north, said.west = W.north, W.west
		-- (Your route's times are from where you stand: they are said again as you go.)
		RouteTimes()
		for i = 1, said.rows do
			local row = rows[i]
			local result = row.result
			if result then
				result.nearest, result.yards = scratch.Locate(result)
				if result.farm then FarmRight(row, result) else Far(row, result) end
			end
		end
	end)
	-- Your friends online counted again as they come and go.
	local friends = CreateFrame("Frame")
	for _, event in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE" }) do
		friends:RegisterEvent(event)
	end
	friends:SetScript("OnEvent", function()
		if open then Light() end
	end)
end

-- The window's frame, once made.
function F.Window()
	return box
end

-- Opens the window on a zone's quests: `map`'s, or (nil) the one you are in, followed as you go.
function F.Browse(map)
	if not box then Create() end
	browsed, picked = map, map ~= nil
	open = true
	Shy.HUD.Update(box)
	Browse()
	input:Refresh()
end

-- Opens the window on what you could farm (T:FindFarm): the best farms (opts.list "favorites": your favorites), the
-- search box ready for a name. opts.pick(kind, id) is told what was picked, in place of farming it.
function F.Farm(opts)
	if not box then Create() end
	open = true
	Shy.HUD.Update(box)
	picker = opts
	FarmSide(opts and opts.list == "favorites" and "favorites" or "best")
	input.box:SetFocus()
end

-- Opens or closes the window; with `text`, opens with that search. With nothing asked it lists the zone's
-- quests; `map` lists that zone's.
function F.Toggle(show, text, map)
	local wasOpen = open
	if not box then Create() end
	if show == nil then show = not open end
	open = show and true or false
	if open ~= wasOpen or box:IsShown() ~= open then Shy.HUD.Update(box) end
	if open then
		if map then browsed, picked = map, true end
		if text and text ~= "" then
			-- (A search asked for is of everything, whatever side the window was left on.)
			farmSide, picker = false, nil
			Look(text)
			if not wasOpen then Light() end
			input:Refresh()
		elseif map or (query == "" and not town) then
			Browse()
			input:Refresh()
		else
			Light()
			scratch.FillTimed()
		end
	end
end

-- ShyFarm turned off or on: its section comes or goes, and a list of its own goes back to the zone's quests.
local function Farmed(a)
	if a and a.suffix ~= "Farm" then return end
	if not side then return end
	BuildSide()
	if farmSide and not Shy.addons.Farm then
		Browse()
		input:Refresh()
	end
	Light()
end
Shy:On("SHY_SLEPT", Farmed)
Shy:On("SHY_JOINED", function() Farmed() end)
