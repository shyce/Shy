-- ShyPaladin: your seal's color on ShyDock's swing bar (Seal.lua), seal twisting (Twist.lua), and your keys for
-- every level (Keys.lua). Loads only for paladins.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyPaladin\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Paladin",
	category = "combat",
	icon = MEDIA .. "ShyPaladin",
	smallIcon = MEDIA .. "ShyPaladinSmall",
	savedVariables = "ShyPaladinDB",
	share = { settings = "color twist" },   -- what a setup code carries
	keep = { keysMade = true, keysBuild = true, keysBefore = true },   -- not settings, so a reset keeps your key macros
	-- twist is "off", "light", or a sound's key from Twist.lua's SOUNDS.
	defaults = { color = true, twist = "ding" },
})
ns.T = T

ns.isPaladin = select(2, UnitClass("player")) == "PALADIN"

function T:Apply()
	if ns.isPaladin then
		if ns.Seal then ns.Seal.Apply() end
		ns.Twist.Apply()
	end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

function T:OnLogin()
	if not ns.isPaladin then return end
	ns.Twist.Start()
	if ns.Seal then ns.Seal.Start() end   -- a newly added file only loads after the client restarts
end

if ns.isPaladin then
	local function Report() Shy.UI.ShowCopyBox("Your seal", ns.Twist.Report()) end
	-- Seal and twist tracking, for debugging. Left out of the command list.
	T:Command("seal", nil, Report)
	T:Command("twist", nil, Report)
end
