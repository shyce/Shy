-- Every stat an item can carry in this game, as you weigh it. Items.lua reads items by it, Model.lua works out
-- what each is worth to you where it can, and Weights.lua lists it.
--   ns.STAT_GROUPS   { { key, name } }, in the order they're listed
--   ns.STATS         { { key, group, game (the stat table's keys, read into this one), name (when the game's
--                      word won't do), top (the most a weight's slider goes to), step, counted (worked out from
--                      your character), school, skill (the weapon kinds it is the skill of), versus, family (the
--                      stat it reads as one with), room (points of it an item carries for one of a main stat) } }
--   ns.STAT_BY       key -> its entry
-- Weights are in points of your best main stat: 1 is worth as much as a point of it.

local ADDON, ns = ...

ns.STAT_GROUPS = {
	{ key = "main", name = "Main stats" },
	{ key = "weapon", name = "Weapons" },
	{ key = "physical", name = "Attack" },
	{ key = "spell", name = "Spells" },
	{ key = "defense", name = "Defense" },
	{ key = "resist", name = "Resistances" },
	{ key = "skill", name = "Weapon skills" },
	{ key = "versus", name = "Against a kind of creature" },
}

local S = {}
ns.STATS = S
local function Add(group, key, game, more)
	local entry = more or {}
	entry.key, entry.group = key, group
	entry.game = type(game) == "table" and game or (game and { game }) or {}
	if entry.counted == nil then entry.counted = true end
	S[#S + 1] = entry
end

-- Main stats.
Add("main", "str", "ITEM_MOD_STRENGTH_SHORT")
Add("main", "agi", "ITEM_MOD_AGILITY_SHORT")
Add("main", "sta", "ITEM_MOD_STAMINA_SHORT")
Add("main", "int", "ITEM_MOD_INTELLECT_SHORT")
Add("main", "spi", "ITEM_MOD_SPIRIT_SHORT")

-- A weapon's damage, by the hand it is in (read from the item's damage per second).
Add("weapon", "mainDps", nil, { name = "Main hand DPS", top = 10, step = 0.05 })
Add("weapon", "offDps", nil, { name = "Off hand DPS", top = 10, step = 0.05 })
Add("weapon", "rangedDps", nil, { name = "Ranged DPS", top = 10, step = 0.05 })

-- Attack.
Add("physical", "ap", "ITEM_MOD_ATTACK_POWER_SHORT")
Add("physical", "apMelee", "ITEM_MOD_MELEE_ATTACK_POWER_SHORT")
Add("physical", "rap", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT")
Add("physical", "feral", "ITEM_MOD_FERAL_ATTACK_POWER_SHORT")
Add("physical", "hit", { "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT" }, { top = 5, step = 0.05 })
Add("physical", "hitRanged", "ITEM_MOD_HIT_RANGED_RATING_SHORT", { top = 5, step = 0.05 })
Add("physical", "crit", { "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT" }, { top = 5, step = 0.05 })
Add("physical", "critRanged", "ITEM_MOD_CRIT_RANGED_RATING_SHORT", { top = 5, step = 0.05 })
Add("physical", "haste", "ITEM_MOD_HASTE_RATING_SHORT", { top = 5, step = 0.05 })
Add("physical", "expertise", "ITEM_MOD_EXPERTISE_RATING_SHORT", { top = 5, step = 0.05 })
Add("physical", "hitPct", nil, { name = "Hit %", top = 30, step = 0.1 })
Add("physical", "critPct", nil, { name = "Crit %", top = 30, step = 0.1 })
Add("physical", "hastePct", nil, { name = "Haste %", top = 30, step = 0.1 })
Add("physical", "expertisePct", nil, { name = "Expertise %", top = 30, step = 0.1 })
Add("physical", "armorPen", "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT", { counted = false })
Add("physical", "physical", "ITEM_MOD_PHYSICAL_DAMAGE_DONE_SHORT", { counted = false })

-- Spells.
Add("spell", "power", "ITEM_MOD_SPELL_POWER_SHORT")
Add("spell", "spell", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT")
Add("spell", "heal", "ITEM_MOD_SPELL_HEALING_DONE_SHORT")
for _, school in ipairs({ "holy", "fire", "nature", "frost", "shadow", "arcane" }) do
	Add("spell", "school_" .. school, "ITEM_MOD_" .. school:upper() .. "_DAMAGE_DONE_SHORT", { school = school })
end
Add("spell", "spellHit", "ITEM_MOD_HIT_SPELL_RATING_SHORT", { top = 5, step = 0.05 })
Add("spell", "spellCrit", "ITEM_MOD_CRIT_SPELL_RATING_SHORT", { top = 5, step = 0.05 })
Add("spell", "mp5", { "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_POWER_REGEN0_SHORT" }, { top = 5, step = 0.05 })
Add("spell", "mana", "ITEM_MOD_MANA_SHORT", { top = 0.5, step = 0.005 })
Add("spell", "spellPen", "ITEM_MOD_SPELL_PENETRATION_SHORT", { counted = false })
for _, school in ipairs({ "fire", "nature", "frost", "shadow", "arcane" }) do
	Add("spell", "pen_" .. school, "ITEM_MOD_" .. school:upper() .. "_PENETRATION_SHORT", { counted = false, school = school })
end

-- Defense.
Add("defense", "armor", "RESISTANCE0_NAME", { top = 0.25, step = 0.005 })
Add("defense", "health", "ITEM_MOD_HEALTH_SHORT", { top = 0.5, step = 0.005 })
Add("defense", "hp5", { "ITEM_MOD_HEALTH_REGEN_SHORT", "ITEM_MOD_HEALTH_REGENERATION_SHORT" }, { top = 5, step = 0.05 })
Add("defense", "defense", "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", { top = 5, step = 0.05 })
Add("defense", "dodge", "ITEM_MOD_DODGE_RATING_SHORT", { top = 5, step = 0.05 })
Add("defense", "parry", "ITEM_MOD_PARRY_RATING_SHORT", { top = 5, step = 0.05 })
Add("defense", "block", "ITEM_MOD_BLOCK_RATING_SHORT", { top = 5, step = 0.05 })
Add("defense", "blockValue", "ITEM_MOD_BLOCK_VALUE_SHORT", { counted = false })
Add("defense", "dodgePct", nil, { name = "Dodge %", top = 30, step = 0.1 })
Add("defense", "parryPct", nil, { name = "Parry %", top = 30, step = 0.1 })
Add("defense", "blockPct", nil, { name = "Block %", top = 30, step = 0.1 })

-- Resistances. Resistance to every school counts for each.
for _, school in ipairs({ "fire", "frost", "nature", "shadow", "arcane" }) do
	Add("resist", "res_" .. school, "ITEM_MOD_" .. school:upper() .. "_RESISTANCE_SHORT", { counted = false, school = school, top = 1, step = 0.01 })
end
ns.ALL_RESISTANCES = "ITEM_MOD_SPELL_RESISTANCE_ALL_SCHOOLS_SHORT"

-- Weapon skills: each counts with the weapon you fight with of its kind (Enum.ItemWeaponSubclass names).
local SKILLS = {
	{ "axes", "ITEM_MOD_AXES_SHORT", { "Axe1H" } },
	{ "axes2", "ITEM_MOD_TWOHANDED_AXES_SHORT", { "Axe2H" } },
	{ "maces", "ITEM_MOD_MACES_SHORT", { "Mace1H" } },
	{ "maces2", "ITEM_MOD_TWOHANDED_MACES_SHORT", { "Mace2H" } },
	{ "swords", "ITEM_MOD_SWORDS_SHORT", { "Sword1H" } },
	{ "swords2", "ITEM_MOD_TWOHANDED_SWORDS_SHORT", { "Sword2H" } },
	{ "daggers", "ITEM_MOD_DAGGERS_SHORT", { "Dagger" } },
	{ "fist", "ITEM_MOD_FIST_WEAPONS_SHORT", { "Unarmed" } },
	{ "polearms", "ITEM_MOD_POLEARMS_SHORT", { "Polearm" } },
	{ "staves", "ITEM_MOD_STAVES_SHORT", { "Staff" } },
	{ "bows", "ITEM_MOD_BOWS_SHORT", { "Bows" } },
	{ "guns", "ITEM_MOD_GUNS_SHORT", { "Guns" } },
	{ "crossbows", "ITEM_MOD_CROSSBOWS_SHORT", { "Crossbow" } },
	{ "thrown", "ITEM_MOD_THROWN_SHORT", { "Thrown" } },
	{ "wands", "ITEM_MOD_WANDS_SHORT", { "Wand" } },
}
for _, skill in ipairs(SKILLS) do
	Add("skill", "skill_" .. skill[1], skill[2], { skill = skill[3], top = 5, step = 0.05 })
end
Add("skill", "skill_dual", "ITEM_MOD_DUAL_WIELD_SHORT", { counted = false, top = 5, step = 0.05 })

-- Attack power and spell damage against one kind of creature.
for _, kind in ipairs({ "HUMANOID", "BEAST", "UNDEAD", "DEMON", "ELEMENTAL", "GIANT", "DRAGONKIN", "MECHANICAL" }) do
	Add("versus", "apVs_" .. kind:lower(), "ITEM_MOD_ATTACK_POWER_VS_" .. kind .. "_SHORT", { versus = "ap" })
	Add("versus", "spellVs_" .. kind:lower(), "ITEM_MOD_SPELL_DAMAGE_VS_" .. kind .. "_SHORT", { versus = "spell" })
end

-- Stats that read as one when weighed in short: a rating and its percent, every kind of attack power or spell
-- power. The family is named after its first key.
local FAMILY = {
	hitPct = "hit", critPct = "crit", hastePct = "haste", expertisePct = "expertise",
	dodgePct = "dodge", parryPct = "parry", blockPct = "block", apMelee = "ap", spell = "power",
}
for _, school in ipairs({ "holy", "fire", "nature", "frost", "shadow", "arcane" }) do FAMILY["school_" .. school] = "power" end

-- Hand-set, rough: how many points of a stat an item carries in the room of one point of a main stat. It puts
-- every stat on one scale: worth per point times this is worth per room on an item.
local ROOM = {
	ap = 2, apMelee = 2, rap = 2.5, feral = 2, power = 1.15, spell = 1.15, heal = 2.2,
	mp5 = 0.4, hp5 = 0.4, mana = 10, health = 10, armor = 10,
	hitPct = 0.08, critPct = 0.08, hastePct = 0.08, expertisePct = 0.08,
	dodgePct = 0.08, parryPct = 0.08, blockPct = 0.08,
}
for _, school in ipairs({ "holy", "fire", "nature", "frost", "shadow", "arcane" }) do ROOM["school_" .. school] = 1.4 end

ns.STAT_BY = {}
for _, entry in ipairs(S) do
	entry.top, entry.step = entry.top or 2, entry.step or 0.01
	entry.family, entry.room = FAMILY[entry.key] or entry.key, ROOM[entry.key] or 1
	ns.STAT_BY[entry.key] = entry
end
