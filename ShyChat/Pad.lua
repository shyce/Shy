-- Chat on a gamepad, in the game's gamepad mode. While a chat window's edit box has the pad, the core's footer
-- (UI.PadHost) replaces the game's. The game's footer fades out while ours is up.
--   A      Send. The game handles it, we only label it.
--   B      Back. The game handles it too.
--   X      Channel. Picks where the line talks (Pad.Channels).
--   Y      Menu. The open window's tab menu (W.TabMenu).
--   LB/RB  Tabs. Every visible chat window in screen order (Pad.Ring). Each press is a secure click on the game's
--          tab, because the dock is the game's (Look.lua).
--   View   Newest. Back to the newest line while scrolled up.
-- With the row away (ShyChat off) the game handles everything again. Our menus get the chat as `padBack`, so ShyCore
-- gives the pad back to it when they close.
-- Our code never opens chat or gives its edit box the pad. Only you do. Pad.Hold(link) and
-- Pad.HoldTell(chatType, target, shown) wait for that, on "ChatFrame.OnEditBoxFocusGained".

local ADDON, ns = ...
local UI = Shy.UI
local C = UI.colors

local Pad = {}
ns.Pad = Pad

-- Each edit box's chat window. Kept as set, because its parent need not be the window.
local windowOf = setmetatable({}, { __mode = "k" })

local function Tab(frame)
	local name = frame and frame:GetName()
	return name and _G[name .. "Tab"] or nil
end
local function Ours() return ns.Row ~= nil and ns.Row.Window() ~= nil end

-- Every visible chat window in the order the shoulders walk them. A row keeps its order (the dock's or a shell's,
-- Shells.lua). A lone window counts as one. Groups go left to right, higher first on a tie. Built once per frame,
-- because the footer asks four times a draw.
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

-- The window before (-1) or after (1) `frame`, wrapping at both ends.
function Pad.Neighbour(dir, frame)
	if not frame then return nil end
	local list = Pad.Ring()
	local n = #list
	if n < 2 then return nil end
	for i, other in ipairs(list) do
		if other == frame then return list[(i - 1 + dir) % n + 1] end
	end
end

-- A tab press is the game's /click on the window's tab, like the row's buttons (Row.lua's K.CLICK). Within a dock the
-- game moves the pad itself. Elsewhere the macro also clicks a button of ours (Pad.Go). That shows a shell's window
-- and gives it the pad (UI.PadFocus).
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

-- One word per key keeps the footer short.
local function Said(words) return function() return Ours() and words or nil end end
Pad.A = { text = Said("Send") }
Pad.B = { text = Said("Back") }
Pad.X = { text = Said("Channel"), run = function(_, box) Pad.Channels(box) end }
Pad.Y = {
	text = Said("Menu"),
	run = function(_, box)
		local frame = box and windowOf[box]
		local tab = Tab(frame)
		if tab and ns.Window and ns.Window.TabMenu then ns.Window.TabMenu(tab, frame, box, { padBack = frame }) end
	end,
}
-- Shown only while scrolled up. The footer asks on every draw, so this asks the window one thing.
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

-- Chat types the menu offers. `can` hides one you can't be heard in now.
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
-- Opens the game's channel list by clicking the button in the chat's column.
local CHANNELS = "/click ChatFrameChannelButton"
Pad.CHANNELS = CHANNELS
local FIGHT = "You can do this after the fight."

-- True when the line talks there now.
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

-- Sets where the line talks: its chat type, and the person or channel the game reads as it sends. A sticky type (the
-- game's `sticky`) stays after you send, as when you type its command. A whisper window always goes back to its person.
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
	-- Has the game write the new label ("Say:"), as its whispers do. Otherwise the line opens with the old one. Our
	-- restyle follows through its hook on UpdateHeader.
	box:UpdateHeader()
end

-- A Battle.net friend with a character in game gets a character whisper, as in the game.
local function Whisper(chatType, target)
	if chatType == "BN_WHISPER" and not issecretvalue(target) then
		local character = ChatFrameUtil.GetCharacterWhisperTargetIfTitleFriend(target)
		if character then return "WHISPER", character end
	end
	return chatType, target
end

-- Tells you where you'll talk next time, a frame after the menu closes. Not if chat is open again.
local function Told(box, words)
	C_Timer.After(0, function()
		if box:HasFocus() then return end
		Shy.Notices.Voice("chat-talk", { priority = 15, hold = 3, glyph = "talk", color = C.head, title = words,
			under = "Open chat to talk" })
	end)
end

-- Waits for chat to open. `link` goes in the line. `talkType` and `talk` say where it talks and to whom.
local held = {}

-- Keeps a pick for when you next open chat. The game resets a line to its lasting type (Say) when it loses the keyboard,
-- so a pick that doesn't last (Yell, a whisper) wouldn't survive until then. With the mouse the line keeps the keyboard
-- while the menu is open, so there's nothing to keep.
local function Hold(box, kind, who)
	if not UI.PadOn() and box:HasFocus() then return end
	held.talkType, held.talk = kind, who
end

-- A menu pick. The line talks there now.
local function Pick(root, box, words, chatType, target)
	local row = root:CreateRadio(words, function() return Is(box, chatType, target) end, function()
		local kind, who = Whisper(chatType, target)
		Pad.Talk(box, kind, who)
		Hold(box, kind, who)
		Told(box, words)
	end)
	return row
end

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
		if not issecretvalue(last) then reply:SetDetail(Ambiguate(last, "none")) end
	end
	for i = 1, math.min(PEOPLE, #list) do
		local talk = list[i]
		Pick(root, box, talk.shown, talk.bn and "BN_WHISPER" or "WHISPER", talk.name)
	end
end

-- World channels you aren't in (General, Trade...), by name, from the game's channel list.
local JOIN = { NEW = "Join", OFF = "Not here", FAILED = "Couldn't join it here", WAIT = 0.25, TRIES = 12,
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

-- Joins a channel, shown in this window as the game's /join does. Once the game lists it, the line talks there.
function Pad.Join(box, name)
	local frame = windowOf[box] or DEFAULT_CHAT_FRAME
	JoinPermanentChannel(name, nil, frame:GetID(), 1)
	local tries = 0
	local function Look()
		local F = ns.Format
		for _, channel in ipairs(F and F.channels or {}) do
			if channel.name == name and not channel.off then
				Pad.Talk(box, "CHANNEL", channel.num)
				Hold(box, "CHANNEL", channel.num)
				Told(box, channel.num .. ". " .. name)
				return
			end
		end
		tries = tries + 1
		if tries < JOIN.TRIES then
			C_Timer.After(JOIN.WAIT, Look)
		else
			-- The game refused or never answered. Say so.
			Shy.Notices.Voice("chat-talk", { priority = 15, hold = 3, glyph = "talk", color = C.alert, title = name,
				under = JOIN.FAILED })
		end
	end
	C_Timer.After(JOIN.WAIT, Look)
end

-- Opens the menu of where the line talks. Each row is a place you can be heard now. The current one is ticked. The X key
-- opens it beside the line. With the mouse it opens at `button`, the line's label (Talk.lua).
function Pad.Channels(box, button)
	local frame = box and windowOf[box]
	if not frame then return end
	local function Write(root)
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
			-- Listed but you can't talk in it here. Greyed, as in the game's menus.
			if channel.off then
				row:SetEnabled(false)
				row:SetDetail(JOIN.OFF)
			end
		end
		for _, name in ipairs(open) do
			local row = root:CreateRadio(name, function() return false end, function() Pad.Join(box, name) end)
			row:SetDetail(JOIN.NEW)
		end
		People(root, box)
		root:CreateDivider()
		if ns.Talk then ns.Talk.Rows(root, box) end
		local manage = root:CreateButton("Join or leave")
		if InCombatLockdown() then
			manage:SetEnabled(false)
			manage:SetTooltip(FIGHT)
		else
			manage:SetSecure({ type = "macro", macrotext = CHANNELS })
		end
	end
	if button then
		UI.DropMenu(button, Write)
	else
		UI.ContextMenu(box, Write, { row = box, padBack = frame })
	end
end

local HELD, HELD_VOICE = "chat-held", "chat-held-voice"
local TRIES = 10  -- frames a link waits for the game to finish opening the line

local function Notice()
	if not held.link then
		Shy.Notices.Clear(HELD)
		return
	end
	Shy.Notices.Post(HELD, {
		order = 22, glyph = "talk", color = C.head, text = "Link",
		title = "Ready to share",
		says = "It's added to your message next time you open chat.",
		rows = { { link = held.link, text = held.link } },
		dismiss = function() held.link = nil end,
		dismissText = "Drop it",
	})
end

-- Inserts the link once the game has written the line's opening text. That happens the frame after, in
-- ChatFrameEditBoxMixin:OnUpdate (`setText`). Only while the line has focus.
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

function Pad.Opened(_, box)
	if not (held.link or held.talkType) or not box then return end
	if held.talkType then
		Pad.Talk(box, held.talkType, held.talk)
		held.talkType, held.talk = nil, nil
	end
	if held.link then C_Timer.After(0, function() Put(box, TRIES) end) end
end

-- A link for the chat line. It goes in at once while you're typing. Otherwise it waits on the header until you next
-- open chat. One at a time, and the newest wins. Returns true when taken.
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

-- The line talks to someone when you next open chat. For a whisper answered from the header on a gamepad.
function Pad.HoldTell(chatType, target, shown)
	if not (chatType and target) then return end
	held.talkType, held.talk = Whisper(chatType, target)
	Shy.Notices.Voice(HELD_VOICE, { priority = 20, hold = 4, glyph = "talk", color = C.head, title = shown or "Whisper",
		under = "Open chat to answer" })
end

-- The game's footer is the legend under the edit box and the dock's shoulder marks. They fade while ours is up.
-- They're never moved or hidden.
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
-- The game puts its right-stick mark by the open window's scroll bar, parented to the thumb (FocusGamepad). Our glyph
-- is its child, so it moves and hides with it. The game's art fades under it. The footer calls this on every draw, so
-- only a change does anything.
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

-- The region the gamepad footer anchors around: the enclosing restyled chat housing when shown (clearing both
-- the tab header on top and the typing row on the bottom), or the chat window itself.
function Pad.Anchor(box)
	local frame = windowOf[box]
	if not frame then return box end
	local housing = Shy.HUD and Shy.HUD.HousingOf
	if housing then
		local owner = (frame.isDocked or frame == DEFAULT_CHAT_FRAME) and DEFAULT_CHAT_FRAME or frame
		local region = housing(owner)
		if region then return region end
	end
	return frame
end

-- Sets up every chat window's edit box. Runs again for windows opened later, like a whisper's.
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
			-- The window is the panel the game focuses. So after a tab press the new window's footer is ours from the
			-- start, before the game puts the pad on the line.
			UI.PadHost(box, { align = "LEFT", on = On, off = Off, panel = frame, anchor = Pad.Anchor })
		end
	end
end

function Pad.Init()
	-- Registered once. It fires as you open chat and does nothing while nothing waits.
	EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusGained", Pad.Opened, Pad)
	if not UI.PadAction then return end
	Pad.Tell()
	hooksecurefunc("FCF_OpenTemporaryWindow", Pad.Tell)
	hooksecurefunc("FCF_OpenNewWindow", Pad.Tell)
end
