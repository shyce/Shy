-- ShyShaman: a shaman's keys laid out for every level (Keys.lua). Loads only for shamans.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyShaman\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Shaman",
	category = "combat",
	icon = MEDIA .. "ShyShaman",
	smallIcon = MEDIA .. "ShyShamanSmall",
	savedVariables = "ShyShamanDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	defaults = {},
})
ns.T = T

ns.isShaman = select(2, UnitClass("player")) == "SHAMAN"
