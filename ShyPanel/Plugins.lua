-- ShyPanel's base plugins. Status readouts: friends and guild online, gold, zone, frame rate, latency, clock. Things
-- that need action: low durability, full bags, mail, PvP, unspent talents. Each reads the family's shared source
-- (Shy.Facts, Shy.Money, Shy.Build) where one exists. Another addon can extend a base plugin by registering the
-- same id with Shy.Panel.Add: ShyBags adds the click that opens gold, bags and mail, ShyQuest adds "Lead me to a
-- mailbox". Each plugin's tooltip shows the detail the bar has no room for: who is online, which items are damaged
-- and their repair cost, addon memory use, raid reset times.
--
-- Friends and guild: names are class-colored and levels are colored by difficulty relative to the player. A click
-- opens the list of who is online. In that list a click whispers the person and a right click invites them. Guild
-- members are sorted by rank.
--
-- Class plugins (`fits`): ammo and pet for hunters, soul shards for warlocks. Other classes never see them in a
-- menu or setting, and their code reads nothing for other classes.

local ADDON, ns = ...
local T = ns.T
local UI = Shy.UI
local C = UI.colors
local Facts, Panel, Theme = Shy.Facts, Shy.Panel, Shy.Theme

local K = {
	text = 9,                -- font size of the coin icons in the gold text (the bar's text size)
	worn = 40, broken = 20,  -- durability in percent: shown at or below `worn`, red at or below `broken`
	slow = 20,               -- frame rate below this is shown in the alert color
	lag = 200, lost = 400,   -- latency in ms: alert color from `lag`, red from `lost`
	names = 14,              -- names a tooltip lists before it shows a count of the rest
	dishonored = 4,          -- the highest PvP rank index below the first honored rank (PvPRanks)
	ammoLow = 600, ammoOut = 200,   -- ammo count: alert color at or below `ammoLow`, red at or below `ammoOut`
	shard = 6265, shardBag = 4,     -- the soul shard's item id, and the bag family of a soul shard bag
	shardsLow = 2,           -- soul shards: alert color at or below this, red at zero
	stone = 6948,            -- the hearthstone's item id
	hour = 3600,             -- seconds: the hearthstone's longest wait, the room its words keep
	loudStep = 5,            -- step of the volume sliders in the right-click menu, in percent
	addons = 8,              -- addons the frame rate tooltip lists, by memory use
	raids = 60,              -- minimum seconds between two requests for raid lockouts
	ahead = 3,               -- upcoming talents of the build that the talents tooltip lists
}
ns.PLUGIN = K

local function Plain(value)
	if issecretvalue(value) then return nil end
	return value
end

-- A window of the game's own, opened from our code: after a fight, never in one. Only a window whose scripts read
-- nothing secret is opened this way; the rest press the game's own button (a plugin's secure).
local function Game(open)
	return function()
		if InCombatLockdown() then
			T:Print("that opens once the fight is over.")
			return
		end
		open()
	end
end

-- The fallback click of a plugin whose window only the game's own button may open. It runs when that button can't
-- be pressed (in combat) and prints that the window opens after combat.
local function Waits()
	if InCombatLockdown() then T:Print("that opens once the fight is over.") end
end

-- What a hover says the clicks do: the left one (a part may tell it), and the right while there's more to pick.
local function Hints(id, left)
	local plugin = Panel.Get(id)
	local hint = Panel.Call(plugin, "hint") or left
	local hints = {}
	if type(hint) == "string" then hints[#hints + 1] = { "left", hint } end
	if #Panel.Actions(plugin) > 0 then hints[#hints + 1] = { "right", "More" } end
	return #hints > 0 and hints or nil
end

-- Rows a part adds under a base plugin's hover.
local function More(id, rows)
	local extra = Panel.Call(Panel.Get(id), "more")
	for _, row in ipairs(type(extra) == "table" and extra or {}) do rows[#rows + 1] = row end
	return rows
end

-- Formats a duration with its two largest units: "2d 4h", "5h 12m", "24m", "40s". whole: never shows seconds ("0m").
local function Span(seconds, whole)
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 86400 then return ("%dd %dh"):format(math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600)) end
	if seconds >= 3600 then return ("%dh %dm"):format(math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)) end
	if seconds >= 60 or whole then return ("%dm"):format(math.floor(seconds / 60)) end
	return ("%ds"):format(seconds)
end

-- Formats a gold gain or loss as a tooltip row ("+1g 20s" in green, "-40s" in red). nil when there is no change.
local function Made(label, copper)
	if copper == 0 then return nil end
	return { text = label, color = C.dim, right = (copper > 0 and "+" or "-") .. UI.Money(math.abs(copper)),
		rightColor = copper > 0 and C.good or C.bad }
end

-- Whether the player is of a class. A class plugin checks this before it reads anything.
local function Class(file)
	return function() return Plain((UnitClassBase("player"))) == file end
end
local Hunter, Warlock = Class("HUNTER"), Class("WARLOCK")

---------------------------------------------------------------------------
-- People
---------------------------------------------------------------------------

local classColors = {}
local function ClassColor(file)
	if not file then return C.text end
	local kept = classColors[file]
	if kept ~= nil then return kept or C.text end
	local c = Shy.ClassColor(file)
	kept = c and { c.r, c.g, c.b } or false
	classColors[file] = kept
	return kept or C.text
end

-- How a level stands to yours: the game's own colors, grey far under to red far over.
local function LevelColor(level)
	if type(level) ~= "number" or level <= 0 then return C.dim end
	local c = GetCreatureDifficultyColor(level)
	return c and { c.r, c.g, c.b } or C.text
end

-- "60  Bailey" (the level in its color, the name in the row's), away said quietly after it.
local function Named(who)
	local level = type(who.level) == "number" and who.level > 0 and (UI.Wrap(LevelColor(who.level), tostring(who.level)) .. "  ") or ""
	return level .. who.name .. (who.away and ("  " .. UI.Wrap(C.dim, "away")) or "")
end

local function Row(who)
	return { text = Named(who), color = ClassColor(who.file), right = who.area or "", rightColor = C.dim, wrap = false }
end

-- A guild's people under their ranks, the highest first.
local function Ranked(list)
	local ranks, byRank = {}, {}
	for _, who in ipairs(list) do
		local rank = who.rank or "Members"
		if not byRank[rank] then
			byRank[rank] = { order = who.rankOrder or 99, people = {} }
			ranks[#ranks + 1] = rank
		end
		local people = byRank[rank].people
		people[#people + 1] = who
	end
	table.sort(ranks, function(a, b) return byRank[a].order < byRank[b].order end)
	return ranks, byRank
end

local function People(owner, title, list, note, ranked)
	local sections, shown = {}, 0
	local function Section(name, people)
		local rows = {}
		for _, who in ipairs(people) do
			if shown >= K.names then break end
			shown = shown + 1
			rows[#rows + 1] = Row(who)
		end
		if #rows > 0 then sections[#sections + 1] = { title = name, rows = rows } end
	end
	if ranked then
		local ranks, byRank = Ranked(list)
		for _, rank in ipairs(ranks) do Section(rank, byRank[rank].people) end
	else
		Section(nil, list)
	end
	if #list > shown then
		sections[#sections + 1] = { rows = { { text = ("and %d more"):format(#list - shown), quiet = true } } }
	end
	UI.Tip(owner, title, nil, { side = "TOP", note = note, sections = #sections > 0 and sections or nil,
		hints = #list > 0 and { { "left", "Whisper someone" } } or nil })
end

-- Who is online as a menu: a click whispers, a right click invites. Then the game's own window.
local function Whisper(who) ChatFrameUtil.SendTell(who.tell) end
local function Invite(who) C_PartyInfo.InviteUnit(who.tell) end

-- secure: the game's button for its window, when it has one (Shy.GameClick): the row presses it.
local function Listed(list, ranked, empty, window, open, secure)
	local items = {}
	local function Add(who)
		items[#items + 1] = { text = Named(who), color = ClassColor(who.file), detail = who.area, anyButton = true,
			click = function(_, _, button)
				if button == "RightButton" then Invite(who) else Whisper(who) end
			end }
	end
	if ranked then
		local ranks, byRank = Ranked(list)
		for _, rank in ipairs(ranks) do
			items[#items + 1] = { heading = rank }
			for _, who in ipairs(byRank[rank].people) do Add(who) end
		end
	else
		for _, who in ipairs(list) do Add(who) end
	end
	if #list == 0 then items[#items + 1] = { text = empty, disabled = true } end
	items[#items + 1] = { divider = true }
	items[#items + 1] = { text = window, click = Game(open), secure = secure and Shy.GameClick and Shy.GameClick.Attrs(secure) or nil }
	if #list > 0 then items.foot = { "Click to whisper", "Right-click to invite" } end
	return items
end

local function OpenFriends() ToggleFriendsFrame(FRIEND_TAB_FRIENDS) end
local function OpenGuild() ToggleGuildFrame() end

Panel.Add({ id = "friends", base = true, group = "people", order = 10, bar = "left", at = "left", side = "left", glyph = "talk", fact = "friends",
	label = "Friends", desc = "How many of your friends are online. Click it to whisper or invite one.",
	tip = function(owner) People(owner, "Friends online", Facts.FriendsOnline()) end,
	list = function() return Listed(Facts.FriendsOnline(), false, "No friends online", "Friends list", OpenFriends) end,
	actions = { { key = "window", text = "Friends list", order = 90, click = Game(OpenFriends) } },
	say = function()
		local n = Facts.Friends()
		if n and n > 0 then return tostring(n), C.text end
	end })

Panel.Add({ id = "guild", base = true, group = "people", order = 20, bar = "left", at = "left", side = "left", glyph = "home", fact = "guild",
	label = "Guild", desc = "How many of your guild are online, by rank. Click it to whisper or invite one.",
	tip = function(owner)
		local online, total = Facts.Guild()
		People(owner, "Guild online", Facts.GuildOnline(), online and total and (online .. " of " .. total) or nil, true)
	end,
	list = function() return Listed(Facts.GuildOnline(), true, "Nobody else is online", "Guild", OpenGuild, "guild") end,
	actions = { { key = "window", text = "Guild", order = 90, click = Game(OpenGuild), secure = "guild" } },
	say = function()
		local n = Facts.Guild()
		if n and n > 0 then return tostring(n), C.text end
	end })

---------------------------------------------------------------------------
-- Gold, gear, bags, mail
---------------------------------------------------------------------------

Panel.Add({ id = "gold", base = true, group = "goods", order = 30, bar = "left", at = "right", side = "left", fact = "gold", mark = "gold",
	label = "Gold", desc = "The gold you carry. Hover it for what you've made since you logged in.", hint = "Open your bags",
	tip = function(owner)
		local _, _, had = Facts.Session()
		local rows = More("gold", { Made("This session", Shy.Money() - had) })
		UI.Tip(owner, "Gold", nil, { side = "TOP", note = UI.Money(Shy.Money()), sections = #rows > 0 and { { rows = rows } } or nil,
			hints = Hints("gold") })
	end,
	click = function() if not InCombatLockdown() then ToggleAllBags() end end,
	say = function() return UI.Money(Shy.Money(), true, K.text), C.text end })

local function WornColor(percent)
	return percent <= K.broken and C.bad or percent <= K.worn and C.alert or C.text
end

Panel.Add({ id = "durability", base = true, group = "character", order = 40, bar = "left", at = "mid", side = "mid", glyph = "repair", fact = "durability",
	label = "Durability", desc = "Your most worn piece, once it's under 40%. It turns red under 20%.",
	tip = function(owner)
		local rows, bill = {}, 0
		for _, piece in ipairs(Facts.Worn()) do
			bill = bill + (piece.cost or 0)
			local link = GetInventoryItemLink("player", piece.slot)
			local name = type(link) == "string" and not issecretvalue(link) and link:match("%[(.-)%]") or nil
			if name then rows[#rows + 1] = { text = name, color = C.text, right = piece.percent .. "%", rightColor = WornColor(piece.percent) } end
		end
		local sections = {}
		if #rows > 0 then sections[1] = { rows = rows } end
		if bill > 0 then
			sections[#sections + 1] = { rows = { { text = "Repair bill", color = C.dim, right = UI.Money(bill), rightColor = C.text } } }
		end
		UI.Tip(owner, "Durability", nil, { side = "TOP", sections = #sections > 0 and sections or nil,
			hints = Hints("durability", "Character") })
	end,
	secure = "character",
	say = function()
		local low = Facts.Durability()
		if low and low <= K.worn then return low .. "%", WornColor(low) end
	end })

-- Bags that hold one kind of item (a quiver, an ammo pouch, a soul shard bag). Their free slots can't take loot, so
-- the tooltip lists them separately.
local function OwnKind()
	local rows = {}
	for bag = Enum.BagIndex.Bag_1, Enum.BagIndex.Bag_4 do
		local free, kind = C_Container.GetContainerNumFreeSlots(bag)
		free, kind = Plain(free), Plain(kind)
		local slots = Plain(C_Container.GetContainerNumSlots(bag))
		if free and kind and kind ~= 0 and slots and slots > 0 then
			local name = Plain(C_Container.GetBagName(bag))
			rows[#rows + 1] = { text = type(name) == "string" and name or "Bag", color = C.text,
				right = ("%d of %d free"):format(free, slots), rightColor = C.dim, wrap = false }
		end
	end
	return rows
end

Panel.Add({ id = "bags", base = true, group = "goods", order = 50, bar = "left", at = "right", side = "mid", glyph = "bag", fact = "bags",
	label = "Bag space", desc = "The free slots in your bags. Gold when it's down to 3, red when they're full.",
	tip = function(owner)
		local free, total = Facts.BagRoom()
		if not free then return end
		local apart = OwnKind()
		UI.Tip(owner, "Bag space", nil, { side = "TOP", note = ("%d of %d free"):format(free, total or free),
			sections = #apart > 0 and { { title = "Not counted", rows = apart } } or nil,
			hints = Hints("bags", "Open your bags") })
	end,
	click = function() if not InCombatLockdown() then ToggleAllBags() end end,
	say = function()
		local free = Facts.BagRoom()
		if not free then return nil end
		if free == 0 then return "Full", C.bad end
		return tostring(free), free <= Facts.TIGHT and C.alert or C.dim
	end })

-- A sealed letter while new mail waits, an open one while none does.
Panel.Add({ id = "mail", base = true, group = "goods", order = 60, bar = "left", at = "right", side = "mid", fact = "mail",
	label = "Mail", desc = "A sealed letter while new mail waits, an open one when none does. Hover it to see who wrote.",
	glyph = function() return Facts.Mail() and "mail" or "letter" end,
	events = { "MAIL_INBOX_UPDATE" },
	tip = function(owner)
		local sections, from = {}, {}
		for _, name in ipairs(Facts.MailFrom()) do from[#from + 1] = { text = name, color = C.text } end
		if #from > 0 then sections[#sections + 1] = { title = "From", rows = from } end
		local rows = More("mail", {})
		if #rows > 0 then sections[#sections + 1] = { title = "In your mailbox", rows = rows } end
		UI.Tip(owner, "Mail", nil, { side = "TOP", note = Facts.Mail() and "New mail" or "No new mail",
			sections = #sections > 0 and sections or nil, hints = Hints("mail") })
	end,
	say = function() return "", Facts.Mail() and C.alert or C.dim end })

---------------------------------------------------------------------------
-- A hunter's ammo and pet, a warlock's soul shards
---------------------------------------------------------------------------

-- The count and name of the ammo in the ammo slot. 0: the slot is empty. nil: no equipped weapon uses ammo (the
-- game's own rule for showing the slot), or the game returns no count.
local function Ammo()
	if Plain(UnitUsesAmmo("player")) ~= true then return nil end
	local id = GetInventoryItemID("player", INVSLOT_AMMO)
	if issecretvalue(id) then return nil end
	if not id then return 0 end
	local n = Plain(GetInventoryItemCount("player", INVSLOT_AMMO))
	if type(n) ~= "number" then return nil end
	return n, id
end

local function AmmoColor(n)
	return n <= K.ammoOut and C.bad or n <= K.ammoLow and C.alert or C.dim
end

Panel.Add({ id = "ammo", base = true, group = "goods", order = 52, bar = "left", at = "right", side = "mid", glyph = "ammo", fits = Hunter,
	label = "Ammo", desc = "The ammo you carry. It turns gold at 600 and red at 200.",
	events = { "BAG_UPDATE_DELAYED", "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED" },
	tip = function(owner)
		local n, id = Ammo()
		if not n then return end
		local name = id and Plain(C_Item.GetItemNameByID(id))
		local rows = {}
		if type(name) == "string" then
			rows[1] = { text = name, color = C.text, right = BreakUpLargeNumbers(n), rightColor = AmmoColor(n), wrap = false }
		end
		-- (The item's name is not loaded yet: show the count alone until it is.)
		UI.Tip(owner, "Ammo", nil, { side = "TOP", note = n == 0 and "Your ammo slot is empty" or #rows == 0 and BreakUpLargeNumbers(n) or nil,
			sections = #rows > 0 and { { rows = rows } } or nil, hints = Hints("ammo") })
	end,
	say = function()
		if not Hunter() then return nil end
		local n = Ammo()
		if not n then return nil end
		if n == 0 then return "No ammo", C.bad end
		return tostring(n), AmmoColor(n)
	end })

local MOOD = { "Unhappy", "Content", "Happy" }
local function MoodColor(mood)
	return mood == 1 and C.bad or mood == 2 and C.alert or C.good
end

-- Shown only while the pet needs feeding. A happy pet shows nothing.
Panel.Add({ id = "pet", base = true, group = "character", order = 42, bar = "left", at = "mid", side = "mid", glyph = "stable", fact = "pet", fits = Hunter,
	label = "Pet mood", desc = "Says when your pet isn't happy. Hover it for the damage it does and what it eats.",
	tip = function(owner)
		local mood, damage, loyalty = Facts.Pet()
		if not MOOD[mood] then return end
		local rows = { { text = "Mood", color = C.dim, right = MOOD[mood], rightColor = MoodColor(mood) } }
		if damage then
			rows[#rows + 1] = { text = "Damage", color = C.dim, right = damage .. "%",
				rightColor = damage < 100 and C.bad or damage > 100 and C.good or C.text }
		end
		local level = Plain(C_PetInfo.GetPetLoyalty())
		if type(level) == "string" and level ~= "" then
			rows[#rows + 1] = { text = "Loyalty", color = C.dim, right = level, rightColor = C.text, wrap = false }
		end
		local diet = C_PetInfo.GetPetFoodTypes()
		if type(diet) == "table" and not issecretvalue(diet) and #diet > 0 then
			rows[#rows + 1] = { text = "Eats", color = C.dim, right = table.concat(diet, ", "), rightColor = C.text }
		end
		if loyalty and loyalty ~= 0 then
			rows[#rows + 1] = { text = loyalty > 0 and "Gaining loyalty" or "Losing loyalty", color = loyalty > 0 and C.good or C.bad }
		end
		local name = Plain(UnitName("pet"))
		UI.Tip(owner, type(name) == "string" and name or "Your pet", nil, { side = "TOP", sections = { { rows = rows } }, hints = Hints("pet") })
	end,
	say = function()
		if not Hunter() then return nil end
		local mood = Facts.Pet()
		if mood == 1 or mood == 2 then return MOOD[mood], MoodColor(mood) end
	end })

local function Shards()
	local n = Plain(C_Item.GetItemCount(K.shard))
	return type(n) == "number" and n or nil
end

-- Free slots in soul shard bags. nil: none is equipped.
local function ShardRoom()
	local room
	for bag = Enum.BagIndex.Bag_1, Enum.BagIndex.Bag_4 do
		local free, kind = C_Container.GetContainerNumFreeSlots(bag)
		free, kind = Plain(free), Plain(kind)
		if free and kind == K.shardBag then room = (room or 0) + free end
	end
	return room
end

Panel.Add({ id = "shards", base = true, group = "goods", order = 53, bar = "left", at = "right", side = "mid", fits = Warlock,
	label = "Soul shards", desc = "The soul shards you carry. Gold when you're down to 2, red at none.",
	icon = function() return C_Item.GetItemIconByID(K.shard) end,
	events = { "BAG_UPDATE_DELAYED" },
	tip = function(owner)
		local n = Shards()
		if not n then return end
		local room = ShardRoom()
		UI.Tip(owner, "Soul shards", nil, { side = "TOP", note = n == 1 and "1 shard" or (n .. " shards"),
			sections = room and { { rows = { { text = "Room in your shard bag", color = C.dim, right = tostring(room),
				rightColor = room == 0 and C.alert or C.text } } } } or nil,
			hints = Hints("shards") })
	end,
	say = function()
		if not Warlock() then return nil end
		local n = Shards()
		if not n then return nil end
		return tostring(n), n == 0 and C.bad or n <= K.shardsLow and C.alert or C.dim
	end })

---------------------------------------------------------------------------
-- Talents to spend
---------------------------------------------------------------------------

-- The player's talents from Shy.Build. nil until the game has loaded them.
local function Talents()
	return Shy.Build and Shy.Build.Now() or nil
end

Panel.Add({ id = "talents", base = true, group = "character", order = 44, bar = "left", at = "mid", side = "mid", glyph = "star", on = false,
	label = "Talents", desc = "Says when you have talent points to spend. Click it to open your talents.",
	events = { "TRAIT_TREE_CURRENCY_INFO_UPDATED", "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "PLAYER_TALENT_UPDATE",
		"ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_LEVEL_UP" },
	secure = "talents",
	tip = function(owner)
		local now = Talents()
		local n = now and now.unspent or 0
		if n <= 0 then return end
		local rows = {}
		for i = 1, math.min(#now.plan, K.ahead) do
			local talent = now.plan[i]
			rows[i] = { text = talent.name .. ((talent.count or 1) > 1 and ("  x" .. talent.count) or ""), color = C.text,
				right = talent.tab, rightColor = C.dim, wrap = false }
		end
		UI.Tip(owner, "Talents", nil, { side = "TOP", note = n == 1 and "1 point to spend" or (n .. " points to spend"),
			sections = #rows > 0 and { { title = "Next for " .. now.name, rows = rows } } or nil,
			hints = Hints("talents", "Open your talents") })
	end,
	say = function()
		local now = Talents()
		local n = now and now.unspent or 0
		if n > 0 then return n == 1 and "1 talent" or (n .. " talents"), C.alert end
	end })
-- (Talents can't be read before the spellbook has loaded. Refresh when it has.)
Shy:On("SHY_SPELLS", function() Panel.Changed("talents") end)

---------------------------------------------------------------------------
-- PvP
---------------------------------------------------------------------------

local QUEUE = { queued = "In queue", confirm = "Ready to enter", active = "Inside" }

local function Queues()
	local out = {}
	for i = 1, Plain(GetMaxBattlefieldID()) or 0 do
		local status, name = GetBattlefieldStatus(i)
		status, name = Plain(status), Plain(name)
		if QUEUE[status] then out[#out + 1] = { status = status, name = name } end
	end
	return out
end

-- Flagged, and for how long more (nil: as long as you stay where you are).
local function Flagged()
	if Plain(UnitIsPVP("player")) ~= true then return false end
	if Plain(IsPVPTimerRunning()) ~= true then return true, nil end
	local ms = Plain(GetPVPTimer())
	return true, type(ms) == "number" and ms > 0 and math.floor(ms / 1000) or nil
end

local function Minutes(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function RankName(rank)
	if type(rank) ~= "number" or rank <= 0 then return nil end
	if rank <= K.dishonored then return "Dishonored" end
	return "Rank " .. (rank - K.dishonored)
end

Panel.Add({ id = "pvp", base = true, group = "character", order = 65, bar = "left", at = "mid", side = "mid", glyph = "kill",
	pulse = function() return select(2, Flagged()) ~= nil end,
	label = "PvP", desc = "While you're flagged, how long for. A battleground queue, and today's honorable kills.",
	events = { "PLAYER_FLAGS_CHANGED", "UNIT_FACTION", "UPDATE_BATTLEFIELD_STATUS", "PLAYER_PVP_KILLS_CHANGED",
		"ZONE_CHANGED_NEW_AREA" },
	tip = function(owner)
		local sections = {}
		local flagged, left = Flagged()
		local rows = { { text = "Flagged", color = C.dim, right = flagged and (left and Minutes(left) .. " left" or "Yes") or "No",
			rightColor = flagged and C.bad or C.text } }
		for _, q in ipairs(Queues()) do
			rows[#rows + 1] = { text = q.name or "Battleground", color = C.dim, right = QUEUE[q.status],
				rightColor = q.status == "confirm" and C.alert or C.text }
		end
		sections[1] = { rows = rows }
		local kills = {}
		local today = Plain((GetPVPSessionStats()))
		local yesterday = Plain((GetPVPYesterdayStats()))
		local ever, best = GetPVPLifetimeStats()
		ever, best = Plain(ever), Plain(best)
		if today then kills[#kills + 1] = { text = "Today", color = C.dim, right = BreakUpLargeNumbers(today), rightColor = C.text } end
		if yesterday then kills[#kills + 1] = { text = "Yesterday", color = C.dim, right = BreakUpLargeNumbers(yesterday), rightColor = C.text } end
		if ever then kills[#kills + 1] = { text = "In all", color = C.dim, right = BreakUpLargeNumbers(ever), rightColor = C.text } end
		if #kills > 0 then sections[#sections + 1] = { title = "Honorable kills", rows = kills } end
		local rank = RankName(best)
		if rank then sections[#sections + 1] = { rows = { { text = "Highest rank", color = C.dim, right = rank, rightColor = C.text } } } end
		UI.Tip(owner, "PvP", nil, { side = "TOP", sections = sections, hints = Hints("pvp") })
	end,
	say = function()
		local queued
		for _, q in ipairs(Queues()) do
			if q.status == "confirm" then return "Ready", C.alert end
			if q.status == "queued" then queued = true end
		end
		local flagged, left = Flagged()
		if flagged then return left and ("PvP " .. Minutes(left)) or "PvP", C.bad end
		if queued then return "In queue", C.text end
		local today = Plain((GetPVPSessionStats()))
		if type(today) == "number" and today > 0 then return today .. " HK", C.dim end
	end })

---------------------------------------------------------------------------
-- Zone, hearthstone, coordinates
---------------------------------------------------------------------------

-- A zone's color by who holds it: friendly, hostile, contested, or a sanctuary.
local REACTION = Theme.REACTION
local ZONE = {
	friendly = { REACTION.friendly, "Friendly" }, hostile = { REACTION.hostile, "Hostile" },
	contested = { REACTION.neutral, "Contested" }, sanctuary = { Theme.SIGN.spirit, "Sanctuary" },
	combat = { REACTION.hostile, "Combat zone" }, arena = { REACTION.hostile, "Arena" },
}

local function Zone()
	local zone, sub = Plain(GetZoneText()), Plain(GetSubZoneText())
	local kind = Plain((C_PvP.GetZonePVPInfo()))
	return zone, sub ~= "" and sub or nil, ZONE[kind]
end

local function Spot()
	local map = Plain(C_Map.GetBestMapForUnit("player"))
	local at = map and C_Map.GetPlayerMapPosition(map, "player")
	if not at then return nil end
	local x, y = at:GetXY()
	x, y = Plain(x), Plain(y)
	if not x or not y or (x == 0 and y == 0) then return nil end
	return ("%.1f, %.1f"):format(x * 100, y * 100)
end

-- The map opens by the minimap's zone button; where that can't be pressed, never in a fight.
local ShowMap = Game(function() ToggleWorldMap() end)

Panel.Add({ id = "zone", base = true, group = "world", order = 100, bar = "right", at = "left", side = "right", glyph = "zone", on = false, repeats = "zone",
	label = "Zone", desc = "Where you are, in the color of who holds it: friendly, hostile or contested.",
	events = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" },
	hint = "Open your map",
	tip = function(owner)
		local zone, sub, kind = Zone()
		local rows = {}
		if kind then rows[#rows + 1] = { text = "Held by", color = C.dim, right = kind[2], rightColor = kind[1] } end
		local spot = Spot()
		if spot then rows[#rows + 1] = { text = "Coordinates", color = C.dim, right = spot, rightColor = C.text } end
		UI.Tip(owner, sub or zone or "Zone", nil, { side = "TOP", note = sub and zone or nil,
			sections = #rows > 0 and { { rows = rows } } or nil, hints = Hints("zone") })
	end,
	secure = "map", click = ShowMap,
	say = function()
		local zone, sub, kind = Zone()
		local name = sub or zone
		if not name or name == "" then return nil end
		-- (In the game's color for the zone's levels against yours: the middle of its range. Else who holds it.)
		local map = Plain(C_Map.GetBestMapForUnit("player"))
		local low, high
		if type(map) == "number" then low, high = C_Map.GetMapLevels(map) end
		local level = type(low) == "number" and type(high) == "number" and not issecretvalue(low) and not issecretvalue(high)
			and high > 0 and math.floor((low + high) / 2) or nil
		return name, Panel.Tone("level", level) or kind and kind[1] or C.text
	end })

-- The hearthstone's bind location. nil: no hearthstone in the bags.
local function Home()
	local stones = Plain(C_Item.GetItemCount(K.stone))
	if type(stones) ~= "number" or stones == 0 then return nil end
	local home = Plain(GetBindLocation())
	return type(home) == "string" and home ~= "" and home or nil
end

-- Seconds until the hearthstone is off cooldown. nil: it is ready.
local function Cooling()
	local start, duration = C_Container.GetItemCooldown(K.stone)
	start, duration = Plain(start), Plain(duration)
	if type(start) ~= "number" or type(duration) ~= "number" or start <= 0 or duration <= 0 then return nil end
	local left = start + duration - GetTime()
	return left > 0 and left or nil
end

-- The hearthstone is used through the game's secure button: addon code may not use an item.
local STONE = { type = "item", item = "item:" .. K.stone }
-- Whether the hearthstone was on cooldown at the last refresh. The countdown only runs while the plugin is on a bar.
local cooling = false

Panel.Add({ id = "hearth", base = true, group = "world", order = 105, bar = "right", at = "left", side = "right", glyph = "inn", on = false,
	label = "Hearthstone", desc = "Where your hearthstone is set, and how long until it's ready. Click it to go home.",
	events = { "HEARTHSTONE_BOUND", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED" },
	pulse = function()
		-- (Off cooldown: refresh once more, now without the time.)
		if cooling and not Cooling() then
			cooling = false
			Panel.Changed("hearth")
		end
		return cooling
	end,
	hint = "Use your hearthstone",
	secure = function() return Home() and STONE or nil end,
	click = function()
		if InCombatLockdown() then T:Print("your hearthstone works from here once the fight is over.") end
	end,
	tip = function(owner)
		local home = Home()
		if not home then return end
		local left = Cooling()
		UI.Tip(owner, "Hearthstone", nil, { side = "TOP", note = home,
			sections = { { rows = { { text = "Ready", color = C.dim, right = left and ("in " .. Span(left)) or "Now",
				rightColor = left and C.text or C.good } } } },
			hints = Hints("hearth") })
	end,
	say = function()
		local home = Home()
		local left = home and Cooling() or nil
		cooling = left ~= nil
		if not home then return nil end
		if left then return home .. "  " .. Span(left), C.dim end
		return home, C.text
	end })

Panel.Add({ id = "coords", base = true, group = "world", order = 110, bar = "right", at = "left", side = "right", pulse = true, on = false, mark = "pin",
	repeats = "coords",
	label = "Coordinates", desc = "Where you stand on the zone's map.", hint = "Open your map",
	secure = "map", click = ShowMap,
	say = function()
		local spot = Spot()
		if spot then return spot, C.dim end
	end })

---------------------------------------------------------------------------
-- Refreshed every second: frame rate, latency, volume, session, clock
---------------------------------------------------------------------------

local function LagColor(ms)
	return ms >= K.lost and C.bad or ms >= K.lag and C.alert or C.text
end

local function Size(kb)
	if kb >= 1024 then return ("%.1f MB"):format(kb / 1024) end
	return ("%d KB"):format(math.floor(kb + 0.5))
end

-- The addons with the highest memory use, largest first, and their total. This makes the game recount memory, which
-- is costly, so it runs only when the tooltip opens.
local function Memory()
	UpdateAddOnMemoryUsage()
	local list, total = {}, 0
	for i = 1, Plain(C_AddOns.GetNumAddOns()) or 0 do
		local kb = Plain(GetAddOnMemoryUsage(i))
		if type(kb) == "number" and kb > 0 then
			local name = Plain((C_AddOns.GetAddOnInfo(i)))
			total = total + kb
			list[#list + 1] = { name = type(name) == "string" and name or "?", kb = kb }
		end
	end
	table.sort(list, function(a, b)
		if a.kb ~= b.kb then return a.kb > b.kb end
		return a.name < b.name
	end)
	return list, total
end

Panel.Add({ id = "fps", base = true, group = "system", order = 70, bar = "right", at = "left", side = "right", fact = "fps", pulse = true, mark = "gauge",
	label = "Frame rate", desc = "Your frames a second, gold under 20. Hover it for your latency and what your addons use.",
	hint = "Task manager",
	click = function() Shy.Monitor() end,
	tip = function(owner)
		local rows = {}
		local fps = Facts.Fps()
		if fps then
			rows[#rows + 1] = { text = "Frames", color = C.dim, right = fps .. " fps", rightColor = fps < K.slow and C.alert or C.text }
		end
		local _, home, world = Facts.Latency()
		if home and home > 0 then rows[#rows + 1] = { text = "Home", color = C.dim, right = home .. " ms", rightColor = LagColor(home) } end
		if world and world > 0 then rows[#rows + 1] = { text = "World", color = C.dim, right = world .. " ms", rightColor = LagColor(world) } end
		local sections = {}
		if #rows > 0 then sections[1] = { rows = rows } end
		local list, total = Memory()
		local used = {}
		for i = 1, math.min(#list, K.addons) do
			used[i] = { text = list[i].name, color = C.text, right = Size(list[i].kb), rightColor = C.dim, wrap = false }
		end
		if #list > 0 then
			used[#used + 1] = { text = #list == 1 and "1 addon" or ("All %d addons"):format(#list), color = C.dim, right = Size(total),
				rightColor = C.text }
			sections[#sections + 1] = { title = "Memory", rows = used }
		end
		UI.Tip(owner, "System", nil, { side = "TOP", sections = #sections > 0 and sections or nil, hints = Hints("fps") })
	end,
	say = function()
		local n = Facts.Fps()
		if n then return n .. " fps", n < K.slow and C.alert or C.dim end
	end })

Panel.Add({ id = "latency", base = true, group = "system", order = 80, bar = "right", at = "left", side = "right", fact = "latency", pulse = true, mark = "signal",
	label = "Latency", desc = "Your latency to the world. It turns gold from 200 ms and red from 400.",
	tip = function(owner)
		local _, home, world = Facts.Latency()
		local rows = {}
		if home and home > 0 then rows[#rows + 1] = { text = "Home", color = C.dim, right = home .. " ms", rightColor = C.text } end
		if world and world > 0 then rows[#rows + 1] = { text = "World", color = C.dim, right = world .. " ms", rightColor = C.text } end
		if #rows == 0 then return end
		UI.Tip(owner, "Latency", nil, { side = "TOP", sections = { { rows = rows } } })
	end,
	say = function()
		local ms = Facts.Latency()
		-- (Good while it's quick, as the game's own signal is. Slow and lost are warnings, in every color mode.)
		if ms then return ms .. " ms", ms >= K.lost and C.bad or ms >= K.lag and C.alert or Panel.Tone("good") end
	end })

-- The game's sound settings: the switch for all sound, the master volume, and the four channel volumes.
local SOUND = { on = "Sound_EnableAllSound", master = "Sound_MasterVolume",
	mix = { { "Music", "Sound_MusicVolume" }, { "Effects", "Sound_SFXVolume" }, { "Ambience", "Sound_AmbienceVolume" },
		{ "Dialog", "Sound_DialogVolume" } } }

local function Muted()
	return C_CVar.GetCVar(SOUND.on) == "0"
end

-- A volume setting in percent. nil: the game has no setting by that name.
local function Loud(setting)
	local share = tonumber(C_CVar.GetCVar(setting))
	return share and math.floor(share * 100 + 0.5) or nil
end

-- (The text is read back from the game, so a setting the game refuses to change keeps showing its real value.)
local function Sound(setting, value)
	C_CVar.SetCVar(setting, value)
	Panel.Changed("volume")
end

-- A slider row for one volume setting, in percent. Moving the master volume while muted turns the sound back on.
local function Level(text, setting, order)
	return { key = setting, text = text, order = order, slider = {
		min = 0, max = 100, step = K.loudStep,
		format = function(percent) return percent .. "%" end,
		get = function() return Loud(setting) or 0 end,
		set = function(percent)
			if setting == SOUND.master and Muted() then C_CVar.SetCVar(SOUND.on, "1") end
			Sound(setting, ("%.2f"):format(percent / 100))
		end,
	} }
end
local volumes = { Level("Master", SOUND.master, 1) }
for i, mix in ipairs(SOUND.mix) do volumes[#volumes + 1] = Level(mix[1], mix[2], i + 1) end

-- (Muted is its own picture, the speaker struck through: the state reads by shape in any color and under the mouse.
-- The picture follows what it last said, so a list that shows it while it's off asks the game nothing.)
local said = { muted = false }
Panel.Add({ id = "volume", base = true, group = "system", order = 85, bar = "right", at = "left", side = "right", on = false,
	glyph = function() return said.muted and "muted" or "sound" end,
	label = "Volume", desc = "The game's master volume. Click it to mute, right-click it for the sliders.",
	events = { "CVAR_UPDATE" },
	hint = function() return Muted() and "Unmute" or "Mute" end,
	click = function() Sound(SOUND.on, Muted() and "1" or "0") end,
	actions = volumes,
	tip = function(owner)
		local rows = {}
		for _, mix in ipairs(SOUND.mix) do
			local percent = Loud(mix[2])
			if percent then rows[#rows + 1] = { text = mix[1], color = C.dim, right = percent .. "%", rightColor = C.text } end
		end
		local master = Loud(SOUND.master)
		UI.Tip(owner, "Volume", nil, { side = "TOP", note = Muted() and "Muted" or master and (master .. "%") or nil,
			sections = #rows > 0 and { { rows = rows } } or nil, hints = Hints("volume") })
	end,
	say = function()
		said.muted = Muted()
		if said.muted then return "Muted", C.alert end
		local master = Loud(SOUND.master)
		-- (The louder, the brighter.)
		if master then return master .. "%", Panel.Tone("scale", master / 100) or C.dim end
	end })

-- A time (as time() gives it) formatted as the local clock shows it, in the game's 12 or 24 hour setting.
local function TimeOf(at)
	local t = date("*t", at)
	return GameTime_GetFormattedTime(t.hour, t.min, true)
end

-- (It shows minutes, so it is refreshed with the clock, when the minute changes.)
Panel.Add({ id = "session", base = true, group = "system", order = 88, bar = "right", at = "right", side = "right", glyph = "hourglass", fact = "clock",
	pulse = true, on = false,
	label = "Session", desc = "How long you've played since you logged in. Hover it for the gold you've made.",
	tip = function(owner)
		local seconds, at, had = Facts.Session()
		local made = Shy.Money() - had
		local rows = { { text = "Logged in", color = C.dim, right = TimeOf(at), rightColor = C.text } }
		rows[#rows + 1] = Made(made > 0 and "Gold made" or "Gold spent", made)
		UI.Tip(owner, "This session", nil, { side = "TOP", note = Span(seconds, true), sections = { { rows = rows } },
			hints = Hints("session") })
	end,
	say = function() return Span((Facts.Session()), true), C.dim end })

-- Raid lockouts must be requested from the server. Request them when the clock's tooltip opens, at most once a
-- minute, and rebuild the tooltip when the answer arrives if it is still open.
local raids = CreateFrame("Frame")
raids:SetScript("OnEvent", Shy.Clocked("panel: your raid saves", function(self)
	self:UnregisterEvent("UPDATE_INSTANCE_INFO")
	local owner = self.owner
	self.owner = nil
	if owner and Shy.Hover.Owner() == owner then Panel.Call(Panel.Get("clock"), "tip", owner) end
end))

local function AskRaids(owner)
	local now = GetTime()
	if raids.asked and now - raids.asked < K.raids then return end
	raids.asked, raids.owner = now, owner
	raids:RegisterEvent("UPDATE_INSTANCE_INFO")
	RequestRaidInfo()
end

-- The raid lockouts, soonest reset first.
local function Saved()
	local list = {}
	for i = 1, Plain(GetNumSavedInstances()) or 0 do
		local name, _, reset, _, locked, extended, _, _, _, difficulty = GetSavedInstanceInfo(i)
		name, reset, difficulty = Plain(name), Plain(reset), Plain(difficulty)
		if type(name) == "string" and type(reset) == "number" and reset > 0 and (Plain(locked) == true or Plain(extended) == true) then
			list[#list + 1] = { name = name, reset = reset, difficulty = type(difficulty) == "string" and difficulty ~= "" and difficulty or nil }
		end
	end
	table.sort(list, function(a, b)
		if a.reset ~= b.reset then return a.reset < b.reset end
		return a.name < b.name
	end)
	return list
end

Panel.Add({ id = "clock", base = true, group = "system", order = 90, bar = "right", at = "right", side = "right", fact = "clock", pulse = true, mark = "clock",
	repeats = "clock",
	label = "Clock", desc = "The time, as the game's own clock is set. Hover it for both clocks, the daily reset and your raid saves.",
	-- The minimap clock's own button; until its part loads, the toggle (the window reads only the time and settings).
	secure = "clock",
	click = Game(function() ToggleTimeManager() end),
	actions = {
		{ key = "calendar", text = "Calendar", order = 10, secure = "calendar", click = Waits },
		{ key = "stopwatch", text = "Stopwatch", order = 20, secure = "TimeManagerStopwatchCheck", click = Waits },
	},
	tip = function(owner)
		AskRaids(owner)
		local today = date("*t")
		local rows = {
			{ text = "Realm time", color = C.dim, right = (GameTime_GetGameTime(true)), rightColor = C.text },
			{ text = "Your time", color = C.dim, right = (GameTime_GetLocalTime(true)), rightColor = C.text },
		}
		local daily = Plain(C_DateAndTime.GetSecondsUntilDailyReset())
		if type(daily) == "number" and daily > 0 then
			rows[#rows + 1] = { text = "Daily reset", color = C.dim, right = "in " .. Span(daily), rightColor = C.text }
		end
		local sections, saved = { { rows = rows } }, {}
		for i, raid in ipairs(Saved()) do
			saved[i] = { text = raid.name .. (raid.difficulty and ("  " .. UI.Wrap(C.dim, raid.difficulty)) or ""), color = C.text,
				right = Span(raid.reset), rightColor = C.dim, wrap = false }
		end
		if #saved > 0 then sections[2] = { title = "Saved until it resets", rows = saved } end
		UI.Tip(owner, "Clock", nil, { side = "TOP", note = CALENDAR_WEEKDAY_NAMES[today.wday] .. ", " .. CALENDAR_FULLDATE_MONTH_NAMES[today.month]
			.. " " .. today.day, sections = sections, hints = Hints("clock", "Alarm and settings") })
	end,
	say = function() return Facts.Clock(), C.text end })

-- Each base plugin's priority (Shy.Panel's `priority`). A bar that picks what it shows takes the highest first; on a
-- bar of yours too narrow for all of them the lowest is hidden first. Things that need action soon (gold, ammo,
-- durability) rank above status readouts.
for id, priority in pairs({
	gold = 90, clock = 90, ammo = 85, shards = 85, durability = 80, bags = 70, friends = 70, mail = 65, pet = 65,
	guild = 60, talents = 60, fps = 55, latency = 55, zone = 40, coords = 35, pvp = 30, hearth = 30, volume = 20,
	session = 20,
}) do
	Panel.Add({ id = id, base = true, priority = priority })
end

-- The room every bar keeps for each (Shy.Panel's `sample`): about the most each says on a level 60 character, or
-- each thing it can say. Gold and the clock are measured as they are.
for id, sample in pairs({
	friends = "12", guild = "40", durability = "38%", bags = "Full", ammo = "1200", pet = "Unhappy", shards = "12",
	talents = "12 talents", pvp = "PvP 4:59", fps = "120 fps", latency = "120 ms", volume = { "100%", "Muted" },
}) do
	Panel.Add({ id = id, base = true, sample = sample })
end
-- (Your inn, and the longest the hearthstone's wait reads.)
Panel.Add({ id = "hearth", base = true, sample = function()
	local home = Home()
	return home and (home .. "  " .. Span(K.hour)) or nil
end })

-- In brief (Shy.Panel's `short`): the volume as its picture, in the alert color while muted; the hearthstone as its
-- wait alone (its picture while it's ready).
Panel.Add({ id = "volume", base = true, short = function()
	said.muted = Muted()
	if said.muted then return "", C.alert end
	return "", C.dim
end })
Panel.Add({ id = "hearth", base = true, short = function()
	if not Home() then return nil end
	local left = Cooling()
	if left then return Span(left), C.dim end
	return "", C.text
end })
-- In brief: gold in whole gold, talents as a number.
Panel.Add({ id = "gold", base = true, short = function()
	local money = Shy.Money()
	if money >= COPPER_PER_GOLD then money = money - money % COPPER_PER_GOLD end
	return UI.Money(money, true, K.text), C.text
end })
Panel.Add({ id = "talents", base = true, short = function()
	local now = Talents()
	local n = now and now.unspent or 0
	if n > 0 then return tostring(n), C.alert end
end })
