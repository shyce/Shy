-- Two pieces of the kit for finding one thing among many: a long list that only makes what is in sight, and
-- the field you type what you are looking for into.
--
-- UI.List: rows of any height, hundreds of them. Only the rows in sight are placed, and a row is made the first
-- time it comes into sight, a few a frame. Scrolling moves the rows in sight and nothing else.
--   local list = UI.List(parent, width, height, opts)
--       opts.draw(item, may) -> frame, made   the item's row, a child of list.view. Not made yet and `may` is
--                                       false: nil, and it is asked for again next frame. made: true when this
--                                       call made it (a few are made a frame, the rest the frames after)
--       opts.over(item)                 the row under the mouse changed (nil: none)
--       opts.onPlace(offset)            the rows in sight were placed: how far down the list stands
--       opts.bar                        room kept clear for the scroll bar (LIST.BAR); less lets a row's own
--                                       mark stand past its right edge
--   list:SetItems(items, fresh)   items[i] = { h = its height, x = from the left (0), ... }, top down. The tables are
--                                 the caller's; the list writes item.y. fresh: rows coming into sight fade in
--                                 item.blank: room with no row (a gap between groups)
--   list:Resize(width, height)
--   list:Go(y, now)               that far down the list brought to the top, gliding unless `now`
--   list:At()                     how far down it stands;  list:ItemAt(y) -> item, index
--   list:Again()                  the rows in sight placed again (an item's row changed)
--   list.view, list.scroll, list.tall
--
-- UI.SearchBox: a lens, what you type, a cross to empty it. A line of your color grows under it while it has
-- the keys. Esc empties it first and lets go of the keys second.
--   local box = UI.SearchBox(parent, width, opts)
--       opts.placeholder   the quiet words while it is empty
--       opts.onChange(text)  once your keys rest (opts.settle seconds, 0.2; 0: at every key). At once: Enter, the
--                          box emptied, the focus lost, the box put away, a click anywhere. Never the same text twice.
--       opts.onEnter(text)      opts.height (28)
--   box:SetText(text)   box:GetText()   box:Focus()   box.edit
--   (The waiting is UI.Settle's, in UI.lua: UI.Input's live fields wait the same.)
--
-- UI.Marks: found words in a line of text, each on a badge: a plate of your color under the whole word, the word
-- in the ink that reads on it. For a line that doesn't wrap. While it carries badges the line has no shadow: one
-- shadow serves a font string's every word, and under a badge's ink it would muddy the word.
--   local marks = UI.Marks(fontString)
--   marks:Set(text, ranges)   text: plain. ranges: from, to byte pairs, a word each (none: the text alone)
--
-- A gallery: cards in categories, a search at the top right. Screens and the theme's presets are laid out by these,
-- so the two never drift apart. A category is never cut in two: it stands whole in a row, beside another where both
-- fit, its caption and a hairline over its cards; only one with more cards than a row holds goes on in the next.
--   UI.GALLERY                      its measures: the search's height and width, the gaps, a caption's
--   UI.GalleryFlow(groups, n, out, all) -> rows   groups[i] = { title = , all = every id, now = the ids listed,
--                                   n = how many }, poured into rows of `n` cards, into `out` (its tables used
--                                   again): row = { n = cards, ids = , cols = , hn = captions,
--                                   heads = { { title, col, span } } }. all: every card, else the ones listed
--   UI.GalleryRowTall(row, tall, next) -> a row's height: its captions, its cards `tall`, the gap to the next
--   UI.GalleryCaptions(strip, row, step, room)   a row's captions laid on its frame (strip.heads); step: a card and
--                                   its gap. room(head, wide) -> how wide a caption may run (optional)
--   UI.GalleryNone(f, words, under) -> say(count)   what it says when nothing is found, and a Clear under it that
--                                   empties f.search: say(count) shows them while count is 0
local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local floor, max, min = math.floor, math.max, math.min

-- BAR: room kept for the scroll bar. ROWS, BUDGET: the most new rows made in one frame, and the most ms spent
-- making them. FADE: a fresh row coming in.
local LIST = { BAR = 14, ROWS = 4, BUDGET = 3, FADE = Shy.UI.MOTION.fade }

function UI.List(parent, width, height, opts)
	opts = opts or {}
	local list = { items = {}, n = 0, tall = 0, at = 0, round = 0, shown = {}, was = {}, height = height }
	local scroll, view

	local function Index(y)
		local items, lo, hi = list.items, 1, list.n
		while lo < hi do
			local mid = floor((lo + hi) / 2)
			local item = items[mid]
			if item.y + item.h > y then hi = mid else lo = mid + 1 end
		end
		return lo
	end

	-- Rows still to be made, the frame after: a key and the frame's own turn come in the same frame, and
	-- would make two frames' worth of rows in one.
	local Again = Shy.Clocked("list: rows still to be made", function()
		if list.placed ~= GetTime() then list:Place() end
	end)

	function list:Place(offset)
		offset = floor((offset or self.at) + 0.5)
		self.at = offset
		local items, n = self.items, self.n
		local foot = offset + self.height
		local shown, was = self.was, self.shown
		self.shown, self.was = shown, was
		self.round, self.placed = self.round + 1, GetTime()
		local round, count, waiting, new = self.round, 0, false, 0
		local from = debugprofilestop()
		for i = Index(offset), n do
			local item = items[i]
			if item.y >= foot then break end
			if item.h > 0 and not item.blank then
				local frame, made = opts.draw(item, new < LIST.ROWS and (new == 0 or debugprofilestop() - from < LIST.BUDGET))
				if made then new = new + 1 end
				if frame then
					count = count + 1
					shown[count] = frame
					local x, y = item.x or 0, item.y - offset
					if frame.listX ~= x or frame.listY ~= y then
						frame.listX, frame.listY = x, y
						frame:SetPoint("TOPLEFT", view, "TOPLEFT", x, -y)
					end
					if not frame:IsShown() then
						frame:Show()
						if self.fresh then UI.FadeIn(frame, LIST.FADE) end
					end
					frame.listRound = round
				else
					waiting = true
				end
			end
		end
		for i = #was, 1, -1 do
			local frame = was[i]
			if frame.listRound ~= round then frame:Hide() end
			was[i] = nil
		end
		-- (Rows still to be made come in over the next frames; fresh ones fade until all are in.)
		if not waiting then self.fresh = nil end
		if self.waiting ~= waiting then
			self.waiting = waiting
			view:SetScript("OnUpdate", waiting and Again or nil)
		end
		if self.Look then self:Look() end   -- (the rows moved under a still mouse)
		if opts.onPlace then opts.onPlace(offset) end
	end

	function list:Again() self:Place() end

	function list:SetItems(items, fresh)
		self.items, self.n = items, #items
		local y = 0
		for i = 1, self.n do
			local item = items[i]
			item.y = y
			y = y + item.h
		end
		self.tall, self.fresh = y, fresh
		scroll.content:SetHeight(max(1, y))
		-- (The game tells the new range a frame late: what is in sight must not wait for it.)
		local far = max(0, y - self.height)
		if scroll:At() > far then scroll:SetVerticalScroll(far) end
		self:Place(min(self.at, far))
		scroll:Update()
	end

	function list:Resize(wide, tall)
		self.height = tall
		scroll:SetSize(wide, tall)
		scroll.content:SetWidth(wide - LIST.BAR)
		local far = max(0, self.tall - tall)
		if scroll:At() > far then scroll:SetVerticalScroll(far) end
		self:Place(min(self.at, far))
		scroll:Update()
	end

	function list:Go(y, now)
		y = max(0, min(max(0, self.tall - self.height), y))
		if now or not scroll:IsVisible() then
			scroll:SetVerticalScroll(y)
			self:Place(y)
			scroll:Update()
		else
			scroll:Reveal(y, y + self.height)
		end
	end

	function list:At() return self.at end

	function list:ItemAt(y)
		if self.n == 0 or y < 0 or y >= self.tall then return nil end
		local i = Index(y)
		return self.items[i], i
	end

	-- (How far it scrolls is the list's own count: the game's comes a frame late, and a jump made in that frame
	-- would be held to the old one.)
	scroll = UI.ScrollArea(parent, width, height, { smooth = true, onScroll = function(_, offset) list:Place(offset) end,
		range = function() return max(0, list.tall - list.height) end })
	view = CreateFrame("Frame", nil, parent)
	view:SetPoint("TOPLEFT", scroll, "TOPLEFT")
	view:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", -(opts.bar or LIST.BAR), 0)
	view:SetClipsChildren(true)
	view:SetFrameLevel(scroll:GetFrameLevel() + 2)
	list.scroll, list.view = scroll, view

	-- The row under the mouse: a row's own controls take the mouse from it, so the row can't be told its coming
	-- and going. Looked for as the mouse moves (LIST.Moved) and as the rows are placed.
	if opts.over then
		local last
		function list:Look()
			local item
			if view:IsMouseOver() then
				local _, y = GetCursorPosition()
				local top, scale = view:GetTop(), view:GetEffectiveScale()
				if top and scale and scale > 0 and not issecretvalue(top) then
					item = self:ItemAt(top - y / scale + self.at)
				end
			end
			-- (A menu open over the list: the row it belongs to stays the one.)
			if item ~= last and not UI.MenuOwner() then
				last = item
				opts.over(item)
			end
		end
		view:HookScript("OnHide", function()
			if last then
				last = nil
				opts.over(nil)
			end
		end)
		LIST.Watch(list)
	end
	return list
end

-- The lists with a row under the mouse to tell, looked at as the mouse moves: the family's one look at the cursor.
LIST.watched = setmetatable({}, { __mode = "k" })
LIST.Moved = Shy.Clocked("list: the row under the mouse", function()
	for list in pairs(LIST.watched) do
		if list.view:IsVisible() then list:Look() end
	end
end)
function LIST.Watch(list)
	if not LIST.heard and Shy.Hover and Shy.Hover.OnCursor then
		LIST.heard = true
		Shy.Hover.OnCursor(LIST.Moved)
	end
	LIST.watched[list] = true
end

-- GROW: seconds the line under the box takes to grow or go.
local SEARCH = { H = 28, LENS = 12, IN = 30, CROSS = 8, GROW = 0.18 }

function UI.SearchBox(parent, width, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, opts.height or SEARCH.H)
	UI.Skin(f, C.bg, C.border)
	UI.Field(f)
	local lens = f:CreateTexture(nil, "ARTWORK")
	UI.Mipped(lens, Shy.Skin.GLYPH.lens)
	lens:SetSize(SEARCH.LENS, SEARCH.LENS)
	lens:SetPoint("LEFT", 10, 0)
	Theme.Tint(lens, C.dim)

	local edit = CreateFrame("EditBox", nil, f)
	edit:SetPoint("TOPLEFT", SEARCH.IN, 0)
	edit:SetPoint("BOTTOMRIGHT", -SEARCH.IN, 0)
	edit:SetAutoFocus(false)
	edit:SetFontObject(GameFontHighlight)
	edit:SetMaxLetters(opts.maxLetters or 60)
	f.edit = edit
	local hint = UI.Text(f, opts.placeholder or "", nil, false, C.dim)
	hint:SetPoint("LEFT", SEARCH.IN, 0)
	hint:SetPoint("RIGHT", -SEARCH.IN, 0)
	hint:SetJustifyH("LEFT")
	hint:SetWordWrap(false)
	f.hint = hint

	local cross = CreateFrame("Button", nil, f)
	cross:SetSize(opts.height or SEARCH.H, opts.height or SEARCH.H)
	cross:SetPoint("RIGHT")
	cross.glyph = cross:CreateTexture(nil, "ARTWORK")
	UI.Mipped(cross.glyph, UI.CLOSE_GLYPH)
	cross.glyph:SetSize(SEARCH.CROSS, SEARCH.CROSS)
	cross.glyph:SetPoint("CENTER")
	Theme.Tint(cross.glyph, C.dim)
	cross:SetScript("OnEnter", function(self) Theme.Tint(self.glyph, C.head) end)
	cross:SetScript("OnLeave", function(self) Theme.Tint(self.glyph, C.dim) end)
	cross:Hide()

	-- The line: grows from the left as the box takes the keys, goes as it lets them go.
	local line = f:CreateTexture(nil, "OVERLAY")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT", 1, 1)
	line:SetColorTexture(1, 1, 1, 1)
	Theme.Tint(line, Theme.Accent)
	line:SetAlpha(0)
	local share, goal = 0, 0
	local Grow = Shy.Clocked("search: the line under the field grows", function(self, elapsed)
		local step = elapsed / SEARCH.GROW
		share = goal > share and min(goal, share + step) or max(goal, share - step)
		local eased = 1 - (1 - share) ^ 3
		line:SetWidth(max(1, eased * (f:GetWidth() - 2)))
		line:SetAlpha(eased)
		if share == goal then self:SetScript("OnUpdate", nil) end
	end)
	local function Lit(on)
		goal = on and 1 or 0
		Theme.Tint(lens, on and C.head or C.dim)
		UI.SetBorder(f, on and C.hot or C.border)
		f:SetScript("OnUpdate", Grow)
	end

	-- (A key shows at once: the hint and the cross. What it finds waits for the keys to rest.)
	local Typed, Now, Waits = UI.Settle(edit, function(text)
		if opts.onChange then opts.onChange(text) end
	end, opts.settle)
	local function Shown()
		local text = edit:GetText()
		hint:SetShown(text == "")
		cross:SetShown(text ~= "")
	end
	local function Emptied()
		edit:SetText("")
		Shown()
		Now()
	end
	edit:SetScript("OnTextChanged", function(_, typed)
		Shown()
		if typed then Typed() end
	end)
	edit:SetScript("OnEditFocusGained", function() Lit(true) end)
	edit:SetScript("OnEditFocusLost", function()
		Lit(false)
		if Waits() then Now() end
	end)
	edit:SetScript("OnEnterPressed", function(self)
		Now()
		if opts.onEnter then opts.onEnter(self:GetText()) end
		self:ClearFocus()
	end)
	edit:SetScript("OnEscapePressed", function(self)
		if self:GetText() ~= "" then
			Emptied()
		else
			self:ClearFocus()
		end
	end)
	cross:SetScript("OnClick", function()
		Emptied()
		edit:SetFocus()
	end)
	-- (Put away with a text waiting: told, never lost.)
	f:SetScript("OnHide", function()
		if Waits() then Now() end
	end)
	-- (A click anywhere on the field is a click into it.)
	f:EnableMouse(true)
	f:SetScript("OnMouseDown", function() edit:SetFocus() end)

	function f:SetText(text)
		if edit:GetText() == (text or "") then return end
		edit:SetText(text or "")
		Shown()
		Now()
	end
	function f:GetText() return edit:GetText() end
	function f:Focus() edit:SetFocus() end
	return f
end

-- PAD: how far a badge reaches past its word, each side. TALL: its height over the font's size.
local MARK = { PAD = 3, TALL = 5 }

-- The badge's colors: your color as a face words read on, and the ink for it. Worked out once for a theme
-- (finding an ink that reads is many steps), not for every word.
local function Badge()
	if not MARK.open then
		local r, g, b = Theme.FaceFor(Theme.Accent())
		local ir, ig, ib = Theme.InkOn(r, g, b)
		MARK.r, MARK.g, MARK.b = r, g, b
		MARK.open = ("|cff%02x%02x%02x"):format(floor(ir * 255 + 0.5), floor(ig * 255 + 0.5), floor(ib * 255 + 0.5))
		MARK.lit = ("|cff%02x%02x%02x"):format(floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
	end
	return MARK.r, MARK.g, MARK.b, MARK.open
end
Shy:On("SHY_THEME", function() MARK.open = nil end)

function UI.Marks(fs)
	local host = fs:GetParent()
	-- (A measuring string: where a word stands is the width of what comes before it.)
	local measure = host:CreateFontString(nil, "BACKGROUND")
	measure:Hide()
	local marks = { plates = {} }
	local plates = marks.plates
	local kept   -- the shadow the line had, while badges took it away: { x, y, r, g, b, a }
	local function Shadow(off)
		-- (Words that wear the theme's text effect are held plain by it: it letters them again as they change.)
		if Theme.HoldPlain(fs, off) then return end
		if off and not kept then
			local x, y = fs:GetShadowOffset()
			local r, g, b, a = fs:GetShadowColor()
			kept = { x, y, r, g, b, a }
			fs:SetShadowOffset(0, 0)
			fs:SetShadowColor(0, 0, 0, 0)
		elseif not off and kept then
			fs:SetShadowOffset(kept[1], kept[2])
			fs:SetShadowColor(kept[3], kept[4], kept[5], kept[6])
			kept = nil
		end
	end
	local function Wide(text)
		measure:SetText(text)
		return measure:GetUnboundedStringWidth() or 0
	end
	-- starts: for words on several lines, where each line after the first begins in `text` (its line ends are
	-- in it). false: the lines aren't known, so the found words are lit in your color and stand on no badge.
	function marks:Set(text, ranges, starts)
		local n = ranges and floor(#ranges / 2) or 0
		if n == 0 then
			fs:SetText(text)
		elseif starts == false then
			n = 0
			Badge()
			fs:SetText(Shy.Search.Mark(text, ranges, MARK.lit, "|r"))
		else
			-- The plate is your color as a face words read on; the word wears the ink for it.
			local r, g, b, open = Badge()
			fs:SetText(Shy.Search.Mark(text, ranges, open, "|r"))
			local file, size, flags = fs:GetFont()
			measure:SetFont(file, size, flags)
			local room = fs:GetWidth() or 0
			local lines = starts and #starts + 1 or 1
			local tall = lines > 1 and (fs:GetStringHeight() or 0) / lines or 0
			if tall <= 0 then tall = size + 2 end
			for i = 1, n do
				local from, to = ranges[i * 2 - 1], ranges[i * 2]
				-- (Where a word stands is the width of what comes before it on its line.)
				local line = 0
				while lines > 1 and starts[line + 1] and starts[line + 1] <= from do line = line + 1 end
				local word = Wide(text:sub(from, to))
				local at = Wide(text:sub(line > 0 and starts[line] or 1, to)) - word
				local plate = plates[i]
				if not plate then
					plate = host:CreateTexture(nil, "ARTWORK")
					plate:SetSnapToPixelGrid(true)
					plate:SetTexelSnappingBias(0)
					plates[i] = plate
				end
				-- (A word past where one line is cut has no badge: it isn't there to stand on.)
				if lines == 1 and room > 0 and at + word > room + 1 then
					plate:Hide()
				else
					plate:SetColorTexture(r, g, b, 1)
					plate:ClearAllPoints()
					if lines > 1 then
						plate:SetPoint("LEFT", fs, "TOPLEFT", at - MARK.PAD, -(line + 0.5) * tall)
					else
						plate:SetPoint("LEFT", fs, "LEFT", at - MARK.PAD, 0)
					end
					plate:SetSize(word + MARK.PAD * 2, size + MARK.TALL)
					plate:Show()
				end
			end
		end
		for i = n + 1, #plates do plates[i]:Hide() end
		local badged = false
		for i = 1, n do
			if plates[i]:IsShown() then badged = true end
		end
		Shadow(badged)
	end
	function marks:Hide()
		for i = 1, #plates do plates[i]:Hide() end
		Shadow(false)
	end
	return marks
end

-- Galleries

UI.GALLERY = { SEARCH = 26, SEARCH_MOST = 240, SEARCH_LEAST = 150, UNDER = 12, GAP = 12, CAPTION = 14, CAPTION_UNDER = 8,
	STRIP = 18, CLEAR = 64, CLEAR_H = 20, NONE = 28, TAB_GAP = 4, SEARCH_FEWEST = 90, SEARCH_PAD = 12 }
local GALLERY = UI.GALLERY

function UI.GalleryFlow(groups, n, out, all)
	local count, col, row = 0, n, nil
	for _, group in ipairs(groups) do
		local ids = all and group.all or group.now
		local k = all and #ids or group.n
		if k > 0 then
			-- Whole in what is left of the row, else from the next row's start. One with more cards than a row
			-- holds goes on under itself, its caption said once.
			if k > n - col then col = n end
			local i = 1
			while i <= k do
				if col >= n then
					count = count + 1
					row = out[count]
					if not row then
						row = { ids = {}, cols = {}, heads = {}, x = 0 }
						out[count] = row
					end
					row.i, row.n, row.hn, col = count, 0, 0, 0
				end
				local take = math.min(k - i + 1, n - col)
				if i == 1 then
					row.hn = row.hn + 1
					local head = row.heads[row.hn]
					if not head then
						head = {}
						row.heads[row.hn] = head
					end
					head.title, head.col, head.span = group.title, col, take
				end
				for j = 0, take - 1 do
					row.n = row.n + 1
					row.ids[row.n], row.cols[row.n] = ids[i + j], col + j
				end
				i, col = i + take, col + take
			end
		end
	end
	return count
end

-- (A row a category goes on in stands close under it: no caption, a card's gap over it.)
function UI.GalleryRowTall(row, tall, next)
	local gap = next and (next.hn > 0 and GALLERY.STRIP or GALLERY.GAP) or 0
	return (row.hn > 0 and GALLERY.CAPTION + GALLERY.CAPTION_UNDER or 0) + tall + gap
end

-- How far under a row's top its cards stand.
function UI.GalleryCardsAt(row)
	return row.hn > 0 and GALLERY.CAPTION + GALLERY.CAPTION_UNDER or 0
end

function UI.GalleryCaptions(strip, row, step, room)
	strip.heads = strip.heads or {}
	for i = 1, row.hn do
		local say = row.heads[i]
		local head = strip.heads[i]
		if not head then
			head = Shy.Hub.Caption(strip, 1, say.title)
			head.words:SetWordWrap(false)
			strip.heads[i] = head
		end
		local wide = say.span * step - GALLERY.GAP
		if room then wide = math.max(1, room(say, wide)) end
		head.words:SetWidth(0)
		head.words:SetText(say.title:upper())
		if (head.words:GetStringWidth() or 0) > wide then head.words:SetWidth(wide) end
		head:SetWidth(wide)
		head:ClearAllPoints()
		head:SetPoint("TOPLEFT", say.col * step, 0)
		head:Show()
	end
	for i = row.hn + 1, #strip.heads do strip.heads[i]:Hide() end
end

function UI.GalleryNone(f, words, under)
	f.none = UI.Text(f, words, UI.TYPE.note, false, C.dim)
	f.none:SetPoint("TOP", under, "TOP", 0, -GALLERY.NONE)
	f.none:Hide()
	return function(count)
		f.none:SetShown(count == 0)
		-- (The way back from nothing found: made the first time it is.)
		if count == 0 and not f.clear then
			f.clear = UI.Button(f, "Clear", GALLERY.CLEAR, function() f.search:SetText("") end)
			f.clear:SetHeight(GALLERY.CLEAR_H)
			f.clear:SetPoint("TOP", f.none, "BOTTOM", 0, -8)
		end
		if f.clear then f.clear:SetShown(count == 0) end
	end
end

-- How wide a search the tabs leave room for at their right end, or nil when too little.
function UI.GallerySearchBeside(tabs, width)
	local left = width - tabs:GetWidth() - GALLERY.GAP
	return left >= GALLERY.SEARCH_LEAST and math.min(GALLERY.SEARCH_MOST, left) or nil
end

-- A gallery's search on its tabs' row, at the right end: its top at theirs, the room left under it above their line.
-- `width`: the row's. `top`: how far up the tabs' top is from `host`'s. The search and `count` show while the gallery
-- does. As the font changes the tabs are measured again and the search takes what they leave, never over them.
local onTabs = setmetatable({}, { __mode = "k" })
-- Sized from the font: as tall as its words need, never taller than the tabs. Whole units wide, so its sides show.
local function Beside(search)
	local at = onTabs[search]
	at.tabs:Measure()
	local left = at.width - at.tabs:GetWidth() - GALLERY.GAP
	search:SetWidth(math.floor(math.max(GALLERY.SEARCH_FEWEST, math.min(GALLERY.SEARCH_MOST, left))))
	local tall = (search.hint:GetStringHeight() or 0) + GALLERY.SEARCH_PAD
	search:SetHeight(math.floor(math.min(at.tabs:GetHeight() - 2, math.max(GALLERY.SEARCH, tall)) + 0.5))
end
function UI.GallerySearchOnTabs(gallery, host, tabs, width, top, count)
	local search = gallery.search
	if not next(onTabs) then
		Shy:On("SHY_FONT", function()
			for s in pairs(onTabs) do Beside(s) end
		end)
	end
	onTabs[search] = { tabs = tabs, width = width }
	search:SetParent(host)
	search:ClearAllPoints()
	search:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, top or 0)
	search:SetFrameLevel(tabs:GetFrameLevel() + 10)
	Beside(search)
	if count then count:SetParent(host) end
	gallery:HookScript("OnShow", function()
		Beside(search)
		search:Show()
		if count then count:SetShown((count:GetText() or "") ~= "") end
	end)
	gallery:HookScript("OnHide", function()
		search:Hide()
		if count then count:Hide() end
	end)
end
