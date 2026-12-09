-- ShyDruid: a druid's keys laid out once for every level (Keys.lua). Loaded for your class alone.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyDruid\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Druid",
	category = "combat",
	icon = MEDIA .. "ShyDruid",
	smallIcon = MEDIA .. "ShyDruidSmall",
	savedVariables = "ShyDruidDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- the macros made for your keys are no setting: a reset keeps them yours
	defaults = {},
})
ns.T = T

ns.isDruid = select(2, UnitClass("player")) == "DRUID"

-- (Your keys come with ShyKeys, whenever it's on: Keys.lua.)
