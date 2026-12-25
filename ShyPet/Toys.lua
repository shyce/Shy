-- The fox's toys: the toy's frame, how it's thrown, bounces and rolls, and what the fox does with it. The ball is described
-- here, the yarn in Yarn.lua.
--
--   Left button   takes the toy. Let go while moving, it's thrown, and the fox gets it
--   Right-click   puts it away
-- In combat clicks go through it, and the fox leaves it where it is.
--
-- Nothing is made before the first toy is taken out of the menu. A thrown toy moves along a path: a list of flights and
-- rolls, each computed once when it begins, so a frame only evaluates its formula. The one per-frame script rests while the
-- toy lies still, and while the fox holds it (Body.onDraw moves it then).
--
-- For Yarn.lua, ns.Toys has:
--   KINDS       the toys, by name. A kind is a table:
--     text, away      its menu entries               clips    the clips it needs. Without one of them it isn't offered
--     size            its width in fox heights       turning, light   its two pictures' texture coordinates
--     keep            the share of its speed a bounce keeps           drag     how fast it slows down as it rolls
--     games           { odds, fn(goalX) } for each thing the fox does with it. fn adds the steps and returns true, or adds none
--     hand()          optional: the fox can decide while you hold it. Returns true if it added steps
--     carry()         optional: the same while he has it in his mouth
--     take()          optional: you took it from him. Returns true if he holds on to it
--     pull(now)       optional: called every frame while toy.pulled is set
--     free()          optional: ends what it does with the fox, before the toy falls or is put away
--     moved(ends, x)  optional: called when a flight or a roll of its path ends (see path.ends), with the x where it does
--     held()          optional: called when someone takes it, or it's put away
--   toy, play, path   its state, see below
--   and the functions listed at the end of this file

local _, ns = ...
local UI, Body, Ground, Life, Things = Shy.UI, ns.Body, ns.Ground, ns.Life, ns.Things
local Moves = Life.Moves
local life, plan = Moves.life, Moves.plan
local Between, Times = Moves.Between, Moves.Times
local floor, max, min, abs, sqrt, huge, random = math.floor, math.max, math.min, math.abs, math.sqrt, math.huge, math.random

local Toys = {}
ns.Toys = Toys

-- In fox heights, except where it says otherwise. Speeds are per second.
--   SPEED   the most speed of a throw          SMOOTH  seconds the pointer's speed is averaged over
--   SOFT    let go slower than this, the fox plays with it where it is instead of bringing it back
--   LOW     a bounce with less speed than this turns into a roll       STILL   a roll slower than this stops
--   SLIP    the least speed it rolls with behind a piece (see Stretch)
--   SIDE    how far past a ledge's end (o.x0, o.x1) the piece goes on, as in Ground.lua
--   WALL    the share of its speed it keeps when it hits a side       OUT   its speed when it hops out of a piece
--   MOUTH   the toy's middle from the mouth that holds it, ahead and up       SNAP   seconds until it's there
--   AHEAD   how far ahead of him the toy's middle has to be for a clip. Without an entry the mouth's place counts
--   NEAR    how far off it can be and still be touched      OFF   how far off he may stand when he starts
--   SHADE   the shadow's width as a share of the toy's, its height as a share of that, and its opacity
--   PICK    how much larger the mouse area is on each side, in units      FILL  the toy's width as a share of its cell in PetToys
local T = { SPEED = 24, SMOOTH = 0.05, SOFT = 2, LOW = 1.1, STILL = 0.15, SLIP = 1.8, SIDE = 0.30, WALL = 0.55, OUT = 8,
	MOUTH = { 0.028, -0.06 }, SNAP = 0.12, AHEAD = { bat = 0.49, nose = 0.49, grab = 0.49, pounce = 0.83 }, NEAR = 0.45,
	OFF = 0.22, SHADE = { 1.15, 0.26, 0.42 }, PICK = 5, FILL = 0.962 }

-- How the fox plays.
--   HURRY, RUN   how much faster than usual he walks and runs after it      BACK, TROT   ... when he brings it
--   TRIP    the most ways from ledge to ledge to it          ACT     how likely he starts by himself (see Life.ACTS)
--   LEAPS   how many more he may take with leaps where hops and climbs don't get him there (Ground.Toward)
--   BRING   the chance that he brings back what you threw. Otherwise he keeps it and plays alone
--   MISS    the chance that he snaps too late at a ball in the air
--   GAMES   how many things in a row he does with it alone   MOST    after how many he's tired      PAUSE   seconds he rests then
--   NAP     the chance that he sleeps then                   TIRES   how much energy it costs him (Temper.lua)
--   CLOSE   how close he comes to your hand, in fox heights
--   ASKS    how often he asks you to throw before he gives up
local P = { HURRY = 2.4, RUN = 1.35, BACK = 1.9, TROT = 1.15, TRIP = 8, LEAPS = 3, ACT = 3, BRING = 0.75, MISS = 0.15, GAMES = { 2, 5 }, MOST = { 8, 13 },
	PAUSE = { 40, 90 }, NAP = 0.25, TIRES = 0.25, CLOSE = 1.3, ASKS = 4 }

local ART = "Interface\\AddOns\\ShyPet\\Media\\PetToys"
local SHADOW = "Interface\\AddOns\\ShyPet\\Media\\PetShadow"

Toys.KINDS = { ball = { text = "Play with a ball", away = "Put the ball away", size = 0.34, keep = 0.62, drag = 1.5,
	turning = { 0, 0.5, 0, 0.5 }, light = { 0.5, 1, 0, 0.5 },
	clips = { "perk", "stalkIn", "stalk", "pounce", "bat", "nose", "grab", "lookUp", "leap", "pant" } } }

-- kind    one of KINDS, nil while none is out
-- mode    "still"   lies on a ledge           "loose"   flies or rolls along `path`
--         "hand"    you hold it                "mouth", "paws"   the fox has it there
--         "inside"  his picture has it drawn, so the toy's pictures are hidden          Yarn.lua adds others
-- x, y    its middle, r its radius, turn its rotation       vx, vy   the pointer's speed while you hold it
-- box, top, left, right   the piece it lies on and where that was, for Look
-- goalX, goalY, goalAt    where its path ends (goalY: the ledge) and when
-- pulled  you hold it while it's in his mouth
local toy = { x = 0, y = 0, vx = 0, vy = 0, turn = 0, r = 1 }

-- want     "fetch": bring it to you. "alone": play by himself. "wait": it lies before you, throw it. nil: he isn't playing
-- left     how many games he still plays alone         asks    how often he asked you
-- done     how much he has played, tired at play.most   rested  until when he doesn't start by himself
-- watched  he has watched this throw already           lost    how often he couldn't get to it
-- wake     the toy was moved by you, so it wakes him   aim     where it was in your hand when he set out for it
local play = { done = 0, most = 10, left = 0, asks = 0, lost = 0, rested = 0 }

local frame, driver
local tall, tallAt = 44, 0        -- the fox's height, read when a toy is taken or moved

-- The path

-- The flight or roll the toy is on. x, y, vx, vy, turn: at the time `from`. spin: radians a second in the air. to: when it
-- ends. rolls: on the ground, else in the air. still: it's at rest. ledge: what it rolls on, or lands on.
-- ends: how it ends: "land" on the ledge; "side", "top" of the screen; "wall", the screen's side on the ground; "edge" of the
-- ledge; "cross", where a piece begins or stops covering the ledge; "stop"
-- slow: how much speed it loses a second as it rolls
local path = {}
local ahead = {}      -- a copy that runs ahead in time, to know where the toy will be

local world = { wide = 0, high = 0, pull = 0, ledges = {} }     -- read once per throw
local FLOOR = { x0 = 0, x1 = 0, y = 0, from = 0, to = 0, boxes = {}, floor = true }  -- the whole bottom of the screen
local ledgesAt = -huge

-- The ledges, looked up at most twice a second.
local function Ledges()
	local now = GetTime()
	if now - ledgesAt >= Moves.L.LOOK then
		ledgesAt, world.ledges = now, Ground.Ledges(Body.Tall())
	end
	return world.ledges
end

-- The speed for a hop from s.x, s.y to x on a ledge, and how long it takes: as high as it needs to be, and long enough that
-- it isn't faster than T.OUT sideways.
local function Hop(s, ledge, x)
	local down = s.y - ledge.y - toy.r
	local up = sqrt(2 * world.pull * (max(0, -down) + 0.12 * tall))
	local time = max((up + sqrt(max(0, up * up + 2 * world.pull * down))) / world.pull, abs(x - s.x) / (T.OUT * tall))
	return (x - s.x) / time, world.pull * time / 2 - down / time, time
end

-- Pieces have no sides for the toy: it passes behind them, and only the screen's sides stop it. Where a piece covers the
-- edge it rolls on, the fox can't get to it. So it doesn't slow down there, and rolls until it's in the open again.

-- Whether x on the level of `ledge` is open. If so, also the end of the open part in the direction dir and its ledge. If not,
-- the closest x in that direction where an open part begins, or nil.
local function Stretch(ledge, x, dir)
	local reach, nearest = T.SIDE * tall, nil
	for _, o in ipairs(world.ledges) do
		if not o.tight and abs(o.y - ledge.y) <= Ground.LEVEL then
			local from, to = o.x0 - reach, o.x1 + reach
			if x >= from and x <= to then return true, dir > 0 and to or from, o end
			local at = dir > 0 and from or to
			if (at - x) * dir > 0 and (not nearest or (nearest - at) * dir > 0) then nearest = at end
		end
	end
	return false, nearest
end

-- For a flight that comes down at the bottom of the screen, `time` after it began: the time, how it ends and the ledge. If
-- pieces cover the whole bottom, it hops onto the closest ledge instead.
local function Bottom(s, time)
	for _, o in ipairs(world.ledges) do
		if o.floor and not o.tight then return time, "land", FLOOR end
	end
	local reach, x = T.SIDE * tall, s.x + s.vx * time
	local o, at = Ground.Under(world.ledges, x, s.y)
	if not o then return time, "land", FLOOR end
	local far = abs(at - s.x)
	for _, e in ipairs(world.ledges) do
		if not e.tight and e.y + toy.r > s.y and e.y - s.y < far and s.x >= e.x0 - reach and s.x <= e.x1 + reach then
			o, at, far = e, s.x, e.y - s.y
		end
	end
	s.vx, s.vy, time = Hop(s, o, at)
	return time, "land", o
end

-- Computes how a flight ends.
local function Flight(s)
	local r, g = toy.r, world.pull
	local reach, up = T.SIDE * tall, s.vy * s.vy + 2 * g * (s.y - r)
	local best, ends, ledge = (s.vy + sqrt(max(0, up))) / g, "land", FLOOR
	for _, o in ipairs(world.ledges) do
		up = s.vy * s.vy + 2 * g * (s.y - o.y - r)
		-- Not between the pieces of a stack, where the fox doesn't go.
		if up > -0.01 and not o.tight then
			local t = (s.vy + sqrt(max(0, up))) / g
			if t > -0.001 and (t < best - 0.0001 or (t < best + 0.0001 and ledge == FLOOR)) then
				local x = s.x + s.vx * t
				if x >= o.x0 - reach and x <= o.x1 + reach then best, ledge = t, o end
			end
		end
	end
	if ledge == FLOOR then best, ends, ledge = Bottom(s, best) end
	local side = s.vx > 0 and (world.wide - r - s.x) / s.vx or s.vx < 0 and (r - s.x) / s.vx or huge
	if side < best then best, ends = max(0, side), "side" end
	local top = world.high - r - s.y
	if s.vy > 0 and s.vy * s.vy > 2 * g * top then
		local t = (s.vy - sqrt(max(0, s.vy * s.vy - 2 * g * top))) / g
		if t < best then best, ends = max(0, t), "top" end
	end
	s.rolls, s.ends, s.ledge, s.to = false, ends, ledge, s.from + max(0, best)
end

-- Computes how a roll on s.ledge ends. landed: it begins where a flight came down.
local function Roll(s, landed)
	local dir = s.vx > 0 and 1 or -1
	local open, at, on = Stretch(s.ledge, s.x, dir)
	if open then
		s.ledge = on
	elseif abs(s.vx) < T.SLIP * tall then
		-- It keeps its direction. Only if it fell straight down, it goes to the closer open part.
		local _, other = Stretch(s.ledge, s.x, -dir)
		if landed and other and abs(s.vx) < 1 and (not at or abs(other - s.x) < abs(at - s.x)) then dir, at = -dir, other end
		if at or other then s.vx = dir * T.SLIP * tall else open = true end
	end
	local o, v = s.ledge, abs(s.vx)
	local slow, ends = open and toy.kind.drag * tall or 0, "cross"
	local last = dir > 0 and o.to or o.from
	if not at or (at - last) * dir > -1 then
		at, ends = last, "edge"
		if last < toy.r or last > world.wide - toy.r then at, ends = dir > 0 and world.wide - toy.r or toy.r, "wall" end
	end
	local far = max(0, (at - s.x) * dir)
	s.rolls, s.vy, s.y, s.slow = true, 0, o.y + toy.r, slow
	if v * v <= 2 * slow * far or v == 0 then
		s.ends, s.to = "stop", s.from + (slow > 0 and v / slow or 0)
	else
		s.ends, s.to = ends, s.from + (slow > 0 and (v - sqrt(v * v - 2 * slow * far)) / slow or far / v)
	end
end

-- Where it is at `now`: x, y, turn.
local function At(s, now)
	if s.still then return s.x, s.y, s.turn end
	local t = now - s.from
	if s.rolls then
		local x = s.vx * t - (s.vx > 0 and 0.5 or -0.5) * s.slow * t * t
		return s.x + x, s.y, s.turn - x / toy.r
	end
	return s.x + s.vx * t, s.y + s.vy * t - world.pull * t * t / 2, s.turn + s.spin * t
end

-- Goes to the end of the current flight or roll and computes the next.
local function Onward(s)
	local t, ends = s.to - s.from, s.ends
	s.x, s.y, s.turn = At(s, s.to)
	s.from = s.to
	if s.rolls then
		s.vx = ends == "stop" and 0 or s.vx - (s.vx > 0 and 1 or -1) * s.slow * t
		if ends == "stop" then
			s.still, s.to = true, huge
		elseif ends == "wall" then
			s.vx = -s.vx * T.WALL
			Roll(s)
		elseif ends == "cross" then
			s.x = s.x + (s.vx > 0 and 0.1 or -0.1)
			Roll(s)
		else
			s.x, s.spin = s.x + (s.vx > 0 and 0.1 or -0.1), -s.vx / toy.r
			Flight(s)
		end
		return
	end
	s.vy = s.vy - world.pull * t
	if ends == "side" then
		s.vx, s.spin = -s.vx * T.WALL, -s.spin * T.WALL
	elseif ends == "top" then
		s.vy = -s.vy * T.WALL
	else
		s.y = s.ledge.y + toy.r
		s.vx, s.vy = s.vx * 0.82, -s.vy * toy.kind.keep
		s.spin = -s.vx / toy.r
		if s.vy < T.LOW * tall then
			if abs(s.vx) >= T.STILL * tall or not Stretch(s.ledge, s.x, 1) then return Roll(s, true) end
			s.vx, s.vy, s.still, s.to = 0, 0, true, huge
			return
		end
	end
	Flight(s)
end

local function Copy(from, to)
	to.x, to.y, to.vx, to.vy, to.turn, to.spin = from.x, from.y, from.vx, from.vy, from.turn, from.spin
	to.from, to.to, to.rolls, to.still, to.ledge, to.ends = from.from, from.to, from.rolls, from.still, from.ledge, from.ends
	to.slow = from.slow
end

-- The frame

-- Moves the toy. high: how far its lower edge is above the ground its shadow falls on. nil: no shadow.
local function Put(x, y, turn, high)
	toy.x, toy.y = x, y
	frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
	if turn ~= toy.turn then
		toy.turn = turn
		frame.turning:SetRotation(turn)
	end
	local wide = 2 * toy.r
	local shade = high and high < wide and max(0, high) or nil
	if shade ~= toy.shade then
		if shade then
			if not toy.shade then frame.shade:Show() end
			frame.shade:SetPoint("CENTER", frame, "CENTER", 0, 1 - toy.r - shade)
			frame.shade:SetAlpha(T.SHADE[3] * (1 - shade / wide))
		else
			frame.shade:Hide()
		end
		toy.shade = shade
	end
end

local function Level(over) frame:SetFrameLevel(Body.frame:GetFrameLevel() + over) end

-- Shows or hides the pictures. The mouse area stays.
local function Paint(on)
	frame.turning:SetShown(on)
	frame.light:SetShown(on)
end

local function Measure()
	tall = Body.Tall()
	toy.r = toy.kind.size * tall / 2
	world.wide, world.high = UIParent:GetSize()
	world.pull, FLOOR.x1, FLOOR.to = Body.Pull(), world.wide, world.wide
end

-- Notes the piece it came to rest on.
local function Rest()
	toy.mode, toy.ledge = "still", path.ledge
	local box = Ground.BoxAt(path.ledge, toy.x)
	toy.box = box
	if box then toy.top, toy.left, toy.right = Ground.Top(box) end
end

-- Sends the toy off from x, y with a speed in units per second.
local function Launch(x, y, vx, vy)
	Measure()
	Ledges()
	Body.onDraw = nil
	Level(2)
	Paint(true)
	toy.mode, toy.pulled = "loose", nil
	local s = path
	s.x, s.y = max(toy.r, min(world.wide - toy.r, x)), max(toy.r, min(world.high - toy.r, y))
	s.vx, s.vy, s.turn, s.spin, s.from, s.still = vx, vy, toy.turn, -vx / toy.r, GetTime(), false
	Flight(s)
	-- To its end. A path is a few dozen bounces at most.
	Copy(s, ahead)
	for _ = 1, 200 do
		if ahead.still then break end
		Onward(ahead)
	end
	toy.goalX, toy.goalY, toy.goalAt = ahead.x, ahead.ledge.y, ahead.from
	driver:Wake()
end

-- Lets it fall from where it is.
local function Fall()
	local vx = toy.mode == "loose" and path.vx or 0
	Launch(toy.x, toy.y, vx, 0)
end

-- The pointer's place for the toy's middle, and whether the button is still down. Updates toy.vx, toy.vy.
local function Track(now)
	local scale = UIParent:GetEffectiveScale()
	local x, y = GetCursorPosition()
	x, y = x / scale + toy.grabX, y / scale + toy.grabY
	x, y = max(toy.r, min(world.wide - toy.r, x)), max(toy.r, min(world.high - toy.r, y))
	local down = IsMouseButtonDown("LeftButton")
	-- As the button is let go the pointer can already be standing still, so that frame doesn't count.
	if down and now > toy.last then
		local dt = now - toy.last
		local share = min(1, dt / T.SMOOTH)
		toy.vx = toy.vx + ((x - toy.handX) / dt - toy.vx) * share
		toy.vy = toy.vy + ((y - toy.handY) / dt - toy.vy) * share
	end
	toy.handX, toy.handY, toy.last = x, y, now
	return x, y, down
end

-- The speed to throw with, at most `most` fox heights a second.
local function Speed(most)
	local v = sqrt(toy.vx * toy.vx + toy.vy * toy.vy)
	local k = min(1, most * tall / max(1, v))
	return toy.vx * k, toy.vy * k, v * k
end

-- You let go of it.
local function Let(x, y)
	local vx, vy, v = Speed(T.SPEED)
	-- Put on a piece, it hops onto the top of it, as the fox does.
	if v < T.SOFT * tall then
		local o, at = Ground.Under(Ledges(), x, y, world.high)
		if o then o, at = Ground.Rest(world.ledges, o, at) end
		if o and o.y > y - toy.r then
			vx, vy = Hop({ x = x, y = y }, o, at)
		end
	end
	Launch(x, y, vx, vy)
	play.watched, play.wake, play.lost, play.asks = false, true, 0, 0
	if v < T.SOFT * tall then
		play.want, play.left = "alone", random(1, 3)
	else
		play.want = "fetch"
	end
	Moves.Prompt()
end

-- Every frame while the toy moves or you hold it. Returns true while it does.
local function Move()
	local now = GetTime()
	if toy.pulled then return toy.kind.pull(now) end
	if toy.mode == "hand" then
		local x, y, down = Track(now)
		if not down then
			Let(x, y)
			return true
		end
		if x ~= toy.x or y ~= toy.y then Put(x, y, toy.turn) end
		return true
	end
	if toy.mode ~= "loose" then return false end
	while path.to <= now do
		if toy.kind.moved then toy.kind.moved(path.ends, (At(path, path.to))) end
		Onward(path)
	end
	local x, y, turn = At(path, now)
	Put(x, y, turn, (path.rolls or path.still or path.ends == "land") and y - toy.r - path.ledge.y or nil)
	if path.still then
		Rest()
		return false
	end
	return true
end

-- In his mouth or paws

-- The clips he can have it in his mouth for. In any other it falls.
local HOLDS = {}
for _, clip in ipairs({ "stand", "standBlink", "walkStart", "walk", "walkStop", "runIn", "run", "runOut", "turn", "sitDown", "sit",
	"sitBlink", "tilt", "petIn", "pet", "lie", "sleep", "earFlick", "jump", "climb", "haul", "hopOff", "hopAir", "hopLand", "held", "joy", "grab",
	"leap", "perk", "lookUp", "tugIn" }) do HOLDS[clip] = true end

-- Body.onDraw while he has it.
local function Follow()
	local clip = Body.step and Body.step.clip or "held"
	local mouth = toy.mode == "mouth"
	if not (mouth and HOLDS or toy.kind.inside)[clip] then
		play.want = nil
		return Fall()
	end
	local x, y
	if mouth then
		x, y = Body.Mouth()
		x, y = x + T.MOUTH[1] * tall * Body.dir, y + T.MOUTH[2] * tall
	else
		x, y = Body.Paws()
	end
	local share = 1 - (GetTime() - toy.heldAt) / T.SNAP
	if share > 0 then x, y = x + toy.offX * share, y + toy.offY * share end
	if not mouth then x = max(toy.r, min(world.wide - toy.r, x)) end
	-- Never into the ground he stands on.
	Put(x, max(y, Body.nowY + toy.r), toy.turn)
end

-- The fox has it from now on: in "mouth", "paws" or "inside". It moves there from where it is.
local function Hold(mode)
	toy.offX, toy.offY = 0, 0
	local x, y = toy.x, toy.y
	toy.mode, toy.heldAt = mode, -huge
	Body.onDraw = Follow
	Follow()
	if toy.mode ~= mode then return end
	toy.offX, toy.offY, toy.heldAt = x - toy.x, y - toy.y, GetTime()
	Paint(mode ~= "inside")
	Follow()
	if toy.kind.held then toy.kind.held() end
	if not toy.pulled then driver:Rest() end
end

-- You

-- Only you have it from now on.
local function ToHand()
	toy.mode, toy.pulled, play.want, Body.onDraw = "hand", nil, nil, nil
	Paint(true)
	Level(2)
	driver:Wake()
end

local function Take()
	if life.combat or toy.mode == "hand" or toy.pulled then return end
	Measure()
	local scale, now = UIParent:GetEffectiveScale(), GetTime()
	local x, y = GetCursorPosition()
	toy.grabX, toy.grabY = toy.x - x / scale, toy.y - y / scale
	toy.handX, toy.handY, toy.vx, toy.vy, toy.last = toy.x, toy.y, 0, 0, now
	play.asks, play.lost = 0, 0
	if toy.kind.take and toy.kind.take() then
		toy.pulled = true
	else
		ToHand()
		Put(toy.x, toy.y, toy.turn)
		if toy.kind.held then toy.kind.held() end
	end
	driver:Wake()
	if life.pose ~= "asleep" then Moves.Prompt() end
end

-- Puts the toy away.
local function Away()
	local kind = toy.kind
	if not kind then return end
	if kind.free then kind.free() end
	if kind.held then kind.held(true) end
	Body.onDraw, Life.toy = nil, nil
	toy.kind, toy.mode, toy.pulled, play.want = nil, nil, nil, nil
	driver:Rest()
	frame:Hide()
	UI.Mipped(frame.turning, nil)
	UI.Mipped(frame.light, nil)
	UI.Mipped(frame.shade, nil)
end

local function Build()
	frame = CreateFrame("Button", nil, UIParent)
	Toys.frame = frame
	frame:Hide()
	frame:SetFrameStrata("HIGH")
	frame.shade = frame:CreateTexture(nil, "BACKGROUND")
	frame.turning = frame:CreateTexture(nil, "ARTWORK", nil, 0)
	frame.light = frame:CreateTexture(nil, "ARTWORK", nil, 1)
	for _, art in ipairs({ frame.shade, frame.turning, frame.light }) do
		art:SetSnapToPixelGrid(false)
		art:SetTexelSnappingBias(0)
	end
	frame.turning:SetPoint("CENTER")
	frame.light:SetPoint("CENTER")
	frame:SetHitRectInsets(-T.PICK, -T.PICK, -T.PICK, -T.PICK)
	frame:RegisterForClicks("RightButtonUp")
	frame:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then Take() end end)
	frame:SetScript("OnClick", function(_, button) if button == "RightButton" then Away() end end)
	driver = Shy.Driver(frame, "pet: a toy that moves", Move)
	Toys.driver = driver
end

local function Size()
	if not toy.kind then return end
	Measure()
	frame:SetSize(2 * toy.r, 2 * toy.r)
	local cell = 2 * toy.r / T.FILL
	frame.turning:SetSize(cell, cell)
	frame.light:SetSize(cell, cell)
	frame.shade:SetSize(2 * toy.r * T.SHADE[1], 2 * toy.r * T.SHADE[1] * T.SHADE[2])
	frame.shade:Hide()
	toy.shade = nil
	if toy.mode == "still" or toy.mode == "loose" then Fall() end
end

-- What the fox does with it

-- The steps are added at once, so a place or a time further on is worked out from `plan` and the queue.

-- How long the queue takes from step `from` on, in seconds. Flights are estimated.
local function Lasts(from)
	local sum = 0
	for i = from, #Body.queue do
		local s = Body.queue[i]
		local clip = ns.CLIPS[s.clip]
		sum = sum + (s.fly and 0.6 or clip.count * (s.times or 1) / (s.rate or clip.rate) + (s.hold or 0))
	end
	return sum
end

local function Hit(name) return ns.CLIPS[name].hit or floor(ns.CLIPS[name].count / 2) end

-- How far ahead of a clip's start, and how high, the toy has to be in the frame that touches it, in units.
local function Reach(name)
	local n = (ns.CLIPS[name].first + Hit(name) - 1) * 4 + 1
	local far = T.AHEAD[name]
	return far and far * tall or ns.HELD[n] * Body.scale, ns.HELD[n + 1] * Body.scale
end

-- Gets up and calls Plan. Returns the ledges, or nil if he isn't on one any more and falls.
local function Ready(hurry, run)
	tall = Body.Tall()
	local ledges = Ledges()
	local ledge = Ground.At(ledges, Body.x, Body.y)
	if not ledge then
		Moves.Drop(Body.x, Body.y)
		return nil
	end
	life.ledge = ledge
	Moves.Rise()
	Moves.Plan(hurry)
	plan.run = run
	return ledges
end

local function FaceTo(x)
	if abs(x - plan.x) > 0.1 * tall then Moves.Face(x > plan.x and 1 or -1) end
end

-- Goes to the side of x from where a clip touches the toy there, and faces it. off: how far from the right place he may
-- stand. Returns false, with nothing added, if there is no room for him on either side.
local function Approach(x, name, off)
	local reach, ledge = Reach(name), plan.ledge
	local best, dir, least
	for way = -1, 1, 2 do
		local want = x - way * reach
		local at = max(ledge.x0, min(ledge.x1, want))
		if abs(at - want) <= (off or T.OFF) * tall then
			local far = abs(at - plan.x)
			local arrives = far < 0.1 * tall and plan.dir or at > plan.x and 1 or -1
			local cost = far + 3 * abs(at - want) + (arrives ~= way and tall or 0)
			if not least or cost < least then best, dir, least = at, way, cost end
		end
	end
	if not best then return false end
	Moves.Walk(best, true)
	Moves.Face(dir)
	return true
end

-- For a hit(): whether the toy is where the current clip touches it. dir, reach: the direction and distance expected.
local function Touches(name)
	if life.combat or not (toy.mode == "still" or toy.mode == "loose") then return false end
	local far, up = Reach(name)
	-- On the ground the paw or the nose comes to it, so only its place along the ledge counts.
	if T.AHEAD[name] then up = toy.r end
	return abs(toy.x - Body.x - Body.dir * far) < T.NEAR * tall + toy.r and abs(toy.y - Body.y - up) < T.NEAR * tall + toy.r
end

-- Sends it off with a speed in fox heights per second.
local function Kick(vx, vy)
	play.watched = false
	Launch(toy.x, toy.y, vx * tall, vy * tall)
end

-- Stops for as long as the toy still moves after he has arrived.
local function Await(from)
	local left = toy.mode == "loose" and toy.goalAt - GetTime() - Lasts(from) or 0
	if left > 0.15 then
		Body.Add({ clip = "perk", hold = min(2.5, left) })
		Body.Add({ clip = "perk", back = true })
	end
end

-- The games. Each goes to the toy at x and does one thing with it.

local function Pounce(x)
	if not Approach(x, "pounce") then return false end
	Await(1)
	Body.Add({ clip = "stalkIn" })
	Body.Add({ clip = "stalk", times = random(1, 3) })
	-- The clip moves him forward, maybe onto the next piece of the ledge, so it's handled like a walk.
	local ledge, under = plan.ledge, false
	Body.Add({ clip = "pounce", rest = true, start = function() life.going = true end, hit = function()
		if not Touches("pounce") then return end
		under = true
		Launch(toy.x, toy.y, 0, 0)
	end, done = function()
		Moves.Settle(ledge)
		if not under or life.combat or toy.mode ~= "still" and toy.mode ~= "loose" then return end
		if random() < 0.35 then
			Kick(Body.dir * (2.5 + 2.5 * random()), 1.5 + 2 * random())        -- it slips out from under his paws
		else
			Kick(Body.dir * 0.6, 0)
		end
	end })
	return true
end

local function Bat(x)
	if not Approach(x, "bat") then return false end
	Await(1)
	Body.Add({ clip = "bat", hit = function()
		if Touches("bat") then Kick(Body.dir * (3 + 5 * random()), 0.8 + 3 * random()) end
	end })
	return true
end

local function Nose(x)
	if not Approach(x, "nose") then return false end
	Await(1)
	Body.Add({ clip = "nose", hit = function()
		if Touches("nose") then Kick(Body.dir * (0.2 + 0.9 * random()), 5.5 + 2 * random()) end
	end })
	return true
end

local function Bite(name)
	return function()
		if not Touches(name) then return end
		Hold("mouth")
		if name == "leap" then Things.Hearts(2) end
	end
end

local function Grab(x, off)
	if not Approach(x, "grab", off) then return false end
	Await(1)
	Body.Add({ clip = "grab", hit = Bite("grab") })
	return true
end

Toys.KINDS.ball.games = { { 4, Bat }, { 3, Nose }, { 4, Pounce }, { 2, Grab } }

-- Lays it down in front of him.
local function LayDown(after)
	Body.Add({ clip = "grab", back = true, hit = function()
		if toy.mode ~= "mouth" then return end
		Launch(toy.x, toy.y, 0, 0)
		if after then after() end
	end })
end

-- One of the toy's games that there is room for, or false.
local function Game(x)
	local games, sum = toy.kind.games, 0
	for _, g in ipairs(games) do sum = sum + (g ~= play.last and g[1] or 0) end
	local r, first = random() * sum, 1
	for i, g in ipairs(games) do
		r = r - (g ~= play.last and g[1] or 0)
		if r <= 0 then
			first = i
			break
		end
	end
	for i = 0, #games - 1 do
		local g = games[(first + i - 1) % #games + 1]
		if g[2](x) then
			play.last = g
			return true
		end
	end
	return false
end

-- He has played enough: he sits and pants, and may sleep after.
local function Tire()
	play.done, play.most = 0, random(P.MOST[1], P.MOST[2])
	play.rested = GetTime() + Between(P.PAUSE)
	Moves.Down()
	Body.Add({ clip = "pant", times = Times("pant", 2.5 + 2 * random()) })
	ns.Temper.Feed(-P.TIRES)
	-- What you threw he gets after a short rest.
	if play.want == "fetch" then return end
	play.want = nil
	Body.Add({ clip = "sit", times = 1 })
	if random() < P.NAP then Moves.Nap() end
end

-- Looks after the toy while it flies, for part of the way.
local function Watch()
	if not Ready(P.HURRY, P.RUN) then return end
	FaceTo(toy.goalX)
	Body.Add({ clip = "lookUp", hold = max(0, min(0.7, 0.4 * (toy.goalAt - GetTime()) - 0.3)) })
	Body.Add({ clip = "lookUp", back = true, rate = 36 })
end

-- Runs to where the toy comes down and snaps it out of the air. Returns false, with nothing added, if he can't be there in time.
local function Catch()
	local now, pose, mark = GetTime(), life.pose, #Body.queue
	if path.rolls or not Ready(P.HURRY, P.RUN) then return Body.step ~= nil and Body.step.fly ~= nil end
	local _, up = Reach("leap")
	local high, touch = Body.y + up, Hit("leap") / ns.CLIPS.leap.rate
	local function Undo()
		for i = #Body.queue, mark + 1, -1 do Body.queue[i] = nil end
		life.pose, life.going = pose, false
	end
	Copy(path, ahead)
	for _ = 1, 6 do
		if ahead.still then break end
		if not ahead.rolls then
			-- When it passes the height of his mouth on the way down.
			local v = ahead.vy * ahead.vy + 2 * world.pull * (ahead.y - high)
			local at = v > 0 and ahead.from + (ahead.vy + sqrt(v)) / world.pull or huge
			if at > now and at < ahead.to then
				local x = At(ahead, at)
				if Approach(x, "leap", 0.15) then
					local wait = at - now - touch - Lasts(mark + 1)
					if wait > -0.02 and abs(x - plan.x - plan.dir * Reach("leap")) < T.NEAR * tall then
						if random() < P.MISS then at = at + 0.22 end
						-- Steps end up to a frame late, so the times are set again as each begins.
						local look = 6 / 24
						if wait > 2 * look then
							Body.Add({ clip = "lookUp", start = function() Body.step.hold = max(0, at - GetTime() - touch - 2 * look) end })
							Body.Add({ clip = "lookUp", back = true })
						end
						Body.Add({ clip = "leap", start = function()
							local rate = ns.CLIPS.leap.rate
							Body.step.rate = max(0.5 * rate, min(1.6 * rate, Hit("leap") / max(0.01, at - GetTime())))
						end, hit = Bite("leap") })
						play.done = play.done + 1
						return true
					end
				end
				Undo()
				Ready(P.HURRY, P.RUN)
			end
		end
		Onward(ahead)
	end
	Undo()
	return false
end

-- He can't get to it: he looks at it from as near as he can, and gives up after the second time.
local function Long()
	FaceTo(toy.goalX)
	local up = toy.goalY > plan.y + 0.8 * tall
	Body.Add({ clip = up and "lookUp" or "perk", hold = 0.8 + 0.8 * random() })
	Body.Add({ clip = up and "lookUp" or "perk", back = true })
	Moves.Down()
	Body.Add({ clip = "tilt", hold = 1 + random() })
	Body.Add({ clip = "tilt", back = true })
	play.lost = play.lost + 1
	if play.lost > 1 then play.want = nil end
end

-- Goes to the toy and does something with it.
local function Go()
	if toy.mode == "still" and play.done >= play.most then return Tire() end
	if play.want == "alone" and play.left <= 0 then
		play.want = nil
		return
	end
	if toy.mode == "loose" and not play.watched then
		play.watched = true
		if Catch() then return end
		if toy.goalAt - GetTime() > 0.7 and not path.rolls then return Watch() end
	end
	local ledges = Ready(P.HURRY, P.RUN)
	if not ledges then return end
	local ways, _, at, far = Ground.Toward(ledges, life.ledge, plan.x, Moves.Reaches(), toy.goalX, toy.goalY, P.TRIP, 0.5 * tall, P.LEAPS)
	for _, way in ipairs(ways) do Moves.Go(way) end
	if far > 0 then
		Moves.Walk(at)
		return Long()
	end
	play.done, play.lost = play.done + 1, 0
	local x = toy.goalX
	if play.want == "fetch" then
		-- Mostly straight to it, sometimes with a game first.
		local r = random()
		if r < 0.35 and abs(x - plan.x) > 2 * tall and Pounce(x) then return end
		if r > 0.92 and Game(x) then return end
		if Grab(x) or Game(x) then return end
	else
		play.left = play.left - 1
		if Game(x) then return end
	end
	-- On a ledge too narrow for the right distance he takes it from where he can stand.
	if not Grab(x, 0.6) then Long() end
end

-- Brings it to the ledge below the pointer, lays it down and bows.
local function Bring()
	local ledges = Ready(P.BACK, P.TROT)
	if not ledges then return end
	local scale = UIParent:GetEffectiveScale()
	local x, y = GetCursorPosition()
	local to, at = Ground.Under(ledges, x / scale, y / scale, 0.5 * tall)
	if to then
		local ways, _, near = Ground.Toward(ledges, life.ledge, plan.x, Moves.Reaches(), at, to.y, P.TRIP, 0)
		for _, way in ipairs(ways) do Moves.Go(way) end
		-- The toy goes below the pointer, not he.
		local dir = near > plan.x and 1 or -1
		Moves.Walk(max(plan.ledge.x0, min(plan.ledge.x1, near - dir * T.AHEAD.grab * tall)))
	end
	play.want, play.asks = "wait", 0
	LayDown()
	Body.Add({ clip = "stalkIn" })
	Body.Add({ clip = "stalk", times = random(3, 5) })
	Body.Add({ clip = "stalkIn", back = true })
end

-- Carries it somewhere else on the ledge.
local function Carry()
	if play.want == "fetch" then
		if random() < P.BRING then return Bring() end
		play.want, play.left = "alone", random(P.GAMES[1], P.GAMES[2])
	end
	if toy.kind.carry and toy.kind.carry() then return end
	if not Ready(P.BACK, P.TROT) then return end
	local o, far = plan.ledge, (1.5 + 3 * random()) * tall
	local dir = random() < 0.5 and 1 or -1
	if plan.x + dir * far > o.x1 or plan.x + dir * far < o.x0 then dir = -dir end
	Moves.Walk(max(o.x0, min(o.x1, plan.x + dir * far)))
	play.want = play.want or "alone"
	LayDown()
end

-- It lies before you and he asks you to throw it: he looks, sits, and in the end plays alone or stops.
local function Wait()
	play.asks = play.asks + 1
	local asks = play.asks
	if asks > P.ASKS then
		play.want, play.left = random() < 0.4 and "alone" or nil, 2
		return play.want and Go()
	end
	if asks == 2 then
		Moves.Down()
		Body.Add({ clip = "pant", times = Times("pant", 1.5 + 2 * random()) })
	elseif asks == 1 or random() < 0.4 then
		if not Ready(1) then return end
		FaceTo(toy.x)
		Body.Add({ clip = "perk", hold = 0.8 + random() })
		Body.Add({ clip = "perk", back = true })
		Body.Add({ clip = "standBlink" })
	else
		Moves.Down()
		Body.Add({ clip = "sit", times = random(1, 2) })
		Body.Add({ clip = "tilt", hold = 0.8 + random() })
		Body.Add({ clip = "tilt", back = true })
	end
end

-- You hold it: he comes near and can't take his eyes off it.
local function Attend()
	if toy.kind.hand and toy.kind.hand() then return end
	play.asks = play.asks + 1
	local tired = GetTime() < play.rested or play.asks > 14
	if not tired then
		local ledges = Ready(P.BACK, P.TROT)
		if not ledges then return end
		local to, at = Ground.Under(ledges, toy.x, toy.y)
		play.aim = toy.x
		if to then
			local ways = Ground.Toward(ledges, life.ledge, plan.x, Moves.Reaches(), at, to.y, P.TRIP, 0)
			local o = plan.ledge
			if #ways > 0 or abs(at - plan.x) > (P.CLOSE + 1) * tall then
				for _, way in ipairs(ways) do Moves.Go(way) end
				o = plan.ledge
				local side = at > plan.x and 1 or -1
				Moves.Walk(max(o.x0, min(o.x1, at - side * P.CLOSE * tall)))
			end
		end
		FaceTo(toy.x)
		local r = random()
		if toy.y - Body.y > 1.6 * tall and r < 0.6 then
			Body.Add({ clip = "lookUp", hold = 0.3 + 0.8 * random() })
			Body.Add({ clip = "lookUp", back = true })
		elseif r < 0.5 then
			Body.Add({ clip = "perk", hold = 0.3 + 0.8 * random() })
			Body.Add({ clip = "perk", back = true })
		elseif r < 0.92 then
			Body.Add({ clip = "stalkIn" })
			Body.Add({ clip = "stalk", times = random(2, 4) })
			Body.Add({ clip = "stalkIn", back = true })
		else
			Body.Add({ clip = "joy" })
		end
		return
	end
	Moves.Down()
	Body.Add({ clip = "sit", times = 1 })
	Body.Add({ clip = "tilt", hold = 0.8 + random() })
	Body.Add({ clip = "tilt", back = true })
end

-- Life.toy, while a toy is out: returns true if it added steps.
local function Decide()
	if life.pose == "asleep" and not play.wake and toy.mode ~= "mouth" then return false end
	play.wake = nil
	if toy.pulled then
		toy.kind.hand()
	elseif toy.mode == "mouth" then
		Carry()
	elseif toy.mode == "hand" then
		Attend()
	elseif play.want == "wait" then
		Wait()
	elseif play.want then
		Go()
	end
	return #Body.queue > 0 or Body.step ~= nil or Body.dragged ~= nil
end

-- The menu

local function Offered(kind)
	if not ns.HELD then return false end
	for _, clip in ipairs(kind.clips) do
		if not ns.CLIPS[clip] then return false end
	end
	return true
end

-- Takes a toy out: it falls down beside him.
local function Start(kind)
	Away()
	if ns.Saved().stay then Shy.Settings.Change("Core", "foxStay", false) end
	if not frame then Build() end
	toy.kind, toy.turn, play.done, play.rested, play.last = kind, 0, 0, 0, nil
	play.most = random(P.MOST[1], P.MOST[2])
	UI.Mipped(frame.turning, ART)
	UI.Mipped(frame.light, ART)
	UI.Mipped(frame.shade, SHADOW)
	frame.turning:SetRotation(0)
	frame.turning:SetTexCoord(unpack(kind.turning))
	frame.light:SetTexCoord(unpack(kind.light))
	-- Loaded now, so that the first picture isn't missing when it's needed.
	for _, k in pairs(Toys.KINDS) do
		if k == kind or k.sheet == "stalk" then Body.Load(k.sheet) end
	end
	Measure()
	Size()
	frame:EnableMouse(not life.combat)
	frame:Show()
	local side = Body.dir * (Body.nowX + Body.dir * 3 * tall < world.wide and Body.nowX + Body.dir * 3 * tall > 0 and 1 or -1)
	Launch(Body.nowX + side * 1.4 * tall, Body.nowY + 2.2 * tall, side * 1.2 * tall, 2.5 * tall)
	play.want, play.left, play.wake, play.watched, play.lost = "alone", 3, true, true, 0
	Life.toy = Decide
	Moves.Prompt()
end
Toys.KINDS.ball.sheet = "stalk"

local ORDER = { "ball", "yarn" }
table.insert(Life.MENU, function(root)
	for _, name in ipairs(ORDER) do
		local kind = Toys.KINDS[name]
		if kind and toy.kind == kind then
			root:CreateButton(kind.away, function() Away() end)
		elseif kind and Offered(kind) then
			root:CreateButton(kind.text, function() Start(kind) end)
		end
	end
end)

table.insert(Life.ACTS, { name = "toy", odds = P.ACT,
	able = function() return toy.mode == "still" and not play.want and GetTime() >= play.rested end,
	go = function()
		play.want, play.left, play.lost = "alone", random(P.GAMES[1], P.GAMES[2]), 0
		if not Decide() then Moves.Sit() end
	end })

table.insert(Life.GONE, Away)
table.insert(Life.SIZE, Size)
table.insert(Life.FIGHT, function(on)
	if not toy.kind then return end
	frame:EnableMouse(not on)
	if not on then return end
	play.want = nil
	if toy.kind.free then toy.kind.free() end
	if toy.mode ~= "still" and toy.mode ~= "loose" then Fall() end
end)
-- It goes along with the piece it lies on, and falls when that is gone. In your hand: if you moved it far while he was on his
-- way, he decides again.
table.insert(Life.LOOK, function()
	if toy.mode == "hand" and play.aim and Moves.Busy() and abs(toy.x - play.aim) > 3 * tall then
		play.aim = nil
		return Moves.Prompt()
	end
	if toy.mode ~= "still" or not toy.box then return end
	local top, left, right = Ground.Top(toy.box)
	if top == false then return end
	if not top or toy.x < left - Ground.JOIN or toy.x > right + Ground.JOIN then return Fall() end
	if top ~= toy.top or left ~= toy.left or right ~= toy.right then
		local moved = left - toy.left
		if abs(right - toy.right - moved) > 1 then moved = 0 end
		Put(toy.x + moved, toy.y + top - toy.top, toy.turn, 0)
		toy.goalX, toy.goalY = toy.x, top
		toy.top, toy.left, toy.right = top, left, right
	end
end)

-- What Prompt may drop or leave at any time (see Life.lua).
Moves.IDLE.pant = "sit"
for _, clip in ipairs({ "pant", "stalk", "bat", "nose", "grab", "leap" }) do Moves.SPARE[clip] = true end

Toys.toy, Toys.play, Toys.path, Toys.P = toy, play, path, P
Toys.Launch, Toys.Fall, Toys.Put, Toys.Hold, Toys.Level, Toys.Paint, Toys.Track, Toys.Speed = Launch, Fall, Put, Hold, Level, Paint, Track, Speed
Toys.Ready, Toys.FaceTo, Toys.Approach, Toys.Reach = Ready, FaceTo, Approach, Reach
Toys.Bat, Toys.Nose, Toys.Pounce, Toys.Grab, Toys.ToHand = Bat, Nose, Pounce, Grab, ToHand
