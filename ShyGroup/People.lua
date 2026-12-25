-- Everyone you've dealt with for the run: their status and your whispers with them. Saved per character in
-- ns.char.people, by name:
--   status           a key of Pp.STATUS. Whispers, system messages and the group roster change it
--   t                time() of the last change or whisper
--   thread, unread   the whispers, as { t, text, out }. `out` is true for yours
--   role             the role you want them for
--   said             the role they said they can play
--   post             the text of their chat post
--
-- Secret whispers can't be read, so they're skipped.

local ADDON, ns = ...
local T, D = ns.T, ns.Data
local Pp = {}
ns.People = Pp

local THREAD_MAX = 40   -- whispers kept per person
local KEEP_HOURS = 3    -- people quiet for longer are dropped at login

-- References to the palette's tables, not copies. A theme change edits them in place.
local C = Shy.UI.colors
local GOOD, ALERT, HOT, BAD, DIM = C.good, C.alert, C.hot, C.bad, C.dim
local STEEL = Shy.Skin.colors.metal

-- Lower `rank` sorts first. `live` means they might still join.
Pp.STATUS = {
	yes       = { text = "Says yes",         color = GOOD,     rank = 1, live = true },
	wants     = { text = "Wants in",         color = GOOD,     rank = 2, live = true },
	replied   = { text = "Replied",          color = ALERT,    rank = 3, live = true },
	whispered = { text = "Whispered you",    color = ALERT,    rank = 4, live = true },
	invited   = { text = "Invited",          color = HOT,    rank = 5, live = true },
	asked     = { text = "Asked",            color = STEEL,    rank = 6, live = true },
	no        = { text = "Says no",          color = BAD,      rank = 7 },
	declined  = { text = "Declined",         color = BAD,      rank = 8 },
	grouped   = { text = "In another group", color = DIM,      rank = 9 },
	busy      = { text = "Busy",             color = DIM,      rank = 10 },
	offline   = { text = "Not online",       color = DIM,      rank = 11 },
	ignoring  = { text = "Ignoring you",     color = DIM,      rank = 12 },
	left      = { text = "Left the group",   color = DIM,      rank = 13 },
	joined    = { text = "In your group",    color = GOOD,     rank = 14 },
	passed    = { rank = 15 },   -- you weren't interested
	found     = { rank = 16 },   -- not contacted yet
}

local people   -- nil until Pp.Init

function Pp.Get(name)
	return people[name]
end

function Pp.All()
	return people
end

-- Returns the person, adding them if they're new. `info` can have class, level and guid.
function Pp.Ensure(name, info)
	local p = people[name]
	if not p then
		p = { name = name, status = "found", t = time(), unread = 0, thread = {} }
		people[name] = p
	end
	if info then
		p.class = info.class or p.class
		p.level = info.level or p.level
		p.guid = info.guid or p.guid
	end
	local post = ns.Board.Get(name)
	if post then p.post = post.text end
	return p
end

local function SetStatus(p, status)
	p.status = status
	p.t = time()
	ns.Changed()
end

local function AddLine(p, text, out)
	local thread = p.thread
	thread[#thread + 1] = { t = time(), text = text, out = out or nil }
	while #thread > THREAD_MAX do table.remove(thread, 1) end
	p.t = time()
end

-- Actions

function Pp.Send(name, text)
	C_ChatInfo.SendChatMessage(text:sub(1, 255), "WHISPER", nil, name)
	ns.Run.Turn(name)   -- the next message gets another wording
end

-- `candidate` is a person, a Who result or a post. Without `role`, the whisper offers every role they could fill.
function Pp.Ask(candidate, role)
	local p = Pp.Ensure(candidate.name, candidate)
	p.role = role or p.role
	p.status = "asked"
	Pp.Send(p.name, ns.Run.AskText(candidate, role))
	ns.Changed()
end

-- Returns the whisper that asks a group for a spot.
function Pp.JoinText(post)
	local d = post.keys[1] and D.byKey[post.keys[1]]
	return ns.Run.Fill(T.db.templates.join, { dungeon = d and d.name or "your group", name = ns.Run.FirstName(post.name),
		myroles = ns.Run.MyRoles() }, ns.Run.Seed(post.name))
end

-- Sets the role you want them for. If they're already in the group, it changes there too.
function Pp.SetRole(name, role)
	local p = Pp.Ensure(name)
	p.role = role
	for _, m in ipairs(ns.Run.Members()) do
		if m.name == name then
			ns.Run.SetRole(name, role)
			return
		end
	end
	ns.Changed()
end

-- Returns a status as text and color, with the role they said: "Says yes, can heal".
function Pp.StatusText(p)
	local status = Pp.STATUS[p.status]
	if Pp.IsIgnored(p.name) then return "Ignored", BAD end
	if p.said and p.status ~= "joined" and p.status ~= "invited" and status.live then
		local can = "can " .. ns.Run.BARE[p.said]
		if p.status == "replied" then return "Can " .. ns.Run.BARE[p.said], status.color end
		return status.text .. ", " .. can, status.color
	end
	return status.text, status.color
end

function Pp.Replies()
	return T.db.replies
end

-- Returns a reply's text as this person would get it.
function Pp.Say(name, reply)
	return ns.Run.Fill(reply.text, { name = ns.Run.FirstName(name) }, ns.Run.Seed(name))
end

-- Returns the "group is full" whisper: the first saved reply that passes on someone. Leave out `name` for a preview.
function Pp.FullText(name)
	for _, reply in ipairs(T.db.replies) do
		if reply.act == "pass" and reply.text ~= "" then return Pp.Say(name, reply) end
	end
	return "Sorry, we just filled up. Good luck!"
end

-- Sends a quick reply, then does its `act`. Replies made for the run can also set a role.
function Pp.Reply(name, reply)
	if not reply or reply.text == "" then return end
	Pp.Send(name, Pp.Say(name, reply))
	if reply.role then Pp.SetRole(name, reply.role) end
	if reply.act == "invite" then
		Pp.Invite(name)
	elseif reply.act == "pass" then
		Pp.Pass(name)
	elseif reply.act == "clear" then
		Pp.Forget(name)
	end
end

function Pp.AskToJoin(post)
	local p = Pp.Ensure(post.name, post)
	p.status = "asked"
	Pp.Send(p.name, Pp.JoinText(post))
	ns.Changed()
end

function Pp.Invite(name)
	if not ns.Run.CanInvite() then
		T:Print("only the group leader or an assistant can invite.")
		return
	end
	local p = Pp.Ensure(name)
	C_PartyInfo.InviteUnit(name)
	SetStatus(p, "invited")
end

-- Hides someone from the lists. Their conversation stays.
function Pp.Pass(name)
	SetStatus(Pp.Ensure(name), "passed")
end

-- These use the game's ignore list.
function Pp.IsIgnored(name)
	return C_FriendList.IsIgnored(name) == true
end

function Pp.Ignore(name)
	C_FriendList.AddIgnore(name)
	Pp.Pass(name)
end

function Pp.Unignore(name)
	C_FriendList.DelIgnore(name)
	local p = people[name]
	if p and p.status == "passed" then SetStatus(p, "found") end
	ns.Changed()
end

-- Deletes someone and their conversation. Group members only lose the conversation.
function Pp.Forget(name)
	local p = people[name]
	if not p then return end
	if p.status == "joined" then
		wipe(p.thread)
		p.unread = 0
	else
		people[name] = nil
	end
	ns.Changed()
end

function Pp.ForgetAll()
	for name in pairs(people) do Pp.Forget(name) end
end

function Pp.Read(name)
	local p = people[name]
	if p and p.unread > 0 then
		p.unread = 0
		ns.Changed()
	end
end

function Pp.Unread()
	local total = 0
	for _, p in pairs(people) do total = total + p.unread end
	return total
end

-- Returns everyone with a conversation: unread first, then the most recent.
function Pp.Threads()
	local list = {}
	for _, p in pairs(people) do
		if #p.thread > 0 then list[#list + 1] = p end
	end
	table.sort(list, function(a, b)
		if (a.unread > 0) ~= (b.unread > 0) then return a.unread > 0 end
		if a.t ~= b.t then return a.t > b.t end
		return a.name < b.name
	end)
	return list
end

function Pp.Waiting()
	local list = {}
	for _, p in pairs(people) do
		if p.status ~= "joined" and Pp.STATUS[p.status].live then list[#list + 1] = p end
	end
	return list
end

function Pp.Clear()
	wipe(people)
	ns.Changed()
end

-- Updates who has joined and who has left.
function Pp.SyncRoster()
	local inGroup = {}
	for _, m in ipairs(ns.Run.Members()) do
		inGroup[m.name] = true
		local p = people[m.name]
		if p and p.status ~= "joined" then
			p.status = "joined"
			p.t = time()
		end
	end
	for name, p in pairs(people) do
		if p.status == "joined" and not inGroup[name] then
			p.status = "left"
			p.t = time()
		end
	end
	ns.Run.FillRoles()
	ns.Changed()
end

-- Whispers

local function ClassAndLevel(guid)
	if not guid or not canaccessvalue(guid) or guid == "" then return end
	local _, class, _, _, _, _, _, level = GetPlayerInfoByGUID(guid)
	return class, level
end

local function OnWhisper(text, sender, guid)
	if T.asleep then return end
	if issecretvalue(text) or issecretvalue(sender) then return end
	local name = ns.Short(sender)
	local p = people[name]
	local run = ns.Run.Get()
	if not p then
		if not run and T.db.collect ~= "always" then return end
		p = Pp.Ensure(name)
		p.status = ns.Parse.Wants(text) and "wants" or "whispered"
	else
		local was = p.status
		local named = ns.Parse.RoleIn(text)
		if named then p.said = named end
		if was ~= "joined" then
			local verdict = ns.Parse.Reply(text)
			if was == "asked" or was == "invited" then
				p.status = verdict or "replied"
			elseif was == "replied" and verdict then
				p.status = verdict
			elseif not Pp.STATUS[was].live then
				-- They'd said no, left or been passed on, and are talking again.
				p.status = verdict == "yes" and "yes" or "replied"
			end
			if T.db.autoInvite and was == "asked" and verdict == "yes"
				and run and ns.Run.CanInvite() and not ns.Run.IsFull() then
				C_PartyInfo.InviteUnit(name)
				p.status = "invited"
			end
		end
	end
	local class, level = ClassAndLevel(guid)
	p.class, p.level, p.guid = class or p.class, level or p.level, guid or p.guid
	AddLine(p, text, false)
	-- `viewing` is the conversation open in the Replies tab.
	if not (ns.char.open and Pp.viewing == name) then p.unread = p.unread + 1 end
	-- If the screen has faded out, bring the group's part of it back for 20 seconds.
	local immersion = Shy.Immersion
	if immersion and immersion.News then immersion.News("group", 20) end
	ns.Changed()
end

-- Every whisper you send comes through here, whether this addon or you sent it.
local function OnWhisperSent(text, target)
	if issecretvalue(text) or issecretvalue(target) then return end
	local p = people[ns.Short(target)]
	if not p then return end
	if p.status == "found" then p.status = "asked" end
	AddLine(p, text, true)
	ns.Changed()
end

-- Invite results. The game only reports them as system messages.

-- Turns a game string like "%s declines your invitation." into a pattern that captures the name.
local function Pattern(template)
	local escaped = template:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	return "^" .. escaped:gsub("%%%%s", "(.+)") .. "$"
end

local SYSTEM = {
	{ Pattern(ERR_INVITE_PLAYER_S), "invited" },
	{ Pattern(ERR_DECLINE_GROUP_S), "declined" },
	{ Pattern(ERR_ALREADY_IN_GROUP_S), "grouped" },
	{ Pattern(ERR_PLAYER_BUSY_S), "busy" },
	{ Pattern(ERR_CHAT_PLAYER_NOT_FOUND_S), "offline" },
	{ Pattern(ERR_BAD_PLAYER_NAME_S), "offline" },
	{ Pattern(ERR_IGNORING_YOU_S), "ignoring" },
}

local function OnSystem(text)
	if issecretvalue(text) then return end
	for _, entry in ipairs(SYSTEM) do
		local name = text:match(entry[1])
		if name then
			local p = people[ns.Short(name)]
			if p and p.status ~= "joined" then SetStatus(p, entry[2]) end
			return
		end
	end
end

function Pp.Init()
	people = ns.char.people
	local cutoff = time() - KEEP_HOURS * 3600
	for name, p in pairs(people) do
		if p.t < cutoff then people[name] = nil end
	end

	local events = CreateFrame("Frame")
	events:RegisterEvent("CHAT_MSG_WHISPER")
	events:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
	events:RegisterEvent("CHAT_MSG_SYSTEM")
	events:SetScript("OnEvent", function(_, event, text, sender, _, _, _, _, _, _, _, _, _, guid)
		if event == "CHAT_MSG_WHISPER" then
			OnWhisper(text, sender, guid)
		elseif event == "CHAT_MSG_WHISPER_INFORM" then
			OnWhisperSent(text, sender)
		else
			OnSystem(text)
		end
	end)
	Pp.SyncRoster()
end
