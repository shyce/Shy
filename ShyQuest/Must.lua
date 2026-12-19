-- Quests worth doing whatever your route (Data/MustDo.lua): the Cozy Sleeping Bag, your first mount, the keys and
-- attunements, the weeklies at 60, your class's quests that teach a spell. Each is a goal and the quests that lead
-- to it. The finder lists the next of them for you at the top of its quests.
--   A goal is gone once any of its last quests is done, or when none of them is yours (another side, race or
--   class). A weekly is never done: whichever of its quests you can take this week.
--   Its next step: of its quests that are yours and not done, in the order they're done, the first you hold, else
--   the first you can take, else the first still to come. None of those: it can't be had any more, and is gone.
--
--   Must.List() -> now, later   { { id, words, why, sign, step, steps, state, opens, chain, weekly } } each: its next quest, what
--                               the goal is, why it matters, its glyph (Shy.Hover's), how far along it you are, how
--                               the quest stands with you and the level it opens at. now: what you hold or can take,
--                               or will within SOON levels; later: the rest. Kept until the log or your level changes
--   Must.Sig()                  both lists as a string: they are made again when it changes

local ADDON, ns = ...
local D, L = ns.Data, ns.Log

local Must = {}
ns.Must = Must

local SOON = 3      -- levels ahead a goal's next step counts as now
local ORDER = { log = 1, available = 2, yet = 3 }

local goals        -- the data's goals, read once: { words, why, ends = { id... }, chain = { id... }, weekly }
local now, later, sig = {}, {}, ""
local made = {}    -- what the lists were made from: the log's version and stamp, your level

local function Numbers(text)
	local out = {}
	for digits in (text or ""):gmatch("%d+") do out[#out + 1] = tonumber(digits) end
	return out
end

local function Goals()
	if goals then return goals end
	goals = {}
	for _, raw in ipairs(ns.data.mustDo or {}) do
		goals[#goals + 1] = { words = raw.words, why = raw.why ~= "" and raw.why or nil, sign = raw.sign or "note", ends = Numbers(raw.ends),
			chain = Numbers(raw.chain), weekly = raw.weekly }
	end
	return goals
end

-- How a quest stands with you: Why.lua's states, or nil for one never yours.
local function State(quest)
	if not L.ForMe(quest) then return nil end
	if ns.Why then
		local state = ns.Why.Standing(quest)
		return state ~= "skip" and state or nil
	end
	if L.Has(quest.id) then return "log" end
	if L.Done(quest.id) then return "done" end
	return L.CanStart(quest) and "available" or "yet"
end

-- A goal's next step for you: { id, state, step, steps }, or nil when it is done or can't be yours.
local seenNames, doneNames = {}, {}
local function Next(goal)
	local yours = false
	for _, id in ipairs(goal.ends) do
		local quest = D.Quest(id)
		if quest and L.ForMe(quest) then
			yours = true
			if not goal.weekly and L.Done(id) then return nil end
		end
	end
	if not yours then return nil end
	local chainMod = ns.Chain
	if chainMod then
		local list = chainMod.Steps(goal.chain)
		local best, finished = nil, 0
		for i = 1, #list do
			local step = list[i]
			local state = step.state
			if state == "done" then
				finished = finished + 1
			elseif ORDER[state] and (not best or ORDER[state] < ORDER[best.state]) then
				best = { id = step.id, state = state, name = step.name }
			end
		end
		if not best then return nil end
		local steps = #list
		best.steps, best.step = steps, math.min(finished + 1, steps)
		return best
	end
	-- Fallback when Chain.lua is not loaded: deduplicate steps by quest name.
	wipe(seenNames)
	wipe(doneNames)
	local best
	for _, id in ipairs(goal.chain) do
		local quest = D.Quest(id)
		local state = quest and State(quest)
		if state then
			seenNames[quest.name] = true
			if state == "done" then doneNames[quest.name] = true end
			if ORDER[state] and (not best or ORDER[state] < ORDER[best.state]) then
				best = { id = id, state = state, name = quest.name }
			end
		end
	end
	if not best then return nil end
	local steps, finished = 0, 0
	for name in pairs(seenNames) do
		steps = steps + 1
		if doneNames[name] then finished = finished + 1 end
	end
	best.steps, best.step = steps, math.min(finished + 1, steps)
	return best
end

local function Level(id)
	local quest = D.Quest(id)
	return quest and (quest.level > 0 and quest.level or quest.minLevel) or 0
end

local function Order(a, b)
	if a.state ~= b.state then return ORDER[a.state] < ORDER[b.state] end
	-- (Later ones by the level they open at: the road ahead in order.)
	if a.opens ~= b.opens and a.state == "yet" then return a.opens < b.opens end
	local la, lb = Level(a.id), Level(b.id)
	if la ~= lb then return la < lb end
	return a.id < b.id
end

function Must.List()
	if made.version == L.version and made.stamp == L.stamp and made.level == L.Level() then return now, later end
	made.version, made.stamp, made.level = L.version, L.stamp, L.Level()
	now, later = {}, {}
	local level, parts = L.Level() or 1, {}
	for _, goal in ipairs(Goals()) do
		local next = Next(goal)
		if next then
			next.words, next.why, next.sign = goal.words, goal.why, goal.sign
			next.chain, next.weekly = goal.chain, goal.weekly
			local quest = D.Quest(next.id)
			next.opens = math.max(quest.minLevel or 0, 1)
			local soon = next.state ~= "yet" or next.opens <= level + SOON
			local into = soon and now or later
			into[#into + 1] = next
		end
	end
	table.sort(now, Order)
	table.sort(later, Order)
	for i = 1, #now do
		local each = now[i]
		parts[#parts + 1] = each.id .. each.state .. each.step
	end
	parts[#parts + 1] = "|"
	for i = 1, #later do
		local each = later[i]
		parts[#parts + 1] = each.id .. each.state .. each.step
	end
	parts[#parts + 1] = "|"
	sig = table.concat(parts, ",")
	return now, later
end

function Must.Sig()
	Must.List()
	return sig
end
