-- A quest chain followed: its quests' steps as a guide of its own that stands in for yours until they are done. It
-- is a run, as a dungeon's quests are: Run.lua keeps it and Guide.lua makes it current. The steps are written from
-- the quest data: pick it up, do what it asks, hand it in, each quest after what it waits on. While it lasts the
-- card, the Quests window and the trail wear the chain's gold, and the card's banner has the way back.
--
--   Chain.Of(id) -> { id, ... }           a quest's chain: what it waits on, itself, then what it leads to
--   Chain.Steps(ids) -> { { id, name, level, state } }   its quests that are yours, one a name, in order.
--                                         state: "done", "log", "available" or "yet"
--   Chain.Start({ words, quests, weekly, color }) -> started    follow it (nothing left of it: says so);
--                                         color = { r, g, b }: a wash of its own (your pet's chain, in your class's)
--   Chain.Stop()                          back to your guide
--   Chain.Doing() -> words or nil         the chain followed now
--   Chain.Make(spec) -> guide             its guide (Run.lua asks, a reload after it began)
--   Chain.COLOR                           what wears a chain is washed in, unless it has a color of its own
--   Chain.Color() -> { r, g, b }          what wears the chain followed now is washed in
-- Bus: SHY_QUEST_CHAIN (words | nil) as one is begun or ended.

local _, ns = ...
local T = ns.T
local D, L = ns.Data, ns.Log
local C = Shy.UI.colors

local Chain = {}
ns.Chain = Chain

Chain.COLOR = { C.alert[1], C.alert[2], C.alert[3] }
local DEPTH = 30                 -- quests followed back and on from one
local GROUP = "Quest chain"      -- the guide's group: its saved place has a key of its own
local ORDER = { done = 4, log = 3, available = 2, yet = 1 }
local NONE = {}

-- How a quest stands with you: "done", "log", "available", "yet"; nil for one that isn't yours or can't be had.
local function State(quest)
	if not L.ForMe(quest) then return nil end
	if L.Done(quest.id) then return "done" end
	if L.Has(quest.id) then return "log" end
	if ns.Why then
		local state = ns.Why.Standing(quest)
		if state == "available" or state == "yet" then return state end
		return nil
	end
	return L.CanStart(quest) and "available" or "yet"
end

function Chain.Of(id)
	local out, seen = {}, {}
	local function Back(quest, depth)
		if not quest or seen[quest.id] or depth > DEPTH then return end
		seen[quest.id] = true
		for _, before in ipairs(quest.preGroup or NONE) do Back(D.Quest(before), depth + 1) end
		-- (One of these will do: the first that is yours.)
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

-- Whether quest b waits on quest a.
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
			-- (Two of one name, one after the other, are two steps: "The People's Militia", three times over.)
			local other = had and D.Quest(out[had].id)
			if other and (Leads(other, quest) or Leads(quest, other)) then had = nil end
			if not had then
				out[#out + 1] = { id = id, name = quest.name, state = state, level = quest.level > 0 and quest.level or quest.minLevel }
				at[quest.name] = #out
			elseif ORDER[state] > ORDER[out[had].state] then
				-- (A quest given in several towns is one step: the one you did or hold, else the first you can take.)
				out[had].id, out[had].state = id, state
			end
		end
	end
	return out
end

function Chain.Make(spec)
	if not (spec and ns.Run and ns.Run.Written) then return nil end
	local steps = Chain.Steps(spec.quests)
	-- (A weekly's quests are one a week: whichever is yours now.)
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

-- The trail in the chain's color while one is followed, and word of it to whoever else wears it.
local worn
local function Wear()
	local doing = Chain.Doing()
	if doing == worn then return end
	worn = doing
	Shy.Maps.SetTrail(doing and Chain.Color() or nil)
	if ns.ApplyPins then ns.ApplyPins(true) end
	Shy:Fire("SHY_QUEST_CHAIN", doing)
end
Chain.Wear = Wear
-- (A run begun or over, a chain's or a dungeon's; and as the route is first made, one kept from before a reload.)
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
