-- Generated file. Do not edit by hand.
-- What each class stops a cast with, the surest first: its kind, its cooldown in seconds, its ranks from
-- the first and the level each is learned at (0: not from a trainer or a talent). pet: your pet casts it.
-- And each class's finisher: the share of health it opens at, its ranks and their levels. Read by Stops.lua.
Shy.StopsData = {
	stops = {
		DRUID = {
			{ kind = "interrupt", cd = 10, ids = { 410176 }, levels = { 0 } },   -- Skull Bash
			{ kind = "interrupt", cd = 15, talent = true, ids = { 1238122 }, levels = { 20 } },   -- Feral Charge
			{ kind = "stun", cd = 60, ids = { 5211, 6798, 8983 }, levels = { 14, 30, 46 } },   -- Bash
		},
		MAGE = {
			{ kind = "interrupt", cd = 30, ids = { 2139 }, levels = { 24 } },   -- Counterspell
		},
		PALADIN = {
			{ kind = "interrupt", cd = 15, ids = { 425609 }, levels = { 0 } },   -- Rebuke
			{ kind = "stun", cd = 60, ids = { 853, 5588, 5589, 10308 }, levels = { 8, 24, 40, 54 } },   -- Hammer of Justice
			{ kind = "stun", cd = 60, talent = true, ids = { 20066 }, levels = { 30 } },   -- Repentance
		},
		PRIEST = {
			{ kind = "silence", cd = 45, talent = true, ids = { 15487 }, levels = { 30 } },   -- Silence
		},
		ROGUE = {
			{ kind = "interrupt", cd = 10, ids = { 1766, 1767, 1768, 1769 }, levels = { 12, 26, 42, 58 } },   -- Kick
			{ kind = "stun", cd = 10, ids = { 1776, 1777, 8629, 11285, 11286 }, levels = { 6, 18, 32, 46, 60 } },   -- Gouge
			{ kind = "stun", cd = 20, ids = { 408, 8643 }, levels = { 30, 50 } },   -- Kidney Shot
		},
		SHAMAN = {
			{ kind = "interrupt", cd = 6, ids = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 }, levels = { 4, 8, 14, 24, 36, 48, 60 } },   -- Earth Shock
		},
		WARLOCK = {
			{ kind = "interrupt", cd = 30, pet = true, ids = { 19244, 19647 }, levels = { 36, 52 } },   -- Spell Lock
		},
		WARRIOR = {
			{ kind = "interrupt", cd = 10, ids = { 6552, 6554 }, levels = { 38, 58 } },   -- Pummel
			{ kind = "interrupt", cd = 12, ids = { 72, 1671, 1672 }, levels = { 12, 32, 52 } },   -- Shield Bash
		},
	},
	finishers = {
		PALADIN = { under = 20, ids = { 24275, 24274, 24239 }, levels = { 44, 52, 60 } },   -- Hammer of Wrath
		WARRIOR = { under = 20, ids = { 5308, 20658, 20660, 20661, 20662 }, levels = { 24, 32, 40, 48, 56 } },   -- Execute
	},
}
