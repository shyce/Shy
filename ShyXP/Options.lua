-- Settings, and the tiles that pick where your bars go: in setup, on Home, and in the Screen room of the /shy window.

local ADDON, ns = ...
local T, S = ns.T, ns.Stats

ns.RefreshOptions = Shy.Settings.Refresh

local HEAD = "XP bar"

local function Under() return ns.Place() == "under" end
local function GameBars() return Under() and ns.Style() == "blizzard" end
-- True if the stats window has the bars because your quests are hidden.
local function StandsIn() return ns.Place() == "quest" and not ns.dockedBy end
local function Window() return ns.Place() == "box" or StandsIn() end
local function Tipped()
	if T.db.tooltip then return true end
	return false, "Stats on hover is off."
end

-- The strip under your quests uses these colors even with the bands off.
local function Banded()
	if T.db.questOverlay or ns.Place() == "quest" then return true end
	return false, "Quest XP bands is off."
end
-- The hover card uses the whole log's color too.
local function Logged()
	if T.db.tooltip and T.db.lines.quests then return true end
	return Banded()
end

local function Put(place)
	if T.db.place ~= place then ns.SetPlace(place) end
end

-- For the tiles. Changes it through its row in Settings.
local function Pick(place) Shy.Settings.Change("XP", "place", place) end

-- Redraws every bar without laying it out.
local function Bars()
	ns.Update()
	for bar in pairs(ns.bars) do
		if bar:IsVisible() then bar:Update() end
	end
end

local TOOLTIP_LINES = {
	{ "pace", "XP per hour" },
	{ "eta", "Time to level" },
	{ "bubbles", "Bubbles to go" },
	{ "quests", "Quest XP" },
	{ "kills", "Kills to level" },
	{ "rested", "Rested XP" },
	{ "level", "This level so far" },
	{ "splits", "Level splits" },
}

local function Runs()
	local items = { { value = "auto", text = "Your furthest character" }, { value = "off", text = "Nobody" } }
	for _, other in ipairs(ns.Splits and ns.Splits.Others() or {}) do
		items[#items + 1] = { value = other.guid, text = ("%s, level %d"):format(other.record.name or "?", other.top + 1) }
	end
	return items
end

local list = {
	apply = function() ns.Refresh() end,
	-- box.full must stay set, or ns.CarryOver would run again.
	reset = function()
		local top = T.db.repAtTop
		T:ResetDB()
		T.db.box.full = true
		if ns.Rep and T.db.repAtTop ~= top then ns.Rep.SetAtTop(T.db.repAtTop) end
		ns.Refresh()
	end,
	{ key = "place", label = "XP and reputation bars", words = "where place quest window tracker action bars stats window move xp rep",
		items = function() return ns.Places() end, get = function() return ns.Place() end, set = function(v) Put(v) end,
		desc = "Where your XP and reputation bars go." },
	{ note = "Quests are hidden, so your bars are in the stats window.", alert = true, shown = StandsIn },
	{ key = "bubbles", label = "Bubbles", words = "5% twenty segments", shown = function() return not GameBars() end,
		desc = "Marks every 5% on your bars, 20 bubbles a level. A short bar gets fewer." },
	{ key = "questOverlay", label = "Quest XP bands", words = "overlay hand in log",
		desc = "Your bar shows how far turning in your finished quests would get you, then your whole log." },
	{ key = "questColor", label = "Ready to turn in", color = true, sub = true, apply = Bars, enabled = Banded,
		words = "hand in", desc = "The color for quests ready to turn in." },
	{ key = "logColor", label = "Your whole log", color = true, sub = true, apply = Bars, enabled = Logged,
		desc = "The color for every quest in your log." },
	{ note = "Shift-click your XP bar to put your progress in the chat box." },

	{ section = "Under the action bars", shown = Under },
	{ key = "barStyle", piece = "shyxp-under", label = "Bar style",
		get = function() return T.db.barStyle end,
		set = function(v) T.db.barStyle = v end,
		items = { { value = "auto", text = "Automatic" }, { value = "shy", text = "Restyled" }, { value = "blizzard", text = "Default" } },
		desc = "Restyled matches your theme, Default is the game's bar. Automatic uses Restyled on our layouts." },
	{ key = "blizzText", label = "Default XP text", sub = true, shown = GameBars,
		desc = "Keeps the game's XP numbers on its bar." },
	{ key = "barText", label = "Progress text",
		items = { { value = "hover", text = "On hover" }, { value = "always", text = "Always" }, { value = "off", text = "Never" } },
		desc = "Shows how far along you are and the time to level on the bars." },

	{ section = "Stats window", shown = Window },
	{ key = "box.style", piece = "shyxp", label = "Style", words = "card compact box",
		items = { { value = "card", text = "Card" }, { value = "compact", text = "Compact" } },
		desc = "Card is a bar with the stats switched on below. Compact is one slim line with the first two." },
}
local function Add(entries)
	for _, entry in ipairs(entries) do list[#list + 1] = entry end
end

for _, def in ipairs(ns.TILES) do
	Add({ { key = "box.tiles." .. def.key, label = def.label, sub = true, words = "tile stat box" } })
end
if ns.Rep then
	Add({ { note = "While it shows a reputation, it has these stats instead." } })
	for _, def in ipairs(ns.REP_TILES) do
		Add({ { key = "box.repTiles." .. def.key, label = def.label, sub = true, words = "reputation tile stat box" } })
	end
end
Add({
	{ key = "box.hideInCombat", label = "Hide in combat", desc = "Hides the stats window while you fight." },
	Shy.Settings.Layout("Move the stats window."),
})
if Shy.Settings.Shows then
	Shy.Settings.Shows(list, "shyxp", "Stats window shows", { shown = Window, words = "xp stats box" })
end

if ns.Rep then
	Add({
		{ section = "Reputation, rank and Legacy" },
		{ key = "repAtTop", label = "Track at max level", words = "reputation pvp rank honor legacy level 60",
			set = function(v) ns.Rep.SetAtTop(v) end,
			desc = "At max level your bar shows your best reputation, then whichever one, PvP rank or Legacy you gain next. "
				.. "If you pick one yourself, it stays." },
		{ id = "track", label = "What it tracks", button = "Pick one", words = "reputation faction pvp rank honor legacy track",
			run = function(button) T:TrackMenu(button) end,
			says = function() return ns.Rep.Title() or "None" end,
			desc = "A reputation, your PvP rank or your Legacy track. Right-clicking a bar picks one too." },
	})
end

Add({
	{ section = "Tooltip" },
	{ key = "tooltip", label = "Stats on hover", words = "tooltip card mouseover",
		desc = "Hovering a bar shows a card with the stats switched on below." },
})
for _, entry in ipairs(TOOLTIP_LINES) do
	Add({ { key = "lines." .. entry[1], label = entry[2], sub = true, enabled = Tipped, words = "tooltip line" } })
end
Add({
	{ section = "XP per hour and level ups" },
	{ key = "paceWindow", label = "XP per hour over", min = 5, max = 60, step = 5, format = function(v) return v .. " min" end,
		apply = function() ns.Update() end,
		desc = "Shorter follows how you're playing right now. Longer is steadier." },
	{ key = "levelSummary", label = "Level-up recap", desc = "When you level, chat tells you how long it took, with your kills and quests." },
	{ key = "compare", label = "Splits against", items = Runs,
		shown = function() return ns.Splits ~= nil and #ns.Splits.Others() > 0 end,
		desc = "Compares each level's time with another character's on this account." },
	{ id = "share", label = "Your progress", button = "Share", run = function() ns.Share() end, desc = "Puts your progress in the chat box." },
	{ id = "resetLevel", label = "This level's stats", button = "Reset", confirm = true, run = function()
		S.ResetLevel()
		ns.Refresh()
	end, desc = "Starts this level's time, kills and quests over." },
})

T:Settings(list)

-- The tiles.
local PLACE = {
	quest = { glyph = "book", brief = "Under your quests", say = "Your XP and reputation go under your quests, whichever list you use." },
	under = { glyph = "up", brief = "Under the bars", say = "Thin bars under your action bars, in the game's usual spot." },
	box = { glyph = "note", brief = "Stats window", say = "A small window with all your leveling stats. Move it anywhere." },
}
local TILE = { H = 76, GAP = 8 }

local function PlaceTiles(parent, width, get, set)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, TILE.H)
	local places, tiles = ns.Places(), {}
	local each = (width - (#places - 1) * TILE.GAP) / #places
	for i, entry in ipairs(places) do
		local words = PLACE[entry.value]
		local tile = Shy.Setup.Tile(f, each, nil, entry.text, function()
			set(entry.value)
			f:Refresh()
		end, TILE.H)
		Shy.Hover.Glyph(tile.glyph, words.glyph)
		tile.say:SetText(words.say)
		tile.say:SetMaxLines(2)
		tile:SetPoint("TOPLEFT", (i - 1) * (each + TILE.GAP), 0)
		tile.value = entry.value
		tiles[i] = tile
	end
	function f:Refresh()
		local now = get()
		for _, tile in ipairs(tiles) do tile:Paint(tile.value == now) end
	end
	return f
end

-- On Home, under ShyXP's row.
if Shy.Pieces and Shy.Pieces.Add then
	local function Tile(value)
		local words = PLACE[value]
		return { value = value, title = words.brief, say = words.say, glyph = words.glyph,
			shown = value == "quest" and function() return Shy.addons.Quest ~= nil end or nil }
	end
	Shy.Pieces.Add({ id = "XP.place", group = "Your bars", addon = "XP", key = "place", kind = "choice",
		title = HEAD, ask = "Where do you want your XP bar?",
		choices = { Tile("quest"), Tile("under"), Tile("box") },
		get = function() return ns.Place() end, set = Pick })
end

if not (Shy.Setup and Shy.Setup.Step) then return end

Shy.Setup.Step({
	id = "xp", order = 21.5, title = "XP bar", tab = "screen",
	ask = "Where do you want your XP bar?",
	lead = "Pick where your XP and tracked reputation go. You'll see them move as you pick.",
	brief = function(plan) return (PLACE[plan.xp.place] or PLACE.under).brief end,
	Plan = function(plan) plan.xp = { place = ns.Place() } end,
	Build = function(parent, width, plan)
		return PlaceTiles(parent, width, function() return plan.xp.place end, function(v)
			plan.xp.place = v
			Pick(v)
		end)
	end,
	Run = function(plan)
		local answers = { place = plan.xp.place }
		if Shy.Setup.Act(plan) == "stay" then Pick(answers.place) else Shy.Setup.Wait("xp", answers) end
		return false
	end,
	Later = function(answers) Pick(answers.place) end,
	Worn = function() return T.db.place end,
	PutBack = function(kept) Pick(kept) end,
})

Shy.HubSection("screen", function(page, top)
	local head, holder = Shy.HubFold(page, top, HEAD, { open = true })
	local tiles = PlaceTiles(holder, page.width, ns.Place, Pick)
	head:Hold(tiles)
	return holder, function() tiles:Refresh() end
end, 45, "XP bar")
