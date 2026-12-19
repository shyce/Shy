-- Scores a gear change as percent on each thing a way of playing cares about (axes), weighed for the
-- character's talent build. Stat conversions are asked of the client as the character sheet does: strength
-- and agility to attack power and crit, ratings to percent at the character's level, intellect to mana and
-- spell crit, spirit to regen, armor to damage taken. Hand-set numbers are marked. You may set your own weight
-- for any stat of any build or role, kept for each character (ShyGearCharDB.scales): it counts in place of what the
-- stat was worked out to be worth.
-- A build in your other talent group (dual spec) is weighed with that group's talents.
--
-- Axes: damage (melee), shoot (ranged), spell (spell damage), heal, tough (effective health from health,
--   armor, dodge, parry and block), mana (the pool), regen (mana between pulls; health for those without
--   mana), wand. Hunters and casters without a wand count their melee too (STAB).
-- Verdict: { kind = "upgrade" | "later" | "same" | "worse" | "cant", score (weighted percent),
--   axes = { damage =, tough =, ... }, d (stat changes), item, over (replaced item; nil for an empty slot),
--   slot, later (required level), soon (within SOON levels), extra (an effect that isn't scored),
--   why (for "cant"), light (lighter armor than the character's own), heavier (the character's own armor
--   over lighter), keep (score used when choosing between items; halved for light armor) }

local ADDON, ns = ...
local T = ns.T

-- Hand-set: what one percent on each axis is worth to a way of playing; its main axis is 1.
--   hand     where its weapon damage comes from: "melee" or "ranged" (nil: spells)
--   armored  wants the heaviest armor it can wear (casters take their stats from any)
--   shield   keeps a shield in the off hand: a weapon is never weighed for it
--   twin     fights with a weapon in each hand once it can dual wield: a two-hander is never weighed for it
--   keeps    what it keeps up (ns.KEPT: a form, "cat", "bear", "moonkin", or an armor, "mage armor"): weighed as
--            with it up, whatever form you are in, with what it and your talents for it add (Mods)
--   poison   the share of its damage from poisons, near flat (weapons and attack power don't raise it)
--   resting  the share of mana regen that comes outside casting (drinking, between pulls); the rest is regen
--            kept while casting (talents, armors). nil: all of it counts as resting
ns.ROLES = {
	melee  = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.08 },
	ranged = { hand = "ranged", armored = true, shoot = 1, tough = 0.25, mana = 0.2, regen = 0.2 },
	tank   = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.5, shoot = 0.05, regen = 0.05 },
	caster = { spell = 1, tough = 0.3, mana = 0.45, regen = 0.4, wand = 0.2 },
	healer = { heal = 1, spell = 0.2, tough = 0.25, mana = 0.65, regen = 0.45, wand = 0.2 },
}
local R = ns.ROLES

-- Hand-set: the same for each leveling talent build (ShyCore's), by class and build id.
ns.BUILDS = {
	WARRIOR = {
		-- (Stamina is 15 health a point since 1 Dec: survival weighs less than before, strength leads.)
		protsolo = { hand = "melee", armored = true, shield = true, damage = 1, tough = 0.4, shoot = 0.05, regen = 0.05 },
		arms     = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.2, regen = 0.08 },
		fury     = { hand = "melee", armored = true, twin = true, damage = 1, shoot = 0.05, tough = 0.25, regen = 0.07 },
		prot     = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.5, shoot = 0.05, regen = 0.03 },
		armspvp  = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.6, regen = 0.02 },
	},
	ROGUE = {
		combat        = { hand = "melee", armored = true, twin = true, poison = 0.1, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.06 },
		assassination = { hand = "melee", armored = true, twin = true, poison = 0.2, damage = 1, shoot = 0.05, tough = 0.35, regen = 0.06 },
		subtlety      = { hand = "melee", armored = true, twin = true, poison = 0.05, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.06 },
		subpvp        = { hand = "melee", armored = true, twin = true, poison = 0.05, damage = 1, shoot = 0.05, tough = 0.7, regen = 0.03 },
	},
	HUNTER = {
		bm       = { hand = "ranged", armored = true, shoot = 1, tough = 0.25, mana = 0.15, regen = 0.2 },
		mm       = { hand = "ranged", armored = true, shoot = 1, tough = 0.25, mana = 0.15, regen = 0.2 },
		survival = { hand = "melee", armored = true, damage = 1, shoot = 0.35, tough = 0.4, mana = 0.15, regen = 0.2 },
		lonewolf = { hand = "ranged", armored = true, shoot = 1, tough = 0.25, mana = 0.2, regen = 0.15 },
		bmpvp    = { hand = "ranged", armored = true, shoot = 1, tough = 0.7, mana = 0.2, regen = 0.1 },
	},
	PALADIN = {
		-- Ret's seals, judgements and Holy Strike gain 0.29 to 0.43 of your spell damage a hit, so it counts for ret.
		ret    = { hand = "melee", armored = true, damage = 1, spell = 0.5, heal = 0.1, tough = 0.3, mana = 0.15, regen = 0.1, schools = { holy = 1 } },
		holy   = { heal = 1, damage = 0.2, spell = 0.1, tough = 0.3, mana = 0.3, regen = 0.2, schools = { holy = 1 } },
		prot   = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.3, spell = 0.5, heal = 0.05, mana = 0.3, regen = 0.1, schools = { holy = 1 } },
		retpvp = { hand = "melee", armored = true, damage = 1, spell = 0.5, heal = 0.15, tough = 0.75, mana = 0.15, regen = 0.05, schools = { holy = 1 } },
	},
	SHAMAN = {
		enh   = { hand = "melee", armored = true, damage = 1, spell = 0.2, heal = 0.05, tough = 0.3, mana = 0.08, regen = 0.06, schools = { nature = 0.7, fire = 0.25, frost = 0.05 } },
		ele   = { spell = 1, damage = 0.1, heal = 0.1, tough = 0.3, mana = 0.3, regen = 0.25, schools = { nature = 0.8, fire = 0.2 } },
		resto = { heal = 1, spell = 0.25, damage = 0.1, tough = 0.2, mana = 0.12, regen = 0.12, schools = { nature = 1 } },
		tank  = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.55, spell = 0.2, heal = 0.05, mana = 0.15, regen = 0.05, schools = { nature = 0.85, fire = 0.15 } },
		pvp   = { hand = "melee", armored = true, damage = 1, spell = 0.35, heal = 0.1, tough = 0.7, mana = 0.08, regen = 0.03, schools = { nature = 0.6, frost = 0.3, fire = 0.1 } },
	},
	DRUID = {
		cat      = { hand = "melee", armored = true, keeps = "cat", damage = 1, heal = 0.1, tough = 0.3, mana = 0.15, regen = 0.1 },
		bear     = { hand = "melee", armored = true, keeps = "bear", tough = 1, damage = 0.5, heal = 0.05, mana = 0.05, regen = 0.05 },
		balance  = { keeps = "moonkin", spell = 1, heal = 0.15, tough = 0.35, mana = 0.4, regen = 0.4, schools = { arcane = 0.6, nature = 0.4 } },
		resto    = { heal = 1, spell = 0.2, damage = 0.1, tough = 0.25, mana = 0.5, regen = 0.5, schools = { nature = 0.6, arcane = 0.4 } },
		feralpvp = { hand = "melee", armored = true, keeps = "cat", damage = 1, heal = 0.1, tough = 0.7, mana = 0.25, regen = 0.05 },
	},
	MAGE = {
		frost    = { keeps = "mage armor", resting = 0.6, spell = 1, tough = 0.3, mana = 0.5, regen = 0.2, wand = 0.15, schools = { frost = 1 } },
		fire     = { keeps = "mage armor", resting = 0.6, spell = 1, tough = 0.3, mana = 0.45, regen = 0.2, wand = 0.15, schools = { fire = 1 } },
		arcane   = { keeps = "mage armor", resting = 0.6, spell = 1, tough = 0.3, mana = 0.4, regen = 0.35, wand = 0.1, schools = { arcane = 1 } },
		frostaoe = { keeps = "mage armor", resting = 0.6, spell = 1, tough = 0.45, mana = 0.7, regen = 0.3, wand = 0.05,
			schools = { frost = 0.75, fire = 0.25 } },
		frostpvp = { keeps = "mage armor", resting = 0.4, spell = 1, tough = 0.6, mana = 0.35, regen = 0.1, wand = 0.05,
			schools = { frost = 0.85, arcane = 0.15 } },
	},
	WARLOCK = {
		aff     = { spell = 1, tough = 0.45, mana = 0.3, regen = 0.25, wand = 0.3, schools = { shadow = 1 } },
		demo    = { spell = 1, tough = 0.5, mana = 0.3, regen = 0.25, wand = 0.25, schools = { shadow = 0.65, fire = 0.35 } },
		destro  = { spell = 1, tough = 0.4, mana = 0.45, regen = 0.3, wand = 0.15, schools = { fire = 0.6, shadow = 0.4 } },
		demopvp = { spell = 1, tough = 0.9, mana = 0.3, regen = 0.2, wand = 0.05, schools = { shadow = 0.9, fire = 0.1 } },
	},
	PRIEST = {
		-- (Shadowform halves shadow spells' mana cost: its record scales mana and regen down once you have it.)
		shadow    = { resting = 0.6, spell = 1, heal = 0.05, tough = 0.3, mana = 0.45, regen = 0.45, wand = 0.45, schools = { shadow = 1 } },
		wand      = { resting = 0.8, wand = 1, spell = 0.5, heal = 0.1, tough = 0.4, mana = 0.4, regen = 0.45, schools = { shadow = 0.5, holy = 0.5 } },
		disc      = { resting = 0.3, heal = 1, spell = 0.25, tough = 0.3, mana = 0.6, regen = 0.45, wand = 0.3, schools = { holy = 0.5, shadow = 0.5 } },
		holy      = { resting = 0.3, heal = 1, spell = 0.2, tough = 0.25, mana = 0.65, regen = 0.5, wand = 0.3, schools = { holy = 1 } },
		shadowpvp = { resting = 0.4, spell = 1, heal = 0.05, tough = 0.8, mana = 0.5, regen = 0.3, wand = 0.15, schools = { shadow = 1 } },
	},
}

local CLASS_SCHOOLS = {
	PALADIN = { holy = 1 }, SHAMAN = { nature = 0.8, fire = 0.2 }, DRUID = { arcane = 0.5, nature = 0.5 },
	MAGE = { frost = 0.5, fire = 0.5 }, WARLOCK = { shadow = 0.8, fire = 0.2 }, PRIEST = { shadow = 0.8, holy = 0.2 },
}
local EMPTY = {}

-- Multiplier on survival for the player's lean setting.
local LEAN = { damage = 0.5, balanced = 1, tough = 2 }

local ARMOR_PER_AGILITY = 2   -- a local in Blizzard's PaperDollFrameStats.lua
local DEFENSE_EACH = 0.04     -- STAT_PER_DEFENSE there: a defense point's miss, dodge, parry and block
local OFF_HAND = 0.5          -- off-hand weapons hit for half; not in any client table
-- The game's hit caps against a target of your level (CR_*_HIT_CAP_TOOLTIP): melee and ranged, dual
-- wielding, spells.
local MISS, MISS_DUAL, MISS_SPELL = 5, 24, 4
local DODGED = 5              -- BASE_ENEMY_DODGE_CHANCE[0] in Blizzard's PaperDollFrameStats.lua
local CRIT_SPELL = 0.5        -- a spell crit adds 50%, a weapon crit 100%
local CAN_BLOCK = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local BLOCK_BASE = 5          -- block chance a shield brings, before skill
-- Hand-set: share of a blocked hit a block stops; share of physical damage that comes from swings and
-- shots (what haste speeds up).
local BLOCKED, HASTED = 0.3, 0.7
-- A top-rank spell's base damage in points of spell damage, by level: the client's top Frostbolt and Fireball
-- at each level, base over coefficient. A point of spell damage is worth one point of that; each you have
-- already makes the next worth a little less. Hand-set for healing: percent a point adds, times your level.
local SPELL_BASE = { { 0, 0 }, { 10, 60 }, { 20, 95 }, { 30, 143 }, { 40, 211 }, { 50, 341 }, { 60, 533 } }
local HEAL_SHARE = 7
local function SpellBase(level)
	for i = 2, #SPELL_BASE do
		local low, high = SPELL_BASE[i - 1], SPELL_BASE[i]
		if level <= high[1] or i == #SPELL_BASE then
			return low[2] + (high[2] - low[2]) * (level - low[1]) / (high[1] - low[1])
		end
	end
end
-- GetSpellBonusDamage's school numbers (the character sheet reads 2 holy to 7 arcane).
local SCHOOL_INDEX = { holy = 2, fire = 3, nature = 4, frost = 5, shadow = 6, arcane = 7 }
local HEAL_AS_SPELL = 1 / 3   -- healing on an item also adds a third as much spell damage

-- Talents (Data/Talents.lua) count at the ranks you have. Hand-set: the share of physical damage from
-- abilities, which crit damage talents touch; the share of the time Spirit Tap is up while leveling; spell
-- damage per Intellect from Arcane Blast (12% a charge on the client's 400573, two charges on average); the
-- share of your healing a heal over time running out stands for (Bloom: about one in three of a druid's heals
-- ends that way); the share of an arcane mage's damage from Arcane Wrath (its spell damage from your mana).
local ABILITY_SHARE, TAPPED, BLAST, EXPIRED, WRATHED = 0.5, 0.5, 0.24, 0.3, 0.4

-- Armor proficiency spells, heaviest first: { weight, spellID } (Plate Mail, Mail, Leather, Cloth).
local TRAINED = { { 4, 750 }, { 3, 8737 }, { 2, 9077 }, { 1, 9078 } }
-- Hand-set: between two upgrades, lighter armor than the character's own counts for this much.
local STOPGAP = 0.5

-- Hand-set: what melee damage counts for those who don't fight in melee, while leveling. A caster who can use
-- a wand but has none yet stabs when its mana runs low; a hunter swings when something gets close. (Casters
-- without wands weigh melee in their build's own damage weight.)
local STAB = { caster = 0.2, ranged = 0.15 }
local SHOOT = 5019   -- the wand's Shoot (the game's targeting bar gives it for the Wand subclass)

-- Hand-set: a weapon skill point's hit and crit with that kind of weapon, against a target of your level; the
-- share of your fights against any one kind of creature while leveling (attack power against undead).
local SKILL_EACH, VERSUS = 0.04, 0.15

local POISONS = 20  -- the level rogues learn poisons
local MARGIN = 1    -- weighted percent within which a trade counts as "same"
local DOWN = 3      -- weighted percent lighter armor must gain to replace your own type
local SOON = 3      -- levels ahead an upgrade is still marked
local STALE = 5     -- seconds a snapshot of the character is kept (buffs change it)

local AXES = { "damage", "shoot", "spell", "heal", "tough", "mana", "regen", "wand" }
local AXIS_NAME = { spell = "spell damage", heal = "healing", tough = "survival", mana = "mana", wand = "wand damage" }
local DPS_OF = { [INVSLOT_MAINHAND] = "mainDps", [INVSLOT_OFFHAND] = "offDps", [INVSLOT_RANGED] = "rangedDps" }
-- Ratings and the combat rating each is read as, by what it counts for.
local RATINGS = {
	hit = CR_HIT_MELEE, hitRanged = CR_HIT_RANGED, spellHit = CR_HIT_SPELL,
	crit = CR_CRIT_MELEE, critRanged = CR_CRIT_RANGED, spellCrit = CR_CRIT_SPELL,
	haste = CR_HASTE_MELEE, hasteRanged = CR_HASTE_RANGED, spellHaste = CR_HASTE_SPELL,
	expertise = CR_EXPERTISE, defense = CR_DEFENSE_SKILL, dodge = CR_DODGE, parry = CR_PARRY, block = CR_BLOCK,
}

local me
local snapshots = {}
local verdicts, targetVerdicts = {}, {}
local mods = {}   -- "group/form" -> what talents and form add (Mods), read again when they change (ns.ForgetTalents)
local STAT_KEYS = { "str", "agi", "sta", "int", "spi" }
local STAT_ID = { str = LE_UNIT_STAT_STRENGTH, agi = LE_UNIT_STAT_AGILITY, sta = LE_UNIT_STAT_STAMINA,
	int = LE_UNIT_STAT_INTELLECT, spi = LE_UNIT_STAT_SPIRIT }

-- Shared scratch tables and lookup constants kept in one table to stay within Lua 5.1 upvalue limits.
local SCRATCH = {
	SCHOOL_STAT = {
		holy = "school_holy", fire = "school_fire", nature = "school_nature",
		frost = "school_frost", shadow = "school_shadow", arcane = "school_arcane",
	},
	APART = { weapon = true, versus = true, skill = true, resist = true },
	MAX_VERDICTS = 500,
	verdictCount = 0,
	targetCounts = {},
	single = {},
	axes = {},
	rest = {},
	places = {},
	placeBySlot = {},
	twoHand = { slot = INVSLOT_MAINHAND, off = { INVSLOT_MAINHAND, INVSLOT_OFFHAND } },
	rankPool = {},
	rankList = {},
	wordsBuf = {},
}
for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
	SCRATCH.placeBySlot[slot] = { slot = slot, off = { slot } }
end
for i = 1, #AXES + 1 do
	SCRATCH.rankPool[i] = {}
end

local function Plain(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)
		if v == nil or issecretvalue(v) then return false end
	end
	return true
end

-- Value of one more point of a stat, from the client's function of the whole stat.
local function Slope(fn, stat, at)
	local here, there = fn(stat, at), fn(stat, at + 10)
	if not Plain(here, there) then return end
	return (there - here) / 10
end

-- A rating's percent per point at the character's level.
local function Rate(rating)
	local n = GetCombatRatingBonusForCombatRatingValue(rating, 100)
	if not Plain(n) then return 0 end
	return n / 100
end

local function Per(amount, of)
	return of > 0 and amount / of or 0
end

local function Dps(item)
	return item and item.stats.dps or 0
end

-- Everything that changes what a stat is worth, in one shape: the talents of a talent group at your ranks, and
-- what a build keeps up (a form or an armor: the latest of that family you know). All come from the client's
-- records (Data/Talents.lua, whose head says what each kind means); a record tagged with a family counts only
-- while it is kept. In percent:
--   stat, apOf, rapOf, spellOf, healOf, armorOf, expiry   by stat ({ int = 10 })
--   cost   by school ({ shadow = -50 })
--   armor, crit, critHeal, critEcho, offhand, apFlat, health, levelAp, manaAsSpell, casting, tap   one number each
--   blast (Arcane Blast known), names (what counted, for the report), kept (the spell kept up)
local function NewMods()
	return { stat = {}, apOf = {}, rapOf = {}, spellOf = {}, healOf = {}, armorOf = {}, expiry = {}, cost = {},
		armor = 0, crit = 0, critHeal = 0, critEcho = 0, offhand = 0, apFlat = 0, health = 0, levelAp = 0,
		manaAsSpell = 0, casting = 0, tap = 0, blast = false, names = {} }
end
local NO_MODS = NewMods()

-- `kept`: the family kept up; `form`: whether it is a form (a "*" record holds in any form).
local function AddRecord(t, record, rank, kept, form)
	local kind, stats, amounts, only = record[1], record[2], record[3], record[4]
	if only and not (kept and (only == kept or (only == "*" and form))) then return end
	local n = amounts[math.min(rank, #amounts)]
	if kind == "blast" then
		t.blast = true
	elseif stats and type(t[kind]) == "table" then
		for _, stat in ipairs(stats) do t[kind][stat] = (t[kind][stat] or 0) + n end
	elseif type(t[kind]) == "number" then
		t[kind] = t[kind] + n
	end
end

-- The latest of a family you know: its entry ({ spell, name, form id, records... }), or nil.
local function KeptKnown(family)
	for _, known in ipairs(ns.KEPT and ns.KEPT[family] or EMPTY) do
		if C_SpellBook.IsSpellKnown(known[1]) then return known end
	end
end

-- The form family you're in now ("bear" in Dire Bear Form), or nil.
local function FormNow()
	local id = GetShapeshiftFormID()
	if not id or issecretvalue(id) then return nil end
	for family, forms in pairs(ns.KEPT or EMPTY) do
		for _, known in ipairs(forms) do
			if known[3] ~= 0 and known[3] == id then return family end
		end
	end
end

-- `group`: a talent group, or nil for none. `kept`: a family in ns.KEPT, or nil. nil while the game hasn't the
-- tree yet.
local function Mods(group, kept)
	local key = tostring(group) .. "/" .. tostring(kept)
	if mods[key] then return mods[key] end
	local t = NewMods()
	local known = kept and KeptKnown(kept)
	local form = known ~= nil and known[3] ~= 0
	if group then
		local data = ns.TALENTS
		local config = data and C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group)
		local info = config and C_Traits.GetConfigInfo(config)
		if not info or not info.treeIDs then return nil end
		for _, tree in ipairs(info.treeIDs) do
			for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
				local at = C_Traits.GetNodeInfo(config, node)
				local entry = at and at.activeEntry
				local id, rank = entry and entry.entryID, entry and entry.rank
				local talent = Plain(id, rank) and rank > 0 and data[id]
				if talent then
					t.names[#t.names + 1] = ("%s %d"):format(talent[2], rank)
					for i = 3, #talent do AddRecord(t, talent[i], rank, known and kept, form) end
				end
			end
		end
		table.sort(t.names)
	end
	if known then
		t.kept = known[1]
		t.names[#t.names + 1] = known[2]
		for i = 4, #known do AddRecord(t, known[i], 1, kept, form) end
	end
	mods[key] = t
	return t
end

function ns.ForgetTalents()
	wipe(mods)
end

-- Your own stat weights are kept for each character, by what gear is weighed for: a build ("build:arms") or a role
-- ("role:tank"). ShyGearCharDB.scales[key][stat] = weight, in points of your best main stat. (`class` is kept in
-- the calls: a character's class never changes.)
local function WeightKey(focus, id)
	return (focus == "build" and "build:" or "role:") .. tostring(id or focus)
end

local function Scales(class, make)
	local db = ShyGearCharDB
	if not db then return nil end
	if not db.scales and make then db.scales = {} end
	return db.scales
end

-- Your weights for a key, or nil when you set none.
local function Yours(class, key)
	local mine = Scales(class)
	local scale = mine and mine[key]
	return scale and next(scale) ~= nil and scale or nil
end

-- What each axis counts for: the build's weights, survival by your lean, melee for those who stab.
local function Weigh(profile, stab)
	local weigh = {}
	for _, axis in ipairs(AXES) do weigh[axis] = profile[axis] end
	if weigh.tough then weigh.tough = weigh.tough * LEAN[T.db.lean] end
	if stab then weigh.damage = math.max(weigh.damage or 0, stab) end
	return weigh
end

-- Your talent group a target is: "spec:2", or the build one of them fits. nil: none of yours.
local function SpecOf(target)
	local specs = Shy.Build and Shy.Build.Specs and Shy.Build.Specs()
	if not specs or not target then return nil end
	local n = tonumber(type(target) == "string" and target:match("^spec:(%d)$") or nil)
	for _, spec in ipairs(specs) do
		if spec.group == n or (not n and spec.build and spec.build.id == target) then return spec end
	end
end
ns.SpecOf = SpecOf

-- What gear is weighed for: the weights, and the build's name when it is a build.
-- `target` (optional): a build id ("arms", "frost"), a talent group ("spec:2"), "followed" (Shy.Build.Followed),
-- or a role ("tank", "healer").
local function Profile(class, target)
	if target then
		if target == "followed" and Shy.Build and Shy.Build.Followed then
			local followed = Shy.Build.Followed()
			target = followed and followed.id or nil
		end
		if type(target) == "string" and target:match("^spec:") then
			local spec = SpecOf(target)
			target = spec and spec.build and spec.build.id or nil
		end
		if target and ns.BUILDS[class] and ns.BUILDS[class][target] then
			local found = Shy.Build and Shy.Build.Find and Shy.Build.Find(target)
			return ns.BUILDS[class][target], "build", found and found.name or target, target
		end
		if target and R[target] then return R[target], target, nil, target end
	end
	local focus = ns.Focus()
	if focus == "build" then
		local build = ns.Build()
		local own = build and ns.BUILDS[class] and ns.BUILDS[class][build.id]
		if own then return own, focus, build.name, build.id end
		focus = ns.Focuses()[1]
	end
	return R[focus], focus, nil, focus
end

-- The weapon skill stat of the weapon worn in a slot ("skill_swords"), or nil.
local SKILL_OF
local function SkillOf(slot)
	local link = GetInventoryItemLink("player", slot)
	if not link or not (Enum.ItemWeaponSubclass and Enum.ItemClass) then return nil end
	if not SKILL_OF then
		SKILL_OF = {}
		for _, entry in ipairs(ns.STATS) do
			for _, name in ipairs(entry.skill or EMPTY) do
				local sub = Enum.ItemWeaponSubclass[name]
				if sub then SKILL_OF[sub] = entry.key end
			end
		end
	end
	local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(link)
	if classID ~= Enum.ItemClass.Weapon or not subClassID then return nil end
	return SKILL_OF[subClassID]
end

-- Snapshot of the character; nil while any stat is secret (SecretWhenUnitStatsRestricted).
local function Build(target)
	local class = ns.Class()
	local level, health = UnitLevel("player"), UnitHealthMax("player")
	local _, armor = UnitArmor("player")
	local ap, apUp, apDown = UnitAttackPower("player")
	local rap, rapUp, rapDown = UnitRangedAttackPower("player")
	local _, str = UnitStat("player", LE_UNIT_STAT_STRENGTH)
	local _, agi = UnitStat("player", LE_UNIT_STAT_AGILITY)
	local _, int = UnitStat("player", LE_UNIT_STAT_INTELLECT)
	local _, spi = UnitStat("player", LE_UNIT_STAT_SPIRIT)
	local mana = UnitPowerMax("player", Enum.PowerType.Mana)
	if not Plain(class, level, health, armor, ap, apUp, apDown, rap, rapUp, rapDown, str, agi, int, spi, mana) then return end

	local _, sta = UnitStat("player", LE_UNIT_STAT_STAMINA)
	if not Plain(sta) then return end
	local statOf = { str = str, agi = agi, sta = sta, int = int, spi = spi }
	-- Attack power a point of each stat gives, melee and ranged, as the client works it out.
	local apPer, rapPer = {}, {}
	for _, stat in ipairs(STAT_KEYS) do
		apPer[stat] = Slope(GetAttackPowerForStat, STAT_ID[stat], statOf[stat])
		rapPer[stat] = Slope(GetRangedAttackPowerForStat, STAT_ID[stat], statOf[stat])
	end
	local apPerStr, apPerAgi, rapPerStr, rapPerAgi = apPer.str, apPer.agi, rapPer.str, rapPer.agi
	local critPerAgi = Slope(GetCritChanceFromStat, LE_UNIT_STAT_AGILITY, agi)
	local spellCritPerInt = Slope(GetSpellCritChanceFromStat, LE_UNIT_STAT_INTELLECT, int)
	local hpPerSta = UnitHPPerStamina("player")
	local crit, rangedCrit, spellCrit = GetCritChance(), GetRangedCritChance(), GetSpellCritChance()
	local hit, rangedHit, spellHit = GetHitModifier(), GetRangedHitModifier(), GetSpellHitModifier()
	local hitRating, rangedRating, spellRating = GetCombatRatingBonus(CR_HIT_MELEE), GetCombatRatingBonus(CR_HIT_RANGED), GetCombatRatingBonus(CR_HIT_SPELL)
	local haste, rangedHaste, spellHaste = GetMeleeHaste(), GetRangedHaste(), GetCombatRatingBonus(CR_HASTE_SPELL)
	local expertise = GetExpertise()
	local dodge, parry, block = GetDodgeChance(), GetParryChance(), GetBlockChance()
	local dodgeFromAgi = GetDodgeChanceFromAttribute()
	local power, healing = GetSpellBonusDamage(SCHOOL_INDEX.holy), GetSpellBonusHealing()   -- the build's school below
	local manaRegen = GetManaRegen()
	local hpRegen = GetHealthRegen()
	local manaFromSpi, hpFromSpi = GetManaRegenFromSpirit(), GetHealthRegenFromSpirit()
	if not Plain(apPerStr, apPerAgi, rapPerStr, rapPerAgi, critPerAgi, spellCritPerInt, hpPerSta, crit, rangedCrit,
		spellCrit, hit, rangedHit, spellHit, hitRating, rangedRating, spellRating, haste, rangedHaste, spellHaste,
		expertise, dodge, parry, block, dodgeFromAgi, power, healing, manaRegen, hpRegen, manaFromSpi, hpFromSpi) then
		return
	end

	local profile, focus, buildName, buildID = Profile(class, target)
	local main, off, ranged = ns.Worn(INVSLOT_MAINHAND), ns.Worn(INVSLOT_OFFHAND), ns.Worn(INVSLOT_RANGED)
	local stab = (profile.hand == "ranged" and STAB.ranged)
		or (not profile.hand and Dps(ranged) == 0 and C_SpellBook.IsSpellKnown(SHOOT) and STAB.caster) or nil
	local weighKey = WeightKey(focus, buildID)
	local weigh = Weigh(profile, stab)

	local own   -- heaviest armor the character can wear
	if profile.armored then
		for _, trained in ipairs(TRAINED) do
			if C_SpellBook.IsSpellKnown(trained[2]) then
				own = trained[1]
				break
			end
		end
	end

	local rate = {}
	for key, rating in pairs(RATINGS) do rate[key] = Rate(rating) end

	-- Talents and form (Mods): a stat worth more of itself, or of another. The talents are those of the group the
	-- build is yours in: the one you're in, or your other spec. A build in neither is weighed without talents.
	local played = ns.Build()
	local group
	if not target or (played and played.id == buildID) then
		group = C_SpecializationInfo.GetActiveSpecGroup()
	else
		local spec = SpecOf(buildID)
		group = spec and spec.group
	end
	local tal = Mods(group, profile.keeps) or Mods(nil, profile.keeps) or NO_MODS
	local times = {}
	for _, stat in ipairs(STAT_KEYS) do times[stat] = 1 + (tal.stat[stat] or 0) / 100 end
	-- The sheet shows the form you're in now (was). Weighed for a build's form, what that form adds is put in, and
	-- what the one you're in adds taken out.
	local now = FormNow()
	local was = now == profile.keeps and tal or Mods(group, now) or Mods(nil, now) or NO_MODS
	-- Attack power from a stat is the client's where it says so, else the talent's or form's.
	for _, stat in ipairs(STAT_KEYS) do
		apPer[stat] = math.max((apPer[stat] or 0) - (was.apOf[stat] or 0) / 100, (tal.apOf[stat] or 0) / 100)
		rapPer[stat] = math.max((rapPer[stat] or 0) - (was.rapOf[stat] or 0) / 100, (tal.rapOf[stat] or 0) / 100)
	end
	local rawHealth, rawArmor, rawAp, rawPower = health, armor, ap, power
	if was ~= tal then
		local function Moved(kind, stat)
			if stat then return ((tal[kind][stat] or 0) - (was[kind][stat] or 0)) / 100 end
			return tal[kind] - was[kind]
		end
		ap = ap + Moved("apFlat") + level * Moved("levelAp") / 100 + agi * Moved("apOf", "agi")
			+ str * Moved("stat", "str") * (apPer.str or 0)
		health = health + Moved("health") + sta * Moved("stat", "sta") * hpPerSta
		local fromAgi = agi * ARMOR_PER_AGILITY
		armor = (armor - fromAgi) * (1 + tal.armor / 100) / (1 + was.armor / 100) + fromAgi
	end

	-- Spell power in the build's main school; spells that cost less make mana worth less (Shadowform).
	local schools = profile.schools or CLASS_SCHOOLS[class] or EMPTY
	local mainSchool, most, cheaper = nil, 0, 1
	for school, share in pairs(schools) do
		if share > most then mainSchool, most = school, share end
		cheaper = cheaper + share * (tal.cost[school] or 0) / 100
	end
	local inSchool = mainSchool and SCHOOL_INDEX[mainSchool] and GetSpellBonusDamage(SCHOOL_INDEX[mainSchool])
	if inSchool and Plain(inSchool) then power = inSchool end
	cheaper = math.max(cheaper, 0.1)
	if weigh.mana then weigh.mana = weigh.mana * cheaper end
	if weigh.regen then weigh.regen = weigh.regen * cheaper end
	local mainAxis = (profile.hand == "melee" and "damage") or (profile.hand == "ranged" and "shoot")
		or ((profile.heal or 0) > (profile.spell or 0) and "heal") or "spell"

	-- Your own stat weights for this build, kept apart from the saved ones while the snapshot lasts.
	local scale
	for key, n in pairs(Yours(class, weighKey) or EMPTY) do
		if type(n) == "number" and ns.STAT_BY[key] then
			scale = scale or {}
			scale[key] = n
		end
	end
	if scale then weigh.own = 1 end

	return {
		scale = scale, group = group, mainSkill = SkillOf(INVSLOT_MAINHAND), rangedSkill = SkillOf(INVSLOT_RANGED),
		at = GetTime(), class = class, level = level, focus = focus, buildName = buildName, buildID = buildID,
		weigh = weigh, profile = profile, weighKey = weighKey, stab = stab, hand = profile.hand, shield = profile.shield, twin = profile.twin, armored = profile.armored,
		schools = schools, own = own,
		health = health, armor = armor, mana = mana, spirit = spi,
		ap = ap + apUp + apDown, rap = rap + rapUp + rapDown,
		apPer = apPer, rapPer = rapPer,
		apPerStr = apPer.str, apPerAgi = apPer.agi, rapPerStr = rapPer.str, rapPerAgi = rapPer.agi,
		critPerAgi = critPerAgi * 100, spellCritPerInt = spellCritPerInt * 100,   -- the client returns a fraction
		dodgePerAgi = Per(dodgeFromAgi * 100, agi),
		hpPerSta = hpPerSta,
		manaPerInt = mana > 0 and MANA_PER_INTELLECT or 0,
		crit = crit, rangedCrit = rangedCrit, spellCrit = spellCrit,
		hit = hit + hitRating, rangedHit = rangedHit + rangedRating, spellHit = spellHit + spellRating,
		haste = haste, rangedHaste = rangedHaste, spellHaste = spellHaste, expertise = expertise,
		dodge = dodge, parry = parry, block = block, canBlock = CAN_BLOCK[class] or false,
		power = power, healing = healing,
		manaRegen = manaRegen, hpRegen = hpRegen,
		manaPerSpi = Per(manaFromSpi, spi), hpPerSpi = Per(hpFromSpi, spi),
		rate = rate,
		talents = tal, times = times, mainAxis = mainAxis,
		-- (Talents raise what the off hand hits for: Dual Wield Specialization, Predator's Edge.)
		offHand = OFF_HAND * (1 + tal.offhand / 100),
		mainDps = Dps(main), offDps = Dps(off), rangedDps = Dps(ranged),
		twoHand = main ~= nil and main.equipLoc == "INVTYPE_2HWEAPON",
		dualWielding = main ~= nil and off ~= nil and Dps(off) > 0,
		dual = CanDualWield(),
		rawStr = str, rawAgi = agi, rawSta = sta, rawInt = int,
		rawHealth = rawHealth, rawArmor = rawArmor, rawAp = rawAp + apUp + apDown,
		rawPower = rawPower, rawSchool = mainSchool and SCHOOL_INDEX[mainSchool] or nil,
		rawSchoolPower = inSchool, rawForm = now,
		rawMain = GetInventoryItemLink("player", INVSLOT_MAINHAND),
		rawOff = GetInventoryItemLink("player", INVSLOT_OFFHAND),
		rawRanged = GetInventoryItemLink("player", INVSLOT_RANGED),
	}
end

-- Checks whether live character stats match a cached snapshot without allocating.
local function SnapUnchanged(snap)
	if ns.Class() ~= snap.class then return false end
	local level, health = UnitLevel("player"), UnitHealthMax("player")
	local _, armor = UnitArmor("player")
	local ap, apUp, apDown = UnitAttackPower("player")
	local rap, rapUp, rapDown = UnitRangedAttackPower("player")
	local _, str = UnitStat("player", LE_UNIT_STAT_STRENGTH)
	local _, agi = UnitStat("player", LE_UNIT_STAT_AGILITY)
	local _, sta = UnitStat("player", LE_UNIT_STAT_STAMINA)
	local _, int = UnitStat("player", LE_UNIT_STAT_INTELLECT)
	local _, spi = UnitStat("player", LE_UNIT_STAT_SPIRIT)
	local mana = UnitPowerMax("player", Enum.PowerType.Mana)
	if not Plain(level, health, armor, ap, apUp, apDown, rap, rapUp, rapDown, str, agi, sta, int, spi, mana) then
		return false
	end
	if level ~= snap.level or health ~= snap.rawHealth or armor ~= snap.rawArmor
		or (ap + apUp + apDown) ~= snap.rawAp or (rap + rapUp + rapDown) ~= snap.rap
		or str ~= snap.rawStr or agi ~= snap.rawAgi or sta ~= snap.rawSta
		or int ~= snap.rawInt or spi ~= snap.spirit or mana ~= snap.mana then
		return false
	end
	local crit, rangedCrit, spellCrit = GetCritChance(), GetRangedCritChance(), GetSpellCritChance()
	local hit, rangedHit, spellHit = GetHitModifier(), GetRangedHitModifier(), GetSpellHitModifier()
	local hitRating, rangedRating, spellRating = GetCombatRatingBonus(CR_HIT_MELEE), GetCombatRatingBonus(CR_HIT_RANGED), GetCombatRatingBonus(CR_HIT_SPELL)
	local haste, rangedHaste, spellHaste = GetMeleeHaste(), GetRangedHaste(), GetCombatRatingBonus(CR_HASTE_SPELL)
	local expertise = GetExpertise()
	local dodge, parry, block = GetDodgeChance(), GetParryChance(), GetBlockChance()
	local power, healing = GetSpellBonusDamage(SCHOOL_INDEX.holy), GetSpellBonusHealing()
	local manaRegen, hpRegen = GetManaRegen(), GetHealthRegen()
	if not Plain(crit, rangedCrit, spellCrit, hit, rangedHit, spellHit, hitRating, rangedRating, spellRating,
		haste, rangedHaste, spellHaste, expertise, dodge, parry, block, power, healing, manaRegen, hpRegen) then
		return false
	end
	if crit ~= snap.crit or rangedCrit ~= snap.rangedCrit or spellCrit ~= snap.spellCrit
		or (hit + hitRating) ~= snap.hit or (rangedHit + rangedRating) ~= snap.rangedHit
		or (spellHit + spellRating) ~= snap.spellHit
		or haste ~= snap.haste or rangedHaste ~= snap.rangedHaste or spellHaste ~= snap.spellHaste
		or expertise ~= snap.expertise or dodge ~= snap.dodge or parry ~= snap.parry or block ~= snap.block
		or power ~= snap.rawPower or healing ~= snap.healing
		or manaRegen ~= snap.manaRegen or hpRegen ~= snap.hpRegen
		or CanDualWield() ~= snap.dual or FormNow() ~= snap.rawForm
		or GetInventoryItemLink("player", INVSLOT_MAINHAND) ~= snap.rawMain
		or GetInventoryItemLink("player", INVSLOT_OFFHAND) ~= snap.rawOff
		or GetInventoryItemLink("player", INVSLOT_RANGED) ~= snap.rawRanged then
		return false
	end
	if snap.rawSchool then
		local sp = GetSpellBonusDamage(snap.rawSchool)
		if not Plain(sp) or sp ~= snap.rawSchoolPower then return false end
	end
	return true
end

local function Me(target)
	local now = GetTime()
	if me and now - me.at > STALE then
		if SnapUnchanged(me) then
			me.at = now
		else
			ns.Stale()
		end
	end
	if not target then
		if not me then me = Build() end
		return me
	end
	local snap = snapshots[target]
	if snap and now - snap.at > STALE then
		if SnapUnchanged(snap) then
			snap.at = now
		else
			snap = nil
			snapshots[target] = nil
			local store = targetVerdicts[target]
			if store then
				wipe(store)
				SCRATCH.targetCounts[target] = 0
			end
		end
	end
	if not snap then
		snap = Build(target)
		snapshots[target] = snap
	end
	return snap
end

-- Percent more that lands: misses (or dodges) at `now`, under `cap`, after `delta` more.
local function Lands(now, delta, cap)
	local before, after = math.max(0, cap - now), math.max(0, cap - now - delta)
	return (before - after) / (100 - before) * 100
end

-- Percent more from a crit chance `delta` higher than `now`, a crit adding `bonus` of a hit.
local function Crits(now, delta, bonus)
	return delta * bonus / (1 + now * bonus / 100)
end

-- Effective health: what it takes to bring you down against an attacker of your level.
local function Tough(health, armor, avoid)
	local through = 1 - C_PaperDollInfo.GetArmorEffectiveness(math.max(armor, 0), me.level)
	return health / math.max(through * (1 - math.min(avoid, 95) / 100), 0.05)
end

-- Hoisted stat-delta helpers used by Axes to avoid allocating closures per call.
local function StatVal(d, times, key)
	return (d[key] or 0) * (times[key] or 1)
end

local function SumOf(d, times, of)
	local n = 0
	for stat, pct in pairs(of) do n = n + (d[stat] or 0) * (times[stat] or 1) * pct / 100 end
	return n
end

local function SumEach(d, times, per)
	local n = 0
	for stat, each in pairs(per) do n = n + (d[stat] or 0) * (times[stat] or 1) * each end
	return n
end

-- Stat and weapon deltas as percent on each axis. Writes into `out` when provided.
local function Axes(d, out)
	-- A primary stat counts with what your talents add to it.
	local times, tal = me.times, me.talents
	-- Talents' extra crit damage counts on your main kind of damage: on melee abilities, not white swings; on every
	-- shot (Mortal Shots' spells include Auto Shot).
	-- A crit that echoes (Ignite's burn, Divine Aegis's shield) adds a share of the whole crit again.
	local more, echo = tal.crit / 100, tal.critEcho / 100
	local critMelee = 1 + (me.mainAxis == "damage" and more * ABILITY_SHARE or 0)
	local critRanged = 1 + (me.mainAxis == "shoot" and more or 0)
	local critSpell = CRIT_SPELL * (1 + (me.mainAxis == "spell" and more or 0))
	local critHeal = CRIT_SPELL * (1 + tal.critHeal / 100 + (me.mainAxis == "heal" and more or 0))
	if me.mainAxis == "spell" then critSpell = critSpell + (1 + critSpell) * echo end
	if me.mainAxis == "heal" then critHeal = critHeal + (1 + critHeal) * echo end
	local a = out or {}
	local magic, rate = ATTACK_POWER_MAGIC_NUMBER, me.rate
	-- Against one kind of creature: its share of your fights.
	local apVersus, spellVersus = 0, 0
	for key, n in pairs(d) do
		local entry = ns.STAT_BY[key]
		if entry and entry.versus == "ap" then apVersus = apVersus + n * VERSUS end
		if entry and entry.versus == "spell" then spellVersus = spellVersus + n * VERSUS end
	end
	-- Weapon skill with the weapon you hold: hit and crit with it.
	local meleeSkill = me.mainSkill and StatVal(d, times, me.mainSkill) * SKILL_EACH or 0
	local rangedSkill = me.rangedSkill and StatVal(d, times, me.rangedSkill) * SKILL_EACH or 0

	-- Melee: weapon damage and attack power, then crit, hit, expertise and haste.
	-- Attack power adds to each hand's hits, the off hand's at its share. Poisons are near flat damage: their
	-- share of a build's damage (from level 20, when they're learned) gains nothing from weapons or power.
	-- (A two-hander for two weapons loses the off hand's share; a second weapon gains it.)
	local hands = 1 + (me.dualWielding and me.offHand or 0)
	local handsThen = 1 + (me.offDps + StatVal(d, times, "offDps") > 0 and me.offHand or 0)
	local base = me.mainDps + me.offDps * me.offHand + me.ap / magic * hands
	local apMore = StatVal(d, times, "ap") + StatVal(d, times, "apMelee") + StatVal(d, times, "feral") + apVersus + SumEach(d, times, me.apPer)
	local gain = StatVal(d, times, "mainDps") + StatVal(d, times, "offDps") * me.offHand + ((me.ap + apMore) * handsThen - me.ap * hands) / magic
	local poisoned = me.level >= POISONS and me.profile.poison or 0
	a.damage = base > 0 and gain / base * 100 * (1 - poisoned) or 0
	a.damage = a.damage + Crits(me.crit, StatVal(d, times, "agi") * me.critPerAgi + StatVal(d, times, "crit") * rate.crit + StatVal(d, times, "critPct") + meleeSkill, critMelee)
		+ Lands(me.hit, StatVal(d, times, "hit") * rate.hit + StatVal(d, times, "hitPct") + meleeSkill, me.dualWielding and MISS_DUAL or MISS)
		+ Lands(me.expertise, StatVal(d, times, "expertise") * rate.expertise + StatVal(d, times, "expertisePct"), DODGED)
		+ (StatVal(d, times, "haste") * rate.haste + StatVal(d, times, "hastePct")) / (1 + me.haste / 100) * HASTED

	-- Ranged: the same for the ranged weapon; nothing without one.
	if me.rangedDps > 0 or StatVal(d, times, "rangedDps") > 0 then
		base = me.rangedDps + me.rap / magic
		gain = StatVal(d, times, "rangedDps") + (StatVal(d, times, "rap") + StatVal(d, times, "ap") + apVersus + SumEach(d, times, me.rapPer)) / magic
		a.shoot = gain / base * 100 + Crits(me.rangedCrit, StatVal(d, times, "agi") * me.critPerAgi + StatVal(d, times, "crit") * rate.critRanged
				+ StatVal(d, times, "critRanged") * rate.critRanged + StatVal(d, times, "critPct") + rangedSkill, critRanged)
			+ Lands(me.rangedHit, (StatVal(d, times, "hit") + StatVal(d, times, "hitRanged")) * rate.hitRanged + StatVal(d, times, "hitPct") + rangedSkill, MISS)
			+ (StatVal(d, times, "haste") * rate.hasteRanged + StatVal(d, times, "hastePct")) / (1 + me.rangedHaste / 100) * HASTED
	else
		a.shoot = 0
	end

	-- Spells: power against a spell's base amount, crit, hit and haste. Healing never misses.
	local spellCrit = StatVal(d, times, "int") * me.spellCritPerInt + (StatVal(d, times, "crit") + StatVal(d, times, "spellCrit")) * rate.spellCrit + StatVal(d, times, "critPct")
	local quicker = (StatVal(d, times, "haste") * rate.spellHaste + StatVal(d, times, "hastePct")) / (1 + me.spellHaste / 100)
	local schoolPower = 0
	local schoolStat = SCRATCH.SCHOOL_STAT
	for school, share in pairs(me.schools or EMPTY) do
		local key = schoolStat[school]
		if key then schoolPower = schoolPower + StatVal(d, times, key) * share end
	end
	local power = StatVal(d, times, "power") + StatVal(d, times, "spell") + schoolPower + spellVersus + StatVal(d, times, "heal") * HEAL_AS_SPELL + SumOf(d, times, tal.spellOf)
		+ (tal.blast and StatVal(d, times, "int") * BLAST or 0)
		+ (StatVal(d, times, "int") * me.manaPerInt + StatVal(d, times, "mana")) * tal.manaAsSpell / 100 * WRATHED
	a.spell = power / (SpellBase(me.level) + me.power) * 100
		+ Crits(me.spellCrit, spellCrit, critSpell) + Lands(me.spellHit, (StatVal(d, times, "hit") + StatVal(d, times, "spellHit")) * rate.spellHit + StatVal(d, times, "hitPct"), MISS_SPELL) + quicker
	a.heal = (StatVal(d, times, "power") + StatVal(d, times, "heal") + SumOf(d, times, tal.healOf) + SumOf(d, times, tal.expiry) * EXPIRED) / (me.level * 100 / HEAL_SHARE + me.healing) * 100
		+ Crits(me.spellCrit, spellCrit, critHeal) + quicker

	-- Survival: health, armor, and the hits that never land (dodge, parry, block, a defense point's share of each).
	local defense = StatVal(d, times, "defense") * rate.defense * DEFENSE_EACH
	local parry = me.parry > 0 and 1 or 0
	local blockNow = me.block
	local blockThen = me.block
	if d.shieldOff then blockThen = 0 elseif d.shieldOn and me.canBlock then blockThen = BLOCK_BASE end
	local blocks = blockThen > 0 and 1 or 0
	local avoid = me.dodge + me.parry + blockNow * BLOCKED
	local avoidThen = avoid + StatVal(d, times, "agi") * me.dodgePerAgi + StatVal(d, times, "dodge") * rate.dodge + StatVal(d, times, "dodgePct") + defense * (2 + parry)
		+ parry * (StatVal(d, times, "parry") * rate.parry + StatVal(d, times, "parryPct"))
		+ (blockThen - blockNow + blocks * (StatVal(d, times, "block") * rate.block + StatVal(d, times, "blockPct") + defense)) * BLOCKED
	local before = Tough(me.health, me.armor, avoid)
	local after = Tough(me.health + StatVal(d, times, "sta") * me.hpPerSta + StatVal(d, times, "health"),
		me.armor + StatVal(d, times, "armor") * (1 + tal.armor / 100) + StatVal(d, times, "agi") * ARMOR_PER_AGILITY + SumOf(d, times, tal.armorOf), avoidThen)
	a.tough = (after / before - 1) * 100

	a.mana = me.mana > 0 and (StatVal(d, times, "int") * me.manaPerInt + StatVal(d, times, "mana")) / me.mana * 100 or 0

	-- Regen: mana for those with mana (mana per 5 sec counts in full), health for the rest. Spirit counts in full
	-- for the build's resting share; while casting, only for what talents and armors keep going.
	-- Spirit Tap's extra spirit after a kill counts for the share of the time it is up.
	local spirit = StatVal(d, times, "spi") * (1 + tal.tap / 100 * TAPPED)
	if me.mana > 0 then
		local resting = me.profile.resting or 1
		local kept = resting + (1 - resting) * math.min(tal.casting, 100) / 100
		a.regen = (spirit * me.manaPerSpi * kept + StatVal(d, times, "mp5") / 5) / math.max(me.manaRegen, 0.5) * 100
	else
		a.regen = (spirit * me.hpPerSpi + StatVal(d, times, "hp5") / 5) / math.max(me.hpRegen, 0.5) * 100
	end

	local wand = StatVal(d, times, "rangedDps")
	if me.rangedDps > 0 then
		a.wand = math.max(-100, math.min(100, wand / me.rangedDps * 100))
	else
		a.wand = wand > 0 and 100 or 0
	end
	-- Wand skill: its hit and its crit.
	if me.rangedSkill == "skill_wands" then a.wand = a.wand + rangedSkill * 2 end
	a.own = 0
	return a
end

local function Score(axes)
	local score = 0
	for axis, w in pairs(me.weigh) do score = score + w * (axes[axis] or 0) end
	return score
end

-- Your stat weights are in points of your best main stat: what a point of it is worth to the build as worked out
-- (weighted percent), and which it is. Main stats weighed at nothing fall back on the best stat of all.
local UNIT_STATS = { "str", "agi", "sta", "int", "spi" }
local WORTH_STEP = 10    -- points weighed at once: one alone is lost in rounding for armor
local function Worked(key)
	local cache = me.worked
	if not cache then
		cache = {}
		me.worked = cache
	end
	local n = cache[key]
	if n == nil then
		local single = SCRATCH.single
		single[key] = WORTH_STEP
		local axes = Axes(single, SCRATCH.axes)
		single[key] = nil
		n = 0
		for axis, w in pairs(me.weigh) do
			if axis ~= "own" then n = n + w * (axes[axis] or 0) end
		end
		n = n / WORTH_STEP
		cache[key] = n
	end
	return n
end
local function Unit()
	if me.unit then return me.unit, me.unitKey end
	local best, most = nil, 0
	for _, key in ipairs(UNIT_STATS) do
		local n = Worked(key)
		if n > most then best, most = key, n end
	end
	if not best then
		for _, entry in ipairs(ns.STATS) do
			local n = Worked(entry.key)
			if n > most then best, most = entry.key, n end
		end
	end
	me.unit, me.unitKey = most > 0 and most or 1, best
	return me.unit, me.unitKey
end

-- A change as percent on each axis, your own weights in place of what the stats they're for were worked out to
-- be worth: those count on their own axis ("own"), at your weight in points of your best main stat.
local function Weighed(d, out)
	local scale = me.scale
	if not scale then return Axes(d, out) end
	local rest = SCRATCH.rest
	wipe(rest)
	local own = 0
	for key, n in pairs(d) do
		local w = type(n) == "number" and scale[key]
		if w then own = own + w * n else rest[key] = n end
	end
	local axes = Axes(rest, out)
	axes.own = own * Unit()
	return axes
end

-- Slots the item could go in, with the slots it would empty, written into SCRATCH.places to avoid allocating.
local function Places(item)
	local places, n = SCRATCH.places, 0
	local loc = item.equipLoc
	if loc == "INVTYPE_2HWEAPON" then
		-- A shield build keeps its shield; a dual-wield build keeps a one-hander in each hand.
		if not (me.shield or (me.twin and me.dual)) then
			n = 1
			places[1] = SCRATCH.twoHand
		end
		return places, n
	end
	local bySlot = SCRATCH.placeBySlot
	for _, slot in ipairs(item.slots) do
		if slot == INVSLOT_OFFHAND then
			-- Nothing beside a two-hander; an off-hand weapon needs dual wield, and a build that keeps a
			-- shield there never puts one in.
			local weapon = loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND"
			if not me.twoHand and (not weapon or (me.dual and not me.shield)) then
				n = n + 1
				places[n] = bySlot[slot]
			end
		else
			n = n + 1
			places[n] = bySlot[slot]
		end
	end
	return places, n
end

-- Stat deltas with the item in that place; nil while an equipped item isn't loaded.
local function Change(item, place)
	local d = {}
	for key, n in pairs(item.stats) do
		if key ~= "dps" then d[key] = n end
	end
	local hand = DPS_OF[place.slot]
	if hand then d[hand] = Dps(item) end

	local over, shield
	for _, slot in ipairs(place.off) do
		local link = GetInventoryItemLink("player", slot)
		if link then
			local worn = ns.Read(link)
			if not worn then return end
			over = over or worn
			shield = shield or worn.equipLoc == "INVTYPE_SHIELD"
			for key, n in pairs(worn.stats) do
				if key ~= "dps" then d[key] = (d[key] or 0) - n end
			end
			local wornHand = DPS_OF[slot]
			if wornHand then d[wornHand] = (d[wornHand] or 0) - Dps(worn) end
		end
	end
	-- Blocking goes and comes with a shield.
	local mine = item.equipLoc == "INVTYPE_SHIELD"
	if shield and not mine then d.shieldOff = true elseif mine and not shield then d.shieldOn = true end
	return d, over
end

-- Returns whether any weighted axis gains, and whether any loses.
local function Sided(axes)
	local gains, loses = false, false
	for axis, w in pairs(me.weigh) do
		if w > 0 then
			if axes[axis] > 0.005 then gains = true elseif axes[axis] < -0.005 then loses = true end
		end
	end
	return gains, loses
end

local function WithSnap(snap, fn, ...)
	local prev = me
	me = snap
	local a, b, c = fn(...)
	me = prev
	return a, b, c
end

local function EvalItem(item)
	local best
	if not item.usable then
		best = { kind = "cant", why = item.why }
	else
		local places, count = Places(item)
		for i = 1, count do
			local place = places[i]
			local d, over = Change(item, place)
			if not d then return false end
			local axes = Weighed(d)
			local score = Score(axes)
			if not best or score > best.score then
				if best then
					best.score, best.axes, best.d, best.over, best.slot = score, axes, d, over, place.slot
				else
					best = { score = score, axes = axes, d = d, over = over, slot = place.slot }
				end
			end
		end
		if not best then return nil end   -- no slot it can go in
		local over = best.over
		best.light = item.weight ~= nil and me.own ~= nil and item.weight < me.own or nil
		best.heavier = item.weight ~= nil and item.weight == me.own and over ~= nil and over.weight ~= nil
			and over.weight < item.weight or nil
		-- Lighter armor in place of heavier must clear more than a margin.
		local down = best.light and over ~= nil and over.weight ~= nil and over.weight > item.weight
		-- MARGIN applies to trades only: a pure gain or anything in an empty slot is an upgrade, a pure loss is
		-- worse. Your own armor over lighter is an upgrade whenever it gains something and costs nothing overall.
		local gains, loses = Sided(best.axes)
		if best.score >= (down and DOWN or MARGIN) or (not down and best.score > 0 and (not loses or not over))
			or (best.heavier and gains and best.score >= 0) then
			best.kind = "upgrade"
			if item.later and item.later > me.level then
				best.kind, best.later, best.soon = "later", item.later, item.later - me.level <= SOON
			end
		elseif best.score <= -MARGIN or (best.score < 0 and not gains) then
			best.kind = "worse"
		else
			best.kind = "same"
		end
		best.extra = item.extra or (over and over.extra) or nil
		best.keep = best.score * (best.light and best.score > 0 and STOPGAP or 1)
	end
	best.item, best.snap = item, me
	return best
end

-- origin: what to ask again with while the game still loads what it needs (a link, or an item key's table).
local function JudgeItem(item, cacheKey, target, origin)
	if not item or not item.slots then return end
	local snap = Me(target)
	-- (Your stats kept back: every verdict waits on them, not this item.)
	if not snap then return ns.Later(nil) end
	local store = verdicts
	if target then
		store = targetVerdicts[target]
		if not store then
			store = {}
			targetVerdicts[target] = store
			SCRATCH.targetCounts[target] = 0
		end
	end
	local known = cacheKey and store[cacheKey]
	if known then return known end

	local v = WithSnap(snap, EvalItem, item)
	if v == false then return ns.Later(origin) end
	if v and cacheKey then
		if target then
			local n = SCRATCH.targetCounts[target] or 0
			if n >= SCRATCH.MAX_VERDICTS then
				wipe(store)
				n = 0
			end
			store[cacheKey] = v
			SCRATCH.targetCounts[target] = n + 1
		else
			if SCRATCH.verdictCount >= SCRATCH.MAX_VERDICTS then
				wipe(store)
				SCRATCH.verdictCount = 0
			end
			store[cacheKey] = v
			SCRATCH.verdictCount = SCRATCH.verdictCount + 1
		end
	end
	return v
end

function ns.Judge(link, target)
	return JudgeItem(ns.Read(link), link, target, link)
end

function ns.JudgeKey(key, target)
	if type(key) ~= "table" or not key.itemID or issecretvalue(key.itemID) then return end
	local ilvl = (not issecretvalue(key.itemLevel) and key.itemLevel) or 0
	local suffix = (not issecretvalue(key.itemSuffix) and key.itemSuffix) or 0
	local tag = ns.KeyTag(key.itemID, ilvl, suffix)
	return JudgeItem(ns.ReadKey(key), tag, target, key)
end

local function AxisName(axis)
	if axis == "damage" then return me.hand == "melee" and "damage" or "melee damage" end
	if axis == "shoot" then return me.hand == "ranged" and "damage" or "ranged damage" end
	if axis == "regen" then return me.mana > 0 and "mana regen" or "health regen" end
	if axis == "spell" and not me.weigh.spell and me.weigh.heal then return "healing" end
	if axis == "own" then return "by your weights" end
	return AXIS_NAME[axis]
end

local function Percent(n)
	local text = math.abs(n) >= 10 and ("%+.0f"):format(n) or ("%+.1f"):format(n):gsub("%.0$", "")
	return text .. "%"
end

local function RankCmp(a, b)
	return a.weight > b.weight
end

-- The weighted axes of a change, largest weighted first, written into SCRATCH.rankList.
local function Ranked(axes)
	local list, pool, n = SCRATCH.rankList, SCRATCH.rankPool, 0
	for i = 1, #AXES + 1 do
		local axis = AXES[i] or "own"
		local w, val = me.weigh[axis], axes[axis] or 0
		if w and w * val ~= 0 then
			n = n + 1
			local slot = pool[n]
			slot.axis, slot.n, slot.weight = axis, val, math.abs(w * val)
			list[n] = slot
		end
	end
	for i = n + 1, #list do list[i] = nil end
	if n > 1 then table.sort(list, RankCmp) end
	return list, n
end

-- The whole of a verdict in one figure: what it comes to weighed for the build ("+6%", "-2.5%").
function ns.Overall(v)
	if not v or type(v.score) ~= "number" then return "" end
	local cached = v._overall
	if cached then return cached end
	cached = Percent(v.score)
	v._overall = cached
	return cached
end

local function WordsInner(v, loss)
	local parts, count = Ranked(v.axes)
	local words = SCRATCH.wordsBuf
	local shown = 0
	-- Up to three; the first is always shown, however small.
	for i = 1, math.min(3, count) do
		local p = parts[i]
		if i > 1 and p.weight < 0.25 then break end
		local s = Percent(p.n) .. " " .. AxisName(p.axis)
		if loss and p.n < 0 then
			s = ("|cff%02x%02x%02x%s|r"):format(math.floor(loss[1] * 255 + 0.5), math.floor(loss[2] * 255 + 0.5), math.floor(loss[3] * 255 + 0.5), s)
		end
		shown = shown + 1
		words[shown] = s
	end
	if shown == 0 then return "" end
	local out = table.concat(words, ", ", 1, shown)
	for i = 1, shown do words[i] = nil end
	return out
end

-- "+4.2% damage, -1% survival", largest weighted change first. loss: a color what it takes away is written in.
function ns.Words(v, loss)
	local snap = (v and v.snap) or Me()
	if not v or not v.axes or not snap then return "" end
	if not loss then
		if v._words ~= nil then return v._words end
		local out = WithSnap(snap, WordsInner, v, nil)
		v._words = out
		return out
	end
	if v._wordsLoss ~= nil and v._lossR == loss[1] and v._lossG == loss[2] and v._lossB == loss[3] then
		return v._wordsLoss
	end
	local out = WithSnap(snap, WordsInner, v, loss)
	v._wordsLoss, v._lossR, v._lossG, v._lossB = out, loss[1], loss[2], loss[3]
	return out
end

-- What each stat changed is worth to you, most first:
-- { { key, n, name, worth (weighted percent), says ("+1.4% damage", "very little", "no use to you") } }.
local SAME_AS = { mainDps = "dps", offDps = "dps", rangedDps = "dps" }
local function PartsCmp(a, b)
	if a.worth ~= b.worth then return a.worth > b.worth end
	return a.name < b.name
end
local function Parts(d)
	local list = {}
	local single, scratchAxes = SCRATCH.single, SCRATCH.axes
	for key, n in pairs(d) do
		if type(n) == "number" and n ~= 0 then
			single[key] = n
			local one = Weighed(single, scratchAxes)
			single[key] = nil
			local topAxis, topN, topW
			for i = 1, #AXES + 1 do
				local axis = AXES[i] or "own"
				local w, val = me.weigh[axis], one[axis] or 0
				if w and w * val ~= 0 then
					local aw = math.abs(w * val)
					if not topW or aw > topW then
						topAxis, topN, topW = axis, val, aw
					end
				end
			end
			list[#list + 1] = {
				key = key, n = n, name = ns.StatOf(SAME_AS[key] or key), worth = Score(one),
				says = not topAxis and "no use to you" or topW < 0.05 and "very little"
					or (Percent(topN) .. " " .. AxisName(topAxis)),
			}
		end
	end
	table.sort(list, PartsCmp)
	return list
end

function ns.Parts(v)
	local snap = (v and v.snap) or Me()
	if not v or not v.d or not snap then return nil end
	return WithSnap(snap, Parts, v.d)
end

-- What each stat is worth putting `link` on in place of the worn items `worn` (links), or nil.
function ns.Trade(link, worn)
	local item = ns.Read(link)
	if not item or not item.slots or not item.usable or not Me() then return nil end
	local off, used = {}, {}
	for _, wornLink in ipairs(worn) do
		for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
			if not used[slot] and GetInventoryItemLink("player", slot) == wornLink then
				used[slot], off[#off + 1] = true, slot
				break
			end
		end
	end
	if #off == 0 then return nil end
	local d = Change(item, { slot = off[1], off = off })
	return d and Parts(d)
end

-- Whether `link` is weighed in place of the worn item `wornLink`: false when your build would never put
-- it there (a one-hander against a tank's shield), nil when that can't be said.
function ns.Weighs(link, wornLink)
	local item = ns.Read(link)
	if not item or not item.slots or not Me() then return nil end
	local places, count = Places(item)
	for i = 1, count do
		for _, slot in ipairs(places[i].off) do
			if GetInventoryItemLink("player", slot) == wornLink then return true end
		end
	end
	return false
end

-- For light armor: its type and the character's own type, localized.
function ns.Stopgap(v)
	if not v or not v.light or not me then return end
	return v.item.kind, ns.ArmorName(me.own)
end

-- The talent build gear is weighed for, as the player knows it ("Arms"), or nil.
function ns.ForName(target)
	local m = Me(target)
	return m and m.buildName or nil
end

-- What gear is weighed for, as a tooltip's row says it: its name ("Arms", or a role's "Tanking") and its talent
-- tree's icon (nil for a role). Kept on the snapshot.
function ns.WeighedFor(target)
	local m = Me(target)
	if not m then return nil end
	if m.icon == nil then
		local build = m.buildID and Shy.Build and Shy.Build.Find and Shy.Build.Find(m.buildID)
		m.icon = build and Shy.Build.Icon and Shy.Build.Icon(build) or false
	end
	return m.buildName or ns.FOCUS_NAME[m.focus], m.icon or nil
end

-- Summary of what a build/focus gears for, for other addons (ShyAuction's Upgrades finder).
function ns.TargetInfo(target)
	local m = Me(target)
	if not m then
		local class = ns.Class()
		local profile, focus, buildName, buildID = Profile(class, target)
		return { class = class, level = UnitLevel("player") or 1, focus = focus, id = buildID,
			name = buildName or ns.FOCUS_NAME[focus], hand = profile.hand, shield = profile.shield, twin = profile.twin,
			armored = profile.armored, lean = T.db.lean }
	end
	-- weights: how many stat weights are yours; spec: the talent group it is yours in (dual spec), or nil.
	local spec = m.buildID and SpecOf(m.buildID)
	local weights = 0
	for _ in pairs(m.scale or EMPTY) do weights = weights + 1 end
	return { class = m.class, level = m.level, focus = m.focus, id = m.buildID,
		name = m.buildName or ns.FOCUS_NAME[m.focus], hand = m.hand, shield = m.shield, twin = m.twin,
		armored = m.armored, own = m.own, armorName = m.own and ns.ArmorName(m.own) or nil,
		dual = m.dual, canBlock = m.canBlock, lean = T.db.lean, weights = weights, spec = spec and spec.group or nil }
end

-- Paperdoll slots in natural gearing order, and the Auction House filters that fill each for the target build.
local GEAR_SLOTS = {
	{ key = "main", slot = INVSLOT_MAINHAND, global = "MAINHANDSLOT", fallback = "Main Hand" },
	{ key = "off", slot = INVSLOT_OFFHAND, global = "SECONDARYHANDSLOT", fallback = "Off Hand" },
	{ key = "ranged", slot = INVSLOT_RANGED, global = "RANGEDSLOT", fallback = "Ranged" },
	{ key = "head", slot = INVSLOT_HEAD, global = "HEADSLOT", fallback = "Head", inv = "IndexHeadType" },
	{ key = "neck", slot = INVSLOT_NECK, global = "NECKSLOT", fallback = "Neck", inv = "IndexNeckType", generic = true },
	{ key = "shoulder", slot = INVSLOT_SHOULDER, global = "SHOULDERSLOT", fallback = "Shoulders", inv = "IndexShoulderType" },
	{ key = "back", slot = INVSLOT_BACK, global = "BACKSLOT", fallback = "Back", inv = "IndexCloakType", cloth = true },
	{ key = "chest", slot = INVSLOT_CHEST, global = "CHESTSLOT", fallback = "Chest", inv = "IndexChestType", robe = true },
	{ key = "wrist", slot = INVSLOT_WRIST, global = "WRISTSLOT", fallback = "Wrist", inv = "IndexWristType" },
	{ key = "hands", slot = INVSLOT_HAND, global = "HANDSSLOT", fallback = "Hands", inv = "IndexHandType" },
	{ key = "waist", slot = INVSLOT_WAIST, global = "WAISTSLOT", fallback = "Waist", inv = "IndexWaistType" },
	{ key = "legs", slot = INVSLOT_LEGS, global = "LEGSSLOT", fallback = "Legs", inv = "IndexLegsType" },
	{ key = "feet", slot = INVSLOT_FEET, global = "FEETSLOT", fallback = "Feet", inv = "IndexFeetType" },
	{ key = "finger", slot = INVSLOT_FINGER1, slot2 = INVSLOT_FINGER2, global = "FINGER0SLOT", fallback = "Finger", inv = "IndexFingerType", generic = true },
	{ key = "trinket", slot = INVSLOT_TRINKET1, slot2 = INVSLOT_TRINKET2, global = "TRINKET0SLOT", fallback = "Trinket", inv = "IndexTrinketType", generic = true },
}

function ns.SlotSummary(target)
	local info = ns.TargetInfo(target)
	local level = info.level or 1
	local main = ns.Worn(INVSLOT_MAINHAND)
	local twoHand = main and main.equipLoc == "INVTYPE_2HWEAPON" and not info.shield
	local out = {}
	for _, def in ipairs(GEAR_SLOTS) do
		local skip = def.key == "off" and twoHand and not info.shield and not info.dual and info.hand ~= nil
		if not skip then
			local w1 = ns.Worn(def.slot)
			local w2 = def.slot2 and ns.Worn(def.slot2) or nil
			-- For two-slot rings/trinkets, report the weaker worn piece (or nil if either is empty).
			local worn = w1
			local empty = w1 == nil or (def.slot2 ~= nil and w2 == nil)
			if w1 and w2 and (w2.ilvl or 0) < (w1.ilvl or 0) then worn = w2 end
			local emptyTex = GetInventorySlotInfo and select(2, GetInventorySlotInfo(def.global)) or nil
			local itemLevel = worn and (worn.ilvl or worn.reqLevel) or 0
			local lag = empty and (level + 20) or math.max(0, level - itemLevel)
			out[#out + 1] = {
				key = def.key, slot = def.slot, name = _G[def.global] or def.fallback,
				worn = worn, empty = empty, emptyIcon = emptyTex, ilvl = itemLevel, lag = lag,
			}
		end
	end
	return out
end

function ns.SlotFilters(slotKey, target)
	local IC, AS, WS, IT = Enum.ItemClass, Enum.ItemArmorSubclass, Enum.ItemWeaponSubclass, Enum.InventoryType
	if not (IC and AS) then return {} end
	local info = ns.TargetInfo(target)
	if not slotKey or slotKey == "all" then
		return { { classID = IC.Weapon }, { classID = IC.Armor } }
	elseif slotKey == "weapons" then
		local list = { { classID = IC.Weapon } }
		if info.shield and AS.Shield then list[#list + 1] = { classID = IC.Armor, subClassID = AS.Shield } end
		return list
	elseif slotKey == "armor" then
		return { { classID = IC.Armor } }
	elseif slotKey == "main" then
		if (info.shield or (info.twin and info.dual)) and WS then
			local list = {}
			for _, sub in ipairs({ WS.Axe1H, WS.Mace1H, WS.Sword1H, WS.Dagger, WS.Unarmed }) do
				if sub then list[#list + 1] = { classID = IC.Weapon, subClassID = sub } end
			end
			if #list > 0 then return list end
		end
		return { { classID = IC.Weapon } }
	elseif slotKey == "off" then
		local list = {}
		if (info.shield or info.canBlock) and AS.Shield then
			list[#list + 1] = { classID = IC.Armor, subClassID = AS.Shield }
		end
		if not info.shield and IT and IT.IndexHoldableType then
			list[#list + 1] = { classID = IC.Armor, subClassID = AS.Generic, inventoryType = IT.IndexHoldableType }
		end
		if info.dual and not info.shield and WS then
			for _, sub in ipairs({ WS.Axe1H, WS.Mace1H, WS.Sword1H, WS.Dagger, WS.Unarmed }) do
				if sub then list[#list + 1] = { classID = IC.Weapon, subClassID = sub } end
			end
		end
		return #list > 0 and list or { { classID = IC.Armor } }
	elseif slotKey == "ranged" then
		local list = {}
		local class = info.class
		if WS then
			if class == "MAGE" or class == "PRIEST" or class == "WARLOCK" then
				if WS.Wand then list[#list + 1] = { classID = IC.Weapon, subClassID = WS.Wand } end
			elseif class == "HUNTER" or class == "WARRIOR" or class == "ROGUE" then
				for _, sub in ipairs({ WS.Bows, WS.Crossbow, WS.Guns, WS.Thrown }) do
					if sub then list[#list + 1] = { classID = IC.Weapon, subClassID = sub } end
				end
			end
		end
		if class == "PALADIN" and AS.Libram then list[#list + 1] = { classID = IC.Armor, subClassID = AS.Libram }
		elseif class == "SHAMAN" and AS.Totem then list[#list + 1] = { classID = IC.Armor, subClassID = AS.Totem }
		elseif class == "DRUID" and AS.Idol then list[#list + 1] = { classID = IC.Armor, subClassID = AS.Idol } end
		return #list > 0 and list or { { classID = IC.Weapon } }
	end
	for _, def in ipairs(GEAR_SLOTS) do
		if def.key == slotKey and def.inv and IT and IT[def.inv] then
			local inv = IT[def.inv]
			if def.generic then
				return { { classID = IC.Armor, subClassID = AS.Generic, inventoryType = inv } }
			elseif def.cloth then
				return { { classID = IC.Armor, subClassID = AS.Cloth, inventoryType = inv } }
			end
			-- Body armor: the character's heaviest trained armor (and one step lighter while leveling), or all up to trained for casters.
			local subs = { AS.Cloth, AS.Leather, AS.Mail, AS.Plate }
			local list = {}
			local top = info.own or 4
			local low = (info.armored and info.own and info.own > 1 and (info.level or 60) >= 40) and info.own or 1
			for w = low, top do
				if subs[w] then
					list[#list + 1] = { classID = IC.Armor, subClassID = subs[w], inventoryType = inv }
					if def.robe and IT.IndexRobeType then
						list[#list + 1] = { classID = IC.Armor, subClassID = subs[w], inventoryType = IT.IndexRobeType }
					end
				end
			end
			return #list > 0 and list or { { classID = IC.Armor, inventoryType = inv } }
		end
	end
	return { { classID = IC.Armor }, { classID = IC.Weapon } }
end

-- What one point of each stat gives, a line each.
function ns.Rates()
	local m = Me()
	if not m then return end
	local ranged = m.hand == "ranged"
	local perStr, perAgi = ranged and m.rapPerStr or m.apPerStr, ranged and m.rapPerAgi or m.apPerAgi
	local power = ranged and "ranged attack power" or "attack power"
	local function Plainly(n) return (("%.2f"):format(n):gsub("%.?0+$", "")) end
	local lines = {}
	if perStr > 0 then lines[#lines + 1] = ("1 Strength: %s %s"):format(Plainly(perStr), power) end
	local agility = {}
	if perAgi > 0 then agility[#agility + 1] = ("%s %s"):format(Plainly(perAgi), power) end
	if m.critPerAgi > 0 then agility[#agility + 1] = ("%.2f%% crit"):format(m.critPerAgi) end
	agility[#agility + 1] = ARMOR_PER_AGILITY .. " armor"
	lines[#lines + 1] = "1 Agility: " .. table.concat(agility, ", ")
	lines[#lines + 1] = ("1 Stamina: %d health"):format(m.hpPerSta)
	if m.mana > 0 then
		lines[#lines + 1] = ("1 Intellect: %d mana, %.2f%% spell crit"):format(m.manaPerInt, m.spellCritPerInt)
		lines[#lines + 1] = ("1 Spirit: %s mana every 5 sec out of combat"):format(Plainly(m.manaPerSpi * 5))
	elseif m.hpPerSpi > 0 then
		lines[#lines + 1] = ("1 Spirit: %s health every 5 sec out of combat"):format(Plainly(m.hpPerSpi * 5))
	end
	if m.rate.crit > 0 then lines[#lines + 1] = ("10 Crit: %s%% crit"):format(Plainly(m.rate.crit * 10)) end
	lines[#lines + 1] = ("%s %s: 1 damage per second"):format(Plainly(ATTACK_POWER_MAGIC_NUMBER), power)
	return lines
end

-- A build's stat weights, to show and change (Weights.lua), nil while your stats are hidden:
--   { target, name, class, unitKey, unitName, own (how many are yours), group (your talent group it is, or nil),
--     rows = { { key, group, name, auto (what it was worked out to be worth, in points of your best main stat),
--                own (yours, or nil), weight (yours, else auto), counted (worked out from your character), cap,
--                top, step } } }
-- cap = { now, most }: hit and expertise you have, and where more stops counting.
local function Capped(m, key)
	local axis = m.mainAxis
	-- (Said once a kind: under its first row, not again under its percent's.)
	if key == "expertise" then
		return axis == "damage" and { now = m.expertise, most = DODGED } or nil
	end
	if key == "hitRanged" then return { now = m.rangedHit, most = MISS } end
	if key == "spellHit" then return axis == "spell" and { now = m.spellHit, most = MISS_SPELL } or nil end
	if key ~= "hit" then return nil end
	if axis == "damage" then return { now = m.hit, most = m.dualWielding and MISS_DUAL or MISS } end
	if axis == "shoot" then return { now = m.rangedHit, most = MISS } end
	if axis == "spell" then return { now = m.spellHit, most = MISS_SPELL } end
end

local function BuildScale(m, target, mattersOnly)
	local unit, unitKey = Unit()
	local rows, own = {}, 0
	if m.scale then
		for key in pairs(m.scale) do
			if key ~= "feral" or (m.talents.kept and m.profile.hand) then own = own + 1 end
		end
	end
	local apart = SCRATCH.APART
	for _, entry in ipairs(ns.STATS) do
		if (not mattersOnly or (not apart[entry.group] and entry.counted))
			and (entry.key ~= "feral" or (m.talents.kept and m.profile.hand)) then
			local auto = Worked(entry.key) / unit
			local mine = m.scale and m.scale[entry.key]
			rows[#rows + 1] = { key = entry.key, group = entry.group, name = ns.StatOf(entry.key), auto = auto,
				own = mine, weight = mine or auto, counted = entry.counted, cap = Capped(m, entry.key),
				top = entry.top, step = entry.step }
		end
	end
	local spec = m.buildID and SpecOf(m.buildID)
	return { target = target, name = m.buildName or ns.FOCUS_NAME[m.focus], class = m.class, unitKey = unitKey,
		unitName = unitKey and ns.StatOf(unitKey), own = own, rows = rows, group = spec and spec.group or nil }
end

function ns.Scale(target, mattersOnly)
	local m = Me(target)
	if not m then return nil end
	local slot = mattersOnly and "mattersScale" or "fullScale"
	local cached = m[slot]
	if cached then return cached end
	local result = WithSnap(m, BuildScale, m, target, mattersOnly)
	m[slot] = result
	return result
end

-- Your weights for some stats of a build, at once: { key = n, or false for back to what it is worked out to be }.
function ns.SetScales(target, weights)
	local m = Me(target)
	if not m then return end
	local keep = false
	for key, n in pairs(weights) do
		if n and ns.STAT_BY[key] then keep = true end
	end
	local mine = Scales(m.class, keep)
	if not mine then return end
	for key, n in pairs(weights) do
		if ns.STAT_BY[key] then
			local scale = mine[m.weighKey]
			if n then
				scale = scale or {}
				mine[m.weighKey] = scale
				scale[key] = n
			elseif scale then
				scale[key] = nil
				if next(scale) == nil then mine[m.weighKey] = nil end
			end
		end
	end
	ns.Refresh()
end

-- Your weight for one stat of a build (nil: back to what it is worked out to be).
function ns.SetScale(target, key, n)
	ns.SetScales(target, { [key] = n or false })
end

-- Every weight of a build back to what it is worked out to be.
function ns.ResetScale(target)
	local m = Me(target)
	local mine = m and Scales(m.class)
	if not mine or not mine[m.weighKey] then return end
	mine[m.weighKey] = nil
	ns.Refresh()
end

-- How many weights of a build are yours (no target: what gear is weighed for now).
function ns.OwnScale(target)
	local m = Me(target)
	local n = 0
	for _ in pairs(m and Yours(m.class, m.weighKey) or EMPTY) do n = n + 1 end
	return n
end

-- What can be weighed, for a picker: { { target, name, kind ("build" or "role"), now (what gear is weighed for
-- now), spec (your talent group it is), own (how many weights are yours) } }. Builds first, then roles.
function ns.ScaleTargets()
	local class = ns.Class()
	local known = ns.BUILDS and ns.BUILDS[class] or EMPTY
	local m = Me()
	local specs = Shy.Build and Shy.Build.Specs and Shy.Build.Specs() or EMPTY
	local out = {}
	local function Count(key)
		local n = 0
		for _ in pairs(Yours(class, key) or EMPTY) do n = n + 1 end
		return n
	end
	for _, one in ipairs(Shy.Build and Shy.Build.Builds and Shy.Build.Builds() or EMPTY) do
		local build = one.build
		if known[build.id] then
			local spec
			for _, s in ipairs(specs) do
				if s.build and s.build.id == build.id then spec = spec or s.group end
			end
			out[#out + 1] = { target = build.id, name = build.name, kind = "build", spec = spec,
				now = m ~= nil and m.buildID == build.id, own = Count(WeightKey("build", build.id)) }
		end
	end
	for _, focus in ipairs(ns.Focuses()) do
		if focus ~= "build" and R[focus] then
			out[#out + 1] = { target = focus, name = ns.FOCUS_NAME[focus] or focus, kind = "role",
				now = m ~= nil and m.focus == focus, own = Count(WeightKey(focus)) }
		end
	end
	return out
end

-- Your other talent group's build (dual spec), when gear is weighed for another: { target ("spec:2"), name, group }.
-- Asked once a bag slot: kept until the stamp moves (talents, a spec swap and settings all move it).
local other = { stamp = -1 }
function ns.OtherSpec()
	local stamp = T:Stamp()
	if other.stamp == stamp then return other.spec end
	local specs = Shy.Build and Shy.Build.Specs and Shy.Build.Specs()
	local m = Me()
	local known = ns.BUILDS and ns.BUILDS[ns.Class()] or EMPTY
	local found
	for _, spec in ipairs(specs or EMPTY) do
		if not spec.active and spec.build and known[spec.build.id] and not (m and m.buildID == spec.build.id) then
			found = { target = "spec:" .. spec.group, name = spec.build.name, group = spec.group,
				icon = Shy.Build.Icon and Shy.Build.Icon(spec.build) or nil }
			break
		end
	end
	-- (Not kept while your talents or stats are still being read: asked again then.)
	if specs and m then other.stamp, other.spec = stamp, found end
	return found
end

-- Whether any build or role of your class has weights of yours.
function ns.OwnScales()
	local mine = Scales(ns.Class())
	return mine ~= nil and next(mine) ~= nil
end

function ns.Stale()
	me = nil
	wipe(snapshots)
	wipe(verdicts)
	wipe(targetVerdicts)
	SCRATCH.verdictCount = 0
	wipe(SCRATCH.targetCounts)
end

if Shy.Memory and Shy.Memory.Cache then
	Shy.Memory.Cache("verdicts", function()
		wipe(verdicts)
		wipe(targetVerdicts)
		SCRATCH.verdictCount = 0
		wipe(SCRATCH.targetCounts)
	end, function()
		local n = SCRATCH.verdictCount
		for _, c in pairs(SCRATCH.targetCounts) do n = n + c end
		return n
	end)
end

-- Every input to a verdict as text, for /shy gear report.
function ns.Report()
	local m = Me()
	if not m then return "Your stats are hidden right now (some fights do this). Try again out of combat." end
	local lines = {
		("%s, level %d, gearing for: %s (%s)"):format(m.class, m.level, m.buildName or ns.FOCUS_NAME[m.focus], T.db.lean),
		("Attack power %d (ranged %d), health %d, armor %d, mana %d, spirit %d"):format(m.ap, m.rap, m.health, m.armor, m.mana, m.spirit),
		("Weapons: main %.1f dps, off %.1f, ranged %.1f%s%s"):format(m.mainDps, m.offDps, m.rangedDps, m.twoHand and ", two-handed" or "", m.dual and ", can dual wield" or ""),
		("Crit %.2f%% (ranged %.2f%%, spells %.2f%%), hit %.2f%% (ranged %.2f%%, spells %.2f%%), expertise %.2f%%"):format(m.crit, m.rangedCrit, m.spellCrit, m.hit, m.rangedHit, m.spellHit, m.expertise),
		("Dodge %.2f%%, parry %.2f%%, block %.2f%%; spell power %d, healing %d"):format(m.dodge, m.parry, m.block, m.power, m.healing),
		("Regen out of combat: %.1f mana, %.1f health a second"):format(m.manaRegen, m.hpRegen),
		("One strength: %.2f attack power (%.2f ranged)"):format(m.apPerStr, m.rapPerStr),
		("One agility: %.2f attack power (%.2f ranged), %.3f%% crit, %.3f%% dodge, %d armor"):format(m.apPerAgi, m.rapPerAgi, m.critPerAgi, m.dodgePerAgi, ARMOR_PER_AGILITY),
		("One stamina: %.1f health. One intellect: %d mana, %.3f%% spell crit"):format(m.hpPerSta, m.manaPerInt, m.spellCritPerInt),
		("One spirit: %.3f mana, %.3f health a second"):format(m.manaPerSpi, m.hpPerSpi),
		("One rating: %.3f%% hit, %.3f%% crit, %.3f%% haste, %.3f%% expertise, %.3f defense"):format(m.rate.hit, m.rate.crit, m.rate.haste, m.rate.expertise, m.rate.defense),
		("%s attack power: 1 damage per second. Armor stops %.1f%% from level %d"):format(tostring(ATTACK_POWER_MAGIC_NUMBER), C_PaperDollInfo.GetArmorEffectiveness(math.max(m.armor, 0), m.level) * 100, m.level),
		m.own and ("Your armor: %s. Lighter armor is a stopgap: between upgrades it counts for %d%%"):format(tostring(ns.ArmorName(m.own)), STOPGAP * 100)
			or m.hand and "Your armor: no armor training found, so every type counts the same"
			or "Your armor: every type counts the same (caster stats are on cloth)",
		"Talents and form that change what a stat is worth: " .. (#m.talents.names > 0 and table.concat(m.talents.names, ", ") or "none"),
		"",
		"Weights (per percent):",
	}
	WithSnap(m, function()
		for _, axis in ipairs(AXES) do
			if m.weigh[axis] then lines[#lines + 1] = ("  %s %.2f"):format(AxisName(axis), m.weigh[axis]) end
		end
	end)
	local keys = {}
	for key in pairs(m.scale or EMPTY) do keys[#keys + 1] = key end
	table.sort(keys)
	if #keys > 0 then
		lines[#lines + 1] = "Your own stat weights (points of your best main stat):"
		for _, key in ipairs(keys) do lines[#lines + 1] = ("  %s %.2f"):format(ns.StatOf(key), m.scale[key]) end
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Equipped, as read:"
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		local link = GetInventoryItemLink("player", slot)
		if link then
			local item = ns.Read(link)
			local stats = {}
			if item then
				for key, n in pairs(item.stats) do stats[#stats + 1] = key .. " " .. n end
				table.sort(stats)
				if item.extra then stats[#stats + 1] = "(an effect, not weighed)" end
				if item.unread then
					local names = {}
					for i, key in ipairs(item.unread) do names[i] = ns.StatName(key) end
					stats[#stats + 1] = "(not counted: " .. table.concat(names, ", ") .. ")"
				end
			end
			lines[#lines + 1] = ("  %d %s: %s"):format(slot, item and item.name or "?", item and table.concat(stats, ", ") or "not read yet")
		end
	end
	return table.concat(lines, "\n")
end
