-- Decides what the guide does next, once per route build (Choice.Decide). Weigh.lua scores, Aside.lua records.
-- Terms: a hub is the steps the guide has at one spot. The lead is the hub the guide leads to now.
--
-- Three rules, in this order:
--   1. "level": a fight out of your reach (R.SteepOf) waits until the level where it isn't. This runs even with
--      the setting off, and for class quests. While one waits, a grind step is added at the end of the guide.
--   2. "poor": a lead further than WEIGHTS.far that pays less than fighting where you are is set aside. A quest's
--      pay includes the chain it opens (Chain). It comes back when you or the guide get near, when it pays after
--      all, when the log is nearly full and it's a turn-in, or when the guide has nothing else.
--   3. "later": the lead is ranked with the hubs ahead you could do now and those already waiting for later. One
--      ahead has to pay WEIGHTS.switch_over times the lead's share to replace it. WEIGHTS.ahead is how many hubs
--      are read; 0 turns this rule off.
-- Choice.Fixed lists what rules 2 and 3 never set aside. Travel that isn't final decides nothing: the next build
-- tries again (Choice.Pending).
--
--   Choice.Me() -> me                          you, as Weigh reads it: { level, floor }
--   Choice.Hub(whole) -> hub | nil, why        the lead. why: "other" or "gate" (a step that isn't weighed), or nil
--                                              when there is no step. whole: read on even if the hub is near.
--                                              hub.next: the next place after it. hub.after: the first step left
--                                              to lead if the hub's quests are set aside
--   Choice.Of(hub, to) -> choice | nil, why    the hub as Weigh reads it. to: the place you go to afterwards.
--                                              nil: the guide's next place, false: back here, true: don't count it.
--                                              why: "pay" or "travel" isn't known
--   Choice.Fixed(hub) -> why | nil             why a hub is never set aside
--   Choice.Travel(c, n, w, toC, toN, toW) -> seconds, final, working
--   Choice.Ahead(count, span) -> hubs          the hubs after the lead, until `count` can be done now (hub.free) or
--                                              `span` steps are read
--   Choice.Decide(held, over, d) -> changed    held: you only moved, so only retry a pending decision
--   Choice.Pending() -> bool                   the last decision waits on a journey
--   Choice.Before(guide)                       call before reading the guide: ends the waits whose level you have
--                                              reached and updates the grind step
--   Choice.Joined(guide)                       a guide was joined with no saved position: it is read to its end once
--   Choice.Now(quest)                          "Do it now": the quest comes back and is never set aside again
--   Choice.List(all) -> rows                   what waits on this guide: { quest, why, index, level, title, words }.
--                                              Without `all`, "later" and "level" rows only for quests in your log
--   Choice.Switched()                          call after the setting changes

local _, ns = ...
local T = ns.T
local D, W, L, G, R = ns.Data, ns.World, ns.Log, ns.Guide, ns.Route
local Weigh, Aside = ns.Weigh, ns.Aside

local Choice = {}
ns.Choice = Choice

-- Don't cache this: the weights can be replaced after load.
local function Weights() return ns.data.weights end

local NONE = {}
local K = {
	same = 150,      -- yards: steps within this are one hub
	ahead = 12,      -- steps read to gather a hub and what follows it
	span = 60,       -- steps read past the lead for the hubs ahead
	whole = 600,     -- the same for a guide just joined
	finals = 3,      -- hubs per decision that get a real journey, picked by straight line
	waits = 6,       -- hubs waiting for later that are weighed per decision, nearest first
	journeys = 6,    -- most new journeys asked while choosing
	slack = 0.8,     -- a hub under this share of the lead's by straight line is dropped
	works = { "complete", "collect" },
	near = 0.5,      -- times WEIGHTS.far in a straight line: closer than this always counts as near
	handle = 20,     -- seconds to accept or turn in a quest
	cell = 60,       -- yards: size of the grid cells journeys are cached by
	most = 60,       -- journeys cached
	chains = 60,     -- hubs whose chains are cached
	rounds = 4,      -- most hubs set aside as poor per decision
	turns = 2,       -- times a quest can be set aside per session
	room = 2,        -- free quest log slots: at this many or fewer, turn-ins come back
	holds = 16,      -- most rounds of Hold per decision
	gate = "level-wait",   -- id of the grind step added while something waits for a level
	camp = 2,        -- times WEIGHTS.far in a straight line: how far the grind step's place can be
	-- Kill XP: base + level * yours for a mob of your level. above: more per level over you, up to `most` levels.
	-- spread: { your level below this, levels under you where a kill pays nothing }. wide: the same past the last.
	kill = { base = 45, level = 5, above = 0.05, most = 4, elite = 2,
		spread = { { 8, 5 }, { 10, 6 }, { 12, 7 }, { 16, 8 }, { 20, 9 }, { 30, 11 } }, wide = 12 },
	asks = { "accept", "complete", "turnin", "collect" },
}
-- Commands that work on a quest, and which of the line's ids is the quest.
local WORK = { accept = 1, turnin = 1, complete = 1, collect = 3 }
local WAY = { ["goto"] = true, zone = true, subzone = true, fly = true }
local WORDS = { poor = "Far for what it pays", later = "Better later", stock = "The vendor was out", other = "Waiting for now",
	level = "From level %d" }
-- The reasons Returns handles. "level" ends in Choice.Before, "stock" belongs to Stock.lua.
local OURS = { poor = true, later = true }

local was = {}               -- quest -> "near" or "taken": how it came back this session
local turns = {}             -- quest -> times set aside this session
local just = {}              -- quest -> true: set aside in this decision
local barred = {}            -- hub key -> true: couldn't be made to lead this session
local led                    -- key of the last hub taken
local aim                    -- key of the last hub chosen over the guide's order
local pending = false        -- a journey was still being worked out
local budget                 -- new journeys left while choosing. nil: no limit
local legs = { gen = -1, n = 0 }   -- cached journeys: key -> seconds
local must                   -- quest -> true: part of a must-do chain
local gates = {}             -- guide -> { index, level, step, tried }: the grind step added at its end
local camps = {}             -- guide -> its grind steps with a place: { to, at, elements } each

function Choice.On()
	return T.db ~= nil and T.db.guide.aside ~= false
end

function Choice.Me()
	local level = L.Level()
	-- floor: what grinding pays at your level. nil: Weigh guesses it.
	return { level = level, floor = D.Fighting and D.Fighting(level, L.Class()) or nil }
end

-- Travel

local function Known()
	-- Nothing waits on this journey any more: no new build.
	if not K.waiting then return end
	K.waiting = false
	pending = true
	ns.RefreshRoute("a trip to weigh")
end
K.opts = { done = Known }

-- Returns seconds, final, working (still being worked out). Without ShyWay: a straight line, one continent only.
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
	-- The turn is spent. K.asked allows one journey per turn, so there is always progress.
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
	-- paused: it ran out of time and goes on when asked again. Otherwise it waits on ground data and calls Known.
	-- When the turn is spent, K.stopped makes Choose ask again next turn. legs.tries counts the asks across turns.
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

local function From(place)
	return Choice.Travel(W.continent, W.north, W.west, place.continent, place.north, place.west)
end

-- Straight-line seconds between two places. nil on different continents.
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

-- Whether a place is on the way to `to`: near either end, or only a short detour.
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

local function QuestOf(part)
	local at = WORK[part.element.command]
	local quest = at and G.lib.Ids(part.element)[at]
	return quest and quest > 0 and quest or nil
end

-- What an open step is: "work" (only quest work, with a place), "way" (only travel), "gate" (a level to reach) or
-- "other". Then its place and its work as { quest, command, element }. nil: the step isn't open.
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

-- Quests you pressed "Do it now" on: quest -> true. nil: none.
local function Marks()
	return ns.char and type(ns.char.doNow) == "table" and ns.char.doNow or nil
end

-- The level from which this work's fight is in your reach. nil: it already is, or there is no fight.
local function High(each)
	if not R.SteepOf then return nil end
	local steep, from
	if each.command == "complete" then
		steep, from = R.SteepOf(each.quest, G.lib.Objective(each.element))
	elseif each.command == "collect" then
		steep, from = R.SteepFor(G.lib.Ids(each.element)[1], each.quest)
	elseif each.command == "turnin" then
		-- Not complete yet: what is left of it to fight counts.
		local entry = L.entries[each.quest]
		if entry and not entry.complete then steep, from = R.SteepOf(each.quest) end
	end
	return steep and from > L.Level() and from or nil
end

-- Whether a quest is never held for a level: you picked it yourself, it's timed, or you're on its escort.
local function Chosen(guide, index, quest)
	if R.TakenAt(index, guide) or quest == R.Singled() then return true end
	local marks = Marks()
	if (marks and marks[quest]) or (ns.Plan and ns.Plan.Picked(quest)) then return true end
	if L.Clock(quest) then return true end
	return ns.Escort ~= nil and ns.Escort.Walking() == quest
end

-- Like High, but nil for dungeon steps and quests you chose.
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

-- Index of the step the guide is on. main.first: a step pulled ahead of the guide's position leads.
local function Place(guide)
	local main = G.active[1]
	if not main or main.side or (main.guide and main.guide ~= guide) then return nil end
	return main.first and G.lib.Saved(guide).floor or main.step.index
end

-- Whether a step after the hub can still lead once the hub's quests are set aside.
local function Other(hub, kind, work)
	if kind ~= "work" then return true end
	for _, each in ipairs(work) do
		if not hub.quests[each.quest] then return true end
	end
	return false
end

-- The first hub from a step on. quick: return a near one at once, incomplete (hub.near).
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
				-- Travel steps right after the hub are finished along with it.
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

-- The hub at `at` made of set-aside work: steps from `from` on whose quest is in `waits`.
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

-- Whether you can take a quest now and it's worth it. An unknown giver is fine: the guide has the place.
local function Offered(data)
	for _, miss in ipairs(L.Missing(data)) do
		if miss.what ~= "giver" then return false end
	end
	return (R.Worth(data)) == true
end

-- Whether a hub's work can be done now. A quest accepted earlier at the hub (hub.gives) counts as held.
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
	-- An unfinished quest can only be turned in if all its open steps are in this hub.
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

-- Whether work that can't be done now depends on the quests passed by: it's one of them, or one they open.
-- Such work drops out with them, so it doesn't block the hubs behind it.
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

-- The hubs after the lead, until `count` free ones or `span` steps. hub.free: all of it can be done now.
-- hub.frees: the quests that can. hub.highs: quest -> the level it would wait for.
-- Reading stops at a step that isn't quest work, and at work that would block the guide (Falls).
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
		-- Yields here when the turn is spent (ns.Turned, called from Choose).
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
						-- The guide would get stuck here, so nothing after it can lead.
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

-- How many of a quest's steps are open from a step on. A set-aside quest's steps read as "skipped".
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

-- XP for a kill. mine: your level at the time. nil: now.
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

-- Level and elite of the mob an objective needs. Falls back to the quest's level. nil: nothing to fight.
local function Foe(quest, objective, data)
	local goal = L.Has(quest) and L.Goals(quest)[objective]
	local token = goal and goal.tokens[1] or data.goals[objective]
	local id = token and (token.kind == "c" or token.kind == "k") and token.id
	-- Someone you only talk to.
	if id and D.Visits and D.Visits(quest, id) then return nil end
	local npc = id and D.Npc(id)
	if npc and (npc.maxLevel or 0) > 0 then
		return (npc.minLevel + npc.maxLevel) / 2, (npc.rank or 0) >= 1 and npc.rank <= 3
	end
	return data.level, false
end

-- The nearest quest giver or taker (data.starts, data.ends) to a place, and the yards to it. nil: none on that
-- continent.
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

-- XP and seconds of the quests a quest opens, followed WEIGHTS.chain_depth deep. from: where the quest before is
-- turned in. seen: quests already counted. Counts only quests that pay full XP, are at most WEIGHTS.chain_ahead
-- levels above you and have a giver on this continent. A higher one is worked out at the level you'd do it at:
-- the quest's level less WEIGHTS.chain_above.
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

-- What each of a hub's quests leads on to: quest -> { xp, seconds }. Cached until the log, your level, your pace
-- or the learned drops change.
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

-- One quest's part of a hub, as Weigh reads it. nil: its pay isn't known.
local function Part(hub, quest)
	local data = D.Quest(quest)
	local pays = data and L.Pays(data)
	-- No XP in the data: use the estimate for its level.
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
	-- This hub does `share` of the quest's open steps, so it earns that much of the pay and of the chain.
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

-- nil: the pay of one of the quests isn't known.
local function Parts(hub)
	local parts = {}
	for i, quest in ipairs(hub.list) do
		parts[i] = Part(hub, quest)
		if not parts[i] then return nil end
	end
	return parts
end

-- Choice.Of with straight lines instead of journeys: a cheap first pass. nil on another continent or when the pay
-- isn't known.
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
	-- Nothing else is left to lead.
	if not hub.after then return "last" end
	return nil
end

-- Setting aside

local function Key(hub)
	return G.KeyOf(hub.guide) .. ":" .. hub.index
end

-- Weighs the lead. True when it was set aside.
local function Lead(guide, me)
	local hub = Choice.Hub()
	if not hub then return false end
	if hub.near then
		led = Key(hub)
		return false
	end
	-- Pass chose this hub, so don't set it aside again.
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
	-- Tick off the travel steps to it as well.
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
	-- Last step first: each reopened step becomes the guide's position, so it ends on the earliest.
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

-- Whether a hub has a quest that is too high for you or a fight out of your reach.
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

-- The place the guide leads to, and whether its next step is a level to reach.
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

-- Whether the guide has no active step left. Side steps and other guides' steps don't count.
local function Spent(guide)
	for _, entry in ipairs(G.active) do
		if not entry.side and (not entry.guide or entry.guide == guide) then return false end
	end
	return true
end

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

-- Brings back or drops what waits as "poor" or "later". True when something changed. later: an output list, filled
-- with the "later" groups that keep waiting ({ continent, north, west, index, waits, hub }) for Choose to rank.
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
		-- Reading the hub is slow, so a "later" group's is left to Choose unless it may come back here.
		local hub = (group.why ~= "later" or spent or full or near) and Waiting(guide, group.index, group, group.waits)
		if hub then
			hub.waits = true
			group.hub = hub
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
	-- The guide wants a level first: do the best waiting hub that pays and isn't too high.
	for _, rank in ipairs(Weigh.Rank(ranked, me)) do
		if rank.take and not Steep(rank.choice.hub) then
			return Back(rank.choice.hub, "taken")
		end
	end
	return changed
end

local function Tidy()
	Aside.Tidy()
	local marks = Marks()
	if not marks then return end
	for quest in pairs(marks) do
		if L.Done(quest) then marks[quest] = nil end
	end
	if next(marks) == nil then ns.char.doNow = nil end
end

-- Brings back everything "poor" or "later" and forgets the session's choices.
local function Release()
	local changed = false
	local list = Aside.List()
	-- Last step first, see Back.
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

-- The guide's grind steps that have a place, up to step `last`: { to = level, at = place, elements = its goto and
-- mob lines }. Cached per guide.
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

-- The nearest of them that goes to your level or higher and has no mob out of your reach.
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

-- Adds or updates the grind step at the end of a guide. level nil: removes it.
-- gate.tried: built with your position known. Built without it, it has no camp, so it is built again.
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
		-- The goto lines have to come first.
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
			-- Last step first, see Back.
			table.sort(back, function(a, b)
				if a.index ~= b.index then return a.index > b.index end
				return a.quest > b.quest
			end)
			for _, each in ipairs(back) do Aside.End(each.quest, true) end
		end
	end
	Gate(guide, low)
end

-- Sets aside fights out of your reach at the lead until their level, and ticks off the travel steps there.
-- True when something changed.
local function Hold(guide)
	local changed = false
	-- Drop waits whose quest is lost or outgrown.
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
		-- A step pulled ahead of the guide's position counts too (see Place).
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
		-- gone: the hub set aside in the last round. Tick off its travel steps unless the guide still leads there.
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
			if all then gone = { index = lead, at = spot, ways = ways } end
			changed = true
			G.Refresh()
		end
	end
	return changed
end

-- Choosing among the places

-- Makes `chosen` lead: the lead and the hubs in between wait for later. between: the hubs ahead, in order.
-- False when the lead is on the way anyway, or when something else still leads. Then everything is undone.
local function Pass(guide, lead, between, chosen)
	local here = Here()
	if Along(lead, here, chosen) then return false end
	-- A fixed hub in between would lead first, unless it's on the way.
	for _, hub in ipairs(between) do
		if hub == chosen then break end
		if next(hub.frees) ~= nil and not Along(hub, here, chosen) and Choice.Fixed(hub) then return false end
	end
	local made, ticked, stays = {}, {}, {}
	local saved = G.lib.Saved(guide)
	-- quests: which of the hub's quests to set aside, nil for all. levels: `quests` holds the level each waits for.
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
			-- One on the way is done first.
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
	-- Something else leads: undo it all, and don't try this hub again this session.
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

-- The nearest of the "later" groups, as hubs. Chain uses the other Nearest, above.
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

-- Ranks the lead, the free hubs ahead and the "later" groups. Returns whether another hub leads now, and whether
-- everything needed was known. whole: read the guide to its end.
-- Runs over several turns: over() is true when the turn is spent, c keeps the state between calls, and nil means
-- not done yet. c.at is the stage: "ahead" reads the hubs, "could" compares them by straight line, "finals" asks
-- real journeys for the best few.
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
			-- open: the lead may be passed by. The hubs ahead are ranked even when it may not: a "later" group only
			-- comes back when it beats them all.
			c.open = c.first.there > weights.far and not c.first.pinned and not Choice.Fixed(lead)
			c.at = "ahead"
		elseif not later[1] or not select(2, Leading(guide)) then
			-- With no lead, "later" groups are only weighed when the guide wants a level first.
			return false, true
		else
			c.at = "could"
		end
		if over and over() then return nil end
	end
	if c.at == "ahead" then
		-- ns.Turned reads these: `every` is how many steps pass between looks at the clock.
		c.tag, c.every = "ahead", 3
		local done, ahead = ns.Turned(c, over, Ahead, guide, c.lead, whole and math.huge or weights.ahead, whole and K.whole or K.span)
		if not done then return nil end
		c.ahead, c.at, c.ci, c.could = ahead, "could", 0, {}
		if over and over() then return nil end
	end
	local first, share, lead = c.first, c.share, c.lead
	if c.at == "could" then
		-- c.ci counts through c.ahead, then on through c.near (the "later" groups, read once c.ahead is through).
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
		-- c.pending and c.budget carry the file's `pending` and `budget` from turn to turn.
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
		-- The turn ran out during a journey: ask for this hub again next turn.
		if stopped then return nil end
		c.i = c.i + 1
		if choice then c.list[#c.list + 1] = choice else c.known = false end
		if over and c.i < math.min(#c.could, K.finals) and over() then return nil end
	end
	local known = c.known and not c.pending
	pending = c.pending or c.asked
	-- Don't choose while one of them is unknown.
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

-- Can run over several turns: over() is true when the turn is spent, d keeps the state between calls, and nil means
-- not done yet. Without `over` it finishes in one call.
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
		-- Hold runs even with the setting off.
		if Hold(guide) then changed = true end
		if not on then return changed end
		pending = false
		if not W.Known() or ns.Carried() then return changed end
		local me = Choice.Me()
		-- Settle the lead before Returns, which compares what waits with where the guide goes.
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
			-- Ranking is off: bring back everything that waited for later.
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
	-- K.asked is reset every turn so Travel can start at least one journey in it.
	K.over, K.asked = over, false
	local ok, chose, settled = pcall(Choose, guide, d.me, d.later, ns.char.joining == G.KeyOf(guide), d.choosing, over)
	K.over = nil
	if not ok then error(chose, 0) end
	if chose == nil then return nil end
	if settled then ns.char.joining = nil end
	return chose or d.changed
end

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
	-- A quest set aside because the vendor was out was also skipped on the route: undo that.
	if R.Aside(quest) then R.Include({ actions = { { id = quest } } }) end
	Aside.End(quest, true)
	ns.Refresh()
	return true
end

function Choice.List(all)
	local out = {}
	for _, record in ipairs(Aside.List()) do
		local quest = record.quest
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
