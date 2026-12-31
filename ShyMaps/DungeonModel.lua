-- Draws a dungeon's 3D model with textures whose corners are moved every frame. The models are in the load-on-demand
-- addon ShyMaps_Views, because they are several megabytes. Data\DungeonViews.lua only lists which places have one.
--
-- The model is a tree of flat shapes with three or four corners. Drawing walks the tree from the farthest shape to the
-- nearest, so near shapes cover far ones. Shapes that face away from the viewer are left out, which opens the near walls.
--
-- Terms:
--   place    n, w, u: yards north, west and up from the middle of the model
--   camera   n, w, u: where the viewer is. yaw: the direction it looks, in radians from north toward west. tilt: how far
--            it looks down, in radians, below 0 up. lens: units on the screen per yard across, one yard away. x, y: where the
--            middle of the view is, in units right and up from the parent's middle. wide, tall: the size of the view.
--            gn, gw, gu: the place it looks at (the aim).
--            over, under, open: hides the storey that blocks the view of the aim. These are shapes that reach above the
--            height `over`, are all above `under`, and come within `open` yards of the line from the camera to the aim.
--            over nil: hides nothing
--            bare: the thickness of floors nearer to the camera than this isn't drawn, in yards. nil: all of it is
--            haze: yards from the camera at which shapes have the full color of the air (AIR). nil: no haze
--   slot     one texture. Slots are drawn in the order of their numbers
--   rise     how high a point is on its wall: 0 at the foot, 1 at the top. The points of a liquid have 1. Only in models
--            that have the fine layer: close to the viewer, small brush strokes over the picture. On a wall they include the
--            dark line at its foot and the light along its top
--
--   Model.Has(key)                 whether there is a model. Doesn't load ShyMaps_Views
--   Model.Walks(key)               whether the model has a floor to walk on. Older ones can only be looked at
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
--   canvas.most                    how many there can be. A drawing that needs more leaves out the smallest shapes
--   canvas.LEVELS                  how many frame levels above the parent's it may use

local _, ns = ...

local Model = {}
ns.Journal.Model = Model

local FILE = "Interface\\AddOns\\ShyMaps\\Media\\Views\\%s"
local BASE, FIRST = 90, 35     -- the digits of the data: base and first character code
local NEAR = 0.8               -- yards. Anything nearer to the viewer is cut off
local WARP = 5                 -- units. A texture is stretched evenly over its triangle, with no regard to depth. Where the picture would be this
                               -- far from its place because of that, the shape is split. Otherwise strokes bend at each diagonal
local LARGE = 40               -- units. A larger shape is checked for being thin
local SPLITS = 6               -- how many times a shape can be split
local SPECK = 1.5            -- square units. Smaller shapes are not drawn
local AIR = { 0.27, 0.36, 0.56 }   -- what the farthest shapes are multiplied by
local STEPS = 24               -- how many steps of haze there are, so a slot's colors change seldom
local FINE = "Interface\\AddOns\\ShyMaps\\Media\\DungeonFine"   -- the strokes: DungeonFineFloor, DungeonFineWall
local STEEP = 0.8              -- how much of a floor's normal points up at least, 0 to 1, for it to have strokes
local TILE = 12                -- yards across which the strokes repeat
local FINE_NONE, FINE_FULL = 5, 15   -- units a yard takes on the screen where the strokes begin to show, and where they are full
local LAP = 0.35               -- units each shape reaches over its neighbours at least. Close to the camera it's the rounding of the points (grain)
local SEAM = 2                 -- units a long floor shape close to the camera reaches over its neighbours at most
local POINT = 3                -- units a shape grows along its longest side at most
local TRIFLE = 8               -- ... and the same for the thickness of a floor, which is only an outline at that size
local THIN = 1.1               -- units. A larger shape that is thinner than this on the screen would be a stray line, and isn't drawn, except a floor's
local GRAZE = 0.7              -- yards. A wall is not drawn if the camera is this close to its plane and it begins within GRAZE_FAR yards:
local GRAZE_FAR = 9            -- seen along its surface, it would be a dark bar across the view
local LAYERS = { "BACKGROUND", "BORDER", "ARTWORK", "OVERLAY" }
local SHEET = #LAYERS * 8      -- slots per frame: each takes two sublevels of a draw layer, the second for the strokes
local MOST = 96                -- frames
local LOOK = 6                 -- slots looked ahead for the one that has the shape's part of the picture already (see Find)
local OVER = 3                 -- units a shape close to the camera may reach over the sides of the view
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

function Model.Walks(key)
	return Model.Has(key) and ns.data.dungeonViewed[key] == "walk"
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
	local R   -- the points' rise, or nil
	if data.rise and #data.rise == #N then
		R = {}
		for i = 1, #N do R[i] = Digit(data.rise, i) / (BASE - 1) end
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
	-- What each shape is: "Floor" or "Wall" with strokes, "Edge" for the thickness of a floor, false for the rest.
	local what = {}
	for id = 1, #nodes.n do
		local level = abs(nodes.u[id]) > 0.6
		for s = nodes.from[id], nodes.to[id] do
			local a, b, c = R and R[A[s]], R and R[B[s]], R and R[C[s]]
			if not R then what[s] = false
			elseif level then what[s] = a < 0.5 and "Floor" or false
			elseif a ~= b or b ~= c then what[s] = "Wall"
			else what[s] = abs(a - 0.5) < 0.02 and "Edge" or false end
		end
	end
	local box = { { n0, n1 }, { w0, w1 }, { u0, u1 } }
	last = { key = key, data = data, N = N, W = W, U = U, P = P, Q = Q, R = R, A = A, B = B, C = C, D = D, along = along, what = what, nodes = nodes,
		grain = max(spanN, spanW, spanU) / top,   -- yards between two values a point's coordinate can have
		root = root, box = box }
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
	local side = model.along[s] and 1 or -1
	local from = model.D[s] or model.C[s]
	for k = 1, 4 do
		local to
		if k == 1 then to = model.A[s] elseif k == 2 then to = model.B[s] elseif k == 3 then to = model.C[s] else to = model.D[s] end
		if to and to ~= from then
			local en, ew, eu = N[to] - N[from], W[to] - W[from], U[to] - U[from]
			local fn, fw, fu = n - N[from], w - W[from], u - U[from]
			if ((ew * fu - eu * fw) * pn + (eu * fn - en * fu) * pw + (en * fw - ew * fn) * pu) * side < -0.01 then return nil end
			from = to
		end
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
	-- Where the line from the aim to the camera is at the shape's bottom and at its top. au isn't 0: `over` is only set while
	-- the camera looks down.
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
	local en, ew, eu = camera.n, camera.w, camera.u
	local long = dn * dn + dw * dw + du * du
	local cn, cw, cu, cr, front, back = nodes.cn, nodes.cw, nodes.cu, nodes.r, nodes.front, nodes.back
	local function Cast(id)
		-- The line has to pass the sphere around everything in the node, and closer than what it has hit so far.
		local n, w, u, r = cn[id] - en, cw[id] - ew, cu[id] - eu, cr[id] + 0.01
		local along = (n * dn + w * dw + u * du) / long
		local off = n * n + w * w + u * u - along * along * long
		local reach = r / sqrt(long)
		if off > r * r or along + reach < 0 or best and along - reach > best then return end
		local pn, pw, pu, pd = nodes.n[id], nodes.w[id], nodes.u[id], nodes.d[id]
		local before = pn * en + pw * ew + pu * eu > pd
		local near, far = front[id], back[id]
		if not before then near, far = far, near end
		if near then Cast(near) end
		for s = nodes.from[id], nodes.to[id] do
			if model.along[s] == before and not (over and Hidden(model, s, camera)) then
				local t = Hit(model, s, pn, pw, pu, pd, en, ew, eu, dn, dw, du)
				if t and (not best or t < best) then best = t end
			end
		end
		if far then Cast(far) end
	end
	Cast(model.root)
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
	local canvas = { used = 0, most = MOST * SHEET, LEVELS = MOST + 1 }
	local slots, shown = {}, {}    -- per slot: its texture, and the shape whose part of the picture it has. false: part of a split shape
	local up = {}                  -- per slot: true while its texture is shown
	local speck, full = SPECK, false   -- the least area of a shape that is drawn, twice, and whether the slots ran out
	local frames = {}
	local file
	local drawn = 0                -- the last slot of the last drawing
	local filled = 0               -- how many slots of this drawing have a shape. The others were left out by Find
	local tones = {}               -- per slot: its haze, as one number (see Tone). nil: none
	-- Per slot: a texture for each kind of strokes, because giving a texture another file is slow. fine: the one in use. faded:
	-- its alphas, nil while it's hidden. filed: the textures of all of them that have their file.
	local floors, walls, fine, faded, filed = {}, {}, {}, {}, {}
	local stroked = {}             -- per slot: the shape its strokes are placed for. false: part of a split shape
	local stamp, frame = {}, 0     -- per point: the last frame it was placed in
	local X, Y, Z = {}, {}, {}     -- ... and where that is: units right and up on the screen, and yards from the viewer
	-- Corners of the shapes being split: right, up and depth in yards, right and up on the screen, the picture's two, the strokes' two.
	local HX, HY, HZ, SX, SY, HP, HQ, HG, HH = {}, {}, {}, {}, {}, {}, {}, {}, {}
	local model, camera, lens, x0, y0
	local grain                    -- units the rounding of a point takes on the screen a yard away
	local SetOffset                -- the textures' SetVertexOffset. Called for four corners of every shape in every frame
	local kind                     -- of the shape being drawn: "Floor" or "Wall" for its strokes, or nil without any
	local oax, oay, obx, oby, ocx, ocy, odx, ody   -- the last slot's vertex offsets: upper left, lower left, lower right, upper right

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
		t:SetDrawLayer(LAYERS[floor(order / 8) + 1], order % 8 * 2 - 8)
		t:SetSize(2, 2)
		t:SetPoint("CENTER", parent, "CENTER")
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
		t:SetTexture(file, "CLAMP", "CLAMP", "TRILINEAR")
		slots[i] = t
		SetOffset = SetOffset or t.SetVertexOffset
		return t
	end

	-- The texture for the strokes over slot i. wall: which of the two pictures.
	local function Strokes(i, wall)
		local set = wall and walls or floors
		local t = set[i]
		if not t then
			t = frames[floor((i - 1) / SHEET) + 1]:CreateTexture()
			local order = (i - 1) % SHEET
			t:SetDrawLayer(LAYERS[floor(order / 8) + 1], order % 8 * 2 - 7)
			t:SetSize(2, 2)
			t:SetPoint("CENTER", parent, "CENTER")
			t:SetSnapToPixelGrid(false)
			t:SetTexelSnappingBias(0)
			t:Hide()
			set[i] = t
		end
		if not filed[t] then
			filed[t] = true
			t:SetTexture(FINE .. (wall and "Wall" or "Floor"), "REPEAT", wall and "CLAMP" or "REPEAT", "TRILINEAR")
		end
		if fine[i] ~= t then
			if faded[i] then fine[i]:Hide() end
			fine[i], faded[i], stroked[i] = t, nil, nil
		end
		return t
	end

	local function Drop(i)
		up[i] = nil
		slots[i]:Hide()
		if faded[i] then
			faded[i] = nil
			fine[i]:Hide()
		end
	end

	-- When a shape comes into view, those after it would all move on by a slot and need another part of the picture and other
	-- colors. If one of the next slots has shape s already, the ones before it stay empty instead.
	local function Find(s)
		local i = canvas.used + 1
		if shown[i] == s then return end
		for k = i + 1, min(i + LOOK, drawn) do
			if shown[k] == s then
				for j = i, k - 1 do
					if up[j] then Drop(j) end
				end
				canvas.used = k - 1
				return
			end
		end
	end

	-- The next slot at four corners. cross: twice the area, long: the longest side or diagonal along an axis, near: the least
	-- depth. Returns nil if the shape is too thin or there are no slots left. The texture is 2 by 2 units around the middle:
	-- each offset is from its corner there. level: it is a floor.
	local function Put(ax, ay, bx, by, cx, cy, dx, dy, cross, long, near, level)
		if long > LARGE and not level and cross / 2 < THIN * long then return nil end
		local i = canvas.used + 1
		local t = i <= canvas.most and (slots[i] or Slot(i))
		if not t then
			full = true
			return nil
		end
		canvas.used, filled = i, filled + 1
		if not up[i] then
			up[i] = true
			t:Show()
		end
		local mx, my = (ax + bx + cx + dx) / 4, (ay + by + cy + dy) / 4
		-- Every corner goes straight away from the middle, so every edge moves outward, by about LAP. Neighbours then overlap a
		-- little. Without that the background shows between them as a dotted line.
		local lap = grain / near
		if lap < LAP then lap = LAP end
		-- A pointed corner is far from the middle, so it moves the most: POINT limits that, or it sticks out of a wall as a thorn.
		local grow, most = 3 * lap * long / (cross + 0.001), min(3.5 * lap, POINT) / (long + 0.01)
		if grow > most then
			grow = most
			if level and lap > LAP then
				if lap > SEAM then lap = SEAM end
				-- Long and narrow. Growing from the middle hardly moves the long sides, so the corners also
				-- move away from the middle line, which runs along the longest side.
				local ex, ey, size = bx - ax, by - ay, 0
				size = ex * ex + ey * ey
				for k = 1, 3 do
					local gx, gy
					if k == 1 then gx, gy = cx - bx, cy - by elseif k == 2 then gx, gy = dx - cx, dy - cy else gx, gy = ax - dx, ay - dy end
					local other = gx * gx + gy * gy
					if other > size then ex, ey, size = gx, gy, other end
				end
				size = sqrt(size)
				local px, py = -ey / size, ex / size
				local a, b = (ax - mx) * px + (ay - my) * py, (bx - mx) * px + (by - my) * py
				local c, d = (cx - mx) * px + (cy - my) * py, (dx - mx) * px + (dy - my) * py
				-- Corners near the middle line move less, so the shape doesn't fold over.
				local all = 2 * lap / max(0.01, abs(a), abs(b), abs(c), abs(d))
				a, b = max(-lap, min(lap, a * all)), max(-lap, min(lap, b * all))
				c, d = max(-lap, min(lap, c * all)), max(-lap, min(lap, d * all))
				ax, ay, bx, by = ax + px * a, ay + py * a, bx + px * b, by + py * b
				cx, cy, dx, dy = cx + px * c, cy + py * c, dx + px * d, dy + py * d
			end
		end
		local all = 1 + grow
		mx, my = mx * grow, my * grow
		ax, ay, bx, by = ax * all - mx + 1, ay * all - my - 1, bx * all - mx + 1, by * all - my + 1
		cx, cy, dx, dy = cx * all - mx - 1, cy * all - my + 1, dx * all - mx - 1, dy * all - my - 1
		oax, oay, obx, oby, ocx, ocy, odx, ody = ax, ay, bx, by, cx, cy, dx, dy
		SetOffset(t, UPPER_LEFT_VERTEX, ax, ay)
		SetOffset(t, LOWER_LEFT_VERTEX, bx, by)
		SetOffset(t, LOWER_RIGHT_VERTEX, cx, cy)
		SetOffset(t, UPPER_RIGHT_VERTEX, dx, dy)
		return t, i
	end

	-- Colors slot i with the haze at its corners, whose depths are given. A gradient has two ends, so it runs the way in which
	-- the depth changes more. Returns true if that is from corners a and d to b and c, false if from a and b to c and d.
	local function Tone(t, i, za, zb, zc, zd)
		local down = abs(za - zb) + abs(zd - zc) >= abs(zb - zc) + abs(zd - za)
		local haze = camera.haze
		if not haze then
			if tones[i] then
				tones[i] = nil
				Shy.Gradient(t, "VERTICAL", 1, 1, 1, 1, 1, 1, 1, 1)
			end
			return down
		end
		local first, second = za + (down and zd or zb), zc + (down and zb or zd)
		first, second = floor(min(1, first / 2 / haze) * STEPS + 0.5), floor(min(1, second / 2 / haze) * STEPS + 0.5)
		-- With one color all over, the way it runs makes no difference.
		local tone = (first * (STEPS + 1) + second) * 2 + (down and first ~= second and 1 or 0)
		if tones[i] == tone then return down end
		tones[i] = tone
		first, second = first / STEPS, second / STEPS
		local ar, ag, ab = 1 - (1 - AIR[1]) * first, 1 - (1 - AIR[2]) * first, 1 - (1 - AIR[3]) * first
		local br, bg, bb = 1 - (1 - AIR[1]) * second, 1 - (1 - AIR[2]) * second, 1 - (1 - AIR[3]) * second
		-- A vertical gradient starts at the bottom, a horizontal one at the left.
		if down then
			Shy.Gradient(t, "VERTICAL", br, bg, bb, 1, ar, ag, ab, 1)
		else
			Shy.Gradient(t, "HORIZONTAL", ar, ag, ab, 1, br, bg, bb, 1)
		end
		return down
	end

	-- Shows the strokes over slot i, which has to be the last one Put placed, or hides them where a yard is too small for them.
	-- They have the slot's vertex offsets, because a smaller texture would leave a line along its edges. down: see Tone.
	-- Returns the texture if it needs its texture coordinates.
	local function Over(i, s, down, za, zb, zc, zd)
		local t = fine[i]
		if kind and lens / min(za, zb, zc, zd) > FINE_NONE then
			local span = FINE_FULL - FINE_NONE
			local first, second = za + (down and zd or zb), zc + (down and zb or zd)
			first = max(0, min(1, (lens * 2 / first - FINE_NONE) / span))
			second = max(0, min(1, (lens * 2 / second - FINE_NONE) / span))
			if first + second > 0.02 then
				t = Strokes(i, kind == "Wall")
				t:SetVertexOffset(UPPER_LEFT_VERTEX, oax, oay)
				t:SetVertexOffset(LOWER_LEFT_VERTEX, obx, oby)
				t:SetVertexOffset(LOWER_RIGHT_VERTEX, ocx, ocy)
				t:SetVertexOffset(UPPER_RIGHT_VERTEX, odx, ody)
				first, second = floor(first * STEPS + 0.5), floor(second * STEPS + 0.5)
				local fade = (first * (STEPS + 1) + second) * 2 + (down and first ~= second and 1 or 0)
				if faded[i] ~= fade then
					if not faded[i] then t:Show() end
					faded[i] = fade
					first, second = first / STEPS, second / STEPS
					if down then
						Shy.Gradient(t, "VERTICAL", 1, 1, 1, second, 1, 1, 1, first)
					else
						Shy.Gradient(t, "HORIZONTAL", 1, 1, 1, first, 1, 1, 1, second)
					end
				end
				if s and stroked[i] == s then return nil end
				stroked[i] = s
				return t
			end
		end
		if faded[i] then
			faded[i] = nil
			t:Hide()
		end
	end

	-- Copies corner `from` of the shape being split to corner `to`, or puts the point between two corners there.
	local function Copy(from, to)
		HX[to], HY[to], HZ[to], SX[to], SY[to] = HX[from], HY[from], HZ[from], SX[from], SY[from]
		HP[to], HQ[to], HG[to], HH[to] = HP[from], HQ[from], HG[from], HH[from]
	end
	local function Between(a, b, share, to)
		local x, y, z = HX[a], HY[a], HZ[a]
		x, y, z = x + (HX[b] - x) * share, y + (HY[b] - y) * share, z + (HZ[b] - z) * share
		HX[to], HY[to], HZ[to], SX[to], SY[to] = x, y, z, x0 + x / z * lens, y0 + y / z * lens
		local p, q = HP[a], HQ[a]
		HP[to], HQ[to] = p + (HP[b] - p) * share, q + (HQ[b] - q) * share
		if kind then
			p, q = HG[a], HH[a]
			HG[to], HH[to] = p + (HG[b] - p) * share, q + (HH[b] - q) * share
		end
	end
	-- How long the side between two corners is on the screen, the longer of across and up.
	local function Long(a, b)
		local x, y = SX[a] - SX[b], SY[a] - SY[b]
		if x < 0 then x = -x end
		if y < 0 then y = -y end
		return x > y and x or y
	end

	-- Draws `count` corners from corner `at` on. A shape seen at a slant is split, because the picture on a texture doesn't get
	-- smaller with distance.
	local function Part(at, count, splits)
		if count > 4 then
			local top = at + count
			Copy(at, top)
			for k = 3, count - 1 do Copy(at + k, top + k - 2) end
			Part(top, count - 2, splits)
			count = 4
		end
		local near, far = HZ[at], HZ[at]
		local left, low = SX[at], SY[at]
		local right, high = left, low
		for k = at + 1, at + count - 1 do
			local x, y, z = SX[k], SY[k], HZ[k]
			if z < near then near = z elseif z > far then far = z end
			if x < left then left = x elseif x > right then right = x end
			if y < low then low = y elseif y > high then high = y end
		end
		if left > camera.wide / 2 or right < -camera.wide / 2 or low > camera.tall / 2 or high < -camera.tall / 2 then return end
		if splits < SPLITS and max(right - left, high - low) * (far - near) > 2 * WARP * (far + near) then
			local top = at + count
			-- The longer side is split. That brings the edges of the halves closer to parallel.
			if count == 4 then
				local a, b, c, d = at, at + 1, at + 2, at + 3
				if Long(a, b) + Long(c, d) < Long(b, c) + Long(d, a) then a, b, c, d = b, c, d, a end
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
				if Long(b, c) >= Long(a, b) and Long(b, c) >= Long(c, a) then a, b, c = b, c, a
				elseif Long(c, a) >= Long(a, b) then a, b, c = c, a, b end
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
		local a, b, c = at, at + 1, at + 2
		local d = count == 4 and at + 3 or c
		local za, zb, zc, zd = HZ[a], HZ[b], HZ[c], HZ[d]
		local ax, ay, bx, by, cx, cy, dx, dy = SX[a], SY[a], SX[b], SY[b], SX[c], SY[c], SX[d], SY[d]
		local t, i = Put(ax, ay, bx, by, cx, cy, dx, dy, abs((cx - ax) * (dy - by) - (dx - bx) * (cy - ay)),
			max(abs(cx - ax), abs(cy - ay), abs(dx - bx), abs(dy - by), abs(bx - ax), abs(by - ay)), min(za, zb, zc, zd), kind == "Floor")
		if t then
			t:SetTexCoord(HP[a], HQ[a], HP[b], HQ[b], HP[d], HQ[d], HP[c], HQ[c])
			shown[i] = false
			local down = Tone(t, i, za, zb, zc, zd)
			t = Over(i, false, down, za, zb, zc, zd)
			if t then t:SetTexCoord(HG[a], HH[a], HG[b], HH[b], HG[d], HH[d], HG[c], HH[c]) end
		end
	end

	-- Cuts off what is over a side of the view, so that no slots go to parts nobody sees. S: SX or SY. edge: the side's place
	-- there. sign: 1 for the right and the top, -1 for the others. Returns the first corner and the count of what is left.
	local function Cut(at, count, S, edge, sign)
		local over = 0
		for k = at, at + count - 1 do
			if (S[k] - edge) * sign > 0 then over = over + 1 end
		end
		if over == 0 then return at, count end
		if over == count then return at, 0 end
		local top, kept = at + count, 0
		for k = 0, count - 1 do
			local a, b = at + k, at + (k + 1) % count
			-- Times the depth, a distance to the side's plane is even along an edge.
			local ea, eb = (edge - S[a]) * sign * HZ[a], (edge - S[b]) * sign * HZ[b]
			if ea >= 0 then
				Copy(a, top + kept)
				kept = kept + 1
			end
			if (ea >= 0) ~= (eb >= 0) then
				Between(a, b, ea / (ea - eb), top + kept)
				kept = kept + 1
			end
		end
		return top, kept
	end

	-- Where a point is on the picture of the strokes. n, w, u: the shape's normal. from: the whole tiles left out, because
	-- texture coordinates have to stay small.
	local function Stroke(p, n, w, from)
		if kind == "Floor" then return model.N[p] / TILE - from[1], model.W[p] / TILE - from[2] end
		return (model.W[p] * n - model.N[p] * w) / TILE - from[1], 1 - model.R[p]
	end
	-- What strokes shape s of node id has, and the normal's level part, which gives the direction along a wall.
	local origin = { 0, 0 }
	local function Kind(s, id)
		local what, a = model.what[s], model.A[s]
		kind = nil
		if not what or what == "Edge" then return 0, 0 end
		local n, w = model.nodes.n[id], model.nodes.w[id]
		kind = what
		if what == "Floor" then
			-- The strokes of a floor are laid on from above. On a steep one they would be long stripes.
			if abs(model.nodes.u[id]) < STEEP then
				kind = nil
				return 0, 0
			end
			origin[1], origin[2] = floor(model.N[a] / TILE), floor(model.W[a] / TILE)
		else
			local long = sqrt(n * n + w * w)
			n, w = n / long, w / long
			origin[1], origin[2] = floor((model.W[a] * n - model.N[a] * w) / TILE), 0
		end
		return n, w
	end

	-- Makes point p corner `at` of the shape being split.
	local function Hold(at, p, wn, ww)
		local n, w, u = model.N[p] - camera.n, model.W[p] - camera.w, model.U[p] - camera.u
		local x, y = n * camera.rn + w * camera.rw, n * camera.un + w * camera.uw + u * camera.uu
		local z = n * camera.an + w * camera.aw + u * camera.au
		HX[at], HY[at], HZ[at], HP[at], HQ[at] = x, y, z, model.P[p], model.Q[p]
		-- Behind the viewer it has no place on the screen, and isn't kept.
		if z >= NEAR then SX[at], SY[at] = x0 + x / z * lens, y0 + y / z * lens else SX[at], SY[at] = 0, 0 end
		if kind then HG[at], HH[at] = Stroke(p, wn, ww, origin) else HG[at], HH[at] = 0, 0 end
		return z
	end

	-- A shape that reaches behind the viewer or needs splitting.
	local function Close(s, wn, ww)
		local at, count, least = 0, 3, Hold(0, model.A[s], wn, ww)
		least = min(least, Hold(1, model.B[s], wn, ww), Hold(2, model.C[s], wn, ww))
		if model.D[s] then
			count = 4
			least = min(least, Hold(3, model.D[s], wn, ww))
		end
		if least < NEAR then
			local top, kept = count, 0
			for k = 0, count - 1 do
				local m = (k + 1) % count
				local z, after = HZ[k], HZ[m]
				if z >= NEAR then
					Copy(k, top + kept)
					kept = kept + 1
				end
				if (z >= NEAR) ~= (after >= NEAR) then
					Between(k, m, (NEAR - z) / (after - z), top + kept)
					kept = kept + 1
				end
			end
			at, count = top, kept
		end
		local east, north = camera.wide / 2 + OVER, camera.tall / 2 + OVER
		if count >= 3 then at, count = Cut(at, count, SX, east, 1) end
		if count >= 3 then at, count = Cut(at, count, SX, -east, -1) end
		if count >= 3 then at, count = Cut(at, count, SY, north, 1) end
		if count >= 3 then at, count = Cut(at, count, SY, -north, -1) end
		if count >= 3 then Part(at, count, 0) end
	end

	-- The haze and the strokes of a whole shape. a to d: its corners.
	local function Dress(t, i, s, wn, ww, a, b, c, d, za, zb, zc, zd)
		local down = Tone(t, i, za, zb, zc, zd)
		t = Over(i, s, down, za, zb, zc, zd)
		if not t then return end
		local ag, ah = Stroke(a, wn, ww, origin)
		local bg, bh = Stroke(b, wn, ww, origin)
		local cg, ch = Stroke(c, wn, ww, origin)
		local dg, dh = Stroke(d, wn, ww, origin)
		t:SetTexCoord(ag, ah, bg, bh, dg, dh, cg, ch)
	end

	function canvas:Draw(what, view)
		if model ~= what then
			file = FILE:format(what.key)
			for _, t in ipairs(slots) do t:SetTexture(file, "CLAMP", "CLAMP", "TRILINEAR") end
			wipe(shown)
			wipe(stroked)
			wipe(stamp)
		end
		model, camera, lens, x0, y0 = what, view, view.lens, view.x, view.y
		grain = what.grain * lens
		frame = frame + 1
		self.used, filled, full = 0, 0, false
		local N, W, U, A, B, C, D, along = what.N, what.W, what.U, what.A, what.B, what.C, what.D, what.along
		local nodes = what.nodes
		local pn, pw, pu, pd, from, to, front, back = nodes.n, nodes.w, nodes.u, nodes.d, nodes.from, nodes.to, nodes.front, nodes.back
		local cn, cw, cu, cr = nodes.cn, nodes.cw, nodes.cu, nodes.r
		local en, ew, eu = view.n, view.w, view.u
		local rn, rw, an, aw, au, un, uw, uu = view.rn, view.rw, view.an, view.aw, view.au, view.un, view.uw, view.uu
		-- The sides of the view: how far right and up it reaches a yard away, and what a sphere's radius adds there.
		local tx, ty = (view.wide / 2 + abs(x0)) / lens, (view.tall / 2 + abs(y0)) / lens
		local kx, ky = sqrt(1 + tx * tx), sqrt(1 + ty * ty)
		local over, bare, what_ = view.over, view.bare, what.what
		local P, Q = what.P, what.Q
		-- The sides of the view on the screen, and the depth from which on nothing has strokes.
		local west, east, south, north = -view.wide / 2, view.wide / 2, -view.tall / 2, view.tall / 2
		local plain = lens / FINE_NONE
		local haze = view.haze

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

		-- Draws shape s of node id. inside: all of it is known to be in view.
		local function Shape(s, id, inside)
			local a, b, c = A[s], B[s], C[s]
			local d = D[s] or c
			if stamp[a] ~= frame then Place(a) end
			if stamp[b] ~= frame then Place(b) end
			if stamp[c] ~= frame then Place(c) end
			if stamp[d] ~= frame then Place(d) end
			local za, zb, zc, zd = Z[a], Z[b], Z[c], Z[d]
			local least, most = za, za
			if zb < least then least = zb elseif zb > most then most = zb end
			if zc < least then least = zc elseif zc > most then most = zc end
			if zd < least then least = zd elseif zd > most then most = zd end
			if bare and least < bare and what_[s] == "Edge" then
				-- Close to the camera it would be a dark block across the view.
			elseif bare and least < GRAZE_FAR and what_[s] == "Wall" and abs(pn[id] * en + pw[id] * ew + pu[id] * eu - pd[id]) < GRAZE then
			elseif least < NEAR then
				if most >= NEAR then Close(s, Kind(s, id)) end
			else
				local ax, ay, bx, by, cx, cy, dx, dy = X[a], Y[a], X[b], Y[b], X[c], Y[c], X[d], Y[d]
				if inside or not (ax < west and bx < west and cx < west and dx < west or ax > east and bx > east and cx > east and dx > east
					or ay < south and by < south and cy < south and dy < south or ay > north and by > north and cy > north and dy > north) then
					local gx, gy, hx, hy = cx - ax, cy - ay, dx - bx, dy - by   -- the diagonals
					local cross = gx * hy - hx * gy   -- twice the area
					if cross < 0 then cross = -cross end
					if cross > speck and (cross > TRIFLE or what_[s] ~= "Edge") then
						if gx < 0 then gx = -gx end
						if gy < 0 then gy = -gy end
						if hx < 0 then hx = -hx end
						if hy < 0 then hy = -hy end
						local long = gx > gy and gx or gy
						if hx > long then long = hx end
						if hy > long then long = hy end
						if long * (most - least) > 2 * WARP * (most + least) then
							Close(s, Kind(s, id))
						else
							local sx, sy = bx - ax, by - ay
							if sx < 0 then sx = -sx end
							if sy < 0 then sy = -sy end
							if sx > long then long = sx end
							if sy > long then long = sy end
							Find(s)
							local t, i = Put(ax, ay, bx, by, cx, cy, dx, dy, cross, long, least, what_[s] == "Floor")
							if t then
								if shown[i] ~= s then
									shown[i] = s
									t:SetTexCoord(P[a], Q[a], P[b], Q[b], P[d], Q[d], P[c], Q[c])
								end
								if haze or tones[i] or faded[i] or least < plain and what_[s] then
									local wn, ww
									if least < plain then wn, ww = Kind(s, id) else kind = nil end
									Dress(t, i, s, wn, ww, a, b, c, d, za, zb, zc, zd)
								end
							end
						end
					end
				end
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
					Shape(s, id, inside)
				end
			end
			if near then Walk(near, inside) end
		end
		Walk(what.root, false)
		-- Out of slots: the nearest shapes come last and would be missing, so the smallest are left out instead.
		local last = max(drawn, self.used)
		for _ = 1, 16 do
			if not full then break end
			speck = speck * 2
			self.used, filled, full = 0, 0, false
			Walk(what.root, false)
		end
		if speck > SPECK and self.used < self.most / 2 then speck = max(SPECK, speck / 2) end
		for i = self.used + 1, last do
			if up[i] then Drop(i) end
		end
		drawn, self.used = self.used, filled
	end

	-- Textures can't be destroyed, so they are kept for the next Draw, without a picture.
	function canvas:Rest()
		if not model then return end
		model, camera = nil, nil
		for _, t in ipairs(slots) do
			t:Hide()
			t:SetTexture(nil)
		end
		for t in pairs(filed) do
			t:Hide()
			t:SetTexture(nil)
		end
		self.used, drawn = 0, 0
		shown, up, stamp, X, Y, Z, fine, faded, filed, stroked = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
		HX, HY, HZ, SX, SY, HP, HQ, HG, HH = {}, {}, {}, {}, {}, {}, {}, {}, {}
	end

	return canvas
end
