-- The reputation you track: your progress through its standing, your pace, and a record of past standings.
--
-- What's tracked is either the faction the game is watching, or a "kind": something else with levels, like your PvP
-- rank (Tracks.lua). A kind's data has the same fields as the game's faction data, with `reaction` as its level, so
-- the functions here work for both.
--
-- In the stats window, reputation takes XP's place. In the other two places it has a bar beside XP. At max level it's
-- all there is. If nothing is tracked then, your best reputation below Exalted is, until you gain another one (Guess).
--
-- Rep.AddKind(kind):
--   id, title, words            words: this kind's labels for the stats and the hover card
--   Data() -> data              nil while it can't be read
--   Stale()                     marks the data out of date
--   Started() -> boolean        you've earned something in it
--   Standing(reaction) -> name, color          Next(reaction) -> the next level's name, nil at the top
--   Rows(data) -> rows          extra rows for the hover card
--   events                      game events that change it, besides UPDATE_FACTION
--   open, secure, Open()        the menu row that opens its window (see the end of Tracks.lua)
--
-- Saved in ns.char, per character:
--   track      "rep": the stats window shows reputation, not XP
--   kind       id of the tracked kind. nil: the game's watched faction
--   followed   the faction or kind that was picked for you
--   guess      id of the faction Guess picked, while nothing else has been. false: don't guess again
--   stopped    you turned tracking off, so nothing is picked for you
--   reps       records by faction or kind (see Record)

local ADDON, ns = ...
local T, S = ns.T, ns.Stats
local UI = Shy.UI
local C = UI.colors

local Rep = {}
ns.Rep = Rep

local PACE_LEAST = 120          -- seconds of tracking before there's a pace
local gains = S.Window()
local last = {}                 -- the last reading: id, standing, reaction
local since = GetTime()         -- when tracking started
local gained = 0                -- reputation gained since then
local seen = {}                 -- standings by faction or kind id, to find what the next gain is with
local mode                      -- what Tell last announced
local started = false           -- Rep.Start has run

local function Char() return ns.char or {} end

Rep.kinds, Rep.order = {}, {}

function Rep.AddKind(kind)
	Rep.kinds[kind.id] = kind
	Rep.order[#Rep.order + 1] = kind
end

-- The game's watched faction. Cached for the frame, because the game returns a new table each time. Call Unread after a
-- change.
local watching = {}
local function Faction()
	local now = GetTime()
	if watching.at ~= now then
		local data = C_Reputation.GetWatchedFactionData()
		watching.at, watching.data = now, (data and data.factionID ~= 0) and data or nil
	end
	return watching.data
end
local function Unread() watching.at = nil end

-- The tracked kind, or nil for a faction. At max level with nothing picked, it's the first one you've started, until
-- your next gain picks something.
function Rep.Kind()
	local char = Char()
	local kind = Rep.kinds[char.kind]
	if kind and kind.Data() then return kind end
	if char.stopped or not T.db.repAtTop or S.Active() or Faction() then return nil end
	for _, each in ipairs(Rep.order) do
		if each.Started() then return each end
	end
end

-- The data of what's tracked, or nil.
function Rep.Watched()
	local kind = Rep.Kind()
	if kind then return kind.Data() end
	return Faction()
end

function Rep.Title()
	local kind = Rep.Kind()
	if kind then return kind.title end
	local data = Faction()
	return data and data.name or nil
end

-- True if the bar shows reputation, not XP.
function Rep.On()
	if not Rep.Watched() then return false end
	if S.Active() then return ns.Place() == "box" and Char().track == "rep" end
	return T.db.repAtTop == true
end

-- A standing's name and color. `faction`: it's a faction's, even if a kind is tracked.
function Rep.Standing(reaction, faction)
	local kind = not faction and Rep.Kind()
	if kind then return kind.Standing(reaction) end
	local word = GetText("FACTION_STANDING_LABEL" .. reaction, UnitSex("player"))
	local color = reaction <= 3 and C.bad or reaction == 4 and C.alert or C.good
	return word, color
end

-- The next standing's name, or nil at the top.
function Rep.Next(reaction)
	local kind = Rep.Kind()
	if kind then return kind.Next(reaction) end
	if _G["FACTION_STANDING_LABEL" .. (reaction + 1)] == nil then return nil end
	return (Rep.Standing(reaction + 1))
end

-- Returns reputation into this standing, the standing's size, and the data. nil if nothing is tracked. The top standing
-- can have no size, and counts as full.
function Rep.Progress()
	local data = Rep.Watched()
	if not data then return nil end
	local span = data.nextReactionThreshold - data.currentReactionThreshold
	local into = data.currentStanding - data.currentReactionThreshold
	if span <= 0 then span, into = 1, 1 end
	return math.min(into, span), span, data
end

-- Reputation per hour. nil without a recent gain, and for the first PACE_LEAST seconds.
function Rep.Pace()
	local window = T.db.paceWindow * 60
	gains:Prune(GetTime() - window)
	local elapsed = math.min(GetTime() - since, window)
	if elapsed < PACE_LEAST or gains:Count() == 0 then return nil end
	return gains.sum / elapsed * 3600
end

function Rep.TimeToNext()
	local pace = Rep.Pace()
	local into, span, data = Rep.Progress()
	if not pace or pace <= 0 or not data or not Rep.Next(data.reaction) then return nil end
	return (span - into) / pace * 3600
end

-- Reputation gained since you logged in or started tracking it.
function Rep.Session()
	return gained
end

-- Fills `seen`. Factions under a collapsed header aren't included.
local function Look()
	wipe(seen)
	for _, kind in ipairs(Rep.order) do
		local data = kind.Data()
		if data then seen[kind.id] = data.currentStanding end
	end
	for index = 1, C_Reputation.GetNumFactions() do
		local data = C_Reputation.GetFactionDataByIndex(index)
		if data and data.factionID ~= 0 and (not data.isHeader or data.isHeaderWithRep) then
			seen[data.factionID] = data.currentStanding
		end
	end
end

-- True if the next gain should pick what to track.
local function Following()
	local char = Char()
	if not T.db.repAtTop or S.Active() or Rep.kinds[char.kind] or char.stopped then return false end
	local watched = Faction()
	return watched == nil or watched.factionID == char.guess
end

-- Tracks whatever went up since Look ran. Returns true if something did.
local function Follow()
	for index = 1, C_Reputation.GetNumFactions() do
		local data = C_Reputation.GetFactionDataByIndex(index)
		local before = data and seen[data.factionID]
		if before and data.currentStanding > before then
			C_Reputation.SetWatchedFactionByID(data.factionID)
			Unread()
			local char = Char()
			char.followed, char.guess = data.factionID, false
			return true
		end
	end
	for _, kind in ipairs(Rep.order) do
		local data, before = kind.Data(), seen[kind.id]
		if data and before and data.currentStanding > before then
			local char = Char()
			char.kind, char.followed, char.guess = kind.id, kind.id, false
			return true
		end
	end
	Look()
	return false
end

-- Updates the numbers, or the whole layout if what the bars show has changed.
local function Tell()
	local watched = Rep.Watched()
	local now = (S.Mode() or "none") .. (watched and ("+" .. watched.factionID) or "")
	if now ~= mode then
		mode = now
		ns.Refresh()
		Shy:Fire("SHY_XP_MODE")
	else
		ns.Soon()
	end
end

-- The saved record for a faction or kind, created if it's missing. While tracked, it counts:
--   reaction         the standing you're in
--   time             seconds in it
--   gains, gained    how many gains in it, and their total
--   whole            true if it was tracked from the standing's start
--   past             { time, whole } of earlier standings, by reaction
local function Record(id)
	local char = ns.char
	if not char or not id then return nil end
	char.reps = char.reps or {}
	local rec = char.reps[id]
	if not rec then
		rec = { past = {}, time = 0, gains = 0, gained = 0 }
		char.reps[id] = rec
	end
	return rec
end

-- Starts counting a new standing, and files the old one under `past` if you've just gone up from it.
local function Begin(rec, reaction, whole)
	if rec.reaction and rec.time > 0 and reaction == rec.reaction + 1 then
		rec.past[rec.reaction] = { rec.time, rec.whole == true }
	end
	rec.reaction, rec.time, rec.gains, rec.gained, rec.whole = reaction, 0, 0, 0, whole or nil
end

local recent = {}   -- the last RECENT gains, to average
local RECENT = 20

-- Reads what's tracked, and counts any change since the last reading.
local function Read()
	ns.CountTime()   -- first, so the time counts for the old standing
	local data = Rep.Watched()
	if not data then
		last.id = nil
	elseif data.factionID ~= last.id then
		last.id, last.standing, last.reaction = data.factionID, data.currentStanding, data.reaction
		gains:Clear()
		wipe(recent)
		since, gained = GetTime(), 0
		local rec = Record(data.factionID)
		if rec and rec.reaction ~= data.reaction then Begin(rec, data.reaction, false) end
	elseif data.currentStanding ~= last.standing then
		local delta = data.currentStanding - last.standing
		local rec = Record(data.factionID)
		if data.reaction ~= last.reaction and rec then Begin(rec, data.reaction, data.reaction > last.reaction) end
		if delta > 0 then
			gains:Add(delta)
			gained = gained + delta
			recent[#recent + 1] = delta
			if #recent > RECENT then table.remove(recent, 1) end
			-- On reaching a new standing, only the part of the gain past the threshold counts for it.
			local mine = data.reaction ~= last.reaction and (data.currentStanding - data.currentReactionThreshold) or delta
			if rec then rec.gains, rec.gained = rec.gains + 1, rec.gained + math.min(delta, mine) end
		end
		last.standing, last.reaction = data.currentStanding, data.reaction
	end
end

function Rep.Record()
	local data = Rep.Watched()
	return data and Record(data.factionID) or nil
end

-- The average gain: this session's recent ones, or else everything in this standing. nil before the first.
function Rep.Average()
	if #recent > 0 then
		local total = 0
		for _, amount in ipairs(recent) do total = total + amount end
		return total / #recent
	end
	local rec = Rep.Record()
	if rec and rec.gains > 0 then return rec.gained / rec.gains end
end

-- Average gains (kills or quests) left to the next standing, or nil.
function Rep.GainsToNext()
	local average = Rep.Average()
	local into, span, data = Rep.Progress()
	if not average or average <= 0 or not data or not Rep.Next(data.reaction) then return nil end
	return math.ceil((span - into) / average)
end

-- Quests in your log that give reputation with the tracked faction: how many are ready to turn in, and how many in all.
-- The game doesn't say how much they give.
local quests = { stale = true, ready = 0, all = 0 }
function Rep.Quests()
	local data = Rep.Watched()
	if not data or Rep.Kind() then return 0, 0 end
	if quests.stale or quests.id ~= data.factionID then
		quests.stale, quests.id, quests.ready, quests.all = false, data.factionID, 0, 0
		for i = 1, C_QuestLog.GetNumQuestLogEntries() do
			local info = C_QuestLog.GetInfo(i)
			local id = info and not info.isHeader and not info.isHidden and info.questID
			if id and not C_QuestLog.IsFailed(id) and C_QuestLog.DoesQuestAwardReputationWithFaction(id, data.factionID) then
				quests.all = quests.all + 1
				if C_QuestLog.IsComplete(id) or C_QuestLog.ReadyForTurnIn(id) then quests.ready = quests.ready + 1 end
			end
		end
	end
	return quests.ready, quests.all
end

-- Earlier standings, lowest first: { reaction, time, whole }.
function Rep.Splits()
	local rec = Rep.Record()
	local list = {}
	if not rec then return list end
	for reaction, entry in pairs(rec.past) do list[#list + 1] = { reaction = reaction, time = entry[1], whole = entry[2] } end
	table.sort(list, function(a, b) return a.reaction < b.reaction end)
	return list
end

local reading = false   -- ignore UPDATE_FACTION, because we're causing it
local Guess             -- defined after Factions
local events = CreateFrame("Frame")
local function Changed()
	if reading then return end
	reading = true
	Guess()
	if Following() then Follow() end
	Read()
	reading = false
	Tell()
end

-- True if XP and reputation share one bar.
local function Swaps()
	return ns.Place() == "box" and S.Active()
end

-- Picks what to track: a faction's or kind's id, false for nothing, or nil to show XP and leave the faction watched.
function Rep.Track(id)
	local char = Char()
	Unread()
	if Rep.kinds[id] then
		char.track = Swaps() and "rep" or nil
		char.stopped, char.followed, char.guess = nil, nil, false
		char.kind = id
	elseif id then
		char.track = Swaps() and "rep" or nil
		char.stopped, char.followed, char.kind, char.guess = nil, nil, nil, false
		C_Reputation.SetWatchedFactionByID(id)
	elseif id == false then
		-- Dropping a kind leaves the game's watched faction alone.
		local kind = Rep.Kind()
		char.track = nil
		char.stopped, char.followed, char.kind = true, nil, nil
		if not kind then C_Reputation.SetWatchedFactionByIndex(0) end
	else
		char.track = nil
	end
	Unread()
	Changed()
end

-- Turns tracking at max level on or off. Turning it off also stops watching a faction that was picked for you.
function Rep.SetAtTop(on)
	local char = Char()
	T.db.repAtTop = on and true or false
	local watched = Faction()
	if not on and char.followed and char.followed == char.kind then
		char.kind = nil
	elseif not on and char.followed and watched and watched.factionID == char.followed then
		C_Reputation.SetWatchedFactionByIndex(0)
		Unread()
	end
	char.stopped = nil
	if not on then char.followed = nil end
	-- Guess again, but keep the id of a faction it picked that is still watched.
	if not on or not char.guess then char.guess = nil end
	if Following() then Look() end
	if ns.Refresh then ns.Refresh() end
	Changed()
end

-- All factions, grouped by header. The game leaves out factions under a collapsed header, so those are expanded to read
-- them, then collapsed again.
local function Factions()
	local groups, group, opened = {}, nil, {}
	local index = 1
	while index <= C_Reputation.GetNumFactions() do
		local data = C_Reputation.GetFactionDataByIndex(index)
		if data and data.isHeader and data.isCollapsed then
			opened[#opened + 1] = data.name
			C_Reputation.ExpandFactionHeader(index)
			data = C_Reputation.GetFactionDataByIndex(index)
		end
		if data then
			if data.isHeader and not data.isChild then
				group = { name = data.name, list = {} }
				groups[#groups + 1] = group
			end
			if (not data.isHeader or data.isHeaderWithRep) and data.factionID ~= 0 then
				if not group then
					group = { name = REPUTATION, list = {} }
					groups[#groups + 1] = group
				end
				group.list[#group.list + 1] = { id = data.factionID, name = data.name, reaction = data.reaction,
					standing = data.currentStanding }
			end
		end
		index = index + 1
	end
	for k = #opened, 1, -1 do
		for i = 1, C_Reputation.GetNumFactions() do
			local data = C_Reputation.GetFactionDataByIndex(i)
			if data and data.isHeader and data.name == opened[k] then
				C_Reputation.CollapseFactionHeader(i)
				break
			end
		end
	end
	return groups
end

-- With no XP and no tracked reputation, the game hides the bar and moves the action bars into its place. So at max level
-- one is picked right away: the highest standing below Exalted, or the first faction if all are Exalted.
-- It's the game's watched faction that is set, because the game's bars can only show that one.
-- Showing the bar moves protected frames, so this waits until combat ends.
local held = false    -- the game has returned the picked faction as watched. It may not do so right away.
local asked = false   -- a faction was picked, or picked again, this session
function Guess()
	local char = Char()
	local watched = Faction()
	if char.guess and watched and watched.factionID == char.guess then
		held = true
	elseif char.guess and (watched or held) then
		char.guess, held = false, false   -- you watch another one, or none
	end
	if watched or char.guess == false or (char.guess and asked) or not Following() then return end
	if Rep.Kind() and not ns.OnGameBars() then return end
	if InCombatLockdown() then
		events:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	asked = true
	if char.guess then   -- picked in an earlier session, and not watched now
		C_Reputation.SetWatchedFactionByID(char.guess)
		Unread()
		return
	end
	local best, first
	for _, group in ipairs(Factions()) do
		for _, faction in ipairs(group.list) do
			first = first or faction
			if faction.reaction < MAX_REPUTATION_REACTION and (not best or faction.standing > best.standing) then best = faction end
		end
	end
	best = best or first
	if not best then return end   -- not loaded yet. UPDATE_FACTION follows
	C_Reputation.SetWatchedFactionByID(best.id)
	Unread()
	char.guess, char.followed, held = best.id, best.id, false
	Look()
end

function Rep.Tracked()
	return Rep.On() and Rep.Title() or "Experience"
end

-- Fills a menu with everything you can track. `inside`: it's a submenu, so it needs no title.
function Rep.Menu(root, inside)
	reading = true
	local groups = Factions()
	reading = false
	local watched = Rep.Watched()
	local swaps = Swaps()
	if not inside then root:CreateTitle("Track"):SetValue(Rep.Tracked) end
	if swaps then
		root:CreateRadio("Experience", function() return not Rep.On() end, function() Rep.Track(nil) end)
	end
	-- Clicking what's already tracked stops tracking it.
	local function Pick(id, picked)
		if not picked() then
			Rep.Track(id)
		elseif Swaps() then
			Rep.Track(nil)
		else
			Rep.Track(false)
		end
	end
	for _, kind in ipairs(Rep.order) do
		local data = kind.Data()
		if data then
			local function Picked() return (not Swaps() or Rep.On()) and Rep.Kind() == kind end
			local entry = root:CreateRadio(kind.title, Picked, function() Pick(kind.id, Picked) end)
			entry:SetDetail((kind.Standing(data.reaction)))
		end
	end
	for _, group in ipairs(groups) do
		if #group.list > 0 then
			local sub = root:CreateButton(group.name)
			for _, faction in ipairs(group.list) do
				local id = faction.id
				local function Picked()
					local now = Rep.Watched()
					return (not Swaps() or Rep.On()) and Rep.Kind() == nil and now ~= nil and now.factionID == id
				end
				local entry = sub:CreateRadio(faction.name, Picked, function() Pick(id, Picked) end)
				entry:SetDetail((Rep.Standing(faction.reaction, true)))
			end
		end
	end
	local kind = Rep.Kind()
	-- No row to open the game's window if the button it presses doesn't exist.
	local attrs = kind and kind.secure and Shy.GameClick and Shy.GameClick.Attrs(kind.secure)
	local open = kind ~= nil and kind.open ~= nil and (not swaps or Rep.On()) and (attrs or not kind.secure)
	if open or (watched and not swaps) then root:CreateDivider() end
	if open then
		local row = root:CreateButton(kind.open, kind.Open)
		if attrs and row and row.SetSecure then row:SetSecure(attrs) end
	end
	if watched and not swaps then
		root:CreateButton("Stop tracking", function() Rep.Track(false) end):SetDetail(Rep.Title() or watched.name)
	end
end

events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then events:UnregisterEvent(event) end   -- registered by Guess
	if event ~= "QUEST_LOG_UPDATE" then Unread() end
	if event == "QUEST_LOG_UPDATE" then
		quests.stale = true
	elseif event == "PLAYER_LEVEL_UP" then
		-- A frame later, because UnitLevel can still return the old level here.
		C_Timer.After(0, function()
			if Following() then Look() end
			Changed()
		end)
	else
		for _, kind in ipairs(Rep.order) do kind.Stale() end
		Changed()
	end
end)

function Rep.Start()
	reading = true
	Guess()
	reading = false
	local watched = Rep.Watched()
	mode = (S.Mode() or "none") .. (watched and ("+" .. watched.factionID) or "")
	Read()
	if Following() then Look() end
	events:RegisterEvent("UPDATE_FACTION")
	events:RegisterEvent("PLAYER_LEVEL_UP")
	events:RegisterEvent("QUEST_LOG_UPDATE")
	for _, kind in ipairs(Rep.order) do
		for _, event in ipairs(kind.events or {}) do events:RegisterEvent(event) end
	end
	started = true
end

-- Going back to the game's UI: stops watching a faction that was picked for you.
if Shy.Leave then
	Shy.Leave.Part({ id = "reputation", order = 33, title = Shy.Leave.OPTIONS,
		has = function()
			local watched = Faction()
			return started and watched ~= nil and watched.factionID == Char().followed
		end,
		back = function()
			events:UnregisterAllEvents()
			local char = Char()
			char.followed, char.guess = nil, nil
			C_Reputation.SetWatchedFactionByIndex(0)
			Unread()
		end })
end

-- Called by ns.CountTime. Adds time to the record of the last reading.
function Rep.Count(seconds)
	if not started then return end
	local rec = last.id and Record(last.id)
	if rec then rec.time = rec.time + seconds end
end

-- Seconds in this standing while tracked, or nil.
function Rep.Time()
	ns.CountTime()
	local rec = Rep.Record()
	return rec and rec.time
end
