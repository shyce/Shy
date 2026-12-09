-- ShyMage: a mage's keys laid out once for every level (Keys.lua). Loaded for your class alone.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyMage\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Mage",
	category = "combat",
	icon = MEDIA .. "ShyMage",
	smallIcon = MEDIA .. "ShyMageSmall",
	savedVariables = "ShyMageDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- the macros made for your keys are no setting: a reset keeps them yours
	defaults = {},
})
ns.T = T

ns.isMage = select(2, UnitClass("player")) == "MAGE"

-- (Your keys come with ShyKeys, whenever it's on: Keys.lua.)
