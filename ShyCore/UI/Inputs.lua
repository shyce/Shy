-- Shy.UI's fields and switches: UI.Settle (what is typed, told once the keys rest), UI.Input,
-- UI.Typeahead, UI.Segmented, UI.Switch and UI.SwitchRow.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.floor, math.max, math.min
local AttachHelp, Blend, IsEnabled, SLIDER, SetDimmed = P.AttachHelp, P.Blend, P.IsEnabled, P.SLIDER, P.SetDimmed
local Sound, keyed = P.Sound, P.keyed

-- What is typed into an edit box, told once the keys rest (REST seconds), not at every key. One look a frame
-- serves every field, and only while one waits; a field keeps one due time, nothing is made per key. A click
-- anywhere tells what waits first: a button pressed right after typing reads what you typed.
--   local Typed, Now, Waits = UI.Settle(edit, tell[, seconds][, current])
--       Typed()   a key changed the text: told once the keys rest (emptied: at once; seconds 0: at once)
--       Now()     told at once if it differs;   Waits() -> whether a text waits
--       tell(text): never twice the same running;  current() -> what was last told, where the field keeps it itself
local settle = { REST = 0.2, at = setmetatable({}, { __mode = "k" }), waiting = {}, heard = false,
	ears = CreateFrame("Frame") }
UI.settling = CreateFrame("Frame")
UI.settling.ears = settle.ears   -- (its own frame: the driver's has no events)
settle.driver = Shy.Driver(UI.settling, "search: what you type settles", function()
	local now, any = GetTime(), false
	for edit, tell in pairs(settle.waiting) do
		if now >= settle.at[edit] then tell() else any = true end
	end
	if not any and settle.heard then
		settle.heard = false
		settle.ears:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	end
	return any
end)
settle.ears:SetScript("OnEvent", Shy.Clocked("search: a click tells what you typed", function()
	for _, tell in pairs(settle.waiting) do tell() end
end))

function UI.Settle(edit, tell, seconds, current)
	local wait = seconds or settle.REST
	local told = edit:GetText()
	local function Now()
		settle.waiting[edit] = nil
		local text = edit:GetText()
		if text == (current and (current() or "") or told) then return end
		told = text
		tell(text)
	end
	local function Typed()
		if wait <= 0 or edit:GetText() == "" then return Now() end
		settle.at[edit] = GetTime() + wait
		settle.waiting[edit] = Now
		settle.driver:Wake()
		if not settle.heard then
			settle.heard = true
			settle.ears:RegisterEvent("GLOBAL_MOUSE_DOWN")
		end
	end
	local function Waits() return settle.waiting[edit] ~= nil end
	return Typed, Now, Waits
end

-- Text input. Commits on Enter or when focus leaves; Escape reverts. label may be nil.
-- opts.placeholder = function() -> text shown while empty
-- opts.live = true -> call set as you type, once your keys rest (UI.Settle; opts.settle = 0: at every key)
-- opts.maxLetters

function UI.Input(parent, label, get, set, opts)
	opts = opts or {}
	local width = opts.width or 260

	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, label and 46 or 24)
	if label then
		f.label = UI.Text(f, label)
		f.label:SetPoint("TOPLEFT")
	end

	-- (As wide as the frame: it flows when the frame does.)
	local box = CreateFrame("EditBox", nil, f)
	box:SetHeight(24)
	box:SetPoint("BOTTOMLEFT")
	box:SetPoint("BOTTOMRIGHT")
	box:SetAutoFocus(false)
	box:SetFontObject(GameFontHighlight)
	box:SetTextInsets(8, 8, 0, 0)
	box:SetMaxLetters(opts.maxLetters or 200)
	UI.Skin(box)
	UI.Field(box)
	f.box = box

	local placeholder = UI.Text(box, "", nil, false, C.dim)
	placeholder:SetPoint("LEFT", 8, 0)
	placeholder:SetPoint("RIGHT", -8, 0)
	placeholder:SetJustifyH("LEFT")
	placeholder:SetWordWrap(false)
	f.placeholder = placeholder
	-- (Said from the first, not only once the field is refreshed: a filter box nobody refreshes still says what it's for.)
	local function Hint()
		placeholder:SetText(opts.placeholder and opts.placeholder() or "")
		placeholder:SetShown(box:GetText() == "")
	end
	Hint()

	-- (Live: what you type is told once your keys rest, and at once on Enter, Esc, a click or the field put away.)
	local Typed, Now, Waits
	if opts.live then
		Typed, Now, Waits = UI.Settle(box, set, opts.settle, get)
		f:HookScript("OnHide", function() if Waits() then Now() end end)
	end
	local function Commit(self)
		if Now then return Now() end
		if self:GetText() ~= (get() or "") then set(self:GetText()) end
	end
	box:SetScript("OnEnterPressed", function(self) Commit(self); self:ClearFocus() end)
	-- Esc puts back what was there when editing began, which a live box has long since overwritten.
	box:SetScript("OnEscapePressed", function(self)
		local was = self.was or get() or ""
		self:SetText(was)
		if opts.live then Now() end
		self:ClearFocus()
	end)
	box:SetScript("OnEditFocusGained", function(self)
		self.was = self:GetText()
		UI.SetBorder(self, C.hot)
	end)
	box:SetScript("OnEditFocusLost", function(self)
		UI.SetBorder(self, C.border)
		Commit(self)
	end)
	box:SetScript("OnTextChanged", function(_, userInput)
		Hint()
		if Typed and userInput then Typed() end
	end)

	function f:Refresh()
		if not box:HasFocus() then box:SetText(get() or "") end
		Hint()
		SetDimmed(self, not IsEnabled(opts))
		box:EnableMouse(not self.dimmed)
	end
	AttachHelp(box, label or "", opts)
	return f
end

-- A field that offers what you might mean as you type: UI.Input's, with a list under it (UI.Menu) as wide as the
-- field. A click anywhere on it opens the whole list; its caret closes it again. The top row is lit as the list opens
-- or narrows, so Enter or Tab takes it; Up and Down light another, a click takes any. Esc closes the list, then the field.
-- Once something is written, a cross beside the caret clears it and offers everything again.
--   UI.Typeahead(parent, get, set, opts) -> f (f.box: its edit box; f:Refresh(); f:Close())
--   opts.list(text) -> UI.Menu items for what is typed ("" for all of them). A row's `value` is what it writes.
--   opts.picked(value)   after a row is taken (the next field takes the focus)
--   opts.tab()           Tab with no row lit
--   opts.placeholder, opts.maxLetters, opts.width as UI.Input's; opts.rows before the list scrolls (8)
-- caret, cross: each glyph's square to click, from the field's right end; art: the glyphs' size (drawn for it, whole
-- pixels on screen: UI.GlyphFit)
local TYPEAHEAD = { caret = 24, cross = 20, art = 16, inset = 8 }
function UI.Typeahead(parent, get, set, opts)
	opts = opts or {}
	-- (At every key: its list follows what is written, and what you write is the value taken.)
	local f = UI.Input(parent, nil, get, set, {
		live = true, settle = 0, maxLetters = opts.maxLetters, placeholder = opts.placeholder, width = opts.width,
	})
	local box = f.box
	box:ClearAllPoints()
	box:SetAllPoints()
	local shape = { fit = true, rows = opts.rows or 8, refill = true }
	-- Typed since the last pick: only then does what is written narrow the list. A name taken offers everyone.
	local typing = false

	local caret = CreateFrame("Button", nil, f)
	caret:SetPoint("TOPRIGHT")
	caret:SetPoint("BOTTOMRIGHT")
	caret:SetWidth(TYPEAHEAD.caret)
	caret:SetFrameLevel(box:GetFrameLevel() + 2)
	caret.glyph = caret:CreateTexture(nil, "ARTWORK")
	UI.Mipped(caret.glyph, Shy.MEDIA .. "FieldCaret")
	caret.glyph:SetPoint("CENTER")
	UI.GlyphFit(caret.glyph, TYPEAHEAD.art)
	f.caret = caret
	local cross = CreateFrame("Button", nil, f)
	cross:SetPoint("TOPRIGHT", caret, "TOPLEFT")
	cross:SetPoint("BOTTOMRIGHT", caret, "BOTTOMLEFT")
	cross:SetWidth(TYPEAHEAD.cross)
	cross:SetFrameLevel(box:GetFrameLevel() + 2)
	cross.glyph = cross:CreateTexture(nil, "ARTWORK")
	cross.glyph:SetPoint("CENTER")
	UI.FieldGlyph(cross.glyph, "clear", Shy.MEDIA .. "FieldClear", TYPEAHEAD.art, true)
	cross:SetScript("OnEnter", function(self) UI.FieldGlyphLit(self.glyph, true) end)
	cross:SetScript("OnLeave", function(self) UI.FieldGlyphLit(self.glyph, false) end)
	f.cross = cross
	-- The cross only while something is written; the words stop short of it.
	local function Crossed()
		local any = box:GetText() ~= ""
		cross:SetShown(any)
		box:SetTextInsets(TYPEAHEAD.inset, TYPEAHEAD.caret + (any and TYPEAHEAD.cross or 0) + 2, 0, 0)
	end
	local refresh = f.Refresh
	function f:Refresh()
		refresh(self)
		-- (Written from outside, as a reply's name is: picked, not typed.)
		if not box:HasFocus() then typing = false end
		Crossed()
	end
	local function Look()
		local open = UI.MenuOwner() == f
		Theme.Tint(caret.glyph, (open or caret:IsMouseOver()) and C.text or C.dim)
		-- Open: the caret flips, as a dropdown's does.
		if open then caret.glyph:SetTexCoord(0, 1, 1, 0) else caret.glyph:SetTexCoord(0, 1, 0, 1) end
	end
	shape.onShow, shape.onHide = Look, Look

	local function Take(item)
		local value = item.value
		box:SetText(value)
		box:SetCursorPosition(#value)
		typing = false
		set(value)
		f:Refresh()
		if opts.picked then opts.picked(value) end
	end
	-- text: what to match; nil for what is typed. The name already written is checked and lit, else the top row.
	local function Offer(text)
		local items = opts.list(text or (typing and box:GetText()) or "")
		local now, at = (box:GetText() or ""):lower(), nil
		for index, item in ipairs(items) do
			if item.value ~= nil and not item.click then item.click = Take end
			if not at and item.value ~= nil and now ~= "" and item.value:lower() == now then
				at = index
				item.on = true
			end
		end
		if #items == 0 then return f:Close() end
		UI.Menu(f, items, shape)
		local lit = UI.MenuStep(1)
		if at then
			for _ = 1, #items do
				if lit == items[at] then break end
				lit = UI.MenuStep(1)
			end
		end
	end
	function f:Close()
		if UI.MenuOwner() == self then UI.CloseMenu() end
	end

	caret:SetScript("OnClick", function()
		if UI.MenuOwner() == f then return f:Close() end
		box:SetFocus()
		Offer("")
	end)
	caret:SetScript("OnEnter", Look)
	caret:SetScript("OnLeave", Look)
	cross:SetScript("OnClick", function()
		box:SetText("")
		typing = false
		set("")
		f:Refresh()
		box:SetFocus()
		Offer("")
	end)
	-- The whole field is the dropdown's button: a click on it offers everything, whatever is written.
	box:HookScript("OnMouseDown", function()
		if UI.MenuOwner() ~= f then Offer("") end
	end)
	box:HookScript("OnTextChanged", function(_, typed)
		Crossed()
		if typed then
			typing = true
			Offer()
		end
	end)
	-- An empty field opens its list as you come to it. In one already filled the name is chosen, so typing
	-- writes over it.
	box:HookScript("OnEditFocusGained", function(self)
		if self:GetText() == "" then return Offer("") end
		if not typing then self:HighlightText() end
	end)
	box:SetScript("OnArrowPressed", function(_, key)
		if key ~= "UP" and key ~= "DOWN" then return end
		if UI.MenuOwner() ~= f then return Offer() end
		UI.MenuStep(key == "DOWN" and 1 or -1)
	end)
	local enter, escape = box:GetScript("OnEnterPressed"), box:GetScript("OnEscapePressed")
	box:SetScript("OnEnterPressed", function(self)
		if UI.MenuOwner() == f and UI.MenuTake() then return end
		f:Close()
		enter(self)
	end)
	box:SetScript("OnTabPressed", function()
		if UI.MenuOwner() == f and UI.MenuTake() then return end
		f:Close()
		if opts.tab then opts.tab() end
	end)
	box:SetScript("OnEscapePressed", function(self)
		if UI.MenuOwner() == f then return f:Close() end
		escape(self)
	end)
	Look()
	Crossed()
	return f
end

-- Segmented: a pill of two or more choices, one lit by a pill of the accent that glides to whichever is
-- picked. Rests on a dark groove with a steel rim; the lit choice's words take the ink that reads on the accent,
-- the others are quiet until the mouse is over them.
-- The choices share the width evenly while every word fits with room either side. A longer word takes what it
-- needs and the rest stay even. Where even that is short, the whole pill grows: words never touch an edge.
-- It measures them again when the font changes.
-- In a look with art of its own for one, the choices wear it and the groove, the rim and the pill go, the words in
-- the look's inks. A value picked in a row wears its `picks`: a small button a choice, edge to edge, the picked
-- one lit. Choices that each open a page under the row (opts.pages) wear its `tabs`: a tab a choice, standing on
-- the pill's foot at the art's own size. The same widths and clicks either way. Worn again as the look changes.
--   UI.Segmented(parent, labels, get, set, opts) -> frame
--   opts.pages = true: each choice opens a page that stands under the row
--   get() -> the lit choice's index (false: none lit, the pill put away); set(index) when another is clicked;
--   f:Refresh() reads get again
--   opts.width (120: the least it takes), opts.height (22), opts.tips = { [index] = "hover text" }
--   opts.again(index) -> true: the lit choice takes a click too, and set(index) runs again (one that opens something)
--   UI.SegmentedNeeds(labels) -> the least width at which the choices are all one width and every word fits: a
--   pill given that much never grows. A word is measured once for a font. By the font on screen: ask again when
--   that changes (SHY_FONT)
UI.SEGMENTED = { inset = 2, air = 6, text = UI.TYPE.note }   -- the groove's margin round the lit pill; the least room either side of a choice's words

do
	local ruler
	local words = {}   -- a choice's word -> its width in the font on screen
	function UI.SegmentedNeeds(labels)
		local S, widest = UI.SEGMENTED, 0
		for i = 1, #labels do
			local label = labels[i]
			local wide = words[label]
			if not wide then
				if not ruler then
					ruler = UI.Text(CreateFrame("Frame"), "", S.text, true)
					ruler:GetParent():Hide()
				end
				ruler:SetText(label)
				wide = ruler:GetUnboundedStringWidth() or 0
				words[label] = wide
			end
			if wide > widest then widest = wide end
		end
		return #labels * (math.ceil(widest) + S.air * 2) + S.inset * 2
	end
	Shy:On("SHY_FONT", function() wipe(words) end)

	-- A choice's tab art: three states (STATES), each a left end, a middle and a right end.
	local S = UI.SEGMENTED
	S.all = setmetatable({}, { __mode = "k" })
	S.STATES = { { "rest", "BACKGROUND" }, { "lit", "BACKGROUND" }, { "over", "HIGHLIGHT" } }
	function S.Art(b)
		local art = {}
		for _, state in ipairs(S.STATES) do
			local parts = {}
			for i = 1, 3 do parts[i] = b:CreateTexture(nil, state[2]) end
			art[state[1]] = parts
		end
		return art
	end
	-- One state's parts over a tab `w` wide that starts `x` from its choice's left edge, as `spec` lays them (the look's
	-- `rest` or `lit`). Ends that would cross are each cut back to where they meet.
	function S.LayTab(b, parts, spec, T, x, w)
		local from, to = x + spec.LEFT, x + w + spec.RIGHT
		local lw, rw = spec.ends[1], spec.ends[2]
		local cross = math.max(0, lw + rw - (to - from))
		local cl = math.ceil(cross / 2)
		local cr = cross - cl
		local tall = spec.tall * T.KEEP
		T.Put(parts[1], spec.left, 0, (lw - cl) / lw)
		T.Put(parts[2], spec.mid, 0, 1)
		T.Put(parts[3], spec.right, cr / rw, 1)
		parts[1]:ClearAllPoints()
		parts[1]:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", from, 0)
		parts[1]:SetSize(lw - cl, tall)
		parts[3]:ClearAllPoints()
		parts[3]:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", to, 0)
		parts[3]:SetSize(rw - cr, tall)
		parts[2]:ClearAllPoints()
		parts[2]:SetPoint("BOTTOMLEFT", parts[1], "BOTTOMRIGHT")
		parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
		parts[2]:SetHeight(tall)
	end
	-- A choice `w` wide in the look's small button (its `picks`) for a state: three parts over the whole choice, the
	-- ends as wide as the art has them, half the choice at most. Set again only for another state or width.
	function S.Pick(b, P, state, w)
		local parts = b.shyPick
		if not parts then
			parts = {}
			for i = 1, 3 do parts[i] = b:CreateTexture(nil, "BACKGROUND") end
			parts[1]:SetPoint("TOPLEFT")
			parts[1]:SetPoint("BOTTOMLEFT")
			parts[3]:SetPoint("TOPRIGHT")
			parts[3]:SetPoint("BOTTOMRIGHT")
			parts[2]:SetPoint("TOPLEFT", parts[1], "TOPRIGHT")
			parts[2]:SetPoint("BOTTOMRIGHT", parts[3], "BOTTOMLEFT")
			b.shyPick = parts
		end
		if parts.state == state and parts.w == w then return end
		if not parts.state then
			for i = 1, 3 do parts[i]:Show() end
		end
		parts.state, parts.w = state, w
		local l, r = P.Put(parts, state)
		parts[1]:SetWidth(math.min(l, w / 2))
		parts[3]:SetWidth(math.min(r, w / 2))
	end
	-- That button put away.
	function S.Unpick(b)
		local parts = b.shyPick
		if not (parts and parts.state) then return end
		parts.state = nil
		for i = 1, 3 do parts[i]:Hide() end
	end
	function S.Wear(f) f:Wear() end
	Shy:On("SHY_THEME", function() Shy.EachSeen(S.all, S.Wear) end)
end

function UI.Segmented(parent, labels, get, set, opts)
	opts = opts or {}
	local n = #labels
	local width, height = opts.width or 120, opts.height or 22
	local inset, ease = UI.SEGMENTED.inset, 16   -- how fast the lit pill glides (per second)
	local air = UI.SEGMENTED.air
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	f.groove = f:CreateTexture(nil, "BACKGROUND")
	f.groove:SetAllPoints()
	Theme.Paint(f.groove, C.bg, 0.9)
	UI.Skin(f)
	UI.SetBorder(f, Theme.skin.metal)
	f.pill = f:CreateTexture(nil, "ARTWORK")
	f.pill:SetHeight(height - inset * 2)
	Theme.Paint(f.pill, Theme.Accent)
	f.at = nil                                -- where the pill stands now, in choices from the first (nil: not placed)
	local over = nil                          -- the choice under the mouse
	local left, wide = {}, {}                 -- each choice's left edge in the pill, and its width (Lay)
	local held = nil                          -- the choice held down
	local wears = opts.pages and "tabs" or "picks"   -- which of a look's art the choices wear
	local tabs, picks = nil, nil              -- that art, while the look worn has it

	-- Between two choices the lit pill takes the width of each in turn, as it glides.
	local function Place(at)
		f.at = at
		local k = math.floor(at) + 1
		local j, t = math.min(k + 1, n), at - (k - 1)
		f.pill:ClearAllPoints()
		f.pill:SetPoint("LEFT", f, "LEFT", left[k] + (left[j] - left[k]) * t, 0)
		f.pill:SetWidth(wide[k] + (wide[j] - wide[k]) * t)
	end
	-- The lit choice; nil when none is (get() said false).
	local function Lit()
		local at = get()
		if at == false then return nil end
		return at or 1
	end
	local function Glide(self, elapsed)
		local goal = (Lit() or 1) - 1
		local gap = goal - self.at
		if math.abs(gap) < 0.01 then
			Place(goal)
			self:SetScript("OnUpdate", nil)
		else
			Place(self.at + gap * math.min(1, elapsed * ease))
		end
	end
	local buttons = {}
	local function Inks()
		local lit = Lit()
		local art = tabs or picks
		local inks = art and art.inks
		for i, b in ipairs(buttons) do
			if inks then
				Theme.Ink(b.text, (over == i and inks.over) or (i == lit and inks.lit) or inks.rest)
			else
				Theme.Ink(b.text, i == lit and C.onAccent or (over == i and C.text) or C.dim)
			end
		end
	end
	-- Each choice as the tab it is now: the picked tab's art on the lit one, its words where that tab holds them.
	local function Tabs()
		local lit = Lit()
		for i, b in ipairs(buttons) do
			local art, on = b.shyTab, i == lit
			for k = 1, 3 do
				art.rest[k]:SetShown(not on)
				art.lit[k]:SetShown(on)
				art.over[k]:SetShown(not on)
			end
			b.text:ClearAllPoints()
			b.text:SetPoint("CENTER", b, "BOTTOM", 0, (on and tabs.lit or tabs.rest).WORDS)
		end
	end
	-- Every choice's tab laid over its width, less the room between two tabs.
	local function LayTabs()
		local S = UI.SEGMENTED
		for i, b in ipairs(buttons) do
			local art, x, w = b.shyTab, tabs.APART / 2, wide[i] - tabs.APART
			S.LayTab(b, art.rest, tabs.rest, tabs, x, w)
			S.LayTab(b, art.lit, tabs.lit, tabs, x, w)
			S.LayTab(b, art.over, tabs.rest, tabs, x, w)
		end
	end
	-- Each choice in the look's button for its state: picked, held, under the mouse or at rest.
	local function Picks()
		local lit = Lit()
		for i, b in ipairs(buttons) do
			UI.SEGMENTED.Pick(b, picks, (i == lit and "lit") or (held == i and "down") or (over == i and "over") or "rest", wide[i])
		end
	end
	for i, label in ipairs(labels) do
		local b = CreateFrame("Button", nil, f)
		b:SetHeight(height)
		b:SetFrameLevel(f:GetFrameLevel() + 2)
		b.text = UI.Text(b, label, UI.SEGMENTED.text, true)
		b.text:SetPoint("CENTER")
		b:SetScript("OnEnter", function()
			over = i
			Inks()
			if picks then Picks() end
			if opts.tips and opts.tips[i] then UI.Tip(b, label, opts.tips[i]) end
		end)
		b:SetScript("OnLeave", function()
			over = nil
			Inks()
			if picks then Picks() end
			UI.TipHide(b)
		end)
		b:SetScript("OnMouseDown", function()
			held = i
			if picks then Picks() end
		end)
		b:SetScript("OnMouseUp", function()
			held = nil
			if picks then Picks() end
		end)
		b:SetScript("OnClick", function()
			if Lit() == i and not (opts.again and opts.again(i)) then return end
			set(i)
			f:Refresh()
		end)
		buttons[i] = b
	end
	f.buttons = buttons

	-- Each choice's width. Choices whose words don't fit an even share take what they need. The rest share
	-- what is left, so a long word costs the others no more than it must.
	local function Lay()
		local need, total = {}, 0
		for i, b in ipairs(buttons) do
			need[i] = math.ceil(b.text:GetStringWidth()) + air * 2
			total = total + need[i]
		end
		local room = math.max(width - inset * 2, total)
		local own, spare, free = {}, room, n
		local share = spare / free
		local again = true
		while again do
			again = false
			for i = 1, n do
				if not own[i] and need[i] > share then
					own[i], spare, free, again = true, spare - need[i], free - 1, true
				end
			end
			share = free > 0 and spare / free or 0
		end
		local x = inset
		for i, b in ipairs(buttons) do
			left[i], wide[i] = x, own[i] and need[i] or share
			b:SetWidth(wide[i])
			b:ClearAllPoints()
			b:SetPoint("LEFT", f, "LEFT", x, 0)
			x = x + wide[i]
		end
		f:SetWidth(room + inset * 2)
		if f.at then Place(f.at) end
		if tabs then LayTabs() end
		if picks then Picks() end
	end
	Lay()
	UI.KeyWords(f, Lay)
	-- The look's art on the choices, or the groove, the rim and the pill back.
	function f:Wear()
		local T = UI.LookSays(wears) or nil
		local was = tabs or picks
		tabs, picks = opts.pages and T or nil, not opts.pages and T or nil
		self.groove:SetShown(not T)
		self.shyBg:SetShown(not T)
		for _, e in ipairs(self.shyEdges) do e:SetShown(not T) end
		for _, b in ipairs(buttons) do
			if tabs and not b.shyTab then b.shyTab = UI.SEGMENTED.Art(b) end
			local art = b.shyTab
			if art and not tabs then
				for _, parts in pairs(art) do
					for k = 1, 3 do parts[k]:Hide() end
				end
				b.text:ClearAllPoints()
				b.text:SetPoint("CENTER")
			elseif art then
				for k = 1, 3 do
					art.over[k]:SetBlendMode("ADD")
					art.over[k]:SetAlpha(T.OVER)
				end
			end
			if not picks then UI.SEGMENTED.Unpick(b) end
		end
		if tabs then LayTabs() end
		if T or was then self:Refresh() end
	end
	UI.SEGMENTED.all[f] = true
	-- (Another least width: the choices share it again. A narrow card's switch takes its whole row.)
	function f:SetLeast(w)
		if math.abs(w - width) < 0.5 then return end
		width = w
		Lay()
	end

	function f:Refresh()
		local lit = Lit()
		local goal = (lit or 1) - 1
		-- (None lit: the pill goes, and comes back at the one picked next without gliding from where it stood.)
		self.pill:SetShown(lit ~= nil and not (tabs or picks))
		if tabs then Tabs() end
		if picks then Picks() end
		if not lit then self.at = nil end
		if not self.at or tabs or picks or not self:IsVisible() then
			Place(goal)
			self:SetScript("OnUpdate", nil)
		elseif self.at ~= goal then
			self:SetScript("OnUpdate", Glide)
		end
		Inks()
	end
	f:Refresh()
	if UI.LookSays(wears) then f:Wear() end
	return f
end

-- Switch: an on/off pill made of the slider's pieces. Its groove fills with the accent as the steel knob
-- slides across, the knob carries the accent's dot while on, and it lights and glows under the mouse as the
-- slider's does. Off, it is grey all through: groove, knob and glow carry none of the accent's hue. Dimmed (not
-- to be changed now) it carries none either way: on is a pale grey fill, so it reads as locked in any accent,
-- a ramp's too. The label is only used as the hover title.
-- The pill, and the knob's diameter; SPEED: it runs across in a seventh of a second.
local SWITCH = { W = 36, H = 18, KNOB = 14, SPEED = 7 }

function UI.Switch(parent, label, get, set, opts)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(SWITCH.W, SWITCH.H)
	local cap = SWITCH.H / 2
	-- The slider's groove in three pieces, its ends round.
	local function Groove(sub, color)
		local parts = {}
		for i, u in ipairs({ { 0, 0.25 }, { 0.75, 1 }, { 0.25, 0.75 } }) do
			local t = b:CreateTexture(nil, "BACKGROUND", nil, sub)
			UI.Mipped(t, Shy.MEDIA .. "SliderTrack")
			t:SetTexCoord(u[1], u[2], 0, 1)
			Theme.Tint(t, color, 1)
			parts[i] = t
		end
		local left, right, middle = parts[1], parts[2], parts[3]
		left:SetPoint("TOPLEFT")
		left:SetPoint("BOTTOMLEFT")
		left:SetWidth(cap)
		right:SetPoint("TOPRIGHT")
		right:SetPoint("BOTTOMRIGHT")
		right:SetWidth(cap)
		middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
		middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
		return parts
	end
	-- Off, the pill is the theme's steel with the accent's hue taken out, so it reads as off in any accent.
	-- run: the hue comes back as the knob runs across (the groove is under the fill by then, and stays grey).
	local function Hueless(color, run)
		return function()
			local r, g, bl = color[1], color[2], color[3]
			local y = 0.299 * r + 0.587 * g + 0.114 * bl
			return Blend(y, y, y, r, g, bl, (run and not b.dimmed) and b.pos or 0)
		end
	end
	local tone = {
		inset = Hueless(Theme.skin.inset), glow = Hueless(Theme.light),
		metal = Hueless(Theme.skin.metal, true), lit = Hueless(Theme.skin.lit, true),
		locked = Hueless(Theme.skin.lit),
	}
	local groove = Groove(0, tone.inset)
	local fill = Groove(1, Theme.Accent)
	-- The knob, its glow and its dot, at the slider's proportions.
	local function Piece(file, size, layer)
		local t = b:CreateTexture(nil, layer)
		UI.Mipped(t, Shy.MEDIA .. file)
		local s = floor(size * SWITCH.KNOB / SLIDER.knob + 0.5)
		t:SetSize(s, s)
		return t
	end
	local halo = Piece("Glow", SLIDER.halo, "BORDER")
	local knob = Piece("SliderKnob", SLIDER.knobArt, "ARTWORK")
	local dot = Piece("SliderDot", SLIDER.dot, "OVERLAY")
	Theme.Tint(dot, Theme.Accent, 1)
	halo:SetPoint("CENTER", knob, "CENTER")
	dot:SetPoint("CENTER", knob, "CENTER")
	UI.Concentric(knob, dot)
	b.groove, b.fill, b.knob, b.halo = groove[3], fill[3], knob, halo

	-- glow: the side the glow is tinted for (the accent once the knob is past the middle, grey light before).
	local over, held, glow = false, false, nil
	local function Look()
		local lit = (over or held) and not b.dimmed
		Theme.Tint(knob, lit and tone.lit or tone.metal, 1)
		-- (A tint sets the glow's alpha: tinted before it, and only when its side changes.)
		local on = b.pos >= 0.5
		if on ~= glow then
			glow = on
			Theme.Tint(halo, on and Theme.Accent or tone.glow, 1)
		end
		halo:SetAlpha(not lit and 0 or (held and 0.7 or 0.45))
	end
	-- The fill and the dot: the accent, or the pale grey while dimmed. (A tint sets the alpha: Place sets it after.)
	local worn
	local function Wear()
		local locked = b.dimmed and true or false
		if locked == worn then return end
		worn = locked
		local color = locked and tone.locked or Theme.Accent
		for _, t in ipairs(fill) do Theme.Tint(t, color, 1) end
		Theme.Tint(dot, color, 1)
	end
	local function Place(pos)
		Wear()
		b.pos = pos
		knob:SetPoint("CENTER", b, "LEFT", cap + pos * (SWITCH.W - 2 * cap), 0)
		for _, t in ipairs(fill) do t:SetAlpha(pos) end
		dot:SetAlpha(pos)
		Look()
	end
	Place(get() and 1 or 0)
	keyed[b] = function(self) Place(self.pos) end

	-- Run across to where get() says, then stop.
	local Run = Shy.Clocked("ui: a switch running", function(self, dt)
		local target = self.target
		local step = dt * SWITCH.SPEED
		Place(target > self.pos and min(target, self.pos + step) or max(target, self.pos - step))
		if self.pos == target then self:SetScript("OnUpdate", nil) end
	end)

	function b:Refresh()
		self.target = get() and 1 or 0
		if self.pos ~= self.target then
			if self:IsVisible() then self:SetScript("OnUpdate", Run) else Place(self.target) end
		end
		SetDimmed(self, not IsEnabled(opts))
		if (self.dimmed and true or false) ~= worn then Place(self.pos) end
		Look()
	end
	-- Turned: the setting set the other way, then the switch drawn from what get() says now.
	function b:Toggle()
		if self.dimmed then return end
		set(not get())
		Sound(get() and "IG_MAINMENU_OPTION_CHECKBOX_ON" or "IG_MAINMENU_OPTION_CHECKBOX_OFF")
		self:Refresh()
	end
	b:SetScript("OnClick", b.Toggle)
	b:SetScript("OnEnter", function() over = true; Look() end)
	b:SetScript("OnLeave", function() over = false; Look() end)
	b:SetScript("OnMouseDown", function() held = true; Look() end)
	b:SetScript("OnMouseUp", function() held = false; Look() end)
	-- Hidden while held, or while running: no OnMouseUp follows, and it stands where it was going.
	b:SetScript("OnHide", function(self)
		held = false
		self:SetScript("OnUpdate", nil)
		if self.target then Place(self.target) end
		Look()
	end)
	AttachHelp(b, label or "", opts)
	return b
end
UI.SWITCH = SWITCH

-- A switch row: its words at the left, the switch at the right end, and the whole row a click that turns it. Every
-- on/off row outside the Settings room is one (the Settings room lays its own row round the same switch, as does a
-- menu). Under the mouse anywhere on the row, the switch lights.
--   UI.SwitchRow(parent, label, get, set, opts) -> row
--     opts.width: the row's (default: its words, GAP and the switch, kept so as the font changes); opts.height
--     (SWITCH_ROW.H); opts.inset: from each end (0); opts.size: the words' type; opts.enabled() -> bool; opts.desc:
--     a hover's line under the label.
--   row.text, row.switch; row:Refresh(); row:Least() -> the least width that keeps its words whole
local SWITCH_ROW = { H = 22, GAP = 8 }
UI.SWITCH_ROW = SWITCH_ROW
function UI.SwitchRow(parent, label, get, set, opts)
	opts = opts or {}
	local inset = opts.inset or 0
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(opts.height or SWITCH_ROW.H)
	row.switch = UI.Switch(row, label, get, set, { enabled = opts.enabled })
	row.switch:SetPoint("RIGHT", -inset, 0)
	-- (The row takes the mouse for it: one target, one hover.)
	row.switch:EnableMouse(false)
	row.text = UI.Text(row, label or "", opts.size)
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	row.text:SetPoint("LEFT", inset, 0)
	row.text:SetPoint("RIGHT", row.switch, "LEFT", -SWITCH_ROW.GAP, 0)
	function row:Least()
		return 2 * inset + math.ceil(self.text:GetUnboundedStringWidth() or 0) + SWITCH_ROW.GAP + SWITCH.W
	end
	if opts.width then
		row:SetWidth(opts.width)
	else
		row:SetWidth(row:Least())
		UI.KeyWords(row, function(self) self:SetWidth(self:Least()) end)
	end
	function row:Refresh()
		self.switch:Refresh()
		-- (Dimmed as the switch is: the words fade with it.)
		self.text:SetAlpha(self.switch.dimmed and 0.4 or 1)
	end
	-- The row stands for its switch: a click turns it, the mouse anywhere on it lights it.
	-- (Turned straight through its switch: a button that takes no mouse is no target for a click of its own.)
	row:RegisterForClicks("LeftButtonUp")
	row:SetScript("OnClick", function(self) self.switch:Toggle() end)
	row:SetScript("OnEnter", function(self) self.switch:GetScript("OnEnter")(self.switch) end)
	row:SetScript("OnLeave", function(self) self.switch:GetScript("OnLeave")(self.switch) end)
	AttachHelp(row, label or "", opts)
	row:Refresh()
	return row
end
