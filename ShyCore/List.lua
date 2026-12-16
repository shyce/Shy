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
--       opts.placeholder   the quiet words while it is empty. A list: the first that fits the box, else the last
--       opts.onChange(text)  once your keys rest (opts.settle seconds, 0.2; 0: at every key). At once: Enter, the
--                          box emptied, the focus lost, the box put away, a click anywhere. Never the same text twice.
--       opts.onEnter(text)      opts.height (28)
--       opts.onFocus()     as it takes the keys: before the first letter (what it searches read ahead)
--   box:SetText(text)   box:GetText()   box:Focus()   box:FitHint() (its width set again)   box.edit
--   (The waiting is UI.Settle's, in UI\Inputs.lua: UI.Input's live fields wait the same.)
--
-- UI.Marks: found words in a line of text, each on a badge: a plate of your color under the whole word, the word
-- in the ink that reads on it. For a line that doesn't wrap. While it carries badges the line has no shadow: one
-- shadow serves a font string's every word, and under a badge's ink it would muddy the word.
--   local marks = UI.Marks(fontString)
--   marks:Set(text, ranges)   text: plain. ranges: from, to byte pairs, a word each (none: the text alone)
--
-- A gallery: cards in categories, a search at the top right. Screens and the theme's presets are laid out by these,
-- so the two never drift apart. Each category starts a row of its own, its caption and a hairline over its cards;
-- one with more cards than a row holds goes on in the next.
--   UI.GALLERY                      its measures: the search's height and width, the gaps, a caption's
--   UI.GalleryFlow(groups, n, out, all, folds, step) -> rows   groups[i] = { title = , all = every id, now = the
--                                   ids listed, n = how many }, poured into rows of `n` cards, into `out` (its tables
--                                   used again): row = { n = cards, ids = , cols = , hn = captions, folded = captions
--                                   only, heads = { { title, col, span, count, folded } } }. all: every card, else the
--                                   ones listed. folds (UI.GalleryFolds) and step (a card and its gap): a folded
--                                   category is its caption alone, on a line of folded captions as wide as each other
--   UI.GalleryRowTall(row, tall, next) -> a row's height: its captions, its cards `tall`, the gap to the next
--   UI.GalleryCaptions(strip, row, step, room, folds)   a row's captions laid on its frame (strip.heads); step: a
--                                   card and its gap. room(head, wide) -> how wide a caption may run (optional).
--                                   folds: each caption a button with a caret before its title that folds it
--   UI.GalleryFolds(key, parent, onChange) -> folds   the categories folded in a gallery, kept for the account under
--                                   `key` (ShyCoreDB.galleryFolds[key][title]). onChange(): a fold changed, in this
--                                   gallery or another of the same key: lay it again
--     folds:Folded(title)   folds:Toggle(title)
--     folds:Aside(on)       something is typed: every category open, the carets dim and no click
--   UI.GalleryQuery(index, typed, q) -> found, changed   what was typed, as Shy.Search.Parse reads it, over a
--                                   Shy.Search index: plain words (any order) through the index, a|b either one,
--                                   -word none of it, field:value a tag that begins so (a number field takes ranges:
--                                   bars:2+, bars:1-2, bars:<3), -field:value none of those. q: the gallery's own,
--                                   kept between calls: q.names = { field, ... }, q.tags(id) -> { [field] = "words" }
--                                   or nil (no tags: no filter keeps it). found: { [id] = true }, nil when nothing
--                                   filters. changed: false when it finds what the last call did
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
	local hints = type(opts.placeholder) == "table" and opts.placeholder or nil
	local hint = UI.Text(f, hints and hints[1] or opts.placeholder or "", nil, false, C.dim)
	hint:SetPoint("LEFT", SEARCH.IN, 0)
	hint:SetPoint("RIGHT", -SEARCH.IN, 0)
	hint:SetJustifyH("LEFT")
	hint:SetWordWrap(false)
	f.hint = hint
	-- (A list of hints: the longest that is never cut.)
	function f:FitHint()
		if not hints then return end
		local room = self:GetWidth() - 2 * SEARCH.IN
		for i = 1, #hints do
			hint:SetText(hints[i])
			local wide = hint:GetUnboundedStringWidth()
			if i == #hints or (wide and not issecretvalue(wide) and wide <= room) then return end
		end
	end
	f:FitHint()
	f:SetScript("OnSizeChanged", function(self) self:FitHint() end)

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
	edit:SetScript("OnEditFocusGained", function()
		Lit(true)
		if opts.onFocus then opts.onFocus() end
	end)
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

-- CARET, CARET_GAP: a caption's caret and the room after it. COUNT_GAP: between a folded caption's title and its
-- count. RULE: before the hairline; RULE_LEAST: the least of it a folded caption keeps. FOLD_GAP: under a line of
-- folded captions. ASIDE: the carets while a search sets folding aside.
UI.GALLERY = { SEARCH = 26, SEARCH_MOST = 240, SEARCH_LEAST = 150, UNDER = 12, GAP = 12, CAPTION = 14, CAPTION_UNDER = 8,
	STRIP = 18, CLEAR = 64, CLEAR_H = 20, NONE = 28, TAB_GAP = 4, SEARCH_FEWEST = 90, SEARCH_PAD = 12,
	CARET = 10, CARET_GAP = 6, COUNT_GAP = 6, RULE = 10, RULE_LEAST = 16, FOLD_GAP = 10, ASIDE = 0.35,
	OPEN = 0, SHUT = math.pi / 2 }
local GALLERY = UI.GALLERY

local function NextRow(out, count, folded)
	count = count + 1
	local row = out[count]
	if not row then
		row = { ids = {}, cols = {}, heads = {}, x = 0 }
		out[count] = row
	end
	row.i, row.n, row.hn, row.folded = count, 0, 0, folded
	return row, count
end

local function AddHead(row, group, col, span, k, folded)
	row.hn = row.hn + 1
	local head = row.heads[row.hn]
	if not head then
		head = {}
		row.heads[row.hn] = head
	end
	head.title, head.col, head.span, head.count, head.folded = group.title, col, span, k, folded
end

local function Many(group, all) return all and #group.all or group.n end

function UI.GalleryFlow(groups, n, out, all, folds, step)
	local count, col, row = 0, n, nil
	local unit = 1   -- a folded caption's span on its line
	for g, group in ipairs(groups) do
		local ids = all and group.all or group.now
		local k = Many(group, all)
		if k > 0 and folds and folds:Folded(group.title) then
			-- A run of folded ones: each as wide as the widest needs, as many to a line as fit, the line shared out evenly.
			if not (row and row.folded) then
				local most = 1
				for o = g, #groups do
					local other = groups[o]
					local m = Many(other, all)
					if m > 0 then
						if not folds:Folded(other.title) then break end
						most = max(most, folds:Span(other.title, m, step))
					end
				end
				unit = floor(n / floor(n / min(most, n)))
				col = n
			end
			if col + unit > n then
				row, count = NextRow(out, count, true)
				col = 0
			end
			AddHead(row, group, col, unit, k, true)
			col = col + unit
		elseif k > 0 then
			-- From a row's start, never beside another. One with more cards than a row holds goes on under itself,
			-- its caption said once.
			col = n
			local i = 1
			while i <= k do
				if col >= n then
					row, count = NextRow(out, count, false)
					col = 0
				end
				local take = min(k - i + 1, n - col)
				if i == 1 then AddHead(row, group, col, take, k, false) end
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

-- (A row a category goes on in stands close under it: no caption, a card's gap over it. A line of folded captions
-- has no cards.)
function UI.GalleryRowTall(row, tall, next)
	if row.folded then return GALLERY.CAPTION + (next and GALLERY.FOLD_GAP or 0) end
	local gap = next and (next.hn > 0 and GALLERY.STRIP or GALLERY.GAP) or 0
	return (row.hn > 0 and GALLERY.CAPTION + GALLERY.CAPTION_UNDER or 0) + tall + gap
end

-- How far under a row's top its cards stand.
function UI.GalleryCardsAt(row)
	return row.hn > 0 and GALLERY.CAPTION + GALLERY.CAPTION_UNDER or 0
end

-- A caption: its title, the count while folded, a hairline to its end. With folds, a button with a caret first.
local function CaptionLit(head, on)
	local color = on and C.head or C.dim
	Theme.Ink(head.words, color)
	Theme.Ink(head.count, color)
	Theme.Tint(head.caret, color)
end
local function Caption(strip)
	local head = CreateFrame("Button", nil, strip)
	head:SetHeight(GALLERY.CAPTION)
	head.caret = head:CreateTexture(nil, "ARTWORK")
	UI.Mipped(head.caret, Shy.Skin.GLYPH.caret)
	head.caret:SetSize(GALLERY.CARET, GALLERY.CARET)
	head.caret:SetPoint("LEFT")
	head.words = UI.Text(head, "", UI.TYPE.note, true, C.dim)
	head.words:SetWordWrap(false)
	head.words:SetJustifyH("LEFT")
	head.count = UI.Text(head, "", UI.TYPE.note, false, C.dim)
	head.count:SetPoint("LEFT", head.words, "RIGHT", GALLERY.COUNT_GAP, 0)
	head.rule = head:CreateTexture(nil, "ARTWORK")
	Theme.Paint(head.rule, C.border, UI.RULE.faint)
	head.rule:SetHeight(1)
	CaptionLit(head, false)
	head:SetScript("OnEnter", function(self) CaptionLit(self, true) end)
	head:SetScript("OnLeave", function(self) CaptionLit(self, false) end)
	head:SetScript("OnClick", function(self)
		if not self.folds or self.folds.aside then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		self.folds:Toggle(self.title)
	end)
	head:EnableMouse(false)
	return head
end

function UI.GalleryCaptions(strip, row, step, room, folds)
	strip.heads = strip.heads or {}
	for i = 1, row.hn do
		local say = row.heads[i]
		local head = strip.heads[i]
		if not head then
			head = Caption(strip)
			strip.heads[i] = head
		end
		head.title, head.folds = say.title, folds
		local wide = say.span * step - GALLERY.GAP
		if room then wide = max(1, room(say, wide)) end
		local lead = folds and GALLERY.CARET + GALLERY.CARET_GAP or 0
		head.caret:SetShown(folds ~= nil)
		if folds then
			head.caret:SetRotation(say.folded and GALLERY.SHUT or GALLERY.OPEN)
			head.caret:SetAlpha(folds.aside and GALLERY.ASIDE or 1)
		end
		local takes = folds ~= nil and not folds.aside
		if head.takes ~= takes then
			head.takes = takes
			head:EnableMouse(takes)
			if not takes then CaptionLit(head, false) end
		end
		local folded = say.folded and true or false
		head.count:SetText(folded and tostring(say.count) or "")
		head.count:SetShown(folded)
		local after = folded and GALLERY.COUNT_GAP + (head.count:GetStringWidth() or 0) or 0
		head.words:ClearAllPoints()
		head.words:SetPoint("LEFT", lead, 0)
		head.words:SetWidth(0)
		head.words:SetText(say.title:upper())
		local fits = wide - lead - after
		if (head.words:GetStringWidth() or 0) > fits then head.words:SetWidth(max(1, fits)) end
		head.rule:ClearAllPoints()
		head.rule:SetPoint("LEFT", folded and head.count or head.words, "RIGHT", GALLERY.RULE, 0)
		head.rule:SetPoint("RIGHT")
		head:SetWidth(wide)
		head:ClearAllPoints()
		head:SetPoint("TOPLEFT", say.col * step, 0)
		head:Show()
	end
	for i = row.hn + 1, #strip.heads do strip.heads[i]:Hide() end
end

-- Folds

-- Every gallery's folds, by key: a fold changed in one is laid in each of its key.
local folding = setmetatable({}, { __mode = "k" })

-- The account's folded titles for a key (made when `make`), or nil.
local function FoldsKept(key, make)
	local db = ShyCoreDB
	if type(db) ~= "table" then return nil end
	local all = db.galleryFolds
	if type(all) ~= "table" then
		if not make then return nil end
		all = {}
		db.galleryFolds = all
	end
	local mine = all[key]
	if type(mine) ~= "table" then
		if not make then return nil end
		mine = {}
		all[key] = mine
	end
	return mine
end

local Folds = {}
Folds.__index = Folds

function Folds:Folded(title)
	if self.aside or title == nil then return false end
	local kept = FoldsKept(self.key)
	return kept ~= nil and kept[title] == true
end

function Folds:Toggle(title)
	if title == nil then return end
	local kept = FoldsKept(self.key, true)
	if not kept then return end
	kept[title] = not kept[title] or nil
	if next(kept) == nil then ShyCoreDB.galleryFolds[self.key] = nil end
	for other in pairs(folding) do
		if other.key == self.key and other.onChange then other.onChange() end
	end
end

function Folds:Aside(on)
	self.aside = on and true or false
end

-- How many card columns a folded caption needs: its caret, title, count and a little of its hairline.
function Folds:Span(title, k, step)
	if not step or step <= 0 then return 1 end
	local words, number = self.words, self.number
	words:SetText(title and title:upper() or "")
	number:SetText(tostring(k))
	local need = GALLERY.CARET + GALLERY.CARET_GAP + (words:GetUnboundedStringWidth() or 0) + GALLERY.COUNT_GAP
		+ (number:GetUnboundedStringWidth() or 0) + GALLERY.RULE + GALLERY.RULE_LEAST
	return math.ceil((need + GALLERY.GAP) / step)
end

function UI.GalleryFolds(key, parent, onChange)
	local folds = setmetatable({ key = key, onChange = onChange, aside = false }, Folds)
	-- (Measured in the captions' own fonts, as they are now.)
	folds.words = UI.Text(parent, "", UI.TYPE.note, true)
	folds.number = UI.Text(parent, "", UI.TYPE.note)
	folds.words:Hide()
	folds.number:Hide()
	folding[folds] = true
	return folds
end

-- Queries

-- MEMO: values read into filters kept before they are let go.
local QUERY = { MEMO = 64, LOW = -math.huge, HIGH = math.huge }

-- Each card's tags, by field, as lists of lower-case words: read once, as something is first typed.
local function Tagged(q, index)
	if q.tagged then return q.tagged end
	local tagged = {}
	for _, field in ipairs(q.names) do tagged[field] = {} end
	if q.tags then
		local ids = index:Ids()
		for d = 1, #ids do
			local id = ids[d]
			local tags = q.tags(id)
			if tags then
				for field, by in pairs(tagged) do
					local text = tags[field]
					if text ~= nil and text ~= "" then
						local words = {}
						for word in tostring(text):lower():gmatch("%S+") do words[#words + 1] = word end
						by[id] = words
					end
				end
			end
		end
	end
	q.tagged = tagged
	return tagged
end

-- A field's value as typed (a|b), read into what each choice takes: a range of numbers, or words that each begin a tag.
local function Filter(q, value)
	local memo = q.memo
	local filter = memo[value]
	if filter then return filter end
	if q.memoed >= QUERY.MEMO then
		wipe(memo)
		q.memoed = 0
	end
	filter = {}
	for piece in value:gmatch("[^|]+") do
		local low, high = Shy.Search.Range(piece)
		if low or high then
			filter[#filter + 1] = { low = low or QUERY.LOW, high = high or QUERY.HIGH }
		else
			local words = {}
			for word in piece:gmatch("[%w\128-\255]+") do words[#words + 1] = word end
			if words[1] then filter[#filter + 1] = { words = words } end
		end
	end
	memo[value], q.memoed = filter, q.memoed + 1
	return filter
end

-- Whether a card's tags in a field (words) take one of the filter's choices.
local function Takes(words, filter)
	for c = 1, #filter do
		local choice = filter[c]
		local want = choice.words
		if want then
			local all = true
			for w = 1, #want do
				local hit = false
				for j = 1, #words do
					if words[j]:find(want[w], 1, true) == 1 then
						hit = true
						break
					end
				end
				if not hit then
					all = false
					break
				end
			end
			if all then return true end
		else
			for j = 1, #words do
				local v = tonumber(words[j])
				if v and v >= choice.low and v <= choice.high then return true end
			end
		end
	end
	return false
end

-- What the index finds for `words`: put in `set` (mode "fill"), or taken out of it ("drop").
local function Through(q, index, words, set, mode)
	local ids, n = index:Find(words)
	q.asked = words
	if mode == "fill" then
		for i = 1, n do set[ids[i]] = true end
	else
		for i = 1, n do set[ids[i]] = nil end
	end
end

function UI.GalleryQuery(index, typed, q)
	if not q.named then
		q.named, q.memo, q.memoed, q.words, q.lit = {}, {}, 0, {}, {}
		for _, field in ipairs(q.names) do q.named[field:lower()] = field end
	end
	local terms = Shy.Search.Parse(typed, q.named).terms
	local words, lit = q.words, q.lit
	local nw, nl, any = 0, 0, false
	for t = 1, #terms do
		local term = terms[t]
		if term.field then
			if term.value ~= "" then any = true end
		elseif term.alts[1] then
			any = true
			if not term.neg then
				for a = 1, #term.alts do
					nl = nl + 1
					lit[nl] = term.alts[a]
				end
				if not term.alts[2] then
					nw = nw + 1
					words[nw] = term.alts[1]
				end
			end
		end
	end
	if not any then
		local changed = q.had == true
		q.had = false
		-- (Nothing lit: the index's last words may have been ones left out.)
		if q.asked and q.asked ~= "" then
			index:Find("")
			q.asked = ""
		end
		return nil, changed
	end
	local cur = q.cur or {}
	q.cur = cur
	wipe(cur)
	-- Plain words: what the index finds for all of them. None: every card.
	if nw > 0 then
		Through(q, index, table.concat(words, " ", 1, nw), cur, "fill")
	else
		local ids = index:Ids()
		for d = 1, #ids do cur[ids[d]] = true end
	end
	local scratch = q.scratch or {}
	q.scratch = scratch
	local tagged
	for t = 1, #terms do
		local term = terms[t]
		if term.field then
			if term.value ~= "" then
				tagged = tagged or Tagged(q, index)
				local filter, by = Filter(q, term.value), tagged[term.field]
				if filter[1] then
					for id in pairs(cur) do
						local tags = by and by[id]
						local takes = tags ~= nil and Takes(tags, filter)
						if takes == term.neg then cur[id] = nil end
					end
				end
			end
		elseif term.neg then
			for a = 1, #term.alts do Through(q, index, term.alts[a], cur, "drop") end
		elseif term.alts[2] then
			-- Either one: what any of them finds.
			wipe(scratch)
			for a = 1, #term.alts do Through(q, index, term.alts[a], scratch, "fill") end
			for id in pairs(cur) do
				if not scratch[id] then cur[id] = nil end
			end
		end
	end
	-- (The index's last words are the ones a card's name lights: every word looked for, none left out.)
	local shown = nl > 0 and table.concat(lit, " ", 1, nl) or ""
	if q.asked ~= shown then
		index:Find(shown)
		q.asked = shown
	end
	for i = nw + 1, #words do words[i] = nil end
	for i = nl + 1, #lit do lit[i] = nil end
	-- The same cards as last time: said so, the last answer kept.
	local count = 0
	for _ in pairs(cur) do count = count + 1 end
	local last = q.found
	if q.had and last and q.count == count then
		local same = true
		for id in pairs(cur) do
			if not last[id] then
				same = false
				break
			end
		end
		if same then return last, false end
	end
	q.found, q.cur, q.count, q.had = cur, last, count, true
	return cur, true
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
	if search.FitHint then search:FitHint() end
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
