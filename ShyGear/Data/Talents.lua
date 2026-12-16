-- Generated file. Do not edit by hand.
-- What talents, forms and armors do to what a stat is worth. A record: { kind, stats or false, { amount at
-- rank 1, 2, ... }, kept }. In percent. Kinds:
--   stat (more of the stats); armor (more armor from items); armorOf, spellOf, healOf, apOf, rapOf (armor,
--   spell damage, healing, attack power, ranged attack power equal to a share of the stat)
--   crit (more crit damage); critHeal (more from crit heals); critEcho (a crit adds a share of itself again)
--   offhand (more off-hand damage); apFlat (attack power); health; levelAp (attack power of a share of your
--   level); manaAsSpell (spell damage of a share of your mana pool)
--   casting (mana regen kept while casting); cost (more mana cost, by school; less is negative)
--   expiry (a heal over time that runs out heals for a share of the stat); tap (more spirit after a kill);
--   blast (Arcane Blast known)
-- kept: the record holds only while that family (ns.KEPT) is kept up ("*": any form).
local _, ns = ...
-- By trait entry (what a node's active entry names): { spell, name, record, ... }.
ns.TALENTS = {
	[129376] = { 16089, "Elemental Fury", { "crit", false, { 100, 100, 100, 100, 100 } } },
	[129394] = { 1223033, "Mindfulness", { "casting", false, { 17, 33, 50 } } },
	[129404] = { 30812, "Mental Quickness", { "healOf", { "int" }, { 15, 30 } }, { "spellOf", { "int" }, { 15, 30 } } },
	[129406] = { 16252, "Toughness", { "stat", { "sta" }, { 2, 4, 6, 8, 10 } } },
	[129415] = { 415140, "Mental Dexterity", { "apOf", { "int" }, { 33, 66, 100 } } },
	[129416] = { 17485, "Ancestral Knowledge", { "stat", { "int" }, { 2, 4, 6, 8, 10 } } },
	[129426] = { 16089, "Elemental Fury", { "crit", false, { 20, 40, 60, 80, 100 } } },
	[129442] = { 1223242, "Natural Instinct", { "crit", false, { 20, 20 } }, { "healOf", { "int" }, { 25, 25 } } },
	[129454] = { 17003, "Heart of the Wild", { "stat", { "int" }, { 10, 10, 10, 10, 10 } }, { "stat", { "sta" }, { 20, 20, 20, 20, 20 }, "bear" }, { "stat", { "str" }, { 10, 10, 10, 10, 10 }, "cat" } },
	[129461] = { 16909, "Vengeance", { "crit", false, { 20, 20, 20, 20, 20 } } },
	[129571] = { 1309631, "Living Spirit", { "stat", { "spi" }, { 5, 10, 15 } } },
	[129578] = { 1328621, "Bloom", { "expiry", { "spi" }, { 100 } } },
	[129580] = { 17106, "Reflection", { "casting", false, { 17, 33, 50 } } },
	[129592] = { 16909, "Vengeance", { "crit", false, { 20, 40, 60, 80, 100 } } },
	[129610] = { 1223242, "Natural Instinct", { "crit", false, { 10, 20 } }, { "healOf", { "int" }, { 12, 25 } } },
	[129612] = { 16972, "Predatory Strikes", { "levelAp", false, { 50, 100, 150 }, "*" } },
	[129618] = { 17003, "Heart of the Wild", { "stat", { "int" }, { 2, 4, 6, 8, 10 } }, { "stat", { "sta" }, { 4, 8, 12, 16, 20 }, "bear" }, { "stat", { "str" }, { 2, 4, 6, 8, 10 }, "cat" } },
	[129624] = { 19590, "Bestial Discipline", { "casting", false, { 25, 50 } } },
	[129666] = { 19485, "Mortal Shots", { "crit", false, { 6, 12, 18, 24, 30 } } },
	[129672] = { 1223984, "Careful Aim", { "rapOf", { "int" }, { 20, 40, 60, 80, 100 } }, { "apOf", { "int" }, { 20, 40, 60, 80, 100 } } },
	[130015] = { 5923, "Holy Power", { "critHeal", false, { 10, 20, 30, 40, 50 } } },
	[130026] = { 20257, "Divine Intellect", { "stat", { "int" }, { 2, 4, 6, 8, 10 } } },
	[130354] = { 20143, "Toughness", { "armor", false, { 2, 4, 6, 8, 10 } } },
	[130445] = { 14128, "Lethality", { "crit", false, { 10, 20 } } },
	[130506] = { 11207, "Ice Shards", { "crit", false, { 20, 40, 60, 80, 100 } } },
	[130523] = { 11119, "Ignite", { "critEcho", false, { 8, 16, 24, 32, 40 } } },
	[130529] = { 11232, "Arcane Mind", { "stat", { "int" }, { 2, 4, 6, 8, 10 } }, { "crit", false, { 20, 40, 60, 80, 100 } } },
	[130531] = { 28574, "Arcane Resilience", { "armorOf", { "int" }, { 25, 50, 75 } } },
	[130532] = { 18462, "Arcane Meditation", { "casting", false, { 17, 33, 50 } } },
	[130535] = { 400574, "Arcane Blast", { "blast", false, { 1 } } },
	[130546] = { 15473, "Shadowform", { "cost", { "shadow" }, { -50 } }, { "crit", false, { 100 } } },
	[130562] = { 15270, "Spirit Tap", { "tap", false, { 20, 40, 60, 80, 100 } } },
	[130566] = { 18551, "Mental Strength", { "stat", { "int" }, { 2, 4, 6, 8, 10 } } },
	[130569] = { 431622, "Divine Aegis", { "critEcho", false, { 5, 10, 15 } } },
	[130572] = { 14521, "Meditation", { "casting", false, { 17, 33, 50 } } },
	[130582] = { 14901, "Spiritual Guidance", { "spellOf", { "spi" }, { 1, 3, 5, 6, 8 } }, { "healOf", { "spi" }, { 5, 10, 15, 20, 25 } } },
	[130613] = { 17959, "Ruin", { "crit", false, { 20, 40, 60, 80, 100 } } },
	[130637] = { 18697, "Demonic Embrace", { "stat", { "sta" }, { 3, 6, 9, 12, 15 } } },
	[130647] = { 427712, "Pandemic", { "crit", false, { 33, 67, 100 } } },
	[130663] = { 23584, "Dual Wield Specialization", { "offhand", false, { 5, 10, 15, 20, 25 } } },
	[130677] = { 16493, "Impale", { "crit", false, { 10, 20 } } },
	[130703] = { 12299, "Toughness", { "armor", false, { 2, 4, 6, 8, 10 } } },
	[137392] = { 12299, "Toughness", { "armor", false, { 10 } } },
	[137851] = { 19168, "Lightning Reflexes", { "stat", { "agi" }, { 3, 6, 9, 12, 15 } } },
	[137853] = { 1310627, "Predator's Edge", { "crit", false, { 6, 12, 18, 24, 30 } }, { "offhand", false, { 10, 20, 30, 40, 50 } } },
	[137869] = { 1310899, "Reverence", { "casting", false, { 15, 30 } } },
	[137880] = { 1311084, "Champion of the Light", { "spellOf", { "int" }, { 12, 24, 36, 48, 60 } } },
	[141289] = { 1326079, "Arcane Wrath", { "manaAsSpell", false, { 5 } } },
	[141292] = { 20262, "Divine Strength", { "stat", { "str" }, { 2, 4, 6, 8, 10 } } },
	[141297] = { 13715, "Dual Wield Specialization", { "offhand", false, { 50, 100 } } },
}
-- What a build keeps up, by family, the latest learned first: { spell, name, form id (0: not a form),
-- record, ... }.
ns.KEPT = {
	["bear"] = {
		{ 9634, "Dire Bear Form", 8, { "armor", false, { 360 } }, { "health", false, { 600 } }, { "apFlat", false, { 120 } } },
		{ 5487, "Bear Form", 5, { "armor", false, { 180 } }, { "health", false, { 20 } }, { "apFlat", false, { 30 } } },
	},
	["cat"] = {
		{ 768, "Cat Form", 1, { "apFlat", false, { 12 } }, { "apOf", { "agi" }, { 100 } } },
	},
	["mage armor"] = {
		{ 22783, "Mage Armor", 0, { "casting", false, { 50 } } },
		{ 22782, "Mage Armor", 0, { "casting", false, { 50 } } },
		{ 6117, "Mage Armor", 0, { "casting", false, { 50 } } },
	},
	["moonkin"] = {
		{ 24858, "Moonkin Form", 31, { "armor", false, { 360 } } },
	},
}
