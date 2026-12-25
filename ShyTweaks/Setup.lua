-- The tweaks page of the setup window (Shy.Setup.Questions). It lists every tweak except the ones that stand down.

local ADDON, ns = ...

-- { tweak id, the text under its name }. Finish sets these as the page shows them, even if you didn't touch them.
-- The other tweaks change only if you click them.
ns.ASKED = {
	{ "cameraDistance",     "Zoom the camera out further" },
	{ "hideErrors",         "No red \"Not enough energy\" spam" },
	{ "skipGossip",         "Straight to the vendor or flight map" },
	{ "lootConfirm",        "No \"this will bind to you\" popups" },
	{ "autoRepair",         "Repair at any vendor who can" },
	{ "partyInvites",       "Join when a friend or guildmate invites" },
	{ "declineDuels",       "Decline duel requests" },
	{ "acceptRes",          "Take a resurrection out of combat" },
	{ "acceptSummon",       "Accept summons out of combat" },
}

local function Items()
	local lines = {}
	for _, entry in ipairs(ns.ASKED) do lines[entry[1]] = entry[2] end
	local items = {}
	for _, f in ipairs(ns.features) do
		if not f:Away() then
			items[#items + 1] = {
				key = f.id, group = f.category, title = f.title, desc = f.desc,
				ask = lines[f.id] ~= nil, say = lines[f.id],
				get = function() return f:IsOn() and true or false end,
				-- Through the settings list, so the row and its listeners hear it.
				set = function(on) Shy.Settings.Change("Tweaks", "features." .. f.id, on and true or false) end,
			}
		end
	end
	return items
end

Shy.Setup.Questions({
	id = "tweaks", order = 25, title = "Tweaks", noun = "tweaks", tab = "game",
	lead = "Every tweak, by category, set to sensible defaults. Type to find one, and tick the ones you like.",
	groups = ns.CATEGORIES,
	items = Items,
})
