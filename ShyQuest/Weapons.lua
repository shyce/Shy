-- Weapon masters as a stop, when one nearby or on the way teaches a weapon skill this character lacks.
-- The player does the buying.
--   ns.data.weapons: the skills each class and race can learn.
--   ns.data.masters: who teaches what, without prices. A list read from a master's window (T.db.masters) has
--     prices and is used instead. A master with neither might teach anything, so they are still worth a visit.
--   A trainer entry can be named differently from its skill: "One-Handed Swords" teaches "Swords" (see Line).
--   Masters standing together are one stop, with a line for each one you need to talk to.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R = ns.Data, ns.World, ns.Log, ns.Route
local UI = Shy.UI

local Weapons = {}
ns.Weapons = Weapons

T.defaults.weapons = { on = true }
T.defaults.masters = {}               -- [class][npc] = { [entry name] = { level, copper } }
T.keep.masters = true                 -- per account, not per profile

local TITLE = "Weapon Master"         -- their title in Data/Town.lua
local LISTED = 800                    -- yards: within this, one gets a row even off the route
local WORTH = 600                     -- yards of detour a new weapon is worth (R.Passing)
local UNSEEN = 1000                   -- copper: assumed price of a skill whose price was never read
local MOST_NAMED = 3                  -- weapons named in a line
local TOGETHER = 20                   -- yards: masters this close are one stop

-- { known = { [entry name] = true }, skip = level at which the player chose "not now" }
local function Mine()
	local mine = ns.char.weapons
	if not mine then
		mine = { known = {} }
		ns.char.weapons = mine
	end
	return mine
end

-- lacks: names of the skills it can learn at this level, as a list and as keys. has: names it knows, as keys.
-- all: every name its class can learn, as a list and by skill line ID.
local function Skills()
	local class = UnitClassBase("player")
	local _, _, race = UnitRace("player")
	local level, lacks, has, all = UnitLevel("player"), {}, {}, {}
	for digits, from in ((ns.data.weapons or {})[tostring(class) .. ":" .. tostring(race)] or ""):gmatch("(%d+):?(%d*)") do
		local skill = tonumber(digits)
		local info = C_SkillInfo.GetSkillLineInfoByID(skill)
		local name = info and info.name or C_TradeSkillUI.GetTradeSkillDisplayName(skill)
		if name and name ~= "" then
			all[#all + 1], all[skill] = name, name
			if info and ((info.rank or 0) > 0 or (info.maxRank or 0) > 0) then
				has[name] = true
			elseif (tonumber(from) or 0) <= level then
				lacks[#lacks + 1] = name
			end
		end
	end
	table.sort(lacks)
	for _, name in ipairs(lacks) do lacks[name] = true end
	return lacks, has, all, class
end

-- The skill a trainer entry teaches: the same name, or else the longest name the entry ends in.
local function Line(entry, all)
	local best
	for _, name in ipairs(all) do
		if entry == name then return name end
		if #entry > #name and entry:sub(-#name - 1) == " " .. name and (not best or #name > #best) then best = name end
	end
	return best
end

-- What a master's saved list teaches this character now: { { name, cost }, ... }, and the total in copper.
local function Teaches(list, has, all)
	local mine, level, due, cost = Mine(), UnitLevel("player"), {}, 0
	for name, entry in pairs(list) do
		local line = Line(name, all)
		if not has[line or name] and not mine.known[name] and entry[1] <= level then
			due[#due + 1] = { name = name, cost = entry[2] }
			cost = cost + entry[2]
		end
	end
	table.sort(due, function(a, b) return a.name < b.name end)
	return due, cost
end

-- The same from ns.data.masters, where cost 0 means the price isn't known.
local function Told(id, lacks, all)
	local due = {}
	for skill in ((ns.data.masters or {})[id] or ""):gmatch("%d+") do
		local name = all[tonumber(skill)]
		if name and lacks[name] then due[#due + 1] = { name = name, cost = 0 } end
	end
	table.sort(due, function(a, b) return a.name < b.name end)
	return due, 0
end

-- Cached until the level or `version` changes, because every errand refresh reads it.
-- teaches[id], prices[id]: filled by TaughtBy. teaches is false for a master with neither list.
local taught = { version = 0, at = false }
local function Taught()
	local level = UnitLevel("player")
	if taught.at ~= taught.version or taught.level ~= level then
		taught.lacks, taught.has, taught.all, taught.class = Skills()
		taught.teaches, taught.prices, taught.at, taught.level = {}, {}, taught.version, level
		local ids = {}
		for _, id in ipairs(D.Town(nil, TITLE)) do ids[id] = true end
		for id in pairs(T.db.masters[taught.class] or {}) do ids[id] = true end
		taught.ids = ids
	end
	return taught
end
-- What a master teaches this character now, and the price. nil: nobody knows what they teach.
local function TaughtBy(id)
	local t = Taught()
	local teaches = t.teaches[id]
	if teaches == nil then
		local lists, price = T.db.masters[t.class] or {}, nil
		if lists[id] then
			teaches, price = Teaches(lists[id], t.has, t.all)
		elseif (ns.data.masters or {})[id] then
			teaches, price = Told(id, t.lacks, t.all)
		end
		t.teaches[id], t.prices[id] = teaches or false, price
	end
	return teaches or nil, t.prices[id]
end

-- "Bows, Fist Weapons, Staves and 1 more".
local function Names(due)
	local names = {}
	for i = 1, math.min(MOST_NAMED, #due) do names[i] = due[i].name end
	return table.concat(names, ", ") .. (#due > MOST_NAMED and (" and %d more"):format(#due - MOST_NAMED) or "")
end

local function Near(npc, continent, north, west)
	for _, place in ipairs(npc.places) do
		for i = 1, #place.points - 1, 2 do
			local there, n, w = W.ToWorld(place.map, place.points[i], place.points[i + 1])
			if there == continent and not place.dungeon and W.Between(north, west, n, w) <= TOGETHER then return true end
		end
	end
	return false
end

-- Which masters near `at` to talk to, as few as possible: the one teaching the most, then the most of what is left.
-- others[id] = { npc, teaches, worth }.
-- Returns { { npc, due, cost }, ... }. If one is enough, also a master beside them who doesn't teach all of it.
local function Speak(at, others, all)
	local continent, north, west = W.ToWorld(at.map, at.x, at.y)
	local here = {}
	for _, other in pairs(others) do
		if other.npc == at.npc or (continent and other.teaches and Near(other.npc, continent, north, west)) then
			here[#here + 1] = other
		end
	end
	-- at.npc first, so it wins a tie.
	table.sort(here, function(a, b)
		if (a.npc == at.npc) ~= (b.npc == at.npc) then return a.npc == at.npc end
		return a.npc.id < b.npc.id
	end)
	local function Key(each) return Line(each.name, all) or each.name end
	local left = {}
	for _, other in ipairs(here) do
		for _, each in ipairs(other.worth and other.teaches or {}) do left[Key(each)] = true end
	end
	local spoken, used = {}, {}
	while next(left) do
		local best, most = nil, 0
		for _, other in ipairs(here) do
			local count = 0
			for _, each in ipairs(not used[other] and other.worth and other.teaches or {}) do
				if left[Key(each)] then count = count + 1 end
			end
			if count > most then best, most = other, count end
		end
		if not best then break end
		used[best] = true
		local due, cost = {}, 0
		for _, each in ipairs(best.teaches) do
			if left[Key(each)] then
				left[Key(each)] = nil
				due[#due + 1] = each
				cost = cost + each.cost
			end
		end
		spoken[#spoken + 1] = { npc = best.npc, due = due, cost = cost }
	end
	if #spoken ~= 1 then return spoken end
	for _, other in ipairs(here) do
		if not used[other] then
			local covers = {}
			for _, each in ipairs(other.teaches) do covers[Key(each)] = true end
			for _, each in ipairs(spoken[1].due) do
				if not covers[Key(each)] then return spoken, other.npc end
			end
		end
	end
	return spoken
end

-- The errand (R.AddErrand), or nil.
local function Find(lead)
	local weighs = ns.Weighed("weapons")
	if not T.db.weapons.on or not ns.char or not W.Known() then return nil end
	local level = UnitLevel("player")
	local t = Taught()
	local lacks, all = t.lacks, t.all
	if #lacks == 0 or (Mine().skip or 0) >= level then return nil end
	-- Copper kept back for the class trainer.
	local keep = ns.Train and ns.Train.Reserve and ns.Train.Reserve() or 0
	local lists, money = T.db.masters[t.class] or {}, math.max(0, Shy.Money() - keep)
	-- ns.Weighed refreshes this errand when the player's money crosses one of these amounts.
	local function Weigh(price) weighs[#weighs + 1] = keep + price end
	local ids = t.ids
	-- The nearest master worth visiting. due is nil when nobody knows what they teach.
	local at, due
	-- short: the nearest one the player can't pay yet, used when there is no `at`.
	-- needs: the copper the greyed row waits for, `keep` included.
	local short, needs
	local others = {}
	for id in pairs(ids) do
		local npc = D.Npc(id)
		if npc and L.Friendly(npc) then
			local teaches, price = TaughtBy(id)
			local worth
			if lists[id] then
				worth = #teaches > 0 and price <= money
				if #teaches > 0 then Weigh(price) end
			else
				worth = (not teaches or #teaches > 0) and money >= UNSEEN
				Weigh(UNSEEN)
			end
			local map, x, y, yards, dungeon = W.Nearest(npc.places)
			local place = map and yards and not dungeon and { npc = npc, map = map, x = x, y = y, yards = yards } or nil
			others[id] = { npc = npc, teaches = teaches, worth = worth, place = place }
			if not worth and lists[id] and #teaches > 0 and place and (not short or yards < short.place.yards) then
				short = { place = place, teaches = teaches, price = price }
			end
			if worth and place and (not at or yards < at.yards) then at, due = place, teaches end
		end
	end
	if not at and short then
		at, due, needs = short.place, short.teaches, keep + short.price
	end
	if not at then return nil end
	local spoken, aside = {}, nil
	if due and not needs then spoken, aside = Speak(at, others, all) end
	if #spoken > 0 then at = others[spoken[1].npc.id].place or at end
	local cost = 0
	if #spoken > 0 then
		due = {}
		for _, each in ipairs(spoken) do
			for _, skill in ipairs(each.due) do due[#due + 1] = skill end
			cost = cost + each.cost
		end
		-- Keep only what the player can pay for, cheapest first.
		table.sort(due, function(a, b)
			local pa, pb = a.cost > 0 and a.cost or UNSEEN, b.cost > 0 and b.cost or UNSEEN
			if pa ~= pb then return pa < pb end
			return a.name < b.name
		end)
		local kept, spent = {}, 0
		cost = 0
		for _, skill in ipairs(due) do
			local price = skill.cost > 0 and skill.cost or UNSEEN
			Weigh(spent + price)
			if spent + price <= money then
				kept[#kept + 1] = skill
				spent, cost = spent + price, cost + skill.cost
			end
		end
		-- Can't pay for any: show the cheapest, greyed.
		if #kept == 0 then
			kept[1] = due[1]
			needs = keep + (due[1].cost > 0 and due[1].cost or UNSEEN)
		end
		due = kept
		table.sort(due, function(a, b) return a.name < b.name end)
	end
	local busy = InCombatLockdown() or UnitOnTaxi("player") or UnitIsDeadOrGhost("player")
	local passing = not busy and R.Passing("weapons", at.map, at.x, at.y, lead, nil, WORTH)
	if not passing and at.yards > LISTED then return nil end
	local title, lines
	if not due then
		title = "See the weapon master"
		lines = { at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name,
			#lacks == 1 and "A weapon your class can learn" or ("%d weapons your class can learn"):format(#lacks) }
	else
		title = #due == 1 and ("Learn " .. due[1].name) or ("Learn %d weapon skills"):format(#due)
		if #spoken > 1 then
			lines = {}
			for i, each in ipairs(spoken) do lines[i] = ("%s: %s"):format(each.npc.name, Names(each.due)) end
		else
			lines = { aside and ("%s, not %s"):format(at.npc.name, aside.name)
				or at.npc.title and ("%s, %s"):format(at.npc.name, at.npc.title) or at.npc.name, Names(due) }
		end
	end
	local with = {}
	for i = 2, #spoken do with[#with + 1] = spoken[i].npc end
	return {
		title = title,
		lines = lines,
		caption = "WEAPON MASTER  \194\183  NEW WEAPONS",
		map = at.map, x = at.x, y = at.y, thing = at.npc, who = at.npc.name,
		with = #with > 0 and with or nil,
		mark = "weapon",
		first = passing or nil,
		cost = needs,     -- set only when short of money: Route.lua greys the row
		hover = function()
			local sections = {}
			for _, each in ipairs(#spoken > 0 and spoken or { { due = due or {} } }) do
				local rows = {}
				for i, skill in ipairs(each.due) do
					rows[i] = { glyph = "book", text = skill.name, right = skill.cost > 0 and UI.Money(skill.cost, false, 11) or nil }
				end
				if #rows == 0 then rows[1] = { glyph = "note", quiet = true, text = "Talk to them to see what they teach" } end
				sections[#sections + 1] = { title = #spoken > 1 and each.npc.name or "To learn", rows = rows }
			end
			if due and cost > 0 then
				sections[#sections + 1] = { title = "Costs", rows = { { glyph = "coin", tint = UI.colors.alert, text = UI.Money(cost, false, 11),
					right = "of your " .. UI.Money(GetMoney(), false, 11), rightColor = UI.colors.dim } } }
			end
			return sections
		end,
		tip = function(tip)
			for _, each in ipairs(due or {}) do tip:AddLine(each.name, 1, 1, 1) end
		end,
		menu = function(root)
			ns.NotNow(root, "until next level", function()
				Mine().skip = UnitLevel("player")
				ns.Refresh()
			end)
		end,
	}
end

-- Saves the open weapon master's list, and which entries this character has learned.
local function Read()
	if IsTradeskillTrainer() then return end
	local guid = UnitGUID("npc")
	local kind, id = nil, nil
	if guid and not issecretvalue(guid) then kind, id = guid:match("^(%a+)%-.-%-.-%-.-%-.-%-(%d+)") end
	id = kind == "Creature" and tonumber(id) or nil
	local npc = id and D.Npc(id)
	if not npc or npc.title ~= TITLE then return end
	local class = UnitClassBase("player")
	if not class then return end
	T.db.masters[class] = T.db.masters[class] or {}
	local list = T.db.masters[class][id] or {}
	T.db.masters[class][id] = list
	local mine, shown = Mine(), {}
	for index = 1, GetNumTrainerServices() do
		local name, state, _, level = GetTrainerServiceInfo(index)
		if name and (state == "available" or state == "unavailable" or state == "used") then
			if state ~= "used" or not list[name] then list[name] = { level or 0, GetTrainerServiceCost(index) or 0 } end
			mine.known[name] = state == "used" or nil
			shown[name] = true
		end
	end
	-- An entry gone from the list was learned, but only if no filter is hiding it.
	if GetTrainerServiceTypeFilter("available") and GetTrainerServiceTypeFilter("unavailable") then
		for name in pairs(list) do
			if not shown[name] then mine.known[name] = true end
		end
	end
end

-- PLAYER_LEVEL_CHANGED, because UnitLevel is still the old level during PLAYER_LEVEL_UP.
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_CHANGED", "SKILL_LINES_CHANGED", "TRAINER_SHOW", "TRAINER_UPDATE" }) do
	events:RegisterEvent(event)
end
Shy.Entered(events)
events:SetScript("OnEvent", function(_, event)
	taught.version = taught.version + 1
	if not ns.char then return end
	if event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then Read() end
	ns.RefreshErrands()
end)

ns.OnApply(function() taught.version = taught.version + 1 end)

ns.CardSwitch("town", function(root)
	root:CreateCheckbox("Weapon master", function() return T.db.weapons.on end, function()
		Shy.Settings.Change("Quest", "weapons.on", not T.db.weapons.on)
	end):SetDetail("for new weapons")
end)

R.AddErrand("weapons", Find, "Weapon trainer", { bags = false })
