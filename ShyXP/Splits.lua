-- How long each level took, compared with another character's times.
--
-- A character's record is called a run, and is kept in T.db.runs by GUID:
--   { name, class, realm, levels = { [level] = { t, x, q, k, d, whole } } }
--     t      seconds played          x      XP gained
--     q, k   XP from quests and from kills
--     d      deaths                  whole  recorded from the start of the level, so `t` can be compared

local ADDON, ns = ...
local T, S = ns.T, ns.Stats
local UI = Shy.UI
local C = UI.colors

local Splits = {}
ns.Splits = Splits

local SHOWN = 5             -- finished levels on the hover card

local run                    -- this character's
local mine                   -- this character's GUID
local lastXP, lastMax, lastLevel

-- Creates the level's entry if it's missing.
local function Level(n)
	local levels = run.levels
	local at = levels[n]
	if not at then
		at = { t = 0, x = 0, q = 0, k = 0, d = 0 }
		levels[n] = at
	end
	return at
end

-- Seconds a finished level took. nil if it's unfinished or wasn't recorded from its start.
local function Took(record, n)
	local at, after = record.levels[n], record.levels[n + 1]
	if not at or not after or not at.whole then return nil end
	return at.t
end

-- Seconds that levels `from` to `n` took together. nil if any of them is missing.
local function Through(record, n, from)
	local sum = 0
	for level = from, n do
		local took = Took(record, level)
		if not took then return nil end
		sum = sum + took
	end
	return sum
end

-- Other characters' runs as { guid, record, top }, highest first. `top` is the last level that can be compared.
function Splits.Others()
	local out = {}
	for guid, record in pairs(T.db.runs) do
		if guid ~= mine and type(record) == "table" and record.levels then
			local top = 0
			for n in pairs(record.levels) do
				if Took(record, n) and n > top then top = n end
			end
			if top > 0 then out[#out + 1] = { guid = guid, record = record, top = top } end
		end
	end
	table.sort(out, function(a, b)
		if a.top ~= b.top then return a.top > b.top end
		return (a.record.name or "") < (b.record.name or "")
	end)
	return out
end

-- The run to compare with: the one you picked, or else the highest. nil for none.
function Splits.Against()
	local pick = T.db.compare
	if pick == "off" then return nil end
	local others = Splits.Others()
	for _, other in ipairs(others) do
		if other.guid == pick then return other.record end
	end
	return others[1] and others[1].record or nil
end

local function Short(seconds)
	return S.Duration(math.abs(seconds))
end

-- " · 4m faster than Brianna" for a finished level, or "".
function Splits.Versus(n)
	if not run then return "" end
	-- Not Took(run, n): it needs the next level's entry, which doesn't exist yet during PLAYER_LEVEL_UP.
	local other, at = Splits.Against(), run.levels[n]
	local took = at and at.whole and at.t
	local theirs = other and Took(other, n)
	if not took or not theirs then return "" end
	local gap = theirs - took
	if math.abs(gap) < 60 then return (" \194\183 as fast as %s"):format(other.name or "?") end
	return (" \194\183 %s %s than %s"):format(Short(gap), gap > 0 and "faster" or "slower", other.name or "?")
end

-- The shares of a level's XP that came from quests, kills and everything else, adding up to 1.
function Splits.Sources(n)
	local at = run and run.levels[n]
	if not at or at.x <= 0 then return nil end
	local q, k = math.min(at.q, at.x), math.min(at.k, at.x)
	if q + k > at.x then k = at.x - q end
	return q / at.x, k / at.x, (at.x - q - k) / at.x
end

local function Percent(share)
	return math.floor(share * 100 + 0.5) .. "%"
end

-- "quests 62% · kills 31% · other 7%"
function Splits.SourceText(n)
	local q, k, o = Splits.Sources(n)
	if not q then return nil end
	local parts = {}
	if q > 0 then parts[#parts + 1] = "quests " .. Percent(q) end
	if k > 0 then parts[#parts + 1] = "kills " .. Percent(k) end
	if o >= 0.05 then parts[#parts + 1] = "other " .. Percent(o) end
	return table.concat(parts, " \194\183 ")
end

-- A colored "-4m" (faster) or "+6m" (slower). "" for under a minute.
local function Gap(mineTook, theirs)
	if not mineTook or not theirs then return "" end
	local gap = mineTook - theirs
	if math.abs(gap) < 60 then return "" end
	return "  " .. Shy.Theme.Wrap(gap < 0 and C.good or C.bad, (gap < 0 and "-" or "+") .. Short(gap))
end

-- Rows for the hover card, and the name of the character compared with: the last SHOWN finished levels, then a total
-- over the levels both runs have. nil if there are none.
function Splits.Rows()
	if not run then return nil end
	local _, _, level = S.Progress()
	local other = Splits.Against()
	local rows = {}
	local first
	for n = level - 1, math.max(1, level - SHOWN), -1 do
		local took = Took(run, n)
		if took then
			first = n
			local theirs = other and Took(other, n)
			rows[#rows + 1] = { text = ("Level %d"):format(n), right = S.Duration(took) .. Gap(took, theirs), color = C.dim, rightColor = C.text }
		end
	end
	if other and first then
		local from = first
		for n = first - 1, 1, -1 do
			if Took(run, n) and Took(other, n) then from = n else break end
		end
		local ours, theirs = Through(run, level - 1, from), Through(other, level - 1, from)
		if ours and theirs then
			rows[#rows + 1] = { text = ("Levels %d to %d"):format(from, level - 1), right = S.Duration(ours) .. Gap(ours, theirs),
				color = C.dim, rightColor = C.text }
		end
	end
	if #rows == 0 then return nil end
	return rows, other and other.name
end

-- Every level as text, for /shy xp splits. A * marks a level that's unfinished or wasn't recorded from its start.
function Splits.Report()
	if not run then return "No levels recorded yet." end
	ns.CountTime()
	local other = Splits.Against()
	local lines = { ("%s's levels%s"):format(run.name or "?", other and (", against " .. (other.name or "?")) or "") }
	local levels = {}
	for n in pairs(run.levels) do levels[#levels + 1] = n end
	table.sort(levels)
	for _, n in ipairs(levels) do
		local at, took = run.levels[n], Took(run, n)
		local theirs = other and Took(other, n)
		lines[#lines + 1] = ("%2d  %-8s %-10s %s  deaths %d%s"):format(n, took and S.Duration(took) or (S.Duration(at.t) .. "*"),
			theirs and ("vs " .. S.Duration(theirs)) or "", Splits.SourceText(n) or "", at.d,
			at.whole and "" or "  (started partway in)")
	end
	return table.concat(lines, "\n")
end

local function OnXP()
	local cur, max, level = S.Progress()
	if lastXP and level >= lastLevel then
		if level > lastLevel then
			Level(lastLevel).x = Level(lastLevel).x + math.max(0, lastMax - lastXP)
			Level(level).whole = true
			Level(level).x = Level(level).x + cur
		else
			Level(level).x = Level(level).x + math.max(0, cur - lastXP)
		end
	end
	lastXP, lastMax, lastLevel = cur, max, level
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, a, b)
	if not run then return end
	ns.CountTime()
	local _, _, level = S.Progress()
	if event == "PLAYER_XP_UPDATE" then
		OnXP()
	elseif event == "QUEST_TURNED_IN" then
		Level(level).q = Level(level).q + (b or 0)
	elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
		local xp = S.KillXP(a)
		if xp then Level(level).k = Level(level).k + xp end
	elseif event == "PLAYER_DEAD" then
		Level(level).d = Level(level).d + 1
	end
end)

function Splits.Start()
	local guid = UnitGUID("player")
	if guid == nil or issecretvalue(guid) then return end
	mine = guid
	run = T.db.runs[guid] or { levels = {} }
	T.db.runs[guid] = run
	local _, class = UnitClass("player")
	run.name, run.class, run.realm = UnitName("player"), class, Shy.Realm() or run.realm
	lastXP, lastMax, lastLevel = S.Progress()
	-- With no record of this level yet, it only counts as whole if you have no XP in it.
	if not run.levels[lastLevel] then Level(lastLevel).whole = lastXP == 0 or nil end
	for _, event in ipairs({ "PLAYER_XP_UPDATE", "QUEST_TURNED_IN", "CHAT_MSG_COMBAT_XP_GAIN", "PLAYER_DEAD" }) do
		events:RegisterEvent(event)
	end
end

-- Called by ns.CountTime. Uses lastLevel, not your level now, so time before a level-up counts for the old level.
function Splits.Count(seconds)
	if not (mine and lastLevel and S.Active()) then return end
	Level(lastLevel).t = Level(lastLevel).t + seconds
end
