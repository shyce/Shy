-- Shy.UI's menu buttons and pickers: UI.MenuButton, UI.SplitButton, UI.Dropdown, UI.FontPicker, the
-- swatches and the color picker.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, max = Shy.UI, Shy.Theme, Shy.UI.colors, math.max
local AttachHelp, Entries, IsEnabled, SetDimmed = P.AttachHelp, P.Entries, P.IsEnabled, P.SetDimmed

-- UI.MenuButton: a button that opens a UI.Menu and stays on while it is open: plated, a button of the
-- family's make (UI.KeyPress) whose menu opens just under it; else a quiet UI.Press one, its menu joined.
--
--   local b = UI.MenuButton(parent, {
--       items = list or function(button) return list end,   -- as UI.Menu's
--       menu = { ... },      -- UI.Menu's opts
--       plate = true,        -- background always shown (default: only hovered or open)
--       width = 260,         -- fixed width with the caret at the right end (default: fits its text)
--       font = fontObject,   -- default UI.TextFont(12)
--       height = 18, tip = "Choose a character",
--       inset = 9,           -- where its words begin (default 9: clear of the accent line on the left)
--       caretY = -1,         -- the caret's place against the middle of the words' line (default -1, for UI.TextFont)
--       drag = box,          -- it stands on that Shy.HUD box's title bar: pressed and moved a few pixels it
--                            -- drags the window and opens nothing (Shy.HUD.Carry)
--   })
--   b:SetLabel(text, color, most)   -- sizes the button to the text, up to `most`
--   b:SetIcon(file)                 -- a 12 unit glyph before the words (nil: none), counted in its width
--   b:SetChoices(false)             -- nothing to choose: no caret, no mouse
--   b:SetGlyph(file)                -- a glyph and its caret, no words (a settings cog), evenly spaced
--   b:Open()                        -- opens its menu (or closes it, when it is up)

local MENU_ROOM = {
	icon = 12,  -- a menu button's icon, and the room it takes before the words
	pad = 5,
	gap = 3,  -- a glyph-only menu button (SetGlyph): room at each end; glyph to caret
	split = 8,  -- words to caret on a split button: the hairline stands halfway, room either side
}
-- A menu button's measures, for a dropdown of the game's dressed as one (ShySkin's ns.Dropdown, "chooser"): room at
-- each end, the glyph, glyph (or words) to caret, the caret, and the caret's place against the words' middle.
UI.MENU_BUTTON = { pad = MENU_ROOM.pad, glyph = MENU_ROOM.icon, gap = MENU_ROOM.gap, caret = 10, caretY = -1 }

-- A chooser in a look's own art (the look's `drop`, D): the holder on three textures OUT past the button, cut by
-- D.Put, and the arrow button on its right end, D.Arrow's by state. They stand in the plate's place: the key shows
-- none, and the caret is away. Words in the look's ink, D.ROOM short of the right end.
MENU_ROOM.drops = setmetatable({}, { __mode = "k" })
function MENU_ROOM.Drop(b)
	local D = UI.LookSays("drop") or nil
	if b.shyDrop == D then return end
	b.shyDrop, b.shyDropState = D, nil
	local art = b.shyDropArt
	if D and not art then
		art = { b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND") }
		art.arrow = b:CreateTexture(nil, "OVERLAY")
		b.shyDropArt = art
	end
	if D then
		local left, right = D.Put(art)
		local out = D.OUT
		art[1]:ClearAllPoints()
		art[1]:SetPoint("TOPLEFT", b, "TOPLEFT", -out[1], out[2])
		art[1]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -out[1], -out[4])
		art[1]:SetWidth(left)
		art[3]:ClearAllPoints()
		art[3]:SetPoint("TOPRIGHT", b, "TOPRIGHT", out[3], out[2])
		art[3]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", out[3], -out[4])
		art[3]:SetWidth(right)
		art[2]:ClearAllPoints()
		art[2]:SetPoint("TOPLEFT", b, "TOPLEFT", left - out[1], out[2])
		art[2]:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", out[3] - right, -out[4])
		art.arrow:ClearAllPoints()
		art.arrow:SetPoint("RIGHT", b, "RIGHT", D.AT[1], D.AT[2])
		b.text:SetWidth(b:GetWidth() - D.TEXT - D.ROOM)
	else
		b.text:SetWidth(b.shyDropWidth)
	end
	if art then
		for _, t in ipairs(art) do t:SetShown(D ~= nil) end
		art.arrow:SetShown(D ~= nil)
	end
	b.caret:SetShown(D == nil and b.shyChoices ~= false)
	b.shyUnplated = D ~= nil or nil
	P.KeyLook(b, true)
end
-- The arrow for the button's state, and the words' ink: the look's, or its grey out of use. A meaning's color stays.
function MENU_ROOM.DropLook(b, state)
	local D = b.shyDrop
	local live = b:IsEnabled() and not b.dimmed
	local key = (not live and "off") or (state.down and state.over and "downOver") or (state.over and "over")
		or (state.down and "down") or ((state.on or state.held) and "open") or "rest"
	if key ~= b.shyDropState then
		b.shyDropState = key
		D.Arrow(b.shyDropArt.arrow, key)
	end
	if not state.mark then Theme.Ink(b.text, live and D.inks.rest or D.inks.off) end
end
Shy:On("SHY_THEME", function() Shy.EachSeen(MENU_ROOM.drops, MENU_ROOM.Drop) end)

function UI.MenuButton(parent, opts)
	opts = opts or {}
	local inset = opts.inset or 9
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(opts.height or 18)
	b.text = UI.Words(b, opts.font or UI.TextFont(UI.TYPE.body), C.text, { wrap = false })
	b.text:SetPoint("LEFT", inset, 0)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.caret, Shy.MEDIA .. "GlyphCaret")
	b.caret:SetSize(10, 10)
	-- The caret stands on the middle of the words' small letters, which is not the middle of their line:
	-- a face with tall lines (one with every alphabet) has its letters high in it, and takes opts.caretY.
	local caretY = opts.caretY or -1
	local gap = opts.caretGap or 4   -- between the words and the caret (a split button's hairline stands in it)
	if opts.width then
		b:SetWidth(opts.width)
		b.text:SetWidth(opts.width - 27 - gap)
		b.caret:SetPoint("RIGHT", -7, caretY)
	else
		b.caret:SetPoint("LEFT", b.text, "RIGHT", gap, caretY)
	end
	-- Plated: a button of the family's make (UI.KeyPress); else the quiet one (UI.Press).
	local sink = opts.width and { b.text, b.caret } or { b.text }
	if opts.plate then
		UI.KeyPress(b, { words = b.text, sink = sink, plain = true })
	else
		UI.Press(b, { fill = C.bg, bare = true, sink = sink, plain = true })
	end
	function b:OnLook(state)
		Theme.Tint(self.caret, (state.over or state.on) and C.text or C.dim)
		-- Open: the caret flips.
		if state.on then self.caret:SetTexCoord(0, 1, 1, 0) else self.caret:SetTexCoord(0, 1, 0, 1) end
		if self.shyDrop then MENU_ROOM.DropLook(self, state) end
	end
	b:OnLook(b.shyPress)
	-- A chooser of a set width wears a look's own (the look's `drop`), where it has one.
	if opts.drop and opts.plate and opts.width then
		b.shyDropWidth = opts.width - 27 - gap
		MENU_ROOM.drops[b] = true
		MENU_ROOM.Drop(b)
	end

	local menuOpts = {}
	for key, value in pairs(opts.menu or {}) do menuOpts[key] = value end
	-- A quiet button's menu joins it, one outline; a plated one's rounded make opens it just under.
	menuOpts.join = not opts.plate
	local shown, hidden = menuOpts.onShow, menuOpts.onHide
	menuOpts.onShow = function(self) self:SetOpen(true); if shown then shown(self) end end
	menuOpts.onHide = function(self) self:SetOpen(false); if hidden then hidden(self) end end
	function b:Open()
		local items = opts.items
		-- opts.write builds the menu entry by entry each time, as UI.DropMenu's writer does.
		if opts.write then
			items = {}
			opts.write(setmetatable({ list = items }, Entries))
		end
		UI.Menu(self, items, menuOpts)
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		-- The press dragged the window it stands on: no click.
		if opts.drag and Shy.HUD.WasDragged(opts.drag) then return end
		-- (self.act: a split button's words have a click of their own, UI.SplitButton. Its menu, if up, goes.)
		if self.act then
			if UI.MenuOwner() == self then UI.CloseMenu() end
			self.act(self)
		else
			self:Open()
		end
	end)
	if opts.tip then
		b:HookScript("OnEnter", function(self)
			if UI.MenuOwner() == self then return end
			UI.Tip(self, opts.tip, nil, { side = "TOP" })
		end)
		b:HookScript("OnLeave", function(self) UI.TipHide(self) end)
		b:HookScript("OnMouseDown", function(self) UI.TipHide(self) end)
	end
	if opts.drag then Shy.HUD.Carry(opts.drag, b) end

	local lead, most = inset, nil   -- where the words begin (past the icon, if any); SetLabel's last `most`
	function b:SetLabel(text, color, widest)
		most = widest
		if color then Theme.Ink(self.text, color) end
		if opts.width then
			self.text:SetText(text or "")
			return
		end
		self.text:SetWidth(0)
		self.text:SetText(text or "")
		local tail = self.caret:IsShown() and gap + 16 or 6
		local width = math.ceil(self.text:GetStringWidth())   -- whole units: what is laid after it stays on them
		-- The words are only held to a width when they must be cut. Held to the width they measure, a face
		-- not loaded yet when they were measured (or a pixel's rounding) cuts them short ("Lay...").
		if most and width > most - lead - tail then
			width = max(10, most - lead - tail)
			self.text:SetWidth(width)
		end
		self:SetWidth(lead + width + tail)
	end
	-- Sized to its words: measured again in another font (one of a set width is cut to it as before).
	if not opts.width then
		UI.KeyWords(b, function(self) self:SetLabel(self.text:GetText(), nil, most) end)
	end
	-- A glyph before its words (nil: none). The words move past it and the button grows to hold both, so
	-- the caret and anything laid after the button keep their room. The caller tints b.icon with the words.
	function b:SetIcon(file)
		local step = self.shyPress.step   -- pressed: the sunk regions are a unit down and right
		if file and not self.icon then
			self.icon = self:CreateTexture(nil, "OVERLAY")
			self.icon:SetSize(MENU_ROOM.icon, MENU_ROOM.icon)
			self.icon:SetPoint("CENTER", self, "LEFT", inset + 1 + step, -step)
			Theme.Tint(self.icon, C.text)
			table.insert(self.shyPress.sink, self.icon)
		end
		if self.icon then
			self.icon:SetShown(file ~= nil)
			if file then UI.Mipped(self.icon, file) end
		end
		lead = file and inset + MENU_ROOM.icon or inset
		self.text:SetPoint("LEFT", lead + step, -step)
		if not opts.width then self:SetLabel(self.text:GetText(), nil, most) end
	end
	function b:SetChoices(any)
		self.shyChoices = any and true or false
		self.caret:SetShown(any and not self.shyDrop)
		self:EnableMouse(any)
	end
	-- A glyph and its caret without words (a settings cog): the same room each side of the pair, a little
	-- between the two, and the button just as wide as that.
	function b:SetGlyph(file)
		self:SetIcon(file)
		self.text:SetText("")
		local pad, gap = MENU_ROOM.pad, MENU_ROOM.gap
		local step = self.shyPress.step
		self.icon:ClearAllPoints()
		self.icon:SetPoint("LEFT", pad + step, -step)
		self.caret:ClearAllPoints()
		self.caret:SetPoint("LEFT", pad + MENU_ROOM.icon + gap, caretY)
		self:SetWidth(pad + MENU_ROOM.icon + gap + self.caret:GetWidth() + pad)
	end
	return b
end

-- UI.SplitButton: a UI.MenuButton in two parts. Its words do something of their own; its caret opens
-- the menu. One button to the eye: one plate under the mouse, a hairline between the two parts, and the
-- caret answering the mouse only on its own part.
--
--   local b = UI.SplitButton(parent, {
--       click = function(button) end,   -- the words' own click. nil: they open the menu too
--       ...                             -- UI.MenuButton's opts
--   })
--   b:SetAction(fn)        -- the words' click from now on (nil: they open the menu, as a menu button's)
--   b:SetChoices(false)    -- nothing to choose: no caret; the words still click while they have an action
--   b.drop                 -- the caret's own button
--   b:OnLook(state)        -- as UI.Press's, with state.tail: the mouse is on the caret's part


function UI.SplitButton(parent, opts)
	opts = opts or {}
	local b = UI.MenuButton(parent, setmetatable({ caretGap = MENU_ROOM.split }, { __index = opts }))
	local state = b.shyPress
	b.act = opts.click

	-- The caret's part: the button's tail, from the hairline halfway between the words and the caret.
	local drop = CreateFrame("Button", nil, b)
	b.drop = drop
	drop:SetPoint("TOPRIGHT")
	drop:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", -(opts.width and 22 or 16 + MENU_ROOM.split / 2), 0)
	b.split = b:CreateTexture(nil, "OVERLAY")
	b.split:SetWidth(1)
	b.split:SetPoint("TOPLEFT", drop, "TOPLEFT", 0, -3)
	b.split:SetPoint("BOTTOMLEFT", drop, "BOTTOMLEFT", 0, 3)
	Theme.Paint(b.split, C.border, 1)

	local look = b.OnLook
	function b:OnLook(s)
		look(self, s)
		local both = self.act ~= nil and self.caret:IsShown()
		self.split:SetShown(both and (s.over or s.on) or false)
		if both then Theme.Tint(self.caret, (s.tail or s.on) and C.text or C.dim) end
	end

	-- The mouse on the caret's part has left the button, to the game: the button is told it is still on
	-- it, so its plate stays, and which part it is on.
	local telling = false
	local function Tell(script, tail)
		return function()
			telling, state.tail = true, tail
			local fn = b:GetScript(script)
			if fn then fn(b) end
			telling = false
		end
	end
	drop:SetScript("OnEnter", Tell("OnEnter", true))
	drop:SetScript("OnLeave", Tell("OnLeave", false))
	drop:SetScript("OnMouseDown", Tell("OnMouseDown", true))
	drop:SetScript("OnMouseUp", Tell("OnMouseUp", true))
	drop:SetScript("OnClick", function()
		if not b.dimmed then b:Open() end
	end)
	b:HookScript("OnEnter", function(self)
		if telling then return end
		state.tail = false
		self:OnLook(state)
	end)

	function b:SetAction(fn)
		self.act = fn
		self:EnableMouse(fn ~= nil or self.caret:IsShown())
		self:OnLook(state)
	end
	function b:SetChoices(any)
		self.caret:SetShown(any)
		drop:SetShown(any)
		self:EnableMouse(any or self.act ~= nil)
		self:OnLook(state)
	end
	b:OnLook(state)
	return b
end

-- Dropdown. items = { { value = v, text = "Label", font = optionalFontPath, icon = optionalIcon, sub = optionalLine }, ... }; f:SetItems(items)
-- (icon: a picture beside the words in the open list, as UI.Menu's item.icon. sub: what the choice does, a dim
-- line under it, as UI.Menu's; or a function giving it, read as the list opens)
-- off = function() ... end: why the choice can't be picked now, or nil. Its row is dimmed, the reason its line.
-- { heading = "Paths" } and { divider = true } stand in the list as UI.Menu's. on = function() ... end: the row's own
-- check, for a list that holds more than one choice (else the row whose value is the pick is checked).
-- opts.preview(value): the value the mouse is on in the open list, shown before it is picked; nil as the list
-- closes (a pick has been set by then). label may be nil: the button alone, for a row that has the label itself.
-- The small one, for a corner of the HUD (the floor you're on, at the minimap's foot):
--   opts.small = true    shorter, and as wide as its words
--   opts.bare = true     just its words until the mouse is on it or its list is open; then the whole control
--   opts.side            where its list opens (UI.Menu's)
--   opts.align           UI.Menu's ("CENTER": the list centered over its words)
--   opts.foot            a last line under the list (UI.Menu's)
--   opts.say(value, item) -> text, color   the words shown for the pick, in a meaning color (nil: the text's)
local DROP = { tall = 24, small = 18, labelled = 22 }

function UI.Dropdown(parent, label, items, get, set, opts)
	opts = opts or {}
	local small = opts.small
	local width = not small and (opts.width or 260) or nil
	local tall = small and DROP.small or DROP.tall
	local font = small and UI.TextFont(UI.TYPE.body) or GameFontHighlight

	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width or 1, label and tall + DROP.labelled or tall)
	if label then
		f.label = UI.Text(f, label)
		f.label:SetPoint("TOPLEFT")
	end

	local preview = opts.preview
	local btn = UI.MenuButton(f, {
		plate = true, width = width, height = tall, font = font, drop = not opts.bare,
		menu = { fit = true, font = font, side = opts.side, align = opts.align, foot = opts.foot, onHide = preview and function() preview(nil) end },
		items = function()
			local current, list = get(), {}
			for i, item in ipairs(items) do
				local sub, off = item.sub, item.off and item.off() or nil
				if off then sub = off elseif type(sub) == "function" then sub = sub() end
				local on = item.on
				if on == nil then on = item.value == current end
				list[i] = (item.heading or item.divider) and { heading = item.heading, divider = item.divider } or {
					text = item.text, font = item.font, icon = item.icon, sub = sub, on = on, disabled = off ~= nil,
					enter = preview and function() preview(item.value) end,
					click = function()
						set(item.value)
						f:Refresh()
					end,
				}
			end
			return list
		end,
	})
	btn:SetPoint("BOTTOMLEFT")
	if small then
		-- As wide as its words: the frame follows the button (measured again in another font too).
		btn:HookScript("OnSizeChanged", function(self) f:SetWidth(self:GetWidth()) end)
	end
	if opts.bare then
		btn:SetBare(true)
		-- Bare, the caret alone says it opens: at rest it wears the words' ink, not the dim one.
		local look = btn.OnLook
		function btn:OnLook(s)
			look(self, s)
			if not (s.over or s.on) then Theme.Tint(self.caret, s.mark or C.text) end
		end
	end

	local function ApplyFont(fs, item)
		if small then return end
		local base, size = GameFontHighlight:GetFont()
		fs:SetFont(item and item.font or base, item and item.font and size + 2 or size, "")
	end

	function f:Refresh()
		local current, found = get(), nil
		for _, item in ipairs(items) do
			if item.value == current and not (item.heading or item.divider) then found = item end
		end
		local text, color
		if opts.say then
			text, color = opts.say(current, found)
		elseif found then
			text = found.text
		end
		btn:SetChoices(#items > 0)   -- nothing to pick from: no caret, no empty menu
		-- (nothing picked, or the pick is no longer in the list: no words)
		btn:SetLabel(text or "")
		if btn.shyPress.mark ~= color then btn:SetMark(color) end
		ApplyFont(btn.text, found)
		if small then self:SetWidth(btn:GetWidth()) end
		SetDimmed(self, not IsEnabled(opts))
		btn.dimmed = self.dimmed
	end
	function f:SetItems(other)
		items = other
		if UI.MenuOwner() == btn then UI.CloseMenu() end
		self:Refresh()
	end
	-- A dropdown is picked by clicking alone: it takes no keys (the arrow keys are chat's history) and no wheel
	-- (the wheel scrolls the page it stands on).
	AttachHelp(btn, label or "", opts)
	f.button = btn
	return f
end

-- The theme's font (Theme.FONTS), each named in its own face. The font the mouse is on in the open list is on
-- screen at once (Theme.PreviewFont); the list closed without a pick puts the worn one back. It shows the font
-- worn whenever a preset or anything else changes it.
--   UI.FontPicker(parent, opts)   -- opts: UI.Dropdown's (width, desc, disabled), label ("Font"), onPick(key)
local pickers = setmetatable({}, { __mode = "k" })

function UI.FontPicker(parent, opts)
	opts = opts or {}
	local items = {}
	for _, font in ipairs(Theme.FONTS) do items[#items + 1] = { value = font.key, text = font.name, font = font.file } end
	local o = {}
	for key, value in pairs(opts) do o[key] = value end
	o.preview = Theme.PreviewFont
	o.desc = opts.desc or "The lettering of every title, header and button."
	local f = UI.Dropdown(parent, opts.label or "Font", items, Theme.Font, function(key)
		Theme.SetFont(key)
		if opts.onPick then opts.onPick(key) end
	end, o)
	f:Refresh()
	pickers[f] = true
	return f
end

Shy:On("SHY_THEME", function()
	for picker in pairs(pickers) do picker:Refresh() end
end)

-- A swatch of a bar's fill: a bar as the HUD's, filled with `file` in your color (the Bar fill pick's preview).
--   local swatch = UI.FillSwatch(parent, width, height); swatch:SetFill(file)
function UI.FillSwatch(parent, width, height)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	UI.Skin(f, C.bg, Theme.skin.metal)
	f.fill = f:CreateTexture(nil, "ARTWORK")
	f.fill:SetPoint("TOPLEFT", 1, -1)
	f.fill:SetPoint("BOTTOMLEFT", 1, 1)
	f.fill:SetWidth((width - 2) * 0.72)
	f.fill:SetHorizTile(true)
	Theme.Tint(f.fill, Theme.Accent)
	function f:SetFill(file)
		UI.Mipped(self.fill, file, "REPEAT", "CLAMP")
		self.fill:SetHorizTile(true)
	end
	return f
end

-- Two slots at their true size, one empty and one holding a picture (your attack's), in a finish and a look
-- of their own: the pick seen before it is made. f:SetStyle(key, look); nil: the pick's, the theme's.
local SWATCH_SPELL = 6603   -- Attack
function UI.SlotSwatch(parent)
	local Slot = Shy.Slot
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(2 * Slot.SIZE + Slot.GAP, Slot.SIZE)
	f.slots, f.icons = {}, {}
	local picture = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(SWATCH_SPELL) or "Interface\\Icons\\INV_Misc_QuestionMark"
	for i = 1, 2 do
		local tile = CreateFrame("Frame", nil, f)
		tile:SetSize(Slot.SIZE, Slot.SIZE)
		tile:SetPoint("LEFT", (i - 1) * (Slot.SIZE + Slot.GAP), 0)
		tile:EnableMouse(true)   -- a finish's light under the mouse shows here too
		local icon = tile:CreateTexture(nil, "BORDER")
		icon:SetAllPoints()
		if i == 2 then icon:SetTexture(picture) end
		f.icons[i] = icon
		f.slots[i] = Slot.New(tile, { icon = icon, size = Slot.SIZE })
	end
	f.slots[1]:Empty(true)
	function f:SetStyle(key, look)
		for i, slot in ipairs(self.slots) do slot:Set({ icon = self.icons[i], size = Slot.SIZE, style = key, look = look }) end
	end
	return f
end

-- Color swatch. get() -> r, g, b ; set(r, g, b)

function UI.OpenColorPicker(r, g, b, callback)
	local function picked() callback(ColorPickerFrame:GetColorRGB()) end
	local function cancel() callback(r, g, b) end
	ColorPickerFrame:SetupColorPickerAndShow({
		r = r, g = g, b = b, hasOpacity = false,
		swatchFunc = picked, cancelFunc = cancel,
	})
end

function UI.ColorSwatch(parent, label, get, set, opts)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(20)
	local swatch = CreateFrame("Frame", nil, b)
	swatch:SetSize(30, 18)
	swatch:SetPoint("LEFT")
	UI.Skin(swatch)
	b.text = UI.Text(b, label)
	b.text:SetPoint("LEFT", swatch, "RIGHT", 8, 0)
	b:SetWidth(38 + b.text:GetStringWidth())
	UI.KeyWords(b, function(self) self:SetWidth(38 + self.text:GetStringWidth()) end)

	function b:Refresh()
		local r, g, bb = get()
		UI.SetFill(swatch, { r, g, bb, 1 })
		SetDimmed(self, not IsEnabled(opts))
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		UI.OpenColorPicker(get(), function(r, g, bb) set(r, g, bb); self:Refresh() end)
	end)
	b:SetScript("OnEnter", function() UI.SetBorder(swatch, C.hot) end)
	b:SetScript("OnLeave", function() UI.SetBorder(swatch, C.border) end)
	AttachHelp(b, label, opts)
	return b
end
