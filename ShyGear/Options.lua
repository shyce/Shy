-- Settings: what you gear for, where upgrades show, and quest rewards.

local ADDON, ns = ...
local T = ns.T

ns.RefreshOptions = Shy.Settings.Refresh

local function FocusItems()
	local items = {}
	local build = ns.Build()
	local known = build and ns.BUILDS[ns.Class()]
	if known and known[build.id] then items[1] = { value = "build", text = "Your build: " .. build.name } end
	for _, focus in ipairs(ns.Focuses()) do items[#items + 1] = { value = focus, text = ns.FOCUS_NAME[focus] } end
	return items
end

-- ShyBags' window replaces the default bags and draws the upgrade mark itself, so this row is hidden then.
local function DefaultBags()
	local bags = Shy.addons.Bags
	return not (bags and bags.owns and bags.owns.window)
end

-- The quest page replaces the default quest window and suggests a reward itself.
local function QuestPage()
	local talk = Shy.Talk
	return talk ~= nil and talk.IsOn ~= nil and talk.IsOn() == true
end

-- The quest addon hands in for you only with auto turn-in on. Without it, picking does nothing.
local function HandsIn()
	local quest = Shy.addons.Quest
	local giver = quest and quest.db and quest.db.giver
	if giver and giver.auto and giver.turnIn then return true end
	return false, "Auto turn-in at quest givers is off."
end

-- Tooltips and hand-ins read their settings each time, so these rows need no apply.
local function Nothing() end

T:Settings({
	apply = function() ns.Refresh() end,
	reset = function()
		T:ResetDB()
		ShyGearCharDB.focus = nil
		ns.Refresh()
	end,

	{ section = "What you gear for" },
	{ id = "focus", label = "Gear for", items = FocusItems, words = "role build spec tank healer melee caster ranged",
		get = function() return ns.Focus() end,
		-- Picking what it already follows stores nil, so it keeps following.
		set = function(v) ShyGearCharDB.focus = v ~= ns.Follows() and v or nil end,
		default = function() return ns.Follows() end,
		shown = function() return #FocusItems() > 1 end,
		desc = "What counts as an upgrade for you." },
	{ key = "lean", label = "Damage or survival", words = "health armor stamina tough",
		items = {
			{ value = "damage", text = "Favor damage" },
			{ value = "balanced", text = "Balanced" },
			{ value = "tough", text = "Favor survival" },
		},
		desc = "How much health and armor count when an item trades damage for them." },
	{ id = "weights", label = "Stat weights", button = "Change",
		words = "stat weights scale value points worth strength agility stamina intellect spirit hit crit haste expertise spec dual",
		says = function() return ns.OwnScales() and "Your own" or nil end,
		run = function() ns.OpenWeights() end,
		desc = "See and set what each stat is worth to any of your builds." },
	{ id = "report", label = "Your numbers", button = "Show", run = function() ns.ShowReport() end,
		words = "report stats rates weights strength agility stamina intellect spirit attack power crit",
		desc = "What each stat point gives you and how your gear is weighed, ready to copy." },

	{ section = "Where upgrades show" },
	{ key = "tooltip", label = "In item tooltips", apply = Nothing, words = "compare",
		desc = "An upgrade's tooltip says what it would change for you." },
	{ key = "detail", label = "Detail", sub = true, apply = Nothing, enabled = function() return T.db.tooltip end,
		words = "compare stats breakdown shift percent verbose short",
		items = {
			{ value = "verdict", text = "Just the verdict" },
			{ value = "changes", text = "What it changes" },
			{ value = "stats", text = "Every stat" },
		},
		desc = "How much an item's tooltip says. Hold Shift for every stat." },
	{ key = "worse", label = "Worse gear too", sub = true, apply = Nothing, enabled = function() return T.db.tooltip end,
		desc = "Tooltips also say when gear is worse or about the same." },
	{ key = "bags", label = "In your bags", apply = ns.Tell, shown = DefaultBags, words = "arrow mark",
		desc = "Upgrades in your bags get an arrow." },

	{ section = "Quest rewards" },
	{ key = "reward", label = "Reward choices", apply = ns.Tell, words = "arrow coin mark select sell vendor",
		items = {
			{ value = "off", text = "Do nothing" },
			{ value = "mark", text = "Mark the best" },
			{ value = "select", text = "Mark and select the best" },
		},
		desc = "In the quest log and the default quest window, the best upgrade gets an arrow and the best seller a coin." },
	{ note = "Your quest page already suggests a reward. This only marks rewards in your quest log.", alert = true, shown = QuestPage },
	{ key = "take", label = "Pick obvious rewards", needs = "Quest", apply = Nothing, enabled = HandsIn,
		words = "auto turn in hand",
		desc = "Takes the reward when one upgrade clearly wins, or the best seller when none is an upgrade. Needs auto turn-in on." },
	{ note = "You still choose between potions, bags, items with effects and upgrades for later levels.", needs = "Quest" },
	{ note = "A filled arrow is an upgrade. An outlined arrow is one in a few levels. A coin is the reward that sells for the most." },
})

Shy:On("SHY_BAGS_OWNS", Shy.Settings.Refresh)
Shy:On("SHY_IMMERSION", Shy.Settings.Refresh)
