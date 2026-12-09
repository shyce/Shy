-- Shy.Facts: the small things you glance at, read once for the family and said only when one changes.
-- Ask here and listen on the bus, so every place that shows one shows the same.
--
--   Facts.Durability() -> low, all      your most worn piece and your gear as a whole, in percent. nil: nothing
--                                       you wear can wear out
--   Facts.Worn() -> { { slot, percent, cost } }   every equipped item that has durability, lowest first (for a
--                                       tooltip). cost: its repair cost in copper, or nil when the game gives none
--   Facts.BagRoom() -> free, total      free and total slots in general-purpose bags. Quivers, ammo pouches and
--                                       soul shard bags are not counted
--   Facts.TIGHT                         free slots at which your bags count as nearly full, for the whole family
--   Facts.Mail() -> true while mail waits        Facts.MailFrom() -> the senders the game names, up to three
--   Facts.Friends() -> how many friends are online in this game
--   Facts.FriendsOnline() -> { { name, level, class, file, area, note, away, tell } }   read as it is asked: for a
--                                       hover. file: the class's file name (its color); tell: the name a whisper goes to
--   Facts.Guild() -> online, total      nil: you have no guild
--   Facts.GuildOnline() -> the same rows as FriendsOnline, and rank (its name) and rankOrder (1 the highest)
--   Facts.Fps() -> whole frames a second
--   Facts.Latency() -> ms to the world (home while the world's is unknown), home, world
--   Facts.Clock(ampm) -> the time as the game's clock shows it
--   Facts.Pet() -> mood, damage, loyalty   the hunter's active pet: happiness (1 unhappy, 2 content, 3 happy), its
--                                       damage at that happiness in percent of normal, and its loyalty trend
--                                       (above 0 gaining, below 0 losing). nil without an active hunter pet
--   Facts.Session() -> seconds, at, gold   seconds since login, the login time (as time() gives it) and the
--                                       copper held at login. Kept across a reload, reset by a login
--   Facts.Watch(owner, on)   the frame rate, the latency and the clock are sampled once a second while anyone
--                            watches; nobody watching, nothing runs and each is read as it is asked
-- Bus: SHY_FACT (name, now, was) when one really changed: "durability", "bags", "mail", "friends", "guild", "pet",
-- "fps", "latency", "clock". A fact nobody has asked for is never read. SHY_PULSE () once a second while watched:
-- for what changes by the second and is no fact (where you stand on the map, a timer).

local Facts = {}
Shy.Facts = Facts
Facts.TIGHT = 3

local kept, also = {}, {}   -- name -> what it was last read as, and its second number
local fresh = {}            -- name -> true: read, and nothing has changed it since
local READ = {}             -- name -> function() return now, more end
local PULSE = { "fps", "latency", "clock" }
local COALESCE = 1          -- seconds a burst of friend or guild news is gathered over

local function Plain(v)
	if issecretvalue(v) then return nil end
	return v
end

local function Get(name)
	if not fresh[name] then
		kept[name], also[name] = READ[name]()
		fresh[name] = true
	end
	return kept[name], also[name]
end

-- Read again, and said if it differs. Nothing for a fact nobody asked for yet.
local function Tell(name)
	if fresh[name] == nil then return end
	local was, wasMore = kept[name], also[name]
	local now, more = READ[name]()
	kept[name], also[name], fresh[name] = now, more, true
	if now ~= was or more ~= wasMore then Shy:Fire("SHY_FACT", name, now, was) end
end

---------------------------------------------------------------------------
-- Durability
---------------------------------------------------------------------------

local function Percent(part, whole)
	return math.floor(part / whole * 100 + 0.5)
end

READ.durability = function()
	local low, left, whole
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		local cur, most = GetInventoryItemDurability(slot)
		cur, most = Plain(cur), Plain(most)
		if cur and most and most > 0 then
			local share = cur / most
			if not low or share < low then low = share end
			left, whole = (left or 0) + cur, (whole or 0) + most
		end
	end
	if not low then return nil end
	return math.floor(low * 100 + 0.5), Percent(left, whole)
end

function Facts.Durability()
	return Get("durability")
end

-- The repair cost of an equipped item, read from the item's tooltip data. Works away from a merchant too.
local function Mend(slot)
	local data = C_TooltipInfo.GetInventoryItem("player", slot)
	if type(data) ~= "table" or issecretvalue(data) then return nil end
	local cost = Plain(data.repairCost)
	if type(cost) ~= "number" or cost <= 0 then return nil end
	return cost
end

function Facts.Worn()
	local list = {}
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		local cur, most = GetInventoryItemDurability(slot)
		cur, most = Plain(cur), Plain(most)
		if cur and most and most > 0 then
			list[#list + 1] = { slot = slot, percent = Percent(cur, most), cost = cur < most and Mend(slot) or nil }
		end
	end
	table.sort(list, function(a, b)
		if a.percent ~= b.percent then return a.percent < b.percent end
		return a.slot < b.slot
	end)
	return list
end

---------------------------------------------------------------------------
-- Bags and mail
---------------------------------------------------------------------------

READ.bags = function()
	local free, total = 0, 0
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.Bag_4 do
		local n, family = C_Container.GetContainerNumFreeSlots(bag)
		n, family = Plain(n), Plain(family)
		if n and family == 0 then
			free = free + n
			total = total + (Plain(C_Container.GetContainerNumSlots(bag)) or 0)
		end
	end
	return free, total
end

function Facts.BagRoom()
	return Get("bags")
end

READ.mail = function()
	return Plain(HasNewMail()) == true
end

function Facts.Mail()
	return (Get("mail"))
end

function Facts.MailFrom()
	local out = {}
	for _, name in ipairs({ GetLatestThreeSenders() }) do
		name = Plain(name)
		if type(name) == "string" and name ~= "" then out[#out + 1] = name end
	end
	return out
end

---------------------------------------------------------------------------
-- Friends and guild
---------------------------------------------------------------------------

local function Short(name)
	name = Plain(name)
	if type(name) ~= "string" or name == "" then return nil end
	return name:match("^([^%-]+)") or name
end

-- A Battle.net friend's account in this game, in your region: the one the list leads with may be another game's.
local function Ours(game)
	if type(game) ~= "table" or issecretvalue(game) then return false end
	return Plain(game.isOnline) == true and Plain(game.clientProgram) == BNET_CLIENT_WOW
		and Plain(game.wowProjectID) == WOW_PROJECT_ID and Plain(game.isInCurrentRegion) == true
end

local function GameAccount(i, account)
	if Ours(account.gameAccountInfo) then return account.gameAccountInfo end
	for j = 1, Plain(C_BattleNet.GetFriendNumGameAccounts(i)) or 0 do
		local game = C_BattleNet.GetFriendGameAccountInfo(i, j)
		if Ours(game) then return game end
	end
	return nil
end

-- A class's file name from the name the game shows (a friend's list says only that).
local CLASSES
local function ClassFile(shown)
	if type(shown) ~= "string" then return nil end
	if not CLASSES then
		CLASSES = {}
		for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE }) do
			for file, name in pairs(names or {}) do CLASSES[name] = file end
		end
	end
	return CLASSES[shown]
end

-- Your friends online in this game, each once: the character list, then Battle.net friends playing here.
local function People()
	local list, seen = {}, {}
	for i = 1, Plain(C_FriendList.GetNumFriends()) or 0 do
		local info = C_FriendList.GetFriendInfoByIndex(i)
		if type(info) ~= "table" or issecretvalue(info) then info = nil end
		local name = info and Plain(info.connected) == true and Short(info.name)
		if name and not seen[name] then
			seen[name] = true
			local class = Plain(info.className)
			list[#list + 1] = { name = name, level = Plain(info.level), class = class, file = ClassFile(class),
				area = Plain(info.area), note = Plain(info.notes), away = Plain(info.afk) == true or Plain(info.dnd) == true,
				tell = Plain(info.name) or name }
		end
	end
	if Plain(BNConnected()) == true then
		for i = 1, Plain((BNGetNumFriends())) or 0 do
			local account = C_BattleNet.GetFriendAccountInfo(i)
			if type(account) ~= "table" or issecretvalue(account) then account = nil end
			local game = account and GameAccount(i, account)
			local name = game and Short(game.characterName)
			if name and not seen[name] then
				seen[name] = true
				local class, realm = Plain(game.className), Plain(game.realmName)
				local home = Plain(GetRealmName())
				list[#list + 1] = { name = name, level = Plain(game.characterLevel), class = class, file = ClassFile(class),
					area = Plain(game.areaName), note = Plain(account.note),
					away = Plain(account.isAFK) == true or Plain(account.isDND) == true,
					tell = (type(realm) == "string" and realm ~= "" and realm ~= home) and (name .. "-" .. realm:gsub("%s", "")) or name }
			end
		end
	end
	return list
end

READ.friends = function()
	return #People()
end

function Facts.Friends()
	return (Get("friends"))
end

function Facts.FriendsOnline()
	local list = People()
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

local function Guilded()
	return Plain(IsInGuild()) == true
end

READ.guild = function()
	if not Guilded() then return nil end
	local total, online = GetNumGuildMembers()
	total, online = Plain(total), Plain(online)
	if not total then return nil end
	return online or 0, total
end

function Facts.Guild()
	return Get("guild")
end

function Facts.GuildOnline()
	local list = {}
	if not Guilded() then return list end
	local club = Plain(C_Club.GetGuildClubId())
	local ids = club and C_Club.GetClubMembers(club)
	if type(ids) ~= "table" or issecretvalue(ids) then return list end
	local P = Enum.ClubMemberPresence
	for _, id in ipairs(ids) do
		local info = C_Club.GetMemberInfo(club, id)
		if type(info) == "table" and not issecretvalue(info) then
			local name, presence = Short(info.name), Plain(info.presence)
			if name and info.isSelf ~= true and presence and presence ~= P.Offline and presence ~= P.Unknown
				and presence ~= P.OnlineMobile then
				local classID = Plain(info.classID)
				local class = classID and C_CreatureInfo.GetClassInfo(classID)
				list[#list + 1] = { name = name, level = Plain(info.level), class = class and class.className,
					file = class and class.classFile, area = Plain(info.zone), note = Plain(info.memberNote),
					away = presence == P.Away or presence == P.Busy, tell = Plain(info.name) or name,
					rank = Plain(info.guildRank), rankOrder = Plain(info.guildRankOrder) }
			end
		end
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

---------------------------------------------------------------------------
-- A hunter's pet, and this session
---------------------------------------------------------------------------

READ.pet = function()
	local _, hunters = HasPetUI()
	if Plain(hunters) ~= true then return nil end
	local mood, damage = C_PetInfo.GetPetHappiness()
	mood, damage = Plain(mood), Plain(damage)
	if type(mood) ~= "number" then return nil end
	return mood, type(damage) == "number" and damage or nil
end

function Facts.Pet()
	local mood, damage = Get("pet")
	if not mood then return nil end
	local _, _, loyalty = C_PetInfo.GetPetHappiness()
	loyalty = Plain(loyalty)
	return mood, damage, type(loyalty) == "number" and loyalty or nil
end

-- The login time and the gold held at login, saved per character so a reload does not reset them.
local function Session(login)
	ShyCoreCharDB = ShyCoreCharDB or {}
	local kept = ShyCoreCharDB.session
	if login or type(kept) ~= "table" or type(kept.at) ~= "number" or type(kept.gold) ~= "number" then
		kept = { at = time(), gold = Shy.Money() }
		ShyCoreCharDB.session = kept
	end
	return kept
end

function Facts.Session()
	local kept = Session()
	return math.max(0, time() - kept.at), kept.at, kept.gold
end

---------------------------------------------------------------------------
-- The pulse: frame rate, latency, the clock
---------------------------------------------------------------------------

READ.fps = function()
	local fps = Plain(GetFramerate())
	if not fps or fps <= 0 then return nil end
	return math.floor(fps + 0.5)
end

READ.latency = function()
	local _, _, home, world = GetNetStats()
	home, world = Plain(home), Plain(world)
	local ms = (world and world > 0) and world or home
	if not ms or ms <= 0 then return nil end
	return math.floor(ms + 0.5), home
end

READ.clock = function()
	return GameTime_GetTime(false)
end

local watchers, watched = {}, false

-- (Nobody watching: read as it is asked, so it is never a second old.)
local function Now(name)
	if not watched then fresh[name] = false end
	return Get(name)
end

function Facts.Fps()
	return (Now("fps"))
end

function Facts.Latency()
	local ms, home = Now("latency")
	local _, _, _, world = GetNetStats()
	return ms, home, Plain(world)
end

function Facts.Clock(ampm)
	if ampm then return GameTime_GetTime(true) end
	return (Now("clock"))
end

local Sample = Shy.Clocked("facts: the pulse", function()
	for _, name in ipairs(PULSE) do Tell(name) end
	Shy:Fire("SHY_PULSE")
end)
-- Once a second while anyone watches. With nobody left, the beat after stops and asks for no other: one chain at most.
local beating = false
local function Beat()
	if not watched then
		beating = false
		return
	end
	Sample()
	C_Timer.After(1, Beat)
end

function Facts.Watch(owner, on)
	watchers[owner] = on and true or nil
	watched = next(watchers) ~= nil
	if watched then
		for _, name in ipairs(PULSE) do
			if fresh[name] == nil then Get(name) end
		end
		if not beating then
			beating = true
			C_Timer.After(1, Beat)
		end
	end
end

---------------------------------------------------------------------------
-- What the game says
---------------------------------------------------------------------------

local waiting = {}
local function Gather(name)
	if fresh[name] == nil or waiting[name] then return end
	waiting[name] = true
	C_Timer.After(COALESCE, function()
		waiting[name] = nil
		Tell(name)
	end)
end

local EVENTS = {
	UPDATE_INVENTORY_DURABILITY = "durability", PLAYER_EQUIPMENT_CHANGED = "durability",
	BAG_UPDATE_DELAYED = "bags",
	UPDATE_PENDING_MAIL = "mail",
	FRIENDLIST_UPDATE = "friends", BN_FRIEND_INFO_CHANGED = "friends", BN_FRIEND_ACCOUNT_ONLINE = "friends",
	BN_FRIEND_ACCOUNT_OFFLINE = "friends",
	GUILD_ROSTER_UPDATE = "guild", PLAYER_GUILD_UPDATE = "guild",
	UNIT_PET = "pet", UNIT_HAPPINESS = "pet", PET_UI_UPDATE = "pet",
}
local GATHERED = { friends = true, guild = true }
local UNITS = { UNIT_PET = "player", UNIT_HAPPINESS = "pet" }   -- the unit each event is registered for

local events = CreateFrame("Frame")
for event in pairs(EVENTS) do events:RegisterEvent(event) end
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", Shy.Clocked("facts: the glance read", function(_, event, first)
	local name = EVENTS[event]
	if not name then
		-- (PLAYER_ENTERING_WORLD: a login starts a new session. A reload or a loading screen keeps the current one.)
		Session(first == true)
		for each in pairs(READ) do Tell(each) end
	elseif UNITS[event] and first ~= UNITS[event] then
		-- (Someone else's pet.)
	elseif GATHERED[name] then
		Gather(name)
	else
		Tell(name)
	end
end))
