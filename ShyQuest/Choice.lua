-- Choosing what the guide does next
-- A far trip that pays poorly waits. Each time the route is built for a change, the place the guide leads to is
-- weighed (Weigh.lua) against fighting where you stand. A poor one is set aside (Aside.lua) and the next step
-- leads. Nothing is said: what waits is listed under the guide's steps, each with a way to do it now.
--   A place is a hub: the guide's leading step and the steps after it at the same spot, up to the first step
--     somewhere else. Steps that only travel there are looked past, and done with it when it is set aside.
--   Only a far trip is weighed (WEIGHTS.far), and only on travel that is known for sure. A journey still being
--     worked out decides nothing: it is weighed when it is known.
--   Never set aside: a timed quest, an escort you are walking, a class quest, a must-do, a dungeon's steps,
--     anything you took, pinned or asked for, the last thing the guide has.
--   A quest that opens others is weighed with the rest of its chain, at your level now: what the quests it opens
--     pay and what they take, the way from each hand-in to the next giver among it (Chain). One counts while it
--     could be yours, pays its full XP and is no more than WEIGHTS.chain_ahead levels above you; one above your
--     reach is reckoned as you will do it then. So a first quest that pays little is worth its trip for what
--     comes after it, and a chain you have outgrown (after a dungeon run, say) is set aside like any other trip.
--   It comes back when you are near it, when the guide leads near it, when it is worth the trip after all,
--     when the log is nearly full and it is a hand-in, or when the guide has nothing else left. At a level to
--     reach first, the best of them comes back at the ordinary bar. It is let go when its quest is lost,
--     outgrown or on another guide.
--   Then the guide's order is weighed too (WEIGHTS.ahead: how many places ahead are read; 0: none of this).
--     A place ahead is free when everything there can be done now: its quests are offered to you, its work and
--     hand-ins are for quests you hold. The place the guide leads to, the free ones ahead and the ones that
--     wait for later are ranked together. The lead keeps its place unless a free one ahead pays
--     WEIGHTS.switch_over times its share or more. Then the lead waits ("later"), with every free place
--     between that isn't on the way. One that waits for later comes back when it ranks best, when you or the
--     guide come near it, at a level to reach first, or when nothing else is left.
--   A guide joined with no place saved is read whole that once, so it opens on the best free place near you.
--   Each is ranked by what it pays over the way there from where you stand and its work. The straight line
--     says which could win; journeys are asked for the best three of those: six new ones a decision at most.
--   A fight three or more levels above you is never led to (Route.lua's rule, R.SteepOf). Its quest waits for
--     the level it is in reach from ("level"), whatever the setting says of trips, a class quest too. Only what
--     you took, pinned or asked for stays, and a dungeon's steps, a timed quest and an escort you are walking.
--     It is back at that level and not before. While one waits the guide ends on a step of ours: fight on to
--     the lowest level that brings something back. So the rest of the guide comes first and the guide never
--     ends with something waiting. That step borrows a place to fight from the guide's own, when one is near.
--
--   Choice.Me() -> me                          who you are, as Weigh reads it: { level, floor }
--   Choice.Hub(whole) -> hub | nil, why        the place the guide leads to. nil: nothing to weigh (why: "other",
--                                              "gate", or nil for no guide step). whole: read past a near one too.
--                                              hub.next: the first place after it; hub.after: the first step
--                                              left to lead with its quests set aside
--   Choice.Of(hub, to) -> choice | nil, why    the hub as Weigh reads it. to: where you go after it (a place);
--                                              false: back where you stand; true: nowhere, the way there
--                                              alone; nil: where the guide goes next.
--                                              nil: not known (why: "pay", "travel")
--   Choice.Fixed(hub) -> why | nil             why a hub is never set aside
--   Choice.Travel(c, n, w, toC, toN, toW) -> seconds, final, working
--   Choice.Ahead(count, span) -> hubs          the places after the lead, in the guide's order, up to `count` free
--                                              ones within `span` steps. hub.free: all of it can be done now
--   Choice.Decide(held) -> changed             weighs once. held: only a walk changed (decides nothing new)
--   Choice.Pending() -> bool                   the last choosing waits on a journey: the next build chooses again
--   Choice.Before(guide)                       before the guide is read: what waited for a level you have
--                                              reached is back, and the step to fight on at is kept
--   Choice.Joined(guide)                       a guide was joined with no place saved
--   Choice.Now(quest)                          "Do it now": it is back, and stays
--   Choice.List(all) -> rows                   what waits on this guide: { quest, why, index, level, title, words }.
--                                              Without `all`, a quest you never took that waits for later or for
--                                              a level is left out
--   Choice.Switched()                          the setting changed

local _, ns = ...
local T = ns.T
local D, W, L, G, R = ns.Data, ns.World, ns.Log, ns.Guide, ns.Route
local Weigh, Aside = ns.Weigh, ns.Aside

local Choice = {}
ns.Choice = Choice

-- (Read each time: the numbers may be changed after the addon loads.)
local function Weights() return ns.data.weights end

local NONE = {}
local K = {
	same = 150,      -- yards: steps this near each other are one place
	ahead = 12,      -- steps read for a hub and where the guide goes after it
	span = 60,       -- steps read past the lead for the places ahead
	whole = 600,     -- ... and for a guide just joined
	finals = 3,      -- places asked their journeys in one decision: the best by the straight line
	waits = 6,       -- places that wait for later weighed in one decision: the nearest
	journeys = 6,    -- new journeys asked in one decision's choosing, at most
	slack = 0.8,     -- of what a place must pay: under this by the straight line, it isn't asked its journeys
	works = { "complete", "collect" },
	near = 0.5,      -- of WEIGHTS.far as the crow flies: this near is a short trip whatever the ground says
	handle = 20,     -- seconds to take a quest or hand it in
	cell = 60,       -- yards: a kept journey is found again from this near
	most = 60,       -- journeys kept
	chains = 60,     -- places whose chains are kept
	rounds = 4,      -- hubs set aside in one go, at most
	turns = 2,       -- times one quest is set aside in a session, at most
	room = 2,        -- free places in the quest log, or fewer: a hand-in set aside comes back
	holds = 16,      -- steps that wait for a level in one go, at most
	gate = "level-wait",   -- the id of the step that fights on to a level
	camp = 2,        -- of WEIGHTS.far as the crow flies: a place to fight on at is borrowed from this near
	-- What a kill pays: a creature of your level, a little more for each level above, less below.
	kill = { base = 45, level = 5, above = 0.05, most = 4, elite = 2,
		spread = { { 8, 5 }, { 10, 6 }, { 12, 7 }, { 16, 8 }, { 20, 9 }, { 30, 11 } }, wide = 12 },
	asks = { "accept", "complete", "turnin", "collect" },
}
-- A quest's work, and which number of the line is the quest. Lines that only go somewhere.
local WORK = { accept = 1, turnin = 1, complete = 1, collect = 3 }
local WAY = { ["goto"] = true, zone = true, subzone = true, fly = true }
local WORDS = { poor = "Far for what it pays", later = "Better later", stock = "The vendor was out", other = "Waiting for now",
	level = "From level %d" }
-- Why a quest waits by this file's doing.
local OURS = { poor = true, later = true }

local was = {}               -- quest -> "near" or "taken": how it came back this session
local turns = {}             -- quest -> times set aside this session
local just = {}              -- quest -> true: set aside in this very weighing
local barred = {}            -- a hub's key -> true: it couldn't be made to lead this session
local led                    -- the hub taken last, by its key
local aim                    -- the hub chosen over the guide's order last, by its key
local pending = false        -- a journey was still being worked out: weigh again when it is known
local budget                 -- new journeys left to ask, while choosing. nil: as many as are needed
local legs = { gen = -1, n = 0 }
local must                   -- quest -> true: on the way to a must-do
local gates = {}             -- guide -> { index, level, step, tried }: the step added at its end to fight on at
local camps = {}             -- guide -> its own places to fight on at: { to, at, elements } each

function Choice.On()
	return T.db ~= nil and T.db.guide.aside ~= false
end

function Choice.Me()
	local level = L.Level()
	-- (What fighting on pays at your level, where the data says. Without it Weigh guesses by level.)
	return { level = level, floor = D.Fighting and D.Fighting(level, L.Class()) or nil }
end

-- Travel

local function Known()
	-- (Told of one asked again and known since, nothing waits: no new build.)
	if not K.waiting then return end
	K.waiting = false
	pending = true
	ns.RefreshRoute("a trip to weigh")
end
K.opts = { done = Known }

-- Seconds from one place to another, whether that is final, and whether it is still being worked out.
-- Without ShyWay: the straight line at your pace, on one continent.
function Choice.Travel(continent, north, west, toContinent, toNorth, toWest)
	local Way = Shy.Way
	if Way.missing then
		if continent ~= toContinent then return nil, false, false end
		return W.Between(north, west, toNorth, toWest) / Way.Pace(), true, false
	end
	if legs.gen ~= R.forgotten or legs.n > K.most then legs = { gen = R.forgotten, n = 0 } end
	local key = ("%d:%d:%d:%d:%d:%d"):format(continent, math.floor(north / K.cell), math.floor(west / K.cell),
		toContinent, math.floor(toNorth / K.cell), math.floor(toWest / K.cell))
	local kept = legs[key]
	if kept then return kept, true, false end
	-- Stop before starting a second journey in the same turn once the turn budget is spent.
	if K.over and K.asked and K.over() then
		K.stopped = true
		return nil, false, true
	end
	K.asked = true
	if budget then
		if budget <= 0 then return nil, false, false end
		budget = budget - 1
	end
	local from, to = Way.Place(continent, north, west), Way.Place(toContinent, toNorth, toWest)
	local journey, state, paused = Way.Journey(from, to, K.opts)
	-- (Stopped on its own time, it goes on when asked again. One that waits on the ground is told of: Known.)
	-- (In a build in turns, not past the turn: K.stopped, and the choosing asks it again in the next one. Choose. The
	-- asks it took count over the turns: legs.tries.)
	local again = legs.tries and legs.tries[key] or 0
	while state == "working" and paused and again < R.JOURNEY_PAUSES do
		if K.over and K.over() then
			K.stopped = true
			legs.tries = legs.tries or {}
			legs.tries[key] = again + 1
			if budget then budget = budget + 1 end
			return nil, false, true
		end
		again = again + 1
		journey, state, paused = Way.Journey(from, to, K.opts)
	end
	if legs.tries then legs.tries[key] = nil end
	if state == "working" then K.waiting = true end
	if journey and state == nil then
		legs[key], legs.n = journey.seconds, legs.n + 1
		return journey.seconds, true, false
	end
	return journey and journey.seconds or nil, false, state == "working"
end

-- From where you stand.
local function From(place)
	return Choice.Travel(W.continent, W.north, W.west, place.continent, place.north, place.west)
end

-- Seconds as the crow flies between two places of one continent. nil across the sea.
local function Crow(a, b)
	if a.continent ~= b.continent then return nil end
	return W.Between(a.north, a.west, b.north, b.west) / Shy.Way.Pace()
end

local function Near(seconds)
	return seconds ~= nil and seconds <= K.near * Weights().far
end

local function Here()
	return { continent = W.continent, north = W.north, west = W.west }
end

-- Whether a place is on the way somewhere: near you, near where you go, or little out of the way between.
local function Along(place, here, to)
	local first, last = Crow(here, place), Crow(to, place)
	if Near(first) or Near(last) then return true end
	local straight = Crow(here, to)
	return first ~= nil and last ~= nil and straight ~= nil and Near(first + last - straight)
end

-- Reading the guide

-- A step's first place, in world yards.
local function Spot(step)
	for _, element in ipairs(step.elements) do
		local at = element.command == "goto" and G.lib.Place(element)
		if at and at.north then return at end
	end
end

local function Same(hub, at)
	return at.continent == hub.continent and W.Between(hub.north, hub.west, at.north, at.west) <= K.same
end

-- The quest a part of a step works on.
local function QuestOf(part)
	local at = WORK[part.element.command]
	local quest = at and G.lib.Ids(part.element)[at]
	return quest and quest > 0 and quest or nil
end

-- What a step still to do is: "work" (quests' work alone, at a place), "way" (only the way somewhere), "gate" (a
-- level to reach), "other" (anything else). Then its place and its work: { quest, command, element } each.
local function Read(guide, index)
	local step = G.Step(guide, index)
	if not step or not G.Wanted(step) or G.lib.Side(step) then return nil end
	local state, parts = G.lib.Evaluate(guide, step, nil, "scratch")
	if state ~= "todo" then return nil end
	local work, way, gate, other
	for _, part in ipairs(parts) do
		if part.can and not part.done and not part.dropped then
			local command = part.element.command
			local quest = QuestOf(part)
			if quest then
				work = work or {}
				work[#work + 1] = { quest = quest, command = command, element = part.element }
			elseif WAY[command] then
				way = true
			elseif command == "xp" then
				gate = true
			else
				other = true
			end
		end
	end
	local at = Spot(step)
	if other or (work and (gate or not at)) then return "other", at, work end
	if work then return "work", at, work end
	if gate then return "gate", at end
	if way then return "way", at end
	return nil
end

-- What you asked for by hand ("Do it now"), by quest.
local function Marks()
	return ns.char and type(ns.char.doNow) == "table" and ns.char.doNow or nil
end

-- The level a line of a step waits for: what it has you fight is out of your reach until then (Route.lua,
-- Steep). nil: nothing of it is, or it is no fight.
local function High(each)
	if not R.SteepOf then return nil end
	local steep, from
	if each.command == "complete" then
		steep, from = R.SteepOf(each.quest, G.lib.Objective(each.element))
	elseif each.command == "collect" then
		steep, from = R.SteepFor(G.lib.Ids(each.element)[1], each.quest)
	elseif each.command == "turnin" then
		-- (A hand-in of one still open: what is left of it to fight.)
		local entry = L.entries[each.quest]
		if entry and not entry.complete then steep, from = R.SteepOf(each.quest) end
	end
	return steep and from > L.Level() and from or nil
end

-- Whether a quest at a step is yours to judge, or can't wait: you took it, pinned it or asked for it, it runs
-- on a clock, or you are walking its escort.
local function Chosen(guide, index, quest)
	if R.TakenAt(index, guide) or quest == R.Singled() then return true end
	local marks = Marks()
	if (marks and marks[quest]) or (ns.Plan and ns.Plan.Picked(quest)) then return true end
	if L.Clock(quest) then return true end
	return ns.Escort ~= nil and ns.Escort.Walking() == quest
end

-- The level a line waits for, where it is one the guide holds back: not a dungeon's, not one of yours.
local function Waits(guide, index, each)
	if G.Dungeon(index, guide) or Chosen(guide, index, each.quest) then return nil end
	return High(each)
end

local function Add(hub, index, work)
	hub.steps[#hub.steps + 1] = index
	for _, each in ipairs(work) do
		local quest = hub.quests[each.quest]
		if not quest then
			quest = { first = index, steps = 0, work = {} }
			hub.quests[each.quest] = quest
			hub.list[#hub.list + 1] = each.quest
		end
		if quest.last ~= index then quest.last, quest.steps = index, quest.steps + 1 end
		quest.work[#quest.work + 1] = each
	end
	if G.Dungeon(index, hub.guide) then hub.dungeon = true end
end

local function NewHub(guide, index, at)
	return { guide = guide, index = index, steps = {}, way = {}, list = {}, quests = {},
		continent = at.continent, north = at.north, west = at.west }
end

-- The step the guide itself is on.
local function Place(guide)
	local main = G.active[1]
	if not main or main.side or (main.guide and main.guide ~= guide) then return nil end
	return main.first and G.lib.Saved(guide).floor or main.step.index
end

-- Whether a step past the hub is left to lead with the hub's quests set aside.
local function Other(hub, kind, work)
	if kind ~= "work" then return true end
	for _, each in ipairs(work) do
		if not hub.quests[each.quest] then return true end
	end
	return false
end

-- The hub from a step on. quick: a near one is given back as soon as it is found (hub.near).
local function Gather(guide, from, quick)
	local hub, closed, past
	local way = {}
	for index = from, math.min(#guide.raw, from + K.ahead) do
		local kind, at, work = Read(guide, index)
		if kind and not hub then
			if kind == "way" then
				way[#way + 1] = index
			elseif kind == "work" then
				hub = NewHub(guide, index, at)
				hub.way = way
				Add(hub, index, work)
				if quick and Near(Crow(Here(), hub)) then
					hub.near = true
					return hub
				end
			else
				return nil, kind
			end
		elseif kind and not closed and kind == "work" and Same(hub, at) then
			Add(hub, index, work)
		elseif kind then
			closed = true
			if kind == "way" then
				-- (The way on from it: nowhere the guide stays.)
				if not past then hub.way[#hub.way + 1] = index end
			else
				past = true
				if at and not hub.next then
					hub.next = { index = index, continent = at.continent, north = at.north, west = at.west }
				end
				if not hub.after and Other(hub, kind, work) then hub.after = index end
			end
			if hub.next and hub.after then break end
		end
	end
	return hub
end

function Choice.Hub(whole)
	local guide = ns.Following() and G.current
	local from = guide and not guide.run and W.Known() and Place(guide)
	if not from then return nil end
	return Gather(guide, from, not whole)
end

-- A place's work that is set aside: the steps there, from one on, with work of the quests `waits`.
local function Waiting(guide, from, at, waits)
	local hub = NewHub(guide, from, at)
	for index = from, math.min(#guide.raw, from + K.ahead) do
		local step = G.Step(guide, index)
		local spot = step and G.Wanted(step) and Spot(step)
		if spot and Same(hub, spot) then
			local _, parts = G.lib.Evaluate(guide, step, nil, "scratch")
			local work
			for _, part in ipairs(parts) do
				local quest = part.dropped and QuestOf(part)
				if quest and waits[quest] then
					work = work or {}
					work[#work + 1] = { quest = quest, command = part.element.command, element = part.element }
				end
			end
			if work then Add(hub, index, work) end
		end
	end
	return hub.steps[1] and hub or nil
end

-- Whether a quest is offered to you now: what it asks first is done, your level fits, and it isn't too high.
-- (A giver the data doesn't know is no reason: the guide knows where it is taken.)
local function Offered(data)
	for _, miss in ipairs(L.Missing(data)) do
		if miss.what ~= "giver" then return false end
	end
	return (R.Worth(data)) == true
end

-- Whether a line of a place's work can be done now. A quest the place gives first counts as held.
local function Free(hub, each, index)
	local quest, command = each.quest, each.command
	if command == "accept" then
		local data = D.Quest(quest)
		return data ~= nil and Offered(data)
	end
	local entry = L.entries[quest]
	if not entry and not hub.gives[quest] then return false end
	if command ~= "turnin" then return true end
	if entry and entry.complete then return true end
	-- A hand-in of one not finished: everything it still asks is done at this very place first.
	local asks = G.Asks(hub.guide)
	local here = false
	for _, name in ipairs(K.works) do
		for _, at in ipairs(asks[name][quest] or NONE) do
			if at <= index and G.State(at) == "todo" then
				local inside = false
				for _, step in ipairs(hub.steps) do inside = inside or step == at end
				if not inside then return false end
				here = true
			end
		end
	end
	return here
end

-- Whether a line that can't be done now would wait with the quests passed by: one of them, or a quest that
-- only opens once one of them is handed in.
local function Falls(each, passed)
	if passed[each.quest] then return true end
	local data = each.command == "accept" and D.Quest(each.quest)
	if not data then return false end
	for _, before in ipairs(data.preGroup or NONE) do
		if passed[before] and L.Unmet(data, before) then return true end
	end
	local all = data.preSingle ~= nil
	for _, before in ipairs(data.preSingle or NONE) do
		if L.Done(before) or not passed[before] then all = false end
	end
	return all
end

-- The places after a hub, in the guide's order: up to `count` free ones within `span` steps. hub.free: all of
-- it can be done now. hub.frees: the quests whose lines there can. hub.highs: the quests there that would wait
-- for a level, and which. It ends at a step that is no quest's work, and at a place that can't be done now and
-- wouldn't wait with what is passed by.
local function Ahead(guide, lead, count, span)
	local out, found = {}, 0
	local passed = {}
	for _, quest in ipairs(lead.list) do passed[quest] = true end
	local from = lead.steps[#lead.steps] + 1
	local hub, open
	local ways = {}
	local function Next(index, at)
		for _, each in ipairs(out) do
			if not each.next then each.next = { index = index, continent = at.continent, north = at.north, west = at.west } end
		end
	end
	for index = from, math.min(#guide.raw, from + span) do
		-- (In a build in turns it stops here when the turn is spent: Choose.)
		if index > from then ns.Pause("ahead") end
		local kind, at, work = Read(guide, index)
		if kind == "way" then
			ways[#ways + 1] = index
			open = false
		elseif kind == "work" then
			if not (hub and open and Same(hub, at)) then
				if hub and hub.free then found = found + 1 end
				Next(index, at)
				if found >= count then return out end
				hub = NewHub(guide, index, at)
				hub.way, ways = ways, {}
				hub.free, hub.frees, hub.gives, hub.after = true, {}, {}, lead.index
				out[#out + 1] = hub
				open = true
			end
			Add(hub, index, work)
			for _, each in ipairs(work) do
				local free = Free(hub, each, index)
				local high = free and Waits(guide, index, each)
				if high then
					-- (It would wait for its level when it led: hub.highs. Nothing ends here.)
					hub.free = false
					hub.highs = hub.highs or {}
					hub.highs[each.quest] = math.max(hub.highs[each.quest] or 0, high)
					hub.frees[each.quest] = nil
				elseif free then
					if not (hub.highs and hub.highs[each.quest]) then hub.frees[each.quest] = true end
					if each.command == "accept" then hub.gives[each.quest] = true end
				else
					hub.free = false
					if not Falls(each, passed) then
						-- (It would lead and couldn't be done: nothing past it can come first.)
						out[#out] = nil
						return out
					end
				end
			end
			for _, each in ipairs(work) do passed[each.quest] = true end
		elseif kind then
			if at then Next(index, at) end
			return out
		end
	end
	return out
end

function Choice.Ahead(count, span)
	local lead = Choice.Hub(true)
	if not lead then return {} end
	return Ahead(lead.guide, lead, count or Weights().ahead or 0, span or K.span)
end

-- Weighing

-- How many of a quest's steps are still to do, from a step on.
local function Left(guide, quest, from)
	local asks = G.Asks(guide)
	local seen, count = {}, 0
	local waits = Aside.Of(quest) ~= nil
	for _, name in ipairs(K.asks) do
		for _, index in ipairs(asks[name][quest] or {}) do
			if index >= from and not seen[index] then
				seen[index] = true
				local state = G.State(index)
				if state == "todo" or (waits and state == "skipped") then count = count + 1 end
			end
		end
	end
	return count
end

-- XP for a kill. mine: your level then (now if left out).
local function KillXP(level, elite, mine)
	mine = mine or L.Level()
	if not level or level <= 0 then return 0 end
	local kill = K.kill
	local xp = kill.base + kill.level * mine
	if level >= mine then
		xp = xp * (1 + kill.above * math.min(level - mine, kill.most))
	else
		local gray = mine > 5 and mine - math.floor(mine / 10) - 5 or 0
		if level <= gray then return 0 end
		local spread = kill.wide
		for _, step in ipairs(kill.spread) do
			if mine < step[1] then
				spread = step[2]
				break
			end
		end
		xp = xp * math.max(0, 1 - (mine - level) / spread)
	end
	return math.floor(xp * (elite and kill.elite or 1))
end

-- What an objective has you fight: its level, and whether it is elite. The quest's level where that isn't told.
local function Foe(quest, objective, data)
	local goal = L.Has(quest) and L.Goals(quest)[objective]
	local token = goal and goal.tokens[1] or data.goals[objective]
	local id = token and (token.kind == "c" or token.kind == "k") and token.id
	-- (Someone the quest only sends you to is no fight.)
	if id and D.Visits and D.Visits(quest, id) then return nil end
	local npc = id and D.Npc(id)
	if npc and (npc.maxLevel or 0) > 0 then
		return (npc.minLevel + npc.maxLevel) / 2, (npc.rank or 0) >= 1 and npc.rank <= 3
	end
	return data.level, false
end

-- The nearest place of a quest's givers or takers (data.starts, data.ends) to a place on its continent, and how
-- far it is in yards. nil where none of them stands there.
local function Nearest(tokens, near)
	local best, least
	for _, token in ipairs(tokens or NONE) do
		local thing = (token.kind == "n" or token.kind == "o") and D.Thing(token.kind, token.id)
		for _, place in ipairs(thing and thing.places or NONE) do
			for i = 1, place.dungeon and 0 or #place.points, 2 do
				local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
				local yards = continent == near.continent and W.Between(near.north, near.west, north, west)
				if yards and (not least or yards < least) then
					least, best = yards, { continent = continent, north = north, west = west }
				end
			end
		end
	end
	return best, least
end

-- What the quests a quest opens will pay, and what they take: XP and seconds. from: where the quest before is
-- handed in. seen: quests counted already, the hub's own among them. Only one that could be yours counts (L.Next),
-- that pays its full XP, and no more than WEIGHTS.chain_ahead levels above you. One above your reach is reckoned
-- as you will do it, at its level less WEIGHTS.chain_above. Its work is reckoned as a part's, with the straight
-- line from the hand-in before it to its giver at your pace. A giver with no place on that continent: not counted.
local function Chain(data, from, depth, seen)
	local weights = Weights()
	local mine = L.Level()
	local xp, seconds = 0, 0
	for _, id in ipairs(data.opens or NONE) do
		local after = not seen[id] and D.Quest(id)
		if after and L.Next(after) and after.level <= mine + weights.chain_ahead and L.Share(after.level) >= 1 then
			seen[id] = true
			local pays = after.xp or D.Reckoned(id)
			local giver, yards = Nearest(after.starts, from)
			if pays and giver then
				local at = math.max(mine, after.level - weights.chain_above)
				local work, kills = 2 * K.handle, 0
				for index = 1, #after.goals do
					work = work + (R.Effort(id, index) or 0)
					local level, elite = Foe(id, index, after)
					kills = kills + (R.Fights(id, index) or 0) * KillXP(level, elite, at)
				end
				xp = xp + pays + kills
				seconds = seconds + work + yards / Shy.Way.Pace()
				if depth < weights.chain_depth then
					local more, longer = Chain(after, Nearest(after.ends, giver) or giver, depth + 1, seen)
					xp, seconds = xp + more, seconds + longer
				end
			end
		end
	end
	return xp, seconds
end

-- The rest of each chain a hub's quests begin, by quest: { xp, seconds }. Kept while the log, your level, your
-- pace and the drops are the same.
local chains = { n = 0 }
local function Chains(hub)
	local pace = Shy.Way.Pace()
	if chains.stamp ~= L.stamp or chains.level ~= L.Level() or chains.pace ~= pace or chains.drops ~= D.dropsVersion
		or chains.n > K.chains then
		chains = { n = 0, stamp = L.stamp, level = L.Level(), pace = pace, drops = D.dropsVersion }
	end
	local key = G.KeyOf(hub.guide) .. ":" .. hub.index .. ":" .. table.concat(hub.list, ",")
	local kept = chains[key]
	if kept then return kept end
	kept = {}
	local seen = {}
	for _, quest in ipairs(hub.list) do seen[quest] = true end
	for _, quest in ipairs(hub.list) do
		local data = D.Quest(quest)
		if data and data.opens then
			local from = Nearest(data.ends, hub) or hub
			local xp, seconds = Chain(data, from, 1, seen)
			if xp > 0 then kept[quest] = { xp, seconds } end
		end
	end
	chains[key], chains.n = kept, chains.n + 1
	return kept
end

-- A quest's part of a hub, as Weigh reads it. nil: what it pays isn't known.
local function Part(hub, quest)
	local data = D.Quest(quest)
	local pays = data and L.Pays(data)
	-- (One with no XP number of its own: what it is reckoned to pay, at your level.)
	local reckoned = data and not pays and D.Reckoned and D.Reckoned(quest)
	if reckoned then pays = math.floor(reckoned * L.Share(data.level) + 0.5) end
	if not pays then return nil end
	local mine = hub.quests[quest]
	local kills, work = 0, 0
	for _, each in ipairs(mine.work) do
		if each.command == "complete" then
			local objective = G.lib.Objective(each.element)
			work = work + (R.Effort(quest, objective) or 0)
			kills = kills + (R.Fights(quest, objective) or 0) * KillXP(Foe(quest, objective, data))
		elseif each.command == "collect" then
			local item = G.lib.Ids(each.element)[1]
			local count = tonumber(G.lib.Args(each.element)[2]) or 1
			work = work + (R.EffortOf(item, count) or 0)
			kills = kills + (R.FightsOf(item, count) or 0) * KillXP(data.level, false)
		else
			work = work + K.handle
		end
	end
	local left = math.max(mine.steps, Left(hub.guide, quest, hub.index))
	local share = mine.steps / left
	-- (The rest of its chain, by the same share: this place is that much of the way to it.)
	local chain = Chains(hub)[quest]
	return { quest = quest, pays = pays * share, kills = kills, work = work,
		later = chain and chain[1] * share or 0, later_work = chain and chain[2] * share or 0 }
end

local function Pinned(hub)
	for _, index in ipairs(hub.steps) do
		if R.TakenAt(index, hub.guide) then return true end
	end
	local singled, marks = R.Singled(), Marks()
	for _, quest in ipairs(hub.list) do
		if quest == singled or (marks and marks[quest]) or (ns.Plan and ns.Plan.Picked(quest)) then return true end
	end
	return false
end

-- A part each quest of a hub. nil: what one of them pays isn't known.
local function Parts(hub)
	local parts = {}
	for i, quest in ipairs(hub.list) do
		parts[i] = Part(hub, quest)
		if not parts[i] then return nil end
	end
	return parts
end

-- A hub weighed along straight lines, at your pace: nothing is asked of the ground. `to` as Choice.Of has it.
-- nil across the sea, or with a pay that isn't known.
local function Straight(hub, to)
	local here = Here()
	local there = Crow(here, hub)
	local parts = there and Parts(hub)
	if not parts then return nil end
	local onward, direct = 0, 0
	if to == nil then to = hub.next end
	if to == false then
		onward = there
	elseif to and to ~= true then
		onward, direct = Crow(hub, to), Crow(here, to)
		if not onward then return nil end
	end
	return { there = there, onward = onward, direct = direct, parts = parts, begun = false, pinned = false, hub = hub }
end

function Choice.Of(hub, to)
	local parts = Parts(hub)
	if not parts then return nil, "pay" end
	local there, final, working = From(hub)
	if not final then
		pending = pending or working
		return nil, "travel"
	end
	local onward, direct = 0, 0
	if to == nil then to = hub.next end
	if to and to ~= true then
		onward, final, working = Choice.Travel(hub.continent, hub.north, hub.west, to.continent, to.north, to.west)
		if final then direct, final, working = From(to) end
		if not final then
			pending = pending or working
			return nil, "travel"
		end
	elseif to == false then
		onward = there
	end
	return { there = there, onward = onward, direct = direct, parts = parts, begun = ns.Carried() and true or false,
		pinned = not hub.waits and Pinned(hub), hub = hub }
end

local function Must(quest)
	if not must then
		must = {}
		for _, raw in ipairs(ns.data.mustDo or {}) do
			for id in ((raw.chain or "") .. "," .. (raw.ends or "")):gmatch("%d+") do must[tonumber(id)] = true end
		end
	end
	return must[quest] == true
end

function Choice.Fixed(hub)
	if hub.dungeon then return "dungeon" end
	for _, quest in ipairs(hub.list) do
		local data = D.Quest(quest)
		if L.Clock(quest) then return "timed" end
		if ns.Escort and ns.Escort.Walking() == quest then return "escort" end
		if data and data.classes then return "class" end
		if Must(quest) then return "must" end
		if (turns[quest] or 0) >= K.turns or was[quest] == "near" then return "back" end
	end
	if Pinned(hub) then return "pinned" end
	-- (Nothing else to lead: a trip is only set aside for something better.)
	if not hub.after then return "last" end
	return nil
end

-- Setting aside

local function Key(hub)
	return G.KeyOf(hub.guide) .. ":" .. hub.index
end

-- The place the guide leads to, weighed. True when it was set aside.
local function Lead(guide, me)
	local hub = Choice.Hub()
	if not hub then return false end
	if hub.near then
		led = Key(hub)
		return false
	end
	-- (The place chosen over the guide's order was weighed then: it isn't weighed away now.)
	if aim == Key(hub) then return false end
	if Choice.Fixed(hub) then return false end
	local choice = Choice.Of(hub)
	if not choice then return false end
	local taken = led == Key(hub)
	for _, quest in ipairs(hub.list) do taken = taken or was[quest] ~= nil end
	if Weigh.Take(choice, me, taken and "taken" or nil) then
		led = Key(hub)
		return false
	end
	for _, quest in ipairs(hub.list) do
		if Aside.Set(quest, "poor", hub.quests[quest].first) then
			turns[quest] = (turns[quest] or 0) + 1
			just[quest] = true
		end
	end
	-- (The steps that only went there are done with it: nothing sends you the way for nothing.)
	local saved = G.lib.Saved(guide)
	for _, index in ipairs(hub.way) do
		saved.done[index] = true
		saved.held[index] = nil
	end
	G.lib.Marked()
	return true
end

-- Coming back

local function Back(hub, how)
	-- (The last step first: each step reopened before the place becomes the place, so the earliest ends as it.)
	local order = {}
	for i, quest in ipairs(hub.list) do order[i] = quest end
	table.sort(order, function(a, b)
		local first, second = hub.quests[a].first, hub.quests[b].first
		if first ~= second then return first > second end
		return a > b
	end)
	for _, quest in ipairs(order) do
		was[quest] = how
		Aside.End(quest, true)
	end
	return true
end

-- Whether a hub would lead a quest too high for now, or a fight out of your reach.
local function Steep(hub)
	for _, quest in ipairs(hub.list) do
		local data = D.Quest(quest)
		if data and select(3, R.Worth(data)) ~= nil then return true end
		for _, each in ipairs(hub.quests[quest].work) do
			if High(each) then return true end
		end
	end
	return false
end

-- Where the guide leads now, and whether that is a level to reach first.
local function Leading(guide)
	local from = Place(guide)
	if not from then return nil, false end
	for index = from, math.min(#guide.raw, from + K.ahead) do
		local kind, at = Read(guide, index)
		if kind == "gate" then return at, true end
		if kind and kind ~= "way" then return at, false end
	end
	return nil, false
end

-- Whether the guide has no step of its own left to lead.
local function Spent(guide)
	for _, entry in ipairs(G.active) do
		if not entry.side and (not entry.guide or entry.guide == guide) then return false end
	end
	return true
end

-- A hand-in the log holds: handing it in makes room.
local function HandsIn(hub)
	for _, quest in ipairs(hub.list) do
		if L.Has(quest) then
			for _, each in ipairs(hub.quests[quest].work) do
				if each.command == "turnin" then return true end
			end
		end
	end
	return false
end

-- What is set aside here is looked at again. True when something came back or was let go. later: given the
-- places that wait for later and stay waiting ({ continent, north, west, index, waits, hub }): they are ranked
-- with the lead (Choose).
local function Returns(guide, me, later)
	local list = Aside.List()
	if not list[1] then return false end
	local changed, groups = false, {}
	for _, record in ipairs(list) do
		if OURS[record.why] then
			local quest = record.quest
			local data = D.Quest(quest)
			local step = record.here and record.index > 0 and G.Step(guide, record.index)
			local at = step and Spot(step)
			if not at or L.Lost(quest) or (data and L.Outgrown(data)) then
				Aside.End(quest)
				changed = true
			elseif not just[quest] then
				local group
				for _, each in ipairs(groups) do
					if each.why == record.why and Same(each, at) then group = each end
				end
				if not group then
					group = { continent = at.continent, north = at.north, west = at.west, index = record.index, waits = {},
						why = record.why }
					groups[#groups + 1] = group
				end
				group.index = math.min(group.index, record.index)
				group.waits[quest] = true
			end
		end
	end
	if not groups[1] then return changed end
	local here = Here()
	local to, gate = Leading(guide)
	local full = L.most ~= nil and (L.held or 0) >= L.most - K.room
	local spent = Spent(guide)
	local ranked = {}
	for _, group in ipairs(groups) do
		local near = Near(Crow(here, group)) or (to and Near(Crow(to, group)))
		-- (One that waits for later was worth the trip, only less than another: it is ranked with the lead, Choose.
		-- Its hub is read only when it is needed.)
		local hub = (group.why ~= "later" or spent or full or near) and Waiting(guide, group.index, group, group.waits)
		if hub then
			hub.waits = true
			group.hub = hub
			-- (Nothing else left to lead: what waits is all there is.)
			if spent or (full and HandsIn(hub)) then
				changed = Back(hub, "near")
			elseif near then
				changed = Back(hub, "near")
			elseif group.why == "later" then
				if later then later[#later + 1] = group end
			elseif hub.continent == here.continent then
				local choice = Choice.Of(hub, to or false)
				if choice and choice.there <= Weights().far then
					changed = Back(hub, "near")
				elseif choice and gate then
					ranked[#ranked + 1] = choice
				elseif choice and Weigh.Take(choice, me, "aside") then
					changed = Back(hub, "taken")
				end
			end
		elseif group.why == "later" and later then
			later[#later + 1] = group
		end
	end
	-- A level to reach first: the best of what waits, if it clears the bar and isn't too high for you.
	for _, rank in ipairs(Weigh.Rank(ranked, me)) do
		if rank.take and not Steep(rank.choice.hub) then
			return Back(rank.choice.hub, "taken")
		end
	end
	return changed
end

-- Lets go of what is over: a quest done since.
local function Tidy()
	Aside.Tidy()
	local marks = Marks()
	if not marks then return end
	for quest in pairs(marks) do
		if L.Done(quest) then marks[quest] = nil end
	end
	if next(marks) == nil then ns.char.doNow = nil end
end

-- Everything this file set aside is back.
local function Release()
	local changed = false
	local list = Aside.List()
	-- (The last step first, as Back has it.)
	table.sort(list, function(a, b)
		if a.index ~= b.index then return a.index > b.index end
		return a.quest > b.quest
	end)
	for _, record in ipairs(list) do
		if OURS[record.why] then
			Aside.End(record.quest, true)
			changed = true
		end
	end
	wipe(was)
	wipe(barred)
	led, aim = nil, nil
	return changed
end

-- Waiting for a level

-- A guide's own places to fight on at: each grind step that has a place, with the level it fights to, its
-- place, and its lines for the place and the creatures. Read once a guide.
local function Camps(guide, last)
	local list = camps[guide]
	if list then return list end
	list = {}
	for index = 1, last do
		local step = G.Step(guide, index)
		local to, at
		local lines = {}
		for _, element in ipairs(step and step.elements or NONE) do
			local command = element.command
			if command == "xp" and not element.args:find("[<>,]") then
				to = tonumber(element.args:match("^%d+"))
			elseif command == "goto" then
				local place = G.lib.Place(element)
				if place and place.north then
					at = at or place
					lines[#lines + 1] = element
				end
			elseif command == "mob" then
				lines[#lines + 1] = element
			end
		end
		if to and at then list[#list + 1] = { to = to, at = at, elements = lines } end
	end
	camps[guide] = list
	return list
end

-- The nearest of them that fights to your level or over, on your continent, with nothing out of your reach.
local function Camp(guide, last)
	local here, mine = Here(), L.Level()
	local best, least
	for _, camp in ipairs(Camps(guide, last)) do
		local crow = camp.to >= mine and Crow(here, camp.at)
		if crow and crow <= K.camp * Weights().far and (not least or crow < least) then
			local reach = true
			for _, element in ipairs(camp.elements) do
				for _, named in ipairs(element.command == "mob" and G.lib.Named(element) or NONE) do
					if named.npc and R.SteepKill(named.npc) then reach = false end
				end
			end
			if reach then best, least = camp, crow end
		end
	end
	return best
end

-- The step at a guide's end that fights on to a level, kept while something waits for one. No level: it is gone.
local function Gate(guide, level)
	local gate = gates[guide]
	if not level then
		if not gate then return end
		gates[guide] = nil
		if #guide.raw == gate.index then
			guide.raw[gate.index], guide.steps[gate.index] = nil, nil
			guide.at, guide.order = nil, nil
		end
		return
	end
	local index = gate and gate.index or #guide.raw + 1
	local known = W.Known()
	if gate and gate.level == level and guide.steps[index] == gate.step and (gate.tried or not known) then return end
	local step = G.lib.Build({ id = K.gate, tasks = { { type = "grind", to = level } } }, index, K.gate)
	step.run = guide.run
	local camp = known and R.SteepKill and Camp(guide, index - 1)
	if camp then
		-- (The place first, as a step of the guide's own has it.)
		local own = step.elements
		step.elements = {}
		for _, element in ipairs(camp.elements) do
			if element.command == "goto" then
				step.elements[#step.elements + 1] = { command = "goto", args = element.args, cond = element.cond }
			end
		end
		for _, element in ipairs(own) do step.elements[#step.elements + 1] = element end
		for _, element in ipairs(camp.elements) do
			if element.command == "mob" then
				step.elements[#step.elements + 1] = { command = "mob", args = element.args, text = element.text, cond = element.cond }
			end
		end
	end
	guide.raw[index] = guide.raw[index] or { id = K.gate }
	guide.steps[index] = step
	guide.at, guide.order = nil, nil
	gates[guide] = { index = index, level = level, step = step, tried = known }
end

function Choice.Before(guide)
	local records = ns.char and ns.char.waiting
	if type(records) ~= "table" then records = nil end
	if not records and not gates[guide] then return end
	local low
	if records and not guide.run then
		local key, mine = G.KeyOf(guide), L.Level()
		local back
		for quest, record in pairs(records) do
			if record.why == "level" and record.key == key then
				local level = record.level or 0
				if level <= mine and G.current == guide then
					back = back or {}
					back[#back + 1] = { quest = quest, index = Aside.Of(quest) or 0 }
				elseif not low or level < low then
					low = level
				end
			end
		end
		if back then
			-- (The last step first: the earliest ends as the place.)
			table.sort(back, function(a, b)
				if a.index ~= b.index then return a.index > b.index end
				return a.quest > b.quest
			end)
			for _, each in ipairs(back) do Aside.End(each.quest, true) end
		end
	end
	Gate(guide, low)
end

-- A fight out of your reach at the place the guide leads to waits for its level, and the steps that only went
-- there are done with it. True when something was set aside or let go.
local function Hold(guide)
	local changed = false
	-- What is over: a quest lost or outgrown since.
	for _, record in ipairs(Aside.List()) do
		if record.why == "level" and record.here then
			local data = D.Quest(record.quest)
			if record.index <= 0 or L.Lost(record.quest) or (data and L.Outgrown(data)) then
				Aside.End(record.quest)
				changed = true
			end
		end
	end
	if changed then G.Refresh() end
	if not R.SteepOf then return changed end
	local saved = G.lib.Saved(guide)
	local gone
	for _ = 1, K.holds do
		local from = Place(guide)
		if not from then break end
		local waits, ways = {}, {}
		local lead, spot, all
		local function Look(index)
			local kind, at, work = Read(guide, index)
			if not kind or kind == "way" then return kind end
			local whole = kind == "work"
			for _, each in ipairs(work or NONE) do
				local level = Waits(guide, index, each)
				if level then
					local wait = waits[each.quest]
					if not wait then
						wait = { level = level, index = index }
						waits[each.quest] = wait
					end
					wait.level = math.max(wait.level, level)
				end
			end
			for _, each in ipairs(work or NONE) do whole = whole and waits[each.quest] ~= nil end
			return kind, at, whole
		end
		-- (A step put before the place leads too.)
		local main = G.active[1]
		if main and main.first and not main.side and (not main.guide or main.guide == guide) then Look(main.step.index) end
		for index = from, math.min(#guide.raw, from + K.ahead) do
			local kind, at, whole = Look(index)
			if kind == "way" then
				ways[#ways + 1] = index
			elseif kind then
				lead, spot, all = index, at, whole
				break
			end
		end
		-- The steps that only went to a place that waits now: done with it, unless the guide still leads there.
		local stays = gone and (lead == gone.index or (spot and gone.at and Same(gone.at, spot)))
		if gone and not stays and gone.ways[1] then
			for _, index in ipairs(gone.ways) do
				saved.done[index] = true
				saved.held[index] = nil
			end
			G.lib.Marked()
			gone = nil
			G.Refresh()
		else
			gone = nil
			if next(waits) == nil then break end
			for quest, wait in pairs(waits) do Aside.Set(quest, "level", wait.index, wait.level) end
			-- (Everything it led to waits: where it was, and the steps that only went there.)
			if all then gone = { index = lead, at = spot, ways = ways } end
			changed = true
			G.Refresh()
		end
	end
	return changed
end

-- Choosing among the places

-- The lead and the places between wait for later, so `chosen` leads. between: the hubs ahead, in order.
-- False when the lead is on the way there, or when it couldn't be made to lead: then all is as it was.
local function Pass(guide, lead, between, chosen)
	local here = Here()
	if Along(lead, here, chosen) then return false end
	-- (A place between that is never set aside and isn't on the way would lead first: nothing is gained.)
	for _, hub in ipairs(between) do
		if hub == chosen then break end
		if next(hub.frees) ~= nil and not Along(hub, here, chosen) and Choice.Fixed(hub) then return false end
	end
	local made, ticked, stays = {}, {}, {}
	local saved = G.lib.Saved(guide)
	-- (levels: the quests wait for a level each, not for later.)
	local function Wait(hub, quests, levels)
		for _, quest in ipairs(hub.list) do
			local level = levels and quests[quest] or nil
			if (not quests or quests[quest]) and not Aside.Of(quest)
				and Aside.Set(quest, level and "level" or "later", hub.quests[quest].first, level) then
				made[#made + 1] = { quest = quest, first = hub.quests[quest].first, level = level }
				if not level then
					turns[quest] = (turns[quest] or 0) + 1
					just[quest] = true
				end
			end
		end
	end
	local function Tick(hub)
		for _, index in ipairs(hub.way) do
			if not saved.done[index] then
				saved.done[index] = true
				saved.held[index] = nil
				ticked[#ticked + 1] = index
				G.lib.Marked()
			end
		end
	end
	local function Stay(hub)
		for _, index in ipairs(hub.steps) do stays[index] = true end
	end
	Wait(lead)
	Tick(lead)
	for _, hub in ipairs(between) do
		Tick(hub)
		if hub == chosen then break end
		if hub.highs then Wait(hub, hub.highs, true) end
		if next(hub.frees) ~= nil then
			-- (One on the way comes first, as the guide has it.)
			if Along(hub, here, chosen) then Stay(hub) else Wait(hub, hub.frees) end
		end
	end
	Stay(chosen)
	G.Refresh()
	local at = Place(guide)
	if at and stays[at] then
		led, aim = Key(chosen), Key(chosen)
		return true
	end
	-- Something else leads: back as it was, and this place isn't tried again.
	barred[Key(chosen)] = true
	for _, index in ipairs(ticked) do saved.done[index] = nil end
	G.lib.Marked()
	table.sort(made, function(a, b)
		if a.first ~= b.first then return a.first > b.first end
		return a.quest > b.quest
	end)
	for _, each in ipairs(made) do
		if not each.level then
			turns[each.quest] = turns[each.quest] - 1
			just[each.quest] = nil
		end
		Aside.End(each.quest, true)
	end
	G.Refresh()
	return false
end

-- The nearest of the places that wait for later, each as a hub.
local function Nearest(guide, later, here)
	local near = {}
	for i, group in ipairs(later) do
		local crow = Crow(here, group)
		if crow then near[#near + 1] = { group = group, crow = crow, at = i } end
	end
	table.sort(near, function(a, b)
		if a.crow ~= b.crow then return a.crow < b.crow end
		return a.at < b.at
	end)
	local out = {}
	for i = 1, math.min(#near, K.waits) do
		local group = near[i].group
		local hub = group.hub or Waiting(guide, group.index, group, group.waits)
		if hub then
			hub.waits = true
			out[#out + 1] = hub
		end
	end
	return out
end

-- The lead, the free places ahead and the ones that wait for later, ranked: each by what it pays over the way
-- there from where you stand and its work. True when another leads now, then whether everything it needed was
-- known. whole: the guide was just joined, and is read to its end.
-- In a build in turns (c: where it is; over: whether the turn is spent): the lead, the places ahead, each by the
-- straight line, then each of the best few by the ground, a turn at a time. nil until done.
local function Choose(guide, me, later, whole, c, over)
	c = c or {}
	local weights = Weights()
	if not c.at then
		c.here, c.lead, c.asked = Here(), Choice.Hub(true), pending
		c.share, c.ahead, c.open = 0, NONE, false
		local lead = c.lead
		if lead then
			if Near(Crow(c.here, lead)) then return false, true end
			pending, K.stopped = false, false
			c.first = Choice.Of(lead, true)
			if K.stopped then
				pending = c.asked
				return nil
			end
			local working = pending
			pending = working or c.asked
			if not c.first then return false, not working end
			c.share = Weigh.Share(c.first, me)
			-- The lead can be passed by when it is a far trip that nothing keeps. The places ahead are ranked either
			-- way: what waits for later comes back only when it is the best of them all.
			c.open = c.first.there > weights.far and not c.first.pinned and not Choice.Fixed(lead)
			c.at = "ahead"
		elseif not later[1] or not select(2, Leading(guide)) then
			-- (No place leads. Only at a level to reach first is what waits for later weighed, against fighting on.)
			return false, true
		else
			c.at = "could"
		end
		if over and over() then return nil end
	end
	if c.at == "ahead" then
		-- (Read a few steps a turn: ns.Turned.)
		c.tag, c.every = "ahead", 3
		local done, ahead = ns.Turned(c, over, Ahead, guide, c.lead, whole and math.huge or weights.ahead, whole and K.whole or K.span)
		if not done then return nil end
		c.ahead, c.at, c.ci, c.could = ahead, "could", 0, {}
		if over and over() then return nil end
	end
	local first, share, lead = c.first, c.share, c.lead
	if c.at == "could" then
		-- By the straight line first: what could win. (A hub at a time while the turn lasts: c.ci, then the places
		-- that wait for later, c.near.)
		-- (No lead: nothing was read ahead, c.ahead is empty.)
		c.ci, c.could = c.ci or 0, c.could or {}
		local could, ahead = c.could, c.ahead
		while c.ci < #ahead + (c.near and #c.near or 0) or not c.near do
			if c.ci == #ahead and not c.near then
				c.near = Nearest(guide, later, c.here)
				if c.ci == #ahead + #c.near then break end
			end
			c.ci = c.ci + 1
			local hub, line = ahead[c.ci], nil
			if hub then
				line = hub.free and not barred[Key(hub)] and Straight(hub, true)
			else
				hub = c.near[c.ci - #ahead]
				line = Straight(hub, true)
			end
			local by = line and Weigh.Share(line, me)
			if by and by >= K.slack * share then could[#could + 1] = { hub = hub, by = by, at = #could } end
			if over and (not c.near or c.ci < #ahead + #c.near) and over() then return nil end
		end
		if not could[1] then return false, true end
		table.sort(could, function(a, b)
			if a.by ~= b.by then return a.by > b.by end
			return a.at < b.at
		end)
		-- Then by the ground, the best few. (pending, budget: the decision's own while it is in turns.)
		c.could, c.list, c.known, c.i, c.pending, c.budget, c.at = could, { first }, true, 0, false, K.journeys, "finals"
		if over and over() then return nil end
	end
	while c.i < math.min(#c.could, K.finals) do
		local outer = pending
		pending, budget, K.stopped = c.pending, c.budget, false
		local choice = Choice.Of(c.could[c.i + 1].hub, true)
		local stopped = K.stopped
		if not stopped then c.pending = pending end
		c.budget = budget
		pending, budget = outer, nil
		-- (A journey stopped as the turn ran out: this place is asked again in the next one.)
		if stopped then return nil end
		c.i = c.i + 1
		if choice then c.list[#c.list + 1] = choice else c.known = false end
		if over and c.i < math.min(#c.could, K.finals) and over() then return nil end
	end
	local known = c.known and not c.pending
	pending = c.pending or c.asked
	-- (One of them not known yet: nothing is chosen on half of it.)
	if not known then return false, false end
	local list, ahead, open = c.list, c.ahead, c.open
	local ranked = Weigh.Rank(list, me)
	if not first then
		for _, rank in ipairs(ranked) do
			if rank.take and not Steep(rank.choice.hub) then return Back(rank.choice.hub, "taken"), true end
		end
		return false, true
	end
	local best = ranked[1]
	if best.choice == first or not best.take then return false, true end
	local hub = best.choice.hub
	if hub.waits then
		return best.share > share and Back(hub, "taken"), true
	end
	return open and best.share >= weights.switch_over * share and Pass(guide, lead, ahead, hub), true
end

-- In a build in turns (over: whether the turn is spent; d: where it is, the build's own) the choosing goes on over
-- turns (Choose): nil until done.
function Choice.Decide(held, over, d)
	d = d or {}
	if not d.me then
		if not ns.char or not T.db then return false end
		Tidy()
		local on = Choice.On()
		local changed = not on and Release() or false
		local guide = ns.Following() and G.current
		if not guide or guide.run then return changed end
		if held and not pending then return changed end
		-- A fight out of your reach waits for its level, whatever the setting says of trips.
		if Hold(guide) then changed = true end
		if not on then return changed end
		pending = false
		if not W.Known() or ns.Carried() then return changed end
		local me = Choice.Me()
		-- What leads is settled first: what waits is then weighed against where the guide really goes.
		wipe(just)
		for _ = 1, K.rounds do
			if not Lead(guide, me) then break end
			changed = true
			G.Refresh()
		end
		local ahead = Weights().ahead or 0
		local later = {}
		if Returns(guide, me, later) then
			changed = true
			if ahead > 0 then G.Refresh() end
		end
		if ahead <= 0 then
			-- (Nothing is ranked: whatever waited for that is back.)
			for _, group in ipairs(later) do
				local hub = group.hub or Waiting(guide, group.index, group, group.waits)
				if hub then changed = Back(hub, "taken") end
			end
			ns.char.joining = nil
			return changed
		end
		d.me, d.guide, d.later, d.changed, d.choosing = me, guide, later, changed, {}
		if over and over() then return nil end
	end
	local guide = d.guide
	-- Reset K.asked each turn so Travel allows at least one journey per turn even with a hoisted `over`.
	K.over, K.asked = over, false
	local ok, chose, settled = pcall(Choose, guide, d.me, d.later, ns.char.joining == G.KeyOf(guide), d.choosing, over)
	K.over = nil
	if not ok then error(chose, 0) end
	if chose == nil then return nil end
	if settled then ns.char.joining = nil end
	return chose or d.changed
end

-- Whether the last choosing waits on a journey still worked out: the next build chooses again.
function Choice.Pending()
	return pending
end

function Choice.Joined(guide)
	if ns.char and guide and not guide.run then ns.char.joining = G.KeyOf(guide) end
end

-- The list

function Choice.Now(quest)
	if not ns.char or not Aside.Of(quest) then return false end
	ns.char.doNow = Marks() or {}
	ns.char.doNow[quest] = true
	-- (Skipped with it, at a vendor who was out: wanted again.)
	if R.Aside(quest) then R.Include({ actions = { { id = quest } } }) end
	Aside.End(quest, true)
	ns.Refresh()
	return true
end

function Choice.List(all)
	local out = {}
	for _, record in ipairs(Aside.List()) do
		local quest = record.quest
		-- (A quest you never took that waits for later is the guide's own order: nothing of yours waits.)
		local order = record.why == "later" or record.why == "level"
		if record.here and not L.Done(quest) and (all or not order or L.Has(quest)) then
			local entry = L.entries[quest]
			local words = WORDS[record.why] or WORDS.other
			if record.why == "level" then words = record.level and words:format(record.level) or WORDS.other end
			out[#out + 1] = { quest = quest, why = record.why, index = record.index, level = record.level,
				title = entry and entry.title or D.Name("quests", quest) or "A quest", words = words }
		end
	end
	return out
end

function Choice.Switched()
	if not Choice.On() then Release() end
	ns.Refresh()
end
