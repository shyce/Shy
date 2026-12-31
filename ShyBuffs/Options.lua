-- The settings, in groups: your buffs and debuffs, missing buffs, curing your party, asking for buffs, your
-- target's, and the spells never shown.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

local function Beside()
	if T.db.shelf or T.db.debuffs then return true end
	return false, "Your buffs and debuffs are both in the game's rows."
end

local function Buffed()
	if T.db.shelf then return true end
	return false, "Your buffs are in the game's row."
end

local function Debuffed()
	if T.db.debuffs then return true end
	return false, "Your debuffs are in the game's row."
end

local function NotBars()
	if T.db.look == "bars" then return false, "Bars stack one per line." end
	return true
end

local function BuffsWidth()
	local ok, why = Buffed()
	if not ok then return false, why end
	return NotBars()
end

local function DebuffsWidth()
	local ok, why = Debuffed()
	if not ok then return false, why end
	if ns.Shelf and ns.Shelf.UnderBuffs and ns.Shelf.UnderBuffs() then
		return false, "Move debuffs away from your buffs to set a width for them."
	end
	return NotBars()
end

-- Your reminders are a separate piece beside the buffs. A party member's sit on their frame.
local function Reminded()
	if Beside() then return true end
	local frames = Shy.addons.Frames
	if frames and frames.EachFrame and not (ns.Grid and ns.Grid.On()) then return true end
	return false, "Needs your buffs or debuffs beside the minimap."
end

local function MissingWidth()
	local ok, why = Beside()
	if not ok then return false, why end
	return NotBars()
end

local GROW_ITEMS = {
	{ value = "auto", text = "Auto" },
	{ value = "LEFT", text = "Left" },
	{ value = "RIGHT", text = "Right" },
}
local WRAP_ITEMS = {
	{ value = "DOWN", text = "Down" },
	{ value = "UP", text = "Up" },
}
local ASK_WRAP_ITEMS = { { value = "auto", text = "Auto" }, WRAP_ITEMS[1], WRAP_ITEMS[2] }

local function Asks()
	if not T.db.missing then return false, "Needs Missing buffs on." end
	return Reminded()
end

-- The buffs you can give are shown in the missing buffs' piece, which Missing buffs switches off as a whole.
local function Gives()
	if not T.db.missing then return false, "Needs Missing buffs on." end
	return Beside()
end

local function Framed()
	if T.db.frames then return true end
	return false, "Needs On unit frames on."
end

local function Class()
	local _, class = UnitClass("player")
	return class
end

-- One of your class's reminders: where it shows, or off. `who`: the classes it's for (none means every class).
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

local function Cures()
	return ns.Cure ~= nil and ns.Cure.Any()
end

local function Curing()
	if T.db.cure then return true end
	return false, "Needs Cure buttons on."
end

local position = Shy.Settings.Layout("Move your buffs and debuffs.", "shybuffs-shelf")
position.enabled = Beside

local list = {
	-- Whether the size was migrated from an old save isn't a setting, so Defaults keeps it.
	reset = function()
		T:ResetDB()
		T.db.grown, T.db.wrapped = true, true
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
		desc = "How your buffs look. Whatever runs out first sits next to the minimap." },
	{ key = "buffsGrow", piece = "shybuffs-shelf", label = "Buffs grow", sub = true, items = GROW_ITEMS, enabled = Buffed,
		words = "direction left right side auto",
		desc = "Which way your buffs grow. Auto picks the side with room." },
	{ key = "buffsWrap", piece = "shybuffs-shelf", label = "Buffs wrap", sub = true, items = WRAP_ITEMS, enabled = Buffed,
		words = "direction up down rows stack",
		desc = "Which way extra rows of buffs stack." },
	{ id = "buffsAcross", piece = "shybuffs-shelf", label = "Buffs per row", sub = true, min = 2, max = 20, step = 1, settle = true,
		enabled = BuffsWidth, words = "width columns line icons",
		get = function() return ns.Shelf and ns.Shelf.GetAcross and ns.Shelf.GetAcross("buffs") or 8 end,
		set = function(v) if ns.Shelf and ns.Shelf.SetAcross then ns.Shelf.SetAcross("buffs", v) end end,
		default = function() return ns.Shelf and ns.Shelf.DefaultAcross and ns.Shelf.DefaultAcross("buffs") or 8 end,
		desc = "How many buffs fit on one line before wrapping." },
	{ key = "debuffs", label = "Debuffs", desc = "Puts your debuffs in the same style. Dock them under your buffs or anywhere on screen." },
	{ key = "debuffsGrow", piece = "shybuffs-debuffs", label = "Debuffs grow", sub = true, items = GROW_ITEMS, enabled = Debuffed,
		words = "direction left right side auto",
		desc = "Which way your debuffs grow. Auto goes the same way as your buffs when they're under them, or picks the side with room." },
	{ key = "debuffsWrap", piece = "shybuffs-debuffs", label = "Debuffs wrap", sub = true, items = WRAP_ITEMS, enabled = Debuffed,
		words = "direction up down rows stack",
		desc = "Which way extra rows of debuffs stack." },
	{ id = "debuffsAcross", piece = "shybuffs-debuffs", label = "Debuffs per row", sub = true, min = 2, max = 20, step = 1, settle = true,
		enabled = DebuffsWidth, words = "width columns line icons",
		get = function() return ns.Shelf and ns.Shelf.GetAcross and ns.Shelf.GetAcross("harm") or 8 end,
		set = function(v) if ns.Shelf and ns.Shelf.SetAcross then ns.Shelf.SetAcross("harm", v) end end,
		default = function() return ns.Shelf and ns.Shelf.DefaultAcross and ns.Shelf.DefaultAcross("harm") or 8 end,
		desc = "How many debuffs fit on one line when they're away from your buffs." },
	{ id = "icons", piece = { "shybuffs-shelf", "shybuffs-debuffs", "shybuffs-missing" }, label = "Icon size", min = 20, max = 44, step = 2, settle = true,
		enabled = Beside, words = "size big small scale",
		get = function() return T.db.size end,
		set = function(v) T.db.size = v end,
		default = function() return T.defaults.size end,
		desc = "How big the icons are." },
	{ key = "fadeHandles", piece = { "shybuffs-shelf", "shybuffs-debuffs", "shybuffs-missing" }, label = "Fade toggle buttons",
		enabled = Beside, words = "fade hide handle pull toggle buttons buffs debuffs missing ask hover",
		desc = "Fades out the toggle handles for buffs, debuffs and missing buffs until you point at them or tuck a row away." },
	position,
	{ note = "A debuff's frame is the color of its type. Right-click a buff to remove it. Changes you make in a fight kick in after it." },

	{ section = "What you're missing" },
	{ key = "missing", piece = "shybuffs-missing", label = "Missing buffs", words = "intellect fortitude spirit mark of the wild blessing ask request whisper armor aura reminder remind forgot",
		enabled = Reminded,
		desc = "Shows buffs you forgot and ones someone nearby could give you. Click a bright one to cast it, a gold one to ask." },
	{ key = "missingGrow", piece = "shybuffs-missing", label = "Requests grow", sub = true, items = GROW_ITEMS, enabled = Beside,
		words = "direction left right side auto missing ask",
		desc = "Which way your missing and request buff icons grow." },
	{ key = "missingWrap", piece = "shybuffs-missing", label = "Requests wrap", sub = true, items = ASK_WRAP_ITEMS, enabled = Beside,
		words = "direction up down rows stack missing ask",
		set = function(v)
			T.db.missingWrap = v
			T.db.wrapped = true
		end,
		desc = "Which way extra rows of missing and request buffs stack. Auto follows your layout." },
	{ id = "missingAcross", piece = "shybuffs-missing", label = "Requests per row", sub = true, min = 1, max = 12, step = 1, settle = true,
		enabled = MissingWidth, words = "width columns line icons missing ask",
		get = function() return ns.Shelf and ns.Shelf.GetAcross and ns.Shelf.GetAcross("ask") or 3 end,
		set = function(v) if ns.Shelf and ns.Shelf.SetAcross then ns.Shelf.SetAcross("ask", v) end end,
		default = function() return ns.Shelf and ns.Shelf.DefaultAcross and ns.Shelf.DefaultAcross("ask") or 3 end,
		desc = "How many missing or request buffs fit on one line before wrapping." },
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
		"Reminds you when a weapon has no poison on it and you carry some. Until you learn poisons, it reminds you to use a stone instead.", "rogue instant deadly crippling sharpening stone"),
	Reminder("coat", "Stones and oils", function(class) return class ~= "SHAMAN" and class ~= "ROGUE" end,
		"Reminds you when you carry a stone or oil that fits your weapon and it has none on.", "sharpening weightstone wizard mana oil weapon"),
	Reminder("food", "Food buff", nil, "Reminds you to eat when you carry food that leaves a buff. A click eats the best.", "well fed eat cooking"),
	Reminder("pet", "Your pet", function(class) return class == "HUNTER" or class == "WARLOCK" end,
		"Reminds you when your pet is gone, dead or unhappy. A click calls, revives or feeds it.", "hunter warlock demon summon call revive feed happiness"),
	{ note = "Reminders stay quiet in town, on a mount or a flight, and at a bank, mailbox or vendor. A ready check shows them all." },
	{ key = "give", piece = "shybuffs-missing", label = "Buff your group", words = "blessing fortitude intellect mark of the wild buff party raid key",
		enabled = Gives,
		desc = "Shows the buffs you give and how many people nearby still need each. Click one to buff the next person." },
	{ key = "offer", piece = "shybuffs-missing", label = "Buff your target", words = "target stranger passing blessing kings wisdom might renew",
		enabled = Gives,
		desc = "Shows what you can cast on a friendly target, next to your missing buffs. Anything they're missing lights up." },
	{ id = "assign", label = "Who gets your buffs", button = "Choose", words = "assign blessing class might wisdom kings",
		shown = function() return ns.Assign ~= nil and ns.Assign.Any() end,
		run = function(button) ns.Assign.Open(button) end,
		desc = "Pick the buff each class gets from you. Other paladins' blessings show beside each class." },
	{ note = "Give \"Buff the next friend\" a key in the game's Key Bindings, under ShyBuffs." },

	{ section = "Curing your party", shown = Cures },
	{ key = "cure", piece = "shybuffs-cure", label = "Cure buttons", shown = Cures,
		words = "dispel decurse curse magic poison disease cleanse remove party click healer",
		desc = "A button for everyone in your party. It lights up when you can cure them, and a click does it." },
	{ key = "cureRun", piece = "shybuffs-cure", label = "Lined up", sub = true, shown = Cures, enabled = Curing,
		words = "cure row column direction across down",
		items = {
			{ value = "across", text = "In a row" },
			{ value = "down", text = "In a column" },
		},
		desc = "Whether your cure buttons stand side by side or on top of each other." },
	{ id = "cureClicks", note = "Two cures? The left half is your left click, the right half your right click. Middle-click targets them.", shown = Cures },

	{ section = "Asking for buffs" },
	{ key = "askNear", label = "People near you", enabled = Asks, words = "strangers city nearby plates whisper",
		-- Switched on by hand, it brings the plates it needs with it.
		apply = function(v)
			if v and not Shy.Settings.ByCode() and ns.GroupBuffs.PlatesOff() then ns.GroupBuffs.ShowPlates() end
			T:Apply()
		end,
		desc = "Asks anyone nearby too, not just your group and your target." },
	{ id = "nearPlates", label = "Friendly nameplates", button = "Turn on", sub = true, enabled = Asks,
		words = "strangers nearby plates names find people",
		shown = function() return T.db.askNear ~= false and ns.GroupBuffs.PlatesOff() end,
		run = function()
			ns.GroupBuffs.ShowPlates()
			ns.RefreshOptions()
		end,
		desc = "They're off, so you can't see anyone near you to ask. Turn them on to find people." },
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
		desc = "Whispers a quick thanks once you get what you asked for." },
	{ key = "askNext", label = "Between asks", min = 30, max = 120, step = 15, settle = true, enabled = Asks,
		words = "wait countdown ring button", format = function(v) return ("%d s"):format(v) end,
		desc = "How long the ask button waits before it lights up again." },
	{ key = "askAgain", label = "Same person again", min = 1, max = 5, step = 1, settle = true, enabled = Asks,
		words = "wait spam pester same person again", format = function(v) return ("%d min"):format(v) end,
		desc = "How long someone you asked stays marked in the list. They sit at the bottom until then." },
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
		desc = "Offers to ask a mage when you're out of water or food for your level." },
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
		words = "count how many limit", desc = "The most debuffs your target shows. They never spill past the space above its frame." },
	{ key = "rows.target.buffs", label = "Target buffs", sub = true, enabled = Framed, words = "purge dispel steal magic",
		items = {
			{ value = "all", text = "All" },
			{ value = "magic", text = "Magic only" },
			{ value = "off", text = "None" },
		},
		desc = "Which of your target's buffs show. Magic only shows the ones you can take off." },
	{ key = "rows.target.size", label = "Target icons", sub = true, enabled = Framed, words = "size big small large",
		items = {
			{ value = "small", text = "Small" },
			{ value = "normal", text = "Normal" },
			{ value = "large", text = "Large, one row" },
		},
		desc = "How big the icons above your target are. Large ones sit in a single row." },
	{ key = "frameText", label = "Number size", sub = true, min = 8, max = 14, step = 1, settle = true, enabled = Framed,
		words = "font text time timer seconds", apply = function() ns.WhenFree("numbers", ns.Kit.Numbers) end,
		desc = "The biggest the timers on your frame icons can get, so they never spill onto the next icon. The test party shows a preview." },
	{ key = "rows.focus.lead", label = "Focus debuffs", sub = true, enabled = Framed, words = "focus sheep polymorph crowd control dots",
		items = {
			{ value = "off", text = "None" },
			{ value = "only", text = "Only yours" },
			{ value = "mine", text = "Yours first" },
			{ value = "all", text = "Everyone's" },
		},
		desc = "A small row above your focus. Only yours shows what you've put on it and how long it has left." },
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
		build = function(parent, width, step) return ns.Never.Section(parent, width, step) end, height = ns.Never and ns.Never.HEIGHT or 280,
		shown = function() return ns.Never ~= nil end },
	{ note = "Out of combat, Shift-right-click a buff by the minimap to hide it there." },
	{ note = "The game can hide a spell from your buffs, your group's buffs and debuffs on enemies. Debuffs on you and buffs on enemies always show." },
}

-- The shared visibility rules go right after the position entry.
local at
for index, entry in ipairs(list) do
	if entry == position then at = index end
end
if Shy.Settings.Shows and at then
	local shows = {}
	Shy.Settings.Shows(shows, "shybuffs-shelf", "Your buffs", { enabled = Beside, words = "buffs shelf minimap hide fade" })
	Shy.Settings.Shows(shows, "shybuffs-debuffs", "Your debuffs", { enabled = Beside, words = "debuffs hide fade" })
	Shy.Settings.Shows(shows, "shybuffs-missing", "Buff requests", { enabled = Beside, words = "missing ask request remind hide fade" })
	Shy.Settings.Shows(shows, "shybuffs-cure", "Cure buttons", { shown = Cures, enabled = Curing, words = "dispel decurse cure hide fade" })
	for n, entry in ipairs(shows) do table.insert(list, at + n, entry) end
end

T:Settings(list)
