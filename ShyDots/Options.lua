-- Settings: the on switch, the learned tick sizes and the report.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

-- A finisher has a tick size for each combo count ("1943x3"), and a spell can have a length. Count each spell once.
local function Learned()
	local spells, sizes = {}, 0
	for _, learned in ipairs({ T.db.ticks, T.db.spans }) do
		for key in pairs(learned) do
			local spell = tostring(key):match("^%d+") or tostring(key)
			if not spells[spell] then spells[spell], sizes = true, sizes + 1 end
		end
	end
	if sizes == 0 then return "None yet" end
	return sizes == 1 and "1 spell" or sizes .. " spells"
end

T:Settings({
	-- Learned sizes aren't settings, so Defaults keeps them.
	reset = function()
		local ticks, spans = T.db.ticks, T.db.spans
		T:ResetDB()
		T.db.ticks, T.db.spans = ticks, spans
		T:Apply()
	end,
	{ key = "on", label = "Track your DoTs", words = "damage over time bleed poison dead kill",
		desc = "Shows what your DoTs still have to deal on a mob's health bar. A check appears once it's enough to kill." },
	{ note = "Each spell shows in its school's color. Nameplates and your unit frames each have their own switch for it." },
	{ id = "forget", label = "Tick sizes", button = "Forget", confirm = true, words = "learned reset", says = Learned,
		run = function() T:Forget() end,
		desc = "Your spells' tick sizes are learned as you fight. Forget them after a big gear or talent change." },
	{ id = "report", label = "Report", button = "Copy", words = "debug tracked",
		run = function() Shy.UI.ShowCopyBox("ShyDots", T:Report()) end,
		desc = "What's being tracked right now, to copy." },
})
