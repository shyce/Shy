-- The run: the group you're putting together, who's in it and their roles, and the messages written from it.
--
-- It's saved per character in ns.char.run, nil when there's none:
--   key, name, min, max, size   what it's for. `key` is an entry in Data, or "custom"
--   quest                       the quest's ID, for a quest's run
--   need                        how many of each role you want
--   roles, guessed, game        by name: their role here, whether we guessed it, and the role the game last had
--   classes                     only look for these classes. Empty means any
--
-- Roles sync both ways with the game's party roles.

local ADDON, ns = ...
local T, D = ns.T, ns.Data
local R = {}
ns.Run = R

local POST_WAIT = 30   -- seconds between chat posts
local FROM_GAME = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }
local TO_GAME = { tank = "TANK", healer = "HEALER", dps = "DAMAGER" }

function R.Get()
	return ns.char.run
end

-- The group

-- Returns everyone in the group, you included. Members with a secret name are left out.
function R.Members()
	local list = {}
	local me = ns.Me()
	local function Add(unit)
		local name = ns.FullName(unit)
		if not name then return end
		local _, class = UnitClass(unit)
		local level = UnitLevel(unit)
		local role = UnitGroupRolesAssigned(unit)
		list[#list + 1] = {
			name = ns.Short(name),
			unit = unit,
			class = not issecretvalue(class) and class or nil,
			level = not issecretvalue(level) and level > 0 and level or nil,
			role = not issecretvalue(role) and FROM_GAME[role] or nil,
			me = name == me,
		}
	end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do Add("raid" .. i) end
	else
		Add("player")
		for i = 1, GetNumSubgroupMembers() do Add("party" .. i) end
	end
	return list
end

function R.Count()
	return math.max(1, GetNumGroupMembers())
end

function R.IsFull()
	local run = R.Get()
	return run ~= nil and R.Count() >= run.size
end

function R.CanInvite()
	return not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end

function R.Have()
	local run = R.Get()
	local have = { tank = 0, healer = 0, dps = 0 }
	for _, m in ipairs(R.Members()) do
		local role = run.roles[m.name]
		if role then have[role] = have[role] + 1 end
	end
	return have
end

function R.Missing()
	local run = R.Get()
	local have = R.Have()
	local missing, total = {}, 0
	for _, role in ipairs(D.ROLES) do
		missing[role] = math.max(0, run.need[role] - have[role])
		total = total + missing[role]
	end
	return missing, total
end

-- Gives every member a role: the game's, else what you recruited them for or what they said they'd play, else DPS.
-- DPS counts as a guess if their class can also tank or heal.
function R.FillRoles()
	local run = R.Get()
	if not run then return end
	run.guessed = run.guessed or {}
	run.game = run.game or {}
	for _, m in ipairs(R.Members()) do
		-- Only when the game's role changes. Otherwise it would undo a role set here that UnitSetRole refused.
		if m.role ~= run.game[m.name] then
			run.game[m.name] = m.role
			if m.role then
				run.roles[m.name] = m.role
				run.guessed[m.name] = nil
				if m.me then ns.char.role = m.role end
			end
		end
		if not run.roles[m.name] then
			local p = ns.People.Get(m.name)
			-- For you: what you picked, else the one role ticked in the Group Finder, else your build's.
			local known = m.me and (ns.char.role or ns.Listing.SoloRole() or Shy.Role()) or (p and (p.role or p.said))
			if known and D.CanFill(m.class, known) then
				run.roles[m.name] = known
			else
				run.roles[m.name] = "dps"
				run.guessed[m.name] = D.CanFill(m.class, "tank") or D.CanFill(m.class, "healer") or nil
			end
		end
	end
end

function R.IsGuess(name)
	local run = R.Get()
	return run.guessed ~= nil and run.guessed[name] == true
end

-- Sets a role in the game too. Leaders and assistants can set anyone's, you can always set yours. Solo, it ticks the
-- role on your listing. Does nothing in combat.
local function TellGame(name, role)
	if InCombatLockdown() then return end
	local mine = name == ns.Me()
	if not IsInGroup() then
		if mine then ns.Listing.SyncRoles() end
		return
	end
	if not mine and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then return end
	for _, m in ipairs(R.Members()) do
		if m.name == name then UnitSetRole(m.unit, TO_GAME[role]) end
	end
end

-- Call from a click only, because UnitSetRole needs one. You can set your own role without a run, and the next one
-- starts with it.
function R.SetRole(name, role)
	local run = R.Get()
	if run then
		run.roles[name] = role
		if run.guessed then run.guessed[name] = nil end
	end
	if name == ns.Me() then ns.char.role = role end
	TellGame(name, role)
	ns.Changed()
end

function R.CanRoleCheck()
	return IsInGroup() and (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player"))
end

function R.RoleCheck()
	if R.CanRoleCheck() then InitiateRolePoll() end
end

-- Returns the run's Data entry (a dungeon, raid or zone), or nil for a custom run.
function R.Dungeon()
	local run = R.Get()
	return run and D.byKey[run.key] or nil
end

-- Returns "17-26", "40 players" for a raid, or "17-26 · Group quests" for a zone.
function R.Detail()
	local run = R.Get()
	local d = R.Dungeon()
	if not d then return run and (run.min .. "-" .. run.max) or "" end
	if d.kind == "raid" then return d.size .. " players" end
	if d.kind == "zone" then return d.min .. "-" .. d.max .. "  \194\183  " .. (d.group or "Group quests") end
	return d.min .. "-" .. d.max
end

function R.AdjustNeed(role, delta)
	local run = R.Get()
	run.need[role] = math.max(0, math.min(run.size, run.need[role] + delta))
	ns.Changed()
end

-- which: "min" or "max". The other one moves too if they'd cross.
function R.AdjustLevel(which, delta)
	local run = R.Get()
	local value = math.max(1, math.min(GetMaxPlayerLevel(), run[which] + delta))
	run[which] = value
	if run.min > run.max then
		if which == "min" then run.max = value else run.min = value end
	end
	ns.Changed()
end

-- Starting and finishing

-- Starts a run in place of the current one.
--   key          a key from Data, or "custom"
--   customName   the name of a custom or quest run
--   quest        for a quest's run: { quest = ID, size, level, minLevel }. `size` is the suggested group size
function R.Start(key, customName, quest)
	local old = R.Get()
	local d = D.byKey[key]
	local level = UnitLevel("player")
	local run = { key = key, started = time(), roles = old and old.roles or {}, classes = {} }
	if d then
		run.name, run.min, run.max, run.size = d.name, d.min, d.max, d.size
	else
		run.key, run.name, run.size = "custom", customName, 5
		run.min, run.max = math.max(1, level - 3), math.min(GetMaxPlayerLevel(), level + 3)
	end
	if quest then
		run.name, run.quest = customName, quest.quest
		if quest.size and quest.size > 1 then run.size = quest.size end
		if quest.level then
			run.min = math.max(1, quest.minLevel or (quest.level - 3))
			run.max = math.min(GetMaxPlayerLevel(), math.max(run.min, quest.level + 3))
		end
	end
	run.need = D.DefaultNeed(run.size)
	run.guessed, run.game = old and old.guessed, old and old.game
	ns.char.run = run
	if d and D.category[d.kind] then ns.char.kind = d.kind end
	R.FillRoles()
	ns.Search.Clear()
	ns.Changed()
	if d and d.map then Shy:Fire("SHY_GROUP_RUN", d.map) end
end

-- Call from a click or slash command only: it also removes the run's Group Finder listing, which needs one.
function R.Stop()
	if ns.Listing.State() == "run" then ns.Listing.Remove() end
	ns.char.run = nil
	ns.People.Clear()
	ns.Search.Clear()
	ns.Changed()
end

-- Messages

local function Plural(n, one, many)
	return n == 1 and one or (n .. " " .. many)
end

-- Turns role counts into "tank, healer, 2 DPS", or nil if they're all 0.
local function RoleList(n)
	local parts = {}
	if n.tank > 0 then parts[#parts + 1] = Plural(n.tank, "tank", "tanks") end
	if n.healer > 0 then parts[#parts + 1] = Plural(n.healer, "healer", "healers") end
	if n.dps > 0 then parts[#parts + 1] = Plural(n.dps, "DPS", "DPS") end
	if #parts > 0 then return table.concat(parts, ", ") end
end

-- The missing roles in words, or nil if there are none.
function R.NeedText()
	return RoleList((R.Missing()))
end

-- The roles you have in words, or nil if there are none. `have` defaults to the run's.
function R.HaveText(have)
	return RoleList(have or R.Have())
end

-- Role words for whispers.
R.ARTICLE = { tank = "a tank", healer = "a healer", dps = "a dps" }
R.BARE = { tank = "tank", healer = "heal", dps = "dps" }
R.MANY = { tank = "tanks", healer = "healers", dps = "dps" }

-- Joins words with commas, and `last` ("or", "and") before the final one.
local function List(words, last)
	if #words <= 1 then return words[1] or "" end
	if #words == 2 then return words[1] .. " " .. last .. " " .. words[2] end
	return table.concat(words, ", ", 1, #words - 1) .. " " .. last .. " " .. words[#words]
end

function R.Or(words)
	return List(words, "or")
end

-- R.HaveText for a sentence: "a healer and 2 dps".
function R.HaveWords(have)
	have = have or R.Have()
	local words = {}
	for _, role in ipairs(D.ROLES) do
		local n = have[role]
		if n > 0 then words[#words + 1] = n == 1 and R.ARTICLE[role] or (n .. " " .. R.MANY[role]) end
	end
	if #words > 0 then return List(words, "and") end
end

-- Returns "Ann" for "Ann Smith" or "Ann-Realm".
function R.FirstName(name)
	return name and name:match("^[^%s%-]+") or ""
end

-- Returns the missing roles someone could fill: the ones they offered in a post or listing, else any their class can
-- play. `missing` defaults to the run's.
function R.RolesFor(candidate, missing)
	missing = missing or R.Missing()
	local offered = candidate and candidate.roles
	if offered and not next(offered) then offered = nil end
	local out = {}
	for _, role in ipairs(D.ROLES) do
		if missing[role] > 0 and (offered and offered[role] or (not offered and D.CanFill(candidate and candidate.class, role))) then
			out[#out + 1] = role
		end
	end
	return out
end

-- Words a message can have in {braces}, in menu order. `whisper` ones only work in whispers. R.Vars fills them in.
R.WORDS = {
	{ key = "dungeon", what = "The run's name" },
	{ key = "need", what = "Roles still missing, like \"tank, 2 DPS\"" },
	{ key = "have", what = "Roles you have, like \"healer, DPS\"" },
	{ key = "tally", what = "Your count and roles, like \"(2/5, have healer)\"" },
	{ key = "left", what = "Spots left" },
	{ key = "count", what = "How many of you there are" },
	{ key = "size", what = "The group's size" },
	{ key = "levels", what = "The run's level range" },
	{ key = "style", what = "Your listing's style" },
	{ key = "me", what = "Your first name" },
	{ key = "myroles", what = "Roles you can play, like \"tank or dps\"" },
	{ key = "level", what = "Your level" },
	{ key = "class", what = "Your class" },
	{ key = "name", what = "Their first name", whisper = true },
	{ key = "group", what = "Your count and roles, like \"We're 2/5 with a healer.\"", whisper = true },
	{ key = "role", what = "The one role you're asking for, like \"a healer\"", whisper = true },
	{ key = "roles", what = "Two roles to pick from, like \"a tank or a dps\"", whisper = true },
	{ key = "choices", what = "Three roles to pick from, like \"tank, heal or dps\"", whisper = true },
}

-- Returns what each word stands for right now. `extra` adds or replaces words. Its `having` replaces the run's role
-- counts.
function R.Vars(extra)
	local run = R.Get()
	local n = R.Count()
	local having = extra and extra.having or (run and R.Have()) or nil
	local have, haveWords = having and R.HaveText(having), having and R.HaveWords(having)
	-- A quest's name gets its zone added: "Gizelton Caravan in Desolace".
	local zone = run and run.quest and R.Dungeon()
	local vars = {
		dungeon = run and (zone and (run.name .. " in " .. zone.name) or run.name) or "",
		count = n,
		size = run and run.size or 5,
		need = run and R.NeedText() or "more",
		left = run and math.max(0, run.size - n) or "",
		levels = run and (run.min .. "-" .. run.max) or "",
		style = ns.Listing.StyleName(),
		me = R.FirstName(ns.Me()),
		myroles = R.MyRoles(),
		level = UnitLevel("player"),
		class = UnitClass("player"),
		name = "",
	}
	for k, v in pairs(extra or {}) do vars[k] = v end
	vars.having = nil
	local count, size = tonumber(vars.count) or 1, tonumber(vars.size) or 5
	-- {group} and {tally} are empty while you're alone. They bring their leading space, so none is left behind.
	if vars.have == nil then vars.have = have or "" end
	if vars.group == nil then
		vars.group = count < 2 and "" or (" We're " .. count .. "/" .. size .. (haveWords and (" with " .. haveWords) or "") .. ".")
	end
	if vars.tally == nil then
		vars.tally = count < 2 and "" or (" (" .. count .. "/" .. size .. (have and (", have " .. have) or "") .. ")")
	end
	return vars
end

-- The game's limit for one chat message.
R.LIMIT = 255

-- Picks the wording a person gets, as a number for R.Fill. It stays the same, so previews match what's sent, until
-- R.Turn moves them to the next one. Each new person starts one further along. R.steady always gives the first.
local seeds, started = {}, 0
function R.Seed(name)
	if R.steady or not name then return 0 end
	if not seeds[name] then
		seeds[name] = started
		started = started + 1
	end
	return seeds[name]
end

function R.Turn(name)
	if name then seeds[name] = R.Seed(name) + 1 end
end

-- The chat post's "name" for R.Seed and R.Turn. No player can have it.
R.POST = "\1post"

-- Splits a message into its wordings, one per line. R.Worded joins them again.
function R.Wordings(text)
	local list = {}
	for line in (text or ""):gmatch("[^\n]+") do
		local way = strtrim(line)
		if way ~= "" then list[#list + 1] = way end
	end
	return list
end

function R.Worded(list)
	return table.concat(list, "\n")
end

local function Choose(template, seed)
	if not template:find("\n", 1, true) then return template end
	local list = R.Wordings(template)
	return list[seed % math.max(1, #list) + 1] or ""
end

-- Returns a message ready to send, at any length. `extra` is for R.Vars. `seed` comes from R.Seed.
function R.FillFull(template, extra, seed)
	local vars = R.Vars(extra)
	local text = Choose(template, seed or 0):gsub("{(%w+)}", function(key)
		return vars[key] ~= nil and tostring(vars[key]) or ""
	end)
	-- An empty word leaves a space behind: "Hi !" becomes "Hi!".
	text = text:gsub("%s+([!,?.])", "%1")
	return strtrim((text:gsub("%s+", " ")))
end

-- R.FillFull, cut to fit one chat message.
function R.Fill(template, extra, seed)
	return R.FillFull(template, extra, seed):sub(1, R.LIMIT)
end

-- Returns the words for a menu or tooltip: { { key, value, what }, ... }. `value` is what it says now ("" if nothing).
-- Pass `whisper` to include the whisper-only ones.
function R.Legend(whisper)
	local vars = R.Vars()
	local out = {}
	for _, word in ipairs(R.WORDS) do
		if whisper or not word.whisper then
			local value = vars[word.key]
			value = value ~= nil and strtrim(tostring(value)) or ""
			out[#out + 1] = { key = word.key, value = value, what = word.what }
		end
	end
	return out
end

-- Returns the whisper that asks someone to join. The message depends on `role`, or without it, on how many of the
-- missing roles they could fill.
function R.AskText(candidate, role, missing)
	local templates = T.db.templates
	local vars = { name = R.FirstName(candidate and candidate.name) }
	local seed = R.Seed(candidate and candidate.name)
	if role then
		vars.role = R.ARTICLE[role]
		return R.Fill(templates.askRole, vars, seed)
	end
	local can = R.RolesFor(candidate, missing)
	if #can == 0 then return R.Fill(templates.ask, vars, seed) end
	if #can == 1 then
		vars.role = R.ARTICLE[can[1]]
		return R.Fill(templates.askRole, vars, seed)
	end
	local words = {}
	for i, r in ipairs(can) do words[i] = R.ARTICLE[r] end
	if #can == 2 then
		vars.roles = R.Or(words)
		return R.Fill(templates.askChoice, vars, seed)
	end
	for i, r in ipairs(can) do words[i] = R.BARE[r] end
	vars.choices = R.Or(words)
	return R.Fill(templates.askFlexible, vars, seed)
end

-- Your roles as "tank or heal": the ones ticked in the Group Finder, else your own, else "help".
function R.MyRoles()
	local words = {}
	local ticked = ns.Listing.Roles()
	for _, role in ipairs(D.ROLES) do
		if ticked[role] then words[#words + 1] = R.BARE[role] end
	end
	local mine = ns.char.role or Shy.Role()
	if #words == 0 and mine and R.BARE[mine] then words[1] = R.BARE[mine] end
	return #words > 0 and R.Or(words) or "help"
end

-- Your next chat post, cut to fit. R.PostFull is the uncut text.
function R.PostText()
	return R.Fill(T.db.templates.post, nil, R.Seed(R.POST))
end

function R.PostFull()
	return R.FillFull(T.db.templates.post, nil, R.Seed(R.POST))
end

-- Chat channels

-- Turns "2. General - Elwynn Forest" into "General".
function R.ChannelBase(name)
	name = name:gsub("^%d+%.%s*", "")
	return (name:gsub("%s+%-%s+.*$", ""))
end

function R.Channels()
	local out = {}
	local list = { GetChannelList() }   -- id, name, disabled, id, name, disabled...
	for i = 1, #list, 3 do
		out[#out + 1] = { id = list[i], name = R.ChannelBase(list[i + 1]) }
	end
	return out
end

-- A channel you never picked in the settings is off, except LookingForGroup.
function R.PostsIn(name)
	local chosen = T.db.postChannels[name]
	if chosen == nil then return name == "LookingForGroup" end
	return chosen
end

function R.PostChannels()
	local out = {}
	for _, channel in ipairs(R.Channels()) do
		if R.PostsIn(channel.name) then out[#out + 1] = channel end
	end
	return out
end

local lastPost = -POST_WAIT

-- Seconds until you can post again. R.PostWait rounds it up.
function R.PostLeft()
	return math.max(0, POST_WAIT - (GetTime() - lastPost))
end

function R.PostWait()
	return math.ceil(R.PostLeft())
end

-- Call from a click only: the game doesn't let addons send to a channel without one.
function R.Post()
	if R.PostWait() > 0 then return end
	local channels = R.PostChannels()
	if #channels == 0 then
		T:Print("no channel to post in. Join LookingForGroup or pick channels in the settings.")
		return
	end
	-- A long post is cut to leave room for the tag.
	local tag = " " .. Shy.UI.CHAT_TAG
	local text = R.PostText():sub(1, 255 - #tag) .. tag
	for _, channel in ipairs(channels) do
		C_ChatInfo.SendChatMessage(text, "CHANNEL", nil, channel.id)
	end
	R.Turn(R.POST)
	lastPost = GetTime()
	ns.Changed()
end

function R.Init()
	local events = CreateFrame("Frame")
	events:RegisterEvent("GROUP_ROSTER_UPDATE")
	events:RegisterEvent("CHANNEL_UI_UPDATE")
	events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
	events:SetScript("OnEvent", function(_, event)
		if event ~= "CHANNEL_UI_UPDATE" then ns.People.SyncRoster() end
		ns.Changed()
	end)
end
