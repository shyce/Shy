-- The hub: the Shy window (/shy), where every setting has one home. A rail of rooms down its left with what each
-- holds now, the room on show beside it. Every addon's settings stand in one of them, the Settings room. Also
-- what an addon tells of its settings, /shy and its commands, the login splash and the version ping.
--
-- One window, whoever opens it. The rail holds the same rooms always, a subject each: Home, Parts, Theme, Screen,
-- Play, Keys, Game, Settings, Profile, Tools. Over the rail, one field that finds anything: a setting, a part, a
-- page, a command (/set and /shy <words> type into it). One rule says when a change is kept, in the header:
--   set up          every change happens right away, with its way back on the row
--   not set up yet  setup walks the same rail with a foot under it (Finish, Back, Next): nothing is kept until
--                   Finish, and closing puts it back
-- Every way in comes through Shy.Hub.Open, so each lands the same: a character that hasn't started sees the
-- invitation, one not set up yet is in the walk at the room asked for, one set up is in the room itself.
--
--   Shy.Hub.Open(room, here) the window: at a room ("home", "theme", "screen", "play", "keys", "game",
--                            "settings", "profiles", "tools"), at an addon's settings (the addon), or where it was.
--                            here: the room itself whatever the character (no walk, no invitation)
--   Shy.Hub.Find(words)      the window looking for some words, the field ready for more
--   Shy.Hub.Keeps(text, loud)   the header's line saying when a change is kept (nil: our own)
--   Shy.HubAsk(page, ask)       a question the room waits on, on a bar at the window's foot (further down)
--   Shy.HubBar(room, fn)        that bar standing under a room always, saying how it stands while nothing is asked
--   Shy.Hub.Close()          Shy.Hub.IsOpen()
--   Bus: SHY_HUB_CLOSED      the window was closed (not lent to a guest: the guest tells its own)
--   Shy.HubSection(room, build, order, tab)   a section of a room, under those before it (lower orders first; 50
--                            unless told). build(page, top) stands it under `top` (Shy.HubHead, Shy.HubPlace)
--                            and returns its last frame and a function that refreshes it; page.width is the
--                            room's. Built when the room first shows, after every addon has loaded.
--                            tab: in a room of tabs (the screen's), the tab it stands under; see Tabbed
--   Shy.HubPad(room, build)  a room's page in gamepad mode, in place of its sections (a room with a `pad` page: the
--                            screen's). build(page, top) -> its frame and a function that refreshes it, or nil for
--                            nothing to pick
--   Shy.HubHead(page, top, text)    a section's caption, under what stands above it; returns its frame. A room's
--                            captions hang under its row on the rail while it is open, each a click from its section
--   Shy.HubPlace(page, frame, top)  a section with no caption, under what stands above it
--   Shy.HubBrief(room, fn, told)   what a room holds now in a few words, under its name on the rail. Asked as the
--                            window opens, and again once stale. told: its owner says when (Shy.HubBriefStale);
--                            else it is also asked again when a setting or a game option changes, or after a press
--   Shy.HubBriefStale(room)  a room's words to be asked again, the next frame if the window is open (no room: every
--                            room whose words no owner keeps up)
--   Shy.HubWarm(fn, first, room)   work a room does as it is made, done a few ms a frame while the window is open:
--                            fn(deadline) -> true once done. first: what the room in sight lacks. Else it is work
--                            ahead for `room` (by default the room being made as it is asked for), done only while
--                            that room is the one in sight or its row is under the mouse or the pad on the rail,
--                            once the room in sight is whole and the window has rested. Work ahead with no room is
--                            done then too. A room nobody points at is never made ahead
--   Shy.HubAhead(room)       a room made ahead the same way, so it shows at once when its row is clicked
--   Shy.HubTurn()            in a section's build, between two rows: the turn may end there, the rest built in the
--                            next. From the build's own loop only (never a handler, nor under a pcall)
--   Shy.Command(word, help, fn)     /shy <word>: fn(rest), the words after it as typed. `word` may be several
--                            ("errors clear"): the longest the typed words begin with runs. With `help`, listed:
--                            only what a player would type has one. A word for finding faults (a report to
--                            copy, a test) runs without, and is never shown
--   T:Command(word, help, fn)       an addon's: /shy <its name> <word>. No word: /shy <its name> alone, which
--                            opens its settings unless told otherwise
--   T:Settings(list)         an addon's settings, told as a list (Settings.lua has what an entry may say). They
--                            stand in the Settings room, found as you type. Told again, the list grows
--   T:OpenOptions()          the window at them
--   /shy <anything else>     typed into the field; /set does the same
--
-- The setup walks through the same window: lent, the rail keeps its rooms and a foot opens under the room.
--   Shy.Hub.Lend(guest)      the window open on a guest's pages: guest = { words, name (after the window's name in
--                            its header), Go(room) (a row clicked, or a room asked for: true once the guest shows a
--                            page of its own for it; false, the room's own page shows over the foot and the guest's
--                            Aside() puts its page away), Kid(room, kid) (a line under a row), Lay(sizing) (the
--                            window resized: Shy.Hub.Size; sizing, a corner still dragged, every frame the mouse
--                            moves, so nothing is read again), Close() (its ×), Leave() (the rooms asked for
--                            themselves), Hidden(box) (the window hidden by Esc or the game), Away() (true: kept
--                            out of sight, still open) }. The guest tells the rail what its rooms hold: the words
--                            under a row, its lines, its check (box.rail). Returns the window: box.rail, box.scroll,
--                            box.content (a page at Shy.Hub.IN across), box.foot. Shy.Hub.Lent(): the guest, or nil
--   Shy.Hub.Theirs()         the guest's own page is on show again (after a room of ours stood over its foot)
--   Shy.Hub.Return(shut)     the window back to its own rooms, open (shut: closed)
--   Shy.Hub.Size()           the page's width (500 to 1600) and the room's height under the header, now
--   Shy.Hub.Short()          the window is short: what a page can do without gives its height to the rest
--   Shy.Hub.Band(parent, width)      the band that names your character: band:Tell(setup) (the edge gold while
--                            setting up: nothing is kept yet); band.who, band.what
--   Shy.Hub.Tile(parent, width)      a tile: b.icon, b.name, b.line (cut where the tile ends); Shy.Hub.HOME its sizes
--   Shy.Hub.Caption(parent, width, text)   a caption over a group, a rule after its words
local Shy = Shy
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme
local Addon, core = Shy.AddonPrototype, Shy.core
local C = UI.colors
local max = math.max

local Hub = {}
Shy.Hub = Hub

-- The game's own Options list ShyUI once: a page whose button opens the window.
local door = CreateFrame("Frame")
door:Hide()
local function DoorName()
	return B.Icon(core.mark, 16) .. " " .. B.Name()
end
Shy.category = Settings.RegisterCanvasLayoutCategory(door, DoorName())
Settings.RegisterAddOnCategory(Shy.category)
-- (The list's name carries the accent in escape codes: written again on a theme change.)
Shy:On("SHY_THEME", function() Shy.category:SetName(DoorName()) end)
door:SetScript("OnShow", function(self)
	if self.built then return end
	self.built = true
	local emblem = UI.PageHeader(self, core)
	local open = UI.Button(self, ("Open %s"):format(B.Plain()), 180, function()
		SettingsPanel:Close(true)
		Hub.Open()
	end)
	open:SetHeight(30)
	open:SetPrimary(true)
	open:SetPoint("TOPLEFT", emblem, "BOTTOMLEFT", 0, -40)
	local words = UI.Text(self, "Everything is in one window. Type /shy to open it from anywhere.", UI.TYPE.body, false, C.dim)
	words:SetPoint("LEFT", open, "RIGHT", 14, 0)
end)

-- The window: the rail flush with its left edge, a rule, then the room, IN from the scroll area's edge, then the
-- scroll bar, RIGHT in from the look's frame on the right. The room flows with the window, up to MOST across.
-- GLIDE: seconds the room takes to glide to a section picked on the rail; AIR: room left over a section's head
-- there, and how near the top a head counts as the one in view.
local W = { EDGE = 2, RAIL = 220, PAD = 28, IN = 24, PAGE = 700, SCROLL = 14, RIGHT = 6, TOP = 16, FOOT = 14, PAGE_H = 580,
	FADE = UI.MOTION.fade, SOON = 0.05, SETTLED = 0.5, GLIDE = 0.28, AIR = 10, MOST = 1600,
	WALK = 46, UNDER = 12, STEP = 10, STICK = 12, MODE = 6, FIND = 26, FIND_IN = 10, FIND_UNDER = 8, KEEPS = 16,
	TABS = 30, TABS_UNDER = 18, TABS_TEXT = UI.ROOM_TABS, WARM = 2, START = 0.5, REST = 0.5,
	SLIM = 152, NARROW = 500, SHORT = 440, BRIEF = 520, CREDIT = 44, CREDIT_SLIM = 58 }
-- The window is made at PAGE by PAGE_H. Made smaller, its rail goes SLIM first (names alone), then the page narrows
-- to NARROW at the least and shortens to SHORT. Under BRIEF tall, a room's heading goes (Hub.Short). CREDIT: what
-- the credit takes of the rail's foot (CREDIT_SLIM: on the slim one, where its words take two lines).
-- FIND: the field over the rail, FIND_IN from the rail's sides, FIND_UNDER over its first row. KEEPS: the header's
-- line, that far left of its buttons. WARM: ms a frame of work done ahead (Shy.HubWarm), and of a room shown as it
-- fills. START: ms into a turn a section made ahead may still begin. REST: seconds the window stands with its room
-- whole before the room under the mouse on the rail is made ahead. A quick look (a room opened and the window shut)
-- pays for that room alone; half a second is about the time to read its top.
-- WALK: the foot a guest walks its pages on, up from the window's bottom to its rule; UNDER: room over that rule.
-- MODE: between the window's name and what it is doing, a word space.
-- MOST: the widest a room flows to (maximized), the width the setup window's pages are laid out at, so every
-- shared section is known to stand there. STEP: the widths a room is laid out at go in steps of this (PAGE and
-- MOST among them): a room is built for each width it stands at and kept, so there are few.
W.HEADER = UI.HEAD.main.line + UI.LINE
W.OVER = W.FIND_IN + W.FIND + W.FIND_UNDER   -- what stands over the rail's rows: the field and its air
W.WIDTH =W.EDGE + W.RAIL + W.PAD + W.PAGE + W.SCROLL + W.RIGHT
W.HEIGHT = W.HEADER + W.TOP + W.PAGE_H + W.FOOT
-- The least and the most the window flows between: wider by a look's frame past EDGE (PlaceEdge).
W.LESS = W.RAIL - W.SLIM + W.PAGE - W.NARROW   -- how much narrower than made it may be
W.LEAST, W.MOST_W = { W.WIDTH - W.LESS, W.HEIGHT - W.PAGE_H + W.SHORT }, { W.WIDTH - W.PAGE + W.MOST }

-- The rooms, a subject each, in the rail's order: the same whoever opened the window, set up or not.
--   says: what it is, for the search and Home's line; words: what else finds it
local ROOMS = {
	{ key = "home", label = "Home", glyph = "home", says = "How much is on. Turn each feature on or off.",
		words = "start overview summary features addons modules parts enable disable turn on off recommended everything" },
	{ key = "theme", label = "Theme", glyph = "star", ask = "Theme",
		lead = "Pick a ready-made theme, or change the parts you want. You'll see it on your screen right away.",
		says = "How everything looks.", words = "look color font style skin" },
	-- (ask, lead: words, or a function asked as the page is made. Keys and mouse and the gamepad each have a screen of
	-- their own, so with a gamepad about the page says which one it is, and that the other is kept.)
	{ key = "screen", label = "Screen", glyph = "window", tabbed = true,
		ask = function() return Shy.PadScreen and Shy.PadScreen.Known() and "Your keys and mouse screen" or "Your screen" end,
		lead = function()
			if Shy.PadScreen and Shy.PadScreen.Known() then
				return "Pick a layout and see it at once. One press takes you back. Your gamepad screen is kept apart."
			end
			return "Pick a layout. You'll see it on your screen right away, and one press takes you back."
		end,
		says = "How big things are, and where they stand.", words = "console layout size scale move position bars",
		-- (pad: the page it shows instead while the game is in gamepad mode: what Shy.HubPad gave for it, else `lines`
		-- alone. Its sub on the rail is `sub` then.)
		pad = { ask = "Your gamepad screen", sub = "Gamepad",
			lead = "Pick where your frames stand. Yours takes you back. Your keys and mouse screen is kept apart.",
			lines = { "Layouts and sizes are for keys and mouse. They're kept as you left them.",
				"They come back once your gamepad is unplugged." } } },
	{ key = "play", label = "Play", glyph = "book", ask = "How you play",
		lead = "Pick how you take and hand in quests, and how much of the UI you see while you play.",
		says = "Your build, your quests, and how much UI you see.", words = "talents build quests immersion" },
	-- (owned: another file fills it, an addon by its suffix. Without that addon, or with it turned off, the rail leaves
	-- it out. idle: unless the room has a page of its own while that addon is off: what it does in two lines, what it
	-- changes in red, and the switch that turns it on as its row on Home does. Its sub on the rail is `sub` then.)
	{ key = "keys", label = "Keys", glyph = "action", owned = "Keys", ask = "Keys",
		lead = "Your class's abilities on your keys. Change any of them here. Nothing changes until you save.",
		says = "Your abilities on your keys.", words = "keybinds hotkeys bindings",
		idle = { lead = "Key layout is off. Turn it on to set up your keys here.", sub = "Off", button = "Turn on %s",
			lines = { "Every ability gets its own key, laid out once for every level.",
				"You see every change before it happens. One press puts yours back." },
			warn = "This changes your key binds, macros and action bars." } },
	{ key = "game", label = "Game", glyph = "log", ask = "Game settings",
		lead = "Tick one and it changes right away. Untick it and you get back what you had. They're all in the game's own options too.",
		says = "The game's own settings worth having.", words = "game options interface" },
	{ key = "settings", label = "Settings", glyph = "options", owned = true, says = "Every setting, by addon.", words = "options config" },
	{ key = "profiles", label = "Profile", glyph = "group", ask = "Profiles",
		lead = "A profile saves all your addon settings and your layout. Characters on the same profile share them.",
		says = "Which settings this character uses.", words = "profile character copy" },
	{ key = "tools", label = "Tools", glyph = "use", ask = "Tools",
		lead = "Help for when something goes wrong, and every command.",
		says = "Help when something's wrong, and every command.", words = "help errors commands broken" },
}
local ROOM = {}
for _, room in ipairs(ROOMS) do ROOM[room.key] = room end
-- What setting your keys up changes, said in red wherever it is offered (the addon's own pages say it too).
Hub.KEYS_WARN = ROOM.keys.idle.warn
-- A room with a page of its own while its addon is off (`idle`), and that addon is off: the addon's folder.
local function Idle(room)
	if not (room and room.idle) or Shy.addons[room.owned] then return nil end
	return B.STEM .. room.owned
end
-- The word under such a room on the rail while its addon is off (nil: it isn't), for a guest's rail too.
function Hub.IdleWord(key)
	local room = ROOM[key]
	return Idle(room) and room.idle.sub or nil
end
-- (Other words for a room, as they get typed after /shy.)
local ALIAS = { profile = "profiles", options = "settings", help = "tools", features = "home", parts = "home", setup = "home" }

-- at: the room on show, by its key; pages: each room's page, by the same. kept: each room's pages
-- by what it was made for (Mold: its width, and whether its addon was off). A page built is never let go: the game
-- keeps every frame, and its sections keep what they registered.
local win = { open = false, at = "home", pages = {}, kept = {}, parts = {}, pageH = W.PAGE_H, pageW = W.PAGE }
-- A room with a page of its own in gamepad mode (`pad`), and the game is in it now.
local function Padded(room)
	return room ~= nil and room.pad ~= nil and Shy.PadScreen ~= nil and Shy.PadScreen.On()
end
-- What a room's page is made for: the window's width, and whether it is the page of an addon that is off or the
-- gamepad's. (win.pageW is a number: those pages' molds are strings, so they are never taken for each other.)
local function Mold(key)
	if Idle(ROOM[key]) then return win.pageW .. " idle" end
	if Padded(ROOM[key]) then return win.pageW .. " pad" end
	return win.pageW
end
-- Lent, and the guest's own page is the one on show. (ours: a room of ours stands over the guest's foot instead.)
local function Theirs() return win.guest ~= nil and not win.ours end

-- How far in from the body's left the rail stands: past the look's frame and its work there (UI.BodyFlush), and
-- never nearer than EDGE. Everything laid from the rail's side follows it.
local function Edge()
	return max(W.EDGE, win.box and (UI.BodyFlush(win.box)) or 0)
end
-- How far in from the body's right the look's frame and its work reach (the bar stands RIGHT past that).
local function EdgeRight()
	if not win.box then return 0 end
	local _, right = UI.BodyFlush(win.box)
	return right
end
-- How wide the rail stands: slim in a window too narrow for it and a page of W.PAGE.
local function RailW() return win.slim and W.SLIM or W.RAIL end
-- (parts: the part on show in each paged room, by its key: kept through the room built again for another width)

-- A hover on a control: hooked on enter rather than UI.Help, which needs Shy.Hover as it is called.
local function Help(frame, title, text)
	frame:HookScript("OnEnter", function(self) UI.Tip(self, title, text) end)
	frame:HookScript("OnLeave", function(self) UI.TipHide(self) end)
end
-- warmers: work for the room in sight, first in line. aheads: work for rooms not in sight, { fn, room }, done one at
-- a time once the window has rested (W.REST).
local sections, briefs, warmers, aheads = {}, {}, {}, {}
local commands, listed = {}, {}
local Build = {}
-- (A room with an idle page says so on the rail before its addon ever loads: its words are asked from the start.)
for _, room in ipairs(ROOMS) do
	if room.idle then briefs[room.key] = {} end
end

-- A room's page in gamepad mode (ROOMS' `pad`), built by whoever has something to pick there:
-- build(page, top) -> frame, refresh. frame: `page.width` wide, as tall as what it holds. refresh(): read again
-- as the room shows. Without one the room says in two lines why there is nothing to pick.
local pads = {}
function Shy.HubPad(room, build)
	pads[room] = build
end

function Shy.HubSection(room, build, order, tab)
	sections[room] = sections[room] or {}
	local list = sections[room]
	list[#list + 1] = { build = build, order = order or 50, at = #list + 1, tab = tab }
end

-- (stale: rooms whose words are asked at the next look; untold: rooms with words no owner keeps up)
local stale, untold = {}, {}
function Shy.HubBrief(room, fn, told)
	briefs[room] = briefs[room] or {}
	table.insert(briefs[room], fn)
	if not told then untold[room] = true end
	stale[room] = true
end

-- Work a room would do as it is first made, done ahead in the window's spare frames instead: fn(deadline) works
-- until debugprofilestop() passes the deadline and returns true once it is all done (it is then let go).
-- first: what the room in sight still lacks, done before anything else. Without: work ahead, which waits until the
-- room in sight is whole and the window has rested. room: the room it is for; asked for while a room is made, that
-- room (win.making). Work ahead for a room runs only while that room is in sight or its row is under the mouse.
function Shy.HubWarm(fn, first, room)
	if first then
		table.insert(warmers, 1, fn)
	else
		aheads[#aheads + 1] = { fn = fn, room = room or win.making }
	end
	if Hub.IsOpen and Hub.IsOpen() and win.driver then win.driver:Wake() end
end

-- The work ahead to do next: the room under the mouse (or the pad) on the rail first, then the room in sight's,
-- then work for no room. nil: nothing anyone points at.
local function Wanted()
	local rail = win.box and win.box.rail
	local over = rail and rail.over
	local sight, free
	for i = 1, #aheads do
		local job = aheads[i]
		local room = job.room
		if room == nil then
			free = free or job
		elseif room == over then
			return job
		elseif room == win.at then
			sight = sight or job
		end
	end
	return sight or free
end

-- A section's build, or its first reading, in a coroutine of its own: an error is told and the rest of the room
-- stands, as a pcall would, and the build may stop between its rows (Shy.HubTurn) while the room is made in turns.
-- (A pcall can't be yielded across: this is how a section is cut.)
-- name: its clock, a lap for each turn's share.
local turning   -- the build running now
local function Built(name, fn, ...)
	local co, was = coroutine.create(fn), turning
	turning = co
	local from = debugprofilestop()
	local ok, a, b = coroutine.resume(co, ...)
	while ok and coroutine.status(co) == "suspended" do
		-- (Stopped at a turn's end: only ever inside a job's turn (win.due), so the job stops there too.)
		Shy.Clock(name):Lap(debugprofilestop() - from)
		turning = was
		coroutine.yield()
		turning = co
		from = debugprofilestop()
		ok, a, b = coroutine.resume(co)
	end
	Shy.Clock(name):Lap(debugprofilestop() - from)
	turning = was
	if not ok then geterrorhandler()(a) end
	return ok, a, b
end

-- A section's build, between two rows: the turn ends here once its time is spent, and the rest is built in the
-- next. Call it from the build's own loop only, never from a handler or a function run under a pcall: the game
-- can't stop there. Anywhere else it does nothing.
function Shy.HubTurn()
	if turning and win.due and debugprofilestop() > win.due and coroutine.running() == turning then coroutine.yield() end
end

function Shy.Command(word, help, fn, addon, bare)
	-- (Told again by the one that told it, the new one stands: an addon loaded again is the same addon.
	-- Another's word is an error.)
	local was = commands[word]
	local whose = addon and addon.name or false
	if was and was.whose ~= whose then error("Shy.Command: /shy " .. word .. " is taken", 2) end
	commands[word] = { fn = fn, addon = addon, whose = whose, bare = bare }
	if not help then return end
	for _, command in ipairs(listed) do
		if command.word == word then
			command.help = help
			return
		end
	end
	listed[#listed + 1] = { word = word, help = help, addon = addon }
end

-- The commands with a line of help, as they were told: { word, help, addon }.
function Hub.Commands() return listed end

-- (The addon's name alone takes no words after it: words that are none of its commands are looked for in the
-- settings, as after any name.)
function Addon:Command(word, help, fn)
	local name = self.suffix:lower()
	if word == "" then
		Shy.Command(name, help, fn, self, true)
	else
		Shy.Command(name .. " " .. word, help, fn, self)
	end
end

-- Settings: what each addon told, kept here so telling works before Settings.lua has loaded.
--   told[suffix] = { addon, entries, apply, reset }; order: as they were told; doors: a room's own controls,
--   to find and go to; stamp: goes up with every telling
local Settings = { told = {}, order = {}, doors = {}, stamp = 0 }
Shy.Settings = Settings
function Settings.Refresh() end

function Addon:Settings(list)
	local told = Settings.told[self.suffix]
	if not told then
		told = { addon = self, entries = {} }
		Settings.told[self.suffix] = told
		Settings.order[#Settings.order + 1] = told
	end
	for _, entry in ipairs(list) do told.entries[#told.entries + 1] = entry end
	told.apply, told.reset = list.apply or told.apply, list.reset or told.reset
	Settings.stamp = Settings.stamp + 1
	Shy.HubBriefStale("settings")   -- (how many there are)
end

-- The entry every addon with a piece on screen ends its list with: a button to Edit Mode, opened on that
-- addon's piece (the one picked and lit: HUD.OpenFor).
--   Shy.Settings.Layout(desc, piece)   desc: what is moved there, in a sentence; piece: the id of the one to
--                                      open on, where the addon has several (its first on the screen, unless told).
--                                      Its id is "position", for Shy.Settings.Entry
function Settings.Layout(desc, piece)
	local addon = Shy.AddonOf(2)   -- whose options file asked
	return { id = "position", label = "Position", button = "Edit Mode", words = "move place drag unlock size where",
		desc = desc or "Move and size it on your screen.", run = function()
			Hub.Close()
			Shy.HUD.OpenFor(addon, piece)
		end,
		-- (An addon whose every piece is a window you drag by its header has nothing to place there.)
		shown = function() return Shy.HUD.Arranges(addon) end }
end

-- A control that lives in one of the window's own rooms: found in the settings, a click goes to its room.
--   Shy.Settings.Door(room, label, desc, words, head)   head: the section of the room it stands in
function Settings.Door(room, label, desc, words, head)
	Settings.doors[#Settings.doors + 1] = { room = room, label = label, desc = desc, words = words, head = head }
	Settings.stamp = Settings.stamp + 1
end

function Hub.Caption(parent, width, text)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 14)
	local words = UI.Text(f, text:upper(), UI.TYPE.note, true, C.dim)
	UI.HeadInk(words, "header", C.dim)   -- (a look may give a section's header its own ink)
	words:SetPoint("LEFT")
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", words, "RIGHT", 10, 0)
	rule:SetPoint("RIGHT")
	f.words, f.rule = words, rule
	return f
end

-- A section's head: a caption with its rule, its line on the rail (label: other words there than its own). In a
-- paged room (ROOMS' `paged`) each section is a page of its own: its head is the page's heading, its words
-- over `sentence`, as setup's pages have them.
function Shy.HubHead(page, top, text, sentence, label)
	local f
	if page.bare then
		-- (Alone under its tab: the tab says it. Only a place to stand under.)
		f = CreateFrame("Frame", nil, page)
		f:SetSize(page.width, 1)
		f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 10)
	elseif page.paged then
		f = UI.Lead(page, page.width)
		f:Set(text, sentence or "")
		f:SetHeight(UI.LeadTall(page.width) - 12)
		f:SetPoint("TOPLEFT", page.origin, "BOTTOMLEFT", 0, 0)
	else
		f = Hub.Caption(page, page.width, text)
		f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, top == page.origin and -6 or -26)
	end
	page.heads = page.heads or {}
	page.heads[#page.heads + 1] = { key = "head" .. (#page.heads + 1), label = label or text, frame = f }
	return f
end

-- A section's head that folds what is under it: the core's fold (UI.FoldHead) as Home's groups and the galleries'
-- captions wear it, its line on the rail as any head's.
-- Picked there, it opens. Open or folded stays as you left it while the game runs, the room made again included.
--   local head, holder = Shy.HubFold(page, top, text, opts)
--     holder: what the section returns, to stand under: as tall as what it holds while open, next to nothing folded
--     head:Hold(frame): what folds, made in the holder (placed at its top). Its height followed as the room is
--       measured (Shy.Hub.Grew): shown while open, hidden while folded
--     opts.open: how it stands the first time (folded unless true). head.open: how it stands now
--     opts.onFold(open): told after it was clicked open or shut, and the head laid (the gist to say again)
--     opts.label: other words on the rail
-- A part alone on show (a paged room, a tab with one section) has no head: its tab names it, and it stays open.
-- Sections with another frame anchored under them end at their own foot, so Measure/Lowest/StandsChild can skip
-- descending into their child trees.
local holds = setmetatable({}, { __mode = "k" })
function Shy.HubSized(frame)
	if frame then holds[frame] = true end
end

local folded = {}   -- "room/text" -> true open, false folded
-- Each fold's holder as tall as what it holds while open, next to nothing while folded.
local function Holds(page)
	local K = UI.FOLD_HEAD
	for _, head in ipairs(page.folds or {}) do
		local held, holder = head.held, head.holder
		if held then
			if held:IsShown() ~= head.open then held:SetShown(head.open) end
			local tall = head.open and K.under + held:GetHeight() + K.after or 1
			if math.abs(holder:GetHeight() - tall) >= 0.5 then holder:SetHeight(tall) end
			-- (The spine runs down beside what it holds, to its foot.)
			head:Spine(head.open and K.under + held:GetHeight() or 0)
		end
	end
end
function Shy.HubFold(page, top, text, opts)
	opts = opts or {}
	local K = UI.FOLD_HEAD
	-- (In a tabbed room each tab is a pane of the room's page: the folds are the room's, measured with it.)
	local home = type(page.room) == "table" and page.room or page
	local key = tostring(home.room or "") .. "/" .. text
	if folded[key] == nil then folded[key] = opts.open == true end
	local f
	local holder = CreateFrame("Frame", nil, page)
	holder:SetSize(page.width, 1)
	-- (What it holds asks it what a pane is asked: how wide, and the room's page.)
	holder.shyFold, holder.width, holder.room = true, page.width, home
	local function Turn(open)
		folded[key] = open
		f:Lay(open)
		if opts.onFold then opts.onFold(open) end
		Holds(home)
		-- (What opens comes in gently, so you see it came from the head.)
		if open and f.held then UI.FadeIn(f.held, K.fade) end
		Hub.Grew()
	end
	if page.paged or page.bare then
		-- A part alone on show: its tab or its page already names it, so it has no head and never folds.
		f = CreateFrame("Frame", nil, page)
		f:SetSize(page.width, 1)
		f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, top == page.origin and 0 or -24)
		-- (Nothing to say: a mark asked for is made once and never shown.)
		local mark
		f.open = true
		local function Not() end
		f.Lay, f.Light, f.Spine, f.SetTool, f.SetTitle = Not, Not, Not, function(_, tool) tool:Hide() end, Not
		function f.Mark()
			mark = mark or f:CreateTexture()
			mark:Hide()
			return mark
		end
		holder:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, 0)
	else
		-- The caret hangs in the room's margin, so the head's name lines up with what is under it. Under one
		-- folded, the next head stands right below, as Home's groups do; under anything else, a section's air.
		local hang = UI.FoldHang()
		f = UI.FoldHead(page, page.width + hang, text, function(self) Turn(not self.open) end)
		f.open = folded[key]
		f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", -hang, top == page.origin and -2 or (top.shyFold and 0 or -18))
		page.heads = page.heads or {}
		page.heads[#page.heads + 1] = { key = "head" .. (#page.heads + 1), label = opts.label or text, frame = f,
			unfold = function() if not f.open then Turn(true) end end }
		holder:SetPoint("TOPLEFT", f, "BOTTOMLEFT", hang, 0)
	end
	f.holder = holder
	function f:Hold(frame)
		self.held = frame
		frame:SetParent(holder)
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", 0, -K.under)
		Holds(home)
	end
	home.folds = home.folds or {}
	home.folds[#home.folds + 1] = f
	holds[holder] = true
	return f, holder
end

function Shy.HubPlace(page, frame, top)
	frame:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, top == page.origin and -6 or -24)
end

-- A bar that stays at the window's foot while a room has something waiting there (keys picked and not saved).
-- It stands under the room rather than in it, so it is in the same place however far the room is scrolled, and
-- the room is given that much less height while it shows. Call Shy.HubFoot(page, nil) to take it away again.
--   frame:SetHeight() before this: the height it is given back is the one the room loses
function Shy.HubFoot(page, frame)
	-- (placed again when the window is made wider or narrower: the room is laid out at another width then,
	-- and the bar stands across that width, not the window's)
	local stands = frame and win.pageW .. (win.slim and " slim" or "") or nil
	if page.stick == frame and page.stickW == stands then return end
	if page.stick and page.stick ~= frame then
		page.stick:ClearAllPoints()
		page.stick:Hide()
	end
	page.stick, page.stickW = frame, stands
	if frame then
		frame:SetParent(win.box)
		frame:ClearAllPoints()
		-- The bar is a surface, so it spans the whole of the room's side of the window -- from the rule beside
		-- the rail to the far edge, the room's own width. What it holds stands in from that by the room's
		-- margins (frame:Inset), so its words and its buttons line up with the rows it covers.
		-- (Inside the look's frame on the right and at the foot: UI.BodyFlush. The third inset is how far its fill
		-- carries on under it, down to that frame.)
		local _, right, bottom = UI.BodyFlush(win.box)
		frame:SetPoint("BOTTOMLEFT", win.body, "BOTTOMLEFT", Edge() + RailW(), W.FOOT)
		frame:SetPoint("BOTTOMRIGHT", win.body, "BOTTOMRIGHT", -right, W.FOOT)
		if frame.Inset then frame:Inset(W.PAD, W.RIGHT + W.SCROLL, max(0, W.FOOT - bottom)) end
		frame:SetFrameLevel(win.box:GetFrameLevel() + 20)   -- (over the room it covers the foot of)
		frame:Show()
	end
	if Hub.IsOpen() then Hub.Refit() end
end

-- A question the room waits on, on a bar at the window's foot (Shy.HubFoot): what is on, what closing the window
-- does, the answer that keeps it (lit, at the right end) and the one that takes it back.
--   Shy.HubAsk(page, ask)   ask: { words, sub, yes, no, onYes, onNo, hold, noOff }; nil: answered, the bar goes
--   hold    until it is answered the other rooms and the search are out of reach: a click there lights the answer.
--           Closing the window is always yours.
--   noOff   the other answer can't be given now (a fight), and why
--   reload  function() -> true: the answer that keeps is a reload too, in the same press (Shy.HUD.ReloadKey). The
--           window comes back where it stood after the reload. onYes returning false stops the reload.
--   rest    nothing is asked: the bar says how the room stands. yes and no are there only where they are told.
--   color   the words' color (the heading's);  yesOff: yes is dimmed, its place kept for the question to come
--   lead    a frame of the room's own before the words, sized by the room (a small picture). Left out on a page
--           under asking.LEAD wide
--   Shy.Hub.Asking() -> the bar while it asks (its words, sub, yes, no), else nil (at rest too)
-- A room whose bar always stands, so nothing over it moves as a question comes and goes:
--   Shy.HubBar(room, fn)    fn() -> ask (one at rest while nothing is asked), or nil for no bar now. Read as the
--                           room shows, before it is laid out
--   Shy.HubBarAgain(room)   read again: what it says changed
local asking = { TALL = 50, YES = 128, NO = 108, GAP = 8, SHADE = 14, LINES = 9, NUDGE = 0.22, WASH = 0.6, OVER = 30,
	AIR = 28, TIGHT = { under = 600, YES = 92, NO = 84 }, LEAD = 720, told = {} }
-- (AIR: a button's room round its words. TIGHT: on a page under that wide, the buttons' least. told: room -> its fn.)

local function Held()
	return asking.ask ~= nil and asking.ask.hold == true and asking.bar:IsShown() and asking.page:IsVisible() and win.open == true
end

-- (The answer lit a moment, as under the mouse: this is what the window waits on.)
local function Nudge()
	local bar = asking.bar
	if asking.nudged or not (bar and bar:IsShown()) then return end
	asking.nudged = true
	bar.yes:SetMouse(true, false)
	C_Timer.After(asking.NUDGE, function()
		asking.nudged = nil
		bar.yes:SetMouse(false, false)
	end)
end

-- The rail and the search under a wash that takes their clicks, while the room holds you.
local function Veil()
	local veil = asking.veil
	if not Held() then
		if veil then veil:Hide() end
		return
	end
	if not veil then
		veil = CreateFrame("Frame", nil, win.box)
		veil:EnableMouse(true)
		veil:EnableMouseWheel(true)
		veil:SetScript("OnMouseWheel", function() end)
		veil:SetScript("OnMouseDown", Nudge)
		veil.wash = veil:CreateTexture(nil, "BACKGROUND")
		veil.wash:SetAllPoints()
		Theme.Paint(veil.wash, C.bg, asking.WASH)
		asking.veil = veil
	end
	veil:ClearAllPoints()
	veil:SetPoint("TOPLEFT", win.body, "TOPLEFT", 0, -W.HEADER)
	veil:SetPoint("BOTTOMRIGHT", win.body, "BOTTOMLEFT", Edge() + RailW(), 0)
	veil:SetFrameLevel(win.box:GetFrameLevel() + asking.OVER)
	win.box.find.edit:ClearFocus()
	veil:Show()
end

local function AskBar()
	local bar = CreateFrame("Frame", nil, win.box)
	bar:SetHeight(asking.TALL)
	-- A surface of its own over the room's foot: one opaque ground under the foot's band, a shade over the room where it
	-- carries on under it.
	bar.base = bar:CreateTexture(nil, "BACKGROUND", nil, -1)
	bar.base:SetAllPoints()
	Theme.Paint(bar.base, C.bg, 1)
	UI.FootBand(bar)
	bar.shade = bar:CreateTexture(nil, "BACKGROUND")
	bar.shade:SetHeight(asking.SHADE)
	bar.shade:SetPoint("BOTTOMLEFT", bar, "TOPLEFT")
	bar.shade:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT")
	Shy.Gradient(bar.shade, "VERTICAL", 0, 0, 0, 0, 0, 0, 0, UI.FOOT_SHADE)
	bar.words = UI.Text(bar, "", UI.TYPE.label, true, C.head)
	bar.sub = UI.Text(bar, "", UI.TYPE.note, false, C.dim)
	for _, line in ipairs({ bar.words, bar.sub }) do
		line:SetJustifyH("LEFT")
		line:SetWordWrap(false)
	end
	bar.yes = UI.Button(bar, "", asking.YES, function()
		local ask = asking.ask
		if ask and ask.onYes then ask.onYes() end
	end)
	bar.yes:SetPrimary(true)
	-- (While ask.reload says so, the same answer reloads in the one press: the screen's key laid over it.)
	Shy.HUD.ReloadKey(bar.yes, function()
		local ask = asking.ask
		return ask ~= nil and ask.reload ~= nil and ask.reload() == true
	end, function()
		local ask = asking.ask
		if not ask then return false end
		if ask.onYes and ask.onYes() == false then return false end
		Hub.BackAfterReload()
	end)
	bar.no = UI.Button(bar, "", asking.NO, function()
		local ask = asking.ask
		if ask and ask.onNo then ask.onNo() end
	end)
	bar.no:SetPoint("RIGHT", bar.yes, "LEFT", -asking.GAP, 0)
	-- (What it holds stands in by the room's margins; its fill carries on under it to the window's frame: Shy.HubFoot.)
	function bar:Inset(left, right, under)
		self.left, self.right = left, right
		self.base:SetPoint("BOTTOMRIGHT", 0, -under)
		self.floor:SetPoint("BOTTOMRIGHT", 0, -under)
		self:Seat()
	end
	-- The buttons it has at its right end, each as wide as its words need, and its two lines up to them.
	function bar:Seat()
		local tight = win.pageW < asking.TIGHT.under and asking.TIGHT or asking
		self.yes:SetWidth(max(tight.YES, math.ceil(self.yes.text:GetUnboundedStringWidth() or 0) + asking.AIR))
		self.no:SetWidth(max(tight.NO, math.ceil(self.no.text:GetUnboundedStringWidth() or 0) + asking.AIR))
		self.yes:ClearAllPoints()
		self.yes:SetPoint("RIGHT", -self.right, 0)
		local first = self.no:IsShown() and self.no or self.yes:IsShown() and self.yes or nil
		-- (The room's lead stands first, and the words start after it.)
		local lead, left = self.lead, self.left
		if lead then
			lead:SetShown(win.pageW >= asking.LEAD)
			lead:ClearAllPoints()
			lead:SetPoint("LEFT", self, "LEFT", left, 0)
			if lead:IsShown() then left = left + lead:GetWidth() + 2 * asking.GAP end
		end
		self.words:ClearAllPoints()
		self.words:SetPoint("LEFT", left, asking.LINES)
		self.sub:ClearAllPoints()
		self.sub:SetPoint("LEFT", left, -asking.LINES)
		if first then
			self.words:SetPoint("RIGHT", first, "LEFT", -2 * asking.GAP, asking.LINES)
			self.sub:SetPoint("RIGHT", first, "LEFT", -2 * asking.GAP, -asking.LINES)
		else
			self.words:SetPoint("RIGHT", -self.right, asking.LINES)
			self.sub:SetPoint("RIGHT", -self.right, -asking.LINES)
		end
	end
	bar:Inset(0, 0, 0)
	bar:Hide()
	return bar
end

function Shy.HubAsk(page, ask)
	if not ask then
		if asking.page ~= page then return end
		asking.ask, asking.page = nil, nil
		Shy.HubFoot(page, nil)
		Veil()
		return
	end
	if not win.box then return end
	asking.bar = asking.bar or AskBar()
	local bar = asking.bar
	-- (The room built again for another width is another page: the bar goes with the one in sight.)
	if asking.page and asking.page ~= page then Shy.HubFoot(asking.page, nil) end
	asking.ask, asking.page = ask, page
	bar.words:SetText(ask.words)
	bar.sub:SetText(ask.sub or "")
	bar.yes:SetShown(ask.yes ~= nil)
	bar.no:SetShown(ask.no ~= nil)
	if ask.yes then bar.yes:SetLabel(ask.yes) end
	if ask.no then bar.no:SetLabel(ask.no) end
	bar.no:SetUsable(not ask.noOff, ask.noOff or nil)
	bar.yes:SetUsable(not ask.yesOff)
	UI.Ink(bar.words, ask.color or C.head)
	if bar.lead and bar.lead ~= ask.lead then bar.lead:Hide() end
	bar.lead = ask.lead
	if ask.lead then ask.lead:SetParent(bar) end
	bar:Seat()
	if not page.askHeld then
		page.askHeld = true
		page:HookScript("OnHide", function() C_Timer.After(0, Veil) end)
	end
	Shy.HubFoot(page, bar)
	Veil()
end

function Hub.Asking()
	local bar = asking.bar
	return asking.ask ~= nil and not asking.ask.rest and bar ~= nil and bar:IsShown() and bar or nil
end

-- The bar of the room in sight, as its owner tells it (Shy.HubBar). None: a room without one, its page while its
-- addon is off or on a gamepad, the window lent to a guest (its own foot stands there), or the window closed.
function asking.Tell()
	local key = win.at
	local page = win.open and not win.guest and win.pages[key] or nil
	local fn = page and not Idle(ROOM[key]) and not Padded(ROOM[key]) and asking.told[key] or nil
	local ask = fn and fn() or nil
	if not ask then
		if asking.page and asking.own then Shy.HubAsk(asking.page, nil) end
		asking.own = nil
		return
	end
	asking.own = true   -- (told here, so let go of here: a question of a page's own is the page's)
	Shy.HubAsk(page, ask)
end
function Shy.HubBar(room, fn)
	asking.told[room] = fn
	Shy.HubBarAgain(room)
end
function Shy.HubBarAgain(room)
	if win.box and (win.at == room or asking.own) then asking.Tell() end
end

-- A page as tall as what it holds. Lowest() skips regions stretched to the page's own bottom edge (the page
-- would grow forever), nested scroll areas, and secret measurements (they can't be compared).
local function Seen(thing)
	local shown = thing:IsShown()
	return not issecretvalue(shown) and shown
end

-- (Every piece of the room is asked: nothing is made for it, the pieces taken as they are handed over.)
local Lowest
local function Lower(lowest, floor, bottom)
	if bottom and not issecretvalue(bottom) and math.abs(bottom - floor) > 1 and bottom < lowest then return bottom end
	return lowest
end
local function LowestRegion(lowest, floor, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if Seen(region) then lowest = Lower(lowest, floor, region:GetBottom()) end
	end
	return lowest
end
local function LowestChild(lowest, floor, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if Seen(child) and child:GetObjectType() ~= "ScrollFrame" then
			-- (One that clips what it holds ends at its own foot: nothing in it shows lower, and what it holds may be
			-- drawn at another scale, which no bottom of the room's can be compared with.)
			if holds[child] or child:DoesClipChildren() or (child:GetNumChildren() == 0 and child:GetNumRegions() == 0) then
				lowest = Lower(lowest, floor, child:GetBottom())
			else
				lowest = Lowest(child, lowest, floor)
			end
		end
	end
	return lowest
end
function Lowest(f, lowest, floor)
	return LowestChild(LowestRegion(lowest, floor, f:GetRegions()), floor, f:GetChildren())
end

-- The room an open page has: the window's. Lent: less the foot under it.
local function Room()
	if win.guest then return win.pageH + W.FOOT - W.UNDER - W.WALK end
	-- (a bar at the foot stands under the room, not in it: the room is that much shorter while it shows)
	local page = win.pages and win.pages[win.at]
	local stick = page and page.stick and page.stick:IsShown() and (page.stick:GetHeight() + W.STICK) or 0
	return win.pageH - stick
end

-- Where a room's pieces stand, two deep (its sections and what they hold), as one number: how far each is
-- below the room's top, added up. The measuring walks every piece of a room, thousands in one with drawings in
-- it (54 ms in the Screen room): it is done again only when this has changed, or when asked whatever it says.
local function StandsRegion(sum, top, ...)
	for i = 1, select("#", ...) do
		local region = select(i, ...)
		if Seen(region) then
			local bottom = region:GetBottom()
			if bottom and not issecretvalue(bottom) then sum = sum + (top - bottom) end
		end
	end
	return sum
end
local function StandsChild(sum, top, deep, ...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if Seen(child) then
			local bottom = child:GetBottom()
			if bottom and not issecretvalue(bottom) then sum = sum + (top - bottom) end
			if deep > 1 and child:GetObjectType() ~= "ScrollFrame"
				and not holds[child] and not child:DoesClipChildren() then
				sum = StandsChild(StandsRegion(sum, top, child:GetRegions()), top, deep - 1, child:GetChildren())
			end
		end
	end
	return sum
end

-- The heads that go on the rail: a section its owner put away (its head hidden) stays off it. A paged room hides
-- every part but the one on show, so all of its heads stand.
local function Heads(page)
	local heads = page.heads
	if not heads or page.paged then return heads end
	local shown
	for i, head in ipairs(heads) do
		local seen = not head.frame or Seen(head.frame)
		if not seen and not shown then
			shown = {}
			for j = 1, i - 1 do shown[j] = heads[j] end
		elseif seen and shown then
			shown[#shown + 1] = head
		end
	end
	return shown or heads
end

-- whole: fitted again whatever moved (a room just shown); "walk": every piece asked again too (it grew by itself).
-- Else only where its pieces have moved. A room shown again as it stood keeps what it held: the walk is what costs.
local function Measure(whole)
	local box, page = win.box, win.pages[win.at]
	if Theirs() or not page then return end
	Holds(page)
	-- One that scrolls by itself fills the room: the window's own scroll has nowhere to go.
	if page.scrollsItself then
		local room = Room()
		if math.abs(room - page:GetHeight()) > 0.5 then page:SetHeight(room) end
		if math.abs(room - box.content:GetHeight()) > 0.5 then box.content:SetHeight(room) end
		box.scroll:Update()
		return
	end
	local room = Room()
	local top, bottom = page:GetTop(), page:GetBottom()
	if not top or issecretvalue(top) or issecretvalue(bottom) then return end
	local stands = StandsChild(StandsRegion(0, top, page:GetRegions()), top, 2, page:GetChildren())
	local still = page.held ~= nil and page.stood ~= nil and math.abs(stands - page.stood) < 0.5
	if still and not whole then return end
	if not still or whole == "walk" then
		page.stood = stands
		page.held = top - Lowest(page, top, bottom) + 20
	end
	local held = page.held
	local tall = max(held, room)
	-- A room's sections stand on the rail, to go to, only where the room is taller than the window shows:
	-- with all of it in sight there is nowhere to go, and the lines under its row are only in the way.
	-- (Less the 20 of air under the last piece: that the room scrolls by its air alone hides nothing.)
	local heads = Heads(page)
	page.railHeads = heads
	local lined = heads ~= nil and #heads > 1 and (page.paged or held - 20 > room + 1)
	if page.lined ~= lined then
		page.lined = lined
		box.rail:SetKids(win.at, lined and heads or nil)
	end
	if math.abs(tall - page:GetHeight()) > 1 then page:SetHeight(tall) end
	if math.abs(tall - box.content:GetHeight()) > 0.5 then box.content:SetHeight(tall) end
	box.scroll:Update()
end

-- The room on show measured again in a moment, as after a press: W.SOON and W.SETTLED seconds on, each a timer
-- (win.Settle, made with the window). A later press moves both on, and the timers it left behind find nothing due.
local function Stir()
	if not win.Settle then return end
	local now = GetTime()
	win.soon, win.settled = now + W.SOON, now + W.SETTLED
	C_Timer.After(W.SOON, win.Settle)
	C_Timer.After(W.SETTLED, win.Settle)
end

-- What each room holds now, in a few words, for the rail: room -> words, and whether any changed since last asked.
-- (The table is the same one each time: read it before the next ask.)
local briefed, saying = {}, {}
-- A room's words asked: whether they changed.
local function Brief(key, list)
	local n = 0
	-- (Its addon off, or its gamepad page up: the room says so, whatever its own words would be.)
	local idle = Idle(ROOM[key]) and ROOM[key].idle.sub or Padded(ROOM[key]) and ROOM[key].pad.sub
	if idle then
		if briefed[key] == idle then return false end
		briefed[key] = idle
		return true
	end
	for i, fn in ipairs(list) do
		-- (Each on the clock.)
		local from = debugprofilestop()
		local ok, words = pcall(fn)
		list.clocks = list.clocks or {}
		list.clocks[i] = list.clocks[i] or Shy.Clock(("hub: the rail's words, %s %d"):format(key, i))
		list.clocks[i]:Lap(debugprofilestop() - from)
		if ok and words and words ~= "" then
			n = n + 1
			saying[n] = words
		end
	end
	local words = n == 1 and saying[1] or n > 1 and table.concat(saying, "  \194\183  ", 1, n) or nil
	for i = n, 1, -1 do saying[i] = nil end
	if briefed[key] == words then return false end
	briefed[key] = words
	return true
end
-- Only the stale rooms are asked: the others' words stand as they were.
local function Briefs()
	local changed = false
	for key, list in pairs(briefs) do
		if stale[key] then
			stale[key] = nil
			if Brief(key, list) then changed = true end
		end
	end
	return briefed, changed
end
-- Every room's words asked at the next look: the window opened, or given back by a guest.
local function AllStale()
	for key in pairs(briefs) do stale[key] = true end
end
-- The stale rooms' words asked, the rail written again where they changed. (Something changed: the room on show
-- is measured too, where its pieces moved.)
-- (measure: false where the one asking measures the room itself)
local Retell = Shy.Clocked("hub: the rail's words asked", function(measure)
	if not win.retelling then return end   -- (told already, in the frame it was asked for)
	win.retelling = nil
	if not (win.open and win.box) or Theirs() then return end
	local subs, changed = Briefs()
	if changed then win.box.rail:SetSubs(subs) end
	if measure ~= false then Measure() end
end)
function Shy.HubBriefStale(room)
	if room then
		stale[room] = true
	else
		for key in pairs(untold) do stale[key] = true end
	end
	if win.open and not win.retelling then
		win.retelling = true
		C_Timer.After(0, Retell)
	end
end

-- Each piece of a room's showing on the clock (the task manager): the time since `from` under `name`; the
-- time now, for the next piece. A click on the rail is all of them, and none had a clock.
local function Lap(name, from)
	local now = debugprofilestop()
	Shy.Clock(name):Lap(now - from)
	return now
end

-- A room of tabs (ROOMS' `tabbed`), as the theme's: its sections stand under tabs, by the tab each names
-- (Shy.HubSection's `tab`), in the order of their first section. Only the open tab's are on show, and a tab's are made
-- when it is first opened. What a section is handed as its page is its tab's own frame, so all it makes goes away
-- with the tab: `width`, `origin`, `room` (the room's page), `strip` (the tabs) and `above` (how far up their top
-- is, for what stands at their right end).
-- A tab with one section has no caption (the tab says it). A `Fit(height)` a section gives that frame is told the
-- room under the tabs: what it holds scrolls there and the tabs stay, and the window's own scroll stands still while
-- that tab is open (one bar). The tabs are the room's lines on the rail.
local RunRefreshes
local function Tabbed(page, room, list, top)
	local panes, by, labels = {}, {}, {}
	for _, section in ipairs(list) do
		local label = section.tab or room.label
		local pane = by[label]
		if not pane then
			pane = { label = label, key = "tab" .. (#panes + 1), at = #panes + 1, sections = {} }
			by[label], panes[#panes + 1], labels[#labels + 1] = pane, pane, label
		end
		pane.sections[#pane.sections + 1] = section
	end
	page.panes, page.heads, page.refresh = panes, {}, {}
	for i, pane in ipairs(panes) do page.heads[i] = { key = pane.key, label = pane.label } end
	local tabs
	local function Make(pane)
		local f = CreateFrame("Frame", nil, page)
		f:SetSize(page.width, 1)
		f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -(W.TABS + W.TABS_UNDER))
		f.width, f.room, f.strip, f.refresh, f.bare = page.width, page, tabs, {}, #pane.sections == 1
		f.above = W.TABS + W.TABS_UNDER
		f.origin = CreateFrame("Frame", nil, f)
		f.origin:SetSize(page.width, 1)
		f.origin:SetPoint("BOTTOMLEFT", f, "TOPLEFT")
		pane.frame = f
		local at = f.origin
		-- (One section failing must not take the tab with it: the rest stand, and the error is told.)
		for i, section in ipairs(pane.sections) do
			local ok, last, fresh = Built(("hub: %s, %s, section %d made"):format(room.key, pane.label, i), section.build, f, at)
			if ok then
				if last and last ~= at and type(last) == "table" and last.GetHeight and (last:GetHeight() or 0) > 1 then
					holds[last] = true
				end
				at = last or at
				if fresh then f.refresh[#f.refresh + 1] = fresh end
			end
		end
	end
	-- One tab on show (by its key; the one left open, else the first), the others put away.
	function page:Part(key)
		local open
		for _, pane in ipairs(panes) do
			if pane.key == (key or win.parts[room.key] or self.part) then open = pane end
		end
		open = open or panes[1]
		if not open then return end
		self.part = open.key
		win.parts[room.key] = open.key
		if not open.frame then Make(open) end
		for _, pane in ipairs(panes) do
			if pane.frame then pane.frame:SetShown(pane == open) end
		end
		self.open = open
		-- (A tab fitted to the room scrolls by itself: the window's own scroll stands still, so there is one bar.)
		self.scrollsItself = rawget(open.frame, "Fit") ~= nil or nil
		if tabs.selected ~= open.at then
			self.telling = true
			tabs:Select(open.at)
			self.telling = nil
		end
		if self.under and open.frame.Fit then open.frame:Fit(self.under) end
	end
	tabs = UI.Tabs(page, labels, function(i)
		if page.telling or not panes[i] then return end
		page:Part(panes[i].key)
		RunRefreshes(room.key, page, page.open.frame.refresh, nil, nil)
		-- (A click, with the room on show: its line on the rail, the room at its top, measured again.)
		if win.open and win.pages[win.at] == page then
			win.box.rail:SetKid(page.part)
			win.box.scroll:Rest(page.scrollsItself == true)
			local at = win.box.scroll:GetVerticalScroll()
			if issecretvalue(at) or at ~= 0 then win.box.scroll:SetVerticalScroll(0) end
			UI.FadeIn(page.open.frame, W.FADE)
			Hub.Grew()
		end
	end, page.width, W.TABS_TEXT)
	tabs:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
	page.tabs = tabs
	-- The room under the lead, as the window gives it: the open tab's fit takes what is under the tabs.
	function page:Fit(height)
		self.under = height - W.TABS - W.TABS_UNDER
		if self.open and self.open.frame.Fit then self.open.frame:Fit(self.under) end
	end
	-- (Read again as the room shows, and as a tab is picked on the rail: the open tab's alone.)
	page.refresh[1] = function()
		for _, fresh in ipairs(page.open and page.open.frame.refresh or {}) do fresh() end
	end
	page.read[1] = ("hub: %s, the open tab read again"):format(room.key)
	page:Part()
end

-- In a job's turns: no section built or read once the turn's share is spent. Ahead, one only as a frame's turn
-- begins (win.turn, win.turnFrom), and not a second: one that doesn't cut itself (Shy.HubTurn) is a frame's worth
-- on its own. (A room on show fills what it can now.)
local function Due(job)
	local now = debugprofilestop()
	if win.due and (now > win.due or job.ahead and (job.began == win.turn or now - (win.turnFrom or now) > W.START)) then
		coroutine.yield()
	end
	job.began = win.turn
end
-- A frame's turn of work begins.
local function Turn()
	win.turn, win.turnFrom = (win.turn or 0) + 1, debugprofilestop()
end

-- The page of a room whose addon is off (ROOMS' `idle`): the addon's mark at the left, what it does in two lines
-- beside it, what it changes in red, and the button that turns it on. The button is the part's row on Home: in a walk
-- it goes through the walk's plan, so Finish keeps it and closing puts it back.
-- (MARK: the mark's size, GAP: from the mark to the words, LINES: between two lines, WARN: over the red line, BUTTON:
-- over the button, its height, and the room its words keep each side.)
local IDLE = { MARK = 32, GAP = 14, LINES = 4, WARN = 10, BUTTON = 16, HIGH = 26, SIDE = 18 }
local function IdlePage(page, top, room)
	local idle, folder = room.idle, Idle(room)
	local f = CreateFrame("Frame", nil, page)
	f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -6)
	f.mark = f:CreateTexture(nil, "ARTWORK")
	f.mark:SetSize(IDLE.MARK, IDLE.MARK)
	f.mark:SetPoint("TOPLEFT")
	Theme.Icon(f.mark, "Interface\\AddOns\\" .. folder .. "\\Media\\" .. folder .. "Mark")
	local x, wide = IDLE.MARK + IDLE.GAP, page.width - IDLE.MARK - IDLE.GAP
	local last
	f.lines = {}
	for i, line in ipairs(idle.lines) do
		local text = UI.Text(f, line, UI.TYPE.body, false, C.text)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(true)
		text:SetWidth(wide)
		if last then text:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -IDLE.LINES) else text:SetPoint("TOPLEFT", x, 0) end
		f.lines[i], last = text, text
	end
	f.warn = UI.Text(f, idle.warn, UI.TYPE.label, true, C.bad)
	f.warn:SetJustifyH("LEFT")
	f.warn:SetWordWrap(true)
	f.warn:SetWidth(wide)
	f.warn:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -IDLE.WARN)
	local title = C_AddOns.GetAddOnMetadata(folder, "X-Shy-Feature") or room.label
	f.on = UI.Button(f, idle.button:format(title), nil, function()
		if Shy.Parts and Shy.Parts.Turn then Shy.Parts.Turn(folder, true) end
	end)
	f.on:SetPrimary(true)
	f.on:SetPoint("TOPLEFT", f.warn, "BOTTOMLEFT", 0, -IDLE.BUTTON)
	f:SetSize(page.width, IDLE.MARK)
	-- (As tall as what it holds: from its top to the button's foot. The button as wide as its words in the font
	-- worn now, never cut.)
	local function Fit()
		f.on:SetSize(math.ceil(f.on.text:GetUnboundedStringWidth()) + 2 * IDLE.SIDE, IDLE.HIGH)
		local high = IDLE.HIGH + IDLE.BUTTON + IDLE.WARN + f.warn:GetStringHeight()
		for _, text in ipairs(f.lines) do high = high + text:GetStringHeight() end
		f:SetHeight(math.max(IDLE.MARK, high + IDLE.LINES * (#f.lines - 1)))
	end
	Fit()
	page.idle = f
	return f, Fit
end

-- A room's page in gamepad mode (its `pad`): what was given for it (Shy.HubPad), under the heading. Without that,
-- or should it fail, the room's glyph and why there's nothing to pick, no control on it, laid as the idle page is.
local function PadPage(page, top, room)
	if pads[room.key] then
		local ok, made, fresh = Built(("hub: %s, its gamepad page made"):format(room.key), pads[room.key], page, top)
		if ok and made then
			page.pad = made
			return made, fresh or function() end
		end
	end
	local f = CreateFrame("Frame", nil, page)
	f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -6)
	f.mark = f:CreateTexture(nil, "ARTWORK")
	UI.GlyphArt(f.mark, room.glyph)
	f.mark:SetSize(IDLE.MARK, IDLE.MARK)
	f.mark:SetPoint("TOPLEFT")
	UI.Tint(f.mark, C.dim)
	local x, wide = IDLE.MARK + IDLE.GAP, page.width - IDLE.MARK - IDLE.GAP
	local last
	f.lines = {}
	for i, line in ipairs(room.pad.lines) do
		local text = UI.Text(f, line, UI.TYPE.body, false, C.text)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(true)
		text:SetWidth(wide)
		if last then text:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -IDLE.LINES) else text:SetPoint("TOPLEFT", x, 0) end
		f.lines[i], last = text, text
	end
	f:SetSize(page.width, IDLE.MARK)
	local function Fit()
		local high = 0
		for _, text in ipairs(f.lines) do high = high + text:GetStringHeight() end
		f:SetHeight(math.max(IDLE.MARK, high + IDLE.LINES * (#f.lines - 1)))
	end
	Fit()
	page.pad = f
	return f, Fit
end

-- Is the window short (W.BRIEF)? What a page can do without gives its height to the rest.
function Hub.Short() return win.pageH < W.BRIEF end

-- A room's heading over its page (page.leadTall: what it takes). In a short window it goes: the rail names the room.
local function Heading(page)
	local tall = page.lead and not Hub.Short() and UI.LeadTall(page.width) or 0
	if page.leadTall == tall then return end
	page.leadTall = tall
	if page.lead then page.lead:SetShown(tall > 0) end
	page.origin:SetPoint("BOTTOMLEFT", page, "TOPLEFT", 0, -tall)
end

-- One of ours: its heading, then what the core builds for it and every section registered for it, top down.
-- Always made in a job's turns (Begin): job.page is the page from the first turn on.
local function OurPage(room, ahead, job)
	local page = CreateFrame("Frame", nil, win.box.content)
	job.page = page
	if ahead then page:Hide() end   -- (made ahead: out of sight until its turn to show)
	page:SetPoint("TOPLEFT", W.IN, 0)
	page:SetSize(win.pageW, win.pageH)
	local idle, padded = Idle(room) ~= nil, Padded(room)
	page.width, page.refresh, page.room = win.pageW, {}, room.key
	page.paged = not padded and (room.paged or room.tabbed) or nil
	page.mold = job.mold
	page.origin = CreateFrame("Frame", nil, page)
	page.origin:SetSize(win.pageW, 1)
	if room.ask then
		-- (Words, or a function asked now.)
		local function Words(of)
			if type(of) == "function" then return of() end
			return of
		end
		page.lead = UI.Lead(page, win.pageW)
		page.lead:SetPoint("TOPLEFT")
		-- (page.say: the heading read again as the room shows. Words given as a function may have changed.)
		function page.say()
			page.lead:Set(Words(padded and room.pad.ask or room.ask), Words(idle and room.idle.lead or padded and room.pad.lead or room.lead))
		end
		page.say()
	end
	Heading(page)
	-- (Each part of a room on the clock as it is made, and as it reads its settings again at every showing.)
	page.read = {}
	-- (Its addon off: that page alone. What the addon registered waits for it to be on.)
	if idle then
		local _, fit = IdlePage(page, page.origin, room)
		page.refresh[1], page.read[1] = fit, ("hub: %s, its page while off measured"):format(room.key)
		return page
	end
	-- (In gamepad mode a room with a `pad` page shows that alone. Its sections wait for keys and mouse.)
	if padded then
		local _, fit = PadPage(page, page.origin, room)
		page.refresh[1], page.read[1] = fit, ("hub: %s, its gamepad page measured"):format(room.key)
		return page
	end
	local top = page.origin
	if Build[room.key] then
		Due(job)
		local ok, last = Built(("hub: %s, the core's part made"):format(room.key), Build[room.key], page, top)
		if ok and last then top = last end
	end
	local list = sections[room.key] or {}
	table.sort(list, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.at < b.at
	end)
	if room.tabbed then
		Tabbed(page, room, list, top)
		return page
	end
	-- (One section failing must not take the room with it: the rest stand, and the error is told.)
	page.parts = room.paged and {} or nil
	for i, section in ipairs(list) do
		Due(job)
		local heads = page.heads and #page.heads or 0
		local ok, last, fresh = Built(("hub: %s, section %d made"):format(room.key, i), section.build, page,
			room.paged and page.origin or top)
		-- (paged: the section's head and what it built, to show it alone)
		if ok and page.parts and page.heads and #page.heads > heads then
			page.parts[#page.parts + 1] = { head = page.heads[#page.heads], frame = last }
		end
		if ok then
			if last and last ~= top and not page.parts and type(last) == "table" and last.GetHeight and (last:GetHeight() or 0) > 1 then
				holds[last] = true
			end
			top = last or top
			if fresh then
				page.refresh[#page.refresh + 1] = fresh
				page.read[#page.refresh] = ("hub: %s, section %d read again"):format(room.key, i)
			end
		end
	end
	-- One part on show (by its head's key; the first unless told), the others put away.
	function page:Part(key)
		self.part = key or win.parts[room.key] or self.part or (self.parts[1] and self.parts[1].head.key)
		win.parts[room.key] = self.part
		for _, part in ipairs(self.parts or {}) do
			local on = part.head.key == self.part
			part.head.frame:SetShown(on)
			if part.frame then part.frame:SetShown(on) end
		end
	end
	if page.parts then page:Part() end
	return page
end

-- A room is made in a job's turns: ahead, out of sight, once the window has rested (Shy.HubAhead), or as it is shown,
-- what the frame that shows it can't hold done first in the turns after. Whole, it is kept as the room for the
-- window's width, so it shows at once the next time.
local building, refreshing = {}, {}   -- room key -> { co, ... }
local Fit
local function Kept(key, job)
	local page = job.page
	page.whole = true
	win.kept[key] = win.kept[key] or {}
	win.kept[key][job.mold] = page
	if not win.pages[key] then win.pages[key] = page end
	if win.open and win.at == key and win.pages[key] == page and page:IsShown() then
		-- A section that yielded before building may have set scrollsItself or page.Fit after Show() ran.
		win.box.scroll:Rest(page.scrollsItself == true)
		page.lined = nil
		if win.retelling then Retell(false) end
		Fit(true)
		-- (The pad waited on the room's row as it was made: on into the room now.)
		if win.padRow and UI.PadAt() == win.padRow then UI.PadAim(win.box, win.PadStart) end
	else
		page:Hide()
	end
end
local function Begin(key, ahead)
	local job = { mold = Mold(key), ahead = ahead }
	job.co = coroutine.create(function()
		local page = OurPage(ROOM[key], ahead, job)
		-- (Made as it shows: read once the window has placed it, as a room is read on show.)
		while not (ahead or job.placed) do coroutine.yield() end
		-- Fit before the first refresh if OurPage yielded before the section defined page.Fit or scrollsItself.
		if not job.ahead and not page.fitted and win.open and win.at == key and win.pages[key] == page then
			win.box.scroll:Rest(page.scrollsItself == true)
			if rawget(page, "Fit") then
				page:Fit(Room() - page.leadTall)
				page.fitted = true
			end
		end
		-- (and each section's first reading, cut as a build is: as it shows, there is nothing new to read)
		for i, fresh in ipairs(page.refresh) do
			Due(job)
			Built(page.read[i] or "hub: a section read", fresh)
		end
		Kept(key, job)
	end)
	building[key] = job
	return job
end
-- The job's next turn, until `due` (nil: whole now). True once it has ended.
local function Finish(key, due)
	local job = building[key]
	win.due = due
	-- (Work ahead asked for while it is made is that room's: Shy.HubWarm.)
	local was = win.making
	win.making = key
	local ok, err = coroutine.resume(job.co)
	win.making = was
	win.due = nil
	if not ok then geterrorhandler()(err) end
	if not ok or coroutine.status(job.co) == "dead" then
		building[key] = nil
		return true
	end
	return false
end
-- Re-reading an already-built room's sections in turns (Show, Glide, Tabbed): completes synchronously when under
-- W.WARM, otherwise yields at Shy.HubTurn() checkpoints and finishes in subsequent HubWarm turns.
local function BeginRefresh(key, page, list, names)
	local job = { page = page }
	job.co = coroutine.create(function()
		for i, fresh in ipairs(list) do
			Due(job)
			Built(names and names[i] or "hub: a section read", fresh)
		end
		if job.deferred and win.open and win.at == key and win.pages[key] == page and page:IsShown() then
			Measure("walk")
		end
	end)
	refreshing[key] = job
	return job
end
local function FinishRefresh(key, due)
	local job = refreshing[key]
	if not job then return true end
	win.due = due
	local was = win.making
	win.making = key
	local ok, err = coroutine.resume(job.co)
	win.making = was
	win.due = nil
	if not ok then geterrorhandler()(err) end
	if not ok or coroutine.status(job.co) == "dead" then
		if refreshing[key] == job then refreshing[key] = nil end
		return true
	end
	return false
end
function RunRefreshes(key, page, list, names)
	if not (list and list[1]) then return end
	Turn()
	local rdue = debugprofilestop() + W.WARM
	local rjob = BeginRefresh(key, page, list, names)
	if not FinishRefresh(key, rdue) then
		rjob.deferred = true
		Shy.HubWarm(function(deadline)
			if refreshing[key] ~= rjob then return true end
			if not (win.open and win.at == key and win.pages[key] == page) then
				refreshing[key] = nil
				return true
			end
			return FinishRefresh(key, deadline)
		end, true)
	end
end

function Shy.HubAhead(key)
	if not ROOM[key] then return end
	Shy.HubWarm(function(deadline)
		if win.guest or not win.box then return false end
		local mold = Mold(key)
		local kept = win.kept[key] and win.kept[key][mold]
		if kept and not building[key] then return true end
		if not building[key] then Begin(key, true) end
		return Finish(key, deadline) and not building[key] and win.kept[key] ~= nil and win.kept[key][mold] ~= nil
	end, false, key)
end

-- The scroll area, `down` from the body's top and `room` tall: from the rule's side to the window's right edge,
-- whatever width the room on show is laid out at, so its bar stands at the edge. (Placed again only where it stands
-- otherwise: every room hangs from it, and all of them are laid out again by the game for a place it is given
-- anew, the same one too.)
local function Place(down, room)
	local scroll = win.box.scroll
	local left, right = Edge() + RailW() + W.PAD - W.IN, EdgeRight() + W.RIGHT
	if scroll.shyDown == down and scroll.shyRoom == room and scroll.shyLeft == left and scroll.shyRight == right then return end
	scroll.shyDown, scroll.shyRoom, scroll.shyLeft, scroll.shyRight = down, room, left, right
	scroll:ClearAllPoints()
	scroll:SetPoint("TOPLEFT", win.body, "TOPLEFT", left, down)
	scroll:SetPoint("TOPRIGHT", win.body, "TOPRIGHT", -right, down)
	scroll:SetHeight(room)
end

-- The room on show fitted to the window's height: its scroll area, its own fit (the theme's lists), how tall it
-- stands. `walk`: measured whole, as it shows and once a corner is let go. While a corner is dragged (every frame
-- the mouse moves) nothing is walked or read again: the room takes the height from what it held when last measured.
function Fit(walk)
	local box, page = win.box, win.pages[win.at]
	local room = Room()
	-- (a bar at the window's foot takes its height off the bottom, so the room ends above it rather than
	-- sliding down under it)
	Place(-(W.HEADER + W.TOP), room)
	Heading(page)
	if rawget(page, "Fit") then
		page:Fit(room - page.leadTall)
		page.fitted = true
	end
	if walk or page.scrollsItself then return Measure("walk") end
	if not page.held then return end
	local tall = max(page.held, room)
	if math.abs(tall - page:GetHeight()) > 1 then page:SetHeight(tall) end
	if math.abs(tall - box.content:GetHeight()) > 0.5 then box.content:SetHeight(tall) end
	box.scroll:Update()
end

-- The room fitted again: a bar come to the window's foot, or gone from it, changes how much room is left.
function Hub.Refit()
	if win.open and win.pages and win.pages[win.at] then Fit() end
end

-- The room on show grew or shrank by itself (a pick that opens more under it): measured again.
function Hub.Grew()
	local page = win.open and win.pages and not Theirs() and win.pages[win.at]
	if not page then return end
	page.lined = nil
	-- (A room grows from a press: the rail's words it made stale are told in the same frame.)
	if win.retelling then Retell(false) end
	Measure("walk")
end

local function Show()
	local box = win.box
	local lap = debugprofilestop()
	box.rail:Select(win.at, true)
	-- (Lent, what stands under each row is the guest's to say.)
	if not win.guest then box.rail:SetSubs(Briefs()) end
	lap = Lap("hub: the rail told", lap)
	local key = win.at
	local job = building[key]
	local mold = Mold(key)
	-- (Begun for another width, or with its addon on or off since: let go, and begun again for this one.)
	if job and job.mold ~= mold then
		if job.page then job.page:Hide() end
		building[key], job = nil, nil
	end
	local page = win.pages[key]
	-- (Laid out for another width, the window maximized or put back, or its addon turned on or off: the room as
	-- built for this when it last stood so, else built for it now.)
	if page and page.mold ~= mold then
		page:Hide()
		page = win.kept[key] and win.kept[key][mold]
		if page then
			page.lined = nil   -- (its heads go on the rail again as it is measured)
			win.pages[key] = page
		end
	end
	-- Made as it shows: what this frame's share holds now, the rest first in the turns after (below).
	refreshing[key] = nil
	local due
	if not page or job then
		Turn()
		due = debugprofilestop() + W.WARM
		job = job or Begin(key, false)
		job.ahead = false   -- (on show now: it fills what it can)
		Finish(key, due)
		page = job.page
		if not page then return end
		win.pages[key] = page
		lap = Lap("hub: a room made", lap)
	end
	if page.paged then page:Part(win.parts[win.at]) end
	-- A room that scrolls by itself: the window's own scroll stands still, so there is one bar, the room's.
	box.scroll:Rest(page.scrollsItself == true)
	for at, other in pairs(win.pages) do
		if other ~= page then other:Hide() end
	end
	-- (The room's bar first: the room is laid out once, over it.)
	asking.Tell()
	local room = Room()
	Place(-(W.HEADER + W.TOP), room)
	if page.say then page.say() end
	Heading(page)
	if rawget(page, "Fit") then
		page:Fit(room - page.leadTall)
		page.fitted = true
	end
	lap = Lap("hub: the room fitted, the others put away", lap)
	-- (Hidden first: a page builds and refreshes itself as it shows.)
	if win.shown ~= page or not page:IsShown() then
		page:Hide()
		page:Show()
	end
	lap = Lap("hub: a room shown (it builds and reads its settings as it shows)", lap)
	if job then
		-- (Placed and on show: its sections read for the first time, as far as this frame's share goes.)
		job.placed = true
		if building[key] == job and debugprofilestop() < due then Finish(key, due) end
		if building[key] == job then
			Shy.HubWarm(function(deadline)
				if building[key] ~= job then return true end
				return Finish(key, deadline)
			end, true)
		end
	elseif page.refresh and page.refresh[1] then
		RunRefreshes(key, page, page.refresh, page.read)
	end
	lap = Lap("hub: a room's sections read again", lap)
	win.glide = nil
	win.settle = (win.settle or 0) + 1   -- (a room shown anew: whatever was scrolling to a spot lets go, Hub.Scroll)
	-- (Only where it isn't there: the game lays the whole room out again for a scroll set.)
	local at = box.scroll:GetVerticalScroll()
	if issecretvalue(at) or at ~= 0 then box.scroll:SetVerticalScroll(0) end
	lap = Lap("hub: the room scrolled to its top", lap)
	-- (Just shown: measured again in a moment, as after a press. Work waiting to be done ahead goes on.)
	Stir()
	if win.Beating then win.Beating() end
	win.fresh, win.restAt = true, nil
	if (warmers[1] or aheads[1]) and win.driver then win.driver:Wake() end
	Measure(true)
	lap = Lap("hub: a room measured, its sections on the rail", lap)
	if win.shown ~= page then
		win.shown = page
		UI.FadeIn(page, W.FADE)
	end
	Lap("hub: the room's fade begun", lap)
end

-- Where a section's head stands in the room, from its top (nil while it can't be read).
local function HeadAt(page, head)
	local top, at = page:GetTop(), head.frame:GetTop()
	if not top or not at or issecretvalue(top) or issecretvalue(at) then return nil end
	return top - at
end

-- A section picked on the rail: the room glides until its head stands near the top (as near as the room goes).
local function Glide(room, key)
	if room ~= win.at then Hub.Open(room) end
	local page, box = win.pages[win.at], win.box
	if page and page.paged then
		page:Part(key)
		box.rail:SetKid(page.part)
		box.scroll:Rest(page.scrollsItself == true)
		box.scroll:SetVerticalScroll(0)
		RunRefreshes(win.at, page, page.refresh, page.read)
		UI.FadeIn(page, W.FADE)
		Measure("walk")
		return
	end
	for _, head in ipairs(page and page.heads or {}) do
		-- (A folded section picked: open, so what it was picked for is there.)
		if head.key == key and head.unfold then head.unfold() end
		local at = head.key == key and HeadAt(page, head)
		if at then
			local to = max(0, math.min(box.scroll:Range(), at - W.AIR))
			win.glide = { from = box.scroll:At(), to = to, t = 0, key = key }
			if win.driver then win.driver:Wake() end
			-- (The pick, and where the room stands for it: it stays the marked one until the room is scrolled.)
			win.picked = { key = key, at = to, page = page }
			box.rail:SetKid(key)
		end
	end
end

-- The section in view, marked on the rail: the last head at or over the top of the room, or the last of all
-- once the room is scrolled to its foot. (Not while gliding: the pick stays marked.)
-- A section picked on the rail stays the marked one while the room stands where the pick left it. A room
-- only a little taller than the window can't bring every section to its top: it stops at its foot, where
-- the last section would be marked instead of the one picked.
local function InView()
	local page, box = win.pages[win.at], win.box
	if Theirs() or win.glide or not (page and page.heads) then return end
	if page.paged then return box.rail:SetKid(page.part) end
	local now, far = box.scroll:At(), box.scroll:Range()
	local pick = win.picked
	if pick then
		if pick.page == page and math.abs(now - pick.at) < 1 then return box.rail:SetKid(pick.key) end
		win.picked = nil
	end
	local key
	local heads = page.railHeads or page.heads   -- (as the room was last measured: Measure)
	for i, head in ipairs(heads) do
		local at = HeadAt(page, head)
		if at and (at - now <= W.AIR * 3 or (far > 0 and now >= far - 1 and i == #heads)) then key = head.key end
	end
	box.rail:SetKid(key or (heads[1] and heads[1].key))
end

local function Gliding(elapsed)
	local glide = win.glide
	if not glide then return end
	glide.t = math.min(1, glide.t + elapsed / W.GLIDE)
	local eased = 1 - (1 - glide.t) ^ 3
	win.box.scroll:SetVerticalScroll(glide.from + (glide.to - glide.from) * eased)
	if glide.t >= 1 then win.glide = nil end
end

-- The window flows: taller, the rail, the room and the page on show take the height; wider (a corner let go, or
-- maximized), our rooms stand as laid out for the width there is, in steps of W.STEP up to W.MOST, the scroll
-- area to the window's edge. Nothing is scaled. (width, height: its body's, UI.Body)
-- The step is what a room's width is rounded down to, and so what it leaves unused at its right edge. It is
-- small: a room built for a width is kept, and there are only as many as the widths you rest the corner at.
local function Lay(_, width, height)
	win.pageH = height - (W.HEADER + W.TOP + W.FOOT)
	-- (While a corner is dragged the page keeps its width: a room is built for another, and that waits for the
	-- corner to be let go.)
	local room = (width or W.WIDTH) - (Edge() + W.RAIL + W.PAD + W.SCROLL + W.RIGHT + EdgeRight())
	-- (The rail goes slim before the page gives anything up. Less than a step short of the page it is made at, as a
	-- thicker look's frame leaves it, is that page: the gutter takes the difference.)
	win.slim = room <= W.PAGE - W.STEP
	room = win.slim and room + W.RAIL - W.SLIM or max(room, W.PAGE)
	if not win.sizing then
		win.pageW = max(W.NARROW, math.min(W.MOST, math.floor((room + 0.5) / W.STEP) * W.STEP))
	end
	local box = win.box
	if not (box and box.scroll) then return end
	box.content:SetWidth(W.IN + win.pageW)
	-- (lent: the rail and its rule end at the foot's; else the rail ends over the credit)
	local rail = win.guest and W.TOP + Room() + W.UNDER or W.TOP + win.pageH + W.FOOT
	box.rule:SetHeight(rail)
	local slim = win.slim
	if box.slim ~= slim then
		box.slim = slim
		box.PlaceRail()
		local page = win.pages[win.at]
		if page and page.stick and page.stick:IsShown() then Shy.HubFoot(page, page.stick) end
		Veil()
	end
	box.rail:Fit(max(1, rail - W.OVER - (win.guest and 0 or slim and W.CREDIT_SLIM or W.CREDIT)))
	if Theirs() then
		Place(-(W.HEADER + W.TOP), Room())
		win.guest.Lay(win.sizing)
	elseif win.open then
		-- (Shown whole only where it isn't up (back from a guest) or for another width: a height alone is the room
		-- fitted, not read again.)
		local page = win.pages[win.at]
		if not page or page ~= win.shown or page.mold ~= Mold(win.at) then
			Show()
		else
			Fit(not win.sizing)
		end
	end
end

function Hub.Size()
	return win.pageW, Room()
end
Hub.IN = W.IN
Hub.PAD = W.PAD   -- (what a bar at the window's foot stands its own words in by, to meet the room's)

-- The rooms as the rail lists them. A room an addon brings (`owned`) is listed only once that addon has filled
-- it, so switching the addon off takes its room with it rather than leaving an empty one. A room with an idle page
-- (Keys) stays, and turns its addon on from there.
-- The list is the same set up or setting up: the walk keeps these rows.
-- (A room is there once filled, and an addon's only while that addon is on: asleep, Shy.addons leaves it out.)
local function Filled(room)
	if not room.owned then return true end
	-- (One with a page while its addon is off is listed while that addon can be turned on: installed, on Home.)
	local idle = Idle(room)
	if idle then return Shy.Parts ~= nil and Shy.Parts.Has(idle) end
	return sections[room.key] ~= nil and (room.owned == true or Shy.addons[room.owned] ~= nil)
end
function Hub.Rooms()
	local items = {}
	for _, room in ipairs(ROOMS) do
		if Filled(room) then
			items[#items + 1] = { key = room.key, label = room.label, glyph = room.glyph, says = room.says }
		end
	end
	return items
end

-- A row of the rail came under the mouse: its room's work ahead may run now.
local function Pointed()
	if win.open and win.driver and aheads[1] and Wanted() then win.driver:Wake() end
end

-- The rail's rows as they stand, told again only when a room came or went (an addon's, with it). True when told:
-- the lines under each row went with it, and whoever hangs them does so again.
local roomKeys = {}
local function Rows()
	local n = 0
	for _, room in ipairs(ROOMS) do
		if Filled(room) then
			n = n + 1
			roomKeys[n] = room.key
		end
	end
	for i = #roomKeys, n + 1, -1 do roomKeys[i] = nil end
	local keys = table.concat(roomKeys, " ")
	if keys == win.rooms then return false end
	win.rooms = keys
	local rail, rooms = win.box.rail, Hub.Rooms()
	-- (Laid out once, by SetItems.)
	for _, room in ipairs(ROOMS) do
		rail:SetKids(room.key, nil, true)
		rail:SetDone(room.key, false)
	end
	rail:SetItems(rooms)
	for _, page in pairs(win.pages) do page.lined = nil end
	-- (A row under the mouse or the pad: its room's work ahead may begin, so the window's frame wakes.)
	for _, row in ipairs(rail.rows) do
		if not row.shyAhead then
			row.shyAhead = true
			row:HookScript("OnEnter", Pointed)
		end
	end
	return true
end

-- When a change is kept, said once, in the header: ours unless a guest says its own (loud: in gold).
Hub.LIVE = "Changes happen right away."
function Hub.Keeps(text, loud)
	local line = win.box and win.box.keeps
	if not line then return end
	line:SetText(text or Hub.LIVE)
	UI.Ink(line, loud and C.alert or C.dim)
end

local function Create()
	local box = UI.Window({
		id = "shyhub", portrait = "Interface\\Icons\\INV_Misc_Gear_01", name = "ShyHubWindow", title = B.FAMILY, width = W.WIDTH, height = W.HEIGHT,
		is = "settings",   -- (what it is: a look may give an options window its own ground)
		grip = { flow = Lay, min = W.LEAST, max = W.MOST_W },
		-- (lent, the guest may keep it out of sight a while, open still: a fight while setting up)
		point = { "CENTER", "CENTER", 0, 30 }, strata = "HIGH", maximize = true,
		-- (The screen's lock is set from here: it never holds this window.)
		free = true,
		shown = function() return win.open and not (win.guest and win.guest.Away()) end,
		-- (lent, the guest tells whether a hide closed it: the game hides it on a loading screen too)
		onClose = function(self)
			if win.guest then return win.guest.Hidden(self) end
			win.open, win.shown = false, nil
			Hub.Forget()
			Shy:Fire("SHY_HUB_CLOSED")
		end,
		close = function() Hub.Close() end,
		head = { icon = core.mark, brand = "", panel = { glazed = true } },
	})
	win.box = box
	-- Everything under the header stands on the body: clear of the look's work round the edge (UI.Body).
	local body = UI.Body(box)
	win.body = body
	-- (A row clicked is a room asked for, as from anywhere else. `here` holds for the rows too.)
	box.rail = UI.Rail(box, function(key)
		Hub.Open(key, not win.guest and win.here or nil)
	end, { width = W.RAIL, height = W.TOP + W.PAGE_H + W.FOOT - W.OVER, again = true, onKid = function(room, kid)
		-- (lent: a line under a row is a page of the guest's, unless a room of ours stands over its foot)
		if Theirs() and win.guest.Kid then win.guest.Kid(room, kid) else Glide(room, kid) end
	end })
	Rows()
	-- Gamepad: the pad starts in the room, on its first control (a page's own pick where it names one), never on the
	-- title bar's buttons. While the room is still being made, on its row on the rail; once it is whole, the pad
	-- moves on into it if it is still on that row (Kept).
	local function InHead(f)
		while f and f ~= box do
			if f == box.head then return true end
			f = f:GetParent()
		end
		return false
	end
	function win.PadStart()
		local first = UI.PadStart(box)
		win.padRow = nil
		if first and not InHead(first) then return first end
		win.padRow = box.rail.byKey[win.at]
		return win.padRow
	end
	UI.PadFirst(box, win.PadStart)
	-- The field over the rail: one search for everything, from any room.
	box.find = UI.SearchBox(box, W.RAIL - 2 * W.FIND_IN, { height = W.FIND, placeholder = { "Find anything", "Find" },
		onChange = function(text) Hub.Seek(text) end,
		onFocus = function() if Settings.ReadAhead then Settings.ReadAhead() end end })
	-- When a change is kept, at the header's right end, before its buttons.
	box.keeps = UI.Text(box.head, "", UI.TYPE.note, false, C.dim)
	local before = box.head.buttons and box.head.buttons[1] or box.head.close
	if before then
		box.keeps:SetPoint("RIGHT", before, "LEFT", -W.KEEPS, 0)
	else
		box.keeps:SetPoint("RIGHT", box.head, "RIGHT", -W.KEEPS, 0)
	end
	box.keeps:SetWordWrap(false)
	Hub.Keeps()
	-- Lent: what the window is doing after its name in the header ("ShyUI Setup"), in the name's own face and size,
	-- on the middle it stands on. Laid with the header: wherever it stands, its words may be another width.
	box.mode = Theme.Wear(box.head:CreateFontString(nil, "OVERLAY"))
	local place = box.head.Place
	box.head.Place = function(self)
		place(self)
		Hub.SeatMode()
	end
	Hub.PlaceMode()
	-- (Once the new look has lettered the name: its face is the one to follow.)
	Shy:On("SHY_THEME", function() C_Timer.After(0, Hub.PlaceMode) end)
	Shy:On("SHY_FONT", function() C_Timer.After(0, Hub.PlaceMode) end)
	UI.Themed(box.mode, function() return Hub.Said(win.guest) end)
	box.mode:Hide()
	-- Lent: the foot the guest's walk stands on, a rule over it across the window.
	local foot = CreateFrame("Frame", nil, box)
	-- (Inside the look's frame, meeting it alike on the left, the right and the bottom: UI.BodyFlush.)
	UI.PlaceFoot(foot, box)
	foot:SetHeight(W.WALK)
	-- It runs under the rail and the room alike, so it is a surface of its own: one opaque ground under the foot's
	-- band, or the rail's darker ground and the rule beside it show through and cut the foot in two.
	foot.base = foot:CreateTexture(nil, "BACKGROUND", nil, -1)
	foot.base:SetAllPoints()
	Theme.Paint(foot.base, C.bg, 1)
	UI.FootBand(foot)
	foot:Hide()
	box.foot = foot
	box.rule = box:CreateTexture(nil, "ARTWORK")
	UI.Paint(box.rule, C.border, UI.RULE.faint)
	box.rule:SetWidth(1)
	box.rule:SetHeight(W.TOP + W.PAGE_H + W.FOOT)
	-- The credit, at the rail's foot: the name in the paladin's color, the kind of realm after it, the version under it.
	-- A click opens Tools at its Sources (Credits.lua): who else Shy is built with. Under the mouse its words light.
	local version = UI.Text(box, core.version and ("v" .. core.version) or "", UI.TYPE.note, false, C.dim)
	local credit = UI.Text(box, "", UI.TYPE.body, true)
	credit:SetPoint("BOTTOMLEFT", version, "TOPLEFT", 0, 4)
	credit:SetJustifyH("LEFT")
	local paladin = { Theme.PresetColor("class:PALADIN") }
	local function Credit(lit)
		local words = lit and C.text or C.dim
		return UI.Wrap(words, win.slim and "Made by\n" or "Made by ") .. UI.Wrap(paladin, "Shyce Cream") .. UI.Wrap(words, " (PvP)")
	end
	UI.Themed(credit, function() return Credit(false) end)
	local door = CreateFrame("Button", nil, box)
	door:SetPoint("TOPLEFT", credit, "TOPLEFT", -2, 2)
	door:SetPoint("BOTTOMRIGHT", credit, "BOTTOMRIGHT", 2, -2)
	door:SetScript("OnEnter", function() credit:SetText(Credit(true)) end)
	door:SetScript("OnLeave", function() credit:SetText(Credit(false)) end)
	door:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Hub.OpenAt("tools", Shy.Credits and Shy.Credits.HEAD or "Sources")
	end)
	Hub.credit, Hub.creditDoor = credit, door
	box.credits = { version, credit, door }   -- (put away while lent: the foot stands there)
	-- The rail, its rule and the credit stand by Edge: inside the look's frame, again as the look or the body's
	-- clearance changes, the room laid along with them.
	-- The rail at the width it stands at, with what goes by that: the field over it, the rule beside it, the credit.
	function box.PlaceRail()
		local wide = RailW()
		box.rail:SetSlim(win.slim == true, wide)
		box.find:SetWidth(wide - 2 * W.FIND_IN)
		if box.find.FitHint then box.find:FitHint() end
		box.rule:ClearAllPoints()
		box.rule:SetPoint("TOPLEFT", body, "TOPLEFT", Edge() + wide, -W.HEADER)
		credit:SetText(Credit(false))
	end
	local function PlaceEdge()
		local edge = Edge()
		box.find:ClearAllPoints()
		box.find:SetPoint("TOPLEFT", body, "TOPLEFT", edge + W.FIND_IN, -(W.HEADER + W.FIND_IN))
		box.rail:ClearAllPoints()
		box.rail:SetPoint("TOPLEFT", body, "TOPLEFT", edge, -(W.HEADER + W.OVER))
		box.PlaceRail()
		version:ClearAllPoints()
		version:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", edge + 14, 12)
		-- (A thick frame takes from the page: the window is wider by it on both sides, so the page keeps its width
		-- and the bar its gutter.)
		local made = W.WIDTH + edge - W.EDGE + EdgeRight()
		if W.LEAST[1] ~= made - W.LESS then
			W.LEAST[1], W.MOST_W[1] = made - W.LESS, made - W.PAGE + W.MOST
			if Shy.HUD.Made and not box.maxed then Shy.HUD.Made(box, made, W.HEIGHT) end
		end
		if box.scroll then Lay(box, UI.BodySize(box)) end
		-- (A bar at the room's foot stands inside the new frame too.)
		local page = win.pages[win.at]
		if page and page.stick and page.stick:IsShown() then
			page.stickW = nil
			Shy.HubFoot(page, page.stick)
		end
	end
	PlaceEdge()
	-- (Shut, laid as it opens.)
	Shy:On("SHY_THEME", function()
		if not Shy.WhenSeen(box, box, PlaceEdge) then PlaceEdge() end
	end)
	Shy:On("SHY_BODY", function(f)
		if f == box and not Shy.WhenSeen(box, box, PlaceEdge) then PlaceEdge() end
	end)

	-- (The section in view is marked again wherever the room comes to stand: a wheel, the bar, a measure.)
	box.scroll = UI.ScrollArea(box, W.IN + W.PAGE + W.SCROLL, W.PAGE_H, { onScroll = function() InView() end })
	box.content = box.scroll.content
	box.content:SetWidth(W.IN + W.PAGE)

	-- While it is open: the page on show measured. Its frame runs only while the room glides or work is done ahead;
	-- the rest are timers and events.
	-- A room's height is another only after something in it is pressed (a section unfolds, a list grows), as it
	-- comes in, or once something it shows changed: it is measured W.SOON and W.SETTLED seconds after the mouse's
	-- button is let go or a showing (Stir), as the rail's words go stale (Retell), and when a room says it grew
	-- (Hub.Grew). Nothing is looked at on a timer. The section in view is marked as the room scrolls.
	-- The rail's words are asked as the window opens and once stale (Shy.HubBriefStale). Words no owner keeps up
	-- are asked again after a press, and as a game option or a chat window changes.
	-- (The events are heard while the window is open, and let go at the first one after it closes.)
	local beat = CreateFrame("Frame", nil, box)
	local HEARD = { "GLOBAL_MOUSE_UP", "CVAR_UPDATE", "UPDATE_CHAT_WINDOWS" }
	win.Settle = Shy.Clocked("hub: the room measured after a press", function()
		if not win.open or Theirs() then return end
		local now = GetTime() + 0.001
		local due, settled = false, false
		if win.soon and now >= win.soon then win.soon, due = nil, true end
		if win.settled and now >= win.settled then win.settled, due, settled = nil, true, true end
		if not due then return end
		-- (What the measure cost comes off the share of a turn in the same frame: win.driver.)
		local from = debugprofilestop()
		Measure()
		if settled then Shy.HubBriefStale() end
		local frame = GetTime()
		win.spent = (win.spentAt == frame and win.spent or 0) + debugprofilestop() - from
		win.spentAt = frame
	end)
	function win.Beating()
		if win.beating then return end
		for _, event in ipairs(HEARD) do beat:RegisterEvent(event) end
		win.beating = true
	end
	beat:SetScript("OnEvent", function(_, event, button)
		if not (win.open and box:IsVisible()) then
			for _, each in ipairs(HEARD) do beat:UnregisterEvent(each) end
			win.beating = nil
			return
		end
		if event ~= "GLOBAL_MOUSE_UP" then return Shy.HubBriefStale() end
		if button == "LeftButton" then Stir() end
	end)
	win.driver = Shy.Driver(beat, "hub: its frame (a glide, rooms made ahead)", function(elapsed)
		if not win.open or Theirs() then return false end
		if win.glide then
			Gliding(elapsed)
			if not win.glide then InView() end
		end
		-- (work done ahead, in what is left of a quiet frame: never while the room glides, nor the frame a room shows)
		local fresh = win.fresh
		win.fresh = nil
		if (warmers[1] or aheads[1]) and not win.glide and not fresh then
			Turn()
			-- (The window's share of a frame: less what a measure already took in this one.)
			local deadline = debugprofilestop() + W.WARM - (win.spentAt == GetTime() and win.spent or 0)
			-- What the room in sight lacks, first.
			while warmers[1] and debugprofilestop() < deadline do
				local job = warmers[1]
				if not job(deadline) then break end
				-- (A job may put another ahead of itself as it runs: the one that ended is the one let go.)
				for i = 1, #warmers do
					if warmers[i] == job then
						table.remove(warmers, i)
						break
					end
				end
			end
			-- Then work ahead, once the room in sight is whole and the window has rested: one job at a time, for
			-- the room under the mouse on the rail first (Wanted). Rooms nobody points at wait.
			if warmers[1] then
				win.restAt = nil
			elseif aheads[1] then
				local now = GetTime()
				win.restAt = win.restAt or now
				local job = Wanted()
				while job and now - win.restAt >= W.REST and debugprofilestop() < deadline do
					if not job.fn(deadline) then break end
					for i = 1, #aheads do
						if aheads[i] == job then
							table.remove(aheads, i)
							break
						end
					end
					job = Wanted()
				end
			end
		end
		-- (Rests while no work ahead is wanted: a row of the rail coming under the mouse wakes it. The frame a room
		-- shows runs on once, so the rest is timed from it.)
		return fresh or warmers[1] ~= nil or win.glide ~= nil or (aheads[1] ~= nil and Wanted() ~= nil)
	end)
	-- (A kept height may have been put on before the room was here to take it.)
	Lay(box, UI.BodySize(box))
end

-- What the window is doing, after its name: after its logotype, or on a look's own title bar after its words there.
-- (Told the bar is busy while lent, so the bar stands its words at its left: UI.HeadBusy.)
-- The guest's words as the header writes them: what it does (quiet), then what it does it to; either may be left out.
function Hub.Said(guest)
	if not guest then return "" end
	local words, name = guest.words or "", guest.name or ""
	-- (On a look's own title bar, in its font's own color, as the name before them: the game's gold.)
	local band = win.box and UI.HeadBand(win.box.head._house)
	if band and band.font then return strtrim(words .. " " .. name) end
	if words == "" then return UI.Wrap(C.head, name) end
	if name == "" then return UI.Wrap(C.head, words) end
	return UI.Wrap(C.dim, words) .. " " .. UI.Wrap(C.head, name)
end

function Hub.PlaceMode()
	local box = win.box
	if not (box and box.mode) then return end
	UI.HeadBusy(box, win.guest ~= nil)
	Hub.SeatMode()
end

-- What it is doing, after the name, as the name is written where the head stands now: the head's own words, or a
-- look's own title bar's. The theme may change either.
function Hub.SeatMode()
	local box = win.box
	local head = box and box.head
	if not (box.mode and head and head.title) then return end
	local band = UI.HeadBand(head._house)
	if band and band.font and _G[band.font] then
		box.mode:SetFontObject(band.font)
	else
		local file, px, flags = head.title:GetFont()
		if file then box.mode:SetFont(file, px, flags) end
	end
	if box.mode:IsShown() then box.mode:SetText(Hub.Said(win.guest)) end
	box.mode:ClearAllPoints()
	if band then
		box.mode:SetPoint("LEFT", head, "TOPLEFT", band.after, -band.mid)
	else
		local said = head.title:GetUnboundedStringWidth()
		if issecretvalue(said) then said = 0 end
		box.mode:SetPoint("LEFT", head.title, "LEFT", said + W.MODE, 0)
	end
end

-- A room that isn't there (an addon that told no settings) is Home.
local function Known(room)
	room = ALIAS[room] or room
	return ROOM[room] and room or "home"
end

-- The field emptied as you go somewhere else: nothing is looked for, and nowhere is gone back to.
function Hub.Unseek()
	local box = win.box
	win.before = nil
	if not (box and box.find) or box.find:GetText() == "" then return end
	win.seeking = true
	box.find:SetText("")
	win.seeking = nil
	if Settings.Query then Settings.Query("") end
end

-- Closed: what was looked for is forgotten. It opens next in the room you were in before you looked.
function Hub.Forget()
	local before = win.before
	Hub.Unseek()
	if before and before.room and not win.guest then win.at = before.room end
end

-- A room of ours on show over a guest's foot (one the guest has no page for): the guest's page put away.
local function Ours(room)
	local box = win.box
	if not win.ours then
		win.ours = true
		if win.guest.Aside then win.guest.Aside() end
	end
	win.at, win.open = room, true
	Shy.HUD.Update(box)
	Show()
	Fit(true)
end

-- The guest's own page is on show again: our room over its foot put away, its lines off the rail.
function Hub.Theirs()
	local box = win.box
	if not (box and win.guest and win.ours) then return end
	win.ours, win.shown, win.glide = nil, nil, nil
	for _, page in pairs(win.pages) do
		page:Hide()
		page.lined = nil
	end
	box.rail:SetKids(win.at, nil)
	box.content.shyTall = nil
	box.scroll:Rest(false)
	Place(-(W.HEADER + W.TOP), Room())
end

-- here: the room itself, whatever the character: no walk and no invitation (the rooms seen as they are made: the tests).
function Hub.Open(room, here)
	local S = Shy.Setup
	local addon = type(room) == "table" and room or nil
	-- An addon that told its settings: the Settings room, at them.
	if addon then
		room = (Settings.told[addon.suffix] and Settings.Show) and "settings" or "home"
		if room == "home" then addon = nil end
	end
	if room ~= nil then room = Known(room) end
	-- (A room waiting on an answer keeps you until it has it: Shy.HubAsk.)
	if room ~= nil and room ~= win.at and Held() then return Nudge() end
	-- The door every way in comes through. A character that hasn't started sees the invitation. One not set up yet is
	-- walked, at the room asked for: nothing is kept until Finish.
	if not here and not win.guest and S and S.Enter then
		if Shy.Bare and Shy.Bare() then return S.Invite() end
		if not S.Done() then
			S.Enter(room)
			if not win.guest then return end   -- (it comes after the fight, or its welcome is up first)
		end
	end
	if win.guest then
		-- Lent: brought up as it is. A room asked for is the guest's page for it, or ours over the guest's foot.
		if room == nil then
			win.open = true
			Shy.HUD.Update(win.box)
			return
		end
		if not here then
			if room ~= "settings" then Hub.Unseek() end
			if not win.guest.Go(room) then Ours(room) end
			if addon then Settings.Show(addon) end
			return
		end
		win.guest.Leave()   -- (the rooms themselves asked for: the walk ends)
	end
	if not win.box then Create() end
	win.here = here or nil
	local wasOpen = win.open and win.box:IsShown()
	if room ~= nil then
		if room ~= "settings" then Hub.Unseek() end
		win.at = room
	end
	if addon and wasOpen and win.at == "settings" and win.pages.settings and win.shown == win.pages.settings
		and win.pages.settings:IsShown() and not building.settings then
		Settings.Show(addon)
		return
	end
	if addon and Settings.Ask then Settings.Ask(addon) end
	if not win.open then AllStale() end   -- (each room's words asked as it opens)
	win.open = true
	local lap = debugprofilestop()
	Rows()
	if not wasOpen then
		-- Hide non-target pages before showing the window so a previously viewed room does not fire OnShow.
		local target = win.pages[win.at]
		for _, other in pairs(win.pages) do
			if other ~= target then other:Hide() end
		end
		Shy.HUD.Update(win.box)
	end
	Lap("hub: its window brought up", lap)
	Show()
end

function Hub.Close()
	if not win.box then return end
	if win.guest then return win.guest.Close() end
	win.open, win.shown = false, nil
	Hub.Forget()
	Shy.HUD.Update(win.box)
end

-- What was typed into the field: looked for in the Settings room's list, from whatever room you were in. Emptied,
-- you are back in that room.
function Hub.Seek(text)
	if win.seeking then return end
	local query = strtrim(text or "")
	local here = not win.guest and win.here or nil
	if query ~= "" then
		if Theirs() or win.at ~= "settings" then
			-- (false: the guest's own page)
			win.before = { room = not Theirs() and win.at }
			Hub.Open("settings", here)
		end
		if Settings.Query then Settings.Query(query) end
		return
	end
	if Settings.Query then Settings.Query("") end
	local before = win.before
	win.before = nil
	if not (before and win.open) then return end
	if before.room == false then
		if win.guest then win.guest.Go() end
	elseif before.room ~= "settings" then
		Hub.Open(before.room, here)
	end
end

-- The window looking for some words, the field ready for more: /set and /shy <words> typed for you. No words: the
-- Settings room, the field ready.
function Hub.Find(words)
	words = strtrim(words or "")
	if words == "" then
		Hub.Unseek()
		Hub.Open("settings", not win.guest and win.here or nil)
	elseif not win.open then
		Hub.Open("settings", win.here)
	end
	local box = win.box
	if not (box and win.open and box.find) then return end
	if words ~= "" then box.find:SetText(words) end
	box.find:Focus()
	C_Timer.After(0, function()
		if box:IsVisible() then box.find:Focus() end
	end)
end

-- Lent to a guest: the rail keeps its rooms (what each holds is the guest's to say), the foot opens, the header says
-- what it does. Solid whatever the screen under it does (the guest may hold the screen up: the setup does).
function Hub.Lend(guest)
	if not win.box then Create() end
	local box = win.box
	if win.guest ~= guest then
		win.guest, win.glide, win.shown, win.ours = guest, nil, nil, nil
		for _, page in pairs(win.pages) do
			page:Hide()
			page.lined = nil
		end
		win.rooms = nil
		Rows()
		asking.Tell()   -- (the guest's own foot asks)
		for _, part in ipairs(box.credits) do part:Hide() end
		box.foot:Show()
		box.mode:SetText(Hub.Said(guest))
		box.mode:Show()
		Hub.PlaceMode()
		box.content.shyTall = nil
		-- (A room that scrolls itself left the window's scroll still. The guest's pages scroll in it.)
		box.scroll:Rest(false)
		box.scroll:SetVerticalScroll(0)
		box:SetIgnoreParentAlpha(true)
	end
	win.open = true
	Shy.HUD.Update(box)
	Lay(box, UI.BodySize(box))
	return box
end

function Hub.Lent() return win.guest end

-- The guest's header told again, and the rail's rows where a room came or went (the guest hangs its lines again).
function Hub.Retell(guest)
	local box = win.box
	if not box or win.guest ~= guest then return end
	Rows()
	box.mode:SetText(Hub.Said(guest))
	Lay(box, UI.BodySize(box))
end

-- Where the window stands, to come back to: its room, the room's tab, how far it is scrolled. nil while it is
-- closed, or a guest's page is on show. (A room that scrolls by itself keeps its own place.)
--   Hub.Spot() -> spot          Hub.Stand(spot): there again, as it stood
--   Hub.Scroll(to): the room or the guest's page just shown, scrolled that far. The game tells a page's height a
--   frame late, and a room is measured again a moment after it shows: put there now, and again (W.SETTLE, seconds)
--   until the page reaches that far. Whatever is shown after lets go of it; no number does only that.
W.SETTLE = { 0, 0.12, 0.6 }
function Hub.Spot()
	local box = win.box
	if not (box and win.open) or Theirs() then return nil end
	return { room = win.at, part = win.parts[win.at], scroll = box.scroll:At() }
end

function Hub.Scroll(to)
	local box = win.box
	win.settle = (win.settle or 0) + 1
	if not box or type(to) ~= "number" or to <= 0 then return end
	local turn = win.settle
	win.glide = nil
	box.scroll:SetVerticalScroll(to)
	local function Try(i)
		C_Timer.After(W.SETTLE[i], function()
			if win.settle ~= turn or not win.open then return end
			local far = box.scroll:Range()
			if far < to and W.SETTLE[i + 1] then
				box.scroll:SetVerticalScroll(to)   -- (a height not told yet may have pulled it back)
				return Try(i + 1)
			end
			box.scroll:SetVerticalScroll(math.min(to, far))
			box.scroll:Update()
		end)
	end
	Try(1)
end

function Hub.Stand(spot)
	if not spot then return end
	if spot.part then win.parts[spot.room] = spot.part end
	Hub.Open(spot.room, not win.guest and win.here or nil)
	Hub.Scroll(spot.scroll)
end

-- The window back where it stood after a reload you pressed in it (Shy.HubAsk's ask.reload): kept for this
-- character, and only if the reload comes within FRESH seconds.
local BACK = { FRESH = 120 }
function Hub.BackAfterReload()
	local spot = Hub.Spot()
	if not spot then return end
	spot.at = time()
	ShyCoreCharDB = ShyCoreCharDB or {}
	ShyCoreCharDB.hubBack = spot
end
local back = CreateFrame("Frame")
back:RegisterEvent("PLAYER_ENTERING_WORLD")
back:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	local spot = ShyCoreCharDB and ShyCoreCharDB.hubBack
	if not spot then return end
	ShyCoreCharDB.hubBack = nil
	if type(spot.at) ~= "number" or time() - spot.at > BACK.FRESH then return end
	-- (A frame on: the family's rooms are told by then.)
	C_Timer.After(0, function()
		if not InCombatLockdown() then Hub.Stand(spot) end
	end)
end)
Shy.Entered(back)

-- shut: closed as it goes back (nothing laid out for a window going away). spot: where it stood when the guest was
-- asked for (Hub.Spot): it comes back there, not at Home's top.
function Hub.Return(shut, spot)
	local guest, box = win.guest, win.box
	if not guest then return end
	win.guest, win.shown, win.ours = nil, nil, nil
	AllStale()   -- (a walk may have changed what any room holds)
	Hub.Unseek()
	if shut then
		win.open = false
		Shy.HUD.Update(box)
	end
	win.rooms = nil
	Rows()
	for _, part in ipairs(box.credits) do part:Show() end
	box.foot:Hide()
	box.mode:Hide()
	Hub.PlaceMode()
	Hub.Keeps()
	box:SetIgnoreParentAlpha(false)
	-- (Where the walk was asked for, as it stood; else Home)
	if spot and spot.part then win.parts[spot.room] = spot.part end
	win.at = spot and Known(spot.room) or "home"
	Lay(box, UI.BodySize(box))
	if spot and not shut then Hub.Scroll(spot.scroll) end
end

-- A room opened at one of its heads, by the head's words (the credit opens Tools at its Sources). The glide waits
-- a frame: the room is laid out as it is shown.
function Hub.OpenAt(room, words)
	Hub.Open(room, not win.guest and win.here or nil)
	C_Timer.After(0, function()
		if Theirs() then return end
		local page = win.pages[win.at]
		for _, head in ipairs(page and page.heads or {}) do
			if head.label == words then return Glide(win.at, head.key) end
		end
	end)
end

function Hub.IsOpen() return win.open end
-- How wide a room is laid out now (page.width, for what is made ahead of it).
function Hub.PageWidth() return win.pageW end

-- A corner dragged: the window takes the height at once and the width when let go (see Lay).
Shy:On("SHY_HUD_MOVING", function(box)
	if box == win.box then win.sizing = true end
end)
Shy:On("SHY_HUD_MOVED", function(box)
	if box ~= win.box or not win.sizing then return end
	win.sizing = nil
	Lay(box, UI.BodySize(box))
end)

-- Edit Mode has the screen to itself (but for a guest's walk, which may send you there and back).
Shy:On("SHY_HUD_LAYOUT", function(on)
	if on and not win.guest then Hub.Close() end
end)

function Addon:OpenOptions()
	Hub.Open(self)
end

-- The band's sizes, and a tile's.
-- RING: the face's ring, its art's size (the dial's); FACE: the face inside it.
local HOME = { BANNER = 64, EDGE = 3, TILE = 64, ICON = 32, RING = 42, FACE = 28 }

local function First() return (UnitName("player")) end

-- The profile in use, in a word or two: Global, this character's own, another character's (by their name, not
-- the name and realm it is kept under) or a named one.
local function ProfileWords()
	local P = Shy.Profiles
	local name = P.Current()
	if name == P.GLOBAL then return "Global", "the Global profile" end
	if name == P.Character() then return "Only " .. First(), "a profile of your own" end
	local whose = name:match("^(.-) %- ")
	if whose then return whose, whose .. "'s profile" end
	return name, "the " .. name .. " profile"
end

Hub.HOME = HOME

-- A tile: an icon at its left, a name, a line under it cut where the tile ends. Lit under the mouse.
function Hub.Tile(parent, width)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, HOME.TILE)
	UI.Skin(b)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(HOME.ICON, HOME.ICON)
	b.icon:SetPoint("LEFT", 8, 0)
	b.name = UI.Text(b, "", UI.TYPE.title, true)
	b.name:SetPoint("TOPLEFT", b, "TOPLEFT", 8 + HOME.ICON + 10, -8)
	b.name:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	b.name:SetWordWrap(false)
	-- (What it does in up to three whole lines: never cut short.)
	b.line = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.line:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
	b.line:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	b.line:SetWordWrap(true)
	b.line:SetMaxLines(3)
	return b
end

-- The room on show told again where it stands (a part came, slept or waits on a reload): the rail's rooms (one an
-- addon brings comes and goes with it), what each holds, and the room itself.
local function Again()
	if not (win.open and win.box) or Theirs() then return end
	local rail = win.box.rail
	if Rows() then rail:Select(Known(win.at), true) end
	AllStale()   -- (a part came or went: any room's words may say so)
	if not win.guest then rail:SetSubs(Briefs()) end
	local page = win.pages and win.pages[win.at]
	if not page then return end
	-- (Its addon came or went: the other page, the addon's own or the one that turns it on.)
	if page.mold ~= Mold(win.at) then return Show() end
	for _, fresh in ipairs(page.refresh or {}) do fresh() end
	page.lined = nil
	Measure("walk")
end
Shy:On("SHY_JOINED", Again)
Shy:On("SHY_SLEPT", Again)
-- (Into or out of gamepad mode: a room with a gamepad page shows the other one.)
Shy:On("SHY_PAD_SCREEN", Again)

-- A part turned on or off: live where it can be, else the reload panel says what waits.
function Hub.Switch(part, on)
	if InCombatLockdown() then
		Shy.core:Print("you can turn that on or off once the fight is over.")
		return
	end
	if on then
		local waits = not Shy.Bring(part.name)
		for _, with in ipairs(part.with or {}) do waits = not Shy.Bring(with) or waits end
		if waits then Shy.Reload(("%s is ready after a quick reload."):format(part.title), true, "part:" .. part.name) end
	elseif Shy.Drop(part.name) then
		Shy.Reload(("%s is gone after a quick reload."):format(part.title), true, "part:" .. part.name)
	end
	Again()
end

-- The band: your character's face in a ring as the game draws it, your name, your level, class and profile under
-- it, an edge down its left in your color. Setting up, the edge is gold: nothing is kept until Finish.
function Hub.Band(parent, width)
	local band = CreateFrame("Frame", nil, parent)
	band:SetSize(width, HOME.BANNER)
	UI.Skin(band, C.row, C.border)
	band.edge = band:CreateTexture(nil, "ARTWORK")
	band.edge:SetPoint("TOPLEFT", 1, -1)
	band.edge:SetPoint("BOTTOMLEFT", 1, 1)
	band.edge:SetWidth(HOME.EDGE)
	Theme.Paint(band.edge, Theme.Accent, 1)
	local ring = band:CreateTexture(nil, "ARTWORK")
	UI.Mipped(ring, Shy.MEDIA .. "Dial")
	ring:SetSize(HOME.RING, HOME.RING)
	ring:SetPoint("CENTER", band, "LEFT", HOME.EDGE + 12 + HOME.RING / 2, 0)
	UI.Tint(ring, Theme.skin.metal)
	band.face = band:CreateTexture(nil, "ARTWORK", nil, 1)
	band.face:SetSize(HOME.FACE, HOME.FACE)
	band.face:SetPoint("CENTER", ring, "CENTER")
	local round = band:CreateMaskTexture()
	round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	round:SetAllPoints(band.face)
	band.face:AddMaskTexture(round)
	UI.Concentric(ring, band.face)
	-- A player's name: UI.NameFont covers every alphabet.
	local who = UI.Words(band, UI.NameFont(UI.TYPE.heading), C.head, { wrap = false })
	who:SetPoint("TOPLEFT", HOME.EDGE + 12 + HOME.RING + 10, -13)
	who:SetPoint("RIGHT", band, "RIGHT", -16, 0)
	local what = UI.Text(band, "", UI.TYPE.body, false, C.dim)
	what:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -5)
	what:SetPoint("RIGHT", band, "RIGHT", -16, 0)
	what:SetWordWrap(false)
	band.who, band.what = who, what
	function band:Tell(setup)
		Theme.Paint(self.edge, setup and C.alert or Theme.Accent, 1)
		SetPortraitTexture(self.face, "player")
		self.who:SetText(First())
		local _, profile = ProfileWords()
		self.what:SetText(("level %d %s  \194\183  on %s"):format(UnitLevel("player"), (UnitClass("player")), profile))
	end
	-- (The words end before what stands at the band's right: a long profile's name is cut there.)
	function band:EndAt(frame)
		self.who:SetPoint("RIGHT", frame, "LEFT", -16, 0)
		self.what:SetPoint("RIGHT", frame, "LEFT", -16, 0)
	end
	return band
end

-- Home is one page, the same setting up and set up: who you are playing, how much of the family is on, and the list
-- of it (Features.lua fills it). The rail beside it says what every other room holds.

-- Screen: where everything stands. Its size and the console are other files' sections.

Shy.HubSection("screen", function(page, top)
	-- (Under the core's fold, open the first time: the button and its words beside it, held as one.)
	local head, holder = Shy.HubFold(page, top, "Move anything", { open = true })
	local box = CreateFrame("Frame", nil, holder)
	local arrange = Shy.HUD.LayoutButton(box, 180)
	arrange:SetHeight(30)
	arrange:SetPoint("TOPLEFT", 0, -6)
	local words = UI.Text(box, "Move the game's pieces and the addons' in one editor. Click a piece for its settings. Addon pieces are saved with each Edit Mode layout.", UI.TYPE.body, false, C.dim)
	words:SetPoint("TOPLEFT", arrange, "TOPRIGHT", 14, 2)
	words:SetWidth(page.width - 180 - 14)
	words:SetWordWrap(true)
	box:SetSize(page.width, 6 + math.max(30, (words:GetStringHeight() or 14) - 2))
	head:Hold(box)
	return holder
end, 60, "Edit Mode")

-- Profiles (Core.lua, "Profiles")

function Build.profiles(page, top)
	local P = Shy.Profiles
	local COL, RIGHT = 260, 306
	local Label = P.Label
	-- `others`: only existing profiles other than the one in use.
	local function Items(others)
		local items = {}
		for _, entry in ipairs(P.List()) do
			if not others or not (entry.current or entry.new) then items[#items + 1] = { value = entry.name, text = Label(entry) } end
		end
		return items
	end

	local group = UI.Group()
	local picked, typed = nil, ""
	local uses, other

	local function Relist()
		local others, still = Items(true), false
		for _, item in ipairs(others) do
			if item.value == picked then still = true end
		end
		if not still then picked = others[1] and others[1].value end
		uses:SetItems(Items())
		other:SetItems(others)
		group:Refresh()
	end

	uses = group:Dropdown(page, "This character uses", Items(), P.Current, function(name)
		if P.Use(name) then
			Shy.Reload("You've switched profiles. Reload to finish.")
		else
			Relist()   -- the character's own profile, created from current settings: no reload
		end
	end, { width = COL, desc = "A profile saves all your addon settings and your layout. Every character uses Global unless you pick another. Switching to a profile you already have needs a reload." })
	uses:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8)
	Shy.HubTurn()

	local words = UI.Text(page, "Characters on the same profile share all settings. Give this character its own, or name one to share between a few (your healers, for example).", UI.TYPE.body, false, C.dim)
	words:SetPoint("TOPLEFT", uses, "TOPLEFT", RIGHT, -4)
	words:SetWidth(page.width - RIGHT)
	words:SetWordWrap(true)

	local name = group:Input(page, "New profile", function() return typed end, function(v) typed = v end,
		{ width = 170, maxLetters = 24, placeholder = function() return "Name" end,
			desc = "Creates a profile from your current settings and switches this character to it. No reload needed." })
	name:SetPoint("TOPLEFT", uses, "BOTTOMLEFT", 0, -14)
	Shy.HubTurn()
	local create = UI.Button(page, "Create", 80, function()
		name.box:ClearFocus()   -- commits the typed text
		local wanted = strtrim(typed)
		local ok, why = P.Create(wanted)
		if not ok then
			core:Print(why == "empty" and "enter a name for the new profile." or ("there is already a profile called " .. wanted .. "."))
			return
		end
		core:Print("you're on profile " .. wanted .. " now, a copy of your current settings.")
		typed = ""
		Relist()
	end)
	create:SetPoint("BOTTOMLEFT", name, "BOTTOMRIGHT", 10, 0)
	Shy.HubTurn()

	other = group:Dropdown(page, "Another profile", Items(true), function() return picked end, function(v) picked = v end,
		{ width = COL, enabled = function() return picked ~= nil end,
			desc = "Pick a profile to copy from or delete." })
	other:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -14)
	Shy.HubTurn()

	local copy = UI.Button(page, "Copy it here", 110, function() end)
	copy:SetPoint("BOTTOMLEFT", other, "BOTTOMRIGHT", 10, 0)
	Help(copy, "Copy it here", "Replaces this profile's settings with the picked profile's, then asks for a reload.")
	UI.Twice(copy, function()
		if picked and P.CopyFrom(picked) then
			Shy.Reload("The settings are copied. Reload to use them.")
		end
	end)
	function copy:Refresh() self:SetUsable(picked ~= nil) end
	group:Add(copy)
	Shy.HubTurn()

	local delete = UI.Button(page, "Delete it", 90, function() end)
	delete:SetPoint("LEFT", copy, "RIGHT", 8, 0)
	Help(delete, "Delete it", "Deletes the picked profile. Characters that used it go back to Global.")
	UI.Twice(delete, function()
		local gone = picked
		if not (gone and P.Delete(gone)) then return end
		core:Print("deleted profile " .. gone .. ". Characters that used it are back on Global.")
		Relist()
	end)
	function delete:Refresh() self:SetUsable(picked ~= nil and picked ~= P.GLOBAL) end   -- Global can't be deleted
	group:Add(delete)

	page.refresh[#page.refresh + 1] = Relist
	return other
end

Shy.HubBrief("profiles", function() return (ProfileWords()) end, true)   -- (Shy.Profiles tells it)

-- Tools: what to reach for when something looks wrong, and the core's commands. (An addon's commands are
-- listed with its settings.)

function Build.tools(page, top)
	-- The task manager, the Lua errors kept in a bag (Errors.lua) and who else runs these addons.
	local wrong = Shy.HubHead(page, top, "When something looks wrong")
	local monitor = UI.Button(page, "Task manager", 130, function()
		Hub.Close()
		Shy.Monitor()
	end)
	monitor:SetPoint("TOPLEFT", wrong, "BOTTOMLEFT", 0, -10)
	Help(monitor, "Task manager", "What each addon costs your game: frame time, memory and errors, down to the exact piece of code behind a number.")
	Shy.HubTurn()
	local last = monitor
	if Shy.Errors then
		local E = Shy.Errors
		local report = UI.Button(page, "Errors caught", 130, function()
			Hub.Close()
			E.Open()
		end)
		report:SetPoint("LEFT", last, "RIGHT", 10, 0)
		last = report
		Shy.HubTurn()
	end
	local ping = UI.Button(page, "Version check", 130, function() Shy.Ping() end)
	ping:SetPoint("LEFT", last, "RIGHT", 10, 0)
	Help(ping, "Version check", "Asks your raid, party or guild which of these addons they run.")
	Shy.HubTurn()

	local cmds = Shy.HubHead(page, monitor, "Commands")
	Shy.HubTurn()
	-- The window's own first: one way in, a page by its name, an addon by its name, anything else looked for.
	local pages = {}
	for _, room in ipairs(Hub.Rooms()) do
		if room.key ~= "home" then pages[#pages + 1] = room.label:lower() end
	end
	local lines = {
		"|cffffd200/shy|r  open this window",
		"|cffffd200/shy cast bar|r  find anything: a setting, a feature, a page",
		"|cffffd200/set cast bar|r  the same search, shorter",
		"|cffffd200/shy theme|r  open a page by its name",
		"|cffffd200/shy bags|r  an addon's settings, by its name",
	}
	for _, command in ipairs(listed) do
		if not command.addon then lines[#lines + 1] = "|cffffd200/shy " .. command.word .. "|r  " .. command.help end
	end
	-- Two columns: the list is long and each line short. One on a page narrower than it is made at: none is cut.
	local columns = page.width < W.PAGE and 1 or 2
	local half = math.ceil(#lines / columns)
	local wide = columns == 1 and page.width or page.width / 2 - 10
	local left = UI.Text(page, table.concat(lines, "\n", 1, half), UI.TYPE.body)
	left:SetSpacing(4)
	left:SetPoint("TOPLEFT", cmds, "BOTTOMLEFT", 0, -10)
	left:SetWidth(wide)
	left:SetWordWrap(false)
	if columns == 2 then
		Shy.HubTurn()
		local right = UI.Text(page, table.concat(lines, "\n", half + 1), UI.TYPE.body)
		right:SetSpacing(4)
		right:SetPoint("TOPLEFT", cmds, "BOTTOMLEFT", page.width / 2 + 10, -10)
		right:SetWidth(wide)
		right:SetWordWrap(false)
	end
	local more = UI.Text(page, ("The pages: %s. Each addon's own commands are listed with its settings."):format(table.concat(pages, ", ")),
		12, false, C.dim)
	more:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -14)
	more:SetWidth(page.width)
	more:SetWordWrap(true)
	return more
end

-- The core's own settings, in the Settings room with everyone's.
core:Settings({
	apply = function()
		if Shy.UpdateMinimapButton then Shy.UpdateMinimapButton() end
	end,
	{ key = "splash", label = "Login splash", desc = "Shows the logo for a few seconds when you log in." },
	{ label = "See the splash", button = "Show it", sub = true, run = function() B.ShowSplash() end },
	{ key = "minimap", label = "Minimap button", desc = "Click it to open this window. Right-click it for your addons." },
	{ key = "gather", label = "Gather addon buttons", sub = true, default = true, words = "minimap buttons tidy collect",
		get = function() return core.db.gather ~= false end,
		enabled = function() return core.db.minimap end,
		desc = "Tucks other addons' minimap buttons into this button's right-click menu." },
	{ label = "Game's error window", default = false, words = "lua errors popup bug",
		shown = function() return Shy.Errors ~= nil end,
		get = function() return Shy.Errors.Popup() end, set = function(v) Shy.Errors.SetPopup(v) end,
		desc = "Addon errors also open the game's error window. With this off, they only go to Errors caught." },
	{ key = "edgeArt", label = "Corners on the edge",
		words = "corner side ornament accent candy cane lights garland screen border overlap",
		shown = function() return UI.Meet ~= nil end,
		apply = function() if UI.Meet then UI.Meet.Again() end end,
		desc = "A piece on your screen's edge keeps its corner accents there. Off, they go, so nothing hangs past the edge." },
	{ key = "groupStyle", label = "Docked backgrounds", words = "join joined separate housing frame border pet bar group gap",
		items = { { value = "preset", text = "Preset's" }, { value = "joined", text = "Joined" }, { value = "separate", text = "Separate" } },
		shown = function() return Shy.Housings ~= nil end,
		apply = function() if Shy.Housings then Shy.Housings.Groups.Soon() end end,
		desc = "Bars docked beside each other share one frame, or each keeps its own." },

	-- How threat is read for you: one pick for the meter, the nameplates and a class's own warnings. Told here,
	-- once, and only while something of yours shows threat.
	{ section = "Threat", shown = function() return Shy.addons.Threat ~= nil or Shy.addons.Plates ~= nil or Shy.addons.Warrior ~= nil end },
	{ key = "threat.role", label = "You are", words = "tank dps healer role aggro",
		items = { { value = "auto", text = "By your role" }, { value = "tank", text = "The tank" }, { value = "dps", text = "Not the tank" } },
		get = function() return Shy.ThreatRolePick() end, set = function(v) Shy.SetThreatRole(v) end,
		-- (By your role: what that is read as right now.)
		says = function() return Shy.ThreatRolePick() == "auto" and Shy.RoleSays and Shy.RoleSays() or nil end,
		desc = "Whether a mob on you is good news or bad. It colors threat everywhere it shows." },
	-- (It sounds only while something reads the mobs: the threat meter, a class's own warning.)
	{ key = "threat.sound", label = "Aggro sound", words = "warning alarm pull",
		enabled = function()
			if Shy.Aggro and Shy.Aggro.Watched and Shy.Aggro.Watched() then return true end
			return false, "Nothing of yours is watching threat right now."
		end,
		get = function() return Shy.ThreatSound() end, set = function(v) Shy.SetThreatSound(v) end,
		desc = "Plays a warning when you pull aggro, or lose it while you tank." },
})
-- (Picked on the meter's menu or a nameplate's too: the list reads again.)
Shy:On("SHY_THREAT_ROLE", function() Settings.Refresh() end)
Shy:On("SHY_THREAT_SOUND", function() Settings.Refresh() end)

-- What the window's other rooms hold, so the search finds it and a click goes there.
do
	local Door = Settings.Door
	-- (Each room by its name. Settings is where what's found shows; the game's settings are found one by one.)
	for _, room in ipairs(ROOMS) do
		if room.key ~= "settings" and room.key ~= "game" then Door(room.key, room.label, room.says, room.words) end
	end
	Door("home", "Start over", "Pick Recommended or Everything again. You try it first, and one press puts it back.",
		"setup wizard walk through again reset preset recommended everything")
	Door("home", "Back to the game's UI", "Turn everything of ours off for this character and put the game's own back.",
		"uninstall remove disable leave default blizzard off")
	Door("theme", "Ready-made themes", "Pick a whole look in one click.", "preset look style skin")
	Door("theme", "Your color", "The accent color, or a blend of several.", "accent hue saturation lightness class color gradient")
	Door("theme", "Text", "The font and its shadow.", "font typeface shadow outline")
	Door("theme", "Icons", "Their frames and wells.", "icon frame finish well slot border")
	Door("theme", "Bar fill", "How health and power bars are filled.", "texture statusbar")
	Door("theme", "Your health color", "What color your own health bar is.", "health bar class color")
	Door("theme", "Background", "How see-through the ground behind your windows and panels is.",
		"opacity transparency alpha strength window content")
	Door("screen", "Size", "How big everything is.", "ui scale zoom bigger smaller")
	Door("screen", "Edit Mode", "Move anything on your screen.", "edit mode layout position unlock drag arrange", "Edit Mode")
	Door("keys", "Your keys", "Your class's abilities on your keys.", "keybinds hotkeys bindings action bars")
	Door("profiles", "Profile", "Which settings this character uses, and copies of them.", "profile character global copy delete create")
	Door("tools", "Task manager", "What each addon costs your game.", "performance fps memory cpu monitor")
	Door("tools", "Errors caught", "The addon errors kept so far.", "lua error bug report")
	Door("tools", "Version check", "Ask your group or guild who runs these addons.", "ping version")
end

local version = core.version and ("v" .. core.version) or nil
Shy.HubBrief("tools", function() return version end, true)

-- Version check: "PING" to the group; each copy whispers back its addon list.

local function MyAddons()
	local out = {}
	for _, a in ipairs(Shy.order) do
		if not Shy.Asleep(a) then out[#out + 1] = a.name .. " " .. (a.version or "?") end   -- (one turned off: not running)
	end
	return table.concat(out, ", ")
end

function Shy.Ping()
	local channel = Shy.GroupChannel()
	if not channel then
		core:Print("you're not in a group or guild, so there is nobody to ask.")
		return
	end
	core:Print("asking your " .. channel:lower() .. "...")
	core:SendComm("PING", channel)
end

function core:OnComm(msg, sender, channel)
	if Shy.IsMe(sender) then return end
	local cmd, body = msg:match("^(%u+)\t?(.*)$")
	if cmd == "PING" then
		self:SendComm("PONG\t" .. MyAddons(), "WHISPER", sender)
	elseif cmd == "PONG" then
		self:Print("|cffffffff" .. Ambiguate(sender, "short") .. "|r runs " .. body)
	end
end

-- Login splash and /shy

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_ENTERING_WORLD")
login:SetScript("OnEvent", function(self, _, isInitialLogin)
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	if isInitialLogin == false or not core.db.splash then return end   -- not on /reload
	C_Timer.After(1.5, B.ShowSplash)
end)

-- (Open, it closes the way its key does: what you haven't saved is asked about first.)
local function Layout()
	if Shy.HUD.IsUnlocked() then Shy.HUD.Toggle() else Shy.HUD.SetUnlocked(true) end
end
Shy.Command("splash", "show the splash", function() B.ShowSplash() end)
Shy.Command("ping", "ask your group or guild who runs these addons", function() Shy.Ping() end)
-- (For finding faults: how the pieces in sight meet. Not listed.)
Shy.Command("joins", nil, function() UI.ShowCopyBox("Joins", UI.Meet.Report()) end)
Shy.Command("minimap", "show or hide the minimap button", function()
	core.db.minimap = not core.db.minimap
	Shy.UpdateMinimapButton()
	if win.open then Show() end
end)
Shy.Command("edit", "move anything on your screen", Layout)
Shy.Command("layout", nil, Layout)
Shy.Command("move", nil, Layout)

-- For testing out of a fight: the game's limits on addons (secret values and all) forced on, one setting
-- per kind of limit, each by the name of its kind in Enum.AddOnRestrictionType. Not listed in the window.
-- A client may lack any of them, or refuse to have it set: the copy box says which.
local FORCED = { Combat = "addonCombatRestrictionsForced", Encounter = "addonEncounterRestrictionsForced",
	ChallengeMode = "addonChallengeModeRestrictionsForced", PvPMatch = "addonPvPMatchRestrictionsForced",
	Map = "addonMapRestrictionsForced", Chat = "addonChatRestrictionsForced" }
local FORCED_ORDER = { "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map", "Chat" }

function Shy.Secrets(on)
	local lines, have, took = {}, 0, 0
	for _, kind in ipairs(FORCED_ORDER) do
		local setting = FORCED[kind]
		local line
		if C_CVar.GetCVar(setting) == nil then
			line = setting .. ": not in this client"
		else
			have = have + 1
			if on ~= nil then C_CVar.SetCVar(setting, on and "1" or "0") end
			local now = C_CVar.GetCVar(setting)
			if on ~= nil and now == (on and "1" or "0") then took = took + 1 end
			line = setting .. " = " .. tostring(now)
		end
		local active = C_RestrictedActions.IsAddOnRestrictionActive(Enum.AddOnRestrictionType[kind])
		line = line .. "; " .. kind .. " limits " .. (issecretvalue(active) and "secret" or (active and "active" or "not active"))
		lines[#lines + 1] = line
	end
	local head = on == nil and "Addon limits forced" or ("Addon limits forced %s: %d of %d settings took it, %d not in this client.")
		:format(on and "on" or "off", took, have, #FORCED_ORDER - have)
	table.insert(lines, 1, head)
	table.insert(lines, 2, "")
	local text = table.concat(lines, "\n")
	UI.ShowCopyBox(B.FAMILY .. ": addon limits", text)
	return text
end
Shy.Command("secrets", nil, function() Shy.Secrets() end)
Shy.Command("secrets on", nil, function() Shy.Secrets(true) end)
Shy.Command("secrets off", nil, function() Shy.Secrets(false) end)

-- The task manager (ShyMonitor, loaded when first asked for): what every addon costs the game, from all
-- of them down to the one handler behind a number. `view` and `key` are its ("addons", "addon" with a
-- name, "errors"); nothing given opens it at all addons.
local function MonitorLoaded()
	local addon = Shy.addons.Monitor
	if not addon then
		local loaded, why = C_AddOns.LoadAddOn("ShyMonitor")
		addon = Shy.addons.Monitor
		if not (loaded and addon) then
			Shy.core:Print("the task manager could not load" .. (why and (": " .. tostring(why):lower()) or "."))
			return nil
		end
	end
	return addon
end
function Shy.Monitor(view, key)
	local addon = MonitorLoaded()
	if not addon then return false end
	addon:Open(view, key)
	return true
end

-- Plugins of the task manager: rooms another addon adds to its window, down a rail at its left. A plugin registers
-- here, not with the monitor, so it doesn't matter which loads first. The monitor reads the list as it loads and
-- hears later ones on the bus (SHY_MONITOR_PLUGIN). With none, the window is the plain task manager.
--   Shy.MonitorPlugin(def)   def: { id, addon, rooms = { ... }, views = { ... } } (ShyMonitor's Rooms.lua reads it).
--                            The same id again replaces the one before
--   Shy.MonitorPlugins()     the list, in the order they came
local monitorPlugins = {}
function Shy.MonitorPlugin(def)
	if type(def) ~= "table" or not def.id then return end
	local at = #monitorPlugins + 1
	for i, each in ipairs(monitorPlugins) do
		if each.id == def.id then at = i end
	end
	monitorPlugins[at] = def
	Shy:Fire("SHY_MONITOR_PLUGIN", def)
end
function Shy.MonitorPlugins() return monitorPlugins end

-- Lines another addon adds to a place's right-click menu (a row of the quest card, a pin on the map). The menus that
-- show a place call Write after their own rows. With nothing added it writes nothing and the menus stay as they are.
--   Shy.PlaceLines.Add(id, fn)       fn(root, place) writes its rows. The same id again replaces it
--   Shy.PlaceLines.Write(root, place) every addon's rows after a divider: true when any wrote one
--   Shy.PlaceLines.Any()             whether anything is added
-- place: { map, x, y (shares of the map), title, npc (a creature's id), quest }
local placeLines = { list = {} }
Shy.PlaceLines = placeLines
function placeLines.Add(id, fn)
	local list = placeLines.list
	for _, each in ipairs(list) do
		if each.id == id then
			each.fn = fn
			return
		end
	end
	list[#list + 1] = { id = id, fn = fn }
end
function placeLines.Any() return #placeLines.list > 0 end
function placeLines.Write(root, place)
	local list = placeLines.list
	if #list == 0 or not (root and place and place.map and place.x and place.y) then return false end
	root:CreateDivider()
	for _, each in ipairs(list) do
		local ok, err = pcall(each.fn, root, place)
		if not ok then geterrorhandler()(err) end
	end
	return true
end
-- /shy monitor: its window, opened or closed. With an addon's name, at that addon; "errors", the errors caught.
Shy.Command("monitor", "what each addon costs your game", function(rest)
	local addon = MonitorLoaded()
	if not addon then return end
	if addon.Ask then addon:Ask(rest) else addon:Open() end
end)
-- The census (Core.lua): the scripts no clock times, timed for the task manager, for one session. Asked for, it
-- runs after this reload and is off again at the next; asked while it runs, the reload ends it.
-- (For finding faults. Not listed.)
Shy.Command("census", nil, function()
	local on = not Shy.Census()
	Shy.SetCensus(on)
	Shy.Reload(on and "The task manager will list every script with no clock of its own, until you next reload." or "The task manager goes back to its own clocks.")
end)

-- What is drawn under the mouse: every texture shown there, its name, its layer, its art and where its top and bottom
-- stand, at most UNDER.MOST.
-- A frame the game forbids is passed by; one that errors is too. (For finding faults. Not listed.)
local UNDER = { MOST = 30 }
Shy.Command("under", nil, function()
	local x, y = GetCursorPosition()
	local found = 0
	local function Look(frame)
		for _, region in ipairs({ frame:GetRegions() }) do
			-- (A secret answer, as an aura's button gives in a fight: passed by.)
			local shown, alpha = region:IsVisible(), region:GetAlpha()
			if found < UNDER.MOST and region:IsObjectType("Texture") and not issecretvalue(shown) and shown
				and not issecretvalue(alpha) and alpha > 0 then
				local s = region:GetEffectiveScale()
				local l, b, w, h = region:GetRect()
				if l and not (issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) or issecretvalue(s))
					and x >= l * s and x <= (l + w) * s and y >= b * s and y <= (b + h) * s then
					found = found + 1
					print(region:GetDebugName(), region:GetDrawLayer(), region:GetAtlas() or region:GetTexture(),
						("top %.1f, bottom %.1f"):format(b + h, b))
				end
			end
		end
	end
	local frame = EnumerateFrames()
	while frame do
		local shown = not frame:IsForbidden() and frame:IsVisible()
		if not issecretvalue(shown) and shown then pcall(Look, frame) end
		frame = EnumerateFrames(frame)
	end
	print(("%d under the mouse"):format(found))
end)

-- /shy: a command and what was typed after it, a room or an addon by its name, anything else looked for in the
-- settings; nothing typed, the window where it was.
local function Words(typed)
	local words, ends = {}, {}
	for word, stop in typed:gmatch("(%S+)()") do
		words[#words + 1], ends[#ends + 1] = word:lower(), stop
	end
	return words, ends
end

local function AddonNamed(word)
	for _, a in ipairs(Shy.order) do
		if not a.internal and a.suffix:lower() == word then return a end
	end
end

function Hub.Run(input)
	local typed = strtrim(input or "")
	local words, ends = Words(typed)
	for k = #words, 1, -1 do
		local command = commands[table.concat(words, " ", 1, k)]
		local rest = command and strtrim(typed:sub(ends[k]))
		if command and not (command.bare and rest ~= "") then
			-- (A part turned off with no reload does nothing it's asked: it says so instead.)
			local a = command.addon
			if a and Shy.Asleep(a) then
				local title = C_AddOns.GetAddOnMetadata(a.name, "X-Shy-Feature") or a.name
				Shy.core:Print(("%s is off. Turn it on in /shy to use that."):format(title))
				return
			end
			command.fn(rest)
			return
		end
	end
	local word = words[1]
	local room = word and ROOM[ALIAS[word] or word]
	if not word then
		Hub.Open()
	elseif #words == 1 and room and Filled(room) then
		Hub.Open(room.key)
	elseif #words == 1 and AddonNamed(word) then
		Hub.Open(AddonNamed(word))
	else
		Hub.Find(typed)
	end
end

SLASH_SHY1 = "/shy"
SlashCmdList.SHY = function(input) Hub.Run(input) end

-- /set: the field, with what was typed after it. (/shy settings <words> does the same; not listed, Settings is a page.)
local function Set(rest)
	Hub.Find(rest or "")
end
Shy.Command("settings", nil, Set)
SLASH_SHYSET1 = "/set"
SlashCmdList.SHYSET = function(input) Set(strtrim(input or "")) end
