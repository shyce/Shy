-- Scores a gear change as percent on each thing a way of playing cares about (axes), weighed for the
-- character's talent build. Stat conversions are asked of the client as the character sheet does: strength
-- and agility to attack power and crit, ratings to percent at the character's level, intellect to mana and
-- spell crit, spirit to regen, armor to damage taken. Hand-set numbers are marked.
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
--   cat      a point of agility is attack power in cat form, whatever form it is weighed in
--   armor    multiplier on armor from items (bear form)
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
		protsolo = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.9, shoot = 0.05, regen = 0.06 },
		arms     = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.08 },
		fury     = { hand = "melee", armored = true, twin = true, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.07 },
		prot     = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.45, shoot = 0.05, regen = 0.03 },
		armspvp  = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.75, regen = 0.02 },
	},
	ROGUE = {
		combat        = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.06 },
		assassination = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.06 },
		subtlety      = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.3, regen = 0.06 },
		subpvp        = { hand = "melee", armored = true, damage = 1, shoot = 0.05, tough = 0.7, regen = 0.03 },
	},
	HUNTER = {
		bm       = { hand = "ranged", armored = true, shoot = 1, tough = 0.25, mana = 0.2, regen = 0.2 },
		mm       = { hand = "ranged", armored = true, shoot = 1, tough = 0.25, mana = 0.25, regen = 0.2 },
		survival = { hand = "melee", armored = true, damage = 1, tough = 0.35, mana = 0.2, regen = 0.2 },
		lonewolf = { hand = "ranged", armored = true, shoot = 1, tough = 0.25, mana = 0.3, regen = 0.15 },
		bmpvp    = { hand = "ranged", armored = true, shoot = 1, tough = 0.7, mana = 0.25, regen = 0.1 },
	},
	PALADIN = {
		-- Ret's seals, judgements and Holy Strike gain 0.29 to 0.43 of your spell damage a hit, so it counts for ret.
		ret     = { hand = "melee", armored = true, damage = 1, spell = 0.4, heal = 0.1, tough = 0.3, mana = 0.15, regen = 0.1, schools = { holy = 1 } },
		holy    = { heal = 1, damage = 0.2, spell = 0.05, tough = 0.3, mana = 0.7, regen = 0.35, schools = { holy = 1 } },
		prot    = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.5, spell = 0.2, heal = 0.05, mana = 0.3, regen = 0.1, schools = { holy = 1 } },
		holypvp = { heal = 1, damage = 0.25, spell = 0.15, tough = 0.9, mana = 0.5, regen = 0.15, schools = { holy = 1 } },
	},
	SHAMAN = {
		enh   = { hand = "melee", armored = true, damage = 1, spell = 0.15, heal = 0.1, tough = 0.3, mana = 0.25, regen = 0.15, schools = { nature = 0.5, fire = 0.3, frost = 0.2 } },
		ele   = { spell = 1, damage = 0.05, heal = 0.1, tough = 0.4, mana = 0.55, regen = 0.4, schools = { nature = 0.85, fire = 0.15 } },
		resto = { heal = 1, spell = 0.25, damage = 0.1, tough = 0.3, mana = 0.6, regen = 0.4, schools = { nature = 1 } },
		tank  = { hand = "melee", armored = true, shield = true, tough = 1, damage = 0.55, spell = 0.1, heal = 0.05, mana = 0.2, regen = 0.1, schools = { nature = 0.6, fire = 0.2, frost = 0.2 } },
		pvp   = { hand = "melee", armored = true, damage = 1, spell = 0.2, heal = 0.1, tough = 0.7, mana = 0.2, regen = 0.05, schools = { nature = 0.5, frost = 0.3, fire = 0.2 } },
	},
	DRUID = {
		cat      = { hand = "melee", cat = true, damage = 1, heal = 0.1, tough = 0.3, mana = 0.1, regen = 0.1 },
		bear     = { hand = "melee", cat = true, armor = 2.8, tough = 1, damage = 0.45, heal = 0.05, mana = 0.05, regen = 0.05 },
		balance  = { spell = 1, heal = 0.15, tough = 0.35, mana = 0.5, regen = 0.4, schools = { arcane = 0.6, nature = 0.4 } },
		resto    = { heal = 1, spell = 0.2, damage = 0.1, tough = 0.25, mana = 0.6, regen = 0.5, schools = { nature = 0.6, arcane = 0.4 } },
		feralpvp = { hand = "melee", cat = true, damage = 1, heal = 0.1, tough = 0.7, mana = 0.15, regen = 0.05 },
	},
	MAGE = {
		frost    = { spell = 1, tough = 0.3, mana = 0.4, regen = 0.35, wand = 0.15, schools = { frost = 1 } },
		fire     = { spell = 1, tough = 0.3, mana = 0.4, regen = 0.35, wand = 0.15, schools = { fire = 1 } },
		arcane   = { spell = 1, tough = 0.3, mana = 0.8, regen = 0.45, wand = 0.1, schools = { arcane = 1 } },
		frostaoe = { spell = 1, tough = 0.4, mana = 0.55, regen = 0.4, wand = 0.05, schools = { frost = 1 } },
		frostpvp = { spell = 1, tough = 0.8, mana = 0.4, regen = 0.15, wand = 0.05, schools = { frost = 1 } },
	},
	WARLOCK = {
		aff     = { spell = 1, tough = 0.45, mana = 0.3, regen = 0.45, wand = 0.25, schools = { shadow = 1 } },
		drain   = { spell = 1, tough = 0.8, mana = 0.35, regen = 0.45, wand = 0.2, schools = { shadow = 1 } },
		demo    = { spell = 1, tough = 0.5, mana = 0.3, regen = 0.45, wand = 0.25, schools = { shadow = 0.85, fire = 0.15 } },
		destro  = { spell = 1, tough = 0.4, mana = 0.45, regen = 0.4, wand = 0.15, schools = { fire = 0.65, shadow = 0.35 } },
		demopvp = { spell = 1, tough = 0.9, mana = 0.3, regen = 0.2, wand = 0.05, schools = { shadow = 0.85, fire = 0.15 } },
	},
	PRIEST = {
		shadow  = { spell = 1, heal = 0.05, tough = 0.35, mana = 0.45, regen = 0.6, wand = 0.4, schools = { shadow = 1 } },
		wand    = { wand = 1, spell = 0.5, heal = 0.1, tough = 0.4, mana = 0.4, regen = 0.5, schools = { shadow = 0.5, holy = 0.5 } },
		disc    = { heal = 1, spell = 0.25, tough = 0.3, mana = 0.6, regen = 0.45, wand = 0.3, schools = { holy = 1 } },
		holy    = { heal = 1, spell = 0.2, tough = 0.25, mana = 0.65, regen = 0.5, wand = 0.3, schools = { holy = 1 } },
		discpvp = { heal = 1, spell = 0.3, tough = 0.9, mana = 0.5, regen = 0.2, wand = 0.1, schools = { holy = 0.7, shadow = 0.3 } },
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
local FORM_AP_PER_AGILITY = 1 -- the character sheet's druid line: a point of agility in cat form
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
-- Hand-set: percent a point of spell damage (healing) adds to a top-rank spell, times your level, before
-- any you have; each point you have already makes the next worth a little less.
local SPELL_SHARE, HEAL_SHARE = 17, 7
local HEAL_AS_SPELL = 1 / 3   -- healing on an item also adds a third as much spell damage

-- Talents (Data/Talents.lua) count at the ranks you have. Hand-set: the share of physical damage from
-- abilities, which crit damage talents touch; the share of the time Spirit Tap is up while leveling; spell
-- damage per Intellect from Arcane Blast (15% a charge, two charges on average).
local ABILITY_SHARE, TAPPED, BLAST = 0.5, 0.5, 0.3

-- Armor proficiency spells, heaviest first: { weight, spellID } (Plate Mail, Mail, Leather, Cloth).
local TRAINED = { { 4, 750 }, { 3, 8737 }, { 2, 9077 }, { 1, 9078 } }
-- Hand-set: between two upgrades, lighter armor than the character's own counts for this much.
local STOPGAP = 0.5

-- Hand-set: what melee damage counts for those who don't fight in melee, while leveling. A caster with no
-- wand stabs when its mana runs low; a hunter swings when something gets close.
local STAB = { caster = 0.2, ranged = 0.15 }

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
local talents   -- what your talents add, read from the tree when they change (ns.ForgetTalents)
local NO_TALENTS = { stat = {}, apOf = {}, spellOf = {}, healOf = {}, armor = 0, crit = 0, tap = 0, blast = false, names = {} }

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

-- What your talents add, in percent: { stat = { int = 10 }, apOf, spellOf, healOf (by stat), armor, crit,
-- tap, blast, names }. Read from the active talents' nodes; nil while the game hasn't the tree yet.
local function Talents()
	if talents then return talents end
	local data = ns.TALENTS
	if not data then return nil end
	local config = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(C_SpecializationInfo.GetActiveSpecGroup())
	local info = config and C_Traits.GetConfigInfo(config)
	if not info or not info.treeIDs then return nil end
	local t = { stat = {}, apOf = {}, spellOf = {}, healOf = {}, armor = 0, crit = 0, tap = 0, blast = false, names = {} }
	for _, tree in ipairs(info.treeIDs) do
		for _, node in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
			local at = C_Traits.GetNodeInfo(config, node)
			local entry = at and at.activeEntry
			local id, rank = entry and entry.entryID, entry and entry.rank
			local talent = Plain(id, rank) and rank > 0 and data[id]
			if talent then
				t.names[#t.names + 1] = ("%s %d"):format(talent[2], rank)
				for i = 3, #talent do
					local kind, stats, amounts = talent[i][1], talent[i][2], talent[i][3]
					local n = amounts[math.min(rank, #amounts)]
					if t[kind] and stats then
						for _, stat in ipairs(stats) do t[kind][stat] = (t[kind][stat] or 0) + n end
					elseif kind == "blast" then
						t.blast = true
					elseif type(t[kind]) == "number" then
						t[kind] = t[kind] + n
					end
				end
			end
		end
	end
	table.sort(t.names)
	talents = t
	return t
end

function ns.ForgetTalents()
	talents = nil
end

-- What gear is weighed for: the weights, and the build's name when it is a build.
-- `target` (optional): a build id ("arms", "frost"), "followed" (Shy.Build.Followed), or a role ("tank", "healer").
local function Profile(class, target)
	if target then
		if target == "followed" and Shy.Build and Shy.Build.Followed then
			local followed = Shy.Build.Followed()
			target = followed and followed.id or nil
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

	local apPerStr = Slope(GetAttackPowerForStat, LE_UNIT_STAT_STRENGTH, str)
	local apPerAgi = Slope(GetAttackPowerForStat, LE_UNIT_STAT_AGILITY, agi)
	local rapPerStr = Slope(GetRangedAttackPowerForStat, LE_UNIT_STAT_STRENGTH, str)
	local rapPerAgi = Slope(GetRangedAttackPowerForStat, LE_UNIT_STAT_AGILITY, agi)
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
	local power, healing = GetSpellBonusDamage(2), GetSpellBonusHealing()   -- 2: fire, as the sheet's lowest school
	local manaRegen = GetManaRegen()
	local hpRegen = GetHealthRegen()
	local manaFromSpi, hpFromSpi = GetManaRegenFromSpirit(), GetHealthRegenFromSpirit()
	if not Plain(apPerStr, apPerAgi, rapPerStr, rapPerAgi, critPerAgi, spellCritPerInt, hpPerSta, crit, rangedCrit,
		spellCrit, hit, rangedHit, spellHit, hitRating, rangedRating, spellRating, haste, rangedHaste, spellHaste,
		expertise, dodge, parry, block, dodgeFromAgi, power, healing, manaRegen, hpRegen, manaFromSpi, hpFromSpi) then
		return
	end

	local profile, focus, buildName, buildID = Profile(class, target)
	local weigh = {}
	for _, axis in ipairs(AXES) do weigh[axis] = profile[axis] end
	if weigh.tough then weigh.tough = weigh.tough * LEAN[T.db.lean] end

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

	-- Talents: a stat worth more of itself, or of another. Attack power from intellect is the client's
	-- where it says so, else the talent's.
	-- Active talents apply in full to the build you currently play; an off-spec preview uses that build's own weights.
	local played = ns.Build()
	local tal = (not target or (played and played.id == buildID)) and (Talents() or NO_TALENTS) or NO_TALENTS
	local times = {}
	for _, stat in ipairs({ "str", "agi", "sta", "int", "spi" }) do times[stat] = 1 + (tal.stat[stat] or 0) / 100 end
	local apPerInt = Slope(GetAttackPowerForStat, LE_UNIT_STAT_INTELLECT, int) or 0
	local mainAxis = (profile.hand == "melee" and "damage") or (profile.hand == "ranged" and "shoot")
		or ((profile.heal or 0) > (profile.spell or 0) and "heal") or "spell"

	local main, off, ranged = ns.Worn(INVSLOT_MAINHAND), ns.Worn(INVSLOT_OFFHAND), ns.Worn(INVSLOT_RANGED)
	local stab = (profile.hand == "ranged" and STAB.ranged) or (not profile.hand and Dps(ranged) == 0 and STAB.caster)
	if stab then weigh.damage = math.max(weigh.damage or 0, stab) end
	return {
		at = GetTime(), class = class, level = level, focus = focus, buildName = buildName, buildID = buildID,
		weigh = weigh, hand = profile.hand, shield = profile.shield, twin = profile.twin, armored = profile.armored,
		schools = profile.schools or CLASS_SCHOOLS[class], armorTimes = profile.armor or 1, own = own,
		health = health, armor = armor, mana = mana, spirit = spi,
		ap = ap + apUp + apDown, rap = rap + rapUp + rapDown,
		apPerStr = apPerStr, apPerAgi = profile.cat and math.max(apPerAgi, FORM_AP_PER_AGILITY) or apPerAgi,
		rapPerStr = rapPerStr, rapPerAgi = rapPerAgi,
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
		apOfInt = math.max(apPerInt, (tal.apOf.int or 0) / 100),
		mainDps = Dps(main), offDps = Dps(off), rangedDps = Dps(ranged),
		twoHand = main ~= nil and main.equipLoc == "INVTYPE_2HWEAPON",
		dualWielding = main ~= nil and off ~= nil and Dps(off) > 0,
		dual = CanDualWield(),
	}
end

local function Me(target)
	if me and GetTime() - me.at > STALE then ns.Stale() end
	if not target then
		if not me then me = Build() end
		return me
	end
	local snap = snapshots[target]
	if snap and GetTime() - snap.at > STALE then
		snap = nil
		snapshots[target] = nil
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

-- Stat and weapon deltas as percent on each axis.
local function Axes(d)
	-- A primary stat counts with what your talents add to it.
	local times, tal = me.times, me.talents
	local function S(key) return (d[key] or 0) * (times[key] or 1) end
	-- Spell damage, healing or attack power your talents give as a share of stats.
	local function From(of, but)
		local n = 0
		for stat, pct in pairs(of) do
			if stat ~= but then n = n + S(stat) * pct / 100 end
		end
		return n
	end
	-- Talents' extra crit damage counts on your main kind of damage: on abilities for weapons.
	local more = tal.crit / 100
	local critMelee = 1 + (me.mainAxis == "damage" and more * ABILITY_SHARE or 0)
	local critRanged = 1 + (me.mainAxis == "shoot" and more * ABILITY_SHARE or 0)
	local critSpell = CRIT_SPELL * (1 + (me.mainAxis == "spell" and more or 0))
	local a = {}
	local magic, rate = ATTACK_POWER_MAGIC_NUMBER, me.rate

	-- Melee: weapon damage and attack power, then crit, hit, expertise and haste.
	local base = me.mainDps + me.offDps * OFF_HAND + me.ap / magic
	local gain = S("mainDps") + S("offDps") * OFF_HAND
		+ (S("ap") + S("feral") + S("str") * me.apPerStr + S("agi") * me.apPerAgi + S("int") * me.apOfInt
			+ From(tal.apOf, "int")) / magic
	a.damage = base > 0 and gain / base * 100 or 0
	a.damage = a.damage + Crits(me.crit, S("agi") * me.critPerAgi + S("crit") * rate.crit + S("critPct"), critMelee)
		+ Lands(me.hit, S("hit") * rate.hit + S("hitPct"), me.dualWielding and MISS_DUAL or MISS)
		+ Lands(me.expertise, S("expertise") * rate.expertise + S("expertisePct"), DODGED)
		+ (S("haste") * rate.haste + S("hastePct")) / (1 + me.haste / 100) * HASTED

	-- Ranged: the same for the ranged weapon; nothing without one.
	if me.rangedDps > 0 or S("rangedDps") > 0 then
		base = me.rangedDps + me.rap / magic
		gain = S("rangedDps") + (S("rap") + S("ap") + S("str") * me.rapPerStr + S("agi") * me.rapPerAgi) / magic
		a.shoot = gain / base * 100 + Crits(me.rangedCrit, S("agi") * me.critPerAgi + S("crit") * rate.critRanged + S("critPct"), critRanged)
			+ Lands(me.rangedHit, S("hit") * rate.hitRanged + S("hitPct"), MISS)
			+ (S("haste") * rate.hasteRanged + S("hastePct")) / (1 + me.rangedHaste / 100) * HASTED
	else
		a.shoot = 0
	end

	-- Spells: power against a spell's base amount, crit, hit and haste. Healing never misses.
	local spellCrit = S("int") * me.spellCritPerInt + (S("crit") + S("spellCrit")) * rate.spellCrit + S("critPct")
	local quicker = (S("haste") * rate.spellHaste + S("hastePct")) / (1 + me.spellHaste / 100)
	local schoolPower = 0
	for school, share in pairs(me.schools or EMPTY) do
		schoolPower = schoolPower + S("school_" .. school) * share
	end
	local power = S("power") + S("spell") + schoolPower + S("heal") * HEAL_AS_SPELL + From(tal.spellOf) + (tal.blast and S("int") * BLAST or 0)
	a.spell = power / (me.level * 100 / SPELL_SHARE + me.power) * 100
		+ Crits(me.spellCrit, spellCrit, critSpell) + Lands(me.spellHit, (S("hit") + S("spellHit")) * rate.spellHit + S("hitPct"), MISS_SPELL) + quicker
	a.heal = (S("power") + S("heal") + From(tal.healOf)) / (me.level * 100 / HEAL_SHARE + me.healing) * 100
		+ Crits(me.spellCrit, spellCrit, CRIT_SPELL) + quicker

	-- Survival: health, armor, and the hits that never land (dodge, parry, block, a defense point's share of each).
	local defense = S("defense") * rate.defense * DEFENSE_EACH
	local parry = me.parry > 0 and 1 or 0
	local blockNow = me.block
	local blockThen = me.block
	if d.shieldOff then blockThen = 0 elseif d.shieldOn and me.canBlock then blockThen = BLOCK_BASE end
	local blocks = blockThen > 0 and 1 or 0
	local avoid = me.dodge + me.parry + blockNow * BLOCKED
	local avoidThen = avoid + S("agi") * me.dodgePerAgi + S("dodge") * rate.dodge + S("dodgePct") + defense * (2 + parry)
		+ parry * (S("parry") * rate.parry + S("parryPct"))
		+ (blockThen - blockNow + blocks * (S("block") * rate.block + S("blockPct") + defense)) * BLOCKED
	local before = Tough(me.health, me.armor, avoid)
	local after = Tough(me.health + S("sta") * me.hpPerSta + S("health"),
		me.armor + S("armor") * me.armorTimes * (1 + tal.armor / 100) + S("agi") * ARMOR_PER_AGILITY, avoidThen)
	a.tough = (after / before - 1) * 100

	a.mana = me.mana > 0 and (S("int") * me.manaPerInt + S("mana")) / me.mana * 100 or 0

	-- Regen between pulls: mana for those with mana (mana per 5 sec counts in full), health for the rest.
	-- Spirit Tap's extra spirit after a kill counts for the share of the time it is up.
	local spirit = S("spi") * (1 + tal.tap / 100 * TAPPED)
	if me.mana > 0 then
		a.regen = (spirit * me.manaPerSpi + S("mp5") / 5) / math.max(me.manaRegen, 0.5) * 100
	else
		a.regen = (spirit * me.hpPerSpi + S("hp5") / 5) / math.max(me.hpRegen, 0.5) * 100
	end

	local wand = S("rangedDps")
	if me.rangedDps > 0 then
		a.wand = math.max(-100, math.min(100, wand / me.rangedDps * 100))
	else
		a.wand = wand > 0 and 100 or 0
	end
	return a
end

local function Score(axes)
	local score = 0
	for axis, w in pairs(me.weigh) do score = score + w * axes[axis] end
	return score
end

-- Slots the item could go in, with the slots it would empty.
local function Places(item)
	local loc = item.equipLoc
	if loc == "INVTYPE_2HWEAPON" then
		-- A shield build keeps its shield; a dual-wield build keeps a one-hander in each hand.
		if me.shield or (me.twin and me.dual) then return {} end
		return { { slot = INVSLOT_MAINHAND, off = { INVSLOT_MAINHAND, INVSLOT_OFFHAND } } }
	end
	local places = {}
	for _, slot in ipairs(item.slots) do
		if slot == INVSLOT_OFFHAND then
			-- Nothing beside a two-hander; an off-hand weapon needs dual wield, and a build that keeps a
			-- shield there never puts one in.
			local weapon = loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND"
			if not me.twoHand and (not weapon or (me.dual and not me.shield)) then
				places[#places + 1] = { slot = slot, off = { slot } }
			end
		else
			places[#places + 1] = { slot = slot, off = { slot } }
		end
	end
	return places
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
		if GetInventoryItemLink("player", slot) then
			local worn = ns.Worn(slot)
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

local function JudgeItem(item, cacheKey, target)
	if not item or not item.slots then return end
	local snap = Me(target)
	if not snap then return ns.Later(cacheKey) end
	local store = verdicts
	if target then
		store = targetVerdicts[target]
		if not store then
			store = {}
			targetVerdicts[target] = store
		end
	end
	local known = cacheKey and store[cacheKey]
	if known then return known end

	local v = WithSnap(snap, function()
		local best
		if not item.usable then
			best = { kind = "cant", why = item.why }
		else
			for _, place in ipairs(Places(item)) do
				local d, over = Change(item, place)
				if not d then return false end
				local axes = Axes(d)
				local score = Score(axes)
				if not best or score > best.score then best = { score = score, axes = axes, d = d, over = over, slot = place.slot } end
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
		best.item, best.snap = item, snap
		return best
	end)
	if v == false then return ns.Later(cacheKey) end
	if v and cacheKey then store[cacheKey] = v end
	return v
end

function ns.Judge(link, target)
	return JudgeItem(ns.Read(link), link, target)
end

function ns.JudgeKey(key, target)
	if type(key) ~= "table" or not key.itemID or issecretvalue(key.itemID) then return end
	local tag = ("key:%d:%d:%d"):format(key.itemID, (not issecretvalue(key.itemLevel) and key.itemLevel) or 0,
		(not issecretvalue(key.itemSuffix) and key.itemSuffix) or 0)
	return JudgeItem(ns.ReadKey(key), tag, target)
end

local function AxisName(axis)
	if axis == "damage" then return me.hand == "melee" and "damage" or "melee damage" end
	if axis == "shoot" then return me.hand == "ranged" and "damage" or "ranged damage" end
	if axis == "regen" then return me.mana > 0 and "mana regen" or "health regen" end
	if axis == "spell" and not me.weigh.spell and me.weigh.heal then return "healing" end
	return AXIS_NAME[axis]
end

local function Percent(n)
	local text = math.abs(n) >= 10 and ("%+.0f"):format(n) or ("%+.1f"):format(n):gsub("%.0$", "")
	return text .. "%"
end

-- The weighted axes of a change, largest weighted first: { { axis, n, weight } }.
local function Ranked(axes)
	local parts = {}
	for _, axis in ipairs(AXES) do
		local w, n = me.weigh[axis], axes[axis]
		if w and w * n ~= 0 then parts[#parts + 1] = { axis = axis, n = n, weight = math.abs(w * n) } end
	end
	table.sort(parts, function(a, b) return a.weight > b.weight end)
	return parts
end

-- "+4.2% damage, -1% survival", largest weighted change first. loss: a color what it takes away is written in.
function ns.Words(v, loss)
	local snap = (v and v.snap) or Me()
	if not v or not v.axes or not snap then return "" end
	return WithSnap(snap, function()
		local parts = Ranked(v.axes)
		local words = {}
		-- Up to three; the first is always shown, however small.
		for i = 1, math.min(3, #parts) do
			if i > 1 and parts[i].weight < 0.25 then break end
			words[i] = Percent(parts[i].n) .. " " .. AxisName(parts[i].axis)
			if loss and parts[i].n < 0 then
				words[i] = ("|cff%02x%02x%02x%s|r"):format(math.floor(loss[1] * 255 + 0.5), math.floor(loss[2] * 255 + 0.5), math.floor(loss[3] * 255 + 0.5), words[i])
			end
		end
		return table.concat(words, ", ")
	end)
end

-- What each stat changed is worth to you, most first:
-- { { key, n, name, worth (weighted percent), says ("+1.4% damage", "very little", "no use to you") } }.
local SAME_AS = { mainDps = "dps", offDps = "dps", rangedDps = "dps" }
local function Parts(d)
	local list = {}
	for key, n in pairs(d) do
		if type(n) == "number" and n ~= 0 then
			local one = Axes({ [key] = n })
			local top = Ranked(one)[1]
			local stat = ns.STAT_KEY[SAME_AS[key] or key]
			list[#list + 1] = {
				key = key, n = n, name = ns.StatName(stat or key), worth = Score(one),
				says = not top and "no use to you" or top.weight < 0.05 and "very little"
					or (Percent(top.n) .. " " .. AxisName(top.axis)),
			}
		end
	end
	table.sort(list, function(a, b)
		if a.worth ~= b.worth then return a.worth > b.worth end
		return a.name < b.name
	end)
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
	for _, place in ipairs(Places(item)) do
		for _, slot in ipairs(place.off) do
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
	return { class = m.class, level = m.level, focus = m.focus, id = m.buildID,
		name = m.buildName or ns.FOCUS_NAME[m.focus], hand = m.hand, shield = m.shield, twin = m.twin,
		armored = m.armored, own = m.own, armorName = m.own and ns.ArmorName(m.own) or nil,
		dual = m.dual, canBlock = m.canBlock, lean = T.db.lean }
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

function ns.Stale()
	me = nil
	wipe(snapshots)
	wipe(verdicts)
	wipe(targetVerdicts)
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
		"Talents that change what a stat is worth: " .. (#m.talents.names > 0 and table.concat(m.talents.names, ", ") or "none"),
		"",
		"Weights (per percent):",
	}
	for _, axis in ipairs(AXES) do
		if m.weigh[axis] then lines[#lines + 1] = ("  %s %.2f"):format(AxisName(axis), m.weigh[axis]) end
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
