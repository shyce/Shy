-- ShyRogue: poison reminders (Poisons.lua), combo points (Combo.lua), lockboxes and pick pocket totals (Thief.lua),
-- and poison colors on ShyDock's swing bar (Swing.lua). Loads only for rogues.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyRogue\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Rogue",
	category = "combat",
	icon = MEDIA .. "ShyRogue",
	smallIcon = MEDIA .. "ShyRogueSmall",
	savedVariables = "ShyRogueDB",
	share = { settings = "combo lockboxes poisons" },   -- what a setup code carries
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {
		poisons = {
			shown = true,
			mainHand = "instant",
			offHand = "instant",
			warnMinutes = 3,
			warnCharges = 10,
			lowStock = 5,
		},
		combo = { shown = true, when = "target" },   -- target | combat | always
		lockboxes = { shown = true },
	},
})
ns.T = T

ns.isRogue = select(2, UnitClass("player")) == "ROGUE"

-- Item IDs from the 1.60.1 game data, lowest rank first. ShyDock reads the keys, so don't rename them.
ns.POISONS = {
	{ key = "instant",     name = "Instant Poison",      items = { 6947, 6949, 6950, 8926, 8927, 8928 } },
	{ key = "deadly",      name = "Deadly Poison",       items = { 2892, 2893, 8984, 8985, 20844 } },
	{ key = "crippling",   name = "Crippling Poison",    items = { 3775, 3776 } },
	{ key = "mindnumbing", name = "Mind-numbing Poison", items = { 5237, 6951, 9186 } },
	{ key = "wound",       name = "Wound Poison",        items = { 10918, 10920, 10921, 10922 } },
	{ key = "occult",      name = "Occult Poison",       items = { 226374, 234444 } },
	{ key = "numbing",     name = "Numbing Poison",      items = { 217346 } },
	{ key = "sebacious",   name = "Sebacious Poison",    items = { 217345 } },
	{ key = "atrophic",    name = "Atrophic Poison",     items = { 217347 } },
}

ns.SPELL_POISONS = 2842   -- the skill to make and use poisons, learned at level 20 or later
ns.SPELL_PICK_LOCK = 1804
ns.SPELL_PICK_POCKET = 921
ns.SKILL_LOCKPICKING = 633

function ns.Money(copper)
	return Shy.UI.Money(copper)
end

ns.refreshers = {}
function ns.Refresh()
	for _, fn in ipairs(ns.refreshers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:OnLoad()
	ShyRogueCharDB = ShyRogueCharDB or {}
	Shy.MergeDefaults(ShyRogueCharDB, { money = 0, items = 0, value = 0 })
end

function T:OnLogin()
	if not ns.isRogue then return end
	ns.SetupPoisons()
	ns.SetupCombo()
	ns.SetupThief()
end

-- Joins the swing bar after login, or as soon as ShyDock is turned on.
T:With("ShyDock", nil, function() if ns.isRogue then ns.SetupSwing() end end)

-- True while the poison box does the reminding, so nothing else needs to. False until poisons are learned.
function T:Poisons()
	return ns.poisonsReady and T.db.poisons.shown or false
end

if ns.isRogue then
	-- Pick pocket totals, for debugging. Left out of the command list.
	T:Command("loot", nil, function() ns.PrintLoot() end)
end
