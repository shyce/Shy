-- ShyWay's settings: the one place for how your ways are worked out and what friends may send you. The minimap's
-- foot and the group piece switch the same things where you are.

local Way = Shy.Way
local T = Shy.addons.Way

T:Settings({
	apply = function() end,
	reset = function()
		Way.SetPaths("high")
		Way.Share.SetOn(true)
	end,

	{ section = "Your routes" },
	-- (Roads are a choice only where the land is known: the ground packs, a download of their own.)
	{ note = "Your routes go straight to each step. Install ShyWay Ground and they follow the land and its roads.",
		shown = function() return not Way.Grounds() end },
	{ id = "paths", label = "Paths", default = "high", words = "roads shortest route",
		shown = function() return Way.Grounds() end,
		items = Way.PATHS,
		get = function() return Way.Paths() or "high" end, set = function(v) Way.SetPaths(v) end,
		desc = "Keeps you on roads until you're near your step. You can change it at the foot of your minimap too." },

	{ section = "Friends" },
	{ id = "routes", label = "Suggested routes", default = true, words = "shared pin offer",
		get = function() return Way.Share.On() end, set = function(v) Way.Share.SetOn(v) end,
		desc = "When a friend or someone in your group shares a pin, you can take it as a route or pass." },
})
