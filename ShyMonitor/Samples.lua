-- What the window reads, sampled while it is open: the game's profiler, the heap, each addon's memory
-- and errors. Every ring is made once and never grows; closed, nothing here runs.
--
--   S.names                 the loaded Shy addons, in the game's order (S.Names() reads them again)
--   S.by[name]              { data, share, now, avg, peak, over5, over10, over50, over100, inUse, errors,
--                             msRing, memRing }: the profiler's numbers, memory in use (KB), the last two
--                             minutes of its time a second apart and its memory walk by walk; `data` for an
--                             addon that is only data (a world's ground), which the profiler never times
--   S.frame.game / .addons  the game's and all addons' ms a frame, a second apart, two minutes
--   S.heap                  the heap in KB, a second apart, ten minutes
--   S.game, S.all, S.heapNow, S.top (the costliest addons of all, S.topShare beside it), S.off (the
--                           profiler is off), S.errorsFresh, S.errorsTotal
--   S.Fast(now[, only])     a beat: what moves (each addon's time now and its share, the heap), the rings
--                           once a second, and a few addons' average and worst frame, each in its turn;
--                           only: the one addon a view shows, the rest read with the rings
--   S.Slow(now)             every few beats: the errors, and the costliest addons when they are due
--   S.Tick(now)             all of it at once, the slow frames counted too: opening, a click, Copy
--   S.Counts(name)          one addon's slow frames (over5 ... over100), for the view that shows them
--   S.MemoryDue(now)        the walk of every addon's memory is due;  S.Walk(now) makes it
--   S.Walked(now)           reads each addon's memory after a walk someone else made
--   S.Mark(label)           a moment while the window is open (combat, loot), seconds since Reset
--   S.marks                   { t, label }, for Copy's timeline
--   S.Reset()               the rings emptied

local _, ns = ...
local S = {}
ns.Samples = S
local Ring = ns.Ring
local ceil = math.ceil

-- Seconds between UpdateAddOnMemoryUsage: it walks every addon's memory, some 45 ms of one frame with the family
-- loaded, a hitch of the window's own making that the profiler then charges to whoever's frame it ran in (it is
-- kept out of the hitches written down, Shy.Excuse, and out of fights). The costliest addons are listed every
-- TOP_EVERY.
local MEMORY_EVERY, TOP_EVERY = 60, 5
local TOP = 8            -- the costliest addons of all, listed
local ROUND = 4          -- beats in which every addon's average and worst frame are read once

S.frame = { game = Ring.New(120), addons = Ring.New(120) }
S.heap = Ring.New(600)
S.by = {}
S.names = {}
S.top = {}
S.topShare = {}
S.game, S.all, S.heapNow = 0, 0, 0
S.errorsFresh, S.errorsTotal = 0, 0
S.off = false
S.marks = {}
local lastSecond, lastMemory, lastTop = 0, 0, 0
local turn = 0

function S.Mark(label)
	S.marks[#S.marks + 1] = { t = GetTime() - Shy.ClocksSince(), label = label }
end

-- An addon that is only data (a world's ground): registered nothing, clocks nothing, counts nothing.
-- (Every addon that did, read in one pass.)
local registered = {}
local function Registered()
	for name in pairs(registered) do registered[name] = nil end
	for _, addon in ipairs(Shy.order) do registered[addon.name] = true end
	for _, clock in pairs(Shy.Clocks()) do registered[clock.addon] = true end
	for _, set in ipairs(Shy.CounterSets()) do registered[set.addon] = true end
	for _, cache in ipairs(Shy.Memory.Caches()) do registered[cache.addon] = true end
end

function S.Names()
	Registered()
	for i = #S.names, 1, -1 do S.names[i] = nil end
	for index = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(index)
		if name and name:find("^Shy") and C_AddOns.IsAddOnLoaded(name) then
			S.names[#S.names + 1] = name
			local a = S.by[name]
			if not a then
				a = { share = 0, now = 0, avg = 0, peak = 0, over5 = 0, over10 = 0, over50 = 0, over100 = 0,
					inUse = 0, errors = 0, msRing = Ring.New(120), memRing = Ring.New(120) }
				S.by[name] = a
			end
			a.data = not registered[name]
		end
	end
end

-- What moves: the game's frame, and each addon's time now and its share of it (`only`: that addon's
-- alone). A call an addon, and nothing allocated: every value lands in a field that exists.
local function Moving(only)
	local P, M = C_AddOnProfiler, Enum.AddOnProfilerMetric
	if not (P and P.IsEnabled()) then
		S.off = true
		return
	end
	S.off = false
	local recent, Get, by = M.RecentAverageTime, P.GetAddOnMetric, S.by
	local app, all = P.GetApplicationMetric(recent), P.GetOverallMetric(recent)
	S.game, S.all = app, all
	local rest = app - all
	if only then
		local a = by[only]
		if a and not a.data then
			local own = Get(only, recent)
			local whole = rest + own
			a.now = own
			a.share = whole > 0 and own / whole * 100 or 0
		end
		return
	end
	for _, name in ipairs(S.names) do
		local a = by[name]
		if not a.data then
			local own = Get(name, recent)
			local whole = rest + own
			a.now = own
			a.share = whole > 0 and own / whole * 100 or 0
		end
	end
end

-- What hardly moves: the average since login and the worst frame.
local function Seldom(name, a)
	local P, M = C_AddOnProfiler, Enum.AddOnProfilerMetric
	a.avg = P.GetAddOnMetric(name, M.SessionAverageTime)
	a.peak = P.GetAddOnMetric(name, M.PeakTime)
end

-- A few addons a beat, each in its turn: all of them once in ROUND beats.
local function Turn()
	local names = S.names
	local n = #names
	for _ = 1, ceil(n / ROUND) do
		turn = turn % n + 1
		local name = names[turn]
		local a = S.by[name]
		if not a.data then Seldom(name, a) end
	end
end

function S.Counts(name)
	local a = S.by[name]
	if not a or a.data or S.off then return end
	local P, M = C_AddOnProfiler, Enum.AddOnProfilerMetric
	a.over5 = P.GetAddOnMetric(name, M.CountTimeOver5Ms)
	a.over10 = P.GetAddOnMetric(name, M.CountTimeOver10Ms)
	a.over50 = P.GetAddOnMetric(name, M.CountTimeOver50Ms)
	a.over100 = P.GetAddOnMetric(name, M.CountTimeOver100Ms)
end

-- Memory in use, by addon: the game's walk of every addon, so seldom, and never on the refresh's own clock.
function S.MemoryDue(now)
	return now - lastMemory >= MEMORY_EVERY and not InCombatLockdown()
end
function S.Walked(now)
	lastMemory = now
	for _, name in ipairs(S.names) do
		local a = S.by[name]
		a.inUse = GetAddOnMemoryUsage(name)
		a.memRing:Push(a.inUse)
	end
end
function S.Walk(now)
	-- (The window's own doing: not written down among the game's hitches.)
	if Shy.Excuse then Shy.Excuse() end
	UpdateAddOnMemoryUsage()
	S.Walked(now)
end

-- The share of the frame an addon takes, as the game's addon list counts it: its time against the game's
-- own with every other addon's taken out.
function S.Share(name)
	local P, M = C_AddOnProfiler, Enum.AddOnProfilerMetric
	local own = P.GetAddOnMetric(name, M.RecentAverageTime)
	local whole = S.game - S.all + own
	return whole > 0 and own / whole * 100 or 0
end

-- The costliest addons of all: a list the game makes new each time, so every few seconds, each with its
-- share as it stood then.
local function Top(now)
	lastTop = now
	if S.off then return end
	S.top = C_AddOnProfiler.GetTopKAddOnsForMetric(Enum.AddOnProfilerMetric.RecentAverageTime, TOP) or S.top
	local share = S.topShare
	for i = #share, 1, -1 do share[i] = nil end
	for i, result in ipairs(S.top) do share[i] = S.Share(result.addOnName) end
end

-- Errors by addon, from the bag.
local function Errors()
	for _, name in ipairs(S.names) do S.by[name].errors = 0 end
	S.errorsFresh, S.errorsTotal = 0, 0
	local E = Shy.Errors
	if not E then return end
	for _, entry in ipairs(E.List()) do
		S.errorsTotal = S.errorsTotal + 1
		local a = entry.addon and S.by[entry.addon]
		if a then a.errors = a.errors + 1 end
	end
	S.errorsFresh = E.Fresh()
end

local function Rings(now)
	S.heapNow = collectgarbage("count")
	if now - lastSecond < 1 then return end
	lastSecond = now
	S.frame.game:Push(S.game)
	S.frame.addons:Push(S.all)
	S.heap:Push(S.heapNow)
	for _, name in ipairs(S.names) do
		local a = S.by[name]
		a.msRing:Push(a.now)
	end
end

-- (only: the one addon the view shows. The rest are read when the rings are due, once a second.)
function S.Fast(now, only)
	Moving(now - lastSecond < 1 and only or nil)
	if not S.off then
		local a = only and S.by[only]
		if a then
			if not a.data then Seldom(only, a) end
		elseif not only and #S.names > 0 then
			Turn()
		end
	end
	Rings(now)
end

function S.Slow(now)
	if now - lastTop >= TOP_EVERY then Top(now) end
	Errors()
end

function S.Tick(now)
	Moving()
	if not S.off then
		for _, name in ipairs(S.names) do
			local a = S.by[name]
			if not a.data then
				Seldom(name, a)
				S.Counts(name)
			end
		end
	end
	Rings(now)
	Top(now)
	Errors()
end

function S.Reset()
	S.frame.game:Clear()
	S.frame.addons:Clear()
	S.heap:Clear()
	for _, a in pairs(S.by) do
		a.msRing:Clear()
		a.memRing:Clear()
	end
	for i = #S.marks, 1, -1 do S.marks[i] = nil end
	lastSecond, lastMemory, lastTop = 0, 0, 0
end
