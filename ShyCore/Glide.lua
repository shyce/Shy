-- Shy.HUD.Glide: pieces that move because another came, went or changed size glide to their new places. Nothing jumps.
--
--   HUD.Glide(fn, seconds, moved)   runs fn(), which places pieces the ordinary way (HUD.Apply, a stack seated again,
--                                   a column arranged). Each piece that stands elsewhere after it starts from where it
--                                   stood and glides there over `seconds` (UI.MOTION.slow), easing out as a lane does.
--                                   moved(box, dx, dy): told of each that will, and how far (UIParent units). Returns
--                                   what fn returned.
--   HUD.Sliding(box) -> dx, dy      how far it still stands from its place, nil while it doesn't glide
--   HUD.GlideDone()                 every piece at its place now
--   HUD.GlidePress(box)             it is pressed: how far it stands from its place is noted
--   HUD.GlideStop(box) -> dx, dy    that piece at its place now (it is taken in hand); how far it stood from it as it
--                                   was pressed, so the point pressed is the one the mouse holds
--   HUD.GlideTaken()                a piece is in hand: what rides on it or follows it is at its place now
--   HUD.Gliding() -> n, running     how many pieces glide now, and whether the driver runs
--
-- How. Before fn every piece's spot is read, and each one still gliding is put at its place. After fn each is read
-- again. One whose spot changed glides by its one anchor: its offset eases from where it was to none, one SetPoint a
-- frame. A piece hung from another that glides goes with it, so it moves only by what it moves on its own, and one
-- that moves only with its host is set nothing. Every piece shares one clock and one driver, and the driver rests
-- when nothing glides. Called again while pieces glide, they go on from where they are, all on the new clock. A Glide
-- inside fn is part of this one.
-- Not glided: the piece in hand, what rides on it (but a skirt turning over to its host's other side, HUD.Turning)
-- and what it leads; a piece with other than one anchor, or an anchor
-- it can't read; one the game guards, in a fight (it waits for the fight's end with the rest of the layout, and glides
-- then); a game frame Edit Mode places, since Edit Mode is told of each of its moves.
-- A piece placed again while it glides (HUD.Apply) keeps gliding from where it is drawn, to its new place
-- (HUD.GlideBefore, which HUD.Apply calls first, notes where that is).
-- The layout reads through a glide: HUD's Rect gives where a gliding piece is going, not where it is on its way.

local Shy = Shy
local HUD, UI = Shy.HUD, Shy.UI
local abs, exp = math.abs, math.exp

-- all: an entry for every piece, made as it is first placed. of, owner: by box, and by frame (the box, the game's
-- frame it stands for, its face). list: the ones gliding now, n of them. t, dur: the seconds gone and the whole. k: the
-- share of the way left, 1 to 0. a, ek: the ease's shape and exp(-a). NEAR: a move smaller than this, UIParent
-- units, is none.
local G = { all = {}, of = setmetatable({}, { __mode = "k" }), owner = setmetatable({}, { __mode = "k" }),
	list = {}, n = 0, t = 0, dur = 0, k = 0, ek = 0, a = 0, laying = false, NEAR = 0.5, HOPS = 4 }
local shifts = HUD.Act.Shifts   -- frame -> its entry while it glides: HUD's Rect reads through it

local function Entry(box)
	local e = { box = box, on = false, own = false, l0 = false, b0 = false, bl = false, bb = false, px = false, py = false,
		dx = 0, dy = 0, ox = 0, oy = 0,
		vx = 0, vy = 0, point = false, rel = false, relPoint = false, x = 0, y = 0, face = false }
	G.of[box] = e
	G.owner[box] = e
	if box.foreign then G.owner[box.foreign] = e end
	G.all[#G.all + 1] = e
	return e
end

-- Where it stands on the screen now, its glide and all: left and bottom, UIParent units. Nil when it can't be read.
-- (ui: the screen's scale, when the caller has read it once for many.)
local function Spot(box, ui)
	local l, b = box:GetLeft(), box:GetBottom()
	if l == nil or b == nil or issecretvalue(l) or issecretvalue(b) then return nil end
	local s = box:GetEffectiveScale() / (ui or UIParent:GetEffectiveScale())
	return l * s, b * s
end

local function Guarded(box)
	return box.secure or (box.foreign ~= nil and box.foreign:IsProtected())
end

-- Whether a piece may glide now.
local function Moves(box)
	-- (What rides on the piece in hand moves with the hand; but one turning over to its host's other side glides there.)
	if box.retired or HUD.IsDragging(box) or (HUD.Riding(box) and not HUD.Turning()) then return false end
	local lead, n = box.leader, 0
	while lead and n < G.HOPS do
		if HUD.IsDragging(lead) then return false end
		lead, n = lead.leader, n + 1
	end
	-- (A game frame Edit Mode places is told of every move: it jumps, as it always has.)
	if box.foreign and box.SetPointBase and not box.plain then return false end
	if InCombatLockdown() and Guarded(box) then return false end
	local seen = box:IsVisible()
	return not issecretvalue(seen) and seen == true
end

-- Its anchor, offset by `k` of its own share of the way.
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

-- Every piece at its place now.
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

-- The entry of the piece a frame belongs to: the frame itself, or what it stands in.
local function Owner(frame)
	for _ = 1, G.HOPS do
		if not frame then return nil end
		local e = G.owner[frame]
		if e then return e end
		if not frame.GetParent then return nil end
		frame = frame:GetParent()
	end
	return nil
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

-- The share of the way left at `p` of the time: the lane's ease (the same share of what is left each moment), brought
-- to none exactly as the time runs out.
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
	-- Where each stands now, on its way or not.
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
	-- (One that stands where it stood but hangs from one that glides would be carried off by it: it holds against
	-- that, by as much.)
	for i = 1, #all do
		local e = all[i]
		if e.l0 and not e.on and e.box:GetNumPoints() == 1 and Moves(e.box) then
			local _, rel = e.box:GetPoint(1)
			local up = rel ~= nil and Owner(rel)
			if up and up.on and up ~= e then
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
			-- (What the piece it hangs from carries it is not its own to move.)
			local up = Owner(rel)
			local ux, uy = 0, 0
			if up and up ~= e and up.on then ux, uy = up.dx, up.dy end
			local s = box:GetEffectiveScale() / ui
			e.ox, e.oy = (e.dx - ux) / s, (e.dy - uy) / s
			e.own = abs(e.ox) * s > 0.01 or abs(e.oy) * s > 0.01
			e.vx, e.vy = e.dx, e.dy
			shifts[box] = e
			if e.face then shifts[e.face] = e end
			if moved then moved(box, -e.dx, -e.dy) end
		end
	end
	local dur = seconds or UI.MOTION.slow
	G.t, G.dur = 0, dur
	-- (One shape for every length: the lane's ease over MOTION.slow, drawn out over `dur`, so a glide as long as a fade
	-- keeps moving for all of it.)
	G.a = UI.MOTION.slide * UI.MOTION.slow
	G.ek = exp(-G.a)
	-- (This frame, each where it was: the glide starts from there.)
	Lay(1)
	G.driver:Wake()
	-- (The joined outlines read every piece again: one that stood still is followed from its first step.)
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

-- Pressed: how far it stands from its place now, kept for HUD.GlideStop.
function HUD.GlidePress(box)
	local e = G.of[box]
	if not e then return end
	if e.on then e.px, e.py = e.vx, e.vy else e.px, e.py = false, false end
end

-- One piece at its place now (taken in hand on its way). What hangs from it goes on gliding on its own share.
-- Returns how far it stood from its place as it was pressed (HUD.GlidePress), else now; nil when it stood there.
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
	local list, ui = G.list, UIParent:GetEffectiveScale()
	for i = 1, G.n do
		local c = list[i]
		if c.on and c.rel and Owner(c.rel) == e then
			local cs = c.box:GetEffectiveScale() / ui
			c.dx, c.dy = c.ox * cs, c.oy * cs
			c.vx, c.vy = c.dx * G.k, c.dy * G.k
		end
	end
	return vx, vy
end

-- A piece taken in hand: what rides on it or follows it stops gliding, at its place now. The hand moves it from here.
function HUD.GlideTaken()
	local list = G.list
	for i = 1, G.n do
		local e = list[i]
		if e.on and not Moves(e.box) then HUD.GlideStop(e.box) end
	end
end

-- How many glide now, and whether the driver runs.
function HUD.Gliding()
	local n = 0
	for i = 1, G.n do
		if G.list[i].on then n = n + 1 end
	end
	return n, G.driver:Awake()
end

-- A piece placed again while it glides: it goes on from where it is drawn, to where it was placed. HUD.Apply notes
-- where it is drawn first (HUD.GlideBefore). Its entry is made the first time it is placed at all.
function HUD.GlideBefore(box)
	local e = G.of[box]
	if not (e and e.on) or G.laying then return end
	local l, b = Spot(box)
	e.bl, e.bb = l or false, b or false
end

hooksecurefunc(HUD, "Apply", function(box)
	local e = G.of[box]
	if not e then
		Entry(box)
		return
	end
	if not e.on or G.laying then return end
	if box:GetNumPoints() ~= 1 or G.k <= 0 then return Stop(e) end
	local p, rel, rp, x, y = box:GetPoint(1)
	if rel == nil or issecretvalue(p) or issecretvalue(rp) or issecretvalue(x) or issecretvalue(y)
		or type(x) ~= "number" or type(y) ~= "number" then
		return Stop(e)
	end
	e.point, e.rel, e.relPoint, e.x, e.y = p, rel, rp, x, y
	-- (Where it stands now with no offset of its own, and where it was drawn: the way left is from there.)
	local bl, bb = e.bl, e.bb
	e.bl, e.bb = false, false
	local l, b = Spot(box)
	if not (l and bl) then
		if e.own then Put(e, G.k) end
		return
	end
	local up = Owner(rel)
	if up == e or not (up and up.on) then up = nil end
	local k, s = G.k, box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local wx, wy = bl - l, bb - b
	e.ox, e.oy = wx / (k * s), wy / (k * s)
	e.own = abs(wx) > 0.01 or abs(wy) > 0.01
	e.dx, e.dy = (wx + (up and up.vx or 0)) / k, (wy + (up and up.vy or 0)) / k
	e.vx, e.vy = e.dx * k, e.dy * k
	if e.own then Put(e, k) end
	-- (What hangs from it goes with it: its notes of where it is drawn follow.)
	local list = G.list
	for i = 1, G.n do
		local c = list[i]
		if c.on and c ~= e and c.rel and Owner(c.rel) == e then
			local cs = c.box:GetEffectiveScale() / UIParent:GetEffectiveScale()
			c.dx, c.dy = c.ox * cs + e.dx, c.oy * cs + e.dy
			c.vx, c.vy = c.dx * k, c.dy * k
		end
	end
end)

-- A fight starts: what the game guards is at its place before the fight locks it.
local fight = CreateFrame("Frame")
fight:RegisterEvent("PLAYER_REGEN_DISABLED")
fight:SetScript("OnEvent", Shy.Clocked("hud: glides end as a fight starts", function()
	local list = G.list
	for i = 1, G.n do
		local e = list[i]
		if e.on and Guarded(e.box) then
			if e.own then Put(e, 0) end
			Stop(e)
		end
	end
end))
