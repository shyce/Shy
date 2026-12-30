-- Our world map, in a window. It replaces Blizzard's while it's switched on. This file has the addon's
-- defaults, its API for other addons, the map's menu and a few helpers the other files share.
--
-- The view (View.lua) is the part that draws the map. It's usually in the window, but with the window closed it can also
-- lie faintly over the whole screen (the "overlay"). A place on a map is given in map shares: x and y from 0 to 1.
--
-- API (Shy.addons.Maps):
--   :IsOn()          whether this map is switched on
--   :View()          the view, or nil while it's off. It has the methods of Blizzard's map canvas that our addons use:
--                    GetCanvas(), GetCanvasContainer(), GetCanvasScale(), GetCanvasZoomPercent(), GetMapID(),
--                    GetNormalizedCursorPosition(), GetPinFrameLevel(name), GetPinFrameLevelsManager(), IsShown().
--                    The canvas fades out on the terrain look's world map. Two more:
--                    GetOverContainer(): the parent for anything laid over the window. It doesn't follow the overlay.
--                    GetBeyond(): how far past its edges the map can show, in map shares. 0 for most maps
--   :OnView(fn)      calls fn(why) when the view changes: "map", "scale", "size", "pan", "open", "close", or "use"
--                    (switched on or off)
--   :Open(map)       switches to `map`. With the map closed, it opens there next time
--   :ShowMap(map)    opens the window on `map`. Returns false while this map is off
--   :Frame(map, points)   zooms the open map to fit `points`, a list of { x, y }. Returns false if it can't
--   :MapMenu(root)   fills the map's menu
--   :CloseWindow()
--   :WindowShown()
--   :Friends()       your online friends: { name, level, className, class, zone, map, x, y, placed, says }. If they
--                    don't share their place, x and y are the middle of their zone, `placed` is false and `says` is the
--                    reason, if known. Calling this also asks their copies for their place for a while
--   :ShareTargets()  your online friends for Shy.Way.Share: { label, class, uses, to }
--   :BarButton(key, opts)   adds a button to the map's top bar (Controls.lua)
--   :Dungeon(map, boss)   opens the dungeon journal. map: the dungeon's instance map, nil for the full list. boss: its
--                    number in the dungeon's order, or nil
--   :DungeonWorth(map)   what a dungeon has for you (DungeonWorth.lua, Worth.Of), or nil if the journal hasn't got it
--   :PickSpot(fn)    calls fn(map, x, y) with your next left click on the map (details below)
--   :Drops(item)     where an item drops, or nil: { { map, name, boss, chance, source }, ... }. name: the dungeon.
--                    boss: nil for trash. chance: percent, or nil. source: "forever", "seen" or "classic"
-- Bus: SHY_MAPS (on) when this map is switched on or off.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyMaps\\Media\\"

local T = Shy:NewAddon(ADDON, {
	suffix = "Maps",
	category = "leveling",
	rest = { on = false },   -- set while the addon is switched off without a reload
	icon = MEDIA .. "ShyMaps",
	smallIcon = MEDIA .. "ShyMapsSmall",
	savedVariables = "ShyMapsDB",
	-- For setup codes you give to others. The settings under `mine` are never put in one.
	share = { settings = "coords directions drops dungeons flights fog follow followSmart friends guild journal links notesOn on overlay "
		.. "overlayMarks overlayNight overlayOpacity places quietInside rares remember spirits style travel zones",
		places = "windowScale", mine = "journal.open notesFromGroup share shareGuild want windowHome",
		items = { ["journal.sort"] = { "chance", "upgrade" }, ["journal.view"] = { "3d", "map" } } },
	defaults = {
		on = true,
		style = "terrain",  -- "terrain" (the ground from above) | "drawn" (the game's map art)
		fog = "faded",      -- unexplored areas of a drawn map: "faded" | "clear" | "hidden"
		remember = true,    -- reopen on the last view
		follow = true,      -- keep you in view as you move
		followSmart = true, -- with follow: show more of the way ahead instead of centering on you
		flights = true,
		travel = true,      -- boats, zeppelins and the tram
		dungeons = true,
		spirits = true,
		zones = true,       -- zone names and levels
		places = true,
		directions = true,  -- the place a guard pointed you to
		links = true,
		friends = true,
		coords = true,
		share = true,       -- friends can see where you are
		guild = true,
		shareGuild = false, -- guild members can see where you are
		notesOn = true,     -- your notes and drawings
		notesFromGroup = false,   -- save pins from your group as notes
		rares = true,
		notes = {},         -- { id, world, north, west, map, x, y, text, ink, at }
		drawings = {},      -- { world, ink, north, west, north, west, ... }
		overlay = false,    -- the faint map over the screen
		windowScale = 1,
		windowHome = 0,     -- L.home (Window.lua) when the window was last made
		quietInside = false,   -- hide friends, guild, boats, notes and quest marks inside instances
		overlayOpacity = 0.13,  -- by day
		overlayNight = 0.08,
		overlayMarks = 0.6,     -- opacity of you, your trail and the pins on the overlay
		views = {},         -- [map] = { zoom, x, y }. A zoom of 1 shows the whole map
		last = {},          -- [character] = { map, zone }: the map shown at the last close, and the zone you were in
		-- DungeonWindow.lua. view: "map" (flat, one floor at a time) or "3d"
		journal = { open = false, forMe = true, sort = "chance", view = "map" },
		want = {},          -- [item] = true: drops you starred in the journal
		drops = true,       -- item tooltips say which boss drops it
		-- [instance map][creature] = { k = kills looted, n = its name, i = { [item] = times } } (DungeonSeen.lua)
		seen = {},
		doors = {},         -- [instance map] = { north, west, up }: where you last came in (DungeonSeen.lua)
		-- The current dungeon run: { map, name, copy, began, last, kills = { [boss] = seconds in }, ended } (DungeonRun.lua)
		run = false,
		runs = {},          -- finished runs, newest first: { map, at, took, killed, of }
	},
	-- Kept when you reset the settings. sharedOn and flatFirst: see OnLoad.
	keep = { views = true, last = true, seen = true, doors = true, run = true, runs = true, sharedOn = true, flatFirst = true,
		notes = true, drawings = true, noteId = true },
})
ns.T = T

-- Resetting the settings leaves your starred drops. They aren't in `keep`, because that shares a value between profiles.
local ResetDB = T.ResetDB
function T:ResetDB()
	local want = self.db and self.db.want
	ResetDB(self)
	if want then self.db.want = want end
end

function T:IsOn()
	return self.db ~= nil and self.db.on == true
end

-- ns.Apply runs every ns.OnApply function: at login and whenever a setting changes.
local appliers = {}
function ns.OnApply(fn)
	appliers[#appliers + 1] = fn
end

function ns.Apply()
	for _, fn in ipairs(appliers) do
		local ok, err = pcall(fn)
		if not ok then geterrorhandler()(err) end
	end
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Spreads slow work over many frames after login, so the first time you open the map doesn't stutter. Paused in combat.
-- job(): does a small part of its work and returns true if there's more.
local AHEAD = { wait = 5, budget = 1.5 }   -- wait: seconds after login. budget: milliseconds per frame
local ahead = CreateFrame("Frame")
ahead.jobs = {}
ahead:Hide()

function ns.Ahead(job)
	ahead.jobs[#ahead.jobs + 1] = job
	if ahead.begun then ahead:Show() end
end

ahead:SetScript("OnUpdate", Shy.Clocked("ahead of the map", function(self)
	if InCombatLockdown() then return end
	local jobs = self.jobs
	if #jobs == 0 or not T:IsOn() then
		self:Hide()
		return
	end
	local from = debugprofilestop()
	repeat
		local ok, more = pcall(jobs[1])
		if not ok then geterrorhandler()(more) end
		if not (ok and more) then table.remove(jobs, 1) end
	until #jobs == 0 or debugprofilestop() - from >= AHEAD.budget
end))

Shy:On("SHY_LOGIN", function()
	C_Timer.After(AHEAD.wait, function()
		ahead.begun = true
		ahead:Show()
	end)
end)

-- Jobs left from while the map was off.
ns.OnApply(function()
	if ahead.begun and #ahead.jobs > 0 and T:IsOn() then ahead:Show() end
end)

function T:View()
	return ns.View and ns.View.InUse() and ns.View or nil
end

function T:OnView(fn)
	ns.View.OnChange(fn)
end

function T:Open(map)
	if ns.View then ns.View.Open(map) end
end

function T:Frame(map, points)
	local View = ns.View
	if not (View and View.InUse and View.InUse() and map) then return false end
	local flat = {}
	for _, point in ipairs(points or {}) do
		flat[#flat + 1], flat[#flat + 2] = point.x, point.y
	end
	-- Start from the whole map. From its saved view, the next frame could switch to another map before we zoom.
	if View.Map() ~= map and not View.Show(map, "whole") then return false end
	return View.Frame(flat)
end

function T:ShowMap(map)
	if not (self:IsOn() and ns.Window and ns.View) then return false end
	-- The map is set before the window opens. Otherwise the window opens on your zone, and the change of map fades in
	-- from an empty canvas.
	if map then ns.View.Open(map) end
	if not ns.Window.Shown() then ns.Window.Set(true) end
	return true
end

-- T:PickSpot(fn) calls fn(map, x, y) with your next left click on the map. A right click, Escape, closing the map or
-- another PickSpot cancels it and calls fn(nil). T:PickSpot(false) cancels it too. Returns false if the map isn't shown.
local pick = {}
local function PickDone(map, x, y)
	local fn = pick.fn
	pick.fn = nil
	if pick.cover then
		pick.cover:Hide()
		if pick.cursor then ResetCursor() end
		pick.cursor = nil
	end
	if fn then fn(map, x, y) end
end

function T:PickSpot(fn)
	if fn == false then
		if pick.fn then PickDone() end
		return true
	end
	local View = ns.View
	if not (fn and View and View.InUse() and View:IsShown()) then return false end
	if pick.fn then PickDone() end
	local cover = pick.cover
	if not cover then
		cover = CreateFrame("Frame", nil, View:GetCanvasContainer())
		cover:SetAllPoints()
		cover:EnableMouse(true)
		cover:SetScript("OnMouseUp", function(_, button)
			if button ~= "LeftButton" then return PickDone() end
			local x, y = View:GetNormalizedCursorPosition()
			PickDone(View.Map(), x, y)
		end)
		cover:SetScript("OnEnter", function() SetCursor("INSPECT_CURSOR") pick.cursor = true end)
		cover:SetScript("OnLeave", function() ResetCursor() pick.cursor = nil end)
		-- Every key but Escape still reaches the game. SetPropagateKeyboardInput is protected in combat.
		cover:SetScript("OnKeyDown", function(self, key)
			local escape = key == "ESCAPE"
			if not InCombatLockdown() then self:SetPropagateKeyboardInput(not escape) end
			if escape then PickDone() end
		end)
		cover:SetScript("OnHide", function() if pick.fn then PickDone() end end)
		pick.cover = cover
	end
	pick.fn = fn
	cover:SetFrameLevel(View:GetCanvasContainer():GetFrameLevel() + 100)
	cover:Show()
	if not InCombatLockdown() then
		cover:SetPropagateKeyboardInput(true)
		cover:EnableKeyboard(true)
	end
	return true
end

function T:Picking() return pick.fn ~= nil end

function T:CloseWindow()
	if ns.Window and ns.Window.Shown() then ns.Window.Set(false) end
end

function T:WindowShown()
	return ns.Window ~= nil and ns.Window.Shown()
end

local function HasWay() return not Shy.Way.missing end
local function HasRares() return ns.Rares ~= nil and ns.Rares.Can() end

-- The map's layers, for the settings and the map's menu. offered: for a layer that shows nothing without another
-- addon, returns whether that addon is on. If not, the layer is left out of both.
ns.SWITCHES = {
	{ key = "zones", label = "Place names" },
	{ key = "flights", label = "Flight points" },
	{ key = "travel", label = "Boats and zeppelins", offered = HasWay },
	{ key = "dungeons", label = "Dungeon entrances" },
	{ key = "spirits", label = "Spirit healers" },
	{ key = "places", label = "Points of interest" },
	{ key = "rares", label = "Rare creatures", offered = HasRares },
	{ key = "directions", label = "Guard directions" },
	{ key = "links", label = "Ways to other maps" },
	{ key = "friends", label = "Friends" },
	{ key = "guild", label = "Guild members" },
	{ key = "notesOn", label = "Your notes" },
	{ key = "coords", label = "Coordinates" },
}

-- ShyQuest lists these among its town services, but the map has separate layers for them.
ns.OWN_SERVICES = { flight = true, spirit = true }

-- The layers in the map's menu, by key. A table is a submenu. "town" adds ShyQuest's town services.
local MENU = {
	{ "In town", { "flights", "town", "spirits" } },
	{ "In the world", { "rares", "dungeons", "travel", "places", "directions", "links" } },
	{ "People", { "friends", "guild" } },
	"zones", "notesOn", "coords",
}
local FOG = { { "faded", "Faded" }, { "clear", "As explored" }, { "hidden", "Hidden" } }

-- A checkbox for each of ShyQuest's town services, with ordinary shops in a submenu.
local function Town(root)
	local quest = Shy.addons.Quest
	if not (quest and quest.ServiceKinds) then return end
	local vendors
	for _, one in ipairs(quest:ServiceKinds()) do
		if not ns.OWN_SERVICES[one.kind] then
			if one.vendor and not vendors then vendors = root:CreateButton("Vendors") end
			local into = one.vendor and vendors or root
			into:CreateCheckbox(one.label, function() return quest:ServiceOn(one.kind) end, function()
				quest:SetServiceOn(one.kind, not quest:ServiceOn(one.kind))
			end)
		end
	end
end

-- The menu behind the window's menu button.
function T:MapMenu(root)
	if not self:IsOn() then return end
	root:CreateTitle("Show on the map")
	local quest = Shy.addons.Quest
	if quest and quest.MapMenu then
		quest:MapMenu(root)
		root:CreateDivider()
	end
	local switches = {}
	for _, switch in ipairs(ns.SWITCHES) do switches[switch.key] = switch end
	local function Offered(key)
		if key == "town" then return quest ~= nil and quest.ServiceKinds ~= nil end
		local switch = switches[key]
		return switch ~= nil and (not switch.offered or switch.offered())
	end
	local function Switch(into, key)
		if key == "town" then return Town(into) end
		local switch = switches[key]
		into:CreateCheckbox(switch.label, function() return T.db[switch.key] == true end, function()
			Shy.Settings.Change("Maps", switch.key, not T.db[switch.key])
		end)
	end
	for _, each in ipairs(MENU) do
		if type(each) == "table" then
			local any = false
			for _, key in ipairs(each[2]) do any = any or Offered(key) end
			if any then
				local group = root:CreateButton(each[1])
				for _, key in ipairs(each[2]) do
					if Offered(key) then Switch(group, key) end
				end
				group:SetDetail(function(item) return ("%d of %d"):format(Shy.UI.MenuTicked(item)) end)
			end
		elseif Offered(each) then
			Switch(root, each)
		end
	end
	-- Rows added with T:BarButton's `menu`: notes, sharing and the overlay.
	local tools = ns.MenuTools and ns.MenuTools() or {}
	if #tools > 0 then root:CreateDivider() end
	for _, write in ipairs(tools) do write(root) end
	root:CreateDivider()
	local fog = root:CreateButton("Unexplored areas")
	if T.db.style == "terrain" then
		fog:SetEnabled(false)
		fog:SetTooltip("The terrain look shows every area.")
		for _, item in ipairs(FOG) do
			if T.db.fog == item[1] then fog:SetValue(item[2]) end
		end
	else
		for _, item in ipairs(FOG) do
			fog:CreateRadio(item[2], function() return T.db.fog == item[1] end, function()
				Shy.Settings.Change("Maps", "fog", item[1])
			end)
		end
	end
	root:CreateButton("Settings", function() T:OpenOptions() end):SetTool("options")
end

-- The color the game gives a quest of this level.
local function Hue(level, mine)
	local diff = level - mine
	if diff >= 5 then return QuestDifficultyColors.impossible end
	if diff >= 3 then return QuestDifficultyColors.verydifficult end
	if diff >= -2 then return QuestDifficultyColors.difficult end
	if -diff <= UnitQuestTrivialLevelRange("player") then return QuestDifficultyColors.standard end
	return QuestDifficultyColors.trivial
end

-- The color for a level range. Above it, you're compared with 2 levels below its top.
function ns.LevelColor(low, high)
	local mine = UnitLevel("player")
	if mine < low then return Hue(low, mine) end
	if mine <= high then return QuestDifficultyColors.difficult end
	return Hue(high - 2, mine)
end

-- Returns "12-18" (or "Level 12-18" with `said`) and its color. nil if the game gives no levels.
function ns.Levels(low, high, said)
	if not (low and high) or high <= 0 then return nil end
	local text = low == high and tostring(low) or (low .. "-" .. high)
	return said and ("Level " .. text) or text, ns.LevelColor(low, high)
end

-- Your fishing skill with its bonuses, or nil if you don't fish. Read again after SKILL_LINES_CHANGED.
local angler = { read = false }
local function Angler()
	if not angler.read then
		angler.read, angler.skill = true, nil
		local fish = select(4, GetProfessions())
		if fish then
			local _, _, rank, _, _, _, _, modifier = GetProfessionInfo(fish)
			angler.skill = (rank or 0) + (modifier or 0)
		end
	end
	return angler.skill
end

-- Returns "Fishing 150", the skill at which no fish gets away in a zone, and its color for your skill: green if you
-- have it, yellow if some get away, red if you'd catch nothing. nil if you don't fish or the zone isn't known.
-- You catch nothing until 5 below the zone's base level, and everything from 95 above it.
function ns.Fishing(map)
	local base = map and ns.fishing and ns.fishing[map]
	local skill = base and Angler()
	if not skill then return nil end
	local need = math.max(1, base + 95)
	local C = Shy.UI.colors
	local color = skill >= need and C.good or (skill - base + 5 > 0 and C.alert or C.bad)
	return ("Fishing %d"):format(need), color
end

local skills = CreateFrame("Frame")
skills:RegisterEvent("SKILL_LINES_CHANGED")
skills:SetScript("OnEvent", function() angler.read = false end)

-- Whether your faction can use a flight point.
function ns.Ours(node)
	local side = UnitFactionGroup("player")
	return node.faction == Enum.FlightPathFaction.Neutral
		or (node.faction == Enum.FlightPathFaction.Horde and side == "Horde")
		or (node.faction == Enum.FlightPathFaction.Alliance and side == "Alliance")
end

-- Turns a world position (north and west in yards) into map shares. They can fall outside 0 to 1. nil if the map is on
-- another continent, or isn't a zone or continent map.
local placeable = {}
function ns.OnMap(map, continent, north, west)
	local ok = placeable[map]
	if ok == nil then
		local info = Shy.MapInfo(map)
		ok = info ~= nil and (info.mapType == Enum.UIMapType.Continent or info.mapType == Enum.UIMapType.Zone)
		placeable[map] = ok
	end
	if not ok then return nil end
	local world, n0, w0, n1, w1 = ns.View.World(map)
	if world ~= continent then return nil end
	return (west - w0) / (w1 - w0), (north - n0) / (n1 - n0)
end

-- "First Surname@Realm": the key for this character in T.db.last.
local meName, meSur, meRealm, meKey
function ns.Me()
	local name, surname = UnitNameUnmodified("player")
	local realm = Shy.Realm(true) or ""
	if meKey and name == meName and surname == meSur and realm == meRealm then return meKey end
	meName, meSur, meRealm = name, surname, realm
	local full = name or "?"
	if surname and surname ~= "" then full = full .. " " .. surname end
	meKey = full .. "@" .. realm
	return meKey
end

function T:OnLoad()
	-- These two were off by default once. Turn them on, one time, for saved settings from back then.
	self:Once("sharedOn", function(settings)
		settings.friends, settings.share = true, true
	end)
	-- The journal's 3D view was the default once, and defaults are saved with the settings. Switch to the flat map, one
	-- time.
	self:Once("flatFirst", function(settings)
		if settings.journal then settings.journal.view = "map" end
	end)
	self.db.window, self.db.routes = nil, nil   -- settings that are gone
end

-- Whether the map should be clear now ("Clear in instances"). The layers for friends, guild, boats and notes check it.
-- Other addons' marks are hidden below, with Shy.Maps.Hush.
function ns.Inside()
	if not (T.db.on and T.db.quietInside) then return false end
	local inside, kind = IsInInstance()
	return inside == true and (kind == "party" or kind == "raid" or kind == "pvp" or kind == "arena")
end

local inside = CreateFrame("Frame")
inside:RegisterEvent("PLAYER_ENTERING_WORLD")
Shy.Entered(inside)
inside:RegisterEvent("ZONE_CHANGED_NEW_AREA")
inside:SetScript("OnEvent", function()
	if not T.db then return end
	local now = ns.Inside()
	Shy.Maps.Hush("ShyMaps", now)
	if now ~= inside.was then
		inside.was = now
		ns.Apply()
	end
end)
-- The setting can change while you're inside.
ns.OnApply(function()
	inside.was = ns.Inside()
	Shy.Maps.Hush("ShyMaps", inside.was)
end)

function T:OnLogin()
	ns.Apply()
end

function T:OnComm(msg, sender, channel)
	-- Which dungeon room someone in your group is in. All other messages are about friends and guild.
	if type(msg) == "string" and msg:sub(1, 5) == "room\t" then
		if ns.Journal and ns.Journal.Heard then ns.Journal.Heard(msg, sender) end
		return
	end
	if ns.Friends then ns.Friends.Heard(msg, sender, channel) end
end

function T:OnBNComm(msg, account)
	if ns.Friends then ns.Friends.HeardBN(msg, account) end
end

function T:Friends()
	return ns.Friends and ns.Friends.List() or {}
end

function T:ShareTargets()
	return ns.Friends and ns.Friends.Targets and ns.Friends.Targets() or {}
end

function T:Dungeon(map, boss)
	if ns.Journal and ns.Journal.Open then ns.Journal.Open(map, boss) end
end

function T:DungeonWorth(map)
	local book = ns.Dungeons and ns.Dungeons.Book(map)
	local worth = book and ns.Journal and ns.Journal.Worth
	return worth and worth.Of(book.one) or nil
end

-- Rows for the Shy menu (Shy.WriteMenu).
T.menuRows = { { "Dungeons", glyph = "sword", open = function() T:Dungeon() end } }

function T:Drops(item)
	return ns.Dungeons and ns.Dungeons.Drops and ns.Dungeons.Drops(item) or nil
end

function ns.ForgetViews()
	wipe(T.db.views)
	wipe(T.db.last)
	if ns.RefreshOptions then ns.RefreshOptions() end
end

local function Switch(on)
	Shy.Settings.Change("Maps", "on", on)
	T:Print(on and "on." or "off, the default map is back.")
end

T:Command("on", "use this map", function() Switch(true) end)
T:Command("off", "go back to the default map", function() Switch(false) end)
T:Command("window", "open or close the map", function()
	if ns.Window then ns.Window.Set(not ns.Window.Shown()) end
end)
T:Command("overlay", "the map faintly over the screen, or not", function()
	if ns.Overlay then ns.Overlay.Set(not T.db.overlay) end
end)
T:Command("forget", "forget where you left every map", function()
	ns.ForgetViews()
	T:Print("saved views forgotten.")
end)
-- For bug reports. No help text, so it isn't listed.
T:Command("friends", nil, function()
	if ns.Friends then Shy.UI.ShowCopyBox("ShyMaps friends", ns.Friends.Report()) end
end)
