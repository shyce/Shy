-- The fox's frame. It plays a queue of steps, each a clip from Data\Frames.lua or a flight through the air, and calls
-- Body.onIdle when the queue is empty.
--
-- Body.x, Body.y is where the current step started: the point on the ground under the fox, in UIParent units. A clip's
-- frames are placed relative to it, and its dx, dy are added when it ends. Body.nowX, Body.nowY is where it is now.
-- Body.dir is 1 facing right, -1 facing left: the sheets only have the right, the left is the same picture mirrored.
--
-- A step is a table:
--   clip      the clip's name
--   back      plays it backwards. Only for clips that stay in place
--   flip      turns the fox round (dir) before it starts
--   times     how often a loop repeats (1)
--   swing     every other repeat runs backwards
--   rate      frames per second, instead of the clip's rate
--   x, y      starts here instead of where the step before ended
--   ahead, up multiply how far the clip moves (1), to end exactly at a certain point
--   fly       through the air instead, by gravity: { x, y, high }. high: how far it rises above the higher end. 0 for a
--             fall. The clip's frames go from rising to falling, a clip that loops plays at its rate
--             { x, y, vy, time }: with vy, its speed upwards at the start, instead of high. time: the seconds until it's at
--             x, y, by default until it falls to y.
--             { x, y, roll = true, time, left }: along the ground, getting slower. left: the share of its speed at the end (0)
--             spin: { from, to }, the angle in radians by which it turns head over heels. For clips of one full turn
--   rest      it ends standing on a ledge, so the rest of the queue can be dropped after it (Body.Trim)
--   hold      seconds it stays on the last frame
--   start(), done()   called as it begins and as it ends
--   hit()     called once, at the frame where a paw or the mouth touches something: the clip's `hit` in Data\Frames.lua,
--             or its middle. Not called when the step is dropped before
--
-- Body.onDraw, if set, is called after every change of the picture or the place, for a toy the fox holds.

local _, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
local floor, max, min, abs, sqrt, sin, cos = math.floor, math.max, math.min, math.abs, math.sqrt, math.sin, math.cos

local MEDIA = "Interface\\AddOns\\ShyPet\\Media\\"

local Body = { x = 0, y = 0, nowX = 0, nowY = 0, dir = 1, scale = 1, queue = {} }
ns.Body = Body

-- LEVEL: the frame level within its strata, over every window there.
-- TINT: the parts of the accent's ramp at the feet and at the ears, when it follows the accent. WIDE, HIGH: the mouse
-- area in fox heights.
-- SHADE: the shadow's width in fox heights, its height as a share of that, and its opacity on the ground.
-- PULL: gravity, in fox heights per second squared. ALWAYS: this many sheets stay loaded, the others only when used, and
-- until they haven't been for SPARE seconds. UPRIGHT: seconds until a picture turned by Body.Lean is upright again.
-- LOW: how much further the mouse area reaches on each side while it lies. MIDDLE: the point it turns around in `tumble`,
-- ahead and up from the origin, in fox heights.
local B = { MIDDLE = { 0.09, 0.49 }, ALWAYS = 4, SPARE = 60, UPRIGHT = 0.3, LEVEL = 9000, TINT = { 0.40, 0.76 },
	WIDE = 0.75, HIGH = 1.0, LOW = 0.35, SHADE = { 0.95, 0.20, 0.42 }, PULL = 20 }

local FIELDS = 7   -- numbers per frame in ns.FRAMES

-- Clips off the ground: no shadow, and the gradient starts at the frame's lower edge. LEAPS: only the second, because it
-- comes down where it was.
local AIR = { jump = true, climb = true, clutchIn = true, clutch = true, haul = true, hopAir = true, held = true, clingIn = true, cling = true, clingHard = true,
	clingSlip = true, tumble = true, swayLow = true, sway = true, swayHigh = true }
local LEAPS = { joy = true, startle = true, leap = true, pounce = true }
-- Clips in which it lies, so the picture is wider than usual.
local LYING = { sleep = true, earFlick = true, rollIn = true, roll = true, rollLook = true, hugIn = true, hug = true }

local frame, paced, flight
local loaded = {}  -- by sheet: whether its textures have their files
local used = {}    -- by sheet: when it was last loaded or shown
local turned = {}  -- by sheet: true while its textures have a rotation. They keep it while another sheet is shown
-- What the textures were last given, so nothing is set twice. fromX, fromY: the picture's origin. past: the sheet before
-- `sheet`, while its picture is still shown because the new one hasn't loaded.
local shown = {}
local low, high    -- the colors at the feet and at the ears, { r, g, b }. nil while it follows the accent

function Body.Tall() return ns.Saved().size or Shy.Fox.SIZE end
-- Gravity, in units per second squared.
function Body.Pull() return B.PULL * Body.Tall() end

-- The color of the fur at a height, 0 at the feet and 1 at the ears.
local function Tint(u)
	u = max(0, min(1, u))
	if not low then return Theme.Ramp(B.TINT[1] + (B.TINT[2] - B.TINT[1]) * u) end
	return low[1] + (high[1] - low[1]) * u, low[2] + (high[2] - low[2]) * u, low[3] + (high[3] - low[3]) * u
end

local pivot = CreateVector2D(0, 0)   -- the point a picture is turned around, as shares of its size. Reused

-- Shows frame n of ns.FRAMES with its origin at x, y. turn: turns the picture, in radians, positive is counterclockwise. nil:
-- upright. grip, ahead: it turns around the point this many fox heights above and ahead (0) of the origin. grip nil: around
-- the front paws.
local function Draw(n, x, y, air, turn, grip, ahead)
	local F, at = ns.FRAMES, (n - 1) * FIELDS
	local sheet, u, v, w, h, left, bottom = F[at + 1], F[at + 2], F[at + 3], F[at + 4], F[at + 5], F[at + 6], F[at + 7]
	local k, dir = Body.scale, Body.dir
	local fur, top = frame.fur[sheet], frame.top[sheet]
	if not turn then
		shown.turn = nil
		if turned[sheet] then
			turned[sheet] = nil
			fur:SetRotation(0)
			top:SetRotation(0)
		end
	end
	if shown.sheet ~= sheet then
		local past = shown.sheet
		if past then used[past] = GetTime() end
		shown.sheet, shown.past = sheet, past
		for i in ipairs(ns.SHEETS) do
			frame.fur[i]:SetShown(i == sheet or i == past)
			frame.top[i]:SetShown(i == sheet or i == past)
		end
		shown.n, shown.w, shown.low = nil, nil, nil
	end
	if shown.past and fur:IsObjectLoaded() and top:IsObjectLoaded() then
		frame.fur[shown.past]:Hide()
		frame.top[shown.past]:Hide()
		shown.past = nil
	end
	if shown.n ~= n or shown.dir ~= dir then
		shown.n, shown.dir = n, dir
		local wide, high = ns.SHEETS[sheet][1], ns.SHEETS[sheet][2]
		local u1, u2 = u / wide, (u + w) / wide
		if dir < 0 then u1, u2 = u2, u1 end
		fur:SetTexCoord(u1, u2, v / high, (v + h) / high)
		top:SetTexCoord(u1, u2, v / high, (v + h) / high)
	end
	if shown.w ~= w or shown.h ~= h then
		shown.w, shown.h = w, h
		fur:SetSize(w * k, h * k)
		top:SetSize(w * k, h * k)
	end
	shown.fromX, shown.fromY = x, y
	-- The gradient belongs to the whole fox, not to each frame's rectangle, or the color would flicker as it moves.
	local from, to = bottom / ns.TALL, (bottom + h) / ns.TALL
	if air then from, to = 0, h / ns.TALL end
	if shown.low ~= from or shown.high ~= to then
		shown.low, shown.high = from, to
		local r, g, b = Tint(from)
		Shy.Gradient(fur, "VERTICAL", r, g, b, 1, Tint(to))
	end
	fur:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", dir > 0 and x + left * k or x - (left + w) * k, y + bottom * k)
	if turn then
		local held = (n - 1) * 4 + 3
		local onX, onY = ns.HELD[held], ns.HELD[held + 1]
		if grip then onX, onY = (ahead or 0) * ns.TALL, grip * ns.TALL end
		local across = (onX - left) / w
		pivot.x, pivot.y = dir > 0 and across or 1 - across, (onY - bottom) / h
		shown.turn, shown.onX, shown.onY = turn, x + onX * k * dir, y + onY * k
		turned[sheet] = true
		fur:SetRotation(turn, pivot)
		top:SetRotation(turn, pivot)
	end
end

-- Moves the mouse area, and with it the shadow. air: it's off the ground, so there is no shadow.
local function Follow(x, y, air)
	Body.nowX, Body.nowY = x, y
	if shown.x ~= x or shown.y ~= y then
		shown.x, shown.y = x, y
		frame:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, y)
	end
	if shown.air ~= air then
		shown.air = air
		frame.shade:SetShown(not air)
	end
	if Body.onDraw then Body.onDraw() end
end

local function Lay()
	local tall = Body.Tall()
	Body.scale = tall / ns.TALL
	frame:SetSize(B.WIDE * tall, B.HIGH * tall)
	frame.shade:SetSize(B.SHADE[1] * tall, B.SHADE[1] * B.SHADE[2] * tall)
	wipe(shown)
end

-- Shows the current step as it is now. Returns true when it's over.
local function Show(step)
	local clip, n, e = step.def, step.def.count, GetTime() - step.at
	if step.fly then
		local fly = step.fly
		e = min(e, fly.time)
		local way = e / fly.time
		local x, y = nil, Body.y + fly.speed * e - fly.pull * e * e / 2
		if fly.roll then
			y = Body.y + (fly.y - Body.y) * way
			local slower = (1 - (fly.left or 0)) / 2
			way = (way - slower * way * way) / (1 - slower)
		end
		x = Body.x + (fly.x - Body.x) * way
		if fly.spin then
			-- The frame closest to the angle, turned by what is missing.
			local at = (fly.spin[1] + (fly.spin[2] - fly.spin[1]) * way) / (2 * math.pi) * n
			local i = floor(at + 0.5)
			Draw(clip.first + i % n, x, y, true, (i - at) / n * 2 * math.pi * Body.dir, B.MIDDLE[2], B.MIDDLE[1])
			Follow(x, y, true)
			return e >= fly.time
		elseif fly.roll then
			Draw(clip.first + min(n - 1, floor(e / fly.time * n)), x, y, false)
			Follow(x, y, false)
			return e >= fly.time
		end
		-- The clip's middle is the highest point.
		local share = e < fly.top and 0.5 * e / fly.top or 0.5 + 0.5 * (e - fly.top) / max(0.01, fly.time - fly.top)
		-- One part of a flight that a hit has split shows its part of the clip.
		if fly.share then share = min(0.999, fly.share[1] + (fly.share[2] - fly.share[1]) * way) end
		local turn = fly.turn and e < B.UPRIGHT and fly.turn * (1 - e / B.UPRIGHT) or nil
		Draw(clip.first + (clip.loop and floor(e * step.rate) % n or min(n - 1, floor(share * n))), x, y, true, turn, fly.grip)
		Follow(x, y, true)
		return e >= fly.time
	end
	local all = n * step.times
	local i = floor(e * step.rate + 0.001)
	local over = i >= all + (step.hold or 0) * step.rate
	if i >= all then i = all - 1 end
	local round = floor(i / n)
	i = i - round * n
	-- The frames already contain the clip's movement. What `ahead` and `up` change is added bit by bit.
	local k, share = Body.scale, i / n
	local dx, dy = clip.dx * k * Body.dir, clip.dy * k
	local x = Body.x + (round * step.ahead + (step.ahead - 1) * share) * dx
	local y = Body.y + (round * step.up + (step.up - 1) * share) * dy
	if step.back or (step.swing and round % 2 == 1) then i = n - 1 - i end
	local air = AIR[step.clip] == true
	Draw(clip.first + i, x, y, air or LEAPS[step.clip] == true)
	Follow(x + share * dx, y + share * dy, air)
	local hit = step.hit
	if hit then
		local at = clip.hit or floor(n / 2)
		if over or (step.back and i <= at) or (not step.back and i >= at) then
			step.hit = nil
			hit()
		end
	end
	return over
end

local function Begin(step)
	if step.flip then Body.dir = -Body.dir end
	Body.x, Body.y = step.x or Body.x, step.y or Body.y
	local clip = ns.CLIPS[step.clip]
	step.def, step.times, step.ahead, step.up = clip, step.times or 1, step.ahead or 1, step.up or 1
	step.rate, step.at = step.rate or clip.rate, GetTime()
	Body.step = step
	local wider = LYING[step.clip] and -B.LOW * Body.Tall() or 0
	if wider ~= shown.wider then
		shown.wider = wider
		frame:SetHitRectInsets(wider, wider, 0, 0)
	end
	if step.start then step.start() end
	local fly = step.fly
	if fly then
		local pull = B.PULL * Body.Tall()
		fly.pull = pull
		if fly.high then
			local peak = max(Body.y, fly.y) + fly.high
			fly.speed = sqrt(2 * pull * (peak - Body.y))
			fly.time = fly.speed / pull + sqrt(2 * (peak - fly.y) / pull)
		else
			fly.speed = fly.vy or 0
			fly.time = fly.time or (fly.vy + sqrt(max(0, fly.vy ^ 2 + 2 * pull * (Body.y - fly.y)))) / pull
		end
		-- A thrown one can be this short: longer, it would go on below the ledge it lands on.
		fly.top, fly.time = max(0, fly.speed) / pull, max(fly.high and 0.05 or 0.001, fly.time)
		paced:Rest()
		flight:Wake()
	else
		paced:Pace(1 / step.rate)
		paced:Wake()
	end
	Show(step)
end

local function End(step)
	if step.fly then
		Body.x, Body.y = step.fly.x, step.fly.y
	else
		local k = Body.scale * step.times
		Body.x = Body.x + step.def.dx * k * Body.dir * step.ahead
		Body.y = Body.y + step.def.dy * k * step.up
	end
	Body.step = nil
	if step.done then step.done() end
end

-- Ends the current step if it's over and begins the next. Returns true while there is something to play.
local function Next()
	local step = Body.step
	if step then
		if not Show(step) then return true end
		if Body.step ~= step then return Body.step ~= nil end   -- hit() stopped it
		End(step)
		if Body.dragged then return false end   -- done() called Body.Drag
		if Body.step then return true end   -- done() started something else
	end
	if #Body.queue == 0 and Body.onIdle then Body.onIdle() end
	if Body.step then return true end
	local following = table.remove(Body.queue, 1)
	if not following then return false end
	Begin(following)
	return true
end

-- Gives a sheet's textures their files, or takes them away so the game can free the memory.
local function Sheet(i, on)
	if (loaded[i] or false) == on then return end
	loaded[i] = on
	UI.Mipped(frame.fur[i], on and MEDIA .. "PetFox" .. i or nil)
	UI.Mipped(frame.top[i], on and MEDIA .. "PetFoxTop" .. i or nil)
end

local function Art(on)
	if frame.art == on then return end
	frame.art = on
	UI.Mipped(frame.shade, on and MEDIA .. "PetShadow" or nil)
	for i in ipairs(ns.SHEETS) do
		if not on or i <= B.ALWAYS then Sheet(i, on) end
	end
end

-- The sheet a clip is on. Frames it shares with other clips can be on one of the first sheets, which are always loaded.
local function SheetOf(name)
	local clip, sheet = ns.CLIPS[name], 1
	if not clip.sheet then
		for n = clip.first, clip.first + clip.count - 1 do sheet = max(sheet, ns.FRAMES[(n - 1) * FIELDS + 1]) end
		clip.sheet = sheet
	end
	return clip.sheet
end

-- Loads the sheet a clip is on. Body.Add does it too, so this is only for a clip that is shown right after with Body.Pose.
function Body.Load(name)
	if not frame then return end
	local sheet = SheetOf(name)
	used[sheet] = GetTime()
	Sheet(sheet, true)
end

-- Lets the sheets go that haven't been used for B.SPARE seconds. No queue is that long.
function Body.Tidy()
	local before = GetTime() - B.SPARE
	for i = B.ALWAYS + 1, #ns.SHEETS do
		if loaded[i] and i ~= shown.sheet and i ~= shown.past and used[i] < before then Sheet(i, false) end
	end
end

-- Where the mouth, or the middle of the front paws, is in the current picture, in UIParent units.
local function Held(at)
	local n = (shown.n - 1) * 4 + at
	local x, y = shown.fromX + ns.HELD[n] * Body.scale * Body.dir, shown.fromY + ns.HELD[n + 1] * Body.scale
	if shown.turn then
		local c, s, dx, dy = cos(shown.turn), sin(shown.turn), x - shown.onX, y - shown.onY
		x, y = shown.onX + dx * c - dy * s, shown.onY + dx * s + dy * c
	end
	return x, y
end
function Body.Mouth() return Held(1) end
function Body.Paws() return Held(3) end

-- After a change of the theme or of the fox's color.
function Body.Recolor()
	low, high = Shy.Fox.Coat()
	shown.low = nil
	if Body.step and Body.Shown() then Show(Body.step) end
end

-- Smooth movement needs fractions of a pixel, so the textures don't snap to the pixel grid.
local function Unsnapped(t)
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
end

local function Build()
	frame = CreateFrame("Button", nil, UIParent)
	Body.frame = frame
	frame:Hide()
	frame:SetFrameStrata("HIGH")
	frame:SetFrameLevel(B.LEVEL)
	frame.shade = frame:CreateTexture(nil, "BACKGROUND")
	frame.shade:SetPoint("CENTER", frame, "BOTTOM", 0, 1)
	frame.shade:SetAlpha(B.SHADE[3])
	Unsnapped(frame.shade)
	frame.fur, frame.top = {}, {}
	for i in ipairs(ns.SHEETS) do
		frame.fur[i], frame.top[i] = frame:CreateTexture(nil, "ARTWORK", nil, 0), frame:CreateTexture(nil, "ARTWORK", nil, 1)
		frame.fur[i]:Hide()
		frame.top[i]:Hide()
		frame.top[i]:SetPoint("BOTTOMLEFT", frame.fur[i], "BOTTOMLEFT")
		Unsnapped(frame.fur[i])
		Unsnapped(frame.top[i])
	end
	-- A clip's pictures are changed by a timer, at the clip's rate. Only flights and dragging need every frame.
	paced = Shy.Driver(frame, "pet: a picture of a clip", function()
		if Body.dragged or not Body.step or Body.step.fly then return false end
		return Next() and Body.step ~= nil and not Body.step.fly
	end, nil, 1 / 24)
	flight = Shy.Driver(frame, "pet: in the air", function()
		if Body.dragged then return Body.dragged() end
		if not Body.step or not Body.step.fly then return false end
		return Next() and Body.step ~= nil and Body.step.fly ~= nil
	end)
	-- Time passed while the UI was hidden, so the step starts again.
	frame:HookScript("OnShow", function()
		if Body.step then Body.step.at = GetTime() end
	end)
end

-- Shows it with nothing to play yet. Follow with Body.Add and Body.Play.
function Body.Show(x, y, dir)
	if not frame then Build() end
	if not frame.art then Shy:On("SHY_THEME", Body.Recolor) end
	Art(true)
	Lay()
	Body.Stop(x, y)
	Body.Recolor()
	Body.dir = dir or 1
	frame:Show()
end

function Body.Hide()
	if not frame then return end
	Body.Stop()
	paced:Rest()
	flight:Rest()
	frame:Hide()
end

-- After Hide, when it's turned off: nothing of it runs or stays in memory but this code.
function Body.Free()
	if not frame then return end
	Shy:Off("SHY_THEME", Body.Recolor)
	Art(false)
end

function Body.Shown() return frame ~= nil and frame:IsShown() end

function Body.Resize()
	if not Body.Shown() then return end
	Lay()
	if Body.step then Show(Body.step) end
end

function Body.Add(step)
	Body.Load(step.clip)
	Body.queue[#Body.queue + 1] = step
end

-- Moves it by dx, dy at once, together with the clip that plays. Not for flights. all: the places where later steps start too.
function Body.Shift(dx, dy, all)
	Body.x, Body.y = Body.x + dx, Body.y + dy
	if all then
		for _, step in ipairs(Body.queue) do
			step.x, step.y = step.x and step.x + dx, step.y and step.y + dy
		end
	end
	if Body.step then
		Show(Body.step)
	else
		Body.nowX, Body.nowY = Body.x, Body.y
	end
end

-- Starts the queue if nothing plays. In onIdle there is no need to.
function Body.Play()
	if not Body.step and not Body.dragged and Body.Shown() and #Body.queue > 0 then Begin(table.remove(Body.queue, 1)) end
end

-- Moves a pendulum that hangs from the pointer by one frame.
--   s    its state: turn, the angle, positive when the lower end is on the right; spin, its speed; vx, the pointer's speed
--        and last, the time, both from the frame before
--   p    LONG its length in fox heights, SWING the most angle, SPIN the most speed, CALM how fast it stops, PUSH the share of
--        the pointer's movement it gets
--   vx   the pointer's speed now, in units per second
function Body.Swing(s, p, vx, now)
	local dt, long = min(0.05, now - s.last), p.LONG * Body.Tall()
	-- Its upper end moves, so a change of the pointer's speed pushes it the other way.
	s.spin = s.spin - p.PUSH * (vx - s.vx) / long * cos(s.turn)
	s.vx, s.last = vx, now
	-- In two halves, so that it stays stable at a low frame rate.
	for _ = 1, 2 do
		s.spin = s.spin - (Body.Pull() / long * sin(s.turn) + p.CALM * s.spin) * dt / 2
		s.spin = max(-p.SPIN, min(p.SPIN, s.spin))
		s.turn = s.turn + s.spin * dt / 2
	end
	if abs(s.turn) > p.SWING then s.turn, s.spin = s.turn > 0 and p.SWING or -p.SWING, 0 end
	return s.turn
end

-- Starts the current flight with its picture turned, for one that follows Body.Pose with a turn. turn, grip: see Draw.
function Body.Lean(turn, grip)
	local step = Body.step
	if not step or not step.fly then return end
	step.fly.turn, step.fly.grip = turn, grip
	Show(step)
end

-- Drops the queue and the current step. The next one starts at x, y, by default where it is now.
function Body.Stop(x, y)
	Body.step, Body.dragged = nil, nil
	wipe(Body.queue)
	Body.x, Body.y = x or Body.nowX, y or Body.nowY
	Body.nowX, Body.nowY = Body.x, Body.y
end

-- Ends a loop with its current round.
local function EndLoop()
	local step = Body.step
	if step and step.def.loop and step.clip ~= "climb" and step.clip ~= "clutch" then
		step.times = min(step.times, floor((GetTime() - step.at) * step.rate / step.def.count) + 1)
	end
end

-- Drops what comes after the next step that ends on a ledge, and ends loops with their current round. Returns true if
-- something was dropped.
function Body.Trim()
	local step = Body.step
	EndLoop()
	local rested = step and step.rest
	for i, s in ipairs(Body.queue) do
		if rested then
			for j = #Body.queue, i, -1 do Body.queue[j] = nil end
			return true
		end
		if s.clip == "walk" or s.clip == "run" then s.times = 1 end
		rested = s.rest
	end
end

-- The same, and before that it drops the steps whose clip is in `clips` and gets through the others quickly: a loop plays
-- once, except a climb, and no picture is held.
function Body.Skip(clips)
	if Body.step then Body.step.hold = nil end
	for i = #Body.queue, 1, -1 do
		local s = Body.queue[i]
		s.hold = nil
		if clips[s.clip] then
			table.remove(Body.queue, i)
		elseif ns.CLIPS[s.clip].loop and not s.fly and s.clip ~= "climb" and s.clip ~= "clutch" then
			s.times = 1
		end
	end
	return Body.Trim()
end

-- Plays the current step, from the frame it's at, and the queued ones k times as fast. Flights take as long as before.
function Body.Hurry(k)
	local step, now = Body.step, GetTime()
	if step and not step.fly then
		step.at, step.rate = now - (now - step.at) / k, step.rate * k
		paced:Pace(1 / step.rate)
	end
	for _, s in ipairs(Body.queue) do
		if not s.fly then s.rate = (s.rate or ns.CLIPS[s.clip].rate) * k end
	end
end

-- Calls each() on every frame while it returns true, instead of playing steps. It draws with Body.Pose.
function Body.Drag(each)
	Body.Stop()
	Body.dragged = each
	paced:Rest()
	flight:Wake()
end

-- Draws frame i (from 0) of a clip with its origin at x, y. turn, grip: see Draw.
function Body.Pose(name, i, x, y, turn, grip)
	local clip = ns.CLIPS[name]
	Body.x, Body.y = x, y
	Draw(clip.first + i % clip.count, x, y, AIR[name] == true, turn, grip)
	Follow(x, y, AIR[name] == true)
end
