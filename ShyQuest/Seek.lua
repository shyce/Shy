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
local find, sub, gsub, gmatch, byte = string.find, string.sub, string.gsub, string.gmatch, string.byte
local concat = table.concat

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
local yours = {}                -- by quest: whether it is for your side, race and class (they never change), once asked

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
	local level, least = Number(raw, P.LEVEL) or 0, Number(raw, P.LEAST) or 0
	levelOf[id] = level > 0 and level or least
	sideOf[id], classOf[id], flagsOf[id] = Text(raw, P.SIDE), Number(raw, P.CLASSES), Text(raw, P.FLAGS)
	itemOf[id] = Within(raw, P.STARTS, LETTER.i) or nil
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
local function Stamp()
	local rows, out = data.rows or {}, {}
	for _, kind in ipairs({ "quests", "npcs", "objects", "items" }) do
		local size = 0
		for _, chunk in ipairs(rows[kind] or {}) do size = size + #chunk end
		out[#out + 1] = size
	end
	for _, list in ipairs({ data.stories, data.offers, data.starts, data.given }) do
		local n, size = 0, 0
		for _, text in pairs(list or {}) do n, size = n + 1, size + #text end
		out[#out + 1] = n .. ":" .. size
	end
	out[#out + 1] = select(2, GetBuildInfo())
	out[#out + 1] = "packed " .. (Search.PACKED or 1)
	return concat(out, "/")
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

-- A step of the shipped words taken (all of them: most nil): the words at once, then a column of what each quest is a
-- step. True once all are.
local scratch = {}
local function Take(most)
	if not index:Take(shipped.index, most) then return false end
	local qs = index.ids
	while taking <= #FACTS do
		local fact, column = shipped.facts[taking], FACTS[taking]
		local dict = fact.dict
		for doc = 1, Search.ReadNumbers(fact.codes, scratch) do
			local code = scratch[doc]
			column[qs[doc]] = code > 0 and dict[code] or nil
		end
		taking = taking + 1
		if most then return false end
	end
	taking = nil
	wipe(scratch)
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
	local facts, codes, quests = {}, {}, index.ids
	for c, column in ipairs(FACTS) do
		local dict, codeOf = {}, {}
		for doc, id in ipairs(quests) do
			local value, code = column[id], 0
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
		facts[c] = { dict = dict, codes = Search.Numbers(codes, #quests) }
	end
	return { stamp = Stamp(), index = index:Pack(), facts = facts }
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
	end
end
local function Mine(id)
	local fits = yours[id]
	if fits == nil then
		mine.side, mine.classes = sideOf[id], classOf[id]
		fits = L.ForMe(mine) and true or false
		yours[id] = fits
	end
	return fits
end

-- Read off its record, so the names the finder lists ask nothing of the index.
function Seek.Yours(id)
	Me()
	local fits = yours[id]
	if fits == nil then
		local raw = D.Row("quests", id)
		fits = false
		if raw then
			Cut(raw, P.FLAGS)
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

local function Is(id, what)
	if what.state then return State(id) == what.state end
	if what.flag then return find(flagsOf[id] or "", what.flag, 1, true) ~= nil end
	if what.class then return classOf[id] ~= nil end
	if what.item then return itemOf[id] == true end
	return true
end

-- The filters of the Find being made: { neg, ranges = { low, high, ... } } and { neg, list = { IS entry, ... } }.
local OPEN = 1000   -- (a range's open end)
local levels, kinds, any = {}, {}, false
local function Keep(id)
	if not any and not Mine(id) then return false end
	for i = 1, #levels do
		local test, level, inside = levels[i], levelOf[id], false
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
			if Is(id, test.list[k]) then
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
	local level = math.min(math.max(levelOf[id] or 0, 0), LEVELS)
	return math.min(math.abs(level - me), LEVELS) * (LEVELS + 1) + level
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
end

function Seek.Asks(typed)
	if not typed or typed == "" then return false end
	if find(typed, '"', 1, true) or find(typed, "|", 1, true) then return true end
	for _, term in ipairs(Search.Parse(typed, NAMES).terms) do
		if term.field or term.neg or #term.alts > 1 then return true end
	end
	return find(typed, "%f[%S]OR%f[%s]") ~= nil
end

-- The last whole answer, and the search under way: what each was typed as, and for whom.
local last, running = {}, {}

local function Prepared(typed)
	local text = Ready()
	local query = Search.Parse(typed, NAMES)
	Filters(query)
	if statesVersion ~= L.version or statesStamp ~= L.stamp then
		wipe(states)
		statesVersion, statesStamp = L.version, L.stamp
	end
	me = L.Level() or 1
	Me()
	return text, query
end

-- Plain words, each the one before it or longer: nothing `new` finds was left out of the answer for `old`.
local function Extends(old, new)
	if not old or old == "" or not find(old, "^[%w ]+$") or not find(new, "^[%w ]+$") then return false end
	local a, b = Search.Parse(old, NAMES).terms, Search.Parse(new, NAMES).terms
	if #a == 0 or #b < #a then return false end
	for j = 1, #a do
		local x, y = a[j], b[j]
		if x.neg or y.neg or x.field or y.field or #x.alts ~= 1 or #y.alts ~= 1 then return false end
		if sub(y.alts[1], 1, #x.alts[1]) ~= x.alts[1] then return false end
	end
	return true
end

local function Answered(text, typed)
	last.text, last.typed, last.who = text, typed, keptFor
	running.text = nil
end

function Seek.Find(typed)
	local text, query = Prepared(typed)
	local ids, n = text:Find(query, Keep, Rank)
	Answered(text, typed)
	return ids, n
end

-- The same search made in turns: Seek.Start, then Seek.Go(ms) each frame until it answers. A search that only adds
-- to the words of the last answer looks only among it. A Find or Start meanwhile drops the one under way.
function Seek.Start(typed)
	local text, query = Prepared(typed)
	local within = last.text == text and last.who == keptFor and Extends(last.typed, typed)
	text:Start(query, Keep, Rank, within)
	running.text, running.typed = text, typed
end

-- ids, n once whole; nil, "working" while not; nil, nil when none is under way (dropped: begin it again).
function Seek.Go(ms)
	local text = running.text
	if not text or text ~= index then return nil, nil end
	local ids, n = text:Go(ms)
	if ids then Answered(text, running.typed) end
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

-- A field's words for a quest, as written (what Seek.Why cuts and lights).
local function Words(id, field)
	if field == "story" then
		local story = data.stories and data.stories[id]
		return story and D.Says(story)
	elseif field == "asks" then
		local offer = D.Offer(id)
		if offer and offer.says then return D.Says(offer.says) end
		local raw = D.Row("quests", id)
		Cut(raw, P.GOALS)
		local names = Named(raw, fa[P.GOALS], fb[P.GOALS], {})
		return names[1] and concat(names, ", ") or nil
	elseif field == "gives" then
		local offer, names = D.Offer(id), {}
		for _, list in ipairs({ offer and offer.choices or {}, offer and offer.items or {} }) do
			for _, each in ipairs(list) do names[#names + 1] = ItemName(each.item) or C_Item.GetItemNameByID(each.item) end
		end
		local spell = offer and offer.spell and C_Spell.GetSpellName(offer.spell)
		if spell then names[#names + 1] = spell end
		return #names > 0 and ("Gives " .. concat(names, ", ")) or nil
	elseif field == "who" then
		local raw = D.Row("quests", id)
		Cut(raw, P.ENDS)
		local from, to = Named(raw, fa[P.STARTS], fb[P.STARTS], {}), Named(raw, fa[P.ENDS], fb[P.ENDS], {})
		local words = from[1] and ("From " .. concat(from, ", ")) or ""
		if to[1] and to[1] ~= from[1] then words = words .. (words ~= "" and ", to " or "To ") .. concat(to, ", ") end
		return words ~= "" and words or nil
	elseif field == "zone" then
		-- (Its number looked for in each map's list where it lies: no digit before it and none after. Nothing is made
		-- for the looking, which is done for every row of every search that asks where.)
		local zones, digits = {}, tostring(id)
		for map, list in pairs(data.starts or {}) do
			local from = 1
			while true do
				local a, b = find(list, digits, from, true)
				if not a then break end
				local before, after = byte(list, a - 1), byte(list, b + 1)
				if not (before and before >= 48 and before <= 57) and not (after and after >= 48 and after <= 57) then
					local info = C_Map.GetMapInfo(map)
					if info and info.name then zones[#zones + 1] = info.name end
					break
				end
				from = b + 1
			end
		end
		local quest = D.Quest(id)
		local area = quest and quest.zone and quest.zone > 0 and C_Map.GetAreaInfo(quest.zone)
		if area and area ~= "" and zones[1] ~= area then zones[#zones + 1] = area end
		return #zones > 0 and ("In " .. concat(zones, ", ")) or nil
	end
end

local ranges, cut = {}, {}
function Seek.Why(id, field, most)
	if not (index and field and field ~= "name") then return nil end
	local words = Words(id, field)
	if not words then return nil end
	words = gsub(words, "%s+", " ")
	index:Ranges(words, ranges, field)
	local text, at = Search.Cut(words, ranges, most or P.most, cut)
	return Search.Mark(text, at, "|cffffffff", "|r")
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
