-- Registration, defaults, presets, the settings ShyChat takes over from the game, and its commands.

local ADDON, ns = ...
local MEDIA = "Interface\\AddOns\\ShyChat\\Media\\"
ns.MEDIA = MEDIA
-- Most lines kept across a reload, per chat window or conversation. Small on purpose because the saved file is read
-- whole at every login.
ns.HISTORY = 50

local T = Shy:NewAddon(ADDON, {
	suffix = "Chat",
	category = "social",
	icon = MEDIA .. "ShyChat",
	smallIcon = MEDIA .. "ShyChatSmall",
	savedVariables = "ShyChatDB",
	-- What a setup code carries. `mine` lists text you typed yourself, which is never sent.
	share = { settings = "arrowKeys autoBottom brackets bubbleNames bubbleSize bubbles channelStyle classColors compact compactLoot editSkin "
		.. "enabled fade fadeTime font hideRealm history historyLines hoverLinks maxLines mentionColor mentionName mentionSound move "
		.. "nameBrackets outline shadow sidebar spacing spam spamWindow timeColor timeCopy timestamps toolbar whisperInChat whisperLines "
		.. "whisperOpen whisperSound whispers windowSkin", mine = "channelNames typeNames keywords" },
	-- The game's chat as it ships, with no reload needed.
	rest = { enabled = false, windowSkin = false, editSkin = false, bubbles = false, whispers = false, spam = false,
		whisperSound = false,
		arrowKeys = false, hoverLinks = false, move = false, font = "game", sidebar = "show", toolbar = "hide" },
	-- Whisper windows ship off because they change a game setting. Setup recommends them instead.
	recommend = function() return { { round = 2, key = "whispers", value = true } } end,
	defaults = {
		enabled = true,          -- rewrite chat lines
		channelStyle = "short",  -- short | number | numshort | name | blizzard
		brackets = "square",     -- square | round | none
		channelNames = {},       -- channel name -> your short name
		typeNames = {},          -- chat type key -> your short name
		classColors = true,
		hideRealm = true,
		nameBrackets = false,
		compact = true,          -- "Thrall says:" -> "Thrall:"
		compactLoot = true,      -- "You receive loot: [x]" -> "+ [x]"
		hoverLinks = true,
		timestamps = "24",       -- none | 24 | 24s | 12 | 12s
		timeColor = { 0.55, 0.55, 0.58 },
		timeCopy = true,         -- click a timestamp to copy the line
		mentionName = true,
		keywords = "",
		mentionColor = { 1, 0.81, 0.38 },
		mentionSound = true,
		font = "default",
		outline = "",
		shadow = true,
		spacing = 1,
		fade = true,
		fadeTime = 60,
		toolbar = "hover",       -- ShyChat's buttons: show | hover | hide
		sidebar = "hide",        -- Blizzard's button column: show | hover | hide
		autoBottom = 0,          -- seconds before snapping back to the newest line; 0 = off
		arrowKeys = true,
		editSkin = true,         -- restyle the edit box
		windowSkin = true,       -- restyle the windows and tabs (opacity is Theme.Strength)
		move = true,             -- drag the restyled chat by its title strip, resize it by its corner
		bubbles = true,          -- chat bubbles in the hover's housing, class and kind shown
		bubbleNames = true,      -- the speaker's name at the bubble's top
		bubbleSize = 13,         -- text size (the game's is 13)
		whispers = false,        -- a window per person you whisper. Off by default because it changes whisperMode
		whisperInChat = true,    -- whispers show in the chat as well as in their window
		whisperOpen = "shell",   -- shell: a separate window, away from the chat | chat: a tab in the chat's row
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

-- `font` is one file. `family` is a font family per size and outline, covering every alphabet.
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
		text = "Classic+", desc = "Channel numbers, names in brackets and the game's wording and buttons.",
		values = { channelStyle = "number", brackets = "square", nameBrackets = true, compact = false,
			compactLoot = false, timestamps = "24s", toolbar = "hover", sidebar = "show", fade = false, spacing = 0 },
	},
}

-- Goes through Shy.Settings, so each row's apply runs and other addons are told.
function T:ApplyPreset(preset)
	Shy.Settings.Batch(function()
		for k, v in pairs(preset.values) do Shy.Settings.Change("Chat", k, v) end
	end)
end

local left = false   -- set by Shy.Leave. The game's settings are left alone for the rest of the session

-- The game's timestamps would double ours. They're off while ours show and restored after.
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

-- Whisper windows are the game's, so its whisperMode CVar is set while ours are on. Your own value comes back after.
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

-- chatClassColorOverride "0" colors every sender by class and "1" colors none. Off always means none.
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

-- Sliders fire many changes a second. So re-render once they settle.
local function QueueRerender()
	if rerenderQueued then return end
	rerenderQueued = true
	C_Timer.After(0.15, Rerender)
end

-- Gives another addon's message frame (the away board's chat) the chat's font and spacing, and keeps it so.
function T:Dress(frame)
	if self.db then ns.Window.Dress(frame) end
end

-- Another addon's "share in chat" link. It goes in at once while you type in chat. Otherwise it waits until you next
-- open chat yourself, because code never opens it (Pad.lua). One at a time.
-- Hold returns true when it took the link. Held returns the waiting link or nil. Drop lets it go.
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

-- Parts of Apply, for settings that touch only line wording or name colors.
function ns.ApplyLines()
	SyncTimestamps(T.db)
	ns.Format.RebuildChannels()
	ns.Format.RebuildMentions()
	QueueRerender()
end

function ns.ApplyNames()
	SyncClassColors(T.db)
end

-- Kit paint and written lines keep the colors they were made with. So a theme change repaints them in turns.
Shy:On("SHY_THEME", function()
	if not T.db then return end
	if ns.Look then
		if ns.Look.OnTheme then ns.Look.OnTheme() elseif ns.Look.Apply then ns.Look.Apply() end
	end
	if ns.Bubbles then
		if ns.Bubbles.OnTheme then ns.Bubbles.OnTheme() elseif ns.Bubbles.Apply then ns.Bubbles.Apply() end
	end
	QueueRerender()
	if ns.RefreshOptions then ns.RefreshOptions() end
end)

local lastSoundLine, lastSoundTime = nil, 0

-- A line can land in several windows. It plays one sound.
function ns.OnMention(lineID)
	if not T.db.mentionSound or lineID == lastSoundLine then return end
	lastSoundLine = lineID
	if GetTime() - lastSoundTime < 3 then return end
	lastSoundTime = GetTime()
	PlaySound(SOUNDKIT.TELL_MESSAGE)
end

-- The game plays its whisper sound, then not again until five quiet minutes pass. With the setting on, every whisper
-- sounds. Ours plays a frame later, and only if no whisper sound played in the last GAP seconds. That counts the
-- game's, a mention's and ours. Only the event is read, never the text.
local Whisper = { GAP = 3, at = -math.huge }   -- at: GetTime() of the last whisper sound, whoever played it

local function Sounded(kit)
	if not issecretvalue(kit) and kit == SOUNDKIT.TELL_MESSAGE then Whisper.at = GetTime() end
end

local function Sound()
	if not T.db.whisperSound or GetTime() - Whisper.at < Whisper.GAP then return end
	PlaySound(SOUNDKIT.TELL_MESSAGE, nil, true)   -- true: no duplicate over one still playing
end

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
	-- Old saves kept a tab report here.
	self.db.tabReport = nil
	-- Old saves could ask for more lines than are kept now.
	self.db.historyLines = math.min(tonumber(self.db.historyLines) or ns.HISTORY, ns.HISTORY)
	self.db.whisperLines = math.min(tonumber(self.db.whisperLines) or ns.HISTORY, ns.HISTORY)
	-- Whisper windows now change the game's whisperMode. A save from before that (it has whisperFight) turns them off
	-- once. Setup then offers them again (`recommend`).
	if self.db.whisperFight ~= nil then
		self.db.whisperFight = nil
		self.db.whispers = false
	end
	ns.Format.Init(self.db)
	ns.Window.Init(self.db)
	-- pcall, so an error in the whisper windows can't break the rest of chat.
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
	if ns.Talk then ns.Talk.Init() end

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
			-- The settings page lists the channels you're in.
			if ns.RefreshOptions then ns.RefreshOptions() end
		end
	end)
end

function T:OnLogin()
	ns.Window.SetupEach()   -- painted once, by Apply
	ns.Window.RestoreHistory()
	self:Apply()
	if ns.Whispers then ns.Whispers.Restore() end
end

function ns.ForgetHistory()
	ns.Window.ForgetHistory()
	T:Print("saved chat and whispers cleared.")
end

T:Command("copy", "copy the chat window you're on", function()
	-- CURRENT_CHAT_FRAME_ID is the window whose tab was last selected.
	local id = CURRENT_CHAT_FRAME_ID
	ns.Window.CopyFrame(id and _G["ChatFrame" .. id] or ChatFrame1)
end)
T:Command("toggle", "rewrite chat lines, or leave them as the game writes them", function()
	Shy.Settings.Change("Chat", "enabled", not T.db.enabled)
	T:Print("rewriting chat lines is " .. (T.db.enabled and "|cff40ff40on|r" or "|cffff4040off|r"))
end)
T:Command("clearhistory", "forget saved chat and whispers", function() ns.ForgetHistory() end)
-- Debug report of the whisper windows, to copy. Not listed in help.
T:Command("whispers", nil, function()
	if ns.Whispers then Shy.UI.ShowCopyBox("Whisper windows", ns.Whispers.Report()) end
end)
-- The same for every chat window and the row it sits in.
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
