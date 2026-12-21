-- (A quest chain followed is a run too, made by Chain.lua: Run.Begin, a guide with `chain` set, its own words on the
-- banner and its color for the card's.)
-- A dungeon run: every step you still need for one dungeon's quests, as a guide of its own that stands in
-- for yours until they are done, whatever your place in it. It is made from your faction's guides: first
-- the quests the dungeon's own wait on (each from the guide that takes it, and whatever those wait on in
-- turn, oldest first), then the dungeon's steps as the guides have them: pick up, the run, hand in. It
-- starts at its first step, passes whatever you have done already, and when nothing is left (or you
-- stop it) your guide is back where you left it. Guide.lua keeps the run current (ns.char.guide.run).
-- The first time a dungeon's step leads your guide, you're asked before you travel ("Asking first", below).

local _, ns = ...
local T = ns.T
local G, D, L = ns.Guide, ns.Data, ns.Log

local Run = {}
ns.Run = Run

local GROUP = "Dungeon quests"   -- the run's guide group: its saved place has a key of its own
local DEPTH = 8                  -- quests followed back from the dungeon's own
local NONE = {}
local COMMANDS = { "accept", "complete", "collect", "turnin" }
-- A step taken from a levelling guide keeps the tasks for the quests the run wants and what helps with
-- them (who to find, words, buttons, places); errands of that guide's own (a flight, the hearth, a
-- vendor) and other quests' tasks stay there, with whatever belongs to them.
local QUESTED = { accept = true, turnin = true, objective = true, collect = true, abandon = true }
local HELPS = { target = true, kill = true, scan = true, note = true, gossip = true, pickGossip = true, useItem = true,
	useSpell = true, macro = true, place = true, path = true, timer = true, noCheckbox = true, talk = true }

-- A run's phases, in order: { the step caption's words, the banner's label }.
-- A run's phases, in the order you meet them: the card's caption for a step, and the word on the banner. A run
-- shows only those it has something left in (its `has`): one with nothing by the door has no Outside.
local PHASES = { { "GETTING READY", "Ready" }, { "PICK UP", "Pick up" }, { "OUTSIDE THE DUNGEON", "Outside" },
	{ "IN THE DUNGEON", "Dungeon" }, { "HAND IN", "Hand in" } }
local PHASE = { ready = 1, pickup = 2, outside = 3, dungeon = 4, hand = 5 }
local made = {}      -- short name -> the run's guide this session (false: none to make)
local blocks = {}    -- short name -> { guide, indexes, quests }: the dungeon's own steps
local fresh = false  -- a run just started: the banner comes in with its flourish (Banner)
local began          -- when the run began, until it ends
local QUICK = 5      -- seconds: a run over this soon, unsaid, never showed a step (Run.Ended says so)

local function Read(raw)
	if type(raw) == "table" then return raw end
	local make = type(raw) == "string" and loadstring("return " .. raw)
	local step = make and make()
	return type(step) == "table" and step or nil
end

-- The quests a step's `when` says must be handed in first: { quest, is = "done" }, alone, among `all`, or as
-- what `among` someone `needs`. (Never inside `no` or `any`: those don't say a quest is needed.)
local function Waits(when, into)
	if type(when) ~= "table" then return into end
	if when.quest ~= nil and when.is == "done" then
		for _, id in ipairs(type(when.quest) == "table" and when.quest or { when.quest }) do into[#into + 1] = id end
	end
	for _, member in ipairs(type(when.all) == "table" and when.all or NONE) do Waits(member, into) end
	if when.needs ~= nil then Waits(when.needs, into) end
	return into
end

-- The guides a run is made from: the one it stands in for first, then this character's chain, then any
-- other of its own (a careful route only on the hardcore route).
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

-- Is this one of the dungeon's own steps (not one for when it isn't run).
local function Own(guide, index, short)
	for _, element in ipairs(G.Step(guide, index).elements) do
		if element.command == "dungeon" then
			local not_, name = element.args:match("^(!?)(%w+)")
			if name == short and not_ == "" then return true end
		end
	end
	return false
end

-- The dungeon's own steps, from the first guide that has them (every guide that has them has the same).
-- Read as text first: only steps that name the dungeon are parsed.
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

-- A step of a levelling guide, cut to the run's quests: nil when none of its quest tasks is for them.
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
	-- (Alone here: no side step, label or loop of the guide it came from.)
	return { when = step.when, at = step.at, tasks = tasks }
end

local function IdOf(guide, index)
	return guide.ids and guide.ids[index] or (guide.name .. "#" .. index)
end

-- Where a dungeon is: the zone of its first way in (Data/Dungeons.lua's fifth field, "map:xy;..."), or nil.
local function ZoneOf(dungeon)
	local info = ns.data.dungeonInfo and ns.data.dungeonInfo[dungeon.area]
	local door = info and tonumber(info:match("^[^%^]*%^[^%^]*%^[^%^]*%^[^%^]*%^(%d+)"))
	return door and ns.World.MapName(door) or nil
end

-- How risky a dungeon's way in is for you: "city" (by the other side's capital) or "land" (in their land), with
-- that zone's map and whose it is. nil when any way in is in your land or contested land (Data/Lands.lua).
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
		-- (The safest way in is the one that counts.)
		if not worst or (worst == "city" and how == "land") then worst, at = how, map end
	end
	return worst, at, at and lands[at]
end

-- Where a quest's giver or taker stands (an NPC or an object, out in the world), as a step's place.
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

-- A step at whoever gives or takes a quest.
local function Visit(token, task)
	local at, thing = Spot(token)
	local tasks = {}
	if thing and token.kind == "n" then tasks[1] = { type = "target", who = { name = thing.name, npc = thing.id } } end
	tasks[#tasks + 1] = task
	return { at = at, tasks = tasks }
end

-- The steps of a quest no guide has, from the quest data: { kind, step } for the ones `has` lacks (pick it up, its
-- objectives, hand it in).
local function Written(quest, has)
	local out = {}
	if not has.accept then out[#out + 1] = { "accept", Visit(ns.Route.Usable(quest.starts), { type = "accept", quest = quest.id }) } end
	if not has.complete and not has.collect and #quest.goals > 0 then
		local tasks = {}
		for n = 1, #quest.goals do tasks[n] = { type = "objective", quest = quest.id, objective = n } end
		out[#out + 1] = { "objective", { when = { quest = quest.id, is = "active" }, tasks = tasks } }
	end
	if not has.turnin then out[#out + 1] = { "turnin", Visit(ns.Route.Usable(quest.ends), { type = "turnin", quest = quest.id }) } end
	return out
end
Run.Written = Written   -- (a quest chain's steps are written the same way: Chain.lua)

-- Whether a quest's work is done out in the world, not inside a dungeon: every objective has somewhere outside one
-- to do it (the miners by the Deadmines' door).
-- Returns where, an objective each ({ map, x, y }: a step's place, so the route and the arrow lead there from
-- anywhere). nil when any objective is only inside.
local function OutThing(kind, id)
	local thing = D.Thing(kind, id)
	for _, place in ipairs(thing and thing.places or NONE) do
		if not place.dungeon and place.points[2] then
			return { map = place.map, x = place.points[1] / 100, y = place.points[2] / 100 }
		end
	end
	return nil
end
local function Outdoors(quest)
	local places = {}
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
		if not at then return nil end
		places[n] = at
	end
	return #places > 0 and places or nil
end

-- The run's guide for a dungeon, or nil when its guides have no steps for it. `prefer`: the guide it stands
-- in for, whose own copy of the dungeon's steps it takes.
local function Make(dungeon, prefer)
	local sources = Sources(prefer)
	local block = Block(dungeon.short, sources)
	if not block then return nil end
	local home = block.guide
	local taken = {}
	for _, id in ipairs(block.quests) do taken[id] = true end

	-- Where a quest is taken: the first guide with a step accepting it.
	local function Where(id)
		for _, guide in ipairs(sources) do
			local list = G.Asks(guide).accept[id]
			if list and #list > 0 then return guide, list end
		end
	end

	-- The quests to do first, in the order they are found, each after what it waits on: all of preGroup, one of
	-- preSingle (the first a guide takes, unless one is handed in already), and what the steps taking it wait on.
	-- after[id]: the quests found for it.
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
	-- (Only for what is left: a quest handed in asks for nothing before it, whatever the data says it waited on.)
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

	-- Their steps, each from the first guide that has that kind for the quest, in the guides' order.
	local rank, seen, picked, has = {}, {}, {}, {}
	for at, guide in ipairs(sources) do rank[guide] = at end
	-- (The chain guides go before any other: a guide the character never plays stands last.)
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

	-- What no guide has for a quest is written from the quest data, after the last step for it or for what it
	-- waits on.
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

	-- Each step's phase (PHASES): what the dungeon's quests wait on is getting ready; its own steps are picking
	-- up, the dungeon or handing in, by what they ask, never going back a phase along the way.
	-- left: the phases with something still to do in them, as the run is made.
	local raws, ids, phases, left = {}, {}, {}, {}
	for _, entry in ipairs(list) do
		raws[#raws + 1] = entry.raw
		ids[#ids + 1] = entry.id
		phases[#raws] = PHASE.ready
		left[PHASE.ready] = true
	end
	-- What the dungeon's own steps ask of each of its quests. A quest they only take and hand in (its work is by
	-- the door, or the guide left it out) gets its objectives written from the quest data, before the first
	-- hand-in. Without them a run with only those quests left has no step to show.
	-- firstIn, firstWork: the first of the block's steps that hands a quest in, and that has work of its own.
	-- door: where the guide stands the dungeon's own work (its way in).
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
	-- (Their work is one step, a line an objective: they are done side by side, and one step a quest would show
	-- only the first. Two where some is out by the door and some inside: each says where it is. One handed in
	-- already has none.)
	local outside, inside, ends = { tasks = {}, quests = {} }, { tasks = {}, quests = {} }, {}
	for _, id in ipairs(block.quests) do
		local quest = not L.Done(id) and D.Quest(id)
		for _, step in ipairs(quest and Written(quest, own[id] or { accept = true }) or NONE) do
			if step[1] == "objective" then
				-- (Each line with its place: where its work is out in the world, or the dungeon's door.)
				local places = Outdoors(quest)
				local into = places and outside or inside
				into.quests[#into.quests + 1] = id
				for _, task in ipairs(step[2].tasks) do
					task.at = places and places[task.objective] or door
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
	-- (What is written is written for a quest not handed in: there is always something left in it.)
	local function Put(entries, least)
		for _, entry in ipairs(entries) do
			raws[#raws + 1] = entry.raw
			ids[#ids + 1] = entry.id
			phase = math.max(phase, least)
			phases[#raws] = phase
			left[phase] = true
		end
	end
	-- Whether one of the dungeon's own steps still asks something of you: a quest to take that you neither hold
	-- nor handed in, or work or a hand-in for one not handed in. A step that names no quest always does.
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
	-- (What is by the door comes before the dungeon's own work: you pass it on the way in. What is inside goes with
	-- that work, before the first hand-in.)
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

-- Whether any of a dungeon's own quests is still to hand in.
function Run.Left(dungeon)
	local block = Block(dungeon.short, Sources(G.current))
	if not block then return false end
	for _, id in ipairs(block.quests) do
		if not L.Done(id) then return true end
	end
	return #block.quests == 0
end

-- What the run hands back to when it ends: "zone" (it began in zone mode) or "guide"; and the words for going there,
-- short (the banner's link) or whole (a menu's).
function Run.Back()
	local run = ns.char and ns.char.guide and ns.char.guide.run
	return type(run) == "table" and run.zone and "zone" or "guide"
end
function Run.BackWords(short)
	if Run.Back() == "zone" then return short and "Back to zone" or "Back to zone quests" end
	return short and "Back to guide" or "Back to my guide"
end

-- The dungeon being run (its short name), or nil.
function Run.Doing()
	local run = ns.char and ns.char.guide and ns.char.guide.run
	return type(run) == "table" and run.short or nil
end

-- The run's guide (Guide.lua asks while a run lasts): made once a session, and anew by Start.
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

-- Starts a run from its first step. A run started during another stands in for the same guide.
function Run.Start(short)
	local dungeon = ns.Detour(short)
	if not dungeon or not ns.char then return end
	if not Run.Left(dungeon) then
		T:Print(("you've done every quest for |cffffffff%s|r."):format(dungeon.name))
		return
	end
	-- (A run shows in the quest window: from the simple tracker, the window comes back.)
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

-- A run begun, of any kind: make(the guide it stands in for) gives its guide (nil: there is none, and nothing
-- changes); `chain`: what a quest chain's is made of again after a reload (Chain.lua). The guide it stands in for
-- keeps its place; a run begun during another stands in for the same guide. Returns the guide, and whether it
-- began in zone mode.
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
	-- From zone mode the card follows the run, and goes back to zone mode when it ends (Run.Ended).
	-- flipped: the run turned the guide on, for every character on the profile, and turns it off again.
	local zone = (was and was.zone) or (not ns.Following()) or nil
	local flipped = (was and was.flipped) or (zone and not T.db.guide.follow) or nil
	state.run = { short = short, back = back, picked = picked, zone = zone, flipped = flipped, chain = chain }
	if zone and not T.db.guide.follow then T.db.guide.follow = true end
	G.Run(guide)
	Shy:Fire("SHY_DUNGEON_RUN", guide.map)
	if zone and not was then ns.Apply() end
	return guide, zone
end

-- A run over (Guide.lua's EndRun): one started from zone mode puts the card back in it. `kept`: a guide was picked
-- or found again by hand, so the card stays on the guide.
function Run.Ended(run, kept, said)
	Shy:Fire("SHY_DUNGEON_RUN", nil)
	-- (Over the moment it began, with nothing said: it had no step to show. Said, or Go looks broken.)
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
			-- At the top level the style is this character's levelling help; the run's own switch goes back.
			T.db.guide.follow = false
			ns.Apply()
		end
	end)
end

-- Ends the run: back to the guide it stood in for, at its place. `kept`: the card stays on the guide even when the
-- run began in zone mode (Guide picked on the card's switch).
function Run.Stop(kept)
	if not Run.Doing() then return end
	local back = G.StopRun(kept == true)
	T:Print(back and ("back to |cffffffff%s|r."):format(back.name) or "back to your guide.")
end

-- The guide menu's entries (GuideWindow.lua's list): a dungeon of this faction's guides to run, each with its
-- levels, and the way back to your guide during one.
-- Whether there is a run to offer: a dungeon this faction's guides have quests for. (In zone mode too: a run
-- shows the guide while it lasts.)
function Run.Offered()
	return #ns.Detours() > 0
end

-- Each dungeon with its levels (or "all done", not to be picked), the one being run picked.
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

function Run.Menu(root)
	if not Run.Offered() then return end
	root:CreateDivider()
	local menu = root:CreateButton("Get dungeon quests")
	menu:SetSub("Every step for one dungeon's quests")
	Dungeons(menu)
	root:CreateButton("Your dungeons...", function() Run.Dungeons() end):SetSub("Add, put off or skip each one")
	if Run.Doing() then root:CreateButton(Run.BackWords(), Run.Stop) end
end

-- The Dungeon mode's menu (the card's switch): the dungeons, then the way back.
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
	end, { row = owner })   -- (the menu opens from the button that was clicked)
end

-- The dungeon's theme. In Dungeon mode what the card holds becomes the dungeon's: its colors (Theme.Scope: every part
-- of the card painted in the accent or the palette takes the dungeon's color instead) and its picture (the loading
-- screen, as the dungeons step of setup shows it) behind the card's whole header, fading out under it. Its housing
-- stays yours: the frame, the line under the header and its title wear your look and your accent (Housing). At the header's foot the banner on that picture: DUNGEON RUN with a live light, the
-- dungeon's name, where it is and its levels, how many of its quests are done with a line along its foot filling as
-- they are (half lit for those in your log), and the way back (to the guide, or zone mode when the run began there).
-- Its words are lettered by the kit for the ground they stand on (UI.Letter). Hovered, it names each quest and where
-- it stands. A run started comes in with a sweep of light across the banner, the ready sound and the top's notice.
-- The run over, the card is the theme's again.
local UI = Shy.UI
local C = UI.colors
local Theme = Shy.Theme
local BANNER = { tall = 88, gap = 6, stripe = 3, pad = 12, line = 3, phaseGap = 6, shade = 0.75, dot = 6,
	sweep = 0.9, sheen = 70, intro = 0.35, breathe = 1.1, notice = 6, art = 0.62, fade = 46,
	ground = { 0.04, 0.04, 0.05 } }   -- ground: what the banner's words stand on, the picture under its shade
-- Each dungeon's color and look (Shy.Instances.Theme, by instance map), by the short name its guides use.
function Run.Theme(short)
	local dungeon = ns.Detour(short)
	return dungeon and Shy.Instances and Shy.Instances.Theme(dungeon.map) or nil
end

-- The card's housing, which keeps your theme in a run: its frame and look (shyHousing, the look's own parts), the line
-- under its header and the header with its title.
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

-- The card in the dungeon's theme (`guide` a run's), or back in the theme's own (nil). Asked at every layout: it
-- changes only what differs.
local function Dress(card, guide, width, reach)
	-- (A run's dungeon keeps its theme: looked up once for its guide.)
	if guide and guide.theme == nil then guide.theme = Run.Theme(guide.run) or false end
	local theme = guide and guide.theme or nil
	local color = theme and theme.color
	if color then
		Theme.Scope(card, color[1], color[2], color[3], Housing(card))
	elseif Theme.Scoped(card) then
		Theme.Scope(card)
	end
	-- The header: the picture behind the card's top down to the banner's foot (`reach`), then fading out over FADE.
	-- Two pieces of one crop: `art` solid, `artFoot` the fade.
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
		-- (Cut to the card as it stands, inside its rim: folded to its header, none of it hangs below.)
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
		-- The cut is 2:1: as wide as the header, cut down at its sides to the header's shape (or at top and foot
		-- when the header is the wider).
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

-- A quest's state: "done", "carried" or "ahead".
local function State(id)
	if L.Done(id) then return "done" end
	if L.Has(id) then return "carried" end
	return "ahead"
end
local SAYS = { done = "Handed in", carried = "In your log", ahead = "To pick up" }

local Phase   -- (written below, with the banner it is for)

-- For other addons (the maps' dungeon journal), by instance map.
local function ByMap(map)
	for _, dungeon in ipairs(map and ns.Detours() or NONE) do
		if dungeon.map == map then return dungeon end
	end
end

-- A dungeon's own quests: { { id, name, state ("done" | "carried" | "ahead"), level, needs = { creature, ... } } },
-- needs the creatures a quest asks you to kill or that drop what it asks for; nil where your guides have none.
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
			level = quest and quest.level or nil, needs = needs }
	end
	return out
end

-- A dungeon's quests as a journal reads them, in the order the run takes them, and how the run stands:
--   { running (its run is on), phase (the run's phase now: "Pick up", "Dungeon" ..., or nil),
--     quests = { { id, name, state, level, xp, needs,
--                  giver, taker = { name, npc, at = { map, x, y } or nil (shares of the map, 0 to 1, as :Go
--                  takes them), inside (it stands in the dungeon) },
--                  first = { { id, name, state } } (what it waits on, the nearest last), next = { id, name } or nil,
--                  goals = { { text, done } } (a quest in your log: what it asks, as the game words it) } } }
-- nil where your guides have no quests for it.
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
		-- (A step's place is in hundredths of the map; a place handed to another addon is a share of it.)
		if at then at = { map = at.map, x = at.x / 100, y = at.y / 100 } end
		return { name = thing.name, npc = token.kind == "n" and thing.id or nil, at = at, inside = inside }
	end
	local side = L.Side()
	local function Row(id)
		return { id = id, name = D.Name("quests", id) or ("Quest " .. id), state = State(id) }
	end
	-- What a quest waits on, back along its chain: every one of its group, the first of its singles that is yours.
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

-- The instance map of the dungeon being run, or nil.
function Run.DoingMap()
	local dungeon = ns.Detour(Run.Doing())
	return dungeon and dungeon.map or nil
end

function Run.StartMap(map)
	local dungeon = ByMap(map)
	if dungeon then Run.Start(dungeon.short) end
end

-- Where a dungeon's way in is: { map, x, y } (shares of the map), from the data's first way in, else the door you
-- noted going in; nil where neither knows.
-- (The data's doors are read once, by instance map: { zone, x, y } each. Only the data changes them.)
local doors
local function Doors()
	if doors then return doors end
	doors = {}
	for _, info in pairs(ns.data.dungeonInfo or NONE) do
		local instance, places = info:match("^[^%^]*%^[^%^]*%^[^%^]*%^(%d+)%^(.*)$")
		instance = tonumber(instance)
		if instance and not doors[instance] then
			local zone, x, y = (places or ""):match("(%d+)[^:;]*:(%d%d%d%d)(%d%d%d%d)")
			if zone then doors[instance] = { tonumber(zone), tonumber(x) / 10000, tonumber(y) / 10000 } end
		end
	end
	return doors
end
function Run.Door(map)
	local door = Doors()[map]
	if door then return { map = door[1], x = door[2], y = door[3] } end
	local noted = T.db and T.db.doors and T.db.doors[map]
	if noted then return { map = noted[1], x = noted[2], y = noted[3] } end
end

-- The maps' journal, where it is: the dungeon's bosses and loot.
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

-- The phase the run is in: its main live step's (1 to #PHASES; a chain's: which of its quests), or nil.
Phase = function(guide)
	for _, entry in ipairs(G.active) do
		if not entry.side then return guide.phases and guide.phases[entry.step.index] end
	end
	local waiting = G.waiting
	return waiting and guide.phases and guide.phases[waiting.step.index] or nil
end

local function Create(card)
	-- (No housing of its own: it heads the card's body, the dungeon's picture behind it and the card's header, Dress.)
	local b = CreateFrame("Button", nil, card)
	b:SetHeight(BANNER.tall)
	-- Dark on the left where the words are, clearing toward the right.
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
	-- The live light before DUNGEON RUN, breathing while the run lasts.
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
	-- The words stand on the picture: lettered by the kit for that ground (UI.Letter), its ink, outline and shadow
	-- what reads there; the accent's words and the link keep their own ink, a shadow under them at the least.
	b.kicker = UI.Letter(UI.Text(b, "", UI.TYPE.small, true, Shy.Theme.Accent), { least = "shadow" })
	b.kicker:SetPoint("LEFT", b.dot, "RIGHT", 5, 0)
	b.title = UI.Letter(UI.Text(b, "", UI.TYPE.heading, true, C.head), { least = "shadow", ground = BANNER.ground })
	b.title:SetPoint("TOPLEFT", BANNER.pad, -23)
	b.title:SetPoint("RIGHT", -BANNER.pad, 0)
	b.title:SetJustifyH("LEFT")
	b.title:SetWordWrap(false)
	-- Under the name: where it is and its levels; at the foot's right, how many of its quests are done; along the
	-- foot, a line filling as they are (half lit for those in your log).
	b.sub = UI.Letter(UI.Text(b, "", UI.TYPE.note, true, C.text), { least = "shadow", ground = BANNER.ground })
	b.sub:SetPoint("TOPLEFT", BANNER.pad, -46)
	b.sub:SetWordWrap(false)
	b.count = UI.Letter(UI.Text(b, "", UI.TYPE.note, true, C.head), { least = "shadow", ground = BANNER.ground })
	b.count:SetPoint("TOPRIGHT", -BANNER.pad, -46)
	b.count:SetWordWrap(false)
	-- The run's phases along the foot (Getting ready, Pick up, Dungeon, Hand in): a bar and its word each, the one
	-- you're in lit, those behind you half lit, those ahead dim. Laid across in Banner.
	-- (A chain's are its quests, a bar each and no word: made as they are needed, Banner.)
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
	-- At the top right, the dungeon's bosses and loot (the maps' journal, where it is). (The way back is the card's
	-- header's, as every way back is: ns.WayBack.)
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

	-- The flourish of a run started: the banner fades in, and a band of light sweeps across its picture.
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

-- A run started: in it comes, its name on the top's notice, with the ready sound.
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

-- Lays the banner at `y` on `host` (the card's body, where it scrolls with the lead; the card itself if none),
-- `width` wide; `offset` is how far under the card's top the host's top stands. Card.lua asks as it lays its body
-- out. Returns the height it takes, 0 when there is no run. A dungeon run and a quest chain have one: it says what
-- you're doing. Your route and a step you took have none: the lead's caption and its wash say it.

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
	-- (No picture behind it: a wash of the run's own color, fading across, in the shade's place.)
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
	-- Where it is and its levels in the room the count leaves, cut short rather than run under it.
	b.sub:SetWidth(math.max(40, width - BANNER.pad * 2 - b.count:GetStringWidth() - 10))
	local now = guide.now or Phase(guide) or 1
	-- (A dungeon's phases, those this run has, each with its word; a chain's quests, a bar each.)
	local has = not guide.chain and guide.has and guide.has[1] and guide.has or nil
	if has then
		-- (Where the phase you're in stands among them; one the run didn't count on, by the one before it.)
		local at = 1
		for i, phase in ipairs(has) do
			if phase <= now then at = i end
		end
		now = at
	end
	local count = guide.chain and math.max(1, guide.count or 1) or has and #has or #PHASES
	-- (Laid across again only for a new width, painted again only for a new phase: the theme keeps what was worn.)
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
	-- (A narrow card: DUNGEON RUN cut short before the journal's link, and the phases' words only where all fit, else
	-- the one you're in.)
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

-- The card's caption for a step of the run (`index`): its phase and the dungeon ("PICK UP  ·  THE DEADMINES").
function Run.Caption(guide, index)
	if not (guide and guide.run) then return nil end
	if guide.chain then return "QUEST CHAIN  \194\183  " .. (guide.title or guide.name):upper() end
	local phase = PHASES[guide.phases and index and guide.phases[index] or 0]
	return (phase and phase[1] or "DUNGEON RUN") .. "  \194\183  " .. (guide.title or guide.name):upper()
end

-- Asking first. A dungeon is a mode of its own: its steps are no part of your guide until you say so. When the
-- guide comes to a dungeon's quests (one the plan has for you: ticked, or at your level), one window asks about it
-- and every other dungeon whose quests come up soon, a row each:
--   Go     its run starts (Dungeon mode). One at a time
--   Add    its steps stay in the guide and lead only when you're near them (Guide.lua's Away); its quests in the
--          log and on offer nearby join the route too (ns.DungeonWaits)
--   Later  put off for a while or until a level (ns.LaterChoices), then asked again
--   Skip   its quests are dropped for good
-- A row asked about starts on Later, for the while you last picked. A while picked on one row goes to every row you
-- haven't set one on. All, over the rows, gives every row one pick. Done does what each row says; closing puts them
-- all off. The answer is kept per dungeon and character (ns.char.asked: "now", "along" or "skip"). Never asked in
-- combat, on a flight, dead, in an instance or during a run.
-- On request (Run.Dungeons: the card's Dungeon switch, the guide menus) the same window lists the dungeons near your
-- level and every one you picked something for, each lit on what it is now (nothing lit: nothing picked yet). Done
-- changes the rows you changed and those asked about; closing puts off only those asked about. Every dungeon, at its
-- foot, is the whole list to run any of them (Run.Pick).
local ASK = { width = 500, pad = 14, top = 40, later = 2, soon = 30, pic = 64, picH = 32, gap = 10, choice = 46,
	choiceH = 20, sub = 24, row = 40, sign = 12, between = 10, done = 96, every = 120, foot = 34,
	reach = 3 }   -- reach: on request, the dungeons whose lowest level is this far above yours at most
local PICKS = { "now", "along", "later", "skip" }
local ALL = { "along", "later", "skip" }   -- (All has no Go: one run at a time)
local MEANS = { now = "You go now. Your guide waits", along = "Comes up when you're near", skip = "Out of your guide for good",
	running = "You're running it now", ahead = "Asked when your guide gets there", out = "Not in your guide yet" }
local KEPT = "kept"          -- a row's while when it is put off already, and stays so
local ask                    -- the window, made on first use
local rows = {}              -- its rows, made as they are needed
local shown = NONE           -- the dungeons it asks about now
local picks = {}             -- short name -> { how (one of PICKS, or nil), was (what it was), later (a LaterChoices
                             -- key, or KEPT), own (that set by hand), asking (asked about) }
local request = false        -- opened on request (Run.Dungeons)
local pending = false        -- waiting for a quiet moment

local function Asked()
	ns.char.asked = ns.char.asked or {}
	return ns.char.asked
end

-- Whether a dungeon's steps wait until you're near them (Guide.lua asks).
function ns.DungeonAlong(short)
	local asked = ns.char and ns.char.asked
	return asked ~= nil and asked[short] == "along"
end

-- Where a dungeon's own steps begin in a guide, or nil: read once a guide.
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

-- The dungeons to ask about now, lowest first: each the plan has for you (ns.DungeonOn), with quests left and not
-- asked about yet, whose quests your guide has come to (its place at or past the first of them) or comes to within
-- ASK.soon steps. None until it has come to one. Their steps are no part of the guide until you add them, so none
-- of them leads to say so. Never during a run.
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
		-- (One you skipped is asked about again only once you put it back yourself.)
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

-- On request: the dungeons near your level (its lowest at most ASK.reach above yours, its highest not under it) and
-- every one you picked something for (ticked, added, put off a while, run), each with quests left, and those asked
-- about now. Lowest first.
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

-- What a dungeon is set to now: "now" (its run is on), "skip" (put off for good), "later" (put off a while), "along"
-- (in your guide), or nil.
local function Now(dungeon)
	local short = dungeon.short
	if Run.Doing() == short then return "now" end
	local put = ns.Snoozed(short)
	if put == "for good" then return "skip" end
	if put then return "later" end
	if Asked()[short] == "along" then return "along" end
	return nil
end

-- The while a row is put off for until you pick one: the one you last picked, where the dungeon has it.
local function Usual(dungeon)
	local want = ns.char.laterFor
	for _, one in ipairs(want and ns.LaterChoices(dungeon) or NONE) do
		if one.key == want then return want end
	end
	return ns.LATER
end

-- A row's pick, made the first time it is shown: asked about, on Later for the while you last picked; else lit on
-- what it is now (put off a while: kept as it is).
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

-- A dungeon's whiles, as a dropdown lists them.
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

-- The rows let go of their dungeons: a row painted again with the window away makes no pick. (A pick lives only
-- while the window is up. One left from a run that has ended would say Go is lit already, and Go would do nothing.)
local function Unrow()
	for _, row in ipairs(rows) do row.dungeon = nil end
end

-- The window away, nothing done: a run began some other way.
local function Dismiss()
	shown, request = NONE, false
	wipe(picks)
	Unrow()
	if ask then ask:Hide() end
end

-- Does what each row says, with a line in chat for each kind of answer: every row asked about, and each other row
-- whose pick you changed. `closed`: the window was closed, and only those asked about are put off, for the while
-- you last picked.
local function Answer(closed)
	local list = shown
	shown, request = NONE, false
	Unrow()
	if ask then ask:Hide() end
	local asked, db, go = Asked(), T.db.guide, nil
	local added, skipped, off, whiles = {}, {}, {}, {}
	-- (Added or put off from the list you opened, its quests join the guide when it comes back: ticked, unless it's
	-- in for your level already. A plan of none becomes the ones you tick. One asked about was in already.)
	local function Want(dungeon)
		if Pick(dungeon).asking then return end
		if db.dungeonPlan == "never" then db.dungeonPlan = "ticked" end
		if db.dungeons[dungeon.short] ~= true and not (db.dungeonPlan == "ready" and ns.DungeonReady(dungeon)) then
			db.dungeons[dungeon.short] = true
		end
	end
	for _, dungeon in ipairs(list) do
		local short, pick = dungeon.short, Pick(dungeon)
		local how = pick.how
		if closed then how = pick.asking and "later" or nil end
		local same = not pick.asking and how == pick.was and (how ~= "later" or pick.later == KEPT)
		if how == "now" and not same then
			-- (Asked and answered. If the run is stopped early its steps are out of the guide again: the card's
			-- Dungeon switch starts it anew.)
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
			-- (Asked again once the while is over.)
			asked[short] = nil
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
	wipe(picks)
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
	-- (A Go starts its run whatever drawing it all again does.)
	local ok, err = pcall(ns.Apply)
	if not ok then geterrorhandler()(err) end
	if go then Run.Start(go.short) end
end

local Refresh   -- (written below the rows it shows again)

-- A row hovered: the dungeon's quests still to do, and where each stands.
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
	-- A hairline over each row.
	row.rule = row:CreateTexture(nil, "ARTWORK")
	row.rule:SetHeight(1)
	row.rule:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, ASK.between / 2)
	row.rule:SetPoint("BOTTOMRIGHT", row, "TOPRIGHT", 0, ASK.between / 2)
	UI.Paint(row.rule, C.border, UI.RULE.faint)
	-- The dungeon's picture (its loading screen, cut 2:1), its name and levels; under them where it is and its
	-- quests left.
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
	-- A warning when the way in is in the other side's land: red by their capital, gold elsewhere in their land.
	row.warn = UI.Text(row, "", UI.TYPE.note, false, C.alert)
	row.warn:SetPoint("TOPLEFT", left + ASK.sign + 5, -ASK.row)
	row.warn:SetWidth(inner - left - ASK.sign - 5)
	row.warn:SetJustifyH("LEFT")
	row.warn:SetWordWrap(true)
	row.sign = row:CreateTexture(nil, "OVERLAY")
	row.sign:SetSize(ASK.sign, ASK.sign)
	UI.GlyphArt(row.sign, "kill")
	row.sign:SetPoint("TOPRIGHT", row.warn, "TOPLEFT", -5, 0)
	-- What to do with it; under that what the pick means, or for Later how long.
	row.choice = UI.Segmented(row, { "Go", "Add", "Later", "Skip" }, function()
		-- (Read, never made: Fill makes a row's pick.)
		local pick = row.dungeon and picks[row.dungeon.short]
		local how = pick and pick.how
		for n, each in ipairs(PICKS) do
			if each == how then return n end
		end
		return false
	end, function(n)
		local how = PICKS[n]
		Pick(row.dungeon).how = how
		-- (Go is now: the run starts at this click, with what the other rows say. The rest wait for Done. One
		-- running already keeps its row as it was, and the new run takes its place.)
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
		-- (Every row you haven't set a while on takes this one, where it has it. One put off already keeps its own.)
		for _, other in ipairs(shown) do
			local theirs = Pick(other)
			if not theirs.own and theirs.later ~= KEPT and Usual(other) == key then theirs.later = key end
		end
		Refresh()
	end, { small = true, bare = true, say = function(value, item)
		if item then return item.text end
		-- (Put off already: how long it has left, or until when.)
		local put = value == KEPT and row.dungeon and ns.Snoozed(row.dungeon.short)
		if not put then return "" end
		local left = put:match("^for (.+)$")
		return left and (left .. " left") or (put:sub(1, 1):upper() .. put:sub(2))
	end })
	row.later:SetPoint("TOPRIGHT", 0, -(ASK.sub - 3))
	-- Hovered, its quests still to do.
	row.over = CreateFrame("Frame", nil, row)
	row.over:SetPoint("TOPLEFT")
	row.over:SetSize(inner - (ASK.choice * #PICKS + 4) - 8, ASK.row - 4)
	row.over:EnableMouse(true)
	row.over:SetScript("OnEnter", function() RowTip(row) end)
	row.over:SetScript("OnLeave", function() UI.TipHide(row) end)
	rows[i] = row
	return row
end

-- What a row's pick means, said under it. Nothing picked: whether it's asked about when your guide gets there.
local function Means(dungeon, how)
	if how == "now" and Run.Doing() == dungeon.short then return MEANS.running end
	if how then return MEANS[how] or "" end
	return ns.DungeonOn(dungeon.short) and MEANS.ahead or MEANS.out
end

-- The picks shown again: each row's choice and what it means (Later: for how long), and All lit where every row
-- has the same.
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

-- The window laid out for the dungeons it asks about.
local function Fill()
	local body, y = UI.Body(ask), ASK.top
	local inner, left = ASK.width - ASK.pad * 2, ASK.pic + ASK.gap
	local many = #shown > 1
	-- (Asked about: every row on its own. On request: those the guide has come to.)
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
	-- (A name and its levels, and the facts under them, stop short of the choice.)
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
		row.facts:SetText(table.concat(facts, "  \194\183  "))
		row.facts:SetWidth(room)
		local danger, _, whose = Danger(dungeon)
		row.danger = danger
		row.warn:SetShown(danger ~= nil)
		row.sign:SetShown(danger ~= nil)
		local tall = ASK.row
		if danger then
			-- (Its zone is on the line above.)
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
	UI.BodyFit(ask, ASK.width, y + ASK.foot)
	Refresh()
end

local function CreateAsk()
	ask = CreateFrame("Frame", "ShyQuestDungeonAsk", UIParent)
	ask:SetWidth(ASK.width)
	ask:SetPoint("TOP", UIParent, "TOP", 0, -150)
	ask:SetFrameStrata("HIGH")
	ask:SetToplevel(true)
	ask:EnableMouse(true)
	ask:Hide()
	ask.rows = rows
	ask.head = UI.Head(ask, { size = "window", title = "Dungeon quests", close = function() Answer(true) end })
	-- (Its words and rows stand on a frame above the body. The body's sheet would cover them.)
	ask.face = CreateFrame("Frame", nil, ask)
	ask.face:SetAllPoints(ask)
	ask.say = UI.Text(ask.face, "", UI.TYPE.body, false, C.text)
	ask.say:SetJustifyH("LEFT")
	ask.say:SetWordWrap(false)
	-- All: one pick for every row, standing over the rows' Add, Later and Skip, lit while every row has the same.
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
	-- On request: every dungeon your guides have quests for, to run any of them (Run.Pick's list).
	ask.every = UI.Button(ask.face, "Every dungeon", ASK.every, function(self) Run.Pick(self) end)
	-- It comes up on its own: on the gamepad the pad starts on the first dungeon's pick, not on a choice for them all.
	UI.PadFirst(ask, function()
		for _, row in ipairs(rows) do
			if row:IsVisible() and row.later then return row.later end
		end
		return ask.done
	end)
end

-- Asks about the dungeons coming up, if the guide has come to one. Waits for a quiet moment.
local function Ask()
	pending = false
	if #shown > 0 or request or IsInInstance() then return end
	local due = Due()
	if #due == 0 then return end
	local other = _G.ShyQuestOffGuide   -- (the other guide question opens in the same spot)
	if InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player") or (other and other:IsShown()) then
		pending = true
		return C_Timer.After(ASK.later, Ask)
	end
	-- (One you skipped is asked about again only once you put it back yourself. Then it's a new question.)
	local asked = Asked()
	for _, dungeon in ipairs(due) do
		if asked[dungeon.short] == "skip" then asked[dungeon.short] = nil end
	end
	if not ask then CreateAsk() end
	wipe(picks)   -- (opened anew: every row as it is now)
	shown = due
	Fill()
	ask:Show()
end

-- The same dungeons, in the same order.
local function Same(a, b)
	if #a ~= #b then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return true
end

-- The window on request: the dungeons near your level and the ones you picked, each lit on what it is now (the
-- card's Dungeon switch, the guide menus). Asking already, it lists them too, keeping what you picked.
function Run.Dungeons()
	if not ns.char then return end
	if not ask then CreateAsk() end
	if not ask:IsShown() then wipe(picks) end   -- (opened anew: every row as it is now)
	request = true
	shown = Mine()
	Fill()
	ask:Show()
	ask:Raise()
end

-- A run begun some other way (Every dungeon's list, a command): the window goes, nothing done.
Shy:On("SHY_DUNGEON_RUN", function(map)
	if map then
		if ask and ask:IsShown() then Dismiss() end
		return
	end
	-- A run over with the window up: no row is running any more.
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
		-- (One put off from the menu, done, or the guide changed: it goes. One come up since comes in. On request
		-- the window stays, even with nothing left in it.)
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

-- /shy quest dungeon [name]: starts the run of a dungeon named in part ("dead", "dm"); "stop" ends one; no
-- name lists them.
function Run.Command(words)
	words = strtrim(words or ""):lower()
	if words == "stop" then
		if Run.Doing() then Run.Stop() else T:Print("no dungeon run to stop.") end
		return
	end
	local dungeons = ns.Detours()
	if words ~= "" then
		for _, dungeon in ipairs(dungeons) do
			if dungeon.short:lower() == words or dungeon.name:lower():find(words, 1, true) then
				Run.Start(dungeon.short)
				return
			end
		end
	end
	local names = {}
	for _, dungeon in ipairs(dungeons) do names[#names + 1] = dungeon.name end
	T:Print(#names > 0 and ("dungeons with quests in your guides: %s. Type |cff888888/shy quest dungeon <name>|r."):format(table.concat(names, ", "))
		or "your guides have no dungeon quests.")
end
