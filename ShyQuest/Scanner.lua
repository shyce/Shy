-- Decoupled bridge between ShyQuest and ShyScanner:
--   classifies elusive multi-cluster starter-drop and single-target roaming quest NPCs (like Lost Stalker, Lost Knight,
--   Lost Watcher, Lost Defender, Lakota'mani, Owatanka, Washte Pawne, Malevolent Mirage, Elmpaw)
--   registers them with ShyScanner:Watch("quest", ...) while you quest in their zone so your route doesn't burn buffs
--   walking empty spawn clusters
--   registers active quest mobs with ShyScanner:MarkTargets("quest", ...) so nearby quest mobs are auto-marked
--   leads you straight to an elusive quest creature the instant ShyScanner spots one nearby

local _, ns = ...
local T = ns.T
local D, L, W, R, G, I = ns.Data, ns.Log, ns.World, ns.Route, ns.Guide, ns.Index

local S = {}
ns.Scanner = S

local MIN_CLUSTERS = 4
local MIN_SPAN = 2500          -- 25% of a zone map's 0..9999 span across at least MIN_CLUSTERS clusters
local SIGHTING_FRESH = 90      -- seconds a live sighting promotes an elusive quest step onto the route
local QUEST_MARKERS = { 8, 7, 6, 4, 3, 2, 1 }

local elusiveNpcCache = {}     -- npcID -> bool
local elusiveStarterCache = {} -- questID -> { npc, item } or false
local recentSighted = {}       -- npcID -> GetTime() when SHY_SCANNER_SEEN last fired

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
S.Active = ElusiveWatchingOn
ns.elusiveActive = false

-- Whether creature `id` is an elusive multi-cluster roamer, patroller or rare rather than a stationary mob camp.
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
ns.ElusiveNpc = S.ElusiveNpc

-- For a quest started solely by an item dropped by a single elusive creature, returns `{ npc, item }`, else nil.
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

local function RecentlySighted(npcId)
	local at = npcId and recentSighted[npcId]
	return at ~= nil and (GetTime() - at) < SIGHTING_FRESH
end

-- Zone mode: defer walking to an elusive starter-drop pickup until ShyScanner spots the dropper or the item is looted.
function ns.ElusivePickup(quest)
	if not (quest and ElusiveWatchingOn()) then return false end
	local info = S.ElusiveStarterQuest(quest.id)
	if not info then return false end
	if L.Has(quest.id) or L.Done(quest.id) then return false end
	if (C_Item.GetItemCount(info.item) or 0) > 0 then return false end
	if RecentlySighted(info.npc) then return false end
	return true
end

local PASSIVE_STEP_CMDS = {
	[""] = true, ["goto"] = true, mob = true, target = true, unitscan = true, use = true,
}

-- Guide mode: treat a pure elusive starter-drop step as a non-blocking side step while ShyScanner watches for it.
function ns.ElusiveGuideStep(step)
	if not (step and step.elements and ElusiveWatchingOn()) then return false end
	local questId, collectItem
	for _, el in ipairs(step.elements) do
		local cmd = el.command
		if cmd == "accept" then
			local id = tonumber((el.args or ""):match("^(%d+)"))
			if not id or (questId and questId ~= id) then return false end
			questId = id
		elseif cmd == "collect" then
			local item = tonumber((el.args or ""):match("^(%d+)"))
			if not item then return false end
			collectItem = item
		elseif not PASSIVE_STEP_CMDS[cmd] then
			return false
		end
	end
	if not questId then return false end
	local info = S.ElusiveStarterQuest(questId)
	if not info or (collectItem and collectItem ~= info.item) then return false end
	if L.Has(questId) or L.Done(questId) then return false end
	if (C_Item.GetItemCount(info.item) or 0) > 0 then return false end
	return true
end

-- Route.lua's GuideStops: hold an elusive side step off the walking route until spotted or looted.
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
	local info = questId and S.ElusiveStarterQuest(questId)
	if not info then return false end
	if L.Has(questId) or L.Done(questId) or (C_Item.GetItemCount(info.item) or 0) > 0 then return false end
	return not RecentlySighted(info.npc)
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

-- Feeds watched elusive quest spawns and active nearby quest mob raid markers into ShyScanner.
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

	-- 1. Elusive item-started quests available in this zone
	if map and L.StartsOn then
		for _, quest in ipairs(L.StartsOn(map) or {}) do
			local info = not L.Has(quest.id) and not L.Done(quest.id) and S.ElusiveStarterQuest(quest.id)
			if info and (C_Item.GetItemCount(info.item) or 0) == 0 then
				AddWatch(BuildWatchEntry(info.npc, map, "starter", quest, info.item, "Starts " .. quest.name, 5))
			end
		end
	end

	-- 2. Elusive single-target active quest objectives in the player's log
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

	-- 3. Explicit .unitscan targets from live guide steps
	if ns.StepTargets then
		local list, stepMarkers = ns.StepTargets()
		for _, target in ipairs(list) do
			if target.kind == "scan" and target.npc then
				AddWatch(BuildWatchEntry(target.npc, map, "quest", nil, nil, "Guide step target", stepMarkers[target.name] or 5))
			end
		end
	end

	sc:Watch("quest", watched)

	-- 4. Active quest mobs for automatic raid-target marking on nearby nameplates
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
	end)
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
