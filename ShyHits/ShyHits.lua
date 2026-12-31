-- ShyHits: floating damage and healing numbers beside nameplates and beside you.
-- The combat log is closed to addons on this client (C_CombatLogSecure). UNIT_COMBAT reports each hit a unit takes
-- but not its source. So by default nameplate numbers are everyone's, solo or in a party. In a raid, or where
-- "mine" is chosen, only hits that match a line of your combat log are drawn (Whose.lua).
-- API (Shy.addons.Hits): :IsOn(), :Test()

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyHits\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Hits",
	category = "combat",
	rest = { on = false },   -- off with no reload brings the game's combat text back
	icon = MEDIA .. "ShyHits",
	smallIcon = MEDIA .. "ShyHitsSmall",
	savedVariables = "ShyHitsDB",
	-- What a setup code carries. `mine` stays yours: the game's settings as you had them.
	share = { settings = "friends gainCoin gainHonor gainRep gainSkill gainXP gameFont healer lettering motion on party place plates raid schools "
		.. "size solo weigh words you", mine = "cvars" },
	defaults = {
		on = true,
		plates = true,
		you = true,
		friends = true,     -- heals on your party and your friendly target, on their unit frames
		place = "beside",   -- "beside" | "above"
		motion = "burst",   -- "burst" | "calm"
		size = 1,
		schools = true,
		weigh = true,       -- a hit well over your usual is drawn larger
		lettering = true,
		gainXP = true, gainRep = true, gainCoin = true, gainSkill = true, gainHonor = true,
		words = true,
		healer = true,
		-- Nameplates solo, in a party and in a raid: "all" (ours, everyone's hits), "mine" (ours, only what counts as yours)
		-- or "game" (Blizzard's numbers, yours only).
		solo = "all", party = "all", raid = "mine",
		gameFont = true,
		cvars = {},         -- CVar values to restore
	},
})
ns.T = T

function T:IsOn()
	return self.db ~= nil and self.db.on == true
end

local appliers = {}
function ns.OnApply(fn)
	appliers[#appliers + 1] = fn
end

function ns.Apply()
	for _, fn in ipairs(appliers) do fn() end
	if ns.RefreshOptions then ns.RefreshOptions() end
	Shy:Fire("SHY_SWITCH", "shyhits-you")   -- so its Edit Mode switch follows the setting
end

function T:Test()
	ns.Feed.Test()
end

function T:OnLoad()
	-- The engine reads this global once at login, so a change applies from the next login.
	if self.db.gameFont then DAMAGE_TEXT_FONT = Shy.FONT_ROUNDED end
end

function T:OnLogin()
	ns.Where.Start()
	ns.Feed.Start()
	if ns.Gains then ns.Gains.Start() end
end

-- Through the list, so the row's apply runs and the rest of the family hears it.
local function Switch(on)
	Shy.Settings.Change("Hits", "on", on)
	T:Print(on and "on." or "off. The game's combat text is back.")
end

T:Command("on", "turn the numbers on", function() Switch(true) end)
T:Command("off", "go back to the default combat text", function() Switch(false) end)
-- For debugging: sample hits. Not listed.
T:Command("test", nil, function() T:Test() end)
