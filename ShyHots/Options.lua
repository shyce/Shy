-- Settings: the on switch, the learned heal sizes and the report.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

-- One spell can have a tick size, a heal size and a length. Count each spell once.
local function Learned()
	local spells, sizes = {}, 0
	for _, learned in ipairs({ T.db.shares, T.db.heals, T.db.spans }) do
		for spell in pairs(learned) do
			if not spells[spell] then spells[spell], sizes = true, sizes + 1 end
		end
	end
	if sizes == 0 then return "None yet" end
	return sizes == 1 and "1 spell" or sizes .. " spells"
end

T:Settings({
	-- Learned sizes aren't settings, so Defaults keeps them.
	reset = function()
		local db = T.db
		local shares, family, spans, heals, healFamily = db.shares, db.family, db.spans, db.heals, db.healFamily
		T:ResetDB()
		db = T.db
		db.shares, db.family, db.spans, db.heals, db.healFamily = shares, family, spans, heals, healFamily
		T:Apply()
	end,
	{ key = "on", label = "Track your HoTs", words = "healing over time renew rejuvenation overheal wasted",
		desc = "Shows how much your HoTs still have to heal, past the end of a friend's health. Overheal wraps back over the bar." },
	{ note = "Each spell shows in its color, gold for holy and green for nature. Your unit frames have their own switch for it." },
	{ id = "forget", label = "Heal sizes", button = "Forget", confirm = true, words = "learned reset tick talents", says = Learned,
		run = function() T:Forget() end,
		desc = "Your heal and tick sizes are learned out of combat. Forget them after a talent change." },
	{ id = "report", label = "Report", button = "Copy", words = "debug tracked",
		run = function() Shy.UI.ShowCopyBox("ShyHots", T:Report()) end,
		desc = "What's being tracked right now, to copy." },
})
