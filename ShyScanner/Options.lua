-- The settings list and the /shy scanner commands.

local _, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

local function MutedCount()
	local n = 0
	for _, v in pairs(T.db and T.db.muted or {}) do
		if v then n = n + 1 end
	end
	return n
end

-- One creature at a time through T:SetMuted, so the map and the plates hear each one.
local function ClearMuted()
	local ids = {}
	for id, on in pairs(T.db.muted) do
		if on then ids[#ids + 1] = id end
	end
	for _, id in ipairs(ids) do T:SetMuted(id, false) end
	return #ids
end

T:Settings({
	apply = function() ns.Apply() end,

	{ section = "What to watch for" },
	{ key = "rares", label = "Rare creatures", words = "rare elite silver dragon spawn",
		desc = "Alert in the head when a rare creature appears nearby." },
	{ key = "quests", label = "Elusive quest spawns", needs = "Quest", words = "quest starter stealth scattered roamer",
		desc = "Watch for scattered quest mobs as you pass through their zone instead of walking every spawn." },
	{ key = "plates", label = "Marks on nameplates", words = "nameplate icon horn rare",
		desc = "Put the rare emblem on a rare creature's nameplate." },
	{ key = "share", label = "Share with your party", words = "group sync party sighting",
		desc = "Tell your party when you spot something, and hear about theirs. They need these addons too." },

	{ section = "In the head" },
	{ key = "sound", label = "Alert sound", words = "audio chime warning mute",
		items = {
			{ value = "raid", text = "Warning" },
			{ value = "ping", text = "Ping" },
			{ value = "ready", text = "Chime" },
			{ value = "none", text = "Silent" },
		},
		desc = "Which sound plays when something you watch for turns up." },
	{ key = "flash", label = "Flash taskbar icon", words = "window alt tab background",
		desc = "Light the game's icon on your taskbar when a creature is spotted." },
	{ key = "hold", label = "Time on screen", min = 5, max = 30, step = 1,
		format = function(v) return v .. "s" end,
		desc = "How long a sighting stays in the head before it moves to recent sightings." },
	{ key = "cooldown", label = "Quiet time", min = 30, max = 300, step = 15,
		format = function(v) return v .. "s" end,
		desc = "How long before the same creature can ring the alert again." },
	{ id = "test", label = "Test alert", button = "Play",
		run = function() T:Test() end,
		desc = "Show a sample sighting in the head right now." },

	{ section = "Sweep key and marking" },
	{ key = "autoMark", label = "Auto-mark nearby mobs", words = "raid target skull moon quest",
		desc = "Put raid markers on nearby quest mobs and rares when you press your target or sweep key." },
	{ key = "markInGroup", label = "Mark while grouped", sub = true,
		enabled = function() return T.db.autoMark end,
		desc = "Keep auto-marking nearby quest mobs and rares while you're in a party or raid." },
	{ key = "range", label = "Sweep reach", min = 60, max = 180, step = 10, settle = true,
		format = function(v) return v .. " yd" end,
		desc = "How close you need to be to a spawn point for the sweep key to look for it." },

	{ section = "Muted creatures" },
	{ id = "unmute", label = "Muted alerts", button = "Clear all",
		says = function()
			local n = MutedCount()
			return n == 0 and "None" or (n .. " muted")
		end,
		enabled = function() return MutedCount() > 0 end,
		run = function() ClearMuted() end,
		desc = "Turn alerts back on for every creature you muted." },
})

T:Command("test", "show a sample sighting in the head", function(rest)
	T:Test(tonumber(rest))
end)

T:Command("clear", "clear recent sightings", function()
	wipe(ns.sightings)
	if ns.Head and ns.Head.DismissVoice then ns.Head.DismissVoice() end
	if ns.Head and ns.Head.RefreshNotice then ns.Head.RefreshNotice() end
	T:Print("cleared recent sightings.")
end)

T:Command("unmute", "unmute every creature you muted", function()
	local n = ClearMuted()
	T:Print(n > 0 and ("unmuted %d %s."):format(n, n == 1 and "creature" or "creatures") or "nothing was muted.")
end)
