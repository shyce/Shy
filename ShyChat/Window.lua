-- Chat window behavior: font, spacing, fade, toolbar, Blizzard's button column, sent-line history,
-- mouse wheel, copy, links, saved history, duplicate filter. Look.lua has the art.

local ADDON, ns = ...
local UI = Shy.UI
local F = ns.Format
local W = {}
ns.Window = W
W.SETTLE = 1   -- seconds after login (or a layout put on) for the game to have laid its chat windows out

local db
local frames = {}          -- chat frames ShyChat has set up
local tabs = {}            -- tab -> its chat frame
local lastScroll = {}

local function Each(fn) for frame in pairs(frames) do fn(frame) end end

-- The windows are looked at (W.Tick) only when something may have changed: the mouse moved, a toolbar is fading,
-- something stirred (W.Wake), a time came due, and once a beat for what moves without a word. W.Watch decides.
W.STEP = 0.05   -- seconds between looks while there is something to look at
W.BEAT = 1      -- seconds between the looks made anyway
local rest = { stirred = 3, moving = false, over = false, due = 0, x = nil, y = nil }
-- What runs the looks (W.Init): it rests while nothing can change, and is woken by what can.
local watch = { driver = nil, at = -math.huge, alarm = nil }

-- Something the windows' look reads has changed: looked at over the next few steps (the game lays out a step late).
function W.Wake()
	rest.stirred = 3
	if watch.driver then watch.driver:Wake() end
end

-- Font

local OUTLINES = { OUTLINE = "OUTLINE", THICKOUTLINE = "OUTLINE, THICK" }

local function Font()
	for _, f in ipairs(ns.FONTS) do
		if f.value == db.font then return f end
	end
	return ns.FONTS[1]
end

-- The default face is a font family per size (every alphabet); the others are one file over
-- ChatFontNormal. A font object brings its own alignment, color and shadow: keep the region's.
local wearing

local function Wear(region, flags, shadow)
	if wearing then return end
	wearing = true
	local font = Font()
	local _, size = region:GetFont()
	local justify = region:GetJustifyH()
	local r, g, b, a = region:GetTextColor()
	if font.family then
		region:SetFontObject(font.family(math.floor(size + 0.5), flags))
	else
		region:SetFontObject(ChatFontNormal)
		region:SetFont(font.font or (ChatFontNormal:GetFont()), size, flags)
	end
	region:SetJustifyH(justify)
	region:SetTextColor(r, g, b, a)
	region:SetShadowColor(0, 0, 0, shadow and 1 or 0)
	region:SetShadowOffset(1, -1)
	wearing = false
end

-- Blizzard resets a window's font on size changes; Setup post-hooks SetFont with this to reapply ours.
local function WearChat(frame)
	Wear(frame, OUTLINES[db.outline] or "", db.shadow)
end

-- Edit box: sent lines on the arrow keys

-- The client's per-box history (Alt+Up) is lost on reload; this list is saved and restored.
local TYPED_MAX = 32   -- matches an edit box's own history size
local typed = {}       -- oldest first
local refilling

local browsing = {}    -- edit box -> { at = index in `typed`, draft = unsent text }
local lastArrow = 0

local function RememberTyped(editBox, text)
	browsing[editBox] = nil
	if refilling or issecretvalue(text) or type(text) ~= "string" or text == "" then return end
	if typed[#typed] == text then return end
	typed[#typed + 1] = text
	if #typed > TYPED_MAX then table.remove(typed, 1) end
end

-- On this client the arrow keys reach the chat box but its built-in history doesn't step on them,
-- so stepping is done here. Down past the newest restores the draft.
-- Putting the line in with SetText marks it as ours. The box's own Enter then runs it, and a protected
-- slash command (/target and the rest) is refused. Those lines go to a secure button instead: Enter
-- clicks it, and the box is emptied first so its handler has nothing protected left to run.
-- A typing row of ShyChat's own (a whisper's): its protected commands go to the button, the rest are run by the
-- game's own reading of a typed line (W.Run); after either the row stays, emptied, to go on talking.
local RECALL = "ShyChatRecall"
local recall, armedBox, armedText, handing, combatWatch
local placed = {}   -- edit box -> secure line we put there, until it is sent or replaced
local passing       -- edit box handing its keys on to the bindings for the Enter that runs the line
local own = setmetatable({}, { __mode = "k" })   -- typing rows of ShyChat's own

-- A box left passing keys on fires every hotkey while you type. Key passing can't change in a fight,
-- so this runs again when the fight ends and whenever the box takes focus.
local function StopPassing()
	if not passing or InCombatLockdown() then return end
	passing:SetPropagateKeyboardInput(false)
	passing = nil
end

local function SecureLine(text)
	if issecretvalue(text) or type(text) ~= "string" then return nil end
	local command = text:match("^(/[^%s]+)")
	if command and IsSecureCmd(command) then return text end
end

-- The line Enter hands to the button from this box, or nil: a protected command (a chat box's or ours).
local function Runs(box, text)
	return SecureLine(text)
end

-- A command typed in a row of ours that isn't protected (/rl, /dance, /s hi): run as the chat box would run it, by
-- the game's own reading of a line, in a box of ours the way the game runs a macro's lines. Unknown: the game's
-- help line, in the main chat.
local runner
function W.Run(text)
	if not runner then
		runner = Mixin(CreateFrame("EditBox"), ChatFrameEditBoxBaseMixin)
		runner:SetAutoFocus(false)
		runner:Hide()
		runner:SetStickyType("SAY")
		runner.chatFrame = DEFAULT_CHAT_FRAME
	end
	runner:SetChatType("SAY")
	runner:SetText(text)
	runner:SendText()
	runner:SetText("")
end

local function Unbind()
	armedBox, armedText = nil, nil
	if not recall or InCombatLockdown() then return end
	ClearOverrideBindings(recall)
end

local Arm

local function RecallButton()
	if recall then return recall end
	recall = CreateFrame("Button", RECALL, UIParent, "SecureActionButtonTemplate")
	recall:SetAttribute("type", "macro")
	-- A binding click is one Click(), with no down flag. The action has to run on that, not on key-down.
	recall:SetAttribute("useOnKeyDown", false)
	recall:Hide()
	-- The binding click ran the command. Close the box the way a sent line does, without touching
	-- its channel (that attribute has to stay the game's).
	recall:SetScript("PostClick", function(self)
		local box = armedBox
		local text = armedText or self:GetAttribute("macrotext")
		if box then placed[box] = nil end
		Unbind()
		if box then
			RememberTyped(box, text)
			box:SetText("")
			if not own[box] then box:Hide() end
		end
	end)
	combatWatch = CreateFrame("Frame")
	combatWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
	combatWatch:SetScript("OnEvent", function()
		StopPassing()
		local box = armedBox
		local text = box and not issecretvalue(box:GetText()) and box:GetText()
		if box and box:HasFocus() and Runs(box, text) then
			Arm(box, text)
		else
			Unbind()
		end
	end)
	return recall
end

-- True when Enter will click the button. In a fight the binding can't be changed: the line is still
-- remembered so Enter won't hand it to the box, and the binding is dropped once the fight ends.
function Arm(editBox, text)
	armedBox, armedText = editBox, text
	placed[editBox] = text
	if InCombatLockdown() then return false end
	local button = RecallButton()
	button:SetAttribute("macrotext", text)
	SetOverrideBindingClick(button, true, "ENTER", RECALL)
	SetOverrideBindingClick(button, true, "NUMPADENTER", RECALL)
	return true
end

local function OnEnterKey(editBox)
	if editBox ~= armedBox then return end
	-- Name completion accepts its pick on Enter. Leave that to the box.
	if AutoCompleteBox:IsShown() and AutoCompleteBox.parent == editBox then return end
	local text = editBox:GetText()
	if not Runs(editBox, text) then
		placed[editBox] = nil
		Unbind()
		return
	end
	-- In a fight a row of ours can't hand its key on: the line stays for its own Enter to explain.
	if own[editBox] and InCombatLockdown() then return end
	if text ~= armedText then Arm(editBox, text) end
	-- Still dispatching this key: keep the binding until it has clicked, then drop it.
	-- The line is no longer one we put there: focusing the box again must not grab Enter.
	placed[editBox] = nil
	handing = true
	editBox:SetText("")
	if not InCombatLockdown() then
		editBox:SetPropagateKeyboardInput(true)
		passing = editBox
	end
	C_Timer.After(0, function()
		handing = nil
		StopPassing()
		Unbind()
	end)
end

local function OnArrow(editBox, key)
	if key ~= "UP" and key ~= "DOWN" then return end
	if not db.arrowKeys then return end
	-- While Blizzard's name completion is open the arrows pick from it.
	if AutoCompleteBox:IsShown() and AutoCompleteBox.parent == editBox then return end
	-- The same key press can arrive through both hooks.
	if lastArrow == GetTime() then return end
	lastArrow = GetTime()

	local state = browsing[editBox]
	if not state then
		if key == "DOWN" or #typed == 0 then return end
		state = { at = #typed + 1, draft = editBox:GetText() }
		browsing[editBox] = state
	end
	state.at = math.max(1, math.min(#typed + 1, state.at + (key == "UP" and -1 or 1)))
	local text = typed[state.at] or state.draft
	if state.at > #typed then browsing[editBox] = nil end
	if Runs(editBox, text) then
		Arm(editBox, text)
	else
		placed[editBox] = nil
		Unbind()
	end
	editBox:SetText(text)
	editBox:SetCursorPosition(#text)
end

local hookedBoxes = {}

-- Enter on a line the button runs, followed as it is typed, focused and let go of.
local function HookCommands(editBox)
	editBox:HookScript("OnKeyDown", function(self, key)
		if key == "ENTER" or key == "NUMPADENTER" then OnEnterKey(self) end
	end)
	editBox:HookScript("OnTextChanged", function(self, userInput)
		-- (a chat box runs what is typed in it itself: only a line put there is the button's)
		if not userInput or (self ~= armedBox and not own[self]) then return end
		local text = self:GetText()
		if issecretvalue(text) or (self == armedBox and text == armedText) then return end
		if Runs(self, text) then
			Arm(self, text)
		elseif self == armedBox then
			placed[self] = nil
			Unbind()
		end
	end)
	editBox:HookScript("OnEditFocusLost", function(self)
		browsing[self] = nil
		if handing or self ~= armedBox then return end
		Unbind()
	end)
	editBox:HookScript("OnEditFocusGained", function(self)
		if self == passing then StopPassing() end
		local text = self:GetText()
		if (own[self] or (placed[self] and text == placed[self])) and Runs(self, text) then Arm(self, text) end
	end)
	editBox:HookScript("OnHide", function(self)
		browsing[self] = nil
		if handing then return end
		placed[self] = nil
		if self == armedBox then Unbind() end
	end)
end

-- A typing row of ShyChat's own: the commands typed in it run as the chat box's do.
function W.Commands(editBox)
	if own[editBox] then return end
	own[editBox] = true
	HookCommands(editBox)
end

local function SetupEditBox(editBox)
	if not hookedBoxes[editBox] then
		hookedBoxes[editBox] = true
		hooksecurefunc(editBox, "UpdateHeader", ns.Look.EditHeader)
		hooksecurefunc(editBox, "AddHistoryLine", RememberTyped)
		editBox:HookScript("OnArrowPressed", function(self, key) OnArrow(self, key) end)
		editBox:HookScript("OnKeyDown", function(self, key)
			if key ~= "ENTER" and key ~= "NUMPADENTER" then OnArrow(self, key) end
		end)
		HookCommands(editBox)
	end
	editBox:SetAltArrowKeyMode(not db.arrowKeys)
	Wear(editBox, "", true)
	Wear(editBox.header, "", true)
	Wear(editBox.headerSuffix, "", true)
	Wear(editBox.languageHeader, "", true)
	Wear(editBox.prompt, "", true)
end

-- Copy

-- The shared copy box's title carries the accent color: rewritten on SHY_THEME, but only while
-- it still shows our title (another addon may have used the box since).
local copyNote, copyTitle

local function CopyTitle()
	return Shy.Brand.Name("Chat") .. "  |cff888888" .. copyNote .. "|r"
end

local function ShowCopy(note, text)
	copyNote = note
	copyTitle = CopyTitle()
	UI.ShowCopyBox(copyTitle, text)
end
W.ShowCopy = ShowCopy   -- a conversation's lines too (Whispers.lua)

Shy:On("SHY_THEME", function()
	local box = UI.copyBox
	if box and copyTitle and box.title:GetText() == copyTitle then
		copyTitle = CopyTitle()
		box.title:SetText(copyTitle)
	end
end)

function W.CopyFrame(frame)
	local lines = {}
	for i = 1, frame:GetNumMessages() do
		-- As it is shown: our words where the line is ours.
		local entry, line = F.Line(frame, i)
		local message = entry and entry.message
		if line then
			local original, _, _, _, text = F.About(line)
			if not issecretvalue(original) then message = text or original end
		end
		lines[#lines + 1] = (message == nil or issecretvalue(message)) and "(protected message)" or UI.PlainText(message)
	end
	-- A whisper tab's name can be secret.
	local tab = _G[frame:GetName() .. "Tab"]
	local name = tab and tab:GetText()
	if name == nil or issecretvalue(name) then name = "" end
	ShowCopy(name, table.concat(lines, "\n"))
end

-- The toolbar: our one button on each window, a gear, in place of Blizzard's button column. Its menu (W.ChatMenu)
-- lists every tab and the tools, so a full row of tabs still has a way to any of them, and the header is left to
-- take the window by. Restyled windows: at the tab strip's right end, shown only under the mouse once tab names
-- reach it. Default windows: boxed, beside the window, on the side opposite Blizzard's column.
-- Nothing is written onto Blizzard's frames; per-window state lives in tables here.

local Look = ns.Look
local BESIDE = { size = 22, gap = 2, icon = 14 }
-- In the strip they are a header's tools (UI.HeadTool), as every piece header's are: bare glyphs, set apart, closer
-- where the look's buttons are its own art (UI.HeadToolGap).
local IN_STRIP = { size = UI.HEAD_TOOL.size, gap = UI.HEAD_TOOL.gap, icon = UI.HEAD_TOOL.glyph }
-- (Asked every frame the toolbar is laid: kept until the theme changes.)
local stripGap
local function StripGap()
	if stripGap == nil then stripGap = UI.HeadToolGap() end
	return stripGap
end
Shy:On("SHY_THEME", function()
	stripGap = nil
	W.Wake()
end)
local TOOL_OFFSET = { RIGHT = 4, LEFT = -6 }     -- beside the window, from Blizzard's background
local STRIP_END = 3                              -- last button ends this far inside Blizzard's background
local ARROW = 18                                 -- Blizzard's overflow arrow: 16 wide plus 2 clear
-- Frame level over the tabs (MEDIUM strata): over the row's own, what takes their clicks, and the chat's grip,
-- which stands a step over those along the header's top. OVER_COVER: how far over what takes a header's clicks,
-- where that stands higher (a window alone: its cover stands on the game's own tab, at whatever level that has).
local OVER_TABS, OVER_COVER = 45, 16

local tools = setmetatable({}, { __mode = "k" })   -- chat frame -> its toolbar
local Gear, Shut, ShutAway                          -- what takes the tools' clicks (before W.Tick)
-- MOST: the lines one macro holds. fight: a fight is on, told by its events.
-- BANDED: how far over the toolbar what takes a tool's click stands, in its window's band (Order.lua): over the
-- handles on the window's sides, which stand in it too.
local SHUT = { MOST = 7, CLICK = "/click %sTab MiddleButton", over = setmetatable({}, { __mode = "k" }), lines = {},
	gear = setmetatable({}, { __mode = "k" }), fight = false, BANDED = 12 }
local BACK = { lead = 6, right = 2 }               -- the backing behind bare glyphs: its fade-in before them, past them

-- Whether the toolbar wears a backing over the tab names it covers: only while they are bare glyphs.
local function Backed()
	return not UI.KeyMake(Shy.Theme.Look()).own
end

-- The backing over crowded tab names, or none: the lead-in fading from clear into the strip's color.
local function Back(bar, on)
	on = on and Backed()
	bar.back:SetShown(on)
	bar.lead:SetShown(on)
	if not on then return end
	local c = Shy.Skin.colors.strip
	local a = c[4] or 1
	bar.lead:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], a))
end
-- (Another look: plates of its own or bare glyphs, and the strip's color.)
Shy:On("SHY_THEME", function()
	for _, bar in pairs(tools) do Back(bar, bar.crowded) end
end)

local function FriendsOnline()
	local _, battleNet = BNGetNumFriends()
	return (C_FriendList.GetNumOnlineFriends() + battleNet) .. " online"
end

-- The gear, and a close after it on a window out of the chat's row: the rest of the header is the window's to be
-- taken by. Copying, channels and friends are rows of the gear's menu (W.ChatMenu). The close button's click
-- is handled by a secure button placed over it (Shut, below). That secure button can't be shown in combat, so
-- in combat the X stays visible but disabled, and its tooltip explains why.
-- tool.when: the tooltip is only shown while this returns true.
local TOOLS = {
	{ icon = Shy.Skin.GLYPH.gear, click = function(frame, button) W.ChatMenu(button, frame) end },
	{ icon = UI.CLOSE_GLYPH, close = true, tip = "Close", note = "You can close this once the fight is over.",
		when = function() return SHUT.fight end },
}
local GEAR = 1   -- the one every window has

-- Glyph color at rest: dim in the strip, plain on a boxed button.
local function AtRest(bar)
	return bar.side == "STRIP" and UI.colors.dim or UI.colors.head
end

-- The core's header tool: boxed beside the window, bare in the tab strip (PlaceToolbar).
local function ToolButton(bar, tool, frame)
	local scripts = {
		OnClick = function(self)
			if not tool.click then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			tool.click(frame, self)
		end,
	}
	if tool.tip then
		scripts.OnEnter = function(self)
			if tool.when and not tool.when() then return end
			local note = type(tool.note) == "function" and tool.note() or tool.note
			UI.Tip(self, tool.tip, note, { side = bar.side == "RIGHT" and "RIGHT" or "LEFT" })
		end
		scripts.OnLeave = function(self) UI.TipHide(self) end
	end
	local b = UI.HeadTool(bar, tool.icon, { scripts = scripts })
	b.icon = b.glyph
	return b
end

local function Toolbar(frame)
	local bar = CreateFrame("Frame", nil, frame)
	bar.buttons = {}
	for i, tool in ipairs(TOOLS) do bar.buttons[i] = ToolButton(bar, tool, frame) end
	-- Shown behind bare glyphs when they cover tab names: under them, and a lead-in before them that a name fades
	-- into. A look whose buttons are plates of its own wears none (Backed): the plates cover what is under them.
	bar.back = bar:CreateTexture(nil, "BACKGROUND")
	bar.back:SetPoint("TOPLEFT", 0, 0)
	bar.back:SetPoint("BOTTOMRIGHT", BACK.right, 0)
	UI.Paint(bar.back, Shy.Skin.colors.strip)
	bar.back:Hide()
	bar.lead = bar:CreateTexture(nil, "BACKGROUND")
	bar.lead:SetColorTexture(1, 1, 1, 1)
	bar.lead:SetPoint("TOPRIGHT", bar, "TOPLEFT", 0, 0)
	bar.lead:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 0, 0)
	bar.lead:SetWidth(BACK.lead)
	bar.lead:Hide()
	-- IsMouseOver needs a shown frame: the zone is always shown. It keeps the toolbar's room, shown or
	-- not, so crowding is judged against the same edge every time.
	bar.zone = CreateFrame("Frame", nil, frame)
	bar.zone:SetAllPoints(bar)
	bar:SetAlpha(0)
	bar:Hide()
	return bar
end

-- A window's toolbar, made the first time the window is in sight: most of the game's windows never are.
local function Bar(frame)
	local bar = tools[frame]
	if not bar and frames[frame] then
		bar = Toolbar(frame)
		tools[frame] = bar
	end
	return bar
end
W.Tools = Bar

-- Where the docked tab row is seen to, as a screen x: the strip's end, short of the dock's overflow arrow, and short
-- of the gear while the toolbar is up on the window in sight (`bar.up`, W.Tick). The row scrolls its last tab to
-- there, not under them. With the toolbar away, the row has the header's whole length.
function W.RowEnd(frame)
	local bg = frame.Background
	local right = bg and bg:GetRight()
	if not right or issecretvalue(right) then return nil end
	local arrow = frame.isDocked and GeneralDockManager.overflowButton:IsShown()
	local bar = tools[frame.isDocked and GeneralDockManager.selected or frame]
	if bar and bar.up and bar.side == "STRIP" then
		return right - STRIP_END - (arrow and ARROW or 0) - (bar.long or IN_STRIP.size) - StripGap()
	end
	return arrow and right - STRIP_END - ARROW or right
end

-- The toolbar's layer on the strip, held: over the tabs and what takes their clicks, whatever its window does. It
-- stands that far into its window's band (Order.lua), and comes up with the window. A toolbar left under the row's
-- cover is seen and never clicked. Looked at each time the toolbar is (W.Tick): set only when it is not there.
local function Layer(frame, bar)
	local row = ns.Row
	local level = math.max(OVER_TABS, (row and row.Top and row.Top(frame) or 0) + OVER_COVER)
	if bar.level ~= level or not bar.banded then
		bar.level, bar.banded = level, true
		ns.Order.Keep(bar, frame, level, true)
	end
end

-- Whether a window has a close on its header: out of the chat's row, and none of the windows it stands with the
-- chat itself. Combat is not checked here: in combat the X is shown disabled (PlaceToolbar) and its secure
-- button is hidden (Shut). Leaves those windows in `company`.
local company = {}
local function Closes(frame)
	if frame.isDocked then return false end
	local Sh = ns.Shells
	if Sh and Sh.Company then
		Sh.Company(frame, company)
	else
		wipe(company)
		company[1] = frame
	end
	for _, other in ipairs(company) do
		if other == DEFAULT_CHAT_FRAME or other == GeneralDockManager.primary then return false end
	end
	return true
end

-- In the strip on restyled windows; else beside the window, opposite Blizzard's column.
local function PlaceToolbar(frame)
	local bar = tools[frame]
	local side = db.windowSkin and "STRIP" or (frame.buttonSide == "right" and "LEFT" or "RIGHT")
	local strip = side == "STRIP"
	local count = Closes(frame) and #bar.buttons or GEAR
	-- Leave room for Blizzard's overflow arrow at the docked strip's end.
	local arrow = strip and frame.isDocked and GeneralDockManager.overflowButton:IsShown() or false
	-- (On the strip it stands on the tab names' middle: down with them under a thick frame, Look.Drop.)
	local drop = strip and Look.Drop() or 0
	local lay = strip and IN_STRIP or BESIDE
	local gap = strip and StripGap() or lay.gap
	if strip then Layer(frame, bar) end
	bar.buttons[#bar.buttons]:Able(not SHUT.fight)
	if bar.side == side and bar.arrow == arrow and bar.count == count and bar.drop == drop and bar.gap == gap then return end
	bar.side, bar.arrow, bar.count, bar.drop, bar.gap = side, arrow, count, drop, gap
	local long = count * (lay.size + gap) - gap
	bar.long, bar.size = long, lay.size
	bar:ClearAllPoints()
	bar.zone:ClearAllPoints()
	if strip then
		local endX = -STRIP_END - (arrow and ARROW or 0)
		bar:SetSize(long, lay.size)
		bar:SetPoint("BOTTOMRIGHT", frame.Background, "TOPRIGHT", endX, Look.STRIP_FOOT - drop)
		bar.zone:SetSize(long, lay.size)
		bar.zone:SetPoint("BOTTOMRIGHT", frame.Background, "TOPRIGHT", endX, Look.STRIP_FOOT - drop)
	else
		bar:SetSize(lay.size, long)
		if side == "RIGHT" then
			bar:SetPoint("TOPLEFT", frame.Background, "TOPRIGHT", TOOL_OFFSET.RIGHT, 0)
		else
			bar:SetPoint("TOPRIGHT", frame.Background, "TOPLEFT", TOOL_OFFSET.LEFT, 0)
		end
		-- (Beside the window it is the window's again: on its layer, a step over it, and goes with it.)
		bar.level, bar.banded = nil, nil
		if ns.Order then ns.Order.Forget(bar) end
		bar:SetFixedFrameStrata(false)
		bar:SetFixedFrameLevel(false)
		bar:SetFrameStrata(frame:GetFrameStrata())
		bar:SetFrameLevel(frame:GetFrameLevel() + 5)
		bar.zone:SetAllPoints(bar)
	end
	for i, b in ipairs(bar.buttons) do
		local at = (i - 1) * (lay.size + gap)
		b:SetSize(lay.size, lay.size)
		b:ClearAllPoints()
		b:SetShown(i <= count)
		if strip then b:SetPoint("LEFT", at, 0) else b:SetPoint("TOP", 0, -at) end
		UI.GlyphFit(b.icon, lay.icon)
		b:SetRest(AtRest(bar))
		b:SetBare(strip)
	end
end

-- Do tab names reach the toolbar? Docked windows share a strip. A tab's edge can be secret.
-- A window's tab, found by name once (the tick asks for every docked window's, twenty times a second).
local tabs = setmetatable({}, { __mode = "k" })
local function TabOf(frame)
	local tab = tabs[frame]
	if not tab then
		tab = _G[frame:GetName() .. "Tab"]
		tabs[frame] = tab
	end
	return tab
end

-- How far right a window's tab name reaches (nil: not shown, or kept secret), and the furthest of the docked
-- windows', which share one strip: that one asked once a tick (W.Tick) and handed to each docked window, not
-- worked out again for every one of them.
local function TabRight(frame)
	local tab = TabOf(frame)
	-- (Out of the dock its tab is the whole header: its name ends where the words do.)
	if db.windowSkin and not frame.isDocked then return tab:IsShown() and Look.NameRight(frame) or nil end
	local right = tab:IsShown() and tab:GetRight()
	if right and not issecretvalue(right) then return right end
end
local function DockRight()
	-- With the chat's look on, the tabs are the row's own.
	local row = Look.RowRight and Look.RowRight()
	if row then return row end
	local most
	for other in pairs(frames) do
		if other.isDocked then
			local right = TabRight(other)
			if right and (not most or right > most) then most = right end
		end
	end
	-- Conversations docked after the game's tabs reach further.
	local docked = ns.Whispers and ns.Whispers.StripRight and ns.Whispers.StripRight()
	if docked and (not most or docked > most) then most = docked end
	return most or false
end

local function Crowded(frame, bar, dockRight)
	if bar.side ~= "STRIP" then return false end
	local left = bar.zone:GetLeft()
	if not left then return false end
	local right
	if frame.isDocked then right = dockRight or nil else right = TabRight(frame) end
	return right ~= nil and right > left
end

-- Mouse on the window, its tabs or the toolbar beside it?
local function NearWindow(frame)
	local left, right = 8, 20
	local side = tools[frame].side
	local reach = BESIDE.size + 6
	if side == "RIGHT" then right = right + reach elseif side == "LEFT" then left = left + reach end
	-- (The combat log by its panel: its own top is under its row of filters, a way below its header.)
	local on = frame == COMBATLOG and frame.Background or frame
	return on:IsMouseOver(side == "STRIP" and 32 or 28, -8, -left, right)
end

-- One window, or every window with no frame. History is saved at logout, so cleared lines stay gone.
function W.Clear(frame)
	if frame then frame:Clear() else Each(function(f) f:Clear() end) end
end

-- Per-frame setup and settings

local function OnWheel(frame, delta)
	lastScroll[frame] = GetTime()
	W.Wake()
	if IsShiftKeyDown() then
		if delta > 0 then frame:ScrollToTop() else frame:ScrollToBottom() end
	elseif IsControlKeyDown() then
		if delta > 0 then frame:PageUp() else frame:PageDown() end
	end
end

local function ApplyFrame(frame)
	WearChat(frame)
	frame:SetSpacing(db.spacing)
	frame:SetFading(db.fade)
	frame:SetTimeVisible(db.fadeTime)
	frame:SetMaxLines(db.maxLines)
	SetupEditBox(frame.editBox)
end

-- A message frame of another addon's (the away board's chat) wearing the chat's face and spacing at its
-- own size, and again whenever the settings change.
local dressed = setmetatable({}, { __mode = "k" })

function W.Dress(frame)
	dressed[frame] = true
	WearChat(frame)
	frame:SetSpacing(db.spacing)
	-- The lines it copies from the chat windows are shown in our words, as there.
	F.Watch(frame, "copy")
end

local function DressAll()
	for frame in pairs(dressed) do W.Dress(frame) end
end

-- Blizzard's button column and the social button are hidden, not faded: Blizzard animates the
-- column's alpha itself and a transparent column still takes clicks. W.Tick does the hiding.
local unwanted = setmetatable({}, { __mode = "k" })   -- the setting wants it hidden
local put = setmetatable({}, { __mode = "k" })        -- we hid it, so we show it again

-- Edit Mode clamps ChatFrame1 to the screen with room for the button column on both sides, shown
-- or not. With the column hidden, clamp at the art's real edge instead. Blizzard recomputes the
-- insets on layout and scale changes, hence the hook on UpdateClampOffsets.

local BLIZZARD_LEFT, BLIZZARD_RIGHT = 2, 15   -- Blizzard's background past the window's sides (right has the scroll bar)

-- The game holds a window to its clamp only as it is placed: its anchors set again, as they are, so a clamp just
-- changed takes hold now (where it would wait for the next move: the typing row's first lift).
-- By the engine's own calls where the frame is Edit Mode's (the first window): it stands as it stood, lifted for the
-- typing row or not, and nothing takes that for a place the game gave it.
local function Reclamp(frame)
	if frame:IsProtected() and InCombatLockdown() then return end
	local n = frame:GetNumPoints()
	if n == 0 then return end
	local points = {}
	for i = 1, n do points[i] = { frame:GetPoint(i) } end
	local clear, set = frame.ClearAllPointsBase or frame.ClearAllPoints, frame.SetPointBase or frame.SetPoint
	clear(frame)
	for _, p in ipairs(points) do set(frame, unpack(p)) end
end

local function FreeEdges(frame)
	if db.sidebar ~= "hide" then return end
	local _, _, top, bottom = frame:GetClampRectInsets()
	-- Look.lua's reach; nil with default windows. The restyled edit box opens inside the panel (the window
	-- lifts for it), so the panel's foot is the edge; Blizzard's hangs under the window and keeps its room.
	local reach = Shy.wings.chat
	local l, r, b
	if reach then
		l, r, b = -reach[1], reach[3], db.editSkin and -reach[4] or math.min(bottom, -reach[4])
	else
		l, r, b = -BLIZZARD_LEFT, BLIZZARD_RIGHT, bottom
	end
	local wasL, wasR, _, wasB = frame:GetClampRectInsets()
	frame:SetClampRectInsets(l, r, top, b)
	-- A new clamp only holds a window as it is placed next: placed again now, it stands on the corner at once rather
	-- than once the typing row first lifts it. (Only when the edges changed: the game asks for this as it lays out.)
	if wasL ~= l or wasR ~= r or wasB ~= b then
		local box = Shy.HUD.Adopted(frame)
		if box and not (frame:IsProtected() and InCombatLockdown()) then Shy.HUD.Settle(box) end
		Reclamp(frame)
	end
end

-- The game's alerts by the chat (a friend coming online, a voice chat's prompt) stand in ChatAlertFrame, which the
-- game hangs over the top of the first window's button column, once, as it loads. With the column hidden the window
-- stands right up to the screen's edge and the column's place is off it, the alerts with it. So while it is hidden
-- they stand over the window instead: along its panel's top (Blizzard's background with default windows), where the
-- game lays them from its left end, or from its right while the column is the right side's. The game's own anchors
-- are kept, and put back whenever the column is in use.
local ALERTS = { over = 6, bare = 24 }   -- above the panel's top edge; above Blizzard's background (clear of its tabs, as the game has them)
local alertsHome                         -- the game's anchors for the frame
local alertsOn                           -- the region they stand over now

local function StandAlerts()
	local alerts, frame = ChatAlertFrame, ChatFrame1
	if not alerts or not frame then return end
	local to, rise
	if db.sidebar == "hide" then
		to, rise = Shy.HUD.HousingOf(frame), ALERTS.over
		if not to then to, rise = frame.Background, ALERTS.bare end
	end
	if to == alertsOn then return end
	if alerts:IsProtected() and InCombatLockdown() then return end
	if not alertsHome then
		alertsHome = {}
		for i = 1, alerts:GetNumPoints() do alertsHome[i] = { alerts:GetPoint(i) } end
	end
	alertsOn = to
	alerts:ClearAllPoints()
	if to then
		alerts:SetPoint("BOTTOMLEFT", to, "TOPLEFT", 0, rise)
		alerts:SetPoint("BOTTOMRIGHT", to, "TOPRIGHT", 0, rise)
	else
		for _, p in ipairs(alertsHome) do alerts:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
	end
end

-- The game's notes by the chat (a friend online, the world about to refresh) are on the chat windows' own layer: one
-- that comes up where a window stands shows through it, the two as one. With the chat's look on they stand a layer
-- over the chat and all that is on its header. Each has the game's layer back with the look off.
local NOTES = {
	names = { "BNToastFrame", "TimeAlertFrame", "ShardTransferImminentFrame", "ShardTransferImminentMinimizeButton",
		"VoiceChatPromptActivateChannel", "VoiceChatChannelActivatedNotification" },
	were = {},   -- note -> the layer the game gave it
	up = nil,
}
local function LiftAlerts()
	local up = db.windowSkin and true or false
	if up == NOTES.up then return end
	NOTES.up = up
	for _, name in ipairs(NOTES.names) do
		local note = _G[name]
		if note and note.SetFrameStrata then
			if note:IsProtected() and InCombatLockdown() then
				NOTES.up = nil   -- (asked again once the fight is over)
			elseif up then
				NOTES.were[note] = NOTES.were[note] or note:GetFrameStrata()
				note:SetFrameStrata("HIGH")
			elseif NOTES.were[note] then
				note:SetFrameStrata(NOTES.were[note])
				NOTES.were[note] = nil
			end
		end
	end
end

-- The panel's reach told anew (Look.lua: our look on, off, or another make): each window's edges with it, now.
Shy:On("SHY_WINGS", function()
	for frame in pairs(frames) do
		if frame.UpdateClampOffsets then FreeEdges(frame) end
		-- (Placed again whatever its edges, from where the game has it now, as the typing row's lift does.)
		local box = Shy.HUD.Adopted(frame)
		if box and not (frame:IsProtected() and InCombatLockdown()) then Shy.HUD.Settle(box) end
		Reclamp(frame)
	end
	W.Wake()
end)
-- The game lays its chat windows out after login, past the hooks: once that has settled, each stands from there.
do
	local settle = CreateFrame("Frame")
	settle:RegisterEvent("PLAYER_ENTERING_WORLD")
	settle:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
	Shy.Entered(settle)
	settle:SetScript("OnEvent", function()
		C_Timer.After(W.SETTLE, function()
			for frame in pairs(frames) do
				local box = Shy.HUD.Adopted(frame)
				if box and not (frame:IsProtected() and InCombatLockdown()) then Shy.HUD.Settle(box) end
				Reclamp(frame)
			end
			W.Wake()
		end)
	end)
end

local function Setup(frame)
	if frames[frame] then return end
	frames[frame] = true
	local tab = _G[frame:GetName() .. "Tab"]
	if tab then tabs[tab] = frame end
	if frame.UpdateClampOffsets then
		hooksecurefunc(frame, "UpdateClampOffsets", FreeEdges)
		FreeEdges(frame)
	end
	hooksecurefunc(frame, "AddMessage", F.OnAddMessage)
	F.Watch(frame)
	hooksecurefunc(frame, "SetFont", WearChat)
	frame:HookScript("OnMouseWheel", OnWheel)
	-- Blizzard re-shows the column itself (leaving gamepad mode does).
	frame.buttonFrame:HookScript("OnShow", function(self)
		if unwanted[self] then
			put[self] = true
			self:Hide()
		end
	end)
	-- What the look reads of a window, as it changes: in sight or not, its size, how far it is scrolled, its tab's
	-- width (a new name) and whether the tab stands.
	frame:HookScript("OnShow", W.Wake)
	frame:HookScript("OnHide", W.Wake)
	frame:HookScript("OnSizeChanged", W.Wake)
	if frame.SetScrollOffset then hooksecurefunc(frame, "SetScrollOffset", W.Wake) end
	if tab then
		tab:HookScript("OnShow", W.Wake)
		tab:HookScript("OnHide", W.Wake)
		tab:HookScript("OnSizeChanged", W.Wake)
	end
	ApplyFrame(frame)
end

-- Every window followed; painted once, as you log in (T:Apply), and again for a window the game opens later.
function W.SetupEach()
	ChatFrameUtil.ForEachChatFrame(Setup)
	W.Wake()
end

function W.SetupAll()
	W.SetupEach()
	ns.Look.Apply()
end

-- The windows' own settings alone: face, spacing, fading, how much they keep.
function W.ApplyText()
	Each(ApplyFrame)
	DressAll()
end

function W.ApplyAll()
	W.ApplyText()
	-- Look first: the clamp insets depend on its reach. UpdateClampOffsets restores Blizzard's
	-- insets before the hook applies ours, so re-showing the column gets its room back.
	ns.Look.Apply()
	Each(function(frame)
		if frame.UpdateClampOffsets then frame:UpdateClampOffsets() end
	end)
	W.Wake()
end

-- Hover: the toolbar, Blizzard's button column and jumping back to the newest line

local lastOver = 0
local LINGER = UI.MOTION.linger   -- seconds the button columns stay after the mouse leaves the chat

-- The button columns, in a list kept while the windows are the same (asked twenty times a second).
local columns, columnsOf = {}, -1
local function ButtonFrames()
	local count = 0
	for _ in pairs(frames) do count = count + 1 end
	if count ~= columnsOf then
		columnsOf = count
		wipe(columns)
		for frame in pairs(frames) do columns[#columns + 1] = frame.buttonFrame end
		columns[#columns + 1] = QuickJoinToastButton
	end
	return columns
end

-- Close. The game closes someone's window by a middle click on its tab, and only the game may: a window closed
-- from addon code would leave what the game keeps of its whisper windows ours, and every whisper after it. So a
-- button of the game's kind stands over the X and makes that click for each of the people there, a macro's worth
-- at a click. The chat's own windows there are not closed: they go back to the chat's row (Shells.lua). It is laid
-- out of a fight only, and away before one locks it in place.
local function Person(frame)
	local kind = frame.isTemporary and frame.chatType
	if not kind or issecretvalue(kind) then return false end
	return kind == "WHISPER" or kind == "BN_WHISPER"
end

local function ShutPass(self, script, ...)
	local x = self.x
	local fn = x and x:GetScript(script)
	if fn then fn(x, ...) end
end

local function ShutButton(frame)
	local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
	b:SetFrameStrata("MEDIUM")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "macro")
	b:Hide()
	b.list, b.person = {}, {}
	b:SetScript("OnEnter", function(self) ShutPass(self, "OnEnter") end)
	b:SetScript("OnLeave", function(self) ShutPass(self, "OnLeave") end)
	b:HookScript("OnMouseDown", function(self, ...) ShutPass(self, "OnMouseDown", ...) end)
	b:HookScript("OnMouseUp", function(self, ...) ShutPass(self, "OnMouseUp", ...) end)
	-- After the game's own click, whichever way of the button it took: with the people gone, the rest go home.
	b:SetScript("PostClick", function(self)
		for _, other in ipairs(self.list) do
			if Person(other) and other.inUse and not other.isDocked then return end
		end
		local Sh = ns.Shells
		if not (Sh and Sh.Shut and Sh.Shut(self.list)) then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		wipe(self.list)
		W.Wake()
	end)
	SHUT.over[frame] = b
	return b
end

-- Every one of them away: a fight is about to lock them where they stand.
function ShutAway()
	SHUT.fight = true
	for _, b in pairs(SHUT.over) do
		if b.on then
			b.on = false
			b:Hide()
			if b.x then b.x:EnableMouse(true) end
		end
	end
end

-- The gear's click is taken by a plain button of ours on the screen itself, over the toolbar: whatever of the chat's
-- lies under the gear on the header (a tab's cover, the header's own), the click is the gear's. It rides the gear.
function Gear(frame, bar, visible)
	local b = SHUT.gear[frame]
	local up = bar.up and visible
	if not up then
		if b and b.on then
			b.on = false
			b:Hide()
		end
		return
	end
	if not b then
		b = CreateFrame("Button", nil, UIParent)
		b:SetFrameStrata("MEDIUM")
		b:RegisterForClicks("AnyUp")
		b:Hide()
		b.x = bar.buttons[GEAR]
		b:SetAllPoints(b.x)
		b:SetScript("OnEnter", function(self) ShutPass(self, "OnEnter") end)
		b:SetScript("OnLeave", function(self) ShutPass(self, "OnLeave") end)
		b:SetScript("OnMouseDown", function(self, ...) ShutPass(self, "OnMouseDown", ...) end)
		b:SetScript("OnMouseUp", function(self, ...) ShutPass(self, "OnMouseUp", ...) end)
		b:SetScript("OnClick", function(self, ...) ShutPass(self, "OnClick", ...) end)
		SHUT.gear[frame] = b
	end
	local level = (bar.level or OVER_TABS) + SHUT.BANDED
	if b.level ~= level then
		b.level = level
		ns.Order.Keep(b, frame, level)
	end
	if not b.on then
		b.on = true
		b:Show()
	end
end

-- The button over a window's X: laid where the X stands while it shows, for the windows that stand there now. (One
-- of the game's kind rides nothing of ours: what it hung from could not be moved in a fight.)
function Shut(frame, bar, visible)
	local b = SHUT.over[frame]
	local x = bar.buttons[#bar.buttons]
	local up = bar.up and visible and bar.count == #bar.buttons and not SHUT.fight and Closes(frame)
	local l, f
	if up then
		l, f = x:GetLeft(), x:GetBottom()
		up = l ~= nil and f ~= nil and not (issecretvalue(l) or issecretvalue(f))
	end
	if not up then
		if b and b.on and not InCombatLockdown() then
			b.on = false
			b:Hide()
			x:EnableMouse(true)
		end
		return
	end
	b = b or ShutButton(frame)
	b.x = x
	-- (In the game the glyph, on the chat window's own frame, takes the mouse over the cover whatever their levels:
	-- with the cover up it takes none. The cover hands it the hover.)
	x:EnableMouse(false)
	-- (The click it makes, told again only when the windows there are others.)
	local same = #b.list == #company
	for i, other in ipairs(company) do
		if b.list[i] ~= other or b.person[i] ~= Person(other) then same = false end
	end
	if not same then
		local lines, n = SHUT.lines, 0
		wipe(lines)
		wipe(b.list)
		for i, other in ipairs(company) do
			b.list[i], b.person[i] = other, Person(other)
			if b.person[i] and n < SHUT.MOST then
				n = n + 1
				lines[n] = SHUT.CLICK:format(other:GetName())
			end
		end
		b:SetAttribute("macrotext", table.concat(lines, "\n"))
	end
	-- (Its size is the toolbar's, kept as it was laid.)
	local own, ui = x:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local k, size = 1, bar.size or IN_STRIP.size
	if not (issecretvalue(own) or issecretvalue(ui)) and ui > 0 then k = own / ui end
	local level = (bar.level or OVER_TABS) + SHUT.BANDED
	l, f = l * k, f * k
	if b.l ~= l or b.f ~= f or b.size ~= size * k or b.level ~= level then
		b.l, b.f, b.size, b.level = l, f, size * k, level
		ns.Order.Keep(b, frame, level)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, f)
		b:SetSize(size * k, size * k)
	end
	if not b.on then
		b.on = true
		b:Show()
	end
end

-- For whoever asks: each window's toolbar, and what takes its X's and its gear's clicks.
function W.State() return tools, SHUT.over, SHUT.gear end

-- One look at every window. It leaves what W.Watch rests on: whether anything is still moving (a toolbar fading, a
-- menu holding its row up) and when the next thing comes due.
function W.Tick()
	local now = GetTime()
	local over = false
	local moving = false
	local due = now + W.BEAT
	local back = db.autoBottom
	local dockRight   -- how far the docked tabs reach: asked once, by the first docked window in a strip
	local rowEnd = false   -- a toolbar came up or went away over the docked row's end
	for frame in pairs(frames) do
		local visible = frame:IsVisible()
		local hovered = visible and frame:IsMouseOver()
		local bf = frame.buttonFrame
		if bf:IsShown() and bf:IsMouseOver() then hovered = true end
		over = over or hovered

		-- (The toolbar is the window's own: on a window out of sight, another tab's, it is neither seen nor
		-- pointed at, and is laid and faded when the window next shows.)
		if visible then
			local bar = Bar(frame)
			PlaceToolbar(frame)
			-- Crowded (tab names reach it): it stands on a patch of the strip, and the row is seen to short of it.
			if dockRight == nil and frame.isDocked and bar.side == "STRIP" then dockRight = DockRight() end
			local crowded = Crowded(frame, bar, dockRight)
			-- A menu opened from the row keeps the row: the menu closes with the button it hangs from.
			local menuOwner = UI.MenuOwner()
			local wanted
			if menuOwner and menuOwner:GetParent() == bar then
				wanted = true
				moving = true   -- (the menu closes with no word, and the mouse may not move)
			elseif db.toolbar == "hide" then
				wanted = false
			else
				wanted = db.toolbar == "show" or (visible and NearWindow(frame))
			end
			if bar.crowded ~= crowded then
				bar.crowded = crowded
				Back(bar, crowded)
			end
			-- Up or away over a row's end, or longer or shorter there: the row is seen to short of it only while it is up.
			if bar.up ~= wanted or bar.told ~= bar.long then
				bar.up, bar.told = wanted, bar.long
				if frame.isDocked then rowEnd = true else ns.Look.RowSeen(frame) end
			end
			-- Faded toward where it is wanted; told nothing once it is there.
			local target = wanted and 1 or 0
			local was = bar:GetAlpha()
			if was ~= target then
				local alpha = was + (target - was) * 0.35
				if math.abs(target - alpha) < 0.02 then alpha = target end
				bar:SetAlpha(alpha)
				bar:SetShown(alpha > 0)
				if alpha ~= target then moving = true end
			elseif bar:IsShown() ~= (target > 0) then
				bar:SetShown(target > 0)
			end
			Gear(frame, bar, true)
			Shut(frame, bar, true)
		elseif tools[frame] then
			tools[frame].up = false   -- (out of sight: it is up over nothing)
			Gear(frame, tools[frame], false)
			Shut(frame, tools[frame], false)
		end

		-- (Pointed at, it stays where it was scrolled: the mouse moves before that changes.)
		if back > 0 and not hovered and not frame:AtBottom() then
			local at = (lastScroll[frame] or 0) + back
			if now > at then
				frame:ScrollToBottom()
			elseif at < due then
				due = at
			end
		end
	end
	if QuickJoinToastButton:IsShown() and QuickJoinToastButton:IsMouseOver() then over = true end
	if over then lastOver = now end

	local show = db.sidebar == "show" or (db.sidebar == "hover" and now - lastOver < LINGER)
	-- The columns linger after the mouse has left: looked at again as that runs out.
	if show and not over and db.sidebar == "hover" and lastOver + LINGER < due then due = lastOver + LINGER end
	rest.moving, rest.over, rest.due = moving, over, due
	local changed = false
	for _, bf in ipairs(ButtonFrames()) do
		unwanted[bf] = not show or nil
		if show then
			if put[bf] then
				put[bf] = nil
				bf:Show()
				changed = true
			end
		elseif bf:IsShown() then
			put[bf] = true
			bf:Hide()
			changed = true
		end
	end
	-- OnShow/OnHide don't fire for columns of windows that aren't visible, so refit by hand.
	if changed then ns.Look.Refit() end
	if rowEnd then ns.Look.RowSeen() end
	StandAlerts()
	LiftAlerts()
end

-- A step: the windows looked at, or left alone while nothing can have changed. With the mouse still, nothing fading,
-- nothing stirred and nothing due, a window's hover and its toolbar are as the last look left them.
local look = Shy.Clocked("chat: the windows looked at", function() W.Tick() end)

function W.Watch()
	local x, y = GetCursorPosition()
	local now = GetTime()
	if rest.stirred == 0 and not rest.moving and x == rest.x and y == rest.y and now < rest.due then
		-- (Still on the chat: the columns' lingering counts from when the mouse leaves.)
		if rest.over then lastOver = now end
		return false
	end
	rest.x, rest.y = x, y
	if rest.stirred > 0 then rest.stirred = rest.stirred - 1 end
	look()
	return true
end

-- The looks, a step apart, while anything stirs or moves. Then nothing runs: the mouse moving wakes it (the family's
-- one look at the cursor), and so does what W.Wake hears, and the next time due (one timer).
local function Ring()
	watch.alarm = nil
	watch.driver:Wake()
end
local function Step()
	local now = GetTime()
	if now - watch.at < W.STEP then return true end
	watch.at = now
	W.Watch()
	if rest.stirred > 0 or rest.moving then return true end
	local due = rest.due
	if not watch.alarm or due < watch.alarm then
		watch.alarm = due
		C_Timer.After(math.max(0, due - now), Ring)
	end
	return false
end
function W.Watching()
	local frame = CreateFrame("Frame")
	watch.driver = Shy.Driver(frame, "chat: the windows watched", Step)
	Shy.Hover.OnCursor(function() watch.driver:Wake() end)
end

-- Links: copy URLs and lines, tooltips when hovering item-style links

local HOVER_TYPES = { item = true, spell = true, achievement = true, quest = true, enchant = true, currency = true, talent = true }
local hoverShown

local function OnLinkClick(_, link, _, _, frame)
	local kind, data = link:match("^addon:ShyChat:(%a+):(.*)$")
	if kind == "url" then
		ShowCopy("link", data)
	elseif kind == "line" and frame then
		local text = F.FindLine(frame, tonumber(data))
		if text then ShowCopy("line", UI.PlainText(text)) end
	end
end

local function OnLinkEnter(_, frame, link)
	if not db.hoverLinks or issecretvalue(link) then return end
	if HOVER_TYPES[link:match("^(%a+):")] then
		GameTooltip:SetOwner(frame, "ANCHOR_CURSOR")
		GameTooltip:SetHyperlink(link)
		GameTooltip:Show()
		hoverShown = true
	end
end

local function OnLinkLeave()
	if hoverShown then
		GameTooltip:Hide()
		hoverShown = nil
	end
end

-- The same for a message frame of ShyChat's own (a whisper window's).
function W.LinkEnter(frame, link) OnLinkEnter(nil, frame, link) end
W.LinkLeave = OnLinkLeave

-- History across reload and relog (per character; secret lines are never saved)
--
-- A window's kept lines are side by side lists, a line a place in each, with no table of its own:
--   { m = { words }, c = { color as 0xRRGGBB, or false }, t = { time or false }, e = { event or false }, a = { author or false } }
-- An older save, a table a line, is still read: its last lines only.

-- A line's color as one number; one that can't be read is kept as none (shown white, as the game does).
local function Packed(r, g, b)
	if issecretvalue(r) or issecretvalue(g) or issecretvalue(b) then return false end
	if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return false end
	local function Byte(v) return math.max(0, math.min(255, math.floor(v * 255 + 0.5))) end
	return Byte(r) * 65536 + Byte(g) * 256 + Byte(b)
end
local function Unpacked(c)
	if type(c) ~= "number" then return 1, 1, 1 end
	return math.floor(c / 65536) / 255, math.floor(c / 256) % 256 / 255, c % 256 / 255
end
local function Kept(v) if v == false then return nil end return v end
-- A fact of a line as saved: false for none, and never a secret.
local function Plain(v)
	if issecretvalue(v) or v == nil then return false end
	return v
end

-- A window's saved lines back in it, the newest `most` of them: each to `put(words, r, g, b, t, event, author)`,
-- newest first. A save of either shape; nothing is copied.
function W.EachKept(lines, most, put)
	if type(lines) ~= "table" then return end
	if type(lines.m) == "table" then
		local m, c, t, e, a = lines.m, lines.c or {}, lines.t or {}, lines.e or {}, lines.a or {}
		for i = #m, math.max(1, #m - most + 1), -1 do
			if type(m[i]) == "string" then
				local r, g, b = Unpacked(c[i])
				put(m[i], r, g, b, Kept(t[i]), Kept(e[i]), Kept(a[i]))
			end
		end
		return
	end
	for i = #lines, math.max(1, #lines - most + 1), -1 do
		local line = lines[i]
		if type(line) == "table" and type(line.m) == "string" then put(line.m, line.r, line.g, line.b, line.t, line.e, line.a) end
	end
end

-- A list cut to its last `most`, in place.
local function Last(list, most)
	local over = #list - most
	if over <= 0 then return end
	for i = 1, most do list[i] = list[i + over] end
	for i = #list, most + 1, -1 do list[i] = nil end
end

-- A window out of sight gets its saved lines back as it first shows (most of the game's windows never do). Until
-- then they wait here, cut to what is kept.
local waiting = setmetatable({}, { __mode = "k" })   -- chat frame -> its saved lines
local function PutBack(frame)
	local lines = waiting[frame]
	if not lines then return end
	waiting[frame] = nil
	-- Back-filling pushes each line above what's already there, so newest first.
	frame:BackFillMessage(UI.Wrap(UI.colors.dim, "- - -   earlier   - - -"), 1, 1, 1)
	W.EachKept(lines, math.min(db.historyLines, ns.HISTORY), function(...) F.BackFill(frame, ...) end)
end
local putBackOnShow = setmetatable({}, { __mode = "k" })
local function Wait(frame, lines)
	local most = math.min(db.historyLines, ns.HISTORY)
	if type(lines.m) == "table" then
		for _, key in ipairs({ "m", "c", "t", "e", "a" }) do
			if type(lines[key]) == "table" then Last(lines[key], most) end
		end
	else
		Last(lines, most)
	end
	waiting[frame] = lines
	if frame:IsShown() then return PutBack(frame) end
	if not putBackOnShow[frame] then
		putBackOnShow[frame] = true
		frame:HookScript("OnShow", PutBack)
	end
end

function W.SaveHistory()
	-- What never came back (its window not seen this session) is put back first, then saved with the rest.
	for frame in pairs(waiting) do PutBack(frame) end
	-- Conversations and their windows are kept by the whisper windows, whatever this setting says.
	-- So is the tab row's order, and which windows stand together out of the dock.
	local whispers, windows, row = ShyChatHistory.whispers, ShyChatHistory.whisperWindows, ShyChatHistory.tabRow
	local shells = ShyChatHistory.shells
	wipe(ShyChatHistory)
	ShyChatHistory.whispers, ShyChatHistory.whisperWindows, ShyChatHistory.tabRow = whispers, windows, row
	ShyChatHistory.shells = shells
	if not db.history then return end
	-- No chat window is named "typed", so the key can't clash.
	if #typed > 0 then ShyChatHistory.typed = typed end
	local most = math.min(db.historyLines, ns.HISTORY)
	Each(function(frame)
		local m, c, t, e, a = {}, {}, {}, {}, {}
		-- Only lines we know (not the "earlier" divider), and never a secret one: the newest `most` of them.
		local function Keeps(i)
			local _, line = F.Line(frame, i)
			if not line then return nil end
			local original = F.About(line)
			return not issecretvalue(original) and type(original) == "string"
		end
		local total, from, count = frame:GetNumMessages(), 1, 0
		for i = total, 1, -1 do
			if Keeps(i) then
				count = count + 1
				if count == most then from = i break end
			end
		end
		for i = from, total do
			if Keeps(i) then
				local entry, line = F.Line(frame, i)
				local original, at, event, author = F.About(line)
				local n = #m + 1
				m[n], c[n] = original, Packed(entry.r, entry.g, entry.b)
				t[n], e[n], a[n] = Plain(at), Plain(event), Plain(author)
			end
		end
		if #m > 0 then ShyChatHistory[frame:GetName()] = { m = m, c = c, t = t, e = e, a = a } end
	end)
end

function W.ForgetHistory()
	local row, shells = ShyChatHistory.tabRow, ShyChatHistory.shells   -- (where your tabs stand is no history)
	wipe(ShyChatHistory)
	ShyChatHistory.tabRow, ShyChatHistory.shells = row, shells
	wipe(waiting)
	wipe(typed)
	if ns.Whispers then ns.Whispers.Forget() end
	Each(function(frame)
		if frame.editBox then frame.editBox:ClearHistory() end
	end)
end

function W.RestoreHistory()
	if not db.history then return end
	local sent = ShyChatHistory.typed
	-- (Saved this session, the list is the one being kept: nothing to put back.)
	if type(sent) == "table" and sent ~= typed and type(sent[1]) == "string" then
		refilling = true
		for _, text in ipairs(sent) do
			typed[#typed + 1] = text
			Each(function(frame)
				if frame.editBox then frame.editBox:AddHistoryLine(text) end
			end)
		end
		refilling = false
	end
	for name, lines in pairs(ShyChatHistory) do
		local frame = _G[name]
		local any = type(lines) == "table" and (lines[1] ~= nil or type(lines.m) == "table" and lines.m[1] ~= nil)
		if name ~= "typed" and name ~= "whispers" and name ~= "whisperWindows" and frame and frames[frame] and any then
			-- The window holds them once they're back, and they are saved from it again: the saved copy is let go.
			-- A bigger old save gives its newest lines only.
			ShyChatHistory[name] = nil
			Wait(frame, lines)
		end
	end
end

-- Duplicate filter: same text from the same sender within N seconds (filters never see secret lines)

local recent = {}

local function SpamFilter(_, _, msg, author, ...)
	if not db.spam or Shy.IsMe(author) then return false end
	local lineID = select(9, ...)
	local key = author .. "\n" .. msg
	local seen = recent[key]
	local now = GetTime()
	if seen and seen.line ~= lineID and now - seen.time < db.spamWindow then
		return true
	end
	if not seen or seen.line ~= lineID then recent[key] = { time = now, line = lineID } end
	return false
end

local function PruneSpam()
	local now = GetTime()
	for key, seen in pairs(recent) do
		if now - seen.time > 300 then recent[key] = nil end
	end
end

-- A tab's right-click menu is the game's own, whole, with the chat's rows after its last (Menu.ModifyMenu, the
-- game's way for an addon to add to its menus: nothing of the game's is called or closed). Locking, undocking,
-- renaming, opening and closing windows change the dock, which only the game may touch (Look.lua): they are its
-- rows. The gear's menu is ours, with rows that press the game's for you (W.TheirRows).

local function SetTextSize(frame, height)
	local file, _, flags = frame:GetFont()
	frame:SetFont(file, height, flags)
	SetChatWindowSize(frame:GetID(), height)
end

-- The window's text sizes under a "Text size" row (a conversation's menu has them too: its words are its chat's).
function W.SizeRows(root, frame)
	local size = root:CreateButton("Text size")
	local _, current = frame:GetFont()
	current = current and math.floor(current + 0.5)
	-- (The size in use is the row's value.)
	if current then size:SetValue(tostring(current)) end
	for _, height in ipairs(CHAT_FONT_HEIGHTS) do
		size:CreateRadio(tostring(height), function() return height == current end, function() SetTextSize(frame, height) end)
	end
end

local SELECT_TAB = "/click %sTab LeftButton"

-- A window's name for a menu: a whisper tab's can be secret.
local function WindowName(tab)
	local name = tab and tab:GetText()
	if name == nil or issecretvalue(name) or name == "" then return "Chat window" end
	return name
end

local function Gold(text)
	local c = UI.colors.alert
	return ("|cff%02x%02x%02x%s|r"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
		math.floor(c[3] * 255 + 0.5), text)
end

-- The docked tabs in their order, under a section, each a secure row that clicks its tab (the game's own switch):
-- the way to any tab once the row is full. The open one says so; one with new lines says so in gold. True when
-- there were any.
local function TabRows(root)
	local dock = GeneralDockManager
	local list = type(dock) == "table" and (Look.RowFrames and Look.RowFrames() or dock.DOCKED_CHAT_FRAMES)
	if type(list) ~= "table" then return false end
	local Wh = ns.Whispers
	local docked = Wh and Wh.InChat and Wh.InChat() or 0
	if #list + docked < 2 then return false end
	local covering = Wh and Wh.Covering and Wh.Covering()
	root:CreateSection("Tabs")
	for _, other in ipairs(list) do
		local tab = _G[other:GetName() .. "Tab"]
		local row = root:CreateButton(WindowName(tab))
		row:SetSecure({ type = "macro", macrotext = SELECT_TAB:format(other:GetName()) })
		if other == dock.selected and not covering then
			row:SetDetail("open")
		elseif tab and (Look.Unread(other) or ChatFrameUtil.IsTabAlerting(tab)) then
			row:SetDetail(Gold("new"))
		end
	end
	if docked > 0 then Wh.MenuRows(root) end
	root:CreateDivider()
	return true
end

-- The rows every chat menu shares: this window's tools, then the game's own.
-- (A conversation docked over the window's text: copying and clearing are the conversation's, and its words wear the
-- window's size, so the window's size is set as ever.)
-- `ours`: a menu of ours. Copy chat is its main row, the text sizes follow, and Clear window comes last, marked, and
-- asks first: what it clears can't be brought back. In the game's own menu the rows are plain (its rows have none of
-- our builder's methods).
local function ToolRows(root, frame, ours)
	local Wh = ns.Whispers
	local over = Wh and Wh.Over and Wh.Over(frame)
	local copy = root:CreateButton("Copy chat", function() if over then Wh.CopyOpen() else W.CopyFrame(frame) end end)
	if ours then
		copy:SetPrimary()
		W.SizeRows(root, frame)
	end
	local clear = root:CreateButton("Clear window", function() if over then Wh.ClearOpen() else W.Clear(frame) end end)
	if ours then
		clear:SetDanger()
		clear:SetConfirm("Clear it?")
	end
end

-- What the game keeps on the menu of its own tab and nowhere else: a window's name, a new window, its background and
-- what it shows. Each works on "the window in hand", which only a right click on that tab says, and each run from
-- our code would leave our taint on the window (its name, what it hears). So a row of ours makes that right click
-- (the game's menu comes up, its window in hand) and at once presses the game's own row in it. Both are the game's,
-- in the one click, and the game's menu shuts as its row is picked: it is never seen. A row the game refuses to
-- have pressed leaves its menu up, so the way there is never lost.
-- Closing is the game's middle click on the tab, as the X makes it. A window the game makes itself can't be closed,
-- and one for a person has no name or page of its own. Not in a fight: nothing can be told what to press then.
local THEIRS = { made = {}, DEPTH = 4, PRESS = "/click %sTab RightButton\n/click ShyChatGameRow%s" }

-- The game's row of that name in a menu of its own that is up.
function THEIRS.Row(frame, text, depth)
	if frame:IsForbidden() then return nil end
	if frame.GetElementDescription and frame:IsObjectType("Button")
		and MenuUtil.GetElementText(frame:GetElementDescription()) == text then
		return frame
	end
	if depth < 1 then return nil end
	for i = 1, select("#", frame:GetChildren()) do
		local found = THEIRS.Row((select(i, frame:GetChildren())), text, depth - 1)
		if found then return found end
	end
	return nil
end

-- What presses it: told which row only as it is clicked, when the game's menu is up.
function THEIRS.Button(key, text)
	local b = THEIRS.made[key]
	if b then return b end
	b = CreateFrame("Button", "ShyChatGameRow" .. key, UIParent, "SecureActionButtonTemplate")
	b:Hide()
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "click")
	b:SetAttribute("useOnKeyDown", false)
	b:SetScript("PreClick", function(self)
		if InCombatLockdown() then return end
		local menu = Menu.GetManager():GetOpenMenu()
		self:SetAttribute("clickbutton", menu and THEIRS.Row(menu, text, THEIRS.DEPTH) or nil)
	end)
	b:SetScript("PostClick", function(self)
		if not InCombatLockdown() then self:SetAttribute("clickbutton", nil) end
	end)
	THEIRS.made[key] = b
	return b
end

THEIRS.FIGHT = "You can do this after the fight."

function THEIRS.Add(root, label, key, text, frame)
	local row = root:CreateButton(label)
	if InCombatLockdown() then
		row:SetEnabled(false)
		row:SetTooltip(THEIRS.FIGHT)
		return row
	end
	THEIRS.Button(key, text)
	row:SetSecure({ type = "macro", macrotext = THEIRS.PRESS:format(frame:GetName(), key) })
	return row
end

function W.TheirRows(root, frame)
	local own = frame == DEFAULT_CHAT_FRAME or IsBuiltinChatWindow(frame)
	if not frame.isTemporary then
		THEIRS.Add(root, "Messages and colors", "Shows", CHAT_CONFIGURATION, frame)
		THEIRS.Add(root, "Rename", "Name", RENAME_CHAT_WINDOW, frame)
	end
	-- (The game starts a new window from its first one's menu. With every window in use its row is greyed, and
	-- its menu stays up to say so.)
	THEIRS.Add(root, "New window", "New", NEW_CHAT_WINDOW, DEFAULT_CHAT_FRAME)
	THEIRS.Add(root, "Background", "Ground", BACKGROUND, frame)
	if not own then
		local close = root:CreateButton("Close window")
		if InCombatLockdown() then
			close:SetEnabled(false)
			close:SetTooltip(THEIRS.FIGHT)
		else
			close:SetSecure({ type = "macro", macrotext = SHUT.CLICK:format(frame:GetName()) })
		end
	end
end

-- The screen's lock, from a window it could hold. On one it holds: the screen unlocked. On one that came to stand
-- since: the screen locked again, so this one is held with the rest. Unlocked, the lock on the minimap is the way.
function W.LockRow(root, frame)
	local Sh = ns.Shells
	if not (Sh and Look.Locked()) then return end
	root:CreateDivider()
	if Sh.Held(frame) then
		root:CreateButton("Unlock the screen", function() Shy.HUD.SetLocked(false) end)
	else
		root:CreateButton("Lock this window too", function() Sh.Hold() end)
	end
end

-- `between(root)`: rows of a section of their own after the window's tools (the gear's tabs). It ends with its own
-- divider and returns true when it wrote any.
local function MenuRows(root, frame, between)
	ToolRows(root, frame, true)
	if not (between and between(root)) then root:CreateDivider() end
	-- (Settings is a tool in the menu's foot, as in every piece's menu.)
	root:CreateButton("Settings", function() ns.T:OpenOptions() end):SetTool("options")
	root:CreateButton("Channels", function() ToggleChannelFrame() end)
	root:CreateButton("Friends", function() ToggleFriendsFrame() end):SetDetail(FriendsOnline())
	root:CreateDivider()
	W.TheirRows(root, frame)
	W.LockRow(root, frame)
end

-- Where the tab stands in the row: a place along, either way. True when there was one to offer.
local function PlaceRows(root, frame)
	local Row = ns.Row
	if not (Row and Row.Place) then return false end
	local at, count = Row.Place(frame)
	if not at or count < 2 then return false end
	if at > 1 then root:CreateButton("Move left", function() Row.Nudge(frame, -1) end) end
	if at < count then root:CreateButton("Move right", function() Row.Nudge(frame, 1) end) end
	return true
end

-- A whisper's own window: that person's rows (Whispers.lua). True when there were any.
local function PersonRows(root, frame)
	local Wh = ns.Whispers
	return Wh ~= nil and Wh.PersonRows ~= nil and Wh.PersonRows(root, frame) == true
end

-- The chat's rows in the game's own menu for a tab: who it is for, where the tab stands, this window's tools, the
-- settings.
local function Extend(tab, root)
	local frame = tabs[tab]
	if not frame then return end
	root:CreateDivider()
	root:CreateTitle(ns.T.name)
	PersonRows(root, frame)
	PlaceRows(root, frame)
	ToolRows(root, frame)
	-- (The game's own menu: its rows have none of our builder's methods.)
	root:CreateButton("Settings", function() ns.T:OpenOptions() end)
	W.LockRow(root, frame)
end

-- A tab's menu of ours, for a press nothing could hand to the game (the row, in a fight): where it stands, this
-- window's tools, then the game's own. It hangs from the tab.
function W.TabMenu(tab, frame)
	UI.ContextMenu(tab, function(root)
		root:CreateTitle(WindowName(tab))
		if PersonRows(root, frame) then root:CreateDivider() end
		if PlaceRows(root, frame) then root:CreateDivider() end
		MenuRows(root, frame)
	end, { row = tab })
end

-- The gear's menu: headed by its window's name, its tools, every tab, then the rest of the window's rows. Open
-- already: it closes.
function W.ChatMenu(owner, frame)
	if UI.MenuOwner() == owner then
		UI.CloseMenu()
		return
	end
	UI.DropMenu(owner, function(root)
		root:CreateTitle(WindowName(_G[frame:GetName() .. "Tab"]))
		MenuRows(root, frame, TabRows)
	end)
end

function W.Init(settings)
	db = settings
	W.SetupEach()
	hooksecurefunc("FCF_OpenTemporaryWindow", W.SetupAll)
	hooksecurefunc("FCF_OpenNewWindow", W.SetupAll)
	Menu.ModifyMenu("MENU_FCF_TAB", Extend)

	EventRegistry:RegisterCallback("SetItemRef", OnLinkClick, W)
	EventRegistry:RegisterCallback("ChatFrame.OnHyperlinkEnter", OnLinkEnter, W)
	EventRegistry:RegisterCallback("ChatFrame.OnHyperlinkLeave", OnLinkLeave, W)
	-- Name completion flips the arrow-key mode while open; put it back on focus.
	EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusGained", function(_, editBox)
		editBox:SetAltArrowKeyMode(not db.arrowKeys)
	end, W)

	for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL" }) do
		ChatFrameUtil.AddMessageEventFilter(event, SpamFilter)
	end

	-- What the look reads that the game changes with no word to a window: the docked tabs laid out again, a
	-- window renamed, its buttons crossing to the other side, the social button coming up. (The tab row says
	-- when it moves: Row.lua.)
	-- (The dock is asked every frame while the game's own scroll settles: only a pass that laid its tabs counts.)
	local laid = ns.Look.DockPass()
	hooksecurefunc("FCFDock_UpdateTabs", function(_, force)
		local now = ns.Look.DockPass()
		if not force and now == laid then return end
		laid = now
		W.Wake()
	end)
	hooksecurefunc("FCF_SetWindowName", W.Wake)
	hooksecurefunc("FCF_SetButtonSide", W.Wake)
	QuickJoinToastButton:HookScript("OnShow", W.Wake)
	local after = CreateFrame("Frame")
	after:RegisterEvent("PLAYER_REGEN_ENABLED")   -- what a fight kept from being placed
	after:RegisterEvent("PLAYER_REGEN_DISABLED")  -- what a fight would lock in place: away before it does
	after:SetScript("OnEvent", Shy.Clocked("chat: a fight begun or over", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then ShutAway() else SHUT.fight = false end
		W.Wake()
	end))
	SHUT.fight = InCombatLockdown() and true or false

	W.Watching()
	C_Timer.NewTicker(60, Shy.Clocked("chat: old repeats forgotten", PruneSpam))
end
