-- ShyScanner: spots rare creatures and elusive quest spawns nearby, announces them in the head with a live
-- round portrait, and arms one button to sweep stealth pockets and mark nearby quest mobs without error spam.
--
-- Public (Shy.addons.Scanner):
--   T:Watch(owner, list)          register elusive creatures to watch ({ { id, name, map, points, display, kind,
--                                 quest, item, why, marker, minLevel, maxLevel, rank }, ... })
--   T:Unwatch(owner)              clear an owner's watched list
--   T:MarkTargets(owner, map)     register nearby quest creatures to auto-mark ({ [npcID or name] = marker })
--   T:Creature(id)                a rare or watched creature record, or nil
--   T:Rares(map)                  the rare creatures on a UI map
--   T:Seen(id)                    last sighting of creature `id`: { id, name, at, wall, map, x, y, source, dead }
--   T:Sightings([map])            recent sightings, newest first
--   T:Muted(id) / T:SetMuted(id, on)   whether alerts for creature `id` are muted on this account
--   T:Pocket()                    watched quest spawns whose pocket you stand in right now, nearest first
--   T:ScanButton()                the secure scan and auto-mark button ("ShyScannerScan")
--   T:MarkMacroLines([limit])     conditional /tm [@nameplateN,exists,nodead] ~M lines for nearby unmarked quest mobs
--   T:Test([id])                  play a sample sighting in the head
-- Bus:
--   SHY_SCANNER_SEEN (sighting)   when a rare or watched creature is spotted
--   SHY_SCANNER_POCKET (pocket)   when the spawn pocket around you changes

local ADDON, ns = ...

local T = Shy:NewAddon(ADDON, {
	suffix = "Scanner",
	category = "leveling",
	icon = "Interface\\AddOns\\ShyScanner\\Media\\ShyScannerMark",
	smallIcon = "Interface\\AddOns\\ShyScanner\\Media\\ShyScannerSmall",
	savedVariables = "ShyScannerDB",
	savedVariablesPerCharacter = "ShyScannerCharDB",
	share = {
		settings = "rares quests sound flash hold cooldown range autoMark markInGroup share plates",
		items = { sound = { "raid", "ping", "ready", "none" } },
	},
	defaults = {
		rares = true,          -- alert on rare and rare-elite creatures
		quests = true,         -- alert on elusive quest spawns registered by ShyQuest
		sound = "raid",        -- "raid" | "ping" | "ready" | "none"
		flash = true,          -- flash the taskbar icon on a sighting
		hold = 14,             -- seconds a sighting speaks in the head
		cooldown = 120,        -- seconds before the same creature alerts again
		range = 110,           -- yards around a spawn point that count as standing in its pocket
		autoMark = true,       -- weave raid markers onto nearby quest mobs and rares when scanning
		markInGroup = false,   -- also auto-mark while in a party or raid
		share = true,          -- share sightings with party members running ShyUI
		plates = true,         -- show rare emblems on nameplates
		muted = {},            -- [npcID] = true
		seen = {},             -- [npcID] = { wall, map, x, y, name, dead }
	},
	charDefaults = {
		killed = {},           -- [npcID] = wall timestamp
	},
	keep = { muted = true, seen = true },
	OnSleep = function()
		if ns.Sleep then ns.Sleep() end
	end,
	OnWake = function()
		if ns.Wake then ns.Wake() end
	end,
})
ns.T = T

ns.appliers = {}
ns.sleepers = {}
ns.wakers = {}
ns.watched = {}        -- owner -> list of watched creature defs
ns.watchedById = {}    -- npcID -> merged watched def
ns.watchedByMap = {}   -- uiMapID -> list of watched defs
ns.watchedByName = {}  -- lower name -> watched def
ns.markOwners = {}     -- owner -> { [npcID or lowerName] = marker }
ns.sightings = {}      -- recent session sightings, newest first (capped)

local MAX_RECENT = 20

function ns.OnApply(fn) ns.appliers[#ns.appliers + 1] = fn end
function ns.OnSleep(fn) ns.sleepers[#ns.sleepers + 1] = fn end
function ns.OnWake(fn) ns.wakers[#ns.wakers + 1] = fn end

function ns.Active()
	return not T.asleep
end

function ns.Apply()
	if T.asleep then return end
	for _, fn in ipairs(ns.appliers) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
end
T.Apply = ns.Apply

function ns.Sleep()
	for _, fn in ipairs(ns.sleepers) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
	Shy:Fire("SHY_SCANNER_STATE", false)
end

function ns.Wake()
	for _, fn in ipairs(ns.wakers) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
	ns.Apply()
	Shy:Fire("SHY_SCANNER_STATE", true)
end

Shy:On("SHY_LOGIN", function()
	if not T.asleep then Shy:Fire("SHY_SCANNER_STATE", true) end
end)

local function RebuildWatched()
	wipe(ns.watchedById)
	wipe(ns.watchedByMap)
	wipe(ns.watchedByName)
	for _, list in pairs(ns.watched) do
		for _, item in ipairs(list) do
			if item and item.id and item.name then
				ns.watchedById[item.id] = item
				ns.watchedByName[item.name:lower()] = item
				if item.map then
					local bucket = ns.watchedByMap[item.map]
					if not bucket then
						bucket = {}
						ns.watchedByMap[item.map] = bucket
					end
					bucket[#bucket + 1] = item
				end
			end
		end
	end
	if ns.GridChanged then ns.GridChanged() end
	if ns.ArmDirty then ns.ArmDirty() end
	if ns.RefreshPlates then ns.RefreshPlates() end
end

function T:Watch(owner, list)
	if not owner then return end
	if list and #list > 0 then
		ns.watched[owner] = list
	else
		ns.watched[owner] = nil
	end
	RebuildWatched()
end

function T:Unwatch(owner)
	if not owner or not ns.watched[owner] then return end
	ns.watched[owner] = nil
	RebuildWatched()
end

function T:MarkTargets(owner, tableOfMarks)
	if not owner then return end
	ns.markOwners[owner] = tableOfMarks
	if ns.ArmDirty then ns.ArmDirty() end
end

function ns.WantedMarker(id, name)
	local low = type(name) == "string" and name:lower() or nil
	for _, marks in pairs(ns.markOwners) do
		local m = (id and marks[id]) or (low and marks[low]) or (name and marks[name])
		if m then return m end
	end
	local w = id and ns.watchedById[id] or (low and ns.watchedByName[low])
	if w and w.marker then return w.marker end
	return nil
end

function T:Creature(id)
	if not id then return nil end
	return ns.watchedById[id] or (ns.Data and ns.Data.Creature(id)) or nil
end

function T:Rares(map)
	return (ns.Data and map and ns.Data.ByMap(map)) or {}
end

function T:Muted(id)
	return id ~= nil and T.db and T.db.muted and T.db.muted[id] == true
end

function T:SetMuted(id, on)
	if not (id and T.db) then return end
	T.db.muted = T.db.muted or {}
	T.db.muted[id] = on and true or nil
	if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
	if ns.GridChanged then ns.GridChanged() end
	if ns.ArmDirty then ns.ArmDirty() end
	Shy:Fire("SHY_SCANNER_MUTED", id, on and true or false)
end

function T:Seen(id)
	if not id then return nil end
	for _, s in ipairs(ns.sightings) do
		if s.id == id then return s end
	end
	local saved = T.db and T.db.seen and T.db.seen[id]
	if saved then
		return { id = id, name = saved.name, wall = saved.wall, map = saved.map, x = saved.x, y = saved.y,
			source = "saved", dead = saved.dead }
	end
	return nil
end

function T:Sightings(map)
	if not map then return ns.sightings end
	local out = {}
	for _, s in ipairs(ns.sightings) do
		if s.map == map then out[#out + 1] = s end
	end
	return out
end

function T:Pocket()
	return (ns.Grid and ns.Grid.Pocket()) or {}
end

function T:ScanButton()
	return ns.Arm and ns.Arm.Button() or nil
end

function T:MarkMacroLines(limit)
	if T.asleep or not (ns.Arm and ns.Arm.MarkLines) then return nil end
	return ns.Arm.MarkLines(limit)
end

function ns.RecordSighting(entry)
	for i = #ns.sightings, 1, -1 do
		if ns.sightings[i].id == entry.id then
			table.remove(ns.sightings, i)
		end
	end
	table.insert(ns.sightings, 1, entry)
	while #ns.sightings > MAX_RECENT do
		table.remove(ns.sightings)
	end
	if T.db then
		T.db.seen = T.db.seen or {}
		T.db.seen[entry.id] = {
			wall = entry.wall,
			map = entry.map,
			x = entry.x,
			y = entry.y,
			name = entry.name,
			dead = entry.dead or nil,
		}
	end
end

-- Party sighting sync across ShyUI players
function ns.BroadcastSighting(entry)
	if T.asleep or not (T.db and T.db.share) or entry.remote then return end
	if not IsInGroup or not IsInGroup() then return end
	local channel = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
	local x = math.floor((entry.x or 0) * 10000 + 0.5)
	local y = math.floor((entry.y or 0) * 10000 + 0.5)
	T:SendComm(("SEEN\t%d\t%d\t%d\t%d\t%s"):format(entry.id, entry.map or 0, x, y, entry.kind or "rare"), channel)
end

function T:OnComm(msg, sender)
	if T.asleep or not (T.db and T.db.share) or type(msg) ~= "string" then return end
	if issecretvalue(msg) or issecretvalue(sender) then return end
	local me = UnitName("player")
	if not issecretvalue(me) and sender and (sender == me or sender:match("^([^%-]+)") == me) then return end
	local cmd, idStr, mapStr, xStr, yStr, kind = msg:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t?(.*)$")
	if cmd ~= "SEEN" then return end
	local id, map = tonumber(idStr), tonumber(mapStr)
	if not id then return end
	local x, y = (tonumber(xStr) or 0) / 10000, (tonumber(yStr) or 0) / 10000
	if ns.Detect and ns.Detect.Remote then
		ns.Detect.Remote(id, map and map > 0 and map or nil, x > 0 and x or nil, y > 0 and y or nil, kind, sender)
	end
end

function T:Test(id)
	if T.asleep then return end
	local map = Shy.HereOn and (Shy.HereOn()) or 1431
	local list = self:Rares(map)
	local pick = (id and self:Creature(id)) or list[1] or self:Creature(521) or {
		id = 521, name = "Lupos", minLevel = 23, maxLevel = 23, rank = 4, display = 11412,
	}
	if ns.Detect and ns.Detect.Trigger then
		ns.Detect.Trigger(pick, { source = "test", force = true })
	end
end
