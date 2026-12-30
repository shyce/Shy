-- Class quests as a row on the card. Many teach a spell, so they are offered even when they give little XP.
--   Included: quests for your class that you can take now (L.Missing). Not pet quests (Pets.lua), dungeon or raid
--     quests, or ones already in the log.
--   The road: where the player stands, then the guide's next places. Each pickup and turn-in is placed on it where
--     it adds the least walking (Fit). A quest can have a version per town; the one that adds least is used.
--   The row leads when the best place for the pickup is now and it adds at most WORTH yards. It is listed up to
--     LISTED yards, or when the best place is one of the next SOON.
--   Distances are straight lines. Every giver of every quest is compared, which is too much for real paths.
--   While this is on, Guide.lua counts guide steps that pick up these quests as done.

local ADDON, ns = ...
local T = ns.T
local D, L, W, R = ns.Data, ns.Log, ns.World, ns.Route
local UI = Shy.UI
local C = UI.colors

local Class = {}
ns.ClassQuests = Class

T.defaults.classQuests = { on = true }

-- Yards the pickup may add to the road. Up to WORTH it leads, up to LISTED it has a row. spell: it teaches one.
local WORTH = { spell = 1500, plain = 900 }
local LISTED = { spell = 2500, plain = 1500 }
local LATER = 40             -- yards added for each place on the road before the pickup, so sooner is better
local ROAD = 12              -- how many of the guide's next places the road has
local SOON = 6               -- a pickup within this many places gets a row saying "later"
local MOST_SHOWN = 5         -- quests listed in the hover

local stale, open = true, nil

-- The player's bit in a quest's `classes` mask.
local function Bit()
	local id = select(3, UnitClass("player"))
	return id and 2 ^ (id - 1) or nil
end

local function ForMe(quest, bit)
	return quest.classes ~= nil and bit ~= nil and math.floor(quest.classes / bit) % 2 == 1
end

-- The classes mask from a quest's packed record, without unpacking the rest.
local function ClassField(text)
	return tonumber(text:match("^[^%^]*%^[^%^]*%^[^%^]*%^[^%^]*%^[^%^]*%^(%d*)")) or 0
end

-- The IDs of every quest for the player's class. Reads all quests, so it runs once.
local mine, mineFor = nil, nil
local function Mine()
	local bit = Bit()
	if mineFor == bit then return mine end
	mine, mineFor = {}, bit
	if not bit then return mine end
	for id, text in D.Each("quests") do
		local field = ClassField(text)
		if field > 0 and math.floor(field / bit) % 2 == 1 then mine[#mine + 1] = id end
	end
	table.sort(mine)
	return mine
end

-- Whether a quest can be taken now. "outgrown" (too little XP) doesn't count against it.
local function Takeable(quest)
	if L.CanStart(quest) then return true end
	local missing = L.Missing(quest)
	if #missing == 0 then return false end
	for _, why in ipairs(missing) do
		if why.what ~= "outgrown" then return false end
	end
	return true
end

-- Whether this file handles the quest.
function Class.Ours(id)
	local quest = D.Quest(id)
	if not quest or not ForMe(quest, Bit()) then return false end
	if quest.flags:find("[dg]") then return false end     -- dungeon or raid
	if ns.Pets and ns.Pets.Quest and ns.Pets.Quest(id) then return false end
	return true
end

-- Whether Guide.lua should leave picking this quest up to the row. Not while the player has turned the row off.
function Class.Takes(id)
	return T.db.classQuests.on == true and ns.char ~= nil and not R.Hushed("classquest") and ns.Levelling() and Class.Ours(id)
end

-- IDs of class quests that aren't done and whose level is reached. Often empty, which skips all the work below.
-- Cached by level. The events at the end of the file clear it.
local candidates, candidatesFor
local function Candidates()
	local level = L.Level()
	local key = tostring(Bit()) .. ":" .. level
	if candidatesFor == key then return candidates end
	candidates, candidatesFor = {}, key
	stale = true
	for _, id in ipairs(Mine()) do
		local quest = Class.Ours(id) and D.Quest(id)
		if quest and quest.minLevel <= level and not L.Done(id) then candidates[#candidates + 1] = id end
	end
	return candidates
end

-- The spell a quest teaches: { id, name, icon }, or nil.
local function Teaches(id)
	local offer = D.Offer(id)
	local spell = offer and offer.spell
	local name = spell and C_Spell.GetSpellName(spell)
	if not name then return nil end
	return { id = spell, name = name, icon = C_Spell.GetSpellTexture(spell) }
end

-- An NPC's places on the player's continent: { map, x, y, north, west } each.
local function Spots(npc)
	local out = {}
	for _, place in ipairs(npc and npc.places or {}) do
		if not place.dungeon then
			for i = 1, #place.points - 1, 2 do
				local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
				if continent == W.continent and north then
					out[#out + 1] = { map = place.map, x = place.points[i], y = place.points[i + 1], north = north, west = west }
				end
			end
		end
	end
	return out
end

-- The player's position, then the guide's next places on this continent, in order. carried: the player flies or
-- hearths on from there, so anything after it is a walk there and back.
-- over() says whether this frame's time is spent. With it, returns nil until G.Places has finished.
local function Road(over)
	local road = { { north = W.north, west = W.west } }
	local G = ns.Guide
	local places = {}
	if G and G.Places then
		places = G.Places(ROAD, over)
		if not places then return nil end
	end
	for _, place in ipairs(places) do
		if place.continent ~= W.continent then break end
		road[#road + 1] = place
	end
	return road
end

-- Identifies a road by the guide steps on it. The player's position is checked separately (MOVED).
local function RoadKey(road)
	local parts = { tostring(W.continent) }
	for i = 2, #road do
		parts[i] = road[i].index .. (road[i].carried and "c" or "")
	end
	return table.concat(parts, ",")
end

local function Apart(a, b)
	return W.Between(a.north, a.west, b.north, b.west)
end

-- Yards added by visiting `spot` between road places i and i + 1.
local function After(road, i, spot)
	local here, nextOne = road[i], road[i + 1]
	if not nextOne then return Apart(here, spot) end
	if here.carried then return 2 * Apart(here, spot) end
	return Apart(here, spot) + Apart(spot, nextOne) - Apart(here, nextOne)
end

-- The same for two spots, one after the other.
local function Both(road, i, first, second)
	local here, nextOne = road[i], road[i + 1]
	local between = Apart(first, second)
	if not nextOne then return Apart(here, first) + between end
	if here.carried then return Apart(here, first) + between + Apart(second, here) end
	return Apart(here, first) + between + Apart(second, nextOne) - Apart(here, nextOne)
end

-- The cheapest way to add a pickup and its turn-in to the road. take nil: turned in to the giver, or taker unknown.
-- Returns the yards added (LATER included) and the road place the pickup comes after (1 = now).
local function Fit(road, give, take)
	local best, at
	for i = 1, #road do
		local wait = LATER * (i - 1)
		if not take then
			local cost = After(road, i, give) + wait
			if not best or cost < best then best, at = cost, i end
		else
			local cost = Both(road, i, give, take) + wait
			if not best or cost < best then best, at = cost, i end
			local first = After(road, i, give)
			for j = i + 1, #road do
				cost = first + After(road, j, take) + wait
				if cost < best then best, at = cost, i end
			end
		end
	end
	return best, at
end

-- Where a quest can be turned in, as Spots gives them plus `npc`. Empty when the data has no NPC for it.
local function Takers(quest)
	local out = {}
	for _, token in ipairs(quest.ends) do
		local npc = token.kind == "n" and D.Npc(token.id)
		for _, spot in ipairs(Spots(npc)) do
			spot.npc = token.id
			out[#out + 1] = spot
		end
	end
	return out
end

-- The class quests that can be taken now, best first, each at its best giver:
--   { quest, npc, map, x, y, cost, at (both from Fit), pick (yards the pickup alone adds), teaches }
-- With over(), returns nil when the frame's time is spent. The next call with the same key goes on from there.
local working                -- { key, at, open }: progress so far
local function Work(road, key, over)
	if not ns.char or not W.Known() or not W.north then
		stale, open, working = false, {}, nil
		return open
	end
	if not (working and working.key == key) then working = { key = key, at = 0, open = {} } end
	local list = Candidates()
	while working.at < #list do
		working.at = working.at + 1
		local id = list[working.at]
		local quest = D.Quest(id)
		if quest and not L.Has(id) and Takeable(quest) then
			local takers, best = Takers(quest), nil
			for _, token in ipairs(quest.starts) do
				local npc = token.kind == "n" and D.Npc(token.id)
				if npc and L.Friendly(npc) then
					for _, spot in ipairs(Spots(npc)) do
						-- The turn-in nearest this giver, or none if the giver takes it back.
						local take
						for _, taker in ipairs(takers) do
							if taker.npc ~= token.id and (not take or Apart(spot, taker) < Apart(spot, take)) then take = taker end
						end
						local same = false
						for _, taker in ipairs(takers) do
							if taker.npc == token.id then same = true end
						end
						local cost, at = Fit(road, spot, not same and take or nil)
						if cost and (not best or cost < best.cost) then
							best = { quest = quest, npc = npc, map = spot.map, x = spot.x, y = spot.y, cost = cost, at = at,
								pick = After(road, at, spot) }
						end
					end
				end
			end
			if best then working.open[#working.open + 1] = best end
		end
		-- Most quests are quick, so check the time only every 6.
		if over and working.at < #list and working.at % 6 == 0 and over() then return nil end
	end
	stale, open, working = false, working.open, nil
	-- Keep only the cheapest version of each quest.
	local kept, shut = {}, {}
	table.sort(open, function(a, b)
		if a.cost ~= b.cost then return a.cost < b.cost end
		return a.quest.id < b.quest.id
	end)
	for _, entry in ipairs(open) do
		if not shut[entry.quest.id] then
			kept[#kept + 1] = entry
			entry.teaches = Teaches(entry.quest.id)
			for _, other in ipairs(entry.quest.exclusive or {}) do shut[other] = true end
		end
	end
	-- Best done now first, then those that teach a spell, then the cheapest.
	table.sort(kept, function(a, b)
		if (a.at == 1) ~= (b.at == 1) then return a.at == 1 end
		if (a.teaches ~= nil) ~= (b.teaches ~= nil) then return a.teaches ~= nil end
		if a.cost ~= b.cost then return a.cost < b.cost end
		return a.quest.id < b.quest.id
	end)
	open = kept
	return open
end

-- Work's result is kept until the road, the quests on offer (L.version) or the level change, or the player moves
-- MOVED yards. Every kill rebuilds the route, so it can't be redone each time.
-- L.Level() and not the level-up event: UnitLevel is still the old level when that fires.
local MOVED = 200
local workedAt, workedRoad, workedOffers, workedLevel
local function Due(key)
	if not stale and workedAt and W.north and W.Between(workedAt[1], workedAt[2], W.north, W.west) > MOVED then stale = true end
	if key ~= workedRoad then stale = true end
	if L.version ~= workedOffers or L.Level() ~= workedLevel then stale = true end
	return stale
end
-- Runs Work and remembers what it was for. False if over() stopped it before the end.
local function Opened(road, key, over)
	if not Work(road, ("%s:%s:%d"):format(key, tostring(L.version), L.Level()), over) then return false end
	workedAt, workedRoad = W.north and { W.north, W.west } or nil, key
	workedOffers, workedLevel = L.version, L.Level()
	return true
end
function Class.Open()
	if #Candidates() == 0 then
		open = nil
		return {}
	end
	local road = Road()
	local key = RoadKey(road)
	if Due(key) then Opened(road, key) end
	return open or {}
end

-- Whether the row has this quest or another town's version of it. The route then adds no pickup for it.
function Class.Covers(id)
	if not Class.Takes(id) then return false end
	for _, entry in ipairs(Class.Open()) do
		if entry.quest.id == id then return true end
		for _, other in ipairs(entry.quest.exclusive or {}) do
			if other == id then return true end
		end
	end
	return false
end

local function Busy()
	return InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
end

-- Whether the route already has a stop to pick the quest up. Pass the stops of the route being built: R.stops is
-- the last one, which may have a pickup the new one left out.
local function Taken(id, route)
	for _, stop in ipairs(route or R.stops or {}) do
		for _, action in ipairs(stop.actions or {}) do
			if action.kind == "pickup" and action.id == id then return true end
		end
	end
	return false
end

-- Many of these quests are named after the spell, so don't say the name twice.
local function Line(entry)
	local teaches = entry.teaches
	if teaches and teaches.name ~= entry.quest.name then return ("%s: learn %s"):format(entry.quest.name, teaches.name) end
	if teaches then return ("%s: learn it"):format(entry.quest.name) end
	return entry.quest.name
end

-- The errand (R.AddErrand), or nil.
local function Find(lead, route)
	if not T.db.classQuests.on or Busy() then return nil end
	local list = Class.Open()
	local entry = list[1]
	-- If this giver also has a quest that teaches a spell, name that one.
	for i = 2, #list do
		if entry and not entry.teaches and list[i].npc == entry.npc and list[i].teaches then entry = list[i] end
	end
	if not entry or Taken(entry.quest.id, route) then return nil end
	local quest, npc = entry.quest, entry.npc
	-- Only the pickup's yards count here. Once the quest is in the log, the route places the turn-in.
	local now, kind = entry.at == 1, entry.teaches and "spell" or "plain"
	if now and entry.pick > LISTED[kind] then return nil end
	if not now and (entry.at > SOON + 1 or entry.pick > WORTH[kind]) then return nil end
	local leads = now and entry.pick <= WORTH[kind]
	local teaches = entry.teaches
	local also = 0
	for _, each in ipairs(list) do
		if each ~= entry and each.npc == npc then also = also + 1 end
	end
	local more = also > 0 and ("And %d more here"):format(also) or nil
	local later = not now and ("Later, on your way through %s"):format(W.MapName(entry.map) or "town") or nil
	local rows = function()
		local out = { { text = npc.title and ("%s, %s"):format(npc.name, npc.title) or npc.name, color = C.dim } }
		if teaches then out[#out + 1] = { icon = teaches.icon, text = "Learn " .. teaches.name } end
		if more then out[#out + 1] = { text = more, color = C.dim } end
		if later then out[#out + 1] = { text = later, color = C.dim } end
		return out
	end
	local lines = { npc.name }
	if teaches then lines[#lines + 1] = "Learn " .. teaches.name end
	if more then lines[#lines + 1] = more end
	if later then lines[#lines + 1] = later end
	return {
		title = "Class quest: " .. quest.name,
		lines = lines,
		rows = rows,
		caption = ("LEVEL %d  \194\183  YOUR CLASS"):format(UnitLevel("player")),
		map = entry.map, x = entry.x, y = entry.y, thing = npc, who = npc.name,
		quest = quest.id,
		mark = "pickup",
		first = leads or nil,
		route = leads or nil,
		hover = function()
			local out = {}
			for i = 1, math.min(MOST_SHOWN, #list) do
				local each = list[i]
				out[i] = { icon = each.teaches and each.teaches.icon or nil, glyph = "book", text = Line(each),
					right = W.MapName(each.map), rightColor = C.dim }
			end
			if #list > MOST_SHOWN then out[#out + 1] = { glyph = "note", quiet = true, text = ("and %d more"):format(#list - MOST_SHOWN) } end
			return { { title = #list == 1 and "Your class quest" or "Your class quests", rows = out } }
		end,
		tip = function(tip)
			tip:AddLine("Class quests teach what your class can't learn at a trainer.", 0.6, 0.6, 0.6, true)
		end,
	}
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED",
	"ZONE_CHANGED_NEW_AREA" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
events:SetScript("OnEvent", function()
	stale, candidatesFor = true, nil
	if ns.char then ns.RefreshErrands() end
end)
-- A quest isn't offered once its spell is known.
Shy:On("SHY_SPELLS", function()
	stale = true
	if ns.char then ns.RefreshErrands() end
end)
ns.OnApply(function() stale = true end)

ns.CardSwitch("quests", function(root)
	root:CreateCheckbox("Class quests", function() return T.db.classQuests.on end, function()
		Shy.Settings.Change("Quest", "classQuests.on", not T.db.classQuests.on)
	end)
end)

R.AddErrand("classquest", Find, "Class quests", { bags = false })
-- Runs before the errands when a route build is spread over frames. True when there is nothing left to work out.
R.AddWarm(function(over)
	if not T.db.classQuests.on or Busy() or R.Hushed("classquest") or not ns.Levelling() or #Candidates() == 0 then return true end
	local road = Road(over)
	if not road then return false end
	local key = RoadKey(road)
	return not Due(key) or Opened(road, key, over)
end)
