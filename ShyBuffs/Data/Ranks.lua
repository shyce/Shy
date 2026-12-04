-- Generated file. Do not edit by hand.
local ADDON, ns = ...

-- A buff's first rank -> its ranks, lowest first: spell ID, the level it is learned at, ...
ns.Ranks = {
	[1243] = { 1243, 1, 1244, 12, 1245, 24, 2791, 36, 10937, 48, 10938, 60 },   -- Power Word: Fortitude
	[21562] = { 21562, 48, 21564, 60 },   -- Prayer of Fortitude
	[1126] = { 1126, 1, 5232, 10, 6756, 20, 5234, 30, 8907, 40, 9884, 50, 9885, 60 },   -- Mark of the Wild
	[21849] = { 21849, 50, 21850, 60 },   -- Gift of the Wild
	[1459] = { 1459, 1, 1460, 14, 1461, 28, 10156, 42, 10157, 56 },   -- Arcane Intellect
	[23028] = { 23028, 56 },   -- Arcane Brilliance
	[14752] = { 14752, 30, 14818, 40, 14819, 50, 27841, 60 },   -- Divine Spirit
	[27681] = { 27681, 60 },   -- Prayer of Spirit
	[467] = { 467, 6, 782, 14, 1075, 24, 8914, 34, 9756, 44, 9910, 54 },   -- Thorns
	[5504] = { 5504, 4, 5505, 10, 5506, 20, 6127, 30, 10138, 40, 10139, 50, 10140, 60, 468766, 60 },   -- Conjure Water
	[587] = { 587, 6, 597, 12, 990, 22, 6129, 32, 10144, 42, 10145, 52, 28612, 60 },   -- Conjure Food
	[6201] = { 6201, 10, 6202, 22, 5699, 34, 11729, 46, 11730, 58 },   -- Create Healthstone
	[5697] = { 5697, 16 },   -- Unending Breath
	[131] = { 131, 22 },   -- Water Breathing
	[546] = { 546, 28 },   -- Water Walking
	[132] = { 132, 26, 2970, 38, 11743, 50 },   -- Detect Invisibility
	[6346] = { 6346, 20 },   -- Fear Ward
	[19740] = { 19740, 4, 19834, 12, 19835, 22, 19836, 32, 19837, 42, 19838, 52, 25291, 60 },   -- Blessing of Might
	[25782] = { 25782, 52, 25916, 60 },   -- Greater Blessing of Might
	[19742] = { 19742, 14, 19850, 24, 19852, 34, 19853, 44, 19854, 54, 25290, 60 },   -- Blessing of Wisdom
	[25894] = { 25894, 54, 25918, 60 },   -- Greater Blessing of Wisdom
	[20217] = { 20217, 20 },   -- Blessing of Kings
	[25898] = { 25898, 60 },   -- Greater Blessing of Kings
}

-- What a rank makes to hand over: first rank -> per rank { the level it's used from, item IDs... }
ns.Makes = {
	[5504] = { { 1, 5350 }, { 5, 2288 }, { 15, 2136 }, { 25, 3772 }, { 35, 8077 }, { 45, 8078 }, { 55, 8079 }, { 55, 231778 } },   -- Conjure Water
	[587] = { { 1, 5349 }, { 5, 1113 }, { 15, 1114 }, { 25, 1487 }, { 35, 8075 }, { 45, 8076 }, { 55, 22895 } },   -- Conjure Food
	[6201] = { { 1, 5512, 19004, 19005 }, { 12, 5511, 19006, 19007 }, { 24, 5509, 19008, 19009 }, { 36, 5510, 19010, 19011 }, { 48, 9421, 19012, 19013 } },   -- Create Healthstone
}
