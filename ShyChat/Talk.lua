-- Where you talk and in which language, from the typing row. The row's label ("Say:") is a button that opens the "Talk in"
-- menu (Pad.Channels). The language and emote rows here are also in the chat's menus (Window.lua).
--
-- The game keeps the language in the edit box's `languageID`. This file never writes that field: the game reads it as a
-- gamepad enters a chat window (FocusGamepad), and a value from an addon would taint the rest of that call. The pick is
-- kept here instead, and the line is sent from "ChatFrame.OnEditBoxPreSendText", the game's callback for addons.
-- Sending that way empties the edit box from our code, which taints its text. In gamepad mode the game reads that text as
-- it gives the controls back, so there the pick is neither offered nor used.
--
--   Talk.Now(box)          the language ID a line from this edit box is sent in
--   Talk.Pick(id)          sets the language until the next reload or login, as long as the game's pick lasts
--   Talk.Label(box)        updates the language and the menu button after the label. Returns the button's width, or 0
--   Talk.Rows(root, box)   adds the Language submenu, with one language too. Adds nothing in gamepad mode
--   Talk.EmoteRows(root)   adds the Emotes and Voice emotes submenus

local _, ns = ...
local UI = Shy.UI

local Talk = {}
ns.Talk = Talk

local chosen   -- the language ID picked here. nil: the game's pick applies

-- Chat types sent in the picked language. Whispers are left to the game, which notes who you last told as it sends one.
local SPOKEN = { SAY = true, YELL = true, PARTY = true, RAID = true, RAID_WARNING = true, INSTANCE_CHAT = true, GUILD = true,
	OFFICER = true, CHANNEL = true }
-- The button's caret: its size, its gap after the label, the room between it and the typed text, and its alpha at rest.
local CARET = { size = 10, gap = 1, after = 5, y = -1, rest = 0.6 }
local MARGIN = 3   -- the button reaches this far past the label's left, top and bottom

function Talk.Now(box)
	if chosen then return chosen end
	local id = box and box.languageID
	if id then return id end
	return (select(2, GetDefaultLanguage()))
end

local function NameOf(id)
	for i = 1, GetNumLanguages() do
		local name, each = GetLanguageByIndex(i)
		if each == id then return name end
	end
end

local function Relabel(frame)
	if frame.editBox then ns.Look.EditHeader(frame.editBox) end
end

function Talk.Pick(id)
	chosen = id
	ChatFrameUtil.ForEachChatFrame(Relabel)
end

-- Sends the line in the picked language and empties the edit box, so the game has nothing left to send. Lines the game
-- would send in that language anyway are left to it. So is every line while chat is restricted (boss fights), because an
-- addon can't send then: it goes out in your usual language.
local function Send(_, box)
	if not chosen or UI.PadOn() or C_ChatInfo.InChatMessagingLockdown() then return end
	local kind, text = box:GetChatType(), box:GetText()
	if issecretvalue(kind) or issecretvalue(text) or not SPOKEN[kind] then return end
	if type(text) ~= "string" or not text:find("%S") then return end
	local theirs = box.languageID or select(2, GetDefaultLanguage())
	if chosen == theirs or not C_ChatInfo.CanPlayerSpeakLanguage(chosen) then return end
	local target
	if kind == "CHANNEL" then target = box:GetChannelTarget() end
	C_ChatInfo.SendChatMessage(ChatFrameUtil.SubstituteChatMessageBeforeSend(text), kind, chosen, target)
	box:AddHistory()
	box:SetText("")
end

local buttons = setmetatable({}, { __mode = "k" })   -- edit box -> its menu button

-- Whether the frame under the mouse is a menu button here, or in the menu one of them opened. A secure row's button
-- isn't in the menu: `widget` is the row it covers.
local function Ours(frame)
	local owner = UI.MenuOwner()
	for _, b in pairs(buttons) do
		if frame == b or (owner == b and UI.InMenu(rawget(frame, "widget") or frame)) then return true end
	end
	return false
end

-- On a left click outside the edit box with the keyboard, the game takes the keyboard from it, which closes an empty chat
-- box. It first asks which frames may be clicked without that ("UI.QueryStickyFocusFrames"). A frame is added only while
-- it's the one clicked: the game then stops there. Added on other clicks, it would taint the game's closing of the chat.
local function KeepKeyboard(_, request)
	for _, frame in ipairs(GetMouseFoci()) do
		if Ours(frame) then
			request:AddFrame(frame)
			return
		end
	end
end

local function Lit(b, over)
	b.caret:SetAlpha(over and 1 or CARET.rest)
end

local function Button(box)
	local b = buttons[box]
	if b then return b end
	b = CreateFrame("Button", nil, box)
	b.caret = b:CreateTexture(nil, "ARTWORK")
	UI.Mipped(b.caret, Shy.MEDIA .. "GlyphCaret")
	b.caret:SetSize(CARET.size, CARET.size)
	b:SetPoint("TOPLEFT", box.header, "TOPLEFT", -MARGIN, MARGIN)
	b:SetPoint("BOTTOMRIGHT", b.caret, "BOTTOMRIGHT", MARGIN, -MARGIN)
	b:SetScript("OnEnter", function(self) Lit(self, true) end)
	b:SetScript("OnLeave", function(self) Lit(self, false) end)
	b:SetScript("OnClick", function(self)
		if UI.MenuOwner() == self then
			UI.CloseMenu()
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.Pad.Channels(box, self)
	end)
	Lit(b, false)
	buttons[box] = b
	return b
end

function Talk.Label(box)
	local header, tag = box.header, box.languageHeader
	local up = header:IsShown() and not UI.PadOn()
	local kind = box:GetChatType()
	local name
	if up and not issecretvalue(kind) and SPOKEN[kind] then
		local id = Talk.Now(box)
		if id ~= select(2, GetDefaultLanguage()) then name = NameOf(id) end
	end
	-- The game's test for showing this label never passes, so it only ever hides it.
	if name then
		tag:SetWidth(0)
		tag:SetText(CHAT_LANGUAGE_NAME_TAG:format(name))
		tag:SetTextColor(header:GetTextColor())
	end
	tag:SetShown(name ~= nil)
	if not (up and ns.T.db.editSkin and ns.Pad) then
		if buttons[box] then buttons[box]:Hide() end
		return 0
	end
	local b = Button(box)
	local last = name and tag or box.headerSuffix:IsShown() and box.headerSuffix or header
	if b.last ~= last then
		b.last = last
		b.caret:ClearAllPoints()
		b.caret:SetPoint("LEFT", last, "RIGHT", CARET.gap, CARET.y)
	end
	b.caret:SetVertexColor(header:GetTextColor())
	b:Show()
	return CARET.gap + CARET.size + CARET.after
end

function Talk.Rows(root, box)
	if UI.PadOn() then return end
	local menu = root:CreateButton("Language")
	for i = 1, GetNumLanguages() do
		local name, id = GetLanguageByIndex(i)
		menu:CreateRadio(name, function() return Talk.Now(box) == id end, function() Talk.Pick(id) end)
	end
end

-- An emote's slash command without the slash ("wave"), in the game's language.
local words = {}
local function Word(token)
	if not next(words) then
		for i = 1, MAXEMOTEINDEX do
			local each, command = _G["EMOTE" .. i .. "_TOKEN"], _G["EMOTE" .. i .. "_CMD1"]
			if each and command and not words[each] then words[each] = (command:gsub("^/", "")) end
		end
	end
	return words[token] or token:lower()
end

-- The game lists one faction's battle cry. The one for your side is performed, as its menu does.
local CRIES = { FORTHEALLIANCE = true, FORTHEHORDE = true }
local function Cry(token)
	if not CRIES[token] then return token end
	return UnitFactionGroup("player", true) == "Horde" and "FORTHEHORDE" or "FORTHEALLIANCE"
end

local function Emotes(root, label, list)
	local menu = root:CreateButton(label)
	menu:SetColumns(2)
	for _, token in ipairs(list) do
		menu:CreateButton(Word(token), function() C_ChatInfo.PerformEmote(Cry(token)) end)
	end
end

function Talk.EmoteRows(root)
	Emotes(root, "Emotes", EmoteList)
	Emotes(root, "Voice emotes", TextEmoteSpeechList)
end

function Talk.Init()
	EventRegistry:RegisterCallback("ChatFrame.OnEditBoxPreSendText", Send, Talk)
	EventRegistry:RegisterCallback("UI.QueryStickyFocusFrames", KeepKeyboard, Talk)
	-- A pick in the game's menu replaces ours.
	hooksecurefunc(DEFAULT_CHAT_FRAME.editBox, "SetGameLanguage", function()
		if chosen then Talk.Pick(nil) end
	end)
	local events = CreateFrame("Frame")
	events:RegisterEvent("LANGUAGE_LIST_CHANGED")
	events:RegisterEvent("CAN_PLAYER_SPEAK_LANGUAGE_CHANGED")
	events:SetScript("OnEvent", function()
		if chosen and not C_ChatInfo.CanPlayerSpeakLanguage(chosen) then Talk.Pick(nil) end
	end)
end
