-- The fox's temper: how much energy it has, and what it's in the mood for while nothing else is going on. Life.lua asks for
-- the current one each time it decides what to do. The moods of a fight are in Life.lua.
--
-- Energy goes from 1 to 0 while the fox is awake and back up while it sleeps. With little left it's sleepy. Otherwise a
-- temper is picked at random, more often a lively one with much energy, and lasts a few minutes. What you do changes it too.

local _, ns = ...
local GetTime, random = GetTime, math.random

local Temper = {}
ns.Temper = Temper

-- Each temper:
--   sit      seconds it sits, from and to, before it decides again
--   act      the chance that it does one of Life.ACTS then. Otherwise: stroll, doze   the chances to get up and to lie down
--   perch    the chance that it goes to another ledge when it gets up          run   the chance that it runs instead of walking
--   odds    by an act's name: how much likelier that act is than usual. 0: never
--   pick(e)  how likely the temper is with energy e. nil: only set by what happens
local TEMPERS = {
	playful = { sit = { 1.5, 5 }, act = 0.70, stroll = 0.65, doze = 0, perch = 0.55, run = 0.6, pick = function(e) return 3.5 * e end,
		odds = { zoomies = 4, dance = 2.5, roll = 2.5, chase = 3, stalk = 3, joy = 2, toy = 2, butterfly = 1.5, yawn = 0, nod = 0 } },
	curious = { sit = { 2, 7 }, act = 0.45, stroll = 0.75, doze = 0, perch = 0.85, run = 0.2, pick = function() return 1.6 end,
		odds = { peek = 5, look = 5, butterfly = 4, stalk = 2, sneeze = 1.5, yawn = 0.3, nod = 0 } },
	calm = { sit = { 5, 13 }, act = 0.50, stroll = 0.45, doze = 0.04, perch = 0.40, run = 0, pick = function(e) return 1.6 - e end,
		odds = { groom = 3, scratch = 2, look = 2, zoomies = 0.3, nod = 0.4 } },
	sleepy = { sit = { 3, 9 }, act = 0.50, stroll = 0.10, doze = 0.55, perch = 0.15, run = 0,
		odds = { yawn = 6, nod = 6, zoomies = 0, dance = 0, chase = 0, stalk = 0, joy = 0, wave = 0, toy = 0.2 } },
	cuddly = { sit = { 3, 9 }, act = 0.60, stroll = 0.25, doze = 0.05, perch = 0.20, run = 0.1,
		odds = { wave = 5, roll = 4, joy = 4, groom = 2, zoomies = 0.5, nod = 0 } },
	-- huff: turning its back to you
	grumpy = { sit = { 4, 9 }, act = 0.35, stroll = 0.45, doze = 0, perch = 0.60, run = 0,
		odds = { huff = 8, scratch = 2, yawn = 2, zoomies = 0, dance = 0, joy = 0, wave = 0, butterfly = 0, toy = 0.3 } },
}

-- Seconds: AWAKE, ASLEEP   for all of its energy to go and to come back          LASTS   a temper, from and to
-- TIRED: below this much energy it's sleepy
local E = { AWAKE = 900, ASLEEP = 60, LASTS = { 80, 200 }, TIRED = 0.15 }

local name, ends       -- the current temper, and until when
local energy, at = 0.8, nil   -- `at`: when energy was last worked out

-- Lets the time since the last call count. Call it before every decision.
function Temper.Pass(asleep)
	local now = GetTime()
	local dt = now - (at or now)
	at = now
	energy = math.max(0, math.min(1, energy + (asleep and dt / E.ASLEEP or -dt / E.AWAKE)))
end

-- Adds to its energy. Negative takes from it.
function Temper.Feed(share)
	energy = math.max(0, math.min(1, energy + share))
end

-- Changes its temper for some seconds. nil seconds: the usual time.
function Temper.Set(to, seconds)
	name, ends = to, GetTime() + (seconds or E.LASTS[1] + (E.LASTS[2] - E.LASTS[1]) * random())
end

-- A new one is picked with the next decision.
function Temper.Clear() name = nil end

function Temper.Is(which) return name == which end

local function Pick()
	if energy < E.TIRED then return Temper.Set("sleepy") end
	local sum, last = 0, name
	local function Odds(key, t)
		return t.pick and key ~= last and t.pick(energy) or 0
	end
	for key, t in pairs(TEMPERS) do sum = sum + Odds(key, t) end
	local r = random() * sum
	for key, t in pairs(TEMPERS) do
		r = r - Odds(key, t)
		if r <= 0 and Odds(key, t) > 0 then return Temper.Set(key) end
	end
	Temper.Set("calm")
end

-- The current temper: one of the tables above, and its name.
function Temper.Now()
	if not name or GetTime() >= ends or (energy < E.TIRED and name ~= "sleepy" and name ~= "grumpy") then Pick() end
	return TEMPERS[name], name
end

function Temper.Energy() return energy end
