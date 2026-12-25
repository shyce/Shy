-- Shy.HUD.Glide: pieces slide to their new places instead of jumping, when something else on the screen changes.
--
--   HUD.Glide(fn, seconds, moved)   runs fn(), then slides every piece it moved from its old place to the new one.
--                                   seconds: UI.MOTION.slow if nil. moved(box, dx, dy) is called for each, with how
--                                   far it will go in UIParent units. Returns what fn returned (up to three values)
--   HUD.Sliding(box) -> dx, dy      how far it's drawn from its place now. nil if it isn't gliding
--   HUD.GlideDone()                 puts every piece in its place now
--   HUD.GlidePress(box)             call on mouse down. Remembers how far the piece is from its place
--   HUD.GlideStop(box) -> dx, dy    puts one piece in its place, when a drag starts. Returns the distance from
--                                   GlidePress (or now, without one), so the drag can hold the point you pressed
--   HUD.GlideTaken()                stops the pieces that move with the one being dragged
--   HUD.Gliding() -> n, running     how many are gliding, and whether the driver is awake
--
-- HUD's Rect returns the place a piece is going to, so layout code can ignore glides.
--
-- How it works: places are read before and after fn. A piece that moved keeps its new anchor, with an offset that
-- shrinks to nothing. A piece anchored to a gliding one moves with it, so its offset only covers the rest. That's also so
-- if pieces in between don't glide, for example one that showed after the start (Carrier).
-- They all share one clock. A Glide while pieces are gliding continues from where they are, and one inside fn joins
-- the outer one.
--
-- What doesn't glide is in Moves(). A piece also needs exactly one anchor that can be read.

local Shy = Shy
local HUD, UI = Shy.HUD, Shy.UI
local abs, exp = math.abs, math.exp

-- all      an entry for every piece (Entry)
-- of       box -> entry
-- owner    the same, also by its game frame, its face and frames inside it
-- list, n  the entries gliding now. Some can be stopped already (on = false)
-- t, dur   seconds passed, and in total
-- k        how much of the way is left, 1 to 0
-- a, ek    the ease's curve, and exp(-a)
-- NEAR     smaller moves (UIParent units) are ignored
-- HOPS     how far up to follow parents and leaders
-- CHAIN    how far up to follow anchors
local G = { all = {}, of = setmetatable({}, { __mode = "k" }), owner = setmetatable({}, { __mode = "k" }),
	list = {}, n = 0, t = 0, dur = 0, k = 0, ek = 0, a = 0, laying = false, NEAR = 0.5, HOPS = 4, CHAIN = 8 }
local shifts = HUD.Act.Shifts   -- frame -> its entry while it glides. HUD's Rect reads this

-- Filled in up front, so gliding makes no garbage. false stands for nil.
--   on, own     gliding, and with an offset (not only moved by its host)
--   l0, b0      where it was before fn (UIParent units)
--   bl, bb      where it was drawn before HUD.Apply
--   px, py      how far from its place when pressed
--   dx, dy      how far it has to glide in total (UIParent units)
--   ox, oy      the part of that its host doesn't cover, in the box's scale
--   s           the box's scale in UIParent units, when ox and oy were set
--   vx, vy      how far it's from its place now (UIParent units)
--   point, rel, relPoint, x, y   its anchor at rest
--   face        its face, if that's a separate frame
local function Entry(box)
	local e = { box = box, on = false, own = false, l0 = false, b0 = false, bl = false, bb = false, px = false, py = false,
		dx = 0, dy = 0, ox = 0, oy = 0, s = 1,
		vx = 0, vy = 0, point = false, rel = false, relPoint = false, x = 0, y = 0, face = false }
	G.of[box] = e
	G.owner[box] = e
	if box.foreign then G.owner[box.foreign] = e end
	G.all[#G.all + 1] = e
	return e
end

-- Where it's drawn right now (left, bottom, in UIParent units), or nil if that's secret or unknown. `ui` is UIParent's
-- effective scale, if you have it already.
local function Spot(box, ui)
	local l, b = box:GetLeft(), box:GetBottom()
	if l == nil or b == nil or issecretvalue(l) or issecretvalue(b) then return nil end
	local s = box:GetEffectiveScale() / (ui or UIParent:GetEffectiveScale())
	return l * s, b * s
end

local function Guarded(box)
	return box.secure or (box.foreign ~= nil and box.foreign:IsProtected())
end

-- Whether a piece may glide now. Not one that's dragged, or that follows one: the mouse moves those. The exception is a
-- docked piece switching to its host's other side (HUD.Turning).
local function Moves(box)
	if box.retired or HUD.IsDragging(box) or (HUD.Riding(box) and not HUD.Turning()) then return false end
	local lead, n = box.leader, 0
	while lead and n < G.HOPS do
		if HUD.IsDragging(lead) then return false end
		lead, n = lead.leader, n + 1
	end
	-- Edit Mode reacts to every SetPoint on the frames it places, so those jump.
	if box.foreign and box.SetPointBase and not box.plain then return false end
	if InCombatLockdown() and Guarded(box) then return false end
	local seen = box:IsVisible()
	return not issecretvalue(seen) and seen == true
end

-- Places it `k` (0 to 1) of the way back from its place.
local function Put(e, k)
	local box = e.box
	box.applying = true
	if box.plain and box.SetPointBase then
		box:SetPointBase(e.point, e.rel, e.relPoint, e.x + e.ox * k, e.y + e.oy * k)
	else
		box:SetPoint(e.point, e.rel, e.relPoint, e.x + e.ox * k, e.y + e.oy * k)
	end
	box.applying = false
end

local function Stop(e)
	e.on, e.vx, e.vy = false, 0, 0
	shifts[e.box] = nil
	if e.face then shifts[e.face] = nil end
end

local function Settle()
	local list = G.list
	for i = 1, G.n do
		local e = list[i]
		if e.on then
			if e.own then Put(e, 0) end
			Stop(e)
		end
		list[i] = false
	end
	G.n, G.k = 0, 0
end

-- The entry of the piece a frame is, or is inside of. Found ones are kept in G.owner, since Rect asks often.
local function Owner(frame)
	local at = frame
	for _ = 1, G.HOPS do
		if not at or at == UIParent then return nil end
		local e = G.owner[at]
		if e then
			if at ~= frame then G.owner[frame] = e end
			return e
		end
		if not at.GetParent then return nil end
		at = at:GetParent()
	end
	return nil
end

-- Whether a piece can be anchored to another one. The rest are anchored to the screen.
local function Hung(box)
	return (box.dockedBy or box.leader or box.foreign or box.placeFn) and true or false
end

-- The entry whose glide moves a frame: that of the piece it belongs to, or of the first gliding piece up its chain of
-- anchors. nil if nothing moves it.
local function Carrier(frame)
	for _ = 1, G.CHAIN do
		local e = Owner(frame)
		if not e then return nil end
		if e.on then return e end
		local box = e.box
		if not Hung(box) then return nil end
		-- dockedBy saves asking for the anchor.
		frame = box.dockedBy
		if not frame then
			local _, rel = box:GetPoint(1)
			if rel == nil or issecretvalue(rel) then return nil end
			frame = rel
		end
	end
	return nil
end
HUD.Act.Hand.Carrier = Carrier   -- for Rect

-- How far an entry has to glide in total (UIParent units): its offset and those of the pieces that carry it.
local function Total(e, depth)
	local dx, dy = e.ox * e.s, e.oy * e.s
	local up = depth < G.CHAIN and Carrier(e.rel)
	if up and up ~= e then
		local ux, uy = Total(up, depth + 1)
		dx, dy = dx + ux, dy + uy
	end
	return dx, dy
end

-- Call it when one piece's offset or anchor changed during a glide: others can be anchored to it.
local function Recount()
	local list, k = G.list, G.k
	for i = 1, G.n do
		local e = list[i]
		if e.on then
			e.dx, e.dy = Total(e, 1)
			e.vx, e.vy = e.dx * k, e.dy * k
		end
	end
end

local function Lay(k)
	G.k = k
	local list = G.list
	for i = 1, G.n do
		local e = list[i]
		if e.on then
			e.vx, e.vy = e.dx * k, e.dy * k
			if e.own then Put(e, k) end
		end
	end
end

-- How much of the way is left at `p` of the time (0 to 1). UI.Lane's ease, scaled so it reaches 0 exactly at the end.
local function Ease(p)
	return (exp(-G.a * p) - G.ek) / (1 - G.ek)
end

local function Step(elapsed)
	if G.n == 0 then return false end
	G.t = G.t + elapsed
	local p = G.t / G.dur
	if p >= 1 then
		Settle()
		return false
	end
	Lay(Ease(p))
	return true
end
G.driver = Shy.Driver(CreateFrame("Frame"), "hud: pieces gliding", Step)

function HUD.Glide(fn, seconds, moved)
	if G.laying then return fn() end
	local all = G.all
	local ui = UIParent:GetEffectiveScale()
	for i = 1, #all do
		local e = all[i]
		e.l0, e.b0 = false, false
		if Moves(e.box) then
			local l, b = Spot(e.box, ui)
			if l then e.l0, e.b0 = l, b end
		end
	end
	Settle()
	G.laying = true
	local ok, r1, r2, r3 = pcall(fn)
	G.laying = false
	if not ok then geterrorhandler()(r1) end
	local list, n, near = G.list, 0, G.NEAR
	ui = UIParent:GetEffectiveScale()
	for i = 1, #all do
		local e = all[i]
		if e.l0 and Moves(e.box) and e.box:GetNumPoints() == 1 then
			local l, b = Spot(e.box, ui)
			if l and (abs(e.l0 - l) > near or abs(e.b0 - b) > near) then
				n = n + 1
				list[n] = e
				e.dx, e.dy, e.on = e.l0 - l, e.b0 - b, true
			end
		end
	end
	if n == 0 then
		G.n = 0
		return r1, r2, r3
	end
	-- A piece that didn't move but is anchored to one that did needs an offset too, or it would be carried away.
	for i = 1, #all do
		local e = all[i]
		if e.l0 and not e.on and Hung(e.box) and e.box:GetNumPoints() == 1 and Moves(e.box) then
			local _, rel = e.box:GetPoint(1)
			local up = rel ~= nil and Carrier(rel)
			if up and up ~= e then
				n = n + 1
				list[n] = e
				e.dx, e.dy, e.on = 0, 0, true
			end
		end
	end
	G.n = n
	local face = HUD.Face
	for i = 1, n do
		local e = list[i]
		local f = face(e.box)
		if f ~= e.box and f ~= e.box.foreign then
			e.face = f
			G.owner[f] = e
		else
			e.face = false
		end
	end
	for i = 1, n do
		local e = list[i]
		local box = e.box
		local p, rel, rp, x, y = box:GetPoint(1)
		if rel == nil or issecretvalue(p) or issecretvalue(rp) or issecretvalue(x) or issecretvalue(y)
			or type(x) ~= "number" or type(y) ~= "number" then
			Stop(e)
		else
			e.point, e.rel, e.relPoint, e.x, e.y = p, rel, rp, x, y
			-- Take off what its host already moves it.
			local up = Carrier(rel)
			local ux, uy = 0, 0
			if up and up ~= e then ux, uy = up.dx, up.dy end
			local s = box:GetEffectiveScale() / ui
			e.ox, e.oy, e.s = (e.dx - ux) / s, (e.dy - uy) / s, s
			e.own = abs(e.ox) * s > 0.01 or abs(e.oy) * s > 0.01
			e.vx, e.vy = e.dx, e.dy
			shifts[box] = e
			if e.face then shifts[e.face] = e end
			if moved then moved(box, -e.dx, -e.dy) end
		end
	end
	local dur = seconds or UI.MOTION.slow
	G.t, G.dur = 0, dur
	-- The same curve for any `dur`, so a long glide keeps moving to the end.
	G.a = UI.MOTION.slide * UI.MOTION.slow
	G.ek = exp(-G.a)
	Lay(1)
	G.driver:Wake()
	-- Joined outlines (Meet.lua) have to follow the pieces that move now.
	if UI.Meet then UI.Meet.Soon() end
	return r1, r2, r3
end

function HUD.Sliding(box)
	local e = G.of[box]
	if not (e and e.on) then return nil end
	return e.vx, e.vy
end

function HUD.GlideDone()
	Settle()
end

function HUD.GlidePress(box)
	local e = G.of[box]
	if not e then return end
	if e.on then e.px, e.py = e.vx, e.vy else e.px, e.py = false, false end
end

-- Pieces anchored to it keep gliding by their offsets. Returns nil if it was already in its place.
function HUD.GlideStop(box)
	local e = G.of[box]
	if not e then return nil end
	local px, py = e.px, e.py
	e.px, e.py = false, false
	if not e.on then
		if px then return px, py end
		return nil
	end
	local vx, vy = e.vx, e.vy
	if px then vx, vy = px, py end
	if e.own then Put(e, 0) end
	Stop(e)
	Recount()
	return vx, vy
end

function HUD.GlideTaken()
	local list = G.list
	for i = 1, G.n do
		local e = list[i]
		if e.on and not Moves(e.box) then HUD.GlideStop(e.box) end
	end
end

function HUD.Gliding()
	local n = 0
	for i = 1, G.n do
		if G.list[i].on then n = n + 1 end
	end
	return n, G.driver:Awake()
end

-- HUD.Apply calls this before it places a piece, and GlideAfter right after. The glide then goes on from where the piece
-- is drawn to the new place.
function HUD.GlideBefore(box)
	local e = G.of[box]
	if not (e and e.on) or G.laying then return end
	local l, b = Spot(box)
	e.bl, e.bb = l or false, b or false
end

function HUD.GlideAfter(box)
	local e = G.of[box]
	if not e then e = Entry(box) end
	if G.n == 0 or G.laying then return end
	-- It doesn't glide, but the pieces anchored to it can now have another carrier.
	if not e.on then return Recount() end
	local p, rel, rp, x, y
	if box:GetNumPoints() == 1 and G.k > 0 then p, rel, rp, x, y = box:GetPoint(1) end
	if rel == nil or issecretvalue(p) or issecretvalue(rp) or issecretvalue(x) or issecretvalue(y)
		or type(x) ~= "number" or type(y) ~= "number" then
		Stop(e)
		return Recount()
	end
	-- It wasn't placed, as with a game frame you never moved. Carry on as before.
	if e.own and p == e.point and rel == e.rel and rp == e.relPoint
		and abs(x - e.x - e.ox * G.k) < 0.01 and abs(y - e.y - e.oy * G.k) < 0.01 then
		e.bl, e.bb = false, false
		return
	end
	e.point, e.rel, e.relPoint, e.x, e.y = p, rel, rp, x, y
	-- The way left is from where it was drawn (bl, bb) to where it is now. Its carrier's part is in both.
	local bl, bb = e.bl, e.bb
	e.bl, e.bb = false, false
	local l, b = Spot(box)
	if l and bl then
		local k, s = G.k, box:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local wx, wy = bl - l, bb - b
		e.ox, e.oy, e.s = wx / (k * s), wy / (k * s), s
		e.own = abs(wx) > 0.01 or abs(wy) > 0.01
	end
	if e.own then Put(e, G.k) end
	Recount()
end

-- Protected pieces have to be in place before combat locks them.
local fight = CreateFrame("Frame")
fight:RegisterEvent("PLAYER_REGEN_DISABLED")
fight:SetScript("OnEvent", Shy.Clocked("hud: glides end as a fight starts", function()
	local list, any = G.list, false
	for i = 1, G.n do
		local e = list[i]
		if e.on and Guarded(e.box) then
			if e.own then Put(e, 0) end
			Stop(e)
			any = true
		end
	end
	if any then Recount() end
end))
