-- Quest search by any text: name, rewards, objectives, giver, zone and the giver's words, plus filters such as
-- level: and is:. The text index is a Shy.Search.Text. It's read from ShyQuest_Words, which ships it ready-made, or
-- built from the quest data when that doesn't match this game build. Either way it's loaded in small steps when a
-- search first needs it, and dropped again while the finder is closed.
-- Quests that can't be yours are left out unless the search says is:any.
--
--   Seek.Find(typed) -> ids, n         best first. Builds the index at once if needed. The list is reused by the
--                                      next Find
--   Seek.Asks(typed) -> bool           whether it uses more than plain words: a field, a filter, not, or, a phrase
--   Seek.Start(typed), Seek.Go(ms)     the same search in steps. Go returns ids, n when done; nil, "working" until
--                                      then; nil, nil when no search is running. Seek.Stop() cancels it
--   Seek.Field(id) -> field, all       the field the last Find matched best: "name", "gives", "asks", "who", "zone",
--                                      "story", or nil when only a filter matched. all: every word was in that field
--   Seek.ByName() -> n                 how many results matched every word in their name
--   Seek.Listed(id) -> bool            whether the last Find returned it
--   Seek.Why(id, field, most) -> text  the matching text, cut to about `most` letters, the match in white. nil for
--                                      the name field
--   Seek.Story(id) -> text, at         the quest's description with matches colored, and how far down the first
--                                      match is (0 to 1)
--   Seek.Yours(id) -> bool             offered in this game, and for your side, race and class
--   Seek.Ready() -> bool               the index is complete
--   Seek.Warm([done])                  builds the index over several frames; done() when it's ready. done isn't
--                                      called if it was ready already
--   Seek.HELP                          search tips, as hover rows
--   Seek.Pack(), Seek.Stamp()          the finished index as plain tables to ship, and what it was made from

local ADDON, ns = ...
local D, L = ns.Data, ns.Log
local Search = Shy.Search
local find, sub, gsub, gmatch, byte, char = string.find, string.sub, string.gsub, string.gmatch, string.byte, string.char
local concat, unpack = table.concat, unpack

local Seek = {}
ns.Seek = Seek

local data = ns.data

-- { field, weight of a match, only when asked for }. "who" and "zone" need from: or zone:, because a plain name is
-- meant for the person or place itself, which the finder lists too.
local FIELDS = { { "name", 10 }, { "gives", 7 }, { "asks", 5 }, { "who", 4, true }, { "zone", 3, true }, { "story", 2 } }
-- What each word before a colon means.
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
-- What can follow "is:". state: as in Why.Standing. flag: a letter in the quest's flags.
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
	-- One step of building the index (one step a frame):
	slice = 40,     -- most quests
	turn = 3,       -- most ms
	check = 8,      -- quests between checks of the clock
	letters = 6000, -- most letters read from the maps' lists
	most = 44,      -- letters shown around a match in a row
	gap = " \194\183 ",
	-- Field numbers of a quest record (Data.lua's order), then of an offer.
	NAME = 1, LEVEL = 2, LEAST = 3, SIDE = 5, CLASSES = 6, STARTS = 7, ENDS = 8, ZONE = 9, FLAGS = 10, GOALS = 20,
	ITEMS = 2, CHOICES = 3, SPELL = 4, SAYS = 5,
}

Seek.HELP = {
	{ text = "Words find a quest by its name, rewards, giver or what they say" },
	{ text = "reward:bag   level:20-30   zone:westfall", quiet = true },
	{ text = "from:mcbride   is:available   is:dungeon", quiet = true },
	{ text = '"two words"   -not   this|that', quiet = true },
}

-- The index is unfinished while `ids`, `sealing` or `taking` is set. A "doc" is a quest's position in it.
local index                     -- the Shy.Search.Text, or nil
local ids                       -- iterator over the quests still to add (D.EachAt)
local made = 0                  -- how many were added
local sealing = false           -- all were added; index:Seal is still running
local warming, ticking = false, false   -- steps are wanted; the next step's timer is set
local waiting = {}              -- Warm's callbacks
local levelOf, sideOf, classOf, flagsOf, itemOf = {}, {}, {}, {}, {}   -- by doc, for an index built here
local yours = {}                -- Seek.Yours by quest ID, for answers given before the index is ready
-- For a shipped index the same five facts are packed: bytes[c] has one byte per doc, a number into dict[c].
-- byCode and byVal cache L.ForMe per side and class, for the packed and the built index.
local facts = { bytes = {}, dict = {}, byCode = {}, byVal = {}, buf = {}, chunks = {} }

-- Records

-- Finds the first `most` fields of the record in raw[a..b] (default: all of raw) without making any strings.
-- Field k is raw[fa[k]..fb[k]], and is empty when fb[k] < fa[k]. The next Cut overwrites both.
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

-- nil for an empty field.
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

-- Name cache while the index is being built, by kind and ID (false: no name). nil at other times.
local called
local function NameOf(of, id)
	local kept = called and called[of][id]
	if kept ~= nil then return kept or nil end
	local name = of == "items" and ItemName(id) or D.Name(of, id)
	if name and D.Internal(name) then name = nil end
	if called then called[of][id] = name or false end
	return name
end

-- Adds the names of a token list in raw[a..b] to `out`. A token is a letter and an ID ("n234,o31"); "k" has several
-- IDs ("k12/13"). For other letters, numbers after the ID (a drop chance) are skipped.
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

-- Adds the names of an item list in raw[a..b] to `out`. "60:2" is item 60, twice.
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

-- Removes the markers $n, $c, $r and $g. Both words of "$g his:her;" stay searchable.
local function Unmarked(text)
	if not find(text, "$", 1, true) then return text end
	return (gsub(text, "%$%a", ""))
end
-- With a source, the index doesn't store the stories' word order. Phrase searches read the text again from here.
FIELDS[#FIELDS][4] = function(id)
	return data.stories and data.stories[id]
end
FIELDS[#FIELDS][5] = Unmarked

-- Fills firstMap and maps from Data/Starts.lua: by quest, the first map's name and all the names. Each call reads about
-- `most` letters (nil: everything) and returns true when finished. Sorted by map ID because `pairs` order differs
-- between Lua versions, and the shipped index has to match one built here.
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
local who, asks, gives, where = {}, {}, {}, {}   -- reused for every quest
local function AddOne(id, raw, a, b)
	Cut(raw, P.GOALS, a, b)
	-- "h": never offered in this game.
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
	texts.asks, texts.who = asks, who
	local area = zone and zone > 0 and C_Map.GetAreaInfo(zone)
	-- The area usually has the map's name.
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

-- The shipped index: Seek.Pack's result, in the load-on-demand addon ShyQuest_Words. It's used only when its stamp
-- matches this quest data and game build.
local WORDS = { addon = "ShyQuest_Words" }
local FACTS = { levelOf, sideOf, classOf, flagsOf, itemOf }   -- FactAt, Pack and the shipped file use these positions
local shipped        -- stays loaded, so a dropped index can be read back
local taking         -- the next FACTS column to read from it, or nil

-- Identifies what an index was made from: the data's sizes, the game build and the packed format.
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

-- nil when there's no shipped index, or it's for other data.
local function Shipped()
	if shipped then return shipped end
	local T, name = ns.T, WORDS.addon
	if not T.words and C_AddOns.DoesAddOnExist(name) and not C_AddOns.IsAddOnLoaded(name) then C_AddOns.LoadAddOn(name) end
	local words = T.words
	T.words = nil
	if words and words.stamp == Stamp() then shipped = words end
	return shipped
end

-- Starts an index if there is none. Returns whether it did.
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

-- Turns comma-separated codes (0 to 255) into a string with one byte each.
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

-- For a column with more than 255 different values, which one byte can't hold.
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

-- Set by Prepared before each search. Keep and Rank run once per matching quest, so they read these directly.
local idxAt, levelBytes, levelDict, sideBytes, classBytes
local byCode, byVal = facts.byCode, facts.byVal

-- [shipped] = its fact columns after CodesToBytes, kept so a dropped index loads faster the next time.
local packedFacts = setmetatable({}, { __mode = "k" })

-- Reads one step of the shipped index, or everything when `most` is nil. True when finished.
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

-- One step of building the index: up to `most` quests or P.turn ms. nil does all of it now. True when finished.
local function Make(most)
	if Begin() and most then return false end
	if taking then return Take(most and 1) end
	if sealing then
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

-- The format Take reads.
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

-- Turn runs one step a frame. The callbacks run a frame after the last step, since they usually start a search.
local Turn
local function Tell()
	ticking = false
	if Seek.Ready() then
		Told()
	elseif warming then
		-- The index was dropped and asked for again in between.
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

-- words: [field][id], a field's text. marked: [typed][field][id], Seek.Why's result. parsed: [typed]. nw, nm and np
-- count the entries; each cache is emptied when full.
local whyCache = { words = {}, nw = 0, marked = {}, nm = 0, parsed = {}, np = 0, CAP = 128, PARSED = 32 }
local function ClearWhy()
	for _, t in pairs(whyCache.words) do wipe(t) end
	whyCache.nw = 0
	for _, q in pairs(whyCache.marked) do wipe(q) end
	wipe(whyCache.marked)
	whyCache.nm = 0
end

-- Frees the index. Starts it again at once if someone is still waiting for it.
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

local mine = {}   -- stands in for a quest in L.ForMe, which reads only side and classes
-- The L.Who() (side, race and class) that `yours`, byCode and byVal were filled for.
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
-- L.ForMe for a doc, cached per side and class.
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

-- Works without the index, and doesn't start building it.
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

-- Why.Standing's state by quest. Prepared empties it when the log or your level changed.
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

-- The current search's filters. levels: { neg, ranges = { low, high, ... } }. kinds: { neg, list = { IS entry, ... } }.
local OPEN = 1000   -- a level no quest reaches, for a range without an end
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

-- Order among equal scores: closest to your level, then the lower one. Shy.Search.Text allows 0 to 16383.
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
			-- A range that can't be read ("level:abc") filters nothing.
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

-- The last finished search and the running one: { text = the index searched, typed, query, who = L.Who() }.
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

-- Whether `new` only adds letters or words to `old`. Then every match for `new` is already in the last results.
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

-- Builds the index at once if needed. A Find or Start cancels a search already running.
function Seek.Start(typed)
	local text, query = Prepared(typed)
	local within = last.text == text and last.who == keptFor and Extends(last.typed, last.query, typed, query)
	text:Start(query, Keep, Rank, within)
	running.text, running.typed, running.query = text, typed, query
end

-- nil, nil also means the index was dropped during the search: start it again.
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

function Seek.ByName()
	return index and index:Only("name") or 0
end

function Seek.Listed(id)
	return index ~= nil and index:Score(id) ~= nil
end

function Seek.Field(id)
	if not index then return nil, false end
	return index:Field(id)
end

-- Like Items, but also asks the game for a name the data doesn't have.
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

-- A field's text for a quest, to show in a row. nil when it's empty.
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
