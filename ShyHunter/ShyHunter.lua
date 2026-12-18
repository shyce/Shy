-- ShyHunter: a hunter's keys laid out for every level (Keys.lua). Loads only for hunters.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyHunter\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Hunter",
	category = "combat",
	icon = MEDIA .. "ShyHunter",
	smallIcon = MEDIA .. "ShyHunterSmall",
	savedVariables = "ShyHunterDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {},
})
ns.T = T

ns.isHunter = select(2, UnitClass("player")) == "HUNTER"
