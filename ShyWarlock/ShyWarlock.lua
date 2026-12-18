-- ShyWarlock: a warlock's keys laid out for every level (Keys.lua). Loads only for warlocks.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyWarlock\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Warlock",
	category = "combat",
	icon = MEDIA .. "ShyWarlock",
	smallIcon = MEDIA .. "ShyWarlockSmall",
	savedVariables = "ShyWarlockDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {},
})
ns.T = T

ns.isWarlock = select(2, UnitClass("player")) == "WARLOCK"
