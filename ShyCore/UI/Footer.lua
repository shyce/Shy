-- Part of Shy.UI: the footer under our windows in gamepad mode. It shows what each button does and binds X, Y, the
-- shoulders and View to it (UI.PadAction). Also the button icons (UI.PadGlyph) and a hint bar for keyboard keys in the
-- same style (UI.KeyLegend). UI.lua lists all the parts.

local _, ns = ...
local P = ns.ui
local UI, Theme, C = Shy.UI, Shy.Theme, Shy.UI.colors
local PAD = P.PAD

-- In gamepad mode the game's navigation handles the d-pad, the triggers and mostly B. The footer handles the rest while
-- the pad is on one of our frames.
--
-- Each button is an override binding to a secure button, so protected actions work. The game sets its override
-- bindings again whenever its focus moves, and the newest one wins, so ours are checked and set again too. Bindings can't
-- change in combat: they're all released when it starts and come back after.
--
-- A is bound too when the pad is on one of our buttons. The navigation's A press isn't a hardware event, so the game
-- would refuse things like buying from a trainer. If a secure button covers the control (UI.SecureOverOf), A is bound to
-- that one.
--
--   UI.PadAction(frame, key, action)   what a button does while the pad is on `frame` or anything inside it. key: "X",
--                                      "Y", "LB", "RB" or "BACK" (View). If several frames set the same key, the one
--                                      nearest to the control wins. A nil action removes it.
--       action.run       function(at, frame). at: the control the pad is on
--       action.text      the text, or function(at, frame) that returns it. Nil or false: not available now
--       action.secure    function(at, frame) that returns attributes for the secure button, for things only the game may
--                        do, such as { type = "click", clickbutton = tile } to use an item. Nil: action.run runs instead
--       action.button    the mouse button to click with ("LeftButton")
--       action.shows     true: only show the text, because the game's binding already does it
--       action.pair      LB and RB with the same pair text ("Tabs") are shown together, with the text once
--       action.off       function(at, frame) that returns true to show it greyed out and leave the button alone
--     "A" and "B" work too. Without an action they say "Select" and "Close". With text = false they say nothing. With
--     only a text they still do what they always do. With run or secure they do that instead
--   UI.PadStick(frame, opts)           what the right stick does while the pad is on `frame` or anything inside it, outside
--                                      combat. The camera doesn't move then. The frame nearest to the control wins.
--       opts.text        the text, or function(at, frame) that returns it. Nil: not available now
--       opts.move        function(x, y, elapsed), every frame while it's tilted. x: right, y: up, both -1 to 1
--   UI.PadTabs(strip)                  LB and RB switch between the tabs of a UI.Tabs strip, unless something nearer uses
--                                      them
--   UI.PadStep(panel, to, back)        moves the pad to `to` in a window with several steps, such as from a flight to the
--                                      Fly button. B then goes back to `back` once, instead of closing
--   UI.PadStepOf(at) -> whether B goes back a step from this control
--   UI.PadHost(frame, opts)            shows our footer for one of the game's frames, such as a chat box, instead of the
--                                      game's. opts = false removes it
--       opts.align       "LEFT" to line it up with the left edge. Centered by default
--       opts.anchor      the frame to put the footer under, or function(frame) that returns it. By default opts.panel, else
--                        the frame
--       opts.panel       the frame the game's navigation focuses, if it isn't this one (the chat window of a chat box). When
--                        it gets the focus, the pad moves to our frame once
--       opts.on(frame), opts.off(frame)   called when the footer appears there and when it goes away
--       opts.game, opts.quiet   set both for a game window with a page of ours in it: the game's footer is faded, and its
--                        text isn't used
--       opts.back        B's text ("Back")
--   UI.PadGame(frame, on)              for a game window we've restyled: fades the game's footer and shows the same text in
--                                      ours. The buttons stay the game's. on = false puts it back
--   UI.PadPress(control, command)      makes A run a game binding, such as TOGGLEGAMEMENU, while the pad is on `control`.
--                                      Nil removes it
--   UI.PadPressing(control) -> whether A is bound to that now
--   UI.PadFooter() -> the footer's frame
--   UI.PadFootSoon()                   updates the footer next frame. Call it when something changed what a button does
--   UI.PadFootNow()                    the same, right now
local FOOT = {
	-- The order of the game's footers (PromptedBindingFooter).
	ORDER = { "A", "X", "Y", "DPAD", "LB", "RB", "LT", "RT", "LS", "RS", "BACK", "START", "B" },
	-- BACK is View. When we don't use it, the game's binding switches between its interface and the world.
	KEY = { A = "PAD1", X = "PAD3", Y = "PAD4", LB = "PADLSHOULDER", RB = "PADRSHOULDER", BACK = "PADBACK", B = "PAD2",
		DPAD = "DIRPAD", LT = "PADLTRIGGER", RT = "PADRTRIGGER", LS = "PADLSTICK", RS = "PADRSTICK", START = "PADFORWARD" },
	-- Only shown, never bound. They come from the game's footers (UI.PadGame).
	SAID = { DPAD = true, LT = true, RT = true, LS = true, RS = true, START = true },
	-- The game's names for the buttons (GamepadConstants) -> ours.
	GAME = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
		PADLTRIGGER = "LT", PADRTRIGGER = "RT", PADBACK = "BACK", PADFORWARD = "START",
		DIRPAD = "DPAD", DIRPADHORIZONTAL = "DPAD", DIRPADVERTICAL = "DPAD",
		PADDUP = "DPAD", PADDDOWN = "DPAD", PADDLEFT = "DPAD", PADDRIGHT = "DPAD",
		PADLSTICK = "LS", PADLSTICKAXIS = "LS", PADRSTICK = "RS", PADRSTICKAXIS = "RS",
		["<right-stick-vertical>"] = "RS", ["<right-stick-horizontal>"] = "RS" },
	-- The icon for a game name that isn't a pad key.
	GAMEGLYPH = { ["<right-stick-vertical>"] = "PADRSTICKAXIS", ["<right-stick-horizontal>"] = "PADRSTICKAXIS" },
	PAIRS = { LB = "RB", LT = "RT" },   -- can be shown together, with the text once
	DIM = 0.5,   -- alpha when greyed out, as in the game's InputPromptMixin:DisablePrompt
	presses = setmetatable({}, { __mode = "k" }),   -- control -> binding command (UI.PadPress)
	glyphs = {}, dim = {}, paired = {}, second = {}, faded = setmetatable({}, { __mode = "k" }),
	BOUND = { "X", "Y", "LB", "RB", "BACK" },
	HELD = { "A", "B", "X", "Y", "LB", "RB", "BACK" },   -- all the keys the footer can bind
	steps = setmetatable({}, { __mode = "k" }),   -- control -> { panel, back } (UI.PadStep)
	hosts = setmetatable({}, { __mode = "k" }),   -- the game's frame -> opts (UI.PadHost)
	panels = setmetatable({}, { __mode = "k" }),  -- opts.panel -> its host
	-- H: the footer's height. GLYPH: an icon's size, the game's is also 24. GAP: between prompts. SIDE: padding at the
	-- ends. APART: between an icon and its text. OFF: between the footer and the window.
	H = 36, GLYPH = 24, GAP = 18, SIDE = 12, APART = 6, OFF = 6,
	CHECK = 0.5,   -- seconds between checks of the bindings
	actions = setmetatable({}, { __mode = "k" }),   -- frame -> { [key] = action }
	strips = setmetatable({}, { __mode = "k" }),
	sticks = setmetatable({}, { __mode = "k" }),   -- frame -> opts (UI.PadStick)
	stickSaid = { shows = true },                  -- the action that shows the stick's text
	DEAD = 0.2,                                    -- a smaller tilt of the stick counts as none
	-- By key. now: its action. from: the frame that set it. words: its text. set: the attributes on its secure button.
	-- want: the binding it should have. has: the one we set. saw: what GetBindingAction returned right after.
	now = {}, from = {}, words = {}, set = {}, want = {}, has = {}, saw = {}, NONE = {},
	up = {}, gameSaid = {}, armStr = {}, cmdStr = {},
	NAME = { A = "ShyPadFootA", B = "ShyPadFootB", X = "ShyPadFootX", Y = "ShyPadFootY",
		LB = "ShyPadFootLB", RB = "ShyPadFootRB", BACK = "ShyPadFootBACK" },
	SEC_NAME = { A = "ShyPadFootAPress", B = "ShyPadFootBPress", X = "ShyPadFootX", Y = "ShyPadFootY",
		LB = "ShyPadFootLB", RB = "ShyPadFootRB", BACK = "ShyPadFootBACK" },
	CLICK_A = "ShyPadFootA:LeftButton", CLICK_B = "ShyPadFootB:LeftButton",
	ANCHOR_TOP = { [false] = "TOP", [true] = "TOPLEFT" },
	ANCHOR_BOT = { [false] = "BOTTOM", [true] = "BOTTOMLEFT" },
}

-- The two kinds of strings in FOOT.want, cached: "cmd:TOGGLEGAMEMENU" for a binding command, "ShyPadFootX:LeftButton" to
-- click a button.
local function CmdStr(command)
	local s = FOOT.cmdStr[command]
	if not s then
		s = "cmd:" .. command
		FOOT.cmdStr[command] = s
	end
	return s
end

local function ArmStr(key, button)
	local byKey = FOOT.armStr[key]
	if not byKey then
		byKey = {}
		FOOT.armStr[key] = byKey
	end
	local s = byKey[button]
	if not s then
		s = FOOT.SecureName(key) .. ":" .. button
		byKey[button] = s
	end
	return s
end

-- Default text for A and B. False means no text.
local function OwnWord(words, key, own)
	if words[key] == nil then words[key] = own end
	if words[key] == false then words[key] = nil end
end

function UI.PadAction(frame, key, action)
	if not FOOT.KEY[key] or FOOT.SAID[key] then error("UI.PadAction: no such key " .. tostring(key), 2) end
	local list = FOOT.actions[frame]
	if not list then
		if not action then return end
		list = {}
		FOOT.actions[frame] = list
	end
	list[key] = action
	FOOT.dirty = true
	FOOT.Wake()
end

function UI.PadTabs(strip) FOOT.strips[strip] = true end

function UI.PadStick(frame, opts)
	FOOT.sticks[frame] = opts
	FOOT.dirty = true
	FOOT.Wake()
end
-- Listens to the right stick for these opts, or stops with nil. EnableGamePadStick is protected in combat. FOOT.Off runs
-- just before a fight, so the listener is always off during one.
function FOOT.Tilt(opts)
	if opts == FOOT.stick then return end
	local listener = FOOT.listener
	if InCombatLockdown() or not (opts or listener) then return end
	FOOT.stick, FOOT.tiltX, FOOT.tiltY = opts, 0, 0
	if not listener then
		listener = CreateFrame("Frame", nil, UIParent)
		listener:SetSize(1, 1)
		listener:SetPoint("TOPLEFT")
		listener:SetFrameStrata("TOOLTIP")   -- before the game's listeners
		FOOT.listener = listener
		local tilted = Shy.Driver(listener, "ui: the gamepad's right stick", function(elapsed)
			local stick, x, y = FOOT.stick, FOOT.tiltX, FOOT.tiltY
			local far = math.sqrt(x * x + y * y)
			if not stick or far <= FOOT.DEAD then return false end
			-- From 0 at the edge of the dead zone to 1.
			local k = math.min(1, (far - FOOT.DEAD) / (1 - FOOT.DEAD)) / far
			stick.move(x * k, y * k, elapsed or 0)
			return true
		end)
		-- Returning true passes the stick on to the game.
		listener:SetScript("OnGamePadStick", function(_, name, x, y)
			if name ~= "Camera" or not FOOT.stick then return true end
			FOOT.tiltX, FOOT.tiltY = x, y
			tilted:Wake()
			return false
		end)
	end
	listener:EnableGamePadStick(opts ~= nil)
end

function UI.PadHost(frame, opts)
	if opts == false then
		if FOOT.hosted == frame then FOOT.Host(nil) end
		FOOT.hosts[frame] = nil
		FOOT.dirty = true
		return
	end
	opts = opts or {}
	if opts.quiet and not opts.on then opts.on, opts.off = FOOT.GameAway, FOOT.GameBack end
	FOOT.hosts[frame] = opts
	if opts.panel then FOOT.panels[opts.panel] = frame end
	FOOT.dirty = true
end

-- Finds the game's footer (made by InputPromptLegends.CreateInputLegend): the shown one nearest to the control, going up as
-- far as `host`.
local function LegendIn(...)
	for i = 1, select("#", ...) do
		local child = select(i, ...)
		if type(rawget(child, "promptFrames")) == "table" and rawget(child, "promptContainerFrame") and child:IsShown() then
			return child
		end
	end
end
function FOOT.GameLegend(at, host)
	local f = at
	while f do
		local legend = LegendIn(f:GetChildren())
		if legend then return legend end
		if f == host then return nil end
		f = f:GetParent()
	end
end
-- Hide the game's footer and bring it back, by alpha only.
function FOOT.GameAway()
	local legend = FOOT.legend
	if legend and not FOOT.faded[legend] then
		FOOT.faded[legend] = legend:GetAlpha()
		legend:SetAlpha(0)
	end
end
function FOOT.GameBack()
	for legend, alpha in pairs(FOOT.faded) do
		legend:SetAlpha(alpha)
		FOOT.faded[legend] = nil
	end
end
FOOT.GAMEHOST = { game = true, on = FOOT.GameAway, off = FOOT.GameBack }
function UI.PadGame(frame, on)
	if on then
		if FOOT.hosts[frame] ~= FOOT.GAMEHOST then UI.PadHost(frame, FOOT.GAMEHOST) end
		return
	end
	if FOOT.hosts[frame] ~= FOOT.GAMEHOST then return end
	if FOOT.hosted == frame then FOOT.Host(nil) end
	FOOT.hosts[frame] = nil
	FOOT.dirty = true
end

-- Copies the game's prompts into ours, for the keys we don't use. The game greys out a prompt by lowering its alpha.
local function Plain(text)
	if type(text) ~= "string" or issecretvalue(text) then return nil end
	if text:find("|", 1, true) then text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
	return text ~= "" and text or nil
end
function FOOT.ReadGame(legend, now, from)
	local frames = rawget(legend, "promptFrames")
	for _, name in ipairs(rawget(legend, "promptFramesAddOrder") or FOOT.NONE) do
		local prompt = frames[name]
		if prompt and prompt:IsShown() then
			local desc = rawget(prompt, "ControlDescText")
			local fs = type(desc) == "table" and rawget(desc, "FontString") or nil
			local words = Plain(fs and fs:GetText())
			local icons = rawget(prompt, "InputIcons") or FOOT.NONE
			local first = type(icons[1]) == "table" and rawget(icons[1], "mappedButtonKey") or nil
			local second = type(icons[2]) == "table" and rawget(icons[2], "mappedButtonKey") or nil
			local key = FOOT.GAME[first]
			if words and key and now[key] == nil then
				local alpha = desc:GetAlpha()
				local dim = not issecretvalue(alpha) and alpha < 0.75
				local other = FOOT.GAME[second]
				local pair = other ~= nil and FOOT.PAIRS[key] == other and now[other] == nil
				local said = FOOT.gameSaid[key]
				if not said then
					said = { shows = true }
					FOOT.gameSaid[key] = said
				end
				said.text, said.pair = words, pair and words or nil
				now[key], from[key] = said, legend
				FOOT.glyphs[key], FOOT.dim[key] = FOOT.GAMEGLYPH[first] or first, dim
				if pair then
					now[other], from[other] = said, legend
					FOOT.glyphs[other], FOOT.dim[other] = FOOT.GAMEGLYPH[second] or second, dim
				end
			end
		end
	end
end

function UI.PadPress(control, command)
	FOOT.presses[control] = command
	FOOT.dirty = true
	FOOT.Wake()
end
function UI.PadPressing(control)
	local command = control ~= nil and FOOT.presses[control]
	return command ~= nil and command ~= false and FOOT.pressAt == control and FOOT.has.A == CmdStr(command)
end
-- Returns the host (UI.PadHost) whose opts.panel has the focus, if the pad is inside that panel or on nothing. The game
-- focuses a chat window before it shows the chat box, so at first the pad is on nothing. The first time the panel gets the
-- focus, the pad is moved to the host.
function FOOT.PanelHost(manager, at)
	local panel = manager.isUIFocused and rawget(manager, "focusedFrame") or nil
	if FOOT.aimed ~= panel then FOOT.aimed = nil end
	local host = panel and FOOT.panels[panel]
	if not (host and host:IsVisible()) then return nil end
	local up = at
	while up and up ~= panel do up = up:GetParent() end
	if at and not up then return nil end
	if at ~= host and not FOOT.aimed then UI.PadAim(panel, host) end
	FOOT.aimed = panel
	return host
end
-- Changes the host the footer is under, or nil. Calls on(host) every time, not only on a change, because the game may
-- create its footer after ours appeared.
function FOOT.Host(host)
	local was = FOOT.hosted
	FOOT.hosted = host
	local off = was ~= host and was and FOOT.hosts[was] and FOOT.hosts[was].off
	if off then off(was) end
	local on = host and FOOT.hosts[host].on
	if on then on(host) end
end

-- For our window inside one of the game's (UI.WindowIn). When the bags close at a vendor, the game's window gets the focus
-- back with the pad outside ours. This moves the pad into our window, once each time that happens. Returns our window, to
-- close with B. Nil if the pad is already inside it.
local function FirstBack()
	return FOOT.backBox and PAD.First(FOOT.backBox) or nil
end
function FOOT.Inside(manager, at)
	local panel = manager.isUIFocused and rawget(manager, "focusedFrame") or nil
	if FOOT.backIn ~= panel then FOOT.backIn = nil end
	local box = panel and PAD.dressed[panel]
	if not (box and box:IsVisible()) then return nil end
	local up = at
	while up and up ~= box do up = up:GetParent() end
	if up then return nil end
	if not FOOT.backIn then
		FOOT.backIn, FOOT.backBox = panel, box
		UI.PadAim(panel, FirstBack)
	end
	return box
end

function UI.PadStepOf(at) return at ~= nil and FOOT.steps[at] ~= nil end

function UI.PadStep(panel, to, back)
	if not UI.PadOn() then return end
	FOOT.steps[to] = { panel = panel, back = back }
	UI.PadAim(panel, to)
	FOOT.dirty = UI.PadAt() == to
	FOOT.Wake()
end
-- The button B is bound to. After UI.PadStep it goes back a step. If FOOT.ArmB gave it a close button, it clicks that
-- securely. Otherwise it closes our window (PAD.Back).
function FOOT.ProxyB()
	local name = FOOT.Name("B")
	local b = _G[name]
	if b then return b end
	b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("useOnKeyDown", false)
	b:HookScript("OnClick", function(_, _, down)
		if down then return end
		local at = UI.PadAt()
		local step = at and FOOT.steps[at]
		if step then
			FOOT.steps[at] = nil
			if step.back:IsVisible() then UI.PadAim(step.panel, step.back) end
		elseif FOOT.closer and FOOT.closer:IsVisible() and not FOOT.pressesClose then
			PAD.Back(FOOT.closer)
		end
		FOOT.dirty = true
		FOOT.Wake()
	end)
	return b
end
-- Sets which close button B clicks: the window's CloseButton, else the × in its header. None on a step, or for a HUD piece,
-- since B leaves those open.
function FOOT.ArmB(step, closer)
	local b = FOOT.ProxyB()
	local head = closer and rawget(closer, "head")
	local x = type(head) == "table" and rawget(head, "close") or nil
	local press = not step and closer and not PAD.pieces[closer] and (rawget(closer, "CloseButton") or (type(x) == "table" and x.GetObjectType and x) or nil) or nil
	if press ~= FOOT.pressesClose then
		FOOT.pressesClose = press
		b:SetAttribute("type", press and "click" or nil)
		b:SetAttribute("clickbutton", press)
	end
end

-- Returns our frame that contains the control: one given to the navigation (UI.PadShow), or a window of ours inside one of
-- the game's (UI.WindowIn).
function FOOT.WindowOf(at)
	local f = at
	while f do
		if PAD.shown[f] or PAD.within[f] then return f end
		f = f:GetParent()
	end
end

-- Returns the window's tab strip that's nearest to the control: the one with the closest common parent.
function FOOT.StripFor(window, at)
	local best, steps
	local up = FOOT.up
	for strip in pairs(FOOT.strips) do
		if strip:IsVisible() and strip.tabs then
			wipe(up)
			local inWindow = false
			local f = strip
			while f do
				up[f] = true
				if f == window then inWindow = true break end
				f = f:GetParent()
			end
			if inWindow then
				local n, g = 0, at
				while g and not up[g] do n, g = n + 1, g:GetParent() end
				if g and (not steps or n < steps) then best, steps = strip, n end
			end
		end
	end
	return best
end

-- Returns the next tab that can be opened, or nil. dir: 1 for right, -1 for left.
function FOOT.Neighbour(dir)
	local strip = FOOT.strip
	local i = strip and strip.selected
	if not i then return nil end
	local j = i + dir
	while strip.tabs[j] do
		local t = strip.tabs[j]
		if t:IsShown() and not t.locked then return t end
		j = j + dir
	end
end
local function TabWords(dir)
	local t = FOOT.Neighbour(dir)
	return t and t.text and t.text:GetText() or nil
end
FOOT.TAB = {
	LB = { text = function() return TabWords(-1) end, run = function() local t = FOOT.Neighbour(-1) if t then t:Click() end end },
	RB = { text = function() return TabWords(1) end, run = function() local t = FOOT.Neighbour(1) if t then t:Click() end end },
}

-- The triggers: the game switches between open windows with them.
FOOT.WINDOWS = { text = "Windows", pair = "Windows", shows = true }
-- View on a HUD piece: on to the next one, or back to the game.
FOOT.ONWARD = { text = function(_, frame) return PAD.NextPiece(frame) and "Next" or "Play" end,
	run = function(_, frame) PAD.Onward(frame) end }
FOOT.MENU = { text = "Menu", run = function() if FOOT.menuOpen then FOOT.menuOpen() end end }
-- Returns how many windows the triggers can switch between.
function FOOT.Listed(manager)
	local n = 0
	for _, frame in ipairs(rawget(manager, "shownFrames") or FOOT.NONE) do
		if type(frame) == "table" and frame.IsVisible and not frame:IsForbidden() and frame:IsVisible() then n = n + 1 end
	end
	return n
end

-- Calls an addon's function. On an error it's reported and we go on, so no bindings are left behind.
local function Asked(fn, ...)
	local ok, out = pcall(fn, ...)
	if ok then return out end
	geterrorhandler()(out)
	return nil
end
local function Words(action, at, frame)
	local text = action and action.text
	if type(text) == "function" then text = Asked(text, at, frame) end
	if text ~= nil and text ~= false and type(text) ~= "string" then text = tostring(text) end
	return text   -- nil: use the default text. false: no text at all, not even A's and B's default
end

-- Icons for the buttons of the player's gamepad: Xbox letters, PlayStation shapes, or Nintendo's swapped letters. An unknown
-- pad gets Xbox's.
--   UI.PadGlyph(parent, size) -> glyph       size: the height. Shoulders and triggers are wider
--   glyph:Set(padKey) -> width, inset        padKey: the game's name, such as PAD1 or PADLSHOULDER. PADLSTICK is the stick
--                                            pressed, PADLSTICKAXIS tilted. width: how wide the art is. inset: the empty
--                                            space on each side of it inside the frame
--   UI.PadStyle() -> "Letters", "Shapes" or "Reverse"
local GLYPH = {
	STYLE = { Shapes = "Shapes", Reverse = "Reverse" },   -- the game's labelStyle -> ours
	WORD = {
		Letters = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT", PADRTRIGGER = "RT" },
		Reverse = { PAD1 = "B", PAD2 = "A", PAD3 = "Y", PAD4 = "X", PADLSHOULDER = "L", PADRSHOULDER = "R", PADLTRIGGER = "ZL", PADRTRIGGER = "ZR" },
		Shapes = { PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADLTRIGGER = "L2", PADRTRIGGER = "R2" },
	},
	SYMBOL = { PAD1 = "PadCross", PAD2 = "PadCircle", PAD3 = "PadSquare", PAD4 = "PadTriangle" },
	INK = {   -- the colors on the real pads. Nintendo's have none
		Letters = { PAD1 = { 0.45, 0.80, 0.38, 1 }, PAD2 = { 0.92, 0.40, 0.36, 1 }, PAD3 = { 0.42, 0.64, 0.96, 1 }, PAD4 = { 0.96, 0.82, 0.34, 1 } },
		Shapes = { PAD1 = { 0.47, 0.62, 0.94, 1 }, PAD2 = { 0.92, 0.42, 0.40, 1 }, PAD3 = { 0.88, 0.55, 0.78, 1 }, PAD4 = { 0.40, 0.82, 0.62, 1 } },
	},
	SHAPE = { PADLSHOULDER = "PadBumper", PADRSHOULDER = "PadBumper", PADLTRIGGER = "PadTrigger", PADRTRIGGER = "PadTrigger",
		PADDUP = "PadDpad", PADDDOWN = "PadDpad", PADDLEFT = "PadDpad", PADDRIGHT = "PadDpad",
		DIRPAD = "PadDpad", DIRPADHORIZONTAL = "PadDpad", DIRPADVERTICAL = "PadDpad" },
	-- Drawn on top: the d-pad's lit direction, or whether a stick is pressed or tilted.
	OVER = { PADDUP = "PadDpadUp", PADDDOWN = "PadDpadDown", PADDLEFT = "PadDpadLeft", PADDRIGHT = "PadDpadRight",
		PADLSTICK = "PadStickRing", PADRSTICK = "PadStickRing", PADLSTICKAXIS = "PadStickTilt", PADRSTICKAXIS = "PadStickTilt" },
	LIT = { PADDUP = true, PADDDOWN = true, PADDLEFT = true, PADDRIGHT = true },
	-- The two small buttons in the middle.
	SMALL = { Letters = { PADBACK = "PadView", PADFORWARD = "PadMenu" }, Shapes = { PADBACK = "PadShare", PADFORWARD = "PadMenu" },
		Reverse = { PADBACK = "PadMinus", PADFORWARD = "PadPlus" } },
	-- A pressed stick's text, and a tilted one's below.
	STICK = { Letters = { PADLSTICK = "LS", PADRSTICK = "RS" }, Reverse = { PADLSTICK = "LS", PADRSTICK = "RS" },
		Shapes = { PADLSTICK = "L3", PADRSTICK = "R3" } },
	TILT = { PADLSTICKAXIS = "L", PADRSTICKAXIS = "R" },
	-- Text sizes as fractions of the icon's height. PAIR: two letters on a stick. WORDS: one letter. WIDE: shoulders and
	-- triggers.
	PAIR = 0.40,
	-- SHINE: its alpha. FILLS: how much of the wide texture the art fills (28 and 26 of its 48 units).
	WORDS = 0.56, WIDE = 0.44, SHINE = 0.2, FILLS = { PadBumper = 28 / 48, PadTrigger = 26 / 48 },
	WHITE = { 1, 1, 1, 1 },
}
function UI.PadStyle()
	local pad = C_GamePad
	local id = pad and pad.GetActiveDeviceID and pad.GetActiveDeviceID() or nil
	if GLYPH.style and GLYPH.padApi == pad and GLYPH.device == id then return GLYPH.style end
	local state = id and pad.GetDeviceMappedState and pad.GetDeviceMappedState(id)
	local style = GLYPH.STYLE[state and state.labelStyle] or "Letters"
	GLYPH.style, GLYPH.device, GLYPH.padApi = style, id, pad
	return style
end
local function SetGlyph(self, padKey)
	local style, size, per, painted = UI.PadStyle(), self.size, UI.Per(self), Theme.painted
	if self.shyKey == padKey and self.shyStyle == style and self.shyPer == per and self.shyPainted == painted then
		return self.shyW, self.shyInset
	end
	local shape = GLYPH.SHAPE[padKey] or "PadFace"
	local wide = shape == "PadBumper" or shape == "PadTrigger"
	-- Whole pixels, or the art and the letter would round differently.
	local w, h = UI.Px(wide and size * 2 or size, per, 1), UI.Px(size, per, 1)
	self:SetSize(w, h)
	if self.shape ~= shape then
		self.shape = shape
		UI.Mipped(self.face, Shy.MEDIA .. shape)
		UI.Mipped(self.rim, Shy.MEDIA .. shape .. "Rim")
		self.shine:SetShown(shape ~= "PadDpad")
		if shape ~= "PadDpad" then UI.Mipped(self.shine, Shy.MEDIA .. shape .. "Shine") end
	end
	local inks = GLYPH.INK[style]
	local color = inks and inks[padKey]
	UI.Tint(self.rim, color or Theme.skin.metal)
	local over = GLYPH.OVER[padKey]
	self.over:SetShown(over ~= nil)
	if over then
		UI.Mipped(self.over, Shy.MEDIA .. over)
		UI.Tint(self.over, GLYPH.LIT[padKey] and C.head or Theme.skin.metal)
	end
	local small = (GLYPH.SMALL[style] or GLYPH.SMALL.Letters)[padKey]
	local symbol = small or (style == "Shapes" and GLYPH.SYMBOL[padKey]) or nil
	self.mark:SetShown(symbol ~= nil)
	if symbol then
		UI.Mipped(self.mark, Shy.MEDIA .. symbol)
		UI.Tint(self.mark, small and C.head or color)
	end
	local pair = GLYPH.STICK[style][padKey]
	local word = not symbol and (GLYPH.WORD[style][padKey] or pair or GLYPH.TILT[padKey]) or nil
	self.word:SetShown(word ~= nil)
	if word then
		local px = math.floor(size * (wide and GLYPH.WIDE or (pair and GLYPH.PAIR) or GLYPH.WORDS) + 0.5)
		self.word:SetFont(Shy.FONT_ROUNDED, px, "")
		self.word:SetText(word)
		UI.Ink(self.word, color or C.head)
		-- Center the capitals, not the line. FontLine: how far down the line the baseline is, and how tall capitals are, both
		-- as fractions. Anchored by the top left corner to land on a whole pixel.
		local base, cap = Theme.FontLine(px, Shy.FONT_ROUNDED)
		local line, wide_ = self.word:GetStringHeight(), self.word:GetStringWidth()
		if issecretvalue(line) or type(line) ~= "number" then line = px end
		if issecretvalue(wide_) or type(wide_) ~= "number" then wide_ = 0 end
		local capsMiddle = base * line - cap * px / 2
		self.word:ClearAllPoints()
		self.word:SetPoint("TOPLEFT", self, "TOPLEFT", UI.Px((w - wide_) / 2, per), -UI.Px(h / 2 - capsMiddle, per))
	end
	local inset = wide and UI.Px(w * (1 - (GLYPH.FILLS[shape] or 1)) / 2, per) or 0
	local shownW = w - 2 * inset
	self.shyKey, self.shyStyle, self.shyPer, self.shyPainted, self.shyW, self.shyInset = padKey, style, per, painted, shownW, inset
	return shownW, inset
end
function UI.PadGlyph(parent, size)
	local g = CreateFrame("Frame", nil, parent)
	g.size = size
	local function Art(sub)
		local t = g:CreateTexture(nil, "ARTWORK", nil, sub)
		t:SetAllPoints()
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		return t
	end
	g.face = Art(1)
	UI.Tint(g.face, C.bg)   -- not UI.Paint, which replaces a texture with a flat color
	g.rim = Art(2)
	g.shine = Art(3)
	UI.Tint(g.shine, GLYPH.WHITE, GLYPH.SHINE)
	g.over = Art(4)
	g.mark = Art(5)   -- a symbol instead of a letter
	g.word = g:CreateFontString(nil, "OVERLAY")
	g.word:SetShadowOffset(0, -1)
	g.word:SetShadowColor(0, 0, 0, 0.6)
	g.Set = SetGlyph
	return g
end

-- The secure button a key is bound to. A and B have two: this one for an action with run or secure, and the one of
-- FOOT.ProxyA, which clicks our buttons, or FOOT.ProxyB, which closes our windows.
function FOOT.Name(key) return FOOT.NAME[key] or ("ShyPadFoot" .. key) end
function FOOT.SecureName(key) return FOOT.SEC_NAME[key] or FOOT.Name(key) end
function FOOT.Proxy(key)
	local name = FOOT.SecureName(key)
	local b = _G[name]
	if b then return b end
	b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("useOnKeyDown", false)   -- act on release, like the code below
	b:HookScript("OnClick", function(_, _, down)
		if down then return end
		-- Only if the secure button had nothing to do.
		local action = FOOT.now[key]
		if action and action.run and not (action.secure and next(FOOT.set[key] or FOOT.NONE)) then action.run(FOOT.at, FOOT.from[key]) end
		FOOT.dirty = true
		FOOT.Wake()
	end)
	return b
end

-- Whether it's one of our buttons (from UI.KeyPress, UI.Press or UI.PadOwn). Not menu rows: the navigation's press works
-- on those, and a secure row goes through FOOT.Cover.
function FOOT.Ours(at)
	return rawget(at, "OnSmartNavClick") == P.NavClick and rawget(at, "item") == nil
end
-- Returns the binding that clicks the secure button covering this control, or nil if there's none.
function FOOT.Cover(at)
	local cover = at and UI.SecureOverOf and UI.SecureOverOf(at)
	return cover and cover.padClick or nil
end
-- A is bound to this button, which clicks the one the pad is on. That way the click counts as a hardware event.
function FOOT.ProxyA()
	local name = FOOT.Name("A")
	local b = _G[name]
	if b then return b end
	b = CreateFrame("Button", name, UIParent)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", function()
		local at = UI.PadAt()   -- FOOT.at can be out of date
		if at and FOOT.Ours(at) then P.PadPress(at) end
		FOOT.dirty = true
		FOOT.Wake()
	end)
	return b
end

-- Clears the attributes FOOT.Arm set.
function FOOT.Disarm(key)
	local set = FOOT.set[key]
	if not set or next(set) == nil then return end
	local proxy = FOOT.Proxy(key)
	for attr in pairs(set) do
		proxy:SetAttribute(attr, nil)
		set[attr] = nil
	end
end
-- Sets the attributes for an action on the key's secure button. Returns the binding ("name:LeftButton").
function FOOT.Arm(key, action, at, frame)
	local proxy = FOOT.Proxy(key)
	local set = FOOT.set[key]
	if not set then
		set = {}
		FOOT.set[key] = set
	end
	local attrs = action.secure and Asked(action.secure, at, frame)
	if type(attrs) == "table" then
		for attr in pairs(set) do
			if attrs[attr] == nil then
				proxy:SetAttribute(attr, nil)
				set[attr] = nil
			end
		end
		for attr, value in pairs(attrs) do
			if set[attr] ~= value then
				proxy:SetAttribute(attr, value)
				set[attr] = value
			end
		end
	else
		FOOT.Disarm(key)
	end
	return ArmStr(key, action.button or "LeftButton")
end

FOOT.owner = CreateFrame("Frame")   -- owns our override bindings
FOOT.bindCmd, FOOT.bindName, FOOT.bindBtn = {}, {}, {}   -- FOOT.want strings, already split
-- Sets the bindings in FOOT.want. Does nothing if they're all still right. If the game bound one of the keys since,
-- GetBindingAction returns something else than it did right after ours was set, and all of them are set again.
function FOOT.Bind()
	local again = false
	for _, key in ipairs(FOOT.HELD) do
		if FOOT.want[key] ~= FOOT.has[key] then again = true end
		if FOOT.has[key] and GetBindingAction(FOOT.KEY[key], true) ~= FOOT.saw[key] then again = true end
	end
	if not again then return end
	ClearOverrideBindings(FOOT.owner)
	local bindCmd, bindName, bindBtn = FOOT.bindCmd, FOOT.bindName, FOOT.bindBtn
	for _, key in ipairs(FOOT.HELD) do
		local want = FOOT.want[key]
		FOOT.has[key], FOOT.saw[key] = want, nil
		if want then
			local padKey = FOOT.KEY[key]
			local before = GetBindingAction(padKey, true)
			local command = bindCmd[want]
			if command == nil then
				command = want:match("^cmd:(.*)$") or false
				bindCmd[want] = command
				if not command then
					local name, button = want:match("^(.-):(.*)$")
					bindName[want], bindBtn[want] = name, button
				end
			end
			if command then
				SetOverrideBinding(FOOT.owner, true, padKey, command)
			else
				SetOverrideBindingClick(FOOT.owner, true, padKey, bindName[want], bindBtn[want])
			end
			FOOT.saw[key] = GetBindingAction(padKey, true)
			if FOOT.saw[key] == before and before ~= "" then
				FOOT.lost = (FOOT.lost or 0) + 1
				UI.PadNote("footer: " .. key .. " stayed the game's (" .. tostring(before) .. ")")
			end
		end
	end
	FOOT.binds = (FOOT.binds or 0) + 1
end

-- Releases all bindings and hides the footer. In combat the bindings can't be cleared, so PLAYER_REGEN_DISABLED calls this
-- just before the lockdown.
function FOOT.Off()
	FOOT.at, FOOT.window, FOOT.closer, FOOT.pressAt, FOOT.legend = nil, nil, nil, nil, nil
	FOOT.wasFocused, FOOT.wasPanel = nil, nil
	FOOT.Tilt(nil)
	for _, key in ipairs(FOOT.ORDER) do FOOT.now[key], FOOT.from[key], FOOT.want[key] = nil, nil, nil end
	if FOOT.frame then FOOT.frame:Hide() end
	FOOT.Host(nil)
	FOOT.want.A, FOOT.want.B = nil, nil
	if InCombatLockdown() then return end
	for _, key in ipairs(FOOT.BOUND) do FOOT.Disarm(key) end
	if FOOT.pressesClose then FOOT.ArmB(nil, nil) end
	if next(FOOT.has) == nil then return end
	ClearOverrideBindings(FOOT.owner)
	wipe(FOOT.has)
	wipe(FOOT.saw)
end

-- Works out what each key does where the pad is now, binds the keys and shows the footer.
function FOOT.Refresh()
	FOOT.dirty = false
	if InCombatLockdown() or not UI.PadOn() then return FOOT.Off() end
	local manager = GamepadMode.FrameControlsManager
	local nav = SmartNavigation
	local at = UI.PadAt()
	FOOT.looked = at
	FOOT.wasFocused = manager.isUIFocused and true or false
	FOOT.wasPanel = manager.isUIFocused and (rawget(manager, "focusedFrame") or (nav and nav.GetActiveFrame and nav:GetActiveFrame())) or nil
	PAD.SweepSoon()
	-- After a window closes, the navigation may still return its hidden control. Ignore it, or A would stay bound and not
	-- work in the world.
	if at then
		local seen = at:IsVisible()   -- secret for the game's aura buttons
		if issecretvalue(seen) or not seen then at = nil end
	end
	at = FOOT.PanelHost(manager, at) or at
	local focused = at and manager.isUIFocused
	local window = focused and FOOT.WindowOf(at) or nil
	if not window and not at and manager.isUIFocused then
		local panel = FOOT.wasPanel
		if panel then
			local dressed = PAD.dressed[panel]
			if dressed and dressed:IsVisible() then window = dressed
			elseif PAD.shown[panel] and panel:IsVisible() then window = panel end
		end
	end
	local ours = focused and FOOT.Ours(at) or false
	local cover = focused and FOOT.Cover(at) or nil
	local step = focused and FOOT.steps[at] or nil
	local press = focused and FOOT.presses[at] or nil
	local now, from = FOOT.now, FOOT.from
	for _, key in ipairs(FOOT.ORDER) do now[key], from[key], FOOT.glyphs[key], FOOT.dim[key] = nil, nil, nil, nil end
	-- Collect the actions of the control and its parents, up to our window. In one of the game's windows, all the way up.
	local acted, host = false, nil
	local stick, stickFrom
	local f = focused and at or window
	while f do
		local list = FOOT.actions[f]
		if list then
			for key, action in pairs(list) do
				if now[key] == nil then now[key], from[key], acted = action, f, true end
			end
		end
		if not host and FOOT.hosts[f] then host = f end
		if not stick and FOOT.sticks[f] then stick, stickFrom = FOOT.sticks[f], f end
		if f == window then break end
		f = f:GetParent()
	end
	if window then host = nil end
	-- In a restyled game window, add the text of that window's footer for the keys we don't use.
	FOOT.legend = nil
	if host and FOOT.hosts[host].game and PAD.dressed[host] then host = nil end   -- a window of ours covers it
	if host and FOOT.hosts[host].game then
		FOOT.legend = FOOT.GameLegend(at, host)
		if FOOT.legend and not FOOT.hosts[host].quiet then
			FOOT.ReadGame(FOOT.legend, now, from)
			acted = true
		end
	end
	-- closer: the window B closes, or nil to leave B to the game's navigation.
	-- When our window is inside one of the game's (mail, auction house, merchant, flights, professions), the navigation has to
	-- do it. SmartNavigation:AttemptClose clicks the game's CloseButton, even while it's hidden. Clicking it through our
	-- secure button's clickbutton attribute taints the hide and the bindings of InputBindingManager. So we only take B there
	-- to go back a step, or if the game's window has no CloseButton.
	local closer
	if not step then
		local up = focused and at or nil
		while up do
			if PAD.windows[up] then
				closer = up
				break
			end
			up = up:GetParent()
		end
		-- If the navigation is on our window, it closes it by itself (SmartNavigationCloseHandler). Not with UI.PadInstead,
		-- where B has to click the game's close button.
		if closer and nav and nav.GetActiveFrame and nav:GetActiveFrame() == closer and not PAD.instead[closer] then closer = nil end
		if not closer then closer = FOOT.Inside(manager, at) end
		if closer and PAD.within[closer] then
			local active = (nav and nav.GetActiveFrame and nav:GetActiveFrame()) or (manager.isUIFocused and rawget(manager, "focusedFrame") or nil)
			local panel = active or closer:GetParent()
			if panel and PAD.dressed[panel] == closer and rawget(panel, "CloseButton") then closer = nil end
		end
	end
	FOOT.closer = closer
	if not (window or ours or cover or step or acted or closer or host or press) then return FOOT.Off() end
	FOOT.at, FOOT.window, FOOT.pressAt = at, window, press and at or nil
	if ours and not cover then FOOT.ProxyA() end
	if step or closer then
		FOOT.ArmB(step, closer)
	elseif FOOT.pressesClose then
		FOOT.ArmB(nil, nil)
	end
	FOOT.want.A = (press and CmdStr(press)) or cover or (ours and FOOT.CLICK_A) or nil
	FOOT.want.B = (step or closer) and FOOT.CLICK_B or nil
	FOOT.strip = nil
	if window and now.LB == nil and now.RB == nil then
		FOOT.strip = FOOT.StripFor(window, at or window)
		if FOOT.strip then
			now.LB, from.LB = FOOT.TAB.LB, FOOT.strip
			now.RB, from.RB = FOOT.TAB.RB, FOOT.strip
		end
	end
	-- On a question with windows open too, View stays the game's: back to the world.
	if window and PAD.reach[window] and now.BACK == nil and not (PAD.asks[window] and FOOT.Listed(manager) > 1) then
		now.BACK, from.BACK = FOOT.ONWARD, window
	end
	-- X opens the right-click menu of a HUD piece.
	FOOT.menuOpen = nil
	if focused and window and now.X == nil and Shy.HUD and Shy.HUD.MenuOf then
		FOOT.menuOpen = Shy.HUD.MenuOf(at, window)
		if FOOT.menuOpen then now.X, from.X = FOOT.MENU, window end
	end
	if window and now.LT == nil and now.RT == nil and FOOT.Listed(manager) > 1 then
		now.LT, from.LT = FOOT.WINDOWS, window
		now.RT, from.RT = FOOT.WINDOWS, window
	end
	local tilt = stick and window and Words(stick, at, stickFrom) or nil
	FOOT.Tilt(tilt and stick or nil)
	if tilt then
		FOOT.stickSaid.text = tilt
		now.RS, from.RS, FOOT.glyphs.RS = FOOT.stickSaid, stickFrom, "PADRSTICKAXIS"
	end
	local words, any = FOOT.words, false
	for _, key in ipairs(FOOT.ORDER) do
		local text = Words(now[key], at, from[key])
		local off = now[key] ~= nil and now[key].off ~= nil and text and Asked(now[key].off, at, from[key]) and true or false
		if off then FOOT.dim[key] = true end
		if key ~= "A" and key ~= "B" then
			if text == false then text = nil end
			local shows = now[key] ~= nil and now[key].shows
			if text == nil or shows or off then
				if text == nil then now[key] = nil end
				FOOT.Disarm(key)
			end
			if text ~= nil then any = true end
			FOOT.want[key] = (text and not shows and not off) and FOOT.Arm(key, now[key], at, from[key]) or nil
		elseif text then
			any = true
		end
		words[key] = text
	end
	-- If A has an action (now.A), use the secure button instead of the plain click.
	local a = now.A
	if a and (a.secure or a.run) and words.A and not FOOT.dim.A then
		FOOT.want.A = FOOT.Arm("A", a, at, from.A)
	elseif a and FOOT.dim.A then
		FOOT.Disarm("A")
		if FOOT.want.A and not press then FOOT.want.A = nil end
	else
		FOOT.Disarm("A")
	end
	-- The same for B, except where it goes back a step.
	local b = now.B
	if b and (b.secure or b.run) and words.B and not step then
		FOOT.want.B = FOOT.Arm("B", b, at, from.B)
	else
		FOOT.Disarm("B")
	end
	-- In one of the game's windows, only bind the keys. The footer needs a host (UI.PadHost).
	if not window then
		FOOT.Bind()
		FOOT.Host((host and any) and host or nil)
		if host and any then
			OwnWord(words, "A", nil)
			-- With the game's text, B only has text if the game gave it some.
			local opts = FOOT.hosts[host]
			OwnWord(words, "B", (not opts.game or opts.quiet) and (opts.back or "Back") or false)
			local anchor = opts.anchor
			if type(anchor) == "function" then anchor = anchor(host) end
			anchor = (anchor and anchor:IsVisible()) and anchor or (opts.panel and opts.panel:IsVisible() and opts.panel) or host
			FOOT.Lay(anchor, opts.align)
		elseif FOOT.frame then
			FOOT.frame:Hide()
		end
		return
	end
	FOOT.Host(nil)
	-- A window always gets a footer. Other frames, like menus, only if they have actions.
	if not (any or PAD.windows[window]) then
		for _, key in ipairs(FOOT.BOUND) do FOOT.want[key] = nil end
		FOOT.Bind()
		if FOOT.frame then FOOT.frame:Hide() end
		return
	end
	OwnWord(words, "A", "Select")
	OwnWord(words, "B", (PAD.windows[window] and not PAD.pieces[window] and not step) and "Close" or "Back")
	FOOT.Bind()
	FOOT.Lay(window)
end

function UI.PadFooter()
	local foot = FOOT.frame
	if foot then return foot end
	foot = CreateFrame("Frame", nil, UIParent)
	foot:SetFrameStrata("DIALOG")
	foot:SetHeight(FOOT.H)
	foot:EnableMouse(false)
	UI.Panel(foot, { hud = true, mini = true, read = true, brackets = false, line = false })
	foot.slots = {}
	for i, key in ipairs(FOOT.ORDER) do
		local glyph = UI.PadGlyph(foot, FOOT.GLYPH)
		local text = UI.Text(foot, "", UI.TYPE.label)
		foot.slots[key] = { glyph = glyph, text = text, index = i }
	end
	foot:Hide()
	FOOT.frame = foot
	return foot
end

-- A bar of keyboard hints in the footer's style, for things players won't find by trying, like a key to hold while dragging.
-- Always hidden in gamepad mode.
--   UI.KeyLegend(name) -> legend   one per name. Place it yourself
--   legend:Say(prompts)            prompts = { { keys = { "Ctrl", "Z" }, text = "Undo" }, ... }. Also sets the width. Nil or
--                                  empty hides it. Pass a new table each time: the last one is kept to compare with
FOOT.legends = {}
FOOT.CAP = { H = 20, PAD = 6, LEAST = 20 }   -- a key's height, the padding around its text and its smallest width
-- A drawn key. It's the shoulder button's art in three parts, with the middle stretched. The art fills GLYPH.FILLS of a
-- texture twice as wide as tall, so each round end is a quarter of the texture.
local Cap = {}
Cap.__index = Cap
function FOOT.Cap(legend)
	local side = (1 - GLYPH.FILLS.PadBumper) / 2
	local cuts = { { side, side + 0.25 }, { side + 0.25, 1 - side - 0.25 }, { 1 - side - 0.25, 1 - side } }
	local cap = setmetatable({ parts = {} }, Cap)
	for sub, file in ipairs({ "PadBumper", "PadBumperRim", "PadBumperShine" }) do
		local row = {}
		for i, cut in ipairs(cuts) do
			local t = legend:CreateTexture(nil, "ARTWORK", nil, sub)
			UI.Mipped(t, Shy.MEDIA .. file)
			t:SetTexCoord(cut[1], cut[2], 0, 1)
			row[i] = t
			cap.parts[#cap.parts + 1] = t
		end
		row[2]:SetPoint("TOPLEFT", row[1], "TOPRIGHT")
		row[2]:SetPoint("BOTTOMRIGHT", row[3], "BOTTOMLEFT")
		cap[sub] = row
	end
	for i = 1, 3 do
		UI.Tint(cap[1][i], C.bg)
		UI.Tint(cap[2][i], Theme.skin.metal)
		UI.Tint(cap[3][i], GLYPH.WHITE, GLYPH.SHINE)
	end
	cap.text = UI.Text(legend, "", UI.TYPE.small)
	cap.text:SetPoint("CENTER", cap[1][2], "CENTER")
	return cap
end
-- x and y: right and down from the legend's top left corner.
function Cap:Lay(legend, x, y, wide, tall)
	local round = tall / 2
	for sub = 1, 3 do
		local row = self[sub]
		row[1]:ClearAllPoints()
		row[1]:SetPoint("TOPLEFT", legend, "TOPLEFT", x, -y)
		row[1]:SetSize(round, tall)
		row[3]:ClearAllPoints()
		row[3]:SetPoint("TOPLEFT", legend, "TOPLEFT", x + wide - round, -y)
		row[3]:SetSize(round, tall)
	end
	self.wide = wide
end
function Cap:GetWidth() return self.wide or 0 end
function Cap:SetShown(on)
	for _, t in ipairs(self.parts) do t:SetShown(on) end
	self.text:SetShown(on)
end
function Cap:Show() self:SetShown(true) end
function Cap:Hide() self:SetShown(false) end
function Cap:IsShown() return self.text:IsShown() end
function FOOT.LegendSay(legend, prompts)
	if not prompts or #prompts == 0 or (UI.PadOn and UI.PadOn()) then
		legend:Hide()
		return
	end
	-- The same prompts as last time only need showing.
	local said, per = legend.said, UI.Per(legend)
	local same = said ~= nil and #said == #prompts and legend.per == per
	for i = 1, same and #prompts or 0 do
		local a, b = said[i], prompts[i]
		same = same and a.text == b.text and #a.keys == #b.keys
		for k = 1, same and #b.keys or 0 do same = same and a.keys[k] == b.keys[k] end
	end
	if same then
		legend:Show()
		return
	end
	legend.said, legend.per = prompts, per
	local Px = UI.Px
	local tall = Px(FOOT.H, per, 1)
	legend:SetHeight(tall)
	local x, used, words = Px(FOOT.SIDE, per), 0, 0
	for i, prompt in ipairs(prompts) do
		for k, key in ipairs(prompt.keys) do
			used = used + 1
			local cap = legend.caps[used]
			if not cap then
				cap = FOOT.Cap(legend)
				legend.caps[used] = cap
			end
			cap.text:SetText(key)
			local wide = math.max(FOOT.CAP.LEAST, math.ceil(cap.text:GetStringWidth() or 0) + 2 * FOOT.CAP.PAD)
			local high = Px(FOOT.CAP.H, per, 1)
			cap:Lay(legend, x, Px((tall - high) / 2, per), Px(wide, per), high)
			cap:Show()
			x = x + Px(wide, per) + Px(k < #prompt.keys and FOOT.APART / 2 or FOOT.APART, per)
		end
		words = words + 1
		local text = legend.words[words]
		if not text then
			text = UI.Text(legend, "", UI.TYPE.label)
			legend.words[words] = text
		end
		text:SetText(prompt.text)
		local wide, high = text:GetStringWidth() or 0, text:GetStringHeight() or 0
		text:ClearAllPoints()
		text:SetPoint("TOPLEFT", legend, "TOPLEFT", x, -Px((tall - high) / 2, per))
		text:Show()
		x = x + Px(math.ceil(wide), per) + (i < #prompts and Px(FOOT.GAP, per) or 0)
	end
	for i = used + 1, #legend.caps do legend.caps[i]:Hide() end
	for i = words + 1, #legend.words do legend.words[i]:Hide() end
	local width = x + Px(FOOT.SIDE, per)
	if per then
		local pixels = UI.Pixels(width, per)
		width = (pixels + pixels % 2) / per
	end
	legend:SetWidth(width)
	legend:Show()
end
function UI.KeyLegend(name)
	local legend = FOOT.legends[name]
	if legend then return legend end
	legend = CreateFrame("Frame", nil, UIParent)
	legend:SetFrameStrata("DIALOG")
	legend:SetHeight(FOOT.H)
	legend:EnableMouse(false)
	UI.Panel(legend, { hud = true, mini = true, read = true, brackets = false, line = false })
	legend.caps, legend.words = {}, {}
	legend.Say = FOOT.LegendSay
	legend:Hide()
	FOOT.legends[name] = legend
	return legend
end

function FOOT.GlyphOf(key) return FOOT.glyphs[key] or FOOT.KEY[key] end
-- Shows the footer for a window with the current prompts. Everything is on whole pixels, and the width is an even number of
-- them, so it isn't half a pixel off when centered.
function FOOT.Lay(window, align)
	local foot = UI.PadFooter()
	local per = UI.Per(foot)
	local style, painted = UI.PadStyle(), Theme.painted
	-- Pairs with the same text: `paired` is the first key, which draws both icons and the text. `second` is the other.
	local now, words = FOOT.now, FOOT.words
	local paired, second = FOOT.paired, FOOT.second
	wipe(paired)
	wipe(second)
	for first, other in pairs(FOOT.PAIRS) do
		local a, b = now[first], now[other]
		if words[first] and words[other] and a and b and a.pair ~= nil and a.pair == b.pair then
			paired[first], second[other] = true, true
		end
	end
	local side = align == "LEFT"
	local bottom, top = window:GetBottom(), window:GetTop()
	local scale = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local room = FOOT.H + FOOT.OFF * 2
	-- 1: below the window. 2: above it, if there's no room below. 3: inside its bottom edge, if there's none above either.
	local place = (not bottom or bottom * scale > room) and 1
		or (top and UIParent:GetHeight() - top * scale > room) and 2 or 3
	local level = place == 3 and ((window.GetFrameLevel and window:GetFrameLevel() or (window:GetParent() and window:GetParent():GetFrameLevel() or 0)) + 50) or 0
	-- If nothing changed, only check the position.
	local same = foot:IsShown() and foot.layWindow == window and foot.laySide == side
		and foot.layPlace == place and foot.layLevel == level and foot.layPer == per
		and foot.layStyle == style and foot.layPainted == painted
	if same then
		for i = 1, #FOOT.ORDER do
			local key = FOOT.ORDER[i]
			local slot = foot.slots[key]
			local pairs_ = paired[key] == true
			local sec_ = second[key] == true
			local text = pairs_ and now[key].pair or words[key]
			local dim = FOOT.dim[key] == true
			local gKey = text ~= nil and (FOOT.glyphs[key] or FOOT.KEY[key]) or nil
			if slot.layText ~= text or slot.layDim ~= dim or slot.layPair ~= pairs_
				or slot.laySec ~= sec_ or slot.layGlyph ~= gKey then
				same = false
				break
			end
		end
	end
	if same then return FOOT.Anchor(foot, window, side, place, level, per) end
	local Px = UI.Px
	local tall = Px(FOOT.H, per, 1)
	foot:SetHeight(tall)
	local x = Px(FOOT.SIDE, per)
	local Glyph = FOOT.GlyphOf
	local apart, gap = Px(FOOT.APART, per), Px(FOOT.GAP, per)
	for i = 1, #FOOT.ORDER do
		local key = FOOT.ORDER[i]
		local slot = foot.slots[key]
		local pairs_ = paired[key] == true
		local sec_ = second[key] == true
		local text = pairs_ and now[key].pair or words[key]
		local shown = text ~= nil
		local alone = not sec_   -- the first key of a pair has already placed the second's icon
		local dim = FOOT.dim[key] == true
		local gKey = shown and Glyph(key) or nil
		slot.layText, slot.layDim, slot.layPair, slot.laySec, slot.layGlyph = text, dim, pairs_, sec_, gKey
		local alpha = dim and FOOT.DIM or 1
		slot.glyph:SetShown(shown)
		slot.glyph:SetAlpha(alpha)
		slot.text:SetShown(shown and alone)
		slot.text:SetAlpha(alpha)
		if shown and pairs_ then
			local w, inset = slot.glyph:Set(gKey)
			slot.glyph:ClearAllPoints()
			slot.glyph:SetPoint("TOPLEFT", foot, "TOPLEFT", x - inset, -Px((tall - slot.glyph:GetHeight()) / 2, per))
			x = x + w + apart
			local otherKey = FOOT.PAIRS[key]
			local other = foot.slots[otherKey].glyph
			local w2, inset2 = other:Set(Glyph(otherKey))
			other:ClearAllPoints()
			other:SetPoint("TOPLEFT", foot, "TOPLEFT", x - inset2, -Px((tall - other:GetHeight()) / 2, per))
			other:Show()
			other:SetAlpha(alpha)
			x = x + w2 + apart
		elseif shown and alone then
			local w, inset = slot.glyph:Set(gKey)
			slot.glyph:ClearAllPoints()
			slot.glyph:SetPoint("TOPLEFT", foot, "TOPLEFT", x - inset, -Px((tall - slot.glyph:GetHeight()) / 2, per))
			x = x + w + apart
		end
		if shown and alone then
			slot.text:SetText(text)
			local wide, high = slot.text:GetStringWidth() or 0, slot.text:GetStringHeight() or 0
			slot.text:ClearAllPoints()
			slot.text:SetPoint("TOPLEFT", foot, "TOPLEFT", x, -Px((tall - high) / 2, per))
			x = x + Px(wide, per) + gap
		end
	end
	local width = x - gap + Px(FOOT.SIDE, per)
	if per then
		local pixels = UI.Pixels(width, per)
		width = (pixels + pixels % 2) / per
	end
	foot:SetWidth(width)
	foot.layAnchor = nil   -- the width changed, so place it again
	FOOT.Anchor(foot, window, side, place, level, per)
	foot.layWindow, foot.laySide, foot.layPlace, foot.layLevel = window, side, place, level
	foot.layPer, foot.layStyle, foot.layPainted = per, style, painted
	foot:Show()
end

-- Anchors the footer to the window (`place` as in FOOT.Lay), moved sideways if it would run off the screen. Only sets points
-- when something changed.
function FOOT.Anchor(foot, window, side, place, level, per)
	local Px = UI.Px
	local fs = foot:GetEffectiveScale()
	local l, r = window:GetLeft(), window:GetRight()
	local shift = 0
	if l and r and fs and fs > 0 then
		local k = window:GetEffectiveScale() / fs
		l, r = l * k, r * k
		local width = foot:GetWidth()
		local start = side and l or (l + r - width) / 2
		local screen = UIParent:GetWidth() * UIParent:GetEffectiveScale() / fs
		local edge = Px(FOOT.OFF, per)
		if start + width > screen - edge then shift = screen - edge - width - start end
		if start + shift < edge then shift = edge - start end
		shift = Px(shift, per)
	end
	if foot.layAnchor == window and foot.layAt == place and foot.layShift == shift and foot.layAlign == side then return end
	foot.layAnchor, foot.layAt, foot.layShift, foot.layAlign = window, place, shift, side
	foot:ClearAllPoints()
	local topAnchor, botAnchor = FOOT.ANCHOR_TOP[side], FOOT.ANCHOR_BOT[side]
	local off = Px(FOOT.OFF, per)
	if place == 1 then
		foot:SetPoint(topAnchor, window, botAnchor, shift, -off)
	elseif place == 2 then
		foot:SetPoint(botAnchor, window, topAnchor, shift, off)
	else
		foot:SetPoint(botAnchor, window, botAnchor, shift, off)
		foot:SetFrameLevel(level)
	end
end

function UI.PadFootNow()
	FOOT.Refresh()
end
function UI.PadFootSoon()
	FOOT.dirty = true
	FOOT.Wake()
end

-- Changes are handled on the next frame (FOOT.Wake). While there's a footer or a binding, this also checks every CHECK
-- seconds for what we get no event for: hidden controls, focus changes, and keys the game bound again.
FOOT.clock = CreateFrame("Frame", nil, UIParent)
FOOT.clock:SetSize(1, 1)
FOOT.driver = Shy.Driver(FOOT.clock, "ui: the gamepad footer", function()
	if not UI.PadOn() then
		FOOT.Off()
		return false
	end
	local manager = GamepadMode.FrameControlsManager
	local nav = SmartNavigation
	local focused = manager and manager.isUIFocused and true or false
	local panel = focused and (rawget(manager, "focusedFrame") or (nav and nav.GetActiveFrame and nav:GetActiveFrame())) or nil
	local at, win = FOOT.at, FOOT.window
	if FOOT.dirty or FOOT.hosted or UI.PadAt() ~= FOOT.looked
		or (at and not at:IsVisible()) or (win and not win:IsVisible())
		or focused ~= FOOT.wasFocused or panel ~= FOOT.wasPanel then
		FOOT.Refresh()
	elseif InCombatLockdown() then
		FOOT.Off()
	else
		FOOT.Bind()
	end
	return next(PAD.shown) ~= nil or next(FOOT.has) ~= nil or FOOT.want.A ~= nil or FOOT.want.B ~= nil or FOOT.hosted ~= nil
end, false, FOOT.CHECK)
FOOT.flushRun = Shy.Clocked("ui: the gamepad footer", function()
	FOOT.Refresh()
end)
function FOOT.flush()
	FOOT.flushing = false
	if FOOT.dirty then FOOT.flushRun() end
end
function FOOT.Wake()
	FOOT.Hear()
	if FOOT.dirty and not FOOT.flushing then
		FOOT.flushing = true
		C_Timer.After(0, FOOT.flush)
	end
	FOOT.driver:Wake()
end
PAD.FootWake = FOOT.Wake
-- Registers for the pad moving to another control. SmartNavigation may not be loaded yet at first.
function FOOT.Hear()
	if FOOT.heard or not (SmartNavigation and SmartNavigation.RegisterCallback) then return end
	FOOT.heard = true
	SmartNavigation:RegisterCallback("SelectedButtonUpdated", function()
		FOOT.dirty = true
		FOOT.Wake()
	end, FOOT)
end
Shy:On("SHY_LOGIN", FOOT.Wake)

FOOT.fight = CreateFrame("Frame")
FOOT.fight:RegisterEvent("PLAYER_REGEN_DISABLED")   -- fires just before the lockdown, so bindings can still be cleared
FOOT.fight:RegisterEvent("PLAYER_REGEN_ENABLED")
FOOT.fight:RegisterEvent("CURSOR_CHANGED")   -- some actions depend on the item on the cursor
FOOT.fight:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
FOOT.fight:RegisterEvent("GAME_PAD_CONNECTED")
FOOT.fight:RegisterEvent("GAME_PAD_DISCONNECTED")
FOOT.fight:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		FOOT.Off()
	elseif event == "GAME_PAD_ACTIVE_CHANGED" or event == "GAME_PAD_CONNECTED"
		or event == "GAME_PAD_DISCONNECTED" then
		GLYPH.style = nil
		if UI.PadOn() then
			FOOT.dirty = true
			FOOT.Wake()
		end
	elseif event ~= "CURSOR_CHANGED" or UI.PadOn() then
		FOOT.dirty = true
		FOOT.Wake()
	end
end)

-- Returns a line for /shy pad.
function PAD.FootAudit()
	local held = {}
	for _, key in ipairs(FOOT.HELD) do
		if FOOT.has[key] then held[#held + 1] = key .. "=" .. FOOT.has[key] .. " (" .. tostring(GetBindingAction(FOOT.KEY[key], true)) .. ")" end
	end
	return "footer: " .. (FOOT.frame and FOOT.frame:IsShown() and "up" or "away") .. ", keys: "
		.. (#held > 0 and table.concat(held, ", ") or "none") .. ", bound " .. tostring(FOOT.binds or 0)
		.. " times, lost to the game " .. tostring(FOOT.lost or 0)
end
