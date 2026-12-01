-- The cooldown manager's choices: its size and the tracked bars' side, their names and words, for the
-- picker (Picker.lua) and the editor's panel (Pieces.lua). It has one layout (Layout.lua's L.Seated).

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

-- What shows under your character: each row of the game's cooldown manager, the swing timer and the personal
-- resource display, as the Settings rows of the same keys switch them (Options.lua). Off, a piece is gone and the
-- rest stay. To have one stand on its own, take the cooldown manager apart.
-- The plate's own pieces are switched one by one while our cooldown manager is in use (`plated`).
local function Plated()
	if ns.Layout.Plated() then return true end
	return false, "Use our cooldown manager to switch these."
end
V.SWITCHES = {
	{ key = "cooldowns", label = "Cooldowns", desc = "Your main cooldowns, in the row under your character.", enabled = Plated },
	{ key = "utility", label = "Utility", desc = "Your smaller cooldowns, in the row of tiles.", enabled = Plated },
	{ key = "trackedBuffs", label = "Tracked buffs", desc = "Buffs you track, as icons.", enabled = Plated },
	{ key = "trackedBars", label = "Tracked bars", desc = "Buffs you track, as bars with their time left.", enabled = Plated },
	{ key = "swing", label = "Swing timer", desc = "A bar for each weapon while you swing.", enabled = Plated },
	{ key = "display", label = "Health and power", desc = "Your health and power in the cooldown manager too." },
}
-- The picks as the settings have them now.
function V.Switched()
	local T, out = ns.T, {}
	for _, def in ipairs(V.SWITCHES) do out[def.key] = T.db[def.key] and true or false end
	return out
end

-- The size chip a scale stands for, or nil between them.
function V.SizeOf(scale)
	for key, each in pairs(V.SCALES) do
		if math.abs(each - scale) < 0.001 then return key end
	end
	return nil
end
