-- The choices for our cooldown manager (the "vessel" in this addon's code): sizes, the tracked bars' side and what
-- shows. Used by the picker (Picker.lua), the Edit Mode panel (Pieces.lua) and Settings (Options.lua).

local ADDON, ns = ...

local V = ns.Vessel or {}
ns.Vessel = V

V.SIZES = { "small", "medium", "large" }
V.SIDES = { "left", "right" }
V.SCALES = { small = 0.85, medium = 1, large = 1.25 }
V.NAMES = {
	small = "Small", medium = "Medium", large = "Large",
	left = "Left", right = "Right",
}
V.WORDS = {
	small = "Smaller icons and bars.",
	medium = "The normal size.",
	large = "Bigger icons and bars, easier to read.",
	left = "Tracked bars hang off the left side.",
	right = "Tracked bars hang off the right side.",
}

-- The picker's checkboxes. Each key is also a Settings row (Options.lua). Health and power has no `enabled` because
-- the game shows it without our cooldown manager too.
local function Plated()
	if ns.Layout.Plated() then return true end
	return false, "Use our cooldown manager to switch these."
end
V.SWITCHES = {
	{ key = "cooldowns", label = "Cooldowns", desc = "Your main cooldowns, in the row under your character.", enabled = Plated },
	{ key = "utility", label = "Utility", desc = "Your smaller cooldowns, in the bottom row.", enabled = Plated },
	{ key = "trackedBuffs", label = "Tracked buffs", desc = "Buffs you track, as icons.", enabled = Plated },
	{ key = "trackedBars", label = "Tracked bars", desc = "Buffs you track, as bars with their time left.", enabled = Plated },
	{ key = "swing", label = "Swing timer", desc = "A bar for each weapon while you swing.", enabled = Plated },
	{ key = "display", label = "Health and power", desc = "Your health and power in the cooldown manager too." },
}
-- Returns the current settings as { key = true or false }.
function V.Switched()
	local T, out = ns.T, {}
	for _, def in ipairs(V.SWITCHES) do out[def.key] = T.db[def.key] and true or false end
	return out
end

-- Returns the named size for a scale. nil when it's between two, which the Edit Mode slider allows.
function V.SizeOf(scale)
	for key, each in pairs(V.SCALES) do
		if math.abs(each - scale) < 0.001 then return key end
	end
	return nil
end
