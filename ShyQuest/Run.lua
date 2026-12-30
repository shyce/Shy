-- Dungeon runs: a temporary guide with every step you still need for one dungeon's quests. It replaces your guide
-- until the quests are done or you stop it. Then your guide goes on where it was.
-- Make builds it from your faction's guides: the quests the dungeon's quests need first, then the dungeon's steps.
-- The run is saved in ns.char.guide.run ({ short, back, picked, zone, flipped, chain }) and Guide.lua plays it.
-- A quest chain (Chain.lua) is a run too: it uses Run.Begin and its guide has `chain` set.
-- This file also has the run's banner on the card, and the window that asks about dungeons coming up ("Asking first").

local _, ns = ...
local T = ns.T
local G, D, L = ns.Guide, ns.Data, ns.Log

local Run = {}
ns.Run = Run

local GROUP = "Dungeon quests"   -- part of the key the run's position is saved under
local DEPTH = 8                  -- how many quests back a chain of prerequisites is followed
local NONE = {}
local COMMANDS = { "accept", "complete", "collect", "turnin" }
-- Task types Trim keeps from a levelling guide's step: QUESTED only for the run's quests, HELPS always. Anything else
-- (a flight, the hearth, a vendor) only matters to that guide.
local QUESTED = { accept = true, turnin = true, objective = true, collect = true, abandon = true }
local HELPS = { target = true, kill = true, scan = true, note = true, gossip = true, pickGossip = true, useItem = true,
	useSpell = true, macro = true, place = true, path = true, timer = true, noCheckbox = true, talk = true }

-- A run's phases, in order: { the card's caption, the banner's label }. guide.has lists the ones with work left, and
-- the banner shows only those.
local PHASES = { { "GETTING READY", "Ready" }, { "PICK UP", "Pick up" }, { "OUTSIDE THE DUNGEON", "Outside" },
	{ "IN THE DUNGEON", "Dungeon" }, { "TURN IN", "Turn in" } }
local PHASE = { ready = 1, pickup = 2, outside = 3, dungeon = 4, hand = 5 }
local made = {}      -- short name -> the run's guide this session (false: none to make)
local blocks = {}    -- short name -> { guide, indexes, quests }: the dungeon's steps
local fresh = false  -- a run just started: the next Run.Banner plays its intro
local began          -- GetTime() when the run began. nil: none, or it started before a reload
local QUICK = 5      -- seconds: a run that ends sooner had nothing to do, and Run.Ended says so in chat

local function Read(raw)
	if type(raw) == "table" then return raw end
	local make = type(raw) == "string" and loadstring("return " .. raw)
	local step = make and make()
	return type(step) == "table" and step or nil
end

-- Adds the quests a step's `when` needs turned in to `into`. `no` and `any` are skipped: they don't require a quest.
local function Waits(when, into)
	if type(when) ~= "table" then return into end
	if when.quest ~= nil and when.is == "done" then
		for _, id in ipairs(type(when.quest) == "table" and when.quest or { when.quest }) do into[#into + 1] = id end
	end
	for _, member in ipairs(type(when.all) == "table" and when.all or NONE) do Waits(member, into) end
	if when.needs ~= nil then Waits(when.needs, into) end
	return into
end

-- The guides a run is made from, best first: `prefer`, this character's chain of guides, then the rest of its faction.
-- Hardcore guides (careful) only count when that setting is on.
local function Sources(prefer)
	local out, seen = {}, {}
	local function Add(guide)
		if guide and not guide.run and not seen[guide] then
			seen[guide] = true
			out[#out + 1] = guide
		end
	end
	Add(prefer)
	for _, guide in ipairs(G.Chain()) do Add(guide) end
	for _, guide in ipairs(G.List()) do
		if not guide.careful or T.db.guide.hardcore then Add(guide) end
	end
	return out
end

-- Whether a step belongs to the dungeon. "!NAME" marks a step for when you don't run it.
local function Own(guide, index, short)
	for _, element in ipairs(G.Step(guide, index).elements) do
		if element.command == "dungeon" then
			local not_, name = element.args:match("^(!?)(%w+)")
			if name == short and not_ == "" then return true end
		end
	end
	return false
end

-- The dungeon's steps, from the first guide that has them (they are the same in every guide). Raw steps are text, so
-- search that first: parsing every step is slow.
local function Block(short, sources)
	local known = blocks[short]
	if known then return known end
	local mark = 'dungeon="' .. short .. '"'
	for _, guide in ipairs(sources) do
		local indexes, quests = {}, {}
		for index, raw in ipairs(guide.raw) do
			if (type(raw) ~= "string" or raw:find(mark, 1, true)) and Own(guide, index, short) then
				indexes[#indexes + 1] = index
				for _, element in ipairs(G.Step(guide, index).elements) do
					local id = element.command == "accept" and G.lib.Ids(element)[1]
					if id then quests[#quests + 1] = id end
				end
			end
		end
		if #indexes > 0 then
			known = { guide = guide, indexes = indexes, quests = quests }
			blocks[short] = known
			return known
		end
	end
end

-- A guide's step with only the tasks for the wanted quests. nil: it has none. An attached task goes with the task
-- before it.
local function Trim(raw, wanted)
	local step = Read(raw)
	if not step then return nil end
	local tasks, keep, any = {}, false, false
	for _, task in ipairs(step.tasks or NONE) do
		local mine
		if task.attached then
			mine = keep
		elseif QUESTED[task.type] then
			mine = task.type ~= "abandon" and type(task.quest) == "number" and wanted[task.quest] == true
			any = any or mine
			keep = mine
		else
			mine = HELPS[task.type] == true
			keep = mine
		end
		if mine then tasks[#tasks + 1] = task end
	end
	if not any then return nil end
	-- Leaves out the step's side, label and loop fields: they only mean something in the guide it came from.
	return { when = step.when, at = step.at, tasks = tasks }
end

local function IdOf(guide, index)
	return guide.ids and guide.ids[index] or (guide.name .. "#" .. index)
end

-- The zone of a dungeon's first entrance: field 5 of Data/Dungeons.lua, "map:xy;...". nil: not known.
local function ZoneOf(dungeon)
	local info = ns.data.dungeonInfo and ns.data.dungeonInfo[dungeon.area]
	local door = info and tonumber(info:match("^[^%^]*%^[^%^]*%^[^%^]*%^[^%^]*%^(%d+)"))
	return door and ns.World.MapName(door) or nil
end

-- How risky the way in is: "city" (at the other faction's capital) or "land" (in their land), then the zone's map and
-- its faction. nil: at least one entrance is in your land or contested land (Data/Lands.lua).
local THEIRS = { A = "Alliance", H = "Horde" }
local function Danger(dungeon)
	local lands, capitals = ns.data.lands, ns.data.capitals or NONE
	local mine = L.Side()
	if not lands or not THEIRS[mine] then return nil end
	local doors = {}
	local info = ns.data.dungeonInfo and ns.data.dungeonInfo[dungeon.area]
	local places = info and info:match("^[^%^]*%^[^%^]*%^[^%^]*%^[^%^]*%^(.*)$")
	for map in (places or ""):gmatch("(%d+)[^:;]*:") do doors[#doors + 1] = tonumber(map) end
	local noted = dungeon.map and T.db.doors and T.db.doors[dungeon.map]
	if #doors == 0 and noted then doors[1] = noted[1] end
	local worst, at
	for _, map in ipairs(doors) do
		local whose = lands[map]
		if not whose or whose == mine then return nil end
		local how = capitals[map] and "city" or "land"
		-- Keep the safest entrance.
		if not worst or (worst == "city" and how == "land") then worst, at = how, map end
	end
	return worst, at, at and lands[at]
end

-- Where a quest giver or taker is, as a step's place (x and y in percent), then its data. The place is nil when it is
-- only found in a dungeon.
local function Spot(token)
	local kind = token and token.kind
	local thing = kind == "n" and D.Npc(token.id) or kind == "o" and D.Object(token.id) or nil
	if not thing then return nil, nil end
	for _, place in ipairs(thing.places or NONE) do
		if not place.dungeon and place.points[2] then
			return { map = place.map, x = place.points[1] / 100, y = place.points[2] / 100 }, thing
		end
	end
	return nil, thing
end

local function Visit(token, task)
	local at, thing = Spot(token)
	local tasks = {}
	if thing and token.kind == "n" then tasks[1] = { type = "target", who = { name = thing.name, npc = thing.id } } end
	tasks[#tasks + 1] = task
	return { at = at, tasks = tasks }
end

-- The first place outside a dungeon where a creature or object is, or nil.
local function OutThing(kind, id)
	local thing = D.Thing(kind, id)
	for _, place in ipairs(thing and thing.places or NONE) do
		if not place.dungeon and place.points[2] then
			return { map = place.map, x = place.points[1] / 100, y = place.points[2] / 100 }
		end
	end
	return nil
end
-- A place outside for each objective of a quest, by its number, and whether every objective has one. An objective that
-- can only be done inside has none.
local function Outdoors(quest)
	local places, all = {}, #quest.goals > 0
	for n, goal in ipairs(quest.goals) do
		local at
		if goal.kind == "c" or goal.kind == "o" then
			at = OutThing(goal.kind, goal.id)
		elseif goal.kind == "k" then
			for _, id in ipairs(goal.ids or NONE) do at = at or OutThing("c", id) end
		else
			local item = D.Item(goal.id)
			for _, source in ipairs(item and item.sources or NONE) do at = at or OutThing(source.kind, source.id) end
		end
		places[n] = at
		all = all and at ~= nil
	end
	return places, all
end

-- Builds a quest's steps from the quest data, for the kinds `has` lacks. Returns a list of { kind, step }, kind being
-- "accept", "objective" or "turnin".
-- Objectives need an `at`: without one the route only finds a place within AIM.reach yards (Route.lua), and farther
-- away the arrow has no target.
local function Written(quest, has)
	local out = {}
	if not has.accept then out[#out + 1] = { "accept", Visit(ns.Route.Usable(quest.starts), { type = "accept", quest = quest.id }) } end
	if not has.complete and not has.collect and #quest.goals > 0 then
		local tasks, places = {}, Outdoors(quest)
		for n = 1, #quest.goals do tasks[n] = { type = "objective", quest = quest.id, objective = n, at = places[n] } end
		out[#out + 1] = { "objective", { when = { quest = quest.id, is = "active" }, tasks = tasks } }
	end
	if not has.turnin then out[#out + 1] = { "turnin", Visit(ns.Route.Usable(quest.ends), { type = "turnin", quest = quest.id }) } end
	return out
end
Run.Written = Written   -- for Chain.lua

-- Builds the run's guide. nil: no guide has steps for the dungeon. prefer: the guide it replaces, used first.
local function Make(dungeon, prefer)
	local sources = Sources(prefer)
	local block = Block(dungeon.short, sources)
	if not block then return nil end
	local home = block.guide
	local taken = {}
	for _, id in ipairs(block.quests) do taken[id] = true end

	-- The first guide that accepts a quest, and the indexes of its steps that do.
	local function Where(id)
		for _, guide in ipairs(sources) do
			local list = G.Asks(guide).accept[id]
			if list and #list > 0 then return guide, list end
		end
	end

	-- order: the quests to do first, prerequisites before what needs them. That is all of preGroup, one of preSingle
	-- (the first one a guide has, none if one is turned in) and what the accepting steps' `when` needs.
	-- after[id]: the prerequisites found for a quest.
	local need, order, after = {}, {}, {}
	local side = L.Side()
	local Follow
	local function Want(id, depth, from)
		if taken[id] or depth > DEPTH or L.Done(id) then return end
		local quest = D.Quest(id)
		if quest and quest.side ~= "" and side ~= "" and quest.side ~= side then return end
		if from then
			after[from] = after[from] or {}
			table.insert(after[from], id)
		end
		if need[id] then return end
		need[id] = true
		Follow(id, depth)
		order[#order + 1] = id
	end
	function Follow(id, depth)
		local quest = D.Quest(id)
		if quest then
			for _, before in ipairs(quest.preGroup or NONE) do Want(before, depth + 1, id) end
			local single = quest.preSingle
			if single and #single > 0 then
				local open = false
				for _, before in ipairs(single) do
					if L.Done(before) then open = true end
				end
				if not open then
					local pick = single[1]
					for _, before in ipairs(single) do
						if Where(before) then
							pick = before
							break
						end
					end
					Want(pick, depth + 1, id)
				end
			end
		end
		local guide, list = Where(id)
		for _, index in ipairs(list or NONE) do
			local step = Read(guide.raw[index])
			for _, before in ipairs(Waits(step and step.when, {})) do Want(before, depth + 1, id) end
		end
	end
	-- Skip steps whose quests are all turned in: their prerequisites don't matter any more.
	for _, index in ipairs(block.indexes) do
		local step = Read(home.raw[index])
		local left, quested = false, false
		for _, task in ipairs(step and step.tasks or NONE) do
			if QUESTED[task.type] and type(task.quest) == "number" then
				quested = true
				left = left or not L.Done(task.quest)
			end
		end
		if left or not quested then
			for _, before in ipairs(Waits(step and step.when, {})) do Want(before, 0) end
		end
	end
	for _, id in ipairs(block.quests) do
		if not L.Done(id) then Follow(id, 0) end
	end

	-- Their steps. Each kind comes from the first guide that has it, sorted by guide, then by step.
	local rank, seen, picked, has = {}, {}, {}, {}
	for at, guide in ipairs(sources) do rank[guide] = at end
	-- -1000 puts this character's chain of guides before all others.
	for at, guide in ipairs(G.Chain()) do rank[guide] = at - 1000 end
	for _, index in ipairs(block.indexes) do seen[IdOf(home, index)] = true end
	for _, id in ipairs(order) do
		has[id] = {}
		for _, command in ipairs(COMMANDS) do
			for _, guide in ipairs(sources) do
				local list = G.Asks(guide)[command][id]
				if list and #list > 0 then
					has[id][command] = true
					for _, index in ipairs(list) do
						local sid = IdOf(guide, index)
						if not seen[sid] then
							seen[sid] = true
							picked[#picked + 1] = { rank[guide], index, guide, sid, id }
						end
					end
					break
				end
			end
		end
	end
	table.sort(picked, function(a, b)
		if a[1] ~= b[1] then return a[1] < b[1] end
		return a[2] < b[2]
	end)
	local list = {}
	for _, each in ipairs(picked) do
		local step = Trim(each[3].raw[each[2]], need)
		if step then list[#list + 1] = { raw = step, id = each[4], quest = each[5] } end
	end

	-- Steps no guide has are written from the quest data. They go after the last step of the quest or its
	-- prerequisites.
	for _, id in ipairs(order) do
		local quest = D.Quest(id)
		local written = quest and Written(quest, has[id]) or NONE
		if #written > 0 then
			local mine = { [id] = true }
			for _, before in ipairs(after[id] or NONE) do mine[before] = true end
			local at = 0
			for position, entry in ipairs(list) do
				if mine[entry.quest] then at = position end
			end
			for n, step in ipairs(written) do
				table.insert(list, at + n, { raw = step[2], id = "run-" .. step[1] .. "-" .. id, quest = id })
			end
		end
	end

	-- Give each step its phase. Prerequisites are "ready". The dungeon's steps go by their tasks, and the phase never
	-- goes back. left: the phases that still have something to do.
	local raws, ids, phases, left = {}, {}, {}, {}
	for _, entry in ipairs(list) do
		raws[#raws + 1] = entry.raw
		ids[#ids + 1] = entry.id
		phases[#raws] = PHASE.ready
		left[PHASE.ready] = true
	end
	-- own[quest]: the kinds of step the guide has for it. A quest the guide only accepts and turns in gets its
	-- objectives from the quest data. Otherwise a run with only such quests left would have no step to show.
	-- firstIn, firstWork: positions in the block of the first turn-in and the first objective.
	-- door: the place of that first objective, which is the dungeon's entrance.
	local own, firstIn, firstWork, door = {}, nil, nil, nil
	for at, index in ipairs(block.indexes) do
		local step = Read(home.raw[index])
		for _, task in ipairs(step and step.tasks or NONE) do
			local id = QUESTED[task.type] and type(task.quest) == "number" and task.quest
			if id then
				own[id] = own[id] or { accept = true }
				if task.type == "objective" or task.type == "collect" then
					own[id].collect = true
					firstWork = firstWork or at
					door = door or task.at or step.at
				end
				if task.type == "turnin" then
					own[id].turnin = true
					firstIn = firstIn or at
				end
			end
		end
	end
	-- Written objectives share one step outside and one inside, a line each. They are done side by side, and with a
	-- step per quest the card would only show the first.
	local outside, inside, ends = { tasks = {}, quests = {} }, { tasks = {}, quests = {} }, {}
	for _, id in ipairs(block.quests) do
		local quest = not L.Done(id) and D.Quest(id)
		for _, step in ipairs(quest and Written(quest, own[id] or { accept = true }) or NONE) do
			if step[1] == "objective" then
				local _, all = Outdoors(quest)
				local into = all and outside or inside
				into.quests[#into.quests + 1] = id
				for _, task in ipairs(step[2].tasks) do
					-- With an objective inside, the whole quest waits for the entrance.
					if not all then task.at = door end
					into.tasks[#into.tasks + 1] = task
				end
			elseif step[1] == "turnin" then
				ends[#ends + 1] = { raw = step[2], id = "run-turnin-" .. id }
			end
		end
	end
	local function Work(of, word)
		if #of.tasks == 0 then return NONE end
		return { { raw = { when = { quest = #of.quests == 1 and of.quests[1] or of.quests, is = "active" }, tasks = of.tasks },
			id = "run-" .. word .. "-" .. dungeon.short } }
	end
	outside, inside = Work(outside, "outside"), Work(inside, "inside")
	local phase = PHASE.pickup
	-- Adds written steps. They are only made for quests not turned in, so their phase always has work left.
	local function Put(entries, least)
		for _, entry in ipairs(entries) do
			raws[#raws + 1] = entry.raw
			ids[#ids + 1] = entry.id
			phase = math.max(phase, least)
			phases[#raws] = phase
			left[phase] = true
		end
	end
	-- Whether a step still has something for you to do. One that names no quest always counts.
	local function Left(step)
		local quested = false
		for _, task in ipairs(step and step.tasks or NONE) do
			if QUESTED[task.type] and type(task.quest) == "number" then
				quested = true
				if not L.Done(task.quest) and not (task.type == "accept" and L.Has(task.quest)) then return true end
			end
		end
		return not quested
	end
	-- The outside step goes before the first objective, since you pass it on the way in. The inside step goes before
	-- the first turn-in.
	local before = firstWork or firstIn
	for at, index in ipairs(block.indexes) do
		if at == before then Put(outside, PHASE.outside) end
		if at == firstIn then Put(inside, PHASE.dungeon) end
		raws[#raws + 1] = home.raw[index]
		ids[#ids + 1] = IdOf(home, index)
		local asks = {}
		local step = Read(home.raw[index])
		for _, task in ipairs(step and step.tasks or NONE) do asks[task.type] = true end
		phase = math.max(phase, asks.objective and PHASE.dungeon or asks.turnin and PHASE.hand
			or asks.accept and PHASE.pickup or PHASE.dungeon)
		phases[#raws] = phase
		if Left(step) then left[phase] = true end
	end
	if not before then Put(outside, PHASE.outside) end
	if not firstIn then Put(inside, PHASE.dungeon) end
	Put(ends, PHASE.hand)
	local has = {}
	for at = 1, #PHASES do
		if left[at] then has[#has + 1] = at end
	end
	local low, high = ns.DungeonRange(dungeon)
	return { name = dungeon.name .. " quests", group = GROUP, cond = "", raw = raws, ids = ids, steps = {}, next = {},
		internal = true, run = dungeon.short, low = low, high = high, title = dungeon.name, map = dungeon.map,
		quests = block.quests, where = ZoneOf(dungeon), phases = phases, has = has }
end

-- Whether a dungeon has quests you haven't turned in.
function Run.Left(dungeon)
	local block = Block(dungeon.short, Sources(G.current))
	if not block then return false end
	for _, id in ipairs(block.quests) do
		if not L.Done(id) then return true end
	end
	return #block.quests == 0
end

-- What comes back when the run ends: "zone" (it started in zone mode) or "guide".
function Run.Back()
	local run = ns.char and ns.char.guide and ns.char.guide.run
	return type(run) == "table" and run.zone and "zone" or "guide"
end
function Run.BackWords(short)
	if Run.Back() == "zone" then return short and "Back to zone" or "Back to zone quests" end
	return short and "Back to guide" or "Back to my guide"
end

-- The short name of the dungeon or chain being run, or nil.
function Run.Doing()
	local run = ns.char and ns.char.guide and ns.char.guide.run
	return type(run) == "table" and run.short or nil
end

-- The guide for a saved run (ns.char.guide.run). Cached for the session, so this only builds after a reload.
function Run.Guide(run)
	local guide = made[run.short]
	if guide == nil then
		local dungeon = not run.chain and ns.Detour(run.short)
		if run.chain then
			guide = ns.Chain and ns.Chain.Make(run.chain) or false
		else
			guide = dungeon and Make(dungeon, G.ByKey(run.back)) or false
		end
		if guide then G.Adopt(guide) end
		made[run.short] = guide
	end
	return guide or nil
end

function Run.Start(short)
	local dungeon = ns.Detour(short)
	if not dungeon or not ns.char then return end
	if not Run.Left(dungeon) then
		T:Print(("you've done every quest for |cffffffff%s|r."):format(dungeon.name))
		return
	end
	-- A run needs the quest window, so leave the simple tracker.
	if not T.db.card.shown then ns.ToGuided() end
	local guide, zone = Run.Begin(short, function(back) return Make(dungeon, back) end)
	if not guide then
		T:Print(("your guides have no steps for |cffffffff%s|r."):format(dungeon.name))
		return
	end
	T:Print(zone and ("showing every step for the quests of |cffffffff%s|r. The card goes back to your zone's quests once they're done.")
		:format(dungeon.name)
		or ("showing every step for the quests of |cffffffff%s|r. Your guide picks up where you left off once they're done.")
		:format(dungeon.name))
end

-- Starts a dungeon run or a quest chain. make(back) builds its guide from the guide it replaces; nil cancels.
-- chain: saved so Chain.Make can rebuild a chain's guide after a reload.
-- Returns the guide, and whether it started in zone mode.
-- A run started during another one goes back to the same guide the first would have.
function Run.Begin(short, make, chain)
	local state = ns.char.guide
	local was = type(state.run) == "table" and state.run or nil
	local back = was and was.back or state.key
	local picked = was and was.picked or state.picked
	local guide = make(G.ByKey(back))
	if not guide then return nil end
	made[short] = guide
	fresh = true
	began = GetTime()
	-- zone: Run.Ended goes back to zone mode. flipped: the run turned guide.follow on, which is a profile setting shared
	-- by your characters, so Run.Ended turns it off again.
	local zone = (was and was.zone) or (not ns.Following()) or nil
	local flipped = (was and was.flipped) or (zone and not T.db.guide.follow) or nil
	state.run = { short = short, back = back, picked = picked, zone = zone, flipped = flipped, chain = chain }
	if zone and not T.db.guide.follow then T.db.guide.follow = true end
	G.Run(guide)
	Shy:Fire("SHY_DUNGEON_RUN", guide.map)
	if zone and not was then ns.Apply() end
	return guide, zone
end

-- Called by Guide.lua when a run ends. kept: you picked a guide yourself, so don't go back to zone mode.
-- said: chat already has a line about the end.
function Run.Ended(run, kept, said)
	Shy:Fire("SHY_DUNGEON_RUN", nil)
	-- It ended at once because there was nothing to do. Without a line in chat, Go looks broken.
	if not said and not kept and type(run) == "table" and began and GetTime() - began < QUICK then
		local dungeon = ns.Detour(run.short)
		if dungeon then
			T:Print(("nothing to do for |cffffffff%s|r right now. Back to your guide."):format(dungeon.name))
		end
	end
	began = nil
	if kept or type(run) ~= "table" or not run.zone then return end
	C_Timer.After(0, function()
		if Run.Doing() or not T.db.guide.follow then return end
		if ns.Levelling() then
			T:SetQuestStyle("zone")
		elseif run.flipped then
			-- At max level there is no quest style to go back to. Only undo what the run changed.
			T.db.guide.follow = false
			ns.Apply()
		end
	end)
end

-- kept: true stays on the guide even if the run started in zone mode. Menus pass a different first argument, so only
-- `true` counts.
function Run.Stop(kept)
	if not Run.Doing() then return end
	began = nil   -- you stopped it, so Run.Ended mustn't say there was nothing to do
	local back = G.StopRun(kept == true)
	T:Print(back and ("back to |cffffffff%s|r."):format(back.name) or "back to your guide.")
end

-- Whether your faction's guides have any dungeon quests.
function Run.Offered()
	return #ns.Detours() > 0
end

local function Dungeons(root)
	for _, dungeon in ipairs(ns.Detours()) do
		local low, high = ns.DungeonRange(dungeon)
		local left = Run.Left(dungeon)
		local levels = high > 0 and high ~= low and (low .. "-" .. high) or tostring(low)
		local entry = root:CreateRadio(("%s  (%s)"):format(dungeon.name, left and levels or "all done"),
			function() return Run.Doing() == dungeon.short end,
			function() Run.Start(dungeon.short) end)
		entry:SetEnabled(left)
	end
end

-- Adds the dungeon entries to the guide menu.
function Run.Menu(root)
	if not Run.Offered() then return end
	root:CreateDivider()
	local menu = root:CreateButton("Get dungeon quests")
	menu:SetSub("Every step for one dungeon's quests")
	Dungeons(menu)
	root:CreateButton("Your dungeons...", function() Run.Dungeons() end):SetSub("Add, put off or skip each one")
	if Run.Doing() then root:CreateButton(Run.BackWords(), Run.Stop) end
end

-- Opens a menu of every dungeon you can run, at the clicked button.
function Run.Pick(owner)
	if not Run.Offered() then return end
	Shy.UI.ContextMenu(owner, function(root)
		root:CreateTitle("Get dungeon quests")
		Dungeons(root)
		if Run.Doing() then
			root:CreateDivider()
			root:CreateButton(Run.BackWords(), Run.Stop)
		end
		local maps = Shy.addons.Maps
		if maps and maps.Dungeon then
			root:CreateDivider()
			root:CreateButton("Bosses and loot", function() maps:Dungeon(Run.DoingMap()) end)
		end
	end, { row = owner })
end

-- The banner. During a run the card's content takes the dungeon's color (Theme.Scope) and its loading screen goes
-- behind the header (Dress). The card's frame, title and header line keep your theme (Housing). Over the picture,
-- Run.Banner shows the dungeon's name, zone, levels, quests done and a bar for each phase.
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme
local BANNER = { tall = 88, gap = 6, stripe = 3, pad = 12, line = 3, phaseGap = 6, shade = 0.75, dot = 6,
	sweep = 0.9, sheen = 70, intro = 0.35, breathe = 1.1, notice = 6, art = 0.62, fade = 46,
	ground = { 0.04, 0.04, 0.05 } }   -- ground: the color behind the text, for UI.Letter. fade: px the picture fades over
-- A dungeon's color and look, by short name.
function Run.Theme(short)
	local dungeon = ns.Detour(short)
	return dungeon and Shy.Instances and Shy.Instances.Theme(dungeon.map) or nil
end

-- Returns a test for the card's parts that keep your theme during a run: its frame, header and header line.
local function Housing(card)
	if card.runSpare then return card.runSpare end
	card.runSpare = function(part)
		if part == card.titlebar or part == card.shyLine then return true end
		for _, region in ipairs(card.shyHousing or {}) do
			if region == part then return true end
		end
		local h = card.shyLook
		for _, parts in pairs(h and h.kinds or {}) do
			for _, region in ipairs(parts) do
				if region == part then return true end
			end
		end
		return false
	end
	return card.runSpare
end

-- Puts the card in the run's colors and picture. guide nil: back to your theme. reach: px from the card's top to the
-- banner's bottom. Runs on every layout, so it only changes what differs.
local function Dress(card, guide, width, reach)
	if guide and guide.theme == nil then guide.theme = Run.Theme(guide.run) or false end
	local theme = guide and guide.theme or nil
	local color = theme and theme.color
	if color then
		Theme.Scope(card, color[1], color[2], color[3], Housing(card))
	elseif Theme.Scoped(card) then
		Theme.Scope(card)
	end
	-- The picture is two textures of one crop: `art` is solid down to `reach`, `foot` below it fades out.
	local art, foot = card.runArt, card.runArtFoot
	local one = guide and guide.picture
	if not one then
		if art then
			art:Hide()
			foot:Hide()
		end
		return
	end
	if not art then
		art = card:CreateTexture(nil, "BACKGROUND", nil, 2)
		foot = card:CreateTexture(nil, "BACKGROUND", nil, 2)
		card.runArt, card.runArtFoot = art, foot
		-- Masked to the card, so nothing hangs out below when it is folded.
		local mask = card:CreateMaskTexture()
		mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetPoint("TOPLEFT", 1, -1)
		mask:SetPoint("BOTTOMRIGHT", -1, 1)
		art:AddMaskTexture(mask)
		foot:AddMaskTexture(mask)
		card.runArtMask = mask
	end
	local said = ("%d|%d|%d"):format(one.file, width, reach)
	if art.said ~= said then
		art.said = said
		local total = reach + BANNER.fade
		-- one.cut is a 2:1 crop. Trim its sides to the header's shape, or its top and bottom if the header is wider.
		local l, t, r, bottom = one.cut[1], one.cut[2], one.cut[3], one.cut[4]
		local shape = width / math.max(1, total)
		local across = math.min(1, shape / 2)
		local down = shape > 2 and 2 / shape or 1
		local middle = (l + r) / 2
		local left, right = middle - (r - l) * across / 2, middle + (r - l) * across / 2
		local top = t + (bottom - t) * (1 - down) * 0.45
		local base = top + (bottom - t) * down
		local split = top + (base - top) * (reach / total)
		for _, piece in ipairs({ art, foot }) do
			piece:SetTexture(one.file)
			piece:ClearAllPoints()
		end
		art:SetTexCoord(left, right, top, split)
		art:SetPoint("TOPLEFT", 1, -1)
		art:SetPoint("TOPRIGHT", -1, -1)
		art:SetHeight(reach - 1)
		art:SetVertexColor(1, 1, 1, BANNER.art)
		foot:SetTexCoord(left, right, split, base)
		foot:SetPoint("TOPLEFT", art, "BOTTOMLEFT")
		foot:SetPoint("TOPRIGHT", art, "BOTTOMRIGHT")
		foot:SetHeight(BANNER.fade)
		Shy.Gradient(foot, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, BANNER.art)
	end
	art:Show()
	foot:Show()
end

local function Picture(map)
	for _, one in ipairs(ns.Dungeons and ns.Dungeons.Instances() or NONE) do
		if one.map == map then return one end
	end
end

local function State(id)
	if L.Done(id) then return "done" end
	if L.Has(id) then return "carried" end
	return "ahead"
end
local SAYS = { done = "Turned in", carried = "In your log", ahead = "To pick up" }

local Phase   -- defined below

-- Functions from here to Run.Door take an instance map ID and serve ShyMaps' dungeon journal.
local function ByMap(map)
	for _, dungeon in ipairs(map and ns.Detours() or NONE) do
		if dungeon.map == map then return dungeon end
	end
end

-- A dungeon's quests: { id, name, state ("done" | "carried" | "ahead"), level, needs } each. needs: the creatures to
-- kill, or that drop its items. nil: your guides have none.
function Run.Quests(map)
	local dungeon = ByMap(map)
	local block = dungeon and Block(dungeon.short, Sources(G.current))
	if not block then return nil end
	local out = {}
	for _, id in ipairs(block.quests) do
		local quest = D.Quest(id)
		local needs = {}
		for _, goal in ipairs(quest and quest.goals or NONE) do
			if goal.kind == "c" then
				needs[#needs + 1] = goal.id
			elseif goal.kind == "k" then
				for _, npc in ipairs(goal.ids) do needs[#needs + 1] = npc end
			elseif goal.kind == "i" then
				local item = D.Item(goal.id)
				for _, source in ipairs(item and item.sources or NONE) do
					if source.kind == "n" and not D.Dropless(source.id, goal.id) then needs[#needs + 1] = source.id end
				end
			end
		end
		out[#out + 1] = { id = id, name = D.Name("quests", id) or ("Quest " .. id), state = State(id),
			level = quest and quest.level or nil, xp = quest and quest.xp or nil, needs = needs }
	end
	return out
end

-- Danger (above) for an instance map: "city" or "land" and the faction's letter, or nil.
function Run.Danger(map)
	local dungeon = ByMap(map)
	if not dungeon then return nil end
	local how, _, whose = Danger(dungeon)
	return how, whose
end

-- Everything the journal shows of a dungeon's quests, in run order. nil: your guides have none.
--   { running, phase (the run's phase now, as PHASES labels it, or nil),
--     quests = { { id, name, state, level, xp, needs,
--                  giver, taker = { name, npc, at = { map, x, y } (0 to 1) or nil, inside (only in a dungeon) },
--                  first = { { id, name, state } } (prerequisites, nearest last), next = { id, name, state } or nil,
--                  goals = { { text, done } } (the game's objective text, only for quests in your log) } } }
function Run.Plan(map)
	local dungeon = ByMap(map)
	local rows = Run.Quests(map)
	if not (dungeon and rows) then return nil end
	local function Who(token)
		local at, thing = Spot(token)
		if not thing then return nil end
		local inside = false
		for _, place in ipairs(not at and thing.places or NONE) do
			if place.dungeon then inside = true end
		end
		-- Steps use percent, other addons 0 to 1.
		if at then at = { map = at.map, x = at.x / 100, y = at.y / 100 } end
		return { name = thing.name, npc = token.kind == "n" and thing.id or nil, at = at, inside = inside }
	end
	local side = L.Side()
	local function Row(id)
		return { id = id, name = D.Name("quests", id) or ("Quest " .. id), state = State(id) }
	end
	-- A quest's prerequisites back along its chain: all of preGroup, and the first of preSingle for your faction.
	local function First(id, into, depth, seen)
		local quest = D.Quest(id)
		if not quest or depth > DEPTH then return into end
		local function Take(pre)
			pre = math.abs(pre)
			local before = D.Quest(pre)
			if seen[pre] or not before or (before.side ~= "" and side ~= "" and before.side ~= side) then return false end
			seen[pre] = true
			First(pre, into, depth + 1, seen)
			into[#into + 1] = Row(pre)
			return true
		end
		for _, pre in ipairs(quest.preGroup or NONE) do Take(pre) end
		for _, pre in ipairs(quest.preSingle or NONE) do
			if Take(pre) then break end
		end
		return into
	end
	local out = { running = Run.Doing() == dungeon.short, quests = rows }
	for _, row in ipairs(rows) do
		local quest = D.Quest(row.id)
		if quest then
			row.xp = quest.xp
			row.giver, row.taker = Who(ns.Route.Usable(quest.starts)), Who(ns.Route.Usable(quest.ends))
			row.first = First(row.id, {}, 1, { [row.id] = true })
			if quest.next and quest.next > 0 then row.next = Row(quest.next) end
		end
		row.goals = {}
		if row.state == "carried" then
			for _, goal in ipairs(C_QuestLog.GetQuestObjectives(row.id) or NONE) do
				if goal.text and not issecretvalue(goal.text) and goal.text ~= "" then
					row.goals[#row.goals + 1] = { text = goal.text, done = goal.finished == true }
				end
			end
		end
	end
	if out.running then
		local run = ns.char.guide.run
		local guide = Run.Guide(run)
		local phase = guide and Phase(guide)
		out.phase = phase and PHASES[phase] and PHASES[phase][2] or nil
	end
	return out
end

function Run.DoingMap()
	local dungeon = ns.Detour(Run.Doing())
	return dungeon and dungeon.map or nil
end

function Run.StartMap(map)
	local dungeon = ByMap(map)
	if dungeon then Run.Start(dungeon.short) end
end

local UNITS = 10000   -- a map's width and height in T.db.doors, the data and World.lua
local doors   -- instance map -> its entrances, each { zone, x, y } (0 to 1), read from the data once
local function Doors()
	if doors then return doors end
	doors = {}
	for _, info in pairs(ns.data.dungeonInfo or NONE) do
		local instance, places = info:match("^[^%^]*%^[^%^]*%^[^%^]*%^(%d+)%^(.*)$")
		instance = tonumber(instance)
		if instance and not doors[instance] then
			local list = {}
			for zone, x, y in (places or ""):gmatch("(%d+)[^:;]*:(%d%d%d%d)(%d%d%d%d)") do
				list[#list + 1] = { tonumber(zone), tonumber(x) / UNITS, tonumber(y) / UNITS }
			end
			if list[1] then doors[instance] = list end
		end
	end
	return doors
end
-- A dungeon's entrance: { map, x, y } (0 to 1). Falls back to where you once walked in (T.db.doors). nil: not known.
function Run.Door(map)
	local list = Doors()[map]
	local door = list and list[1]
	if door then return { map = door[1], x = door[2], y = door[3] } end
	local noted = T.db and T.db.doors and T.db.doors[map]
	if noted then return { map = noted[1], x = noted[2] / UNITS, y = noted[3] / UNITS } end
end
-- The same for a dungeon with several entrances, but the one closest to where you last walked in.
function Run.DoorUsed(map)
	local list = Doors()[map]
	local noted = T.db and T.db.doors and T.db.doors[map]
	if not (list and list[2] and noted) then return Run.Door(map) end
	local W = ns.World
	local continent, north, west = W.ToWorld(noted[1], noted[2], noted[3])
	local best, nearest = list[1], math.huge
	for _, door in ipairs(list) do
		local on, n, w = W.ToWorld(door[1], door[2] * UNITS, door[3] * UNITS)
		if on and on == continent then
			local yards = W.Between(north, west, n, w)
			if yards < nearest then best, nearest = door, yards end
		end
	end
	return { map = best[1], x = best[2], y = best[3] }
end

-- ShyMaps, if it's on and has the dungeon journal.
local function Journal()
	local maps = Shy.addons.Maps
	return maps and maps.Dungeon and maps or nil
end

local function Tip(banner)
	local guide = banner.guide or G.current
	if not (guide and guide.run) then return end
	local lines = UI.Lines()
	lines:AddLine((guide.chain and "Quest chain: " or "Dungeon run: ") .. guide.title)
	local back = G.ByKey(ns.char.guide.run and ns.char.guide.run.back)
	local says
	if Run.Back() == "zone" then
		says = "Your zone's quests come back once these are done."
	elseif back then
		says = ("Your guide is on hold at %s. It picks up there once these are done."):format(back.name)
	else
		says = "Your guide is on hold. It picks up where you left it once these are done."
	end
	lines:AddLine(says, C.text[1], C.text[2], C.text[3], true)
	lines:AddLine(" ")
	for _, id in ipairs(guide.quests or NONE) do
		local state = State(id)
		local color = state == "done" and C.good or state == "carried" and C.text or C.dim
		lines:AddDoubleLine(D.Name("quests", id) or ("Quest " .. id), SAYS[state], color[1], color[2], color[3], C.dim[1], C.dim[2], C.dim[3])
	end
	UI.Tip(banner, lines, { side = "TOP" })
end

-- The phase of the step you're on: an index into PHASES, or for a chain which quest it is. nil: no step.
Phase = function(guide)
	for _, entry in ipairs(G.active) do
		if not entry.side then return guide.phases and guide.phases[entry.step.index] end
	end
	local waiting = G.waiting
	return waiting and guide.phases and guide.phases[waiting.step.index] or nil
end

local function Create(card)
	local b = CreateFrame("Button", nil, card)
	b:SetHeight(BANNER.tall)
	-- Dark on the left, where the text is.
	b.shade = b:CreateTexture(nil, "ARTWORK", nil, 1)
	b.shade:SetPoint("TOPLEFT", 1, -1)
	b.shade:SetPoint("BOTTOMRIGHT", -1, 1)
	b.shade:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(b.shade, "HORIZONTAL", 0, 0, 0, BANNER.shade, 0, 0, 0, 0.25)
	b.stripe = b:CreateTexture(nil, "OVERLAY")
	b.stripe:SetPoint("TOPLEFT", 1, -1)
	b.stripe:SetPoint("BOTTOMLEFT", 1, 1)
	b.stripe:SetWidth(BANNER.stripe)
	UI.Paint(b.stripe, Shy.Theme.Accent)
	-- The pulsing dot before DUNGEON RUN.
	b.dot = b:CreateTexture(nil, "OVERLAY")
	b.dot:SetSize(BANNER.dot, BANNER.dot)
	b.dot:SetPoint("TOPLEFT", BANNER.pad, -11)
	UI.Paint(b.dot, Shy.Theme.Accent)
	local breathe = b.dot:CreateAnimationGroup()
	breathe:SetLooping("BOUNCE")
	local fade = breathe:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.3)
	fade:SetDuration(BANNER.breathe)
	fade:SetSmoothing("IN_OUT")
	b.breathe = breathe
	-- `ground` lets UI.Letter pick a text color that reads on the picture. Without it the text keeps its color and only
	-- gets a shadow.
	b.kicker = UI.Letter(UI.Text(b, "", UI.TYPE.small, true, Shy.Theme.Accent), { least = "shadow" })
	b.kicker:SetPoint("LEFT", b.dot, "RIGHT", 5, 0)
	b.title = UI.Letter(UI.Text(b, "", UI.TYPE.heading, true, C.head), { least = "shadow", ground = BANNER.ground })
	b.title:SetPoint("TOPLEFT", BANNER.pad, -23)
	b.title:SetPoint("RIGHT", -BANNER.pad, 0)
	b.title:SetJustifyH("LEFT")
	b.title:SetWordWrap(false)
	b.sub = UI.Letter(UI.Text(b, "", UI.TYPE.note, true, C.text), { least = "shadow", ground = BANNER.ground })
	b.sub:SetPoint("TOPLEFT", BANNER.pad, -46)
	b.sub:SetWordWrap(false)
	b.count = UI.Letter(UI.Text(b, "", UI.TYPE.note, true, C.head), { least = "shadow", ground = BANNER.ground })
	b.count:SetPoint("TOPRIGHT", -BANNER.pad, -46)
	b.count:SetWordWrap(false)
	-- A bar and a word for each phase along the bottom. A chain has a bar for each quest and no words.
	b.phases = {}
	function b.Phase(i)
		local phase = b.phases[i]
		if not phase then
			local bar = b:CreateTexture(nil, "OVERLAY")
			bar:SetHeight(BANNER.line)
			local word = UI.Letter(UI.Text(b, "", UI.TYPE.tiny, true, C.dim), { least = "shadow" })
			word:SetWordWrap(false)
			word:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 3)
			phase = { bar = bar, word = word }
			b.phases[i] = phase
		end
		return phase
	end
	-- The way back to your guide is in the card's header (ns.WayBack), not here.
	b.journal = CreateFrame("Button", nil, b)
	b.journal.label = UI.Letter(UI.Text(b.journal, "Bosses and loot", UI.TYPE.small, true, C.dim), { least = "shadow" })
	b.journal.label:SetPoint("CENTER")
	b.journal:SetPoint("TOPRIGHT", -6, -5)
	b.journal:SetScript("OnEnter", function(self) UI.Ink(self.label, C.hot) end)
	b.journal:SetScript("OnLeave", function(self) UI.Ink(self.label, C.dim) end)
	b.journal:SetScript("OnClick", function()
		local maps, guide = Journal(), G.current
		if maps and guide and guide.run then maps:Dungeon(guide.map) end
	end)
	b:SetScript("OnEnter", function(self) Tip(self) end)
	b:SetScript("OnLeave", function(self) UI.TipHide(self) end)

	-- When a run starts, the banner fades in and a band of light sweeps across it (Flourish).
	b:SetClipsChildren(true)
	b.intro = b:CreateAnimationGroup()
	local rise = b.intro:CreateAnimation("Alpha")
	rise:SetFromAlpha(0)
	rise:SetToAlpha(1)
	rise:SetDuration(BANNER.intro)
	b.sheen = CreateFrame("Frame", nil, b)
	b.sheen:SetSize(BANNER.sheen, BANNER.tall)
	b.sheen:SetPoint("RIGHT", b, "LEFT", 0, 0)
	b.sheen:SetFrameLevel(b:GetFrameLevel() + 2)
	for i, from in ipairs({ { 0, 0.42 }, { 0.42, 0 } }) do
		local half = b.sheen:CreateTexture(nil, "OVERLAY")
		half:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(half, "HORIZONTAL", 1, 1, 1, from[1], 1, 1, 1, from[2])
		half:SetSize(BANNER.sheen / 2, BANNER.tall)
		half:SetPoint(i == 1 and "LEFT" or "RIGHT")
	end
	b.sheen:Hide()
	b.sweep = b.sheen:CreateAnimationGroup()
	b.sweep.move = b.sweep:CreateAnimation("Translation")
	b.sweep.move:SetDuration(BANNER.sweep)
	b.sweep.move:SetSmoothing("IN_OUT")
	b.sweep:SetScript("OnFinished", function() b.sheen:Hide() end)
	return b
end

local function Flourish(b, guide, width)
	b.intro:Play()
	b.sheen:Show()
	b.sweep.move:SetOffset(width + BANNER.sheen, 0)
	b.sweep:Play()
	PlaySound(SOUNDKIT.READY_CHECK)
	if Shy.Notices and Shy.Notices.Voice then
		Shy.Notices.Voice("shyquest-run", { priority = 5, hold = BANNER.notice, icon = "Interface\\AddOns\\ShyQuest\\Media\\ShyQuest",
			title = guide.title, under = guide.chain and "Quest chain" or "Dungeon run" })
	end
end

-- Places the banner `y` px down on host and returns the height it takes, 0 without a run. Card.lua calls it on every
-- layout. host: the card's scrolling body, or nil for the card. offset: px from the card's top to the host's top.
function Run.Banner(card, y, width, host, offset)
	host, offset = host or card, offset or 0
	local guide = G.current
	local b = card.runBanner
	if not (guide and guide.run and ns.Following()) then
		Dress(card, nil, width)
		if b then
			b:Hide()
			b.breathe:Stop()
		end
		return 0
	end
	if guide.picture == nil then
		local one = Picture(guide.map)
		guide.picture = one and one.file > 0 and one.cut and one or false
	end
	Dress(card, guide, width, offset + y + BANNER.tall)
	if not b then
		b = Create(card)
		card.runBanner = b
	end
	if b:GetParent() ~= host then b:SetParent(host) end
	b.guide = guide
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", 0, -y)
	b:SetPoint("TOPRIGHT", 0, -y)
	b.title:SetText(guide.title)
	b.kicker:SetText(guide.chain and "QUEST CHAIN" or "DUNGEON RUN")
	-- Without a picture, the dark shade becomes a wash of the run's color.
	local wash = not guide.picture and guide.theme and guide.theme.color or nil
	if b.wash ~= wash then
		b.wash = wash
		if wash then
			Shy.Gradient(b.shade, "HORIZONTAL", wash[1], wash[2], wash[3], 0.30, wash[1], wash[2], wash[3], 0.03)
		else
			Shy.Gradient(b.shade, "HORIZONTAL", 0, 0, 0, BANNER.shade, 0, 0, 0, 0.25)
		end
	end
	do
		local low, high = guide.low or 0, guide.high or 0
		local levels = high > 0 and high ~= low and ("levels %d-%d"):format(low, high) or ("level %d"):format(low)
		b.sub:SetText(guide.where and (guide.where .. "  \194\183  " .. levels) or levels)
		local done, carried, quests = 0, 0, guide.quests or NONE
		for _, id in ipairs(quests) do
			local state = State(id)
			if state == "done" then done = done + 1 elseif state == "carried" then carried = carried + 1 end
		end
		b.count:SetText(carried > 0 and ("%d of %d done  \194\183  %d in log"):format(done, #quests, carried)
			or ("%d of %d quests done"):format(done, #quests))
	end
	b.sub:SetWidth(math.max(40, width - BANNER.pad * 2 - b.count:GetStringWidth() - 10))
	local now = guide.now or Phase(guide) or 1
	local has = not guide.chain and guide.has and guide.has[1] and guide.has or nil
	if has then
		-- From a PHASES index to a bar. A phase without a bar uses the one before it.
		local at = 1
		for i, phase in ipairs(has) do
			if phase <= now then at = i end
		end
		now = at
	end
	local count = guide.chain and math.max(1, guide.count or 1) or has and #has or #PHASES
	-- Only lay the bars out for a new width or count, and only paint them for a new phase.
	local chained = guide.chain == true
	if b.laidWidth ~= width or b.laidCount ~= count or b.laidChain ~= chained or b.laidHas ~= has then
		b.laidWidth, b.laidCount, b.laidChain, b.laidHas, b.phase = width, count, chained, has, nil
		local each = (width - BANNER.pad * 2 - BANNER.phaseGap * (count - 1)) / count
		for i = 1, count do
			local phase = b.Phase(i)
			phase.bar:ClearAllPoints()
			phase.bar:SetPoint("BOTTOMLEFT", BANNER.pad + (i - 1) * (each + BANNER.phaseGap), 8)
			phase.bar:SetWidth(math.max(1, each))
			phase.bar:Show()
			phase.word:SetText(guide.chain and "" or PHASES[has and has[i] or i][2]:upper())
		end
		b.wordsFit = true
		for i = 1, count do
			if b.phases[i].word:GetStringWidth() > each + BANNER.phaseGap then b.wordsFit = false end
		end
		for i = count + 1, #b.phases do
			b.phases[i].bar:Hide()
			b.phases[i].word:SetText("")
		end
	end
	if b.phase ~= now then
		for i = 1, count do
			local phase = b.phases[i]
			if i == now then
				UI.Paint(phase.bar, Shy.Theme.Accent)
				UI.Ink(phase.word, Shy.Theme.Accent)
			elseif i < now then
				UI.Paint(phase.bar, Shy.Theme.Accent, 0.45)
				UI.Ink(phase.word, C.text)
			else
				UI.Paint(phase.bar, C.dim, 0.3)
				UI.Ink(phase.word, C.dim)
			end
		end
	end
	b.phase = now
	b.journal:SetShown(Journal() ~= nil and guide.map ~= nil)
	b.journal:SetSize(b.journal.label:GetStringWidth() + 8, 16)
	-- On a narrow card the kicker stops before the journal link, and only the current phase shows its word.
	local link = b.journal:IsShown() and b.journal:GetWidth() + 10 or 0
	b.kicker:SetWordWrap(false)
	b.kicker:SetWidth(math.max(20, width - BANNER.pad * 2 - BANNER.dot - 5 - link))
	for i = 1, count do b.phases[i].word:SetShown(b.wordsFit or i == now) end
	b:Show()
	if not b.breathe:IsPlaying() then b.breathe:Play() end
	if fresh then
		fresh = false
		Flourish(b, guide, width)
	end
	return BANNER.tall + BANNER.gap
end

-- The card's caption for a step of a run, such as "PICK UP  ·  THE DEADMINES". nil: not a run.
function Run.Caption(guide, index)
	if not (guide and guide.run) then return nil end
	if guide.chain then return "QUEST CHAIN  \194\183  " .. (guide.title or guide.name):upper() end
	local phase = PHASES[guide.phases and index and guide.phases[index] or 0]
	return (phase and phase[1] or "DUNGEON RUN") .. "  \194\183  " .. (guide.title or guide.name):upper()
end

-- Asking first. A dungeon's steps stay out of your guide until you say yes. When the guide reaches the quests of a
-- dungeon in your plan (ns.DungeonOn), one window asks about it and the others coming up soon, a row each:
--   Go     starts its run at once
--   Add    its steps join the guide, but only lead when you're near them
--   Later  asks again after a while or at a level (ns.LaterChoices). The default
--   Skip   drops its quests
-- Done applies every row. Closing the window counts as Later for the rows it asked about.
-- Answers are saved per character in ns.char.asked ("now", "along" or "skip"). "later" is a snooze instead.
-- Run.Dungeons opens the same window on request (`request`), with the dungeons near your level and those you picked
-- something for. There, only the rows you change and the ones it asks about are applied.
-- A click on a row's picture or name opens the dungeon in ShyMaps' journal.
local ASK = { width = 640, pad = 14, top = 40, later = 2, soon = 30, pic = 64, picH = 32, gap = 10, choice = 46,
	journal = 130,   -- the Dungeon journal button
	link = 10,       -- space before "Bosses and loot"
	choiceH = 20, sub = 24, row = 40, sign = 12, between = 10, done = 96, every = 120, foot = 34,
	-- later: seconds until it tries again when it can't ask. soon: guide steps ahead that count as coming up.
	-- reach: on request, how many levels above you a dungeon may start.
	reach = 3 }
local PICKS = { "now", "along", "later", "skip" }
local ALL = { "along", "later", "skip" }   -- no Go: only one run at a time
local MEANS = { now = "You go now. Your guide waits", along = "Comes up when you're near", skip = "Out of your guide for good",
	running = "You're running it now", ahead = "Asked when your guide gets there", out = "Not in your guide yet" }
local KEPT = "kept"          -- pick.later: already snoozed, leave it as it is
local ask                    -- the window, made on first use
local rows = {}
local shown = NONE           -- the dungeons in the window
local picks = {}             -- short name -> { how (one of PICKS, or nil), was (how it was when opened), later (a
                             -- LaterChoices key, or KEPT), own (you set `later` yourself), asking (not on request) }
local request = false        -- opened with Run.Dungeons
local pending = false        -- a retry is scheduled (Ask)

local function Asked()
	ns.char.asked = ns.char.asked or {}
	return ns.char.asked
end

-- Whether you added a dungeon: its steps only lead when you're near them (Guide.lua).
function ns.DungeonAlong(short)
	local asked = ns.char and ns.char.asked
	return asked ~= nil and asked[short] == "along"
end

-- Index of a dungeon's first step in a guide, or nil. Cached per guide.
local firsts = setmetatable({}, { __mode = "k" })
local function First(guide, short)
	local known = firsts[guide]
	if not known then
		known = {}
		firsts[guide] = known
	end
	local first = known[short]
	if first == nil then
		first = false
		local mark = 'dungeon="' .. short .. '"'
		for index, raw in ipairs(guide.raw) do
			if (type(raw) ~= "string" or raw:find(mark, 1, true)) and Own(guide, index, short) then
				first = index
				break
			end
		end
		known[short] = first
	end
	return first or nil
end

-- The dungeons to ask about now, lowest first: in your plan, with quests left, not answered yet, and reached by the
-- guide or within ASK.soon steps. Empty until the guide has reached at least one. This goes by step index, since a
-- dungeon's steps are hidden until you add it.
local function Due()
	local guide = G.current
	if not guide or guide.run or not ns.Following() then return NONE end
	local at
	for _, entry in ipairs(G.active) do
		if not entry.guide and not entry.side then
			at = entry.step.index
			break
		end
	end
	if not at then return NONE end
	local asked, due, come = Asked(), {}, false
	for _, dungeon in ipairs(ns.Detours()) do
		local short = dungeon.short
		-- ns.DungeonOn is false for a skipped one until you switch it back on in Settings.
		if (asked[short] == nil or asked[short] == "skip") and ns.DungeonOn(short) then
			local first = First(guide, short)
			if first and first <= at + ASK.soon and Run.Left(dungeon) then
				due[#due + 1] = dungeon
				come = come or first <= at
			end
		end
	end
	return come and due or NONE
end

-- The dungeons for the window on request, lowest first: near your level, picked in some way, or due. Only with quests
-- left.
local function Mine()
	local level, asked, ticked = UnitLevel("player"), Asked(), T.db.guide.dungeons
	local due, out = {}, {}
	for _, dungeon in ipairs(Due()) do due[dungeon] = true end
	for _, dungeon in ipairs(ns.Detours()) do
		local short = dungeon.short
		local low, high = ns.DungeonRange(dungeon)
		local near = level >= low - ASK.reach and (high == 0 or level <= high)
		local put = ns.Snoozed(short)
		local picked = ticked[short] == true or asked[short] == "along" or Run.Doing() == short or (put ~= nil and put ~= "for good")
		if (due[dungeon] or near or picked) and Run.Left(dungeon) then out[#out + 1] = dungeon end
	end
	return out
end

-- What a dungeon is set to now: one of PICKS, or nil.
local function Now(dungeon)
	local short = dungeon.short
	if Run.Doing() == short then return "now" end
	local put = ns.Snoozed(short)
	if put == "for good" then return "skip" end
	if put then return "later" end
	if Asked()[short] == "along" then return "along" end
	return nil
end

-- The default for Later: what you last picked, if this dungeon offers it.
local function Usual(dungeon)
	local want = ns.char.laterFor
	for _, one in ipairs(want and ns.LaterChoices(dungeon) or NONE) do
		if one.key == want then return want end
	end
	return ns.LATER
end

-- A row's pick, made on first use. asking: starts on Later. Otherwise it starts on what the dungeon is set to.
local function Pick(dungeon, asking)
	local pick = picks[dungeon.short]
	if not pick then
		if asking then
			pick = { how = "later", later = Usual(dungeon), asking = true }
		else
			local was = Now(dungeon)
			pick = { how = was, was = was, later = was == "later" and KEPT or Usual(dungeon) }
		end
		picks[dungeon.short] = pick
	end
	return pick
end

-- The dropdown items for Later.
local function Whiles(dungeon)
	local items = {}
	for i, one in ipairs(ns.LaterChoices(dungeon)) do items[i] = { value = one.key, text = one.text } end
	return items
end

-- "A", "A and B", "A, B and C", each name in white.
local function Names(list)
	local lit = {}
	for i, name in ipairs(list) do lit[i] = "|cffffffff" .. name .. "|r" end
	if #lit == 1 then return lit[1] end
	return table.concat(lit, ", ", 1, #lit - 1) .. " and " .. lit[#lit]
end

-- Picks only live while the window is open. A theme change can repaint a hidden row, and with a dungeon still set
-- that would make a stale pick: Go would look chosen already and do nothing.
local function Unrow()
	for _, row in ipairs(rows) do row.dungeon = nil end
end

-- Closes the window without applying anything.
local function Dismiss()
	shown, request = NONE, false
	wipe(picks)
	Unrow()
	if ask then ask:Hide() end
end

-- Closes the window and applies the rows. closed: closed without Done, so the rows it asked about count as Later and
-- the rest stay as they were.
local function Answer(closed)
	local list = shown
	shown, request = NONE, false
	Unrow()
	if ask then ask:Hide() end
	local asked, db, go = Asked(), T.db.guide, nil
	local added, skipped, off, whiles = {}, {}, {}, {}
	local applied = false   -- true once a setting changed, so the batch below calls ns.Apply
	local function Set(key, value)
		applied = Shy.Settings.Change("Quest", key, value) or applied
	end
	-- Puts a dungeon in your plan if it isn't yet. The ones the window asked about are in it already.
	local function Want(dungeon)
		if Pick(dungeon).asking then return end
		ns.TellDungeons()   -- adds the dungeons' settings if login hasn't yet
		if db.dungeonPlan == "never" then Set("guide.dungeonPlan", "ticked") end
		if db.dungeons[dungeon.short] ~= true and not (db.dungeonPlan == "ready" and ns.DungeonReady(dungeon)) then
			Set("dungeon." .. dungeon.short, true)
		end
	end
	local function Each(dungeon)
		local short, pick = dungeon.short, Pick(dungeon)
		local how = pick.how
		if closed then how = pick.asking and "later" or nil end
		local same = not pick.asking and how == pick.was and (how ~= "later" or pick.later == KEPT)
		if how == "now" and not same then
			ns.Unsnooze(short)
			asked[short], go = "now", dungeon
		elseif how == "along" and not same then
			ns.Unsnooze(short)
			Want(dungeon)
			asked[short] = "along"
			added[#added + 1] = dungeon.name
		elseif how == "skip" and not same then
			asked[short] = "skip"
			ns.Snooze(dungeon, "off", nil, true)
			skipped[#skipped + 1] = dungeon.name
		elseif how == "later" and not same then
			asked[short] = nil   -- so it asks again when the snooze ends
			Want(dungeon)
			local key = (closed or pick.later == KEPT) and Usual(dungeon) or pick.later
			local words = ns.SnoozeFor(dungeon, key, true).text:lower()
			if not off[words] then
				off[words] = {}
				whiles[#whiles + 1] = words
			end
			table.insert(off[words], dungeon.name)
		end
	end
	-- The batch calls ns.Apply once at its end if a setting changed. An error there must not stop Go from starting its run.
	local ok, err = pcall(Shy.Settings.Batch, function()
		for _, dungeon in ipairs(list) do Each(dungeon) end
		wipe(picks)
	end)
	if not ok then geterrorhandler()(err) end
	if #added > 0 then
		T:Print(("added %s to your guide. %s up when you're near."):format(Names(added),
			#added == 1 and "Its steps come" or "Their steps come"))
	end
	for _, words in ipairs(whiles) do T:Print(("put off %s %s."):format(Names(off[words]), words)) end
	if #skipped > 0 then
		T:Print(("took %s out of your guide. Switch %s back on in Settings, under Dungeon quests."):format(Names(skipped),
			#skipped == 1 and "it" or "them"))
	end
	if #added + #skipped + #whiles == 0 and not go then return end
	if ns.RefreshOptions then ns.RefreshOptions() end
	if not applied then
		ok, err = pcall(ns.Apply)
		if not ok then geterrorhandler()(err) end
	end
	if go then Run.Start(go.short) end
end

local Refresh   -- defined below

-- ShyMaps, if it has the dungeon journal.
local function Journal()
	local maps = Shy.addons.Maps
	return maps and maps.Dungeon and maps or nil
end

-- Opens the journal on a dungeon, or on its list. The window would cover it, so it closes, unless you've picked
-- something that isn't applied yet.
local function Read(map)
	local maps = Journal()
	if not maps then return end
	local changed = false
	for _, dungeon in ipairs(shown) do
		local pick = Pick(dungeon)
		local before = pick.was
		if pick.asking then before = "later" end
		if pick.how ~= before or pick.own then changed = true end
	end
	if not changed then Answer(true) end
	maps:Dungeon(map)
end

-- Lists the dungeon's quests still to do.
local function RowTip(row)
	local dungeon = row.dungeon
	local block = dungeon and Block(dungeon.short, Sources(G.current))
	if not block then return end
	local lines = UI.Lines()
	lines:AddLine(dungeon.name)
	for _, id in ipairs(block.quests) do
		local state = State(id)
		if state ~= "done" then
			local color = state == "carried" and C.text or C.dim
			lines:AddDoubleLine(D.Name("quests", id) or ("Quest " .. id), SAYS[state], color[1], color[2], color[3],
				C.dim[1], C.dim[2], C.dim[3])
		end
	end
	UI.Tip(row, lines, { side = "RIGHT" })
end

local function Row(i)
	local row = rows[i]
	if row then return row end
	local inner, left = ASK.width - ASK.pad * 2, ASK.pic + ASK.gap
	row = CreateFrame("Frame", nil, ask.face)
	row:SetWidth(inner)
	row.rule = row:CreateTexture(nil, "ARTWORK")
	row.rule:SetHeight(1)
	row.rule:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, ASK.between / 2)
	row.rule:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", 0, ASK.between / 2)
	UI.Paint(row.rule, C.border, UI.RULE.faint)
	row.pic = row:CreateTexture(nil, "ARTWORK")
	row.pic:SetSize(ASK.pic, ASK.picH)
	row.pic:SetPoint("TOPLEFT", 0, -2)
	row.name = UI.Text(row, "", UI.TYPE.label, true, C.head)
	row.name:SetPoint("TOPLEFT", left, -3)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.levels = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.levels:SetPoint("BOTTOMLEFT", row.name, "BOTTOMRIGHT", 6, 1)
	row.facts = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.facts:SetPoint("TOPLEFT", left, -ASK.sub)
	row.facts:SetJustifyH("LEFT")
	row.facts:SetWordWrap(false)
	-- The warning when the entrance is in the other faction's land (Danger).
	row.warn = UI.Text(row, "", UI.TYPE.note, false, C.alert)
	row.warn:SetPoint("TOPLEFT", left + ASK.sign + 5, -ASK.row)
	row.warn:SetWidth(inner - left - ASK.sign - 5)
	row.warn:SetJustifyH("LEFT")
	row.warn:SetWordWrap(true)
	row.sign = row:CreateTexture(nil, "OVERLAY")
	row.sign:SetSize(ASK.sign, ASK.sign)
	UI.GlyphArt(row.sign, "kill")
	row.sign:SetPoint("TOPRIGHT", row.warn, "TOPLEFT", -5, 0)
	-- Under the choice: what it means (row.means), or for Later how long (row.later).
	row.choice = UI.Segmented(row, { "Go", "Add", "Later", "Skip" }, function()
		-- Don't call Pick here: it would make a pick for a hidden row (see Unrow).
		local pick = row.dungeon and picks[row.dungeon.short]
		local how = pick and pick.how
		for n, each in ipairs(PICKS) do
			if each == how then return n end
		end
		return false
	end, function(n)
		local how = PICKS[n]
		Pick(row.dungeon).how = how
		-- Go doesn't wait for Done: it applies every row and starts the run.
		if how == "now" then return Answer(false) end
		Refresh()
	end, { width = ASK.choice * #PICKS + 4, height = ASK.choiceH })
	row.choice:SetPoint("TOPRIGHT")
	row.means = UI.Text(row, "", UI.TYPE.note, false, C.dim)
	row.means:SetPoint("TOPRIGHT", 0, -ASK.sub)
	row.means:SetJustifyH("RIGHT")
	row.later = UI.Dropdown(row, nil, {}, function()
		local pick = row.dungeon and picks[row.dungeon.short]
		return pick and pick.later
	end, function(key)
		local pick = Pick(row.dungeon)
		pick.later, pick.own = key, true
		ns.char.laterFor = key
		-- Rows you haven't set yourself follow this one. Those already snoozed don't.
		for _, other in ipairs(shown) do
			local theirs = Pick(other)
			if not theirs.own and theirs.later ~= KEPT and Usual(other) == key then theirs.later = key end
		end
		Refresh()
	end, { small = true, bare = true, say = function(value, item)
		if item then return item.text end
		-- KEPT isn't in the list, so show the time left ("for 20 min" becomes "20 min left").
		local put = value == KEPT and row.dungeon and ns.Snoozed(row.dungeon.short)
		if not put then return "" end
		local left = put:match("^for (.+)$")
		return left and (left .. " left") or (put:sub(1, 1):upper() .. put:sub(2))
	end })
	row.later:SetPoint("TOPRIGHT", 0, -(ASK.sub - 3))
	row.link = UI.Text(row, "Bosses and loot", UI.TYPE.note, true, Theme.Accent)
	row.link:SetPoint("LEFT", row.facts, "RIGHT", ASK.link, 0)
	row.over = CreateFrame("Button", nil, row)
	row.over:SetPoint("TOPLEFT")
	row.over:SetSize(inner - (ASK.choice * #PICKS + 4) - 8, ASK.row - 4)
	row.over:SetScript("OnEnter", function()
		UI.Ink(row.link, C.head)
		RowTip(row)
	end)
	row.over:SetScript("OnLeave", function()
		UI.Ink(row.link, Theme.Accent)
		UI.TipHide(row)
	end)
	row.over:SetScript("OnClick", function()
		if row.dungeon and row.dungeon.map then Read(row.dungeon.map) end
	end)
	rows[i] = row
	return row
end

local function Means(dungeon, how)
	if how == "now" and Run.Doing() == dungeon.short then return MEANS.running end
	if how then return MEANS[how] or "" end
	return ns.DungeonOn(dungeon.short) and MEANS.ahead or MEANS.out
end

Refresh = function()
	for i = 1, #shown do
		local row = rows[i]
		local how = Pick(row.dungeon).how
		row.choice:Refresh()
		row.means:SetText(Means(row.dungeon, how))
		row.means:SetShown(how ~= "later")
		row.later:SetShown(how == "later")
		if how == "later" then row.later:Refresh() end
	end
	ask.all:Refresh()
end

-- Lays out a row for each dungeon in `shown`.
local function Fill()
	local body, y = UI.Body(ask), ASK.top
	local inner, left = ASK.width - ASK.pad * 2, ASK.pic + ASK.gap
	local many = #shown > 1
	-- On request, only the ones that are due count as asked about.
	local asking = {}
	for _, dungeon in ipairs(request and Due() or shown) do asking[dungeon] = true end
	if request then
		ask.say:SetText(#shown > 0 and ("Dungeons near level %d, and any you picked."):format(UnitLevel("player"))
			or "No dungeon quests near your level.")
	else
		ask.say:SetText(many and ("Quests for %d dungeons are coming up."):format(#shown) or "A dungeon's quests are coming up.")
	end
	ask.say:SetWidth(many and inner - (ASK.choice * #ALL + 4) - 40 or inner)
	ask.say:ClearAllPoints()
	ask.say:SetPoint("TOPLEFT", body, "TOPLEFT", ASK.pad, -(y + 4))
	ask.all:SetShown(many)
	ask.allWords:SetShown(many)
	ask.all:ClearAllPoints()
	ask.all:SetPoint("TOPRIGHT", body, "TOPRIGHT", -ASK.pad, -y)
	y = y + ASK.choiceH + ASK.between + 4
	-- Width left of the choice, for the name and facts.
	local room = inner - left - (ASK.choice * #PICKS + 4) - 8
	for i, dungeon in ipairs(shown) do
		local row = Row(i)
		row.dungeon = dungeon
		Pick(dungeon, asking[dungeon])
		local one = dungeon.map and Picture(dungeon.map)
		if one and one.file > 0 and one.cut then
			row.pic:SetTexture(one.file)
			row.pic:SetTexCoord(one.cut[1], one.cut[3], one.cut[2], one.cut[4])
			row.pic:Show()
		else
			row.pic:Hide()
		end
		local low, high = ns.DungeonRange(dungeon)
		row.levels:SetText(high > 0 and high ~= low and (low .. "-" .. high) or tostring(low))
		row.name:SetText(dungeon.name)
		row.name:SetWidth(0)
		row.name:SetWidth(math.max(40, math.min(math.ceil(row.name:GetStringWidth()) + 1, room - row.levels:GetStringWidth() - 6)))
		local facts, where, count = {}, ZoneOf(dungeon), 0
		if where then facts[1] = where end
		local block = Block(dungeon.short, Sources(G.current))
		for _, id in ipairs(block and block.quests or NONE) do
			if not L.Done(id) then count = count + 1 end
		end
		if count > 0 then facts[#facts + 1] = count == 1 and "1 quest" or (count .. " quests") end
		local maps = dungeon.map and Journal()
		local worth = maps and maps.DungeonWorth and maps:DungeonWorth(dungeon.map)
		local chance = worth and worth.chance and math.floor(worth.chance * 100 + 0.5) or 0
		if chance >= 1 then facts[#facts + 1] = chance .. "% upgrade chance" end
		row.link:SetShown(maps ~= nil)
		row.facts:SetText(table.concat(facts, "  \194\183  "))
		row.facts:SetWidth(0)
		row.facts:SetWidth(math.max(1, math.min(math.ceil(row.facts:GetStringWidth()) + 1,
			room - (maps and row.link:GetStringWidth() + ASK.link or 0))))
		local danger, _, whose = Danger(dungeon)
		row.danger = danger
		row.warn:SetShown(danger ~= nil)
		row.sign:SetShown(danger ~= nil)
		local tall = ASK.row
		if danger then
			local side = THEIRS[whose]
			local color = danger == "city" and C.bad or C.alert
			row.warn:SetText(danger == "city"
				and ("The way in is by the %s capital. Its guards will attack you."):format(side)
				or ("It's in %s land. Watch out for their guards and players."):format(side))
			UI.Ink(row.warn, color)
			Theme.Tint(row.sign, color, 1)
			tall = tall + math.max(ASK.sign, row.warn:GetStringHeight()) + 4
		end
		row.later:SetItems(Whiles(dungeon))
		row:SetHeight(tall)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", body, "TOPLEFT", ASK.pad, -y)
		row:Show()
		y = y + tall + ASK.between
	end
	for i = #shown + 1, #rows do
		rows[i]:Hide()
		rows[i].dungeon = nil
	end
	ask.done:ClearAllPoints()
	ask.done:SetPoint("TOPRIGHT", body, "TOPRIGHT", -ASK.pad, -y)
	ask.every:ClearAllPoints()
	ask.every:SetPoint("TOPLEFT", body, "TOPLEFT", ASK.pad, -y)
	ask.every:SetShown(request)
	ask.journal:ClearAllPoints()
	ask.journal:SetPoint("TOPLEFT", body, "TOPLEFT", ASK.pad + (request and ASK.every + 6 or 0), -y)
	ask.journal:SetShown(Journal() ~= nil)
	UI.BodyFit(ask, ASK.width, y + ASK.foot)
	Refresh()
end

local function CreateAsk()
	ask = CreateFrame("Frame", "ShyQuestDungeonAsk", UIParent)
	ask:SetWidth(ASK.width)
	ask:SetPoint("TOP", UIParent, "TOP", 0, -150)
	ask:EnableMouse(true)
	ask:Hide()
	Shy.Layers.Window(ask, "toast")
	ask.rows = rows
	ask.head = UI.Head(ask, { size = "window", title = "Dungeon quests", close = function() Answer(true) end })
	-- The text and rows need a frame above the body, or the body's background covers them.
	ask.face = CreateFrame("Frame", nil, ask)
	ask.face:SetAllPoints(ask)
	ask.say = UI.Text(ask.face, "", UI.TYPE.body, false, C.text)
	ask.say:SetJustifyH("LEFT")
	ask.say:SetWordWrap(false)
	-- One pick for every row. Lit when all rows have the same.
	ask.all = UI.Segmented(ask.face, { "Add", "Later", "Skip" }, function()
		local same
		for i, dungeon in ipairs(shown) do
			local how = Pick(dungeon).how
			if i == 1 then
				same = how
			elseif same ~= how then
				return false
			end
		end
		for n, each in ipairs(ALL) do
			if each == same then return n end
		end
		return false
	end, function(n)
		for _, dungeon in ipairs(shown) do Pick(dungeon).how = ALL[n] end
		Refresh()
	end, { width = ASK.choice * #ALL + 4, height = ASK.choiceH })
	ask.allWords = UI.Text(ask.face, "ALL", UI.TYPE.small, true, C.dim)
	ask.allWords:SetPoint("RIGHT", ask.all, "LEFT", -8, 0)
	ask.done = UI.Button(ask.face, "Done", ASK.done, function() Answer(false) end)
	ask.every = UI.Button(ask.face, "Every dungeon", ASK.every, function(self) Run.Pick(self) end)
	ask.journal = UI.Button(ask.face, "Dungeon journal", ASK.journal, function() Read(nil) end)
	-- The window opens by itself, so the gamepad must not start on the choice for all rows.
	UI.PadFirst(ask, function()
		for _, row in ipairs(rows) do
			-- A dropdown is a plain frame: the cursor needs its button. Without one, start on Add, as Go acts at once.
			if row:IsVisible() then return row.later:IsShown() and row.later.button or row.choice.buttons[2] end
		end
		return ask.done
	end)
end

-- Opens the window if a dungeon is due. Tries again later in combat, on a flight or while you're dead.
local function Ask()
	pending = false
	if #shown > 0 or request or IsInInstance() then return end
	local due = Due()
	if #due == 0 then return end
	local other = _G.ShyQuestOffGuide   -- opens in the same spot
	if InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player") or (other and other:IsShown()) then
		pending = true
		return C_Timer.After(ASK.later, Ask)
	end
	-- You switched a skipped one back on, so the old answer no longer counts.
	local asked = Asked()
	for _, dungeon in ipairs(due) do
		if asked[dungeon.short] == "skip" then asked[dungeon.short] = nil end
	end
	if not ask then CreateAsk() end
	wipe(picks)
	shown = due
	Fill()
	ask:Show()
end

local function Same(a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return true
end

-- Opens the window on request. If it is already open, your picks stay.
function Run.Dungeons()
	if not ns.char then return end
	if not ask then CreateAsk() end
	if not ask:IsShown() then wipe(picks) end
	request = true
	shown = Mine()
	Fill()
	ask:Show()
	ask:Raise()
end

-- map: the instance of the run that started. nil: a run ended.
Shy:On("SHY_DUNGEON_RUN", function(map)
	if map then
		if ask and ask:IsShown() then Dismiss() end
		return
	end
	-- No row is running any more.
	for _, pick in pairs(picks) do
		if pick.was == "now" then
			pick.was = nil
			if pick.how == "now" then pick.how = nil end
		end
	end
	if ask and ask:IsShown() then Refresh() end
end)

ns.OnRoute(function(rebuilt)
	if not rebuilt then return end
	if #shown > 0 or request then
		-- Update the open window. On request it stays open even with no rows left.
		local list = request and Mine() or Due()
		if #list == 0 and not request then
			shown = NONE
			ask:Hide()
		elseif not Same(list, shown) then
			shown = list
			Fill()
		end
		return
	end
	if not pending then Ask() end
end, true)

-- /shy quest dungeon [name]: starts a run by short name or part of a name ("dead", "dm"). "stop" ends it. No name
-- lists the dungeons.
function Run.Command(words)
	words = strtrim(words or ""):lower()
	if words == "stop" then
		if Run.Doing() then Run.Stop() else T:Print("no dungeon run to stop.") end
		return
	end
	local dungeons = ns.Detours()
	if words ~= "" then
		-- Short names first: "st" is Sunken Temple, but it's also part of "The Stockade".
		local found
		for _, dungeon in ipairs(dungeons) do
			if dungeon.short:lower() == words then
				found = dungeon
				break
			end
			if not found and dungeon.name:lower():find(words, 1, true) then found = dungeon end
		end
		if found then return Run.Start(found.short) end
	end
	local names = {}
	for _, dungeon in ipairs(dungeons) do names[#names + 1] = dungeon.name end
	T:Print(#names > 0 and ("dungeons with quests in your guides: %s. Type |cff888888/shy quest dungeon <name>|r."):format(table.concat(names, ", "))
		or "your guides have no dungeon quests.")
end
