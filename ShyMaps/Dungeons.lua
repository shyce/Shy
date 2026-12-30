-- Dungeon and raid data for the journal (DungeonWindow.lua): bosses, abilities, loot, sets and quest rewards.
-- Parsed from Data/ on request and merged with what you've recorded yourself (DungeonSeen.lua).
--
-- `map` is an instance map ID. A boss's index is its place in the game's list. The number players see is J.Step.
--   J.List()                 records from Shy.Instances that have boss data
--   J.Book(map)              { map, one = its Shy.Instances record, bosses } or nil. Each boss is
--                            { index, encounter, name, npc, display }, with 0 for an unknown npc or display. listed is
--                            the name in the game's list, if the boss has another in play
--   J.Order(map)             boss indexes in the order you meet them
--   J.Step(map, index)       a boss's number in that order
--   J.Guide(map, index)      what to know about a boss: { kind, rough, where, start, plan }, each may be nil
--   J.KIND                   kind -> its words, like "Summoned"
--   J.Notes(map)             sentences about getting in
--   J.Points(map)            { { kind, name, says, boss, rough, north, west, up } }: places that aren't bosses.
--                            kind: a subject of Shy.Art. boss: the index of the boss it brings out
--   J.Spells(map, index)     { { spell, when, a, b, cues, seen, tip } }. seen: known only from your own fights.
--                            tip: what to do about it
--   J.Met(map, index)        where you met a boss: { north, west, up } if you looted it, and the subzone's name
--   J.Look(map, index)       { display } or { creature } for the 3D model, or nil
--   J.When(row)              when a spell is cast, as text, or nil
--   J.Says(spell)            a spell's description: the game's, else the data's, else ""
--   J.Cues(row)              { { key, words, color, mine } }: how to deal with a spell. mine: your class can do it
--   J.Can(kind)              whether you know a spell that answers "kick", "purge", "M", "C", "D" or "P"
--   J.Loot(map, key)         { { item, chance, source, kills, mine } }, most likely first. key: a boss index or
--                            "trash". source: "forever" (recorded in this game), "seen" (by you, or by the data's
--                            maker) or "classic" (may differ here). mine: you've seen it drop
--   J.Others(map)            { { name, loot } } for creatures with recorded drops that aren't in the boss list
--   J.Sets(map)              item sets with a piece that drops there
--   J.Rewards(quest, carried)   { { item, note, source = "quest" } }. carried: it's in your log, so ask the game first
--   J.Drops(item)            { { map, name, boss, index, chance, source } } or nil. Also T:Drops
--   J.Door(map)              where you last entered: { north, west, up }, or nil
--   J.Search(text)           { { map, boss = index or nil, name, under } }
--   J.ByName(name)           an instance map from its name, with or without "The"
--   J.Wanted(item), J.Want(item, on), J.WantedIn(map)   starred drops
--   J.CREDIT                 the credit to show with recorded drops

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors

local J = {}
ns.Dungeons = J

-- The data's license requires this credit wherever the journal lists its sources. Don't reword it.
J.CREDIT = "Data from ForeverDB.net (https://foreverdb.net)"

local NONE = {}
local books = {}
local data = ns.data or NONE

-- Splits a record. `sep` is one punctuation character.
local function Fields(text, sep)
	local out = {}
	for field in (text .. sep):gmatch("([^%" .. sep .. "]*)%" .. sep) do out[#out + 1] = field end
	return out
end

function J.Book(map)
	local book = books[map]
	if book ~= nil then return book or nil end
	local records = map and data.dungeons and data.dungeons[map]
	local one = Shy.Instances and Shy.Instances.ByMap(map)
	if not (records and one) then
		books[map or 0] = false
		return nil
	end
	book = { map = map, one = one, bosses = {} }
	for index, record in ipairs(records) do
		local f, guide = Fields(record, "^"), J.Guide(map, index)
		local npc, display = tonumber(f[3]) or 0, tonumber(f[4]) or 0
		book.bosses[index] = { index = index, encounter = tonumber(f[1]), name = guide.called or f[2],
			listed = guide.called and f[2] or nil, npc = npc > 0 and npc or guide.npc or 0,
			display = display > 0 and display or guide.display or 0 }
	end
	books[map] = book
	return book
end

function J.Guide(map, index)
	local guide = data.dungeonGuide and data.dungeonGuide[map]
	return guide and guide.bosses and guide.bosses[index] or NONE
end

J.KIND = { summon = "Summoned", optional = "Optional", rare = "Rare", one = "One a run" }

function J.Notes(map)
	local guide = data.dungeonGuide and data.dungeonGuide[map]
	return guide and guide.notes or NONE
end

local points = {}   -- map -> J.Points
function J.Points(map)
	local found = points[map]
	if found then return found end
	found = {}
	local guide = data.dungeonGuide and data.dungeonGuide[map]
	for _, one in ipairs(guide and guide.points or NONE) do
		local place = 0
		for at in one.at:gmatch("[^;]+") do
			local north, west, up = at:match("^([%d.-]+):([%d.-]+):([%d.-]+)$")
			place = place + 1
			if north then
				found[#found + 1] = { kind = one.kind, name = one.name, says = one.says, each = one.each and one.each[place],
					boss = one.boss, rough = one.rough == true, north = tonumber(north), west = tonumber(west), up = tonumber(up) }
			end
		end
	end
	points[map] = found
	return found
end

function J.Order(map)
	local book = J.Book(map)
	if not book then return NONE end
	if not book.order then
		local order, step = {}, {}
		local guide = data.dungeonGuide and data.dungeonGuide[map]
		for said in (guide and guide.order or ""):gmatch("%d+") do
			local index = tonumber(said)
			if book.bosses[index] and not step[index] then
				order[#order + 1] = index
				step[index] = #order
			end
		end
		for index = 1, #book.bosses do
			if not step[index] then
				order[#order + 1] = index
				step[index] = #order
			end
		end
		book.order, book.step = order, step
	end
	return book.order
end

function J.Step(map, index)
	J.Order(map)
	local book = J.Book(map)
	return book and book.step[index] or index
end

-- Doesn't call J.Book: map pins need this list early, and parsing every book takes hundreds of KB.
local list
function J.List()
	if list then return list end
	list = {}
	local records = data.dungeons or NONE
	for _, one in ipairs(Shy.Instances and Shy.Instances.List() or NONE) do
		if records[one.map] then list[#list + 1] = one end
	end
	return list
end

---------------------------------------------------------------------------
-- What a boss does
---------------------------------------------------------------------------
-- Returns your saved record of a boss (DungeonSeen.lua) and its creature ID. Matches by name when the data has no ID.
local function Noted(map, boss)
	local notes = T.db and T.db.seen and T.db.seen[map]
	if not notes then return nil end
	if boss.npc > 0 and notes[boss.npc] then return notes[boss.npc], boss.npc end
	for creature, record in pairs(notes) do
		if record.n == boss.name or (boss.listed and record.n == boss.listed) then return record, creature end
	end
end

function J.Met(map, index)
	local book = J.Book(map)
	local boss = book and book.bosses[index]
	local record = boss and Noted(map, boss)
	if not record then return nil end
	return record.w, record.z
end

-- Returns { { set, pieces = { item }, here = { { row, from } } } }, the set with the most pieces here first.
-- from: the boss's name, or nil for trash.
function J.Sets(map)
	local book = J.Book(map)
	if not (book and data.dungeonSets) then return {} end
	local drops = {}
	local function Take(key, from)
		for _, row in ipairs(J.Loot(map, key)) do
			if not drops[row.item] then drops[row.item] = { row = row, from = from } end
		end
	end
	for index, boss in ipairs(book.bosses) do Take(index, boss.name) end
	Take("trash", nil)
	local out = {}
	for set, text in pairs(data.dungeonSets) do
		local one = { set = set, pieces = {}, here = {} }
		for piece in text:gmatch("%d+") do
			local item = tonumber(piece)
			one.pieces[#one.pieces + 1] = item
			if drops[item] then one.here[#one.here + 1] = drops[item] end
		end
		if #one.here > 0 then out[#out + 1] = one end
	end
	table.sort(out, function(a, b)
		if #a.here ~= #b.here then return #a.here > #b.here end
		return a.set < b.set
	end)
	return out
end

-- when: "t" is every a to b seconds, "h" is below a% health, others are in WHEN.
-- cues: a string of letters, read by J.Cues.
function J.Spells(map, index)
	local text = data.dungeonSpells and data.dungeonSpells[map] and data.dungeonSpells[map][index]
	local out, have = {}, {}
	-- The guide's spells come first: they say what to do.
	for _, does in ipairs(J.Guide(map, index).does or NONE) do
		out[#out + 1] = { spell = does[1], when = "", a = 0, b = 0, cues = does[2], tip = does[3] ~= "" and does[3] or nil }
		have[does[1]] = true
	end
	for _, part in ipairs(text and Fields(text, ";") or NONE) do
		local f = Fields(part, ":")
		local spell = tonumber(f[1])
		if spell and not have[spell] then
			out[#out + 1] = { spell = spell, when = f[2] or "", a = tonumber(f[3]) or 0, b = tonumber(f[4]) or 0, cues = f[5] or "" }
			have[spell] = true
		end
	end
	-- Then casts you've seen that the data doesn't have, most frequent first.
	local book = J.Book(map)
	local record = book and book.bosses[index] and Noted(map, book.bosses[index])
	local seen = {}
	for spell, times in pairs(record and record.s or NONE) do
		if not have[spell] then seen[#seen + 1] = { spell = spell, when = "", a = 0, b = 0, cues = "", seen = true, times = times } end
	end
	table.sort(seen, function(x, y)
		if x.times ~= y.times then return x.times > y.times end
		return x.spell < y.spell
	end)
	for _, row in ipairs(seen) do out[#out + 1] = row end
	return out
end

function J.Look(map, index)
	local book = J.Book(map)
	local boss = book and book.bosses[index]
	if not boss then return nil end
	if boss.display > 0 then return { display = boss.display } end
	local _, creature = Noted(map, boss)
	creature = boss.npc > 0 and boss.npc or creature
	return creature and { creature = creature } or nil
end

local WHEN = {
	p = "On the pull", d = "As it dies", s = "From the start", k = "When you cast",
	l = "When an ally is hurt", b = "Kept up",
}
function J.When(row)
	if row.when == "t" then
		if row.b > row.a and row.a > 0 then return ("Every %d to %d seconds"):format(row.a, row.b) end
		local every = math.max(row.a, row.b)
		if every == 1 then return "Every second" end
		return every > 0 and ("Every %d seconds"):format(every) or "Through the fight"
	elseif row.when == "h" then
		return row.a > 0 and ("Below %d%% health"):format(row.a) or "When it's hurt"
	end
	return WHEN[row.when]
end

function J.Says(spell)
	local says = C_Spell.GetSpellDescription(spell)
	if says and says ~= "" then return says end
	return data.dungeonSays and data.dungeonSays[spell] or ""
end

local can = {}   -- J.Can's cache, cleared when your spells change
function J.Can(kind)
	local known = can[kind]
	if known ~= nil then return known end
	known = false
	for _, spell in ipairs(data.dungeonAnswers and data.dungeonAnswers[kind] or NONE) do
		if C_SpellBook.IsSpellKnown(spell) then
			known = true
			break
		end
	end
	can[kind] = known
	return known
end

local DISPEL = { M = "Magic", C = "Curse", D = "Disease", P = "Poison" }
local HOLDS = { f = "Fears", r = "Roots", x = "Silences", z = "Takes someone out", t = "Stuns", m = "Charms" }
-- What your class can do comes first. "u" means the boss casts it on itself, so a magic effect is purged, not
-- dispelled, and it doesn't hit the group.
function J.Cues(row)
	local out = {}
	local cues = row.cues
	local function Add(key, words, color, mine)
		out[#out + 1] = { key = key, words = words, color = color, mine = mine or false }
	end
	local own = cues:find("u", 1, true) ~= nil
	if cues:find("c", 1, true) then
		local mine = J.Can("kick")
		Add("kick", mine and "Interrupt it" or "Can be interrupted", mine and C.hot or C.text, mine)
	end
	for letter, name in pairs(DISPEL) do
		if cues:find(letter, 1, true) then
			if own then
				local mine = letter == "M" and J.Can("purge")
				Add("purge", mine and "Purge it" or (name .. " on itself"), mine and C.hot or C.text, mine)
			else
				local mine = J.Can(letter)
				Add("dispel", mine and (name .. ": dispel it") or name, mine and C.hot or C.text, mine)
			end
		end
	end
	if cues:find("e", 1, true) then Add("enrage", "Enrages", C.alert) end
	if cues:find("h", 1, true) then Add("heal", "Heals", C.good) end
	if cues:find("n", 1, true) then Add("adds", "Calls help", C.alert) end
	if cues:find("a", 1, true) and not own then Add("area", "Hits an area", C.text) end
	if cues:find("o", 1, true) and not own then Add("dot", "Damage over time", C.text) end
	for letter, words in pairs(HOLDS) do
		if cues:find(letter, 1, true) and not own then Add("hold", words, C.text) end
	end
	table.sort(out, function(x, y)
		if x.mine ~= y.mine then return x.mine end
		return x.words < y.words
	end)
	return out
end

---------------------------------------------------------------------------
-- What drops
---------------------------------------------------------------------------
local RANK = { forever = 3, seen = 2, classic = 1 }   -- which source's drop chance to show when several have one
function J.Loot(map, key)
	local rows, by = {}, {}
	local function Add(item, chance, source, kills)
		local row = by[item]
		if not row then
			row = { item = item }
			by[item] = row
			rows[#rows + 1] = row
		end
		if not row.source or RANK[source] > RANK[row.source] then
			row.chance, row.source, row.kills = chance, source, kills
		end
		return row
	end
	local seen = data.dungeonSeen and data.dungeonSeen[map]
	local text = seen and seen[key]
	for _, part in ipairs(text and Fields(text, ";") or NONE) do
		local f = Fields(part, ":")
		local item = tonumber(f[1])
		if item then Add(item, tonumber(f[2]), "forever", tonumber(f[3])) end
	end
	local ours = data.dungeonLoot and data.dungeonLoot[map]
	text = ours and ours[key]
	for _, part in ipairs(text and Fields(text, ";") or NONE) do
		local f = Fields(part, ":")
		local item = tonumber(f[1])
		if item then Add(item, tonumber(f[2]), f[3] == "s" and "seen" or "classic", tonumber(f[4])) end
	end
	-- Your own loot adds a row only for an item no source has. Otherwise it just marks the row.
	local book = J.Book(map)
	local boss = book and type(key) == "number" and book.bosses[key]
	local record = boss and Noted(map, boss)
	if record and (record.k or 0) > 0 then
		for item, times in pairs(record.i or NONE) do
			local row = by[item] or Add(item, 100 * times / record.k, "seen", record.k)
			row.mine = true
		end
	end
	for _, row in ipairs(rows) do
		if row.chance and row.chance <= 0 then row.chance = nil end
	end
	table.sort(rows, function(x, y)
		local cx, cy = x.chance or -1, y.chance or -1
		if cx ~= cy then return cx > cy end
		return x.item < y.item
	end)
	return rows
end

function J.Rewards(quest, carried)
	local out = {}
	local function Add(item, note)
		if item then out[#out + 1] = { item = item, note = note, source = "quest" } end
	end
	if carried then
		for i = 1, GetNumQuestLogChoices(quest, true) do
			local link = GetQuestLogItemLink("choice", i, quest)
			Add(link and tonumber(link:match("item:(%d+)")), "Choose one")
		end
		for i = 1, GetNumQuestLogRewards(quest) do
			local link = GetQuestLogItemLink("reward", i, quest)
			Add(link and tonumber(link:match("item:(%d+)")), "You get")
		end
		if #out > 0 then return out end
	end
	-- Classic's rewards: "c" for a choice, "g" for given, each followed by the item ID.
	local text = data.dungeonRewards and data.dungeonRewards[quest]
	for kind, item in (text or ""):gmatch("([cg])(%d+)") do
		Add(tonumber(item), kind == "c" and "Choose one" or "You get")
	end
	return out
end

function J.Others(map)
	local seen = data.dungeonSeen and data.dungeonSeen[map]
	local out = {}
	for _, other in ipairs(seen and seen.others or NONE) do
		local rows = {}
		for _, part in ipairs(Fields(other[2], ";")) do
			local f = Fields(part, ":")
			local item = tonumber(f[1])
			if item then rows[#rows + 1] = { item = item, chance = tonumber(f[2]), source = "forever", kills = tonumber(f[3]) } end
		end
		out[#out + 1] = { name = other[1], loot = rows }
	end
	return out
end

function J.Door(map)
	local doors = T.db and T.db.doors
	return doors and doors[map]
end

-- J.Drops runs for every item tooltip, so it searches the raw drop strings instead of building loot tables.
local where, whereCount = {}, 0   -- item -> its drops, or false for none
local WHERE_MOST = 1024      -- items kept before the cache resets
local SEMICOLON, COLON, BYTE_S = 59, 58, 115

-- Finds an item in a drop string (item:chance:source;...) without creating tables. isSeen: the string is from
-- dungeonSeen, where the third field is kills instead of a source. Returns found, chance, source.
local function FindDrop(text, idStr, isSeen)
	if not text then return false end
	local at = 1
	while true do
		local s, e = text:find(idStr, at, true)
		if not s then return false end
		if s == 1 or text:byte(s - 1) == SEMICOLON then
			local nb = text:byte(e + 1)
			if nb == nil or nb == SEMICOLON or nb == COLON then
				if nb ~= COLON then
					return true, nil, isSeen and "forever" or "classic"
				end
				local semi = text:find(";", e + 2, true) or (#text + 1)
				local c2 = text:find(":", e + 2, true)
				if c2 and c2 >= semi then c2 = nil end
				local chance = tonumber(text:sub(e + 2, (c2 or semi) - 1))
				local source
				if isSeen then
					source = "forever"
				else
					source = (c2 and text:byte(c2 + 1) == BYTE_S) and "seen" or "classic"
				end
				return true, chance, source
			end
		end
		at = e + 1
	end
end

local function NotesHaveItem(mapNotes, item)
	if not mapNotes then return false end
	for _, record in pairs(mapNotes) do
		if (record.k or 0) > 0 and record.i and record.i[item] then return true end
	end
	return false
end

-- Reads the name from a raw boss record (encounter^name^...).
local function BossName(record)
	if not record then return nil end
	local a = record:find("^", 1, true)
	if not a then return nil end
	local b = record:find("^", a + 1, true)
	return b and record:sub(a + 1, b - 1) or record:sub(a + 1)
end

-- An instance's name. Before the list is built, it's read from the raw data so a tooltip doesn't parse every instance.
local instNames = {}
local function InstanceName(map)
	if list then
		local one = Shy.Instances and Shy.Instances.ByMap(map)
		return one and one.name or nil
	end
	local cached = instNames[map]
	if cached ~= nil then return cached or nil end
	local raw = Shy.InstanceData
	if not raw then
		local one = Shy.Instances and Shy.Instances.ByMap(map)
		cached = one and one.name or false
		instNames[map] = cached
		return cached or nil
	end
	local prefix = tostring(map) .. "^"
	local plen = #prefix
	cached = false
	for i = 1, #raw do
		local rec = raw[i]
		if rec:sub(1, plen) == prefix then
			local b = rec:find("^", plen + 1, true)
			cached = b and rec:sub(plen + 1, b - 1) or rec:sub(plen + 1)
			break
		end
	end
	instNames[map] = cached
	return cached or nil
end

-- Every place an item drops, or nil. Picks a source the same way as J.Loot.
local function Lookup(item)
	local idStr, found = tostring(item), nil
	local seen, ours, records = data.dungeonSeen or NONE, data.dungeonLoot or NONE, data.dungeons or NONE
	local notes = T.db and T.db.seen
	for map, mapRecords in pairs(records) do
		local count = #mapRecords
		local theirs, mine = seen[map], ours[map]
		local mapNotes = notes and notes[map]
		local notedItem = NotesHaveItem(mapNotes, item)
		local book, instName
		for index = 1, count + 1 do
			local key = index <= count and index or "trash"
			local hit1, chance1, src1 = FindDrop(theirs and theirs[key], idStr, true)
			local hit2, chance2, src2 = FindDrop(mine and mine[key], idStr, false)
			local chance, source
			if hit1 then chance, source = chance1, src1 end
			if hit2 and (not source or RANK[src2] > RANK[source]) then chance, source = chance2, src2 end
			local bossName
			if not source and notedItem and index <= count then
				book = book or J.Book(map)
				local boss = book and book.bosses[index]
				if boss then
					local record = Noted(map, boss)
					if record and (record.k or 0) > 0 and record.i and record.i[item] then
						chance, source, bossName = 100 * record.i[item] / record.k, "seen", boss.name
					end
				end
			elseif source and index <= count then
				bossName = J.Guide(map, index).called or BossName(mapRecords[index])
			end
			if source then
				if instName == nil then instName = InstanceName(map) or false end
				if instName then
					if chance and chance <= 0 then chance = nil end
					found = found or {}
					found[#found + 1] = { map = map, name = instName, boss = bossName, index = bossName and index or nil,
						chance = chance, source = source }
				end
			end
		end
	end
	return found
end

function J.Drops(item)
	if not item then return nil end
	local kept = where[item]
	if kept == nil then
		if whereCount >= WHERE_MOST then
			wipe(where)
			whereCount = 0
		end
		kept = Lookup(item) or false
		where[item] = kept
		whereCount = whereCount + 1
	end
	return kept or nil
end
local function Forget()
	wipe(where)
	whereCount = 0
end
-- The cached answers include your own loot.
Shy:On("SHY_MAPS_SEEN", Forget)
if Shy.Memory then Shy.Memory.Cache("dungeons: where items drop", Forget, function() return whereCount end) end

---------------------------------------------------------------------------
-- Search and starred drops
---------------------------------------------------------------------------
local function Plain(name)
	return (name or ""):lower():gsub("^the%s+", "")
end

local named   -- plain name -> instance map
function J.ByName(name)
	if not named then
		named = {}
		for _, one in ipairs(J.List()) do named[Plain(one.name)] = one.map end
	end
	return named[Plain(name)]
end

function J.Search(text)
	local out = {}
	text = strtrim(text or ""):lower()
	if text == "" then return out end
	for _, one in ipairs(J.List()) do
		if one.name:lower():find(text, 1, true) then
			out[#out + 1] = { map = one.map, name = one.name, under = one.kind == "raid" and "Raid" or "Dungeon" }
		end
		for index, boss in ipairs(J.Book(one.map).bosses) do
			if boss.name:lower():find(text, 1, true) or (boss.listed and boss.listed:lower():find(text, 1, true)) then
				out[#out + 1] = { map = one.map, boss = index, name = boss.name, under = one.name }
			end
		end
	end
	return out
end

function J.Wanted(item)
	return T.db ~= nil and T.db.want[item] == true
end

function J.Want(item, on)
	T.db.want[item] = on and true or nil
	Shy:Fire("SHY_MAPS_WANT", item, on and true or false)
end

-- Returns { { item, boss, index } } for one dungeon. boss (a name) and index are nil when it drops from trash.
function J.WantedIn(map)
	local out = {}
	if not (T.db and next(T.db.want)) then return out end
	for item in pairs(T.db.want) do
		for _, drop in ipairs(J.Drops(item) or NONE) do
			if drop.map == map then
				out[#out + 1] = { item = item, boss = drop.boss, index = drop.index }
				break
			end
		end
	end
	table.sort(out, function(x, y) return x.item < y.item end)
	return out
end

Shy:On("SHY_SPELLS", function() wipe(can) end)
