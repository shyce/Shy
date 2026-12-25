-- Works with ShyScanner to find quest creatures that are hard to find, and to put raid markers on quest mobs.
--
-- "Elusive" creatures are rares, roamers and ones that spawn over a wide area. ShyScanner watches for them.
-- "Scattered" ones are the elusive creatures with no one place to look. If one drops an item that starts a quest,
-- that quest stays off your route and shows under "WATCHING FOR" on the card. It goes back on the route when
-- ShyScanner spots the creature, or before you leave its zone for good. Without ShyScanner nothing is held back.

local _, ns = ...
local T = ns.T
local D, L, W, R, G, I = ns.Data, ns.Log, ns.World, ns.Route, ns.Guide, ns.Index

local S = {}
ns.Scanner = S

-- Spawn points are in 0 to 9999 across a zone map, stored as x, y, x, y.
local MIN_CLUSTERS = 4         -- fewer spawn points than this never count as a wide area
local MIN_SPAN = 2500          -- a wide area is at least a quarter of the map from corner to corner
local SPOT_GAP = 1500          -- points this far from the rest are a separate spot
local SIGHTING_FRESH = 90      -- seconds a spotted creature stays on the route
local QUEST_MARKERS = { 8, 7, 6, 4, 3, 2, 1 }   -- no moon (5), which marks the creatures we watch for

local elusiveNpcCache = {}     -- npcID -> bool
local scatteredNpcCache = {}   -- npcID -> bool
local elusiveStarterCache = {} -- questID -> { npc, item, quest } or false
local recentSighted = {}       -- npcID -> when it was last spotted

local function ScannerAddon()
	local sc = Shy.addons and Shy.addons.Scanner
	if sc and not sc.asleep and sc.Watch and sc.MarkTargets then return sc end
	return nil
end

local function ElusiveWatchingOn()
	local sc = ScannerAddon()
	if not sc then return false end
	return not (sc.db and sc.db.quests == false)
end
ns.elusiveActive = false

-- True for rares (rank 2 and 4), creatures that walk a path, and ones that spawn over a wide area.
function S.ElusiveNpc(id)
	if not id then return false end
	local cached = elusiveNpcCache[id]
	if cached ~= nil then return cached end
	local npc = D.Npc(id)
	if not npc then
		elusiveNpcCache[id] = false
		return false
	end
	if npc.rank == 2 or npc.rank == 4 then
		elusiveNpcCache[id] = true
		return true
	end
	local path = D.Path and D.Path(npc)
	if path and path[1] then
		elusiveNpcCache[id] = true
		return true
	end
	local isElusive = false
	for _, place in ipairs(npc.places or {}) do
		local pts = not place.dungeon and place.points
		if pts and #pts >= MIN_CLUSTERS * 2 then
			local minX, maxX, minY, maxY
			for i = 1, #pts - 1, 2 do
				local x, y = pts[i], pts[i + 1]
				minX, maxX = minX and math.min(minX, x) or x, maxX and math.max(maxX, x) or x
				minY, maxY = minY and math.min(minY, y) or y, maxY and math.max(maxY, y) or y
			end
			local dx, dy = (maxX or 0) - (minX or 0), (maxY or 0) - (minY or 0)
			if math.sqrt(dx * dx + dy * dy) >= MIN_SPAN then
				isElusive = true
				break
			end
		end
	end
	elusiveNpcCache[id] = isElusive
	return isElusive
end

-- Returns { npc, item, quest } if the quest only starts from an item, and only one creature drops it, an elusive one.
function S.ElusiveStarterQuest(questId)
	if not questId then return nil end
	local cached = elusiveStarterCache[questId]
	if cached ~= nil then return cached or nil end
	local quest = D.Quest(questId)
	if not (quest and quest.starts and #quest.starts == 1 and quest.starts[1].kind == "i") then
		elusiveStarterCache[questId] = false
		return nil
	end
	local itemId = quest.starts[1].id
	local droppers = D.Droppers and D.Droppers(itemId)
	if not droppers or #droppers ~= 1 then
		elusiveStarterCache[questId] = false
		return nil
	end
	local npcId = droppers[1].npc
	if not (npcId and S.ElusiveNpc(npcId)) then
		elusiveStarterCache[questId] = false
		return nil
	end
	local res = { npc = npcId, item = itemId, quest = questId }
	elusiveStarterCache[questId] = res
	return res
end
ns.ElusiveStarterQuest = S.ElusiveStarterQuest

-- Whether spawn points form separate spots. Starts at the first point and keeps adding the nearest one left. If the
-- nearest is ever SPOT_GAP away, it belongs to another spot.
local function FarApart(points)
	local count = math.floor(#points / 2)
	local added, near = {}, {}
	for i = 2, count do near[i] = math.huge end
	local at = 1
	for _ = 2, count do
		added[at] = true
		local nearest
		for i = 2, count do
			if not added[i] then
				local dx, dy = points[2 * i - 1] - points[2 * at - 1], points[2 * i] - points[2 * at]
				near[i] = math.min(near[i], dx * dx + dy * dy)
				if not nearest or near[i] < near[nearest] then nearest = i end
			end
		end
		if near[nearest] >= SPOT_GAP * SPOT_GAP then return true end
		at = nearest
	end
	return false
end

-- True if there's no one place to look: a rare, which may not be up, or several spots far apart. Creatures that walk
-- a path or fill one wide area are elusive but not scattered, so your route still sends you there.
function S.Scattered(id)
	local known = scatteredNpcCache[id]
	if known ~= nil then return known end
	known = false
	local npc = D.Npc(id)
	if npc then
		local path = D.Path and D.Path(npc)
		if npc.rank == 2 or npc.rank == 4 then
			known = true
		elseif not (path and path[1]) then
			for _, place in ipairs(npc.places or {}) do
				if not place.dungeon and place.points and FarApart(place.points) then known = true end
			end
		end
	end
	scatteredNpcCache[id] = known
	return known
end

local function ScatteredStarter(questId)
	local info = S.ElusiveStarterQuest(questId)
	return info and S.Scattered(info.npc) and info or nil
end

-- Quests we no longer hold back this session, because your guide is about to leave the creature's zone.
local chased = {}
function ns.ElusiveChase(questId) chased[questId] = true end
function ns.ElusiveChased(questId) return chased[questId] == true end

-- Whether a quest is held off the route until its creature is found. Later guide steps for it wait too (Guide.lua).
function ns.ElusiveWaits(questId)
	local info = ScatteredStarter(questId)
	return info ~= nil and not chased[questId] and ElusiveWatchingOn() and not L.Has(questId) and not L.Done(questId)
		and (C_Item.GetItemCount(info.item) or 0) == 0
end

function ns.ElusiveMaps(info)
	if not info.maps then
		info.maps = {}
		for _, place in ipairs((D.Npc(info.npc) or {}).places or {}) do
			if not place.dungeon then info.maps[#info.maps + 1] = place.map end
		end
	end
	return info.maps
end
function ns.ElusiveHere(info)
	for _, map in ipairs(ns.ElusiveMaps(info)) do
		if map == W.map then return true end
	end
	return false
end

local function RecentlySighted(npcId)
	local at = npcId and recentSighted[npcId]
	return at ~= nil and (GetTime() - at) < SIGHTING_FRESH
end

-- The card's row for a quest held back. `seen` is true if ShyScanner has ever seen the creature.
local function Watched(info)
	local npc, quest, sc = D.Npc(info.npc), D.Quest(info.quest), ScannerAddon()
	return { npc = info.npc, item = info.item, quest = info.quest, name = npc and npc.name or "A creature",
		starts = quest and quest.name or nil, seen = sc ~= nil and sc.Seen ~= nil and sc:Seen(info.npc) ~= nil }
end

-- For routes without a guide. Returns the card's row if this quest is held back, or false if it goes on the route.
-- Quests you picked yourself always go on it.
function ns.ElusivePickup(quest)
	if not (quest and ns.ElusiveWaits(quest.id)) then return false end
	local info = ScatteredStarter(quest.id)
	if RecentlySighted(info.npc) or (ns.Plan and ns.Plan.Picked(quest.id)) then return false end
	return Watched(info)
end

-- Guide commands that a step can have besides taking the quest. Any other means there's more to do there.
local PASSIVE_STEP_CMDS = {
	[""] = true, ["goto"] = true, mob = true, target = true, unitscan = true, use = true,
}

-- Returns { npc, item, quest } if all a guide step does is take a quest from a scattered creature's item. The answer
-- never changes for a step, so it's kept.
local stepStarterCache = setmetatable({}, { __mode = "k" })
local function ReadStepStarter(step)
	local questId, collectItem
	for _, el in ipairs(step.elements) do
		local cmd = el.command
		if cmd == "accept" then
			local id = tonumber((el.args or ""):match("^(%d+)"))
			if not id or (questId and questId ~= id) then return nil end
			questId = id
		elseif cmd == "collect" then
			local item = tonumber((el.args or ""):match("^(%d+)"))
			if not item then return nil end
			collectItem = item
		elseif not PASSIVE_STEP_CMDS[cmd] then
			return nil
		end
	end
	local info = questId and ScatteredStarter(questId)
	if not info or (collectItem and collectItem ~= info.item) then return nil end
	return info
end
function ns.ElusiveStepStarter(step)
	if not (step and step.elements) then return nil end
	local info = stepStarterCache[step]
	if info == nil then
		info = ReadStepStarter(step) or false
		stepStarterCache[step] = info
	end
	return info or nil
end

-- Whether the guide can carry on past this step while ShyScanner watches for the creature.
function ns.ElusiveGuideStep(step)
	local info = ns.ElusiveStepStarter(step)
	return info ~= nil and ns.ElusiveWaits(info.quest)
end

-- The same as ElusivePickup, for a guide step (GuideStops in Route.lua).
function ns.ElusiveDeferStop(view)
	if not (view and view.lines and ElusiveWatchingOn()) then return false end
	local questId
	for _, line in ipairs(view.lines) do
		if line.command == "accept" and line.id then
			questId = line.id
		elseif not line.done and line.command ~= "collect" and line.command ~= "goto" and line.command ~= "" then
			return false
		end
	end
	if not (questId and ns.ElusiveWaits(questId)) then return false end
	local info = ScatteredStarter(questId)
	return not RecentlySighted(info.npc) and Watched(info)
end

local function PointsOnMap(npc, map)
	local out = {}
	local lists = (D.Ground and D.Ground(npc)) or npc.places or {}
	for _, place in ipairs(lists) do
		if place.map == map and not place.dungeon and place.points then
			for i = 1, #place.points do
				out[#out + 1] = place.points[i]
			end
		end
	end
	return #out >= 2 and out or nil
end

local function BuildWatchEntry(npcId, map, kind, quest, itemId, why, marker)
	local npc = npcId and D.Npc(npcId)
	if not npc then return nil end
	local pts = map and PointsOnMap(npc, map) or nil
	return {
		id = npcId,
		name = npc.name,
		map = map,
		points = pts,
		minLevel = npc.minLevel,
		maxLevel = npc.maxLevel,
		rank = npc.rank,
		display = D.Look and D.Look("n", npcId) or nil,
		kind = kind,
		quest = quest and quest.id or nil,
		item = itemId,
		why = why,
		marker = marker or 5,
	}
end

-- Tells ShyScanner which creatures to watch for and which mobs to mark. Runs on every route rebuild.
function S.Sync()
	local sc = ScannerAddon()
	if not sc then return end
	local map = W.map or (Shy.HereOn and (Shy.HereOn())) or nil

	local watched, seenNpc = {}, {}
	local function AddWatch(entry)
		if entry and not seenNpc[entry.id] then
			seenNpc[entry.id] = true
			watched[#watched + 1] = entry
		end
	end

	-- Watch: quests in this zone that start from an elusive creature's item.
	if map and L.StartsOn then
		for _, quest in ipairs(L.StartsOn(map) or {}) do
			local info = not L.Has(quest.id) and not L.Done(quest.id) and S.ElusiveStarterQuest(quest.id)
			if info and (C_Item.GetItemCount(info.item) or 0) == 0 then
				AddWatch(BuildWatchEntry(info.npc, map, "starter", quest, info.item, "Starts " .. quest.name, 5))
			end
		end
	end

	-- Watch: elusive creatures your quests need just one of.
	for qid, logEntry in pairs(L.entries or {}) do
		local quest = not logEntry.complete and D.Quest(qid)
		if quest then
			local goals = L.Goals(qid)
			for idx, goal in ipairs(goals or {}) do
				if not goal.finished and (goal.need or 1) <= 1 then
					for _, tok in ipairs(L.Asked(goal) or {}) do
						if tok.kind == "c" and S.ElusiveNpc(tok.id) then
							AddWatch(BuildWatchEntry(tok.id, map, "quest", quest, nil, quest.name, 5))
						elseif tok.kind == "i" and D.Droppers then
							local droppers = D.Droppers(tok.id)
							if droppers and #droppers == 1 and S.ElusiveNpc(droppers[1].npc) then
								AddWatch(BuildWatchEntry(droppers[1].npc, map, "quest", quest, tok.id, quest.name, 5))
							end
						end
					end
				end
			end
		end
	end

	-- Watch: creatures your guide asks to scan for (.unitscan).
	if ns.StepTargets then
		local list, stepMarkers = ns.StepTargets()
		for _, target in ipairs(list) do
			if target.kind == "scan" and target.npc then
				AddWatch(BuildWatchEntry(target.npc, map, "quest", nil, nil, "From your guide", stepMarkers[target.name] or 5))
			end
		end
	end

	sc:Watch("quest", watched)

	-- Mark: your guide's targets keep their markers, and other quest mobs share the rest. Mobs go in by ID and by
	-- name in lower case.
	local marks = {}
	local used = {}
	if ns.StepTargets then
		local list, stepMarkers = ns.StepTargets()
		for _, target in ipairs(list) do
			if target.kind ~= "target" then
				local m = stepMarkers[target.name]
				if m then
					if target.npc then marks[target.npc] = m end
					if target.name then marks[target.name:lower()] = m end
					used[m] = true
				end
			end
		end
	end
	local pickIdx = 1
	local function NextMarker()
		while pickIdx <= #QUEST_MARKERS and used[QUEST_MARKERS[pickIdx]] do
			pickIdx = pickIdx + 1
		end
		local m = QUEST_MARKERS[pickIdx] or 8
		pickIdx = (pickIdx % #QUEST_MARKERS) + 1
		return m
	end
	for qid, logEntry in pairs(L.entries or {}) do
		if not logEntry.complete then
			for _, goal in ipairs(L.Goals(qid) or {}) do
				if not goal.finished then
					for _, tok in ipairs(L.Asked(goal) or {}) do
						if tok.kind == "c" then
							if not marks[tok.id] then
								local m = NextMarker()
								marks[tok.id] = m
								local npc = D.Npc(tok.id)
								if npc and npc.name then marks[npc.name:lower()] = m end
							end
						elseif tok.kind == "i" and D.Droppers then
							for _, d in ipairs(D.Droppers(tok.id) or {}) do
								if d.npc and not marks[d.npc] then
									local m = NextMarker()
									marks[d.npc] = m
									local npc = D.Npc(d.npc)
									if npc and npc.name then marks[npc.name:lower()] = m end
								end
							end
						end
					end
				end
			end
		end
	end

	sc:MarkTargets("quest", marks)
end

local lastScannerOn = false
local function CheckScannerState()
	local nowOn = ElusiveWatchingOn()
	ns.elusiveActive = nowOn
	if nowOn ~= lastScannerOn then
		lastScannerOn = nowOn
		if G and G.InvalidateLive then G.InvalidateLive() end
		if ns.Refresh then ns.Refresh() end
	end
	if nowOn then S.Sync() end
end

Shy:On("SHY_LOGIN", function()
	ns.OnRoute(function(rebuilt)
		if rebuilt then S.Sync() end
	end, true)
	if ns.OnApply then
		ns.OnApply(function() CheckScannerState() end)
	end
	Shy:On("SHY_SCANNER_SEEN", function(sighting)
		if not sighting or not sighting.id then return end
		if sighting.kind == "starter" or sighting.kind == "quest" then
			recentSighted[sighting.id] = GetTime()
			if sighting.map and sighting.x and sighting.y and T.Lead then
				T:Lead({
					map = sighting.map,
					x = sighting.x,
					y = sighting.y,
					title = sighting.name,
					owner = "scanner",
					caption = "SPOTTED NEARBY",
					line = sighting.why,
				})
			end
			if G and G.InvalidateLive then G.InvalidateLive() end
			if ns.Refresh then ns.Refresh() end
		end
	end)
	Shy:On("SHY_SCANNER_STATE", CheckScannerState)
	Shy:On("SHY_SETTING", function(addon, key)
		if addon == "Scanner" and key == "quests" then
			CheckScannerState()
		end
	end)
	CheckScannerState()
end)
