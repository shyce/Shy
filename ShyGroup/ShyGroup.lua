-- ShyGroup: recruiting tool for a group leader. Registration, shared helpers,
-- lifecycle and its /shy group commands.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyGroup\\Media\\"

-- A message's wordings, a line each: every line says the same thing another way, short and friendly, as a person
-- would type it. Each person gets one, and the next thing whispered to them is worded another way (Run.Fill).
local function Says(...)
	return table.concat({ ... }, "\n")
end

local T = Shy:NewAddon(ADDON, {
	suffix = "Group",
	category = "social",
	icon = MEDIA .. "ShyGroup",
	smallIcon = MEDIA .. "ShyGroupSmall",
	savedVariables = "ShyGroupDB",
	-- What a code of your setup carries. `mine` stays yours: what you say to people, where you post, who gets invited.
	share = { settings = "collect expire minimap myLanguage pill takeover", places = "minimapAngle",
		mine = "autoInvite extraWords friendly playstyle postChannels replies skipChannels templates voice", range = { minimapAngle = { 0, 360 } } },
	rest = { collect = false, autoInvite = false },   -- (off with no reload, with OnSleep)
	defaults = {
		-- {words} are filled in when sent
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
			post = "LFM {dungeon}, need {need}{tally}",   -- (one wording: it is written on the Run tab too)
			join = Says(
				"Hi {name}! Level {level} {class} here, any room in {dungeon}? I can {myroles}.",
				"Hey {name}! Got a spot for a level {level} {class} in {dungeon}? I can {myroles}.",
				"Hi {name}, still need people for {dungeon}? Level {level} {class}, I can {myroles}."),
		},
		-- One-click replies in a conversation; act, what a click does once it is said: send | invite | pass | clear
		-- Lines that need no context; the Replies tab adds the ones the run can tell.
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
		-- repliesMine: how many replies you keep, once you changed them (unset: the list above, as it ships)
		collect = "run",        -- whispers that land in Replies: run (while you have a run) | always
		autoInvite = false,     -- invite as soon as someone you asked says yes
		expire = 5,             -- minutes a chat post stays listed
		myLanguage = true,      -- leave out posts in a language you can't read
		skipChannels = {},      -- channel name -> true: don't read it
		postChannels = {},      -- channel name -> true/false: your post goes here; unset = only LookingForGroup
		extraWords = {},        -- dungeon key -> extra words players use for it
		playstyle = Enum.LFGEntryGeneralPlaystyle.FunRelaxed,   -- the style your listing carries
		friendly = false,       -- the listing says new players are welcome
		voice = "none",         -- voice chat the listing offers: none | discord | legacy | custom
		takeover = true,        -- the Group Finder's key and button open ShyGroup
		pill = true,            -- status box while the window is closed
		minimap = true,         -- a minimap button of its own, kept in the strip for quick access
		minimapAngle = 228,     -- degrees around the minimap
	},
})
ns.T = T

BINDING_HEADER_SHYGROUP = "ShyGroup"
BINDING_NAME_SHYGROUP_TOGGLE = "Toggle ShyGroup"

-- ns.Changed() redraws the screens once on the next frame.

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

-- Drops your own realm from a name; other realms are kept.
function ns.Short(name)
	return Ambiguate(name, "none")
end

-- Chat, Who and the Group Finder give "First Surname" as one string; a unit
-- returns the two separately. Joined here so names match. nil if secret.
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

function ns.Ago(t)
	local s = math.max(0, time() - t)
	if s < 45 then return "now" end
	if s < 3600 then return math.floor(s / 60 + 0.5) .. "m" end
	return math.floor(s / 3600 + 0.5) .. "h"
end

-- Seconds until ns.Ago(t) says something else: "now" until 45, the minutes at each half minute, the hours at each
-- half hour. (time() counts whole seconds: never less than one.)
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

-- Seconds until a countdown shown as math.ceil(left) says the next number; nil once it has run out.
function ns.CountWait(left)
	if left <= 0 then return nil end
	return left - math.ceil(left) + 1
end

function T:Apply()
	ns.Parse.Rebuild(self.db.extraWords)
	ns.Changed()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- The wordings earlier versions shipped with, replaced by the new ones where never edited.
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
-- A message saved while choices were written {a|b|c}: the same message as lines, each a way of saying it (the
-- first of every choice, then the second of every choice, and so on; MOST lines). nil: it has no such choice.
-- Words to fill ({name}) have no bar in them and are left alone.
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
-- A message's first way of saying it.
local function First(text)
	return strtrim(text:match("^[^\n]*") or "")
end

-- Your replies changed: the list is yours from here on, and as long as you left it.
function ns.RepliesEdited()
	T.db.repliesMine = #T.db.replies
end

-- The replies as they ship, in place of yours.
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
	-- A message still written with choices becomes lines. One that began as a shipped message is the shipped one.
	for key, shipped in pairs(self.defaults.templates) do
		local lines = type(templates[key]) == "string" and Unchoose(templates[key])
		if lines then
			local same = First(lines) == First(shipped)
			for _, old in ipairs(SHIPPED[key] or {}) do same = same or First(lines) == old end
			templates[key] = same and shipped or lines
		end
	end
	-- The saved list has the shipped one's later lines after it by now (defaults fill what a list lacks): yours ends
	-- where you left it (repliesMine). A list never edited is the shipped one, whatever version saved it: each of its
	-- lines begins as a shipped line does, or was written with choices (only shipped lines ever were). A list with
	-- such a line was marked as yours by mistake, so it is looked at again.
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
	-- kind: the Group Finder category in view (dungeon | raid | zone | custom). browse: the Browse tab's filters and
	-- order; its levels follow yours (low and high unset) until you set them.
	ns.char = Shy.MergeDefaults(ShyGroupCharDB, { people = {}, open = false, tab = 1, kind = "dungeon", browse = ns.BROWSE })
	ns.char.browse.search = nil   -- (typed words are the session's own now)
	local run = ns.char.run
	if run and not run.classes then run.classes = {} end
end

-- The Browse tab's filters as a new character starts them, and as Clear filters leaves them (with levels off).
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

-- Turned off with no reload: its window shut, no whispers kept and nobody invited for you (its rest).
function T:OnSleep()
	if ns.Window and ns.Window.SetOpen then ns.Window.SetOpen(false) end
	ns.Changed()
end

function T:OnWake() ns.Changed() end

-- From the hub and the minimap menu: a click.
function T:OpenWindow()
	ns.Window.SetOpen(true, nil, true)
end

-- Opened or closed by something that is no click or key: the Group Finder is not asked (a search needs one).
function T:SetWindow(open)
	ns.Window.SetOpen(open and true or false)
end
function T:WindowOpen()
	return ns.char ~= nil and ns.char.open == true
end

-- Someone your run reached, by the name chat gives: their entry, or nil.
local function Reached(name)
	if type(name) ~= "string" or issecretvalue(name) or name == "" or not (ns.People and ns.People.All()) then return nil end
	local p = ns.People.Get(name) or ns.People.Get(Ambiguate(name, "none"))
	if not p or p.status == "found" or p.status == "passed" then return nil end
	return p
end

-- Where someone you whisper stands in your run, for chat's list of conversations: words and their color. Nil for
-- someone the run never reached.
function T:Standing(name)
	local p = Reached(name)
	if not p then return nil end
	return ns.People.StatusText(p)
end

-- The window open on someone's conversation (the Replies tab): their seat, the replies and the invite. False for
-- someone the run never reached.
function T:ShowPerson(name)
	local p = Reached(name)
	if not p then return false end
	ns.Window.ShowThread(p.name)
	return true
end

-- Another addon asks for a group: for a dungeon, by instance map ID, or for a quest (ShyQuest: `want` = { name,
-- quest, zone, zones, size, level, minLevel }), as a run named after it. A quest's run is listed under its zone in
-- the Group Finder, where people look for its quests; a custom run only where the Group Finder lists no such zone.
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

-- The key binding and the command: both hardware events.
function ShyGroup_Toggle()
	ns.Window.SetOpen(not ns.char.open, nil, true)
end

-- /shy group: the window. Anything else typed after it is looked for in the settings.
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
