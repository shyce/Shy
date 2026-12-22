-- Edit Mode's Layout window: your layouts, when each comes up, and their codes.
--
-- The rail's first button names the layout you're on. It opens one window under the rail, in the look. Nothing of
-- it is on the screen until then. The button again, Esc or a click anywhere else closes it.
--
-- Left, your layouts: this character's, every character's, the game's own. A click wears one at once, and it waits
-- for Save like a move (Shy.Layouts.Wear). A row says when it comes up by itself. Its caret opens what can be done
-- with that one: rename it, copy its code, delete it. One of the game's is offered only what works on it. Under
-- the list: New, which makes a layout of the one you're on, and Paste a code.
--
-- Right, tabs. Another addon's come first, in the order told (the console's), then ours:
--   Comes up   which layout a party, a dungeon, a raid or a battleground brings (Shy.Moments)
--   Share      a layout's code to copy and a friend's to paste. What a code would do is said before it is taken
--
-- A code pasted may be the game's own text or one of ours. The game's becomes a new layout under a name you give.
-- Ours is a whole setup: it opens the window a setup is shared through, which says what it holds.
--
--   Shy.Layouts.Tab(key, label, make)   a tab of yours. make(parent) -> a frame, made once, with f:Lay(width, height),
--                                       f:Needs(width) -> the height it asks for, f:Least() -> its least width;
--                                       f:Refresh() if it has one, as its tab is shown
--   Shy.Layouts.Picker.Open()   .Close()   .Toggle()   .Shown()   .Refresh()
--   .Show(key)                the tab shown: a key told to Tab, "moments" or "share"
--   .Go(item)                 as a click on a layout's row;   .Menu(item) -> what its caret offers
--   .Do(what [, key])         "new", "rename", "delete", "copy": for that layout (none: the one you're on)
--   .Paste(text)              as text put in Share's paste field
--   .Take()                   the form in front carried out;   .Leave()   put away
--   .State() -> window, form  for whoever looks

local Shy = Shy
local HUD, UI, Theme = Shy.HUD, Shy.UI, Shy.Theme
local Lay = Shy.Layouts
local C = UI.colors
local max, min, ceil = math.max, math.min, math.ceil

local P = {}
Lay.Picker = P

-- WIDE: the window's body. SIDE, SIDE_LEAST: the list's column. TABS: what the tabs keep while the column can give
-- way. MAIN: the least the tabs are laid out in.
-- PAD: round the list and round the tabs. IN: a row's reach past its words. ROW, TWO: a layout's row, and one with
-- its note under its name. HEAD: a group's name. TALL: a field or a button. STRIP: the tabs. FLOOR: the least it is
-- tall. OFF: under the rail. EDGE: kept off the screen's edge. WORDS: what a button is wider than its words.
-- MORE, CARET: a row's caret and the room it takes. LINE: a row of a tab. PART: between two parts of a tab.
-- LEVEL: over the rail. LEAST: as short as it gets on a screen with no room.
local K = { WIDE = 880, SIDE = 290, SIDE_LEAST = 220, TABS = 560, MAIN = 248, PAD = 12, IN = 4, ROW = 22, TWO = 36, HEAD = 20, GAP = 6,
	TALL = 24, STRIP = 28, FLOOR = 300, LEAST = 160, OFF = 4, EDGE = 8, WORDS = 22, MORE = 22, CARET = 10, LINE = 28,
	PART = 14, NAME = UI.TYPE.body, SMALL = UI.TYPE.note, TAB = UI.TYPE.label, LEVEL = 30 }
local SECTION = { character = "This character", account = "Every character", preset = "The game's" }
local KINDS = { "character", "account" }
local KIND_WORDS = { "This character", "Every character" }
local WORDS = {
	used = "in use",
	preset = "The game's own can't be changed. New makes one of yours from it.",
	copy = "Press Ctrl+C. It pastes into anyone's Edit Mode.",
	code = "It pastes into anyone's Edit Mode.",
	unsaved = "What you just changed isn't in it until you press Done.",
	paste = "Paste a code here (Ctrl+V)",
	add = "A layout for the game's Edit Mode. Name it and you go to it.",
	setup = "That's a whole setup. The sharing window has it.",
	whole = "Your look, layout and settings travel as a setup code.",
	moments = "A layout can come up by itself. When the moment passes, you're back on the one you were on.",
	leave = "Leave it",
	order = "If two fit: battleground, raid, dungeon, party.",
	paused = "Switching is off until you log in.",
}

local win
local told = {}       -- the tabs other addons told, in order: { key, label, make, frame }
local form            -- the form in front: nil, "new", "rename", "delete" (under the list), "add" (on Share)
local typed, kind = "", 2
local target          -- the key of the layout the form is about
local pasted          -- a layout read from a pasted code, waiting for its name
local shown           -- the tab shown, by its key
local share = {}      -- Share's page: key (whose code stands there; nil: the one you're on), code, pressed, said, alert

local function Moments() return Shy.Moments end
local function Rail() return HUD.Bar end

local function Say(text, alert)
	if not win then return end
	win.said, win.alert = text, text ~= nil and alert or nil
end

local function Tell(text, alert)
	share.said, share.alert = text, text ~= nil and alert or nil
end

---------------------------------------------------------------------------
-- The pieces it is made of
---------------------------------------------------------------------------

-- A button as wide as its words, or as `least`.
local function Fit(b, text, least)
	b.text:SetWidth(0)
	b.text:SetText(text)
	b:SetWidth(max(least or 0, ceil(b.text:GetStringWidth() or 0) + K.WORDS))
	b:SetLabel(text)
end

local function Button(parent, text, fn)
	local b = UI.Button(parent, text, nil, fn)
	b:SetHeight(K.TALL)
	Fit(b, text)
	return b
end

local function Field(parent, get, set, opts)
	local field = UI.Input(parent, nil, get, set, opts)
	field:SetHeight(K.TALL)
	field.box:SetHeight(K.TALL)
	return field
end

-- Words that take as many lines as they need.
local function Line(parent, size, color)
	local text = UI.Text(parent, "", size or K.SMALL, false, color or C.dim)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	return text
end

local function Heading(parent, words)
	return UI.Text(parent, words or "", K.SMALL, true, C.dim)
end

-- A widget stood at (x, y) from its parent's top left, `width` wide where one is given. Hidden: put away.
local function Put(widget, parent, x, y, width, on)
	widget:SetShown(on ~= false)
	if on == false then return end
	widget:ClearAllPoints()
	widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	if width then widget:SetWidth(width) end
end

local function Tall(text)
	return text:GetStringHeight() or K.SMALL
end

-- A name field with what stands in it selected, the keyboard in it.
local function Edit(field, text)
	field.box:SetText(text or "")
	field.box:SetFocus()
	field.box:HighlightText()
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local function Over(row)
	row.light:Set(row.over or row.more.over, row.item ~= nil and row.item.active)
	UI.Tint(row.more.glyph, (row.more.over and C.text) or C.dim)
end

local function Row(i)
	local row = win.rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, win.side)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row.light = UI.RowLight(row)
	row.name = UI.Text(row, "", K.NAME, false, C.text)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.note = UI.Text(row, "", K.SMALL, false, C.dim)
	row.note:SetWordWrap(false)
	-- What can be done with this one: its caret, or a right click anywhere on it.
	local more = CreateFrame("Button", nil, row)
	more:SetSize(K.MORE, K.ROW)
	more:SetPoint("TOPRIGHT")
	more.glyph = more:CreateTexture(nil, "ARTWORK")
	UI.Mipped(more.glyph, Shy.MEDIA .. "GlyphCaret")
	more.glyph:SetSize(K.CARET, K.CARET)
	more.glyph:SetPoint("CENTER", 0, -1)
	row.more = more
	local function Open()
		if row.item then UI.Menu(more, P.Menu(row.item), { align = "RIGHT", row = row }) end
	end
	more:SetScript("OnEnter", function(self)
		self.over = true
		Over(row)
	end)
	more:SetScript("OnLeave", function(self)
		self.over = nil
		Over(row)
	end)
	more:SetScript("OnClick", Open)
	row:SetScript("OnEnter", function(self)
		self.over = true
		Over(self)
	end)
	row:SetScript("OnLeave", function(self)
		self.over = nil
		Over(self)
	end)
	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then Open() else P.Go(self.item) end
	end)
	win.rows[i] = row
	return row
end

local function Note(item)
	if item.active then return WORDS.used end
	local m = Moments()
	return m and m.Says and m.Says(item.key) or ""
end

-- The rows, top down. Returns how far down they end.
local function List(items, wide)
	local y, rows, heads, last = -K.PAD, 0, 0, nil
	local inner = wide - 2 * K.IN
	for _, item in ipairs(items) do
		if item.kind ~= last then
			last, heads = item.kind, heads + 1
			local head = win.heads[heads]
			if not head then
				head = Heading(win.side)
				win.heads[heads] = head
			end
			head:SetText(SECTION[item.kind])
			Put(head, win.side, K.PAD, y - 4)
			y = y - K.HEAD
		end
		rows = rows + 1
		local row = Row(rows)
		row.item = item
		row.name:SetText(item.name)
		UI.Ink(row.name, not item.usable and C.dim or item.active and C.head or C.text)
		row.note:SetText(Note(item))
		local left = UI.ROW_INSET + 2
		local name, note = row.name:GetStringWidth() or 0, row.note:GetStringWidth() or 0
		local room = inner - left - K.MORE
		-- Its note beside its name, or under it where the two don't fit one line.
		local two = note > 0 and name + K.GAP + note > room
		row.name:ClearAllPoints()
		row.note:ClearAllPoints()
		if two then
			row.name:SetPoint("TOPLEFT", left, -4)
			row.note:SetPoint("BOTTOMLEFT", left, 4)
		else
			row.name:SetPoint("LEFT", left, 0)
			row.note:SetPoint("RIGHT", row.more, "LEFT", 0, 0)
		end
		row.name:SetWidth(two and room or max(1, room - (note > 0 and note + K.GAP or 0)))
		row:SetHeight(two and K.TWO or K.ROW)
		row.more:SetHeight(two and K.TWO or K.ROW)
		Put(row, win.side, K.IN, y, inner)
		Over(row)
		y = y - (two and K.TWO or K.ROW)
	end
	for i = rows + 1, #win.rows do
		win.rows[i].item = nil
		win.rows[i]:Hide()
	end
	for i = heads + 1, #win.heads do win.heads[i]:Hide() end
	return y
end

-- What stands under the list, by the form in front. Returns how far down it ends.
local function Foot(y, wide, active)
	local side, inner = win.side, wide - 2 * K.PAD
	local under = form == "new" or form == "rename" or form == "delete"
	local function Down(tall) y = y - tall - K.GAP end

	-- The one you're on, when it is one of the game's.
	local preset = not under and active ~= nil and active.kind == "preset"
	Put(win.about, side, K.PAD, y, inner, preset)
	if preset then
		win.about:SetText(WORDS.preset)
		Down(Tall(win.about))
	end

	-- The two share the column. One whose words need more than half takes it from the other.
	local paste = max((inner - K.GAP) / 2, win.paste.least)
	local new = max(win.new.least, inner - K.GAP - paste)
	Put(win.new, side, K.PAD, y, new, not under)
	Put(win.paste, side, K.PAD + new + K.GAP, y, paste, not under)
	win.new:SetUsable(active ~= nil)
	if not under then Down(K.TALL) end

	local named = form == "new" or form == "rename"
	Put(win.name, side, K.PAD, y, inner, named)
	if named then Down(K.TALL) end
	Put(win.kind, side, K.PAD, y, nil, form == "new")
	if form == "new" then
		win.kind:SetLeast(inner)
		win.kind:Refresh()
		Down(K.TALL)
	end
	Put(win.ask, side, K.PAD, y, inner, form == "delete")
	if form == "delete" then
		local row = Lay.Find(target)
		win.ask:SetText(("Delete %s? It can't be brought back."):format(row and row.name or "it"))
		Down(Tall(win.ask))
	end
	if under then
		Fit(win.go, form == "new" and "Make" or form == "rename" and "Rename" or "Delete")
		Fit(win.cancel, form == "delete" and "Keep it" or "Cancel")
	end
	Put(win.go, side, K.PAD, y, nil, under)
	Put(win.cancel, side, K.PAD + win.go:GetWidth() + K.GAP, y, nil, under)
	if under then Down(K.TALL) end

	local said = win.said
	Put(win.says, side, K.PAD, y, inner, said ~= nil)
	if said then
		win.says:SetText(said)
		UI.Ink(win.says, win.alert and C.alert or C.dim)
		Down(Tall(win.says))
	end
	return y
end

---------------------------------------------------------------------------
-- Comes up
---------------------------------------------------------------------------

local function MomentsPage(parent)
	local m = Moments()
	local f = CreateFrame("Frame", nil, parent)
	f.lead = Line(f, K.NAME, C.text)
	f.lead:SetText(WORDS.moments)
	f.rows = {}
	-- The layout a moment brings now, if it is still there.
	local function Held(moment)
		local key = m.Holder(moment)
		return key and Lay.Find(key) or nil
	end
	-- A moment's choices: Leave it, then every layout it could bring.
	local function Choices(moment)
		local held = Held(moment)
		local items = { { text = WORDS.leave, on = held == nil, click = function() m.Give(moment, nil) end } }
		for _, row in ipairs(Lay.List()) do
			if row.key and (row.usable or (held and held.key == row.key)) then
				items[#items + 1] = { text = row.name, on = held ~= nil and held.key == row.key, click = function() m.Give(moment, row.key) end }
			end
		end
		return items
	end
	-- (The smaller moment first: a party, then a dungeon, a raid, a battleground.)
	local label = 0
	for i = #m.LIST, 1, -1 do
		local moment = m.LIST[i]
		local row = { key = moment.key }
		row.name = UI.Text(f, moment.text, K.NAME, false, C.text)
		row.items = function() return Choices(moment.key) end
		-- (As wide as the layout's name: a name is never cut.)
		row.pick = UI.MenuButton(f, { plate = true, height = K.TALL, menu = { fit = true }, items = row.items })
		label = max(label, row.name:GetStringWidth() or 0)
		f.rows[#f.rows + 1] = row
	end
	f.order = Line(f)
	f.resume = Button(f, "Turn it on", function()
		m.Resume()
		P.Refresh()
	end)

	function f:Least() return K.MAIN end
	function f:Needs(width)
		self.lead:SetWidth(width)
		return Tall(self.lead) + K.PART + #self.rows * K.LINE + K.GAP + K.TALL
	end
	function f:Lay(width)
		self.lead:SetWidth(width)
		Put(self.lead, self, 0, 0)
		local y = -(Tall(self.lead) + K.PART)
		-- Each choice after the longest moment's name.
		local x = ceil(label) + K.PART
		for _, row in ipairs(self.rows) do
			local held = Held(row.key)
			row.name:ClearAllPoints()
			row.name:SetPoint("LEFT", self, "TOPLEFT", 0, y - K.TALL / 2)
			row.pick:SetLabel(held and held.name or WORDS.leave, nil, width - x)
			Put(row.pick, self, x, y)
			y = y - K.LINE
		end
		y = y - K.GAP
		local paused = m.Paused()
		Fit(self.resume, "Turn it on")
		Put(self.resume, self, width - self.resume:GetWidth(), y, nil, paused)
		self.order:SetWidth(paused and width - self.resume:GetWidth() - K.GAP or width)
		self.order:ClearAllPoints()
		self.order:SetPoint("LEFT", self, "TOPLEFT", 0, y - K.TALL / 2)
		self.wide = width
	end
	function f:Refresh()
		self.order:SetText(m.Paused() and WORDS.paused or WORDS.order)
		if self.wide then self:Lay(self.wide) end
	end
	return f
end

---------------------------------------------------------------------------
-- Share
---------------------------------------------------------------------------

-- The layout whose code stands on the page: the one a row's menu asked for while it is there, else the one you're on.
local function Shared()
	local row = share.key and Lay.Find(share.key) or nil
	if not row then share.key = nil end
	return row or Lay.Active()
end

local function SharePage(parent)
	local f = CreateFrame("Frame", nil, parent)
	f.of = Heading(f)
	f.code = Field(f, function() return share.code or "" end, function() end, { maxLetters = Lay.LIMIT.text + 8 })
	-- (Typing would take what is selected away: it is put back, selected.)
	f.code.box:HookScript("OnTextChanged", function(self, user)
		if not (user and share.code) then return end
		self:SetText(share.code)
		self:HighlightText()
	end)
	f.code.box:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
	f.copy = Button(f, "Copy code", function() P.Do("copy", share.key) end)
	f.how = Line(f)

	f.friend = Heading(f, "A friend's code")
	local limit = max(Lay.LIMIT.text, Shy.Share and Shy.Share.LIMIT and Shy.Share.LIMIT.code or 0)
	f.paste = Field(f, function() return "" end, function(text) P.Paste(text) end,
		{ live = true, maxLetters = limit, placeholder = function() return WORDS.paste end })
	f.says = Line(f, K.NAME, C.text)
	f.name = Field(f, function() return typed end, function(text) typed = text end,
		{ live = true, maxLetters = Lay.LIMIT.name, placeholder = function() return "Name" end })
	f.name.box:HookScript("OnEnterPressed", function() P.Take() end)
	f.kind = UI.Segmented(f, KIND_WORDS, function() return kind end, function(i) kind = i end,
		{ width = UI.SegmentedNeeds(KIND_WORDS), height = K.TALL })
	f.go = Button(f, "Add", function() P.Take() end)
	f.go:SetPrimary(true)
	f.cancel = Button(f, "Cancel", function() P.Leave() end)

	f.whole = Line(f)
	f.whole:SetText(WORDS.whole)
	f.setup = Button(f, "Share your setup", function()
		local window = Shy.Share and Shy.Share.Window
		if window then window.Open("copy") end
	end)

	function f:Least() return K.MAIN end
	-- (The most it is tall: a code read and waiting for its name, a line said under it.)
	function f:Needs()
		return K.HEAD + K.TALL + K.GAP + K.SMALL + K.PART + K.HEAD + K.TALL + K.GAP + 2 * (K.NAME + 4) + K.GAP + K.TALL
			+ K.PART + K.TALL
	end
	function f:Lay(width)
		local y = 0
		local function Down(tall, gap) y = y - tall - (gap or K.GAP) end
		Put(self.of, self, 0, y - 4)
		Down(K.HEAD, 0)
		Fit(self.copy, "Copy code")
		Put(self.code, self, 0, y, width - self.copy:GetWidth() - K.GAP)
		Put(self.copy, self, width - self.copy:GetWidth(), y)
		Down(K.TALL)
		Put(self.how, self, 0, y, width)
		Down(Tall(self.how), K.PART)

		Put(self.friend, self, 0, y - 4)
		Down(K.HEAD, 0)
		Put(self.paste, self, 0, y, width)
		Down(K.TALL)
		local said = share.said
		Put(self.says, self, 0, y, width, said ~= nil)
		if said then Down(Tall(self.says)) end
		-- A code read: its name, whose it is, and the two buttons, on one line where there is room.
		local adding = form == "add"
		if adding then
			Fit(self.go, "Add")
			Fit(self.cancel, "Cancel")
		end
		local buttons = self.go:GetWidth() + K.GAP + self.cancel:GetWidth()
		local one = width - self.kind:GetWidth() - buttons - 2 * K.GAP >= 140
		Put(self.name, self, 0, y, one and width - self.kind:GetWidth() - buttons - 2 * K.GAP or width, adding)
		if adding and not one then Down(K.TALL) end
		Put(self.kind, self, one and width - self.kind:GetWidth() - buttons - K.GAP or 0, y, nil, adding)
		Put(self.go, self, width - buttons, y, nil, adding)
		Put(self.cancel, self, width - self.cancel:GetWidth(), y, nil, adding)
		if adding then
			self.kind:Refresh()
			Down(K.TALL)
		end

		-- Your whole setup, at the foot.
		local door = Shy.Share ~= nil and Shy.Share.Window ~= nil
		self.setup:SetShown(door)
		self.whole:SetShown(door)
		if door then
			Fit(self.setup, "Share your setup")
			self.setup:ClearAllPoints()
			self.setup:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
			self.whole:SetWidth(width - self.setup:GetWidth() - K.GAP)
			self.whole:ClearAllPoints()
			self.whole:SetPoint("LEFT", self, "BOTTOMLEFT", 0, K.TALL / 2)
		end
		self.wide = width
	end
	function f:Refresh()
		local row = Shared()
		local code = row and Lay.Export(row.index) or nil
		share.code = code
		self.of:SetText(row and (row.name .. " as a code") or "A code")
		self.copy:SetUsable(code ~= nil)
		if not self.code.box:HasFocus() or self.code.box:GetText() ~= (code or "") then self.code.box:SetText(code or "") end
		local editor = HUD.Editor
		local waits = editor ~= nil and editor.Pending ~= nil and editor.Pending()
		self.how:SetText((share.pressed and WORDS.copy or WORDS.code) .. (waits and " " .. WORDS.unsaved or ""))
		self.says:SetText(share.said or "")
		UI.Ink(self.says, share.alert and C.alert or C.text)
		if self.wide then self:Lay(self.wide) end
	end
	return f
end

---------------------------------------------------------------------------
-- The tabs
---------------------------------------------------------------------------

function Lay.Tab(key, label, make)
	if type(key) ~= "string" or type(make) ~= "function" then return end
	for _, tab in ipairs(told) do
		if tab.key == key then return end
	end
	told[#told + 1] = { key = key, label = label or key, make = make }
	if win then P.Refresh() end
end

-- The tabs as they stand: the ones told first, then ours. A frame is made the first time its tab is listed.
local function Pages()
	local pages = {}
	for _, tab in ipairs(told) do
		if tab.frame == nil then
			local ok, frame = pcall(tab.make, win.main)
			if not ok then geterrorhandler()(frame) end
			tab.frame = ok and type(frame) == "table" and frame or false
			if tab.frame then tab.frame:Hide() end
		end
		if tab.frame then pages[#pages + 1] = tab end
	end
	for _, page in ipairs(win.own) do pages[#pages + 1] = page end
	return pages
end

local function Turn()
	for _, page in ipairs(win.pages) do
		local on = page.key == shown
		page.frame:SetShown(on)
		if on and page.frame.Refresh then page.frame:Refresh() end
	end
end

-- The strip of tabs for these pages at this width: made again only when either changes.
local function Strip(pages, width)
	local id = { width }
	for i, page in ipairs(pages) do id[i + 1] = page.key .. "=" .. page.label end
	id = table.concat(id, "\n")
	if win.stripOf == id then return end
	if win.strip then
		win.strip:Hide()
		win.strip:SetParent(nil)
	end
	local labels = {}
	for i, page in ipairs(pages) do labels[i] = page.label end
	win.strip = UI.Tabs(win.main, labels, function(i)
		local page = win.pages[i]
		if not page or page.key == shown then return end
		shown = page.key
		Turn()
	end, width, K.TAB, nil, { tall = K.STRIP })
	win.strip:SetPoint("TOPLEFT")
	win.stripOf = id
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function Build()
	local bar = Rail().frame
	win = CreateFrame("Frame", nil, bar)
	win:SetFrameLevel(bar:GetFrameLevel() + K.LEVEL)
	win:SetToplevel(true)
	win:EnableMouse(true)   -- a click between two rows doesn't fall through
	win:SetClampedToScreen(true)
	win:Hide()
	-- (The dress of the mode's small windows, the panel's and the question's: the look's frame, no title band and no
	-- round mark. Its tabs are its head.)
	UI.Panel(win, { hud = true, brackets = false, line = false, is = "tool" })
	local body = UI.Body(win)
	win.body = body
	win.side = CreateFrame("Frame", nil, body)
	win.side:SetPoint("TOPLEFT")
	win.side:SetPoint("BOTTOMLEFT")
	win.main = CreateFrame("Frame", nil, body)
	win.rule = body:CreateTexture(nil, "ARTWORK")
	win.rule:SetWidth(1)
	Theme.Paint(win.rule, C.border, UI.RULE.faint)
	win.rows, win.heads = {}, {}

	local side = win.side
	win.about = Line(side)
	win.new = Button(side, "New", function() P.Do("new") end)
	win.paste = Button(side, "Paste a code", function()
		P.Leave()
		P.Show("share")
		local page = win.sharePage
		if page then page.paste.box:SetFocus() end
	end)
	win.new.least, win.paste.least = win.new:GetWidth(), win.paste:GetWidth()
	win.name = Field(side, function() return typed end, function(text) typed = text end,
		{ live = true, maxLetters = Lay.LIMIT.name, placeholder = function() return "Name" end })
	win.name.box:HookScript("OnEnterPressed", function() P.Take() end)
	win.kind = UI.Segmented(side, KIND_WORDS, function() return kind end, function(i) kind = i end,
		{ width = UI.SegmentedNeeds(KIND_WORDS), height = K.TALL })
	win.ask = Line(side, K.NAME, C.text)
	win.go = Button(side, "Make", function() P.Take() end)
	win.go:SetPrimary(true)
	win.cancel = Button(side, "Cancel", function() P.Leave() end)
	win.says = Line(side)

	win.own = {}
	if Moments() then win.own[#win.own + 1] = { key = "moments", label = "Comes up", frame = MomentsPage(win.main) } end
	win.sharePage = SharePage(win.main)
	win.own[#win.own + 1] = { key = "share", label = "Share", frame = win.sharePage }
	for _, page in ipairs(win.own) do page.frame:Hide() end

	-- A click anywhere but on it, the rail or a list of its own closes it.
	win:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
	win:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
	win:SetScript("OnEvent", function(self)
		if self:IsMouseOver() or bar:IsMouseOver() or UI.MenuOwner() then return end
		P.Close()
	end)
end

-- Under the rail's middle, or over it where the screen ends under it. `tall`: the window's whole height.
local function Stand(tall)
	local bar = Rail().frame
	local bottom = bar:GetBottom()
	local over = type(bottom) == "number" and not issecretvalue(bottom) and bottom - K.OFF - tall < 0
	win:ClearAllPoints()
	if over then
		win:SetPoint("BOTTOM", bar, "TOP", 0, K.OFF)
	else
		win:SetPoint("TOP", bar, "BOTTOM", 0, -K.OFF)
	end
end

-- How tall its body may be: the room under the rail, or over it where that is more.
local function Room(clear)
	local bar = Rail().frame
	local bottom, top = bar:GetBottom(), bar:GetTop()
	if type(bottom) ~= "number" or type(top) ~= "number" or issecretvalue(bottom) or issecretvalue(top) then return nil end
	local s = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local under, above = bottom * s, UIParent:GetHeight() - top * s
	return (max(under, above) - K.OFF - K.EDGE) / s - clear
end

local function LayOut()
	local items, active = Lay.List(), Lay.Active()
	local il, it, ir, ib = UI.BodyIn(win)
	local pages = Pages()
	win.pages = pages
	local found
	for _, page in ipairs(pages) do
		if page.key == shown then found = true end
	end
	if not found then shown = pages[1].key end

	-- Across: the list's column, a rule, the tabs. On a narrow screen the column gives way first, then the tabs.
	local least = K.MAIN
	for _, page in ipairs(pages) do
		if page.frame.Least then least = max(least, page.frame:Least() or 0) end
	end
	local wide = min(K.WIDE, UIParent:GetWidth() - 2 * K.EDGE - il - ir)
	local side = max(K.SIDE_LEAST, min(K.SIDE, wide - K.TABS - 2 * K.PAD - 1))
	local main = max(least, wide - side - 1 - 2 * K.PAD)
	wide = side + 1 + 2 * K.PAD + main

	-- Down: as tall as the list and the tallest tab ask, within the screen.
	local y = List(items, side)
	y = Foot(y - K.GAP, side, active)
	local tall = max(K.FLOOR, -y + K.PAD - K.GAP)
	for _, page in ipairs(pages) do
		if page.frame.Needs then tall = max(tall, K.PAD + K.STRIP + K.PAD + (page.frame:Needs(main) or 0) + K.PAD) end
	end
	local room = Room(it + ib)
	if room then tall = max(K.LEAST, min(tall, room)) end

	win.side:SetWidth(side)
	win.rule:ClearAllPoints()
	win.rule:SetPoint("TOPLEFT", win.body, "TOPLEFT", side, 0)
	win.rule:SetPoint("BOTTOMLEFT", win.body, "BOTTOMLEFT", side, 0)
	win.main:ClearAllPoints()
	win.main:SetPoint("TOPLEFT", win.body, "TOPLEFT", side + 1 + K.PAD, -K.PAD)
	win.main:SetSize(main, tall - 2 * K.PAD)
	Strip(pages, main)
	local at = 1
	for i, page in ipairs(pages) do
		if page.key == shown then at = i end
	end
	if win.strip.selected ~= at then win.strip:Select(at) end
	local under = tall - 2 * K.PAD - K.STRIP - K.PAD
	-- (A tab is laid out for a size once. What it shows is read again as it is shown: Turn.)
	local size = main .. " " .. under
	for _, page in ipairs(pages) do
		local frame = page.frame
		if page.laid ~= size then
			page.laid = size
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", win.main, "TOPLEFT", 0, -(K.STRIP + K.PAD))
			frame:SetSize(main, under)
			if frame.Lay then frame:Lay(main, under) end
		end
	end
	Turn()
	UI.BodyFit(win, wide, tall)
	Stand(tall + it + ib)
end

function P.Refresh()
	local rail = Rail()
	if rail and rail.layout and rail.layout.Refresh and rail.layout:IsShown() then rail.layout:Refresh() end
	if not (win and win:IsShown()) then return end
	LayOut()
end

function P.Open()
	local rail = Rail()
	if not (rail and rail.frame) then return end
	if rail.List and rail.List.Close then rail.List.Close() end
	UI.CloseMenu()
	if not win then Build() end
	form, pasted, share.key, share.pressed = nil, nil, nil, nil
	Say(nil)
	Tell(nil)
	win:Show()
	P.Refresh()
	if rail.Note then rail.Note() end
end

function P.Close()
	if not (win and win:IsShown()) then return end
	if UI.MenuOwner() then UI.CloseMenu() end
	win.name.box:ClearFocus()
	local page = win.sharePage
	page.name.box:ClearFocus()
	page.code.box:ClearFocus()
	page.paste.box:ClearFocus()
	win:Hide()
	form, pasted, share.key, share.pressed = nil, nil, nil, nil
	local rail = Rail()
	if rail and rail.layout and rail.layout.Refresh and rail.layout:IsShown() then rail.layout:Refresh() end
	if rail and rail.Note then rail.Note() end
end

function P.Toggle()
	if P.Shown() then P.Close() else P.Open() end
end

function P.Shown() return win ~= nil and win:IsShown() end

function P.Show(key)
	if not P.Shown() then return end
	shown = key
	P.Refresh()
end

---------------------------------------------------------------------------
-- What you do
---------------------------------------------------------------------------

function P.Go(item)
	if not item or form == "new" or form == "rename" or form == "delete" then return end
	if item.active then return end
	local ok, why = Lay.Wear(item.index)
	Say(not ok and why or nil, true)
	P.Refresh()
end

function P.Menu(item)
	local own = item.kind ~= "preset"
	local items = { { heading = item.name } }
	if own then items[#items + 1] = { text = "Rename", click = function() P.Do("rename", item.key) end } end
	items[#items + 1] = { text = "Copy code", click = function() P.Do("copy", item.key) end }
	-- (Marked, not asked twice here: the window asks before it deletes.)
	if own then items[#items + 1] = { text = "Delete", danger = true, color = C.bad, click = function() P.Do("delete", item.key) end } end
	return items
end

function P.Do(what, key)
	if not P.Shown() then return end
	local row = key and Lay.Find(key) or Lay.Active()
	if not row then return end
	-- A code is only read: it is there whatever waits.
	if what == "copy" then
		local code, why = Lay.Export(row.index)
		P.Leave()
		share.key, share.pressed = row.key, code ~= nil
		Tell(nil)
		Say(not code and why or nil, true)
		if not code then return P.Refresh() end
		P.Show("share")
		local box = win.sharePage.code.box
		box:SetText(code)
		box:SetFocus()
		box:HighlightText()
		return
	end
	local ok, why = Lay.Able()
	if ok and (what == "rename" or what == "delete") and row.kind == "preset" then ok, why = false, Lay.SAY.preset end
	if not ok then
		form = nil
		Say(why, true)
		return P.Refresh()
	end
	form, target, pasted = what, row.key, nil
	Say(nil)
	Tell(nil)
	if what == "new" then
		typed, kind = Lay.NameFree(row.name) or "", row.kind == "character" and 1 or 2
	elseif what == "rename" then
		typed = row.name
	end
	P.Refresh()
	if what == "new" or what == "rename" then Edit(win.name, typed) end
end

function P.Paste(text)
	text = strtrim(text or "")
	if text == "" or not P.Shown() then return end
	local page = win.sharePage
	page.paste.box:SetText("")
	page.paste.box:ClearFocus()
	if form == "add" then form, pasted = nil, nil end
	-- One of ours: the window a setup is shared through says what it holds.
	local window = Shy.Share and Shy.Share.Window
	if window and text:find("^shyui%d") then
		window.Open("code", text)
		Tell(WORDS.setup)
		return P.Refresh()
	end
	local ok, why = Lay.Able()
	local layout
	if ok then
		layout, why = Lay.Read(text)
		ok = layout ~= nil
	end
	if not ok then
		Tell(why, true)
		return P.Refresh()
	end
	form, pasted, typed, kind = "add", layout, Lay.NameFree("Layout") or "", 2
	Say(nil)
	Tell(WORDS.add)
	P.Refresh()
	Edit(page.name, typed)
end

function P.Take()
	if not form then return end
	local was = form
	local row = Lay.Find(target)
	local on = Lay.Active()
	local ok, why, done
	if was == "new" then
		ok, why = Lay.New(typed, KINDS[kind], row and row.index)
	elseif was == "add" then
		ok, why = Lay.Import(pasted, typed, KINDS[kind])
	elseif not row then
		ok, why = false, Lay.SAY.gone
	elseif was == "rename" then
		ok, why = Lay.Rename(row.index, typed)
	else
		ok, why = Lay.Delete(row.index)
		done = ("Deleted %s."):format(row.name)
	end
	local tell = was == "add" and Tell or Say
	if not ok then
		tell(why, true)
		return P.Refresh()
	end
	-- Where you are, where it changed.
	local now = Lay.Active()
	if now and was ~= "rename" and not (on and on.key == now.key) then
		done = (done and done .. " " or "") .. ("You're on %s."):format(now.name)
	end
	win.name.box:ClearFocus()
	win.sharePage.name.box:ClearFocus()
	form, pasted = nil, nil
	tell(done)
	P.Refresh()
end

function P.Leave()
	if win then
		win.name.box:ClearFocus()
		win.sharePage.name.box:ClearFocus()
		win.sharePage.code.box:ClearFocus()
	end
	form, pasted = nil, nil
	Say(nil)
	Tell(nil)
	P.Refresh()
end

function P.State() return win, form end

Shy:On("SHY_LAYOUTS", function() P.Refresh() end)
Shy:On("SHY_HUD_PENDING", function() P.Refresh() end)
Shy:On("SHY_MOMENTS", function() P.Refresh() end)
Shy:On("SHY_FONT", function() P.Refresh() end)
Shy:On("SHY_BODY", function(f)
	if f == win then P.Refresh() end
end)
Shy:On("SHY_HUD_LAYOUT", function(on)
	if not on then return P.Close() end
	local rail = Rail()
	if rail and rail.layout and rail.layout.Refresh and rail.layout:IsShown() then rail.layout:Refresh() end
end)

-- Esc closes the window while it is up, and nothing else.
local Keys = HUD.KeyDown
function HUD.KeyDown(key)
	if key == "ESCAPE" and P.Shown() then
		P.Close()
		return true
	end
	return Keys ~= nil and Keys(key) or false
end
