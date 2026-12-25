-- The class trainer as a stop, when there are spells to learn. The player does the buying.
--   Spells due: the spellbook's FutureSpell entries whose level is reached. If it has none, the list saved at the
--     last trainer visit (Since). Spells already known are left out (Have).
--   Prices: no client table has them. They are read from the trainer's window and saved per account
--     (T.db.trainers), so they aren't known before the first visit.
--   Some future spells come from class quests and are never sold. The saved list is complete up to level `upTo`
--     (one per account, one per character in Mine), so a due spell up to that level that isn't in it is ignored.
--   Trainers in the starting areas stop at level 6 or 8, so Train.Teaches checks who teaches what.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R = ns.Data, ns.World, ns.Log, ns.Route
local UI = Shy.UI

local Train = {}
ns.Train = Train

T.defaults.train = { on = true }
T.defaults.trainers = {}             -- class -> { upTo, spells = { ["Rend|Rank 2"] = { level, copper } } }
T.keep.trainers = true               -- per account, not per profile
T.defaults.taught = {}               -- npc -> { levels = "1,4,6", whole, cap }, see Note
T.keep.taught = true

local LISTED = 1500          -- yards: within this, a trainer gets a row even off the route
local WORTH = 1200           -- yards of detour new spells are worth (R.Passing), about the walk across a city
local CITY = 2000            -- yards: a map narrower than this is a city
local AT_GATES = 800         -- yards: this close to a city's trainer, use the straight line
local WALK = 7               -- yards a second on foot. Route.lua uses the same
local MOST_NAMED = 4         -- spells named in the tooltip before "and N more"
local MOST_SHOWN = 6         -- spells listed in the card's hover

-- Work's last result, see Train.Waiting.
local waiting
-- Work can pause partway (Shy.HubTurn) and run again meanwhile. workGen: an event arrived since it began, so stay
-- stale. inWork: the scratch tables are in use, so the second run makes new ones.
local stale, workGen, inWork = true, 0, false
local tidyDirty, tidySpells, tidyCount = true, nil, 0
local tidyBare, scratchNeed, scratchHave, havePool = {}, {}, {}, {}

local function Class()
	local _, token = UnitClass("player")
	return token
end

-- The NPC title of the player's class trainers, as in "Warrior Trainer".
local function Title()
	local class = Class()
	return class and (class:sub(1, 1) .. class:sub(2):lower() .. " Trainer") or nil
end

-- What the last visit showed, per character:
--   open      entries for sale, by Key
--   blocked   entries whose level is reached but that aren't sold, until a class quest is turned in
--   visited   the player's level then
--   skip      the level at which the player chose "not now"
--   upTo      up to this level, the saved list has every spell sold that this character hadn't learned
local function Mine()
	local mine = ns.char.train
	if not mine then
		mine = { blocked = {}, open = {} }
		ns.char.train = mine
	end
	return mine
end

local function Prices()
	local all = T.db.trainers
	local class = Class() or "?"
	if not all[class] then all[class] = { spells = {} } end
	return all[class]
end

local function Key(name, rank)
	return (name or "") .. "|" .. (rank or "")
end

-- A spell's key and entry on the saved list. The spellbook may give no rank, so then match by level.
local function ListedBy(known, name, rank, level)
	local key = Key(name, rank)
	if known.spells[key] then return key, known.spells[key] end
	if rank == "" or rank == nil then
		local head = (name or "") .. "|"
		for other, entry in pairs(known.spells) do
			if entry[1] == level and other:sub(1, #head) == head then return other, entry end
		end
	end
end

local function Listed(known, spell)
	return ListedBy(known, spell.name, spell.rank, spell.level)
end

-- Reads the spellbook's future spells. Returns how many there are, 1 if the saved list has any of them (else 0),
-- and those whose level is reached. Without `needMatch` the second is always 0.
local function Book(known, needMatch)
	local level, listed, matched, due = UnitLevel("player"), 0, 0, {}
	local bank, future = Enum.SpellBookSpellBank.Player, Enum.SpellBookItemType.FutureSpell
	local general = Enum.SpellBookSkillLineIndex.General
	local slots = 0
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		-- Skip the general tab, guild perks and off-spec lines.
		if info and line ~= general and not info.isGuild and not info.offSpecID then
			for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				slots = slots + 1
				if slots % 16 == 0 and Shy.HubTurn then Shy.HubTurn() end
				local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
				if item and item.itemType == future and not item.isOffSpec then
					local spellLevel = C_SpellBook.GetSpellBookItemLevelLearned(slot, bank) or 0
					local rank = item.subName or ""
					listed = listed + 1
					if needMatch and matched == 0 and ListedBy(known, item.name, rank, spellLevel) then
						matched = 1
					end
					if spellLevel > 0 and spellLevel <= level then
						due[#due + 1] = { name = item.name, rank = rank, id = item.spellID, level = spellLevel }
					end
				end
			end
		end
	end
	return listed, matched, due
end

-- The highest rank known of each spell in `need`: name -> { level, rank }. reuse: fill the shared scratch tables.
local function Have(need, reuse)
	local have = reuse and wipe(scratchHave) or {}
	local bank, spellType = Enum.SpellBookSpellBank.Player, Enum.SpellBookItemType.Spell
	local slots, poolAt = 0, 0
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if info then
			for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				slots = slots + 1
				if slots % 16 == 0 and Shy.HubTurn then Shy.HubTurn() end
				local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
				local name = item and item.itemType == spellType and item.name
				if name and not issecretvalue(name) and need[name] then
					local mine = have[name]
					if not mine then
						if reuse then
							poolAt = poolAt + 1
							mine = havePool[poolAt]
							if not mine then
								mine = { level = 0, rank = 0 }
								havePool[poolAt] = mine
							else
								mine.level, mine.rank = 0, 0
							end
						else
							mine = { level = 0, rank = 0 }
						end
						have[name] = mine
					end
					-- The slot can give the first rank's level, so take the higher of the two.
					local id = item.spellID
					local learned = C_SpellBook.GetSpellBookItemLevelLearned(slot, bank) or 0
					local spellLevel = id and not issecretvalue(id) and C_Spell.GetSpellLevelLearned(id) or 0
					if learned > mine.level then mine.level = learned end
					if spellLevel > mine.level then mine.level = spellLevel end
					local sub = item.subName
					if sub and sub ~= "" then
						local rank = tonumber(sub:match("%d+")) or 0
						if rank > mine.rank then mine.rank = rank end
					end
				end
			end
		end
	end
	return have
end

-- Compares ranks, then levels. With neither, having the name is enough.
local function Knows(have, spell)
	local mine = have[spell.name]
	if not mine then return false end
	local rank = tonumber((spell.rank or ""):match("%d+"))
	if rank and mine.rank >= rank then return true end
	if mine.level > 0 then return mine.level >= (spell.level or 0) end
	return rank == nil
end

-- The trainer window can list a spell a moment before its rank loads, so an entry without a rank gets saved. This
-- drops it once the same spell and level is saved with a rank. 124 is "|", so such a key ends in it.
local function Tidy(known)
	local spells = known.spells
	local n, any = 0, false
	wipe(tidyBare)
	for key, entry in pairs(spells) do
		n = n + 1
		if key:byte(-1) == 124 then
			tidyBare[key] = entry
			any = true
		end
	end
	if not any then
		tidyDirty, tidySpells, tidyCount = false, spells, n
		return
	end
	if not tidyDirty and tidySpells == spells and n == tidyCount then return end
	for key, entry in pairs(spells) do
		if key:byte(-1) ~= 124 then
			local bar = key:find("|", 1, true)
			if bar then
				local bareKey = key:sub(1, bar)
				local bareEntry = tidyBare[bareKey]
				if bareEntry and bareEntry[1] == entry[1] then
					spells[bareKey] = nil
					tidyBare[bareKey] = nil
					n = n - 1
					if next(tidyBare) == nil then break end
				end
			end
		end
	end
	tidyDirty, tidySpells, tidyCount = false, spells, n
end

-- Spells due by the saved list: what was still for sale at the last visit, plus the levels gained since.
local function Since(known, mine)
	local due = {}
	if not mine.visited then return due end
	local level = UnitLevel("player")
	for key, entry in pairs(known.spells) do
		if mine.open[key] or (entry[1] > mine.visited and entry[1] <= level) then
			local name, rank = key:match("^(.-)|(.*)$")
			due[#due + 1] = { name = name, rank = rank, level = entry[1] }
		end
	end
	return due
end

local function SortDue(a, b)
	if a.level ~= b.level then return a.level > b.level end
	return a.name < b.name
end

local function Work()
	Train.workedLevel = UnitLevel("player")
	local gen = workGen
	local reuse = not inWork
	if reuse then inWork = true end
	if not Class() or not ns.char then
		if reuse then inWork = false end
		waiting = nil
		if workGen == gen then stale = false end
		return
	end
	local known, mine = Prices(), Mine()
	Tidy(known)
	local upTo = math.max(known.upTo or 0, mine.upTo or 0)
	local listed, matched, found = Book(known, upTo > 0)
	local from = "book"
	if listed == 0 then found, from = Since(known, mine), "trainer" end
	if #found == 0 then
		if reuse then inWork = false end
		waiting = nil
		if workGen == gen then stale = false end
		return
	end
	local need = reuse and wipe(scratchNeed) or {}
	for i = 1, #found do
		local name = found[i].name
		if name then need[name] = true end
	end
	-- Up to upTo, a spell missing from the saved list isn't sold.
	local strict = from == "book" and matched > 0
	local have = Have(need, reuse)
	local due, cost, names = {}, 0, {}
	for _, spell in ipairs(found) do
		local key, entry = Listed(known, spell)
		local sold = entry or not strict or spell.level > upTo
		if sold and not (key and mine.blocked[key]) and not Knows(have, spell) then
			due[#due + 1] = spell
			spell.cost = entry and entry[2] or nil
			-- One unknown price makes the total nil.
			if cost then cost = entry and cost + entry[2] or nil end
		end
	end
	if reuse then inWork = false end
	if #due == 0 then
		waiting = nil
		if workGen == gen then stale = false end
		return
	end
	table.sort(due, SortDue)
	for i, spell in ipairs(due) do
		names[i] = (spell.rank and spell.rank ~= "") and ("%s (%s)"):format(spell.name, spell.rank) or spell.name
	end
	waiting = { count = #due, cost = cost, names = names, from = from, spells = due }
	if workGen == gen then stale = false end
end

-- The spells due now, or nil: { count, cost (copper, nil if unknown), names, from ("book" or "trainer"), spells }.
-- See T:Training for `spells`.
function Train.Waiting()
	if stale or Train.workedLevel ~= UnitLevel("player") then Work() end
	return waiting
end

-- For other addons: the spells due now, or nil. Each is { name, rank, level, id, cost }. id is nil for one from the
-- saved list, cost is nil while the price isn't known.
function T:Training()
	local due = Train.Waiting()
	return due and due.spells or nil
end

-- Copper other errands shouldn't spend: the price of the spells due now, plus the next level's once the player is
-- SOON of the way there.
Train.SOON = 0.5   -- share of the level's XP
function Train.Reserve()
	local due = Train.Waiting()
	local keep = due and due.cost or 0
	if not Class() then return keep end
	local level, most = UnitLevel("player"), UnitXPMax("player") or 0
	if most > 0 and (UnitXP("player") or 0) / most >= Train.SOON then
		for _, entry in pairs(Prices().spells) do
			if entry[1] == level + 1 then keep = keep + (entry[2] or 0) end
		end
	end
	return keep
end

-- "1,4,6" as a set. Cached: there are few lists and they're read often.
local sets = {}
local function Levels(text)
	text = text or ""
	local set = sets[text]
	if not set then
		set = {}
		for level in text:gmatch("%d+") do set[tonumber(level)] = true end
		sets[text] = set
	end
	return set
end

-- Whether a class trainer teaches the spells learned at `level`: by what its window showed (Note), then by the
-- data. A trainer with neither is assumed to teach every level.
function Train.Teaches(id, level)
	local seen = T.db.taught[id]
	if seen then
		local shown = Levels(seen.levels)
		if seen.whole or shown[level] then return shown[level] == true end
		if seen.cap and level > seen.cap then return false end
	end
	local set = D.Teaches(id)
	return not set or set[level] == true
end

-- Saves which levels a trainer teaches.
--   shown   set of the levels in its window
--   whole   every filter was on, so the list is complete
--   open    every spell not yet learned was listed, so it teaches nothing above the highest one (saved as `cap`)
--   level   the player's level
local function Note(id, shown, whole, open, level)
	local seen = T.db.taught[id] or {}
	if not whole then
		for old in pairs(Levels(seen.levels)) do shown[old] = true end
	end
	local levels, top = {}, 0
	for at in pairs(shown) do
		levels[#levels + 1] = at
		top = math.max(top, at)
	end
	table.sort(levels)
	seen.levels, seen.whole = table.concat(levels, ","), (whole or seen.whole) or nil
	if seen.whole then
		seen.cap = nil
	elseif open then
		seen.cap = math.min(seen.cap or math.huge, math.max(top, level))
	end
	T.db.taught[id] = seen
end

-- { city, point }: whether the map is a city, and its flight point (false for none). No client table says which maps
-- are cities, so it goes by width. The widest city is 1,740 yards across, the narrowest zone 2,300.
local towns = {}
local function Town(map)
	local town = towns[map]
	if town == nil then
		local continent, north, west = W.ToWorld(map, 0, 0)
		local _, south, east = W.ToWorld(map, 9999, 9999)
		if not continent or not south then return nil end
		town = { city = math.abs(west - east) < CITY, point = false }
		for _, point in ipairs(town.city and R.FlightPoints() or {}) do
			if point.continent == continent and point.north <= north and point.north >= south and point.west <= west and point.west >= east then
				town.point = point
			end
		end
		towns[map] = town
	end
	return town
end

-- Reach: seconds to a trainer, or nil when it can't be told.
--   On the player's map: the straight line on foot.
--   In another city: to the city's flight point (R.Travel), then on foot. Near the gates, just on foot.
--   In another zone: only if the ground between is known (W.Walked). There can be mountains in the straight line.
-- Shy.Way.Paced turns seconds at WALK into the character's pace, as R.Travel already does.
-- Journeys are slow to work out and a class has dozens of trainers, so they're cached until the player moves MOVED
-- yards or Stamp changes. Only settled answers are kept.
local MOVED = 150            -- yards
local reached, reachedCount = {}, 0   -- "map:x:y" -> { stamp, north, west, seconds (false: none) }

-- Changes with the map, the flights known and the pace.
local function Stamp()
	local count = 0
	for _ in pairs(Shy.Way.Flights()) do count = count + 1 end
	return ("%s:%d:%s"):format(tostring(W.map), count, tostring((Shy.Way.Pace())))
end

-- The seconds (or nil), and whether that answer is final. It isn't while paths are still being worked out.
local function Journey(map, x, y, town)
	local _, north, west = W.ToWorld(map, x, y)
	if not town or not town.city then
		local _, known, sure = W.Walked(W.continent, W.north, W.west, north, west)
		if not known then return nil, sure end
		local seconds, _, settled = R.Travel(W.continent, W.north, W.west, north, west)
		return seconds, settled
	end
	local point = town.point
	if not point then
		local seconds, _, settled = R.Travel(W.continent, W.north, W.west, north, west)
		return seconds, settled
	end
	local seconds, _, settled = R.Travel(W.continent, W.north, W.west, point.north, point.west)
	return seconds + Shy.Way.Paced(W.Between(point.north, point.west, north, west) / WALK), settled
end

local function Reach(map, x, y, yards, stamp)
	if map == W.map then return Shy.Way.Paced(yards / WALK) end
	local town = Town(map)
	if town and town.city and yards <= AT_GATES then return Shy.Way.Paced(yards / WALK) end
	local key = ("%s:%s:%s"):format(map, x, y)
	local kept = reached[key]
	if kept and kept.stamp == stamp and W.Between(kept.north, kept.west, W.north, W.west) <= MOVED then
		return kept.seconds or nil
	end
	local seconds, settled = Journey(map, x, y, town)
	if settled then
		if not kept then
			if reachedCount >= 500 then
				wipe(reached)
				reachedCount = 0
			end
			reachedCount = reachedCount + 1
		end
		reached[key] = { stamp = stamp, north = W.north, west = W.west, seconds = seconds or false }
	end
	return seconds
end
if Shy.Memory then
	Shy.Memory.Cache("Quest trainers: the way to each", function()
		wipe(reached)
		reachedCount = 0
	end, function() return reachedCount end)
end

-- The trainer reached soonest: { npc, map, x, y, yards, seconds, spells }. If no time is known for any, the nearest
-- in a straight line, without `seconds`. nil for none.
--   title   the NPC title to look for (nil: the player's class trainer)
--   ids     look among these NPCs instead
--   due     Train.Waiting's spells. Only trainers that teach some of them count, and those that teach all come
--           first. `spells` is the ones it teaches.
function Train.Nearest(title, ids, due)
	title = title or Title()
	local best, nearest = {}, {}     -- keyed by whether it teaches every spell due
	local stamp = Stamp()
	for _, id in ipairs(ids or (title and D.Town(nil, title)) or {}) do
		local npc = D.Npc(id)
		local spells = due and {}
		for _, spell in ipairs(due or {}) do
			if Train.Teaches(id, spell.level) then spells[#spells + 1] = spell end
		end
		local all = not due or #spells == #due
		if npc and L.Friendly(npc) and (not due or #spells > 0) then
			local map, x, y, yards, dungeon = W.Nearest(npc.places)
			if map and yards and not dungeon then
				local at = { npc = npc, map = map, x = x, y = y, yards = yards, spells = spells }
				if not nearest[all] or yards < nearest[all].yards then nearest[all] = at end
				local seconds = Reach(map, x, y, yards, stamp)
				if seconds and (not best[all] or seconds < best[all].seconds) then
					best[all] = { npc = npc, map = map, x = x, y = y, yards = yards, seconds = seconds, spells = spells }
				end
			end
		end
	end
	return best[true] or nearest[true] or best[false] or nearest[false]
end

local function Coins(copper)
	return UI.Money(copper, false, 11)
end

-- The errand (R.AddErrand), or nil.
local function Find(lead)
	local weighs = ns.Weighed("train")
	if not T.db.train.on then return nil end
	local waiting = Train.Waiting()
	local level = UnitLevel("player")
	if not waiting or (Mine().skip or 0) >= level then return nil end
	local at = Train.Nearest(nil, nil, waiting.spells)
	if not at then return nil end
	-- Only what this trainer teaches. cost is nil if any price is unknown.
	local due = { count = #at.spells, cost = 0, names = {}, spells = at.spells }
	for i, spell in ipairs(at.spells) do
		due.names[i] = (spell.rank and spell.rank ~= "") and ("%s (%s)"):format(spell.name, spell.rank) or spell.name
		if due.cost then due.cost = spell.cost and due.cost + spell.cost or nil end
	end
	-- Refreshes this errand when the player's money crosses the price. Route.lua greys the row below it.
	if due.cost and due.cost > 0 then weighs[1] = due.cost end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	local passing = not busy and R.Passing("train", at.map, at.x, at.y, lead, nil, WORTH, true)
	if not passing and at.yards > LISTED then return nil end
	local lines = { at.npc.name }
	if due.cost and due.cost > 0 then lines[2] = "Costs " .. Coins(due.cost) end
	return {
		title = ("Train: %d new spell%s"):format(due.count, due.count == 1 and "" or "s"),
		lines = lines,
		caption = ("LEVEL %d  \194\183  YOUR TRAINER"):format(level),
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "train",
		first = passing or nil,
		cost = due.cost,
		hover = function()
			local rows = {}
			for i = 1, math.min(MOST_SHOWN, #due.spells) do
				local spell = due.spells[i]
				rows[i] = { icon = spell.id and C_Spell.GetSpellTexture(spell.id) or nil, glyph = "book", text = due.names[i],
					right = spell.cost and spell.cost > 0 and Coins(spell.cost) or nil }
			end
			if #due.spells > MOST_SHOWN then
				rows[#rows + 1] = { glyph = "note", quiet = true, text = ("and %d more"):format(#due.spells - MOST_SHOWN) }
			end
			local sections = { { title = "To learn", rows = rows } }
			if due.cost and due.cost > 0 then
				sections[2] = { title = "Costs", rows = { { glyph = "coin", tint = UI.colors.alert, text = Coins(due.cost),
					right = "of your " .. Coins(Shy.Money()), rightColor = UI.colors.dim } } }
			else
				sections[2] = { title = "Costs", rows = { { glyph = "note", quiet = true, text = "Known after you visit a trainer" } } }
			end
			return sections
		end,
		tip = function(tip)
			for i = 1, math.min(MOST_NAMED, #due.names) do tip:AddLine(due.names[i], 1, 1, 1) end
			if #due.names > MOST_NAMED then tip:AddLine(("and %d more"):format(#due.names - MOST_NAMED), 0.6, 0.6, 0.6) end
			if not due.cost then tip:AddLine("Costs show after you visit a trainer.", 0.6, 0.6, 0.6, true) end
		end,
		menu = function(root)
			ns.NotNow(root, "until next level", function()
				Mine().skip = UnitLevel("player")
				ns.Refresh()
			end)
		end,
	}
end

-- Whether the open trainer window is the player's class trainer, and the NPC's ID. Weapon masters and riding trainers
-- have the same trainer type, so it goes by the NPC's title.
local function AtMine()
	if C_Trainer.GetTrainerType() ~= Enum.TrainerType.General or IsTradeskillTrainer() then return false end
	local guid = UnitGUID("npc")
	local id = guid and not issecretvalue(guid) and tonumber((select(6, strsplit("-", guid))))
	local npc = id and D.Npc(id)
	-- An NPC the data doesn't have is assumed to be the class trainer.
	return not (npc and npc.title) or npc.title == Title(), id
end

-- Saves the class trainer's prices, and what this character can and can't buy.
local function Read()
	local ours, id = AtMine()
	if not ours then return end
	local known, mine, level = Prices(), Mine(), UnitLevel("player")
	mine.open, mine.blocked, mine.visited = {}, {}, level
	-- The window's filters decide what it lists: "available" can be learned now, "unavailable" can't yet, "used" is
	-- already known.
	local open = GetTrainerServiceTypeFilter("available") == true and GetTrainerServiceTypeFilter("unavailable") == true
	local whole = open and GetTrainerServiceTypeFilter("used") == true
	local shown, top = {}, 0
	for index = 1, GetNumTrainerServices() do
		local name, kind, _, needs, rank = GetTrainerServiceInfo(index)
		if name and (kind == "available" or kind == "unavailable" or kind == "used") then
			if needs and needs > 0 then
				shown[needs] = true
				top = math.max(top, needs)
			end
			local key = Key(name, rank)
			local cost = GetTrainerServiceCost(index) or 0
			-- A learned spell may report no price, so keep the saved one.
			if kind ~= "used" or not known.spells[key] then
				known.spells[key] = { needs or 0, cost }
				tidyDirty = true
			end
			if kind == "available" then
				mine.open[key] = true
			elseif kind == "unavailable" and (needs or 0) <= level then
				mine.blocked[key] = true
			end
		end
	end
	-- With "used" off, only spells this character knows are hidden. The list is still full for this character, but not
	-- for others of the class.
	if open then mine.upTo = math.max(mine.upTo or 0, top) end
	if whole then known.upTo = math.max(known.upTo or 0, top) end
	if id then Note(id, shown, whole, open, level) end
end

local shown = false          -- a trainer's window is open
-- PLAYER_LEVEL_CHANGED, because UnitLevel is still the old level during PLAYER_LEVEL_UP.
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_CHANGED", "QUEST_TURNED_IN",
	"TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_SERVICE_INFO_NAME_UPDATE", "TRAINER_CLOSED" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
events:SetScript("OnEvent", function(_, event, id)
	if not ns.char then return end
	if event == "TRAINER_CLOSED" then
		shown = false
	elseif event == "TRAINER_SERVICE_INFO_NAME_UPDATE" then
		-- A rank loaded late. It can also arrive after the window closed, when there is nothing to read.
		if not shown then return end
		Read()
	elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
		if event == "TRAINER_SHOW" then shown = true end
		Read()
	elseif event == "QUEST_TURNED_IN" then
		-- A class quest turn-in may unlock a blocked spell.
		local quest = id and D.Quest(id)
		if not (quest and quest.classes) then return end
		Mine().blocked = {}
	end
	stale, workGen = true, workGen + 1
	ns.RefreshErrands()
end)
Shy:On("SHY_SPELLS", function()
	stale, workGen = true, workGen + 1
	if ns.char then ns.RefreshErrands() end
end)

ns.CardSwitch("town", function(root)
	root:CreateCheckbox("Class trainer", function() return T.db.train.on end, function()
		Shy.Settings.Change("Quest", "train.on", not T.db.train.on)
	end):SetDetail("when spells are ready")
end)

R.AddErrand("train", Find, "Class trainer", { bags = false })
