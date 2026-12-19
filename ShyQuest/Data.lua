-- Reads the generated records in Data/*.lua. Each record is one string, parsed on first use:
--
--   quest   name ^ level ^ minLevel ^ maxLevel ^ side ^ classes ^ starts ^ ends
--           ^ zone ^ flags ^ preSingle ^ preGroup ^ exclusive ^ next ^ parent
--           ^ skill ^ minRep ^ maxRep ^ breadcrumbFor ^ goals ^ untilDone
--           ^ disabledBy ^ spec ^ trigger ^ breadcrumbs ^ xp ^ opens ^ needs ^ spell
--   npc     name ^ minLevel ^ maxLevel ^ rank ^ side ^ places ^ title ^ gives ^ takes ^ ground ^ path
--   object  name ^ places ^ gives ^ takes ^ ground ^ among
--   item    name ^ sources ^ more ^ begins ^ trade ^ asks
--   dungeon (dungeonInfo, five-player only)   short ^ low ^ high ^ map ^ places
--   offer   money ^ items ^ choices ^ spell ^ says   (Data/Offers.lua: what a quest gives besides XP and
--           what it asks for, as the server describes the quest; D.Offer)
--   story   what its giver says, lines apart by "\n" (Data/Stories.lua, with the names of items only quests
--           give: ns.data.given; D.Story)
--
--   side     quest: "" anyone, "A", "H", or race IDs ("1/3/95"). NPC: factions it is friendly to ("A", "H", "AH").
--   starts   n<npc>, o<object>, i<item>          ends   n<npc>, o<object>
--   flags    r repeatable, h never offered (or not in the game yet), g raid, d dungeon, p PvP
--   goals    c<npc> kill, o<object> use, i<item> collect, k<npc>/<npc> kill any of,
--            s<item> an item the quest needs but doesn't count
--   sources  n<npc>:<percent> drops it, o<object> contains it, v<npc> sells it
--   places   <map>[@<dungeon>]:<xxxxyyyy...> ; ...   x and y in 0-9999 (hundredths of a percent of
--            the map). With @, the place is inside that dungeon and the points are its entrances;
--            "a" or "h" after the dungeon marks an entrance for one faction only. A thing with
--            many spawns lists only its cluster centers here.
--   ground   every spawn, in the places format, for things whose places are cluster centers (D.Ground)
--   path     where an NPC who walks goes, in the places format: each group one stretch of the way,
--            its points in the order walked (D.Path)
--   among    object: an NPC ID naming the creatures most of its spawns are near
--   preGroup all must be turned in first; a negative ID strictly, others unless a quest
--            exclusive with them was turned in instead
--   breadcrumbs  quests that only lead to this one        opens  quests this one unlocks
--   xp       the quest's XP at its own level, when known
--   needs    items, any one of which the giver waits to see in your bags before offering it
--   title    the NPC's subtitle ("Innkeeper")             gives, takes  quests it starts, ends
--   more     NPC IDs that also drop the item              begins  quests the item starts
--   trade    "t" for a trade good
--   asks     quests the item is for: counted, needed, or given to carry
--
-- Every NPC and object with a location and every item with a source has a record, so anything
-- can be searched by name (D.NameHit). Data/Town.lua lists town services (D.Town).
-- A position is always (map, x, y) with integer x and y from 0 to 9999.
--
-- The records of quests, NPCs, objects and items stand in long strings (ns.data.rows[kind]), a record a line
-- ("id^fields"), lowest ID first, a few dozen to a string: a file of strings loads far quicker than a table of them.
-- Only these read them:
--   D.Row(kind, id) -> text or nil     D.Has(kind, id) -> true or false (nothing made)
--   D.Each(kind[, needle[, pattern]])  every record, lowest ID first: for id, text in D.Each("npcs") do ... end. With
--       a needle, only the records that hold it (plain, or a pattern with `pattern` true), found a string at a time.
--       The needle can't hold or match a line break, and is never anchored.
--   D.EachAt(kind)                     the same walk, nothing made: id, the string the text stands in, its first byte
--       there and its last
--   D.Ids(kind) -> { id, ... }         every ID, lowest first (a new list)
--   D.Put(kind, id, text)              a record laid over the data's (false: none; nil: the data's again)

local ADDON, ns = ...

local D = {}
ns.Data = D

local data = ns.data
local cache = { quests = {}, npcs = {}, objects = {}, items = {}, starts = {}, offers = {}, facts = {} }

local NONE = {}
local rows = data.rows or NONE
local firsts = {}                                            -- [kind] = the first ID in each of its strings
local near = {}                                              -- [kind] = the string last found in
local laid = { quests = {}, npcs = {}, objects = {}, items = {} }   -- D.Put's

local function Firsts(kind)
	local list = firsts[kind]
	if not list then
		list = {}
		for i, chunk in ipairs(rows[kind] or NONE) do list[i] = tonumber(chunk:match("^\n(%d+)")) end
		firsts[kind] = list
	end
	return list
end

local floor, strByte, strFind = math.floor, string.byte, string.find
-- The string a record stands in, and where its text begins and ends there.
local function Find(kind, id)
	if type(id) ~= "number" then return nil end
	local list = firsts[kind] or Firsts(kind)
	local n = #list
	if n == 0 or id < list[1] then return nil end
	-- (Reads mostly come in ID order: the string last found, or the next, is tried first.)
	local lo = near[kind]
	if lo and list[lo] <= id and (lo == n or id < list[lo + 1]) then
	elseif lo and lo < n and list[lo + 1] <= id and (lo + 1 == n or id < list[lo + 2]) then
		lo = lo + 1
		near[kind] = lo
	else
		local hi = n
		lo = 1
		while lo < hi do
			local mid = floor((lo + hi + 1) / 2)
			if list[mid] <= id then lo = mid else hi = mid - 1 end
		end
		near[kind] = lo
	end
	local chunk = rows[kind][lo]
	local needle = "\n" .. id .. "^"
	local at = strFind(chunk, needle, 1, true)
	if not at then return nil end
	local from = at + #needle
	return chunk, from, strFind(chunk, "\n", from, true) - 1
end

function D.Row(kind, id)
	local over = laid[kind] and laid[kind][id]
	if over ~= nil then return over or nil end
	local chunk, from, to = Find(kind, id)
	return chunk and chunk:sub(from, to) or nil
end

-- Returns the string holding the record and its byte span without copying a substring.
function D.RowAt(kind, id)
	local over = laid[kind] and laid[kind][id]
	if over ~= nil then
		if not over then return nil end
		return over, 1, #over
	end
	return Find(kind, id)
end

function D.Has(kind, id)
	local over = laid[kind] and laid[kind][id]
	if over ~= nil then return over ~= false end
	return Find(kind, id) ~= nil
end

function D.Put(kind, id, text)
	laid[kind][id] = text
	cache[kind][id] = nil
	D.ForgetNames()
end

local function Laid(kind)
	local ids = {}
	for id, text in pairs(laid[kind] or NONE) do
		if text and not Find(kind, id) then ids[#ids + 1] = id end
	end
	table.sort(ids)
	return ids
end

function D.Ids(kind)
	local ids, over = {}, laid[kind] or NONE
	for _, chunk in ipairs(rows[kind] or NONE) do
		for id in chunk:gmatch("\n(%d+)%^") do ids[#ids + 1] = tonumber(id) end
	end
	if next(over) then
		local kept = {}
		for _, id in ipairs(ids) do
			if over[id] ~= false then kept[#kept + 1] = id end
		end
		ids = kept
		for _, id in ipairs(Laid(kind)) do ids[#ids + 1] = id end
		table.sort(ids)
	end
	return ids
end

-- The line holding byte `at`: where it begins.
local function LineStart(chunk, at)
	while chunk:byte(at - 1) ~= 10 do at = at - 1 end
	return at
end

-- The number written from byte a to b (digits only).
local function Digits(chunk, a, b)
	local n = 0
	for at = a, b do n = n * 10 + chunk:byte(at) - 48 end
	return n
end

local function Walk(kind, needle, pattern, at)
	local over, plain = laid[kind] or NONE, not pattern
	local function Holds(text) return not needle or text:find(needle, 1, plain) ~= nil end
	-- (Records laid over the data's come last.)
	local extra, e = {}, 0
	for id, text in pairs(over) do
		if text and Holds(text) then extra[#extra + 1] = id end
	end
	table.sort(extra)
	local function Extra()
		e = e + 1
		local id = extra[e]
		if id then
			local text = over[id]
			if at then return id, text, 1, #text end
			return id, text
		end
	end
	local list, c, pos = rows[kind] or NONE, 1, 1   -- pos: the line break before the next line to read
	return function()
		while true do
			local chunk = list[c]
			if not chunk then return Extra() end
			local start, caret, stop
			if needle then
				local at = chunk:find(needle, pos + 1, plain)
				if at then
					start = LineStart(chunk, at)
					caret = chunk:find("^", start, true)
					stop = chunk:find("\n", start, true)
					-- (Found in the ID before the text: looked for again in the text.)
					if at <= caret then
						at = chunk:find(needle, caret + 1, plain)
						if not at or at > stop then start = nil end
					end
				end
				if not at then
					c, pos = c + 1, 1
				elseif not start then
					pos = stop
				end
			elseif pos < #chunk then
				start = pos + 1
				caret = chunk:find("^", start, true)
				stop = chunk:find("\n", start, true)
			else
				c, pos = c + 1, 1
			end
			if start then
				pos = stop
				local id = Digits(chunk, start, caret - 1)
				if over[id] == nil then
					if at then return id, chunk, caret + 1, stop - 1 end
					return id, chunk:sub(caret + 1, stop - 1)
				end
			end
		end
	end
end

function D.Each(kind, needle, pattern) return Walk(kind, needle, pattern, false) end

-- Every record as D.Each walks them, nothing made: id, the string it stands in, and its first and last byte there.
function D.EachAt(kind) return Walk(kind, nil, nil, true) end

local function Fields(text)
	local out, n, from = {}, 0, 1
	while true do
		local stop = text:find("^", from, true)
		n = n + 1
		if not stop then
			out[n] = text:sub(from)
			return out
		end
		out[n] = text:sub(from, stop - 1)
		from = stop + 1
	end
end

local function Number(text)
	return text ~= nil and text ~= "" and tonumber(text) or nil
end

local function Numbers(text)
	if not text or text == "" then return nil end
	local out = {}
	for token in text:gmatch("[^,]+") do out[#out + 1] = tonumber(token) end
	return out
end

-- "185:50" -> { id = 185, value = 50 }
local function Pair(text)
	if not text or text == "" then return nil end
	local id, value = text:match("^(%-?%d+):(%-?%d+)$")
	return { id = tonumber(id), value = tonumber(value) }
end

-- "n234,o31" -> { { kind = "n", id = 234 }, ... }; a kill-any group keeps its ids.
local function Tokens(text)
	local out = {}
	if not text or text == "" then return out end
	for token in text:gmatch("[^,]+") do
		local kind, rest = token:sub(1, 1), token:sub(2)
		local entry = { kind = kind }
		if kind == "k" then
			entry.ids = {}
			for id in rest:gmatch("%d+") do entry.ids[#entry.ids + 1] = tonumber(id) end
			entry.id = entry.ids[1]
		else
			local id, chance = rest:match("^(%d+):?(%d*)$")
			entry.id, entry.chance = tonumber(id), tonumber(chance)
		end
		out[#out + 1] = entry
	end
	return out
end

-- Entrances marked for the other faction are skipped.
local OTHER_SIDE = { Alliance = 104, Horde = 97 }

-- A way into a dungeon that lies near a door ShyWay knows (the tram's) is that door: the data marks the
-- entrance by the sign on the map, some yards from where the way in is walked through.
local DOOR_REACH = 300   -- yards

local function DoorFor(map, x, y)
	local transit = Shy.Way.data.transit
	local W = ns.World
	local _, north, west = W.ToWorld(map, x, y)
	if not (transit and north) then return x, y end
	local best, bestX, bestY = DOOR_REACH, nil, nil
	for _, stop in ipairs(transit.stops) do
		if stop[1] == "tram" and stop[10] == map and tostring(stop[8]):find("^trigger:") then
			local _, n, w = W.ToWorld(map, stop[11], stop[12])
			local yards = n and math.sqrt((n - north) ^ 2 + (w - west) ^ 2)
			if yards and yards < best then best, bestX, bestY = yards, stop[11], stop[12] end
		end
	end
	return bestX or x, bestY or y
end

-- Parses packed "<map>[@<dungeon>][a|h]:<xxxxyyyy...> ; ..." place groups without intermediate strings.
local function Places(text)
	local places = {}
	if not text or text == "" then return places end
	local theirs = OTHER_SIDE[UnitFactionGroup("player")]
	local pos, len = 1, #text
	while pos <= len do
		local semi = strFind(text, ";", pos, true)
		local groupEnd = semi and semi - 1 or len
		local at = pos
		pos = semi and semi + 1 or len + 1
		if at <= groupEnd then
			local map, mapDigits = 0, false
			while at <= groupEnd do
				local c = strByte(text, at)
				if c < 48 or c > 57 then break end
				map, mapDigits, at = map * 10 + c - 48, true, at + 1
			end
			local dungeon
			if at <= groupEnd and strByte(text, at) == 64 then
				at = at + 1
				local d, dDigits = 0, false
				while at <= groupEnd do
					local c = strByte(text, at)
					if c < 48 or c > 57 then break end
					d, dDigits, at = d * 10 + c - 48, true, at + 1
				end
				if dDigits then dungeon = d end
			end
			local whose
			if at <= groupEnd then
				local c = strByte(text, at)
				if c == 97 or c == 104 then
					whose = c
					at = at + 1
				end
			end
			if mapDigits and at <= groupEnd and strByte(text, at) == 58 and (not whose or whose ~= theirs) then
				at = at + 1
				local points, pn = {}, 0
				while at + 7 <= groupEnd do
					local b1, b2, b3, b4, b5, b6, b7, b8 = strByte(text, at, at + 7)
					local x = (b1 - 48) * 1000 + (b2 - 48) * 100 + (b3 - 48) * 10 + (b4 - 48)
					local y = (b5 - 48) * 1000 + (b6 - 48) * 100 + (b7 - 48) * 10 + (b8 - 48)
					if dungeon then x, y = DoorFor(map, x, y) end
					points[pn + 1], points[pn + 2] = x, y
					pn, at = pn + 2, at + 8
				end
				places[#places + 1] = { map = map, dungeon = dungeon, points = points }
			end
		end
	end
	return places
end

function D.Quest(id)
	local quest = cache.quests[id]
	if quest == nil then
		local text = D.Row("quests", id)
		if not text then
			cache.quests[id] = false
			return nil
		end
		local f = Fields(text)
		quest = {
			id = id,
			name = f[1],
			level = Number(f[2]) or 0,
			minLevel = Number(f[3]) or 0,
			maxLevel = Number(f[4]),
			side = f[5] or "",
			classes = Number(f[6]),
			starts = Tokens(f[7]),
			ends = Tokens(f[8]),
			zone = Number(f[9]),
			flags = f[10] or "",
			preSingle = Numbers(f[11]),
			preGroup = Numbers(f[12]),
			exclusive = Numbers(f[13]),
			next = Number(f[14]),
			parent = Number(f[15]),
			skill = Pair(f[16]),
			minRep = Pair(f[17]),
			maxRep = Pair(f[18]),
			breadcrumbFor = Number(f[19]),
			goals = Tokens(f[20]),
			untilDone = Number(f[21]),
			disabledBy = Number(f[22]),
			spec = Number(f[23]),
			trigger = Places(f[24]),
			breadcrumbs = Numbers(f[25]),
			xp = Number(f[26]),
			opens = Numbers(f[27]),
			needs = Numbers(f[28]),
			-- (The spell it asks you to know first; below zero, one it is closed by once you know it.)
			spell = Number(f[29]),
			-- (Creatures it only sends you to: to talk, to watch, to use something on. Never a fight.)
			visits = Numbers(f[30]),
		}
		-- A negative preGroup ID is strict: no exclusive quest can stand in for it.
		for i, before in ipairs(quest.preGroup or {}) do
			if before < 0 then
				quest.preGroup[i] = -before
				quest.strict = quest.strict or {}
				quest.strict[-before] = true
			end
		end
		cache.quests[id] = quest
	end
	return quest or nil
end

-- Where objective `index` of quest `id` was seen to advance in this game (QuestsSeen.lua: players, else the client's
-- quest map), as places; for a quest asking for an item ours know no source of. nil where nothing was seen.
function D.GoalSeen(id, index)
	local text = data.goalsSeen and data.goalsSeen[id]
	if not text then return nil end
	for part in text:gmatch("[^%^]+") do
		local objective, places = part:match("^(%d+)=(.*)$")
		if tonumber(objective) == index then return Places(places) end
	end
	return nil
end

-- "80,4604:5" -> { { item = 80, count = 1 }, { item = 4604, count = 5 } }
local function Counted(text)
	local out = {}
	for token in (text or ""):gmatch("[^,]+") do
		local item, count = token:match("^(%d+):?(%d*)$")
		if item then out[#out + 1] = { item = tonumber(item), count = tonumber(count) or 1 } end
	end
	return out
end

-- What a quest gives besides XP, and what it asks for in its own sentence, as the server describes it:
-- { money (copper; below zero what it costs), items, choices ({ item, count } each), spell, says }. nil for
-- a quest the data has no word on. "$n" in the sentence is the player's name, "$g his:her;" a word by
-- their sex: D.Says writes them out.
function D.Offer(id)
	local offer = cache.offers[id]
	if offer == nil then
		local text = data.offers and data.offers[id]
		if not text then
			cache.offers[id] = false
			return nil
		end
		local f = Fields(text)
		offer = { money = Number(f[1]) or 0, items = Counted(f[2]), choices = Counted(f[3]), spell = Number(f[4]),
			says = f[5] ~= "" and f[5] or nil }
		cache.offers[id] = offer
	end
	return offer or nil
end

-- Whether a quest only sends you to a creature (to talk, to watch, to use something on it): not a fight.
function D.Visits(id, npc)
	local quest = id and D.Quest(id)
	for _, each in ipairs(quest and quest.visits or {}) do
		if each == npc then return true end
	end
	return false
end

-- What the quest data doesn't say of a quest (Data/Facts.lua): how many each goal asks for, and what one with
-- no XP number is reckoned to pay. D.Asked(id, index) -> how many, nil where it isn't known.
-- D.Reckoned(id) -> XP at the quest's own level, nil where the data has its own number or none is reckoned.
local function Facts(id)
	local fact = cache.facts[id]
	if fact == nil then
		local text = data.facts and data.facts[id]
		if not text then
			cache.facts[id] = false
			return nil
		end
		local f = Fields(text)
		fact = { counts = {}, pays = Number(f[2]) }
		local index = 0
		for count in ((f[1] or "") .. ","):gmatch("(%d*),") do
			index = index + 1
			fact.counts[index] = tonumber(count)
		end
		cache.facts[id] = fact
	end
	return fact or nil
end

function D.Asked(id, index)
	local fact = Facts(id)
	return fact and fact.counts[index] or nil
end

function D.Reckoned(id)
	local fact = Facts(id)
	return fact and fact.pays or nil
end

-- How long a kill takes and what fighting on pays (Data/Pace.lua), a number a level.
-- D.KillSeconds(level, class) -> seconds one kill of a creature of that level takes, the loot and the rest after
-- it in them: that class's (its ID), an ordinary character's without one. D.Fighting(level) -> XP a second from
-- fighting on. nil where the data isn't there.
local paces = {}
local function Paced(key, text, level)
	if not text then return nil end
	local row = paces[key]
	if not row then
		row = {}
		for number in text:gmatch("%d+") do row[#row + 1] = tonumber(number) end
		paces[key] = row
	end
	return row[math.max(1, math.min(#row, level or 1))]
end

function D.KillSeconds(level, class)
	local kill = data.pace and data.pace.kill
	if not kill then return nil end
	local tenths = Paced(class or 0, kill[class or 0], level) or Paced(0, kill[0], level)
	return tenths and tenths / 10 or nil
end

-- XP a second fighting on at a level; for a class, by how fast it kills beside an ordinary character.
function D.Fighting(level, class)
	local hundredths = data.pace and Paced("floor", data.pace.floor, level)
	if not hundredths then return nil end
	local own, ordinary = class and D.KillSeconds(level, class), D.KillSeconds(level)
	local speed = own and ordinary and own > 0 and ordinary / own or 1
	return hundredths / 100 * speed
end

-- Substitutes player name, class, race, and sex tokens ($n, $c, $r, $g his:her;).
local says = { female = false }
local function HisHer(his, her) return says.female and her or his end
local function Plainly(word) return (word:gsub("%%", "%%%%")) end
function D.Says(text)
	if not text or not strFind(text, "$", 1, true) then return text end
	says.female = UnitSex("player") == 3
	text = text:gsub("%$[gG]%s*([^:;]*):([^;]*);", HisHer)
	if not strFind(text, "$", 1, true) then return text end
	if strFind(text, "%$[nN]") then
		local raw = UnitName("player") or ""
		if raw ~= says.rawName then says.rawName, says.name = raw, Plainly(raw) end
		text = text:gsub("%$[nN]", says.name)
	end
	if strFind(text, "%$[cC]") then
		local raw = UnitClass("player") or ""
		if raw ~= says.rawClass then says.rawClass, says.class = raw, Plainly(raw:lower()) end
		text = text:gsub("%$[cC]", says.class)
	end
	if strFind(text, "%$[rR]") then
		local raw = UnitRace("player") or ""
		if raw ~= says.rawRace then says.rawRace, says.race = raw, Plainly(raw:lower()) end
		text = text:gsub("%$[rR]", says.race)
	end
	return text
end

-- What a quest's giver says as it is offered, the player written in (Data/Stories.lua: the server's word), or nil.
function D.Story(id)
	local story = data.stories and data.stories[id]
	return story and D.Says(story) or nil
end

-- An NPC's lists (places, gives, takes, shares) are parsed as each is first read: a farm weighs hundreds of creatures
-- and reads few of their lists. Its row's fields wait in npcLists.rows; a list read is set on the record, so each is
-- parsed once.
local npcLists = { rows = setmetatable({}, { __mode = "k" }),
	at = { places = { 6, Places }, gives = { 8, Numbers }, takes = { 9, Numbers }, shares = { 12, Numbers } } }
npcLists.meta = { __index = function(npc, key)
	local list = npcLists.at[key]
	local f = list and npcLists.rows[npc]
	if not f then return nil end
	local value = list[2](f[list[1]])
	rawset(npc, key, value)
	return value
end }
function D.Npc(id)
	local npc = cache.npcs[id]
	if npc == nil then
		local text = D.Row("npcs", id)
		if not text then
			cache.npcs[id] = false
			return nil
		end
		local f = Fields(text)
		npc = setmetatable({
			id = id,
			name = f[1],
			minLevel = Number(f[2]) or 0,
			maxLevel = Number(f[3]) or 0,
			rank = Number(f[4]) or 0,
			side = f[5] or "",
			title = f[7] ~= "" and f[7] or nil,
			spread = f[10] ~= "" and f[10] or nil,
			walk = f[11] ~= "" and f[11] or nil,
		}, npcLists.meta)
		npcLists.rows[npc] = f
		cache.npcs[id] = npc
	end
	return npc or nil
end

-- Object lists (places, gives, takes) are parsed lazily on first read.
local objLists = { rows = setmetatable({}, { __mode = "k" }),
	at = { places = { 2, Places }, gives = { 3, Numbers }, takes = { 4, Numbers } } }
objLists.meta = { __index = function(obj, key)
	local list = objLists.at[key]
	local f = list and objLists.rows[obj]
	if not f then return nil end
	local value = list[2](f[list[1]])
	rawset(obj, key, value)
	return value
end }
function D.Object(id)
	local object = cache.objects[id]
	if object == nil then
		local text = D.Row("objects", id)
		if not text then
			cache.objects[id] = false
			return nil
		end
		local f = Fields(text)
		object = setmetatable({ id = id, name = f[1], spread = f[5] ~= "" and f[5] or nil, among = Number(f[6]) }, objLists.meta)
		objLists.rows[object] = f
		cache.objects[id] = object
	end
	return object or nil
end

-- Direct raw-row readers for hot paths that do not need full cached NPC/object tables.
do
	local function Span(chunk, pos, to)
		if not pos then return nil, nil, nil end
		if pos > to then return pos, to, nil end
		local stop = strFind(chunk, "^", pos, true)
		if not stop or stop > to then return pos, to, nil end
		return pos, stop - 1, stop + 1
	end

	local function IntAt(chunk, a, b)
		if not a or a > b then return nil end
		local sign, pos = 1, a
		if strByte(chunk, pos) == 45 then
			sign, pos = -1, pos + 1
			if pos > b then return nil end
		end
		local n = 0
		for at = pos, b do
			local c = strByte(chunk, at)
			if c < 48 or c > 57 then return tonumber(chunk:sub(a, b)) end
			n = n * 10 + c - 48
		end
		return n * sign
	end

	-- Returns name, minLevel, maxLevel, rank, title, hasQuests without allocating Fields or cache.npcs entries.
	function D.NpcBrief(id)
		local npc = cache.npcs[id]
		if npc ~= nil then
			if not npc then return nil end
			local gives, takes = rawget(npc, "gives"), rawget(npc, "takes")
			local hasQuests
			if gives ~= nil or takes ~= nil then
				hasQuests = (gives ~= nil and #gives > 0) or (takes ~= nil and #takes > 0)
				if not hasQuests and (gives == nil or takes == nil) then
					local f = npcLists.rows[npc]
					if f then
						if gives == nil and f[8] and f[8] ~= "" then hasQuests = true end
						if takes == nil and f[9] and f[9] ~= "" then hasQuests = true end
					end
				end
			else
				local f = npcLists.rows[npc]
				hasQuests = f ~= nil and ((f[8] ~= nil and f[8] ~= "") or (f[9] ~= nil and f[9] ~= "")) or false
			end
			return npc.name, npc.minLevel, npc.maxLevel, npc.rank, npc.title, hasQuests
		end
		local chunk, from, to = D.RowAt("npcs", id)
		if not chunk then return nil end
		local a, b, pos = Span(chunk, from, to)
		local name = a and a <= b and chunk:sub(a, b) or ""
		a, b, pos = Span(chunk, pos, to)
		local minLevel = IntAt(chunk, a, b) or 0
		a, b, pos = Span(chunk, pos, to)
		local maxLevel = IntAt(chunk, a, b) or 0
		a, b, pos = Span(chunk, pos, to)
		local rank = IntAt(chunk, a, b) or 0
		_, _, pos = Span(chunk, pos, to)
		_, _, pos = Span(chunk, pos, to)
		a, b, pos = Span(chunk, pos, to)
		local title = a and a <= b and chunk:sub(a, b) or nil
		a, b, pos = Span(chunk, pos, to)
		local hasQuests = (a ~= nil and a <= b)
		if not hasQuests then
			a, b = Span(chunk, pos, to)
			hasQuests = (a ~= nil and a <= b)
		end
		return name, minLevel, maxLevel, rank, title, hasQuests
	end

	-- Locates the raw places field span for an NPC (field 6) or object (field 2).
	local function PlacesSpan(of, id)
		local chunk, from, to = D.RowAt(of == "o" and "objects" or "npcs", id)
		if not chunk then return nil end
		local skip = of == "o" and 1 or 5
		local pos = from
		for _ = 1, skip do
			local stop = strFind(chunk, "^", pos, true)
			if not stop or stop > to then return nil end
			pos = stop + 1
		end
		local stop = strFind(chunk, "^", pos, true)
		local fin = (stop and stop <= to) and (stop - 1) or to
		if pos > fin then return nil end
		return chunk, pos, fin
	end

	-- Scans non-dungeon map IDs in the raw places span; returns true on match (when `want` is given) or populates `out`.
	local function ScanPlacesMaps(chunk, pos, fin, want, out)
		local theirs = OTHER_SIDE[UnitFactionGroup("player")]
		while pos <= fin do
			local semi = strFind(chunk, ";", pos, true)
			local groupEnd = (semi and semi <= fin) and (semi - 1) or fin
			local at = pos
			pos = (semi and semi <= fin) and (semi + 1) or (fin + 1)
			if at <= groupEnd then
				local map, mapDigits = 0, false
				while at <= groupEnd do
					local c = strByte(chunk, at)
					if c < 48 or c > 57 then break end
					map, mapDigits, at = map * 10 + c - 48, true, at + 1
				end
				if mapDigits and at <= groupEnd then
					local c = strByte(chunk, at)
					if c ~= 64 then
						local whose
						if c == 97 or c == 104 then
							whose = c
							at = at + 1
							c = at <= groupEnd and strByte(chunk, at) or nil
						end
						if c == 58 and (not whose or whose ~= theirs) then
							if want then
								if map == want then return true end
							else
								out[map] = true
							end
						end
					end
				end
			end
		end
		return false
	end

	-- True when an NPC ("n") or object ("o") has a non-dungeon spawn on `map`, without parsing full records.
	local mapNeedles = {}
	local function MapNeedle(map)
		local needle = mapNeedles[map]
		if not needle then
			needle = map .. ":"
			mapNeedles[map] = needle
		end
		return needle
	end
	function D.OnMap(of, id, map)
		local isObj = of == "o"
		local cached = (isObj and cache.objects or cache.npcs)[id]
		if cached ~= nil then
			if not cached then return false end
			local places = rawget(cached, "places")
			if places then
				for _, place in ipairs(places) do
					if place.map == map and not place.dungeon then return true end
				end
				return false
			end
		end
		local chunk, from, to = D.RowAt(isObj and "objects" or "npcs", id)
		if not chunk then return false end
		local needle = MapNeedle(map)
		local hit = strFind(chunk, needle, from, true)
		if not hit or hit > to then return false end
		local _, pos, fin = PlacesSpan(of, id)
		if not pos then return false end
		if hit < pos then hit = strFind(chunk, needle, pos, true) end
		while hit and hit <= fin do
			if hit == pos or strByte(chunk, hit - 1) == 59 then return true end
			hit = strFind(chunk, needle, hit + 1, true)
		end
		return false
	end

	-- Populates `out[map] = true` for every non-dungeon map an NPC ("n") or object ("o") spawns on.
	-- Also returns the raw row span (chunk, from, to) when read directly from data chunks so callers can skip re-indexing.
	function D.MapsOf(of, id, out)
		local isObj = of == "o"
		local cached = (isObj and cache.objects or cache.npcs)[id]
		if cached ~= nil then
			if not cached then return out end
			local places = rawget(cached, "places")
			if places then
				for _, place in ipairs(places) do
					if not place.dungeon then out[place.map] = true end
				end
				return out
			end
		end
		local kindName = isObj and "objects" or "npcs"
		local over = laid[kindName][id]
		local chunk, from, to
		if over ~= nil then
			if not over then return out end
			chunk, from, to = over, 1, #over
		else
			chunk, from, to = Find(kindName, id)
			if not chunk then return out end
		end
		local pos = from
		local skip = isObj and 1 or 5
		for _ = 1, skip do
			local stop = strFind(chunk, "^", pos, true)
			if not stop or stop > to then return out end
			pos = stop + 1
		end
		local stop = strFind(chunk, "^", pos, true)
		local fin = (stop and stop <= to) and (stop - 1) or to
		if pos <= fin then ScanPlacesMaps(chunk, pos, fin, nil, out) end
		if over == nil then return out, chunk, from, to end
		return out
	end

	-- Reads name, side, title and writes non-dungeon (x, y) pairs on `map` into `outPoints` without parsing full records.
	-- Jumps directly to `map:` via C-side string.find instead of iterating unrelated map groups.
	-- Optional (chunk, from, to) from D.MapsOf bypasses Find() binary search when no D.Put override is active.
	-- Returns name, side, title, nPoints (or nil when not on `map`).
	function D.ThingOnMap(of, id, map, outPoints, chunk, from, to)
		local isObj = of == "o"
		local kindName = isObj and "objects" or "npcs"
		local cached = (isObj and cache.objects or cache.npcs)[id]
		if cached ~= nil then
			if not cached then return nil end
			local places = rawget(cached, "places")
			if places then
				local n = 0
				for _, place in ipairs(places) do
					if place.map == map and not place.dungeon then
						local pts = place.points
						for i = 1, #pts, 2 do
							n = n + 2
							outPoints[n - 1], outPoints[n] = pts[i], pts[i + 1]
						end
					end
				end
				if n == 0 then return nil end
				return cached.name, cached.side or "", cached.title, n
			end
		end
		local over = laid[kindName][id]
		if over ~= nil then
			if not over then return nil end
			chunk, from, to = over, 1, #over
		elseif not chunk then
			chunk, from, to = Find(kindName, id)
			if not chunk then return nil end
		end
		local needle = mapNeedles[map]
		if not needle then
			needle = map .. ":"
			mapNeedles[map] = needle
		end
		local hit = strFind(chunk, needle, from, true)
		if not hit or hit > to then return nil end
		local c1 = strFind(chunk, "^", from, true)
		if not c1 or c1 > to then return nil end
		local sideA, sideB, placesA, placesB, titleA, titleB
		if isObj then
			placesA = c1 + 1
			local c2 = strFind(chunk, "^", placesA, true)
			placesB = (c2 and c2 <= to) and (c2 - 1) or to
		else
			local c2 = strFind(chunk, "^", c1 + 1, true)
			local c3 = c2 and c2 <= to and strFind(chunk, "^", c2 + 1, true)
			local c4 = c3 and c3 <= to and strFind(chunk, "^", c3 + 1, true)
			local c5 = c4 and c4 <= to and strFind(chunk, "^", c4 + 1, true)
			if not c5 or c5 > to then return nil end
			sideA, sideB = c4 + 1, c5 - 1
			placesA = c5 + 1
			local c6 = strFind(chunk, "^", placesA, true)
			placesB = (c6 and c6 <= to) and (c6 - 1) or to
			if c6 and c6 < to then
				titleA = c6 + 1
				local c7 = strFind(chunk, "^", titleA, true)
				titleB = (c7 and c7 <= to) and (c7 - 1) or to
			end
		end
		if placesA > placesB then return nil end
		if hit < placesA then hit = strFind(chunk, needle, placesA, true) end
		local n, nlen = 0, #needle
		while hit and hit <= placesB do
			if hit == placesA or strByte(chunk, hit - 1) == 59 then
				local at = hit + nlen
				local semi = strFind(chunk, ";", at, true)
				local groupEnd = (semi and semi <= placesB) and (semi - 1) or placesB
				while at + 7 <= groupEnd do
					local b1, b2, b3, b4, b5, b6, b7, b8 = strByte(chunk, at, at + 7)
					n = n + 2
					outPoints[n - 1] = b1 * 1000 + b2 * 100 + b3 * 10 + b4 - 53328
					outPoints[n] = b5 * 1000 + b6 * 100 + b7 * 10 + b8 - 53328
					at = at + 8
				end
				hit = semi and semi < placesB and strFind(chunk, needle, semi + 1, true) or nil
			else
				hit = strFind(chunk, needle, hit + 1, true)
			end
		end
		if n == 0 then return nil end
		local name = c1 > from and chunk:sub(from, c1 - 1) or ""
		local side = sideA and sideA <= sideB and chunk:sub(sideA, sideB) or ""
		local title = titleA and titleA <= titleB and chunk:sub(titleA, titleB) or nil
		return name, side, title, n
	end
end

-- Every spawn of an NPC or object, in the places format (parsed on first use), for shading
-- the map. Falls back to its places when those are already all its spawns.
function D.Ground(thing)
	if not thing.ground then
		thing.ground = thing.spread and Places(thing.spread) or thing.places
	end
	return thing.ground
end

-- The way an NPC walks, in the places format (parsed on first use): each entry one stretch of it,
-- the points in the order walked. nil for an object, and for someone who stays where they stand.
function D.Path(thing)
	if thing.path == nil then
		thing.path = thing.walk and Places(thing.walk) or false
	end
	return thing.path or nil
end

-- What players measured an item dropping in this game (Data/QuestsSeen.lua: "npc:chance;..."), laid over its sources:
-- the chance of a creature its sources name; one of the others that drop it (item.more: named with no chance)
-- becomes a source at that chance; the creatures the data places only for an item that lists no dropper.
local function Measured(item, text)
	local sources, dropper = item.sources, item.more ~= nil and item.more[1] ~= nil
	for _, source in ipairs(sources) do
		if source.kind == "n" then dropper = true end
	end
	for npcText, chanceText in text:gmatch("(%d+):([%d%.]+)") do
		local npc, chance = tonumber(npcText), tonumber(chanceText)
		local found = false
		for _, source in ipairs(sources) do
			if source.kind == "n" and source.id == npc then
				source.chance, found = chance, true
			end
		end
		for index = #(item.more or {}), 1, -1 do
			if not found and item.more[index] == npc then
				table.remove(item.more, index)
				sources[#sources + 1] = { kind = "n", id = npc, chance = chance }
				found = true
			end
		end
		if not found and not dropper and D.Has("npcs", npc) then sources[#sources + 1] = { kind = "n", id = npc, chance = chance } end
	end
end

function D.Item(id)
	local item = cache.items[id]
	if item == nil then
		local text = D.Row("items", id)
		if not text then
			cache.items[id] = false
			return nil
		end
		local f = Fields(text)
		-- (Field 5, letters: t a trade good, h it changes hands, so the auction house can have it.)
		local kind = f[5] or ""
		item = { id = id, name = f[1], sources = Tokens(f[2]), more = Numbers(f[3]), begins = Numbers(f[4]),
			trade = kind:find("t", 1, true) ~= nil, hands = kind:find("h", 1, true) ~= nil,
			asks = Numbers(f[6]), given = Numbers(f[7]) }
		local seen = data.dropsSeen and data.dropsSeen[id]
		if seen then Measured(item, seen) end
		cache.items[id] = item
	end
	return item or nil
end

-- What the game showed a creature doesn't drop, kept for the account (ShyQuestDB.drops; Hover.lua notes it):
-- by NPC ID, the items it was seen not to drop. The game names on a creature every objective it counts for;
-- the data's lists of who drops what are wider than that.
D.dropsVersion = 0

local function Drops()
	local db = ns.T and ns.T.db
	return db and db.drops
end

-- Whether the game showed this creature doesn't drop the item.
function D.Dropless(npc, item)
	local drops = Drops()
	local seen = drops and drops[npc]
	return seen ~= nil and seen[item] == true
end

-- Notes whether a creature drops an item, as the game showed. Returns true when that changed anything.
function D.NoteDrop(npc, item, drops)
	local all = Drops()
	if not all or not npc or not item then return false end
	local seen = all[npc]
	if (seen ~= nil and seen[item] == true) == not drops then return false end
	if drops then
		seen[item] = nil
		if next(seen) == nil then all[npc] = nil end
	else
		if not seen then
			seen = {}
			all[npc] = seen
		end
		seen[item] = true
	end
	D.dropsVersion = D.dropsVersion + 1
	return true
end

-- Whether the data says this creature drops the item (the game may since have shown otherwise: D.Dropless).
function D.ListsDropper(id, npc)
	local item = D.Item(id)
	if not item then return false end
	for _, source in ipairs(item.sources) do
		if source.kind == "n" and source.id == npc then return true end
	end
	for _, each in ipairs(item.more or {}) do
		if each == npc then return true end
	end
	return false
end

-- The NPCs that drop an item: { { npc, chance = in a hundred, nil where unknown }, ... }.
function D.Droppers(id)
	local out, item = {}, D.Item(id)
	for _, source in ipairs(item and item.sources or {}) do
		if source.kind == "n" and not D.Dropless(source.id, id) then out[#out + 1] = { npc = source.id, chance = source.chance } end
	end
	for _, npc in ipairs(item and item.more or {}) do
		if not D.Dropless(npc, id) then out[#out + 1] = { npc = npc } end
	end
	return out
end

-- How seldom a drop comes, in words ("drops about 1 in 40"); nil for one that comes nearly every time
-- (nearer 1 in 1 than 1 in 2) or with no chance known.
--   short: the odds alone ("1 in 40"), for the end of a line that names what drops it.
function D.OneIn(chance, short)
	if not chance or chance <= 0 then return nil end
	local kills = math.floor(100 / chance + 0.5)
	if kills < 2 then return nil end
	return (short and "1 in %d" or "drops about 1 in %d"):format(kills)
end

-- Whether a quest is an escort: someone is walked somewhere, and sets off when it is accepted
-- (Data/ByHand.lua's list; nothing in the game says so).
function D.Escort(id)
	local byHand = data.byHand
	return byHand ~= nil and byHand.escort ~= nil and byHand.escort[id] == true
end

-- What brings out an NPC that stands nowhere until then (Data/Summons.lua), or nil:
-- { { kind = "d" | "f" | "o" | "i" | "q" | "e", ids = { ... }, chance = percent }, ... }
--   d a creature dies, f a fight with one, o an object used, i an item used, q a quest taken,
--   e a quest handed in.
local summoned = {}
function D.Summons(npc)
	local found = summoned[npc]
	if found == nil then
		local text = data.summons and data.summons[npc]
		found = false
		if text then
			found = {}
			for kind, ids, chance in text:gmatch("(%a)([%d/]+):?(%d*)") do
				found[#found + 1] = { kind = kind, ids = Numbers((ids:gsub("/", ","))), chance = tonumber(chance) or 100 }
			end
		end
		summoned[npc] = found
	end
	return found or nil
end

-- The NPC or object behind an "n", "c", "v" or "o" token.
function D.Thing(kind, id)
	if kind == "o" then return D.Object(id) end
	return D.Npc(id)
end

-- What a thing looks like, for a hover's stage (Data/Looks.lua): an NPC ("n"), the display it wears, which
-- the game can draw without having met one; an object ("o"), its model's file. nil where unknown.
-- (Each kind is rows as wide as each other, lowest ID first: the row is found by halving, read off its digits.)
local function Digits(text, from, count)
	local n = 0
	for at = from, from + count - 1 do n = n * 10 + string.byte(text, at) - 48 end
	return n
end
function D.Look(kind, id)
	local looks = data.looks
	if not (looks and type(id) == "number") then return nil end
	local rows = kind == "o" and looks.o or looks.n
	local wide, look = looks.id, looks.look
	local size = wide + look + 1
	local lo, hi = 1, math.floor(#rows / size)
	while lo <= hi do
		local mid = math.floor((lo + hi) / 2)
		local at = (mid - 1) * size + 1
		local key = Digits(rows, at, wide)
		if key == id then return Digits(rows, at + wide, look) end
		if key < id then lo = mid + 1 else hi = mid - 1 end
	end
	return nil
end

function D.DungeonName(area)
	return area and data.dungeons[area] or nil
end

-- The five-player dungeons, lowest first: { area, name, short (the key guides and settings
-- use), low, high (the Group Finder's levels), map (instance map) }.
local dungeons
function D.Dungeons()
	if not dungeons then
		dungeons = {}
		for area, text in pairs(data.dungeonInfo or {}) do
			local f = Fields(text)
			dungeons[#dungeons + 1] = { area = area, name = data.dungeons[area] or f[1], short = f[1],
				low = Number(f[2]) or 0, high = Number(f[3]) or 0, map = Number(f[4]) }
		end
		table.sort(dungeons, function(a, b)
			if a.low ~= b.low then return a.low < b.low end
			return a.area < b.area
		end)
	end
	return dungeons
end

function D.StartsOnMap(map)
	local list = cache.starts[map]
	if not list then
		list = Numbers(data.starts[map]) or {}
		cache.starts[map] = list
	end
	return list
end

-- A quest-starting item worth seeking out (listed in Data/Starts.lua):
-- { id, quests, sources (as an item's sources) }, or nil.
local startItems = {}
function D.StartItem(id)
	local start = startItems[id]
	if start == nil then
		local text = data.startItems and data.startItems[id]
		if text then
			local f = Fields(text)
			start = { id = id, quests = Numbers(f[1]) or {}, sources = Tokens(f[2]) }
		else
			start = false
		end
		startItems[id] = start
	end
	return start or nil
end

-- Whether a source of a quest-starting item can be counted on: anything that sells or holds it, or a
-- creature that drops it at least LONG_SHOT times in a hundred and isn't a rare spawn (which may not
-- be up at all). `least`: the lowest chance the item's sources have, which a dropper the data gives
-- no chance for is taken to drop it at.
local LONG_SHOT = 20
function D.Sure(source, least)
	if source.kind ~= "n" then return true end
	local npc = D.Npc(source.id)
	if npc and (npc.rank == 2 or npc.rank == 4) then return false end
	local chance = source.chance or least
	return not chance or chance >= LONG_SHOT
end

-- The lowest drop chance among an item's sources, or nil.
function D.Least(sources)
	local least
	for _, source in ipairs(sources) do
		if source.chance and (not least or source.chance < least) then least = source.chance end
	end
	return least
end

-- Whether a quest-starting item is a long shot: none of its sources can be counted on (D.Sure). One to
-- keep an eye out for while passing, not to go and grind for.
function D.LongShot(id)
	local start = D.StartItem(id)
	if not (start and start.sources[1]) then return false end
	local least = D.Least(start.sources)
	for _, source in ipairs(start.sources) do
		if D.Sure(source, least) then return false end
	end
	return true
end

function D.StartItems()
	if not cache.startItems then
		cache.startItems = {}
		for id in pairs(data.startItems or {}) do cache.startItems[#cache.startItems + 1] = id end
		table.sort(cache.startItems)
	end
	return cache.startItems
end

-- The quest-starting items a creature drops or sells (D.StartItem's sources that aren't objects): the item's ID, or
-- a list of them, lowest first, where it carries several; nil for none. Read off the records as they are written, once:
-- no record is parsed for it.
local carrying
function D.Carrying(npc)
	if not carrying then
		carrying = {}
		for _, item in ipairs(D.StartItems()) do
			local sources = data.startItems[item]:match("%^(.*)$") or ""
			for kind, id in sources:gmatch("(%a)(%d+)") do
				id = tonumber(id)
				local had = kind ~= "o" and carrying[id]
				if kind == "o" or had == item then
					-- (An object holds it; or the same creature both drops and sells it: one item, once.)
				elseif not had then
					carrying[id] = item
				elseif type(had) == "number" then
					carrying[id] = { had, item }
				elseif had[#had] ~= item then
					had[#had + 1] = item
				end
			end
		end
	end
	return carrying[npc]
end
function D.ForgetCarrying() carrying = nil end
if Shy.Memory then
	Shy.Memory.Cache("quest data: who carries a starting item", D.ForgetCarrying, function()
		local n = 0
		for _ in pairs(carrying or {}) do n = n + 1 end
		return n
	end)
end

-- Items a quest's giver waits to see in the bags before offering it (a quest's `needs`), sorted.
function D.OfferedWith()
	if not cache.offeredWith then
		cache.offeredWith = {}
		for id in pairs(data.offeredWith or {}) do cache.offeredWith[#cache.offeredWith + 1] = id end
		table.sort(cache.offeredWith)
	end
	return cache.offeredWith
end

function D.StartMaps()
	if not cache.maps then
		cache.maps = {}
		for map in pairs(data.starts) do cache.maps[#cache.maps + 1] = map end
		table.sort(cache.maps)
	end
	return cache.maps
end

-- Every record name of a kind ("quests", "npcs", "objects", "items") for searching:
-- { { id, lower-case name }, ... }, built on first use without parsing the records.
local names = {}
function D.Names(kind)
	local list = names[kind]
	if not list then
		list = {}
		for id, text in D.Each(kind) do
			local name = text:match("^[^%^]+")
			if name then list[#list + 1] = { id, name:lower() } end
		end
		table.sort(list, function(a, b)
			if a[2] ~= b[2] then return a[2] < b[2] end
			return a[1] < b[1]
		end)
		names[kind] = list
	end
	return list
end
-- The lists let go of (they are read again when next asked for), and how many names they hold now.
function D.ForgetNames()
	names = {}
end
function D.NamesKept()
	local n = 0
	for _, list in pairs(names) do n = n + #list end
	return n
end
if Shy.Memory then Shy.Memory.Cache("quest data: names listed", D.ForgetNames, D.NamesKept) end

-- Names as the finder looks them up (ns.data.names, written beside each kind's records): every name of a kind in
-- lower case, in order, a line each, the name and its IDs after a tab. Searched by the string's own find, so
-- nothing is built for it and nothing is made but what is found.
--   D.NameHit(kind, needle, from) -> on, first, last, begins   the next name from byte `from` holding `needle` (lower
--       case, no tab or line break): where to look on from, where its IDs stand (first to last), and whether the
--       name begins with it. A needle "\n" .. text finds only the names that begin with text. nil: no more
--   D.NameIds(kind, first, last, out) -> out, n                 those IDs, into `out`
function D.NameHit(kind, needle, from)
	local list = data.names and data.names[kind]
	if not list then return nil end
	local lead = needle:byte(1) == 10
	while true do
		local a, b = list:find(needle, from, true)
		if not a then return nil end
		local tab, stop = list:find("\t", b + 1, true), list:find("\n", b + 1, true)
		if not stop then return nil end
		if tab and tab < stop then return stop, tab + 1, stop - 1, lead or list:byte(a - 1) == 10 end
		-- (Found among the IDs: on to the next line.)
		from = stop
	end
end

function D.NameIds(kind, first, last, out)
	local list, n, id = data.names[kind], 0, 0
	for at = first, last do
		local c = list:byte(at)
		if c == 44 then
			n = n + 1
			out[n], id = id, 0
		else
			id = id * 10 + c - 48
		end
	end
	n = n + 1
	out[n] = id
	for i = #out, n + 1, -1 do out[i] = nil end
	return out, n
end

-- A record's name, without parsing the record.
function D.Name(kind, id)
	local over = laid[kind] and laid[kind][id]
	if over ~= nil then
		if not over then return nil end
		local stop = strFind(over, "^", 1, true)
		return stop and over:sub(1, stop - 1) or over
	end
	local chunk, from, to = Find(kind, id)
	if not chunk then return nil end
	local stop = strFind(chunk, "^", from, true)
	return chunk:sub(from, (stop and stop <= to) and stop - 1 or to)
end

-- A name the game keeps for itself ("[DNT] Kill Credit: ...", "DNT KILL CREDIT"): an unseen creature a quest's
-- count is credited to, nobody to find or target.
function D.Internal(name)
	return type(name) == "string" and (name:find("^%[DNT%]") ~= nil or name:find("^DNT ") ~= nil)
end

-- What the game itself showed of an NPC, kept for the account (ShyQuestDB.shops; Bags.lua notes
-- it): 0 no shop, 1 buys and sells, 2 also repairs. Nothing in the client's files says who keeps
-- a shop, so the lists in Data/Town.lua give way to these.
D.NO_SHOP, D.SHOP, D.REPAIRS = 0, 1, 2
D.shopsVersion = 0
local SHOPS = { vendor = D.SHOP, repair = D.REPAIRS, ammo = false, bags = false, reagents = false, food = false, poisons = false,
	trade = false }

local function Shops()
	local db = ns.T and ns.T.db
	return db and db.shops
end

function D.Shop(id)
	local shops = Shops()
	return shops and shops[id] or nil
end

local town = {}

-- Notes what an NPC showed. A shop seen open is not taken back by a window without one, unless
-- the player says so (`sure`). Returns true when that changed anything.
function D.NoteShop(id, what, sure)
	local shops = Shops()
	if not shops or not id then return false end
	local was = shops[id]
	if was == what or (what == D.NO_SHOP and not sure and was ~= nil and was > D.NO_SHOP) then return false end
	shops[id] = what
	D.shopsVersion = D.shopsVersion + 1
	for kind in pairs(SHOPS) do town[kind] = nil end
	return true
end

-- Town services of `kind` (flight, inn, bank, auction, stable, repair, spirit, battle, profession, vendor, ammo,
-- bags, reagents, food, poisons, trade: NPC IDs; mail, stone: object IDs), or the trainers titled `title`.
function D.Town(kind, title)
	local key = title and ("t:" .. title) or kind
	local list = town[key]
	if not list then
		-- (A data set may carry no town at all.)
		local from = title and data.trainers or data.town
		list = from and Numbers(from[title or kind])
		list = list or {}
		local least, shops = SHOPS[kind], Shops()
		if least ~= nil and not title and shops and next(shops) then
			local kept, listed = {}, {}
			for _, id in ipairs(list) do
				listed[id] = true
				if shops[id] ~= D.NO_SHOP then kept[#kept + 1] = id end
			end
			if least then
				for id, what in pairs(shops) do
					if what >= least and not listed[id] and D.Has("npcs", id) then kept[#kept + 1] = id end
				end
				table.sort(kept)
			end
			list = kept
		end
		town[key] = list
	end
	return list
end

-- The professions trainers teach, by name (the game's), and the trainers of one.
function D.Professions()
	if not town.professions then
		town.professions = {}
		for name in pairs(data.professions or {}) do town.professions[#town.professions + 1] = name end
		table.sort(town.professions)
	end
	return town.professions
end

function D.ProfessionTrainers(name)
	local key = "p:" .. name
	if not town[key] then town[key] = Numbers(data.professions and data.professions[name]) or {} end
	return town[key]
end

-- The levels a class trainer teaches, as a set ({ [6] = true, ... }), or nil for one that teaches every level
-- (the starting areas' trainers teach only the first few).
local teaches = {}
function D.Teaches(id)
	local set = teaches[id]
	if set == nil then
		set = false
		local levels = Numbers(data.teaches and data.teaches[id])
		if levels then
			set = {}
			for _, level in ipairs(levels) do set[level] = true end
		end
		teaches[id] = set
	end
	return set or nil
end

function D.TrainerTitles()
	if not town.titles then
		town.titles = {}
		for title in pairs(data.trainers) do town.titles[#town.titles + 1] = title end
		table.sort(town.titles)
	end
	return town.titles
end

-- The rare creatures (rare and rare elite) standing on a map: { { id, name, level, low, high, rank, points = { x, y,
-- ... }, path = { { x, y, ... } a stretch walked, ... } or nil, display (the look it wears, or nil) } }, x and y 0 to 9999. The
-- rares that may stand on each map are listed beside the records (data.raresOn); only those are read whole.
local raresOn = {}
function D.Rares(map)
	local known = raresOn[map]
	if known then return known end
	known = {}
	for _, id in ipairs(Numbers(data.raresOn and data.raresOn[map]) or {}) do
		local npc = D.Npc(id)
		for _, place in ipairs(npc and npc.places or {}) do
			if place.map == map and not place.dungeon and #place.points >= 2 then
				local path
				for _, stretch in ipairs(D.Path(npc) or {}) do
					if stretch.map == map and #stretch.points >= 4 then
						path = path or {}
						path[#path + 1] = stretch.points
					end
				end
				known[#known + 1] = { id = id, name = npc.name, level = D.LevelText(npc), low = npc.minLevel, high = npc.maxLevel,
					rank = npc.rank, points = place.points, path = path, display = D.Look("n", id) }
			end
		end
	end
	raresOn[map] = known
	return known
end
if Shy.Memory then
	Shy.Memory.Cache("quest data: rares by map", function() wipe(raresOn) end, function()
		local n = 0
		for _, list in pairs(raresOn) do n = n + #list end
		return n
	end)
end

-- "level 12-13", with the rank when not normal ("level 20 elite").
local RANKS = { [1] = "elite", [2] = "rare elite", [3] = "boss", [4] = "rare" }
function D.LevelText(npc)
	if npc.maxLevel == 0 then return nil end
	local level = npc.minLevel == npc.maxLevel and tostring(npc.maxLevel) or (npc.minLevel .. "-" .. npc.maxLevel)
	local rank = RANKS[npc.rank]
	return "level " .. level .. (rank and (" " .. rank) or "")
end

-- The task manager: how many records have been read so far and the spawn points read with them, as
-- counters; each kind's records as a table to weigh.
if Shy.Memory and Shy.Counters then
	local KINDS = { "quests", "npcs", "objects", "items" }
	local READ, SPAWNS = {}, {}
	for _, kind in ipairs(KINDS) do
		Shy.Memory.Keeps("quest data: " .. kind, cache[kind])
		READ[kind], SPAWNS[kind] = kind .. " read", kind .. ": spawn points"
	end
	Shy.Counters("Quest data read", function(row)
		for _, kind in ipairs(KINDS) do
			local read, spawns = 0, 0
			for _, record in pairs(cache[kind]) do
				if record then
					read = read + 1
					for _, place in ipairs(record.ground or record.places or {}) do spawns = spawns + #place.points / 2 end
				end
			end
			row(READ[kind], read)
			row(SPAWNS[kind], spawns)
		end
	end)
end
