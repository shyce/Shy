-- Settings: a way to your keys. Every class sets them in the Keys room.

local ADDON, ns = ...
local T = ns.T

T:Settings({
	{ id = "keys", label = "Your keys", button = "Open", needs = "Keys",
		words = "hotkeys bindings macros bars layout abilities",
		shown = function() return ns.isWarlock end,
		run = function() Shy.Hub.Open("keys") end,
		desc = "See what each key does, set them up, or put them back." },
	{ note = "This one is for warlocks. It does nothing on this character.", shown = function() return not ns.isWarlock end },
})
