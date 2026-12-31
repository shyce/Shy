-- Restocking: food, water, potions, ammo, spell reagents and pet food.
--   supplies  buy what you're low on, or top up while you're in town
--   potions   look for potions at a vendor. They only have a few, so it's a separate errand
--   quiver    buy a hunter a better quiver or ammo pouch
--
-- Work compares your bags with how much you should carry and makes a "plan" for each thing (see Supplies.Now).
-- The automatic amount for food, water and ammo is what you use per fight times the fights before the next vendor.
-- It learns how much you use, and starts from a guess for your class.
--
-- Who sells what comes from the data (Data/Supplies.lua) until you open a vendor's window. After that, what the
-- window showed is used (T.db.stock and T.db.shots).
--
-- Nothing is bought for you unless "Buy what you need" is on (Buy). ShySkin's vendor window shows what to buy, from
-- T:Supplies, T:Swaps and T:Restores.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, G = ns.Data, ns.World, ns.Log, ns.Route, ns.Guide
local UI = Shy.UI

local Supplies = {}
ns.Supplies = Supplies

T.defaults.supplies = {
	on = true,               -- all three errands
	auto = false,            -- buy what quests and restocking need when a vendor's window opens
	quiver = true,           -- the quiver errand
	carry = {},              -- the amounts you picked: water, food, heal, mana, ammo, petfood, reagents. nil: automatic
}
-- What vendors sell, from their windows. These are shared by the account, not part of a profile (keep).
T.defaults.stock = {}        -- [npc] = "159,1179", without the ammo
T.keep.stock = true
T.defaults.shots = {}        -- [npc] = "2512,2516", only ammo, quivers and pouches
T.keep.shots = true
T.defaults.soldOut = {}      -- [npc] = time() they were last out of potions
T.keep.soldOut = true

-- The kinds that restore health or mana.
--   field    the item's field with the amount it restores
--   share    the item's field with the percent of your bar it restores
--   limited  vendors only have a few
local SIZED = {
	water = { field = "water", share = "waterShare", bar = "mana", label = "Water", word = "water" },
	food = { field = "food", share = "foodShare", bar = "health", label = "Food", word = "food" },
	heal = { field = "heal", bar = "health", label = "Healing potions", word = "healing potions", limited = true },
	mana = { field = "mana", bar = "mana", label = "Mana potions", word = "mana potions", limited = true },
}
-- The errand's sign (Marks.lua) by a plan's kind. For ammo, by its letter in the data.
Supplies.MARK = { water = "water", food = "food", petfood = "food", heal = "potion", mana = "potion", reagent = "reagents",
	a = "arrows", b = "bullets" }
local ORDER = { "water", "food", "heal", "mana" }
-- How each class fights, for the guesses below. A table is by talent tab, in the talent window's order. `early` is
-- before your first talent point: a druid casts Wrath until it learns forms.
local ROLE = {
	WARRIOR = "melee", ROGUE = "melee", MAGE = "caster", PRIEST = "caster", WARLOCK = "drain", HUNTER = "pet",
	DRUID = { "caster", "hybrid", "caster", early = "caster" },
	PALADIN = { "caster", "hybrid", "hybrid" },
	SHAMAN = { "caster", "hybrid", "caster" },
}
-- How much food and water a fight uses, until enough of yours have been counted.
-- drain: a warlock turns health into mana with Life Tap. pet: the pet takes the hits.
local GUESS = {
	caster = { water = 0.6, food = 0.15 }, hybrid = { water = 0.3, food = 0.3 }, melee = { water = 0, food = 0.45 },
	drain = { water = 0.35, food = 0.35 }, pet = { water = 0.25, food = 0.25 },
}
local LEARNED = { "water", "food" }
-- The kinds of ammo, by their letter in the data.
local AMMO = { a = { label = "Arrows", word = "arrows" }, b = { label = "Bullets", word = "bullets" } }
local SHOTS = { HUNTER = 8 } -- shots per fight to start from. Other classes only shoot to pull
local MOST_AMMO = 1000       -- unless your quiver or pouch holds more
-- PET_FOOD: how much to carry. FEEDS: food up to this many item levels below the pet's level still feeds it well.
local PET_FOOD, FEEDS = 20, 15
local PRIOR = 15             -- the starting guess counts as this many fights
local KEEP = 150             -- about how many fights are remembered. Older ones fade out
local MARGIN = 1.25          -- how much extra to carry
local LEAST_FIGHTS = 20      -- always carry enough for this many
local MOST_FIGHTS = 150      -- the most fights to plan for
local LOG_FIGHTS = 60        -- the most without a guide, about an hour's worth
local MOST_CARRY = 80        -- the most food or water, unless one stack is more
local TOP_UP = 0.5           -- offer to top up when you have less than this share of the full amount
local TOWN = 300             -- yards: a place this close to a seller counts as a chance to restock
local AHEAD = 40             -- how many of the guide's places to look through for fights
local BACKPACK, LAST_BAG = 0, 4    -- Enum.BagIndex.Backpack to Bag_4
local GOOD = 0.5             -- food counts as good if it restores this share of what the best one does (Good)
local COMMON = 5             -- an item needs this many sellers to count as the best one sold
local SHARE = 1 / 3          -- the most of your gold to spend, after training costs
local REAGENT_MOST = 20      -- the most of a reagent to carry
local LISTED = 800           -- yards: past this, a seller who isn't on your way is marked as far off
local LISTED_OUT = 2000      -- the same when you're out of food, water or ammo
local OUT_REACH = 300        -- yards: when you're out, a seller this close counts as on the way
local FAR = 300              -- yards added to a seller's distance for each thing they don't sell
local WEAK = 300             -- yards added for each thing they only have a weaker kind of
local OUT_FOR = 15 * 60      -- seconds before a vendor who was out of potions is tried again

-- From the data, by item id. `lot` is how many one purchase gives, `sold` the vendors' ids. Load has the fields.
local items                  -- food, water, potions, reagents and crafting materials
local shots                  -- arrows and bullets. `ammo` is their kind, "a" or "b"
local shotsOf                -- the same by kind: a list, with `stack` for the biggest stack
local quivers                -- quivers and pouches. `holds` is the kind of ammo
local apart                  -- both: what T.db.shots is about

local firing                 -- the ammo your ranged weapon uses: "a", "b" or nil
local fightAmmo              -- how much ammo you had when the fight started: { kind, count }
local fed, diets             -- [item] = { diet, ilvl } for what pets eat, and the diets' names by number
local pet                    -- the result of Pet
local sellers                -- [npc] = { [item] = true }
local quiversSold            -- [item] = true for quivers and pouches that anyone sells
local potions                -- [npc] = { [item] = true }, the potions they sell according to the data
local stockAt = 0            -- goes up when what a vendor sells changes
local stale = true
local state                  -- the last result of Work
local put = false            -- true after "Not now", until you've stocked up
local bars = { health = 0, mana = 0 }   -- your maximums
local tab, tabStale = nil, true         -- your main talent tab
local best = {}              -- the results of Best, by kind
local counted = {}           -- [kind] = how much food or water was in your bags at the last count
local open = {}              -- the open windows that can take items from your bags: vendor, bank, mail, trade, crafting
local closed = 0             -- GetTime() when one of those last closed
local ahead = {}             -- the results of Ahead by kind, and of AheadPlaces as `places`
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

-- Who sells what: [npc] = { [item] = true }. A vendor whose window you've seen has what it showed, plus the potions
-- from the data, because they may only have been sold out.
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
	-- The same for ammo and quivers.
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

-- Whether a vendor was out of potions recently.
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

-- Saved per character:
--   off          [item] = true for reagents you don't want to be asked about
--   use          [kind] = { taken, fights }: how much you used, over how many fights
--   pet          your pet's food (KeepPet)
--   quiverLater  the level you pressed "Not now" at for a quiver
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

-- The ammo your ranged weapon uses: "a" for arrows, "b" for bullets, or nil.
local function Firing()
	local ranged = GetInventoryItemID("player", INVSLOT_RANGED)
	if not ranged then return nil end
	local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(ranged)
	if class ~= Enum.ItemClass.Weapon then return nil end
	local weapon = Enum.ItemWeaponSubclass
	if sub == weapon.Bows or sub == weapon.Crossbow then return "a" end
	return sub == weapon.Guns and "b" or nil
end

-- Saves what your pet eats and its level, so food can be planned while it's dismissed or dead.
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

local CURRENT = 1            -- the stable slot of the pet you have with you
-- Runs when you abandon your pet, or leave it at the stable.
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
	-- nil means the pet you have out.
	if number == nil and UnitClassBase("player") == "HUNTER" then Supplies.PetGone() end
end)

-- Your pet's food: { eats = { [diet] = true }, names, level }, or nil if you have no pet. names: for the hover.
-- This runs on every bag change, so the game is only asked again after UNIT_PET (petRead) or a new level, and the
-- saved text is only parsed once.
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

-- Whether your pet eats an item, and whether it still feeds it well.
local function Feeds(id)
	local food = pet and fed[id]
	if not food or not pet.eats[food.diet] then return false, false end
	return true, food.ilvl >= pet.level - FEEDS
end

-- Whether a quiver is better than another: more slots or faster shots, and not worse at the other.
local function Roomier(quiver, than)
	return (quiver.slots > than.slots and quiver.haste >= than.haste) or (quiver.haste > than.haste and quiver.slots >= than.slots)
end

-- The best quiver or pouch you wear for this kind of ammo, or nil. Also whether there's a bag slot for a new one:
-- an empty one, or one with a quiver for the other kind.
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

-- How much ammo your quiver or pouch holds when full. 0 without one.
local function Holds(kind)
	local worn = Holder(kind)
	return worn and worn.slots * shotsOf[kind].stack or 0
end

-- How much ammo of a kind you have that you can use at your level. `held` is [item] = count, if your bags were just
-- counted.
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

-- The talent tab with the most points, or nil before your first point.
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

-- Whether you can conjure this kind.
local function Makes(kind)
	local list = ns.data.conjure and ns.data.conjure[kind]
	for spell in (list or ""):gmatch("%d+") do
		if C_SpellBook.IsSpellKnown(tonumber(spell)) then return true end
	end
	return false
end

-- Whether one of your spells uses this reagent. A spell doesn't count once you know the rank that replaces it.
local function Used(item)
	for _, spell in ipairs(item.spells) do
		if C_SpellBook.IsSpellKnown(spell[1]) and not (spell[2] and C_SpellBook.IsSpellKnown(spell[2])) then return true end
	end
	return false
end

-- Learning how much you use per fight

-- How much food and water is in your bags, weak or not. Something that restores both counts for both.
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

-- Runs when your bags change. If exactly one food or water is gone, you're alive and out of combat, and no window is
-- open that could have taken it, you ate or drank it.
-- Food that went to your pet doesn't count. fedAt: GetTime() of your last Feed Pet.
local FEED_PET, fedAt = 6991, -math.huge
local function Track()
	Load()
	local now, use = Count(), Mine().use
	local quiet = next(open) ~= nil or GetTime() - closed < 2 or InCombatLockdown() or UnitIsDeadOrGhost("player")
	for _, kind in ipairs(LEARNED) do
		local was = counted[kind]
		local fed = kind == "food" and GetTime() - fedAt < 2
		if was and was - now[kind] == 1 and not quiet and not fed then use[kind].taken = use[kind].taken + 1 end
		counted[kind] = now[kind]
	end
end

-- Runs when a fight starts. It only counts for the kinds you have with you, because without any you can't use some.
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

-- Counts the ammo a fight used. Runs when it starts (`began`) and when it ends.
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

-- How much of a kind you use per fight, and whether enough of your fights were counted to say so on the card.
local function Rate(kind)
	if kind == "ammo" then
		local mine = Mine().use.ammo
		return (mine.taken + (SHOTS[UnitClassBase("player")] or 0) * PRIOR) / (mine.fights + PRIOR), mine.fights >= PRIOR
	end
	local mine, guess = Mine().use[kind], GUESS[Role()] or GUESS.hybrid
	return (mine.taken + guess[kind] * PRIOR) / (mine.fights + PRIOR), mine.fights >= PRIOR
end

-- Whether a shop ({ [item] = true }) sells any of a kind.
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

-- Whether a result kept by Ahead still holds.
local function SameAhead(rec, guide, stepIdx, gStamp, lStamp, side, ammoKind)
	return rec ~= nil and rec.guide == guide and rec.step == stepIdx and rec.gStamp == gStamp
		and rec.lStamp == lStamp and rec.side == side and rec.stock == stockAt
		and rec.shops == D.shopsVersion and rec.firing == ammoKind
end

-- The guide's next places (G.Places), and whether they had to be worked out. nil if it ran out of time: see
-- R.AddWarm for `over`.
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

-- How many fights you have before the next vendor who sells a kind. With a guide it adds up the places before one,
-- otherwise everything left in your log. Its second result and `over` are the same as AheadPlaces'.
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
		-- The order you'll do them in isn't known, so vendors on the way don't count.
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

-- The best item of a kind that vendors commonly sell at your level. Returns how much it restores, its stack size,
-- and the level where that tier starts. New tiers of food and water start at 5, 15, 25 and so on.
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

-- The automatic amount to carry of a kind, or of a reagent (`item`). For food, water and ammo also how much you'll use
-- before the next vendor.
local function Auto(key, item)
	if item then return math.min(item.stack, REAGENT_MOST) end
	local level, mana = UnitLevel("player"), bars.mana > 0
	if key == "food" or key == "water" then
		if (key == "water" and not mana) or Makes(key) then return 0 end
		local rate = Rate(key)
		if rate <= 0 then return 0 end
		local fights = Ahead(key)
		-- Whole stacks, because half a stack takes a bag slot too.
		Load()
		local _, stack = Best(key, level)
		local carry = math.ceil(rate * math.max(fights, LEAST_FIGHTS) * MARGIN / stack) * stack
		return math.min(math.max(MOST_CARRY, stack), carry), math.ceil(rate * fights)
	elseif key == "ammo" then
		local rate = Rate("ammo")
		if not firing or rate <= 0 then return 0 end
		local fights, stack = Ahead("ammo"), shotsOf[firing].stack
		local carry = math.ceil(rate * math.max(fights, LEAST_FIGHTS) * MARGIN / stack) * stack
		-- At least enough to fill your quiver.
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

-- How much an item restores. `bar` is your maximum health or mana.
local function Gives(item, kind, bar)
	local about = SIZED[kind]
	return item[about.field] + (about.share and item[about.share] * bar / 100 or 0)
end

-- Whether an item is good enough for your level: it's from your tier (Best), or restores at least GOOD of `ref`.
-- ref: what the best sold one restores, or your whole bar if that's less.
local function Good(item, gives, ref, kind, level)
	if gives <= 0 then return false end
	local _, _, tier = Best(kind, level)
	return item.level >= tier or gives >= ref * GOOD
end

-- Which food in your bags is for your pet: { [item] = count }, and how many in all. Your own food is never in it.
--   feeds   [item] = count of what feeds your pet well
--   held    [item] = count of the food in your bags
-- Your pet gets what you can't eat, what is weak for you (Good), and the food last picked for it (T:Supplies). Of the
-- food that's good for you, it only gets what is more than you carry for yourself.
local function PetShare(feeds, held, level)
	local share, total, most = {}, 0, Carry("petfood")
	if most <= 0 then return share, 0 end
	local bar, sold = bars.health, Best("food", level)
	local ref = (bar > 0 and sold > 0) and math.min(bar, sold) or math.max(bar, sold)
	local picked, spare, good, extra = Mine().petItem, {}, {}, -(Carry("food"))
	local function Eats(id)
		local item = items[id]
		return item and not item.reagent and item.level <= level and Gives(item, "food", bar) or 0
	end
	for id, count in pairs(held) do
		if id ~= picked and Eats(id) > 0 and Good(items[id], Eats(id), ref, "food", level) then
			extra = extra + count
			if feeds[id] then good[#good + 1] = id end
		end
	end
	for id, count in pairs(feeds) do
		if Eats(id) <= 0 then
			share[id], total = count, total + count
		elseif id == picked or not Good(items[id], Eats(id), ref, "food", level) then
			spare[#spare + 1] = id
		end
	end
	-- The plainest first.
	local function Plainer(a, b)
		if fed[a].ilvl ~= fed[b].ilvl then return fed[a].ilvl < fed[b].ilvl end
		return a < b
	end
	local function Give(list, left)
		table.sort(list, Plainer)
		for _, id in ipairs(list) do
			local count = math.min(feeds[id], most - total, left)
			if count > 0 then share[id], total, left = count, total + count, left - count end
		end
	end
	Give(spare, math.huge)
	Give(good, extra)
	return share, total
end

-- The money for supplies, and the money set aside for your class trainer, in copper. Adds the trainer's cost to
-- `weighs` (see Weigh).
local function Budget(weighs)
	local money = Shy.Money()
	local due = ns.Train and ns.Train.Waiting()
	local cost = due and due.cost
	if cost and cost > 0 then weighs[#weighs + 1] = cost end
	local kept = cost and cost <= money and cost or 0
	return math.floor((money - kept) * SHARE), kept
end

-- Whenever the budget is compared with a price, that price has to be passed to Weigh. It works out how much gold you'd
-- need for it, and once you cross that amount everything is worked out again (ns.Weighed).
-- weighing: the list T:Supplies fills with these while it runs.
local weighing
local function Weigh(spent, need)
	local weighs = weighing or (state and state.weighs)
	if weighs then weighs[#weighs + 1] = state.kept + math.ceil((spent + need) / SHARE) end
end

-- Most bag changes don't matter here, so Work only runs again when something it uses changed. reading.Take reads
-- those things into a flat list and returns whether it differs from the last one.
--   now, last, n   the new list, the previous one, and its length
--   due            your bags changed since the last Take
--   more, counted  extra items to include (Supplies.Counted), as a list and by item
local reading = { now = {}, last = {}, n = 0, due = false, more = {}, counted = {} }
-- Makes changes in this item's count matter too. Aid.lua uses it for First Aid materials.
function Supplies.Counted(id)
	if reading.counted[id] then return end
	reading.counted[id] = true
	reading.more[#reading.more + 1] = id
end
-- Call it when your bags change. Supplies.Stale instead forces everything to be worked out again.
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
	-- The bags you wear, for quivers.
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

-- Makes `state`. See Supplies.Now for what's in it.
local function Work()
	stale = false
	Load()
	reading.due = false
	reading.Take()
	ReadBars()
	firing, pet = Firing(), Pet()
	local level = UnitLevel("player")
	local weighs = ns.Weighed("supplies", Supplies.Stale)
	local budget, kept = Budget(weighs)
	state = { level = level, budget = budget, kept = kept, weighs = weighs, plans = {}, wants = {}, checks = {}, tops = {}, picked = {}, unpaid = {},
		checked = {}, topped = {} }

	-- held, ammo, feeds: [item] = count. feeds: what feeds your pet well.
	local held, ammo, feeds = {}, {}, pet and {} or nil
	for bag = BACKPACK, LAST_BAG do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and items[id] and held[id] == nil then
				held[id] = C_Item.GetItemCount(id)
			elseif id and shots[id] and ammo[id] == nil then
				ammo[id] = C_Item.GetItemCount(id)
			end
			if id and pet and not feeds[id] and select(2, Feeds(id)) then feeds[id] = C_Item.GetItemCount(id) end
		end
	end
	local share, food = nil, 0
	if pet then share, food = PetShare(feeds, held, level) end

	local plans = state.plans
	for _, key in ipairs(ORDER) do
		local carry, need = Carry(key)
		local about = SIZED[key]
		local bar, sold = bars[about.bar], Best(key, level)
		local ref = (bar > 0 and sold > 0) and math.min(bar, sold) or math.max(bar, sold)
		if carry > 0 and ref > 0 then
			-- Weaker food still counts toward the amount you carry. `weak` is only for offering better food in town,
			-- and `old` for T:Swaps.
			local good, weak, old = 0, 0, nil
			for id, count in pairs(held) do
				local item = items[id]
				local pets = key == "food" and share and share[id] or 0
				count = count - pets
				local gives = count > 0 and not item.reagent and item.level <= level and Gives(item, key, bar) or 0
				if Good(item, gives, ref, key, level) then
					good = good + count
				elseif gives > 0 then
					weak = weak + count
					-- A swap sells all of an item, so nothing that is partly your pet's.
					if pets == 0 then
						old = old or {}
						old[#old + 1] = { id = id, count = count, gives = math.floor(gives + 0.5) }
					end
				end
			end
			if old then table.sort(old, ByWeak) end
			local plan = { key = key, kind = key, label = about.label, word = about.word, carry = carry, low = Low(carry),
				have = good + weak, all = good + weak, good = good, weak = weak, old = old, ref = ref, limited = about.limited }
			-- You're low if you'd run out before the next vendor.
			if need then
				plan.low = math.min(carry - 1, math.max(plan.low, need - 1))
				plan.fights, plan.rate, plan.own = Ahead(key), Rate(key)
			end
			plans[#plans + 1] = plan
		end
	end
	-- Ammo
	if firing then
		local carry, need = Carry("ammo")
		if carry > 0 then
			local have, about = Held(firing, level, ammo), AMMO[firing]
			local plan = { key = "ammo", kind = "ammo", ammo = firing, label = about.label, word = about.word, carry = carry,
				low = Low(carry), have = have, all = have, weak = 0 }
			-- `fill`: the amount is what your quiver holds, so a vendor offers to fill it.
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
	-- Pet food
	if pet then
		local carry = Carry("petfood")
		if carry > 0 then
			state.petShare = share
			plans[#plans + 1] = { key = "petfood", kind = "petfood", label = "Pet food", word = "pet food", carry = carry,
				low = Low(carry), have = food, all = food, weak = 0, eats = pet.names }
		end
	end
	-- A better quiver, for the quiver errand. Only set when someone sells one that you can use and afford, so the errand
	-- doesn't search for sellers in vain.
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
	-- Spell reagents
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
	-- Crafting materials from Supplies.Mats. Only the urgent ones are worth a stop. The rest are offered at any vendor
	-- you visit.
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
			-- Not low yet, but worth topping up in town.
			state.tops[#state.tops + 1] = plan
		elseif (plan.kind == "food" or plan.kind == "water") and (plan.weak or 0) > 0 then
			-- You have enough, but some of it is weak. Offer better in town, only as much as replaces the weak ones.
			local up = {}
			for field, value in pairs(plan) do up[field] = value end
			up.upgrade, up.have = true, plan.good
			state.tops[#state.tops + 1] = up
		end
	end
end

-- What you have and what you're short of, or nil before login:
--   level, budget, kept  your level, and the money for supplies and for the trainer (Budget)
--   plans                everything you should carry
--   wants, checks, tops  the plans you're low on, the low ones vendors only have a few of, and those to top up
--   quiver               the plan for a better quiver, if there is one
-- The other tables in it are results kept by the errands.
--
-- A plan:
--   key, kind            the kind twice. For a reagent, key is the item id and kind is "reagent"
--   label, word          its name, and its name inside a sentence
--   carry, low, have     how many you should carry, the count that's "low", and how many you have
--   good, weak, old      food, water and potions: how many are good and weak (Good), and the weak ones by item
--   ref                  what a good one is compared with (Good)
--   fights, rate, own    automatic amounts: Ahead's fights, and Rate's two results
--   upgrade              true: this one is about replacing the weak ones. `have` is only the good ones then
--   limited, fill, stack see SIZED and the ammo part of Work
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

-- An item from the data (see Load), or nil.
function Supplies.Item(id)
	Load()
	return items[id]
end

-- Whether an item is good enough for a plan. Only for food, water and potions.
function Supplies.Strong(id, plan)
	Load()
	local item = items[id]
	if not item or item.reagent or not SIZED[plan.kind] or not state then return false end
	return item.level <= state.level and Good(item, Gives(item, plan.kind, bars[SIZED[plan.kind].bar]), plan.ref, plan.kind, state.level)
end

-- Everything is worked out again the next time it's needed.
function Supplies.Stale()
	stale = true
end

-- What to buy

-- The best item in a shop for a plan, or nil. Its second result is true if the shop only has weaker ones.
--   budget  only items you can afford one purchase of. nil: any price
--   spent   how much of the budget the plans before this one use. nil: don't pass prices to Weigh
local function Pick(plan, shop, budget, spent)
	if plan.kind == "reagent" then
		local item = plan.item
		if spent and shop[item.id] and item.price > 0 then Weigh(spent, item.price) end
		return shop[item.id] and item.price > 0 and (not budget or item.price <= budget) and item or nil
	end
	if plan.kind == "ammo" then
		-- The best you can use, then the cheapest.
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
		-- The most slots, then the fastest shots, then the cheapest.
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
		-- The lowest item level that still feeds it well, then the cheapest.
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
	-- Food, water and potions: the cheapest that restores all of `ref`, or else the strongest.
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
				better = each < unit or (each == unit and (its > gives or (its == gives and id < pick.id)))
			else
				better = its > gives or (its == gives and (each < unit or (each == unit and id < pick.id)))
			end
			if better then pick, covers, unit, gives = item, full, each, its end
		end
	end
	if pick or plan.upgrade then return pick end
	-- There's no good one, so take the strongest weak one. That's still better than walking past the shop.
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

-- How many to buy and what that costs, in whole purchases within the budget. It rounds up, except for a quiver, where
-- the rest wouldn't fit. `spent` is the same as in Pick.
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

-- What to buy in a shop for these plans, in order, with one budget: { { plan, item, qty, cost, weak }, ... }.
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

-- The friendly sellers, in squares on a grid per continent, so a search only looks at the squares nearby.
-- A seller is { npc, shop, map, x, y, continent, north, west, order }. `order` breaks ties, so the same one always
-- wins.
local CELL = 400              -- yards: the size of a square
local grids, gridsSide, gridsStock, gridsShops = {}, nil, -1, -1
local gridJob

local function Square(row, column)
	return row * 4096 + column
end

-- A continent's grid, or nil: { squares = { [Square] = sellers }, filled = the same squares as a list }.
-- With `over` (see R.AddWarm) it's built in turns, and returns false until it's done.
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

-- Whether there's a seller of `kind` within `yards` of a place.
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

-- The better of two sellers: the best so far (found, its score `least`, its distance `far`) or this one. The score is
-- the distance plus FAR and WEAK, and lower is better.
local function Better(at, yards, picks, plans, found, least, far)
	if #picks == 0 then return found, least, far end
	local weak = 0
	for _, pick in ipairs(picks) do
		if pick.weak then weak = weak + 1 end
	end
	local score = yards + FAR * (#plans - #picks) + WEAK * weak
	if not least or score < least or (score == least and at.order < found.order) then return at, score, yards end
	return found, least, far
end

-- The distance from a place to a square's nearest edge. 0 inside it.
local function Gap(square, north, west)
	local top, left = square.row * CELL, square.column * CELL
	local dn = north < top and top - north or north > top + CELL and north - top - CELL or 0
	local dw = west < left and left - west or west > left + CELL and west - left - CELL or 0
	return math.sqrt(dn * dn + dw * dw)
end

-- The best seller for these plans (Better). Returns the seller, their distance, and what to buy there (Fill).
--   picked   [shop] = the result of Fill, kept between calls
--   stocked  skip vendors who were out of potions recently
-- It searches the nearest squares first. A score is never less than the distance, so it can stop once the next square
-- is further away than the best score.
local shut = {}              -- the squares still to search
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

-- What a vendor sells without these picks, as the texts for T.db.stock and T.db.shots.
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

-- Runs after what a vendor sells changed.
local function Restock()
	stockAt = stockAt + 1
	sellers, stale = nil, true
	ns.RefreshErrands()
end

-- The "supplies" errand.
local function Find(lead)
	if not T.db.supplies.on then return nil end
	local now = Supplies.Now()
	if not now then return nil end
	if #now.wants == 0 and #now.tops == 0 then
		put = false
		return nil
	end
	if put then return nil end
	-- You aren't low on anything, so only offer to top up, and only in town.
	local topping = #now.wants == 0
	local at, yards, picks = Nearest(now, topping and now.tops or now.wants, topping and now.topped or now.picked)
	-- You can't afford anything. Show the nearest seller anyway. The row is gray until you have `cost`.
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
		if plan.kind == "reagent" then
			-- A reagent goes by its item name, which leaves no room for the count on the card's title line.
			title = "Buy " .. plan.word
			caption = left:upper() .. "  \194\183  BUY HERE"
		else
			title = ("Buy %s: %s"):format(plan.word, left)
			caption = ("%s %s  \194\183  BUY HERE"):format((plan.all or plan.have) == 0 and "OUT OF" or "LOW ON", plan.word:upper())
		end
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
		mark = Supplies.MARK[first.plan.ammo or first.plan.kind],   -- what the title names first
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
					if plan.kind == "reagent" then
						Mine().off[plan.key] = true
						ns.Apply()
					else
						Shy.Settings.Change("Quest", "supplies.carry." .. plan.key, 0)
					end
				end):SetTooltip("Turn it back on under Errands, in this menu.")
			end
		end,
	}
end

-- The "potions" errand. It has no `first`, so it only leads if you take it.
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
					Shy.Settings.Change("Quest", "supplies.carry." .. pick.plan.key, 0)
				end):SetTooltip("Turn it back on under Errands, in this menu.")
			end
		end,
	}
end

-- The "quiver" errand. Like "potions", it only leads if you take it.
local function Upgrade(lead)
	if not T.db.supplies.on or T.db.supplies.quiver == false then return nil end
	local now = Supplies.Now()
	local plan = now and now.quiver
	if not plan or Mine().quiverLater == now.level or not W.Known() then return nil end
	-- This runs often, so the seller is only searched for again when you enter another grid square.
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
		mark = plan.holds == "a" and "quiver" or "bullets",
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
				Shy.Settings.Change("Quest", "supplies.quiver", false)
			end):SetTooltip("Turn it back on under Errands, in this menu.")
		end,
	}
end

-- For other addons, through Shy.addons.Quest.

-- What to buy from a vendor's items (`ids`), most urgent first: { { key, id, title, missing, have, need, low,
-- within }, ... }.
--   key      the plan's key. It stays the same if a better item is picked later
--   missing  how many to buy
--   need     how many you should carry
--   within   you can afford it. If not, `missing` is one purchase, and the window shows it gray
--   whose    for pet food: a text that says so. The card also shows it once it's bought
function T:Supplies(ids)
	if type(ids) ~= "table" or not T.db.supplies.on then return nil end
	local now = Supplies.Now()
	if not now then return nil end
	local shop = {}
	for _, id in ipairs(ids) do shop[id] = true end
	local orders, budget, yours, pets = {}, now.budget, nil, nil
	weighing = ns.Weighed("supplies window", Supplies.Stale)
	-- What you're low on first, then the rest.
	for pass = 1, 2 do
		for _, plan in ipairs(now.plans) do
			local low = plan.have <= plan.low
			-- At least one more stack fits in your quiver.
			local fills = plan.fill ~= nil and plan.carry - plan.have >= plan.stack
			if (pass == 1) == low and (low or plan.have <= plan.carry * TOP_UP or fills) then
				local item = Pick(plan, shop, budget, now.budget - budget) or Pick(plan, shop)
				if item then
					local qty, cost = Lot(plan, item, budget, now.budget - budget)
					budget = budget - cost
					local what = plan.kind == "reagent" and "" or (" on " .. plan.word)
					-- "For your pet" comes first, because a narrow card cuts the end off.
					local whose = plan.kind == "petfood" and "For your pet" or nil
					if whose then pets = item.id elseif plan.kind == "food" then yours = item.id end
					orders[#orders + 1] = { key = plan.key, id = item.id, missing = qty > 0 and qty or item.lot, have = plan.have,
						need = plan.carry, low = low, within = qty > 0, whose = whose,
						title = whose and (whose .. (plan.have == 0 and ", all out" or low and ", running low" or "")) or ((plan.all or plan.have) == 0 and plan.kind ~= "reagent" and ("Out of " .. plan.word))
							or (fills and not low and ("Fill your " .. plan.fill))
							or ((low and "Running low" or "Stock up") .. what) }
				end
			end
		end
	end
	weighing = nil
	-- Remember what was picked for your pet, so that it counts as pet food once it's in your bags (PetShare). Not if you
	-- have some already, because that's yours.
	local mine = Mine()
	if pets and pets ~= yours and pets ~= mine.petItem and C_Item.GetItemCount(pets) == 0 then
		mine.petItem = pets
	elseif yours and yours == mine.petItem and C_Item.GetItemCount(yours) == 0 then
		mine.petItem = nil
	end
	return orders
end

-- Which food in your bags is for your pet, for the Feed Pet key: { [item] = count }. nil without a pet or with pet food
-- turned off. Your own food isn't in it.
function T:PetFood()
	if not ns.char or not T.db.supplies.on then return nil end
	Supplies.Recount()   -- this can run before the bag event reaches this file
	local now = Supplies.Now()
	return now and now.petShare
end

-- How much health and mana a food or drink restores for you. nil for other items.
function T:Restores(id)
	if not Supplies.Now() then return nil end
	local item = items[id]
	if not item or item.reagent then return nil end
	local health, mana = Gives(item, "food", bars.health), Gives(item, "water", bars.mana)
	if health <= 0 and mana <= 0 then return nil end
	return math.floor(health + 0.5), math.floor(mana + 0.5)
end

-- Weak food, water and potions you could replace with something from a vendor's items (`ids`): { { key, word, bar, id,
-- gives, missing, have, need, old }, ... }, or nil.
--   bar      "health" or "mana"
--   id       the item to buy, and how much one restores (gives)
--   missing  how many to buy so you have enough good ones. 0 if you do already
--   have     how many good ones you have
--   old      the weak ones, weakest first: { { id, count, gives }, ... }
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
			-- With `upgrade`, Pick only returns good ones.
			local item = Pick(setmetatable({ upgrade = true }, { __index = plan }), shop)
			-- Don't swap what feeds your pet well, unless it eats the better one too.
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

-- Vendor windows

local function Talker()
	local guid = UnitGUID("npc")
	if guid == nil or issecretvalue(guid) then return nil end
	local kind, id = guid:match("^(%a+)%-.-%-.-%-.-%-.-%-(%d+)")
	return kind == "Creature" and tonumber(id) or nil
end

-- Saves what the open vendor sells. A vendor with none of these items is only saved if the data says they have some.
local function Note()
	local npc, count = Talker(), GetMerchantNumItems()
	if not npc or count == 0 then return end
	Load()
	if GetMerchantFilter() == LE_LOOT_FILTER_BOE then return end   -- hides food and potions
	local ids, ammo = {}, {}
	for index = 1, count do
		local id = GetMerchantItemID(index)
		if id and items[id] then ids[#ids + 1] = id end
		if id and apart[id] then ammo[#ammo + 1] = id end
	end
	table.sort(ids)
	table.sort(ammo)
	local text = table.concat(ids, ",")
	local shown = table.concat(ammo, ",")
	local thought = false
	for id in pairs(Sellers()[npc] or {}) do thought = thought or apart[id] ~= nil end
	-- The vendor window's filter starts on your class and can hide ammo and quivers from everyone but hunters.
	local whole = GetMerchantFilter() == LE_LOOT_FILTER_ALL or UnitClassBase("player") == "HUNTER"
	if T.db.shots[npc] ~= shown and (shown ~= "" or whole and (T.db.shots[npc] ~= nil or thought)) then
		T.db.shots[npc] = shown
		Restock()
	end
	local goods = false
	for id in pairs(Sellers()[npc] or {}) do goods = goods or items[id] ~= nil end
	if text == "" and T.db.stock[npc] == nil and not goods then return end
	-- A vendor who should have potions but shows none is sold out.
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

-- Buying for you

local PURCHASES = 4          -- the most purchases of one item per visit

-- Whether the game sells an item without asking you to confirm: no other currency, no high price, refundable.
local function Buyable(index, info)
	return info and info.isPurchasable ~= false and not info.hasExtendedCost and (info.price or 0) > 0
		and info.price < MERCHANT_HIGH_PRICE_COST and C_MerchantFrame.IsMerchantItemRefundable(index)
end

-- Buys at least `want` of an item, in the stacks the vendor sells. Returns how many, and what they cost.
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

-- Buys what your quests need, then what you're low on. Not while you hold Shift.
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

local trackSoon              -- Track runs on the next frame
local trackAfter = false     -- Track runs when the fight ends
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
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:SetScript("OnEvent", function(_, event, kind, _, spell)
	if not ns.char then return end
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		if not issecretvalue(spell) and spell == FEED_PET then fedAt = GetTime() end
		return
	end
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
		if UnitClassBase("player") == "HUNTER" then
			stale, petRead = true, false
			ns.RefreshErrands()
		end
		return
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		-- Your ranged weapon decides which ammo you need.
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
		-- You can't eat in combat, and every shot a hunter fires changes the bags.
		trackAfter = true
	elseif event == "BAG_UPDATE_DELAYED" then
		-- Looting already causes a lot of work this frame.
		if not trackSoon then
			trackSoon = true
			C_Timer.After(0, reading.Track)
		end
	end
	-- ShyQuest.lua already rebuilds the route when your bags change.
	if event == "BAG_UPDATE_DELAYED" then
		reading.due = true
		return
	end
	stale = true
	if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
		Note()
		if event == "MERCHANT_SHOW" then Buy() end
		-- MERCHANT_UPDATE fires for every item you buy or sell, so don't rebuild the whole route.
		ns.RefreshErrands()
		return
	elseif event == "UNIT_MAXHEALTH" or event == "UNIT_MAXPOWER" then
		-- Every buff can change these. The next route build is soon enough.
		return
	end
	if TALENTS[event] then tabStale = true end
	ns.Refresh()
end)
Shy:On("SHY_SPELLS", function()
	stale, tabStale = true, true
	if ns.char then ns.RefreshErrands() end
end)

ns.OnApply(function()
	stale = true
end)

ns.CardSwitch("town", function(root)
	root:CreateCheckbox("Restock supplies", function() return T.db.supplies.on end, function()
		Shy.Settings.Change("Quest", "supplies.on", not T.db.supplies.on)
	end):SetDetail("when you run low")
	-- Whatever you turned off with a stop's "Stop asking for" is listed here, so you can turn it back on.
	if not T.db.supplies.on or not ns.char then return end
	local carry = T.db.supplies.carry
	for _, key in ipairs(ORDER) do
		if carry[key] == 0 then
			root:CreateCheckbox("Ask for " .. SIZED[key].word, function() return carry[key] ~= 0 end, function()
				Shy.Settings.Change("Quest", "supplies.carry." .. key, carry[key] ~= 0 and 0 or "auto")
			end)
		end
	end
	for _, kept in ipairs({ { "ammo", "ammo" }, { "petfood", "pet food" } }) do
		local key = kept[1]
		if carry[key] == 0 then
			root:CreateCheckbox("Ask for " .. kept[2], function() return carry[key] ~= 0 end, function()
				Shy.Settings.Change("Quest", "supplies.carry." .. key, carry[key] ~= 0 and 0 or "auto")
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
			Shy.Settings.Change("Quest", "supplies.quiver", T.db.supplies.quiver == false)
		end)
	end
end)

-- Settings

local AMOUNTS = { water = { 10, 20, 40, 60, 80 }, food = { 10, 20, 40, 60, 80 }, heal = { 5, 10, 20 }, mana = { 5, 10, 20 },
	ammo = { 200, 400, 600, 1000 }, petfood = { 10, 20, 40 }, reagents = { 5, 10, 20 } }
-- The classes that see a setting. Without an entry, everyone does.
local FOR = { ammo = { HUNTER = true, WARRIOR = true, ROGUE = true }, petfood = { HUNTER = true } }

local function Amount(key, label, desc)
	local choices = { { value = "auto", text = "Automatic" }, { value = 0, text = "Off" } }
	for _, count in ipairs(AMOUNTS[key]) do choices[#choices + 1] = { value = count, text = tostring(count) } end
	local only = FOR[key]
	return { id = "supplies.carry." .. key, label = label, items = choices, default = "auto", sub = true, desc = desc,
		words = "carry stock amount",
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
		desc = "A nearby vendor with a bigger quiver or ammo pouch for your level shows up in your errands." },
	Amount("reagents", "Spell reagents", "Runes, ankhs, candles and seeds. Automatic keeps a stack of each, up to 20."),
	Amount("heal", "Healing potions", "How many to carry. Automatic is 5 from level 10."),
	Amount("mana", "Mana potions", "How many to carry. Automatic is 5 for casters from level 15."),
})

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
