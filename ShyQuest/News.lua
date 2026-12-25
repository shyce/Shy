-- What's new in a release, shown once after a login (Shy.News). `off` lists the things in it that this character has
-- switched off, each with a button to switch it back on.

local ADDON, ns = ...
local T, R = ns.T, ns.Route

if not (Shy.News and Shy.News.Add) then return end

-- An errand can be off in two ways: hidden from its row (R.Hush), or switched off in T.db[group][key]. It gets one line
-- either way, and its button undoes both.
local function Errand(out, id, group, key, text)
	local hushed, off = R.Hushed(id), group ~= nil and T.db[group][key] == false
	if not (hushed or off) then return end
	out[#out + 1] = { text = text, on = function()
		if hushed then R.Hush(id, false) end
		if off then Shy.Settings.Change("Quest", group .. "." .. key, true) end
	end }
end

Shy.News.Add({
	id = "shyquest-5.2.6", release = "5.2.6", addon = ADDON,
	title = "Your quest window", icon = ns.MEDIA .. "ShyQuestMark",
	lines = {
		"Class quests get a separate row. It shows what you'll learn and picks the giver that fits your route.",
		"Your hearthstone, flight paths and bank trips go first again when they save time.",
		"In town you're reminded to buy water below half a stack.",
	},
	off = function()
		local out = {}
		if not ns.char then return out end
		Errand(out, "classquest", "classQuests", "on", "Your class quests")
		Errand(out, "hearth", "hearth", "on", "Hearth when it saves time")
		Errand(out, "sethome", nil, nil, R.ErrandName("sethome") or "Setting your home inn")
		if not Shy.Way.missing then Errand(out, "flightpath", "flights", "on", "Flight paths along the way") end
		Errand(out, "bank", "stash", "take", "Fetch quest items from bank and mailbox")
		Errand(out, "mailbox", nil, nil, R.ErrandName("mailbox") or "Quest items in your mailbox")
		Errand(out, "supplies", "supplies", "on", "Restock when food, water or reagents run low")
		return out
	end,
})
