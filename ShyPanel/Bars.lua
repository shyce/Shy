-- The info bars: the HUD pieces that render the plugins.
--
-- Main bars. Two pieces: "shypanel.right" (the first bar) and "shypanel.left" (the second). A layout only says where
-- each is made to dock. A bar the player docks somewhere else stays there until a layout is picked again or the bars
-- are reset. db.place selects the layout:
--   auto    use the place the console layout reserves (ShyDock's PanelPlace). Without ShyDock: "own"
--   own     both bars docked under the minimap, the second over the first. What else is docked there (the quests)
--           stands under them
--   split   the second bar docked under chat, the first under the second chat window where the layout has one, else
--           under the damage meter while the console seats it or it stands as chat's pair (the gamepad's screen),
--           else under the minimap
--   under   one bar, rendered as the last row of ShyXP's piece under the action bars. Falls back to "own" when
--           ShyXP is missing or the game's own bars use that row. Dragged off that row (Row.lua) it is the first bar
--           on its own ("loose"), until it is reset
--   top    one bar docked to the top of the screen, as wide as the screen
--   foot    one bar docked to the bottom of the screen
-- A plugin's `bar` field picks its default bar. In "own" and "split", db.second = false disables the second bar. The
-- first bar then holds every plugin, as it does in "top" and "foot".
--
-- Extra bars. Up to six more, keys "bar1" to "bar6", pieces "shypanel.bar1" to "shypanel.bar6":
--   - db.bars[pluginId] = "bar2" assigns a plugin to an extra bar.
--   - An extra bar exists while at least one enabled plugin is assigned to it. There is no empty bar.
--   - It is made from a bar's "New bar" row (pick the plugin it starts with), by dragging a plugin onto empty space,
--     or by a plugin's "Move to: Its own bar". Made beside a docked bar it docks to the same place and stacks there.
--   - When its last plugin leaves or is disabled, the slot is freed. Its saved order, position, width, colors,
--     background and visibility rule are cleared.
--   - Its HUD piece is created the first time the slot is used.
--   - Its width fits its plugins until the player resizes it. After that it lays out like a main bar.
-- Every bar is a Shy.HUD `stack` piece: it can be moved, resized and docked in Edit Mode. Docked over or under a
-- piece, or to the top or bottom of the screen (Shy.HUD.ScreenEdge), it takes that width, bars docked to the same
-- place stand in the order they docked, and the other pieces docked there stand past them. Its Edit Mode panel has a
-- checkbox per plugin and a button with the bar's own rows.
--
-- Per bar, saved by the bar's key (Key): its plugins' positions (db.spots), its colors (db.tones), its background
-- (db.glass). A plugin may have colors of its own (db.tone). See "Colors, background, new bars".
--
-- Plugins:
--   - A plugin whose fits() returns false (Shy.Panel.Fits) counts as disabled. No menu, checkbox or setting lists it.
--   - Layout: the left and right groups are anchored to the bar's ends. The middle group is centred, or shifted off
--     centre when an end group needs the room. A plugin moved to a split bar that is not its default bar goes to
--     the middle group.
--   - When the bar is too narrow, plugins are hidden one at a time, the lowest `priority` first. A "+N" button
--     takes their place and opens a menu that lists them.
--   - Left click: runs the plugin's click, or opens its list. A plugin with `secure` opens a game window through a
--     secure button laid over the item while the mouse is on it (Shy.GameClick). No protected frame is parented to
--     a bar, so bars can be moved, resized and hidden in combat. In combat the click falls back to the plugin's own
--     click, or prints that the window opens after combat.
--   - Right click on a bar: "Show" (a checkbox per plugin in two columns, grouped by subject; checked: enabled and
--     on this bar), "Dock this bar" (the top or bottom of the screen, under the map, chat or the damage meter, or on
--     its own), "Background" (its own opacity), "New bar", "Reset the bars" and "Settings". The layout of all bars
--     is picked in Settings and in setup. Right click on a plugin: a menu that
--     never covers the plugin, with its own actions (buttons, checkboxes, sliders), "Move to" and "Hide it". A
--     plugin enabled from the menu is inserted at the cursor position and highlighted briefly. With no text yet,
--     it shows its label for K.shown seconds.
--
-- Dragging a plugin (HUD unlocked):
--   along its bar      reorders it. The other plugins slide aside and a marker shows the drop position
--   onto another bar   that bar opens a gap at the cursor. Dropping moves the plugin to that bar
--   onto empty space   the plugin shows a bar background. Dropping creates an extra bar at that position. With all
--                      six slots used the plugin is dimmed, and dropping returns it to its bar
-- Dragging the only plugin of an extra bar drags the whole bar. Dropping an extra bar with the cursor on another bar
-- merges it into that bar: its plugins are inserted in order at the cursor. Dropping it beside a bar only docks it.
-- The menu rows "Move to", "Hide it", "Join with" and "Reset the bars" do the same without dragging.
--
--   ns.Bars.Place()               the current main layout: "under", "own", "split", "top", "foot", or nil while the
--                                 addon is asleep
--   ns.Bars.Create(parent, half)  creates a line: "left", "right", an extra bar key, or nil for the row under the
--                                 action bars. Hidden until its owner shows it
--   ns.Bars.BarTone(line) / SetBarTone(line, value)        a bar's colors: "color", "grey" or "accent" (B.TONES)
--   ns.Bars.PluginTone(plugin) / SetPluginTone(plugin, value)   a plugin's own colors; nil: as its bar
--   ns.Bars.Glass(line) / SetGlass(line, percent)          a bar's own background, 0 to 100; nil: the Background setting
--   ns.Bars.DockRows / GlassRows / NewRows / BarRows       a bar's menu rows
--   ns.Bars.Fresh(line, plugin)   makes a new extra bar that starts with a plugin
--   ns.Bars.Apply()               re-applies every setting
--   ns.Bars.Refresh(id)           re-renders one plugin, by id or fact name (nil: every plugin)
--   ns.Bars.Live(key)             whether an extra bar is in use ("bar1")
--   ns.Bars.Own(line, plugin)     moves a plugin to a new extra bar next to its current bar
--   ns.Bars.Join(from, to)        merges an extra bar into another bar
--   ns.Bars.Back()                resets every plugin to its default bar and position, and removes the extra bars

local ADDON, ns = ...
local T = ns.T
local UI, Hover, Panel = Shy.UI, Shy.Hover, Shy.Panel
local C = UI.colors
local Facts = Shy.Facts

local B = {}
ns.Bars = B

local K = {
	text = 9, glyph = 10,
	lead = 3,                -- gap between a plugin's glyph and its text
	gap = 14,                -- gap between two plugins
	inset = 8,               -- padding at each end of a bar
	wide = 460, tall = 18,   -- default size of the single bar
	half = 300,              -- default width of a split bar that is not docked wide
	least = 240, most = 1400, -- minimum and maximum width of the single bar
	fewest = 120,            -- minimum width of a split bar
	seam = 4,                -- gap between a bar and the piece it is docked under
	rows = 14,               -- rows in a plugin's list before it scrolls
	lifted = 4,              -- frame levels a dragged plugin is raised above its line
	ends = 0.3,              -- share of the bar's width, at each end, that drops into that end's group
	off = 30,                -- distance past the bar's edge at which a dragged plugin leaves the bar
	back = 12,               -- distance from the bar at which it returns, and from another bar at which that bar takes it
	rest = UI.MOTION.slow,   -- seconds the cursor stays on a bar before that bar opens a gap for a carried bar
	gone = 0.4,              -- alpha of a dragged plugin while a drop would only return it to its bar
	mark = 2,                -- height of the drop marker, in pixels
	shown = 4,               -- seconds a newly enabled plugin with no text shows its label
	flash = 1.2,             -- seconds the highlight on a newly placed plugin takes to fade
	lit = 0.3,               -- starting alpha of that highlight
	extras = 6,              -- number of extra bar slots
	small = 24,              -- minimum width of an extra bar
	quiet = 80,              -- width of an extra bar with no text to show (its Edit Mode outline)
	rise = 24,               -- vertical offset between the default positions of two extra bars
	last = 99,               -- an index past the end of any group: inserts after the last plugin
	priority = 50,           -- a plugin's priority when it sets none (see Least)
	kept = 1000,             -- added to the priority of a plugin pulled out of a bar's tray: hidden last
	trayPad = 4,             -- padding inside a bar's tray, round its rows
	trayFoot = 16,           -- height of a row in the tray's foot
	breath = 0.12,           -- share of its width a bar that picks what it shows keeps free (Fit)
	unordered = 1000,        -- where a plugin a layout's set doesn't name stands in its order
}
B.K = K

-- Extra bar keys: EXTRA["bar1"] = 1, KEYS[1] = "bar1".
local EXTRA, KEYS = {}, {}
for n = 1, K.extras do
	KEYS[n] = "bar" .. n
	EXTRA[KEYS[n]] = n
end
B.KEYS = KEYS

local lines = setmetatable({}, { __mode = "k" })
local boxes = {}   -- HUD pieces by key: "one", "left", "right", "bar1" ...
local live = {}    -- extra bar key -> number of enabled plugins assigned to it
local held = {}    -- extra bar key -> true while a plugin that is not registered, or does not fit this character, is assigned to it
-- State of an extra bar that the core is dragging: .box (its piece), .wide (its content width), .target (the line
-- that has a drop gap open for it), .item (its only plugin, when the drag started on that plugin), .driver.
local hand = {}
B.hand = hand

-- What the bars show: your own bars in the layout in use, or its set (Sets.lua). Read only. A change writes into
-- Mine(), which makes the layout's bars yours first, as they show then.
local Db, Mine = ns.Sets.Db, ns.Sets.Mine
B.Data, B.Mine = Db, Mine

---------------------------------------------------------------------------
-- Layout and plugin assignment
---------------------------------------------------------------------------

-- The main layout that is wanted: db.place, or for "auto" the place ShyDock's console layout reserves ("own"
-- without ShyDock).
function B.Wanted()
	local place = T.db.place
	if place ~= "auto" then return place end
	return Shy.Console.PanelPlace() or "own"
end

-- Whether the bar belongs in ShyXP's row under the action bars. True only while ShyXP has that row free.
function B.RowFree()
	if T.asleep or B.Wanted() ~= "under" then return false end
	local xp = Shy.addons.XP
	return xp ~= nil and xp.UnderFree ~= nil and xp:UnderFree() == true
end

-- Whether you took the bar off that row (Row.lua): it stands where you put it. Reset, it has no place of its own and
-- is the row again.
local FIRST = { id = "shypanel.right" }
function B.Loose()
	if Db().loose ~= true then return false end
	local saved = Shy.HUD.Entry(FIRST)
	return saved ~= nil and (saved.x ~= nil or saved.dockTo ~= nil)
end

-- Whether the bar is rendered in that row.
function B.Under()
	return B.RowFree() and not B.Loose()
end

-- The layouts that show the main bars as pieces. PAIR: the ones with room for two bars. In the others ("top",
-- "foot", and "loose", a bar taken off the row under the action bars) one bar holds every plugin.
local PIECES, PAIR = { own = true, split = true, top = true, foot = true, loose = true }, { own = true, split = true }
function B.Place()
	if T.asleep then return nil end
	if B.RowFree() then return B.Loose() and "loose" or "under" end
	local want = B.Wanted()
	return PIECES[want] and want or "own"
end
-- The place the layout gives the bars, wherever you took them.
local function Given()
	local place = B.Place() or "own"
	return place == "loose" and "under" or place
end

-- Whether the main bars are HUD pieces now: every layout but "under".
local function Main() return PIECES[B.Place()] == true end
local function Split() return B.Place() == "split" end
-- The "Second bar" setting.
local function Second() return Db().second ~= false end
-- Whether the second bar ("left") is shown: the setting is on and the layout has room for two bars.
local function Left() return PAIR[B.Place()] == true and Second() end

-- The room ShyDock's console keeps under chat, the second chat and the damage meter: the height of the tallest of the
-- bar stacks docked there, seams included. nil when no bar is docked under any. Second, the room under the meter
-- alone: it may stand on another window's roof, where only its own bars ask for room.
-- Counted by the piece each bar is docked to, not by where it landed: a bar with no room under chat yet stands over
-- it, and comes down once the console has made the room.
function B.Room()
	if T.asleep then return nil end
	local hud = Shy.HUD
	local chat, second, meter = 0, 0, 0
	for _, box in pairs(boxes) do
		if hud.TakesRoom(box) then
			local to, tall = B.DockedTo(box), K.tall + K.seam
			if to == "chat" then
				chat = chat + tall
			elseif to == "second" then
				second = second + tall
			elseif to == "meter" then
				meter = meter + tall
			end
		end
	end
	local room = math.max(chat, second, meter)
	return room > 0 and room or nil, meter > 0 and meter or nil
end

function B.Live(key) return live[key] ~= nil end

-- Whether bars read from `db` show a plugin you haven't switched: a layout's set, and your bars made from one, show
-- the plugins it names; with no set, the plugins on by default.
local function Named(db, plugin)
	if db.only then return type(db.named) == "table" and db.named[plugin.id] == true end
	return plugin.on ~= false
end
B.Named = Named

-- Whether a plugin is enabled and fits this character.
local function On(plugin)
	if not Panel.Fits(plugin) then return false end
	local db = Db()
	local saved = db.plugins[plugin.id]
	if saved == nil then return Named(db, plugin) end
	return saved == true
end

-- The bar key a plugin is assigned to: an extra bar, else "left" or "right" (used by the split layout). Unmoved:
-- the bar the layout's set puts it on, else its own.
local function Bar(plugin)
	local db = Db()
	local saved = db.bars[plugin.id]
	if saved == "left" or saved == "right" or EXTRA[saved] then return saved end
	local home = type(db.home) == "table" and db.home[plugin.id]
	return home or plugin.bar or "right"
end

-- Whether a line is the one main bar that holds every plugin not on an extra bar: the row under the action bars,
-- or the first bar ("right") while the second bar is not shown.
local function Whole(line)
	local half = line.half
	return not half or (half == "right" and not Left())
end

-- Whether a line renders a plugin. An extra bar renders the plugins assigned to it. With two main bars each
-- renders its own plugins. A main bar that stands alone (Whole) renders both bars' plugins.
local function Holds(line, plugin)
	local bar, half = Bar(plugin), line.half
	if EXTRA[bar] then return half == bar end
	if not half then return true end
	if EXTRA[half] then return false end
	if bar == "left" and not Left() then bar = "right" end
	return bar == half
end

-- Whether a line shows a plugin: it is on and the line holds it, and on a bar that picks what it shows (Fit) it was
-- picked. line.picks: plugin id -> "full" or "short" on such a bar; nil on a bar whose content is yours.
local function Shows(line, plugin)
	if not (On(plugin) and Holds(line, plugin)) then return false end
	local picks = line.picks
	return picks == nil or picks[plugin.id] ~= nil
end

-- Assigns a plugin to a line's bar in db.bars. A main bar that stands alone only clears an extra bar assignment.
-- One of two main bars is saved only when it is not the plugin's default bar.
local function Assign(plugin, line)
	local bars, half = Mine().bars, line.half
	if Whole(line) then
		if EXTRA[bars[plugin.id]] then bars[plugin.id] = nil end
	elseif EXTRA[half] then
		bars[plugin.id] = half
	else
		bars[plugin.id] = half ~= plugin.bar and half or nil
	end
end

-- Frees an extra bar slot. Clears its plugin assignments, its saved order, its colors, its background, its saved
-- position and size, and its visibility rule.
local function Free(key)
	local db = Db()
	for id, at in pairs(db.bars) do
		if at == key then db.bars[id] = nil end
	end
	if type(db.spots) == "table" then db.spots[key] = nil end
	-- (Its colors and its background go with the slot: the next bar there starts as any new bar.)
	if db.tones then db.tones[key] = nil end
	if db.glass then db.glass[key] = nil end
	local box = boxes[key]
	if not box then return end
	if Shy.HUD.IsChanged(box) then Shy.HUD.Forget(box, true) end
	local V = Shy.Visible
	if V and V.Saved and V.Saved(box.id) then V.SetRule(box.id, nil) end
end

-- Holds the extra bars your bars in another layout use (Sets.Others).
function B.Elsewhere(bars)
	for _, key in pairs(bars) do
		if EXTRA[key] then held[key] = true end
	end
end

-- Rebuilds `live` and `held`, then frees every slot that is in neither. A slot assigned to a plugin that is not
-- registered yet, or does not fit this character, is left untouched: it may belong to another character. So is one
-- your bars in another layout use.
local function Census()
	for i = 1, K.extras do live[KEYS[i]], held[KEYS[i]] = nil, nil end
	ns.Sets.Others(B.Elsewhere)
	for id, key in pairs(Db().bars) do
		if EXTRA[key] then
			local plugin = Panel.Get(id)
			if not (plugin and Panel.Fits(plugin)) then
				held[key] = true
			elseif On(plugin) then
				live[key] = (live[key] or 0) + 1
			end
		end
	end
	for i = 1, K.extras do
		local key = KEYS[i]
		if not live[key] and not held[key] then Free(key) end
	end
end

-- The first free extra bar key. nil when all six are used.
function B.Slot()
	for i = 1, K.extras do
		local key = KEYS[i]
		if not live[key] and not held[key] then return key end
	end
	return nil
end

-- Whether a line is an extra bar with exactly one enabled plugin. Dragging that plugin drags the bar.
local function Alone(line)
	return line.extra == true and live[line.half] == 1
end

-- Whether an extra bar still fits its width to its content: the player has not resized it, and it is not docked
-- over or under a piece (there it is as wide as that piece, and lays out like a main bar).
local function Hugs(line)
	return line.extra == true and not Shy.HUD.HasSize(line.box) and not Shy.HUD.DockWide(line.box)
end

-- The width to lay a line out in. An extra bar's line uses its piece's width.
local function Width(line)
	if line.extra then return line.box:GetWidth() end
	return line:GetWidth()
end

-- Whether a line gets plugin refreshes: a visible line, or the line of an extra bar in use. An extra bar is hidden
-- while no plugin on it has text, and must still be refreshed to find out when one does.
local function Heard(line)
	if line:IsVisible() then return true end
	return line.extra == true and live[line.half] ~= nil and not T.asleep
end

-- Whether a line belongs to a bar that is active in the current layout.
local function Used(line)
	if T.asleep then return false end
	local half = line.half
	if EXTRA[half] then return live[half] ~= nil end
	if half == "left" then return Left() end
	if half == "right" then return Main() end
	-- (The line in ShyXP's row under the action bars.)
	return B.Under() and line:IsVisible()
end

-- A bar's name in menus. B.TITLE is an extra bar's piece title, B.SHOWS the label of its visibility setting.
B.EXTRA, B.TITLE, B.SHOWS = "Extra bar %d", "Extra info bar %d", "Extra %d shows"
function B.Name(line)
	local half = line.half
	if EXTRA[half] then return B.EXTRA:format(EXTRA[half]) end
	return half == "left" and "Second bar" or "Info bar"
end

-- The key a line's own settings are saved under (its plugins' positions, its colors, its background): "one" for a
-- main bar that holds every plugin, else "left", "right" or the extra bar's key.
local function Key(line)
	return Whole(line) and "one" or line.half
end

-- The saved drop positions of a line: db.spots[lineKey][pluginId] = { side, n }. `make` creates the table, in
-- your own bars.
local function Spots(line, make)
	local db = make and Mine() or Db()
	local spots = db.spots
	if type(spots) ~= "table" then
		if not make then return nil end
		spots = {}
		db.spots = spots
	end
	local key = Key(line)
	local of = spots[key]
	if not of and make then
		of = {}
		spots[key] = of
	end
	return of
end

-- The group a plugin is in on a line: "left", "mid" or "right". A saved drop position wins. Otherwise: on a bar that
-- picks what it shows, "mid" (Groups balances it), "left" on an extra bar, the plugin's
-- `side` on a main bar that stands alone, its `at` on its default bar of two, and "mid" on the other of the two.
local function Side(line, plugin)
	local of = Spots(line)
	local spot = of and of[plugin.id]
	if spot then return spot.side end
	if line.picks then return "mid" end
	if EXTRA[line.half] then return "left" end
	if Whole(line) then return plugin.side or "mid" end
	return (plugin.bar or "right") == line.half and plugin.at or "mid"
end

-- Whether a bar's content is yours: an extra bar, or a main bar of your own bars in this layout. A main bar on the
-- layout's set picks from it what fits (Fit), and picks again whenever its width or the layout changes. Your bars
-- from an old save are yours bar by bar: a main bar with a choice of yours saved for it (a plugin it holds switched
-- on or off, one moved onto it, an order of its own). One with none picks as before.
local function Chosen(line)
	if line.extra then return true end
	local db = Db()
	if db.defaults then return false end
	local of = Spots(line)
	if of and next(of) then return true end
	for id in pairs(db.plugins) do
		local plugin = Panel.Get(id)
		if plugin and Panel.Fits(plugin) and Holds(line, plugin) then return true end
	end
	for id, bar in pairs(db.bars) do
		local plugin = Panel.Get(id)
		if plugin and not EXTRA[bar] and Panel.Fits(plugin) and Holds(line, plugin) then return true end
	end
	return false
end

-- Makes a bar's content yours before a choice of yours changes it: the layout's bars become your own, and a bar
-- that picked what it shows keeps just that. What it left out is written as off, and where each pick stands as its
-- order.
local function Claim(line)
	if line.extra then return end
	local saved = Mine().plugins
	local picks = line.picks
	if not picks or Chosen(line) then return end
	for _, plugin in ipairs(Panel.List()) do
		if not picks[plugin.id] and saved[plugin.id] == nil and On(plugin) and Holds(line, plugin) then
			saved[plugin.id] = false
		end
	end
	if line.byId and not Spots(line) then B.Stood(line) end
	line.picks = nil
end
-- Claims every bar in use that holds the plugin.
local function ClaimFor(plugin)
	for line in pairs(lines) do
		if Used(line) and Holds(line, plugin) then Claim(line) end
	end
end
B.Claim, B.ClaimFor = Claim, ClaimFor

-- The layout the bars are in: the console's layout while "Wherever fits" follows it and the bars stand where it
-- puts them, else the place. (The row under the action bars taken by the game's own bars: under the map, as there.)
function B.Layout()
	local place = Given()
	if T.db.place == "auto" then
		local now = Shy.Console.Layout()
		if now and now.style and Shy.Console.PanelPlace() == place then return now.style end
	end
	return place
end

-- Changes a setting from a menu or a drag. Goes through its Settings row when there is one, so the Settings window
-- updates and can undo the change.
local function Put(key, value)
	local settings = Shy.Settings
	local m = settings and settings.Entry and settings.Entry("Panel", key)
	if m then return settings.Set(m, value) end
	local db, last = key == "place" and T.db or Mine(), nil
	for part in key:gmatch("[^.]+") do
		if last then db = db[last] end
		last = part
	end
	db[last] = value
	ns.Apply()
end
B.Put = Put

---------------------------------------------------------------------------
-- A line: the frame that renders one bar's plugins
---------------------------------------------------------------------------

-- Colors. A bar is painted "color" (each plugin in the colors it gives: the default), "grey" (the look's quiet
-- ink) or "accent" (your accent color). A plugin may have a choice of its own; without one it follows its bar.
-- db.tones[bar key] and db.tone[plugin id] hold the choices. A warning color (C.alert, C.bad) and the hover color
-- are never replaced. item.tone is "grey", "accent" or nil, set as the item is made and by B.Tones: painting reads
-- no setting.
B.TONES = { { value = "color", text = "Per item" }, { value = "grey", text = "Grey" }, { value = "accent", text = "Accent" } }
local TONE, WHITE = { grey = true, accent = true }, { 1, 1, 1 }
local function ToneOf(line, plugin)
	local db = Db()
	local own = db.tone and db.tone[plugin.id]
	if own == "color" then return nil end
	if TONE[own] then return own end
	local bar = db.tones and db.tones[Key(line)]
	return TONE[bar] and bar or nil
end

local function Ink(item, color)
	local tone = item.tone
	if tone and color ~= C.alert and color ~= C.bad and color ~= C.hot then
		color = tone == "grey" and C.dim or Shy.Theme.Accent
	end
	UI.Ink(item.text, color)
	if item.glyphed then UI.Tint(item.pic, color) end
end

-- Paints an item for its tone: its text and glyph (Ink), and an icon desaturated for "grey" and "accent", tinted
-- with the accent for "accent". Called when the tone or the picture changed, never per frame.
local function Paint(item)
	local tone = item.tone
	if item.picKey and not item.glyphed then
		item.pic:SetDesaturated(tone ~= nil)
		UI.Tint(item.pic, tone == "accent" and Shy.Theme.Accent or WHITE)
	end
	if not item:IsMouseOver() then Ink(item, item.color or C.text) end
end

-- Whether a mouse-up on an item is not a click: the item is being dragged, its press became a drag (UI.Pull: even
-- when the screen is locked and nothing moved), or a HUD piece is in hand.
local function NoClick(item)
	return item.dragged == true or UI.Pull.Dragged(item) or Shy.HUD.InHand()
end

-- The plugin's `secure` value for Shy.GameClick: the game button a left click presses. nil while a mouse-up would
-- not be a click (NoClick), so the secure button over the item presses nothing at the end of a drag.
local function Secure(item)
	if NoClick(item) then return nil end
	return Panel.Call(item.plugin, "secure")
end

B.FIGHT = "that opens once the fight is over."
B.FULL = "All six extra bars are in use."

-- Runs a plugin action under pcall. An error goes to the error handler and does not break the menu.
local function Act(action, owner)
	local ok, err = pcall(action.click, owner)
	if not ok then geterrorhandler()(err) end
end

-- What an item is drawn with, on a bar or in a hover's sample (B.Sample): its picture and its words, in the tone
-- and font of the bar it stands on.
function B.Face(item, line, plugin)
	item.plugin = plugin
	item.pic = item:CreateTexture(nil, "ARTWORK")
	item.pic:SetSize(K.glyph, K.glyph)
	item.pic:SetPoint("LEFT")
	item.pic:Hide()
	item.text = UI.Text(item, "", K.text, false, C.text)
	item.text:SetPoint("LEFT")
	item.text:SetWordWrap(false)
	item.tone, item.thin = ToneOf(line, plugin), line.thin
	if item.thin then item.text:SetFont((GameFontHighlight:GetFont()), K.text, "OUTLINE") end
end

local function Item(line, plugin)
	local item = CreateFrame("Button", nil, line)
	B.Face(item, line, plugin)
	item:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	-- pressed: Shy.GameClick's secure button already handled this left click (the plugin's `secure`).
	item:SetScript("OnClick", function(self, button, _, pressed)
		local p = self.plugin
		-- (This mouse-up ended a drag, or a press that moved: not a click.)
		if NoClick(self) then
			self.dragged = nil
			return
		end
		if button == "RightButton" then return B.Menu(line, self, p) end
		UI.TipHide(self)
		if p.list then return B.List(self, p) end
		if pressed then return end
		if p.secure and not p.click then
			if InCombatLockdown() then T:Print(B.FIGHT) end
			return
		end
		Panel.Call(p, "click", self, button)
	end)
	item:SetScript("OnEnter", function(self)
		-- (No highlight and no tooltip while anything is dragged: a plugin, a bar or another HUD piece.)
		if line.busy or Shy.HUD.InHand() then return end
		local p = self.plugin
		if p.click or p.list or p.secure then Ink(self, C.hot) end
		Panel.Call(p, "tip", self)
	end)
	-- A plugin with `secure`: Shy.GameClick lays a secure button over this item, which presses the game's button.
	if Shy.GameClick then Shy.GameClick.Dress(item, Secure) end
	item:SetScript("OnLeave", function(self)
		if not self.dragged then Ink(self, self.color or C.text) end
		UI.TipHide(self)
	end)
	-- (A press may become a drag. A press with no button name is taken as the left button.)
	item:HookScript("OnMouseDown", function(self, button)
		if button == nil or button == "LeftButton" then B.Press(line, self) end
	end)
	item.line = line
	item:Hide()
	item.up = false
	line.items[#line.items + 1] = item
	return item
end

-- Updates the item's picture: a glyph tinted like its text, or an untinted icon. Returns true when it has one.
local function Picture(item)
	local plugin = item.plugin
	local icon = Panel.Call(plugin, "icon")
	local glyph = not icon and Panel.Call(plugin, "glyph") or nil
	if type(icon) ~= "string" and type(icon) ~= "number" then icon = nil end
	if type(glyph) ~= "string" then glyph = nil end
	local key = icon or glyph
	if key ~= item.picKey then
		item.picKey = key
		item.glyphed = glyph ~= nil
		-- (Its color and desaturation follow in Paint, which Say calls when the picture changed.)
		if icon then
			item.pic:SetTexture(icon)
			local trim = UI.ICON_TRIM
			item.pic:SetTexCoord(trim[1], trim[2], trim[3], trim[4])
		elseif glyph then
			item.pic:SetDesaturated(false)
			Hover.Glyph(item.pic, glyph)
		end
		item.pic:SetShown(key ~= nil)
	end
	return key ~= nil
end

-- Creates an item on the line for every registered plugin that has none yet, and keeps line.items sorted.
local function Fill(line)
	line.byId = line.byId or {}
	local more = false
	for _, plugin in ipairs(Panel.List()) do
		if not line.byId[plugin.id] then
			local item = Item(line, plugin)
			line.byId[plugin.id] = item
			more = true
		end
	end
	if more then table.sort(line.items, function(a, b) return Panel.Before(a.plugin, b.plugin) end) end
end

-- Draws an item's words, picture and color, on a bar and in a hover's sample alike. Returns whether its words or
-- picture changed, its words as drawn and the room before them.
function B.Draw(item, text, color)
	if text ~= nil and type(text) ~= "string" then text = tostring(text) end
	if type(color) ~= "table" then color = nil end
	local was, inked = item.picKey, color ~= item.color
	item.color = color
	local pictured = text ~= nil and Picture(item)
	if item.picKey ~= was then
		Paint(item)
	elseif inked and not item:IsMouseOver() then
		Ink(item, color or C.text)
	end
	if text == item.said and item.picKey == was then return false, text, item.lead end
	item.said = text
	item.text:SetText(text or "")
	local lead = pictured and (K.glyph + (text ~= "" and K.lead or 0)) or 0
	if item.lead ~= lead then
		item.lead = lead
		item.text:ClearAllPoints()
		item.text:SetPoint("LEFT", lead, 0)
	end
	return true, text, lead
end

-- Refreshes one item's text, color and picture. Returns true when its width changed, so the line needs a new
-- layout. An item keeps the room of its widest words (its sample: B.Most), so a change of words never moves the
-- others: a click that mutes the sound leaves the bar as it was. A text of the same length (60 fps, 61 fps) keeps
-- the widest width seen too.
local function Say(line, item)
	local plugin = item.plugin
	local text, color, brief
	if Shows(line, plugin) then
		-- (Picked in brief, or put in brief by a bar short of room: its short form.)
		local picks = line.picks
		-- (In the tray there's room: its words in full.)
		if picks then brief = picks[plugin.id] == "short" else brief = item.form == "short" and not item.inTray end
		text, color = Panel.Call(plugin, brief and "short" or "say")
		-- (No text: its label, dimmed, while it is new (item.shownTill, see B.Show) or in hand.)
		if text == nil and (item.shownTill or item.dragged) then text, color = plugin.label or plugin.id, C.dim end
	end
	local changed, lead
	changed, text, lead = B.Draw(item, text, color)
	if not changed then return false end
	local wide = text and math.ceil(lead + item.text:GetStringWidth()) or nil
	local long = text and #text or nil
	if wide and item.wide and long == item.long and wide < item.wide then wide = item.wide end
	local most = wide and not brief and B.Most(line, item)
	if most and most > wide then wide = most end
	item.long = long
	if wide == item.wide then return false end
	item.wide = wide
	return true
end

-- Anchors, sizes and shows an item. Skips the calls when the anchor, offset and size are unchanged.
local function Stand(line, item, point, x, tall)
	if item.up and item.stoodAt == point and item.stoodX == x and item.stoodW == item.wide and item.stoodH == tall then return end
	item.stoodAt, item.stoodX, item.stoodW, item.stoodH = point, x, item.wide, tall
	item:ClearAllPoints()
	item:SetPoint(point, line, point, x, 0)
	item:SetSize(item.wide, tall)
	if not item.up then
		item.up = true
		item:Show()
	end
end

local function Away(item)
	if item.up ~= false then
		item.up = false
		item:Hide()
	end
end

-- Places divider i at x. Each divider is drawn once on a small frame of its own, so moving it only re-anchors that
-- frame. It is redrawn only when the line's height or the pixel scale changes.
local function Divide(line, i, x, tall)
	local d = line.dividers[i]
	if not d then
		d = CreateFrame("Frame", nil, line)
		d:SetSize(1, 1)
		d.drawn = UI.Divider(d)
		line.dividers[i] = d
	end
	local per = UI.Per(line)
	local pixel = (per and per > 0) and 1 / per or 1
	x = math.floor(x / pixel + 0.5) * pixel
	if d.x ~= x then
		d.x = x
		d:ClearAllPoints()
		d:SetPoint("LEFT", line, "LEFT", x, 0)
	end
	if d.tall ~= tall or d.per ~= per then
		d.tall, d.per = tall, per
		d.drawn:Lay(0, tall)
	end
	if not d.up then
		d.up = true
		d:Show()
	end
end

-- (Scratch tables for the layout, reused so a layout allocates nothing.)
local left, mid, right = {}, {}, {}

local function Span(list)
	local span = 0
	for i = 1, #list do span = span + list[i].wide end
	return span + math.max(0, #list - 1) * K.gap
end

-- `more`: the width of the "+N" control while plugins are hidden. It stands where the bar ends, past the right
-- group, never among the plugins.
-- The minimum bar width for the current groups: the three groups, a gap between each two that are not empty, and
-- the insets. The middle group does not need equal room on both sides (MidAt shifts it off centre when needed).
local function Need(more)
	local l, m, r = Span(left), Span(mid), Span(right)
	if more then r = r + more + (#right > 0 and K.gap or 0) end
	local groups = (l > 0 and 1 or 0) + (m > 0 and 1 or 0) + (r > 0 and 1 or 0)
	return l + m + r + 2 * K.inset + math.max(0, groups - 1) * K.gap
end
local function Fits(width, more)
	return Need(more) <= width
end

-- The x where the middle group starts. l, m, r: the widths of the left, middle and right groups (an end group's
-- width includes the "+N" button when it is on that side). The group is centred on the bar when both end groups
-- leave room for that. Otherwise it is shifted just far enough to keep K.gap from the end group in its way.
local function MidAt(width, l, m, r)
	local x = math.floor((width - m) / 2 + 0.5)
	local least = K.inset + l + (l > 0 and K.gap or 0)
	local most = width - K.inset - r - (r > 0 and K.gap or 0) - m
	if x > most then x = most end
	if x < least then x = least end
	return x
end

-- The index of the plugin in `list` to hide first, and its priority (plugin.priority, default K.priority): the
-- lowest priority. Among equals, the one nearest the bar's right end: in every group that is the last (the right
-- group is laid from its last, at the bar's right edge, inwards).
-- One you pulled out of the bar's tray (item.kept) goes after every other.
local function Least(list)
	local at, low
	for i = #list, 1, -1 do
		local item = list[i]
		local priority = (item.plugin.priority or K.priority) + (item.kept and K.kept or 0)
		if not low or priority < low then at, low = i, priority end
	end
	return at, low
end

-- The group and index of the plugin to hide next: the lowest priority on the bar. Among equals, the one nearest the
-- bar's right end (the right group, then the middle, then the left). Only priorities and places decide it: never
-- which plugin changed or was clicked last.
local function Lowest()
	local list, i, low
	local ri, rp = Least(right)
	if ri then list, i, low = right, ri, rp end
	local mi, mp = Least(mid)
	if mi and (not low or mp < low) then list, i, low = mid, mi, mp end
	local li, lp = Least(left)
	if li and (not low or lp < low) then list, i = left, li end
	return list, i
end

-- Sort order within a group, by rank: a saved index, or one Groups gives a plugin without one by its own order. One
-- with none goes to the inner end of its group: last in the left and middle groups (ByRank), first in the right
-- group (ByRankRight). Ties fall back to the plugins' own order (Panel.Before).
local function ByRank(a, b)
	local x, y = a.rank, b.rank
	if x and y then
		if x ~= y then return x < y end
	elseif x or y then
		return x ~= nil
	end
	return Panel.Before(a.plugin, b.plugin)
end
-- The order a layout's set gives its plugins (Db().order), then their own.
function B.ByOrder(a, b)
	local order = Db().order
	local x, y = order[a.plugin.id] or K.unordered, order[b.plugin.id] or K.unordered
	if x ~= y then return x < y end
	return Panel.Before(a.plugin, b.plugin)
end
local function ByRankRight(a, b)
	local x, y = a.rank, b.rank
	if x and y then
		if x ~= y then return x < y end
	elseif x or y then
		return y ~= nil
	end
	return Panel.Before(a.plugin, b.plugin)
end

-- Returns the "+N" control for n hidden plugins, creating it on first use: the count and a chevron, in the bar's ink,
-- at the bar's end. A click opens its tray (B.Rest); the mouse resting on it only names it ("2 more").
B.MORE = "%d more"
local function More(line, n)
	local more = line.more
	if not more then
		more = CreateFrame("Button", nil, line)
		more.text = UI.Text(more, "", K.text, false, C.dim)
		more.text:SetPoint("LEFT")
		more.text:SetWordWrap(false)
		more.pic = more:CreateTexture(nil, "ARTWORK")
		more.pic:SetSize(K.glyph, K.glyph)
		more.pic:SetPoint("LEFT", more.text, "RIGHT", K.lead, 0)
		Hover.Glyph(more.pic, "up")
		UI.Tint(more.pic, C.dim)
		more:SetScript("OnEnter", function(self)
			if Shy.HUD.InHand() then return end
			UI.Ink(self.text, C.hot)
			UI.Tint(self.pic, C.hot)
			UI.Tip(self, B.MORE:format(self.n), nil, { side = "TOP" })
		end)
		more:SetScript("OnLeave", function(self)
			-- (Lit while its tray is open: the tray hangs from it.)
			if not self.open then
				UI.Ink(self.text, C.dim)
				UI.Tint(self.pic, C.dim)
			end
			UI.TipHide(self)
		end)
		more:SetScript("OnClick", function(self)
			UI.TipHide(self)
			B.Rest(line, self)
		end)
		more:Hide()
		more.up = false
		line.more = more
	end
	if more.n ~= n then
		more.n = n
		more.text:SetText(tostring(n))
		more.wide = math.ceil(more.text:GetStringWidth()) + K.lead + K.glyph
	end
	return more
end

-- Highlights a newly placed plugin: an accent fill behind it that fades over K.flash seconds.
local function Flash(item)
	local glow = item.glow
	if not glow then
		glow = CreateFrame("Frame", nil, item)
		glow:SetPoint("TOPLEFT", -K.gap / 2 + 1, 0)
		glow:SetPoint("BOTTOMRIGHT", K.gap / 2 - 1, 0)
		glow.fill = glow:CreateTexture(nil, "BACKGROUND")
		glow.fill:SetAllPoints()
		Shy.Theme.Paint(glow.fill, C.hot)
		glow.fill:SetAlpha(K.lit)
		item.glow = glow
	end
	if glow.shyOut and glow.shyOut:IsPlaying() then glow.shyOut:Stop() end
	glow:SetAlpha(1)
	glow:Show()
	UI.FadeOut(glow, K.flash)
end
-- Runs an item's pending highlight once the item is shown. During a drag, items are shown again when the line
-- settles.
local function Lit(item)
	if item.flash and item.up then
		item.flash = nil
		Flash(item)
	end
end

-- Fills the scratch groups (left, mid, right) with the line's items that have text, sorted within each group.
-- Hides the items that have none.
local function Groups(line)
	wipe(left)
	wipe(mid)
	wipe(right)
	local of = Spots(line)
	for _, item in ipairs(line.items) do
		if item.wide then
			local side = Side(line, item.plugin)
			local list = side == "left" and left or side == "right" and right or mid
			list[#list + 1] = item
			local spot = of and of[item.plugin.id]
			item.rank, item.kept = spot and spot.n or nil, spot and spot.keep or nil
		else
			Away(item)
		end
	end
	if of then
		-- (One with no saved place stands by its own order among those that have one: just after the one before it.)
		local l, m, r = 0, 0, 0
		for _, plugin in ipairs(Panel.List()) do
			local item = line.byId and line.byId[plugin.id]
			local spot = of[plugin.id]
			local side = spot and spot.side or item and item.wide and Side(line, plugin)
			if side then
				local last = side == "left" and l or side == "right" and r or m
				if spot then
					last = spot.n
				elseif item and item.wide then
					item.rank = last + 0.5
				end
				if side == "left" then l = last elseif side == "right" then r = last else m = last end
			end
		end
		table.sort(left, ByRank)
		table.sort(mid, ByRank)
		table.sort(right, ByRankRight)
	end
	-- (A bar that picks what it shows stands what says something now balanced, in its own order: a third at the
	-- start, a third at the end, the rest centred. One or two stand together in the middle.)
	if line.picks and #left + #right == 0 then
		if Db().order then table.sort(mid, B.ByOrder) end
		local n = #mid
		local ends = math.floor(n / 3)
		if ends == 0 then return end
		for i = 1, ends do
			left[i], right[i] = mid[i], mid[n - ends + i]
		end
		for i = 1, n - 2 * ends do mid[i] = mid[ends + i] end
		for i = n, n - 2 * ends + 1, -1 do mid[i] = nil end
	end
end

-- Writes where each of a picking bar's picks stands now as the bar's order, so the bar made yours keeps its look.
-- One that says nothing now goes where the next one that does stands.
function B.Stood(line)
	Groups(line)
	local n = #left + #mid + #right
	local ends, k, at = math.floor(n / 3), 0, { left = 0, mid = 0, right = 0 }
	local of, picks, items = Spots(line, true), line.picks, line.items
	-- (In the order the bar showed them: its set's.)
	if Db().order then
		local sorted = B.sorted or {}
		B.sorted = sorted
		wipe(sorted)
		for i, item in ipairs(items) do sorted[i] = item end
		table.sort(sorted, B.ByOrder)
		items = sorted
	end
	for _, item in ipairs(items) do
		local id = item.plugin.id
		if picks[id] then
			local side = ends == 0 and "mid" or k < ends and "left" or k >= n - ends and "right" or "mid"
			at[side] = at[side] + 1
			of[id] = { side = side, n = at[side] }
			if item.wide then k = k + 1 end
		end
	end
end

-- The width a line's plugins take, without the bar's insets. (A bar docked over or under a piece is wider than
-- that.)
local function Content(line)
	Groups(line)
	return math.max(0, Need() - 2 * K.inset)
end

-- Sets an extra bar's planned size (Shy.HUD.Made) to the width of the current groups, plus line.grown while a drop
-- gap is open. The core keeps the player's saved width instead when there is one. Call it right after Groups(line).
-- line.fitting blocks the layout that the resize would trigger. Returns the bar's width and height.
local function Hug(line, saying)
	local box = line.box
	local want = saying and math.max(K.small, Need() + (line.grown or 0)) or K.quiet
	line.fitting = true
	Shy.HUD.Made(box, want, K.tall)
	line.fitting = nil
	return box:GetWidth(), box:GetHeight()
end

-- What a main bar shows while its content isn't yours (Chosen). From the plugins it holds that are on by default it
-- takes as many as the bar has room for, the highest priority first, each counted in its briefest form. Then each
-- is shown in full where the room allows, the highest priority first. The bar stays comfortably full: K.breath of
-- its width is kept free. What it leaves out is off, so it never needs a "+N" list. A plugin is measured by the
-- most it says (its `sample`), so nothing is pushed off later.
-- It picks again as its width or the layout changes (B.Apply forgets line.fitW), once the change is done: not
-- while a piece is sized or carried, nor in a fight. line.due marks one that waits. B.fits counts the picks.
B.fits = 0
local fit = { list = {}, pool = {}, tray = {} }
function fit.Before(a, b)
	local x, y = a.priority or K.priority, b.priority or K.priority
	if x ~= y then return x > y end
	return Panel.Before(a, b)
end
function fit.Waits()
	local hud = Shy.HUD
	return InCombatLockdown() or hud.InHand() or (hud.Sizing and hud.Sizing()) == true
end
-- The width an item of the plugin takes with this text: its picture and the words. nil: no text.
function fit.Wide(line, plugin, text)
	if text == nil or issecretvalue(text) then return nil end
	text = tostring(text)
	local m = line.measure
	if not m then
		-- (A measuring string in the line's own font: never shown.)
		m = UI.Text(line, "", K.text, false, C.text)
		if line.thin then m:SetFont((GameFontHighlight:GetFont()), K.text, "OUTLINE") end
		m:Hide()
		line.measure = m
	end
	m:SetText(text)
	local icon = Panel.Call(plugin, "icon")
	local glyph = not icon and Panel.Call(plugin, "glyph") or nil
	local pictured = type(icon) == "string" or type(icon) == "number" or type(glyph) == "string"
	local lead = pictured and (K.glyph + (text ~= "" and K.lead or 0)) or 0
	return math.ceil(lead + (text ~= "" and m:GetStringWidth() or 0))
end
-- The width of the widest words a plugin's sample gives: one text, or a list of what it can say. nil: no sample.
function fit.Sample(line, plugin, sample)
	if type(sample) ~= "table" then return fit.Wide(line, plugin, sample) end
	local most
	for _, text in ipairs(sample) do
		local wide = fit.Wide(line, plugin, text)
		if wide and (not most or wide > most) then most = wide end
	end
	return most
end
-- The room an item keeps for its sample, measured again only when the sample changes. nil: no sample.
function fit.Most(line, item)
	local sample = Panel.Call(item.plugin, "sample")
	if sample ~= item.sampled then
		item.sampled = sample
		item.most = sample ~= nil and fit.Sample(line, item.plugin, sample) or nil
	end
	return item.most
end
-- The room a plugin keeps in full: the wider of what it says now and its sample; its label while it says nothing
-- and has no sample.
function fit.Full(line, plugin)
	local now = fit.Wide(line, plugin, Panel.Call(plugin, "say"))
	local most = fit.Sample(line, plugin, Panel.Call(plugin, "sample"))
	if not now and not most then return fit.Wide(line, plugin, plugin.label or plugin.id) end
	return math.max(now or 0, most or 0)
end
-- Whether a bar may pick a plugin for you: the layout's set shows it (with no set: it is on by default), it fits
-- this character, and no piece on the screen shows what it tells already (the minimap's zone and clock).
function fit.Offered(line, plugin)
	if not (On(plugin) and Holds(line, plugin)) then return false end
	return not (plugin.repeats and Panel.Seen and Panel.Seen(plugin.repeats))
end
B.Keeps, B.Holds, B.Offered, B.Most = fit.Full, Holds, fit.Offered, fit.Most

-- The "+N" set a layout would make (fit.cut, scratch), and the lines that wait to be laid till the mouse leaves.
fit.cut, fit.owed = {}, {}
-- Whether a line keeps its last layout: the "+N" set would change while the mouse is on the line. Else the new set
-- is kept as the line's (line.was: item -> true) and false comes back.
function fit.Held(line, cut)
	local was = line.was
	if not was then
		was = { n = 0 }
		line.was = was
	end
	local same = #cut == was.n
	for i = 1, same and #cut or 0 do
		if not was[cut[i]] then same = false end
	end
	if same then
		line.arranged = nil
		return false
	end
	if line:IsMouseOver() and not line.arranged then
		fit.owed[line] = true
		-- (The "+N" says what it said.)
		if line.more and was.n > 0 then More(line, was.n) end
		return true
	end
	fit.owed[line], line.arranged = nil, nil
	if fit.tray.line == line then fit.tray.Shut() end
	for item in pairs(was) do
		if item ~= "n" then was[item] = nil end
	end
	for i = 1, #cut do was[cut[i]] = true end
	was.n = #cut
	return false
end
-- The width an item takes in full: its words now, or the room it keeps for its widest (its sample).
function fit.FullOf(line, item)
	local wide = fit.Wide(line, item.plugin, Panel.Call(item.plugin, "say")) or 0
	local most = B.Most(line, item)
	return most and most > wide and most or wide
end
-- Which goes first, short of room: the lowest priority (one pulled out of the tray last), then the one nearer the
-- bar's right end.
function fit.Sooner(a, b)
	local x = (a.plugin.priority or K.priority) + (a.kept and K.kept or 0)
	local y = (b.plugin.priority or K.priority) + (b.kept and K.kept or 0)
	if x ~= y then return x < y end
	return a.pos > b.pos
end
-- On a bar of yours short of room, before anything is hidden: its plugins say their short forms, the soonest first
-- (fit.Sooner), till the bar has room. Each is counted at the room it keeps, so a change of what one says decides
-- nothing. Works on the groups Groups left. An item whose form changes is said again in it. Nothing is measured
-- while the bar has room and nothing on it is in brief.
fit.order, fit.groups = {}, { left, mid, right }
function fit.Brief(line, width)
	if line.picks then return end
	local any = false
	for _, list in ipairs(fit.groups) do
		for _, item in ipairs(list) do
			if item.form == "short" then
				any = true
				item.wide = fit.FullOf(line, item)
			end
		end
	end
	if not any and Need() <= width then return end
	local order, n = fit.order, 0
	wipe(order)
	for _, list in ipairs(fit.groups) do
		for _, item in ipairs(list) do
			n = n + 1
			item.pos, order[n] = n, item
		end
	end
	table.sort(order, fit.Sooner)
	for _, item in ipairs(order) do
		if Need() <= width then break end
		local plugin = item.plugin
		if plugin.short then
			local short = fit.Wide(line, plugin, Panel.Call(plugin, "short"))
			if short and short < item.wide then
				item.wide, item.want = short, "short"
			end
		end
	end
	local quiet = false
	for _, item in ipairs(order) do
		local want = item.want
		item.want = nil
		-- (One in the open tray says its words in full there. It is hidden on the bar either way.)
		if item.form ~= want and not item.inTray then
			item.form = want
			Say(line, item)
			if not item.wide then quiet = true end
		end
	end
	-- (One that says nothing now, switched off since the last refresh, leaves its group.)
	if quiet then Groups(line) end
end
-- Picks what a line shows. True when it picked (and its items are to be said again).
local function Fit(line)
	if line.extra then return false end
	if Chosen(line) then
		line.picks, line.fitW, line.due = nil, nil, nil
		return false
	end
	local width = Width(line)
	if not width or width <= 0 then return false end
	if line.picks and line.fitW == width then
		line.due = nil
		return false
	end
	-- (A first pick never waits: the bar shows nothing until it has one.)
	if line.picks and fit.Waits() then
		line.due = true
		return false
	end
	local list = fit.list
	wipe(list)
	for _, plugin in ipairs(Panel.List()) do
		if fit.Offered(line, plugin) then list[#list + 1] = plugin end
	end
	table.sort(list, fit.Before)
	local picks = line.picks or {}
	wipe(picks)
	line.picks, line.fitW, line.due = picks, width, nil
	B.fits = B.fits + 1
	wipe(left)
	wipe(mid)
	wipe(right)
	local room = width * (1 - K.breath)
	-- Which: as many as there is room for, by priority, each counted in its briefest form.
	local n = 0
	for i, plugin in ipairs(list) do
		local p = fit.pool[i] or {}
		fit.pool[i] = p
		p.plugin, p.full = plugin, fit.Full(line, plugin)
		local short = plugin.short and fit.Wide(line, plugin, Panel.Call(plugin, "short"))
		p.short = short and short < p.full and short or nil
		p.wide = p.short or p.full
		-- (Counted as one run: the room a bar needs is the same however its run is split.)
		mid[#mid + 1] = p
		-- (The first one stands while it fits at all: a bar is never empty for want of breathing room.)
		if Need() > room and not (i == 1 and Need() <= width) then
			mid[#mid] = nil
			break
		end
		n = i
		picks[plugin.id] = p.short and "short" or "full"
	end
	-- How: each in full where the room allows, the highest priority first.
	for i = 1, n do
		local p = fit.pool[i]
		if p.short then
			p.wide = p.full
			if Need() <= room then picks[p.plugin.id] = "full" else p.wide = p.short end
		end
	end
	return true
end
B.Fit = Fit

-- Lays the line out. The left and right groups are anchored from the line's ends inward, and the middle group is
-- centred, or shifted off centre when an end group needs the room (MidAt). When the width is too small, plugins
-- are put in brief first (fit.Brief), then hidden one at a time, lowest priority first (Lowest), until the rest fit.
-- The "+N" control stands where the bar ends, and line.cut lists the hidden items (its tray). A divider (UI.Divider)
-- is centred in the gap between two neighbours of the same group. There is none between an end group and the middle
-- group.
function fit.Lay(line)
	local width, tall = line:GetWidth(), line:GetHeight()
	local extra = line.extra
	if not extra and (not width or width <= 0) then return end
	-- (A bar that picks what it shows picks again at a new width.)
	if line.picks and line.fitW ~= width and Fit(line) then
		for _, item in ipairs(line.items) do Say(line, item) end
	end
	Groups(line)
	local saying = #left + #mid + #right > 0
	if extra then width, tall = Hug(line, saying) end
	fit.Brief(line, width)
	local cut = fit.cut
	wipe(cut)
	local more
	-- (Always keep one plugin visible. A bar that picks what it shows has no "+N": what doesn't fit while it waits to
	-- pick again is out of sight till then.)
	while not Fits(width, more and more.wide) and #left + #mid + #right > 1 do
		local list, i = Lowest()
		cut[#cut + 1] = table.remove(list, i)
		if not line.picks then more = More(line, #cut) end
	end
	-- (A new "+N" set waits while the mouse is on the bar: the bar is laid as it was till the mouse leaves. A new set
	-- shuts the tray of the old one.)
	if fit.Held(line, cut) then return end
	local kept = line.cut
	if not kept then
		kept = {}
		line.cut = kept
	end
	wipe(kept)
	for i = 1, #cut do
		if not cut[i].inTray then Away(cut[i]) end
		kept[i] = cut[i]
	end
	local x = K.inset
	for _, item in ipairs(left) do
		Stand(line, item, "LEFT", x, tall)
		x = x + item.wide + K.gap
	end
	x = K.inset
	if more then
		Stand(line, more, "RIGHT", -x, tall)
		x = x + more.wide + K.gap
	elseif line.more then
		Away(line.more)
	end
	for i = #right, 1, -1 do
		Stand(line, right[i], "RIGHT", -x, tall)
		x = x + right[i].wide + K.gap
	end
	local l, r = Span(left), Span(right)
	if more then r = r + more.wide + (#right > 0 and K.gap or 0) end
	local middle = MidAt(width, l, Span(mid), r)
	x = middle
	for _, item in ipairs(mid) do
		Stand(line, item, "LEFT", x, tall)
		x = x + item.wide + K.gap
	end
	-- Dividers: at the centre of each gap, measured from the line's left edge.
	line.dividers = line.dividers or {}
	local n, edge = 0, K.inset
	for i = 2, #left do
		edge = edge + left[i - 1].wide + K.gap
		n = n + 1
		Divide(line, n, edge - K.gap / 2, tall)
	end
	edge = width - K.inset
	for i = #right, 2, -1 do
		edge = edge - right[i].wide - K.gap
		n = n + 1
		Divide(line, n, edge + K.gap / 2, tall)
	end
	edge = middle
	for i = 2, #mid do
		edge = edge + mid[i - 1].wide + K.gap
		n = n + 1
		Divide(line, n, edge - K.gap / 2, tall)
	end
	for i = n + 1, #line.dividers do
		local d = line.dividers[i]
		if d.up then
			d.up = false
			d:Hide()
		end
	end
	-- (An extra bar is shown only while a plugin on it has text. Update its piece when that changes.)
	if extra and line.saying ~= saying then
		line.saying = saying
		line.fitting = true
		Shy.HUD.Update(line.box)
		line.fitting = nil
	end
	-- (Its tray's rows said other words: the tray is as wide as they are.)
	if fit.tray.line == line then fit.tray.Lay() end
end

-- One line is told or laid at a time. The game may size a line in the middle of either (asking whether the mouse is
-- over an item settles its size there and then): the layout that brings waits in fit.later till the work is done.
-- fit.at is when the work began. It holds for that frame alone, so an error can't leave the bars waiting for good.
fit.later = {}
function fit.Busy() return fit.at ~= nil and fit.at == GetTime() end
local function Lay(line)
	-- (During a drag the lane positions the items. Layout resumes when the line settles.)
	if line.busy or line.fitting then return end
	if fit.Busy() then
		fit.later[line] = true
		return
	end
	fit.at = GetTime()
	fit.later[line] = nil
	fit.Lay(line)
	fit.at = nil
	fit.Later()
end
-- Lays the lines that waited.
function fit.Later()
	local line = next(fit.later)
	while line do
		fit.later[line] = nil
		Lay(line)
		line = next(fit.later)
	end
end

-- A line that waited for the mouse is laid once the mouse is off it.
Hover.OnCursor(function()
	if next(fit.owed) == nil then return end
	for line in pairs(fit.owed) do
		if not line:IsMouseOver() then
			fit.owed[line] = nil
			Lay(line)
		end
	end
end)

-- Refreshes the items of a line. id: one plugin id or fact name. nil: every item, followed by a layout.
local function Tell(line, id)
	-- (Items are created on the first refresh, so a line that is never shown creates none.)
	if not line.byId then Fill(line) end
	-- (Told from inside another line's work: that work goes on holding the layouts back.)
	local mine = not fit.Busy()
	if mine then fit.at = GetTime() end
	if id == nil then Fit(line) end
	local moved = false
	for _, item in ipairs(line.items) do
		if (id == nil or item.plugin.id == id or item.plugin.fact == id) and Say(line, item) then moved = true end
	end
	if mine then fit.at = nil end
	if moved or id == nil then Lay(line) end
	if mine then fit.Later() end
end

---------------------------------------------------------------------------
-- Dragging a plugin
---------------------------------------------------------------------------

-- With the HUD unlocked, a pressed plugin is dragged once UI.Pull says the press is a drag. On its own bar it can be
-- dropped in any group, at any index. The core's lane (UI.Lane) slides the other plugins aside, a marker shows the drop position,
-- and the result is saved in db.spots. Past the bar's edge the plugin follows the cursor freely. Over another bar,
-- that bar opens a gap and a drop moves the plugin there. Over empty space it shows a bar background and a drop
-- creates an extra bar. With the HUD locked nothing is dragged, and the bar's padlock flashes.

local SIDES = { "left", "mid", "right" }
local span, count, at = { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }
local sides = { left, mid, right }

local function CursorAt(line)
	local l = line:GetLeft()
	if not l then return nil end
	return GetCursorPosition() / line:GetEffectiveScale() - l
end

-- Computes each group's width without the dragged plugin (plus `extra` in group `on`, when given) and each group's
-- start offset. Returns the line's width.
local function Sides(lane, on, extra)
	local width = Width(lane.line)
	for s = 1, 3 do span[s], count[s] = 0, 0 end
	for _, thing in ipairs(lane.list) do
		if thing ~= lane.carried then
			local s = thing.sideN
			span[s], count[s] = span[s] + thing.w, count[s] + 1
		end
	end
	if on then span[on], count[on] = span[on] + extra, count[on] + 1 end
	for s = 1, 3 do span[s] = span[s] + math.max(0, count[s] - 1) * K.gap end
	at[1] = K.inset
	at[2] = MidAt(width, span[1], span[2], span[3])
	at[3] = width - K.inset - span[3]
	return width
end

-- Shows where a drop lands, at x, `wide` across. x nil hides it. Along its own bar: an accent strip on the bar's
-- foot. From another bar, or a whole bar: the core's landing (UI.Landing). The bar lights, and the shape of what
-- comes stands in the room with its words (line.words, set as the room opens: Aim).
local function Mark(line, x, wide)
	local L = UI.Landing
	if x and line.aimed and L then
		L.Light(line, true, line.box or line, 0)
		L.Tab(line, "BOTTOMLEFT", x, 0, wide, line.extra and line.box:GetHeight() or line:GetHeight(), line.words)
		x = nil
	end
	local mark = line.mark
	if not x then
		if mark and mark.up then
			mark.up = false
			mark:Hide()
		end
		return
	end
	if not mark then
		mark = line:CreateTexture(nil, "OVERLAY")
		Shy.Theme.Paint(mark, C.hot)
		line.mark = mark
	end
	local per = UI.Per(line)
	local pixel = (per and per > 0) and 1 / per or 1
	x = math.floor(x / pixel + 0.5) * pixel
	if mark.x ~= x or mark.wide ~= wide then
		mark.x, mark.wide = x, wide
		mark:ClearAllPoints()
		mark:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT", x, 0)
		mark:SetSize(math.max(pixel, wide), K.mark * pixel)
	end
	if not mark.up then
		mark.up = true
		mark:Show()
	end
end

-- Lane layout callback. A drop position is encoded as group * 100 + index.
local function LaneLay(lane)
	local room = lane.room
	local on, nth = room and math.floor(room / 100), room and room % 100
	local width = Sides(lane, on, lane.wide)
	local mark
	for s = 1, 3 do count[s] = 0 end
	for _, thing in ipairs(lane.list) do
		if thing ~= lane.carried then
			local s = thing.sideN
			count[s] = count[s] + 1
			if on == s and nth == count[s] then
				mark = at[s]
				at[s] = at[s] + lane.wide + K.gap
			end
			thing.to = at[s]
			at[s] = at[s] + thing.w + K.gap
		end
	end
	-- (Past the last plugin of the group: the gap is at the group's end.)
	if on and not mark then mark = at[on] end
	Mark(lane.line, mark, lane.wide)
	return width
end

-- The drop position of a dragged plugin: the group its centre is over and its index in that group, encoded as
-- group * 100 + index. nil while the plugin is off its bar. An extra bar that fits its content only has the left
-- group.
local function LaneFind(lane, x, w)
	local line = lane.line
	if line.off then return nil end
	local width = Sides(lane)
	local middle = x + w / 2
	local s = 2
	if Hugs(line) then
		s = 1
	elseif middle < math.max(width * K.ends, at[1] + span[1] + K.gap) then
		s = 1
	elseif middle > math.min(width * (1 - K.ends), at[3] - K.gap) then
		s = 3
	end
	local nth, edge = 1, at[s]
	for _, thing in ipairs(lane.list) do
		if thing ~= lane.carried and thing.sideN == s then
			if middle > edge + thing.w / 2 then nth = nth + 1 end
			edge = edge + thing.w + K.gap
		end
	end
	return s * 100 + nth
end

-- Lane drop callback. Moves the item to the group and index of `place`, and saves the group's order (B.Seat).
local function LaneLand(lane, thing, place)
	if not place then return end
	local list = lane.list
	local s, nth = math.floor(place / 100), place % 100
	for i, other in ipairs(list) do
		if other == thing then
			table.remove(list, i)
			break
		end
	end
	thing.sideN = s
	local n, to = 0, #list + 1
	for i, other in ipairs(list) do
		if other.sideN == s then
			n = n + 1
			if n == nth then
				to = i
				break
			end
		end
	end
	table.insert(list, to, thing)
	B.Seat(lane.line, thing.plugin, SIDES[s], nth)
end

-- Inserts plugins into a group of a line, in the given order, before the `nth` visible plugin of that group (past
-- the last one: at the end). Then saves the order of the whole group to db.spots. Plugins of the group that have no
-- text keep their relative position.
local seated, moved, single = {}, {}, {}
local function SeatAll(line, list, side, nth)
	if not line.byId then Fill(line) end
	-- (An order of yours: the bar's content is yours.)
	Claim(line)
	local of = Spots(line, true)
	wipe(seated)
	wipe(moved)
	for _, plugin in ipairs(list) do moved[plugin] = true end
	for _, item in ipairs(line.items) do
		local p = item.plugin
		if not moved[p] and Shows(line, p) and Side(line, p) == side then
			local spot = of[p.id]
			item.rank = spot and spot.n or nil
			seated[#seated + 1] = item
		end
	end
	table.sort(seated, side == "right" and ByRankRight or ByRank)
	local to, n, last = nil, 0, 0
	for i, item in ipairs(seated) do
		if item.up then
			n, last = n + 1, i
			if n == nth and not to then to = i end
		end
	end
	to = to or last + 1
	for i, plugin in ipairs(list) do table.insert(seated, to + i - 1, line.byId[plugin.id]) end
	for i, item in ipairs(seated) do
		local id = item.plugin.id
		local spot = of[id]
		if spot then
			spot.side, spot.n = side, i
		else
			spot = { side = side, n = i }
			of[id] = spot
		end
		-- (What you put on the bar yourself stays in sight: the bar's tray takes others first.)
		if moved[item.plugin] then spot.keep = true end
	end
	-- (Your own move: the bar shows it now, even under the mouse.)
	line.arranged = true
end
function B.Seat(line, plugin, side, nth)
	single[1] = plugin
	SeatAll(line, single, side, nth)
end

-- Lane position callback. A dragged plugin that left its bar follows the cursor: line.off is its vertical offset
-- from the bar's centre.
local function LanePut(thing, x)
	local line = thing:GetParent()
	local off = line.off
	if off and line.lane.carried == thing then
		thing.stoodAt = nil
		thing:ClearAllPoints()
		thing:SetPoint("LEFT", line, "LEFT", math.floor(x + 0.5), math.floor(off + 0.5))
		return
	end
	-- (A plugin that went quiet while the lane holds it is hidden. The line lays out again when it settles.)
	if not thing.wide then return Away(thing) end
	Stand(line, thing, "LEFT", math.floor(x + 0.5), line.extra and line.box:GetHeight() or line:GetHeight())
end

local function LaneLift(thing, on)
	thing:SetFrameLevel(thing:GetParent():GetFrameLevel() + (on and K.lifted or 1))
	Ink(thing, on and C.hot or thing.color or C.text)
end

local function NoDividers(line)
	for _, d in ipairs(line.dividers or {}) do
		if d.up then
			d.up = false
			d:Hide()
		end
	end
end

-- Fills the lane's list with the line's visible items, group by group. Each starts at its laid-out position.
local function Gather(line, lane)
	Groups(line)
	local things = lane.list
	wipe(things)
	for s, list in ipairs(sides) do
		for _, other in ipairs(list) do
			if other.up then
				other.w, other.sideN, other.x = other.wide, s, nil
				things[#things + 1] = other
			end
		end
	end
end

-- The visible line, other than `line`, that the cursor is over. The cursor must be within the line's width and at
-- most `reach` above or below it. The nearest line wins.
local function Over(line, reach)
	local x, y = GetCursorPosition()
	local best, near
	for other in pairs(lines) do
		if other ~= line and other:IsVisible() then
			local b, t, l, r = other:GetBottom(), other:GetTop(), other:GetLeft(), other:GetRight()
			if b and t and l and r then
				local s = other:GetEffectiveScale()
				local ox, oy = x / s, y / s
				local d = math.max(b - oy, oy - t, 0)
				if ox >= l and ox <= r and d <= reach and (not near or d < near) then best, near = other, d end
			end
		end
	end
	return best
end

-- Where the cursor has the dragged plugin. Returns nil while it is on its own bar. Otherwise returns the vertical
-- offset from the bar's centre and, if the cursor is over another bar, that bar's line. The plugin leaves its bar
-- when the cursor is over another bar or more than K.off outside its own. It returns only within K.back, so it
-- does not flicker at the edge.
local function Where(line)
	local b, t, l, r = line:GetBottom(), line:GetTop(), line:GetLeft(), line:GetRight()
	if not (b and t and l and r) then return nil end
	local x, y = GetCursorPosition()
	local s = line:GetEffectiveScale()
	x, y = x / s, y / s
	local past = math.max(b - y, y - t, l - x, x - r)
	if past <= 0 then return nil end
	local off = y - (b + t) / 2
	local target = Over(line, K.back)
	if target then return off, target end
	if past <= (line.off and K.back or K.off) then return nil end
	return off
end

-- Shows a bar background behind a dragged plugin: a preview of the extra bar that a drop would create. nil hides
-- it. One frame is shared by all lines. B.GROUND: a bar's ground, as it stands under a plugin alone (here, and in
-- a hover's sample: B.Sample).
B.GROUND = { hud = true, mini = true, slim = true, brackets = false, line = false }
local function Plate(item)
	local plate = B.plate
	if not item then
		if plate and plate.on then
			plate.on = nil
			plate:Hide()
		end
		return
	end
	if not plate then
		plate = CreateFrame("Frame", nil, item)
		UI.Panel(plate, B.GROUND)
		B.plate = plate
	end
	if plate.on == item then return end
	plate.on = item
	plate:SetParent(item)
	plate:ClearAllPoints()
	plate:SetPoint("LEFT", item, "LEFT", -K.inset, 0)
	plate:SetPoint("RIGHT", item, "RIGHT", K.inset, 0)
	plate:SetHeight(K.tall)
	-- (One frame level below the item, so the item's text draws on top.)
	plate:SetFrameLevel(math.max(0, item:GetFrameLevel() - 1))
	plate:Show()
end

-- Sets how a dragged plugin looks: "plate" (bar background: a drop creates an extra bar), "faint" (dimmed: a drop
-- returns it to its bar), or nil (normal).
local function Hang(item, state)
	if item.hung == state then return end
	item.hung = state
	item:SetAlpha(state == "faint" and K.gone or 1)
	Plate(state == "plate" and item or nil)
end

-- Driver step of a line. Updates a running plugin drag, or ends it when the mouse button is released. Steps the
-- lane. Returns true while it must keep running.
local function Run(line, elapsed)
	local lane = line.lane
	if lane.carried then
		if IsMouseButtonDown("LeftButton") then B.Carry(line) else B.LetGo(line) end
	end
	local moving = lane:Step(elapsed)
	-- (No drag, no animation and no open drop gap: return the line to its normal layout.)
	if not moving and line.busy and not lane.carried and not line.aimed then B.Home(line) end
	return moving
end

-- Ends the lane's control of a line. Clears the drag flags, hides the marker, lays the line out and runs pending
-- highlights.
function B.Home(line)
	if not line.busy or line.aimed then return end
	local lane = line.lane
	for _, thing in ipairs(lane.list) do thing.dragged = nil end
	if line.gone then
		line.gone.dragged = nil
		line.gone = nil
	end
	line.busy = nil
	Mark(line)
	Lay(line)
	for _, item in ipairs(line.items) do Lit(item) end
end

local function Lane(line)
	local lane = line.lane
	if lane then return lane end
	lane = UI.Lane({
		gap = K.gap, put = LanePut, lift = LaneLift, lay = LaneLay, find = LaneFind, land = LaneLand,
		-- (Tells the core a plugin is carried: Shy.HUD.InHand() is true, so no hover or tooltip opens anywhere.)
		hand = "panel",
		cursor = function() return CursorAt(line) end,
		-- (Off its bar the plugin is not clamped to the bar's width.)
		hold = function(x, w)
			if line.off then return x end
			return math.max(K.inset, math.min(x, Width(line) - K.inset - w))
		end,
		wake = function() line.driver:Wake() end,
		rest = function() B.Home(line) end,
	})
	lane.line, line.lane = line, lane
	line.driver = Shy.Driver(line, "panel: a plugin carried", function(elapsed) return Run(line, elapsed) end)
	return lane
end

-- Opens a drop gap on `target` at the cursor, for something dragged from another bar. `thing.wide` is the width of
-- the dragged plugin, or of a dragged bar's content. An extra bar that fits its content grows by that width.
-- Unaim closes the gap and returns the drop position it had, and the landing goes out (`keep`: left up for now).
-- The words on the shape to come: a plugin's own, or a bar's when it holds one plugin.
local function Aim(target, thing)
	local lane = Lane(target)
	if not target.aimed then
		if target.busy then return end
		Gather(target, lane)
		target.busy, target.aimed = true, true
		local only = thing.box and Alone(thing.box.line) and thing.item
		target.words = thing.text or (only and only.text) or nil
		if Hugs(target) then
			target.grown = thing.wide + K.gap
			Hug(target, true)
		end
		lane:Set()
		NoDividers(target)
	end
	local x = CursorAt(target)
	if x then lane:Aim(thing.wide, x) end
end
local function Unaim(target, keep)
	if not target.aimed then return nil end
	target.aimed, target.grown, target.words = nil, nil, nil
	local place = target.lane:Unaim()
	target.driver:Wake()
	local L = UI.Landing
	if L and not keep then L.Off() end
	return place
end

-- The carried thing fades right out over a bar it would join: only the shape to come shows (UI.Landing.Over).
function hand.Fade(frame, fade) fade(frame) end

-- Moves a plugin to the extra bar `key` and places that bar with its bottom left corner at x, y (UIParent units),
-- saved as the player's own position. Clears anything saved for an earlier bar in that slot.
local function Raise(plugin, key, x, y)
	ClaimFor(plugin)
	local db = Mine()
	db.bars[plugin.id] = key
	if type(db.spots) == "table" then db.spots[key] = nil end
	Census()
	local box = B.Extra(key)
	if Shy.HUD.IsChanged(box) then Shy.HUD.Forget(box, true) end
	-- (Render the plugin first, so the bar has its final width when it is placed.)
	Tell(box.line)
	Shy.HUD.SetSpot(box, { x = x, y = y })
	ns.Apply()
	B.Show(box.line, plugin.id)
end

-- Starts a core drag (Shy.HUD.TakeUp) of an extra bar from a press on its only plugin. x, y: the point of the bar
-- to keep under the cursor, in screen pixels. Returns false when the core refuses the drag.
-- The bar lines up and shows its seat at every step, as any dragged piece does (hand.Lines). Without that the core
-- only looks for a seat on release, and the bar docks where no outline was shown.
function hand.Lines() return true end
function B.Hand(line, item, x, y)
	item.dragged = true
	UI.TipHide(item)
	if not Shy.HUD.TakeUp(line.box, x, y, hand.Lines) then
		item.dragged = nil
		return false
	end
	hand.item = item
	-- (A plugin with nothing to say keeps its label while in hand: the bar never goes empty under the mouse.)
	Tell(line, item.plugin.id)
	return true
end

-- A bar let go with its plugin: shown where it was let go, its label lit as a new bar's is (B.Show).
local function Landed(item)
	item.dragged = nil
	if item.line then B.Show(item.line, item.plugin.id) end
end

-- One frame of a plugin drag. Updates the target bar, its drop gap, and how the plugin looks.
function B.Carry(line)
	local lane = line.lane
	local item = lane.carried
	local off, target = Where(line)
	if off and Alone(line) then
		-- (The only plugin of an extra bar left the bar. End the plugin drag and drag the whole bar instead.)
		if line.target then
			Unaim(line.target)
			line.target = nil
		end
		line.off = nil
		Hang(item)
		lane:Cancel()
		lane:Snap()
		B.Home(line)
		local s = line:GetEffectiveScale()
		local l, b, t = line:GetLeft() or 0, line:GetBottom() or 0, line:GetTop() or 0
		B.Hand(line, item, (l + (item.x or 0) + (item.wide or 0) / 2) * s, (b + t) / 2 * s)
		return
	end
	line.off = off
	if target ~= line.target then
		if line.target then Unaim(line.target) end
		line.target = target
	end
	if target then Aim(target, item) end
	local state
	if off and target then
		state = not target.aimed and "faint" or nil
	elseif off then
		state = B.Slot() and "plate" or "faint"
	end
	Hang(item, state)
	local L = UI.Landing
	if L then L.Over(item, off and target and target.aimed and target or nil, hand.Fade) end
end

-- Ends a plugin drag. On its own bar: drops it at the marked position. Over another bar: moves it to that bar, at
-- the gap. Over empty space: creates an extra bar at the drop point. With all slots used it returns to its bar
-- and B.FULL is printed.
function B.LetGo(line)
	local lane = line.lane
	local item = lane.carried
	local target, off = line.target, line.off
	line.target, line.off = nil, nil
	Hang(item)
	if not off then
		lane:Drop()
		return
	end
	local plugin = item.plugin
	local place = target and Unaim(target)
	if place then B.Took(target) end
	local key, x, y
	if not target then
		key = B.Slot()
		if key then
			local s, ui = line:GetEffectiveScale(), UIParent:GetEffectiveScale()
			local _, cy = GetCursorPosition()
			x, y = ((line:GetLeft() or 0) + (item.x or 0)) * s / ui - K.inset, cy / ui - K.tall / 2
		else
			T:Print(B.FULL)
		end
	end
	if not (place or key) then
		lane:Cancel()
		return
	end
	lane:Cancel(true)
	for i, thing in ipairs(lane.list) do
		if thing == item then
			table.remove(lane.list, i)
			break
		end
	end
	lane:Lay()
	-- (Keep the item's `dragged` flag until the line settles, so the mouse-up is not handled as a click.)
	line.gone, item.stoodAt = item, nil
	Away(item)
	if place then
		ClaimFor(plugin)
		Claim(target)
		Assign(plugin, target)
		B.Seat(target, plugin, SIDES[math.floor(place / 100)], place % 100)
		ns.Apply()
		B.Show(target, plugin.id)
	else
		Raise(plugin, key, x, y)
	end
end

-- Cancels a drag or an open drop gap on a line that is being hidden. Every plugin snaps back at once.
function B.Settle(line)
	local lane = line.lane
	if not lane or not line.busy then return end
	if line.target then
		Unaim(line.target)
		line.target = nil
	end
	if lane.carried then Hang(lane.carried) end
	if line.aimed then
		line.aimed, line.grown = nil, nil
		lane:Unaim()
	end
	line.off = nil
	lane:Snap()
	B.Home(line)
end

-- A drop took the gap a bar opened: the bar stands at once with what came into it, no closing glide first.
function B.Took(line)
	local lane = line.lane
	if not (lane and line.busy) or line.aimed or lane.carried then return end
	lane:Snap()
	B.Home(line)
end

-- Converts an x offset on a line to a drop position: the group's name and the index in it. nil during a drag.
local function Aimed(line, x)
	if not UI.Lane or line.busy then return nil end
	local lane = Lane(line)
	Gather(line, lane)
	local place = LaneFind(lane, x, 0)
	-- (Only a query: leave the lane empty until a drag starts.)
	wipe(lane.list)
	if not place then return nil end
	return SIDES[math.floor(place / 100)], place % 100
end

-- Enables or disables a plugin from a line's menu. Enabling also assigns it to that line's bar. `x`: the cursor
-- offset on the line when the menu opened. The plugin is inserted there. An enabled plugin is highlighted, with or
-- without `x`.
function B.Pick(line, plugin, on, x)
	-- (Your choice: this bar's content is yours from now on, and so is the one it takes the plugin from.)
	Claim(line)
	ClaimFor(plugin)
	if on then Assign(plugin, line) end
	if on and x then
		local side, nth = Aimed(line, x)
		if side then B.Seat(line, plugin, side, nth) end
	end
	if Db().plugins[plugin.id] ~= on then Put("plugins." .. plugin.id, on) else ns.Apply() end
	if on then B.Show(line, plugin.id) end
end

-- Highlights a plugin that is new on a line or in a new position. If it has no text, it shows its label for
-- K.shown seconds and is then hidden until it has text.
function B.Show(line, id)
	if not line.byId then Fill(line) end
	local item = line.byId[id]
	if not item then return end
	local till = GetTime() + K.shown
	item.shownTill, item.flash = till, true
	if Heard(line) then Tell(line, id) end
	Lit(item)
	C_Timer.After(K.shown, function()
		if item.shownTill ~= till then return end
		item.shownTill = nil
		if Heard(line) then Tell(line, id) end
	end)
end

-- The tray of a bar short of room: the plugins it hides, as they stand on the bar, in a column hung from its "+N"
-- (over it, or under it when the bar is in the screen's top half). Each row is the bar's own item, moved into the
-- tray while it is open: its words stay live, a click and a right click do what they do on the bar, and a drag takes
-- it out onto the bar (B.Lifted). In a fight it works as the bar does: a plugin that opens a game window says it
-- opens after the fight. Its foot offers the ways out: the second bar, a new bar. A click on the "+N" again, a click
-- elsewhere, the bar hiding, or the bar changing what it hides shuts it. Made once; built once per open; at rest
-- nothing runs.
local tray = fit.tray
B.tray = tray
B.SECOND, B.NEW = "Second bar", "New bar"

-- A text row of the tray's foot, made once.
function tray.Foot(i)
	local foot = tray.foot[i]
	if foot then return foot end
	foot = CreateFrame("Button", nil, tray.frame)
	foot.text = UI.Text(foot, "", K.text, false, C.dim)
	foot.text:SetPoint("LEFT")
	foot:SetScript("OnEnter", function(self) UI.Ink(self.text, C.hot) end)
	foot:SetScript("OnLeave", function(self) UI.Ink(self.text, C.dim) end)
	foot:SetScript("OnClick", function(self) self.run(self) end)
	tray.foot[i] = foot
	return foot
end

function tray.Make()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("DIALOG")
	UI.Panel(f, { hud = true, mini = true, slim = true, brackets = false, line = false })
	f:EnableMouse(true)
	f:Hide()
	-- (A press anywhere else shuts it; one in a menu opened from it doesn't.)
	f:SetScript("OnEvent", function()
		if f:IsMouseOver() or (tray.more and tray.more:IsMouseOver()) or UI.MenuOwner() then return end
		tray.Shut()
	end)
	tray.frame, tray.foot = f, {}
	return f
end

-- The ways out of the overflow, as the bar's menu offers them.
function tray.Ways(line)
	local n = 0
	local function Add(text, run)
		n = n + 1
		local foot = tray.Foot(n)
		foot.text:SetText(text)
		foot.run = run
		foot.wide = math.ceil(foot.text:GetStringWidth())
		foot:Show()
	end
	if B.Pairs() and Db().second == false and not line.extra then
		Add(B.SECOND, function()
			tray.Shut()
			Put("second", true)
		end)
	end
	if B.Slot() then
		Add(B.NEW, function(self) UI.DropMenu(self, function(root) B.NewRows(root, line) end) end)
	end
	for i = n + 1, #tray.foot do tray.foot[i]:Hide() end
	return n
end

-- Stands the rows and sizes the tray to them. Asked again as a row's words change width.
function tray.Lay()
	local line, f = tray.line, tray.frame
	local pad, wide, n = K.trayPad, 0, 0
	for _, item in ipairs(line.cut) do
		if item.inTray then
			n = n + 1
			if item.trayAt ~= n or item.trayW ~= item.wide then
				item.trayAt, item.trayW = n, item.wide
				item:ClearAllPoints()
				item:SetPoint("TOPLEFT", f, "TOPLEFT", pad + K.lead, -(pad + (n - 1) * K.tall))
				item:SetSize(item.wide or 0, K.tall)
			end
			wide = math.max(wide, item.wide or 0)
		end
	end
	local y = pad + n * K.tall
	for i = 1, tray.ways do
		local foot = tray.foot[i]
		foot:ClearAllPoints()
		foot:SetPoint("TOPLEFT", f, "TOPLEFT", pad + K.lead, -(y + (i - 1) * K.trayFoot))
		foot:SetSize(foot.wide, K.trayFoot)
		wide = math.max(wide, foot.wide)
	end
	f:SetSize(wide + 2 * (pad + K.lead), y + tray.ways * K.trayFoot + pad)
end

function tray.Open(line, more)
	local f = tray.frame or tray.Make()
	tray.line, tray.more = line, more
	more.open = true
	UI.Ink(more.text, C.hot)
	UI.Tint(more.pic, C.hot)
	for _, item in ipairs(line.cut) do
		item.inTray, item.trayAt, item.stoodAt = true, nil, nil
		item:SetParent(f)
		item.up = true
		Say(line, item)
		item:Show()
	end
	tray.ways = tray.Ways(line)
	tray.Lay()
	-- (Hung over the "+N", or under it in the screen's top half; its chevron points the way it opens.)
	local _, y = more:GetCenter()
	local low = y and y * more:GetEffectiveScale() > UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2
	f:ClearAllPoints()
	if low then
		f:SetPoint("TOPRIGHT", more, "BOTTOMRIGHT", K.inset, -K.seam)
	else
		f:SetPoint("BOTTOMRIGHT", more, "TOPRIGHT", K.inset, K.seam)
	end
	more.pic:SetRotation(low and math.pi or 0)
	f:Show()
	f:RegisterEvent("GLOBAL_MOUSE_DOWN")
end

function tray.Shut()
	local line, more, f = tray.line, tray.more, tray.frame
	if not line then return end
	tray.line, tray.more = nil, nil
	f:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	for _, item in ipairs(line.items) do
		if item.inTray then
			item.inTray, item.trayAt, item.stoodAt = nil, nil, nil
			item:SetParent(line)
			Away(item)
		end
	end
	if more then
		more.open = nil
		more.pic:SetRotation(0)
		if not more:IsMouseOver() then
			UI.Ink(more.text, C.dim)
			UI.Tint(more.pic, C.dim)
		end
	end
	f:Hide()
end

-- A click on the "+N": its tray opens, or shuts if it is open.
function B.Rest(line, more)
	local open = tray.line
	tray.Shut()
	if open == line or not line.cut or #line.cut == 0 then return end
	tray.Open(line, more)
end

-- A row dragged out of the tray: it stands on the bar from now on, hidden last (spots' keep), and the drag goes on
-- from there as on the bar. What ranks lowest takes its place in the tray.
function tray.Out(item)
	local line = item.line
	tray.Shut()
	local of = Spots(line, true)
	local id = item.plugin.id
	local spot = of[id]
	if not spot then
		spot = { side = Side(line, item.plugin), n = K.last }
		of[id] = spot
	end
	spot.keep = true
	Lay(line)
end

-- A press on a plugin. UI.Pull decides whether it is a click or a drag. A drag lifts the plugin (B.Lifted).
function B.Press(line, item)
	-- (A bar pressed on its way somewhere: how far it is from its place is noted, so the point pressed is the one held.)
	local box = line:GetParent()
	if box and box.shyPanel and Shy.HUD.GlidePress then Shy.HUD.GlidePress(box) end
	UI.Pull.Down(item)
end

-- A press on a plugin became a drag: it is no click, and loses its tooltip and highlight. A shown plugin of an idle
-- line is lifted. x, y: where it was pressed, in screen pixels.
function B.Lifted(item, x, y)
	local line = item.line
	if not line then return end
	UI.TipHide(item)
	Ink(item, item.color or C.text)
	if item.inTray then B.tray.Out(item) end
	if UI.Lane and CursorAt(line) then B.Lift(line, item, x, y) end
end

function B.Lift(line, item, x, y)
	if Shy.HUD.Holding() then
		local box = line:GetParent()
		if box.shyPanel and Shy.HUD.OnLocked then Shy.HUD.OnLocked(box) end
		return
	end
	if line.busy or not item.up then return end
	-- (The only plugin of an extra bar has nothing to be reordered with. Drag the whole bar instead.)
	if Alone(line) and B.Hand(line, item, x, y) then return end
	local lane = Lane(line)
	Gather(line, lane)
	line.busy = true
	lane:Set()
	local grab = math.max(0, math.min((CursorAt(line) or item.x) - item.x, item.w))
	if not lane:Lift(item, grab) then
		line.busy = nil
		return
	end
	item.dragged = true
	UI.TipHide(item)
	NoDividers(line)
end

---------------------------------------------------------------------------
-- Splitting off and merging extra bars
---------------------------------------------------------------------------

-- Opens the Edit Mode panel on `box` next frame, while the HUD is unlocked.
local function Focus(box)
	local panel = Shy.HUD.Panel
	if not (box and panel and panel.Open and Shy.HUD.IsUnlocked()) then return end
	C_Timer.After(0, function()
		if box:IsShown() then panel.Open(box) end
	end)
end

-- Moves a plugin to a new extra bar. Beside a bar that is docked, the new bar docks to the same place and joins the
-- stack there. Beside a free bar it is placed K.seam above it, or below it when that bar is in the upper half of the
-- screen. Returns the new bar's piece. Prints B.FULL and returns nil when all slots are used.
function B.Own(line, plugin)
	local key = B.Slot()
	if not key then
		T:Print(B.FULL)
		return nil
	end
	local hud = Shy.HUD
	local host = line.box and hud.HostOf(line.box) or nil
	local side = host and hud.Docked(line.box)
	local s, ui = line:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local l, b, t = line:GetLeft() or 0, line:GetBottom() or 0, line:GetTop() or 0
	local item = line.byId and line.byId[plugin.id]
	local x = (item and item.up and item:GetLeft() or l + K.inset) * s / ui - K.inset
	local low = (b + t) / 2 * s / ui < UIParent:GetHeight() / 2
	Raise(plugin, key, x, low and t * s / ui + K.seam or b * s / ui - K.seam - K.tall)
	local box = boxes[key]
	if box and host and (side == "TOP" or side == "BOTTOM") and not hud.Refused(box, host) then hud.DockTo(box, host, side) end
	return box
end

-- Merges the extra bar `from` into the bar `to`, keeping the plugins' order. With `side` and `nth` they are inserted
-- at that position. Without them they are appended on an extra bar, and take their default positions on a main bar.
local joined = {}
function B.Join(from, to, side, nth)
	if from == to or not from.extra then return end
	if not from.byId then Fill(from) end
	wipe(joined)
	Groups(from)
	for _, list in ipairs(sides) do
		for _, item in ipairs(list) do joined[#joined + 1] = item.plugin end
	end
	-- (Enabled plugins that have no text right now move too.)
	for _, item in ipairs(from.items) do
		local plugin = item.plugin
		if not item.wide and On(plugin) and Holds(from, plugin) then joined[#joined + 1] = plugin end
	end
	if #joined == 0 then return end
	Claim(to)
	for _, plugin in ipairs(joined) do Assign(plugin, to) end
	if not side and to.extra then side, nth = "left", K.last end
	if side then SeatAll(to, joined, side, nth) end
	local was = Shy.HUD.PanelWanted and Shy.HUD.PanelWanted()
	ns.Apply()
	for _, plugin in ipairs(joined) do B.Show(to, plugin.id) end
	if was and was == from.box then Focus(to.box) end
end

-- The lines of every other active bar, main bars first.
local function Rank(line)
	local half = line.half
	return EXTRA[half] and 2 + EXTRA[half] or half == "left" and 1 or half == "right" and 2 or 0
end
function B.Others(line)
	local out = {}
	for other in pairs(lines) do
		if other ~= line and Used(other) then out[#out + 1] = other end
	end
	table.sort(out, function(a, b) return Rank(a) < Rank(b) end)
	return out
end

-- Writes the "Join with" menu: one row per other active bar.
function B.Joins(root, line)
	for _, other in ipairs(B.Others(line)) do
		root:CreateButton(B.Name(other), function() B.Join(line, other) end)
	end
end

-- The main bars' pieces: the first bar ("right") and the second ("left").
local MAIN = { "right", "left" }

-- Clears the saved position, size and docking of the main bars, so each goes back to the place its layout gives
-- it (Shy.HUD.Forget applies that place at once). The extra bars keep theirs. Called when the player picks a
-- layout, and by "Reset the bars".
function B.Rehome()
	for _, which in ipairs(MAIN) do
		local box = boxes[which]
		if box and Shy.HUD.IsChanged(box) then Shy.HUD.Forget(box, true) end
	end
	-- (A bar taken off the row under the action bars goes back to it.)
	local own = ns.Sets.Own()
	if own then own.loose = nil end
end

-- Picks a main layout from a menu. Picking the current layout again still puts moved bars back.
function B.SetPlace(value)
	B.Rehome()
	if T.db.place ~= value then Put("place", value) else ns.Apply() end
end

-- The `apply` of the "Where they go" setting: a layout picked in the Settings window also puts moved bars back.
function B.Placed()
	B.Rehome()
	ns.Apply()
end

-- Whether anything differs from the layout's set: a main bar the player moved or resized, or bars of your own in
-- this layout.
function B.Changed()
	for _, which in ipairs(MAIN) do
		local box = boxes[which]
		if box and Shy.HUD.IsChanged(box) then return true end
	end
	return ns.Sets.Own() ~= nil
end

-- The "Reset the bars" action: nothing of yours is kept for this layout (its extra bars go too), and it is on its
-- newest set again. Moved main bars go back (B.Rehome). The main bars pick from the set what fits the width they
-- have (Fit). Where they go (the "Where they go" setting) is kept, and so are your bars in other layouts.
function B.Back()
	ns.Sets.Reset()
	B.Rehome()
	ns.Apply()
end

-- Driver step while the core drags an extra bar. Opens a drop gap on the bar under the cursor. The cursor must be
-- on that bar (reach 0): next to it, the core only docks the dragged bar. The gap opens once the cursor has stayed
-- on that bar for K.rest seconds, so a bar carried across a stack of bars opens none of them. hand.over: the bar
-- the cursor is on, hand.since: since when. hand.target: the bar whose gap is open. A drop merges into that bar only.
local function Held()
	local box = hand.box
	if not box then return false end
	if not Shy.HUD.IsDragging(box) then
		-- (The drag ended without SHY_HUD_MOVED: the bar did not move.)
		B.Unhand()
		return false
	end
	local over = Over(box.line, 0)
	if over ~= hand.over then
		hand.over, hand.since = over, GetTime()
		if hand.target then
			Unaim(hand.target)
			hand.target = nil
		end
	end
	if over and not hand.target and GetTime() - hand.since >= K.rest then hand.target = over end
	if hand.target then Aim(hand.target, hand) end
	local L = UI.Landing
	if L then L.Over(box, hand.target and hand.target.aimed and hand.target or nil, hand.Fade) end
	return true
end

-- Clears the bar drag state and closes any open drop gap.
function B.Unhand()
	if hand.target then Unaim(hand.target) end
	local item = hand.item
	hand.box, hand.target, hand.item, hand.over = nil, nil, nil, nil
	-- (The drag started on a plugin. Keep its `dragged` flag for one frame so the mouse-up is not handled as a click.)
	if item then
		C_Timer.After(0, function() Landed(item) end)
	end
end

-- Handles the drop of a dragged extra bar. Dropped on a bar whose gap is open (hand.target), it merges into that bar
-- at the gap. Dropped anywhere else it is only placed by the core: nothing happens on release that was not shown
-- before it. The merge runs next frame, after the core has finished dropping the piece. The gap stays open until then,
-- and the bar stays faded out over it: the landing goes out only once it has joined.
local function Dropped(box)
	local from, to, item = box.line, hand.target, hand.item
	hand.box, hand.target, hand.item, hand.over = nil, nil, nil, nil
	C_Timer.After(0, function()
		local place = to and Unaim(to, true)
		if place and Used(to) then
			B.Took(to)
			if item then item.dragged = nil end
			B.Join(from, to, SIDES[math.floor(place / 100)], place % 100)
		elseif item then
			Landed(item)
		end
		local L = UI.Landing
		if L then L.Off() end
	end)
end

function B.Create(parent, half)
	local line = CreateFrame("Frame", nil, parent)
	line.half, line.items = half, {}
	-- (The line in ShyXP's row has no piece of its own, so it handles the right click itself.)
	if not parent.shyPanel then
		line:EnableMouse(true)
		line:SetScript("OnMouseUp", function(self, button)
			if button == "RightButton" then B.Menu(self, self) end
		end)
	end
	line:SetScript("OnSizeChanged", Lay)
	line:SetScript("OnShow", function(self)
		if self:IsVisible() then Tell(self) end
		B.Watch()
	end)
	line:SetScript("OnHide", function(self)
		if B.tray.line == self then B.tray.Shut() end
		B.Settle(self)
		B.Watch()
	end)
	-- (Created hidden. Its plugins are rendered the first time it is shown.)
	line:Hide()
	lines[line] = true
	return line
end

-- Turns Facts sampling on while a refreshed line has an enabled plugin whose `pulse` is true (frame rate, latency,
-- clock), and off otherwise.
function B.Watch()
	local want = false
	for line in pairs(lines) do
		if Heard(line) then
			for _, item in ipairs(line.items) do
				local plugin = item.plugin
				if Shows(line, plugin) and Panel.Call(plugin, "pulse") then want = true end
			end
		end
	end
	Facts.Watch(B, want)
end

-- Runs once a second (SHY_PULSE) while Facts sampling is on. Refreshes each plugin whose `pulse` is true, unless a
-- fact already drives it (timers and coordinates have no fact). Only enabled plugins on a line that gets refreshes
-- are asked, so a disabled plugin costs nothing. Sampling stays on while any plugin still wants it.
local pulsed = {}
function B.Pulse()
	local want = false
	for line in pairs(lines) do
		if Heard(line) then
			local n = 0
			for _, item in ipairs(line.items) do
				local plugin = item.plugin
				if Shows(line, plugin) and Panel.Call(plugin, "pulse") then
					want = true
					if not plugin.fact then
						n = n + 1
						pulsed[n] = plugin.id
					end
				end
			end
			for i = 1, n do
				Tell(line, pulsed[i])
				pulsed[i] = nil
			end
		end
	end
	Facts.Watch(B, want)
end

-- Whether a plugin shows on the bar that holds it now (its Settings row). On no bar, or not for this character:
-- whether it is switched on.
function B.Showing(plugin)
	if Panel.Fits(plugin) then
		for line in pairs(lines) do
			if Used(line) and Holds(line, plugin) then return Shows(line, plugin) end
		end
	end
	local db = Db()
	local saved = db.plugins[plugin.id]
	if saved == nil then return Named(db, plugin) end
	return saved == true
end
-- What its Settings row resets to: on a bar that picks what it shows, whether it was picked; else whether the
-- layout's set shows it (with no set: its default).
function B.Default(plugin)
	for line in pairs(lines) do
		if Used(line) and Holds(line, plugin) and line.picks then return line.picks[plugin.id] ~= nil end
	end
	local S = ns.Sets
	return Named(S.Defaults(S.key, S.Rev(), S.place), plugin)
end
-- Bars that waited to pick again (Fit) pick now: after a fight, or once a piece is let go of.
function B.Due()
	if fit.Waits() then return end
	for line in pairs(lines) do
		if line.due and Heard(line) then Tell(line) end
	end
end

function B.Refresh(id)
	for line in pairs(lines) do
		if Heard(line) then Tell(line, id) end
	end
end

---------------------------------------------------------------------------
-- HUD pieces and menus
---------------------------------------------------------------------------

-- The main layout choices, with the labels every menu and setting uses.
B.PLACES = {
	{ value = "auto", text = "Wherever fits" },
	{ value = "own", text = "Under the map" },
	{ value = "split", text = "Under chat and the meter" },
	{ value = "under", text = "Under your action bars" },
	{ value = "top", text = "Top of the screen" },
	{ value = "foot", text = "Bottom of the screen" },
}

-- The pieces the bars dock under: the minimap, chat, and the damage meter while ShyDock's console is active and
-- the meter is shown.
local function Adopted(frame)
	return frame and Shy.HUD.Adopted(frame) or nil
end

-- The damage meter, while we place it and it is switched on. Shown now or not: one set to show only in combat
-- keeps the bar under it.
local function Meter()
	local meter = _G.DamageMeter
	if not (meter and (Shy.Console.Active() or Shy.Console.MeterHomed())) then return nil end
	if not Shy.HUD.Docks.MeterOn() then return nil end
	return Adopted(meter)
end

local function Map() return Adopted(MinimapCluster) end
local function Chat() return Adopted(ChatFrame1) end
-- The second chat window, while the layout has a home for one and it is up (ShyChat).
local function SecondChat()
	local box = Shy.Console.Active() and Shy.HUD.Find("shychat.second") or nil
	return box and box:IsShown() and box or nil
end
local function Stats() return SecondChat() or Meter() or Map() end

local function Top() return Shy.HUD.ScreenEdge and Shy.HUD.ScreenEdge("top") or nil end
local function Foot() return Shy.HUD.ScreenEdge and Shy.HUD.ScreenEdge("foot") or nil end

-- "Dock this bar": the places one bar can be docked to from its menu. Bars docked to the same place stack there, and
-- the core seats the other pieces docked to it past them (Shy.HUD's `stack`). `short`: the place as a row's value.
B.DOCKS = {
	{ key = "top", text = "Top of the screen", short = "Top", host = Top },
	{ key = "foot", text = "Bottom of the screen", short = "Bottom", host = Foot },
	{ key = "map", text = "Under the map", short = "Map", host = Map },
	{ key = "chat", text = "Under chat", short = "Chat", host = Chat },
	{ key = "second", text = "Under your second chat", short = "Second chat", host = SecondChat },
	{ key = "meter", text = "Under the damage meter", short = "Meter", host = Meter },
}
-- The piece of a B.DOCKS key, nil while it is not on the screen.
function B.Host(key)
	for _, dock in ipairs(B.DOCKS) do
		if dock.key == key then return dock.host() end
	end
	return nil
end
-- The B.DOCKS key of the piece a bar is docked to now, or nil while it is docked to something else or to nothing.
-- (A bar with no room under its piece stands over it. It still counts as docked to that piece.)
function B.DockedTo(box)
	local host, side = Shy.HUD.HostOf(box), Shy.HUD.Docked(box)
	if not host or side == "LEFT" or side == "RIGHT" then return nil end
	for _, dock in ipairs(B.DOCKS) do
		if dock.host() == host then return dock.key end
	end
	return nil
end
-- Docks one bar under the piece of a B.DOCKS key. nil frees it where it stands. Returns false, and prints why,
-- when the core refuses the pair.
function B.DockUnder(box, key)
	-- (Docking a bar is a change: the layout's bars are yours from now on.)
	Mine()
	if not key then
		Shy.HUD.Dock(box, false)
		return true
	end
	for _, dock in ipairs(B.DOCKS) do
		if dock.key == key then
			local host = dock.host()
			local done, why = false, "that isn't on your screen"
			if host then done, why = Shy.HUD.DockTo(box, host, "BOTTOM") end
			if not done then T:Print("That bar can't go there: " .. tostring(why) .. ".") end
			return done
		end
	end
	return false
end
-- Where a bar is docked now, in a word or two: a B.DOCKS place, "On its own", or the piece you stuck it to.
function B.DockSays(box)
	local key = B.DockedTo(box)
	for _, dock in ipairs(B.DOCKS) do
		if dock.key == key then return dock.short end
	end
	local host = Shy.HUD.HostOf(box)
	local title = host and host.title
	if type(title) == "function" then title = title() end
	return host and (type(title) == "string" and title or "Docked") or "On its own"
end
-- Writes the "Dock this bar" rows on `root` (the "Dock this bar" entry): one per place that is on the screen and
-- takes the bar, then "On its own". The entry's value is where the bar is now.
function B.DockRows(root, box)
	if root.SetValue then root:SetValue(function() return B.DockSays(box) end) end
	for _, dock in ipairs(B.DOCKS) do
		local host = dock.host()
		if host and not Shy.HUD.Refused(box, host) then
			root:CreateRadio(dock.text, function() return B.DockedTo(box) == dock.key end, function() B.DockUnder(box, dock.key) end)
		end
	end
	root:CreateRadio("On its own", function() return Shy.HUD.HostOf(box) == nil end, function() B.DockUnder(box, nil) end)
end

---------------------------------------------------------------------------
-- Colors, background, new bars
---------------------------------------------------------------------------

-- Sets item.tone on every built line from the settings, and repaints the items whose tone changed. One pass per
-- change of a setting.
function B.Tones()
	for line in pairs(lines) do
		if line.byId then
			for _, item in ipairs(line.items) do
				local tone = ToneOf(line, item.plugin)
				if tone ~= item.tone then
					item.tone = tone
					Paint(item)
				end
			end
		end
	end
end
-- A bar's colors: "color", "grey" or "accent" (B.TONES).
function B.BarTone(line)
	local saved = Db().tones and Db().tones[Key(line)]
	return TONE[saved] and saved or "color"
end
function B.SetBarTone(line, value)
	local db = Mine()
	db.tones = db.tones or {}
	db.tones[Key(line)] = TONE[value] and value or nil
	B.Tones()
end
-- A plugin's own colors: "color", "grey" or "accent"; nil while it follows its bar.
function B.PluginTone(plugin)
	local saved = Db().tone and Db().tone[plugin.id]
	return (saved == "color" or TONE[saved]) and saved or nil
end
function B.SetPluginTone(plugin, value)
	local db = Mine()
	db.tone = db.tone or {}
	db.tone[plugin.id] = (value == "color" or TONE[value]) and value or nil
	B.Tones()
end

-- A bar's own background strength in percent, 0 (clear) to 100; nil while it follows the Background setting.
function B.Glass(line)
	local saved = Db().glass and Db().glass[Key(line)]
	return type(saved) == "number" and saved or nil
end
-- Applies each bar's background, and outlines the text of a bar whose background is too thin to carry it
-- (UI.GlassThin). Text that changes its outline is measured again.
function B.Grounds()
	for line in pairs(lines) do
		local box = line.box
		if box and UI.SetGlass then
			UI.SetGlass(box, B.Glass(line))
			local thin = UI.GlassThin(box)
			if thin ~= (line.thin or false) then
				line.thin = thin or nil
				for _, item in ipairs(line.items) do
					if (item.thin or false) ~= thin then
						item.thin = thin or nil
						item.text:SetFont((GameFontHighlight:GetFont()), K.text, thin and "OUTLINE" or "")
						item.said = nil
					end
				end
				if line.byId and Heard(line) then Tell(line) end
			end
		end
	end
end
function B.SetGlass(line, percent)
	local db = Mine()
	db.glass = db.glass or {}
	db.glass[Key(line)] = type(percent) == "number" and math.max(0, math.min(100, percent)) or nil
	B.Grounds()
end
-- Writes the "Background" rows on `root` (the "Background" entry): a slider from clear to solid, and a tick that
-- puts the bar back on the Background setting. The entry's value says which it is.
B.GLASS = { step = 5, clear = "Clear", same = "As your UI" }
local function GlassSays(value)
	if value <= 0 then return B.GLASS.clear end
	return ("%d%%"):format(value)
end
function B.GlassRows(root, line)
	local function Now()
		return B.Glass(line) or math.floor(Shy.Theme.Strength() * 100 + 0.5)
	end
	if root.SetValue then
		root:SetValue(function() return B.Glass(line) and GlassSays(B.Glass(line)) or B.GLASS.same end)
	end
	root:CreateSlider("Opacity", 0, 100, B.GLASS.step, Now, function(value) B.SetGlass(line, value) end, { format = GlassSays })
	root:CreateCheckbox("Same as the rest", function() return B.Glass(line) == nil end,
		function() B.SetGlass(line, B.Glass(line) == nil and Now() or nil) end)
end

-- Makes a new extra bar that starts with `plugin`, next to the bar `line`. The plugin is switched on if it was off
-- and moves there from the bar it was on. Returns the new bar's piece, nil when all slots are used.
function B.Fresh(line, plugin)
	if not B.Slot() then
		T:Print(B.FULL)
		return nil
	end
	ClaimFor(plugin)
	if not On(plugin) then Mine().plugins[plugin.id] = true end
	return B.Own(line, plugin)
end
-- Whether the layout has room for two main bars (the "Second bar" switch applies).
function B.Pairs() return PAIR[B.Place()] == true end
-- How many extra bars are in use.
function B.Extras()
	local n = 0
	for i = 1, K.extras do
		if live[KEYS[i]] then n = n + 1 end
	end
	return n
end
-- The main line in use: the first bar, or the row under the action bars. nil while the addon is asleep.
function B.Lead()
	local right = boxes.right
	if right and Used(right.line) then return right.line end
	for line in pairs(lines) do
		if not line.half and Used(line) then return line end
	end
	return nil
end
-- Writes the "New bar" rows on `root`: the plugins a new bar can start with. With every slot in use it says so
-- instead. `line`: the bar the new one goes next to (the main bar when none is given).
function B.NewRows(root, line)
	line = line or B.Lead()
	if not line then return end
	if not B.Slot() then
		root:CreateButton(B.FULL):SetEnabled(false)
		return
	end
	root:CreateSection("Start it with")
	for _, plugin in ipairs(Panel.List()) do
		if Panel.Fits(plugin) then
			local row = root:CreateButton(plugin.label or plugin.id, function() B.Fresh(line, plugin) end)
			row:SetIcon(B.Pictured(plugin))
			-- (Asked as the mouse comes onto the row: the plugin as it would stand on its bar.)
			row:SetTooltip(function() return B.About(plugin, line) end)
		end
	end
end
-- Writes the rows about one bar on its menu: where it is docked, its background, "New bar" (written as it opens),
-- "Join with" on an extra bar, and the "Second bar" switch on a main bar in a layout with room for two.
function B.BarRows(root, line)
	-- (How it looks first, then where it is.)
	if line.box then
		B.GlassRows(root:CreateButton("Background"), line)
		B.DockRows(root:CreateButton("Dock this bar"), line.box)
	end
	local new = root:CreateButton("New bar")
	new:SetColumns(2)
	new:SetLater(function(entry) B.NewRows(entry, line) end)
	if line.extra then
		if #B.Others(line) > 0 then B.Joins(root:CreateButton("Join with"), line) end
	elseif PAIR[B.Place()] then
		root:CreateCheckbox("Second bar", Second, function() Put("second", not Second()) end)
	end
end

-- The headings of the "Show" list, in order. A plugin names one in its `group`. A plugin without one is listed
-- under the last heading.
B.GROUPS = {
	{ key = "people", text = "People" },
	{ key = "character", text = "Character" },
	{ key = "goods", text = "Items and gold" },
	{ key = "world", text = "World" },
	{ key = "system", text = "Game" },
	{ key = "more", text = "More" },
}
local GROUP = {}
for _, group in ipairs(B.GROUPS) do GROUP[group.key] = group end

-- The line of another bar in use that shows the plugin. nil when none does, or it is on `line` itself.
local function Elsewhere(line, plugin)
	if Holds(line, plugin) then return nil end
	for other in pairs(lines) do
		if other ~= line and Used(other) and Shows(other, plugin) then return other end
	end
	return nil
end

-- How many plugins that fit this character a line renders, and how many fit.
local function Shown(line)
	local here, all = 0, 0
	for _, item in ipairs(line.items) do
		local plugin = item.plugin
		if Panel.Fits(plugin) then
			all = all + 1
			if Shows(line, plugin) then here = here + 1 end
		end
	end
	return here, all
end

-- A plugin's picture as a menu icon: its own icon, else its glyph in the dim ink. nil: it has neither.
-- `whole`: for a menu's header block. The icon is a plain file (the block crops an icon's rim itself), and the
-- glyph is in the bright ink.
function B.Pictured(plugin, whole)
	local icon = Panel.Call(plugin, "icon")
	if type(icon) == "string" or type(icon) == "number" then
		if whole then return icon end
		return { icon, coords = UI.ICON_TRIM }
	end
	-- (plugin.mark: the glyph of a plugin that shows none on its bar.)
	local glyph = Panel.Call(plugin, "glyph")
	if type(glyph) ~= "string" then glyph = plugin.mark end
	if type(glyph) == "string" then return { hover = glyph, whole and C.text or C.dim } end
	return nil
end

-- What a plugin says now, for a menu: its words, or nil when it has none or they can't be read.
function B.Saying(plugin)
	local text = Panel.Call(plugin, "say")
	if issecretvalue(text) or text == nil then return nil end
	text = tostring(text)
	return text ~= "" and text or nil
end

-- A plugin as it stands on `line`, in a hover's sample: on a bar's ground, its picture, words and color drawn by
-- the bar's own code (B.Face, B.Draw). With nothing to say, its label dimmed, as a new one shows on a bar. Made once
-- on the hover's frame, drawn again while the hover shows.
function B.Sample(frame, plugin, line)
	local item = frame.item
	if not item then
		local ground = CreateFrame("Frame", nil, frame)
		UI.Panel(ground, B.GROUND)
		ground:SetPoint("LEFT")
		item = CreateFrame("Frame", nil, ground)
		B.Face(item, line, plugin)
		item:SetPoint("LEFT", ground, "LEFT", K.inset, 0)
		frame.ground, frame.item = ground, item
	end
	local text, color = Panel.Call(plugin, "say")
	if text == nil or issecretvalue(text) then text, color = plugin.label or plugin.id, C.dim end
	local _, said, lead = B.Draw(item, text, color)
	-- (Its tone as the bar's is now: a choice made since shows on it.)
	local tone = ToneOf(line, plugin)
	if item.tone ~= tone then
		item.tone = tone
		Paint(item)
	end
	local wide = said and math.ceil((lead or 0) + item.text:GetStringWidth()) or 0
	if frame.wide ~= wide then
		frame.wide = wide
		item:SetSize(wide, K.tall)
		frame.ground:SetSize(wide + 2 * K.inset, K.tall)
	end
end

-- A plugin's hover in the lists that offer it ("Show", "New bar"): the plugin as it stands on the bar, what it
-- does, and `where`, a line on where it is now. Built as the mouse comes onto its row.
function B.About(plugin, line, where)
	local body = { { sample = { key = plugin.id .. ":" .. tostring(line.half), tall = K.tall, live = true,
		set = function(frame) B.Sample(frame, plugin, line) end } } }
	if plugin.desc and plugin.desc ~= "" then body[#body + 1] = { text = plugin.desc } end
	if where then body[#body + 1] = { text = where, color = C.dim } end
	return { card = true, about = plugin, body = body }
end

-- A bar's name in a word or two, for a row of a list: "left", "right", "extra 2".
function B.Short(line)
	local half = line.half
	if EXTRA[half] then return ("extra %d"):format(EXTRA[half]) end
	return half == "left" and "second" or "main"
end

-- Writes the "Show" list: a checkbox per plugin that fits this character, under its group's heading. A row is
-- narrow: a tick, the plugin's picture and its name. Checked: enabled and on this bar. Ticking a plugin that is on
-- another bar moves it here, so its row names that bar in a word. What the plugin says now is in the row's
-- hover, with its description: read only for the row under the mouse, so the list costs nothing while it is open.
-- `aim`: the cursor offset on the bar, where a newly ticked plugin is inserted.
function B.Shows(root, line, aim)
	local by = {}
	for _, item in ipairs(line.items) do
		local plugin = item.plugin
		if Panel.Fits(plugin) then
			local key = GROUP[plugin.group] and plugin.group or "more"
			by[key] = by[key] or {}
			table.insert(by[key], plugin)
		end
	end
	for _, group in ipairs(B.GROUPS) do
		if by[group.key] then root:CreateSection(group.text) end
		for _, plugin in ipairs(by[group.key] or {}) do
			local function Here() return Shows(line, plugin) end
			local entry = root:CreateCheckbox(plugin.label or plugin.id, Here, function() B.Pick(line, plugin, not Here(), aim) end)
			entry:SetIcon(B.Pictured(plugin))
			entry:SetDetail(function()
				local other = Elsewhere(line, plugin)
				return other and B.Short(other) or nil
			end)
			-- The hover is asked only as the mouse comes onto the row: the plugin as it stands on the bar (B.About).
			entry:SetTooltip(function()
				local other = Elsewhere(line, plugin)
				return B.About(plugin, line, other and ("It's on the %s. Tick it to move it here."):format(B.Name(other):lower()))
			end)
		end
	end
end

-- Moves a plugin to another bar. On an extra bar it goes after that bar's last plugin.
function B.Move(plugin, to)
	ClaimFor(plugin)
	Claim(to)
	Assign(plugin, to)
	if to.extra then B.Seat(to, plugin, "left", K.last) end
	ns.Apply()
	B.Show(to, plugin.id)
end

-- Writes the "Colors" row of a bar, or of one plugin on it. The row's value is the choice in use. Its list is the
-- choices as radios: Per item, Grey, Accent (B.TONES). A plugin's list has "Same as bar" first, then the same three.
B.AS_BAR = "Same as bar"
function B.ToneRows(root, line, plugin)
	local function Now()
		if plugin then return B.PluginTone(plugin) end
		return B.BarTone(line)
	end
	local colors = root:CreateButton("Colors")
	colors:SetValue(function()
		local now = Now()
		for _, tone in ipairs(B.TONES) do
			if tone.value == now then return tone.text end
		end
		return B.AS_BAR
	end)
	if plugin then
		colors:CreateRadio(B.AS_BAR, function() return Now() == nil end, function() B.SetPluginTone(plugin, nil) end)
	end
	for _, tone in ipairs(B.TONES) do
		colors:CreateRadio(tone.text, function() return Now() == tone.value end, function()
			if plugin then B.SetPluginTone(plugin, tone.value) else B.SetBarTone(line, tone.value) end
		end)
	end
end

-- Writes a plugin's own rows. Each action is a button, a checkbox (action.on) or a slider (action.slider). The
-- first button is the menu's main action. Then "Colors" (B.ToneRows), "Move to" (every other bar in use, and a
-- bar of its own while a slot is free) and "Hide it".
local function PluginRows(root, line, plugin, owner)
	local main = false
	for _, action in ipairs(Panel.Actions(plugin)) do
		local slider = action.slider
		if slider then
			root:CreateSlider(action.text, slider.min, slider.max, slider.step, slider.get, slider.set, slider)
		elseif action.on then
			root:CreateCheckbox(action.text, action.on, function() Act(action, owner) end)
		else
			local entry = root:CreateButton(action.text, function() Act(action, owner) end)
			-- (An action with `secure` presses the game's button. Its click is the fallback in combat.)
			local attrs = action.secure and Shy.GameClick and Shy.GameClick.Attrs(action.secure)
			if attrs then entry:SetSecure(attrs) end
			if not main then
				main = true
				entry:SetPrimary()
			end
		end
	end
	root:CreateDivider()
	B.ToneRows(root, line, plugin)
	local others = B.Others(line)
	-- (Not offered to the only plugin of an extra bar, or when all slots are used.)
	local own = not Alone(line) and B.Slot() ~= nil
	if #others > 0 or own then
		local move = root:CreateButton("Move to")
		for _, other in ipairs(others) do
			move:CreateButton(B.Name(other), function() B.Move(plugin, other) end)
		end
		if own then move:CreateButton("Its own bar", function() B.Own(line, plugin) end) end
	end
	root:CreateButton("Hide it", function() B.Pick(line, plugin, false) end)
end

-- Writes the right-click menu of a bar, or of one plugin on it.
--   A plugin: a header (its picture, its name, and what it says now), its own rows (PluginRows), then the bar's
--   "Show" under a section with the bar's name, so the rows about the plugin and the row about the bar are apart.
--   A bar: "Show", then B.BarRows ("Dock this bar", "Background", "New bar", "Join with" on an extra bar, "Second
--   bar" on a main bar), and "Reset the bars" while something differs from the defaults.
--   The piece's own menu adds its title above.
--   Both: "Settings" is a tool in the menu's foot strip.
function B.Write(root, line, plugin, owner)
	Fill(line)
	if plugin then
		local title = root:CreateTitle(plugin.label or plugin.id)
		title:SetIcon(B.Pictured(plugin, true))
		title:SetValue(function() return B.Saying(plugin) end)
		PluginRows(root, line, plugin, owner)
		root:CreateSection(B.Name(line))
	end
	-- (The cursor offset on the bar as the menu opens. A plugin enabled from the menu is inserted there.)
	local aim = line:IsMouseOver() and CursorAt(line) or nil
	-- The list is in two columns, and is written only as it opens: the menu itself opens without reading a plugin.
	-- (A flyout shows its whole list while the screen has room: nothing here asks it to scroll.)
	-- (How many are shown is the row's value, written as the value of the row under it is.)
	local show = root:CreateButton("Show")
	show:SetValue(function() return ("%d of %d"):format(Shown(line)) end)
	show:SetColumns(2)
	show:SetLater(function(entry) B.Shows(entry, line, aim) end)
	if not plugin then
		-- The bar's colors, then the rows about the one bar that was clicked (B.BarRows). The layout of all bars
		-- is picked in Settings.
		B.ToneRows(root, line)
		B.BarRows(root, line)
		if B.Changed() then
			local reset = root:CreateButton("Reset the bars", B.Back)
			reset:SetDanger()
			reset:SetConfirm("Click again to reset")
			reset:SetTooltip("Every plugin goes back to its own bar and place. The extra bars go away.")
		end
	end
	root:CreateButton("Settings", function() T:OpenOptions() end):SetTool("options")
end

-- Opens the right-click menu. A plugin's menu is centred on the plugin and never covers it: under it, or above it
-- when the bar is low on the screen. A bar's menu opens at the cursor, clear of the bar in the same way. (A bar
-- that is a piece opens its menu through the piece, which writes the title. This one writes its own.)
function B.Menu(line, owner, plugin)
	local function Write(root)
		if not plugin then root:CreateTitle(B.Name(line)) end
		B.Write(root, line, plugin, owner)
	end
	if not plugin then return UI.ContextMenu(owner, Write, { clear = true }) end
	-- (The plugin's list may be open on the same item. Close it, so this click opens the menu.)
	if UI.MenuOwner() == owner and owner.menuKind ~= "menu" then UI.CloseMenu() end
	owner.menuKind = "menu"
	-- (row: the plugin is shown held down while its menu is open, and the menu hangs from it.)
	UI.DropMenu(owner, Write, { align = "CENTER", row = owner })
end

-- Opens a plugin's list as a menu at its item: the plugin's rows, and an optional footer (items.foot = { left,
-- right }).
function B.List(owner, plugin)
	if UI.MenuOwner() == owner and owner.menuKind ~= "list" then UI.CloseMenu() end
	owner.menuKind = "list"
	local list
	UI.Menu(owner, function()
		list = Panel.Call(plugin, "list", owner)
		if type(list) ~= "table" then list = {} end
		return list
	end, { align = "CENTER", row = owner, rows = K.rows, foot = function()
		local foot = list and list.foot
		if type(foot) == "table" then return foot[1], foot[2] end
	end })
end

-- Builds the Edit Mode panel rows of a bar: a checkbox per plugin that fits this character, then one button that
-- opens the bar's own rows as a menu (B.BarRows: where it is docked, its background, "New bar", "Join with"). The
-- first bar also has the second bar's switch, because a disabled piece cannot be selected in Edit Mode. The button's
-- words say where the bar is docked now.
local function EditPanel(box)
	return function(panel, place, group, width)
		panel.shyPanel = panel.shyPanel or {}
		local own = panel.shyPanel[box]
		local line = box.line
		if not own then
			own = { ticks = {} }
			own.button = UI.Button(panel, "This bar", width, function(self)
				UI.DropMenu(self, function(root) B.BarRows(root, line) end)
			end)
			if box.shyPanel == "right" then
				own.second = group:SwitchRow(panel, "Second bar", Second, function(on) Put("second", on) end,
					{ desc = "A second bar for your friends, gold and bags. Off, they join this one.", width = width,
						height = 20, size = UI.TYPE.body })
			end
			panel.shyPanel[box] = own
		end
		Fill(line)
		for _, item in ipairs(line.items) do
			local plugin = item.plugin
			if Panel.Fits(plugin) then
				local tick = own.ticks[plugin.id]
				if not tick then
					tick = group:SwitchRow(panel, plugin.label or plugin.id, function() return Shows(line, plugin) end,
						function(on) B.Pick(line, plugin, on) end, { desc = plugin.desc, width = width, height = 20, size = UI.TYPE.body })
					own.ticks[plugin.id] = tick
				end
				place(tick, 20)
			end
		end
		-- (The second bar's switch only where the layout has room for two bars.)
		if own.second then
			own.second:SetShown(PAIR[B.Place()] == true)
			if PAIR[B.Place()] then place(own.second, 20) end
		end
		place(own.button, 22)
	end
end

B.EditPanel = EditPanel

local function Make(which, box)
	box.shyPanel = which
	UI.Panel(box, { hud = true, mini = true, slim = true, brackets = false, line = false })
	local line = B.Create(box, which)
	line.box, line.extra = box, EXTRA[which] ~= nil or nil
	line:SetAllPoints(box)
	line:Show()
	box.line = line
	-- (The bar's background drags the piece. A right click on it opens the bar's menu.)
	Shy.HUD.Manage(box, box, function(root) B.Write(root, line) end)
	-- (The piece's menu opens clear of the bar: a menu hung over a bar this thin would cover it.)
	box.menuOpts = { clear = true }
	box.panel = EditPanel(box)
	boxes[which] = box
	return box
end

-- Returns the HUD piece of an extra bar, creating it on first use. Its left and right handles resize its width.
-- Until the player uses them, its width fits its content. It is shown only while a plugin on it has text. In Edit
-- Mode a bar in use with no text is shown as an empty piece.
function B.Extra(key)
	local box = boxes[key]
	if box then return box end
	local n = EXTRA[key]
	local function Up()
		local made = boxes[key]
		return not T.asleep and live[key] ~= nil and made ~= nil and made.line.saying == true
	end
	return Make(key, Shy.HUD.Create({
		id = "shypanel." .. key, group = "screen", addon = ADDON, title = B.TITLE:format(n), shows = true,
		width = K.quiet, height = K.tall, point = { "CENTER", "CENTER", 0, K.rise * (K.extras - n) },
		shown = Up, away = function() return T.asleep or live[key] == nil end,
		empty = function() return not Up() end,
		grip = { flow = true, wide = true, min = { K.small, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
		grab = true, stack = true, apart = true,
		-- (While another bar has a gap open for it, a drop joins that bar: the core shows and takes no seat meanwhile.)
		claims = function() return hand.target ~= nil and hand.box ~= nil and hand.box == boxes[key] end,
	}))
end

-- Shows or hides the two main pieces when the effective layout changes: a setting, or ShyXP's bar position or
-- style (the game's own bars can take the row under the action bars). Each is placed again: the piece a main bar is
-- made to dock to follows the layout.
local stood
function B.Stand()
	if not boxes.right then return end
	local now = (B.Place() or "off") .. (Second() and "" or " alone")
	if now == stood then return end
	stood = now
	if ns.Row then ns.Row.Stand() end
	for _, which in ipairs(MAIN) do
		Shy.HUD.Update(boxes[which])
		Shy.HUD.Apply(boxes[which])
	end
	B.Refresh()
	B.Watch()
end

local placed
function B.Apply()
	-- (The layout in use: what its bars show is your own bars there or its set.)
	ns.Sets.Retarget(B.Layout(), Given())
	-- (What a bar picks may change with any setting: each picks again, once, as it is laid or told.)
	for line in pairs(lines) do line.fitW = nil end
	-- (Recount the extra bars, create the pieces of the ones in use, and update every piece that exists.)
	if boxes.right then
		Census()
		for i = 1, K.extras do
			local key = KEYS[i]
			if live[key] then B.Extra(key) end
			if boxes[key] then Shy.HUD.Update(boxes[key]) end
		end
	end
	B.Stand()
	B.Tones()
	B.Grounds()
	B.Refresh()
	B.Watch()
	if B.Listen then B.Listen() end
	B.Told()
end

-- Fires "SHY_PANEL_PLACE" when the layout, or the room the bars need under chat and the meter (B.Room), changed
-- since it was last fired. In the "under" layout the bar is a row of ShyXP's piece: the event makes ShyXP lay that
-- row out again. ShyDock refits its console for the room.
function B.Told()
	local room, meter = B.Room()
	local now = (B.Place() or "off") .. " " .. B.Wanted() .. " " .. (room or 0) .. " " .. (meter or 0)
	if now ~= placed then
		placed = now
		Shy:Fire("SHY_PANEL_PLACE")
	end
end

-- The place a layout docks each main bar to: the piece (or a function giving it), and the words for it. A layout
-- that names none for the second bar shows one bar.
local HOME = {
	own = { right = Map, left = Map, says = "Under the map" },
	split = { right = Stats, left = Chat, says = function()
		return SecondChat() and "Under your second chat" or Meter() and "Under the damage meter" or "Under the map"
	end,
		left_says = "Under chat" },
	top = { right = Top, says = "Top of the screen" },
	foot = { right = Foot, says = "Bottom of the screen" },
	loose = { right = function() return nil end, says = "Under your action bars" },
}
local function Home(which)
	return function()
		local home = HOME[B.Place()] or HOME.own
		local host = home[which] or home.right
		return host()
	end
end
local function HomeSays(which)
	return function()
		local home = HOME[B.Place()] or HOME.own
		local says = which == "left" and home.left_says or home.says
		if type(says) == "function" then says = says() end
		return says
	end
end

function B.Start()
	-- The two main bars. Each is a `stack` piece: docked over or under a piece it stands nearest to it, takes its
	-- width, and the other pieces docked there (the quests under the map) stand past the bar. The piece each is made
	-- to dock to follows the layout (HOME). The first bar is made first, so it stands nearest the map where both go
	-- under it (pieces that were never docked by hand stand in the order they were made).
	Make("right", Shy.HUD.Create({
		id = "shypanel.right", group = "screen", addon = ADDON, title = "Info bar", shows = true,
		width = K.half, height = K.tall, point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -2, 2 },
		shown = Main, away = function() return not Main() end,
		dock = { to = Home("right"), side = "BOTTOM", wide = true, label = HomeSays("right") },
		grip = { flow = true, min = { K.fewest, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
		grab = true, stack = true, apart = true,
	}))
	Make("left", Shy.HUD.Create({
		id = "shypanel.left", group = "screen", addon = ADDON, title = "Second info bar", shows = true,
		width = K.half, height = K.tall, point = { "BOTTOMLEFT", "BOTTOMLEFT", 2, 2 },
		shown = Left, away = function() return not Left() end,
		switch = { get = Second, set = function(on) Put("second", on) end },
		dock = { to = Home("left"), side = "BOTTOM", wide = true, label = HomeSays("left") },
		grip = { flow = true, min = { K.fewest, K.tall }, max = { K.most, K.tall }, points = { "LEFT", "RIGHT" } },
		grab = true, stack = true, apart = true,
	}))
	B.Apply()
	-- (A bar docked or freed under chat, the second chat or the meter changes the room the console keeps there.)
	Shy:On("SHY_HUD_STACK", function(host)
		if host == Chat() or host == Meter() or host == SecondChat() then B.Told() end
	end)
	-- (The second chat came or went: the bar made to stand under it goes there, or back under the meter.)
	Shy:On("SHY_SECOND_CHAT", function()
		for _, which in ipairs(MAIN) do Shy.HUD.Apply(boxes[which]) end
		B.Told()
	end)

	-- Dragging a whole extra bar: from Edit Mode, from the bar's background, or from its only plugin. While the core
	-- drags it, the bar under the cursor opens a drop gap, and dropping it there merges the two. A resize fires the
	-- same events and is ignored: HUD.IsDragging is false for it.
	hand.driver = Shy.Driver(CreateFrame("Frame"), "panel: a bar carried", Held)
	Shy:On("SHY_HUD_MOVING", function(box)
		-- (A main bar moved or sized by you: once it is let go where it isn't as it starts, the bars are yours.)
		if box and (box == boxes.right or box == boxes.left) then box.lifted = true end
		local line = box and box.line
		if not (line and line.extra and box.shyPanel and Shy.HUD.IsDragging(box)) then return end
		hand.box, hand.wide = box, Content(line)
		hand.driver:Wake()
	end)
	Shy:On("SHY_HUD_MOVED", function(box)
		if box and box.lifted and not Shy.HUD.IsDragging(box) then
			box.lifted = nil
			if Shy.HUD.IsChanged(box) and not ns.Sets.Own() then
				Mine()
				ns.Apply()
			end
		end
		if hand.box == box and not Shy.HUD.IsDragging(box) then Dropped(box) end
		-- (The frame after: the hand and the handle are let go of by then.)
		C_Timer.After(0, B.Due)
	end)
	-- (A bar that waited out a fight to pick what it shows picks as the fight ends.)
	local fight = CreateFrame("Frame")
	fight:RegisterEvent("PLAYER_REGEN_ENABLED")
	fight:SetScript("OnEvent", Shy.Clocked("panel: a fight over", B.Due))
	UI.Pull.On(function(widget, x, y)
		if widget.line and widget.plugin and not T.asleep then B.Lifted(widget, x, y) end
	end)

	Shy:On("SHY_FACT", Shy.Clocked("panel: a fact changed", function(name) B.Refresh(name) end))
	Shy:On("SHY_MONEY", function() B.Refresh("gold") end)
	-- (Theme change: redraw the dividers of visible lines now, and of hidden lines when they are shown.)
	local function Redress(line)
		if not line.byId then return end
		for _, d in ipairs(line.dividers or {}) do d.drawn:Dress() end
		if line:IsVisible() then Tell(line) end
	end
	Shy:On("SHY_THEME", function()
		Shy.EachSeen(lines, Redress)
		-- (The Background setting may have changed: a bar that follows it may now need its words outlined.)
		B.Grounds()
	end)
	Shy:On("SHY_PANEL_SAY", function(id) B.Refresh(id) end)
	-- (A piece that shows a fact itself came or went: a bar that picks picks again, once.)
	Shy:On("SHY_PANEL_SEEN", function()
		for line in pairs(lines) do
			if line.picks then line.fitW = nil end
		end
		B.Refresh()
	end)
	-- Game events that plugins list in `events`. After one fires, its plugins are refreshed once on the next frame,
	-- however many events came. Events are registered only for enabled plugins. UNIT_ events are registered for
	-- the player unit only. Registration runs under pcall, so an event this client lacks is skipped.
	local heard, due = CreateFrame("Frame"), {}
	local Flush = Shy.Shop.Later(Shy.Clocked("panel: a plugin's event", function()
		for id in pairs(due) do
			due[id] = nil
			B.Refresh(id)
		end
		-- (A plugin's timer may have started or stopped.)
		B.Watch()
	end))
	local byEvent, listened = {}, nil   -- event -> { plugin id, ... }; the ids of the enabled plugins at the last registration
	local function Listen()
		local now = ""
		for _, plugin in ipairs(Panel.List()) do
			if plugin.events and On(plugin) then now = now .. plugin.id .. " " end
		end
		if now == listened then return end
		listened = now
		heard:UnregisterAllEvents()
		wipe(byEvent)
		for _, plugin in ipairs(Panel.List()) do
			if On(plugin) then
				for _, event in ipairs(plugin.events or {}) do
					local ids = byEvent[event]
					if not ids then
						ids = {}
						byEvent[event] = ids
						if event:find("^UNIT_") then
							pcall(heard.RegisterUnitEvent, heard, event, "player")
						else
							pcall(heard.RegisterEvent, heard, event)
						end
					end
					ids[#ids + 1] = plugin.id
				end
			end
		end
	end
	B.Listen = Listen
	heard:SetScript("OnEvent", function(_, event)
		local ids = byEvent[event]
		if not ids then return end
		for i = 1, #ids do due[ids[i]] = true end
		Flush()
	end)
	Listen()
	Shy:On("SHY_PULSE", Shy.Clocked("panel: what changes by the second", B.Pulse))
	-- (A plugin registered late: add its item to every line that is built, then re-apply so an extra bar saved for
	-- it is created.)
	Shy:On("SHY_PANEL_PLUGIN", function()
		for line in pairs(lines) do
			if line.byId then Fill(line) end
		end
		B.Apply()
	end)
	-- ShyXP's bars moved, or ShyDock's console was shown or hidden. The row under the action bars may now be free
	-- or taken, and the piece each main bar is made to dock to may have changed (the meter or the minimap).
	Shy:On("SHY_XP_PLACE", B.Apply)
	local function Rehome()
		B.Apply()
		for _, which in ipairs(MAIN) do
			if boxes[which] then Shy.HUD.Apply(boxes[which]) end
		end
	end
	Shy:On("SHY_CONSOLE", Rehome)
	-- The damage meter only affects the right bar's default dock in the split layout and the room under it.
	Shy:On("SHY_METER_HOMED", function()
		if boxes.right and B.Place() == "split" and Shy.HUD.HostOf(boxes.right) ~= Stats() then
			Shy.HUD.Apply(boxes.right)
		end
		B.Told()
	end)
	-- (Our cooldown manager put on the gamepad's screen or taken off: the place it wants turned, so the bars follow.
	-- Only then: the plate tells of every cast.)
	local wanted = B.Wanted()
	local function Turned()
		local now = B.Wanted()
		if now == wanted then return end
		wanted = now
		Rehome()
	end
	for _, event in ipairs({ "SHY_COCKPIT", "SHY_HUD_LAYOUT" }) do Shy:On(event, Turned) end
	-- (A main bar's "Reset place and size": this layout's bars go back on its set as well.)
	-- (Reset place and size on a main bar: the layout's bars as they start too. Its place alone, or its size, not.)
	Shy:On("SHY_HUD_RESET", function(box, what)
		if what == nil and box and (box == boxes.right or box == boxes.left) and ns.Sets.Own() then
			ns.Sets.Reset()
			ns.Apply()
		end
	end)
	-- (A layout being tried may be one with bars of its own.)
	Shy:On("SHY_TRYING", B.Apply)
	-- (A setup just saved: the layout you picked there is on its newest set.)
	Shy:On("SHY_SETUP_SAVED", function()
		ns.Sets.Saved()
		B.Apply()
	end)
	Shy:On("SHY_SLEPT", function(a) if a ~= T then B.Apply() end end)
	Shy:On("SHY_JOINED", function() B.Apply() end)
end
