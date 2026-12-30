-- Reads the player and the quest log, and works out which quests are available. The game doesn't list those, so they
-- come from the data's rules: level, faction, class, earlier quests, professions and reputation. A quest with a rule we
-- can't check isn't offered.

local ADDON, ns = ...
local T = ns.T
local D = ns.Data

local L = {}
ns.Log = L

L.entries = {}     -- by quest ID: { id, title, level, complete, failed, header = its zone's heading, goals,
                   --   ends, time = a timed quest's deadline by GetTime, and the seconds it allows }
L.order = {}       -- the same entries, in quest log order

local me = { level = 1, side = "", race = 0, raceTag = "/0/", class = 0, trivial = 0, maps = {} }
local NO_LINKS = {}
local MEAGRE = 0.4   -- a quest is outgrown when it pays less than this share of its XP (L.Share)
local starts = {}  -- map -> available quests there
local knownLevel, knownIds = -1, {}
local scanIds = {}

L.version = 0   -- goes up when the available quests may have changed
L.stamp = 0     -- goes up when a scan finds anything new in the quest log

-- The player

local function HasBit(mask, index)
	return math.floor(mask / 2 ^ (index - 1)) % 2 == 1
end

function L.ReadPlayer()
	me.level = UnitLevel("player")
	local faction = UnitFactionGroup("player")
	me.side = faction == "Alliance" and "A" or faction == "Horde" and "H" or ""
	local _, _, race = UnitRace("player")
	local _, _, class = UnitClass("player")
	me.race, me.class = race or 0, class or 0
	me.raceTag = "/" .. me.race .. "/"
	me.trivial = UnitQuestTrivialLevelRange("player") or 0
	-- me.maps holds each map's quests for this faction, race and class.
	local who = me.side .. ":" .. me.race .. ":" .. me.class
	if who ~= me.who then
		me.who = who
		wipe(me.maps)
	end
end

function L.Level() return me.level end
function L.Class() return me.class end
-- Your faction, race and class as one string, to key caches by.
function L.Who() return me.who end
function L.Side() return me.side end

-- A neutral NPC's side is "", and counts as friendly.
function L.Friendly(npc)
	return npc.side == "" or me.side == "" or npc.side:find(me.side, 1, true) ~= nil
end

-- The quest log

-- Each scan is compared with the one before, and functions added with L.OnProgress are called for what changed, as
-- fn(kind, entry, goal, index). kind is "progress" (a count went up), "objective" (one finished) or "ready" (the quest
-- can be turned in, with no goal). The game fills in the counts little by little after a login, so nothing is reported
-- for the first QUIET seconds.
local QUIET = 5
local before, firstRead
local watchers = {}

-- Starts the quiet seconds again, after a loading screen.
function L.Hush()
	firstRead = nil
end

function L.OnProgress(fn)
	watchers[#watchers + 1] = fn
end

local function Tell(kind, entry, goal, index)
	for _, fn in ipairs(watchers) do fn(kind, entry, goal, index) end
end

-- Sets entry.goals = { { text, have, need, finished }, ... }, sets L.delta and reports what changed. The tables in
-- scanWork are reused until a scan finds something new, so repeated scans make no garbage.
local scanWork = { entries = {}, now = {} }
local function Compare(work)
	local now = wipe(work.now)
	for _, entry in ipairs(L.order) do
		local goals = entry.goals
		if not goals then
			goals = {}
			entry.goals = goals
		end
		local list = C_QuestLog.GetQuestObjectives(entry.id) or NO_LINKS
		for i, objective in ipairs(list) do
			local g = goals[i]
			if not g then
				g = {}
				goals[i] = g
			end
			g.text, g.have, g.need, g.finished = objective.text, objective.numFulfilled or 0, objective.numRequired or 0,
				objective.finished and true or false
		end
		for i = #list + 1, #goals do goals[i] = nil end
		now[entry.id] = entry
	end
	-- L.delta tells the route how much of itself it can keep. Its kind is one of:
	--   none      nothing new
	--   counts    only counts changed
	--   ready     quests became ready to turn in (their IDs are in delta.ready), and nothing else
	--   changed   quests came or went, or an objective finished while its quest still has others, or one is unfinished
	--             again (an item was lost)
	local delta = "changed"
	local ready
	if before then
		delta = "none"
		local same = true
		for id in pairs(now) do if not before[id] then same = false end end
		for id in pairs(before) do if not now[id] then same = false end end
		if not same then
			delta = "changed"
		else
			for id, entry in pairs(now) do
				local old = before[id]
				if entry.failed ~= old.failed then
					delta = "changed"
				elseif entry.complete ~= old.complete then
					if entry.complete and not old.complete then
						ready = ready or {}
						ready[#ready + 1] = id
						if delta ~= "changed" then delta = "ready" end
					else
						delta = "changed"
					end
				end
				local oldGoals = old.goals or NO_LINKS
				if #entry.goals ~= #oldGoals then
					delta = "changed"
				else
					for i, goal in ipairs(entry.goals) do
						local was = oldGoals[i]
						if not was then
							delta = "changed"
						elseif goal.finished ~= was.finished then
							if not entry.complete then delta = "changed" end
						elseif goal.have ~= was.have and delta == "none" then
							delta = "counts"
						end
					end
				end
			end
		end
	end
	L.delta = { kind = delta, ready = ready }
	firstRead = firstRead or GetTime()
	if before and GetTime() - firstRead >= QUIET then
		for id, entry in pairs(now) do
			local old = before[id]
			if old then
				for i, goal in ipairs(entry.goals) do
					local was = old.goals[i]
					if was and goal.finished and not was.finished then
						Tell("objective", entry, goal, i)
					elseif was and not goal.finished and goal.have > was.have then
						Tell("progress", entry, goal, i)
					end
				end
				if entry.complete and not old.complete then Tell("ready", entry) end
			end
		end
	end
	before = now
end

local function Deadline(id)
	local total, elapsed = C_QuestLog.GetTimeAllowed(id)
	if total and elapsed and total > 0 and elapsed < total then return GetTime() + total - elapsed, total end
end

local function SameGoals(a, b)
	if #a ~= #b then return false end
	for i, goal in ipairs(a) do
		local was = b[i]
		if goal.text ~= was.text or goal.have ~= was.have or goal.need ~= was.need or goal.finished ~= was.finished then return false end
	end
	return true
end
-- Whether two scans read the same. A deadline is worked out anew at each scan, so up to a second apart counts as same.
local function SameScan(was, order)
	if #order ~= #was then return false end
	for i, entry in ipairs(order) do
		local old = was[i]
		if old.id ~= entry.id or old.title ~= entry.title or old.level ~= entry.level or old.complete ~= entry.complete
			or old.failed ~= entry.failed or old.header ~= entry.header or old.time ~= entry.time
			or (old.ends == nil) ~= (entry.ends == nil) or (old.ends and math.abs(old.ends - entry.ends) >= 1)
			or not SameGoals(entry.goals, old.goals or NO_LINKS) then
			return false
		end
	end
	return true
end
local scanned = {}   -- the last scan's L.order

-- Reads the quest log. If nothing changed, L.stamp and the entry tables stay the same.
function L.Scan()
	wipe(L.entries)
	wipe(L.order)
	local work = scanWork
	local pool = work.entries
	local header, count = nil, 0
	for index = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(index)
		if info and info.isHeader then
			header = info.title
		elseif info and not info.isHidden and not info.isTask and not info.isBounty then
			local id = info.questID
			count = count + 1
			local entry = pool[count]
			if not entry then
				entry = {}
				pool[count] = entry
			end
			entry.id = id
			entry.title = info.title
			entry.level = info.level
			entry.complete = (C_QuestLog.IsComplete(id) or C_QuestLog.ReadyForTurnIn(id)) and true or false
			entry.failed = C_QuestLog.IsFailed(id) and true or false
			entry.header = header
			if not entry.failed then
				entry.ends, entry.time = Deadline(id)
			else
				entry.ends, entry.time = nil, nil
			end
			L.entries[id] = entry
			L.order[count] = entry
		end
	end
	-- `held` includes hidden quests, which also take up room.
	local _, held = C_QuestLog.GetNumQuestLogEntries()
	L.held, L.most = held or #L.order, C_QuestLog.GetMaxNumQuestsCanAccept()
	-- The available quests only change with your level or the quests in the log.
	wipe(scanIds)
	for i = 1, count do scanIds[i] = L.order[i].id end
	table.sort(scanIds)
	local sameIds = me.level == knownLevel and #scanIds == #knownIds
	if sameIds then
		for i = 1, count do
			if scanIds[i] ~= knownIds[i] then sameIds = false break end
		end
	end
	if not sameIds then
		knownLevel = me.level
		wipe(knownIds)
		for i = 1, count do knownIds[i] = scanIds[i] end
		L.ForgetOffers()
	end
	local first = before == nil
	local was = before
	Compare(work)
	if not first and SameScan(scanned, L.order) then
		-- Nothing new: put the last scan's tables back.
		wipe(L.entries)
		for i, entry in ipairs(scanned) do
			L.order[i] = entry
			L.entries[entry.id] = entry
		end
		before = was
		return
	end
	L.stamp = L.stamp + 1
	wipe(scanned)
	for i = 1, count do scanned[i] = L.order[i] end
	-- These tables are in use now, so the next scan needs new ones.
	scanWork = { entries = {}, now = {} }
end

function L.Full()
	return L.most ~= nil and (L.held or 0) >= L.most
end

-- Quests you could abandon to make room, the best choice first: { { entry, why, score }, ... }. They're failed,
-- outgrown, or not in your guide (`wanted(id)` is false). Among equals, one you haven't started comes first.
function L.Spare(wanted)
	local list = {}
	for _, entry in ipairs(L.order) do
		if not entry.complete then
			local score, why = 0, nil
			if entry.failed then
				score, why = 4, "failed"
			elseif L.Share(entry.level or 0) < MEAGRE then
				score, why = 3, ("pays %d%%"):format(math.floor(L.Share(entry.level or 0) * 100 + 0.5))
			end
			if wanted and not wanted(entry.id) then
				score = score + 2
				why = why or "not in your guide"
			end
			if score > 0 then
				local begun = false
				for _, goal in ipairs(entry.goals or {}) do
					if goal.finished or goal.have > 0 then begun = true end
				end
				list[#list + 1] = { entry = entry, why = why, score = score + (begun and 0 or 0.5) }
			end
		end
	end
	table.sort(list, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.entry.id < b.entry.id
	end)
	return list
end

function L.Has(id) return L.entries[id] ~= nil end

-- A failed quest stays in the log until it is abandoned and accepted again.
function L.Failed(id)
	local entry = L.entries[id]
	return entry ~= nil and entry.failed
end

-- In the log and not failed.
function L.Holds(id)
	local entry = L.entries[id]
	return entry ~= nil and not entry.failed
end

-- Seconds left and seconds allowed, for a timed quest that's running. nil otherwise.
function L.Clock(id)
	local entry = L.entries[id]
	local left = entry and entry.ends and entry.ends - GetTime()
	if left and left > 0 then return left, entry.time end
end

-- The same calls as Blizzard's quest log makes. Only a selected quest can be abandoned.
function L.Abandon(id)
	local was = C_QuestLog.GetSelectedQuest()
	C_QuestLog.SetSelectedQuest(id)
	C_QuestLog.SetAbandonQuest()
	C_QuestLog.AbandonQuest()
	if was and was ~= 0 and was ~= id then C_QuestLog.SetSelectedQuest(was) end
	PlaySound(SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST)
end

-- The names of the items that abandoning a quest destroys, separated by commas, or nil. The game only lists them for the
-- selected quest that SetAbandonQuest has marked.
local function AbandonItems(id)
	local was = C_QuestLog.GetSelectedQuest()
	C_QuestLog.SetSelectedQuest(id)
	C_QuestLog.SetAbandonQuest()
	local items = C_QuestLog.GetAbandonQuestItems()
	C_QuestLog.SetSelectedQuest(was)
	local names = {}
	for _, item in ipairs(items or {}) do
		names[#names + 1] = C_Item.GetItemNameByID(item)   -- nil while the item isn't cached
	end
	return names[1] and table.concat(names, ", ")
end

-- Asks for confirmation, then abandons the quest. owner: a visible frame, the confirmation card opens below it.
-- QuestMapQuestOptions_AbandonQuest opens a StaticPopup. Called from an addon in gamepad mode, that taints the game's popup
-- state, and the game then blocks SetPreferredGamepadInteractTarget. So in gamepad mode this uses UI.Confirm.
function L.AskAbandon(owner, id)
	if not L.Has(id) or not C_QuestLog.CanAbandonQuest(id) then return end
	local UI = Shy.UI
	if not UI.PadOn() then
		QuestMapQuestOptions_AbandonQuest(id)
		return
	end
	-- In combat, UI.PadShow can't hand the card to the game's gamepad navigation.
	if InCombatLockdown() then
		T:Print("you can abandon that after the fight.")
		return
	end
	local title = L.entries[id].title or C_QuestLog.GetTitleForQuestID(id) or "the quest"
	local items = AbandonItems(id)
	local text = items and ABANDON_QUEST_CONFIRM_WITH_ITEMS:format(title, items) or ABANDON_QUEST_CONFIRM:format(title)
	UI.Confirm(owner, text, ABANDON_QUEST_ABBREV, function()
		-- The quest can have left the log while the card was open.
		if L.Has(id) and C_QuestLog.CanAbandonQuest(id) then L.Abandon(id) end
	end)
end

-- For a click on a failed quest's line. It asks the game again, so an old line can't abandon a quest that isn't failed.
function L.AbandonFailed(id)
	if not L.Has(id) or not C_QuestLog.IsFailed(id) or not C_QuestLog.CanAbandonQuest(id) then return false end
	local title = L.entries[id].title or C_QuestLog.GetTitleForQuestID(id) or "the quest"
	L.Abandon(id)
	T:Print(("abandoned the failed quest |cffffffff%s|r. You can accept it again."):format(title))
	return true
end
-- Whether you've turned a quest in. A route build asks this hundreds of times, so between L.Building(true) and
-- L.Building(false) each answer is remembered. L.noted(id, known), when set, hears every answer (Guide.lua records what
-- it read with it).
local done = {}
function L.Done(id)
	local known
	if not done.on then
		known = C_QuestLog.IsQuestFlaggedCompleted(id)
	else
		known = done[id]
		if known == nil then
			known = C_QuestLog.IsQuestFlaggedCompleted(id) or false
			done[id] = known
		end
	end
	if L.noted then L.noted(id, known) end
	return known
end
function L.Building(on)
	wipe(done)
	done.on = on or nil
end

-- Two things the game keeps no record of, saved for each character:
--   ns.char.dropped   [quest] = true: quests you abandoned, until you accept them again. Index.lua uses it to find
--                     leftover quest items.
--   ns.char.had       [item] = true: items a quest needs but doesn't count (a key, a candle) that have been in your
--                     bags. If one is gone again you used it, so you aren't sent for another.
--
-- QUEST_TURNED_IN and QUEST_REMOVED can come in either order. L.Left works with both.
local handed = {}   -- quests turned in this session

local function Had()
	local had = ns.char.had
	if not had then
		had = {}
		ns.char.had = had
	end
	return had
end

function L.Had(item) return Had()[item] == true end

-- Only call this when the bags have none left. An item that stacks is used several times, so with none left you need
-- more and it doesn't count as used up.
local function UsedUp(item)
	return L.Had(item) and (C_Item.GetItemMaxStackSizeByID(item) or 1) <= 1
end

-- Forgets the items a quest needs, when it's accepted or leaves the log. L.Goals depends on them, so L.stamp goes up.
local function Unhad(id)
	local quest = D.Quest(id)
	local had = Had()
	for _, token in ipairs(quest and quest.goals or NO_LINKS) do
		if token.kind == "s" and had[token.id] then
			had[token.id] = nil
			L.stamp = L.stamp + 1
		end
	end
end

function L.Left(id, handedIn)
	local dropped = ns.char.dropped
	if handedIn then
		handed[id], dropped[id] = true, nil
	elseif not handed[id] and not L.Done(id) then
		dropped[id] = true
	end
	Unhad(id)
end

function L.Taken(id)
	handed[id], ns.char.dropped[id] = nil, nil
	Unhad(id)
end

function L.Dropped(id) return ns.char.dropped[id] == true end

-- Whether the data knows a place where you can get an item.
local function Sourced(id)
	local item = D.Item(id)
	for _, source in ipairs(item and item.sources or NO_LINKS) do
		local thing = D.Thing(source.kind, source.id)
		if thing and #thing.places > 0 and (source.kind ~= "v" or L.Friendly(thing)) then return true end
	end
	for _, npc in ipairs(item and item.more or NO_LINKS) do
		local thing = D.Npc(npc)
		if thing and #thing.places > 0 then return true end
	end
	return false
end

-- Matching objective lines to names. The game writes the count last ("Goretusk Liver: 3/8") or first ("- 3/8 Goretusk
-- Liver"). Unled removes a dash and a count at the start.
local function Unled(text)
	local b = text:byte(1)
	if b and ((b >= 65 and b <= 90) or (b >= 97 and b <= 122)) then return text end
	return (text:gsub("^[%s%-]+", ""):gsub("^%d+/%d+%s+", ""))
end

-- Whether a line is about this thing: its name, then a count or " slain". Finding the name anywhere isn't enough,
-- because "Night Web Spider" is in "Young Night Web Spider slain" and "Kobold" in "Kobold Worker slain".
local function Names(text, name)
	if type(text) ~= "string" or type(name) ~= "string" or name == "" then return false end
	text = Unled(text)
	if text:sub(1, #name) ~= name then return false end
	local after = text:sub(#name + 1, #name + 1)
	return after == "" or after == ":" or text:sub(#name + 1, #name + 6) == " slain"
end
L.Names = Names

-- Whether the line starts with the name as a whole word ("Cauldron used: 0/1").
local function Starts(text, name)
	if type(text) ~= "string" or type(name) ~= "string" or name == "" then return false end
	text = Unled(text)
	if text:sub(1, #name) ~= name then return false end
	return text:sub(#name + 1, #name + 1):match("%a") == nil
end

-- Whether the line ends with the name as a whole word, before any count ("Shut off Main Control Valve: 0/1").
local function Ends(text, name)
	if type(text) ~= "string" or type(name) ~= "string" or name == "" then return false end
	local line = (text:gsub(":%s*%d+%s*/%s*%d+%s*$", ""))
	if #line <= #name or line:sub(-#name) ~= name then return false end
	return line:sub(-#name - 1, -#name - 1):match("%a") == nil
end

local function NameOf(token)
	local thing = token.kind == "i" and D.Item(token.id) or D.Thing(token.kind, token.id)
	return thing and thing.name or ""
end

-- L.Goals(quest) -> { { text, finished, type, have, need, tokens, lacks }, ... }, one for each objective.
--
-- tokens says what the objective is for: { kind, id } from our data, which the game doesn't tell. Each token goes to
-- the first objective that fits: Names, then Starts, then Ends, then one of its type, then any without a token.
--
-- lacks lists items the quest can't be done without that you need to get first, such as a key. It's only set when the
-- data knows where to get them.
--
-- The goals are worked out once for each L.stamp, in the same tables as before. Don't change them.
local goalsOf, goalsAt = {}, -1
local needed = {}            -- item -> whether the bags had it when the goals were worked out
-- fresh: quests done for this L.stamp. loose: tokens not placed yet.
local spare = { fresh = {}, loose = {}, NONE = {} }
local function Goals(id, goals)
	goals = goals or {}
	local objectives = C_QuestLog.GetQuestObjectives(id) or spare.NONE
	for i, objective in ipairs(objectives) do
		local goal = goals[i]
		if not goal then
			goal = { tokens = {} }
			goals[i] = goal
		end
		goal.text, goal.finished, goal.type = objective.text, objective.finished, objective.type
		goal.have, goal.need, goal.lacks = objective.numFulfilled, objective.numRequired, nil
		wipe(goal.tokens)
	end
	for i = #objectives + 1, #goals do goals[i] = nil end
	local quest = D.Quest(id)
	if not quest then return goals end

	local loose, lacks = wipe(spare.loose), nil
	for _, token in ipairs(quest.goals or spare.NONE) do
		local home
		if token.kind ~= "s" and token.kind ~= "k" then
			local name = NameOf(token)
			for _, goal in ipairs(goals) do
				if Names(goal.text, name) then
					home = goal
					break
				end
			end
		end
		if home then
			home.tokens[#home.tokens + 1] = token
		else
			loose[#loose + 1] = token
		end
	end
	for _, token in ipairs(loose) do
		if token.kind == "s" then
			-- Kind "s" is an item the quest needs but doesn't count (a vial, a key). While you have none, it goes to
			-- the first unfinished objective.
			local held = C_Item.GetItemCount(token.id) > 0
			needed[token.id] = held
			if held then Had()[token.id] = true end
			if not held and not UsedUp(token.id) then
				for _, goal in ipairs(goals) do
					if not goal.finished then
						goal.tokens[#goal.tokens + 1] = token
						if Sourced(token.id) then
							lacks = lacks or {}
							lacks[#lacks + 1] = token
						end
						break
					end
				end
			end
		else
			local want = token.kind == "i" and "item" or (token.kind == "o" and "object" or "monster")
			local home
			if token.kind ~= "k" then
				local name = NameOf(token)
				for _, goal in ipairs(goals) do
					if #goal.tokens == 0 and Starts(goal.text, name) then
						home = goal
						break
					end
				end
				for _, goal in ipairs(home and spare.NONE or goals) do
					if #goal.tokens == 0 and Ends(goal.text, name) then
						home = goal
						break
					end
				end
			end
			for _, goal in ipairs(home and spare.NONE or goals) do
				if goal.type == want and #goal.tokens == 0 then
					home = goal
					break
				end
			end
			-- The game and the data can disagree on the type.
			if not home then
				for _, goal in ipairs(goals) do
					if #goal.tokens == 0 then
						home = goal
						break
					end
				end
			end
			if home then home.tokens[1] = token end
		end
	end
	-- The data doesn't say which objective needs the item, so all the unfinished ones wait for it.
	for _, goal in ipairs(lacks and goals or spare.NONE) do
		if not goal.finished then goal.lacks = lacks end
	end
	wipe(loose)
	return goals
end

-- A quest's text in the log: { story = its description, goal = the summary of its objectives }. nil for a quest that
-- isn't in the log, or while the game hasn't loaded the text.
local texts, textsOf = {}, nil
function L.Text(id)
	if textsOf ~= L.version then
		textsOf = L.version
		wipe(texts)
	end
	local got = texts[id]
	if got then return got end
	local index = id and L.Has(id) and C_QuestLog.GetLogIndexForQuestID(id)
	if not index or index <= 0 then return nil end
	local story, goal = GetQuestLogQuestText(index)
	story = type(story) == "string" and story:find("%S") and story or nil
	goal = type(goal) == "string" and goal:find("%S") and goal or nil
	if not (story or goal) then return nil end
	got = { story = story, goal = goal }
	texts[id] = got
	return got
end

function L.Goals(id)
	if goalsAt ~= L.stamp then
		for gone in pairs(goalsOf) do
			if not L.entries[gone] then goalsOf[gone] = nil end
		end
		wipe(spare.fresh)
		wipe(needed)
		goalsAt = L.stamp
	end
	local goals = goalsOf[id]
	if not spare.fresh[id] then
		goals = Goals(id, goals)
		goalsOf[id], spare.fresh[id] = goals, true
	end
	return goals
end

-- The tokens to go for now: the missing items if there are any, otherwise the objective's.
function L.Asked(goal)
	return goal.lacks or goal.tokens
end

-- The index of the objective about this thing, or nil. kind: "i" item, "c" creature, "o" object.
function L.GoalOf(id, kind, thing)
	local record
	if kind == "i" then record = D.Item(thing) else record = D.Thing(kind, thing) end
	local name = record and record.name
	if not name or name == "" then return nil end
	for index, goal in ipairs(L.Goals(id)) do
		if Names(goal.text, name) then return index end
	end
	return nil
end

-- Available quests

local function Skill(id)
	local info = C_SkillInfo.GetSkillLineInfoByID(id)
	return info and info.rank or 0
end

local function Standing(faction)
	local info = C_Reputation.GetFactionDataByID(faction)
	return info and info.currentStanding or nil
end

local function Started(id) return L.Has(id) or L.Done(id) end

-- The share of its XP a quest pays at your level, from 0.1 to 1. It's the full XP until the quest is more than five
-- levels below you, then 20% less for each level.
function L.Share(level)
	if level <= 0 then return 1 end
	return math.max(1, math.min(10, 2 * (level - me.level) + 20)) / 10
end

function L.Pays(quest)
	return quest.xp and math.floor(quest.xp * L.Share(quest.level) + 0.5) or nil
end

-- Whether you could still do this quest: it exists in the game, is for your faction or race, and isn't in your log or
-- done. side is "", a faction letter, or race IDs with "/" between them.
function L.Next(after)
	local id = after.id
	return not after.flags:find("h", 1, true) and not L.Has(id) and not L.Done(id)
		and (after.side == "" or after.side == me.side or ("/" .. after.side .. "/"):find(me.raceTag, 1, true) ~= nil)
end

-- The first quest within three steps down the chain that still pays its full XP, or nil.
function L.Opens(quest, depth)
	for _, id in ipairs(quest.opens or NO_LINKS) do
		local after = D.Quest(id)
		if after and L.Next(after)
			and (L.Share(after.level) >= 1 or ((depth or 1) < 3 and L.Opens(after, (depth or 1) + 1))) then
			return after
		end
	end
end

function L.Outgrown(quest)
	return L.Share(quest.level) < MEAGRE and not L.Opens(quest)
end

-- Whether a quest of this level is gray to you.
function L.Trivial(level)
	return level > 0 and me.level - level > me.trivial
end

-- Whether a quest in your log is left out because it's gray (the track and grayZone settings). A finished one never is,
-- so you can turn it in. `quest` is an ID.
function L.Ignored(quest)
	if ns.T.db.track ~= "zone" or ns.T.db.grayZone then return false end
	local entry = L.entries[quest]
	return entry ~= nil and L.Trivial(entry.level or 0) and not C_QuestLog.IsComplete(quest)
end

-- Quest givers don't list gray quests until you track low-level quests on the minimap. L.CanStart checks this already.
function L.Hidden(quest)
	return L.Trivial(quest.level) and C_Minimap.IsFilteredOut(Enum.MinimapTrackingFilter.TrivialQuests)
end

-- Call on MINIMAP_UPDATE_TRACKING, which fires for every kind of tracking. Returns true if low-level quests were
-- switched on or off, and always on the first call.
local filtered
function L.GrayChanged()
	local now = C_Minimap.IsFilteredOut(Enum.MinimapTrackingFilter.TrivialQuests)
	if now == filtered then return false end
	filtered = now
	L.ForgetOffers()
	return true
end

-- Earlier quests come in two lists: all of preGroup have to be done, but only one of preSingle.

-- Whether a quest from preGroup still has to be done. If you did another quest instead that rules it out, it counts as
-- done too, unless quest.strict says otherwise.
local function Unmet(quest, before)
	if L.Done(before) then return false end
	local other = not (quest.strict and quest.strict[before]) and D.Quest(before)
	for _, alternative in ipairs(other and other.exclusive or NO_LINKS) do
		if L.Done(alternative) then return false end
	end
	return true
end
L.Unmet = Unmet

-- Whether there is a preSingle list and none of it is done.
local function NoneOf(quest)
	if not quest.preSingle then return false end
	for _, before in ipairs(quest.preSingle) do
		if L.Done(before) then return false end
	end
	return true
end

-- The ID of an earlier quest that has to be done first, or nil.
function L.Before(quest)
	if NoneOf(quest) then return quest.preSingle[1] end
	for _, before in ipairs(quest.preGroup or NO_LINKS) do
		if Unmet(quest, before) then return before end
	end
end

-- Rules (below) runs in two ways. For L.CanStart there is no `out`, and it returns false at the first rule the quest
-- fails. For L.Missing it adds every failed rule to `out`.
--
-- Miss returns true when Rules should go on to the next rule. Stop is for a rule that makes the others pointless.
local function Miss(out, what, id, value)
	if not out then return false end
	out[#out + 1] = { what = what, id = id, value = value }
	return true
end

local function Stop(out, what)
	if out then out[#out + 1] = { what = what } end
	return false
end

-- The faction, race and class rules.
local function Mine(quest, out)
	local fits = true
	local side = quest.side
	if side == "A" or side == "H" then
		if side ~= me.side then
			fits = false
			if not Miss(out, "side", nil, side) then return false end
		end
	elseif side ~= "" then
		-- Race IDs, like "1/3/95".
		if not ("/" .. side .. "/"):find(me.raceTag, 1, true) then
			fits = false
			if not Miss(out, "race", nil, side) then return false end
		end
	end
	if quest.classes and (me.class < 1 or not HasBit(quest.classes, me.class)) then
		fits = false
		if not Miss(out, "class", nil, quest.classes) then return false end
	end
	return fits
end

function L.ForMe(quest)
	return Mine(quest)
end

-- Set by Pets.lua. L.Taught(quest) returns the spell a class quest teaches if you know it already, because the game
-- doesn't offer the quest then.
L.Taught = nil

-- Quests a quest giver didn't offer: [quest] = the giver, like "n240". See "What a quest giver offers" below.
local function Unoffered()
	local marks = ns.char.unoffered
	if not marks then
		marks = {}
		ns.char.unoffered = marks
	end
	return marks
end

-- For when the player says a giver doesn't offer a quest. L.Heard can't find that out when no window opens, like at an
-- object with nothing to give.
function L.NotOffered(id, giver)
	Unoffered()[id] = giver
	L.ForgetOffers()
end

-- Every item in your bags and on the keyring, as a set. It's read again after the bags change (L.BagsChanged).
local holding, stale = {}, true
local function Walk(bag)
	local GetItemID = C_Container.GetContainerItemID
	for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
		local id = GetItemID(bag, slot)
		if id and not issecretvalue(id) then holding[id] = true end
	end
end
local function Holding()
	if stale then
		stale = false
		wipe(holding)
		for bag = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do Walk(bag) end
		Walk(Enum.BagIndex.Keyring)
	end
	return holding
end

-- Some quests are only offered while you carry one of their `needs`. True when you carry none of them.
function L.Lacks(quest)
	local needs = quest.needs
	if not needs then return false end
	local held = Holding()
	for _, item in ipairs(needs) do
		if held[item] then return false end
	end
	return true
end

-- Whether a repeatable quest gives an item that a quest in your log still needs. Seeking the Kor Gem gives the Purified
-- Kor Gem for The Test of Righteousness. Such a quest is available even with the setting for repeatable quests off.
function L.Hands(quest)
	local offer = D.Offer(quest.id)
	for _, each in ipairs(offer and offer.items or NO_LINKS) do
		local item = D.Item(each.item)
		for _, way in ipairs(item and item.given or NO_LINKS) do
			if way == quest.id then
				for _, asker in ipairs(item.asks or NO_LINKS) do
					local index = L.Has(asker) and L.GoalOf(asker, "i", item.id)
					local goal = index and L.Goals(asker)[index]
					if goal and not goal.finished then return true end
				end
			end
		end
	end
	return false
end

-- L.CanStart explains inHand, byData and gray.
local function Rules(quest, inHand, byData, out, gray)
	local flags, id = quest.flags, quest.id
	if flags:find("h", 1, true) then return Stop(out, "never") end
	if flags:find("g", 1, true) then return Stop(out, "raid") end
	if L.Has(id) then return Stop(out, "log") end
	if flags:find("r", 1, true) then
		if not T.db.repeatable and not L.Hands(quest) and not Miss(out, "repeatable") then return false end
	elseif L.Done(id) then
		return Stop(out, "done")
	end
	if ns.char.hidden[id] and not Miss(out, "hidden") then return false end
	if not byData and Unoffered()[id] and not Miss(out, "unoffered", nil, Unoffered()[id]) then return false end

	if me.level < quest.minLevel and not Miss(out, "level", nil, quest.minLevel) then return false end
	if quest.maxLevel and me.level > quest.maxLevel and not Miss(out, "maxLevel", nil, quest.maxLevel) then return false end
	if not T.db.lowLevel and L.Outgrown(quest) and not Miss(out, "outgrown") then return false end
	-- An item in your bags starts its quest even when it's gray.
	if not gray and not inHand and L.Hidden(quest) and not Miss(out, "gray") then return false end

	if not Mine(quest, out) and not out then return false end
	if quest.classes and L.Taught then
		local spell = L.Taught(quest)
		if spell and not Miss(out, "learned", nil, spell) then return false end
	end

	if NoneOf(quest) and not Miss(out, "oneOf", nil, quest.preSingle) then return false end
	for _, before in ipairs(quest.preGroup or NO_LINKS) do
		if Unmet(quest, before) and not Miss(out, "before", before) then return false end
	end
	for _, other in ipairs(quest.exclusive or NO_LINKS) do
		if Started(other) and not Miss(out, "instead", other) then return false end
	end
	if quest.next and Started(quest.next) and not Miss(out, "past", quest.next) then return false end
	if quest.breadcrumbFor and Started(quest.breadcrumbFor) and not Miss(out, "led", quest.breadcrumbFor) then return false end
	-- A breadcrumb quest is one that only sends you to this one. If it's in your log, turn it in first.
	for _, crumb in ipairs(quest.breadcrumbs or NO_LINKS) do
		if L.Has(crumb) and not Miss(out, "crumb", crumb) then return false end
	end
	if quest.parent and not L.Has(quest.parent) and not Miss(out, "parent", quest.parent) then return false end
	if quest.untilDone and L.Done(quest.untilDone) and not Miss(out, "until", quest.untilDone) then return false end
	if quest.disabledBy and L.Has(quest.disabledBy) and not Miss(out, "disabled", quest.disabledBy) then return false end
	-- These need a profession specialty, which we can't check.
	if quest.spec and not Miss(out, "spec", quest.spec) then return false end

	local offered = inHand or false
	for _, token in ipairs(quest.starts) do
		if offered then break end
		if token.kind == "o" then
			offered = true
		elseif token.kind == "n" then
			local npc = D.Npc(token.id)
			offered = npc ~= nil and L.Friendly(npc)
		elseif token.kind == "i" then
			-- Once you have the item, the quest comes from L.Carried instead.
			offered = D.StartItem(token.id) ~= nil and C_Item.GetItemCount(token.id) == 0
		end
	end
	if not offered and not Miss(out, "giver") then return false end
	if L.Lacks(quest) and not Miss(out, "carry", nil, quest.needs) then return false end

	local skill = quest.skill
	if skill and Skill(skill.id) < math.max(1, skill.value) and not Miss(out, "skill", skill.id, math.max(1, skill.value)) then
		return false
	end
	-- quest.spell is a spell you have to know first. A negative number is a spell you must NOT know.
	local spell = quest.spell
	if spell and spell ~= 0 then
		local known = C_SpellBook.IsSpellKnown(math.abs(spell)) == true
		if spell > 0 and not known and not Miss(out, "spell", spell) then return false end
		if spell < 0 and known and not Miss(out, "learned", nil, -spell) then return false end
	end
	if quest.minRep then
		local standing = Standing(quest.minRep.id)
		if (not standing or standing < quest.minRep.value) and not Miss(out, "rep", quest.minRep.id, quest.minRep.value) then
			return false
		end
	end
	if quest.maxRep then
		local standing = Standing(quest.maxRep.id)
		if (not standing or standing >= quest.maxRep.value) and not Miss(out, "repMax", quest.maxRep.id, quest.maxRep.value) then
			return false
		end
	end
	return true
end

-- Whether a quest is available to you.
--   inHand   you have the item that starts it, so it needs no giver
--   byData   ignore what quest givers were seen to offer
--   gray     allow a gray quest, as a dungeon run does
function L.CanStart(quest, inHand, byData, gray)
	return Rules(quest, inHand, byData, nil, gray)
end

-- Why a quest isn't available: { { what, id, value }, ... }, one for each rule it fails. Empty when it's available.
--   never, raid, log, done       nothing else was checked
--   repeatable, outgrown         left out by a setting
--   hidden                       you hid it
--   gray                         see L.Hidden
--   unoffered                    value: the giver that didn't list it
--   level, maxLevel              value: the level
--   side, race, class            value: who it's for
--   oneOf                        value: the quests. One of them has to be done
--   before, crumb, parent        id: a quest to do first, to turn in first, or to have in your log
--   instead, past, led, until, disabled   id: a quest you have or did that rules this one out
--   spec                         id: the profession specialty
--   giver                        nobody you can use starts it
--   skill, rep, repMax           id, value: the profession or faction, and how much
--   spell                        id: a spell to learn first
--   learned                      value: a spell you know already
--   carry                        value: the items. You need one of them with you
function L.Missing(quest)
	local out, held = {}, false
	for _, token in ipairs(quest.starts) do
		if token.kind == "i" and C_Item.GetItemCount(token.id) > 0 then held = true end
	end
	Rules(quest, held, false, out)
	return out
end

-- Quest chains
--
-- A quest is lost when it fails a rule that playing on won't change (FOR_GOOD). Every quest after it in the chain is
-- lost too.
--   L.Lost(id, gray)   the quest where the chain breaks, this one or an earlier one, or nil if it can still be done.
--                      gray: don't count this quest as lost for being gray or outgrown, as a dungeon run needs
--   L.Owed(id)         the quests to do before it, first one first, on the shortest way. Leaves out those in your log.
--                      Empty when it's available or lost
--
-- The faction, race and class rules aren't in FOR_GOOD, because guide steps check those themselves and the data is
-- wrong for some quests. The answers are kept until Chains() sees a change.
local CHAIN_DEEP = 25        -- quests followed back. No chain is longer
local FOR_GOOD = { maxLevel = true, instead = true, past = true, led = true, ["until"] = true, hidden = true,
	outgrown = true, gray = true, unoffered = true, learned = true }
local LOW = { outgrown = true, gray = true }   -- ignored with L.Lost's `gray`
local chains = { version = -1, level = -1, trivial = nil, key = nil, lost = {}, kept = {}, links = {}, owed = {} }

local function Chains()
	local trivial = C_Minimap.IsFilteredOut(Enum.MinimapTrackingFilter.TrivialQuests) and true or false
	if chains.version ~= L.version or chains.level ~= me.level or chains.trivial ~= trivial then
		chains.version, chains.level, chains.trivial = L.version, me.level, trivial
		chains.key = nil
		wipe(chains.lost)
		wipe(chains.kept)
		wipe(chains.links)
		wipe(chains.owed)
	end
	return chains
end

local function Barred(quest, gray)
	for _, miss in ipairs(L.Missing(quest)) do
		if FOR_GOOD[miss.what] and not (gray and LOW[miss.what]) then return true end
	end
	return false
end

local Link

-- The earlier quest where the chain to `quest` breaks, or nil. depth: quests followed back so far.
local function Before(quest, depth)
	if depth >= CHAIN_DEEP then return nil end
	for _, before in ipairs(quest.preGroup or NO_LINKS) do
		local at = Unmet(quest, before) and Link(before, depth + 1)
		if at then return at end
	end
	if not NoneOf(quest) then return nil end
	local found
	for _, before in ipairs(quest.preSingle) do
		local at = Link(before, depth + 1)
		if not at then return nil end
		found = found or at
	end
	return found
end

-- The same for an earlier quest, including itself.
function Link(id, depth)
	if L.Has(id) or L.Done(id) then return nil end
	local quest = D.Quest(id)
	if not quest then return nil end
	local memo = Chains().links
	local known = memo[id]
	if known ~= nil then return known or nil end
	-- Some chains in the data loop. This stops the search when it comes back here.
	memo[id] = false
	local found = Barred(quest, false) and id or Before(quest, depth)
	memo[id] = found or false
	return found
end

-- Changes whenever the answers of L.Lost and L.Owed may have. For caches elsewhere.
function L.ChainsKey()
	local c = Chains()
	if not c.key then c.key = c.version .. ":" .. c.level .. ":" .. tostring(c.trivial) end
	return c.key
end

function L.Lost(id, gray)
	if L.Has(id) or L.Done(id) then return nil end
	local quest = D.Quest(id)
	if not quest then return nil end
	local memo = gray and Chains().kept or Chains().lost
	local known = memo[id]
	if known == nil then
		known = Barred(quest, gray) and id or Before(quest, 0) or false
		memo[id] = known
	end
	return known or nil
end

local function Owed(id, depth, into, seen)
	if seen[id] or depth > CHAIN_DEEP then return end
	seen[id] = true
	local quest = D.Quest(id)
	if not quest then return end
	local function Add(before)
		if not L.Has(before) and not L.Done(before) and D.Quest(before) then
			Owed(before, depth + 1, into, seen)
			if not into[before] then
				into[before] = true
				into[#into + 1] = before
			end
		end
	end
	for _, before in ipairs(quest.preGroup or NO_LINKS) do
		if Unmet(quest, before) then Add(before) end
	end
	if NoneOf(quest) then
		-- Only one is needed: take the one with the fewest quests before it.
		local best, fewest
		for _, before in ipairs(quest.preSingle) do
			if not Link(before, 1) then
				local count = #L.Owed(before)
				if not fewest or count < fewest then best, fewest = before, count end
			end
		end
		if best then Add(best) end
	end
end

function L.Owed(id)
	local memo = Chains().owed
	local list = memo[id]
	if not list then
		-- Saved before the search, so a chain that loops back here finds an empty list and stops.
		list = {}
		memo[id] = list
		if not L.Has(id) and not L.Done(id) and not L.Lost(id) then
			-- In a loop, the quest mustn't come before itself.
			local into = { [id] = true }
			Owed(id, 0, into, {})
			for i, before in ipairs(into) do list[i] = before end
		end
	end
	return list
end

-- The available quests that start on a map. me.maps keeps the ones this character could ever get, so the other rules
-- are only checked for those.
function L.StartsOn(map)
	local list = starts[map]
	if not list then
		local all = me.maps[map]
		if not all then
			all = {}
			for _, id in ipairs(D.StartsOnMap(map)) do
				local quest = D.Quest(id)
				if quest and Mine(quest) and not quest.flags:find("[hg]") then all[#all + 1] = quest end
			end
			me.maps[map] = all
		end
		list = {}
		for _, quest in ipairs(all) do
			if L.CanStart(quest) then list[#list + 1] = quest end
		end
		starts[map] = list
	end
	return list
end

-- carried: L.Carried's list. carrying: the item IDs in the bags it was made from, as one string (L.BagsChanged).
local carried, carrying

-- Call this when anything the rules check has changed: level, reputation, professions, settings.
function L.ForgetOffers()
	wipe(starts)
	carried = nil
	L.version = L.version + 1
end

-- Items in your bags that start an available quest: { { item, quest }, ... }.
function L.Carried()
	if not carried then
		carried = {}
		for _, id in ipairs(D.StartItems()) do
			if C_Item.GetItemCount(id) > 0 then
				for _, quest in ipairs(D.StartItem(id).quests) do
					local record = D.Quest(quest)
					if record and L.CanStart(record, true) then carried[#carried + 1] = { item = id, quest = record } end
				end
			end
		end
	end
	return carried
end

-- What a quest giver offers
--
-- The data doesn't know every rule, so quest givers correct it. When a giver doesn't list a quest the data says they
-- have for you, it's marked in ns.char.unoffered and left out everywhere, guide steps included. The mark goes when the
-- giver lists the quest, or when you turn in a quest to that giver.
--
-- Nothing is marked while you have a finished quest to turn in there, because that can unlock more. A quest with
-- several givers is never marked.

local NONE = {}

function L.Unoffered(id)
	return Unoffered()[id] ~= nil
end

-- Call when a giver lists a quest.
function L.Offered(id)
	local marks = Unoffered()
	if marks[id] then
		marks[id] = nil
		L.ForgetOffers()
	end
end

local function OneGiver(quest)
	local givers = 0
	for _, token in ipairs(quest.starts) do
		if token.kind == "o" then
			givers = givers + 1
		elseif token.kind == "n" then
			local npc = D.Npc(token.id)
			if npc and L.Friendly(npc) then givers = givers + 1 end
		end
	end
	return givers == 1
end

-- Quest IDs as a short text: "7,33,91741-91745".
local function Ranges(ids)
	table.sort(ids)
	local out, from, to = {}, nil, nil
	local function Put() out[#out + 1] = from == to and tostring(from) or (from .. "-" .. to) end
	for _, id in ipairs(ids) do
		if from and id == to + 1 then
			to = id
		else
			if from then Put() end
			from, to = id, id
		end
	end
	if from then Put() end
	return table.concat(out, ",")
end

-- Collects data for the addon, only with /shy quest dev on. It saves where a giver's list and our data disagree, with
-- all quests the character had done then (ShyQuestDB.offers[quest][giver][character]). A quest that was missing at
-- first and listed later was unlocked by something done in between, so the latest "no" and the earliest "yes" are kept.
local function Record(kind, thing, offered)
	local offers = T.db.dev and T.db.offers
	if not offers then return end
	local mine = {}
	for _, id in ipairs(C_QuestLog.GetAllCompletedQuestIDs()) do
		if not issecretvalue(id) then mine[#mine + 1] = id end
	end
	local count, snapshot, who, giver = #mine, nil, UnitName("player") .. "-" .. (Shy.Realm() or ""), kind .. thing.id
	for _, id in ipairs(thing.gives or NONE) do
		local quest = D.Quest(id)
		if quest and not L.Has(id) and not L.Done(id) then
			local yes, byData = offered[id] == true, L.CanStart(quest, false, true)
			local known = offers[id] and offers[id][giver] and offers[id][giver][who]
			if (yes and (byData == false or (known and known.no))) or (not yes and byData) then
				snapshot = snapshot or Ranges(mine)
				local by = offers[id]
				if not by then by = {} offers[id] = by end
				local at = by[giver]
				if not at then at = {} by[giver] = at end
				known = at[who]
				if not known then known = {} at[who] = known end
				local key = yes and "yes" or "no"
				if (yes and (not known.yes or count < known.yesCount)) or (not yes and (not known.no or count >= known.noCount)) then
					known[key], known[key .. "Count"], known.level = snapshot, count, UnitLevel("player")
					known.race, known.class = me.race, me.class
				end
			end
		end
	end
end

-- Call when you talk to a quest giver.
--   kind, thing   "n" and its NPC record, or "o" and its object record
--   offered       what it lists: { [quest] = true }
--   pending       true when you have a finished quest to turn in there
--   asked         { [quest] = true }: quests your guide's steps accept here. They're marked even if our rules say no
-- Returns a list of the quests it just marked, or nil.
function L.Heard(kind, thing, offered, pending, asked)
	local marks, changed, gone = Unoffered(), false, nil
	for id in pairs(offered) do
		if marks[id] then marks[id], changed = nil, true end
	end
	if not pending then
		Record(kind, thing, offered)
		local giver = kind .. thing.id
		local function Look(id)
			if offered[id] or marks[id] or L.Has(id) or L.Done(id) then return end
			local quest = D.Quest(id)
			-- A gray quest is missing because of the game's filter, not because of the giver.
			if quest and not L.Hidden(quest) and OneGiver(quest) and ((asked ~= nil and asked[id]) or L.CanStart(quest, false, true)) then
				marks[id], changed = giver, true
				gone = gone or {}
				gone[#gone + 1] = quest
			end
		end
		for _, id in ipairs(thing.gives or NONE) do Look(id) end
		for id in pairs(asked or NONE) do Look(id) end
	end
	if changed then L.ForgetOffers() end
	return gone
end

-- Call when a quest was turned in.
function L.HandedIn(id)
	local quest, marks, changed = D.Quest(id), Unoffered(), false
	for _, token in ipairs(quest and quest.ends or NONE) do
		local giver = token.kind .. token.id
		for other, by in pairs(marks) do
			if by == giver then marks[other], changed = nil, true end
		end
	end
	if changed then L.ForgetOffers() end
end

-- Call when the bags change. Returns true if that matters to your quests or the guide: an item that starts a quest, one
-- a quest needs, or one the guide's current steps count (G.ItemsNow). For anything else only the errands need updating.
local counted = {}           -- item -> its last count, for the items the guide's steps count
function L.BagsChanged()
	stale = true
	local held, now = Holding(), {}
	for _, id in ipairs(D.StartItems()) do
		if held[id] then now[#now + 1] = id end
	end
	-- Items you have to carry to be offered a quest (L.Lacks).
	now[#now + 1] = "/"
	for _, id in ipairs(D.OfferedWith()) do
		if held[id] then now[#now + 1] = id end
	end
	now = table.concat(now, ",")
	local quests = false
	if now ~= carrying then
		carrying = now
		L.ForgetOffers()
		quests = true
	end
	-- The quest log doesn't change when a quest's needed item comes or goes, so L.stamp goes up here.
	local changed = false
	for id, held in pairs(needed) do
		local has = C_Item.GetItemCount(id) > 0
		if has then Had()[id] = true end
		if has ~= held then changed = true end
	end
	if changed then L.stamp = L.stamp + 1 end
	local items = ns.Guide and ns.Guide.ItemsNow and ns.Guide.ItemsNow({}) or {}
	for id, need in pairs(items) do
		local count = C_Item.GetItemCount(id)
		local was = counted[id]
		if was ~= count then
			-- Where a step needs a number, only reaching it or falling below it matters.
			if type(need) ~= "number" or was == nil or (was >= need) ~= (count >= need) then quests = true end
		end
		counted[id] = count
	end
	for id in pairs(counted) do
		if not items[id] then counted[id] = nil end
	end
	return quests or changed
end
