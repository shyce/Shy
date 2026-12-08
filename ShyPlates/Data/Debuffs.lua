-- Generated file. Do not edit by hand.
-- The debuffs each class puts on an enemy: what it does, then every rank of it.
local _, ns = ...
ns.debuffs = {
	DRUID = {
		{ "stun", 5211, 6798, 8983 },   -- Bash
		{ "weak", 99, 1735, 9490, 9747, 9898 },   -- Demoralizing Roar
		{ "root", 339, 1062, 5195, 5196, 9852, 9853, 19970, 19971, 19972, 19973, 19974, 19975 },   -- Entangling Roots
		{ "armor", 770, 778, 9749, 9907 },   -- Faerie Fire
		{ "root", 19675 },   -- Feral Charge
		{ "stun", 2637, 18657, 18658 },   -- Hibernate
		{ "dot", 5570, 24974, 24975, 24976, 24977 },   -- Insect Swarm
		{ "dot", 414644, 1235826, 1235827, 1328616, 1328617 },   -- Lacerate
		{ "dot", 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 },   -- Moonfire
		{ "stun", 9005, 9823, 9827 },   -- Pounce
		{ "dot", 9007, 9824, 9826 },   -- Pounce Bleed
		{ "dot", 1822, 1823, 1824, 9904 },   -- Rake
		{ "dot", 1079, 9492, 9493, 9752, 9894, 9896 },   -- Rip
		{ "debuff", 2908, 8955, 9901 },   -- Soothe Animal
		{ "dot", 414684, 414687, 414689 },   -- Sunfire
	},
	HUNTER = {
		{ "slow", 3674, 14296 },   -- Black Arrow
		{ "root", 25999 },   -- Boar Charge
		{ "debuff", 409495 },   -- Chimera Shot - Scorpid
		{ "slow", 5116 },   -- Concussive Shot
		{ "root", 19306, 20909, 20910, 1242634 },   -- Counterattack
		{ "weak", 24423, 24577, 24578, 24579 },   -- Demoralizing Screech
		{ "heal", 1264758, 1264927, 1264929, 1264930, 1264933 },   -- Dismember
		{ "armor", 1265899, 1265901, 1265902, 1265903, 1265904 },   -- Dust Cloud
		{ "debuff", 23162, 23164, 23165 },   -- Harass
		{ "debuff", 1130, 14323, 14324, 14325 },   -- Hunter's Mark
		{ "dot", 13797, 14298, 14299, 14300, 14301 },   -- Immolation Trap
		{ "stun", 24394 },   -- Intimidation
		{ "debuff", 444678, 444681 },   -- Lava Breath
		{ "debuff", 1265054, 1265055, 1265056, 1265057, 1265058 },   -- Mine!
		{ "slow", 1264735, 1264736, 1264739, 1264741, 1264742 },   -- Pinch
		{ "dot", 1265065, 1265066, 1265067, 1265068, 1265069 },   -- Savage Rend
		{ "fear", 1513, 14326, 14327 },   -- Scare Beast
		{ "dot", 24583, 24586, 24587, 24640 },   -- Scorpid Poison
		{ "debuff", 3043 },   -- Scorpid Sting
		{ "dot", 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295, 425728, 425729, 425730, 425732, 425733, 425734, 425735, 425736, 425737 },   -- Serpent Sting
		{ "weak", 1264478, 1264479, 1264480, 1264481, 1264482 },   -- Sonic Blast
		{ "slow", 1265038, 1265039, 1265040, 1265041, 1265042 },   -- Tendon Rip
		{ "debuff", 3034, 14279, 14280 },   -- Viper Sting
		{ "root", 1265843, 1265878, 1265880, 1265881, 1265883 },   -- Web
		{ "slow", 2974, 14267, 14268 },   -- Wing Clip
	},
	MAGE = {
		{ "slow", 11113, 13018, 13019, 13020, 13021 },   -- Blast Wave
		{ "slow", 6136, 7321, 12484 },   -- Chilled
		{ "slow", 120, 8492, 10159, 10160, 10161 },   -- Cone of Cold
		{ "hurt", 22959 },   -- Fire Vulnerability
		{ "dot", 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306 },   -- Fireball
		{ "root", 122, 865, 6131, 10230 },   -- Frost Nova
		{ "root", 12494 },   -- Frostbite
		{ "slow", 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304 },   -- Frostbolt
		{ "slow", 401502, 1237312, 1237313 },   -- Frostfire Bolt
		{ "slow", 440809 },   -- Frozen Orb
		{ "stun", 12355 },   -- Impact
		{ "dot", 400613 },   -- Living Bomb
		{ "dot", 401556, 401558 },   -- Living Flame
		{ "daze", 118, 12824, 12825, 12826, 28271, 28272 },   -- Polymorph
		{ "daze", 28270 },   -- Polymorph: Cow
		{ "dot", 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809 },   -- Pyroblast
		{ "slow", 412532 },   -- Spellfrost Bolt
		{ "debuff", 12579 },   -- Winter's Chill
	},
	PALADIN = {
		{ "stun", 853, 5588, 5589, 10308 },   -- Hammer of Justice
		{ "debuff", 20184 },   -- Judgement of Justice
		{ "hurt", 20188, 20300, 20301, 20302, 20303 },   -- Judgement of the Crusader
		{ "stun", 20066 },   -- Repentance
		{ "stun", 20170 },   -- Stun
		{ "fear", 2878, 5627, 10326 },   -- Turn Undead
		{ "debuff", 67 },   -- Vindication
	},
	PRIEST = {
		{ "stun", 15269 },   -- Blackout
		{ "root", 1277331, 1277332, 1277333, 1277334, 1277335 },   -- Chastise
		{ "daze", 1277455 },   -- Confounding Flash
		{ "dot", 2944, 19276, 19277, 19278, 19279, 19280 },   -- Devouring Plague
		{ "heal", 9035, 19281, 19282, 19283, 19284, 19285 },   -- Hex of Weakness
		{ "dot", 14914, 15261, 15262, 15263, 15264, 15265, 15266, 15267 },   -- Holy Fire
		{ "weak", 605, 10911, 10912 },   -- Mind Control
		{ "slow", 15407, 17311, 17312, 17313, 17314, 18807 },   -- Mind Flay
		{ "debuff", 453, 8192, 10953 },   -- Mind Soothe
		{ "fear", 8122, 8124, 10888, 10890 },   -- Psychic Scream
		{ "stun", 9484, 9485, 10955 },   -- Shackle Undead
		{ "hurt", 15258 },   -- Shadow Weaving
		{ "dot", 589, 594, 970, 992, 2767, 10892, 10893, 10894 },   -- Shadow Word: Pain
		{ "silence", 15487 },   -- Silence
		{ "dot", 10797, 19296, 19299, 19302, 19303, 19304, 19305 },   -- Starshards
		{ "weak", 2943, 19249, 19251, 19252, 19253, 19254 },   -- Touch of Weakness
		{ "dot", 402668 },   -- Vampiric Touch
		{ "dot", 425204 },   -- Void Plague
	},
	ROGUE = {
		{ "stun", 400009 },   -- Between the Eyes
		{ "daze", 2094 },   -- Blind
		{ "stun", 1833 },   -- Cheap Shot
		{ "dot", 1316709, 1325756, 1325757, 1325758 },   -- Death Mark
		{ "debuff", 1725 },   -- Distract
		{ "debuff", 8647, 8649, 8650, 11197, 11198 },   -- Expose Armor
		{ "dot", 703, 8631, 8632, 8633, 11289, 11290 },   -- Garrote
		{ "stun", 1776, 1777, 8629, 11285, 11286 },   -- Gouge
		{ "debuff", 16511 },   -- Hemorrhage
		{ "stun", 408, 8643 },   -- Kidney Shot
		{ "slow", 398196 },   -- Quick Draw
		{ "dot", 1943, 8639, 8640, 11273, 11274, 11275 },   -- Rupture
		{ "dot", 424785 },   -- Saber Slash
		{ "stun", 2070, 6770, 11297 },   -- Sap
	},
	SHAMAN = {
		{ "dot", 8050, 8052, 8053, 10447, 10448, 29228 },   -- Flame Shock
		{ "slow", 8056, 8058, 10472, 10473 },   -- Frost Shock
	},
	WARLOCK = {
		{ "dot", 980, 6217, 11711, 11712, 11713 },   -- Bane of Agony
		{ "dot", 603 },   -- Bane of Doom
		{ "stun", 710, 18647 },   -- Banish
		{ "stun", 7922 },   -- Charge Stun
		{ "dot", 172, 6222, 6223, 7648, 11671, 11672, 25311 },   -- Corruption
		{ "debuff", 1010 },   -- Curse of Idiocy
		{ "armor", 704, 7658, 7659, 11717 },   -- Curse of Recklessness
		{ "weak", 1714, 11719 },   -- Curse of Tongues
		{ "weak", 702, 1108, 6205, 7646, 11707, 11708 },   -- Curse of Weakness
		{ "fear", 6789, 17925, 17926 },   -- Death Coil
		{ "dot", 689, 699, 709, 7651, 11699, 11700, 403677, 403685, 403686, 403687, 403688, 403689 },   -- Drain Life
		{ "debuff", 5138, 6226, 11703, 11704 },   -- Drain Mana
		{ "dot", 1120, 8288, 8289, 11675 },   -- Drain Soul
		{ "fear", 5782, 6213, 6215 },   -- Fear
		{ "fear", 5484, 17928 },   -- Howl of Terror
		{ "dot", 348, 707, 1094, 2941, 11665, 11667, 11668, 25309 },   -- Immolate
		{ "stun", 427746 },   -- Intercept Stun
		{ "stun", 6358 },   -- Seduction
		{ "debuff", 17877, 18867, 18868, 18869, 18870, 18871 },   -- Shadowburn
		{ "dot", 426320, 426325 },   -- Shadowflame
		{ "dot", 18265, 18879, 18880, 18881 },   -- Siphon Life
		{ "silence", 24259 },   -- Spell Lock
		{ "weak", 1098, 11725, 11726 },   -- Subjugate Demon
		{ "weak", 19479, 19652, 19653, 19654 },   -- Tainted Blood Effect
		{ "dot", 1316697 },   -- Wrack
	},
	WARRIOR = {
		{ "stun", 7922 },   -- Charge Stun
		{ "weak", 1160, 6190, 11554, 11555, 11556 },   -- Demoralizing Shout
		{ "debuff", 676 },   -- Disarm
		{ "slow", 1715, 7372, 7373 },   -- Hamstring
		{ "stun", 20253, 20614, 20615 },   -- Intercept Stun
		{ "fear", 5246, 20511 },   -- Intimidating Shout
		{ "heal", 12294, 21551, 21552, 21553 },   -- Mortal Strike
		{ "dot", 772, 6546, 6547, 6548, 11572, 11573, 11574 },   -- Rend
		{ "armor", 7386, 7405, 8380, 11596, 11597 },   -- Sunder Armor
		{ "weak", 6343, 8198, 8204, 8205, 11580, 11581 },   -- Thunder Clap
	},
}
