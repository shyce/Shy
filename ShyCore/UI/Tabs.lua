-- Shy.UI's tabs: UI.Tabs, UI.TabsMenu (a menu of all tabs) and UI.EdgeArt (the shade where tabs are cut off). Also here:
-- UI.PageFill (builds a page over several frames), UI.GlyphArt, and the sizes for UI.Rail.

local _, ns = ...
local P = ns.ui
local UI, Theme, C = Shy.UI, Shy.Theme, Shy.UI.colors
local Color, MENU_CELL, Sound = P.Color, P.MENU_CELL, P.Sound

-- UI.Tabs(parent, labels, onSelect, width, size, strip, opts) -> tabs. onSelect(i) runs on every tabs:Select(i) and click.
--   width   the length of the line under the tabs (580). Not used with `strip`.
--   size    the text's size (UI.TYPE.figure)
--   strip   for tabs in a window's title bar: its UI.Panel. The open tab is then marked on the panel's accent line. Anchor
--           the tabs to the bottom of the title bar.
--   opts    tall: the tabs' height (30). gap: the space between them (4). sides: a tab's width without its text.
--           mid: from a tab's top to the middle of its text, or a function returning that
-- No tab is open until you call Select.
--   tabs:Select(i)              opens a tab, even if it's open already. tabs.selected is the open one.
--   tabs:SetLabels(labels) -> tabs   changes the tabs and returns the buttons, hidden ones included. The open tab stays the
--                               same number, or none if that's gone. Counts, marks, inks and locks stay too: set them again.
--   tabs:SetTint(i, color)      the color of a tab's line and glow when open. nil: the theme's. Only with `strip`.
--   tabs:SetBare(i, bare)       hides the open tab's line and glow, for a tab with other art. Only with `strip`.
--   tabs:SetInk(i, open, rest) the text's colors, `open` when open or hovered. `open` nil: the normal ones.
--   tabs:SetCount(i, n)         a dim number after the text, nil for none
--   tabs:SetBadge(i, n)         a gold number for something new, nil or 0 for none
--   tabs:SetMark(i, glyph, color)   a small glyph after the text, nil for none
--   tabs:SetLocked(i, why)      dims the tab and ignores clicks. why: the tooltip's text. nil unlocks it.
--   tabs:SetRoom(width)         the most width they get, nil for no limit. If they need more, tabs.overflow is true and they
--                               scroll, with shades to click at the cut off ends, and a button (tabs.more) at the right that
--                               lists all of them. The mouse wheel scrolls them only outside scrolling pages.
--   tabs:ScrollBy(dx)   tabs:Reveal(i)   tabs:ListAll(owner)   scrolls, scrolls to a tab, opens the list at `owner`
--   tabs:InView(i)              whether a tab is completely visible
--   tabs:SetTextSize(px)        another text size, nil for the first one
--   tabs:SetMid(mid)            from a tab's top to the middle of its text, instead of opts.mid. nil: opts.mid again
--   tabs:SetTall(tall, seam)    another height, for a look's title bar (UI.HeadBand). seam: from a tab's top to the line in the
--                               bar's art that the open tab is marked on, nil for the panel's accent line
--   tabs:Measure()              fits the tabs to their text again, after a font change
--   tabs:Restand()              places the texts again, when the value `mid` returns has changed

-- The shade at an end where tabs are cut off. UI.EdgeArt(frame, side) makes the two textures on a frame at that end ("LEFT"
-- or "RIGHT"): a fill in the strip's color, and a glint in the accent color on the outer half.
-- face, glint, news: alphas at the outer end. ratio: the glint's least contrast to the strip (Theme.Legible).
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

-- Colors them for a strip of color r, g, b. Call it again on a theme change. news: true makes the glint gold and stronger,
-- because a hidden tab has something new.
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

-- GLOW: the most height of the open tab's glow. FADE: the width of a shade. WHEEL: how far one step of the wheel scrolls.
-- WASH: how much accent color to assume behind the open tab's text. MARK: a mark's size. SHUT: a locked tab's alpha.
-- MORE: the width of the button that lists all tabs. CARET: its glyph's size.
local TAB = { GLOW = 28, FADE = 24, WHEEL = 40, WASH = 0.35, MARK = 12, SHUT = 0.55, MORE = 22, CARET = 14 }
-- A tab's OnClick. The time includes building the page.
TAB.Picked = Shy.Clocked("ui: a tab picked", function(self)
	if self.locked then return end
	Sound("IG_CHARACTER_INFO_TAB")
	self.shyTabs:Select(self.shyTab)
end)

-- UI.PageFill(page) -> fill. Builds a page in steps over several frames, so opening it doesn't freeze the game. Shy.Turns
-- decides how much runs per frame, and in combat runs it all at once. Hidden pages wait until they're shown. `page` can be
-- nil: then it never waits.
--   fill:Run(steps, arg)   calls each step(arg) in order, the first one right away. A step that returns true is called
--                          again, for long lists. Another Run cancels the last one.
--   fill:Finish()          runs all remaining steps now
--   fill:Stop()            drops them
--   fill.done              true when all steps have run
do
	local Fill = {}
	Fill.__index = Fill
	local rank = Shy.Turns.RANK.first
	local Step
	local function Turn(fill)
		if fill.page then Shy.Turns.Seen(fill.page, Step, fill, rank) else Shy.Turns.Do(Step, fill, rank) end
	end
	-- A hidden page waits for Turn, not Step. Step would build all of it in the frame it's shown.
	local function Ask(fill)
		if fill.page and Shy.WhenSeen(fill.page, fill, Turn) then return end
		Turn(fill)
	end
	function Step(fill)
		local steps, run = fill.steps, fill.run
		while steps and steps[fill.at] do
			if not steps[fill.at](fill.arg) then fill.at = fill.at + 1 end
			-- The step itself called Run or Stop.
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

-- The background color behind tabs on a page. With `strip` it's the title bar's.
local function PanelFace()
	local p = C.panel
	return p[1], p[2], p[3], 1
end

local function StripLight(tab, panel)
	local glow = tab:CreateTexture(nil, "BACKGROUND")
	UI.Mipped(glow, UI.GLOSS)
	glow:SetTexCoord(0, 1, 1, 0)   -- flipped, so it's brightest at the bottom
	Theme.Tint(glow, C.hot)
	local mark = UI.LineMark(panel, panel.shyLine)
	mark:Span(tab)
	glow:SetPoint("BOTTOMLEFT", mark, "TOPLEFT")
	glow:SetPoint("BOTTOMRIGHT", mark, "TOPRIGHT")
	return glow, mark
end

-- Places the open tab's line, and sizes the glow above it to fit the tab. tall: the tab's height. seam: from the tab's top to
-- a line in a look's art, nil for the header's line, which is about 2 units above the tab's bottom.
local function SeatLight(tab, tall, seam)
	tab.glow:SetHeight(math.max(1, math.min(TAB.GLOW, seam or tall - 2)))
	tab.bar:Seat(seam and tab or nil, seam)
end

UI.ROOM_TABS = 14   -- the text size of tabs on a settings page
function UI.Tabs(parent, labels, onSelect, width, size, strip, opts)
	opts = opts or {}
	local tall = opts.tall or 30
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(tall)
	f.shyTall, f.shyNow = tall, tall   -- their normal height, and the one from SetTall
	f.tabs = {}
	f.scroll = 0
	UI.PadTabs(f)   -- LB and RB on a gamepad
	local sides = opts.sides or (size and size < 17 and 20 or 28)
	local gap = opts.gap or 4
	local face = PanelFace
	if strip then
		face = strip.shyStripFace or function() return Color(strip.shyStripColor or C.panel) end
	end
	-- From a tab's top to the middle of its text: from SetMid, or opts.mid. nil: 2 above the tab's middle.
	local function Mid()
		if f.shyMid then return f.shyMid end
		if type(opts.mid) == "function" then return opts.mid() end
		return opts.mid
	end
	local function PlaceMore(glyph, b)
		local mid = Mid()
		glyph:ClearAllPoints()
		if mid then glyph:SetPoint("CENTER", b, "TOP", 0, -mid) else glyph:SetPoint("CENTER", 0, 2) end
	end
	-- Sizes a tab for its text and what follows it: the mark, the count and the badge, in that order. The text moves left by
	-- half their width, so that all of it is centered. Call Line after it.
	local function Size(t)
		local after, room = t.text, 0
		if t.mark and t.mark:IsShown() then
			room = room + TAB.MARK + 4
			after = t.mark
		end
		if t.count then
			t.count:ClearAllPoints()
			t.count:SetPoint("LEFT", after, "RIGHT", 4, 0)
			if t.count:IsShown() then
				room = room + t.count:GetStringWidth() + 4
				after = t.count
			end
		end
		if t.badge then
			t.badge:ClearAllPoints()
			t.badge:SetPoint("LEFT", after, "RIGHT", 6, 0)
			if t.badge:IsShown() then room = room + 24 end
		end
		t.text:ClearAllPoints()
		local mid = Mid()
		if mid then
			t.text:SetPoint("CENTER", t, "TOP", -room / 2, -mid)
		else
			t.text:SetPoint("CENTER", -room / 2, 2)
		end
		t:SetWidth(t.text:GetStringWidth() + sides + room)
	end
	local function Make(i, label)
		local t = CreateFrame("Button", nil, f)
		t.text = UI.TitleText(t, label, f.shyTextNow or size or UI.TYPE.figure, C.text)
		-- Text colors with enough contrast to the background. They're functions that follow the theme.
		t.inkRest = UI.KeyFloor(C.dim, UI.KeySeen(t, face, 0), Theme.LC_LABEL)
		t.inkHot = UI.KeyFloor(C.text, UI.KeySeen(t, face, 0), Theme.LC_LABEL)
		t.inkOpen = UI.KeyFloor(C.text, UI.KeySeen(t, face, strip and TAB.WASH or 0), Theme.LC_LABEL)
		t:SetHeight(f.shyNow)
		Size(t)
		if strip then
			t.glow, t.bar = StripLight(t, strip)
			SeatLight(t, f.shyNow, f.shySeam)
			strip.shyLine.shyMarks:SetFrameLevel(f:GetFrameLevel() + 3)   -- draw the open tab's mark over the tabs
		else
			t.bar = UI.HeadLine(t, nil, true)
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
	-- Places the tabs in a row and shows the shades and the list button if they don't fit. f.seen: the width left for tabs
	-- next to that button.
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
		-- In a scrolling page the wheel scrolls the page.
		f:EnableMouseWheel(f.overflow and not UI.InScroll(f))
		Shade(f.scroll > 0.5, f.overflow and total - gap - f.scroll > seen + 0.5, newsLeft, newsRight)
		More(f.overflow, newsLeft or newsRight)
	end
	-- Shows the shades. They're buttons that scroll their way.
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
		-- The right shade ends at the list button.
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
	-- Shows the button that lists all tabs. It has a solid background because tabs can be behind it. news: true makes it gold.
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
			PlaceMore(b.glyph, b)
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
	f.shyText = size or 17
	function f:SetTextSize(px)
		px = px or self.shyText
		if self.shyTextNow == px then return end
		self.shyTextNow = px
		for _, t in ipairs(self.tabs) do
			local font, _, flags = t.text:GetFont()
			if font then t.text:SetFont(font, px, flags) end
			Size(t)
		end
		Line()
	end
	function f:Measure()
		for _, t in ipairs(self.tabs) do Size(t) end
		Line()
	end
	function f:SetMid(mid)
		if self.shyMid == mid then return end
		self.shyMid = mid
		if self.more then PlaceMore(self.more.glyph, self.more) end
		self:Measure()
	end
	function f:SetTall(to, seam)
		if self.shyNow == to and self.shySeam == seam then return end
		self.shyNow, self.shySeam = to, seam
		self:SetHeight(to)
		for _, t in ipairs(self.tabs) do
			t:SetHeight(to)
			if strip then SeatLight(t, to, seam) end
		end
	end
	-- If there's nothing more to scroll, the page around the tabs gets the wheel.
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
		f.rule = rule   -- the owner can change its width
	end
	Line()

	-- With `strip` the open tab's line belongs to the panel, so it has to be hidden with the tabs.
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
		-- Keep it clear of the shades. The first and last tab don't have one next to them.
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
		t.tint = color
		t.bar:Recolor(color)
		Theme.Tint(t.glow, color or C.hot, t.bare and 0 or nil)
	end
	function f:SetBare(i, bare)
		local t = self.tabs[i]
		if not (t and t.glow) then return end
		t.bare = bare or nil
		t.bar:SetAway(bare)
		Theme.Tint(t.glow, t.tint or C.hot, bare and 0 or nil)
	end
	function f:SetLabels(list)
		for i, label in ipairs(list) do
			local t = self.tabs[i] or Make(i, label)
			t.text:SetText(label)
			Size(t)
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
	UI.KeyWords(f, f.Measure)
	f.Restand = f.Measure
	local function Fit(t)
		local was = t:GetWidth()
		Size(t)
		if t:GetWidth() ~= was then Line() end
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
			badge.text:SetShadowColor(0, 0, 0, 0)   -- the text is dark on gold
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

-- UI.TabsMenu(root, list, opts) -> the number of rows added. Lists tabs in a menu, for UI.Tabs and the chat window. root: the
-- menu, inside UI.ContextMenu or UI.DropMenu.
--   list: the tabs in order, each { text, click = function() end, and optionally:
--     open = true          the open tab
--     seen = false         it isn't visible in the strip
--     news = true or a number of new messages
--     color, icon, sub     as in UI.Menu
--     secure, after        for a secure row (entry:SetSecure)
--     locked = "why"       disabled, with this tooltip }
--   opts.title   the heading ("Tabs")
--   opts.many    with more tabs than this (10), only the hidden ones are listed, those with news first, and a submenu has all
-- ROWS: how many rows that submenu shows before it scrolls.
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

-- Adds the hidden tabs to `out`, those with news first.
local function Hidden(list, out)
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

-- Sizes for UI.Rail (Rail.lua) and UI.GlyphArt.
--   ROW, CAPTION, KID   the heights of a row, a heading and a sub-row. SLIM: for a slim rail.
--   MID, WORDS          from a row's left to the middle of its glyph and to its text
--   HOVER, MENU         the sizes of Shy.Hover's glyphs and of menu glyphs
--   PIN, CARET          the sizes of a numbered pin and of the caret
--   TICK                the length of the short line next to a sub-row
--   FOLD                seconds to fold or unfold
--   WHEEL               how far one step of the mouse wheel scrolls
--   lists               all rails
local RAIL = { ROW = 40, CAPTION = 26, MID = 24, WORDS = 46, HOVER = 14, MENU = 16, KID = 26, TICK = 12, FOLD = 0.22, PIN = 22,
	CARET = 10, SLIM = { ROW = 30, KID = 22 }, WHEEL = 30, lists = setmetatable({}, { __mode = "k" }) }

-- UI.GlyphArt(texture, name) -> size. Shows a glyph on a texture and sizes it. name: one of Shy.Hover.GLYPHS, one of
-- UI.MENU_GLYPHS, or a file. A file isn't sized, and the result is nil.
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

P.RAIL = RAIL
