-- Settings, and the leveling stats: XP per hour, time to level, quest XP, kills and rested XP.
--
-- The bars can be in one of three places (T.db.place):
--   "quest"   under your quests, drawn by ShyQuest
--   "under"   under the action bars: the game's bars (Bar.lua) or ours (Under.lua)
--   "box"     the stats window (Box.lua)
-- Read it with ns.Place(), which allows for ShyQuest being off.

local ADDON, ns = ...

-- Default colors of the quest bands: XP from quests ready to turn in, and from the whole log.
ns.BANDS = { quest = { 1, 0.78, 0.25 }, log = { 0.82, 0.46, 0.22 } }

local T = Shy:NewAddon(ADDON, {
	suffix = "XP",
	category = "leveling",
	icon = "Interface\\AddOns\\ShyXP\\Media\\ShyXP",
	smallIcon = "Interface\\AddOns\\ShyXP\\Media\\ShyXPSmall",
	savedVariables = "ShyXPDB",
	-- Which settings a setup code carries. `mine` never goes in one.
	share = { settings = "barStyle barText blizzText box bubbles levelSummary lines logColor paceWindow place questColor questOverlay repAtTop tooltip",
		mine = "compare" },
	-- The settings while the addon is off: the game's bars, untouched.
	rest = { place = "under", barStyle = "blizzard", blizzText = true, questOverlay = false, barText = "off", tooltip = false,
		levelSummary = false },
	keep = { runs = true, styleAuto = true },
	defaults = {
		runs = {},                         -- level times by character GUID (Splits.lua)
		compare = "auto",                  -- whose level times to compare with: auto (the highest) | off | a GUID
		barStyle = "auto",                 -- auto (see ns.Style) | shy (ours) | blizzard (the game's)
		place = "under",                   -- quest | under | box
		bubbles = true,
		blizzText = false,                 -- the game's "XP: 1234 / 5000" text, on the game's bar only
		questOverlay = true,
		questColor = ns.BANDS.quest,
		logColor = ns.BANDS.log,
		barText = "hover",                 -- hover | always | off
		tooltip = true,
		lines = { pace = true, eta = true, bubbles = true, quests = true, kills = true, rested = true, level = true, splits = true },
		paceWindow = 20,                   -- minutes
		levelSummary = true,
		repAtTop = true,                   -- show reputation at max level (Rep.lua)
		box = {
			style = "card",                -- card | compact
			hideInCombat = false,
			tiles = { eta = true, bubbles = true, pace = true, quests = true, log = true, kills = true, rested = true, level = true },
			repTiles = { eta = true, pace = true, count = true, session = true, quests = true, time = true },
		},
	},
})
ns.T = T

-- Old defaults, so ns.CarryOver can tell whether you changed any.
local FIRST_TILES = { eta = true, bubbles = false, pace = true, quests = true, log = false, kills = true, rested = false, level = false }

local S = {}
ns.Stats = S

-- A queue of gains, oldest first, with a running sum so that reading a rate creates no garbage. `head` to `tail` are
-- the gains that count. Those from `first` up to `head` are too old for paceWindow, but count again if you make it
-- longer.
local Window = {}
Window.__index = Window

local KEPT = 60 * 60   -- seconds gains are kept: the longest paceWindow in Options.lua

function S.Window()
	return setmetatable({ times = {}, amounts = {}, first = 1, head = 1, tail = 0, sum = 0 }, Window)
end

function Window:Add(amount)
	local tail = self.tail + 1
	self.tail, self.times[tail], self.amounts[tail] = tail, GetTime(), amount
	self.sum = self.sum + amount
end

-- Makes Count and sum cover the gains since `cutoff`.
function Window:Prune(cutoff)
	local times, amounts = self.times, self.amounts
	local first, head = self.first, self.head
	while head > first and times[head - 1] >= cutoff do
		head = head - 1
		self.sum = self.sum + amounts[head]
	end
	while head <= self.tail and times[head] < cutoff do
		self.sum = self.sum - amounts[head]
		head = head + 1
	end
	local oldest = GetTime() - KEPT
	while first < head and times[first] < oldest do
		times[first], amounts[first] = nil, nil
		first = first + 1
	end
	self.first, self.head = first, head
	if first > self.tail then self:Clear() end
end

function Window:Count()
	return self.tail - self.head + 1
end

function Window:Clear()
	wipe(self.times)
	wipe(self.amounts)
	self.first, self.head, self.tail, self.sum = 1, 1, 0, 0
end

local char                 -- ShyXPCharDB: this level's time, kills and quests, and Rep.lua's records
local gains = S.Window()
local kills = {}           -- XP of the last 10 kills
local lastXP, lastMax, lastLevel
local sessionStart = GetTime()
local questXP, questCount = 0, 0   -- quests ready to turn in
local logXP, logCount = 0, 0       -- the whole log, including those

function S.Duration(seconds)
	if not seconds or seconds ~= seconds or seconds == math.huge then return "?" end
	seconds = math.floor(seconds)
	if seconds < 60 then return "<1m" end
	local h, m = math.floor(seconds / 3600), math.floor(seconds % 3600 / 60)
	if h == 0 then return m .. "m" end
	if h >= 48 then return math.floor(h / 24) .. "d " .. h % 24 .. "h" end
	return h .. "h " .. m .. "m"
end

-- 950 -> "950", 12400 -> "12.4k", 1250000 -> "1.3m"
function S.Short(n)
	if n >= 1e6 then return ("%.1fm"):format(n / 1e6) end
	if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
	return S.Number(n)
end

function S.Count(n, word)
	return n .. " " .. word .. (n == 1 and "" or "s")
end

function S.Number(n)
	return BreakUpLargeNumbers(math.floor(n + 0.5))
end

function S.Active()
	return not GameRulesUtil.IsPlayerAtEffectiveMaxLevel() and not IsXPUserDisabled()
end

-- The place in use. "quest" needs ShyQuest, and falls back to "under".
function ns.Place()
	if T.db.place == "quest" and not Shy.addons.Quest then return "under" end
	return T.db.place
end

-- True if you moved or docked our bars (Under.lua) yourself.
local STRIP = { id = "shyxp-under" }
local function Placed()
	local saved = Shy.HUD.Entry(STRIP)
	return saved ~= nil and (saved.x ~= nil or saved.dockTo ~= nil)
end

-- The style in use, "shy" or "blizzard". Automatic is "shy" on a ShyDock layout, or when the look draws the action
-- bars on one slab with a rail for the XP bar (ShyCore's Slab.lua), because the game's bar can't be drawn in the rail.
function ns.Style()
	local style = T.db.barStyle
	if style == "auto" then
		if Shy.Console.Active() then return "shy" end
		local Housings = Shy.Housings
		local railed = Housings and Housings.SlabRailed and Housings.SlabRailed()
		return railed and not Placed() and "shy" or "blizzard"
	end
	return style
end

-- True when our style is drawn over the game's bars (Bar.lua) instead of in our frame (Under.lua). That's how it
-- works on the game's layouts, where the bottom of the screen has no room for ours, unless you placed ours yourself.
function ns.OverGame()
	if ns.Style() ~= "shy" or Shy.Console.GameLayout() ~= true then return false end
	return not Placed()
end

-- True when the game's bars are in use under the action bars, in either style.
function ns.OnGameBars()
	if ns.Place() ~= "under" then return false end
	return ns.OverGame() or (ns.Style() == "blizzard" and ns.GameFits())
end

function ns.Places()
	local list = {}
	if Shy.addons.Quest then list[#list + 1] = { value = "quest", text = "Under your quests" } end
	list[#list + 1] = { value = "under", text = "Under the action bars" }
	list[#list + 1] = { value = "box", text = "Stats window" }
	return list
end

function ns.SetPlace(place)
	T.db.place = place
	ns.Refresh()
end

-- What the bar shows: "rep" (a faction or other track, Rep.lua), "xp", or nil (max level and nothing tracked).
function S.Mode()
	if ns.Rep and ns.Rep.On() then return "rep" end
	if S.Active() then return "xp" end
	return nil
end

-- The last good reading. While zoning, the game can briefly report 0 max XP or level 0.
local lastGood = { 0, 1, 1 }

function S.Progress()
	local cur, max, level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
	if max <= 0 or level <= 0 then
		return lastGood[1], lastGood[2], lastGood[3]
	end
	lastGood[1], lastGood[2], lastGood[3] = cur, max, level
	return cur, max, level
end

-- XP per hour over the last paceWindow minutes. nil without a gain in it, and for a session's first two minutes.
function S.Pace()
	local window = T.db.paceWindow * 60
	gains:Prune(GetTime() - window)
	local elapsed = math.min(GetTime() - sessionStart, window)
	if elapsed < 120 or gains:Count() == 0 then return nil end
	return gains.sum / elapsed * 3600
end

function S.TimeToLevel()
	local pace = S.Pace()
	if not pace or pace <= 0 then return nil end
	local cur, max = S.Progress()
	return (max - cur) / pace * 3600
end

-- Bubbles left. There are 20 a level.
function S.Bubbles()
	local cur, max = S.Progress()
	return (max - cur) / max * 20
end

-- XP from quests ready to turn in, and how many there are.
function S.QuestXP()
	return questXP, questCount
end

-- The same for every quest in the log, ready or not.
function S.LogXP()
	return logXP, logCount
end

-- The bands' colors: quests ready to turn in, then the whole log.
function S.QuestColors()
	return T.db.questColor, T.db.logColor
end

-- Kills left, and the average XP of the recent ones. nil before your first kill.
function S.KillsToLevel()
	if #kills == 0 then return nil end
	local total = 0
	for _, xp in ipairs(kills) do total = total + xp end
	local average = total / #kills
	local cur, max = S.Progress()
	return math.ceil((max - cur) / average), average
end

-- Returns rested XP, its share of a level, and seconds until it's full (nil unless you're in an inn or city). You gain
-- 5% of a level every 8 hours, up to 1.5 levels. Well Rested raises both (Rest.lua).
function S.Rested()
	local rested = GetXPExhaustion() or 0
	local _, max = S.Progress()
	local rate, most = 0.05 / 8, 1.5
	if ns.Rest then rate, most = ns.Rest.Rules() end
	local full
	if IsResting() then
		local cap = max * most
		if rested < cap then full = (cap - rested) / (max * rate) * 3600 end
	end
	return rested, rested / max, full
end

-- Adds the time since the last call to this level's time, Rep.lua's and Splits.lua's. There's no timer: call it before
-- reading or resetting any of them.
local countedAt
function ns.CountTime()
	local now = GetTime()
	local seconds = countedAt and now - countedAt or 0
	countedAt = now
	if seconds <= 0 or not char or not char.time then return end
	if S.Active() then char.time = char.time + seconds end
	if ns.Rep and ns.Rep.Count then ns.Rep.Count(seconds) end
	if ns.Splits and ns.Splits.Count then ns.Splits.Count(seconds) end
end

-- Seconds, kills and quests on this level.
function S.ThisLevel()
	ns.CountTime()
	return char.time, char.kills, char.quests
end

function S.ResetLevel()
	char.level, char.time, char.kills, char.quests = select(3, S.Progress()), 0, 0, 0
end

-- "Level 23 at 64% · ~1h 12m to 24 · 3 quests ready (+2,350 XP)". Only the level if you can't gain XP.
function S.ShareText()
	if not S.Active() then return "Level " .. UnitLevel("player") end
	local cur, max, level = S.Progress()
	local parts = { ("Level %d at %d%%"):format(level, math.floor(cur / max * 100)) }
	local eta = S.TimeToLevel()
	if eta then parts[#parts + 1] = ("~%s to %d"):format(S.Duration(eta), level + 1) end
	local q, n = S.QuestXP()
	if n > 0 then parts[#parts + 1] = ("%d quest%s ready (+%s XP)"):format(n, n == 1 and "" or "s", S.Number(q)) end
	return table.concat(parts, " \194\183 ")
end

-- Skips failed quests and entries the log doesn't show.
local function ScanQuests()
	questXP, questCount, logXP, logCount = 0, 0, 0, 0
	for i = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		local id = info and not info.isHeader and not info.isHidden and not info.isTask and not info.isBounty and info.questID
		if id and not C_QuestLog.IsFailed(id) then
			local xp = GetQuestLogRewardXP(id) or 0
			logXP, logCount = logXP + xp, logCount + 1
			if C_QuestLog.IsComplete(id) or C_QuestLog.ReadyForTurnIn(id) then
				questXP, questCount = questXP + xp, questCount + 1
			end
		end
	end
end

-- Matches "Kobold Vermin dies, you gain 45 experience.", plus any rested or group bonus after it.
local KILL_PATTERN = "^" .. COMBATLOG_XPGAIN_FIRSTPERSON
	:gsub("%.$", "")
	:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
	:gsub("%%%%s", ".-")
	:gsub("%%%%d", "(%%d+)")

-- The XP in a kill's chat line. nil for any other line.
function S.KillXP(text)
	if type(text) ~= "string" or issecretvalue(text) then return nil end
	return tonumber(text:match(KILL_PATTERN))
end

local function OnXPUpdate()
	local cur, max, level = S.Progress()
	if lastXP then
		local gained = level > lastLevel and (lastMax - lastXP) + cur or cur - lastXP
		if gained > 0 then gains:Add(gained) end
	end
	lastXP, lastMax, lastLevel = cur, max, level
	ns.Soon()
end

-- QUEST_LOG_UPDATE fires several times for one change, so the log is read once, a frame later.
local scanning = false
local function QuestsChanged()
	if scanning then return end
	scanning = true
	C_Timer.After(0, function()
		scanning = false
		ScanQuests()
		ns.Update()
	end)
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
	-- First, so that time before a level-up counts for the old level.
	ns.CountTime()
	if event == "PLAYER_LOGOUT" then return end
	if event == "PLAYER_XP_UPDATE" or event == "UPDATE_EXHAUSTION" or event == "PLAYER_UPDATE_RESTING" then
		if event == "PLAYER_XP_UPDATE" then OnXPUpdate() else ns.Soon() end
	elseif event == "QUEST_LOG_UPDATE" then
		QuestsChanged()
	elseif event == "QUEST_TURNED_IN" then
		char.quests = char.quests + 1
	elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
		local xp = S.KillXP(...)
		if xp then
			char.kills = char.kills + 1
			table.insert(kills, xp)
			if #kills > 10 then table.remove(kills, 1) end
		end
	elseif event == "PLAYER_LEVEL_UP" then
		local newLevel = ...
		if T.db.levelSummary then
			local versus = ns.Splits and ns.Splits.Versus(newLevel - 1) or ""
			T:Print(("reached |cffffd200level %d|r. Level %d took %s \194\183 %s \194\183 %s%s"):format(
				newLevel, newLevel - 1, S.Duration(char.time), S.Count(char.kills, "kill"), S.Count(char.quests, "quest"), versus))
		end
		S.ResetLevel()
		char.level = newLevel
		wipe(kills)
		QuestsChanged()   -- quest XP depends on your level
	end
end)

-- Updates settings saved before `place` existed. Runs once: box.full marks it done. `fresh`: nothing was saved yet.
-- box.shown and hideWhenDocked are old settings that only this reads.
function ns.CarryOver(db, fresh)
	local box = db.box
	if box.full then return end
	if not fresh then
		if box.shown == false or db.hideWhenDocked == false then db.place = "under" end
		local untouched = true
		for key, was in pairs(FIRST_TILES) do
			if box.tiles[key] ~= was then untouched = false end
		end
		if untouched then
			for key in pairs(box.tiles) do box.tiles[key] = true end
		end
	end
	box.shown, db.hideWhenDocked = nil, nil
	box.full = true
end

function T:OnLoad()
	ShyXPCharDB = ShyXPCharDB or {}
	char = ShyXPCharDB
	ns.char = char
	ns.CarryOver(self.db, self.isNew)
	-- "blizzard" used to be the default, so nobody had picked it.
	self:Once("styleAuto", function(db) if db.barStyle == "blizzard" then db.barStyle = "auto" end end)
	-- Stats added since the settings were saved start on.
	local box = self.db.box
	box.repTiles = box.repTiles or {}
	for _, def in ipairs(ns.REP_TILES or {}) do
		if box.repTiles[def.key] == nil then box.repTiles[def.key] = true end
	end
end

function T:OnLogin()
	-- You leveled while the addon was off, so the saved counts are for an old level.
	if char.level ~= select(3, S.Progress()) or not char.time then S.ResetLevel() end
	lastXP, lastMax, lastLevel = S.Progress()
	ScanQuests()
	for _, event in ipairs({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_UPDATE_RESTING", "QUEST_LOG_UPDATE",
		"QUEST_TURNED_IN", "CHAT_MSG_COMBAT_XP_GAIN", "PLAYER_LEVEL_UP", "PLAYER_LOGOUT" }) do
		events:RegisterEvent(event)
	end
	ns.CountTime()   -- starts the clock
	if ns.Rep then ns.Rep.Start() end
	if ns.Rest then ns.Rest.Start() end
	ns.SetupBar()
	ns.SetupBox()
	-- ShyPanel's info bar can share our frame under the action bars.
	Shy:On("SHY_PANEL_PLACE", function() if not T.asleep then ns.Refresh() end end)
	if ns.Under then ns.Under.Start() end
	if ns.Splits then ns.Splits.Start() end
	-- An addon was turned off or on. When it's this one, Refresh gives the game its bars back.
	Shy:On("SHY_SLEPT", function(a) if a == T or not T.asleep then ns.Refresh() end end)
	Shy:On("SHY_JOINED", function() if not T.asleep then ns.Refresh() end end)
end

-- source: "xp" or "rep". nil: whichever the bar shows.
function ns.Share(source)
	local text = (source or S.Mode()) == "rep" and ns.BarText("rep") or S.ShareText()
	Shy.UI.ChatSay(text)
end

T:Command("share", "put your progress in the chat box", function() ns.Share() end)
T:Command("reset", "start this level's time, kills and quests over", function()
	S.ResetLevel()
	ns.Refresh()
	T:Print("this level's time, kills and quests start over.")
end)
T:Command("splits", "every level's time, against another character", function()
	if ns.Splits then Shy.UI.ShowCopyBox("ShyXP: levels", ns.Splits.Report()) end
end)
