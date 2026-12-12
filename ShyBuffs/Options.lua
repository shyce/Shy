-- Settings, by the question you bring: what's on you, what you're missing, whom you ask, what's on your target,
-- and what you never want to see.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

-- The row beside the minimap is up: your buffs, your debuffs or both.
local function Beside()
	if T.db.shelf or T.db.debuffs then return true end
	return false, "Your buffs and debuffs are both in the game's own rows."
end

-- Yours stand at the end of that row, a party member's on their frame.
local function Reminded()
	if Beside() then return true end
	local frames = Shy.addons.Frames
	if frames and frames.EachFrame and not (ns.Grid and ns.Grid.On()) then return true end
	return false, "Needs your buffs or debuffs beside the minimap."
end

-- Asking for buffs works through the missing ones beside the minimap.
local function Asks()
	if not T.db.missing then return false, "Needs Missing buffs on." end
	return Reminded()
end

-- The rows on your frames are up.
local function Framed()
	if T.db.frames then return true end
	return false, "Needs On unit frames on."
end

local function Class()
	local _, class = UnitClass("player")
	return class
end

-- One of your class's reminders: where it shows, or off. `who`: the classes it is for (none: every class).
local WHERE = {
	{ value = "all", text = "Everywhere" },
	{ value = "group", text = "Dungeons and raids" },
	{ value = "off", text = "Off" },
}
local function Reminder(key, label, who, desc, words)
	return { key = "remind." .. key, label = label, items = WHERE, sub = true, enabled = Asks, words = words, desc = desc,
		shown = function()
			local class = Class()
			if type(who) == "function" then return who(class) end
			return who == nil or who == class
		end }
end

local position = Shy.Settings.Layout("Move your buffs and debuffs.", "shybuffs-shelf")
position.enabled = Beside

local list = {
	-- (Whether the size was carried over from an old save is not a setting: Defaults keeps it.)
	reset = function()
		T:ResetDB()
		T.db.grown = true
		T:Apply()
		if ns.Never then ns.Never.Clear() end
	end,
	{ section = "What's on you" },
	{ key = "look", piece = "shybuffs-shelf", label = "Buffs", default = "run", words = "icons pills bars watch shelf style",
		items = {
			{ value = "run", text = "Icons" },
			{ value = "pills", text = "Pills" },
			{ value = "bars", text = "Bars" },
			{ value = "watch", text = "Watch" },
			{ value = "off", text = "The default row" },
		},
		get = function()
			if not T.db.shelf then return "off" end
			return T.db.look
		end,
		set = function(v)
			T.db.shelf = v ~= "off"
			if v ~= "off" then T.db.look = v end
		end,
		desc = "How your buffs look. The one running out soonest sits next to the minimap." },
	{ key = "debuffs", label = "Debuffs", desc = "Your debuffs go under your buffs, in the same style. With this off, they stay in the game's row." },
	-- (Told by its own name: a window's size is how many icons it holds, and Edit Mode has that.)
	{ id = "icons", piece = { "shybuffs-shelf", "shybuffs-debuffs" }, label = "Icon size", min = 20, max = 44, step = 2, settle = true,
		enabled = Beside, words = "size big small scale",
		get = function() return T.db.size end,
		set = function(v) T.db.size = v end,
		default = function() return T.defaults.size end,
		desc = "How big the icons are." },
	position,
	{ note = "A debuff's frame is the color of its type. Right-click a buff to remove it. Changes you make in a fight kick in after it." },

	{ section = "What you're missing" },
	{ key = "missing", piece = "shybuffs-shelf", label = "Missing buffs", words = "intellect fortitude spirit mark of the wild blessing ask whisper armor aura reminder remind forgot",
		enabled = Reminded,
		desc = "Shows what you forgot to put up, and buffs someone near can give. Click a bright one to fix it, a gold one to ask." },
	Reminder("righteousFury", "Righteous Fury", "PALADIN", "Reminds you while you tank.", "paladin tank threat"),
	Reminder("paladinAura", "Your aura", "PALADIN", "Reminds you when no aura of yours is running.", "paladin devotion retribution concentration"),
	Reminder("seal", "Seal", "PALADIN", "Reminds you when you face an enemy with no seal up.", "paladin righteousness command"),
	Reminder("innerFire", "Inner Fire", "PRIEST", "Reminds you when Inner Fire is down.", "priest armor"),
	Reminder("shadowguard", "Shadowguard", "PRIEST", "Reminds you when Shadowguard is down, if you have it.", "priest troll"),
	Reminder("touchOfWeakness", "Touch of Weakness", "PRIEST", "Reminds you when Touch of Weakness is down, if you have it.", "priest undead"),
	Reminder("mageArmor", "Mage armor", "MAGE", "Reminds you when no armor is up. A click casts the one you wore last.", "frost ice armor"),
	Reminder("demonArmor", "Demon armor", "WARLOCK", "Reminds you when no armor is up. A click casts the one you wore last.", "demon skin fel"),
	Reminder("lightningShield", "Shaman shield", "SHAMAN", "Reminds you when no shield is up. A click casts the one you wore last.", "lightning water shield"),
	Reminder("hunterAspect", "Aspect", "HUNTER", "Reminds you when no aspect is up. A click casts the one you fight in.", "hawk monkey cheetah"),
	Reminder("trueshotAura", "Trueshot Aura", "HUNTER", "Reminds you when nobody's Trueshot Aura is on you.", "hunter marksmanship"),
	Reminder("imbue", "Weapon spell", "SHAMAN", "Reminds you when your weapon has no spell on it. A click casts the one you used last.", "imbue windfury flametongue rockbiter frostbrand"),
	Reminder("poison", "Poisons", function(class) return class == "ROGUE" and not (ns.Remind and ns.Remind.RoguesBox()) end,
		"Reminds you when a weapon has no poison on it and you carry some. Before poisons, a stone that fits.", "rogue instant deadly crippling sharpening stone"),
	Reminder("coat", "Stones and oils", function(class) return class ~= "SHAMAN" and class ~= "ROGUE" end,
		"Reminds you when you carry a stone or oil that fits your weapon and it has none on.", "sharpening weightstone wizard mana oil weapon"),
	Reminder("food", "Food buff", nil, "Reminds you to eat when you carry food that leaves a buff. A click eats the best.", "well fed eat cooking"),
	Reminder("pet", "Your pet", function(class) return class == "HUNTER" or class == "WARLOCK" end,
		"Reminds you when your pet is gone, dead or unhappy. A click calls, revives or feeds it.", "hunter warlock demon summon call revive feed happiness"),
	{ note = "Reminders stay quiet in town, on a mount or a flight, and at a bank, mailbox or vendor. A ready check shows them all." },
	{ key = "give", piece = "shybuffs-shelf", label = "Buff your group", words = "blessing fortitude intellect mark of the wild buff party raid key",
		enabled = Beside,
		desc = "Shows the buffs you give, with how many near you need each. Click one to buff the next person." },
	{ key = "offer", label = "Buff your target", words = "target stranger passing blessing kings wisdom might renew",
		enabled = Reminded,
		desc = "Shows what you can cast on the friend you target, in a row under these. What they lack glows." },
	{ label = "What you give whom", button = "Choose", words = "assign blessing class might wisdom kings",
		shown = function() return ns.Assign ~= nil and ns.Assign.Any() end,
		run = function(button) ns.Assign.Open(button) end,
		desc = "Pick the buff each class gets from you. Other paladins' blessings show beside each class." },
	{ note = "Give \"Buff the next friend\" a key in the game's Key Bindings, under ShyBuffs." },

	{ section = "Asking for buffs" },
	{ key = "askNear", label = "People near you", enabled = Asks, words = "strangers city nearby plates whisper",
		desc = function()
			if C_CVar.GetCVar("nameplateShowFriendlyPlayers") ~= "1" then
				return "Friendly name plates are off, so nobody near you shows."
			end
			return "Asks anyone near you too, not just your group and your target."
		end },
	{ key = "askRank", label = "Ranks worth asking", enabled = Asks, words = "level low rank best weak",
		items = {
			{ value = "close", text = "Close to your best" },
			{ value = "best", text = "Your best only" },
			{ value = "any", text = "Any" },
		},
		desc = "Skips people too low to give you a good rank." },
	{ key = "askVoice", label = "How you ask", enabled = Asks, words = "words wording voice polite short whisper",
		items = {
			{ value = "friendly", text = "Friendly" },
			{ value = "short", text = "Short" },
			{ value = "polite", text = "Polite" },
		},
		desc = function()
			local says = {
				friendly = "\"Hi Ruth, can I get Stamina from you?\"",
				short = "\"Stamina please?\"",
				polite = "\"Hello Ruth, may I have Stamina, please?\"",
			}
			return "Your whispers sound like " .. (says[T.db.askVoice] or says.friendly)
		end },
	{ key = "askThanks", label = "Thank them", enabled = Asks, words = "thanks thank you whisper polite",
		desc = "Whispers a thank-you a moment after what you asked for comes." },
	{ key = "askNext", label = "Ask again after", min = 30, max = 120, step = 15, settle = true, enabled = Asks,
		words = "wait countdown ring button", format = function(v) return ("%d s"):format(v) end,
		desc = "How long after an ask before the ask button lights again." },
	{ key = "askAgain", label = "Marked as asked", min = 1, max = 5, step = 1, settle = true, enabled = Asks,
		words = "wait spam pester same person again", format = function(v) return ("%d min"):format(v) end,
		desc = "How long someone you asked says so in the list, and waits at its end." },
	{ key = "askBlessings", label = "Blessings", enabled = Asks, words = "paladin kings might wisdom",
		desc = "Offers to ask a paladin for the blessing that suits you." },
	{ key = "wish", label = "Blessing you'd like", words = "paladin kings might wisdom prefer preference want",
		items = {
			{ value = "auto", text = "As your build" },
			{ value = "kings", text = "Kings" },
			{ value = "might", text = "Might" },
			{ value = "wisdom", text = "Wisdom" },
		},
		desc = "Paladins in your group give you this one first." },
	{ key = "askNowThen", label = "Now-and-then buffs", enabled = Asks,
		words = "water breathing walking unending breath fear ward invisibility",
		desc = "Offers Water Breathing, Water Walking, Fear Ward and the like when they'd help." },
	{ key = "askFare", label = "Water and food", enabled = Asks, words = "mage conjure drink eat bread",
		desc = "Offers to ask a mage when your bags hold none good for your level." },
	{ key = "askStones", label = "Healthstones", enabled = Asks, words = "warlock healthstone",
		desc = "Offers to ask a warlock when you carry no healthstone." },

	{ section = "What's on your target", needs = "Frames" },
	{ key = "frames", label = "On unit frames", words = "buffs debuffs target party focus",
		desc = "Puts buffs and debuffs on your frame, your target's and your party's." },
	{ key = "rows.target.lead", label = "Target debuffs", sub = true, enabled = Framed, words = "mine yours only everyone dots",
		items = {
			{ value = "mine", text = "Yours first" },
			{ value = "only", text = "Only yours" },
			{ value = "all", text = "Everyone's" },
		},
		desc = "Whose debuffs show on your target. Yours first puts them ahead of everyone else's." },
	{ key = "rows.target.most", label = "Debuffs at most", sub = true, min = 4, max = 24, step = 2, settle = true, enabled = Framed,
		words = "count how many limit", desc = "The most debuffs your target shows. They never pass the room over its frame." },
	{ key = "rows.target.buffs", label = "Target buffs", sub = true, enabled = Framed, words = "purge dispel steal magic",
		items = {
			{ value = "all", text = "All" },
			{ value = "magic", text = "Magic only" },
			{ value = "off", text = "None" },
		},
		desc = "Which of your target's buffs show. Magic only keeps the ones that can be taken off." },
	{ key = "rows.target.size", label = "Target icons", sub = true, enabled = Framed, words = "size big small large",
		items = {
			{ value = "small", text = "Small" },
			{ value = "normal", text = "Normal" },
			{ value = "large", text = "Large, one row" },
		},
		desc = "How big the icons over your target are. Large ones stand in a single row." },
	{ key = "frameText", label = "Number size", sub = true, min = 8, max = 14, step = 1, settle = true, enabled = Framed,
		words = "font text time timer seconds", apply = function() ns.WhenFree("numbers", ns.Kit.Numbers) end,
		desc = "How big the time left on the icons over your frames is, at most: it never spills onto the next icon. The test party shows it." },
	{ key = "rows.focus.lead", label = "Focus debuffs", sub = true, enabled = Framed, words = "focus sheep polymorph crowd control dots",
		items = {
			{ value = "off", text = "None" },
			{ value = "only", text = "Only yours" },
			{ value = "mine", text = "Yours first" },
			{ value = "all", text = "Everyone's" },
		},
		desc = "A small row over your focus. Only yours shows what you put on it and how long it has left." },
	{ key = "rows.focus.buffs", label = "Focus buffs", sub = true, words = "focus purge dispel magic",
		enabled = function()
			if not T.db.frames then return false, "Needs On unit frames on." end
			if T.db.rows.focus.lead == "off" then return false, "Needs Focus debuffs on." end
			return true
		end,
		items = {
			{ value = "all", text = "All" },
			{ value = "magic", text = "Magic only" },
			{ value = "off", text = "None" },
		},
		desc = "Which of your focus's buffs show in that row." },

	{ section = "On you and your party", needs = "Frames" },
	{ key = "rows.player.short", label = "Your short buffs", enabled = Framed, words = "heal over time shield proc frame",
		desc = "Shows buffs that last under a minute on your frame, after your debuffs." },
	{ key = "rows.party.buffs", label = "Party buffs", enabled = Framed, words = "party cell frame",
		desc = "Shows each party member's buffs on their frame, after their debuffs." },
	{ key = "rows.party.removable", label = "Removable debuffs only", enabled = Framed, words = "dispel cure magic curse poison disease healer",
		desc = "Shows only the party debuffs someone can take off: magic, curses, poisons and diseases." },

	{ section = "Never show" },
	{ id = "never", label = "Never show", words = "hide filter blacklist ignore aura spell never",
		build = function(parent, width) return ns.Never.Section(parent, width) end, height = ns.Never and ns.Never.HEIGHT or 280,
		shown = function() return ns.Never ~= nil end },
	{ note = "Out of a fight, hold Shift and right-click a buff beside the minimap to hide it from there." },
	{ note = "The game lets a spell be hidden from your own buffs, your group's, and debuffs on enemies. A debuff on you or a buff on an enemy stays." },
}

-- When each piece shows: the rules every piece of the screen can wear.
local at
for index, entry in ipairs(list) do
	if entry == position then at = index end
end
if Shy.Settings.Shows and at then
	local shows = {}
	Shy.Settings.Shows(shows, "shybuffs-shelf", "Your buffs", { enabled = Beside, words = "buffs shelf minimap hide fade" })
	Shy.Settings.Shows(shows, "shybuffs-debuffs", "Your debuffs", { enabled = Beside, words = "debuffs hide fade" })
	for n, entry in ipairs(shows) do table.insert(list, at + n, entry) end
end

T:Settings(list)
