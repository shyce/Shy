-- Generated file. Do not edit by hand.
-- What each class keeps up on itself, as the game's own data has it. own: lasting self buffs, the ones that
-- take each other's place as one, the one that leads first, each with the level it comes at. imbues, pets:
-- a shaman's weapon spells, a hunter's and a warlock's pets. coats, poisons: what goes on a weapon, by item
-- (the level it's used from; fits: the weapon kinds it takes, 0 for any). feasts: food that leaves a buff,
-- and the buff. auras: every aura a class's spells put up, a name a row, every rank.
local _, ns = ...

ns.Upkeep = {
	own = {
		{ key = "righteousFury", class = "PALADIN", spells = { 25780 }, levels = { 10 } },   -- Righteous Fury
		{ key = "paladinAura", class = "PALADIN", spells = { 465, 7294, 19746, 19876, 19888, 19891 }, levels = { 1, 16, 22, 28, 32, 36 } },   -- Devotion Aura, Retribution Aura, Concentration Aura, Shadow Resistance Aura, Frost Resistance Aura, Fire Resistance Aura
		{ key = "seal", class = "PALADIN", spells = { 20154, 20375, 21082, 1311649, 20164, 20165, 20166, 407798 }, levels = { 1, 20, 6, 10, 22, 30, 38, 1 }, brief = true },   -- Seal of Righteousness, Seal of Command, Seal of the Crusader, Seal of Fury, Seal of Justice, Seal of Light, Seal of Wisdom, Seal of Martyrdom
		{ key = "innerFire", class = "PRIEST", spells = { 588 }, levels = { 12 } },   -- Inner Fire
		{ key = "shadowguard", class = "PRIEST", spells = { 18137 }, levels = { 20 }, off = true },   -- Shadowguard
		{ key = "touchOfWeakness", class = "PRIEST", spells = { 2652 }, levels = { 10 }, off = true },   -- Touch of Weakness
		{ key = "mageArmor", class = "MAGE", spells = { 6117, 7302, 168 }, levels = { 34, 30, 1 } },   -- Mage Armor, Ice Armor, Frost Armor
		{ key = "demonArmor", class = "WARLOCK", spells = { 403619, 706, 687 }, levels = { 1, 20, 1 } },   -- Fel Armor, Demon Armor, Demon Skin
		{ key = "lightningShield", class = "SHAMAN", spells = { 408510, 324 }, levels = { 20, 8 } },   -- Water Shield, Lightning Shield
		{ key = "hunterAspect", class = "HUNTER", spells = { 13165, 13163, 469145, 415423, 5118, 13159, 13161, 20043, 409580 }, levels = { 10, 4, 60, 1, 20, 40, 30, 46, 1 }, leads = 4 },   -- Aspect of the Hawk, Aspect of the Monkey, Aspect of the Falcon, Aspect of the Viper, Aspect of the Cheetah, Aspect of the Pack, Aspect of the Beast, Aspect of the Wild, Heart of the Lion
		{ key = "trueshotAura", class = "HUNTER", spells = { 1299346 }, levels = { 25 }, shared = true },   -- Trueshot Aura
	},
	imbues = { spells = { 8232, 8024, 8017, 8033 }, levels = { 30, 10, 1, 20 },   -- Windfury Weapon, Flametongue Weapon, Rockbiter Weapon, Frostbrand Weapon
		ranks = { [8017] = 3, [8018] = 3, [8019] = 3, [8024] = 2, [8027] = 2, [8030] = 2, [8033] = 4, [8038] = 4, [8232] = 1, [8235] = 1, [10399] = 3, [10456] = 4, [10486] = 1, [16314] = 3, [16315] = 3, [16316] = 3, [16339] = 2, [16341] = 2, [16342] = 2, [16355] = 4, [16356] = 4, [16362] = 1 } },
	pets = {
		HUNTER = { call = 883, revive = 982, feed = 6991, level = 10 },   -- Call Pet, Revive Pet, Feed Pet
		WARLOCK = { summons = { 697, 688, 712, 713, 691 }, levels = { 10, 1, 20, 20, 30 },   -- Summon Voidwalker, Summon Imp, Summon Succubus, Summon Incubus, Summon Felhunter
			given = { 18789, 18791, 18790, 18792 } },   -- Burning Shadow, Touch of Fire, Fel Stamina, Fel Energy
	},
	coats = {
		[2862] = { level = 1, fits = 33219 },   -- Rough Sharpening Stone
		[2863] = { level = 5, fits = 33219 },   -- Coarse Sharpening Stone
		[2871] = { level = 15, fits = 33219 },   -- Heavy Sharpening Stone
		[3239] = { level = 1, fits = 9264 },   -- Rough Weightstone
		[3240] = { level = 5, fits = 9264 },   -- Coarse Weightstone
		[3241] = { level = 15, fits = 9264 },   -- Heavy Weightstone
		[3824] = { level = 24, fits = 173555 },   -- Shadow Oil
		[3829] = { level = 30, fits = 173555 },   -- Frost Oil
		[7964] = { level = 25, fits = 33219 },   -- Solid Sharpening Stone
		[7965] = { level = 25, fits = 9264 },   -- Solid Weightstone
		[12404] = { level = 35, fits = 33219 },   -- Dense Sharpening Stone
		[12643] = { level = 35, fits = 9264 },   -- Dense Weightstone
		[18262] = { level = 50, fits = 42483 },   -- Elemental Sharpening Stone
		[20744] = { level = 5, fits = 0 },   -- Minor Wizard Oil
		[20745] = { level = 20, fits = 0 },   -- Minor Mana Oil
		[20746] = { level = 30, fits = 0 },   -- Lesser Wizard Oil
		[20747] = { level = 40, fits = 0 },   -- Lesser Mana Oil
		[20748] = { level = 45, fits = 0 },   -- Brilliant Mana Oil
		[20749] = { level = 45, fits = 0 },   -- Brilliant Wizard Oil
		[20750] = { level = 40, fits = 0 },   -- Wizard Oil
		[23122] = { level = 50, fits = 1097203 },   -- Consecrated Sharpening Stone
		[23123] = { level = 50, fits = 0 },   -- Blessed Wizard Oil
		[211845] = { level = 0, fits = 42483 },   -- Blackfathom Sharpening Stone
		[287978] = { level = 1, fits = 33219 },   -- Rough Sharpening Stone
		[287979] = { level = 1, fits = 0 },   -- Lesser Wizard Oil
		[287980] = { level = 1, fits = 42483 },   -- Elemental Sharpening Stone
	},
	poisons = {
		[2892] = 30,   -- Deadly Poison
		[2893] = 38,   -- Deadly Poison II
		[3775] = 20,   -- Crippling Poison
		[3776] = 50,   -- Crippling Poison II
		[5237] = 24,   -- Mind-numbing Poison
		[6947] = 20,   -- Instant Poison
		[6949] = 28,   -- Instant Poison II
		[6950] = 36,   -- Instant Poison III
		[6951] = 38,   -- Mind-numbing Poison II
		[8926] = 44,   -- Instant Poison IV
		[8927] = 52,   -- Instant Poison V
		[8928] = 60,   -- Instant Poison VI
		[8984] = 46,   -- Deadly Poison III
		[8985] = 54,   -- Deadly Poison IV
		[9186] = 52,   -- Mind-numbing Poison III
		[10918] = 32,   -- Wound Poison
		[10920] = 40,   -- Wound Poison II
		[10921] = 48,   -- Wound Poison III
		[10922] = 56,   -- Wound Poison IV
		[20844] = 60,   -- Deadly Poison V
		[217345] = 60,   -- Sebacious Poison
		[217346] = 60,   -- Numbing Poison
		[217347] = 60,   -- Atrophic Poison
		[226374] = 54,   -- Occult Poison I
		[234444] = 60,   -- Occult Poison II
	},
	feasts = {
		[724] = { level = 5, buff = 1248422 },   -- Goretusk Liver Pie
		[733] = { level = 5, buff = 1248688 },   -- Westfall Stew
		[787] = { level = 1, buff = 1249519 },   -- Slitherskin Mackerel
		[1017] = { level = 15, buff = 1248420 },   -- Seasoned Wolf Kabob
		[1082] = { level = 5, buff = 1248421 },   -- Redridge Goulash
		[2680] = { level = 1, buff = 1248420 },   -- Spiced Wolf Meat
		[2681] = { level = 1, buff = 1248422 },   -- Roasted Boar Meat
		[2682] = { level = 1, buff = 1248421 },   -- Cooked Crab Claw
		[2683] = { level = 5, buff = 1248421 },   -- Crab Cake
		[2684] = { level = 5, buff = 1248420 },   -- Coyote Steak
		[2685] = { level = 15, buff = 1248422 },   -- Succulent Pork Ribs
		[2687] = { level = 5, buff = 1248422 },   -- Dry Pork Ribs
		[2888] = { level = 1, buff = 1248422 },   -- Beer Basted Boar Ribs
		[3220] = { level = 5, buff = 1248422 },   -- Blood Sausage
		[3662] = { level = 5, buff = 1248420 },   -- Crocolisk Steak
		[3663] = { level = 1, buff = 1248406 },   -- Murloc Fin Soup
		[3664] = { level = 15, buff = 1248420 },   -- Crocolisk Gumbo
		[3665] = { level = 15, buff = 1248406 },   -- Curiously Tasty Omelet
		[3666] = { level = 15, buff = 1248406 },   -- Gooey Spider Cake
		[3726] = { level = 5, buff = 1248422 },   -- Big Bear Steak
		[3727] = { level = 15, buff = 1248420 },   -- Hot Lion Chops
		[3728] = { level = 25, buff = 1248420 },   -- Tasty Lion Steak
		[3729] = { level = 15, buff = 1248406 },   -- Soothing Turtle Bisque
		[4457] = { level = 25, buff = 1248421 },   -- Barbecued Buzzard Wing
		[4592] = { level = 5, buff = 1249519 },   -- Longjaw Mud Snapper
		[4593] = { level = 15, buff = 1249521 },   -- Bristle Whisker Catfish
		[4594] = { level = 25, buff = 1249521 },   -- Rockscale Cod
		[5095] = { level = 5, buff = 1249520 },   -- Rainbow Fin Albacore
		[5472] = { level = 1, buff = 1248406 },   -- Kaldorei Spider Kabob
		[5474] = { level = 1, buff = 1248406 },   -- Roasted Kodo Meat
		[5476] = { level = 5, buff = 1249521 },   -- Fillet of Frenzy
		[5477] = { level = 1, buff = 1248421 },   -- Strider Stew
		[5479] = { level = 5, buff = 1248406 },   -- Crispy Lizard Tail
		[5480] = { level = 15, buff = 1248422 },   -- Lean Venison
		[5525] = { level = 1, buff = 1248406 },   -- Boiled Clams
		[5526] = { level = 5, buff = 1248406 },   -- Clam Chowder
		[5527] = { level = 15, buff = 1248406 },   -- Goblin Deviled Clams
		[6038] = { level = 25, buff = 1248406 },   -- Giant Clam Scorcho
		[6290] = { level = 1, buff = 1249519 },   -- Brilliant Smallfish
		[6316] = { level = 5, buff = 1249521 },   -- Loch Frenzy Delight
		[6887] = { level = 35, buff = 1249520 },   -- Spotted Yellowtail
		[6888] = { level = 1, buff = 1248406 },   -- Herb Baked Egg
		[6890] = { level = 1, buff = 1248422 },   -- Smoked Bear Meat
		[7806] = { level = 1, buff = 19705 },   -- Lollipop
		[7807] = { level = 1, buff = 19705 },   -- Candy Bar
		[7808] = { level = 1, buff = 19705 },   -- Chocolate Square
		[8364] = { level = 25, buff = 1249519 },   -- Mithril Head Trout
		[8957] = { level = 45, buff = 1249521 },   -- Spinefin Halibut
		[10841] = { level = 25, buff = 1249907 },   -- Goldthorn Tea
		[11584] = { level = 0, buff = 19705 },   -- Cactus Apple Surprise
		[12209] = { level = 15, buff = 1248420 },   -- Lean Wolf Steak
		[12210] = { level = 15, buff = 1248421 },   -- Roast Raptor
		[12212] = { level = 35, buff = 1248420 },   -- Jungle Stew
		[12213] = { level = 5, buff = 1248406 },   -- Carrion Surprise
		[12214] = { level = 15, buff = 1248406 },   -- Mystery Stew
		[12215] = { level = 25, buff = 1248406 },   -- Heavy Kodo Stew
		[12216] = { level = 25, buff = 1248421 },   -- Spiced Chili Crab
		[12218] = { level = 35, buff = 1248406 },   -- Monster Omelet
		[12224] = { level = 1, buff = 1248421 },   -- Crispy Bat Wing
		[13851] = { level = 25, buff = 1248420 },   -- Hot Wolf Ribs
		[13927] = { level = 35, buff = 1249519 },   -- Cooked Glossy Mightfish
		[13928] = { level = 35, buff = 1249523 },   -- Grilled Squid
		[13929] = { level = 35, buff = 1249523 },   -- Hot Smoked Bass
		[13930] = { level = 35, buff = 1249521 },   -- Filet of Redgill
		[13931] = { level = 35, buff = 1249520 },   -- Nightfin Soup
		[13932] = { level = 35, buff = 1249519 },   -- Poached Sunscale Salmon
		[13933] = { level = 45, buff = 1249520 },   -- Lobster Stew
		[13934] = { level = 45, buff = 1249519 },   -- Mightfish Steak
		[13935] = { level = 45, buff = 1249520 },   -- Baked Salmon
		[16766] = { level = 35, buff = 1248406 },   -- Undermine Clam Chowder
		[16971] = { level = 40, buff = 19710 },   -- Clamlette Surprise
		[17197] = { level = 1, buff = 19705 },   -- Gingerbread Cookie
		[17198] = { level = 1, buff = 19705 },   -- Egg Nog
		[17222] = { level = 35, buff = 1248406 },   -- Spider Sausage
		[18045] = { level = 35, buff = 1248420 },   -- Tender Wolf Steak
		[18254] = { level = 35, buff = 1248421 },   -- Runn Tum Tuber Surprise
		[20074] = { level = 25, buff = 1248420 },   -- Heavy Crocolisk Stew
		[20452] = { level = 45, buff = 1248422 },   -- Smoked Desert Dumplings
		[21023] = { level = 45, buff = 25661 },   -- Dirge's Kickin' Chimaerok Chops
		[21072] = { level = 10, buff = 1249520 },   -- Smoked Sagefish
		[21217] = { level = 30, buff = 1249520 },   -- Sagefish Delight
		[23176] = { level = 0, buff = 29040 },   -- Fizzy Energy Drink
		[206177] = { level = 1, buff = 19705 },   -- Pine Nut Butter
		[232436] = { level = 45, buff = 470361 },   -- Darkclaw Bisque
		[232438] = { level = 35, buff = 470367 },   -- Smoked Redgill
		[238637] = { level = 55, buff = 1225778 },   -- Prowler Steak
		[238638] = { level = 55, buff = 1225779 },   -- Filet o' Flank
		[238639] = { level = 55, buff = 1225780 },   -- Sunrise Omelette
		[249865] = { level = 1, buff = 1249927 },   -- Peace Tea
		[249866] = { level = 5, buff = 1249927 },   -- Royal Tea
		[249867] = { level = 15, buff = 1249927 },   -- Root Tea
		[249868] = { level = 25, buff = 1249927 },   -- Triage Tea
		[249869] = { level = 35, buff = 1249927 },   -- Sunny Tea
		[249870] = { level = 45, buff = 1249927 },   -- Sage's Tea
		[249871] = { level = 1, buff = 1249926 },   -- Venomous Smoothie
		[249872] = { level = 5, buff = 1249926 },   -- Slimy Smoothie
		[249873] = { level = 15, buff = 1249926 },   -- Mrrggl Smrrthle
		[249874] = { level = 25, buff = 1249926 },   -- Calcified Smoothie
		[249875] = { level = 35, buff = 1249926 },   -- Spicy Smoothie
		[249876] = { level = 45, buff = 1249926 },   -- Wicked Smoothie
		[250065] = { level = 35, buff = 1248422 },   -- Savory Stag Sliders
		[250066] = { level = 45, buff = 1248421 },   -- Soaring Pamplona
		[250067] = { level = 45, buff = 1248421 },   -- Bat Hachee
		[250068] = { level = 45, buff = 1248406 },   -- Savory Turtle Stew
		[250069] = { level = 45, buff = 1248420 },   -- Flank au Poivre
		[250070] = { level = 45, buff = 1248422 },   -- Bear Bruscitti
		[250071] = { level = 45, buff = 1248422 },   -- Steaming Stag Steak
		[250072] = { level = 45, buff = 1248420 },   -- Swiftstrike Steak
		[250073] = { level = 25, buff = 1248421 },   -- Raging Raptor Ribs
		[250074] = { level = 25, buff = 1248422 },   -- Bear Brisket
		[250075] = { level = 45, buff = 1248421 },   -- Prehistoric Pulled Raptor
		[250076] = { level = 35, buff = 1248421 },   -- Raptor Rouladen
		[250077] = { level = 5, buff = 1248421 },   -- Twice-Spiced Raptor Slice
		[250078] = { level = 25, buff = 1248406 },   -- Giant Scrambled Eggs
		[250079] = { level = 1, buff = 1248421 },   -- Tasty Raptor Bites
		[250080] = { level = 5, buff = 1248406 },   -- Breakfast Omelette
		[250081] = { level = 45, buff = 1248406 },   -- Clam Linguine
		[263509] = { level = 5, buff = 1248406 },   -- Skywall Souffle
		[263512] = { level = 5, buff = 1248421 },   -- Pincer Bites
		[267341] = { level = 55, buff = 1294007 },   -- Sweetpaw Jam
		[268912] = { level = 5, buff = 1248406 },   -- Expiring Crab Cake
		[268913] = { level = 5, buff = 1248406 },   -- Expiring Crocolisk Steak
		[274971] = { level = 25, buff = 1249520 },   -- Briny Seafood Stew
		[274976] = { level = 25, buff = 1248422 },   -- Plain Ol' Paletusk
		[286152] = { level = 35, buff = 1319310 },   -- Plated Armorfish
		[287973] = { level = 1, buff = 1248420 },   -- Tender Wolf Steak
		[287974] = { level = 1, buff = 1249523 },   -- Grilled Squid
	},
	auras = {
		DRUID = {
			{ 2893 },   -- Abolish Poison
			{ 1066 },   -- Aquatic Form
			{ 22812 },   -- Barkskin
			{ 5211, 6798, 8983 },   -- Bash
			{ 5487 },   -- Bear Form
			{ 417141 },   -- Berserk
			{ 768 },   -- Cat Form
			{ 5209 },   -- Challenging Roar
			{ 1850, 9821 },   -- Dash
			{ 99, 1735, 9490, 9747, 9898 },   -- Demoralizing Roar
			{ 9634 },   -- Dire Bear Form
			{ 5229 },   -- Enrage
			{ 339, 1062, 5195, 5196, 9852, 9853 },   -- Entangling Roots
			{ 770, 778, 9749, 9907 },   -- Faerie Fire
			{ 22842 },   -- Frenzied Regeneration
			{ 21849, 21850 },   -- Gift of the Wild
			{ 6795 },   -- Growl
			{ 2637, 18657, 18658 },   -- Hibernate
			{ 16914, 17401, 17402 },   -- Hurricane
			{ 29166 },   -- Innervate
			{ 5570, 24974, 24975, 24976, 24977 },   -- Insect Swarm
			{ 1328617, 1328616, 414644, 1235826, 1235827 },   -- Lacerate
			{ 408124 },   -- Lifebloom
			{ 1126, 5232, 6756, 5234, 8907, 9884, 9885 },   -- Mark of the Wild
			{ 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 },   -- Moonfire
			{ 24907 },   -- Moonkin Aura
			{ 24858 },   -- Moonkin Form
			{ 16689, 16810, 16811, 16812, 16813, 17329 },   -- Nature's Grasp
			{ 17116 },   -- Nature's Swiftness
			{ 9005, 9823, 9827 },   -- Pounce
			{ 9007, 9824, 9826 },   -- Pounce Bleed
			{ 5215, 6783, 9913 },   -- Prowl
			{ 1822, 1823, 1824, 9904 },   -- Rake
			{ 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 },   -- Regrowth
			{ 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 },   -- Rejuvenation
			{ 1079, 9492, 9493, 9752, 9894, 9896 },   -- Rip
			{ 2908, 8955, 9901 },   -- Soothe Animal
			{ 439748 },   -- Starfall
			{ 417157 },   -- Starsurge
			{ 414684, 414687, 414689 },   -- Sunfire
			{ 408024 },   -- Survival Instincts
			{ 467, 782, 1075, 8914, 9756, 9910 },   -- Thorns
			{ 5217 },   -- Tiger's Fury
			{ 5225 },   -- Track Humanoids
			{ 740, 8918, 9862, 9863 },   -- Tranquility
			{ 783 },   -- Travel Form
			{ 408120, 1238214, 1238215 },   -- Wild Growth
		},
		HUNTER = {
			{ 13161, 1299445, 1299446, 1299447 },   -- Aspect of the Beast
			{ 5118 },   -- Aspect of the Cheetah
			{ 469145 },   -- Aspect of the Falcon
			{ 13165, 14318, 14319, 14320, 14321, 14322, 25296 },   -- Aspect of the Hawk
			{ 13163 },   -- Aspect of the Monkey
			{ 13159 },   -- Aspect of the Pack
			{ 415423 },   -- Aspect of the Viper
			{ 20043, 20190 },   -- Aspect of the Wild
			{ 1462 },   -- Beast Lore
			{ 19574 },   -- Bestial Wrath
			{ 3674, 14296 },   -- Black Arrow
			{ 409495 },   -- Chimera Shot - Scorpid
			{ 5116 },   -- Concussive Shot
			{ 19306, 1242634, 20909, 20910 },   -- Counterattack
			{ 19263 },   -- Deterrence
			{ 6197 },   -- Eagle Eye
			{ 1221404 },   -- Enchanted Flare
			{ 13812, 14314, 14315 },   -- Explosive Trap
			{ 1002 },   -- Eyes of the Beast
			{ 5384 },   -- Feign Death
			{ 415320 },   -- Flanking Strike
			{ 409580 },   -- Heart of the Lion
			{ 1130, 14323, 14324, 14325 },   -- Hunter's Mark
			{ 13797, 14298, 14299, 14300, 14301 },   -- Immolation Trap
			{ 19577 },   -- Intimidation
			{ 409379 },   -- Kill Command
			{ 24118, 24119, 24120, 1299332 },   -- Lacerate
			{ 136, 3111, 3661, 3662, 13542, 13543, 13544 },   -- Mend Pet
			{ 3045 },   -- Rapid Fire
			{ 1513, 14326, 14327 },   -- Scare Beast
			{ 19503 },   -- Scatter Shot
			{ 3043 },   -- Scorpid Sting
			{ 1978, 425728, 13549, 425729, 13550, 425730, 13551, 425732, 13552, 425733, 13553, 425734, 13554, 425735, 13555, 425736, 25295, 425737 },   -- Serpent Sting
			{ 1310687, 1310785, 1310786 },   -- Sniper Shot
			{ 1317257 },   -- Strider Kick
			{ 1515 },   -- Tame Beast
			{ 1494 },   -- Track Beasts
			{ 19878 },   -- Track Demons
			{ 19879 },   -- Track Dragonkin
			{ 19880 },   -- Track Elementals
			{ 19882 },   -- Track Giants
			{ 19885 },   -- Track Hidden
			{ 19883 },   -- Track Humanoids
			{ 19884 },   -- Track Undead
			{ 1299346, 1299348, 19506, 20905, 20906 },   -- Trueshot Aura
			{ 3034, 14279, 14280 },   -- Viper Sting
			{ 1510, 14294, 14295 },   -- Volley
			{ 2974, 14267, 14268 },   -- Wing Clip
		},
		MAGE = {
			{ 1008, 8455, 10169, 10170 },   -- Amplify Magic
			{ 23028 },   -- Arcane Brilliance
			{ 1459, 1460, 1461, 10156, 10157 },   -- Arcane Intellect
			{ 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345 },   -- Arcane Missiles
			{ 12042 },   -- Arcane Power
			{ 425124 },   -- Arcane Surge
			{ 428878 },   -- Balefire Bolt
			{ 11113, 13018, 13019, 13020, 13021 },   -- Blast Wave
			{ 1953 },   -- Blink
			{ 10, 6141, 8427, 10185, 10186, 10187 },   -- Blizzard
			{ 12484 },   -- Chilled
			{ 12536 },   -- Clearcasting
			{ 11129 },   -- Combustion
			{ 120, 8492, 10159, 10160, 10161 },   -- Cone of Cold
			{ 604, 8450, 8451, 10173, 10174 },   -- Dampen Magic
			{ 12051 },   -- Evocation
			{ 543, 8457, 8458, 10223, 10225 },   -- Fire Ward
			{ 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306 },   -- Fireball
			{ 2120, 2121, 8422, 8423, 10215, 10216 },   -- Flamestrike
			{ 168, 7300, 7301 },   -- Frost Armor
			{ 122, 865, 6131, 10230 },   -- Frost Nova
			{ 6143, 8461, 8462, 10177, 28609 },   -- Frost Ward
			{ 12494 },   -- Frostbite
			{ 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304 },   -- Frostbolt
			{ 401502, 1237312, 1237313 },   -- Frostfire Bolt
			{ 440809 },   -- Frozen Orb
			{ 7302, 7320, 10219, 10220 },   -- Ice Armor
			{ 11426, 13031, 13032, 13033 },   -- Ice Barrier
			{ 11958 },   -- Ice Block
			{ 425121 },   -- Icy Veins
			{ 12355 },   -- Impact
			{ 400613 },   -- Living Bomb
			{ 401556 },   -- Living Flame
			{ 6117, 22782, 22783 },   -- Mage Armor
			{ 1463, 8494, 8495, 10191, 10192, 10193 },   -- Mana Shield
			{ 412510 },   -- Mass Regeneration
			{ 118, 12824, 12825, 12826, 28271, 28272 },   -- Polymorph
			{ 28270 },   -- Polymorph: Cow
			{ 12043 },   -- Presence of Mind
			{ 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809 },   -- Pyroblast
			{ 401417 },   -- Regeneration
			{ 130 },   -- Slow Fall
			{ 412532 },   -- Spellfrost Bolt
		},
		PALADIN = {
			{ 407788 },   -- Avenging Wrath
			{ 1044 },   -- Blessing of Freedom
			{ 20217 },   -- Blessing of Kings
			{ 19740, 19834, 19835, 19836, 19837, 19838, 25291 },   -- Blessing of Might
			{ 1022, 5599, 10278 },   -- Blessing of Protection
			{ 6940, 20729 },   -- Blessing of Sacrifice
			{ 19742, 19850, 19852, 19853, 19854, 25290 },   -- Blessing of Wisdom
			{ 19746 },   -- Concentration Aura
			{ 26573, 20116, 20922, 20923, 20924 },   -- Consecration
			{ 465, 10290, 643, 10291, 1032, 10292, 10293 },   -- Devotion Aura
			{ 498, 5573 },   -- Divine Protection
			{ 407804 },   -- Divine Sacrifice
			{ 642, 1020 },   -- Divine Shield
			{ 19891, 19899, 19900 },   -- Fire Resistance Aura
			{ 412020 },   -- Flash of Light
			{ 19888, 19897, 19898 },   -- Frost Resistance Aura
			{ 25898 },   -- Greater Blessing of Kings
			{ 25782, 25916 },   -- Greater Blessing of Might
			{ 25894, 25918 },   -- Greater Blessing of Wisdom
			{ 853, 5588, 5589, 10308 },   -- Hammer of Justice
			{ 20925, 20927, 20928, 1239570 },   -- Holy Shield
			{ 425600 },   -- Horn of Lordaeron
			{ 407880 },   -- Inspiration Exemplar
			{ 20184 },   -- Judgement of Justice
			{ 20185, 20344, 20345, 20346 },   -- Judgement of Light
			{ 20186, 20354, 20355 },   -- Judgement of Wisdom
			{ 20188, 20300, 20301, 20302, 20303 },   -- Judgement of the Crusader
			{ 1328548 },   -- Oath of Light
			{ 20066 },   -- Repentance
			{ 7294, 10298, 10299, 10300, 10301 },   -- Retribution Aura
			{ 407627, 25780 },   -- Righteous Fury
			{ 412019 },   -- Sacred Shield
			{ 20375, 20915, 20918, 20919, 20920 },   -- Seal of Command
			{ 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 },   -- Seal of Fury
			{ 20164 },   -- Seal of Justice
			{ 20165, 20347, 20348, 20349 },   -- Seal of Light
			{ 407798 },   -- Seal of Martyrdom
			{ 20154, 21084, 20287, 20288, 20289, 20290, 20291, 20292, 20293 },   -- Seal of Righteousness
			{ 20166, 20356, 20357 },   -- Seal of Wisdom
			{ 21082, 20162, 20305, 20306, 20307, 20308 },   -- Seal of the Crusader
			{ 5502 },   -- Sense Undead
			{ 19876, 19895, 19896 },   -- Shadow Resistance Aura
			{ 1311015 },   -- Templar's Bulwark
			{ 2878, 5627, 10326 },   -- Turn Undead
			{ 1310897 },   -- Voice of Truth
		},
		PRIEST = {
			{ 552 },   -- Abolish Disease
			{ 1277331, 1277332, 1277333, 1277334, 1277335 },   -- Chastise
			{ 1277455 },   -- Confounding Flash
			{ 1277462, 1277634, 1277638, 1277639, 1277640 },   -- Contingency Plan
			{ 1277324, 1277325, 1277326, 1277327, 1277328 },   -- Dark Sacrifice
			{ 2944, 19276, 19277, 19278, 19279, 19280 },   -- Devouring Plague
			{ 425294 },   -- Dispersion
			{ 14752, 14818, 14819, 27841 },   -- Divine Spirit
			{ 2651 },   -- Elune's Grace
			{ 586, 9578, 9579, 9592, 10941, 10942 },   -- Fade
			{ 6346 },   -- Fear Ward
			{ 13896, 19271, 19273, 19274, 19275 },   -- Feedback
			{ 9035, 19281, 19282, 19283, 19284, 19285 },   -- Hex of Weakness
			{ 14914, 15262, 15263, 15264, 15265, 15266, 15267, 15261 },   -- Holy Fire
			{ 588, 7128, 602, 1006, 10951, 10952 },   -- Inner Fire
			{ 1706 },   -- Levitate
			{ 7001, 27873, 27874 },   -- Lightwell Renew
			{ 605, 10911, 10912 },   -- Mind Control
			{ 15407, 17311, 17312, 17313, 17314, 18807 },   -- Mind Flay
			{ 413259 },   -- Mind Sear
			{ 453, 8192, 10953 },   -- Mind Soothe
			{ 431655 },   -- Mind Spike
			{ 2096, 10909 },   -- Mind Vision
			{ 402004 },   -- Pain Suppression
			{ 10060 },   -- Power Infusion
			{ 425207 },   -- Power Word: Barrier
			{ 1243, 1244, 1245, 2791, 10937, 10938 },   -- Power Word: Fortitude
			{ 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 },   -- Power Word: Shield
			{ 21562, 21564 },   -- Prayer of Fortitude
			{ 27683 },   -- Prayer of Shadow Protection
			{ 27681 },   -- Prayer of Spirit
			{ 8122, 8124, 10888, 10890 },   -- Psychic Scream
			{ 139, 425268, 6074, 425269, 6075, 425270, 6076, 425271, 6077, 425272, 6078, 425273, 10927, 425274, 10928, 425275, 10929, 425276, 25315, 425277 },   -- Renew
			{ 9484, 9485, 10955 },   -- Shackle Undead
			{ 976, 10957, 10958 },   -- Shadow Protection
			{ 589, 594, 970, 992, 2767, 10892, 10893, 10894 },   -- Shadow Word: Pain
			{ 18137, 19308, 19309, 19310, 19311, 19312 },   -- Shadowguard
			{ 10797, 19296, 19299, 19302, 19303, 19304, 19305 },   -- Starshards
			{ 2652, 2943, 19249, 19261, 19251, 19262, 19252, 19264, 19253, 19265, 19254, 19266 },   -- Touch of Weakness
			{ 15286 },   -- Vampiric Embrace
			{ 402668 },   -- Vampiric Touch
			{ 425204 },   -- Void Plague
		},
		ROGUE = {
			{ 400012 },   -- Blade Dance
			{ 13877 },   -- Blade Flurry
			{ 2094 },   -- Blind
			{ 1833 },   -- Cheap Shot
			{ 1316709, 1325756, 1325757, 1325758 },   -- Death Mark
			{ 1725 },   -- Distract
			{ 5277 },   -- Evasion
			{ 8647, 8649, 8650, 11197, 11198 },   -- Expose Armor
			{ 703, 8631, 8632, 8633, 11289, 11290 },   -- Garrote
			{ 1776, 1777, 8629, 11285, 11286 },   -- Gouge
			{ 16511 },   -- Hemorrhage
			{ 8643 },   -- Kidney Shot
			{ 14183 },   -- Premeditation
			{ 398196 },   -- Quick Draw
			{ 438040 },   -- Redirect
			{ 1943, 8639, 8640, 11273, 11274, 11275 },   -- Rupture
			{ 424785 },   -- Saber Slash
			{ 6770, 2070, 11297 },   -- Sap
			{ 5171, 6774 },   -- Slice and Dice
			{ 2983, 8696, 11305 },   -- Sprint
			{ 1784, 1785, 1786, 1787 },   -- Stealth
		},
		SHAMAN = {
			{ 409324 },   -- Ancestral Guidance
			{ 408514 },   -- Earth Shield
			{ 6196 },   -- Far Sight
			{ 8050, 8052, 8053, 10447, 10448, 29228 },   -- Flame Shock
			{ 8056, 8058, 10472, 10473 },   -- Frost Shock
			{ 2645 },   -- Ghost Wolf
			{ 16166 },   -- Lightning Mastery
			{ 324, 325, 905, 945, 8134, 10431, 10432 },   -- Lightning Shield
			{ 16188 },   -- Nature's Swiftness
			{ 425336 },   -- Rage of the Farseer
			{ 408521, 1239242, 1239243 },   -- Riptide
			{ 6495 },   -- Sentry Totem
			{ 408696 },   -- Spirit of the Alpha
			{ 17364 },   -- Stormstrike
			{ 131 },   -- Water Breathing
			{ 408510 },   -- Water Shield
			{ 546 },   -- Water Walking
		},
		WARLOCK = {
			{ 980, 1014, 6217, 11711, 11712, 11713 },   -- Bane of Agony
			{ 603 },   -- Bane of Doom
			{ 1225228 },   -- Bane of Havoc
			{ 710, 18647 },   -- Banish
			{ 172, 6222, 6223, 7648, 11671, 11672, 25311 },   -- Corruption
			{ 1010 },   -- Curse of Idiocy
			{ 704, 7658, 7659, 11717 },   -- Curse of Recklessness
			{ 1714, 11719 },   -- Curse of Tongues
			{ 702, 1108, 6205, 7646, 11707, 11708 },   -- Curse of Weakness
			{ 440892, 1311676, 1311677, 1311680 },   -- Curse of the Elements
			{ 6789, 17925, 17926 },   -- Death Coil
			{ 706, 1086, 11733, 11734, 11735 },   -- Demon Armor
			{ 687, 696 },   -- Demon Skin
			{ 412789 },   -- Demonic Howl
			{ 132, 2970, 11743 },   -- Detect Invisibility
			{ 689, 403677, 699, 403685, 709, 403686, 7651, 403687, 11699, 403688, 11700, 403689 },   -- Drain Life
			{ 5138, 6226, 11703, 11704 },   -- Drain Mana
			{ 1120, 8288, 8289, 11675 },   -- Drain Soul
			{ 126 },   -- Eye of Kilrogg
			{ 5782, 6213, 6215 },   -- Fear
			{ 403619 },   -- Fel Armor
			{ 755, 3698, 3699, 3700, 11693, 11694, 11695 },   -- Health Funnel
			{ 1949, 11683, 11684 },   -- Hellfire
			{ 5484, 17928 },   -- Howl of Terror
			{ 348, 707, 1094, 2941, 11665, 11667, 11668, 25309 },   -- Immolate
			{ 403828 },   -- Menace
			{ 403789 },   -- Metamorphosis
			{ 18093 },   -- Pyroclasm
			{ 5740, 6219, 11677, 11678 },   -- Rain of Fire
			{ 5500 },   -- Sense Demons
			{ 6229, 11739, 11740, 28610 },   -- Shadow Ward
			{ 17877, 18867, 18868, 18869, 18870, 18871 },   -- Shadowburn
			{ 426320, 426325 },   -- Shadowflame
			{ 18265, 18879, 18880, 18881 },   -- Siphon Life
			{ 1098, 11725, 11726 },   -- Subjugate Demon
			{ 5697 },   -- Unending Breath
			{ 426195 },   -- Vengeance
			{ 1316697 },   -- Wrack
		},
		WARRIOR = {
			{ 6673, 5242, 6192, 11549, 11550, 11551, 25289 },   -- Battle Shout
			{ 2457 },   -- Battle Stance
			{ 18499 },   -- Berserker Rage
			{ 2458 },   -- Berserker Stance
			{ 23881, 23892, 23893, 23894 },   -- Bloodthirst
			{ 1161 },   -- Challenging Shout
			{ 403215 },   -- Commanding Shout
			{ 12809 },   -- Concussion Blow
			{ 12328 },   -- Death Wish
			{ 71 },   -- Defensive Stance
			{ 1160, 6190, 11554, 11555, 11556 },   -- Demoralizing Shout
			{ 676 },   -- Disarm
			{ 402913 },   -- Enraged Regeneration
			{ 12966 },   -- Flurry
			{ 1715, 7372, 7373 },   -- Hamstring
			{ 5246 },   -- Intimidating Shout
			{ 12976 },   -- Last Stand
			{ 694, 7400, 7402, 20559, 20560 },   -- Mocking Blow
			{ 12294, 21551, 21552, 21553 },   -- Mortal Strike
			{ 12323 },   -- Piercing Howl
			{ 426490 },   -- Rallying Cry
			{ 1329555 },   -- Reckless Swings
			{ 1719 },   -- Recklessness
			{ 772, 6546, 6547, 6548, 11572, 11573, 11574 },   -- Rend
			{ 20230 },   -- Retaliation
			{ 2565 },   -- Shield Block
			{ 871 },   -- Shield Wall
			{ 440488 },   -- Shockwave
			{ 7386, 7405, 8380, 11596, 11597 },   -- Sunder Armor
			{ 12292 },   -- Sweeping Strikes
			{ 355 },   -- Taunt
			{ 6343, 8198, 8204, 8205, 11580, 11581 },   -- Thunder Clap
			{ 461475 },   -- Valor of Azeroth
		},
	},
}
