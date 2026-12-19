-- Every quest looked up by its words: its name, what it gives, what it asks for, who gives and takes it, where it
-- starts and what its giver says. The words stand in a Shy.Search.Text, made when a search first wants them (a few
-- milliseconds a frame) or one asks at once. This adds what a quest is: its level, a dungeon's, how it stands with you.
-- Quests never yours (another side, race or class; not in the game) are left out unless asked for.
--
--   Seek.Find(typed) -> ids, n         quests for what was typed, best first. The list is the index's own: read it
--                                      before the next Find. Made now if it isn't yet
--   Seek.Asks(typed) -> bool           it asks for more than a name: a field, a filter, not, either, a phrase
--   Seek.Start(typed), Seek.Go(ms)     the same Find in turns: Go -> ids, n once whole; nil, "working" while
--                                      not; nil, nil when none is under way. Seek.Stop() drops it
--   Seek.Field(id) -> field, all       where the last Find found it best: "name", "gives", "asks", "who", "zone",
--                                      "story" (nil: a filter alone found it); all: every word was found there
--   Seek.ByName() -> n                 how many of the last Find's had every word found in their name
--   Seek.Listed(id) -> bool            the last Find listed it
--   Seek.Why(id, field, most) -> text  what was found there, as written, cut to about `most` letters round the
--                                      find and lit (|cffffffff); nil where the field is its name
--   Seek.Story(id) -> text, at         its giver's words, the player written in and the finds lit in the accent,
--                                      and how far down the first find stands (0 to 1)
--   Seek.Yours(id) -> bool             a quest the search would list: offered, and for your side, race and class
--   Seek.Ready() -> bool               the index is made
--   Seek.Warm([done])                  the index made a little a frame, if it isn't yet; done() once it is
--   Seek.HELP                          what can be typed, in rows for a hover
--   Seek.Pack() -> words               the words made, written plain to ship (ShyQuest_Words); Seek.Stamp() what
--                                      they are made from

local ADDON, ns = ...
local D, L = ns.Data, ns.Log
local Search = Shy.Search
local find, sub, gsub, gmatch, byte, char = string.find, string.sub, string.gsub, string.gmatch, string.byte, string.char
local concat, unpack = table.concat, unpack

local Seek = {}
ns.Seek = Seek

local data = ns.data

-- Each field and how much a find in it weighs. Who and where are looked in only when asked (from:, zone:): a name
-- typed is the person or the place first, and their quests' own words say the rest.
local FIELDS = { { "name", 10 }, { "gives", 7 }, { "asks", 5 }, { "who", 4, true }, { "zone", 3, true }, { "story", 2 } }
-- The words typed before a colon, and the field or filter each one means.
local NAMES = {
	name = "name", title = "name",
	gives = "gives", reward = "gives", rewards = "gives", loot = "gives",
	asks = "asks", goal = "asks", goals = "asks", objective = "asks",
	from = "who", by = "who", who = "who", npc = "who",
	zone = "zone", ["in"] = "zone", where = "zone",
	story = "story", text = "story", says = "story",
	level = "level", lvl = "level",
	is = "is",
}
-- What "is:" can ask. A state is how the quest stands with you; a flag is the quest data's.
local IS = {
	available = { state = "available" }, open = { state = "available" },
	log = { state = "log" }, taken = { state = "log" },
	done = { state = "done" },
	later = { state = "yet" }, yet = { state = "yet" },
	missed = { state = "missed" },
	dungeon = { flag = "d" }, raid = { flag = "g" }, pvp = { flag = "p" },
	repeatable = { flag = "r" }, daily = { flag = "r" },
	class = { class = true }, item = { item = true },
	any = { any = true },
}
local P = {
	slice = 40,     -- most quests made in one turn
	turn = 3,       -- ms a turn may take: it stops sooner when its quests are long
	check = 8,      -- quests made between looks at the clock
	letters = 6000, -- most letters of the maps' lists read in one turn
	most = 44,      -- letters said round a find in a row
	gap = " \194\183 ",
	-- A quest record's fields (Data.lua's order) the index reads, and an offer's.
	NAME = 1, LEVEL = 2, LEAST = 3, SIDE = 5, CLASSES = 6, STARTS = 7, ENDS = 8, ZONE = 9, FLAGS = 10, GOALS = 20,
	ITEMS = 2, CHOICES = 3, SPELL = 4, SAYS = 5,
}

Seek.HELP = {
	{ text = "Words find a quest by its name, rewards, giver or what they say" },
	{ text = "reward:bag   level:20-30   zone:westfall", quiet = true },
	{ text = "from:mcbride   is:available   is:dungeon", quiet = true },
	{ text = '"two words"   -not   this|that', quiet = true },
}

local index                     -- the Shy.Search.Text, or nil until made
local ids                       -- the walk over every quest, in ID order, while it is being made (D.Each)
local made = 0                  -- how many of them are in it
local sealing = false           -- every quest is in; the index's first Find is still to come
local warming, ticking = false, false   -- turns wanted; one is waiting for the next frame
local waiting = {}              -- what to tell once it is made
local levelOf, sideOf, classOf, flagsOf, itemOf = {}, {}, {}, {}, {}
local yours = {}                -- by quest: whether it is for your side, race and class, for Seek.Yours before index exists
-- Compact per-doc fact storage for shipped words (1 byte/doc string + dict per column) and memoized L.ForMe results.
local facts = { bytes = {}, dict = {}, byCode = {}, byVal = {}, buf = {}, chunks = {} }

-- Records

-- Where each of a record's first fields stands: fa[k] to fb[k] (fb before fa: empty). Nothing is made for a field
-- until it is read. The record is raw from byte a to b (all of it: none given).
local fa, fb = {}, {}
local function Cut(raw, most, a, b)
	local from, last = a or 1, b or #raw
	for k = 1, most do
		local stop = from <= last and find(raw, "^", from, true)
		if stop and stop <= last then
			fa[k], fb[k], from = from, stop - 1, stop + 1
		else
			fa[k], fb[k], from = from, last, last + 2
		end
	end
end

local function Text(raw, k)
	return fa[k] <= fb[k] and sub(raw, fa[k], fb[k]) or ""
end

-- A whole number a field holds, read off its digits (nil: empty).
local function Number(raw, k)
	local a, b = fa[k], fb[k]
	if a > b then return nil end
	local sign, n = 1, 0
	if byte(raw, a) == 45 then sign, a = -1, a + 1 end
	for at = a, b do
		local c = byte(raw, at)
		if c < 48 or c > 57 then return tonumber(sub(raw, fa[k], fb[k])) end
		n = n * 10 + c - 48
	end
	return sign * n
end

local LETTER = { h = 104, i = 105 }
local function Within(raw, k, letter)
	for at = fa[k], fb[k] do
		if byte(raw, at) == letter then return true end
	end
	return false
end

-- Names

local function ItemName(id)
	return D.Name("items", id) or (data.given and data.given[id]) or nil
end

-- Names read while the index is made, by kind and ID (false: none to say). A giver gives many quests.
local called
local function NameOf(of, id)
	local kept = called and called[of][id]
	if kept ~= nil then return kept or nil end
	local name = of == "items" and ItemName(id) or D.Name(of, id)
	if name and D.Internal(name) then name = nil end
	if called then called[of][id] = name or false end
	return name
end

-- The names a list of tokens stands for ("n234,o31", "c6,k12/13,i750"), from byte a to b of raw, added to `out`.
-- A token is a letter and its ID; "k" names any of several. (A chance after a colon is no ID.)
local KIND = { [110] = "npcs", [99] = "npcs", [107] = "npcs", [111] = "objects", [105] = "items", [115] = "items" }
local function Named(raw, a, b, out)
	local at = a
	while at <= b do
		local letter = byte(raw, at)
		local of, every = KIND[letter], letter == 107
		local id, digits = 0, false
		at = at + 1
		while at <= b do
			local c = byte(raw, at)
			if c == 44 then break end
			if c >= 48 and c <= 57 then
				id, digits = id * 10 + c - 48, true
			elseif digits then
				if of then out[#out + 1] = NameOf(of, id) end
				id, digits = 0, false
				if not every then of = nil end
			end
			at = at + 1
		end
		if digits and of then out[#out + 1] = NameOf(of, id) end
		at = at + 1
	end
	return out
end

-- The names of the items in a list ("6076,60:2,3070"), from byte a to b of raw, added to `out`.
local function Items(raw, a, b, out)
	local id, digits, counted = 0, false, false
	for at = a, b + 1 do
		local c = at <= b and byte(raw, at) or 44
		if c == 44 then
			if digits then out[#out + 1] = NameOf("items", id) end
			id, digits, counted = 0, false, false
		elseif c == 58 then
			counted = true
		elseif c >= 48 and c <= 57 and not counted then
			id, digits = id * 10 + c - 48, true
		end
	end
	return out
end

-- "$n", "$c", "$r" and "$g his:her;" as words: the two words kept, the rest gone.
local function Unmarked(text)
	if not find(text, "$", 1, true) then return text end
	return (gsub(text, "%$%a", ""))
end
-- A quest's story, read again when words side by side are looked for there: as written, its marks taken out only
-- where they stand beside a find.
FIELDS[#FIELDS][4] = function(id)
	return data.stories and data.stories[id]
end
FIELDS[#FIELDS][5] = Unmarked

-- The maps each quest starts on, by name (Data/Starts.lua turned round): the first, and all of them said. Read a few
-- maps a turn, up to about `most` letters of their lists (nil: all of them); true once every map is read.
-- (Lowest map first: the same order in every Lua, so the words shipped made are these.)
local firstMap, maps, mapAt, mapsRead
local mapOrder = {}
local function StartMaps(most)
	local starts = data.starts or {}
	if not mapAt then
		wipe(mapOrder)
		for map in pairs(starts) do mapOrder[#mapOrder + 1] = map end
		table.sort(mapOrder)
		mapAt = 0
	end
	local done = 0
	while not mapsRead and (not most or done < most) do
		mapAt = mapAt + 1
		local map = mapOrder[mapAt]
		if not map then
			mapsRead = true
			wipe(mapOrder)
			break
		end
		local list = starts[map]
		done = done + #list
		local info = C_Map.GetMapInfo(map)
		local name = info and info.name
		if name and name ~= "" then
			local id, digits = 0, false
			for at = 1, #list + 1 do
				local c = byte(list, at)
				if c and c >= 48 and c <= 57 then
					id, digits = id * 10 + c - 48, true
				elseif digits then
					if firstMap[id] then
						maps[id] = maps[id] .. P.gap .. name
					else
						firstMap[id], maps[id] = name, name
					end
					id, digits = 0, false
				end
			end
		end
	end
	return mapsRead
end

local texts = {}
local who, asks, gives, where = {}, {}, {}, {}   -- (a quest's names as they are gathered: the same tables for every quest)
local function AddOne(id, raw, a, b)
	Cut(raw, P.GOALS, a, b)
	-- (Never offered: left out.)
	if Within(raw, P.FLAGS, LETTER.h) then return end
	local doc = index:Size() + 1
	local level, least = Number(raw, P.LEVEL) or 0, Number(raw, P.LEAST) or 0
	levelOf[doc] = level > 0 and level or least
	sideOf[doc], classOf[doc], flagsOf[doc] = Text(raw, P.SIDE), Number(raw, P.CLASSES), Text(raw, P.FLAGS)
	itemOf[doc] = Within(raw, P.STARTS, LETTER.i) or nil
	wipe(who)
	wipe(asks)
	wipe(gives)
	Named(raw, fa[P.STARTS], fb[P.STARTS], who)
	Named(raw, fa[P.ENDS], fb[P.ENDS], who)
	Named(raw, fa[P.GOALS], fb[P.GOALS], asks)
	local zone = Number(raw, P.ZONE)
	texts.name = Text(raw, P.NAME)
	local offer = data.offers and data.offers[id]
	texts.gives = nil
	if offer then
		Cut(offer, P.SAYS)
		Items(offer, fa[P.ITEMS], fb[P.ITEMS], gives)
		Items(offer, fa[P.CHOICES], fb[P.CHOICES], gives)
		local spell = Number(offer, P.SPELL)
		local spellName = spell and C_Spell.GetSpellName(spell)
		if spellName then gives[#gives + 1] = spellName end
		texts.gives = gives
		if fa[P.SAYS] <= fb[P.SAYS] then asks[#asks + 1] = Text(offer, P.SAYS) end
	end
	-- (Lists: the index reads each as one text, and a name met again costs nothing new.)
	texts.asks, texts.who = asks, who
	local area = zone and zone > 0 and C_Map.GetAreaInfo(zone)
	-- (The area is most often the map's own name.)
	local first = firstMap[id]
	local also = area and area ~= "" and area ~= first
	if also then
		where[1], where[2] = maps[id] or "", area
		texts.zone = where
	else
		texts.zone = maps[id] or ""
	end
	local story = data.stories and data.stories[id]
	texts.story = story and Unmarked(story)
	index:Add(id, texts)
end

-- Shipped made ----------------------------------------------------------------------------------------------------
-- The words ship made in a part of their own (ShyQuest_Words), loaded the first time they are wanted: what this
-- file makes from the data, written plain (Seek.Pack). They are taken only for the data and the game's build they
-- were made from; without them, or for other data, they are made here a turn a frame.
local WORDS = { addon = "ShyQuest_Words" }
local FACTS = { levelOf, sideOf, classOf, flagsOf, itemOf }
local shipped        -- the shipped words, kept: taken again after they are let go of
local taking         -- the facts column to take next while the words are being taken (nil: none)

-- What the words are made from, said short: the size of the quests' data, the game's build and the index's shape.
local STAMP_KINDS = { "quests", "npcs", "objects", "items" }
local stampOut = {}
local function Stamp()
	local rows, n = data.rows or {}, 0
	for i = 1, #STAMP_KINDS do
		local size, list = 0, rows[STAMP_KINDS[i]]
		if list then
			for j = 1, #list do size = size + #list[j] end
		end
		n = n + 1
		stampOut[n] = size
	end
	local lists = { data.stories, data.offers, data.starts, data.given }
	for i = 1, 4 do
		local count, size, list = 0, 0, lists[i]
		if list then
			for _, text in pairs(list) do count, size = count + 1, size + #text end
		end
		n = n + 1
		stampOut[n] = count .. ":" .. size
	end
	stampOut[n + 1] = select(2, GetBuildInfo())
	stampOut[n + 2] = "packed " .. (Search.PACKED or 1)
	local result = concat(stampOut, "/", 1, n + 2)
	for i = n + 2, 1, -1 do stampOut[i] = nil end
	return result
end

-- The shipped words, loaded now if they aren't (nil: none, or not for this data).
local function Shipped()
	if shipped then return shipped end
	local T, name = ns.T, WORDS.addon
	if not T.words and C_AddOns.DoesAddOnExist(name) and not C_AddOns.IsAddOnLoaded(name) then C_AddOns.LoadAddOn(name) end
	local words = T.words
	T.words = nil
	if words and words.stamp == Stamp() then shipped = words end
	return shipped
end

-- Every quest of the data in ID order (those never offered are passed over as they come), or the shipped words. True
-- when begun now.
local function Begin()
	if index then return false end
	index = Search.Text(FIELDS)
	if Shipped() then
		taking = 1
		return true
	end
	firstMap, maps, mapAt, mapsRead = {}, {}, nil, false
	called = { npcs = {}, objects = {}, items = {} }
	ids, made = D.EachAt("quests"), 0
	return true
end

-- Decodes comma-separated numeric codes (0..255) into a compact 1-byte-per-doc string without regex or string garbage.
local function CodesToBytes(text)
	local buf, chunks = facts.buf, facts.chunks
	local n, cn, v, digits, len = 0, 0, 0, false, #text
	for at = 1, len + 1 do
		local c = at <= len and byte(text, at) or 44
		if c >= 48 and c <= 57 then
			v, digits = v * 10 + c - 48, true
		elseif digits then
			n = n + 1
			buf[n], v, digits = v, 0, false
			if n == 256 then
				cn = cn + 1
				chunks[cn] = char(unpack(buf, 1, 256))
				n = 0
			end
		end
	end
	if n > 0 then
		cn = cn + 1
		chunks[cn] = char(unpack(buf, 1, n))
	end
	local packed = concat(chunks, "", 1, cn)
	for i = cn, 1, -1 do chunks[i] = nil end
	return packed
end

-- Decodes comma-separated numeric codes directly into a dense array column when dict exceeds 255 entries.
local function CodesToColumn(text, dict, column)
	local doc, v, digits, len = 0, 0, false, #text
	for at = 1, len + 1 do
		local c = at <= len and byte(text, at) or 44
		if c >= 48 and c <= 57 then
			v, digits = v * 10 + c - 48, true
		elseif digits then
			doc = doc + 1
			column[doc] = v > 0 and dict[v] or nil
			v, digits = 0, false
		end
	end
end

local function FactAt(c, doc)
	local b = facts.bytes[c]
	if b then
		local code = byte(b, doc)
		return code and code > 0 and facts.dict[c][code] or nil
	end
	return FACTS[c][doc]
end

-- Hot-path upvalues bound by Prepared() so Keep/Rank avoid extra table/function hops per quest.
local idxAt, levelBytes, levelDict, sideBytes, classBytes
local byCode, byVal = facts.byCode, facts.byVal

-- Decoded byte strings for shipped.facts, weak-keyed by shipped so the shipped table stays unmodified.
local packedFacts = setmetatable({}, { __mode = "k" })

-- Takes one step of the shipped words (all of them when most is nil): the index steps first, then each fact column.
local function Take(most)
	if not index:Take(shipped.index, most) then return false end
	local cached = packedFacts[shipped]
	if not cached then
		cached = {}
		packedFacts[shipped] = cached
	end
	while taking <= #FACTS do
		local fact = shipped.facts[taking]
		local dict = fact.dict
		if #dict <= 255 then
			local packed = cached[taking]
			if not packed then
				packed = CodesToBytes(fact.codes)
				cached[taking] = packed
			end
			facts.bytes[taking], facts.dict[taking] = packed, dict
		else
			CodesToColumn(fact.codes, dict, FACTS[taking])
			facts.bytes[taking], facts.dict[taking] = nil, nil
		end
		taking = taking + 1
		if most then return false end
	end
	taking = nil
	return true
end

-- Adds up to `most` more quests (all: nil), for no longer than P.turn ms when `most` is given. True once every one
-- is in. (A turn that begins it, or reads maps, does no more.)
local function Make(most)
	if Begin() and most then return false end
	if taking then return Take(most and 1) end
	if sealing then
		-- (The index writes each field's words into one string: a step a turn.)
		if not index:Seal(most and 1) then return false end
		sealing = false
		return true
	end
	if not ids then return true end
	if not mapsRead then
		StartMaps(most and P.letters)
		if most then return false end
	end
	local first, stop = made + 1, most and made + most or math.huge
	local from = debugprofilestop()
	for i = first, stop do
		local id, raw, a, b = ids()
		if not id then
			ids = nil
			break
		end
		AddOne(id, raw, a, b)
		made = i
		if most and (i - first + 1) % P.check == 0 and debugprofilestop() - from > P.turn then break end
	end
	if ids then return false end
	firstMap, maps, called = nil, nil, nil
	if most then
		sealing = true
		return false
	end
	return true
end

local function Told()
	warming = false
	local n = #waiting
	for i = 1, n do
		local done = waiting[i]
		waiting[i] = nil
		done()
	end
end

local function Ready()
	if ids or sealing or taking or not index then
		Make(nil)
		Told()
	end
	return index
end

-- The words as made here, written plain to ship (made now if they aren't yet): what the steps of Take read back. (The
-- index's quests in its own order: its list of them.)
function Seek.Pack()
	Ready()
	local out, codes, quests = {}, {}, index.ids
	for c = 1, #FACTS do
		local dict, codeOf = {}, {}
		for doc = 1, #quests do
			local value, code = FactAt(c, doc), 0
			if value ~= nil then
				code = codeOf[value]
				if not code then
					dict[#dict + 1] = value
					code = #dict
					codeOf[value] = code
				end
			end
			codes[doc] = code
		end
		out[c] = { dict = dict, codes = Search.Numbers(codes, #quests) }
	end
	return { stamp = Stamp(), index = index:Pack(), facts = out }
end
Seek.Stamp = Stamp

-- A turn a frame, each asking for the next, until every quest is in or it is let go of. Those waiting are told in
-- the frame after the last (what they do then is a search of its own).
local Turn
local function Tell()
	ticking = false
	if Seek.Ready() then
		Told()
	elseif warming then
		-- (Let go of and wanted again meanwhile.)
		ticking = true
		C_Timer.After(0, Turn)
	end
end
Turn = Shy.Clocked("ShyQuest search: words", function()
	ticking = false
	if not warming then return end
	ticking = true
	C_Timer.After(0, Make(P.slice) and Tell or Turn)
end)

function Seek.Ready()
	return index ~= nil and not ids and not sealing and not taking
end

function Seek.Warm(done)
	if Seek.Ready() then return end
	if done then
		local known = false
		for _, each in ipairs(waiting) do
			if each == done then known = true end
		end
		if not known then waiting[#waiting + 1] = done end
	end
	warming = true
	if not ticking then
		ticking = true
		C_Timer.After(0, Turn)
	end
end

local whyCache = { words = {}, nw = 0, marked = {}, nm = 0, parsed = {}, np = 0, CAP = 128, PARSED = 32 }
local function ClearWhy()
	for _, t in pairs(whyCache.words) do wipe(t) end
	whyCache.nw = 0
	for _, q in pairs(whyCache.marked) do wipe(q) end
	wipe(whyCache.marked)
	whyCache.nm = 0
end

-- Let go of while the finder is shut: made again when a search wants it. (Let go of while a search waits on it, it
-- is made again for that one.)
local function Drop()
	warming, sealing, taking = false, false, nil
	index, ids, firstMap, maps, called, made = nil, nil, nil, nil, nil, 0
	wipe(levelOf)
	wipe(sideOf)
	wipe(classOf)
	wipe(flagsOf)
	wipe(itemOf)
	wipe(yours)
	wipe(facts.bytes)
	wipe(facts.dict)
	wipe(facts.byCode)
	wipe(facts.byVal)
	ClearWhy()
	wipe(whyCache.parsed)
	whyCache.np = 0
	if #waiting > 0 then Seek.Warm() end
end
if Shy.Memory then
	Shy.Memory.Cache("ShyQuest search", Drop, function() return index and index:Size() or 0 end)
	Shy.Memory.OnTidy(function()
		local window = ns.Find and ns.Find.Window and ns.Find.Window()
		if not (window and window:IsShown()) then Drop() end
	end)
end

-- Filters

local mine = {}   -- (a quest as L.ForMe reads it: its side and classes)
-- Whose quests are yours is kept for who you are (L.Who): read as someone else, it is asked anew.
local keptFor
local function Me()
	local who = L.Who and L.Who()
	if who ~= keptFor then
		keptFor = who
		wipe(yours)
		wipe(facts.byCode)
		wipe(facts.byVal)
		ClearWhy()
	end
end
-- Memoizes L.ForMe by distinct (side, class) pair instead of per quest ID.
local function Mine(doc)
	if sideBytes and classBytes then
		local sc, cc = byte(sideBytes, doc), byte(classBytes, doc)
		local key = sc * 256 + cc
		local fits = byCode[key]
		if fits == nil then
			mine.side = sc > 0 and facts.dict[2][sc] or nil
			mine.classes = cc > 0 and facts.dict[3][cc] or nil
			fits = L.ForMe(mine) and true or false
			byCode[key] = fits
		end
		return fits
	end
	local side, classes = sideOf[doc] or "", classOf[doc]
	local row = byVal[side]
	local ck = classes or 0
	local fits = row and row[ck]
	if fits == nil then
		if not row then
			row = {}
			byVal[side] = row
		end
		mine.side, mine.classes = side, classes
		fits = L.ForMe(mine) and true or false
		row[ck] = fits
	end
	return fits
end

-- Read off the index when ready, else its raw record, so listing names asks nothing of an unbuilt index.
function Seek.Yours(id)
	Me()
	if Seek.Ready() then
		local doc = index.at[id]
		if not doc then return false end
		local sb, cb = facts.bytes[2], facts.bytes[3]
		if sb and cb then
			local fits = byCode[byte(sb, doc) * 256 + byte(cb, doc)]
			if fits ~= nil then return fits end
			sideBytes, classBytes = sb, cb
		end
		return Mine(doc)
	end
	local fits = yours[id]
	if fits == nil then
		local raw, a, b = D.RowAt("quests", id)
		fits = false
		if raw then
			Cut(raw, P.FLAGS, a, b)
			if not Within(raw, P.FLAGS, LETTER.h) then
				mine.side, mine.classes = Text(raw, P.SIDE), Number(raw, P.CLASSES)
				fits = L.ForMe(mine) and true or false
			end
		end
		yours[id] = fits
	end
	return fits
end

-- How a quest stands with you (Why.lua's states), kept until the log or the level changes.
local states, statesVersion, statesStamp = {}, nil, nil
local function State(id)
	local state = states[id]
	if state == nil then
		local quest = D.Quest(id)
		state = quest and ns.Why and ns.Why.Standing(quest) or "skip"
		states[id] = state
	end
	return state
end

local function Is(id, doc, what)
	if what.state then return State(id) == what.state end
	if what.flag then return find(FactAt(4, doc) or "", what.flag, 1, true) ~= nil end
	if what.class then return FactAt(3, doc) ~= nil end
	if what.item then return FactAt(5, doc) == true end
	return true
end

-- The filters of the Find being made: { neg, ranges = { low, high, ... } } and { neg, list = { IS entry, ... } }.
local OPEN = 1000   -- (a range's open end)
local levels, kinds, any, hasFilters = {}, {}, false, false
local function Keep(id)
	local doc = idxAt[id]
	if not any then
		local fits
		if sideBytes and classBytes then
			fits = byCode[byte(sideBytes, doc) * 256 + byte(classBytes, doc)]
		else
			local row = byVal[sideOf[doc] or ""]
			fits = row and row[classOf[doc] or 0]
		end
		if fits == nil then fits = Mine(doc) end
		if not fits then return false end
	end
	if not hasFilters then return true end
	for i = 1, #levels do
		local test, level, inside = levels[i], levelBytes and (levelDict[byte(levelBytes, doc)] or 0) or (levelOf[doc] or 0), false
		for k = 1, #test.ranges, 2 do
			if level >= test.ranges[k] and level <= test.ranges[k + 1] then
				inside = true
				break
			end
		end
		if inside == test.neg then return false end
	end
	for i = 1, #kinds do
		local test, yes = kinds[i], false
		for k = 1, #test.list do
			if Is(id, doc, test.list[k]) then
				yes = true
				break
			end
		end
		if yes == test.neg then return false end
	end
	return true
end

-- What scores the same: nearer your level first, then the lower (Shy.Search.Text's rank, 0 to 16383).
local me = 1
local LEVELS = 127
local function Rank(id)
	local doc = idxAt[id]
	local level = levelBytes and (levelDict[byte(levelBytes, doc)] or 0) or (levelOf[doc] or 0)
	if level < 0 then level = 0 elseif level > LEVELS then level = LEVELS end
	local diff = level - me
	if diff < 0 then diff = -diff end
	if diff > LEVELS then diff = LEVELS end
	return diff * (LEVELS + 1) + level
end

local function Filters(query)
	wipe(levels)
	wipe(kinds)
	any = false
	for _, term in ipairs(query.terms) do
		if term.field == "level" then
			local ranges = {}
			for value in gmatch(term.value, "[^|]+") do
				local low, high = Search.Range(value)
				if low or high then
					ranges[#ranges + 1] = low or -OPEN
					ranges[#ranges + 1] = high or OPEN
				end
			end
			-- (A range that can't be read asks nothing.)
			if #ranges > 0 then levels[#levels + 1] = { neg = term.neg, ranges = ranges } end
		elseif term.field == "is" then
			local list = {}
			for value in gmatch(term.value, "[^|]+") do
				local what = IS[value]
				if what and what.any then
					any = not term.neg
				elseif what then
					list[#list + 1] = what
				end
			end
			if #list > 0 then kinds[#kinds + 1] = { neg = term.neg, list = list } end
		end
	end
	hasFilters = #levels > 0 or #kinds > 0
end

-- Bounded cache so Asks, Start, Find, and backspacing do not re-parse the same typed string.
local function Parse(typed)
	local query = whyCache.parsed[typed]
	if query then return query end
	if whyCache.np >= whyCache.PARSED then
		wipe(whyCache.parsed)
		whyCache.np = 0
	end
	query = Search.Parse(typed, NAMES)
	whyCache.parsed[typed] = query
	whyCache.np = whyCache.np + 1
	return query
end

function Seek.Asks(typed)
	if not typed or typed == "" then return false end
	if find(typed, '"', 1, true) or find(typed, "|", 1, true) then return true end
	if find(typed, "%f[%S]OR%f[%s]") then return true end
	if not find(typed, ":", 1, true) and not find(typed, "-", 1, true) then return false end
	for _, term in ipairs(Parse(typed).terms) do
		if term.field or term.neg or #term.alts > 1 then return true end
	end
	return false
end

-- The last whole answer, and the search under way: what each was typed as, its parsed query, and for whom.
local last, running = {}, {}

local function Prepared(typed)
	local text = Ready()
	idxAt = text.at
	levelBytes, levelDict = facts.bytes[1], facts.dict[1]
	sideBytes, classBytes = facts.bytes[2], facts.bytes[3]
	local query = Parse(typed)
	Filters(query)
	if statesVersion ~= L.version or statesStamp ~= L.stamp then
		wipe(states)
		statesVersion, statesStamp = L.version, L.stamp
	end
	me = L.Level() or 1
	Me()
	return text, query
end

-- Plain words, each extending the previous term: nothing `new` finds was left out of the answer for `old`.
local function Extends(old, oldQuery, new, newQuery)
	if not old or old == "" or not oldQuery or not newQuery then return false end
	if not find(old, "^[%w ]+$") or not find(new, "^[%w ]+$") then return false end
	local a, b = oldQuery.terms, newQuery.terms
	if #a == 0 or #b < #a then return false end
	for j = 1, #a do
		local x, y = a[j], b[j]
		if x.neg or y.neg or x.field or y.field or #x.alts ~= 1 or #y.alts ~= 1 then return false end
		if sub(y.alts[1], 1, #x.alts[1]) ~= x.alts[1] then return false end
	end
	return true
end

local function Answered(text, typed, query)
	last.text, last.typed, last.query, last.who = text, typed, query, keptFor
	running.text = nil
end

function Seek.Find(typed)
	local text, query = Prepared(typed)
	local ids, n = text:Find(query, Keep, Rank)
	Answered(text, typed, query)
	return ids, n
end

-- The same search made in turns: Seek.Start, then Seek.Go(ms) each frame until it answers. A search that only adds
-- to the words of the last answer looks only among it. A Find or Start meanwhile drops the one under way.
function Seek.Start(typed)
	local text, query = Prepared(typed)
	local within = last.text == text and last.who == keptFor and Extends(last.typed, last.query, typed, query)
	text:Start(query, Keep, Rank, within)
	running.text, running.typed, running.query = text, typed, query
end

-- ids, n once whole; nil, "working" while not; nil, nil when none is under way (dropped: begin it again).
function Seek.Go(ms)
	local text = running.text
	if not text or text ~= index then return nil, nil end
	local ids, n = text:Go(ms)
	if ids then Answered(text, running.typed, running.query) end
	return ids, n
end

function Seek.Stop()
	if running.text then running.text:Stop() end
	running.text = nil
end

-- How many of the last answer had every word found best in their name.
function Seek.ByName()
	return index and index:Only("name") or 0
end

-- In the last answer.
function Seek.Listed(id)
	return index ~= nil and index:Score(id) ~= nil
end

function Seek.Field(id)
	if not index then return nil, false end
	return index:Field(id)
end

-- Reads item names directly from a raw offer field span without allocating a parsed offer table.
local function OfferItems(raw, a, b, out)
	if a > b then return end
	local id, digits, counted = 0, false, false
	for at = a, b + 1 do
		local c = at <= b and byte(raw, at) or 44
		if c == 44 then
			if digits then
				local name = ItemName(id) or C_Item.GetItemNameByID(id)
				if name then out[#out + 1] = name end
			end
			id, digits, counted = 0, false, false
		elseif c == 58 then
			counted = true
		elseif c >= 48 and c <= 57 and not counted then
			id, digits = id * 10 + c - 48, true
		end
	end
end

-- A field's words for a quest, as written (what Seek.Why cuts and lights).
local whyA, whyB = {}, {}
local function Words(id, field)
	if field == "story" then
		local story = data.stories and data.stories[id]
		return story and D.Says(story)
	elseif field == "asks" then
		local offer = data.offers and data.offers[id]
		if offer then
			Cut(offer, P.SAYS)
			if fa[P.SAYS] <= fb[P.SAYS] then return D.Says(Text(offer, P.SAYS)) end
		end
		local raw, a, b = D.RowAt("quests", id)
		if not raw then return nil end
		Cut(raw, P.GOALS, a, b)
		wipe(whyA)
		Named(raw, fa[P.GOALS], fb[P.GOALS], whyA)
		return whyA[1] and concat(whyA, ", ") or nil
	elseif field == "gives" then
		local offer = data.offers and data.offers[id]
		if not offer then return nil end
		Cut(offer, P.SPELL)
		wipe(whyA)
		OfferItems(offer, fa[P.CHOICES], fb[P.CHOICES], whyA)
		OfferItems(offer, fa[P.ITEMS], fb[P.ITEMS], whyA)
		local spell = Number(offer, P.SPELL)
		local spellName = spell and C_Spell.GetSpellName(spell)
		if spellName then whyA[#whyA + 1] = spellName end
		return whyA[1] and ("Gives " .. concat(whyA, ", ")) or nil
	elseif field == "who" then
		local raw, a, b = D.RowAt("quests", id)
		if not raw then return nil end
		Cut(raw, P.ENDS, a, b)
		wipe(whyA)
		wipe(whyB)
		Named(raw, fa[P.STARTS], fb[P.STARTS], whyA)
		Named(raw, fa[P.ENDS], fb[P.ENDS], whyB)
		local words = whyA[1] and ("From " .. concat(whyA, ", ")) or ""
		if whyB[1] and whyB[1] ~= whyA[1] then words = words .. (words ~= "" and ", to " or "To ") .. concat(whyB, ", ") end
		return words ~= "" and words or nil
	elseif field == "zone" then
		wipe(whyA)
		local digits = tostring(id)
		for map, list in pairs(data.starts or {}) do
			local from = 1
			while true do
				local a, b = find(list, digits, from, true)
				if not a then break end
				local before, after = byte(list, a - 1), byte(list, b + 1)
				if not (before and before >= 48 and before <= 57) and not (after and after >= 48 and after <= 57) then
					local info = Shy.MapInfo(map)
					if info and info.name then whyA[#whyA + 1] = info.name end
					break
				end
				from = b + 1
			end
		end
		local raw, a, b = D.RowAt("quests", id)
		if raw then
			Cut(raw, P.ZONE, a, b)
			local zone = Number(raw, P.ZONE)
			local area = zone and zone > 0 and C_Map.GetAreaInfo(zone)
			if area and area ~= "" and whyA[1] ~= area then whyA[#whyA + 1] = area end
		end
		return whyA[1] and ("In " .. concat(whyA, ", ")) or nil
	end
end

local ranges, cut = {}, {}
function Seek.Why(id, field, most)
	if not (index and field and field ~= "name") then return nil end
	local qkey = not most and last.typed
	if qkey then
		local byQ = whyCache.marked[qkey]
		local byF = byQ and byQ[field]
		if byF then
			local hit = byF[id]
			if hit ~= nil then return hit or nil end
		end
	end
	local byW = whyCache.words[field]
	local words = byW and byW[id]
	if words == nil then
		words = Words(id, field)
		if words and (find(words, "[\r\n\t]") or find(words, "  ", 1, true)) then
			words = gsub(words, "%s+", " ")
		end
		if whyCache.nw >= whyCache.CAP then
			for _, t in pairs(whyCache.words) do wipe(t) end
			whyCache.nw = 0
		end
		if not byW then
			byW = {}
			whyCache.words[field] = byW
		end
		byW[id] = words or false
		whyCache.nw = whyCache.nw + 1
	elseif words == false then
		words = nil
	end
	local out
	if words then
		index:Ranges(words, ranges, field)
		local text, at = Search.Cut(words, ranges, most or P.most, cut)
		out = Search.Mark(text, at, "|cffffffff", "|r")
	end
	if qkey then
		if whyCache.nm >= whyCache.CAP then
			wipe(whyCache.marked)
			whyCache.nm = 0
		end
		local byQ = whyCache.marked[qkey]
		if not byQ then
			byQ = {}
			whyCache.marked[qkey] = byQ
		end
		local byF = byQ[field]
		if not byF then
			byF = {}
			byQ[field] = byF
		end
		byF[id] = out or false
		whyCache.nm = whyCache.nm + 1
	end
	return out
end

function Seek.Story(id)
	local story = D.Story(id)
	if not story then return nil end
	local at = 0
	if index then
		index:Ranges(story, ranges, "story")
		if ranges[1] then
			at = (ranges[1] - 1) / math.max(1, #story)
			story = Search.Mark(story, ranges, "|cff" .. Shy.UI.Hex(Shy.UI.colors.hot), "|r")
		end
	end
	return story, at
end
