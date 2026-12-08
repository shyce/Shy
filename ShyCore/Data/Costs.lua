-- Generated file. Do not edit by hand.
-- The ability whose cost is marked on your power bar, by class and power. spells: every rank by key, lowest
-- first, of those to pick from. default and each build's list are in order: the first you know is marked.
Shy.CostKeys = {
	DRUID = {
		MANA = {
			spells = {
				regrowth = { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 },   -- Regrowth
				healingTouch = { 5185, 5186, 5187, 5188, 5189, 6778, 8903, 9758, 9888, 9889, 25297 },   -- Healing Touch
				starfire = { 2912, 8949, 8950, 8951, 9875, 9876, 25298 },   -- Starfire
				wrath = { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 },   -- Wrath
				moonfire = { 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 },   -- Moonfire
				rejuvenation = { 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 },   -- Rejuvenation
				insectSwarm = { 5570, 24974, 24975, 24976, 24977 },   -- Insect Swarm
				hurricane = { 16914, 17401, 17402 },   -- Hurricane
				wildGrowth = { 408120, 1238214, 1238215 },   -- Wild Growth
				entanglingRoots = { 339, 1062, 5195, 5196, 9852, 9853 },   -- Entangling Roots
				catForm = { 768 },   -- Cat Form
				direBearForm = { 9634 },   -- Dire Bear Form
				bearForm = { 5487 },   -- Bear Form
			},
			default = { "regrowth", "healingTouch" },
			builds = {
				balance = { "starfire", "wrath" },
			},
		},
		RAGE = {
			spells = {
				primalBite = { 407995, 1238069, 1238070 },   -- Primal Bite
				maul = { 6807, 6808, 6809, 8972, 9745, 9880, 9881 },   -- Maul
				swipe = { 779, 780, 769, 9754, 9908 },   -- Swipe
				lacerate = { 1328617, 1328616, 414644, 1235826, 1235827 },   -- Lacerate
				demoralizingRoar = { 99, 1735, 9490, 9747, 9898 },   -- Demoralizing Roar
				bash = { 5211, 6798, 8983 },   -- Bash
			},
			default = { "primalBite", "maul" },
		},
		ENERGY = {
			spells = {
				ferociousBite = { 1328618, 22568, 22827, 22828, 22829, 31018 },   -- Ferocious Bite
				rip = { 1079, 9492, 9493, 9752, 9894, 9896 },   -- Rip
				claw = { 1082, 3029, 5201, 9849, 9850 },   -- Claw
				shred = { 5221, 6800, 8992, 9829, 9830 },   -- Shred
				rake = { 1822, 1823, 1824, 9904 },   -- Rake
				ravage = { 6785, 6787, 9866, 9867 },   -- Ravage
				pounce = { 9005, 9823, 9827 },   -- Pounce
				cower = { 8998, 9000, 9892 },   -- Cower
			},
			default = { "ferociousBite", "rip", "claw" },
		},
	},
	HUNTER = {
		MANA = {
			spells = {
				aimedShot = { 19434, 20900, 20901, 20902, 20903, 20904 },   -- Aimed Shot
				arcaneShot = { 3044, 14281, 14282, 14283, 14284, 14285, 14286, 14287 },   -- Arcane Shot
				raptorStrike = { 415335, 415336, 415337, 415338, 415340, 415341, 415342, 415343, 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266 },   -- Raptor Strike
				multiShot = { 2643 },   -- Multi-Shot
				serpentSting = { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295 },   -- Serpent Sting
				mongooseBite = { 1495, 14269, 14270, 14271 },   -- Mongoose Bite
				wingClip = { 2974, 14267, 14268 },   -- Wing Clip
				concussiveShot = { 5116 },   -- Concussive Shot
				mendPet = { 136, 3111, 3661, 3662, 13542, 13543, 13544 },   -- Mend Pet
				sniperShot = { 1310687, 1310785, 1310786 },   -- Sniper Shot
				volley = { 1510, 14294, 14295 },   -- Volley
			},
			default = { "aimedShot", "arcaneShot", "raptorStrike" },
			builds = {
				survival = { "raptorStrike" },
			},
		},
	},
	MAGE = {
		MANA = {
			spells = {
				frostbolt = { 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304 },   -- Frostbolt
				fireball = { 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306 },   -- Fireball
				arcaneBlast = { 400574, 1239696, 1239697, 1239699, 1239700 },   -- Arcane Blast
				arcaneMissiles = { 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345 },   -- Arcane Missiles
				blizzard = { 10, 6141, 8427, 10185, 10186, 10187 },   -- Blizzard
				pyroblast = { 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809 },   -- Pyroblast
				scorch = { 2948, 8444, 8445, 8446, 10205, 10206, 10207 },   -- Scorch
				fireBlast = { 400618, 400619, 400616, 400620, 400621, 400622, 400623, 2136, 2137, 2138, 8412, 8413, 10197, 10199 },   -- Fire Blast
				frostNova = { 122, 865, 6131, 10230 },   -- Frost Nova
				coneOfCold = { 120, 8492, 10159, 10160, 10161 },   -- Cone of Cold
				arcaneExplosion = { 1449, 8437, 8438, 8439, 10201, 10202 },   -- Arcane Explosion
				flamestrike = { 2120, 2121, 8422, 8423, 10215, 10216 },   -- Flamestrike
				polymorph = { 118, 12824, 12825, 12826, 28271, 28272 },   -- Polymorph
				blink = { 1953 },   -- Blink
				counterspell = { 2139 },   -- Counterspell
			},
			default = { "frostbolt", "fireball" },
			builds = {
				arcane = { "arcaneBlast", "arcaneMissiles", "fireball" },
				fire = { "fireball" },
				frostaoe = { "blizzard", "frostbolt", "fireball" },
			},
		},
	},
	PALADIN = {
		MANA = {
			spells = {
				holyLight = { 635, 639, 647, 1026, 1042, 3472, 10328, 10329, 25292 },   -- Holy Light
				consecration = { 26573, 20116, 20922, 20923, 20924 },   -- Consecration
				flashOfLight = { 19750, 19939, 19940, 19941, 19942, 19943 },   -- Flash of Light
				holyShock = { 1311606, 20473, 20929, 20930 },   -- Holy Shock
				exorcism = { 415068, 415069, 415070, 415071, 415072, 415073, 879, 5614, 5615, 10312, 10313, 10314 },   -- Exorcism
				judgement = { 20271 },   -- Judgement
				hammerOfJustice = { 853, 5588, 5589, 10308 },   -- Hammer of Justice
				hammerOfWrath = { 24275, 24274, 24239 },   -- Hammer of Wrath
				holyWrath = { 2812, 10318 },   -- Holy Wrath
			},
			default = { "holyLight" },
			builds = {
				prot = { "consecration", "holyLight" },
			},
		},
	},
	PRIEST = {
		MANA = {
			spells = {
				mindBlast = { 8092, 8102, 8103, 8104, 8105, 8106, 10945, 10946, 10947 },   -- Mind Blast
				smite = { 585, 591, 598, 984, 1004, 6060, 10933, 10934 },   -- Smite
				penance = { 402174, 1240720, 1240721, 1316995 },   -- Penance
				flashHeal = { 2061, 9472, 9473, 9474, 10915, 10916, 10917 },   -- Flash Heal
				heal = { 2054, 2055, 6063, 6064 },   -- Heal
				lesserHeal = { 2050, 2052, 2053 },   -- Lesser Heal
				powerWordShield = { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 },   -- Power Word: Shield
				shadowWordPain = { 589, 594, 970, 992, 2767, 10892, 10893, 10894 },   -- Shadow Word: Pain
				mindFlay = { 15407, 17311, 17312, 17313, 17314, 18807 },   -- Mind Flay
				renew = { 425268, 425269, 425270, 425271, 425272, 425273, 425274, 425275, 425276, 425277, 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315 },   -- Renew
				greaterHeal = { 2060, 10963, 10964, 10965, 25314 },   -- Greater Heal
				prayerOfHealing = { 596, 996, 10960, 10961, 25316 },   -- Prayer of Healing
				holyFire = { 14914, 15262, 15263, 15264, 15265, 15266, 15267, 15261 },   -- Holy Fire
				psychicScream = { 8122, 8124, 10888, 10890 },   -- Psychic Scream
				dispelMagic = { 527, 988 },   -- Dispel Magic
			},
			default = { "mindBlast", "smite" },
			builds = {
				disc = { "penance", "flashHeal", "heal", "lesserHeal" },
				holy = { "flashHeal", "heal", "lesserHeal" },
				wand = { "powerWordShield", "smite" },
			},
		},
	},
	ROGUE = {
		ENERGY = {
			spells = {
				eviscerate = { 2098, 6760, 6761, 6762, 8623, 8624, 11299, 11300, 31016 },   -- Eviscerate
				sinisterStrike = { 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294 },   -- Sinister Strike
				backstab = { 53, 2589, 2590, 2591, 8721, 11279, 11280, 11281, 25300 },   -- Backstab
				hemorrhage = { 16511 },   -- Hemorrhage
				sliceAndDice = { 5171, 6774 },   -- Slice and Dice
				rupture = { 1943, 8639, 8640, 11273, 11274, 11275 },   -- Rupture
				kidneyShot = { 408, 8643 },   -- Kidney Shot
				deathMark = { 1316709, 1325756, 1325757, 1325758 },   -- Death Mark
				kick = { 1766, 1767, 1768, 1769 },   -- Kick
				gouge = { 1776, 1777, 8629, 11285, 11286 },   -- Gouge
			},
			default = { "eviscerate" },
		},
	},
	SHAMAN = {
		MANA = {
			spells = {
				earthShock = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 },   -- Earth Shock
				lightningBolt = { 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208 },   -- Lightning Bolt
				healingWave = { 331, 332, 547, 913, 939, 959, 8005, 10395, 10396, 25357 },   -- Healing Wave
				lesserHealingWave = { 8004, 8008, 8010, 10466, 10467, 10468 },   -- Lesser Healing Wave
				chainHeal = { 1064, 10622, 10623 },   -- Chain Heal
				chainLightning = { 421, 930, 2860, 10605 },   -- Chain Lightning
				flameShock = { 8050, 8052, 8053, 10447, 10448, 29228 },   -- Flame Shock
				frostShock = { 8056, 8058, 10472, 10473 },   -- Frost Shock
				stormstrike = { 17364 },   -- Stormstrike
				purge = { 370, 8012 },   -- Purge
				magmaTotem = { 8190, 10585, 10586, 10587 },   -- Magma Totem
				searingTotem = { 3599, 6363, 6364, 6365, 10437, 10438 },   -- Searing Totem
			},
			default = { "earthShock", "lightningBolt" },
			builds = {
				ele = { "lightningBolt" },
				resto = { "healingWave" },
			},
		},
	},
	WARLOCK = {
		MANA = {
			spells = {
				shadowBolt = { 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307 },   -- Shadow Bolt
				drainLife = { 403677, 403685, 403686, 403687, 403688, 403689, 689, 699, 709, 7651, 11699, 11700 },   -- Drain Life
				corruption = { 172, 6222, 6223, 7648, 11671, 11672, 25311 },   -- Corruption
				searingPain = { 5676, 17919, 17920, 17921, 17922, 17923 },   -- Searing Pain
				incinerate = { 412758, 1293812, 1293813 },   -- Incinerate
				immolate = { 348, 707, 1094, 2941, 11665, 11667, 11668, 25309 },   -- Immolate
				conflagrate = { 1293817, 1293818, 17962, 18930, 18931, 18932 },   -- Conflagrate
				shadowburn = { 17877, 18867, 18868, 18869, 18870, 18871 },   -- Shadowburn
				soulFire = { 6353, 17924 },   -- Soul Fire
				fear = { 5782, 6213, 6215 },   -- Fear
				deathCoil = { 6789, 17925, 17926 },   -- Death Coil
				howlOfTerror = { 5484, 17928 },   -- Howl of Terror
				rainOfFire = { 5740, 6219, 11677, 11678 },   -- Rain of Fire
			},
			default = { "shadowBolt" },
			builds = {
				aff = { "drainLife", "corruption", "shadowBolt" },
				demo = { "searingPain", "shadowBolt" },
				destro = { "incinerate", "shadowBolt" },
			},
		},
	},
	WARRIOR = {
		RAGE = {
			spells = {
				mortalStrike = { 12294, 21551, 21552, 21553 },   -- Mortal Strike
				bloodthirst = { 23881, 23892, 23893, 23894 },   -- Bloodthirst
				shieldSlam = { 23922, 23923, 23924, 23925 },   -- Shield Slam
				heroicStrike = { 78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286 },   -- Heroic Strike
				sunderArmor = { 7386, 7405, 8380, 11596, 11597 },   -- Sunder Armor
				slam = { 1240193, 1464, 8820, 11604, 11605 },   -- Slam
				whirlwind = { 1680 },   -- Whirlwind
				cleave = { 845, 7369, 11608, 11609, 20569 },   -- Cleave
				execute = { 20647, 5308, 20658, 20660, 20661, 20662 },   -- Execute
				revenge = { 6572, 6574, 7379, 11600, 11601, 25288 },   -- Revenge
				thunderClap = { 6343, 8198, 8204, 8205, 11580, 11581 },   -- Thunder Clap
				rend = { 772, 6546, 6547, 6548, 11572, 11573, 11574 },   -- Rend
				hamstring = { 1715, 7372, 7373 },   -- Hamstring
				pummel = { 6552, 6554 },   -- Pummel
			},
			default = { "mortalStrike", "bloodthirst", "shieldSlam", "heroicStrike" },
			builds = {
				prot = { "shieldSlam", "sunderArmor", "heroicStrike" },
			},
		},
	},
}
