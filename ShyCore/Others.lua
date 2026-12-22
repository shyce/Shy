-- Shy.Others: the addons of other people's this character runs, and those of them doing a job a Shy addon does.
-- As you log in they're on the family's one card (Shy.Changes), a ticked box each: Update turns off the ticked ones
-- and reloads. Until you keep them (unticked, or Keep mine), it asks again at every login: its × only puts it away
-- till the next one. Your addons (/shy addons) is a window of its own that lists every one, kept or off too.
--
-- Before a character is set up that window comes first: setup isn't offered until the list is answered and the reload done
-- (Shy.Others.Clear, asked by Setup.lua). Only the core is loaded then, so a job counts as Shy's when the addon that
-- does it is installed. Once set up, only the parts that are on count.
--
-- What an addon does is known from its folder (Data/Others.lua), else from what it says of itself: its title, its
-- category and its notes. One Shy works with (O.Beside) is never put forward.
--
--   Shy.Others.Beside(folder, by)   the addon in `folder` works with `by` (a Shy addon, or "Shy")
--   Shy.Others.List()      every one: { { name, title, notes, on, runs, by, here, say, beside, members }, ... }, those
--                          a Shy addon does first. by: that Shy addon; here: it is on (or not set up yet: installed);
--                          runs: the game loaded it, or can; members: its folders (its group, what needs it)
--   Shy.Others.Doubled(all)   those a Shy addon does, running and not kept (or switched this session); with `all`
--                          also those off or kept
--   Shy.Others.Clear(go, away)   before setup: true while the list waits for an answer or for its reload, its window
--                          brought up. go(): once they are kept; away(at): setup waits for the next login. at: when
--                          it was closed with nothing decided (false from it: the game closed it, and it comes back);
--                          nil: answered, and the reload is still to come
--   Shy.Others.On(entry)   switched on for this character (as the game will load it)
--   Shy.Others.Switch(entry, on)   on or off for this character now, every folder of it, the game's list saved
--   Shy.Others.Moved(entry)   switched since this session began: the reload brings it in or takes it away
--   Shy.Others.BringBack(count)   every one turned off here back on; count: only how many would come back
--   Shy.Others.Keep(entry)   left on: yours, never put forward again;  Kept(entry)  whether it is
--   Shy.Others.Pending()   anything switched this session
--   Shy.Others.Open(all)   the window: those due, or with `all` every one Shy does, kept or off (/shy addons)
--   Shy.Others.IsOpen()
--
-- Account-wide, by character: ShyCoreDB.addons[character] = { off = { [folder] = true } turned off here,
-- kept = { [name] = true } kept on with a Shy addon doing its job }.

local Shy = Shy
local P, UI = Shy.Profiles, Shy.UI
local C = UI.colors
local core = Shy.core
Shy.core.keep.addons = true

local O = {}
Shy.Others = O

-- The jobs a Shy addon does, the first that fits an addon is its. `words`: the start of a word in its title or
-- category (an addon's title split where its words run together). `phrases`: in its notes, which say more and
-- so must say it plainly. Each is a Lua pattern, lower case, and stands at the start of a word.
local JOBS = {
	{ by = "ShyCore", say = "Shy does all of this", phrases = { "ui replacement", "interface replacement", "complete ui", "ui overhaul" } },
	{ by = "ShyQuest", words = { "quest", "leveling", "levelling" },
		phrases = { "quest log", "quest tracker", "quest helper", "quest objectives", "leveling guide", "levelling guide" } },
	{ by = "ShyBags", words = { "bag", "inventory", "bank" }, phrases = { "your bags", "all bags", "all your bags", "one bag", "bags and bank", "bag and bank" } },
	{ by = "ShyAuction", words = { "auction" }, phrases = { "auction house" } },
	{ by = "ShyMaps", words = { "map", "world ?map", "atlas" }, phrases = { "world map", "fog of war", "dungeon maps?" } },
	{ by = "ShyCore", what = "Minimap", words = { "minimap button", "button bag" }, phrases = { "minimap buttons" } },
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

-- The job each Shy addon does, in a word or two, for an addon's line.
local WHAT = { ShyCore = "Whole UI", ShyQuest = "Quests", ShyBags = "Bags", ShyAuction = "Auction", ShyMaps = "Maps",
	ShyChat = "Chat", ShyPlates = "Nameplates", ShyFrames = "Unit frames", ShyTip = "Tooltips", ShyThreat = "Threat",
	ShyDock = "Action bars", ShyBuffs = "Buffs", ShyXP = "XP bar", ShyHits = "Combat text", ShyGear = "Gear",
	ShyGroup = "Groups", ShyRecap = "Death recap", ShyMonitor = "Performance", ShyTweaks = "Small tweaks",
	ShyWay = "Waypoints", ShyFarm = "Farming", ShySkin = "Skins", ShyKeys = "Keys" }

local beside = {}   -- folder -> what it works with
local loaded = {}   -- folder -> its switch as the session began
local touched = {}  -- folder -> switched by the player this session (what a reload is asked for)

function O.Beside(folder, by) beside[folder] = by end

-- An addon's words without the game's color and picture codes.
local function Plain(text)
	if type(text) ~= "string" then return "" end
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|n", " "))
end

-- Its title without the version some put after it ("Name v1.2.3").
local function Titled(text)
	return (Plain(text):gsub("%s+[vV]?%d+%.[%d%.]*%s*$", ""))
end

local function Has(text, patterns)
	for _, pattern in ipairs(patterns or {}) do
		if text:find("%f[%w]" .. pattern) then return true end
	end
	return false
end

-- A number made from a folder's name: how the addons Shy knows by name are kept (Data/Others.lua), so no name ships.
-- Its name in lower case, each byte added to 31 times what came before, kept under 2^31 - 1.
function O.Hash(name)
	local h = 0
	name = name:lower()
	for i = 1, #name do h = (h * 31 + name:byte(i)) % 2147483647 end
	return h
end

-- Whether an addon loaded now drives a piece of the game's ("minimap") that a part of Shy would drive too. Two
-- hands on one frame clash, so that part stands down while it's here: decided or not yet, kept or not.
-- (Asked on every paint: worked out once a piece, and again when an addon loads.)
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

-- Whether this character has yet to be set up. The family isn't loaded then, or only in part.
local function Starting()
	local setup = Shy.Setup
	return setup ~= nil and setup.Done ~= nil and not setup.Done()
end

-- Whether a Shy addon is on, and whether it is at least installed.
local function Runs(by) return Shy.addons[by:sub(4)] ~= nil end
local function Installed(by) return Runs(by) or C_AddOns.DoesAddOnExist(by) end

-- A folder Shy knows by name: the job, while the Shy addon that does it is installed.
local ALL = { by = "ShyCore", say = "Already covered" }
local function Known(name)
	local by = Shy.OTHERS and Shy.OTHERS[O.Hash(name)]
	if by == "all" then return ALL end
	return by and Installed(by) and { by = by } or nil
end

-- The Shy addon that does what this one does, by what it says of itself: one that is on before one only installed.
-- (Before setup being on says nothing: only the core is.)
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

-- Whether the game loaded an addon, or can when it is asked for. One switched on that the game won't load (out of
-- date, or something it needs is missing) does no job.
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

-- Every addon of someone else's this character runs, or that was turned off here, one row a group (the game groups
-- an addon's own parts under it: its Group). One another needs to load goes with it when a Shy addon does its job,
-- and is left to that one when not (a library). Those a Shy addon does first, then the rest, each by title.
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
	-- The addon it is grouped under, else itself.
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
	-- Whose job each is: a folder of it Shy knows by name (the row then takes that one's title: a group may be headed
	-- by its shared parts), else what its head says of itself.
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
	-- Who is there for whom, by group: one needs another to load, or is named for it (one of its parts in a folder of
	-- its own: "Bars_Skins" for "Bars").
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
	-- Its parts go with it. A Shy addon doing its job, so does all that needs it. Not, and something else still
	-- needs it, it is a library: left to what needs it.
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

-- (With `all`, one turned off here is listed whether or not its Shy addon is on: this is where it comes back.)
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

-- An addon that says it is a library: in its category, its title ("(lib)") or its folder ("Lib...", "!...").
local function Library(name)
	local title = Plain(C_AddOns.GetAddOnTitle(name)):lower()
	local kind = (Plain(C_AddOns.GetAddOnMetadata(name, "Category")) .. " " .. Plain(C_AddOns.GetAddOnMetadata(name, "X-Category"))):lower()
	return name:find("^!") ~= nil or name:lower():find("^lib") ~= nil or title:find("%(lib%)") ~= nil
		or title:find("%f[%w]lib%f[%W]") ~= nil or kind:find("librar") ~= nil
end

-- Another's addon here (not Blizzard's, not ours).
local function Theirs(name)
	if not (name and C_AddOns.DoesAddOnExist(name)) or name:find("^Shy") then return false end
	local _, _, _, _, _, security = C_AddOns.GetAddOnInfo(name)
	return security ~= "SECURE"
end

-- What an addon uses: all it needs to load, all the way down, and the libraries it may use.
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

-- What it used that nothing still on needs, turned off with it (kept in book.with, to come back with it).
-- moving: the player is switching it now (the reload is theirs to ask for).
local function Sweep(entry, book, me, moving)
	local leaving = {}
	for _, name in ipairs(entry.members) do leaving[name] = true end
	local uses = Uses(entry)
	for _, name in ipairs(uses) do leaving[name] = true end
	local still = {}
	for i = 1, C_AddOns.GetNumAddOns() do
		local name = C_AddOns.GetAddOnInfo(i)
		if name and not leaving[name] and On(name) then
			for _, dep in ipairs({ C_AddOns.GetAddOnDependencies(name) }) do still[dep] = true end
			for _, dep in ipairs({ C_AddOns.GetAddOnOptionalDependencies(name) }) do still[dep] = true end
		end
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
	end
	for _, name in ipairs(names) do
		On(name)   -- (what the session began with, read before it changes)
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

-- Every addon turned off here comes back on for this character (Shy.Leave). count: only how many would.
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

-- LINE: an addon's line, its icon ICON, its name NAME and job JOB wide; HEAD: a group's heading, past GROUP lines;
-- VIEW: how tall the list grows before it scrolls, BAR the room its scroll bar takes; KEEP, GO: the foot's buttons.
local K = {
	WIDTH = 680, PAD = 14, GAP = 6, TEXT = UI.TYPE.body, SMALL = UI.TYPE.note, LINE = 34, HEAD = 28, GROUP = 7, ICON = 22, NAME = 120, JOB = 96, SWITCH = 76,
	BUTTON = 24, VIEW = 340, BAR = 16, KEEP = 110, GO = 150,
}

local win, open, shown
local rows, made = {}, {}
local gate = {}        -- setup waiting on the answer (O.Clear): go, away
local answered = false -- the list was answered this session and only the reload is left

-- Those of `list` left on are the player's: never put forward again.
local function KeepOn(list)
	for _, entry in ipairs(list or {}) do
		if O.On(entry) then O.Keep(entry) end
	end
end

local function AskReload() Shy.Reload("Reload to finish switching your addons.", nil, "addons") end

-- The window put away. decided: the foot's button was pressed, not the ×. With an addon switched a reload is due
-- either way. Setup goes on only when nothing waits for one. (at: when it closed. away(at) says false when the game
-- closed the window, not the player: setup brings it back by itself.)
local function Close(decided, at)
	local go, away = gate.go, gate.away
	wipe(gate)
	open = false
	if win then Shy.HUD.Update(win) end
	-- (With a reload to come setup is put away too: it's offered after that one.)
	if away and (not decided or O.Pending()) and away(at) == false then return end
	if O.Pending() then
		answered = decided == true
		AskReload()
		return
	end
	Shy.Unreload("addons")   -- (one asked for before, its switch undone since)
	if decided and go then go() end
end

-- What is asked of `list`: keep them or turn them all off; the reload once one was switched; nothing left to decide.
local function Asks(list)
	if O.Pending() then return "reload" end
	for _, entry in ipairs(list or {}) do
		if O.On(entry) and not O.Kept(entry) then return "decide" end
	end
	return "done"
end
local FEET = { decide = { "Keep these", "Turn off and reload" }, reload = { nil, "Reload" }, done = { nil, "Got it" } }

-- The foot's main button, its work before the reload: everything not kept goes off. With some switched by hand
-- already, those left on were looked at, and are kept.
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

-- A Shy addon's mark, loaded or not.
local function Mark(by)
	local shy = by and Shy.addons[by:sub(4)]
	if shy and shy.icon then return shy.icon end
	return by and C_AddOns.DoesAddOnExist(by) and C_AddOns.GetAddOnMetadata(by, "IconTexture") or Shy.ICON
end

-- A line an addon down `parent` from y, `pad` in from its sides, `width` across: the Shy addon's icon that does its
-- job, its name, the job, who does it, how it stands, and its button. More than GROUP of them stand in groups, a
-- job each: its heading says the job, how many, who does it, and turns them all off (or back on). keep(region):
-- given every region made. changed(): after a switch. Returns the lines (lines.heads: the groups' headings) and
-- where they end.
local function Lines(parent, pad, y, list, keep, changed, width)
	local lines, heads = {}, {}
	lines.heads = heads
	-- (In groups: by who does each, in the order they first come.)
	local order, groups, at = {}, {}, {}
	for _, entry in ipairs(list) do
		local key = entry.by or ""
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
				local any = false
				for _, entry in ipairs(members) do any = any or O.On(entry) end
				for _, entry in ipairs(members) do
					if any and O.On(entry) then O.Switch(entry, false)
					elseif not any and O.Moved(entry) then O.Switch(entry, true) end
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

-- Each group's heading as its addons stand: turn them all off while one is on, else bring them back.
local function TellHeads(heads)
	for _, head in ipairs(heads or {}) do
		local on = 0
		for _, entry in ipairs(head.entries) do
			if O.On(entry) then on = on + 1 end
		end
		head.all.text:SetText(on > 0 and ("Turn off " .. on) or "Undo all")
		head.all:SetWidth(math.ceil(head.all.text:GetStringWidth()) + 4)
	end
end

-- Each line as its addon stands: yours to decide, kept, off, or switched and waiting for the reload. One off
-- steps back.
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
		-- (closed by the ×, Esc or a loading screen: nothing decided; it asks again next time)
		onClose = function()
			if not open then return end
			if not gate.away then return Close() end
			-- (Setup waits on it: who closed it is known a frame later.)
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
	-- The one press turns them off and reloads (the screen's reload key is laid over it). In a fight that key isn't
	-- there: they go off now, and the reload is asked for after.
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
	-- The list, when it is taller than VIEW.
	win.scroll = UI.ScrollArea(win.body, K.WIDTH - 2, K.VIEW)
	win.scroll:Hide()
end

-- A sentence, then a line an addon: its name, at its right the Shy addon that does its job and its button.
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
	-- (How tall the list is, as Lines lays it: a line each, and a heading a group.)
	local jobs, groups = {}, 0
	for _, entry in ipairs(shown) do
		if not jobs[entry.by] then jobs[entry.by], groups = true, groups + 1 end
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

-- Those due, or with `all` every one Shy does; none, nothing shown.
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

-- Setup's way through: nothing of it comes up while this says true. The window already open stays as it is.
-- Answered with the reload still to come, that reload is asked for again.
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

-- On the card as you log in: a box each, or one for all past MANY. Found once a login, as the game loaded them.
local ASK = { MANY = 5, title = "Two addons doing one job", words = "Shy already does what these do, and two at once can clash.",
	off = "Turn off %s", all = "Turn off all %d", does = "%s does this.", list = "%s. Type /shy addons to pick which." }
local due

if Shy.Changes then Shy.Changes.Add({
	id = "addons", order = 10, title = ASK.title,
	words = function() return ASK.words end,
	rows = function()
		-- (A character not set up yet gets the window from setup's offer instead: O.Clear.)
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

-- At login, the switches as the game loaded them, and those turned off here that have left the folder forgotten.
Shy:On("SHY_LOGIN", function()
	wipe(loaded)
	wipe(touched)
	wipe(gate)
	answered = false
	local book = Book()
	for name in pairs(book.off) do
		if not C_AddOns.DoesAddOnExist(name) then book.off[name] = nil end
	end
	-- (What one turned off here left behind, before it was swept with it: it goes at the next reload.)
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
