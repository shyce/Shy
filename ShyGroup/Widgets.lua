-- Shared widgets: role icons, chips, steppers, segments, pooled lists, menus.
-- Colors go through UI.Paint / UI.Ink with palette tables (by reference) so
-- they follow a theme change. Class colors are set directly and don't.

local ADDON, ns = ...
local T, D = ns.T, ns.Data
local UI = Shy.UI
local C = UI.colors
local W = {}
ns.W = W

-- A palette color at another alpha, as a function so it follows theme changes.
function W.Alpha(color, alpha)
	return function() return color[1], color[2], color[3], alpha end
end

-- The Group Finder's own role icons, small and large.
local ROLE_ATLAS = {
	tank = "groupfinder-icon-role-micro-tank",
	healer = "groupfinder-icon-role-micro-heal",
	dps = "groupfinder-icon-role-micro-dps",
}
local LARGE_ROLE_ATLAS = {
	tank = "groupfinder-icon-role-large-tank",
	healer = "groupfinder-icon-role-large-heal",
	dps = "groupfinder-icon-role-large-dps",
}

-- "1 group", "3 players"
function W.Plural(n, one, many)
	return n == 1 and ("1 " .. one) or (n .. " " .. (many or (one .. "s")))
end

function W.ClassColor(class)
	local c = class and RAID_CLASS_COLORS[class]
	if c then return c.r, c.g, c.b end
	return 0.85, 0.85, 0.85   -- class unknown
end

-- "23 Warrior", "Warrior", "23" or "" from whatever is known.
function W.LevelClass(level, class)
	local name = class and LOCALIZED_CLASS_NAMES_MALE[class]
	if level and name then return level .. " " .. name end
	return name or (level and tostring(level)) or ""
end

-- Player names: a font family that covers every alphabet.
function W.Name(parent, size)
	return UI.Words(parent, UI.NameFont(size), nil, { wrap = false })
end

-- A menu of the words in braces, each with what it says right now; a click
-- puts the word into `box` (an edit box) at the cursor and tells `set`.
-- W.WordsWriter gives the menu for a W.MenuButton; W.WordsMenu opens it on an owner.
function W.WordsWriter(box, whisper, set)
	return function(root)
		root:CreateTitle("Words in braces")
		for _, word in ipairs(ns.Run.Legend(whisper)) do
			-- The word, what it is for under it, and what it says right now at the right.
			local entry = root:CreateButton("{" .. word.key .. "}", function()
				-- Inserted at the cursor, or at the end when the box isn't being edited.
				if not box:HasFocus() then box:SetCursorPosition(#box:GetText()) end
				box:Insert("{" .. word.key .. "}")
				set((box:GetText():gsub("[\r\n]+", " ")))
			end)
			entry:SetSub(word.what)
			if word.value ~= "" then entry:SetDetail(word.value) end
		end
	end
end

function W.WordsMenu(owner, box, whisper, set)
	Shy.UI.DropMenu(owner, W.WordsWriter(box, whisper, set))
end

-- The legend of words in braces as a hover on `frame`: each word and what it
-- says right now (what it would, dim, when there is nothing to say yet).
function W.Legend(frame, whisper, text)
	frame:HookScript("OnEnter", function(self)
		local rows = {}
		for _, word in ipairs(ns.Run.Legend(whisper)) do
			local live = word.value ~= ""
			rows[#rows + 1] = { text = "{" .. word.key .. "}", color = C.head, right = live and word.value or word.what,
				rightColor = live and C.text or C.dim }
		end
		UI.Tip(self, "Words in braces", text or "Type anything. These fill in when you send.", { side = "RIGHT", width = 320,
			sections = { { rows = rows } } })
	end)
	frame:HookScript("OnLeave", function(self) UI.TipHide(self) end)
end

-- Lines
--
-- One rule for every line of a row: our words are shown whole or not at all, and someone else's words take the rest.
--   local line = W.Line(owner, base, x, y)   a line whose pieces stand with their middle `y` from the owner's `base`
--                                            corner ("TOPLEFT", "BOTTOMRIGHT"...), from `x` across
--   line:Lay(room, facts, fill, lead, stops) -> used
--       facts  regions laid left to right, GAP apart, in their order, which is their rank. Each the caller showed is
--              kept whole while it fits; the first that doesn't (and every one after it) gives way, to the hover.
--              A fact with :Shrink(room) -> width | nil may say itself shorter first. lead: the first stays whatever
--              its width (a name is never cut).
--       fill   a font string of someone else's words (fill.words: the whole of them), given what is left: whole,
--              else ending at a word with MORE, else nothing
--       stops  where each fact starts at the least (columns that line up row to row), pushed on by a long one before it
--   line.used, line.room: what the last Lay took, and had
local LINE = { GAP = 8, LEAST = 40, MORE = "\226\128\166" }
W.LINE = LINE

-- How wide a piece of a line is: a frame of ours keeps its `width` (W.Chip, W.Seats, W.Roles, W.Near); a font string
-- is as wide as its words.
local function Wide(region)
	if region.width then return math.ceil(region.width) end
	return math.ceil(region:GetStringWidth())
end
W.Wide = Wide

local function Place(line, region, at)
	if region.laidAt == at and region.laidLine == line then return end
	region.laidAt, region.laidLine = at, line
	region:ClearAllPoints()
	region:SetPoint("LEFT", line.owner, line.base, line.x + at, line.y)
end

-- Someone else's words cut to `room` at a word, or nil when not even one word fits.
local function Cut(fs, words, room)
	if fs:GetUnboundedStringWidthForText(words) <= room then return words end
	local ends, from = {}, 1
	while true do
		local at = words:find(" ", from, true)
		if not at then break end
		if at > 1 then ends[#ends + 1] = at - 1 end
		from = at + 1
	end
	local lo, hi, best = 1, #ends, nil
	while lo <= hi do
		local mid = math.floor((lo + hi) / 2)
		local text = words:sub(1, ends[mid]) .. LINE.MORE
		if fs:GetUnboundedStringWidthForText(text) <= room then
			best, lo = text, mid + 1
		else
			hi = mid - 1
		end
	end
	return best
end

local Line = {}
Line.__index = Line

function W.Line(owner, base, x, y)
	return setmetatable({ owner = owner, base = base, x = x or 0, y = y or 0, used = 0, room = 0 }, Line)
end

function Line:Lay(room, facts, fill, lead, stops)
	local at, stop = 0, false
	for i = 1, #facts do
		local region = facts[i]
		if region:IsShown() then
			local gap = at > 0 and LINE.GAP or 0
			local column = stops and stops[i]
			if column and column > at + gap then gap = column - at end
			local width = Wide(region)
			if not stop and width > room - at - gap and region.Shrink and not (lead and i == 1) then
				width = region:Shrink(room - at - gap) or width
			end
			if stop or (width > room - at - gap and not (lead and i == 1)) then
				stop = true
				region:Hide()
			else
				Place(self, region, at + gap)
				at = at + gap + width
			end
		end
	end
	if fill then
		local words = fill.words or ""
		local gap = at > 0 and LINE.GAP or 0
		local left = room - at - gap
		local text = words ~= "" and left >= LINE.LEAST and Cut(fill, words, left) or nil
		fill:SetShown(text ~= nil)
		if text then
			Place(self, fill, at + gap)
			if fill.laidText ~= text or fill.laidRoom ~= left then
				fill.laidText, fill.laidRoom = text, left
				fill:SetWidth(left)
				fill:SetText(text)
			end
			at = at + gap + math.min(left, Wide(fill))
		end
	end
	self.used, self.room = at, room
	return at
end

-- Facts joined in one font string, " · " apart: in their order, each whole while the string stays within `room`;
-- the first that doesn't fit and every one after it are left out.
local JOIN = "  \194\183  "
function W.Join(fs, parts, room)
	local text = ""
	for i = 1, #parts do
		local part = parts[i]
		if part and part ~= "" then
			local more = text == "" and part or (text .. JOIN .. part)
			if fs:GetUnboundedStringWidthForText(more) > room then break end
			text = more
		end
	end
	fs:SetText(text)
	return text
end

-- Time
--
-- Words that change with time alone (an age, a countdown) are kept current by one timer, set for the moment the next
-- of them changes. Nothing runs while nothing will change, and nothing runs for what is out of sight: a page says
-- its words anew as it shows.
--   W.Clock(region, seconds, fn)   fn(region) runs once `seconds` from now, if the region is in sight then; nil
--                                  seconds: nothing waits for it. fn says the words and asks again for the next change
local clock = { due = {}, at = math.huge, turn = 0, now = {} }

local Due
local function Schedule()
	local soonest = math.huge
	for _, when in pairs(clock.due) do
		if when < soonest then soonest = when end
	end
	if soonest == math.huge or soonest >= clock.at then return end
	clock.at = soonest
	clock.turn = clock.turn + 1
	local turn = clock.turn
	C_Timer.After(math.max(0, soonest - GetTime()), function()
		if turn == clock.turn then Due() end
	end)
end

Due = Shy.Clocked("group: words that change with time", function()
	clock.at = math.huge
	local now, ready = GetTime(), clock.now
	for region, when in pairs(clock.due) do
		if when <= now + 0.01 then ready[#ready + 1] = region end
	end
	-- (Taken off first: what runs asks again, and the list isn't changed while it is walked.)
	for i = 1, #ready do clock.due[ready[i]] = nil end
	for i = 1, #ready do
		local region = ready[i]
		ready[i] = nil
		if region:IsVisible() then
			local ok, err = pcall(region.clockFn, region)
			if not ok then geterrorhandler()(err) end
		end
	end
	Schedule()
end)

function W.Clock(region, seconds, fn)
	if not seconds then
		clock.due[region] = nil
		return
	end
	region.clockFn = fn
	clock.due[region] = GetTime() + math.max(seconds, 0.05)
	Schedule()
end

-- A button that asks the server, and must wait between two asks: "Searching..." while one is out, "Again in 3s" a
-- second at a time, then its own words.
--   W.Countdown(button, left, busy, ready)   left() -> seconds to wait; busy() -> whether one is out; ready: words
local function CountSay(button)
	local busy, left = button.countBusy(), button.countLeft()
	local wait = math.ceil(left)
	button.text:SetText(busy and "Searching..." or wait > 0 and ("Again in " .. wait .. "s") or button.countReady)
	button:SetOn(not busy and wait == 0)
	W.Clock(button, not busy and ns.CountWait(left) or nil, CountSay)
end

function W.Countdown(button, left, busy, ready)
	button.countLeft, button.countBusy, button.countReady = left, busy, ready
	CountSay(button)
end

-- Nothing waits any more (the window shut: it says everything anew as it opens).
function W.ClockClear()
	wipe(clock.due)
	clock.at = math.huge
	clock.turn = clock.turn + 1
end

-- How many things wait on the clock (for a test).
function W.Waiting()
	local n = 0
	for _ in pairs(clock.due) do n = n + 1 end
	return n
end

-- Player-written chat text: the game's own text font objects, which cover every alphabet and wear the window's
-- text face. One face for what people wrote, at two sizes (a whisper, a line in a row).
function W.ChatText(parent, color, small)
	local fs = UI.Words(parent, small and GameFontHighlightSmall or GameFontHighlight, color)
	fs:SetJustifyV("TOP")
	return fs
end

-- Tooltip on hover. title and body are strings or functions called on each
-- hover; a nil title shows nothing.
function W.Tip(frame, title, body)
	frame:HookScript("OnEnter", function(self)
		local head, text = title, body
		if type(head) == "function" then head = head(self) end
		if type(text) == "function" then text = text(self) end
		if not head then return end
		UI.Tip(self, head, text, { side = "RIGHT" })
	end)
	frame:HookScript("OnLeave", function(self) UI.TipHide(self) end)
end

-- Role icons

function W.RoleIcon(parent, size)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetSize(size, size)
	function t:SetRole(role)
		self:SetShown(role ~= nil)
		if role then self:SetAtlas(ROLE_ATLAS[role], false) end
	end
	return t
end

-- The roles you offer, as the Group Finder ticks them: one button per role,
-- those the class can't fill shown dim. A click flips the tick. size: the
-- icon; the large art from 18 up.
function W.RoleToggles(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	local height = size + 10
	f:SetHeight(height)
	f.buttons = {}
	local _, myClass = UnitClass("player")
	local className = LOCALIZED_CLASS_NAMES_MALE[myClass] or ""
	local x = 0
	for i, role in ipairs(D.ROLES) do
		local b = CreateFrame("Button", nil, f)
		b.role, b.can = role, D.CanFill(myClass, role)
		b:SetHeight(height)
		b.icon = b:CreateTexture(nil, "OVERLAY")
		b.icon:SetSize(size, size)
		b.icon:SetPoint("LEFT", 6, 0)
		b.icon:SetAtlas(size >= 18 and LARGE_ROLE_ATLAS[role] or ROLE_ATLAS[role], false)
		b.text = UI.Text(b, D.ROLE_NAME[role], size >= 18 and UI.TYPE.title or UI.TYPE.body, true)
		b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
		b:SetWidth(size + b.text:GetStringWidth() + 24)
		b:SetPoint("LEFT", x, 0)
		x = x + b:GetWidth() + 6
		b:SetScript("OnClick", function(self)
			if not self.can then return end
			ns.Listing.ToggleRole(self.role)
			-- (Lit at once, in the same frame as the click.)
			f:Refresh()
		end)
		W.Tip(b, function(self) return self.can and D.ROLE_NAME[self.role] or ("Not for a " .. className) end, function(self)
			if not self.can then return "A " .. className .. " can't " .. (self.role == "tank" and "tank" or "heal") .. "." end
			return "Roles you can play. Ticked ones show on your Group Finder listing. The last one you tick is your role in the group."
		end)
		-- The family's button make; ticked, its primary (Refresh).
		UI.KeyPress(b, { sink = { b.icon } })
		f.buttons[i] = b
	end
	f:SetWidth(x - 6)
	function f:Refresh()
		local roles = ns.Listing.Roles()
		for _, b in ipairs(self.buttons) do
			local on = b.can and roles[b.role]
			b.on = on
			b:SetPrimary(on == true)
			UI.Ink(b.text, on and C.onFill or C.dim)
			b.icon:SetAlpha(on and 1 or 0.55)
			b:SetAlpha(b.can and 1 or 0.4)
		end
	end
	return f
end

function W.Roles(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(size)
	f.icons = {}
	for i = 1, 3 do f.icons[i] = W.RoleIcon(f, size) end
	-- can: function(role) -> bool
	function f:Set(can)
		local n = 0
		for _, role in ipairs(D.ROLES) do
			if can(role) then
				n = n + 1
				local icon = self.icons[n]
				icon:SetRole(role)
				icon:ClearAllPoints()
				icon:SetPoint("LEFT", (n - 1) * (size + 2), 0)
			end
		end
		for i = n + 1, 3 do self.icons[i]:Hide() end
		self.width = n > 0 and (n * (size + 2) - 2) or 0
		self:SetWidth(math.max(1, self.width))
	end
	return f
end

-- A post's roles. A Group Finder group shows every role with its count
-- ("1/2" and lit while a spot is open); a chat post shows only the roles it
-- named, after "Needs" or "Can".
function W.Seats(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(size)
	f.label = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.label:SetPoint("LEFT")
	f.slots = {}
	for i, role in ipairs(D.ROLES) do
		f.slots[i] = { role = role, icon = W.RoleIcon(f, size), count = UI.Text(f, "", UI.TYPE.body, true) }
	end
	function f:Set(post)
		local counted = post.have ~= nil
		local word = not counted and next(post.roles) and (post.kind == "lfm" and "Needs" or "Can") or ""
		self.label:SetText(word)
		local x = word ~= "" and self.label:GetStringWidth() + 6 or 0
		for _, slot in ipairs(self.slots) do
			local role = slot.role
			local shown = counted or post.roles[role] or false
			slot.icon:SetRole(shown and role or nil)
			slot.count:SetShown(shown and counted)
			if shown then
				slot.icon:ClearAllPoints()
				slot.icon:SetPoint("LEFT", x, 0)
				x = x + size + 3
				local free = counted and post.open[role] > 0
				slot.icon:SetAlpha((not counted or free) and 1 or 0.4)
				if counted then
					local have = post.have[role]
					slot.count:SetText(free and (have .. "/" .. (have + post.open[role])) or have)
					UI.Ink(slot.count, free and C.alert or C.dim)
					slot.count:ClearAllPoints()
					slot.count:SetPoint("LEFT", x, 0)
					x = x + slot.count:GetStringWidth() + 9
				end
			end
		end
		self.width = x
		self:SetWidth(math.max(1, x))
	end
	return f
end

-- Chips, buttons, steppers, segments

-- A small label in a palette color over a faint fill of the same color.
function W.Chip(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(18)
	f.bg = f:CreateTexture(nil, "BACKGROUND")
	f.bg:SetAllPoints()
	f.text = UI.Text(f, "", UI.TYPE.note)
	f.text:SetPoint("CENTER")
	-- As wide as its words: never cut (where there is no room for it, a row's line leaves it out).
	f.width = 0
	function f:Set(text, color)
		self:SetShown(text ~= nil)
		if not text then return end
		self.text:SetText(text)
		UI.Ink(self.text, color)
		UI.Paint(self.bg, color, 0.16)
		self.width = math.ceil(self.text:GetStringWidth()) + 14
		self:SetWidth(self.width)
	end
	return f
end

-- UI.Button with SetOn (in use or not, and why not); primary: it starts as the primary.
-- font "name": the player's own words, in a font with every alphabet.
function W.Button(parent, text, width, onClick, primary, font)
	local b = UI.Button(parent, text, width, onClick)
	b:SetHeight(22)
	if primary then b:SetPrimary(true) end
	if font == "name" then b.text:SetFontObject(UI.NameFont(UI.TYPE.body)) end
	function b:SetOn(on, why)
		self:SetUsable(on, why)
	end
	return b
end

-- A quiet button, for a row's own action: a glyph and a word in your color, no plate until the mouse is on it
-- (UI.Press, bare). A list of these reads as a column of words, where the one filled button stands out.
--   b:SetLabel(text)   b:SetGlyph(name | file)   b:SetOn(on, why)   b.width: as wide as it says
local QUIET = { H = 22, PAD = 8, GLYPH = 12, GAP = 5, OFF = 0.4 }
function W.Quiet(parent, text, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(QUIET.H)
	b.glyph = b:CreateTexture(nil, "ARTWORK")
	b.glyph:SetPoint("LEFT", QUIET.PAD, 0)
	UI.Tint(b.glyph, C.face)
	b.glyph:Hide()
	b.text = UI.Text(b, "", UI.TYPE.label, true, C.face)
	b.text:SetPoint("RIGHT", -QUIET.PAD, 0)
	b:SetScript("OnEnter", function(self)
		if self.dimmed and self.why then UI.Tip(self, self.text:GetText(), self.why, { side = "RIGHT" }) end
	end)
	b:SetScript("OnLeave", function(self)
		if self.why then UI.TipHide(self) end
	end)
	b:SetScript("OnClick", function(self)
		if self.dimmed then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(self)
	end)
	UI.Press(b, { bare = true, sink = { b.text } })
	local function Fit(self)
		local glyph = self.glyph:IsShown() and (self.glyph:GetWidth() + QUIET.GAP) or 0
		self.width = math.ceil(self.text:GetStringWidth() + glyph) + QUIET.PAD * 2
		self:SetWidth(self.width)
	end
	function b:SetLabel(words)
		self.text:SetText(words)
		Fit(self)
	end
	function b:SetGlyph(name)
		self.glyph:SetShown(name ~= nil)
		if name and not UI.GlyphArt(self.glyph, name) then self.glyph:SetSize(QUIET.GLYPH, QUIET.GLYPH) end
		Fit(self)
	end
	function b:SetOn(on, why)
		self.dimmed = not on
		self.why = (not on and why) or nil
		self:SetAlpha(on and 1 or QUIET.OFF)
	end
	b:SetLabel(text)
	return b
end

-- The core's menu button, plated as every button here: write(root) builds the
-- menu, which opens at least as wide as the button.
function W.MenuButton(parent, text, width, write, tip)
	local b = UI.MenuButton(parent, { write = write, width = width, height = 22, plate = true, tip = tip, menu = { fit = true } })
	b:SetLabel(text)
	return b
end

-- [-] value [+]. opts: min, max (the ends dim there), tip, width, and say: function() -> words, color, said between
-- the two in place of the value (a count out of the value: "1/3"). The wheel steps it too; Shift steps by five.
W.STEPPER = { WIDTH = 64, HEIGHT = 20 }
function W.Stepper(parent, get, change, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(opts.width or W.STEPPER.WIDTH, W.STEPPER.HEIGHT)
	local function Step(delta)
		change(IsShiftKeyDown() and delta * 5 or delta)
	end
	local minus = W.Button(f, "-", 18, function() Step(-1) end)
	minus:SetHeight(18)
	minus:SetPoint("LEFT")
	local plus = W.Button(f, "+", 18, function() Step(1) end)
	plus:SetHeight(18)
	plus:SetPoint("RIGHT")
	f.minus, f.plus = minus, plus
	f.value = UI.Text(f, "", opts.say and UI.TYPE.label or UI.TYPE.title, true)
	f.value:SetPoint("CENTER")
	f:EnableMouse(true)
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta) Step(delta > 0 and 1 or -1) end)
	if opts.tip then W.Tip(f, opts.tip[1], opts.tip[2]) end
	function f:Refresh()
		local v = get()
		if opts.say then
			local words, color = opts.say()
			self.value:SetText(words)
			UI.Ink(self.value, color or C.text)
		else
			self.value:SetText(v)
		end
		minus:SetOn(opts.min == nil or v > opts.min)
		local top = opts.max
		if type(top) == "function" then top = top() end
		plus:SetOn(top == nil or v < top)
	end
	return f
end

-- Segmented control: the family's one (UI.Segments). onSelect(index)
function W.Segments(parent, labels, onSelect)
	return UI.Segments(parent, labels, onSelect)
end

-- A box of several lines for a wording: live `set` on every keystroke, Enter
-- and Esc leave it (Esc puts the saved text back). Line breaks are spaces.
-- The height of one line of the text font, measured, so boxes of lines fit.
local lineHeight
local function LineHeight()
	if not lineHeight then
		local fs = UIParent:CreateFontString(nil, "OVERLAY")
		fs:SetFontObject(GameFontHighlightSmall)
		fs:SetText("Ag")
		lineHeight = math.ceil(math.max(fs:GetLineHeight(), fs:GetStringHeight(), 10)) + 1
		fs:Hide()
	end
	return lineHeight
end
W.LineHeight = LineHeight

-- A multi-line edit box grows with its text: the frame around it starts
-- `lines.min` lines tall, grows to `lines.max`, then scrolls. Returns that
-- frame, with the box as `.box`; the frame's height changes with the text.
function W.TextBox(parent, width, lines, get, set)
	-- (The wheel is the box's only while its text runs past it: over a short one, the list it stands in scrolls.)
	local f = UI.ScrollArea(parent, width, 10, { quiet = true })
	UI.Skin(f)
	f:EnableMouse(true)
	local box = CreateFrame("EditBox", nil, f.content)
	f.box = box
	box:SetPoint("TOPLEFT")
	box:SetWidth(width - 18)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetFontObject(GameFontHighlightSmall)
	box:SetTextInsets(8, 6, 6, 6)
	box:SetMaxLetters(200)
	local line = LineHeight()
	local least, most = lines.min * line + 12, lines.max * line + 12
	f:SetHeight(least)
	f.content:SetHeight(least)
	-- A click on the empty part of the frame edits too.
	f:SetScript("OnMouseDown", function() box:SetFocus() end)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	-- Esc puts back what was there when editing began; every keystroke since went to `set`.
	box:SetScript("OnEscapePressed", function(self)
		local was = self.was or get() or ""
		self:SetText(was)
		if was ~= (get() or "") then set(was) end
		self:ClearFocus()
	end)
	box:SetScript("OnEditFocusGained", function(self)
		self.was = self:GetText()
		UI.SetBorder(f, C.hot)
	end)
	box:SetScript("OnEditFocusLost", function() UI.SetBorder(f, C.border) end)
	box:SetScript("OnTextChanged", function(self, userInput)
		local need = self:GetHeight()
		f:SetHeight(math.max(least, math.min(most, need)))
		f.content:SetHeight(math.max(f:GetHeight(), need))
		f:Update()
		if userInput then set((self:GetText():gsub("[\r\n]+", " "))) end
	end)
	-- Keeps the cursor in view while typing.
	box:SetScript("OnCursorChanged", function(_, _, y, _, h)
		local top, view = -y, f:GetHeight()
		local now = f:At()
		if top < now then
			f:SetVerticalScroll(top)
		elseif top + h > now + view then
			f:SetVerticalScroll(top + h - view)
		end
		f:Update()
	end)
	function f:Refresh()
		if not box:HasFocus() then box:SetText(get() or "") end
	end
	return f
end

-- Text to read, every line of it, in color where asked: `lines.min` lines
-- tall at least, `lines.max` at most, scrolling past that. f:SetText(text).
function W.TextView(parent, width, lines, color)
	local f = UI.ScrollArea(parent, width, 10)
	local fs = UI.Words(f.content, GameFontHighlightSmall, color)
	fs:SetJustifyV("TOP")
	fs:SetWordWrap(true)
	fs:SetNonSpaceWrap(true)   -- a run of letters with no space in it breaks too, as it does in an edit box
	fs:SetPoint("TOPLEFT", 2, -2)
	-- A width and no height: the text takes every line it needs (as the Replies bubbles do), and
	-- the frame clips what is past its own height.
	fs:SetWidth(width - 18)
	f.text = fs
	local line = LineHeight()
	local least, most = lines.min * line + 4, lines.max * line + 4
	f:SetHeight(least)
	function f:SetText(text)
		fs:SetText(text)
		local need = math.ceil(fs:GetStringHeight()) + 4
		self:SetHeight(math.max(least, math.min(most, need)))
		self.content:SetHeight(math.max(self:GetHeight(), need))
		self:Update()
	end
	return f
end

-- One-line chat box: Enter sends and keeps focus, Esc clears focus.
function W.ChatInput(parent, width, onSend, placeholderText)
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(width, 24)
	box:SetAutoFocus(false)
	box:SetFontObject(GameFontHighlight)
	box:SetTextInsets(8, 8, 0, 0)
	box:SetMaxLetters(255)
	UI.Skin(box)
	local placeholder = UI.Text(box, placeholderText or "", nil, false, C.dim)
	placeholder:SetPoint("LEFT", 8, 0)
	function box:Send()
		local text = strtrim(self:GetText())
		if text == "" then return end
		self:SetText("")
		onSend(text)
	end
	box:SetScript("OnEnterPressed", box.Send)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetScript("OnEditFocusGained", function(self) UI.SetBorder(self, C.hot) end)
	box:SetScript("OnEditFocusLost", function(self) UI.SetBorder(self, C.border) end)
	box:SetScript("OnTextChanged", function(self) placeholder:SetShown(self:GetText() == "") end)
	return box
end

-- Pooled list: rows are created once and reused.
--   list:SetData(items)     create(content) -> row ; update(row, item, index)
--   list:Fit(width, height) another size (the window flows): the area, its content and every row

function W.List(parent, width, height, rowHeight, create, update)
	local scroll = UI.ScrollArea(parent, width, height)
	local rows = {}
	local items = {}
	local rowWidth = width - 14
	scroll.rows, scroll.rowHeight, scroll.items = rows, rowHeight, items
	function scroll:Fit(w, h)
		w, h = math.floor(w), math.floor(math.max(rowHeight, h))
		if w == self.fitW and h == self.fitH then return end
		self.fitW, self.fitH = w, h
		rowWidth = w - 14
		self:SetSize(w, h)
		self.content:SetWidth(rowWidth)
		-- (Each row's lines are laid for its width: laid again.)
		for i, row in ipairs(rows) do
			row:SetWidth(rowWidth)
			if row:IsShown() and row.item then update(row, row.item, i) end
		end
		self:Update()
	end
	function scroll:SetData(list)
		items = list or {}
		self.items = items
		local content = self.content
		for i, item in ipairs(items) do
			local row = rows[i]
			if not row then
				row = create(content)
				row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
				row:SetSize(rowWidth, rowHeight - 2)
				rows[i] = row
			end
			row.item = item
			update(row, item, i)
			row:Show()
		end
		for i = #items + 1, #rows do rows[i]:Hide() end
		content:SetHeight(math.max(1, #items * rowHeight))
		self:Update()
	end
	function scroll:First()
		local first
		for i = 1, #items do
			local row = rows[i]
			if row and row:IsVisible() then
				if row.selected then return row end
				first = first or row
			end
		end
		return first
	end
	function scroll:RowIndex(at)
		for i = 1, #items do
			local row = rows[i]
			if row and row:IsVisible() then
				local f = at
				while f do
					if f == row then return i end
					f = f:GetParent()
				end
			end
		end
	end
	function scroll:PadEdge(dir, at, panel)
		if dir ~= "UP" and dir ~= "DOWN" then return false end
		local i = self:RowIndex(at)
		if not i then return false end
		local target = dir == "DOWN" and (i + 1) or (i - 1)
		if target < 1 or target > #items then return false end
		local row = rows[target]
		if not (row and row:IsVisible()) then return false end
		self:Reveal((target - 1) * rowHeight, target * rowHeight)
		if panel and UI.PadOn() then
			UI.PadAim(panel, row)
			if UI.PadFootSoon then UI.PadFootSoon() end
		end
		return true
	end
	return scroll
end

-- List row: no box. A hairline under it and the family's row light (UI.RowLight): a wash under the mouse, held
-- while it is the picked one. A person's class is their icon and their name's color: no other color on a row.
local ROW = { RULE = 1 }
W.ROW = ROW

function W.Row(parent)
	local row = CreateFrame("Button", nil, parent)
	-- (The rule stands in the gap under the row, so the light never covers it.)
	row.rule = row:CreateTexture(nil, "BACKGROUND")
	UI.Paint(row.rule, C.border, UI.RULE.row)
	row.rule:SetHeight(ROW.RULE)
	row.rule:SetPoint("TOPLEFT", row, "BOTTOMLEFT")
	row.rule:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT")
	row.light = UI.RowLight(row)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnEnter", function(self)
		self.over = true
		self.light:Set(true, self.selected)
	end)
	row:SetScript("OnLeave", function(self)
		self.over = false
		self.light:Set(false, self.selected)
	end)
	function row:SetSelected(on)
		self.selected = on and true or false
		self.light:Set(self.over, self.selected)
	end
	W.PadRow(row)
	return row
end

-- A gamepad key on `frame` that presses `button` from anywhere in it (Y: Refresh), said greyed while it can't.
function W.PadKey(frame, key, words, button)
	UI.PadAction(frame, key, {
		text = function() return button:IsVisible() and words or nil end,
		off = function() return button.dimmed == true end,
		run = function() button:Click("LeftButton") end,
	})
end

-- A row on the gamepad: A is your own press (a click, as the mouse's left button), and where the row has a menu on
-- the right button, X opens it. row.padA: A's words (a string or function(row)), else Select.
local function PadMore(at, row) row:Click("RightButton") end
function W.PadRow(row)
	UI.PadOwn(row)
	UI.PadAction(row, "A", { text = function()
		local words = row.padA
		if type(words) == "function" then words = words(row) end
		return words
	end })
	UI.PadAction(row, "X", { text = function() return row.padMore and "More" or nil end, run = PadMore })
	return row
end

-- "just now", "2m ago"
function W.When(t)
	local ago = ns.Ago(t)
	return ago == "now" and "just now" or (ago .. " ago")
end

-- Where a post came from: "in LookingForGroup", "Group Finder  ·  Relaxed", "Who"; nil for nowhere told.
function W.Source(post)
	if post.who then return "Who" end
	if not post.finder then return post.channel and ("in " .. post.channel) or nil end
	local style = post.style and ns.Listing.StyleName(post.style) or ""
	return style ~= "" and ("Group Finder  \194\183  " .. style) or "Group Finder"
end

function W.RoleWords(roles)
	local words = {}
	for _, r in ipairs(D.ROLES) do
		if roles[r] then words[#words + 1] = D.ROLE_WORD[r] end
	end
	return table.concat(words, ", ")
end

-- A post's hover: what it is, what it's for, who's in it, what it said.
-- Returns the title and the options for UI.Tip. hints: the mouse hints to show.
function W.PostDetails(post, hints)
	local Search = ns.Search
	local group = post.kind == "lfm"
	local who = W.LevelClass(post.level, post.class)
	local sections = {}
	local function Section(title, rows)
		if #rows > 0 then sections[#sections + 1] = { title = title, rows = rows } end
	end

	local what = {}
	if group then
		what[1] = { glyph = "star", tint = C.hot, color = C.hot, text = post.count
			and ("A group of " .. post.count .. (post.size and post.size > 0 and (" out of " .. post.size) or "")) or "A group looking for members" }
	else
		what[1] = { glyph = "star", tint = C.good, color = C.good, text = "A player looking for a group" }
	end
	Section(nil, what)

	local wants = {}
	for _, key in ipairs(post.keys) do
		local d = D.byKey[key]
		if d then
			local right = d.kind == "raid" and (d.size .. " players") or d.kind == "custom" and "" or (d.min .. "-" .. d.max)
			wants[#wants + 1] = { text = d.name, right = right, color = C.head, rightColor = C.dim }
		end
	end
	if next(post.roles) then
		wants[#wants + 1] = { text = (group and "Needs: " or "Can be: ") .. W.RoleWords(post.roles), color = C.alert }
	elseif post.have then
		wants[#wants + 1] = { text = "No open spots", quiet = true }
	end
	Section("For", wants)

	if group and post.finder then
		local inside = {}
		for _, m in ipairs(Search.Members(post)) do
			local detail = W.LevelClass(m.level, m.class)
			if m.role then detail = detail .. "  \194\183  " .. D.ROLE_WORD[m.role] end
			-- (Where they are, when it isn't where the leader is.)
			if m.area and m.area ~= post.area then detail = detail .. "  \194\183  " .. m.area end
			inside[#inside + 1] = { text = m.leader and (m.name .. "  (leader)") or m.name, right = detail, color = { W.ClassColor(m.class) } }
		end
		local defeated = Search.Defeated(post)
		if #defeated > 0 then
			inside[#inside + 1] = { glyph = "kill", tint = C.alert, color = C.alert, text = "Already defeated: " .. table.concat(defeated, ", ") }
		end
		Section("In the group", inside)
	end

	local notes = {}
	local style = post.style and ns.Listing.StyleName(post.style) or ""
	if style ~= "" then notes[#notes + 1] = "Style: " .. style end
	if post.friendly then notes[#notes + 1] = "New players welcome" end
	if post.guild then notes[#notes + 1] = "A guildmate is in it" end
	if post.friends then notes[#notes + 1] = "A friend is in it" end
	local good = {}
	for _, note in ipairs(notes) do good[#good + 1] = { glyph = "check", tint = C.good, color = C.good, text = note } end
	Section(nil, good)

	-- The text, then its source.
	local words = {}
	if post.text ~= "" then words[#words + 1] = { glyph = "talk", text = "\"" .. post.text .. "\"" } end
	words[#words + 1] = { text = (W.Source(post) or "") .. ", " .. W.When(post.last), quiet = true, indent = #words > 0 and 2 or 0 }
	Section(group and "Their listing" or "Their post", words)

	return post.name, { width = 262, color = { W.ClassColor(post.class) }, note = who ~= "" and who or nil,
		sections = sections, hints = hints }
end

-- Right-click menu for a person. info: optional class, level, guid, lang.

function W.PersonMenu(owner, name, info)
	local p = ns.People.Get(name)
	-- (The menu hangs from the person's row. Whisper is the main row. What drops them is marked, and a
	-- conversation is cleared only on a second click.)
	Shy.UI.ContextMenu(owner, function(root)
		root:CreateTitle(name)
		root:CreateButton("Whisper", function()
			-- Registered first, so their reply is kept in Replies.
			ns.People.Ensure(name, info)
			Shy.UI.Whisper(name)
		end):SetPrimary()
		root:CreateButton("Invite", function() ns.People.Invite(name) end)
		if p and #p.thread > 0 then
			root:CreateButton("Open conversation", function() ns.Window.ShowThread(name) end)
		end
		if ns.Run.Get() and p and p.status ~= "found" and p.status ~= "joined" then
			root:CreateButton("Ask again", function() ns.People.Ask(p, p.role) end)
		end
		root:CreateDivider()
		root:CreateButton("Not interested", function() ns.People.Pass(name) end)
		root:CreateCheckbox("Ignore", function() return ns.People.IsIgnored(name) end, function()
			if ns.People.IsIgnored(name) then ns.People.Unignore(name) else ns.People.Ignore(name) end
		end)
		if p and #p.thread > 0 then
			local clear = root:CreateButton("Clear conversation", function() ns.People.Forget(name) end)
			clear:SetDanger()
			clear:SetConfirm("Clear it?")
		end
	end, { row = owner })
end

-- Classes
--
-- A strip of square class icons, one per class the game has: a click picks one or lets it go. Four states, each its
-- own look (strip.STATE):
--   rest     none picked, so everyone counts: full color, the plain frame
--   picked   lit as a picked slot is in the family (the slot's light in your color, a line in it underneath)
--   back     not picked while others are: greyed, the frame dimmed, well under half there
--   cant     can't fill the role in view: dimmest, can't be picked, its hover says why
--   local strip = W.ClassStrip(parent, { picked = fn() -> set, role = fn() -> role | false, toggle = fn(class) })
--   strip:Refresh()   strip.buttons[i].state
--   W.Classes() -> { { class, name }, ... } in the game's order
--   W.DropClashes(set, role) -> words for the picks a role took away, or nil (they're dropped from the set)
local STRIP = { SIZE = Shy.Slot.SIZES.compact, GAP = 4, CROP = 0.018,
	ART = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes",
	BACK = 0.32, CANT = 0.16, LINE = 2, LINE_GAP = 3, LINE_IN = 2, NONE = 0.6 }
W.STRIP = STRIP
-- How each state wears the icon: its alpha, greyed, the slot dimmed, lit.
local STRIP_LOOK = {
	rest = { 1, false, false, false },
	picked = { 1, false, false, true },
	back = { STRIP.BACK, true, true, false },
	cant = { STRIP.CANT, true, true, false },
}
local CANT_DO = { tank = "tank", healer = "heal" }

local classes
function W.Classes()
	if not classes then
		classes = {}
		for _, c in ipairs(Shy.Classes()) do
			if CLASS_ICON_TCOORDS[c.class] then classes[#classes + 1] = c end
		end
	end
	return classes
end

local function ClassName(class)
	return LOCALIZED_CLASS_NAMES_MALE[class] or class
end

-- "Warriors can't heal", or nil when they can.
local function Clash(class, role)
	if not role or role == "groups" or D.CanFill(class, role) then return nil end
	return ClassName(class) .. "s can't " .. (CANT_DO[role] or role)
end

function W.DropClashes(set, role)
	local dropped, why = {}, nil
	for _, c in ipairs(W.Classes()) do
		local clash = set[c.class] and Clash(c.class, role)
		if clash then
			set[c.class] = nil
			dropped[#dropped + 1] = ClassName(c.class)
			why = clash
		end
	end
	if #dropped == 0 then return nil end
	if #dropped == 1 then return dropped[1] .. " is off. " .. why .. "." end
	return table.concat(dropped, ", ", 1, #dropped - 1) .. " and " .. dropped[#dropped] .. " are off. They can't "
		.. (CANT_DO[role] or role) .. "."
end

-- What a reply does once it is said, as a mark: a glyph by name, or a file. W.ActMark(texture, act, size) draws it.
W.ACT_MARK = { invite = Shy.Skin.GLYPH.invite, send = "talk", pass = "skip", clear = "abandon" }
function W.ActMark(texture, act, size)
	if not UI.GlyphArt(texture, W.ACT_MARK[act] or W.ACT_MARK.send) then texture:SetSize(size, size) end
end

-- Someone's class as a square icon in the family's slot. icon:Set(class): nil shows the empty slot.
function W.ClassIcon(parent, size)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(size, size)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()
	f.icon:SetTexture(STRIP.ART)
	f.slot = Shy.Slot.New(f, { to = f.icon, size = size, slim = true })
	-- A class not known yet: the family's group mark, dim, in the slot.
	f.none = f:CreateTexture(nil, "ARTWORK")
	f.none:SetPoint("CENTER")
	f.none:SetSize(size * STRIP.NONE, size * STRIP.NONE)
	UI.Mipped(f.none, T.mark)
	UI.Tint(f.none, C.dim)
	function f:Set(class)
		local at = class and CLASS_ICON_TCOORDS[class]
		self.icon:SetShown(at ~= nil)
		self.none:SetShown(at == nil)
		if at then self.icon:SetTexCoord(at[1] + STRIP.CROP, at[2] - STRIP.CROP, at[3] + STRIP.CROP, at[4] - STRIP.CROP) end
	end
	return f
end

function W.ClassStrip(parent, opts)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(STRIP.SIZE)
	f.buttons = {}
	local x = 0
	for i, c in ipairs(W.Classes()) do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(STRIP.SIZE, STRIP.SIZE)
		b:SetPoint("LEFT", x, 0)
		x = x + STRIP.SIZE + STRIP.GAP
		b.class = c.class
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.icon:SetTexture(STRIP.ART)
		local at = CLASS_ICON_TCOORDS[c.class]
		b.icon:SetTexCoord(at[1] + STRIP.CROP, at[2] - STRIP.CROP, at[3] + STRIP.CROP, at[4] - STRIP.CROP)
		b.slot = Shy.Slot.New(b, { to = b.icon, size = STRIP.SIZE, slim = true })
		-- Picked: the slot's own light in your color, and a line of it under the slot.
		b.light = b:CreateTexture(nil, "ARTWORK", nil, 5)
		b.slot:Light(b.light)
		Shy.Theme.Tint(b.light, Shy.Theme.Accent)
		b.light:Hide()
		b.line = b:CreateTexture(nil, "OVERLAY")
		b.line:SetHeight(STRIP.LINE)
		b.line:SetPoint("TOPLEFT", b, "BOTTOMLEFT", STRIP.LINE_IN, -STRIP.LINE_GAP)
		b.line:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", -STRIP.LINE_IN, -STRIP.LINE_GAP)
		b.line:SetColorTexture(1, 1, 1, 1)
		Shy.Theme.Tint(b.line, Shy.Theme.Accent)
		b.line:Hide()
		b:SetScript("OnClick", function(self)
			if Clash(self.class, opts.role()) then return end
			opts.toggle(self.class)
		end)
		W.Tip(b, function(self) return ClassName(self.class) end, function(self) return Clash(self.class, opts.role()) end)
		f.buttons[i] = b
	end
	f:SetWidth(math.max(1, x - STRIP.GAP))
	function f:Refresh()
		local picked, role = opts.picked(), opts.role()
		local any = next(picked) ~= nil
		for _, b in ipairs(self.buttons) do
			local state = (Clash(b.class, role) and "cant") or (not any and "rest") or (picked[b.class] and "picked") or "back"
			if b.state ~= state then
				b.state = state
				local look = STRIP_LOOK[state]
				b:SetAlpha(look[1])
				b.icon:SetDesaturated(look[2])
				b.slot:Dim(look[3])
				b.light:SetShown(look[4])
				b.line:SetShown(look[4])
			end
		end
	end
	return f
end

-- The lineup
--
-- The group as seats, one for each player you want, by role. A seat taken wears its player's class, their role at
-- its corner and their name under it. An open seat wears the role it waits for. Over each role: how many you have out
-- of how many you want, with - and + to want fewer or more.
--   local lineup = W.Lineup(parent, { role = fn() -> role | false, pick = fn(role) })
--       role: the role the list beside it shows (its open seats light); pick: an open seat was clicked
--   lineup:Set(run, room) -> width   laid for `room` units across: big seats with names while they fit, else one
--                                    line of small seats a role (a raid), two rows of them where one won't hold
--   lineup.seats[i]: .role, .member (nil: open)   lineup.captions[role].stepper   W.LINEUP.HEIGHT
-- SEATS: a big seat's top, down from the lineup's. UNDER: a name's top under its seat. WANT: the role's art as a
-- share of an open seat, at OPEN alpha. PIP: the role at a taken seat's corner, PIP_OUT past it. A raid's lines are
-- LINE apart, their seats SMALL at most and LEAST at least in one row, HALF in two, AFTER the caption.
local LINEUP = { HEIGHT = 82, SIZE = 40, PITCH = 84, APART = 14, CAPTION = 90, ICON = 14, ICON_GAP = 4, SEATS = 26, UNDER = 4,
	WANT = 0.6, OPEN = 0.45, OVER = 0.5, PIP = 14, PIP_OUT = 3, GUESS = 0.55,
	LINE = 27, SMALL = 22, LEAST = 10, HALF = 12, TINY = 6, GAP = 3, AFTER = 10, LARGE_FROM = 30 }
W.LINEUP = LINEUP

-- A taken seat's menu: the roles its player's class can play.
local function SeatMenu(b)
	local m = b.member
	UI.DropMenu(b, function(root)
		root:CreateTitle(m.name)
		for _, role in ipairs(D.ROLES) do
			if not m.class or D.CanFill(m.class, role) then
				root:CreateRadio(D.ROLE_NAME[role], function()
					local run = ns.Run.Get()
					return run ~= nil and run.roles[m.name] == role
				end, function() ns.Run.SetRole(m.name, role) end)
			end
		end
	end)
end

local function SeatTip(b)
	local m = b.member
	if not m then
		UI.Tip(b, D.ROLE_NAME[b.role] .. " wanted", nil, { hints = { { "left", "Who can fill it" } } })
		return
	end
	local who = W.LevelClass(m.level, m.class)
	local guess = ns.Run.IsGuess(m.name) and "A guess. They haven't picked a role, so they count as damage." or nil
	UI.Tip(b, m.name, guess, { color = { W.ClassColor(m.class) },
		note = (who ~= "" and (who .. "  \194\183  ") or "") .. D.ROLE_NAME[b.role], hints = { { "left", "Change role" } } })
end

function W.Lineup(parent, opts)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(LINEUP.CAPTION, LINEUP.HEIGHT)
	f.seats, f.captions = {}, {}
	-- Who sits where, and how many seats a role shows: kept between two lays.
	local by, count = {}, {}
	for _, role in ipairs(D.ROLES) do
		by[role] = {}
		local c = CreateFrame("Frame", nil, f)
		c:SetSize(LINEUP.CAPTION, W.STEPPER.HEIGHT)
		c.icon = W.RoleIcon(c, LINEUP.ICON)
		c.icon:SetPoint("LEFT")
		c.icon:SetRole(role)
		c.stepper = W.Stepper(c, function() return ns.Run.Get().need[role] end, function(delta) ns.Run.AdjustNeed(role, delta) end, {
			width = LINEUP.CAPTION - LINEUP.ICON - LINEUP.ICON_GAP,
			min = 0, max = function() return ns.Run.Get().size end,
			say = function()
				local have, need = #by[role], ns.Run.Get().need[role]
				return have .. "/" .. need, have >= need and C.good or C.alert
			end,
			tip = { D.ROLE_NAME[role], "How many you have out of how many you want. Use - and + to change how many you want." },
		})
		c.stepper:SetPoint("RIGHT")
		f.captions[role] = c
	end

	local function Seat(i)
		local b = f.seats[i]
		if b then return b end
		b = CreateFrame("Button", nil, f)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.want = b:CreateTexture(nil, "ARTWORK", nil, 1)
		b.want:SetPoint("CENTER")
		b.slot = Shy.Slot.New(b, { to = b.icon, size = LINEUP.SIZE, slim = true })
		-- Lit: the list shows who could take this seat.
		b.light = b:CreateTexture(nil, "ARTWORK", nil, 5)
		b.slot:Light(b.light)
		Shy.Theme.Tint(b.light, Shy.Theme.Accent)
		b.light:Hide()
		b.pip = b:CreateTexture(nil, "OVERLAY")
		b.pip:SetSize(LINEUP.PIP, LINEUP.PIP)
		b.pip:SetPoint("BOTTOMRIGHT", LINEUP.PIP_OUT, -LINEUP.PIP_OUT)
		-- Gold "?" on a guessed role.
		b.guess = UI.Text(b, "?", UI.TYPE.note, true, C.alert)
		b.guess:SetPoint("TOPRIGHT", LINEUP.PIP_OUT, LINEUP.PIP_OUT)
		b.name = W.Name(b, UI.TYPE.note)
		b.name:SetPoint("TOP", b, "BOTTOM", 0, -LINEUP.UNDER)
		b.open = UI.Text(b, "", UI.TYPE.note, false, C.dim)
		b.open:SetPoint("TOP", b, "BOTTOM", 0, -LINEUP.UNDER)
		b:SetScript("OnClick", function(self)
			if self.member then SeatMenu(self) else opts.pick(self.role) end
		end)
		-- Under the mouse a seat lights faintly: it can be clicked.
		b:SetScript("OnEnter", function(self)
			self.light:SetAlpha(self.lit and 1 or LINEUP.OVER)
			self.light:Show()
			SeatTip(self)
		end)
		b:SetScript("OnLeave", function(self)
			self.light:SetAlpha(1)
			self.light:SetShown(self.lit)
			UI.TipHide(self)
		end)
		f.seats[i] = b
		return b
	end

	-- A seat as it stands now. named: the big seats, with a name or the role's word under each.
	local function Dress(b, role, member, size, named)
		b.role, b.member = role, member
		if b.sized ~= size then
			b.sized = size
			b:SetSize(size, size)
			b.slot:Set({ to = b.icon, size = size, slim = true })
			b.want:SetSize(size * LINEUP.WANT, size * LINEUP.WANT)
		end
		local at = member and member.class and CLASS_ICON_TCOORDS[member.class]
		b.icon:SetShown(at ~= nil)
		if at then
			b.icon:SetTexture(STRIP.ART)
			b.icon:SetTexCoord(at[1] + STRIP.CROP, at[2] - STRIP.CROP, at[3] + STRIP.CROP, at[4] - STRIP.CROP)
		else
			-- (Open, or a player whose class isn't told: the role's own art.)
			b.want:SetAtlas((size >= LINEUP.LARGE_FROM and LARGE_ROLE_ATLAS or ROLE_ATLAS)[role], false)
			b.want:SetAlpha(member and 1 or LINEUP.OPEN)
		end
		b.want:SetShown(not at)
		b.slot:Empty(member == nil)
		local lit = member == nil and opts.role() == role
		b.lit = lit
		b.light:SetAlpha(1)
		b.light:SetShown(lit)
		local guess = member ~= nil and ns.Run.IsGuess(member.name)
		b.pip:SetShown(named and at ~= nil)
		if named and at then
			b.pip:SetAtlas(ROLE_ATLAS[role], false)
			b.pip:SetAlpha(guess and LINEUP.GUESS or 1)
		end
		b.guess:SetShown(guess)
		b.name:SetShown(named and member ~= nil)
		b.open:SetShown(named and member == nil)
		if named and member then
			-- (A name wider than its seat's room says its first name: never cut.)
			b.name:SetText(member.name)
			if b.name:GetStringWidth() > LINEUP.PITCH - LINEUP.UNDER then b.name:SetText(ns.Run.FirstName(member.name)) end
			b.name:SetTextColor(W.ClassColor(member.class))
		elseif named then
			b.open:SetText(D.ROLE_NAME[role])
			UI.Ink(b.open, lit and C.hot or C.dim)
		end
		b:Show()
	end

	function f:Set(run, room)
		for _, role in ipairs(D.ROLES) do wipe(by[role]) end
		for _, m in ipairs(ns.Run.Members()) do
			local seats = by[run.roles[m.name] or "dps"]
			seats[#seats + 1] = m
		end
		local wide = (#D.ROLES - 1) * LINEUP.APART
		for _, role in ipairs(D.ROLES) do
			count[role] = math.max(#by[role], run.need[role])
			wide = wide + math.max(LINEUP.CAPTION, count[role] * LINEUP.PITCH)
		end
		local used, width = 0, 0
		if wide <= room then
			-- Big seats in one row, each role's under its count.
			local x = 0
			for _, role in ipairs(D.ROLES) do
				local n = count[role]
				local group = math.max(LINEUP.CAPTION, n * LINEUP.PITCH)
				local c = self.captions[role]
				c:ClearAllPoints()
				c:SetPoint("TOP", self, "TOPLEFT", x + group / 2, 0)
				local from = x + (group - n * LINEUP.PITCH) / 2
				for i = 1, n do
					used = used + 1
					local b = Seat(used)
					Dress(b, role, by[role][i], LINEUP.SIZE, true)
					b:ClearAllPoints()
					b:SetPoint("TOP", self, "TOPLEFT", from + (i - 0.5) * LINEUP.PITCH, -LINEUP.SEATS)
				end
				x = x + group + LINEUP.APART
			end
			width = wide
		else
			-- A line a role: its count, then its seats as small as the room asks.
			local from = LINEUP.CAPTION + LINEUP.AFTER
			local across = math.max(1, room - from)
			for r, role in ipairs(D.ROLES) do
				local n = count[role]
				local mid = -(r - 0.5) * LINEUP.LINE
				local c = self.captions[role]
				c:ClearAllPoints()
				c:SetPoint("LEFT", self, "TOPLEFT", 0, mid)
				local rows, per = 1, math.max(1, n)
				local size = math.min(LINEUP.SMALL, math.floor((across + LINEUP.GAP) / per) - LINEUP.GAP)
				if size < LINEUP.LEAST then
					rows, per = 2, math.ceil(n / 2)
					size = math.max(LINEUP.TINY, math.min(LINEUP.HALF, math.floor((across + LINEUP.GAP) / per) - LINEUP.GAP))
				end
				local step = size + LINEUP.GAP
				for i = 1, n do
					used = used + 1
					local b = Seat(used)
					Dress(b, role, by[role][i], size, false)
					local row, col = math.floor((i - 1) / per), (i - 1) % per
					local y = rows == 1 and mid or (mid + (row == 0 and step / 2 or -step / 2))
					b:ClearAllPoints()
					b:SetPoint("LEFT", self, "TOPLEFT", from + col * step, y)
				end
				if n > 0 then width = math.max(width, from + math.min(n, per) * step - LINEUP.GAP) end
			end
			width = math.max(width, LINEUP.CAPTION)
		end
		for i = used + 1, #self.seats do self.seats[i]:Hide() end
		for _, role in ipairs(D.ROLES) do self.captions[role].stepper:Refresh() end
		self:SetWidth(width)
		return width
	end
	return f
end

-- How near someone is: a glyph whose form says how far (your zone, next door, your continent, another continent, an
-- instance) and short words. A place's name that is neither a zone nor a known instance is said as it came, dim, with
-- no glyph claiming anything. Nothing at all when their place isn't known.
--   local near = W.Near(parent)   near:Set(area) -> shown   near.width: how wide it stands
--                                 near:Shrink(room) -> width | nil   the short words (the place alone), for a W.Line
--   W.NearRank(area) -> rank, gap   for ordering: 1 your zone ... 5 an instance, NEAR_UNKNOWN for a name of nowhere
--                                   known or none
W.NEAR_UNKNOWN = 6
local NEAR = { GLYPH = 12, GAP = 4 }
local NEAR_LOOK   -- tier -> { glyph, color }, made once Shy.Zone is there
local nearWords = setmetatable({}, { __mode = "k" })   -- a place (Shy.Zone's, kept a while) -> its words, its short words
local nearShort = setmetatable({}, { __mode = "k" })
local INSIDE_WORDS = { dungeon = "In a dungeon", raid = "In a raid", pvp = "In a battleground" }
local listed = setmetatable({}, { __mode = "k" })   -- Shy.Zone's place of no tier -> ours, inside a listed dungeon

-- Shy.Zone's answer for a place's name: tier, gap, place (nothing for none, or while Shy.Zone isn't there). A name the
-- zones' data doesn't know, that names one of the Group Finder's dungeons or raids, is inside that too.
local function Placed(area)
	local Zone = Shy.Zone
	if not (Zone and area) then return nil end
	local tier, gap, place = Zone.Near(area)
	if place and not tier and D.IsInstanceArea(area) then
		local ours = listed[place]
		if not ours then
			ours = { tier = Zone.INSIDE, gap = math.huge, name = place.name, kind = "dungeon" }
			listed[place] = ours
		end
		return ours.tier, ours.gap, ours
	end
	return tier, gap, place
end

function W.NearRank(area)
	local tier, gap = Placed(area)
	if not tier then return W.NEAR_UNKNOWN, math.huge end
	return tier, gap
end

local function NearWords(place)
	local words = nearWords[place]
	if words then return words, nearShort[place] end
	local Z = Shy.Zone
	local tier = place.tier
	local short
	if tier == Z.HERE then
		words = "In your zone"
	elseif tier == Z.NEXT then
		words, short = "Next door  \194\183  " .. place.zone, place.zone
	elseif tier == Z.AWAY and place.land then
		words, short = place.land .. "  \194\183  " .. place.zone, place.zone
	elseif tier == Z.INSIDE then
		words, short = (INSIDE_WORDS[place.kind] or "In an instance") .. "  \194\183  " .. place.name, place.name
	else
		words = place.zone or place.name
	end
	nearWords[place], nearShort[place] = words, short
	return words, short
end

function W.Near(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(NEAR.GLYPH, NEAR.GLYPH)
	f.glyph = f:CreateTexture(nil, "ARTWORK")
	f.glyph:SetSize(NEAR.GLYPH, NEAR.GLYPH)
	f.glyph:SetPoint("LEFT")
	f.text = UI.Text(f, "", UI.TYPE.small)
	f.text:SetWordWrap(false)
	f.width = 0
	local function Words(self, text)
		self.text:SetText(text)
		self.width = (self.glyph:IsShown() and (NEAR.GLYPH + NEAR.GAP) or 0) + math.ceil(self.text:GetStringWidth())
		self:SetWidth(math.max(1, self.width))
		return self.width
	end
	function f:Set(area)
		local Z = Shy.Zone
		local _, _, place = Placed(area)
		if place ~= self.place then
			self.place = place
			if place then
				if not NEAR_LOOK then
					NEAR_LOOK = { [Z.HERE] = { "home", C.good }, [Z.NEXT] = { "go", C.hot }, [Z.LAND] = { "zone", C.text },
						[Z.AWAY] = { "fly", C.dim }, [Z.INSIDE] = { "dungeon", C.alert } }
				end
				local look = place.tier and NEAR_LOOK[place.tier]
				self.glyph:SetShown(look ~= nil)
				self.text:ClearAllPoints()
				if look then
					Shy.Hover.Glyph(self.glyph, look[1])
					UI.Tint(self.glyph, look[2])
					self.text:SetPoint("LEFT", self.glyph, "RIGHT", NEAR.GAP, 0)
				else
					self.text:SetPoint("LEFT")
				end
				UI.Ink(self.text, look and look[2] or C.dim)
				self.full = nil
			end
		end
		if place then
			-- (Said whole again each time: a line may have asked for the short words last time.)
			local words = NearWords(place)
			if self.full ~= words then
				self.full = words
				Words(self, words)
			end
		else
			self.width = 0
		end
		self:SetShown(place ~= nil)
		return place ~= nil
	end
	function f:Shrink(room)
		local _, short = NearWords(self.place)
		if not short then return nil end
		self.full = nil
		return Words(self, short)
	end
	f:Hide()
	return f
end

-- "Deadmines  17-26", "Molten Core  40 players", "Westfall  8-24"
function W.DungeonLabel(d)
	local detail = d.kind == "raid" and (d.size .. " players") or (d.min .. "-" .. d.max)
	return d.name .. "  |cff888888" .. detail .. "|r"
end

-- The run menu: what's at your level first, then everything by kind under its own section (each list says how
-- many it holds and scrolls), then a run of your own. A row is the place's name, with its levels or size at its
-- right.
function W.RunWriter(root)
	local function Row(to, d)
		local row = to:CreateButton(d.name, function() ns.Run.Start(d.key) end)
		row:SetDetail(d.kind == "raid" and (d.size .. " players") or (d.min .. "-" .. d.max))
	end
	local level = UnitLevel("player")
	for _, d in ipairs(D.ForLevel(level)) do
		if d.kind ~= "zone" then Row(root, d) end
	end
	root:CreateSection("Everything")
	local menus = {}
	for _, kind in ipairs({ "dungeon", "raid", "zone" }) do
		local all = D.OfKind(kind)
		if #all > 0 then
			local menu = root:CreateButton(kind == "dungeon" and "Dungeons" or D.KindName(kind))
			menu:SetValue(tostring(#all))
			menu:SetScrollMode(420)
			menus[kind] = menu
		end
	end
	for _, d in ipairs(D.list) do
		local menu = menus[d.kind]
		if menu then Row(menu, d) end
	end
	root:CreateButton("A run of your own", function() ns.Run.Start("custom", "Group") end)
end

function W.RunMenu(owner)
	Shy.UI.ContextMenu(owner, function(root)
		root:CreateTitle("What are you running?")
		W.RunWriter(root)
	end)
end
