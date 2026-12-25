-- Finds players for your group, or a group for you. This file has the saved settings, startup, the /shy group
-- commands, and the helpers every other file uses.
--
-- A "run" is the group you're putting together (Run.lua). A "person" is anyone you've dealt with for it (People.lua).

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyGroup\\Media\\"

-- A message is saved as one string with a wording per line. Run.Fill sends one of them, so people whispered in a row
-- don't all get the same words.
local function Says(...)
	return table.concat({ ... }, "\n")
end

local T = Shy:NewAddon(ADDON, {
	suffix = "Group",
	category = "social",
	icon = MEDIA .. "ShyGroup",
	smallIcon = MEDIA .. "ShyGroupSmall",
	savedVariables = "ShyGroupDB",
	-- What a shared setup code includes. `mine` is left out of it.
	share = { settings = "collect expire minimap myLanguage pill takeover", places = "minimapAngle",
		mine = "autoInvite extraWords friendly playstyle postChannels replies skipChannels templates voice", range = { minimapAngle = { 0, 360 } } },
	-- Used while the addon is switched off without a reload. OnSleep does the rest.
	rest = { collect = false, autoInvite = false, takeover = false, minimap = false },
	defaults = {
		-- Words in {braces} are filled in when sent (Run.WORDS lists them).
		templates = {
			ask = Says(
				"Hi {name}! Want to come along to {dungeon}?{group}",
				"Hey {name}! Up for {dungeon}?{group}",
				"Hi {name}, we're running {dungeon}. Want to join?{group}"),
			askRole = Says(
				"Hi {name}! We're looking for {role} for {dungeon}, interested?{group}",
				"Hey {name}! We need {role} for {dungeon}. Want in?{group}",
				"Hi {name}, we've got room for {role} in {dungeon}. Want to come?{group}"),
			askChoice = Says(
				"Hi {name}! We're putting together {dungeon} and could use {roles}, whichever you'd like. Interested?{group}",
				"Hey {name}! We need {roles} for {dungeon}, your pick. Want in?{group}",
				"Hi {name}, we've got room for {roles} in {dungeon}. Want to come?{group}"),
			askFlexible = Says(
				"Hi {name}! We're putting together {dungeon}, want to come? What would you rather play, {choices}?{group}",
				"Hey {name}! Up for {dungeon}? You could {choices}, your pick.{group}",
				"Hi {name}, we're running {dungeon}. Want to join? Would you {choices}?{group}"),
			post = "LFM {dungeon}, need {need}{tally}",   -- one wording only: the Run tab edits it in a single box
			join = Says(
				"Hi {name}! Level {level} {class} here, any room in {dungeon}? I can {myroles}.",
				"Hey {name}! Got a spot for a level {level} {class} in {dungeon}? I can {myroles}.",
				"Hi {name}, still need people for {dungeon}? Level {level} {class}, I can {myroles}."),
		},
		-- One-click replies. `act` is what happens after sending: "send" (nothing more), "invite", "pass" (hide them from
		-- the lists) or "clear" (delete the conversation). The Replies tab adds more that depend on the run.
		replies = {
			{ act = "invite", text = Says("Inviting you now!", "Invite's on its way!", "Sending you an invite now.") },
			{ act = "send", text = Says("We're starting in a few minutes, still in?", "Nearly ready to go, still in?",
				"About to head in, you still coming?") },
			{ act = "send", text = Says("Are you on your way?", "You heading over?", "How far out are you?") },
			{ act = "send", text = Says("Done this one before?", "Have you run this one before?", "Been through here before?") },
			{ act = "send", text = Says("Give us a minute, nearly full.", "One sec, just filling the last spot.",
				"Hang tight, one more to find.") },
			{ act = "pass", text = Says("Sorry, we just filled up. Good luck!", "Just filled the last spot, sorry. Good luck!",
				"We're full now, sorry. Hope you find a group!") },
			{ act = "pass", text = Says("That role's covered now, sorry. Maybe next time!", "That role just got filled, sorry. Next time!",
				"We're set for that role now, sorry. Catch you next time!") },
			{ act = "clear", text = Says("No worries, another time.", "All good, maybe next time!", "No problem, catch you next time.") },
		},
		-- `repliesMine` is also saved: the length of a reply list the player edited, nil if they never did.
		collect = "run",        -- keep whispers from strangers: "run" (only during a run) or "always"
		autoInvite = false,
		expire = 5,             -- minutes before a chat post is dropped
		myLanguage = true,      -- hide posts in other languages
		skipChannels = {},      -- channel name -> true: don't read it
		postChannels = {},      -- channel name -> true/false: post there. nil means only LookingForGroup
		extraWords = {},        -- dungeon key -> "word, word"
		playstyle = Enum.LFGEntryGeneralPlaystyle.FunRelaxed,
		friendly = false,       -- "new players welcome" on your listing
		voice = "none",         -- none | discord | legacy | custom
		takeover = true,        -- open this window in place of Blizzard's Group Finder
		pill = true,            -- the run status at the top of the screen (Pill.lua)
		minimap = true,
		minimapAngle = 228,     -- degrees
	},
})
ns.T = T

BINDING_HEADER_SHYGROUP = "ShyGroup"
BINDING_NAME_SHYGROUP_TOGGLE = "Toggle ShyGroup"

-- Call ns.Changed() after any change to the data. It runs every ns.OnChange function once, on the next frame.

local listeners, queued = {}, false

function ns.OnChange(fn) listeners[#listeners + 1] = fn end

local function Flush()
	queued = false
	for _, fn in ipairs(listeners) do fn() end
end

function ns.Changed()
	if queued then return end
	queued = true
	C_Timer.After(0, Flush)
end

-- Removes the realm from a name if it's yours. Every table of names uses this form.
function ns.Short(name)
	return Ambiguate(name, "none")
end

-- Returns "First Surname", or nil if it's secret. Chat, Who and the Group Finder give names that way, but the unit
-- functions return the two parts separately.
function ns.FullName(unit)
	local name, surname = UnitNameUnmodified(unit)
	if issecretvalue(name) or issecretvalue(surname) or not name then return nil end
	if surname and surname ~= "" then
		return name .. Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
	end
	return name
end

function ns.Me()
	return ns.FullName("player") or ""
end

-- Returns a time() value's age as "now", "5m" or "2h".
function ns.Ago(t)
	local s = math.max(0, time() - t)
	if s < 45 then return "now" end
	if s < 3600 then return math.floor(s / 60 + 0.5) .. "m" end
	return math.floor(s / 3600 + 0.5) .. "h"
end

-- Returns the seconds until ns.Ago(t) changes. Ago rounds, so minutes change at the half minute and hours at the half
-- hour. At least 1, because time() only counts whole seconds.
function ns.AgoWait(t)
	local s = math.max(0, time() - t)
	local next
	if s < 45 then
		next = 45
	elseif s < 3600 then
		next = math.min(3600, (math.floor(s / 60 + 0.5) + 0.5) * 60)
	else
		next = (math.floor(s / 3600 + 0.5) + 0.5) * 3600
	end
	return math.max(1, next - s)
end

-- Returns the seconds until a countdown shown as math.ceil(left) changes, or nil when it's over.
function ns.CountWait(left)
	if left <= 0 then return nil end
	return left - math.ceil(left) + 1
end

function T:Apply()
	ns.Parse.Rebuild(self.db.extraWords)
	ns.Changed()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Default messages from older versions. OnLoad replaces a saved one with the current default, since it was never edited.
local SHIPPED = {
	ask = { "Hi! Want to join us for {dungeon}? We're {count}/{size}.", "Hi {name}! Want to come along to {dungeon}?{group}",
		"{Hi|Hey|Hello} {name}! {Want to come along to|Up for|Want to join us for} {dungeon}?{group}" },
	askRole = { "Hi! We need a {role} for {dungeon} - want to join? We're {count}/{size}.",
		"Hi {name}! We're looking for {role} for {dungeon}, interested?{group}",
		"{Hi|Hey|Hello} {name}! {We're looking for|We need|We could use} {role} for {dungeon}, {interested|want in|up for it}?{group}" },
	askChoice = { "Hi {name}! We're putting together {dungeon} and could use {roles}, whichever you'd like. Interested?{group}",
		"{Hi|Hey|Hello} {name}! We're {putting together|getting a group for|gathering people for} {dungeon} and could use {roles}, whichever you'd like. {Interested|Want in}?{group}" },
	askFlexible = { "Hi {name}! We're putting together {dungeon}, want to come? What would you rather play, {choices}?{group}",
		"{Hi|Hey|Hello} {name}! We're {putting together|getting a group for|gathering people for} {dungeon}, want to come? What would you rather play, {choices}?{group}" },
	post = { "LFM {dungeon} - need {need} ({count}/{size})" },
	join = { "Hi! Level {level} {class} here - room for one more in {dungeon}?",
		"Hi {name}! Level {level} {class} here, any room in {dungeon}? I can {myroles}.",
		"{Hi|Hey|Hello} {name}! Level {level} {class} here, {any room in|got a spot left for|still room in} {dungeon}? I can {myroles}." },
}

-- Older versions saved wordings inside one line, as {Hi|Hey|Hello}. This converts them to one wording per line, up to
-- MOST: line 1 takes the first option of every group, line 2 the second. Returns nil if the text has none.
-- Words like {name} have no | and are left alone.
local CHOICES = { FIND = "{([^{}|]*|[^{}]*)}", MOST = 4 }
local function Unchoose(text)
	if not text:find(CHOICES.FIND) then return nil end
	local most = 1
	for group in text:gmatch(CHOICES.FIND) do
		most = math.max(most, select(2, group:gsub("|", "")) + 1)
	end
	local lines = {}
	for k = 1, math.min(most, CHOICES.MOST) do
		local line = text:gsub(CHOICES.FIND, function(group)
			local choices = {}
			for choice in (group .. "|"):gmatch("([^|]*)|") do choices[#choices + 1] = choice end
			return choices[(k - 1) % #choices + 1]
		end)
		lines[k] = strtrim((line:gsub("%s+", " ")))
	end
	return table.concat(lines, "\n")
end

-- Returns a message's first wording.
local function First(text)
	return strtrim(text:match("^[^\n]*") or "")
end

-- Call after any edit to T.db.replies. OnLoad needs the length to restore the list.
function ns.RepliesEdited()
	T.db.repliesMine = #T.db.replies
end

function ns.RepliesReset()
	T.db.replies = Shy.CopyTable(T.defaults.replies)
	T.db.repliesMine = nil
end

function T:OnLoad()
	local templates = self.db.templates
	for key, olds in pairs(SHIPPED) do
		for _, old in ipairs(olds) do
			if templates[key] == old then templates[key] = self.defaults.templates[key] end
		end
	end
	-- Convert messages still in the {a|b} form. If the first wording matches a default, use the current default.
	for key, shipped in pairs(self.defaults.templates) do
		local lines = type(templates[key]) == "string" and Unchoose(templates[key])
		if lines then
			local same = First(lines) == First(shipped)
			for _, old in ipairs(SHIPPED[key] or {}) do same = same or First(lines) == old end
			templates[key] = same and shipped or lines
		end
	end
	-- Loading merges the defaults by index, so a list the player shortened has default replies on the end again.
	-- `repliesMine` is its real length: cut it back to that. With no `repliesMine`, the list counts as edited if any
	-- reply isn't a default one, and is reset to the defaults if not. A reply in the {a|b} form counts as a default,
	-- and `repliesMine` is worked out again when there is one, because it can be wrong in those older saves.
	local replies = self.db.replies
	local mine = self.db.repliesMine
	local chosen = {}
	for _, reply in ipairs(replies) do
		local lines = Unchoose(reply.text or "")
		if lines then
			reply.text, chosen[reply] = lines, true
			mine = nil
		end
	end
	if mine == nil then
		local shipped = {}
		for _, reply in ipairs(self.defaults.replies) do shipped[First(reply.text)] = true end
		mine = false
		for _, reply in ipairs(replies) do
			if not (chosen[reply] or shipped[First(reply.text or "")]) then mine = #replies end
		end
	end
	if mine then
		for i = #replies, mine + 1, -1 do replies[i] = nil end
		self.db.repliesMine = mine
	else
		ns.RepliesReset()
	end
	ShyGroupCharDB = ShyGroupCharDB or {}
	-- `kind` is the Group Finder category being viewed: dungeon, raid, zone or custom.
	ns.char = Shy.MergeDefaults(ShyGroupCharDB, { people = {}, open = false, tab = 1, kind = "dungeon", browse = ns.BROWSE })
	ns.char.browse.search = nil   -- saved by older versions
	local run = ns.char.run
	if run and not run.classes then run.classes = {} end
end

-- The Browse tab's default filters. With no levels.low or levels.high, the range follows your level.
ns.BROWSE = { kind = false, role = false, dungeon = false, order = 1, source = false,
	styles = {}, wanted = {}, classes = {}, levels = { on = true } }

function T:OnLogin()
	ns.Data.Init()
	ns.Parse.Rebuild(self.db.extraWords)
	ns.Run.Init()
	ns.People.Init()
	ns.Board.Init()
	ns.Search.Init()
	ns.Window.Init()
	ns.Pill.Init()
	ns.Listing.Init()
	ns.Changed()
end

-- Runs when the addon is switched off without a reload. The files stay loaded and still get events.
function T:OnSleep()
	if ns.Window and ns.Window.SetOpen then ns.Window.SetOpen(false) end
	ns.Ready.Update()
	ns.Changed()
end

function T:OnWake()
	ns.Ready.Update()
	ns.Changed()
end

-- Call from a click or key only: it also searches the Group Finder, which the game blocks otherwise.
function T:OpenWindow()
	ns.Window.SetOpen(true, nil, true)
end

-- Safe to call from anywhere, because it doesn't search.
function T:SetWindow(open)
	ns.Window.SetOpen(open and true or false)
end

function T:WindowOpen()
	return ns.char ~= nil and ns.char.open == true
end

-- Returns the person with this name, or nil if there's been no contact or you passed on them.
local function Reached(name)
	if type(name) ~= "string" or issecretvalue(name) or name == "" or not (ns.People and ns.People.All()) then return nil end
	local p = ns.People.Get(name) or ns.People.Get(Ambiguate(name, "none"))
	if not p or p.status == "found" or p.status == "passed" then return nil end
	return p
end

-- For ShyChat: returns a person's status ("Says yes") and its color, or nil.
function T:Standing(name)
	local p = Reached(name)
	if not p then return nil end
	return ns.People.StatusText(p)
end

-- For ShyChat: opens a person's conversation in the Replies tab. Returns false if there isn't one to show.
function T:ShowPerson(name)
	local p = Reached(name)
	if not p then return false end
	ns.Window.ShowThread(p.name)
	return true
end

-- Other addons fire this to start a run. For a dungeon, `map` is its instance map ID. For a quest, `map` is nil and
-- `want` is { name, quest, zone, zones, size, level, minLevel }. A quest's run uses its zone's Group Finder listing,
-- or is a custom run if the zone has none.
Shy:On("SHY_GROUP_WANTED", function(map, want)
	if not ns.Window or T.asleep then return end
	local run = ns.Run.Get()
	local d = map and ns.Data.byMap[map]
	if d then
		if not run or run.key ~= d.key then ns.Run.Start(d.key) end
	elseif want and want.name then
		local zone = ns.Data.ZoneNamed(want.zones or { want.zone })
		local key = zone and zone.key or "custom"
		if not run or run.key ~= key or run.name ~= want.name then ns.Run.Start(key, want.name, want) end
	else
		return
	end
	ns.Window.SetOpen(true, 1)
end)

-- Global because the key binding calls it by name.
function ShyGroup_Toggle()
	ns.Window.SetOpen(not ns.char.open, nil, true)
end

-- Anything typed after /shy group that isn't a command searches the settings.
T:Command("", "open or close your group window", function(rest)
	if rest == "" then
		ShyGroup_Toggle()
	elseif Shy.Settings.Find then
		Shy.Settings.Find(rest)
	else
		T:OpenOptions()
	end
end)

local function Done()
	ns.Run.Stop()
	T:Print("run finished.")
end
T:Command("done", "finish your run", Done)
T:Command("stop", nil, Done)
