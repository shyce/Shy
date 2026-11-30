-- Generated file. Do not edit by hand.
-- Where each cooldown stands in the cooldown manager, by class and leveling build: the game's cooldown IDs in order.
--   essential, utility: cooldowns; bars, buffs: auras; hideCooldowns, hideAuras: neither. Read by Lineup.lua.
Shy.CooldownLineups = {
	DRUID = {
		cat = {
			essential = { 199526, 199530, 199481, 199846, 199551, 199545, 199550, 199487, 199490 },   -- Rake, Rip, Primal Bite, Maul, Lacerate, Moonfire, Insect Swarm, Swiftmend, Wild Growth
			utility = { 200530, 199372, 199525, 199363, 199369, 199435, 199393, 199488, 199383, 199385, 199382, 199367, 199402, 199427 },   -- Shifting Power, Dash, Feral Charge, Bash, Cower, Barkskin, Innervate, Nature's Swiftness, Frenzied Regeneration, Growl, Enrage, Challenging Roar, Rebirth, Tranquility
			bars = { 199495, 199499, 199443, 199395 },   -- Rake, Rip, Faerie Fire, Mark of the Wild
			buffs = { 199480, 199374, 199387, 199436 },   -- Omen of Clarity, Dash, Prowl, Barkskin
			hideAuras = { 199507 },   -- Druid Forms
		},
		bear = {
			essential = { 199846, 199551, 199481, 199526, 199530, 199545, 199550, 199487, 199490 },   -- Maul, Lacerate, Primal Bite, Rake, Rip, Moonfire, Insect Swarm, Swiftmend, Wild Growth
			utility = { 199385, 199363, 199525, 199382, 199383, 199435, 199367, 199372, 199393, 199488, 199402, 199427 },   -- Growl, Bash, Feral Charge, Enrage, Frenzied Regeneration, Barkskin, Challenging Roar, Dash, Innervate, Nature's Swiftness, Rebirth, Tranquility
			bars = { 199554, 199376, 199443, 199395, 199474 },   -- Lacerate, Demoralizing Roar, Faerie Fire, Mark of the Wild, Thorns
			buffs = { 199480, 199381, 199384, 199436 },   -- Omen of Clarity, Enrage, Frenzied Regeneration, Barkskin
			hideAuras = { 199507 },   -- Druid Forms
		},
		balance = {
			essential = { 199545, 199550, 199490, 199487, 199526, 199530, 199846, 199481, 199551 },   -- Moonfire, Insect Swarm, Wild Growth, Swiftmend, Rake, Rip, Maul, Primal Bite, Lacerate
			utility = { 199393, 199488, 199435, 199402, 199427, 199363, 199525, 199372, 199385, 199382, 199383, 199367 },   -- Innervate, Nature's Swiftness, Barkskin, Rebirth, Tranquility, Bash, Feral Charge, Dash, Growl, Enrage, Frenzied Regeneration, Challenging Roar
			bars = { 199455, 199450, 199443, 199395, 199474 },   -- Moonfire, Insect Swarm, Faerie Fire, Mark of the Wild, Thorns
			buffs = { 199506, 199845, 199480, 199505, 199489, 199436 },   -- Eclipse, Nature's Grace, Omen of Clarity, Improved Starfire, Nature's Swiftness, Barkskin
			hideAuras = { 199507 },   -- Druid Forms
		},
		resto = {
			essential = { 199487, 199490, 199545, 199550, 199526, 199530, 199846, 199481, 199551 },   -- Swiftmend, Wild Growth, Moonfire, Insect Swarm, Rake, Rip, Maul, Primal Bite, Lacerate
			utility = { 199488, 199393, 199402, 199427, 199435, 199363, 199372, 199525, 199385, 199382, 199383, 199367 },   -- Nature's Swiftness, Innervate, Rebirth, Tranquility, Barkskin, Bash, Dash, Feral Charge, Growl, Enrage, Frenzied Regeneration, Challenging Roar
			bars = { 199416, 199407, 199491, 199395, 199474 },   -- Rejuvenation, Regrowth, Wild Growth, Mark of the Wild, Thorns
			buffs = { 199489, 199480, 199394, 199436, 199465 },   -- Nature's Swiftness, Omen of Clarity, Innervate, Barkskin, Nature's Grasp
			hideAuras = { 199507 },   -- Druid Forms
		},
		feralpvp = {
			essential = { 199526, 199530, 199481, 199846, 199545, 199551, 199550, 199487, 199490 },   -- Rake, Rip, Primal Bite, Maul, Moonfire, Lacerate, Insect Swarm, Swiftmend, Wild Growth
			utility = { 200530, 199363, 199525, 199372, 199435, 199488, 199383, 199393, 199369, 199382, 199385, 199367, 199402, 199427 },   -- Shifting Power, Bash, Feral Charge, Dash, Barkskin, Nature's Swiftness, Frenzied Regeneration, Innervate, Cower, Enrage, Growl, Challenging Roar, Rebirth, Tranquility
			bars = { 199495, 199499, 199443, 199437, 199395 },   -- Rake, Rip, Faerie Fire, Entangling Roots, Mark of the Wild
			buffs = { 199480, 199374, 199387, 199436, 199489 },   -- Omen of Clarity, Dash, Prowl, Barkskin, Nature's Swiftness
			hideAuras = { 199507 },   -- Druid Forms
		},
	},
	HUNTER = {
		bm = {
			essential = { 200363, 200417, 200394, 200354, 200349, 200395, 200424, 200410, 200408, 200402 },   -- Arcane Shot, Serpent Sting, Multi-Shot, Summon Hawk, Bestial Wrath, Rapid Fire, Raptor Strike, Mongoose Bite, Immolation Trap, Explosive Trap
			utility = { 200351, 200390, 200404, 200407, 200401, 200403, 200359, 200392, 200413, 200421, 200419 },   -- Intimidation, Concussive Shot, Freezing Trap, Frost Trap, Disengage, Feign Death, Scatter Shot, Distracting Shot, Deterrence, Scorpid Sting, Viper Sting
			bars = { 200393, 200418, 200423 },   -- Hunter's Mark, Serpent Sting, Aspects
			buffs = { 200350, 200356, 200396, 200357 },   -- Bestial Wrath, Frenzy, Rapid Fire, Rapid Killing
		},
		mm = {
			essential = { 200362, 200363, 200417, 200394, 200397, 200395, 200354, 200424, 200410, 200408, 200402 },   -- Aimed Shot, Arcane Shot, Serpent Sting, Multi-Shot, Sniper Shot, Rapid Fire, Summon Hawk, Raptor Strike, Mongoose Bite, Immolation Trap, Explosive Trap
			utility = { 200359, 200390, 200404, 200407, 200401, 200403, 200392, 200413, 200421, 200419 },   -- Scatter Shot, Concussive Shot, Freezing Trap, Frost Trap, Disengage, Feign Death, Distracting Shot, Deterrence, Scorpid Sting, Viper Sting
			bars = { 200393, 200418, 200423 },   -- Hunter's Mark, Serpent Sting, Aspects
			buffs = { 200396, 200357, 200358, 200398 },   -- Rapid Fire, Rapid Killing, Rapid Recuperation, Sniper Shot
		},
		survival = {
			essential = { 200424, 200410, 200425, 200417, 200363, 200408, 200402, 200394, 200395, 200354 },   -- Raptor Strike, Mongoose Bite, Strider Kick, Serpent Sting, Arcane Shot, Immolation Trap, Explosive Trap, Multi-Shot, Rapid Fire, Summon Hawk
			utility = { 200399, 200401, 200413, 200404, 200407, 200390, 200403, 200359, 200351, 200392, 200421, 200419 },   -- Counterattack, Disengage, Deterrence, Freezing Trap, Frost Trap, Concussive Shot, Feign Death, Scatter Shot, Intimidation, Distracting Shot, Scorpid Sting, Viper Sting
			bars = { 200393, 200418, 200423 },   -- Hunter's Mark, Serpent Sting, Aspects
			buffs = { 200415, 200414, 200400, 200426, 200396 },   -- Expose Prey, Deterrence, Counterattack, Strider Kick, Rapid Fire
		},
		lonewolf = {
			essential = { 200362, 200394, 200363, 200417, 200397, 200395, 200354, 200402, 200408, 200424, 200410 },   -- Aimed Shot, Multi-Shot, Arcane Shot, Serpent Sting, Sniper Shot, Rapid Fire, Summon Hawk, Explosive Trap, Immolation Trap, Raptor Strike, Mongoose Bite
			utility = { 200403, 200404, 200407, 200359, 200390, 200401, 200392, 200413, 200419, 200421 },   -- Feign Death, Freezing Trap, Frost Trap, Scatter Shot, Concussive Shot, Disengage, Distracting Shot, Deterrence, Viper Sting, Scorpid Sting
			bars = { 200393, 200418, 200423, 200361 },   -- Hunter's Mark, Serpent Sting, Aspects, Trueshot Aura
			buffs = { 200396, 200357, 200358 },   -- Rapid Fire, Rapid Killing, Rapid Recuperation
		},
		bmpvp = {
			essential = { 200363, 200417, 200394, 200349, 200395, 200354, 200362, 200424, 200410 },   -- Arcane Shot, Serpent Sting, Multi-Shot, Bestial Wrath, Rapid Fire, Summon Hawk, Aimed Shot, Raptor Strike, Mongoose Bite
			utility = { 200351, 200359, 200390, 200404, 200407, 200419, 200421, 200401, 200403, 200413, 200392 },   -- Intimidation, Scatter Shot, Concussive Shot, Freezing Trap, Frost Trap, Viper Sting, Scorpid Sting, Disengage, Feign Death, Deterrence, Distracting Shot
			bars = { 200393, 200418, 200423 },   -- Hunter's Mark, Serpent Sting, Aspects
			buffs = { 200350, 200356, 200414, 200396 },   -- Bestial Wrath, Frenzy, Deterrence, Rapid Fire
		},
	},
	MAGE = {
		frost = {
			essential = { 199223, 199186, 199188, 199328, 199327, 199329 },   -- Cone of Cold, Fire Blast, Blast Wave, Presence of Mind, Arcane Power, Combustion
			utility = { 199235, 199256, 199185, 199264, 199253, 199255, 199265, 199343, 199243, 199199 },   -- Frost Nova, Ice Barrier, Blink, Counterspell, Ice Block, Cold Snap, Evocation, Mana Gems, Frost Ward, Fire Ward
			bars = { 199260, 199320, 199266, 199288, 199349 },   -- Ice Barrier, Ice Armor, Frost Armor, Mage Armor, Arcane Intellect
			buffs = { 199271, 199254, 199291, 199248, 199212 },   -- Fingers of Frost, Ice Block, Mana Shield, Frost Ward, Fire Ward
		},
		fire = {
			essential = { 199186, 199188, 199329, 199223, 199328, 199327 },   -- Fire Blast, Blast Wave, Combustion, Cone of Cold, Presence of Mind, Arcane Power
			utility = { 199235, 199185, 199264, 199253, 199265, 199343, 199199, 199243, 199256, 199255 },   -- Frost Nova, Blink, Counterspell, Ice Block, Evocation, Mana Gems, Fire Ward, Frost Ward, Ice Barrier, Cold Snap
			bars = { 199187, 199206, 199288, 199320, 199266, 199349 },   -- Combustion, Ignite, Mage Armor, Ice Armor, Frost Armor, Arcane Intellect
			buffs = { 199184, 199324, 199316, 199212, 199291, 199254 },   -- Heating Up, Impact, Improved Scorch, Fire Ward, Mana Shield, Ice Block
		},
		arcane = {
			essential = { 199327, 199328, 199186, 199223, 199188, 199329 },   -- Arcane Power, Presence of Mind, Fire Blast, Cone of Cold, Blast Wave, Combustion
			utility = { 199235, 199185, 199264, 199265, 199343, 199253, 199256, 199255, 199199, 199243 },   -- Frost Nova, Blink, Counterspell, Evocation, Mana Gems, Ice Block, Ice Barrier, Cold Snap, Fire Ward, Frost Ward
			bars = { 199342, 199288, 199320, 199266, 199349 },   -- Arcane Blast, Mage Armor, Ice Armor, Frost Armor, Arcane Intellect
			buffs = { 199273, 199270, 199234, 199233, 199291, 199254 },   -- Missile Barrage, Arcane Concentration, Arcane Power, Presence of Mind, Mana Shield, Ice Block
		},
		frostaoe = {
			essential = { 199223, 199186, 199188, 199328, 199327, 199329 },   -- Cone of Cold, Fire Blast, Blast Wave, Presence of Mind, Arcane Power, Combustion
			utility = { 199235, 199256, 199185, 199255, 199253, 199265, 199343, 199264, 199243, 199199 },   -- Frost Nova, Ice Barrier, Blink, Cold Snap, Ice Block, Evocation, Mana Gems, Counterspell, Frost Ward, Fire Ward
			bars = { 199260, 199320, 199266, 199288, 199349 },   -- Ice Barrier, Ice Armor, Frost Armor, Mage Armor, Arcane Intellect
			buffs = { 199325, 199271, 199254, 199291, 199248 },   -- Improved Blizzard, Fingers of Frost, Ice Block, Mana Shield, Frost Ward
		},
		frostpvp = {
			essential = { 199223, 199186, 199188, 199328, 199327, 199329 },   -- Cone of Cold, Fire Blast, Blast Wave, Presence of Mind, Arcane Power, Combustion
			utility = { 199235, 199264, 199185, 199253, 199256, 199255, 199265, 199343, 199243, 199199 },   -- Frost Nova, Counterspell, Blink, Ice Block, Ice Barrier, Cold Snap, Evocation, Mana Gems, Frost Ward, Fire Ward
			bars = { 199260, 199320, 199266, 199288, 199344 },   -- Ice Barrier, Ice Armor, Frost Armor, Mage Armor, Polymorph
			buffs = { 199271, 199254, 199291, 199248, 199212 },   -- Fingers of Frost, Ice Block, Mana Shield, Frost Ward, Fire Ward
		},
	},
	PALADIN = {
		ret = {
			essential = { 200265, 200301, 200302, 200300, 200303, 200293 },   -- Judgement, Exorcism, Hammer of Wrath, Consecration, Holy Wrath, Swift Judgement
			utility = { 200287, 200267, 200284, 200294, 200274, 200276, 200304, 200278, 200282 },   -- Hammer of Justice, Repentance, Divine Protection, Templar's Bulwark, Blessing of Freedom, Blessing of Protection, Lay on Hands, Blessing of Sacrifice, Divine Intervention
			bars = { 200340, 200215, 200379, 200382 },   -- Seals, Blessing of Might, Judgement of the Crusader, Judgement of Wisdom
			buffs = { 200385, 200269, 200341, 200283, 200295 },   -- Vengeance, Vindication, Unsealed Wrath, Divine Protection, Templar's Bulwark
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
		holy = {
			essential = { 200309, 200307, 200265, 200300, 200301, 200302, 200303 },   -- Holy Shock, Light's Vigil, Judgement, Consecration, Exorcism, Hammer of Wrath, Holy Wrath
			utility = { 200386, 200304, 200276, 200284, 200294, 200274, 200278, 200287, 200282 },   -- Divine Favor, Lay on Hands, Blessing of Protection, Divine Protection, Templar's Bulwark, Blessing of Freedom, Blessing of Sacrifice, Hammer of Justice, Divine Intervention
			bars = { 200340, 200299, 200380, 200382 },   -- Seals, Blessing of Wisdom, Judgement of Light, Judgement of Wisdom
			buffs = { 200310, 200387, 200389, 200283 },   -- Infusion of Light, Divine Favor, Light's Vigil, Divine Protection
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
		prot = {
			essential = { 200297, 200300, 200265, 200301, 200302, 200303, 200293 },   -- Holy Shield, Consecration, Judgement, Exorcism, Hammer of Wrath, Holy Wrath, Swift Judgement
			utility = { 200294, 200287, 200284, 200304, 200276, 200274, 200278, 200306, 200282 },   -- Templar's Bulwark, Hammer of Justice, Divine Protection, Lay on Hands, Blessing of Protection, Blessing of Freedom, Blessing of Sacrifice, Turn Undead, Divine Intervention
			bars = { 200289, 200296, 200340, 200273 },   -- Righteous Fury, Holy Shield, Seals, Blessing of Kings
			buffs = { 200388, 200291, 200295, 200283 },   -- Redoubt, Reckoning, Templar's Bulwark, Divine Protection
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
		retpvp = {
			essential = { 200265, 200301, 200302, 200309, 200300, 200293 },   -- Judgement, Exorcism, Hammer of Wrath, Holy Shock, Consecration, Swift Judgement
			utility = { 200287, 200267, 200274, 200284, 200276, 200294, 200304, 200278, 200282 },   -- Hammer of Justice, Repentance, Blessing of Freedom, Divine Protection, Blessing of Protection, Templar's Bulwark, Lay on Hands, Blessing of Sacrifice, Divine Intervention
			bars = { 200340, 200215, 200379, 200288 },   -- Seals, Blessing of Might, Judgement of the Crusader, Hammer of Justice
			buffs = { 200385, 200341, 200283, 200272, 200269 },   -- Vengeance, Unsealed Wrath, Divine Protection, Blessing of Freedom, Vindication
			hideCooldowns = { 200339 },   -- Seals
			hideAuras = { 200281, 200266, 200280, 200290, 200286, 200285 },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		},
	},
	PRIEST = {
		shadow = {
			essential = { 199954, 199980, 199930, 200004, 200028, 199891, 200018, 199885 },   -- Mind Blast, Shadow Word: Pain, Devouring Plague, Shadow Word: Death, Power Word: Shield, Holy Fire, Penance, Prayer of Mending
			utility = { 199972, 200001, 199942, 199998, 200054, 199883, 200056, 200048 },   -- Psychic Scream, Silence, Fade, Vampiric Embrace, Inner Focus, Fear Ward, Power Infusion, Shackle Undead
			bars = { 199988, 199936, 199999, 200012 },   -- Shadow Word: Pain, Devouring Plague, Vampiric Embrace, Inner Fire
			buffs = { 200003, 199997, 199996, 200000, 200047, 200059 },   -- Shadowform, Spirit Tap, Blackout, Shadow Weaving, Power Word: Shield, Weakened Soul
		},
		wand = {
			essential = { 200028, 199980, 199954, 200018, 199891, 200004, 199930, 199885 },   -- Power Word: Shield, Shadow Word: Pain, Mind Blast, Penance, Holy Fire, Shadow Word: Death, Devouring Plague, Prayer of Mending
			utility = { 199972, 199942, 200054, 200056, 199883, 200001, 199998, 200048 },   -- Psychic Scream, Fade, Inner Focus, Power Infusion, Fear Ward, Silence, Vampiric Embrace, Shackle Undead
			bars = { 199988, 200047, 200012, 199907 },   -- Shadow Word: Pain, Power Word: Shield, Inner Fire, Renew
			buffs = { 199997, 200059, 200055, 200057, 200058 },   -- Spirit Tap, Weakened Soul, Inner Focus, Power Infusion, Divine Aegis
		},
		disc = {
			essential = { 200028, 200018, 199885, 199891, 199980, 199954, 200004, 199930 },   -- Power Word: Shield, Penance, Prayer of Mending, Holy Fire, Shadow Word: Pain, Mind Blast, Shadow Word: Death, Devouring Plague
			utility = { 200054, 200056, 199883, 199972, 199942, 200001, 199998, 200048 },   -- Inner Focus, Power Infusion, Fear Ward, Psychic Scream, Fade, Silence, Vampiric Embrace, Shackle Undead
			bars = { 200047, 199907, 199888, 200012 },   -- Power Word: Shield, Renew, Prayer of Mending, Inner Fire
			buffs = { 200055, 200057, 200058, 200059, 200060 },   -- Inner Focus, Power Infusion, Divine Aegis, Weakened Soul, Martyrdom
		},
		holy = {
			essential = { 199885, 200028, 199891, 200018, 199980, 199954, 200004 },   -- Prayer of Mending, Power Word: Shield, Holy Fire, Penance, Shadow Word: Pain, Mind Blast, Shadow Word: Death
			utility = { 200054, 199942, 199972, 199883, 200056, 200001, 199998, 200048 },   -- Inner Focus, Fade, Psychic Scream, Fear Ward, Power Infusion, Silence, Vampiric Embrace, Shackle Undead
			bars = { 199907, 199888, 200047, 200012 },   -- Renew, Prayer of Mending, Power Word: Shield, Inner Fire
			buffs = { 199929, 199927, 199928, 200055, 199926 },   -- Holy Purpose, Inspiration, Spirit of Redemption, Inner Focus, Blessed Recovery
		},
		shadowpvp = {
			essential = { 199954, 199980, 200004, 199930, 200028, 199891, 200018, 199885 },   -- Mind Blast, Shadow Word: Pain, Shadow Word: Death, Devouring Plague, Power Word: Shield, Holy Fire, Penance, Prayer of Mending
			utility = { 199972, 200001, 199942, 199883, 199998, 200054, 200056, 200048 },   -- Psychic Scream, Silence, Fade, Fear Ward, Vampiric Embrace, Inner Focus, Power Infusion, Shackle Undead
			bars = { 199988, 199999, 199936, 200047 },   -- Shadow Word: Pain, Vampiric Embrace, Devouring Plague, Power Word: Shield
			buffs = { 200003, 199996, 200047, 200059, 199884, 200060 },   -- Shadowform, Blackout, Power Word: Shield, Weakened Soul, Fear Ward, Martyrdom
		},
	},
	ROGUE = {
		combat = {
			essential = { 200552, 200249, 200166, 200226, 200167, 200236, 200246, 200244, 200251, 200238, 200239 },   -- Shank, Slice and Dice, Riposte, Blade Flurry, Adrenaline Rush, Ghostly Strike, Rupture, Expose Armor, Cold Blood, Premeditation, Preparation
			utility = { 200224, 200222, 200256, 200225, 200217, 200220, 200234, 200228, 200230 },   -- Kick, Gouge, Kidney Shot, Sprint, Evasion, Feint, Vanish, Blind, Distract
			bars = { 200248, 200227, 200219 },   -- Slice and Dice, Blade Flurry, Adrenaline Rush
			buffs = { 200255, 200218, 200216, 200250, 200235 },   -- Sprint, Evasion, Riposte, Remorseless Attacks, Vanish
		},
		assassination = {
			essential = { 200552, 200249, 200246, 200461, 200251, 200244, 200236, 200166, 200226, 200167, 200238, 200239 },   -- Shank, Slice and Dice, Rupture, Garrote, Cold Blood, Expose Armor, Ghostly Strike, Riposte, Blade Flurry, Adrenaline Rush, Premeditation, Preparation
			utility = { 200224, 200222, 200256, 200225, 200217, 200220, 200234, 200228, 200230 },   -- Kick, Gouge, Kidney Shot, Sprint, Evasion, Feint, Vanish, Blind, Distract
			bars = { 200248, 200247, 200242, 200254 },   -- Slice and Dice, Rupture, Garrote, Venom
			buffs = { 200254, 200252, 200250, 200255, 200218, 200235 },   -- Venom, Cold Blood, Remorseless Attacks, Sprint, Evasion, Vanish
		},
		subtlety = {
			essential = { 200552, 200553, 200249, 200236, 200238, 200239, 200246, 200251, 200244, 200166, 200226, 200167 },   -- Shank, Death Mark, Slice and Dice, Ghostly Strike, Premeditation, Preparation, Rupture, Cold Blood, Expose Armor, Riposte, Blade Flurry, Adrenaline Rush
			utility = { 200224, 200222, 200256, 200234, 200225, 200217, 200228, 200220, 200230 },   -- Kick, Gouge, Kidney Shot, Vanish, Sprint, Evasion, Blind, Feint, Distract
			bars = { 200248, 200554, 200240, 200247, 200242 },   -- Slice and Dice, Death Mark, Hemorrhage, Rupture, Garrote
			buffs = { 200556, 200250, 200255, 200218, 200235, 200233 },   -- Ghostly Strike, Remorseless Attacks, Sprint, Evasion, Vanish, Stealth
		},
		subpvp = {
			essential = { 200236, 200553, 200238, 200239, 200552, 200249, 200246, 200251, 200244, 200166 },   -- Ghostly Strike, Death Mark, Premeditation, Preparation, Shank, Slice and Dice, Rupture, Cold Blood, Expose Armor, Riposte
			utility = { 200224, 200256, 200222, 200228, 200234, 200225, 200217, 200220, 200230 },   -- Kick, Kidney Shot, Gouge, Blind, Vanish, Sprint, Evasion, Feint, Distract
			bars = { 200248, 200554, 200240, 200243, 200241 },   -- Slice and Dice, Death Mark, Hemorrhage, Kidney Shot, Cheap Shot
			buffs = { 200556, 200255, 200218, 200235, 200252, 200233 },   -- Ghostly Strike, Sprint, Evasion, Vanish, Cold Blood, Stealth
		},
	},
	SHAMAN = {
		enh = {
			essential = { 200315, 200323, 200324, 200325, 200312, 200520, 200322, 200367, 200478, 200336, 200332 },   -- Stormstrike, Earth Shock, Flame Shock, Frost Shock, Rage of the Farseer, Fire Nova, Chain Lightning, Searing Totem, Magma Totem, Nature's Swiftness, Riptide
			utility = { 200490, 200483, 200489, 200365, 200501 },   -- Earthbind Totem, Grounding Totem, Tremor Totem, Stoneclaw Totem, Totemic Call
			bars = { 200311, 200329 },   -- Lightning Shield, Flame Shock
			buffs = { 200321, 200313, 200320, 200331, 200264 },   -- Flurry, Rage of the Farseer, Improved Stormstrike, Elemental Focus, Ghost Wolf
		},
		ele = {
			essential = { 200324, 200322, 200323, 200325, 200520, 200336, 200367, 200478, 200315, 200312, 200332 },   -- Flame Shock, Chain Lightning, Earth Shock, Frost Shock, Fire Nova, Nature's Swiftness, Searing Totem, Magma Totem, Stormstrike, Rage of the Farseer, Riptide
			utility = { 200490, 200483, 200489, 200365, 200501 },   -- Earthbind Totem, Grounding Totem, Tremor Totem, Stoneclaw Totem, Totemic Call
			bars = { 200329, 200311, 200335 },   -- Flame Shock, Lightning Shield, Water Shield
			buffs = { 200331, 200521, 200337, 200503, 200264 },   -- Elemental Focus, Earthbound, Nature's Swiftness, Elemental Devastation, Ghost Wolf
		},
		resto = {
			essential = { 200332, 200336, 200322, 200323, 200324, 200325, 200520, 200367, 200315, 200312 },   -- Riptide, Nature's Swiftness, Chain Lightning, Earth Shock, Flame Shock, Frost Shock, Fire Nova, Searing Totem, Stormstrike, Rage of the Farseer
			utility = { 200506, 200501, 200490, 200483, 200489 },   -- Mana Tide Totem, Totemic Call, Earthbind Totem, Grounding Totem, Tremor Totem
			bars = { 200335, 200333, 200311 },   -- Water Shield, Riptide, Lightning Shield
			buffs = { 200337, 200338, 200264 },   -- Nature's Swiftness, Ancestral Healing, Ghost Wolf
		},
		tank = {
			essential = { 200315, 200323, 200324, 200325, 200312, 200520, 200322, 200367, 200478, 200336 },   -- Stormstrike, Earth Shock, Flame Shock, Frost Shock, Rage of the Farseer, Fire Nova, Chain Lightning, Searing Totem, Magma Totem, Nature's Swiftness
			utility = { 200490, 200483, 200489, 200365, 200501 },   -- Earthbind Totem, Grounding Totem, Tremor Totem, Stoneclaw Totem, Totemic Call
			bars = { 200311, 200329, 200335 },   -- Lightning Shield, Flame Shock, Water Shield
			buffs = { 200321, 200320, 200313, 200264 },   -- Flurry, Improved Stormstrike, Rage of the Farseer, Ghost Wolf
		},
		pvp = {
			essential = { 200315, 200323, 200325, 200324, 200312, 200520, 200336, 200322, 200367 },   -- Stormstrike, Earth Shock, Frost Shock, Flame Shock, Rage of the Farseer, Fire Nova, Nature's Swiftness, Chain Lightning, Searing Totem
			utility = { 200490, 200483, 200489, 200365, 200501 },   -- Earthbind Totem, Grounding Totem, Tremor Totem, Stoneclaw Totem, Totemic Call
			bars = { 200311, 200329, 200328 },   -- Lightning Shield, Flame Shock, Frost Shock
			buffs = { 200337, 200321, 200313, 200264 },   -- Nature's Swiftness, Flurry, Rage of the Farseer, Ghost Wolf
		},
	},
	WARLOCK = {
		aff = {
			essential = { 199769, 199871, 199839, 199797, 200526, 200524, 200525, 199791, 199825, 199813 },   -- Corruption, Curses, Siphon Life, Immolate, Bane of Agony, Bane of Doom, Bane of Havoc, Conflagrate, Shadowburn, Soul Fire
			utility = { 199778, 199787, 199743, 199818, 199719, 199724, 199739 },   -- Death Coil, Howl of Terror, Shadow Ward, Amplify Curse, Healthstone, Create Soulstone, Inferno
			bars = { 199762, 199777, 199776, 199832, 199805, 199731, 199729 },   -- Corruption, Bane of Agony, Curses, Siphon Life, Immolate, Demon Armor, Demon Skin
			buffs = { 199820, 199817, 199819, 199740, 199869 },   -- Nightfall, Soul Harvest, Amplify Curse, Shadow Ward, Shadow
		},
		demo = {
			essential = { 199769, 199797, 199871, 200526, 200524, 200525, 199813, 199839, 199791, 199825 },   -- Corruption, Immolate, Curses, Bane of Agony, Bane of Doom, Bane of Havoc, Soul Fire, Siphon Life, Conflagrate, Shadowburn
			utility = { 199778, 199787, 199743, 199719, 199724, 199818, 199739 },   -- Death Coil, Howl of Terror, Shadow Ward, Healthstone, Create Soulstone, Amplify Curse, Inferno
			bars = { 199762, 199805, 199777, 199776, 199731, 199729, 199823 },   -- Corruption, Immolate, Bane of Agony, Curses, Demon Armor, Demon Skin, Soul Link
			buffs = { 199821, 199822, 199740, 199820, 199869, 199831 },   -- Demonic Sacrifice, Decimation, Shadow Ward, Nightfall, Shadow, Flame
		},
		destro = {
			essential = { 199797, 199791, 199825, 199813, 199769, 199871, 200526, 200524, 200525, 199839 },   -- Immolate, Conflagrate, Shadowburn, Soul Fire, Corruption, Curses, Bane of Agony, Bane of Doom, Bane of Havoc, Siphon Life
			utility = { 199778, 199787, 199743, 199719, 199724, 199818, 199739 },   -- Death Coil, Howl of Terror, Shadow Ward, Healthstone, Create Soulstone, Amplify Curse, Inferno
			bars = { 199805, 199762, 199777, 199776, 199731, 199729 },   -- Immolate, Corruption, Bane of Agony, Curses, Demon Armor, Demon Skin
			buffs = { 199822, 199840, 199824, 199831, 199869, 199740 },   -- Decimation, Improved Shadow Bolt, Aftermath, Flame, Shadow, Shadow Ward
		},
		demopvp = {
			essential = { 199769, 199871, 199797, 200526, 200524, 200525, 199839, 199825, 199791, 199813 },   -- Corruption, Curses, Immolate, Bane of Agony, Bane of Doom, Bane of Havoc, Siphon Life, Shadowburn, Conflagrate, Soul Fire
			utility = { 199778, 199787, 199743, 199818, 199719, 199724, 199739 },   -- Death Coil, Howl of Terror, Shadow Ward, Amplify Curse, Healthstone, Create Soulstone, Inferno
			bars = { 199762, 199776, 199777, 199832, 199784, 199731, 199823 },   -- Corruption, Curses, Bane of Agony, Siphon Life, Fear, Demon Armor, Soul Link
			buffs = { 199820, 199740, 199819, 199823, 199869 },   -- Nightfall, Shadow Ward, Amplify Curse, Soul Link, Shadow
		},
	},
	WARRIOR = {
		arms = {
			essential = { 199585, 199557, 199709, 199593, 199859, 199700, 199598, 199696, 199582, 199867, 199583, 199607 },   -- Mortal Strike, Overpower, Execute, Slam, Rend, Heroic Strike, Whirlwind, Sweeping Strikes, Thunder Clap, Cleave, Spearing Strike, Death Wish
			utility = { 199625, 199633, 199643, 199584, 199649, 199631, 199641, 199668, 199609, 199611, 199610 },   -- Charge, Intercept, Pummel, Victory Rush, Bloodrage, Berserker Rage, Intimidating Shout, Disarm, Retaliation, Recklessness, Shield Wall
			bars = { 199688, 199678, 199656, 199697 },   -- Battle Shout, Sunder Armor, Rend, Sweeping Strikes
			buffs = { 199695, 199646, 199608, 199614, 199612 },   -- Bloodthrill, Enrage, Death Wish, Recklessness, Retaliation
			hideAuras = { 199716 },   -- Stances
		},
		fury = {
			essential = { 199599, 199598, 199709, 199700, 199867, 199557, 199593, 199607, 199583 },   -- Bloodthirst, Whirlwind, Execute, Heroic Strike, Cleave, Overpower, Slam, Death Wish, Spearing Strike
			utility = { 199625, 199633, 199643, 199631, 199649, 199584, 199641, 199668, 199611, 199609, 199610 },   -- Charge, Intercept, Pummel, Berserker Rage, Bloodrage, Victory Rush, Intimidating Shout, Disarm, Recklessness, Retaliation, Shield Wall
			bars = { 199688, 199678, 199608 },   -- Battle Shout, Sunder Armor, Death Wish
			buffs = { 199645, 199646, 199632, 199614, 199647 },   -- Flurry, Enrage, Berserker Rage, Recklessness, Blood Craze
			hideAuras = { 199716 },   -- Stances
		},
		protsolo = {
			essential = { 199621, 199615, 199683, 199700, 199582, 199709, 199557, 199859, 199867, 199698 },   -- Shield Slam, Revenge, Sunder Armor, Heroic Strike, Thunder Clap, Execute, Overpower, Rend, Cleave, Concussion Blow
			utility = { 199861, 199650, 199625, 199714, 199649, 199584, 199668, 199558, 199653, 199610, 199639 },   -- Shield Block, Shield Bash, Charge, Taunt, Bloodrage, Victory Rush, Disarm, Mocking Blow, Last Stand, Shield Wall, Challenging Shout
			bars = { 199688, 199862, 199678, 199559, 199671 },   -- Battle Shout, Shield Block, Sunder Armor, Thunder Clap, Demoralizing Shout
			buffs = { 199654, 199613, 199646 },   -- Last Stand, Shield Wall, Enrage
			hideAuras = { 199716 },   -- Stances
		},
		prot = {
			essential = { 199621, 199615, 199683, 199700, 199582, 199867, 199698, 199709 },   -- Shield Slam, Revenge, Sunder Armor, Heroic Strike, Thunder Clap, Cleave, Concussion Blow, Execute
			utility = { 199714, 199861, 199650, 199558, 199625, 199633, 199649, 199668, 199639, 199653, 199610 },   -- Taunt, Shield Block, Shield Bash, Mocking Blow, Charge, Intercept, Bloodrage, Disarm, Challenging Shout, Last Stand, Shield Wall
			bars = { 199678, 199559, 199671, 199688, 199862 },   -- Sunder Armor, Thunder Clap, Demoralizing Shout, Battle Shout, Shield Block
			buffs = { 199654, 199613, 199646 },   -- Last Stand, Shield Wall, Enrage
			hideAuras = { 199716 },   -- Stances
		},
		armspvp = {
			essential = { 199585, 199557, 199709, 199593, 199859, 199700, 199598, 199696, 199607 },   -- Mortal Strike, Overpower, Execute, Slam, Rend, Heroic Strike, Whirlwind, Sweeping Strikes, Death Wish
			utility = { 199625, 199633, 199643, 199650, 199641, 199668, 199631, 199649, 199584, 199609, 199611, 199610 },   -- Charge, Intercept, Pummel, Shield Bash, Intimidating Shout, Disarm, Berserker Rage, Bloodrage, Victory Rush, Retaliation, Recklessness, Shield Wall
			bars = { 199688, 199656, 199664 },   -- Battle Shout, Rend, Hamstring
			buffs = { 199632, 199608, 199614, 199612, 199695 },   -- Berserker Rage, Death Wish, Recklessness, Retaliation, Bloodthrill
			hideAuras = { 199716 },   -- Stances
		},
	},
}
