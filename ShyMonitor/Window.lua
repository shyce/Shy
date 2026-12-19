-- The window: the family's main head, crumbs under its line, one view at a time in the body. It refreshes
-- itself twice a second while shown (a driver on the window's own frame: hidden, nothing runs) and gives a
-- region a value only when the value changed. A beat writes the numbers that move; every fourth one sorts,
-- sums and reads what is slow to read. The walk of every addon's memory has a clock of its own. It flows from
-- 760 x 420 up. With rooms (Rooms.lua) a rail of them stands at its left, and the crumbs start at the room.
--
--   W.View(name, def)       a view: { title = fn(key) -> text, build = fn(body), lay = fn(w, h),
--                           show = fn(key), refresh = fn(fast), copy = fn() -> title, text, reset = fn(),
--                           under = fn(key) -> view, key, kids = fn(key) -> { { text, view, key } },
--                           memory = true (it shows memory by addon: the walk is made for it),
--                           only = fn() -> the one addon it shows (the beats read that one alone),
--                           room = key (the room it stands in), hide = fn() (another view takes the body, or the
--                           window shuts), quiet = fn() -> true while its owner draws it: no samples, no walk,
--                           no beats }
--                           (kids: what its crumb's caret lists; refresh(true): a beat between two slow
--                           ones, only what moves; refresh(): all of it)
--   W.Open(view, key)       opens at a view (made on the first open); the crumbs lead back
--   W.OpenHome()            opens where it opens by itself: the room last shown, or the task manager's home
--   W.Redraw()              the view shown written again now (a quiet view's owner draws it so)
--   W.Close(), W.Toggle(), W.IsOpen()
--   W.Box()                 the window and its pieces, for the tests

local _, ns = ...
local T = ns.T
local UI, C = Shy.UI, Shy.UI.colors
local W = {}
ns.Window = W

W.WIDTH, W.HEIGHT = 940, 580
W.MIN_W, W.MIN_H = 760, 420
W.RAIL = 180            -- the rooms' rail, while there are rooms; the window opens that much wider
W.ROOMS_H = 640         -- and this tall, the first time
W.PAD = 12
W.TOP = UI.HEAD.main.line + UI.LINE   -- the head, down to its line's foot
W.CRUMBS = 24
local CRUMB_FONT, CRUMB_TALL = 12, 20
local CRUMB_INSET = 9   -- a crumb's words this far in from its edge: the row starts that far left of the body
local SLASH = 12        -- room for the slash between two crumbs
local BEAT = 0.5        -- seconds between two refreshes
local SLOW = 2          -- seconds between two that sort, sum and read the slow things
local floor = math.floor

local views = {}
local box, inside, body, crumbs, rail, rule, driver
local open, current, currentKey = false, nil, nil
local trail = {}   -- the crumbs: { view, key }, home first
local crumbPool = {}
local slowAt = 0
local bodyW, bodyH = 0, 0
local layPending = false
local EMPTY = {}

function W.View(name, def)
	views[name] = def
	def.name = name
end
function W.Views() return views end

local function Rooms() return ns.Rooms and ns.Rooms.any end
local function RailWidth() return (rail and rail:IsShown()) and W.RAIL or 0 end

-- A line of bars standing on their foot, the tallest the ring's largest value: bare (in a gauge), or on
-- a plate of its own with a title at its top left and a note at its right. Drawn again only once its ring
-- has a new sample, each bar to the half unit. Marks stand on it as a fine upright line with words at its top.
--   local s = ns.Spark(parent, bars, color[, title]);  s:Lay(w, h);  s:Draw(ring[, every])
--   s:Marks(list)   list: { { back = bars from the newest, words = "died at the gate" }, ... } newest last; the
--                   newest says its words, the rest say theirs on hover
local Theme = Shy.Theme
local function Mark(s, i)
	local m = s.marks[i]
	if m then return m end
	m = CreateFrame("Frame", nil, s)
	m:SetSize(9, 10)
	m.line = m:CreateTexture(nil, "OVERLAY")
	m.line:SetWidth(1)
	m.line:SetPoint("TOP", m, "TOP", 0, 0)
	UI.Paint(m.line, C.head, 0.7)
	m.words = UI.Text(m, "", UI.TYPE.small, false, C.text)
	m.words:SetPoint("BOTTOMRIGHT", m, "TOPLEFT", 2, 1)
	m:SetScript("OnEnter", function(self) if self.said and not self.words:IsShown() then UI.Tip(self, self.said) end end)
	m:SetScript("OnLeave", function(self) UI.TipHide(self) end)
	s.marks[i] = m
	return m
end
function ns.Spark(parent, n, color, title)
	local s = CreateFrame("Frame", nil, parent)
	local inset = title and 10 or 0
	if title then
		UI.Skin(s, C.bg, C.border)
		s.title = UI.Text(s, title, UI.TYPE.note, true, C.head)
		s.title:SetPoint("TOPLEFT", 10, -7)
		s.note = UI.Words(s, UI.NameFont(UI.TYPE.note), C.dim)
		s.note:SetPoint("TOPRIGHT", -10, -7)
	end
	s.bars = {}
	s.marks = {}
	for i = 1, n do
		local t = s:CreateTexture(nil, "ARTWORK")
		UI.Paint(t, color, 0.8)
		s.bars[i] = t
	end
	function s:Lay(w, h)
		if self.laidW == w and self.laidH == h then return end
		self.laidW, self.laidH = w, h
		self:SetSize(w, h)
		local step = (w - inset * 2) / n
		self.step = step
		for i, t in ipairs(self.bars) do
			t:ClearAllPoints()
			t:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", inset + (i - 1) * step, inset)
			t:SetWidth(math.max(1, step - 1))
		end
		self.h = h - (title and 36 or 0) - inset
		self.marked = nil
	end
	function s:Draw(ring, every)
		local h = self.h
		if self.ring == ring and self.serial == ring.serial and self.drawn == h then return end
		self.ring, self.serial, self.drawn = ring, ring.serial, h
		every = every or 1
		local most, count, bars = ring:Max(), ring.count, self.bars
		local scale = most > 0 and h / most * 2 or 0
		for i = 1, n do
			local at = count - (n - i) * every
			local tall = at >= 1 and floor(ring:Get(at) * scale + 0.5) / 2 or 0
			ns.Height(bars[i], tall > 1 and tall or 1)
		end
	end
	function s:Marks(list)
		local key = list and #list > 0 and (list[#list].back or 0) * 100 + #list or 0
		if self.marked == key or not self.step then return end
		self.marked = key
		local shown = 0
		for i, each in ipairs(list or EMPTY) do
			local back = each.back or 0
			if back < n then
				shown = shown + 1
				local m = Mark(self, shown)
				local x = inset + (n - 1 - back) * self.step + self.step / 2
				m:ClearAllPoints()
				m:SetPoint("BOTTOM", self, "BOTTOMLEFT", x, inset)
				m:SetHeight(math.max(8, (self.h or 20) + 2))
				m.line:SetHeight(math.max(8, (self.h or 20) + 2))
				m.said = each.words
				ns.Text(m.words, each.words or "")
				m.words:SetShown(i == #list)
				m:Show()
			end
		end
		for i = shown + 1, #self.marks do self.marks[i]:Hide() end
	end
	return s
end
ns.SparkColor = Theme.Accent

local function LayView(view, w, h)
	if not (view and view.frame and view.lay) then return end
	if view.laidW == w and view.laidH == h then return end
	view.laidW, view.laidH = w, h
	view.lay(w, h)
end

local function FlushLayRefresh()
	layPending = false
	if open and current and current.refresh then current.refresh() end
end

local function Lay(_, width, height)
	local left = RailWidth()
	local w, h = width - W.PAD * 2 - left, height - W.TOP - W.CRUMBS - W.PAD * 2
	bodyW, bodyH = w, h
	body:SetSize(w, h)
	if rail and left > 0 then rail:SetHeight(math.max(40, height - W.TOP)) end
	LayView(current, w, h)
	if open and current and current.refresh and not layPending then
		layPending = true
		C_Timer.After(0, FlushLayRefresh)
	end
end

-- The crumbs, as the map's: the home, then the way down to the view shown, each a split button. Its words
-- go back there; its caret lists what lies under it (a view's kids), the one on the way lit.
local function Crumb(i)
	local c = crumbPool[i]
	if c then return c end
	c = {}
	local b
	b = UI.SplitButton(crumbs, { font = UI.NameFont(CRUMB_FONT), height = CRUMB_TALL, inset = CRUMB_INSET, caretY = 1,
		write = function(root)
			local step, below = trail[i], trail[i + 1]
			local view = step and views[step.view]
			if view then root:CreateTitle(view.title and view.title(step.key) or view.name) end
			for _, kid in ipairs(view and view.kids and view.kids(step.key) or {}) do
				root:CreateRadio(kid.text, function() return below ~= nil and below.view == kid.view and below.key == kid.key end,
					function() W.Open(kid.view, kid.key) end)
			end
		end })
	-- The view shown bright, those above it dim, the hover color while a click on the words would go there.
	local look = b.OnLook
	function b:OnLook(s)
		look(self, s)
		local color = self.rest or C.dim
		if s.on then
			color = C.text
		elseif s.over and not (s.tail and self.act) then
			color = C.hot
		end
		UI.Ink(self.text, color)
	end
	c.button = b
	c.click = function()
		local step = trail[i]
		if step then W.Open(step.view, step.key) end
	end
	if i > 1 then
		c.slash = UI.Words(crumbs, UI.NameFont(CRUMB_FONT), Shy.Skin.colors.idle)
		c.slash:SetText("/")
	end
	crumbPool[i] = c
	return c
end
local function LayCrumbs()
	local x = 0
	for i, step in ipairs(trail) do
		local c = Crumb(i)
		local view = views[step.view]
		local here = i == #trail
		local b = c.button
		b.rest = here and C.text or C.dim
		b:SetAction(not here and c.click or nil)
		local kids = view.kids and view.kids(step.key)
		b:SetChoices(kids ~= nil and #kids > 0)
		b:SetLabel(view.title and view.title(step.key) or view.name)
		b:OnLook(b.shyPress)
		if c.slash then
			c.slash:ClearAllPoints()
			c.slash:SetPoint("CENTER", crumbs, "LEFT", x + SLASH / 2 + 1, 0)
			c.slash:Show()
			x = x + SLASH
		end
		b:ClearAllPoints()
		b:SetPoint("LEFT", crumbs, "LEFT", x, 0)
		b:Show()
		x = x + b:GetWidth()
	end
	for i = #trail + 1, #crumbPool do
		crumbPool[i].button:Hide()
		if crumbPool[i].slash then crumbPool[i].slash:Hide() end
	end
end

-- The view shown draws itself for now: nothing of the window's runs.
local function Quiet()
	return current ~= nil and current.quiet ~= nil and current.quiet() == true
end

-- The costly reads, each a hitch of some tens of ms: Watch's clean-up, else the walk of every addon's memory
-- for a view that shows it.
local function CostlyDue(now)
	local M = ns.Memory
	return (M and M.WatchDue(now)) or (current.memory and ns.Samples.MemoryDue(now)) or false
end
local function Costly(now)
	local M = ns.Memory
	if M and M.WatchDue(now) then
		M.Collect(now)
	elseif current.memory and ns.Samples.MemoryDue(now) then
		ns.Samples.Walk(now)
	end
end

local function Subs()
	if rail and Rooms() then ns.Rooms.ReadSubs(rail) end
end

-- All of it now, for a click: every sample read again, the view written whole.
local function Refresh()
	if not (open and current and current.refresh) then return end
	if Quiet() then
		current.refresh()
		return
	end
	local now = GetTime()
	Costly(now)
	ns.Samples.Tick(now)
	if ns.Memory then ns.Memory.Tick(now) end
	slowAt = now
	Subs()
	current.refresh()
end

-- A beat: what moves, and every SLOW seconds the rest.
local function Beat(now)
	local slow = now - slowAt >= SLOW
	ns.Samples.Fast(now, current.only and current.only() or nil)
	if slow then
		slowAt = now
		ns.Samples.Slow(now)
		Subs()
	end
	if ns.Memory then ns.Memory.Tick(now) end
	current.refresh(not slow)
end

-- The Measure menu: what costs something, each saying what, none in a fight. A row out of use is greyed, its
-- hover saying why. Watch and the error window are ticks.
local function MeasureItems()
	local M = ns.Memory
	local fight = InCombatLockdown()
	local why = fight and "You can do it after the fight." or nil
	local items = {
		{ heading = "Measure" },
		{ text = "Collect", sub = "One full clean-up now. Expect a short hitch", disabled = fight, tip = why,
			click = function() M.Collect(GetTime()) Refresh() end },
		{ text = "Watch", sub = "A clean-up every " .. tostring(T.db and T.db.watch or 30) .. " s while open; stand still", on = function() return M.watch == true end,
			keep = true, click = function() M.SetWatch(not M.watch) Refresh() end },
		{ text = "Measure churn", sub = "Holds off clean-up for ten seconds. Memory climbs meanwhile", disabled = fight or M.churn.running,
			tip = why or (M.churn.running and "It's measuring now.") or nil, click = function() M.StartChurn() Refresh() end },
	}
	if Shy.Errors then
		local E = Shy.Errors
		items[#items + 1] = { divider = true }
		items[#items + 1] = { text = "Show the game's error window", on = function() return E.Popup() == true end, keep = true,
			click = function() E.SetPopup(not E.Popup()) end }
	end
	return items
end

local function Copy()
	if not (current and current.copy) then return end
	local title, text = current.copy()
	UI.ShowCopyBox(title, text)
end

local function Reset()
	Shy.ResetClocks()
	for _, set in ipairs(Shy.CounterSets()) do
		if set.reset then
			local ok, err = pcall(set.reset)
			if not ok then geterrorhandler()(err) end
		end
	end
	ns.Samples.Reset()
	if ns.Memory then ns.Memory.Reset() end
	for _, view in pairs(views) do
		if view.reset then view.reset() end
	end
	Refresh()
end

-- Where the crumbs and the body stand: right of the rail while there is one.
local function Place()
	local left = RailWidth()
	crumbs:ClearAllPoints()
	crumbs:SetPoint("TOPLEFT", left + W.PAD - CRUMB_INSET, -W.TOP - 4)
	crumbs:SetPoint("TOPRIGHT", -W.PAD, -W.TOP - 4)
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", left + W.PAD, -W.TOP - W.CRUMBS - W.PAD + 4)
end

-- The rail of rooms, made once there are any: a row a room, under its group's caption.
local function Rail()
	if not Rooms() or not inside then return end
	if not rail then
		rail = UI.Rail(inside, function(key)
			local room = ns.Rooms.byKey[key]
			if room then W.Open(room.view, room.viewKey) end
		end, { width = W.RAIL, again = true })
		rail:SetPoint("TOPLEFT", 0, -W.TOP)
		rule = inside:CreateTexture(nil, "ARTWORK")
		rule:SetWidth(1)
		rule:SetPoint("TOPLEFT", W.RAIL, -W.TOP)
		rule:SetPoint("BOTTOMLEFT", W.RAIL, 0)
		UI.Paint(rule, C.border, UI.RULE.line)
	end
	rail:SetItems(ns.Rooms.Items())
	rail:Show()
	rule:Show()
	Place()
end

-- A plugin came: the rail made or laid again, the body moved over.
function W.RoomsChanged()
	if not box then return end
	Rail()
	Lay(nil, box:GetWidth(), box:GetHeight())
	if open then
		local room = ns.Rooms.Of(current)
		if room and rail then rail:Select(room.key, true) end
		LayCrumbs()
	end
end

local function Tick()
	if not (open and current and current.refresh) or Quiet() then return false end
	local now = GetTime()
	if CostlyDue(now) then W.costly(now) end
	W.beat(now)
	return true
end

local function Create()
	local rooms = Rooms()
	local width, height = W.WIDTH + (rooms and W.RAIL or 0), rooms and W.ROOMS_H or W.HEIGHT
	box = UI.Window({
		id = "shymonitor", portrait = "Interface\\Icons\\INV_Misc_PocketWatch_01", name = "ShyMonitorWindow", title = "Task manager",
		width = width, height = height,
		point = { "CENTER", "CENTER", 0, 30 },
		shown = function() return open end,
		grip = { flow = Lay, min = { W.MIN_W + (rooms and W.RAIL or 0), W.MIN_H } },
		strata = "HIGH",
		onClose = function() W.Close() end,
		head = { brand = T.suffix, icon = T.mark,
			buttons = { { "Reset", 64, Reset }, { "Copy", 64, Copy } } },
	})
	UI.Help(box.head.buttons[1], "Reset", "Starts every clock and counter again from now.")
	UI.Help(box.head.buttons[2], "Copy", "Copies this view as text: to-do, the last minute of frame and memory samples, then clocks.")
	local marks = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "LOOT_OPENED", "LOOT_CLOSED" }) do
		marks:RegisterEvent(event)
	end
	local MARK = { PLAYER_REGEN_DISABLED = "combat", PLAYER_REGEN_ENABLED = "combat end", LOOT_OPENED = "loot", LOOT_CLOSED = "loot end" }
	marks:SetScript("OnEvent", function(_, event)
		if open and MARK[event] and not Quiet() then ns.Samples.Mark(MARK[event]) end
	end)
	-- (As tall as the header's own buttons.)
	local measure = UI.MenuButton(box.head, { items = MeasureItems, width = 84, height = box.head.size.control, plate = true, tip = "Measurements that cost a little: a clean-up, a watch, the churn" })
	measure:SetLabel("Measure")
	measure:SetPoint("RIGHT", box.head.buttons[2], "LEFT", -8, 0)
	box.head.measure = measure

	-- Everything under the header stands on the window's body: clear of the look's work round the edge (UI.Body).
	inside = UI.Body(box)
	crumbs = CreateFrame("Frame", nil, inside)
	crumbs:SetHeight(W.CRUMBS - 4)
	body = CreateFrame("Frame", nil, inside)
	bodyW = width - W.PAD * 2 - (rooms and W.RAIL or 0)
	bodyH = height - W.TOP - W.CRUMBS - W.PAD * 2
	body:SetSize(bodyW, bodyH)
	Place()
	Rail()

	-- The refresh: a paced driver on the window's own frame, so a hidden window runs nothing, and it rests while the
	-- view shown is quiet. The clocks time the beats, so they say what a refresh costs and how often one runs.
	W.beat, W.costly = Shy.Clocked("monitor: refresh", Beat), Shy.Clocked("monitor: memory", Costly)
	driver = Shy.Driver(box, "monitor: beats", Tick, false, BEAT)
	Shy:On("SHY_THEME", function() if open and current and current.refresh then current.refresh() end end)
end

local function Build(view)
	if view.frame then return end
	view.frame = CreateFrame("Frame", nil, body)
	view.frame:SetAllPoints()
	view.build(view.frame)
	LayView(view, bodyW > 0 and bodyW or body:GetWidth(), bodyH > 0 and bodyH or body:GetHeight())
end

-- The way down to a view: the home (its room's view while there are rooms), then what the view stands under,
-- then the view.
local function Trail(view, key)
	for i = #trail, 1, -1 do trail[i] = nil end
	local def = views[view]
	local room = ns.Rooms and ns.Rooms.Of(def)
	local home, homeKey = room and room.view or "addons", room and room.viewKey
	trail[1] = { view = home, key = homeKey }
	if view == home and key ~= nil and key ~= homeKey then
		-- (An item picked on the room's own page: on the crumbs after the room.)
		trail[2] = { view = view, key = key }
	elseif view ~= home then
		if def.under then
			local under, underKey = def.under(key)
			if under and under ~= home then trail[#trail + 1] = { view = under, key = underKey } end
		end
		trail[#trail + 1] = { view = view, key = key }
	end
end

local function Hide(def)
	if def and def.hide then
		local ok, err = pcall(def.hide)
		if not ok then geterrorhandler()(err) end
	end
end

function W.Open(view, key)
	local def = views[view] or views.addons
	if not box then Create() end
	Build(def)
	LayView(def, bodyW > 0 and bodyW or body:GetWidth(), bodyH > 0 and bodyH or body:GetHeight())
	if current and current ~= def then Hide(current) end
	open = true
	for _, each in pairs(views) do
		if each.frame and each ~= def then each.frame:Hide() end
	end
	current, currentKey = def, key
	Trail(def.name, key)
	ns.Samples.Names()
	LayCrumbs()
	local room = ns.Rooms and ns.Rooms.Of(def)
	if room then
		if T.db then T.db.room = room.key end
		if rail then rail:Select(room.key, true) end
	end
	if def.show then def.show(key) end
	def.frame:Show()
	Shy.ClockDetail(true)
	Shy.HUD.Update(box)
	box:Raise()
	layPending = false
	if driver then driver:Wake() end
	Refresh()
end

-- Where it opens by itself: the room last shown (Overview the first time), or the task manager's home.
function W.OpenHome()
	local R = ns.Rooms
	if R and R.any then
		local room = R.byKey[T.db and T.db.room or ""] or R.byKey.overview
		if room then return W.Open(room.view, room.viewKey) end
	end
	W.Open("addons")
end

function W.Redraw()
	if open and current and current.refresh then current.refresh() end
	if driver and not Quiet() then driver:Wake() end
end

function W.Close()
	if open then Hide(current) end
	open = false
	Shy.ClockDetail(false)
	if ns.Memory then ns.Memory.SetWatch(false) end
	if driver then driver:Rest() end
	if box then Shy.HUD.Update(box) end
end

function W.Toggle()
	if open then W.Close() else W.OpenHome() end
end

function W.IsOpen() return open end

function W.Box()
	return box, body, crumbs, current, currentKey, rail
end
function W.Trail() return trail end
