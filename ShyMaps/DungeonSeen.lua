-- Records what you find in dungeons, account-wide, to fill gaps in the journal's data. Also announces starred drops.
--
-- T.db.seen[instance map][creature ID]:
--   n   name
--   k   corpses looted. A corpse counts once per session
--   i   [item] = how many corpses had it
--   s   [spell] = casts seen, bosses only
--   z   subzone where you met it, bosses only
--   w   { north, west, up } where you looted it, bosses only
-- T.db.doors[instance map] = { north, west, up }, where you entered.
--
-- In combat the game can hide your target's name, GUID and spells as secret values. Those are skipped.

local ADDON, ns = ...
local T = ns.T

local Seen = {}
ns.DungeonSeen = Seen

local NOTICE = 6             -- seconds a starred drop's notice stays
local counted = {}           -- GUIDs of corpses recorded this session

-- Returns a creature ID, or nil for players and objects.
local function Creature(guid)
	local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
	if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
	return tonumber(id)
end

local Boss

local function Record(map, creature, name)
	local db = T.db.seen
	db[map] = db[map] or {}
	local record = db[map][creature]
	if not record then
		record = { k = 0, i = {} }
		db[map][creature] = record
	end
	if name then record.n = name end
	return record
end

-- Saves the subzone, and with `here` your position too.
local function Where(record, here)
	local name = GetSubZoneText()
	if name and not issecretvalue(name) and name ~= "" then record.z = name end
	if here then
		local north, west, up = Shy.Stand()
		if north then record.w = { north, west, up or 0 } end
	end
end

-- Records a corpse's loot. `items` are item IDs.
function Seen.Note(map, creature, name, guid, items)
	local record = Record(map, creature, name)
	if counted[guid] then return record end
	counted[guid] = true
	if Boss(map, name) then
		Where(record, true)
		-- Count it for the run too, in case the game sent no win event.
		local book = ns.Dungeons.Book(map)
		for index, boss in ipairs(book and ns.DungeonRun and book.bosses or {}) do
			if boss.name == name then ns.DungeonRun.Kill(map, index) end
		end
	end
	record.k = record.k + 1
	for _, item in ipairs(items) do
		record.i[item] = (record.i[item] or 0) + 1
	end
	return record
end

Boss = function(map, name)
	local book = name and ns.Dungeons and ns.Dungeons.Book(map)
	for _, boss in ipairs(book and book.bosses or {}) do
		if boss.name == name then return true end
	end
	return false
end

-- Records a boss you targeted. Returns true the first time.
function Seen.Met(map, creature, name)
	local known = T.db.seen[map] and T.db.seen[map][creature]
	if known and known.n == name then
		if not known.z then Where(known) end
		return false
	end
	Where(Record(map, creature, name))
	Shy:Fire("SHY_MAPS_SEEN", map, creature)
	return true
end

-- Records a boss's cast. Returns true the first time it's seen.
function Seen.Cast(map, creature, name, spell)
	local record = Record(map, creature, name)
	record.s = record.s or {}
	local first = record.s[spell] == nil
	record.s[spell] = (record.s[spell] or 0) + 1
	if first then Shy:Fire("SHY_MAPS_SEEN", map, creature) end
	return first
end

local function Wanted(item, link)
	if not (ns.Dungeons and ns.Dungeons.Wanted(item)) then return end
	PlaySound(SOUNDKIT.READY_CHECK)
	if Shy.Notices and Shy.Notices.Voice then
		Shy.Notices.Voice("shymaps-want", { priority = 5, hold = NOTICE, icon = C_Item.GetItemIconByID(item),
			title = C_Item.GetItemNameByID(item) or "A drop you wanted", under = "You starred this" })
	else
		T:Print(("%s dropped. You starred it."):format(link))
	end
end

-- Returns map, creature ID, name and GUID for your target, or nothing outside a dungeon or when its GUID is secret.
-- The name is nil when only that is secret.
local function Target()
	if not T.db then return end
	local _, kind, _, _, _, _, _, map = GetInstanceInfo()
	if (kind ~= "party" and kind ~= "raid") or not map then return end
	local guid = UnitGUID("target")
	if not guid or issecretvalue(guid) then return end
	local creature = Creature(guid)
	if not creature then return end
	local name = UnitName("target")
	if issecretvalue(name) then name = nil end
	return map, creature, name, guid
end

-- LOOT_OPENED doesn't say what was opened. If your target is dead, this assumes it was that corpse.
local function Opened()
	if InCombatLockdown() then return end
	local map, creature, name, guid = Target()
	if not map then return end
	local dead = UnitIsDead("target")
	if issecretvalue(dead) or not dead then return end
	local items = {}
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		if link and not issecretvalue(link) then
			local item = tonumber(link:match("item:(%d+)"))
			if item then
				items[#items + 1] = item
				if not counted[guid] then Wanted(item, link) end
			end
		end
	end
	Seen.Note(map, creature, name, guid, items)
	Shy:Fire("SHY_MAPS_SEEN", map, creature)
end

local function Targeted()
	local map, creature, name = Target()
	if map and Boss(map, name) then Seen.Met(map, creature, name) end
end

local function Began(spell)
	if not spell or issecretvalue(spell) then return end
	local map, creature, name = Target()
	if map and Boss(map, name) then Seen.Cast(map, creature, name, spell) end
end

local COME_IN = 0.5          -- seconds after a loading screen until your position is available
local function CameIn()
	if not T.db then return end
	local _, kind, _, _, _, _, _, map = GetInstanceInfo()
	if (kind ~= "party" and kind ~= "raid") or not map then return end
	local north, west, up = Shy.Stand()
	if not north then return end
	T.db.doors[map] = { north, west, up or 0 }
end
Seen.CameIn = CameIn

local events = CreateFrame("Frame")
events:RegisterEvent("LOOT_OPENED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterUnitEvent("UNIT_SPELLCAST_START", "target")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "target")
events:SetScript("OnEvent", function(_, event, a, b, spell)
	local ok, err = true, nil
	if event == "LOOT_OPENED" then
		ok, err = pcall(Opened)
	elseif event == "PLAYER_TARGET_CHANGED" then
		ok, err = pcall(Targeted)
	elseif event == "PLAYER_ENTERING_WORLD" then
		-- a: login, b: reload. Neither puts you at the entrance.
		if not a and not b then
			C_Timer.After(COME_IN, function()
				local fine, why = pcall(CameIn)
				if not fine then geterrorhandler()(why) end
			end)
		end
	else
		ok, err = pcall(Began, spell)
	end
	if not ok then geterrorhandler()(err) end
end)
