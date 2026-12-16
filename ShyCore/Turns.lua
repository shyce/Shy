-- Shy.Turns: work that a change asks of what you can see, served over a few frames so no frame stalls. A theme
-- change dresses every icon, button and word on the screen: done in one frame it is a hitch, done in turns the new
-- look sweeps in over a few frames, what ranks first first.
--
-- A job is a function and a key: fn(key). Asked again while it waits, it still runs once. A job asked for while the
-- frame's turn has time left runs at once, so a small change is done in the frame it is asked; the rest wait and are
-- served in the next frames, lower rank first, then in the order asked.
-- A turn is TURN ms of jobs a frame, more while much waits: what waits is spread over SWEEP frames at the most, up
-- to MOST ms a frame. The pace a sweep reaches is kept until nothing waits, so up to MOST x SWEEP ms of jobs (120) is
-- over in SWEEP frames or one more (about 0.2 s at 60 fps). The next job after it gets TURN again.
-- Nothing waits into a fight: jobs asked during one run at once, as they always did, and whatever waits as a fight
-- starts is served then, before the game locks its frames (PLAYER_REGEN_DISABLED).
--   Shy.Turns.Do(fn, key[, rank]) -> true when it waits; false: it ran now
--   Shy.Turns.Seen(region, fn, key[, rank]) -> true when it waits: as Do, for a job on a region. Out of sight it waits
--                          for the region to show (Shy.WhenSeen); in sight it is a job in turns, and when its turn
--                          comes it is asked of Shy.WhenSeen again (it may have gone out of sight, or be shut to us
--                          while the game keeps auras secret)
--   Shy.Turns.Gather(fn, ...)   fn(...), every job asked inside it waiting; then served at once by rank while the
--                          turn has time (a theme change: every listener's jobs gathered, the first rank first)
--   Shy.Turns.Now(fn, key) -> true when the job waited and ran now (whoever must read what it does)
--   Shy.Turns.Drop(fn, key)     a job that waits let go
--   Shy.Turns.All()             every job that waits, run now
--   Shy.Turns.Waiting() -> how many jobs wait
--   Shy.Turns.Room() -> true while this frame's turn has time left (the job running counted), and always in a fight:
--                          a long job does a part, asks this, and asks to be run again (Do) when it is false
--   Shy.Turns.RANK = { first, piece, late }   first: what you work in and what decides whether words read (a
--                          window's dress, the words' shadows); piece: what stands on the screen (icons, buttons);
--                          late: what nobody reads by (a light's sheen)
-- A job runs under pcall: one that fails is told to the error handler and the rest go on. A job must not need the
-- frame it was asked in: anything that reads what it does asks Now first.

local Shy = Shy

local Turns = {}
Shy.Turns = Turns

Turns.TURN = 4      -- ms of jobs a frame while little waits
Turns.MOST = 10     -- ms of jobs a frame at the most
Turns.SWEEP = 12    -- frames what waits is spread over, at most (while MOST allows)
Turns.RANK = { first = 1, piece = 2, late = 3 }
local RANKS = 3
local EASE = 0.2    -- how far a job's measured time moves the running mean

local waits = setmetatable({}, { __mode = "k" })   -- fn -> key -> true while the job waits
-- One queue a rank, filled in place: fns[i], keys[i] and regions[i] (false for none) from first to last.
local queues = {}
for rank = 1, RANKS do queues[rank] = { fns = {}, keys = {}, regions = {}, first = 1, last = 0 } end
-- at: the frame (GetTime) the turn is of; spent and budget: ms of it; per: a job's mean ms; running: a job runs (a job
-- asked inside it is timed with it, once).
local turn = { at = nil, spent = 0, budget = Turns.TURN, per = 0, running = false, from = 0, gathering = 0, waiting = 0,
	planned = false, sweep = 0, timed = 0 }

-- This frame's turn: TURN ms, or what waits spread over SWEEP frames, up to MOST. The largest asked since the queue
-- was last empty is kept (turn.sweep): a sweep keeps its pace to its end instead of slowing as the queue empties.
local function Budget()
	local want = turn.waiting * turn.per / Turns.SWEEP
	if want > turn.sweep then turn.sweep = want end
	want = turn.sweep
	if want < Turns.TURN then return Turns.TURN end
	if want > Turns.MOST then return Turns.MOST end
	return want
end

-- Time left in this frame's turn (the job running now counted as far as it has gone).
local function Room()
	local now = GetTime()
	if now ~= turn.at then
		turn.at, turn.spent, turn.budget = now, 0, Budget()
	elseif turn.waiting > 0 then
		-- (Jobs measured or asked since the frame began may want a larger turn: the sweep's pace learned as it goes.)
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
	-- (The first jobs of the session make a plain mean: the first sweep knows its pace after one job.)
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

-- Taken off its wait: true when it was waiting.
local function Take(fn, key)
	local set = waits[fn]
	if not (set and set[key]) then return false end
	set[key] = nil
	turn.waiting = turn.waiting - 1
	-- (The queue empty: the sweep is over, the next job gets TURN again.)
	if turn.waiting == 0 then turn.sweep = 0 end
	return true
end

-- The next job of the first rank that has one, taken off the queue: fn, key, region; nil when none waits.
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

-- A job's turn: one on a region asked of Shy.WhenSeen again first.
local function Serve1(fn, key, region)
	if region and Shy.WhenSeen(region, key, fn) then return end
	Run(fn, key)
end

-- Jobs while the turn has time (every job with `all`); the next frame planned while any wait.
-- (Jobs gathered this frame count toward its turn: Room raises it as they wait.)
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

-- What a gathering asked for, served as it ends (timed apart from whoever gathered: the monitor tells a theme
-- change's listeners from the jobs they handed over).
local Gathered = Shy.Clocked("turns: jobs served as gathered", function()
	Drain(InCombatLockdown())
end)

-- A fight starts: nothing waits into it (a job may touch a frame the game locks in a fight).
local fight = CreateFrame("Frame")
fight:RegisterEvent("PLAYER_REGEN_DISABLED")
fight:SetScript("OnEvent", Shy.Clocked("turns: jobs served as a fight starts", function()
	if turn.waiting > 0 then Drain(true) end
end))

-- Run now rather than wait: in a fight (as such jobs always ran), or while the turn has time.
local function Now()
	return InCombatLockdown() or (turn.gathering == 0 and Room())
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
