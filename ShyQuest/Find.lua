-- The finder window (/shy quest find [name]).
-- The left pane picks what to list ("categories"): a zone's quests under the goals worth doing anywhere (Must.lua),
-- your friends (from ShyMaps), farms (from ShyFarm), or the nearest of a town service. A service's star keeps it on
-- the map.
-- The right pane is the list, headed by your route's stops (Plan.lua). The search box finds places, creatures,
-- objects and items by name, and quests by any of their text (Seek.lua). A number is a quest ID. On the farm
-- categories it only finds what you could farm.
-- A click opens the details window (Detail.lua), or starts farming on the farm categories. A right-click opens a menu.
--
-- This file is close to Lua's limit of 200 locals: new helpers go in `scratch`, new state in `said`.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Tips
local UI = Shy.UI
local C = UI.colors

local F = {}
ns.Find = F

local WIDTH, HEIGHT, PAD = 660, 620, 14   -- tall enough that the left pane doesn't scroll
local HEADER = UI.HEAD.window.line + UI.LINE   -- the window header, with its line
local ROW, SHOWN = 36, 40    -- row height; most rows listed for a search or a service
local HEAD, ZONE = 24, 30    -- heights of a heading and of the zone picker, in the list
local SIDE = 196             -- the left pane's width
local SIDE_ROW, SIDE_HEAD = 24, 22   -- heights of a category row and of a section heading
local TILE = 20              -- a category's icon
local GLYPH_IN = 3           -- space between a glyph and its tile's edge
local STAR = 14              -- a service's star
local SEARCH = 30            -- height of the search box's row
local MARK = 18              -- a row's mark
local RAIL = 17              -- center of the marks and carets, from a row's left
local NAMES = 34             -- where names begin, from a row's left
local EACH = 14              -- most results per kind when searching
local SPREAD = 4             -- a service creature in more places than this gets a row per place (spirit healers)
local STOP = 34              -- height of a route stop's row
-- ICON: an item in a result's row. SIGN: a glyph there. The rest: a favorite farm's row, its icon and its graph.
local FAV = { ICON = 22, ROW = 64, BIG = 36, GRAPH_W = 132, GRAPH_H = 42, SIGN = 16 }
local KINDS = { "quests", "npcs", "objects", "items" }
-- Each service's Shy.Hover glyph.
local SIGNS = {
	inn = "inn", flight = "fly", repair = "repair", mail = "mail", bank = "bank", auction = "auction", stable = "stable",
	trainer = "book", food = "food", reagents = "reagents", poisons = "poisons", ammo = "ammo", bags = "bag",
	trade = "trade", spirit = "spirit", stone = "stone", profession = "profession", trainers = "trainers", battle = "kill",
}
local WORD = { quests = "Quest", npcs = "Creature", objects = "Object", items = "Item" }

-- Searchable places: continents, zones, cities, dungeon and raid entrances, flight points. Read once.
-- whole: a whole map, which is opened rather than pinned.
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
-- "way": ShyWay was switched on or off, and the flight points come from it.
Shy:On("SHY_TERRAIN", function(why) if why == "way" then places = nil end end)

local box, input, scroll, empty, zoneButton
local side, rule             -- the left pane, and the line between the panes
local wide = WIDTH - SIDE - PAD   -- width of the right pane (its rows are wide - PAD * 2). Lay changes it
local cats = {}              -- the left pane's rows, in order
local chosen = "quests"      -- the highlighted category's key, or nil during a search
local rows, heads = {}, {}   -- pools of the list's rows and headings
local results = {}           -- the list: results, and { head } / { fold } / { zone } entries
local open, heading = false, nil
local query = ""             -- the search box's text
local town                   -- the service being listed: { key }
local browsed, picked        -- the zone listed while not searching. picked: chosen by you, so don't follow your zone
local shownSig               -- ListSig when the zone's rows were made
local folded = { missed = true, done = true }   -- collapsed headings
-- Your route's heading and stops, above the list. routeShut: only the heading shows (set while you search).
local routeHead, stopRows, routeShut = nil, {}, false
-- What the rows were last drawn from (log, level, zone, position, row counts), so a route update that changes none
-- of it does nothing.
local said = { rows = 0, stops = 0, goals = 0 }

-- These skip the widget call when nothing changed. Always set such a region through them, or the kept value is wrong.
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

-- Reused buffers, and helpers that would otherwise each cost a file-level local.
local scratch = { ids = {}, named = {}, worded = {}, starts = {}, has = {}, words = {} }

-- Locations

-- The creature or object behind an item's source. nil for the other faction's vendors, and for a creature the game
-- showed doesn't drop the item.
function F.Source(source, item)
	if source.kind == "n" and D.Dropless(source.id, item) then return nil end
	local thing = D.Thing(source.kind, source.id)
	if thing and source.kind == "v" and not L.Friendly(thing) then return nil end
	return thing
end

-- Adds a record's outdoor places to `out` as { map, x, y } points.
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
		local thing = F.Source(source, id)
		if thing then Points(thing.places, out) end
	end
	return out
end

-- The open objectives of a quest in your log, or its turn-in when finished. Otherwise its giver.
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

-- Returns the nearest point and its yards. yards is nil when none can be measured (another continent).
local function Nearest(points)
	local best, least
	for _, point in ipairs(points) do
		local yards = W.Distance(point.map, point.x, point.y)
		if not best or (yards and (not least or yards < least)) then best, least = point, yards or least end
	end
	return best, least
end

-- Results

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

-- Returns a quest row's second line, and sets the result's state, mark and quiet. In a zone's list (result.browse)
-- the heading already gives the state, so the line has the giver, the progress or what's missing instead.
local function QuestDetail(result, quest)
	local Why = ns.Why
	local level = quest.level > 0 and (" " .. quest.level) or ""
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

-- The glyph for a result without a mark or icon. nil for a quest, an item or a friend.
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

-- ", levels 30-45", or "" where the game gives none (a city).
local function ZoneLevels(map)
	local low, high = C_Map.GetMapLevels(map)
	if type(low) ~= "number" or type(high) ~= "number" or high <= 0 then return "" end
	return low == high and (", level " .. low) or (", levels " .. low .. "-" .. high)
end

-- The nearest outdoor place in `list`, without making a table per point. Takes and returns the best so far (map, x,
-- y, yards) and the number of points seen, so calls can be chained over several lists.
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

-- Returns the result's nearest point, its yards, and how many places it has.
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
				local thing = F.Source(sources[i], id)
				if thing then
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

-- Every point of a result, for the map. Made on the first call and kept in result.points.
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

-- A result is { kind, name, ids } until its row is first shown. Made then fills in the rest: detail (the second line),
-- mark, nearest and yards, and exact (few enough places to pin each). Finish adds `why`, the text a search matched.
-- Set result.finished to nil to have it made again.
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
		local first, from
		for _, source in ipairs(D.Item(id).sources) do
			first, from = source, F.Source(source, id)
			if from then break end
		end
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
	-- A service shows its zone's levels, so you can tell when the nearest one is in a zone too high for you.
	local zone = result.town and nearest and W.MapName(nearest.map)
	if zone then
		result.detail = result.detail .. ", " .. zone .. ZoneLevels(nearest.map)
	elseif nearest and not yards then
		result.detail = result.detail .. ", " .. (W.MapName(nearest.map) or "far away")
	end
	result.base, result.told = result.detail, nil
end

-- Search results by kind and ID, reused by the next search until the log, your level or your zone changes.
local kept = { by = {}, n = 0, KEPT = 1024 }
local function Forget()
	for _, each in pairs(kept.by) do wipe(each) end
	kept.n = 0
end
if Shy.Memory then Shy.Memory.Cache("quest finder: results kept", Forget, function() return kept.n end) end
local function Fresh()
	local level = L.Level()
	if kept.version ~= L.version or kept.stamp ~= L.stamp or kept.level ~= level or kept.map ~= W.map
		or kept.drops ~= D.dropsVersion then
		Forget()
		kept.version, kept.stamp, kept.level, kept.map = L.version, L.stamp, level, W.map
		kept.drops = D.dropsVersion
	end
end
-- The kept result without its last search's match, or nil.
local function Kept(kind, id)
	local each = kept.by[kind]
	local result = each and each[id]
	if not result then return nil end
	result.found, result.why = nil, nil
	-- You moved since. Usually only the distance changes. A line that also names the zone is made again.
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

-- The result for a quest Seek.lua found, with the text that matched (none when it was the name).
local function Found(id, field)
	local Seek = ns.Seek
	if field == nil then field = Seek.Field(id) end
	local result = Kept("quests", id) or Keep({ kind = "quests", name = D.Name("quests", id), ids = { id } }, id)
	result.found, result.why = field or true, Seek.Why(id, field)
	return result
end

-- Adds results whose name matches to `into`, up to EACH. begins: false skips names that begin with the text, which an
-- earlier call with "\n" in front of the needle found. Creatures and objects that share a name are one result, quests
-- and items one per ID that passes `ok(id)`.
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

-- The search box's results: everything with `text` in its name, up to EACH per kind, names that begin with it first.
-- Quests whose other text matches (Seek.lua) come last, under QUEST TEXT. A search with filters lists only quests.
--   quick: don't wait for Seek's index. While it's being built, returns the names alone, and true as second result.
--   found, count: the results of a Seek search that's already done.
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
	-- Tabs and line breaks separate the names in the data.
	if #text < 2 or text:find("[\t\n]") then return list end
	-- Seek's quests: those with every word in the name, and the rest. All are counted, EACH of both get a row.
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
	-- Leave room for the QUEST TEXT rows and their heading.
	local cap = SHOWN - (#worded > 0 and #worded + 1 or 0)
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
			-- Seek matches from the start of a word. This adds quests with the text inside a word of their name.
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

-- For other addons: your route's stops that match, then F.Search's results, as { group, kind, name, detail, map, x, y,
-- yards, id }. x and y are 0 to 1. Results with no place on a map are left out.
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

-- Where an item comes from, nearest first: { kind = "npc" | "object" | "vendor", id, name, chance, level, map, x, y,
-- yards } each. x and y are 0 to 1. No map when its place isn't known. nil for an unknown item.
local SOURCE_KIND = { n = "npc", o = "object", v = "vendor" }
function F.Sources(id)
	local item = D.Item(id)
	if not item then return nil end
	local out = {}
	for _, source in ipairs(item.sources) do
		local thing = SOURCE_KIND[source.kind] and F.Source(source, id)
		if thing then
			local bm, bx, by, yards = scratch.NearestInPlaces(thing.places)
			out[#out + 1] = { kind = SOURCE_KIND[source.kind], id = source.id, name = thing.name, chance = source.chance,
				level = source.kind == "n" and D.LevelText(thing) or nil, map = bm,
				x = bm and bx / 10000, y = bm and by / 10000, yards = yards }
		end
	end
	table.sort(out, scratch.SortSources)
	return out
end

-- The nearest service of a kind D.Town knows ("auction", "repair", "inn"): { name, map, x, y, yards }, or nil.
-- yards is nil when it's on another continent.
function F.Nearest(kind)
	local first = F.Town(kind)[1]
	local at = first and first.nearest
	if not at then return nil end
	return { name = first.name, map = at.map, x = at.x / 10000, y = at.y / 10000, yards = first.yards }
end

-- Friendly services of `kind`, trainers with `title`, or trainers of `profession`, nearest first. `word` replaces
-- "Creature" in their rows. One with more than SPREAD places gets a row for each.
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

-- The zone list: Must.lua's goals under MUST DO and LATER, the zone picker, then the zone's quests in these groups:
-- { Why.Zone key, heading, can be collapsed }.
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

-- The zone list as a string: the same string means the same list.
local function ListSig(map)
	return (ns.Why and ns.Why.Zone(map).sig or "") .. "/" .. (ns.Must and ns.Must.Sig() or "")
end

function F.Zone(map)
	-- There's no map on the tram between cities.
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

-- Friends online, from ShyMaps. Those with an exact position (`placed`) come first. The others only have a zone, and
-- ShyMaps puts them at its center.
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

-- The spawn lists the map shades. nil means it should use the result's points.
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
			local thing = F.Source(source, item.id)
			if thing then lists[#lists + 1] = D.Ground(thing) end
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

-- A result as a route stop for ns.Plan.Add, at its nearest place. nil, with a chat line, when it has none.
local function Place(result)
	Finish(result)
	local nearest = result.nearest
	if not nearest then
		T:Print(("|cffffffff%s|r is in a dungeon or isn't on any map."):format(result.name))
		return nil
	end
	return { map = nearest.map, x = nearest.x, y = nearest.y, title = result.name, where = result.detail, mark = result.mark, from = "find" }
end

-- Puts a result on your route, as the next stop or before stop number `at`.
local function Add(result, at)
	local place = Place(result)
	if not place then return end
	routeShut = false
	ns.Plan.Add(place, at)
end

-- A result's right-click menu. ns.SAY has the labels all ShyQuest menus share.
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
		local farm = Shy.addons.Farm
		if result.kind == "items" and farm and farm.FarmMenu then farm:FarmMenu(root, result.ids[1]) end
	end, { row = owner })
end

-- Opens the details window for a row. ACT is what its map and route buttons call.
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

-- For a quest from a text search: adds its rewards and description to the hover, scrolled to the first match.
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
	if result.kind == "quests" and not L.Has(id) then
		local content = ns.Why.Content(id)
		if result.found then Told(content, id) end
		Shy.Hover.Show(row, content)
		return
	end
	local lines = Tips.Lines()
	if result.kind == "quests" then
		Tips.Quest(lines, id, true)
	else
		Tips.Double(lines, result.name, W.Yards(result.yards), C.text, C.hot)
		Tips.Line(lines, result.detail, C.dim)
		if result.kind == "friends" then
			-- `says`: why ShyMaps has no exact position for them.
			if not result.placed and result.says then Tips.Line(lines, result.says, C.dim, true) end
		elseif result.kind == "items" then
			local left = 6
			for _, source in ipairs(D.Item(id).sources) do
				local thing = left > 0 and F.Source(source, id)
				if thing then
					left = left - 1
					local how = source.kind == "v" and "Sold by " or source.kind == "o" and "In " or ""
					Tips.Double(lines, how .. thing.name, source.chance and (source.chance .. "%") or "", C.text, C.hot, true)
				end
			end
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
	Tips.Open(row, lines)
end

-- The window

local Fill
local Light   -- refreshes the left pane: highlight, stars and counts
local Lit     -- the same without the counts

-- Always set a result row's border through this, or row.edge goes stale.
local function Edge(row, color)
	if row.edge ~= color then
		row.edge = color
		UI.SetBorder(row, color)
	end
end

local FarmTip, FarmMenu, Pick   -- set further down, with the farm categories

-- goal: how many to farm, or nil.
local function FarmIt(result, goal)
	return Pick({ farm = { kind = "item", id = result.ids[1] } }, nil, goal)
end

-- Favorites (from ShyFarm) use taller rows with a graph of your sessions. A click farms the item again,
-- to the same goal as last time.
local favRows = {}

local function FavTip(row)
	local farm, entry = Shy.addons.Farm, row.entry
	if not (farm and entry) then return end
	UI.Tip(row, entry.name, nil, { sections = { { title = "Your farming", rows = farm:StatRows(entry.item) } },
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

-- Handlers shared by all result rows. A row's buttons are only made the first time it's hovered.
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
-- Gamepad footer words for A (left click) and X (right click). false: the button does nothing here.
function scratch.RowA(_, row)
	if not row.result then return false end
	return row.result.farm and "Pick" or "Open"
end
function scratch.RowX(_, row) return row.result ~= nil and "Menu" end
function scratch.RowMouseUp(self, button)
	if self.result and self.result.farm then
		if button == "RightButton" then FarmMenu(self, self.result) else Pick(self.result) end
		return
	end
	if button == "RightButton" then Route(self, self.result) else Open(self.result) end
end

-- What a row shows at its left is one of: a quest mark, an item slot, a glyph ("sign") or a friend's dot. All but the
-- mark are made when first needed. Item slots are shared by all rows.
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
-- Hides the old kind when it changes. The caller shows the new one.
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
	-- Flat: without the ring that marks have on the map.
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

local PaintFarm   -- set further down, with the farm categories

-- The distance, or "Stop 2" when it's already on your route.
local function Far(row, result)
	local nearest = result.nearest
	local routed = nearest and ns.Plan.Has(nearest.map, nearest.x, nearest.y)
	Say(row.far, routed and ("Stop " .. routed) or result.quiet and "" or W.Yards(result.yards))
	InkOnce(row.far, routed and C.good or C.hot)
end

local function PaintRow(row, result)
	if result.farm and PaintFarm then return PaintFarm(row, result) end
	Finish(result)
	-- Nothing changed: refresh only the border and the distance. An item whose icon wasn't loaded yet
	-- (row.pictured is nil) is drawn again.
	local width = row:GetWidth()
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
	if row.sized ~= width then
		row.sized = width
		row.name:SetWidth(width - 106)
		row.detail:SetWidth(width - 56)
	end
	row.result = result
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
		-- For a quest in your log, `sub` is the kind of its next objective, as on the map.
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
		-- A quest you can't take now gets a gray mark.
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

-- Must.lua's goals. Current ones get a tall gold row with the next quest and a track of the steps. Later ones get one
-- line, starting with the level they open at.
local GOAL = {
	ROW = 58, GAP = 4,                    -- row height, and the space below it
	SIGN = 18, SMALL = 13,                -- the glyph, here and in a later goal's line
	BAR = 2, WASH = 0.11, LIT = 0.2,      -- the bar at the left; the background's opacity, normal and highlighted
	PIP = 6, NOW = 9, STEP = 13, LINK = 1, MOST = 10,   -- the track: dot, current dot, spacing, line, most dots
	TRACK_W = 64, TRACK_H = 3,            -- the bar shown instead when there are more than MOST steps
	NEXT = 32,                            -- the quest's name, from NAMES (it follows the word "Next")
	LATER = 22,                           -- height of a later goal's line
}
local goalRows, laterRows = {}, {}

-- Who gives a goal's next quest, what it still needs, or your progress on it.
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

-- The next quest's hover, titled with the goal. words: the note for a goal with only one step.
local function GoalTip(row, words)
	local goal, id = row.goal, row.goal.id
	local content = not L.Has(id) and ns.Why and ns.Why.Content(id)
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
	UI.PadMouse(row, "Open", "Menu")
end

-- Whether you're following the goal's chain (Chain.lua).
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
	local followed, where = Followed(goal), Where(goal)
	row.where:SetText(followed and ("Following now  \194\183  " .. where) or where)
	UI.Ink(row.where, followed and C.alert or C.dim)
	Far(row, result)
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

local function Minutes(seconds)
	if not seconds then return "" end
	if seconds < 60 then return "<1 min" end
	return ("%d min"):format(math.floor(seconds / 60 + 0.5))
end

-- The route's heading. Clicking it collapses or opens the stops.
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

local function StopTip(row)
	local stop, leg = row.stop, row.leg
	local lines = Tips.Lines()
	Tips.Double(lines, stop.title, Minutes(leg and leg.seconds), C.text, C.hot)
	Tips.Line(lines, stop.where, C.dim)
	for _, ride in ipairs(leg and leg.rides or {}) do Tips.Line(lines, ride, C.text) end
	Tips.Open(row, lines)
end

-- A stop's right-click menu. Clearing the route asks for a second click because it can't be undone.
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
-- Moves the gamepad cursor with the stop, to the row it's in now.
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

-- One stop of the route. Dragging the row moves the stop.
local function StopRow(i)
	local row = stopRows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, scroll.content)
	row:SetSize(wide - PAD * 2 - 14, STOP - 2)
	UI.Skin(row, C.row, C.rowEdge)
	row.mark = ns.CreateMark(row, MARK)
	row.mark:SetPoint("CENTER", row, "LEFT", RAIL, 0)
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
	-- A gamepad can't drag, so LB and RB move the stop up and down.
	UI.PadMouse(row, "Show", "Menu")
	UI.PadAction(row, "LB", { pair = "Move", text = scratch.StopUp, run = scratch.StopMoveUp })
	UI.PadAction(row, "RB", { pair = "Move", text = scratch.StopDown, run = scratch.StopMoveDown })
	stopRows[i] = row
	return row
end

-- leg: from Plan.Legs, the way from the stop before (from you, for the first).
local function StopTimes(row, stop, leg)
	local rides = leg and #leg.rides > 0 and ("  \194\183  " .. table.concat(leg.rides, ", ")) or ""
	Say(row.detail, stop.where .. rides)
	Say(row.far, Minutes(leg and leg.seconds))
end

-- Updates the route's times without laying out the rows again.
local function RouteTimes()
	local stops = ns.Plan.List()
	if said.stops == 0 or #stops ~= said.stops then return end
	local legs, total = ns.Plan.Legs()
	Say(routeHead.count, ("%d %s%s"):format(#stops, #stops == 1 and "stop" or "stops", total and ("  \194\183  " .. Minutes(total)) or ""))
	if routeShut then return end
	for i, stop in ipairs(stops) do StopTimes(stopRows[i], stop, legs[i]) end
end

-- Lays out the route's heading and stops from `y` down. Returns the y below them.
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

-- Draws `results`. Returns true when every entry is drawn.
--   from: a debugprofilestop() time. Fill then draws the first VIEWPORT entries and stops once PAINT_MS has passed
--   since `from`, returning false. It keeps its place in said.fill.
--   resume: go on from there. Such a turn stops after RESUME_MS, or after making COLD_ROWS new row frames.
scratch.PAINT_MS, scratch.RESUME_MS, scratch.VIEWPORT, scratch.COLD_ROWS = 2.0, 1.2, 15, 4
local farmSide = false     -- a farm category is showing (see below)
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
			-- Only Fill places and shows these rows, so row.at and said.rows can be trusted.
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
				said.rows, said.goals = used, goalsUsed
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
	said.rows, said.goals = used, goalsUsed
	for i = headsUsed + 1, #heads do heads[i]:Hide() end
	for i = favUsed + 1, #favRows do favRows[i]:Hide() end
	for i = goalsUsed + 1, #goalRows do goalRows[i]:Hide() end
	for i = laterUsed + 1, #laterRows do laterRows[i]:Hide() end
	scroll.content:SetHeight(math.max(1, y))
	scroll:Update()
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

-- The farm side: the two categories under Farm (needs ShyFarm). They list the best farms or your favorites, and the
-- search box only finds what you could farm (Farmable.lua). A click starts farming, or, when T:FindFarm opened the
-- window as a picker, passes the pick on and closes it. result.farm is { kind = "creature" | "item" | "any", id,
-- best, rank }, or an entry of Farmable.Search. best: ShyFarm's ranking entry.
local picker              -- T:FindFarm's opts, or nil
local SEP = "  \194\183  "

-- per: how many drop per kill, on average.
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

-- What ShyFarm's running session farms: the creature's ID and the item's ID.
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

-- Finish for a farm result. Its places: the camp of a best farm, a creature's spawns, or for an item those of the
-- creatures and nodes you could farm it from.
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

-- The row's right side: what it's worth, and under that per what and how far.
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
	-- Leave room for the numbers. row.sized = nil makes PaintRow set the default widths again.
	local width = row:GetWidth() - NAMES
	row.sized = nil
	row.name:SetWidth(math.max(40, width - row.far:GetStringWidth() - 20))
	row.detail:SetWidth(math.max(40, width - row.sub:GetStringWidth() - 20))
end

PaintFarm = function(row, result)
	FarmFinish(result)
	row.result = result
	Edge(row, Is(result) and C.hot or C.rowEdge)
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
		-- "Record everything" and the best farm are gold.
		Shy.Hover.Glyph(row.sign, glyph, FAV.SIGN)
		UI.Tint(row.sign, (f.rank == 1 or f.kind == "any") and C.alert or C.text, (f.rank == 1 or f.kind == "any") and 1 or 0.85)
		if not wasSign then row.sign:Show() end
		InkOnce(row.name, C.text)
	end
	FarmRight(row, result)
end

-- Starts farming a result, or passes it to the picker. item: only this drop of a creature. goal: how many.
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
		Tips.Open(row, lines)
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
	Tips.Open(row, lines)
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

-- Searching quests runs over several frames (Seek.Start, Seek.Go). The old rows stay until the new results are
-- complete. One frame does up to three things: search, make the results into a list (F.Search), and draw it (Show).
-- When a step took too long, the next one waits for the next frame. Typing more cancels the running search.
local TURNS = {
	TURN = 1,      -- ms of searching a frame
	LAND = 0.2,    -- ms of searching after which the list is made in the next frame
	SHOW = 0.8,    -- ms after which it's drawn in the next frame
	SAY = 0.2,     -- seconds before the list says it's searching
}
-- typed: the running search, or nil. since: when it started. said: the list shows SEARCHING. ids, n: Seek's answer,
-- not yet a list. list: the finished list, not yet drawn.
local searching = {}
local searchDriver

-- Cancels the running search and any unfinished Fill.
local function Halt()
	said.fill = nil
	said.query = nil
	if not searching.typed then return end
	searching.typed, searching.ids, searching.list = nil, nil, nil
	if ns.Seek then ns.Seek.Stop() end
end

-- The best farms for you, from ShyFarm, and "working" while it's still ranking them (it takes a few frames).
-- The order is kept while the list is open, so rows don't jump when the ranking is updated.
local BEST = {}   -- order: { [npc] = place }, or nil to take the next ranking's order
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

-- Sets `results` and `heading` for the farm side without a search.
local function FarmList()
	if chosen == "favorites" then
		results = F.Favorites()
		heading = NO_FAVORITES
		return
	end
	local state, farms
	farms, state = F.BestFarms()
	heading = state == "working" and "Finding the best farms for you..." or "Nothing to farm at your level yet."
	-- "Record everything" can't be picked for another window.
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

-- Notes what the list was just made from.
local function Stated()
	said.version, said.stamp, said.level, said.map = L.version, L.stamp, L.Level(), W.map
end

-- Shows a farm category: "best" or "favorites". Picking "best" again ranks the farms again.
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

-- Updates every distance in the list after you moved.
function scratch.Moved()
	said.north, said.west = W.north, W.west
	RouteTimes()
	for i = 1, said.rows do
		local row = rows[i]
		local result = row.result
		if result then
			result.nearest, result.yards = scratch.Locate(result)
			if result.farm then FarmRight(row, result) else Far(row, result) end
		end
	end
	for i = 1, said.goals do
		local row = goalRows[i]
		local result = row.result
		result.nearest, result.yards = scratch.Locate(result)
		Far(row, result)
	end
end

function scratch.FillTimed()
	if not Fill(debugprofilestop()) and searchDriver then searchDriver:Wake() end
end

-- Lists the quests of the zone you picked, or of the one you're in. When the list is already showing and nothing
-- changed, only updates the distances.
local function Browse()
	local target = (picked and browsed) or W.map
	local foldMask = scratch.FoldMask()
	local planCount = ns.Plan and #ns.Plan.List() or 0
	if target and not farmSide and not town and query == "" and not said.fill and not searching.typed
		and said.browseMap == target and said.browseSig == ListSig(target)
		and said.browseFold == foldMask and said.browsePlan == planCount
		and said.version == L.version and said.stamp == L.stamp and said.level == L.Level() and said.map == W.map then
		browsed = target
		if W.north ~= said.north or W.west ~= said.west then scratch.Moved() end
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

-- Whether F.Search would run a Seek search for `typed`, and its index is ready.
local function Seeks(typed)
	local Seek = ns.Seek
	if not (Seek and Seek.Ready()) then return false end
	local text = typed:lower()
	if tonumber(text:match("^#?(%d+)$") or "") then return false end
	return Seek.Asks(typed) or (#text >= 2 and not text:find("[\t\n]"))
end

-- The text shown when a search's list is empty.
local function Heading(waits)
	return waits and "Searching quests..."
		or (#strtrim(query) >= 2 or tonumber(strtrim(query):match("^#?(%d+)$") or "")) and "No matches." or nil
end

-- Draws a search's finished list. From here on this name hides the Show(result) above.
local function Show(list, from)
	said.query = searching.typed
	Stated()
	searching.typed, searching.ids, searching.list = nil, nil, nil
	results = list
	heading = Heading(false)
	Lit()
	return Fill(from or debugprofilestop())
end

-- Makes Seek's answer into a list and draws it, or keeps the list for the next frame when this one (begun at `from`)
-- has run too long. Returns true when it's completely drawn.
local function Land(ids, n, from)
	local list = F.Search(query, true, ids, n)
	if debugprofilestop() - from <= TURNS.SHOW then
		return Show(list, from)
	end
	searching.ids, searching.list = nil, list
	return false
end

local Look
-- searchDriver's turn: one step of an unfinished Fill or search. Returns false when there's nothing left to do.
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
		-- The index was dropped. Look searches again when it's back.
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
	if n == nil then Seek.Start(typed) end   -- another Seek.Find canceled it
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
-- Lists what `text` finds. "" goes back to the zone's quests.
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
		Lit()
		Fill()
		return
	end
	-- Starting a search collapses the route, to make room for the results.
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
	-- The index isn't ready: search again when it is.
	if waits then ns.Seek.Warm(Relook) end
	heading = Heading(waits)
	Lit()
	scratch.FillTimed()
end

function Relook()
	if open and not farmSide and not town and strtrim(query) ~= "" then Look(query) end
end

-- Lists a service, or your friends for the key "friends". nothing: the text for an empty list. The rest are F.Town's.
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

-- Their keys begin with "p:" and "t:", which Lit looks for.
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

-- The left pane. A service's key is its D.Town kind, except for trainers, which are found by `title`.
--   word: what a result is called in its row. menu: opens this instead of a list. nothing: the text for an empty list.
--   when: the section only shows while this is true.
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
			help = "Items you've starred, with how each one went and a graph of your sessions. Click one to farm it again.",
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

-- Plural names of the services that can stay on the map.
local KEPT = { inn = "Innkeepers", flight = "Flight masters", repair = "Repair vendors", mail = "Mailboxes", bank = "Bankers",
	auction = "Auctioneers", stable = "Stable masters", trainer = "Trainers for your class", profession = "Profession trainers",
	battle = "Battlemasters", spirit = "Spirit healers", stone = "Meeting stones", food = "Food and drink", reagents = "Reagent vendors",
	poisons = "Poison vendors", ammo = "Ammunition vendors", trade = "Trade goods" }
ns.KEPT = KEPT   -- for the map's menu (LogRows.lua)

-- Whether the map can show a service all the time (Pins.lua).
local function CanKeep(key)
	for _, kind in ipairs(ns.SERVICES or {}) do
		if kind == key then return true end
	end
	return false
end

-- The zone picker's menu. The numbers are the quests you could take there now.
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

-- A row of the left pane, from a SECTIONS spec.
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
			Nearby(spec.key, spec.key, spec.title and spec.title() or nil, spec.word, spec.nothing or NONE)
		end
	end)
	if spec.help then UI.Help(row, spec.label, spec.help, { side = "CURSOR" }) end
	cats[#cats + 1] = row
	return row
end

-- Lays out the left pane. Called again when a section should appear or go (ShyFarm switched on or off).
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

-- star.kept is what was last drawn, not the setting. nil forces a redraw.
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

-- The left pane's row for a category's key.
function F.Category(key)
	for _, row in ipairs(cats) do
		if row.key == key then return row end
	end
end

-- Lays out the window for its body's new size. Only the right pane gets wider.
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
	-- The gamepad cursor starts on the first result.
	UI.PadFirst(box, function()
		for _, row in ipairs(rows) do
			if row:IsVisible() and row.result then return row end
		end
	end)
	-- The quest card highlights its finder button while the window is open.
	box:HookScript("OnShow", function()
		Shy:Fire("SHYQUEST_FINDER", true)
	end)
	box:HookScript("OnHide", function()
		picker = nil
		Halt()
		Shy:Fire("SHYQUEST_FINDER", false)
	end)

	local listW = WIDTH - PAD * 3 - SIDE
	local listX = PAD + SIDE + PAD
	local body = UI.Body(box)

	-- The left pane
	side = UI.ScrollArea(body, SIDE, HEIGHT - HEADER - PAD - 8)
	side:SetPoint("TOPLEFT", PAD, -HEADER - 8)
	rule = box:CreateTexture(nil, "ARTWORK")
	rule:SetWidth(1)
	rule:SetPoint("TOPLEFT", side, "TOPRIGHT", PAD / 2, 0)
	UI.Paint(rule, C.border)
	BuildSide()

	-- The right pane
	input = UI.Input(body, nil, function() return query end, function(text) Look(text) end,
		{ width = listW, live = true, maxLetters = 80,
		placeholder = function() return farmSide and "Search for an item or creature to farm" or "Quest, reward, creature, item or place" end })
	input:SetPoint("TOPLEFT", listX, -HEADER - 10)
	input.box:HookScript("OnEnter", function(self)
		if farmSide or not ns.Seek then return end
		UI.Tip(self, "Find quests by their words", nil, { sections = { { rows = ns.Seek.HELP } } })
	end)
	input.box:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- Seek's index is only needed for searching, so building it starts here.
	input.box:HookScript("OnEditFocusGained", function()
		if not farmSide and ns.Seek then ns.Seek.Warm() end
	end)
	input:Refresh()
	scroll = UI.ScrollArea(body, listW, HEIGHT - HEADER - 10 - SEARCH - 10 - PAD)
	scroll:SetPoint("TOPLEFT", listX, -HEADER - 10 - SEARCH - 10)
	for i = 1, 8 do scratch.slotPool[i] = scratch.NewSlot() end
	-- The zone picker. Fill places it in the list.
	zoneButton = UI.MenuButton(scroll.content, { write = ZoneMenu, width = listW - 14, height = ZONE - 6,
		font = UI.NameFont(UI.TYPE.label), caretY = 1, inset = NAMES, menu = { fit = true } })
	zoneButton:Hide()
	empty = UI.Text(body, "", UI.TYPE.label, false, C.dim)
	empty:SetPoint("TOP", scroll, "TOP", 0, -40)
	empty:SetWidth(listW - 40)
	empty:SetJustifyH("CENTER")
	Lay(box, WIDTH, HEIGHT)
	searchDriver = Shy.Driver(box, "frame: quest finder search", SearchTurn)

	-- Redraws the rows, so the one shown in the details window is highlighted.
	F.Picked = function()
		said.browseMap = nil
		if open then Fill() end
	end
	Shy:On("SHY_QUEST_CHAIN", F.Picked)
	-- The stars, when a service was switched on or off from the map's menu.
	Shy:On("SHY_TOWN_SERVICES", function() Lit() end)

	Shy:On("SHY_FARM", function()
		if not open then return end
		if farmSide then
			if strtrim(query) == "" then FarmList() end
			Fill()
		end
		Light()
	end)

	ns.Plan.Watch(function()
		said.browseMap = nil
		if open then Fill() end
	end)
	-- This runs several times a second, so it only touches rows when the log, your level, your zone or your position
	-- changed.
	ns.OnRoute(function()
		if not open then return end
		if said.version ~= L.version or said.stamp ~= L.stamp or said.level ~= L.Level() or said.map ~= W.map then
			Stated()
			Light()
			local browsing = query == "" and not town
			if browsing and ns.Why then
				local map = picked and browsed or W.map
				if map ~= browsed or (map and ListSig(map) ~= shownSig) then
					Browse()
					return
				end
			end
			-- ListSig doesn't include quest progress, so refresh the quests in your log. A search has no such string:
			-- refresh all of its quests.
			for i = 1, said.rows do
				local row = rows[i]
				local result = row.result
				if result and result.kind == "quests" and (not browsing or result.state == "log") then
					result.finished = nil
					PaintRow(row, result)
				end
			end
			for i = 1, said.goals do
				local row = goalRows[i]
				if row.goal.state == "log" then
					row.result.finished = nil
					PaintGoal(row, row)
				end
			end
		end
		if W.north ~= said.north or W.west ~= said.west then scratch.Moved() end
	end)
	local friends = CreateFrame("Frame")
	for _, event in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE" }) do
		friends:RegisterEvent(event)
	end
	friends:SetScript("OnEvent", function()
		if open then Light() end
	end)
end

-- nil until first opened.
function F.Window()
	return box
end

-- Opens the window on a map's quests. With no map it shows your zone's and follows you.
function F.Browse(map)
	if not box then Create() end
	browsed, picked = map, map ~= nil
	open = true
	Shy.HUD.Update(box)
	Browse()
	input:Refresh()
end

-- T:FindFarm: opens the window on the farm side. opts.list = "favorites" shows those, else the best farms.
-- opts.pick(kind, id) gets the pick instead of farming it. opts.close: close the window after a pick anyway.
function F.Farm(opts)
	if not box then Create() end
	open = true
	Shy.HUD.Update(box)
	picker = opts
	FarmSide(opts and opts.list == "favorites" and "favorites" or "best")
	input.box:SetFocus()
end

-- show: nil toggles. text: search for this. map: list this zone's quests.
function F.Toggle(show, text, map)
	local wasOpen = open
	if not box then Create() end
	if show == nil then show = not open end
	open = show and true or false
	if open ~= wasOpen or box:IsShown() ~= open then Shy.HUD.Update(box) end
	if open then
		if map then browsed, picked = map, true end
		if text and text ~= "" then
			-- Search everything, even if the window was left on the farm side.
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

-- ShyFarm was switched on or off.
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
