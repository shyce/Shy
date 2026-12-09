-- ShyShaman: a shaman's keys laid out once for every level (Keys.lua). Loaded for your class alone.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyShaman\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Shaman",
	category = "combat",
	icon = MEDIA .. "ShyShaman",
	smallIcon = MEDIA .. "ShyShamanSmall",
	savedVariables = "ShyShamanDB",
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- the macros made for your keys are no setting: a reset keeps them yours
	defaults = {},
})
ns.T = T

ns.isShaman = select(2, UnitClass("player")) == "SHAMAN"

-- (Your keys come with ShyKeys, whenever it's on: Keys.lua.)
