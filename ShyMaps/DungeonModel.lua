-- Draws a dungeon's 3D model with textures whose corners are moved every frame. The models are in the load-on-demand
-- addon ShyMaps_Views, because they are several megabytes. Data\DungeonViews.lua only lists which places have one.
--
-- The model is a tree of flat shapes with three or four corners. Drawing walks the tree from the farthest shape to the
-- nearest, so near shapes cover far ones. Shapes that face away from the viewer are left out, which opens the near walls.
--
-- Terms:
--   place    n, w, u: yards north, west and up from the middle of the model
--   camera   n, w, u: where the viewer is. yaw: the direction it looks, in radians from north toward west. tilt: how far
--            it looks down, in radians. lens: units on the screen per yard across, one yard away. x, y: where the
--            middle of the view is, in units right and up from the parent's middle. wide, tall: the size of the view.
--            gn, gw, gu: the place it looks at (the aim).
--            over, under, open: hides the storey that blocks the view of the aim. These are shapes that reach above the
--            height `over`, are all above `under`, and come within `open` yards of the line from the camera to the aim.
--            over nil: hides nothing
--   slot     one texture. Slots are drawn in the order of their numbers
--
--   Model.Has(key)                 whether there is a model. Doesn't load ShyMaps_Views
--   Model.Load() -> data           loads ShyMaps_Views. Returns key -> the model as text, or nil without that addon
--   Model.Get(key) -> model        reads the model. Only the last one is kept
--   Model.Forget()                 drops the last one. Get reads it again
--   Model.Aim(camera)              sets the camera's axes from its yaw and tilt
--   Model.Spot(camera, n, w, u) -> x, y, depth   on the screen, units right and up from the parent's middle. nil: behind
--   Model.Ray(model, camera, x, y) -> n, w, u    the place seen at a point of the screen, or nil
--   Model.Ground(model, n, w, u) -> u            the height of the floor there, the one nearest to u. nil: no floor
--   Model.Above(model, n, w, u) -> u             the height of the lowest floor there that is above u. nil: none
--   Model.Canvas(parent) -> canvas
--   canvas:Draw(model, camera)
--   canvas:Rest()                  hides everything, and lets go of the picture and the working tables until the next Draw
--   canvas.used                    how many slots the last drawing took
--   canvas.LEVELS                  how many frame levels above the parent's it may use

local _, ns = ...

local Model = {}
ns.Journal.Model = Model

local FILE = "Interface\\AddOns\\ShyMaps\\Media\\Views\\%s"
local BASE, FIRST = 90, 35     -- the digits of the data: base and first character code
local NEAR = 0.8               -- yards. Anything nearer to the viewer is cut off
local BEND = 1.5               -- a shape whose far end is this many times farther than its near end is split
local LARGE = 40               -- units. Smaller shapes are never split
local SPLITS = 4               -- how many times a shape can be split
local SPECK = 1              -- square units. Smaller shapes are not drawn
local LAYERS = { "BACKGROUND", "BORDER", "ARTWORK", "OVERLAY" }
local SHEET = #LAYERS * 16     -- slots per frame: one per draw layer and sublevel, so their order is certain
local MOST = 64                -- frames
local abs, floor, max, min, sqrt, sin, cos = math.abs, math.floor, math.max, math.min, math.sqrt, math.sin, math.cos
local byte = string.byte

---------------------------------------------------------------------------
-- Reading a model
---------------------------------------------------------------------------
local PACK = "ShyMaps_Views"
local models   -- key -> the model as text. nil until PACK is loaded, false if it can't be
local last

function Model.Has(key)
	local listed = ns.data.dungeonViewed
	if not (listed and listed[key]) or models == false then return false end
	return models ~= nil or C_AddOns.DoesAddOnExist(PACK)
end

function Model.Load()
	if models == nil then
		if not C_AddOns.IsAddOnLoaded(PACK) then C_AddOns.LoadAddOn(PACK) end
		models = ns.T.dungeonViews or false
		ns.T.dungeonViews = nil
		if models and Shy.Memory then Shy.Memory.Keeps("dungeons: 3D models", models) end
	end
	return models or nil
end

function Model.Forget() last = nil end
if Shy.Memory then
	Shy.Memory.Cache("dungeons: the 3D model shown", Model.Forget, function() return last and #last.A or 0 end)
end

local function Triple(text)
	local n, w, u = text:match("^([^:]+):([^:]+):([^:]+)$")
	return tonumber(n), tonumber(w), tonumber(u)
end
Model.Triple = Triple

local function Digit(text, at)
	local code = byte(text, at)
	return code - FIRST - (code > 92 and 1 or 0)   -- 92, the backslash, is left out
end
local function Number(text, at)
	return Digit(text, at) * BASE + Digit(text, at + 1)
end

function Model.Get(key)
	if last and last.key == key then return last end
	local all = Model.Load()
	local data = all and all[key]
	if not data then return nil end
	local N, W, U, P, Q = {}, {}, {}, {}, {}        -- per point: the place, and across and down on the picture
	local lowN, lowW, lowU = Triple(data.low)
	local spanN, spanW, spanU = Triple(data.span)
	local top = BASE * BASE - 1
	local text = data.points
	for at = 1, #text, 10 do
		local i = #N + 1
		N[i] = lowN + spanN * Number(text, at) / top
		W[i] = lowW + spanW * Number(text, at + 2) / top
		U[i] = lowU + spanU * Number(text, at + 4) / top
		P[i], Q[i] = Number(text, at + 6) / top, Number(text, at + 8) / top
	end
	local A, B, C, D, along = {}, {}, {}, {}, {}   -- per shape: its corners (D false for a triangle), and whether it faces as the plane does
	-- Per node: the plane, the first and last shape on it, the nodes before and behind it, and a sphere around everything in it.
	local nodes = { n = {}, w = {}, u = {}, d = {}, from = {}, to = {}, front = {}, back = {}, cn = {}, cw = {}, cu = {}, r = {} }
	text = data.shapes
	local at, size = 1, #text
	local flag
	local function Shape()
		local i = #A + 1
		flag = Digit(text, at)
		A[i], B[i], C[i] = Number(text, at + 1) + 1, Number(text, at + 3) + 1, Number(text, at + 5) + 1
		at = at + 7
		D[i] = false
		if flag % 2 == 1 then
			D[i] = Number(text, at) + 1
			at = at + 2
		end
		along[i] = flag % 32 < 16
		return i
	end
	-- Returns the node's number and its box: the least and the most of n, w and u.
	local function Node()
		local id = #nodes.n + 1
		local i = Shape()
		local kind = flag
		local a, b, c = A[i], B[i], D[i] or C[i]
		local n, w, u
		if kind >= 32 then
			n, w, u = Number(text, at) / top * 2 - 1, Number(text, at + 2) / top * 2 - 1, Number(text, at + 4) / top * 2 - 1
			at = at + 6
		else
			local e, f = C[i], a
			local n1, w1, u1 = N[e] - N[f], W[e] - W[f], U[e] - U[f]       -- the two diagonals, or two sides
			local n2, w2, u2 = N[c] - N[b], W[c] - W[b], U[c] - U[b]
			if not D[i] then
				n1, w1, u1 = N[b] - N[a], W[b] - W[a], U[b] - U[a]
				n2, w2, u2 = N[c] - N[a], W[c] - W[a], U[c] - U[a]
			end
			n, w, u = w1 * u2 - u1 * w2, u1 * n2 - n1 * u2, n1 * w2 - w1 * n2
		end
		local long = sqrt(n * n + w * w + u * u)
		if long < 1e-9 then n, w, u, long = 0, 0, 1, 1 end
		n, w, u = n / long, w / long, u / long
		nodes.n[id], nodes.w[id], nodes.u[id] = n, w, u
		nodes.d[id] = n * N[a] + w * W[a] + u * U[a]
		nodes.from[id] = i
		while at <= size and floor(Digit(text, at) / 2) % 2 == 0 do Shape() end
		nodes.to[id] = #A
		local n0, n1, w0, w1, u0, u1 = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
		for s = i, #A do
			local pa, pb, pc = A[s], B[s], C[s]
			local pd = D[s] or pc
			n0, n1 = min(n0, N[pa], N[pb], N[pc], N[pd]), max(n1, N[pa], N[pb], N[pc], N[pd])
			w0, w1 = min(w0, W[pa], W[pb], W[pc], W[pd]), max(w1, W[pa], W[pb], W[pc], W[pd])
			u0, u1 = min(u0, U[pa], U[pb], U[pc], U[pd]), max(u1, U[pa], U[pb], U[pc], U[pd])
		end
		-- Every array gets its value for this node before the nodes below it are read, so all of them grow in order.
		nodes.front[id], nodes.back[id] = false, false
		nodes.cn[id], nodes.cw[id], nodes.cu[id], nodes.r[id] = 0, 0, 0, 0
		for bit = 4, 8, 4 do
			if floor(kind / bit) % 2 == 1 then
				local below, bn0, bn1, bw0, bw1, bu0, bu1 = Node()
				nodes[bit == 4 and "front" or "back"][id] = below
				n0, n1, w0, w1, u0, u1 = min(n0, bn0), max(n1, bn1), min(w0, bw0), max(w1, bw1), min(u0, bu0), max(u1, bu1)
			end
		end
		nodes.cn[id], nodes.cw[id], nodes.cu[id] = (n0 + n1) / 2, (w0 + w1) / 2, (u0 + u1) / 2
		nodes.r[id] = sqrt((n1 - n0) ^ 2 + (w1 - w0) ^ 2 + (u1 - u0) ^ 2) / 2
		return id, n0, n1, w0, w1, u0, u1
	end
	local root, n0, n1, w0, w1, u0, u1 = Node()
	local box = { { n0, n1 }, { w0, w1 }, { u0, u1 } }
	last = { key = key, data = data, N = N, W = W, U = U, P = P, Q = Q, A = A, B = B, C = C, D = D, along = along, nodes = nodes, root = root, box = box }
	return last
end

---------------------------------------------------------------------------
-- The camera
---------------------------------------------------------------------------
function Model.Aim(camera)
	local sy, cy, st, ct = sin(camera.yaw), cos(camera.yaw), sin(camera.tilt), cos(camera.tilt)
	camera.rn, camera.rw = sy, -cy                       -- right
	camera.an, camera.aw, camera.au = cy * ct, sy * ct, -st   -- ahead
	camera.un, camera.uw, camera.uu = cy * st, sy * st, ct    -- up
end

function Model.Spot(camera, n, w, u)
	n, w, u = n - camera.n, w - camera.w, u - camera.u
	local depth = n * camera.an + w * camera.aw + u * camera.au
	if depth < NEAR then return nil end
	local k = camera.lens / depth
	return camera.x + (n * camera.rn + w * camera.rw) * k, camera.y + (n * camera.un + w * camera.uw + u * camera.uu) * k, depth
end

-- Whether a line hits shape s, and how far along it. The line starts at (n, w, u) and goes in direction (dn, dw, du).
local function Hit(model, s, pn, pw, pu, pd, n, w, u, dn, dw, du)
	local slope = pn * dn + pw * dw + pu * du
	if abs(slope) < 1e-9 then return nil end
	local t = (pd - pn * n - pw * w - pu * u) / slope
	if t <= 0 then return nil end
	n, w, u = n + dn * t, w + dw * t, u + du * t
	local N, W, U = model.N, model.W, model.U
	local corner = { model.A[s], model.B[s], model.C[s], model.D[s] or nil }
	local side = model.along[s] and 1 or -1
	local from = corner[#corner]
	for _, to in ipairs(corner) do
		local en, ew, eu = N[to] - N[from], W[to] - W[from], U[to] - U[from]
		local fn, fw, fu = n - N[from], w - W[from], u - U[from]
		if ((ew * fu - eu * fw) * pn + (eu * fn - en * fu) * pw + (en * fw - ew * fn) * pu) * side < -0.01 then return nil end
		from = to
	end
	return t
end

-- Whether shape s blocks the view of the aim (see `over`, `under` and `open` at the top). view.over must be set.
local function Hidden(model, s, view)
	local a, b, c = model.A[s], model.B[s], model.C[s]
	local d = model.D[s] or c
	local U = model.U
	local top, bottom = max(U[a], U[b], U[c], U[d]), min(U[a], U[b], U[c], U[d])
	if top <= view.over or bottom <= view.under then return false end
	-- Where the line from the aim to the camera is at the shape's bottom and at its top. au isn't 0: the camera always
	-- looks down.
	local r, kn, kw = view.open, view.an / view.au, view.aw / view.au
	local n0, n1 = view.gn + kn * (bottom - view.gu), view.gn + kn * (top - view.gu)
	local N = model.N
	if max(N[a], N[b], N[c], N[d]) < min(n0, n1) - r or min(N[a], N[b], N[c], N[d]) > max(n0, n1) + r then return false end
	local w0, w1 = view.gw + kw * (bottom - view.gu), view.gw + kw * (top - view.gu)
	local W = model.W
	return max(W[a], W[b], W[c], W[d]) >= min(w0, w1) - r and min(W[a], W[b], W[c], W[d]) <= max(w0, w1) + r
end

function Model.Ray(model, camera, x, y)
	x, y = (x - camera.x) / camera.lens, (y - camera.y) / camera.lens
	local dn, dw, du = camera.an + camera.rn * x + camera.un * y, camera.aw + camera.rw * x + camera.uw * y, camera.au + camera.uu * y
	local nodes, best = model.nodes, nil
	local over = camera.over
	for id = 1, #nodes.n do
		local pn, pw, pu, pd = nodes.n[id], nodes.w[id], nodes.u[id], nodes.d[id]
		local before = pn * camera.n + pw * camera.w + pu * camera.u > pd
		for s = nodes.from[id], nodes.to[id] do
			if model.along[s] == before and not (over and Hidden(model, s, camera)) then
				local t = Hit(model, s, pn, pw, pu, pd, camera.n, camera.w, camera.u, dn, dw, du)
				if t and (not best or t < best) then best = t end
			end
		end
	end
	if not best then return nil end
	return camera.n + dn * best, camera.w + dw * best, camera.u + du * best
end

-- above: only floors higher than u.
local function Floor(model, n, w, u, above)
	local nodes, best = model.nodes, nil
	for id = 1, #nodes.n do
		local pu = nodes.u[id]
		if abs(pu) > 0.5 then
			for s = nodes.from[id], nodes.to[id] do
				if model.along[s] == (pu > 0) then
					local t = Hit(model, s, nodes.n[id], nodes.w[id], pu, nodes.d[id], n, w, 1000, 0, 0, -1)
					local high = t and 1000 - t
					if high and (not above or high > u) and (not best or abs(high - u) < abs(best - u)) then best = high end
				end
			end
		end
	end
	return best
end

function Model.Ground(model, n, w, u) return Floor(model, n, w, u) end
function Model.Above(model, n, w, u) return Floor(model, n, w, u, true) end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
function Model.Canvas(parent)
	local canvas = { used = 0, LEVELS = MOST + 1 }
	local slots, shown = {}, {}    -- per slot: its texture, and the shape whose part of the picture it has. false: part of a split shape
	local frames = {}
	local file
	local drawn = 0
	local stamp, frame = {}, 0     -- per point: the last frame it was placed in
	local X, Y, Z = {}, {}, {}     -- ... and where that is: units right and up on the screen, and yards from the viewer
	local held = {}                -- corners of the shapes being split: five numbers each. Right and up in yards, depth, and the picture's two
	local model, camera, lens, x0, y0

	local function Slot(i)
		local sheet = floor((i - 1) / SHEET) + 1
		if sheet > MOST then return nil end
		local host = frames[sheet]
		if not host then
			host = CreateFrame("Frame", nil, parent)
			host:SetAllPoints()
			host:SetFrameLevel(parent:GetFrameLevel() + sheet)
			frames[sheet] = host
		end
		local t = host:CreateTexture()
		local order = (i - 1) % SHEET
		t:SetDrawLayer(LAYERS[floor(order / 16) + 1], order % 16 - 8)
		t:SetSize(2, 2)
		t:SetPoint("CENTER", parent, "CENTER")
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
		t:SetTexture(file, "CLAMP", "CLAMP", "TRILINEAR")
		slots[i] = t
		return t
	end

	-- The next slot at four corners. The texture is 2 by 2 units around the middle: each offset is from its corner there.
	local function Put(ax, ay, bx, by, cx, cy, dx, dy)
		local i = canvas.used + 1
		local t = slots[i] or Slot(i)
		if not t then return nil end
		canvas.used = i
		t:SetVertexOffset(UPPER_LEFT_VERTEX, ax + 1, ay - 1)
		t:SetVertexOffset(LOWER_LEFT_VERTEX, bx + 1, by + 1)
		t:SetVertexOffset(LOWER_RIGHT_VERTEX, cx - 1, cy + 1)
		t:SetVertexOffset(UPPER_RIGHT_VERTEX, dx - 1, dy - 1)
		return t, i
	end

	-- Copies corner `from` of `held` to corner `to`, or puts the point between two corners there.
	local function Copy(from, to)
		for k = 1, 5 do held[to * 5 + k] = held[from * 5 + k] end
	end
	local function Between(a, b, share, to)
		for k = 1, 5 do
			local v = held[a * 5 + k]
			held[to * 5 + k] = v + (held[b * 5 + k] - v) * share
		end
	end

	-- Draws `count` corners of `held` from corner `at` on. A shape seen at a slant is split, because the picture on a
	-- texture doesn't get smaller with distance.
	local function Part(at, count, splits)
		if count > 4 then
			local top = at + count
			Copy(at, top)
			for k = 3, count - 1 do Copy(at + k, top + k - 2) end
			Part(top, count - 2, splits)
			count = 4
		end
		local near, far = math.huge, 0
		local left, right, low, high = math.huge, -math.huge, math.huge, -math.huge
		for k = at, at + count - 1 do
			local z = held[k * 5 + 3]
			local x, y = held[k * 5 + 1] / z * lens, held[k * 5 + 2] / z * lens
			near, far = min(near, z), max(far, z)
			left, right, low, high = min(left, x), max(right, x), min(low, y), max(high, y)
		end
		if x0 + left > camera.wide / 2 or x0 + right < -camera.wide / 2 or y0 + low > camera.tall / 2 or y0 + high < -camera.tall / 2 then return end
		if splits < SPLITS and far > near * BEND and max(right - left, high - low) > LARGE then
			local top = at + count
			local function Slant(a, b) return abs(held[a * 5 + 3] - held[b * 5 + 3]) end
			if count == 4 then
				local a, b, c, d = at, at + 1, at + 2, at + 3
				if Slant(a, b) + Slant(c, d) < Slant(b, c) + Slant(d, a) then a, b, c, d = b, c, d, a end
				Between(a, b, 0.5, top + 1)
				Between(c, d, 0.5, top + 2)
				Copy(a, top)
				Copy(d, top + 3)
				Part(top, 4, splits + 1)
				Between(a, b, 0.5, top)
				Between(c, d, 0.5, top + 3)
				Copy(b, top + 1)
				Copy(c, top + 2)
				Part(top, 4, splits + 1)
			else
				local a, b, c = at, at + 1, at + 2
				if Slant(b, c) >= Slant(a, b) and Slant(b, c) >= Slant(c, a) then a, b, c = b, c, a
				elseif Slant(c, a) >= Slant(a, b) then a, b, c = c, a, b end
				Copy(a, top)
				Between(a, b, 0.5, top + 1)
				Copy(c, top + 2)
				Part(top, 3, splits + 1)
				Between(a, b, 0.5, top)
				Copy(b, top + 1)
				Copy(c, top + 2)
				Part(top, 3, splits + 1)
			end
			return
		end
		local a, b, c = at * 5, at * 5 + 5, at * 5 + 10
		local d = count == 4 and at * 5 + 15 or c
		local ka, kb, kc, kd = lens / held[a + 3], lens / held[b + 3], lens / held[c + 3], lens / held[d + 3]
		local t, i = Put(x0 + held[a + 1] * ka, y0 + held[a + 2] * ka, x0 + held[b + 1] * kb, y0 + held[b + 2] * kb,
			x0 + held[c + 1] * kc, y0 + held[c + 2] * kc, x0 + held[d + 1] * kd, y0 + held[d + 2] * kd)
		if t then
			t:SetTexCoord(held[a + 4], held[a + 5], held[b + 4], held[b + 5], held[d + 4], held[d + 5], held[c + 4], held[c + 5])
			shown[i] = false
		end
	end

	-- A shape that reaches behind the viewer or needs splitting.
	local function Close(s)
		local corner = { model.A[s], model.B[s], model.C[s], model.D[s] or nil }
		local count = #corner
		for k, p in ipairs(corner) do
			local n, w, u = model.N[p] - camera.n, model.W[p] - camera.w, model.U[p] - camera.u
			local at = (k - 1) * 5
			held[at + 1] = n * camera.rn + w * camera.rw
			held[at + 2] = n * camera.un + w * camera.uw + u * camera.uu
			held[at + 3] = n * camera.an + w * camera.aw + u * camera.au
			held[at + 4], held[at + 5] = model.P[p], model.Q[p]
		end
		local top, kept = count, 0
		for k = 0, count - 1 do
			local m = (k + 1) % count
			local z, after = held[k * 5 + 3], held[m * 5 + 3]
			if z >= NEAR then
				Copy(k, top + kept)
				kept = kept + 1
			end
			if (z >= NEAR) ~= (after >= NEAR) then
				Between(k, m, (NEAR - z) / (after - z), top + kept)
				kept = kept + 1
			end
		end
		if kept >= 3 then Part(top, kept, 0) end
	end

	function canvas:Draw(what, view)
		if model ~= what then
			file = FILE:format(what.key)
			for _, t in ipairs(slots) do t:SetTexture(file, "CLAMP", "CLAMP", "TRILINEAR") end
			wipe(shown)
			wipe(stamp)
		end
		model, camera, lens, x0, y0 = what, view, view.lens, view.x, view.y
		frame = frame + 1
		self.used = 0
		local N, W, U, P, Q, A, B, C, D, along = what.N, what.W, what.U, what.P, what.Q, what.A, what.B, what.C, what.D, what.along
		local nodes = what.nodes
		local pn, pw, pu, pd, from, to, front, back = nodes.n, nodes.w, nodes.u, nodes.d, nodes.from, nodes.to, nodes.front, nodes.back
		local cn, cw, cu, cr = nodes.cn, nodes.cw, nodes.cu, nodes.r
		local en, ew, eu = view.n, view.w, view.u
		local rn, rw, an, aw, au, un, uw, uu = view.rn, view.rw, view.an, view.aw, view.au, view.un, view.uw, view.uu
		-- The sides of the view: how far right and up it reaches a yard away, and what a sphere's radius adds there.
		local tx, ty = (view.wide / 2 + abs(x0)) / lens, (view.tall / 2 + abs(y0)) / lens
		local kx, ky = sqrt(1 + tx * tx), sqrt(1 + ty * ty)
		local over = view.over

		local function Place(p)
			stamp[p] = frame
			local n, w, u = N[p] - en, W[p] - ew, U[p] - eu
			local z = n * an + w * aw + u * au
			Z[p] = z
			if z >= NEAR then
				local k = lens / z
				X[p], Y[p] = x0 + (n * rn + w * rw) * k, y0 + (n * un + w * uw + u * uu) * k
			end
		end

		-- inside: everything in the node is known to be in view.
		local function Walk(id, inside)
			if not inside then
				local n, w, u, r = cn[id] - en, cw[id] - ew, cu[id] - eu, cr[id]
				local z = n * an + w * aw + u * au
				local x, y = abs(n * rn + w * rw) - z * tx, abs(n * un + w * uw + u * uu) - z * ty
				if z < NEAR - r or x > r * kx or y > r * ky then return end
				inside = z > NEAR + r and x < -r * kx and y < -r * ky
			end
			local before = pn[id] * en + pw[id] * ew + pu[id] * eu > pd[id]
			local far, near = back[id], front[id]
			if not before then far, near = near, far end
			if far then Walk(far, inside) end
			for s = from[id], to[id] do
				if along[s] == before and not (over and Hidden(what, s, view)) then
					local a, b, c, d = A[s], B[s], C[s], D[s] or C[s]
					if stamp[a] ~= frame then Place(a) end
					if stamp[b] ~= frame then Place(b) end
					if stamp[c] ~= frame then Place(c) end
					if stamp[d] ~= frame then Place(d) end
					local za, zb, zc, zd = Z[a], Z[b], Z[c], Z[d]
					local least, most = min(za, zb, zc, zd), max(za, zb, zc, zd)
					if least < NEAR then
						if most >= NEAR then Close(s) end
					else
						local ax, ay, bx, by, cx, cy, dx, dy = X[a], Y[a], X[b], Y[b], X[c], Y[c], X[d], Y[d]
						local area = abs((cx - ax) * (dy - by) - (dx - bx) * (cy - ay))
						if d == c then area = abs((bx - ax) * (cy - ay) - (cx - ax) * (by - ay)) end
						if area > SPECK then
							if most > least * BEND and max(abs(cx - ax), abs(cy - ay), abs(dx - bx), abs(dy - by)) > LARGE then
								Close(s)
							else
								local t, i = Put(ax, ay, bx, by, cx, cy, dx, dy)
								if t and shown[i] ~= s then
									shown[i] = s
									t:SetTexCoord(P[a], Q[a], P[b], Q[b], P[d], Q[d], P[c], Q[c])
								end
							end
						end
					end
				end
			end
			if near then Walk(near, inside) end
		end
		Walk(what.root, false)
		for i = drawn + 1, self.used do slots[i]:Show() end
		for i = self.used + 1, drawn do slots[i]:Hide() end
		drawn = self.used
	end

	-- Textures can't be destroyed, so they are kept for the next Draw, without a picture.
	function canvas:Rest()
		if not model then return end
		model, camera = nil, nil
		for _, t in ipairs(slots) do
			t:Hide()
			t:SetTexture(nil)
		end
		self.used, drawn = 0, 0
		shown, stamp, X, Y, Z, held = {}, {}, {}, {}, {}, {}
	end

	return canvas
end
