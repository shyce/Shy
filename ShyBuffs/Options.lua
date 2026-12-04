-- Settings: where your buffs and debuffs stand, and which ones show.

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

local position = Shy.Settings.Layout("Move your buffs and debuffs.")
position.enabled = Beside

T:Settings({
	-- (Whether the size was carried over from an old save is not a setting: Defaults keeps it.)
	reset = function()
		T:ResetDB()
		T.db.grown = true
		T:Apply()
	end,
	{ section = "Beside the minimap" },
	{ key = "look", label = "Buffs", default = "run", words = "icons pills bars watch shelf style",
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
	{ key = "size", label = "Size", min = 20, max = 44, step = 2, settle = true, enabled = Beside,
		desc = "How big the icons are." },
	{ key = "missing", label = "Missing buffs", words = "intellect fortitude spirit mark of the wild blessing ask whisper armor aura",
		enabled = Reminded,
		desc = "Shows a buff you lack that someone near can give. Click a bright one to cast it, or a gold one to choose whom to ask." },
	{ key = "give", label = "Buff your group", words = "blessing fortitude intellect mark of the wild buff party raid key",
		enabled = Beside,
		desc = "Shows the buffs you give, with how many near you need each. Click one to buff the next person." },
	{ key = "offer", label = "Buff your target", words = "target stranger passing blessing kings wisdom might renew",
		enabled = Reminded,
		desc = "Shows what you can cast on the friend you target, in a row under these. What they lack glows." },
	{ label = "What you give whom", button = "Choose", words = "assign blessing class might wisdom kings",
		shown = function() return ns.Assign ~= nil and ns.Assign.Any() end,
		run = function(button) ns.Assign.Open(button) end,
		desc = "Pick the buff each class gets from you. Other paladins' blessings show beside each class." },
	position,
	{ note = "A debuff's frame is the color of its type. Right-click a buff to remove it. Changes you make in a fight kick in after it." },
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

	{ section = "On your frames", needs = "Frames" },
	{ key = "frames", label = "On unit frames", words = "buffs debuffs target party",
		desc = "Puts buffs and debuffs on your frame, your target's and your party's." },
})
