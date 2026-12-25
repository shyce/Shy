-- Tracks your dungeon run: which bosses are dead, which is next, and the time.
--
-- A run starts when you enter a dungeon. It's saved account-wide (T.db.run), so a reload or corpse run continues it.
-- A new one starts when you walk in after the last boss died, after IDLE seconds, or after a reset. You only hear about
-- a reset you did yourself. For the rest, the "copy" number in a creature's GUID shows that it's another instance.
--
-- A wing is one dungeon of an instance that holds several, like Scarlet Monastery. `boss` is an index in J.Book.
--   Run.Of(map)             { map, name, copy, began, last, kills = { [boss] = seconds in }, ended } or nil.
--                           last: when you last entered or killed a boss
--   Run.Killed(map, boss)
--   Run.Next(map)           the next living boss, or nil. Also nil while your wing isn't known
--   Run.Wing(map)           from the room you're in, else from the last boss killed. nil if neither says
--   Run.Bosses(map)         the bosses of your wing (or of the whole instance), in the order you meet them
--   Run.Clock(map)          seconds so far, or the total once it has ended
--   Run.Time(seconds)       "12:34" or "1:02:03"
--   Run.History(map)        finished and abandoned runs, newest first: { { map, at, took, killed, of } }
--   Run.Best(map)           seconds of the fastest full clear, or nil
--   Run.Kill(map, boss)     records a kill. Win events call it, and DungeonSeen.lua when you loot the boss
-- Fires SHY_MAPS_RUN (map) when a run starts or ends and when a boss dies.

local ADDON, ns = ...
local T = ns.T

local Run = {}
ns.DungeonRun = Run

local IDLE = 2 * 3600        -- seconds without a kill or an entry before a run is over
local KEPT = 60              -- most saved runs, all dungeons together

local function Book(map)
	return map and ns.Dungeons and ns.Dungeons.Book(map) or nil
end

function Run.Of(map)
	local run = T.db and T.db.run
	if run and run.map == map and (run.ended or time() - run.last <= IDLE) then return run end
	return nil
end

function Run.Killed(map, boss)
	local run = Run.Of(map)
	return run ~= nil and run.kills[boss] ~= nil
end

local function Floors()
	return ns.Journal and ns.Journal.Floors or nil
end

-- The wing of the last boss killed, or nil.
local function LastWing(floors, run)
	local last, at
	for boss, when in pairs(run.kills) do
		if not at or when > at then last, at = boss, when end
	end
	return last and floors.WingOf(run.map, last) or nil
end

function Run.Wing(map)
	local floors = Floors()
	local wings = floors and floors.Wings(map)
	if not wings then return nil end
	local all = floors.Of(map)
	local room = ns.Journal.Room and ns.Journal.Room(map)
	local floor = room and floors.RoomFloor(map, room)
	if floor and all[floor].wing then return all[floor].wing end
	local run = Run.Of(map)
	return run and LastWing(floors, run) or nil
end

function Run.Bosses(map)
	local book = Book(map)
	local floors = Floors()
	local wings = book and floors and floors.Wings(map)
	local wing = wings and Run.Wing(map)
	local J = ns.Dungeons
	local out = {}
	if wing then
		for _, index in ipairs(wings[wing].bosses) do out[#out + 1] = index end
		table.sort(out, function(a, b) return J.Step(map, a) < J.Step(map, b) end)
		return out
	end
	for step, index in ipairs(book and J.Order(map) or {}) do out[step] = index end
	return out
end

function Run.Next(map)
	local run, book = Run.Of(map), Book(map)
	if not (run and book) or run.ended then return nil end
	local floors = Floors()
	if floors and floors.Wings(map) and not Run.Wing(map) then return nil end
	for _, index in ipairs(Run.Bosses(map)) do
		if not run.kills[index] then return index end
	end
	return nil
end

function Run.Clock(map)
	local run = Run.Of(map)
	if not run then return nil end
	return (run.ended and run.last or time()) - run.began
end

function Run.Time(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	if seconds >= 3600 then
		return ("%d:%02d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
	end
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

function Run.History(map)
	local out = {}
	for _, kept in ipairs(T.db and T.db.runs or {}) do
		if kept.map == map then out[#out + 1] = kept end
	end
	return out
end

function Run.Best(map)
	local best
	for _, kept in ipairs(Run.History(map)) do
		if kept.killed >= kept.of and (not best or kept.took < best) then best = kept.took end
	end
	return best
end

-- Adds a run to the history, unless nothing died in it.
local function Keep(run)
	local killed = 0
	for _ in pairs(run.kills) do killed = killed + 1 end
	local book = Book(run.map)
	if killed == 0 or not book then return end
	-- Not Run.Bosses: it goes by the room you're in now, and an abandoned run may be saved from another wing.
	local floors = Floors()
	local wings = floors and floors.Wings(run.map)
	local wing = wings and LastWing(floors, run)
	table.insert(T.db.runs, 1, { map = run.map, at = run.began, took = run.last - run.began, killed = killed,
		of = #(wing and wings[wing] or book).bosses })
	for i = #T.db.runs, KEPT + 1, -1 do T.db.runs[i] = nil end
end

-- Since you last entered. sure: the copy is known, so stop looking. came: when you entered. before: the run's `last`
-- until then, restored if this turns out to be another copy.
local visit = { sure = false }

-- name: the instance's name, which the reset message is matched against. copy: nil until a creature is seen.
-- began: defaults to now.
local function Begin(map, name, copy, began)
	local old = T.db.run
	-- Ended runs are already in the history.
	if old and not old.ended then Keep(old) end
	local now = time()
	T.db.run = { map = map, name = name, copy = copy, began = began or now, last = now, kills = {} }
	visit.sure, visit.came, visit.before = copy ~= nil, now, nil
	Shy:Fire("SHY_MAPS_RUN", map)
end

-- Returns the map and name of the dungeon you're in, or nil if the journal has no data for it.
local function Here()
	local name, kind, _, _, _, _, _, map = GetInstanceInfo()
	if (kind == "party" or kind == "raid") and Book(map) then return map, name end
	return nil
end

function Run.Kill(map, boss)
	local book = Book(map)
	if not (T.db and book and book.bosses[boss]) then return end
	local run = T.db.run
	-- One kill can be reported three times: ENCOUNTER_END, BOSS_KILL and the loot. After the last boss, the later ones
	-- mustn't start a new run.
	if run and run.map == map and run.ended and run.kills[boss] then return end
	if not run or run.map ~= map or run.ended or time() - run.last > IDLE then
		local here, name = Here()
		Begin(map, here == map and name or nil)
		run = T.db.run
	end
	if run.kills[boss] then return end
	local now = time()
	run.kills[boss], run.last = now - run.began, now
	local left = false
	for _, index in ipairs(Run.Bosses(map)) do
		if not run.kills[index] then left = true end
	end
	if not left then
		run.ended = true
		Keep(run)
	end
	Shy:Fire("SHY_MAPS_RUN", map)
end

-- Reads the copy from a creature's GUID: Creature-0-server-map-copy-creature-spawn. Returns nil for anything else,
-- another map, or a secret GUID.
local function Copy(unit, map)
	local guid = UnitGUID(unit)
	if not guid or issecretvalue(guid) then return nil end
	local kind, at, copy = guid:match("^(%a+)%-%d+%-%d+%-(%d+)%-(%d+)%-")
	if (kind ~= "Creature" and kind ~= "Vehicle") or tonumber(at) ~= map then return nil end
	return copy
end

-- These events fire often, so they're registered only until the copy is known.
local looking = CreateFrame("Frame")
local LOOK = { "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }
local function Watch(on)
	for _, event in ipairs(LOOK) do
		if on then looking:RegisterEvent(event) else looking:UnregisterEvent(event) end
	end
end

-- Same copy: the run continues. Another copy: the old run is saved as you left it, and a new one starts from when
-- you entered.
local function Seen(unit)
	local run, map, name = T.db and T.db.run, Here()
	if not (run and map and run.map == map) or run.ended or visit.sure then return Watch(false) end
	local copy = Copy(unit, map)
	if not copy then return end
	Watch(false)
	if run.copy and run.copy ~= copy then
		if visit.before then run.last = visit.before end
		Begin(map, name, copy, visit.came)
		return
	end
	run.copy, run.name, visit.sure, visit.before = copy, run.name or name, true, nil
end
looking:SetScript("OnEvent", function(_, event, unit)
	local ok, err = pcall(Seen, event == "PLAYER_TARGET_CHANGED" and "target" or event == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or unit)
	if not ok then geterrorhandler()(err) end
end)

-- After a loading screen, login or reload. An unfinished run continues until Seen finds another copy.
-- resumed: it was a login or reload, so you were already inside. A finished run then stays as it is.
local function Entered(resumed)
	if not T.db then return end
	local map, name = Here()
	if not map then return Watch(false) end
	local run = T.db.run
	if resumed and run and run.map == map and run.ended then return Watch(false) end
	if not run or run.map ~= map or run.ended or time() - run.last > IDLE then
		Begin(map, name)
	else
		visit.sure, visit.came, visit.before = false, time(), run.last
		run.last = visit.came
	end
	Watch(not visit.sure)
end

-- Ends the run on "<dungeon> has been reset.", which only the player who reset it gets.
local function Reset(message)
	local run = T.db and T.db.run
	if not run or run.ended or not run.name or not message or issecretvalue(message) then return end
	if message ~= INSTANCE_RESET_SUCCESS:format(run.name) then return end
	Keep(run)
	T.db.run = false
	Shy:Fire("SHY_MAPS_RUN", run.map)
end

local function Won(encounter)
	if not T.db or encounter == nil or issecretvalue(encounter) then return end
	local map = Here()
	local book = Book(map)
	for index, boss in ipairs(book and book.bosses or {}) do
		if boss.encounter == encounter then
			Run.Kill(map, index)
			return
		end
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(events)
events:RegisterEvent("ENCOUNTER_END")
events:RegisterEvent("BOSS_KILL")
events:RegisterEvent("CHAT_MSG_SYSTEM")
events:SetScript("OnEvent", function(_, event, a, b, _, _, success)
	local ok, err
	if event == "PLAYER_ENTERING_WORLD" then
		-- a: login, b: reload.
		ok, err = pcall(Entered, a or b)
	elseif event == "CHAT_MSG_SYSTEM" then
		ok, err = pcall(Reset, a)
	elseif event == "BOSS_KILL" then
		ok, err = pcall(Won, a)
	elseif success ~= nil and not issecretvalue(success) and success == 1 then
		ok, err = pcall(Won, a)
	else
		ok = true
	end
	if not ok then geterrorhandler()(err) end
end)
Run.events = events   -- for tests
