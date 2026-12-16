-- Spatial proximity lookup on the player's current UI map. A paced driver looks every STEP_SECONDS while you move
-- on foot, once as you stop, and never during a flight. A look makes no tables: pocket records are reused and the
-- pocket's ids are compared against the last ones kept in an array.

local _, ns = ...
local T, D = ns.T, ns.Data

local Grid = {}
ns.Grid = Grid

local STEP_SECONDS = 0.45
local MIN_MOVE_SQ = 0.000004      -- ~2-4 yards on a zone map before re-evaluating
local EMPTY = {}
local pocket = {}                 -- ordered nearby creatures: { { creature = c, yards = d, x = px, y = py }, ... }
local pool = {}                   -- pocket records, reused in place
local lastIds, lastCount = {}, 0  -- creature ids of the last pocket told, in order
local lastMap, lastX, lastY
local mapSizes = {}               -- uiMapID -> { w, h }

local function MapWorldSize(map)
	local size = mapSizes[map]
	if size then return size[1], size[2] end
	local w, h = C_Map and C_Map.GetMapWorldSize and C_Map.GetMapWorldSize(map)
	if w and h and w > 0 and h > 0 then
		mapSizes[map] = { w, h }
		return w, h
	end
	return 3500, 2333
end

-- The nearest of a flat x, y list to (x, y), against the best so far.
local function ScanFlat(pts, x, y, wide, tall, bestSq, bx, by)
	if not pts then return bestSq, bx, by end
	-- Watched entries from ShyQuest may pass 0..9999 integers or 0..1 shares.
	local scale = (pts[1] and pts[1] > 1.5) and 0.0001 or 1
	for i = 1, #pts - 1, 2 do
		local px, py = pts[i] * scale, pts[i + 1] * scale
		local dx, dy = (px - x) * wide, (py - y) * tall
		local dSq = dx * dx + dy * dy
		if dSq < bestSq then
			bestSq, bx, by = dSq, px, py
		end
	end
	return bestSq, bx, by
end

-- Nearest spawn or patrol point of `c` on `map` to `(x, y)` (0..1 shares), returning yards, px, py.
local function NearestPoint(c, map, x, y, wide, tall)
	local bestSq, bx, by = math.huge, nil, nil
	if c.points and (not c.map or c.map == map) then
		bestSq, bx, by = ScanFlat(c.points, x, y, wide, tall, bestSq, bx, by)
	end
	local places, paths = c.places, c.paths
	if places and places[map] then
		bestSq, bx, by = ScanFlat(places[map], x, y, wide, tall, bestSq, bx, by)
	end
	if paths and paths[map] then
		bestSq, bx, by = ScanFlat(paths[map], x, y, wide, tall, bestSq, bx, by)
	end
	if not bx then return nil end
	return math.sqrt(bestSq), bx, by
end
Grid.NearestPoint = NearestPoint

local function ByDistance(a, b)
	if a.quest ~= b.quest then return a.quest end
	return a.yards < b.yards
end

-- Adds one record to the pocket, reusing the pool's.
local function Put(c, d, px, py, map, quest)
	local n = #pocket + 1
	local r = pool[n]
	if not r then
		r = {}
		pool[n] = r
	end
	r.creature, r.yards, r.x, r.y, r.map, r.quest = c, d, px, py, map, quest
	pocket[n] = r
end

-- Whether the pocket's ids differ from the last told; keeps the new ones.
local function Changed()
	local n = #pocket
	local changed = n ~= lastCount
	for i = 1, n do
		local id = pocket[i].creature.id
		if lastIds[i] ~= id then
			changed = true
			lastIds[i] = id
		end
	end
	for i = n + 1, lastCount do lastIds[i] = nil end
	lastCount = n
	return changed
end

local function Empty(arm)
	if #pocket == 0 then return end
	wipe(pocket)
	Changed()
	if arm and ns.ArmDirty then ns.ArmDirty() end
	Shy:Fire("SHY_SCANNER_POCKET", pocket)
end

local function Evaluate(force)
	if T.asleep then
		Empty(false)
		return
	end
	local map, x, y = Shy.HereOn()
	if not (map and x and y) then
		Empty(true)
		return
	end
	if not force and map == lastMap and lastX and lastY then
		local dx, dy = x - lastX, y - lastY
		if dx * dx + dy * dy < MIN_MOVE_SQ then return end
	end
	lastMap, lastX, lastY = map, x, y

	local wide, tall = MapWorldSize(map)
	local reach = (T.db and T.db.range) or 110
	wipe(pocket)

	if T.db.quests then
		local watched = ns.watchedByMap[map] or EMPTY
		for i = 1, #watched do
			local w = watched[i]
			if not T:Muted(w.id) then
				local d, px, py = NearestPoint(w, map, x, y, wide, tall)
				if d and d <= reach then Put(w, d, px, py, map, true) end
			end
		end
	end

	if T.db.rares then
		local rares = D.ByMap(map)
		for i = 1, #rares do
			local c = rares[i]
			if not ns.watchedById[c.id] and not T:Muted(c.id) and D.HostileToPlayer(c) then
				local d, px, py = NearestPoint(c, map, x, y, wide, tall)
				if d and d <= reach then Put(c, d, px, py, map, false) end
			end
		end
	end

	if #pocket > 1 then table.sort(pocket, ByDistance) end
	if Changed() then
		if ns.ArmDirty then ns.ArmDirty() end
		if ns.PocketUpdated then ns.PocketUpdated() end
		Shy:Fire("SHY_SCANNER_POCKET", pocket)
	elseif ns.PocketDistanceUpdated then
		ns.PocketDistanceUpdated()
	end
end

function Grid.Pocket()
	return pocket
end

function Grid.Refresh()
	Evaluate(true)
end
ns.GridChanged = Grid.Refresh

local frame = CreateFrame("Frame")
local driver = Shy.Driver(frame, "scanner: proximity", function()
	if T.asleep or Shy.Carried() then return false end
	Evaluate(false)
	return false
end, "afoot", STEP_SECONDS)

local function Wake()
	if T.asleep or Shy.Carried() then return end
	driver:Wake()
end

Shy:On("SHY_LOGIN", function()
	for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS" }) do
		frame:RegisterEvent(ev)
	end
	frame:SetScript("OnEvent", function()
		lastMap = nil
		Evaluate(true)
	end)
	Shy.Entered(frame)
	Shy:On("SHY_MOVING", function(moving)
		if moving then Wake() else Evaluate(false) end
	end)
	Evaluate(true)
end)

ns.OnApply(function() Evaluate(true) end)
ns.OnSleep(function()
	wipe(pocket)
	Changed()
	lastMap = nil
	Shy:Fire("SHY_SCANNER_POCKET", pocket)
end)
ns.OnWake(function()
	lastMap = nil
	Evaluate(true)
end)
