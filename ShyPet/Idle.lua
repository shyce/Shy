-- What the fox does by itself besides sitting, strolling and sleeping: it yawns, scratches, dances, runs around, chases its
-- tail. Life.lua picks one of these from Life.ACTS now and then. How often depends on its temper (Temper.lua).
--
-- Every loop repeats a random number of times, every clip runs a little faster or slower each time, and some acts lead on
-- to something else.

local _, ns = ...
local Body, Ground, Life, Temper = ns.Body, ns.Ground, ns.Life, ns.Temper
local Moves = Life.Moves
local life, plan = Moves.life, Moves.plan
local Rise, Down, LieDown = Moves.Rise, Moves.Down, Moves.LieDown
local GetTime, random, ipairs, max, min = GetTime, math.random, ipairs, math.max, math.min

-- LOOSE  how much a clip's speed varies, as a share of it      NAP    the chance that it sleeps after nodding off
-- STRETCH, DROWSY   after a yawn: the chances to stretch, and to lie down if it's sleepy          TWICE   that it sneezes again
-- TICKLE  that it sneezes after the butterfly      SPACE  the room it needs on each side for some acts, in fox heights
local C = { LOOSE = 0.10, NAP = 0.5, STRETCH = 0.35, DROWSY = 0.5, TWICE = 0.3, TICKLE = 0.35, SPACE = 0.6 }

-- The zoomies:
--   LEGS   how many times it runs somewhere, from and to       FAR    how far each time, from and to, in fox heights
--   HURRY, RUN   how much faster than usual it walks and runs       CROSS  the chance that a leg goes to another ledge
--   HOP    the chance of a hop between two legs                 COST   how much energy they take
local Z = { LEGS = { 4, 8 }, FAR = { 3, 9 }, HURRY = 2.2, RUN = 1.5, CROSS = 0.35, HOP = 0.2, COST = 0.2 }

local function Chance(share) return random() < share end

-- Adds a step at a slightly different speed each time. more: the step's other fields.
local function Play(clip, more)
	local step = more or {}
	step.clip, step.rate = clip, ns.CLIPS[clip].rate * (1 + C.LOOSE * (2 * random() - 1))
	Body.Add(step)
end

-- Plays `clip`In, then the loop from..to times, then `clip`In backwards.
local function Loop(clip, from, to)
	Play(clip .. "In")
	Play(clip, { times = random(from, to) })
	Play(clip .. "In", { back = true })
end

-- Plays a clip that goes to a pose, stays there for from..to seconds, and comes back.
local function Hold(clip, from, to)
	Play(clip, { hold = from + (to - from) * random() })
	Play(clip, { back = true })
end

-- A step's done() that adds what comes next, or nothing if a click, the menu or a fight has interrupted the act. For steps
-- that Body.Skip wouldn't drop from the queue, and for those that change life.pose: life.pose has to be right all along.
local function Unless(add)
	return function()
		if not life.wish and not life.combat then add() end
	end
end

-- Whether its ledge goes on for C.SPACE on both sides of it.
local function Room()
	local ledge, space = life.ledge, C.SPACE * Body.Tall()
	return ledge ~= nil and Body.x - ledge.x0 >= space and ledge.x1 - Body.x >= space
end

-- Walks to where there is room on both sides, on a short ledge to the middle.
local function ToRoom()
	local ledge, space = life.ledge, C.SPACE * Body.Tall()
	if not ledge or Room() then return end
	Rise()
	Moves.Plan(1.5)
	local x = ledge.x1 - ledge.x0 < 2 * space and (ledge.x0 + ledge.x1) / 2 or max(ledge.x0 + space, min(ledge.x1 - space, Body.x))
	Moves.Walk(x, true)
end

local function High() return life.ledge ~= nil and not life.ledge.floor and life.ledge.y > 0 end

-- From the bottom of the screen up onto something, if there is a way.
local function ToEdge()
	if High() then return end
	local ledges = Ground.Ledges(Body.Tall())
	local ledge = Ground.At(ledges, Body.x, Body.y)
	local way = ledge and Ground.Way(ledges, ledge, Body.x, Moves.Reaches())
	if not way then return end
	Rise()
	life.ledge = ledge
	Moves.Plan(1.5)
	Moves.Go(way)
end

local function Free() return not Moves.Staying() end

-- Each act: name     for the odds in Temper.lua
--           clips    the clips it needs, besides those Life.lua uses too
--           odds, gap   how likely it is beside the others, and the least seconds until it does it again
--           can      optional: whether it can here
--           trick    optional: its name in the menu's "Tricks"      ready   optional: adds the steps to a place with room first
--           go       adds the steps, from any pose but asleep, and leaves life.pose as it is after them
local ACTS = {}

ACTS[#ACTS + 1] = { name = "yawn", clips = { "yawn" }, odds = 1.0, gap = 120, go = function()
	Down()
	Play("yawn", { done = Unless(function()
		local r = random()
		if r < C.STRETCH then
			Rise()
			Play("stretch")
		elseif r < C.STRETCH + C.DROWSY and Temper.Is("sleepy") then
			LieDown()
		end
	end) })
end }

ACTS[#ACTS + 1] = { name = "sneeze", clips = { "sneeze" }, odds = 0.7, gap = 240, go = function()
	Down()
	Play("sneeze")
	if Chance(C.TWICE) then Play("sneeze") end
	Body.Add({ clip = "sit" })
end }

-- Sometimes the foot stays up for a moment, then it goes on.
ACTS[#ACTS + 1] = { name = "scratch", clips = { "scratchIn", "scratch" }, odds = 1.2, gap = 90, go = function()
	Down()
	Play("scratchIn")
	Play("scratch", { times = random(5, 9), hold = 0.3 + 0.5 * random() })
	if Chance(0.4) then Play("scratch", { times = random(3, 6), hold = 0.3 }) end
	Play("scratchIn", { back = true })
	Body.Add({ clip = "sit" })
end }

ACTS[#ACTS + 1] = { name = "groom", clips = { "groomIn", "groom" }, odds = 1.2, gap = 100, go = function()
	Down()
	Loop("groom", 2, 4)
end }

-- Falls asleep sitting up and wakes with a start, once or twice. Then it lies down, or stays up after all.
ACTS[#ACTS + 1] = { name = "nod", clips = { "nodOff", "nodUp" }, odds = 0.6, gap = 150, go = function()
	Down()
	local left = random(1, 2)
	local function Nod()
		left = left - 1
		Play("nodOff", { hold = 0.8 + 1.6 * random() })
		Play("nodUp", { done = Unless(function()
			Body.Add({ clip = "sit" })
			if left > 0 then return Nod() end
			if Chance(C.NAP) then LieDown() end
		end) })
	end
	Nod()
end }

ACTS[#ACTS + 1] = { name = "roll", clips = { "rollIn", "roll", "rollLook" }, odds = 0.9, gap = 120, trick = "Roll over", can = Room, ready = ToRoom,
	go = function()
	Down()
	Play("rollIn")
	Play("roll", { times = random(2, 4) })
	if Chance(0.7) then
		Play("rollLook", { hold = 0.4 + random() })
		Play("roll", { times = random(1, 3) })
	end
	Play("rollIn", { back = true })
end }

ACTS[#ACTS + 1] = { name = "butterfly", clips = { "butterflyIn", "butterfly", "sneeze" }, odds = 0.6, gap = 240, trick = "Butterfly",
	go = function()
	Down()
	Loop("butterfly", 2, 4)
	if Chance(C.TICKLE) then
		Play("sneeze")
	else
		Hold("tilt", 0.8, 1.8)
	end
end }

ACTS[#ACTS + 1] = { name = "dance", clips = { "danceIn", "dance" }, odds = 0.7, gap = 150, trick = "Dance", go = function()
	Rise()
	Loop("dance", 4, 9)
	Body.Add({ clip = "stand" })
end }

-- Looks down over the edge, so not at the bottom of the screen.
ACTS[#ACTS + 1] = { name = "peek", clips = { "peekIn", "peek" }, odds = 1.0, gap = 100, trick = "Peek over the edge", can = High, ready = ToEdge,
	go = function()
	Rise()
	Loop("peek", 2, 5)
	Body.Add({ clip = "stand" })
end }

-- Chases its tail, which it never gets. Sometimes it tries again.
local function Chase()
	Rise()
	for _ = 1, Chance(0.35) and 2 or 1 do
		Play("chaseIn")
		Play("chase", { times = random(2, 5) })
		Play("chaseOut")
	end
	Body.Add({ clip = "stand" })
end
ACTS[#ACTS + 1] = { name = "chase", clips = { "chaseIn", "chase", "chaseOut" }, odds = 0.8, gap = 150, trick = "Chase tail", can = Room,
	ready = ToRoom, go = Chase }

-- Stops and looks at something ahead or above, sometimes on the other side as well.
ACTS[#ACTS + 1] = { name = "look", clips = { "perk", "lookUp" }, odds = 0.7, gap = 40, go = function()
	Rise()
	Moves.Plan()
	Hold(Chance(0.5) and "perk" or "lookUp", 0.6, 1.8)
	if Chance(0.4) then
		Moves.Face(-plan.dir)
		Hold(Chance(0.7) and "perk" or "lookUp", 0.6, 1.8)
	end
	Body.Add({ clip = "stand" })
end }

-- Creeps up on something that isn't there and pounces on it.
ACTS[#ACTS + 1] = { name = "stalk", clips = { "stalkIn", "stalk", "pounce" }, odds = 0.6, gap = 120, can = function() return Free() and Room() end,
	go = function()
	local ledge = life.ledge
	Rise()
	Moves.Plan()
	-- `pounce` moves it forward, so to the side with more room.
	Moves.Face(ledge.x1 - Body.x > Body.x - ledge.x0 and 1 or -1)
	Play("stalkIn")
	Play("stalk", { times = random(2, 5) })
	Body.Add({ clip = "pounce", rest = true, start = function() life.going = true end, done = function() Moves.Settle(ledge) end })
	Hold("perk", 0.5, 1.2)
	Body.Add({ clip = "stand" })
end }

-- The zoomies: it wiggles, then runs to and fro as fast as it can, also over other ledges. While it has to stay in one place
-- it chases its tail instead.
local function Zoom()
	if not Free() then return Chase() end
	local tall = Body.Tall()
	local ledges = Ground.Ledges(tall)
	local ledge = Ground.At(ledges, Body.x, Body.y)
	if not ledge then return Moves.Drop(Body.x, Body.y) end
	Temper.Feed(-Z.COST)
	Rise()
	life.ledge = ledge
	Moves.Plan(Z.HURRY)
	plan.run = Z.RUN
	Play("stalkIn")
	Play("stalk", { times = 2 })
	Play("stalkIn", { back = true })
	for _ = 1, random(Z.LEGS[1], Z.LEGS[2]) do
		local on = plan.ledge
		local left, right = plan.x - on.x0, on.x1 - plan.x
		local short = max(left, right) < 1.5 * tall
		local way = (short or Chance(Z.CROSS)) and Ground.Way(ledges, on, plan.x, Moves.Reaches())
		if way then
			Moves.Go(way)
		elseif short then
			Body.Add({ clip = "joy" })
		else
			-- Back where it came from, unless that end is close.
			local dir = -plan.dir
			if (dir > 0 and right or left) < 1.5 * tall then dir = -dir end
			local far = min(dir > 0 and right or left, (Z.FAR[1] + (Z.FAR[2] - Z.FAR[1]) * random()) * tall)
			Moves.Walk(plan.x + dir * far)
			if Chance(Z.HOP) then Body.Add({ clip = "joy" }) end
		end
	end
	if Chance(0.5) then
		Moves.Joy(1)
	else
		Down()
		Play("pant", { times = random(5, 9) })
		Body.Add({ clip = "sit" })
	end
end
ACTS[#ACTS + 1] = { name = "zoomies", clips = { "stalkIn", "stalk", "runIn", "run", "runOut" }, odds = 0.8, gap = 100, trick = "Zoomies",
	can = Free, go = Zoom }

ACTS[#ACTS + 1] = { name = "joy", clips = {}, odds = 0.4, gap = 90, go = function() Moves.Joy(1) end }
ACTS[#ACTS + 1] = { name = "wave", clips = {}, odds = 0.4, gap = 150, go = Moves.Wave }
ACTS[#ACTS + 1] = { name = "huff", clips = {}, odds = 0.3, gap = 40, can = function() return Temper.Is("grumpy") end, go = Moves.Huff }

for _, act in ipairs(ACTS) do
	local again = 0   -- when it can be next
	table.insert(Life.ACTS, { name = act.name, odds = act.odds,
		able = function() return GetTime() >= again and (not act.can or act.can()) end,
		go = function()
			again = GetTime() + act.gap * (1 + random())
			act.go()
		end })
	if act.trick then table.insert(Life.TRICKS, { text = act.trick, go = act.go, ready = act.ready }) end
end

-- These begin and end in the same pose, so the queue still fits together without them.
for _, clip in ipairs({ "yawn", "sneeze", "scratch", "groom", "roll", "rollLook", "butterfly", "dance", "peek", "chase", "stalk" }) do
	Moves.SPARE[clip] = true
end
-- A click during any of them pets it, as soon as it stands or sits again.
for _, act in ipairs(ACTS) do
	for _, clip in ipairs(act.clips) do Life.SOON[clip] = true end
end
