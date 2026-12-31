-- Draws the routes of a dungeon's 3D view as ribbons of light that lie on the floor: a soft glow with a brighter middle and
-- arrows along it. A ribbon is wider where it is near, and has a least width on the screen, so it can be read from far above
-- too.
--
-- Places are yards north (n), west (w) and up (u) from the middle of the model. `eye` is a camera as in DungeonModel.lua.
--
--   Way.Line(way, mesh) -> line    the smooth line through a route { n, w, u, n, w, u, ... }: its corners are rounded and it
--                                  has a point every few yards. mesh: the floor (DungeonPath.lua) it lies on, or nil. The
--                                  line is kept on the table `way`
--        line.count, line.n, line.w, line.u    its points
--        line.along[i], line.long              yards from the start to point i, and to the end
--        line.room[i]                          how wide the floor is there, from wall to wall, in yards
--        line.air[i]                           true on a jump: from point i to the next one the line is an arc above the floor
--        line.before, line.after               true if the route goes on before its start or after its end
--   Way.Tour(ways, order, mesh, bosses, door) -> tour    one walk along the ways, from the entrance to each boss in turn. Ways
--                                  that were walked before are walked back on. order: boss indexes. bosses: { { index, n, w, u } }.
--                                  door: { n =, w =, u = } or nil
--        tour.steps, tour.long                 the parts of the walk in order, and its length as time: yards at drawing speed
--        tour.legs[boss]                       { first step, last step, start, end } of the walk to a boss from the one before
--        step.line                             the part as a line, in the direction it is walked. nil: a jump to another place
--        step.at, step.time                    when it starts and how long it takes, in the units of tour.long
--        step.boss                             the boss it is on the way to
--        step.way                              the way it is a part of. nil: a gap between two ways, which isn't drawn
--        step.fresh                            true the first time its ground is walked
--        step.ends                             true if it ends where its way does
--   Way.Pen(owner, anchor) -> pen  owner: the frame to draw on. anchor: the frame whose middle positions are measured from
--     pen:Begin(period)            starts a drawing. period: yards from one arrow to the next
--     pen:Draw(eye, line, opts) -> x, y    draws a line. Returns where it ends on the screen, or nil if that is behind you
--        opts.to         yards from the start at which it ends. nil: the whole line
--        opts.wide       half its width in yards, with the glow at its edges
--        opts.least      the least half width, in units on the screen
--        opts.fill       ... which is at most this share of the floor's width, so the walls stay in sight. nil: no limit
--        opts.thin       ... but never less than this many units
--        opts.color      a function that returns r, g, b, or a table { r, g, b }
--        opts.alpha      0 to 1
--        opts.soft       yards over which the line fades in at its start and out at its end. nil: it doesn't
--        opts.seen       function(n, w, u) -> 0 to 1: how visible a place is. nil: all of it is
--        opts.near, opts.reach    a place { n =, w = } and yards: nothing farther from it is visible. Only with `seen`. Saves the
--                        work for the rest of a long line. nil: no limit
--     pen:Finish()                 hides the textures left from the drawing before
--     pen.used                     how many pieces the last drawing took. Each has two textures
--   Way.Mat(owner, anchor, sublevel, file) -> mat    a picture that lies flat on the floor. owner, anchor: as for a pen
--     mat:Lay(eye, n, w, u, wide, long, yaw) -> shown    draws it at a place. wide, long: half its width and length in yards.
--                                  yaw: the direction its top points, best the camera's. Hides it if part of it is behind the
--                                  viewer
--     mat:Tint(color, alpha)       colors it as UI.Tint does a texture, so it follows the theme
--     mat:Hide(), mat:IsShown()    as for a texture
--     mat.rows, mat.columns        how many pieces it was last drawn in

local _, ns = ...

local Way = {}
ns.Journal.Way = Way

local GLOW = "Interface\\AddOns\\ShyMaps\\Media\\DungeonWayGlow"
local CORE = "Interface\\AddOns\\ShyMaps\\Media\\DungeonWay"   -- the bright middle with one arrow, which repeats along the line
local PALE = 0.74              -- how far the middle's color is from the glow's toward white
local WIDER = 3                -- units. A piece whose ends differ more in width is cut, because a texture between unequal ends has a crease along
                               -- its diagonal, and a row of creases shows as bands across the line
local BENT = 1.25              -- ... and so is one whose far end is this many times farther than its near end, or its arrows get too long
local CUTS = 40                -- the most parts a piece is cut in
local ROWS = 24                -- the most rows of a picture on the floor
local ROUND = 7                -- yards before and after a corner that become a curve
local CURVE = 5                -- pieces of a curve
local STEP = 3                 -- yards between two points of a line
local OFF = 3                  -- a floor farther than this above or below the route isn't the one it runs on, in yards
local PROBE = 25               -- how far to each side a wall is looked for, in yards
local CLEAR = 3.5              -- yards the line keeps from walls. Where a corridor has less room, it runs in the middle
local NEAR = 3                 -- a point without floor that is within this many yards of one moves there
local EVEN = 0.35              -- yards. From above, a point this close to the straight line between two others is left out
local LEAP = 4                 -- yards. A stretch without floor that is longer or higher than this is a jump
local HOP = { 0.2, 2.5 }       -- how high a jump goes: this share of its length, at most so many yards
local ROOM = 9                 -- the width of a floor that isn't known, in yards
local PIECE = 7                -- units. Points closer together on the screen are left out
local FADE = 0.2               -- ... unless the visibility changes by more than this between them
local SHADES = 32              -- steps of visibility with `seen`. A piece's colors are set only when it moves on by a step
local STILL = 0.05             -- units. A picture on the floor whose corners all moved less than this is left as it is
local JOIN = 14                -- yards. A way that starts this near to another one branches off there. Height counts twice
local TOUCH = 5                -- ... and one that ends this near to another one leads into it
local BACK = 0.4               -- the time a yard takes on ground that was walked before, as a share of a yard's time when it is drawn
local NEW = 1.5                -- a yard of another boss's way counts as this many while its ground is new
local CLIMB = 400              -- yards that going up a drop counts as, so any other way back is taken
local AWAY = 60                -- yards. If the entrance is farther than this from every way, the walk starts at the first boss's way
local abs, floor, max, min, sqrt = math.abs, math.floor, math.max, math.min, math.sqrt

function Way.Line(way, mesh)
	if way.line and way.line.mesh == mesh then return way.line end
	local line = { n = {}, w = {}, u = {}, along = {}, sn = {}, sw = {}, room = {}, count = 0, long = 0, mesh = mesh }
	local function Put(n, w, u, far)
		local i = line.count + 1
		line.count, line.long = i, line.long + far
		line.n[i], line.w[i], line.u[i], line.along[i] = n, w, u, line.long
	end
	-- The points come STEP yards apart, however far apart the way's points are.
	local n0, w0, u0, since   -- where the way is now, and the yards since the last point
	local function Add(n, w, u)
		if not n0 then
			n0, w0, u0, since = n, w, u, 0
			return Put(n, w, u, 0)
		end
		local far = sqrt((n - n0) ^ 2 + (w - w0) ^ 2)
		local at = STEP - since
		while at <= far do
			local s = at / far
			Put(n0 + (n - n0) * s, w0 + (w - w0) * s, u0 + (u - u0) * s, STEP)
			at = at + STEP
		end
		since = far - at + STEP
		n0, w0, u0 = n, w, u
	end
	local last = #way - 2
	for j = 1, last, 3 do
		local n, w, u = way[j], way[j + 1], way[j + 2]
		local before = j > 1 and sqrt((way[j - 3] - n) ^ 2 + (way[j - 2] - w) ^ 2) or 0
		local after = j < last and sqrt((way[j + 3] - n) ^ 2 + (way[j + 4] - w) ^ 2) or 0
		local round = min(ROUND, before / 2, after / 2)
		if round < 0.1 then
			Add(n, w, u)
		else
			-- A curve that touches both stretches.
			local a, b = round / before, round / after
			local an, aw, au = n + (way[j - 3] - n) * a, w + (way[j - 2] - w) * a, u + (way[j - 1] - u) * a
			local bn, bw, bu = n + (way[j + 3] - n) * b, w + (way[j + 4] - w) * b, u + (way[j + 5] - u) * b
			for k = 0, CURVE do
				local t = k / CURVE
				local p, q, r = (1 - t) ^ 2, 2 * t * (1 - t), t * t
				Add(an * p + n * q + bn * r, aw * p + w * q + bw * r, au * p + u * q + bu * r)
			end
		end
	end
	-- The end belongs to it too. A point just before it moves there.
	local function End()
		if not n0 or since <= 0.05 then return end
		local i = line.count
		if since < STEP / 3 and i > 1 then
			line.n[i], line.w[i], line.u[i] = n0, w0, u0
			line.long = line.along[i - 1] + sqrt((n0 - line.n[i - 1]) ^ 2 + (w0 - line.w[i - 1]) ^ 2)
			line.along[i] = line.long
		else
			Put(n0, w0, u0, since)
		end
	end
	End()
	local on = {}   -- per point: the triangle of the floor it is on, or false
	-- Finds the floor under every point. move: a point beside the floor moves onto it.
	local function Ground(move)
		if not mesh then return end
		-- From one point to the next over the triangles between them. After a jump the triangle is looked up again.
		local Path = ns.Journal.Path
		local t, n, w
		for i = 1, line.count do
			if Path.pause then Path.pause() end
			local pn, pw, u = line.n[i], line.w[i], line.u[i]
			if t then t, n, w = Path.Move(mesh, t, n, w, pn - n, pw - w) end
			if not t or abs(n - pn) + abs(w - pw) > 0.5 or abs(Path.Height(mesh, t, pn, pw) - u) > OFF then
				t, n, w = Path.At(mesh, pn, pw, u), pn, pw
			end
			local height = t and Path.Height(mesh, t, pn, pw)
			on[i] = height ~= nil and abs(height - u) <= OFF and t
			if on[i] then
				line.u[i] = height
			elseif move then
				local near, fn, fw, fu = Path.Near(mesh, pn, pw, u)
				if near and (fn - pn) ^ 2 + (fw - pw) ^ 2 <= NEAR ^ 2 and abs(fu - u) <= OFF then
					on[i], line.n[i], line.w[i], line.u[i] = near, fn, fw, fu
				end
			end
		end
	end
	local function Turn()
		for i = 1, line.count do
			local a, b = max(1, i - 1), min(line.count, i + 1)
			local n, w = line.n[b] - line.n[a], line.w[b] - line.w[a]
			local long = max(1e-6, sqrt(n * n + w * w))
			line.sn[i], line.sw[i] = -w / long, n / long   -- to the left
		end
	end
	-- The yards of floor from point i to the left (side 1) or right (-1), `far` at most.
	local function Free(i, side, far)
		local n, w, sn, sw = line.n[i], line.w[i], line.sn[i] * side, line.sw[i] * side
		local _, tn, tw = ns.Journal.Path.Move(mesh, on[i], n, w, sn * far, sw * far)
		-- At a wall, Move goes on along it. Only the part straight to the side counts.
		return max(0, (tn - n) * sn + (tw - w) * sw)
	end
	Ground(true)
	Turn()
	-- Away from the walls, always across the way as it was: turned with the moved points, a line near its ends would measure at a
	-- slant and stay too close. The ends stay where they are, and what lies near them moves less.
	if mesh and line.count > 2 then
		local moved = {}           -- per point: yards it has moved to the left so far
		for i = 1, line.count do moved[i] = 0 end
		for _ = 1, 3 do
			local aside = {}   -- ... and yards it still has to
			for i = 1, line.count do
				aside[i] = 0
				if ns.Journal.Path.pause then ns.Journal.Path.pause() end
				if on[i] then
					local left, right = Free(i, 1, 2 * CLEAR), Free(i, -1, 2 * CLEAR)
					local want = min(CLEAR, (left + right) / 2)
					local all = moved[i] + (left < want and left - want or right < want and want - right or 0)
					aside[i] = all * min(1, line.along[i] / CLEAR, (line.long - line.along[i]) / CLEAR) - moved[i]
				end
			end
			for i = 2, line.count - 1 do
				if on[i] then
					-- A point beside one that goes farther comes along some of the way, so the line gets no corners.
					local by, along = aside[i], (aside[i - 1] + 2 * aside[i] + aside[i + 1]) / 4
					if by * along >= 0 and abs(along) > abs(by) then by = along end
					if abs(by) > 0.02 then
						moved[i] = moved[i] + by
						on[i], line.n[i], line.w[i] = ns.Journal.Path.Move(mesh, on[i], line.n[i], line.w[i], line.sn[i] * by, line.sw[i] * by)
						line.u[i] = ns.Journal.Path.Height(mesh, on[i], line.n[i], line.w[i])
					end
				end
			end
		end
		-- The points have moved apart in some places and together in others, so the line gets new ones, evenly spaced again.
		local n, w, u, count = line.n, line.w, line.u, line.count
		line.n, line.w, line.u, line.along, line.count, line.long, n0 = {}, {}, {}, {}, 0, 0, nil
		for i = 1, count do Add(n[i], w[i], u[i]) end
		End()
		Ground(false)
		Turn()
	end
	-- Jumps. The points between the last one on the floor before it and the first one after it go on an arc: down like something
	-- that falls, up the same way reversed. They are STEP yards apart on the arc, which is much longer than it is on the map.
	line.air = {}
	if mesh then
		local n, w, u, along, count, held = line.n, line.w, line.u, line.along, line.count, on
		local more = 0             -- yards the line has got longer so far
		line.n, line.w, line.u, line.along, line.count, line.long, on = {}, {}, {}, {}, 0, 0, {}
		local function Copy(i)
			local far = along[i] + more - line.long
			Put(n[i], w[i], u[i], far)
			on[line.count] = held[i]
		end
		local i = 1
		while i <= count do
			Copy(i)
			local to = i + 1
			while to <= count and not held[to] do to = to + 1 end
			local across, up = 0, 0
			if held[i] and to <= count and to > i + 1 then across, up = along[to] - along[i], u[to] - u[i] end
			if across > 0 and max(across, abs(up)) > LEAP then
				local hop = min(HOP[2], across * HOP[1])
				local function Arc(s) return u[i] + 4 * hop * s * (1 - s) + up * (up < 0 and s * s or 1 - (1 - s) ^ 2) end
				-- The arc in short pieces, then a point every STEP yards along it.
				local fine, k = 40, i
				local an, aw, au, far = { [0] = n[i] }, { [0] = w[i] }, { [0] = u[i] }, { [0] = 0 }
				for part = 1, fine do
					local at = along[i] + across * part / fine
					while k < to - 1 and along[k + 1] < at do k = k + 1 end
					local s = min(1, (at - along[k]) / max(1e-6, along[k + 1] - along[k]))
					an[part], aw[part], au[part] = n[k] + (n[k + 1] - n[k]) * s, w[k] + (w[k + 1] - w[k]) * s, Arc(part / fine)
					far[part] = far[part - 1] + sqrt((an[part] - an[part - 1]) ^ 2 + (aw[part] - aw[part - 1]) ^ 2 + (au[part] - au[part - 1]) ^ 2)
				end
				local from, parts, piece = line.long + far[fine], max(2, math.ceil(far[fine] / STEP)), 1
				line.air[line.count] = true
				for part = 1, parts - 1 do
					local at = far[fine] * part / parts
					while far[piece] < at do piece = piece + 1 end
					local s = (at - far[piece - 1]) / max(1e-6, far[piece] - far[piece - 1])
					local function Mix(list) return list[piece - 1] + (list[piece] - list[piece - 1]) * s end
					Put(Mix(an), Mix(aw), Mix(au), far[fine] / parts)
					line.air[line.count], on[line.count] = true, false
				end
				more = from - along[to]
				i = to
			else
				i = i + 1
			end
		end
		Turn()
	end
	-- The floor's width: the least of the points around, so the line gets narrow before the corridor does, then evened out.
	local free, least = {}, {}
	for i = 1, line.count do
		if ns.Journal.Path.pause then ns.Journal.Path.pause() end
		free[i] = on[i] and Free(i, 1, PROBE) + Free(i, -1, PROBE) or ROOM
	end
	for i = 1, line.count do
		least[i] = free[i]
		for k = max(1, i - 2), min(line.count, i + 2) do least[i] = min(least[i], free[k]) end
	end
	for i = 1, line.count do
		local sum, count = 0, 0
		for k = max(1, i - 3), min(line.count, i + 3) do sum, count = sum + least[k], count + 1 end
		line.room[i] = sum / count
	end
	-- line.few: the points that are enough from above.
	local few = { 1 }
	local function Between(a, b)
		local dn, dw, du = line.n[b] - line.n[a], line.w[b] - line.w[a], line.u[b] - line.u[a]
		local long = max(1e-6, dn * dn + dw * dw + du * du)
		local most, at = EVEN, nil
		for i = a + 1, b - 1 do
			local n, w, u = line.n[i] - line.n[a], line.w[i] - line.w[a], line.u[i] - line.u[a]
			local s = max(0, min(1, (n * dn + w * dw + u * du) / long))
			local off = sqrt((n - dn * s) ^ 2 + (w - dw * s) ^ 2 + (u - du * s) ^ 2)
			if off > most then most, at = off, i end
		end
		if at then
			Between(a, at)
			Between(at, b)
		else
			few[#few + 1] = b
		end
	end
	if line.count > 1 then Between(1, line.count) end
	line.few = few
	way.line = line
	return line
end

-- The part of a line from point a to point b, as a line. b before a: backward.
local function Slice(line, a, b)
	local by = b < a and -1 or 1
	local part = { n = {}, w = {}, u = {}, along = {}, sn = {}, sw = {}, room = {}, air = {}, few = {}, count = abs(b - a) + 1,
		long = abs(line.along[b] - line.along[a]), mesh = line.mesh }
	for k = 1, part.count do
		local i = a + (k - 1) * by
		part.n[k], part.w[k], part.u[k], part.room[k] = line.n[i], line.w[i], line.u[i], line.room[i]
		part.sn[k], part.sw[k] = line.sn[i] * by, line.sw[i] * by
		part.along[k] = abs(line.along[i] - line.along[a])
		if k < part.count then part.air[k] = line.air[by > 0 and i or i - 1] end
	end
	part.few[1] = 1
	for k = by > 0 and 1 or #line.few, by > 0 and #line.few or 1, by do
		local at = (line.few[k] - a) * by + 1
		if at > 1 and at < part.count then part.few[#part.few + 1] = at end
	end
	part.few[#part.few + 1] = part.count
	part.before, part.after = a > 1 and a < line.count, b > 1 and b < line.count
	return part
end

-- A line for the light only, through { n, w, u, n, w, u, ... }.
local function Bare(points)
	local line = { n = {}, w = {}, u = {}, along = {}, count = 0, long = 0 }
	for j = 1, #points, 3 do
		local i = line.count + 1
		line.n[i], line.w[i], line.u[i] = points[j], points[j + 1], points[j + 2]
		if i > 1 then line.long = line.long + sqrt((line.n[i] - line.n[i - 1]) ^ 2 + (line.w[i] - line.w[i - 1]) ^ 2 + (line.u[i] - line.u[i - 1]) ^ 2) end
		line.count, line.along[i] = i, line.long
	end
	return line
end

function Way.Tour(ways, order, mesh, bosses, door)
	local Path = ns.Journal.Path
	local tour = { steps = {}, legs = {}, long = 0 }
	-- The ways as a graph. A node is a point of a way where another one joins it, or one of its ends. An edge is the stretch
	-- between two nodes of a way, or the gap where two ways join (no `way`). Both directions of a stretch share `part`.
	local nodes, edges, cuts, used = {}, {}, {}, {}
	local function Node(way, i)
		local at = cuts[way][i]
		if not at then
			at = #nodes + 1
			nodes[at] = { way = way, i = i, n = way.line.n[i], w = way.line.w[i], u = way.line.u[i] }
			edges[at], cuts[way][i] = {}, at
		end
		return at
	end
	local function Far(a, n, w, u) return sqrt((a.n - n) ^ 2 + (a.w - w) ^ 2 + 4 * (a.u - u) ^ 2) end
	local function Nearest(line, n, w, u)
		local best, least
		for i = 1, line.count do
			local far = (line.n[i] - n) ^ 2 + (line.w[i] - w) ^ 2 + 4 * (line.u[i] - u) ^ 2
			if not least or far < least then best, least = i, far end
		end
		return best, sqrt(least)
	end
	for _, way in ipairs(ways) do
		if Way.Line(way, mesh).count > 1 then
			used[#used + 1], cuts[way] = way, {}
			Node(way, 1)
			Node(way, way.line.count)
		end
	end
	if #used == 0 then return tour end
	for _, way in ipairs(used) do
		for _, i in ipairs({ 1, way.line.count }) do
			local a = Node(way, i)
			local at = nodes[a]
			for _, other in ipairs(used) do
				if Path.pause then Path.pause() end
				if other ~= way then
					local j, far = Nearest(other.line, at.n, at.w, at.u)
					if far <= (i == 1 and JOIN or TOUCH) then
						local b = Node(other, j)
						edges[a][#edges[a] + 1] = { to = b, far = far }
						edges[b][#edges[b] + 1] = { to = a, far = far }
						if i == 1 then at.joined = true end
					end
				end
			end
		end
	end
	local here, near = nil, AWAY
	for _, way in ipairs(door and used or {}) do
		local i, far = Nearest(way.line, door.n, door.w, door.u)
		if far < near then here, near = Node(way, i), far end
	end
	for _, way in ipairs(used) do
		local line, at = way.line, {}
		for i in pairs(cuts[way]) do at[#at + 1] = i end
		table.sort(at)
		for k = 2, #at do
			local i, j = at[k - 1], at[k]
			local down, up = 0, 0
			for p = i, j - 1 do
				if line.air[p] then
					local rise = line.u[p + 1] - line.u[p]
					down, up = down + max(0, -rise), up + max(0, rise)
				end
			end
			local a, b, far, part = cuts[way][i], cuts[way][j], line.along[j] - line.along[i], {}
			edges[a][#edges[a] + 1] = { to = b, far = far, way = way, part = part, climb = up - down > LEAP and CLIMB or 0 }
			edges[b][#edges[b] + 1] = { to = a, far = far, way = way, part = part, climb = down - up > LEAP and CLIMB or 0 }
		end
	end

	-- The least costs from a node to all others on the way to a boss, and the edge each is reached by. back: costs to the node.
	local function Reach(from, boss, back)
		local cost, by, came, closed = { [from] = 0 }, {}, {}, {}
		while true do
			if Path.pause then Path.pause() end
			local at
			for node, sum in pairs(cost) do
				if not closed[node] and (not at or sum < cost[at] or sum == cost[at] and node < at) then at = node end
			end
			if not at then return cost, by, came end
			closed[at] = true
			for _, edge in ipairs(edges[at]) do
				local sum = edge.far
				if edge.way then
					if not edge.part.walked and edge.way.to ~= boss then sum = sum * NEW end
					local climb = edge.climb
					if back then
						for _, other in ipairs(edges[edge.to]) do
							if other.part == edge.part then climb = other.climb end
						end
					end
					sum = sum + climb
				end
				sum = cost[at] + sum
				if not cost[edge.to] or sum < cost[edge.to] then cost[edge.to], by[edge.to], came[edge.to] = sum, edge, at end
			end
		end
	end
	local function Step(step)
		step.at = tour.long
		tour.long = tour.long + step.time
		tour.steps[#tour.steps + 1] = step
	end
	-- Walks from `here` to a node that Reach has found. Edges that follow each other on a way become one step.
	local function Walk(goal, by, came, boss)
		local list, at = {}, goal
		while at ~= here do
			table.insert(list, 1, { edge = by[at], a = came[at], b = at })
			at = came[at]
		end
		local open
		local function Close()
			if not open then return end
			local line = Slice(open.way.line, open.i, open.j)
			Step({ line = line, way = open.way, boss = boss, fresh = open.fresh, ends = open.j == open.way.line.count,
				time = line.long * (open.fresh and 1 or BACK) })
			open = nil
		end
		for _, one in ipairs(list) do
			local edge, a, b = one.edge, nodes[one.a], nodes[one.b]
			if edge.way then
				local fresh = not edge.part.walked
				if open and (open.way ~= edge.way or open.fresh ~= fresh) then Close() end
				open = open or { way = edge.way, i = a.i, fresh = fresh }
				open.j, edge.part.walked = b.i, true
			else
				Close()
				local line = Bare({ a.n, a.w, a.u, b.n, b.w, b.u })
				Step({ line = line, boss = boss, time = line.long * BACK })
			end
		end
		Close()
		here = goal
	end

	for _, boss in ipairs(order) do
		-- Where the way to it ends: the end nearest to it.
		local spot, goal, least
		for _, one in ipairs(bosses) do
			if one.index == boss then spot = one end
		end
		for _, way in ipairs(used) do
			if way.to == boss then
				local at = Node(way, way.line.count)
				local far = spot and Far(nodes[at], spot.n, spot.w, spot.u) or 0
				if not least or far < least or not spot then goal, least = at, far end
				here = here or Node(way, 1)
			end
		end
		if goal then
			local first, start = #tour.steps + 1, tour.long
			local cost, by, came = Reach(here, boss)
			if not cost[goal] then
				-- No way leads there from the ones walked so far: to the start of one that does, from the nearest place.
				local rest = Reach(goal, boss, true)
				local from, to, best
				for _, loose in ipairs({ true, false }) do
					for b = 1, #nodes do
						if not to or loose then
							local node = nodes[b]
							if rest[b] and node.i == 1 and (not loose or not node.joined) then
								for a = 1, #nodes do
									local far = cost[a] and cost[a] + 3 * Far(nodes[a], node.n, node.w, node.u) + rest[b]
									if far and (not best or far < best) then from, to, best = a, b, far end
								end
							end
						end
					end
					if to then break end
				end
				if to then
					Walk(from, by, came, boss)
					local a, b, line = nodes[from], nodes[to], nil
					if mesh then
						local t, n, w = Path.Near(mesh, a.n, a.w, a.u)
						local t2, n2, w2 = Path.Near(mesh, b.n, b.w, b.u)
						local way = t and t2 and Path.Find(mesh, t, n, w, t2, n2, w2)
						line = way and #way >= 6 and Bare(way) or nil
						if line and line.long > 3 * Far(a, b.n, b.w, b.u) + AWAY then line = nil end
					end
					Step({ line = line, boss = boss, time = line and line.long * BACK or 0 })
					here = to
					cost, by, came = Reach(here, boss)
				end
			end
			if cost[goal] then
				Walk(goal, by, came, boss)
				tour.legs[boss] = { first, #tour.steps, start, tour.long }
			end
		end
	end
	return tour
end

-- A texture is drawn as two triangles without perspective, so on a shape that is wider at one end its picture has a kink along
-- the diagonal. In rows across the view each piece is nearly as wide at its top as at its bottom. Two columns that meet in the
-- middle have their diagonals mirrored, so a line down the middle of the picture stays straight.
local Mat = {}
Mat.__index = Mat

function Way.Mat(owner, anchor, sublevel, file)
	return setmetatable({ owner = owner, anchor = anchor, sublevel = sublevel, file = file, pieces = {}, rows = 0, columns = 0, shown = 0 }, Mat)
end

-- Cuts the picture in so many rows and columns. Only when the number changes.
function Mat:Cut(rows, columns)
	if self.rows == rows and self.columns == columns then return end
	self.rows, self.columns = rows, columns
	for i = 1, rows * columns do
		local t = self.pieces[i]
		if not t then
			t = self.owner:CreateTexture(nil, "ARTWORK", nil, self.sublevel)
			t:SetSize(2, 2)
			t:SetPoint("CENTER", self.anchor, "CENTER")
			t:SetSnapToPixelGrid(false)
			t:SetTexelSnappingBias(0)
			t:SetTexture(self.file, "CLAMP", "CLAMP", "TRILINEAR")
			if self.color then Shy.UI.Tint(t, self.color, self.alpha) end
			t:Hide()
			self.pieces[i] = t
		end
		local row, column = floor((i - 1) / columns), (i - 1) % columns
		t:SetTexCoord(column / columns, (column + 1) / columns, row / rows, (row + 1) / rows)
	end
end

-- Shows the first `count` pieces.
function Mat:Show(count)
	for i = min(count, self.shown) + 1, max(count, self.shown) do self.pieces[i]:SetShown(i <= count) end
	self.shown = count
end

function Mat:Hide() self:Show(0) end
function Mat:IsShown() return self.shown > 0 end

function Mat:Tint(color, alpha)
	if self.color == color and self.alpha == alpha then return end
	self.color, self.alpha = color, alpha
	for i = 1, #self.pieces do Shy.UI.Tint(self.pieces[i], color, alpha) end
end

function Mat:Lay(eye, n, w, u, wide, long, yaw)
	local Spot = ns.Journal.Model.Spot
	local c, s = math.cos(yaw), math.sin(yaw)
	-- The left and right ends of the line across the picture that is `ahead` yards before its middle.
	local function Across(ahead)
		local an, aw = n + c * ahead, w + s * ahead
		local lx, ly = Spot(eye, an - s * wide, aw + c * wide, u)
		local rx, ry = Spot(eye, an + s * wide, aw - c * wide, u)
		return lx, ly, rx, ry
	end
	local lx, ly, rx, ry = Across(long)
	local kx, ky, mx, my = Across(-long)
	if not (lx and rx and kx and mx) then
		self:Hide()
		return false
	end
	-- The arrow you walk with hardly moves on the screen.
	local at = self.at
	if not at then
		at = {}
		self.at = at
	elseif self.shown > 0 and abs(at[1] - lx) < STILL and abs(at[2] - ly) < STILL and abs(at[3] - rx) < STILL and abs(at[4] - ry) < STILL
		and abs(at[5] - kx) < STILL and abs(at[6] - ky) < STILL and abs(at[7] - mx) < STILL and abs(at[8] - my) < STILL then
		return true
	end
	at[1], at[2], at[3], at[4], at[5], at[6], at[7], at[8] = lx, ly, rx, ry, kx, ky, mx, my
	local wider = abs(sqrt((rx - lx) ^ 2 + (ry - ly) ^ 2) - sqrt((mx - kx) ^ 2 + (my - ky) ^ 2))
	local columns = wider > 1 and 2 or 1
	local rows = max(1, min(ROWS, math.ceil(wider / columns / 2)))
	self:Cut(rows, columns)
	local i = 0
	for row = 1, rows do
		local x0, y0, x2, y2
		if row == rows then x0, y0, x2, y2 = kx, ky, mx, my else x0, y0, x2, y2 = Across(long - 2 * long * row / rows) end
		for column = 1, columns do
			local from, to = (column - 1) / columns, column / columns
			local t = self.pieces[i + column]
			t:SetVertexOffset(UPPER_LEFT_VERTEX, lx + (rx - lx) * from + 1, ly + (ry - ly) * from - 1)
			t:SetVertexOffset(LOWER_LEFT_VERTEX, x0 + (x2 - x0) * from + 1, y0 + (y2 - y0) * from + 1)
			t:SetVertexOffset(UPPER_RIGHT_VERTEX, lx + (rx - lx) * to - 1, ly + (ry - ly) * to - 1)
			t:SetVertexOffset(LOWER_RIGHT_VERTEX, x0 + (x2 - x0) * to - 1, y0 + (y2 - y0) * to + 1)
		end
		i = i + columns
		lx, ly, rx, ry = x0, y0, x2, y2
	end
	self:Show(i)
	return true
end

function Way.Pen(owner, anchor)
	local pen = { used = 0 }
	local pool, drawn, period = {}, 0, 5
	local Spot = ns.Journal.Model.Spot

	local function Texture(file, sublevel)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, sublevel)
		t:SetSize(2, 2)
		t:SetPoint("CENTER", anchor, "CENTER")
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
		t:SetTexture(file, "CLAMP", "REPEAT", "TRILINEAR")
		return t
	end
	local function Piece()
		local i = pen.used + 1
		pen.used = i
		local piece = pool[i]
		if not piece then
			-- Also what it was last set to: from, on (its place along the arrows), a1, a2 (the alphas of its ends), r, g, b.
			piece = { Texture(GLOW, -2), Texture(CORE, -1) }
			pool[i] = piece
		end
		if i > drawn then
			drawn = i
			piece[1]:Show()
			piece[2]:Show()
		end
		return piece
	end

	function pen:Begin(every)
		self.used, period = 0, every
	end

	function pen:Draw(eye, line, opts)
		local color, alpha, seen, lens = opts.color, opts.alpha, opts.seen, eye.lens
		local r, g, b
		if type(color) == "function" then r, g, b = color() else r, g, b = color[1], color[2], color[3] end
		local to = min(opts.to or line.long, line.long)
		if to <= 0 then return nil end
		local pr, pg, pb = r + (1 - r) * PALE, g + (1 - g) * PALE, b + (1 - b) * PALE
		local wide, high = eye.wide / 2, eye.tall / 2
		-- The last point drawn to: its place, its left, its depth, its alpha, the yards along the line, and where it is on the screen.
		local n0, w0, u0, sn0, sw0, z0, shown0, v0, x0, y0, room0
		local lx, ly, rx, ry   -- ... and its left and right edge there. lx nil: the line starts anew
		local x, y

		-- The two edges at a place, or nil if one is behind the viewer.
		local function Edges(n, w, u, sn, sw, depth, room)
			local least = opts.least
			if opts.fill then least = min(least, max(opts.thin or 0, room * opts.fill * lens / depth)) end
			local half = max(opts.wide, least * depth / lens)
			local ax, ay = Spot(eye, n + sn * half, w + sw * half, u)
			local bx, by = Spot(eye, n - sn * half, w - sw * half, u)
			if ax and bx then return ax, ay, bx, by end
		end
		-- A piece from the edges before to those given. from, on: yards along the line. a1, a2: the alphas of its ends.
		local function Put(ax, ay, bx, by, from, on, a1, a2)
			if (a1 > 0.01 or a2 > 0.01) and max(lx, rx, ax, bx) > -wide and min(lx, rx, ax, bx) < wide
				and max(ly, ry, ay, by) > -high and min(ly, ry, ay, by) < high then
				local piece = Piece()
				from, on = from / period, on / period
				local base = floor(from)
				from, on = from - base, on - base
				local moved = piece.from ~= from or piece.on ~= on
				piece.from, piece.on = from, on
				for k = 1, 2 do
					local t = piece[k]
					-- The texture is 2 by 2 units around the middle: each offset is from its corner there.
					t:SetVertexOffset(UPPER_LEFT_VERTEX, ax + 1, ay - 1)
					t:SetVertexOffset(LOWER_LEFT_VERTEX, lx + 1, ly + 1)
					t:SetVertexOffset(LOWER_RIGHT_VERTEX, rx - 1, ry + 1)
					t:SetVertexOffset(UPPER_RIGHT_VERTEX, bx - 1, by - 1)
					if moved then t:SetTexCoord(0, on, 0, from, 1, on, 1, from) end
				end
				if piece.a1 ~= a1 or piece.a2 ~= a2 or piece.r ~= r or piece.g ~= g or piece.b ~= b then
					piece.a1, piece.a2, piece.r, piece.g, piece.b = a1, a2, r, g, b
					Shy.Gradient(piece[1], "VERTICAL", r, g, b, a1, r, g, b, a2)
					Shy.Gradient(piece[2], "VERTICAL", pr, pg, pb, a1, pr, pg, pb, a2)
				end
			end
			lx, ly, rx, ry = ax, ay, bx, by
		end

		local few = opts.few and line.few or nil
		local count = few and #few or line.count
		local near, reach = opts.near, seen and not few and opts.near and opts.reach
		local k = 0
		while k < count do
			k = k + 1
			if reach then
				-- The points are STEP yards apart at most, so from one this far outside the next few are outside too.
				local skip = floor((sqrt((line.n[k] - near.n) ^ 2 + (line.w[k] - near.w) ^ 2) - reach) / STEP) - 1
				if skip > 0 then
					k, lx = min(count, k + skip), nil
				end
			end
			local i = few and few[k] or k
			local n, w, u, along = line.n[i], line.w[i], line.u[i], line.along[i]
			local last = k == count
			if along > to then
				-- The line ends between this point and the one before.
				local j = few and few[k - 1] or i - 1
				local s = (along - to) / (along - line.along[j])
				n, w, u = n + (line.n[j] - n) * s, w + (line.w[j] - w) * s, u + (line.u[j] - u) * s
				along, last = to, true
			end
			local sn, sw, room, depth = line.sn[i], line.sw[i], line.room[i], nil
			x, y, depth = Spot(eye, n, w, u)
			local ax, ay, bx, by
			if x then ax, ay, bx, by = Edges(n, w, u, sn, sw, depth, room) end
			if not ax then
				lx = nil
			else
				local shown = alpha * (seen and seen(n, w, u, line, i) or 1)
				if opts.soft then
					shown = shown * min(1, line.before and 1 or along / opts.soft, line.after and to >= line.long and 1 or (to - along) / opts.soft)
				end
				if seen then shown = floor(shown * SHADES + 0.5) / SHADES end
				local take = not lx or last or (x - x0) ^ 2 + (y - y0) ^ 2 >= PIECE ^ 2 or abs(shown - shown0) > FADE
				if take and lx then
					local wider = abs(sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) - sqrt((lx - rx) ^ 2 + (ly - ry) ^ 2))
					local cuts = min(CUTS, max(1, math.ceil(wider / WIDER), math.ceil(abs(math.log(depth / z0)) / math.log(BENT))))
					local v, a1 = v0, shown0
					for cut = 1, cuts - 1 do
						local s = cut / cuts
						local cn, cw, cu = n0 + (n - n0) * s, w0 + (w - w0) * s, u0 + (u - u0) * s
						local ex, ey, fx, fy
						local _, _, cz = Spot(eye, cn, cw, cu)
						if cz then ex, ey, fx, fy = Edges(cn, cw, cu, sn0 + (sn - sn0) * s, sw0 + (sw - sw0) * s, cz, room0 + (room - room0) * s) end
						if ex then
							local v2, a2 = v0 + (along - v0) * s, shown0 + (shown - shown0) * s
							Put(ex, ey, fx, fy, v, v2, a1, a2)
							v, a1 = v2, a2
						end
					end
					Put(ax, ay, bx, by, v, along, a1, shown)
				end
				if take then
					lx, ly, rx, ry = ax, ay, bx, by
					n0, w0, u0, sn0, sw0, z0, shown0, v0, x0, y0, room0 = n, w, u, sn, sw, depth, shown, along, x, y, room
				end
			end
			if last then break end
		end
		return x, y
	end

	function pen:Finish()
		for i = self.used + 1, drawn do
			pool[i][1]:Hide()
			pool[i][2]:Hide()
		end
		drawn = self.used
	end

	return pen
end
