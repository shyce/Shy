-- The dungeon journal: bosses, their spells and drops, quests, sets and your runs, next to a map of the dungeon.
--
-- All of it is on one frame, the face. While the map window is open the face is inside it (Sides.lua calls
-- Journal.Home). Otherwise it's in a separate window, which this file calls the shell.
--
-- Parts of the face:
--   bar      the World | Dungeons switch and the crumbs (dungeon / page)
--   rail     on the left: the search, and below it the list of dungeons or what the search found (DungeonPicks.lua)
--   place    in the middle: the dungeon's map, one floor at a time (DungeonFloors.lua)
--   view     the dungeon in 3D, instead of the map (DungeonView.lua). The buttons over both are in own.corners
--   column   on the right, from the top:
--     band   the dungeon's picture with its name and pills (small labels) over it, and the boss's model for a boss
--     body   the open page: "overview", a boss's index, "trash", "quests", "sets" or "runs"
--     foot   Find a group (needs ShyGroup), Take me there and Get its quests (need ShyQuest)
--
-- Without room for all three (see L.rail) the list is hidden: the dungeon's crumb has it as a menu, and the search is in
-- the bar.
--
-- A boss's index is its place in J.Book(map).bosses. The number you see is J.Step, the order you meet them in.
--
--   Journal.Open(map, boss, wing)   nil map: the best dungeon for you. wing: which dungeon, for an instance with several
--   Journal.Page(page)              opens a page of the open dungeon
--   Journal.Up()                    page -> overview -> back to the map, if you came from there
--   Journal.Out()                   shows the entrance on the world map
--   Journal.Door(map)               the entrance: { map, x, y, name = its zone }, or nil if unknown
--   Journal.Home(parent, w, h, x, scale)   moves the face into the map window. x: left margin of the bar.
--                                   scale: for everything below the bar. Called again on every resize
--   Journal.Row(key)                the visible overview row for a page, or nil
--   Journal.Toggle(open)            nil switches
--   Journal.IsOpen()
--   Journal.Yield()                 closes the shell, because the map window has opened
--   Journal.Here()                  the dungeon you're in, or nil
--   Journal.Room(map)               the name of the room you're in, or nil
--   Journal.Others(map)             { [room] = { name, ... } } for your group, or nil
--   Journal.Heard(msg, sender)      handles a group member's "room" message
--   Journal.Command(words)          /shy dungeons [name]

local ADDON, ns = ...
local T = ns.T
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors

ns.Journal = ns.Journal or {}
local Journal = ns.Journal
local Loot, Boss, Floors = Journal.Loot, Journal.Boss, Journal.Floors
local Worth, Picks, View = Journal.Worth, Journal.Picks, Journal.View
local Take, Rest = Journal.Take, Journal.Rest

local L = {
	w = 1200, h = 650, least = { 760, 440 },   -- the shell, and its smallest size
	bar = 36, pad = 10,
	search = 190, searchLeast = 130,       -- the search box's width, and its smallest
	crumb = 12, crumbTall = 20, slash = 12,
	-- Everything from here on is below the bar, so own.k scales it.
	gap = 6,                               -- margin around and between the parts
	frame = 3,                             -- space between the theme's border and the page
	ground = 0.8,                          -- alpha of the page's background over the theme's
	side = 6,                              -- left margin of the page
	rail = 214, railBar = 8, middle = 330,              -- the list's width, the scroll bar's part of it, and the least width of the middle
	col = { 0.34, 380, 470 },              -- the column's share of the width, its smallest and its largest
	band = { overview = { 0.27, 112, 168 }, boss = { 0.27, 124, 172 }, page = { 0, 100, 100 } },
	                                       -- the band's height: share of the column, smallest, largest
	bandIn = 10,                           -- margin of its text
	titleUp = 44, subUp = 28, pillsUp = 8, -- height of the band's three lines above its bottom
	dusk = 0.85,                           -- share of the band that darkens toward the bottom, behind the text
	model = 0.36,                          -- the boss model's largest share of the band's width
	title = 20, lesser = 15,               -- font size of the band's title, and for a long one
	key = 20, glyph = 9,                   -- the arrow buttons on the band, and their arrow
	pillGap = 5,
	scroll = 14,                           -- width kept free for the scroll bar
	foot = 30, footKey = 22, keyGap = 4,
	top = 4,                               -- space above a page's first section
	kick = 19,                             -- height of a section heading
	sub = 15,                              -- height of a heading inside a section
	note = 16,                             -- smallest height of a line of text
	row = 32, rowGap = 0,                  -- an overview row
	mark = 27,                             -- the boss mark in it
	step = 18,                             -- indent of a step's text, after its number
	point = 24, pointLeast = 34,           -- the icon of a place that isn't a boss, and its row's smallest height
	icon = 18, icons = 4, iconGap = 3,     -- the drop icons in it, and how many at most
	quest = 26, under = 14,                -- under: indent of the text and rewards below a quest
	best = 5,                              -- most upgrades listed on the overview
	corner = 22, cornerIn = 6,             -- height of the map's corner buttons, and their distance from the edge
	steer = 15, steerGap = 2, steerPart = 8, -- the 3D view's buttons: their icons, the space between them, and between groups
	help = 11,                             -- text size of the line that says how to move the 3D view
	choice = 20,                           -- height of the floor buttons
}
local HEADER = UI.HEAD.window.line + UI.LINE
local NONE = {}
local STATE = { done = { "Turned in", "good" }, carried = { "In your log", "head" }, ahead = { "To pick up", "dim" } }
local PAGES = { trash = { "The rest of the dungeon", "Drops from its other creatures only.", short = "The rest" },
	quests = { "Quests" }, runs = { "Your runs", "How your runs here went.", short = "Your runs" },
	sets = { "Sets", "Item sets with a piece that drops here.", short = "Sets" } }
local Run = ns.DungeonRun

-- The frames, their pools, and what Fill last worked out:
--   has, tones   per boss: { items, words, color } for its row, and its mark's color
--   byKey        page -> its overview row
--   home         "shell" or "map"
--   w, h, k      the face's size, and the scale below the bar
local own = { kicks = {}, notes = {}, quests = {}, pills = {}, floors = {}, steps = {}, points = {},
	rows = {}, byKey = {}, has = {}, tones = {}, w = L.w, h = L.h - HEADER, k = 1 }
local state = { map = nil, page = "overview", floor = nil, query = "" }
-- Fill redraws everything for the current state. Call it after changing `state`.
local Fill, Hover

---------------------------------------------------------------------------
-- What ShyQuest and ShyGear know
---------------------------------------------------------------------------
local function Quest()
	local quest = Shy.addons.Quest
	return quest and quest.DungeonQuests and quest or nil
end

local function Quests(map)
	local quest = Quest()
	return quest and quest:DungeonQuests(map) or NONE
end

local function Handed(quests)
	local done = 0
	for _, one in ipairs(quests) do
		if one.state == "done" then done = done + 1 end
	end
	return done
end

-- { [npc id] = true } for the creatures your unfinished quests need.
local function Needed(map)
	local out = {}
	for _, one in ipairs(Quests(map)) do
		if one.state ~= "done" then
			for _, creature in ipairs(one.needs or NONE) do out[creature] = true end
		end
	end
	return out
end

-- Items the game hasn't loaded yet aren't counted. Late fills again once they load.
local function Upgrades(rows)
	local n = 0
	for _, row in ipairs(rows) do
		local v = Loot.Verdict(row.item)
		if v and v.kind == "upgrade" then n = n + 1 end
	end
	return n
end

local function Count(n, one, many)
	return n == 1 and ("1 " .. one) or (n .. " " .. many)
end

-- Entrances, from ShyQuest or else the game's world map. Cached, because the map looks up every dungeon each time it
-- redraws. Callers share the returned table, so don't change it.
local doors = { kept = {}, count = 0, quest = nil }
function doors.Forget()
	wipe(doors.kept)
	doors.count = 0
end
function Journal.Door(map)
	local quest = Quest()
	-- ShyQuest was turned on or off.
	if doors.quest ~= quest then
		doors.Forget()
		doors.quest = quest
	end
	local kept = doors.kept[map]
	if kept ~= nil then return kept or nil end
	local door = quest and quest.DungeonDoor and quest:DungeonDoor(map)
	if not door and ns.Sides and ns.Sides.Door then door = ns.Sides.Door(map) end
	if door then
		local info = Shy.MapInfo(door.map)
		door = { map = door.map, x = door.x, y = door.y, name = info and info.name or nil }
	end
	doors.kept[map], doors.count = door or false, doors.count + 1
	return door
end
doors.events = CreateFrame("Frame")
doors.events:RegisterEvent("PLAYER_ENTERING_WORLD")
-- Walking into a dungeon can teach us its entrance, so look that one up again.
doors.events:SetScript("OnEvent", function()
	local _, kind, _, _, _, _, _, map = GetInstanceInfo()
	if (kind == "party" or kind == "raid") and map and doors.kept[map] ~= nil then
		doors.kept[map] = nil
		doors.count = doors.count - 1
	end
end)
if Shy.Memory then Shy.Memory.Cache("dungeons: ways in", doors.Forget, function() return doors.count end) end

-- Sums up a list of drops for a row: the items to show as icons, a few words, and their color. Starred items come
-- first, then upgrades. Without ShyGear it's the first three. needed: whether a quest needs the boss.
local function Has(rows, needed)
	local stars, ups, items = {}, {}, {}
	for _, row in ipairs(rows) do
		if J.Wanted(row.item) then
			stars[#stars + 1] = row.item
		else
			local v = Loot.Verdict(row.item)
			if v and v.kind == "upgrade" then ups[#ups + 1] = { item = row.item, score = v.score or 0 } end
		end
	end
	table.sort(ups, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.item < b.item
	end)
	for _, item in ipairs(stars) do items[#items + 1] = item end
	for _, up in ipairs(ups) do items[#items + 1] = up.item end
	if #items == 0 and not Shy.addons.Gear then
		for i = 1, math.min(3, #rows) do items[i] = rows[i].item end
	end
	local upgrades = Upgrades(rows)
	if needed then return items, "A quest needs it", C.alert end
	if #stars > 0 then return items, #stars == 1 and "A starred drop" or (#stars .. " starred drops"), C.alert end
	if upgrades > 0 then return items, Count(upgrades, "upgrade", "upgrades"), C.good end
	return items, #rows > 0 and Count(#rows, "drop", "drops") or "No drops yet", C.dim
end

---------------------------------------------------------------------------
-- Small pieces
---------------------------------------------------------------------------
-- Adds a section heading to the page. Like everything that adds to the page, it takes y, the distance from the top,
-- and returns the y below what it added.
local function Kick(y, width, word, aside, quiet)
	local k = Take(own.kicks, Journal.Kicker, own.body.content)
	k:ClearAllPoints()
	k:SetPoint("TOPLEFT", 0, -y)
	k:SetWidth(width)
	k:Say(word, aside, quiet)
	return y + (quiet and L.sub or L.kick)
end

local function Note(y, width, words, color, indent)
	local note = Take(own.notes, function(parent)
		local text = UI.Text(parent, "", UI.TYPE.note, false, C.dim)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(true)
		return text
	end, own.body.content)
	note:ClearAllPoints()
	note:SetPoint("TOPLEFT", 2 + (indent or 0), -y)
	note:SetWidth(width - 4 - (indent or 0))
	note:SetText(words)
	UI.Ink(note, color or C.dim)
	return y + math.max(L.note, (note:GetStringHeight() or 0) + 5)
end

-- A text button. back: with an arrow pointing left. quiet: its background only shows under the mouse.
local function Key(parent, words, onClick, tall, back, quiet)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(tall)
	b.text = UI.Text(b, "", UI.TYPE.note, true, C.head)
	local glyphs
	if back then
		b.glyph = b:CreateTexture(nil, "OVERLAY")
		b.glyph:SetSize(L.glyph, L.glyph)
		b.glyph:SetPoint("LEFT", 7, 0)
		-- The caret texture points down.
		UI.Mipped(b.glyph, Shy.Skin.GLYPH.caret)
		b.glyph:SetRotation(-math.pi / 2)
		b.text:SetPoint("LEFT", b.glyph, "RIGHT", 5, 0)
		glyphs = { b.glyph }
	else
		b.text:SetPoint("LEFT", 8, 0)
	end
	UI.KeyPress(b, { words = b.text, glyphs = glyphs, sink = back and { b.text, b.glyph } or { b.text } })
	b:SetRest(C.head)
	if quiet then b:SetBare(true) end
	function b:Say(said)
		self.text:SetText(said)
		self:SetWidth((back and 7 + L.glyph + 5 or 8) + math.ceil(self.text:GetStringWidth()) + (back and 9 or 8))
	end
	b:Say(words)
	b:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(self)
	end)
	return b
end

-- An arrow button. way: -1 points left, 1 right.
local function Step(parent, way, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(L.key, L.key)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	b.glyph:SetSize(L.glyph, L.glyph)
	b.glyph:SetPoint("CENTER")
	UI.Mipped(b.glyph, Shy.Skin.GLYPH.caret)
	b.glyph:SetRotation(way < 0 and -math.pi / 2 or math.pi / 2)
	UI.KeyPress(b, { glyphs = { b.glyph }, sink = { b.glyph } })
	b:SetRest(C.head)
	b:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick()
	end)
	return b
end

-- A crumb in the bar. Its text goes to that page, and its arrow opens a menu.
local function Crumb(parent)
	local b
	b = UI.SplitButton(parent, { font = UI.NameFont(L.crumb), height = L.crumbTall, inset = 9, caretY = 1,
		write = function(root) if b.write then b.write(root) end end })
	local look = b.OnLook
	function b:OnLook(s)
		look(self, s)
		local color = self.rest or C.dim
		if s.on then
			color = C.text
		elseif s.over and not (s.tail and self.act) then
			color = C.hot
		end
		UI.Ink(self.text, color)
	end
	-- here: it's the open page, so a click does nothing. go: runs on a click. write(root): fills the menu.
	function b:Fill(label, here, go, write)
		self.rest = here and C.text or C.dim
		self.write = write
		self:SetAction(not here and go or nil)
		self:SetChoices(write ~= nil)
		self:SetLabel(label)
		self:OnLook(self.shyPress)
	end
	return b
end

-- What the gamepad was on before the page changed (PAD.Held), until Fill runs.
local Holding

-- Sets the page. A boss's page also switches the map to its floor. The caller runs Fill.
local function Turn(page)
	Holding()
	state.page = page
	own.asked = true   -- the next Fill goes to the boss, also if the view has been moved away from it
	if type(page) == "number" then state.floor = Floors.FloorOf(state.map, page) or state.floor end
end

---------------------------------------------------------------------------
-- The list on the left
---------------------------------------------------------------------------
-- The wing the open floor is in, for an instance with several dungeons (see Floors.Wings). nil for others.
local function Wing()
	local wings = state.map and Floors.Wings(state.map)
	local all = wings and Floors.Of(state.map)
	local floor = all and all[state.floor or 1]
	return floor and floor.wing and wings[floor.wing] or nil
end

-- The dungeons in the list, one per wing. Fields a wing doesn't set come from its instance.
local function Listed()
	if own.listed then return own.listed end
	local out = {}
	for _, one in ipairs(J.List()) do
		local wings = Floors.Wings(one.map)
		for _, wing in ipairs(wings or NONE) do
			out[#out + 1] = setmetatable({ name = wing.short, low = wing.low, high = wing.high, wing = wing.index,
				key = one.map .. ":" .. wing.index }, { __index = one })
		end
		if not wings then out[#out + 1] = one end
	end
	own.listed = out
	return out
end

local function IsHere(one)
	if state.map ~= one.map then return false end
	local wing = Wing()
	return one.wing == nil or (wing ~= nil and wing.index == one.wing)
end

local function AtLevel(one)
	local level = UnitLevel("player")
	return level >= one.low and (one.high == 0 or level <= one.high)
end

local function ClearSearch()
	-- First, because the box reports its text once more when it loses focus.
	own.search.box:ClearFocus()
	state.query = ""
	own.search:Refresh()
end

-- Fills the list with the dungeons, or with what the search found. width: its width without the scroll bar.
local function FillRail(width)
	local content = own.rail.content
	content:SetWidth(width)
	if state.query ~= "" then
		local found = J.Search(state.query)
		content:SetHeight(math.max(1, Picks.Found(content, width, found, function(each) Journal.Open(each.map, each.boss) end)))
		own.empty:SetText(#found == 0 and "No dungeon or boss by that name." or "")
		own.rail:Update()
		own.railShown = nil
		return
	end
	own.empty:SetText("")
	local tall, top, bottom = Picks.List(content, width, { dungeons = Listed(), Here = IsHere,
		Open = function(one) Journal.Open(one.map, nil, one.wing) end })
	content:SetHeight(math.max(1, tall))
	own.rail:Update()
	-- Scroll to the open dungeon, but only when it changes.
	local wing = Wing()
	local shown = state.map .. ":" .. (wing and wing.index or 0)
	if top and own.railShown ~= shown then
		own.railShown = shown
		own.rail:Reveal(top, bottom)
	end
end

-- Shows the way to a dungeon's entrance.
local function Lead(map)
	local door, quest = Journal.Door(map), Shy.addons.Quest
	if not (door and quest and quest.Go) then return end
	PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE)
	quest:Go(door.map, door.x, door.y, J.Book(map).one.name)
	-- If the map window is open, show the entrance on it.
	if ns.Sides and ns.Sides.MapUp and ns.Sides.MapUp() then ns.Sides.ToDoor(map) end
end

local function CanLead(map)
	local quest = Quest()
	return quest ~= nil and quest.Go ~= nil and Journal.Door(map) ~= nil
end

---------------------------------------------------------------------------
-- The bar
---------------------------------------------------------------------------
local function PageName(book, page)
	if type(page) == "number" then return book.bosses[page].name end
	return PAGES[page] and (PAGES[page].short or PAGES[page][1]) or "Overview"
end

-- The menu of the dungeon's crumb, for when the list has no room.
local function WriteDungeons(root)
	local groups = { { "At your level", {} }, { "Dungeons", {} }, { "Raids", {} } }
	for _, one in ipairs(Listed()) do
		local group = groups[one.kind == "raid" and 3 or AtLevel(one) and 1 or 2]
		group[2][#group[2] + 1] = one
	end
	for _, group in ipairs(groups) do
		if #group[2] > 0 then root:CreateTitle(group[1]) end
		for _, one in ipairs(group[2]) do
			root:CreateRadio(one.name, function() return IsHere(one) end, function()
				Journal.Open(one.map, nil, one.wing)
			end):SetDetail(Shy.Instances.Levels(one))
		end
	end
end

-- The open dungeon's pages in order: { page, label, true if a divider follows in the menu }. Also returns the book.
local function Pages()
	local book = state.map and J.Book(state.map)
	if not book then return nil end
	local list = { { "overview", "Overview", true } }
	for step, index in ipairs(J.Order(state.map)) do list[#list + 1] = { index, ("%d  %s"):format(step, book.bosses[index].name) } end
	local rest = #J.Loot(state.map, "trash") + #J.Others(state.map)
	local quests = #Quests(state.map)
	if rest > 0 or quests > 0 then list[#list][3] = true end
	if rest > 0 then list[#list + 1] = { "trash", "The rest" } end
	if quests > 0 then list[#list + 1] = { "quests", "Quests" } end
	if #J.Sets(state.map) > 0 then list[#list + 1] = { "sets", "Sets" } end
	if Run.Of(state.map) or #Run.History(state.map) > 0 then list[#list + 1] = { "runs", "Your runs" } end
	return list, book
end

-- The menu of the page's crumb.
local function WritePages(root)
	local list, book = Pages()
	if not list then return end
	root:CreateTitle(book.one.name)
	for _, each in ipairs(list) do
		local page = each[1]
		root:CreateRadio(each[2], function() return state.page == page end, function() Journal.Page(page) end)
		if each[3] then root:CreateDivider() end
	end
end

-- The previous (dir -1) or next (1) page, or nil at the end.
local function PageBeside(dir)
	local list = Pages()
	if not list then return nil end
	for i, each in ipairs(list) do
		if each[1] == state.page then return list[i + dir] end
	end
end

-- railed: whether the list is beside the dungeon. Without it the search is in the bar.
local function FillBar(width, book, railed)
	local bar = own.bar
	bar:SetSize(width, L.bar)
	local x = own.barX or L.pad
	if own.switch then
		own.switch:ClearAllPoints()
		own.switch:SetPoint("LEFT", bar, "LEFT", x, 0)
		x = x + own.switch:GetWidth() + L.pad
	end
	local overview = state.page == "overview"
	local wing = Wing()
	own.crumbs[1]:Fill(wing and wing.name or book.one.name, overview, function() Journal.Page("overview") end,
		not railed and WriteDungeons or nil)
	local chain = { own.crumbs[1] }
	if not overview then
		own.crumbs[2]:Fill(PageName(book, state.page), true, nil, WritePages)
		chain[2] = own.crumbs[2]
	end
	local function Wide(from)
		local total = 0
		for i = from, #chain do total = total + (i > from and L.slash or 0) + chain[i]:GetWidth() end
		return total
	end
	-- If it doesn't fit, shrink the search first, then drop the dungeon's crumb.
	local room = width - x - 2 * L.pad
	local search = railed and 0 or L.search
	if not railed and Wide(1) > room - search then search = math.max(L.searchLeast, room - Wide(1)) end
	local first = (#chain > 1 and Wide(1) > room - search) and 2 or 1
	if not railed then
		own.search:SetParent(bar)
		own.search:SetWidth(search)
		own.search:ClearAllPoints()
		own.search:SetPoint("RIGHT", bar, "RIGHT", -L.pad, 0)
	end
	for _, crumb in ipairs(own.crumbs) do crumb:Hide() end
	own.slash:Hide()
	for i = first, #chain do
		if i > first then
			own.slash:ClearAllPoints()
			own.slash:SetPoint("CENTER", bar, "LEFT", x + L.slash / 2 + 1, 0)
			own.slash:Show()
			x = x + L.slash
		end
		chain[i]:ClearAllPoints()
		chain[i]:SetPoint("LEFT", bar, "LEFT", x, 0)
		chain[i]:Show()
		x = x + chain[i]:GetWidth()
	end
end

---------------------------------------------------------------------------
-- A dungeon: the map, the band, the foot
---------------------------------------------------------------------------
-- The floor buttons, with just the numbers if the names are wider than `room`. Dungeons with the same number of
-- unnamed floors share a set of buttons.
local function FloorChoice(map, count, room)
	local named = Floors.Named(map)
	local function Set(key, short)
		local choice = own.floors[key]
		if not choice then
			local labels = {}
			for i = 1, count do labels[i] = Floors.Label(map, i, short) end
			choice = UI.Segments(own.corners, labels, function(i)
				if state.floor == i then return end
				state.floor = i
				Fill()
			end, { height = L.choice })
			own.floors[key] = choice
		end
		return choice
	end
	local choice = Set(named and ("of " .. map) or count, false)
	if choice:GetWidth() > room then choice = Set(count .. " short", true) end
	return choice
end

-- The 3D view's buttons, left to right: the game's icon, the tooltip, what a click does. part: starts a new group.
local STEER = {
	{ icon = "common-icon-rotateleft", tip = "Turn left", run = function(view) view:Turn(math.pi / 4) end },
	{ icon = "common-icon-rotateright", tip = "Turn right", run = function(view) view:Turn(-math.pi / 4) end },
	{ icon = "common-icon-zoomout", tip = "Zoom out", part = true, run = function(view) view:Zoom(1 / 1.7) end },
	{ icon = "common-icon-zoomin", tip = "Zoom in", run = function(view) view:Zoom(1.7) end },
	{ icon = "common-icon-undo", tip = "Back to the start", more = "Or right-click", part = true, run = function(view) view:Home() end },
}

-- The line that says how to move the 3D view: from above, and on the floor.
local HELP = {
	walk = "Click a floor to walk there",
	drag = "Drag to move, right-drag to turn, scroll to zoom",
	inside = "Drag to look, click a floor or use your movement keys",
}
HELP.both = HELP.walk .. ". " .. HELP.drag

-- Shows the longest line for the view as it is now that isn't wider than `most` units. Returns false if there is none.
local function Help(most)
	local help, walks, walked = own.help, View.Walks(state.map, state.floor or 1), T.db.journal.walked
	own.helpMost = most
	local first, second, third = HELP.drag, nil, nil
	if own.view:Walking() then
		first, second = HELP.inside, HELP.walk
	elseif walks then
		-- Until you have walked once, that you can is the part worth its room.
		first, second, third = HELP.both, walked and HELP.drag or HELP.walk, walked and HELP.walk or HELP.drag
	end
	for i = 1, 3 do
		local line = i == 1 and first or i == 2 and second or i == 3 and third
		-- It's about the mouse. A gamepad has the footer.
		if line and not UI.PadOn() then
			help:SetText(line)
			if (help:GetStringWidth() or 0) <= most then
				help:Show()
				return true
			end
		end
	end
	help:Hide()
	return false
end

local function MakeSteer()
	local steer = CreateFrame("Frame", nil, own.corners)
	steer.buttons = {}
	local x = 0
	for i, one in ipairs(STEER) do
		local b = CreateFrame("Button", nil, steer)
		b:SetSize(L.corner, L.corner)
		if i > 1 then x = x + (one.part and L.steerPart or L.steerGap) end
		b:SetPoint("LEFT", x, 0)
		x = x + L.corner
		b.glyph = b:CreateTexture(nil, "OVERLAY")
		b.glyph:SetAtlas(one.icon)
		b.glyph:SetSize(L.steer, L.steer)
		b.glyph:SetPoint("CENTER")
		UI.KeyPress(b, { glyphs = { b.glyph }, sink = { b.glyph } })
		b:SetRest(C.head)
		b:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			one.run(own.view)
		end)
		b:HookScript("OnEnter", function(self) UI.Tip(self, one.tip, one.more, { side = "TOP" }) end)
		b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		steer.buttons[i] = b
	end
	steer:SetSize(x, L.corner)
	own.steer = steer
	own.help = UI.Words(own.corners, UI.NameFont(L.help), C.text)
	Journal.steer, Journal.help = steer, own.help
end

-- Puts the 3D view's buttons at the bottom right and the help line beside them, or above if there's no room. taken: the
-- width of the button at the bottom left. Returns the height they and that button cover, for the view's opts.clear.
local function LaySteer(width, inset, taken)
	local room, up = width - 2 * inset, inset
	local steer, help = own.steer, own.help
	if taken + steer:GetWidth() > room then up, taken = up + L.corner + L.steerGap, 0 end
	steer:ClearAllPoints()
	steer:SetPoint("BOTTOMRIGHT", own.corners, "BOTTOMRIGHT", -inset, up)
	local top = up + L.corner
	local free = room - taken - steer:GetWidth() - 10
	help:ClearAllPoints()
	if Help(free) then
		help:SetPoint("CENTER", own.corners, "BOTTOMLEFT", inset + taken + free / 2, up + L.corner / 2)
	elseif Help(room) then
		help:SetPoint("BOTTOM", own.corners, "BOTTOM", 0, top + 5)
		top = top + 5 + L.help
	end
	return top - L.cornerIn
end

-- x: from the left edge.
local function FillPlace(x, width, height)
	local map = state.map
	local boss = type(state.page) == "number" and state.page or nil
	local floors = Floors.Of(map)
	local door = Journal.Door(map)
	local solid = View.Has(map, state.floor or 1)
	local deep = solid and T.db.journal.view == "3d"
	local pane = deep and own.view or own.place
	own.place:SetShown(not deep)
	own.view:SetShown(deep)
	own.middle = pane
	pane:ClearAllPoints()
	pane:SetPoint("TOPLEFT", own.main, "TOPLEFT", x, -L.gap)
	pane.width, pane.height = width, height
	-- The 3D view has every floor in it, except where the floors are separate dungeons.
	local choose = floors and #floors > 1 and not deep
	local corners = (door and door.name) or choose
	local clear = corners and L.corner + L.cornerIn or 0
	local inset = L.cornerIn + 6
	local taken = 0
	own.out:SetShown(door ~= nil and door.name ~= nil)
	if door and door.name then
		own.out:Say(door.name)
		taken = own.out:GetWidth() + 10
	end
	own.steer:SetShown(deep)
	if not deep then own.help:Hide() end
	if deep then clear = LaySteer(width, inset, taken) end
	pane:Open(map, state.floor or 1, {
		picked = boss, door = door and door.name,
		clear = clear,
		tones = own.tones,
		done = Run.Of(map) and Run.Of(map).kills or nil, next = Run.Next(map),
		room = Journal.Room(map), others = Journal.Others(map),
		onHover = function(index, on) Hover(index, on, true) end,
		onFloor = function(floor)
			Holding()
			state.floor = floor
			Fill()
		end,
		onBoss = function(index)
			Turn(index)
			Fill()
		end,
		onDoor = door and Journal.Out or nil,
		onOut = Journal.Up,
	})
	if floors and not deep then state.floor = pane.floor end
	if boss then pane:Focus(boss, own.asked) end
	own.asked = nil
	-- The corner buttons: 2D or 3D at the top left, the entrance's zone at the bottom left, the floors or the 3D
	-- view's buttons at the bottom right.
	own.corners:ClearAllPoints()
	own.corners:SetAllPoints(pane)
	own.depth:SetShown(solid and floors ~= nil)
	own.depth:SetOffered(3, View.Walks(map, state.floor or 1))
	own.depth:ClearAllPoints()
	own.depth:SetPoint("TOPLEFT", own.corners, "TOPLEFT", inset, -inset)
	own.depth:Select(not deep and 1 or own.view:Walking() and 3 or 2)
	own.out:ClearAllPoints()
	own.out:SetPoint("BOTTOMLEFT", own.corners, "BOTTOMLEFT", inset, inset)
	for _, choice in pairs(own.floors) do choice:Hide() end
	if choose then
		local choice = FloorChoice(map, #floors, width - 2 * inset - taken)
		choice:ClearAllPoints()
		choice:SetPoint("BOTTOMRIGHT", own.corners, "BOTTOMRIGHT", -inset, inset)
		choice:Select(pane.floor)
		choice:Show()
	end
end

-- The band's title, in the smaller font if it's wider than `room`.
local function Title(band, words, x, room)
	band.title:SetText(words)
	local small = (band.title:GetStringWidth() or 0) > room
	band.title:SetShown(not small)
	band.lesser:SetShown(small)
	local text = small and band.lesser or band.title
	text:SetText(words)
	text:ClearAllPoints()
	text:SetPoint("BOTTOMLEFT", x, L.titleUp)
	text:SetWidth(room)
end

-- The band has three lines at its bottom: the title, where it is (or which boss), and the pills.
local function FillBand(width, tall, book)
	local band = own.band
	local one = book.one
	local page = state.page
	local boss = type(page) == "number" and book.bosses[page] or nil
	band:SetSize(width, tall)
	-- one.cut is a 2:1 part of the picture. Crop it again to the band's height, a little above the middle.
	if one.file > 0 and one.cut then
		local l, t, r, b = one.cut[1], one.cut[2], one.cut[3], one.cut[4]
		local down = math.min(1, 2 / (width / tall))
		local top = t + (b - t) * (1 - down) * 0.4
		local shade = boss and 0.6 or 1
		band.art:SetTexture(one.file)
		band.art:SetTexCoord(l, r, top, top + (b - t) * down)
		band.art:SetVertexColor(shade, shade, shade, 1)
	end
	band.art:SetShown(one.file > 0 and one.cut ~= nil)
	band.plain:SetShown(not band.art:IsShown())
	local ground = C.bg
	band.fade:SetHeight(tall * L.dusk)
	Shy.Gradient(band.fade, "VERTICAL", ground[1], ground[2], ground[3], 1, ground[1], ground[2], ground[3], 0)

	Rest(own.pills)
	local x = L.bandIn
	local function Pill(text, color)
		local pill = Take(own.pills, UI.Badge, band.over)
		pill:Set({ text = text, color = color })
		-- A pill that doesn't fit is left out, so add the most important ones first.
		if x + pill:GetWidth() > width - L.bandIn then
			pill:Hide()
			return
		end
		pill:ClearAllPoints()
		pill:SetPoint("BOTTOMLEFT", x, L.pillsUp)
		x = x + pill:GetWidth() + L.pillGap
		return pill
	end
	own.clock = nil

	local back = page ~= "overview" or (ns.Sides ~= nil and ns.Sides.CanBack(state.map))
	band.back:SetShown(back)
	local words = L.bandIn      -- where the text starts
	band.where:Hide()
	band.rest:SetText("")
	band.prev:SetShown(boss ~= nil)
	band.next:SetShown(boss ~= nil)
	band.sub:ClearAllPoints()
	if boss then
		-- false if the boss has no known model.
		local staged = band.stage:Set(J.Look(state.map, page))
		if staged then
			local model = math.min(tall, math.floor(width * L.model))
			band.stage:SetSize(model, tall)
			words = model + 6
		end
		x = words
		Title(band, boss.name, words, width - words - L.bandIn)
		local floor, all = Floors.FloorOf(state.map, page), Floors.Of(state.map)
		local step = J.Step(state.map, page)
		local said = ("Boss %d of %d"):format(step, #book.bosses)
		if floor and all and #all > 1 then
			said = said .. "  \194\183  " .. (Floors.Named(state.map) and Floors.Label(state.map, floor)
				or ("floor %d of %d"):format(floor, #all))
		end
		band.sub:SetText(said)
		band.sub:SetPoint("BOTTOMLEFT", words, L.subUp)
		band.prev:SetAlpha(step > 1 and 1 or 0.35)
		band.prev:SetEnabled(step > 1)
		band.next:SetAlpha(step < #book.bosses and 1 or 0.35)
		band.next:SetEnabled(step < #book.bosses)
		local kind = J.KIND[J.Guide(state.map, page).kind]
		if kind then Pill(kind, Shy.Theme.Accent) end
		local _, has, color = Has(J.Loot(state.map, page), boss.npc > 0 and Needed(state.map)[boss.npc])
		Pill(has, color)
		return
	end
	band.stage:Set(nil)
	local kind = one.kind == "raid" and "Raid" or "Dungeon"
	local named = PAGES[page]
	local wing = Wing()
	Title(band, named and named[1] or (wing and ("%s: %s"):format(one.name, wing.name)) or one.name, words, width - words - L.bandIn)
	band.sub:SetPoint("BOTTOMLEFT", words, L.subUp)
	if page == "quests" then
		local quests = Quests(state.map)
		band.sub:SetText(("%s  \194\183  %d of %d turned in"):format(one.name, Handed(quests), #quests))
	elseif named then
		band.sub:SetText(one.name .. "  \194\183  " .. named[2])
	else
		-- "Dungeon in Westfall · 5 players". The zone is a button that shows the entrance on the map.
		local door = Journal.Door(state.map)
		local players = one.players > 0 and ("%d players"):format(one.players) or nil
		if door and door.name then
			band.sub:SetText(kind .. " in")
			band.where:Say(door.name)
			band.where:ClearAllPoints()
			band.where:SetPoint("LEFT", band.sub, "RIGHT", 0, 0)
			band.where:Show()
			band.rest:SetText(players and ("\194\183  " .. players) or "")
		else
			band.sub:SetText(players and (kind .. "  \194\183  " .. players) or kind)
		end
		local run = Run.Of(state.map)
		if run and not run.ended then
			local down = 0
			for _ in pairs(run.kills) do down = down + 1 end
			local of = #Run.Bosses(state.map)
			local function Words()
				return ("Run %s  \194\183  %d of %d"):format(Run.Time(Run.Clock(state.map)), down, of)
			end
			-- The ticker only updates this pill, not the whole page.
			own.clock = Pill(Words(), Shy.Theme.Accent)
			if own.clock then own.clock.words = Words end
			if not own.ticker then
				own.ticker = C_Timer.NewTicker(1, Shy.Clocked("dungeons: a run's clock", function()
					local pill = own.clock
					local live = Run.Of(state.map)
					if pill and pill:IsVisible() and live and not live.ended then
						pill:Set({ text = pill.words(), color = Shy.Theme.Accent })
					end
				end))
			end
		end
		local levels, hue = ns.Levels(wing and wing.low or one.low, wing and wing.high or one.high, true)
		if levels then Pill(levels, { hue.r, hue.g, hue.b }) end
		-- ShyQuest is guiding you through the dungeon's quests.
		local questing = Quest()
		if questing and questing:Running() == state.map then
			local plan = questing:DungeonPlan(state.map)
			Pill(plan and plan.phase and ("Quests: " .. plan.phase:lower()) or "On its quests", Shy.Theme.Accent)
		end
		-- The run's pill already has the boss count.
		if not (run and not run.ended) then Pill(Count(wing and #wing.bosses or #book.bosses, "boss", "bosses"), C.text) end
		local quests = Quests(state.map)
		if #quests > 0 then
			local done = Handed(quests)
			Pill(("%d of %d quests"):format(done, #quests), done == #quests and C.good or C.alert)
		end
		local upgrades = 0
		for index = 1, #book.bosses do upgrades = upgrades + Upgrades(J.Loot(state.map, index)) end
		if upgrades > 0 then Pill(Count(upgrades, "upgrade for you", "upgrades for you"), C.good) end
		local starred = #J.WantedIn(state.map)
		if starred > 0 then Pill(Count(starred, "starred drop", "starred drops"), C.alert) end
	end
end

-- The buttons below the page, from the right. Returns their height, or 0 if there are none.
local function FillFoot(width)
	local quest = Quest()
	local quests = Quests(state.map)
	local running = quest and quest.Running and quest:Running() == state.map
	local at, any = -6, false
	local function Stand(key, on, label)
		key:SetShown(on)
		if not on then return end
		any = true
		if label then key:Say(label) end
		key:ClearAllPoints()
		key:SetPoint("RIGHT", own.foot, "RIGHT", at, 0)
		at = at - key:GetWidth() - L.keyGap
	end
	Stand(own.run, #quests > 0, running and "Back to my guide" or "Get its quests")
	own.run:SetPrimary(#quests > 0 and not running)
	Stand(own.lead, CanLead(state.map))
	Stand(own.group, Shy.addons.Group ~= nil)
	own.foot:SetShown(any)
	own.foot:SetSize(width, L.foot)
	return any and L.foot or 0
end

---------------------------------------------------------------------------
-- The overview's rows
---------------------------------------------------------------------------
-- Highlights a boss's row and its mark on the map together. there: the mouse is on the mark, which highlights itself.
Hover = function(key, on, there)
	local row = own.byKey[key]
	if row and row:IsShown() then
		row:Glow(on)
		row:Paint(on)
	end
	if not there and type(key) == "number" then own.middle:Hover(on and key or nil) end
end

-- A drop's icon in a row. Hovering shows the item, and a click opens the row's page.
local function RowIcon(row, i)
	local b = row.icons[i]
	if b then return b end
	b = CreateFrame("Button", nil, row)
	b:SetSize(L.icon, L.icon)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.slot = Shy.Slot.New(b, { to = b.icon, icon = b.icon, hover = false })
	b:SetScript("OnEnter", function(self)
		Hover(row.key, true)
		UI.GameTipAt(row):SetItemByID(self.item)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		Hover(row.key, false)
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", function() row:Click() end)
	row.icons[i] = b
	return b
end

-- An overview row: a boss's face (or a glyph for the other pages), the name, then drop icons and a few words.
local function ListRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(L.row)
	Journal.Line(row)
	row.badge = Shy.Maps.Mark(row, L.mark)
	row.badge:SetPoint("LEFT", 3, 0)
	row.num = UI.Words(row.badge, UI.TYPE.note)
	Floors.Number(row.num, row.badge, false)
	-- Replaces the number once the boss is dead.
	row.tick = row.badge:CreateTexture(nil, "OVERLAY")
	row.tick:SetSize(10, 10)
	row.tick:SetPoint("CENTER")
	UI.Mipped(row.tick, Shy.Skin.GLYPH.tick)
	row.tick:Hide()
	function row:Paint(lit)
		if type(self.key) ~= "number" then return end
		local tone, face = self.tone or Floors.STEEL, Floors.Face(state.map, self.key)
		self.badge:Set(face, tone, lit == true)
		Floors.Number(self.num, self.badge, face ~= nil)
		UI.Ink(self.num, face and C.head or lit and Floors.GRAPHITE or tone)
		UI.Tint(self.tick, face and C.head or lit and Floors.GRAPHITE or tone)
	end
	row.glyph = row:CreateTexture(nil, "OVERLAY")
	row.glyph:SetPoint("CENTER", row, "LEFT", 3 + L.mark / 2, 0)
	row.name = UI.Text(row, "", UI.TYPE.body, true, C.head)
	row.name:SetPoint("LEFT", 3 + L.mark + 8, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.tag = UI.Text(row, "", UI.TYPE.tiny, true, C.head)
	row.tag:Hide()
	row.says = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.says:SetPoint("RIGHT", -8, 0)
	row.says:SetJustifyH("RIGHT")
	row.says:SetWordWrap(false)
	row.icons = {}
	row:SetScript("OnEnter", function(self) Hover(self.key, true) end)
	row:SetScript("OnLeave", function(self) Hover(self.key, false) end)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Turn(self.key)
		Fill()
	end)
	return row
end

-- Adds a row. key: the page it opens. glyph: for a page that isn't a boss. says, color, items: from Has.
local function Line(y, width, key, glyph, name, says, color, items)
	local row = Take(own.rows, ListRow, own.body.content)
	row.key = key
	own.byKey[key] = row
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", 0, -y)
	row:SetWidth(width)
	local number = type(key) == "number"
	row.badge:SetShown(number)
	row.glyph:SetShown(not number)
	row:Glow(false)
	local down = number and Run.Killed(state.map, key)
	local upNext = number and Run.Next(state.map) == key
	row.tick:SetShown(down == true)
	-- "NEXT" during a run, else how you get to fight it.
	local kind = number and not down and J.KIND[J.Guide(state.map, key).kind] or nil
	local tagged = upNext == true or kind ~= nil
	row.tag:SetShown(tagged)
	row.tag:SetText(upNext and "NEXT" or kind and kind:upper() or "")
	UI.Ink(row.tag, upNext and Shy.Theme.Accent or C.dim)
	row.badge:SetAlpha(down and 0.55 or 1)
	UI.Ink(row.name, down and C.dim or C.head)
	if number then
		row.tone = own.tones[key]
		row.num:SetText(down and "" or J.Step(state.map, key))
		row:Paint(false)
	else
		UI.GlyphArt(row.glyph, glyph)
		UI.Tint(row.glyph, C.dim)
	end
	row.name:SetText(name)
	row.says:SetText(says)
	UI.Ink(row.says, color or C.dim)
	-- Icons are placed from the right, last one first, so they read best to worst from the left.
	local taken = 8 + math.ceil(row.says:GetStringWidth())
	local shown = math.min(L.icons, #(items or NONE))
	for i = 1, shown do
		local b = RowIcon(row, i)
		local item = items[shown - i + 1]
		b.item = item
		b.icon:SetTexture(C_Item.GetItemIconByID(item))
		local _, _, quality = C_Item.GetItemInfo(item)
		b.slot:Quality(quality)
		b:ClearAllPoints()
		b:SetPoint("RIGHT", row, "RIGHT", -(taken + 8 + (i - 1) * (L.icon + L.iconGap)), 0)
		b:Show()
	end
	for i = shown + 1, #row.icons do row.icons[i]:Hide() end
	if shown > 0 then taken = taken + 8 + shown * (L.icon + L.iconGap) - L.iconGap end
	local room = math.max(40, width - (3 + L.mark + 8) - taken - 8 - (tagged and row.tag:GetStringWidth() + 8 or 0))
	UI.FitWords(row.name, room - 3, 0.7)
	row.name:SetWidth(room)
	if tagged then
		row.tag:ClearAllPoints()
		row.tag:SetPoint("LEFT", row.name, "LEFT", math.min(room, row.name:GetStringWidth()) + 8, 0)
	end
	return y + L.row + L.rowGap
end

function Journal.Row(key)
	local row = own.byKey[key]
	return row and row:IsShown() and row or nil
end

-- The overview's rows: every boss, then the other pages.
local function List(y, width)
	local map = state.map
	local book = J.Book(map)
	local wings = Floors.Wings(map)
	if wings then
		-- One section per wing, then the bosses that aren't on any floor.
		local listed = {}
		for _, wing in ipairs(wings) do
			y = Kick(y + (wing.index > 1 and 6 or 0), width, wing.name, (ns.Levels(wing.low, wing.high, true))) + 2
			for _, index in ipairs(J.Order(map)) do
				if Floors.WingOf(map, index) == wing.index then
					local has = own.has[index]
					y = Line(y, width, index, nil, book.bosses[index].name, has[2], has[3], has[1])
					listed[index] = true
				end
			end
		end
		local rest = {}
		for index in ipairs(book.bosses) do
			if not listed[index] then rest[#rest + 1] = index end
		end
		if #rest > 0 then y = Kick(y + 6, width, "Bosses", tostring(#rest)) + 2 end
		for _, index in ipairs(rest) do
			local has = own.has[index]
			y = Line(y, width, index, nil, book.bosses[index].name, has[2], has[3], has[1])
		end
	else
		y = Kick(y, width, "Bosses", tostring(#book.bosses)) + 2
		for _, index in ipairs(J.Order(map)) do
			local has = own.has[index]
			y = Line(y, width, index, nil, book.bosses[index].name, has[2], has[3], has[1])
		end
	end
	local trash = J.Loot(map, "trash")
	local rest = #trash
	for _, other in ipairs(J.Others(map)) do rest = rest + #other.loot end
	local quests = Quests(map)
	if rest > 0 or #quests > 0 then y = Kick(y + 8, width, "Also") + 2 end
	if rest > 0 then
		local items, says, color = Has(trash, false)
		if says == "No drops yet" or color == C.dim then says = Count(rest, "drop", "drops") end
		y = Line(y, width, "trash", "loot", "The rest", says, color, items)
	end
	if #quests > 0 then
		local done = Handed(quests)
		y = Line(y, width, "quests", "book", "Quests", ("%d of %d turned in"):format(done, #quests), done == #quests and C.good or C.alert)
	end
	local sets = J.Sets(map)
	if #sets > 0 then
		if rest == 0 and #quests == 0 then y = Kick(y + 8, width, "Also") + 2 end
		local pieces = 0
		for _, one in ipairs(sets) do pieces = pieces + #one.here end
		y = Line(y, width, "sets", "star", "Sets", ("%s here of %s"):format(Count(pieces, "piece", "pieces"), Count(#sets, "set", "sets")))
	end
	local run, kept = Run.Of(map), Run.History(map)
	if run or #kept > 0 then
		if rest == 0 and #quests == 0 and #sets == 0 then y = Kick(y + 8, width, "Also") + 2 end
		local best = Run.Best(map)
		local says = run and not run.ended and ("On it for " .. Run.Time(Run.Clock(map)))
			or (best and ("%s  \194\183  best %s"):format(Count(#kept, "run", "runs"), Run.Time(best)))
			or Count(#kept, "run", "runs")
		y = Line(y, width, "runs", "clock", "Your runs", says, run and not run.ended and Shy.Theme.Accent or C.dim)
	end
	return y + 6
end

---------------------------------------------------------------------------
-- The pages
---------------------------------------------------------------------------
-- A line that says how many drops the "For me" filter left out.
local function Hidden(y, width, left)
	if left == 0 then return y end
	return Note(y, width, left == 1 and "1 drop isn't an upgrade for you. Pick Everything to see it."
		or ("%d drops aren't upgrades for you. Pick Everything to see them."):format(left)) + 4
end

-- The Drops section: drops seen in this game, then drops from Classic data. none: the text if `rows` is empty.
local function LootSections(y, width, rows, none)
	-- The For me / Everything filter needs ShyGear.
	local choices = Shy.addons.Gear and own.choices
	if choices then
		choices:ClearAllPoints()
		choices:SetPoint("TOPRIGHT", own.body.content, "TOPLEFT", width, -y + 4)
		choices:Refresh()
		choices:Show()
	elseif own.choices then
		own.choices:Hide()
	end
	y = Kick(y, choices and width - choices:GetWidth() - 8 or width, "Drops") + 3
	if #rows == 0 then return Note(y, width, none) + 6 end
	local picked, left = Loot.Pick(rows)
	if #picked == 0 then
		return Note(y, width, left == 1 and "Its only drop isn't an upgrade. Pick Everything to see it."
			or ("None of its %d drops are upgrades. Pick Everything to see them."):format(left)) + 6
	end
	for _, part in ipairs(Loot.BySource(picked)) do
		local word, aside
		if part.key == "here" then
			word = "In this game"
			aside = part.kills > 0 and ("counted over %s"):format(Count(part.kills, "kill", "kills")) or "seen by players here"
		else
			word, aside = "In Classic", "may differ in this game"
		end
		y = Loot.Lay(own.body.content, Kick(y, width, word, aside, true), width, part.rows) + 6
	end
	return Hidden(y, width, left)
end

-- Lines of text, each after its number, or after a dot if `plain`.
local function Steps(y, width, lines, plain)
	for i, words in ipairs(lines) do
		local step = Take(own.steps, function(parent)
			local f = CreateFrame("Frame", nil, parent)
			f.num = UI.Text(f, "", UI.TYPE.note, true, C.head)
			f.num:SetPoint("TOPLEFT", 2, 0)
			f.text = UI.Text(f, "", UI.TYPE.note, false, C.text)
			f.text:SetPoint("TOPLEFT", L.step, 0)
			f.text:SetJustifyH("LEFT")
			f.text:SetWordWrap(true)
			return f
		end, own.body.content)
		step:ClearAllPoints()
		step:SetPoint("TOPLEFT", 0, -y)
		step.num:SetText(plain and "\194\183" or tostring(i))
		UI.Ink(step.num, Shy.Theme.Accent)
		step.text:SetWidth(width - L.step - 4)
		step.text:SetText(words)
		local tall = math.max(L.note, (step.text:GetStringHeight() or 0) + 5)
		step:SetSize(width, tall)
		y = y + tall
	end
	return y
end

-- A place that isn't a boss: its icon, its name and what it's for. A click shows it on the map.
local function PointRow(parent)
	local row = CreateFrame("Button", nil, parent)
	Journal.Line(row)
	row.badge = Shy.Maps.Mark(row, L.point)
	row.badge:SetPoint("LEFT", 4, 0)
	row.name = UI.Text(row, "", UI.TYPE.body, true, C.head)
	row.name:SetPoint("TOPLEFT", L.point + 12, -4)
	row.name:SetJustifyH("LEFT")
	row.says = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.says:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
	row.says:SetJustifyH("LEFT")
	row.says:SetWordWrap(true)
	row:SetScript("OnEnter", function(self) self:Glow(true) end)
	row:SetScript("OnLeave", function(self) self:Glow(false) end)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		local floor = Floors.PointFloor(state.map, self.point.name)
		if floor and floor ~= state.floor then
			state.floor = floor
			Fill()
		end
		own.middle:Seek(self.point.name)
	end)
	return row
end

-- The places that bring out a boss, or with nil those that don't belong to one. Several of the same name share a row.
local function Points(y, width, boss)
	local listed = {}
	for _, point in ipairs(J.Points(state.map)) do
		if point.boss == boss then
			if listed[point.name] then
				listed[point.name].count = listed[point.name].count + 1
			else
				listed[point.name] = { point = point, count = 1 }
				listed[#listed + 1] = listed[point.name]
			end
		end
	end
	for _, one in ipairs(listed) do
		local row = Take(own.points, PointRow, own.body.content)
		row.point = one.point
		row:Glow(false)
		row.badge:Set(one.point.kind, Shy.Theme.Accent, false)
		row.name:SetText(one.count > 1 and ("%s  \195\151%d"):format(one.point.name, one.count) or one.point.name)
		row.says:SetWidth(width - L.point - 18)
		row.says:SetText(one.point.says or "")
		local tall = math.max(L.pointLeast, 4 + math.ceil(row.name:GetStringHeight() or 0) + 2 + math.ceil(row.says:GetStringHeight() or 0) + 6)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		row:SetSize(width, tall)
		y = y + tall
	end
	return y, #listed
end

-- What Classic needs to let you in. The data is "level:item:quest", with 0 for none.
local function Asked(y, width)
	local asked = ns.data.dungeonEnter and ns.data.dungeonEnter[state.map]
	local level, item, quest = (asked or ""):match("^(%d+):(%d+):(%d+)$")
	level, item, quest = tonumber(level) or 0, tonumber(item) or 0, tonumber(quest) or 0
	if level == 0 and item == 0 and quest == 0 then return y end
	-- Only a level, and you have it.
	if item == 0 and quest == 0 and UnitLevel("player") >= level then return y end
	y = Kick(y, width, "To get in", "in Classic") + 2
	if level > 0 then
		y = Note(y, width, ("Level %d"):format(level), UnitLevel("player") >= level and C.good or C.alert)
	end
	if item > 0 then
		local name = C_Item.GetItemNameByID(item)
		if not name then C_Item.RequestLoadItemDataByID(item) end
		local have = C_Item.GetItemCount(item, true) > 0
		y = Note(y, width, have and "You have " .. (name or "the item") or "Bring " .. (name or "an item"), have and C.good or C.alert)
	end
	if quest > 0 then
		local name = C_QuestLog.GetTitleForQuestID(quest)
		local done = C_QuestLog.IsQuestFlaggedCompleted(quest)
		name = name and ("\"" .. name .. "\"")
		y = Note(y, width, done and "You've done " .. (name or "the quest") or "Do " .. (name or "a quest") .. " first",
			done and C.good or C.alert)
	end
	return y + 8
end

-- The figures at the top of the overview, and what the bosses need from your group.
local function Insights(y, width)
	local wing = Wing()
	local one = J.Book(state.map).one
	if wing then
		one = setmetatable({ low = wing.low, high = wing.high, wing = wing.index, key = one.map .. ":" .. wing.index },
			{ __index = one })
	end
	local worth, list = Worth.Of(one), {}
	if worth.chance then
		local share = math.floor(worth.chance * 100 + 0.5)
		list[#list + 1] = { value = share < 1 and "<1%" or (share .. "%"), label = "upgrade chance a run", color = C.good }
	end
	if worth.quests > 0 then
		local quests = Count(worth.quests, "quest", "quests")
		list[#list + 1] = worth.xp > 0 and { value = BreakUpLargeNumbers(worth.xp) .. " XP", label = "from " .. quests, color = C.alert }
			or { value = tostring(worth.quests), label = worth.quests == 1 and "quest left" or "quests left", color = C.alert }
	end
	if worth.best then
		list[#list + 1] = { value = Run.Time(worth.best), label = "your best run" }
	elseif worth.runs > 0 then
		list[#list + 1] = { value = tostring(worth.runs), label = worth.runs == 1 and "run so far" or "runs so far" }
	end
	if #list > 0 then y = Picks.Stats(own.body.content, y + 2, width, list) + 8 end
	local needs = Worth.Needs(state.map, Worth.Bosses(one))
	if #needs > 0 then
		y = Kick(y, width, "Bring", "how many bosses need it") + 3
		y = Picks.Needs(own.body.content, y, width, state.map, needs) + 6
	end
	return y
end

local function Overview(y, width)
	local map = state.map
	local book = J.Book(map)
	y = Insights(y, width)
	y = List(y, width)
	local below, count = Points(y + L.kick + 2, width, nil)
	if count > 0 then
		Kick(y, width, "Good to know")
		y = below + 8
	end
	local notes = J.Notes(map)
	if #notes > 0 then y = Steps(Kick(y, width, "Getting there") + 2, width, notes, true) + 8 end
	y = Asked(y, width)
	local wants = {}
	for _, want in ipairs(J.WantedIn(map)) do
		for _, row in ipairs(J.Loot(map, want.index or "trash")) do
			if row.item == want.item then
				if C_Item.GetItemCount(row.item, true) > 0 then row = setmetatable({ note = "You have it" }, { __index = row }) end
				wants[#wants + 1] = row
			end
		end
	end
	if #wants > 0 then
		y = Loot.Lay(own.body.content, Kick(y, width, "Starred", Count(#wants, "drop", "drops")) + 3, width, wants) + 8
	end
	local recipes, listed = {}, {}
	local function Recipes(rows)
		for _, row in ipairs(rows) do
			local _, _, _, _, _, class = C_Item.GetItemInfoInstant(row.item)
			if class == Enum.ItemClass.Recipe and not listed[row.item] then
				listed[row.item] = true
				recipes[#recipes + 1] = row
			end
		end
	end
	for index = 1, #book.bosses do Recipes(J.Loot(map, index)) end
	Recipes(J.Loot(map, "trash"))
	if #recipes > 0 then
		y = Loot.Lay(own.body.content, Kick(y, width, "Recipes", Count(#recipes, "drop", "drops")) + 3, width, recipes) + 8
	end
	if Shy.addons.Gear then
		local best, seen = {}, {}
		for index = 1, #book.bosses do
			for _, row in ipairs(J.Loot(map, index)) do
				local v = not seen[row.item] and Loot.Verdict(row.item)
				if v and v.kind == "upgrade" then
					seen[row.item] = true
					best[#best + 1] = { row = row, score = v.score or 0 }
				end
			end
		end
		table.sort(best, function(a, b) return a.score > b.score end)
		if #best > 0 then
			local rows = {}
			for i = 1, math.min(L.best, #best) do rows[i] = best[i].row end
			local aside = #best > L.best and ("the best %d of %d"):format(L.best, #best) or nil
			y = Loot.Lay(own.body.content, Kick(y, width, "Best for you", aside) + 3, width, rows) + 8
		end
	end
	return y
end

local function BossPage(y, width, index)
	local map = state.map
	local boss = J.Book(map).bosses[index]
	local guide = J.Guide(map, index)
	if guide.where then
		y = Kick(y, width, "Where it is", guide.rough and "roughly" or nil) + 2
		y = Note(y, width, guide.where, C.text) + 6
	end
	if guide.start then
		y = Kick(y, width, guide.kind == "summon" and "How to bring it out" or "How to get to it") + 2
		y = Steps(y, width, guide.start) + 2
		y = Points(y, width, index) + 6
	end
	if guide.plan then y = Steps(Kick(y, width, "How to fight it") + 2, width, guide.plan, true) + 6 end
	local spells = J.Spells(map, index)
	local from, has = {}, {}
	for _, row in ipairs(spells) do has[row.seen and "seen" or row.tip and "guide" or "classic"] = true end
	if has.guide then from[#from + 1] = "from guides" end
	if has.classic then from[#from + 1] = "as in Classic" end
	if has.seen then from[#from + 1] = "seen in your fights" end
	local under = Kick(y, width, "What it does", #from > 0 and table.concat(from, ", ") or nil) + 3
	if #spells > 0 then
		y = Boss.Lay(own.body.content, under, width, spells) + 8
	else
		y = Note(under, width, boss.npc > 0 and "No abilities known yet. You'll see them here after you fight it."
			or "Nothing known about this boss yet. You'll see it here once you've met it, and its casts once you've fought it.") + 6
	end
	return LootSections(y, width, J.Loot(map, index), "No drops known yet. They show here once you've looted it.")
end

local function TrashPage(y, width)
	local map = state.map
	y = LootSections(y, width, J.Loot(map, "trash"), "No drops known anywhere in it yet.")
	-- Creatures that aren't bosses but have drops recorded.
	local hidden = 0
	for _, other in ipairs(J.Others(map)) do
		local picked, left = Loot.Pick(other.loot)
		hidden = hidden + left
		if #picked > 0 then
			y = Loot.Lay(own.body.content, Kick(y, width, other.name, "seen by players here", true), width, picked) + 6
		end
	end
	return Hidden(y, width, hidden)
end

local function SetsPage(y, width)
	for _, one in ipairs(J.Sets(state.map)) do
		local name = C_Item.GetItemSetInfo(one.set)
		local rows = {}
		for _, piece in ipairs(one.here) do
			rows[#rows + 1] = setmetatable({ note = piece.from or "The rest" }, { __index = piece.row })
		end
		y = Kick(y, width, name or "A set", ("%d of its %d drop here"):format(#one.here, #one.pieces)) + 3
		y = Loot.Lay(own.body.content, y, width, rows) + 8
	end
	return y
end

local function RunsPage(y, width)
	local map = state.map
	local book = J.Book(map)
	local run = Run.Of(map)
	if run then
		local down = 0
		for _ in pairs(run.kills) do down = down + 1 end
		local of = Run.Bosses(map)
		y = Kick(y, width, run.ended and "Your last run" or "This run",
			("%s  \194\183  %d of %d down"):format(Run.Time(Run.Clock(map)), down, #of)) + 2
		for _, index in ipairs(of) do
			local at = run.kills[index]
			y = Note(y, width, ("%d  %s   %s"):format(J.Step(map, index), book.bosses[index].name, at and ("down at " .. Run.Time(at)) or "alive"),
				at and C.text or C.dim)
		end
		y = y + 8
	end
	local kept = Run.History(map)
	if #kept > 0 then
		local best = Run.Best(map)
		y = Kick(y, width, "Before", best and ("best " .. Run.Time(best)) or nil) + 2
		for _, one in ipairs(kept) do
			local whole = one.killed >= one.of
			y = Note(y, width, ("%s   %s   %d of %d"):format(date("%b %d, %H:%M", one.at), Run.Time(one.took), one.killed, one.of),
				whole and (best == one.took and C.good or C.text) or C.dim)
		end
	elseif not run then
		y = Note(y, width, "None yet. A run starts when you walk in.", C.dim)
	end
	return y
end

-- A quest's row. A click guides you to row.to, who gives or takes the quest. nil if they're inside the dungeon.
local function QuestRow(parent)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(L.quest)
	Journal.Line(row)
	row.level = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.level:SetPoint("LEFT", 8, 0)
	row.level:SetWidth(20)
	row.level:SetJustifyH("LEFT")
	row.name = UI.Text(row, "", UI.TYPE.body, false, C.head)
	row.name:SetPoint("LEFT", 30, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.says = UI.Text(row, "", UI.TYPE.small, false, C.dim)
	row.says:SetPoint("RIGHT", -8, 0)
	row:SetScript("OnEnter", function(self)
		self:Glow(self.to ~= nil)
		if self.to then UI.Tip(self, self.to.name, self.where, { side = "TOP" }) end
	end)
	row:SetScript("OnLeave", function(self)
		self:Glow(false)
		UI.TipHide(self)
	end)
	row:SetScript("OnClick", function(self)
		local quest = Shy.addons.Quest
		if not (self.to and self.to.at and quest and quest.Go) then return end
		PlaySound(SOUNDKIT.UI_MAP_WAYPOINT_CLICK_TO_PLACE)
		quest:Go(self.to.at.map, self.to.at.x, self.to.at.y, self.to.name)
	end)
	return row
end

-- 1350 -> "1,350"
local function Thousands(n)
	local out = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- "in Westfall", "inside the dungeon", or nil if unknown.
local function Whereabouts(who)
	if not who then return nil end
	if who.inside then return "inside the dungeon" end
	local info = who.at and Shy.MapInfo(who.at.map)
	return info and info.name and ("in " .. info.name) or nil
end

-- Everything here comes from ShyQuest's plan for the dungeon, in the order it does the quests.
local function QuestsPage(y, width)
	local quest = Quest()
	local plan = quest and quest:DungeonPlan(state.map)
	if not plan then return y end
	local book = J.Book(state.map)
	local left = #plan.quests - Handed(plan.quests)
	if plan.running then
		y = Kick(y + L.top, width, "On its quests", plan.phase and ("now: " .. plan.phase:lower()) or nil) + 2
		y = Note(y, width, "Your card has every step, in order. The key below takes you back to your guide.", C.text) + 4
	elseif left > 0 then
		y = Note(y + L.top, width, "Get its quests puts every step on your card, with what to do first, where to pick each one up and where to turn it in.") + 4
	else
		y = y + L.top
	end
	-- The bosses a quest needs, as text. nil if none.
	local function Needs(one)
		local out = {}
		for _, creature in ipairs(one.needs or NONE) do
			for index, boss in ipairs(book.bosses) do
				if boss.npc == creature then out[#out + 1] = ("%s (boss %d)"):format(boss.name, J.Step(state.map, index)) end
			end
		end
		return #out > 0 and table.concat(out, ", ") or nil
	end
	local function Lay(one, to, where)
		local row = Take(own.quests, QuestRow, own.body.content)
		local says = STATE[one.state] or STATE.ahead
		row.level:SetText(one.level and one.level > 0 and tostring(one.level) or "")
		row.name:SetText(one.name)
		row.name:SetWidth(width - 30 - 76)
		row.says:SetText(says[1])
		UI.Ink(row.says, C[says[2]])
		UI.Ink(row.name, one.state == "done" and C.dim or C.head)
		row.to, row.where = to and to.at and to or nil, where
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		row:SetWidth(width)
		y = y + L.quest + 2
	end
	local function Section(state, word)
		local any = false
		for _, one in ipairs(plan.quests) do
			if one.state == state then
				if not any then
					any = true
					y = Kick(y + 4, width, word) + 2
				end
				if state == "carried" then
					local where = Whereabouts(one.taker)
					Lay(one, one.taker, one.taker and ("Turn it in " .. (where or "there")) or nil)
					for _, goal in ipairs(one.goals or NONE) do
						y = Note(y, width, goal.text, goal.done and C.good or C.text, L.under)
					end
					local needs = Needs(one)
					if needs then y = Note(y, width, "From " .. needs, C.alert, L.under) end
					if one.taker then
						y = Note(y, width, ("Turn in to %s%s"):format(one.taker.name, where and (" " .. where) or ""), C.dim, L.under)
					end
				elseif state == "ahead" then
					local where = Whereabouts(one.giver)
					Lay(one, one.giver, one.giver and ("Pick it up " .. (where or "there")) or nil)
					if one.giver then
						local xp = one.xp and one.xp > 0 and ("  \194\183  %s XP"):format(Thousands(one.xp)) or ""
						y = Note(y, width, ("From %s%s%s"):format(one.giver.name, where and (" " .. where) or "", xp), C.text, L.under)
					end
					-- The quests to finish before it. Parts of a chain often share a name, so those are counted together.
					local first, parts = {}, {}
					for _, before in ipairs(one.first or NONE) do
						if before.state ~= "done" then
							local at = parts[before.name]
							if at then
								first[at].count = first[at].count + 1
							else
								first[#first + 1] = { name = before.name, count = 1, carried = before.state == "carried" }
								parts[before.name] = #first
							end
						end
					end
					for i, before in ipairs(first) do
						first[i] = before.name .. (before.count > 1 and (" (%d parts)"):format(before.count)
							or before.carried and " (in your log)" or "")
					end
					if #first > 0 then y = Note(y, width, "First: " .. table.concat(first, ", then "), C.alert, L.under) end
				else
					Lay(one)
				end
				-- The game only knows the rewards of quests in your log. The others are from Classic data.
				local rewards = one.state ~= "done" and J.Rewards(one.id, one.state == "carried") or NONE
				if #rewards > 0 then y = Loot.Lay(own.body.content, y, width - L.under, rewards, L.under) + 4 end
			end
		end
	end
	Section("carried", "In your log")
	Section("ahead", "To pick up")
	Section("done", "Turned in")
	return Note(y + 6, width, "Rewards are from Classic until a quest is in your log. Then they're this game's.")
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
-- The face's size in the shell, below the header and inside the theme's frame. width, height: the shell's new size
-- during a resize.
local function ShellSize(width, height)
	local box = own.box
	local w, h = UI.BodySize(box)
	local l, r, b = UI.BodyFlush(box)
	return (width or w) - l - r, (height or h) - HEADER - b
end

---------------------------------------------------------------------------
-- The gamepad
---------------------------------------------------------------------------
-- pan: units a second at full tilt. turn, tilt: radians a second. zoom: how much closer a press goes.
-- wait: frames to wait for a mark, fewer than UI.PadTo tries for (5).
local PAD = { pan = 520, turn = 1.9, tilt = 1.1, zoom = 1.6, wait = 4 }

function PAD.In(frame, root)
	while frame and frame ~= root do frame = frame:GetParent() end
	return frame ~= nil
end
-- Whether a control is a mark on the dungeon.
function PAD.Mark(at)
	local up = at and at:GetParent()
	return up ~= nil and (up == own.place.sheet or up == own.view.sheet)
end
-- What a mark stands for. The frames are used again for other marks on every Fill, so this finds it back.
function PAD.Id(mark)
	if mark.index then return "boss " .. mark.index end
	if mark.point then return "point " .. mark.point.name end
	if mark.way then return "way " .. mark.way end
	return mark.start and "start" or tostring(mark.name)
end
-- The visible mark with one of these ids, else the first boss, else any. The second result is whether the id matched.
function PAD.MarkOf(...)
	local pane, found = own.middle, nil
	for i = 1, pane.shownMarks or 0 do
		local mark = pane.marks[i]
		if mark:IsVisible() then
			local id = PAD.Id(mark)
			for k = 1, select("#", ...) do
				if id == select(k, ...) then return mark, true end
			end
			if not found or (mark.index and not found.index) then found = mark end
		end
	end
	return found, false
end
-- Moves the pad to the mark with one of these ids. The 3D view shows its marks when it draws, a frame or more after Fill, so
-- this waits a few frames for the right one. Then any mark will do, else the 2D and 3D switch. The right one may only come
-- into view at the end of a flight: PAD.Still looks for it again then.
function PAD.ToMark(...)
	local ids, tries = { ... }, 0
	PAD.wanted, PAD.put = own.middle == own.view and own.view:Flying() and ids or nil, nil
	UI.PadTo(own.face, function()
		tries = tries + 1
		local mark, match = PAD.MarkOf(unpack(ids))
		if match then
			PAD.wanted = nil
			return mark
		end
		if tries < PAD.wait then return nil end
		PAD.put = mark or PAD.Any()
		return PAD.put
	end)
end
-- Where the pad starts on a page. The overview starts on the row of the page you came from, or on the first boss.
function PAD.Page(from)
	local row = state.page == "overview" and (Journal.Row(from) or Journal.Row((J.Order(state.map))[1]))
	return row or UI.PadStart(own.body.content) or own.band.back
end
-- Where it starts in the journal: the open dungeon in the list, else the page.
function PAD.Start()
	return own.rail:IsVisible() and Picks.Row() or PAD.Page()
end

-- Fill hides and reuses frames, so the pad could end up on something else. Held remembers what it's on, before, and
-- Regrip puts it back, after.
function PAD.Held()
	local at = UI.PadAt()
	if not (at and own.face and PAD.In(at, own.face)) then return nil end
	return { at = at, page = state.page, map = state.map, floor = state.floor, mark = PAD.Mark(at) and PAD.Id(at) or nil,
		list = PAD.In(at, own.rail) and state.query == "", body = PAD.In(at, own.body) }
end
function PAD.Regrip(held)
	local to
	if held.mark then
		-- After stairs, the ones back.
		return PAD.ToMark(held.mark, "way " .. tostring(held.floor))
	elseif held.list and state.query == "" then
		to = Picks.Row()
	elseif held.body and held.shown ~= own.shown or not held.at:IsVisible() then
		to = PAD.Page(held.page)
	end
	if to and to ~= UI.PadAt() then UI.PadTo(own.face, to) end
end
-- Any visible mark, else a button on the map: the 2D and 3D switch, or the way in where there's no 3D model. Else the page.
function PAD.Any()
	local mark = PAD.MarkOf()
	if mark then return mark end
	if own.depth:IsVisible() then return own.depth.buttons[own.middle == own.view and 2 or 1] end
	return own.out:IsVisible() and own.out or PAD.Page()
end
-- After the view moved under the pad: if its mark left the view, goes to one that's still there. A held stick calls this
-- every frame, and a new UI.PadTo cancels the one before, so it waits for that one first.
function PAD.Follow(at)
	if not (at and PAD.Mark(at)) or at:IsVisible() then return end
	if own.middle == own.view and own.view:Flying() then return PAD.ToMark(PAD.Id(at)) end
	local now = GetTime()
	if PAD.followed and now - PAD.followed < 0.1 then return end
	PAD.followed = now
	UI.PadTo(own.face, PAD.Any)
end
-- When the 3D view arrives: moves the pad to the mark it was meant for, unless you moved it yourself meanwhile.
function PAD.Still()
	local at, ids = UI.PadAt(), PAD.wanted
	PAD.wanted = nil
	if not ids then return PAD.Follow(at) end
	if at and not PAD.In(at, own.face) then return end
	if not at or at == PAD.put or not at:IsVisible() then PAD.ToMark(unpack(ids)) end
end

-- On the map and its corner buttons, LB and RB zoom, X goes back out, and the right stick moves the map or turns the
-- 3D view.
function PAD.Keys(frame)
	local function Zoom(dir)
		return {
			pair = "Zoom",
			text = function() return own.middle.map and (own.middle == own.view or own.middle.shown) and (dir > 0 and "In" or "Out") or nil end,
			off = function() return own.middle == own.place and not own.place:CanZoom(dir) end,
			run = function(at)
				own.middle:PadZoom(PAD.zoom ^ dir, PAD.Mark(at) and at or nil)
				PAD.Follow(at)
				UI.PadFootSoon()
			end,
		}
	end
	UI.PadAction(frame, "LB", Zoom(-1))
	UI.PadAction(frame, "RB", Zoom(1))
	local function Closer()
		if own.middle == own.view then return not own.view.home end
		return own.place:CanZoom(-1)
	end
	UI.PadAction(frame, "X", {
		text = function() return Closer() and "Whole map" or PAD.CanUp() and "Back" or nil end,
		run = function()
			if not Closer() then return Journal.Up() end
			if own.middle == own.view then own.view:Home() else own.place:Whole() end
			UI.PadFootSoon()
		end,
	})
	UI.PadStick(frame, {
		text = function()
			if own.middle == own.view then return "Turn" end
			return own.place:CanZoom(-1) and "Move" or nil
		end,
		move = function(x, y, elapsed)
			local at = UI.PadAt()
			if own.middle == own.view then
				own.view:Spin(-x * PAD.turn * elapsed, -y * PAD.tilt * elapsed)
			else
				own.place:Pan(x * PAD.pan * elapsed, y * PAD.pan * elapsed)
			end
			PAD.Follow(at)
		end,
	})
end
function PAD.CanUp()
	return state.page ~= "overview" or (ns.Sides ~= nil and ns.Sides.CanBack(state.map))
end

Holding = function() PAD.held = PAD.Held() end

local function Draw()
	local face = own.face
	if own.home == "shell" then
		own.w, own.h = ShellSize()
	end
	face:SetSize(own.w, own.h)
	if not state.map then state.map = Journal.Best() end
	local book = state.map and J.Book(state.map)
	if not book then return end
	if type(state.page) == "number" and not book.bosses[state.page] then state.page = "overview" end
	-- Everything below the bar is scaled by own.k, so its sizes are divided by it.
	local k = own.k
	local main = own.main
	local width, height = own.w / k, (own.h - L.bar) / k
	local col = math.max(L.col[2], math.min(L.col[3], math.floor(width * L.col[1])))
	local railed = width - col - L.rail - 2 * L.gap >= L.middle
	-- Without room for the list, a search still shows what it found, over the dungeon's part.
	local listed = railed or state.query ~= ""
	FillBar(own.w, book, railed)
	main:SetScale(k)
	main:ClearAllPoints()
	main:SetPoint("TOPLEFT", face, "TOPLEFT", 0, -L.bar / k)
	main:SetSize(width, height)
	-- Loot.Bar returns nil until ShyGear is on.
	if not own.choices then
		own.choices = Loot.Bar(own.body.content, function() Fill() end)
		Journal.bar = own.choices
	end
	if own.choices then own.choices:Hide() end
	local tall = height - 2 * L.gap
	local colW = col - L.gap
	own.rail:SetShown(listed)
	own.empty:SetShown(listed)
	local x = L.gap
	if listed then
		local under = 0
		if railed then
			own.search:SetParent(main)
			own.search:ClearAllPoints()
			own.search:SetPoint("TOPLEFT", main, "TOPLEFT", L.gap, -L.gap)
			own.search:SetWidth(L.rail)
			under = own.search:GetHeight() + L.gap
		end
		own.rail:ClearAllPoints()
		own.rail:SetPoint("TOPLEFT", main, "TOPLEFT", L.gap, -L.gap - under)
		own.rail:SetSize(L.rail, tall - under)
		FillRail(L.rail - L.railBar)
		x = x + L.rail + L.gap
	end
	-- Before FillPlace, which uses the tones.
	local needed = Needed(state.map)
	wipe(own.has)
	wipe(own.tones)
	for index, boss in ipairs(book.bosses) do
		local items, says, color = Has(J.Loot(state.map, index), boss.npc > 0 and needed[boss.npc])
		own.has[index] = { items, says, color }
		own.tones[index] = color ~= C.dim and color or nil
	end
	FillPlace(x, width - col - L.gap - x, tall)
	local housing = own.col
	housing:ClearAllPoints()
	housing:SetPoint("TOPLEFT", main, "TOPLEFT", width - col, -L.gap)
	housing:SetSize(colW, tall)
	local rim = math.max(UI.LookBorder(housing.shyLook)) + L.frame
	UI.LookContent(housing.shyLook, { rim, rim, rim, rim })
	local page = own.page
	local pageW, pageH = colW - 2 * rim, tall - 2 * rim
	page:ClearAllPoints()
	page:SetPoint("TOPLEFT", housing, "TOPLEFT", rim, -rim)
	page:SetSize(pageW, pageH)
	local isBoss = type(state.page) == "number"
	local sizes = L.band[isBoss and "boss" or state.page == "overview" and "overview" or "page"]
	local bandH = math.max(sizes[2], math.min(sizes[3], math.floor(tall * sizes[1])))
	own.band:ClearAllPoints()
	own.band:SetPoint("TOPLEFT", page, "TOPLEFT", 0, 0)
	FillBand(pageW, bandH, book)
	own.foot:ClearAllPoints()
	own.foot:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
	local keys = FillFoot(pageW)
	own.body:ClearAllPoints()
	own.body:SetPoint("TOPLEFT", page, "TOPLEFT", L.side, -(bandH + 4))
	own.body:SetSize(pageW - L.side, pageH - bandH - 4 - keys)
	own.body.content:SetWidth(pageW - L.side - L.scroll)
	Rest(own.kicks)
	Rest(own.notes)
	Rest(own.quests)
	Rest(own.rows)
	Rest(own.steps)
	Rest(own.points)
	wipe(own.byKey)
	Loot.Clear(own.body.content)
	Boss.Clear(own.body.content)
	Picks.Clear()
	local w = pageW - L.side - L.scroll
	local y
	if state.page == "overview" then
		y = Overview(0, w)
	elseif state.page == "trash" then
		y = TrashPage(L.top, w)
	elseif state.page == "quests" then
		y = QuestsPage(0, w)
	elseif state.page == "runs" then
		y = RunsPage(L.top, w)
	elseif state.page == "sets" then
		y = SetsPage(L.top, w)
	else
		y = BossPage(L.top, w, state.page)
	end
	own.sources:ClearAllPoints()
	own.sources:SetPoint("TOPLEFT", 2, -(y + 2))
	y = y + 20
	own.body.content:SetHeight(math.max(1, y))
	own.body:Update()
	-- Scroll to the top, but only for a new page. Fill also runs when something on the page changes.
	local shown = state.map .. ":" .. tostring(state.page)
	if own.shown ~= shown then
		own.shown = shown
		own.body:Reveal(0, 1)
	end
end

Fill = function()
	if not (own.face and Journal.IsOpen()) then return end
	local held = PAD.held or PAD.Held()
	PAD.held = nil
	if held then held.shown = own.shown end
	Draw()
	if held then PAD.Regrip(held) end
end
Journal.Fill = Fill
Journal.quests = own.quests   -- only used by tests

function Journal.Page(page)
	-- Search results would cover the page.
	if own.face then ClearSearch() end
	Turn(page)
	Fill()
end

function Journal.Up()
	if not state.map then return end
	if state.page ~= "overview" then
		Journal.Page("overview")
	elseif ns.Sides then
		ns.Sides.Back(state.map)
	end
end

function Journal.Out()
	if state.map and ns.Sides and ns.Sides.ToDoor then ns.Sides.ToDoor(state.map) end
end

local function Sources(self)
	local lines = UI.Lines()
	lines:AddLine("Where this comes from")
	lines:AddLine("Bosses and their order come from the game.", C.text[1], C.text[2], C.text[3], true)
	lines:AddLine(" ")
	lines:AddLine("Drops in this game", C.head[1], C.head[2], C.head[3])
	lines:AddLine("What players recorded here, with the kills they counted, and what you've looted yourself.", C.text[1], C.text[2], C.text[3], true)
	lines:AddLine(J.CREDIT, C.dim[1], C.dim[2], C.dim[3], true)
	lines:AddLine(" ")
	lines:AddLine("Drops in Classic, and what bosses do", C.head[1], C.head[2], C.head[3])
	lines:AddLine("From Classic. This game may differ.", C.text[1], C.text[2], C.text[3], true)
	lines:AddLine("Side entrances and rare spawns are from Classic too.", C.text[1], C.text[2], C.text[3], true)
	lines:AddLine(" ")
	lines:AddLine("The newest dungeons", C.head[1], C.head[2], C.head[3])
	lines:AddLine("Where bosses are, how to bring them out and how to fight them is from published guides, in our words. A place marked roughly may be some way off.",
		C.text[1], C.text[2], C.text[3], true)
	UI.Tip(self, lines, { side = "TOP" })
end

---------------------------------------------------------------------------
-- Creating the frames
---------------------------------------------------------------------------
-- Moves the face into the shell. width, height: as for ShellSize.
local function Shell(width, height)
	local box, face = own.box, own.face
	if own.home ~= "shell" then
		own.home = "shell"
		face:SetParent(box)
		face:SetFrameLevel(box:GetFrameLevel() + 1)
		face.ground:Hide()
		own.barX, own.k = nil, 1
	end
	local l = UI.BodyFlush(box)
	face:ClearAllPoints()
	face:SetPoint("TOPLEFT", UI.Body(box), "TOPLEFT", l, -HEADER)
	own.w, own.h = ShellSize(width, height)
	face:Show()
end

local function MakeBar(face)
	local bar = CreateFrame("Frame", nil, face)
	bar:SetPoint("TOPLEFT")
	bar:SetSize(L.w, L.bar)
	-- The same background as the map window's bar, which this covers.
	bar.fill = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
	bar.fill:SetAllPoints()
	UI.Paint(bar.fill, C.bg)
	bar.rule = bar:CreateTexture(nil, "ARTWORK")
	UI.Paint(bar.rule, C.border, UI.RULE.faint)
	bar.rule:SetHeight(1)
	bar.rule:SetPoint("BOTTOMLEFT")
	bar.rule:SetPoint("BOTTOMRIGHT")
	own.bar = bar
	if ns.Sides and ns.Sides.Switch then own.switch = ns.Sides.Switch(bar, "dungeons") end
	Journal.switch = own.switch
	own.crumbs = { Crumb(bar), Crumb(bar) }
	own.slash = UI.Words(bar, UI.NameFont(L.crumb), Shy.Skin.colors.idle)
	own.slash:SetText("/")
	own.search = UI.Input(bar, nil, function() return state.query end, function(text)
		state.query = text or ""
		Fill()
	end, { width = L.search, live = true, maxLetters = 40, placeholder = function() return "Dungeon or boss" end })
	own.search:Refresh()
end

local function MakeBand(main)
	local band = CreateFrame("Frame", nil, main)
	band.art = band:CreateTexture(nil, "ARTWORK")
	band.art:SetAllPoints()
	band.plain = band:CreateTexture(nil, "ARTWORK")
	band.plain:SetAllPoints()
	UI.Paint(band.plain, C.fill, 0.5)
	band.shade = band:CreateTexture(nil, "ARTWORK", nil, 1)
	band.shade:SetAllPoints()
	band.shade:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(band.shade, "HORIZONTAL", 0, 0, 0, 0.35, 0, 0, 0, 0)
	band.fade = band:CreateTexture(nil, "ARTWORK", nil, 2)
	band.fade:SetPoint("BOTTOMLEFT")
	band.fade:SetPoint("BOTTOMRIGHT")
	band.fade:SetHeight(1)
	band.fade:SetColorTexture(1, 1, 1, 1)
	-- The boss's model.
	band.stage = Boss.Stage(band, true)
	band.stage:SetPoint("BOTTOMLEFT", 0, 0)
	band.stage:Hide()
	-- The text goes on a frame above the model.
	local over = CreateFrame("Frame", nil, band)
	over:SetAllPoints()
	over:SetFrameLevel(band.stage:GetFrameLevel() + 10)
	band.over = over
	band.back = Step(over, -1, function() Journal.Up() end)
	band.back:SetPoint("TOPLEFT", 6, -6)
	Journal.up = band.back
	band.title = UI.Letter(UI.Text(over, "", L.title, true, C.head), { least = "shadow" })
	band.lesser = UI.Letter(UI.Text(over, "", L.lesser, true, C.head), { least = "shadow" })
	for _, text in ipairs({ band.title, band.lesser }) do
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
	end
	band.sub = UI.Letter(UI.Text(over, "", UI.TYPE.note, false, C.text), { least = "shadow" })
	-- The entrance's zone, as a button.
	band.where = CreateFrame("Button", nil, over)
	band.where:SetHeight(16)
	band.where.text = UI.Letter(UI.Text(band.where, "", UI.TYPE.note, true, C.hot), { least = "shadow" })
	band.where.text:SetPoint("LEFT", 4, 0)
	function band.where:Say(zone)
		self.text:SetText(zone)
		self:SetWidth(4 + math.ceil(self.text:GetStringWidth()) + 6)
	end
	band.where:SetScript("OnEnter", function(self)
		UI.Ink(self.text, C.head)
		UI.Tip(self, "The way in", nil, { side = "TOP" })
	end)
	band.where:SetScript("OnLeave", function(self)
		UI.Ink(self.text, C.hot)
		UI.TipHide(self)
	end)
	band.where:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Journal.Out()
	end)
	band.rest = UI.Letter(UI.Text(over, "", UI.TYPE.note, false, C.text), { least = "shadow" })
	band.rest:SetPoint("LEFT", band.where, "RIGHT", 0, 0)
	-- The previous and next boss, in the order you meet them.
	local function Along(by)
		local order = J.Order(state.map)
		local to = type(state.page) == "number" and order[J.Step(state.map, state.page) + by]
		if to then Journal.Page(to) end
	end
	band.next = Step(over, 1, function() Along(1) end)
	band.next:SetPoint("TOPRIGHT", -6, -6)
	band.prev = Step(over, -1, function() Along(-1) end)
	band.prev:SetPoint("RIGHT", band.next, "LEFT", -3, 0)
	own.band = band
end

local function MakeFoot(main)
	local foot = UI.FootBand(CreateFrame("Frame", nil, main))
	foot:SetHeight(L.foot)
	own.foot = foot
	own.run = Key(foot, "Get its quests", function()
		local quest = Quest()
		if not quest then return end
		if quest.Running and quest:Running() == state.map then quest:StopDungeon() else quest:RunDungeon(state.map) end
		Fill()
	end, L.footKey)
	own.lead = Key(foot, "Take me there", function() Lead(state.map) end, L.footKey, false, true)
	own.group = Key(foot, "Find a group", function()
		Shy:Fire("SHY_GROUP_WANTED", state.map)
	end, L.footKey, false, true)
end

local function Create()
	local box = UI.Window({
		id = "shymaps.dungeons", portrait = "Interface\\Icons\\Achievement_Dungeon_GloryoftheHero", is = "journal",
		name = "ShyMapsDungeons",
		title = "Dungeon journal",
		width = L.w, height = L.h,
		point = { "CENTER", "CENTER", 0, 20 },
		shown = function() return T.db.journal.open end,
		grip = { flow = function(_, width, height)
			if own.home == "shell" then
				Shell(width, height)
				Fill()
			end
		end, min = L.least },
		strata = "HIGH",
		maximize = true,
		onClose = function() T.db.journal.open = false end,
		close = function() Journal.Toggle(false) end,
		head = { size = "window", icon = T.mark, title = "Dungeons" },
	})
	own.box = box
	-- The theme's frame can change size, so fit the face inside it again.
	local function Reframe()
		if own.home == "shell" and Journal.IsOpen() then
			Shell()
			Fill()
		end
	end
	Shy:On("SHY_THEME", Reframe)
	Shy:On("SHY_BODY", function(f) if f == box then Reframe() end end)

	local face = CreateFrame("Frame", nil, box)
	face:SetSize(L.w, L.h - HEADER)
	face:EnableMouse(true)
	-- Only shown in the map window, to cover the map.
	face.ground = face:CreateTexture(nil, "BACKGROUND")
	face.ground:SetAllPoints()
	UI.Paint(face.ground, C.panel)
	face.ground:Hide()
	face:HookScript("OnHide", function() own.homed = false end)
	own.face = face
	Journal.face = face
	-- Gamepad: LB and RB switch pages, X goes back.
	local function PadTurn(dir)
		return {
			pair = "Pages",
			text = function()
				local beside = PageBeside(dir)
				return beside and (beside[2]:gsub("^%d+%s+", "")) or nil
			end,
			run = function()
				local beside = PageBeside(dir)
				if beside then Journal.Page(beside[1]) end
			end,
		}
	end
	UI.PadAction(face, "LB", PadTurn(-1))
	UI.PadAction(face, "RB", PadTurn(1))
	UI.PadAction(face, "X", { text = function() return PAD.CanUp() and "Back" or nil end, run = function() Journal.Up() end })
	-- Y switches between 2D and 3D, from anywhere in the journal.
	UI.PadAction(face, "Y", { text = function()
		return own.depth:IsVisible() and (own.middle == own.view and "2D" or "3D") or nil
	end, run = function()
		if own.depth:IsVisible() then own.depth.buttons[own.middle == own.view and 1 or 2]:Click() end
	end })
	UI.PadFirst(face, PAD.Start)

	MakeBar(face)

	-- Everything below the bar, so it can be scaled as one.
	local main = CreateFrame("Frame", nil, face)
	main:SetPoint("TOPLEFT", 0, -L.bar)
	main:SetSize(L.w, L.h - HEADER - L.bar)
	own.main = main

	own.rail = UI.ScrollArea(main, L.rail, L.h - HEADER - L.bar - 2 * L.gap, { room = L.railBar })
	Journal.rail = own.rail
	own.empty = UI.Text(main, "", UI.TYPE.note, false, C.dim)
	own.empty:SetPoint("TOP", own.rail, "TOP", 0, -10)
	own.empty:SetWidth(L.rail - 2 * L.gap)

	own.place, own.view = Floors.Pane(main), View.Pane(main)
	own.middle = own.place
	Journal.place, Journal.view = own.place, own.view
	own.view.onStill = PAD.Still
	own.corners = CreateFrame("Frame", nil, main)
	-- Above every level the view's model can use, and the marks on it.
	own.corners:SetFrameLevel(own.view:GetFrameLevel() + own.view.canvas.LEVELS + 20)
	own.depth = UI.Segments(own.corners, { "2D", "3D", "Walk" }, function(i)
		local view = i == 1 and "map" or "3d"
		if T.db.journal.view ~= view then
			T.db.journal.view = view
			Fill()
		end
		if i == 3 then
			if not own.view:Walking() then own.view:Walk() end
		elseif i == 2 and own.view:Walking() then
			own.view:Home()
		end
	end, { height = L.choice })
	own.view.onWalk = function(on)
		if on then T.db.journal.walked = true end
		if own.middle == own.view then
			own.depth:Select(on and 3 or 2)
			-- The other line, in the same place.
			if own.helpMost then Help(own.helpMost) end
		end
		UI.PadFootSoon()
	end
	Journal.depth = own.depth
	own.out = Key(own.corners, "", function() Journal.Out() end, L.corner, true)
	own.out:HookScript("OnEnter", function(self)
		UI.Tip(self, "The way in", nil, { side = "TOP" })
	end)
	own.out:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	Journal.out = own.out
	MakeSteer()
	for _, part in ipairs({ own.place, own.view, own.corners }) do PAD.Keys(part) end

	-- The column.
	own.col = CreateFrame("Frame", nil, main)
	UI.Panel(own.col, { looks = true, brackets = false, line = false })
	local page = CreateFrame("Frame", nil, own.col)
	page:SetFrameLevel(own.col:GetFrameLevel() + 1)
	page.ground = page:CreateTexture(nil, "BACKGROUND", nil, -8)
	page.ground:SetAllPoints()
	UI.Paint(page.ground, C.bg, L.ground)
	own.page = page
	MakeBand(page)
	own.body = UI.ScrollArea(page, L.col[2], 200)
	-- "Sources" at the end of every page, with the data's credits in its tooltip.
	own.sources = CreateFrame("Button", nil, own.body.content)
	own.sources.label = UI.Text(own.sources, "Sources", UI.TYPE.small, false, C.dim)
	own.sources.label:SetPoint("LEFT")
	own.sources:SetSize(48, 16)
	own.sources:SetScript("OnEnter", function(self)
		UI.Ink(self.label, C.text)
		Sources(self)
	end)
	own.sources:SetScript("OnLeave", function(self)
		UI.Ink(self.label, C.dim)
		UI.TipHide(self)
	end)

	MakeFoot(page)
	-- An item's or spell's data has loaded. That can change which drops are upgrades and how tall a row is.
	local function Late()
		Worth.Forget()
		if Journal.IsOpen() then Fill() end
	end
	Loot.OnLate(Late)
	Boss.OnLate(Late)
end

---------------------------------------------------------------------------
-- Opening it
---------------------------------------------------------------------------
local function Here()
	local _, kind, _, _, _, _, _, map = GetInstanceInfo()
	if (kind == "party" or kind == "raid") and map and J.Book(map) then return map end
end
Journal.Here = Here

-- The name can be secret inside a dungeon.
function Journal.Room(map)
	if Here() ~= map then return nil end
	local name = GetMinimapZoneText()
	if name == nil or issecretvalue(name) or name == "" then return nil end
	return name
end

-- Group members who share where they are (T.db.share) send "room\t<map>\t<room>" when they enter a room. An empty room
-- means they left the dungeon or stopped sharing.
local HEARD = 900            -- seconds before someone's last room is forgotten
local group = {}             -- sender -> { map, room, at }
local told                   -- the last "<map>\t<room>" you sent

function Journal.Others(map)
	local out
	local now = GetTime()
	for sender, heard in pairs(group) do
		if heard.map == map and now - heard.at <= HEARD then
			out = out or {}
			out[heard.room] = out[heard.room] or {}
			table.insert(out[heard.room], (Ambiguate(sender, "short")))
		end
	end
	for _, names in pairs(out or NONE) do table.sort(names) end
	return out
end

function Journal.Heard(msg, sender)
	if sender == nil or issecretvalue(sender) or Shy.IsMe(sender) then return end
	local map, room = msg:match("^room\t(%d+)\t(.*)$")
	map = tonumber(map)
	if not map then return end
	group[sender] = room ~= "" and { map = map, room = room, at = GetTime() } or nil
	if own.face and Journal.IsOpen() and state.map == map then Fill() end
end

-- Sends your room to the group, if it has changed.
local function Tell()
	local channel = Shy.GroupChannel()
	if channel ~= "PARTY" and channel ~= "RAID" then return end
	local map = T.db and T.db.share and Here() or nil
	local now = map and ((map .. "\t" .. (Journal.Room(map) or ""))) or nil
	if now == told then return end
	-- The map you last sent, to clear your room there.
	local was = told and told:match("^(%d+)\t")
	told = now
	if now then
		T:SendComm("room\t" .. now, channel)
	elseif was then
		T:SendComm("room\t" .. was .. "\t", channel)
	end
end
ns.OnApply(Tell)   -- sharing was turned off or on

-- You've entered another room. The floor is kept up to date while the journal is closed too, so it opens on yours.
local function Moved()
	Tell()
	if not (own.face and state.map and Here() == state.map) then return end
	local floor = Floors.RoomFloor(state.map, Journal.Room(state.map))
	if floor then state.floor = floor end
	if Journal.IsOpen() and state.query == "" then Fill() end
end
local walked = CreateFrame("Frame")
walked:RegisterEvent("ZONE_CHANGED")
walked:RegisterEvent("ZONE_CHANGED_INDOORS")
walked:RegisterEvent("ZONE_CHANGED_NEW_AREA")
walked:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(walked)
walked:SetScript("OnEvent", function()
	local ok, err = pcall(Moved)
	if not ok then geterrorhandler()(err) end
end)
Journal.walked = walked   -- only used by tests

-- The index of the boss you're targeting, or nil. A unit's name can be secret inside a dungeon.
local function Targeted(map)
	local name = UnitName("target")
	local book = map and J.Book(map)
	if not (name and book) or issecretvalue(name) then return nil end
	for index, boss in ipairs(book.bosses) do
		if boss.name == name then return index end
	end
end

function Journal.Home(parent, width, height, x, scale)
	if not own.face then Create() end
	local face = own.face
	own.home = "map"
	face:SetParent(parent)
	face:ClearAllPoints()
	face:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
	face:SetFrameLevel(parent:GetFrameLevel() + 1)
	face.ground:Show()
	own.w, own.h, own.barX, own.k = width, height, x, scale or 1
	local new = not own.homed
	own.homed = true
	face:Show()
	Fill()
	-- Only when it just opened. This also runs on every resize.
	if new then UI.PadTo(face, PAD.Start) end
end

-- Opens in the map window if that's open, otherwise in the shell. T.db.journal.open is only about the shell.
local function Show()
	local sides = ns.Sides
	if sides and sides.MapUp and sides.MapUp() then
		if T.db.journal.open then
			T.db.journal.open = false
			Shy.HUD.Update(own.box)
		end
		sides.Turn("dungeons")
		return
	end
	T.db.journal.open = true
	Shell()
	Shy.HUD.Update(own.box)
	own.box:Raise()
	Fill()
end

-- The dungeon to open when none is asked for: the best one for you, else the first that suits your level, else the first.
-- Returns its map and wing.
function Journal.Best()
	local list = Listed()
	local best = Worth.Best(list, 1)[1]
	if best then return best.one.map, best.one.wing end
	for _, want in ipairs({ "now", "soon" }) do
		for _, one in ipairs(list) do
			if one.kind == "dungeon" and Worth.Fits(one) == want then return one.map, one.wing end
		end
	end
	return list[1] and list[1].map, list[1] and list[1].wing
end

function Journal.Open(map, boss, wing)
	if not T.db then return end
	if not own.face then Create() end
	if not (map and J.Book(map)) then
		map, wing = Journal.Best()
		boss = nil
	end
	if map ~= state.map then
		state.floor = nil
		if ns.Sides then ns.Sides.Forget() end
	end
	Holding()
	ClearSearch()
	state.map = map
	state.page = map and boss and J.Book(map).bosses[boss] and boss or "overview"
	-- Start on the floor you're on, if you're in this dungeon.
	if map and state.floor == nil then state.floor = Floors.RoomFloor(map, Journal.Room(map)) end
	if map and type(state.page) == "number" then state.floor = Floors.FloorOf(map, state.page) or state.floor end
	local wings = map and wing and Floors.Wings(map)
	if wings and wings[wing] and wings[wing].floors[1] then state.floor = wings[wing].floors[1] end
	Show()
end

function Journal.IsOpen()
	if not T.db then return false end
	if T.db.journal.open == true then return true end
	local sides = ns.Sides
	return own.home == "map" and sides ~= nil and sides.Now() == "dungeons" and sides.MapUp() == true
end

function Journal.Toggle(open)
	if open == nil then open = not Journal.IsOpen() end
	if open then
		-- Which dungeon to show: the one you're in, or the last one open, or the one ShyQuest is guiding you to.
		local here = Here()
		if here and here ~= state.map then
			Journal.Open(here, Targeted(here))
			return
		end
		local quest = Quest()
		local map = here or state.map or (quest and quest.Running and quest:Running()) or nil
		if map ~= state.map or not own.face then
			Journal.Open(map)
		else
			Show()
		end
		return
	end
	local sides = ns.Sides
	if own.home == "map" and sides and sides.Now() == "dungeons" then sides.Turn("world") end
	T.db.journal.open = false
	if own.box then Shy.HUD.Update(own.box) end
end

function Journal.Yield()
	if not (T.db and T.db.journal.open) then return false end
	T.db.journal.open = false
	if own.box then Shy.HUD.Update(own.box) end
	return true
end

-- /shy dungeons [name]. Part of a dungeon's or boss's name is enough. Without one it opens or closes the journal.
function Journal.Command(words)
	words = strtrim(words or "")
	if words == "" then
		Journal.Toggle()
		return
	end
	local found = J.Search(words)[1]
	if found then
		Journal.Open(found.map, found.boss)
	else
		T:Print(("no dungeon or boss called |cffffffff%s|r."):format(words))
	end
end

if Shy.Command then Shy.Command("dungeons", "bosses and loot, on the dungeon or boss you name", Journal.Command) end

-- Something a page shows has changed.
local function Changed()
	-- Nothing is created yet. Clear the saved flag, so the shell doesn't open again by itself after a login.
	if not own.face then
		if T.db then T.db.journal.open = false end
		return
	end
	if Journal.IsOpen() then Fill() end
end
Shy:On("SHY_MAPS_SEEN", Changed)
Shy:On("SHY_MAPS_WANT", Changed)
Shy:On("SHY_MAPS_RUN", Changed)
Shy:On("SHY_GEAR", Changed)
Shy:On("SHY_DUNGEON_RUN", Changed)
-- Another addon was turned off or on.
Shy:On("SHY_SLEPT", Changed)
Shy:On("SHY_JOINED", Changed)
ns.OnApply(Changed)
