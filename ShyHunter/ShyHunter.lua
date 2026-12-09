-- ShyHunter: a hunter's keys laid out once for every level (Keys.lua). Loaded for your class alone.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyHunter\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Hunter",
	category = "combat",
	icon = MEDIA .. "ShyHunter",
	smallIcon = MEDIA .. "ShyHunterSmall",
	savedVariables = "ShyHunterDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- the macros made for your keys are no setting: a reset keeps them yours
	defaults = {},
})
ns.T = T

ns.isHunter = select(2, UnitClass("player")) == "HUNTER"

-- (Your keys come with ShyKeys, whenever it's on: Keys.lua.)
