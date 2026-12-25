-- Shy.UI's menu buttons and pickers: UI.MenuButton, UI.SplitButton, UI.Dropdown, UI.FontPicker, UI.FillSwatch,
-- UI.SlotSwatch, UI.ColorSwatch, UI.OpenColorPicker.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, max = Shy.UI, Shy.Theme, Shy.UI.colors, math.max
local AttachHelp, Entries, IsEnabled, SetDimmed = P.AttachHelp, P.Entries, P.IsEnabled, P.SetDimmed

-- UI.MenuButton: a button that opens a UI.Menu and stays lit while it's open.
--
--   local b = UI.MenuButton(parent, {
--       items = list or function(button) return list end,   -- as in UI.Menu
--       write = function(root) end,   -- or build the menu on each opening, as in UI.DropMenu
--       menu = { ... },      -- UI.Menu's opts
--       plate = true,        -- a raised button (UI.KeyPress). Default: flat, with no background until hovered or open.
--       width = 260,         -- fixed, with the caret at the right end (default: fits its text)
--       font = fontObject,   -- default UI.TextFont(UI.TYPE.body)
--       drop = true,         -- with plate: use the look's dropdown art, if it has any
--       height = 18, tip = "Choose a character",
--       inset = 9,           -- from the left edge to the text
--       caretY = -1,         -- moves the caret up or down to line up with the text. -1 suits UI.TextFont.
--       caretGap = 4,        -- between the text and the caret
--       drag = box,          -- for a button on that Shy.HUD box's title bar: dragging it moves the box
--   })
--   b:SetLabel(text, color, most)   -- also sizes the button to the text, up to `most`
--   b:SetIcon(file)                 -- a 12 unit icon before the text (nil: none)
--   b:SetChoices(false)             -- for a menu with nothing in it: no caret, no mouse
--   b:SetGlyph(file)                -- an icon and a caret, no text
--   b:Open()                        -- opens its menu, or closes it if it's open

local MENU_ROOM = {
	icon = 12,  -- an icon's size
	pad = 5,    -- with SetGlyph: room at each end
	gap = 3,    -- with SetGlyph: icon to caret
	split = 8,  -- on a split button: text to caret, with the dividing line halfway
}
-- The same sizes for ShySkin, which dresses the game's dropdowns to match.
UI.MENU_BUTTON = { pad = MENU_ROOM.pad, glyph = MENU_ROOM.icon, gap = MENU_ROOM.gap, caret = 10, caretY = -1 }

-- Draws a dropdown with the look's art, if it has some (its `drop`, D here), in place of our background and caret:
--   D.Put(textures) -> the widths of the left and right ends    D.OUT = how far the art reaches past each edge
--   D.Arrow(texture, state)    D.AT = the arrow's offset from the right edge
--   D.ROOM = room kept for the arrow    D.TEXT = where the text starts    D.font, D.inks = the text's font and colors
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
	end
	if art then
		for _, t in ipairs(art) do t:SetShown(D ~= nil) end
		art.arrow:SetShown(D ~= nil)
	end
	b.caret:SetShown(D == nil and b.shyChoices ~= false)
	b.shyUnplated = D ~= nil or nil
	-- shyDropFace: UI.Dropdown sets the font itself, since a font list shows each name in that font.
	if b.shyDropFace then b:shyDropFace() else b.text:SetFontObject(D and D.font and _G[D.font] or b.shyDropFont) end
	-- The font and the arrow's room changed, so fit the text again.
	if b.shyDropWidth then
		b.text:SetWidth(D and b:GetWidth() - D.TEXT - D.ROOM or b.shyDropWidth)
	elseif b.SetLabel then
		b:SetLabel(b.text:GetText(), nil, b.shyDropMost)
	end
	P.KeyLook(b, true)
end
-- Sets the arrow and the text color for the button's state. A color set with SetMark is kept.
function MENU_ROOM.DropLook(b, state)
	local D = b.shyDrop
	local live = b:IsEnabled() and not b.dimmed
	local key = (not live and "off") or (state.down and state.over and "downOver") or (state.over and "over")
		or (state.down and "down") or ((state.on or state.held) and "open") or "rest"
	if key ~= b.shyDropState then
		b.shyDropState = key
		D.Arrow(b.shyDropArt.arrow, key)
	end
	if not state.mark then Theme.Ink(b.text, live and (b.shyDropInk or D.inks.rest) or D.inks.off) end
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
	-- Lowercase letters aren't centered in their line, and how far off depends on the font.
	local caretY = opts.caretY or -1
	local gap = opts.caretGap or 4
	if opts.width then
		b:SetWidth(opts.width)
		b.text:SetWidth(opts.width - 27 - gap)
		b.caret:SetPoint("RIGHT", -7, caretY)
	else
		b.caret:SetPoint("LEFT", b.text, "RIGHT", gap, caretY)
	end
	-- Without a width the caret is anchored to the text, so it moves with it.
	local sink = opts.width and { b.text, b.caret } or { b.text }
	if opts.plate then
		UI.KeyPress(b, { words = b.text, sink = sink, plain = true })
	else
		UI.Press(b, { fill = C.bg, bare = true, sink = sink, plain = true })
	end
	function b:OnLook(state)
		Theme.Tint(self.caret, (state.over or state.on) and C.text or C.dim)
		if state.on then self.caret:SetTexCoord(0, 1, 1, 0) else self.caret:SetTexCoord(0, 1, 0, 1) end
		if self.shyDrop then MENU_ROOM.DropLook(self, state) end
	end
	b:OnLook(b.shyPress)
	if opts.drop and opts.plate then
		b.shyDropWidth = opts.width and opts.width - 27 - gap or nil
		b.shyDropFont = b.text:GetFontObject()
		MENU_ROOM.drops[b] = true
		MENU_ROOM.Drop(b)
	end

	local menuOpts = {}
	for key, value in pairs(opts.menu or {}) do menuOpts[key] = value end
	-- A flat button and its menu share one outline. A raised one's menu opens just under it.
	menuOpts.join = not opts.plate
	local shown, hidden = menuOpts.onShow, menuOpts.onHide
	menuOpts.onShow = function(self) self:SetOpen(true); if shown then shown(self) end end
	menuOpts.onHide = function(self) self:SetOpen(false); if hidden then hidden(self) end end
	function b:Open()
		local items = opts.items
		if opts.write then
			items = {}
			opts.write(setmetatable({ list = items }, Entries))
		end
		UI.Menu(self, items, menuOpts)
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		-- That press dragged the window instead.
		if opts.drag and Shy.HUD.WasDragged(opts.drag) then return end
		-- self.act: the text's click on a split button.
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

	local lead, most = inset, nil   -- where the text starts (after any icon), and SetLabel's last `most`
	function b:SetLabel(text, color, widest)
		most = widest
		self.shyDropMost = widest
		if color then
			Theme.Ink(self.text, color)
			self.shyDropInk = color ~= C.text and color or nil
			if self.shyDrop then MENU_ROOM.DropLook(self, self.shyPress) end
		end
		if opts.width then
			self.text:SetText(text or "")
			return
		end
		self.text:SetWidth(0)
		self.text:SetText(text or "")
		local tail = self.shyDrop and self.shyDrop.ROOM or self.caret:IsShown() and gap + 16 or 6
		local width = math.ceil(self.text:GetStringWidth())
		-- Only set a width when the text must be cut. Set to its measured width, it can still get cut ("Lay...") if the
		-- font hadn't loaded yet or by rounding.
		if most and width > most - lead - tail then
			width = max(10, most - lead - tail)
			self.text:SetWidth(width)
		end
		self:SetWidth(lead + width + tail)
	end
	if not opts.width then
		UI.KeyWords(b, function(self) self:SetLabel(self.text:GetText(), nil, most) end)
	end
	-- The caller tints b.icon if the text has another color.
	function b:SetIcon(file)
		local step = self.shyPress.step   -- 1 while pressed, which has moved the text and icon down and right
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

-- UI.SplitButton: a UI.MenuButton whose text has a separate click action. Only the caret opens the menu.
--
--   local b = UI.SplitButton(parent, {
--       click = function(button) end,   -- clicking the text. nil: it opens the menu too.
--       ...                             -- UI.MenuButton's opts
--   })
--   b:SetAction(fn)        -- changes that click
--   b:SetChoices(false)    -- no caret. The text can still be clicked.
--   b.drop                 -- the button over the caret
--   b:OnLook(state)        -- as in UI.Press. state.tail: the mouse is on the caret.
function UI.SplitButton(parent, opts)
	opts = opts or {}
	local b = UI.MenuButton(parent, setmetatable({ caretGap = MENU_ROOM.split }, { __index = opts }))
	local state = b.shyPress
	b.act = opts.click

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

	-- `drop` takes the mouse, so the button gets an OnLeave. Pass drop's mouse scripts on to it to keep it lit.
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

-- UI.Dropdown: a button showing the current choice, with the choices in a menu. `label` can be nil.
-- items is a list of:
--   { value, text,
--     font = path,          the text's font
--     icon = file,          shown in the list
--     sub = text or function returning it,   a dim line under the choice
--     off = function() -> reason or nil,     why it can't be picked now. Dims it and shows the reason.
--     on = function() -> bool }              whether it's checked. Default: when its value is the current one.
--   { heading = "Paths" } or { divider = true }, as in UI.Menu
-- f:SetItems(items) replaces them. opts:
--   preview(value)         called as the mouse moves over the list, and with nil when it closes
--   say(value, item) -> text, color   what the button shows for the current choice. color nil: the usual one.
--   small = true           shorter, and as wide as its text
--   bare = true            no background until hovered or open
--   side, align, foot      as in UI.Menu
local DROP = { tall = 24, small = 18, labelled = 22 }   -- the button's height, a small one's, and what a label adds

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
		plate = true, width = width, height = tall, font = font, drop = not opts.bare and not small,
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
		btn:HookScript("OnSizeChanged", function(self) f:SetWidth(self:GetWidth()) end)
	end
	if opts.bare then
		btn:SetBare(true)
		-- With no background, only the caret shows that it opens, so it isn't dimmed.
		local look = btn.OnLook
		function btn:OnLook(s)
			look(self, s)
			if not (s.over or s.on) then Theme.Tint(self.caret, s.mark or C.text) end
		end
	end

	local shown   -- the item whose text is showing
	-- An item's font (item.font) is set 2 larger than the usual text.
	local function ApplyFont(fs, item)
		shown = item
		if small then return end
		local worn = btn.shyDrop and btn.shyDrop.font and _G[btn.shyDrop.font] or GameFontHighlight
		local base, size = worn:GetFont()
		fs:SetFont(item and item.font or base, item and item.font and size + 2 or size, "")
	end
	function btn:shyDropFace() ApplyFont(self.text, shown) end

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
		btn:SetChoices(#items > 0)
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
	-- No arrow keys (chat history uses them) and no mouse wheel (it scrolls the page).
	AttachHelp(btn, label or "", opts)
	f.button = btn
	return f
end

-- UI.FontPicker(parent, opts): a dropdown of Theme.FONTS, each name in that font. Hovering one previews it everywhere.
-- opts: UI.Dropdown's, and onPick(key).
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

-- A sample bar, 72% full, for previewing a bar texture in the accent color.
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

-- Two sample action slots, one empty and one with an icon. f:SetStyle(key, look) sets their slot style and look. nil:
-- the player's current one.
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
		tile:EnableMouse(true)   -- for the slot's hover effect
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

-- Opens the game's color picker. callback(r, g, b) runs on every change, and with the starting color on Cancel.
function UI.OpenColorPicker(r, g, b, callback)
	local function picked() callback(ColorPickerFrame:GetColorRGB()) end
	local function cancel() callback(r, g, b) end
	ColorPickerFrame:SetupColorPickerAndShow({
		r = r, g = g, b = b, hasOpacity = false,
		swatchFunc = picked, cancelFunc = cancel,
	})
end

-- get() -> r, g, b   set(r, g, b)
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
		Theme.Paint(swatch.shyBg, { r, g, bb, 1 })   -- not UI.SetFill: the look would tint it
		SetDimmed(self, not IsEnabled(opts))
	end
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		local red, green, blue = get()
		UI.OpenColorPicker(red, green, blue, function(r, g, bb) set(r, g, bb); self:Refresh() end)
	end)
	b:SetScript("OnEnter", function() UI.SetBorder(swatch, C.hot) end)
	b:SetScript("OnLeave", function() UI.SetBorder(swatch, C.border) end)
	AttachHelp(b, label, opts)
	return b
end
