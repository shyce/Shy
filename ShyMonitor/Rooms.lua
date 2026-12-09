-- Rooms: what other addons add to the window (Shy.MonitorPlugin, kept by ShyCore). Each plugin brings rooms,
-- a row each down a rail at the window's left, and the views they open. With none, there is no rail and the
-- window is the plain task manager. With one, the window's own pages are a room too (Addons), and Overview
-- gathers the latest of every room on one page.
--
-- A plugin (Shy.MonitorPlugin(def)):
--   def.id, def.addon            its id; its Shy addon
--   def.rooms = { { key, label, glyph, group, order, view, key (the view's), sub = fn -> words,
--       flag = fn -> n, color (a palette key: "bad", "alert") , overview = { side = "left" | "right",
--       build = fn(frame), lay = fn(w, h) -> tall, refresh = fn(), copy = fn() -> text, sum = fn() -> words,
--       fill = true (takes what is left of its column) } }, ... }
--   def.views = { name = def, ... }   views as Window.lua takes them, with `room` (the room they stand in),
--       `hide()` (another view takes the body, or the window shuts) and `quiet()` (true while the plugin draws
--       the view itself: no samples, no memory walk, no beats; it redraws with K.Redraw())
--   def.attach = fn(K)           the kit, as the monitor reads the plugin (T:AddView's, with the page's pieces)
-- A room's sub and flag are read every few seconds while the window is open, never while it is shut. An error
-- there goes to the error bag and the row says nothing.

local _, ns = ...
local T = ns.T
local UI, C = Shy.UI, Shy.UI.colors
local W, Page, S = ns.Window, ns.Page, ns.Samples
local format, max, floor = string.format, math.max, math.floor

local R = { list = {}, byKey = {}, plugins = {}, any = false }
ns.Rooms = R

-- The kit a plugin's views draw with: the window's own helpers and the page's pieces.
ns.Kit = { Spark = ns.Spark, Ring = ns.Ring, Text = ns.Text, Num = ns.Num, Stale = ns.Stale, Shown = ns.Shown,
	Height = ns.Height, Width = ns.Width, At = ns.At, Open = W.Open, IsOpen = W.IsOpen, Redraw = W.Redraw,
	Page = Page, L = Page.L, Lead = Page.Lead, Facts = Page.Facts, Section = Page.Section, Row = Page.Row,
	Fill = Page.Fill, Light = Page.Light, Pick = Page.Pick, Edge = Page.Edge, LegRow = Page.LegRow,
	Split = Page.Split, Tabs = Page.Tabs, Words = Page.Words, Button = Page.Button, Time = Page.Time, Ago = Page.Ago }

-- The window's own rooms, there once any plugin is.
local OWN = {
	{ key = "addons", label = "Addons", glyph = "sum", order = -20, view = "addons",
		sub = function()
			if S.off then return "the profiler is off" end
			local words = format("%.1f ms a frame", S.all or 0)
			if (S.errorsFresh or 0) > 0 then words = words .. format(", %d errors", S.errorsFresh) end
			return words
		end },
	{ key = "overview", label = "Overview", glyph = "info", order = -10, view = "overview",
		sub = function()
			local n = R.Flags()
			return n > 0 and format("%d %s to look at", n, n == 1 and "thing" or "things") or "nothing to look at"
		end },
}
local OWN_VIEWS = { overview = "overview" }

local function Call(fn, ...)
	local ok, a, b = pcall(fn, ...)
	if not ok then
		geterrorhandler()(a)
		return nil
	end
	return a, b
end

local function Add(room, plugin)
	room.plugin = plugin
	local was = R.byKey[room.key]
	if was then
		for i, each in ipairs(R.list) do
			if each == was then table.remove(R.list, i) break end
		end
	end
	R.list[#R.list + 1] = room
	R.byKey[room.key] = room
end

-- A plugin read: its rooms on the rail, its views in the window, the kit handed over.
function R.Read(def)
	if type(def) ~= "table" or not def.id then return end
	R.plugins[def.id] = def
	if not R.any then
		R.any = true
		for _, room in ipairs(OWN) do Add(room) end
	end
	for name, view in pairs(def.views or {}) do W.View(name, view) end
	for _, room in ipairs(def.rooms or {}) do Add(room, def) end
	table.sort(R.list, function(a, b) return (a.order or 0) < (b.order or 0) end)
	if def.attach then Call(def.attach, ns.Kit) end
	if W.RoomsChanged then W.RoomsChanged() end
end

-- The room a view stands in: its own, Overview for that page, else the window's own pages (Addons).
function R.Of(def)
	if not R.any or not def then return nil end
	local key = def.room or OWN_VIEWS[def.name] or "addons"
	return R.byKey[key] or R.byKey.addons
end

-- A room by its key or its label, as typed.
function R.Find(word)
	word = word and strtrim(word):lower() or ""
	if word == "" then return nil end
	for _, room in ipairs(R.list) do
		if room.key:lower() == word or (room.label or ""):lower() == word then return room end
	end
end

-- The rail's items: the rooms of no group first, then each group under its caption, in the order of its first
-- room.
function R.Items()
	local items, seen = {}, {}
	for _, room in ipairs(R.list) do
		if not room.group then items[#items + 1] = { key = room.key, label = room.label, glyph = room.glyph, sub = room.said or "" } end
	end
	for _, room in ipairs(R.list) do
		local group = room.group
		if group and not seen[group] then
			seen[group] = true
			items[#items + 1] = { caption = group }
			for _, each in ipairs(R.list) do
				if each.group == group then
					items[#items + 1] = { key = each.key, label = each.label, glyph = each.glyph, sub = each.said or "" }
				end
			end
		end
	end
	return items
end

-- Every room's words and flag read again, onto the rail.
local subs = {}
function R.ReadSubs(rail)
	R.reads = (R.reads or 0) + 1
	for _, room in ipairs(R.list) do
		local words = room.sub and Call(room.sub) or nil
		room.said = type(words) == "string" and words or ""
		subs[room.key] = room.said
		local n, color = nil, nil
		if room.flag then n, color = Call(room.flag) end
		room.flagN = tonumber(n) or 0
		if rail then rail:SetFlag(room.key, room.flagN, C[color or room.color or "bad"] or C.bad) end
	end
	if rail then rail:SetSubs(subs) end
end

function R.Flags()
	local n = 0
	for _, room in ipairs(R.list) do n = n + (room.flagN or 0) end
	return n
end

-- Overview ------------------------------------------------------------------------------------------------
-- The latest of every room on one page, in two columns: each room's part under its heading, which opens it.
local over = { sections = {} }

local function Sections()
	for _, room in ipairs(R.list) do
		local part = room.overview
		if part and not over.sections[room.key] then
			local s = Page.Section(over.frame, room.label, function() W.Open(room.view, room.viewKey) end)
			s.room, s.part = room, part
			s.body = CreateFrame("Frame", nil, s)
			s.body:SetPoint("TOPLEFT", 0, -Page.L.HEAD)
			s.body:SetPoint("RIGHT")
			Call(part.build, s.body)
			over.sections[room.key] = s
			over.order = nil
		end
	end
end

function over.build(frame)
	over.frame = frame
	over.lead = Page.Lead(frame)
	over.lead:SetPoint("TOPLEFT")
	over.lead:SetPoint("RIGHT")
	Sections()
end

local function Column(side, x, width, top, h)
	local y = top
	local placed = {}
	for _, room in ipairs(R.list) do
		local s = over.sections[room.key]
		if s and (s.part.side or "right") == side then placed[#placed + 1] = s end
	end
	for i, s in ipairs(placed) do
		local rest = h - y - Page.L.HEAD
		local tall = Call(s.part.lay, width, (s.part.fill or i == #placed) and max(40, rest) or nil) or 40
		if s.part.fill then tall = max(tall, rest) end
		s:ClearAllPoints()
		s:SetPoint("TOPLEFT", x, -y)
		s:SetSize(width, Page.L.HEAD + tall)
		s.body:SetHeight(tall)
		y = y + Page.L.HEAD + tall + Page.L.GAP
	end
end

function over.lay(w, h)
	Sections()
	over.w, over.h = w, h
	local top = Page.L.LEAD + 10
	local col = floor((w - Page.L.GAP * 2) / 2)
	Column("left", 0, col, top, h)
	Column("right", col + Page.L.GAP * 2, w - col - Page.L.GAP * 2, top, h)
end

-- The session in a line: when it began (a plugin may say), your level, class and where you are.
local function Session()
	local _, class = UnitClass("player")
	local where = GetZoneText and GetZoneText() or ""
	local words = format("level %d %s", UnitLevel("player") or 0, (class or ""):lower())
	if where ~= "" then words = words .. "  ·  " .. where end
	for _, def in pairs(R.plugins) do
		if def.session then
			local since = Call(def.session)
			if since then return since .. "  ·  " .. words end
		end
	end
	return words
end

function over.show()
	Sections()
	if over.w then over.lay(over.w, over.h) end
end

function over.refresh(fast)
	if fast and over.drawn then return end
	over.drawn = true
	local n = R.Flags()
	over.lead:Set(n > 0 and format("%d %s to look at", n, n == 1 and "thing" or "things") or "Nothing to look at", Session())
	for _, s in pairs(over.sections) do
		if s.part.refresh then Call(s.part.refresh) end
		ns.Text(s.em, s.part.sum and Call(s.part.sum) or "")
	end
end

function over.title() return "Overview" end

function over.copy()
	local lines = { "Overview: " .. Session(), "client " .. (GetBuildInfo()) .. ", family " .. tostring(Shy.VERSION or T.version), "" }
	for _, room in ipairs(R.list) do
		local part = room.overview
		if part and part.copy then
			local text = Call(part.copy)
			if text and text ~= "" then
				lines[#lines + 1] = "== " .. room.label .. " =="
				lines[#lines + 1] = text
				lines[#lines + 1] = ""
			end
		end
	end
	return "Overview", table.concat(lines, "\n")
end

W.View("overview", over)
R.overview = over

-- The plugins that came before the monitor, then each that comes after.
for _, def in ipairs(Shy.MonitorPlugins and Shy.MonitorPlugins() or {}) do R.Read(def) end
Shy:On("SHY_MONITOR_PLUGIN", function(def) R.Read(def) end)

R.OWN = OWN   -- (for the tests)
