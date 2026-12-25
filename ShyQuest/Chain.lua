-- Follows one quest chain: a guide written from the quest data that replaces yours until the chain is done.
-- It's a run, like a dungeon's quests: Run.lua saves it and Guide.lua makes it current. The card, the Quests
-- window and the trail take the chain's color meanwhile.
--
--   Chain.Of(id) -> { id, ... }           the quests before this one, itself, then the ones after
--   Chain.Steps(ids) -> { { id, name, level, state } }   the ones that are yours, in order. Quests that share a
--                                         name count as one step, unless one follows the other.
--                                         state: "done", "log", "available" or "yet"
--   Chain.Start({ words, quests, weekly, color }) -> started    false, with a chat line, when nothing is left
--   Chain.Stop()                          back to your guide
--   Chain.Doing() -> words or nil         the chain you're following
--   Chain.Make(spec) -> guide or nil      Run.lua calls it again after a reload, with the spec it saved
--   Chain.Color() -> { r, g, b }          the followed chain's color, else Chain.COLOR
-- Bus: SHY_QUEST_CHAIN (words | nil) when one starts or ends.

local _, ns = ...
local T = ns.T
local D, L = ns.Data, ns.Log
local C = Shy.UI.colors

local Chain = {}
ns.Chain = Chain

Chain.COLOR = { C.alert[1], C.alert[2], C.alert[3] }
local DEPTH = 30                 -- most quests walked in each direction
local GROUP = "Quest chain"      -- part of the key the guide's progress is saved under
local ORDER = { done = 4, log = 3, available = 2, yet = 1 }
local NONE = {}

-- nil for a quest that isn't yours or can't be taken any more.
local function State(quest)
	if not L.ForMe(quest) then return nil end
	if L.Done(quest.id) then return "done" end
	if L.Has(quest.id) then return "log" end
	local state = ns.Why.Standing(quest)
	return (state == "available" or state == "yet") and state or nil
end

function Chain.Of(id)
	local out, seen = {}, {}
	local function Back(quest, depth)
		if not quest or seen[quest.id] or depth > DEPTH then return end
		seen[quest.id] = true
		for _, before in ipairs(quest.preGroup or NONE) do Back(D.Quest(before), depth + 1) end
		-- Any one of these is enough: take the first that's yours.
		for _, before in ipairs(quest.preSingle or NONE) do
			local other = D.Quest(before)
			if other and L.ForMe(other) then
				Back(other, depth + 1)
				break
			end
		end
		out[#out + 1] = quest.id
	end
	local quest = D.Quest(id)
	Back(quest, 1)
	local steps = 0
	while quest and quest.next and quest.next > 0 and not seen[quest.next] and steps < DEPTH do
		quest = D.Quest(quest.next)
		if quest then
			seen[quest.id] = true
			out[#out + 1] = quest.id
		end
		steps = steps + 1
	end
	return out
end

-- Whether quest b needs quest a first.
local function Leads(a, b)
	if a.next == b.id then return true end
	local pre = b.preSingle
	if pre then
		for i = 1, #pre do
			if pre[i] == a.id then return true end
		end
	end
	pre = b.preGroup
	if pre then
		for i = 1, #pre do
			if pre[i] == a.id then return true end
		end
	end
	return false
end

function Chain.Steps(ids)
	local out, at = {}, {}
	for _, id in ipairs(ids or NONE) do
		local quest = D.Quest(id)
		local state = quest and State(quest)
		if state then
			local had = at[quest.name]
			-- "The People's Militia" is three quests in a row: three steps.
			local other = had and D.Quest(out[had].id)
			if other and (Leads(other, quest) or Leads(quest, other)) then had = nil end
			if not had then
				out[#out + 1] = { id = id, name = quest.name, state = state, level = quest.level > 0 and quest.level or quest.minLevel }
				at[quest.name] = #out
			elseif ORDER[state] > ORDER[out[had].state] then
				-- The same quest offered in several towns is one step: keep the one furthest along.
				out[had].id, out[had].state = id, state
			end
		end
	end
	return out
end

function Chain.Make(spec)
	if not (spec and ns.Run and ns.Run.Written) then return nil end
	local steps = Chain.Steps(spec.quests)
	-- A weekly offers one of its quests each week.
	if spec.weekly then
		local now
		for _, step in ipairs(steps) do
			if step.state ~= "done" and (not now or ORDER[step.state] > ORDER[now.state]) then now = step end
		end
		steps = { now }
	end
	local raws, ids, phases, quests = {}, {}, {}, {}
	local low, high
	for n, step in ipairs(steps) do
		quests[#quests + 1] = step.id
		if step.level and step.level > 0 then
			low, high = math.min(low or step.level, step.level), math.max(high or step.level, step.level)
		end
		if step.state ~= "done" then
			local quest = D.Quest(step.id)
			for _, written in ipairs(ns.Run.Written(quest, step.state == "log" and { accept = true } or {})) do
				raws[#raws + 1] = written[2]
				ids[#ids + 1] = "chain-" .. written[1] .. "-" .. step.id
				phases[#raws] = n
			end
		end
	end
	if #raws == 0 then return nil end
	return { name = spec.words, group = GROUP, cond = "", raw = raws, ids = ids, steps = {}, next = {}, internal = true,
		run = "chain:" .. spec.words, chain = true, title = spec.words, quests = quests, phases = phases, count = #steps,
		low = low or 0, high = high or 0, theme = { color = spec.color or Chain.COLOR }, picture = false,
		doneWords = "|cffffffff%s|r is done. Back to your guide." }
end

function Chain.Doing()
	local run = ns.char and ns.char.guide and ns.char.guide.run
	return type(run) == "table" and type(run.chain) == "table" and run.chain.words or nil
end

function Chain.Color()
	local run = ns.char and ns.char.guide and ns.char.guide.run
	local own = type(run) == "table" and type(run.chain) == "table" and run.chain.color
	return type(own) == "table" and own or Chain.COLOR
end

-- Colors the trail and tells the bus, only when the followed chain changed.
local worn
local function Wear()
	local doing = Chain.Doing()
	if doing == worn then return end
	worn = doing
	Shy.Maps.SetTrail(doing and Chain.Color() or nil)
	if ns.ApplyPins then ns.ApplyPins(true) end
	Shy:Fire("SHY_QUEST_CHAIN", doing)
end
-- SHY_DUNGEON_RUN fires for chain runs too. The route's first pass catches a chain kept over a reload.
Shy:On("SHY_DUNGEON_RUN", Wear)
ns.OnRoute(function() Wear() end)

function Chain.Start(spec)
	if not (ns.Run and ns.Run.Begin and ns.char) then return false end
	local saved = { words = spec.words, quests = spec.quests, weekly = spec.weekly or nil, color = spec.color or nil }
	local guide = ns.Run.Begin("chain:" .. spec.words, function() return Chain.Make(saved) end, saved)
	if not guide then
		T:Print(("nothing is left to do for |cffffffff%s|r."):format(spec.words))
		return false
	end
	Wear()
	T:Print(("following |cffffffff%s|r. Your guide picks up where you left off once it's done."):format(spec.words))
	return true
end

function Chain.Stop()
	if Chain.Doing() and ns.Run then ns.Run.Stop() end
	Wear()
end
