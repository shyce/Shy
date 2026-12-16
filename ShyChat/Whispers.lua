-- Whispers: the people you talk with. A conversation's window is the game's own whisper window (its New Whispers
-- setting, kept on while this is: ShyChat.lua). It is one of the chat's windows, so it wears the chat's look, stands
-- in the rows and is carried, docked and stood with others as any of them (Row.lua, Shells.lua, Tells.lua). Its
-- typing row, its keys and its x are the game's. What is kept here is the people:
--   - what you said to each other, a few lines a person, across reloads. Written into their window as the game
--     opens it, after a line saying who they are.
--   - who whispered you that you haven't read: the head's whispers notice, the count on the info bar, and a word on
--     the head for a whisper no window shows. Read as their window shows, or as you answer.
--   - a person's own rows in their tab's menu.

local ADDON, ns = ...
local UI, N = Shy.UI, Shy.Notices
local C = UI.colors
local T, F = ns.T, ns.Format
local Wh = {}
ns.Whispers = Wh

local db
local BN_LINES = 200     -- a Battle.net conversation is kept for the session only
local LISTED = 8         -- conversations in the notice's list
local NOTICE, VOICE = "whispers", "whisper"
local DOT = "  \194\183  "

local talks = {}         -- key -> { key, name, shown, bn, rec, unread, heardAt, fresh, said }
local heard = {}         -- who whispered this moment, told once the game has opened their windows
local watched = setmetatable({}, { __mode = "k" })   -- whisper windows whose showing is heard

local Post

-- Names: the key is the name chat gives (a first name and a surname, the realm when not yours).

local function Store()
	local kept = ShyChatHistory.whispers
	if type(kept) ~= "table" then
		kept = {}
		ShyChatHistory.whispers = kept
	end
	return kept
end

local function ClassOf(guid)
	if guid == nil or issecretvalue(guid) or guid == "" then return nil end
	local named, class, race = GetPlayerInfoByGUID(guid)
	if issecretvalue(class) or issecretvalue(race) or issecretvalue(named) then return nil end
	return class, race and named and (race .. " " .. named) or race
end

-- Their class color as { r, g, b }, or nil.
local function ClassColor(talk)
	local c = talk.rec.class and RAID_CLASS_COLORS[talk.rec.class]
	return c and { c.r, c.g, c.b }
end

-- Someone, by the name chat gives. Shown, a name is whole: first name and surname.
local function Talk(key, name, bn)
	local talk = talks[key]
	if talk then return talk end
	local rec
	if bn then
		rec = { name = name, lines = {} }
	else
		local kept = Store()
		rec = kept[key] or { name = name, lines = {} }
		kept[key] = rec
	end
	talk = { key = key, name = rec.name or name, bn = bn, rec = rec, unread = 0 }
	talk.shown = bn and talk.name or Shy.Name.Said(talk.name)
	talks[key] = talk
	return talk
end

local function NoticeColor()
	local info = ChatTypeInfo.WHISPER
	return info.r, info.g, info.b
end

local function Named(talk)
	local c = ClassColor(talk)
	return c and UI.Wrap(c, talk.shown) or talk.shown
end

-- The game's window for that person, while it has one open.
local function Frame(talk)
	local Row = ns.Row
	if not (Row and Row.FrameOf) then return nil end
	return Row.FrameOf((talk.bn and "bn:" or "w:") .. talk.name)
end

-- Their window is in sight: open in its row, or standing alone.
local function Seen(talk)
	local frame = Frame(talk)
	return frame ~= nil and frame:IsVisible() == true
end

-- When a conversation last spoke: "now", minutes, else the time of day.
local function Ago(t)
	local d = time() - (t or 0)
	if d < 60 then return "now" end
	if d < 3600 then return math.floor(d / 60) .. " min" end
	return date("%H:%M", t)
end

-- Lines

-- (Its time is the window's to write: Format.lua.)
local function Written(talk, line)
	return (line.me and "You" or talk.shown) .. ": " .. line.m
end

-- A conversation's lines cut to its newest `most`, from the old end, in place.
local function Trim(lines, most)
	local over = #lines - most
	if over <= 0 then return end
	for i = 1, most do lines[i] = lines[i + over] end
	for i = #lines, most + 1, -1 do lines[i] = nil end
end

local function Add(talk, line)
	local lines = talk.rec.lines
	lines[#lines + 1] = line
	Trim(lines, talk.bn and BN_LINES or db.whisperLines)
	talk.rec.at = line.t
	talk.heardAt = GetTime()
end

-- Who a whisper window is for, as kept here: `id` is "w:Name" as the game names them.
local function Of(id)
	if type(id) ~= "string" or id:sub(1, 2) ~= "w:" then return nil end
	return talks[Ambiguate(id:sub(3), "none")]
end

-- Who they are, for the top of their window: their name in their class color and what is known of them. None
-- when only the name is.
function Wh.Who(id)
	local talk = Of(id)
	if not talk then return nil end
	local parts = { Named(talk) }
	local friend = C_FriendList.GetFriendInfo(talk.key)
	if friend and friend.connected and friend.level and friend.level > 0 then parts[#parts + 1] = "Level " .. friend.level end
	if talk.rec.race then parts[#parts + 1] = talk.rec.race end
	if friend and friend.connected and friend.area and friend.area ~= "" then parts[#parts + 1] = friend.area end
	if not parts[2] then return nil end
	return table.concat(parts, DOT)
end

-- What was said with someone before, a line at a time, oldest first, each with when it was said: for the game's
-- own window for that person, which it opens empty. The line that opened it is the game's to write: one heard this
-- very moment is left out.
function Wh.Earlier(id, each)
	local talk = Of(id)
	if not talk then return end
	local lines = talk.rec.lines
	local n = #lines
	if talk.heardAt == GetTime() then n = n - 1 end
	for i = 1, n do each(Written(talk, lines[i]), lines[i].t) end
end

-- The head: the notice counts the people with news, and a whisper nobody sees is said for a moment.

local function Rows()
	local list = {}
	for _, talk in pairs(talks) do
		if talk.rec.lines[1] then list[#list + 1] = talk end
	end
	table.sort(list, function(a, b)
		if (a.unread > 0) ~= (b.unread > 0) then return a.unread > 0 end
		return (a.rec.at or 0) > (b.rec.at or 0)
	end)
	local rows = {}
	for i = 1, math.min(LISTED, #list) do
		local talk = list[i]
		rows[i] = {
			glyph = "talk", tint = talk.unread > 0 and C.alert or C.dim,
			text = talk.shown, color = ClassColor(talk) or C.text,
			right = talk.unread > 0 and (talk.unread .. " new") or Ago(talk.rec.at),
			rightColor = talk.unread > 0 and C.alert or C.dim,
			click = function() Wh.Open(talk.key) end,
		}
	end
	return rows
end

-- The people with news.
local function News()
	local news = 0
	for _, talk in pairs(talks) do
		if talk.unread > 0 then news = news + 1 end
	end
	return news
end

-- On ShyPanel's info bars: how many people whispered you that you haven't read. A click answers the newest of them.
if Shy.Panel then Shy.Panel.Add({ id = "whispers", group = "people", priority = 75, order = 25, bar = "left", at = "left", side = "left", glyph = "note", label = "Whispers",
	desc = "How many people whispered you, until you read them. Hover it to see who.",
	say = function()
		if Shy.addons.Chat ~= T or not (db and db.whispers) then return nil end
		local news = News()
		if news > 0 then return news .. " new", C.alert end
	end,
	tip = function(owner)
		UI.Tip(owner, "Whispers", nil, { side = "TOP", sections = { { rows = Rows() } }, hints = { { "left", "Answer the newest" } } })
	end,
	click = function()
		local newest
		for _, talk in pairs(talks) do
			if talk.unread > 0 and (not newest or (talk.rec.at or 0) > (newest.rec.at or 0)) then newest = talk end
		end
		if newest then Wh.Open(newest.key) end
	end }) end

function Post()
	local news = News()
	if Shy.Panel then Shy.Panel.Changed("whispers") end
	if news == 0 or not db.whispers then
		N.Clear(NOTICE)
		return
	end
	N.Post(NOTICE, {
		order = 20, glyph = "talk", color = NoticeColor, count = news,
		title = "Whispers",
		says = news == 1 and "Someone whispered you. Click to see who." or (news .. " people whispered you. Click to see who."),
		rows = Rows,
		dismiss = function()
			for _, talk in pairs(talks) do talk.unread = 0 end
			Post()
		end,
		dismissText = "Mark all read",
	})
end

local function Speak(talk, text)
	N.Voice(VOICE, {
		priority = 20, hold = 4, glyph = "talk", color = { NoticeColor() },
		title = talk.shown, under = UI.PlainText(text),
		click = function() Wh.Open(talk.key) end,
	})
end

-- Windows in sight have been read.
local function Look()
	local read = false
	for _, talk in pairs(talks) do
		if talk.unread > 0 and Seen(talk) then
			talk.unread = 0
			read = true
		end
	end
	if read then Post() end
end
Look = Shy.Clocked("chat: whispers read", Look)

-- A whisper window's showing is heard from then on: opened in its row, or stood where it is seen.
local function Watch(frame)
	if watched[frame] then return end
	watched[frame] = true
	frame:HookScript("OnShow", function() Look() end)
end

-- You go to someone: their window opens where it stands with others, and you are typing to them. (A tab of the
-- chat's own row opens to a click on it alone.) On a gamepad chat is never opened from here: the line talks to them
-- as you next open it (Pad.HoldTell).
function Wh.Open(key)
	local talk = talks[key]
	if not talk then return end
	local frame = Frame(talk)
	local Sh = ns.Shells
	if frame and Sh and Sh.Open then Sh.Open(frame) end
	if UI.PadOn() and ns.Pad then
		ns.Pad.HoldTell(talk.bn and "BN_WHISPER" or "WHISPER", talk.name, talk.shown)
	elseif talk.bn then
		ChatFrameUtil.SendBNetTell(talk.name)
	else
		ChatFrameUtil.SendTell(talk.name, frame and frame:IsVisible() and frame or nil)
	end
	if talk.unread > 0 then
		talk.unread = 0
		Post()
	end
end

-- A person's own rows in their tab's menu. True when there were any.
function Wh.PersonRows(root, frame)
	local who, kind = frame.chatTarget, frame.chatType
	if not frame.isTemporary or issecretvalue(who) or issecretvalue(kind) then return false end
	if kind ~= "WHISPER" or type(who) ~= "string" or who == "" then return false end
	local name = Ambiguate(who, "none")
	root:CreateButton("Invite to group", function() C_PartyInfo.InviteUnit(name) end)
	if not C_FriendList.GetFriendInfo(name) then
		root:CreateButton("Add friend", function() C_FriendList.AddFriend(name) end)
	end
	return true
end

-- Hearing whispers

local EVENTS = {
	CHAT_MSG_WHISPER = false, CHAT_MSG_WHISPER_INFORM = true,
	CHAT_MSG_BN_WHISPER = false, CHAT_MSG_BN_WHISPER_INFORM = true,
}

-- Who whispered a moment ago, their windows opened by now: a whisper no window shows is news.
local function Told()
	local news = false
	for i = 1, #heard do
		local talk = heard[i]
		heard[i] = nil
		local frame = Frame(talk)
		if frame then Watch(frame) end
		if talks[talk.key] == talk and db.whispers and not (frame and frame:IsVisible()) then
			talk.unread = talk.unread + talk.fresh
			news = true
			Speak(talk, talk.said)
		end
		talk.fresh, talk.said = nil, nil
	end
	if news then Post() end
end
Told = Shy.Clocked("chat: whispers told", Told)

local function Heard(event, text, sender, _, _, _, _, _, _, _, _, _, guid, bnID)
	-- What the game keeps from addons stays in chat alone.
	if issecretvalue(text) or issecretvalue(sender) or type(text) ~= "string" or type(sender) ~= "string" then return end
	local me = EVENTS[event]
	local bn = event == "CHAT_MSG_BN_WHISPER" or event == "CHAT_MSG_BN_WHISPER_INFORM"
	local key
	if bn then
		if issecretvalue(bnID) or type(bnID) ~= "number" or bnID == 0 then return end
		key = "bn:" .. bnID
	else
		key = Ambiguate(sender, "none")
	end
	local talk = Talk(key, sender, bn and bnID or nil)
	if not bn then
		local class, race = ClassOf(guid)
		if class then talk.rec.class, talk.rec.race = class, race end
	end
	Add(talk, { t = time(), m = text, me = me or nil })
	if not db.whispers then return end
	if me then
		-- You answered: read.
		if talk.unread > 0 then
			talk.unread = 0
			Post()
		end
		return
	end
	-- (The game opens their window at this same word, before us or after: looked at once it has.)
	if not talk.fresh then
		talk.fresh = 0
		heard[#heard + 1] = talk
		if #heard == 1 then C_Timer.After(0, Told) end
	end
	talk.fresh, talk.said = talk.fresh + 1, text
end

-- Settings and keeping

function Wh.Apply()
	if not db then return end
	if not db.whispers then
		for _, talk in pairs(talks) do talk.unread = 0 end
	end
	Post()
end

function Wh.Forget()
	wipe(talks)
	wipe(heard)
	Post()
end

function Wh.Init(settings)
	db = settings
	-- (Two places now: a tab of the chat's row, or with your conversations in a whisper window.)
	local how = db.whisperOpen
	db.whisperOpen = (how == "chat" or how == "tab") and "chat" or "shell"
	for key, rec in pairs(Store()) do
		if type(rec) == "table" and type(rec.lines) == "table" and rec.lines[1] then
			Trim(rec.lines, db.whisperLines)
			Talk(key, rec.name or key)
		else
			Store()[key] = nil
		end
	end
	local events = CreateFrame("Frame")
	for event in pairs(EVENTS) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", Shy.Clocked("chat: a whisper heard", function(_, event, ...) Heard(event, ...) end))
	-- A window the game opens for someone: its showing is heard from then on.
	hooksecurefunc("FCF_OpenTemporaryWindow", function(chatType, chatTarget)
		if issecretvalue(chatType) or issecretvalue(chatTarget) or type(chatTarget) ~= "string" then return end
		local Row = ns.Row
		local id = chatType == "WHISPER" and "w:" or chatType == "BN_WHISPER" and "bn:" or nil
		local frame = id and Row and Row.FrameOf and Row.FrameOf(id .. chatTarget)
		if frame then Watch(frame) end
	end)
end

-- The windows are the game's and gone with a reload. What was kept of the ones before them is let go.
function Wh.Restore()
	ShyChatHistory.whisperWindows = nil
	Post()
end

-- /shy chat whispers: the people and their windows as they stand, to copy.
function Wh.Report()
	local out = { ("whispers %s, the game's setting %s, open as %s, in a fight %s"):format(tostring(db.whispers),
		tostring(GetCVar("whisperMode")), tostring(db.whisperOpen), tostring(InCombatLockdown())) }
	for key, talk in pairs(talks) do
		local frame = Frame(talk)
		out[#out + 1] = ("%s: %d lines, %d new, window %s, docked %s, in sight %s"):format(key, #talk.rec.lines, talk.unread,
			tostring(frame and frame:GetName()), tostring(frame and frame.isDocked), tostring(Seen(talk)))
	end
	return table.concat(out, "\n")
end

-- For tests and /shy chat whispers: the people as they stand.
function Wh.State() return talks end
