-- ShyPriest: a priest's keys laid out once for every level (Keys.lua). Loaded for your class alone.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyPriest\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Priest",
	category = "combat",
	icon = MEDIA .. "ShyPriest",
	smallIcon = MEDIA .. "ShyPriestSmall",
	savedVariables = "ShyPriestDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- the macros made for your keys are no setting: a reset keeps them yours
	defaults = {},
})
ns.T = T

ns.isPriest = select(2, UnitClass("player")) == "PRIEST"

-- (Your keys come with ShyKeys, whenever it's on: Keys.lua.)
