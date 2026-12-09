-- The pieces every page of the window is drawn with, so another addon's rooms look and cost the same as these.
-- Each sets a region only when what it shows changed (ns.Text and the rest).
--
--   Page.Lead(parent) -> lead          the page's first line: big words in the display face, quieter ones after
--                                      them on the same baseline. lead:Set(big, quiet); lead.tall
--   Page.Facts(parent) -> facts        one line of numbers and their words, a dot between.
--                                      facts:Set(value, words, value, words, ...) (values in text color)
--   Page.Section(parent, title, open)  a heading in the display face, the accent's hairline under it, a sum at
--                                      its right (s.em). open: a click on the heading opens it (a chevron says so)
--   Page.Row(list, i, opts) -> row     a list's row, made once: a light at its left, a name, a figure at its
--                                      right and, at two lines, a line under the name. opts.two, opts.click(row),
--                                      opts.top (the first row's top under the list's, Page.L.HEAD unless told)
--   Page.Light(row, color, alpha)      a row's light
--   Page.Pick(row, on)                 a row picked: the accent washing in from its left, a bar of it there
--   Page.Edge(row)                     the hairline under a row
--   Page.LegRow(list, i)               a leg of a way: how, where to, how long
--   Page.Split(parent, left)           a list and the page of what it picks, side by side: split.left, split.right;
--                                      split:Lay(w, h)
--   Page.Tabs(parent, labels, get, set)   tabs over a page (UI.Segmented)
--   Page.Button(parent, text, onClick, primary)   a button as wide as its words; b:Say(text) words it again
--   Page.Words(...)                    plain words in the text face (UI.Text)

local _, ns = ...
local UI, C, Theme = Shy.UI, Shy.UI.colors, Shy.Theme
local format, floor, max = string.format, math.floor, math.max
local Page = {}
ns.Page = Page

-- LEAD: the lead line's height; FACTS: the facts line's; HEAD: a section's heading and rule; ROW2, ROW1: a row of
-- two lines and of one; LIGHT: a row's light; GAP: between two columns; SPLIT: a list's width beside its page.
Page.L = { LEAD = 34, FACTS = 22, HEAD = 28, ROW2 = 32, ROW1 = 20, LIGHT = 3, GAP = 16, SPLIT = 420, WASH = 0.18 }
local L = Page.L

function Page.Lead(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetHeight(L.LEAD)
	f.big = UI.TitleText(f, "", UI.TYPE.page, C.head)
	f.big:SetPoint("BOTTOMLEFT", 0, 6)
	f.big:SetWordWrap(false)
	f.quiet = UI.Text(f, "", UI.TYPE.note, false, C.dim)
	f.quiet:SetPoint("BOTTOMLEFT", f.big, "BOTTOMRIGHT", 12, 1)
	f.quiet:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	f.quiet:SetWordWrap(false)
	f.tall = L.LEAD
	function f:Set(big, quiet)
		ns.Text(self.big, big or "")
		ns.Text(self.quiet, quiet or "")
	end
	return f
end

-- The numbers in the text's color, their words dim, a dot between two.
local facts = {}
local function SetFacts(self, ...)
	local n = select("#", ...)
	local hex = Theme.Hex(C.text)
	for i = #facts, 1, -1 do facts[i] = nil end
	for i = 1, n, 2 do
		local value, words = select(i, ...)
		if value ~= nil then
			facts[#facts + 1] = "|cff" .. hex .. tostring(value) .. "|r" .. (words and words ~= "" and (" " .. words) or "")
		end
	end
	ns.Text(self, table.concat(facts, "  ·  "))
end
function Page.Facts(parent)
	local fs = UI.Text(parent, "", UI.TYPE.note, false, C.dim)
	fs:SetWordWrap(false)
	fs:SetJustifyH("LEFT")
	fs.Set = SetFacts
	return fs
end

function Page.Words(parent, text, size, color)
	local fs = UI.Text(parent, text or "", size or UI.TYPE.note, false, color or C.text)
	fs:SetJustifyH("LEFT")
	return fs
end

function Page.Section(parent, title, open)
	local s = CreateFrame("Frame", nil, parent)
	s.head = CreateFrame("Button", nil, s)
	s.head:SetPoint("TOPLEFT")
	s.head:SetHeight(22)
	s.title = UI.TitleText(s.head, title, UI.TYPE.label, C.head)
	s.title:SetPoint("LEFT", 0, 0)
	if open then
		s.chevron = UI.Text(s.head, ">", UI.TYPE.note, true, C.dim)
		s.chevron:SetPoint("LEFT", s.title, "RIGHT", 7, 0)
		s.head:SetScript("OnClick", open)
		s.head:SetScript("OnEnter", function() UI.Ink(s.title, C.hot) end)
		s.head:SetScript("OnLeave", function() UI.Ink(s.title, C.head) end)
	else
		s.head:EnableMouse(false)
	end
	s.head:SetWidth(max(40, (s.title:GetStringWidth() or 0) + (open and 24 or 0)))
	s.em = UI.Words(s, UI.NameFont(UI.TYPE.note), C.dim)
	s.em:SetPoint("TOPRIGHT", -2, -6)
	s.line = s:CreateTexture(nil, "ARTWORK")
	s.line:SetPoint("TOPLEFT", 0, -23)
	s.line:SetPoint("TOPRIGHT", 0, -23)
	s.line:SetHeight(1)
	UI.Paint(s.line, Theme.Accent, 0.45)
	s.rows = {}
	return s
end

function Page.Edge(row)
	row.edge = row:CreateTexture(nil, "BACKGROUND")
	row.edge:SetPoint("BOTTOMLEFT")
	row.edge:SetPoint("BOTTOMRIGHT")
	row.edge:SetHeight(1)
	UI.Paint(row.edge, C.rowEdge, 0.55)
end

function Page.Light(row, color, alpha)
	if row.lit == color and row.litAlpha == alpha then return end
	row.lit, row.litAlpha = color, alpha
	if color then UI.Paint(row.light, color, alpha or 1) end
	row.light:SetShown(color ~= nil)
end

function Page.Pick(row, on)
	on = on and true or false
	if row.picked == on then return end
	row.picked = on
	if on then
		local r, g, b = Theme.Accent()
		Shy.Gradient(row.wash, "HORIZONTAL", r, g, b, L.WASH, r, g, b, 0.02)
		Theme.Tint(row.bar, Theme.Accent)
	end
	row.wash:SetShown(on)
	row.bar:SetShown(on)
end

function Page.Row(list, i, opts)
	local row = list.rows[i]
	if row then return row end
	opts = opts or {}
	local tall = opts.two and L.ROW2 or L.ROW1
	row = CreateFrame(opts.click and "Button" or "Frame", nil, list)
	row:SetHeight(tall)
	row:SetPoint("TOPLEFT", 0, -(opts.top or L.HEAD) - (i - 1) * tall)
	row:SetPoint("RIGHT")
	Page.Edge(row)
	row.hot = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.hot:SetAllPoints()
	UI.Paint(row.hot, C.row, 0.9)
	row.hot:Hide()
	row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.wash:SetAllPoints()
	row.wash:SetColorTexture(1, 1, 1, 1)
	row.wash:Hide()
	row.bar = row:CreateTexture(nil, "ARTWORK", nil, 1)
	row.bar:SetPoint("TOPLEFT")
	row.bar:SetPoint("BOTTOMLEFT")
	row.bar:SetWidth(2)
	row.bar:SetColorTexture(1, 1, 1, 1)
	row.bar:Hide()
	row.light = row:CreateTexture(nil, "ARTWORK")
	row.light:SetPoint("TOPLEFT", 0, -4)
	row.light:SetPoint("BOTTOMLEFT", 0, 4)
	row.light:SetWidth(L.LIGHT)
	row.light:Hide()
	row.name = UI.Text(row, "", UI.TYPE.body, true, C.head)
	row.name:SetPoint("TOPLEFT", 12, opts.two and -4 or -4)
	row.name:SetPoint("RIGHT", row, "RIGHT", -(opts.right or 80), 0)
	row.name:SetWordWrap(false)
	row.right = UI.Words(row, UI.NameFont(UI.TYPE.body), C.text)
	row.right:SetPoint("TOPRIGHT", -6, -4)
	row.right:SetJustifyH("RIGHT")
	if opts.two then
		row.sub = UI.Text(row, "", UI.TYPE.small, false, C.dim)
		row.sub:SetPoint("TOPLEFT", 12, -19)
		row.sub:SetPoint("RIGHT", row, "RIGHT", -6, 0)
		row.sub:SetWordWrap(false)
	end
	if opts.click then
		row:SetScript("OnEnter", function(self) self.hot:Show() end)
		row:SetScript("OnLeave", function(self) self.hot:Hide() end)
		row:SetScript("OnClick", function(self, button) opts.click(self, button) end)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	end
	list.rows[i] = row
	return row
end

-- A list's rows written: `write(row, item, i)` for each item that fits, the rest hidden. Returns how many show.
function Page.Fill(list, items, room, opts, write)
	local n = math.min(#items, room)
	for i = 1, max(#list.rows, n) do
		local item = i <= n and items[i]
		local row = (item or list.rows[i]) and Page.Row(list, i, opts)
		if row then
			ns.Shown(row, item and true or false)
			if item then write(row, item, i) end
		end
	end
	return n
end

function Page.LegRow(list, i)
	local row = list.rows[i]
	if row then return row end
	row = CreateFrame("Frame", nil, list)
	row:SetHeight(L.ROW1)
	row:SetPoint("TOPLEFT", 0, -L.HEAD - (i - 1) * L.ROW1)
	row:SetPoint("RIGHT")
	Page.Edge(row)
	row.by = UI.Text(row, "", UI.TYPE.note, false, C.head)
	row.by:SetPoint("LEFT", 4, 0)
	row.to = UI.Text(row, "", UI.TYPE.note, false, C.text)
	row.to:SetPoint("LEFT", 70, 0)
	row.to:SetPoint("RIGHT", row, "RIGHT", -64, 0)
	row.to:SetWordWrap(false)
	row.s = UI.Words(row, UI.TYPE.detail, C.text)
	row.s:SetPoint("RIGHT", -4, 0)
	list.rows[i] = row
	return row
end

function Page.Split(parent, left)
	local s = CreateFrame("Frame", nil, parent)
	s.left = CreateFrame("Frame", nil, s)
	s.right = CreateFrame("Frame", nil, s)
	s.rule = s:CreateTexture(nil, "ARTWORK")
	s.rule:SetWidth(1)
	UI.Paint(s.rule, C.border, UI.RULE.faint)
	s.share = left or L.SPLIT
	function s:Lay(w, h)
		local lw = self.share < 1 and floor(w * self.share) or math.min(self.share, floor(w * 0.5))
		self:SetSize(w, h)
		self.left:ClearAllPoints()
		self.left:SetPoint("TOPLEFT")
		self.left:SetSize(lw, h)
		self.right:ClearAllPoints()
		self.right:SetPoint("TOPLEFT", lw + L.GAP, 0)
		self.right:SetSize(w - lw - L.GAP, h)
		self.rule:ClearAllPoints()
		self.rule:SetPoint("TOPLEFT", lw + floor(L.GAP / 2), 0)
		self.rule:SetHeight(h)
		return lw, w - lw - L.GAP
	end
	return s
end

-- A button as wide as its words (UI.Button), the view's one accent when `primary`. b:Say(text) words it again and
-- fits it to them; it fits again when the font changes.
local BUTTON = { AIR = 28, TALL = 24 }
local function Fit(b)
	local wide = math.ceil(b.text:GetUnboundedStringWidth() or 0) + BUTTON.AIR
	if b:GetWidth() ~= wide then b:SetWidth(wide) end
end
local function Say(b, text)
	if b.said == text then return end
	b.said = text
	b.shyLabel = nil
	b.text:SetWidth(0)
	b.text:SetText(text)
	Fit(b)
	b:SetLabel(text)
end
function Page.Button(parent, text, onClick, primary)
	local b = UI.Button(parent, text, 60, onClick)
	b.Say = Say
	b.said = text
	Fit(b)
	b:SetLabel(text)
	if primary then b:SetPrimary(true) end
	UI.KeyWords(b, function(self) Fit(self) end, "fit")
	return b
end

function Page.Tabs(parent, labels, get, set)
	return UI.Segmented(parent, labels, get, set, { width = UI.SegmentedNeeds and UI.SegmentedNeeds(labels) or 240 })
end

-- Seconds as people say them: "14 s", "2.4 min", "1 h 5 min".
function Page.Time(s)
	if not s then return "-" end
	if s < 90 then return format("%.0f s", s) end
	if s < 3600 then return format("%.1f min", s / 60) end
	return format("%d h %d min", floor(s / 3600), floor(s % 3600 / 60))
end

-- A time ago as people say it: "just now", "40 s ago", "2 min ago".
function Page.Ago(s)
	if not s or s < 5 then return "just now" end
	if s < 90 then return format("%.0f s ago", s) end
	if s < 5400 then return format("%.0f min ago", s / 60) end
	return format("%.0f h ago", s / 3600)
end
