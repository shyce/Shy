-- Shy.Others: finds other addons that do the same job as a Shy addon, and offers to turn them off.
--
-- At login they're on the change card (Shy.Changes), each with a ticked box. "Update" turns off the ticked ones and
-- reloads. Unticked ones are kept, and "Keep mine" keeps them all. The close button asks again at the next login.
-- /shy addons opens a window with all of them, including the kept and turned off ones.
--
-- A new character gets that window first. Setup only starts after an answer, and the reload if one is needed
-- (Shy.Others.Clear, called by Setup.lua). Before setup only ShyCore is loaded, so any installed Shy addon counts.
-- After setup, only those that are on count.
--
-- An addon's job comes from its folder name (Data/Others.lua), or else from its title, category and notes.
--
--   Shy.Others.Beside(folder, by)   marks an addon that `by` (a Shy addon, or "Shy") works with. It's never offered
--   Shy.Others.List() -> entries    all other addons, those with a Shy addon for the same job first. An entry:
--       name, title, notes     its folder name and texts
--       on, runs               it's enabled; the game loaded it, or can
--       by, what, say          the Shy addon with the same job, the job's name, and a text for the row (optional)
--       here                   `by` is on, or before setup: installed
--       beside                 what Beside set
--       members                all folders that are turned on and off with it
--   Shy.Others.Doubled(all) -> entries   those that do the same job, are running and weren't kept, or were switched
--                              this session. all: also those that are off or kept
--   Shy.Others.Clear(go, away) -> bool   for setup: opens the window if needed. true: setup has to wait.
--       go()                   called when the addons are kept, so setup can start
--       away(at)               called when setup has to wait for the next login. at: GetTime() when the window was
--                              closed without an answer. If away returns false, the game closed it, and it opens again.
--                              nil: it was answered, and a reload is needed
--   Shy.Others.On(entry)       whether it's enabled for this character
--   Shy.Others.Switch(entry, on)   enables or disables all its folders for this character
--   Shy.Others.Moved(entry)    whether it was switched this session, so a reload is needed
--   Shy.Others.BringBack(count) -> n   turns on everything that was turned off here. count: only returns how many
--   Shy.Others.Keep(entry)     keeps it on and never offers it again
--   Shy.Others.Kept(entry)     whether it's kept
--   Shy.Others.Pending()       whether anything was switched this session
--   Shy.Others.Open(all)       opens the window with Doubled(all). false if there's nothing to show
--   Shy.Others.IsOpen()
--   Shy.Others.Drives(piece)   whether a loaded addon controls this part of the game's UI, like "minimap"
--   Shy.Others.Hash(name)      the number used for a folder name in Data/Others.lua
--
-- Saved in ShyCoreDB.addons[character]:
--   off    { [folder] = true }      turned off here
--   kept   { [name] = true }        kept
--   with   { [name] = { folder } }  libraries that were turned off along with that addon

local Shy = Shy
local P, UI = Shy.Profiles, Shy.UI
local C = UI.colors
local core = Shy.core
Shy.core.keep.addons = true

local O = {}
Shy.Others = O

-- How to recognize an addon's job. The first match counts. All are lower case Lua patterns that match at the start of a
-- word. words: for the title ("BagSort" is read as "bag sort") and category. phrases: for the notes. These are longer,
-- because notes mention many things the addon doesn't do.
local JOBS = {
	{ by = "ShyCore", what = "Whole UI", say = "Already covered", phrases = { "ui replacement", "interface replacement", "complete ui", "ui overhaul" } },
	{ by = "ShyQuest", words = { "quest", "leveling", "levelling" },
		phrases = { "quest log", "quest tracker", "quest helper", "quest objectives", "leveling guide", "levelling guide" } },
	{ by = "ShyCore", what = "Minimap", words = { "minimap button", "button bag" } },   -- before ShyBags, which matches "bag"
	{ by = "ShyBags", words = { "bag", "inventory", "bank" }, phrases = { "your bags", "all bags", "all your bags", "one bag", "bags and bank", "bag and bank" } },
	{ by = "ShyAuction", words = { "auction" }, phrases = { "auction house" } },
	{ by = "ShyMaps", words = { "map", "world ?map", "atlas" }, phrases = { "world map", "fog of war", "dungeon maps?" } },
	{ by = "ShyCore", what = "Minimap", phrases = { "minimap buttons" } },
	{ by = "ShyChat", words = { "chat" }, phrases = { "chat frames?", "chat windows?", "chat tabs?", "channel names", "chat history" } },
	{ by = "ShyPlates", words = { "plate", "nameplate", "name plate" }, phrases = { "name ?plates?" } },
	{ by = "ShyFrames", words = { "unit ?frames?", "party ?frames?" }, phrases = { "unit frames?", "player frame", "target frame", "party frames?" } },
	{ by = "ShyTip", words = { "tooltip", "tip%f[%W]" } },
	{ by = "ShyThreat", words = { "threat", "aggro" }, phrases = { "threat meter", "who has aggro" } },
	{ by = "ShyDock", words = { "damage meter", "dps", "meter", "action ?bars?" }, phrases = { "damage meter", "dps meter", "action ?bars?" } },
	{ by = "ShyBuffs", words = { "buff ?frame", "buff ?bar", "aura ?frame" }, phrases = { "buffs and debuffs", "buff frames?", "your buffs" } },
	{ by = "ShyXP", words = { "xp%f[%W]", "xp ?bar", "experience" },
		phrases = { "xp bar", "experience bar", "xp per hour", "xp an hour", "time to level", "reputation bar" } },
	{ by = "ShyHits", words = { "combat text", "damage text" }, phrases = { "combat text", "floating damage", "damage numbers" } },
	{ by = "ShyGear", words = { "upgrade" }, phrases = { "upgrades? for", "best quest reward", "stat weights?" } },
	{ by = "ShyGroup", words = { "group finder", "lfg", "lfm" }, phrases = { "group finder", "looking for group", "find a group" } },
	{ by = "ShyRecap", words = { "death recap" }, phrases = { "death recap", "what killed you", "who killed you" } },
	{ by = "ShyMonitor", words = { "cpu", "profiler" }, phrases = { "addon cpu", "addon memory", "memory usage", "cpu usage" } },
	{ by = "ShyTweaks", words = { "auto ?repair", "junk" }, phrases = { "auto%-?repair", "sells? junk", "sells? gr[ae]y", "vendor junk", "skip gossip" } },
	{ by = "ShyWay", words = { "waypoint" }, phrases = { "waypoints?", "arrow to" } },
	{ by = "ShyFarm", phrases = { "gold per hour", "gold an hour", "loot tracker", "farming session" } },
	{ by = "ShySkin", words = { "skins?%f[%W]" }, phrases = { "reskins?", "skins? the game", "restyles?" } },
	{ by = "ShyKeys", words = { "keybind", "key ?binding" }, phrases = { "key ?bindings?", "keybinds?" } },
}

-- The name of each Shy addon's job, for the rows. ShyCore: the small ones in Data/Others.lua, like cooldown numbers.
local WHAT = { ShyCore = "Extras", ShyQuest = "Quests", ShyBags = "Bags", ShyAuction = "Auction", ShyMaps = "Maps",
	ShyChat = "Chat", ShyPlates = "Nameplates", ShyFrames = "Unit frames", ShyTip = "Tooltips", ShyThreat = "Threat",
	ShyDock = "Action bars", ShyBuffs = "Buffs", ShyXP = "XP bar", ShyHits = "Combat text", ShyGear = "Gear",
	ShyGroup = "Groups", ShyRecap = "Death recap", ShyMonitor = "Performance", ShyTweaks = "Small tweaks",
	ShyWay = "Waypoints", ShyFarm = "Farming", ShySkin = "Skins", ShyKeys = "Keys" }

local beside = {}   -- [folder] = what it works with
local loaded = {}   -- [folder] = whether it was enabled when the session began
local touched = {}  -- [folder] = true if the player switched it this session. Only these need a reload

function O.Beside(folder, by) beside[folder] = by end

-- Removes color and texture codes.
local function Plain(text)
	if type(text) ~= "string" then return "" end
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|n", " "))
end

-- Also removes a version at the end ("Name v1.2.3").
local function Titled(text)
	return (Plain(text):gsub("%s+[vV]?%d+%.[%d%.]*%s*$", ""))
end

local function Has(text, patterns)
	for _, pattern in ipairs(patterns or {}) do
		if text:find("%f[%w]" .. pattern) then return true end
	end
	return false
end

-- Data/Others.lua has these numbers instead of the folder names, so we don't ship the names of other addons.
-- If you change this function, the data has to be made again.
function O.Hash(name)
	local h = 0
	name = name:lower()
	for i = 1, #name do h = (h * 31 + name:byte(i)) % 2147483647 end
	return h
end

-- Whether a loaded addon controls this part of the game's UI ("minimap"). If so, our code must not change it, or
-- the two would fight over the same frame. Called often, so the answer is cached until another addon loads.
local drives = {}
function O.Drives(piece)
	local known = drives[piece]
	if known == nil then
		known = false
		for i = 1, Shy.OTHERS_DRIVE and C_AddOns.GetNumAddOns() or 0 do
			local name = C_AddOns.GetAddOnInfo(i)
			if name and Shy.OTHERS_DRIVE[O.Hash(name)] == piece and C_AddOns.IsAddOnLoaded(name) then
				known = true
				break
			end
		end
		drives[piece] = known
	end
	return known
end
do
	local loads = CreateFrame("Frame")
	loads:RegisterEvent("ADDON_LOADED")
	loads:SetScript("OnEvent", function() wipe(drives) end)
end

-- Whether this character still has to do setup. Most Shy addons aren't loaded then.
local function Starting()
	local setup = Shy.Setup
	return setup ~= nil and setup.Done ~= nil and not setup.Done()
end

-- by: a Shy addon's folder name.
local function Runs(by) return Shy.addons[by:sub(4)] ~= nil end
local function Installed(by) return Runs(by) or C_AddOns.DoesAddOnExist(by) end

-- The job of a folder that's in Data/Others.lua, if the Shy addon for it is installed.
local ALL = { by = "ShyCore", what = "Whole UI", say = "Already covered" }
local function Known(name)
	local by = Shy.OTHERS and Shy.OTHERS[O.Hash(name)]
	if by == "all" then return ALL end
	return by and Installed(by) and { by = by } or nil
end

-- The job of an addon from its texts. Prefers a Shy addon that's on over one that's only installed. Before setup
-- they're all off, so the first match counts.
local function Job(title, category, notes)
	local named = (title:gsub("(%l)(%u)", "%1 %2") .. " " .. category):lower()
	notes = notes:lower()
	local spare
	for _, job in ipairs(JOBS) do
		if Installed(job.by) and (Has(named, job.words) or Has(notes, job.phrases)) then
			if Starting() or Runs(job.by) then return job end
			spare = spare or job
		end
	end
	return spare
end

-- Whether the game loaded an addon, or can load it on demand. An enabled addon may still not load, for example if it's
-- out of date or a dependency is missing.
local function Loads(name)
	if C_AddOns.IsAddOnLoaded(name) then return true end
	local _, _, _, loadable, reason = C_AddOns.GetAddOnInfo(name)
	return loadable or reason == "DEMAND_LOADED" or reason == "DEP_DEMAND_LOADED"
end

local function Me() return UnitGUID("player") end

local function On(name)
	local on = C_AddOns.GetAddOnEnableState(name, Me()) > Enum.AddOnEnableState.None
	if loaded[name] == nil then loaded[name] = on end
	return on
end

local function Book()
	local db = ShyCoreDB
	db.addons = db.addons or {}
	local me = P.Character()
	db.addons[me] = db.addons[me] or {}
	local book = db.addons[me]
	book.off, book.kept, book.with = book.off or {}, book.kept or {}, book.with or {}
	return book
end

-- One entry for each group of folders: the ones with the same Group in their TOC, and an addon's parts. If a Shy addon
-- does its job, the addons that depend on it are in the entry too. Otherwise, an addon that others depend on is a
-- library, and is left out.
function O.List()
	local book = Book()
	local info, order = {}, {}
	for i = 1, C_AddOns.GetNumAddOns() do
		local name, title, notes, _, _, security = C_AddOns.GetAddOnInfo(i)
		if name and security ~= "SECURE" then
			info[name] = { title = Titled(title), notes = Plain(notes), on = On(name), group = C_AddOns.GetAddOnMetadata(name, "Group") }
			order[#order + 1] = name
		end
	end
	-- The main folder of its group, or itself.
	local function Head(name)
		local group = info[name].group
		return (group and group ~= name and info[group]) and group or name
	end
	local entries, heads = {}, {}
	for _, name in ipairs(order) do
		local head, a = Head(name), info[name]
		if (a.on or book.off[name]) and not head:find("^Shy") then
			local entry = entries[head]
			if not entry and (info[head].on or book.off[head]) then
				local h = info[head]
				local category = Plain(C_AddOns.GetAddOnMetadata(head, "Category")) .. " " .. Plain(C_AddOns.GetAddOnMetadata(head, "X-Category"))
				entry = { name = head, title = h.title ~= "" and h.title or head, notes = h.notes, on = h.on, members = {} }
				entry.beside = beside[head]
				entry.job = not entry.beside and Job(entry.title, category, entry.notes) or nil
				entries[head] = entry
				heads[#heads + 1] = head
			end
			if entry then
				if name == head then table.insert(entry.members, 1, name) else entry.members[#entry.members + 1] = name end
			end
		end
	end
	-- Find each entry's job: from a folder that's in Data/Others.lua, or else from the main folder's texts. In the first
	-- case the entry gets that folder's title, because the main folder may only have shared code.
	for _, head in ipairs(heads) do
		local entry = entries[head]
		local job
		if not entry.beside then
			for _, name in ipairs(entry.members) do
				job = Known(name)
				if job then
					if name ~= head and info[name].title ~= "" then entry.title = info[name].title end
					break
				end
			end
		end
		job = job or entry.job
		entry.job = nil
		if job then
			entry.by, entry.say, entry.what = job.by, job.say, job.what or WHAT[job.by]
			entry.here = Starting() or Runs(job.by)
		end
		entry.runs = false
		for _, name in ipairs(entry.members) do entry.runs = entry.runs or Loads(name) end
	end
	-- By main folder: neededBy has the addons that depend on it. partsOf has its parts, found by name: "Bars_Skins" is a
	-- part of "Bars".
	local neededBy, partsOf = {}, {}
	local function For(map, of, head)
		if of and of ~= head and entries[of] then
			map[of] = map[of] or {}
			map[of][head] = true
		end
	end
	for _, head in ipairs(heads) do
		for _, name in ipairs(entries[head].members) do
			for _, dep in ipairs({ C_AddOns.GetAddOnDependencies(name) }) do For(neededBy, info[dep] and Head(dep), head) end
			for part in name:gmatch("[^_%-]+") do
				if part ~= name and info[part] then For(partsOf, Head(part), head) end
			end
		end
	end
	-- Merge the entries. gone: those that are in another entry now, or are libraries.
	local gone = {}
	local function Fold(entry, map)
		for _, other in ipairs(heads) do
			if map and map[other] and not gone[other] and other ~= entry.name then
				for _, name in ipairs(entries[other].members) do entry.members[#entry.members + 1] = name end
				gone[other] = true
			end
		end
	end
	for _, head in ipairs(heads) do
		local entry = entries[head]
		if not gone[head] then
			Fold(entry, partsOf[head])
			if entry.by then
				Fold(entry, neededBy[head])
			else
				for other in pairs(neededBy[head] or {}) do
					if not gone[other] then gone[head] = true end
				end
			end
		end
	end
	local list = {}
	for _, head in ipairs(heads) do
		if not gone[head] then list[#list + 1] = entries[head] end
	end
	table.sort(list, function(a, b)
		if (a.by ~= nil) ~= (b.by ~= nil) then return a.by ~= nil end
		return a.title:lower() < b.title:lower()
	end)
	return list
end

function O.On(entry) return On(entry.name) end

-- With `all`, anything turned off here is listed even if its Shy addon is off now, so you can always turn it back on.
function O.Doubled(all)
	local book, out = Book(), {}
	for _, entry in ipairs(O.List()) do
		local listed
		if all then
			listed = (entry.here and (entry.runs or not entry.on)) or book.off[entry.name]
		else
			listed = entry.here and entry.on and entry.runs and not book.kept[entry.name]
		end
		if entry.by and (listed or O.Moved(entry)) then out[#out + 1] = entry end
	end
	return out
end

-- Whether an addon is a library, by its category, its title ("(lib)") or its folder ("Lib...", "!...").
local function Library(name)
	local title = Plain(C_AddOns.GetAddOnTitle(name)):lower()
	local kind = (Plain(C_AddOns.GetAddOnMetadata(name, "Category")) .. " " .. Plain(C_AddOns.GetAddOnMetadata(name, "X-Category"))):lower()
	return name:find("^!") ~= nil or name:lower():find("^lib") ~= nil or title:find("%(lib%)") ~= nil
		or title:find("%f[%w]lib%f[%W]") ~= nil or kind:find("librar") ~= nil
end

-- Whether it's installed, and neither Blizzard's nor ours.
local function Theirs(name)
	if not (name and C_AddOns.DoesAddOnExist(name)) or name:find("^Shy") then return false end
	local _, _, _, _, _, security = C_AddOns.GetAddOnInfo(name)
	return security ~= "SECURE"
end

-- The folders an addon uses: all its dependencies, theirs too, and optional ones that are libraries.
local function Uses(entry)
	local out, seen = {}, {}
	for _, name in ipairs(entry.members) do seen[name] = true end
	local function Walk(name)
		local function Take(dep, library)
			if dep and not seen[dep] and Theirs(dep) and (not library or Library(dep)) then
				seen[dep] = true
				out[#out + 1] = dep
				Walk(dep)
			end
		end
		for _, dep in ipairs({ C_AddOns.GetAddOnDependencies(name) }) do Take(dep) end
		for _, dep in ipairs({ C_AddOns.GetAddOnOptionalDependencies(name) }) do Take(dep, true) end
	end
	for _, name in ipairs(entry.members) do Walk(name) end
	return out
end

-- After an addon is turned off, also turns off what it used, if no enabled addon needs it. Saved in book.with, so it's
-- turned on again with the addon. moving: the player is switching it now, so it counts for the reload.
-- Returns true if anything was turned off.
local function Sweep(entry, book, me, moving)
	local leaving = {}
	for _, name in ipairs(entry.members) do leaving[name] = true end
	local uses = Uses(entry)
	for _, name in ipairs(uses) do leaving[name] = true end
	-- What the addons that stay use, directly or through a library in `leaving`.
	local still = {}
	local function Need(name)
		local function Take(dep)
			if dep and not still[dep] then
				still[dep] = true
				if C_AddOns.DoesAddOnExist(dep) and On(dep) then Need(dep) end
			end
		end
		for _, dep in ipairs({ C_AddOns.GetAddOnDependencies(name) }) do Take(dep) end
		for _, dep in ipairs({ C_AddOns.GetAddOnOptionalDependencies(name) }) do Take(dep) end
	end
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and not leaving[name] and On(name) then Need(name) end
	end
	local with = book.with[entry.name] or {}
	local swept = false
	for _, name in ipairs(uses) do
		if not still[name] and On(name) then
			C_AddOns.DisableAddOn(name, me)
			book.off[name] = true
			with[#with + 1] = name
			swept = true
			if moving then touched[name] = true end
		end
	end
	if #with > 0 then book.with[entry.name] = with end
	return swept
end

function O.Switch(entry, on)
	local book, me = Book(), Me()
	local names = { unpack(entry.members) }
	if on then
		for _, name in ipairs(book.with[entry.name] or {}) do names[#names + 1] = name end
		book.with[entry.name] = nil
		-- A library that several addons share was turned off with the last one. This one needs it too.
		for _, name in ipairs(Uses(entry)) do
			if book.off[name] then names[#names + 1] = name end
		end
	end
	for _, name in ipairs(names) do
		On(name)   -- fills `loaded` before the change
		touched[name] = true
		if on then
			C_AddOns.EnableAddOn(name, me)
			book.off[name] = nil
		else
			C_AddOns.DisableAddOn(name, me)
			book.off[name] = true
		end
	end
	if not on then Sweep(entry, book, me, true) end
	entry.on = on
	if on then book.kept[entry.name] = nil end
	C_AddOns.SaveAddOns()
end

function O.BringBack(count)
	local book, me, n = Book(), Me(), 0
	for name in pairs(book.off) do
		if C_AddOns.DoesAddOnExist(name) then
			n = n + 1
			if not count then C_AddOns.EnableAddOn(name, me) end
		end
		if not count then book.off[name] = nil end
	end
	if not count then
		wipe(book.with)
		if n > 0 then C_AddOns.SaveAddOns() end
	end
	return n
end

function O.Moved(entry)
	local was = loaded[entry.name]
	return was ~= nil and was ~= On(entry.name)
end

function O.Keep(entry)
	Book().kept[entry.name] = true
end
function O.Kept(entry) return Book().kept[entry.name] == true end

function O.Pending()
	for name in pairs(touched) do
		if loaded[name] ~= On(name) then return true end
	end
	return false
end

-- The window

-- LINE, HEAD      heights of a row and a group's heading
-- GROUP           a list with more rows than this gets headings
-- NAME, JOB, SWITCH, KEEP, GO   widths of the row's columns and button, and of the two buttons at the bottom
-- VIEW, BAR       the list's height before it scrolls, and the scroll bar's width
local K = {
	WIDTH = 680, PAD = 14, GAP = 6, TEXT = UI.TYPE.body, SMALL = UI.TYPE.note, LINE = 34, HEAD = 28, GROUP = 7, ICON = 22, NAME = 120, JOB = 96, SWITCH = 76,
	BUTTON = 24, VIEW = 340, BAR = 16, KEEP = 110, GO = 150,
}

local win, open, shown
local rows, made = {}, {}   -- made: every region of the list, hidden and made again by Lay
local gate = {}        -- O.Clear's go and away, while setup waits
local answered = false -- the player answered, and only the reload is missing

-- Keeps the ones that are still on.
local function KeepOn(list)
	for _, entry in ipairs(list or {}) do
		if O.On(entry) then O.Keep(entry) end
	end
end

local function AskReload() Shy.Reload("Reload to finish switching your addons.", nil, "addons") end

-- decided: a button at the bottom was clicked, not the close button. at: see O.Clear. If an addon was switched, it asks
-- for a reload either way. Setup only starts if no reload is needed.
local function Close(decided, at)
	local go, away = gate.go, gate.away
	wipe(gate)
	open = false
	if win then Shy.HUD.Update(win) end
	if away and (not decided or O.Pending()) and away(at) == false then return end
	if O.Pending() then
		answered = decided == true
		AskReload()
		return
	end
	Shy.Unreload("addons")   -- if a switch was undone, the reload isn't needed anymore
	if decided and go then go() end
end

-- Which buttons the window needs, a key of FEET.
local function Asks(list)
	if O.Pending() then return "reload" end
	for _, entry in ipairs(list or {}) do
		if O.On(entry) and not O.Kept(entry) then return "decide" end
	end
	return "done"
end
local FEET = { decide = { "Keep these", "Turn off and reload" }, reload = { nil, "Reload" }, done = { nil, "Got it" } }

-- The main button, before the reload. Turns off everything that isn't kept. If you already switched some yourself, the
-- ones you left on are kept instead.
local function Answer()
	local foot = Asks(shown)
	if foot == "decide" then
		for _, entry in ipairs(shown) do
			if O.On(entry) and not O.Kept(entry) then O.Switch(entry, false) end
		end
	elseif foot == "reload" then
		KeepOn(shown)
	end
end

-- A Shy addon's icon, loaded or not.
local function Mark(by)
	local shy = by and Shy.addons[by:sub(4)]
	if shy and shy.icon then return shy.icon end
	return by and C_AddOns.DoesAddOnExist(by) and C_AddOns.GetAddOnMetadata(by, "IconTexture") or Shy.ICON
end

-- Makes a row for each addon, from `y` down. A long list is grouped by job, with headings that can switch the whole
-- group.
--   pad, width   the space at the sides, and the full width
--   keep         called with every region made. Must return it
--   changed      called after a switch
-- Returns the rows (with .heads for the headings) and the y below them.
local function Lines(parent, pad, y, list, keep, changed, width)
	local lines, heads = {}, {}
	lines.heads = heads
	local order, groups, at = {}, {}, {}
	for _, entry in ipairs(list) do
		local key = entry.what or ""
		if not groups[key] then
			groups[key] = {}
			order[#order + 1] = key
		end
		table.insert(groups[key], entry)
	end
	local grouped = #list > K.GROUP and #order > 1
	local sorted = list
	if grouped then
		sorted = {}
		for _, key in ipairs(order) do
			local members = groups[key]
			local first = members[1]
			local head = { entries = members }
			local mid = -y - K.HEAD / 2
			head.icon = keep(parent:CreateTexture(nil, "ARTWORK"))
			head.icon:SetSize(14, 14)
			head.icon:SetPoint("LEFT", parent, "TOPLEFT", pad + 4, mid)
			UI.Mipped(head.icon, Mark(first.by))
			head.name = keep(UI.Text(parent, first.what or "Others", K.TEXT, true, C.head))
			UI.HeadInk(head.name, "header")
			head.name:SetPoint("LEFT", head.icon, "RIGHT", 8, 0)
			head.count = keep(UI.Text(parent, tostring(#members), K.SMALL, true, C.dim))
			head.count:SetPoint("LEFT", head.name, "RIGHT", 8, 0)
			head.by = keep(UI.Text(parent, first.say or first.by and (UI.Wrap(C.head, first.by) .. " does this") or "", K.SMALL, false, C.dim))
			head.by:SetPoint("LEFT", head.count, "RIGHT", 10, 0)
			head.all = keep(CreateFrame("Button", nil, parent))
			head.all:SetSize(90, K.HEAD - 6)
			head.all:SetPoint("RIGHT", parent, "TOPLEFT", width - pad, mid)
			head.all.text = UI.Text(head.all, "", K.SMALL, true, C.head)
			head.all.text:SetPoint("RIGHT")
			head.all:SetScript("OnClick", function()
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				local any, moved = false, false
				for _, entry in ipairs(members) do any, moved = any or O.On(entry), moved or O.Moved(entry) end
				for _, entry in ipairs(members) do
					if any and O.On(entry) then O.Switch(entry, false)
					elseif not any and (O.Moved(entry) or not moved) then O.Switch(entry, true) end
				end
				changed()
			end)
			head.fill = keep(parent:CreateTexture(nil, "BACKGROUND", nil, 1))
			head.fill:SetPoint("TOPLEFT", parent, "TOPLEFT", pad - 4, -y)
			head.fill:SetPoint("TOPRIGHT", parent, "TOPLEFT", width - pad + 4, -y)
			head.fill:SetHeight(K.HEAD)
			UI.Paint(head.fill, C.bg, 0.5)
			heads[#heads + 1] = head
			y = y + K.HEAD
			for _, entry in ipairs(members) do
				sorted[#sorted + 1] = entry
				at[entry] = y
				y = y + K.LINE
			end
		end
	end
	for _, entry in ipairs(sorted) do
		if grouped then y = at[entry] end
		local mid = -y - K.LINE / 2
		local well = keep(CreateFrame("Frame", nil, parent))
		well:SetSize(K.ICON, K.ICON)
		well:SetPoint("LEFT", parent, "TOPLEFT", pad, mid)
		UI.Skin(well, C.bg, C.border)
		local icon = well:CreateTexture(nil, "ARTWORK")
		icon:SetPoint("TOPLEFT", 2, -2)
		icon:SetPoint("BOTTOMRIGHT", -2, 2)
		UI.Mipped(icon, Mark(entry.by))
		local name = keep(UI.Text(parent, entry.title, K.TEXT, true, C.text))
		name:SetPoint("LEFT", well, "RIGHT", 8, 0)
		name:SetWidth(K.NAME)
		name:SetJustifyH("LEFT")
		name:SetWordWrap(false)
		local job = keep(UI.Text(parent, not grouped and entry.what or "", K.SMALL, false, C.dim))
		job:SetPoint("LEFT", name, "RIGHT", 8, 0)
		job:SetWidth(K.JOB)
		job:SetJustifyH("LEFT")
		job:SetWordWrap(false)
		local by = keep(UI.Text(parent, not grouped and (entry.say or entry.by and (UI.Wrap(C.head, entry.by) .. " does this")) or "", K.SMALL, false, C.dim))
		by:SetPoint("LEFT", job, "RIGHT", 8, 0)
		local button = keep(UI.Button(parent, "Turn off", K.SWITCH, function()
			O.Switch(entry, not O.On(entry))
			changed()
		end))
		button:SetPoint("RIGHT", parent, "TOPLEFT", width - pad, mid)
		local state = keep(UI.Text(parent, "", K.SMALL, false, C.dim))
		state:SetPoint("RIGHT", button, "LEFT", -10, 0)
		local mark = keep(parent:CreateTexture(nil, "ARTWORK"))
		mark:SetSize(10, 10)
		mark:SetPoint("RIGHT", state, "LEFT", -5, 0)
		by:SetPoint("RIGHT", mark, "LEFT", -8, 0)
		by:SetJustifyH("LEFT")
		by:SetWordWrap(false)
		local rule = keep(parent:CreateTexture(nil, "BORDER"))
		rule:SetPoint("TOPLEFT", parent, "TOPLEFT", pad - 4, -(y + K.LINE))
		rule:SetPoint("TOPRIGHT", parent, "TOPLEFT", width - pad + 4, -(y + K.LINE))
		rule:SetHeight(1)
		UI.Paint(rule, C.border, UI.RULE.row)
		lines[#lines + 1] = { well = well, name = name, job = job, by = by, state = state, mark = mark, button = button, entry = entry }
		y = y + K.LINE
	end
	return lines, y
end

local function TellHeads(heads)
	for _, head in ipairs(heads or {}) do
		local on, moved = 0, false
		for _, entry in ipairs(head.entries) do
			if O.On(entry) then on = on + 1 end
			moved = moved or O.Moved(entry)
		end
		head.all.text:SetText(on > 0 and ("Turn off " .. on) or moved and "Undo all" or "Turn all on")
		head.all:SetWidth(math.ceil(head.all.text:GetStringWidth()) + 4)
	end
end

-- Updates every row's text, mark and button. Rows of addons that are off are dimmed.
local function Tell(lines)
	for _, row in ipairs(lines) do
		local entry = row.entry
		local on, moved = O.On(entry), O.Moved(entry)
		local glyph, color, words
		if moved then
			glyph, color = Shy.MEDIA .. "GlyphCheck", C.good
			words = (on and "On " or "Off ") .. "after you reload"
		elseif not on then
			words, color = "Off", C.dim
		elseif O.Kept(entry) then
			glyph, color, words = Shy.MEDIA .. "GlyphCheck", C.dim, "Kept"
		else
			glyph, color, words = Shy.Skin.GLYPH.dot, C.alert, "Your call"
		end
		row.state:SetText(words)
		UI.Ink(row.state, color)
		row.mark:SetShown(glyph ~= nil)
		if glyph then
			UI.Mipped(row.mark, glyph)
			UI.Tint(row.mark, color)
		end
		local a = on and 1 or 0.45
		for _, part in ipairs({ row.well, row.name, row.job, row.by }) do part:SetAlpha(a) end
		row.button:SetLabel(moved and "Undo" or on and "Turn off" or "Turn on")
	end
	TellHeads(lines.heads)
end

local function Refresh()
	Tell(rows)
	local words = FEET[Asks(shown)]
	win.keep:SetShown(words[1] ~= nil)
	if words[1] then win.keep:SetLabel(words[1]) end
	win.go:SetLabel(words[2])
end

local function Create()
	win = UI.Window({
		id = "shy.addons", portrait = "Interface\\Icons\\Trade_Engineering", name = "ShyAddonsWindow", title = "Your addons",
		width = K.WIDTH, height = 200,
		point = { "CENTER", "CENTER", 0, 60 }, strata = "DIALOG",
		shown = function() return open end,
		-- Closed with the close button, Esc or a loading screen, so without an answer.
		onClose = function()
			if not open then return end
			if not gate.away then return Close() end
			-- Setup only knows a frame later whether the player or the game closed it.
			open = false
			local at = GetTime()
			C_Timer.After(0, function()
				if not open then Close(false, at) end
			end)
		end,
		head = { size = "window", icon = core.mark, title = "Your addons" },
	})
	win.body = UI.Body(win)
	win.keep = UI.Button(win.body, "Keep these", K.KEEP, function()
		KeepOn(shown)
		Close(true)
	end)
	win.keep:HookScript("OnEnter", function(self)
		UI.Tip(self, "Keep these", "You won't be asked about them again. Type /shy addons to see them.", { side = "TOP" })
	end)
	win.keep:HookScript("OnLeave", function(self) UI.TipHide(self) end)
	-- Outside combat, HUD.ReloadKey puts a secure button over this one that runs Answer and reloads. In combat it isn't
	-- there, so this click turns them off and asks for the reload.
	win.go = UI.Button(win.body, FEET.decide[2], K.GO, function()
		Answer()
		Close(true)
	end)
	win.go:SetPrimary(true)
	win.go:SetPoint("BOTTOMRIGHT", win.body, "BOTTOMRIGHT", -K.PAD, K.PAD)
	Shy.HUD.ReloadKey(win.go, function() return Asks(shown) ~= "done" end, function()
		Answer()
		wipe(gate)
		open = false
	end)
	win.keep:SetPoint("RIGHT", win.go, "LEFT", -K.GAP, 0)
	win.safe = UI.Text(win.body, "Nothing is deleted. Type /shy addons to bring any of them back.", K.SMALL, false, C.dim)
	win.safe:SetPoint("LEFT", win.body, "BOTTOMLEFT", K.PAD, K.PAD + K.BUTTON / 2)
	win.safe:SetPoint("RIGHT", win.keep, "LEFT", -K.GAP, 0)
	win.safe:SetJustifyH("LEFT")
	win.safe:SetWordWrap(true)
	-- Only used if the list is taller than VIEW.
	win.scroll = UI.ScrollArea(win.body, K.WIDTH - 2, K.VIEW)
	win.scroll:Hide()
end

local function Lay()
	for _, region in ipairs(made) do region:Hide() end
	wipe(made)
	wipe(rows)
	local function Keep(region)
		made[#made + 1] = region
		return region
	end
	local body, inner = win.body, K.WIDTH - 2 * K.PAD
	local y = UI.HEAD.window.line + UI.LINE + K.PAD
	local say = Keep(UI.Words(body, UI.TextFont(K.TEXT), C.dim))
	say:SetJustifyV("TOP")
	say:SetWordWrap(true)
	say:SetWidth(inner)
	say:SetText(Starting() and "Your new UI does what these do. Two addons doing one job can clash, so turn them off before you set it up."
		or "Your UI already does what these do. Two addons doing one job can clash.")
	say:SetPoint("TOPLEFT", K.PAD, -y)
	y = y + math.ceil(say:GetStringHeight()) + K.GAP + 2
	-- The list's height. Must match what Lines makes.
	local jobs, groups = {}, 0
	for _, entry in ipairs(shown) do
		local job = entry.what or ""
		if not jobs[job] then jobs[job], groups = true, groups + 1 end
	end
	local tall = #shown * K.LINE + ((#shown > K.GROUP and groups > 1) and groups * K.HEAD or 0)
	local lines
	win.scroll:SetShown(tall > K.VIEW)
	if tall > K.VIEW then
		win.scroll:SetPoint("TOPLEFT", 1, -y)
		lines = Lines(win.scroll.content, K.PAD, 0, shown, Keep, Refresh, K.WIDTH - 2 - K.BAR)
		win.scroll.content:SetHeight(tall)
		win.scroll:SetVerticalScroll(0)
		win.scroll:Update()
		y = y + K.VIEW
	else
		lines, y = Lines(body, K.PAD, y, shown, Keep, Refresh, K.WIDTH)
	end
	for i, line in ipairs(lines) do rows[i] = line end
	rows.heads = lines.heads
	UI.BodyFit(win, K.WIDTH, y + K.GAP + K.BUTTON + K.PAD)
	Refresh()
end

function O.Open(all)
	local list = O.Doubled(all)
	if #list == 0 then return false end
	if not win then Create() end
	shown = list
	Lay()
	open = true
	Shy.HUD.Update(win)
	win:Raise()
	return true
end

function O.Clear(go, away)
	if O.Pending() and answered and not open then
		AskReload()
		return true
	end
	if not open and not O.Open() then return false end
	gate.go, gate.away = go, away
	win:Raise()
	return true
end

function O.IsOpen() return open == true end
function O.Window() return win, rows end

-- The job for the change card. With more than MANY addons, there's one box for all of them.
-- due: Doubled's list, made once per login.
local ASK = { MANY = 5, title = "Two addons doing one job", words = "Your UI already does what these do. Two at once can clash.",
	off = "Turn off %s", all = "Turn off all %d", does = "%s does this.", list = "%s. Type /shy addons to pick which." }
local due

if Shy.Changes then Shy.Changes.Add({
	id = "addons", order = 10, title = ASK.title,
	words = function() return ASK.words end,
	rows = function()
		-- Before setup, O.Clear shows the window instead.
		if Starting() then return nil end
		due = due or O.Doubled()
		if #due == 0 then return nil end
		if #due > ASK.MANY then
			local titles = {}
			for i, entry in ipairs(due) do titles[i] = entry.title end
			return { { id = "all", reload = true, label = ASK.all:format(#due), words = ASK.list:format(table.concat(titles, ", ")) } }
		end
		local rows = {}
		for i, entry in ipairs(due) do
			rows[i] = { id = entry.name, reload = true, label = ASK.off:format(entry.title),
				words = entry.say or ASK.does:format(entry.by) }
		end
		return rows
	end,
	apply = function(chosen)
		for _, entry in ipairs(due or {}) do
			if chosen.all or chosen[entry.name] then O.Switch(entry, false) else O.Keep(entry) end
		end
		due = {}
		return true
	end,
	skip = function()
		KeepOn(due)
		due = {}
	end,
}) end

-- Start over at login, and forget addons that aren't installed anymore.
Shy:On("SHY_LOGIN", function()
	wipe(loaded)
	wipe(touched)
	wipe(gate)
	answered = false
	local book = Book()
	for name in pairs(book.off) do
		if not C_AddOns.DoesAddOnExist(name) then book.off[name] = nil end
	end
	-- Turn off libraries that nothing uses anymore. They're gone after the next reload.
	local swept = false
	for _, entry in ipairs(O.List()) do
		if not entry.on and book.off[entry.name] then swept = Sweep(entry, book, Me()) or swept end
	end
	if swept then C_AddOns.SaveAddOns() end
	due = nil
end)

Shy.Command("addons", "other addons doing jobs your UI already does", function()
	if not O.Open(true) then core:Print("none of your other addons do a job your UI already does.") end
end)
