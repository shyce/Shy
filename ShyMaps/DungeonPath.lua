-- The walkable floor of a dungeon's 3D model: where the ground is, movement that stops at walls, and the shortest way
-- between two places. DungeonView.lua uses it to walk through a dungeon.
--
-- The floor is a list of triangles that share corners. Triangles with a common edge are neighbours. Floors that don't
-- touch, such as the two ends of a jump or a lift, are joined by links, which are taken from the dungeon's route.
--
-- Places are yards north (n), west (w) and up (u) from the middle of the model, as in DungeonModel.lua.
--
--   Path.Read(data, ways) -> mesh          data: a model's entry in ShyMaps_Views. ways: { { n, w, u, n, w, u, ... } }.
--                                          nil if the model has no floor data
--   Path.pause                             a function that long loops here and in Way.Line call now and then, or nil. It may
--                                          yield, so the work can be spread over frames in a coroutine
--   Path.At(mesh, n, w, u) -> t, height    the triangle under or over a place, the one nearest in height. nil: none
--   Path.Above(mesh, n, w, u) -> height    the height of the lowest floor there that is above u. nil: none
--   Path.Near(mesh, n, w, u) -> t, n, w, u the nearest place on the floor
--   Path.Height(mesh, t, n, w) -> u        the height of a triangle's plane at a place
--   Path.Move(mesh, t, n, w, dn, dw) -> t, n, w   moves from a place by dn, dw. At an edge without a neighbour it slides
--   Path.Clear(mesh, t, n, w, room) -> t, n, w    the place moved away from walls nearer than `room` yards, as far as it can be
--   Path.Find(mesh, t, n, w, t2, n2, w2) -> way   { n, w, u, n, w, u, ... } from one place to the other. nil: no way there

local _, ns = ...

local Path = {}
ns.Journal.Path = Path

local BASE, FIRST = 90, 35   -- the digits of the data, as in DungeonModel.lua
local MARGIN = 1.0           -- yards a way keeps from the corners it goes round. Way.Line moves it farther from the walls
local TALL = 4               -- a yard of height counts as this many yards of distance when looking for the nearest floor
local TINY = 1e-4            -- yards
local byte, floor, abs, max, min, sqrt, huge = string.byte, math.floor, math.abs, math.max, math.min, math.sqrt, math.huge

local function Number(text, at)
	local a, b = byte(text, at), byte(text, at + 1)
	return (a - FIRST - (a > 92 and 1 or 0)) * BASE + b - FIRST - (b > 92 and 1 or 0)
end

function Path.Height(mesh, t, n, w)
	return mesh.hu[t] + mesh.hn[t] * n + mesh.hw[t] * w
end
local Height = Path.Height

-- Positive if (n, w) is left of the line from corner i to corner j.
local function Side(mesh, i, j, n, w)
	local N, W = mesh.N, mesh.W
	return (N[j] - N[i]) * (w - W[i]) - (W[j] - W[i]) * (n - N[i])
end

local function Inside(mesh, t, n, w)
	local a, b, c = mesh.A[t], mesh.B[t], mesh.C[t]
	return Side(mesh, a, b, n, w) >= -TINY and Side(mesh, b, c, n, w) >= -TINY and Side(mesh, c, a, n, w) >= -TINY
end

function Path.At(mesh, n, w, u)
	local best, off, height
	for t = 1, #mesh.A do
		if n >= mesh.n0[t] and n <= mesh.n1[t] and w >= mesh.w0[t] and w <= mesh.w1[t] and Inside(mesh, t, n, w) then
			local h = Height(mesh, t, n, w)
			local d = abs(h - u)
			if not off or d < off then best, off, height = t, d, h end
		end
	end
	return best, height
end

function Path.Above(mesh, n, w, u)
	local low
	for t = 1, #mesh.A do
		if n >= mesh.n0[t] and n <= mesh.n1[t] and w >= mesh.w0[t] and w <= mesh.w1[t] and Inside(mesh, t, n, w) then
			local h = Height(mesh, t, n, w)
			if h > u and (not low or h < low) then low = h end
		end
	end
	return low
end

-- The point of the line from corner i to corner j nearest to (n, w).
local function OnEdge(mesh, i, j, n, w)
	local N, W = mesh.N, mesh.W
	local en, ew = N[j] - N[i], W[j] - W[i]
	local long = en * en + ew * ew
	local s = long > 0 and max(0, min(1, ((n - N[i]) * en + (w - W[i]) * ew) / long)) or 0
	return N[i] + en * s, W[i] + ew * s
end

function Path.Near(mesh, n, w, u)
	local best, off, bn, bw, bu = nil, huge, nil, nil, nil
	local function Try(t, pn, pw)
		local h = Height(mesh, t, pn, pw)
		local far = (pn - n) ^ 2 + (pw - w) ^ 2 + ((h - u) * TALL) ^ 2
		if far < off then best, off, bn, bw, bu = t, far, pn, pw, h end
	end
	local n0, n1, w0, w1 = mesh.n0, mesh.n1, mesh.w0, mesh.w1
	for t = 1, #mesh.A do
		-- The distance to the box around a triangle is never more than to the triangle.
		local dn = n < n0[t] and n0[t] - n or n > n1[t] and n - n1[t] or 0
		local dw = w < w0[t] and w0[t] - w or w > w1[t] and w - w1[t] or 0
		if dn * dn + dw * dw >= off then
			-- Another one is nearer.
		elseif Inside(mesh, t, n, w) then
			Try(t, n, w)
		else
			local a, b, c = mesh.A[t], mesh.B[t], mesh.C[t]
			Try(t, OnEdge(mesh, a, b, n, w))
			Try(t, OnEdge(mesh, b, c, n, w))
			Try(t, OnEdge(mesh, c, a, n, w))
		end
	end
	return best, bn, bw, bu
end

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------
-- Which connected part of the floor each triangle is in: mesh.part[t].
local function Parts(mesh)
	local part, count = {}, 0
	local open = {}
	for first = 1, #mesh.A do
		if not part[first] then
			count = count + 1
			part[first] = count
			open[1] = first
			local last = 1
			while last > 0 do
				local t = open[last]
				last = last - 1
				for e = 1, 3 do
					local to = mesh.near[e][t]
					if to and not part[to] then
						part[to] = count
						last = last + 1
						open[last] = to
					end
				end
			end
		end
	end
	mesh.part, mesh.parts = part, count
end

-- Joins the parts of the floor that a stretch of the route goes between. mesh.links[t] = { { to, n, w, n2, w2 } }: from
-- (n, w) on triangle t to (n2, w2) on triangle `to`.
local function Links(mesh, ways)
	local root = {}
	for i = 1, mesh.parts do root[i] = i end
	local function Root(i)
		while root[i] ~= i do i = root[i] end
		return i
	end
	local function Join(t, n, w, t2, n2, w2)
		mesh.links[t] = mesh.links[t] or {}
		mesh.links[t2] = mesh.links[t2] or {}
		table.insert(mesh.links[t], { t2, n, w, n2, w2 })
		table.insert(mesh.links[t2], { t, n2, w2, n, w })
	end
	for _, way in ipairs(ways) do
		local t0, n0, w0
		for j = 1, #way - 2, 3 do
			if Path.pause then Path.pause() end
			local t, n, w = Path.Near(mesh, way[j], way[j + 1], way[j + 2])
			if t0 and Root(mesh.part[t0]) ~= Root(mesh.part[t]) then
				Join(t0, n0, w0, t, n, w)
				root[Root(mesh.part[t0])] = Root(mesh.part[t])
			end
			t0, n0, w0 = t, n, w
		end
	end
end

function Path.Read(data, ways)
	if not (data and data.floor) then return nil end
	local mesh = { N = {}, W = {}, U = {}, A = {}, B = {}, C = {}, near = { {}, {}, {} }, hn = {}, hw = {}, hu = {},
		n0 = {}, n1 = {}, w0 = {}, w1 = {}, links = {} }
	local corners, faces = data.floor:match("^([^ ]*) (.*)$")
	local lowN, lowW, lowU = ns.Journal.Model.Triple(data.low)
	local spanN, spanW, spanU = ns.Journal.Model.Triple(data.span)
	local top = BASE * BASE - 1
	local N, W, U = mesh.N, mesh.W, mesh.U
	for at = 1, #corners, 6 do
		local i = #N + 1
		N[i] = lowN + spanN * Number(corners, at) / top
		W[i] = lowW + spanW * Number(corners, at + 2) / top
		U[i] = lowU + spanU * Number(corners, at + 4) / top
	end
	local edge = {}   -- the edge from corner i to corner j -> { triangle, which of its edges }
	local many = #N + 1
	for at = 1, #faces, 6 do
		if Path.pause and at % 96 == 1 then Path.pause() end
		local a, b, c = Number(faces, at) + 1, Number(faces, at + 2) + 1, Number(faces, at + 4) + 1
		local en, ew, eu = N[b] - N[a], W[b] - W[a], U[b] - U[a]
		local fn, fw, fu = N[c] - N[a], W[c] - W[a], U[c] - U[a]
		local pn, pw, pu = ew * fu - eu * fw, eu * fn - en * fu, en * fw - ew * fn
		if pu > TINY then   -- seen from above. The rest is as thin as a line
			local t = #mesh.A + 1
			mesh.A[t], mesh.B[t], mesh.C[t] = a, b, c
			mesh.hn[t], mesh.hw[t] = -pn / pu, -pw / pu
			mesh.hu[t] = U[a] + (pn * N[a] + pw * W[a]) / pu
			mesh.n0[t], mesh.n1[t] = min(N[a], N[b], N[c]) - TINY, max(N[a], N[b], N[c]) + TINY
			mesh.w0[t], mesh.w1[t] = min(W[a], W[b], W[c]) - TINY, max(W[a], W[b], W[c]) + TINY
			for e = 1, 3 do mesh.near[e][t] = false end
			for e = 1, 3 do
				local i, j = a, b
				if e == 2 then i, j = b, c elseif e == 3 then i, j = c, a end
				local other = edge[j * many + i]
				if other then
					mesh.near[e][t] = other[1]
					mesh.near[other[2]][other[1]] = t
				else
					edge[i * many + j] = { t, e }
				end
			end
		end
	end
	if #mesh.A == 0 then return nil end
	Parts(mesh)
	Links(mesh, ways or {})
	return mesh
end

---------------------------------------------------------------------------
-- Moving
---------------------------------------------------------------------------
function Path.Move(mesh, t, n, w, dn, dw)
	local came
	for _ = 1, 64 do
		if abs(dn) < TINY and abs(dw) < TINY then break end
		-- The first edge the step leaves the triangle by, and how far along the step that is.
		local out, share, oi, oj = nil, 1, nil, nil
		for e = 1, 3 do
			local i, j = mesh.A[t], mesh.B[t]
			if e == 2 then i, j = mesh.B[t], mesh.C[t] elseif e == 3 then i, j = mesh.C[t], mesh.A[t] end
			local from, to = Side(mesh, i, j, n, w), Side(mesh, i, j, n + dn, w + dw)
			if to < 0 and to < from then
				local s = from <= 0 and 0 or from / (from - to)
				if s < share or not out then out, share, oi, oj = e, min(share, s), i, j end
			end
		end
		if not out then return t, n + dn, w + dw end
		n, w = n + dn * share, w + dw * share
		dn, dw = dn * (1 - share), dw * (1 - share)
		local to = mesh.near[out][t]
		if to and to ~= came then
			came, t = t, to
		elseif to then
			-- Back and forth over one corner: a small push toward the middle of the triangle gets it off.
			local mn, mw = (mesh.N[mesh.A[t]] + mesh.N[mesh.B[t]] + mesh.N[mesh.C[t]]) / 3, (mesh.W[mesh.A[t]] + mesh.W[mesh.B[t]] + mesh.W[mesh.C[t]]) / 3
			n, w, came = n + (mn - n) * 0.01, w + (mw - w) * 0.01, nil
		else
			-- A wall: only the part of the step along it is left.
			local en, ew = mesh.N[oj] - mesh.N[oi], mesh.W[oj] - mesh.W[oi]
			local along = (dn * en + dw * ew) / max(TINY, en * en + ew * ew)
			dn, dw, came = en * along, ew * along, nil
		end
	end
	return t, n, w
end

function Path.Clear(mesh, t, n, w, room)
	for _ = 1, 4 do
		local pn, pw = 0, 0
		for k = 0, 7 do
			local dn, dw = math.cos(k * math.pi / 4), math.sin(k * math.pi / 4)
			local _, tn, tw = Path.Move(mesh, t, n, w, dn * room, dw * room)
			-- At a wall, Move goes on along it. Only the part straight ahead counts.
			local free = max(0, (tn - n) * dn + (tw - w) * dw)
			pn, pw = pn - dn * (room - free), pw - dw * (room - free)
		end
		if pn * pn + pw * pw < 0.01 then break end
		t, n, w = Path.Move(mesh, t, n, w, pn / 3, pw / 3)
	end
	return t, n, w
end

---------------------------------------------------------------------------
-- The shortest way
---------------------------------------------------------------------------
-- Where a way goes over from triangle t to its neighbour at edge e: the middle of the edge.
local function Gate(mesh, t, e)
	local i, j = mesh.A[t], mesh.B[t]
	if e == 2 then i, j = mesh.B[t], mesh.C[t] elseif e == 3 then i, j = mesh.C[t], mesh.A[t] end
	return i, j, (mesh.N[i] + mesh.N[j]) / 2, (mesh.W[i] + mesh.W[j]) / 2
end

-- Adds the straight stretches from (n, w) to (n2, w2) through a row of gates: { left n, left w, right n, right w, ... } as
-- seen on the way. Pulls the line tight around the corners.
local function Pull(gates, n, w, n2, w2, Add)
	local count = #gates / 4
	gates[#gates + 1], gates[#gates + 2], gates[#gates + 3], gates[#gates + 4] = n2, w2, n2, w2
	local function Turn(an, aw, bn, bw, cn, cw) return (bn - an) * (cw - aw) - (bw - aw) * (cn - an) end
	local ln, lw, rn, rw, li, ri = n, w, n, w, 0, 0
	local i, steps = 1, 0
	while i <= count + 1 and steps < 4000 do
		steps = steps + 1
		local at = i * 4 - 3
		local gln, glw, grn, grw = gates[at], gates[at + 1], gates[at + 2], gates[at + 3]
		local again
		-- The right side: moves in if that narrows the funnel. Past the left side, the left corner is a turn of the way.
		if Turn(n, w, rn, rw, grn, grw) >= 0 then
			if (n == rn and w == rw) or Turn(n, w, ln, lw, grn, grw) < 0 then
				rn, rw, ri = grn, grw, i
			else
				again = true
				n, w, i = ln, lw, li
			end
		end
		if not again and Turn(n, w, ln, lw, gln, glw) <= 0 then
			if (n == ln and w == lw) or Turn(n, w, rn, rw, gln, glw) > 0 then
				ln, lw, li = gln, glw, i
			else
				again = true
				n, w, i = rn, rw, ri
			end
		end
		if again then
			Add(n, w)
			ln, lw, rn, rw, li, ri = n, w, n, w, i, i
		end
		i = i + 1
	end
	Add(n2, w2)
end

function Path.Find(mesh, from, n, w, goal, n2, w2)
	-- A search over the triangles, nearest to the goal first. cost: yards from the start. pn, pw: where the triangle is entered.
	local cost, pn, pw, came, by, closed = { [from] = 0 }, { [from] = n }, { [from] = w }, {}, {}, {}
	local heap, rank, size = { from }, { [from] = 0 }, 1
	local function Push(t, value)
		size = size + 1
		local i = size
		while i > 1 do
			local up = floor(i / 2)
			if heap[up] and rank[heap[up]] <= value then break end
			heap[i] = heap[up]
			i = up
		end
		heap[i], rank[t] = t, value
	end
	local function Pop()
		local first, last = heap[1], heap[size]
		heap[size] = nil
		size = size - 1
		local i = 1
		while size > 0 do
			local down = i * 2
			if down > size then break end
			if down < size and rank[heap[down + 1]] < rank[heap[down]] then down = down + 1 end
			if rank[heap[down]] >= rank[last] then break end
			heap[i] = heap[down]
			i = down
		end
		if size > 0 then heap[i] = last end
		return first
	end
	local function Reach(t, to, gn, gw, extra, how)
		if closed[to] then return end
		local far = cost[t] + sqrt((gn - pn[t]) ^ 2 + (gw - pw[t]) ^ 2) + extra
		if not cost[to] or far < cost[to] - TINY then
			cost[to], pn[to], pw[to], came[to], by[to] = far, gn, gw, t, how
			-- The heap can hold a triangle twice. The second time it is closed.
			Push(to, far + sqrt((n2 - gn) ^ 2 + (w2 - gw) ^ 2))
		end
	end
	while size > 0 do
		local t = Pop()
		if t == goal then break end
		if not closed[t] then
			closed[t] = true
			for e = 1, 3 do
				local to = mesh.near[e][t]
				if to then
					local _, _, gn, gw = Gate(mesh, t, e)
					Reach(t, to, gn, gw, 0, e)
				end
			end
			for _, link in ipairs(mesh.links[t] or {}) do
				local jump = sqrt((link[4] - link[2]) ^ 2 + (link[5] - link[3]) ^ 2)
				-- pn, pw have to be the far end, and the walk to the near end is part of the cost.
				Reach(t, link[1], link[4], link[5], jump, link)
			end
		end
	end
	if from ~= goal and not came[goal] then return nil end
	local row, t = {}, goal
	while t do
		table.insert(row, 1, t)
		t = t ~= from and came[t] or nil
	end
	-- Straight stretches, one for each part between links.
	local way, gates, an, aw = {}, {}, n, w
	local at = 1   -- the triangle in `row` whose height is used next
	local function Add(gn, gw)
		-- The way crosses the row's triangles in order, so the height of a point is that of the next one it is in.
		for k = at, #row do
			if Inside(mesh, row[k], gn, gw) then
				at = k
				break
			end
		end
		local size3 = #way
		if size3 >= 3 and abs(way[size3 - 2] - gn) < 0.01 and abs(way[size3 - 1] - gw) < 0.01 then return end
		way[size3 + 1], way[size3 + 2], way[size3 + 3] = gn, gw, Height(mesh, row[at], gn, gw)
	end
	Add(n, w)
	for k = 2, #row do
		local how = by[row[k]]
		if type(how) == "table" then
			Pull(gates, an, aw, how[2], how[3], Add)
			gates, an, aw = {}, how[4], how[5]
			at = k
			Add(an, aw)
		else
			local i, j = Gate(mesh, row[k - 1], how)
			local in_, iw, jn, jw = mesh.N[i], mesh.W[i], mesh.N[j], mesh.W[j]
			local long = sqrt((jn - in_) ^ 2 + (jw - iw) ^ 2)
			local s = long > 0 and min(MARGIN / long, 0.4) or 0
			-- A triangle's corners run to the left, so its edge starts on the right of who leaves through it.
			gates[#gates + 1], gates[#gates + 2] = jn + (in_ - jn) * s, jw + (iw - jw) * s
			gates[#gates + 1], gates[#gates + 2] = in_ + (jn - in_) * s, iw + (jw - iw) * s
		end
	end
	Pull(gates, an, aw, n2, w2, Add)
	return way
end
