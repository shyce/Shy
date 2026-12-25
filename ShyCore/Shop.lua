-- Shy.Shop: shared parts for our windows that replace a Blizzard window (vendor, trainer, mailbox, auction house) or lay
-- one out again (spellbook, talents). How this avoids taint:
--   * Blizzard's window (MerchantFrame, ClassTrainerFrame, MailFrame) stays the UI panel and keeps its scripts and
--     events. Our window is its child, so it opens and closes with it.
--   * Blizzard's children are reparented to a hidden frame of the window's size, the "attic". Blizzard's code can keep
--     showing and anchoring them there. Shop.BringBack restores each one's parent, level and strata.
--   * The window may be resized (Shop.Size, Shop.Unsize). The panel manager reads its width; never call it from here.
--   * No fields are written on Blizzard frames. Blizzard's buy code gets one of our rows, with the fields its item
--     buttons have.
--
--   Shop.PutAway(window, ...)       -- moves Blizzard frames to the attic. nil and frames already there are skipped
--   Shop.AtticOf(window)            -- the attic frame, or nil. Skip it when putting every child away
--   Shop.IsAway(window, piece)      -- true while the piece is in the attic
--   Shop.BringBack(window[, only])  -- only: { [piece] = true }, brings back just these
--   Shop.Empty(kit, window, ours) / Shop.Refill(window)   -- empties a Blizzard window for ours, and restores it
--   Shop.Veil(kit, window, ours) / Shop.Unveil(window)    -- the same without reparenting: hides the children in place
--   Shop.Theirs(over, piece, yield) / Shop.Ours(over)     -- lets a Blizzard frame take the mouse over our frame. See
--                                   -- "Mouse handover" below
--   Shop.Size(window, w, h) / Shop.Unsize(window)
--   Shop.Desk(def)                  -- a window for an NPC, styled like the quest window. See Shop.Desk
--   Shop.Text(parent, font, color)  -- a one-line font string
--   Shop.Upper(text)                -- upper case, A to Z only
--   Shop.Money(copper)              -- coin text
--   Shop.Button(parent, look, onClick)   -- look: "go" (gold, the main action), "accent", or nil
--       button:Say(text) sets the text and fits the width   button.tip = { title, text }
--       button:SetOff(off) dims it and ignores clicks; the tooltip still works
--   Shop.Chip(parent, label, onClick)    -- a small filter button; chip:Say(text), chip:SetOn(on)
--   Shop.Search(parent, hint, onText)    -- a search box; onText(text) on every change, trimmed
--   Shop.Stepper(parent, opts)      -- a number you step or type. See Shop.Stepper
--   Shop.Kicker(parent)             -- a small section heading. See Shop.Kicker
--   Shop.Lines(holder, opts)        -- draws a tooltip's lines in a frame. See Shop.Lines
--   Shop.Rule(parent)               -- a 1px line
--   Shop.Later(fn)                  -- returns a function that runs fn once, next frame, however often it's called
--   Shop.Try(module, draw, say)     -- runs draw. On an error it restores Blizzard's window until the next load and
--                                   -- calls say(text) with a message for the player

local UI = Shy.UI
local Theme = Shy.Theme
local C = UI.colors

local Shop = {}
Shy.Shop = Shop

Shop.ICON = UI.ICON_TRIM   -- texture coordinates that crop an icon's dark rim

local weak = { __mode = "k" }

-- The attic

local attics = setmetatable({}, weak)   -- window -> { frame, away = { piece -> { parent, level, strata } } }

local function Attic(window)
	local attic = attics[window]
	if not attic then
		attic = { frame = CreateFrame("Frame", nil, window), away = {} }
		-- The window's size, so points Blizzard anchors to the parent land in the right place.
		attic.frame:SetAllPoints(window)
		attic.frame:Hide()
		attics[window] = attic
	end
	return attic
end

-- Blizzard's close button stays in its window, shown but invisible, and skipped by the mouse and d-pad. The gamepad's B
-- and our × both press it securely, which wouldn't work if it were hidden or in the attic.
local function Fade(holder, close)
	if holder.close then return end
	holder.close = { button = close, alpha = close:GetAlpha(), mouse = close:IsMouseEnabled() }
	close:SetAlpha(0)
	close:EnableMouse(false)
	if UI.PadSkip then UI.PadSkip(close, true) end
end
local function Unfade(holder)
	local close = holder.close
	if not close then return end
	holder.close = nil
	close.button:SetAlpha(close.alpha)
	close.button:EnableMouse(close.mouse)
	if UI.PadSkip then UI.PadSkip(close.button, false) end
end
function Shop.PutAway(window, ...)
	local attic = Attic(window)
	local close = rawget(window, "CloseButton")
	for i = 1, select("#", ...) do
		local piece = select(i, ...)
		if piece and piece == close then
			Fade(attic, close)
		elseif piece and not attic.away[piece] then
			local parent = piece:GetParent()
			-- The level is saved relative to the parent's, which changes when a click raises the window.
			attic.away[piece] = { parent = parent, level = piece:GetFrameLevel() - parent:GetFrameLevel(), strata = piece:GetFrameStrata() }
			piece:SetParent(attic.frame)
		end
	end
end

-- `only` is for two modules that change the same window: each brings back only the pieces it removed.
function Shop.BringBack(window, only)
	local attic = attics[window]
	if not attic then return end
	for piece, was in pairs(attic.away) do
		if not only or only[piece] then
			piece:SetParent(was.parent)
			piece:SetFrameLevel(math.max(0, was.parent:GetFrameLevel() + was.level))
			if piece:GetFrameStrata() ~= was.strata then piece:SetFrameStrata(was.strata) end
			for i = 1, piece:GetNumPoints() do
				local point, to, toPoint, x, y = piece:GetPoint(i)
				if to == attic.frame then piece:SetPoint(point, was.parent, toPoint, x, y) end
			end
			attic.away[piece] = nil
		end
	end
	if only then return end
	Unfade(attic)
end

function Shop.AtticOf(window)
	return attics[window] and attics[window].frame or nil
end

function Shop.IsAway(window, piece)
	local attic = attics[window]
	return attic ~= nil and attic.away[piece] ~= nil
end

-- Mouse handover
--
-- Picking something up or dropping it changes the cursor, and Blizzard shows or hides the action bars' empty buttons in
-- the same call. Called from addon code, that can taint the action bars until a reload and block them in combat. So a
-- Blizzard frame takes the mouse where things are picked up or dropped, and Blizzard's code makes the call. Our frame
-- keeps its handlers for when the Blizzard frame isn't over it.
--
--   Shop.Theirs(over, piece)          puts a Blizzard button, invisible, over our frame `over`. It gets every click, drag,
--                                     drop and hover. `over` still highlights and gets OnEnter and OnLeave
--   Shop.Theirs(over, window, yield)  for a window that `over` is inside. While something is on the cursor, the window is
--                                     moved under `over` and takes the mouse. Our frames in `yield` (a list, read each
--                                     time) ignore clicks, so the drop reaches the window
--   Shop.Ours(over)                   undoes either one
--
-- The button becomes a child of `over`, so don't use this for a button whose scripts call GetParent(). It's put back in
-- place after Blizzard's SetPoint, Hide or SetShown. A protected piece only moves out of combat.
local THEIRS = { lift = 5 }             -- frame levels the button is above `over`
local stands = setmetatable({}, weak)   -- piece -> { over, under, yield, was, lay }. under: it's a window. lay: its
                                        -- saved points while it's under `over`
local stood = setmetatable({}, weak)    -- over -> its piece
local followed = setmetatable({}, weak) -- button -> true once hooked
local waiting = {}                      -- piece -> what to do after combat: "seat", or the state to restore
local theirs                            -- the event frame

-- A frame's points, or {} when any are secret.
local function Anchors(frame)
	local points = {}
	local n = frame:GetNumPoints()
	if type(n) ~= "number" or issecretvalue(n) then return points end
	for i = 1, n do
		local point, to, toPoint, x, y = frame:GetPoint(i)
		if type(point) ~= "string" or issecretvalue(point) or issecretvalue(x) or issecretvalue(y) then return {} end
		points[i] = { point, to, toPoint, x, y }
	end
	return points
end

local function Anchor(frame, points)
	frame:ClearAllPoints()
	for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, 5)) end
end

local function Above(frame, piece)
	local up = frame:GetParent()
	while up do
		if up == piece then return true end
		up = up:GetParent()
	end
	return false
end

local function Busy(piece)
	return piece:IsProtected() and InCombatLockdown()
end

-- Places a Blizzard button over our frame.
local function Seat(piece)
	local s = stands[piece]
	if not s or s.under or s.seating then return end
	if Busy(piece) then
		waiting[piece] = "seat"
		return
	end
	s.seating = true
	if piece:GetParent() ~= s.over then piece:SetParent(s.over) end
	-- In a lower strata than `over` it would never get the mouse.
	local strata = s.over:GetFrameStrata()
	if piece:GetFrameStrata() ~= strata then piece:SetFrameStrata(strata) end
	piece:SetFrameLevel(s.over:GetFrameLevel() + THEIRS.lift)
	piece:SetAlpha(0)
	piece:ClearAllPoints()
	piece:SetAllPoints(s.over)
	if not piece:IsShown() then piece:Show() end
	s.seating = false
end

-- Moves a Blizzard window under our frame while something is on the cursor, and back afterwards.
local function Lay(piece, s)
	if Busy(piece) then return end
	local held = GetCursorInfo() ~= nil
	if held and not s.lay then
		local lay = Anchors(piece)
		-- Without readable points it couldn't be put back.
		if #lay > 0 then
			s.lay = lay
			piece:ClearAllPoints()
			piece:SetAllPoints(s.over)
		end
	elseif not held and s.lay then
		Anchor(piece, s.lay)
		s.lay = nil
	end
	piece:EnableMouse(s.lay ~= nil or s.was.mouse)
	for _, frame in ipairs(s.yield or {}) do frame:SetMouseClickEnabled(s.lay == nil) end
end

local function Back(piece, s)
	if Busy(piece) then
		waiting[piece] = s
		return
	end
	local was = s.was
	if s.under then
		if s.lay then Anchor(piece, s.lay) end
		piece:EnableMouse(was.mouse)
		for _, frame in ipairs(s.yield or {}) do frame:SetMouseClickEnabled(true) end
		return
	end
	if s.over.UnlockHighlight then s.over:UnlockHighlight() end
	piece:SetParent(was.parent)
	if piece:GetFrameStrata() ~= was.strata then piece:SetFrameStrata(was.strata) end
	piece:SetFrameLevel(math.max(0, was.parent:GetFrameLevel() + was.level))
	piece:SetAlpha(was.alpha)
	Anchor(piece, was.points)   -- may be {}: then it has no points until Blizzard places it again
end

-- What our frame does when a mouse script runs on the Blizzard button over it. light: the highlight method to call.
-- tell: also run our frame's script. over, down: passed to SetMouse on a UI.KeyPress button. "here": check IsMouseOver().
local TOLD = {
	OnEnter = { light = "LockHighlight", tell = true, over = true, down = false },
	OnLeave = { light = "UnlockHighlight", tell = true, over = false, down = false },
	OnMouseDown = { over = true, down = true },
	OnMouseUp = { over = "here", down = false },
	OnHide = { over = false, down = false },
}

local function Tell(piece, script)
	local s = stands[piece]
	if not s then return end
	local told = TOLD[script]
	if told.light and s.over[told.light] then s.over[told.light](s.over) end
	if told.tell then
		local tell = s.over:GetScript(script)
		if tell then tell(s.over) end
	end
	if s.over.SetMouse then
		local over = told.over
		if over == "here" then over = piece:IsMouseOver() end
		s.over:SetMouse(over, told.down)
	end
end

local function Follow(piece)
	if followed[piece] then return end
	followed[piece] = true
	for _, method in ipairs({ "SetPoint", "Hide", "SetShown" }) do hooksecurefunc(piece, method, Seat) end
	for script in pairs(TOLD) do
		piece:HookScript(script, function(self) Tell(self, script) end)
	end
	-- SetScript drops all hooks on that script, so hook it again. The trainer does this when it enables or disables its
	-- button.
	hooksecurefunc(piece, "SetScript", function(self, script)
		if TOLD[script] then self:HookScript(script, function(me) Tell(me, script) end) end
	end)
end

local function Listen()
	if theirs then return end
	theirs = CreateFrame("Frame")
	theirs:RegisterEvent("CURSOR_CHANGED")
	theirs:RegisterEvent("PLAYER_REGEN_ENABLED")
	theirs:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then
			local todo = waiting
			waiting = {}
			for piece, what in pairs(todo) do
				if what == "seat" then Seat(piece) else Back(piece, what) end
			end
		end
		for piece, s in pairs(stands) do
			if s.under then Lay(piece, s) end
		end
	end)
end

function Shop.Theirs(over, piece, yield)
	local s = stands[piece]
	if s and s.over == over then
		s.yield = yield
		if s.under then Lay(piece, s) end
		return
	end
	if stood[over] then Shop.Ours(over) end
	if s then Shop.Ours(s.over) end
	local parent = piece:GetParent()
	s = {
		over = over, under = Above(over, piece), yield = yield,
		was = {
			parent = parent, level = piece:GetFrameLevel() - (parent and parent:GetFrameLevel() or 0), strata = piece:GetFrameStrata(),
			alpha = piece:GetAlpha(), mouse = piece:IsMouseEnabled(), points = Anchors(piece),
		},
	}
	stands[piece], stood[over], waiting[piece] = s, piece, nil
	Listen()
	if s.under then
		Lay(piece, s)
	else
		Follow(piece)
		Seat(piece)
	end
end

function Shop.Ours(over)
	local piece = stood[over]
	if not piece then return end
	local s = stands[piece]
	stood[over], stands[piece], waiting[piece] = nil, nil, nil
	Back(piece, s)
end

-- The window

local sizes = setmetatable({}, weak)   -- window -> Blizzard's size

function Shop.Size(window, width, height)
	if not sizes[window] then sizes[window] = { window:GetSize() } end
	local w, h = window:GetSize()
	if math.abs(w - width) < 0.5 and math.abs(h - height) < 0.5 then return end
	window:SetSize(width, height)
end

function Shop.Unsize(window)
	local was = sizes[window]
	if not was then return end
	sizes[window] = nil
	window:SetSize(was[1], was[2])
end

-- Text

function Shop.Text(parent, font, color)
	return UI.Words(parent, font, color, { wrap = false })
end

-- string.upper on the whole text follows the computer's locale and breaks UTF-8 letters.
function Shop.Upper(text)
	return (text:gsub("[a-z]", string.upper))
end

function Shop.Money(copper)
	return UI.Money(copper, nil, 10)
end

-- Buttons

function Shop.Button(parent, look, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(60, 18)
	b.look = look
	b.label = Shop.Text(b, UI.NameFont(UI.TYPE.note), C.text)
	b.label:SetPoint("CENTER", 0, 0)
	b:SetScript("OnClick", function(self)
		if self.off then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(self)
	end)
	b:SetScript("OnEnter", function(self)
		if self.tip then UI.Tip(self, self.tip[1], self.tip[2], { side = "TOP" }) end
	end)
	b:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	UI.KeyPress(b, { tone = look == "go" and C.alert or nil, words = b.label, sink = { b.label }, plain = true })
	if look == "accent" then UI.SetBorder(b, Theme.Accent) end

	function b:Say(text)
		self.label:SetText(text)
		self:SetWidth(math.ceil(self.label:GetStringWidth()) + 14)
	end
	function b:SetOff(off)
		self.off = off and true or false
		self.dimmed = self.off
		self:SetAlpha(self.off and 0.4 or 1)
		self:SetOn(false)   -- repaints it
	end
	return b
end

function Shop.Chip(parent, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(18)
	b.text = Shop.Text(b, UI.NameFont(UI.TYPE.small), C.text)
	b.text:SetPoint("CENTER", 0, 0)
	function b:Say(text)
		self.text:SetText(text)
		self:SetWidth(math.ceil(self.text:GetStringWidth()) + 18)
	end
	b:Say(label or "")
	UI.KeyPress(b, { words = b.text, sink = { b.text }, plain = true })
	b:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(self)
	end)
	return b
end

function Shop.Search(parent, hint, onText)
	local tall = UI.HEAD.window.control
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(150, tall)
	box:SetAutoFocus(false)
	box:SetFontObject(UI.TextFont(UI.TYPE.note))
	box:SetTextInsets(22, 20, 0, 0)
	box:SetMaxLetters(40)
	UI.Skin(box, C.bg, C.border)
	if UI.Field then UI.Field(box) end
	box.glass = box:CreateTexture(nil, "OVERLAY")
	box.glass:SetPoint("LEFT", 6, 0)
	UI.FieldGlyph(box.glass, "lens", Shy.Skin.GLYPH.lens, 11)
	box.hint = Shop.Text(box, UI.TextFont(UI.TYPE.note), C.dim)
	box.hint:SetPoint("LEFT", 22, 0)
	box.hint:SetText(hint)

	local clear = CreateFrame("Button", nil, box)
	clear:SetSize(tall, tall)
	clear:SetPoint("RIGHT")
	clear.glyph = clear:CreateTexture(nil, "OVERLAY")
	clear.glyph:SetPoint("CENTER")
	UI.FieldGlyph(clear.glyph, "clear", UI.CLOSE_GLYPH, 8)
	clear:SetScript("OnEnter", function(self) UI.FieldGlyphLit(self.glyph, true) end)
	clear:SetScript("OnLeave", function(self) UI.FieldGlyphLit(self.glyph, false) end)
	clear:SetScript("OnClick", function()
		box:SetText("")
		box:SetFocus()
	end)
	clear:Hide()
	box.clear = clear

	local line = box:CreateTexture(nil, "OVERLAY")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT", 1, 1)
	line:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(line, Theme.Accent)
	line:SetAlpha(0)
	box.line = line
	local share, goal = 0, 0
	local Grow = Shy.Clocked("shop: search focus line", function(self, elapsed)
		local step = (elapsed or 0.016) / 0.18
		share = goal > share and math.min(goal, share + step) or math.max(goal, share - step)
		local eased = 1 - (1 - share) ^ 3
		local w = self:GetWidth()
		if issecretvalue(w) or not w or w <= 2 then w = 150 end
		line:SetWidth(math.max(1, eased * (w - 2)))
		line:SetAlpha(eased)
		if share == goal then self:SetScript("OnUpdate", nil) end
	end)
	local function Lit(on)
		goal = on and 1 or 0
		UI.FieldGlyphLit(box.glass, on)
		UI.SetBorder(box, on and C.hot or C.border)
		box:SetScript("OnUpdate", Grow)
	end

	box:SetScript("OnEscapePressed", function(self)
		if self:GetText() ~= "" then
			self:SetText("")
		else
			self:ClearFocus()
		end
	end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEditFocusGained", function() Lit(true) end)
	box:SetScript("OnEditFocusLost", function() Lit(false) end)
	box:SetScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or "")
		self.hint:SetShown(text == "")
		clear:SetShown(text ~= "")
		onText(text)
	end)
	return box
end

-- Lines

function Shop.Rule(parent)
	local rule = parent:CreateTexture(nil, "ARTWORK")
	rule:SetHeight(1)
	UI.Paint(rule, C.border, UI.RULE.line)
	return rule
end

-- Refreshing

-- With Blizzard's children in the attic, an error in our layout would leave an unusable window. The saved setting isn't
-- changed, so the next load tries again.
function Shop.Try(module, draw, say)
	if module.failed then return end
	if xpcall(draw, geterrorhandler()) then return end
	module.failed = true
	module.IsOn = function() return false end
	module:Refresh()
	if say then say(module.title:lower() .. ": hit an error, so this window is back to default until you reload.") end
end

-- For events that can fire many times in a frame, such as bag updates during a sale.
function Shop.Later(fn)
	local waiting = false
	local function Run()
		waiting = false
		fn()
	end
	return function()
		if waiting then return end
		waiting = true
		C_Timer.After(0, Run)
	end
end

-- A section heading in small capitals over a 1px line that fades out to the right.
--   local k = Shop.Kicker(parent)   k:Say(word, aside, color)   aside: smaller text after the heading, in `color`
function Shop.Kicker(parent)
	local k = CreateFrame("Frame", nil, parent)
	k:SetHeight(18)
	k.text = Shop.Text(k, UI.NameFont(UI.TYPE.tiny), C.dim)
	k.text:SetPoint("TOPLEFT")
	k.aside = Shop.Text(k, UI.NameFont(UI.TYPE.small), C.dim)
	k.aside:SetPoint("LEFT", k.text, "RIGHT", 6, 0)
	k.rule = k:CreateTexture(nil, "ARTWORK")
	k.rule:SetPoint("TOPLEFT", 0, -15)
	k.rule:SetPoint("TOPRIGHT", 0, -15)
	k.rule:SetHeight(1)
	k.rule:SetColorTexture(1, 1, 1, 1)
	function k:Say(word, aside, color)
		self.text:SetText(Shop.Upper(word))
		self.aside:SetText(aside or "")
		if color and color.GetRGB then self.aside:SetTextColor(color:GetRGB()) else UI.Ink(self.aside, color or C.dim) end
		local e = C.border
		Shy.Gradient(self.rule, "HORIZONTAL", e[1], e[2], e[3], 1, e[1], e[2], e[3], 0)
	end
	return k
end

-- A number with - and + buttons. You can also type it. Losing focus clamps it to its range and rounds it down to a whole
-- step; Escape restores the old number.
--   local s = Shop.Stepper(parent, { width = 128, height = 22, max = "Max", onChange = function(n) end })
--       max: the label of a button that sets the largest count (nil: no button)
--       onChange: also runs while typing, when n can still be below `least` or between steps
--   s:Set(n, least, most, step)   -- step: what a press adds (1). Doesn't call onChange
--   s:Get()                       s.box: the edit box; s.less, s.more, s.max: the buttons (.off at the end of the range)
function Shop.Stepper(parent, opts)
	opts = opts or {}
	local tall = opts.height or 22
	local s = UI.KeyPlate(CreateFrame("Button", nil, parent))
	s.n, s.least, s.most, s.step = 1, 1, 999, 1
	local STEP = 26                      -- width of the - and + buttons
	local WORD = opts.max and 40 or 0    -- width of the max button
	local ROOM = 40                      -- the number's smallest width: fits four digits
	s:SetSize(math.max(opts.width or 96, STEP * 2 + WORD + ROOM), tall)
	local function Within(n)
		n = math.max(s.least, math.min(s.most, n))
		if s.step > 1 then n = math.max(s.least, math.floor(n / s.step) * s.step) end
		return n
	end
	local function Show()
		if not s.box:HasFocus() then s.box:SetText(tostring(s.n)) end
		s.less:SetOff(s.n <= s.least)
		s.more:SetOff(s.n >= s.most)
		if s.max then s.max:SetOff(s.n >= s.most) end
	end
	local function Take(n)
		if n == s.n then return Show() end
		s.n = n
		Show()
		if opts.onChange then opts.onChange(n) end
	end
	-- to(): the count a press asks for, before clamping.
	local function Key(sign, size, wide, side, x, to)
		local b = CreateFrame("Button", nil, s)
		b:SetSize(wide, tall)
		b:SetPoint(side, x, 0)
		b.text = Shop.Text(b, UI.NameFont(size), C.dim)
		b.text:SetPoint("CENTER", 0, size > 12 and 1 or 0)
		b.text:SetText(sign)
		b:SetScript("OnClick", function(self)
			if self.off then return end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			s.box:ClearFocus()
			Take(Within(to()))
		end)
		b:SetScript("OnEnter", function(self) if not self.off then UI.Ink(self.text, C.hot) end end)
		b:SetScript("OnLeave", function(self) UI.Ink(self.text, self.off and C.border or C.dim) end)
		function b:SetOff(off)
			self.off = off
			UI.Ink(self.text, off and C.border or C.dim)
		end
		return b
	end
	s.less = Key("\226\136\146", 15, STEP, "LEFT", 0, function() return s.n - s.step end)
	s.more = Key("+", 15, STEP, "RIGHT", -WORD, function() return s.n + s.step end)
	if opts.max then
		s.max = Key(opts.max, 11, WORD, "RIGHT", 0, function() return s.most end)
		s.rule = s:CreateTexture(nil, "OVERLAY")
		s.rule:SetSize(1, tall - 10)
		s.rule:SetPoint("RIGHT", -WORD, 0)
		UI.Paint(s.rule, C.border, UI.RULE.line)
	end
	local box = CreateFrame("EditBox", nil, s)
	box:SetPoint("TOPLEFT", STEP, 0)
	box:SetPoint("BOTTOMRIGHT", -(STEP + WORD), 0)
	box:SetFontObject(UI.NameFont(UI.TYPE.label))
	Theme.Wear(box)
	UI.Ink(box, C.head)
	box:SetJustifyH("CENTER")
	box:SetAutoFocus(false)
	box:SetNumeric(true)
	box:SetMaxLetters(4)
	box:SetScript("OnEditFocusGained", function(self)
		self.was = s.n
		self:HighlightText()
		s:SetTone(Theme.Accent, true)
	end)
	box:SetScript("OnEditFocusLost", function(self)
		self:HighlightText(0, 0)
		s:SetTone(Theme.Accent, false)
		Take(Within(s.n))
	end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEscapePressed", function(self)
		local was = self.was or s.n
		self:ClearFocus()
		Take(Within(was))
	end)
	box:SetScript("OnTextChanged", function(self, typed)
		if not typed then return end
		local n = tonumber(self:GetText())
		if n and n >= 1 then
			n = math.min(s.most, n)
			if n ~= s.n then
				s.n = n
				if opts.onChange then opts.onChange(n) end
			end
		end
	end)
	s.box = box

	function s:Set(n, least, most, step)
		self.step = math.max(1, step or 1)
		self.least = math.max(1, least or 1)
		self.most = math.max(self.least, most or 999)
		self.n = Within(n or self.least)
		Show()
	end
	function s:Get() return self.n end
	s:Set(1)
	return s
end

-- Draws a tooltip's lines in a frame, in their tooltip colors. Lines wrap, except those with text on the right.
--   local lines = Shop.Lines(holder, { font = 12, pad = 10, gap = 2 })
--   local tall, shown = lines:Lay(data, from, width, room)   -- data: from C_TooltipInfo. from: the first line to draw
--                                         -- (2 skips the name). room: the most height. tall: the height used. shown:
--                                         -- how many lines were drawn
function Shop.Lines(holder, opts)
	opts = opts or {}
	local font, pad, gap = opts.font or 12, opts.pad or 10, opts.gap or 2
	local lines = { rows = {} }
	local function Row(i)
		local row = lines.rows[i]
		if not row then
			row = { left = Shop.Text(holder, UI.TextFont(font), C.text), right = Shop.Text(holder, UI.TextFont(font), C.text) }
			row.right:SetJustifyH("RIGHT")
			row.left:SetSpacing(2)
			lines.rows[i] = row
		end
		return row
	end
	function lines:Lay(data, from, width, room)
		local list = (type(data) == "table" and not issecretvalue(data) and data.lines) or {}
		room = room or 4000
		local used, y = 0, pad
		local inner = width - 2 * pad
		local line = font + 3
		for i = from or 1, #list do
			local said = list[i]
			local left = said and said.leftText
			if type(left) == "string" and not issecretvalue(left) and left:find("%S") and y + line <= room then
				used = used + 1
				local row = Row(used)
				local right = said.rightText
				right = type(right) == "string" and not issecretvalue(right) and right or ""
				row.left:SetWidth(right ~= "" and math.floor(inner * 0.65) or inner)
				row.left:SetWordWrap(right == "")
				row.left:SetMaxLines(right == "" and math.max(1, math.floor((room - y) / line)) or 1)
				row.left:SetText(left)
				row.left:ClearAllPoints()
				row.left:SetPoint("TOPLEFT", holder, "TOPLEFT", pad, -y)
				row.right:SetText(right)
				row.right:ClearAllPoints()
				row.right:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -pad, -y)
				local color = said.leftColor
				if type(color) == "table" and color.GetRGB then row.left:SetTextColor(color:GetRGB()) else UI.Ink(row.left, C.text) end
				color = said.rightColor
				if type(color) == "table" and color.GetRGB then row.right:SetTextColor(color:GetRGB()) else UI.Ink(row.right, C.text) end
				row.left:Show()
				row.right:Show()
				local tall = row.left:GetStringHeight()
				tall = (issecretvalue(tall) or not tall) and line or math.ceil(tall)
				y = y + math.max(line, tall) + gap
			end
		end
		for i = used + 1, #self.rows do
			self.rows[i].left:Hide()
			self.rows[i].right:Hide()
		end
		return used > 0 and y + pad - gap or 0, used
	end
	return lines
end

-- Moves every child but `ours` to the attic, hides the window's art through `kit` and turns its mouse off.
-- Shop.Refill undoes it, except the art: the caller's kit:Restore does that.
local mice = setmetatable({}, weak)    -- window -> { mouse, wheel }: whether each was enabled

function Shop.Empty(kit, window, ours)
	local attic = Shop.AtticOf(window)
	local kids = {}
	for _, kid in ipairs({ window:GetChildren() }) do
		if kid ~= ours and kid ~= attic and not kid:IsForbidden() then kids[#kids + 1] = kid end
	end
	Shop.PutAway(window, unpack(kids))
	for _, region in ipairs({ window:GetRegions() }) do kit:Hide(region) end
	if not mice[window] then mice[window] = { window:IsMouseEnabled(), window:IsMouseWheelEnabled() } end
	window:EnableMouse(false)
	window:EnableMouseWheel(false)
end

function Shop.Refill(window)
	Shop.BringBack(window)
	local was = mice[window]
	if not was then return end
	mice[window] = nil
	window:EnableMouse(was[1])
	window:EnableMouseWheel(was[2])
end

-- Like Shop.Empty, for a window whose children call GetParent() to find it, such as the auction house: they can't be
-- reparented. Each child but `ours` is hidden in place, and again whenever Blizzard shows it. Call it at each opening,
-- to catch children made since.
local veiled = setmetatable({}, weak)   -- window -> { on, kids = { [kid] = true once hooked }, hid = { [kid] = true } }

-- v.hiding marks our Hide call, so the hook below can ignore it and only handle Blizzard's.
local function Conceal(v, kid)
	v.hid[kid], v.hiding = true, kid
	kid:Hide()
	v.hiding = nil
end

function Shop.Veil(kit, window, ours)
	local v = veiled[window]
	if not v then
		v = { kids = {}, hid = {} }
		veiled[window] = v
	end
	v.on = true
	local close = rawget(window, "CloseButton")
	for _, kid in ipairs({ window:GetChildren() }) do
		if kid == close then
			Fade(v, close)
		elseif kid ~= ours and not kid:IsForbidden() then
			if not v.kids[kid] then
				v.kids[kid] = true
				kid:HookScript("OnShow", function(self)
					if v.on then Conceal(v, self) end
				end)
				-- Blizzard hid it since (another tab of its window), so Unveil must not show it.
				hooksecurefunc(kid, "Hide", function(self)
					if v.hiding ~= self then v.hid[self] = nil end
				end)
				hooksecurefunc(kid, "SetShown", function(self, shown)
					if not shown then v.hid[self] = nil end
				end)
			end
			if kid:IsShown() then Conceal(v, kid) end
		end
	end
	for _, region in ipairs({ window:GetRegions() }) do kit:Hide(region) end
	if not mice[window] then mice[window] = { window:IsMouseEnabled(), window:IsMouseWheelEnabled() } end
	window:EnableMouse(false)
	window:EnableMouseWheel(false)
end

-- The window's art comes back with the caller's kit:Restore.
function Shop.Unveil(window)
	local v = veiled[window]
	if v then
		v.on = false
		for kid in pairs(v.hid) do kid:Show() end
		wipe(v.hid)
		Unfade(v)
	end
	local was = mice[window]
	if not was then return end
	mice[window] = nil
	window:EnableMouse(was[1])
	window:EnableMouseWheel(was[2])
end

-- A window for an NPC, such as a vendor or trainer, in place of Blizzard's. It shares the quest window's frame
-- (Shy.Talk.Shell), so a dialog that leads to it can turn into it. It's a child of Blizzard's window and opens and closes
-- with it.
--   local desk = Shop.Desk({
--       id = "shyskin.merchant", title = "Vendor",   -- its saved position's id, and its name in Edit Mode
--       frame = function() return MerchantFrame end,  -- Blizzard's window
--       on = function() return M.on end,              -- true while the module replaces the window
--       try = function(fn) Shop.Try(M, fn) end,       -- runs each step of the opening animation
--       glyph = "coin",                               -- the badge on the portrait, a Shy.Hover glyph
--       portrait = "Interface\\Icons\\...",         -- the picture for looks with a round portrait
--       is = "vendor",                                -- UI.Window's `is`
--       width, height, least = { w, h },              -- default and smallest size (Shy.Talk.WIN's if nil)
--       flow = function() end,                        -- the window was resized
--       close = function() end,                       -- its × was clicked: end the interaction
--   })
--   desk.box, desk.shell, desk.driver
--   desk:Meet(unit, visit) -> role, place   -- fills in the header: the unit's name, and its role or else the zone. Call it
--                                           -- on each draw. visit: a table for this visit; the role is kept in visit.role
--
-- The opening animation. Set these on the desk:
--   desk.Pieces = function(list) return list end          -- frames that fade in one line after another. piece.line: 0 is
--                                                         -- first. `list` is empty and reused each frame: fill it
--   desk.Firsts = function(list) return list end          -- frames that fade in with line 0. One with .off, or with .dims
--                                                         -- while disabled, only fades to 0.4
--   desk.risers = { { frame, parent, x, y }, ... }        -- frames that slide up to (x, y) from the parent's TOPLEFT
--   desk.Draw = function() end                            -- lays the window out; runs at each size of a glide
--   desk.First = function() return control end            -- where the gamepad starts (optional; else the first control
--                                                         -- in the window)
--   desk:Begin(unit)   -- call when Blizzard's window shows. If a dialog was open (Shy.Talk.Yield), the window starts at
--                      -- its place and size and glides to the window's. Otherwise it fades in
--   desk:Motion()      -- applies the animation's current alphas and offsets. Call after each draw
--   desk:Rest()        -- ends the animation. Call when the visit ends or the module turns off
local Desk = {}
Desk.__index = Desk
-- In seconds, except rise. fade: the window, when no dialog was open. cascade: one piece's fade. stagger: the delay
-- between lines, and most: the longest delay. rise: how far the risers move. glide: the move from the dialog's place.
Shop.MOVE = { fade = UI.MOTION.fade, cascade = 0.2, stagger = 0.025, most = 0.3, rise = 8, glide = 0.24 }
local MOVE = Shop.MOVE

local function Ease(k)
	k = math.max(0, math.min(1, k))
	return 1 - (1 - k) ^ 3
end

function Shop.Desk(def)
	local WIN = Shy.Talk.WIN
	local frame = def.frame()
	local least = def.least or WIN.least
	local desk = setmetatable({ def = def }, Desk)
	local box = UI.Window({
		id = def.id, title = def.title, width = def.width or WIN.w, height = def.height or WIN.h, portrait = def.portrait,
		is = def.is,
		point = { "TOPLEFT", "TOPLEFT", 16, -116 },
		shown = function() return def.on() == true end,
		-- There is no back button: C_PlayerInteractionManager.ReopenInteraction is blocked for addons.
		-- The × presses Blizzard's close button securely. Closing from addon code would run Blizzard's close handler
		-- tainted, gamepad state included, and the gamepad's buttons could stay bound with no window open.
		head = { size = "window", title = " ",
			close = { press = frame.CloseButton, name = "ShyDeskClose" .. (tostring(def.id or ""):gsub("%W", "")) } },
		hang = true,
		grip = { flow = function() if def.flow then def.flow() end end, min = { least[1], least[2] } },
		onClose = function()
			if def.on() and frame:IsShown() then def.close() end
		end,
	})
	UI.WindowIn(box, frame)
	desk.box = box
	-- Where the gamepad goes when a window on top closes and focus returns here.
	UI.PadFirst(box, function() return desk.First and desk.First() or nil end)
	desk.driver = CreateFrame("Frame", nil, box)
	desk.shell = Shy.Talk.Shell(box)
	desk.shell:Sign(nil, nil, def.glyph)
	local function Step()
		local now = desk.motion
		local t = now.t
		if now.fresh then box:SetAlpha(Ease(t / MOVE.fade)) end
		if now.from then
			desk:Glide(Ease(t / MOVE.glide))
			if now.sized and desk.Draw then desk.Draw() end   -- the size changed
		end
		if t >= MOVE.most + MOVE.cascade and t >= MOVE.glide then desk:Rest() else desk:Motion() end
	end
	desk.Tick = Shy.Clocked("shop: a window opening", function(_, elapsed)
		local now = desk.motion
		if not now then return desk:Rest() end
		now.t = now.t + elapsed
		def.try(Step)
	end)
	return desk
end

function Desk:Meet(unit, visit)
	local shell, title = self.shell, self.box.head.title
	local name = UnitName(unit)
	if issecretvalue(name) or name then title:SetText(name) else title:SetText("") end
	if not visit.role then
		local who = shell:Who(unit)   -- "" until the tooltip data has loaded
		if who ~= "" then visit.role = who end
	end
	local role, place = visit.role or "", GetMinimapZoneText() or ""
	shell.role:SetText(role ~= "" and role or place)
	return role, place
end

-- A piece's full alpha: 0.4 when it can't be clicked.
local function Dim(piece)
	return (piece.off or piece.dimmed or (piece.dims and not piece:IsEnabled())) and 0.4 or 1
end
local NONE = {}

-- Calls desk.Pieces or desk.Firsts with a list that's emptied and reused, so the animation makes no garbage. The callback
-- may return another list.
local function Listed(desk, fn, key)
	if not fn then return NONE end
	local list = desk[key]
	if not list then
		list = {}
		desk[key] = list
	end
	for i = #list, 1, -1 do list[i] = nil end
	return fn(list) or NONE
end

function Desk:Motion()
	local t = self.motion and self.motion.t
	for _, piece in ipairs(Listed(self, self.Pieces, "piecesList")) do
		piece:SetAlpha(Dim(piece) * (t and Ease((t - math.min((piece.line or 0) * MOVE.stagger, MOVE.most)) / MOVE.cascade) or 1))
	end
	local lift = t and -MOVE.rise * (1 - Ease(t / (MOVE.most + MOVE.cascade))) or 0
	for _, riser in ipairs(self.risers or NONE) do
		riser[1]:ClearAllPoints()
		riser[1]:SetPoint("TOPLEFT", riser[2], "TOPLEFT", riser[3] or 0, (riser[4] or 0) + lift)
	end
	local first = t and Ease(t / MOVE.cascade) or 1
	for _, piece in ipairs(Listed(self, self.Firsts, "firstsList")) do piece:SetAlpha(Dim(piece) * first) end
end

function Desk:Rest()
	local glided = self.motion and self.motion.from
	self.motion = nil
	self.driver:SetScript("OnUpdate", nil)
	self.box:SetAlpha(1)
	if glided then Shy.HUD.Apply(self.box) end   -- back to its saved points and size
	self:Motion()
end

-- Places the window between the dialog's place (k = 0) and its final place (k = 1).
function Desk:Glide(k)
	local m, box = self.motion, self.box
	-- Combat started mid-glide: a protected window stays put, and HUD.Apply places it after combat.
	if InCombatLockdown() and box:IsProtected() then return end
	local a, b, s = m.from, m.to, m.scale
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (a[1] + (b[1] - a[1]) * k) / s, (a[2] + (b[2] - a[2]) * k) / s)
	if m.sized then box:SetSize((a[3] + (b[3] - a[3]) * k) / s, (a[4] + (b[4] - a[4]) * k) / s) end
end

function Desk:Begin(unit)
	local box = self.box
	if self.motion then self:Rest() end
	local left, top, wide, tall = Shy.Talk.Yield()
	local m = { t = 0, fresh = left == nil }
	self.motion = m
	-- The secure × makes the window protected, so it can't move in combat. It fades in instead of gliding.
	if left and InCombatLockdown() and box:IsProtected() then left, m.fresh = nil, true end
	if left then
		local s = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local l, t, w, h = box:GetLeft(), box:GetTop(), box:GetWidth(), box:GetHeight()
		local known = true
		for _, n in ipairs({ l or false, t or false, w or false, h or false, s or false }) do
			if issecretvalue(n) or type(n) ~= "number" then known = false end
		end
		if known then
			l, t, w, h = l * s, t * s, w * s, h * s
			local sized = math.abs(w - wide) > 0.5 or math.abs(h - tall) > 0.5
			if sized or math.abs(l - left) > 0.5 or math.abs(t - top) > 0.5 then
				m.from, m.to, m.scale, m.sized = { left, top, wide, tall }, { l, t, w, h }, s, sized
				self:Glide(0)
			end
		end
	end
	box:SetAlpha(m.fresh and 0 or 1)
	UI.WindowPortrait(box, unit or false)
	self.shell:Head(unit)
	self.driver:SetScript("OnUpdate", self.Tick)
	-- The client's gamepad navigation focuses Blizzard's window. Send it to desk.First, else to the first control in
	-- our window, never the ×.
	local x = box.head and box.head.close
	if type(x) == "table" and x.GetObjectType then UI.PadSkip(x, true) end
	UI.PadAim(self.def.frame(), function() return (self.First and self.First()) or UI.PadStart(box) end)
end
