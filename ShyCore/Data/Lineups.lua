-- Generated file. Do not edit by hand.
-- Where each cooldown stands in the cooldown manager, by class and leveling build: the game's cooldown IDs in order.
--   essential, utility: cooldowns; bars, buffs: auras; hideCooldowns, hideAuras: neither. Read by Lineup.lua.
Shy.CooldownLineups = {
	DRUID = {
		cat = {
			essential = { 199526, 199530, 199481, 200530, 199846, 199545 },   -- Rake, Rip, Primal Bite, Shifting Power, Maul, Moonfire
			utility = { 199525, 199372, 199435, 199393, 199363, 200529 },   -- Feral Charge, Dash, Barkskin, Innervate, Bash, Nature's Grasp
			bars = { 199495, 199499, 199443 },   -- Rake, Rip, Faerie Fire
			buffs = { 199480, 199374, 199436 },   -- Omen of Clarity, Dash, Barkskin
			hideAuras = { 199507 },   -- Druid Forms
		},
		bear = {
			essential = { 199846, 199551, 199481, 199383, 199382, 199526, 199545 },   -- Maul, Lacerate, Primal Bite, Frenzied Regeneration, Enrage, Rake, Moonfire
			utility = { 199385, 199363, 199525, 199435, 199372, 200529 },   -- Growl, Bash, Feral Charge, Barkskin, Dash, Nature's Grasp
			bars = { 199554, 199376, 199443 },   -- Lacerate, Demoralizing Roar, Faerie Fire
			buffs = { 199480, 199384, 199436 },   -- Omen of Clarity, Frenzied Regeneration, Barkskin
			hideAuras = { 199507 },   -- Druid Forms
		},
		balance = {
			essential = { 199545, 199550, 199488, 199487 },   -- Moonfire, Insect Swarm, Nature's Swiftness, Swiftmend
			utility = { 199393, 199435, 199402, 200529, 199363 },   -- Innervate, Barkskin, Rebirth, Nature's Grasp, Bash
			bars = { 199455, 199450, 199443 },   -- Moonfire, Insect Swarm, Faerie Fire
			buffs = { 199506, 199845, 199480 },   -- Eclipse, Nature's Grace, Omen of Clarity
			hideAuras = { 199507 },   -- Druid Forms
		},
		resto = {
			essential = { 199487, 199490, 199488, 199393, 199545, 199550 },   -- Swiftmend, Wild Growth, Nature's Swiftness, Innervate, Moonfire, Insect Swarm
			utility = { 199435, 199402, 199427, 200529, 199363 },   -- Barkskin, Rebirth, Tranquility, Nature's Grasp, Bash
			bars = { 199416, 199407, 199491 },   -- Rejuvenation, Regrowth, Wild Growth
			buffs = { 199489, 199480, 199394 },   -- Nature's Swiftness, Omen of Clarity, Innervate
			hideAuras = { 199507 },   -- Druid Forms
		},
		feralpvp = {
			essential = { 199526, 199530, 199481, 200530, 199846, 199545 },   -- Rake, Rip, Primal Bite, Shifting Power, Maul, Moonfire
			utility = { 199363, 199525, 199372, 199435, 200529 },   -- Bash, Feral Charge, Dash, Barkskin, Nature's Grasp
			bars = { 199495, 199499, 199437 },   -- Rake, Rip, Entangling Roots
			buffs = { 199480, 199374, 199489 },   -- Omen of Clarity, Dash, Nature's Swiftness
			hideAuras = { 199507 },   -- Druid Forms
		},
	},
	HUNTER = {
		bm = {
			essential = { 200363, 200394, 200354, 200349, 200395, 200417, 200424, 200410 },   -- Arcane Shot, Multi-Shot, Summon Hawk, Bestial Wrath, Rapid Fire, Serpent Sting, Raptor Strike, Mongoose Bite
			utility = { 200351, 200390, 200404, 200403, 200401, 200392 },   -- Intimidation, Concussive Shot, Freezing Trap, Feign Death, Disengage, Distracting Shot
			bars = { 200393, 200418 },   -- Hunter's Mark, Serpent Sting
			buffs = { 200350, 200356, 200396 },   -- Bestial Wrath, Frenzy, Rapid Fire
		},
		mm = {
			essential = { 200362, 200363, 200394, 200397, 200395, 200417, 200424, 200410 },   -- Aimed Shot, Arcane Shot, Multi-Shot, Sniper Shot, Rapid Fire, Serpent Sting, Raptor Strike, Mongoose Bite
			utility = { 200359, 200390, 200404, 200403, 200401, 200392 },   -- Scatter Shot, Concussive Shot, Freezing Trap, Feign Death, Disengage, Distracting Shot
			bars = { 200393, 200418 },   -- Hunter's Mark, Serpent Sting
			buffs = { 200396, 200357, 200398 },   -- Rapid Fire, Rapid Killing, Sniper Shot
		},
		survival = {
			essential = { 200424, 200410, 200425, 200408, 200395, 200417, 200363 },   -- Raptor Strike, Mongoose Bite, Strider Kick, Immolation Trap, Rapid Fire, Serpent Sting, Arcane Shot
			utility = { 200399, 200413, 200404, 200403, 200401, 200390 },   -- Counterattack, Deterrence, Freezing Trap, Feign Death, Disengage, Concussive Shot
			bars = { 200393, 200418 },   -- Hunter's Mark, Serpent Sting
			buffs = { 200415, 200426, 200414 },   -- Expose Prey, Strider Kick, Deterrence
		},
		lonewolf = {
			essential = { 200362, 200363, 200394, 200397, 200395, 200417, 200424, 200410 },   -- Aimed Shot, Arcane Shot, Multi-Shot, Sniper Shot, Rapid Fire, Serpent Sting, Raptor Strike, Mongoose Bite
			utility = { 200403, 200404, 200390, 200401, 200392 },   -- Feign Death, Freezing Trap, Concussive Shot, Disengage, Distracting Shot
			bars = { 200393, 200418 },   -- Hunter's Mark, Serpent Sting
			buffs = { 200396, 200357, 200358 },   -- Rapid Fire, Rapid Killing, Rapid Recuperation
		},
		bmpvp = {
			essential = { 200363, 200394, 200354, 200349, 200395, 200417, 200424, 200410 },   -- Arcane Shot, Multi-Shot, Summon Hawk, Bestial Wrath, Rapid Fire, Serpent Sting, Raptor Strike, Mongoose Bite
			utility = { 200351, 200359, 200390, 200404, 200401, 200392 },   -- Intimidation, Scatter Shot, Concussive Shot, Freezing Trap, Disengage, Distracting Shot
			bars = { 200393, 200418 },   -- Hunter's Mark, Serpent Sting
			buffs = { 200350, 200356, 200414 },   -- Bestial Wrath, Frenzy, Deterrence
		},
	},
	MAGE = {
		frost = {
			essential = { 199235, 199223, 199186, 199256, 199255 },   -- Frost Nova, Cone of Cold, Fire Blast, Ice Barrier, Cold Snap
			utility = { 199185, 199264, 199253, 199265, 199343, 199199 },   -- Blink, Counterspell, Ice Block, Evocation, Mana Gems, Fire Ward
			bars = { 199260 },   -- Ice Barrier
			buffs = { 199271, 199254, 199291 },   -- Fingers of Frost, Ice Block, Mana Shield
		},
		fire = {
			essential = { 199186, 199188, 199329, 199223 },   -- Fire Blast, Blast Wave, Combustion, Cone of Cold
			utility = { 199235, 199185, 199264, 199265, 199343, 199199 },   -- Frost Nova, Blink, Counterspell, Evocation, Mana Gems, Fire Ward
			bars = { 199187, 199206 },   -- Combustion, Ignite
			buffs = { 199184, 199324, 199316 },   -- Heating Up, Impact, Improved Scorch
		},
		arcane = {
			essential = { 199327, 199328, 199186, 199223 },   -- Arcane Power, Presence of Mind, Fire Blast, Cone of Cold
			utility = { 199235, 199185, 199264, 199265, 199343, 199199 },   -- Frost Nova, Blink, Counterspell, Evocation, Mana Gems, Fire Ward
			bars = { 199342 },   -- Arcane Blast
			buffs = { 199273, 199270, 199234 },   -- Missile Barrage, Arcane Concentration, Arcane Power
		},
		frostaoe = {
			essential = { 199235, 199223, 199256, 199255, 199186 },   -- Frost Nova, Cone of Cold, Ice Barrier, Cold Snap, Fire Blast
			utility = { 199185, 199264, 199253, 199265, 199343, 199243 },   -- Blink, Counterspell, Ice Block, Evocation, Mana Gems, Frost Ward
			bars = { 199260 },   -- Ice Barrier
			buffs = { 199325, 199271, 199254 },   -- Improved Blizzard, Fingers of Frost, Ice Block
		},
		frostpvp = {
			essential = { 199235, 199223, 199186, 199256, 199255 },   -- Frost Nova, Cone of Cold, Fire Blast, Ice Barrier, Cold Snap
			utility = { 199264, 199185, 199253, 199265, 199343, 199199 },   -- Counterspell, Blink, Ice Block, Evocation, Mana Gems, Fire Ward
			bars = { 199260, 199344 },   -- Ice Barrier, Polymorph
			buffs = { 199271, 199254, 199291 },   -- Fingers of Frost, Ice Block, Mana Shield
		},
	},
	PALADIN = {
		ret = {
			essential = { 200265, 200531, 200301, 200300, 200302, 200293 },   -- Judgement, Holy Strike, Exorcism, Consecration, Hammer of Wrath, Swift Judgement
			utility = { 200287, 200284, 200267, 200304, 200276, 200274 },   -- Hammer of Justice, Divine Protection, Repentance, Lay on Hands, Blessing of Protection, Blessing of Freedom
			bars = { 200340, 200215, 200379 },   -- Seals, Blessing of Might, Judgement of the Crusader
			buffs = { 200385, 200341, 200283 },   -- Vengeance, Unsealed Wrath, Divine Protection
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
		holy = {
			essential = { 200309, 200307, 200265, 200386, 200531, 200301 },   -- Holy Shock, Light's Vigil, Judgement, Divine Favor, Holy Strike, Exorcism
			utility = { 200304, 200276, 200284, 200287, 200274 },   -- Lay on Hands, Blessing of Protection, Divine Protection, Hammer of Justice, Blessing of Freedom
			bars = { 200340, 200299, 200380 },   -- Seals, Blessing of Wisdom, Judgement of Light
			buffs = { 200310, 200387, 200389 },   -- Infusion of Light, Divine Favor, Light's Vigil
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
		prot = {
			essential = { 200297, 200531, 200300, 200265, 200301, 200302 },   -- Holy Shield, Holy Strike, Consecration, Judgement, Exorcism, Hammer of Wrath
			utility = { 200294, 200287, 200284, 200304, 200276, 200274 },   -- Templar's Bulwark, Hammer of Justice, Divine Protection, Lay on Hands, Blessing of Protection, Blessing of Freedom
			bars = { 200289, 200296, 200340 },   -- Righteous Fury, Holy Shield, Seals
			buffs = { 200388, 200291, 200295 },   -- Redoubt, Reckoning, Templar's Bulwark
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
		retpvp = {
			essential = { 200265, 200531, 200301, 200309, 200302, 200293, 200300 },   -- Judgement, Holy Strike, Exorcism, Holy Shock, Hammer of Wrath, Swift Judgement, Consecration
			utility = { 200287, 200267, 200274, 200284, 200276, 200304 },   -- Hammer of Justice, Repentance, Blessing of Freedom, Divine Protection, Blessing of Protection, Lay on Hands
			bars = { 200340, 200215, 200288 },   -- Seals, Blessing of Might, Hammer of Justice
			buffs = { 200385, 200341, 200272 },   -- Vengeance, Unsealed Wrath, Blessing of Freedom
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
	},
	PRIEST = {
		shadow = {
			essential = { 199954, 199980, 200004, 199930, 200028, 199891 },   -- Mind Blast, Shadow Word: Pain, Shadow Word: Death, Devouring Plague, Power Word: Shield, Holy Fire
			utility = { 199972, 200001, 199942, 200054, 199883 },   -- Psychic Scream, Silence, Fade, Inner Focus, Fear Ward
			bars = { 199988, 199936, 199999 },   -- Shadow Word: Pain, Devouring Plague, Vampiric Embrace
			buffs = { 199997, 200000, 200047 },   -- Spirit Tap, Shadow Weaving, Power Word: Shield
		},
		wand = {
			essential = { 200028, 199980, 199954, 200018, 199891 },   -- Power Word: Shield, Shadow Word: Pain, Mind Blast, Penance, Holy Fire
			utility = { 199972, 199942, 200054, 200056, 199883 },   -- Psychic Scream, Fade, Inner Focus, Power Infusion, Fear Ward
			bars = { 199988, 200047, 199907 },   -- Shadow Word: Pain, Power Word: Shield, Renew
			buffs = { 199997, 200059, 200055 },   -- Spirit Tap, Weakened Soul, Inner Focus
		},
		disc = {
			essential = { 200028, 200018, 199885, 200056, 199891, 199954, 199980 },   -- Power Word: Shield, Penance, Prayer of Mending, Power Infusion, Holy Fire, Mind Blast, Shadow Word: Pain
			utility = { 200054, 199942, 199972, 199883, 200048 },   -- Inner Focus, Fade, Psychic Scream, Fear Ward, Shackle Undead
			bars = { 200047, 199907, 199888 },   -- Power Word: Shield, Renew, Prayer of Mending
			buffs = { 200055, 200057, 200059 },   -- Inner Focus, Power Infusion, Weakened Soul
		},
		holy = {
			essential = { 199885, 200028, 199891, 200054, 199954, 199980 },   -- Prayer of Mending, Power Word: Shield, Holy Fire, Inner Focus, Mind Blast, Shadow Word: Pain
			utility = { 199942, 199972, 199883, 200048 },   -- Fade, Psychic Scream, Fear Ward, Shackle Undead
			bars = { 199907, 199888, 200047 },   -- Renew, Prayer of Mending, Power Word: Shield
			buffs = { 199929, 199927, 200055 },   -- Holy Purpose, Inspiration, Inner Focus
		},
		shadowpvp = {
			essential = { 199954, 199980, 200004, 199930, 200028, 199891 },   -- Mind Blast, Shadow Word: Pain, Shadow Word: Death, Devouring Plague, Power Word: Shield, Holy Fire
			utility = { 199972, 200001, 199942, 199883, 200054 },   -- Psychic Scream, Silence, Fade, Fear Ward, Inner Focus
			bars = { 199988, 199936, 199999 },   -- Shadow Word: Pain, Devouring Plague, Vampiric Embrace
			buffs = { 199996, 200047, 200059 },   -- Blackout, Power Word: Shield, Weakened Soul
		},
	},
	ROGUE = {
		combat = {
			essential = { 200249, 200552, 200166, 200226, 200167, 200246, 200244 },   -- Slice and Dice, Shank, Riposte, Blade Flurry, Adrenaline Rush, Rupture, Expose Armor
			utility = { 200224, 200256, 200217, 200225, 200222, 200220 },   -- Kick, Kidney Shot, Evasion, Sprint, Gouge, Feint
			bars = { 200248, 200227, 200219 },   -- Slice and Dice, Blade Flurry, Adrenaline Rush
			buffs = { 200216, 200218, 200255 },   -- Riposte, Evasion, Sprint
		},
		assassination = {
			essential = { 200249, 200552, 200246, 200251, 200461, 200244 },   -- Slice and Dice, Shank, Rupture, Cold Blood, Garrote, Expose Armor
			utility = { 200224, 200256, 200217, 200234, 200225, 200222, 200220 },   -- Kick, Kidney Shot, Evasion, Vanish, Sprint, Gouge, Feint
			bars = { 200248, 200247, 200242 },   -- Slice and Dice, Rupture, Garrote
			buffs = { 200254, 200252, 200218 },   -- Venom, Cold Blood, Evasion
		},
		subtlety = {
			essential = { 200552, 200553, 200236, 200238, 200239, 200249, 200246 },   -- Shank, Death Mark, Ghostly Strike, Premeditation, Preparation, Slice and Dice, Rupture
			utility = { 200224, 200256, 200217, 200234, 200225, 200222, 200220 },   -- Kick, Kidney Shot, Evasion, Vanish, Sprint, Gouge, Feint
			bars = { 200248, 200554, 200240 },   -- Slice and Dice, Death Mark, Hemorrhage
			buffs = { 200556, 200250, 200218 },   -- Ghostly Strike, Remorseless Attacks, Evasion
		},
		subpvp = {
			essential = { 200236, 200553, 200251, 200238, 200239, 200552, 200249, 200246 },   -- Ghostly Strike, Death Mark, Cold Blood, Premeditation, Preparation, Shank, Slice and Dice, Rupture
			utility = { 200224, 200256, 200228, 200234, 200217, 200225, 200222 },   -- Kick, Kidney Shot, Blind, Vanish, Evasion, Sprint, Gouge
			bars = { 200248, 200554, 200243 },   -- Slice and Dice, Death Mark, Kidney Shot
			buffs = { 200556, 200252, 200218 },   -- Ghostly Strike, Cold Blood, Evasion
		},
	},
	SHAMAN = {
		enh = {
			essential = { 200315, 200323, 200520, 200312, 200324, 200367 },   -- Stormstrike, Earth Shock, Fire Nova, Rage of the Farseer, Flame Shock, Searing Totem
			utility = { 200490, 200483, 200489, 200365 },   -- Earthbind Totem, Grounding Totem, Tremor Totem, Stoneclaw Totem
			bars = { 200311, 200329 },   -- Lightning Shield, Flame Shock
			buffs = { 200321, 200320, 200313 },   -- Flurry, Improved Stormstrike, Rage of the Farseer
		},
		ele = {
			essential = { 200324, 200322, 200323, 200520, 200336, 200367 },   -- Flame Shock, Chain Lightning, Earth Shock, Fire Nova, Nature's Swiftness, Searing Totem
			utility = { 200490, 200483, 200489, 200365 },   -- Earthbind Totem, Grounding Totem, Tremor Totem, Stoneclaw Totem
			bars = { 200329, 200311, 200335 },   -- Flame Shock, Lightning Shield, Water Shield
			buffs = { 200331, 200503, 200337 },   -- Elemental Focus, Elemental Devastation, Nature's Swiftness
		},
		resto = {
			essential = { 200332, 200336, 200506, 200323, 200324, 200367 },   -- Riptide, Nature's Swiftness, Mana Tide Totem, Earth Shock, Flame Shock, Searing Totem
			utility = { 200490, 200483, 200489, 200365 },   -- Earthbind Totem, Grounding Totem, Tremor Totem, Stoneclaw Totem
			bars = { 200333, 200335 },   -- Riptide, Water Shield
			buffs = { 200337, 200338 },   -- Nature's Swiftness, Ancestral Healing
		},
		tank = {
			essential = { 200315, 200323, 200324, 200520, 200312, 200367 },   -- Stormstrike, Earth Shock, Flame Shock, Fire Nova, Rage of the Farseer, Searing Totem
			utility = { 200365, 200490, 200483, 200489 },   -- Stoneclaw Totem, Earthbind Totem, Grounding Totem, Tremor Totem
			bars = { 200311, 200329 },   -- Lightning Shield, Flame Shock
			buffs = { 200321, 200320, 200313 },   -- Flurry, Improved Stormstrike, Rage of the Farseer
		},
		pvp = {
			essential = { 200315, 200323, 200325, 200312, 200336, 200324, 200520 },   -- Stormstrike, Earth Shock, Frost Shock, Rage of the Farseer, Nature's Swiftness, Flame Shock, Fire Nova
			utility = { 200483, 200490, 200489, 200365 },   -- Grounding Totem, Earthbind Totem, Tremor Totem, Stoneclaw Totem
			bars = { 200311, 200329, 200328 },   -- Lightning Shield, Flame Shock, Frost Shock
			buffs = { 200321, 200313, 200337 },   -- Flurry, Rage of the Farseer, Nature's Swiftness
		},
	},
	WARLOCK = {
		aff = {
			essential = { 199769, 200526, 199839, 199797, 199818, 199871 },   -- Corruption, Bane of Agony, Siphon Life, Immolate, Amplify Curse, Curses
			utility = { 199778, 199787, 199743, 199719, 199724 },   -- Death Coil, Howl of Terror, Shadow Ward, Healthstone, Create Soulstone
			bars = { 199762, 199777, 199832 },   -- Corruption, Bane of Agony, Siphon Life
			buffs = { 199820, 199817, 199740 },   -- Nightfall, Soul Harvest, Shadow Ward
		},
		demo = {
			essential = { 199769, 199797, 200526, 199813, 199871 },   -- Corruption, Immolate, Bane of Agony, Soul Fire, Curses
			utility = { 199778, 199787, 199743, 199719, 199724 },   -- Death Coil, Howl of Terror, Shadow Ward, Healthstone, Create Soulstone
			bars = { 199762, 199805, 199777 },   -- Corruption, Immolate, Bane of Agony
			buffs = { 199821, 199822, 199820 },   -- Demonic Sacrifice, Decimation, Nightfall
		},
		destro = {
			essential = { 199797, 199791, 199825, 199813, 199769, 200526 },   -- Immolate, Conflagrate, Shadowburn, Soul Fire, Corruption, Bane of Agony
			utility = { 199778, 199787, 199743, 199719, 199724 },   -- Death Coil, Howl of Terror, Shadow Ward, Healthstone, Create Soulstone
			bars = { 199805, 199762, 199776 },   -- Immolate, Corruption, Curses
			buffs = { 199822, 199840, 199824 },   -- Decimation, Improved Shadow Bolt, Aftermath
		},
		demopvp = {
			essential = { 199769, 200526, 199839, 199797, 199818, 199871 },   -- Corruption, Bane of Agony, Siphon Life, Immolate, Amplify Curse, Curses
			utility = { 199778, 199787, 199743, 199719, 199724 },   -- Death Coil, Howl of Terror, Shadow Ward, Healthstone, Create Soulstone
			bars = { 199762, 199832, 199784 },   -- Corruption, Siphon Life, Fear
			buffs = { 199820, 199819, 199740 },   -- Nightfall, Amplify Curse, Shadow Ward
		},
	},
	WARRIOR = {
		arms = {
			essential = { 199585, 199557, 199598, 199709, 199696, 199859, 199582 },   -- Mortal Strike, Overpower, Whirlwind, Execute, Sweeping Strikes, Rend, Thunder Clap
			utility = { 199625, 199643, 199631, 199611, 199649, 199584 },   -- Charge, Pummel, Berserker Rage, Recklessness, Bloodrage, Victory Rush
			bars = { 199688, 199656, 199697 },   -- Battle Shout, Rend, Sweeping Strikes
			buffs = { 199695, 199646, 199614 },   -- Bloodthrill, Enrage, Recklessness
			hideAuras = { 199716 },   -- Stances
		},
		fury = {
			essential = { 199599, 199598, 199709, 199557, 199607, 199859, 199582 },   -- Bloodthirst, Whirlwind, Execute, Overpower, Death Wish, Rend, Thunder Clap
			utility = { 199625, 199643, 199631, 199611, 199649, 199584 },   -- Charge, Pummel, Berserker Rage, Recklessness, Bloodrage, Victory Rush
			bars = { 199688, 199608 },   -- Battle Shout, Death Wish
			buffs = { 199645, 199646, 199614 },   -- Flurry, Enrage, Recklessness
			hideAuras = { 199716 },   -- Stances
		},
		protsolo = {
			essential = { 199621, 199615, 199861, 199582, 199698, 199683, 199859 },   -- Shield Slam, Revenge, Shield Block, Thunder Clap, Concussion Blow, Sunder Armor, Rend
			utility = { 199625, 199650, 199653, 199610, 199649, 199668 },   -- Charge, Shield Bash, Last Stand, Shield Wall, Bloodrage, Disarm
			bars = { 199688, 199559, 199671 },   -- Battle Shout, Thunder Clap, Demoralizing Shout
			buffs = { 199862, 199654, 199613 },   -- Shield Block, Last Stand, Shield Wall
			hideAuras = { 199716 },   -- Stances
		},
		prot = {
			essential = { 199621, 199615, 199861, 199582, 199683, 199859 },   -- Shield Slam, Revenge, Shield Block, Thunder Clap, Sunder Armor, Rend
			utility = { 199714, 199650, 199653, 199610, 199625, 199649 },   -- Taunt, Shield Bash, Last Stand, Shield Wall, Charge, Bloodrage
			bars = { 199678, 199559, 199671 },   -- Sunder Armor, Thunder Clap, Demoralizing Shout
			buffs = { 199862, 199654, 199613 },   -- Shield Block, Last Stand, Shield Wall
			hideAuras = { 199716 },   -- Stances
		},
		armspvp = {
			essential = { 199585, 199557, 199598, 199709, 199607, 199859, 199582 },   -- Mortal Strike, Overpower, Whirlwind, Execute, Death Wish, Rend, Thunder Clap
			utility = { 199625, 199633, 199643, 199641, 199649, 199584 },   -- Charge, Intercept, Pummel, Intimidating Shout, Bloodrage, Victory Rush
			bars = { 199688, 199656, 199664 },   -- Battle Shout, Rend, Hamstring
			buffs = { 199608, 199614, 199612 },   -- Death Wish, Recklessness, Retaliation
			hideAuras = { 199716 },   -- Stances
		},
	},
}
