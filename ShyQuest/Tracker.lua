-- Chooses which quests are tracked and in what order, and hides Blizzard's quest tracker while ours is up.
--
-- Taint: the tracker's quest item buttons call a protected function. Never add to the tracker, call its layout or
-- write on its frames. Change the list only with C_QuestLog.AddQuestWatch and RemoveQuestWatch.
--
-- What T.db.track = "zone" tracks:
--   with the quest window      the route's quests for the zone you're in, guide steps and the quest you chose. If
--                              there are none, the quests of the next zone on the route
--   without it                 your whole log, this zone first, up to the game's limit
-- A quest you track or untrack yourself is remembered (ns.char.watch), and that wins.
--
-- Quests added or removed, and a new first quest, change at once. Any other new order has to last SETTLE seconds.
-- Nothing changes in combat.
--
-- The game adds a tracked quest at the end, so putting them in order means untracking and tracking them again. We
-- stop ordering if the game doesn't keep our order twice in a row, or while another quest addon's tracker is on.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Tips

local MOST = Constants.QuestWatchConsts.MAX_QUEST_WATCHES
local OURS_FOR = 2           -- seconds in which a tracking event counts as ours or the game's, not the player's
local SETTLE = 4             -- seconds a new order must last
local ON_THE_ROAD = 3        -- quests to track when the route's next zone is unknown

-- Hover details

-- False while the addon is turned off without a reload.
local function Active()
	return Shy.addons.Quest == T
end

-- `grouped`: Blizzard already opened its tooltip with your party's progress, so add to that one.
local function OnHeaderEnter(_, block, id, grouped)
	if not Active() or not T.db.tips or not L.entries[id] then return end
	if grouped then
		GameTooltip:AddLine(" ")
		Tips.Quest(GameTooltip, id, false, true)
		GameTooltip:Show()
		return
	end
	local lines = Tips.Lines()
	Tips.Quest(lines, id, true)
	-- The gap leaves room for the quest's marker, left of the block.
	Tips.Open(block, lines, { side = "LEFT", gap = 34 })
end

-- EventRegistry only has the enter event, so the leave is a method hook.
local function OnHeaderLeave(_, block)
	if not Active() then return end
	Tips.Close(block)
end

-- Look.lua highlights the next quest's marker.

local function NextQuest()
	local stop = R.stops[1]
	-- Flights and errands never lead.
	local at = 1
	while stop and (stop.kind == "fly" or stop.kind == "errand") do
		at = at + 1
		stop = R.stops[at]
	end
	if not stop then return nil end
	for _, action in ipairs(stop.actions) do
		if action.kind ~= "pickup" then return action.id end
	end
end

local function Mark()
	if not Active() then return end
	if ns.Look and ns.Look.SetLead then ns.Look.SetLead(NextQuest()) end
end

-- The watch list

local says               -- ns.char.watch: quest -> true (always track) or false (never)
local asked = {}         -- changes made by this file, so their events aren't taken for the player's: "12+" or "12-" -> time
local accepted = {}      -- quest -> time accepted
local refused = {}       -- quests the game wouldn't track
local stuck, gaveUp = 0, nil       -- failures in a row, and the list we stopped trying to get
local auto = {}          -- quests we'd track without the player asking
local waiting, since     -- a new order that has to last, and when it came up
local LIVELY = 120       -- seconds a quest stays tracked in any zone after you make progress on it
local progressed = {}    -- quest -> time of the last progress
local followSoon = false -- Follow runs next frame
local byHand = {}        -- quest -> when we took it as tracked by the player
local misses, ordering = 0, true   -- times the game didn't keep our order, and whether we still try

-- Returns the tracked quests in order, and as a set.
local function Watched()
	local list, set = {}, {}
	for index = 1, C_QuestLog.GetNumQuestWatches() do
		local id = C_QuestLog.GetQuestIDForQuestWatchIndex(index)
		if id then
			list[#list + 1] = id
			set[id] = true
		end
	end
	return list, set
end

-- A cave's map counts as the zone it's in.
local zones = {}
local function ZoneOf(map)
	local zone = zones[map]
	if not zone then
		zone = map
		local info = Shy.MapInfo(map)
		for _ = 1, 4 do
			if not info or info.mapType ~= Enum.UIMapType.Micro or (info.parentMapID or 0) == 0 then break end
			zone = info.parentMapID
			info = Shy.MapInfo(zone)
		end
		zones[map] = zone
	end
	return zone
end

-- So "The Deadmines" matches "Deadmines".
local function Plain(name)
	return (name:lower():gsub("^the ", ""))
end

-- The current zone's names as a set. Some quests have no map, only a quest log heading or a dungeon's name.
local function HereNames()
	local names = {}
	for _, name in ipairs({ GetRealZoneText(), GetZoneText(), W.map and W.MapName(ZoneOf(W.map)) }) do
		if name and name ~= "" then names[Plain(name)] = true end
	end
	return names
end

-- What to track without the quest window: quests in this zone, then the rest of the log.
--   Add(id)       adds to the list
--   zoned         T.db.track is "zone". Otherwise only the already `tracked` quests are ordered
--   near(entry)   whether a quest is in this zone
local function FromLog(Add, zoned, tracked, near)
	local hand = 0               -- quests tracked by hand and not listed yet: keep room for them
	for _, entry in ipairs(L.order) do
		if says[entry.id] == true then hand = hand + 1 end
	end
	local list = {}
	for pass = 1, 2 do
		for _, entry in ipairs(L.order) do
			local id = entry.id
			-- Gray quests only if tracked by hand.
			if near(entry) == (pass == 1) and not (zoned and says[id] ~= true and L.Ignored(id)) then
				local mine = says[id] == true
				if zoned then
					if says[id] ~= false and (mine or #list < MOST - hand) then
						auto[id] = true
						list[#list + 1] = id
					end
				elseif tracked[id] then
					list[#list + 1] = id
				end
				if mine then hand = hand - 1 end
			end
		end
	end
	for _, id in ipairs(list) do Add(id) end
end

-- Returns the quests to track, in order. nil if there are none here and we don't know where the player is.
-- Takes both results of Watched.
local function Wanted(current, tracked)
	local zoned = T.db.track == "zone"
	local here = W.map and ZoneOf(W.map)
	local names = HereNames()
	local shown = {}
	if W.map then
		for _, poi in ipairs(C_QuestLog.GetQuestsOnMap(W.map) or {}) do shown[poi.questID] = true end
	end
	local function Lively(id)
		return progressed[id] ~= nil and GetTime() - progressed[id] < LIVELY
	end

	local function Here(stop, id)
		if stop.kind == "guide" or stop.chosen or shown[id] then return true end
		if Lively(id) then return true end
		if stop.dungeon then return names[Plain(D.DungeonName(stop.dungeon) or "")] == true end
		if stop.map then return ZoneOf(stop.map) == here end
		local entry = L.entries[id]
		return entry ~= nil and entry.header ~= nil and names[Plain(entry.header)] == true
	end

	local list, seen, elsewhere = {}, {}, {}
	local function Add(id)
		if not seen[id] and not refused[id] and #list < MOST then
			seen[id] = true
			list[#list + 1] = id
		end
	end

	wipe(auto)
	if not ns.Routed() then
		FromLog(Add, zoned, tracked, function(entry)
			local id = entry.id
			return shown[id] or Lively(id) or (entry.header ~= nil and names[Plain(entry.header)] == true)
		end)
		-- Keep anything tracked that isn't in our copy of the log.
		for _, id in ipairs(current) do
			if not L.Has(id) then Add(id) end
		end
		return list
	end
	for _, stop in ipairs(R.stops) do
		for _, action in ipairs(stop.actions) do
			local id = action.id
			-- Gray quests only if tracked by hand.
			if action.kind ~= "pickup" and L.Has(id) and not (zoned and says[id] ~= true and L.Ignored(id)) then
				if not zoned then
					-- track = "order": the player's quests in our order.
					if tracked[id] then Add(id) end
				else
					local near = Here(stop, id)
					if near then auto[id] = true end
					if says[id] == false then
						-- untracked by hand
					elseif near or says[id] then
						Add(id)
					else
						elsewhere[#elsewhere + 1] = { id = id, map = stop.map }
					end
				end
			end
		end
	end

	if zoned and #list == 0 then
		if not W.Known() then return nil end
		-- Nothing here, so use the route's next zone.
		local first = elsewhere[1]
		local zone = first and first.map and ZoneOf(first.map)
		for i, entry in ipairs(elsewhere) do
			if zone and entry.map and ZoneOf(entry.map) == zone then
				Add(entry.id)
			elseif not zone and i <= ON_THE_ROAD then
				Add(entry.id)
			end
		end
	end

	-- Keep what the route doesn't have: quests tracked by hand, failed ones, and any that aren't in our copy of the log.
	for _, id in ipairs(current) do
		if not zoned or says[id] or not L.Has(id) or L.entries[id].failed then Add(id) end
	end
	return list
end

local function Change(id, add)
	local key = id .. (add and "+" or "-")
	asked[key] = GetTime()
	local done
	if add then
		done = C_QuestLog.AddQuestWatch(id)
	else
		done = C_QuestLog.RemoveQuestWatch(id)
	end
	if not done then
		asked[key] = nil
		if add then refused[id] = true end
	end
	return done
end

-- Whether we set the order. Not while another quest addon's tracker is on (Yield.lua): it would redraw each time we
-- untrack a quest and track it again.
local function Ordering()
	return ordering and not (ns.Yield ~= nil and ns.Yield.To("tracker"))
end

-- Makes the tracked quests match `want`. Those already in order from the top stay, the rest are tracked again.
local function Arrange(want, current, tracked)
	local place = {}
	for i, id in ipairs(want) do place[id] = i end
	local arrow = C_SuperTrack.GetSuperTrackedQuestID() or 0
	local order = Ordering()
	if order then
		local kept = 0
		for _, id in ipairs(current) do
			if place[id] and want[kept + 1] == id then kept = kept + 1 end
		end
		for _, id in ipairs(current) do
			if not place[id] or place[id] > kept then Change(id, false) end
		end
		for i = kept + 1, #want do Change(want[i], true) end
	else
		for _, id in ipairs(current) do
			if not place[id] then Change(id, false) end
		end
		for _, id in ipairs(want) do
			if not tracked[id] then Change(id, true) end
		end
	end
	-- Untracking the quest the game's arrow points at can clear the arrow.
	if arrow ~= 0 and place[arrow] and C_SuperTrack.GetSuperTrackedQuestID() ~= arrow then
		R.Repoint(arrow)
	end

	-- Check what we got. The right quests in the wrong order twice: stop ordering. The wrong quests three times in a
	-- row: stop trying until the list changes.
	local now = Watched()
	local same, all = #now == #want, #now == #want
	for i, id in ipairs(now) do
		if id ~= want[i] then same = false end
		if not place[id] then all = false end
	end
	if all and not same and order then
		misses = misses + 1
		if misses >= 2 then ordering = false end
	elseif same then
		misses = 0
	end
	stuck = all and 0 or stuck + 1
	if stuck >= 3 then gaveUp = table.concat(want, ",") end
end

-- Updates the tracked quests. Runs after each route rebuild.
local function Follow()
	if T.asleep or T.db.track == "off" or InCombatLockdown() or C_PlayerInfo.IsPlayerNPERestricted() then
		waiting = nil
		return
	end
	local current, tracked = Watched()
	local want = Wanted(current, tracked)
	if not want then return end
	if gaveUp then
		if table.concat(want, ",") == gaveUp then return end
		gaveUp, stuck = nil, 0
	end

	local wanted = {}
	for _, id in ipairs(want) do wanted[id] = true end
	local same = #want == #current
	for _, id in ipairs(current) do
		if not wanted[id] then same = false end
	end
	local order = Ordering()
	if not same or (order and want[1] ~= current[1]) then
		waiting = nil
		Arrange(want, current, tracked)
		return
	end
	if order then
		for i, id in ipairs(want) do
			if id ~= current[i] then
				-- Settle applies this once it has lasted.
				local key = table.concat(want, ",")
				if key ~= waiting then waiting, since = key, GetTime() end
				return
			end
		end
	end
	waiting = nil
end

-- Applies a new order that has lasted SETTLE seconds. Runs between rebuilds.
local function Settle()
	if not waiting or GetTime() - since < SETTLE or InCombatLockdown() then return end
	local current, tracked = Watched()
	local want = Wanted(current, tracked)
	local held = want and table.concat(want, ",") == waiting
	waiting = nil
	if held then Arrange(want, current, tracked) end
end

-- A quest was tracked or untracked. Works out whether the player did it, and remembers their choice.
local function OnWatch(id, added)
	if T.asleep or not id or added == nil then return end
	local key = id .. (added and "+" or "-")
	local when = asked[key]
	if when then
		asked[key] = nil
		if GetTime() - when < OURS_FOR then return end
	end
	if T.db.track ~= "zone" then return end
	if added then
		-- The game tracks a quest itself when you accept it (it's not in our copy of the log yet) and when you make
		-- progress.
		if not L.Has(id) or GetTime() - (accepted[id] or -OURS_FOR) < OURS_FOR then return end
		if GetTime() - (progressed[id] or -OURS_FOR) < OURS_FOR then return end
		says[id] = not auto[id] and true or nil
		byHand[id] = says[id] and GetTime() or nil
	elseif L.Has(id) then
		if auto[id] then says[id] = false else says[id] = nil end
	end
	ns.Refresh()
end

-- Hiding the game's tracker
--
-- While the quest window or our tracker is up, the game's tracker is "parked": its parent is a frame that never
-- shows. It keeps running there and comes back unchanged. If one of its other sections has something to show, like a
-- scenario or a tracked recipe, it isn't parked.
--
-- Edit Mode and Blizzard's frame manager set its parent back to UIParent, so SetParent is hooked to park it again.

local OTHERS = {
	"ScenarioObjectiveTracker", "UIWidgetObjectiveTracker", "AdventureObjectiveTracker", "AchievementObjectiveTracker",
	"MonthlyActivitiesObjectiveTracker", "InitiativeTasksObjectiveTracker", "ProfessionsRecipeTracker",
	"BonusObjectiveTracker", "WorldQuestObjectiveTracker",
}
local attic                  -- the hidden parent
local parked = false
local parking = false        -- true during this file's SetParent call
local checking = false       -- Park runs next frame

-- Whether another section has something to show.
local function Busy()
	for _, name in ipairs(OTHERS) do
		local section = _G[name]
		if section and section:HasContents() then return true end
	end
	return false
end

-- Parks the game's tracker or brings it back.
local function Park()
	checking = false
	local tracker = ObjectiveTrackerFrame
	local ours = ns.OurTracker ~= nil and ns.OurTracker.Wanted()
	local want = (T.db.card.shown or ours) and not Busy()
	if want == parked and (not parked or tracker:GetParent() == attic) then return end
	-- It's protected while it has quest item buttons. PLAYER_REGEN_ENABLED tries again.
	if InCombatLockdown() and tracker:IsProtected() then return end
	local was = parked
	parked, parking = want, true
	if want then
		tracker:SetParent(attic)
	else
		FrameUtil.SetParentMaintainRenderLayering(tracker, UIParent)
	end
	parking = false
	if want ~= was then
		-- Sorting makes the game lay its tracker out again without us calling the layout.
		if not want and Ordering() then C_QuestLog.SortQuestWatches() end
		Shy:Fire("SHY_HUD_LAYOUT")
		-- The quest window shows quest items only while the game's tracker is parked. This redraws it without
		-- rebuilding the route.
		ns.RefreshErrands()
	end
end

-- The sections can update several times a frame, so check once, next frame.
local function ParkSoon()
	if checking then return end
	checking = true
	C_Timer.After(0, Park)
end

-- Whether the game's tracker is hidden and ours has to do its job.
function ns.TrackerParked()
	return parked
end

-- The quests the game's tracker shows as a box to click, while that tracker is hidden. A list of { id, title, offer }.
-- `offer` is true for a new quest, false for one you can turn in right there.
function ns.QuestPopups()
	local out = {}
	if not parked then return out end
	for i = 1, GetNumAutoQuestPopUps() do
		local id, kind = GetAutoQuestPopUp(i)
		local title = id and C_QuestLog.GetTitleForQuestID(id)
		if title and title ~= "" then out[#out + 1] = { id = id, title = title, offer = kind == "OFFER" } end
	end
	return out
end

-- What clicking that box does.
function ns.OpenQuestPopup(id, offer)
	if offer then ShowQuestOffer(id) else ShowQuestComplete(id) end
	RemoveAutoQuestPopUp(id)
	ns.Refresh()
end

local function SetupParking()
	attic = CreateFrame("Frame", nil, UIParent)
	attic:SetAllPoints(UIParent)   -- the tracker reads its parent's height
	attic:Hide()
	hooksecurefunc(ObjectiveTrackerFrame, "SetParent", function()
		if not (Active() and parked and not parking) then return end
		if InCombatLockdown() and ObjectiveTrackerFrame:IsProtected() then
			ParkSoon()
		else
			Park()
		end
	end)
	for _, name in ipairs(OTHERS) do
		local section = _G[name]
		if section then hooksecurefunc(section, "Update", function() if Active() then ParkSoon() end end) end
	end
	-- For ns.QuestPopups.
	hooksecurefunc(QuestObjectiveTracker, "AddAutoQuestPopUp", function() if Active() then ns.Refresh() end end)
	hooksecurefunc(QuestObjectiveTracker, "RemoveAutoQuestPopUp", function() if Active() then ns.Refresh() end end)
	Park()
end

function ns.ApplyTracker()
	Mark()
	if attic then Park() end
end

-- What the gamepad's quest tracker shortcut (both shoulders and up) selects while the game's tracker is hidden: the
-- quest window, or our tracker. nil leaves the shortcut to the game.
local PAD_BOXES = { "shyquest", "shyquest-objectives" }
local function PadTracker()
	if not (Active() and parked) then return nil end
	for _, id in ipairs(PAD_BOXES) do
		local box = Shy.HUD.Find(id)
		if box and box:IsVisible() then return box end
	end
end

function ns.SetupTracker()
	ns.char.watch = ns.char.watch or {}
	says = ns.char.watch
	-- Lets ShyDock place the game's tracker while it's on screen.
	Shy.HUD.Adopt(ObjectiveTrackerFrame, { id = "shyquest-tracker", title = "Objectives", editMode = true,
		active = function() return not parked end })
	SetupParking()
	EventRegistry:RegisterCallback("OnQuestBlockHeader.OnEnter", OnHeaderEnter, T)
	hooksecurefunc(QuestObjectiveTracker, "OnBlockHeaderLeave", OnHeaderLeave)
	-- The campaign section fires the same enter event.
	hooksecurefunc(CampaignQuestObjectiveTracker, "OnBlockHeaderLeave", OnHeaderLeave)
	hooksecurefunc(QuestObjectiveTracker, "Update", Mark)

	Shy.UI.PadShortcut("QUESTS", PadTracker, { ObjectiveTrackerFrame })

	local events = CreateFrame("Frame")
	events:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
	events:RegisterEvent("QUEST_WATCH_UPDATE")
	events:RegisterEvent("QUEST_ACCEPTED")
	events:RegisterEvent("QUEST_REMOVED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	events:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
	events:RegisterEvent("QUEST_AUTOCOMPLETE")
	events:SetScript("OnEvent", function(_, event, id, added)
		if event == "QUEST_WATCH_LIST_CHANGED" then
			OnWatch(id, added)
		elseif event == "QUEST_WATCH_UPDATE" then
			-- You made progress on a quest. The game may have tracked it just before this event, and OnWatch took that
			-- for the player's choice.
			if byHand[id] and GetTime() - byHand[id] < OURS_FOR then says[id] = nil end
			progressed[id], byHand[id] = GetTime(), nil
			-- This fires for every kill or item, so don't rebuild the route here.
			if not followSoon and not InCombatLockdown() then
				followSoon = true
				C_Timer.After(0, function()
					followSoon = false
					Follow()
					Mark()
				end)
			end
		elseif event == "QUEST_ACCEPTED" then
			accepted[id] = GetTime()
			says[id] = nil
		elseif event == "QUEST_REMOVED" then
			says[id], accepted[id], refused[id], progressed[id], byHand[id] = nil, nil, nil, nil, nil
		else
			-- Combat ended, the player switched to or from a gamepad, or a quest can be turned in right here.
			Park()
			Follow()
			Mark()
		end
	end)

	ns.OnRoute(function(rebuilt)
		if rebuilt then
			Follow()
			Mark()
		else
			Settle()
		end
	end)
end
