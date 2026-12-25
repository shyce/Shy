-- Shy.UI's fields and switches: UI.Settle, UI.Input, UI.Typeahead, UI.Segmented, UI.SegmentedNeeds, UI.Switch and
-- UI.SwitchRow.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.floor, math.max, math.min
local AttachHelp, Blend, IsEnabled, SLIDER, SetDimmed = P.AttachHelp, P.Blend, P.IsEnabled, P.SLIDER, P.SetDimmed
local Sound, keyed = P.Sound, P.keyed

-- Calls tell(text) once the player stops typing, not at every key.
--   local Typed, Now, Waits = UI.Settle(edit, tell[, seconds][, current])
--       Typed()    call it when a key changes the text. Runs `tell` after `seconds` (REST), or right away if the box was
--                  emptied or `seconds` is 0.
--       Now()      runs `tell` right away, unless the text is the same as last time
--       Waits()    true while a change is waiting
--       current()  returns the value to compare with, if it can also change some other way
-- Any mouse click runs what's waiting first, so a button pressed right after typing sees the new text.
local settle = { REST = 0.2, at = setmetatable({}, { __mode = "k" }), waiting = {}, heard = false,
	ears = CreateFrame("Frame") }
UI.settling = CreateFrame("Frame")
UI.settling.ears = settle.ears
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

-- A text field. Calls set(text) on Enter or when it loses focus. Escape puts the old text back. `label` can be nil.
-- opts.placeholder = function() -> text shown while empty
-- opts.live = true: also calls set while typing (UI.Settle). opts.settle = 0: at every key.
-- opts.maxLetters (200)

function UI.Input(parent, label, get, set, opts)
	opts = opts or {}
	local width = opts.width or 260

	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, label and 46 or 24)
	if label then
		f.label = UI.Text(f, label)
		f.label:SetPoint("TOPLEFT")
	end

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
	local function Hint()
		placeholder:SetText(opts.placeholder and opts.placeholder() or "")
		placeholder:SetShown(box:GetText() == "")
	end
	Hint()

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
	-- `was` is the text from before editing. In a live field, get() already returns the new one.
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

-- A text field with a list of suggestions under it. Clicking the field lists everything, and typing narrows it. Enter or
-- Tab takes the lit row (the top one at first), Up and Down move it. Esc closes the list, then leaves the field.
--   UI.Typeahead(parent, get, set, opts) -> f   f.box: the edit box. f:Refresh(), f:Close() (the list).
--   opts.list(text) -> UI.Menu items matching `text` ("" for all). Each item's `value` is the text it fills in.
--   opts.picked(value)   called after a row is taken
--   opts.tab()           called on Tab when the list has nothing to take
--   opts.rows            rows shown before the list scrolls (8)
--   opts.placeholder, opts.maxLetters, opts.width   as in UI.Input
-- caret, cross: the widths of the two buttons at the right end. art: their glyphs' size.
local TYPEAHEAD = { caret = 24, cross = 20, art = 16, inset = 8 }
function UI.Typeahead(parent, get, set, opts)
	opts = opts or {}
	local f = UI.Input(parent, nil, get, set, {
		live = true, settle = 0, maxLetters = opts.maxLetters, placeholder = opts.placeholder, width = opts.width,
	})
	local box = f.box
	box:ClearAllPoints()
	box:SetAllPoints()
	local shape = { fit = true, rows = opts.rows or 8, refill = true }
	-- Whether the text was typed since the last pick. Only then does it narrow the list.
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
	-- Shows the clear button if there's text, and keeps the text clear of it.
	local function Crossed()
		local any = box:GetText() ~= ""
		cross:SetShown(any)
		box:SetTextInsets(TYPEAHEAD.inset, TYPEAHEAD.caret + (any and TYPEAHEAD.cross or 0) + 2, 0, 0)
	end
	local refresh = f.Refresh
	function f:Refresh()
		refresh(self)
		-- The text was set by code, not typed.
		if not box:HasFocus() then typing = false end
		Crossed()
	end
	local function Look()
		local open = UI.MenuOwner() == f
		Theme.Tint(caret.glyph, (open or caret:IsMouseOver()) and C.text or C.dim)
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
	-- Opens or updates the list for `text`, or for what was typed if nil. Lights the row matching the current text, or
	-- else the top one.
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
	-- On focus, an empty field opens its list. A filled one selects its text, so typing replaces it.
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

-- UI.Segmented: a row of choices, with the picked one on a sliding highlight.
--   UI.Segmented(parent, labels, get, set, opts) -> f
--   get() -> the picked index, or false for none. set(index) runs when another is clicked. f:Refresh() reads get again.
--   opts.width     the least it takes (120). It grows if the text needs more.
--   opts.height    22
--   opts.tips      { [index] = tooltip }
--   opts.pages     true if each choice opens a page under the row. A look with art for tabs then uses it (its `tabs`).
--                  Otherwise it uses its small buttons (`picks`), if it has any.
--   opts.sized()   called when a font change altered f.needs, the least width for its text
--   opts.again(index) -> true to run set(index) for a click on the picked one too
--   f:SetLeast(width)   changes opts.width
-- UI.SegmentedNeeds(labels) -> the width at which all choices are equally wide and every one fits. Ask again when the
-- font changes (SHY_FONT).
UI.SEGMENTED = { inset = 2, air = 6, text = UI.TYPE.note }   -- inset: around the highlight. air: least room on each side of the text.

do
	local ruler
	local words = {}   -- label -> its width in the current font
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

	-- The textures for a choice drawn as a tab: a left end, a middle and a right end for each state.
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
	-- Lays out one state's textures for a tab `w` wide, `x` from the left edge of button `b`. T: the look's `tabs`.
	-- spec: T.rest or T.lit. If the two ends would overlap, both are cropped to meet.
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
	-- Draws button `b`, `w` wide, with the look's small button art. P: the look's `picks`. state: "lit", "down", "over" or
	-- "rest". Does nothing if neither the state nor the width changed.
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
	-- Hides that art.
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
	local inset, ease = UI.SEGMENTED.inset, 16   -- ease: the highlight's speed, as in UI.MOTION.slide
	local air = UI.SEGMENTED.air
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, height)
	f.groove = f:CreateTexture(nil, "BACKGROUND")
	f.groove:SetAllPoints()
	Theme.Paint(f.groove, C.bg, 0.9)
	UI.Skin(f)
	UI.SetBorder(f, Theme.skin.metal)
	f.pill = f:CreateTexture(nil, "ARTWORK")
	Theme.Paint(f.pill, Theme.Accent)
	f.at = nil                                -- the highlight's position: 0 is the first choice, 1.5 halfway from second to third
	local over = nil                          -- the hovered choice
	local left, wide = {}, {}                 -- each choice's left edge and width (Lay)
	local held = nil                          -- the pressed choice
	local wears = opts.pages and "tabs" or "picks"
	local tabs, picks = nil, nil              -- the look's art, if it has any. Only one is ever set.

	local function Place(at)
		f.at = at
		local k = math.floor(at) + 1
		local j, t = math.min(k + 1, n), at - (k - 1)
		f.pill:ClearAllPoints()
		-- Whole pixels, so the gap above it is as high as the one below.
		local x, gap = left[k] + (left[j] - left[k]) * t, UI.Px(inset, UI.Per(f), 1)
		f.pill:SetPoint("TOPLEFT", f, "TOPLEFT", x, -gap)
		f.pill:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, gap)
		f.pill:SetWidth(wide[k] + (wide[j] - wide[k]) * t)
	end
	-- The picked choice, or nil for none.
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
	-- Shows each tab's art for its state. A picked tab's text sits at another height.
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
	-- tabs.APART: the gap between two tabs.
	local function LayTabs()
		local S = UI.SEGMENTED
		for i, b in ipairs(buttons) do
			local art, x, w = b.shyTab, tabs.APART / 2, wide[i] - tabs.APART
			S.LayTab(b, art.rest, tabs.rest, tabs, x, w)
			S.LayTab(b, art.lit, tabs.lit, tabs, x, w)
			S.LayTab(b, art.over, tabs.rest, tabs, x, w)
		end
	end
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

	-- Works out each choice's width. They're equal, except that a label too long for that gets what it needs and the
	-- rest share what's left.
	local function Lay()
		local need, total = {}, 0
		for i, b in ipairs(buttons) do
			need[i] = math.ceil(b.text:GetStringWidth()) + air * 2
			total = total + need[i]
		end
		local room = math.max(width - inset * 2, total)
		f.needs = total + inset * 2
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
	UI.KeyWords(f, function()
		local was = f.needs
		Lay()
		if opts.sized and f.needs ~= was then opts.sized() end
	end)
	-- Switches between the look's art and ours when the look changes.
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
	function f:SetLeast(w)
		if math.abs(w - width) < 0.5 then return end
		width = w
		Lay()
	end

	function f:Refresh()
		local lit = Lit()
		local goal = (lit or 1) - 1
		-- With none picked the highlight hides, and it won't slide to the next one picked.
		self.pill:SetShown(lit ~= nil and not (tabs or picks))
		if tabs then Tabs() end
		if picks then Picks() end
		if not lit then
			self.at = nil
			self:SetScript("OnUpdate", nil)
		elseif not self.at or tabs or picks or not self:IsVisible() then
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

-- UI.Switch: an on/off switch made from the slider's art. The label is only its tooltip's title.
-- The accent color shows only while it's on and can be changed. Off is grey, and so is a dimmed one, even when on.
-- KNOB: its width. SPEED: crossings per second.
local SWITCH = { W = 36, H = 18, KNOB = 14, SPEED = 7 }

function UI.Switch(parent, label, get, set, opts)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(SWITCH.W, SWITCH.H)
	local cap = SWITCH.H / 2
	-- Returns the left end, right end and middle, in that order.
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
	-- A color function for `color` in grey. With `run`, its hue comes back as the switch moves to on.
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
	-- `size` is for the slider's knob, scaled to this one.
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

	-- glow: whether the glow has the accent color now, or grey. It changes when the knob passes the middle.
	local over, held, glow = false, false, nil
	local function Look()
		local lit = (over or held) and not b.dimmed
		Theme.Tint(knob, lit and tone.lit or tone.metal, 1)
		-- Tinting sets alpha too, so do it before SetAlpha.
		local on = b.pos >= 0.5
		if on ~= glow then
			glow = on
			Theme.Tint(halo, on and Theme.Accent or tone.glow, 1)
		end
		halo:SetAlpha(not lit and 0 or (held and 0.7 or 0.45))
	end
	-- Colors the fill and dot: the accent, or grey while dimmed. Place sets their alpha after.
	local worn
	local function Wear()
		local locked = b.dimmed and true or false
		if locked == worn then return end
		worn = locked
		local color = locked and tone.locked or Theme.Accent
		for _, t in ipairs(fill) do Theme.Tint(t, color, 1) end
		Theme.Tint(dot, color, 1)
	end
	-- pos: 0 off, 1 on.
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
	-- Hiding a pressed button sends no OnMouseUp. Hiding one mid-slide finishes the slide.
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

-- UI.SwitchRow: a label with a switch at the right end. Clicking anywhere on the row flips it. Use it for every on/off
-- row outside Settings and menus, which use other row widgets.
--   UI.SwitchRow(parent, label, get, set, opts) -> row
--     opts.width: default fits the text and the switch    opts.height: SWITCH_ROW.H
--     opts.inset: room at each end (0)                    opts.size: the font size
--     opts.enabled() -> bool                              opts.desc: a tooltip line under the label
--   row.text, row.switch, row:Refresh(), row:Least() -> the least width that doesn't cut the text
local SWITCH_ROW = { H = 22, GAP = 8 }
UI.SWITCH_ROW = SWITCH_ROW
function UI.SwitchRow(parent, label, get, set, opts)
	opts = opts or {}
	local inset = opts.inset or 0
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(opts.height or SWITCH_ROW.H)
	row.switch = UI.Switch(row, label, get, set, { enabled = opts.enabled })
	row.switch:SetPoint("RIGHT", -inset, 0)
	row.switch:EnableMouse(false)   -- the row takes the mouse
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
		self.text:SetAlpha(self.switch.dimmed and 0.4 or 1)
	end
	-- Call Toggle, not Click: the switch has its mouse turned off.
	row:RegisterForClicks("LeftButtonUp")
	row:SetScript("OnClick", function(self) self.switch:Toggle() end)
	row:SetScript("OnEnter", function(self) self.switch:GetScript("OnEnter")(self.switch) end)
	row:SetScript("OnLeave", function(self) self.switch:GetScript("OnLeave")(self.switch) end)
	AttachHelp(row, label or "", opts)
	row:Refresh()
	return row
end
