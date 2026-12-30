-- Shy.Turns: spreads heavy work over several frames so the game doesn't stutter, say when a theme change repaints
-- every icon and button on the screen.
--
-- A job is fn(key). The same fn and key wait only once. While the current frame has time left, a job runs right away.
-- The others run in the next frames, by rank and then in the order they were added.
-- Each frame gets TURN ms. When more is waiting, it gets enough to finish in SWEEP frames, but never over MOST ms.
-- That pace stays until the queue is empty. So 120 ms of jobs takes about 30 frames, half a second at 60 fps.
-- In combat a job runs at once, except inside Gather: a theme change repaints everything, so its jobs are spread over
-- frames there too. Jobs still waiting when combat starts run before frames are locked.
--   Shy.Turns.Do(fn, key[, rank]) -> true if it waits, false if it has run
--   Shy.Turns.Seen(region, fn, key[, rank]) -> the same for work on a region. If the region is hidden, the job waits
--                          until it shows (Shy.WhenSeen).
--   Shy.Turns.Gather(fn, ...)   calls fn(...) and collects every job it adds. Then runs them by rank, so the most
--                          important come first even if they were added last.
--   Shy.Turns.Now(fn, key) -> true if the job was waiting; it has run now. Call it before reading a job's result.
--   Shy.Turns.Drop(fn, key)     removes a waiting job
--   Shy.Turns.All()             runs every waiting job now
--   Shy.Turns.Waiting() -> how many jobs wait
--   Shy.Turns.Room() -> false when this frame's time is used up. A long job can check it, stop part way, and add itself
--                          again with Do. Always true in combat.
--   Shy.Turns.RANK = { first, piece, late }   first: windows, and anything that makes text readable; piece (the
--                          default): icons and buttons; late: decoration
-- An error in one job doesn't stop the others.

local Shy = Shy

local Turns = {}
Shy.Turns = Turns

Turns.TURN = 3      -- ms of jobs per frame
Turns.MOST = 4      -- the most ms per frame, when a lot is waiting
Turns.SWEEP = 30    -- frames to finish a full queue in
Turns.RANK = { first = 1, piece = 2, late = 3 }
local RANKS = 3
local EASE = 0.2    -- weight of the newest job in the average job time

local waits = setmetatable({}, { __mode = "k" })   -- fn -> key -> true while the job waits
-- One queue per rank. Jobs are at fns[i], keys[i] and regions[i] (false if none), for i from first to last.
local queues = {}
for rank = 1, RANKS do queues[rank] = { fns = {}, keys = {}, regions = {}, first = 1, last = 0 } end
-- at: GetTime() of the frame that `spent` and `budget` (ms) are for. per: the average ms of a job, over `timed` jobs.
-- running: a job is running since `from`; jobs it calls count as part of it. gathering: how many Gather calls are
-- open. planned: Serve will run next frame. sweep: the pace, in ms per frame, that the current queue needs.
local turn = { at = nil, spent = 0, budget = Turns.TURN, per = 0, running = false, from = 0, gathering = 0, waiting = 0,
	planned = false, sweep = 0, timed = 0 }

-- This frame's ms. turn.sweep only goes up until the queue is empty, or the pace would drop as jobs finish.
local function Budget()
	local want = turn.waiting * turn.per / Turns.SWEEP
	if want > turn.sweep then turn.sweep = want end
	want = turn.sweep
	if want < Turns.TURN then return Turns.TURN end
	if want > Turns.MOST then return Turns.MOST end
	return want
end

-- Whether this frame has time left, counting the running job's time so far.
local function Room()
	local now = GetTime()
	if now ~= turn.at then
		turn.at, turn.spent, turn.budget = now, 0, Budget()
	elseif turn.waiting > 0 then
		-- Jobs added or timed since the frame began can raise it.
		local budget = Budget()
		if budget > turn.budget then turn.budget = budget end
	end
	local spent = turn.spent
	if turn.running then spent = spent + debugprofilestop() - turn.from end
	return spent < turn.budget
end

local function Run(fn, key)
	if turn.running then
		local ok, err = pcall(fn, key)
		if not ok then geterrorhandler()(err) end
		return
	end
	turn.running = true
	local from = debugprofilestop()
	turn.from = from
	local ok, err = pcall(fn, key)
	local took = debugprofilestop() - from
	turn.running = false
	turn.spent = turn.spent + took
	-- A plain average for the first few jobs, so the pace is right from the start.
	turn.timed = turn.timed + 1
	turn.per = turn.per + (took - turn.per) * math.max(EASE, 1 / turn.timed)
	if not ok then geterrorhandler()(err) end
end

local Serve
local function Plan()
	if turn.planned then return end
	turn.planned = true
	C_Timer.After(0, Serve)
end

local function Wait(fn, key, region, rank)
	local set = waits[fn]
	if not set then
		set = setmetatable({}, { __mode = "k" })
		waits[fn] = set
	end
	if set[key] then return end
	set[key] = true
	turn.waiting = turn.waiting + 1
	rank = rank and rank >= 1 and rank <= RANKS and rank or Turns.RANK.piece
	local q = queues[rank]
	local i = q.last + 1
	q.last = i
	q.fns[i], q.keys[i], q.regions[i] = fn, key, region or false
	if turn.gathering == 0 then Plan() end
end

-- Marks a job as no longer waiting. False if it wasn't. Its queue entry stays, and Next skips it.
local function Take(fn, key)
	local set = waits[fn]
	if not (set and set[key]) then return false end
	set[key] = nil
	turn.waiting = turn.waiting - 1
	if turn.waiting == 0 then turn.sweep = 0 end
	return true
end

-- Takes the next job off the queues: fn, key, region. nil if there are none.
local function Next()
	for rank = 1, RANKS do
		local q = queues[rank]
		while q.first <= q.last do
			local i = q.first
			local fn, key, region = q.fns[i], q.keys[i], q.regions[i]
			q.fns[i], q.keys[i], q.regions[i] = nil, nil, nil
			q.first = i + 1
			if Take(fn, key) then return fn, key, region end
		end
		q.first, q.last = 1, 0
	end
end

-- The region may have been hidden, or closed to addons (Shy.Sealed), since the job was added.
local function Serve1(fn, key, region)
	if region and Shy.WhenSeen(region, key, fn) then return end
	Run(fn, key)
end

-- Runs jobs while there's time, or every job with `all`. Plans the next frame if any are left.
local function Drain(all)
	while turn.waiting > 0 and (all or Room()) do
		local fn, key, region = Next()
		if not fn then break end
		Serve1(fn, key, region)
	end
	if turn.waiting > 0 then Plan() end
end

Serve = Shy.Clocked("turns: jobs served in later frames", function()
	turn.planned = false
	Drain(false)
end)

-- Timed separately, so the monitor shows these jobs apart from the function that added them.
local Gathered = Shy.Clocked("turns: jobs served as gathered", function()
	Drain(false)
end)

-- Jobs can touch protected frames. This event is the last moment before those are locked.
local fight = CreateFrame("Frame")
fight:RegisterEvent("PLAYER_REGEN_DISABLED")
fight:SetScript("OnEvent", Shy.Clocked("turns: jobs served as a fight starts", function()
	if turn.waiting > 0 then Drain(true) end
end))

-- Whether a new job should run right away.
local function Now()
	return turn.gathering == 0 and (InCombatLockdown() or Room())
end

function Turns.Do(fn, key, rank)
	if Now() then
		Take(fn, key)
		Run(fn, key)
		return false
	end
	Wait(fn, key, nil, rank)
	return true
end

function Turns.Seen(region, fn, key, rank)
	if Shy.WhenSeen(region, key, fn) then
		Take(fn, key)
		return true
	end
	if Now() then
		Take(fn, key)
		Run(fn, key)
		return false
	end
	Wait(fn, key, region, rank)
	return true
end

function Turns.Gather(fn, ...)
	turn.gathering = turn.gathering + 1
	local ok, err = pcall(fn, ...)
	turn.gathering = turn.gathering - 1
	if turn.gathering == 0 then Gathered() end
	if not ok then error(err, 0) end
end

function Turns.Now(fn, key)
	if not Take(fn, key) then return false end
	Run(fn, key)
	return true
end

function Turns.Drop(fn, key)
	Take(fn, key)
end

function Turns.All()
	Drain(true)
end

function Turns.Waiting()
	return turn.waiting
end

function Turns.Room()
	return InCombatLockdown() or (turn.gathering == 0 and Room())
end
