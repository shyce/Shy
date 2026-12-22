-- Shy.UI's buttons and the controls made of keys: UI.KeyPress, UI.Button, UI.Checkbox, UI.Slider, UI.Press, UI.PadOwn, UI.PadMouse, UI.LetGo.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.floor, math.max, math.min
local AttachHelp, EaseBlend, Fade, Held, IsEnabled = P.AttachHelp, P.EaseBlend, P.Fade, P.Held, P.IsEnabled
local KEY, KeySliced, SetDimmed, Sound, ToneBorder = P.KEY, P.KeySliced, P.SetDimmed, P.Sound, P.ToneBorder
local ToneFill, WashVertex, keyed = P.ToneFill, P.WashVertex, P.keyed

-- UI.KeyPress: the family's button make and its states on a button of your own making: the plated twin of
-- UI.Press, with its interface (b.shyPress, b:SetOn, b:OnLook(state), sink).
--   UI.KeyPress(button, opts)   -- opts: fill (C.bgHot; C.fill is the primary), tone (a meaning color),
--                               --       words = the font string it inks, glyphs = { texture, ... } it tints,
--                               --       sink = { region, ... } held down a unit by a press,
--                               --       plain = true: a button you made, no secure one (UI.Press takes it too)
--   b:SetOn(on)                 -- lit while on: a choice, made or not (a look may draw an unmade one dark)
--   b:SetOpen(open)             -- lit while its menu is open: no choice is made of it, so shut it is plain again
--   b:SetMouse(over, down)      -- hovered and held through a frame over it that takes the mouse
--   b:SetPrimary(on)   b:SetTone(color or nil)   -- the whole button in a meaning color (a merchant's gold)
--   b:SetMark(color or nil)     -- its words and glyphs alone in a meaning color (bags changed since sorted)
--   b:SetBare(on)               -- the plate only while lit or held (a glyph in a strip)
--   b:SetRest(color)            -- its glyphs' ink at rest (C.dim)
-- The game's gamepad navigation presses a control with a press of its own making (MouseDown, MouseUp), which the
-- game doesn't take for yours: what it allows only from a click (a lesson bought, a search) is refused, unseen. It
-- asks the control first (OnSmartNavClick, SmartNavigation's Click): ours click themselves there, inside the A
-- press, which is yours. Not a secure button (its click from our code would be blocked): the game's press stands.
-- (A button out of use takes no click: the game's Click does nothing on it.)
-- A button that acts on its mouse scripts rather than a click (a header tool: OnMouseUp) gets them as the game's
-- own press would run them: OnMouseDown, then OnMouseUp, with the left button.
-- UI.PadOwn(control, press): the same for a control of your own making that isn't of the family's make (a list's
-- row, a frame that acts on OnMouseUp). A on it is your own press, and runs press(control), or its click where none
-- is given. A frame with no Click of its own needs a press.
-- UI.LetGo(control): a press let go on control lands on it (its OnMouseUp acts): the mouse is still over it, or the
-- gamepad pressed it where the pad stands (the mouse is anywhere then).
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
	if f.IsProtected and f:IsProtected() then return f end   -- (a secure one keeps the game's own press)
	owned[f] = press
	f.OnSmartNavClick = NavClick
	return f
end
-- UI.PadMouse(frame, a, x): a frame that acts on its mouse buttons as they come up (OnMouseUp(self, button): a list's
-- row with a menu on the right): A is its left button, your own press, and X its right one. a and x: their words in
-- the footer (a string, or function(at, frame) -> one; false: not now). x nil: X does nothing here.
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
function UI.KeyPress(b, opts)
	opts = opts or {}
	UI.Keyed(b)
	local s = { fill = opts.fill or C.bgHot, rim = C.border, tone = opts.tone, words = opts.words,
		glyphs = opts.glyphs or {}, sink = opts.sink or {}, step = 0, on = false, blend = { hov = 0, press = 0 }, _btn = b }
	s.wash = KeySliced(b, UI.KEY_FACE, "ARTWORK", 1)
	Theme.Tint(s.wash, Theme.AccentSolid)
	s.wash:SetAlpha(0)
	b.shyButton, b.shyPress, b.shyFill, b.shyWash = s, s, s.fill, s.wash
	-- (opts.plain: a button its maker knows is no secure one, as it made it: not asked, a call saved on each.)
	if opts.plain or not b:IsProtected() then b.OnSmartNavClick = NavClick end
	b:HookScript("OnEnter", function(self) s.over = true; P.KeyLook(self) end)
	b:HookScript("OnLeave", function(self) s.over = false; P.KeyLook(self) end)
	b:HookScript("OnMouseDown", function(self) s.down = true; P.KeyLook(self) end)
	b:HookScript("OnMouseUp", function(self) s.down = false; P.KeyLook(self) end)
	-- Hidden while hovered or held: no OnLeave or OnMouseUp follows, so clear both. The resting look is
	-- painted when it shows again, not while it is out of sight.
	b:HookScript("OnHide", function(self)
		s.over, s.down = false, false
		EaseBlend(s, "hov", 0, true)
		EaseBlend(s, "press", 0, true)
		s.unseen = true
	end)
	b:HookScript("OnEnable", function(self) P.KeyLook(self, true) end)
	b:HookScript("OnDisable", function(self) P.KeyLook(self, true) end)
	-- On show: the look's art is laid for the scale it shows at. A button last painted out of sight (hidden,
	-- or dressed ahead) paints its whole state again, so its face never waits for a hover.
	b:HookScript("OnShow", function(self)
		KEY.ArtFit(self)
		if s.unseen then
			s.unseen = false
			P.KeyLook(self, true)
		end
	end)
	-- (The first call makes it a choice, off as well as on: a look may draw an unchosen one apart from a plain
	-- button. Asked again for what it has, it isn't painted again.)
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
	-- Under the mouse, and held, through a frame standing over it (a game's button that takes its clicks).
	function b:SetMouse(over, down)
		s.over, s.down = over == true, down == true
		P.KeyLook(self)
	end
	-- (Each of these sets only what changes: a button asked again for what it has, as a piece refreshing itself
	-- asks, isn't painted again; painted again it flashes.)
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

-- The make on a button of your own with words in the middle (a secure one: Finish, Reload): b.text made
-- here unless the button has its own. (`plain`: one its maker knows is no secure one: UI.KeyPress's opts.plain.)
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

function UI.Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width or 120, 24)
	b.shyOnClick = onClick
	-- Out of use: the reason, where one was given. (Its own scripts first: the make hooks them.)
	b:SetScript("OnEnter", ButtonEnter)
	b:SetScript("OnLeave", ButtonLeave)
	b:SetScript("OnClick", ButtonClick)
	UI.ButtonFace(b, text, nil, true)
	b.shyFades = true
	-- Soft-disable via b.dimmed instead of calling the engine's Disable/Enable/SetEnabled or overriding IsEnabled:
	-- SmartNavigation calls currentButton:IsEnabled() directly (so overriding IsEnabled taints SmartNavigation) and
	-- hooks OnDisable/OnEnable (so calling SetEnabled taints PromptedBindingFooter -> InputBindingManager).
	b.IsUsable = ButtonIsUsable
	-- In use or not, and when not, why: a hover on the dimmed button says so.
	b.SetUsable = ButtonSetUsable
	-- The words fit the button: cut with an ellipsis past its edges, never spilling.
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
	-- (Sized after its words were set: they take the room it has now. Kept at the old room, words that fit were cut.)
	b:HookScript("OnSizeChanged", function(self)
		if self.shyLabel then self:SetLabel(self.shyLabel) end
	end)
	-- Its width is its place in a row: in a wider font its words are cut to it, never spilling past.
	UI.KeyWords(b, function(self)
		local room = self:GetWidth() - 12
		local wide = self.text:GetStringWidth()
		if issecretvalue(wide) or issecretvalue(room) or not wide or wide <= room then return end
		self:SetLabel(self.text:GetText())
	end)
	return b
end

-- A click that must be meant: the first shows "Sure?" for a few seconds, the second does it.
function UI.Twice(button, fn)
	local asking = 0
	-- Back to the button's own words, and its own width where "Sure?" needed more.
	local function Settle(self)
		if self.sure then self.text:SetText(self.sure) end
		if self.wasWide then
			self:SetWidth(self.wasWide)
			self.wasWide = nil
		end
	end
	button:SetScript("OnClick", function(self)
		if self.dimmed or not self:IsEnabled() then return end
		Sound("IG_MAINMENU_OPTION_CHECKBOX_ON")
		if GetTime() < asking then
			asking = 0
			Settle(self)
			fn(self)
			return
		end
		self.sure = self.text:GetText()
		asking = GetTime() + 4
		self.text:SetText("Sure?")
		-- A narrow button (an "x") grows to hold the word while it asks (and again in another font).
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

-- A keyed box (UI.Keyed), as a button is made. Empty, a sunk well in a steel edge; checked, the accent's deep
-- shade in the hot edge, lit along its top, the check drawn in light. Under the mouse the edge goes hot and
-- the accent washes over the box. opts.box: the box's size (18); opts.size: the label's text size (the
-- default). A smaller box takes a smaller check and gap, for a checkbox on a plate in a corner.
-- (Its edge is the box's own, UI.KEY_WELL: all four sides read, where the buttons' edge has a dark foot.)
-- In a look with a check box of its own (UI.LookCheck) the box wears that art and ours is put away: its box, the
-- box again as light under the mouse, its tick, and its grey tick out of use. Nothing else of it changes.

-- A look's check box on `box`, made once: at the art's own size on a box as large as the art's, smaller on a
-- smaller box, never larger.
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

-- The look's check box on any box that shows a tick, for its state: ticked (`on`), under the mouse (`hot`), out of
-- use (`off`). True while the look has one: the box's own layers are the caller's to put away. False under a look
-- with none, and its art is put away.
--   UI.CheckWear(box, size, on, hot, off) -> worn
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

	-- on: as get() last answered (made empty: it is asked from the first Refresh on).
	local over, on = false, false
	local worn   -- whether it wears the look's own check box now
	local function Look(now)
		-- (out of sight: painted as it shows, in the state it has then)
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
		-- The light along a checked box's top is shown or hidden, as the check is (below).
		box.light:SetAlpha(0.9)
		box.light:SetShown(on)
		-- A tint sets a texture's alpha with its color: the wash is tinted at the alpha it has, and only the
		-- fade moves it.
		if hot then
			local a = wash:GetAlpha()
			WashVertex(wash)
			wash:SetAlpha(a)
		end
		Fade(wash, hot and (on and 0.1 or 0.16) or 0, now)
		-- The check is shown or hidden, always at full strength: the game drew one brought up from clear only
		-- once the box was drawn again (the mouse over it, or any box of its list ticked). (Ticking is a
		-- Refresh: nothing to ease.)
		Theme.Tint(check, C.onFill, 1)
		check:SetShown(on)
	end
	-- What it is set to shows at once: a page coming up is no change to ease in. Only the mouse eases.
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

-- Slider: a rounded groove the whole width, the amount in the bars' fill in the accent running to the
-- knob's middle, and a round steel knob with the accent's dot in it, which lights and glows under the
-- mouse and glows brighter while held. The label at the left, the value at the right.
-- opts.color: a color (or a function giving one) for the fill, the dot and the glow instead of the accent,
-- read again on every Refresh (a color being made, shown as it is dragged).
-- opts.settle(value): called as the knob is let go and after a wheel step. A slider that sizes or lays out a
-- piece of the screen takes its value there, and only remembers it in `set` (with `get` giving that back while
-- the knob is held): a piece laid out again at every step jumps about under the knob, and takes the slider
-- with it where the slider stands by the piece. A slider that only paints (a color, an opacity) stays live.
-- opts.bare: for a row that has the label itself. No label, one line tall: the value at the left in a column
-- opts.says wide (its widest value's: UI.SliderSays, with opts.widest its `also`), the groove the rest of the width.
-- f:SetSays(wide) gives the column another width and keeps the groove's. The wheel scrolls the page the slider
-- stands in, never the slider: opts.wheel = true for one alone on the screen, where nothing scrolls under it.

local SLIDER = {
	trackH = 8,
	fillH = 6,
	knob = 18,  -- the groove, the fill in it, the knob's diameter
	knobArt = 26,
	dot = 8,
	halo = 44,
	fillMask = 512,  -- the pictures' sizes (the knob's holds its shadow)
	says = 52,
	gap = 10,   -- a bare one's value: its column at the least, and from the value to the groove
	text = UI.TYPE.label,
	walk = 8,   -- with this many steps at most, every value is read for its width; with more, those at its ends
}

-- The column a bare slider's value needs: its widest value and the gap to the groove, a short number's at the
-- least. A value is measured by its shape, digits as noughts, once for a font: all the family's sliders are a
-- dozen strings laid out. A slider of a few steps (words, perhaps) is read at every one. A longer one is read at
-- its ends and the step beside each, and at `also` where its widest value stands somewhere else (a word for
-- nought in the middle). The settings' audit holds a list to that.
-- It goes by the font on screen: ask again when that changes (SHY_FONT).
--   UI.SliderSays(minV, maxV, step, format, also) -> width
do
	local ruler
	local shapes = {}   -- a value's shape -> its width in the font on screen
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
		-- (The groove keeps its width and its place at the right: the frame grows or shrinks at its left.)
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

	-- The groove: the slider's whole width, under the label and the value, its ends round.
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

	-- The fill: the bars' fill in the accent, a unit in from the groove's edge, round at its left end and
	-- cut at the knob's middle (the knob covers the cut).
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
	round:SetSize(SLIDER.fillMask, SLIDER.fillH)
	round:SetPoint("LEFT", fill, "LEFT")
	fill:AddMaskTexture(round)

	-- The knob: the slider moves an unseen thumb; the knob, its glow and its dot stand on it, above the groove.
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
	-- The wheel scrolls the page a slider stands in: it steps the slider only where that asks for it (opts.wheel),
	-- and the script is set only then, as setting it takes the wheel from the page.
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
	-- opts.settle(value): the knob let go (or a wheel step), for a value that is taken once it rests: one whose
	-- taking moves the slider itself or lays a piece of the screen out again, which a knob in the hand must not.
	-- The game doesn't always tell a frame the mouse was let go of off it, so the screen's own word ends a hold
	-- too; whichever comes first settles it, once.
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
	-- Hidden in the hand: nothing was let go of, so nothing is taken.
	s:SetScript("OnHide", function(self)
		if held then Let(self) end
	end)

	-- A color of its own (before Look: a tint sets the glow's alpha, Look sets it back).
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

-- UI.Press: hover, pressed and on states for a flat button. Each state has its own channel so none
-- hides another: hover lifts the fill and shows an accent line down the left edge, a press darkens
-- the fill and shifts the content by one unit, and "on" keeps the fill and the line.
--
--   UI.Press(button, opts)   -- opts: fill = resting color (C.bg)
--                            --       bare = true: no background unless hovered or on
--                            --       sink = { region, ... }: regions shifted by a press (one anchor point each)
--   button:SetOn(true)
--   button:OnLook(state)     -- optional callback on every change: state.over, .down, .on

local function PressLook(b)
	local s = b.shyPress
	local live = not b.dimmed
	-- (s.held: held down by its open menu, MENU.Hold.)
	local over, down = s.over and live, (s.down or s.held) and live
	local plate = not s.bare or over or s.on or down
	b.shyBg:SetShown(plate)
	for _, e in ipairs(b.shyEdges) do e:SetShown(plate) end
	-- On: a menu's fill and edge, so an open menu reads as one piece with its button.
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
	if opts.plain or not b:IsProtected() then b.OnSmartNavClick = NavClick end   -- (A is your own press: UI.KeyPress)
	s.line = b:CreateTexture(nil, "OVERLAY")
	s.line:SetPoint("TOPLEFT", 1, -1)
	s.line:SetPoint("BOTTOMLEFT", 1, 1)
	s.line:SetWidth(2)
	Theme.Paint(s.line, Theme.Accent)
	b:HookScript("OnEnter", function(self) s.over = true; PressLook(self) end)
	b:HookScript("OnLeave", function(self) s.over = false; PressLook(self) end)
	b:HookScript("OnMouseDown", function(self) s.down = true; PressLook(self) end)
	b:HookScript("OnMouseUp", function(self) s.down = false; PressLook(self) end)
	-- Hidden while hovered or pressed: no OnLeave or OnMouseUp follows, so clear both.
	b:HookScript("OnHide", function(self) s.over, s.down = false, false; PressLook(self) end)
	function b:SetOn(on)
		s.on = on == true
		PressLook(self)
	end
	b.SetOpen = b.SetOn   -- (a quiet button draws no choice apart: open is on)
	PressLook(b)
	return b
end

-- (For the parts after this one.)
P.PressLook, P.SLIDER = PressLook, SLIDER
UI.NavClick, P.NavClick = NavClick, NavClick   -- (the mark of a button of ours the gamepad's A clicks: UI\Footer.lua binds A to it)
P.PadPress = PadPress   -- (what A does on one: its press, or its click)
