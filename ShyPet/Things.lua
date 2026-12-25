-- What appears around the fox: hearts that float up when it is petted, the strawberry that falls into its paws, crumbs, and
-- the leaves that are left of it. While the fox eats, the strawberry is drawn in its animation frames. The frame for all of this is
-- made on first use, and its script only runs while something moves.
--
--   Things.Hearts(count)             lets hearts rise from the fox
--   Things.Treat(x, y)               a strawberry falls to x, y (UIParent units) and disappears there after Things.FALL
--                                    seconds, when the clip `catch` has it drawn
--   Things.Caught()                  hides it early
--   Things.Crumbs(x, y, wait)        a few crumbs fly from x, y, after `wait` seconds
--   Things.Leaves(x, y, dir, ledge)  throws the strawberry's leaves from x, y to the side `dir` (1 or -1). They land on `ledge`
--                                    (see Ground.lua), lie there for a while and fade. nil, or past the ledge's end: they fall
--                                    and fade
--   Things.Clear()                   removes everything
--   Things.Free()                    also lets the picture go, for when the fox is turned off

local _, ns = ...
local UI, Body = Shy.UI, ns.Body
local min, max, sin, pi, random = math.min, math.max, math.sin, math.pi, math.random

local Things = { FALL = 0.34 }
ns.Things = Things

-- The heart and the strawberry, below them its leaves and a crumb. CELLS: each one's texture coordinates.
local ART = "Interface\\AddOns\\ShyPet\\Media\\PetThings"
local CELLS = { heart = { 0, 0.5, 0, 0.5 }, berry = { 0.5, 1, 0, 0.5 }, leaves = { 0, 0.5, 0.5, 1 }, crumb = { 0.5, 1, 0.5, 1 } }

-- MOST: how many hearts there can be, CRUMBS: how many crumbs fly. Seconds: LIFE a heart is seen, APART between two, LIE the
-- leaves lie there, FADE they take to fade, SPECK a crumb is seen, TIP the leaves take to turn upright. In fox heights: HEART,
-- BERRY, CRUMB the sizes, RISE how far a heart floats, SWAY to each side, DROP how far the strawberry falls, REST the middle of
-- the leaves' texture above the ground (the leaves are in its upper part when upright), PULL and LIGHT the gravity per second
-- squared of the crumbs and the leaves, THROW the leaves' speed ahead and up. BOUNCE: the share of it they keep.
local T = { MOST = 6, LIFE = 1.3, APART = 0.16, HEART = 0.26, BERRY = 0.416, RISE = 0.75, SWAY = 0.05, DROP = 1.3,
	CRUMBS = 4, CRUMB = 0.075, SPECK = 0.55, LIE = 3.5, FADE = 1.2, TIP = 0.12, REST = -0.055, PULL = 9, LIGHT = 6,
	THROW = { 1.3, 1.7 }, BOUNCE = 0.3 }

local frame, driver, berry
local hearts, loose = {}, {}   -- loose: the crumbs, and the leaves as loose.leaves

local function Place(texture, x, y, size)
	texture:SetSize(size, size)
	texture:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
end

-- Moves a crumb or the leaves. `at` is when it starts and `gone` when it has faded. Returns true while it moves or fades.
local function Fly(o, now, tall)
	if now >= o.gone then
		o.at = nil
		o.art:Hide()
		return false
	end
	if now < o.at then return true end
	local dt = min(0.1, now - o.last)
	o.last = now
	if o.still then
		-- The texture has the leaves upside down, so half a turn puts them upright.
		if o.turn ~= pi then
			local step = pi / T.TIP * dt
			o.turn = o.turn < pi and min(pi, o.turn + step) or max(pi, o.turn - step)
			o.art:SetRotation(o.turn)
		end
	else
		o.vy = o.vy - o.pull * tall * dt
		o.x, o.y, o.turn = o.x + o.vx * dt, o.y + o.vy * dt, o.turn + o.spin * dt
		local floor = o.floor
		if floor and o.vy < 0 and o.y <= floor and o.y > floor - 0.5 * tall and o.x >= o.x0 and o.x <= o.x1 then
			o.y = floor
			if -o.vy < 0.8 * tall then
				o.still, o.turn = true, o.turn % (2 * pi)
			else
				o.vx, o.vy, o.spin = o.vx * 0.6, -o.vy * T.BOUNCE, o.spin * 0.6
			end
		end
		o.art:SetRotation(o.turn)
		Place(o.art, o.x, o.y, o.size * tall)
	end
	o.art:SetAlpha(min(1, (o.gone - now) / o.fade))
	o.art:Show()
	return true
end

-- Moves what moves. Returns true while something does.
local function Move()
	local now, tall, busy = GetTime(), Body.Tall(), false
	for _, h in ipairs(hearts) do
		if h.at then
			local p = (now - h.at) / T.LIFE
			if p >= 1 then
				h.at = nil
				h.art:Hide()
			else
				busy = true
				if p >= 0 then
					local out = 1 - (1 - p) * (1 - p)
					h.art:Show()
					h.art:SetAlpha(min(1, (1 - p) / 0.4))
					Place(h.art, h.x + (h.drift * out + T.SWAY * sin(h.turn + 7 * p)) * tall, h.y + T.RISE * out * tall,
						h.size * tall * min(1, 0.3 + p / 0.18))
				end
			end
		end
	end
	if berry.at then
		-- It turns over as it falls, because the fox holds it with the leaves down.
		local p = (now - berry.at) / Things.FALL
		if p < 1 then
			busy = true
			berry.art:SetAlpha(min(1, p / 0.2))
			berry.art:SetRotation(pi * p)
			Place(berry.art, berry.x, berry.y + T.DROP * (1 - p * p) * tall, T.BERRY * tall)
		else
			Things.Caught()
		end
	end
	for _, o in ipairs(loose) do
		if o.at and Fly(o, now, tall) then busy = true end
	end
	return busy
end

local function New(cell)
	local art = frame:CreateTexture(nil, "ARTWORK")
	art:SetTexCoord(unpack(CELLS[cell]))
	art:SetSnapToPixelGrid(false)
	art:SetTexelSnappingBias(0)
	art:Hide()
	return { art = art }
end

local function Each(fn)
	for _, h in ipairs(hearts) do fn(h) end
	for _, o in ipairs(loose) do fn(o) end
	fn(berry)
end

local function Ready()
	if not frame then
		frame = CreateFrame("Frame", nil, UIParent)
		frame:SetFrameStrata("HIGH")
		frame:SetFrameLevel(Body.frame:GetFrameLevel() + 1)
		for i = 1, T.MOST do hearts[i] = New("heart") end
		for i = 1, T.CRUMBS do loose[i] = New("crumb") end
		loose.leaves = New("leaves")
		loose[T.CRUMBS + 1] = loose.leaves
		berry = New("berry")
		driver = Shy.Driver(frame, "pet: hearts and treats", Move)
	end
	if frame.art then return end
	frame.art = true
	Each(function(o) UI.Mipped(o.art, ART) end)
end

function Things.Hearts(count)
	Ready()
	local tall, now = Body.Tall(), GetTime()
	for _, h in ipairs(hearts) do
		if count == 0 then break end
		if not h.at then
			count = count - 1
			h.at, now = now, now + T.APART
			h.x, h.y = Body.nowX + (0.10 * Body.dir + 0.5 * (random() - 0.5)) * tall, Body.nowY + (0.95 + 0.15 * random()) * tall
			h.drift, h.turn, h.size = 0.3 * (random() - 0.5), 6 * random(), T.HEART * (0.75 + 0.4 * random())
		end
	end
	driver:Wake()
end

function Things.Treat(x, y)
	Ready()
	berry.x, berry.y, berry.at = x, y, GetTime()
	berry.art:Show()
	driver:Wake()
end

function Things.Caught()
	if not berry then return end
	berry.at = nil
	berry.art:Hide()
end

-- Starts a loose piece at x, y with a speed in fox heights per second. It's gone after `life` seconds, the last `fade` of
-- them fading.
local function Throw(o, x, y, vx, vy, spin, size, wait, life, fade)
	local tall = Body.Tall()
	o.x, o.y, o.vx, o.vy, o.turn, o.spin, o.size = x, y, vx * tall, vy * tall, 0, spin, size
	o.at, o.pull = GetTime() + wait, T.PULL
	o.last, o.gone, o.fade, o.still, o.floor = o.at, o.at + life, fade, false, nil
	driver:Wake()
end

function Things.Crumbs(x, y, wait)
	Ready()
	for i = 1, T.CRUMBS do
		Throw(loose[i], x, y, 1.8 * (random() - 0.5), 0.6 + 0.9 * random(), 12 * (random() - 0.5), T.CRUMB * (0.7 + 0.6 * random()), wait,
			T.SPECK, 0.3)
	end
end

function Things.Leaves(x, y, dir, ledge)
	Ready()
	local leaves = loose.leaves
	Throw(leaves, x, y, T.THROW[1] * dir, T.THROW[2], -5 * dir, T.BERRY, 0, T.LIE + T.FADE, T.FADE)
	leaves.pull = T.LIGHT
	if ledge then leaves.floor, leaves.x0, leaves.x1 = ledge.y + T.REST * Body.Tall(), ledge.x0, ledge.x1 end
end

function Things.Clear()
	if not frame then return end
	Each(function(o)
		o.at = nil
		o.art:Hide()
	end)
	driver:Rest()
end

function Things.Free()
	if not frame then return end
	Things.Clear()
	if not frame.art then return end
	frame.art = nil
	Each(function(o) UI.Mipped(o.art, nil) end)
end
