-- Quests worth doing on any route: first mount, attunements, class quests that teach a spell, weeklies at 60
-- (Data/MustDo.lua). Each goal is a chain of quests. The finder lists each goal's next quest above a zone's.
-- A goal is dropped once any of its last quests is done, or when nothing left in it can be yours. Weeklies stay.
--
--   Must.List() -> now, later   now: goals you hold, can take, or can within SOON levels. later: the rest.
--                               Cached until the log or your level changes, then made of new tables. Each entry:
--                                 id, state      the next quest, and "log", "available" or "yet"
--                                 step, steps    how far along the chain that is
--                                 opens          the level the quest needs
--                                 words, why, sign, chain, weekly   the goal's (sign is a Shy.Hover glyph)
--   Must.Sig()                  both lists as a string, to compare with the last one you drew

local ADDON, ns = ...
local D, L = ns.Data, ns.Log

local Must = {}
ns.Must = Must

local SOON = 3      -- levels
local ORDER = { log = 1, available = 2, yet = 3 }

local goals        -- parsed once: { words, why, sign, ends = { id... }, chain = { id... }, weekly }
local now, later, sig = {}, {}, ""
local made = {}    -- cache key of the lists: version, stamp, level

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

-- The goal's next quest: the first you hold, else the first you can take, else the first still to come.
-- nil when the goal is done or can't be yours.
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
	local list = ns.Chain.Steps(goal.chain)
	local best, finished = nil, 0
	for i = 1, #list do
		local step = list[i]
		local state = step.state
		if state == "done" then
			finished = finished + 1
		elseif not best or ORDER[state] < ORDER[best.state] then
			best = { id = step.id, state = state, name = step.name }
		end
	end
	if not best then return nil end
	best.steps, best.step = #list, math.min(finished + 1, #list)
	return best
end

local function Level(id)
	local quest = D.Quest(id)
	return quest and (quest.level > 0 and quest.level or quest.minLevel) or 0
end

local function Order(a, b)
	if a.state ~= b.state then return ORDER[a.state] < ORDER[b.state] end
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
