-- What a character at the top level still climbs, beside a faction's standing: your PvP rank and your Legacy
-- track. Each is told to Rep.lua as a kind, so the bars, the stats window, the hover and the menu read all
-- three the same way: how far through this step, the pace, the time to the next, what the next one gives.
--
-- A kind's data is shaped as the game's own faction data is (factionID, name, reaction, currentStanding and
-- the two thresholds), with a step as its "reaction": the rank you hold, the Legacy points you have.
--
--   ns.Tracks.Open(kind)   a kind's menu row's own click: where the game's button can't be pressed (a kind's
--                          secure, Shy.GameClick), it says the window opens once the fight is over

local ADDON, ns = ...
local S = ns.Stats
local Rep = ns.Rep
local UI = Shy.UI
local C = UI.colors

local Tracks = {}
ns.Tracks = Tracks

local RANK_FACTION = 2800   -- the faction the game's rank window reads
local LEGACY_FACTION = Constants.LegacyConsts.LEGACY_REWARD_TRACK_FACTION_ID
local HONOR = Constants.CurrencyConsts.HONOR_CURRENCY_ID
local FRESH = 2             -- seconds a reading is kept with no news of a change
local SOON = 7 * 86400      -- a season's end is said in gold from here

local function Plain(v)
	if issecretvalue(v) then return nil end
	return v
end

local function Total(faction, level)
	return Plain(C_MajorFactions.GetTotalReputationForRenownLevel(faction, level)) or 0
end

-- One reading kept: read again on news of a change, or once it is FRESH seconds old.
local function Kept(read)
	local box = { data = {}, at = -FRESH }
	local function Data()
		local now = GetTime()
		if box.stale or now - box.at >= FRESH then
			box.stale, box.at = false, now
			box.has = read(box.data) == true
		end
		return box.has and box.data or nil
	end
	local function Stale() box.stale = true end
	return Data, Stale
end

-- The first rewards past `level`, and the step that gives them.
local function NextReward(faction, level, top)
	for step = level + 1, top do
		local rewards = C_MajorFactions.GetRenownRewardsForLevel(faction, step)
		if type(rewards) == "table" and not issecretvalue(rewards) and #rewards > 0 then
			local name = Plain(rewards[1].name)
			if type(name) == "string" and name ~= "" then return name, step, #rewards end
		end
	end
end

---------------------------------------------------------------------------
-- PvP rank
---------------------------------------------------------------------------

local function RankTitle(rank)
	if not rank or rank <= 0 then return PVP_RANK_0_NAME end
	local side = UnitFactionGroup("player") == "Alliance" and 1 or 0
	return GetText("PVP_RANK_" .. (Enum.PvPRanks.Rank_1 + rank - 1) .. "_" .. side, UnitSex("player")) or PVP_RANK_NUMBER:format(rank)
end

local RankData, RankStale = Kept(function(d)
	local info = C_MajorFactions.GetMajorFactionProgressionInfo(RANK_FACTION)
	if type(info) ~= "table" or issecretvalue(info) then return false end
	local rank, earned, need = Plain(info.renownLevel), Plain(info.renownReputationEarned), Plain(info.renownLevelThreshold)
	if not rank or not earned then return false end
	local top = Plain(info.maxLevel) or rank
	local week = Plain(info.currentWeekProgressiveMaxLevel) or 0
	local floor = Total(RANK_FACTION, rank)
	d.factionID, d.reaction, d.top, d.week = RANK_FACTION, rank, top, week
	d.name = rank > 0 and PVP_RANK_NUMBER:format(rank) or "PvP rank"
	d.currentStanding, d.currentReactionThreshold = floor + earned, floor
	d.nextReactionThreshold = floor + ((rank < top and need and need > 0) and need or 0)
	d.weekTotal = week > 0 and Total(RANK_FACTION, week) or 0
	return true
end)

local sides = {}
local function SideColor()
	local side = UnitFactionGroup("player") == "Alliance" and 1 or 0
	if not sides[side] then
		local c = PLAYER_FACTION_COLORS[side]
		sides[side] = { c.r, c.g, c.b }
	end
	return sides[side]
end

-- What the hover adds for your rank: the next reward, how much this week still lets you earn, the season's
-- end and the honor you hold against its cap.
local function RankRows(data)
	local rows = {}
	local reward, at, count = NextReward(RANK_FACTION, data.reaction, data.top)
	if reward then
		rows[#rows + 1] = { "Next reward", reward .. (count > 1 and (" +" .. (count - 1)) or ""), C.text }
		rows[#rows + 1] = { under = ("At %s, %s"):format(PVP_RANK_NUMBER:format(at), RankTitle(at)) }
	end
	if data.week > 0 then
		local left = data.weekTotal - data.currentStanding
		if data.reaction >= data.week or left <= 0 then
			rows[#rows + 1] = { "This week", "As far as it goes", C.alert }
		else
			rows[#rows + 1] = { "Left this week", S.Number(left), C.text }
			rows[#rows + 1] = { under = "Up to " .. RankTitle(data.week) }
		end
	end
	local ends = Plain(C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd())
	if ends and ends > 0 then rows[#rows + 1] = { "Season ends in", S.Duration(ends), ends < SOON and C.alert or C.text } end
	local honor = C_CurrencyInfo.GetCurrencyInfo(HONOR)
	local held, most = honor and Plain(honor.quantity), honor and Plain(honor.maxQuantity)
	if held and held > 0 then
		local full = most and most > 0 and held >= most * 0.9
		rows[#rows + 1] = { HONOR_POINTS, (most and most > 0) and (S.Number(held) .. " of " .. S.Number(most)) or S.Number(held),
			full and C.alert or C.text }
	end
	return rows
end

Rep.AddKind({
	id = "rank", title = "PvP rank",
	open = "Open your character window", secure = "character", Open = function() Tracks.Open("rank") end,
	events = { "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" },
	words = { per = "Rank points per hour", amount = "Rank points", steps = "Ranks", as = "As %s", gains = "Gains",
		tiles = { count = "Gains", time = "This rank" } },
	Data = RankData, Stale = RankStale,
	Started = function()
		local data = RankData()
		return data ~= nil and data.currentStanding > 0
	end,
	Standing = function(rank) return RankTitle(rank), SideColor() end,
	Next = function(rank)
		local data = RankData()
		if not data or rank >= data.top then return nil end
		return RankTitle(rank + 1)
	end,
	Rows = RankRows,
})

---------------------------------------------------------------------------
-- Legacy
---------------------------------------------------------------------------

local function Points(n)
	return n == 1 and "1 point" or (n .. " points")
end

local LegacyData, LegacyStale = Kept(function(d)
	local info = C_MajorFactions.GetMajorFactionData(LEGACY_FACTION)
	if type(info) ~= "table" or issecretvalue(info) then return false end
	local level, earned, need = Plain(info.renownLevel), Plain(info.renownReputationEarned), Plain(info.renownLevelThreshold)
	if not level or not earned or Plain(info.isUnlocked) == false then return false end
	local top = Plain(info.maxLevel) or level
	local floor = Total(LEGACY_FACTION, level)
	d.factionID, d.reaction, d.top = LEGACY_FACTION, level, top
	d.name = LEGACY_BUTTON
	d.currentStanding, d.currentReactionThreshold = floor + earned, floor
	d.nextReactionThreshold = floor + ((level < top and need and need > 0) and need or 0)
	return true
end)

local function LegacyRows(data)
	local rows = {}
	local reward, at, count = NextReward(LEGACY_FACTION, data.reaction, data.top)
	if reward then
		rows[#rows + 1] = { "Next reward", reward .. (count > 1 and (" +" .. (count - 1)) or ""), C.text }
		rows[#rows + 1] = { under = ("At %s, %s to go"):format(Points(at), Points(at - data.reaction)) }
	end
	if data.top > data.reaction then rows[#rows + 1] = { "The whole track", Points(data.top), C.text } end
	return rows
end

Rep.AddKind({
	id = "legacy", title = LEGACY_BUTTON,
	open = "Open your Legacy", secure = "legacy", Open = function() Tracks.Open("legacy") end,
	events = {},
	words = { per = "Progress per hour", amount = "Progress", steps = "Points", as = "At %s", gains = "Gains",
		tiles = { count = "Gains", time = "Since last point" } },
	Data = LegacyData, Stale = LegacyStale,
	Started = function()
		local data = LegacyData()
		return data ~= nil and data.currentStanding > 0
	end,
	Standing = function(level) return Points(level), C.hot end,
	Next = function(level)
		local data = LegacyData()
		if not data or level >= data.top then return nil end
		return Points(level + 1)
	end,
	Rows = LegacyRows,
})

-- The game's own window for a kind: the character window (your rank is one of its tabs), your Legacy. The menu's
-- row presses the game's own button for it (a kind's secure, Shy.GameClick): opened from our code, the character
-- window reads your health as ours and throws. Turning it to the rank tab from here would leave its fields written
-- by us, so it opens on its first page. The row's own click comes only where the button can't be pressed: a fight.
function Tracks.Open()
	if InCombatLockdown() then ns.T:Print("that opens once the fight is over.") end
end
