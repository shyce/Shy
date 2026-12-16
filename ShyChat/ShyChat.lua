-- Registration, defaults, presets, the settings ShyChat takes over from the game, and its commands.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyChat\\Media\\"
ns.MEDIA = MEDIA
-- The most lines kept across a reload, a chat window's or a conversation's. Small on purpose: a few dozen let you
-- pick up where you were, and the saved file is read whole at every login.
ns.HISTORY = 50

local T = Shy:NewAddon(ADDON, {
	suffix = "Chat",
	category = "social",
	icon = MEDIA .. "ShyChat",
	smallIcon = MEDIA .. "ShyChatSmall",
	savedVariables = "ShyChatDB",
	-- What a code of your setup carries. `mine` stays yours: the words you typed.
	share = { settings = "arrowKeys autoBottom brackets bubbleNames bubbleSize bubbles channelStyle classColors compact compactLoot editSkin "
		.. "enabled fade fadeTime font hideRealm history historyLines hoverLinks maxLines mentionColor mentionName mentionSound move "
		.. "nameBrackets outline shadow sidebar spacing spam spamWindow timeColor timeCopy timestamps toolbar whisperInChat whisperLines "
		.. "whisperOpen whisperSound whispers windowSkin", mine = "channelNames typeNames keywords" },
	-- Off with no reload: the game's chat as it ships, its lines, windows, typing row, bubbles and font, its button
	-- column, no whisper windows, no repeats hidden and the whisper sound as often as the game plays it.
	rest = { enabled = false, windowSkin = false, editSkin = false, bubbles = false, whispers = false, spam = false,
		whisperSound = false,
		arrowKeys = false, hoverLinks = false, move = false, font = "game", sidebar = "show", toolbar = "hide" },
	-- Recommended since you set up: whisper windows, which keep a setting of the game's and so ship off.
	recommend = function() return { { round = 2, key = "whispers", value = true } } end,
	defaults = {
		enabled = true,          -- rewrite chat lines
		-- channels
		channelStyle = "short",  -- short | number | numshort | name | blizzard
		brackets = "square",     -- square | round | none
		channelNames = {},       -- channel name -> your short name
		typeNames = {},          -- chat type key -> your short name
		-- names
		classColors = true,
		hideRealm = true,
		nameBrackets = false,
		-- messages
		compact = true,          -- "Thrall says:" -> "Thrall:"
		compactLoot = true,      -- "You receive loot: [x]" -> "+ [x]"
		hoverLinks = true,       -- item/spell tooltips when hovering links
		timestamps = "24",       -- none | 24 | 24s | 12 | 12s
		timeColor = { 0.55, 0.55, 0.58 },
		timeCopy = true,         -- click a timestamp to copy the line
		mentionName = true,
		keywords = "",
		mentionColor = { 1, 0.81, 0.38 },
		mentionSound = true,
		-- window
		font = "default",
		outline = "",
		shadow = true,
		spacing = 1,
		fade = true,
		fadeTime = 60,
		toolbar = "hover",       -- ShyChat's own buttons: show | hover | hide
		sidebar = "hide",        -- Blizzard's button column: show | hover | hide
		autoBottom = 0,          -- seconds before snapping back to the newest line; 0 = off
		arrowKeys = true,
		editSkin = true,         -- restyle the edit box
		windowSkin = true,       -- restyle the windows and tabs (opacity is Theme.Strength)
		move = true,             -- drag the restyled chat by its title strip, resize it by its corner
		-- bubbles
		bubbles = true,          -- chat bubbles in the hover's housing, class and kind shown
		bubbleNames = true,      -- the speaker's name on a plaque
		bubbleSize = 13,         -- text size (the game's is 13)
		-- whispers
		whispers = false,        -- a window for each person you whisper with (it keeps a setting of the game's: asked for)
		whisperInChat = true,    -- whispers show in the chat as well as in their window
		whisperOpen = "shell",   -- shell: with your conversations, a whisper window away from the chat | chat: a tab of the chat's row
		whisperLines = ns.HISTORY,   -- lines kept per conversation
		whisperSound = false,    -- the whisper sound for every whisper, not only the first in a while
		maxLines = 300,
		history = true,
		historyLines = ns.HISTORY,
		spam = true,
		spamWindow = 30,
	},
})
ns.T = T

-- `font` is one file; `family` gives a font family per size and outline (every alphabet).
ns.FONTS = {
	{ value = "default",  text = "Nunito Sans", font = Shy.FONT_TEXT, family = Shy.UI.TextFont },
	{ value = "game",     text = "Game default" },
	{ value = "shy",      text = "Lilita One", font = Shy.FONT },
	{ value = "friz",     text = "Friz Quadrata",    font = "Fonts\\FRIZQT__.TTF" },
	{ value = "arialn",   text = "Arial Narrow",     font = "Fonts\\ARIALN.TTF" },
	{ value = "morpheus", text = "Morpheus",         font = "Fonts\\MORPHEUS.TTF" },
	{ value = "skurri",   text = "Skurri",           font = "Fonts\\SKURRI.TTF" },
}

ns.PRESETS = {
	{
		text = "Clean", desc = "Short tags, compact lines and timestamps. It's the default.",
		values = { channelStyle = "short", brackets = "square", nameBrackets = false, compact = true,
			compactLoot = true, timestamps = "24", toolbar = "hover", sidebar = "hide", fade = true, fadeTime = 60, spacing = 1 },
	},
	{
		text = "Minimal", desc = "No brackets or timestamps, no buttons and a quick fade.",
		values = { channelStyle = "short", brackets = "none", nameBrackets = false, compact = true,
			compactLoot = true, timestamps = "none", toolbar = "hide", sidebar = "hide", fade = true, fadeTime = 20, spacing = 2 },
	},
	{
		text = "Classic+", desc = "Channel numbers, names in brackets and the game's own wording and buttons.",
		values = { channelStyle = "number", brackets = "square", nameBrackets = true, compact = false,
			compactLoot = false, timestamps = "24s", toolbar = "hover", sidebar = "show", fade = false, spacing = 0 },
	},
}

function T:ApplyPreset(preset)
	for k, v in pairs(preset.values) do self.db[k] = v end
	self:Apply()
end

local left = false   -- given back for good (Shy.Leave): the game's settings are left alone this session

-- Default timestamps would double ours: off while ours show, restored after.
local function SyncTimestamps(db)
	if left then return end
	local theirs = GetCVar("showTimestamps")
	if db.enabled and db.timestamps ~= "none" then
		if theirs ~= "none" then
			db.savedBlizzardTimestamps = theirs
			SetCVar("showTimestamps", "none")
		end
	elseif db.savedBlizzardTimestamps then
		SetCVar("showTimestamps", db.savedBlizzardTimestamps)
		db.savedBlizzardTimestamps = nil
	end
end

-- Whisper windows are the game's own, a window for each person you whisper with: its New Whispers setting is kept
-- there while ours are on (in the chat too, or the window alone), and your choice comes back after.
local function SyncWhisperMode(db)
	if left then return end
	local theirs = GetCVar("whisperMode")
	if db.whispers and ns.Whispers then
		local ours = db.whisperInChat and "popout_and_inline" or "popout"
		if theirs ~= ours then
			if db.savedWhisperMode == nil then db.savedWhisperMode = theirs end
			SetCVar("whisperMode", ours)
		end
	elseif db.savedWhisperMode then
		SetCVar("whisperMode", db.savedWhisperMode)
		db.savedWhisperMode = nil
	end
end

-- The game colors every sender name by class at "0" and none at "1". Off is none, whatever it was before.
local function SyncClassColors(db)
	if left then return end
	local want = db.classColors and "0" or "1"
	if GetCVar("chatClassColorOverride") ~= want then SetCVar("chatClassColorOverride", want) end
	db.savedClassColors = nil
end

local rerenderQueued
local function Rerender()
	rerenderQueued = false
	ns.Format.RerenderAll()
end

-- Sliders fire many changes a second: re-render once they settle.
local function QueueRerender()
	if rerenderQueued then return end
	rerenderQueued = true
	C_Timer.After(0.15, Rerender)
end

-- Another addon's message frame (the away board's chat) in the chat's face and spacing, kept so.
function T:Dress(frame)
	if self.db then ns.Window.Dress(frame) end
end

-- Another addon's "share in chat": a link for the chat line, put in at once while you type in chat, else kept and put
-- in as you next open chat yourself (never opened from code: Pad.lua). Said on the head while it waits. One at a
-- time. Hold is true when the link was taken; Held is the one waiting, or nil; Drop lets it go.
function T:Hold(link) return ns.Pad ~= nil and ns.Pad.Hold(link) end
function T:Held() return ns.Pad and ns.Pad.Held() or nil end
function T:Drop() if ns.Pad then ns.Pad.Drop() end end

function T:Apply()
	local db = self.db
	SyncTimestamps(db)
	SyncClassColors(db)
	SyncWhisperMode(db)
	ns.Format.RebuildChannels()
	ns.Format.RebuildMentions()
	ns.Window.ApplyAll()
	if ns.Bubbles then ns.Bubbles.Apply() end
	if ns.Whispers then ns.Whispers.Apply() end
	ns.ApplyWhisperSound()
	QueueRerender()
	if ns.RefreshOptions then ns.RefreshOptions() end
end

-- Parts of Apply, for a setting that touches nothing else: how lines are written, and whose names are colored.
function ns.ApplyLines()
	SyncTimestamps(T.db)
	ns.Format.RebuildChannels()
	ns.Format.RebuildMentions()
	QueueRerender()
end

function ns.ApplyNames()
	SyncClassColors(T.db)
end

-- Kit paint and formatted lines keep the colors they were made with.
Shy:On("SHY_THEME", function()
	if not T.db then return end
	ns.Look.Apply()
	if ns.Bubbles then ns.Bubbles.Apply() end
	QueueRerender()
	if ns.RefreshOptions then ns.RefreshOptions() end
end)

local lastSoundLine, lastSoundTime = nil, 0

-- A line can land in several windows: one sound per line.
function ns.OnMention(lineID)
	if not T.db.mentionSound or lineID == lastSoundLine then return end
	lastSoundLine = lineID
	if GetTime() - lastSoundTime < 3 then return end
	lastSoundTime = GetTime()
	PlaySound(SOUNDKIT.TELL_MESSAGE)
end

-- The game plays its whisper sound for a whisper, then not again until five minutes pass without one. With the
-- setting on, every whisper to you sounds. Ours comes a frame after the whisper, and only when that sound hasn't
-- just played: the game's, a mention's or ours. Only the event is used, never what was said.
local Whisper = { GAP = 3, at = -math.huge }   -- at: when the whisper sound last played, whoever played it

local function Sounded(kit)
	if not issecretvalue(kit) and kit == SOUNDKIT.TELL_MESSAGE then Whisper.at = GetTime() end
end

local function Sound()
	if not T.db.whisperSound or GetTime() - Whisper.at < Whisper.GAP then return end
	PlaySound(SOUNDKIT.TELL_MESSAGE, nil, true)   -- (true: never over one still playing)
end

-- Off, nothing listens for whispers.
function ns.ApplyWhisperSound()
	local on = T.db.whisperSound and true or false
	if on and not Whisper.frame then
		hooksecurefunc("PlaySound", Shy.Clocked("chat: sounds heard", Sounded))
		local later = Shy.Clocked("chat: whisper sound", Sound)
		Whisper.frame = CreateFrame("Frame")
		Whisper.frame:SetScript("OnEvent", function() C_Timer.After(0, later) end)
	end
	if not Whisper.frame or Whisper.on == on then return end
	Whisper.on = on
	if on then
		Whisper.frame:RegisterEvent("CHAT_MSG_WHISPER")
		Whisper.frame:RegisterEvent("CHAT_MSG_BN_WHISPER")
	else
		Whisper.frame:UnregisterAllEvents()
	end
end

function T:OnLoad()
	ShyChatHistory = ShyChatHistory or {}
	-- (A report on the tabs was once kept with the settings: let go.)
	self.db.tabReport = nil
	-- (More lines could once be asked for than are kept now.)
	self.db.historyLines = math.min(tonumber(self.db.historyLines) or ns.HISTORY, ns.HISTORY)
	self.db.whisperLines = math.min(tonumber(self.db.whisperLines) or ns.HISTORY, ns.HISTORY)
	-- Whisper windows keep the game's New Whispers setting. A save from before they did (it holds a setting they
	-- had then) is asked first: off, once, and offered on the card of what Shy recommends (`recommend`).
	if self.db.whisperFight ~= nil then
		self.db.whisperFight = nil
		self.db.whispers = false
	end
	ns.Format.Init(self.db)
	ns.Window.Init(self.db)
	-- The whisper windows can't take the rest of chat down with them.
	if ns.Whispers then
		local ok, err = pcall(ns.Whispers.Init, self.db)
		if not ok then
			geterrorhandler()(err)
			ns.Whispers = nil
		end
	end
	if ns.Tells then ns.Tells.Init() end
	if ns.Bubbles then ns.Bubbles.Init(self.db) end
	if ns.Pad then ns.Pad.Init() end

	local events = CreateFrame("Frame")
	events:RegisterEvent("CHANNEL_UI_UPDATE")
	events:RegisterEvent("CHAT_MSG_CHANNEL_NOTICE")
	events:RegisterEvent("PLAYER_ENTERING_WORLD")
	Shy.Entered(events)
	events:RegisterEvent("PLAYER_LOGOUT")
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_LOGOUT" then
			ns.Window.SaveHistory()
		else
			ns.Format.RebuildChannels()
			-- (The settings list the channels you are in.)
			if ns.RefreshOptions then ns.RefreshOptions() end
		end
	end)
end

function T:OnLogin()
	ns.Window.SetupEach()   -- (painted once, by Apply)
	ns.Window.RestoreHistory()
	self:Apply()
	if ns.Whispers then ns.Whispers.Restore() end
end

-- Saved chat, the lines you sent and every whisper conversation, gone.
function ns.ForgetHistory()
	ns.Window.ForgetHistory()
	T:Print("saved chat and whispers cleared.")
end

T:Command("copy", "copy the chat window you're on", function()
	-- The window whose tab was last selected, or the main one.
	local id = CURRENT_CHAT_FRAME_ID
	ns.Window.CopyFrame(id and _G["ChatFrame" .. id] or ChatFrame1)
end)
T:Command("toggle", "rewrite chat lines, or leave them as the game writes them", function()
	T.db.enabled = not T.db.enabled
	ns.ApplyLines()
	if ns.RefreshOptions then ns.RefreshOptions() end
	T:Print("rewriting chat lines is " .. (T.db.enabled and "|cff40ff40on|r" or "|cffff4040off|r"))
end)
T:Command("clearhistory", "forget saved chat and whispers", function() ns.ForgetHistory() end)
-- (For finding faults: the whisper windows as they stand, to copy. Not listed.)
T:Command("whispers", nil, function()
	if ns.Whispers then Shy.UI.ShowCopyBox("Whisper windows", ns.Whispers.Report()) end
end)
-- (The same for every chat window and the rows they stand under.)
T:Command("windows", nil, function()
	if ns.Shells and ns.Shells.Report then Shy.UI.ShowCopyBox("Chat windows", ns.Shells.Report()) end
end)

SLASH_SHYCHAT_CLEAR1 = "/clear"
SlashCmdList.SHYCHAT_CLEAR = function(input)
	if strtrim(input or ""):lower() == "all" then
		ns.Window.Clear()
	else
		ns.Window.Clear(SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME)
	end
end

SLASH_SHYCHAT_RL1 = "/rl"
SlashCmdList.SHYCHAT_RL = function() ReloadUI() end

-- Going back to the game's UI (Shy.Leave): its timestamps and whisper windows as you had them.
if Shy.Leave then
	Shy.Leave.Part({ id = "chat", order = 32, title = Shy.Leave.OPTIONS,
		has = function() return T.db ~= nil and (T.db.savedBlizzardTimestamps ~= nil or T.db.savedWhisperMode ~= nil) end,
		back = function()
			local db = T.db
			left = true
			if db.savedBlizzardTimestamps then SetCVar("showTimestamps", db.savedBlizzardTimestamps) end
			if db.savedWhisperMode then SetCVar("whisperMode", db.savedWhisperMode) end
			db.savedBlizzardTimestamps, db.savedWhisperMode = nil, nil
		end })
end
