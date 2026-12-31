-- ShyQuest's entry point: settings, events, the pulse that rebuilds the route, and the functions other addons call.
--
-- Quest events come in bursts, so they only mark the route stale. Four times a second Pulse rebuilds a stale route,
-- or measures the first stops again. A rebuild is cut into turns over several frames (STEP, Turn). The old route
-- stays in use until the new one is complete.

local ADDON, ns = ...
if Shy.Memory then Shy.Memory.Namespace(ADDON, ns) end   -- for the task manager

local T = Shy:NewAddon(ADDON, {
	suffix = "Quest",
	category = "leveling",
	icon = "Interface\\AddOns\\ShyQuest\\Media\\ShyQuest",
	smallIcon = "Interface\\AddOns\\ShyQuest\\Media\\ShyQuestSmall",
	savedVariables = "ShyQuestDB",
	-- What a shared setup code includes. `mine` is left out: anything that acts for you, talks to your party or is
	-- about your character.
	share = { settings = "bags beside camp card classQuests death flights goals grayZone guide hearth hover legacy levelling logMarks logSort "
		.. "look lowLevel mapPins mapQuests mapSteps minimapPins minimapRim pets pickups pinSize plates repeatable safety services sound spec "
		.. "stash supplies teleport tips track train weapons xp zones",
		mine = "doors shops giver party help guide.dungeonPlan guide.dungeons guide.gossip guide.hardcore guide.selfFound guide.setHome "
		.. "guide.takeFlights guide.xprate stash.auto stash.autoAway stash.take supplies.auto supplies.carry" },
	-- Saved per account, not per profile. `air` holds flight times from before ShyWay kept them (GuideTimers.lua
	-- hands them over).
	keep = { air = true, escorts = true, survey = true, offers = true, dev = true, floors = true, drops = true, window = true },
	-- Set while the addon is turned off without a reload, along with OnSleep.
	rest = { ["card.shown"] = false, ["look.on"] = false, levelling = false, pickups = false, tips = false,
		["giver.auto"] = false, mapPins = false, minimapPins = false, minimapRim = false, goals = false, logMarks = false,
		logSort = false, ["hover.careful"] = false, ["hover.units"] = false, ["hover.items"] = false, ["plates.on"] = false,
		sound = "off", ["safety.on"] = false, ["supplies.auto"] = false, ["stash.auto"] = false, ["stash.autoAway"] = false,
		["party.share"] = false, ["party.tell.objectives"] = false, ["party.tell.starts"] = false,
		["party.tell.accepted"] = false, ["party.tell.handedIn"] = false, ["party.tell.abandoned"] = false },
	-- Set once for characters set up before this was a setting. They had leveling help.
	before = { levelling = true },
	defaults = {
		floors = {},                   -- floors an earlier version saved for places, still read (World.lua, Said)
		dev = false,                   -- /shy quest dev: gather quest data
		survey = { build = "", at = 0, answered = 0, missing = {}, done = false },   -- Survey.lua's progress
		offers = {},                   -- what each quest giver did or didn't offer (Log.lua, L.Heard)
		card = {                       -- the quest window
			shown = false,
			rows = 4,                  -- steps listed
			hideInCombat = false,
		},
		levelling = false,             -- the guide, quests to pick up, zone suggestions and errands
		pickups = true,                -- available quests count as steps
		zones = "short",               -- suggest zones: short (when steps run low) | always | never
		lowLevel = false,              -- include quests that give little XP
		repeatable = false,
		tips = true,                   -- quest details on hovering a tracked quest
		grayZone = false,              -- with track = "zone": include gray quests
		track = "zone",                -- tracked quests: zone (the current zone's) | order (yours, in route order) | off
		look = {                       -- the simple tracker (Objectives.lua), used when card.shown is off
			on = true,
		},
		mapPins = true,
		minimapPins = true,
		minimapRim = true,             -- a quest area's outline continues along the minimap's edge (Ground.lua)
		logMarks = true,               -- marks in the map's quest log (LogRows.lua)
		logSort = true,                -- and its quests in route order
		mapQuests = true,              -- a quest list docked beside ShyMaps' window (LogRows.lua)
		services = {                   -- town services on the world map (Pins.lua). Off is false, not nil
			inn = true, flight = true, repair = true, mail = true, bank = true, auction = true, stable = true, trainer = true,
			profession = true, battle = true, spirit = true, stone = true, food = true, reagents = true, poisons = true,
			ammo = true, trade = true,
		},
		pinSize = 1,
		mapSteps = 3,                  -- how many steps ahead the world map draws the way to (Pins.lua, LEGS.Steps)
		doors = {},                    -- dungeon entrances seen, by instance map: { map, x, y } (ns.NoteDoor)
		shops = {},                    -- by NPC id: 0 no shop, 1 buys and sells, 2 repairs too (D.NoteShop)
		drops = {},                    -- items a creature turned out not to drop, by NPC id: { [item] = true } (D.NoteDrop)
		goals = true,                  -- objective pins where the default map marks nothing
		hover = { units = true, objects = true, items = true,     -- quest lines in tooltips (Hover.lua)
			careful = true },          -- warnings about dangerous creatures
		plates = { on = true, size = 1, where = "left" },         -- quest marks on nameplates (Plates.lua)
		party = {
			share = true,              -- share progress with the party (Party.lua)
			tell = {                   -- party chat announcements (Notice.lua)
				objectives = true,     -- an objective finished
				starts = true,         -- looted an item that starts a quest
				accepted = false, handedIn = false, abandoned = false,
			},
		},
		sound = "ready",               -- progress sound: off | ready (quest ready to turn in) | all (each objective too)
		beside = { distance = true, elsewhere = true },           -- extras beside the tracker (Beside.lua)
		xp = {                         -- needs ShyXP
			steps = true,              -- XP on turn-in and grind steps
		},
		guide = {
			follow = true,             -- follow the guide when there is one for the character
			hardcore = false,
			selfFound = false,         -- no AH: skip the steps that buy quest items
			group = true,              -- include group quests
			dungeons = {},             -- dungeons switched on, by short name (Data/Dungeons.lua: RFC, WC, DM ...)
			dungeonPlan = "ticked",    -- which dungeons you're asked about: ticked | ready (any at your level too) | never
			xprate = 1,                -- the server's XP rate
			nearby = true,             -- a turn-in or objective close by goes before the guide's step (Route.lua)
			aside = true,              -- a far trip that pays little waits until it's worth it (Choice.lua)
			buttons = true,            -- use and target buttons for the current step (GuideButtons.lua)
			marks = true,              -- raid marker on whoever those buttons target, when solo
			scan = true,               -- alert when a creature a step waits for appears
			gossip = false,            -- pick the gossip option a step needs (GuideTalk.lua)
			takeFlights = false,       -- take the flight a step names
			setHome = false,           -- set the hearthstone at a step's innkeeper
		},
		help = {                       -- "Ask for help" in chat (Card.lua)
			chat = "LookingForGroup",  -- the last chat used: SAY, YELL, GROUP, GUILD or a channel's name (UI.Chats)
		},
		giver = {                      -- at a quest giver (GuideTalk.lua)
			auto = false,              -- accept and turn in for you. The rest only matter with this on
			accept = true,
			turnIn = true,
			gray = false,              -- include gray quests
			again = false,             -- include repeatable quests
		},
	},
})
ns.T = T
T.inside = ns   -- for developer tools

ns.MEDIA ="Interface\\AddOns\\ShyQuest\\Media\\"

function ns.AtTop()
	return GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
end

-- Whether leveling help is on. At max level it's a separate switch per character (topHelp).
function ns.Levelling()
	if not T.db.levelling then return false end
	return not ns.AtTop() or (ns.char ~= nil and ns.char.topHelp == true)
end

-- Whether the guide is followed. A dungeon run is a guide too, and works without leveling help.
function ns.Following()
	if not T.db.guide.follow then return false end
	if ns.Levelling() then return true end
	local state = ns.char and ns.char.guide
	return state ~= nil and state.run ~= nil
end

-- Whether the route shows at all. Without the quest window, map pins have no step numbers and the list beside the
-- map goes by zone.
function ns.Routed()
	return T.db.card.shown == true
end

-- Whether available quests count as steps.
function ns.Pickups()
	return T.db.pickups and ns.Levelling()
end

-- Shared labels for menus and buttons, so an action has one name everywhere.
--   take, untake      puts it first on the route, or takes it off
--   now               `take` for something you do where you stand
--   heading           shown instead of `take` when it already leads
--   map, unmap        highlights it on the map without a route
--   goals, ungoals    a quest's objective lines in the quest window
--   screen, unscreen  the game's quest watch
--   done, skip        a guide step
--   later, off        an errand: not now (ns.NotNow), or off for this character (R.Hush)
ns.SAY = {
	take = "Take me there", takeAnyway = "Take me there anyway", untake = "Stop taking me there",
	now = "Do this now", heading = "You're headed here now",
	details = "Quest details",
	map = "Show on the map", unmap = "Hide from the map",
	goals = "Show objectives", ungoals = "Hide objectives",
	screen = "Show on screen", unscreen = "Hide from screen", onscreen = "On screen",
	done = "Mark as done", skip = "Skip this step", skipQuest = "Skip this quest", unskip = "Don't skip it after all",
	later = "Not now", off = "Turn this errand off",
	top = "Move to top", up = "Move up", down = "Move down", clear = "Clear my route", clearSure = "Click again to clear it",
	abandon = "Abandon quest", share = "Share quest", send = "Send this place to",
}

-- Adds an errand's "Not now" row. `when` is the text on its right ("until next level").
function ns.NotNow(root, when, click)
	local entry = root:CreateButton(ns.SAY.later, click)
	if when then entry:SetDetail(when) end
	return entry
end

-- Adds checkboxes to the quest window's Errands menu (Card.lua, ErrandsRow). Each errand's file calls it.
--   section   "quests" (stops for quests you have), "way" (worth a stop as you travel), "town" (stops in town) or
--             "advice" (suggestions that send you nowhere)
--   write     function(root) that adds them. A label is the stop, its detail when it's offered
--   kept      true: it still works without leveling help
ns.cardSwitches = {}
function ns.CardSwitch(section, write, kept)
	ns.cardSwitches[#ns.cardSwitches + 1] = { section = section, write = write, kept = kept == true }
end

-- Gives a frame in a HUD box a right-click menu.
--   frame  what takes the click: the row or a child of it
--   menu   function(root) that adds the entries
--   row    the row the menu opens from (Shy.HUD.RowMenu), or a function returning it. If the function returns nil,
--          the box's menu opens instead. Without `row`, the menu opens at the mouse
-- The checks in Open match Shy.HUD.Menu's: not in Edit Mode, and only while the box is active.
function ns.HudMenu(box, frame, menu, row)
	if not row then
		Shy.HUD.Menu(box, frame, menu)
		return
	end
	local function Open()
		if Shy.HUD.IsUnlocked() then return end
		if box.activeFn and box.activeFn() ~= true then return end
		local to = row
		if type(to) == "function" then to = to() end
		if type(to) == "table" then
			Shy.HUD.RowMenu(box, to, menu)
		else
			Shy.HUD.Act.Menu(box, frame)
		end
	end
	-- X on a gamepad.
	if Shy.HUD.MenuOn then Shy.HUD.MenuOn(frame, Open) end
	frame:EnableMouse(true)
	frame:HookScript("OnMouseDown", function() box.wasDragged = false end)
	frame:HookScript("OnMouseUp", function(_, button)
		if button == "RightButton" then Open() end
	end)
end

-- Shortens step text and guide names for narrow rows. What's left wraps, and the row grows: text is never cut or
-- shrunk (Card.lua, ZONE.wrap).
ns.Long = { verbs = { "Turn in ", "Accept " } }
-- "16-18 Loch Modan/Stormwind" becomes "16-18 Loch Modan" for a step in Loch Modan, and "16-18" for one in neither.
-- `zone` is the name of the step's zone, or nil. A guide named for one place is returned whole.
function ns.Long.Guide(name, zone)
	local band, places = name:match("^(%d+%-%d+)%s+(.+)$")
	if not places then return name end
	-- Drop a note after the places, like "(Undead)".
	places = places:gsub("%s*%b()%s*$", "")
	if not places:find("/", 1, true) then return name end
	zone = zone and zone:lower()
	if zone then
		for part in places:gmatch("[^/]+") do
			local place = part:match("^%s*(.-)%s*$")
			local low = place:lower()
			-- Guides shorten names: "Redridge" for Redridge Mountains.
			if low ~= "" and (zone:find(low, 1, true) or low:find(zone, 1, true)) then return band .. " " .. place end
		end
	end
	return band
end
-- "Turn in A Dark Threat Looms (Suspicious Barrel)" returns "Turn in", "A Dark Threat Looms", "Suspicious Barrel".
-- The verb and the last part can be nil.
function ns.Long.Split(text)
	local verb
	for _, each in ipairs(ns.Long.verbs) do
		if text:sub(1, #each) == each then
			verb, text = each:sub(1, -2), text:sub(#each + 1)
			break
		end
	end
	local name, tail = text:match("^(.-)%s*%(([^()]+)%)%s*$")
	if not name or name == "" then return verb, text, nil end
	return verb, name, tail
end
-- Just the quest's name from an accept or turn-in step. Other text is returned unchanged.
function ns.Long.Name(text)
	local verb, name = ns.Long.Split(text)
	return verb and name or text
end
-- A guide line's text for a row that already shows its ! or ? mark. `named` is the row's title in lowercase: a line
-- with the same name shows only the verb.
function ns.Long.Step(line, named)
	if line.done or line.manual or not (line.mark == "pickup" or line.mark == "turnin") then return line.text end
	local verb, name, tail = ns.Long.Split(line.text)
	if not verb then return line.text end
	local dim = tail and (" " .. Shy.UI.Wrap(Shy.UI.colors.dim, "(" .. tail .. ")")) or ""
	if named and name:lower() == named then return verb .. dim end
	return name .. dim
end

local REBUILD_YARDS = 60     -- rebuild after moving this far
-- These skip REBUILD_GAP.
local NOW_EVENTS = { QUEST_ACCEPTED = true, QUEST_TURNED_IN = true, QUEST_REMOVED = true, PLAYER_LEVEL_UP = true,
	PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_DEAD = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true,
	SUPER_TRACKING_CHANGED = true }
local BLOB_YARDS = 150       -- the same, while inside the area the first stop is for
local FIGHT_YARDS = 250      -- the same, in combat (a portal or a hearthstone)
local REBUILD_GAP = 2        -- seconds between rebuilds
ns.rebuildGap = REBUILD_GAP
local PULSE = 0.25           -- seconds
ns.terrainSettle = 3         -- seconds to collect SHY_TERRAIN before measuring again
local STANDING_EVERY = 10    -- seconds between checks of reputation and professions

local stale, staleLog = true, true
local journeyOnly = false    -- only a journey was worked out since the last build, so R.Rejourney is enough
local guideStale = true      -- the next build reads the guide again
local builtAt                -- when the last build began. nil skips REBUILD_GAP
local now = false            -- do the whole next build in one frame (ns.RefreshNow)
local staleStanding, standingAt = false, 0
local builtNorth, builtWest  -- where you were when the last build began
local listeners, listenerNames = {}, {}
-- Reasons for the next build. R.Same can tell whether a KEYED one really changed the route, so those builds may keep
-- it. Any other reason sets `loose`, which always builds everything.
local asked = { loose = true, KEYED = {
	QUEST_LOG_UPDATE = true, BAG_UPDATE_DELAYED = true, PLAYER_REGEN_ENABLED = true,
	ZONE_CHANGED = true, ZONE_CHANGED_INDOORS = true, ZONE_CHANGED_NEW_AREA = true, SUPER_TRACKING_CHANGED = true,
	["a fight began"] = true, ["a fight is over"] = true, ["walked on"] = true, ["onto or off the leading ground"] = true,
	["where you are came to be known"] = true, gold = true,
} }
function asked.Note(why)
	if not asked.KEYED[why] then asked.loose = true end
end

local toldBuilt = {}   -- the last build each listener was told about
-- Calls fn(true, changes) after a rebuild and fn(false, measured) on every other pulse.
--   changes   R.changes, or nil if fn missed a build: then redraw everything
--   measured  false: no distance changed
--   quiet     true: skip the pulses where nothing was measured
function ns.OnRoute(fn, quiet)
	listeners[#listeners + 1] = fn
	listeners.quiet = listeners.quiet or {}
	listeners.quiet[#listeners] = quiet or nil
	-- The calling file's name, for the task manager's timings.
	listenerNames[#listeners] = "redraw " .. ((debugstack(2, 1, 0) or ""):match("([%w_]+)%.lua") or #listeners)
end

local function Told(i, rebuilt, measured)
	local from = debugprofilestop()
	local changes = measured
	if rebuilt then
		changes = ns.Route.changes
		if not changes or toldBuilt[i] ~= changes.built - 1 then changes = nil end
		toldBuilt[i] = ns.Route.changes and ns.Route.changes.built
	end
	local ok, err = pcall(listeners[i], rebuilt, changes)
	if rebuilt then Shy.Clock(listenerNames[i]):Lap(debugprofilestop() - from) end
	if not ok then geterrorhandler()(err) end
end

-- Listeners hear about a new route in order, spread over frames so the redraws don't all land in one.
local SHARE = 3        -- ms per frame
local telling          -- index of the next listener to tell. nil when all are told
local teller = CreateFrame("Frame")
teller:Hide()
-- ns.Idle's jobs run out of combat, in frames that didn't build a route or tell a listener. `busy` is the GetTime()
-- of the last frame that did, `pulsed` the debugprofilestop() when this pulse began.
local idle = { jobs = {}, busy = -1, pulsed = 0 }
local idler = CreateFrame("Frame")
idler:Hide()
idler:SetScript("OnUpdate", Shy.Clocked("frame: ahead of a change", function()
	-- In an instance or the tram the jobs have no position to work from.
	if Shy.Way.Held() then return ns.Idle(nil) end
	if telling or idle.busy == GetTime() or InCombatLockdown() then return end
	local from = debugprofilestop()
	repeat
		local job = table.remove(idle.jobs, 1)
		if not job then break end
		local ok, err = pcall(job)
		if not ok then geterrorhandler()(err) end
	until debugprofilestop() - from >= SHARE
	idler:SetShown(#idle.jobs > 0)
end))
-- Queues work the next route will probably need (Route.lua). nil clears the queue.
function ns.Idle(job)
	if not job then
		wipe(idle.jobs)
		idler:Hide()
		return
	end
	idle.jobs[#idle.jobs + 1] = job
	idler:Show()
end

local function TellOn()
	local from = debugprofilestop()
	idle.busy = GetTime()
	repeat
		local i = telling
		telling = i < #listeners and i + 1 or nil
		Told(i, true)
	until not telling or debugprofilestop() - from >= SHARE
	teller:SetShown(telling ~= nil)
end
teller:SetScript("OnUpdate", Shy.Clocked("frame: a new route told", TellOn))

local function Tell(rebuilt, measured)
	if rebuilt then
		if #listeners == 0 then return end
		telling = 1
		-- If the build used up this frame, the redraws start in the next.
		if debugprofilestop() - idle.pulsed >= SHARE then
			idle.busy = GetTime()
			teller:Show()
		else
			TellOn()
		end
		return
	end
	local quiet = measured == false and listeners.quiet or nil
	-- Listeners still waiting for the new route are skipped.
	for i = 1, telling and telling - 1 or #listeners do
		if not (quiet and quiet[i]) then Told(i, false, measured) end
	end
end

local appliers = {}
-- fn runs at the end of ns.Apply, after a setting changed.
function ns.OnApply(fn)
	appliers[#appliers + 1] = fn
end

local staleWhy   -- the first reason for the next build, for the task manager
local function Asked(why)
	if not stale then staleWhy = why end
	asked.Note(why)
	if why ~= "a journey came to be known" then journeyOnly = false end
end

-- Every faction's standing and every skill's rank in one string, to compare with the last one.
function ns.StandingText()
	local parts = {}
	for index = 1, C_Reputation.GetNumFactions() or 0 do
		local data = C_Reputation.GetFactionDataByIndex(index)
		if data and data.factionID then parts[#parts + 1] = data.factionID .. "=" .. tostring(data.reaction) end
	end
	parts[#parts + 1] = "|"
	for index = 1, C_SkillInfo.GetNumSkillLines() or 0 do
		local info = C_SkillInfo.GetSkillLineInfo(index)
		if info and info.rank then parts[#parts + 1] = tostring(info.name) .. "=" .. info.rank end
	end
	return table.concat(parts, ",")
end

-- The file and line that called ns.Refresh. Only with Shy.ClockDetail on, because debugstack is slow.
local function Asker()
	if not Shy.ClockDetail() then return "?" end
	local line = debugstack(3, 1, 0)
	if issecretvalue(line) or not line then return "?" end
	local file, at = line:match("([%w_]+%.lua)[\"%]]*:(%d+)")
	return file and (file .. ":" .. at) or "?"
end

-- Rebuilds on the next pulse. `log`: read the quest log again too. `why`: see `asked` and staleWhy.
function ns.Refresh(log, why)
	if not (stale or staleWhy) then staleWhy = type(why) == "string" and why or Asker() end
	asked.Note(why)
	journeyOnly = false
	stale, guideStale = true, true
	if log then staleLog = true end
	-- `held` keeps the first stop first while you walk. This isn't a walk, so choose again.
	if ns.Route then ns.Route.held = nil end
	-- Clears whatever is cached by G.asked.
	if ns.Guide then ns.Guide.asked = (ns.Guide.asked or 0) + 1 end
end

-- Rebuilds the whole route in this frame, for something you clicked.
function ns.RefreshNow(why)
	ns.Refresh(nil, why)
	builtAt, now = nil, true
	ns.Pulse()
end

-- Like ns.Refresh, for changes the guide doesn't read (an aura).
function ns.RefreshRoute(why)
	if not (stale or staleWhy) then staleWhy = type(why) == "string" and why or Asker() end
	asked.Note(why)
	journeyOnly = false
	stale = true
end

-- Updates only the errands on the next pulse, not the guide or the stops.
local errandsStale = false   -- true, or "bags" if only the bags changed (R.bagsOnly)
function ns.RefreshErrands()
	errandsStale = true
end
function ns.RefreshBagErrands()
	if not errandsStale then errandsStale = "bags" end
end
-- Some errands need another addon, like selling with ShyBags.
Shy:On("SHY_SLEPT", function(a) if a ~= ns.T then ns.RefreshErrands() end end)
Shy:On("SHY_JOINED", ns.RefreshErrands)

local refits = {}   -- owner -> { run, crossed }
-- Returns an emptied list for an errand's prices, in copper. When your gold crosses one, the errands update
-- (Shy.MoneyEdges). `crossed` runs first, to clear a cache.
function ns.Weighed(owner, crossed)
	local entry = refits[owner]
	if not entry then
		entry = {}
		entry.run = function()
			if entry.crossed then entry.crossed() end
			ns.RefreshErrands()
		end
		refits[owner] = entry
	end
	entry.crossed = crossed
	return Shy.MoneyEdges("ShyQuest " .. owner, entry.run)
end

local logPending = false   -- QUEST_LOG_UPDATE came: read the log on the next pulse
-- Quests just accepted that the log doesn't list yet, by GetTime(). The log often fills in a frame after
-- QUEST_ACCEPTED, and a route built before that would still offer the quest. AWAIT: seconds before giving up.
local AWAIT, awaiting = 2, {}
local hold = false   -- don't build this pulse: an accepted quest isn't in the log yet
-- Returns whether an accepted quest is still missing from the log, and whether one just showed up.
local function AcceptWaiting()
	local now, waiting, arrived = GetTime(), false, false
	for id, at in pairs(awaiting) do
		if ns.Log.Has(id) then
			awaiting[id] = nil
			arrived = true
		elseif now - at >= AWAIT then
			awaiting[id] = nil
		else
			waiting = true
		end
	end
	return waiting, arrived
end

-- Whether you're on a flight, boat, zeppelin or the tram. The route starts from where it lands.
function ns.Carried()
	return UnitOnTaxi("player") or Shy.Way.Riding() ~= nil
end

-- Whether the maps leave out the trail to the next stop. Rides and escorts draw a separate line.
function ns.Trailless()
	return ns.Carried() or (ns.Escort ~= nil and ns.Escort.Walking() ~= nil)
end

function ns.Flying()
	return UnitOnTaxi("player") and true or false
end
ns.flightHeard = {}
-- fn runs when a flight takes off or lands.
function ns.OnFlight(fn)
	ns.flightHeard[#ns.flightHeard + 1] = fn
end

-- For changes to which quests are available.
function ns.RefreshOffers()
	ns.Log.ForgetOffers()
	ns.Refresh()
end

-- In combat the route isn't rebuilt or measured. Changes wait until combat ends, and the pulse frees memory instead.
-- Ghosts are the exception: they always get the way back to their body.
local tidied = false          -- Shy.Memory.Tidy ran this fight
local builtFighting = false   -- the route has been settled for this fight
local fightBuilt = false      -- it was built during the fight, so build again after it

-- Where and for which route (R.built) the stops were last measured. `next` is the stop a pass continues from.
local measured = {}
local marks = { {}, {} }    -- ground costs at the start and end of a build (Shy.Way.Mark)
local MEASURE_YARDS = 40    -- measure again after moving this far
local MEASURE_EACH = 3      -- stops per pulse: each one is a path lookup
-- Updates the first stops' distances over a few pulses. Returns true when a pass is done.
local function Remeasure(W, R)
	if Shy.Way.Held() then return false end
	if measured.next and measured.built ~= R.built then measured.next = nil end
	if not measured.next then
		if not ns.Carried() and W.north and measured.north and measured.built == R.built
			and W.Between(W.north, W.west, measured.north, measured.west) < MEASURE_YARDS then
			return false
		end
		measured.north, measured.west, measured.built, measured.next = W.north, W.west, R.built, 1
	end
	measured.R = R
	W.FromLanding(measured.slice)
	return measured.next == nil
end
-- Only this many stops from the top: the rest can't come to lead before the next build.
measured.FIRST = 4
function measured.slice()
	measured.next = measured.R.Measure(measured.next, MEASURE_EACH, measured.FIRST)
end

-- Returns whether a new subzone or going indoors affects the route (another map, or a guide that checks area names),
-- and whether it affects the errands (you came to or left your inn, for the hearthstone).
local within = {}
function within.Changed()
	local home = GetBindLocation()
	local atHome = home ~= nil and home ~= "" and (home == GetSubZoneText() or home == GetMinimapZoneText() or home == GetZoneText())
	local map = C_Map.GetBestMapForUnit("player")
	local route, errands = map ~= within.map or ns.Guide.readsArea == true, atHome ~= within.atHome
	within.atHome, within.map = atHome, map
	return route, errands
end

local function ReadLog()
	hold = false
	if not logPending and not next(awaiting) then return end
	logPending = false
	local L = ns.Log
	L.ReadPlayer()
	L.Scan()
	staleLog = false
	local waiting, arrived = AcceptWaiting()
	if waiting and not arrived then
		logPending, hold = true, true
		return
	end
	local kind = L.delta and L.delta.kind or "changed"
	if kind == "counts" and not arrived then
		-- An objective went up but isn't finished: only the quest window's count changes.
		if ns.Recount then ns.Recount() end
	elseif kind ~= "none" or arrived then
		-- An accepted quest that just showed up skips REBUILD_GAP, because the last build may have missed it.
		Asked("QUEST_LOG_UPDATE")
		stale, guideStale = true, true
		ns.Route.held = nil
		if arrived then builtAt = nil end
	end
end

-- Milliseconds per frame for a build. `urgent` is for something you just did.
local TURN = { ms = 3, urgent = 6 }
local job                    -- the current build. Pulse creates it
local builder = CreateFrame("Frame")

-- Updates the errands on the current route, over several frames if they take longer than a turn.
local refitJob
-- The current turn's state. Turn and the Do* functions below share it, so no turn has to create closures.
local turn = { start = 0, budget = 0, J = nil, over = nil, done = nil, same = nil }
local function TurnOver()
	return debugprofilestop() - turn.start >= turn.budget
end
local function RunRefit()
	if ns.Route.RefitStep(refitJob.state, refitJob.over) then
		ns.Route.RefitErrands(refitJob.state)
		refitJob.done = true
	end
end
local function RefitTurn(budget)
	local rj = refitJob
	if not rj then return false end
	local R, W = ns.Route, ns.World
	idle.busy = GetTime()
	turn.start = debugprofilestop()
	turn.budget = budget or ns.turnMs or TURN.ms
	rj.over = turn.budget ~= math.huge and TurnOver or nil
	rj.done = false
	R.bagsOnly = rj.bagsOnly
	local ok, err = pcall(W.Budgeted, RunRefit, rj.asked)
	R.bagsOnly = nil
	rj.asked = (rj.asked or 0) + (debugprofilestop() - turn.start)
	if not ok then
		refitJob = nil
		error(err, 0)
	end
	if not rj.done then return true end
	refitJob = nil
	if R.built ~= rj.was then Tell(true) end
	return false
end
local function Refit(W, R, bagsOnly)
	refitJob = { was = R.built, bagsOnly = bagsOnly or nil, state = R.RefitBegin(), asked = 0 }
	if RefitTurn() then builder.driver:Wake() end
end

-- Lets a long function stop partway and continue in the next turn.
--   ns.Turned(state, over, fn, ...)   runs fn(...) in a coroutine. Returns true and fn's results when it finishes, or
--                                     false if it paused. Call it again with the same state to continue: fn and its
--                                     arguments are only read the first time. Without `over` it runs to the end
--   ns.Pause(tag)                     called inside fn. Pauses if over() is true and `tag` is the job's state.tag
--   state.every                       check over() only at every so many pauses
-- Lua 5.1 can't yield across pcall, table.sort or gsub, so only call ns.Pause from plain loops.
do
	local turned = { over = false, co = false, tag = false, every = 1, count = 0, idle = {}, DONE = {} }
	function turned.Body(fn, a, b, c, d)
		while true do fn, a, b, c, d = coroutine.yield(turned.DONE, fn(a, b, c, d)) end
	end
	function ns.Pause(tag)
		local over = turned.over
		if not over or turned.tag ~= tag then return end
		local count = turned.count + 1
		if count < turned.every or not over() or coroutine.running() ~= turned.co then
			turned.count = count
			return
		end
		turned.count = 0
		coroutine.yield()
	end
	function ns.Turned(state, over, fn, a, b, c, d)
		local co = state.co
		if not co then
			if not over then return true, fn(a, b, c, d) end
			co = table.remove(turned.idle) or coroutine.create(turned.Body)
			state.co = co
		else
			fn = nil
		end
		local wasOver, wasCo, wasTag, wasEvery, wasCount = turned.over, turned.co, turned.tag, turned.every, turned.count
		turned.over, turned.co, turned.tag, turned.every, turned.count = over or false, co, state.tag, state.every or 1, 0
		local ok, mark, r1, r2, r3, r4 = coroutine.resume(co, fn, a, b, c, d)
		turned.over, turned.co, turned.tag, turned.every, turned.count = wasOver, wasCo, wasTag, wasEvery, wasCount
		if not ok then
			state.co = nil
			error(mark, 0)
		end
		if mark ~= turned.DONE then return false end
		state.co = nil
		if #turned.idle < 4 then turned.idle[#turned.idle + 1] = co end
		return true, r1, r2, r3, r4
	end
end

-- Building in turns
--
-- STEP has the steps in order: the guide, what to put off (Choice.lua), each quest's goal (R.Prepare), then the route.
-- All of it is worked out from where the build began (W.From). Between turns the old route is still in use, so the
-- build keeps a copy of the guide's live steps (G.Take). Whatever changes meanwhile goes into the next build.
-- ns.turnMs overrides TURN: 0 stops after every step, math.huge never stops.

-- The R.built and R.forgotten for which Choice.lua last changed nothing. While both match and R.Same is true, that
-- step is skipped.
local chosen = { built = false, forgotten = false }

-- On a flight ShyWay knows, the route is built once from where it lands. Then the pulse stops until SHY_FLIGHT, the
-- game giving you back control, or a click (ns.RefreshNow).
--   built    the route for this flight is done
--   ticker   the pulse's timer, nil while it's stopped
--   run      the pulse's function
--   pulse    the same, for whenever the guide isn't held
--   carried  whether you were on a ride at the last build
-- The pulse also stops while the addon is turned off:
--   cleared  the last build finished with everything turned off, so nothing is left on screen
local aloft = { built = false, ticker = nil, run = nil, cleared = false }
function aloft.Flying()
	local flight = Shy.Way.Flight
	return flight ~= nil and flight.Now ~= nil and flight.Now() ~= nil and UnitOnTaxi("player") and true or false
end
function aloft.Rest()
	if aloft.ticker then
		aloft.ticker:Cancel()
		aloft.ticker = nil
	end
end
function aloft.Wake()
	if not aloft.ticker and aloft.run then aloft.ticker = C_Timer.NewTicker(PULSE, aloft.run) end
end
-- The pulse while the addon is turned off. It still reads the quest log after a change, because ShyBags keeps asking
-- which items your quests need. Then it stops until the next quest log event.
function aloft.Asleep()
	logPending = logPending or staleLog
	ReadLog()
	if not (logPending or next(awaiting)) then aloft.Rest() end
end
-- For tests.
function ns.PulseResting()
	return aloft.run ~= nil and aloft.ticker == nil
end

-- Finishes a build: tells the listeners and records its timings.
local function Built(J)
	refitJob = nil
	local R = ns.Route
	R.Prepare(nil)
	-- With J.held, Choice.lua doesn't weigh anything, so its answer isn't worth keeping.
	if J.unasked or (J.decided and not J.chose and not J.held) then
		chosen.built, chosen.forgotten = R.built, R.forgotten
	else
		chosen.built = false
	end
	-- A setting changed: redraw everything, even if the stops are the same.
	if ns.applied then
		ns.applied = nil
		if R.changes then R.changes.same, R.changes.whole = false, true end
	end
	-- The same after a ride: the pins around you are still the ones from where it started.
	local carried = ns.Carried() and true or false
	if aloft.carried and not carried and R.changes then R.changes.same, R.changes.whole = false, true end
	aloft.carried = carried
	if not J.kept then Tell(true) end
	if J.origin and J.origin.aloft and aloft.Flying() then aloft.built = true end
	if T.asleep and not stale then aloft.cleared = true end
	Shy.Clock("rebuild, in all"):Lap(J.work)
	Shy.Clock("rebuild: read the log"):Lap(J.read - J.from)
	Shy.Clock("rebuild: the guide"):Lap(J.guideMs)
	Shy.Clock("rebuild: the route"):Lap(J.routeMs)
	-- A slow turn is logged with what the ground lookups cost: they can overrun a turn, because the time is only
	-- checked between them.
	if J.longest >= Shy.HITCH.item then
		local before, after = marks[1], Shy.Way.Mark(marks[2])
		local made = R.changes
		Shy.Spike("rebuilt for: " .. (J.why or "?"), J.longest, ("%d turns, %.1f ms in all; log %.1f, guide %.1f, route %.1f ms; ground: %d tiles read, %d texts unpacked, floors %.1f ms, longest step %.1f ms; stops: %d came, %d went, %d changed%s%s"):format(
			J.turns, J.work, J.read - J.from, J.guideMs, J.routeMs, after.tiles - before.tiles, after.inflates - before.inflates,
			after.floorMs - before.floorMs, after.step, #made.added, #made.removed, #made.changed, made.moved and ", order moved" or "",
			made.why and (", first change " .. made.why) or ""))
	end
end

-- These run inside W.From or W.Budgeted. They read `turn` instead of taking arguments, so a turn makes no closures.
local function DoChoiceSame()
	turn.J.weighed = ns.Route.Same(turn.J)
end
local function DoPrepare()
	turn.done = ns.Route.Prepare(turn.over)
end
local function DoGoals()
	local J = turn.J
	if J.weighed == nil or J.fresh then
		if J.weighed == nil then J.weighed = ns.Route.Same(J) end
		J.fresh = nil
		turn.same = J.weighed and not (J.loose or J.chose or ns.applied)
		if turn.same then return end
	end
	ns.World.Budgeted(DoPrepare, J.asked)
end
local function DoProbeRun()
	turn.done = ns.Route.Probe(turn.J.assembly, turn.over)
end
local function DoProbe()
	ns.World.Budgeted(DoProbeRun, turn.J.asked)
end
local function DoRouteRun()
	turn.done = ns.Route.Assemble(turn.J.assembly, turn.over)
end
local function DoRoute()
	ns.World.Budgeted(DoRouteRun, turn.J.asked)
end
local function DoPublishRun()
	local R, A = ns.Route, turn.J.assembly
	;(A.rides and R.Rejourney or R.Build)(A)
end
local function DoPublish()
	ns.World.Budgeted(DoPublishRun, turn.J.asked)
end

-- Each step returns the name of the next one, or the same name to continue next turn. An error ends the build and
-- keeps the old route.
local STEP = {}
function STEP.guide(J, Over)
	if J.askGuide and ns.Guide.Refresh(not J.whole and Over or nil) == false then return "guide" end
	return "choice"
end
function STEP.choice(J, Over)
	local R = ns.Route
	if ns.Choice and not J.decided and J.weighed == nil and not (J.loose or ns.applied) and chosen.built == R.built
		and chosen.forgotten == R.forgotten and not ns.Choice.Pending() then
		turn.J = J
		ns.World.From(J.origin, DoChoiceSame)
		J.fresh = true
		if J.weighed then J.decided, J.unasked = true, true end
	end
	if ns.Choice and not J.decided then
		chosen.built = false
		J.deciding = J.deciding or {}
		local changed = ns.Choice.Decide(J.held, not J.whole and Over or nil, J.deciding)
		if changed == nil and J.deciding.me then return "choice" end
		J.decided = true
		if changed then
			J.rides, J.again, J.chose = false, true, true
			if not J.whole and Over() then return "choice" end
		end
	end
	if J.again and ns.Guide.Refresh(not J.whole and Over or nil) == false then return "choice" end
	J.again = nil
	return J.rides and "route" or "goals"
end
function STEP.goals(J, Over)
	turn.J, turn.over, turn.done, turn.same = J, Over, false, false
	ns.World.From(J.origin, DoGoals)
	if turn.same then return "probe" end
	return turn.done and "route" or "goals"
end
-- Nothing the stops depend on changed. If the errands haven't either, the route is kept, else it's built after all.
function STEP.probe(J, Over)
	local R = ns.Route
	J.assembly = J.assembly or R.Assembly()
	turn.J, turn.over, turn.done = J, not J.whole and Over or nil, false
	ns.World.From(J.origin, DoProbe)
	if not turn.done then return "probe" end
	if R.Kept(J.assembly) then
		J.kept = true
		return "done"
	end
	J.assembly = nil
	return "goals"
end
function STEP.route(J, Over)
	local R = ns.Route
	J.assembly = J.assembly or R.Assembly(J.rides)
	turn.J, turn.over, turn.done = J, not J.whole and Over or nil, false
	ns.World.From(J.origin, DoRoute)
	return turn.done and "publish" or "route"
end
function STEP.publish(J)
	turn.J = J
	ns.World.From(J.origin, DoPublish)
	return "done"
end

-- Runs one turn of the current build. Returns true if there's more to do. `budget` is in milliseconds.
local function Turn(budget)
	local J = job
	if not J then
		if refitJob then return RefitTurn(budget) end
		return false
	end
	local G, R, L = ns.Guide, ns.Route, ns.Log
	local start = debugprofilestop()
	idle.busy = GetTime()
	budget = budget or ns.turnMs or (J.urgent and TURN.urgent or TURN.ms)
	turn.start, turn.budget = start, budget
	J.whole = budget == math.huge
	G.Take(J.stood)
	if not J.guide then
		J.guide = G.Take({})
		J.guide.walkLists = nil
	end
	G.Put(J.guide)
	G.held = true
	local reuse, held = R.reuse, R.held
	R.reuse, R.held, R.making = J.reuse, J.held, (R.built or 0) + 1
	if L.Building then L.Building(true) end
	local ok, err
	repeat
		local phase, from = J.phase, debugprofilestop()
		ok, err = pcall(STEP[phase], J, TurnOver)
		local spent = debugprofilestop() - from
		if phase == "goals" or phase == "probe" or phase == "route" or phase == "publish" then
			J.asked, J.routeMs = J.asked + spent, J.routeMs + spent
		else
			J.guideMs = J.guideMs + spent
		end
		if ok and err == phase and not TurnOver() then ok, err = false, "route build: no progress at " .. tostring(phase) end
		if ok then J.phase = err end
	until not ok or J.phase == "done" or TurnOver()
	if L.Building then L.Building(false) end
	R.reuse, R.held, R.making = reuse, held, nil
	local spent = debugprofilestop() - start
	J.work, J.turns, J.longest = J.work + spent, J.turns + 1, math.max(J.longest, spent)
	if not ok then
		G.Put(J.stood)
		G.held, G.owed = nil, nil
		R.Prepare(nil)
		job = nil
		geterrorhandler()(err)
		return false
	end
	if J.phase ~= "done" then
		J.guide = G.Take(J.guide or {})
		G.Put(J.stood)
		G.held = nil
		return true
	end
	job = nil
	G.Put(nil, true)
	Built(J)
	return false
end
ns.BuildTurn = Turn   -- always called through ns, so tests can wrap it
builder.driver = Shy.Driver(builder, "frame: the route built in turns", function() return ns.BuildTurn() end)

-- Starts a build. `at`: finish it in this frame.
local function Begin(J, at)
	refitJob = nil
	job = J
	ns.Route.Prepare(nil)
	Shy.Way.Mark(marks[1])
	if ns.BuildTurn(at and math.huge or nil) then builder.driver:Wake() end
end
-- Cancels the current build.
local function Drop()
	refitJob = nil
	if not job then return end
	job = nil
	ns.Guide.held, ns.Guide.owed = nil, nil
	ns.Route.Prepare(nil)
end
-- For tests: whether a build is running, its step, and whether it's urgent.
function ns.Building()
	if job then
		local A = job.phase == "route" and job.assembly
		return true, job.phase .. (A and (" " .. A.stage .. (A.sub and ("." .. A.sub) or "")) or ""), job.urgent or false
	end
	if refitJob then return true, "errands", false end
	return false
end

local function Pulse()
	if T.asleep and aloft.cleared then return aloft.Asleep() end
	local W, L, R = ns.World, ns.Log, ns.Route
	-- On a flight, stop once the route from the landing is built, or if the landing isn't known.
	if not now and not job then
		if not aloft.Flying() then
			aloft.built = false
		elseif aloft.built or not Shy.Way.Landing() then
			aloft.Rest()
			return
		end
	end
	idle.pulsed = debugprofilestop()
	local known = W.Update()
	R.Moved(ns.Carried(), known and W.north or nil, known and W.west or nil)
	local fighting = InCombatLockdown() and not UnitIsDeadOrGhost("player")
	local carried = known and builtNorth and W.Between(W.north, W.west, builtNorth, builtWest) > FIGHT_YARDS
	if fighting and builtFighting and not carried then
		ReadLog()
		if Shy.Memory then
			local from = debugprofilestop()
			if not tidied then
				tidied = true
				Shy.Memory.Tidy()
			end
			-- Small steps of garbage collection, so it doesn't all come at once after the fight.
			Shy.Memory.Step()
			Shy.Clock("pulse: tidied in a fight"):Lap(debugprofilestop() - from)
		end
		return
	end
	tidied = false
	-- Combat just started or ended. By itself that only affects errands, so a full build would be a wasted hitch.
	if fighting ~= builtFighting then
		local matters = (fighting and R.FightMatters()) or (not fighting and fightBuilt)
		if not stale and matters then
			builtFighting, fightBuilt = fighting, fighting
			errandsStale = false
			Refit(W, R)
			if fighting then return end
		elseif stale then
			stale, builtAt = true, nil
			Asked(fighting and "a fight began" or "a fight is over")
		else
			builtFighting = fighting
			if fighting then return end
		end
	end
	ns.Guide.Watch()
	if known and builtNorth and not stale then
		-- Walking around inside the area you're working in shouldn't reorder the route.
		local yards = (R.OnLead() or (ns.Ground and ns.Ground.Standing(true))) and BLOB_YARDS or REBUILD_YARDS
		if not ns.Carried() and W.Between(W.north, W.west, builtNorth, builtWest) > yards then
			-- `held`: the first stop stays first unless another is clearly better. Otherwise two close ones would
			-- keep swapping while you walk.
			Asked("walked on")
			stale = true
			R.held = true
		end
		-- Or you walked into or out of the first stop's area. Only checked again when you or the route changed.
		if not stale and (W.north ~= turn.wNorth or W.west ~= turn.wWest or R.built ~= turn.wBuilt) then
			turn.wNorth, turn.wWest, turn.wBuilt = W.north, W.west, R.built
			if R.Wandered() then
				Asked("onto or off the leading ground")
				stale, guideStale = true, true
			end
		end
	elseif known ~= (builtNorth ~= nil) then
		Asked("where you are came to be known")
		stale, guideStale = true, true
	end
	-- Reputation changes with every kill, but only a new standing or skill rank matters.
	if staleStanding and GetTime() - standingAt >= STANDING_EVERY then
		staleStanding, standingAt = false, GetTime()
		local now = ns.StandingText()
		if now ~= ns.standingWas then
			ns.standingWas = now
			L.ForgetOffers()
			Asked("standing changed")
			stale, guideStale = true, true
		end
	end
	ReadLog()
	if hold then return end
	if now and job and stale then Drop() end
	if errandsStale and not stale then
		local bagsOnly = errandsStale == "bags"
		errandsStale = false
		Refit(W, R, bagsOnly)
	elseif stale and job then
		-- Wait for the current build to finish.
		Tell(false, Remeasure(W, R))
	elseif stale and builtAt and GetTime() - builtAt < ns.rebuildGap then
		-- Wait, so changes that come together share one build.
		Tell(false, Remeasure(W, R))
	elseif stale then
		errandsStale = false
		local urgent, at = builtAt == nil, now
		now = false
		builtAt = GetTime()
		builtFighting, fightBuilt = fighting, fighting
		local askGuide = guideStale
		guideStale = false
		local why = staleWhy
		Shy.Clock("rebuilt for: " .. (why or "?")):Lap(0)
		staleWhy = nil
		-- Quest progress near the last build: the other quests' stops can be reused.
		local reuse = (why == "QUEST_LOG_UPDATE" or why == "BAG_UPDATE_DELAYED")
			and not (builtNorth and known and W.Between(W.north, W.west, builtNorth, builtWest) >= REBUILD_YARDS)
		local from = debugprofilestop()
		if staleLog then
			L.ReadPlayer()
			L.Scan()
			staleLog = false
		end
		local read = debugprofilestop()
		-- Only the flights and boats need working out again (R.Rejourney).
		local rides = journeyOnly and not askGuide and known and builtNorth ~= nil
			and W.Between(W.north, W.west, builtNorth, builtWest) < REBUILD_YARDS
		journeyOnly = false
		stale = false
		builtNorth, builtWest = known and W.north or nil, known and W.west or nil
		-- phase is the current STEP. stood is the guide's copy for the old route. The last line is timings, in ms
		-- except `turns`.
		local J = { phase = "guide", askGuide = askGuide, rides = rides, why = why, reuse = reuse, held = R.held,
			urgent = urgent, origin = W.Origin(), stood = {}, from = from, read = read, loose = asked.loose or at,
			work = 0, turns = 0, longest = 0, asked = 0, guideMs = 0, routeMs = 0 }
		asked.loose = false
		R.reuse, R.held = nil, nil
		Begin(J, at)
	else
		Tell(false, Remeasure(W, R))
	end
end
ns.Pulse = Pulse

-- Held work and set routes
--
-- Shy.Work can hold the guide. The route then stays as it is, whatever happens. Events still note what changed, and the
-- first build after the hold reads it all at once, so many level-ups in a hold cost one build.
--   on     the guide is held
--   stop   the stop of a route set with Shy.Work.SetRoute. It's the only one in R.stops while it's set
--   stops, offered   R.stops and R.offered from before that
--   was    ns.Pulse from before the hold
local halt = { on = false }
-- The pulse while the guide is held: only where you are, and the distances.
function halt.Pulse()
	local W, R = ns.World, ns.Route
	idle.pulsed = debugprofilestop()
	local known = W.Update()
	if not halt.stop then
		Tell(false, Remeasure(W, R))
		return
	end
	halt.stop.yards = known and halt.stop.continent == W.continent and Shy.Work.RouteLeft(W.north, W.west) or nil
	Tell(false, true)
end
halt.run = Shy.Clocked("pulse: the guide is held", halt.Pulse)
function halt.Swap(on)
	if on then
		halt.was = halt.was or ns.Pulse
		ns.Pulse = halt.Pulse
	elseif halt.was then
		ns.Pulse, halt.was = halt.was, nil
	end
	if not aloft.pulse then return end   -- not logged in yet
	aloft.Rest()
	aloft.run = on and halt.run or aloft.pulse
	aloft.Wake()
end
function halt.Hold(on, fresh)
	halt.on = on
	halt.Swap(on)
	if on then return end
	now = false   -- a click during the hold doesn't need its build in one frame anymore
	if fresh then
		Drop()
		ns.Refresh(true, "held work goes on")
	end
end
function halt.Busy()
	if job then return "the next route" end
	-- In combat, on a flight and while the addon is off, builds wait for longer than anyone should.
	if T.asleep or not aloft.ticker or InCombatLockdown() then return nil end
	if stale or errandsStale or logPending or refitJob then return "a change to the route" end
	if ns.Route.journeysOpen and not Shy.Way.Held() then return "a journey" end
	return nil
end
function halt.Show(route)
	local R = ns.Route
	if not aloft.pulse then return end
	local was = R.stops
	if route then
		if not halt.stop then halt.stops, halt.offered = R.stops, R.offered end
		halt.stop = ns.StagedStop(route)
		R.stops, R.offered = { halt.stop }, {}
	elseif halt.stop then
		R.stops, R.offered = halt.stops, halt.offered
		halt.stop, halt.stops, halt.offered = nil, nil, nil
	else
		return
	end
	R.built = (R.built or 0) + 1
	R.changes = { built = R.built, added = R.stops, removed = was, changed = {}, moved = true, same = false, whole = true }
	Tell(true)
	if halt.stop then halt.Pulse() end
end
-- Holds and routes from before login.
function halt.Login()
	if halt.on then halt.Swap(true) end
	local route = Shy.Work and Shy.Work.Route()
	if route then halt.Show(route) end
end
if Shy.Work then
	Shy.Work.Kind("guide", { hold = halt.Hold, busy = halt.Busy, show = halt.Show, lead = function() return ns.StagedLead() end })
	Shy.Work.Driver("guide", builder.driver, "the next route")
	-- A set route is redrawn while the guide is held, so this counts as painting.
	Shy.Work.Kind("paint", { busy = function() return telling and "the route's redraws" or nil end })
	-- These only prepare for later, and they wait in combat.
	Shy.Work.Frame("ahead", idler, function() return not InCombatLockdown() and "the guide's next stops" or nil end)
end

-- Login and events

-- These read the quest log again.
local LOG_EVENTS = {
	"QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
	"PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD",
}
-- These change which quests are available without changing the quest log.
local STANDING_EVENTS = { UPDATE_FACTION = true, SKILL_LINES_CHANGED = true }
-- Don't add QUEST_WATCH_LIST_CHANGED. The tracker reorders the watch list after each build, so it would loop.
local OTHER_EVENTS = {
	"ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS",
	"SUPER_TRACKING_CHANGED", "QUEST_POI_UPDATE", "BAG_UPDATE_DELAYED",
	"PLAYER_REGEN_ENABLED",
	"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
	"MINIMAP_UPDATE_TRACKING",   -- low-level quests may be shown or hidden there
}

function T:OnLoad()
	ShyQuestCharDB = ShyQuestCharDB or {}
	ns.char = ShyQuestCharDB
	self:Once("window", function(db)
		if type(db.card) == "table" then db.card.shown = true end
	end)
	-- Schema 2 saves guide progress by step ID. Older progress is dropped: it's worked out again from your quests.
	if type(ns.char.schema) ~= "number" or ns.char.schema < 2 then
		ns.char.guide, ns.char.guides = nil, nil
	end
	ns.char.schema = 2
	ns.char.hidden = ns.char.hidden or {}    -- quests you hid
	ns.char.zones = ns.char.zones or {}      -- by map: true if the zone's other quests join the guide's (R.Extras)
	ns.char.kept = ns.char.kept or {}        -- quests outside the guide you chose to keep
	ns.char.unoffered = ns.char.unoffered or {}   -- quests a quest giver didn't offer, by NPC (Log.lua)
	ns.char.dropped = ns.char.dropped or {}  -- quests you abandoned (L.Left)
	ns.char.had = ns.char.had or {}          -- quest items that have been in your bags (L.Had)
	-- Old names of saved settings. guide.flights and giver.on only ever held the old default, so they're dropped.
	if ns.char.guideFull == nil and ns.char.guideOpen ~= nil then ns.char.guideFull = ns.char.guideOpen end
	ns.char.guideOpen = nil
	self.db.guide.flights = nil
	self.db.giver.on = nil
	-- One setting controls both.
	self.db.hover.objects = self.db.hover.units
	-- Turns off the game's quest markers on the map, in the quest log and in the tracker. Ours replace them.
	Shy.Hold("questPOI", "0")
	ns.FriendPlates()
end

-- Quest nameplate marks need friendly NPC nameplates, which the game leaves off. They still go off when you turn off
-- all nameplates with the game's key.
function ns.FriendPlates()
	local value
	if T.db.plates.on then value = Shy.PlatesShown() and "1" or "0" end
	Shy.Hold("nameplateShowFriendlyNpcs", value)
end
Shy:On("SHY_PLATES_SHOWN", function()
	if T.db and not T.asleep then ns.FriendPlates() end
end)

function T:OnLogin()
	ns.wasLevelling = ns.Levelling()
	ns.Guide.Setup()
	ns.XP.Setup()
	ns.SetupCard()
	ns.SetupTracker()
	ns.SetupPins()
	-- Choices made in setup before this addon loaded. HasGuide needs Guide.Setup first.
	local style = Shy.Pended("quests")
	if style then
		self.db.card.shown = true
		self:SetQuestStyle((style == "guide" and not self:HasGuide()) and "zone" or style)
	end
	-- The simple tracker instead of the quest window.
	if Shy.Pended("objectives") then
		Shy.Settings.Batch(function()
			Shy.Settings.Change("Quest", "card.shown", false)
			Shy.Settings.Change("Quest", "look.on", true)
		end)
	end

	local events = CreateFrame("Frame")
	for _, event in ipairs(LOG_EVENTS) do events:RegisterEvent(event) end
	for _, event in ipairs(OTHER_EVENTS) do events:RegisterEvent(event) end
	Shy.Entered(events)
	for event in pairs(STANDING_EVENTS) do events:RegisterEvent(event) end
	local isLog = {}
	for _, event in ipairs(LOG_EVENTS) do isLog[event] = true end
	-- The bags changed in combat. They're read once when it ends, because a hunter's ammo changes them every shot.
	local bagsInFight = false
	events:SetScript("OnEvent", function(_, event, ...)
		if T.asleep and isLog[event] then aloft.Wake() end
		if event == "PLAYER_REGEN_ENABLED" then
			if not bagsInFight then return end
			bagsInFight, event = false, "BAG_UPDATE_DELAYED"
		end
		ns.Route.Heard(event, ...)
		if NOW_EVENTS[event] then
			builtAt = nil
			-- Finish the current build faster, so the next one can start.
			if job then job.urgent = true end
		end
		if event == "PLAYER_LEVEL_UP" then
			-- Leveling help ends at max level. UnitLevel still returns the old level during this event.
			C_Timer.After(0, function()
				if ns.Levelling() ~= ns.wasLevelling then ns.Apply() end
			end)
		end
		if event == "QUEST_TURNED_IN" then
			ns.Log.Left((...), true)
			ns.Log.ForgetOffers()
		elseif event == "QUEST_REMOVED" then
			ns.Log.Left((...), false)
		elseif event == "QUEST_ACCEPTED" then
			local id = ...
			ns.Log.Taken(id)
			awaiting[id] = GetTime()
		elseif event == "QUEST_LOG_UPDATE" then
			-- This often fires with nothing changed, so ReadLog checks on the next pulse.
			logPending = true
			return
		elseif event == "BAG_UPDATE_DELAYED" then
			if InCombatLockdown() then
				bagsInFight = true
				return
			end
			-- Nothing a quest or the guide needs: only the errands can change.
			if not ns.Log.BagsChanged() then
				ns.RefreshBagErrands()
				return
			end
		elseif event == "PLAYER_ENTERING_WORLD" then
			-- The log refills after a loading screen. That isn't progress.
			ns.Log.Hush()
			ns.Log.BagsChanged()
			ns.NoteDoor()
			within.Changed()
		elseif event == "ZONE_CHANGED_NEW_AREA" then
			within.Changed()
		elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
			local route, errands = within.Changed()
			if not route then
				if errands then ns.RefreshErrands() end
				return
			end
		elseif STANDING_EVENTS[event] then
			staleStanding = true
			return
		elseif event == "MINIMAP_UPDATE_TRACKING" then
			-- Also fires for herbs, ore and the rest.
			if not ns.Log.GrayChanged() then return end
		elseif event == "QUEST_POI_UPDATE" then
			-- New quest areas. The maps have to redraw even if the stops are the same (Ground.AreasSent).
			ns.applied = true
		end
		Asked(event)
		ns.Refresh(isLog[event], event)
	end)
	aloft.pulse = Shy.Clocked("pulse: each quarter second", Pulse)
	aloft.run = aloft.pulse
	aloft.Wake()
	halt.Login()
	-- ShyWay and the game both report flights. Heard passes on only a takeoff or landing, once.
	local up = ns.Flying()
	local lastFlying, lastFlightTo, flightPending = up, false, false
	local function Heard()
		if ns.Flying() == up then return end
		up = not up
		for _, fn in ipairs(ns.flightHeard) do
			local ok, err = pcall(fn)
			if not ok then geterrorhandler()(err) end
		end
	end
	local function FlushFlight()
		flightPending = false
		Heard()
	end
	local function DeferHeard()
		if flightPending then return end
		flightPending = true
		C_Timer.After(0, FlushFlight)
	end
	-- Also fires when you ask to land early, which changes `to`.
	Shy:On("SHY_FLIGHT", function(flight)
		local flyingNow = ns.Flying()
		local to = flight and (flight.to or true) or false
		if flyingNow == lastFlying and to == lastFlightTo then return end
		lastFlying, lastFlightTo = flyingNow, to
		aloft.built = false
		ns.Refresh(nil, "a flight took off or landed")
		aloft.Wake()
		DeferHeard()
	end)
	Shy:On("SHY_SLEPT", aloft.Wake)
	local control = CreateFrame("Frame")
	control:RegisterEvent("PLAYER_CONTROL_GAINED")
	control:RegisterEvent("PLAYER_CONTROL_LOST")
	control:SetScript("OnEvent", Shy.Clocked("flight: control taken or given back", function()
		aloft.Wake()
		DeferHeard()
	end))
	-- The guide's text has the theme's colors in it.
	Shy:On("SHY_THEME", function()
		if ns.Route and ns.Route.Recolor and ns.Route.Recolor() then Tell(true) end
	end)
	-- SHY_TERRAIN: a path that was being worked out is ready. They come about a second apart, so they're collected for
	-- terrainSettle seconds. The stops are measured again but keep their order.
	local settling = false
	local function Settled()
		settling = false
		measured.north, measured.next = nil, nil
		ns.JourneyKnown()
	end
	Shy:On("SHY_TERRAIN", function()
		if settling then return end
		settling = true
		C_Timer.After(ns.terrainSettle, Settled)
	end)
end

-- Rebuilds if the route has a journey that wasn't worked out yet (R.journeysOpen). Shy.Way.Journey calls this too,
-- so a flight shows without waiting for terrainSettle.
function ns.JourneyKnown()
	if ns.Route.journeysOpen and not stale then
		Asked("a journey came to be known")
		stale, journeyOnly = true, true
		ns.Route.held = true
	end
end

-- An error in one part doesn't stop the others.
local function ApplyPart(fn)
	if not fn then return end
	local ok, err = pcall(fn)
	if not ok then geterrorhandler()(err) end
end

-- Applies every setting: rebuilds the route and redraws.
function ns.Apply()
	Shy:Fire("SHY_SWITCH", "shyquest")   -- for Edit Mode, which shows the quest window as on or off
	ns.wasLevelling = ns.Levelling()
	builtAt = nil   -- no waiting for REBUILD_GAP
	ns.applied = true   -- redraw even if the route comes out the same
	aloft.cleared = false
	aloft.Wake()
	ns.Log.ForgetOffers()
	ns.Zones.Forget()
	ns.Guide.Forget()
	ns.Refresh()
	ApplyPart(ns.XP.Apply)
	ApplyPart(ns.ApplyCard)
	ApplyPart(ns.ApplyTracker)
	ApplyPart(ns.ApplyLook)
	ApplyPart(ns.ApplyPins)
	for _, fn in ipairs(appliers) do ApplyPart(fn) end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Functions for other addons. Positions are x, y from 0 to 1 on the map unless noted. Many return nil until the
-- player has logged in.

-- Turning the addon off without a reload. The arrow is saved per character, so `rest` can't cover it.
function T:OnSleep()
	local char = ns.char
	self.arrowWas = char and { on = char.arrow, off = char.arrowOff } or nil
	if self:WaypointArrow() then self:SetWaypointArrow(false) end
	Shy.Hold("nameplateShowFriendlyNpcs", nil)
	Shy.Hold("questPOI", nil)
	-- ShyMaps can't close our quest list anymore once this addon is off.
	self:QuestListFollow(false)
	-- One more build even if no setting changed. The pulse stops after it.
	aloft.cleared = false
	ns.Refresh(nil, "turned off")
end

function T:OnWake()
	local was, char = self.arrowWas, ns.char
	self.arrowWas = nil
	aloft.cleared = false
	ns.Refresh(true, "turned on")
	aloft.Wake()
	if was and char then
		char.arrow, char.arrowOff = was.on, was.off
		if self:WaypointArrow() and ns.Apply then ns.Apply() end
	end
	Shy.Hold("questPOI", "0")
	ns.FriendPlates()
	local maps = Shy.addons.Maps
	if maps and maps.WindowShown and maps:WindowShown() then self:QuestListFollow(true) end
end

-- The arrow on screen that points to your next stop (Arrow.lua). Saved per character.
function T:WaypointArrow()
	return ns.Arrow ~= nil and ns.Arrow.Following()
end

function T:SetWaypointArrow(on)
	local arrow = ns.Arrow
	on = on and true or false
	if not (arrow and ns.char) or arrow.Following() == on then return end
	arrow.Follow(on)
end

-- A picture of the arrow for a picker: a frame with :Set(on). `widest` is the most width its text may use.
function T:ArrowSample(parent, widest)
	local arrow = ns.Arrow
	return arrow and arrow.Sample and arrow.Sample(parent, widest) or nil
end

local MAP_SHARE = 10000     -- inside ShyQuest a map is 10000 wide, not 1
-- Puts a place first on your route. `shared` = { by = name, class = token } for one another player sent you: the route
-- shows their name, the trail their class color. Returns false if the map can't take a waypoint. The game's
-- waypoint isn't set, because its pin would cover what's there and take its clicks.
function T:Go(map, x, y, title, shared)
	local plan = ns.Plan
	if not (plan and ns.char and map and C_Map.CanSetUserWaypointOnMap(map)) then return false end
	plan.Go({ map = map, x = x * MAP_SHARE, y = y * MAP_SHARE, title = title, from = "way",
		by = shared and shared.by, class = shared and shared.class })
	return true
end

-- Adds a stop from another addon ahead of the rest of the route, and returns its ID (Plan.lua).
--   place    { map, x, y, title, owner, ink, caption, line }
--   owner    each owner has one stop: a new one replaces it
--   ink      a key of Shy.Theme.SIGN, the color of its row, trail and arrow
--   caption  the text over it, before "· 1 OF 2"
--   line     the text under its title
-- Fires SHY_ROUTE_LEFT (id, owner, why) when the stop goes: "reached", "back", "removed" or "replaced".
function T:Lead(place)
	local plan = ns.Plan
	if not (plan and ns.char and place and place.owner and place.map and place.x and place.y) then return nil end
	return plan.Lead({ map = place.map, x = place.x * MAP_SHARE, y = place.y * MAP_SHARE, title = place.title,
		owner = place.owner, ink = place.ink, caption = place.caption, line = place.line })
end

function T:LetGo(id)
	if not (ns.Plan and ns.char and id) then return false end
	return ns.Plan.LetGo(id, "removed")
end

-- Returns the stop added under the name `owner` as id, place, or nil. It's kept over a reload.
function T:Led(owner)
	local stop = ns.Plan and ns.char and ns.Plan.Led(owner)
	if not stop then return nil end
	return stop.id, { map = stop.map, x = stop.x / MAP_SHARE, y = stop.y / MAP_SHARE, title = stop.title, owner = stop.owner,
		ink = stop.ink, caption = stop.caption, line = stop.line }
end

-- A tour is one stop that visits several places on a map in order, to look for a rare (Plan.lua). Getting near a place
-- moves on to the next. There's one tour at a time.
--   T:Tour(map, places, title, opts)   places = { x, y, x, y, ... }. opts.npc is the creature, opts.walks true if the
--                                      places follow its path. False if the map can't take a waypoint
--   T:Touring()                        { map, npc, title, at, walks, places = { { x, y, done }, ... } }, or nil
--   T:TourNext()                       skips to the next place, or ends the tour after the last
--   T:TourEnd(why)                     "stopped" (the default) or "found"
-- Fires SHY_ROUTE_TOUR (why, title, places, walks): "start", "next", "checked" (every place), "found", "stopped" or
-- "left" (you removed its stop).
function T:Tour(map, places, title, opts)
	local plan = ns.Plan
	if not (plan and ns.char and map and places and #places >= 2 and C_Map.CanSetUserWaypointOnMap(map)) then return false end
	local units = {}
	for i, share in ipairs(places) do units[i] = share * MAP_SHARE end
	return plan.Tour({ map = map, title = title, tour = { places = units, npc = opts and opts.npc, walks = opts and opts.walks } }) ~= nil
end

function T:Touring()
	local stop = ns.Plan and ns.char and ns.Plan.Touring()
	if not stop then return nil end
	local tour, places = stop.tour, {}
	for i = 1, #tour.places / 2 do
		places[i] = { x = tour.places[2 * i - 1] / MAP_SHARE, y = tour.places[2 * i] / MAP_SHARE, done = i < tour.at }
	end
	return { map = stop.map, npc = tour.npc, title = stop.title, at = tour.at, walks = tour.walks or false, places = places }
end

function T:TourNext()
	if ns.Plan and ns.char then ns.Plan.TourNext() end
end

function T:TourEnd(why)
	if ns.Plan and ns.char then ns.Plan.TourEnd(why) end
end

-- The finder's results that have a place, for another addon's list: { group, kind, name, detail, map, x, y, yards }
-- each. `group` is the heading.
function T:FindPlaces(text)
	local find = ns.Find
	return find and find.Places and find.Places(text) or {}
end

-- Where an item comes from, nearest first: { kind = "npc" | "object" | "vendor", id, name, chance, level, map, x, y,
-- yards } each, or nil if unknown.
function T:ItemSources(item)
	local find = ns.Find
	return find and find.Sources and find.Sources(item) or nil
end

-- Leads to a farming spot like T:Go, but the stop stays until T:EndFarm, and the map highlights where to farm.
--   who   the creature or object's name, for the title
--   npc   farm this creature. `item` is then the drop you count, or nil for all of them
function T:FarmAt(item, map, x, y, who, npc)
	local plan = ns.Plan
	if not (plan and ns.char and map and C_Map.CanSetUserWaypointOnMap(map)) then return false end
	local data = item and ns.Data.Item(item)
	local creature = npc and ns.Data.Npc(npc)
	local title
	if data then
		title = data.name .. (who and (", " .. who) or "")
	else
		title = creature and creature.name or who or "Where you farm"
	end
	plan.EndFarm()
	-- Clears a search result highlighted on the map.
	if ns.LetGo then ns.LetGo() end
	plan.Go({ map = map, x = x * MAP_SHARE, y = y * MAP_SHARE, title = title, from = "way", farm = ns.Route.FarmKey(item, npc) })
	return true
end

-- The key for a farm in T:FarmGroundYards, T:EndFarm and SHY_FARM_GROUND (key, on).
function T:FarmKey(item, npc)
	return ns.Route.FarmKey(item, npc)
end

-- Yards in a straight line to the farm's nearest spawn, or nil on another continent. Cheap to call.
function T:FarmGroundYards(key)
	local route = ns.Route
	return route and route.FarmGroundYards and route.FarmGroundYards(key) or nil
end

function T:EndFarm(key)
	if ns.Plan and ns.char then ns.Plan.EndFarm(key) end
end

-- The best place to farm an item, weighing spawns, drop chance, distance and your level (R.FarmSpot).
--   left  how many you still want
--   npc   only this creature
-- Returns { map, x, y, yards, among, name, chance, id }.
function T:FarmSpot(item, left, npc)
	local route = ns.Route
	return route and route.FarmSpot and route.FarmSpot(item, left, npc) or nil
end

local EMPTY = {}   -- shared: never write to it
local npcCache, npcCount, NPC_MOST = {}, 0, 2000   -- by NPC ID. false: unknown to the data
if Shy.Memory then
	Shy.Memory.Cache("Quest API: creature records", function()
		wipe(npcCache)
		npcCount = 0
	end, function() return npcCount end)
end

-- Items and creatures you could farm with `text` in their name, best matches first: { kind = "item" | "creature", id,
-- ids, name, level, from, chance } each. `ids` has every ID with that name. `kinds` = { item = true, creature = true },
-- nil for both. Townsfolk, guards, vendors and quest givers are left out.
function T:Farmable(text, kinds)
	local farmable = ns.Farmable
	return farmable and farmable.Search(text, kinds) or EMPTY
end

-- Opens the finder on what to farm.
--   opts.pick(kind, id)   gets your choice instead of starting a farm. The finder closes
--   opts.close            close after a choice even without `pick`
function T:FindFarm(opts)
	if ns.Find and ns.Find.Farm then ns.Find.Farm(opts) end
end

-- Every camp of a creature on every continent, densest first: { map, x, y, continent, north, west, supply, spawns }.
function T:CampsOf(npc)
	local route = ns.Route
	return route and route.CampsOf and route.CampsOf(npc) or EMPTY
end

-- What the data knows about an NPC: { name, minLevel, maxLevel, rank, title, quests }, or nil.
function T:Npc(npc)
	local cached = npcCache[npc]
	if cached ~= nil then return cached or nil end
	local name, minLevel, maxLevel, rank, title, quests
	if ns.Data and ns.Data.NpcBrief then
		name, minLevel, maxLevel, rank, title, quests = ns.Data.NpcBrief(npc)
	end
	if not name then
		if npcCount < NPC_MOST then
			npcCache[npc] = false
			npcCount = npcCount + 1
		end
		return nil
	end
	if npcCount >= NPC_MOST then
		wipe(npcCache)
		npcCount = 0
	end
	local rec = { name = name, minLevel = minLevel, maxLevel = maxLevel, rank = rank, title = title, quests = quests }
	npcCache[npc] = rec
	npcCount = npcCount + 1
	return rec
end

-- The same as separate return values, without making a table.
function T:NpcBrief(npc)
	local cached = npcCache[npc]
	if cached ~= nil then
		if not cached then return nil end
		return cached.name, cached.minLevel, cached.maxLevel, cached.rank, cached.title, cached.quests
	end
	local data = ns.Data
	if data and data.NpcBrief then return data.NpcBrief(npc) end
	return nil
end

-- Yards to a place in a straight line, or nil on another continent.
function T:Yards(map, x, y)
	local W = ns.World
	return W and map and W.Distance(map, x * MAP_SHARE, y * MAP_SHARE) or nil
end

-- The nearest town service, with the finder's kinds ("auction", "repair", "inn"): { name, map, x, y, yards }. nil if
-- this continent has none.
function T:Nearest(kind)
	local find = ns.Find
	return find and find.Nearest and find.Nearest(kind) or nil
end

-- An entry in the right-click menu of ShyPanel's mail icon.
if Shy.Panel then Shy.Panel.Add({ id = "mail", actions = { { key = "mailbox", text = "Lead me to a mailbox", order = 10,
	click = function()
		if Shy.addons.Quest ~= T then return end
		local at = T:Nearest("mail")
		if at then T:Go(at.map, at.x, at.y, at.name) end
	end } } }) end

function T:Find(text)
	if ns.Find then ns.Find.Toggle(true, text) end
end

-- How you quest:
--   "quests"  only the quests you have, in the simple tracker. No leveling help
--   "zone"    the quest window, with the quests around you in route order
--   "guide"   the quest window, with your guide's steps first
function T:QuestStyle()
	if not self.db.card.shown then return "quests" end
	if ns.Following() then return "guide" end
	return ns.Levelling() and "zone" or "quests"
end

-- Leveling help at max level, saved per character.
function ns.SetTopHelp(on)
	if not ns.char then return end
	ns.char.topHelp = on and true or nil
	ns.Apply()
end

-- Switches between the simple tracker and the quest window. Returns true if that changed anything.
local function Shows(db, style)
	local window = style ~= "quests"
	if db.card.shown == window and (window or db.look.on) then return false end
	db.card.shown = window
	if not window then db.look.on = true end
	return true
end

function T:SetQuestStyle(style)
	local shown = Shows(self.db, style)
	-- "quests" turns leveling help off and ends a dungeon run.
	local help = style ~= "quests"
	local turned = shown
	if self.db.levelling ~= help then
		if not help and ns.char and ns.char.guide and ns.char.guide.run and ns.Guide.EndRun then ns.Guide.EndRun(false, true) end
		self.db.levelling, turned = help, true
		if not help then return ns.Apply() end
	elseif not help then
		if turned then ns.Apply() end
		return
	end
	local follow = style == "guide"
	-- At max level topHelp decides, so your other characters keep their style.
	if ns.AtTop() and ns.char then
		if follow and not self.db.guide.follow then self.db.guide.follow = true end
		if not follow and ns.char.guide and ns.char.guide.run and ns.Guide.EndRun then ns.Guide.EndRun(false, true) end
		ns.SetTopHelp(follow)
		return
	end
	if self.db.guide.follow == follow then
		if turned then ns.Apply() end
		return
	end
	-- "zone" ends a dungeon run. Your place in the guide is kept.
	if not follow and ns.char and ns.char.guide and ns.char.guide.run and ns.Guide.EndRun then ns.Guide.EndRun(false, true) end
	self.db.guide.follow = follow
	ns.Apply()
end

-- Back to the quest window from the simple tracker, or for a dungeon run. `style` defaults to the last one used.
function ns.ToGuided(style)
	style = style or ((T.db.guide.follow and T:HasGuide()) and "guide" or "zone")
	T:SetQuestStyle(style)
	if ns.AtTop() and not ns.Levelling() then ns.SetTopHelp(true) end
end

-- Auto accept and turn-in at quest givers.
function T:InstantTurnIn()
	return self.db.giver.auto == true
end

function T:SetInstantTurnIn(on)
	Shy.Settings.Change("Quest", "giver.auto", on and true or false)
end

-- Dungeons, for ShyMaps' dungeon journal (Run.lua). `map` is the instance map.
--   T:DungeonQuests(map)   { { id, name, state, level, xp, needs } }, or nil if your guides have none
--   T:DungeonDanger(map)   "city" or "land" and "A" or "H", if every way in is through the other faction's land
--   T:DungeonPlan(map)     more about the same quests and the run's progress (Run.Plan)
--   T:RunDungeon(map), T:StopDungeon()
--   T:Running()            the map of the dungeon you're running
--   T:DungeonDoor(map)     its entrance: { map, x, y }
-- Fires SHY_DUNGEON_RUN (map or nil) when a run starts or ends.
function T:DungeonQuests(map)
	return ns.Run and ns.Run.Quests and ns.Run.Quests(map) or nil
end

function T:DungeonDanger(map)
	if ns.Run and ns.Run.Danger then return ns.Run.Danger(map) end
end

function T:DungeonPlan(map)
	return ns.Run and ns.Run.Plan and ns.Run.Plan(map) or nil
end

function T:RunDungeon(map)
	if ns.Run and ns.Run.StartMap then ns.Run.StartMap(map) end
end

function T:StopDungeon()
	if ns.Run then ns.Run.Stop() end
end

function T:Running()
	return ns.Run and ns.Run.DoingMap and ns.Run.DoingMap() or nil
end

-- The rares on a map, for ShyMaps: { { id, name, level, low, high, rank, points, path, display } }.
--   level    text, like "level 24 rare"
--   points   { x, y, ... }, 0 to 9999: where it spawns
--   path     lists of points along a walk, or nil
--   display  a creature display ID
function T:Rares(map)
	return ns.Data and ns.Data.Rares and map and ns.Data.Rares(map) or {}
end

function T:UnitTag(unit)
	return ns.UnitTag and unit and ns.UnitTag(unit) or nil
end

-- Town services, for ShyMaps' map and menu.
--   T:ServiceKinds()            { { kind, label, vendor } } in menu order. vendor: a minor shop
--   T:ServiceOn(kind), T:SetServiceOn(kind, on)
--   T:Services(map)             { { kind, name, what, x, y, picture } } of the kinds that are on. Don't change it
--   T:Places(map)               the same for every kind
-- Fires SHY_TOWN_SERVICES when a kind is switched on or off anywhere.
local VENDORS = { food = true, reagents = true, poisons = true, ammo = true, trade = true }
function T:ServiceKinds()
	local out = {}
	for _, kind in ipairs(ns.SERVICES or {}) do
		out[#out + 1] = { kind = kind, label = ns.KEPT and ns.KEPT[kind] or kind, vendor = VENDORS[kind] == true }
	end
	return out
end

function T:ServiceOn(kind) return T.db.services[kind] == true end

-- Off is false, not nil: with nil the default would turn it back on.
function T:SetServiceOn(kind, on)
	T.db.services[kind] = on == true
	ns.Apply()
end

function T:Services(map)
	return ns.Services and map and ns.Services(map) or {}
end

function T:Places(map)
	return ns.Places and map and ns.Places(map) or {}
end

-- Whether a numbered route pin is at this place on the world map. It shows what's there, so don't draw your own icon
-- under it. SHY_QUEST_PLACES fires when the pins may have moved.
function T:PinOn(map, x, y)
	return ns.PinOn ~= nil and ns.PinOn(map, x, y)
end

-- A number that changes when those pins move.
function T:PinsSaid()
	return ns.PinsSaid and ns.PinsSaid() or 0
end

-- Whether a place is a stop on your route. T:Ungo takes it off.
function T:Going(map, x, y)
	return ns.Plan ~= nil and ns.char ~= nil and ns.Plan.Has(map, x * MAP_SHARE, y * MAP_SHARE) ~= nil
end

function T:Ungo(map, x, y)
	local at = ns.Plan and ns.char and ns.Plan.Has(map, x * MAP_SHARE, y * MAP_SHARE)
	if at then ns.Plan.Remove(at) end
end

function T:DungeonDoor(map)
	return ns.Run and ns.Run.Door and ns.Run.Door(map) or nil
end

-- Whether a guide is active or one fits your level. False before login, when the guides aren't loaded.
function T:HasGuide()
	local G = ns.Guide
	if G.current then return true end
	local ok, chain = pcall(G.Chain)
	if not ok or type(chain) ~= "table" then return false end
	local level = UnitLevel("player")
	for _, guide in ipairs(chain) do
		if guide.high and guide.high + 1 >= level then return true end
	end
	return false
end

-- Read-only snapshot of the active route stop, errands, and ShyWay trail. Published as AddonAdvice.route.
function T:Guidance()
	if T.asleep then return nil end
	local R, W = ns.Route, ns.World
	if not (R and R.stops and W and W.Known()) then return nil end
	local stops = R.stops
	local lead = stops[1]
	if not lead then return nil end

	local function NpcOf(stop)
		if not stop then return nil end
		if type(stop.thing) == "table" and stop.thing.id then return stop.thing.id end
		if type(stop.npc) == "number" then return stop.npc end
		if stop.source and stop.source.id then return stop.source.id end
		if stop.actions and stop.actions[1] and stop.actions[1].npc then return stop.actions[1].npc end
		return nil
	end

	local function PackStop(stop, withWay)
		if not stop then return nil end
		local continent = stop.continent
		local north, west, up = stop.north, stop.west, stop.up
		if not north and stop.map and stop.x and stop.y then
			continent, north, west = W.ToWorld(stop.map, stop.x, stop.y)
		end
		local floor, prefUp
		if W.Prefer then floor, prefUp = W.Prefer(stop) end
		if prefUp ~= nil then up = prefUp end
		local actions = {}
		for _, a in ipairs(stop.actions or {}) do
			if a.id then
				actions[#actions + 1] = { id = a.id, kind = a.kind }
			end
		end
		if #actions == 0 and type(stop.quest) == "number" then
			actions[1] = { id = stop.quest, kind = stop.mark or "pickup" }
		end
		local wayPts = {}
		if withWay and continent and north and west and continent == W.continent and Shy.Way and (Shy.Way.Trailed or Shy.Way.Trail) then
			local fromN, fromW = W.Here()
			local way, at
			if Shy.Way.Trailed then
				way, at = Shy.Way.Trailed(continent, north, west, fromN, fromW)
			end
			if not way and Shy.Way.Trail then
				way, at = Shy.Way.Trail(continent, fromN, fromW, north, west, floor, up)
			end
			if way and way.n and way.n >= 2 then
				local startAt = math.max(2, math.min(at or 2, way.n))
				local ups = way.up
				local jumps = Shy.Way.Jumps and Shy.Way.Jumps(way) or nil
				local limit = math.min(way.n, startAt + 23)
				for idx = startAt, limit do
					local pn = way[idx * 3 - 2]
					local pw = way[idx * 3 - 1]
					local pz = ups and ups[idx] or nil
					local pj = jumps and jumps[idx] or 0
					if pn and pw then
						wayPts[#wayPts + 1] = { pn, pw, pz, pj }
					end
				end
			end
		end
		return {
			kind = stop.kind,
			errand = stop.errand,
			title = stop.title or stop.who or stop.name,
			among = stop.among,
			continent = continent,
			north = north,
			west = west,
			up = up,
			npc = NpcOf(stop),
			actions = actions,
			way = wayPts,
		}
	end

	local freeSlots, totalSlots = 0, 0
	local shyBags = Shy.addons and Shy.addons.Bags
	if shyBags and shyBags.Room then
		freeSlots, totalSlots = shyBags:Room()
	elseif C_Container and C_Container.GetContainerNumFreeSlots then
		for bag = 0, 4 do
			local free = C_Container.GetContainerNumFreeSlots(bag) or 0
			local size = C_Container.GetContainerNumSlots(bag) or 0
			freeSlots = freeSlots + free
			totalSlots = totalSlots + size
		end
	end

	local sell, supplies, train
	for i = 1, #stops do
		local s = stops[i]
		if s.kind == "errand" then
			if s.errand == "sell" and not sell then sell = PackStop(s, freeSlots == 0) end
			if s.errand == "supplies" and not supplies then supplies = PackStop(s, false) end
			if s.errand == "train" and not train then train = PackStop(s, false) end
		end
	end

	local fromN, fromW = W.Here()
	return {
		continent = W.continent,
		north = fromN,
		west = fromW,
		freeSlots = freeSlots,
		totalSlots = totalSlots,
		lead = PackStop(lead, true),
		sell = sell,
		supplies = supplies,
		train = train,
	}
end
Shy.Advise("route", function() return T:Guidance() end)

-- Hides a quest for this character.
function ns.HideQuest(id, title)
	ns.char.hidden[id] = true
	T:Print(("hid |cffffffff%s|r. Bring it back in the settings, under Hidden quests."):format(title or "that quest"))
	ns.RefreshOffers()
end

function ns.UnhideAll()
	wipe(ns.char.hidden)
	ns.RefreshOffers()
end

-- The dungeons the guides have steps for on your faction, lowest first.
function ns.Detours()
	local out, side = {}, ns.Log.Side()
	local whose = ns.data.routeInfo and ns.data.routeInfo.dungeons or {}
	for _, dungeon in ipairs(ns.Data.Dungeons()) do
		local sides = whose[dungeon.short]
		if sides and (side == "" or sides:find(side, 1, true)) then out[#out + 1] = dungeon end
	end
	return out
end

-- `short` is a dungeon's short name (RFC, WC, DM), here and below.
function ns.Detour(short)
	for _, dungeon in ipairs(short and ns.Detours() or {}) do
		if dungeon.short == short then return dungeon end
	end
end

-- Saves the entrance of a dungeon or raid: your last position before its loading screen. The game's data doesn't have
-- the new ones.
function ns.NoteDoor()
	local W = ns.World
	local _, kind, _, _, _, _, _, instance = GetInstanceInfo()
	if (kind ~= "party" and kind ~= "raid") or not instance or not W.lastMap or not W.x then return end
	T.db.doors[instance] = { W.lastMap, W.x, W.y }
end

-- ShyGroup, by instance map. SHY_GROUP_WANTED asks it to look for a group. It fires SHY_GROUP_RUN when one starts,
-- which adds the dungeon's quests to the guide.
function ns.CanRecruit(dungeon)
	return dungeon ~= nil and dungeon.map ~= nil and Shy.addons.Group ~= nil
end

function ns.Recruit(dungeon)
	Shy:Fire("SHY_GROUP_WANTED", dungeon.map)
end

-- Asks ShyGroup for a group for a quest. `zones` lists the stop's map and the ones around it up to the continent,
-- because the Group Finder may only know the zone a town is in.
function ns.RecruitFor(id, title, stop)
	local zones = {}
	local info = stop and stop.map and Shy.MapInfo(stop.map)
	while info and info.name and (info.mapType == nil or info.mapType > Enum.UIMapType.Continent) do
		zones[#zones + 1] = info.name
		info = (info.parentMapID or 0) > 0 and Shy.MapInfo(info.parentMapID) or nil
	end
	local quest = ns.Data.Quest(id)
	Shy:Fire("SHY_GROUP_WANTED", nil, { name = title, quest = id, zone = zones[1], zones = zones,
		size = ns.GroupSize and ns.GroupSize(id) or 0,
		level = quest and quest.level > 0 and quest.level or nil, minLevel = quest and quest.minLevel > 0 and quest.minLevel or nil })
end

-- Changes a dungeon's setting. TellDungeons adds those at login, but this can run before that.
local function TickDungeon(short, on)
	ns.TellDungeons()
	Shy.Settings.Change("Quest", "dungeon." .. short, on)
end

Shy:On("SHY_GROUP_RUN", function(map)
	local db = T.db and T.db.guide
	if not map or not db or not db.follow then return end
	for _, dungeon in ipairs(ns.Detours()) do
		if dungeon.map == map and (db.dungeons[dungeon.short] ~= true or ns.Snoozed(dungeon.short)) then
			TickDungeon(dungeon.short, true)
			ns.Unsnooze(dungeon.short)
			T:Print(("added |cffffffff%s|r's quests to your guide. Switch it off in |cff888888/shy quest|r to drop them."):format(dungeon.name))
			ns.Apply()
		end
	end
end)

-- Which dungeons are in the guide: the ones you switched on, and with the dungeonPlan "ready" any at your level.
-- "Not now" takes one out for a while, until a level or for good (ns.char.snoozed).

local ranges   -- instance map -> { low, high }: the Group Finder's suggested levels

local function Ranges()
	if ranges then return ranges end
	ranges = {}
	if not (C_LFGList and C_LFGList.GetAvailableCategories) then return ranges end
	for _, categoryID in ipairs(C_LFGList.GetAvailableCategories()) do
		for _, id in ipairs(C_LFGList.GetAvailableActivities(categoryID)) do
			local info = C_LFGList.GetActivityInfoTable(id)
			if info and info.mapID and info.mapID > 0 then
				local low = (info.minLevelSuggestion or 0) > 0 and info.minLevelSuggestion or info.minLevel or 0
				local high = info.maxLevelSuggestion or 0
				local have = ranges[info.mapID]
				if have then
					have.low, have.high = math.min(have.low, low), math.max(have.high, high)
				else
					ranges[info.mapID] = { low = low, high = high }
				end
			end
		end
	end
	return ranges
end

-- Returns a dungeon's lowest and highest level, from the game if it suggests any, else from the guides' data.
function ns.DungeonRange(dungeon)
	local r = dungeon.map and Ranges()[dungeon.map]
	if r and r.low > 0 then return r.low, r.high > 0 and r.high or dungeon.high end
	return dungeon.low, dungeon.high
end

function ns.DungeonReady(dungeon)
	local low, high = ns.DungeonRange(dungeon)
	local level = UnitLevel("player")
	return level >= low and (high == 0 or level <= high)
end

-- How long a dungeon is still put off, as text ("until level 18", "for 2 h"), or nil. An ended one stays in
-- ns.char.snoozed until SnoozesEnded finds it. If this removed it, nothing would notice that the guide has to change.
function ns.Snoozed(short)
	local snoozed = ns.char and ns.char.snoozed
	local s = snoozed and snoozed[short]
	if not s then return nil end
	if s.always then return "for good" end
	if s.level then
		if UnitLevel("player") >= s.level then return nil end
		return "until level " .. s.level
	end
	local left = (s.till or 0) - time()
	if left <= 0 then return nil end
	return "for " .. (left >= 3600 and (math.ceil(left / 3600) .. " h") or (math.ceil(left / 60) .. " min"))
end

-- The choices for "Not now". ns.LATER is the default.
local WHILES = {
	{ key = "30m", seconds = 1800, text = "For 30 minutes" },
	{ key = "1h", seconds = 3600, text = "For an hour" },
	{ key = "2h", seconds = 7200, text = "For 2 hours" },
	{ key = "4h", seconds = 14400, text = "For 4 hours" },
	{ key = "1d", seconds = 86400, text = "For a day" },
}
ns.LATER = "2h"

-- Returns { key, text, seconds or level } each: the ones above, your next two levels and the dungeon's lowest level.
function ns.LaterChoices(dungeon)
	local out = {}
	for i, one in ipairs(WHILES) do out[i] = one end
	local level, cap = UnitLevel("player"), GetMaxPlayerLevel()
	local function Until(key, at)
		if at > level and at <= cap then out[#out + 1] = { key = key, level = at, text = ("Until level %d"):format(at) } end
	end
	Until("next", level + 1)
	Until("next2", level + 2)
	local low = dungeon and ns.DungeonRange(dungeon) or 0
	if low > level + 2 then Until("low", low) end
	return out
end

-- Puts a dungeon off and returns the choice used: `key` from LaterChoices, or ns.LATER if it isn't there. With `quiet`
-- the caller has to print the message and call ns.Apply.
function ns.SnoozeFor(dungeon, key, quiet)
	local pick, usual
	for _, one in ipairs(ns.LaterChoices(dungeon)) do
		if one.key == key then pick = one end
		if one.key == ns.LATER then usual = one end
	end
	pick = pick or usual
	ns.char.snoozed = ns.char.snoozed or {}
	ns.char.snoozed[dungeon.short] = pick.level and { level = pick.level } or { till = time() + pick.seconds }
	if not quiet then
		T:Print(("put off |cffffffff%s|r %s."):format(dungeon.name, pick.text:lower()))
		ns.Apply()
	end
	return pick
end

-- `how`: "hours" (ns.LATER), "level" (until `level`) or "off" (until you switch it on in the settings).
function ns.Snooze(dungeon, how, level, quiet)
	if how ~= "off" and how ~= "level" then return ns.SnoozeFor(dungeon, ns.LATER, quiet) end
	ns.char.snoozed = ns.char.snoozed or {}
	if how == "off" then
		ns.char.snoozed[dungeon.short] = { always = true }
		TickDungeon(dungeon.short, false)
		if not quiet then
			T:Print(("took |cffffffff%s|r's quests out of your guide. Switch it on in the settings to put them back."):format(dungeon.name))
		end
	else
		ns.char.snoozed[dungeon.short] = { level = level }
		if not quiet then T:Print(("put off |cffffffff%s|r until level %d."):format(dungeon.name, level)) end
	end
	if not quiet then ns.Apply() end
end

function ns.Unsnooze(short)
	if ns.char and ns.char.snoozed then ns.char.snoozed[short] = nil end
end

-- Whether a quest belongs to a dungeon you put off. The route leaves it out, even if it's in your log.
function ns.PutOff(id)
	local snoozed = ns.char and ns.char.snoozed
	if not (snoozed and next(snoozed)) then return false end
	local short = ns.Guide.DungeonOf(id)
	return short ~= nil and ns.Snoozed(short) ~= nil
end

-- Whether the route should leave a dungeon quest out. It only sends you into a dungeon during a run of it, or after you
-- added it to your guide (ns.DungeonAlong).
function ns.DungeonWaits(id, quest)
	if ns.PutOff(id) then return true end
	if not (quest and quest.flags:find("d", 1, true)) then return false end
	local short = ns.Guide.DungeonOf(id)
	if not short then return true end
	if ns.Run and ns.Run.Doing() == short then return false end
	return not (ns.DungeonAlong and ns.DungeonAlong(short))
end

-- Whether a dungeon's steps belong in the guide right now.
function ns.DungeonOn(short)
	local db = T.db.guide
	if db.dungeonPlan == "never" then return false end
	if ns.Snoozed(short) then return false end
	if db.dungeons[short] == true then return true end
	if db.dungeonPlan == "ready" then
		local dungeon = ns.Detour(short)
		return dungeon ~= nil and ns.DungeonReady(dungeon)
	end
	return false
end

-- Whether you switched the dungeon on yourself, not only the plan "ready".
function ns.DungeonTicked(short)
	local db = T.db.guide
	return db.dungeonPlan ~= "never" and db.dungeons[short] == true and not ns.Snoozed(short)
end

-- A new level or an ended "Not now" can change which dungeons are in the guide.
do
	-- Removes the ended ones. Returns true if there were any.
	local function SnoozesEnded()
		local snoozed, ended = ns.char and ns.char.snoozed, false
		if not snoozed then return false end
		for short in pairs(snoozed) do
			if not ns.Snoozed(short) then snoozed[short], ended = nil, true end
		end
		return ended
	end
	local function Leveled()
		if not (T.db and T.db.guide) then return end
		if SnoozesEnded() or T.db.guide.dungeonPlan == "ready" then ns.Apply() end
	end
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_LEVEL_UP")
	watch:SetScript("OnEvent", function() C_Timer.After(0, Leveled) end)
	C_Timer.NewTicker(60, Shy.Clocked("guide: a dungeon's snooze looked at", function()
		if SnoozesEnded() then ns.Apply() end
	end))
end

-- Commands: /shy quest <word>. Ones without a help line are for finding faults and aren't listed.

T:Command("next", "your next step, said in chat", function()
	local stop = ns.Route.stops[1]
	if not stop then
		T:Print("nothing to do nearby.")
		return
	end
	local title, lines, where = ns.Route.Describe(stop)
	local yards = stop.yards and (", " .. ns.World.Yards(stop.yards)) or ""
	T:Print(("next: |cffffffff%s|r%s%s%s"):format(title, lines[1] and (", " .. lines[1]:lower()) or "", where and (" " .. where) or "", yards))
end)

T:Command("guide", "open or fold the whole guide", function() ns.ToggleGuideWindow() end)

T:Command("skip", "skip your guide's current step", function()
	local at, total = ns.Guide.Progress()
	if at and ns.Guide.Skip() then
		T:Print(("skipped step %d of %d. |cff888888/shy quest unskip|r undoes it."):format(at, total))
	else
		T:Print("no guide step to skip.")
	end
end)

T:Command("unskip", "undo your last skip", function()
	if ns.Guide.Unskip() then
		local at, total = ns.Guide.Progress()
		T:Print(("back on step %d of %d."):format(at, total))
	else
		T:Print("no skip to undo.")
	end
end)

T:Command("where", "the zones with the most quests for you", function()
	local zones = ns.Zones.Best(3)
	if #zones == 0 then
		T:Print("no zone has enough quests for you right now.")
		return
	end
	for _, zone in ipairs(zones) do
		T:Print(("|cffffffff%s|r: %s%s"):format(zone.name, ns.Zones.Summary(zone),
			zone.yards and (", " .. ns.World.Yards(zone.yards)) or ""))
	end
end)

T:Command("log", "quests you could drop to make room", function()
	local L, G = ns.Log, ns.Guide
	T:Print(("%d of %d quests in your log."):format(L.held or 0, L.most or 0))
	local spare = L.Spare(G.current and G.Uses or nil)
	if #spare == 0 then T:Print("nothing in it is an obvious one to drop.") end
	for i = 1, math.min(5, #spare) do
		T:Print(("could drop: |cffffffff%s|r (%s)"):format(spare[i].entry.title, spare[i].why))
	end
end)

T:Command("find", "find a quest, creature, item or service: /shy quest find innkeeper", function(rest)
	if ns.Find then ns.Find.Toggle(rest ~= "" or nil, rest) end
end)

T:Command("dungeon", "run a dungeon's quests: /shy quest dungeon deadmines, or stop", function(rest)
	if ns.Run then ns.Run.Command(rest) end
end)

T:Command("window", "show or hide the quest window", function()
	Shy.Settings.Change("Quest", "card.shown", not T.db.card.shown)
end)

-- Gathers quest data to ship with the addon: Survey.lua, and what quest givers list.
T:Command("dev", nil, function()
	T.db.dev = not T.db.dev
	if not T.db.dev and ns.Survey and ns.Survey.Running() then ns.Survey.Stop() end
	T:Print(T.db.dev and "gathering quest data: |cff888888/shy quest survey|r asks the server, and givers' lists are kept."
		or "no longer gathering quest data.")
end)

T:Command("survey", nil, function(rest)
	if ns.Survey then ns.Survey.Command(rest:lower()) end
end)

T:Command("talk", nil, function()
	if ns.ShowTalks then ns.ShowTalks() end
end)

T:Command("death show", nil, function()
	if ns.Death then T:Print(ns.Death.Show()) end
end)

do
	-- word -> { title, function returning the module with Report() }
	local REPORTS = {
		areas = { "quest areas", function() return ns.Ground end },
		talents = { "talents", function() return ns.Spec end },
		legacy = { "Legacy", function() return ns.Legacy end },
		death = { "death", function() return ns.Death end },
		escort = { "escorts", function() return ns.Escort end },
		bank = { "quest items and the bank", function() return ns.Stash end },
		rows = { "quest log", function() return ns.LogRows end },
	}
	for word, report in pairs(REPORTS) do
		T:Command(word, nil, function()
			local from = report[2]()
			if from and from.Report then Shy.UI.ShowCopyBox("ShyQuest: " .. report[1], from.Report()) end
		end)
	end
end
