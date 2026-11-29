-- Every quest looked up by its words: its name, what it gives, what it asks for, who gives and takes it, where it
-- starts and what its giver says. The words stand in a Shy.Search.Text, made the first time the finder opens (a
-- little a frame) or a search asks. This adds what a quest is: its level, a dungeon's, how it stands with you.
-- Quests never yours (another side, race or class; not in the game) are left out unless asked for.
--
--   Seek.Find(typed) -> ids, n         quests for what was typed, best first. The list is the index's own: read it
--                                      before the next Find
--   Seek.Asks(typed) -> bool           it asks for more than a name: a field, a filter, not, either, a phrase
--   Seek.Field(id) -> field, all       where the last Find found it best: "name", "gives", "asks", "who", "zone",
--                                      "story" (nil: a filter alone found it); all: every word was found there
--   Seek.Why(id, field, most) -> text  what was found there, as written, cut to about `most` letters round the
--                                      find and lit (|cffffffff); nil where the field is its name
--   Seek.Story(id) -> text, at         its giver's words, the player written in and the finds lit in the accent,
--                                      and how far down the first find stands (0 to 1)
--   Seek.Yours(id) -> bool             a quest the search would list: offered, and for your side, race and class
--   Seek.Warm()                        the index made a little a frame, if it isn't yet
--   Seek.HELP                          what can be typed, in rows for a hover

local ADDON, ns = ...
local D, L = ns.Data, ns.Log
local Search = Shy.Search
local find, sub, gsub, gmatch, match, byte = string.find, string.sub, string.gsub, string.gmatch, string.match, string.byte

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
	slice = 100,    -- quests made a frame while warming
	most = 44,      -- letters said round a find in a row
	gap = "  \194\183  ",
}

Seek.HELP = {
	{ text = "Words find a quest by its name, rewards, giver or what they say" },
	{ text = "reward:bag   level:20-30   zone:westfall", quiet = true },
	{ text = "from:mcbride   is:available   is:dungeon", quiet = true },
	{ text = '"two words"   -not   this|that', quiet = true },
}

local index                     -- the Shy.Search.Text, or nil until made
local ids                       -- every quest to add, in ID order, while it is being made
local made = 0                  -- how many of them are in it
local warming, runs = 0, 0      -- the warming going on, by its number (0: none). A new one or a drop ends the last
local levelOf, sideOf, classOf, flagsOf, itemOf = {}, {}, {}, {}, {}
local yours = {}                -- by quest: whether it is for your side, race and class (they never change), once asked

-- A quest record read in one look, only the fields the index wants (Data.lua's order): its name, level, least level,
-- side, classes, starts, ends, zone, flags and objectives. A record stops at its last field that says something, so
-- the fields it leaves out are added empty first.
local READ = {
	pad = ("^"):rep(20),
	quest = "^([^^]*)%^([^^]*)%^([^^]*)%^[^^]*%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)%^" .. ("[^^]*%^"):rep(9) .. "([^^]*)",
	flags = "^" .. ("[^^]*%^"):rep(9) .. "([^^]*)",
	offer = "^[^^]*%^([^^]*)%^([^^]*)%^([^^]*)%^([^^]*)",
}

-- A quest record's fields up to its objectives (Data.lua's order), into one table reused.
local parts = {}
local function Split(raw, most)
	local n, from = 0, 1
	while n < most do
		local stop = find(raw, "^", from, true)
		n = n + 1
		if not stop then
			parts[n] = sub(raw, from)
			for k = n + 1, most do parts[k] = "" end
			return parts
		end
		parts[n] = sub(raw, from, stop - 1)
		from = stop + 1
	end
	return parts
end

local KIND = { n = "npcs", c = "npcs", k = "npcs", o = "objects", i = "items", s = "items" }

local function ItemName(id)
	return D.Name("items", id) or (data.given and data.given[id]) or nil
end

-- The names a list of tokens ("n234,o31", "c6,k12/13,i750") stands for, added to `out`.
local function Named(tokens, out)
	if tokens == "" then return out end
	for kind, list in gmatch(tokens, "(%a)([%d/:]+)") do
		local of = KIND[kind]
		if of then
			for id in gmatch(list, "%d+") do
				local name = of == "items" and ItemName(tonumber(id)) or D.Name(of, tonumber(id))
				if name and not D.Internal(name) then out[#out + 1] = name end
				-- (A chance after a colon is no ID.)
				if kind ~= "k" then break end
			end
		end
	end
	return out
end

-- "$n", "$c", "$r" and "$g his:her;" as words: the two words kept, the rest gone.
local function Unmarked(text)
	if not find(text, "$", 1, true) then return text end
	return (gsub((gsub(text, "%$[gG]", "")), "%$%a", ""))
end

-- The maps each quest starts on, by name (Data/Starts.lua turned round).
local function StartMaps()
	local out = {}
	for map, list in pairs(data.starts or {}) do
		local info = C_Map.GetMapInfo(map)
		local name = info and info.name
		if name and name ~= "" then
			for digits in gmatch(list, "%d+") do
				local id = tonumber(digits)
				local names = out[id]
				if not names then
					out[id] = { name }
				else
					names[#names + 1] = name
				end
			end
		end
	end
	return out
end

local mapsOf
local texts = {}
local who, asks, names = {}, {}, {}   -- (a quest's names as they are gathered: the same three tables for every quest)
local function AddOne(id)
	local name, level, minLevel, side, classes, starts, ends, zone, flags, goals = match(data.quests[id] .. READ.pad, READ.quest)
	level, minLevel = tonumber(level) or 0, tonumber(minLevel) or 0
	levelOf[id] = level > 0 and level or minLevel
	sideOf[id], classOf[id], flagsOf[id] = side, tonumber(classes), flags
	itemOf[id] = find(starts, "i", 1, true) ~= nil or nil
	wipe(who)
	wipe(asks)
	Named(ends, Named(starts, who))
	Named(goals, asks)
	local zones = mapsOf[id]
	zone = tonumber(zone)
	local area = zone and zone > 0 and C_Map.GetAreaInfo(zone)
	texts.name = name
	local gives
	local offer = data.offers and data.offers[id]
	if offer then
		local items, choices, spell, says = match(offer .. READ.pad, READ.offer)
		wipe(names)
		for item in gmatch(items .. "," .. choices, "(%d+)[^,]*") do
			local itemName = ItemName(tonumber(item))
			if itemName then names[#names + 1] = itemName end
		end
		spell = tonumber(spell)
		local spellName = spell and C_Spell.GetSpellName(spell)
		if spellName then names[#names + 1] = spellName end
		gives = table.concat(names, " \194\183 ")
		if says ~= "" then asks[#asks + 1] = says end
	end
	local story = data.stories and data.stories[id]
	texts.gives = gives
	texts.asks = table.concat(asks, " \194\183 ")
	texts.who = table.concat(who, " \194\183 ")
	-- (The area is most often the map's own name.)
	local same = area and zones and zones[1] == area
	texts.zone = (zones and table.concat(zones, " \194\183 ") or "") .. (area and area ~= "" and not same and (" \194\183 " .. area) or "")
	texts.story = story and Unmarked(story)
	index:Add(id, texts)
end

-- Every quest of the data but those never offered, in ID order.
local function Begin()
	if index then return end
	index = Search.Text(FIELDS)
	mapsOf = StartMaps()
	ids, made = {}, 0
	for id, raw in pairs(data.quests) do
		-- (A record too short to have flags has none.)
		local flags = match(raw, READ.flags)
		if not (flags and find(flags, "h", 1, true)) then ids[#ids + 1] = id end
	end
	table.sort(ids)
end

-- Adds up to `most` more quests (all: nil). Returns true when every one is in.
local function Make(most)
	Begin()
	if not ids then return true end
	local stop = most and math.min(#ids, made + most) or #ids
	for i = made + 1, stop do AddOne(ids[i]) end
	made = stop
	if made < #ids then return false end
	ids, mapsOf = nil, nil
	return true
end

local function Ready()
	warming = 0
	Make(nil)
	return index
end

-- A slice a frame, each asking for the next, until every quest is in or the warming is ended.
local Slice
Slice = Shy.Clocked("ShyQuest search: words", function(run)
	if run ~= warming then return end
	if Make(P.slice) then
		warming = 0
	else
		C_Timer.After(0, function() Slice(run) end)
	end
end)

function Seek.Warm()
	if warming ~= 0 or (index and not ids) then return end
	runs = runs + 1
	warming = runs
	local run = runs
	C_Timer.After(0, function() Slice(run) end)
end

-- Let go of while the finder is shut: made again when it opens.
local function Drop()
	warming = 0
	index, ids, mapsOf, made = nil, nil, nil, 0
	wipe(levelOf)
	wipe(sideOf)
	wipe(classOf)
	wipe(flagsOf)
	wipe(itemOf)
	wipe(yours)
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

function Seek.Yours(id)
	Ready()
	Me()
	return levelOf[id] ~= nil and Mine(id)
end

-- How a quest stands with you (Why.lua's states), kept until the log or the level changes.
local states, statesAt = {}, nil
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

function Seek.Find(typed)
	local text = Ready()
	local query = Search.Parse(typed, NAMES)
	Filters(query)
	local at = L.version .. ":" .. L.stamp
	if statesAt ~= at then
		wipe(states)
		statesAt = at
	end
	me = L.Level() or 1
	Me()
	return text:Find(query, Keep, Rank)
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
		local names = Named(Split(data.quests[id], 20)[20], {})
		return names[1] and table.concat(names, ", ") or nil
	elseif field == "gives" then
		local offer, names = D.Offer(id), {}
		for _, list in ipairs({ offer and offer.choices or {}, offer and offer.items or {} }) do
			for _, each in ipairs(list) do names[#names + 1] = ItemName(each.item) or C_Item.GetItemNameByID(each.item) end
		end
		local spell = offer and offer.spell and C_Spell.GetSpellName(offer.spell)
		if spell then names[#names + 1] = spell end
		return #names > 0 and ("Gives " .. table.concat(names, ", ")) or nil
	elseif field == "who" then
		local f = Split(data.quests[id], 8)
		local from, to = Named(f[7], {}), Named(f[8], {})
		local words = from[1] and ("From " .. table.concat(from, ", ")) or ""
		if to[1] and to[1] ~= from[1] then words = words .. (words ~= "" and ", to " or "To ") .. table.concat(to, ", ") end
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
		return #zones > 0 and ("In " .. table.concat(zones, ", ")) or nil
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

