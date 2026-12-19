-- Restocking as a route errand: food, water, potions, ammo and spell reagents.
--   Carry: how many of each to keep, and a quarter of that as the point to refill. Automatic goes
--     by level, class and talents (Auto); the options set an amount per kind, 0 for off.
--   Food and water, automatic: what one fight costs this character (taken from the bags, out of
--     combat and with no vendor, bank, mail, trade or craft open, over the fights fought while
--     carrying some; a guess by class and talents until enough are seen), times the fights before
--     the next vendor on the way (the guide's places, else the log's quests). Short of what those
--     fights take is running low. It comes in whole stacks, one at least: a part stack takes a slot all the same.
--   Ammo, automatic: arrows for a bow or crossbow, bullets for a gun. What one fight costs is the ammo gone
--     between its start and end (a guess by class until enough are seen), times the fights before the next
--     seller, in whole stacks. Any of the right kind you can shoot counts; the best for your level is bought.
--     A quiver or pouch you wear is filled: what it holds is the least you carry, and a vendor offers to fill
--     it while a stack still fits.
--     Sellers seen in play are noted apart (T.db.shots): the older lists never looked for ammo.
--   Pet food, a hunter's: a stack of what the pet eats and still feeds it well (FEEDS item levels under its
--     own), looted or bought. Its diet and level are read while it is out, or at a stable master, and kept for
--     when it isn't. Letting it go (the game's abandon, or a stable with no pet out) forgets it.
--   Topping up: not low, but short of TOP_UP of the carry, in a town with a seller: a row to top up there.
--   Counted: food, drink and potions the character can use that restore at least GOOD of a full
--     bar, or of the best sold for the level when that is less; a weaker one for its share of that.
--     A reagent counts while one of its spells is known and no later rank has replaced it.
--   Bought: the cheapest a vendor sells that fills the bar at once, else the strongest, within
--     SHARE of the gold left after training.
--   Sellers: Data/Supplies.lua, replaced per vendor by what their window showed (T.db.stock).
--   Potions: a vendor keeps a few and runs out, so one who sells them is a stop of its own that
--     never leads, and stays a seller whatever their window showed; a window without any, or a
--     word from the stop's menu, puts them aside for OUT_FOR (T.db.soldOut).
--   Makings: what something made by hand is short of that vendors sell (Supplies.Mats, set by
--     whoever makes it) is bought like a reagent.
-- T:Supplies(ids) tells a vendor window what to offer from its goods. Nothing is bought for you unless
-- "Buy what you need" is on (off by default): then a vendor's window buys what a quest in the log still
-- needs and what restocking asks for within its gold, never anything the game would ask about first
-- (another currency, a high price, no refund). Holding Shift as it opens leaves it to the player.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide
local UI = Shy.UI

local Supplies = {}
ns.Supplies = Supplies

T.defaults.supplies = {
	on = true,               -- a vendor as a stop on the card when running low
	auto = false,            -- buy what quests and restocking need on opening a vendor's window
	quiver = true,           -- a hunter's better quiver or pouch as an errand
	carry = {},              -- amounts set by hand, by kind: water, food, heal, mana, ammo, reagents (unset: automatic)
}
T.defaults.stock = {}        -- what a vendor's list showed of these goods, by NPC: "159,1179"
T.keep.stock = true          -- read from the game: per account, not per profile
T.defaults.shots = {}        -- the same of arrows and bullets: "2512,2516"
T.keep.shots = true
T.defaults.soldOut = {}      -- when a vendor was last out of potions, by NPC: time()
T.keep.soldOut = true

-- Kinds measured by what they restore: the item's field, the bar it fills, and its names.
-- limited: vendors keep a few of it and run out.
local SIZED = {
	water = { field = "water", share = "waterShare", bar = "mana", label = "Water", word = "water" },
	food = { field = "food", share = "foodShare", bar = "health", label = "Food", word = "food" },
	heal = { field = "heal", bar = "health", label = "Healing potions", word = "healing potions", limited = true },
	mana = { field = "mana", bar = "mana", label = "Mana potions", word = "mana potions", limited = true },
}
local ORDER = { "water", "food", "heal", "mana" }
-- How much a class leans on mana; a table is by talent tab, in the talent window's order, and
-- `early` before the first talent (a druid casts Wrath until it has forms). A judgement no game
-- table holds. A class not listed goes by whether it has mana.
local ROLE = {
	WARRIOR = "melee", ROGUE = "melee", MAGE = "caster", PRIEST = "caster", WARLOCK = "drain", HUNTER = "pet",
	DRUID = { "caster", "hybrid", "caster", early = "caster" },
	PALADIN = { "caster", "hybrid", "hybrid" },
	SHAMAN = { "caster", "hybrid", "caster" },
}
-- Food and drink a fight costs, by role, until the character's own is known.
-- drain: health made into mana (Life Tap); pet: the pet takes the hits.
local GUESS = {
	caster = { water = 0.6, food = 0.15 }, hybrid = { water = 0.3, food = 0.3 }, melee = { water = 0, food = 0.45 },
	drain = { water = 0.35, food = 0.35 }, pet = { water = 0.25, food = 0.25 },
}
local LEARNED = { "water", "food" }
-- Ammo: what each letter of the data is, and what a fight costs a class until its own is known. A pet holds
-- a hunter's fights while it shoots; anyone else shoots only to pull.
local AMMO = { a = { label = "Arrows", word = "arrows" }, b = { label = "Bullets", word = "bullets" } }
local SHOTS = { HUNTER = 8 }
local MOST_AMMO = 1000       -- five stacks at most, unless the quiver or pouch you wear holds more
-- A hunter's pet food: a stack of something it eats, low at a quarter. Food this many item levels under the
-- pet's still feeds it well; the plainest of that is bought, the good food is yours.
local PET_FOOD, FEEDS = 20, 15
local PRIOR = 15             -- fights the guess weighs as
local KEEP = 150             -- fights remembered: older ones fade
local MARGIN = 1.25          -- carried over what the fights ahead take
local LEAST_FIGHTS = 20      -- enough for this many whatever lies ahead
local MOST_FIGHTS = 150      -- fights ahead reckoned with, at most
local LOG_FIGHTS = 60        -- ... with no guide: about an hour's
local MOST_CARRY = 80
local TOP_UP = 0.5           -- in a town with a seller, short of this share of the carry: a row to top up
local TOWN = 300             -- yards: a place this near a seller is a stop to restock at
local AHEAD = 40             -- guide places looked at for the fights ahead
local AGAIN = 30             -- seconds the fights ahead are kept while the guide's place stays
local BACKPACK, LAST_BAG = 0, 4    -- Enum.BagIndex.Backpack to Bag_4
local GOOD = 0.5             -- restores at least this share of the bar, or of the best sold, to count
local COMMON = 5             -- sellers an item needs to set what "the best sold" is
local SHARE = 1 / 3          -- of the gold left after training, this much at most goes to supplies
local REAGENT_MOST = 20      -- automatic: one stack of a reagent, up to this many
local LISTED = 800           -- yards: running low, a seller this near gets a row on the card
local LISTED_OUT = 2000      -- the same with no food or water left
local OUT_REACH = 300        -- yards: with none left, a seller this near counts as on the way
local FAR = 300              -- yards a seller is set back by for each kind they don't sell
local WEAK = 300             -- ... and for each they have only weaker of than the best sold
local OUT_FOR = 15 * 60      -- seconds a vendor out of potions is left alone

local items                  -- food, drink, potions, reagents and makings, by item
local shots                  -- arrows and bullets, by item: { id, ammo (a or b), level, price, lot, stack, sold }
local shotsOf                -- the same by kind: a or b -> { shot, ... }, and stack: the most that stack
local quivers                -- quivers and ammo pouches, by item: { id, holds (a or b), level, price, lot, slots, haste, sold }
local apart                  -- ammo, quivers and pouches by item: what vendors' windows note on a list of its own
local firing                 -- the ammo the ranged weapon worn shoots, as last worked out: a, b or nil
local fightAmmo              -- the ammo held as a fight began: { kind, count }
local fed, diets             -- what a pet eats, by item: { diet, ilvl }; and the diets' names, by number
local pet                    -- a hunter's pet as last seen out (Mine().pet), worked out in Work: { eats, names, level }
local sellers                -- NPC -> { [item] = true }
local quiversSold            -- the quivers and pouches someone sells: { [item] = true }, built with `sellers`
local potions                -- NPC -> { [item] = true }: the potions the data has them sell
local stockAt = 0            -- bumps when a vendor's list is noted
local stale = true
local state                  -- last result of Work
local put = false            -- "Not now": no stop until stocked up again
local bars = { health = 0, mana = 0 }
local tab, tabStale = nil, true
local best = {}              -- kind -> { level, amount }
local counted = {}           -- kind -> food or drink of it in the bags, as last counted
local open = {}              -- windows open that take or give things: vendor, bank, mail, trade, crafting
local closed = 0             -- GetTime() one of those last closed
local ahead = {}             -- the fights before the next vendor, by kind: { key, at, fights }
local SellerNear

local function Fields(text)
	local out = {}
	for field in (text .. "^"):gmatch("(.-)%^") do out[#out + 1] = field end
	return out
end

local NONE = {}

local function Load()
	if items then return end
	items = {}
	for id, text in pairs(ns.data.supplies or NONE) do
		local f = Fields(text)
		local health, mana = tonumber(f[3]) or 0, tonumber(f[4]) or 0
		local foodShare, waterShare = (f[8] or ""):match("^(%d+)/(%d+)$")
		local potion = f[1] == "p"
		local sold = f[9] or ""
		local _, commas = sold:gsub(",", ",")
		items[id] = {
			id = id, level = tonumber(f[2]) or 0,
			food = potion and 0 or health, water = potion and 0 or mana,
			heal = potion and health or 0, mana = potion and mana or 0,
			foodShare = tonumber(foodShare) or 0, waterShare = tonumber(waterShare) or 0,
			price = tonumber(f[5]) or 0, lot = math.max(1, tonumber(f[6]) or 1),
			sold = sold, common = sold ~= "" and commas + 1 >= COMMON, potion = potion, stack = math.max(1, tonumber(f[10]) or 1),
		}
	end
	for id, text in pairs(ns.data.mats or NONE) do
		local f = Fields(text)
		items[id] = { id = id, reagent = true, mat = true, level = 0, stack = math.max(1, tonumber(f[1]) or 1),
			price = tonumber(f[2]) or 0, lot = math.max(1, tonumber(f[3]) or 1), spells = NONE, sold = f[4] or "" }
	end
	for id, text in pairs(ns.data.reagents or NONE) do
		local f = Fields(text)
		local spells = {}
		for spell, later in (f[4] or ""):gmatch("(%d+)>?(%d*)") do
			spells[#spells + 1] = { tonumber(spell), tonumber(later) }
		end
		items[id] = { id = id, reagent = true, level = 0, stack = math.max(1, tonumber(f[1]) or 1),
			price = tonumber(f[2]) or 0, lot = math.max(1, tonumber(f[3]) or 1), spells = spells, sold = f[5] or "" }
	end
	shots, shotsOf = {}, { a = { stack = 1 }, b = { stack = 1 } }
	for id, text in pairs(ns.data.ammo or NONE) do
		local f = Fields(text)
		local shot = { id = id, ammo = f[1], level = tonumber(f[2]) or 0, price = tonumber(f[3]) or 0,
			lot = math.max(1, tonumber(f[4]) or 1), stack = math.max(1, tonumber(f[5]) or 1), sold = f[6] or "" }
		shots[id] = shot
		local kind = shotsOf[shot.ammo]
		if kind then
			kind[#kind + 1] = shot
			kind.stack = math.max(kind.stack, shot.stack)
		end
	end
	quivers, apart = {}, {}
	for id, text in pairs(ns.data.quivers or NONE) do
		local f = Fields(text)
		quivers[id] = { id = id, holds = f[1], level = tonumber(f[2]) or 0, price = tonumber(f[3]) or 0, lot = 1,
			slots = tonumber(f[4]) or 0, haste = tonumber(f[5]) or 0, sold = f[6] or "" }
		apart[id] = quivers[id]
	end
	for id, shot in pairs(shots) do apart[id] = shot end
	fed, diets = {}, {}
	for id, text in pairs(ns.data.petfood or NONE) do
		local diet, ilvl = text:match("^(%d+)%^(%d+)")
		fed[id] = { diet = tonumber(diet), ilvl = tonumber(ilvl) or 0 }
	end
	for name in (ns.data.diets or ""):gmatch("[^,]+") do diets[#diets + 1] = name end
end

-- Who sells what: the data's lists, or for a vendor whose window was seen, that list, and with
-- it the potions the data has them sell (a window read while they were out says nothing).
local function Sellers()
	if sellers then return sellers end
	Load()
	sellers, potions = {}, {}
	local seen = T.db.stock
	for id, item in pairs(items) do
		for digits in item.sold:gmatch("%d+") do
			local npc = tonumber(digits)
			if seen[npc] == nil then
				sellers[npc] = sellers[npc] or {}
				sellers[npc][id] = true
			end
			if item.potion then
				potions[npc] = potions[npc] or {}
				potions[npc][id] = true
			end
		end
	end
	for npc, text in pairs(seen) do
		local shop
		for digits in text:gmatch("%d+") do
			local id = tonumber(digits)
			if items[id] then
				shop = shop or {}
				shop[id] = true
			end
		end
		for id in pairs(potions[npc] or NONE) do
			shop = shop or {}
			shop[id] = true
		end
		sellers[npc] = shop
	end
	-- Ammo and quivers by their own lists: the data's, or what a vendor's window showed of them.
	local shown = T.db.shots
	quiversSold = {}
	for id, shot in pairs(apart) do
		for digits in shot.sold:gmatch("%d+") do
			local npc = tonumber(digits)
			if shown[npc] == nil then
				sellers[npc] = sellers[npc] or {}
				sellers[npc][id] = true
				if quivers[id] then quiversSold[id] = true end
			end
		end
	end
	for npc, text in pairs(shown) do
		for digits in text:gmatch("%d+") do
			local id = tonumber(digits)
			if apart[id] then
				sellers[npc] = sellers[npc] or {}
				sellers[npc][id] = true
				if quivers[id] then quiversSold[id] = true end
			end
		end
	end
	return sellers
end

-- Whether a vendor was out of potions a moment ago.
local function Out(npc)
	local at = T.db.soldOut[npc]
	return at ~= nil and time() - at < OUT_FOR
end

local function Name(id)
	return C_Item.GetItemNameByID(id) or D.Name("items", id) or "supplies"
end

local function Coins(copper)
	return UI.Money(copper, false, 11)
end

-- This character's choices and what they use: { off = { [reagent] = true }, use = { [kind] =
-- { taken, fights } } }.
local function Mine()
	local mine = ns.char.supplies
	if not mine then
		mine = { off = {} }
		ns.char.supplies = mine
	end
	if not mine.use then
		mine.use = {}
		for _, kind in ipairs(LEARNED) do mine.use[kind] = { taken = 0, fights = 0 } end
	end
	mine.use.ammo = mine.use.ammo or { taken = 0, fights = 0 }
	return mine
end

-- The ammo the ranged weapon worn shoots: a for arrows (a bow or crossbow), b for bullets (a gun), else nil.
local function Firing()
	local ranged = GetInventoryItemID("player", INVSLOT_RANGED)
	if not ranged then return nil end
	local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(ranged)
	if class ~= Enum.ItemClass.Weapon then return nil end
	local weapon = Enum.ItemWeaponSubclass
	if sub == weapon.Bows or sub == weapon.Crossbow then return "a" end
	return sub == weapon.Guns and "b" or nil
end

-- Keeps what a hunter's pet eats and its level with the character.
local function KeepPet(names, level)
	if not names or #names == 0 or not level or issecretvalue(level) then return end
	local eats, said = {}, {}
	for _, name in ipairs(names) do
		if not issecretvalue(name) then
			said[#said + 1] = name
			for index, diet in ipairs(diets) do
				if diet == name then eats[#eats + 1] = index end
			end
		end
	end
	Mine().pet = { eats = table.concat(eats, ","), names = table.concat(said, ", "), level = level }
end

-- The pet let go: the one out (the game's abandon with no pet named), or, at a stable master, whoever stands in
-- the slot for the pet you have out (CURRENT, as the game's stable window has it). Nothing there: no pet to feed.
local CURRENT = 1
function Supplies.PetGone()
	if ns.char then Mine().pet = nil end
	stale = true
	ns.RefreshErrands()
end

local function Stabled()
	if not ns.char or UnitClassBase("player") ~= "HUNTER" then return end
	local info = C_StableInfo.GetStablePetInfo(CURRENT)
	if not info then
		Supplies.PetGone()
	else
		KeepPet(C_StableInfo.GetStablePetFoodTypes(CURRENT), info.level)
		stale = true
		ns.RefreshErrands()
	end
end
hooksecurefunc(C_PetInfo, "PetAbandon", function(number)
	if number == nil and UnitClassBase("player") == "HUNTER" then Supplies.PetGone() end
end)

-- A hunter's pet: what it eats (diet numbers as keys), the game's names for them, and its level. Read while it
-- is out, or from the stable master's window, and kept with the character, so a pet dismissed or dead still gets
-- fed. Gone once it is let go. nil for anyone else.
-- (Work runs at every change in the bags: the pet's diet is asked of the game only once it's said to have changed
-- (petRead, UNIT_PET) or its level moved, and what's kept is read into a table once.)
local petRead, parsed, parsedFrom = false, nil, nil
local function Pet()
	if UnitClassBase("player") ~= "HUNTER" then return nil end
	local mine = Mine()
	if UnitExists("pet") then
		local level = UnitLevel("pet")
		if not petRead or not mine.pet or mine.pet.level ~= level then
			KeepPet(C_PetInfo.GetPetFoodTypes(), level)
			petRead = true
		end
	end
	local kept = mine.pet
	if not kept or kept.eats == "" then return nil end
	if parsedFrom ~= kept then
		local eats = {}
		for digits in kept.eats:gmatch("%d+") do eats[tonumber(digits)] = true end
		parsed, parsedFrom = { eats = eats, names = kept.names, level = kept.level }, kept
	end
	return parsed
end

-- Whether the pet eats an item, and whether it feeds it well (not too far under its level).
local function Feeds(id)
	local food = pet and fed[id]
	if not food or not pet.eats[food.diet] then return false, false end
	return true, food.ilvl >= pet.level - FEEDS
end

-- Whether a quiver or pouch beats another: more slots and shots no slower, or faster shots and as many slots.
local function Roomier(quiver, than)
	return (quiver.slots > than.slots and quiver.haste >= than.haste) or (quiver.haste > than.haste and quiver.slots >= than.slots)
end

-- What holds the ammo you shoot: the best quiver (arrows) or pouch (bullets) of that kind you wear, or nil; and
-- whether a new one has somewhere to go (a bag slot free, or one of the other kind to swap out).
local function Holder(kind)
	local best, room = nil, false
	for bag = BACKPACK + 1, LAST_BAG do
		local id = GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(bag))
		local quiver = id and quivers[id]
		if not id or (quiver and quiver.holds ~= kind) then
			room = true
		elseif quiver and (not best or Roomier(quiver, best)) then
			best = quiver
		end
	end
	return best, room
end

-- How much ammo of a kind the quiver or pouch you wear holds when full: its slots in whole stacks. 0 with none.
local function Holds(kind)
	local worn = Holder(kind)
	return worn and worn.slots * shotsOf[kind].stack or 0
end

-- How much ammo of a kind the bags hold that you can shoot at your level. held: the bags' counts, by item, when
-- they were just walked (Work); else each of that kind is asked of the game.
local function Held(kind, level, held)
	local count = 0
	for _, shot in ipairs(shotsOf[kind] or NONE) do
		if shot.level <= level then
			if held then
				count = count + (held[shot.id] or 0)
			else
				count = count + C_Item.GetItemCount(shot.id)
			end
		end
	end
	return count
end

-- The character

local function ReadBars()
	local health, mana = UnitHealthMax("player"), UnitPowerMax("player", Enum.PowerType.Mana)
	if health and not issecretvalue(health) then bars.health = health end
	if mana and not issecretvalue(mana) then bars.mana = mana end
end

-- The talent tab with the most points, or nil before the first.
local function Tab(spec)
	if not tabStale then return tab end
	tabStale, tab = false, nil
	local config = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
	if not config then return nil end
	local most = 0
	for _, group in ipairs(C_Traits.GetGroupCurrencyInfo(config, spec.tabs)) do
		local purse = group.currencyInfos[1]
		local spent = purse and purse.spent
		if spent and not issecretvalue(spent) and spent > most then
			for index, id in ipairs(spec.tabs) do
				if id == group.traitNodeGroupID then tab, most = index, spent end
			end
		end
	end
	return tab
end

local function Role()
	local class = UnitClassBase("player")
	local role = class and ROLE[class]
	if type(role) == "table" then
		local spec = Shy.Build and Shy.Build.Class()
		local picked = spec and Tab(spec)
		if not picked and role.early then return role.early end
		return spec and role[picked or spec.tab] or "hybrid"
	end
	return role or (bars.mana > 0 and "hybrid" or "melee")
end

-- Whether the character can conjure this kind.
local function Makes(kind)
	local list = ns.data.conjure and ns.data.conjure[kind]
	for spell in (list or ""):gmatch("%d+") do
		if C_SpellBook.IsSpellKnown(tonumber(spell)) then return true end
	end
	return false
end

-- Whether a spell the character casts uses this reagent.
local function Used(item)
	for _, spell in ipairs(item.spells) do
		if C_SpellBook.IsSpellKnown(spell[1]) and not (spell[2] and C_SpellBook.IsSpellKnown(spell[2])) then return true end
	end
	return false
end

-- Learning what a fight costs

-- Food and drink in the bags, by kind: whatever restores any of it.
local function Count()
	local found, seen = { water = 0, food = 0 }, {}
	for bag = BACKPACK, LAST_BAG do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local id = C_Container.GetContainerItemID(bag, slot)
			local item = id and not seen[id] and items[id]
			if item and not item.reagent and not item.potion then
				seen[id] = true
				local count = C_Item.GetItemCount(id)
				for _, kind in ipairs(LEARNED) do
					local about = SIZED[kind]
					if item[about.field] > 0 or item[about.share] > 0 then found[kind] = found[kind] + count end
				end
			end
		end
	end
	return found
end

-- The bags changed: one of a kind gone, with nothing open to sell, store, send, trade or cook it,
-- out of combat and alive, was eaten or drunk. (One at a time: a stack gone at once was not.)
local function Track()
	Load()
	local now, use = Count(), Mine().use
	local quiet = next(open) ~= nil or GetTime() - closed < 2 or InCombatLockdown() or UnitIsDeadOrGhost("player")
	for _, kind in ipairs(LEARNED) do
		local was = counted[kind]
		if was and was - now[kind] == 1 and not quiet then use[kind].taken = use[kind].taken + 1 end
		counted[kind] = now[kind]
	end
end

-- A fight began: counted for each kind carried (a fight with none says nothing of what it costs).
local function Fought()
	local use = Mine().use
	for _, kind in ipairs(LEARNED) do
		if (counted[kind] or 0) > 0 then
			local mine = use[kind]
			mine.taken = mine.taken * (1 - 1 / KEEP)
			mine.fights = mine.fights * (1 - 1 / KEEP) + 1
		end
	end
end

-- A fight began, or ended: the ammo it took. (Nothing else takes ammo in a fight: no vendor, no trade.)
local function Shooting(began)
	Load()
	local kind = Firing()
	if began then
		fightAmmo = kind and { kind = kind, count = Held(kind, UnitLevel("player")) } or nil
		return
	end
	local was = fightAmmo
	fightAmmo = nil
	if not was or was.count == 0 or kind ~= was.kind or UnitIsDeadOrGhost("player") then return end
	local fired = was.count - Held(kind, UnitLevel("player"))
	if fired < 0 then return end
	local use = Mine().use.ammo
	use.taken = use.taken * (1 - 1 / KEEP) + fired
	use.fights = use.fights * (1 - 1 / KEEP) + 1
end

-- What a fight costs of a kind, and whether that is the character's own (enough fights seen).
local function Rate(kind)
	if kind == "ammo" then
		local mine = Mine().use.ammo
		return (mine.taken + (SHOTS[UnitClassBase("player")] or 0) * PRIOR) / (mine.fights + PRIOR), mine.fights >= PRIOR
	end
	local mine, guess = Mine().use[kind], GUESS[Role()] or GUESS.hybrid
	return (mine.taken + guess[kind] * PRIOR) / (mine.fights + PRIOR), mine.fights >= PRIOR
end

-- Whether a shop has any of a kind.
local function Sells(shop, kind)
	if kind == "ammo" then
		for id in pairs(shop) do
			if shots[id] and shots[id].ammo == firing then return true end
		end
		return false
	end
	local field = SIZED[kind].field
	for id in pairs(shop) do
		local item = items[id]
		if item and not item.reagent and item[field] > 0 then return true end
	end
	return false
end

-- The fights before the next vendor of a kind: the guide's places up to the first by a seller
-- after some fighting, else everything the log's quests still ask.
local function SameAhead(rec, guide, stepIdx, gStamp, lStamp, side, ammoKind)
	return rec ~= nil and rec.guide == guide and rec.step == stepIdx and rec.gStamp == gStamp
		and rec.lStamp == lStamp and rec.side == side and rec.stock == stockAt
		and rec.shops == D.shopsVersion and rec.firing == ammoKind
end

local function AheadPlaces(over)
	local main = G.active and G.active[1]
	local guide, stepIdx = main and G.current or nil, main and main.step.index or 0
	local gStamp, lStamp, side = G.stamp, L.stamp, L.Side()
	local seen = ahead.places
	if seen and seen.guide == guide and seen.step == stepIdx and seen.gStamp == gStamp and seen.lStamp == lStamp then
		return seen.list, false
	end
	local list = G.Places and G.Places(AHEAD, over)
	if not list then
		if over then return nil, true end
		list = NONE
	end
	ahead.places = { guide = guide, step = stepIdx, gStamp = gStamp, lStamp = lStamp, side = side, list = list }
	return list, true
end

local function Ahead(kind, over)
	local main = G.active and G.active[1]
	local guide, stepIdx = main and G.current or nil, main and main.step.index or 0
	local gStamp, lStamp, side = G.stamp, L.stamp, L.Side()
	local ammoKind = kind == "ammo" and firing or false
	local kept = ahead[kind]
	if SameAhead(kept, guide, stepIdx, gStamp, lStamp, side, ammoKind) then return kept.fights, false end
	local places = AheadPlaces(over)
	if not places then return nil, true end
	local fights = 0
	if #places > 0 then
		for _, place in ipairs(places) do
			if fights > 0 and place.north then
				if SellerNear(place.continent, place.north, place.west, TOWN, kind) then break end
			end
			for _, task in ipairs(place.tasks) do
				fights = fights + (task.quest and R.Fights(task.quest, task.objective) or R.FightsOf(task.item, task.need))
			end
			if fights >= MOST_FIGHTS then break end
		end
	else
		-- (Not where the vendors are between them: the log's quests are taken as one trip, LOG_FIGHTS at most.)
		for id in pairs(L.entries or NONE) do
			for index in ipairs(L.Goals(id)) do fights = fights + R.Fights(id, index) end
		end
		fights = math.min(fights, LOG_FIGHTS)
	end
	fights = math.min(MOST_FIGHTS, math.floor(fights + 0.5))
	ahead[kind] = { guide = guide, step = stepIdx, gStamp = gStamp, lStamp = lStamp, side = side,
		stock = stockAt, shops = D.shopsVersion, firing = ammoKind, fights = fights }
	return fights, true
end

-- The most a commonly sold item of a kind restores at this level, and how many of it stack.
-- Then the level its tier begins at: food and drink swap to a stronger tier at a few levels (5, 15, 25...), as
-- the data has them: the highest level a commonly sold one of the kind is for, of those you can use.
local function Best(kind, level)
	local known = best[kind]
	if known and known[1] == level then return known[2], known[3], known[4] end
	local most, stack, tier, field = 0, 1, 0, SIZED[kind].field
	for _, item in pairs(items) do
		if item.common and item.level <= level and item[field] > 0 then
			if item[field] > most then most, stack = item[field], item.stack end
			if item.level > tier then tier = item.level end
		end
	end
	best[kind] = { level, most, stack, tier }
	return most, stack, tier
end

-- The automatic amount for a kind, or for a reagent; for food and water also what the fights
-- before the next vendor take.
local function Auto(key, item)
	if item then return math.min(item.stack, REAGENT_MOST) end
	local level, mana = UnitLevel("player"), bars.mana > 0
	if key == "food" or key == "water" then
		if (key == "water" and not mana) or Makes(key) then return 0 end
		local rate = Rate(key)
		if rate <= 0 then return 0 end
		local fights = Ahead(key)
		-- (Whole stacks of what's sold: a part stack takes a bag slot all the same.)
		Load()
		local _, stack = Best(key, level)
		local carry = math.ceil(rate * math.max(fights, LEAST_FIGHTS) * MARGIN / stack) * stack
		return math.min(math.max(MOST_CARRY, stack), carry), math.ceil(rate * fights)
	elseif key == "ammo" then
		local rate = Rate("ammo")
		if not firing or rate <= 0 then return 0 end
		local fights, stack = Ahead("ammo"), shotsOf[firing].stack
		local carry = math.ceil(rate * math.max(fights, LEAST_FIGHTS) * MARGIN / stack) * stack
		-- (The quiver or pouch you wear is filled.)
		local holds = Holds(firing)
		return math.min(math.max(MOST_AMMO, stack, holds), math.max(carry, holds)), math.ceil(rate * fights)
	elseif key == "petfood" then
		return pet and PET_FOOD or 0
	elseif key == "heal" then
		return level >= 10 and 5 or 0
	elseif key == "mana" then
		local role = Role()
		return mana and level >= 15 and (role == "caster" or role == "drain") and 5 or 0
	end
	return 0
end
Supplies.Auto = Auto

local function Carry(key, item)
	local set = T.db.supplies.carry[item and "reagents" or key]
	if type(set) == "number" then return set end
	return Auto(key, item)
end

local function Low(carry)
	return math.min(math.max(1, math.floor(carry / 4)), carry - 1)
end

-- What an item restores of a kind, for a bar of this size.
local function Gives(item, kind, bar)
	local about = SIZED[kind]
	return item[about.field] + (about.share and item[about.share] * bar / 100 or 0)
end

-- Whether what an item gives counts in full: one of the tier you're in (Best), or about as much as the best sold
-- (ref) still. Bread at level 4 is food, whatever a fisherman sells; once the next tier opens at 5, it's a snack.
local function Good(item, gives, ref, kind, level)
	if gives <= 0 then return false end
	local _, _, tier = Best(kind, level)
	return item.level >= tier or gives >= ref * GOOD
end

-- The gold for supplies, and what is kept back for the trainer. What the trainer asks is a price weighed.
local function Budget(weighs)
	local money = Shy.Money()
	local due = ns.Train and ns.Train.Waiting()
	local cost = due and due.cost
	if cost and cost > 0 then weighs[#weighs + 1] = cost end
	local kept = cost and cost <= money and cost or 0
	return math.floor((money - kept) * SHARE), kept
end

-- A budget compared with `spent + need`: the gold at which that turns, a price the rows hang on (ns.Weighed).
-- weighing: where the prices go while a vendor's window is told what to buy (T:Supplies); else the route's.
local weighing
local function Weigh(spent, need)
	local weighs = weighing or (state and state.weighs)
	if weighs then weighs[#weighs + 1] = state.kept + math.ceil((spent + need) / SHARE) end
end

-- What Work reads that the bags change, and what a fight costs: the count of each thing it counts, slot by slot,
-- the bars and what fights took. Read into `now` and held against `last`: true when it differs.
-- (A loot of anything else, a stack moved at the bank: nothing to work out again.)
local reading = { now = {}, last = {}, n = 0, due = false, more = {}, counted = {} }
-- An item whose count what is made by hand reads (Supplies.Mats, Aid.lua): counted with the rest.
function Supplies.Counted(id)
	if reading.counted[id] then return end
	reading.counted[id] = true
	reading.more[#reading.more + 1] = id
end
-- The bags changed: what is short is worked out again only where what it counts did.
function Supplies.Recount()
	reading.due = true
end
function reading.Take()
	local now = reading.now
	ReadBars()
	firing, pet = Firing(), Pet()
	local use = Mine().use
	now[1], now[2], now[3], now[4], now[5] = UnitLevel("player"), bars.health, bars.mana, firing or false, pet or false
	now[6], now[7] = use.ammo.taken, use.ammo.fights
	local n = 7
	for _, kind in ipairs(LEARNED) do
		now[n + 1], now[n + 2] = use[kind].taken, use[kind].fights
		n = n + 2
	end
	-- (The bags you wear: a quiver or pouch, and the room for one.)
	for bag = BACKPACK + 1, LAST_BAG do
		n = n + 1
		now[n] = GetInventoryItemID("player", C_Container.ContainerIDToInventoryID(bag)) or false
	end
	for bag = BACKPACK, LAST_BAG do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and (items[id] or shots[id] or (pet and select(2, Feeds(id)))) then
				now[n + 1], now[n + 2] = id, C_Item.GetItemCount(id)
				n = n + 2
			end
		end
	end
	for _, id in ipairs(reading.more) do
		now[n + 1], now[n + 2] = id, C_Item.GetItemCount(id)
		n = n + 2
	end
	for i = n + 1, #now do now[i] = nil end
	local last = reading.last
	local differs = n ~= reading.n
	for i = 1, n do
		if now[i] ~= last[i] then differs = true end
	end
	reading.now, reading.last, reading.n = last, now, n
	return differs
end

local function ByWeak(a, b)
	if a.gives ~= b.gives then return a.gives < b.gives end
	return a.id < b.id
end
local function ByItemId(a, b) return a.id < b.id end

-- Counts the bags and works out what is short.
local function Work()
	stale = false
	Load()
	reading.due = false
	reading.Take()
	ReadBars()
	firing, pet = Firing(), Pet()
	local level = UnitLevel("player")
	-- (Gold that crosses a price weighed here lets this go: worked out again at the next fitting.)
	local weighs = ns.Weighed("supplies", Supplies.Stale)
	local budget, kept = Budget(weighs)
	state = { level = level, budget = budget, kept = kept, weighs = weighs, plans = {}, wants = {}, checks = {}, tops = {}, picked = {}, unpaid = {},
		checked = {}, topped = {} }

	-- (Ammo apart: the food, drink and reagents below are read off `held`. What the pet eats feeds it, looted or
	-- bought: counted on its own.)
	local held, ammo, food, fedSeen = {}, {}, 0, pet and {} or nil
	for bag = BACKPACK, LAST_BAG do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and items[id] and held[id] == nil then
				held[id] = C_Item.GetItemCount(id)
			elseif id and shots[id] and ammo[id] == nil then
				ammo[id] = C_Item.GetItemCount(id)
			end
			if id and pet and not fedSeen[id] and select(2, Feeds(id)) then
				fedSeen[id] = true
				food = food + C_Item.GetItemCount(id)
			end
		end
	end

	local plans = state.plans
	for _, key in ipairs(ORDER) do
		local carry, need = Carry(key)
		local about = SIZED[key]
		local bar, sold = bars[about.bar], Best(key, level)
		local ref = (bar > 0 and sold > 0) and math.min(bar, sold) or math.max(bar, sold)
		if carry > 0 and ref > 0 then
			-- A weaker one is food or drink all the same: it counts toward what you carry. How many are weak is kept
			-- apart, for a row that offers better in town (an upgrade, below), never for "running low".
			-- old: each weaker one by item, the weakest first, for a vendor's window to offer swapped (T:Swaps).
			local good, weak, old = 0, 0, nil
			for id, count in pairs(held) do
				local item = items[id]
				local gives = not item.reagent and item.level <= level and Gives(item, key, bar) or 0
				if Good(item, gives, ref, key, level) then
					good = good + count
				elseif gives > 0 then
					weak = weak + count
					old = old or {}
					old[#old + 1] = { id = id, count = count, gives = math.floor(gives + 0.5) }
				end
			end
			if old then table.sort(old, ByWeak) end
			local plan = { key = key, kind = key, label = about.label, word = about.word, carry = carry, low = Low(carry),
				have = good + weak, all = good + weak, good = good, weak = weak, old = old, ref = ref, limited = about.limited }
			-- Short of what the fights before the next vendor take.
			if need then
				plan.low = math.min(carry - 1, math.max(plan.low, need - 1))
				plan.fights, plan.rate, plan.own = Ahead(key), Rate(key)
			end
			plans[#plans + 1] = plan
		end
	end
	-- Ammo for the bow or gun you wear: any of its kind you can shoot counts.
	if firing then
		local carry, need = Carry("ammo")
		if carry > 0 then
			local have, about = Held(firing, level, ammo), AMMO[firing]
			local plan = { key = "ammo", kind = "ammo", ammo = firing, label = about.label, word = about.word, carry = carry,
				low = Low(carry), have = have, all = have, weak = 0 }
			-- (Carrying what the quiver or pouch you wear holds: it is filled, a whole stack at a time.)
			local holds = Holds(firing)
			if holds > 0 and carry >= holds then
				plan.fill, plan.stack = firing == "a" and "quiver" or "ammo pouch", shotsOf[firing].stack
			end
			if need then
				plan.low = math.min(carry - 1, math.max(plan.low, need - 1))
				plan.fights, plan.rate, plan.own = Ahead("ammo"), Rate("ammo")
			end
			plans[#plans + 1] = plan
		end
	end
	-- A hunter's pet food: what it eats and still feeds it well, looted or bought.
	if pet then
		local carry = Carry("petfood")
		if carry > 0 then
			plans[#plans + 1] = { key = "petfood", kind = "petfood", label = "Pet food", word = "pet food", carry = carry,
				low = Low(carry), have = food, all = food, weak = 0, eats = pet.names }
		end
	end
	-- A hunter's quiver or pouch: one with more room or faster shots for the ammo you shoot. Its own errand, not
	-- something running low.
	-- (Only while one better is sold somewhere, for your level and within your gold: the errand never looks for a
	-- seller of nothing. Its prices are weighed, so gold that reaches one asks again.)
	state.quivered = {}
	if firing and T.db.supplies.quiver ~= false and UnitClassBase("player") == "HUNTER" then
		local worn, room = Holder(firing)
		local can = false
		if worn or room then
			Sellers()
			for id, quiver in pairs(quivers) do
				if quiversSold[id] and quiver.holds == firing and quiver.price > 0 and quiver.level <= level
					and (not worn or Roomier(quiver, worn)) then
					Weigh(0, quiver.price)
					can = can or quiver.price <= budget
				end
			end
		end
		if can then
			state.quiver = { key = "quiver", kind = "quiver", holds = firing, worn = worn, carry = 1, have = 0, low = 0, weak = 0,
				word = firing == "a" and "quiver" or "ammo pouch", ammo = AMMO[firing].word }
		end
	end
	local off, reagents = Mine().off, {}
	for id, item in pairs(items) do
		if item.reagent and not off[id] and Used(item) then reagents[#reagents + 1] = item end
	end
	table.sort(reagents, ByItemId)
	for _, item in ipairs(reagents) do
		local carry = Carry("reagents", item)
		if carry > 0 then
			local name = Name(item.id)
			plans[#plans + 1] = { key = item.id, kind = "reagent", item = item, label = name, word = name, carry = carry,
				low = Low(carry), have = held[item.id] or 0, weak = 0 }
		end
	end
	-- Makings: bought at the next vendor's, and worth a stop once `urgent`.
	local asked, makings = Supplies.Mats and Supplies.Mats() or NONE, {}
	for id in pairs(asked) do
		if items[id] and items[id].mat and not off[id] then makings[#makings + 1] = id end
	end
	table.sort(makings)
	for _, id in ipairs(makings) do
		local want, name = asked[id], Name(id)
		plans[#plans + 1] = { key = id, kind = "reagent", item = items[id], label = name, word = name, carry = want.carry,
			low = want.urgent and want.carry - 1 or -1, have = C_Item.GetItemCount(id), weak = 0 }
	end
	for _, plan in ipairs(plans) do
		if plan.have <= plan.low then
			local list = plan.limited and state.checks or state.wants
			list[#list + 1] = plan
		elseif (plan.kind == "food" or plan.kind == "water" or plan.kind == "ammo") and plan.have < plan.carry * TOP_UP then
			-- (Not low yet, but well short: worth topping up while a seller is right there.)
			state.tops[#state.tops + 1] = plan
		elseif (plan.kind == "food" or plan.kind == "water") and (plan.weak or 0) > 0 then
			-- Enough, but some of an older tier: better is offered while a seller is right there. Only what
			-- replaces the weak is bought, and only of your tier (Pick).
			local up = {}
			for field, value in pairs(plan) do up[field] = value end
			up.upgrade, up.have = true, plan.good
			state.tops[#state.tops + 1] = up
		end
	end
end

-- What is carried and what is short: { level, budget, plans, wants, checks }, or nil before login.
-- A plan: { key, kind, label, word, carry, low, have, weak, ref, limited }; food and water also all
-- (how many, weak or not), worth (what the weak count as), and when automatic fights (before the
-- next vendor), rate (taken a fight) and own (learned, not guessed). wants: the plans running low;
-- checks: those of them that vendors only keep a few of.
function Supplies.Now()
	if not ns.char then return nil end
	if reading.due and not stale and state then
		Load()
		reading.due = false
		if reading.Take() then stale = true end
	end
	if stale then Work() end
	return state
end

-- An item as the data has it ({ id, level, heal, mana, price, lot, ... }), or nil.
function Supplies.Item(id)
	Load()
	return items[id]
end

-- Whether an item is strong enough to count toward a plan of a kind measured by what it restores.
function Supplies.Strong(id, plan)
	Load()
	local item = items[id]
	if not item or item.reagent or not SIZED[plan.kind] or not state then return false end
	return item.level <= state.level and Good(item, Gives(item, plan.kind, bars[SIZED[plan.kind].bar]), plan.ref, plan.kind, state.level)
end

-- Something a plan goes by has changed: counted again at the next route build.
function Supplies.Stale()
	stale = true
end

-- What to buy

-- The item to buy for a plan from a shop's goods ({ [item] = true }), or nil. With a budget,
-- only what one purchase of fits in it. spent: what the budget had paid before it (its prices are weighed).
local function Pick(plan, shop, budget, spent)
	if plan.kind == "reagent" then
		local item = plan.item
		if spent and shop[item.id] and item.price > 0 then Weigh(spent, item.price) end
		return shop[item.id] and item.price > 0 and (not budget or item.price <= budget) and item or nil
	end
	if plan.kind == "ammo" then
		-- The best you can shoot at your level, then the cheaper.
		local pick
		for id in pairs(shop) do
			local shot = shots[id]
			if shot and shot.ammo == plan.ammo and shot.price > 0 and shot.level <= state.level then
				if spent then Weigh(spent, shot.price) end
				if (not budget or shot.price <= budget) and (not pick or shot.level > pick.level
					or (shot.level == pick.level and (shot.price < pick.price or (shot.price == pick.price and id < pick.id)))) then
					pick = shot
				end
			end
		end
		return pick
	end
	if plan.kind == "quiver" then
		-- Better than the one you wear: the most slots, then the fastest shots, then the cheaper.
		local pick
		for id in pairs(shop) do
			local quiver = quivers[id]
			if quiver and quiver.holds == plan.holds and quiver.price > 0 and quiver.level <= state.level
				and (not plan.worn or Roomier(quiver, plan.worn)) then
				if spent then Weigh(spent, quiver.price) end
				local rank = quiver.slots * 100 + quiver.haste
				local best = pick and pick.slots * 100 + pick.haste
				if (not budget or quiver.price <= budget) and (not pick or rank > best
					or (rank == best and (quiver.price < pick.price or (quiver.price == pick.price and id < pick.id)))) then
					pick = quiver
				end
			end
		end
		return pick
	end
	if plan.kind == "petfood" then
		-- The plainest that feeds the pet well, then the cheaper. (What feeds it less counts for nothing.)
		local pick, low, unit
		for id in pairs(shop) do
			local item = items[id]
			local _, good = Feeds(id)
			if good and item and not item.reagent and item.price > 0 and item.level <= state.level then
				if spent then Weigh(spent, item.price) end
				local each, ilvl = item.price / item.lot, fed[id].ilvl
				if (not budget or item.price <= budget)
					and (not pick or ilvl < low or (ilvl == low and (each < unit or (each == unit and id < pick.id)))) then
					pick, low, unit = item, ilvl, each
				end
			end
		end
		return pick
	end
	local field, level = SIZED[plan.kind].field, state.level
	local pick, covers, unit, gives
	for id in pairs(shop) do
		local item = items[id]
		local its = item and not item.reagent and item.price > 0 and item.level <= level and item[field] or 0
		local good = item ~= nil and Good(item, its, plan.ref, plan.kind, level)
		if spent and good then Weigh(spent, item.price) end
		if good and (not budget or item.price <= budget) then
			local full, each = its >= plan.ref, item.price / item.lot
			local better
			if not pick then
				better = true
			elseif full ~= covers then
				better = full
			elseif full then
				-- Both fill the bar: the cheaper, then the stronger.
				better = each < unit or (each == unit and (its > gives or (its == gives and id < pick.id)))
			else
				better = its > gives or (its == gives and (each < unit or (each == unit and id < pick.id)))
			end
			if better then pick, covers, unit, gives = item, full, each, its end
		end
	end
	if pick or plan.upgrade then return pick end
	-- None as good as the best sold: the strongest it has, then the cheaper. Any food or drink of your level does
	-- the job, and a shop that has only weaker is no reason to walk past it (Better weighs it a little behind).
	local weak, most, cheapest
	for id in pairs(shop) do
		local item = items[id]
		local its = item and not item.reagent and item.price > 0 and item.level <= level and item[field] or 0
		if its > 0 and (not budget or item.price <= budget) then
			local each = item.price / item.lot
			if not weak or its > most or (its == most and (each < cheapest or (each == cheapest and id < weak.id))) then
				weak, most, cheapest = item, its, each
			end
		end
	end
	return weak, weak ~= nil
end

-- How many to buy and what it costs: whole purchases up to the amount carried, within the budget.
-- spent: as Pick's. Below what these lots cost there are fewer. Short of what is carried, one more lot is more,
-- but a quiver is filled with what fits in it.
local function Lot(plan, item, budget, spent)
	local short = (plan.carry - plan.have) / item.lot
	local want, can = plan.fill and math.floor(short) or math.ceil(short), math.floor(budget / item.price)
	local lots = math.min(want, can)
	if lots < 1 then return 0, 0 end
	if spent then
		Weigh(spent, lots * item.price)
		if can < want then Weigh(spent, (can + 1) * item.price) end
	end
	return lots * item.lot, lots * item.price
end

-- What a shop can fill of the plans given, in order, sharing one budget: { { plan, item, qty, cost }, ... }.
local function Fill(plans, shop, budget)
	local picks, start = {}, budget
	for _, plan in ipairs(plans) do
		local item, weak = Pick(plan, shop, budget, start - budget)
		local qty, cost = 0, 0
		if item then qty, cost = Lot(plan, item, budget, start - budget) end
		if qty > 0 then
			picks[#picks + 1] = { plan = plan, item = item, qty = qty, cost = cost, weak = weak or nil }
			budget = budget - cost
		end
	end
	return picks
end

-- Every friendly seller's position: { npc, shop, map, x, y, continent, north, west, order }, kept on a grid
-- of CELL yards a side for each continent. A seller is looked for in the squares around a place, not over the
-- whole world. order: where it came in the list, so even scores go the same way every time.
local CELL = 400              -- yards: a grid square's side
local grids, gridsSide, gridsStock, gridsShops = {}, nil, -1, -1
local gridJob

local function Square(row, column)
	return row * 4096 + column
end

-- Builds the spatial seller grid. When `over` is given, yields across turns and returns false while building.
local function Grid(continent, over)
	local side, shops = L.Side(), D.shopsVersion
	if gridsSide ~= side or gridsStock ~= stockAt or gridsShops ~= shops then
		local job = gridJob
		if not (job and job.side == side and job.stock == stockAt and job.shops == shops) then
			local list, all = {}, Sellers()
			for id in pairs(all) do list[#list + 1] = id end
			job = { side = side, stock = stockAt, shops = shops, list = list, all = all, at = 1, order = 0, out = {} }
			gridJob = job
		end
		local list, all, out = job.list, job.all, job.out
		local checked = 0
		while job.at <= #list do
			if over and checked >= 32 then
				checked = 0
				if over() then return false end
			end
			checked = checked + 1
			local id = list[job.at]
			job.at = job.at + 1
			local shop = all[id]
			local npc = D.Shop(id) ~= D.NO_SHOP and D.Npc(id)
			for _, place in ipairs(npc and L.Friendly(npc) and npc.places or NONE) do
				for i = 1, place.dungeon and 0 or #place.points, 2 do
					local on, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
					if north then
						job.order = job.order + 1
						local grid = out[on]
						if not grid then
							grid = { squares = {}, filled = {} }
							out[on] = grid
						end
						local row, column = math.floor(north / CELL), math.floor(west / CELL)
						local square = Square(row, column)
						local bucket = grid.squares[square]
						if not bucket then
							bucket = { row = row, column = column }
							grid.squares[square] = bucket
							grid.filled[#grid.filled + 1] = bucket
						end
						bucket[#bucket + 1] = { npc = npc, shop = shop, map = place.map, x = place.points[i], y = place.points[i + 1],
							continent = on, north = north, west = west, order = job.order }
					end
				end
			end
		end
		grids, gridsSide, gridsStock, gridsShops = out, side, stockAt, shops
		gridJob = nil
	end
	return continent ~= nil and grids[continent] or nil
end

-- Whether a seller of `kind` stands within `yards` of a place: the squares that reach that far, and no more.
SellerNear = function(continent, north, west, yards, kind)
	local grid = Grid(continent)
	if not grid then return false end
	local squares = grid.squares
	for row = math.floor((north - yards) / CELL), math.floor((north + yards) / CELL) do
		for column = math.floor((west - yards) / CELL), math.floor((west + yards) / CELL) do
			for _, at in ipairs(squares[Square(row, column)] or NONE) do
				if W.Between(north, west, at.north, at.west) <= yards and Sells(at.shop, kind) then return true end
			end
		end
	end
	return false
end

-- The best of the two: the one found so far (found, least, far) or this seller.
local function Better(at, yards, picks, plans, found, least, far)
	if #picks == 0 then return found, least, far end
	-- (Weaker food or drink than the best sold: set back a little, so a seller of the best wins only nearby.)
	local weak = 0
	for _, pick in ipairs(picks) do
		if pick.weak then weak = weak + 1 end
	end
	local score = yards + FAR * (#plans - #picks) + WEAK * weak
	if not least or score < least or (score == least and at.order < found.order) then return at, score, yards end
	return found, least, far
end

-- How far a square's nearest edge is from a place.
local function Gap(square, north, west)
	local top, left = square.row * CELL, square.column * CELL
	local dn = north < top and top - north or north > top + CELL and north - top - CELL or 0
	local dw = west < left and left - west or west > left + CELL and west - left - CELL or 0
	return math.sqrt(dn * dn + dw * dw)
end

-- The seller to go to for the plans given: the nearest, set back for each kind they lack.
--   picked: what each shop fills of them, kept between calls. stocked: not one who is out for now.
-- A seller's score is never under their yards. So the squares that hold sellers are opened nearest first,
-- and it stops at the first whose nearest edge is past the best score so far. Nobody beyond is filled.
local shut = {}              -- the squares not yet opened, kept to be reused
local function Nearest(now, plans, picked, stocked, budget)
	if not W.Known() then return nil end
	local grid = Grid(W.continent)
	if not grid then return nil end
	local north, west = W.north, W.west
	local count = 0
	for _, square in ipairs(grid.filled) do
		square.gap = Gap(square, north, west)
		count = count + 1
		shut[count] = square
	end
	local found, least, far
	while count > 0 do
		local best = 1
		for i = 2, count do
			if shut[i].gap < shut[best].gap then best = i end
		end
		local square = shut[best]
		if least and square.gap > least then break end
		shut[best], shut[count] = shut[count], nil
		count = count - 1
		for _, at in ipairs(square) do
			if not (stocked and Out(at.npc.id)) then
				local yards = W.Between(north, west, at.north, at.west)
				if not least or yards <= least then
					local picks = picked[at.shop]
					if picks == nil then
						picks = Fill(plans, at.shop, budget or now.budget)
						picked[at.shop] = picks
					end
					found, least, far = Better(at, yards, picks, plans, found, least, far)
				end
			end
		end
	end
	for i = 1, count do shut[i] = nil end
	return found, far, found and picked[found.shop]
end

-- A vendor's list, as last seen or as the data has it, without some items: their goods, and their ammo and quivers.
local function Without(npc, picks)
	local shop, gone, left, ammo = Sellers()[npc] or {}, {}, {}, {}
	for _, pick in ipairs(picks) do gone[pick.item.id] = true end
	for id in pairs(shop) do
		if not gone[id] then
			local list = apart[id] and ammo or left
			list[#list + 1] = id
		end
	end
	table.sort(left)
	table.sort(ammo)
	return table.concat(left, ","), table.concat(ammo, ",")
end

-- (Who sells supplies is the errands' alone: they are fitted again, the route's stops stand.)
local function Restock()
	stockAt = stockAt + 1
	sellers, stale = nil, true
	ns.RefreshErrands()
end

-- The vendor as a route errand (R.AddErrand), or nil.
local function Find(lead)
	if not T.db.supplies.on then return nil end
	local now = Supplies.Now()
	if not now then return nil end
	if #now.wants == 0 and #now.tops == 0 then
		put = false
		return nil
	end
	if put then return nil end
	-- Nothing low: only topping up, and only in a town with a seller (TOWN yards). A suggestion, never a lead.
	local topping = #now.wants == 0
	local at, yards, picks = Nearest(now, topping and now.tops or now.wants, topping and now.topped or now.picked)
	-- Nobody you can pay for it: the nearest who sells it, grey till you can (Route.lua). It waits on one
	-- purchase of the first, with the gold kept for the class trainer.
	local cost
	if not at and not topping then
		at, yards, picks = Nearest(now, now.wants, now.unpaid, nil, math.huge)
		if at then cost = now.kept + picks[1].item.price end
	end
	if not at or (topping and yards > TOWN) then return nil end
	local out = false
	for _, pick in ipairs(picks) do
		if pick.plan.have == 0 and (pick.plan.kind == "food" or pick.plan.kind == "water" or pick.plan.kind == "ammo") then out = true end
	end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	local passing = not busy and R.Passing("supplies", at.map, at.x, at.y, lead, out and OUT_REACH or nil)
	-- Far off the way: still the closest who sells it, and said so. It never leads unless you take it.
	local far = not passing and yards > (out and LISTED_OUT or LISTED)

	local first = picks[1]
	local title, caption
	if topping and first.plan.upgrade and #picks == 1 then
		title = ("Better %s: %d are weak"):format(first.plan.word, first.plan.weak)
		caption = "IN TOWN  \194\183  UPGRADE HERE"
	elseif topping then
		local plan = first.plan
		title = #picks == 1 and ("Top up %s: %d of %d"):format(plan.word, plan.have, plan.carry) or ("Top up %s and %s"):format(plan.word, picks[2].plan.word)
		caption = "IN TOWN  \194\183  TOP UP HERE"
	elseif #picks == 1 then
		local plan = first.plan
		local left = plan.have == 0 and "none left" or (plan.have .. " left")
		title = ("Buy %s: %s"):format(plan.word, left)
		caption = plan.kind == "reagent" and "RUNNING LOW  \194\183  BUY HERE"
			or ("%s %s  \194\183  BUY HERE"):format((plan.all or plan.have) == 0 and "OUT OF" or "LOW ON", plan.word:upper())
	elseif #picks == 2 then
		title = ("Buy %s and %s"):format(first.plan.word, picks[2].plan.word)
	else
		title = ("Buy %s, %s and %d more"):format(first.plan.word, picks[2].plan.word, #picks - 2)
	end
	local lines = { at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name,
		("%d %s  \194\183  %s"):format(first.qty, Name(first.item.id), Coins(first.cost)) }
	return {
		title = title,
		lines = lines,
		caption = far and "NEAREST SELLER  \194\183  FAR OFF" or caption or "RUNNING LOW  \194\183  BUY HERE",
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "buy",
		-- (Topping up is worth doing here and now, among the errands; it never leads.)
		first = passing or nil,
		cost = cost,
		hover = function()
			local buy, bags, fights = {}, {}, nil
			for i, pick in ipairs(picks) do
				local plan = pick.plan
				buy[i] = { icon = C_Item.GetItemIconByID(pick.item.id), glyph = "coin",
					text = ("%d %s"):format(pick.qty, Name(pick.item.id)), right = Coins(pick.cost) }
				bags[#bags + 1] = { glyph = "bag", text = plan.label, right = ("%d of %d"):format(plan.have, plan.carry),
					rightColor = UI.colors.dim }
				if (plan.weak or 0) > 0 then
					bags[#bags + 1] = { quiet = true, indent = 2, text = ("%d of them are an older tier"):format(plan.weak) }
				end
				if plan.eats and plan.eats ~= "" then
					bags[#bags + 1] = { quiet = true, indent = 2, text = "Your pet eats " .. plan.eats }
				end
				if plan.own and plan.kind == "ammo" then
					bags[#bags + 1] = { quiet = true, indent = 2, text = ("You shoot about %d a fight"):format(math.max(1, math.floor(plan.rate + 0.5))) }
				elseif plan.own then
					bags[#bags + 1] = { quiet = true, indent = 2, text = ("You %s about %d every 10 fights"):format(
						plan.kind == "water" and "drink" or "eat", math.floor(plan.rate * 10 + 0.5)) }
				end
				fights = math.max(fights or 0, plan.fights or 0)
			end
			if fights and fights > 0 then
				buy[#buy + 1] = { quiet = true, text = ("About %d fights before the next vendor"):format(fights) }
			end
			return { { title = "To buy", rows = buy }, { title = "In your bags", rows = bags } }
		end,
		tip = function(tip)
			for _, pick in ipairs(picks) do
				tip:AddLine(("%d %s"):format(pick.qty, Name(pick.item.id)), 1, 1, 1)
			end
		end,
		-- Its rows in the quest window's menu: another vendor, putting it off, and no longer asking for one thing.
		menu = function(root)
			root:CreateButton("Find another vendor", function()
				T.db.stock[at.npc.id], T.db.shots[at.npc.id] = Without(at.npc.id, picks)
				Restock()
			end):SetDetail(("%s doesn't sell this"):format(at.npc.name))
			ns.NotNow(root, "until you run low", function()
				put = true
				ns.Refresh()
			end)
			for _, pick in ipairs(picks) do
				local plan = pick.plan
				root:CreateButton(("Stop asking for %s"):format(plan.word), function()
					if plan.kind == "reagent" then Mine().off[plan.key] = true else T.db.supplies.carry[plan.key] = 0 end
					ns.Apply()
				end):SetTooltip("Turn it back on under Errands, in this menu.")
			end
		end,
	}
end

-- A vendor who may have potions, as a route errand of its own: a row to follow or leave, never a
-- lead, and gone for a while once they are known to be out.
local function Check(lead)
	if not T.db.supplies.on then return nil end
	local now = Supplies.Now()
	if not now or #now.checks == 0 then return nil end
	local at, yards, picks = Nearest(now, now.checks, now.checked, true)
	if not at then return nil end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	if yards > LISTED and (busy or not R.Passing("potions", at.map, at.x, at.y, lead)) then return nil end
	local first = picks[1]
	return {
		title = #picks == 1 and ("Check for %s"):format(first.plan.word) or "Check for potions",
		lines = { at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name, "Sells a few at a time" },
		caption = "WORTH A LOOK  \194\183  MAY BE SOLD OUT",
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "potion",
		-- (It leads only when you take it.)
		hover = function()
			local buy, bags = {}, {}
			for i, pick in ipairs(picks) do
				buy[i] = { icon = C_Item.GetItemIconByID(pick.item.id), glyph = "coin",
					text = ("%d %s"):format(pick.qty, Name(pick.item.id)), right = Coins(pick.cost) }
				bags[i] = { glyph = "bag", text = pick.plan.label, right = ("%d of %d"):format(pick.plan.have, pick.plan.carry),
					rightColor = UI.colors.dim }
			end
			buy[#buy + 1] = { quiet = true, text = "Sells a few at a time, may be sold out" }
			return { { title = "To buy, if they have it", rows = buy }, { title = "In your bags", rows = bags } }
		end,
		tip = function(tip)
			for _, pick in ipairs(picks) do
				tip:AddLine(("%d %s"):format(pick.qty, Name(pick.item.id)), 1, 1, 1)
			end
		end,
		menu = function(root)
			root:CreateButton("Out of stock or away", function()
				T.db.soldOut[at.npc.id] = time()
				Restock()
			end):SetDetail("check again later")
			for _, pick in ipairs(picks) do
				root:CreateButton(("Stop asking for %s"):format(pick.plan.word), function()
					T.db.supplies.carry[pick.plan.key] = 0
					ns.Apply()
				end):SetTooltip("Turn it back on under Errands, in this menu.")
			end
		end,
	}
end

-- A hunter's better quiver or pouch, as a route errand of its own: a vendor near by with one for your level that
-- your gold covers. A row to follow or leave, never a lead unless asked for; "Not now" waits for the next level.
local function Upgrade(lead)
	if not T.db.supplies.on or T.db.supplies.quiver == false then return nil end
	local now = Supplies.Now()
	local plan = now and now.quiver
	if not plan or Mine().quiverLater == now.level or not W.Known() then return nil end
	-- (The errands are fitted often and a quiver changes seldom: the nearest seller is kept while you stay in the
	-- same grid square, and only how far is measured again.)
	local square = Square(math.floor(W.north / CELL), math.floor(W.west / CELL))
	if now.quiverFrom ~= square or now.quiverOn ~= W.continent then
		local found, _, got = Nearest(now, now.quiverPlans or { plan }, now.quivered)
		now.quiverPlans = now.quiverPlans or { plan }
		now.quiverFrom, now.quiverOn, now.quiverAt, now.quiverPicks = square, W.continent, found, got
	end
	local at, picks = now.quiverAt, now.quiverPicks
	if not at or not picks or #picks == 0 then return nil end
	local yards = W.Between(W.north, W.west, at.north, at.west)
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	if yards > LISTED and (busy or not R.Passing("quiver", at.map, at.x, at.y, lead)) then return nil end
	local new, worn = picks[1].item, plan.worn
	local name = Name(new.id)
	local faster = ("%d slots, shots %d%% faster"):format(new.slots, new.haste)
	return {
		title = ("Buy a %s"):format(name),
		lines = { at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name,
			("%s  \194\183  %s"):format(faster, Coins(new.price)) },
		caption = (worn and "MORE ROOM FOR %s" or "SOMETHING TO HOLD YOUR %s"):format(plan.ammo:upper()) .. "  \194\183  BUY HERE",
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		mark = "buy",
		-- (It leads only when you take it.)
		hover = function()
			local wears = worn and { icon = C_Item.GetItemIconByID(worn.id), glyph = "bag", text = Name(worn.id),
				right = ("%d slots"):format(worn.slots), rightColor = UI.colors.dim }
				or { glyph = "bag", text = ("Nothing holds your %s yet"):format(plan.ammo) }
			local rows = { wears }
			if worn then
				rows[#rows + 1] = { quiet = true, indent = 2, text = ("Move your %s out of it before you swap"):format(plan.ammo) }
			end
			return { { title = "To buy", rows = { { icon = C_Item.GetItemIconByID(new.id), glyph = "coin", text = name,
				right = Coins(new.price) }, { quiet = true, indent = 2, text = faster } } },
				{ title = "You wear", rows = rows } }
		end,
		tip = function(tip)
			tip:AddLine(name, 1, 1, 1)
			tip:AddLine(faster, 0.8, 0.8, 0.8)
		end,
		menu = function(root)
			root:CreateButton("Find another vendor", function()
				T.db.stock[at.npc.id], T.db.shots[at.npc.id] = Without(at.npc.id, picks)
				Restock()
			end):SetDetail(("%s doesn't sell this"):format(at.npc.name))
			ns.NotNow(root, "until next level", function()
				Mine().quiverLater = now.level
				ns.Refresh()
			end)
			root:CreateButton(("Stop suggesting a better %s"):format(plan.word), function()
				T.db.supplies.quiver = false
				ns.Apply()
			end):SetTooltip("Turn it back on under Errands, in this menu.")
		end,
	}
end

-- Public, via Shy.addons.Quest: what to offer from a vendor's goods (item IDs), most urgent
-- first: { { key, id, title, missing, have, need, low, within }, ... }. `missing` is how many to buy;
-- `key` names the kind, and stays the same when a better item is picked for it. within: the gold
-- set aside for supplies covers it (else `missing` is one purchase, shown for the window to grey).
function T:Supplies(ids)
	if type(ids) ~= "table" or not T.db.supplies.on then return nil end
	local now = Supplies.Now()
	if not now then return nil end
	local shop = {}
	for _, id in ipairs(ids) do shop[id] = true end
	local orders, budget = {}, now.budget
	-- (The window's own prices to watch: what it offers changes with the gold, whoever else was weighed.)
	weighing = ns.Weighed("supplies window", Supplies.Stale)
	for pass = 1, 2 do
		for _, plan in ipairs(now.plans) do
			local low = plan.have <= plan.low
			-- (A quiver or pouch is offered filled while a stack still fits in it.)
			local fills = plan.fill ~= nil and plan.carry - plan.have >= plan.stack
			if (pass == 1) == low and (low or plan.have <= plan.carry * TOP_UP or fills) then
				-- Past the budget the order is still shown, one purchase of it: the window greys it when gold is short.
				local item = Pick(plan, shop, budget, now.budget - budget) or Pick(plan, shop)
				if item then
					local qty, cost = Lot(plan, item, budget, now.budget - budget)
					budget = budget - cost
					local what = plan.kind == "reagent" and "" or (" on " .. plan.word)
					orders[#orders + 1] = { key = plan.key, id = item.id, missing = qty > 0 and qty or item.lot, have = plan.have,
						need = plan.carry, low = low, within = qty > 0,
						title = ((plan.all or plan.have) == 0 and plan.kind ~= "reagent" and ("Out of " .. plan.word))
							or (fills and not low and ("Fill your " .. plan.fill))
							or ((low and "Running low" or "Stock up") .. what) }
				end
			end
		end
	end
	weighing = nil
	return orders
end

-- Public, via Shy.addons.Quest: what a food or drink restores for you, its share of your bars counted: health, mana
-- (0 for the one it doesn't fill); nil for anything else.
function T:Restores(id)
	if not Supplies.Now() then return nil end
	local item = items[id]
	if not item or item.reagent then return nil end
	local health, mana = Gives(item, "food", bars.health), Gives(item, "water", bars.mana)
	if health <= 0 and mana <= 0 then return nil end
	return math.floor(health + 0.5), math.floor(mana + 0.5)
end

-- Public, via Shy.addons.Quest: the older food and drink you carry that a vendor's goods (item IDs) better, for its
-- window to offer swapped: { { key, word, bar ("health" | "mana"), id (the one to buy), gives (what one restores),
-- missing (how many bring the good ones to what you carry: 0 with enough), have (the good ones), need,
-- old = { { id, count, gives }, ... } (every older one, the weakest first) }, ... }; nil for none.
function T:Swaps(ids)
	if type(ids) ~= "table" or not T.db.supplies.on then return nil end
	local now = Supplies.Now()
	if not now then return nil end
	local shop, swaps = nil, nil
	for _, plan in ipairs(now.plans) do
		if plan.old then
			if not shop then
				shop = {}
				for _, id in ipairs(ids) do shop[id] = true end
			end
			-- (Only one of your tier betters them: Pick's upgrade.)
			local item = Pick(setmetatable({ upgrade = true }, { __index = plan }), shop)
			-- (What feeds your pet well stays its food, unless the better one feeds it too.)
			local old, petToo = {}, item and Feeds(item.id)
			for _, one in ipairs(item and plan.old or old) do
				if petToo or not select(2, Feeds(one.id)) then old[#old + 1] = one end
			end
			if #old > 0 then
				local about = SIZED[plan.kind]
				local short = math.max(0, plan.carry - plan.good)
				swaps = swaps or {}
				swaps[#swaps + 1] = { key = plan.key, word = plan.word, bar = about.bar, id = item.id,
					gives = math.floor(Gives(item, plan.kind, bars[about.bar]) + 0.5),
					missing = math.ceil(short / item.lot) * item.lot, have = plan.good, need = plan.carry, old = old }
			end
		end
	end
	return swaps
end

-- A vendor's window: what it lists of these goods is that vendor's stock from now on.

local function Talker()
	local guid = UnitGUID("npc")
	if guid == nil or issecretvalue(guid) then return nil end
	local kind, id = guid:match("^(%a+)%-.-%-.-%-.-%-.-%-(%d+)")
	return kind == "Creature" and tonumber(id) or nil
end

local function Note()
	local npc, count = Talker(), GetMerchantNumItems()
	if not npc or count == 0 then return end
	Load()
	local ids, ammo = {}, {}
	for index = 1, count do
		local id = GetMerchantItemID(index)
		if id and items[id] then ids[#ids + 1] = id end
		if id and apart[id] then ammo[#ammo + 1] = id end
	end
	table.sort(ids)
	table.sort(ammo)
	local text = table.concat(ids, ",")
	-- Their ammo and quivers, in a list of their own. Not worth noting for someone with none who isn't thought to
	-- sell any.
	local shown = table.concat(ammo, ",")
	local thought = false
	for id in pairs(Sellers()[npc] or {}) do thought = thought or apart[id] ~= nil end
	if T.db.shots[npc] ~= shown and (shown ~= "" or T.db.shots[npc] ~= nil or thought) then
		T.db.shots[npc] = shown
		Restock()
	end
	-- A list with none of these is only worth noting for someone thought to sell them.
	local goods = false
	for id in pairs(Sellers()[npc] or {}) do goods = goods or items[id] ~= nil end
	if text == "" and T.db.stock[npc] == nil and not goods then return end
	-- Their potions: there now, or out of them for a while.
	local sells, has = Sellers() and potions[npc], false
	for _, id in ipairs(ids) do
		if items[id].potion then has = true end
	end
	local was = Out(npc)
	if has then
		T.db.soldOut[npc] = nil
	elseif sells and not was then
		T.db.soldOut[npc] = time()
	end
	if T.db.stock[npc] ~= text or was ~= Out(npc) then
		T.db.stock[npc] = text
		Restock()
	end
end

-- Buying at the window (T.db.supplies.auto): what quests in the log still need, then what restocking asks
-- for within its gold. Only what the game buys without asking: no other currency, no high price, a refund.
local PURCHASES = 4          -- purchases of one item at most per visit (a purchase is one vendor stack at most)

local function Buyable(index, info)
	return info and info.isPurchasable ~= false and not info.hasExtendedCost and (info.price or 0) > 0
		and info.price < MERCHANT_HIGH_PRICE_COST and C_MerchantFrame.IsMerchantItemRefundable(index)
end

-- Buys `want` of the item at `index` in whole vendor stacks; returns how many and what they cost.
local function Purchase(index, info, want)
	local stack = math.max(1, info.stackCount or 1)
	local most = math.max(stack, math.floor((GetMerchantItemMaxStack(index) or stack) / stack) * stack)
	local left = math.ceil(want / stack) * stack
	if info.numAvailable and info.numAvailable >= 0 then left = math.min(left, info.numAvailable * stack) end
	local got, cost, money = 0, 0, GetMoney()
	for _ = 1, PURCHASES do
		local qty = math.min(left, most, math.floor(money / info.price) * stack)
		if qty <= 0 then break end
		BuyMerchantItem(index, qty)
		local paid = math.floor(info.price * qty / stack + 0.5)
		got, cost, money, left = got + qty, cost + paid, money - paid, left - qty
	end
	return got, cost
end

local function Buy()
	if not T.db.supplies.auto or IsShiftKeyDown() or InCombatLockdown() then return end
	local count = GetMerchantNumItems()
	if count == 0 then return end
	local at, ids = {}, {}
	for index = 1, count do
		local id = GetMerchantItemID(index)
		local info = id and C_MerchantFrame.GetItemInfo(index)
		if Buyable(index, info) then
			at[id] = { index = index, info = info }
			ids[#ids + 1] = id
		end
	end
	local bought, spent = {}, 0
	local function Take(id, want)
		local good = at[id]
		if not good or want <= 0 then return end
		local got, cost = Purchase(good.index, good.info, want)
		if got > 0 then
			bought[#bought + 1] = ("%dx %s"):format(got, good.info.name or Name(id))
			spent = spent + cost
		end
		at[id] = nil
	end
	for _, id in ipairs(ids) do Take(id, T:Wanted(id) or 0) end
	for _, order in ipairs(T:Supplies(ids) or {}) do
		if order.within then Take(order.id, order.missing) end
	end
	if #bought > 0 then T:Print(("bought %s for %s."):format(table.concat(bought, ", "), Coins(spent))) end
end

local TALENTS = { PLAYER_TALENT_UPDATE = true, TRAIT_CONFIG_UPDATED = true, ACTIVE_TALENT_GROUP_CHANGED = true }

local trackSoon
local trackAfter = false     -- the bags changed in a fight: counted when it ends
function reading.Track()
	trackSoon = nil
	Track()
end
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP",
	"PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "MERCHANT_SHOW", "MERCHANT_UPDATE",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_EQUIPMENT_CHANGED", "PET_STABLE_SHOW", "PET_STABLE_UPDATE",
	"PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
	"PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
events:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
events:RegisterUnitEvent("UNIT_MAXPOWER", "player")
events:RegisterUnitEvent("UNIT_PET", "player")
events:SetScript("OnEvent", function(_, event, kind)
	if not ns.char then return end
	-- What eating and drinking are told apart from: nothing to rebuild.
	if event == "PLAYER_REGEN_DISABLED" then
		Fought()
		Shooting(true)
		return
	elseif event == "PLAYER_REGEN_ENABLED" then
		Shooting(false)
		if trackAfter then
			trackAfter = false
			Track()
		end
		return
	elseif event == "PET_STABLE_SHOW" or event == "PET_STABLE_UPDATE" then
		Stabled()
		return
	elseif event == "UNIT_PET" then
		-- A pet called, tamed or let go: what it eats is read again, among the errands.
		if UnitClassBase("player") == "HUNTER" then
			stale, petRead = true, false
			ns.RefreshErrands()
		end
		return
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		-- A bow put on or a gun taken off: the ammo to carry is worked out again, among the errands.
		if kind == INVSLOT_RANGED then
			stale = true
			ns.RefreshErrands()
		end
		return
	elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "TRADE_SKILL_SHOW" then
		open[kind or "craft"] = true
		return
	elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" or event == "TRADE_SKILL_CLOSE" then
		open[kind or "craft"], closed = nil, GetTime()
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then
		Track()
	elseif event == "BAG_UPDATE_DELAYED" and InCombatLockdown() then
		-- (Nothing is eaten or drunk in a fight, and a hunter's shots change the bags all through it: counted
		-- once it ends.)
		trackAfter = true
	elseif event == "BAG_UPDATE_DELAYED" then
		-- A loot already has the bags and the log to read. Count food and drink on the next frame.
		if not trackSoon then
			trackSoon = true
			C_Timer.After(0, reading.Track)
		end
	end
	-- (A change in the bags builds the route again already, ShyQuest.lua: the guide is asked only when it reads them.
	-- What is short is worked out again only where what it counts changed: reading.Take.)
	if event == "BAG_UPDATE_DELAYED" then
		reading.due = true
		return
	end
	stale = true
	if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
		Note()
		if event == "MERCHANT_SHOW" then Buy() end
		-- (Every item bought or sold fires an update: what a vendor sells is the supplies errand's alone.)
		ns.RefreshErrands()
		return
	elseif event == "UNIT_MAXHEALTH" or event == "UNIT_MAXPOWER" then
		-- Bars move with every buff: counted again at the next route build, no rebuild asked for.
		return
	end
	if TALENTS[event] then tabStale = true end
	ns.Refresh()
end)
-- The spellbook, told by ShyCore when it changes: what to buy is worked out again. The supplies are an errand,
-- so the errands are fitted again, not the route. (Gold: ns.Weighed in Work.)
Shy:On("SHY_SPELLS", function()
	stale, tabStale = true, true
	if ns.char then ns.RefreshErrands() end
end)

ns.OnApply(function()
	stale = true
end)

ns.CardSwitch("town", function(root)
	root:CreateCheckbox("Restock supplies", function() return T.db.supplies.on end, function()
		T.db.supplies.on = not T.db.supplies.on
		ns.Apply()
	end):SetDetail("when you run low")
	-- Each thing a stop's "Stop asking for" turned off is listed here, to tick back on.
	if not T.db.supplies.on or not ns.char then return end
	local carry = T.db.supplies.carry
	for _, key in ipairs(ORDER) do
		if carry[key] == 0 then
			root:CreateCheckbox("Ask for " .. SIZED[key].word, function() return carry[key] ~= 0 end, function()
				carry[key] = carry[key] ~= 0 and 0 or nil
				ns.Apply()
			end)
		end
	end
	for _, kept in ipairs({ { "ammo", "ammo" }, { "petfood", "pet food" } }) do
		local key = kept[1]
		if carry[key] == 0 then
			root:CreateCheckbox("Ask for " .. kept[2], function() return carry[key] ~= 0 end, function()
				carry[key] = carry[key] ~= 0 and 0 or nil
				ns.Apply()
			end)
		end
	end
	local off, ids = Mine().off, {}
	for id in pairs(off) do ids[#ids + 1] = id end
	table.sort(ids)
	for _, id in ipairs(ids) do
		root:CreateCheckbox("Ask for " .. Name(id), function() return not off[id] end, function()
			off[id] = not off[id] or nil
			ns.Apply()
		end)
	end
	if T.db.supplies.quiver == false and UnitClassBase("player") == "HUNTER" then
		root:CreateCheckbox("Suggest a better quiver", function() return T.db.supplies.quiver ~= false end, function()
			T.db.supplies.quiver = T.db.supplies.quiver == false
			ns.Apply()
		end)
	end
end)

-- Settings: whether vendors become stops when you run low, and how much of each thing to carry.
local AMOUNTS = { water = { 10, 20, 40, 60, 80 }, food = { 10, 20, 40, 60, 80 }, heal = { 5, 10, 20 }, mana = { 5, 10, 20 },
	ammo = { 200, 400, 600, 1000 }, petfood = { 10, 20, 40 }, reagents = { 5, 10, 20 } }
-- Who a setting is for: ammo for those who shoot a bow or gun, pet food for hunters. (nil: everyone)
local FOR = { ammo = { HUNTER = true, WARRIOR = true, ROGUE = true }, petfood = { HUNTER = true } }

local function Amount(key, label, desc)
	local choices = { { value = "auto", text = "Automatic" }, { value = 0, text = "Off" } }
	for _, count in ipairs(AMOUNTS[key]) do choices[#choices + 1] = { value = count, text = tostring(count) } end
	local only = FOR[key]
	return { label = label, items = choices, default = "auto", sub = true, desc = desc, words = "carry stock amount",
		shown = only and function() return only[UnitClassBase("player") or ""] == true end,
		enabled = function() return T.db.supplies.on end,
		get = function()
			local set = T.db.supplies.carry[key]
			return type(set) == "number" and set or "auto"
		end,
		set = function(v)
			T.db.supplies.carry[key] = type(v) == "number" and v or nil
			-- Picking an amount asks about every reagent again.
			if key == "reagents" and ns.char then wipe(Mine().off) end
		end }
end

T:Settings({
	{ section = "Food, water and supplies" },
	{ key = "supplies.on", label = "Restock at vendors",
		desc = "When you run low, a vendor who sells what you need becomes a stop. You do the buying." },
	Amount("water", "Water", "How much water to carry. Automatic plans for the fights before the next vendor."),
	Amount("food", "Food", "How much food to carry. Automatic plans for the fights before the next vendor."),
	Amount("ammo", "Ammo", "Arrows or bullets for your bow or gun. Automatic plans for the fights before the next vendor."),
	Amount("petfood", "Pet food", "Food your pet eats, for Feed Pet. Automatic keeps a stack of what feeds it well."),
	{ key = "supplies.quiver", label = "Better quivers", sub = true, words = "quiver ammo pouch bag slots haste hunter",
		shown = function() return UnitClassBase("player") == "HUNTER" end, enabled = function() return T.db.supplies.on end,
		desc = "A vendor near by with a bigger quiver or ammo pouch for your level shows up among your errands." },
	Amount("reagents", "Spell reagents", "Runes, ankhs, candles and seeds. Automatic keeps a stack of each, up to 20."),
	Amount("heal", "Healing potions", "How many to carry. Automatic is 5 from level 10."),
	Amount("mana", "Mana potions", "How many to carry. Automatic is 5 for casters from level 15."),
})

-- Guarded: the loaded Route.lua may predate R.AddErrand until the client restarts.
if R and R.AddErrand then
	R.AddErrand("supplies", Find, "Restocking supplies")
	R.AddErrand("potions", Check, "Checking for potions")
	R.AddErrand("quiver", Upgrade, "Getting a better quiver")
	R.AddWarm(function(over)
		if not ns.char or not T.db.supplies.on then return true end
		if not items then
			Load()
			if over() then return false end
		end
		if not sellers then
			Sellers()
			if over() then return false end
		end
		if Grid(W.continent, over) == false then return false end
		local places, worked = AheadPlaces(over)
		if not places then return false end
		if worked and over() then return false end
		ReadBars()
		firing = Firing()
		local f, wf = Ahead("food", over)
		if f == nil then return false end
		if wf and over() then return false end
		if bars.mana > 0 then
			local w, ww = Ahead("water", over)
			if w == nil then return false end
			if ww and over() then return false end
		end
		if firing then
			local a, wa = Ahead("ammo", over)
			if a == nil then return false end
			if wa and over() then return false end
		end
		return true
	end)
end
