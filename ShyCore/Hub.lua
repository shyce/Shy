-- The hub: the /shy window. A rail of rooms on the left, the open room next to it, and a search field above the rail.
-- Also here: addons' settings lists and commands, the login splash and the version check.
--
-- Before setup is finished, Hub.Open starts the setup walk (Setup.lua) in this window, or its invitation. The walk
-- uses the window as a `guest`: same rail, different pages, and Finish, Back and Next in a footer.
--
--   Shy.Hub.Open(room, here)    room: "home", "theme", "screen", "play", "keys", "game", "settings", "profiles",
--                               "tools", "thanks", an addon object for its settings, or nil for the last room.
--                               here = true: never the setup walk or its invitation
--   Shy.Hub.Find(words)         searches for `words`, with the cursor in the field
--   Shy.Hub.Keeps(text, loud)   the header line about when changes are saved. nil: the normal one. loud: in gold
--   Shy.Hub.Close(), Shy.Hub.IsOpen()
--   Bus: SHY_HUB_CLOSED         the window closed. Not fired while a guest has it
--   Shy.HubSection(room, build, order, tab)   adds a section to a room. Lowest `order` first, default 50. tab: its tab
--                               in a tabbed room, see Tabbed.
--                               build(page, top) places it under `top` with Shy.HubHead or Shy.HubPlace. Returns its
--                               last frame and a refresh function, or nil. page.width is the width to fill. Called when
--                               the room is first shown, and again for each new width
--   Shy.HubHead(page, top, text)       a section's heading. Returns its frame. Also listed under the room on the rail
--   Shy.HubFold(page, top, text, opts) a heading that folds its section, see below
--   Shy.HubPlace(page, frame, top)     places a section that has no heading
--   Shy.HubPad(room, build)     a room's page in gamepad mode, see below
--   Shy.HubAsk(page, ask), Shy.HubBar(room, fn)   the question bar at the bottom of the window, see below
--   Shy.HubBrief(room, fn, told)   fn() returns the few words under a room's name on the rail. Called when the window
--                               opens and when they're stale. told = true: only Shy.HubBriefStale(room) makes them stale.
--                               Otherwise clicks and CVar changes do too
--   Shy.HubBriefStale(room)     calls it again next frame. No room: every room without `told`
--   Shy.HubWarm(fn, first, room)   spreads work over frames while the window is open. fn(deadline) returns true when
--                               done. first = true: needed by the open room now. Otherwise it waits until the open room
--                               is finished, the window has rested, and `room` (default: the one being built) is open or
--                               pointed at on the rail
--   Shy.HubAhead(room)          builds a room in advance the same way
--   Shy.HubTurn()               call it between rows in a section's build, so the rest can wait for the next frame
--   Shy.Command(word, help, fn)    /shy <word>. fn(rest) gets the text after it. `word` can be several words, and the
--                               longest match runs. Without `help` it isn't listed
--   T:Command(word, help, fn)   /shy <addon> <word>. word = "": /shy <addon>, instead of opening its settings
--   T:Settings(list)            adds to an addon's settings, see Settings.lua
--   T:OpenOptions()             opens them
--
--   Shy.Hub.Lend(guest)         gives the window to a guest. Returns the window: box.rail, box.scroll, box.content (put
--                               pages at x = Shy.Hub.IN) and box.foot. The guest sets the rail's words, lines and checks.
--     guest = {
--       words, name          shown after the title, as in "ShyUI Setup"
--       Go(room)             a room was picked. Return true if the guest shows a page, false for the hub's
--       Aside()              the hub's page is about to show: hide yours
--       Kid(room, kid)       a line under a room was clicked
--       Lay(sizing)          the size changed, see Shy.Hub.Size. sizing: called every frame while a corner is dragged
--       Close(), Leave()     the close button was clicked, or Hub.Open was called with `here`
--       Hidden(box)          the window was hidden by Esc or the game
--       Away()               true while the guest wants it hidden but still open
--     }
--   Shy.Hub.Lent()              the guest, or nil
--   Shy.Hub.Theirs()            call it when the guest shows its page again after a hub page
--   Shy.Hub.Retell(guest)       updates the guest's title and the rail's rooms
--   Shy.Hub.Return(shut, spot)  takes the window back. shut: closes it. spot: from Hub.Spot, where to go
--   Shy.Hub.Size()              the page's width (500 to 1600) and the room's height
--   Shy.Hub.Short()             true if the window is short, so pages can leave out what they don't need
--   Shy.Hub.Band(parent, width)    the strip with your character's face and name. band:Tell(setup) fills it. setup: with
--                               a gold edge. Its text is band.who and band.what
--   Shy.Hub.Tile(parent, width)    a button with b.icon, b.name and b.line. Shy.Hub.HOME has its sizes
--   Shy.Hub.Caption(parent, width, text)   a small heading with a line after it
local Shy = Shy
local B, UI, Theme = Shy.Brand, Shy.UI, Shy.Theme
local Addon, core = Shy.AddonPrototype, Shy.core
local C = UI.colors
local max = math.max

local Hub = {}
Shy.Hub = Hub

-- The page in the game's Options, with a button that opens the window.
local door = CreateFrame("Frame")
door:Hide()
local function DoorName()
	return B.Icon(core.mark, 16) .. " " .. B.Name()
end
Shy.category = Settings.RegisterCanvasLayoutCategory(door, DoorName())
Settings.RegisterAddOnCategory(Shy.category)
-- The name has the accent color in it.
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

-- Sizes and times. From the left: EDGE, the rail (RAIL, or SLIM), PAD, the page, the scroll bar (SCROLL), RIGHT.
--   IN         how far the page is from the scroll area's left edge
--   PAGE, PAGE_H    the page's normal size. NARROW, SHORT: the smallest. MOST: the widest, also the setup pages' width
--   STEP       page widths are rounded down to this. A room is built and kept for each width, so there should be few
--   BRIEF      below this height a room's heading is hidden (Hub.Short)
--   FIND       the search field's height, FIND_IN from the rail's sides and FIND_UNDER above its first row
--   KEEPS      gap between the header's line and its buttons. MODE: between the title and the guest's words
--   WALK       the guest footer's height. UNDER: the gap above it. STICK: the gap above a question bar
--   CREDIT     height of the license under the rail
--   GLIDE      seconds to scroll to a section. AIR: the gap left above its heading
--   SOON, SETTLED    seconds after a click when the room is measured again
--   WARM       ms per frame for spread-out work. START: ms into a frame when a section built in advance can still begin
--   REST       seconds before anything is built in advance, so a quick look only pays for the room it opens
local W = { EDGE = 2, RAIL = 220, PAD = 28, IN = 24, PAGE = 700, SCROLL = 14, RIGHT = 6, TOP = 16, FOOT = 14, PAGE_H = 580,
	FADE = UI.MOTION.fade, SOON = 0.05, SETTLED = 0.5, GLIDE = 0.28, AIR = 10, MOST = 1600,
	WALK = 46, UNDER = 12, STEP = 10, STICK = 12, MODE = 6, FIND = 26, FIND_IN = 10, FIND_UNDER = 8, KEEPS = 16,
	TABS = 30, TABS_UNDER = 18, TABS_TEXT = UI.ROOM_TABS, WARM = 2, START = 0.5, REST = 0.5,
	SLIM = 152, NARROW = 500, SHORT = 440, BRIEF = 520, CREDIT = 50 }
W.HEADER = UI.HEAD.main.line + UI.LINE
W.OVER = W.FIND_IN + W.FIND + W.FIND_UNDER   -- height above the rail's rows
W.WIDTH =W.EDGE + W.RAIL + W.PAD + W.PAGE + W.SCROLL + W.RIGHT
W.HEIGHT = W.HEADER + W.TOP + W.PAGE_H + W.FOOT
-- The window's smallest { width, height } and largest { width }. PlaceEdge adds a look's frame to the widths.
W.LESS = W.RAIL - W.SLIM + W.PAGE - W.NARROW   -- how much narrower than normal it can be
W.LEAST, W.MOST_W = { W.WIDTH - W.LESS, W.HEIGHT - W.PAGE_H + W.SHORT }, { W.WIDTH - W.PAGE + W.MOST }

-- The rooms, in the rail's order.
--   ask, lead   the page's heading and the line under it. Strings, or functions called when the room shows
--   large       a larger heading, without the line under it. gold: its glyph on the rail is gold
--   says        description for the search. words: extra search words
--   tabbed      its sections are under tabs, see Tabbed
--   owned       filled by the addon with this suffix (true: by another ShyCore file). Hidden while that's missing or off
--   idle        with `owned`: the page while the addon is off, with a button to turn it on. sub: its words on the rail
--   pad         the page in gamepad mode: Shy.HubPad's, or else `lines`. sub: its words on the rail
local ROOMS = {
	{ key = "home", label = "Home", glyph = "home", says = "How much is on. Turn each feature on or off.",
		words = "start overview summary features addons modules parts enable disable turn on off recommended everything" },
	{ key = "theme", label = "Theme", glyph = "star", ask = "Theme",
		lead = "Pick a ready-made theme, or change the parts you want. You'll see it on your screen right away.",
		says = "How everything looks.", words = "look color font style skin" },
	-- Keyboard and gamepad have separate layouts, so once a gamepad was used the page says which one this is.
	{ key = "screen", label = "Screen", glyph = "window", tabbed = true,
		ask = function() return Shy.PadScreen and Shy.PadScreen.Known() and "Your keys and mouse screen" or "Your screen" end,
		lead = function()
			if Shy.PadScreen and Shy.PadScreen.Known() then
				return "Pick a layout and see it at once. One press takes you back. Your gamepad screen is kept apart."
			end
			return "Pick a layout. You'll see it on your screen right away, and one press takes you back."
		end,
		says = "How big things are, and where they go.", words = "console layout size scale move position bars",
		pad = { ask = "Your gamepad screen", sub = "Gamepad",
			lead = "Pick where your frames go. Yours takes you back. Your keys and mouse screen is kept apart.",
			lines = { "Layouts and sizes are for keys and mouse. They're kept as you left them.",
				"They come back once your gamepad is unplugged." } } },
	{ key = "play", label = "Play", glyph = "book", ask = "How you play",
		lead = "Pick how you take and turn in quests, and how much of the UI you see while you play.",
		says = "Your build, your quests, and how much UI you see.", words = "talents build quests immersion" },
	{ key = "keys", label = "Keys", glyph = "action", owned = "Keys", ask = "Keys",
		lead = "Your class's abilities on your keys. Change any of them here. Nothing changes until you save.",
		says = "Your abilities on your keys.", words = "keybinds hotkeys bindings",
		idle = { lead = "Key layout is off. Turn it on to set up your keys here.", sub = "Off", button = "Turn on %s",
			lines = { "One key for every ability, laid out once for every level.",
				"You see every change before it happens. One press puts yours back." },
			warn = "This changes your key binds, macros and action bars." } },
	{ key = "game", label = "Game", glyph = "log", ask = "Game settings",
		lead = "Tick one and it changes right away. Untick it and you get back what you had. They're all in the game's options too.",
		says = "Game settings worth changing.", words = "game options interface" },
	{ key = "settings", label = "Settings", glyph = "options", owned = true, says = "Every setting, by addon.", words = "options config" },
	{ key = "profiles", label = "Profile", glyph = "group", ask = "Profiles",
		lead = "A profile saves all your addon settings and your layout. Characters on the same profile share them.",
		says = "Which settings this character uses.", words = "profile character copy" },
	{ key = "tools", label = "Tools", glyph = "use", ask = "Tools",
		lead = "Help for when something goes wrong, and every command.",
		says = "Help when something's wrong, and every command.", words = "help errors commands broken" },
	-- Filled by Thanks.lua and Credits.lua.
	{ key = "thanks", label = "Thanks", glyph = Shy.MEDIA .. "GlyphHeart", gold = true, large = true,
		ask = "The people behind " .. B.FAMILY,
		lead = B.FAMILY .. " is free, and it's going to stay free. These are the people who help me make it.",
		says = "The patrons and players who help, and the work of others we use.",
		words = "patrons supporters credits sources licenses discord bug reports suggestions ideas" },
}
local ROOM = {}
for _, room in ipairs(ROOMS) do ROOM[room.key] = room end
Hub.KEYS_WARN = ROOM.keys.idle.warn   -- the red warning shown wherever key layout is offered
-- If a room should show its `idle` page now, returns its addon's folder name.
local function Idle(room)
	if not (room and room.idle) or Shy.addons[room.owned] then return nil end
	return B.STEM .. room.owned
end
-- The words under that room on the rail, or nil if its addon is on.
function Hub.IdleWord(key)
	local room = ROOM[key]
	return Idle(room) and room.idle.sub or nil
end
-- Other names you can type for a room.
local ALIAS = { profile = "profiles", options = "settings", help = "tools", features = "home", parts = "home", setup = "home",
	credits = "thanks", patrons = "thanks" }

-- The window's state, by room key where it's a table:
--   at          the open room
--   pages       the page in use for each room
--   kept        every page built for a room, by its Mold. Frames can't be destroyed, so they're reused
--   parts       the open tab or part
--   pageW, pageH    the page's size
--   guest       who has the window, see Hub.Lend. ours: a hub page is showing although a guest has it
local win = { open = false, at = "home", pages = {}, kept = {}, parts = {}, pageH = W.PAGE_H, pageW = W.PAGE }
-- True if a room should show its `pad` page now.
local function Padded(room)
	return room ~= nil and room.pad ~= nil and Shy.PadScreen ~= nil and Shy.PadScreen.On()
end
-- Which page a room needs now: a number (the width) for the normal one, a string for the idle or gamepad one.
local function Mold(key)
	if Idle(ROOM[key]) then return win.pageW .. " idle" end
	if Padded(ROOM[key]) then return win.pageW .. " pad" end
	return win.pageW
end
-- True while the guest's page is showing.
local function Theirs() return win.guest ~= nil and not win.ours end

-- The rail's x: past the look's frame, and at least EDGE.
local function Edge()
	return max(W.EDGE, win.box and (UI.BodyFlush(win.box)) or 0)
end
-- The width of the look's frame on the right.
local function EdgeRight()
	if not win.box then return 0 end
	local _, right = UI.BodyFlush(win.box)
	return right
end
local function RailW() return win.slim and W.SLIM or W.RAIL end

local function Help(frame, title, text)
	frame:HookScript("OnEnter", function(self) UI.Tip(self, title, text) end)
	frame:HookScript("OnLeave", function(self) UI.TipHide(self) end)
end
-- warmers and aheads: Shy.HubWarm's work for now, and for later as { fn, room }.
local sections, briefs, warmers, aheads = {}, {}, {}, {}
local commands, listed = {}, {}
local Build = {}
-- A room with an idle page has words on the rail before its addon loads.
for _, room in ipairs(ROOMS) do
	if room.idle then briefs[room.key] = {} end
end

-- Sets a room's page for gamepad mode. Only for rooms with `pad` in ROOMS.
-- build(page, top) returns a frame `page.width` wide, and a refresh function called whenever the room shows. nil: the
-- room shows its `pad.lines` instead.
local pads = {}
function Shy.HubPad(room, build)
	pads[room] = build
end

function Shy.HubSection(room, build, order, tab)
	sections[room] = sections[room] or {}
	local list = sections[room]
	list[#list + 1] = { build = build, order = order or 50, at = #list + 1, tab = tab }
end

local stale, untold = {}, {}   -- rooms to ask again, and rooms with a brief that was added without `told`
function Shy.HubBrief(room, fn, told)
	briefs[room] = briefs[room] or {}
	table.insert(briefs[room], fn)
	if not told then untold[room] = true end
	stale[room] = true
end

-- fn(deadline) works until debugprofilestop() passes `deadline`, and returns true when it's all done. See the top of
-- the file for `first` and `room`.
function Shy.HubWarm(fn, first, room)
	if first then
		table.insert(warmers, 1, fn)
	else
		aheads[#aheads + 1] = { fn = fn, room = room or win.making }
	end
	if Hub.IsOpen and Hub.IsOpen() and win.driver then win.driver:Wake() end
end

-- The next job from `aheads`: first for the room pointed at on the rail, then the open room, then those without a room.
-- nil if there are only jobs for other rooms.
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

-- Runs a section's build or refresh, timed under `name`. Like a pcall, an error is reported and doesn't stop the caller.
-- It's a coroutine because Shy.HubTurn has to yield from inside it, which a pcall doesn't allow.
-- Returns ok and the first two results.
local turning   -- the coroutine running now
local function Built(name, fn, ...)
	local co, was = coroutine.create(fn), turning
	turning = co
	local from = debugprofilestop()
	local ok, a, b = coroutine.resume(co, ...)
	while ok and coroutine.status(co) == "suspended" do
		-- HubTurn only yields inside a job, so this yields the job's coroutine too.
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

-- Pauses a section's build until the next frame if this one's time is used up. Call it directly from the build, not from
-- a script handler or under a pcall, where Lua can't yield. Does nothing outside a build.
function Shy.HubTurn()
	if turning and win.due and debugprofilestop() > win.due and coroutine.running() == turning then coroutine.yield() end
end

-- bare: the word only runs when nothing follows it. With more words after it, they're searched for instead.
function Shy.Command(word, help, fn, addon, bare)
	-- An addon can replace a command it registered, but not another addon's.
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

-- The listed commands: { word, help, addon }.
function Hub.Commands() return listed end

function Addon:Command(word, help, fn)
	local name = self.suffix:lower()
	if word == "" then
		Shy.Command(name, help, fn, self, true)
	else
		Shy.Command(name .. " " .. word, help, fn, self)
	end
end

-- The registered settings. They're kept here so addons can add them before Settings.lua has loaded.
--   told[suffix] = { addon, entries, apply, reset }. order: the same tables in the order they came
--   doors: Settings.Door's. stamp: goes up with every change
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
	Shy.HubBriefStale("settings")   -- it shows how many there are
end

-- Returns the "Position" setting for an addon with something on screen: a button that opens Edit Mode with its piece
-- selected.
--   desc: the setting's description. piece: the id of the piece to select, by default the addon's first on screen
function Settings.Layout(desc, piece)
	local addon = Shy.AddonOf(2)   -- the calling addon
	return { id = "position", label = "Position", button = "Edit Mode", words = "move place drag unlock size where",
		desc = desc or "Move and size it on your screen.", run = function()
			Hub.Close()
			Shy.HUD.OpenFor(addon, piece)
		end,
		-- Windows you drag by the header aren't in Edit Mode.
		shown = function() return Shy.HUD.Arranges(addon) end }
end

-- Makes something in another room findable in the search. Clicking the result opens that room.
--   words: extra search words. head: the heading to scroll to
function Settings.Door(room, label, desc, words, head)
	Settings.doors[#Settings.doors + 1] = { room = room, label = label, desc = desc, words = words, head = head }
	Settings.stamp = Settings.stamp + 1
end

function Hub.Caption(parent, width, text)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, 14)
	local words = UI.Text(f, text:upper(), UI.TYPE.note, true, C.dim)
	UI.HeadInk(words, "header", C.dim)   -- some looks set a color for this
	words:SetPoint("LEFT")
	local rule = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(rule, C.border, UI.RULE.faint)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", words, "RIGHT", 10, 0)
	rule:SetPoint("RIGHT")
	f.words, f.rule = words, rule
	return f
end

-- Places a section's heading under `top` and returns its frame. label: its text on the rail, if different.
-- On a `paged` page, where each section is shown alone, it's a page title with `sentence` under it.
function Shy.HubHead(page, top, text, sentence, label)
	local f
	if page.bare then
		-- The only section in its tab. The tab has the name, so this is just an empty anchor.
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

-- Frames whose own height is right, so measuring a room doesn't have to look inside them.
local holds = setmetatable({}, { __mode = "k" })
function Shy.HubSized(frame)
	if frame then holds[frame] = true end
end

local folded = {}   -- "room/text" -> true if it's OPEN, false if folded. Kept until you log out or reload
-- Sets every fold's holder to the height of its content, or 1 while folded.
local function Holds(page)
	local K = UI.FOLD_HEAD
	for _, head in ipairs(page.folds or {}) do
		local held, holder = head.held, head.holder
		if held then
			if held:IsShown() ~= head.open then held:SetShown(head.open) end
			local tall = head.open and K.under + held:GetHeight() + K.after or 1
			if math.abs(holder:GetHeight() - tall) >= 0.5 then holder:SetHeight(tall) end
			head:Spine(head.open and K.under + held:GetHeight() or 0)   -- the line down the side of the content
		end
	end
end

-- Adds a heading that folds its section. A section shown alone (one per tab, or a paged page) has no heading and can't
-- be folded.
--   opts.open: true to start open. opts.label: its text on the rail. opts.onFold(open): called after a click
-- Returns head and holder. Create the content in `holder`, pass it to head:Hold(frame), and return `holder` from the
-- section's build. Call Shy.Hub.Grew() when the content's height changes. head.open is the current state.
function Shy.HubFold(page, top, text, opts)
	opts = opts or {}
	local K = UI.FOLD_HEAD
	-- In a tabbed room `page` is the tab's frame, and page.room the room's page.
	local home = type(page.room) == "table" and page.room or page
	local key = tostring(home.room or "") .. "/" .. text
	if folded[key] == nil then folded[key] = opts.open == true end
	local f
	local holder = CreateFrame("Frame", nil, page)
	holder:SetSize(page.width, 1)
	-- The content can use the holder as its page.
	holder.shyFold, holder.width, holder.room = true, page.width, home
	local function Turn(open)
		folded[key] = open
		f:Lay(open)
		if opts.onFold then opts.onFold(open) end
		Holds(home)
		if open and f.held then UI.FadeIn(f.held, K.fade) end
		Hub.Grew()
	end
	if page.paged or page.bare then
		-- No heading. The frame still has UI.FoldHead's methods, which do nothing.
		f = CreateFrame("Frame", nil, page)
		f:SetSize(page.width, 1)
		f:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, top == page.origin and 0 or -24)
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
		-- The arrow is in the margin, so the heading lines up with its content. There's no gap between two folds.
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

-- Shows `frame` as a bar under the page, at the bottom of the window. The page gets shorter by the bar's height, so set
-- that first. frame:Inset(left, right, under), if it has one, gets the page's margins and how far its background should
-- reach below it. nil removes the bar.
function Shy.HubFoot(page, frame)
	-- Placed again only when the width changes.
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
		local _, right, bottom = UI.BodyFlush(win.box)
		frame:SetPoint("BOTTOMLEFT", win.body, "BOTTOMLEFT", Edge() + RailW(), W.FOOT)
		frame:SetPoint("BOTTOMRIGHT", win.body, "BOTTOMRIGHT", -right, W.FOOT)
		if frame.Inset then frame:Inset(W.PAD, W.RIGHT + W.SCROLL, max(0, W.FOOT - bottom)) end
		frame:SetFrameLevel(win.box:GetFrameLevel() + 20)
		frame:Show()
	end
	if Hub.IsOpen() then Hub.Refit() end
end

-- The question bar at the bottom of the window.
--   Shy.HubAsk(page, ask)   shows it for a page. nil removes it. ask = {
--     words, sub       the question, and the line under it. color: the question's color
--     yes, no          button labels. Without one, no button. onYes and onNo are called on click
--     yesOff = true    yes is dimmed. noOff = "why" does the same to no, and shows why
--     hold = true      blocks the other rooms and the search until it's answered. Closing still works
--     reload           function. While it returns true, yes also reloads the UI, and the hub reopens at the same place.
--                      onYes can return false to stop that
--     rest = true      this isn't a question, only information
--     lead             a frame shown left of the words, already sized. Hidden on pages narrower than asking.LEAD
--   }
--   Shy.Hub.Asking()        the bar while there's a question, or nil. It has words, sub, yes and no
--   Shy.HubBar(room, fn)    a bar that's always there, so the page doesn't move when a question comes. fn() returns the
--                           ask to show now, or nil for no bar
--   Shy.HubBarAgain(room)   calls fn again
-- AIR: a button's padding around its text. TIGHT: smaller buttons for pages narrower than `under`. told: room -> fn.
local asking = { TALL = 50, YES = 128, NO = 108, GAP = 8, SHADE = 14, LINES = 9, NUDGE = 0.22, WASH = 0.6, OVER = 30,
	AIR = 28, TIGHT = { under = 600, YES = 92, NO = 84 }, LEAD = 720, told = {} }

local function Held()
	return asking.ask ~= nil and asking.ask.hold == true and asking.bar:IsShown() and asking.page:IsVisible() and win.open == true
end

-- Highlights the yes button for a moment, to show what has to be answered first.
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

-- Dims and blocks the rail and the search while a question has `hold`.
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
	-- An opaque background, and a shadow above it over the page.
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
	-- Puts a secure reload button over yes while ask.reload returns true.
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
	-- See Shy.HubFoot.
	function bar:Inset(left, right, under)
		self.left, self.right = left, right
		self.base:SetPoint("BOTTOMRIGHT", 0, -under)
		self.floor:SetPoint("BOTTOMRIGHT", 0, -under)
		self:Seat()
	end
	-- Places the lead, the text and the buttons.
	function bar:Seat()
		local tight = win.pageW < asking.TIGHT.under and asking.TIGHT or asking
		self.yes:SetWidth(max(tight.YES, math.ceil(self.yes.text:GetUnboundedStringWidth() or 0) + asking.AIR))
		self.no:SetWidth(max(tight.NO, math.ceil(self.no.text:GetUnboundedStringWidth() or 0) + asking.AIR))
		self.yes:ClearAllPoints()
		self.yes:SetPoint("RIGHT", -self.right, 0)
		local first = self.no:IsShown() and self.no or self.yes:IsShown() and self.yes or nil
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
	-- A room has a separate page for each width, so the bar may be on the old one.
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

-- Updates the open room's HubBar. There's none on idle and gamepad pages, or while a guest has the window.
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
	asking.own = true   -- the bar came from a HubBar, so this function can remove it
	Shy.HubAsk(page, ask)
end
function Shy.HubBar(room, fn)
	asking.told[room] = fn
	Shy.HubBarAgain(room)
end
function Shy.HubBarAgain(room)
	if win.box and (win.at == room or asking.own) then asking.Tell() end
end

-- Lowest finds the bottom of the lowest thing on a page. It skips anything that ends at the page's bottom (`floor`),
-- or the page would keep growing. It also skips scroll areas, and secret values, which can't be compared.
local function Seen(thing)
	local shown = thing:IsShown()
	return not issecretvalue(shown) and shown
end

-- GetRegions() and GetChildren() are passed as varargs, so this makes no tables.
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
			-- Nothing shows below a frame that clips its children, and they may have a different scale.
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

-- The height for the open page, less the guest's footer or the question bar.
local function Room()
	if win.guest then return win.pageH + W.FOOT - W.UNDER - W.WALK end
	local page = win.pages and win.pages[win.at]
	local stick = page and page.stick and page.stick:IsShown() and (page.stick:GetHeight() + W.STICK) or 0
	return win.pageH - stick
end

-- A cheap check for whether a page has changed: adds up how far everything is from its top, two levels deep. Lowest looks
-- at every frame, which can take 50 ms on a big page, so it only runs again when this sum changes.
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

-- The headings to list on the rail: all but the hidden ones. On a paged or tabbed page every part but the open one is
-- hidden, so there all of them are listed.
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

-- Sets the open page's height to its content, and updates the scroll area and the headings on the rail.
--   whole = nil: only if something on the page moved. true: always, but measures again only if something moved.
--   "walk": always measures again
local function Measure(whole)
	local box, page = win.box, win.pages[win.at]
	if Theirs() or not page then return end
	Holds(page)
	-- A page with a scroll area is as tall as the window allows.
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
	-- The headings are only listed if there's something to scroll to. The 20 is the empty space added below the content.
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

-- Measures the open room again after W.SOON and after W.SETTLED seconds. Calling it again restarts both waits.
local function Stir()
	if not win.Settle then return end
	local now = GetTime()
	win.soon, win.settled = now + W.SOON, now + W.SETTLED
	C_Timer.After(W.SOON, win.Settle)
	C_Timer.After(W.SETTLED, win.Settle)
end

local briefed, saying = {}, {}   -- room -> its words on the rail, and a scratch list
-- Updates one room's words. Returns whether they changed.
local function Brief(key, list)
	local n = 0
	local idle = Idle(ROOM[key]) and ROOM[key].idle.sub or Padded(ROOM[key]) and ROOM[key].pad.sub
	if idle then
		if briefed[key] == idle then return false end
		briefed[key] = idle
		return true
	end
	for i, fn in ipairs(list) do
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
-- Updates the stale rooms' words. Returns every room's words (always the same table), and whether any changed.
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
local function AllStale()
	for key in pairs(briefs) do stale[key] = true end
end
-- Updates the stale words on the rail and measures the open room. measure = false: the caller measures it.
local Retell = Shy.Clocked("hub: the rail's words asked", function(measure)
	if not win.retelling then return end   -- already done this frame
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

-- Adds the time since `from` to the clock `name`. Returns the time now, to pass as the next `from`.
local function Lap(name, from)
	local now = debugprofilestop()
	Shy.Clock(name):Lap(now - from)
	return now
end

-- Builds the page of a room with `tabbed`: a tab for each different `tab` name given to Shy.HubSection, in the order of
-- their first sections. Each tab is built when it's first opened. The rail lists the tabs instead of headings.
-- The `page` a section gets is its tab's frame, which has:
--   width, origin, bare (true if the section is the tab's only one, so it needs no heading)
--   room     the room's page
--   strip    the tabs. above: how far their top is above the frame, to place something next to them
-- If a section sets page.Fit(self, height), its tab scrolls by itself: Fit gets the height under the tabs.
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
	-- Shows a tab by its key. Without one, the tab that was open last, or the first.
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
		self.scrollsItself = rawget(open.frame, "Fit") ~= nil or nil
		if tabs.selected ~= open.at then
			self.telling = true   -- so the tabs' click handler ignores this
			tabs:Select(open.at)
			self.telling = nil
		end
		if self.under and open.frame.Fit then open.frame:Fit(self.under) end
	end
	tabs = UI.Tabs(page, labels, function(i)
		if page.telling or not panes[i] then return end
		page:Part(panes[i].key)
		RunRefreshes(room.key, page, page.open.frame.refresh, nil, nil)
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
	-- height: the space under the page's heading.
	function page:Fit(height)
		self.under = height - W.TABS - W.TABS_UNDER
		if self.open and self.open.frame.Fit then self.open.frame:Fit(self.under) end
	end
	-- Only the open tab is refreshed.
	page.refresh[1] = function()
		for _, fresh in ipairs(page.open and page.open.frame.refresh or {}) do fresh() end
	end
	page.read[1] = ("hub: %s, the open tab read again"):format(room.key)
	page:Part()
end

-- Call before each section of a job. Yields if this frame's time is used up. A room built in advance gets at most one
-- section per frame, begun within W.START ms, because a section without Shy.HubTurn can take the whole frame.
local function Due(job)
	local now = debugprofilestop()
	if win.due and (now > win.due or job.ahead and (job.began == win.turn or now - (win.turnFrom or now) > W.START)) then
		coroutine.yield()
	end
	job.began = win.turn
end
-- Call at the start of each frame's work.
local function Turn()
	win.turn, win.turnFrom = (win.turn or 0) + 1, debugprofilestop()
end

-- The page of a room whose addon is off, see `idle` in ROOMS. The button does the same as the switch on Home, so during
-- setup it's undone if you don't finish.
-- MARK: the icon's size. GAP: between it and the text. LINES, WARN, BUTTON: the gaps above a line, the red line and the
-- button. HIGH and SIDE: the button's height and side padding.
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
	-- Also run on each refresh, because the font can change.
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

-- A room's page in gamepad mode: the one from Shy.HubPad, or the room's icon and `pad.lines` if there's none or it
-- failed. Returns the frame and a refresh function.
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

function Hub.Short() return win.pageH < W.BRIEF end

-- Shows the page's heading, or hides it in a short window. page.leadTall is its height.
local function Heading(page)
	local tall = page.lead and not Hub.Short() and UI.LeadTall(page.width) or 0
	if page.leadTall == tall then return end
	page.leadTall = tall
	if page.lead then page.lead:SetShown(tall > 0) end
	page.origin:SetPoint("BOTTOMLEFT", page, "TOPLEFT", 0, -tall)
end

-- Builds a room's page: the heading, Build[room] if there is one, then its sections. Runs inside a job (see Begin) and
-- can yield. job.page is set right away, before the sections are built.
local function OurPage(room, ahead, job)
	local page = CreateFrame("Frame", nil, win.box.content)
	job.page = page
	if ahead then page:Hide() end
	page:SetPoint("TOPLEFT", W.IN, 0)
	page:SetSize(win.pageW, win.pageH)
	local idle, padded = Idle(room) ~= nil, Padded(room)
	page.width, page.refresh, page.room = win.pageW, {}, room.key
	page.paged = not padded and (room.paged or room.tabbed) or nil
	page.mold = job.mold
	page.origin = CreateFrame("Frame", nil, page)
	page.origin:SetSize(win.pageW, 1)
	if room.ask then
		local function Words(of)
			if type(of) == "function" then return of() end
			return of
		end
		page.lead = UI.Lead(page, win.pageW, room.large)
		page.lead:SetPoint("TOPLEFT")
		-- Called again whenever the room shows, because ask and lead can be functions.
		function page.say()
			page.lead:Set(Words(padded and room.pad.ask or room.ask), Words(idle and room.idle.lead or padded and room.pad.lead or room.lead))
		end
		page.say()
	end
	Heading(page)
	page.read = {}   -- a clock name for each function in page.refresh
	-- An idle or gamepad page has none of the room's sections.
	if idle then
		local _, fit = IdlePage(page, page.origin, room)
		page.refresh[1], page.read[1] = fit, ("hub: %s, its page while off measured"):format(room.key)
		return page
	end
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
	page.parts = room.paged and {} or nil   -- { head, frame } for each section, to show one at a time
	for i, section in ipairs(list) do
		Due(job)
		local heads = page.heads and #page.heads or 0
		local ok, last, fresh = Built(("hub: %s, section %d made"):format(room.key, i), section.build, page,
			room.paged and page.origin or top)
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
	-- Shows one section by its heading's key. Without a key, the last one or the first.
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

-- Rooms are built by jobs, which are coroutines that work a few ms per frame. That's either in advance (Shy.HubAhead) or
-- while the room is already showing. A finished page is kept, so it opens right away the next time.
-- job = { co, mold, ahead, page, placed }
local building, refreshing = {}, {}   -- room key -> job
local Fit
-- Runs when a page is finished.
local function Kept(key, job)
	local page = job.page
	page.whole = true
	win.kept[key] = win.kept[key] or {}
	win.kept[key][job.mold] = page
	if not win.pages[key] then win.pages[key] = page end
	if win.open and win.at == key and win.pages[key] == page and page:IsShown() then
		-- A section built after Show() can have set scrollsItself or page.Fit.
		win.box.scroll:Rest(page.scrollsItself == true)
		page.lined = nil
		if win.retelling then Retell(false) end
		Fit(true)
		-- The gamepad cursor waited on the rail (see win.PadStart). Move it into the room.
		if win.padRow and UI.PadAt() == win.padRow then UI.PadAim(win.box, win.PadStart) end
	else
		page:Hide()
	end
end
local function Begin(key, ahead)
	local job = { mold = Mold(key), ahead = ahead }
	job.co = coroutine.create(function()
		local page = OurPage(ROOM[key], ahead, job)
		-- If the room is showing, wait until Show() has placed the page.
		while not (ahead or job.placed) do coroutine.yield() end
		-- Show() couldn't do this if a section set page.Fit later.
		if not job.ahead and not page.fitted and win.open and win.at == key and win.pages[key] == page then
			win.box.scroll:Rest(page.scrollsItself == true)
			if rawget(page, "Fit") then
				page:Fit(Room() - page.leadTall)
				page.fitted = true
			end
		end
		for i, fresh in ipairs(page.refresh) do
			Due(job)
			Built(page.read[i] or "hub: a section read", fresh)
		end
		Kept(key, job)
	end)
	building[key] = job
	return job
end
-- Continues a room's job until debugprofilestop() reaches `due`, or to the end without one. Returns true when it's done.
local function Finish(key, due)
	local job = building[key]
	win.due = due
	-- win.making is the default room for Shy.HubWarm.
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
-- The same for refreshing a page that's already built. RunRefreshes starts one, and what doesn't fit in W.WARM ms
-- continues in the next frames.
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

-- Places the scroll area at y = `down`, `room` tall, up to the window's right edge. Only if something changed: every
-- room is anchored to it, so the game would lay them all out again.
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

-- Fits the open page to the window's height. walk = true: also measures it again. Without, it uses the last measured
-- height, because this runs every frame while a corner is dragged.
function Fit(walk)
	local box, page = win.box, win.pages[win.at]
	local room = Room()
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

-- Call when the question bar appears or goes away.
function Hub.Refit()
	if win.open and win.pages and win.pages[win.at] then Fit() end
end

-- Call when the open page's content changed its height.
function Hub.Grew()
	local page = win.open and win.pages and not Theirs() and win.pages[win.at]
	if not page then return end
	page.lined = nil
	if win.retelling then Retell(false) end
	Measure("walk")
end

-- Shows the room win.at, and builds as much of it as fits in this frame.
local function Show()
	local box = win.box
	local lap = debugprofilestop()
	box.rail:Select(win.at, true)
	-- A guest sets the rail's words itself.
	if not win.guest then box.rail:SetSubs(Briefs()) end
	lap = Lap("hub: the rail told", lap)
	local key = win.at
	local job = building[key]
	local mold = Mold(key)
	-- A half-built page for another width or state is dropped.
	if job and job.mold ~= mold then
		if job.page then job.page:Hide() end
		building[key], job = nil, nil
	end
	local page = win.pages[key]
	-- A finished one is swapped for the right one, if that was built before.
	if page and page.mold ~= mold then
		page:Hide()
		page = win.kept[key] and win.kept[key][mold]
		if page then
			page.lined = nil   -- so Measure lists its headings on the rail again
			win.pages[key] = page
		end
	end
	refreshing[key] = nil
	local due
	if not page or job then
		Turn()
		due = debugprofilestop() + W.WARM
		job = job or Begin(key, false)
		job.ahead = false   -- it's showing now, so more than one section per frame is fine
		Finish(key, due)
		page = job.page
		if not page then return end
		win.pages[key] = page
		lap = Lap("hub: a room made", lap)
	end
	if page.paged then page:Part(win.parts[win.at]) end
	-- A page with a scroll area turns the window's off, so there's only one scroll bar.
	box.scroll:Rest(page.scrollsItself == true)
	for at, other in pairs(win.pages) do
		if other ~= page then other:Hide() end
	end
	asking.Tell()   -- before Room(), which depends on the bar
	local room = Room()
	Place(-(W.HEADER + W.TOP), room)
	if page.say then page.say() end
	Heading(page)
	if rawget(page, "Fit") then
		page:Fit(room - page.leadTall)
		page.fitted = true
	end
	lap = Lap("hub: the room fitted, the others put away", lap)
	-- Hidden first so OnShow runs.
	if win.shown ~= page or not page:IsShown() then
		page:Hide()
		page:Show()
	end
	lap = Lap("hub: a room shown (it builds and reads its settings as it shows)", lap)
	if job then
		job.placed = true   -- the job can refresh its sections now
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
	win.settle = (win.settle or 0) + 1   -- stops a pending Hub.Scroll
	-- Only if needed: setting the scroll makes the game lay out the whole page again.
	local at = box.scroll:GetVerticalScroll()
	if issecretvalue(at) or at ~= 0 then box.scroll:SetVerticalScroll(0) end
	lap = Lap("hub: the room scrolled to its top", lap)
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

-- How far a heading is from the page's top. nil if it isn't laid out yet or is secret.
local function HeadAt(page, head)
	local top, at = page:GetTop(), head.frame:GetTop()
	if not top or not at or issecretvalue(top) or issecretvalue(at) then return nil end
	return top - at
end

-- Scrolls to a heading, or opens the tab with that key.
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
		if head.key == key and head.unfold then head.unfold() end
		local at = head.key == key and HeadAt(page, head)
		if at then
			local to = max(0, math.min(box.scroll:Range(), at - W.AIR))
			win.glide = { from = box.scroll:At(), to = to, t = 0, key = key }
			if win.driver then win.driver:Wake() end
			-- See InView.
			win.picked = { key = key, at = to, page = page }
			box.rail:SetKid(key)
		end
	end
end

-- Highlights the current section on the rail: the last heading at or above the top of the view, or the very last one when
-- scrolled to the bottom. The section you clicked stays highlighted until you scroll, because on a short page it may not
-- reach the top.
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
	local heads = page.railHeads or page.heads   -- railHeads is set by Measure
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

-- Lays the window out for a new size. width, height: UI.BodySize.
-- While a corner is dragged only the height changes. The page's width waits until it's released, because a new width can
-- mean building the room again.
local function Lay(_, width, height)
	win.pageH = height - (W.HEADER + W.TOP + W.FOOT)
	local room = (width or W.WIDTH) - (Edge() + W.RAIL + W.PAD + W.SCROLL + W.RIGHT + EdgeRight())
	-- The rail gets slim before the page gets narrower. A page less than a step short still counts as full width.
	win.slim = room <= W.PAGE - W.STEP
	room = win.slim and room + W.RAIL - W.SLIM or max(room, W.PAGE)
	if not win.sizing then
		win.pageW = max(W.NARROW, math.min(W.MOST, math.floor((room + 0.5) / W.STEP) * W.STEP))
	end
	local box = win.box
	if not (box and box.scroll) then return end
	box.content:SetWidth(W.IN + win.pageW)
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
	box.rail:Fit(max(1, rail - W.OVER - (win.guest and 0 or W.CREDIT)))
	if Theirs() then
		Place(-(W.HEADER + W.TOP), Room())
		win.guest.Lay(win.sizing)
	elseif win.open then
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
Hub.PAD = W.PAD   -- the page's left margin, for lining up a footer's text with it

-- Whether a room is on the rail. An `owned` one needs a section and its addon on. If its addon is off, it needs an idle
-- page and the addon installed.
local function Filled(room)
	if not room.owned then return true end
	local idle = Idle(room)
	if idle then return Shy.Parts ~= nil and Shy.Parts.Has(idle) end
	return sections[room.key] ~= nil and (room.owned == true or Shy.addons[room.owned] ~= nil)
end
-- The rooms on the rail: { key, label, glyph, says }.
function Hub.Rooms()
	local items = {}
	for _, room in ipairs(ROOMS) do
		if Filled(room) then
			items[#items + 1] = { key = room.key, label = room.label, glyph = room.glyph, gold = room.gold, says = room.says }
		end
	end
	return items
end

-- Pointing at a row on the rail can start building its room.
local function Pointed()
	if win.open and win.driver and aheads[1] and Wanted() then win.driver:Wake() end
end

-- Rebuilds the rail if a room was added or removed. Returns true if it did. The lines under the rows are cleared then.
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
	for _, room in ipairs(ROOMS) do
		rail:SetKids(room.key, nil, true)   -- true: no layout yet, SetItems does it
		rail:SetDone(room.key, false)
	end
	rail:SetItems(rooms)
	for _, page in pairs(win.pages) do page.lined = nil end
	for _, row in ipairs(rail.rows) do
		if not row.shyAhead then
			row.shyAhead = true
			row:HookScript("OnEnter", Pointed)
		end
	end
	return true
end

Hub.LIVE = "Changes happen right away."
function Hub.Keeps(text, loud)
	local line = win.box and win.box.keeps
	if not line then return end
	line:SetText(text or Hub.LIVE)
	UI.Ink(line, loud and C.alert or C.dim)
end

local function Create()
	local box = UI.Window({
		id = "shyhub", name = "ShyHubWindow", title = B.FAMILY, width = W.WIDTH, height = W.HEIGHT,
		is = "settings",   -- some looks have a separate background for settings windows
		grip = { flow = Lay, min = W.LEAST, max = W.MOST_W },
		point = { "CENTER", "CENTER", 0, 30 }, strata = "HIGH", maximize = true,
		free = true,   -- can be moved even while the screen is locked
		shown = function() return win.open and not (win.guest and win.guest.Away()) end,
		-- The game also hides it on a loading screen, so a guest decides if this was a close.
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
	local body = UI.Body(box)   -- the area inside the look's frame
	win.body = body
	box.rail = UI.Rail(box, function(key)
		Hub.Open(key, not win.guest and win.here or nil)
	end, { width = W.RAIL, height = W.TOP + W.PAGE_H + W.FOOT - W.OVER, again = true, onKid = function(room, kid)
		if Theirs() and win.guest.Kid then win.guest.Kid(room, kid) else Glide(room, kid) end
	end })
	Rows()
	-- Where the gamepad cursor starts: on the page's first control, never in the title bar. If the page isn't built yet,
	-- on the room's row on the rail, and Kept moves it into the page later.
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
	box.find = UI.SearchBox(box, W.RAIL - 2 * W.FIND_IN, { height = W.FIND, placeholder = { "Find anything", "Find" },
		onChange = function(text) Hub.Seek(text) end,
		onFocus = function() if Settings.ReadAhead then Settings.ReadAhead() end end })
	box.keeps = UI.Text(box.head, "", UI.TYPE.note, false, C.dim)
	local before = box.head.buttons and box.head.buttons[1] or box.head.close
	if before then
		box.keeps:SetPoint("RIGHT", before, "LEFT", -W.KEEPS, 0)
	else
		box.keeps:SetPoint("RIGHT", box.head, "RIGHT", -W.KEEPS, 0)
	end
	box.keeps:SetWordWrap(false)
	Hub.Keeps()
	-- The guest's words after the title, like "ShyUI Setup". Placed again whenever the header is.
	box.mode = Theme.Wear(box.head:CreateFontString(nil, "OVERLAY"))
	local place = box.head.Place
	box.head.Place = function(self)
		place(self)
		Hub.SeatMode()
	end
	Hub.PlaceMode()
	-- A frame later, once the title has its new font to copy.
	Shy:On("SHY_THEME", function() C_Timer.After(0, Hub.PlaceMode) end)
	Shy:On("SHY_FONT", function() C_Timer.After(0, Hub.PlaceMode) end)
	UI.Themed(box.mode, function() return Hub.Said(win.guest) end)
	box.mode:Hide()
	-- The guest's footer. Its background is opaque, or the rail's darker one would show through on the left.
	local foot = CreateFrame("Frame", nil, box)
	UI.PlaceFoot(foot, box)
	foot:SetHeight(W.WALK)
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
	-- The license under the rail. A click opens the sources in the Thanks room (Credits.lua).
	local sources = UI.Text(box, "Sources and licenses", UI.TYPE.note, false, C.dim)
	local credit = UI.Text(box, "", UI.TYPE.note, false, C.dim)
	credit:SetPoint("BOTTOMLEFT", sources, "TOPLEFT", 0, 4)
	local function Credit()
		return win.slim and "Free software" or B.FAMILY .. " is free software."
	end
	local door = CreateFrame("Button", nil, box)
	door:SetPoint("TOPLEFT", credit, "TOPLEFT", -2, 2)
	door:SetPoint("BOTTOM", sources, "BOTTOM", 0, -2)
	door:SetPoint("RIGHT", sources, "RIGHT", 2, 0)
	door:SetScript("OnEnter", function() Theme.Ink(sources, C.text) end)
	door:SetScript("OnLeave", function() Theme.Ink(sources, C.dim) end)
	door:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Hub.OpenAt("thanks", Shy.Credits and Shy.Credits.HEAD)
	end)
	Hub.credit, Hub.creditDoor = credit, door
	local over = box:CreateTexture(nil, "ARTWORK")
	Theme.Paint(over, C.border, UI.RULE.faint)
	over:SetHeight(1)
	box.credits = { sources, credit, door, over }   -- hidden while the guest's footer is there
	-- Sets everything that depends on the rail's width.
	function box.PlaceRail()
		local wide = RailW()
		box.rail:SetSlim(win.slim == true, wide)
		box.find:SetWidth(wide - 2 * W.FIND_IN)
		if box.find.FitHint then box.find:FitHint() end
		box.rule:ClearAllPoints()
		box.rule:SetPoint("TOPLEFT", body, "TOPLEFT", Edge() + wide, -W.HEADER)
		credit:SetText(Credit())
		over:SetWidth(wide)
	end
	-- Places everything inside the look's frame. Run again when the look changes.
	local function PlaceEdge()
		local edge = Edge()
		box.find:ClearAllPoints()
		box.find:SetPoint("TOPLEFT", body, "TOPLEFT", edge + W.FIND_IN, -(W.HEADER + W.FIND_IN))
		box.rail:ClearAllPoints()
		box.rail:SetPoint("TOPLEFT", body, "TOPLEFT", edge, -(W.HEADER + W.OVER))
		box.PlaceRail()
		sources:ClearAllPoints()
		sources:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", edge + 12, 11)
		over:ClearAllPoints()
		over:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", edge, W.CREDIT)
		-- A thicker frame makes the window wider, not the page narrower.
		local made = W.WIDTH + edge - W.EDGE + EdgeRight()
		if W.LEAST[1] ~= made - W.LESS then
			W.LEAST[1], W.MOST_W[1] = made - W.LESS, made - W.PAGE + W.MOST
			if Shy.HUD.Made and not box.maxed then Shy.HUD.Made(box, made, W.HEIGHT) end
		end
		if box.scroll then Lay(box, UI.BodySize(box)) end
		local page = win.pages[win.at]
		if page and page.stick and page.stick:IsShown() then
			page.stickW = nil   -- so HubFoot places the question bar again
			Shy.HubFoot(page, page.stick)
		end
	end
	PlaceEdge()
	-- While the window is closed, this waits until it opens.
	Shy:On("SHY_THEME", function()
		if not Shy.WhenSeen(box, box, PlaceEdge) then PlaceEdge() end
	end)
	Shy:On("SHY_BODY", function(f)
		if f == box and not Shy.WhenSeen(box, box, PlaceEdge) then PlaceEdge() end
	end)

	box.scroll = UI.ScrollArea(box, W.IN + W.PAGE + W.SCROLL, W.PAGE_H, { onScroll = function() InView() end })
	box.content = box.scroll.content
	box.content:SetWidth(W.IN + W.PAGE)

	-- Nothing polls. A page is measured after a click (Stir), when the rail's words change (Retell), or when Hub.Grew is
	-- called. The events make the words without `told` stale. They're registered when the window opens, and unregistered
	-- by the first one after it closes.
	local beat = CreateFrame("Frame", nil, box)
	local HEARD = { "GLOBAL_MOUSE_UP", "CVAR_UPDATE", "UPDATE_CHAT_WINDOWS" }
	win.Settle = Shy.Clocked("hub: the room measured after a press", function()
		if not win.open or Theirs() then return end
		local now = GetTime() + 0.001
		local due, settled = false, false
		if win.soon and now >= win.soon then win.soon, due = nil, true end
		if win.settled and now >= win.settled then win.settled, due, settled = nil, true, true end
		if not due then return end
		-- The driver below subtracts this time from its budget for the frame.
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
	-- Runs only while the page is scrolling to a section or there's HubWarm work. Returns whether to keep running.
	win.driver = Shy.Driver(beat, "hub: its frame (a glide, rooms made ahead)", function(elapsed)
		if not win.open or Theirs() then return false end
		if win.glide then
			Gliding(elapsed)
			if not win.glide then InView() end
		end
		-- No work while scrolling, or in the frame a room is shown.
		local fresh = win.fresh
		win.fresh = nil
		if (warmers[1] or aheads[1]) and not win.glide and not fresh then
			Turn()
			local deadline = debugprofilestop() + W.WARM - (win.spentAt == GetTime() and win.spent or 0)
			while warmers[1] and debugprofilestop() < deadline do
				local job = warmers[1]
				if not job(deadline) then break end
				-- The job may have added another before itself, so its index can have changed.
				for i = 1, #warmers do
					if warmers[i] == job then
						table.remove(warmers, i)
						break
					end
				end
			end
			-- Work for later only starts once that's all done and W.REST seconds have passed.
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
		-- `fresh` keeps it running one more frame, which starts the W.REST wait. Pointed() wakes it again later.
		return fresh or warmers[1] ~= nil or win.glide ~= nil or (aheads[1] ~= nil and Wanted() ~= nil)
	end)
	-- Sets the saved size before the first room is built. A room built for another width would be built again a frame later.
	if Shy.HUD.GripNow then Shy.HUD.GripNow(box) end
	Lay(box, UI.BodySize(box))   -- the size can have been set before box.scroll existed
	if Shy.Fox then Shy.Fox.Door(box) end
end

-- The guest's text after the title: `words` in dim, then `name`.
function Hub.Said(guest)
	if not guest then return "" end
	local words, name = guest.words or "", guest.name or ""
	-- Without color codes if the look's title bar sets a font and color.
	local band = win.box and UI.HeadBand(win.box.head._house)
	if band and band.font then return strtrim(words .. " " .. name) end
	if words == "" then return UI.Wrap(C.head, name) end
	if name == "" then return UI.Wrap(C.head, words) end
	return UI.Wrap(C.dim, words) .. " " .. UI.Wrap(C.head, name)
end

function Hub.PlaceMode()
	local box = win.box
	if not (box and box.mode) then return end
	UI.HeadBusy(box, win.guest ~= nil)   -- moves a look's centered title to the left, to make room
	Hub.SeatMode()
end

-- Gives the guest's text the title's font, and places it after the title.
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

-- The room's key for any of its names. "home" for an unknown one.
local function Known(room)
	room = ALIAS[room] or room
	return ROOM[room] and room or "home"
end

-- Clears the search without going back to the room it started from.
function Hub.Unseek()
	local box = win.box
	win.before = nil
	if not (box and box.find) or box.find:GetText() == "" then return end
	win.seeking = true
	box.find:SetText("")
	win.seeking = nil
	if Settings.Query then Settings.Query("") end
end

-- Clears the search on close. The window next opens in the room the search started from.
function Hub.Forget()
	local before = win.before
	Hub.Unseek()
	if before and before.room and not win.guest then win.at = before.room end
end

-- Shows a hub room while a guest has the window, if the guest has no page for it.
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

-- See the top of the file.
function Hub.Open(room, here)
	local S = Shy.Setup
	local addon = type(room) == "table" and room or nil
	if addon then
		room = (Settings.told[addon.suffix] and Settings.Show) and "settings" or "home"
		if room == "home" then addon = nil end
	end
	if room ~= nil then room = Known(room) end
	-- A question with `hold` has to be answered first.
	if room ~= nil and room ~= win.at and Held() then return Nudge() end
	-- A character that hasn't started setup gets the invitation, and one that hasn't finished gets the setup walk.
	if not here and not win.guest and S and S.Enter then
		if Shy.Bare and Shy.Bare() then return S.Invite() end
		if not S.Done() then
			S.Enter(room)
			if not win.guest then return end   -- it waits for combat to end, or shows its welcome first
		end
	end
	if win.guest then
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
		win.guest.Leave()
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
	if not win.open then AllStale() end
	win.open = true
	local lap = debugprofilestop()
	Rows()
	if not wasOpen then
		-- Hide the other pages first, or the last open one would run its OnShow.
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

-- Searches as you type, in the Settings room. Clearing the field goes back to the room you were in.
function Hub.Seek(text)
	if win.seeking then return end
	local query = strtrim(text or "")
	local here = not win.guest and win.here or nil
	if query ~= "" then
		if Theirs() or win.at ~= "settings" then
			win.before = { room = not Theirs() and win.at }   -- false: the guest's page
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

-- Opens the window, types `words` into the search and puts the cursor there. Without words, opens Settings.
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

-- See the top of the file. It ignores UIParent's alpha, because setup can fade the UI behind it.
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
		asking.Tell()   -- removes the room's question bar
		for _, part in ipairs(box.credits) do part:Hide() end
		box.foot:Show()
		box.mode:SetText(Hub.Said(guest))
		box.mode:Show()
		Hub.PlaceMode()
		box.content.shyTall = nil
		box.scroll:Rest(false)   -- the last room may have turned it off
		box.scroll:SetVerticalScroll(0)
		box:SetIgnoreParentAlpha(true)
	end
	win.open = true
	Shy.HUD.Update(box)
	Lay(box, UI.BodySize(box))
	return box
end

function Hub.Lent() return win.guest end

-- Updates the guest's title, and the rail if a room was added or removed. The guest has to set its lines again then.
function Hub.Retell(guest)
	local box = win.box
	if not box or win.guest ~= guest then return end
	Rows()
	box.mode:SetText(Hub.Said(guest))
	Lay(box, UI.BodySize(box))
end

-- Returns { room, part, scroll }, where the window is now, for Hub.Stand. nil while it's closed or shows a guest's page.
-- The scroll of a page with a scroll area isn't in it.
W.SETTLE = { 0, 0.12, 0.6 }   -- when Hub.Scroll tries again, in seconds
function Hub.Spot()
	local box = win.box
	if not (box and win.open) or Theirs() then return nil end
	return { room = win.at, part = win.parts[win.at], scroll = box.scroll:At() }
end

-- Scrolls a page that was just shown. It tries a few times, because the page's height isn't right at first. Showing
-- another page stops it, and so does Hub.Scroll(nil).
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
				box.scroll:SetVerticalScroll(to)
				return Try(i + 1)
			end
			box.scroll:SetVerticalScroll(math.min(to, far))
			box.scroll:Update()
		end)
	end
	Try(1)
end

-- Opens the window where Hub.Spot was taken.
function Hub.Stand(spot)
	if not spot then return end
	if spot.part then win.parts[spot.room] = spot.part end
	Hub.Open(spot.room, not win.guest and win.here or nil)
	Hub.Scroll(spot.scroll)
end

-- Call before a reload to reopen the window at the same place after it, if that's within FRESH seconds.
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
	-- A frame later, once every addon has added its sections.
	C_Timer.After(0, function()
		if not InCombatLockdown() then Hub.Stand(spot) end
	end)
end)
Shy.Entered(back)

-- shut: closes the window. spot: from Hub.Spot, where to go instead of Home.
function Hub.Return(shut, spot)
	local guest, box = win.guest, win.box
	if not guest then return end
	win.guest, win.shown, win.ours = nil, nil, nil
	AllStale()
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
	if spot and spot.part then win.parts[spot.room] = spot.part end
	win.at = spot and Known(spot.room) or "home"
	Lay(box, UI.BodySize(box))
	if spot and not shut then Hub.Scroll(spot.scroll) end
end

-- Opens a room and scrolls to the heading with this text. A frame later, once the room is laid out.
function Hub.OpenAt(room, words)
	Hub.Open(room, not win.guest and win.here or nil)
	C_Timer.After(0, function()
		if Theirs() then return end
		local page = win.pages[win.at]
		for _, head in ipairs(page and page.heads or {}) do
			if head.label == words then
				-- Finish building the sections (UI.InTurns) first. Nothing is built during the scroll, and a section above
				-- that grows later would move the heading away from where it stopped.
				for _, turns in ipairs(page.shyTurns or {}) do turns:Rest() end
				return Glide(win.at, head.key)
			end
		end
	end)
end

function Hub.IsOpen() return win.open end
-- The page width now, for work done before a page exists.
function Hub.PageWidth() return win.pageW end

-- See Lay.
Shy:On("SHY_HUD_MOVING", function(box)
	if box == win.box then win.sizing = true end
end)
Shy:On("SHY_HUD_MOVED", function(box)
	if box ~= win.box or not win.sizing then return end
	win.sizing = nil
	Lay(box, UI.BodySize(box))
end)

-- Close for Edit Mode, except during setup, which can send you there and back.
Shy:On("SHY_HUD_LAYOUT", function(on)
	if on and not win.guest then Hub.Close() end
end)

function Addon:OpenOptions()
	Hub.Open(self)
end

-- Sizes for Hub.Band and Hub.Tile. EDGE: the colored strip on the left. RING: the ring around the portrait.
local HOME = { BANNER = 64, EDGE = 3, TILE = 64, ICON = 32, RING = 42, FACE = 28 }

local function First() return (UnitName("player")) end

-- The current profile's name for the rail, and for a sentence. Another character's is saved as "Name - Realm".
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
	b.line = UI.Text(b, "", UI.TYPE.note, false, C.dim)
	b.line:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
	b.line:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	b.line:SetWordWrap(true)
	b.line:SetMaxLines(3)
	return b
end

-- Updates the rail and the open room after an addon was turned on or off.
local function Again()
	if not (win.open and win.box) or Theirs() then return end
	local rail = win.box.rail
	if Rows() then rail:Select(Known(win.at), true) end
	AllStale()
	if not win.guest then rail:SetSubs(Briefs()) end
	local page = win.pages and win.pages[win.at]
	if not page then return end
	-- The room may need its idle page now, or no longer.
	if page.mold ~= Mold(win.at) then return Show() end
	for _, fresh in ipairs(page.refresh or {}) do fresh() end
	page.lined = nil
	Measure("walk")
end
Shy:On("SHY_JOINED", Again)
Shy:On("SHY_SLEPT", Again)
Shy:On("SHY_PAD_SCREEN", Again)

-- Turns a feature on or off, with a reload prompt if it can't be done live. part: { name, title, with } from Shy.Parts.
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

-- Your portrait and name, with your level, class and profile under it.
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
	-- Names can be in any alphabet, so they need UI.NameFont.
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
	-- Ends the text before `frame`, for a button on the right.
	function band:EndAt(frame)
		self.who:SetPoint("RIGHT", frame, "LEFT", -16, 0)
		self.what:SetPoint("RIGHT", frame, "LEFT", -16, 0)
	end
	return band
end

Shy.HubSection("screen", function(page, top)
	local head, holder = Shy.HubFold(page, top, "Move anything", { open = true })
	local box = CreateFrame("Frame", nil, holder)
	local arrange = Shy.HUD.LayoutButton(box, 180)
	arrange:SetHeight(30)
	arrange:SetPoint("TOPLEFT", 0, -6)
	local words = UI.Text(box, "Move anything on your screen, the game's frames too. Click a piece for its settings. Addon pieces are saved with each Edit Mode layout.", UI.TYPE.body, false, C.dim)
	words:SetPoint("TOPLEFT", arrange, "TOPRIGHT", 14, 2)
	words:SetWidth(page.width - 180 - 14)
	words:SetWordWrap(true)
	box:SetSize(page.width, 6 + math.max(30, (words:GetStringHeight() or 14) - 2))
	head:Hold(box)
	return holder
end, 60, "Edit Mode")

-- The Profile room, for Shy.Profiles.
function Build.profiles(page, top)
	local P = Shy.Profiles
	local COL, RIGHT = 260, 306
	local Label = P.Label
	-- others: leave out the current profile and any that doesn't exist yet.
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
			Relist()   -- a new profile is a copy of the current settings, so it needs no reload
		end
	end, { width = COL, desc = "A profile saves all your addon settings and your layout. Every character uses Global unless you pick another. Switching to a profile you already have needs a reload." })
	uses:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8)
	Shy.HubTurn()

	local words = UI.Text(page, "Characters on the same profile share all settings. Give this character a separate one, or name one to share between a few (your healers, for example).", UI.TYPE.body, false, C.dim)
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
			core:Print(why == "empty" and "enter a name for the new profile." or ("there's already a profile called " .. wanted .. "."))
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

Shy.HubBrief("profiles", function() return (ProfileWords()) end, true)   -- Shy.Profiles calls HubBriefStale

-- The Tools room. Each addon's commands are listed with its settings instead.
function Build.tools(page, top)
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
	-- Two columns, or one on a narrow page so no line is cut off.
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
	local more = UI.Text(page, ("The pages: %s. Commands for each addon are listed with its settings."):format(table.concat(pages, ", ")),
		12, false, C.dim)
	more:SetPoint("TOPLEFT", left, "BOTTOMLEFT", 0, -14)
	more:SetWidth(page.width)
	more:SetWordWrap(true)
	return more
end

core:Settings({
	apply = function()
		if Shy.UpdateMinimapButton then Shy.UpdateMinimapButton() end
	end,
	{ key = "splash", label = "Login splash", desc = "Shows the logo on a new character's first login and after an update." },
	{ id = "seeSplash", label = "See the splash", button = "Show it", sub = true, run = function() B.ShowSplash() end },
	{ key = "minimap", label = "Minimap button", desc = "Click it to open this window. Right-click it for your addons." },
	{ key = "gather", label = "Gather addon buttons", sub = true, default = true, words = "minimap buttons tidy collect",
		get = function() return core.db.gather ~= false end,
		enabled = function() return core.db.minimap end,
		desc = "Tucks other addons' minimap buttons into this button's right-click menu." },
	{ id = "errorWindow", label = "Game's error window", default = false, words = "lua errors popup bug",
		shown = function() return Shy.Errors ~= nil end,
		get = function() return Shy.Errors.Popup() end, set = function(v) Shy.Errors.SetPopup(v) end,
		desc = "Addon errors also open the game's error window. With this off, they only go to Errors caught." },
	{ key = "headRest", label = "Level and zone", words = "head notices plate top screen circle hide",
		shown = function() return Shy.Notices ~= nil end,
		apply = function() if Shy.Notices then Shy.Notices.Rest() end end,
		desc = "Your level and zone always show at the top of the screen. With this off, you only see them there when something new comes up." },
	{ key = "edgeArt", label = "Corners on the edge",
		words = "corner side ornament accent candy cane lights garland screen border overlap",
		shown = function() return UI.Meet ~= nil end,
		apply = function() if UI.Meet then UI.Meet.Again() end end,
		desc = "Keeps corner decorations on frames at your screen's edge. With this off, nothing hangs past the edge." },
	{ key = "groupStyle", label = "Docked backgrounds", words = "join joined separate housing frame border pet bar group gap",
		items = { { value = "preset", text = "Preset's" }, { value = "joined", text = "Joined" }, { value = "separate", text = "Separate" } },
		shown = function() return Shy.Housings ~= nil end,
		apply = function() if Shy.Housings then Shy.Housings.Groups.Soon() end end,
		desc = "Bars docked beside each other share one frame, or have one each." },
	-- The padlock by the minimap changes these too (Lock.lua).
	{ key = "locked", label = "Lock the screen", default = false, words = "padlock unlock move drag resize",
		shown = function() return Shy.HUD ~= nil end,
		get = function() return Shy.HUD.Locked() end, set = function(v) Shy.HUD.SetLocked(v) end,
		desc = "You can only move and resize windows until you unlock it or open Edit Mode." },
	{ key = "lockHints", label = "Show lock icons", sub = true, default = false, words = "padlock hint badge",
		shown = function() return Shy.HUD ~= nil end,
		get = function() return Shy.HUD.LockHints() end, set = function(v) Shy.HUD.SetLockHints(v) end,
		desc = "While the screen is locked, a padlock shows on what you point at." },

	-- Shared by the threat meter, the nameplates and the warrior addon.
	{ section = "Threat", shown = function() return Shy.addons.Threat ~= nil or Shy.addons.Plates ~= nil or Shy.addons.Warrior ~= nil end },
	{ key = "threat.role", label = "You are", words = "tank dps healer role aggro",
		items = { { value = "auto", text = "By your role" }, { value = "tank", text = "The tank" }, { value = "dps", text = "Not the tank" } },
		get = function() return Shy.ThreatRolePick() end, set = function(v) Shy.SetThreatRole(v) end,
		-- For "By your role": the role it found.
		says = function() return Shy.ThreatRolePick() == "auto" and Shy.RoleSays and Shy.RoleSays() or nil end,
		desc = "Whether a mob on you is good news or bad. It colors threat everywhere it shows." },
	{ key = "threat.sound", label = "Aggro sound", words = "warning alarm pull",
		enabled = function()
			if Shy.Aggro and Shy.Aggro.Watched and Shy.Aggro.Watched() then return true end
			return false, "Nothing is watching threat right now."
		end,
		get = function() return Shy.ThreatSound() end, set = function(v) Shy.SetThreatSound(v) end,
		desc = "Plays a warning when you pull aggro, or lose it while you tank." },
})
-- They can also be changed in the meter's or a nameplate's menu.
Shy:On("SHY_THREAT_ROLE", function() Settings.Refresh() end)
Shy:On("SHY_THREAT_SOUND", function() Settings.Refresh() end)
Shy:On("SHY_HUD_LOCK", function() Settings.Refresh() end)

-- What the search finds in the other rooms.
do
	local Door = Settings.Door
	-- Settings has the search results, and the game room's settings are found one by one.
	for _, room in ipairs(ROOMS) do
		if room.key ~= "settings" and room.key ~= "game" then Door(room.key, room.label, room.says, room.words) end
	end
	Door("home", "Start over", "Pick Recommended or Everything again. You try it first, and one press puts it back.",
		"setup wizard walk through again reset preset recommended everything")
	Door("home", "Back to the game's UI", "Turn all our addons off for this character and get the game's UI back.",
		"uninstall remove disable leave default blizzard off")
	Door("theme", "Ready-made themes", "Pick a whole look in one click.", "preset look style skin")
	Door("theme", "Your color", "The accent color, or a blend of several.", "accent hue saturation lightness class color gradient")
	Door("theme", "Text", "The font and its shadow.", "font typeface shadow outline")
	Door("theme", "Icons", "The frames around them.", "icon frame finish well slot border")
	Door("theme", "Bar fill", "How health and power bars are filled.", "texture statusbar")
	Door("theme", "Your health color", "What color your own health bar is.", "health bar class color")
	Door("theme", "Background", "How see-through your windows and panels are.",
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

-- Version check: sends "PING" to the group, and each player's addon whispers back "PONG" and its addon list.
local function MyAddons()
	local out = {}
	for _, a in ipairs(Shy.order) do
		if not Shy.Asleep(a) then out[#out + 1] = a.name .. " " .. (a.version or "?") end
	end
	return table.concat(out, ", ")
end

function Shy.Ping()
	local channel = Shy.GroupChannel()
	if not channel then
		core:Print("you're not in a group or guild, so there's nobody to ask.")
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

-- The login splash plays on the first login of a character that isn't set up yet, and on the first login after an update.
-- ShyCoreDB.splashSeen = { version = the ShyCore version it last played for, chars = { [character] = true } }
core.keep.splashSeen = true
function Hub.SplashDue()
	local seen, me = ShyCoreDB.splashSeen or {}, Shy.Profiles.Character()
	seen.chars = seen.chars or {}
	ShyCoreDB.splashSeen = seen
	local due = seen.version ~= core.version or not (seen.chars[me] or Shy.Setup.Done())
	seen.version, seen.chars[me] = core.version, true
	return due
end

local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_ENTERING_WORLD")
login:SetScript("OnEvent", function(self, _, isInitialLogin)
	self:UnregisterEvent("PLAYER_ENTERING_WORLD")
	if isInitialLogin == false or not core.db.splash then return end   -- not on /reload
	if Hub.SplashDue() then B.SplashIn(1.5) end
end)
Shy.Queue.Hold(B.Splashing)

-- Toggle asks about unsaved changes before it closes Edit Mode.
local function Layout()
	if Shy.HUD.IsUnlocked() then Shy.HUD.Toggle() else Shy.HUD.SetUnlocked(true) end
end
Shy.Command("splash", "show the splash", function() B.ShowSplash() end)
Shy.Command("ping", "ask your group or guild who runs these addons", function() Shy.Ping() end)
-- For debugging: how the docked frames on screen join.
Shy.Command("joins", nil, function() UI.ShowCopyBox("Joins", UI.Meet.Report()) end)
Shy.Command("minimap", "show or hide the minimap button", function()
	core.db.minimap = not core.db.minimap
	Shy.UpdateMinimapButton()
	if win.open then Show() end
end)
Shy.Command("edit", "move anything on your screen", Layout)
Shy.Command("layout", nil, Layout)
Shy.Command("move", nil, Layout)

-- For debugging: forces the game's addon restrictions, like secret values, on or off outside combat. One CVar for each
-- Enum.AddOnRestrictionType. A client can lack some of them or refuse the change, so the result is shown in a copy box.
-- on = nil: only shows the current state. Returns the text.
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

-- Loads the task manager (ShyMonitor) if needed. Returns its addon object, or nil after printing why not.
local function MonitorLoaded()
	local addon = Shy.addons.Monitor
	if not addon then
		local loaded, why = C_AddOns.LoadAddOn("ShyMonitor")
		addon = Shy.addons.Monitor
		if not (loaded and addon) then
			Shy.core:Print("the task manager couldn't load" .. (why and (": " .. tostring(why):lower()) or "."))
			return nil
		end
	end
	return addon
end
-- Opens the task manager. view: "addons" (the default), "addon" with an addon's name as `key`, or "errors".
-- Returns whether it opened.
function Shy.Monitor(view, key)
	local addon = MonitorLoaded()
	if not addon then return false end
	addon:Open(view, key)
	return true
end

-- Adds rooms to the task manager's window. They're kept here, so it doesn't matter if ShyMonitor has loaded yet.
--   def = { id, addon, rooms, views }, see ShyMonitor/Rooms.lua. The same id replaces the earlier one.
-- Fires SHY_MONITOR_PLUGIN. Shy.MonitorPlugins() returns the list.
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

-- Lets an addon add rows to the right-click menus of places, like quest steps and map pins.
--   Shy.PlaceLines.Add(id, fn)         fn(root, place) adds its rows. The same id replaces the earlier one
--   Shy.PlaceLines.Write(root, place)  for the menus: adds a divider and everyone's rows. Returns false if there are none
--   Shy.PlaceLines.Any()               whether any were added
-- place = { map, x, y, title, npc, quest }. map is a uiMapID, x and y are 0 to 1, npc and quest are ids.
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
-- Also takes an addon's name or "errors".
Shy.Command("monitor", "what each addon costs your game", function(rest)
	local addon = MonitorLoaded()
	if not addon then return end
	if addon.Ask then addon:Ask(rest) else addon:Open() end
end)
-- For debugging: times the scripts that have no clock, for one session after a reload. See Shy.Census in Core.lua.
Shy.Command("census", nil, function()
	local on = not Shy.Census()
	Shy.SetCensus(on)
	Shy.Reload(on and "The task manager will also list every script that isn't timed yet, until you next reload." or "The task manager goes back to the usual list.")
end)

-- For debugging: prints up to UNDER.MOST textures under the mouse. Forbidden frames and ones that error are skipped.
local UNDER = { MOST = 30 }
Shy.Command("under", nil, function()
	local x, y = GetCursorPosition()
	local found = 0
	local function Look(frame)
		for _, region in ipairs({ frame:GetRegions() }) do
			-- These can be secret in combat, for aura buttons for example.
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
		local shown = Shy.CanReach(frame) and frame:IsVisible()
		if not issecretvalue(shown) and shown then pcall(Look, frame) end
		frame = EnumerateFrames(frame)
	end
	print(("%d under the mouse"):format(found))
end)

-- Splits the text into lowercase words. Also returns where each one ends, to get the rest as it was typed.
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

-- Runs what was typed after /shy: a command, else a room's or an addon's name, else a search.
function Hub.Run(input)
	local typed = strtrim(input or "")
	local words, ends = Words(typed)
	for k = #words, 1, -1 do
		local command = commands[table.concat(words, " ", 1, k)]
		local rest = command and strtrim(typed:sub(ends[k]))
		if command and not (command.bare and rest ~= "") then
			-- An addon turned off this session is still loaded, but its commands shouldn't run.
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

-- /set and /shy settings: search for the words after it.
local function Set(rest)
	Hub.Find(rest or "")
end
Shy.Command("settings", nil, Set)
SLASH_SHYSET1 = "/set"
SlashCmdList.SHYSET = function(input) Set(strtrim(input or "")) end
