-- The terrain look: the world itself under a zone's or a continent's map, from overhead. Close in, our
-- own picture of each block (Media/Terrain/sharp_*, Data/Sharp.lua: 512 pixels a block, 2048 in the capitals);
-- further out, coarser pictures of our own stitched from the same (Media/Terrain, Data/Lod.lua: 128 pixels a
-- block, then 64, then 16), always laid under the close ones so nothing is ever missing; past the world's edge,
-- its sea's color. Only what the view can see is laid, from pools. The world is one piece: Steps.lua turns the
-- map as the view moves on.
--
-- Out past the continents, the world's map lays each one's ground where it lays the continent, side by
-- side on the one sea, with nothing standing on it (View.SetBare): the look never changes on the way out.
--
--   Terrain.Covers(map)              the terrain look draws this map
--   Terrain.Joined(map)              the world's map, its continents' ground side by side: { { world,
--                                    continent } ... }, or nil
--   Terrain.Draws(map)               either: the map's own art isn't drawn
--   Terrain.New(canvas, level) -> p  Terrain.Lay(p, map, left, right, top, bottom, w, h, scale, world, most)
--                                    (shares of the map; w, h its art's size; scale: port units an art pixel;
--                                    world: the one whose ground is laid, the map's own if nil)
--   Terrain.Painter(world) -> p      the view's painter of that world's ground (the map shown's if nil)
--   Terrain.Sea(map) -> { r, g, b }  the sea round its world
--   Terrain.ZoneAt(map, x, y)        the zone at x, y of `map` (past its edges too) -> info
--   Terrain.Nearby()                 the zones the view shows, nearest its middle first
--   Terrain.Refresh()                lays the view's ground again as it is

local ADDON, ns = ...
local T, View = ns.T, ns.View

local Terrain = {}
ns.Terrain = Terrain

local BLOCK = 1600 / 3      -- yards a side of one block (one minimap picture)
local MARGIN = 1            -- blocks (or tiles) laid past what shows
local MOST = 400            -- no more close pictures than this at once
local NEW = 24              -- ... nor more new ones than this a frame
local SEAM = 0.6            -- canvas units each picture overlaps the next, so no hairline shows between
-- Each picture carries every smaller size (BLP2, TRILINEAR), so none shimmers as the map moves; under CLOSE the
-- stitched tiles take over so a wide view never lays hundreds of separate block files.
local CLOSE = 160           -- port units a block from which each block's own picture (Data/Sharp.lua) is laid
local MID = 64              -- ... from which our level 0 (128 pixels a block) is
local FAR = 16              -- ... from which our level 1 (64 pixels a block) is, under that level 2 (16)
local FADE = 0.3            -- seconds a world's ground takes to come in or go, stepping onto or off the world's map
local REACH = 9             -- a world's share of the world's map runs this far past its art (shares)
local LOD = "Interface\\AddOns\\ShyMaps\\Media\\Terrain\\"
-- New pictures laid a frame (the view's lays, which pass `most`): the nearest first. Once SHARE milliseconds
-- are spent the rest wait for the next frame (FEW always go). Each loads a file.
local TURN = { SHARE = 2, FEW = 1, dist = nil, vec = nil, sharpPaths = {}, farPaths = {}, pathCount = 0 }
function TURN.Nearer(a, b) return TURN.dist[a] < TURN.dist[b] end
local function ForgetPaths()
	wipe(TURN.sharpPaths)
	wipe(TURN.farPaths)
	TURN.pathCount = 0
end
if Shy.Memory then Shy.Memory.Cache("terrain: tile paths", ForgetPaths, function() return TURN.pathCount end) end

local covers = {}           -- map -> true / false, for the look it was asked under
local joined = {}           -- map -> its continents side by side / false
local coversLook

local function Fresh()
	if coversLook ~= T.db.style then
		wipe(covers)
		wipe(joined)
		coversLook = T.db.style
	end
end

function Terrain.Covers(id)
	if not id or T.db.style ~= "terrain" then return false end
	Fresh()
	local known = covers[id]
	if known == nil then
		local info = Shy.MapInfo(id)
		local world = View.World(id)
		local kind = info and info.mapType
		known = (kind == Enum.UIMapType.Zone or kind == Enum.UIMapType.Continent) and world ~= nil and ns.sharp and ns.sharp[world] ~= nil
		covers[id] = known
	end
	return known
end

-- Each world's share of the world's map: its side of a line through the sea between it and each other
-- world, across the way the two lie apart. (The coarse pictures are the sea's color past the ground, and
-- would lie over the next continent's coast.)
local function Split(list, id)
	for _, entry in ipairs(list) do
		local x1, x2, y1, y2 = View.Region(id, entry.world)
		entry.box = { x1 or 0, x2 or 1, y1 or 0, y2 or 1 }
		entry.clip = { -REACH, 1 + REACH, -REACH, 1 + REACH }
	end
	for _, a in ipairs(list) do
		for _, b in ipairs(list) do
			if a ~= b then
				local A, B, clip = a.box, b.box, a.clip
				local right, left = B[1] - A[2], A[1] - B[2]      -- b to the right of a, to its left
				local below, above = B[3] - A[4], A[3] - B[4]
				if math.max(right, left) >= math.max(below, above) then
					if right >= left then clip[2] = math.min(clip[2], (A[2] + B[1]) / 2) else clip[1] = math.max(clip[1], (B[2] + A[1]) / 2) end
				else
					if below >= above then clip[4] = math.min(clip[4], (A[4] + B[3]) / 2) else clip[3] = math.max(clip[3], (B[4] + A[3]) / 2) end
				end
			end
		end
	end
end

function Terrain.Joined(id)
	if not id or T.db.style ~= "terrain" then return nil end
	Fresh()
	local known = joined[id]
	if known == nil then
		known = false
		local info = Shy.MapInfo(id)
		if info and info.mapType == Enum.UIMapType.World and C_Map.GetMapArtLayers(id) then
			local list, seen = {}, {}
			for _, child in ipairs(C_Map.GetMapChildrenInfo(id, Enum.UIMapType.Continent) or {}) do
				local world = child.mapType == Enum.UIMapType.Continent and Terrain.Covers(child.mapID) and View.World(child.mapID)
				if world and not seen[world] and View.Corners(id, world) then
					seen[world] = true
					list[#list + 1] = { world = world, continent = child.mapID }
				end
			end
			if #list > 0 then
				Split(list, id)
				known = list
			end
		end
		joined[id] = known
	end
	return known or nil
end

function Terrain.Draws(id)
	return Terrain.Covers(id) or Terrain.Joined(id) ~= nil
end

function Terrain.Sea(id)
	local world = View.World(id)
	local list = not world and Terrain.Joined(id)
	if list then world = list[1].world end
	local lod = world and ns.lod and ns.lod[world]
	return lod and lod.sea or nil
end

function Terrain.New(canvas, level)
	local frame = CreateFrame("Frame", nil, canvas)
	frame:SetAllPoints()
	frame:SetFrameLevel(level)
	return { frame = frame, canvas = canvas, laid = {}, far = {}, spare = {}, missing = {}, far2 = {},
		wantFar = {}, farMissing = {}, farDist = {}, wantClose = {}, laidFor = {} }
end

local function Free(p, t)
	t:Hide()
	p.spare[#p.spare + 1] = t
end

function Terrain.Clear(p)
	for key, t in pairs(p.laid) do
		p.laid[key] = nil
		Free(p, t)
	end
	for key, t in pairs(p.far) do
		p.far[key] = nil
		Free(p, t)
	end
	p.map, p.world = nil, nil
	if p.laidFor then p.laidFor.valid = nil end
	if ns.Rooms then ns.Rooms.Clear(p) end
end

local function SharpPath(world, block)
	local key = world * 4096 + block
	local path = TURN.sharpPaths[key]
	if not path then
		if TURN.pathCount >= 2048 then ForgetPaths() end
		path = LOD .. "sharp_" .. world .. "_" .. block % 64 .. "_" .. math.floor(block / 64)
		TURN.sharpPaths[key] = path
		TURN.pathCount = TURN.pathCount + 1
	end
	return path
end

local function FarPath(world, level, tx, ty)
	local key = (world * 4 + level) * 4096 + ty * 64 + tx
	local path = TURN.farPaths[key]
	if not path then
		if TURN.pathCount >= 2048 then ForgetPaths() end
		path = LOD .. world .. "_" .. level .. "_" .. tx .. "_" .. ty
		TURN.farPaths[key] = path
		TURN.pathCount = TURN.pathCount + 1
	end
	return path
end

local function SetPath(t, path)
	if t._path ~= path then
		t._path = path
		Shy.UI.Mipped(t, path)
	end
end

local function Picture(t, world, block)
	SetPath(t, SharpPath(world, block))
end

local function Take(p, sub)
	local t = table.remove(p.spare)
	if not t then
		t = p.frame:CreateTexture(nil, "BACKGROUND")
		t:SetVertexColor(1, 1, 1, 1)
	end
	if t._sub ~= sub then
		t._sub = sub
		t:SetDrawLayer("BACKGROUND", sub)
	end
	t:Show()
	return t
end

-- A picture `span` blocks across stood on the painter's canvas, its top left the block x, y of its own grid.
-- (kx, ky: art pixels a yard; n0, w0: the art's top left, yards.)
local function Stand(p, t, x, y, span, kx, ky, n0, w0)
	local px = (w0 - (32 - x * span) * BLOCK) * kx - SEAM / 2
	local py = -((n0 - (32 - y * span) * BLOCK) * ky - SEAM / 2)
	local sw, sh = span * BLOCK * kx + SEAM, span * BLOCK * ky + SEAM
	if not t._placed then
		t._placed = true
		t:ClearAllPoints()
	end
	if t._px ~= px or t._py ~= py then
		t._px, t._py = px, py
		t:SetPoint("TOPLEFT", p.canvas, "TOPLEFT", px, py)
	end
	if t._sw ~= sw or t._sh ~= sh then
		t._sw, t._sh = sw, sh
		t:SetSize(sw, sh)
	end
end

-- The pictures `span` blocks across under the yards westL..westR, northT..northB: x from, to; y from, to.
local function Range(span, westL, westR, northT, northB)
	local size = span * BLOCK
	return math.max(0, math.floor((32 * BLOCK - westL) / size) - MARGIN), math.min(64 / span - 1, math.floor((32 * BLOCK - westR) / size) + MARGIN),
		math.max(0, math.floor((32 * BLOCK - northT) / size) - MARGIN), math.min(64 / span - 1, math.floor((32 * BLOCK - northB) / size) + MARGIN)
end

-- Lays the pictures under the shares left..right, top..bottom of `id`'s art on the painter's canvas (the
-- canvas being that art's size, w by h), close ones only while a block takes CLOSE port units or more.
function Terrain.Lay(p, id, left, right, top, bottom, w, h, scale, world, most)
	local n0, w0, n1, w1
	if world then
		n0, w0, n1, w1 = View.Corners(id, world)
	else
		world, n0, w0, n1, w1 = View.World(id)
	end
	local blocks = world and n0 and ns.sharp and ns.sharp[world]
	if not blocks then
		Terrain.Clear(p)
		return false
	end
	local from = debugprofilestop()
	local kx, ky = w / (w0 - w1), h / (n0 - n1)    -- art pixels a yard
	-- A new map of the same world: the pictures laid stay, standing where they lie on it.
	if p.map ~= id then
		if p.world ~= world then
			Terrain.Clear(p)
		else
			for _, t in pairs(p.laid) do Stand(p, t, t.bx, t.by, 1, kx, ky, n0, w0) end
			for _, t in pairs(p.far) do Stand(p, t, t.tx, t.ty, t.span, kx, ky, n0, w0) end
		end
		p.map, p.world = id, world
	end
	local westL, westR = w0 - left * (w0 - w1), w0 - right * (w0 - w1)
	local northT, northB = n0 - top * (n0 - n1), n0 - bottom * (n0 - n1)
	local each = scale and BLOCK * kx * scale or CLOSE    -- port units a block
	-- (The capitals' rooms over the ground, Indoors.lua: they follow where you are as well as the view.)
	local roomsShort = false
	if ns.Rooms then
		roomsShort = ns.Rooms.Lay(p, id, world, kx, ky, n0, w0, westL, westR, northT, northB, each / BLOCK, most and from or nil, TURN.SHARE) == true
	end

	-- Ours, under the rest: level 0, 1 or 2 by the zoom, always.
	local lod = ns.lod and ns.lod[world]
	local level = lod and ((each >= MID and lod[0] and 0) or (each >= FAR and lod[1] and 1) or (lod[2] and 2 or 1))

	-- A pan or a zoom that brings no other picture into the room (the canvas moves, the pictures with it):
	-- nothing to lay. What is laid goes by the level, the ranges of blocks and whether close ones are in.
	local fx1, fx2, fy1, fy2 = 0, -1, 0, -1
	if level and lod[level] then fx1, fx2, fy1, fy2 = Range(lod[level][2], westL, westR, northT, northB) end
	local close = each >= CLOSE
	local cx1, cx2, cy1, cy2 = 0, -1, 0, -1
	if close then cx1, cx2, cy1, cy2 = Range(1, westL, westR, northT, northB) end
	local was = p.laidFor
	if was and was.valid and not p.short and not roomsShort and was.level == level and was.close == close and was.most == most
		and was[1] == fx1 and was[2] == fx2 and was[3] == fy1 and was[4] == fy2
		and was[5] == cx1 and was[6] == cx2 and was[7] == cy1 and was[8] == cy2 then
		return true
	end
	-- Ours too come in at most `most` a frame, those nearest the middle first: a zoom onto another level
	-- brings a whole sheet of them. Until the level is all in, the one it takes over from stays under it, so
	-- nothing goes missing meanwhile; then that one goes.
	-- (What this lay wants, marked with its round: the painter's own sets, kept from lay to lay.)
	local round = (p.round or 0) + 1
	p.round = round
	local wantFar, farShort = p.wantFar, false
	if level and lod[level] then
		local span, tiles = lod[level][2], lod[level][3]
		local missing, dist, n = p.farMissing, p.farDist, 0
		local mx = (32 * BLOCK - (westL + westR) / 2) / (span * BLOCK)
		local my = (32 * BLOCK - (northT + northB) / 2) / (span * BLOCK)
		for ty = fy1, fy2 do
			for tx = fx1, fx2 do
				local tile = ty * 64 + tx
				if tiles[tile] then
					local key = level * 4096 + tile
					wantFar[key] = round
					if not p.far[key] then
						n = n + 1
						missing[n] = key
						dist[key] = (tx + 0.5 - mx) ^ 2 + (ty + 0.5 - my) ^ 2
					end
				end
			end
		end
		for i = n + 1, #missing do missing[i] = nil end
		local budget = most or n
		if n > budget then farShort = true end
		if most and n > TURN.FEW then
			TURN.dist = dist
			table.sort(missing, TURN.Nearer)
		end
		for i = 1, math.min(n, budget) do
			if most and i > TURN.FEW and debugprofilestop() - from > TURN.SHARE then
				farShort = true
				break
			end
			local key = missing[i]
			local tile = key % 4096
			local tx, ty = tile % 64, math.floor(tile / 64)
			local t = Take(p, -3)
			SetPath(t, FarPath(world, level, tx, ty))
			t.tx, t.ty, t.span = tx, ty, span
			Stand(p, t, tx, ty, span, kx, ky, n0, w0)
			p.far[key] = t
		end
	end
	for key, t in pairs(p.far) do
		if wantFar[key] ~= round and not (farShort and math.floor(key / 4096) ~= level) then
			p.far[key] = nil
			Free(p, t)
		end
	end

	-- Each block's own picture, close in: at most `most` new ones (the view lays NEW a frame), those nearest
	-- the middle first (the coarse ones are under the rest meanwhile); p.short says some are still to come.
	local want = p.wantClose
	p.short = false
	if close then
		if (cx2 - cx1 + 1) * (cy2 - cy1 + 1) <= MOST then
			local missing = p.missing
			local n = 0
			local mx = (32 * BLOCK - (westL + westR) / 2) / BLOCK
			local my = (32 * BLOCK - (northT + northB) / 2) / BLOCK
			for by = cy1, cy2 do
				for bx = cx1, cx2 do
					local block = by * 64 + bx
					if blocks[block] then
						want[block] = round
						if not p.laid[block] then
							n = n + 1
							missing[n] = block
							p.far2[block] = (bx + 0.5 - mx) ^ 2 + (by + 0.5 - my) ^ 2
						end
					end
				end
			end
			for i = n + 1, #missing do missing[i] = nil end
			local timed = most ~= nil
			local cap = most or n
			if n > cap then p.short = true end
			if timed and n > TURN.FEW then
				TURN.dist = p.far2
				table.sort(missing, TURN.Nearer)
			end
			for i = 1, math.min(n, cap) do
				if timed and i > TURN.FEW and debugprofilestop() - from > TURN.SHARE then
					p.short = true
					break
				end
				local block = missing[i]
				local bx, by = block % 64, math.floor(block / 64)
				local t = Take(p, -2)
				Picture(t, world, block)
				t.bx, t.by = bx, by
				Stand(p, t, bx, by, 1, kx, ky, n0, w0)
				p.laid[block] = t
			end
		end
	end
	for block, t in pairs(p.laid) do
		if want[block] ~= round then
			p.laid[block] = nil
			Free(p, t)
		end
	end
	-- (Ours or rooms still to come: laid on, a frame at a time, as the close ones are.)
	if farShort or roomsShort then p.short = true end
	local laid = p.laidFor
	laid.valid, laid.level, laid.close, laid.most = true, level, close, most
	laid[1], laid[2], laid[3], laid[4], laid[5], laid[6], laid[7], laid[8] = fx1, fx2, fy1, fy2, cx1, cx2, cy1, cy2
	return true
end

-- The zone that holds a point of `id` (shares, past its edges too).
function Terrain.ZoneAt(id, x, y)
	local world, n0, w0, n1, w1 = View.World(id)
	if not world then return nil end
	local nx, wy = n0 + y * (n1 - n0), w0 + x * (w1 - w0)
	local v = TURN.vec
	if not v then
		v = CreateVector2D(nx, wy)
		TURN.vec = v
	elseif v.SetXY then
		v:SetXY(nx, wy)
	else
		v.x, v.y = nx, wy
	end
	local found = C_Map.GetMapPosFromWorldPos(world, v)
	local info = found and Shy.MapInfo(found)
	while info and info.mapType > Enum.UIMapType.Zone do
		info = info.parentMapID and info.parentMapID > 0 and Shy.MapInfo(info.parentMapID) or nil
	end
	if info and info.mapType == Enum.UIMapType.Zone then return info end
	return nil
end

-- Zones whose ground the view shows, the one under its middle first, then by how near their middle is.
function Terrain.Nearby()
	local id = View.Map()
	if not View.World(id) then return {} end
	local left, right, top, bottom = View.Shown()
	local cx, cy = View.Center()
	local seen, list = {}, {}
	for i = 0, 4 do
		for j = 0, 4 do
			local x, y = left + (right - left) * i / 4, top + (bottom - top) * j / 4
			local info = Terrain.ZoneAt(id, x, y)
			if info and not seen[info.mapID] then
				seen[info.mapID] = true
				local d = (x - cx) ^ 2 + (y - cy) ^ 2
				list[#list + 1] = { info = info, d = info.mapID == id and -1 or d }
			end
		end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	for i, item in ipairs(list) do list[i] = item.info end
	return list
end

-- The view's painters, one a world: the map shown's own, and on the world's map one for each continent's
-- world. Stepping onto the world's map the other worlds come in, and stepping off it they go, over FADE;
-- while more than one shows, each is held to its share of the world's map.

local painters = {}         -- world -> painter
local split                 -- the world's map whose shares hold them

local function Painter(world)
	local p = painters[world]
	if p then return p end
	local land, level = View.Land(), View.Level("PIN_FRAME_LEVEL_MAP_EXPLORATION") - 1
	local box = CreateFrame("Frame", nil, land)
	box:SetAllPoints()
	box:SetFrameLevel(level)
	box:SetAlpha(0)
	p = Terrain.New(land, level)
	p.frame:SetParent(box)
	p.frame:SetAllPoints(box)
	p.frame:SetFrameLevel(level)
	p.box, p.home, p.alpha, p.want = box, world, 0, 0
	painters[world] = p
	return p
end

-- The painter of `world`'s ground, the map shown's world if nil.
function Terrain.Painter(world)
	world = world or View.World(View.Map())
	return world and painters[world] or nil
end

local function Gone(p)
	Terrain.Clear(p)
	p.alpha, p.want, p.boxAlpha = 0, 0, 0
	p.box:SetAlpha(0)
	p.box:Hide()
end

-- Holds a painter to its share of the world's map, carried onto the map shown; or lets it run free.
-- (Asked at every pan step: what was set is kept on the painter, and only a change is set again.)
local function Hold(p, id, many)
	local box = p.box
	local a1, a2, a3, a4, b1, b2, b3, b4
	if many and p.clip and split then
		a1, a2, a3, a4 = View.Corners(split, p.home)
		if a1 then b1, b2, b3, b4 = View.Corners(id, p.home) end
	end
	if not b1 then
		if p.held ~= false then
			p.held = false
			box:SetClipsChildren(false)
			box:ClearAllPoints()
			box:SetAllPoints(View.Land())
		end
		return
	end
	local w, h = View.Size()
	local clip = p.clip
	local x1 = (a2 + clip[1] * (a4 - a2) - b2) / (b4 - b2) * w
	local x2 = (a2 + clip[2] * (a4 - a2) - b2) / (b4 - b2) * w
	local y1 = (a1 + clip[3] * (a3 - a1) - b1) / (b3 - b1) * h
	local y2 = (a1 + clip[4] * (a3 - a1) - b1) / (b3 - b1) * h
	local left, top, width, height = math.min(x1, x2), math.min(y1, y2), math.abs(x2 - x1), math.abs(y2 - y1)
	if p.held and p.left == left and p.top == top and p.width == width and p.height == height then return end
	p.held, p.left, p.top, p.width, p.height = true, left, top, width, height
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", View.Land(), "TOPLEFT", left, -top)
	box:SetSize(width, height)
	box:SetClipsChildren(true)
end

-- The one world a map that is no world's map stands in (Lay reads it at once: one list, filled again each time).
local ALONE = { {} }

local function Lay()
	local id = View.Map()
	local list = id and Terrain.Joined(id)
	if not list and id and Terrain.Covers(id) then
		ALONE[1].world = View.World(id)
		list = ALONE
	end
	if not list then
		for _, p in pairs(painters) do Gone(p) end
		-- (The drawn look on a zone: blank paper where no map's art lies, Art.lua.)
		View.Ground(ns.Art and ns.Art.Paper and ns.Art.Paper() or nil)
		return
	end
	View.Ground(Terrain.Sea(id))
	for _, p in pairs(painters) do p.want = 0 end
	for _, entry in ipairs(list) do
		local p = Painter(entry.world)
		p.want = 1
		if entry.clip then p.clip, split = entry.clip, id end
	end
	-- (Come to by a step, the ground eases in or out; shown at once, it is as it is now.)
	local stepped = View.rebased
	local many = 0
	for _, p in pairs(painters) do
		if not stepped then p.alpha = p.want end
		if p.want == 0 and p.alpha > 0 and not View.Corners(id, p.home) then p.alpha = 0 end
		if p.want > 0 or p.alpha > 0 then many = many + 1 end
	end
	local w, h = View.Size()
	local left, right, top, bottom = View.Shown()
	local scale = View.Scale()
	for _, p in pairs(painters) do
		if p.want > 0 or p.alpha > 0 then
			if p.boxAlpha ~= p.alpha then
				p.boxAlpha = p.alpha
				p.box:SetAlpha(p.alpha)
			end
			if not p.box:IsShown() then p.box:Show() end
			Hold(p, id, many > 1)
			Terrain.Lay(p, id, left, right, top, bottom, w, h, scale, p.home, NEW)
		elseif p.box:IsShown() then
			Gone(p)
		end
	end
end

-- Lays the view's ground again as it is (the rooms shown changed: you went in or out).
function Terrain.Refresh()
	if View.IsOpen() then Lay() end
end

local function Tick(dt)
	local gone, short, fading = false, false, false
	for _, p in pairs(painters) do
		if p.short then short = true end
		if p.alpha ~= p.want then
			fading = true
			local step = dt / FADE
			p.alpha = p.want > p.alpha and math.min(p.want, p.alpha + step) or math.max(p.want, p.alpha - step)
			p.boxAlpha = p.alpha
			p.box:SetAlpha(p.alpha)
			if p.alpha == 0 then
				Gone(p)
				gone = true
			end
		end
	end
	-- (One fewer shows: the rest may run free again. Pictures still to come: the next of them.)
	if (gone or short) and View.Map() then Lay() end
	return fading or short
end

ns.Layer({
	id = "terrain",
	Use = function(on)
		if on then return end
		for _, p in pairs(painters) do Gone(p) end
		View.Ground(nil)
	end,
	Map = Lay,
	Scale = Lay,
	Pan = Lay,
	Tick = Tick,
})

ns.OnApply(function()
	if View.IsOpen() then Lay() end
end)
