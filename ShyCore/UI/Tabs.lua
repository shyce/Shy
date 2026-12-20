-- Shy.UI's tabs: UI.Tabs, the edges a strip of them runs past (UI.EdgeArt), and UI.GlyphArt.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C = Shy.UI, Shy.Theme, Shy.UI.colors
local Color, MENU_CELL, Sound = P.Color, P.MENU_CELL, P.Sound

-- Tabs. Returns a frame with :Select(i); onSelect(i) is called on change.
--
-- On a page the tabs sit on a thin rule with an accent line under the open one. In a window's title
-- strip, pass the window's UI.Panel as `strip` and anchor the tabs to the strip's foot: they then sit
-- on the panel's own accent line, and the open tab is the lit stretch of it.
--   local tabs = UI.Tabs(header, labels, onSelect, nil, 17, box)   -- box: a UI.Panel with a title
--   tabs:SetPoint("BOTTOMLEFT", 230, 0)
-- opts, the seventh: `tall`, the tabs' height (30), and `mid`, where their words stand down from their top (a
-- piece's strip: UI.HEAD_MID); the open tab's glow rises no higher than the tabs.
-- A strip whose tabs come and go (a window's conversations):
--   tabs:SetLabels(labels)   other tabs in place of these; returns the tabs, for scripts of the caller's own
--   tabs:SetTint(i, color)   tab i's lit stretch and glow in this color (nil: the theme's)
--   tabs:SetInk(i, open, rest)  tab i's words in colors of their own, open (or under the mouse) and at rest (nil: the strip's)
--   tabs:SetCount(i, n)      a quiet dim count after tab i's words (nil: none); SetBadge is the gold one, for attention
--   tabs:SetMark(i, glyph, color)  a small glyph right after tab i's words (the spec you're in: a tick); nil: none
--   tabs:SetLocked(i, why)   tab i shut: its words dim, a click does nothing, its hover says `why`. nil: open again
--   tabs:SetRoom(width)      the most they take: past it they scroll (the wheel, unless they stand in a page that
--                            scrolls: UI.InScroll; the open tab is kept in view),
--                            and an edge they run past is shaded, the strip's face thickening over them, a click
--                            there scrolling that way. tabs.overflow says whether they do
--   tabs:ScrollBy(dx)        scrolls them dx along (held within what there is)
--   tabs:Reveal(i)           scrolls tab i into view
--   tabs:InView(i)           whether tab i stands whole in the room (true with no room)
-- While they run past the room, a caret at the strip's end lists them all (UI.TabsMenu): a pick opens that tab and
-- scrolls it into view. tabs.more is that button.

-- An edge that tabs run past (a strip scrolled along): the strip's own face thickening over them, and at the very edge
-- a glint in your color, held to read on that face (drawn lighter on a dark strip, darker on a light one, just far
-- enough: Theme.Legible), so it shows there is more that way. UI.EdgeArt makes the two on a frame along its `side`;
-- UI.PaintEdge paints them for a face of r, g, b (again as the theme changes).
-- The face's and the glint's alpha at the edge, and how far it stands off the face. The glint reaches half way
-- across: to the frame's middle, whatever size the frame takes (nothing is measured, at build or after). `news`: the
-- glint's alpha when a tab out of sight that way has news, and it is gold then (C.alert), so you know to look.
local EDGE = { face = 0.95, glint = 0.5, news = 0.9, ratio = 3, OTHER = { LEFT = "RIGHT", RIGHT = "LEFT" } }

function UI.EdgeArt(frame, side)
	local fill = frame:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints()
	fill:SetColorTexture(1, 1, 1, 1)
	local glint = frame:CreateTexture(nil, "ARTWORK", nil, 1)
	glint:SetPoint("TOP" .. side)
	glint:SetPoint("BOTTOM" .. EDGE.OTHER[side], frame, "BOTTOM")
	glint:SetColorTexture(1, 1, 1, 1)
	return fill, glint
end

-- news: a tab out of sight that way has news (the glint gold and stronger).
function UI.PaintEdge(fill, glint, side, r, g, b, news)
	local ar, ag, ab
	if news then
		local gold = C.alert
		ar, ag, ab = gold[1], gold[2], gold[3]
	else
		ar, ag, ab = Theme.AccentSolid()
	end
	local ir, ig, ib = Theme.Legible(ar, ag, ab, r, g, b, EDGE.ratio)
	local a = news and EDGE.news or EDGE.glint
	if side == "LEFT" then
		Shy.Gradient(fill, "HORIZONTAL", r, g, b, EDGE.face, r, g, b, 0)
		Shy.Gradient(glint, "HORIZONTAL", ir, ig, ib, a, ir, ig, ib, 0)
	else
		Shy.Gradient(fill, "HORIZONTAL", r, g, b, 0, r, g, b, EDGE.face)
		Shy.Gradient(glint, "HORIZONTAL", ir, ig, ib, 0, ir, ig, ib, a)
	end
end

-- GLOW the height of the open tab's glow in a title strip; FADE how much of the room tabs that run past it fade
-- out over; WHEEL how far a notch of the wheel scrolls them; WASH how much of the accent the open tab's glow lays
-- under its words. MARK: a mark's size after a tab's words; SHUT: a locked tab's alpha.
-- MORE: the room the caret that lists every tab takes at the strip's end; CARET: its glyph's size.
local TAB = { GLOW = 28, FADE = 24, WHEEL = 40, WASH = 0.35, MARK = 12, SHUT = 0.55, MORE = 22, CARET = 14 }
-- A tab clicked: its page opens (what the page builds is timed with it).
TAB.Picked = Shy.Clocked("ui: a tab picked", function(self)
	if self.locked then return end
	Sound("IG_CHARACTER_INFO_TAB")
	self.shyTabs:Select(self.shyTab)
end)

-- A page filled in turns (a tab picked): its first step runs at once, in the click (the page's shell: what you see
-- first), the rest in order as each frame's turn has time (Shy.Turns), first rank. A step returns true to be run
-- again (one more block of a long list). Filling again (another tab, or the same one again) lets go of what was left
-- of the last fill. Given a page, a fill waits while the page is out of sight. In a fight every step runs at once.
--   local fill = UI.PageFill(page)
--   fill:Run(steps, arg)   steps: a list of functions, each step(arg)
--   fill:Finish()          every step left, now (whoever must read the page whole)
--   fill:Stop()            what is left let go (the window closed)
--   fill.done              true once every step has run
do
	local Fill = {}
	Fill.__index = Fill
	local rank = Shy.Turns.RANK.first
	local Step
	-- The rest asked of Shy.Turns, timed with its turn.
	local function Turn(fill)
		if fill.page then Shy.Turns.Seen(fill.page, Step, fill, rank) else Shy.Turns.Do(Step, fill, rank) end
	end
	-- Ask for the rest: in turns, once the page shows when it is out of sight. (Shown, it is handed to the turns
	-- rather than run there: the whole page would be built in the frame it shows.)
	local function Ask(fill)
		if fill.page and Shy.WhenSeen(fill.page, fill, Turn) then return end
		Turn(fill)
	end
	-- Steps while the turn has time; asked again for the rest.
	function Step(fill)
		local steps, run = fill.steps, fill.run
		while steps and steps[fill.at] do
			if not steps[fill.at](fill.arg) then fill.at = fill.at + 1 end
			-- (Another fill began inside a step: this one is over.)
			if fill.run ~= run then return end
			if steps[fill.at] and not Shy.Turns.Room() then return Ask(fill) end
		end
		fill.done = true
	end
	function Fill:Run(steps, arg)
		Shy.Turns.Drop(Step, self)
		self.run = self.run + 1
		self.steps, self.arg, self.at, self.done = steps, arg, 1, false
		local run = self.run
		local first = steps[1]
		if first then
			if not first(arg) then self.at = 2 end
			if self.run ~= run then return end
		end
		if steps[self.at] then Ask(self) else self.done = true end
	end
	function Fill:Finish()
		Shy.Turns.Drop(Step, self)
		local steps, run = self.steps, self.run
		while steps and steps[self.at] do
			if not steps[self.at](self.arg) then self.at = self.at + 1 end
			if self.run ~= run then return end
		end
		self.done = true
	end
	function Fill:Stop()
		Shy.Turns.Drop(Step, self)
		self.run = self.run + 1
		self.steps, self.arg = nil, nil
	end
	function UI.PageFill(page)
		return setmetatable({ page = page, run = 0, at = 1, done = true }, Fill)
	end
end

-- What a tab's words stand on: the window's strip as its look paints it, or the panel on a page.
local function PanelFace()
	local p = C.panel
	return p[1], p[2], p[3], 1
end

local function StripLight(tab, panel, tall)
	local glow = tab:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(glow, UI.GLOSS)
	glow:SetTexCoord(0, 1, 1, 0)   -- flipped: light from below
	glow:SetPoint("BOTTOMLEFT", 0, 2)
	glow:SetPoint("BOTTOMRIGHT", 0, 2)
	glow:SetHeight(math.min(TAB.GLOW, tall - 2))
	Theme.Tint(glow, C.hot)
	local mark = UI.LineMark(panel, panel.shyLine)
	mark:Span(tab)
	return glow, mark
end

UI.ROOM_TABS = 14   -- the words' size on a room's tabs (the /shy window's, the theme's)
function UI.Tabs(parent, labels, onSelect, width, size, strip, opts)
	opts = opts or {}
	local tall = opts.tall or 30
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(tall)
	f.shyTall = tall   -- (its own height: a look's title bar may hold it shorter, UI.HeadBand)
	f.tabs = {}
	f.scroll = 0
	UI.PadTabs(f)   -- (LB and RB open the tab before and after, in gamepad mode: UI\Footer.lua)
	local sides = opts.sides or (size and size < 17 and 20 or 28)
	local gap = opts.gap or 4   -- between one tab and the next
	local face = PanelFace
	if strip then
		face = strip.shyStripFace or function() return Color(strip.shyStripColor or C.panel) end
	end
	-- (`mid` may be a function: a piece's strip whose words move with the look, UI.HeadDrop. f:Restand after.)
	local function Mid()
		if type(opts.mid) == "function" then return opts.mid() end
		return opts.mid
	end
	local function Make(i, label)
		local t = CreateFrame("Button", nil, f)
		t.text = UI.TitleText(t, label, size or UI.TYPE.figure, C.text)
		-- Its words held to read on what they stand on (the contrast floor), the open one's on its glow too:
		-- made once, worked out again only as the theme or the look changes.
		t.inkRest = UI.KeyFloor(C.dim, UI.KeySeen(t, face, 0), Theme.LC_LABEL)
		t.inkHot = UI.KeyFloor(C.text, UI.KeySeen(t, face, 0), Theme.LC_LABEL)
		t.inkOpen = UI.KeyFloor(C.text, UI.KeySeen(t, face, strip and TAB.WASH or 0), Theme.LC_LABEL)
		if opts.mid then
			t.text:SetPoint("CENTER", t, "TOP", 0, -Mid())
		else
			t.text:SetPoint("CENTER", 0, 2)
		end
		t:SetSize(t.text:GetStringWidth() + sides, tall)
		if strip then
			t.glow, t.bar = StripLight(t, strip, tall)
			strip.shyLine.shyMarks:SetFrameLevel(f:GetFrameLevel() + 3)   -- the open tab's mark over the tabs
		else
			t.bar = UI.HeadLine(t)
			t.bar:SetPoint("BOTTOMLEFT")
			t.bar:SetPoint("BOTTOMRIGHT")
		end
		t.shyTabs, t.shyTab = f, i
		t:SetScript("OnClick", TAB.Picked)
		t:SetScript("OnEnter", function(self)
			if self.locked then
				UI.Tip(self, self.text:GetText(), self.locked, { side = "TOP" })
				return
			end
			if f.selected ~= i then Theme.Ink(self.text, self.inkHot) end
		end)
		t:SetScript("OnLeave", function(self)
			UI.TipHide(self)
			if f.selected ~= i and not self.locked then Theme.Ink(self.text, self.inkRest) end
		end)
		f.tabs[i] = t
		return t
	end
	-- Each shown tab after the one before it, less the scroll; with a room, cut to it and faded where cut. Running
	-- past it, the caret that lists them all takes its room at the end: `seen` is what is left for the tabs.
	local Shade, More
	local function Line()
		local total = 0
		for _, t in ipairs(f.tabs) do
			if t:IsShown() then total = total + t:GetWidth() + gap end
		end
		local room = f.room
		f.overflow = room ~= nil and total - gap > room + 0.5
		local seen = f.overflow and math.max(1, room - TAB.MORE) or room
		f.seen = seen
		f.scroll = f.overflow and math.max(0, math.min(f.scroll, total - gap - seen)) or 0
		local at = -f.scroll
		local newsLeft, newsRight = false, false
		for _, t in ipairs(f.tabs) do
			if t:IsShown() then
				t:ClearAllPoints()
				t:SetPoint("LEFT", at, 0)
				local w = t:GetWidth()
				-- (A tab with news out of sight: that edge's glint goes gold.)
				if f.overflow and t.badge and t.badge:IsShown() then
					if at < -0.5 then newsLeft = true elseif at + w > seen + 0.5 then newsRight = true end
				end
				at = at + w + gap
			end
		end
		if not room then
			f:SetWidth(math.max(1, total))
			Shade(false, false)
			More(false)
			return
		end
		f:SetWidth(math.max(1, math.min(total, room)))
		-- (In a page that scrolls, the wheel is the page's: the shaded edges take a click to slide them.)
		f:EnableMouseWheel(f.overflow and not UI.InScroll(f))
		Shade(f.scroll > 0.5, f.overflow and total - gap - f.scroll > seen + 0.5, newsLeft, newsRight)
		More(f.overflow, newsLeft or newsRight)
	end
	-- The edges the tabs run past: the strip's own face thickening over them, a click scrolling that way.
	function Shade(left, right, newsLeft, newsRight)
		if not (left or right or f.shades) then return end
		if not f.shades then
			f.shades = {}
			for i, side in ipairs({ "LEFT", "RIGHT" }) do
				local s = CreateFrame("Button", nil, f)
				s:SetPoint("TOP" .. side)
				s:SetPoint("BOTTOM" .. side)
				s:SetWidth(TAB.FADE)
				s:SetFrameLevel(f:GetFrameLevel() + 6)
				s.fill, s.glint = UI.EdgeArt(s, side)
				s.way = i == 1 and -1 or 1
				s:SetScript("OnClick", function(self) f:ScrollBy(self.way * TAB.WHEEL * 2) end)
				s:Hide()
				f.shades[i] = s
			end
			Shy:On("SHY_THEME", function() if f.room and not Shy.WhenSeen(f, f, Line) then Line() end end)
		end
		local r, g, b = face()
		-- (The right one stands short of the caret while that shows.)
		local off = f.overflow and -TAB.MORE or 0
		local edge = f.shades[2]
		if edge.off ~= off then
			edge.off = off
			edge:ClearAllPoints()
			edge:SetPoint("TOPRIGHT", off, 0)
			edge:SetPoint("BOTTOMRIGHT", off, 0)
		end
		for i, on in ipairs({ left == true, right == true }) do
			local s = f.shades[i]
			s:SetShown(on)
			s.news = on and (i == 1 and newsLeft or i == 2 and newsRight) == true
			if on then UI.PaintEdge(s.fill, s.glint, i == 1 and "LEFT" or "RIGHT", r, g, b, s.news) end
		end
	end
	-- The caret at the strip's end while the tabs run past it: every tab in a list (UI.TabsMenu), on the strip's own
	-- face so nothing shows through it.
	-- news: a tab out of sight has news, and the caret is gold.
	function More(on, news)
		local b = f.more
		if not (on or b) then return end
		if not b then
			b = CreateFrame("Button", nil, f)
			b:SetPoint("TOPRIGHT")
			b:SetPoint("BOTTOMRIGHT")
			b:SetWidth(TAB.MORE)
			b:SetFrameLevel(f:GetFrameLevel() + 7)
			b.back = b:CreateTexture(nil, "BACKGROUND")
			b.back:SetAllPoints()
			b.glyph = b:CreateTexture(nil, "ARTWORK")
			UI.Mipped(b.glyph, Shy.MEDIA .. "FieldCaret")
			UI.GlyphFit(b.glyph, TAB.CARET)
			if opts.mid then
				b.glyph:SetPoint("CENTER", b, "TOP", 0, -Mid())
			else
				b.glyph:SetPoint("CENTER", 0, 2)
			end
			Theme.Tint(b.glyph, C.dim)
			b:SetScript("OnEnter", function(self)
				Theme.Tint(self.glyph, C.text)
				local hidden = 0
				for i, t in ipairs(f.tabs) do
					if t:IsShown() and not f:InView(i) then hidden = hidden + 1 end
				end
				UI.Tip(self, "All tabs", hidden == 1 and "1 is out of sight." or hidden .. " are out of sight.", { side = "TOP" })
			end)
			b:SetScript("OnLeave", function(self)
				Theme.Tint(self.glyph, self.news and C.alert or C.dim)
				UI.TipHide(self)
			end)
			b:SetScript("OnClick", function(self)
				UI.TipHide(self)
				f:ListAll(self)
			end)
			b:Hide()
			f.more = b
		end
		if on then
			local r, g, bl = face()
			b.back:SetColorTexture(r, g, bl, 1)
			news = news == true
			if b.news ~= news then
				b.news = news
				Theme.Tint(b.glyph, news and C.alert or C.dim)
			end
		end
		b:SetShown(on == true)
	end
	function f:ScrollBy(dx)
		self.scroll = self.scroll + dx
		Line()
	end
	-- Their words at another size (a look's title bar holds smaller ones), each tab as wide as its words; nil: their own.
	f.shyText = size or 17
	function f:SetTextSize(px)
		px = px or self.shyText
		if self.shyTextNow == px then return end
		self.shyTextNow = px
		for _, t in ipairs(self.tabs) do
			local font, _, flags = t.text:GetFont()
			if font then t.text:SetFont(font, px, flags) end
			t:SetWidth(t.text:GetStringWidth() + sides)
		end
		Line()
	end
	-- Each tab as wide as its words again: the UI's font changed under them.
	function f:Measure()
		for _, t in ipairs(self.tabs) do t:SetWidth(t.text:GetStringWidth() + sides) end
		Line()
	end
	-- The wheel slides tabs that run past the strip; with none hidden that way it scrolls the page they stand in.
	f:SetScript("OnMouseWheel", function(self, delta)
		local was = self.scroll
		self:ScrollBy(-delta * TAB.WHEEL)
		if self.scroll == was then UI.PassWheel(self, delta) end
	end)
	for i, label in ipairs(labels) do Make(i, label) end
	if not strip then
		local rule = f:CreateTexture(nil, "BACKGROUND")
		Theme.Paint(rule, C.border, UI.RULE.faint)
		rule:SetSize(width or 580, 1)
		rule:SetPoint("BOTTOMLEFT")
		f.rule = rule   -- (its owner may run it to another width)
	end
	Line()

	-- A strip's marks stand on the panel's line, not on the tabs: they show for the open tab alone, and only while the
	-- tabs are shown (tabs put away leave no lines behind).
	local function TabMarks()
		local shown = f:IsShown()
		for j, t in ipairs(f.tabs) do
			if strip then t.bar:SetShown(shown and t:IsShown() and j == f.selected) end
		end
	end
	f:HookScript("OnShow", TabMarks)
	f:HookScript("OnHide", TabMarks)
	TabMarks()
	function f:Select(i)
		self.selected = i
		for j, t in ipairs(self.tabs) do
			t.bar:SetShown(j == i and (not strip or self:IsShown()))
			if t.glow then t.glow:SetShown(j == i) end
			Theme.Ink(t.text, j == i and t.inkOpen or t.inkRest)
		end
		if self.room then self:Reveal(i) end
		onSelect(i)
	end
	function f:Reveal(i)
		local t = self.tabs[i]
		if not (t and t:IsShown() and self.overflow) then return end
		local x = 0
		for j = 1, i - 1 do
			if self.tabs[j]:IsShown() then x = x + self.tabs[j]:GetWidth() + gap end
		end
		-- Clear of the fade on either side, unless it is the first or last.
		local w, seen = t:GetWidth(), self.seen or self.room
		if x - self.scroll < (x > 0 and TAB.FADE or 0) then
			self.scroll = x - (x > 0 and TAB.FADE or 0)
		elseif x + w - self.scroll > seen - TAB.FADE then
			self.scroll = x + w - seen + TAB.FADE
		end
		Line()
	end
	function f:InView(i)
		local t = self.tabs[i]
		if not (t and t:IsShown()) then return false end
		if not (self.room and self.overflow) then return true end
		local x = 0
		for j = 1, i - 1 do
			if self.tabs[j]:IsShown() then x = x + self.tabs[j]:GetWidth() + gap end
		end
		return x >= self.scroll - 0.5 and x + t:GetWidth() <= self.scroll + self.seen + 0.5
	end
	-- Every shown tab in a list hung from `owner` (the caret): a pick opens it, as its own click does, and scrolls it
	-- into view (Select).
	function f:ListAll(owner)
		owner = owner or self.more
		if not owner then return end
		UI.DropMenu(owner, function(root)
			local list = {}
			for i, t in ipairs(self.tabs) do
				if t:IsShown() then
					local badge = t.badge and t.badge:IsShown() and tonumber(t.badge.text:GetText())
					list[#list + 1] = { text = t.text:GetText(), open = self.selected == i, seen = self:InView(i),
						news = badge, locked = t.locked, click = function() TAB.Picked(t) end }
				end
			end
			UI.TabsMenu(root, list)
		end, { align = "RIGHT", row = owner })
	end
	function f:SetRoom(room)
		if self.room == room then return end
		self.room = room
		self:SetClipsChildren(room ~= nil)
		Line()
		if self.selected then self:Reveal(self.selected) end
	end
	-- Tab i's words in a color of their own (a whisper's): `open` while it is the open one or under the mouse, `rest`
	-- otherwise. nil: the strip's inks again.
	function f:SetInk(i, open, rest)
		local t = self.tabs[i]
		if not t then return end
		if not t.made then t.made = { t.inkRest, t.inkHot, t.inkOpen } end
		if open then
			t.inkRest, t.inkHot, t.inkOpen = rest or open, open, open
		else
			t.inkRest, t.inkHot, t.inkOpen = t.made[1], t.made[2], t.made[3]
		end
		Theme.Ink(t.text, self.selected == i and t.inkOpen or t.inkRest)
	end
	function f:SetTint(i, color)
		local t = self.tabs[i]
		if not (t and t.glow) then return end
		t.bar.shyColor = color or Theme.light
		Theme.Tint(t.bar, t.bar.shyColor, 1)
		Theme.Tint(t.glow, color or C.hot)
	end
	-- Other tabs in place of these (a window's conversations come and go): a tab is made for each label
	-- beyond those made before, the rest are hidden. Nothing is selected again: Select once they are set.
	-- Returns the tabs, so the caller can give a new one scripts of its own.
	function f:SetLabels(list)
		for i, label in ipairs(list) do
			local t = self.tabs[i] or Make(i, label)
			t.text:SetText(label)
			t.badgeWidth = nil
			t:SetWidth(t.text:GetStringWidth() + sides + (t.badge and t.badge:IsShown() and 24 or 0))
			t:Show()
		end
		for i = #list + 1, #self.tabs do
			self.tabs[i]:Hide()
			if self.tabs[i].badge then self.tabs[i].badge:Hide() end
		end
		if self.selected and self.selected > #list then self.selected = nil end
		Line()
		TabMarks()
		return self.tabs
	end
	-- Each tab as wide as its words: measured again in another font, the ones after it moved along.
	UI.KeyWords(f, function(self)
		for _, t in ipairs(self.tabs) do
			t.badgeWidth = nil
			t:SetWidth(t.text:GetStringWidth() + sides + (t.badge and t.badge:IsShown() and 24 or 0))
		end
		Line()
	end)
	-- A count on a tab (unread replies): gold, after the words. The tab grows to hold it and the
	-- tabs after it move along; nothing is shown for zero.
	-- A quiet count after a tab's words (how many it holds), dim; the tab grows for it. nil: none.
	-- A tab's room for what follows its words (a quiet count, a badge): the tab grows by it and the words step left by
	-- half of it, so words and all sit in the tab's middle. One place for both, so neither undoes the other's room.
	local function Fit(t)
		if t.badge then
			-- The badge after the count when there is one, else after the words.
			t.badge:ClearAllPoints()
			t.badge:SetPoint("LEFT", (t.count and t.count:IsShown()) and t.count or (t.mark and t.mark:IsShown() and t.mark)
				or t.text, "RIGHT", 6, 0)
		end
		-- (Words, then the mark, then the count, then the badge.)
		local after = t.text
		local room = 0
		if t.mark and t.mark:IsShown() then
			room = room + TAB.MARK + 4
			after = t.mark
		end
		if t.count then
			t.count:ClearAllPoints()
			t.count:SetPoint("LEFT", after, "RIGHT", 4, 0)
		end
		if t.count and t.count:IsShown() then room = room + t.count:GetStringWidth() + 4 end
		if t.badge and t.badge:IsShown() then room = room + 24 end
		local want = t.text:GetStringWidth() + sides + room
		if t.fitted == want and t.fittedRoom == room then return end
		t.fitted, t.fittedRoom = want, room
		t.text:ClearAllPoints()
		if opts.mid then
			t.text:SetPoint("CENTER", t, "TOP", -room / 2, -Mid())
		else
			t.text:SetPoint("CENTER", -room / 2, 2)
		end
		t:SetWidth(want)
		Line()
	end
	-- The words stood again where `mid` says now (the look changed).
	function f:Restand()
		for _, t in ipairs(self.tabs) do
			t.fitted = nil
			Fit(t)
		end
	end
	function f:SetMark(i, glyph, color)
		local t = self.tabs[i]
		if not t then return end
		if not t.mark then
			t.mark = t:CreateTexture(nil, "OVERLAY")
			t.mark:SetPoint("LEFT", t.text, "RIGHT", 4, 0)
		end
		if glyph then
			UI.Mipped(t.mark, glyph)
			UI.GlyphFit(t.mark, TAB.MARK)
			Theme.Tint(t.mark, color or C.text)
		end
		if t.mark:IsShown() ~= (glyph ~= nil) or glyph then
			t.mark:SetShown(glyph ~= nil)
			Fit(t)
		end
	end
	function f:SetLocked(i, why)
		local t = self.tabs[i]
		if not t then return end
		t.locked = why
		t:SetAlpha(why and TAB.SHUT or 1)
		if why then Theme.Ink(t.text, t.inkRest) end
	end
	function f:SetCount(i, n)
		local t = self.tabs[i]
		if not t then return end
		if not t.count then
			t.count = UI.Words(t, UI.NameFont(UI.TYPE.small), C.dim)
			t.count:SetPoint("LEFT", t.text, "RIGHT", 4, 0)
		end
		local text = n and tostring(n) or ""
		if t.count:GetText() == text and t.count:IsShown() == (n ~= nil) then return end
		t.count:SetText(text)
		t.count:SetShown(n ~= nil)
		Fit(t)
	end
	function f:SetBadge(i, n)
		local t = self.tabs[i]
		if not t then return end
		if not t.badge then
			local badge = CreateFrame("Frame", nil, t)
			badge:SetSize(18, 18)
			badge.bg = badge:CreateTexture(nil, "BACKGROUND")
			badge.bg:SetAllPoints()
			Theme.Paint(badge.bg, C.alert)
			badge.text = UI.Text(badge, "", UI.TYPE.note, true, C.onAlert)
			badge.text:SetShadowColor(0, 0, 0, 0)   -- no shadow under dark text on gold
			Theme.Centre(badge.text, badge)
			t.badge = badge
		end
		local shown = (n or 0) > 0
		t.badge:SetShown(shown)
		t.badge.text:SetText(shown and n or "")
		Fit(t)
	end
	return f
end

-- Every tab of a strip as menu rows, for a strip whose tabs run past its room (UI.Tabs' caret, the chat's gear). One
-- list for the family, so it reads the same wherever tabs pile up.
--   UI.TabsMenu(root, list, opts) -> how many rows it wrote (root: a UI.ContextMenu or UI.DropMenu writer)
--   list: the tabs in the strip's order, each
--     { text, click = function() end, open = true (the one showing), seen = false (out of sight on the strip),
--       news = true or a count (new lines or replies: in gold), color = { r, g, b } (its words), icon,
--       sub = "a second line" (where they stand: a whisper's person in your group run),
--       secure = { ... } and after (a secure row, UI.Menu's), locked = "why" (shut: greyed, its hover says why) }
--   opts.title   the section's name ("Tabs")
--   opts.many    up to this many stand in the list as they are (10). Past it the ones out of sight come first, those
--                with news before the rest, and every tab is a row further down, in its own list in the strip's order.
local LIST = { MANY = 10, ROWS = 16 }

local function TabRow(parent, tab)
	local row = parent:CreateButton(tab.text or "", tab.click)
	local item = row.item
	if tab.secure then row:SetSecure(tab.secure, tab.after) end
	if tab.color then row:SetColor(tab.color) end
	if tab.icon then row:SetIcon(tab.icon) end
	if tab.sub then row:SetSub(tab.sub) end
	if tab.locked then
		row:SetEnabled(false)
		row:SetTooltip(tab.locked)
	end
	local news = tab.news
	if news and news ~= 0 and not tab.open then
		item.detail = type(news) == "number" and news > 1 and news .. " new" or "new"
		item.detailColor = C.alert
	elseif tab.open then
		item.detail = "open"
	elseif tab.seen == false then
		item.detail = "hidden"
	end
	return row
end

local function Hidden(list, out)
	-- (News first, then the rest, each in the strip's order.)
	for pass = 1, 2 do
		for _, tab in ipairs(list) do
			local news = tab.news and tab.news ~= 0 and not tab.open
			if tab.seen == false and (pass == 1) == (news == true) then out[#out + 1] = tab end
		end
	end
	return out
end

function UI.TabsMenu(root, list, opts)
	opts = opts or {}
	local n = list and #list or 0
	if n == 0 then return 0 end
	local title, many = opts.title or "Tabs", opts.many or LIST.MANY
	if n <= many then
		root:CreateSection(title)
		for _, tab in ipairs(list) do TabRow(root, tab) end
		return n
	end
	-- Many: what you came for first (the ones you can't see), then everything.
	local hidden = Hidden(list, {})
	local wrote, fresh = 0, 0
	for _, tab in ipairs(list) do
		if tab.news and tab.news ~= 0 and not tab.open then fresh = fresh + 1 end
	end
	if #hidden > 0 then
		root:CreateSection("Out of sight")
		for i = 1, math.min(#hidden, many) do
			TabRow(root, hidden[i])
			wrote = wrote + 1
		end
	end
	local all = root:CreateButton("All " .. title:lower())
	all:SetValue(tostring(n))
	if fresh > 0 then
		all.item.detail = fresh .. " new"
		all.item.detailColor = C.alert
	end
	all:SetScrollMode(LIST.ROWS * 20)
	for _, tab in ipairs(list) do TabRow(all, tab) end
	return wrote + 1
end

-- Rail: a window's rooms down its left side, one open at a time: a column flush with the window's edge (the
-- caller draws the rule down its right), the rows edge to edge. A row is its glyph, its name and a few words
-- under that (what it holds now), with a check at its right end once it is done. Rows may stand in groups, each
-- under a quiet caption. The open one is lifted: a bar of your color down the column's edge with the color
-- washing in from there, its glyph lit and glowing. Under the mouse a row lifts a little. A click opens a row.
--   local rail = UI.Rail(parent, onSelect, opts)   -- opts.width (220), opts.height;
--                                                  -- opts.again: a click on the open row tells onSelect again
--   rail:SetItems({ { key = "theme", label = "Theme", sub = "Forged", glyph = "star" }, { caption = "Your screen" }, ... })
--                              -- top down, made as needed; an item with a caption alone heads a group. An item's
--                              -- step (a number) stands in its glyph's place as the family's numbered pin
--                              -- (UI.NumberMark), lit in your color while the row is open: a walk's pages in order
--   rail:SetSubs({ theme = "Forged", ... })   -- the words under each again, by key (a pick changed)
--   rail:Select(key, quiet)    -- open it, and onSelect(key) unless quiet
--   rail:SetDone(key, done)    -- checked off, or not
--   rail:SetFlag(key, n, color)   -- a number on the family's pin at the row's right end (UI.NumberMark), lit in
--                              -- color (C.bad unless told): something there wants a look. nil or 0 takes it away
--   rail:SetKids(key, { { key = "moving", label = "How you move" }, ... })   -- what a row holds, a line each: they
--                              -- hang under it on a fine branch while it is open (unfolding as it opens, folding
--                              -- as another does; a click on the open row folds or unfolds them, a caret at its
--                              -- right turning with them); a click on one tells opts.onKid(key, kid). A third
--                              -- argument, held: not laid out yet, as a SetItems follows that lays it out
--   rail:SetSlim(on, width)    -- a narrow window's rail: each row its glyph and its name, shorter, that wide
--   rail:Fit(height)           -- the room it has. Taller than that, it scrolls (the wheel), the open row kept in sight
--   rail:SetKid(kid)           -- the one in view: marked on the branch, its words lit
--   rail.selected              -- the open row's key;   rail.tall: how far down its rows reach
--   UI.GlyphArt(texture, name) -- a glyph by name on a texture, sized as it was drawn for: a hover glyph
--                              -- (Shy.Hover.GLYPHS), a menu glyph (UI.MENU_GLYPHS), else a file's path (sized by
--                              -- the caller). Returns the size it gave, or nil for a file
-- A row, a caption, the glyph's middle and where the words begin from a row's left; a glyph's size by its sheet.
-- KID: a held line's height; TICK: its branch's length; FOLD: seconds to unfold or fold; CARET: the caret's size.
-- SLIM: a slim rail's row and held line; WHEEL: how far a notch scrolls a rail taller than its room.
local RAIL = { ROW = 40, CAPTION = 26, MID = 24, WORDS = 46, HOVER = 14, MENU = 16, KID = 26, TICK = 12, FOLD = 0.22, PIN = 22,
	CARET = 10, SLIM = { ROW = 30, KID = 22 }, WHEEL = 30, lists = setmetatable({}, { __mode = "k" }) }

function UI.GlyphArt(texture, name)
	local Hover = Shy.Hover
	if not RAIL.hovers and Hover then
		RAIL.hovers = { check = true }
		for _, glyph in ipairs(Hover.GLYPHS) do RAIL.hovers[glyph] = true end
	end
	if RAIL.hovers and RAIL.hovers[name] then
		Hover.Glyph(texture, name, RAIL.HOVER)
		texture:SetSize(RAIL.HOVER, RAIL.HOVER)
		return RAIL.HOVER
	elseif MENU_CELL[name] then
		local layer = UI.MenuGlyph(name)[1]
		UI.Mipped(texture, layer[1])
		texture:SetTexCoord(layer.coords[1], layer.coords[2], layer.coords[3], layer.coords[4])
		texture:SetSize(RAIL.MENU, RAIL.MENU)
		return RAIL.MENU
	end
	UI.Mipped(texture, name)
	texture:SetTexCoord(0, 1, 0, 1)
end

-- (For the parts after this one.)
P.RAIL = RAIL
