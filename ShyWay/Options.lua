-- ShyWay's settings. The bottom of the minimap also changes Paths, and the group window changes Suggested routes.

local Way = Shy.Way
local T = Shy.addons.Way

T:Settings({
	apply = function() end,
	reset = function()
		Way.SetPaths("high")
		Way.Share.SetOn(true)
	end,

	{ section = "Your routes" },
	-- Roads need the ShyWay_Ground addons, a separate download.
	{ note = "Your routes go straight to each step. Install ShyWay Ground and they follow the land and its roads.",
		shown = function() return not Way.Grounds() end },
	{ id = "paths", label = "Paths", default = "high", words = "roads shortest route",
		shown = function() return Way.Grounds() end,
		items = Way.PATHS,
		get = function() return Way.Paths() or "high" end, set = function(v) Way.SetPaths(v) end,
		desc = "When your route keeps to the roads. You can also change it at the foot of your minimap." },

	{ section = "Friends" },
	{ id = "routes", label = "Suggested routes", default = true, words = "shared pin offer",
		get = function() return Way.Share.On() end, set = function(v) Way.Share.SetOn(v) end,
		desc = "Shows the pins your friends and group share. You can take one as a route or pass." },
})
