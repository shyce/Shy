-- ShyMage: a mage's keys laid out for every level (Keys.lua). Loads only for mages.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyMage\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Mage",
	category = "combat",
	icon = MEDIA .. "ShyMage",
	smallIcon = MEDIA .. "ShyMageSmall",
	savedVariables = "ShyMageDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {},
})
ns.T = T

ns.isMage = select(2, UnitClass("player")) == "MAGE"
