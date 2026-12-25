-- Bars for the game's mirror timers: breath under water, fatigue, feign death. They show in the tray under the notices
-- at the top of the screen (Shy.Top.Tray). The game's bars keep running, but they're hidden.
--
-- When our big alert already warns about a timer (Shy.Alarm.Covers), its bar fades out.

local ADDON, ns = ...
local UI, Theme, HUD = Shy.UI, Shy.Theme, Shy.HUD
local C = UI.colors
local MEDIA = Shy.MEDIA

local Tm = {}
ns.Timers = Tm

local WIDTH = 230               -- the bars' smallest width
local CLOCK = 30                -- space for the time left
local CELL = Shy.Top.Make.CELL
local ROW, RULE = CELL.ROW, CELL.RULE
-- The icon is `file`, or `glyph`: the name of a tooltip icon.
local KINDS = {
	BREATH = { order = 1, color = Theme.SIGN.breath, file = MEDIA .. "GlyphBreath" },
	EXHAUSTION = { order = 2, color = { 1.00, 0.70, 0.30 }, glyph = "clock" },
	FEIGNDEATH = { order = 3, color = { 0.62, 0.90, 0.72 }, glyph = "note" },
	DEATH = { order = 4, color = { 0.80, 0.82, 0.88 }, glyph = "home" },
}
local OTHER = { order = 5, color = { 0.80, 0.82, 0.88 }, glyph = "clock" }
local SAMPLE = { { "BREATH", "Breath", 0.62, 37 }, { "EXHAUSTION", "Fatigue", 0.24, 14 } }   -- examples for Edit Mode

local box, tray
local active = {}       -- timer -> { label, max, paused }
local rows = {}         -- the bars. rows[i] shows live[i].
local live = {}         -- the timers that have a bar, in order
local failed

local function Plain(v)
	if v == nil or issecretvalue(v) then return nil end
	return v
end

local function Clock(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- Sets up a bar for a timer. Returns the width its text needs.
local function Dress(r, timer, label)
	local kind = KINDS[timer] or OTHER
	r.drawn = nil   -- makes Draw set everything again
	return r:Set({ sign = kind.glyph, file = kind.file, color = kind.color, name = label or "", right = r.clock or "",
		room = CLOCK, fill = kind.color }) or WIDTH
end

-- Runs every frame, so it only sets what changed. The bar moves in STEPS steps, each less than a pixel.
local STEPS = 4096
local function Draw(r, share, left, paused)
	r.share = math.max(0, math.min(1, share))
	local drawn = r.drawn
	if not drawn then
		drawn = {}
		r.drawn = drawn
	end
	local step = math.floor(r.share * STEPS + 0.5)
	if step ~= drawn.step then
		drawn.step = step
		r:Share(r.share)
	end
	local seconds = left and math.max(0, math.ceil(left)) or -1
	if seconds ~= drawn.seconds then
		drawn.seconds = seconds
		r.clock = left and Clock(left) or ""
		r.right:SetText(r.clock)
	end
	paused = paused and true or false
	if paused ~= drawn.paused then
		drawn.paused = paused
		r:Dim(paused)
	end
end

-- Creates two example bars, for Edit Mode and pictures of the screen.
function Tm.Sample(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(WIDTH, #SAMPLE * ROW + (#SAMPLE - 1) * RULE)
	f:EnableMouse(false)
	if not Shy.Top.Make then return f end
	local cells = {}
	for i, s in ipairs(SAMPLE) do
		local r = Shy.Top.Make.Cell(f)
		Dress(r, s[1], s[2])
		Draw(r, s[3], s[4])
		cells[i] = r
	end
	return Shy.Top.Make.Still(f, WIDTH, cells)
end

local function Slot(i) return (i - 1) * (ROW + RULE) end

-- Lays the bars out in the tray. Each has a line along its top, except the first one in a tray that isn't attached to
-- the notices.
local need = WIDTH      -- the width the bars' text needs
local function Lay()
	local n = #live
	local width, left, top = tray:Fit(need, n > 0 and Slot(n) + ROW or 0)
	local hung = Shy.Top.Hung(box)
	for i, r in ipairs(rows) do
		if i <= n then
			r:SetWidth(width)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", box, "TOPLEFT", left, -(top + Slot(i)))
			r:Rule(hung or i > 1)
			r:SetAlpha(1)
			r:Show()
		else
			r:Hide()
		end
	end
end

-- Rebuilds `live` and its bars. A bar the alert has taken over fades out where it is, in FOLD seconds.
local FOLD = 0.2
local folding = {}      -- a bar that's fading out -> { at }
local function Arrange()
	local was = {}
	for i, timer in ipairs(live) do was[timer] = i end
	wipe(live)
	for timer in pairs(active) do
		if not Shy.Alarm.Covers(timer) then live[#live + 1] = timer end
	end
	table.sort(live, function(a, b) return (KINDS[a] or OTHER).order < (KINDS[b] or OTHER).order end)
	-- An example bar in Edit Mode.
	local sample = #live == 0 and HUD.Sampling(box)
	if sample then live[1] = SAMPLE[1][1] end
	-- A fading bar isn't in `rows`. Fold puts it back.
	for timer, i in pairs(was) do
		if Shy.Alarm.Covers(timer) and active[timer] then
			folding[rows[i]] = { at = GetTime() }
			rows[i] = false
		end
	end
	for i = #rows, 1, -1 do
		if rows[i] == false then table.remove(rows, i) end
	end
	need = WIDTH
	for i, timer in ipairs(live) do
		local r = rows[i]
		if not r then
			r = Shy.Top.Make.Cell(box)
			rows[i] = r
		end
		local s = sample and SAMPLE[i]
		need = math.max(need, Dress(r, timer, s and s[2] or active[timer].label))
		if s then Draw(r, s[3], s[4]) end
		r.timer = timer
	end
	Lay()
	HUD.Update(box)
	Shy.Top.Apply()
end

-- One frame of the fade out. A bar that's done goes back into `rows` to be used again.
local function Fold()
	local now = GetTime()
	for r, f in pairs(folding) do
		local u = math.min(1, (now - f.at) / FOLD)
		r:SetAlpha(1 - u)
		if u >= 1 then
			folding[r] = nil
			r:Hide()
			rows[#rows + 1] = r
			HUD.Update(box)
			Shy.Top.Apply()   -- the tray may be empty now
		end
	end
end

local function Tick()
	Fold()
	for i, timer in ipairs(live) do
		local a, r = active[timer], rows[i]
		local progress = a and Plain(GetMirrorTimerProgress(timer))
		if progress and a.max and a.max > 0 then
			Draw(r, progress / a.max, progress / 1000, a.paused)
		end
	end
end

local function Safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and not failed then
		failed = tostring(err)
		geterrorhandler()(err)
	end
end

local function Start(timer, value, max, paused, label)
	timer = Plain(timer)
	if not timer or timer == "UNKNOWN" then return end
	active[timer] = { label = Plain(label), max = Plain(max), paused = Plain(paused) == 1 or Plain(paused) == true }
	if Tm.on then Arrange() end
end

local function Event(_, event, ...)
	if event == "MIRROR_TIMER_START" then
		local timer, value, max, _, paused, label = ...
		Start(timer, value, max, paused, label)
	elseif event == "MIRROR_TIMER_STOP" then
		local timer = Plain((...))
		if timer and active[timer] then
			active[timer] = nil
			if Tm.on then Arrange() end
		end
	elseif event == "MIRROR_TIMER_PAUSE" then
		local timer, paused = ...
		timer = Plain(timer)
		if timer and active[timer] then active[timer].paused = Plain(paused) == 1 or Plain(paused) == true end
	else
		wipe(active)
		for i = 1, 3 do
			local timer, value, max, _, paused, label = GetMirrorTimerInfo(i)
			Start(timer, value, max, paused, label)
		end
		if Tm.on then Arrange() end
	end
end

-- For tests.
function Tm.Live()
	local list = {}
	for i, timer in ipairs(live) do
		local r, a = rows[i], active[timer]
		list[#list + 1] = { timer = timer, label = a and a.label or r.name:GetText(), share = r.share, left = r.right:GetText(),
			paused = a and a.paused, row = r, sample = a == nil or nil }
	end
	return list
end

local function Build()
	if box then return end
	box = HUD.Create({
		id = "shyskin.timers", title = "Breath and fatigue",
		group = "trackers",
		width = WIDTH, height = ROW,
		point = { "TOP", "TOP", 0, -34 },
		shown = function() return Tm.on == true and (#live > 0 or next(folding) ~= nil) end,
		away = function() return Tm.on ~= true end,
		-- Called when Edit Mode opens or closes.
		sample = function()
			if Tm.on and box then Safe(Arrange) end
		end,
		-- The lowest order in the tray, so it's always first: nothing there is more urgent.
		top = { order = 7, sample = Tm.Sample, passing = true, wrap = true,
			empty = function() return #live == 0 and next(folding) == nil end },
	})
	box:EnableMouse(false)
	box:SetScript("OnUpdate", Shy.Clocked("timers: the bars, a frame", function() Safe(Tick) end))
	-- Shy.Top calls `lay` when the tray's width or place changes, or the look.
	tray = Shy.Top.Tray(box, { least = WIDTH, lay = function()
		if Tm.on then Safe(Lay) end
	end })
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "MIRROR_TIMER_START", "MIRROR_TIMER_STOP", "MIRROR_TIMER_PAUSE", "PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	Shy.Entered(events)
	events:SetScript("OnEvent", Shy.Clocked("timers: a timer started or stopped", function(...) Safe(Event, ...) end))
	Shy:On("SHY_THEME", function()
		if Tm.on and #live > 0 then Safe(Arrange) end
	end)
	Shy:On("SHY_ALARM", function()
		if Tm.on then Safe(Arrange) end
	end)
end

ns.Module({
	id = "timers",
	title = "Breath and fatigue",
	desc = "Your breath, fatigue and feign death bars show at the top of your screen.",
	group = "screen",
	words = "drowning timer",

	Ready = function()
		return MirrorTimerContainer ~= nil and MirrorTimerContainer.mirrorTimers ~= nil and Shy.Top ~= nil and Shy.Top.Make ~= nil
	end,

	Hook = function() Build() end,

	Paint = function(m, kit)
		for _, timer in ipairs(MirrorTimerContainer.mirrorTimers) do
			kit:HideRegions(timer)
			kit:Hide(timer.Text)
			kit:Hide(timer.StatusBar)
		end
		local was = Tm.on
		Tm.on = true
		if not was then Safe(Event, nil, "PLAYER_ENTERING_WORLD") end
	end,

	Clear = function(m)
		if m.on then return end
		Tm.on = false
		for _, r in ipairs(rows) do r:Hide() end
		wipe(live)
		if box then
			HUD.Update(box)
			if Shy.Top then Shy.Top.Apply() end
		end
	end,
})
