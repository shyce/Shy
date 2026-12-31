-- What each key does: a class's jobs, the macros made for them, and the items they use from your bags.
--
-- Shy.Keys is one table that all of this folder's files add to, in the order the TOC loads them.
--
-- A job is one ability on one key (Strike, Wall, Potion...). Its macro picks the spell by your stance and by what
-- you've learned, so it keeps working as you level. A job only gets its key once it has something to do: you know
-- one of its spells, or your bags have what it uses. The class addons list the jobs.
--
-- Words used in all of these files:
--   lay out        put the macros on the buttons and bind the keys
--   surface        "keys" (the keyboard) or "pad" (the gamepad). Each is set up separately.
--   solid          a job whose button has the item or spell itself, with no macro
--   stand in       a job uses an easier key until the ability meant for that key is learned
--   pinned         an ability you moved yourself. It isn't moved again until you put it back.
--
-- For class addons and the other files (all out of combat, except the ones that only read):
--   Keys.Apply(addon, jobs, opts, only)     sets the keys up (Apply.lua). only: "keys", "pad" or nil for both.
--   Keys.Revert(addon, surface)             puts back what you had before
--   Keys.Lay(...), Keys.Unlay(...)          the same two, with your hotkeys too
--   Keys.Run(...), Keys.Back(...)           the same two, with a chat message
--   Keys.Watch(addon, jobs, opts)           keeps the keys up to date (Watch.lua)
--   Keys.Has(addon, surface)                whether the keys are set up. surface: "keys" (default), "pad" or "any".
--   Keys.List(jobs, opts, addon)            every key and what it does, as text
--   Keys.At(jobs, opts, level, addon)       the keys at a level: job -> { key, name, icon, ... }
--   Keys.Story(jobs, opts, addon)           the keys at every level, and what changes at each
--   Keys.Text(job)                          a job's macro, or nil if it can't be written now
--   Keys.Bags()                             the best item of each kind in your bags: kind -> item ID
--
-- A job's fields:
--   name       also the macro's name, which shows under the button
--   key, asdf  its key with WASD, and with ASDF
--   what       what it does, in words
--   [1], [2]   its macro's lines. "{78}" is a spell ID, written into the macro as the spell's name.
--   show       the macro's first line, instead of "#showtooltip"
--   supply     { kind, ... }: use the best item of each kind in your bags instead (the kinds are in SUPPLIES).
--              Any lines are added after it. These change how the item is used:
--                me     on yourself
--                friend on a friend, or on you without one
--                over   on the friend under your mouse, or on you
--                turns  one item per press, in the order of the kinds
--                only   only the first kind you have
--                item   the button has the item itself and shows how many you have. No macro.
--                hand   a spell ID: the item is given to this spell, such as food to Feed Pet (Keys.Hand)
--   spell      the button has this spell itself, with no macro. A list: the first one you know.
--   make       a function that returns the macro's lines and an icon, or nil for nothing to do
--   live       the class addon changes the lines itself and then calls Keys.Follow
--   shared     keep the key even if earlier jobs already cast the same spells. Without it the job waits.
--   early      an easy key to use until the ability meant for that key is learned (asdfEarly for ASDF)
--   stay       never stand in on an easier key
--   spare      the binding command to give the key if it does nothing yet
--   by         { [build id] = job or false }: what the key does for that talent build. false: nothing.
--   builds     { [build id] = true }: only these builds have the job
--   race       { [race ID] = job }: what the key does for that race
--   pad        its gamepad spot (Move.lua), or false for none. Without it, the spot comes from its keyboard key.
--   padEarly   the same as early, for the gamepad
--   near, far  whether the gamepad needs it on page 1, or can do without it there. Set by Keys.Pages.
--
-- opts, one table for each class:
--   build      a function that returns the talent build's id and name
--   forms      how many stances have a separate page on the main bar
--   plain      true if the class can also be in no stance
--   knows      a spell the class always has, to test whether macros can check what you know
--   stances    what 1 2 3 are, in words
--   keep       { plain = { spell, ... }, [build id] = { ... } }: the stance to stay in. The first one you know counts.
--   keeps      what the class calls one: "aura", "stance" or "form"
--
-- What the player had is always kept. Before a job takes a button, what was on it is saved, and it goes back when
-- the keys are put back. Until then it also gets a free button, unless one of the new keys does the same thing.
-- What the player changes after that is left alone.
--
-- Saved in the class addon's settings, by character (all three must be in its `keep`):
--   keysMade     the jobs that are set up: [name] = its key, or true for none. Also barsWere: see BarsOn in Apply.lua.
--   keysBuild    the build the keys were set up for
--   keysBefore   what was there before, and where each job was put (Before)

local ADDON, ns = ...
local Shy = Shy

local Keys = {}
Shy.Keys = Keys

-- This addon's settings: hotkeys (yours and the ones set here), keysMove (WASD or ASDF), keysGuide (the How to play
-- card), and keysLog (binding changes). nil until the addon has loaded.
local function DB() return ns.T and ns.T.db end

local ICON = 134400          -- the question mark icon. The game then shows the icon of what the macro casts.
local LONGEST = 255          -- characters in a macro
local FORM_KEYS = 3          -- how many stances get a key: 1 2 3
local SOON = 1               -- seconds to wait after your spells change, so several changes make one update
-- The version of the layout, saved in keysBefore.layout. Keys set up by an older version stay as they are until the
-- player sets them up again (Keys.Old).
--   2: finds macros on the bars by name   3: a key for each kind of item, stances on 1 2 3, racials
--   4: the number row on the two side bars, stances as spells instead of macros
local LAYOUT = 4
local NAMED = 2              -- from this version, a macro missing from its button means the player moved it

local watched = {}           -- { addon, jobs, opts, waiting }, one for each Keys.Watch

-- Constants and shared state for all of these files, in one table because a file can only have 200 locals.
local HOT = {
	-- The left side bar, for the number row, and the right side bar, for Shift + the number row.
	plain = "MULTIACTIONBAR4BUTTON", bar = "MULTIACTIONBAR3BUTTON",
	rows = { "1234567890-=", "QWERT", "ASDFG", "ZXCVB" }, mouse = { "BUTTON4", "BUTTON5" },
	sides = { STRAFELEFT = true, STRAFERIGHT = true, TURNLEFT = true, TURNRIGHT = true },
	never = 9,               -- "[stance:9]" is never true. Used for a stance you don't have.
	feeds = 15,              -- food up to this many levels below your pet still feeds it well
	mine = 20,               -- how much of the food you eat is never given to your pet
	stories = {}, told = 0, tells = 4,   -- Keys.Story's cache, how many are in it, and the most
	-- Basic bindings you use without looking. If the new hotkeys take one, it's listed first and in gold.
	musts = { TOGGLEAUTORUN = true, STARTAUTORUN = true, JUMP = true, TOGGLERUN = true, MOVEANDSTEER = true,
		MOVEFORWARD = true, MOVEBACKWARD = true, STRAFELEFT = true, STRAFERIGHT = true, TURNLEFT = true, TURNRIGHT = true,
		SITORSTAND = true, OPENALLBAGS = true, TOGGLEBACKPACK = true, TOGGLEWORLDMAP = true, TOGGLEMINIMAP = true,
		TOGGLECHARACTER0 = true, TOGGLESPELLBOOK = true, TOGGLETALENTS = true, TOGGLEQUESTLOG = true,
		INTERACTTARGET = true, INTERACTMOUSEOVER = true, TARGETNEARESTENEMY = true, TARGETNEARESTFRIEND = true,
		TOGGLEGAMEMENU = true, OPENCHAT = true, REPLY = true },
	-- The mount macro's second line, and the pattern that finds the whole macro (see HOT.Reclaim).
	ride = "/run if IsMounted() then Dismount() else C_MountJournal.SummonByID(%d) end",
	rides = "^#showtooltip [^\n]+\n/run if IsMounted%(%) then Dismount%(%) else C_MountJournal%.SummonByID%(%d+%) end$",
	-- The version of the gamepad's layout, saved in keysBefore.pad.layout. See LAYOUT.
	--   2: food, water and what a class can't do without on page 1
	padLayout = 2,
	also = 100,              -- a job's `near` from this number up never takes another job's button (Keys.Pages)
	named = 10,              -- the most names in a chat line before "and N more"
	-- These never move to Ctrl + their key, because the layout binds movement itself (Hot.HomeOf).
	moving = { MOVEFORWARD = true, MOVEBACKWARD = true, STRAFELEFT = true, STRAFERIGHT = true, TURNLEFT = true,
		TURNRIGHT = true, MOVEANDSTEER = true },
	home = "CTRL-",          -- what a key did before moves to Ctrl + that key
	homeElse = "ALT-",       -- or to Alt + it if Ctrl + it is in use
	step = 22, stepGap = 10, -- the size of a step's number on the keys page, and the space after it
	followGap = 12, buttons = 12 + 24 + 12 + 20,   -- the button under the choices, and Follow my talents under that
	steer = { STRAFELEFT = "TURNLEFT", STRAFERIGHT = "TURNRIGHT" },   -- what a side key did before it strafed
	-- Your left hand can't reach the arrow keys, so strafing on them doesn't count as having a strafe key.
	away = { LEFT = true, RIGHT = true, UP = true, DOWN = true },
	-- For picking a key: modifiers don't count as a key, and mouse buttons do.
	metas = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true },
	mice = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" },
}

-- Binding command -> the bar's action page. The main bar isn't here because its page changes.
local PAGES = {
	MULTIACTIONBAR1BUTTON = BOTTOMLEFT_ACTIONBAR_PAGE,
	MULTIACTIONBAR2BUTTON = BOTTOMRIGHT_ACTIONBAR_PAGE,
	MULTIACTIONBAR3BUTTON = RIGHT_ACTIONBAR_PAGE,
	MULTIACTIONBAR4BUTTON = LEFT_ACTIONBAR_PAGE,
}

---------------------------------------------------------------------------
-- Items in your bags
---------------------------------------------------------------------------

-- kind -> spells. An item is of this kind if using it casts a spell with one of their names.
local SUPPLIES = {
	food = { 433, 1248377 },
	drink = { 430, 1249906 },
	potion = { 439, 21393 },
	mana = { 437 },
	rage = { 6612, 6613, 17528 },
	energy = { 9512 },
	bandage = { 746 },
	healthstone = { 6262, 6263, 5720, 5723, 11732 },
	soulstone = { 20707 },
	managem = { 5405 },
	-- A rogue's poisons: instant for the main hand, venom (all the others) for the off hand.
	instant = { 8679, 8686, 8688, 11338, 11339, 11340 },
	venom = { 2823, 2824, 11355, 11356, 25351, 3408, 5761, 8693, 11399, 13219, 439465, 439464, 458821, 1214171, 439462 },
	-- Feed Pet, for the key's icon. Pet food is found by the pet's diet instead.
	petfood = { 6991 },
}
local EMPTY = {}
local kinds              -- spell name -> kind
local loading = {}       -- item ID -> true until the game loads it. Watch.lua then checks the bags again.

local function Kinds()
	if kinds then return kinds end
	kinds = {}
	for kind, spells in pairs(SUPPLIES) do
		for _, id in ipairs(spells) do
			local name = C_Spell.GetSpellName(id)
			if name then kinds[name] = kind end
		end
	end
	return kinds
end

-- An item's kind, or nil. Only consumables count, so a belt that casts "Rage" isn't a rage potion.
local function Kind(item)
	local _, _, _, _, _, class = C_Item.GetItemInfoInstant(item)
	if class ~= Enum.ItemClass.Consumable then return nil end
	local spell = C_Item.GetItemSpell(item)
	if not spell then
		if not loading[item] and not C_Item.IsItemDataCachedByID(item) then
			loading[item] = true
			C_Item.RequestLoadItemDataByID(item)
		end
		return nil
	end
	return Kinds()[spell]
end
Keys.Kind = Kind

-- The best item of each kind that you're high enough level to use: kind -> item ID.
-- The best has the highest required level, then the highest item level. Conjured food and water count as CONJURED
-- levels higher, because they're free and disappear when you log out.
local CONJURED = 10
local function Bags()
	local best, rank = {}, {}
	local level = UnitLevel("player")
	local conjured = Shy.KeyConjured or EMPTY
	-- eats: the diets of the pet you have out, by their index in food.names. Hunters get a pet before they learn
	-- Feed Pet, so check that spell first.
	local food, eats = Shy.KeyPetFood, nil
	local feed = food and C_Spell.GetSpellName(SUPPLIES.petfood[1])
	local diets = feed and SecureCmdOptionParse("[known:" .. feed .. "] 1; 0") == "1" and C_PetInfo.GetPetFoodTypes()
	if diets and #diets > 0 then
		eats = {}
		for id, name in ipairs(food.names) do
			for _, diet in ipairs(diets) do
				if diet == name then eats[id] = true end
			end
		end
	end
	local enough = (tonumber(UnitLevel("pet")) or 0) - HOT.feeds
	-- pets: the food ShyQuest keeps for your pet, by item. nil without ShyQuest.
	local quest = eats and Shy.addons.Quest
	local pets, edible = quest and quest.PetFood and quest:PetFood() or nil, {}
	for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local item = C_Container.GetContainerItemID(bag, slot)
			if item and eats and eats[food.items[item] or 0] then
				local _, _, _, _, need = C_Item.GetItemInfo(item)
				need = need or 0
				if need <= level then
					-- The lowest food that still feeds it well, so you keep the good food. Without any, the highest.
					edible[item] = need >= enough and -need or need - 1000
				end
			end
			local kind = item and Kind(item)
			if kind then
				local _, _, _, worth, need = C_Item.GetItemInfo(item)
				need = need or 0
				if need <= level then
					local value = (need + (conjured[item] and CONJURED or 0)) * 10000 + (conjured[item] and 5000 or 0) + (worth or 0)
					if not rank[kind] or value > rank[kind] then best[kind], rank[kind] = item, value end
				end
			end
		end
	end
	-- Your pet never gets your own food. Without ShyQuest, that is the food your food key eats, up to a stack.
	for item, value in pairs(edible) do
		local its
		if pets then its = (pets[item] or 0) > 0 else its = item ~= best.food or C_Item.GetItemCount(item) > HOT.mine end
		if its and (not rank.petfood or value > rank.petfood or (value == rank.petfood and item < best.petfood)) then
			best.petfood, rank.petfood = item, value
		end
	end
	return best
end
Keys.Bags = Bags

-- Feed Pet waits for you to click a food. A macro can't do that with "/use", because you'd eat the food yourself.
-- So Keys.Hand makes a secure button that casts the spell and gives it the item in your bags.
-- Returns the button's name, for "/click". The button can't change in combat, so if the item moves then, it's found
-- again after combat.
local hands = {}   -- spell ID -> its button
local function Lies(item)
	for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			if C_Container.GetContainerItemID(bag, slot) == item then return bag, slot end
		end
	end
end
local function Handed(hand)
	if InCombatLockdown() then return end
	local bag, slot
	if hand.item then bag, slot = Lies(hand.item) end
	hand:SetAttribute("target-bag", bag)
	hand:SetAttribute("target-slot", slot)
end
function Keys.Hand(spell, item)
	local name = "ShyKeysHand" .. spell
	local hand = hands[spell]
	if not hand then
		if InCombatLockdown() then return name end   -- made after combat, when the macros are written again
		hand = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
		-- A macro's /click is a key release, so the button must work without "cast on key down".
		hand:RegisterForClicks("AnyUp", "AnyDown")
		hand:SetAttribute("useOnKeyDown", false)
		hand:SetAttribute("type", "spell")
		hand:SetAttribute("spell", spell)
		hand:RegisterEvent("BAG_UPDATE_DELAYED")
		hand:RegisterEvent("PLAYER_REGEN_ENABLED")
		hand:SetScript("OnEvent", Handed)
		hands[spell] = hand
	end
	hand.item = item
	Handed(hand)
	return name
end

---------------------------------------------------------------------------
-- A job's macro
---------------------------------------------------------------------------

-- A job's macro as text. nil if the game doesn't know a spell's name yet or the text is too long for a macro.
-- best: what Bags() found, if you already have it.
function Keys.Text(job, best)
	local lines = job
	if job.make then
		lines = job.make()
		if not lines then return nil end
	elseif job.supply then
		best = best or Bags()
		local use = job.friend and ("/use " .. Keys.FRIEND .. " item:%d") or job.over and "/use [@mouseover,help,nodead][@player] item:%d"
			or job.me and "/use [@player] item:%d" or "/use item:%d"
		lines = { job.show or "#showtooltip" }
		local held = {}
		for _, kind in ipairs(job.supply) do
			if best[kind] and not (job.only and #held > 0) then held[#held + 1] = best[kind] end
		end
		if job.hand then
			-- With no item, the spell is still cast and waits for you to click one.
			lines[#lines + 1] = "/click " .. Keys.Hand(job.hand, held[1])
		elseif job.turns and #held > 1 then
			-- A healthstone and a potion have separate cooldowns, so two /use lines would use both at once.
			for i, item in ipairs(held) do held[i] = "item:" .. item end
			lines[#lines + 1] = "/castsequence reset=combat " .. table.concat(held, ", ")
		else
			for _, item in ipairs(held) do lines[#lines + 1] = use:format(item) end
		end
		-- Such as the spell that makes a warlock's stone when you have none.
		for _, line in ipairs(job) do lines[#lines + 1] = line end
	end
	local whole = true
	-- "[stance:{768}]" is written with the stance's position on your stance bar, which depends on the ones you've
	-- learned. "{9634|5487}" means whichever of the two you have, for a form that replaces another.
	local at
	local function Place(ids)
		at = at or Keys.Stances() or HOT.stances or EMPTY
		for id in ids:gmatch("%d+") do
			local name = C_Spell.GetSpellName(tonumber(id))
			if name and at[name] then return tostring(at[name]) end
		end
		return tostring(HOT.never)
	end
	local text = table.concat(lines, "\n"):gsub("(stance:)([%d/{}|]+)", function(word, places)
		return word .. (places:gsub("{([%d|]+)}", Place))
	end)
	text = text:gsub("{(%d+)}", function(id)
		local name = C_Spell.GetSpellName(tonumber(id))
		if not name then whole = false end
		return name or ""
	end)
	if whole and #text <= LONGEST then return text end
end

-- Macro targets for the class addons' jobs.
Keys.FRIEND = "[@mouseover,help,nodead][help,nodead][@player]"
Keys.OTHER = "[@mouseover,help,nodead][help,nodead]"   -- a friend, never you
-- With @none the cursor glows and you click who to raise. That's the only way to reach a player who released.
Keys.DEAD = "[@mouseover,help,dead][help,dead][@none]"
-- A macro line for a pet class's attacks: the pet attacks your target, but only when it has no living target. So a
-- damage over time spell on a second enemy doesn't pull it off the first. /petattack ignores @pettarget as a target and
-- uses yours. A plain "/petattack" always sends the pet to your target.
Keys.PET = "/petattack [@pettarget,noexists][@pettarget,dead]"

-- Casts `new` on a friend, or `old` until you've learned `new`.
function Keys.Grows(new, old)
	local known = ("[known:{%d},@mouseover,help,nodead][known:{%d},help,nodead][known:{%d},@player]"):format(new, new, new)
	return ("/cast %s {%d}; %s {%d}"):format(known, new, Keys.FRIEND, old)
end

-- Casts the first of several spells you know. It checks them by ID, because names would make the macro too long.
function Keys.Either(spells)
	local parts = {}
	for i, id in ipairs(spells) do
		parts[i] = (i < #spells and "[known:%d] {%d}" or "{%d}"):format(id, id)
	end
	return "/cast " .. table.concat(parts, "; ")
end

---------------------------------------------------------------------------
-- Jobs every class has
---------------------------------------------------------------------------

-- Adds the item jobs: Shift + Z X C V B for Eat, Drink, Bandage, Healing, and the class's potion.
--   spec.drink    the class uses mana. Without it Shift + X stays empty, so the row is the same for every class.
--   spec.stone    use a healthstone before the potion. Not for warlocks, who have a key for theirs.
--   spec.potion   { name, kind, what }: the class's mana, rage or energy potion
--   spec.with     { [job name] = { field = value } }: fields to change for this class
function Keys.Carried(jobs, spec)
	local function Add(job)
		job.asdf = job.key
		for field, value in pairs(spec.with and spec.with[job.name] or EMPTY) do job[field] = value end
		jobs[#jobs + 1] = job
	end
	Add({ name = "Eat", key = "SHIFT-Z", what = "Eat your best food", supply = { "food" }, item = true })
	if spec.drink then
		Add({ name = "Drink", key = "SHIFT-X", what = "Drink your best water", supply = { "drink" }, item = true })
	end
	Add({ name = "Bandage", key = "SHIFT-C", what = "Bandage the friend under your mouse, or yourself", supply = { "bandage" }, over = true })
	if spec.stone then
		Add({ name = "Healing", key = "SHIFT-V", what = "A healthstone if you carry one, then your best healing potion",
			supply = { "healthstone", "potion" }, turns = true })
	else
		Add({ name = "Healing", key = "SHIFT-V", what = "Drink your best healing potion", supply = { "potion" }, item = true })
	end
	if spec.potion then
		Add({ name = spec.potion.name, key = "SHIFT-B", what = spec.potion.what, supply = { spec.potion.kind }, item = true })
	end
	return jobs
end
Keys.MANA = { name = "Mana", kind = "mana", what = "Drink your best mana potion" }

-- The race's ID, because two races share a file name.
local function Race()
	local _, _, id = UnitRace("player")
	return id
end

-- Going through every mount is slow, so Mount's answer is kept until one of these events or until Keys.gen changes.
-- MOUNT_JOURNAL_USABILITY_CHANGED comes often, such as at every door. It can't change which mounts are yours, so
-- `mine`, the few that are, is kept through it, and only those are asked about.
local mountCache = { dirty = true, mine = nil, mineGen = nil }
local function InvalidateMount(_, event)
	mountCache.dirty = true
	if event == "NEW_MOUNT_ADDED" or event == "MOUNT_JOURNAL_SEARCH_UPDATED" then mountCache.mine = nil end
end
do
	local watch = CreateFrame("Frame")
	-- MOUNT_JOURNAL_SEARCH_UPDATED: the list was rebuilt, for example after you picked a favorite.
	for _, event in ipairs({ "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED", "MOUNT_JOURNAL_SEARCH_UPDATED",
		"PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA" }) do
		watch:RegisterEvent(event)
	end
	watch:SetScript("OnEvent", InvalidateMount)
	Shy:On("SHY_SPELLS", InvalidateMount)
end

-- The mount job's macro lines and icon, or nil if you can't ride any. Favorites come first, then mounts you can use
-- right here, then the fastest.
-- Every character on the account has all collected mounts, even the ones for another class. The game doesn't hide
-- those, and it can say you're able to ride one, because class mounts ask for no riding skill. ns.ClassMounts says
-- which classes can really ride them.
local function Mount()
	local class = select(2, UnitClass("player"))
	local level = UnitLevel("player")
	local gen = Keys.gen or 0
	if not mountCache.dirty and mountCache.class == class and mountCache.level == level and mountCache.gen == gen then
		return mountCache.lines, mountCache.icon
	end
	local mine = mountCache.mineGen == gen and mountCache.mine
	if not mine then
		mine = {}
		for i, id in ipairs(C_MountJournal.GetMountIDs()) do
			if i % 32 == 0 then
				if ns.Pause then ns.Pause() elseif Shy.HubTurn then Shy.HubTurn() end
			end
			local whose = ns.ClassMounts and ns.ClassMounts[id]
			if not whose or whose[class] then
				local _, _, _, _, _, _, _, _, _, hidden, collected = C_MountJournal.GetMountInfoByID(id)
				if collected and not hidden then mine[#mine + 1] = id end
			end
		end
		mountCache.mine, mountCache.mineGen = mine, gen
	end
	local pick, name, icon, worth
	for _, id in ipairs(mine) do
		local called, _, picture, _, usable, _, favorite = C_MountJournal.GetMountInfoByID(id)
		local value = (favorite and 4 or 0) + (usable and 2 or 0) + (ns.FastMounts and ns.FastMounts[id] and 1 or 0)
		-- false: whether you're indoors doesn't matter.
		if (not worth or value > worth) and (usable or C_MountJournal.GetMountUsabilityByID(id, false) == true) then
			pick, name, icon, worth = id, called, picture, value
			if worth == 7 then break end
		end
	end
	local lines
	if pick then
		lines = { "#showtooltip " .. name, HOT.ride:format(pick) }
	else
		icon = nil
	end
	mountCache.dirty, mountCache.class, mountCache.level, mountCache.gen = false, class, level, gen
	mountCache.lines, mountCache.icon = lines, icon
	return lines, icon
end

-- The mount macro's second line as it would be now, or false if you can't ride any mount.
function HOT.Riding()
	local lines = Mount()
	return lines and lines[2] or false
end

-- Adds a job for the mount and one for each racial ability. Each race has two racials, in Shy.KeyRacials:
-- { spell, name, kind = "answer" | "burst" | "utility", CLASS = that class's version of the spell }.
--
-- spots says where a class wants them, by racial spell ID, by kind, and spots.mount for the mount. An entry has a
-- job's key fields (key, asdf, pad, early...), and:
--   by = { [build id] = the same fields, or false for none }
--   over = "Job name"    for that race, the racial replaces this job on its key
-- A racial looks for its spell's entry, then its kind's, then the first free one in the order of Keys.KINDS, and
-- last FALLBACK. Races that use the same entry share one job, with each race's racial in job.race.
Keys.KINDS = { "answer", "burst", "utility" }
local FALLBACK = { { key = "SHIFT-1", asdf = "SHIFT-1", stay = true }, { key = "SHIFT-2", asdf = "SHIFT-2", stay = true } }
local SPOT_FIELDS = { "key", "asdf", "pad", "early", "asdfEarly", "padEarly", "stay" }
function Keys.People(jobs, spots)
	spots = spots or EMPTY
	local mount = { name = "Mount", key = "SHIFT-3", asdf = "SHIFT-3", stay = true,
		what = "Your mount: a favorite first, then your fastest. Press again to dismount", make = Mount }
	for field, value in pairs(spots.mount or EMPTY) do mount[field] = value end
	jobs[#jobs + 1] = mount
	local class = select(2, UnitClass("player"))
	local byName = {}
	for _, job in ipairs(jobs) do byName[job.name] = job end
	local made, order = {}, {}   -- entry -> its job, and the jobs in order
	local races = {}
	for id in pairs(Shy.KeyRacials or EMPTY) do races[#races + 1] = id end
	table.sort(races)
	-- Find every entry first, so the jobs can be added below with all first racials before any second.
	local placed = {}            -- race -> n -> entry
	for _, id in ipairs(races) do
		local pair, taken = Shy.KeyRacials[id], {}
		placed[id] = {}
		for n = 1, 2 do
			local racial = pair[n]
			local cast = racial[class] or racial[1]
			local entry = spots[cast] or spots[racial[1]]
			if not entry or taken[entry] then
				entry = nil
				local first = spots[racial.kind]
				if first and not taken[first] then entry = first end
				for _, kind in ipairs(Keys.KINDS) do
					if not entry and spots[kind] and not taken[spots[kind]] then entry = spots[kind] end
				end
			end
			entry = entry or FALLBACK[n]
			taken[entry] = true
			placed[id][n] = entry
		end
	end
	for n = 1, 2 do
		for _, id in ipairs(races) do
			local racial, entry = Shy.KeyRacials[id][n], placed[id][n]
			local cast = racial[class] or racial[1]
			-- The button has the spell itself. The lines aren't made into a macro. They're only read to see what
			-- the job casts.
			local own = { name = racial[2], what = racial[2], spell = cast, "#showtooltip", ("/cast {%d}"):format(cast) }
			local over = entry.over and byName[entry.over]
			if over then
				over.race = over.race or {}
				over.race[id] = own
				for _, by in pairs(over.by or EMPTY) do
					if by then
						by.race = by.race or {}
						by.race[id] = own
					end
				end
			else
				local job = made[entry]
				if not job then
					-- The job in job.race has the real name. This one only has to be unique.
					job = { name = #order == 0 and "Racial" or ("Racial " .. (#order + 1)), what = "Your racial ability", race = {} }
					for _, field in ipairs(SPOT_FIELDS) do job[field] = entry[field] end
					-- On an easier key, it would move away once that key's ability is learned.
					job.stay = true
					if entry.by then
						job.by = {}
						for build, fields in pairs(entry.by) do
							if fields then
								local copy = { race = job.race }
								for _, field in ipairs(SPOT_FIELDS) do copy[field] = fields[field] end
								copy.stay = true
								job.by[build] = copy
							else
								job.by[build] = false
							end
						end
					end
					made[entry] = job
					order[#order + 1] = job
				end
				job.race[id] = own
			end
		end
	end
	for _, job in ipairs(order) do jobs[#jobs + 1] = job end
	return jobs
end

-- Adds the stances, forms or auras on 1 2 3, as the spells themselves.
-- modes = { plain = { mode, ... }, [build id] = { mode, ... } }. A mode is { name = "Bear Form", spell, ... }, and
-- the first spell you know is used. A build's list replaces the plain one. Use {} for a build with none.
-- WHEEL: on the gamepad, the game shows these classes' stances on a wheel while you hold these two buttons. So they
-- get no gamepad button.
Keys.WHEEL = { DRUID = "LB+LT", PALADIN = "LB+LT", WARRIOR = "RB+RT" }
function Keys.Stays(jobs, modes)
	local wheel = Keys.WHEEL[select(2, UnitClass("player"))] ~= nil
	local function Job(mode)
		local casts, spells = {}, {}
		for i, spell in ipairs(mode) do
			casts[i] = (i < #mode and "[known:{%d}] {%d}" or "{%d}"):format(spell, spell)
			spells[i] = spell
		end
		-- shared = "stays": a stance keeps its button even if another key also casts it. But if two of these jobs
		-- come to the same spell, only the first gets a button.
		return { name = mode.name, what = mode.what or mode.name, spell = #spells == 1 and spells[1] or spells, shared = "stays",
			stay = true, "#showtooltip", "/cast " .. table.concat(casts, "; ") }
	end
	local builds = {}
	for build in pairs(modes) do
		if build ~= "plain" then builds[#builds + 1] = build end
	end
	table.sort(builds)
	for i = 1, FORM_KEYS do
		local first = modes.plain and modes.plain[i]
		for _, build in ipairs(builds) do first = first or modes[build][i] end
		if first then
			local job = Job(first)
			job.key, job.asdf, job.by = tostring(i), tostring(i), {}
			if wheel then job.pad = false end
			for _, build in ipairs(builds) do
				local mode = modes[build][i]
				if not mode then
					job.by[build] = false
				elseif mode ~= first then
					job.by[build] = Job(mode)
				end
			end
			jobs[#jobs + 1] = job
		end
	end
	return jobs
end

-- Says which jobs a class needs on the gamepad's page 1. Without this, a job's page comes from its keyboard key: the
-- whole number row is on page 2, even a warrior's shout. Call it after every other job is added.
--   down    the job for d-pad down, which no key has: what you keep up, or do between fights
--   right   the job for d-pad right, if the class doesn't drink
--   near    jobs to bring to page 1, the most needed first. They get the buttons the build leaves free there.
--   also    jobs to bring if there's still a free button after that. Racials always come last.
--   far     jobs that trade places with the near ones when there's no free button, the least needed first
-- Jobs are given by name. A name can also be a build's version of a job, from `by`.
function Keys.Pages(jobs, pages)
	local near, far = {}, {}
	for i, name in ipairs(pages.near or EMPTY) do near[name] = i end
	for i, name in ipairs(pages.also or EMPTY) do near[name] = HOT.also + i end
	near["Racial"], near["Racial 2"] = 2 * HOT.also, 2 * HOT.also + 1
	for i, name in ipairs(pages.far or EMPTY) do far[name] = i end
	for _, job in ipairs(jobs) do
		if job.name == pages.down then job.pad = "DDOWN" elseif job.name == pages.right then job.pad = "DRIGHT" end
		job.near, job.far = near[job.name], far[job.name]
		for _, own in pairs(job.by or EMPTY) do
			-- false, not nil: with nil, Base would use the value of `job`.
			if own and own.name then own.near, own.far = near[own.name] or false, far[own.name] or false end
		end
	end
	return jobs
end

-- The nth spell that only one race of a class can learn, as a job's `race` table.
-- Shy.KeyGifts: class -> race -> { { spell, name, friend }, ... }. friend: true if it's cast on a friend or you, or
-- "other" if it can't be cast on you. An "other" spell names itself in #showtooltip, or the button would show a
-- question mark while you have no friend targeted.
function Keys.Gifts(class, n)
	local race = {}
	for id, pair in pairs(Shy.KeyGifts and Shy.KeyGifts[class] or EMPTY) do
		local gift = pair[n]
		if gift then
			local other = gift[3] == "other"
			race[id] = { name = gift[2], what = gift[2], other and ("#showtooltip {%d}"):format(gift[1]) or "#showtooltip",
				("/cast %s{%d}"):format(other and (Keys.OTHER .. " ") or gift[3] and (Keys.FRIEND .. " ") or "", gift[1]) }
		end
	end
	return race
end

local function Lines(text)
	return select(2, text:gsub("\n", "\n"))
end

---------------------------------------------------------------------------
-- What you know and what a job can cast
---------------------------------------------------------------------------

-- Whether a macro's [known:...] is true for a spell. With opts.knows, a spell the class always has, this says
-- whether macros can check what you know at all.
local function Learns(spell)
	local name = spell and C_Spell.GetSpellName(spell)
	return name ~= nil and SecureCmdOptionParse("[known:" .. name .. "] 1; 0") == "1"
end

-- The highest rank of a spell in your spellbook, or the spell passed in if you don't have it.
local function Highest(spell)
	local name = C_Spell.GetSpellName(spell)
	if not name then return spell end
	local best, top = spell, -1
	local bank = Enum.SpellBookSpellBank.Player
	for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		for slot = info and info.itemIndexOffset + 1 or 1, info and info.itemIndexOffset + info.numSpellBookItems or 0 do
			local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
			local id = item and item.itemType == Enum.SpellBookItemType.Spell and item.name == name and (item.spellID or item.actionID)
			local level = id and C_Spell.GetSpellLevelLearned(id) or -1
			if id and level >= top then best, top = id, level end
		end
	end
	return best
end

-- A spell's name if you know it, or nil. known: a cache of the answers, spell ID -> name or false.
local function Known(id, known)
	if known[id] == nil then
		local name = C_Spell.GetSpellName(tonumber(id))
		known[id] = name ~= nil and SecureCmdOptionParse("[known:" .. name .. "] 1; 0") == "1" and name or false
	end
	return known[id] or nil
end

local parsedChains = {}   -- chain -> what ParseChain returned
local doesMet = {}        -- reused by Does

-- Splits what comes after "/cast" at each ";". For every part: its spell ID and its [condition] groups. A group's
-- checks are pairs of (spell ID, true if it's "noknown"), and others is the rest of its conditions as text.
local function ParseChain(chain)
	local parsed = parsedChains[chain]
	if parsed then return parsed end
	parsed = {}
	for clause in (chain .. ";"):gmatch("%s*(.-);") do
		local groups = {}
		for group in clause:gmatch("%b[]") do
			local checks, rest = {}, {}
			for cond in group:sub(2, -2):gmatch("[^,]+") do
				local no, id = cond:match("^%s*(n?o?)known:{?(%d+)}?%s*$")
				if id then
					checks[#checks + 1] = id
					checks[#checks + 1] = (no == "no")
				elseif not cond:match("^%s*@") then   -- a target isn't a condition
					rest[#rest + 1] = strtrim(cond)
				end
			end
			table.sort(rest)
			groups[#groups + 1] = { checks = checks, others = table.concat(rest, ",") }
		end
		local id = clause:match("{(%d+)}%s*$")
		parsed[#parsed + 1] = {
			clause = clause,
			id = id,
			numId = id and tonumber(id) or nil,
			groups = #groups > 0 and groups or false,
		}
	end
	parsedChains[chain] = parsed
	return parsed
end

-- The spells a job's macro could cast with what you know now, whatever your stance or target is. It reads the first
-- "#showtooltip <spells>" or "/cast" line.
-- Returns three lists in the same order: the names, the spell IDs, and the macro part each comes from. nil if the
-- job casts nothing.
--   known    the cache for Known
--   shifts   spell ID -> true: stances to leave out, because the key only passes through them
--   every    read all /cast lines instead, and return only the names
local function Does(job, known, shifts, every)
	if job.spell ~= nil then shifts = nil end   -- here the stance is what the key is for
	if every then
		local all = {}
		for _, line in ipairs(job) do
			if line:match("^/cast%s") then
				for _, name in ipairs(Does({ line }, known, shifts) or {}) do all[#all + 1] = name end
			end
		end
		return all
	end
	local chain
	for i, line in ipairs(job) do
		chain = (i == 1 and line:match("^#showtooltip%s+(.+)")) or line:match("^/cast%s+(.+)")
		if chain then break end
	end
	if not chain then return nil end
	local parsed = ParseChain(chain)
	local does, ids, whens = {}, {}, {}
	wipe(doesMet)   -- conditions of earlier parts. A later part with the same ones can never be reached.
	for ci = 1, #parsed do
		local entry = parsed[ci]
		local open, sure = false, false
		local groups = entry.groups
		if not groups then
			open, sure = true, true
		else
			for gi = 1, #groups do
				local group = groups[gi]
				local checks = group.checks
				local holds = true
				for ki = 1, #checks, 2 do
					if (Known(checks[ki], known) ~= nil) == checks[ki + 1] then
						holds = false
						break
					end
				end
				if holds then
					local others = group.others
					if others == "" then
						open, sure = true, true
					elseif not doesMet[others] then
						doesMet[others] = true
						open = true
					end
				end
			end
		end
		if open then
			local id = entry.id
			local name = id and Known(id, known)
			if name and not (shifts and shifts[entry.numId]) then
				does[#does + 1] = name
				ids[#ids + 1] = entry.numId
				whens[#whens + 1] = entry.clause
			end
			if sure then break end
		end
	end
	return does, ids, whens
end

Keys.Does = Does

-- Whether a job has something to do now, followed by what Does returns.
--   best     what Bags() found
--   learns   whether macros can check what you know. If not, every spell job counts as ready.
local function Ready(job, best, learns, known, shifts)
	if job.make then return job.make() ~= nil end
	if job.supply then
		for _, kind in ipairs(job.supply) do
			if best[kind] then return true end
		end
		-- With no item, it's still ready if it can make one, like a warlock's stones.
		local makes = false
		for _, line in ipairs(job) do
			if line:find("^/cast") then makes = true end
		end
		if not makes then return false end
	end
	if not learns then return true end
	local does, ids, whens = Does(job, known, shifts)
	if not does then return true end
	return #does > 0, does, ids, whens
end

---------------------------------------------------------------------------
-- Macros and what's saved
---------------------------------------------------------------------------

-- The action slots of a binding command's button, or nil. A main bar button has one for each stance's page.
local function Slots(command, opts)
	local n = tonumber(command:match("^ACTIONBUTTON(%d+)$"))
	if n then
		local forms = opts.forms or 0
		local slots = {}
		if forms == 0 or opts.plain then slots[1] = n end
		for form = 1, forms do
			slots[#slots + 1] = (NUM_ACTIONBAR_PAGES + form - 1) * NUM_ACTIONBAR_BUTTONS + n
		end
		return slots
	end
	local bar, button = command:match("^(MULTIACTIONBAR%dBUTTON)(%d+)$")
	local page = bar and PAGES[bar]
	if page then return { (page - 1) * NUM_ACTIONBAR_BUTTONS + tonumber(button) } end
end

-- A macro's text without extra line endings. The game can add them when it saves macros, and then the text wouldn't
-- match what was written.
local function Body(text)
	if not text then return nil end
	text = text:gsub("\r", "")
	return (text:gsub("%s+$", ""))
end

-- The index and text of the macro with a name, or nil.
-- any: nil for this character's macros, "account" for the account's, true for both.
local function Find(name, any)
	local account, own = GetNumMacros()
	local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
	for index = base + 1, any ~= "account" and base + own or 0 do
		local found, _, text = GetMacroInfo(index)
		if found == name then return index, Body(text) end
	end
	for index = 1, any and account or 0 do
		local found, _, text = GetMacroInfo(index)
		if found == name then return index, Body(text) end
	end
end

-- This character's table in one of the class addon's settings. It's created if it isn't there yet.
local function Mine(addon, field)
	local db = addon.db
	db[field] = db[field] or {}
	local who = UnitGUID("player")
	db[field][who] = db[field][who] or {}
	return db[field][who]
end

local function Made(addon) return Mine(addon, "keysMade") end

-- What this character had before, and where each job is. Names are job names.
--   slots      [slot] = { kind, id } or false if it was empty. A macro's id is its name.
--              A third value, true, means it was removed because a key does the same thing.
--              "copy" means it was removed because another copy of it is on a free button (homes).
--              A fourth value is the button the player moved it to after the setup. It goes back there first.
--   homes      [slot] = the slot the player's button there was moved from
--   keys       [key] = the binding command given to a key that did nothing
--   placed     [name] = { slot, ... } where the job was put
--   pinned     [name] = { slot, ... } where the player moved it. {} if it's off the bars.
--   spots      [name] = the key chosen for a seldom-pressed job (Spots.lua)
--   last       [name] = the item or spell on a solid job's button. An item stays when you run out.
--   sorts      [name] = "spell" if `last` is a spell
--   account    [name] = true if its macro is an account macro, because the character had no room
--   theirs     { account = { [name] = true }, character = { ... } }: the player's macros from before the first
--              setup. They're never deleted.
--   pad        for the gamepad: { placed, pinned, spots, at = { [name] = spot }, stays, layout = its HOT.padLayout version }
--   surfaces   { keys = true, pad = true }: which are set up. Older saves don't have it, which means the keyboard.
--   stays      [spell name or kind of item] = true if the player's buttons with it stay, though a job the player moved
--              does the same (Pass in Apply.lua). nil in an older save, until the first update.
--   layout     the LAYOUT version. ranked: see Moved in Layout.lua.
local function Before(addon)
	local before = Mine(addon, "keysBefore")
	if before.placed == nil then before.ranked, before.stays = true, {} end
	before.slots, before.keys = before.slots or {}, before.keys or {}
	before.placed, before.pinned = before.placed or {}, before.pinned or {}
	before.account = before.account or {}
	before.last, before.homes, before.sorts = before.last or {}, before.homes or {}, before.sorts or {}
	local pad = before.pad or { stays = {} }
	pad.placed, pad.pinned, pad.spots, pad.at = pad.placed or {}, pad.pinned or {}, pad.spots or {}, pad.at or {}
	before.pad = pad
	return before
end

local function Surfaces(before)
	return before and before.surfaces or { keys = true }
end

-- What a solid job has on its button: "item" or "spell".
local function Sort(name, before)
	return before.sorts[name] or "item"
end

-- A string to compare buttons by. Spells go by name, because the game replaces an old rank with the new one.
local function Ident(kind, id)
	local name = kind == "spell" and C_Spell.GetSpellName(id)
	return name and ("spell:" .. name) or (tostring(kind) .. ":" .. tostring(id))
end

-- Whether a button with (kind, id) has a solid job's item or spell.
local function Owns(name, before, kind, id)
	local item = before.last[name]
	return item ~= nil and kind == Sort(name, before) and Ident(kind, id) == Ident(kind, item)
end

local function Solid(job)
	return job.item == true or job.spell ~= nil
end

-- What to pass to Find for a job's macro.
local function Where(name, before)
	return before.account[name] and "account" or nil
end

-- The names of the character macros made here: name -> true.
-- If you delete a character and make a new one with the same name, the game gives it the old one's macros and
-- ShyKeysCharDB. keysMade goes by GUID, so only this list says those macros were made here. Without it they'd be
-- taken for the player's, and their jobs would never get a key.
local function Ours()
	ShyKeysCharDB = ShyKeysCharDB or {}
	ShyKeysCharDB.macros = ShyKeysCharDB.macros or {}
	return ShyKeysCharDB.macros
end

-- The names of the macros the player made, for before.theirs.
local function Theirs(made)
	local theirs = { account = {}, character = {} }
	local account, own = GetNumMacros()
	local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
	local ours = Ours()
	for index = 1, account do
		local name = GetMacroInfo(index)
		if name then theirs.account[name] = true end
	end
	for index = base + 1, base + own do
		local name = GetMacroInfo(index)
		if name and not made[name] and not ours[name] then theirs.character[name] = true end
	end
	return theirs
end

-- Takes back a mount macro that was written here but is saved as the player's, or isn't saved at all. That happens when
-- the saved settings are lost and the game keeps the macros. A macro of the player's is never rewritten, so the button
-- would keep a mount you can't ride. Nobody else writes these exact lines, so the text proves whose it is.
-- Returns true if it took one back.
function HOT.Reclaim(made, before)
	local took = false
	for _, where in ipairs({ "character", "account" }) do
		local filed = before.theirs and before.theirs[where].Mount
		if filed or not made.Mount then
			local _, text = Find("Mount", where == "account" and where or nil)
			if text and text:find(HOT.rides) then
				if filed then before.theirs[where].Mount = nil end
				if where == "account" then before.account.Mount = true else Ours().Mount = true end
				made.Mount = made.Mount or true
				took = true
			end
		end
	end
	return took
end

-- Adds macros made by an older version, which didn't have the Ours list yet. Returns true if the mount's macro was
-- taken back, because then the keys need a new layout.
local function Owned(made, before)
	local took = HOT.Reclaim(made, before)
	local ours = Ours()
	local theirs = before.theirs and before.theirs.character or EMPTY
	for name in pairs(made) do
		if not ours[name] and not before.account[name] and not theirs[name] and Find(name) then ours[name] = true end
	end
	return took
end

-- Deletes a job's macro and forgets the job, on both surfaces. A macro the player had before is never deleted.
local function Remove(name, made, before)
	local where = Where(name, before)
	local index = Find(name, where)
	local yours = before.theirs and before.theirs[where or "character"][name]
	if index and not yours then DeleteMacro(index) end
	if not where and not yours then Ours()[name] = nil end
	-- A solid job has no macro to delete, so take its item or spell off the buttons.
	local item = before.last[name]
	local pad = before.pad or EMPTY
	if item then
		for _, slots in ipairs({ before.placed[name] or EMPTY, before.pinned[name] or EMPTY,
			pad.placed and pad.placed[name] or EMPTY, pad.pinned and pad.pinned[name] or EMPTY }) do
			for _, slot in ipairs(slots) do
				if Owns(name, before, GetActionInfo(slot)) then
					PickupAction(slot)
					ClearCursor()
				end
			end
		end
	end
	made[name], before.placed[name], before.pinned[name], before.account[name], before.last[name] = nil, nil, nil, nil, nil
	before.sorts[name] = nil
	if pad.placed then pad.placed[name], pad.pinned[name], pad.at[name] = nil, nil, nil end
end

-- Whether this character's keys are set up. surface: "keys" (default), "pad" or "any".
function Keys.Has(addon, surface)
	local who = UnitGUID("player")
	local made = addon.db and addon.db.keysMade and addon.db.keysMade[who]
	-- barsWere isn't a macro. After Revert it can be the only thing left (see BarsBack in Apply.lua).
	local first = made and next(made)
	if first == "barsWere" then first = next(made, first) end
	if first == nil then return false end
	local on = Surfaces(addon.db.keysBefore and addon.db.keysBefore[who])
	if surface == "any" then return on.keys == true or on.pad == true end
	return on[surface or "keys"] == true
end

-- Whether the keys were set up by an older version of the layout. Nothing updates them until the player sets them up
-- again. surface: "keys" (default) or "pad". Each has a separate version, so a new gamepad layout doesn't stop the
-- keyboard's updates.
function Keys.Old(addon, surface)
	if not Keys.Has(addon, surface) then return false end
	local before = addon.db.keysBefore and addon.db.keysBefore[UnitGUID("player")]
	if surface == "pad" then return not (before and before.pad) or before.pad.layout ~= HOT.padLayout end
	return not before or before.layout ~= LAYOUT
end

-- Writes a job's macro. Returns its index, why it couldn't be written, and true if it's new.
--   "yours"  the player has a macro with that name
--   "full"   there's no room for another macro
--   "name"   the game doesn't know a spell's name yet
-- A new macro is an account macro only if the character has no room.
local function Macro(job, made, best, before)
	local text = Keys.Text(job, best)
	if not text then return nil, "name" end
	local where = Where(job.name, before)
	local index, old = Find(job.name, where)
	if index then
		if old == text then
			made[job.name] = made[job.name] or true
			return index
		end
		-- left: made for a deleted character with this name (Ours), so it can be reused.
		local left = not made[job.name] and not where and Ours()[job.name]
		if not made[job.name] and not left then return nil, "yours" end
		-- Fewer lines means you ran out of an item. Keep the old macro, so its button shows what to buy.
		-- A `hand` job's text doesn't name the item, so it never gets shorter that way.
		if job.supply and not job.hand and not left and Lines(text) < Lines(old) then return index end
		EditMacro(index, job.name, ICON, text)
		made[job.name] = made[job.name] or true
		return (Find(job.name, where)), nil, left or nil
	end
	before.account[job.name] = nil
	local account, own = GetNumMacros()
	local character = own < Constants.MacroConsts.MAX_CHARACTER_MACROS
	if not character then
		if account >= Constants.MacroConsts.MAX_ACCOUNT_MACROS then return nil, "full" end
		if Find(job.name, "account") then return nil, "yours" end
		before.account[job.name] = true
	end
	CreateMacro(job.name, ICON, text, character)
	made[job.name] = true
	-- The player deleted a macro they had with this name, so the new one isn't theirs.
	if before.theirs then before.theirs[character and "character" or "account"][job.name] = nil end
	if character then Ours()[job.name] = true end
	return (Find(job.name, Where(job.name, before))), nil, true
end

-- The item or spell ID for a solid job's button, or nil. If you run out of an item, it's the last one you had, so
-- the button shows what to buy.
local function Pick(job, best, before)
	if type(job.spell) == "table" then
		for _, spell in ipairs(job.spell) do
			if Learns(spell) then return Highest(spell) end
		end
		return before.last[job.name]
	elseif job.spell then
		return Highest(job.spell)
	end
	for _, kind in ipairs(job.supply) do
		if best[kind] then return best[kind] end
	end
	return before.last[job.name]
end

-- Macro, but for a solid job: returns the item or spell ID, why there is none ("none": you never had the item), and
-- true if the job is new.
local function Held(job, made, best, before)
	local item = Pick(job, best, before)
	if not item then return nil, "none" end
	local new = made[job.name] == nil
	if not new and before.last[job.name] == nil then
		-- An older version made a macro for this job.
		local where = Where(job.name, before)
		local index = Find(job.name, where)
		local yours = before.theirs and before.theirs[where or "character"][job.name]
		if index and not yours then DeleteMacro(index) end
		before.account[job.name] = nil
	end
	before.last[job.name] = item
	before.sorts[job.name] = job.spell and "spell" or nil
	made[job.name] = made[job.name] or true
	return item, nil, new
end

-- Whether there's room for the macros still to make. scheme: "pad" for the gamepad's.
--   need                how many macros are needed
--   character, account  how many each has room for
--   spill               how many have to be account macros
--   short               how many don't fit anywhere
function Keys.Space(addon, jobs, opts, scheme)
	opts = opts or {}
	local made = addon.db and addon.db.keysMade and addon.db.keysMade[UnitGUID("player")] or {}
	local need = 0
	for _, job in ipairs(Keys.Jobs(jobs, opts.build and (opts.build()), scheme)) do
		if job.key and not made[job.name] and not Solid(job) then need = need + 1 end
	end
	local account, own = GetNumMacros()
	local character = Constants.MacroConsts.MAX_CHARACTER_MACROS - own
	local shared = Constants.MacroConsts.MAX_ACCOUNT_MACROS - account
	return { need = need, character = character, account = shared,
		spill = math.max(0, math.min(need - character, shared)), short = math.max(0, need - character - shared) }
end

-- For the files after this one.
ns.Bags, ns.Before, ns.Does, ns.EMPTY = Bags, Before, Does, EMPTY
ns.FORM_KEYS, ns.Find, ns.HOT, ns.Held = FORM_KEYS, Find, HOT, Held
ns.ICON, ns.Ident, ns.Kind, ns.LAYOUT = ICON, Ident, Kind, LAYOUT
ns.Learns, ns.Lines, ns.Macro, ns.Made = Learns, Lines, Macro, Made
ns.Mine, ns.NAMED, ns.Owns, ns.PAGES = Mine, NAMED, Owns, PAGES
ns.Pick, ns.Race, ns.Ready, ns.Remove = Pick, Race, Ready, Remove
ns.SOON, ns.SUPPLIES, ns.Slots, ns.Solid = SOON, SUPPLIES, Slots, Solid
ns.Sort, ns.Theirs, ns.Where, ns.loading = Sort, Theirs, Where, loading
ns.Owned = Owned
ns.watched, ns.DB = watched, DB
