-- ShyQuest entry point: settings, events and the pulse.
-- Quest events arrive in bursts, so they only mark the route stale; four times a second
-- the pulse rebuilds it if stale or the player has moved, otherwise just re-measures.

local ADDON, ns = ...
if Shy.Memory then Shy.Memory.Namespace(ADDON, ns) end   -- (the task manager reads what it holds)

local T = Shy:NewAddon(ADDON, {
	suffix = "Quest",
	category = "leveling",
	icon = "Interface\\AddOns\\ShyQuest\\Media\\ShyQuest",
	smallIcon = "Interface\\AddOns\\ShyQuest\\Media\\ShyQuestSmall",
	savedVariables = "ShyQuestDB",
	-- What a code of your setup carries. `mine` stays yours: what is done for you (quests taken, flights, your bank and
	-- gold), what is said to your party, how you play and what it learned.
	share = { settings = "bags beside camp card classQuests death flights goals grayZone guide hearth hover legacy levelling logMarks logSort "
		.. "look lowLevel mapPins mapQuests mapSteps minimapPins minimapRim pets pickups pinSize plates repeatable safety services sound spec "
		.. "stash supplies teleport tips track train weapons xp zones",
		mine = "doors shops giver party help guide.dungeonPlan guide.dungeons guide.gossip guide.hardcore guide.selfFound guide.setHome "
		.. "guide.takeFlights guide.xprate stash.auto stash.autoAway stash.take supplies.auto supplies.carry" },
	-- Per account, not per profile: flight times kept before ShyWay kept them (GuideTimers.lua hands them
	-- over), escorts timed and walked (Escort.lua), how far the quest survey got (Survey.lua), and whether
	-- this account gathers quest data for the addon's own files (`dev`), and what creatures the game showed
	-- don't drop (`drops`).
	keep = { air = true, escorts = true, survey = true, offers = true, dev = true, floors = true, drops = true, window = true },
	-- Off with no reload (with OnSleep): the game's tracker and its own maps, nothing taken or handed in for you,
	-- nothing of ours on a pin, the log or a hover.
	rest = { ["card.shown"] = false, ["look.on"] = false, levelling = false, pickups = false, tips = false,
		["giver.auto"] = false, mapPins = false, minimapPins = false, minimapRim = false, goals = false, logMarks = false,
		logSort = false, ["hover.careful"] = false },
	-- (A character set up before it was a switch had leveling help.)
	before = { levelling = true },
	defaults = {
		floors = {},                   -- floors picked for places by an earlier version, still read: by world: north, west, level (World.lua, Said)
		dev = false,                   -- gather quest data: the survey and givers' lists (/shy quest dev)
		survey = { build = "", at = 0, answered = 0, missing = {}, done = false },   -- the quest survey's progress (Survey.lua)
		offers = {},                   -- what each giver offered or didn't, and what was done then (Log.lua, L.Heard)
		card = {
			shown = false,             -- the quest window: Zone and Guide, the whole of it (your quests are our tracker's)
			rows = 4,                  -- steps listed
			hideInCombat = false,
		},
		levelling = false,             -- levelling help: the guide or the zone's route, quests to pick up, zones, errands.
		                               -- Off: your quests, as the game lists them, and no switch between ways
		pickups = true,                -- available quests count as steps
		zones = "short",               -- suggest zones: short (when steps run low) | always | never
		lowLevel = false,              -- include outgrown quests
		repeatable = false,            -- include repeatable quests
		tips = true,                   -- quest details on hovering a tracked quest
		grayZone = false,              -- zone mode: also tracks and lists gray (too low) quests
		track = "zone",                -- the tracker's watch list: zone (current zone, route order) | order (tracked quests, route order) | off
		look = {                       -- our tracker (Objectives.lua): your quests, in the game's tracker's place
			on = true,
		},
		mapPins = true,
		minimapPins = true,
		minimapRim = true,             -- a lit area's outline carries on along the minimap's edge (Ground.lua)
		logMarks = true,               -- the map's quest log wears the marks and lights the map (LogRows.lua)
		logSort = true,                -- ... and lists each zone's quests in the route's order
		mapQuests = true,              -- your quests in a window docked beside ShyMaps' own map window (LogRows.lua, T:QuestList)
		services = {                   -- town services kept on the world map, by kind (Pins.lua; set in the finder). Every kind is on from the start. Off is false, so one you let go stays off
			inn = true, flight = true, repair = true, mail = true, bank = true, auction = true, stable = true, trainer = true,
			profession = true, battle = true, spirit = true, stone = true, food = true, reagents = true, poisons = true,
			ammo = true, trade = true,
		},
		pinSize = 1,
		mapSteps = 3,                  -- how many of the route's next steps the world map draws the way to (Pins.lua, LEGS.Steps)
		doors = {},                    -- dungeon entrances seen, by instance map: { map, x, y } (ns.NoteDoor)
		shops = {},                    -- what an NPC showed, by NPC id: 0 no shop, 1 buys and sells, 2 repairs too (D.NoteShop)
		drops = {},                    -- items a creature was shown not to drop, by NPC id: { [item] = true } (D.NoteDrop)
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
		xp = {                         -- with ShyXP loaded
			steps = true,              -- XP on turn-in and grind steps
		},
		guide = {
			follow = true,             -- follow the guide when there is one for the character
			hardcore = false,          -- hardcore route: fewer risky quests, and the warnings about elites
			selfFound = false,         -- no AH: skip the steps that buy quest items
			group = true,              -- include group quests (the card asks chat for help with one, and ShyGroup for a group)
			dungeons = {},             -- dungeon detours enabled, by short name (Data/Dungeons.lua: RFC, WC, DM ...)
			dungeonPlan = "ticked",    -- which dungeons you are asked about: ticked | ready (any at your level too) | never
			xprate = 1,                -- the server's XP rate
			nearby = true,             -- a turn-in or objective close by goes before the guide's step (Route.lua)
			aside = true,              -- a far trip that pays poorly waits until it is worth it (Choice.lua)
			buttons = true,            -- use and target buttons for the current step (GuideButtons.lua)
			marks = true,              -- raid marker on whoever those buttons target, when solo
			scan = true,               -- alert when a creature a step waits for appears
			gossip = false,            -- pick the gossip option a step needs (GuideTalk.lua)
			takeFlights = false,       -- take the flight a step names: yours to switch on
			setHome = false,           -- set the hearthstone at a step's innkeeper: yours to switch on
		},
		help = {                       -- asking chat for help with a quest (Card.lua's "Ask for help")
			chat = "LookingForGroup",  -- the usual chat, first in the list: SAY, YELL, GROUP, GUILD or a channel's name (UI.Chats)
		},
		giver = {                      -- at a quest giver (GuideTalk.lua)
			auto = false,              -- auto accept and turn in: yours to switch on
			accept = true,             -- accept
			turnIn = true,             -- turn in
			gray = false,              -- include gray quests
			again = false,             -- include repeatable quests
		},
	},
})
ns.T = T
T.inside = ns   -- (Its parts, for the developer's own tools to read.)

ns.MEDIA ="Interface\\AddOns\\ShyQuest\\Media\\"

-- Levelling help: the guide, quests to pick up, zones to go to and the route's errands. Yours to turn on
-- (T.db.levelling); then below the top level, or at it while this character keeps it on (ns.char.topHelp). Without it
-- the card lists the quests you have. A dungeon run is a guide of its own and runs at any level.
function ns.AtTop()
	return GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
end

function ns.Levelling()
	if not T.db.levelling then return false end
	return not ns.AtTop() or (ns.char ~= nil and ns.char.topHelp == true)
end

-- The guide leads: the setting is on, and levelling help (or a dungeon run).
function ns.Following()
	if not T.db.guide.follow then return false end
	if ns.Levelling() then return true end
	local state = ns.char and ns.char.guide
	return state ~= nil and state.run ~= nil
end

-- Your route is shown: the quest window is on (Zone or Guide). Without it, nothing anywhere speaks of your route: no
-- place on a map wears its number, the list beside the map is your quests by zone (LogRows.lua).
function ns.Routed()
	return T.db.card.shown == true
end

-- Quests to pick up count as steps.
function ns.Pickups()
	return T.db.pickups and ns.Levelling()
end

-- The words for what you can do with a quest, a place, an errand or a guide step. Every menu row, hover hint and
-- button reads them from here, so one action has the same name on every surface.
--   take, takeAnyway, untake   it goes first on your route (R.Go, R.Take, R.TakeStep), and off again
--   now                        done where you stand: there is no place to be taken to
--   heading                    said in place of `take` on the stop that leads already
--   details                    the quest's page
--   map, unmap                 lit on the map with no route to it, and let go
--   goals, ungoals             a quest's objective lines in the quest window
--   screen, unscreen           the quest in the quest window and the tracker (the game's quest watch)
--   done, skip                 a step of your guide
--   later                      an errand put off (ns.NotNow says until when)
--   off                        an errand turned off for this character (R.Hush)
--   top, up, down, clear       the order of what you picked, and all of it dropped
--   options                    a hint for a click that opens a menu
--   keep, unkeep               a hint for a click that keeps a hover open, and closes it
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
	options = "Options", keep = "Keep this open", unkeep = "Close this", point = "Point the arrow here",
}

-- An errand's "Not now" row. `when` says at the row's right when it is offered again ("until next level").
function ns.NotNow(root, when, click)
	local entry = root:CreateButton(ns.SAY.later, click)
	if when then entry:SetDetail(when) end
	return entry
end

-- The Errands list (Card.lua, ErrandsRow) takes its switches from the files that own them:
--   ns.CardSwitch(section, write, kept)   write(root) adds the checkboxes. section: "quests" (stops for the quests
--                                   you have), "way" (stops worth making as you travel), "town" (stops in town),
--                                   "advice" (what the quest window suggests without sending you anywhere).
--                                   kept: the switch still acts without levelling help.
-- A checkbox's label is the stop (one to three words). Its detail says when it is offered.
ns.cardSwitches = {}
function ns.CardSwitch(section, write, kept)
	ns.cardSwitches[#ns.cardSwitches + 1] = { section = section, write = write, kept = kept == true }
end

-- A right-click menu on a frame of a HUD piece, opened from a row. The menu hangs from that row, and the row looks
-- pressed while the menu is open (Shy.HUD.RowMenu).
--   frame  what takes the click: the row itself, or a child of it (a mark, a line, a dial)
--   menu   function(root): writes the menu's rows
--   row    the whole row's frame, or a function returning it or nil (asked at each click). nil or false: no row,
--          the menu opens at the mouse (Shy.HUD.Menu)
-- With a row, the menu is opened by Shy.HUD.RowMenu at the click, which adds the row for that one open. The piece's
-- own options (box.menuOpts) are never written here.
-- A row function that finds no row (it returns nil) opens the piece's own menu at the mouse instead
-- (Shy.HUD.Act.Menu): there is no row to write a row's menu for. Only a frame is ever passed as the row.
-- (The checks before opening are Shy.HUD.Menu's own: not in Edit Mode, and only while the piece is in use.)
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
	-- (The gamepad's X opens the same menu.)
	if Shy.HUD.MenuOn then Shy.HUD.MenuOn(frame, Open) end
	frame:EnableMouse(true)
	frame:HookScript("OnMouseDown", function() box.wasDragged = false end)
	frame:HookScript("OnMouseUp", function(_, button)
		if button == "RightButton" then Open() end
	end)
end

-- ns.Long: the one rule for words that may be too long for their row, for every surface of ShyQuest.
--   1. Say less. A step's verb is its mark (! for accept, ? for turn in), so its words are the quest's name. Where
--      the row's title already is that name, the line is the verb alone. A parenthesised tail is a qualifier
--      ("(Suspicious Barrel)"): it is written dim after the name, so it is the part that goes to the next line.
--   2. Wrap, never cut. What is left wraps at a word break, as many lines as it takes, and the row grows. What is
--      at the right (a distance, a count, XP) stays on the first line.
--   3. No tooltip is the fix for cut words, and type is not shrunk to fit.
--   4. Two places are two facts. A guide named for two places ("16-18 Loch Modan/Stormwind") is said by its level
--      band and the one place the step is in, so the pair is never broken over two lines.
--   5. A caption of facts joined by a middle dot breaks at a dot. Too long for one line, its first line ends at a
--      dot and the next fact starts the second line (Card.lua: ZONE.Caption).
-- A surface applies 2 itself, since its rows have their own heights (Card.lua: ZONE.wrap, ZONE.More).
--   Long.Split(text) -> verb, name, tail   "Turn in A Dark Threat Looms (Suspicious Barrel)" ->
--                                          "Turn in", "A Dark Threat Looms", "Suspicious Barrel". nil for a part
--                                          the words do not have.
--   Long.Name(text) -> name                a step's words as a title: the quest's name alone. Other words unchanged.
--   Long.Step(line, named) -> words        a guide line's words for a row that shows its mark (ns.Bullet).
--                                          named: the row's title, lowercase, so the line does not repeat it.
--   Long.Guide(name, zone) -> words        a guide's name beside a step: "16-18 Loch Modan" for a step in Loch
--                                          Modan, "16-18" for a step in neither place. zone: the step's zone by
--                                          name, or nil. A guide named for one place is returned whole.
ns.Long = { verbs = { "Turn in ", "Accept " } }
function ns.Long.Guide(name, zone)
	local band, places = name:match("^(%d+%-%d+)%s+(.+)$")
	if not places then return name end
	-- (A note in brackets after the places, "(Undead)", is not a place.)
	places = places:gsub("%s*%b()%s*$", "")
	if not places:find("/", 1, true) then return name end
	zone = zone and zone:lower()
	if zone then
		for part in places:gmatch("[^/]+") do
			local place = part:match("^%s*(.-)%s*$")
			local low = place:lower()
			-- (A guide says "Redridge" for Redridge Mountains, "Stormwind" for Stormwind City.)
			if low ~= "" and (zone:find(low, 1, true) or low:find(zone, 1, true)) then return band .. " " .. place end
		end
	end
	return band
end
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
function ns.Long.Name(text)
	local verb, name = ns.Long.Split(text)
	return verb and name or text
end
function ns.Long.Step(line, named)
	if line.done or line.manual or not (line.mark == "pickup" or line.mark == "turnin") then return line.text end
	local verb, name, tail = ns.Long.Split(line.text)
	if not verb then return line.text end
	local dim = tail and (" " .. Shy.UI.Wrap(Shy.UI.colors.dim, "(" .. tail .. ")")) or ""
	if named and name:lower() == named then return verb .. dim end
	return name .. dim
end

local REBUILD_YARDS = 60     -- a log change this far from where the route was built chooses the stops again
local NOW_EVENTS = { QUEST_ACCEPTED = true, QUEST_TURNED_IN = true, QUEST_REMOVED = true, PLAYER_LEVEL_UP = true,
	PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_DEAD = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true,
	SUPER_TRACKING_CHANGED = true }
local BLOB_YARDS = 150       -- rebuild after moving this far while on the ground the route leads to
local FIGHT_YARDS = 250      -- moved this far in a fight: the route is built again
local REBUILD_GAP = 2        -- seconds: the route is built at most this often, whatever changed
ns.rebuildGap = REBUILD_GAP   -- (a test of the route's own rules sets it to none)
local PULSE = 0.25
ns.terrainSettle = 3         -- seconds the news of ways over the ground is gathered before one rebuild (a test sets it to none)
local STANDING_EVERY = 10    -- seconds between re-checks of reputation and professions

local stale, staleLog = true, true
-- (Only a journey came to be known since the last build: the rides alone are worked out again, Route.lua's
-- R.Rejourney. Any other reason builds it all.)
local journeyOnly = false
local guideStale = true   -- what the guide reads may have changed: it is asked again at the next build
local builtAt          -- when the route was last built
local now = false      -- the next build is all done at once: a change made by hand (ns.RefreshNow)
local staleStanding, standingAt = false, 0
local builtNorth, builtWest
local listeners, listenerNames = {}, {}
-- Why the next build is asked for. A build asked only for reasons whose change the route can see in what it reads
-- (KEYED: Route.lua, R.Same) may find nothing moved and keep the route as it stands. Any other reason, or none
-- said, builds it all (loose).
local asked = { loose = true, KEYED = {
	QUEST_LOG_UPDATE = true, BAG_UPDATE_DELAYED = true, PLAYER_REGEN_ENABLED = true,
	ZONE_CHANGED = true, ZONE_CHANGED_INDOORS = true, ZONE_CHANGED_NEW_AREA = true, SUPER_TRACKING_CHANGED = true,
	["a fight began"] = true, ["a fight is over"] = true, ["walked on"] = true, ["onto or off the leading ground"] = true,
	["where you are came to be known"] = true, gold = true,
} }
function asked.Note(why)
	if not asked.KEYED[why] then asked.loose = true end
end

-- Timing: every piece of work is a clock of the core's (Shy.Clocked round a frame's script, a lap by
-- hand through Shy.Clock(name):Lap), read in the task manager under this addon.

-- Listeners get fn(true, changes) after a rebuild, fn(false, measured) on each pulse between. changes is the
-- build's R.changes (what came, went, changed, whether the order moved), or nil when the listener wasn't
-- told of the build before it (two built before it was told): then all of it is to be taken as new.
-- measured: the stops' distances were measured again (false: the player is where they were, nothing in
-- the route moved; a pulse is still a pulse, for what keeps time by it).
local toldBuilt = {}
-- quiet: fn wants only a rebuild or a re-measure, not the pulses where neither came (most of them).
function ns.OnRoute(fn, quiet)
	listeners[#listeners + 1] = fn
	listeners.quiet = listeners.quiet or {}
	listeners.quiet[#listeners] = quiet or nil
	-- Named by the file that listens, for the timing.
	listenerNames[#listeners] = "redraw " .. ((debugstack(2, 1, 0) or ""):match("([%w_]+)%.lua") or #listeners)
end

-- One listener's error must not stop the others.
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

-- A new route is told to its listeners in their order, as many a frame as fit in SHARE: one frame never
-- pays for every redraw at once (the card, then the maps, the tracker, the arrow ...).
local SHARE = 3        -- ms of a frame
local telling          -- the next listener to tell of the route just built; nil once all are told
local teller = CreateFrame("Frame")
teller:Hide()
-- Work that can wait for a quiet frame (ns.Idle): what a likely next route will need, worked out before it is
-- (Route.lua, "Looking ahead of a change"). One piece a frame while there is any, as much as fits in SHARE;
-- never in a fight, while a new route is being told, nor in a frame that built or told one. ns.Idle(nil)
-- drops what waits: a new route has its own guesses.
local idle = { jobs = {}, busy = -1, pulsed = 0 }   -- (pulsed: when the pulse under way began, on the stopwatch)
local idler = CreateFrame("Frame")
idler:Hide()
idler:SetScript("OnUpdate", Shy.Clocked("frame: ahead of a change", function()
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

-- A re-measure goes to those told of the route as it stands.
-- (A build that took its frame's share already tells nobody in it: the card and the rest redraw from the
-- next frame on, so one frame never pays for the build and a redraw both.)
local function Tell(rebuilt, measured)
	if rebuilt then
		if #listeners == 0 then return end
		telling = 1
		if debugprofilestop() - idle.pulsed >= SHARE then
			idle.busy = GetTime()
			teller:Show()
		else
			TellOn()
		end
		return
	end
	local quiet = measured == false and listeners.quiet or nil
	for i = 1, telling and telling - 1 or #listeners do
		if not (quiet and quiet[i]) then Told(i, false, measured) end
	end
end

-- Called from ns.Apply when a setting changed.
local appliers = {}
function ns.OnApply(fn)
	appliers[#appliers + 1] = fn
end

-- What first asked for the rebuild coming (the timing's "rebuilt for"): an event, the file and line that
-- called ns.Refresh, or the pulse's own reason.
local staleWhy
local function Asked(why)
	if not stale then staleWhy = why end
	asked.Note(why)
	if why ~= "a journey came to be known" then journeyOnly = false end
end

-- Each faction's standing and each skill's rank, as one text (what the quests and the guide read of them).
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

-- Who asked for a rebuild without saying why: the file and line that called. The stack is read only while the
-- monitor looks closely (Shy.ClockDetail). It costs too much for every ask.
local function Asker()
	if not Shy.ClockDetail() then return "?" end
	local line = debugstack(3, 1, 0)
	if issecretvalue(line) or not line then return "?" end
	local file, at = line:match("([%w_]+%.lua)[\"%]]*:(%d+)")
	return file and (file .. ":" .. at) or "?"
end

-- Rebuild on the next pulse. `log`: the quest log changed too. `why`: what changed, for the timing.
function ns.Refresh(log, why)
	if not (stale or staleWhy) then staleWhy = type(why) == "string" and why or Asker() end
	asked.Note(why)
	journeyOnly = false
	stale, guideStale = true, true
	if log then staleLog = true end
	-- (Something changed besides a walk: what leads is chosen afresh.)
	if ns.Route then ns.Route.held = nil end
	-- (What the guide reads may have changed: what is kept by every ask is worked out again when next asked. What is
	-- kept by the guide's stamp waits for the guide to be read again: G.Refresh.)
	if ns.Guide then ns.Guide.asked = (ns.Guide.asked or 0) + 1 end
end

-- A change made by hand (a step ticked, a guide picked, a run begun or ended): built now, whatever the gap, so the
-- card, the arrow and the maps show it in the frame you clicked.
function ns.RefreshNow(why)
	ns.Refresh(nil, why)
	builtAt, now = nil, true
	ns.Pulse()
end

-- Rebuild on the next pulse for a change only the route's errands read (an aura, a fight): the guide stands.
function ns.RefreshRoute(why)
	if not (stale or staleWhy) then staleWhy = type(why) == "string" and why or Asker() end
	asked.Note(why)
	journeyOnly = false
	stale = true
end

-- The errands alone, on the next pulse: a loot the quests don't read, or a fight that only holds an errand
-- back. The guide and the stops stay.
local errandsStale = false   -- true, or "bags": only the bags changed (Route.lua, R.bagsOnly)
function ns.RefreshErrands()
	errandsStale = true
end
function ns.RefreshBagErrands()
	if not errandsStale then errandsStale = "bags" end
end
-- (Another part turned off or on: an errand of its, a sale by ShyBags, is fitted again with it or without it.)
Shy:On("SHY_SLEPT", function(a) if a ~= ns.T then ns.RefreshErrands() end end)
Shy:On("SHY_JOINED", ns.RefreshErrands)

-- Gold, as the errands weigh it (Shy.MoneyEdges). Each errand lists the prices it held your gold against, read
-- with Shy.Money(). A coin that crosses none changes nothing they show, and nothing runs for it.
--   ns.Weighed(owner, crossed) -> the owner's list, emptied, to put the prices in (copper: enough is >= it).
--                                 crossed(): a cache let go, before the errands are fitted again
local refits = {}   -- owner -> what runs when its gold is crossed (made once an owner)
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

-- QUEST_LOG_UPDATE arrived. The log is read on the next pulse (ns.Pulse), not in the event.
local logPending = false
-- A quest just accepted, until the log lists it. Building before that keeps its marker: the log
-- often fills in the frame after QUEST_ACCEPTED, and that news used to land inside the rebuild gap.
local AWAIT, awaiting = 2, {}
local hold = false   -- this pulse: an accept is not in the log yet, so the route is not built
-- Returns whether an accept is still missing from the log, and whether one just arrived there.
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

-- For a change that affects which quests are available.
-- Carried: on a flight, or aboard a boat, a zeppelin, an airboat or the tram (Shy.Way.Riding). No way to
-- walk is drawn then, and the route is worked out from where it lands.
function ns.Carried()
	return UnitOnTaxi("player") or Shy.Way.Riding() ~= nil
end

-- No trail to the next stop on the maps: carried, or walking an escort. Each draws its own line.
function ns.Trailless()
	return ns.Carried() or (ns.Escort ~= nil and ns.Escort.Walking() ~= nil)
end

-- On a flight. Nothing on the ground is yours to reach till it lands: what follows you on the way rests in the air.
-- ns.OnFlight(fn): fn() as one takes off or lands, by ShyWay's word or the game taking or giving back control.
function ns.Flying()
	return UnitOnTaxi("player") and true or false
end
ns.flightHeard = {}
function ns.OnFlight(fn)
	ns.flightHeard[#ns.flightHeard + 1] = fn
end

function ns.RefreshOffers()
	ns.Log.ForgetOffers()
	ns.Refresh()
end

-- In a fight the route is the one it had as it began (built then when a fight changes what it leads with):
-- nothing more is rebuilt or measured, what changes waits and is worked out once it is over, and the time is
-- spent letting go of what is kept for later (Shy.Memory). A ghost is led back to its body whatever else is
-- going on.
local tidied = false
local builtFighting = false   -- the route stands for a fight (built in one, or kept as a fight can't change it)
local fightBuilt = false      -- it was built in the fight: built again once the fight is over

-- The stops' distances again, unless the player is where they were last measured from, on the same route:
-- standing still, nothing in them can change (a way newly worked out rebuilds the route), and every one
-- is a way asked of the ground, four times a second.
local measured = {}
local marks = { {}, {} }   -- what the ground had cost when a build began and when it ended (Shy.Way.Mark)
local MEASURE_YARDS = 40    -- yards walked before every stop is measured again (each one asks the ground)
local MEASURE_EACH = 3      -- stops measured a pulse: a walk's new distances come over a few pulses, not in one
-- (measured.next: where the pass under way goes on; the card is told once it is done.)
-- (Keyed by the route that stands, R.built: one built over several frames is measured once it stands, not
-- credited with the pass made on the one before it meanwhile.)
local function Remeasure(W, R)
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
-- (Only the route's first few: they are what may come to lead. The rest wait for the next build.)
measured.FIRST = 4
function measured.slice()
	measured.next = measured.R.Measure(measured.next, MEASURE_EACH, measured.FIRST)
end

-- Another part of the same zone, or a door (ZONE_CHANGED, ZONE_CHANGED_INDOORS), builds the route again only
-- where the route reads it: another map under the player, or a guide that asks for an area by name
-- (Guide.lua, InArea). Home come to or left is the hearthstone's errand alone: the errands are fitted again.
-- within.Changed() says which, once for each change: the route, the errands.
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
	-- Not in the log yet: another pulse reads it. A build now would leave the marker where it was.
	local waiting, arrived = AcceptWaiting()
	if waiting and not arrived then
		logPending, hold = true, true
		return
	end
	local kind = L.delta and L.delta.kind or "changed"
	if kind == "counts" and not arrived then
		-- A kill or a drop that is not the last: the camp stays. The card's count is all that moves.
		if ns.Recount then ns.Recount() end
	elseif kind ~= "none" or arrived then
		-- A quest came or went, or an objective finished. Several of these in a few seconds are one
		-- route. An accept that just reached the log is the exception: the build already in the gap
		-- may have read the log before the quest was in it, so that one is built now.
		Asked("QUEST_LOG_UPDATE")
		stale, guideStale = true, true
		ns.Route.held = nil
		if arrived then builtAt = nil end
	end
end

-- Building in turns: TURN.ms per frame (TURN.urgent when the player acted), builder's driver advances turns.
local TURN = { ms = 3, urgent = 6 }
local job                    -- the build under way: what it was asked for, where it is, and what it has spent
local builder = CreateFrame("Frame")

-- The errands fitted again on the route as it stands (within the build's share of the ground: W.Budgeted).
-- Yields across frames via builder.driver if errand warmers or finders exceed TURN.ms, so Pulse never spikes.
local refitJob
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

-- A long piece of a build that can stop partway and go on in the next turn.
-- ns.Turned(state, over, fn, ...) runs fn(...) in a coroutine of its own. Inside it, ns.Pause(state.tag) hands the
-- turn back once over() says it is spent. Returns true and fn's results once fn is done; false while it waits, its
-- coroutine kept in state.co. The next call with the same state goes on where it stopped: fn and its arguments are
-- those of the first call. Without over, a call runs fn at once, or finishes the one that waits without stopping.
-- ns.Pause(tag) does nothing outside a job of that tag, and nothing in one run without over. state.every: the job
-- stops only at every so many of its pauses (its pieces are small; a test cuts at each one it takes).
-- (The game refuses a yield across a pcall, a sort or a gsub: ns.Pause is only called in plain loops, and a
-- job's coroutine is made under every pcall of the build.)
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
-- A route is worked out over a few frames, about TURN.ms of each: the guide read again, then what it puts off
-- (Choice.lua), then each quest's goal (Route.lua, R.Prepare), then the route itself, put in place whole and told.
-- Until then the card, the arrow and the maps keep the route that stands. Between turns the guide's live steps are
-- the ones it was built on: the build keeps its own (G.Take). Every turn is worked out from where the build began
-- (W.From): where the flight lands, or where you stood. What changes meanwhile is built after it, as one.
-- What you did yourself is built sooner: a quest turned in or taken, a death, a new zone (TURN.urgent a frame);
-- a click on a step, all of it in the frame you clicked (ns.RefreshNow).
-- (ns.turnMs: a test cuts at every step with 0, or none with math.huge.)

-- What the last choosing said (Choice.lua), kept with the route it stands under: one that changed nothing, with
-- nothing it reads moved since (R.Same), would choose the same. built: R.built then, false for none; forgotten:
-- R.forgotten then (its kept journeys).
local chosen = { built = false, forgotten = false }

-- In the air (a flight ShyWay knows: Shy.Way.Flight.Now) nothing the route reads can change before it lands, and
-- where it lands is known. The route is built once from there as it takes off, and kept: from then on the pulse
-- rests, and what is asked meanwhile is built as it lands. SHY_FLIGHT wakes it at a take-off, at a landing asked
-- for early and at a landing; so does the game giving you back control, or ShyWay turned off. A change made by
-- hand still builds (ns.RefreshNow).
-- built: the route stands on where this flight lands. ticker: the pulse's, nil while it rests. run: the pulse.
local aloft = { built = false, ticker = nil, run = nil }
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
-- (Whether the pulse rests now: for a test.)
function ns.PulseResting()
	return aloft.run ~= nil and aloft.ticker == nil
end

-- The end of a build: what it cost, told to the clocks, and what it made, to the listeners.
local function Built(J)
	refitJob = nil
	local R = ns.Route
	R.Prepare(nil)
	-- (A choosing on a walk alone weighs nothing: it stands for nothing.)
	if J.unasked or (J.decided and not J.chose and not J.held) then
		chosen.built, chosen.forgotten = R.built, R.forgotten
	else
		chosen.built = false
	end
	-- (A setting changed, ns.Apply: what shows changes though the stops are the same ones.)
	if ns.applied then
		ns.applied = nil
		if R.changes then R.changes.same, R.changes.whole = false, true end
	end
	-- (Set down after a flight or a boat: the route may be the one built for where it lands, but the pins around
	-- you were chosen where you were carried from. They are chosen again.)
	local carried = ns.Carried() and true or false
	if aloft.carried and not carried and R.changes then R.changes.same, R.changes.whole = false, true end
	aloft.carried = carried
	-- (Kept as it stands: there is nothing new to tell.)
	if not J.kept then Tell(true) end
	-- (Built on where the flight lands: it stands till it does.)
	if J.origin and J.origin.aloft and aloft.Flying() then aloft.built = true end
	Shy.Clock("rebuild, in all"):Lap(J.work)
	Shy.Clock("rebuild: read the log"):Lap(J.read - J.from)
	Shy.Clock("rebuild: the guide"):Lap(J.guideMs)
	Shy.Clock("rebuild: the route"):Lap(J.routeMs)
	-- (A slow turn is written down with what the ground did in the build: tiles read, texts unpacked, floor ms, the
	-- longest step. The route's share of the ground checks the clock between asks, not within one.)
	if J.longest >= Shy.HITCH.item then
		local before, after = marks[1], Shy.Way.Mark(marks[2])
		local made = R.changes
		Shy.Spike("rebuilt for: " .. (J.why or "?"), J.longest, ("%d turns, %.1f ms in all; log %.1f, guide %.1f, route %.1f ms; ground: %d tiles read, %d texts unpacked, floors %.1f ms, longest step %.1f ms; stops: %d came, %d went, %d changed%s%s"):format(
			J.turns, J.work, J.read - J.from, J.guideMs, J.routeMs, after.tiles - before.tiles, after.inflates - before.inflates,
			after.floorMs - before.floorMs, after.step, #made.added, #made.removed, #made.changed, made.moved and ", order moved" or "",
			made.why and (", first change " .. made.why) or ""))
	end
end

-- Hoisted runners for STEP.* so Turn allocates zero closures per frame.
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

-- Each step of a build, as one turn takes them. A step that fails ends the build: the route that stands stays.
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
-- (The errands asked again on the route as it stands: the same, and it stands; else it is all built.)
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

-- One turn of the build under way: true while there is more of it. With `budget`, that many ms.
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
-- (Each turn is taken through ns.BuildTurn: a test that watches the turns puts its own round it.)
ns.BuildTurn = Turn
builder.driver = Shy.Driver(builder, "frame: the route built in turns", function() return ns.BuildTurn() end)

-- A build begun: its first turn now, the rest a frame at a time. at: all of it now.
local function Begin(J, at)
	refitJob = nil
	job = J
	ns.Route.Prepare(nil)
	Shy.Way.Mark(marks[1])
	if ns.BuildTurn(at and math.huge or nil) then builder.driver:Wake() end
end
-- The build under way let go, before any of it was put in place (a click asks for one now).
local function Drop()
	refitJob = nil
	if not job then return end
	job = nil
	ns.Guide.held, ns.Guide.owed = nil, nil
	ns.Route.Prepare(nil)
end
-- (Whether a build is under way, the step it is at, and whether it is urgent: for a test that drives the frames itself.)
function ns.Building()
	if job then
		local A = job.phase == "route" and job.assembly
		return true, job.phase .. (A and (" " .. A.stage .. (A.sub and ("." .. A.sub) or "")) or ""), job.urgent or false
	end
	if refitJob then return true, "errands", false end
	return false
end

local function Pulse()
	local W, L, R = ns.World, ns.Log, ns.Route
	-- (In the air with the route built on where it lands, or with nowhere known to land: nothing to do till it does.
	-- The pulse rests.)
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
	-- (Carried a long way in a fight, by a portal or the stone: not the same ground, the route is built.)
	local carried = known and builtNorth and W.Between(W.north, W.west, builtNorth, builtWest) > FIGHT_YARDS
	if fighting and builtFighting and not carried then
		ReadLog()
		if Shy.Memory then
			-- (Timed apart from the rest of the pulse: the cleaning's step is the game's own work.)
			local from = debugprofilestop()
			if not tidied then
				tidied = true
				Shy.Memory.Tidy()
			end
			-- (A small step of the game's cleaning a pulse: a fight's garbage is not left for one long one after.)
			Shy.Memory.Step()
			Shy.Clock("pulse: tidied in a fight"):Lap(debugprofilestop() - from)
		end
		return
	end
	tidied = false
	-- (A fight begun or over: built now, whatever the gap, once; unless nothing waits and the fight can't
	-- change the route, when it stands: no errand to hold back as it begins, nothing built in it as it ends.)
	if fighting ~= builtFighting then
		local matters = (fighting and R.FightMatters()) or (not fighting and fightBuilt)
		-- A fight only holds an errand back, or lets it on again as it ends. That is the errand rows,
		-- not a new choosing of every stop (the hitch on a charge).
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
		-- Not carried (a flight, a crossing): the route is from where it lands, whatever passes below.
		-- (On the ground of the area it leads to, what there is to do is here: the route waits for the player
		-- to step off it, which R.Wandered says, or to go a good way.)
		-- On the lit ground, or just outside it, the route waits. A turn-in beside the work is not
		-- a reason to choose every stop again every minute of walking.
		local yards = (R.OnLead() or (ns.Ground and ns.Ground.Standing(true))) and BLOB_YARDS or REBUILD_YARDS
		if not ns.Carried() and W.Between(W.north, W.west, builtNorth, builtWest) > yards then
			-- The stops are chosen again, but what leads keeps leading unless another is clearly better
			-- (Route.lua, R.held): two near ones would trade the lead while you follow one.
			Asked("walked on")
			stale = true
			R.held = true
		end
		-- ... or onto the ground the leading stop stands on, or off it (cached while position and route stand).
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
	-- Reputation changes with every kill; re-weighing every zone that often costs too much.
	if staleStanding and GetTime() - standingAt >= STANDING_EVERY then
		staleStanding, standingAt = false, GetTime()
		-- (Every kill moves a reputation a little: only a standing gained or lost, or a skill's rank, changes
		-- what is on offer or what a step asks. Anything less builds nothing.)
		local now = ns.StandingText()
		if now ~= ns.standingWas then
			ns.standingWas = now
			L.ForgetOffers()
			Asked("standing changed")
			stale, guideStale = true, true
		end
	end
	ReadLog()
	-- An accept the log does not list yet: the route stays, and the next pulse reads the log again.
	if hold then return end
	-- (A change made by hand lets go of the build under way, and is built whole in this frame.)
	if now and job and stale then Drop() end
	if errandsStale and not stale then
		local bagsOnly = errandsStale == "bags"
		errandsStale = false
		Refit(W, R, bagsOnly)
	elseif stale and job then
		-- (A build is under way: what changed since is built after it, the two as one. The route that stands is
		-- measured meanwhile, as in the gap.)
		Tell(false, Remeasure(W, R))
	elseif stale and builtAt and GetTime() - builtAt < ns.rebuildGap then
		-- (What changed is built in a moment, with whatever else changes by then: a few steps and a few
		-- events are one route, the same on the card and both maps.)
		Tell(false, Remeasure(W, R))
	elseif stale then
		errandsStale = false
		-- (What you did yourself, a NOW_EVENT, is built in bigger turns; a click, all of it now: ns.RefreshNow.)
		local urgent, at = builtAt == nil, now
		now = false
		builtAt = GetTime()
		builtFighting, fightBuilt = fighting, fighting
		local askGuide = guideStale
		guideStale = false
		local why = staleWhy
		Shy.Clock("rebuilt for: " .. (why or "?")):Lap(0)
		staleWhy = nil
		-- A count, or the last drop of a quest: keep every other quest's stop. Walking far still chooses again.
		local reuse = (why == "QUEST_LOG_UPDATE" or why == "BAG_UPDATE_DELAYED")
			and not (builtNorth and known and W.Between(W.north, W.west, builtNorth, builtWest) >= REBUILD_YARDS)
		local from = debugprofilestop()
		if staleLog then
			L.ReadPlayer()
			L.Scan()
			staleLog = false
		end
		local read = debugprofilestop()
		-- (The rides alone, where only a journey came to be known and you haven't walked far since: R.Rejourney.)
		local rides = journeyOnly and not askGuide and known and builtNorth ~= nil
			and W.Between(W.north, W.west, builtNorth, builtWest) < REBUILD_YARDS
		journeyOnly = false
		stale = false
		builtNorth, builtWest = known and W.north or nil, known and W.west or nil
		-- (Asked again only when what it reads may have changed: a fight or an aura is nothing to the guide.)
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

-- Lifecycle

local LOG_EVENTS = {
	"QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN",
	"PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD",
}
-- These change which quests are available without changing the quest log.
local STANDING_EVENTS = { UPDATE_FACTION = true, SKILL_LINES_CHANGED = true }
-- (The quests tracked are the card's to show, not the route's to choose: Card.lua listens for them. Built for
-- them, the tracker's own arranging after each build asked for the next.)
local OTHER_EVENTS = {
	"ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED_INDOORS",
	"SUPER_TRACKING_CHANGED", "QUEST_POI_UPDATE", "BAG_UPDATE_DELAYED",
	-- The bags are read once a fight ends: a hunter's ammo changes them with every shot.
	"PLAYER_REGEN_ENABLED",
	-- A ghost is led back to its body (Death.lua).
	"PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
	-- Low-level quests tracked or not: gray ones come and go at their givers.
	"MINIMAP_UPDATE_TRACKING",
}

function T:OnLoad()
	ShyQuestCharDB = ShyQuestCharDB or {}
	ns.char = ShyQuestCharDB
	-- (The quest window was off until asked for: it is your quests' place now, so once it is on.)
	self:Once("window", function(db)
		if type(db.card) == "table" then db.card.shown = true end
	end)
	-- Schema 2 keeps guide progress by step id; older progress is dropped and found again from quests done.
	if type(ns.char.schema) ~= "number" or ns.char.schema < 2 then
		ns.char.guide, ns.char.guides = nil, nil
	end
	ns.char.schema = 2
	ns.char.hidden = ns.char.hidden or {}    -- quests the player hid
	ns.char.zones = ns.char.zones or {}      -- by map: true where the zone's other quests join the guide's (Route.lua, R.Extras)
	ns.char.kept = ns.char.kept or {}        -- quests outside the guide the player chose to keep
	ns.char.unoffered = ns.char.unoffered or {}   -- quests a giver was seen not to offer, by giver (Log.lua)
	ns.char.dropped = ns.char.dropped or {}  -- quests abandoned and not accepted again (Log.lua, L.Left)
	ns.char.had = ns.char.had or {}          -- items a quest in the log needs that the bags have held (Log.lua, L.Had)
	-- guideFull replaced guideOpen; carry the old value over.
	if ns.char.guideFull == nil and ns.char.guideOpen ~= nil then ns.char.guideFull = ns.char.guideOpen end
	ns.char.guideOpen = nil
	-- guide.takeFlights and giver.auto replaced these keys, whose saved "off" was only the old default.
	self.db.guide.flights = nil
	self.db.giver.on = nil
	-- Creatures' and objects' tooltips are one switch.
	self.db.hover.objects = self.db.hover.units
	-- The game's own quest markers stay off (the map's "Show Quest Objectives": its pins and areas on the
	-- map, the buttons beside the quest log's rows and the tracker's quests): ours stand in those places.
	Shy.Hold("questPOI", "0")
	ns.FriendPlates()
end

-- Friendly NPCs' nameplates on while quest nameplates are marked: the NPC for your next step wears its mark on one,
-- and the game ships them off. With every nameplate turned off (the game's key for all of them), theirs go too.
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
	-- A start picked on the first page before this was in: the quest window and its way, as that start has them (the
	-- guide is set up by now, so whether one fits can be asked).
	local style = Shy.Pended("quests")
	if style then
		self.db.card.shown = true
		self:SetQuestStyle((style == "guide" and not self:HasGuide()) and "zone" or style)
	end
	-- (Recommended's: our tracker, the objectives list redesigned, no quest window.)
	if Shy.Pended("objectives") then
		self.db.card.shown = false
		self.db.look.on = true
	end

	local events = CreateFrame("Frame")
	for _, event in ipairs(LOG_EVENTS) do events:RegisterEvent(event) end
	for _, event in ipairs(OTHER_EVENTS) do events:RegisterEvent(event) end
	Shy.Entered(events)
	for event in pairs(STANDING_EVENTS) do events:RegisterEvent(event) end
	local isLog = {}
	for _, event in ipairs(LOG_EVENTS) do isLog[event] = true end
	local bagsInFight = false   -- the bags changed in a fight: read when it ends
	events:SetScript("OnEvent", function(_, event, ...)
		if event == "PLAYER_REGEN_ENABLED" then
			if not bagsInFight then return end
			bagsInFight, event = false, "BAG_UPDATE_DELAYED"
		end
		ns.Route.Heard(event, ...)
		-- What the player did or where they are is built at once; the rest (the log filling, the bags, the
		-- ground's news) waits for the gap.
		-- (A build under way then goes on in bigger turns: the one after it, with this in, comes sooner.)
		if NOW_EVENTS[event] then
			builtAt = nil
			if job then job.urgent = true end
		end
		if event == "PLAYER_LEVEL_UP" then
			-- The top level reached: levelling help goes (the new level shows the frame after the event).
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
			-- Often nothing changed (opening a gossip, a loot). Read on the next pulse, not in this frame.
			logPending = true
			return
		elseif event == "BAG_UPDATE_DELAYED" then
			-- In a fight nothing the route shows waits on the bags, and a hunter's shots change them every second
			-- or two. They are read once, as the fight ends.
			if InCombatLockdown() then
				bagsInFight = true
				return
			end
			-- (Only what the quests or the guide read asks the guide again: loot of any other kind is the
			-- errands', and only the route is built again for them.)
			if not ns.Log.BagsChanged() then
				-- A vendor trash looted, a stack counted: the errands may come or go. The route's stops do not.
				-- (No reason is noted: one is for a rebuild, and this isn't one. Left, it would name the next.)
				ns.RefreshBagErrands()
				return
			end
		elseif event == "PLAYER_ENTERING_WORLD" then
			-- The log refills after a loading screen; that isn't progress.
			ns.Log.Hush()
			ns.Log.BagsChanged()
			ns.NoteDoor()
			within.Changed()
		elseif event == "ZONE_CHANGED_NEW_AREA" then
			within.Changed()
		elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
			-- (A part of the zone the route reads nothing of: it stands. A walk builds it as anywhere.)
			local route, errands = within.Changed()
			if not route then
				if errands then ns.RefreshErrands() end
				return
			end
		elseif STANDING_EVENTS[event] then
			staleStanding = true
			return
		elseif event == "MINIMAP_UPDATE_TRACKING" then
			-- (Sent for herbs and ore too: only low-level quests change what is on offer.)
			if not ns.Log.GrayChanged() then return end
		elseif event == "QUEST_POI_UPDATE" then
			-- New quest areas: the stops may be the same ones, but the maps draw them again and ask for
			-- the areas that were a miss (Ground.AreasSent).
			ns.applied = true
		end
		Asked(event)
		ns.Refresh(isLog[event], event)
	end)
	aloft.run = Shy.Clocked("pulse: each quarter second", Pulse)
	aloft.Wake()
	-- (A take-off, a landing asked for early, a landing: built once for it. The game giving control back, or ShyWay
	-- turned off, wake it too: the pulse finds out for itself whether it is still in the air.)
	-- (Told only as you go up or come down: the game and ShyWay each say so, and an early landing changes neither.)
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
	-- The guide's words have the theme's colors written into them: on a theme change they are colored again and
	-- the route told again, for whatever writes colors into its words. The stops stand: nothing a color changes
	-- is chosen again.
	Shy:On("SHY_THEME", function()
		if ns.Route and ns.Route.Recolor and ns.Route.Recolor() then Tell(true) end
	end)
	-- A way over the ground that was being worked out is known (World.lua): what is nearest may have changed.
	-- (They come a second apart while a trip's ways are worked out: those that come within terrainSettle seconds
	-- of each other are one measuring of the first stops, a few a pulse. The route is built for the reasons in
	-- Pulse, not for these: but for a journey of it that was still being worked out when it was built.)
	local settling = false
	local function Settled()
		settling = false
		-- Ways refined: the yards change, and the lines (each map lays its own again). What leads does
		-- not: the stops are measured again, a few a pulse, and keep their order.
		measured.north, measured.next = nil, nil
		ns.JourneyKnown()
	end
	Shy:On("SHY_TERRAIN", function()
		if settling then return end
		settling = true
		C_Timer.After(ns.terrainSettle, Settled)
	end)
end

-- The route was built on a journey not yet known (R.journeysOpen): built again as for a walk, what leads kept,
-- so its rides are the ones the journey has now. Asked by the ground the moment a walk that journey waits on is
-- known (Shy.Way.Journey's `done`), at the next pulse; and with the news of the ways, once that has settled.
-- (On the news alone the card stood on a walk for three seconds and more before its flight came.)
function ns.JourneyKnown()
	if ns.Route.journeysOpen and not stale then
		Asked("a journey came to be known")
		stale, journeyOnly = true, true
		ns.Route.held = true
	end
end

-- One part drawn again. A part that fails is said, and the rest still draw.
local function ApplyPart(fn)
	if not fn then return end
	local ok, err = pcall(fn)
	if not ok then geterrorhandler()(err) end
end

-- Applies every setting live: rebuilds the route and redraws.
function ns.Apply()
	Shy:Fire("SHY_SWITCH", "shyquest")   -- the quest window's switch in layout mode follows its setting
	ns.wasLevelling = ns.Levelling()
	builtAt = nil   -- (a setting changed: shown at once)
	ns.applied = true   -- (... and drawn whole, though the route comes out the same)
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

-- For other addons (ShyCore's immersion step and section). Each change applies live, as the options do.
--   T:QuestStyle() / T:SetQuestStyle(style)    "guide": the levelling guide leads; "zone": quests by zone
--   T:InstantTurnIn() / T:SetInstantTurnIn(on) accept and hand in at quest givers (GuideTalk.lua)
--   T:HasGuide()                               a guide is live or one fits this character's level
--   T:WaypointArrow() / T:SetWaypointArrow(on) the arrow on screen that follows your steps (Arrow.lua);
--                                              the character's own, not a profile's
--   T:ArrowSample(parent, widest)              that arrow as a picture for a picker, as the screen shows it: a frame
--                                              with :Set(on); widest: the most room its plate gives the words
-- Turned off with no reload: the waypoint arrow put away (it is the character's, not a setting); back as it was on.
-- Friendly NPCs' nameplates let go as well, held again on waking.
function T:OnSleep()
	-- (The character's own switches kept as they were, so waking gives back exactly them.)
	local char = ns.char
	self.arrowWas = char and { on = char.arrow, off = char.arrowOff } or nil
	if self:WaypointArrow() then self:SetWaypointArrow(false) end
	Shy.Hold("nameplateShowFriendlyNpcs", nil)
end

function T:OnWake()
	local was, char = self.arrowWas, ns.char
	self.arrowWas = nil
	if was and char then
		char.arrow, char.arrowOff = was.on, was.off
		if self:WaypointArrow() and ns.Apply then ns.Apply() end
	end
	ns.FriendPlates()
end

function T:WaypointArrow()
	return ns.Arrow ~= nil and ns.Arrow.Following()
end

function T:SetWaypointArrow(on)
	local arrow = ns.Arrow
	on = on and true or false
	if not (arrow and ns.char) or arrow.Following() == on then return end
	arrow.Follow(on)
end

function T:ArrowSample(parent, widest)
	local arrow = ns.Arrow
	return arrow and arrow.Sample and arrow.Sample(parent, widest) or nil
end

-- T:Go(map, x, y, title [, shared])   lead somewhere now (x, y: shares of the map): the place goes first in
--                          the route under its name, and the arrow points the way. (No game pin is set: it would
--                          stand over what is marked there and take its clicks.) shared: { by = name, class = token } for a place someone suggested: the
--                          route says whose it is and its trail wears their class's color.
--                          False where the game takes no waypoint on that map.
local MAP_SHARE = 10000     -- a route's places are x, y in ten-thousandths of a map
function T:Go(map, x, y, title, shared)
	local plan = ns.Plan
	if not (plan and ns.char and map and C_Map.CanSetUserWaypointOnMap(map)) then return false end
	plan.Go({ map = map, x = x * MAP_SHARE, y = y * MAP_SHARE, title = title, from = "way",
		by = shared and shared.by, class = shared and shared.class })
	return true
end

-- T:Lead(place) -> id      a stop another addon leads you to, ahead of the rest of your route (Plan.lua):
--                          place = { map, x, y (shares of the map), title, owner (one stop for each), ink (a key of
--                          Shy.Theme.SIGN: its row, rides, trail and arrow wear it), caption (its caption's words,
--                          before "· 1 OF 2"), line (under its name) }. Dropped, the rest of the route is as it was
-- T:LetGo(id)              that stop off your route, the rest untouched
-- T:Led(owner) -> id, place   the owner's stop on your route (after a reload too), or nil
-- Bus: SHY_ROUTE_LEFT (id, owner, why) as it leaves: "reached", "back" (Back to guide), "removed" (by hand), "replaced".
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

function T:Led(owner)
	local stop = ns.Plan and ns.char and ns.Plan.Led(owner)
	if not stop then return nil end
	return stop.id, { map = stop.map, x = stop.x / MAP_SHARE, y = stop.y / MAP_SHARE, title = stop.title, owner = stop.owner,
		ink = stop.ink, caption = stop.caption, line = stop.line }
end

-- A tour: one stop of your route that goes round several places of a map, a place at a time (Plan.lua). The card
-- leads to each: near a place it is checked and the next one leads; its menu goes on or stops looking.
-- T:Tour(map, places, title [, opts])   places: { x, y, ... } shares of the map, in the order gone to; opts.npc: the
--                          creature looked for; opts.walks: the places run along its path. False where the game
--                          takes no waypoint on that map. One tour at a time
-- T:Touring()              the tour on: { map, npc, title, at, walks, places = { { x, y, done }, ... } }, or nil
-- T:TourNext()             on to its next place; past the last it ends
-- T:TourEnd([why])         it leaves your route ("stopped" unless told: "found")
-- Bus: SHY_ROUTE_TOUR (why, title, places, walks): "start", "next", "checked" (every place), "found", "stopped",
-- "left" (its stop was taken off your route).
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

-- T:ItemSources(item)     where an item comes from, nearest first: { kind = "npc" | "object" | "vendor", id, name,
--                          chance, level, map, x, y (shares of the map), yards } each; nil where the data doesn't know it
-- T:Nearest(kind)          the nearest town service of a kind the finder lists ("auction", "repair", "inn" ...):
--                          { name, map, x, y, yards }; nil with none on this continent
-- T:Find(text)             opens the finder on a search
-- T:FindPlaces(text)       the finder's search with each result placed, for another addon's own list: your route's
--                          stops, then places, quests, creatures, objects and items. { group (its heading's words), kind,
--                          name, detail, map, x, y (shares of the map), yards } each
function T:FindPlaces(text)
	local find = ns.Find
	return find and find.Places and find.Places(text) or {}
end

function T:ItemSources(item)
	local find = ns.Find
	return find and find.Sources and find.Sources(item) or nil
end

-- T:FarmAt(item, map, x, y, who [, npc])   leads to where you farm now (as :Go), named for the item and `who` it is
--                          from: the ground you farm on is lit in the finder's color (a search result kept on the
--                          map lets go), and the stop stays while you are there. npc: you farm that creature (all
--                          it drops; item, if given, the one of them you count): its own ground. T:EndFarm() when
--                          the farming ends
-- T:FarmKey(item [, npc])   what the farm is known by: in SHY_FARM_GROUND (key, on) and T:FarmGroundYards(key)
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
	-- (What you farm is what the maps light from now: a search result kept there before lets go.)
	if ns.LetGo then ns.LetGo() end
	plan.Go({ map = map, x = x * MAP_SHARE, y = y * MAP_SHARE, title = title, from = "way", farm = ns.Route.FarmKey(item, npc) })
	return true
end

function T:FarmKey(item, npc)
	return ns.Route.FarmKey(item, npc)
end

-- T:FarmGroundYards(key)   how far you are from the nearest spawn of the ground you'd farm on (R.FarmGround),
--                          straight; nil off its continent. Cheap: ShyFarm asks it as you stop moving.
function T:FarmGroundYards(key)
	local route = ns.Route
	return route and route.FarmGroundYards and route.FarmGroundYards(key) or nil
end

function T:EndFarm(key)
	if ns.Plan and ns.char then ns.Plan.EndFarm(key) end
end

-- T:FarmSpot(item, left [, npc])  where to farm: the heart of the best camp you can farm (Route.lua's R.FarmSpot:
--                          spawns, drop chance, the walk, your level; no vendors, guards, or elites while a plain
--                          one drops it); left: how many you still want; npc: that creature's camps alone.
--                          { map, x, y, yards, among, name, chance, id }
function T:FarmSpot(item, left, npc)
	local route = ns.Route
	return route and route.FarmSpot and route.FarmSpot(item, left, npc) or nil
end

-- T:Farmable(text [, kinds])   what you could farm whose name holds `text`: items had from creatures you could farm
--                          or from nodes, and those creatures; never townsfolk, guards, vendors, quest givers or
--                          places. kinds: { item = true, creature = true } (both when nil). Prefix matches first:
--                          { kind = "item" | "creature", id, ids (one name, every ID), name, level, from, chance } each
-- T:FindFarm([opts])       opens the finder on what to farm: the best farms for you, your favorites and a search of
--                          what you could farm. opts.pick(kind, id): told what was picked, in place of farming it
--                          (the finder closes); opts.close: it closes after a pick anyway
local EMPTY = {}
local npcCache, npcCount, NPC_MOST = {}, 0, 2000
if Shy.Memory then
	Shy.Memory.Cache("Quest API: creature records", function()
		wipe(npcCache)
		npcCount = 0
	end, function() return npcCount end)
end

function T:Farmable(text, kinds)
	local farmable = ns.Farmable
	return farmable and farmable.Search(text, kinds) or EMPTY
end

function T:FindFarm(opts)
	if ns.Find and ns.Find.Farm then ns.Find.Farm(opts) end
end

-- T:CampsOf(npc)           every camp of a creature on every continent, thickest first, from no one place (Route.lua's
--                          R.CampsOf): { map, x, y, continent, north, west, supply, spawns } each; empty where it stands nowhere
function T:CampsOf(npc)
	local route = ns.Route
	return route and route.CampsOf and route.CampsOf(npc) or EMPTY
end

-- T:Npc(npc)               what the data says of a creature: { name, minLevel, maxLevel, rank, title, quests } or nil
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

-- T:NpcBrief(npc)          returns name, minLevel, maxLevel, rank, title, hasQuests without allocating a wrapper table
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

-- T:Yards(map, x, y)      how far a place (x, y shares of the map) is from you, straight; nil on another continent
function T:Yards(map, x, y)
	local W = ns.World
	return W and map and W.Distance(map, x * 10000, y * 10000) or nil
end

function T:Nearest(kind)
	local find = ns.Find
	return find and find.Nearest and find.Nearest(kind) or nil
end

-- On ShyPanel's info bars: a right click on mail leads you to the nearest mailbox.
if Shy.Panel then Shy.Panel.Add({ id = "mail", actions = { { key = "mailbox", text = "Lead me to a mailbox", order = 10,
	click = function()
		if Shy.addons.Quest ~= T then return end
		local at = T:Nearest("mail")
		if at then T:Go(at.map, at.x, at.y, at.name) end
	end } } }) end

function T:Find(text)
	if ns.Find then ns.Find.Toggle(true, text) end
end

-- How you quest, one choice in two ways of showing it. "quests": your quests, in our tracker (Objectives.lua), the
-- simple one, and no levelling help. "zone": the quests where you are, in route order; "guide": your leveling guide
-- leads. Those two are the quest window, the whole of it. With the window off it is your quests, whatever else is set.
function T:QuestStyle()
	if not self.db.card.shown then return "quests" end
	if ns.Following() then return "guide" end
	return ns.Levelling() and "zone" or "quests"
end

-- At the top level the guide is this character's to take back or put away (levelling help, ns.char.topHelp);
-- the other characters' style stays as it is, unless the guide is asked for and was off for all.
function ns.SetTopHelp(on)
	if not ns.char then return end
	ns.char.topHelp = on and true or nil
	ns.Apply()
end

-- The window it shows in: our tracker for your quests, the quest window for Zone and Guide. True when it changed.
local function Shows(db, style)
	local window = style ~= "quests"
	if db.card.shown == window and (window or db.look.on) then return false end
	db.card.shown = window
	if not window then db.look.on = true end
	return true
end

function T:SetQuestStyle(style)
	-- (The window first: Zone and Guide are the quest window's, your quests our tracker's.)
	local shown = Shows(self.db, style)
	-- Your quests alone: levelling help off, a dungeon run ended. Any other way turns it on.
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
	-- Zone mode ends a dungeon run (Run.lua), the guide kept where it was.
	if not follow and ns.char and ns.char.guide and ns.char.guide.run and ns.Guide.EndRun then ns.Guide.EndRun(false, true) end
	self.db.guide.follow = follow
	ns.Apply()
end

-- Guided again, from the simple tracker or for a run: the quest window, your guide's way or the zone's (the way you
-- had it, unless said). At the top level this character takes the help back.
function ns.ToGuided(style)
	style = style or ((T.db.guide.follow and T:HasGuide()) and "guide" or "zone")
	T:SetQuestStyle(style)
	if ns.AtTop() and not ns.Levelling() then ns.SetTopHelp(true) end
end

function T:InstantTurnIn()
	return self.db.giver.auto == true
end

function T:SetInstantTurnIn(on)
	on = on and true or false
	if self.db.giver.auto == on then return end
	self.db.giver.auto = on
	ns.Apply()
end

-- The guides load at login; before that there is no answer and none is claimed.
-- Dungeons, by instance map, for the maps' dungeon journal (Run.lua):
--   :DungeonQuests(map)   the dungeon's quests: { { id, name, state, level, needs } }; nil where your guides have none
--   :DungeonPlan(map)     the same quests with who gives and takes each and where, what each waits on and asks
--                         for, and how the run stands (Run.Plan); nil where your guides have none
--   :RunDungeon(map) / :StopDungeon() / :Running()   its run started, ended, and the map of the one being run
--   :DungeonDoor(map)     its way in: { map, x, y }
-- Bus: SHY_DUNGEON_RUN (map | nil) as a run starts or ends.
function T:DungeonQuests(map)
	return ns.Run and ns.Run.Quests and ns.Run.Quests(map) or nil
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

-- The rare creatures on a map, for the world map (ShyMaps): { { id, name, level ("level 24 rare"), low, high, rank,
-- points = { x, y, ... } (0 to 9999, each a place it turns up), path = { { x, y, ... } a stretch it walks } or nil,
-- display (the look it wears, for a model) } }.
function T:Rares(map)
	return ns.Data and ns.Data.Rares and map and ns.Data.Rares(map) or {}
end

function T:UnitTag(unit)
	return ns.UnitTag and unit and ns.UnitTag(unit) or nil
end

-- Town services, for the world map: ShyMaps draws them with its own places and lists their switches in its menu.
-- T:ServiceKinds() -> { { kind, label, vendor } } in the menu's order; vendor: one of the lesser shops
-- T:ServiceOn(kind), T:SetServiceOn(kind, on)
-- T:Services(map) -> { { kind, name, what, x, y (shares), picture } } of the kinds switched on. Don't change it
-- Bus: SHY_TOWN_SERVICES as the kinds switched on change (here, in the finder or on the map's menu).
local VENDORS = { food = true, reagents = true, poisons = true, ammo = true, trade = true }
function T:ServiceKinds()
	local out = {}
	for _, kind in ipairs(ns.SERVICES or {}) do
		out[#out + 1] = { kind = kind, label = ns.KEPT and ns.KEPT[kind] or kind, vendor = VENDORS[kind] == true }
	end
	return out
end

function T:ServiceOn(kind) return T.db.services[kind] == true end

-- (Off is false, not nil: the default would bring it back.)
function T:SetServiceOn(kind, on)
	T.db.services[kind] = on == true
	ns.Apply()
end

function T:Services(map)
	return ns.Services and map and ns.Services(map) or {}
end

-- The same, for every kind of service whatever the map's switches say.
function T:Places(map)
	return ns.Places and map and ns.Places(map) or {}
end

-- T:PinOn(map, x, y) -> whether a numbered pin of your route stands on a place (shares) of the world map: its badge
-- wears what is there, so draw nothing of yours under it. T:PinsSaid() -> a number that moves with where those pins
-- stand. Bus: SHY_QUEST_PLACES as the route is drawn again (they may have moved).
function T:PinOn(map, x, y)
	return ns.PinOn ~= nil and ns.PinOn(map, x, y)
end

function T:PinsSaid()
	return ns.PinsSaid and ns.PinsSaid() or 0
end

-- T:Going(map, x, y) -> whether a place (shares) is a stop of your route; T:Ungo(map, x, y) takes it off.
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

-- Hides a quest for this character (the data can list quests a server doesn't have).
function ns.HideQuest(id, title)
	ns.char.hidden[id] = true
	T:Print(("hid |cffffffff%s|r. Show hidden quests again in the options."):format(title or "that quest"))
	ns.RefreshOffers()
end

function ns.UnhideAll()
	wipe(ns.char.hidden)
	ns.RefreshOffers()
end

-- The dungeons the guides have steps for on this character's faction, lowest first
-- (Data/Routes.lua, Data/Dungeons.lua). Their steps show when enabled in guide.dungeons.
function ns.Detours()
	local out, side = {}, ns.Log.Side()
	local whose = ns.data.routeInfo and ns.data.routeInfo.dungeons or {}
	for _, dungeon in ipairs(ns.Data.Dungeons()) do
		local sides = whose[dungeon.short]
		if sides and (side == "" or sides:find(side, 1, true)) then out[#out + 1] = dungeon end
	end
	return out
end

function ns.Detour(short)
	for _, dungeon in ipairs(short and ns.Detours() or {}) do
		if dungeon.short == short then return dungeon end
	end
end

-- Records a dungeon's entrance: the last open-world position before a loading screen into it,
-- by instance map. No client table has the entrances of this client's new dungeons.
function ns.NoteDoor()
	local W = ns.World
	local _, kind, _, _, _, _, _, instance = GetInstanceInfo()
	if kind ~= "party" or not instance or not W.lastMap or not W.x then return end
	T.db.doors[instance] = { W.lastMap, W.x, W.y }
end

-- ShyGroup integration over the bus, by instance map:
--   SHY_GROUP_WANTED (map)   fired here: the player wants a group; ShyGroup starts that run.
--   SHY_GROUP_RUN (map)      from ShyGroup: a run started; its quests are added to the guide.
function ns.CanRecruit(dungeon)
	return dungeon ~= nil and dungeon.map ~= nil and Shy.addons.Group ~= nil
end

function ns.Recruit(dungeon)
	Shy:Fire("SHY_GROUP_WANTED", dungeon.map)
end

-- A group for a quest, in your log or not taken yet: ShyGroup starts a run named after it, listed under its zone in
-- the Group Finder. zones: the stop's map, then the maps it is in, up to the continent (a town's quest is listed
-- under the town's zone). level, minLevel: the quest's.
--   SHY_GROUP_WANTED (nil, { name, quest, zone, zones, size, level, minLevel })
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

Shy:On("SHY_GROUP_RUN", function(map)
	local db = T.db and T.db.guide
	if not map or not db or not db.follow then return end
	for _, dungeon in ipairs(ns.Detours()) do
		if dungeon.map == map and (db.dungeons[dungeon.short] ~= true or ns.Snoozed(dungeon.short)) then
			db.dungeons[dungeon.short] = true
			ns.Unsnooze(dungeon.short)
			T:Print(("added the quests for |cffffffff%s|r to your guide. Switch it off in |cff888888/shy quest|r to drop them."):format(dungeon.name))
			ns.Apply()
		end
	end
end)

-- Dungeon readiness. A dungeon's steps are in the guide when it is ticked, or, with the plan
-- "ready", once you are at its level as the game suggests it; never while it is put off
-- ("Not now" on a step of it: for a couple of hours, until a level, or for good).
local ranges   -- instance map -> { low, high }, the Group Finder's suggested levels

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

-- The levels a dungeon is for: the game's suggestion where it has one, else the guides' data.
function ns.DungeonRange(dungeon)
	local r = dungeon.map and Ranges()[dungeon.map]
	if r and r.low > 0 then return r.low, r.high > 0 and r.high or dungeon.high end
	return dungeon.low, dungeon.high
end

-- Ready for a dungeon: at its level.
function ns.DungeonReady(dungeon)
	local low, high = ns.DungeonRange(dungeon)
	local level = UnitLevel("player")
	return level >= low and (high == 0 or level <= high)
end

-- Why a dungeon is put off ("until level 18", "for 2 h"), or nil. A snooze that has run out ends here.
function ns.Snoozed(short)
	local snoozed = ns.char and ns.char.snoozed
	local s = snoozed and snoozed[short]
	if not s then return nil end
	if s.always then return "for good" end
	if s.level then
		if UnitLevel("player") >= s.level then
			snoozed[short] = nil
			return nil
		end
		return "until level " .. s.level
	end
	local left = (s.till or 0) - time()
	if left <= 0 then
		snoozed[short] = nil
		return nil
	end
	return "for " .. (left >= 3600 and (math.ceil(left / 3600) .. " h") or (math.ceil(left / 60) .. " min"))
end

-- How long a dungeon can be put off: a while, or until a level. ns.LaterChoices(dungeon) lists them for it as
-- { key, text, seconds or level }: the whiles, then your next level, the one after, and the dungeon's lowest when
-- that is further off (never past the level cap). ns.LATER is the while picked until you pick another.
local WHILES = {
	{ key = "30m", seconds = 1800, text = "For 30 minutes" },
	{ key = "1h", seconds = 3600, text = "For an hour" },
	{ key = "2h", seconds = 7200, text = "For 2 hours" },
	{ key = "4h", seconds = 14400, text = "For 4 hours" },
	{ key = "1d", seconds = 86400, text = "For a day" },
}
ns.LATER = "2h"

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

-- Puts a dungeon off by one of its LaterChoices (`key`; one it doesn't have is ns.LATER). `quiet`: nothing said and
-- the guide not laid again (the caller does both). Returns the choice.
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

-- how: "hours" (the usual while), "level" (until `level`), "off" (for good, whatever the plan; ticking it in the
-- options brings it back). `quiet`: as SnoozeFor's.
function ns.Snooze(dungeon, how, level, quiet)
	if how ~= "off" and how ~= "level" then return ns.SnoozeFor(dungeon, ns.LATER, quiet) end
	ns.char.snoozed = ns.char.snoozed or {}
	if how == "off" then
		T.db.guide.dungeons[dungeon.short] = nil
		ns.char.snoozed[dungeon.short] = { always = true }
		if not quiet then
			T:Print(("took the quests for |cffffffff%s|r out of your guide. Tick it in the options to put them back."):format(dungeon.name))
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

-- Whether a quest is one of a put-off dungeon's. Its steps are out of the guide (DungeonOn); one already in
-- the log, or offered nearby, is no stop of the route either until the dungeon is back.
function ns.PutOff(id)
	local snoozed = ns.char and ns.char.snoozed
	if not (snoozed and next(snoozed)) then return false end
	local short = ns.Guide.DungeonOf(id)
	return short ~= nil and ns.Snoozed(short) ~= nil
end

-- Whether a dungeon quest's work waits for its dungeon. A dungeon is a mode of its own: questing never leads
-- into one, nor offers its quests, until you say so. That is while its run is on (Dungeon mode), or once you
-- added it to your guide when asked (ns.DungeonAlong). One that is put off waits too.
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

-- Whether a dungeon is in because it was ticked (not only for being at your level).
function ns.DungeonTicked(short)
	local db = T.db.guide
	return db.dungeonPlan ~= "never" and db.dungeons[short] == true and not ns.Snoozed(short)
end

-- A level gained, or a snooze run out, can change which dungeons are in: the guide is laid again.
do
	local function Rethink()
		if not (T.db and T.db.guide and ns.char) then return end
		if T.db.guide.dungeonPlan == "ready" or next(ns.char.snoozed or {}) then ns.Apply() end
	end
	local watch = CreateFrame("Frame")
	watch:RegisterEvent("PLAYER_LEVEL_UP")
	watch:SetScript("OnEvent", function() C_Timer.After(0, Rethink) end)
	C_Timer.NewTicker(60, Shy.Clocked("guide: a dungeon's snooze looked at", function()
		local snoozed = ns.char and ns.char.snoozed
		if not snoozed then return end
		for short in pairs(snoozed) do
			if not ns.Snoozed(short) then
				Rethink()
				return
			end
		end
	end))
end

-- Commands: /shy quest <word>. The ones with no help line copy a report and aren't listed.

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
	T.db.card.shown = not T.db.card.shown
	ns.Apply()
end)

-- Gathering quest data for the addon's own files: the server survey and givers' lists. Off for players.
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
	-- word -> the report's title, and who writes it.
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
