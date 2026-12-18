-- ShyPriest: a priest's keys laid out for every level (Keys.lua). Loads only for priests.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyPriest\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Priest",
	category = "combat",
	icon = MEDIA .. "ShyPriest",
	smallIcon = MEDIA .. "ShyPriestSmall",
	savedVariables = "ShyPriestDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {},
})
ns.T = T

ns.isPriest = select(2, UnitClass("player")) == "PRIEST"
