-- Reads the generated records in Data/*.lua. A record is one string with "^" between its fields, parsed on first use:
--
--   quest    name ^ level ^ minLevel ^ maxLevel ^ side ^ classes ^ starts ^ ends ^ zone ^ flags ^ preSingle ^ preGroup
--            ^ exclusive ^ next ^ parent ^ skill ^ minRep ^ maxRep ^ breadcrumbFor ^ goals ^ untilDone ^ disabledBy
--            ^ spec ^ trigger ^ breadcrumbs ^ xp ^ opens ^ needs ^ spell ^ visits
--   npc      name ^ minLevel ^ maxLevel ^ rank ^ side ^ places ^ title ^ gives ^ takes ^ ground ^ path ^ shares
--   object   name ^ places ^ gives ^ takes ^ ground ^ among
--   item     name ^ sources ^ more ^ begins ^ trade ^ asks ^ given
--   dungeon  short ^ low ^ high ^ map ^ places   (five-player dungeons only)
--   offer    money ^ items ^ choices ^ spell ^ says   (see D.Offer)
--
-- Quest fields:
--   side         "" for anyone, "A", "H", or race IDs ("1/3/95")
--   starts       n<npc>, o<object>, i<item>. ends is the same without items
--   flags        r repeatable, h never offered or not in the game yet, g raid, d dungeon, p PvP
--   preSingle    earlier quests. One of them has to be done
--   preGroup     earlier quests. All of them have to be done. Doing a quest that excludes one counts too, but not for a
--                negative ID
--   goals        c<npc> kill, o<object> use, i<item> collect, k<npc>/<npc> kill any of these, s<item> an item the quest
--                needs but doesn't count
--   breadcrumbs  quests that only send you to this one
--   xp           at the quest's level, if known
--   opens        quests this one unlocks
--   needs        items. The giver only offers the quest while you carry one of them
--   spell        a spell you have to know first. A negative ID is a spell you must not know
--   visits       creatures you're sent to without fighting them
--
-- NPC and object fields:
--   side    the factions the NPC is friendly to: "A", "H" or "AH"
--   rank    0 normal, 1 elite, 2 rare elite, 3 boss, 4 rare
--   places  <map>[@<dungeon>]:<xxxxyyyy...>;... With @, it's inside that dungeon and the points are the entrances. An
--           "a" or "h" after the dungeon is an entrance for one faction. For something with many spawns these are only
--           the centers of its groups
--   title   the text under the NPC's name ("Innkeeper")
--   gives, takes   the quests it starts and ends
--   ground  every spawn, when places has only the centers (D.Ground)
--   path    where the NPC walks, one group for each stretch, its points in order (D.Path)
--   shares  creatures that share its spawns
--   among   an NPC found near most of the object's spawns
--
-- Item fields:
--   sources  n<npc>:<percent> drops it, o<object> contains it, v<npc> sells it
--   more     NPCs that also drop it, with no known chance
--   begins   quests it starts
--   trade    letters: t a trade good, h it can be traded, so it can be on the auction house
--   asks     quests that need it
--   given    quests that give it, when there's no other way to get it
--
-- A position is always map, x, y, with whole x and y from 0 to 9999 (hundredths of a percent of the map).
--
-- The records of quests, NPCs, objects and items are packed in long strings (ns.data.rows[kind]), because those load
-- much faster than a table. Each has a few dozen lines, "id^fields", lowest ID first. Read them with:
--   D.Row(kind, id)             the text, or nil
--   D.Has(kind, id)             whether there is one. Makes no garbage
--   D.Each(kind[, needle[, pattern]])   for id, text in D.Each("npcs") do ... end, lowest ID first. With a needle, only
--                               the records that contain it. pattern = true makes it a Lua pattern. It can't match a
--                               line break or use ^ and $
--   D.EachAt(kind)              the same without garbage: id, the string the text is in, its first and last byte there
--   D.Ids(kind)                 every ID in a new list, lowest first
--   D.Put(kind, id, text)       replaces a record. false removes it, nil brings back the data's

local ADDON, ns = ...

local D = {}
ns.Data = D

local data = ns.data
local cache = { quests = {}, npcs = {}, objects = {}, items = {}, starts = {}, offers = {}, facts = {} }

local NONE = {}
local rows = data.rows or NONE
local firsts = {}                                            -- [kind] = the first ID in each of its strings
local near = {}                                              -- [kind] = the index of the last string used
local laid = { quests = {}, npcs = {}, objects = {}, items = {} }   -- records replaced with D.Put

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
-- Returns the string a record is in, and the first and last byte of its text there.
local function Find(kind, id)
	if type(id) ~= "number" then return nil end
	local list = firsts[kind] or Firsts(kind)
	local n = #list
	if n == 0 or id < list[1] then return nil end
	-- Records are mostly read in ID order, so try the last string and the next one before searching.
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

-- Like D.Row, but without garbage: the string the record is in, and its first and last byte there.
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

-- The IDs D.Put added that the data doesn't have.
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

-- The first byte of the line that byte `at` is in.
local function LineStart(chunk, at)
	while chunk:byte(at - 1) ~= 10 do at = at - 1 end
	return at
end

-- The number in bytes a to b, which must all be digits.
local function Digits(chunk, a, b)
	local n = 0
	for at = a, b do n = n * 10 + chunk:byte(at) - 48 end
	return n
end

local function Walk(kind, needle, pattern, at)
	local over, plain = laid[kind] or NONE, not pattern
	local function Holds(text) return not needle or text:find(needle, 1, plain) ~= nil end
	-- Records replaced with D.Put come last.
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
					-- The match was in the ID, so look again in the text.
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

-- "n234:12,o31" -> { { kind = "n", id = 234, chance = 12 }, { kind = "o", id = 31 } }. A "k" goal has `ids` as well.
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

-- The letter (as a byte) that marks the other faction's entrances. Those are skipped.
local OTHER_SIDE = { Alliance = 104, Horde = 97 }

-- The data has a dungeon's entrance at its icon on the map, which can be some way off from the real door. If ShyWay
-- knows the door (the tram's), use that position instead.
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

-- Parses places (see the top) into { { map, dungeon, points = { x, y, ... } }, ... }. Reads bytes to make less garbage.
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
			spell = Number(f[29]),
			visits = Numbers(f[30]),
		}
		-- A negative ID becomes positive and goes into quest.strict.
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

-- Where a quest's objective can be done, as places. This is for items with no known source, and comes from players or
-- the game's quest map (Data/QuestsSeen.lua). nil when unknown.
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

-- What a quest gives besides XP, or nil when unknown:
--   money            in copper. Below zero it's what the quest costs
--   items, choices   { { item, count }, ... }. You get all items and pick one of the choices
--   spell            the spell it teaches or casts
--   says             the sentence that says what to do. Use D.Says before showing it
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

-- Whether a quest sends you to this creature without a fight, to talk to it or use something on it.
function D.Visits(id, npc)
	local quest = id and D.Quest(id)
	for _, each in ipairs(quest and quest.visits or {}) do
		if each == npc then return true end
	end
	return false
end

-- Data/Facts.lua fills gaps in the quest records:
--   D.Asked(id, index)   how many an objective needs, or nil when unknown
--   D.Reckoned(id)       an estimate of the XP at the quest's level, for quests with no `xp`. Otherwise nil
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

-- Data/Pace.lua has one number for each level. Both of these return nil without that data.
--   D.KillSeconds(level, class)   seconds to kill, loot and recover from one creature of that level. class is a class
--                                 ID. Without it you get an average character
--   D.Fighting(level, class)      XP a second from killing creatures at that level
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

function D.Fighting(level, class)
	local hundredths = data.pace and Paced("floor", data.pace.floor, level)
	if not hundredths then return nil end
	local own, ordinary = class and D.KillSeconds(level, class), D.KillSeconds(level)
	local speed = own and ordinary and own > 0 and ordinary / own or 1
	return hundredths / 100 * speed
end

-- D.Says fills in a quest text's codes: $n your name, $c your class, $r your race, "$g his:her;" by your sex.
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

-- What the giver says when offering a quest, or nil. Lines end with "\n".
function D.Story(id)
	local story = data.stories and data.stories[id]
	return story and D.Says(story) or nil
end

-- An NPC's places, gives, takes and shares are only parsed when first read, because some callers go through hundreds of
-- NPCs and need few of these. `at` has each one's field number and parser.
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

-- The same for objects.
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

-- Faster readers for code that goes through many NPCs and objects. They read the packed text without making records.
do
	-- The first and last byte of the field at pos, and where the next one starts. An empty field has first > last.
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

	-- Returns name, minLevel, maxLevel, rank, title, hasQuests. hasQuests is whether the NPC starts or ends any quest.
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

	-- Finds the places field, which is the 6th for an NPC and the 2nd for an object.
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

	-- Goes through the maps in a places field, leaving out dungeons. With `want`, returns whether that map is there.
	-- Without it, sets out[map] = true for each.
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

	-- Whether an NPC ("n") or object ("o") spawns on a map. Dungeons don't count, here and below.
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

	-- Sets out[map] = true for every map an NPC or object spawns on. It may also return chunk, from, to, which make a
	-- D.ThingOnMap call for the same thing faster.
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

	-- Writes a thing's positions on a map into outPoints as x, y, x, y... and returns name, side, title and how many
	-- numbers it wrote. Older numbers after those are left in outPoints. Returns nil when it isn't on that map.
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
					-- 53328 is the byte of "0" (48) times 1111.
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

-- Every spawn of an NPC or object, as places.
function D.Ground(thing)
	if not thing.ground then
		thing.ground = thing.spread and Places(thing.spread) or thing.places
	end
	return thing.ground
end

-- The path an NPC walks, as places, or nil. Each entry is one stretch with its points in order.
function D.Path(thing)
	if thing.path == nil then
		thing.path = thing.walk and Places(thing.walk) or false
	end
	return thing.path or nil
end

-- Puts the drop chances players measured (Data/QuestsSeen.lua, "npc:chance;...") into an item. A creature from
-- item.more moves to item.sources. A creature the item doesn't list is only added when it lists no creatures at all.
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

-- The data lists too many creatures for some items. The game's tooltip names every quest objective a creature counts
-- for, so Hover.lua notes the items a creature turned out not to drop: ShyQuestDB.drops[npc][item] = true.
D.dropsVersion = 0   -- goes up with every change

local function Drops()
	local db = ns.T and ns.T.db
	return db and db.drops
end

function D.Dropless(npc, item)
	local drops = Drops()
	local seen = drops and drops[npc]
	return seen ~= nil and seen[item] == true
end

-- Saves whether a creature drops an item. Returns true if that's new.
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

-- Whether the data says this creature drops the item. It doesn't check D.Dropless.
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

-- The NPCs that drop an item: { { npc, chance }, ... }. chance is in percent, or nil when unknown.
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

-- A drop chance as text: "drops about 1 in 40", or "1 in 40" with `short`. nil when unknown or above two in three.
function D.OneIn(chance, short)
	if not chance or chance <= 0 then return nil end
	local kills = math.floor(100 / chance + 0.5)
	if kills < 2 then return nil end
	return (short and "1 in %d" or "drops about 1 in %d"):format(kills)
end

-- Whether a quest is an escort, which starts as soon as you accept it. The game doesn't tell, so Data/ByHand.lua lists
-- them.
function D.Escort(id)
	local byHand = data.byHand
	return byHand ~= nil and byHand.escort ~= nil and byHand.escort[id] == true
end

-- What makes an NPC appear that isn't in the world otherwise, or nil: { { kind, ids, chance = percent }, ... }.
--   d a creature dies, f you fight one, o you use an object, i you use an item, q you accept a quest, e you turn one in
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

-- The record for a goal or source. Every kind but "o" is an NPC, so don't pass "i" or "s".
function D.Thing(kind, id)
	if kind == "o" then return D.Object(id) end
	return D.Npc(id)
end

-- What to draw for a thing in 3D, or nil: the display ID of an NPC ("n"), the model's file ID of an object ("o").
-- Data/Looks.lua has one string for each, with rows of the same width sorted by ID, so this is a binary search.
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

-- The five-player dungeons, lowest level first: { { area, name, short, low, high, map }, ... }. Guides and settings use
-- `short` as the key. low and high are the Group Finder's levels, map is the instance's map.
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

-- An item that starts a quest and is worth looking for (Data/Starts.lua): { id, quests, sources }, or nil.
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

-- Whether it's worth going to this source for a quest-starting item. Rare creatures aren't, and neither are low drop
-- chances. When the source's chance is unknown, `least` (from D.Least) is used.
local LONG_SHOT = 20   -- percent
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

-- Whether no source of a quest-starting item is worth going to (D.Sure).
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

-- The quest-starting items a creature drops or sells: one item ID, a list of them (lowest first), or nil.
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
					-- Leave out objects, and a creature that both drops and sells the item.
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

-- Every item in any quest's `needs`, sorted.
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

-- Every name of a kind ("quests", "npcs", "objects", "items"), sorted by name: { { id, lower-case name }, ... }. The
-- first call is slow, and the list takes a lot of memory.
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
function D.ForgetNames()
	names = {}
end
function D.NamesKept()
	local n = 0
	for _, list in pairs(names) do n = n + #list end
	return n
end
if Shy.Memory then Shy.Memory.Cache("quest data: names listed", D.ForgetNames, D.NamesKept) end

-- Searching by name, for the finder. ns.data.names[kind] is one string with a line for each name: the name in lower
-- case, a tab, and its IDs with commas between them.
--   D.NameHit(kind, needle, from)      the next name that contains `needle`, starting at byte `from`. Returns nil when
--                                      there are no more, or: the `from` for the next call, the first and last byte of
--                                      its IDs, and whether the name starts with the needle.
--                                      The needle must be lower case. "\n" .. text finds only names starting with text
--   D.NameIds(kind, first, last, out)  writes those IDs into `out`. Returns out and how many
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
		-- The match was in the IDs, so go on to the next line.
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

-- Only the name, which is faster than reading the whole record.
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

-- Whether a name is one of the game's invisible creatures that only count quest progress, like "[DNT] Kill Credit".
-- You can't find or target those.
function D.Internal(name)
	return type(name) == "string" and (name:find("^%[DNT%]") ~= nil or name:find("^DNT ") ~= nil)
end

-- Vendors you've been to (ShyQuestDB.shops, saved by Bags.lua). The game's files don't say who is a vendor, so these
-- correct the lists in Data/Town.lua.
D.NO_SHOP, D.SHOP, D.REPAIRS = 0, 1, 2   -- D.REPAIRS buys and sells too
D.shopsVersion = 0                       -- goes up with every change

-- The services this affects. An NPC seen as a vendor is added to a list if it's at least the value here. With false,
-- NPCs are only taken off it.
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

-- Saves what an NPC is (D.NO_SHOP and so on). A known vendor only becomes D.NO_SHOP with `sure`, when the player says
-- so. Returns true if that's new.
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

-- The IDs of everyone with a town service, or of the trainers with this title.
--   kind   flight, inn, bank, auction, stable, repair, spirit, battle, profession, vendor, ammo, bags, reagents, food,
--          poisons, trade. mail and stone are object IDs, all others NPC IDs
function D.Town(kind, title)
	local key = title and ("t:" .. title) or kind
	local list = town[key]
	if not list then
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

-- The levels a class trainer has spells for: { [6] = true, ... }. nil means all. Trainers in the starting areas only
-- teach the first few.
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

-- The rare and rare elite creatures on a map: { { id, name, level, low, high, rank, points, path, display }, ... }.
--   level    as text (D.LevelText). low and high are the numbers
--   points   { x, y, x, y, ... }
--   path     { { x, y, ... }, ... }, one list for each stretch it walks, or nil
--   display  its display ID (D.Look), or nil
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

-- "level 12-13", or "level 20 elite".
local RANKS = { [1] = "elite", [2] = "rare elite", [3] = "boss", [4] = "rare" }
function D.LevelText(npc)
	if npc.maxLevel == 0 then return nil end
	local level = npc.minLevel == npc.maxLevel and tostring(npc.maxLevel) or (npc.minLevel .. "-" .. npc.maxLevel)
	local rank = RANKS[npc.rank]
	return "level " .. level .. (rank and (" " .. rank) or "")
end

-- For the task manager: how many records and spawn points have been parsed, and the memory they use.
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
