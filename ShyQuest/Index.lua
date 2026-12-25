-- Reverse index: which quests a creature, object or item matters to. Each match is a "tie":
--
--   { id, title, level, kind, goal, index, item, chance, done }
--
--   kind   kill      the objective counts this creature
--          drop      the creature drops the objective's item
--          sells     the creature sells it
--          use       the objective counts this object
--          holds     the object contains the item
--          collect   the objective counts this item
--          needs     the quest needs the item without counting it
--          turnin    the quest is finished and is turned in here
--          pickup    an available quest that starts here (or, for an item, with it)
--   goal   the objective (L.Goals: text, have, need, finished); index is its position
--   item   the item's record, for drop, sells, holds, collect and needs
--   chance drop chance in percent, when known
--   done   the objective is finished
--
-- An object under the mouse gives only its name, so objects are keyed by lower-case name.
-- Rebuilt after a log scan (L.stamp). Pickups are found on request and cached until L.version changes.
-- Ties are pooled and reused by the next build: don't hold on to a returned list.

local ADDON, ns = ...
local D, L = ns.Data, ns.Log

local I = {}
ns.Index = I

local npcs, objects, items = {}, {}, {}
local stamp           -- L.stamp at the last build
local learned         -- D.dropsVersion at the last build
local offers = { n = {}, i = {}, d = {}, o = {} }   -- pickups from an NPC, an item, a creature's drop, an object
local offered         -- L.version the pickups are for
local told = { n = {}, i = {} }   -- cached answers of I.Npc and I.Item, by ID (false: no ties)
local NONE = {}
-- Pools of ties and lists, reused so a rebuild makes no garbage. `used` and `listed` count the ones in use.
local pool, lists = {}, {}
local used, listed = 0, 0

local function Add(list, key, tie)
	local ties = list[key]
	if not ties then
		listed = listed + 1
		ties = lists[listed]
		if ties then
			wipe(ties)
		else
			ties = {}
			lists[listed] = ties
		end
		list[key] = ties
	end
	ties[#ties + 1] = tie
end

local function Tie(entry, kind, goal, index, item, chance)
	used = used + 1
	local tie = pool[used]
	if not tie then
		tie = {}
		pool[used] = tie
	end
	tie.id, tie.title, tie.level, tie.kind, tie.goal, tie.index = entry.id, entry.title, entry.level or 0, kind, goal, index
	tie.item, tie.chance, tie.done = item, chance, goal ~= nil and goal.finished or false
	return tie
end

-- Drops the cached pickups and answers once L.version has changed.
local function Fresh()
	if offered ~= L.version then
		offered = L.version
		for _, kind in pairs(offers) do wipe(kind) end
		wipe(told.n)
		wipe(told.i)
	end
end

if Shy.Memory then
	Shy.Memory.Cache("Quest index: told", function()
		for _, kind in pairs(offers) do wipe(kind) end
		wipe(told.n)
		wipe(told.i)
	end, function()
		local n = 0
		for _, kind in pairs(offers) do for _ in pairs(kind) do n = n + 1 end end
		for _ in pairs(told.n) do n = n + 1 end
		for _ in pairs(told.i) do n = n + 1 end
		return n
	end)
end

local function ObjectKey(id)
	local name = D.Name("objects", id)
	return name and name ~= "" and name:lower() or nil
end

-- Adds a tie for everything that drops, sells or contains the item.
local function Sources(entry, goal, index, item)
	for _, source in ipairs(item.sources) do
		if source.kind == "n" then
			if not D.Dropless(source.id, item.id) then Add(npcs, source.id, Tie(entry, "drop", goal, index, item, source.chance)) end
		elseif source.kind == "v" then
			Add(npcs, source.id, Tie(entry, "sells", goal, index, item))
		elseif source.kind == "o" then
			local key = ObjectKey(source.id)
			if key then Add(objects, key, Tie(entry, "holds", goal, index, item)) end
		end
	end
	for _, id in ipairs(item.more or NONE) do
		if not D.Dropless(id, item.id) then Add(npcs, id, Tie(entry, "drop", goal, index, item)) end
	end
end

local function Build()
	if stamp == L.stamp and learned == D.dropsVersion then return end
	stamp, learned = L.stamp, D.dropsVersion
	wipe(npcs)
	wipe(objects)
	wipe(items)
	wipe(told.n)
	wipe(told.i)
	used, listed = 0, 0
	for _, entry in ipairs(L.order) do
		local quest = D.Quest(entry.id)
		if quest and entry.complete then
			for _, token in ipairs(quest.ends) do
				if token.kind == "n" then
					Add(npcs, token.id, Tie(entry, "turnin"))
				elseif token.kind == "o" then
					local key = ObjectKey(token.id)
					if key then Add(objects, key, Tie(entry, "turnin")) end
				end
			end
		elseif quest and not entry.failed then
			for index, goal in ipairs(L.Goals(entry.id)) do
				for _, token in ipairs(goal.tokens) do
					if token.kind == "c" then
						Add(npcs, token.id, Tie(entry, "kill", goal, index))
					elseif token.kind == "k" then
						for _, id in ipairs(token.ids) do Add(npcs, id, Tie(entry, "kill", goal, index)) end
					elseif token.kind == "o" then
						local key = ObjectKey(token.id)
						if key then Add(objects, key, Tie(entry, "use", goal, index)) end
					else
						local item = D.Item(token.id)
						if item then
							Add(items, token.id, Tie(entry, token.kind == "s" and "needs" or "collect", goal, index, item))
							Sources(entry, goal, index, item)
						end
					end
				end
			end
		end
	end
end

-- The available quests among `ids`, as ties, cached in `kept[key]`. inHand: see L.CanStart.
local function Pickups(kept, key, ids, inHand)
	Fresh()
	local list = kept[key]
	if not list then
		list = {}
		for _, id in ipairs(ids or NONE) do
			local quest = D.Quest(id)
			if quest and L.CanStart(quest, inHand) then
				list[#list + 1] = { id = id, title = quest.name, level = quest.level, kind = "pickup", quest = quest, done = false }
			end
		end
		kept[key] = list
	end
	return list
end

local ORDER = { turnin = 1, kill = 2, use = 2, drop = 3, holds = 3, collect = 3, needs = 4, sells = 5, pickup = 6 }
-- Inserts `list` into the sorted `out`. A stable sort by hand, because table.sort isn't stable.
local function AddJoined(out, at, list)
	if not list then return at end
	for i = 1, #list do
		local tie = list[i]
		local rank, j = ORDER[tie.kind], at
		while j >= 1 and ORDER[out[j].kind] > rank do
			out[j + 1] = out[j]
			j = j - 1
		end
		out[j + 1] = tie
		at = at + 1
	end
	return at
end

local function Joined(ties, pickups, more)
	local n = (ties and #ties or 0) + #pickups + (more and #more or 0)
	if n == 0 then return nil end
	local out, at = {}, 0
	at = AddJoined(out, at, ties)
	at = AddJoined(out, at, pickups)
	AddJoined(out, at, more)
	return out
end

-- Quests that start from an item this creature drops or sells: pickups with item, chance and from ("n" drops it,
-- "v" sells it) set. nil when it has none.
local function Carried(id)
	local carrying = D.Carrying(id)
	if not carrying then return nil end
	local kept = offers.d[id]
	if not kept then
		kept = {}
		offers.d[id] = kept
	end
	local all, several = {}, type(carrying) == "table"
	for i = 1, several and #carrying or 1 do
		local item = several and carrying[i] or carrying
		local start = D.StartItem(item)
		for _, source in ipairs(start.sources) do
			if source.id == id and source.kind ~= "o" then
				for _, tie in ipairs(Pickups(kept, item, start.quests)) do
					tie.item, tie.from, tie.chance = D.Item(item), source.kind, source.chance
					all[#all + 1] = tie
				end
			end
		end
	end
	return all
end

function I.Npc(id)
	Build()
	Fresh()
	local said = told.n[id]
	if said ~= nil then return said or nil end
	local npc = D.Npc(id)
	local pickups = (npc and npc.gives and L.Friendly(npc)) and Pickups(offers.n, id, npc.gives) or NONE
	said = Joined(npcs[id], pickups, Carried(id))
	told.n[id] = said or false
	return said
end

function I.Object(name)
	Build()
	Fresh()
	local key = name:lower()
	local map = ns.World.map
	local here = (map or 0) .. ":" .. key
	if not offers.o[here] then
		-- Several objects can share the name: count every one that starts a quest on this map.
		local ids = {}
		for _, quest in ipairs(map and L.StartsOn(map) or NONE) do
			for _, token in ipairs(quest.starts) do
				if token.kind == "o" and ObjectKey(token.id) == key then ids[#ids + 1] = quest.id end
			end
		end
		Pickups(offers.o, here, ids)
	end
	return Joined(objects[key], offers.o[here])
end

function I.Item(id)
	Build()
	Fresh()
	local said = told.i[id]
	if said ~= nil then return said or nil end
	local item = D.Item(id)
	local pickups = (item and item.begins) and Pickups(offers.i, id, item.begins, true) or NONE
	said = Joined(items[id], pickups)
	told.i[id] = said or false
	return said
end

-- I.Quests(id, known): every quest that counts, needs, hands you or starts from a quest item:
--
--   { id, title, level, state, starts = true for a quest the item starts, behind = true when it's over for you
--     (done, dropped or outgrown) }
--
--   state  held      in the log               ready    in the log and finished
--          failed    in the log and failed
--          done      turned in (never for a repeatable quest)
--          dropped   abandoned
--          open      not accepted yet, and worth doing
--          outgrown  not accepted, and its XP is too low now (L.Outgrown). Not used while the player tracks
--                    low-level quests
--          far       not accepted, and more than REACH levels above you
--
-- Second result: true when every quest is behind, so the item is a leftover. Returns nil for an item that is
-- neither of class Questitem nor starts a quest, unless `known` says it's a quest item. Quests this character
-- can never do are left out.
local BEHIND = { done = true, dropped = true, outgrown = true }
local REACH = 10   -- levels

local function Standing(id)
	local entry, quest = L.entries[id], D.Quest(id)
	if entry then return (entry.complete and "ready") or (entry.failed and "failed") or "held", entry.title, entry.level end
	if not quest then return nil end
	local state
	if L.Done(id) and not quest.flags:find("r", 1, true) then
		state = "done"
	elseif L.Dropped(id) then
		state = "dropped"
	else
		if quest.flags:find("h", 1, true) or not L.ForMe(quest) then return nil end
		for _, other in ipairs(quest.exclusive or {}) do
			if L.Done(other) then return nil end
		end
		state = "open"
		if not ns.T.db.lowLevel and L.Outgrown(quest) then
			state = "outgrown"
		elseif math.max(quest.minLevel, quest.level) > L.Level() + REACH then
			state = "far"
		end
	end
	return state, quest.name, quest.level
end

function I.Quests(id, known)
	local item = D.Item(id)
	if not item or not (item.asks or item.begins) then return nil end
	if not known and not item.begins and select(6, C_Item.GetItemInfoInstant(id)) ~= Enum.ItemClass.Questitem then return nil end
	local out, seen, behind = {}, {}, true
	-- Pass 1: the quests it starts. They're usually in `asks` too, so `seen` keeps them from being added twice.
	for pass = 1, 2 do
		local list = item.asks
		if pass == 1 then list = item.begins end
		for _, quest in ipairs(list or {}) do
			if not seen[quest] then
				seen[quest] = true
				local state, title, level = Standing(quest)
				if state then
					out[#out + 1] = { id = quest, title = title, level = level or 0, state = state, starts = pass == 1 or nil,
						behind = BEHIND[state] == true }
					behind = behind and BEHIND[state] == true
				end
			end
		end
	end
	if #out == 0 then return nil end
	return out, behind
end

-- The mark for a creature: "turnin", "goal" (an unfinished objective) or "pickup". false when nothing is left to do
-- with it, nil when no quest involves it.
function I.Mark(id)
	local ties = I.Npc(id)
	if not ties then return nil end
	local mark = false
	for _, tie in ipairs(ties) do
		if tie.kind == "turnin" then return "turnin" end
		if tie.kind == "pickup" then
			-- Not for a creature that only drops or sells a quest-starting item.
			if not tie.from then mark = mark or "pickup" end
		elseif not tie.done and tie.kind ~= "sells" then
			mark = "goal"
		end
	end
	return mark
end

-- Shared spawns (D.Npc's shares): spots where the server spawns one of several creatures. Killing one that no quest
-- wants can make the one you need appear.

-- The tie of an unfinished objective that needs this creature killed or looted, or nil.
local function Open(id)
	for _, tie in ipairs(I.Npc(id) or NONE) do
		if not tie.done and (tie.kind == "kill" or tie.kind == "drop") then return tie end
	end
end

-- For a creature no open objective needs: one that shares its spots and is needed, and that objective's tie.
-- nil otherwise.
function I.Blocks(id)
	local npc = D.Npc(id)
	if not (npc and npc.shares) or Open(id) then return nil end
	for _, other in ipairs(npc.shares) do
		local tie = Open(other)
		local wanted = tie and D.Npc(other)
		if wanted then return wanted, tie end
	end
end

-- The creatures that share its spots and that no open objective needs, or nil.
function I.Rivals(id)
	local npc = D.Npc(id)
	if not (npc and npc.shares) then return nil end
	local out
	for _, other in ipairs(npc.shares) do
		local rival = not Open(other) and D.Npc(other)
		if rival then
			out = out or {}
			out[#out + 1] = rival
		end
	end
	return out
end

-- Joins plural names, dropping the leading words shared with the first: "Skullsplitter Axe Throwers and Mystics",
-- "Blackrock Scouts, Sentries and others".
local KINDS = 2              -- names listed before "and others"
function I.Kinds(npcs)
	local first = npcs[1] and npcs[1].name or ""
	local words = {}
	for word in first:gmatch("%S+") do words[#words + 1] = word end
	local out = {}
	for i = 1, math.min(#npcs, KINDS) do
		local name = npcs[i].name
		if i > 1 then
			local n = 1
			for word in name:gmatch("%S+") do
				if word ~= words[n] then break end
				n = n + 1
			end
			local rest = {}
			for word in name:gmatch("%S+") do rest[#rest + 1] = word end
			name = table.concat(rest, " ", math.min(n, #rest))
		end
		out[#out + 1] = Shy.Plural(name)
	end
	if #npcs > KINDS then return table.concat(out, ", ") .. " and others" end
	return table.concat(out, " and ")
end

-- The name of an item this vendor sells that a quest in the log still needs, or nil.
function I.Sells(id)
	Build()
	for _, tie in ipairs(npcs[id] or NONE) do
		if tie.kind == "sells" and not tie.done then return tie.item and tie.item.name or true end
	end
	return nil
end

-- Public, via Shy.addons.Quest. Returns missing, quest title, have, need for the first unfinished objective that
-- needs the item, or nil. An item the quest needs but doesn't count reports 1 missing.
function ns.T:Wanted(itemID)
	if type(itemID) ~= "number" then return nil end
	Build()
	for _, tie in ipairs(items[itemID] or NONE) do
		if not tie.done then
			if tie.kind == "needs" then
				return 1, tie.title, 0, 1
			elseif tie.kind == "collect" then
				local goal = tie.goal
				local have, need = goal and goal.have or 0, goal and goal.need or 1
				if need > have then return need - have, tie.title, have, need end
			end
		end
	end
	return nil
end
