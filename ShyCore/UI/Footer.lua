-- Shy.UI's gamepad footer: what X, Y and the shoulders do on the frame of ours the game's gamepad navigation is
-- in, and the prompts for them under it (UI.PadAction, UI.PadTabs). A keyboard's legend in the same look
-- (UI.KeyLegend).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C = Shy.UI, Shy.Theme, Shy.UI.colors
local PAD = P.PAD

-- In the game's gamepad mode the navigation keeps the d-pad, A, B and the triggers (UI.PadShow). X, Y and the
-- shoulders are the footer's: while the navigation is on a control in a frame of ours, each does what that control,
-- or the nearest frame round it, says (UI.PadAction), and a strip under the frame says what each does, in the
-- game's own glyphs for the pad in your hands: A and B first and last, as the game's footers have them.
-- A key is a binding of ours to a secure button that stands for it (a priority binding, newer than the game's, so
-- the press is the player's own: a protected action works, out of a fight). The game binds its keys again as its
-- focus moves, so ours are bound again whenever the game's have become the newer. None in a fight: they are let go
-- as it starts and the footer comes back after.
-- A on a button of ours (UI.KeyPress, UI.Press) is a key of ours too, wherever the button stands (a window of ours,
-- or one of ours inside the game's: the trainer's lessons in ClassTrainerFrame): the navigation's own press is one
-- of its making, which the game won't take for yours (a lesson bought, a search), and a game window's own footer
-- may hold A for its own rows. Bound to a button that clicks the one the pad is on, A is your press. A control with a
-- secure button lying over it (UI.SecureOverOf: a spell cast, a game window opened) has A bound to that button.
--   UI.PadAction(frame, key, action)   on `frame` (a window, a row, anything a control stands in), `key` ("X",
--                                      "Y", "LB", "RB", "BACK": View) does action.run(at, frame), `at` the control
--                                      the pad is on.
--       action.text      its words: a string, or function(at, frame) -> the words, or nil (or false): not now
--       action.secure    function(at, frame) -> the secure button's attributes, for what only the game may do (an
--                        item used: { type = "click", clickbutton = tile }, with action.button "RightButton"); none
--                        returned, the press is action.run's instead (one key either: a right-click, or put away)
--       action.button    the mouse button the press is (LeftButton)
--       action.shows     said in the footer only: the game's own binding does it (a chat window's Send, its Channels)
--       action.pair      LB and RB saying the same pair ("Tabs") stand in the footer as one
--       action.off       function(at, frame) -> true: said greyed, the key let go (nothing to do where the pad is)
--     "B" takes only words (the navigation closes); "A" words, or a secure part or a run of its own (a secure
--     button's press in a window of the game's, whose own footer holds A for its rows). A "Select" and B "Close"
--     unless told; told false, nothing (an empty slot: A does nothing worth saying).
--     nil takes the key from the frame. The nearest frame up from the control that has a key keeps it.
--   UI.PadStep(panel, to, back)        a step forward in a window's flow (a flight picked: on to Fly): the pad onto
--                                      `to` in the navigation's panel (UI.PadAim), and while it is there B takes it
--                                      back to `back` (the flight) instead of closing; once. B from there closes.
--                                      UI.PadStepOf(at): the pad stands on a step's end (B's words: Back)
--   UI.PadHost(frame, opts)            a frame of the game's (a chat window's line to type in) the footer stands
--                                      under while the pad is on it, in place of the game's own footer there:
--       opts.align       "LEFT": along its left edge (the middle, else)
--       opts.on(frame), opts.off(frame)   the footer came under it, and went (the game's own legend faded, back)
--       opts.panel       the game's frame it stands in that the navigation focuses (its chat window): while that is
--                        the focused one the footer is the host's wherever the pad stands in it, or before it stands
--                        anywhere, and the pad is put on the host once as it comes
--       opts.anchor      a frame, or function(host) -> frame, that the footer stands under or over instead of `host`
--                        itself (the whole chat window or its housing around an edit box); defaults to opts.panel
--                        when set, else `host`
--       opts.game, opts.quiet   a game window whose legend ours stands in place of (faded), its words not read: what
--                        is said is ours alone (a page of ours in it: the spellbook). opts.back: B's words.
--                        UI.PadHost(frame, false) lets go.
--   UI.PadGame(frame, on)              a window of the game's that a look of ours dresses: while the pad is in it, the
--                                      footer stands under it in place of the game's own, saying what the game's
--                                      says, key for key (its legend read, then faded). The keys stay the game's.
--                                      on false: let go (the game's footer back).
--   UI.PadCatch(spec) -> true          waits for the next button pressed, as the game's "press a button to bind"
--                                      does. While it waits every pad button is ours: B lets go, the footer says
--                                      spec.text by B's Cancel, and any other press runs spec.press(padKey, held).
--                                      Out of a fight, in gamepad mode.
--       spec.hold        pad keys pressed with another (the triggers): held, never a press. `held` names those down.
--       spec.window      the window it waits in: it lets go once that is out of sight
--       spec.done(caught)   it ended: a press caught, or let go
--     UI.PadCatch(nil) lets go. UI.PadCatching(): the spec waited on, or nil.
--   UI.PadPress(control, command)      while the pad is on `control` (a button of ours in a window of the game's), A
--                                      runs the game's binding command (TOGGLEGAMEMENU): the game does it, its own
--                                      way. nil lets go. UI.PadPressing(control): A is bound so now.
--   UI.PadTabs(strip)                  a UI.Tabs strip: LB and RB open the tab before and after the open one,
--                                      in the frame it stands in, where nothing nearer takes the shoulders
--   UI.PadFooter()                     the footer (for a look that dresses it, and for tests)
--   UI.PadFootNow()                    looked at again now (after something changed what a key would do)
--   UI.PadFootSoon()                   ... the next frame, once however many ask. (The item on the cursor taken or
--                                      put down is heard here already: CURSOR_CHANGED.)
local FOOT = {
	-- (The game's footer order: PromptedBindingFooter's.)
	ORDER = { "A", "X", "Y", "DPAD", "LB", "RB", "LT", "RT", "LS", "RS", "BACK", "START", "B" },
	-- (BACK: the pad's left small button, View; the game's own "focus the interface or not" while nothing of ours
	-- takes it, as its own bags take it for their search.)
	KEY = { A = "PAD1", X = "PAD3", Y = "PAD4", LB = "PADLSHOULDER", RB = "PADRSHOULDER", BACK = "PADBACK", B = "PAD2",
		DPAD = "DIRPAD", LT = "PADLTRIGGER", RT = "PADRTRIGGER", LS = "PADLSTICK", RS = "PADRSTICK", START = "PADFORWARD" },
	-- Keys only said: a game window's own (UI.PadGame), never an action of ours.
	SAID = { DPAD = true, LT = true, RT = true, LS = true, RS = true, START = true },
	-- A game legend's key names (GamepadConstants) to the footer's slots.
	GAME = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB",
		PADLTRIGGER = "LT", PADRTRIGGER = "RT", PADBACK = "BACK", PADFORWARD = "START",
		DIRPAD = "DPAD", DIRPADHORIZONTAL = "DPAD", DIRPADVERTICAL = "DPAD",
		PADDUP = "DPAD", PADDDOWN = "DPAD", PADDLEFT = "DPAD", PADDRIGHT = "DPAD",
		PADLSTICK = "LS", PADLSTICKAXIS = "LS", PADRSTICK = "RS", PADRSTICKAXIS = "RS",
		["<right-stick-vertical>"] = "RS", ["<right-stick-horizontal>"] = "RS" },
	-- The glyph a game key is drawn as, where it isn't its own.
	GAMEGLYPH = { ["<right-stick-vertical>"] = "PADRSTICKAXIS", ["<right-stick-horizontal>"] = "PADRSTICKAXIS" },
	PAIRS = { LB = "RB", LT = "RT" },   -- (two keys of one prompt that stand as one: both glyphs, the words once)
	DIM = 0.5,   -- a prompt the game shows but can't be pressed now (its own: InputPromptMixin:DisablePrompt)
	presses = setmetatable({}, { __mode = "k" }),   -- control -> a binding command A runs (UI.PadPress)
	glyphs = {}, dim = {}, paired = {}, second = {}, faded = setmetatable({}, { __mode = "k" }),
	BOUND = { "X", "Y", "LB", "RB", "BACK" },
	HELD = { "A", "B", "X", "Y", "LB", "RB", "BACK" },   -- every key the footer may bind
	steps = setmetatable({}, { __mode = "k" }),   -- control -> { panel, back }: where B takes the pad from it
	hosts = setmetatable({}, { __mode = "k" }),   -- a frame of the game's -> its opts (UI.PadHost)
	panels = setmetatable({}, { __mode = "k" }),  -- a host's panel -> the host
	-- Its height, a glyph's size (the game's own prompts are 24), between prompts, its ends, glyph to words, off the window.
	H = 36, GLYPH = 24, GAP = 18, SIDE = 12, APART = 6, OFF = 6,
	EVERY = 0.1, CHECK = 0.5,   -- seconds: what the pad is on looked at; the keys' bindings looked at
	actions = setmetatable({}, { __mode = "k" }),   -- frame -> { [key] = action }
	strips = setmetatable({}, { __mode = "k" }),
	now = {}, from = {}, words = {}, set = {}, want = {}, has = {}, saw = {}, NONE = {},
	-- Every pad button a catch takes (UI.PadCatch). Start and View stay the game's: its menu, and the interface.
	CATCH = { "PAD1", "PAD2", "PAD3", "PAD4", "PAD5", "PAD6", "PADDUP", "PADDDOWN", "PADDLEFT", "PADDRIGHT",
		"PADLSHOULDER", "PADRSHOULDER", "PADLTRIGGER", "PADRTRIGGER", "PADLSTICK", "PADRSTICK" },
	caught = {},   -- pad key -> the button its catch binding clicks
	up = {}, gameSaid = {}, armStr = {}, cmdStr = {},
	NAME = { A = "ShyPadFootA", B = "ShyPadFootB", X = "ShyPadFootX", Y = "ShyPadFootY",
		LB = "ShyPadFootLB", RB = "ShyPadFootRB", BACK = "ShyPadFootBACK" },
	SEC_NAME = { A = "ShyPadFootAPress", B = "ShyPadFootB", X = "ShyPadFootX", Y = "ShyPadFootY",
		LB = "ShyPadFootLB", RB = "ShyPadFootRB", BACK = "ShyPadFootBACK" },
	CLICK_A = "ShyPadFootA:LeftButton", CLICK_B = "ShyPadFootB:LeftButton",
	ANCHOR_TOP = { [false] = "TOP", [true] = "TOPLEFT" },
	ANCHOR_BOT = { [false] = "BOTTOM", [true] = "BOTTOMLEFT" },
}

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

-- A and B say their own words unless told; told false, nothing (a press there does nothing worth saying).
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

-- The game's legend under a window of the game's: a frame of its footer (InputPromptLegends.CreateInputLegend) that
-- stands in the window or in a frame of it. The nearest shown one up from the control the pad is on.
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
-- (The game's legend under ours faded, its alpha only; given back as ours goes.)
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

-- The prompts the game's legend shows, read into the footer's slots where nothing of ours says a key already.
-- Each prompt's words and its keys (InputIcons' mappedButtonKey), dimmed where the game can't press it now.
local NONE = {}
local function Plain(text)
	if type(text) ~= "string" or issecretvalue(text) then return nil end
	if text:find("|", 1, true) then text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
	return text ~= "" and text or nil
end
function FOOT.ReadGame(legend, now, from)
	local frames = rawget(legend, "promptFrames")
	for _, name in ipairs(rawget(legend, "promptFramesAddOrder") or NONE) do
		local prompt = frames[name]
		if prompt and prompt:IsShown() then
			local desc = rawget(prompt, "ControlDescText")
			local fs = type(desc) == "table" and rawget(desc, "FontString") or nil
			local words = Plain(fs and fs:GetText())
			local icons = rawget(prompt, "InputIcons") or NONE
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
-- The host whose panel the navigation has focused, where the pad stands in that panel or nowhere yet. (The game opens
-- a chat window's navigation before it shows its line to type in, the line its own aim is at: the pad then stands
-- on nothing.) The pad is put on the host the first time it is seen so, each time the panel comes.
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
-- The footer under a host of the game's, or no longer: it is told. While it stands there, told again at each look:
-- what the game makes of its own footer comes when the game first shows it, which may be after ours came.
function FOOT.Host(host)
	local was = FOOT.hosted
	FOOT.hosted = host
	local off = was ~= host and was and FOOT.hosts[was] and FOOT.hosts[was].off
	if off then off(was) end
	local on = host and FOOT.hosts[host].on
	if on then on(host) end
end

-- The game's window one of ours stands in (UI.WindowIn: a vendor's, a flight master's), focused with the pad on
-- nothing of ours (the game came back to it as a window over it closed: the bags at a vendor). Its own B would
-- press its own close, put away under ours: so ours is the closer (B its secure ×), and the pad is put on ours (its
-- first, PAD.First), once each time the game's window comes back to the focus.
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
	if up then return nil end   -- (on ours: the footer's own way)
	if not FOOT.backIn then
		FOOT.backIn, FOOT.backBox = panel, box
		UI.PadAim(panel, FirstBack)
	end
	return box
end

-- Whether the pad stands on a step's end now (B takes it back): for a window's words, "Back" rather than "Close".
function UI.PadStepOf(at) return at ~= nil and FOOT.steps[at] ~= nil end

function UI.PadStep(panel, to, back)
	if not UI.PadOn() then return end
	FOOT.steps[to] = { panel = panel, back = back }
	UI.PadAim(panel, to)
	FOOT.dirty = UI.PadAt() == to
	FOOT.Wake()
end
-- What B is bound to: on a step's end, the pad back where the step began; in a window of ours whose × is a secure
-- press of the game's own close (a desk), that very press, made securely here (its attributes, set out of a fight
-- as the footer looks): the game closes its window its own way. Else our window's own close (PAD.Back).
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
-- B's secure press: the window's own close button where it has one (a secure × of ours, or the game's), on no step.
function FOOT.ArmB(step, closer)
	local b = FOOT.ProxyB()
	-- (Its CloseButton, else the × in its head: what its own close is pressed as.)
	local head = closer and rawget(closer, "head")
	local x = type(head) == "table" and rawget(head, "close") or nil
	-- (A piece on the screen has no close pressed: B gives the pad back, PAD.Back.)
	local press = not step and closer and not PAD.pieces[closer] and (rawget(closer, "CloseButton") or (type(x) == "table" and x.GetObjectType and x) or nil) or nil
	if press ~= FOOT.pressesClose then
		FOOT.pressesClose = press
		b:SetAttribute("type", press and "click" or nil)
		b:SetAttribute("clickbutton", press)
	end
end

-- The frame of ours the navigation is in: the nearest one up from the control that was handed to it, or a window of
-- ours standing in a game's window (UI.WindowIn: never handed over itself, a window all the same: its footer, its
-- tabs' shoulders, A's and B's words).
function FOOT.WindowOf(at)
	local f = at
	while f do
		if PAD.shown[f] or PAD.within[f] then return f end
		f = f:GetParent()
	end
end

-- The tab strip nearest the control, in its window: the one whose frames meet the control's soonest going up.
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

-- The open tab's neighbour that way that can be opened, or nil.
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

-- The windows the game's triggers step between: the frames its manager lists that are in sight.
FOOT.WINDOWS = { text = "Windows", pair = "Windows", shows = true }
-- View on a HUD piece, and X on a part of one that has a menu.
FOOT.ONWARD = { text = function(_, frame) return PAD.NextPiece(frame) and "Next" or "Play" end,
	run = function(_, frame) PAD.Onward(frame) end }
FOOT.MENU = { text = "Menu", run = function() if FOOT.menuOpen then FOOT.menuOpen() end end }
function FOOT.Listed(manager)
	local n = 0
	for _, frame in ipairs(rawget(manager, "shownFrames") or FOOT.NONE) do
		if type(frame) == "table" and frame.IsVisible and not frame:IsForbidden() and frame:IsVisible() then n = n + 1 end
	end
	return n
end

-- (An addon's action that errs is not now: never a look stopped half way, keys left bound to a window gone.)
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
	return text   -- (false: nothing said; for A and B, not even their own words)
end

-- The pad's buttons as the family shows them (Media/Pad*.blp, every size in each): a face
-- of the panel's dark in a rim of the theme's metal, and on it the button's name in the theme's letters, or a
-- PlayStation pad's symbol, in the color that pad gives it. Named for the pad in your hands: its label style says
-- which (Xbox's letters, PlayStation's shapes, Nintendo's letters the other way round; any other, Xbox's).
--   UI.PadGlyph(parent, size) -> glyph   size: a face button's height and width (a shoulder or trigger twice as wide)
--   glyph:Set(padKey) -> its width        PAD1..PAD4, PADLSHOULDER, PADRSHOULDER, PADLTRIGGER, PADRTRIGGER, PADD*
--                                          (the way lit), PADLSTICK/PADRSTICK (pressed), PADLSTICKAXIS/PADRSTICKAXIS
--                                          (tilted), PADBACK/PADFORWARD (the two small buttons, the pad's own marks)
--   UI.PadStyle()                          "Letters", "Shapes" or "Reverse"
local GLYPH = {
	STYLE = { Shapes = "Shapes", Reverse = "Reverse" },   -- (any other: Letters)
	WORD = {
		Letters = { PAD1 = "A", PAD2 = "B", PAD3 = "X", PAD4 = "Y", PADLSHOULDER = "LB", PADRSHOULDER = "RB", PADLTRIGGER = "LT", PADRTRIGGER = "RT" },
		Reverse = { PAD1 = "B", PAD2 = "A", PAD3 = "Y", PAD4 = "X", PADLSHOULDER = "L", PADRSHOULDER = "R", PADLTRIGGER = "ZL", PADRTRIGGER = "ZR" },
		Shapes = { PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADLTRIGGER = "L2", PADRTRIGGER = "R2" },
	},
	SYMBOL = { PAD1 = "PadCross", PAD2 = "PadCircle", PAD3 = "PadSquare", PAD4 = "PadTriangle" },
	INK = {   -- (a face button's own color on that pad; Nintendo's are plain)
		Letters = { PAD1 = { 0.45, 0.80, 0.38, 1 }, PAD2 = { 0.92, 0.40, 0.36, 1 }, PAD3 = { 0.42, 0.64, 0.96, 1 }, PAD4 = { 0.96, 0.82, 0.34, 1 } },
		Shapes = { PAD1 = { 0.47, 0.62, 0.94, 1 }, PAD2 = { 0.92, 0.42, 0.40, 1 }, PAD3 = { 0.88, 0.55, 0.78, 1 }, PAD4 = { 0.40, 0.82, 0.62, 1 } },
	},
	SHAPE = { PADLSHOULDER = "PadBumper", PADRSHOULDER = "PadBumper", PADLTRIGGER = "PadTrigger", PADRTRIGGER = "PadTrigger",
		PADDUP = "PadDpad", PADDDOWN = "PadDpad", PADDLEFT = "PadDpad", PADDRIGHT = "PadDpad",
		DIRPAD = "PadDpad", DIRPADHORIZONTAL = "PadDpad", DIRPADVERTICAL = "PadDpad" },   -- (the whole d-pad: no way lit)
	-- Over the face: the d-pad's way lit, a stick's dish (pressed) or its points (tilted), in the head's ink or metal.
	OVER = { PADDUP = "PadDpadUp", PADDDOWN = "PadDpadDown", PADDLEFT = "PadDpadLeft", PADDRIGHT = "PadDpadRight",
		PADLSTICK = "PadStickRing", PADRSTICK = "PadStickRing", PADLSTICKAXIS = "PadStickTilt", PADRSTICKAXIS = "PadStickTilt" },
	LIT = { PADDUP = true, PADDDOWN = true, PADDLEFT = true, PADDRIGHT = true },
	-- The two small buttons: the pad's own marks on a face.
	SMALL = { Letters = { PADBACK = "PadView", PADFORWARD = "PadMenu" }, Shapes = { PADBACK = "PadShare", PADFORWARD = "PadMenu" },
		Reverse = { PADBACK = "PadMinus", PADFORWARD = "PadPlus" } },
	-- A stick's words: two letters (smaller, GLYPH.PAIR) pressed, one tilted.
	STICK = { Letters = { PADLSTICK = "LS", PADRSTICK = "RS" }, Reverse = { PADLSTICK = "LS", PADRSTICK = "RS" },
		Shapes = { PADLSTICK = "L3", PADRSTICK = "R3" } },
	TILT = { PADLSTICKAXIS = "L", PADRSTICKAXIS = "R" },
	PAIR = 0.40,
	-- A face's letter and a shoulder's or trigger's word, of the glyph's height; the shine's strength; how much of a
	-- wide canvas (twice the height) a shape's art fills, so the words beside it stand as near as a face's
	-- (the art: a bumper 28 units of its 48, a trigger 26).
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
-- (Returns its width as seen, and how far its art stands in from each side of its frame.)
local function SetGlyph(self, padKey)
	local style, size, per, painted = UI.PadStyle(), self.size, UI.Per(self), Theme.painted
	if self.shyKey == padKey and self.shyStyle == style and self.shyPer == per and self.shyPainted == painted then
		return self.shyW, self.shyInset
	end
	local shape = GLYPH.SHAPE[padKey] or "PadFace"
	local wide = shape == "PadBumper" or shape == "PadTrigger"
	-- (In whole pixels where it stands, its art drawn on the pixel grid: the face, its rim and its letter round alike.)
	local w, h = UI.Px(wide and size * 2 or size, per, 1), UI.Px(size, per, 1)
	self:SetSize(w, h)
	if self.shape ~= shape then
		self.shape = shape
		UI.Mipped(self.face, Shy.MEDIA .. shape)
		UI.Mipped(self.rim, Shy.MEDIA .. shape .. "Rim")
		self.shine:SetShown(shape ~= "PadDpad")
		if shape ~= "PadDpad" then UI.Mipped(self.shine, Shy.MEDIA .. shape .. "Shine") end
	end
	-- A face button wears its own color on that pad, rim and letter; the rest the theme's metal and the head's ink.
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
		-- Its capitals on the glyph's middle, by the face's own measures (the baseline that far down its line, the
		-- capitals that tall), and its middle on the glyph's: its top left corner on a whole pixel.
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
	UI.Tint(g.face, C.bg)   -- (tinted, as all art of ours: Paint would set a flat color in its place)
	g.rim = Art(2)
	g.shine = Art(3)
	UI.Tint(g.shine, GLYPH.WHITE, GLYPH.SHINE)
	g.over = Art(4)   -- (the d-pad's way lit, a stick's dish or points)
	g.mark = Art(5)   -- (a symbol is drawn on a face's own square)
	g.word = g:CreateFontString(nil, "OVERLAY")
	g.word:SetShadowOffset(0, -1)
	g.word:SetShadowColor(0, 0, 0, 0.6)
	g.Set = SetGlyph
	return g
end

-- The secure button that stands for a key, one each, made the first time it is bound. (A's is its own name: the
-- plain button A clicks ours with keeps "A", FOOT.ProxyA.)
function FOOT.Name(key) return FOOT.NAME[key] or ("ShyPadFoot" .. key) end
function FOOT.SecureName(key) return FOOT.SEC_NAME[key] or FOOT.Name(key == "A" and "APress" or key) end
function FOOT.Proxy(key)
	local name = FOOT.SecureName(key)
	local b = _G[name]
	if b then return b end
	b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("useOnKeyDown", false)   -- (once, on the release: the game's own secure action and ours alike)
	b:HookScript("OnClick", function(_, _, down)
		if down then return end
		-- (Its run, where its secure part gave the press nothing to do this time.)
		local action = FOOT.now[key]
		if action and action.run and not (action.secure and next(FOOT.set[key] or FOOT.NONE)) then action.run(FOOT.at, FOOT.from[key]) end
		FOOT.dirty = true
		FOOT.Wake()
	end)
	return b
end

-- A button of ours the A key clicks: one of the family's make (UI.KeyPress, UI.Press, UI.PadOwn, which mark it), not a menu's
-- row (the navigation's own press reaches a row's click; a secure row's is FOOT.Cover).
function FOOT.Ours(at)
	return rawget(at, "OnSmartNavClick") == P.NavClick and rawget(at, "item") == nil
end
-- A control with a secure button over it (UI.SecureOver, a game click's cover, a menu's secure row): the mouse's click
-- is that button's, so A presses it too. Its binding, or nil.
function FOOT.Cover(at)
	local cover = at and UI.SecureOverOf and UI.SecureOverOf(at)
	return cover and cover.padClick or nil
end
-- What A is bound to: a plain button that clicks the one the pad is on, inside your press.
function FOOT.ProxyA()
	local name = FOOT.Name("A")
	local b = _G[name]
	if b then return b end
	b = CreateFrame("Button", name, UIParent)
	b:RegisterForClicks("AnyUp")
	b:SetScript("OnClick", function()
		local at = UI.PadAt()   -- (where the pad is now, not where it was at the last look)
		if at and FOOT.Ours(at) then P.PadPress(at) end
		FOOT.dirty = true
		FOOT.Wake()
	end)
	return b
end

-- A secure button's attributes taken away: those it was given for what its key did.
function FOOT.Disarm(key)
	local set = FOOT.set[key]
	if not set or next(set) == nil then return end
	local proxy = FOOT.Proxy(key)
	for attr in pairs(set) do
		proxy:SetAttribute(attr, nil)
		set[attr] = nil
	end
end
-- ... and given those for what it does now. Returns the binding: the button's name and the mouse button.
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

FOOT.owner = CreateFrame("Frame")
FOOT.catcher = CreateFrame("Frame")   -- (a catch's bindings: UI.PadCatch)
FOOT.bindCmd, FOOT.bindName, FOOT.bindBtn = {}, {}, {}
-- The keys bound to what they do now. Bound again whenever anything differs from what they were, or the game's
-- binding of one of them has become the newer since (what the key does is then no longer what it was after ours).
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

-- Every key let go and the footer put away (out of gamepad mode, out of our frames, a fight coming).
function FOOT.Off()
	if FOOT.catch then UI.PadCatch(nil) end
	FOOT.at, FOOT.window, FOOT.closer, FOOT.pressAt, FOOT.legend = nil, nil, nil, nil, nil
	FOOT.wasFocused, FOOT.wasPanel = nil, nil
	for _, key in ipairs(FOOT.ORDER) do FOOT.now[key], FOOT.from[key], FOOT.want[key] = nil, nil, nil end
	if FOOT.frame then FOOT.frame:Hide() end
	FOOT.Host(nil)
	FOOT.want.A, FOOT.want.B = nil, nil
	if InCombatLockdown() then return end
	for _, key in ipairs(FOOT.BOUND) do FOOT.Disarm(key) end
	if FOOT.pressesClose then FOOT.ArmB(nil, nil) end   -- (B's press let go of the window it closed)
	if next(FOOT.has) == nil then return end
	ClearOverrideBindings(FOOT.owner)
	wipe(FOOT.has)
	wipe(FOOT.saw)
end

-- What each key does where the pad is now, the keys bound to it and the footer laid.
function FOOT.Refresh()
	FOOT.dirty = false
	if InCombatLockdown() or not UI.PadOn() then return FOOT.Off() end
	if FOOT.catch then return FOOT.Catching() end
	local manager = GamepadMode.FrameControlsManager
	local nav = SmartNavigation
	local at = UI.PadAt()
	FOOT.looked = at
	FOOT.wasFocused = manager.isUIFocused and true or false
	FOOT.wasPanel = manager.isUIFocused and (rawget(manager, "focusedFrame") or (nav and nav.GetActiveFrame and nav:GetActiveFrame())) or nil
	PAD.SweepSoon()   -- (the manager's frames looked over a moment after: PAD.Sweep)
	-- (A window closed: the navigation may still name the control it was on, out of sight. Nothing of the footer's
	-- stays bound to it: A held so would keep A from the world, the NPC you'd talk to again.)
	if at then
		local seen = at:IsVisible()   -- (secret on the game's aura buttons: nothing of ours binds to those)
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
	-- What the control and the frames round it say, up to the frame of ours it stands in, or (in a window of the
	-- game's: a chat window's line to type in) as far up as they go.
	local acted, host = false, nil
	local f = focused and at or window
	while f do
		local list = FOOT.actions[f]
		if list then
			for key, action in pairs(list) do
				if now[key] == nil then now[key], from[key], acted = action, f, true end
			end
		end
		if not host and FOOT.hosts[f] then host = f end
		if f == window then break end
		f = f:GetParent()
	end
	if window then host = nil end
	-- (A window of the game's we dress: what its own footer says, for the keys nothing of ours took.)
	FOOT.legend = nil
	if host and FOOT.hosts[host].game and PAD.dressed[host] then host = nil end   -- (a window of ours stands in it)
	if host and FOOT.hosts[host].game then
		FOOT.legend = FOOT.GameLegend(at, host)
		if FOOT.legend and not FOOT.hosts[host].quiet then
			FOOT.ReadGame(FOOT.legend, now, from)
			acted = true
		end
	end
	-- A window of ours standing in one of the game's (Mail, Auction House, Merchant, Flights, Professions): while the
	-- game's window has its own CloseButton (Blizzard itself hides it in gamepad mode, and SmartNavigation:AttemptClose
	-- still clicks it via MouseDown/MouseUp), B stays the navigation's own so the game closes its window cleanly.
	-- Clicking the game's close through our secure button's clickbutton attribute taints the hide and leaves
	-- InputBindingManager's bindings tainted. Only a step back, UI.PadInstead, or a window without a CloseButton takes
	-- B through ShyPadFootB.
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
		-- (One in place of a game window, UI.PadInstead: B stays the secure press of the game's close.)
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
	-- A HUD piece View walks to (UI.PadPiece): View goes on to the next, or back to the game after the last.
	if window and PAD.reach[window] and now.BACK == nil then now.BACK, from.BACK = FOOT.ONWARD, window end
	-- A part with a right-click menu (Shy.HUD's pieces): X opens it.
	FOOT.menuOpen = nil
	if focused and window and now.X == nil and Shy.HUD and Shy.HUD.MenuOf then
		FOOT.menuOpen = Shy.HUD.MenuOf(at, window)
		if FOOT.menuOpen then now.X, from.X = FOOT.MENU, window end
	end
	-- More than one window up: the triggers step between them, the game's own keys. Said, never bound.
	if window and now.LT == nil and now.RT == nil and FOOT.Listed(manager) > 1 then
		now.LT, from.LT = FOOT.WINDOWS, window
		now.RT, from.RT = FOOT.WINDOWS, window
	end
	local words, any = FOOT.words, false
	for _, key in ipairs(FOOT.ORDER) do
		local text = Words(now[key], at, from[key])
		-- (Greyed: said, but nothing to do where the pad is now. The key is let go.)
		local off = now[key] ~= nil and now[key].off ~= nil and text and Asked(now[key].off, at, from[key]) and true or false
		if off then FOOT.dim[key] = true end
		if key ~= "A" and key ~= "B" then
			if text == false then text = nil end
			-- (Said only: the game's own key does it, and stays the game's.)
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
	-- A told what it does (a secure part, or a run of its own): its own secure button, not the plain click.
	local a = now.A
	if a and (a.secure or a.run) and words.A and not FOOT.dim.A then
		FOOT.want.A = FOOT.Arm("A", a, at, from.A)
	elseif a and FOOT.dim.A then
		FOOT.Disarm("A")
		if FOOT.want.A and not press then FOOT.want.A = nil end
	else
		FOOT.Disarm("A")
	end
	-- (In a window of the game's: the keys alone, no footer of ours, unless it is a host: a chat window's line to
	-- type in, where ours stands in place of the game's own.)
	if not window then
		FOOT.Bind()
		FOOT.Host((host and any) and host or nil)
		if host and any then
			OwnWord(words, "A", nil)
			-- (A game window's: only what its own says, unless ours speaks for it whole: quiet.)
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
	-- A window always says what A and B do; a frame of ours that isn't one (a menu) only says what more it offers.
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

-- A catch's binding for a pad key: a plain button of its own that hears both the press and the release.
function FOOT.CatchButton(padKey)
	local name = "ShyPadCatch" .. padKey
	if _G[name] then return name end
	local b = CreateFrame("Button", name, UIParent)
	b:RegisterForClicks("AnyDown", "AnyUp")
	b:SetScript("OnClick", function(_, _, down) FOOT.Caught(padKey, down) end)
	return name
end
-- Every pad button bound to the catch, the newest bindings there are. Again whenever one isn't ours any more.
function FOOT.CatchBind()
	local spec = FOOT.catch
	ClearOverrideBindings(FOOT.catcher)
	wipe(FOOT.caught)
	local function Take(padKey)
		if FOOT.caught[padKey] then return end
		local name = FOOT.CatchButton(padKey)
		SetOverrideBindingClick(FOOT.catcher, true, padKey, name, "LeftButton")
		FOOT.caught[padKey] = GetBindingAction(padKey, true)
	end
	for _, padKey in ipairs(spec.hold or FOOT.NONE) do Take(padKey) end
	for _, padKey in ipairs(FOOT.CATCH) do Take(padKey) end
end
-- A press waited on. Acted on at its release, so the release goes nowhere else (A would cast the spell under the
-- pad), with what was held as it went down.
function FOOT.Caught(padKey, down)
	local spec = FOOT.catch
	if not spec or InCombatLockdown() then return end
	for _, hold in ipairs(spec.hold or FOOT.NONE) do
		if hold == padKey then return end
	end
	if down then
		local held = {}
		for _, hold in ipairs(spec.hold or FOOT.NONE) do
			if IsKeyDown(hold) then held[hold] = true end
		end
		FOOT.down, FOOT.held = padKey, held
		return
	end
	if FOOT.down ~= padKey then return end   -- (its press came before the catch: X that started it)
	local held = FOOT.held
	if padKey == FOOT.KEY.B then return UI.PadCatch(nil) end
	FOOT.Release()
	if spec.press then spec.press(padKey, held) end
	if spec.done then spec.done(true) end
end
-- The catch over: its bindings let go and the footer as it was.
function FOOT.Release()
	FOOT.catch, FOOT.lead, FOOT.down, FOOT.held = nil, nil, nil, nil
	if not InCombatLockdown() then ClearOverrideBindings(FOOT.catcher) end
	wipe(FOOT.caught)
	FOOT.dirty = true
	FOOT.Wake()
end
function UI.PadCatch(spec)
	if spec == nil then
		local was = FOOT.catch
		if not was then return false end
		FOOT.Release()
		if was.done then was.done(false) end
		return true
	end
	if InCombatLockdown() or not UI.PadOn() then return false end
	if FOOT.catch then UI.PadCatch(nil) end
	FOOT.catch = spec
	FOOT.Refresh()   -- (the footer's own keys let go first, then the catch's bound: FOOT.Catching)
	FOOT.Wake()
	return true
end
function UI.PadCatching() return FOOT.catch end
-- While a catch waits: the footer's own keys let go, B's Cancel and the words, under the window it waits in.
function FOOT.Catching()
	local spec = FOOT.catch
	local window = spec.window
	if not (window and window:IsVisible()) then return UI.PadCatch(nil) end
	if next(FOOT.has) ~= nil then
		ClearOverrideBindings(FOOT.owner)
		wipe(FOOT.has)
		wipe(FOOT.saw)
	end
	local again = next(FOOT.caught) == nil
	for padKey, action in pairs(FOOT.caught) do
		if GetBindingAction(padKey, true) ~= action then again = true end
	end
	if again then FOOT.CatchBind() end
	for _, key in ipairs(FOOT.ORDER) do
		FOOT.now[key], FOOT.from[key], FOOT.want[key], FOOT.words[key], FOOT.dim[key] = nil, nil, nil, nil, nil
	end
	FOOT.at, FOOT.window, FOOT.closer, FOOT.pressAt, FOOT.legend = nil, window, nil, nil, nil
	FOOT.Host(nil)
	FOOT.words.B = FRAME_ACTION_CANCEL
	FOOT.lead = spec.text
	FOOT.Lay(window)
end

function UI.PadFooter()
	local foot = FOOT.frame
	if foot then return foot end
	foot = CreateFrame("Frame", nil, UIParent)
	foot:SetFrameStrata("DIALOG")
	foot:SetHeight(FOOT.H)
	foot:EnableMouse(false)
	-- A piece in the look you picked (and again as you pick another), read at a glance over the world.
	UI.Panel(foot, { hud = true, mini = true, read = true, brackets = false, line = false })
	foot.slots = {}
	for i, key in ipairs(FOOT.ORDER) do
		local glyph = UI.PadGlyph(foot, FOOT.GLYPH)
		local text = UI.Text(foot, "", UI.TYPE.label)
		foot.slots[key] = { glyph = glyph, text = text, index = i }
	end
	foot.lead = UI.Text(foot, "", UI.TYPE.label)   -- (a catch's words, before the keys: UI.PadCatch)
	foot.lead:Hide()
	foot:Hide()
	FOOT.frame = foot
	return foot
end

-- A keyboard's legend in the footer's look: the keys that do something now, each a key cap (the footer's shoulder
-- button drawn out to the key's name) and its words, left to right in one plate with the footer's housing and
-- measures. For what can't be found by trying (a
-- key held while you drag), never for what a click shows. Hidden in gamepad mode: the footer speaks for the pad.
--   UI.KeyLegend(name) -> legend   one a name, made the first time; a frame of its own the caller places
--   legend:Say(prompts)            prompts = { { keys = { "Ctrl", "Z" }, text = "Undo" }, ... }, laid again only when
--                                  they change; its width fits them, nothing cut. nil or none: hidden
FOOT.legends = {}
FOOT.CAP = { H = 20, PAD = 6, LEAST = 20 }
-- A key cap: textures on the legend itself, no frame of its own. The bumper's face, rim and shine, each cut in
-- three: its round ends kept, its middle drawn out. (Its art fills GLYPH.FILLS of a canvas twice as wide as tall,
-- so a round end is a quarter of the canvas.)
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
		UI.Tint(cap[1][i], C.bg)   -- (tinted, as the footer's glyphs are)
		UI.Tint(cap[2][i], Theme.skin.metal)
		UI.Tint(cap[3][i], GLYPH.WHITE, GLYPH.SHINE)
	end
	cap.text = UI.Text(legend, "", UI.TYPE.small)
	cap.text:SetPoint("CENTER", cap[1][2], "CENTER")
	return cap
end
-- Lays the cap `wide` across and `tall` high, its top left corner `x` in from the legend's and `y` down.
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
	-- (Hidden, it keeps what it last laid: the same keys again only show it.)
	if not prompts or #prompts == 0 or (UI.PadOn and UI.PadOn()) then
		legend:Hide()
		return
	end
	-- (The same prompts as last time, at the same scale: nothing laid again.)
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
			-- (Caps of one chord stand closer than the last cap and its words.)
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

-- The prompts laid left to right, the footer under the window (over its foot, inside it, where the screen ends
-- below it).
-- Every edge on a whole pixel where it stands: the glyphs and the words at whole pixels in, the plate an even
-- number of pixels wide, so centred under a window it stands no half pixel off.
function FOOT.GlyphOf(key) return FOOT.glyphs[key] or FOOT.KEY[key] end
function FOOT.Lay(window, align)
	local foot = UI.PadFooter()
	local per = UI.Per(foot)
	local style, painted = UI.PadStyle(), Theme.painted
	-- LB and RB that say the same (action.pair: "Tabs") stand as one: both glyphs, then the words once. So do LT and RT.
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
	local place = (not bottom or bottom * scale > room) and 1
		or (top and UIParent:GetHeight() - top * scale > room) and 2 or 3
	local level = place == 3 and ((window.GetFrameLevel and window:GetFrameLevel() or (window:GetParent() and window:GetParent():GetFrameLevel() or 0)) + 50) or 0
	-- Skip layout when every shown prompt, glyph, style, scale, and placement matches what is already drawn.
	local same = foot:IsShown() and foot.layWindow == window and foot.laySide == side
		and foot.layPlace == place and foot.layLevel == level and foot.layPer == per
		and foot.layStyle == style and foot.layLead == FOOT.lead and foot.layPainted == painted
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
	local lead = foot.lead
	lead:SetShown(FOOT.lead ~= nil)
	if FOOT.lead then
		lead:SetText(FOOT.lead)
		local wide, high = lead:GetStringWidth() or 0, lead:GetStringHeight() or 0
		lead:ClearAllPoints()
		lead:SetPoint("TOPLEFT", foot, "TOPLEFT", x, -Px((tall - high) / 2, per))
		x = x + Px(wide, per) + Px(FOOT.GAP, per)
	end
	local Glyph = FOOT.GlyphOf
	local apart, gap = Px(FOOT.APART, per), Px(FOOT.GAP, per)
	for i = 1, #FOOT.ORDER do
		local key = FOOT.ORDER[i]
		local slot = foot.slots[key]
		local pairs_ = paired[key] == true
		local sec_ = second[key] == true
		local text = pairs_ and now[key].pair or words[key]
		local shown = text ~= nil
		local alone = not sec_   -- (paired: the second's glyph only, beside the first's)
		local dim = FOOT.dim[key] == true
		local gKey = shown and Glyph(key) or nil
		slot.layText, slot.layDim, slot.layPair, slot.laySec, slot.layGlyph = text, dim, pairs_, sec_, gKey
		local alpha = dim and FOOT.DIM or 1
		slot.glyph:SetShown(shown)
		slot.glyph:SetAlpha(alpha)
		slot.text:SetShown(shown and alone)
		slot.text:SetAlpha(alpha)
		if shown and pairs_ then
			-- (The first's glyph, then the second's, then the words: the second's own slot lays nothing more.)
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
	foot.layAnchor = nil   -- (a new width: placed again)
	FOOT.Anchor(foot, window, side, place, level, per)
	foot.layWindow, foot.laySide, foot.layPlace, foot.layLevel = window, side, place, level
	foot.layPer, foot.layStyle, foot.layLead, foot.layPainted = per, style, FOOT.lead, painted
	foot:Show()
end

-- Under the window where the screen has room for it, else over its top: never over the window itself, which would
-- hide it (a window stood at the screen's foot, as the bags often are). Along that edge it stays on the screen: a
-- window at the screen's side has its footer slid in, as far as it would run off. A few reads a look; it is anchored
-- again only when where it goes changed (a window dragged near the edge).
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

-- Looked at while a frame of ours is handed to the navigation, or the pad is on a button of ours: interactive changes
-- flush on the next frame, and a paced check every CHECK seconds watches for focus moves, hidden controls, or game
-- overrides without polling every frame.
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
	if FOOT.dirty or FOOT.catch or FOOT.hosted or UI.PadAt() ~= FOOT.looked
		or (at and not at:IsVisible()) or (win and not win:IsVisible())
		or focused ~= FOOT.wasFocused or panel ~= FOOT.wasPanel then
		FOOT.Refresh()
	elseif InCombatLockdown() then
		FOOT.Off()
	else
		FOOT.Bind()
	end
	-- (Also while it stands under a window of the game's: it goes as that window closes.)
	return next(PAD.shown) ~= nil or next(FOOT.has) ~= nil or FOOT.want.A ~= nil or FOOT.want.B ~= nil or FOOT.hosted ~= nil
		or FOOT.catch ~= nil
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
-- (The navigation's moves, heard once it is there: it wakes the footer.)
function FOOT.Hear()
	if FOOT.heard or not (SmartNavigation and SmartNavigation.RegisterCallback) then return end
	FOOT.heard = true
	SmartNavigation:RegisterCallback("SelectedButtonUpdated", function()
		FOOT.dirty = true   -- (the next frame: A must never stay bound to where the pad was)
		FOOT.Wake()
	end, FOOT)
end
Shy:On("SHY_LOGIN", FOOT.Wake)

FOOT.fight = CreateFrame("Frame")
FOOT.fight:RegisterEvent("PLAYER_REGEN_DISABLED")   -- (just before the fight's lockdown: the keys let go)
FOOT.fight:RegisterEvent("PLAYER_REGEN_ENABLED")
FOOT.fight:RegisterEvent("CURSOR_CHANGED")   -- (an item taken or put down: what X does, and A says, changes)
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

-- For /shy pad: what the footer holds.
function PAD.FootAudit()
	local held = {}
	for _, key in ipairs(FOOT.HELD) do
		if FOOT.has[key] then held[#held + 1] = key .. "=" .. FOOT.has[key] .. " (" .. tostring(GetBindingAction(FOOT.KEY[key], true)) .. ")" end
	end
	return "footer: " .. (FOOT.frame and FOOT.frame:IsShown() and "up" or "away") .. ", keys: "
		.. (#held > 0 and table.concat(held, ", ") or "none") .. ", bound " .. tostring(FOOT.binds or 0)
		.. " times, lost to the game " .. tostring(FOOT.lost or 0)
end
