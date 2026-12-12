-- Shy.Voice: the people you talk to speak in recorded voices, when the voice addon (OTHER) and its voice
-- packs are installed. That addon finds and plays each line itself, from the game's own quest and gossip
-- events, and silences the NPC's greeting ahead of a line so the two never talk over each other.
--
-- Joined or on its own (V.Joined, ShyCoreDB.voice.joined). Off by default: the voice addon's captions stay
-- where you drag them, with their own pause and skip, and nothing of its queue is held back. Even then, Shy's
-- quest window tuck its floating Blizzard-frame buttons out of sight (Tuck) and offers direct playback controls
-- (Play, Stop, Replay, Skip, Stop All, Report, Contribute, Compendium, progress and settings) through its public
-- API. Joined (a tick in setup's Windows and bars, its Everything start, or the voice menu on the quest window),
-- the rest of this file holds too: live word-by-word highlighting, typewriter sync, captions on Shy's layout
-- stand, repeat quest pages held ready to play on demand, and lines hushed when you leave a talk.
-- An account that had it built in before that was a choice is told once, in chat, where to build it in (Told).
--
-- In the immersive dialog and the quest window (Talk.lua) the voice is ours to show while joined: the words
-- light the word being said (in an ink tuned to the surface they stand on: V.LitInk) and type out as the voice
-- reaches them (as the voice addon's settings ask), pages turn with the voice, and the controls stop, replay and
-- skip it. The voice addon's captions show the line as they do, standing on a piece of Shy's layout ("Voice
-- captions"): placed by layout mode like any other, at home at the top of the screen's empty middle (under what
-- runs along the top, clear of the character), hanging from it; placed low on the screen, they grow up from it
-- instead. Its players (skip, pause, the line's progress) stay its own: where you put them with its unlock,
-- always there to press. Layout mode offers the piece whenever the voice addon is joined. A quest or gossip line
-- is already on screen in the quest window whatever kind of quest text is picked, so its captions show only with
-- instant turn-in, where no window does; every other line (places, books, bosses) keeps them. Let go again, its
-- captions go back where it had them.
--
-- A quest's page is read to you once while joined. Opened again, its line (one this character has heard:
-- ShyCoreDB.voice) is taken out of the voice addon's queue as it is queued and waits as a stopped line, for the
-- voice's key to play; with greetings read every time (V.Greetings) it is read every time too. Only the voice
-- addon's own read of a page is held back (one queued within AUTO seconds of the game opening or closing a quest
-- page): a line asked for with one of its Play buttons always plays.
--
-- A page the talk has left (answered, or the talk ended under it) is over: its line stops, and where the
-- voice addon comes to it only after (it reads a page a moment after it opens, and one answered sooner once
-- the quest is taken or handed in) it never begins.
--
--   Shy.Voice.Here()             the voice addon is installed and speaks the API this was written for
--   Shy.Voice.Name()             its name, as it calls itself
--   Shy.Voice.Joined() / SetJoined(on)   it plays in Shy's quest window and layout (true), or on its own
--   Shy.Voice.Has()              it is here and joined
--   Shy.Voice.On() / SetOn(on)   its quest and gossip voices are on (while joined); nil without it
--   Shy.Voice.PartsOn() / SetPartsOn(on)   its quest and gossip voices, joined or not
--   Shy.Voice.Greetings() / SetGreetings(on)   NPCs' opening greetings, and quest pages opened again, read at
--                                every talk (true), or once (false); nil where its setting can't be reached
--   Shy.Voice.GreetingsAny() / SetGreetingsAny(on)   same, joined or not
--   Shy.Voice.Autoplay() / SetAutoplay(on)           automatic reading of dialog pages, joined or not
--   Shy.Voice.Follow(fn)         fn() twenty times a second while a quest or gossip line plays, and on changes
--   Shy.Voice.State(since)       (joined) "speaking" or "paused" for the line begun at or after `since`; nil else
--   Shy.Voice.PlayerState(kind, since)   "speaking", "paused" or "ready" (a line finished or available in a pack
--                                to play or replay on this page), joined or not; nil when none exists
--   Shy.Voice.HasLine(kind)      a voice pack has a recording for the open page `kind` (true/false/nil)
--   Shy.Voice.Play(kind, since)  plays or resumes this page's line now
--   Shy.Voice.Stop(since)        stops the speaking line (keeping it ready to replay)
--   Shy.Voice.Replay(kind, since) restarts this page's line from the beginning, speaking, stopped or finished
--   Shy.Voice.Toggle(since, kind) stops a speaking line, or plays a stopped / ready one
--   Shy.Voice.Skip(since)        ends the line begun at or after `since`; what waits after it plays
--   Shy.Voice.Waiting()          lines waiting in the queue after the one playing (0 if none)
--   Shy.Voice.Queue()            list of waiting lines { { title, speaker, length }, ... }
--   Shy.Voice.Progress(since)    share (0..1), elapsed, length, paused for the line active since `since`
--   Shy.Voice.StopAll()          ends the line playing and clears the queue
--   Shy.Voice.CanReport(since, kind) / Report(since, kind) / ShowLogMenu(anchor)
--   Shy.Voice.CanCompendium(questID) / OpenCompendium(questID)
--   Shy.Voice.OpenSettings()     opens the voice addon's own settings
--   Shy.Voice.Hush(since, words) ends the line begun at or after `since` for good: its talk is over
--   Shy.Voice.Opened(words)      a page of these words is up (again): its line may be said
--   Shy.Voice.Read(pages, since, shown, color)   where the line begun since `since` is in `pages` and how page
--                                `shown` reads with the heard word lit in `color`
--   Shy.Voice.Missing(kind)      no voice pack has the line of the page the game is on: true, false, or nil
--   Shy.Voice.CanContribute() / Contribute()   the page's text can be sent to be voiced / open the box to send it
--   Shy.Voice.Stood(on)          the talk stands in for the game's quest and gossip windows
--   Shy.Voice.Ink() / LitInk(face)   the lit word's ink, as an escape, on the dark stage or on `face`
--   Shy.Voice.stand              the layout piece the voice addon's windows stand on

local Shy = Shy
local HUD = Shy.HUD
local core = Shy.core

local V = {}
Shy.Voice = V
core.keep.voice = true   -- ShyCoreDB.voice: the quest lines each character has heard, the account's

local OTHER = "Spoken"   -- its global
-- Never put forward to turn off: Shy plays its voices.
if Shy.Others then Shy.Others.Beside(OTHER, "Shy") end
local API = 1            -- the version of its API this was written for
local PARTS = { "quests", "gossip" }
local LOOK = 0.05        -- seconds between looks at a line playing: as often as its own captions look
-- Its windows we place, by their globals (OTHER .. name): the captions alone. Its players carry the buttons you
-- press and a mover of their own, so they are left where it puts them.
local WINDOWS = { "SubtitleFrame" }
local STAND = { w = 560, h = 96 }
-- Seconds the lit word stays behind the voice's own reckoning: its words are timed by an estimate (each a
-- share of the line by its letters; the voice packs carry no word times), which runs up to a word ahead on
-- some lines. A word lit before the one before it is fully heard reads as running ahead, so it stays about a
-- spoken word behind (a quarter second was still ahead at times).
local BEHIND = 0.45
-- Seconds after the game opens or closes a quest page in which a quest line queued is the voice addon's own
-- read of it; and seconds a page the talk has left keeps its line from beginning (as long as the voice addon
-- keeps a page it never read, to read once the quest is taken or handed in).
local AUTO, LATE = 1.5, 10
-- Seconds after login that the one-time word to an account that had it built in comes (Told): past the login's lines.
local TOLD_AT = 10
-- The game's events that open or close a quest page, or have the voice addon read one it came too late for.
local PAGES = { "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_FINISHED", "QUEST_ACCEPTED", "QUEST_TURNED_IN" }

local followers = {}
local function Tell()
	for _, fn in ipairs(followers) do fn() end
end
local playing        -- { clip, began } while a quest or gossip line plays (joined)
local last           -- the last quest or gossip line begun (joined): { clip, began, ended }
local observed       -- { clip, began, ended, progress } tracked whenever installed, joined or not
local ticker
local hooked = false
local found = {}     -- clip, pages, paragraphs, map, span: the last line matched against the last pages
local pageAt         -- when the game last opened or closed a quest page
local kept           -- { clip, at }: a quest line held back (heard before), for the voice's key to play
local asking         -- that line while it is played, asked for
local past = {}      -- a page's words -> when the talk left it
local dropGroup      -- { group, source, at }: a multi-part quest line hushed or skipped
local dropContinues  -- { source, at }: a continued clip hushed or skipped

local QUESTS_TABLE = "VoiceOver"
local EVENTS = { greeting = "QUEST_GREETING", detail = "QUEST_DETAIL", progress = "QUEST_PROGRESS", reward = "QUEST_COMPLETE",
	gossip = "GOSSIP_SHOW" }

local function Installed()
	local other = _G[OTHER]
	if type(other) == "table" and type(other.IsCompatible) == "function" and other:IsCompatible(API) then return other end
end

local function DirectModules()
	local vo = rawget(_G, QUESTS_TABLE)
	local dm = type(vo) == "table" and rawget(vo, "DataModules")
	if type(dm) == "table" and type(dm.PrepareSound) == "function" then
		if type(dm.HasRegisteredModules) == "function" then
			local ok, has = pcall(dm.HasRegisteredModules, dm)
			if not (ok and has) then return nil end
		end
		return vo, dm
	end
end

local function Joined()
	local db = rawget(_G, "ShyCoreDB")
	return db ~= nil and type(db.voice) == "table" and db.voice.joined == true
end

local function UsingDirect()
	return Joined() and DirectModules() ~= nil
end

-- The voice addon, while it is joined: features that take over captions or intercept its queue ask here.
local function Other()
	if Joined() then return Installed() end
end

function V.Here()
	return Installed() ~= nil or DirectModules() ~= nil
end

function V.Has()
	return Joined() and V.Here()
end

function V.Joined()
	return Joined()
end

-- Its name as it gives it, without the game's color codes.
function V.Name()
	local _, title = C_AddOns.GetAddOnInfo(OTHER)
	if issecretvalue(title) or type(title) ~= "string" or title == "" then return OTHER end
	return (title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local DirectStop, DirectSyncOpen, SilenceSpoken

local function DirectEnabled()
	local db = rawget(_G, "ShyCoreDB")
	local voice = db and db.voice
	if type(voice) == "table" and voice.directOn ~= nil then return voice.directOn == true end
	return true
end

local function SetDirectEnabled(on)
	on = on == true
	local db = rawget(_G, "ShyCoreDB")
	if db then
		db.voice = db.voice or {}
		db.voice.directOn = on
	end
	if not on and DirectStop then DirectStop(false) end
	if on and DirectSyncOpen then DirectSyncOpen(false) end
	Tell()
end

function V.On()
	if UsingDirect() then return DirectEnabled() end
	local other = Other()
	if not other then return nil end
	for _, part in ipairs(PARTS) do
		if not other:IsPartOn(part) then return false end
	end
	return true
end

function V.SetOn(on)
	on = on == true
	if UsingDirect() then
		SetDirectEnabled(on)
		return
	end
	local other = Other()
	if not other then return end
	for _, part in ipairs(PARTS) do
		if other:IsPartOn(part) ~= on then other:SetPartOn(part, on) end
	end
	Tell()
end

function V.PartsOn()
	if UsingDirect() then return DirectEnabled() end
	local other = Installed()
	if not other then return DirectModules() and DirectEnabled() or nil end
	for _, part in ipairs(PARTS) do
		if not other:IsPartOn(part) then return false end
	end
	return true
end

function V.SetPartsOn(on)
	on = on == true
	if UsingDirect() then
		SetDirectEnabled(on)
		return
	end
	local other = Installed()
	if not other then
		if DirectModules() then SetDirectEnabled(on) end
		return
	end
	for _, part in ipairs(PARTS) do
		if other:IsPartOn(part) ~= on then other:SetPartOn(part, on) end
	end
	Tell()
end

function V.Follow(fn)
	followers[#followers + 1] = fn
end

-- How often an NPC's opening greeting is read: its quests part reads a quest giver's once by default, so a
-- greeting heard before is silent at every talk after. Reached through its quests part's Ace addon profile.
local GREETINGS = { addon = OTHER .. "Quests", always = 1, default = 2 }

local function QuestsAny()
	if not Installed() then return nil end
	local stub = rawget(_G, "LibStub")
	local ace = stub and stub("AceAddon-3.0", true)
	local quests = ace and ace:GetAddon(GREETINGS.addon, true)
	if type(quests) == "table" then return quests end
end

local function Quests()
	if not Other() then return nil end
	return QuestsAny()
end

local function Greeting(any)
	local quests = any and QuestsAny() or Quests()
	local db = quests and quests.db
	local profile = type(db) == "table" and db.profile
	local audio = type(profile) == "table" and profile.Audio
	if type(audio) == "table" and type(audio.GossipFrequency) == "number" then return audio end
end

-- Greetings read every time (true), or as that addon reads them by default (false); nil where it can't be told.
function V.Greetings()
	local audio = Greeting(false)
	if not audio then return nil end
	return audio.GossipFrequency == GREETINGS.always
end

function V.SetGreetings(on)
	local audio = Greeting(false)
	if audio then
		audio.GossipFrequency = on and GREETINGS.always or GREETINGS.default
		Tell()
	end
end

function V.GreetingsAny()
	local audio = Greeting(true)
	if not audio then return nil end
	return audio.GossipFrequency == GREETINGS.always
end

function V.SetGreetingsAny(on)
	local audio = Greeting(true)
	if audio then
		audio.GossipFrequency = on and GREETINGS.always or GREETINGS.default
		Tell()
	end
end

function V.Autoplay()
	local quests = QuestsAny()
	if quests and type(quests.IsAutoplayOn) == "function" then
		local ok, val = pcall(quests.IsAutoplayOn, quests)
		if ok then return val == true end
	end
	local audio = Greeting(true)
	if audio and audio.Autoplay ~= nil then return audio.Autoplay ~= false end
	return nil
end

function V.SetAutoplay(on)
	on = on == true
	local quests = QuestsAny()
	if quests and type(quests.SetAutoplay) == "function" then
		pcall(quests.SetAutoplay, quests, on)
		Tell()
		return
	end
	local audio = Greeting(true)
	if audio then
		audio.Autoplay = on
		Tell()
	end
end

local function SpokenPlayerEnv()
	local env = Installed() and rawget(_G, OTHER .. "Env")
	return type(env) == "table" and env or nil
end

function V.KeepInBackground()
	if UsingDirect() then
		local db = rawget(_G, "ShyCoreDB")
		local voice = db and db.voice
		return not (type(voice) == "table" and voice.bgSound == false)
	end
	local env = SpokenPlayerEnv()
	local bg = env and rawget(env, "BackgroundSound")
	local addon = env and rawget(env, "Addon")
	local audio = type(addon) == "table" and type(addon.db) == "table" and type(addon.db.profile) == "table" and addon.db.profile.Audio
	if not (type(bg) == "table" and type(bg.IsAvailable) == "function" and type(audio) == "table") then return nil end
	local ok, avail = pcall(bg.IsAvailable, bg)
	if not (ok and avail) then return nil end
	return audio.KeepTalkingInBackground == true
end

function V.SetKeepInBackground(on)
	on = on == true
	local db = rawget(_G, "ShyCoreDB")
	if db then
		db.voice = db.voice or {}
		db.voice.bgSound = on
	end
	local env = SpokenPlayerEnv()
	local bg = env and rawget(env, "BackgroundSound")
	local addon = env and rawget(env, "Addon")
	local audio = type(addon) == "table" and type(addon.db) == "table" and type(addon.db.profile) == "table" and addon.db.profile.Audio
	if type(audio) == "table" then
		audio.KeepTalkingInBackground = on
		if type(bg) == "table" and type(bg.Sync) == "function" then pcall(bg.Sync, bg) end
	end
	Tell()
end

-- Direct line lookup and direct PlaySoundFile playback from Spoken's loaded data packs (VoiceOver.DataModules),
-- bypassing Spoken's queue and timers completely while Built-in mode is active.
local direct = { line = nil, handle = nil, startedAt = 0, elapsed = 0, speaking = false, paused = false, ready = false }
local directPage = { kind = nil, words = nil }
local directFound = {}
local directTicker = nil
local bgOriginal, dialogOriginal = nil, nil

local function GetCvarSafe(name)
	if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
end

local function SetCvarSafe(name, val)
	if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, name, tostring(val)) end
end

local function RestoreDirectCVars()
	local db = rawget(_G, "ShyCoreDB")
	local voice = db and db.voice
	if bgOriginal ~= nil then
		if GetCvarSafe("Sound_EnableSoundWhenGameIsInBG") == "1" then
			SetCvarSafe("Sound_EnableSoundWhenGameIsInBG", bgOriginal)
		end
		bgOriginal = nil
		if type(voice) == "table" then voice.restoreBg = nil end
	end
	if dialogOriginal ~= nil then
		if GetCvarSafe("Sound_EnableDialog") == "0" then
			SetCvarSafe("Sound_EnableDialog", dialogOriginal)
		end
		dialogOriginal = nil
		if type(voice) == "table" then voice.restoreDialog = nil end
	end
end

local function EngageDirectCVars()
	local db = rawget(_G, "ShyCoreDB")
	if db then db.voice = db.voice or {} end
	local voice = db and db.voice
	if V.KeepInBackground() ~= false and bgOriginal == nil then
		local cur = GetCvarSafe("Sound_EnableSoundWhenGameIsInBG")
		if cur == "0" then
			bgOriginal = "0"
			if voice then voice.restoreBg = "0" end
			SetCvarSafe("Sound_EnableSoundWhenGameIsInBG", "1")
		end
	end
	if dialogOriginal == nil then
		local cur = GetCvarSafe("Sound_EnableDialog")
		if cur == "1" then
			dialogOriginal = "1"
			if voice then voice.restoreDialog = "1" end
			SetCvarSafe("Sound_EnableDialog", "0")
		end
	end
end

local function SpeakerUnit(kind)
	local order = kind == "gossip" and { "npc", "questnpc" } or { "questnpc", "npc" }
	for _, u in ipairs(order) do
		local ex = UnitExists and UnitExists(u)
		if not issecretvalue(ex) and ex then return u end
	end
end

local function PageTextFor(kind)
	if kind == "gossip" and C_GossipInfo and C_GossipInfo.GetText then return C_GossipInfo.GetText() end
	if kind == "greeting" and GetGreetingText then return GetGreetingText() end
	if kind == "detail" and GetQuestText then return GetQuestText() end
	if kind == "progress" and GetProgressText then return GetProgressText() end
	if kind == "reward" and GetRewardText then return GetRewardText() end
end

local function ResolveDirect(kind, words)
	local vo, dm = DirectModules()
	if not (vo and dm and kind) then return nil end
	local enums = rawget(vo, "Enums")
	local se = type(enums) == "table" and enums.SoundEvent
	if type(se) ~= "table" then return nil end
	local unit = SpeakerUnit(kind)
	local guid = unit and UnitGUID and UnitGUID(unit) or nil
	if issecretvalue(guid) then guid = nil end
	local npcName = unit and UnitName and UnitName(unit) or nil
	if issecretvalue(npcName) then npcName = nil end
	local text = words or PageTextFor(kind)
	if issecretvalue(text) or type(text) ~= "string" then text = "" end
	local utils = rawget(vo, "Utils")
	local isObj = false
	if type(utils) == "table" and type(utils.IsNPCObjectOrItem) == "function" then
		local ok, val = pcall(utils.IsNPCObjectOrItem, utils)
		if ok and val then isObj = true end
	end
	local probe
	if kind == "detail" or kind == "progress" or kind == "reward" then
		local ev = (kind == "detail" and se.QuestAccept) or (kind == "progress" and se.QuestProgress) or se.QuestComplete
		local src = (kind == "detail" and "accept") or (kind == "progress" and "progress") or "complete"
		local qid = GetQuestID and GetQuestID() or nil
		if issecretvalue(qid) then qid = nil end
		local title = GetTitleText and GetTitleText() or ""
		if issecretvalue(title) or type(title) ~= "string" then title = "" end
		if (not qid or qid == 0) and type(dm.GetQuestID) == "function" then
			local ok, resolved = pcall(dm.GetQuestID, dm, src, title, npcName or "", text)
			if ok and type(resolved) == "number" and resolved > 0 then qid = resolved end
		end
		if not qid or qid <= 0 then return nil end
		probe = {
			event = ev, questID = qid, title = title, name = npcName,
			text = text, unitGUID = guid, unitIsObjectOrItem = isObj, kind = kind,
		}
	elseif kind == "greeting" or kind == "gossip" then
		if not guid and not npcName then return nil end
		local ev = kind == "greeting" and se.QuestGreeting or se.Gossip
		probe = {
			event = ev, name = npcName, text = text,
			unitGUID = guid, unitIsObjectOrItem = isObj, kind = kind,
		}
	else
		return nil
	end
	local ok, foundLine = pcall(dm.PrepareSound, dm, probe)
	if not (ok and foundLine and type(probe.filePath) == "string" and probe.filePath ~= "") then return nil end
	probe.length = tonumber(probe.length) or 0
	return probe
end

local function CancelDirectTicker()
	if directTicker then
		directTicker:Cancel()
		directTicker = nil
	end
end

local function DirectStep()
	if not direct.speaking or not direct.line then
		CancelDirectTicker()
		return
	end
	direct.elapsed = math.max(0, GetTime() - direct.startedAt)
	local len = direct.line.length
	local stillPlaying = false
	if direct.handle and C_Sound and C_Sound.IsPlaying then
		local ok, on = pcall(C_Sound.IsPlaying, direct.handle)
		if ok then
			stillPlaying = on == true
			-- If audio was cut externally (e.g. background sound disabled and user alt-tabbed), reset cleanly to ready (WoW cannot seek mid-file).
			if not stillPlaying and len > 0 and direct.elapsed < len - 0.45 and direct.elapsed > 0.15 then
				direct.speaking, direct.paused, direct.ready, direct.elapsed, direct.handle = false, false, true, 0, nil
				CancelDirectTicker()
				RestoreDirectCVars()
				Tell()
				return
			end
		end
	end
	if len > 0 and direct.elapsed >= len and not stillPlaying then
		direct.speaking, direct.paused, direct.ready, direct.handle = false, false, true, nil
		direct.elapsed = len
		CancelDirectTicker()
		RestoreDirectCVars()
		Tell()
		return
	end
	Tell()
end

DirectStop = function(clear)
	CancelDirectTicker()
	if direct.handle and StopSound then
		pcall(StopSound, direct.handle, 200)
	end
	direct.handle = nil
	RestoreDirectCVars()
	if clear then
		direct.line, direct.speaking, direct.paused, direct.ready, direct.elapsed = nil, false, false, false, 0
	else
		direct.speaking = false
		if direct.line then
			direct.paused = true
		end
	end
	Tell()
end

local function ParseTimings(raw)
	if type(raw) == "table" then return raw end
	if type(raw) ~= "string" or raw == "" then return nil end
	local out = {}
	for num in raw:gmatch("%S+") do
		local v = tonumber(num)
		if v then out[#out + 1] = v end
	end
	return #out > 0 and out or nil
end

local function DirectPlay(line, markHeard)
	if not (line and type(line.filePath) == "string") then return false end
	if direct.handle and StopSound then pcall(StopSound, direct.handle) end
	EngageDirectCVars()
	local willPlay, handle = true, nil
	if PlaySoundFile then
		local ok, w, h = pcall(PlaySoundFile, line.filePath, "Master")
		if ok then willPlay, handle = w, h else willPlay = false end
	end
	if not willPlay then
		RestoreDirectCVars()
		direct.line, direct.speaking, direct.paused, direct.ready, direct.handle = line, false, true, true, nil
		Tell()
		return false
	end
	direct.line = line
	direct.handle = handle
	direct.startedAt = GetTime()
	direct.elapsed = 0
	direct.speaking = true
	direct.paused = false
	direct.ready = true
	if markHeard and (line.kind == "detail" or line.kind == "progress" or line.kind == "reward") and type(line.fileName) == "string" then
		local db = rawget(_G, "ShyCoreDB")
		if db then
			db.voice = db.voice or {}
			db.voice.heard = db.voice.heard or {}
			local me = Shy.Profiles.Character()
			db.voice.heard[me] = db.voice.heard[me] or {}
			db.voice.heard[me][line.fileName] = true
		end
	end
	if not directTicker then directTicker = C_Timer.NewTicker(LOOK, DirectStep) end
	Tell()
	return true
end

SilenceSpoken = function(silence)
	local other = Installed()
	local db = rawget(_G, "ShyCoreDB")
	if db then db.voice = db.voice or {} end
	local voice = db and db.voice
	if silence then
		if other then
			if voice and type(voice.spokenParts) ~= "table" then
				local qOn = other:IsPartOn(PARTS[1]) ~= false
				local gOn = other:IsPartOn(PARTS[2]) ~= false
				voice.spokenParts = { quests = qOn, gossip = gOn }
				if voice.directOn == nil then voice.directOn = qOn and gOn end
			end
			local cur = type(other.GetNowPlaying) == "function" and other:GetNowPlaying() or nil
			if cur and type(cur.source) == "table" and (cur.source.key == PARTS[1] or cur.source.key == PARTS[2]) then
				if type(other.Skip) == "function" then pcall(other.Skip, other) end
			end
			for _, part in ipairs(PARTS) do
				if other:IsPartOn(part) then pcall(other.SetPartOn, other, part, false) end
			end
		end
	else
		if other then
			local saved = voice and voice.spokenParts
			local qRestore = type(saved) == "table" and (saved.quests ~= false) or true
			local gRestore = type(saved) == "table" and (saved.gossip ~= false) or true
			if voice then voice.spokenParts = nil end
			if other:IsPartOn(PARTS[1]) ~= qRestore then pcall(other.SetPartOn, other, PARTS[1], qRestore) end
			if other:IsPartOn(PARTS[2]) ~= gRestore then pcall(other.SetPartOn, other, PARTS[2], gRestore) end
		end
	end
end

DirectSyncOpen = function(autoRead)
	if not UsingDirect() then return end
	SilenceSpoken(true)
	local kind = directPage.kind
	if not kind then
		DirectStop(true)
		return
	end
	if not DirectEnabled() then
		DirectStop(true)
		return
	end
	local line = ResolveDirect(kind, directPage.words)
	if not line then
		DirectStop(true)
		return
	end
	if autoRead and V.Autoplay() ~= false then
		local isQuest = kind == "detail" or kind == "progress" or kind == "reward"
		local alreadyHeard = false
		if isQuest and V.GreetingsAny() ~= true and type(line.fileName) == "string" then
			local db = rawget(_G, "ShyCoreDB")
			local me = Shy.Profiles.Character()
			alreadyHeard = db and db.voice and db.voice.heard and db.voice.heard[me] and db.voice.heard[me][line.fileName] == true
		end
		if not alreadyHeard then
			DirectPlay(line, true)
			return
		end
	end
	if direct.speaking and direct.line and direct.line.filePath == line.filePath then return end
	DirectStop(true)
	direct.line, direct.ready = line, true
	Tell()
end

do
	local logoutFrame = CreateFrame("Frame")
	logoutFrame:RegisterEvent("PLAYER_LOGOUT")
	logoutFrame:SetScript("OnEvent", function()
		if direct.handle and StopSound then pcall(StopSound, direct.handle) end
		RestoreDirectCVars()
	end)
end

-- A page with no recording: no voice pack has its line (a quest new to this client, say), so the NPC's own
-- greeting is heard in its place.
function V.HasLine(kind)
	if not V.PartsOn() then return nil end
	if DirectModules() then
		return ResolveDirect(kind, kind == directPage.kind and directPage.words or nil) ~= nil
	end
	local quests, event = QuestsAny(), EVENTS[kind]
	if not (quests and event and type(quests.GetVisibleLine) == "function") then return nil end
	local ok, line = pcall(quests.GetVisibleLine, quests, event)
	if not ok then return nil end
	return line ~= nil, line
end

-- True where the voices are on (and joined) and no pack has the line of the page the game is on; false where one
-- has; nil where it can't be told.
function V.Missing(kind)
	if not V.On() then return nil end
	if UsingDirect() then
		if not kind then return nil end
		return ResolveDirect(kind, kind == directPage.kind and directPage.words or nil) == nil
	end
	local quests, event = Quests(), EVENTS[kind]
	if not (quests and event and type(quests.GetVisibleLine) == "function") then return nil end
	local ok, line = pcall(quests.GetVisibleLine, quests, event)
	if not ok then return nil end
	return line == nil
end

function V.MissingAny(kind)
	if not V.PartsOn() then return nil end
	local has = V.HasLine(kind)
	if has == nil then return nil end
	return not has
end

local function Contribution()
	local own = rawget(_G, QUESTS_TABLE)
	local contribute = type(own) == "table" and rawget(own, "Contribute")
	if type(contribute) == "table" and type(contribute.HasGap) == "function" and type(contribute.Show) == "function" then
		return contribute
	end
end

-- Its own buttons for the game's quest and gossip windows (Contribute for a page no pack has, Listen with its
-- autoplay off): frames of UIParent's that it stands at the corner of the game's window, wherever that is.
local BUTTONS = { "ContributeButton", "DialogPlayButton" }
local closet = CreateFrame("Frame", nil, UIParent)
closet:Hide()
local stood = false  -- the talk stands in for the game's windows
local tucked = {}    -- its button -> the strata it had

local function Tuck()
	local own = rawget(_G, QUESTS_TABLE)
	if type(own) ~= "table" then return end
	for _, name in ipairs(BUTTONS) do
		local holder = rawget(own, name)
		local button = type(holder) == "table" and rawget(holder, "button")
		if type(button) == "table" and type(button.SetParent) == "function" then
			if stood and not tucked[button] then
				tucked[button] = button:GetFrameStrata()
				button:SetParent(closet)
			elseif not stood and tucked[button] then
				button:SetParent(UIParent)
				button:SetFrameStrata(tucked[button])
				tucked[button] = nil
			end
		end
	end
end

function V.Stood(on)
	stood = on == true
	Tuck()
end

-- Whether the page's text can be sent to be voiced (and the player hasn't hidden that addon's Contribute).
function V.CanContribute(any)
	Tuck()
	local other = any and Installed() or Other()
	if not other then return false end
	if type(other.AreContributeButtonsHidden) == "function" then
		local ok, hidden = pcall(other.AreContributeButtonsHidden, other)
		if ok and hidden then return false end
	end
	local contribute = Contribution()
	if not contribute then return false end
	local ok, gap = pcall(contribute.HasGap, contribute)
	return ok and gap == true
end

function V.Contribute(any)
	local other = any and Installed() or Other()
	local contribute = other and Contribution()
	if contribute then pcall(contribute.Show, contribute) end
end

function V.CanCompendium(questID)
	if not Installed() or not questID or issecretvalue(questID) or questID <= 0 then return false end
	local own = rawget(_G, QUESTS_TABLE)
	local tab = type(own) == "table" and rawget(own, "QuestsTab")
	if type(tab) == "table" and type(tab.Has) == "function" and type(tab.Open) == "function" then
		local ok, has = pcall(tab.Has, tab, questID)
		return ok and has == true
	end
	return false
end

function V.OpenCompendium(questID)
	if not V.CanCompendium(questID) then return false end
	local own = rawget(_G, QUESTS_TABLE)
	local tab = type(own) == "table" and rawget(own, "QuestsTab")
	if tab then
		pcall(tab.Open, tab, questID)
		return true
	end
	return false
end

local function Ours(clip)
	local source = type(clip) == "table" and clip.source
	local key = type(source) == "table" and source.key
	return key == PARTS[1] or key == PARTS[2]
end

local function Look()
	local other = Installed()
	local now = other and type(other.GetNowPlaying) == "function" and other:GetNowPlaying() or nil
	if playing or (now and Ours(now) and not (type(other.IsPaused) == "function" and other:IsPaused())) then
		Tell()
	elseif ticker and not playing then
		ticker:Cancel()
		ticker = nil
		Tell()
	end
end

local function EnsureTicker()
	if not ticker then ticker = C_Timer.NewTicker(LOOK, Look) end
end

-- The quest lines this character has heard, by the voice addon's key for each.
local function Lines()
	local db = rawget(_G, "ShyCoreDB")
	if not db then return nil end
	db.voice = db.voice or {}
	db.voice.heard = db.voice.heard or {}
	local me = Shy.Profiles.Character()
	db.voice.heard[me] = db.voice.heard[me] or {}
	return db.voice.heard[me]
end

-- A line's words, as the voice addon shows them.
local function Words(clip)
	local present = clip.present
	local words = type(present) == "table" and present.transcript or clip.text
	if type(words) == "string" then return words end
end

-- Takes a line out of the voice addon's queue as it is queued, before a word of it is said; the NPC's own
-- greeting, silenced ahead of it, comes back. False where its queue keeps it.
local function Drop(other, clip)
	if clip.source:Remove(clip) == false then return false end
	if type(other.EndMuteGameDialogueAhead) == "function" then other:EndMuteGameDialogueAhead() end
	return true
end

-- The voice addon's windows, held over UIParent: shown unless the line last begun is a quest or gossip line
-- a window already shows, which is every time but with instant turn-in.
local veil = CreateFrame("Frame", nil, UIParent)
veil:SetAllPoints(UIParent)
local begun          -- the line last begun, of any part

-- Captions on screen at all (the "Voice captions" piece's switch: ShyCoreDB.voice.captions; on unless turned off).
local function Captions()
	local db = rawget(_G, "ShyCoreDB")
	return not (db and db.voice and db.voice.captions == false)
end

local function Veil()
	veil:SetShown(Captions() and (not Ours(begun) or Shy.Immersion.InstantTurnIn() == true))
end

local manualPlay = false
local currentWords = nil
local retryToken = nil

-- A line queued: one of a page the talk has left never begins, and the voice addon's own read of a quest
-- page heard before is held back for the voice's key, unless greetings are read every time.
local function Queued(clip)
	local other = Other()
	if manualPlay or not (other and Ours(clip)) or clip == asking then return end
	local source = clip.source
	if type(source.Remove) ~= "function" or type(source.PlayNow) ~= "function" then return end
	local now = GetTime()
	if dropGroup and now - dropGroup.at <= LATE and clip.group and clip.group == dropGroup.group and source.key == dropGroup.key then
		Drop(other, clip)
		return
	end
	if dropContinues and now - dropContinues.at <= LATE and source.key == dropContinues.key then
		if not clip.continues then dropContinues = nil end
		Drop(other, clip)
		return
	end
	local quest = source.key == PARTS[1]
	if quest and not (pageAt and now - pageAt <= AUTO) then return end
	local words = Words(clip)
	local gone = words and past[words]
	if gone and now - gone <= LATE then
		Drop(other, clip)
		return
	end
	if not quest or V.Greetings() ~= false then return end
	local heard = Lines()
	if not (heard and type(clip.key) == "string" and heard[clip.key]) then return end
	if Drop(other, clip) then
		kept = { clip = clip, at = now }
		Tell()
	end
end

local function ObserveStart(clip)
	if not Ours(clip) then return end
	local now = GetTime()
	observed = { clip = clip, began = now, progress = 0 }
	EnsureTicker()
end

local function Started(clip)
	begun = clip
	Veil()
	if not Ours(clip) then return end
	kept = nil
	if clip.source.key == PARTS[1] and type(clip.key) == "string" then
		local heard = Lines()
		if heard then heard[clip.key] = true end
	end
	playing = { clip = clip, began = GetTime() }
	last = playing
	EnsureTicker()
	Tell()
end

-- finished: said to its end (else stopped, or taken out of the queue).
local function Stopped(clip, finished)
	if observed and observed.clip == clip then
		if finished then observed.ended, observed.progress = true, 1 end
	end
	if not (playing and playing.clip == clip) then
		if not playing and ticker then
			ticker:Cancel()
			ticker = nil
		end
		Tell()
		return
	end
	playing = nil
	if finished and last and last.clip == clip then last.ended = true end
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
	Tell()
end

local function Dropped(clip)
	if observed and observed.clip == clip then observed.ended = true end
	if playing and playing.clip == clip then
		playing = nil
		if last and last.clip == clip then last.ended = true end
	end
	if not playing and ticker then
		ticker:Cancel()
		ticker = nil
	end
	Tell()
end

-- The line begun at or after `since` is the one at the head still, speaking or stopped (joined).
local function Live(other, since)
	return last ~= nil and not last.ended and last.began >= since and other:GetNowPlaying() == last.clip
end

local function MatchesOpenPage(clip)
	if type(clip) ~= "table" then return false end
	if GetQuestID and clip.questID then
		local qid = GetQuestID()
		if qid and not issecretvalue(qid) and qid > 0 and clip.questID == qid then return true end
	end
	local w = Words(clip)
	if currentWords and w and w == currentWords then return true end
	return false
end

local function LiveAny(other, since)
	local isPaused = type(other.IsPaused) == "function" and other:IsPaused()
	local now = type(other.GetNowPlaying) == "function" and other:GetNowPlaying()
		or (isPaused and type(other.GetCurrent) == "function" and other:GetCurrent()) or nil
	if not (now and Ours(now)) then return nil end
	if last and last.clip == now and last.began >= since and not last.ended then return now end
	if observed and observed.clip == now and observed.began >= since and not observed.ended then return now end
	if isPaused and MatchesOpenPage(now) then return now end
	return nil
end

function V.State(since)
	if UsingDirect() then
		if direct.speaking then return "speaking" end
		if direct.paused then return "paused" end
		return nil
	end
	local other = Other()
	if not other then return nil end
	if Live(other, since) then return other:IsPaused() and "paused" or "speaking" end
	if type(other.IsPaused) == "function" and other:IsPaused() then
		local live = LiveAny(other, since or 0)
		if live then return "paused" end
	end
	if kept and kept.at >= since then return "paused" end
	return nil
end

-- Full playback state for the quest window (works joined or on its own):
-- "speaking", "paused", "ready" (finished or pack has line to play/replay), or nil.
function V.PlayerState(kind, since)
	if UsingDirect() then
		if not DirectEnabled() then return nil end
		if direct.speaking then return "speaking" end
		if direct.paused then return "paused" end
		if direct.line then return "ready" end
		if kind then
			local line = ResolveDirect(kind, kind == directPage.kind and directPage.words or nil)
			if line then
				direct.line, direct.ready = line, true
				return "ready"
			end
		end
		return nil
	end
	local other = Installed()
	if not other then return nil end
	since = since or 0
	if LiveAny(other, since) then
		return (type(other.IsPaused) == "function" and other:IsPaused()) and "paused" or "speaking"
	end
	if Joined() and kept and kept.at >= since then return "paused" end
	local rec = (last and last.began >= since and last) or (observed and observed.began >= since and observed) or nil
	if rec and type(rec.clip) == "table" and type(rec.clip.source) == "table" and type(rec.clip.source.PlayNow) == "function" then
		return "ready"
	end
	if kind and V.HasLine(kind) == true then return "ready" end
	return nil
end

local function IsActivelySpeaking(other)
	if type(other.IsPlaying) == "function" then
		local ok, on = pcall(other.IsPlaying, other)
		if ok and on then return true end
	end
	local now = type(other.GetNowPlaying) == "function" and other:GetNowPlaying() or nil
	return now ~= nil and not (type(other.IsPaused) == "function" and other:IsPaused())
end

local function PlayByQuests(kind)
	local quests, event = QuestsAny(), EVENTS[kind]
	if not (quests and event and type(quests.InvokeQuestHandler) == "function") then return false end
	local own = rawget(_G, QUESTS_TABLE)
	local player = type(own) == "table" and rawget(own, "Player")
	manualPlay = true
	if type(player) == "table" then player.playNow = true end
	local ok, played = pcall(quests.InvokeQuestHandler, quests, event, "Shy quest window", true)
	if type(player) == "table" then player.playNow = nil end
	manualPlay = false
	if not ok then
		geterrorhandler()(played)
		return false
	end
	return played ~= false
end

local function PlayClip(clip)
	local source = type(clip) == "table" and clip.source
	if not (type(source) == "table" and type(source.PlayNow) == "function") then return false end
	asking, manualPlay = clip, true
	local ok, err = pcall(source.PlayNow, source, clip)
	asking, manualPlay = nil, false
	if not ok then
		geterrorhandler()(err)
		return false
	end
	EnsureTicker()
	Tell()
	return true
end

function V.Play(kind, since)
	if UsingDirect() then
		if not DirectEnabled() then SetDirectEnabled(true) end
		local line = direct.line or (kind and ResolveDirect(kind, kind == directPage.kind and directPage.words or nil))
		if not line then return false end
		return DirectPlay(line, true)
	end
	local other = Installed()
	if not other then return false end
	since = since or 0
	if Joined() and kept and kept.at >= since and not Live(other, since) then
		local clip = kept.clip
		kept = nil
		return PlayClip(clip)
	end
	local live = LiveAny(other, since)
	local isPaused = type(other.IsPaused) == "function" and other:IsPaused()
	if live and isPaused then
		manualPlay = true
		if type(other.Resume) == "function" then other:Resume() else other:TogglePause() end
		manualPlay = false
		if IsActivelySpeaking(other) then
			EnsureTicker()
			Tell()
			return true
		end
	end
	local rec = (last and last.began >= since and last) or (observed and observed.began >= since and observed) or nil
	if isPaused and not live then
		manualPlay = true
		if type(other.Resume) == "function" then pcall(other.Resume, other) else pcall(other.TogglePause, other) end
		manualPlay = false
	end
	if kind and PlayByQuests(kind) then
		EnsureTicker()
		Tell()
		return true
	end
	if rec and PlayClip(rec.clip) then
		return true
	end
	return false
end

function V.Stop(since)
	if UsingDirect() then
		if direct.speaking then
			DirectStop(false)
			return true
		end
		return false
	end
	local other = Installed()
	if not other then return false end
	since = since or 0
	if LiveAny(other, since) and not (type(other.IsPaused) == "function" and other:IsPaused()) then
		if type(other.Pause) == "function" then other:Pause() else other:TogglePause() end
		Tell()
		return true
	end
	return false
end

function V.Replay(kind, since)
	if UsingDirect() then
		if not DirectEnabled() then SetDirectEnabled(true) end
		local line = (kind and ResolveDirect(kind, kind == directPage.kind and directPage.words or nil)) or direct.line
		if not line then return false end
		return DirectPlay(line, true)
	end
	local other = Installed()
	if not other then return false end
	since = since or 0
	local live = LiveAny(other, since)
	if live then
		local isPaused = type(other.IsPaused) == "function" and other:IsPaused()
		manualPlay = true
		if not isPaused then
			if type(other.Pause) == "function" then other:Pause() else other:TogglePause() end
		end
		if type(other.Resume) == "function" then other:Resume() else other:TogglePause() end
		manualPlay = false
		EnsureTicker()
		Tell()
		return true
	end
	return V.Play(kind, since)
end

function V.Toggle(since, kind)
	if UsingDirect() then
		if direct.speaking then V.Stop(since) else V.Play(kind or directPage.kind, since) end
		return
	end
	local other = Installed()
	if not other then return end
	if Joined() and since and kept and kept.at >= since and not Live(other, since) then
		local clip = kept.clip
		kept = nil
		PlayClip(clip)
		return
	end
	if since and LiveAny(other, since) then
		other:TogglePause()
		Tell()
		return
	end
	if kind then
		V.Play(kind, since)
		return
	end
	if Joined() then other:TogglePause() end
end

-- Skipped: the line begun at or after `since` ends, and the voice addon's queue carries on. One held back is let go.
local function DropRest(clip)
	if type(clip) ~= "table" then return end
	local now = GetTime()
	local key = clip.source and clip.source.key
	if clip.group then dropGroup = { group = clip.group, key = key, at = now } end
	if clip.continues then dropContinues = { key = key, at = now } end
end

function V.Skip(since)
	if UsingDirect() then
		if direct.speaking or direct.paused then
			local line = direct.line
			DirectStop(true)
			if line then
				direct.line, direct.ready = line, true
				Tell()
			end
		end
		return
	end
	local other = Installed()
	if not other then return end
	since = since or 0
	if Joined() and kept and kept.at >= since then
		kept = nil
		Tell()
	end
	local live = LiveAny(other, since)
	if live then
		DropRest(live)
		other:Skip()
		Tell()
	end
end

-- Full transport Stop (distinct from Pause): stops playback immediately and resets elapsed position to 0:00 ("ready").
function V.FullStop(since)
	if UsingDirect() then
		local line = direct.line
		if direct.speaking or direct.paused or direct.elapsed > 0 then
			DirectStop(true)
			if line then
				direct.line, direct.ready = line, true
				Tell()
			end
			return true
		end
		return false
	end
	local other = Installed()
	if not other then return false end
	since = since or 0
	if Joined() and kept and kept.at >= since then
		kept = nil
		Tell()
		return true
	end
	local live = LiveAny(other, since)
	if live then
		if observed and observed.clip == live then observed.progress = 0 end
		DropRest(live)
		other:Skip()
		Tell()
		return true
	end
	return false
end

function V.Waiting()
	local other = Installed()
	if not (other and type(other.GetWaitingCount) == "function") then return 0 end
	local ok, n = pcall(other.GetWaitingCount, other)
	return ok and type(n) == "number" and math.max(0, n) or 0
end

function V.Queue()
	local other = Installed()
	if not (other and type(other.GetQueue) == "function") then return {} end
	local ok, list = pcall(other.GetQueue, other)
	if not ok or type(list) ~= "table" then return {} end
	local out = {}
	for i = 2, #list do
		local clip = list[i]
		local present = type(clip) == "table" and clip.present
		local label = type(present) == "table" and present.label
		local header = type(present) == "table" and present.header
		local title = (type(label) == "string" and label ~= "" and label)
			or (type(header) == "string" and header ~= "" and header) or "Queued line"
		local speaker = (type(header) == "string" and header ~= "" and header ~= title) and header or nil
		out[#out + 1] = { title = title, speaker = speaker, length = tonumber(clip.length) }
	end
	return out
end

function V.Length(kind, since)
	if UsingDirect() then
		local line = direct.line or (kind and ResolveDirect(kind, kind == directPage.kind and directPage.words or nil))
		local len = line and tonumber(line.length) or 0
		return (len and len > 0) and len or nil
	end
	local other = Installed()
	if not other then return nil end
	since = since or 0
	local clip = LiveAny(other, since)
		or (last and last.began >= since and last.clip)
		or (observed and observed.began >= since and observed.clip)
	local len = clip and tonumber(clip.length) or 0
	return (len and len > 0) and len or nil
end

function V.Progress(since)
	if UsingDirect() then
		if not direct.line or not (direct.speaking or direct.paused) then return nil end
		local length = tonumber(direct.line.length) or 0
		local elapsed = math.max(0, math.min(length > 0 and length or direct.elapsed, direct.elapsed))
		local share = length > 0 and math.max(0, math.min(1, elapsed / length)) or 0
		return share, elapsed, length, direct.paused == true
	end
	local other = Installed()
	if not other then return nil end
	since = since or 0
	local live = LiveAny(other, since)
	if not live then return nil end
	local paused = type(other.IsPaused) == "function" and other:IsPaused() or false
	local length = tonumber(live.length) or 0
	local share
	if not paused and type(other.GetCaption) == "function" then
		local ok, cap = pcall(other.GetCaption, other)
		if ok and type(cap) == "table" and cap.clip == live and type(cap.progress) == "number" then
			share = math.max(0, math.min(1, cap.progress))
			if observed and observed.clip == live then observed.progress = share end
		end
	end
	if share == nil then
		share = (observed and observed.clip == live and observed.progress) or 0
	end
	return share, share * length, length, paused
end

function V.StopAll()
	if UsingDirect() then
		local line = direct.line
		DirectStop(true)
		if line then direct.line, direct.ready = line, true end
	end
	local other = Installed()
	if not other then
		Tell()
		return
	end
	kept = nil
	if type(other.StopAll) == "function" then
		pcall(other.StopAll, other)
	elseif playing or LiveAny(other, 0) then
		other:Skip()
	end
	Tell()
end

local function ActiveClipFor(other, since)
	local live = since and LiveAny(other, since)
	if live then return live end
	if since and last and last.began >= since then return last.clip end
	if since and observed and observed.began >= since then return observed.clip end
end

local function ReportAction(since)
	local other = Installed()
	if not other then return nil end
	if type(other.AreReportButtonsHidden) == "function" then
		local ok, hidden = pcall(other.AreReportButtonsHidden, other)
		if ok and hidden then return nil end
	end
	local clip = ActiveClipFor(other, since)
	local actions = type(clip) == "table" and type(clip.present) == "table" and clip.present.actions
	if type(actions) == "table" then
		for _, action in ipairs(actions) do
			if type(action) == "table" and action.id == "report" and type(action.onClick) == "function" then
				local visible = action.visible == nil or (type(action.visible) == "function" and action.visible())
				if visible then return action, clip end
			end
		end
	end
end

local function ReportTarget(kind)
	local own = rawget(_G, QUESTS_TABLE)
	local rb = type(own) == "table" and rawget(own, "ReportButton")
	if type(rb) ~= "table" or type(rb.ShowLink) ~= "function" then return nil end
	local enums = rawget(own, "Enums")
	local se = type(enums) == "table" and enums.SoundEvent
	if se and type(rb.TargetForQuest) == "function" and (kind == "detail" or kind == "progress" or kind == "reward") then
		local id = GetQuestID and GetQuestID()
		if id and not issecretvalue(id) and id > 0 then
			local ev = (kind == "detail" and se.QuestAccept) or (kind == "progress" and se.QuestProgress) or se.QuestComplete
			local ok, target = pcall(rb.TargetForQuest, rb, id, ev)
			if ok and type(target) == "string" and target ~= "" then return rb, target end
		end
	end
end

function V.CanReport(since, kind)
	local other = Installed()
	if not other then return false end
	if type(other.AreReportButtonsHidden) == "function" then
		local ok, hidden = pcall(other.AreReportButtonsHidden, other)
		if ok and hidden then return false end
	end
	if ReportAction(since) ~= nil then return true end
	if kind and ReportTarget(kind) ~= nil then return true end
	return false
end

function V.Report(since, kind)
	local action, clip = ReportAction(since)
	if action then
		pcall(action.onClick, clip)
		return true
	end
	if kind then
		local rb, target = ReportTarget(kind)
		if rb and target then
			pcall(rb.ShowLink, rb, target)
			return true
		end
	end
	return false
end

function V.HasLogMenu()
	local other = Installed()
	if not (other and type(other.HasLog) == "function" and type(other.ShowLogMenu) == "function") then return false end
	local ok, has = pcall(other.HasLog, other)
	return ok and has == true
end

function V.ShowLogMenu(anchor)
	local other = Installed()
	if V.HasLogMenu() then pcall(other.ShowLogMenu, other, anchor) end
end

function V.OpenSettings()
	local other = Installed()
	if other and type(other.OpenSettings) == "function" then pcall(other.OpenSettings, other) end
end

-- The talk a line belongs to ended under it: the quest or gossip line begun at or after `since` stops, speaking or
-- paused. Whatever waits after it in the voice addon's queue carries on. With the page's words, the page is left:
-- its line, come to late, is taken out as it is queued (Queued).
function V.Hush(since, words)
	currentWords = nil
	directPage.kind, directPage.words = nil, nil
	if UsingDirect() then
		DirectStop(true)
		return
	end
	local other = Other()
	if not other then return end
	if not issecretvalue(words) and type(words) == "string" then
		local now = GetTime()
		for page, at in pairs(past) do
			if now - at > LATE then past[page] = nil end
		end
		past[words] = now
	end
	if kept and kept.at >= since then kept = nil end
	if Live(other, since) then
		DropRest(last.clip)
		other:Skip()
	end
end

function V.Opened(words, kind)
	dropGroup, dropContinues = nil, nil
	currentWords = (not issecretvalue(words) and type(words) == "string") and words or nil
	if currentWords then past[currentWords] = nil end
	directPage.kind, directPage.words = kind, currentWords
	if UsingDirect() then
		DirectSyncOpen(true)
	end
end

-- The lit word's ink, as an escape: the accent kept a color (Theme.Vivid) where it reads on `face` (defaulting to
-- the dark stage's panel), standing apart from the surrounding words by its color. Pale accents take gold on a dark
-- ground; on light paper (where dark body ink already sits near black/brown), pale or yellow/tan/amber accents take
-- rubric crimson instead of darkening into muddy olive or brown.
local LIT = { least = 0.3, lightLeast = 0.34, rubric = { 0.72, 0.11, 0.11 } }
function V.LitInk(face)
	local Theme, C = Shy.Theme, Shy.UI.colors
	local ar, ag, ab = Theme.Accent()
	local r, g, b = ar, ag, ab
	local fr, fg, fb
	if type(face) == "function" then
		fr, fg, fb = face()
	elseif type(face) == "table" then
		fr, fg, fb = face[1], face[2], face[3]
	end
	if not (fr and fg and fb) then
		local p = C.panel
		fr, fg, fb = p[1], p[2], p[3]
	end
	local darkLc = Theme.Lc(0, 0, 0, fr, fg, fb)
	if darkLc > -Theme.Lc(1, 1, 1, fr, fg, fb) then
		local lc = math.min(Theme.LC_LARGE, darkLc * 0.72)
		local pale = Theme.Chroma(ar, ag, ab) < 0.12
		if not pale then r, g, b = Theme.Vivid(r, g, b, fr, fg, fb, lc) end
		local muddy = r >= g * 0.85 and g >= r * 0.28 and b < g * 0.65
		if pale or Theme.Chroma(r, g, b) < LIT.lightLeast or muddy then
			local w = LIT.rubric
			r, g, b = Theme.Vivid(w[1], w[2], w[3], fr, fg, fb, lc)
		end
		return "|cff" .. Theme.Hex({ r, g, b })
	end
	r, g, b = Theme.Vivid(r, g, b, fr, fg, fb, Theme.LC_LABEL)
	if Theme.Chroma(r, g, b) < LIT.least then
		return "|cff" .. Theme.Hex(C.alert)
	end
	return "|cff" .. Theme.Hex({ r, g, b })
end

function V.Ink()
	return V.LitInk(nil)
end

-- The word being heard: the caption's own reckoning of its words, BEHIND seconds back.
local function Heard(caption)
	local length = tonumber(caption.clip and caption.clip.length)
	local words, total = caption.words, caption.totalWeight
	if not (length and length > 0 and total and total > 0 and caption.progress and words[1] and words[1].finish) then
		return caption.activeWord
	end
	local target = math.max(0, caption.progress * length - BEHIND) / length * total
	for i, word in ipairs(words) do
		if word.finish > target then return i end
	end
	return #words
end

local function SplitSimpleWords(text)
	local words, total = {}, 0
	for first, word, after in text:gmatch("()(%S+)()") do
		local w = math.max(1, #word) + (word:find("[%.%!%?]") and 3 or (word:find("[,;:]") and 1.5 or 0))
		words[#words + 1] = { text = word, first = first, last = after - 1, start = total, finish = total + w }
		total = total + w
	end
	return words, math.max(1, total)
end

local function WordKey(text)
	if text:find("|", 1, true) then return nil end
	local k = text:lower():gsub("%p", "")
	return k ~= "" and k or nil
end

local function TrimLitSpan(outText, from, to)
	if not (type(outText) == "string" and from and to and from <= to and to <= #outText) then return nil, nil end
	local hi = to
	while hi >= from do
		local b = outText:byte(hi)
		if b and ((b >= 33 and b <= 47) or (b >= 58 and b <= 63) or b == 93) then
			hi = hi - 1
		elseif hi - 2 >= from and outText:byte(hi - 2) == 226 and outText:byte(hi - 1) == 128 then
			hi = hi - 3
		else
			break
		end
	end
	if hi < from then hi = to end
	local lo = from
	while lo <= hi do
		local b = outText:byte(lo)
		if b == 34 or b == 39 or b == 40 or b == 91 then
			lo = lo + 1
		elseif lo + 2 <= hi and outText:byte(lo) == 226 and outText:byte(lo + 1) == 128 then
			lo = lo + 3
		else
			break
		end
	end
	if lo > hi then lo = from end
	return lo, hi
end

local function SpanInOut(outText, spans, shown, color)
	local list = spans and spans[shown]
	local pw = list and list[1]
	if not (pw and type(outText) == "string" and type(color) == "string") then return nil, nil end
	local from = pw.first + #color
	if from > #outText or outText:sub(pw.first, from - 1) ~= color then return nil, nil end
	local reset = outText:find("|r", from, true)
	if not reset or reset <= from then return nil, nil end
	return TrimLitSpan(outText, from, reset - 1)
end

local function ReadDirect(pages, shown, color)
	local line = direct.line
	if not (direct.speaking and line and type(pages) == "table" and #pages > 0) then return nil end
	local packText = type(line.packText) == "string" and line.packText ~= "" and line.packText or nil
	if packText then
		local vo = DirectModules()
		local utils = vo and rawget(vo, "Utils")
		if type(utils) == "table" and type(utils.FillPlayerTokens) == "function" then
			local ok, filled = pcall(utils.FillPlayerTokens, utils, packText)
			if ok and type(filled) == "string" and filled ~= "" then packText = filled end
		end
	end
	local transcript = packText
		or (type(line.text) == "string" and line.text ~= "" and line.text)
		or table.concat(pages, "\n\n")
	local other = Installed()
	local marks = other and type(other.WordMarks) == "function" and other:WordMarks() or nil
	local splitFn = (other and type(other.SplitCaption) == "function")
		and function(t) return other:SplitCaption(t) end or SplitSimpleWords
	local capSplitFn = (other and type(other.CaptionWords) == "function")
		and function(t) return other:CaptionWords(t) end or splitFn

	if directFound.line ~= line or directFound.pages ~= pages then
		local capWords = capSplitFn(transcript)
		if not capWords or #capWords == 0 then return nil end
		local timings = ParseTimings(line.timings)
		local totalWeight = 0
		local validTimings = timings and #timings == #capWords
		if validTimings then
			local len = math.max(0.1, tonumber(line.length) or timings[#timings] + 0.5)
			for i = 1, #capWords do
				local t0 = timings[i]
				if type(t0) ~= "number" or t0 < (timings[i - 1] or 0) or t0 > len then
					validTimings = false
					break
				end
			end
			if validTimings then
				for i, w in ipairs(capWords) do
					local t0 = timings[i]
					local t1 = timings[i + 1] or len
					w.start, w.finish = t0, math.max(t0 + 0.01, t1)
				end
				totalWeight = len
				directFound.timed = true
			end
		end
		if not validTimings then
			for _, w in ipairs(capWords) do
				if not (w.start and w.finish) then
					local weight = math.max(1, #(w.text or ""))
					w.start, w.finish = totalWeight, totalWeight + weight
					totalWeight = totalWeight + weight
				else
					totalWeight = math.max(totalWeight, w.finish)
				end
			end
			totalWeight = totalWeight > 0 and totalWeight or 1
			directFound.timed = false
		end
		local paragraphs = {}
		for i, pText in ipairs(pages) do
			if issecretvalue(pText) or type(pText) ~= "string" then return nil end
			local pWords = splitFn(pText) or {}
			if marks and marks.MarkLinks then pWords = marks.MarkLinks(pText, pWords) end
			paragraphs[i] = { text = pText, words = pWords }
		end
		directFound.line, directFound.pages = line, pages
		directFound.capWords, directFound.totalWeight, directFound.paragraphs = capWords, totalWeight, paragraphs
		if marks and marks.Align then
			directFound.map, directFound.span = marks.Align(capWords, paragraphs)
		else
			local map, p, w = {}, 1, 1
			for i, cw in ipairs(capWords) do
				local ck = WordKey(cw.text)
				if ck then
					local tries = 0
					while paragraphs[p] and tries < 8 do
						local pw = paragraphs[p].words[w]
						if not pw then
							p, w = p + 1, 1
						else
							w = w + 1
							tries = tries + 1
							if WordKey(pw.text) == ck then
								map[i] = { p = p, w = w - 1 }
								break
							end
						end
					end
				end
			end
			directFound.map = next(map) and map or nil
			directFound.span = { first = 1, last = #paragraphs }
		end
	end

	local map, span, paragraphs = directFound.map, directFound.span, directFound.paragraphs
	if not (map and paragraphs and paragraphs[shown]) then return nil end
	local capWords, totalWeight = directFound.capWords, directFound.totalWeight
	local len = math.max(0.1, tonumber(line.length) or 1)
	local lag = directFound.timed and 0.04 or BEHIND
	local target = directFound.timed and math.max(0, direct.elapsed - lag)
		or (math.max(0, direct.elapsed - lag) / len * totalWeight)
	local activeIdx = #capWords
	for i, w in ipairs(capWords) do
		if (w.finish or 0) > target then
			activeIdx = i
			break
		end
	end
	if marks and marks.Pick and marks.Spans and marks.Want then
		local lit = marks.Pick(map, activeIdx)
		local cutP, cutByte
		if marks.Cut and other and type(other.GetCaptionOptions) == "function" then
			local okOpt, _, tw, twBy = pcall(other.GetCaptionOptions, other)
			if okOpt and tw then
				directFound.cap = directFound.cap or {}
				local cap = directFound.cap
				cap.typewriter, cap.typewriterBy = true, twBy
				cap.progress = math.max(0, math.min(1, direct.elapsed / len))
				cap.speaking, cap.activeWord = true, activeIdx
				cap.totalWeight, cap.words = totalWeight, capWords
				local okCut, cp, cb = pcall(marks.Cut, cap, map, span, paragraphs)
				if okCut then cutP, cutByte = cp, cb end
			end
		end
		local at = (lit and map[lit] and map[lit].p) or cutP
		if not at or (cutP and shown > cutP) then return at, nil end
		local spans = lit and marks.Spans(map, paragraphs, lit) or nil
		local out = marks.Want(paragraphs[shown], shown, span, cutP, cutByte, spans, color)
		local from, to = SpanInOut(out, spans, shown, color)
		return at, out, from, to
	end
	local lit = activeIdx
	while lit > 0 and not map[lit] do lit = lit - 1 end
	if lit == 0 then return nil end
	local hit = map[lit]
	if hit.p ~= shown then return hit.p, nil end
	local pw = paragraphs[shown].words[hit.w]
	if not pw then return hit.p, nil end
	local pText = paragraphs[shown].text
	local out = pText:sub(1, pw.first - 1) .. color .. pText:sub(pw.first, pw.last) .. "|r" .. pText:sub(pw.last + 1)
	local from, to = TrimLitSpan(out, pw.first + #color, pw.last + #color)
	return hit.p, out, from, to
end

function V.Read(pages, since, shown, color)
	if UsingDirect() then
		return ReadDirect(pages, shown, color)
	end
	local other = Other()
	if not (other and last and not last.ended and last.began >= since and other.WordMarks and other.SplitCaption) then return nil end
	local marks = other:WordMarks()
	local caption = other:GetCaption()
	if not (marks and caption and caption.clip == last.clip and caption.words) then return nil end
	if found.clip ~= caption.clip or found.pages ~= pages then
		local paragraphs = {}
		for i, text in ipairs(pages) do
			if issecretvalue(text) or type(text) ~= "string" then return nil end
			paragraphs[i] = { text = text, words = marks.MarkLinks(text, other:SplitCaption(text)) }
		end
		found.clip, found.pages, found.paragraphs = caption.clip, pages, paragraphs
		found.map, found.span = marks.Align(caption.words, paragraphs)
	end
	local map, span, paragraphs = found.map, found.span, found.paragraphs
	if not map then return nil end
	local word = marks.Pick(map, caption.speaking and Heard(caption) or nil)
	local cutP, cutByte = marks.Cut(caption, map, span, paragraphs)
	local at = (word and map[word].p) or cutP
	if not at or not paragraphs[shown] or (cutP and shown > cutP) then return at, nil end
	local spans
	if caption.highlight and word then spans = marks.Spans(map, paragraphs, word) end
	local out = marks.Want(paragraphs[shown], shown, span, cutP, cutByte, spans, color)
	local from, to = SpanInOut(out, spans, shown, color)
	return at, out, from, to
end

-- The stand: where the voice addon's own windows go, a piece of layout mode.

local held = {}      -- its window on the stand -> { parent, strata, points } as the voice addon had it
local wired = {}     -- its windows hooked (once each)
local placing = false

local function Edge()
	local _, y = V.stand:GetCenter()
	if y == nil or issecretvalue(y) then return "BOTTOM" end
	return y * V.stand:GetEffectiveScale() / UIParent:GetEffectiveScale() > UIParent:GetHeight() / 2 and "TOP" or "BOTTOM"
end

local function Hold(frame)
	placing = true
	local edge = Edge()
	frame:ClearAllPoints()
	frame:SetPoint(edge, V.stand, edge, 0, 0)
	placing = false
end

local function Take()
	if not (V.stand and Other()) then return end
	for _, name in ipairs(WINDOWS) do
		local frame = _G[OTHER .. name]
		if type(frame) == "table" and type(frame.SetPoint) == "function" and not held[frame] then
			local was = { parent = frame:GetParent(), strata = frame:GetFrameStrata(), points = {} }
			for i = 1, frame:GetNumPoints() do was.points[i] = { frame:GetPoint(i) } end
			held[frame] = was
			frame:SetParent(veil)
			frame:SetFrameStrata(was.strata)
			if not wired[frame] then
				wired[frame] = true
				hooksecurefunc(frame, "SetPoint", function(self)
					if held[self] and not placing then Hold(self) end
				end)
			end
			Hold(frame)
		end
	end
end

local function Release()
	for frame, was in pairs(held) do
		held[frame] = nil
		frame:SetParent(was.parent)
		frame:SetFrameStrata(was.strata)
		frame:ClearAllPoints()
		for _, point in ipairs(was.points) do frame:SetPoint(unpack(point)) end
	end
end

local UNDER = 8
local function Home()
	if not V.stand or HUD.IsPlaced(V.stand) then return end
	local left, _, right, top = HUD.Room(V.stand)
	if Shy.Top and Shy.Top.Plan and not Shy.Top.Moved() then
		local foot = 0
		V.top = V.top or {}
		for _, piece in ipairs(Shy.Top.Plan(nil, V.top)) do
			if piece.box ~= V.stand and not HUD.IsPlaced(piece.box) then foot = math.max(foot, piece.y + piece.height) end
		end
		top = math.min(top, UIParent:GetHeight() - foot - UNDER)
	end
	HUD.SetHome(V.stand, { "TOP", "BOTTOMLEFT", (left + right) / 2, top })
end

local function Stand()
	local box = HUD.Create({
		id = "shycore.voice", title = "Voice captions",
		width = STAND.w, height = STAND.h,
		point = { "BOTTOM", "BOTTOM", 0, 220 }, group = "alerts",
		shown = function() return false end,
		away = function() return not V.Has() end,
		switch = {
			get = Captions,
			set = function(on)
				local db = rawget(_G, "ShyCoreDB")
				if not db then return end
				db.voice = db.voice or {}
				db.voice.captions = (not on) and false or nil
				Veil()
			end,
			hint = "The words on screen as they're spoken",
		},
	})
	local say = Shy.UI.Text(box, "Voice captions show here", Shy.UI.TYPE.body, false, Shy.UI.colors.dim)
	say:SetPoint("CENTER")
	V.stand = box
	Home()
	return box
end

-- Joined or let go, at once: joined mid-sentence, it adopts whatever quest or gossip clip is playing right now so
-- word highlighting and live controls start immediately; let go, its windows go back to it.
function V.SetJoined(on)
	on = on == true
	if Joined() == on then return end
	local db = rawget(_G, "ShyCoreDB")
	if not db then return end
	db.voice = db.voice or {}
	db.voice.joined = on or nil
	db.voice.told = true
	if DirectModules() then
		if on then
			local other = Installed()
			local wasSpeaking = other ~= nil and IsActivelySpeaking(other)
			Take()
			SilenceSpoken(true)
			DirectSyncOpen(wasSpeaking)
			if wasSpeaking and not direct.speaking and direct.line then DirectPlay(direct.line, true) end
		else
			DirectStop(true)
			SilenceSpoken(false)
			Release()
			if directPage.kind then PlayByQuests(directPage.kind) end
		end
	elseif on then
		Take()
		local other = Installed()
		local now = other and type(other.GetNowPlaying) == "function" and other:GetNowPlaying() or nil
		if now and Ours(now) then
			begun = now
			Veil()
			local began = (observed and observed.clip == now and observed.began) or GetTime()
			playing = { clip = now, began = began }
			last = playing
			EnsureTicker()
		end
	else
		Release()
		playing, last, kept, asking, begun = nil, nil, nil, nil, nil
		dropGroup, dropContinues = nil, nil
		if ticker then
			ticker:Cancel()
			ticker = nil
		end
	end
	if V.stand then
		Home()
		HUD.Update(V.stand)
	end
	Tell()
end

local function Told()
	local db = rawget(_G, "ShyCoreDB")
	local voice = db and db.voice
	if type(voice) ~= "table" or voice.told or voice.joined ~= nil then return end
	voice.told = true
	if voice.heard == nil and voice.captions == nil then return end
	C_Timer.After(TOLD_AT, function()
		if Joined() then return end
		core:Print("|cff" .. Shy.Theme.Hex(Shy.UI.colors.alert) .. V.Name() .. " works on its own now. To build it into our quest window, "
			.. "tick it on the Windows and bars page of /shy setup, or pick Everything there.|r")
	end)
end

local function RestoreCrashedCVars()
	local db = rawget(_G, "ShyCoreDB")
	local voice = db and db.voice
	if type(voice) ~= "table" then return end
	if voice.restoreBg ~= nil then
		if GetCvarSafe("Sound_EnableSoundWhenGameIsInBG") == "1" then
			SetCvarSafe("Sound_EnableSoundWhenGameIsInBG", voice.restoreBg)
		end
		voice.restoreBg = nil
	end
	if voice.restoreDialog ~= nil then
		if GetCvarSafe("Sound_EnableDialog") == "0" then
			SetCvarSafe("Sound_EnableDialog", voice.restoreDialog)
		end
		voice.restoreDialog = nil
	end
end

local function Hook()
	if hooked then return end
	RestoreCrashedCVars()
	local other = Installed()
	local hasDirect = DirectModules() ~= nil
	if not (other or hasDirect) then return end
	hooked = true
	Told()
	if other then
		other:RegisterCallback("CLIP_QUEUED", Queued)
		other:RegisterCallback("CLIP_STARTED", function(clip)
			ObserveStart(clip)
			if not Joined() or UsingDirect() then
				Tell()
				return
			end
			Take()
			Started(clip)
		end)
		other:RegisterCallback("CLIP_STOPPED", Stopped)
		other:RegisterCallback("CLIP_DROPPED", Dropped)
		other:RegisterCallback("AUDIO_CHANGED", function()
			if Joined() then Take() end
			Tell()
		end)
		for _, ev in ipairs({ "QUEUE_EMPTY", "PART_SWITCHED", "CONTRIBUTE_SETTINGS_CHANGED",
			"REPORT_SETTINGS_CHANGED", "VOICE_PACKS_LOADED" }) do
			other:RegisterCallback(ev, function()
				if ev == "VOICE_PACKS_LOADED" and UsingDirect() then
					local wasSpeaking = IsActivelySpeaking(other)
					SilenceSpoken(true)
					if directPage.kind and not direct.speaking then
						DirectSyncOpen(wasSpeaking or direct.line == nil)
					end
				end
				Tell()
			end)
		end
	end
	local pages = CreateFrame("Frame")
	for _, event in ipairs(PAGES) do pages:RegisterEvent(event) end
	pages:SetScript("OnEvent", function() pageAt = GetTime() end)
	Stand()
	Take()
	if UsingDirect() then SilenceSpoken(true) else SilenceSpoken(false) end
	Tuck()
	Home()
end

Shy:On("SHY_LOGIN", Hook)
Shy:On("SHY_HUD_LAYOUT", Home)
Shy:On("SHY_IMMERSION", function(what)
	if what == "turnIn" then Veil() end
	if V.stand then HUD.Update(V.stand) end
end)
Shy:On("SHY_HUD_MOVED", function(box)
	if box ~= V.stand then
		Home()
		return
	end
	for frame in pairs(held) do Hold(frame) end
end)
