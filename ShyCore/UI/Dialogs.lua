-- Part of Shy.UI: the copy box, the spinner, the copy and write fields, the confirmation card (UI.Confirm), the game's
-- popups, Esc for cards (UI.Esc) and groups of settings (UI.Group).
-- UI.lua lists all the parts. They share private functions through ns.ui.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, abs, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.abs, math.floor, math.max, math.min
local MENU = P.MENU

-- Copy box: a movable window of lines to select and copy with Ctrl+C.
--
-- An edit box draws its selection in the wrong place on Chinese, Korean and Cyrillic text. So each line is a font
-- string with a highlight texture, and Ctrl+C copies from a hidden edit box that always holds the selected lines.

-- Removes colors and icons from chat text. Links keep their label.
function UI.PlainText(text)
	text = text:gsub("|H.-|h(.-)|h", "%1")
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
	return text
end

local COPY_BOX = {
	w = 640,
	h = 420,
	padX = 6,
	padY = 2,  -- padding around each row's text
}

local CopyBox = {}

function CopyBox:Row(i)
	local row = self.rows[i]
	if row then return row end
	local content = self.scroll.content
	row = CreateFrame("Button", nil, content)
	row.lit = row:CreateTexture(nil, "BACKGROUND")
	row.lit:SetAllPoints()
	Theme.Paint(row.lit, C.fill, 0.4)
	local hover = row:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Theme.Paint(hover, C.hot, UI.HOVER.row)
	row.text = UI.Words(row, ChatFontNormal, C.text)
	row.text:SetPoint("TOPLEFT", COPY_BOX.padX, -COPY_BOX.padY)
	row.text:SetWidth(content:GetWidth() - 2 * COPY_BOX.padX)
	row.text:SetNonSpaceWrap(true)
	row:SetScript("OnMouseDown", function() self:Press(i) end)
	self.rows[i] = row
	return row
end

function CopyBox:Fill(text)
	local content = self.scroll.content
	self.lines, self.tops = {}, {}
	for line in (text .. "\n"):gmatch("(.-)\n") do self.lines[#self.lines + 1] = line end
	local top = 0
	for i, line in ipairs(self.lines) do
		local row = self:Row(i)
		row.text:SetText(line)
		local height = max(row.text:GetStringHeight(), 12) + 2 * COPY_BOX.padY
		row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top)
		row:SetSize(content:GetWidth(), height)
		row:Show()
		self.tops[i] = top
		top = top + height
	end
	for i = #self.lines + 1, #self.rows do self.rows[i]:Hide() end
	content:SetHeight(max(1, top))
end

function CopyBox:Status(copied)
	local total, picked = #self.lines, abs(self.last - self.anchor) + 1
	local what = picked == total and (total == 1 and "This line" or ("All " .. total .. " lines"))
		or (picked == 1 and "1 line" or (picked .. " lines"))
	Theme.Ink(self.status, copied and C.good or C.dim)
	self.status:SetText(copied and ("Copied: " .. what:lower() .. ".") or (what .. " selected."))
end

-- from and to in either order.
function CopyBox:Select(from, to)
	self.anchor, self.last = from, to
	local first, final = min(from, to), max(from, to)
	for i = 1, #self.lines do self.rows[i].lit:SetShown(i >= first and i <= final) end
	self.edit:SetText(table.concat(self.lines, "\n", first, final))
	self.edit:SetFocus()
	self.edit:HighlightText()
	self:Status()
end

-- Shift extends the current selection.
function CopyBox:Press(i)
	self:Select(IsShiftKeyDown() and self.anchor or i, i)
	self.dragging = true
end

-- Returns the row at this distance below the top of the first one.
function CopyBox:RowAt(offset)
	local low, high = 1, #self.lines
	while low < high do
		local mid = floor((low + high + 1) / 2)
		if self.tops[mid] <= offset then low = mid else high = mid - 1 end
	end
	return low
end

-- Extends the selection to the row under the mouse, and scrolls when dragged past the top or bottom.
function CopyBox:Drag(elapsed)
	if not IsMouseButtonDown("LeftButton") then
		self.dragging = nil
		return
	end
	local scroll = self.scroll
	local _, y = GetCursorPosition()
	y = y / scroll:GetEffectiveScale()
	local top, bottom = scroll:GetTop(), scroll:GetBottom()
	if y > top or y < bottom then
		local step = (y > top and top - y or bottom - y) * elapsed * 12
		scroll:SetVerticalScroll(max(0, min(scroll:Range(), scroll:At() + step)))
		scroll:Update()
	end
	local row = self:RowAt(scroll:At() + top - max(bottom, min(top, y)))
	if row ~= self.last then self:Select(self.anchor, row) end
end

-- UI.Spinner(parent, size) -> frame: a loading spinner that turns while it's shown. size: 24 if nil.
-- It uses the game's animations, so it needs no OnUpdate.
local SPIN = {
	art = Shy.MEDIA .. "Spinner",
	seconds = 0.9,  -- per turn
	track = 0.18,  -- alpha of the ring behind it
}
function UI.Spinner(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size or 24, size or 24)
	local track = f:CreateTexture(nil, "ARTWORK")
	track:SetAllPoints()
	UI.Mipped(track, SPIN.art .. "Track")
	UI.Tint(track, Theme.skin.on, SPIN.track)
	local turning = {}
	for i, part in ipairs({ { "Arc", Theme.skin.on, 1 }, { "Head", Theme.light, 0.9 } }) do
		local t = f:CreateTexture(nil, "ARTWORK", nil, i)
		t:SetAllPoints()
		UI.Mipped(t, SPIN.art .. part[1])
		UI.Tint(t, part[2], part[3])
		local group = t:CreateAnimationGroup()
		local turn = group:CreateAnimation("Rotation")
		turn:SetDegrees(-360)
		turn:SetDuration(SPIN.seconds)
		group:SetLooping("REPEAT")
		turning[i] = group
	end
	-- Started together so the bright tip stays on the arc's end.
	local function Turn()
		for _, group in ipairs(turning) do group:Play() end
	end
	f:SetScript("OnShow", Turn)
	f:SetScript("OnHide", function()
		for _, group in ipairs(turning) do group:Stop() end
	end)
	if f:IsVisible() then Turn() end
	return f
end

local function CreateCopyBox()
	local f = Mixin(CreateFrame("Frame", nil, UIParent), CopyBox)
	f:SetSize(COPY_BOX.w, COPY_BOX.h)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	local head = UI.Head(f, { size = "window", title = "", close = function() f:Hide() end })
	-- The body is inset from the look's frame art, and BodyFit makes the window bigger to match.
	local body = UI.Body(f)
	UI.BodyFit(f, COPY_BOX.w, COPY_BOX.h)
	f.rows = {}
	f.title = head.title
	local hint = UI.Text(head, "Click or drag to select  \194\183  Ctrl+A for all  \194\183  Ctrl+C to copy", UI.TYPE.body, false, C.dim)
	hint:SetPoint("RIGHT", head.close, "LEFT", -10, 0)
	f.status = UI.Text(body, "", UI.TYPE.body, false, C.dim)
	f.status:SetPoint("BOTTOMLEFT", 14, 10)

	local top = head:GetHeight() + 10
	f.scroll = UI.ScrollArea(body, COPY_BOX.w - 28, COPY_BOX.h - top - 32)
	f.scroll:SetPoint("TOPLEFT", 14, -top)

	-- The hidden edit box Ctrl+C copies from. It has keyboard focus, so it handles Ctrl+A and Esc too.
	local holder = CreateFrame("ScrollFrame", nil, f)
	holder:SetSize(1, 1)
	holder:SetPoint("BOTTOMRIGHT")
	holder:SetAlpha(0)
	local edit = CreateFrame("EditBox", nil, holder)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetFontObject(ChatFontNormal)
	edit:SetWidth(COPY_BOX.w)
	holder:SetScrollChild(edit)
	edit:SetScript("OnEscapePressed", function() f:Hide() end)
	edit:SetScript("OnKeyDown", function(_, key)
		if not (IsControlKeyDown() or IsMetaKeyDown()) then return end
		if key == "A" then
			f:Select(1, #f.lines)
		elseif key == "C" then
			f:Status(true)
		end
	end)
	-- Undoes typing.
	edit:SetScript("OnTextChanged", function(_, typed)
		if typed then f:Select(f.anchor, f.last) end
	end)
	f.edit = edit

	f:SetScript("OnUpdate", function(self, elapsed)
		if self.dragging then self:Drag(elapsed) end
	end)
	f:SetScript("OnHide", function(self) self.dragging = nil end)
	return f
end

-- Opens the copy box with all of `text` selected.
function UI.ShowCopyBox(title, text)
	local f = UI.copyBox
	if not f then
		f = CreateCopyBox()
		UI.copyBox = f
	end
	f.title:SetText(title)
	f:Show()
	f:Fill(text)
	f:Select(1, #f.lines)
	-- Scrolls to the end a frame later. The range isn't known until the rows are laid out.
	C_Timer.After(0, function()
		f.scroll:SetVerticalScroll(f.scroll:GetVerticalScrollRange())
		f.scroll:Update()
	end)
end

-- Copy field: a small box with its text selected, ready for Ctrl+C. Addons can't write to the clipboard themselves.
-- It closes after a copy, on Escape, on a click elsewhere, when it loses the keyboard, or when its owner is hidden.
--   UI.CopyField(owner, text, opts) -> the field   placed over `owner`, a frame or region, from its top left
--       opts.width   minimum width (it's never narrower than the owner or COPY.least)
--       opts.cursor  place it at the cursor instead, for a link in chat
--   UI.CopyFieldOf() -> the open field (.owner, .text), or nil
--   UI.CopyFieldClose()
do
	local COPY = { hint = "Ctrl+C to copy", done = "Copied", least = 170, row = 22, pad = 7, gap = 10, stay = 0.7, size = UI.TYPE.body }
	local field

	local function Close()
		if not (field and field.owner) then return end
		field.owner, field.text = nil, nil
		field:Hide()
	end
	UI.CopyFieldClose = Close

	function UI.CopyFieldOf()
		return field and field.owner and field or nil
	end

	local function Make()
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:SetClampedToScreen(true)
		f:EnableMouse(true)
		-- Solid, because the skin's fill lets the owner show through.
		f.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.back:SetAllPoints()
		Theme.Paint(f.back, C.panel, 1)
		UI.Skin(f, C.bg, C.hot)
		f.hint = UI.Text(f, COPY.hint, UI.TYPE.small, false, C.dim)
		f.measure = f:CreateFontString(nil, "BACKGROUND")
		f.measure:SetFontObject(UI.TextFont(COPY.size))
		f.measure:SetJustifyH("LEFT")
		f.measure:SetAlpha(0)
		local edit = CreateFrame("EditBox", nil, f)
		edit:SetMultiLine(true)
		edit:SetAutoFocus(false)
		edit:SetFontObject(UI.TextFont(COPY.size))
		edit:SetJustifyH("LEFT")
		Theme.Ink(edit, C.head)
		edit:SetScript("OnEscapePressed", Close)
		edit:SetScript("OnEditFocusLost", Close)
		edit:SetScript("OnKeyDown", function(_, key)
			if key ~= "C" or not (IsControlKeyDown() or IsMetaKeyDown()) then return end
			f.hint:SetText(COPY.done)
			Theme.Ink(f.hint, C.good)
			local text = f.text
			C_Timer.After(COPY.stay, function()
				if f.text == text then Close() end
			end)
		end)
		-- Undoes typing.
		edit:SetScript("OnTextChanged", function(self, typed)
			if not typed or not f.text then return end
			self:SetText(f.text)
			self:HighlightText()
		end)
		f.edit = edit
		f:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnEvent", function(self)
			if not self:IsMouseOver() then Close() end
		end)
		f:SetScript("OnUpdate", function(self)
			if self.owner and not self.owner:IsVisible() then Close() end
		end)
		f:Hide()
		return f
	end

	function UI.CopyField(owner, text, opts)
		opts = opts or {}
		field = field or Make()
		local f = field
		f.owner, f.text = owner, text
		local wide, tall = owner:GetWidth(), owner:GetHeight()
		if issecretvalue(wide) or not wide then wide = COPY.least end
		if issecretvalue(tall) or not tall then tall = COPY.row end
		if opts.cursor then wide, tall = 0, COPY.row end
		wide = max(COPY.least, opts.width or 0, wide)
		f.hint:SetText(COPY.hint)
		Theme.Ink(f.hint, C.dim)
		local hint = math.ceil(f.hint:GetStringWidth())
		-- One line if the text fits beside the hint. Otherwise it wraps, with the hint below.
		f.measure:SetWidth(0)
		f.measure:SetWordWrap(false)
		f.measure:SetText(text)
		local line = math.ceil(f.measure:GetStringWidth())
		local one = not text:find("\n", 1, true) and line + hint + 2 * COPY.pad + COPY.gap <= max(wide, COPY.least * 2)
		f.edit:ClearAllPoints()
		f.hint:ClearAllPoints()
		if one then
			wide = max(wide, line + hint + 2 * COPY.pad + COPY.gap)
			tall = max(tall, COPY.row)
			f.edit:SetPoint("LEFT", COPY.pad, 0)
			f.edit:SetWidth(line + 4)
			f.hint:SetPoint("RIGHT", -COPY.pad, 0)
		else
			f.measure:SetWidth(wide - 2 * COPY.pad)
			f.measure:SetWordWrap(true)
			f.measure:SetText(text)
			tall = max(tall, math.ceil(f.measure:GetStringHeight()) + 2 * COPY.pad + 14)
			f.edit:SetPoint("TOPLEFT", COPY.pad, -COPY.pad)
			f.edit:SetWidth(wide - 2 * COPY.pad)
			f.hint:SetPoint("BOTTOMRIGHT", -COPY.pad, 5)
		end
		f:SetSize(wide, tall)
		f:ClearAllPoints()
		if opts.cursor then
			local x, y = GetCursorPosition()
			local s = UIParent:GetEffectiveScale()
			f:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / s - COPY.pad, y / s)
		else
			f:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
		end
		f:Show()
		f:Raise()
		f.edit:SetText(text)
		f.edit:SetFocus()
		f.edit:HighlightText()
		return f
	end
end

-- Write field: a one-line text box to the right of `owner`, with `text` selected.
-- Enter calls done(text), trimmed. Escape, a click elsewhere, a hidden owner or a second WriteField calls done(nil).
--   UI.WriteField(owner, text, done, opts) -> the field
--       opts.width, opts.hint ("Enter to keep"), opts.most (longest text, in letters)
--   UI.WriteFieldOf() -> the open field, or nil
do
	local WRITE = { hint = "Enter to keep", wide = 240, most = 120, row = 24, pad = 7, size = UI.TYPE.body }
	local field

	local function Finish(text)
		local f = field
		if not (f and f.owner) then return end
		local done = f.done
		f.owner, f.done = nil, nil
		f:Hide()
		if done then done(text) end
	end

	function UI.WriteFieldOf()
		return field and field.owner and field or nil
	end

	local function Make()
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:SetClampedToScreen(true)
		f:EnableMouse(true)
		f.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.back:SetAllPoints()
		Theme.Paint(f.back, C.panel, 1)
		UI.Skin(f, C.bg, C.hot)
		f.hint = UI.Text(f, WRITE.hint, UI.TYPE.small, false, C.dim)
		f.hint:SetPoint("RIGHT", -WRITE.pad, 0)
		local edit = CreateFrame("EditBox", nil, f)
		edit:SetAutoFocus(false)
		edit:SetFontObject(UI.TextFont(WRITE.size))
		edit:SetJustifyH("LEFT")
		edit:SetPoint("LEFT", WRITE.pad, 0)
		edit:SetPoint("RIGHT", f.hint, "LEFT", -WRITE.pad, 0)
		edit:SetHeight(WRITE.row)
		Theme.Ink(edit, C.head)
		edit:SetScript("OnEnterPressed", function(self) Finish(strtrim(self:GetText() or "")) end)
		edit:SetScript("OnEscapePressed", function() Finish(nil) end)
		f.edit = edit
		f:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
		f:SetScript("OnEvent", function(self)
			if not self:IsMouseOver() then Finish(nil) end
		end)
		f:SetScript("OnUpdate", function(self)
			if self.owner and not self.owner:IsVisible() then Finish(nil) end
		end)
		f:Hide()
		return f
	end

	function UI.WriteField(owner, text, done, opts)
		opts = opts or {}
		Finish(nil)
		field = field or Make()
		local f = field
		f.owner, f.done = owner, done
		f.hint:SetText(opts.hint or WRITE.hint)
		f.edit:SetMaxLetters(opts.most or WRITE.most)
		f:SetSize(opts.width or WRITE.wide, WRITE.row + 4)
		f:ClearAllPoints()
		f:SetPoint("LEFT", owner, "RIGHT", 6, 0)
		f:Show()
		f:Raise()
		f.edit:SetText(text or "")
		f.edit:SetFocus()
		f.edit:HighlightText()
		return f
	end
end

-- Confirmation card: a question below `owner` with two buttons. It takes all keys while it's open.
-- The yes button or Enter calls done(). Cancel, Escape, a click elsewhere, combat, a hidden owner or a second Confirm
-- calls opts.cancel().
--   UI.Confirm(owner, text, yes, done, opts) -> the card   yes: that button's label
--       opts.width, opts.no ("Cancel"), opts.cancel
--       opts.center   true: over the middle of `owner` instead of below it
--       opts.secure   attributes of a secure button (UI.SecureOver), laid over the yes button, for actions the game blocks
--                     when addon code calls them. done() then runs after the click. Enter does nothing on this card,
--                     and in combat it doesn't open: Confirm returns nil.
--       opts.before   with opts.secure: runs just before the secure action
--   UI.ConfirmOf() -> the open card, or nil
--   UI.ConfirmClose()   cancels it
do
	local ASK = { wide = 300, pad = 12, gap = 10, button = 24, least = 90, size = UI.TYPE.body, apart = 6 }
	local card
	local cover   -- the secure button over yes, for opts.secure

	local function Finish(yes)
		local f = card
		if not (f and f.owner) then return end
		local done, cancel = f.done, f.cancel
		if f.secure then cover:Clear() end
		f.owner, f.done, f.cancel, f.secure, f.before = nil, nil, nil, nil, nil
		f:Hide()
		if yes then
			if done then done() end
		elseif cancel then
			cancel()
		end
	end
	UI.ConfirmClose = function() Finish(false) end

	function UI.ConfirmOf()
		return card and card.owner and card or nil
	end

	local function Make()
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:SetClampedToScreen(true)
		f:EnableMouse(true)
		f.back = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.back:SetAllPoints()
		Theme.Paint(f.back, C.panel, 1)
		UI.Skin(f, C.bg, C.hot)
		f.text = UI.Text(f, "", ASK.size, false, C.text)
		f.text:SetPoint("TOPLEFT", ASK.pad, -ASK.pad)
		f.text:SetJustifyH("LEFT")
		f.text:SetWordWrap(true)
		f.no = UI.Button(f, "Cancel", ASK.least, function() Finish(false) end)
		f.no:SetPoint("BOTTOMRIGHT", -ASK.pad, ASK.pad)
		f.yes = UI.Button(f, "", ASK.least, function()
			-- A click that missed the secure button did nothing, so the card stays.
			if not f.secure then Finish(true) end
		end)
		f.yes:SetPoint("RIGHT", f.no, "LEFT", -ASK.apart, 0)
		f:EnableGamePadButton(true)
		f:SetScript("OnKeyDown", function(_, key)
			key = MENU.Pad[key] or key
			if key == "ENTER" then
				if not f.secure then Finish(true) end
			elseif key == "ESCAPE" then
				Finish(false)
			end
		end)
		f:SetScript("OnGamePadButtonDown", f:GetScript("OnKeyDown"))
		-- In gamepad mode the game's navigation calls this for B.
		f.SmartNavigationCloseHandler = function()
			Finish(false)
			return true
		end
		f:SetScript("OnShow", function(self)
			self:RegisterEvent("GLOBAL_MOUSE_DOWN")
			self:RegisterEvent("PLAYER_REGEN_DISABLED")
			if not InCombatLockdown() then self:EnableGamePadButton(not UI.PadOn()) end
			UI.PadShow(self, true)
		end)
		f:SetScript("OnHide", function(self)
			self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
			self:UnregisterEvent("PLAYER_REGEN_DISABLED")
			self:EnableKeyboard(false)
			UI.PadHideSoon(self)
		end)
		f:SetScript("OnEvent", function(self, event)
			-- The click that opened the card arrives in the same frame. It doesn't count as a click elsewhere.
			if event == "GLOBAL_MOUSE_DOWN" and (self.at == GetTime() or self:IsMouseOver()) then return end
			Finish(false)
		end)
		f:SetScript("OnUpdate", function(self)
			if self.owner and not self.owner:IsVisible() then return Finish(false) end
			if self.secure and not InCombatLockdown() then
				cover:Lay(self.yes, self.secure)
				cover:Done()
			end
		end)
		f:Hide()
		return f
	end

	function UI.Confirm(owner, text, yes, done, opts)
		opts = opts or {}
		Finish(false)
		if opts.secure then
			if InCombatLockdown() then return nil end
			cover = cover or UI.SecureOver("ShyConfirmPress", { strata = "FULLSCREEN_DIALOG", level = 200,
				before = function(_, button)
					if button == "LeftButton" and card.before then card.before() end
				end,
				click = function(_, button)
					if button == "LeftButton" then Finish(true) end
				end })
		end
		card = card or Make()
		local f = card
		f.owner, f.done, f.cancel, f.at = owner, done, opts.cancel, GetTime()
		f.secure, f.before = opts.secure, opts.before
		local wide = opts.width or ASK.wide
		f.text:SetWidth(wide - 2 * ASK.pad)
		f.text:SetText(text)
		f.no:SetLabel(opts.no or "Cancel")
		f.yes.text:SetWidth(0)
		f.yes.text:SetText(yes)
		f.yes:SetWidth(max(ASK.least, math.ceil(f.yes.text:GetStringWidth()) + 24))
		f.yes:SetLabel(yes)
		local tall = math.ceil(f.text:GetStringHeight())
		f:SetSize(wide, ASK.pad + tall + ASK.gap + ASK.button + ASK.pad)
		f:ClearAllPoints()
		if opts.center then
			f:SetPoint("CENTER", owner, "CENTER")
		else
			f:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -ASK.apart)
		end
		f:Show()
		f:Raise()
		f:EnableKeyboard(true)
		return f
	end
end

-- The game's popups (StaticPopup). Showing or hiding one taints the state gamepad mode keeps for popups. The game then
-- blocks every popup's buttons and its gamepad action bars. So in gamepad mode these two do nothing and return false.
--   UI.GamePopupShow(which, ...) -> bool    on false, ask with UI.Confirm and do what the popup's yes does
--   UI.GamePopupHide(which, data) -> bool   on false, the popup stays open for the player
function UI.GamePopupShow(which, ...)
	if UI.PadOn() then return false end
	StaticPopup_Show(which, ...)
	return true
end
function UI.GamePopupHide(which, data)
	if UI.PadOn() then return false end
	StaticPopup_Hide(which, data)
	return true
end

-- Makes Esc (or B on a gamepad) call close() on a card that isn't a UI.Window. An open menu or confirmation closes first.
-- All other keys reach the game. SetPropagateKeyboardInput is blocked in combat, so this doesn't listen then.
--   UI.Esc(frame, close) -> the frame that listens, also frame.esc
function UI.Esc(frame, close)
	local keys = CreateFrame("Frame", nil, frame)
	keys:SetAllPoints(frame)
	-- In gamepad mode the game's navigation closes the card.
	local function Listen(on)
		keys:EnableKeyboard(on)
		keys:EnableGamePadButton(on and not UI.PadOn())
	end
	keys:SetScript("OnKeyDown", function(self, key)
		if key == "PAD2" then key = "ESCAPE" end
		if key ~= "ESCAPE" then
			self:SetPropagateKeyboardInput(true)
			return
		end
		self:SetPropagateKeyboardInput(false)
		if UI.MenuOwner() then
			UI.CloseMenu()
		elseif UI.ConfirmOf() then
			UI.ConfirmClose()
		else
			close()
		end
	end)
	keys:SetScript("OnGamePadButtonDown", keys:GetScript("OnKeyDown"))
	keys:SetScript("OnShow", function() Listen(not InCombatLockdown()) end)
	keys:RegisterEvent("PLAYER_REGEN_DISABLED")
	keys:RegisterEvent("PLAYER_REGEN_ENABLED")
	keys:SetScript("OnEvent", function(_, event) Listen(event == "PLAYER_REGEN_ENABLED") end)
	Listen(not InCombatLockdown())
	frame.esc = keys
	return keys
end

-- UI.Group(onChange) -> group: settings widgets that redraw together. Make them with group:Checkbox(parent, label, ...)
-- and so on, with the same arguments as UI.Checkbox. A change to one calls onChange() and refreshes them all.
-- group:Add(widget) adds one made elsewhere.

local Group = {}
Group.__index = Group

function UI.Group(onChange)
	return setmetatable({ widgets = {}, onChange = onChange }, Group)
end

function Group:Add(w)
	table.insert(self.widgets, w)
	return w
end

function Group:Changed()
	if self.onChange then self.onChange() end
	self:Refresh()
end

function Group:Refresh()
	for _, w in ipairs(self.widgets) do w:Refresh() end
end

for _, kind in ipairs({ "Checkbox", "Switch", "SwitchRow", "Slider", "Dropdown", "ColorSwatch", "Input" }) do
	Group[kind] = function(self, parent, label, ...)
		local args = { ... }
		-- Wraps the setter, which is the argument just before opts, to tell the group.
		local setIndex = kind == "Slider" and 5 or (kind == "Dropdown" and 3 or 2)
		local set = args[setIndex]
		local opts = args[setIndex + 1]
		if kind == "Slider" and opts and opts.settle then
			-- opts.settle takes the value when the knob is released, so that's when the group is told.
			local own = {}
			for key, value in pairs(opts) do own[key] = value end
			own.settle = function(...) opts.settle(...); self:Changed() end
			args[setIndex + 1] = own
		else
			args[setIndex] = function(...) set(...); self:Changed() end
		end
		return self:Add(UI[kind](parent, label, unpack(args, 1, setIndex + 1)))
	end
end
