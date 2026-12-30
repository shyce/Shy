-- What you use yourself, so the Sell page doesn't offer it first: the ammo your ranged weapon shoots, food and drink for
-- your level, a small supply of potions and bandages, what your quests need, and your favorites.
--   ns.Keep(item, count, bag, slot) -> why, sure
--       why   a few words for the row ("your food"), or nil if it's for sale
--       sure  false while the game hasn't loaded the item yet. Ask again later then

local ADDON, ns = ...

-- BELOW, ABOVE: a supply is for your level if it needs at most this many levels less or more than you have. Food comes in
-- steps of 10 levels. SMALL: with more than this many, potions and bandages are for sale.
local K = { BELOW = 10, ABOVE = 2, SMALL = { potion = 5, bandage = 10 } }
local CLASS, USE, WEAPON = Enum.ItemClass, Enum.ItemConsumableSubclass, Enum.ItemWeaponSubclass
-- What each ranged weapon shoots: the subclass of the ammo. The client has no enum for it.
local ARROW, BULLET = 2, 3
local SHOOTS = { [WEAPON.Bows] = ARROW, [WEAPON.Crossbow] = ARROW, [WEAPON.Guns] = BULLET }
local WORDS = { ammo = "your ammo", food = "your food and drink", potion = "your potions", bandage = "your bandages",
	quest = "for a quest", favorite = "a favorite" }

-- The subclass of the ammo your ranged weapon shoots, or nil.
local function Shoots()
	local uses = UnitUsesAmmo("player")
	if issecretvalue(uses) or not uses then return nil end
	local weapon = GetInventoryItemID("player", INVSLOT_RANGED)
	if issecretvalue(weapon) or not weapon then return nil end
	local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(weapon)
	return class == CLASS.Weapon and SHOOTS[sub] or nil
end

-- Which supply an item is, or nil.
local function Supply(item)
	local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(item)
	if class == CLASS.Projectile then return sub == Shoots() and "ammo" or nil end
	if class ~= CLASS.Consumable then return nil end
	return sub == USE.Fooddrink and "food" or sub == USE.Potion and "potion" or sub == USE.Bandage and "bandage" or nil
end

function ns.Keep(item, count, bag, slot)
	local bags = Shy.addons.Bags
	if bags and bags.IsFavorite and bags:IsFavorite(item) then return WORDS.favorite, true end
	if bags and bags.QuestNeeds and bags:QuestNeeds(item, bag, slot) then return WORDS.quest, true end
	local supply = Supply(item)
	if not supply or count > (K.SMALL[supply] or math.huge) then return nil, true end
	if supply == "ammo" then
		local worn = GetInventoryItemID("player", INVSLOT_AMMO)
		if not issecretvalue(worn) and worn == item then return WORDS.ammo, true end
	end
	local name, _, _, _, need = C_Item.GetItemInfo(item)
	if not name then return nil, false end
	local over = UnitLevel("player") - (need or 0)
	if over <= K.BELOW and over >= -K.ABOVE then return WORDS[supply], true end
	return nil, true
end
