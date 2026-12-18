-- ShyDruid: a druid's keys laid out for every level (Keys.lua). Loads only for druids.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyDruid\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Druid",
	category = "combat",
	icon = MEDIA .. "ShyDruid",
	smallIcon = MEDIA .. "ShyDruidSmall",
	savedVariables = "ShyDruidDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {},
})
ns.T = T

ns.isDruid = select(2, UnitClass("player")) == "DRUID"
