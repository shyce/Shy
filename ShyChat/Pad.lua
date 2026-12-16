-- The chat on a gamepad, in the game's gamepad mode. On a chat window's line to type in, the family's footer stands
-- under it in place of the game's own (the core's, UI.PadHost: the game's legend and its LB/RB marks by the tabs are
-- faded out while ours is up, and back after). What it offers:
--   A  Send: the game's own key, said only
--   X  Channel: where you talk, the chat's own menu (Pad.Channels): say, your group, your guild, your channels, the
--      people you talk with. The pick is the line's own: the game's way of telling a line where it talks, read as
--      the chat next opens. Its last row opens the game's channel list, pressed securely.
--   Y  Menu: the chat's own menu for the open window (W.TabMenu), the one every tab's right-click opens
--   LB, RB  Tabs: the tab before and after the open one, through every chat window you can see (Pad.Ring): each
--          row in the order you see it (ns.Row's, not the game's dock order), conversations standing on their own
--          too, round from either end. Each is the press a click on the row is: the window's own game tab pressed
--          securely, the dock being the game's alone (Look.lua); then, out of the dock, the window shown and the pad
--          given to it (Pad.Go)
--   View  Newest: back to the newest line, while you have scrolled up
--   B  Back: the game's own
-- The game's mark for the right stick by the window's scroll bar (GamepadScrollBarHint) wears our glyph while our
-- footer stands under the window: the game's own art faded, never moved or hidden (Pad.Hint).
-- With the row away (ShyChat off) all of it is the game's again.
-- A menu of ours takes the pad from the chat, as the game's own menus do. The chat it came from is told the menu as
-- `padBack`, for the core to hand the pad back to as the menu closes.
--
-- Our code never opens chat or puts the pad on its line: only you do (the game's own way). What waits for that is
-- kept here, and done as the chat next opens (the game's own word for it, "ChatFrame.OnEditBoxFocusGained"):
--   Pad.Hold(link)   a link for the line, put in once it is open (another addon's "share in chat": T:Hold). Said
--                    on the head as it waits, and dropped from there (Pad.Drop)
--   Pad.HoldTell(chatType, target, shown)   the line then talks to that person (a whisper answered from the head)

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local Pad = {}
ns.Pad = Pad

-- Each line to type in's own chat window (kept as it is told: its parent need not be the window).
local windowOf = setmetatable({}, { __mode = "k" })

local function Tab(frame)
	local name = frame and frame:GetName()
	return name and _G[name .. "Tab"] or nil
end
-- (With the row away, nothing of ours: the game's footer, as it ships.)
local function Ours() return ns.Row ~= nil and ns.Row.Window() ~= nil end

-- Every chat window you can see, as the shoulders walk them: each window's row in its own order (the dock's, a shell
-- of windows standing together: Shells.lua), a window alone as one, and these left to right across the screen
-- (level, the higher first). Worked out once a moment however often it is asked (the footer asks four times a look).
local RING = { at = -1, list = {}, groups = {}, seen = {} }
local function Left(frame)
	local x = frame:GetLeft()
	return (x == nil or issecretvalue(x)) and 0 or x
end
local function Top(frame)
	local y = frame:GetTop()
	return (y == nil or issecretvalue(y)) and 0 or y
end
function RING.Before(a, b)
	if a.x ~= b.x then return a.x < b.x end
	return a.y > b.y
end
function RING.Group(n, by, frames, one)
	local group = RING.groups[n] or {}
	RING.groups[n] = group
	group.frames, group.one, group.x, group.y = frames, one, Left(by), Top(by)
	return n
end
function Pad.Ring()
	local now = GetTime()
	if RING.at == now then return RING.list end
	RING.at = now
	local list, groups, seen = RING.list, RING.groups, RING.seen
	wipe(list)
	wipe(seen)
	local n = 0
	local Row, Sh = ns.Row, ns.Shells
	if Row and Row.Window() then n = RING.Group(n + 1, GeneralDockManager.primary or DEFAULT_CHAT_FRAME, Row.Frames()) end
	local shells = Sh and Sh.State and Sh.State()
	for _, sh in ipairs(shells or {}) do
		if sh.entry and sh.open and sh.open:IsVisible() then n = RING.Group(n + 1, sh.open, sh.row.Frames()) end
	end
	for _, name in ipairs(CHAT_FRAMES or {}) do
		local frame = _G[name]
		if frame and not frame.isDocked and frame:IsVisible() and not (Sh and Sh.Of and Sh.Of(frame)) then
			n = RING.Group(n + 1, frame, nil, frame)
		end
	end
	for i = n + 1, #groups do groups[i] = nil end
	table.sort(groups, RING.Before)
	for _, group in ipairs(groups) do
		if group.one then
			if not seen[group.one] then
				seen[group.one] = true
				list[#list + 1] = group.one
			end
		else
			for _, frame in ipairs(group.frames) do
				if not seen[frame] then
					seen[frame] = true
					list[#list + 1] = frame
				end
			end
		end
	end
	return list
end

-- The window before (-1) or after (1) `frame` among them, round from either end to the other.
function Pad.Neighbour(dir, frame)
	if not frame then return nil end
	local list = Pad.Ring()
	local n = #list
	if n < 2 then return nil end
	for i, other in ipairs(list) do
		if other == frame then return list[(i - 1 + dir) % n + 1] end
	end
end

-- A tab pressed as the row's own buttons press one: the game's /click of the window's tab (Row.lua's K.CLICK). From
-- tab to tab of its dock the game moves the pad itself. Anywhere else the press goes on to a button of ours
-- (Pad.Go): a window of a shell shown as a click on its tab shows it, and the pad given to it (UI.PadFocus).
local CLICK = "/click %sTab LeftButton"
local GO = CLICK .. "\n/click %s"
function Pad.Go(frame)
	if not frame then return end
	local Sh = ns.Shells
	if Sh and Sh.Of and Sh.Of(frame) then Sh.Open(frame) end
	UI.PadFocus(frame)
end
local GOERS = { [-1] = "ShyChatPadBefore", [1] = "ShyChatPadAfter" }
local function Goer(dir)
	local b = CreateFrame("Button", GOERS[dir], UIParent)
	b:Hide()
	b:SetScript("OnClick", function(self) Pad.Go(self.frame) end)
	return b
end
-- (LB and RB stand together in the footer as one: "Tabs".)
local function Shoulder(dir)
	local goer
	return {
		pair = "Tabs",
		text = function(_, box) return Ours() and Tab(Pad.Neighbour(dir, windowOf[box])) and "Tabs" or nil end,
		secure = function(_, box)
			local from = windowOf[box]
			local frame = Pad.Neighbour(dir, from)
			if not Tab(frame) then return nil end
			local Row = ns.Row
			if Row and Row.Has(from) and Row.Has(frame) then return { type = "macro", macrotext = CLICK:format(frame:GetName()) } end
			goer = goer or Goer(dir)
			goer.frame = frame
			return { type = "macro", macrotext = GO:format(frame:GetName(), GOERS[dir]) }
		end,
	}
end
Pad.LB, Pad.RB = Shoulder(-1), Shoulder(1)

-- (Short words, so the footer stays short: one word a key.)
local function Said(words) return function() return Ours() and words or nil end end
Pad.A = { text = Said("Send") }
Pad.B = { text = Said("Back") }
Pad.X = { text = Said("Channel"), run = function(_, box) Pad.Channels(box) end }
-- The open window's own menu, from its line to type in.
Pad.Y = {
	text = Said("Menu"),
	run = function(_, box)
		local frame = box and windowOf[box]
		local tab = Tab(frame)
		if tab and ns.Window and ns.Window.TabMenu then ns.Window.TabMenu(tab, frame, box, { padBack = frame }) end
	end,
}
-- Scrolled up to read: the newest line again. (Asked at each look of the footer: one question of the window.)
Pad.BACK = {
	text = function(_, box)
		local frame = windowOf[box]
		if not (frame and Ours()) or frame:AtBottom() ~= false then return nil end
		return "Newest"
	end,
	run = function(_, box)
		local frame = windowOf[box]
		if frame then frame:ScrollToBottom() end
	end,
}

-- Where you talk

-- The kinds of talk the menu offers, each while it can be heard: the game's own chat types.
local TALK = {
	{ chatType = "SAY", text = "Say" },
	{ chatType = "YELL", text = "Yell" },
	{ chatType = "PARTY", text = "Party", can = function() return IsInGroup(LE_PARTY_CATEGORY_HOME) end },
	{ chatType = "RAID", text = "Raid", can = function() return IsInRaid(LE_PARTY_CATEGORY_HOME) end },
	{ chatType = "INSTANCE_CHAT", text = "Instance", can = function() return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end },
	{ chatType = "GUILD", text = "Guild", can = function() return IsInGuild() end },
	{ chatType = "OFFICER", text = "Officer", can = function() return IsInGuild() and (IsGuildLeader() or C_GuildInfo.IsGuildOfficer()) end },
}
local PEOPLE = 5   -- the people you talked with last, in the menu
-- The game's channel list, pressed for you: the button in its chat's column that opens it.
local CHANNELS = "/click ChatFrameChannelButton"
Pad.CHANNELS = CHANNELS
local FIGHT = "You can do this after the fight."

-- Whether the line talks there now.
local function Is(box, chatType, target)
	local now = box:GetChatType()
	if issecretvalue(now) or now ~= chatType then return false end
	if chatType == "CHANNEL" then
		local id = box:GetChannelTarget()
		return not issecretvalue(id) and id == target
	end
	if target == nil then return true end
	local tell = box:GetTellTarget()
	return not issecretvalue(tell) and not issecretvalue(target) and tell == target
end

-- The line talks there from now on: its chat type, and who or which channel (attributes the game reads as it
-- sends), and its label says so. A kind that stays (the game's `sticky`) stays after a line is sent, as it does
-- when you type its command. A person's own window always goes back to that person after.
function Pad.Talk(box, chatType, target)
	if not (box and chatType) then return end
	box:SetChatType(chatType)
	if chatType == "CHANNEL" then
		box:SetChannelTarget(target)
	elseif target ~= nil then
		box:SetTellTarget(target)
	end
	local info = ChatTypeInfo[chatType]
	local frame = windowOf[box] or box.chatFrame
	if info and info.sticky == 1 and not (frame and frame.isTemporary) then box:SetStickyType(chatType) end
	-- (The line's label, "Say:", is the game's to write: told the new place as the game's own whisper does, or the
	-- line opens on the old one. Our look of the line follows, through its hook on it.)
	box:UpdateHeader()
end

-- A whisper to someone: by their character, where a friend's other game has one (as the game's own does).
local function Whisper(chatType, target)
	if chatType == "BN_WHISPER" and not issecretvalue(target) then
		local character = ChatFrameUtil.GetCharacterWhisperTargetIfTitleFriend(target)
		if character then return "WHISPER", character end
	end
	return chatType, target
end

-- What was picked, said a moment after the menu, while the chat is not open again: where you talk next time.
local function Told(box, words)
	C_Timer.After(0, function()
		if box:HasFocus() then return end
		Shy.Notices.Voice("chat-talk", { priority = 15, hold = 3, glyph = "talk", color = C.head, title = words,
			under = "Open chat to talk" })
	end)
end

-- What waits for the chat to open (below): a link for the line; talkType, talk: where it talks, and to whom.
local held = {}

-- A pick from the menu. The line talks there now, and again as you next open it: the game puts a line back to its
-- lasting place (Say) as it loses the keyboard, which a pick that doesn't last (Yell, a line in a conversation)
-- would not survive until then.
local function Pick(root, box, words, chatType, target)
	local row = root:CreateRadio(words, function() return Is(box, chatType, target) end, function()
		local kind, who = Whisper(chatType, target)
		Pad.Talk(box, kind, who)
		held.talkType, held.talk = kind, who
		Told(box, words)
	end)
	return row
end

-- The people you talked with last: newest first.
local function Newest(a, b) return (a.rec.at or 0) > (b.rec.at or 0) end
local function People(root, box)
	local Wh = ns.Whispers
	local talks = Wh and Wh.State and Wh.State()
	local list = {}
	for _, talk in pairs(talks or {}) do
		if talk.rec.lines[1] then list[#list + 1] = talk end
	end
	table.sort(list, Newest)
	local last, lastType = ChatFrameUtil.GetLastTellTarget()
	if not (last or list[1]) then return end
	root:CreateSection("People")
	if last then
		local reply = Pick(root, box, "Reply", lastType, last)
		if not issecretvalue(last) then reply:SetSub(Ambiguate(last, "none")) end
	end
	for i = 1, math.min(PEOPLE, #list) do
		local talk = list[i]
		Pick(root, box, talk.shown, talk.bn and "BN_WHISPER" or "WHISPER", talk.name)
	end
end

-- The world's channels you aren't in (the game's channel list: General, Trade...), by name.
local JOIN = { SUB = "Joins it", OFF = "Not where you are", FAILED = "Couldn't join it here", WAIT = 0.25, TRIES = 12,
	WORLD = "CHANNEL_CATEGORY_WORLD" }
local function Unjoined(joined)
	local list, have = {}, {}
	for _, channel in ipairs(joined) do have[channel.name] = true end
	for i = 1, GetNumDisplayChannels() do
		local name, header, _, _, _, active, category = GetChannelDisplayInfo(i)
		if name and not header and not active and category == JOIN.WORLD and not have[name] then list[#list + 1] = name end
	end
	return list
end

-- A channel you weren't in: joined (shown in this chat window, as the game's /join does), and once the game lists
-- it, the line talks there.
function Pad.Join(box, name)
	local frame = windowOf[box] or DEFAULT_CHAT_FRAME
	JoinPermanentChannel(name, nil, frame:GetID(), 1)
	local tries = 0
	local function Look()
		local F = ns.Format
		for _, channel in ipairs(F and F.channels or {}) do
			if channel.name == name and not channel.off then
				Pad.Talk(box, "CHANNEL", channel.num)
				held.talkType, held.talk = "CHANNEL", channel.num
				Told(box, channel.num .. ". " .. name)
				return
			end
		end
		tries = tries + 1
		if tries < JOIN.TRIES then
			C_Timer.After(JOIN.WAIT, Look)
		else
			-- (The game said no, or nothing: said, not left silent.)
			Shy.Notices.Voice("chat-talk", { priority = 15, hold = 3, glyph = "talk", color = C.alert, title = name,
				under = JOIN.FAILED })
		end
	end
	C_Timer.After(JOIN.WAIT, Look)
end

-- X's menu: where the line talks. Each row a place you can be heard now, the one it talks to now ticked.
function Pad.Channels(box)
	local frame = box and windowOf[box]
	if not frame then return end
	UI.ContextMenu(box, function(root)
		root:CreateTitle("Talk in")
		for _, kind in ipairs(TALK) do
			if not kind.can or kind.can() then Pick(root, box, kind.text, kind.chatType) end
		end
		local F = ns.Format
		local channels = F and F.channels or {}
		local open = Unjoined(channels)
		if channels[1] or open[1] then root:CreateSection("Channels") end
		for _, channel in ipairs(channels) do
			local row = Pick(root, box, channel.num .. ". " .. channel.name, "CHANNEL", channel.num)
			-- (Listed, but you can't talk in it where you are: greyed, as the game's own menus have it.)
			if channel.off then
				row:SetEnabled(false)
				row:SetSub(JOIN.OFF)
			end
		end
		for _, name in ipairs(open) do
			local row = root:CreateRadio(name, function() return false end, function() Pad.Join(box, name) end)
			row:SetSub(JOIN.SUB)
		end
		People(root, box)
		root:CreateDivider()
		local manage = root:CreateButton("Join or leave")
		if InCombatLockdown() then
			manage:SetEnabled(false)
			manage:SetTooltip(FIGHT)
		else
			manage:SetSecure({ type = "macro", macrotext = CHANNELS })
		end
	end, { row = box, padBack = frame })
end

-- What waits for the chat to open

local HELD, HELD_VOICE = "chat-held", "chat-held-voice"
local TRIES = 10  -- frames a link waits for the line to stand as the game opened it

local function Notice()
	if not held.link then
		Shy.Notices.Clear(HELD)
		return
	end
	Shy.Notices.Post(HELD, {
		order = 22, glyph = "talk", color = C.head, text = "Link",
		title = "Ready to share",
		says = "It goes in the chat line when you next open chat.",
		rows = { { link = held.link, text = held.link } },
		dismiss = function() held.link = nil end,
		dismissText = "Drop it",
	})
end

-- The link in the line, once the game has written what it opens the line with (ChatFrameEditBoxMixin:OnUpdate,
-- the frame after: `setText`), and only while you are on it.
local function Put(box, tries)
	local link = held.link
	if not link then return end
	if not box:HasFocus() then return end
	if rawget(box, "setText") == 1 and tries > 0 then
		C_Timer.After(0, function() Put(box, tries - 1) end)
		return
	end
	held.link = nil
	box:Insert(link)
	Notice()
end

-- The chat came open, by your hand: what waits goes in.
function Pad.Opened(_, box)
	if not (held.link or held.talkType) or not box then return end
	if held.talkType then
		Pad.Talk(box, held.talkType, held.talk)
		held.talkType, held.talk = nil, nil
	end
	if held.link then C_Timer.After(0, function() Put(box, TRIES) end) end
end

-- A link for the chat line. In it at once while you are typing in chat; else kept, said on the head, and put in
-- as you next open chat. One at a time: a new one takes the place of the last. True when it was taken.
function Pad.Hold(link)
	if type(link) ~= "string" or issecretvalue(link) or link == "" then return false end
	local open = ChatFrameUtil.GetActiveWindow()
	if open and open:HasFocus() then
		open:Insert(link)
		return true
	end
	held.link = link
	Notice()
	Shy.Notices.Voice(HELD_VOICE, { priority = 20, hold = 4, glyph = "talk", color = C.head, title = "Ready to share",
		under = link })
	return true
end
function Pad.Held() return held.link end
function Pad.Drop()
	held.link = nil
	Notice()
end

-- The line talks to someone as you next open chat (a whisper answered from the head, on a gamepad).
function Pad.HoldTell(chatType, target, shown)
	if not (chatType and target) then return end
	held.talkType, held.talk = Whisper(chatType, target)
	Shy.Notices.Voice(HELD_VOICE, { priority = 20, hold = 4, glyph = "talk", color = C.head, title = shown or "Whisper",
		under = "Open chat to answer" })
end

-- The pad's own

-- What the game shows for its own chat footer: the legend under the line to type in, and the dock's marks for its
-- shoulders by the tabs. Faded while ours stands in their place, never moved or hidden.
local function Theirs(box, alpha)
	local frame = windowOf[box]
	local footer = frame and frame.footer
	local legend = footer and footer.inputLegend
	if legend then legend:SetAlpha(alpha) end
	local dock = frame and frame.dock
	for _, hint in ipairs({ dock and dock.LeftTabHint or false, dock and dock.RightTabHint or false }) do
		if hint then hint:SetAlpha(alpha) end
	end
end
-- The game's right-stick mark, where the game stands it by the open window's scroll bar (FocusGamepad: owned by its
-- thumb), in our glyph: ours a child of the game's mark, so it goes where that goes and hides as it hides, and the
-- game's own art faded under it. Asked at each look of the footer: only a change does anything.
local HINT = { SIZE = 24, KEY = "PADRSTICKAXIS" }
function Pad.Hint(box, on)
	local hint = rawget(_G, "GamepadScrollBarHint")
	local art = hint and hint.Texture
	if not (art and UI.PadGlyph) then return end
	local bar = on and windowOf[box] and windowOf[box].ScrollBar
	local thumb = bar and bar.Track and bar.Track.Thumb
	on = thumb ~= nil and hint:GetParent() == thumb
	if HINT.on == on then return end
	HINT.on = on
	if on and not HINT.glyph then
		HINT.glyph = UI.PadGlyph(hint, HINT.SIZE)
		HINT.glyph:SetPoint("CENTER", hint, "CENTER")
	end
	if on then HINT.glyph:Set(HINT.KEY) end
	if HINT.glyph then HINT.glyph:SetShown(on) end
	art:SetAlpha(on and 0 or 1)
end
local function On(box)
	Theirs(box, 0)
	Pad.Hint(box, true)
end
local function Off(box)
	Theirs(box, 1)
	Pad.Hint(box, false)
end

-- Every chat window's line to type in, the ones opened later (a whisper's) too.
local told = setmetatable({}, { __mode = "k" })
local KEYS = { "A", "B", "X", "Y", "LB", "RB", "BACK" }
function Pad.Tell()
	for _, name in ipairs(CHAT_FRAMES or {}) do
		local frame = _G[name]
		local box = frame and frame.editBox
		if box and not told[box] then
			told[box] = true
			windowOf[box] = frame
			for _, key in ipairs(KEYS) do UI.PadAction(box, key, Pad[key]) end
			-- (Its window the panel the game focuses: a tab pressed, the new window's footer is ours from the start,
			-- before the game has its pad on the line.)
			UI.PadHost(box, { align = "LEFT", on = On, off = Off, panel = frame })
		end
	end
end

function Pad.Init()
	-- (Heard once: a word that comes as you open chat, which asks nothing while nothing waits.)
	EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusGained", Pad.Opened, Pad)
	if not UI.PadAction then return end
	Pad.Tell()
	hooksecurefunc("FCF_OpenTemporaryWindow", Pad.Tell)
	hooksecurefunc("FCF_OpenNewWindow", Pad.Tell)
end
