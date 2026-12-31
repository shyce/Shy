-- Shy.UI's buttons and controls: UI.KeyPress, UI.ButtonFace, UI.Button, UI.Twice, UI.Checkbox, UI.CheckWear, UI.Slider,
-- UI.SliderSays, UI.Press, UI.PadOwn, UI.PadMouse, UI.LetGo. The art and painting of button faces is in Keys.lua.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.floor, math.max, math.min
local AttachHelp, EaseBlend, Fade, Held, IsEnabled = P.AttachHelp, P.EaseBlend, P.Fade, P.Held, P.IsEnabled
local KEY, KeySliced, SetDimmed, Sound, ToneBorder = P.KEY, P.KeySliced, P.SetDimmed, P.Sound, P.ToneBorder
local ToneFill, WashVertex, keyed = P.ToneFill, P.WashVertex, P.keyed

-- Gamepad: the game's navigation simulates a mouse press, which doesn't count as a real one. Anything needing a real
-- click (buying a lesson, an auction search) silently fails. It calls OnSmartNavClick first if there is one, so our
-- buttons click themselves there, inside the real A press. Secure buttons can't: Click from addon code is blocked.
--   UI.PadOwn(control, press)   the same for any other control. A runs press(control), or its OnClick, or its
--                               OnMouseDown and OnMouseUp. Does nothing on a secure control. Returns the control.
--   UI.LetGo(control)           for OnMouseUp: true if the press should count. The mouse is still over the control, or
--                               the gamepad is on it.
local function KeyLookNow(self) P.KeyLook(self, true) end
local owned = setmetatable({}, { __mode = "k" })
local function PadPress(self)
	if not (self:IsVisible() and not self.dimmed) then return end
	local press = owned[self]
	if press then
		press(self)
	elseif self.Click and self:GetScript("OnClick") then
		self:Click("LeftButton")
	else
		local down, up = self:GetScript("OnMouseDown"), self:GetScript("OnMouseUp")
		if down then down(self, "LeftButton") end
		if up then up(self, "LeftButton") end
	end
end
function UI.LetGo(control)
	return control:IsMouseOver() or (UI.PadOn() and UI.PadAt() == control)
end
local function NavClick(self) PadPress(self) end
function UI.PadOwn(f, press)
	if f.IsProtected and f:IsProtected() then return f end
	owned[f] = press
	f.OnSmartNavClick = NavClick
	return f
end
-- UI.PadMouse(frame, a, x): for a frame that acts in OnMouseUp(self, button). A runs it with the left button and X with
-- the right. a and x are their footer labels: a string, or function(at, frame) returning one, or false to hide it.
-- With x nil, X does nothing.
local function MouseUp(f, button)
	local up = f:GetScript("OnMouseUp")
	if up then up(f, button) end
end
local function LeftUp(f) MouseUp(f, "LeftButton") end
local function RightUp(_, f) MouseUp(f, "RightButton") end
function UI.PadMouse(f, a, x)
	UI.PadOwn(f, LeftUp)
	if a ~= nil then UI.PadAction(f, "A", { text = a }) end
	if x ~= nil then UI.PadAction(f, "X", { text = x, run = RightUp }) end
	return f
end

-- UI.KeyPress(button, opts): gives a button you made our raised look and its hover, pressed and on states. UI.Press
-- does the same for a flat button. opts:
--   fill     C.bgHot by default. C.fill for the main button.
--   tone     a color for the whole button when it means something (SetTone)
--   words    the font string to color      glyphs = { texture, ... }   to tint
--   sink     { region, ... } that move down a unit while pressed
--   plain    true if the button isn't secure, to skip checking
-- Methods it adds:
--   b:SetOn(on)                 -- for a choice: lit while on. A look can draw an unchosen one differently.
--   b:SetOpen(open)             -- lit while its menu is open
--   b:SetMouse(over, down)      -- hover and press, for a button covered by a frame that takes the mouse
--   b:SetPrimary(on)
--   b:SetTone(color or nil)     -- colors the whole button (gold for a merchant)
--   b:SetMark(color or nil)     -- colors only its text and glyphs
--   b:SetBare(on)               -- shows the background only while hovered, on or pressed
--   b:SetRest(color)            -- its glyphs' color when idle (C.dim by default)
function UI.KeyPress(b, opts)
	opts = opts or {}
	UI.Keyed(b)
	local s = { fill = opts.fill or C.bgHot, rim = C.border, tone = opts.tone, words = opts.words,
		glyphs = opts.glyphs or {}, sink = opts.sink or {}, step = 0, on = false, blend = { hov = 0, press = 0 }, _btn = b }
	s.wash = KeySliced(b, UI.KEY_FACE, "ARTWORK", 1)
	Theme.Tint(s.wash, Theme.AccentSolid)
	s.wash:SetAlpha(0)
	b.shyButton, b.shyPress, b.shyFill, b.shyWash = s, s, s.fill, s.wash
	if opts.plain or not b:IsProtected() then b.OnSmartNavClick = NavClick end
	b:HookScript("OnEnter", function(self) s.over = true; P.KeyLook(self) end)
	b:HookScript("OnLeave", function(self) s.over = false; P.KeyLook(self) end)
	b:HookScript("OnMouseDown", function(self) s.down = true; P.KeyLook(self) end)
	b:HookScript("OnMouseUp", function(self) s.down = false; P.KeyLook(self) end)
	-- Hiding a hovered or pressed button sends no OnLeave or OnMouseUp. It's repainted when it shows again.
	b:HookScript("OnHide", function(self)
		s.over, s.down = false, false
		EaseBlend(s, "hov", 0, true)
		EaseBlend(s, "press", 0, true)
		s.unseen = true
	end)
	b:HookScript("OnEnable", function(self) P.KeyLook(self, true) end)
	b:HookScript("OnDisable", function(self) P.KeyLook(self, true) end)
	-- The art is sized for the scale it shows at, which can change while hidden.
	b:HookScript("OnShow", function(self)
		KEY.ArtFit(self)
		if s.unseen then
			s.unseen = false
			P.KeyLook(self, true)
		end
	end)
	-- These skip repainting when nothing changed, because a repaint makes the button flash.
	-- s.toggle marks it as a choice, so even SetOn(false) can change how it looks the first time.
	function b:SetOn(on)
		on = on == true
		if s.toggle and s.on == on then return end
		s.on, s.toggle = on, true
		P.KeyLook(self)
	end
	function b:SetOpen(open)
		open = open == true
		if s.on == open then return end
		s.on = open
		P.KeyLook(self)
	end
	function b:SetMouse(over, down)
		s.over, s.down = over == true, down == true
		P.KeyLook(self)
	end
	function b:SetPrimary(on)
		local fill = on and C.fill or C.bgHot
		if s.fill == fill then return end
		UI.SetFill(self, fill)
	end
	function b:SetTone(c)
		s.tone = c
		P.KeyLook(self)
	end
	function b:SetMark(c)
		s.mark = c
		P.KeyLook(self)
	end
	function b:SetBare(on)
		s.bare = on == true
		P.KeyLook(self, true)
	end
	function b:SetRest(c)
		s.rest = c
		P.KeyLook(self, true)
	end
	keyed[b] = KeyLookNow
	P.KeyLook(b, true)
	return b
end

-- UI.KeyPress for a button with centered text. Creates b.text unless the button already has one. `plain` as in
-- UI.KeyPress.
function UI.ButtonFace(b, text, fill, plain)
	if not b.text then
		b.text = UI.Text(b, text, UI.TYPE.label, true)
		b.text:SetPoint("CENTER")
	end
	return UI.KeyPress(b, { fill = fill, words = b.text, sink = { b.text }, plain = plain })
end

local function ButtonEnter(self)
	if (self.dimmed or not self:IsEnabled()) and self.why then UI.Tip(self, self.text:GetText(), self.why, { side = "RIGHT" }) end
end
local function ButtonLeave(self)
	if self.why then UI.TipHide(self) end
end
local ButtonClick = Shy.Clocked("ui: a button clicked", function(self)
	if self.dimmed then return end
	Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
	if self.shyOnClick then self.shyOnClick(self) end
end)
local function ButtonIsUsable(self)
	return not self.dimmed
end
local function ButtonSetUsable(self, on, why)
	on = on and true or false
	self.why = (not on and why) or nil
	local was = not self.dimmed
	self.dimmed = not on
	KEY.Fade(self, self.shyKeyMake or UI.KeyMake(Theme.Look()))
	if was ~= on then P.KeyLook(self, true) end
end

-- Gives another button of the kit, like one from UI.GlyphButton, the SetUsable and IsUsable of UI.Button.
function UI.Usable(b)
	b.IsUsable, b.SetUsable, b.shyFades = ButtonIsUsable, ButtonSetUsable, true
	return b
end

-- A plain text button. Adds:
--   b:SetUsable(on, why)   dims it and ignores clicks. `why` shows as its tooltip while dimmed.
--   b:IsUsable()
--   b:SetLabel(text)       cuts the text to the button's width
function UI.Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width or 120, 24)
	b.shyOnClick = onClick
	-- Set before UI.ButtonFace, which hooks these scripts.
	b:SetScript("OnEnter", ButtonEnter)
	b:SetScript("OnLeave", ButtonLeave)
	b:SetScript("OnClick", ButtonClick)
	UI.ButtonFace(b, text, nil, true)
	b.shyFades = true
	-- Uses b.dimmed instead of the game's Enable, Disable and SetEnabled, and leaves IsEnabled alone. The game's gamepad
	-- navigation calls IsEnabled and hooks OnEnable and OnDisable, so either would taint it.
	b.IsUsable = ButtonIsUsable
	b.SetUsable = ButtonSetUsable
	function b:SetLabel(text)
		text = text or ""
		local wide = self:GetWidth() - 12
		if self.shyLabel == text and self.shyLabelWide == wide and self.text:GetText() == text then return end
		self.shyLabel, self.shyLabelWide = text, wide
		self.text:SetText(text)
		self.text:SetWidth(wide)
		self.text:SetWordWrap(false)
		self.text:SetJustifyH("CENTER")
	end
	b:HookScript("OnSizeChanged", function(self)
		if self.shyLabel then self:SetLabel(self.shyLabel) end
	end)
	-- A new font can be wider. The button keeps its width.
	UI.KeyWords(b, function(self)
		local room = self:GetWidth() - 12
		local wide = self.text:GetStringWidth()
		if issecretvalue(wide) or issecretvalue(room) or not wide or wide <= room then return end
		self:SetLabel(self.text:GetText())
	end)
	return b
end

-- Makes a button ask first: one click shows "Sure?" for 4 seconds, a second click in that time runs fn(button).
-- Replaces its OnClick. Needs button.text. If the text changes to something else meanwhile (another mail's price), the
-- next click asks again.
function UI.Twice(button, fn)
	local asking = 0   -- when the question runs out
	-- Puts the text and width back. Leaves the text alone if it was changed meanwhile.
	local function Settle(self)
		if self.sure and self.text:GetText() == "Sure?" then self.text:SetText(self.sure) end
		self.sure = nil
		if self.wasWide then
			self:SetWidth(self.wasWide)
			self.wasWide = nil
		end
	end
	button:SetScript("OnClick", function(self)
		if self.dimmed or not self:IsEnabled() then return end
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		local says = self.text:GetText()
		if GetTime() < asking and (says == "Sure?" or says == self.sure) then
			asking = 0
			Settle(self)
			fn(self)
			return
		end
		Settle(self)
		self.sure = self.text:GetText()
		asking = GetTime() + 4
		self.text:SetText("Sure?")
		-- Widens a narrow button (an "x") to fit "Sure?", also if the font changes meanwhile.
		local function Hold(b)
			if GetTime() >= asking then return end
			local need = b.text:GetStringWidth() + 12
			if need > b:GetWidth() then
				b.wasWide = b.wasWide or b:GetWidth()
				b:SetWidth(need)
			end
		end
		Hold(self)
		UI.KeyWords(self, Hold, "sure")
		C_Timer.After(4, function()
			if GetTime() >= asking then Settle(self) end
		end)
	end)
end

-- Checkbox

-- Creates or updates a look's check box art on `box` (UI.LookCheck). Shrinks it to fit a small box but never
-- enlarges it.
local function CheckArt(box, art, size)
	local own = box.shyCheck
	if not own then
		own = { box = box:CreateTexture(nil, "ARTWORK", nil, 2), lit = box:CreateTexture(nil, "ARTWORK", nil, 3),
			tick = box:CreateTexture(nil, "OVERLAY", nil, 1) }
		own.lit:SetBlendMode("ADD")
		box.shyCheck = own
	end
	if own.art ~= art then
		own.art, own.ticked = art, nil
		local k = min(1, size / art.BOX)
		for _, t in ipairs({ own.box, own.lit, own.tick }) do
			t:ClearAllPoints()
			t:SetPoint("CENTER")
			t:SetSize(art.W * k, art.H * k)
		end
		art.Put(own.box, "box")
		art.Put(own.lit, "box")
	end
	return own
end

-- Draws the look's check box on `box`, if it has one: ticked (`on`), hovered (`hot`), disabled (`off`). Returns
-- true if it did, and then the caller hides the default art. Returns false, and hides this art, if the look has none.
function UI.CheckWear(box, size, on, hot, off)
	local art = UI.LookCheck()
	local own = art and CheckArt(box, art, size) or box.shyCheck
	if not own then return false end
	if not art then
		if own.shown then
			own.shown = false
			own.box:Hide()
			own.lit:Hide()
			own.tick:Hide()
		end
		return false
	end
	if not own.shown then
		own.shown = true
		own.box:Show()
	end
	own.lit:SetShown(hot == true)
	local piece = off and "off" or "tick"
	if own.ticked ~= piece then
		own.ticked = piece
		art.Put(own.tick, piece)
	end
	own.tick:SetShown(on == true)
	return true
end

-- opts.box: the box's size (18). opts.size: the label's font size. Empty until the first Refresh.
function UI.Checkbox(parent, label, get, set, opts)
	local size = opts and opts.box or 18
	local gap = size < 18 and 6 or 8
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(size + 2)
	local box = CreateFrame("Frame", nil, b)
	box:SetSize(size, size)
	box:SetPoint("LEFT")
	UI.Keyed(box, UI.KEY_WELL)
	local wash = KeySliced(box, UI.KEY_FACE, "ARTWORK", 1)
	Theme.Tint(wash, Theme.AccentSolid)
	wash:SetAlpha(0)
	wash.shyTintBeforeFade = WashVertex
	local check = box:CreateTexture(nil, "OVERLAY")
	UI.Mipped(check, Shy.MEDIA .. "GlyphCheck")
	check:SetSize(size - 4, size - 4)
	check:SetPoint("CENTER")
	Theme.Tint(check, C.onFill)
	b.check = check
	b.text = UI.Text(b, label, opts and opts.size)
	b.text:SetPoint("LEFT", box, "RIGHT", gap, 0)
	b:SetWidth(size + gap + b.text:GetStringWidth())
	UI.KeyWords(b, function(self) self:SetWidth(size + gap + self.text:GetStringWidth()) end)

	local over, on = false, false
	local worn   -- whether the look's check box is showing
	local function Look(now)
		-- Hidden: painted when it next shows.
		if now and Shy.WhenSeen(b, b, KEY.Repaint) then return end
		local hot = over and not b.dimmed
		local wears = UI.CheckWear(box, size, on, hot, b.dimmed)
		if worn ~= wears then
			worn = wears
			box.fill:SetShown(not wears)
			box.edge:SetShown(not wears)
			wash:SetShown(not wears)
			if wears then
				box.gloss:Hide()
				box.light:Hide()
				check:Hide()
			end
		end
		if wears then return end
		Theme.Tint(box.fill, on and ToneFill(C.fill) or Held(C.bg), 1)
		Theme.Tint(box.edge, (on or hot) and C.hot or ToneBorder(Theme.skin.metal))
		box.gloss:SetAlpha(on and 0.18 or 0.08)
		box.gloss:SetShown(UI.LookGloss())
		box.light:SetAlpha(0.9)
		box.light:SetShown(on)
		-- Tinting also sets alpha, so put the wash's alpha back for Fade to start from.
		if hot then
			local a = wash:GetAlpha()
			WashVertex(wash)
			wash:SetAlpha(a)
		end
		Fade(wash, hot and (on and 0.1 or 0.16) or 0, now)
		-- Don't fade the check in from alpha 0: the game wouldn't draw it until something else redrew the box.
		Theme.Tint(check, C.onFill, 1)
		check:SetShown(on)
	end
	-- A change of state shows at once. Only hover fades.
	function b:Refresh()
		on = get() == true
		SetDimmed(self, not IsEnabled(opts))
		Look(true)
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		set(not get())
		Sound(get() and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
		self:Refresh()
	end)
	b:SetScript("OnEnter", function()
		over = true
		Look()
	end)
	b:SetScript("OnLeave", function()
		over = false
		Look()
	end)
	AttachHelp(b, label, opts)
	keyed[b] = function() Look(true) end
	Look(true)
	return b
end

-- Slider

-- All in units:
local SLIDER = {
	trackH = 8,      -- the groove's height
	fillH = 6,       -- the fill's, inside it
	knob = 18,       -- the knob's width
	knobArt = 26,    -- its texture, shadow included
	dot = 8,         -- the dot on the knob
	halo = 44,       -- the glow around it
	fillMask = 512,  -- the width of the mask that rounds the fill's left end, at least. It hides what it doesn't cover
	says = 52,       -- a bare slider's value column, at least
	gap = 10,        -- between that value and the groove
	text = UI.TYPE.label,
	walk = 8,        -- UI.SliderSays measures every value up to this many steps
}

-- UI.SliderSays(minV, maxV, step, format, also) -> the width a bare slider's value column needs, gap included.
-- With few steps it measures every value. With more, only the two at each end, so pass `also` if the widest one is
-- somewhere else (a word shown for 0 in the middle). Call it again when the font changes (SHY_FONT).
do
	local ruler
	local shapes = {}   -- text with every digit as 0 -> its width, so few strings are ever measured
	local function Wide(format, v)
		local shape = tostring(format and format(v) or v):gsub("%d", "0")
		local wide = shapes[shape]
		if not wide then
			if not ruler then
				ruler = UI.Text(CreateFrame("Frame"), "", SLIDER.text, true)
				ruler:GetParent():Hide()
			end
			ruler:SetText(shape)
			wide = ruler:GetUnboundedStringWidth() or 0
			shapes[shape] = wide
		end
		return wide
	end
	function UI.SliderSays(minV, maxV, step, format, also)
		local steps = floor((maxV - minV) / step + 0.5)
		local most = 0
		if steps <= SLIDER.walk then
			for i = 0, steps do most = max(most, Wide(format, i * step + minV)) end
		else
			most = max(Wide(format, minV), Wide(format, step + minV), Wide(format, (steps - 1) * step + minV), Wide(format, steps * step + minV))
			if also then most = max(most, Wide(format, also)) end
		end
		return max(SLIDER.says, math.ceil(most) + SLIDER.gap)
	end
	Shy:On("SHY_FONT", function() wipe(shapes) end)
end

-- set(value) runs at every step of a drag. opts:
--   format(value) -> text
--   color     a color table or function, instead of the accent. Read again on every Refresh.
--   settle(value)   runs when the knob is released, and after a wheel step. Use it for a value that resizes or moves
--             something on screen, which would jump around during the drag: `set` only stores the value, `get` returns
--             the stored one, and `settle` applies it.
--   bare      no label and one line tall, for a row that already has a label. The value goes on the left.
--   says      the bare value column's width (UI.SliderSays by default). widest: passed to it as `also`.
--   wheel     true: the mouse wheel moves the slider. Otherwise it scrolls the page.
-- f:SetSays(wide) changes the value column's width, and f:SetRange(lo, hi, step) the range without calling set.
function UI.Slider(parent, label, minV, maxV, step, get, set, opts)
	opts = opts or {}
	local width = opts.width or 260
	local fmt = opts.format or function(v) return tostring(v) end

	local f = CreateFrame("Frame", nil, parent)
	local bare = opts.bare
	local says = bare and (opts.says or UI.SliderSays(minV, maxV, step, opts.format, opts.widest)) or 0
	f:SetSize(width, bare and SLIDER.knob or 38)
	f.label = UI.Text(f, label)
	f.label:SetPoint("TOPLEFT")
	f.label:SetShown(not bare)
	f.value = UI.Text(f, "", SLIDER.text, true, C.head)
	if bare then
		f.value:SetPoint("RIGHT", f, "LEFT", says - SLIDER.gap, 0)
		f.value:SetJustifyH("RIGHT")
		width = width - says
		-- The groove keeps its width, so the frame's changes.
		function f:SetSays(wide)
			if wide == says then return end
			says = wide
			self:SetWidth(width + says)
			self.value:SetPoint("RIGHT", self, "LEFT", says - SLIDER.gap, 0)
		end
	else
		f.value:SetPoint("TOPRIGHT")
	end

	local s = CreateFrame("Slider", nil, f)
	if bare then s:SetPoint("RIGHT") else s:SetPoint("BOTTOMLEFT", 0, 1) end
	s:SetSize(width, SLIDER.knob)
	s:SetOrientation("HORIZONTAL")
	s:SetMinMaxValues(minV, maxV)
	s:SetValueStep(step)
	s:SetObeyStepOnDrag(true)
	f.slider = s

	-- The groove, with round ends.
	local track = CreateFrame("Frame", nil, s)
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	track:SetHeight(SLIDER.trackH)
	local cap = SLIDER.trackH / 2
	local function Groove(l, r)
		local t = track:CreateTexture(nil, "BACKGROUND")
		UI.Mipped(t, Shy.MEDIA .. "SliderTrack")
		t:SetTexCoord(l, r, 0, 1)
		Theme.Tint(t, Theme.skin.inset, 1)
		return t
	end
	local left, right, middle = Groove(0, 0.25), Groove(0.75, 1), Groove(0.25, 0.75)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(cap)
	right:SetPoint("TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	right:SetWidth(cap)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")

	-- The fill is always full width. `clip` cuts it off under the middle of the knob.
	local inset = (SLIDER.trackH - SLIDER.fillH) / 2
	local clip = CreateFrame("Frame", nil, track)
	clip:SetPoint("TOPLEFT", inset, -inset)
	clip:SetPoint("BOTTOMLEFT", inset, inset)
	clip:SetClipsChildren(true)
	local fill = clip:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT")
	fill:SetPoint("BOTTOMLEFT")
	fill:SetWidth(width - 2 * inset)
	Shy.Skin.Hatch(fill)
	Theme.Tint(fill, Theme.Accent, 1)
	local round = clip:CreateMaskTexture()
	UI.Mipped(round, Shy.MEDIA .. "SliderMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	round:SetSize(max(SLIDER.fillMask, width - 2 * inset), SLIDER.fillH)
	round:SetPoint("LEFT", fill, "LEFT")
	fill:AddMaskTexture(round)

	-- The game moves an invisible thumb. The knob, its glow and its dot are anchored to it, above the groove.
	local thumb = s:CreateTexture(nil, "OVERLAY")
	thumb:SetSize(SLIDER.knob, SLIDER.knob)
	thumb:SetColorTexture(1, 1, 1, 0)
	s:SetThumbTexture(thumb)
	local over = CreateFrame("Frame", nil, s)
	over:SetAllPoints()
	over:SetFrameLevel(track:GetFrameLevel() + 2)
	local function Piece(file, size, layer)
		local t = over:CreateTexture(nil, layer)
		UI.Mipped(t, Shy.MEDIA .. file)
		t:SetSize(size, size)
		t:SetPoint("CENTER", thumb, "CENTER")
		return t
	end
	local halo = Piece("Glow", SLIDER.halo, "BACKGROUND")
	Theme.Tint(halo, Theme.Accent, 1)
	halo:SetAlpha(0)
	local knob = Piece("SliderKnob", SLIDER.knobArt, "ARTWORK")
	Theme.Tint(knob, Theme.skin.metal, 1)
	local dot = Piece("SliderDot", SLIDER.dot, "OVERLAY")
	Theme.Tint(dot, Theme.Accent, 1)
	f.knob, f.dot, f.halo = knob, dot, halo

	local function Snap(v) return floor((v - minV) / step + 0.5) * step + minV end
	local function Show(v)
		f.value:SetText(fmt(v))
		local share = maxV > minV and (v - minV) / (maxV - minV) or 0
		clip:SetWidth(max(1, SLIDER.knob / 2 - inset + share * (width - SLIDER.knob)))
	end
	local hovered, held = false, false
	local function Look()
		local lit = (hovered or held) and not f.dimmed
		Theme.Tint(knob, lit and Theme.skin.lit or Theme.skin.metal, 1)
		halo:SetAlpha(not lit and 0 or (held and 0.7 or 0.45))
	end

	s:SetScript("OnValueChanged", function(_, v)
		v = Snap(v)
		Show(v)
		if not f.refreshing and not f.dimmed and v ~= get() then
			set(v)
		end
	end)
	-- Setting OnMouseWheel at all takes the wheel from the page behind.
	if opts.wheel == true then
		s:SetScript("OnMouseWheel", function(self, delta)
			if f.dimmed then return end
			self:SetValue(min(maxV, max(minV, get() + delta * step)))
			if opts.settle then opts.settle(Snap(self:GetValue())) end
		end)
	end
	s:EnableMouseWheel(opts.wheel == true)
	s:SetScript("OnEnter", function() hovered = true; Look() end)
	s:SetScript("OnLeave", function() hovered = false; Look() end)
	-- OnMouseUp doesn't always come when the mouse is released off the slider, so GLOBAL_MOUSE_UP ends a drag too.
	-- `settled` keeps opts.settle from running twice when both come.
	local settled = false
	local function Let(self)
		self:UnregisterEvent("GLOBAL_MOUSE_UP")
		held = false
		Look()
	end
	local function Settle(self)
		if opts.settle and not f.dimmed then opts.settle(Snap(self:GetValue())) end
	end
	s:SetScript("OnMouseDown", function(self)
		held, settled = true, false
		if opts.settle then self:RegisterEvent("GLOBAL_MOUSE_UP") end
		Look()
	end)
	s:SetScript("OnMouseUp", function(self)
		Let(self)
		if settled then
			settled = false
			return
		end
		Settle(self)
	end)
	s:SetScript("OnEvent", function(self)
		if not held then return end
		Let(self)
		settled = true
		Settle(self)
	end)
	-- Hidden during a drag: the value isn't applied.
	s:SetScript("OnHide", function(self)
		if held then Let(self) end
	end)

	-- Always followed by Look, which puts the glow's alpha back after the tint.
	local function Color()
		if not opts.color then return end
		Theme.Tint(fill, opts.color, 1)
		Theme.Tint(halo, opts.color, 1)
		Theme.Tint(dot, opts.color, 1)
	end
	Color()
	Look()

	function f:SetRange(lo, hi, st)
		st = st or 1
		if lo == minV and hi == maxV and st == step then return end
		minV, maxV, step = lo, hi, st
		self.refreshing = true
		s:SetMinMaxValues(minV, maxV)
		s:SetValueStep(step)
		local cur = s:GetValue()
		if type(cur) == "number" then
			local clamped = min(maxV, max(minV, Snap(cur)))
			s:SetValue(clamped)
			Show(clamped)
		end
		self.refreshing = false
	end

	function f:Refresh()
		self.refreshing = true
		s:SetValue(get())
		Show(get())
		self.refreshing = false
		SetDimmed(self, not IsEnabled(opts))
		s:EnableMouse(not self.dimmed)
		Color()
		Look()
	end
	AttachHelp(s, label, opts)
	return f
end

-- UI.Press: hover, pressed and on states for a flat button. Hover lightens the fill and shows an accent line down the
-- left edge, a press darkens the fill and shifts the content a unit, and "on" keeps the line and a menu's fill.
--
--   UI.Press(button, opts)   -- opts: fill = resting color (C.bg)
--                            --       bare = true: no background when idle
--                            --       sink = { region, ... }: regions a press shifts. One anchor point each.
--                            --       plain = true: it isn't a secure button
--   button:SetOn(true)       -- SetOpen is the same
--   button:OnLook(state)     -- optional, called on every change: state.over, .down, .on

local function PressLook(b)
	local s = b.shyPress
	local live = not b.dimmed
	-- s.held: its menu is open (MENU.Hold in Menu.lua).
	local over, down = s.over and live, (s.down or s.held) and live
	local plate = not s.bare or over or s.on or down
	b.shyBg:SetShown(plate)
	for _, e in ipairs(b.shyEdges) do e:SetShown(plate) end
	-- C.panel is a menu's fill, so an open menu matches its button.
	if down then
		Theme.Paint(b.shyBg, C.pressed, 1)
	elseif s.on then
		Theme.Paint(b.shyBg, C.panel, 1)
	else
		UI.SetFill(b, over and C.bgHot or s.fill)
	end
	if s.on or over then
		for _, e in ipairs(b.shyEdges) do Theme.Paint(e, Theme.skin.metal, s.on and 0.6 or 0.45) end
	else
		UI.SetBorder(b, C.border)
	end
	s.line:SetShown(s.on or over or false)
	local step = down and 1 or 0
	if step ~= s.step then
		for _, region in ipairs(s.sink) do
			local point, to, toPoint, x, y = region:GetPoint(1)
			region:SetPoint(point, to, toPoint, x + step - s.step, y - step + s.step)
		end
		s.step = step
	end
	if b.OnLook then b:OnLook(s) end
end

function UI.Press(b, opts)
	opts = opts or {}
	local fill = opts.fill or C.bg
	if not b.shyBg then UI.Skin(b, fill) end
	local s = { fill = fill, bare = opts.bare, sink = opts.sink or {}, step = 0, on = false }
	b.shyPress = s
	if opts.plain or not b:IsProtected() then b.OnSmartNavClick = NavClick end
	s.line = b:CreateTexture(nil, "OVERLAY")
	s.line:SetPoint("TOPLEFT", 1, -1)
	s.line:SetPoint("BOTTOMLEFT", 1, 1)
	s.line:SetWidth(2)
	Theme.Paint(s.line, Theme.Accent)
	b:HookScript("OnEnter", function(self) s.over = true; PressLook(self) end)
	b:HookScript("OnLeave", function(self) s.over = false; PressLook(self) end)
	b:HookScript("OnMouseDown", function(self) s.down = true; PressLook(self) end)
	b:HookScript("OnMouseUp", function(self) s.down = false; PressLook(self) end)
	-- Hiding a hovered or pressed button sends no OnLeave or OnMouseUp.
	b:HookScript("OnHide", function(self) s.over, s.down = false, false; PressLook(self) end)
	function b:SetOn(on)
		s.on = on == true
		PressLook(self)
	end
	b.SetOpen = b.SetOn
	PressLook(b)
	return b
end

P.PressLook, P.SLIDER = PressLook, SLIDER
-- Gamepad.lua and Footer.lua compare a control's OnSmartNavClick with this to tell that it's one of ours.
UI.NavClick, P.NavClick = NavClick, NavClick
P.PadPress = PadPress
