-- Spatial proximity lookup on the player's current UI map. Runs only while moving (and on zone/watch changes),
-- resting completely while standing still, with zero per-frame allocations.

local _, ns = ...
local T, D = ns.T, ns.Data

local Grid = {}
ns.Grid = Grid

local STEP_SECONDS = 0.45
local MIN_MOVE_SQ = 0.000004      -- ~2-4 yards on a zone map before re-evaluating
local pocket = {}                 -- ordered nearby creatures: { { creature = c, yards = d, x = px, y = py }, ... }
local pocketSig = ""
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

-- Nearest spawn or patrol point of `c` on `map` to `(x, y)` (0..1 shares), returning yards, px, py.
local function NearestPoint(c, map, x, y, wide, tall)
	local bestSq, bx, by = math.huge, nil, nil
	local function ScanFlat(pts)
		if not pts then return end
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
	end
	if c.points and (not c.map or c.map == map) then
		ScanFlat(c.points)
	end
	if c.places and c.places[map] then
		ScanFlat(c.places[map])
	end
	if c.paths and c.paths[map] then
		ScanFlat(c.paths[map])
	end
	if not bx then return nil end
	return math.sqrt(bestSq), bx, by
end
Grid.NearestPoint = NearestPoint

local scratch = {}
local function ByDistance(a, b)
	if a.quest ~= b.quest then return a.quest end
	return a.yards < b.yards
end

local function Evaluate(force)
	if T.asleep then
		if #pocket > 0 then
			wipe(pocket)
			pocketSig = ""
			Shy:Fire("SHY_SCANNER_POCKET", pocket)
		end
		return
	end
	local map, x, y = Shy.HereOn()
	if not (map and x and y) then
		if #pocket > 0 then
			wipe(pocket)
			pocketSig = ""
			if ns.ArmDirty then ns.ArmDirty() end
			Shy:Fire("SHY_SCANNER_POCKET", pocket)
		end
		return
	end
	if not force and map == lastMap and lastX and lastY then
		local dx, dy = x - lastX, y - lastY
		if dx * dx + dy * dy < MIN_MOVE_SQ then return end
	end
	lastMap, lastX, lastY = map, x, y

	local wide, tall = MapWorldSize(map)
	local reach = (T.db and T.db.range) or 110
	wipe(scratch)

	if T.db.quests then
		for _, w in ipairs(ns.watchedByMap[map] or {}) do
			if not T:Muted(w.id) then
				local d, px, py = NearestPoint(w, map, x, y, wide, tall)
				if d and d <= reach then
					scratch[#scratch + 1] = { creature = w, yards = d, x = px, y = py, map = map, quest = true }
				end
			end
		end
	end

	if T.db.rares then
		for _, c in ipairs(D.ByMap(map)) do
			if not ns.watchedById[c.id] and not T:Muted(c.id) and D.HostileToPlayer(c) then
				local d, px, py = NearestPoint(c, map, x, y, wide, tall)
				if d and d <= reach then
					scratch[#scratch + 1] = { creature = c, yards = d, x = px, y = py, map = map, quest = false }
				end
			end
		end
	end

	table.sort(scratch, ByDistance)
	local parts = {}
	wipe(pocket)
	for i = 1, #scratch do
		pocket[i] = scratch[i]
		parts[i] = tostring(scratch[i].creature.id)
	end
	local sig = table.concat(parts, ",")
	if sig ~= pocketSig then
		pocketSig = sig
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
local since = 0
local driver = Shy.Driver(frame, "scanner: proximity", function(_, dt)
	if T.asleep then return false end
	since = since + (dt or 0)
	if since >= STEP_SECONDS then
		since = 0
		Evaluate(false)
	end
	return Shy.Moving and Shy.Moving() or false
end, "afoot")

local function Wake()
	if T.asleep then return end
	since = STEP_SECONDS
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
	pocketSig = ""
	lastMap = nil
	Shy:Fire("SHY_SCANNER_POCKET", pocket)
end)
ns.OnWake(function()
	lastMap = nil
	Evaluate(true)
end)
