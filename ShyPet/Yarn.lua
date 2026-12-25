-- The ball of yarn (see Toys.lua): the thread it leaves behind, and what happens when you take it from the fox.
--
-- On the ground he holds on with his mouth and pulls (`tug`) while you pull gently. Pull up and he hangs from it (`cling`),
-- swinging like a pendulum below the pointer. Shake it and he loses his hold bit by bit, until he flies off with your last
-- speed. Let go of it and he keeps it.
--
-- While he tugs or hangs, one per-frame function (Body.Drag) moves both of them, and the toy's script rests.

local _, ns = ...
local UI, Body, Life, Toys = Shy.UI, ns.Body, ns.Life, ns.Toys
local Moves = Life.Moves
local life, plan, toy, play = Moves.life, Moves.plan, Toys.toy, Toys.play
local Between, Times = Moves.Between, Moves.Times
local floor, max, min, abs, sin, cos, exp, random = math.floor, math.max, math.min, math.abs, math.sin, math.cos, math.exp, math.random

-- In fox heights, except where it says otherwise. Speeds are per second.
-- Tugging:
--   LOW     the yarn can be this high above his feet for him to bite it as he stands        FAR   ... and this far away
--   REACH   for a jump at it: how far above or below his mouth at the top of `leap`
--   AHEAD   how far the yarn's middle stays ahead of his mouth, in yarn radii    SLACK  the pointer pulls him along from this far
--   DRAG    how quickly he slides after it, a share per second           UP     pulled this far above his mouth, or
--   YANK    this far to a side, he hangs from it                         BEHIND pulled this far behind his mouth, he lets go
--   TIRED   seconds until he lets go by himself
-- Hanging:
--   LONG, SWING, SPIN, CALM, PUSH   the pendulum, see Body.Swing
--   JOIN    seconds until he and the yarn have come to the pointer (for a tug too)
--   QUICK   the least speed of a shake      BEAT    seconds within which it has to change direction again
--   LOSE    how much of his hold each change of direction costs, of 1    GAIN    how much he gets back a second
--   HARD, SLIP   below this much hold he plays clingHard, clingSlip      OFF     the most speed he flies off with
-- The thread: LINES at most this many pieces, WIDE its width in fox heights, FADE seconds it takes to fade
local Y = { LOW = 0.95, FAR = 5, REACH = 0.65, AHEAD = 1.75, SLACK = 0.22, DRAG = 5, UP = 0.75, YANK = 1.4, BEHIND = 0.5, TIRED = { 9, 16 },
	LONG = 0.8, SWING = 1.15, SPIN = 11, CALM = 1.6, PUSH = 1, JOIN = 0.14, QUICK = 5, BEAT = 0.45, LOSE = 0.11, GAIN = 0.16, HARD = 0.72,
	SLIP = 0.36, OFF = 11, LINES = 5, WIDE = 0.055, FADE = 0.8, COLOR = { 0.86, 0.27, 0.45 } }

local yarn = { text = "Play with yarn", away = "Put the yarn away", size = 0.40, keep = 0.30, drag = 3.2, sheet = "cling",
	turning = { 0, 0.5, 0.5, 1 }, light = { 0.5, 1, 0.5, 1 },
	clips = { "perk", "stalkIn", "stalk", "pounce", "bat", "nose", "grab", "lookUp", "leap", "pant", "clingIn", "cling", "clingHard",
		"clingSlip", "tumble", "dizzy", "tugIn", "tug", "hugIn", "hug", "tangleIn", "tangle", "untangle" },
	-- the clips with the yarn in the picture
	inside = { hugIn = true, hug = true, tangleIn = true, tangle = true, untangle = true } }
Toys.KINDS.yarn = yarn

-- The thread
--
-- Straight pieces from point to point. The last one ends at the yarn's frame, so the game moves it without a script.

local thread = { count = 0, lines = {} }

-- The thread turns a corner at x, y. The first call starts it there.
local function Point(x, y)
	local parent = thread.frame
	if not parent then
		parent = CreateFrame("Frame", nil, UIParent)
		parent:SetFrameStrata("HIGH")
		thread.frame = parent
	end
	if thread.count == 0 then
		parent:SetFrameLevel(Body.frame:GetFrameLevel() - 2)
		UI.StayIn(parent)
		for _, line in ipairs(thread.lines) do line:Hide() end
	elseif thread.count == Y.LINES then
		return
	else
		thread.lines[thread.count]:SetEndPoint("BOTTOMLEFT", UIParent, x, y)
	end
	thread.count = thread.count + 1
	local line = thread.lines[thread.count]
	if not line then
		line = parent:CreateLine(nil, "ARTWORK")
		line:SetTexture(Shy.MEDIA .. "Stroke", "CLAMP", "CLAMP")
		-- The narrowest of the strokes in this file: a line with soft edges.
		line:SetTexCoord(2 / 128, 2 / 128, 0, 1)
		line:SetVertexColor(Y.COLOR[1], Y.COLOR[2], Y.COLOR[3])
		thread.lines[thread.count] = line
	end
	line:SetThickness(max(2, Y.WIDE * Body.Tall()))
	line:SetStartPoint("BOTTOMLEFT", UIParent, x, y)
	line:SetEndPoint("CENTER", Toys.frame, 0, 2 - toy.r)
	line:Show()
	thread.y = y
end

-- Someone took the yarn: the thread stays where it is and fades. now: it's hidden at once.
function yarn.held(now)
	if thread.count == 0 then return end
	thread.lines[thread.count]:SetEndPoint("BOTTOMLEFT", UIParent, toy.x, thread.y)
	thread.count = 0
	if now then thread.frame:Hide() else UI.FadeOut(thread.frame, Y.FADE) end
end

-- It starts where the yarn first touches the ground, and bends where it falls off an edge and where it lands after that.
function yarn.moved(ends, x)
	local y = Toys.path.ledge.y + 1
	if ends == "edge" or (ends == "land" and (thread.count == 0 or abs(y - thread.y) > 2)) then Point(x, y) end
end

-- Games on his back and wrapped in it. He has it in his mouth already when they start.

-- The picture has the yarn drawn from frame `hit` of `name` on. Until then the game moves it to his paws.
local function Into(name)
	Body.Add({ clip = name, start = function() if toy.mode == "mouth" then Toys.Hold("paws") end end,
		hit = function() if toy.mode == "paws" then Toys.Hold("inside") end end })
end

-- And until frame `hit` of this one. After it the yarn rolls away from his paws.
local function OutOf(step)
	step.hit = function()
		if toy.mode ~= "inside" then return end
		Toys.Hold("paws")
		if toy.pulled then return Toys.ToHand() end
		Toys.Launch(toy.x, toy.y, Body.dir * (0.5 + random()) * Body.Tall(), 0)
	end
	Body.Add(step)
end

local function Hug()
	Moves.Down()
	Into("hugIn")
	Body.Add({ clip = "hug", times = Times("hug", 2.5 + 3 * random()) })
	OutOf({ clip = "hugIn", back = true })
	Body.Add({ clip = "sit", times = 1 })
end

local function Tangle()
	Moves.Rise()
	Into("tangleIn")
	Body.Add({ clip = "tangle", times = Times("tangle", 2 + 2 * random()) })
	life.pose = "sit"
	OutOf({ clip = "untangle" })
	Body.Add({ clip = "sitBlink" })
end

local function Then(after)
	return function(x)
		if not Toys.Grab(x) then return false end
		play.after = after
		return true
	end
end

yarn.games = { { 5, Toys.Bat }, { 3, Toys.Pounce }, { 1, Toys.Nose }, { 3, Then(Hug) }, { 2, Then(Tangle) } }

function yarn.carry()
	local after = play.after
	play.after = nil
	if not after then return false end
	play.want = play.want or "alone"
	after()
	return true
end

-- Tugging

local tug = {}      -- x: where he stands. from: when it began, till: when he lets go

-- The pull is over and he stands in the last pose of `tugIn`. keeps: he has the yarn.
local function EndTug(keeps)
	Body.Stop(tug.x, life.ledge.y)
	life.pose = "stand"
	Moves.Settle(life.ledge)
	Body.Add({ clip = "tugIn", back = true })
	toy.pulled = nil
	yarn.held(true)
	if keeps then
		Toys.Level(2)
		Toys.Hold("mouth")
		play.want, play.left, play.after = "alone", random(1, 3), random() < 0.6 and Hug or nil
	else
		Toys.ToHand()
	end
	Body.Play()
end

local Cling

local function Tug()
	local now, tall, dir = GetTime(), Body.Tall(), Body.dir
	local x, y, down = Toys.Track(now)
	if not down then
		EndTug(true)
		return false
	end
	local clip = ns.CLIPS.tug
	local i = floor((now - tug.from) * clip.rate) % clip.count
	local n = (clip.first + i - 1) * 4 + 1
	local mouthX, mouthY = tug.x + dir * ns.HELD[n] * Body.scale, life.ledge.y + ns.HELD[n + 1] * Body.scale
	local pull = x - mouthX
	if y - mouthY > Y.UP * tall or pull * dir > Y.YANK * tall then
		Cling()
		return true
	end
	if pull * dir < -Y.BEHIND * tall or now > tug.till then
		if now > tug.till then play.done = play.most end
		EndTug(false)
		return false
	end
	local over = pull * dir - Y.SLACK * tall
	if over > 0 then
		tug.x = max(life.ledge.x0, min(life.ledge.x1, tug.x + dir * over * (1 - exp(-Y.DRAG * (now - tug.last)))))
		mouthX = tug.x + dir * ns.HELD[n] * Body.scale
	end
	tug.last = now
	Body.Pose("tug", i, tug.x, life.ledge.y)
	-- The yarn is at the pointer, but not over his face, and the thread goes to his mouth.
	local least, off = mouthX + dir * Y.AHEAD * toy.r, max(0, 1 - (now - tug.from) / Y.JOIN)
	if (x - least) * dir < 0 then x = least end
	Toys.Put(x + tug.offX * off, y + tug.offY * off, toy.turn)
	thread.lines[1]:SetStartPoint("BOTTOMLEFT", UIParent, mouthX, mouthY)
	return true
end

local function StartTug()
	local now = GetTime()
	tug.x, tug.from, tug.last, tug.till = Body.x, now, now, now + Between(Y.TIRED)
	tug.offX, tug.offY = toy.x - toy.handX, toy.y - toy.handY
	toy.mode, toy.pulled, Body.onDraw = "tug", nil, nil
	Toys.Level(-1)
	Point(Body.Mouth())
	thread.lines[1]:SetEndPoint("CENTER", Toys.frame)
	Toys.driver:Rest()
	play.done = play.done + 1
	Body.Load("tug")
	Body.Drag(Tug)
end

-- From standing: he bites, and pulls if he got it.
local function BiteAndPull()
	Body.Add({ clip = "tugIn", hit = function()
		if toy.mode ~= "hand" then return end
		local x, y = Body.Mouth()
		if abs(toy.x - x) < 0.7 * Body.Tall() and abs(toy.y - y) < 0.7 * Body.Tall() then
			toy.pulled = true
			Toys.Hold("mouth")
		end
	end, done = function()
		if toy.pulled then
			StartTug()
		else
			Body.Add({ clip = "tugIn", back = true })
		end
	end })
end

-- Hanging

-- turn: how far he has swung to the right, in radians, spin: the same a second. vx: the pointer's speed in the last frame.
-- hold: from 1 down to 0, where he falls off. fromX, fromY, yarnX, yarnY: how far he and the yarn were from their places as it
-- began, at `began`. clip, from: what he plays and since when
local cling = {}
-- For each direction: which way the pointer moved last and since when
local shakes = { { dir = 0, at = 0 }, { dir = 0, at = 0 } }

-- Takes some of his hold if the pointer changed direction quickly.
local function Shaken(shake, v, now)
	local quick = Y.QUICK * Body.Tall()
	local dir = v > quick and 1 or v < -quick and -1 or 0
	if dir == 0 or dir == shake.dir then return end
	if shake.dir ~= 0 and now - shake.at < Y.BEAT then cling.hold = cling.hold - Y.LOSE end
	shake.dir, shake.at = dir, now
end

-- He falls with the yarn and keeps it.
local function LetGo()
	local vx, vy, v = Toys.Speed(Moves.L.THROW[2])
	local tall, turn = Body.Tall(), cling.turn
	Toys.Level(2)
	toy.mode = "paws"
	if v < Moves.L.THROW[1] * tall then vx, vy = nil, nil end
	Moves.Drop(Body.nowX, max(0, Body.nowY), vx, vy)
	Body.Lean(turn)
	Toys.Hold("mouth")
	play.want, play.left, play.after, play.lost = "alone", random(1, 3), random() < 0.6 and Hug or nil, 0
end

-- Shaken off: you keep the yarn and he rolls through the air.
local function ComeOff()
	local vx, vy = Toys.Speed(Y.OFF)
	local tall, turn = Body.Tall(), cling.turn
	Toys.ToHand()
	play.done, play.asks = play.done + 3, 0
	Moves.Drop(Body.nowX, max(0, Body.nowY), vx, max(vy, 3 * tall), "tumble", "dizzy")
	Body.Lean(turn)
end

local function Hang()
	local now, tall, c = GetTime(), Body.Tall(), cling
	local x, y, down = Toys.Track(now)
	if not down then
		LetGo()
		return true
	end
	local dt = min(0.05, now - c.last)
	Body.Swing(c, Y, toy.vx, now)

	c.hold = min(1, c.hold + Y.GAIN * dt)
	Shaken(shakes[1], toy.vx, now)
	Shaken(shakes[2], toy.vy, now)
	if c.hold <= 0 then
		ComeOff()
		return true
	end
	local clip = c.hold < Y.SLIP and "clingSlip" or c.hold < Y.HARD and "clingHard" or "cling"
	if clip == "cling" and c.clip == "clingIn" and (now - c.from) * ns.CLIPS.clingIn.rate < ns.CLIPS.clingIn.count then clip = "clingIn" end
	if clip ~= c.clip then c.clip, c.from = clip, now end
	-- In clingHard his body flies out behind him, so he faces the way the pointer goes.
	if clip == "clingHard" and shakes[1].dir ~= 0 then Body.dir = shakes[1].dir end
	local def = ns.CLIPS[clip]
	local i = floor((now - c.from) * def.rate) % def.count
	local n = (def.first + i - 1) * 4 + 3
	local off = 1 - (now - c.began) / Y.JOIN
	-- In these clips the yarn is in the picture, and HELD has its middle instead of the paws.
	local yarnX, yarnY, onX, onY = x, y, 0, 0
	if off > 0 then yarnX, yarnY, onX, onY = x + c.yarnX * off, y + c.yarnY * off, c.fromX * off, c.fromY * off end
	Toys.Put(yarnX, yarnY, 0.4 * c.turn)
	Body.Pose(clip, i, yarnX - Body.dir * ns.HELD[n] * Body.scale + onX, yarnY - ns.HELD[n + 1] * Body.scale + onY, c.turn)
	return true
end

function Cling()
	local c, now = cling, GetTime()
	local n = (ns.CLIPS.clingIn.first - 1) * 4 + 3
	c.turn, c.spin, c.vx, c.hold, c.clip, c.from, c.last, c.began = 0, 0, toy.vx, 1, "clingIn", now, now, now
	c.yarnX, c.yarnY = toy.x - toy.handX, toy.y - toy.handY
	c.fromX = Body.nowX - toy.x + Body.dir * ns.HELD[n] * Body.scale
	c.fromY = Body.nowY - toy.y + ns.HELD[n + 1] * Body.scale
	shakes[1].dir, shakes[2].dir = 0, 0
	toy.mode, toy.pulled, Body.onDraw = "cling", nil, nil
	yarn.held(true)
	Toys.Paint(false)
	Toys.driver:Rest()
	play.done, play.after = play.done + 1, nil
	Moves.Leave()
	life.pose, life.going = "stand", false
	Body.Load("cling")
	Body.Drag(Hang)
end

-- You

-- You take it while he has it, or it's under his paws: he holds on.
function yarn.take()
	return life.pose ~= "asleep" and (toy.mode == "mouth" or toy.mode == "paws" or toy.mode == "inside")
end

-- While he holds it but can't tug yet, because he sits, walks or lies on his back.
function yarn.pull(now)
	local _, y, down = Toys.Track(now)
	if not down then
		toy.pulled = nil
		return false
	end
	if y - Body.nowY > (Y.LOW + Y.UP) * Body.Tall() then
		Cling()
		return false
	end
	return true
end

-- What he does while you hold it.
function yarn.hand()
	local tall = Body.Tall()
	if toy.pulled then
		-- He has it in his mouth and stands up to pull.
		if toy.mode ~= "mouth" or not Toys.Ready(1.6) then return true end
		if abs(toy.handX - plan.x) > 0.5 * tall then Toys.FaceTo(toy.handX) end
		BiteAndPull()
		return true
	end
	if GetTime() < play.rested or play.asks > 14 then return false end
	local up, across = toy.y - Body.y, abs(toy.x - Body.x)
	if across > Y.FAR * tall then return false end
	local ledge, r = life.ledge, random()
	local _, high = Toys.Reach("leap")
	if up < Y.LOW * tall and up > -0.2 * tall and r < 0.8 then
		if not Toys.Ready(2.4, Toys.P.RUN) then return true end
		if Toys.Approach(toy.x, "tugIn", 0.4) then
			BiteAndPull()
			return true
		end
	elseif ledge and abs(up - high) < Y.REACH * tall and r < 0.7 then
		if not Toys.Ready(2.4, Toys.P.RUN) then return true end
		if Toys.Approach(toy.x, "leap", 0.4) then
			Body.Add({ clip = "stalkIn", rate = 36 })
			Body.Add({ clip = "stalk", times = 1 })
			Body.Add({ clip = "stalkIn", back = true, rate = 36 })
			Body.Add({ clip = "leap", hit = function()
				if toy.mode ~= "hand" then return end
				local x, y = Body.Mouth()
				if abs(toy.x - x) < 0.8 * tall and abs(toy.y - y) < 0.8 * tall then Cling() end
			end })
			return true
		end
	end
	return false
end

-- Ends a tug, or hanging from it, because of a fight or because the yarn is put away.
function yarn.free()
	toy.pulled = nil
	if toy.mode == "tug" then
		EndTug(false)
	elseif toy.mode == "cling" then
		toy.mode = "hand"
		Moves.Drop(Body.nowX, max(0, Body.nowY))
	end
end
