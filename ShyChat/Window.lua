-- Chat window behavior: font, spacing, fade, toolbar, Blizzard's button column, sent-line history,
-- mouse wheel, copy, links, saved history, duplicate filter. Look.lua has the art.

local ADDON, ns = ...
local UI = Shy.UI
local F = ns.Format
local W = {}
ns.Window = W
W.SETTLE = 1   -- seconds after login or an Edit Mode layout change before the game's chat layout is done

local db
local frames = {}          -- chat frames ShyChat has set up
local lastScroll = {}

local function Each(fn) for frame in pairs(frames) do fn(frame) end end

-- W.Tick runs only when something may have changed. That's a mouse move, a fading toolbar, W.Wake or a due time.
-- It also runs once per W.BEAT for changes with no event. W.Watch decides.
W.STEP = 0.05   -- seconds between ticks while something changes
W.SEEK = 1 / 15 -- seconds between ticks while only the mouse moves
W.BEAT = 1      -- seconds between ticks run anyway
local rest = { stirred = 3, moving = false, over = false, due = 0, x = nil, y = nil }
local watch = { driver = nil, alarm = nil }

-- Something the look reads changed. Tick for the next few steps, since the game lays out a step late.
function W.Wake()
	rest.stirred = 3
	if watch.driver then watch.driver:Wake() end
end
-- Scroll changes only need a single check.
function watch.scroll()
	if rest.stirred < 1 then rest.stirred = 1 end
	if watch.driver then watch.driver:Wake() end
end

local OUTLINES = { OUTLINE = "OUTLINE", THICKOUTLINE = "OUTLINE, THICK" }

local function Font()
	for _, f in ipairs(ns.FONTS) do
		if f.value == db.font then return f end
	end
	return ns.FONTS[1]
end

-- The default face is a font family per size, covering every alphabet. The others are one file over ChatFontNormal.
-- SetFontObject also sets alignment, color and shadow, so keep the region's.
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

-- The client's per-box history (Alt+Up) is lost on reload; this list is saved and restored.
local TYPED_MAX = 32   -- matches an edit box's history size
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

-- On this client the arrow keys reach the chat box but its history doesn't step on them, so stepping is done here.
-- A line put in with SetText is tainted, so the box's Enter refuses a protected command (/target and the rest).
-- Those lines go to a secure button that Enter clicks, with the box emptied first.
local RECALL = "ShyChatRecall"
local recall, armedBox, armedText, handing, combatWatch
local placed = {}   -- edit box -> secure line we put there, until it is sent or replaced
local passing       -- edit box passing keys through to the bindings, for the Enter that runs the line

-- A box left passing keys on fires every hotkey while you type. Key passing can't change in combat. So this runs
-- again when combat ends and whenever the box takes focus.
local function StopPassing()
	if not passing or InCombatLockdown() then return end
	passing:SetPropagateKeyboardInput(false)
	passing = nil
end

-- Returns the line if it's a protected command, else nil.
local function SecureLine(text)
	if issecretvalue(text) or type(text) ~= "string" then return nil end
	local command = text:match("^(/[^%s]+)")
	if command and IsSecureCmd(command) then return text end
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
	-- The binding click ran the command. Close the box as a sent line does, leaving its channel to the game.
	recall:SetScript("PostClick", function(self)
		local box = armedBox
		local text = armedText or self:GetAttribute("macrotext")
		if box then placed[box] = nil end
		Unbind()
		if box then
			RememberTyped(box, text)
			box:SetText("")
			box:Hide()
		end
	end)
	combatWatch = CreateFrame("Frame")
	combatWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
	combatWatch:SetScript("OnEvent", function()
		StopPassing()
		local box = armedBox
		local text = box and not issecretvalue(box:GetText()) and box:GetText()
		if box and box:HasFocus() and SecureLine(text) then
			Arm(box, text)
		else
			Unbind()
		end
	end)
	return recall
end

-- True when Enter will click the button. In combat the binding can't change. The line is still remembered so Enter
-- won't hand it to the box, and the binding drops once combat ends.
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
	if not SecureLine(text) then
		placed[editBox] = nil
		Unbind()
		return
	end
	if text ~= armedText then Arm(editBox, text) end
	-- Keep the binding until this key has clicked it. Focusing the box again mustn't grab Enter.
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
	if SecureLine(text) then
		Arm(editBox, text)
	else
		placed[editBox] = nil
		Unbind()
	end
	editBox:SetText(text)
	editBox:SetCursorPosition(#text)
end

local hookedBoxes = {}

local function HookCommands(editBox)
	editBox:HookScript("OnKeyDown", function(self, key)
		if key == "ENTER" or key == "NUMPADENTER" then OnEnterKey(self) end
	end)
	editBox:HookScript("OnTextChanged", function(self, userInput)
		-- A chat box runs what you type in it. Only a line we put there goes to the button.
		if not userInput or self ~= armedBox then return end
		local text = self:GetText()
		if issecretvalue(text) or text == armedText then return end
		if SecureLine(text) then
			Arm(self, text)
		else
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
		-- SecureLine first: it's nil for a secret text, which can't be compared.
		if placed[self] and SecureLine(text) and text == placed[self] then Arm(self, text) end
	end)
	editBox:HookScript("OnHide", function(self)
		browsing[self] = nil
		if handing then return end
		placed[self] = nil
		if self == armedBox then Unbind() end
	end)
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

-- Retitle on SHY_THEME only while the copy box still shows our title. Another addon may have used it since.
local copyNote, copyTitle

local function CopyTitle()
	return Shy.Brand.Name("Chat") .. "  |cff888888" .. copyNote .. "|r"
end

local function ShowCopy(note, text)
	copyNote = note
	copyTitle = CopyTitle()
	UI.ShowCopyBox(copyTitle, text)
end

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
		local entry, line = F.Line(frame, i)
		local message = entry and entry.message
		if line then
			local original, _, _, _, text = F.About(line)
			if not issecretvalue(original) then message = text or original end
		end
		lines[#lines + 1] = (issecretvalue(message) or message == nil) and "(protected message)" or UI.PlainText(message)
	end
	-- A whisper tab's name can be secret.
	local tab = _G[frame:GetName() .. "Tab"]
	local name = tab and tab:GetText()
	if issecretvalue(name) or name == nil then name = "" end
	ShowCopy(name, table.concat(lines, "\n"))
end

-- The toolbar: one gear per window in place of Blizzard's button column. Its menu (W.ChatMenu) reaches every tab.
-- It sits at the strip's right end on restyled windows, else boxed opposite Blizzard's column.

local Look = ns.Look
local BESIDE = { size = 22, gap = 2, icon = 14 }
local IN_STRIP = { size = UI.HEAD_TOOL.size, gap = UI.HEAD_TOOL.gap, icon = UI.HEAD_TOOL.glyph }
-- Read every time the toolbar is laid out, so cached until the theme changes.
local stripGap
local function StripGap()
	if stripGap == nil then stripGap = UI.HeadToolGap() end
	return stripGap
end
Shy:On("SHY_THEME", function()
	local gap = UI.HeadToolGap()
	if gap ~= stripGap then
		stripGap = gap
		W.Wake()
	end
end)
local TOOL_OFFSET = { RIGHT = 4, LEFT = -6 }     -- beside the window, from Blizzard's background
local STRIP_END = 3                              -- last button ends this far inside Blizzard's background
local ARROW = 18                                 -- Blizzard's overflow arrow: 16 wide plus 2 clear
-- Frame levels in MEDIUM strata. OVER_TABS clears the row, its click covers and the chat's grip on the header top.
-- OVER_COVER is the margin over a header's click cover where that sits higher, as on a lone window's tab.
local OVER_TABS, OVER_COVER = 45, 16

local tools = setmetatable({}, { __mode = "k" })
local Gear, Shut, ShutAway                          -- click catchers over the tools, defined before W.Tick
-- MOST is how many lines one macro holds. `fight` is set by the combat events.
-- BANDED is how far over the toolbar the click catchers sit in the window's band (Order.lua), above the side handles.
local SHUT = { MOST = 7, CLICK = "/click %sTab MiddleButton", over = setmetatable({}, { __mode = "k" }), lines = {},
	gear = setmetatable({}, { __mode = "k" }), fight = false, BANDED = 12 }
local BACK = { lead = 6, right = 2 }               -- backing behind bare glyphs: fade-in width before, overhang past

local function Backed()
	return not UI.KeyMake(Shy.Theme.Look()).own
end

local function Back(bar, on)
	on = on and Backed()
	bar.back:SetShown(on)
	bar.lead:SetShown(on)
	if not on then return end
	local c = Shy.Skin.colors.strip
	local a = c[4] or 1
	Shy.Gradient(bar.lead, "HORIZONTAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], a)
end
Shy:On("SHY_THEME", function()
	for _, bar in pairs(tools) do Back(bar, bar.crowded) end
end)

local function FriendsOnline()
	local _, battleNet = BNGetNumFriends()
	return (C_FriendList.GetNumOnlineFriends() + battleNet) .. " online"
end

-- The gear, plus a close on a window out of the chat's row. The X's click goes to a secure button over it (Shut).
-- That can't show in combat, so the X shows disabled. `when`: the tooltip shows only while this returns true.
local TOOLS = {
	{ icon = Shy.Skin.GLYPH.gear, click = function(frame, button) W.ChatMenu(button, frame) end },
	{ icon = UI.CLOSE_GLYPH, close = true, tip = "Close", note = "You can close this once the fight is over.",
		when = function() return SHUT.fight end },
}
local GEAR = 1   -- the one every window has

local function AtRest(bar)
	return bar.side == "STRIP" and UI.colors.dim or UI.colors.head
end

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
	-- Backing behind bare glyphs over tab names, with a lead-in a name fades into.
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
	-- IsMouseOver needs a shown frame, so the zone always shows. It keeps the toolbar's room shown or not, so crowding
	-- is judged against the same edge.
	bar.zone = CreateFrame("Frame", nil, frame)
	bar.zone:SetAllPoints(bar)
	bar:SetAlpha(0)
	bar:Hide()
	return bar
end

-- Made the first time the window is in sight. Most of the game's windows never are.
local function Bar(frame)
	local bar = tools[frame]
	if not bar and frames[frame] then
		bar = Toolbar(frame)
		tools[frame] = bar
	end
	return bar
end
W.Tools = Bar

-- Where the docked tab row ends, as a screen x. That's the strip's end, short of the overflow arrow, and short of the
-- gear while the toolbar is up (`bar.up`). The row scrolls its last tab to there.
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

-- Keeps the strip toolbar over the tabs and their click covers, in its window's band (Order.lua). Left under the row's
-- cover it shows but never gets clicks. Checked each tick, set only on change.
local function Layer(frame, bar)
	local row = ns.Row
	local level = math.max(OVER_TABS, (row and row.Top and row.Top(frame) or 0) + OVER_COVER)
	if bar.level ~= level or not bar.banded then
		bar.level, bar.banded = level, true
		ns.Order.Keep(bar, frame, level, true)
	end
end

-- Whether a window gets a close on its header. It must be out of the chat's row with no window in its shell being the
-- chat. Combat isn't checked here (PlaceToolbar, Shut). Fills `company` with those windows.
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
		-- Closing docks every window but a whisper's, and in gamepad mode only the game docks (Row.lua).
		if not other.isTemporary and Shy.UI.PadOn() then return false end
	end
	return true
end

local function PlaceToolbar(frame)
	local bar = tools[frame]
	local side = db.windowSkin and "STRIP" or (frame.buttonSide == "right" and "LEFT" or "RIGHT")
	local strip = side == "STRIP"
	local count = Closes(frame) and #bar.buttons or GEAR
	local arrow = strip and frame.isDocked and GeneralDockManager.overflowButton:IsShown() or false
	-- On the strip it sits on the tab names' middle, lower under a thick frame (Look.Drop).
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
		-- Beside the window it takes the window's strata and level again.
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

-- Tabs found by name once. The tick asks for every docked window's tab twenty times a second.
local tabs = setmetatable({}, { __mode = "k" })
local function TabOf(frame)
	local tab = tabs[frame]
	if not tab then
		tab = _G[frame:GetName() .. "Tab"]
		tabs[frame] = tab
	end
	return tab
end

-- How far right a window's tab name reaches, or nil if hidden or secret. DockRight is the furthest of the docked
-- windows, which share one strip. It's read once a tick for all of them.
local function TabRight(frame)
	local tab = TabOf(frame)
	-- Out of the dock its tab is the whole header, so its name ends where the text does.
	if db.windowSkin and not frame.isDocked then return tab:IsShown() and Look.NameRight(frame) or nil end
	if not tab:IsShown() then return nil end
	local right = tab:GetRight()
	if not issecretvalue(right) then return right end
end
local function DockRight()
	local row = Look.RowRight and Look.RowRight()
	if row then return row end
	local most
	for other in pairs(frames) do
		if other.isDocked then
			local right = TabRight(other)
			if right and (not most or right > most) then most = right end
		end
	end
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

local function NearWindow(frame)
	local left, right = 8, 20
	local side = tools[frame].side
	local reach = BESIDE.size + 6
	if side == "RIGHT" then right = right + reach elseif side == "LEFT" then left = left + reach end
	-- The combat log is measured by its panel, because its top is under its filter row, well below its header.
	local on = frame == COMBATLOG and frame.Background or frame
	return on:IsMouseOver(side == "STRIP" and 32 or 28, -8, -left, right)
end

-- One window, or every window with no frame. History is saved at logout, so cleared lines stay gone.
function W.Clear(frame)
	if frame then frame:Clear() else Each(function(f) f:Clear() end) end
end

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

-- Gives another addon's message frame, like the away screen's chat, the chat's font and spacing. Its text size stays.
local dressed = setmetatable({}, { __mode = "k" })

function W.Dress(frame)
	dressed[frame] = true
	WearChat(frame)
	frame:SetSpacing(db.spacing)
	F.Watch(frame, "copy")
end

local function DressAll()
	for frame in pairs(dressed) do W.Dress(frame) end
end

-- Blizzard's button column and the social button are hidden, not faded. Blizzard animates the column's alpha, and a
-- transparent column still takes clicks. W.Tick hides them.
local unwanted = setmetatable({}, { __mode = "k" })   -- the setting wants it hidden
local put = setmetatable({}, { __mode = "k" })        -- we hid it, so we show it again

-- Edit Mode clamps ChatFrame1 to the screen with room for the button column on both sides, shown or not, and for the edit
-- box below. With the column hidden, the sides are clamped at the art's real edge instead. The bottom is clamped at the
-- panel's foot either way, or a layout's chat at the bottom of the screen is pushed up into what is above it. Blizzard
-- recomputes the insets on layout and scale changes, hence the hook on UpdateClampOffsets.

local BLIZZARD_LEFT, BLIZZARD_RIGHT = 2, 15   -- Blizzard's background past the window's sides (right has the scroll bar)

-- The game holds a window to its clamp only when it's placed. Setting its anchors again, unchanged, applies a new
-- clamp now instead of at the next move. Edit Mode's frame (the first window) uses the base calls. That way nothing
-- reads it as a new place from the game.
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
	-- A chat at the bottom of a layout from before Shy.Console.NewPlaces stays where the game's clamp had it.
	if db.sidebar ~= "hide" and Shy.Console.NewPlaces() == false then return end
	local wasL, wasR, top, wasB = frame:GetClampRectInsets()
	-- Look.lua's reach, nil with default windows. The restyled edit box opens inside the panel, so the panel's foot is
	-- the edge. Blizzard's is under the window and keeps its room.
	local reach = Shy.wings.chat
	local l, r, b = wasL, wasR, wasB
	if reach then b = db.editSkin and -reach[4] or math.min(wasB, -reach[4]) end
	if db.sidebar == "hide" then
		if reach then l, r = -reach[1], reach[3] else l, r = -BLIZZARD_LEFT, BLIZZARD_RIGHT end
	end
	frame:SetClampRectInsets(l, r, top, b)
	-- A new clamp only applies when the window is next placed, so place it again now. Only when the edges changed,
	-- since the game calls this during layout.
	if wasL ~= l or wasR ~= r or wasB ~= b then
		local box = Shy.HUD.Adopted(frame)
		if box and not (frame:IsProtected() and InCombatLockdown()) then Shy.HUD.Settle(box) end
		Reclamp(frame)
	end
end

-- The game's chat alerts (a friend online, a voice prompt) are in ChatAlertFrame. The game anchors it once, at load,
-- above the first window's button column. With the column hidden that spot can be off screen, so the alerts go along the
-- panel's top (Blizzard's background with default windows). The game's anchors are restored when the column is back.
local ALERTS = { over = 6, bare = 24 }   -- over the panel's top; over Blizzard's background, clear of its tabs
local alertsHome                         -- the game's anchors for the frame
local alertsOn                           -- the region they sit over now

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

-- The game's notes by the chat (a friend online, a shard refresh) share the chat's strata, so a window can draw over
-- them. With the chat's look on they're raised to HIGH. With it off they get the game's strata back.
local NOTES = {
	names = { "BNToastFrame", "TimeAlertFrame", "ShardTransferImminentFrame", "ShardTransferImminentMinimizeButton",
		"VoiceChatPromptActivateChannel", "VoiceChatChannelActivatedNotification" },
	were = {},   -- note -> the strata the game gave it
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
				NOTES.up = nil   -- so the next tick tries again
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

-- The panel's reach changed (Look.lua). Each window's edges follow now.
Shy:On("SHY_WINGS", function()
	for frame in pairs(frames) do
		if frame.UpdateClampOffsets then FreeEdges(frame) end
		local box = Shy.HUD.Adopted(frame)
		if box and not (frame:IsProtected() and InCombatLockdown()) then Shy.HUD.Settle(box) end
		Reclamp(frame)
	end
	W.Wake()
end)
-- The game lays out its chat windows after login without calling the hooked functions, so place them again after that.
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
	frame:HookScript("OnShow", W.Wake)
	frame:HookScript("OnHide", W.Wake)
	frame:HookScript("OnSizeChanged", W.Wake)
	if frame.SetScrollOffset then hooksecurefunc(frame, "SetScrollOffset", watch.scroll) end
	if tab then
		tab:HookScript("OnShow", W.Wake)
		tab:HookScript("OnHide", W.Wake)
		tab:HookScript("OnSizeChanged", W.Wake)
	end
	ApplyFrame(frame)
end

-- Hooks every window. Runs at login (T:Apply) and for a window the game opens later.
function W.SetupEach()
	ChatFrameUtil.ForEachChatFrame(Setup)
	W.Wake()
end

function W.SetupAll()
	W.SetupEach()
	ns.Look.Apply()
end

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

local lastOver = 0
local LINGER = UI.MOTION.linger   -- seconds the button columns stay after the mouse leaves the chat

-- Button columns, rebuilt only when the window count changes. Asked twenty times a second.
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

-- The game closes a whisper window on a middle click on its tab. Closing one from addon code would taint the game's
-- whisper data, and so every whisper after. So a secure button over the X makes that click for each whisper window
-- there, up to SHUT.MOST per click. The other windows dock back into the chat (Shells.lua).
-- It's only placed out of combat, and hidden before combat locks it.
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
	-- Runs after the game's click, down or up. Once the whisper windows are closed, the rest dock back into the chat.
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

-- A plain button over the gear that takes its clicks, because the click cover of a tab or the header can be above the
-- gear. It follows the gear.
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

-- Places the secure button over a window's X, for the windows in its shell now. It's anchored to UIParent, because a
-- frame it was anchored to couldn't move in combat.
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
	-- The game gives the X the mouse before the button over it, whatever their levels. So the X's mouse is off while
	-- the button is up, and the button passes the hover on.
	x:EnableMouse(false)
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

-- For tests: by chat window, the toolbars, the buttons over the X and those over the gear.
function W.State() return tools, SHUT.over, SHUT.gear end

-- One tick over every window. It saves what W.Watch needs in `rest`: whether anything still moves (a fading toolbar, an
-- open menu) and when the next tick is due.
function W.Tick()
	local now = GetTime()
	local over = false
	local moving = false
	local due = now + W.BEAT
	local back = db.autoBottom
	local dockRight   -- how far docked tabs reach, read at the first docked window
	local rowEnd = false   -- a toolbar came up or went away over the docked row's end
	for frame in pairs(frames) do
		local visible = frame:IsVisible()
		local hovered = visible and frame:IsMouseOver()
		local bf = frame.buttonFrame
		if bf:IsShown() and bf:IsMouseOver() then hovered = true end
		over = over or hovered

		-- A toolbar out of sight is skipped, then laid out and faded when its window shows.
		if visible then
			local bar = Bar(frame)
			PlaceToolbar(frame)
			-- Crowded means tab names reach it. It then sits on a patch of the strip and the row stops short of it.
			if dockRight == nil and frame.isDocked and bar.side == "STRIP" then dockRight = DockRight() end
			local crowded = Crowded(frame, bar, dockRight)
			-- A menu opened from the toolbar keeps the toolbar up. If its button hid, the menu would close.
			local menuOwner = UI.MenuOwner()
			local wanted
			if menuOwner and menuOwner:GetParent() == bar then
				wanted = true
				moving = true   -- the menu closes with no event, and the mouse may not move
			elseif db.toolbar == "hide" then
				wanted = false
			else
				wanted = db.toolbar == "show" or (visible and NearWindow(frame))
			end
			if bar.crowded ~= crowded then
				bar.crowded = crowded
				Back(bar, crowded)
			end
			if bar.up ~= wanted or bar.told ~= bar.long then
				bar.up, bar.told = wanted, bar.long
				if frame.isDocked then rowEnd = true else ns.Look.RowSeen(frame) end
			end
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
			tools[frame].up = false   -- out of sight, it covers nothing
			Gear(frame, tools[frame], false)
			Shut(frame, tools[frame], false)
		end

		-- While hovered it keeps its scroll. Leaving takes a mouse move, which ticks again.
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
	-- The columns linger after the mouse leaves. Tick again when that runs out.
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

local look = Shy.Clocked("chat: the windows looked at", function() W.Tick() end)

function W.Watch()
	local x, y = GetCursorPosition()
	local now = GetTime()
	if rest.stirred == 0 and not rest.moving and x == rest.x and y == rest.y and now < rest.due then
		-- Still on the chat, so the columns' linger counts from when the mouse leaves.
		if rest.over then lastOver = now end
		return false
	end
	rest.x, rest.y = x, y
	if rest.stirred > 0 then rest.stirred = rest.stirred - 1 end
	look()
	return true
end

-- Ticks a step apart while anything stirs or moves. Then it sleeps until the mouse moves over/off chat
-- (Shy.Hover.OnCursor), W.Wake, or the next due time (one timer).
local function Ring()
	local alarm = watch.alarm
	if not alarm or GetTime() + 0.005 < alarm then return end
	watch.alarm = nil
	watch.driver:Wake()
end
local function Step()
	local now = GetTime()
	W.Watch()
	local busy = rest.stirred > 0 or rest.moving
	watch.driver:Pace(busy and W.STEP or W.SEEK)
	if busy then return true end
	local due = rest.due
	if not watch.alarm or due < watch.alarm then
		watch.alarm = due
		C_Timer.After(math.max(0, due - now), Ring)
	end
	return false
end
function watch.wake()
	watch.driver:Wake()
end
function watch.active()
	if watch.driver:Awake() then return false end
	if rest.over or rest.moving then return true end
	if QuickJoinToastButton:IsShown() and QuickJoinToastButton:IsMouseOver() then return true end
	for frame in pairs(frames) do
		if frame:IsVisible() then
			if frame:IsMouseOver() then return true end
			local bf = frame.buttonFrame
			if bf and bf:IsShown() and bf:IsMouseOver() then return true end
			local bar = tools[frame]
			if bar and db.toolbar == "hover" and (bar.up or NearWindow(frame)) then return true end
		end
	end
	return false
end
function W.Watching()
	local frame = CreateFrame("Frame")
	watch.driver = Shy.Driver(frame, "chat: the windows watched", Step, nil, W.STEP)
	Shy.Hover.OnCursor(watch.wake, watch.active)
end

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

function W.LinkEnter(frame, link) OnLinkEnter(nil, frame, link) end
W.LinkLeave = OnLinkLeave

-- Saved history, per character. Secret lines are never saved. A window's lines are parallel lists, one place a line:
--   { m = { text }, c = { 0xRRGGBB or false }, t = { time or false }, e = { event or false }, a = { author or false } }
-- An older save with a table per line is still read, newest lines only.

-- A line's color as one number. One that can't be read is saved as none, shown white as the game does.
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
local function Plain(v)
	if issecretvalue(v) or v == nil then return false end
	return v
end

-- Feeds a window's newest `most` saved lines to `put(words, r, g, b, t, event, author)`, newest first. Reads either
-- save format without copying.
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

local function Last(list, most)
	local over = #list - most
	if over <= 0 then return end
	for i = 1, most do list[i] = list[i + over] end
	for i = #list, most + 1, -1 do list[i] = nil end
end

-- A window out of sight gets its saved lines back when it first shows. Most of the game's windows never do. Until then
-- they wait here, cut to size.
local waiting = setmetatable({}, { __mode = "k" })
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

-- What Row.lua, Shells.lua and Piece.lua save in ShyChatHistory: how the tabs and windows are arranged.
local ARRANGED = { "tabRow", "shells", "held", "second", "lastSecond", "tells", "tellsHome", "stands" }
-- Empties ShyChatHistory except for ARRANGED and the keys given.
local function WipeLines(...)
	local kept = {}
	for _, key in ipairs(ARRANGED) do kept[key] = ShyChatHistory[key] end
	for i = 1, select("#", ...) do
		local key = select(i, ...)
		kept[key] = ShyChatHistory[key]
	end
	wipe(ShyChatHistory)
	for key, value in pairs(kept) do ShyChatHistory[key] = value end
end

function W.SaveHistory()
	-- Lines never put back (window not seen this session) go back first, then save with the rest.
	for frame in pairs(waiting) do PutBack(frame) end
	-- Whispers and whisper windows are kept whatever this setting says.
	WipeLines("whispers", "whisperWindows")
	if not db.history then return end
	-- No chat window is named "typed", so the key can't clash.
	if #typed > 0 then ShyChatHistory.typed = typed end
	local most = math.min(db.historyLines, ns.HISTORY)
	Each(function(frame)
		local m, c, t, e, a = {}, {}, {}, {}, {}
		-- Only our lines (not the "earlier" divider), never a secret one. The newest `most` of them.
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
	WipeLines()
	-- The places of whisper windows are saved under people's names, in both of these.
	ShyChatHistory.tells = nil
	for id in pairs(type(ShyChatHistory.stands) == "table" and ShyChatHistory.stands or {}) do
		if type(id) == "string" then ShyChatHistory.stands[id] = nil end
	end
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
	-- Saved this session already, so it's the live list. Nothing to put back.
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
			-- Once back, the window holds them and saves them again, so the saved copy is dropped.
			ShyChatHistory[name] = nil
			Wait(frame, lines)
		end
	end
end

-- Drops the same text from the same sender within db.spamWindow seconds. Filters never see secret lines.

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

-- A tab's right-click menu and the gear's menu are built with UI.Menu, with the same rows and gamepad navigation.
-- Renaming, opening and closing windows change the dock, which only the game may touch, so those rows press the game's
-- rows (W.TheirRows). Never add a row to the game's tab menu: it taints the game's gamepad data, and the game then
-- blocks its gamepad bars (SetPreferredGamepadInteractTarget).

local function SetTextSize(frame, height)
	local file, _, flags = frame:GetFont()
	frame:SetFont(file, height, flags)
	SetChatWindowSize(frame:GetID(), height)
end

-- Text sizes under a "Text size" row. A whisper's menu has them too, since its text is its chat's.
function W.SizeRows(root, frame)
	local size = root:CreateButton("Text size")
	local _, current = frame:GetFont()
	current = current and math.floor(current + 0.5)
	if current then size:SetValue(tostring(current)) end
	for _, height in ipairs(CHAT_FONT_HEIGHTS) do
		size:CreateRadio(tostring(height), function() return height == current end, function() SetTextSize(frame, height) end)
	end
end

local SELECT_TAB = "/click %sTab LeftButton"

-- A window's name for a menu: a whisper tab's can be secret.
local function WindowName(tab)
	local name = tab and tab:GetText()
	if issecretvalue(name) or name == nil or name == "" then return "Chat window" end
	return name
end

-- Lists every tab of this window's row (the dock's or a shell's), so you can reach any tab when the row is full. Each is
-- a secure row that clicks the game's tab and then scrolls it into view. UI.TabsMenu marks the open one, those with new
-- lines and those out of sight. With only whisper windows the title is "Conversations", with each person in their class
-- color. Returns false with fewer than two tabs.
local function TabRows(root, frame)
	local Row, Wh, dock = ns.Row, ns.Whispers, GeneralDockManager
	local row = Row and Row.Rowed and Row.Rowed(frame)
	local list
	if row then
		list = row.Frames()
	elseif type(dock) == "table" then
		list = Look.RowFrames and Look.RowFrames() or dock.DOCKED_CHAT_FRAMES
	end
	if type(list) ~= "table" or #list < 2 then return false end
	local open = row and row.Window() or dock.selected
	local group = Shy.addons.Group
	local tabs, people = {}, true
	for _, other in ipairs(list) do
		local tab = _G[other:GetName() .. "Tab"]
		local color, waiting, standing
		if other.isTemporary then
			if Wh and Wh.Marks and Row.Id then color, waiting = Wh.Marks(Row.Id(other)) end
			-- Someone ShyGroup invited gets their status under their name.
			local who = other.chatTarget
			if group and group.Standing and other.chatType == "WHISPER" and not issecretvalue(who) then standing = group:Standing(who) end
		else
			people = false
		end
		local news = waiting and waiting > 0 and waiting or nil
		if not news and tab and (Look.Unread(other) or ChatFrameUtil.IsTabAlerting(tab)) then news = true end
		local seen   -- false when scrolled out of the row's view, else nil
		if row and row.InView and row.InView(other) == false then seen = false end
		tabs[#tabs + 1] = { text = WindowName(tab), open = other == open, news = news, color = color, sub = standing,
			seen = seen,
			secure = { type = "macro", macrotext = SELECT_TAB:format(other:GetName()) },
			after = function()
				if row then
					row.Clicked(other, "LeftButton")
					row.Picked()
				end
			end }
	end
	UI.TabsMenu(root, tabs, { title = people and "Conversations" or "Tabs" })
	root:CreateDivider()
	return true
end

local function ToolRows(root, frame)
	local copy = root:CreateButton("Copy chat", function() W.CopyFrame(frame) end)
	copy:SetPrimary()
	W.SizeRows(root, frame)
	local clear = root:CreateButton("Clear window", function() W.Clear(frame) end)
	clear:SetDanger()
	clear:SetConfirm("Clear it?")
end

-- Rename, new window, background and message settings are only in the game's tab menu, and calling them from our code
-- would taint the window. So our row right-clicks the tab and presses the game's row in the menu that opens, all in one
-- click, and that menu closes before you see it. If the game doesn't allow the press, its menu stays open for you.
-- Close window is a middle click on the tab. Built-in windows can't close, and whisper windows have no name or settings
-- page. Not in combat, because secure attributes can't change then.
-- DEPTH: how deep in the menu's frames to look for the row.
local THEIRS = { made = {}, DEPTH = 4, PRESS = "/click %sTab RightButton\n/click ShyChatGameRow%s" }

-- Finds the menu row that shows `text`, or nil.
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

-- The secure button that presses the game's row. It looks for the row when clicked, once the game's menu is open.
function THEIRS.Button(key, text)
	local b = THEIRS.made[key]
	if b then return b end
	b = CreateFrame("Button", "ShyChatGameRow" .. key, UIParent, "SecureActionButtonTemplate")
	b:Hide()
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "click")
	b:SetAttribute("useOnKeyDown", false)
	b:SetScript("PreClick", function(self, _, down)
		if InCombatLockdown() then return end
		-- Whether a macro's /click is a down or an up click depends on the game's cast-on-key-down setting, which
		-- gamepad mode turns on. This makes the button act on either.
		self:SetAttribute("useOnKeyDown", down and true or false)
		local menu = Menu.GetManager():GetOpenMenu()
		local row = menu and THEIRS.Row(menu, text, THEIRS.DEPTH) or nil
		self:SetAttribute("clickbutton", row)
		if UI.PadOn() then
			local kept = row ~= nil and (row:HasAccessConstraints() or row:HasAnyForbiddenAspects(Enum.ForbiddenAspect.ScriptedInput))
			UI.PadNote(("chat's %s row: down %s, menu %s, row %s, kept from a press %s"):format(key, tostring(down),
				tostring(menu ~= nil), tostring(row ~= nil), tostring(kept)))
		end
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
	-- The game starts new windows from the first window's menu. With every window in use that row is grey, so the game's
	-- menu stays open and shows it.
	THEIRS.Add(root, "New window", "New", NEW_CHAT_WINDOW, DEFAULT_CHAT_FRAME)
	THEIRS.Add(root, "Background", "Ground", BACKGROUND, frame)
	-- The game can make a window ignore clicks, so its links don't work. The game's menu undoes that, but it leaves the
	-- row out in gamepad mode.
	if frame.isUninteractable and not UI.PadOn() then
		THEIRS.Add(root, "Make links clickable", "Interact", MAKE_INTERACTABLE, frame)
	end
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

-- The screen lock row, only while the screen is locked. On a held window it unlocks the screen. On a window that isn't
-- held yet, it locks the screen again, which holds this one too.
function W.LockRow(root, frame)
	local Sh = ns.Shells
	if not (Sh and Look.Locked()) then return end
	root:CreateDivider()
	if Sh.Held(frame) then
		root:CreateButton("Unlock the screen", function() Shy.Settings.Change("Core", "locked", false) end)
	else
		root:CreateButton("Lock this window too", function() Sh.Hold() end)
	end
end

local function MenuRows(root, frame)
	ToolRows(root, frame)
	root:CreateDivider()
	if ns.Talk then
		ns.Talk.Rows(root, frame.editBox)
		ns.Talk.EmoteRows(root)
		root:CreateDivider()
	end
	root:CreateButton("Settings", function() ns.T:OpenOptions() end):SetTool("options")
	-- In gamepad mode our code can't open the game's windows. The Channels row presses the game's button. There's no
	-- Friends row, because the game has a key for that.
	if not UI.PadOn() then
		root:CreateButton("Channels", function() ToggleChannelFrame() end)
		root:CreateButton("Friends", function() ToggleFriendsFrame() end):SetDetail(FriendsOnline())
	elseif ns.Pad then
		local channels = root:CreateButton("Channels")
		if InCombatLockdown() then
			channels:SetEnabled(false)
			channels:SetTooltip(THEIRS.FIGHT)
		else
			channels:SetSecure({ type = "macro", macrotext = ns.Pad.CHANNELS })
		end
	end
	root:CreateDivider()
	W.TheirRows(root, frame)
	W.LockRow(root, frame)
end

local function PlaceRows(root, frame)
	local Row = ns.Row
	if not (Row and Row.Place) then return false end
	local at, count = Row.Place(frame)
	if not at or count < 2 then return false end
	if at > 1 then root:CreateButton("Move left", function() Row.Nudge(frame, -1) end) end
	if at < count then root:CreateButton("Move right", function() Row.Nudge(frame, 1) end) end
	return true
end

local function PersonRows(root, frame)
	local Wh = ns.Whispers
	return Wh ~= nil and Wh.PersonRows ~= nil and Wh.PersonRows(root, frame) == true
end

-- The right-click menu on any chat tab: placement, this window's tools, then the game's rows (W.TheirRows). It opens at
-- `at` (the row's tab), else at the game's `tab`. `padBack` is the chat window it came from on a gamepad (Pad.lua).
function W.TabMenu(tab, frame, at, opts)
	at = at or tab
	UI.ContextMenu(at, function(root)
		root:CreateTitle(WindowName(tab))
		if PersonRows(root, frame) then root:CreateDivider() end
		if PlaceRows(root, frame) then root:CreateDivider() end
		MenuRows(root, frame)
	end, { row = at, padBack = opts and opts.padBack or nil })
end

function W.ChatMenu(owner, frame)
	if UI.MenuOwner() == owner then
		UI.CloseMenu()
		return
	end
	-- The row's tabs come first, because this is how you find the ones that don't fit in the row.
	UI.DropMenu(owner, function(root)
		root:CreateTitle(WindowName(_G[frame:GetName() .. "Tab"]))
		TabRows(root, frame)
		MenuRows(root, frame)
	end)
end

function W.Init(settings)
	db = settings
	W.SetupEach()
	hooksecurefunc("FCF_OpenTemporaryWindow", W.SetupAll)
	hooksecurefunc("FCF_OpenNewWindow", W.SetupAll)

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

	-- The game changes some things with no event: tabs laid out again, a rename, buttons switching sides, the social
	-- button showing. Row.lua reports when its row moves. FCFDock_UpdateTabs runs every frame while the dock's scroll
	-- settles, so only a call that laid out the tabs counts.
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
	after:RegisterEvent("PLAYER_REGEN_ENABLED")   -- place what combat held back
	after:RegisterEvent("PLAYER_REGEN_DISABLED")  -- hide what combat would lock in place
	after:SetScript("OnEvent", Shy.Clocked("chat: a fight begun or over", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then ShutAway() else SHUT.fight = false end
		W.Wake()
	end))
	SHUT.fight = InCombatLockdown() and true or false

	W.Watching()
	C_Timer.NewTicker(60, Shy.Clocked("chat: old repeats forgotten", PruneSpam))
end
