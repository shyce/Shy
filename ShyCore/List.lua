-- Long lists, search boxes, found-word marks and card galleries.
--
-- UI.List: a virtual list with rows of any height. Only rows in view are placed. Rows are made as they come into
-- view, at most LIST.ROWS a frame.
--   local list = UI.List(parent, width, height, opts)
--       opts.draw(item, may, stop) -> frame, made   the item's row, a child of list.view. nil when it isn't made yet
--                                       and `may` is false; it's asked for again next frame. made: this call created
--                                       it. stop: the debugprofilestop() time by which to be done
--       opts.release(frame)             a row left the view and can be reused (optional)
--       opts.over(item)                 the row under the mouse changed (nil: none)
--       opts.onPlace(offset)            rows were placed. offset: how far the list is scrolled
--       opts.bar                        room kept for the scroll bar (LIST.BAR). Less lets rows draw past their
--                                       right edge
--       opts.lead                       visible room left of the rows, for a fold's caret (0)
--   list:SetItems(items, fresh, defer)   items[i] = { h = height, x = left offset (0), blank = a gap with no row }, top
--                                 down. The caller owns the tables; the list writes item.y. fresh: new rows fade in.
--                                 defer: make no new rows this frame
--   list:Resize(width, height)
--   list:Go(y, now)               scrolls y to the top. now: without the glide
--   list:At()                     the scroll offset;  list:ItemAt(y) -> item, index
--   list:Again()                  places the visible rows again, after an item's row changed
--   list.view, list.scroll, list.tall (all rows' height)
--
-- UI.SearchBox: an edit box with a lens, a hint and a clear button. Esc clears the text first, then drops focus.
--   local box = UI.SearchBox(parent, width, opts)
--       opts.placeholder   the hint while empty. A list: the first that fits the box, else the last
--       opts.onChange(text)  after opts.settle seconds without a key (0.2; 0: every key). Immediately on Enter, clear,
--                          focus lost, hide or a click elsewhere. Never twice with the same text
--       opts.onEnter(text)      opts.height (28)      opts.maxLetters (60)
--       opts.onFocus()     on focus, before the first letter: a chance to build the search data
--   box:SetText(text)   box:GetText()   box:Focus()   box:FitHint() (after a width change)   box.edit
--
-- UI.Marks: puts a badge in the accent color behind each found word of a font string. The font string's shadow is
-- off while it has badges, because a shadow applies to the whole text and blurs the words on them.
--   local marks = UI.Marks(fontString)
--   marks:Set(text, ranges, starts)   text: without color codes. ranges: from, to byte pairs, one per word (nil: plain
--                                 text). starts: see MarksProto:Set
--
-- Galleries: cards in categories, with a search box. Each category starts a new row under its caption.
--   UI.GALLERY                      sizes and gaps
--   UI.GalleryFlow(groups, n, out, folds) -> rows   splits the categories into rows of `n` cards. rows: how many.
--                                   groups[i] = { title = , now = the listed ids, n = #now }. folds: from
--                                   UI.GalleryFolds. Fills `out`, reusing its tables: out[i] = { n = cards, ids = ,
--                                   cols = , hn = captions, folded = caption only, group = title,
--                                   heads = { { title, col, span, count, folded } } }
--   UI.GalleryRowTall(row, tall, next) -> a row's height with cards `tall` high, plus the gap to the row `next`
--   UI.GalleryCardsAt(row) -> how far below the row's top its cards start
--   UI.GalleryCaptions(strip, row, step, folds, high)   lays out a row's captions on its frame (strip.heads).
--                                   step: a card's width plus its gap. folds: captions get a caret and fold on click
--                                   (optional). The caret hangs UI.FoldHang() left of the cards; leave room for it.
--                                   high: a card's height, for the line down the left of an open category (optional)
--   UI.GalleryFolds(key) -> folds   which categories are folded, saved per account in
--                                   ShyCoreDB.galleryFolds[key][title]. Set folds.onChange to lay out again when a fold
--                                   changes in any gallery with this key
--     folds:Folded(title)   folds:Toggle(title)
--     folds:Aside(on)       while searching: every category is open, carets are dim and don't click
--   UI.GalleryFade(folds, row, frame)   fades `frame` in when the row's category was just opened
--   UI.GalleryCard, UI.GalleryCardWords, ...   the cards; listed above UI.GalleryCard
--   UI.GalleryQuery(index, typed, q) -> found, changed   runs a typed query on a Shy.Search index. Words match in any
--                                   order. a|b: either. -word: without it. field:value: a tag starting with value;
--                                   numbers take ranges (bars:2+, bars:1-2, bars:<3). -field:value: without it.
--                                   q: this gallery's state, kept between calls. q.names = { field, ... }. q.tags(id) ->
--                                   { [field] = "words" }, or nil: then no field filter matches it.
--                                   found: { [id] = true }, nil when nothing filters. changed: false when the result
--                                   is the same as last time
--   UI.GalleryNone(f, words, under) -> say(count)   an empty message and a Clear button that empties f.search.
--                                   say(count) shows them while count is 0
--   UI.GallerySearchBeside, UI.GallerySearchOnTabs   put the search box on a tab row; see there
local Shy = Shy
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local floor, max, min = math.floor, math.max, math.min

-- BAR: room for the scroll bar. ROWS, BUDGET: the most new rows made in one frame, and the most ms spent on them.
-- FADE: a new row's fade in, in seconds.
local LIST = { BAR = 14, ROWS = 2, BUDGET = 1.5, FADE = Shy.UI.MOTION.fade }

function LIST.PadGo(self, y) self:Go(y, true) end
function LIST.Was(self) return self.scroll:Was() end

function UI.List(parent, width, height, opts)
	opts = opts or {}
	local list = { items = {}, n = 0, tall = 0, at = 0, round = 0, shown = {}, was = {}, keep = {}, height = height }
	local scroll, view
	local lead = opts.lead or 0

	local function Index(y)
		local items, lo, hi = list.items, 1, list.n
		while lo < hi do
			local mid = floor((lo + hi) / 2)
			local item = items[mid]
			if item.y + item.h > y then hi = mid else lo = mid + 1 end
		end
		return lo
	end

	-- OnUpdate while rows are missing. Skipped if the list was already placed this frame, so one frame never makes
	-- two frames' worth of rows.
	local Again = Shy.Clocked("list: rows still to be made", function()
		if list.placed ~= GetTime() then list:Place() end
	end)

	function list:Place(offset, defer)
		offset = floor((offset or self.at) + 0.5)
		self.at = offset
		local items, n = self.items, self.n
		local foot = offset + self.height
		local shown, was = self.was, self.shown
		self.shown, self.was = shown, was
		self.round, self.placed = self.round + 1, GetTime()
		local round, count, waiting, new, spent = self.round, 0, false, 0, defer == true
		local first = Index(offset)
		local release, wasN = opts.release, #was
		-- Release rows that left the view before drawing, so draw() can reuse them right away.
		if release and wasN > 0 then
			local keep = self.keep
			wipe(keep)
			for i = first, n do
				local item = items[i]
				if item.y >= foot then break end
				if item.h > 0 and not item.blank then keep[item] = true end
			end
			for i = wasN, 1, -1 do
				local frame = was[i]
				local item = frame.listItem
				if not (item and keep[item]) then
					frame:Hide()
					frame.listItem = nil
					release(frame)
					was[i] = was[wasN]
					was[wasN] = nil
					wasN = wasN - 1
				end
			end
		end
		local from = debugprofilestop()
		for i = first, n do
			local item = items[i]
			if item.y >= foot then break end
			if item.h > 0 and not item.blank then
				local may = not spent and new < LIST.ROWS and ((new == 0 and count == 0) or debugprofilestop() - from < LIST.BUDGET)
				local frame, made = opts.draw(item, may, from + LIST.BUDGET)
				if made then new = new + 1 end
				if frame then
					count = count + 1
					shown[count] = frame
					frame.listItem = item
					local x, y = item.x or 0, item.y - offset
					if frame.listX ~= x or frame.listY ~= y then
						frame.listX, frame.listY = x, y
						frame:SetPoint("TOPLEFT", view, "TOPLEFT", lead + x, -y)
					end
					if not frame:IsShown() then
						frame:Show()
						if self.fresh then UI.FadeIn(frame, LIST.FADE) end
					end
					frame.listRound = round
				else
					waiting = true
					if may then spent = true end
				end
			end
		end
		for i = wasN, 1, -1 do
			local frame = was[i]
			if frame.listRound ~= round then
				frame:Hide()
				frame.listItem = nil
				if release then release(frame) end
			end
			was[i] = nil
		end
		-- Rows made over the next frames still fade in.
		if not waiting then self.fresh = nil end
		if self.waiting ~= waiting then
			self.waiting = waiting
			view:SetScript("OnUpdate", waiting and Again or nil)
		end
		if self.Look then self:Look() end   -- rows can move under a still mouse
		if opts.onPlace then opts.onPlace(offset) end
	end

	function list:Again() self:Place() end

	function list:SetItems(items, fresh, defer)
		self.items, self.n = items, #items
		local y = 0
		for i = 1, self.n do
			local item = items[i]
			item.y = y
			y = y + item.h
		end
		self.tall, self.fresh = y, fresh
		scroll.content:SetHeight(max(1, y))
		-- The client updates the scroll range a frame late, so clamp it here.
		local far = max(0, y - self.height)
		if scroll:At() > far then scroll:SetVerticalScroll(far) end
		self:Place(min(self.at, far), defer)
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

	-- The range is computed here: the client's is a frame late, and would clamp a jump made in that frame.
	scroll = UI.ScrollArea(parent, width, height, { smooth = true, onScroll = function(_, offset) list:Place(offset) end,
		range = function() return max(0, list.tall - list.height) end })
	view = CreateFrame("Frame", nil, parent)
	view:SetPoint("TOPLEFT", scroll, "TOPLEFT", -lead, 0)
	view:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", -(opts.bar or LIST.BAR), 0)
	view:SetClipsChildren(true)
	view:SetFrameLevel(scroll:GetFrameLevel() + 2)
	list.scroll, list.view = scroll, view
	-- Gamepad navigation. UI.PadArea calls PadGo and Was.
	list.PadGo, list.Was = LIST.PadGo, LIST.Was
	UI.PadArea(view, list)

	-- Finds the row under the mouse by position. A row's OnEnter and OnLeave won't do, because its buttons take the
	-- mouse from it. Runs when the mouse moves (LIST.Moved) and when rows are placed.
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
			-- While a menu is open, its row stays lit.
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

-- Lists with opts.over. Cursor moves only do work while one of them is visible.
LIST.watched = setmetatable({}, { __mode = "k" })
LIST.Moved = Shy.Clocked("list: the row under the mouse", function()
	for list in pairs(LIST.watched) do
		if list.view:IsVisible() then list:Look() end
	end
end)
local function CursorMoved()
	for list in pairs(LIST.watched) do
		if list.view:IsVisible() then
			LIST.Moved()
			return
		end
	end
end
function LIST.Watch(list)
	if not LIST.heard and Shy.Hover and Shy.Hover.OnCursor then
		LIST.heard = true
		Shy.Hover.OnCursor(CursorMoved)
	end
	LIST.watched[list] = true
end

-- LENS, CROSS: glyph sizes. IN: the text's inset, left and right. GROW: seconds the focus line takes to grow.
local SEARCH = { H = 28, LENS = 12, IN = 30, CROSS = 8, GROW = 0.18 }

function UI.SearchBox(parent, width, opts)
	opts = opts or {}
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(width, opts.height or SEARCH.H)
	UI.Skin(f, C.bg, C.border)
	UI.Field(f)
	local lens = f:CreateTexture(nil, "ARTWORK")
	lens:SetPoint("LEFT", 10, 0)
	UI.FieldGlyph(lens, "lens", Shy.Skin.GLYPH.lens, SEARCH.LENS)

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
	-- Hints are listed longest first.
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
	cross.glyph:SetPoint("CENTER")
	UI.FieldGlyph(cross.glyph, "clear", UI.CLOSE_GLYPH, SEARCH.CROSS)
	cross:SetScript("OnEnter", function(self) UI.FieldGlyphLit(self.glyph, true) end)
	cross:SetScript("OnLeave", function(self) UI.FieldGlyphLit(self.glyph, false) end)
	cross:Hide()

	-- The focus line: grows from the left on focus, shrinks back when focus is lost.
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
		UI.FieldGlyphLit(lens, on)
		UI.SetBorder(f, on and C.hot or C.border)
		f:SetScript("OnUpdate", Grow)
	end

	-- The hint and cross update on every key. onChange waits for a pause (UI.Settle).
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
	-- Hidden while onChange is still waiting: call it now.
	f:SetScript("OnHide", function()
		if Waits() then Now() end
	end)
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

-- PAD: how far a badge reaches past its word on each side. TALL: added to the font size for the badge's height.
local MARK = { PAD = 3, TALL = 5 }

-- The badge's r, g, b, and the color code for text on it. Cached until the theme changes: finding a readable text
-- color is slow. MARK.lit is the color code for a found word without a badge.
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

local markHost, markMeasure
local function MarkMeasure()
	if not markMeasure then
		markHost = CreateFrame("Frame")
		markHost:Hide()
		markMeasure = markHost:CreateFontString(nil, "BACKGROUND")
		markMeasure:Hide()
	end
	return markMeasure
end

local function MarksShadow(self, off)
	local fs = self.fs
	-- Text with a theme text effect: the theme turns the effect off and on, since it restyles the text on every change.
	if Theme.HoldPlain(fs, off) then return end
	if off and not self.kept then
		local x, y = fs:GetShadowOffset()
		local r, g, b, a = fs:GetShadowColor()
		self.kept = { x, y, r, g, b, a }
		fs:SetShadowOffset(0, 0)
		fs:SetShadowColor(0, 0, 0, 0)
	elseif not off and self.kept then
		local kept = self.kept
		fs:SetShadowOffset(kept[1], kept[2])
		fs:SetShadowColor(kept[3], kept[4], kept[5], kept[6])
		self.kept = nil
	end
end

local MarksProto = {}
-- starts: for text with line breaks, the byte where each line after the first begins. false: the line breaks aren't
-- known, so found words get the accent color and no badge.
function MarksProto:Set(text, ranges, starts)
	local fs, plates = self.fs, self.plates
	local n = ranges and floor(#ranges / 2) or 0
	if n == 0 then
		fs:SetText(text)
	elseif starts == false then
		n = 0
		Badge()
		fs:SetText(Shy.Search.Mark(text, ranges, MARK.lit, "|r"))
	else
		local r, g, b, open = Badge()
		fs:SetText(Shy.Search.Mark(text, ranges, open, "|r"))
		local file, size, flags = fs:GetFont()
		local measure = MarkMeasure()
		measure:SetFont(file, size, flags)
		local host = fs:GetParent()
		local room = fs:GetWidth() or 0
		local lines = starts and #starts + 1 or 1
		local tall = lines > 1 and (fs:GetStringHeight() or 0) / lines or 0
		if tall <= 0 then tall = size + 2 end
		for i = 1, n do
			local from, to = ranges[i * 2 - 1], ranges[i * 2]
			-- The word's x is the width of its line up to the word's end, less the word.
			local line = 0
			while lines > 1 and starts[line + 1] and starts[line + 1] <= from do line = line + 1 end
			measure:SetText(text:sub(from, to))
			local word = measure:GetUnboundedStringWidth() or 0
			measure:SetText(text:sub(line > 0 and starts[line] or 1, to))
			local at = (measure:GetUnboundedStringWidth() or 0) - word
			local plate = plates[i]
			if not plate then
				plate = host:CreateTexture(nil, "ARTWORK")
				plate:SetSnapToPixelGrid(true)
				plate:SetTexelSnappingBias(0)
				plates[i] = plate
			end
			-- Where a single line is cut off, the badge ends too. A word wholly past that gets none.
			if lines == 1 and room > 0 and at + word > room + 1 then word = room - at end
			if word < 1 then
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
	MarksShadow(self, badged)
end

function MarksProto:Hide()
	local plates = self.plates
	for i = 1, #plates do plates[i]:Hide() end
	MarksShadow(self, false)
end

local MARKS_MT = { __index = MarksProto }

function UI.Marks(fs)
	return setmetatable({ fs = fs, plates = {} }, MARKS_MT)
end

-- Galleries

-- SEARCH: the search box's height. SEARCH_MOST, SEARCH_LEAST: its widths. SEARCH_FEWEST: its smallest width on a tab
-- row. SEARCH_PAD: added to the hint's height there. UNDER: below the search box. GAP: between cards. CAPTION: a
-- caption's height. CAPTION_UNDER: from it to the cards. Fold.lua sets both from UI.FOLD_HEAD. STRIP: above a new
-- category. FOLD_GAP: below a folded caption. ASIDE: the carets' alpha while searching. NONE: above the empty message.
-- CLEAR, CLEAR_H: its Clear button's width and height.
UI.GALLERY = { SEARCH = 26, SEARCH_MOST = 240, SEARCH_LEAST = 150, UNDER = 12, GAP = 12, CAPTION = 30, CAPTION_UNDER = 2,
	STRIP = 18, CLEAR = 64, CLEAR_H = 20, NONE = 28, SEARCH_FEWEST = 90, SEARCH_PAD = 12,
	FOLD_GAP = 0, ASIDE = 0.35,
	-- Cards. EDGE: the border around the picture. WORDS: the text area's height below it. NAME_AT: from the picture to
	-- the name. LINE: from the name to the line below. IN: the text's side inset. BADGE, BADGE_IN: as in UI.CARD.
	-- SHAPE: a screen picture's height divided by its width. PER_ROW: the fewest cards in a row, PER_ROW_NARROW on a
	-- page narrower than NARROW. CARD_WIDE: a row gets another card once each would be wider than this.
	PER_ROW = 3, PER_ROW_NARROW = 2, NARROW = 600, CARD_WIDE = 250,
	EDGE = 1, WORDS = UI.CARD.WORDS, NAME_AT = 8, LINE = 3, IN = 10, BADGE = UI.CARD.BADGE, BADGE_IN = UI.CARD.BADGE_IN, SHAPE = 9 / 16,
	-- Behind a screen picture (UI.MiniScreen). field: the color around it. ground: its background.
	PICTURE = { field = { 0.03, 0.035, 0.045, 1 }, ground = { 0.105, 0.12, 0.155 } } }
local GALLERY = UI.GALLERY

-- Gallery cards: a picture with a name and one line of text below, and a badge in the picture's top right corner.
--   local card = UI.GalleryCard(parent)       a button. Set card.picture (a child frame) before UI.GalleryCardWords
--   UI.GalleryCardWords(card)                 adds card.name, card.short and card.used (the badge)
--   UI.GalleryCardSize(card, wide, tall, extra, sized)   tall: the picture's height. extra: more room below it, for
--                                             two lines of text. sized: the picture sizes itself
--   UI.GalleryCardLit(card, lit, hot)         lit: picked. hot: under the mouse
--   UI.GalleryCardEdge(card, lit)             only its border and the line under the picture
--   UI.GalleryCardUsed(card, words, color)    the badge's text (nil: no badge)
--   UI.GalleryRaise(card, frame, level)       keeps a frame of yours above the picture, by default as high as the badge
--   UI.GalleryCardTo(card, parent)            moves a card to another parent
function UI.GalleryCard(parent)
	local card = CreateFrame("Button", nil, parent)
	UI.Skin(card, C.row)
	UI.CardGlow(card)
	return card
end

-- Keeps `frame` above the card's picture. Changing a frame's parent resets the levels of everything in it, so move a
-- card with UI.GalleryCardTo.
function UI.GalleryRaise(card, frame, level)
	card.raised = card.raised or {}
	card.raised[frame] = level or GALLERY.BADGE
	frame:SetFrameLevel(card:GetFrameLevel() + card.raised[frame])
end
function UI.GalleryCardTo(card, parent)
	card:SetParent(parent)
	local base = card:GetFrameLevel()
	for frame, level in pairs(card.raised or {}) do frame:SetFrameLevel(base + level) end
end

function UI.GalleryCardWords(card)
	-- Anchored at both sides, so it reaches the border on each.
	card.picture:SetPoint("TOPLEFT", GALLERY.EDGE, -GALLERY.EDGE)
	card.picture:SetPoint("TOPRIGHT", -GALLERY.EDGE, -GALLERY.EDGE)
	-- Moves the card's border above its picture.
	local rim = CreateFrame("Frame", nil, card)
	rim:SetAllPoints()
	UI.GalleryRaise(card, rim, GALLERY.BADGE - 1)
	for _, edge in ipairs(card.shyEdges or {}) do edge:SetParent(rim) end
	-- The line between the picture and the words. UI.GalleryCardLit colors it.
	local rule = rim:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", card.picture, "BOTTOMLEFT")
	rule:SetPoint("TOPRIGHT", card.picture, "BOTTOMRIGHT")
	rule:SetHeight(GALLERY.EDGE)
	rule:SetSnapToPixelGrid(false)
	rule:SetTexelSnappingBias(0)
	card.rule = rule
	card.name = UI.Text(card, "", UI.TYPE.card, true)
	card.name:SetJustifyH("LEFT")
	card.name:SetWordWrap(false)
	card.short = UI.Text(card, "", UI.TYPE.note, false, C.dim)
	card.short:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -GALLERY.LINE)
	card.short:SetJustifyH("LEFT")
	card.short:SetWordWrap(false)
	card.used = UI.CardBadge(card, card.picture)
	UI.GalleryRaise(card, card.used)
	card.used:Hide()
end
function UI.GalleryCardSize(card, wide, tall, extra, sized)
	card:SetSize(wide, GALLERY.EDGE + tall + GALLERY.WORDS + (extra or 0))
	if not sized then card.picture:SetSize(wide - 2 * GALLERY.EDGE, tall) end
	card.name:SetPoint("TOPLEFT", GALLERY.IN, -(GALLERY.EDGE + tall + GALLERY.NAME_AT))
	card.short:SetWidth(wide - 2 * GALLERY.IN)
end
function UI.GalleryCardEdge(card, lit)
	UI.SetBorder(card, lit and C.hot or C.border)
	UI.Paint(card.rule, lit and C.hot or C.border)
end
function UI.GalleryCardLit(card, lit, hot)
	UI.GalleryCardEdge(card, lit or hot)
	UI.Ink(card.name, lit and C.head or C.text)
	UI.CardShine(card, lit)
end
function UI.GalleryCardUsed(card, words, color)
	card.used:SetShown(words ~= nil)
	if words then card.used:Set({ text = words, color = color or C.good }) end
end

local function NextRow(out, count, folded)
	count = count + 1
	local row = out[count]
	if not row then
		row = { ids = {}, cols = {}, heads = {} }
		out[count] = row
	end
	row.i, row.n, row.hn, row.folded, row.group = count, 0, 0, folded, nil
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

function UI.GalleryFlow(groups, n, out, folds)
	local count, col, row = 0, n, nil
	for _, group in ipairs(groups) do
		local ids, k = group.now, group.n
		if k > 0 and folds and folds:Folded(group.title) then
			-- Folded: a row with only the caption.
			row, count = NextRow(out, count, true)
			AddHead(row, group, 0, n, k, true)
			col = n
		elseif k > 0 then
			col = n
			local i = 1
			while i <= k do
				if col >= n then
					row, count = NextRow(out, count, false)
					row.group = group.title
					col = 0
				end
				local take = min(k - i + 1, n - col)
				if i == 1 then
					-- The caption spans the whole row, however few cards there are.
					AddHead(row, group, col, n, k, false)
					row.heads[row.hn].rows = math.ceil(k / n)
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

-- The gap below is GAP when the next row continues the category, STRIP when a new one starts.
function UI.GalleryRowTall(row, tall, next)
	if row.folded then return GALLERY.CAPTION + (next and GALLERY.FOLD_GAP or 0) end
	local gap = next and (next.hn > 0 and GALLERY.STRIP or GALLERY.GAP) or 0
	return (row.hn > 0 and GALLERY.CAPTION + GALLERY.CAPTION_UNDER or 0) + tall + gap
end

function UI.GalleryCardsAt(row)
	return row.hn > 0 and GALLERY.CAPTION + GALLERY.CAPTION_UNDER or 0
end

-- A UI.FoldHead. Its mouse is off until UI.GalleryCaptions is given folds.
local function Caption(strip)
	local head = UI.FoldHead(strip, 1, "", function(self)
		if not self.folds or self.folds.aside then return end
		self.folds:Toggle(self.title)
	end, { hang = true, tall = GALLERY.CAPTION })
	head.words:SetWordWrap(false)
	head.words:SetJustifyH("LEFT")
	head:EnableMouse(false)
	return head
end

function UI.GalleryCaptions(strip, row, step, folds, high)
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
		local K = UI.FOLD_HEAD
		local lead = folds and UI.FoldHang() or 0
		head.caret:SetShown(folds ~= nil)
		if folds then head.caret:SetAlpha(folds.aside and GALLERY.ASIDE or 1) end
		local takes = folds ~= nil and not folds.aside
		if head.takes ~= takes then
			head.takes = takes
			head:EnableMouse(takes)
			if not takes then head:Over(false) end
		end
		local folded = say.folded and true or false
		head.words:ClearAllPoints()
		head.words:SetPoint("LEFT", lead, 0)
		head.words:SetWidth(0)
		head:SetTitle(say.title)
		head:Lay(not folded, folded and tostring(say.count) or "", 0)
		local after = folded and K.air + (head.count:GetStringWidth() or 0) or 0
		local fits = wide - after
		if (head.words:GetStringWidth() or 0) > fits then head.words:SetWidth(max(1, fits)) end
		head:SetWidth(wide + lead)
		head:Rule()
		head:ClearAllPoints()
		head:SetPoint("TOPLEFT", say.col * step - lead, 0)
		-- The spine is the line down the left of an open category's cards.
		local rows = folds and high and not folded and say.rows or 0
		head:Spine(rows > 0 and GALLERY.CAPTION_UNDER + rows * high + (rows - 1) * GALLERY.GAP or 0)
		head:Show()
	end
	for i = row.hn + 1, #strip.heads do strip.heads[i]:Hide() end
end

-- Folds

-- All folds objects, weak. A toggle updates every gallery with the same key.
local folding = setmetatable({}, { __mode = "k" })

-- The saved { [title] = true } for a key, or nil. make: create it.
local function FoldsKept(key, make)
	local db = ShyCoreDB
	if type(db) ~= "table" then return nil end
	-- Clears folds once per account: older saves hold folds the player didn't make.
	if db.galleryOpened ~= 1 then
		db.galleryOpened, db.galleryFolds = 1, nil
	end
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
	local opened = not kept[title] and title or nil
	if next(kept) == nil then ShyCoreDB.galleryFolds[self.key] = nil end
	-- `opened` is only set during onChange. UI.GalleryFade reads it.
	for other in pairs(folding) do
		if other.key == self.key and other.onChange then
			other.opened = opened
			other.onChange()
			other.opened = nil
		end
	end
end

function Folds:Aside(on)
	self.aside = on and true or false
end

function UI.GalleryFade(folds, row, frame)
	if folds and folds.opened and row and row.group == folds.opened then UI.FadeIn(frame, UI.FOLD_HEAD.fade) end
end

function UI.GalleryFolds(key)
	local folds = setmetatable({ key = key, aside = false }, Folds)
	folding[folds] = true
	return folds
end

-- Queries

-- MEMO: how many parsed filters are cached before the cache is cleared.
local QUERY = { MEMO = 64, LOW = -math.huge, HIGH = math.huge }

-- tagged[field][id] = a card's tags as a list of lowercase words. Built once, on the first field filter.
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

-- Parses a field's typed value (a|b) into choices: { low, high } for a number range, or { words }.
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

-- True when a card's tags match any choice. Every word of a word choice must start one of the tags.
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

-- Searches the index and adds the ids to `set` (mode "fill") or removes them ("drop").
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
		-- Card names highlight the index's last search, so clear it.
		if q.asked and q.asked ~= "" then
			index:Find("")
			q.asked = ""
		end
		return nil, changed
	end
	local cur = q.cur or {}
	q.cur = cur
	wipe(cur)
	-- Start with the plain words' matches, or with every card.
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
			-- a|b: keep ids that match any of them.
			wipe(scratch)
			for a = 1, #term.alts do Through(q, index, term.alts[a], scratch, "fill") end
			for id in pairs(cur) do
				if not scratch[id] then cur[id] = nil end
			end
		end
	end
	-- Card names highlight the index's last search, so end with every wanted word and no excluded ones.
	local shown = nl > 0 and table.concat(lit, " ", 1, nl) or ""
	if q.asked ~= shown then
		index:Find(shown)
		q.asked = shown
	end
	for i = nw + 1, #words do words[i] = nil end
	for i = nl + 1, #lit do lit[i] = nil end
	-- Same ids as last time: return the last table.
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
		if count == 0 and not f.clear then
			f.clear = UI.Button(f, "Clear", GALLERY.CLEAR, function() f.search:SetText("") end)
			f.clear:SetHeight(GALLERY.CLEAR_H)
			f.clear:SetPoint("TOP", f.none, "BOTTOM", 0, -8)
		end
		if f.clear then f.clear:SetShown(count == 0) end
	end
end

-- The width left for a search box to the right of `tabs`, or nil when it's too little.
function UI.GallerySearchBeside(tabs, width)
	local left = width - tabs:GetWidth() - GALLERY.GAP
	return left >= GALLERY.SEARCH_LEAST and math.min(GALLERY.SEARCH_MOST, left) or nil
end

local onTabs = setmetatable({}, { __mode = "k" })
-- Fits a search box into the room its tabs leave. Whole units, so its 1px sides stay visible.
local function Beside(search)
	local at = onTabs[search]
	at.tabs:Measure()
	local left = at.width - at.tabs:GetWidth() - GALLERY.GAP
	search:SetWidth(math.floor(math.max(GALLERY.SEARCH_FEWEST, math.min(GALLERY.SEARCH_MOST, left))))
	local tall = (search.hint:GetStringHeight() or 0) + GALLERY.SEARCH_PAD
	search:SetHeight(math.floor(math.min(at.tabs:GetHeight() - 2, math.max(GALLERY.SEARCH, tall)) + 0.5))
	if search.FitHint then search:FitHint() end
end
-- Puts gallery.search at the right end of its tab row. It shows and hides with the gallery and refits when the font
-- changes. width: the tab row's. top: the y offset from host's top (0). count: a font string that shows and hides with
-- it (optional).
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
