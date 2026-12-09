-- ShyWarlock: a warlock's keys laid out once for every level (Keys.lua). Loaded for your class alone.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyWarlock\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Warlock",
	category = "combat",
	icon = MEDIA .. "ShyWarlock",
	smallIcon = MEDIA .. "ShyWarlockSmall",
	savedVariables = "ShyWarlockDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- the macros made for your keys are no setting: a reset keeps them yours
	defaults = {},
})
ns.T = T

ns.isWarlock = select(2, UnitClass("player")) == "WARLOCK"

-- (Your keys come with ShyKeys, whenever it's on: Keys.lua.)
