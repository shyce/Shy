-- Settings: prices on crate tooltips, and the crates window.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

T:Settings({
	{ key = "tooltip", label = "Prices on tooltips", words = "waylaid crate tooltip price bundle",
		desc = "A crate's tooltip shows what fills it and what that costs." },
	{ id = "open", label = "Your crates", button = "Open", words = "waylaid crate fill read label",
		run = function() T:Open() end,
		-- /shy crates and the info bar refuse while it's off, so this does too.
		enabled = function() return not T.asleep, "Waylaid Crates is off." end,
		desc = "See the crates in your bags and fill them." },
})
