-- What the fox does: it sits, naps, strolls and climbs about by itself, reacts to fights, and answers the mouse.
--
--   Click         pets it. Keep petting and it hops for joy. Asleep, it takes three clicks to wake it
--   Drag          carries it. Let go, it drops to the ledge below. Let go while moving, it's thrown
--   Right-click   opens its menu: a treat, toys, tricks, staying in one place, a nap, its color, its settings, sending it home
-- Resting the mouse on it does nothing. In combat clicks go through it, and it gets one of the moods in MOODS, which
-- depend on who you fight. Outside of combat, Temper.lua says what it's more or less likely to do.

local _, ns = ...
local Body, Ground, Things, Temper = ns.Body, ns.Ground, ns.Things, ns.Temper
local UI = Shy.UI
local issecretvalue = issecretvalue
local floor, max, min, abs, exp, random = math.floor, math.max, math.min, math.abs, math.exp, math.random

local Life = {}
ns.Life = Life

-- Seconds: STAND, NAP        how long it stays, from and to       LONG   a nap you sent it to
--          STIR              between ear flicks while it sleeps
--          LOOK              how often the ledge under it is checked   AWAKE  clicks this close together wake it
--          MOOD              until its mood in a fight can change       FRET   between two things it does in a mood
-- Chances: STRETCH           after waking up                      CROSS  to be grumpy after three clicks woke it
-- In fox heights: WALK       how far a stroll goes, from and to    HOP    how high a hop rises above the higher end
--                 GRIP       from its feet to the pointer that carries it   LAND  its height as `hopLand` begins
--                 CATCH, BITE, TOSS   the strawberry, ahead and up, as it's caught, bitten and thrown (from pet_clips)
--                 THROW      the least speed of a throw, a second, and the most when it's let go with the yarn
-- PETS: how many times it's petted before it hops for joy. HURRY: how much faster it runs. TRIP: the most ways to a place
-- it runs to.
local L = { STAND = { 1, 3.5 }, NAP = { 30, 75 }, LONG = { 120, 240 }, STIR = { 12, 35 }, LOOK = 0.5, AWAKE = 3, MOOD = { 14, 32 },
	FRET = { 2, 5 }, STRETCH = 0.75, CROSS = 0.6, WALK = { 1.2, 5 }, HOP = 0.35, GRIP = 0.70, LAND = 0.03,
	CATCH = { 0.198, 0.400 }, BITE = { 0.234, 0.50 }, TOSS = { 0.306, 0.391 }, THROW = { 4, 14 }, PETS = 5, HURRY = 1.7, TRIP = 4 }

-- How it flies when it's thrown (Fling, Skid). Speeds are in fox heights per second.
--   HARD    the speed from which on it tumbles       MOST    the highest speed
--   SIDE    the share of the speed that is left after hitting a side of the screen or of a piece
--   UNDER   the share of the upward speed that is left, downwards, after hitting the underside of a piece
--   HITS    the most pieces it bounces off in one softer throw
--   UP, ALONG   the shares that are left after hitting the ground, upwards and along it
--   LEAST   the lowest upward speed for a bounce     OVER    the lowest speed past the end of a ledge
--   ROUND   the radius of the roll, in fox heights   LIFT    the height of its origin above the ground then
--   LEGS    the most flights and rolls in one throw
--   SKID    how far it slides after a softer throw, as a share of the speed times the length of `hopLand`
-- With two values, the first is for a throw at HARD and the second for one at MOST:
--   SPIN    how fast it turns in the air, in radians per second     SLOW    the deceleration while it rolls
--   BOUNCES   the most bounces off the ground                       DIZZY   the chance that it's dizzy at the end
local FLING = { HARD = 20, MOST = 45, SIDE = 0.55, UNDER = 0.3, HITS = 5, UP = 0.45, ALONG = 0.75, LEAST = 3.5,
	OVER = 2.5, ROUND = 0.5, LIFT = 0.12, LEGS = 14, SKID = 0.4, SPIN = { 5, 18 }, SLOW = { 60, 12 }, BOUNCES = { 0, 3 }, DIZZY = { 0.1, 0.9 } }

-- How it goes along with the piece it stands on (Ride). Speeds are in fox heights per second.
--   TOSS    a piece that rises at least this fast shoots it off when it stops     UP   the highest speed upwards then
--   ASIDE   the speed to the side then, from and to
--   GRIP    the speed of a piece you drag from which on it's thrown off. Below, it crouches and holds on
--   TIGHT   the same while it climbs up the piece's side. Below, it stops and clings to it
--   SCRAMBLE   how much faster it ends its round of the climb before that
--   SHUT    the speed from which on it shuts its eyes     KICK   the upward speed it gets when it's thrown off
--   HOLD    seconds it goes on crouching after the piece stopped
--   HURRY   how much faster it finishes what it's doing before it crouches
--   CHECK   seconds between two looks for pieces that appear or disappear, for AFTER seconds after one began to fade
local RIDE = { TOSS = 4, UP = 11, ASIDE = { 3, 9 }, GRIP = 15, TIGHT = 20, SCRAMBLE = 2, SHUT = 4, KICK = 6, HOLD = 0.5,
	HURRY = 4, CHECK = 0.1, AFTER = 0.5 }

-- How it swings while you carry it (Body.Swing)
local SWING = { LONG = 0.6, SWING = 1.0, SPIN = 10, CALM = 1.2, PUSH = 0.25 }
-- The clips of a swing, from gentle to wild. from: the least angle of a swing, in radians, that shows it. Below the first
-- it's `held`. KEEP: how far past that, as a share of it, the swing gets before the clip changes. HEAD: the share of the
-- angle that the picture is turned by. The drawings have the rest of it. STAY: how many frames the swing gets past a frame
-- before that changes. FAST: the most full swings a second that the frames go through, for when you shake it.
local SWAYS = { KEEP = 0.12, HEAD = 0.4, STAY = 0.7, FAST = 2.5,
	{ clip = "swayLow", from = 0.07 }, { clip = "sway", from = 0.32 }, { clip = "swayHigh", from = 0.65 } }

-- pose    the pose the queue ends in: "stand", "sit", "asleep", "scared" or "brave"
-- ledge   what it stands on. box: the piece of it under the fox, nil on the bottom of the screen. top, left, right: where
--         that piece was at the last look
-- away    it's between two ledges, or carried      going   it's walking
-- stood   it has stood for a while since it came   wake    until when it sleeps
-- combat  the player is in combat                  mood, moody   its mood in this fight, and until when
-- was     the mood it had in the fight that just ended, until it has reacted to that
-- wish    a function that Decide calls next, for what the player asked for
-- grip    until when it crouches, because you drag what it stands on. nil when it doesn't
-- climb   the climb it's on, from the jump at the wall until it's over the edge: { box, ledge, wall, dir, grip, held }. wall:
--         the wall's x. dir: 1 if that is the piece's left side, -1 if it's the right. grip: until when it clings on, or nil.
--         held: the step with which it does
-- clicks, clicked   how many clicks in a row, and when the last was     pets   how many times it was petted in a row
local life = { pose = "stand", clicks = 0, clicked = 0, pets = 0 }

-- Lists of functions, described at the end: Life.GONE, FIGHT, SIZE and LOOK.
Life.LOOK = {}
local function Tell(list, value)
	for _, fn in ipairs(list) do fn(value) end
end

local function Between(t) return t[1] + (t[2] - t[1]) * random() end

-- How often a loop repeats in about `seconds`, at least once.
local function Times(clip, seconds)
	local c = ns.CLIPS[clip]
	return max(1, floor(seconds * c.rate / c.count + 0.5))
end

-- What Ride compares: region, the one that moves with life.box, and its rectangle l, b, w, h in the last frame. at: when
-- that was. dx, dy: how far it moved since Ride last looked. speed: how fast it rises, the highest since it began to. vx, vy: how fast you drag it, smoothed. till, look: until
-- when and at what time it looks for pieces that fade.
local ride = { till = 0, look = 0, dx = 0, dy = 0, speed = 0, vx = 0, vy = 0 }
local rider      -- its driver

-- Standing on `ledge` at Body.x: notes the box it's on, for Look and Ride.
local function Settle(ledge)
	life.ledge, life.away, life.going, life.climb = ledge, false, false, nil
	local box = Ground.BoxAt(ledge, Body.x)
	life.box, ride.region = box, nil
	if not box then return end
	life.top, life.left, life.right = Ground.Top(box)
	-- The piece moved while it was on its way there. Further than this, Look lets it fall.
	if life.top and abs(life.top - Body.y) < 0.35 * Body.Tall() then Body.y = life.top end
	if rider then rider:Wake() end
end

-- Moves. Each adds steps to the queue. `plan` is where it will be then: { x, y, dir, ledge }. plan.hurry: how many times
-- faster than usual the steps are. plan.run: set after Plan to run where there is room, at so many times the clip's rate.

local plan = {}
local function Plan(hurry)
	plan.x, plan.y, plan.dir, plan.ledge, plan.hurry, plan.run = Body.x, Body.y, Body.dir, life.ledge, hurry or 1, nil
end

local function Add(step)
	if plan.hurry ~= 1 and not step.fly then step.rate = (step.rate or ns.CLIPS[step.clip].rate) * plan.hurry end
	Body.Add(step)
end

local function Face(dir)
	if plan.dir == dir then return end
	plan.dir = dir
	Add({ clip = "turn", rate = 30 })
	Add({ clip = "turn", rate = 30, back = true, flip = true, rest = true })
end

-- The clips of a gait: from standing, its loop, and back to standing. LONG: how much longer the strides get while plan.run
-- is set.
local WALK, RUN = { "walkStart", "walk", "walkStop" }, { "runIn", "run", "runOut" }
local LONG = 1.3

-- Walks to x on the same ledge. Too short a way to take steps is left out, so plan.x can differ from x by half a step.
-- close: takes smaller steps before it leaves them out.
local function Walk(x, close)
	local clips, k = ns.CLIPS, Body.scale
	local far, gait, rate = abs(x - plan.x), WALK, nil
	if plan.run and clips.run and far > (clips.runIn.dx + clips.run.dx + clips.runOut.dx) * k then gait = RUN end
	local begin, loop, stop = clips[gait[1]], clips[gait[2]], clips[gait[3]]
	local fixed, stride = (begin.dx + stop.dx) * k, loop.dx * k * (plan.run and LONG or 1)
	if far < (close and 0.3 or 0.7) * fixed then return end
	Face(x > plan.x and 1 or -1)
	local n = max(0, floor((far - fixed) / stride + 0.5))
	local ahead = far / (fixed + n * loop.dx * k)
	-- Add multiplies by plan.hurry, which is for walking.
	if gait == RUN then rate = plan.run / plan.hurry end
	Add({ clip = gait[1], ahead = ahead, rate = rate and rate * begin.rate, start = function() life.going = true end })
	if n > 0 then Add({ clip = gait[2], ahead = ahead, times = n, rate = rate and rate * loop.rate }) end
	local ledge = plan.ledge
	Add({ clip = gait[3], ahead = ahead, rate = rate and rate * stop.rate, rest = true, done = function() Settle(ledge) end })
	plan.x = x
	life.going = true
end

local function Leave() life.away, life.climb = true, nil end

local function Land(ledge)
	Add({ clip = "hopLand", y = ledge.y, rest = true, done = function() Settle(ledge) end })
	plan.y, plan.ledge = ledge.y, ledge
end

-- The same after a flight with some speed: it slides on to where that is gone, or to the end of the ledge.
local function Skid(ledge, x, vx)
	local time = ns.CLIPS.hopLand.count / ns.CLIPS.hopLand.rate
	local to = max(ledge.x0, min(ledge.x1, x + vx * time * FLING.SKID))
	Add({ clip = "hopLand", y = ledge.y, rest = true, fly = { x = to, y = ledge.y, roll = true, time = time },
		done = function() Settle(ledge) end })
	plan.x, plan.y, plan.ledge = to, ledge.y, ledge
end

local function Hop(way)
	Walk(way.start)
	Face(way.dir)
	local tall = Body.Tall()
	if way.leap and ns.CLIPS.stalk then
		-- It looks up there, crouches and wiggles first.
		Add({ clip = "lookUp", hold = 0.3 })
		Add({ clip = "lookUp", back = true })
		Add({ clip = "stalkIn" })
		Add({ clip = "stalk", times = 2 })
		Add({ clip = "stalkIn", back = true })
	end
	Add({ clip = "hopOff", start = Leave })
	Add({ clip = "hopAir", fly = { x = way.land, y = way.ledge.y + L.LAND * tall, high = L.HOP * tall } })
	Land(way.ledge)
	plan.x = way.land
end

-- Jumps at a wall, climbs it and pulls itself over the edge.
local function Climb(way)
	Walk(way.start)
	Face(way.dir)
	local k, wall, clips = Body.scale, ns.WALL, ns.CLIPS
	local ledge, dir = way.ledge, way.dir
	local rise = (ledge.y - plan.y) / k - wall.from - wall.over
	local n = max(0, floor(rise / clips.climb.dy + 0.5))
	-- Its middle stops this far from the wall. The jump's length makes up for a start that is a little off.
	local cling = wall.ahead - clips.jump.dx
	local ahead = ((way.wall - plan.x) * dir / k - cling) / clips.jump.dx
	-- With no full climbing cycle, the jump's height makes up for the difference.
	local off = n == 0 and rise or 0
	local box = Ground.BoxAt(ledge, dir == 1 and ledge.x0 or ledge.x1)
	Add({ clip = "jump", ahead = ahead, up = 1 + off / clips.jump.dy, start = function()
		Leave()
		life.climb = box and { box = box, ledge = ledge, wall = way.wall, dir = dir } or nil
		if rider then rider:Wake() end
	end })
	if n > 0 then
		Add({ clip = "climb", x = way.wall, y = plan.y + wall.from * k, times = n, up = rise / (n * clips.climb.dy) })
	end
	Add({ clip = "haul", x = way.wall, y = ledge.y, rest = true, done = function() Settle(ledge) end })
	plan.x, plan.y, plan.ledge = way.wall + dir * clips.haul.dx * k, ledge.y, ledge
end

local function Go(way)
	if way.kind == "hop" then Hop(way) else Climb(way) end
end

-- What Ground needs to know about the fox to find ways.
local reaches = {}
local function Reaches()
	local k, wall = Body.scale, ns.WALL
	reaches.tall, reaches.reach, reaches.grab = Body.Tall(), wall.ahead * k, 0.85 * wall.from * k
	reaches.least, reaches.past = (wall.from + wall.over) * k * 0.95, ns.CLIPS.haul.dx * k
	return reaches
end

-- Its speed after it has flown for t seconds and hit something. what: "side" or "under", from Ground.Thrown.
local function Rebound(what, vx, vy, t)
	vy = vy - Body.Pull() * t
	if what == "under" then return FLING.ALONG * vx, -FLING.UNDER * max(0, vy) end
	return -FLING.SIDE * vx, vy
end

-- Lands on top of the piece x, y is on, or falls to the highest ledge below. See Ground.Rest for stacked pieces. Thrown, it
-- bounces off the pieces in its way.
-- vx, vy: its speed when it was thrown, in units per second. air: the clip it falls with instead of hopAir. down: the clip it
-- lands with instead of hopLand, which has to end seated. touch: the height that has to be on a piece for it to go to the top
-- of that, instead of y.
local function Drop(x, y, vx, vy, air, down, touch)
	local ledges, tall = Ground.Ledges(Body.Tall()), Body.Tall()
	local ledge, at, high
	local free = false      -- its path in the air is the one it was thrown on
	-- hits: the parts of its flight that end at the side or underside of a piece, as Body's fly. shown: how much of the clip
	-- they have shown.
	local startX, startY, hits, shown = x, y, {}, 0
	if vx then
		local first = max(1, vy)
		for _ = 1, FLING.HITS do
			local t, high, what
			ledge, at, t, high, what = Ground.Thrown(ledges, x, y, vx, vy, Body.Pull(), 0.5 * tall, tall)
			if not what then break end
			if t > 0.001 then
				-- The first half of the clip is the way up.
				local left = vy - Body.Pull() * t
				local share = max(shown, left > 0 and 0.5 * (1 - min(1, left / first)) or 0.6)
				hits[#hits + 1] = { x = at, y = high, vy = vy, time = t, share = { shown, share } }
				shown = share
			end
			x, y = at, high
			vx, vy = Rebound(what, vx, vy, t)
		end
		free = ledge ~= nil and not ledge.above
		-- It met none: the highest ledge below where it was going.
		if not ledge then ledge, at = Ground.Under(ledges, at, y) end
	end
	if not ledge then ledge, at = Ground.Under(ledges, x, touch or y, UIParent:GetHeight()) end
	if ledge then
		ledge, at = Ground.Rest(ledges, ledge, at)
		local on = ledge.y + L.LAND * tall
		free = free and on < y + max(0, vy) ^ 2 / (2 * Body.Pull())
		if vx then high = max(0, y + max(0, vy) ^ 2 / (2 * Body.Pull()) - max(y, on)) end
		if on > y then high = max(high or 0, L.HOP * tall) end
	else
		local wide = UIParent:GetWidth()
		ledge = { x0 = 0, x1 = wide, y = 0, boxes = {}, floor = true }
		at = max(tall, min(wide - tall, x))
	end
	Things.Caught()
	Body.Stop(startX, startY)
	life.pose, life.going = "stand", false
	Plan()
	Leave()
	for _, hit in ipairs(hits) do Add({ clip = air or "hopAir", fly = hit }) end
	local fly = { x = at, y = ledge.y + L.LAND * tall, share = hits[1] and { shown, 1 } }
	if free then fly.vy = vy else fly.high = high or 0 end
	Add({ clip = air or "hopAir", fly = fly })
	if down then
		Add({ clip = down, y = ledge.y, rest = true, done = function() Settle(ledge) end })
		life.pose = "sit"
	elseif free then
		Skid(ledge, at, vx)
	else
		Land(ledge)
	end
	Body.Play()
end

-- A hard throw from x, y: it tumbles head over heels, bounces off the sides of the screen, off the pieces in its way and off
-- the ground, goes over the end of a ledge, and rolls until it has lost its speed. In the end it's dizzy or back on its feet.
-- At FLING.HARD that is about one turn and a short roll. The harder the throw, the more it turns, bounces and rolls.
-- vx, vy: its speed, in units per second. turn: the angle of the swing it was let go in.
local function Fling(x, y, vx, vy, turn)
	local tall, pull, edge = Body.Tall(), Body.Pull(), 0.5 * Body.Tall()
	local ledges, lift, wide = Ground.Ledges(tall), FLING.LIFT * tall, UIParent:GetWidth()
	local startX, startY = x, y
	-- How hard the throw is, from 0 at HARD to 1 at MOST.
	local force = max(0, min(1, ((vx * vx + vy * vy) ^ 0.5 / tall - FLING.HARD) / (FLING.MOST - FLING.HARD)))
	local function By(t) return t[1] + (t[2] - t[1]) * force end
	local spin, slow, most = By(FLING.SPIN), By(FLING.SLOW) * tall, floor(By(FLING.BOUNCES) + 0.5)
	if abs(vx) > tall then Body.dir = vx > 0 and 1 or -1 end
	-- legs: the parts of its way, as Body's fly. They go through the points that touch the ground, `lift` below its origin.
	-- seconds, angle: until the end of the last leg.
	local legs, ledge, seconds, angle, bounces = {}, nil, 0, -turn * Body.dir, 0
	local function Leg(fly, time, turned)
		seconds, angle, fly.y = seconds + time, angle + turned * Body.dir, fly.y + lift
		fly.ends, fly.angle = seconds, angle
		legs[#legs + 1] = fly
	end
	local function Spin(v) return v < 0 and -spin or spin end
	y = max(1, y - lift)
	for _ = 1, FLING.LEGS do
		if #legs >= FLING.LEGS then break end
		local on, at, t, high, what = Ground.Thrown(ledges, x, y, vx, vy, pull, edge, tall, true)
		if not on and not t then break end
		if not on then
			if t > 0.001 then Leg({ x = at, y = high, vy = vy, time = t }, t, Spin(vx) * t) end
			x, y, ledge = at, max(1, high), nil
			vx, vy = Rebound(what, vx, vy, t)
		else
			-- On its way down, also when the ledge is higher than where this began.
			t = (vy + max(0, vy * vy + 2 * pull * (y - on.y)) ^ 0.5) / pull
			x = max(edge, min(wide - edge, x + vx * t))
			Leg({ x = x, y = on.y, vy = vy, time = t }, t, Spin(vx) * t)
			y, ledge = on.y, on
			local up = FLING.UP * (pull * t - vy)
			vx = FLING.ALONG * vx
			if on.above then
				break      -- up to the top of the stack
			elseif up > FLING.LEAST * tall and bounces < most then
				vy, bounces = up, bounces + 1
				y = max(1, y)
			else
				local dir = vx > 0 and 1 or -1
				-- It rolls to the end of the ledge or the side of the screen at most, and over the first.
				local stop = dir > 0 and min(on.x1, wide - edge) or max(on.x0, edge)
				local far, room = vx * vx / (2 * slow), max(0, dir * (stop - x))
				local over = far > room and not on.floor and (stop == on.x0 or stop == on.x1)
				local left = over and (1 - room / far) ^ 0.5 or 0
				far = min(far, room)
				if far > 1 then
					t = 2 * far / (abs(vx) * (1 + left))
					x = x + dir * far
					Leg({ x = x, y = on.y, roll = true, left = left, time = t }, t, dir * far / (FLING.ROUND * tall))
				end
				if not over then break end
				vx, vy, y, ledge = dir * max(FLING.OVER * tall, left * abs(vx)), 0, max(1, on.y), nil
			end
		end
	end
	local top, at = ledge, x
	if not top then top, at = Ground.Under(ledges, x, y + lift, UIParent:GetHeight()) end
	if not top or #legs == 0 then return Drop(startX, startY) end
	top, at = Ground.Rest(ledges, top, at)
	-- It has to end upright: what is missing to a full turn is spread over all legs.
	local whole = 2 * math.pi
	local more, from = floor(angle / whole + 0.5) * whole - angle, -turn * Body.dir
	local last = legs[#legs]
	-- The last roll comes down to where the next clip starts.
	if last.roll and top == ledge then last.y = top.y + L.LAND * tall end
	Things.Caught()
	Body.Stop(startX, startY)
	life.pose, life.going = "stand", false
	Plan()
	Leave()
	for _, fly in ipairs(legs) do
		local to = fly.angle + more * fly.ends / seconds
		fly.spin, from = { from, to }, to
		Add({ clip = "tumble", fly = fly })
	end
	if top ~= ledge then
		local on = top.y + L.LAND * tall
		Add({ clip = "hopAir", fly = { x = at, y = on, high = on > last.y and L.HOP * tall or 0 } })
		Land(top)
	elseif random() < By(FLING.DIZZY) then
		Add({ clip = "dizzy", y = top.y, rest = true, done = function() Settle(top) end })
		life.pose = "sit"
	else
		Land(top)
	end
	Body.Play()
end

-- What to do next. Each adds at least one step.

local function Stand()
	life.pose = "stand"
	Body.Add({ clip = "stand", times = Times("stand", Between(L.STAND)) })
	if random() < 0.5 then Body.Add({ clip = "standBlink" }) end
end

-- To standing, from any pose.
local function Rise()
	local pose = life.pose
	if pose == "asleep" then Body.Add({ clip = "lie", back = true, rate = 48 }) end
	if pose == "asleep" or pose == "sit" then
		Body.Add({ clip = "sitDown", back = true })
	elseif pose == "scared" then
		Body.Add({ clip = "scaredIn", back = true })
	elseif pose == "brave" then
		Body.Add({ clip = "braveIn", back = true })
	end
	life.pose = "stand"
end

local function Down()
	if life.pose == "sit" then return end
	Rise()
	Body.Add({ clip = "sitDown" })
	life.pose = "sit"
end

local function Sit()
	Down()
	local left = Between(Temper.Now().sit)
	while left > 0 do
		local n = random(1, 2)
		Body.Add({ clip = "sit", times = n })
		left = left - n * ns.CLIPS.sit.count / ns.CLIPS.sit.rate
		if random() < 0.25 then
			Body.Add({ clip = "tilt", hold = 0.8 + 1.2 * random() })
			Body.Add({ clip = "tilt", back = true })
		else
			Body.Add({ clip = "sitBlink" })
		end
	end
end

-- span: how long it sleeps, { from, to } in seconds (L.NAP)
local function LieDown(span)
	if life.pose ~= "asleep" then
		Down()
		Body.Add({ clip = "lie" })
	end
	life.pose, life.wake = "asleep", GetTime() + Between(span or L.NAP)
end

-- One stretch of sleep. `swing` needs an even number of repeats to end where it began.
local function Sleep()
	Body.Add({ clip = "sleep", swing = true, times = 2 * Times("sleep", Between(L.STIR) / 2) })
	Body.Add({ clip = "earFlick", times = random(1, 2) })
end

local function Wake()
	Body.Add({ clip = "lie", back = true, rate = 30 })
	life.pose = "sit"
	if random() < L.STRETCH then
		Rise()
		Body.Add({ clip = "stretch" })
	end
end

local function Travel()
	local tall = Body.Tall()
	local ledges = Ground.Ledges(tall)
	local ledge = Ground.At(ledges, Body.x, Body.y)
	if not ledge then
		-- With a secret position its piece has no ledge now, but is still there.
		if life.box and Ground.Top(life.box) == false then return Sit() end
		return Drop(Body.x, Body.y)
	end
	local temper = Temper.Now()
	Rise()
	life.ledge = ledge
	Plan()
	if random() < temper.run then plan.run = 1 end
	if random() < temper.perch or ledge.x1 - ledge.x0 < tall then
		local way = Ground.Way(ledges, ledge, Body.x, Reaches())
		if way then return Go(way) end
	end
	local far = Between(L.WALK) * tall * (random() < 0.5 and 1 or -1)
	local x = max(ledge.x0, min(ledge.x1, Body.x + far))
	-- At the end of the ledge, the other way.
	if abs(x - Body.x) < tall then x = max(ledge.x0, min(ledge.x1, Body.x - far)) end
	Walk(x)
	Body.Add({ clip = "stand" })
end

local function Joy(hops)
	Rise()
	for i = 1, hops or random(1, 2) do
		Body.Add({ clip = "joy", start = i == 1 and function() Things.Hearts(4) end or nil })
	end
	Body.Add({ clip = "stand" })
end

local function Wave()
	Down()
	Body.Add({ clip = "waveIn" })
	Body.Add({ clip = "wave", times = random(3, 4) })
	Body.Add({ clip = "waveIn", back = true })
	Body.Add({ clip = "sit" })
end

-- What the menu's "Tricks" can ask for. Each entry: text, go() adds the steps, ready() (optional) adds the steps to a place
-- with room for it first. The files after this one add more.
Life.TRICKS = { { text = "Wave", go = Wave }, { text = "Jump for joy", go = function() Joy(2) end } }

local function Staying() return ns.Saved().stay == true end

-- Goes somewhere else, or turns around on the spot while it has to stay.
local function Wander()
	if not Staying() then return Travel() end
	if random() < 0.5 then
		Rise()
		Plan()
		Face(-Body.dir)
	end
	Sit()
end

-- A place on the fox in UIParent units. at: { ahead, up } in fox heights.
local function On(at) return Body.x + Body.dir * at[1] * Body.Tall(), Body.y + at[2] * Body.Tall() end

-- Seated, it catches a strawberry, eats it in three bites and throws the leaves away.
local function Eat()
	Down()
	Body.Add({ clip = "catch", start = function() Things.Treat(On(L.CATCH)) end })
	for bite = 1, 3 do
		Body.Add({ clip = "bite" .. bite, start = function()
			local x, y = On(L.BITE)
			Things.Crumbs(x, y, 0.25)
		end })
		Body.Add({ clip = "chew" .. bite, times = bite == 3 and 3 or 2 })
	end
	Body.Add({ clip = "toss", done = function()
		local x, y = On(L.TOSS)
		Things.Leaves(x, y, Body.dir, life.ledge)
	end })
	Body.Add({ clip = "lick" })
	Body.Add({ clip = "sit" })
	Joy(1)
	Temper.Feed(0.3)
	Temper.Set("playful")
end

local function Nap(span)
	LieDown(span)
	Sleep()
end

-- Fights

-- Each mood is { begin, go }. begin() is called once, and go() each time the queue is empty, until the fight or the mood
-- ends. Both add steps.
local MOODS = {}

local function Cower()
	if life.pose ~= "scared" then
		Rise()
		Body.Add({ clip = "scaredIn" })
		life.pose = "scared"
	end
	local shut = random() < 0.45
	Body.Add({ clip = shut and "scaredShut" or "scared", times = Times("scared", Between(L.FRET)) })
end
MOODS.scared = { go = Cower }

-- Runs to your own unit frame and cowers there. Without a way there it stays where it is.
MOODS.hide = { go = Cower, begin = function()
	local box = Shy.HUD.Find("shyframes-player")
	local ledges = box and Ground.Top(box) and Ground.Ledges(Body.Tall())
	local ledge = ledges and Ground.At(ledges, Body.x, Body.y)
	local path = ledge and Ground.Path(ledges, ledge, Body.x, Reaches(), box, L.TRIP)
	if not path then return end
	Rise()
	life.ledge = ledge
	Plan(L.HURRY)
	for _, way in ipairs(path) do Go(way) end
	local _, left, right = Ground.Top(box)
	Walk(max(plan.ledge.x0, min(plan.ledge.x1, (left + right) / 2)))
end }

-- Angry at your target: it faces the target's unit frame, or stays as it is without one.
MOODS.angry = { begin = function()
	Rise()
	Plan()
	local box = Shy.HUD.Find("shyframes-target")
	local top, left, right
	if box then top, left, right = Ground.Top(box) end
	if top then Face((left + right) / 2 >= Body.x and 1 or -1) end
	Body.Add({ clip = "braveIn" })
	life.pose = "brave"
end, go = function()
	if life.pose == "brave" and random() < 0.25 then
		-- A little jump at the enemy.
		Rise()
		Body.Add({ clip = "startle" })
		Body.Add({ clip = "startleOut" })
	end
	if life.pose ~= "brave" then
		Body.Add({ clip = "braveIn" })
		life.pose = "brave"
	end
	Body.Add({ clip = "brave", times = Times("brave", Between(L.FRET)) })
end }

-- A jump and a long stare, then another mood.
MOODS.surprised = { begin = function()
	Rise()
	Body.Add({ clip = "startle", hold = 0.6 + 0.8 * random() })
	Body.Add({ clip = "startleOut" })
	life.moody = 0
end, go = Stand }

MOODS.cheer = { go = function()
	if random() < 0.5 then Joy() else Wave() end
end }

MOODS.sleepy = { begin = LieDown, go = Sleep }

-- How likely each mood is, by who you fight.
local ODDS = {
	player = { surprised = 4, scared = 2, hide = 2, angry = 3 },
	mighty = { hide = 4, scared = 4, surprised = 2, angry = 1 },     -- a boss, an elite, or 3 levels above you
	easy = { angry = 2, cheer = 4, sleepy = 4 },                     -- too low to give experience
	equal = { angry = 4, scared = 2, hide = 2, surprised = 2, cheer = 2, sleepy = 1 },
}

local function Known(value) return not issecretvalue(value) and value or nil end

-- A key of ODDS for your target.
local function Foe()
	if not (Known(UnitExists("target")) and Known(UnitCanAttack("player", "target"))) then return "equal" end
	if Known(UnitIsPlayer("target")) then return "player" end
	local rank = Shy.UI.UnitRank("target")
	if rank and rank ~= "rare" then return "mighty" end
	if Known(UnitIsTrivial("target")) then return "easy" end
	local level, mine = Known(UnitLevel("target")), Known(UnitLevel("player"))
	if level and mine and (level < 0 or level >= mine + 3) then return "mighty" end
	return "equal"
end

-- A random mood. The last one is unlikely to come again at once. "hide" is the only one that runs, so not while it stays.
local function Feel()
	local odds, sum, stay = ODDS[Foe()], 0, Staying()
	local function Odds(name)
		if stay and name == "hide" then return 0 end
		return (odds[name] or 0) * (name == life.last and 0.2 or 1)
	end
	for name in pairs(MOODS) do sum = sum + Odds(name) end
	local r = random() * sum
	for name in pairs(MOODS) do
		r = r - Odds(name)
		if r <= 0 and Odds(name) > 0 then return name end
	end
	return "scared"
end

local function Fret()
	local now = GetTime()
	if not life.mood or now >= life.moody then
		life.mood = Feel()
		life.last, life.moody = life.mood, now + Between(L.MOOD)
		local begin = MOODS[life.mood].begin
		if begin then begin() end
		if #Body.queue > 0 then return end
	end
	MOODS[life.mood].go()
end

-- You drag the piece it stands on: it crouches and holds on.
local function Grip()
	if life.pose ~= "scared" then
		Rise()
		Body.Add({ clip = "scaredIn" })
		life.pose = "scared"
	end
	Body.Add({ clip = (ride.vx ^ 2 + ride.vy ^ 2) ^ 0.5 >= RIDE.SHUT * Body.Tall() and "scaredShut" or "scared" })
end

-- After a fight.
local function Relax()
	local was = life.was
	life.was, life.stood = nil, false
	if was == "sleepy" then return Wake() end
	local r = random()
	if r < 0.35 then return Joy() end
	if r < 0.55 then return Wave() end
	Rise()
	if r < 0.8 then return Body.Add({ clip = "stretch" }) end
	Sit()
end

-- What else it does by itself, added by the files after this one. Each entry: name, for the odds in Temper.lua. go() adds the
-- steps, odds how likely it is beside the others, able() (optional) whether it can right now. The last one isn't repeated
-- at once.
Life.ACTS = {}

-- One of them, or nil: none this time.
local function Act(temper)
	if random() >= temper.act then return end
	local sum, able = 0, {}
	for _, act in ipairs(Life.ACTS) do
		local odds = act.odds * (temper.odds[act.name] or 1)
		if act ~= life.act and odds > 0 and (not act.able or act.able()) then
			sum = sum + odds
			able[#able + 1] = { act, odds }
		end
	end
	local r = random() * sum
	for _, a in ipairs(able) do
		r = r - a[2]
		if r <= 0 then
			life.act = a[1]
			return a[1].go
		end
	end
end

local function Decide()
	life.going = false
	Temper.Pass(life.pose == "asleep")
	if life.combat then return Fret() end
	if life.grip then
		if GetTime() < life.grip then return Grip() end
		life.grip = nil
		Rise()
		return Stand()
	end
	local wish = life.wish
	if wish then
		life.wish = nil
		return wish()
	end
	if life.was then return Relax() end
	-- A toy in play decides until it has nothing for the fox to do.
	if Life.toy and Life.toy() then return end
	if life.pose == "asleep" then
		if GetTime() < life.wake then return Sleep() end
		Temper.Clear()
		return Wake()
	end
	local temper = Temper.Now()
	local act = Act(temper)
	if act then return act() end
	if life.pose == "stand" and not life.stood then
		life.stood = true
		return Stand()
	end
	life.stood = false
	local r = random()
	if r < temper.stroll then return Wander() end
	if r < temper.stroll + temper.doze then return LieDown() end
	Sit()
end
Body.onIdle = Decide

-- Moves it as far as the piece under it has moved since the last call. Cheap: it only reads the rectangle of one region.
-- Returns false if that can't be read.
local function Follow()
	if not ride.region then
		ride.region, ride.l = Ground.Region(life.box), nil
		ride.dx, ride.dy, ride.speed, ride.vx, ride.vy = 0, 0, 0, 0, 0
	end
	local region = ride.region
	local l, b, w, h = region:GetRect()
	if not l or issecretvalue(l) or issecretvalue(b) or issecretvalue(w) or issecretvalue(h) then return false end
	local was = ride.l
	if was and not (was == l and ride.b == b and ride.w == w and ride.h == h) then
		local k = region:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local left, right = (l - was) * k, (l + w - was - ride.w) * k
		local rise = (b + h - ride.b - ride.h) * k
		-- When only one end moved, the piece grew or shrank.
		local moved = abs(right - left) <= 1 and left or 0
		local ledge = life.ledge
		ledge.y, ledge.x0, ledge.x1 = ledge.y + rise, ledge.x0 + moved, ledge.x1 + moved
		if life.top then life.top, life.left, life.right = life.top + rise, life.left + left, life.right + right end
		ride.dx, ride.dy = ride.dx + moved, ride.dy + rise
		if moved ~= 0 or rise ~= 0 then Body.Shift(moved, rise) end
	end
	ride.l, ride.b, ride.w, ride.h = l, b, w, h
	return true
end

-- Checks the piece under it: it follows when the piece moves, and falls when it's gone.
local function Look()
	if life.away or Body.dragged or not life.ledge then return true end
	if life.box then Follow() end
	local box = life.box
	if life.going then box = Ground.BoxAt(life.ledge, Body.nowX) end
	if not box then
		-- The bottom of the screen only changes with the screen's size.
		if not life.ledge.floor or Body.nowX > UIParent:GetWidth() then Drop(Body.nowX, Body.nowY) end
		return true
	end
	local top, left, right = Ground.Top(box)
	if top == false then return true end
	-- The piece is gone, too short now, too close to the top of the screen, or it moved while the fox was in the air.
	local gone = not top or top + Body.Tall() > UIParent:GetHeight() + 1
		or (not life.going and (Body.nowX < left - Ground.JOIN or Body.nowX > right + Ground.JOIN))
		or (top == life.top and not life.going and abs(top - Body.y) > 0.35 * Body.Tall())
	if gone then
		Drop(Body.nowX, Body.nowY)
		return true
	end
	if box ~= life.box or not life.top then
		life.box, ride.region = box, nil
	elseif top ~= life.top or left ~= life.left or right ~= life.right then
		-- When only one end moved, the piece grew or shrank.
		local moved = left - life.left
		if abs(right - life.right - moved) > 1 then moved = 0 end
		Body.x, Body.y = Body.x + moved, Body.y + top - life.top
	end
	life.top, life.left, life.right = top, left, right
	return true
end

-- The mouse

-- Clips it can leave at any time, because they begin and end in the same resting pose, and which one that is (life.pose).
local IDLE = { sit = "sit", sitBlink = "sit", stand = "stand", standBlink = "stand", sleep = "asleep", earFlick = "asleep",
	scared = "scared", scaredShut = "scared", brave = "brave" }
-- What is dropped from the queue when it has something else to do. Not `tilt`, which needs its second half.
local SPARE = { sit = true, sitBlink = true, stand = true, standBlink = true, sleep = true, earFlick = true, stretch = true,
	scared = true, scaredShut = true, brave = true, joy = true }

local function Busy() return life.away or life.going or Body.dragged ~= nil end

-- Calls Decide as soon as the clips allow it. life.pose is what it was going to end in, so it changes with what is dropped.
local function Prompt()
	local clip = Body.step and Body.step.clip
	if Body.dragged then return end
	if Busy() or clip == "turn" then
		if Body.Trim() then life.pose = "stand" end
	elseif not clip or IDLE[clip] then
		life.pose = clip and IDLE[clip] or life.pose
		Body.Stop()
		Decide()
		Body.Play()
	elseif Body.Skip(SPARE) then
		life.pose = "stand"
	end
end

local function Wish(what)
	life.wish = what
	Prompt()
end

-- Clips during which a click counts too: it's petted as soon as they allow it. Filled by the files after this one.
Life.SOON = {}

local function Stroke()
	Down()
	Body.Add({ clip = "petIn" })
	Body.Add({ clip = "pet", times = 3 })
	Body.Add({ clip = "petIn", back = true, done = function() life.pets = 0 end })
	Body.Add({ clip = "sit", times = 2 })
end

-- Grumpy: it turns its back to you and sits.
local function Huff()
	Rise()
	Plan()
	Face(-Body.dir)
	Down()
	Body.Add({ clip = "sit", times = 1 })
end

local function Pet()
	local step = Body.step
	local clip = step and step.clip
	local soon = Life.SOON[clip or ""]
	if clip ~= "pet" and not (life.pose == "stand" or life.pose == "sit") then return end
	if Temper.Is("grumpy") then
		-- The first click isn't welcome. The next one is.
		Temper.Set("calm")
		return Wish(Huff)
	end
	Temper.Set("cuddly")
	if clip == "pet" or clip == "petIn" or not clip or IDLE[clip] or soon then
		life.pets = life.pets + 1
		Things.Hearts(life.pets >= L.PETS and 4 or 2)
		if life.pets >= L.PETS then
			life.pets = 0
			return Wish(Joy)
		end
	end
	if clip == "pet" then
		step.times = min(step.times + 2, 14)
	elseif not clip or IDLE[clip] then
		life.pose = clip and IDLE[clip] or life.pose
		Body.Stop()
		Stroke()
		Body.Play()
	elseif soon then
		Wish(Stroke)
	end
end

local function Nudge()
	local now = GetTime()
	life.clicks = now - life.clicked < L.AWAKE and life.clicks + 1 or 1
	life.clicked = now
	local step = Body.step
	if step and step.clip ~= "sleep" and step.clip ~= "earFlick" then return end
	Body.Stop()
	if life.clicks >= 3 then
		life.clicks = 0
		if random() < L.CROSS then Temper.Set("grumpy") else Temper.Clear() end
		Wake()
	else
		Body.Add({ clip = "earFlick" })
		Sleep()
	end
	Body.Play()
end

-- Waves goodbye and is turned off. If it can't right now, it's just turned off.
local function SendHome()
	local function Off()
		Shy.Fox.Set(false)
		Shy.core:Print("The fox went home. Type /shy fox and it comes back.")
	end
	if Busy() or life.combat or life.pose == "asleep" then return Off() end
	Wish(function()
		Down()
		Body.Add({ clip = "waveIn" })
		Body.Add({ clip = "wave", times = 3 })
		Body.Add({ clip = "waveIn", back = true, done = Off })
	end)
end

-- Functions that add buttons to the menu, called with its root after the treat.
Life.MENU = {}

local function AddTricks(root)
	local tricks = root:CreateButton("Tricks")
	for _, trick in ipairs(Life.TRICKS) do
		tricks:CreateButton(trick.text, function()
			Wish(function()
				if trick.ready and not Staying() then trick.ready() end
				trick.go()
			end)
		end)
	end
end

-- The menu opens beside this frame instead of the fox's, which would take it along on a walk.
local spot

local function OpenMenu(owner)
	local tall = Body.Tall()
	spot = spot or CreateFrame("Frame", nil, UIParent)
	spot:SetSize(1.5 * tall, tall)
	spot:ClearAllPoints()
	spot:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", Body.nowX, Body.nowY)
	Shy.UI.ContextMenu(owner, function(root)
		root:CreateTitle("Your fox")
		root:CreateButton("Give a treat", function() Wish(Eat) end):SetPrimary()
		for _, add in ipairs(Life.MENU) do add(root) end
		AddTricks(root)
		root:CreateCheckbox("Stay here", Staying, function() Shy.Settings.Change("Core", "foxStay", not Staying()) end)
		if life.pose == "asleep" then
			root:CreateButton("Wake up", function() Wish(Wake) end)
		else
			root:CreateButton("Take a nap", function() Wish(function() Nap(L.LONG) end) end)
		end
		local color = root:CreateButton("Color")
		for _, coat in ipairs(Shy.Fox.COATS) do
			color:CreateRadio(coat.text, function() return (ns.Saved().coat or "match") == coat.value end, function()
				Shy.Settings.Change("Core", "foxCoat", coat.value)
				-- The color itself is picked in the settings.
				if coat.value == "own" then Shy.Settings.Find("fox color") end
			end)
		end
		root:CreateDivider()
		root:CreateButton("Send home", SendHome):SetTooltip("Type /shy fox and it comes back.")
		root:CreateButton("Fox settings", function() Shy.Settings.Find("fox") end):SetTool("options")
	end, { beside = true, at = spot })
end

local function Click(_, button)
	if button == "RightButton" then
		OpenMenu(Body.frame)
	elseif Busy() then
		return
	elseif life.pose == "asleep" then
		Nudge()
	else
		Pet()
	end
end

-- The clip, the frame and the angle of its picture for the state of a swing (Body.Swing), dt seconds after the last call.
-- A frame is a moment of a full swing: 0 is the middle on the way ahead, a quarter of the frames later it's furthest ahead.
-- The head is in the same place in all of these drawings, so it moves with the angle alone, smoothly on every screen frame.
-- swing.level: the index in SWAYS, 0 for `held`. swing.at: where in the swing its drawing is, 0 to 1. swing.flow: the speed
-- as an angle, so that it goes as far as swing.turn does. It's smoothed, because the speed jumps when the pointer does.
local function Sway(swing, dt, now)
	local beat = (Body.Pull() / (SWING.LONG * Body.Tall())) ^ 0.5
	swing.flow = swing.flow + (swing.spin / beat - swing.flow) * (1 - exp(-dt / 0.05))
	local far, level = (swing.turn ^ 2 + swing.flow ^ 2) ^ 0.5, swing.level
	while SWAYS[level + 1] and far > SWAYS[level + 1].from * (1 + SWAYS.KEEP) do level = level + 1 end
	while level > 0 and far < SWAYS[level].from * (1 - SWAYS.KEEP) do level = level - 1 end
	if level == 0 then
		swing.level, swing.at, swing.frame = 0, nil, nil
		return "held", floor(now * ns.CLIPS.held.rate), SWAYS.HEAD * swing.turn
	end
	local clip = SWAYS[level].clip
	if swing.level ~= level then
		swing.level = level
		Body.Load(clip)
	end
	local n = ns.CLIPS[clip].count
	local to, fast = math.atan2(swing.turn * Body.dir, swing.flow * Body.dir) / (2 * math.pi), SWAYS.FAST * dt
	local at = swing.at or to
	-- The shorter way round.
	at = (at + max(-fast, min(fast, (to - at + 0.5) % 1 - 0.5))) % 1
	swing.at = at
	-- The frame stays until the swing is clearly past it, or an unsteady hand would make it go back and forth.
	if not swing.frame or abs((at * n - swing.frame + n / 2) % n - n / 2) > SWAYS.STAY then swing.frame = floor(at * n + 0.5) % n end
	return clip, swing.frame, SWAYS.HEAD * swing.turn
end

-- Throws it from x, y at vx, vy, in units per second: at most FLING.MOST, and not over the top of the screen. turn: the angle
-- of the swing it was let go in.
local function Hurl(x, y, vx, vy, turn)
	local tall = Body.Tall()
	local speed = (vx * vx + vy * vy) ^ 0.5
	local k = min(1, FLING.MOST * tall / max(1, speed))
	vx, vy = vx * k, min(vy * k, (2 * Body.Pull() * max(0, UIParent:GetHeight() - tall - y)) ^ 0.5)
	if speed >= FLING.HARD * tall then return Fling(x, y, vx, vy, turn) end
	Drop(x, y, vx, vy)
end

-- The piece it stands on
--
-- Ride moves it along in every frame. Look does the rest: it measures the piece again, twice a second.

-- Adds a piece's movement by dx, dy in dt seconds to its smoothed speed. Returns that.
local function Smooth(dx, dy, dt)
	local share = 1 - exp(-dt / 0.05)
	ride.vx, ride.vy = ride.vx + (dx / dt - ride.vx) * share, ride.vy + (dy / dt - ride.vy) * share
	return (ride.vx ^ 2 + ride.vy ^ 2) ^ 0.5
end

-- You drag the piece, by dx, dy in dt seconds. Returns true if it lost its grip.
local function Dragged(dx, dy, dt)
	local tall, speed = Body.Tall(), Smooth(dx, dy, dt)
	if life.combat then return false end
	if speed >= RIDE.GRIP * tall then
		life.grip = nil
		Hurl(Body.nowX, Body.nowY, ride.vx, max(ride.vy, 0) + RIDE.KICK * tall, 0)
		return true
	end
	local begins = not life.grip
	life.grip = GetTime() + RIDE.HOLD
	if begins then
		local step = Body.step
		Prompt()
		-- It wasn't idle: it finishes what it's doing first, quickly.
		if step and Body.step == step then Body.Hurry(RIDE.HURRY) end
	end
	return false
end

-- Ends the current round of the climb quickly, then clings to the wall until LetGo, and climbs what is left.
local function Clutch(climb, now)
	local step = Body.step
	if climb.held or not step or step.clip ~= "climb" then return end
	local played = (now - step.at) * step.rate
	local round = min(step.times, floor(played / step.def.count) + 1)
	local left = step.times - round
	step.times, step.rate = round, step.rate * RIDE.SCRAMBLE
	step.at = now - played / step.rate
	Body.Load("clutch")
	climb.held = { clip = "clutch", times = 1000 }
	local after = { { clip = "clutchIn" }, climb.held, { clip = "clutchIn", back = true } }
	if left > 0 then after[4] = { clip = "climb", times = left, up = step.up } end
	for i, one in ipairs(after) do table.insert(Body.queue, i, one) end
end

local function LetGo(climb, now)
	local held = climb.held
	climb.grip, climb.held, ride.vx, ride.vy = nil, nil, 0, 0
	if held then held.times = Body.step == held and floor((now - held.at) * held.rate / held.def.count) + 1 or 1 end
end

-- The same for the piece whose side it climbs. It goes along with it, and clings to it while you drag it.
-- Returns false when it's not climbing any more.
local function Scale(climb, now)
	local tall, dt = Body.Tall(), now - (climb.at or now)
	climb.at = now
	if now >= (climb.look or 0) then
		climb.look = now + RIDE.CHECK
		local top, left, right = Ground.Top(climb.box)
		if top == false then return true end
		local wall = climb.dir == 1 and left or right
		-- The piece is gone, or it moved between the plan and the jump.
		if not top or (not climb.region and max(abs(wall - climb.wall), abs(top - climb.ledge.y)) > Ground.JOIN) then
			Drop(Body.nowX, Body.nowY)
			return false
		end
		climb.region = climb.region or Ground.Region(climb.box)
	end
	if not climb.region then return true end
	local l, b, r, t = UI.ScreenRect(climb.region)
	if not l then return true end
	local across, up = climb.l and l - climb.l or 0, climb.l and b - climb.b or 0
	local grew = climb.l and max(abs(r - climb.r - across), abs(t - climb.t - up)) > 1
	climb.l, climb.b, climb.r, climb.t = l, b, r, t
	if grew then
		-- It opens or closes under its paws.
		if life.combat then Drop(Body.nowX, Body.nowY) else
			Hurl(Body.nowX, Body.nowY, -climb.dir * Between(RIDE.ASIDE) * tall, RIDE.KICK * tall, 0)
		end
		return false
	end
	local moves = across ~= 0 or up ~= 0
	if moves then
		local ledge = climb.ledge
		ledge.y, ledge.x0, ledge.x1 = ledge.y + up, ledge.x0 + across, ledge.x1 + across
		Body.Shift(across, up, true)
	end
	if dt <= 0 or life.combat then return true end
	if IsMouseButtonDown("LeftButton") and (moves or climb.grip) then climb.grip = now + RIDE.HOLD end
	if not climb.grip then return true end
	if now >= climb.grip then
		LetGo(climb, now)
		return true
	end
	local speed = Smooth(across, up, dt)
	if speed >= RIDE.TIGHT * tall then
		Hurl(Body.nowX, Body.nowY, ride.vx, max(ride.vy, 0) + RIDE.KICK * tall, 0)
		return false
	end
	-- In the jump it can't hold on yet, and past the edge it goes on.
	Clutch(climb, now)
	return true
end

-- Returns false when it's on no piece and nothing fades.
local function Ride()
	local now, tall = GetTime(), Body.Tall()
	if life.climb and not Body.dragged then return Scale(life.climb, now) end
	if life.away or Body.dragged or not life.ledge then return false end
	if now < ride.till and now >= ride.look then
		ride.look = now + RIDE.CHECK
		Tell(Life.LOOK)
		Look()
		if life.away then return false end
		-- A piece appeared where it stands: up on top of that.
		local middle = Body.nowY + 0.4 * tall
		if not life.going and Ground.Covered(Body.nowX, middle, life.box, life.ledge.above) then
			Drop(Body.nowX, Body.nowY, nil, nil, nil, nil, middle)
			return false
		end
	end
	if not life.box then return now < ride.till end
	if not Follow() then return true end
	local moved, rise, dt = ride.dx, ride.dy, now - (ride.at or now)
	local still = moved == 0 and rise == 0
	ride.at = now
	if still and ride.speed == 0 and not life.grip then return true end
	if dt <= 0 then return true end
	ride.dx, ride.dy = 0, 0
	if IsMouseButtonDown("LeftButton") and (not still or life.grip) then
		ride.speed = 0
		return not Dragged(moved, rise, dt)
	end
	ride.vx, ride.vy = 0, 0
	if life.grip and now >= life.grip and not life.combat then Prompt() end
	local speed = rise / dt
	if speed > 0 and speed >= 0.5 * ride.speed then
		ride.speed = max(ride.speed, speed)
		return true
	end
	local fast = ride.speed
	ride.speed = 0
	-- It stopped rising. In a fight it stays on.
	if fast >= RIDE.TOSS * tall and not life.combat then
		local aside = Between(RIDE.ASIDE) * (random() < 0.5 and -1 or 1)
		Hurl(Body.nowX, Body.nowY, aside * tall, min(fast, RIDE.UP * tall), 0)
		return false
	end
	return true
end

-- A piece begins to fade in or out (SHY_VISIBLE).
local function Fades()
	if not Body.Shown() then return end
	local now = GetTime()
	if now >= ride.till then ride.look = now + RIDE.CHECK end
	ride.till = now + RIDE.AFTER
	if rider then rider:Wake() end
end

local function Carry()
	if life.combat then return end
	life.pose, life.going, life.wish = "stand", false, nil
	Things.Caught()
	Leave()
	local from = GetTime()
	-- The pointer's speed. vx, for the swing, is smoothed over about 0.05 seconds. tx and ty, for a throw, over half of that,
	-- so that a short flick counts in full.
	local lastX, lastY, last, vx, tx, ty = nil, nil, from, 0, 0, 0
	local swing = { turn = 0, spin = 0, vx = 0, last = from, flow = 0, level = 0 }
	local angle = 0      -- of the picture
	-- Before a swing or a throw begins: their sheets aren't among those that are always loaded.
	Body.Load("sway")
	Body.Load("tumble")
	Body.Drag(function()
		local scale, now, tall = UIParent:GetEffectiveScale(), GetTime(), Body.Tall()
		local dt = now - last
		local x, y = GetCursorPosition()
		x, y = x / scale, y / scale - L.GRIP * tall
		local down = IsMouseButtonDown("LeftButton")
		if lastX and down and dt > 0 then
			-- exp makes the smoothing the same at every frame rate.
			local nowX, nowY, share = (x - lastX) / dt, (y - lastY) / dt, 1 - exp(-dt / 0.025)
			vx = vx + (nowX - vx) * (1 - exp(-dt / 0.05))
			tx, ty = tx + (nowX - tx) * share, ty + (nowY - ty) * share
		end
		lastX, lastY, last = x, y, now
		if not down then
			y = max(0, y)
			local speed = (tx * tx + ty * ty) ^ 0.5
			if speed < L.THROW[1] * tall then Drop(x, y) else Hurl(x, y, tx, ty, swing.turn) end
			if speed < FLING.HARD * tall then Body.Lean(angle, L.GRIP) end
			return false
		end
		-- By the time it's let go, every piece has been measured again.
		Ground.Refresh()
		Body.Swing(swing, SWING, vx, now)
		local clip, i
		clip, i, angle = Sway(swing, dt, now - from)
		Body.Pose(clip, i, x, y, angle, L.GRIP)
		return true
	end)
end

-- For the files after this one. Each adds steps to the queue, except Drop, Prompt and Wish.
--   life       its state (see the top)          plan       where the queue leaves it. Call Plan(hurry) before Walk, Face or Go
--   Walk(x, close), Face(dir), Go(way)          along a ledge, round, and over one of Ground's ways
--   Rise(), Down(), Sit(), Joy(hops), Nap()     stand up, sit down, sit for a while, hop for joy, sleep
--   Wave(), Huff(), LieDown()                   wave, turn away and sit, lie down to sleep
--   Staying()                                   whether it was told to stay in one place
--   Drop(x, y, vx, vy, air, down)               stops everything and falls from there
--   Wish(what), Prompt()                        calls what(), or decides again, as soon as the clips allow it
--   Reaches(), Settle(ledge), Busy(), Leave()
--   IDLE, SPARE                                 clips that can be left at any time, with their pose; clips dropped when skipping
Life.Moves = { life = life, plan = plan, L = L, Plan = Plan, Walk = Walk, Face = Face, Go = Go, Rise = Rise, Down = Down, Sit = Sit,
	Joy = Joy, Drop = Drop, Wish = Wish, Prompt = Prompt, Reaches = Reaches, Settle = Settle, Busy = Busy, Leave = Leave,
	Between = Between, Times = Times, Nap = Nap, Wave = Wave, Huff = Huff, LieDown = LieDown, Staying = Staying, IDLE = IDLE, SPARE = SPARE }

-- Lists of functions for the files after this one:
--   GONE    called when it's hidden for Edit Mode or told to stay (nil), or turned off (true), to clear what belongs to them
--   FIGHT   called with true as combat starts and false as it ends, before it reacts to that
--   SIZE    called after its size changed
--   LOOK    called every L.LOOK seconds, before it checks its ledge
Life.GONE, Life.FIGHT, Life.SIZE = {}, {}, {}

-- Combat and Edit Mode

local function Fight(on)
	life.combat = on
	if not Body.Shown() then return end
	Body.frame:EnableMouse(not on)
	if on then
		life.mood, life.was = nil, nil
	else
		life.was, life.mood = life.mood, nil
	end
	Tell(Life.FIGHT, on)
	Prompt()
end

local function Save()
	if not Body.Shown() then return end
	local saved = ns.Saved()
	saved.x, saved.y = Body.nowX / UIParent:GetWidth(), Body.nowY
end

-- Edit Mode moves everything it stands on, so it's gone meanwhile and drops back in after.
local function Editing(on)
	if on then
		Save()
		Things.Clear()
		Tell(Life.GONE)
		Body.Hide()
	elseif not Body.Shown() then
		Life.Start()
	end
end

local EVENTS = { "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP", "PLAYER_LOGOUT" }
local events, watch

-- Starts or stops everything that listens.
local function Listen(on)
	if life.listens == on then return end
	life.listens = on
	events = events or CreateFrame("Frame")
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_LOGOUT" then return Save() end
		if event == "PLAYER_LEVEL_UP" then
			-- In a fight it waits until that is over.
			life.wish = function() Joy(3) end
			if not life.combat and Body.Shown() then Prompt() end
			return
		end
		Fight(event == "PLAYER_REGEN_DISABLED")
	end)
	for _, event in ipairs(EVENTS) do
		if on then events:RegisterEvent(event) else events:UnregisterEvent(event) end
	end
	if on then
		Shy:On("SHY_HUD_LAYOUT", Editing)
		Shy:On("SHY_VISIBLE", Fades)
	else
		Shy:Off("SHY_HUD_LAYOUT", Editing)
		Shy:Off("SHY_VISIBLE", Fades)
	end
end

local function Watch()
	if watch then return watch:Wake() end
	local frame = Body.frame
	frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnClick", Click)
	frame:SetScript("OnDragStart", Carry)
	watch = Shy.Driver(frame, "pet: the ledge under it", function()
		Tell(Life.LOOK)
		Body.Tidy()
		if not life.combat and life.pose ~= "asleep" and not Body.dragged then Ground.Refresh() end
		return Look()
	end, nil, L.LOOK)
	-- A frame for itself: Body's drivers use the OnUpdate of the other.
	rider = Shy.Driver(CreateFrame("Frame", nil, frame), "pet: rides the piece under it", Ride)
end

-- Shows it, falling from x, y. nil: from just above where it was last. It waves once it's down.
function Life.Start(x, y)
	Listen(true)
	if Shy.HUD.IsUnlocked() then return end   -- it comes when Edit Mode closes
	local saved, wide, high = ns.Saved(), UIParent:GetSize()
	if not x then
		x = (saved.x or 0.62) * wide
		y = saved.y and saved.y + Body.Tall() or high / 2
	end
	x, y = max(0, min(wide, x)), max(0, min(high, y))
	Body.Show(x, y, x > wide / 2 and -1 or 1)
	life.pose, life.stood, life.ledge, life.box, life.grip, life.climb = "stand", false, nil, nil, nil, nil
	life.mood, life.was, life.wish, life.pets = nil, nil, Wave, 0
	life.combat = InCombatLockdown()
	Body.frame:EnableMouse(not life.combat)
	Watch()
	Drop(x, y)
end

function Life.Stop()
	Save()
	Listen(false)
	Body.Hide()
	if watch then
		watch:Rest()
		rider:Rest()
	end
	Things.Free()
	Tell(Life.GONE, true)
	Body.Free()
end

-- Called after the "foxStay" setting changed. Told to stay, it stops where it is and sits down. A toy is put away, because
-- playing takes it all over the screen.
function Life.Stay()
	if not (Staying() and Body.Shown()) then return end
	Tell(Life.GONE)
	if life.combat or life.pose == "asleep" then return end
	Wish(function()
		Down()
		Body.Add({ clip = "tilt", hold = 1 })
		Body.Add({ clip = "tilt", back = true })
	end)
end

-- The pieces and ledges around it, as text (Ground.Describe).
function Life.Describe() return Ground.Describe(Body.Tall()) end

function Life.Resize()
	Body.Resize()
	Tell(Life.SIZE)
	-- A walk or climb was planned for the old size.
	if Body.Shown() and Busy() and not Body.dragged then Drop(Body.nowX, Body.nowY) end
end
