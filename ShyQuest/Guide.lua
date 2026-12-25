-- The guide engine. It reads the guides in Data/Routes.lua, finds your guide and step, and tracks progress.
--
-- A step is a table, or a string holding one, parsed on first use. Build turns it into "elements": a command and
-- its arguments as text. Everything after "Guide format to elements" works on elements only.
--   * The "place" is the main step you're at. Steps behind it are left alone unless something needs them.
--   * A side step (sticky, or "with" another step) runs beside the main one. A main step can require one.
--     A hidden step only lends its waypoints.
--   * A step is done when all its tasks are, read live each time. What the game can't be asked about later
--     (arriving, flying) is "latched": saved for the character when it happens.
--   * Skip drops a step, and any quest it would have accepted. Back reopens a step and holds it until it's
--     done or skipped.
--   * Judge answers for quests, levels and places. G.checks (GuideChecks.lua) answers for the rest.
--
-- The route is built over several frames. A function that takes `over` stops once over() is true and goes on at
-- the next call. Between those calls the old live steps are put back (G.Take, G.Put).

local ADDON, ns = ...
local T = ns.T
local D, W, L = ns.Data, ns.World, ns.Log

local G = {}
ns.Guide = G

local UNITS = 10000
local STICKY_REACH = 40      -- how many steps back a side step can still run
local ARRIVE = 30            -- yards: default arrival radius
local guides, byName         -- parsed guide headers: in file order, and by Key
local facts                  -- faction, race and class, as the guides spell them
local applies = {}           -- cache: condition -> true or false
local appliesAll = {}        -- the same for a whole "a|b" text
local generation = 0         -- goes up each time those two are cleared

-- By command: function(element, env), returning what Judge returns.
G.checks = {}

-- Conditions

-- `home` is set when you began in another race's starting zone: that race (G.Began).
local function ReadFacts()
	local _, race = UnitRace("player")
	local _, class = UnitClass("player")
	local began = ns.char and ns.char.began
	facts = { faction = UnitFactionGroup("player"), race = race == "Scourge" and "Undead" or race, class = class,
		home = type(began) == "string" and began or nil }
end

-- Whether you fit a condition such as "Human Warrior/Dwarf !Hunter/14": "/" is or, a space is and, "!" is not,
-- a number is a level to have reached.
local function Applies(cond)
	if not cond or cond == "" then return true end
	local known = applies[cond]
	if known ~= nil then return known end
	local level, match = L.Level(), false
	for alternative in cond:gmatch("[^/]+") do
		local all = true
		for entry in alternative:gmatch("!?%w+") do
			local negated = entry:sub(1, 1) == "!"
			local word = negated and entry:sub(2) or entry
			local needed = tonumber(word)
			local fits = word == facts.faction or word == facts.race or word:upper() == facts.class
				or (needed ~= nil and level >= needed) or (facts.home ~= nil and word == facts.home)
			if fits == negated then
				all = false
				break
			end
		end
		if all then
			match = true
			break
		end
	end
	applies[cond] = match
	return match
end

-- "a|b": all must fit. Cached by the whole text too, as splitting it makes garbage and every scan asks.
local function AppliesAll(conds)
	if not conds or conds == "" then return true end
	local known = appliesAll[conds]
	if known ~= nil then return known end
	local fits = true
	for cond in conds:gmatch("[^|]+") do
		if not Applies(cond) then
			fits = false
			break
		end
	end
	appliesAll[conds] = fits
	return fits
end

local function ForgetApplies()
	wipe(applies)
	wipe(appliesAll)
	generation = generation + 1
end

-- Results that are slow to work out (the live steps, the walk ahead, the places ahead) are kept with a record of
-- everything they read. reads.Same compares the record with now: no change, and the result is used again.
-- reads.run is the record being written. `loose` on one means it read something that can't be compared (your
-- position, a name still loading), so it's never used again.
-- The numbers count changes: `marked` your saved progress, `applied` settings, `spells` the spellbook, `ways` the
-- flights and rides you know.
local reads = { run = nil, marked = 0, applied = 0, spells = 0, ways = 0 }
-- Starts a record in `into` with what every result reads.
function reads.Begin(into)
	into.stamp, into.version, into.level, into.applies, into.marked = L.stamp, L.version, L.Level(), generation, reads.marked
	into.applied, into.drops, into.tint, into.missing = reads.applied, D.dropsVersion, G.tint, Shy.Way.missing == true
	into.continent = W.continent
	into.trivial = C_Minimap.IsFilteredOut(Enum.MinimapTrackingFilter.TrivialQuests)
	into.items = into.items or {}
	return into
end
-- Runs fn(...) with its reads recorded on `run`. An outer record misses those, so it turns loose.
function reads.Into(run, fn, ...)
	local outer = reads.run
	reads.run = run
	local ok, a, b, c, d, e = pcall(fn, ...)
	reads.run = outer
	if outer then outer.loose = true end
	if not ok then error(a, 0) end
	return a, b, c, d, e
end
function reads.Loose()
	local run = reads.run
	if run then run.loose = true end
end
function reads.Marked()
	reads.marked = reads.marked + 1
end
-- Returns fn(a, b). reads.Same calls it again to compare.
function reads.Asked(fn, a, b)
	local said = fn(a, b)
	local run = reads.run
	if run then
		run.asks = run.asks or {}
		run.asks[#run.asks + 1] = { fn, a, b, said }
	end
	return said
end
-- L.Done calls this. A quest can count as turned in without any change in the log.
function L.noted(id, known)
	local run = reads.run
	if run then
		local done = run.done
		if not done then
			done = {}
			run.done = done
		end
		done[id] = known == true
	end
end
-- The result is only good until `till`, by time().
function reads.Until(till)
	local run = reads.run
	if run and (not run.till or till < run.till) then run.till = till end
end
function reads.Count(id, bank)
	local count = C_Item.GetItemCount(id, bank)
	local run = reads.run
	if run then
		local items = run.items
		local n = #items
		items[n + 1], items[n + 2], items[n + 3] = id, bank or false, count
	end
	return count
end
function reads.Zone()
	local run = reads.run
	if run and not run.zone then
		run.zone, run.zoneText, run.realText, run.subText = W.map or 0, GetZoneText(), GetRealZoneText(), GetSubZoneText()
	end
end

-- Reading the data

local function Numbers(text)
	local out = {}
	for number in text:gmatch("%-?%d+") do out[#out + 1] = tonumber(number) end
	return out
end

-- The numbers in an element's arguments, usually a quest id first. A negative id on turnin or complete means
-- "only if the quest is in the log" (element.held).
local HELD = { turnin = true, complete = true }
local function Ids(element)
	local ids = element.ids
	if not ids then
		ids = Numbers(element.args)
		if HELD[element.command] and ids[1] and ids[1] < 0 then
			ids[1] = -ids[1]
			element.held = true
		end
		element.ids = ids
	end
	return ids
end

-- An element's arguments, split at commas. Empty ones are left out, so later ones move up.
local function Args(element)
	local list = element.list
	if not list then
		list = {}
		for arg in element.args:gmatch("[^,]+") do
			local trimmed = strtrim(arg)
			if trimmed ~= "" then list[#list + 1] = trimmed end
		end
		element.list = list
	end
	return list
end

-- What a guide's progress is saved under. Names repeat across faction groups.
local function Key(guide)
	local key = guide.savedKey
	if not key then
		key = guide.group .. "\\" .. guide.name
		guide.savedKey = key
	end
	return key
end

-- Guide format to elements
-- A step has an `id`, `when` (conditions), `at` (places) and `tasks` (lines such as
-- { type = "accept", quest = 783 }). LINES converts each task type, TESTS each condition. An unknown task type
-- becomes a note, and an unknown test counts as met.

local NONE = {}
local PLAIN = false      -- true: a line without text gets no default text (G.lib.Plain)

local function Each(value)
	if value == nil then return NONE end
	if type(value) == "table" and value[1] ~= nil then return value end
	return { value }
end

local function Comma(value)
	local out = {}
	for i, part in ipairs(Each(value)) do out[i] = tostring(part) end
	return table.concat(out, ",")
end

-- Turns a condition about the character into alternatives: { { "Alliance", "!Hunter" }, { "Horde" } } for
-- "Alliance !Hunter/Horde". nil when it asks about anything else.
local function Fits(node)
	if type(node) ~= "table" then return nil end
	local out = {}
	if node.all ~= nil then
		-- One alternative for every way to pick one from each member.
		out[1] = {}
		for _, member in ipairs(node.all) do
			local ways = Fits(member)
			if not ways then return nil end
			local grown = {}
			for _, chosen in ipairs(out) do
				for _, way in ipairs(ways) do
					local both = {}
					for i, had in ipairs(chosen) do both[i] = had end
					for _, word in ipairs(way) do both[#both + 1] = word end
					grown[#grown + 1] = both
				end
			end
			out = grown
		end
	elseif node.no ~= nil then
		-- One word of every alternative must fail.
		local ways = Fits(node.no)
		if not ways then return nil end
		out[1] = {}
		for _, way in ipairs(ways) do
			local grown = {}
			for _, chosen in ipairs(out) do
				for _, word in ipairs(way) do
					local both = {}
					for i, had in ipairs(chosen) do both[i] = had end
					both[#both + 1] = word:sub(1, 1) == "!" and word:sub(2) or ("!" .. word)
					grown[#grown + 1] = both
				end
			end
			out = grown
		end
	elseif node.any ~= nil then
		for _, member in ipairs(node.any) do
			local ways = Fits(member)
			if not ways then return nil end
			for _, way in ipairs(ways) do out[#out + 1] = way end
		end
	else
		local words = node.class or node.race or node.faction
		if words ~= nil then
			for _, word in ipairs(Each(words)) do out[#out + 1] = { tostring(word) } end
		elseif node.minLevel ~= nil then
			out[1] = { tostring(node.minLevel) }
		elseif node.never ~= nil then
			out[1] = { "skip" }
		else
			return nil
		end
	end
	return out
end

-- The same as text for Applies, "" for no condition.
local function Who(node)
	local ways = node ~= nil and Fits(node)
	if not ways then return "" end
	local out = {}
	for i, way in ipairs(ways) do out[i] = table.concat(way, " ") end
	return table.concat(out, "/")
end

-- { below = 20 } gives "<20". The comparison named `plain` gets no sign.
local SIGN = { below = "<", above = ">", atMost = "<=", atLeast = ">=", exactly = "=" }
local function Compared(range, plain)
	for name, number in pairs(range) do
		return (name == plain and "" or SIGN[name] or "") .. tostring(number)
	end
	return ""
end

-- A level to reach: 14, 13.5, { level = 7, xp = 1140 }, or { level = 14, short = 1200 } for 1200 XP before 14.
local function Point(point)
	if type(point) ~= "table" then return tostring(point) end
	if point.xp ~= nil then return point.level .. "+" .. point.xp end
	return point.level .. "-" .. (point.short or 0)
end

-- An XP rate: { below = 1.5 }, { above = 1.59 }, { atLeast = 2 } or { from = 1.49, to = 1.59 }.
local function Rate(range)
	if range.from ~= nil then return range.from .. "-" .. range.to end
	return Compared(range, "atLeast")
end

-- Tests in a step's `when`, by their field. `no` is true for a negated one. Each returns "tag" or "line" (what to
-- add to the step), a name and arguments, or nil when it can't be tested.
local SETTINGS = { hardcore = "hardcore", softcore = "softcore", auctionHouse = "ah", selfFound = "ssf" }
local QUEST_IS = { active = { "isOnQuest", "isNotOnQuest" }, ready = { "isQuestComplete", "isQuestNotComplete" },
	done = { "isQuestTurnedIn" }, open = { "isQuestAvailable" } }
local STATS = { dps = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", armor = "ITEM_MOD_ARMOR_SHORT", quality = "QUALITY", itemLevel = "LEVEL" }

local function Cooldown(kind)
	return function(test)
		local left = test.left or NONE
		return "line", "cooldown", kind .. "," .. test[kind .. "Cooldown"] .. "," .. (left.atLeast ~= nil and ("<" .. left.atLeast) or (">" .. (left.atMost or 0)))
	end
end

local TESTS = {
	setting = function(test, no)
		if not no and SETTINGS[test.setting] then return "tag", SETTINGS[test.setting], "" end
	end,
	xprate = function(test, no)
		if not no then return "tag", "xprate", Rate(test.xprate) end
	end,
	group = function(test, no)
		if not no then return "line", "group", test.group == true and "" or tostring(test.group) end
	end,
	solo = function(_, no)
		if not no then return "line", "solo", "" end
	end,
	dead = function(_, no)
		if not no then return "line", "showwhiledead", "" end
	end,
	dungeon = function(test, no) return "line", "dungeon", (no and "!" or "") .. tostring(test.dungeon) end,
	quest = function(test, no)
		local command = (QUEST_IS[test.is] or NONE)[no and 2 or 1]
		if command then return "line", command, Comma(test.quest) end
	end,
	level = function(test, no)
		local level = test.level
		if not no and type(level) == "table" then
			return "line", "xp", (level.atLeast ~= nil and ("<" .. Point(level.atLeast)) or (">" .. Point(level.below))) .. ",1"
		end
	end,
	maxLevel = function(test, no)
		if not no then return "line", "maxlevel", test.maxLevel .. (test.thenFrom and ("," .. test.thenFrom) or "") end
	end,
	zone = function(test, no)
		local names = {}
		for i, zone in ipairs(Each(test.zone)) do names[i] = tostring(zone) end
		return "line", "zoneskip", table.concat(names, "+") .. (no and "" or ",1")
	end,
	area = function(test, no)
		local flags = (no and 0 or 1) + (test.unmapped and 2 or 0)
		return "line", "subzoneskip", test.area .. (flags > 0 and ("," .. flags) or "")
	end,
	item = function(test, no)
		if not no then return "line", "itemcount", test.item .. "," .. Compared(test.count or NONE, "atLeast") .. (test.bank and ",1" or "") end
	end,
	money = function(test, no)
		local money = test.money
		if not no and type(money) == "table" then
			return "line", "money", money.atLeast ~= nil and ("<" .. money.atLeast) or (">" .. tostring(money.below))
		end
	end,
	gear = function(test, no)
		if not no then return "line", "itemStat", test.gear .. "," .. (STATS[test.stat] or tostring(test.stat)) .. "," .. Compared(test.is or NONE, "exactly") end
	end,
	skill = function(test, no)
		local is = test.is
		if not no and type(is) == "table" then
			return "line", "skill", test.skill .. "," .. (is.atLeast ~= nil and ("<" .. is.atLeast) or tostring(is.below)) .. ",1"
		end
	end,
	spell = function(test, no) return "line", "train", test.spell .. (no and ",1" or ",3") end,
	itemCooldown = Cooldown("item"),
	spellCooldown = Cooldown("spell"),
	aura = function(test, no) return "line", "aura", tostring(no and test.aura or -test.aura) end,
	wearing = function(test, no) return "line", "equip", (no and test.slot or -test.slot) .. "," .. test.wearing end,
	homeAt = function(test, no)
		if not no then return "line", "bindlocation", test.homeAt .. ",1" end
	end,
}

local function Test(node)
	if type(node) ~= "table" then return nil end
	local no = node.no ~= nil
	local test = no and node.no or node
	if type(test) ~= "table" then return nil end
	for key in pairs(test) do
		if TESTS[key] then return TESTS[key](test, no) end
	end
end

-- "Durotar,52.1,43.2" or "1411,52.1,43.2" in percent, or "1411/1,-4214.45,-623.92" in world yards (see Place).
local function Spot(spot)
	if spot.west ~= nil or spot.north ~= nil then
		return ("%d/%d,%s,%s"):format(spot.map or 0, spot.continent or 0, tostring(spot.west), tostring(spot.north))
	end
	return tostring(spot.zone or spot.map) .. "," .. tostring(spot.x) .. "," .. tostring(spot.y)
end

-- A place, by its kind (`as`). Place explains the arguments.
local function PlaceLine(spot)
	local kind, within, args = spot.as, spot.within, Spot(spot)
	if kind == "backup" then
		if within == nil then return "waypoint", args end
		return "waypoint", args .. (within ~= 0 and ("," .. within .. ",0") or ",0")
	elseif kind == "waypoint" then
		return "goto", args .. "," .. (within or ARRIVE) .. ",0"
	elseif kind == "nearest" then
		return "goto", args .. ",-" .. (within or ARRIVE)
	elseif kind == "pin" then
		return "goto", args .. ",0"
	elseif kind == "fallback" then
		return "goto", args .. ",0,0"
	end
	return "goto", args
end

-- "Name::1234;Other Name", with a "+" in front when they belong to the task above.
local function Names(line)
	local out = {}
	for i, who in ipairs(Each(line.who)) do
		out[i] = type(who) == "table" and (tostring(who.name) .. (who.npc and ("::" .. who.npc) or "")) or tostring(who)
	end
	return (line.attached and "+" or "") .. table.concat(out, ";")
end

local function Listed(command, field)
	return function(line) return command, Comma(line[field]) end
end

local function Flagged(command, field, flags)
	return function(line)
		local sum = 0
		for name, bit in pairs(flags) do
			if line[name] then sum = sum + bit end
		end
		return command, tostring(line[field] or "") .. (sum > 0 and ("," .. sum) or "")
	end
end

local function Button(command, field)
	return function(line)
		local out = {}
		for i, id in ipairs(Each(line[field])) do out[i] = id .. (line.always and ":p" or "") end
		return command, table.concat(out, ",")
	end
end

-- Task types in a step's `tasks`. Each returns the command, its arguments, and text for a line that has none.
local LINES = {
	-- The argument is how near the step's place (yards) you must be to see the note.
	note = function(line) return "", line.near ~= nil and tostring(line.near) or "" end,
	["do"] = function() return "+", "" end,
	accept = function(line)
		local flags = (line.byHand and 1 or 0) + (line.onlyAfter and 2 or 0)
		return "accept", line.quest .. (flags > 0 and ("," .. flags) or "") .. (line.onlyAfter and ("," .. line.onlyAfter) or "")
	end,
	turnin = function(line)
		if line.ifHeld then return "turnin", "-" .. line.quest .. (line.whenReady and ",1" or "") end
		local more = (line.reward or line.byHand) and ("," .. (line.reward or 0)) or ""
		return "turnin", line.quest .. more .. (line.byHand and ",1" or "")
	end,
	objective = function(line)
		local more = (line.count or line.hideWhenDone) and ("," .. (line.count or 0)) or ""
		return "complete", (line.ifHeld and "-" or "") .. line.quest .. "," .. (line.objective or 1) .. more .. (line.hideWhenDone and ",1" or "")
	end,
	collect = function(line)
		local args = { line.item, line.count or 1 }
		local mask = 0
		for _, index in ipairs(Each(line.objectives)) do mask = mask + 2 ^ (index - 1) end
		local flags = (line.showOnly and 1 or 0) + (line.lessCounted and 2 or 0) + (line.doneWithObjectives and 4 or 0) + (line.bank and 8 or 0)
			+ (line.keepAfterTurnin and 16 or 0) + (line.onlyIfCarried and 64 or 0) + (line.usedUp and 128 or 0)
		local tail = NONE
		if line.lessItem then
			flags = flags + 32
			tail = { "item", line.lessItem.each or 1, line.lessItem.item }
		elseif line.lessSkill then
			flags = flags + 32
			tail = { line.lessSkill.skill, line.lessSkill.each or 1, line.lessSkill.from or 0, line.lessSkill.atLeast or 0 }
		elseif line.each ~= nil then
			tail = { line.each }
		end
		-- Arguments go by position (see Collect), so options without a quest need a 0 in its place.
		if line.quest or mask > 0 or flags > 0 then
			args[#args + 1] = line.quest or 0
			if mask > 0 or flags > 0 then args[#args + 1] = mask end
			if flags > 0 then args[#args + 1] = flags end
		end
		for _, part in ipairs(tail) do args[#args + 1] = part end
		return "collect", Comma(args)
	end,
	abandon = Listed("abandon", "quest"),
	grind = function(line) return "xp", Point(line.to) end,
	die = function() return "deathskip", "", "Die here and res at the spirit healer" end,
	train = function(line)
		return "train", tostring(line.spell), line.spell and ("Train " .. (C_Spell.GetSpellName(line.spell) or "at your trainer")) or nil
	end,
	skill = function(line) return "skill", tostring(line.skill) .. "," .. tostring(line.to) end,
	fly = function(line) return "fly", tostring(line.to or ""), line.to and ("Fly to " .. line.to) or "Take the flight" end,
	flightpath = function(line)
		local flags = (line.noteOnly and 1 or 0)
		return "fp", tostring(line.name or "") .. (flags > 0 and line.name and ("," .. flags) or ""),
			line.name and ("Get the flight path: " .. line.name) or "Get the flight path"
	end,
	hearth = function(line) return "hs", tostring(line.to or ""), line.to and ("Hearth to " .. line.to) or "Use your hearthstone" end,
	sethome = function(line) return "home", tostring(line.inn or ""), line.inn and ("Set your hearthstone: " .. line.inn) or "Set your hearthstone here" end,
	homeIs = function(line) return "bindlocation", tostring(line.area) end,
	enterZone = function(line)
		local zone = line.zone
		return "zone", tostring(zone), "Travel to " .. tostring(type(zone) == "number" and W.MapName(zone) or zone)
	end,
	area = Flagged("subzone", "area", { leave = 1, unmapped = 2 }),
	place = PlaceLine,
	travel = function(line) return "goto", Spot(line) .. "," .. (line.within or ARRIVE) end,
	path = function(line)
		local out = { tostring(line.zone or line.map) }
		for _, point in ipairs(line.points or NONE) do
			out[#out + 1] = tostring(point[1])
			out[#out + 1] = tostring(point[2])
		end
		return "line", table.concat(out, ",")
	end,
	target = function(line) return "target", Names(line) end,
	kill = function(line) return "mob", Names(line) end,
	scan = function(line) return "unitscan", Names(line) end,
	gossip = function(line)
		return "skipgossip", (line.npc ~= nil and tostring(line.npc) or "") .. (line.picks ~= nil and ("," .. Comma(line.picks)) or "")
	end,
	pickGossip = function(line) return "skipgossipid", (line.attached and "+" or "") .. Comma(line.options) end,
	talk = Listed("gossipoption", "option"),
	vendor = function(line) return "vendor", line.npc ~= nil and tostring(line.npc) or "", "Sell and restock" end,
	trainer = function() return "trainer", "", "Visit your trainer" end,
	useItem = Button("use", "item"),
	useSpell = Button("usespell", "spell"),
	macro = function(line) return "macro", tostring(line.name) .. (line.icon ~= nil and ("," .. line.icon) or "") end,
	link = function(line) return "link", tostring(line.url or "") end,
	cast = Listed("cast", "spell"),
	destroy = Listed("destroy", "item"),
	deposit = Listed("bankdeposit", "item"),
	withdraw = Listed("bankwithdraw", "item"),
	haveAura = function(line) return "aura", tostring(line.gone and -line.spell or line.spell) end,
	equip = function(line) return "equip", (line.off and -line.slot or line.slot) .. "," .. tostring(line.item) end,
	timer = function(line) return "timer", line.seconds .. (line.label and ("," .. line.label) or "") end,
	noCheckbox = function() return "disablecheckbox", "" end,
	check = function(line)
		local where, command, args = Test(line.test)
		if where == "line" then return command, args end
	end,
}

-- Turns a step table into { index, id, cond, tags, elements }. A tag or element with a `cond` counts only for who
-- fits it.
local function Build(named, index, id)
	local step = { index = index, id = named.id or id, tags = {}, elements = {} }
	local who, tests = {}, {}
	local function Tag(name, value, cond)
		step.tags[#step.tags + 1] = { name = name, value = value, cond = cond ~= "" and cond or nil }
	end
	local function Add(command, args, text, cond)
		step.elements[#step.elements + 1] = { command = command, args = args, text = text ~= nil and text ~= "" and text or nil,
			cond = cond ~= "" and cond or nil }
	end
	-- A field holds a value, { is, when } for a conditional one, or a list of those.
	local function Field(key, name)
		local value = named[key]
		if value == nil then return end
		for _, entry in ipairs(type(value) == "table" and value.is == nil and value or { value }) do
			local is, when = entry, nil
			if type(entry) == "table" then is, when = entry.is, entry.when end
			if is ~= nil and is ~= false then Tag(name, is == true and "" or tostring(is), Who(when)) end
		end
	end

	local when = named.when
	for _, member in ipairs(type(when) == "table" and when.all ~= nil and next(when, next(when)) == nil and when.all or { when }) do
		if Fits(member) then
			who[#who + 1] = member
		elseif type(member) == "table" then
			local among, test = nil, member
			if member.among ~= nil and member.needs ~= nil then among, test = member.among, member.needs end
			local where, name, args = Test(test)
			if where == "tag" then
				Tag(name, args, Who(among))
			elseif where == "line" then
				tests[#tests + 1] = { name, args, Who(among) }
			end
		end
	end
	step.cond = #who == 0 and "" or Who(#who == 1 and who[1] or { all = who })

	Field("sticky", "sticky")
	Field("requires", "requires")
	Field("label", "label")
	Field("with", "completewith")
	Field("hidden", "hidewindow")
	Field("loop", "loop")

	local function Places(at, cond)
		if at == nil then return end
		for _, spot in ipairs(at[1] ~= nil and at or { at }) do
			local command, args = PlaceLine(spot)
			Add(command, args, nil, spot.when ~= nil and Who(spot.when) or cond)
		end
	end
	Places(named.at, "")
	for _, line in ipairs(named.tasks or NONE) do
		local make = LINES[line.type]
		local cond = Who(line.when)
		local command, args, words
		if make then command, args, words = make(line) end
		if command then
			local text = line.type == "macro" and line.body or line.text
			if (text == nil or text == "") and not PLAIN then text = words end
			Add(command, args, text, cond)
			-- What the objective counts, to find its line in the quest log (Objective).
			local counts = line.type == "objective" and type(line.counts) == "table" and line.counts
			if counts then
				local kind = counts.item and "i" or counts.npc and "c" or counts.object and "o"
				if kind then step.elements[#step.elements].counts = { kind = kind, id = counts.item or counts.npc or counts.object } end
			end
		else
			Add("", "", line.text or "Part of this step needs a newer ShyQuest.", cond)
		end
		Places(line.at, cond)
	end
	for _, test in ipairs(tests) do Add(test[1], test[2], nil, test[3]) end
	return step
end

local function ReadStep(raw, index, id)
	if type(raw) == "string" then
		local make = loadstring("return " .. raw)
		raw = make and make() or nil
	end
	return Build(type(raw) == "table" and raw or NONE, index, id)
end

-- A step's id stays the same when the guide is rebuilt. Progress is saved by it.
local function IdOf(guide, index)
	local raw = guide.raw[index]
	if raw == nil then return nil end
	return guide.ids and guide.ids[index] or (type(raw) == "table" and raw.id) or ("#" .. index)
end

local function LoadGuides()
	guides, byName = {}, {}
	for _, raw in ipairs(ns.data.routes or {}) do
		local guide = { name = raw.name, group = raw.group, cond = Who(raw.who), raw = raw.steps or {}, ids = raw.ids, rev = raw.rev,
			steps = {}, next = {} }
		if raw.starts ~= nil then guide.default = raw.starts ~= true and Who(raw.starts) or "" end
		for _, entry in ipairs(type(raw.next) == "table" and raw.next or NONE) do
			if type(entry) == "table" then
				guide.next[#guide.next + 1] = { name = entry.guide, cond = entry.when ~= nil and Who(entry.when) or nil }
			else
				guide.next[#guide.next + 1] = { name = entry }
			end
		end
		guide.internal = raw.internal == true
		guide.xprate = type(raw.xprate) == "table" and Rate(raw.xprate) or nil
		-- The no-death route. You can always pick it; it's only picked for you with the hardcore setting (Usable).
		guide.careful = raw.careful == true
		guide.low, guide.high = raw.name:match("^(%d+)%-(%d+)")
		guide.low, guide.high = tonumber(guide.low) or 1, tonumber(guide.high) or 60
		guides[#guides + 1] = guide
		byName[Key(guide)] = guide
	end
end

local FarDetours
local Away

local function Step(guide, index)
	local step = guide.steps[index]
	if not step and guide.raw[index] then
		-- Read through G.lib so it can be replaced.
		step = G.lib.Read(guide.raw[index], index, IdOf(guide, index))
		step.run = guide.run   -- the dungeon this guide is a run of, if it is one
		guide.steps[index] = step
		if guide.far == nil then FarDetours(guide) end
	end
	return step
end

-- Returns label -> step index. Also fills guide.requiredBy: label -> the first main step that requires it.
local function Labels(guide)
	if not guide.labels then
		guide.labels, guide.requiredBy = {}, {}
		for index = 1, #guide.raw do
			local needs, side
			for _, tag in ipairs(Step(guide, index).tags) do
				if tag.name == "label" then guide.labels[tag.value] = index end
				if tag.name == "requires" then needs = tag.value end
				if tag.name == "completewith" or tag.name == "sticky" then side = true end
			end
			if needs and not side and not guide.requiredBy[needs] then guide.requiredBy[needs] = index end
		end
	end
	return guide.labels
end

-- Does a step apply to this player

-- `spec` is "<1.5", ">1.49", "2" (at least) or "1.49-1.59".
local function RateFits(spec)
	local rate = T.db.guide.xprate
	local op, low, high = spec:match("^([<>]?)%s*([%d.]+)%-?([%d.]*)")
	low, high = tonumber(low), tonumber(high)
	if not low then return true end
	if op == "<" then return rate < low end
	if op == ">" then return rate > low end
	return rate >= low and rate <= (high or math.huge)
end

-- Whether a step is for this character with these settings. Not whether it can be done now: that's Evaluate.
local function Wanted(step)
	if not AppliesAll(step.cond) then return false end
	local db = T.db.guide
	for _, tag in ipairs(step.tags) do
		if not tag.cond or Applies(tag.cond) then
			local name, value = tag.name, tag.value
			if name == "hardcore" and not db.hardcore then return false end
			if name == "softcore" and db.hardcore then return false end
			if name == "ssf" and not db.selfFound then return false end
			if name == "ah" and db.selfFound then return false end
			if name == "xprate" and not RateFits(value) then return false end
		end
	end
	for _, element in ipairs(step.elements) do
		if not element.cond or Applies(element.cond) then
			local command = element.command
			if command == "group" and not db.group then return false end
			if command == "solo" and db.group then return false end
			if command == "dungeon" then
				local not_, name = element.args:match("^(!?)(%w+)")
				if name then
					local snoozed = ns.char and ns.char.snoozed and ns.char.snoozed[name]
					if snoozed and snoozed.till then reads.Until(snoozed.till) end
					-- A dungeon run always has that dungeon's steps. Any other dungeon needs all of: the settings
					-- (ns.DungeonOn), a tick in the settings if it's far from this guide, and your yes when asked
					-- about it (ns.DungeonAlong, Run.lua). "!" steps are for when the dungeon is left out.
					local on = step.run == name or (ns.DungeonOn(name) and (not step.far or ns.DungeonTicked(name))
						and (ns.DungeonAlong == nil or ns.DungeonAlong(name)))
					if on == (not_ == "!") then return false end
					if on and not_ == "" and step.run ~= name and Away(step, name) then return false end
				end
			end
		end
	end
	return true
end

-- Step structure

-- Whether an element is a task, which later elements can attach to. Whether the step waits for it is up to Judge.
local TASK_ALWAYS = { accept = true, turnin = true, complete = true, abandon = true, hs = true, home = true, fly = true,
	vendor = true, trainer = true, zone = true, subzone = true, destroy = true, bankdeposit = true,
	collect = true, skipgossip = true, cast = true, deathskip = true, ["+"] = true }
local TASK_IF_SAID = { gossipoption = true, aura = true, equip = true, bankwithdraw = true, train = true }
local function IsTask(element)
	local command = element.command
	if TASK_ALWAYS[command] then return true end
	local list = Args(element)
	if command == "train" then return element.text ~= nil and (tonumber(list[2]) or 0) % 2 == 0 end
	if TASK_IF_SAID[command] then return element.text ~= nil end
	if command == "fp" then return (tonumber(list[2]) or 0) % 2 == 0 end
	if command == "xp" then return tonumber(list[2]) == nil end
	if command == "skill" then return element.text ~= nil and tonumber(list[3]) == nil end
	if command == "goto" then return (tonumber(list[4]) or 0) > 0 and list[5] == nil end
	return false
end

-- Elements that attach to the task before them.
local FOLLOW = {
	plain = { ["goto"] = true, waypoint = true, line = true, timer = true, disablecheckbox = true },
	-- These only with a "+" in front ("mob +Redridge Mongrel").
	plus = { target = true, mob = true, unitscan = true, skipgossipid = true },
}

-- How a step's elements belong together, by element number:
--   parent[n]    the task that element n belongs to
--   soft[n]      task n is shown but the step doesn't wait for it (a disablecheckbox follows it)
--   timer[n]     { seconds, label } to count down once task n is done
--   binds        the step has a bindlocation, which answers for its home
local function Shape(step)
	local shape = step.shape
	if shape and shape.generation == generation then return shape end
	shape = { generation = generation, parent = {}, soft = {}, timer = {}, binds = false }
	local last
	for number, element in ipairs(step.elements) do
		if not element.cond or Applies(element.cond) then
			local command = element.command
			if command == "bindlocation" then shape.binds = true end
			local follows = FOLLOW.plain[command] and not (command == "goto" and IsTask(element))
			if FOLLOW.plus[command] and element.args:sub(1, 1) == "+" then follows = true end
			if follows and last then
				shape.parent[number] = last
				if command == "disablecheckbox" then
					shape.soft[last] = true
				elseif command == "timer" then
					local list = Args(element)
					local seconds = tonumber(list[1])
					if seconds then shape.timer[last] = { seconds, list[2] } end
				end
			end
			if IsTask(element) then last = number end
		end
	end
	step.shape = shape
	return shape
end

-- Saved progress

-- Per character and guide (ns.char.guides):
--   start     the step the guide was joined at
--   floor     the place when last read. A changed setting never moves the place behind it.
--   left      where you chose to carry on from. Nothing before it is fetched, except for a failed quest.
--   done      [step] = true (ticked off or passed) or "skip"
--   dropped   [quest] = the step whose skip dropped it
--   held      [step] = true: you went back to it, so it isn't passed for you
--   latched   [step][element] = true: things that happened once
--   after     the guide before this one
--
-- Steps are kept by index in memory and by id when saved, so a rebuilt guide keeps your progress. Thaw converts on
-- first use, Freeze at logout. start, left and floor are saved as their step's id and the AROUND ids before it.
-- If their step is gone they move to just after the nearest one left. With none left, the place is found again.

local AROUND = 6
local thawed = {}     -- guide key -> true once converted to indexes

-- Returns step id -> index.
local function Whereabouts(guide)
	local at = guide.at
	if not at then
		at = {}
		for index = #guide.raw, 1, -1 do at[IdOf(guide, index)] = index end
		guide.at = at
	end
	return at
end

local function Thaw(guide, saved)
	if saved.v ~= 2 then
		-- New, or not saved by id: start clean.
		saved.start, saved.floor, saved.left, saved.rev, saved.prints = nil, nil, nil, nil, nil
		saved.done, saved.latched, saved.held, saved.dropped = {}, {}, {}, {}
		return
	end
	saved.v, saved.rules = nil, nil
	local at = Whereabouts(guide)
	local function Move(old)
		local new = {}
		for id, value in pairs(type(old) == "table" and old or NONE) do
			if at[id] then new[at[id]] = value end
		end
		return new
	end
	local function Place(kept)
		if type(kept) ~= "table" then return nil end
		if kept[1] and at[kept[1]] then return at[kept[1]] end
		for off = 1, AROUND do
			local before = kept[off + 1] and at[kept[off + 1]]
			if before then return before + 1 end
		end
	end
	saved.done, saved.latched, saved.held, saved.dropped = Move(saved.done), Move(saved.latched), Move(saved.held), type(saved.dropped) == "table" and saved.dropped or {}
	for quest, id in pairs(saved.dropped) do saved.dropped[quest] = at[id] end
	saved.start, saved.left, saved.floor = Place(saved.start), Place(saved.left), Place(saved.floor)
end

local function Saved(guide)
	local all = ns.char.guides
	local key = Key(guide)
	local saved = all[key]
	if type(saved) ~= "table" then
		saved = { done = {}, latched = {} }
		all[key] = saved
	end
	if not thawed[key] and guide.raw then
		thawed[key] = true
		Thaw(guide, saved)
		reads.Marked()
	end
	saved.done = saved.done or {}
	saved.latched = saved.latched or {}
	saved.held = saved.held or {}
	saved.dropped = saved.dropped or {}
	return saved
end

local function Freeze()
	for key in pairs(thawed) do
		local guide, saved = byName[key], ns.char.guides[key]
		if guide and type(saved) == "table" and saved.v ~= 2 then
			local function Keep(old)
				local new = {}
				for index, value in pairs(old or NONE) do
					local id = IdOf(guide, index)
					if id then new[id] = value end
				end
				return new
			end
			local function Place(index)
				if not index then return nil end
				local kept = { IdOf(guide, index) or false }
				for off = 1, math.min(AROUND, index - 1) do kept[off + 1] = IdOf(guide, index - off) or false end
				return kept
			end
			saved.done, saved.latched, saved.held = Keep(saved.done), Keep(saved.latched), Keep(saved.held)
			for quest, index in pairs(saved.dropped or NONE) do saved.dropped[quest] = IdOf(guide, index) end
			saved.start, saved.left, saved.floor = Place(saved.start), Place(saved.left), Place(saved.floor)
			saved.v = 2
		end
	end
	wipe(thawed)
end

G.Wanted, G.Step = Wanted, Step

-- Step indexes by command and quest: asks.accept[12] = { 31, 207 }. For collect, the quest the item is for.
local function Asks(guide)
	local asks = guide.asks
	if not asks then
		asks = { accept = {}, complete = {}, turnin = {}, collect = {} }
		for index = 1, guide.raw and #guide.raw or 0 do
			for _, element in ipairs(Step(guide, index).elements) do
				local list = asks[element.command]
				local id = list and Ids(element)[element.command == "collect" and 3 or 1]
				if id and id > 0 then
					local steps = list[id]
					if not steps then
						steps = {}
						list[id] = steps
					end
					if steps[#steps] ~= index then steps[#steps + 1] = index end
				end
			end
		end
		guide.asks = asks
	end
	return asks
end
G.Asks = Asks

-- Dropped quests
-- An element about a quest you won't get here is left out of its step (Dropped). That's a quest that is not in the
-- log or done, and any of:
--   * its accept step was skipped
--   * its giver doesn't offer it (Barred), or its chain is lost or not worth going back for (ChainGone)
--   * no step of this guide accepts it, or only steps before where you chose to carry on from
--   * a quest it needs first won't be had either (Gone)
--   * it waits on a creature that Scanner.lua watches for (reads.Waits)
-- A quest you set aside for now (Aside.lua) is left out too. A failed quest isn't: it counts as still to accept.
-- A dungeon run asks for its quests even when they're gray.
local QUEST = { accept = true, turnin = true, complete = true }
local ABSENT = 0             -- "dropped, but not by a step's skip"
-- Two empty lists of latches. BARE also says "live state only" (Evaluate's `bare`), so it's compared by identity.
local NOTHING, BARE = {}, {}
local CHAIN = 5              -- how many quests back a chain is followed
local function Barred(quest, guide)
	local data = D.Quest(quest)
	return L.Unoffered(quest) or (data ~= nil and (L.Lacks(data) or (not guide.run and L.Hidden(data))))
end

local function Startable(data, guide)
	return L.CanStart(data, false, false, guide.run ~= nil)
end

-- Whether the chain to `quest` (not in the log, not done) is given up: you can't get it, it's an escort too
-- dangerous for now (Escort.Perilous), or its earlier quests don't pay enough to go back for.
local function ChainGone(quest, guide)
	if L.Lost(quest, guide.run ~= nil) then return true end
	if ns.Escort and ns.Escort.Perilous(quest) then return true end
	local data = not guide.run and D.Quest(quest)
	return data and not ns.Route.Catching(data) or false
end

-- Whether a quest is still to be started by an item from a creature that spawns at any of several spots. You aren't
-- sent for it. Its step runs beside the guide while Scanner.lua watches (see "Elusive quests").
function reads.Waits(guide, quest)
	if not (ns.elusiveActive and ns.ElusiveWaits(quest)) then return false end
	for _, index in ipairs(guide.raw and Asks(guide).accept[quest] or NOTHING) do
		if ns.ElusiveGuideStep(Step(guide, index)) then return true end
	end
	return false
end

-- Whether you won't have `quest` on this guide by the step at `index`. Also true when that goes for a quest it
-- needs first.
local function Gone(guide, saved, quest, index, depth)
	if ns.Aside and not L.Done(quest) and ns.Aside.Of(quest) then return true end
	if L.Has(quest) or L.Done(quest) then return false end
	if saved.dropped[quest] or ChainGone(quest, guide) or reads.Waits(guide, quest) then return true end
	local asks = Asks(guide)
	local given = asks.accept[quest]
	if given == nil then
		local handed = asks.turnin[quest]
		if handed ~= nil and handed[1] <= index then return true end
	elseif saved.left ~= nil and given[#given] < saved.left then
		return true
	end
	local data = depth < CHAIN and D.Quest(quest)
	if not data then return false end
	for _, before in ipairs(data.preGroup or NOTHING) do
		if L.Unmet(data, before) and Gone(guide, saved, before, index, depth + 1) then return true end
	end
	-- Any one of preSingle is enough.
	for _, before in ipairs(data.preSingle or NOTHING) do
		if not Gone(guide, saved, before, index, depth + 1) then return false end
	end
	return data.preSingle ~= nil
end

-- Returns the step whose skip dropped this element's quest, ABSENT when something else did, or nil when it counts.
local function Dropped(saved, element, index, guide)
	local command = element.command
	local list = Ids(element)
	local aside = ns.Aside
	if command == "collect" then
		local quest = list[3]
		if quest and quest > 0 and aside and aside.Of(quest) then return index end
		if not quest or quest <= 0 or L.Has(quest) or L.Done(quest) then return nil end
		local by = saved.dropped[quest]
		if by and by ~= index then return by end
		if Barred(quest, guide) or ChainGone(quest, guide) then return ABSENT end
		local taken = guide.raw and Asks(guide).accept[quest]
		if taken and saved.left and taken[#taken] < saved.left and taken[#taken] < index then return ABSENT end
		if taken and taken[1] < index and reads.Waits(guide, quest) then return ABSENT end
		return nil
	end
	-- "Only if it's in the log" lines (element.held) are up to Judge.
	if not QUEST[command] or element.held then return nil end
	local id = list[1]
	if id and aside and not L.Done(id) and aside.Of(id) then return index end
	if not id or L.Has(id) or L.Done(id) then return nil end
	local by = saved.dropped[id]
	if by and by ~= index then return by end
	if Barred(id, guide) or ChainGone(id, guide) then return ABSENT end
	local taken = guide.raw and Asks(guide).accept[id]
	if command == "complete" and #list < 4 and guide.raw and not taken then return ABSENT end
	if command == "turnin" and guide.raw and not taken then return ABSENT end
	if taken and command ~= "accept" and reads.Waits(guide, id) then return ABSENT end
	-- Only accepted before where you chose to carry on from.
	if taken and saved.left and command ~= "accept" and taken[#taken] < saved.left and taken[#taken] < index then
		return ABSENT
	end
	if guide.raw then
		local data = D.Quest(id)
		if data and L.Before(data) ~= nil then
			for _, before in ipairs(data.preGroup or NOTHING) do
				if L.Unmet(data, before) and Gone(guide, saved, before, index, 1) then return ABSENT end
			end
			if data.preSingle then
				local open = false
				for _, before in ipairs(data.preSingle) do
					if L.Done(before) or not Gone(guide, saved, before, index, 1) then open = true end
				end
				if not open then return ABSENT end
			end
		end
	end
	return nil
end

-- `spec` is "14", "7+1140" (1140 XP into level 7), "14-1200" (1200 XP before 14) or "13.5" (halfway through 13).
local function Reached(spec)
	local level, offset = spec:match("(%d+)([%+%.%-]?%d*)")
	level, offset = tonumber(level), tonumber(offset) or 0
	if not level then return true end
	local mine, xp, max = L.Level(), UnitXP("player"), UnitXPMax("player")
	if reads.run then reads.run.xp = xp end
	if offset < 0 then return mine >= level or (mine == level - 1 and xp >= max + offset) end
	if offset >= 1 then return mine > level or (mine == level and xp >= offset) end
	return mine > level or (mine == level and xp >= max * offset)
end

local function OnAny(ids)
	for _, id in ipairs(ids) do
		if L.Has(id) then return true end
	end
	return false
end

local function AnyDone(ids)
	for _, id in ipairs(ids) do
		if L.Done(id) then return true end
	end
	return false
end

-- `enough` is a lower count the guide settles for ("complete 94896,1,3").
local function ObjectiveDone(id, objective, enough)
	if L.Done(id) then return true end
	local entry = L.entries[id]
	if not entry then return false end
	if entry.complete then return true end
	local info = (C_QuestLog.GetQuestObjectives(id) or {})[objective]
	if not info then return false end
	if info.finished == true then return true end
	return enough ~= nil and enough > 0 and (info.numFulfilled or 0) >= enough
end

-- Which objective in the quest log a "complete" is for. The guide's order can differ from the game's, so what the
-- objective counts (`counts`) decides before its number does.
local function Objective(element)
	local ids = Ids(element)
	local counts = element.counts
	return counts and ids[1] and L.GoalOf(ids[1], counts.kind, counts.id) or ids[2] or 1
end

-- Returns a uiMapID, from one or from a zone name the guides use.
local function MapOf(name)
	return tonumber(name) or (ns.data.routeInfo and ns.data.routeInfo.maps[name]) or nil
end

local function InZone(name)
	reads.Zone()
	name = strtrim(name)
	local id = MapOf(name)
	if id and W.map == id then return true end
	if tonumber(name) then return false end
	name = name:lower()
	local zone, real, here = GetZoneText(), GetRealZoneText(), W.MapName(W.map)
	return (zone and zone:lower() == name) or (real and real:lower() == name) or (here and here:lower() == name) or false
end

-- Whether you're in an area, by its id. `unmapped`: only counts where there is no map (a dungeon).
local function InArea(id, unmapped)
	G.readsArea = true   -- ShyQuest.lua now refreshes in every subzone too
	reads.Zone()
	local name = id and C_Map.GetAreaInfo(id)
	if not name or (unmapped and W.map ~= nil) then return false end
	return name == GetSubZoneText() or name == GetZoneText()
end

-- Parses a goto or waypoint. nil for one it can't read.
--
--   goto 1436/0,918.42,-9851.50    map/continent, then world yards (west, north)
--   goto 2521,42.82,23.41          map, then percent across and down
--   goto Mulgore,63.77,43.97       the same with the map's name
--
-- A radius in yards and one more argument can follow:
--
--   (nothing)   the step's place: arrow and pin
--   R           a task: done within R yards
--   R,0         on the way: passed within R yards, no pin
--   0           a pin without an arrow: one of several places to look
--   0,0         last resort: the arrow goes there when nothing else is left
--   -R          one of several: the arrow takes the nearest
--
-- A waypoint never has a pin. Without a radius, or with the extra argument, it's a last resort.
--
-- Fields: arrow, pin, task, nearest and low (last resort) are true or not; reach is the radius.
local function Place(element)
	local at = element.at
	if at ~= nil then return at or nil end
	element.at = false
	local list = Args(element)
	local zone = list[1]
	local first = list[2] and tonumber(list[2]:match("^%-?%d+%.?%d*"))
	local second = list[3] and tonumber(list[3]:match("^%-?%d+%.?%d*"))
	if not (zone and first and second) then return nil end
	at = {}
	local map = zone:match("^(%d+)/%d+$")
	if map then
		at.map, at.west, at.north = tonumber(map), first, second
		at.continent = W.ToWorld(at.map, 5000, 5000)
		if at.continent then
			local _, position = C_Map.GetMapPosFromWorldPos(at.continent, CreateVector2D(at.north, at.west), at.map)
			if position then
				local x, y = position:GetXY()
				at.x, at.y = math.floor(x * UNITS + 0.5), math.floor(y * UNITS + 0.5)
			end
		end
	else
		at.map = MapOf(zone)
		if not at.map then return nil end
		at.x, at.y = math.floor(first * 100 + 0.5), math.floor(second * 100 + 0.5)
		at.continent, at.north, at.west = W.ToWorld(at.map, at.x, at.y)
	end

	local radius = list[4] and tonumber(list[4]:match("^%-?%d+%.?%d*"))
	local along = list[5] ~= nil
	at.arrow, at.pin = true, true
	if element.command == "waypoint" then
		at.pin = false
		at.low = along or radius == nil or radius == 0
		at.nearest = radius ~= nil and radius < 0
		if radius and radius ~= 0 then at.reach = math.abs(radius) end
	elseif radius then
		if radius > 0 then
			at.reach = radius
			if along then at.pin = false else at.task = true end
		elseif radius < 0 then
			at.nearest = true
		elseif along then
			at.low = true
		else
			at.arrow = false
		end
	end
	element.at = at
	return at
end

-- Whether a dungeon's step waits because you're still far from it. That's for a dungeon you chose to do as you get
-- there (ns.DungeonAlong). `near` is in yards, `stay` how much more it takes to be far again. A step with no place
-- never waits.
local ALONG = { near = 500, stay = 1.3 }
function Away(step, short)
	if not (ns.DungeonAlong and ns.DungeonAlong(short)) then return false end
	local at = step.spot
	if at == nil then
		at = false
		for _, element in ipairs(step.elements) do
			local place = (element.command == "goto" or element.command == "waypoint") and Place(element)
			if place and place.continent and place.north then
				at = place
				break
			end
		end
		step.spot = at
	end
	if not at then return false end
	reads.Loose()
	local near = W.Known() and at.continent == W.continent
		and W.Between(W.north, W.west, at.north, at.west) <= ALONG.near * (step.nearby and ALONG.stay or 1)
	step.nearby = near or nil
	return not near
end

-- Whether a step is for this character at some level: numbers are taken out of its condition.
local function Ours(step)
	local cond = step.cond
	if not cond or cond == "" then return true end
	if not facts then ReadFacts() end
	return AppliesAll((cond:gsub("!?%d+", "")))
end

-- Finds the dungeons that are far from a guide. A guide holds steps for every dungeon it can be done from, even one
-- it never comes near. Those get step.far, and Wanted then needs a tick in the settings.
-- Sets guide.far (short name -> true) and guide.detours (the indexes of the dungeon steps).
function FarDetours(guide)
	local DETOUR_NEAR = 3000   -- yards from any of the guide's steps outside dungeons
	guide.far, guide.detours = false, {}
	local home, theirs, marked = {}, {}, {}
	for index = 1, #guide.raw do
		local step = Step(guide, index)
		local short, alone
		for _, element in ipairs(step.elements) do
			if element.command == "dungeon" then
				local not_, name = element.args:match("^(!?)(%w+)")
				short, alone = name, not_ == "!"
			end
		end
		if short then marked[#marked + 1] = { step, short } end
		local where = Ours(step) and home or {}
		if short and not alone then
			where = theirs[short] or {}
			theirs[short] = where
			guide.detours[#guide.detours + 1] = index
		end
		for _, element in ipairs(step.elements) do
			local at = (element.command == "goto" or element.command == "waypoint") and Place(element)
			if at and at.continent and at.north then where[#where + 1] = at end
		end
	end
	local far = {}
	for short, places in pairs(theirs) do
		local near = #places == 0
		for _, there in ipairs(places) do
			for _, here in ipairs(home) do
				if here.continent == there.continent and W.Between(here.north, here.west, there.north, there.west) <= DETOUR_NEAR then
					near = true
					break
				end
			end
			if near then break end
		end
		if not near then far[short] = true end
	end
	for _, each in ipairs(marked) do
		if far[each[2]] then each[1].far = true end
	end
	guide.far = far
end

local function Arrived(at)
	return W.Known() and at.north ~= nil and at.reach ~= nil and (at.continent == nil or at.continent == W.continent)
		and W.Between(W.north, W.west, at.north, at.west) <= math.max(at.reach, 5)
end

-- Whether you know a flight path. Part of its name is enough.
local function HasFlight(name)
	if reads.run then reads.run.ways = reads.ways end
	return Shy.Way.KnowsFlight(name)
end

-- Your rank in a skill, by the guides' name for it ("firstaid"). -1 when not learned.
local function SkillLevel(name)
	reads.Loose()
	local line = name and ns.data.routeInfo and ns.data.routeInfo.skills[name:lower()]
	local info = line and C_SkillInfo.GetSkillLineInfoByID(line)
	return info and info.rank or -1
end

-- Whether item `id` both starts `quest` and is all its turn-in takes. The answer is kept on the element.
function reads.HandsOver(element, id, quest)
	local known = element.handsOver
	if known == nil then
		known = false
		local data, item = D.Quest(quest), D.Item(id)
		for _, token in ipairs(data and data.starts or NONE) do
			if token.kind == "i" and token.id == id then known = true end
		end
		for _, token in ipairs(known and data.goals or NONE) do
			if not (token.kind == "i" and token.id == id) then known = false end
		end
		if known then
			known = false
			for _, asker in ipairs(item and item.asks or NONE) do
				if asker == quest then known = true end
			end
		end
		element.handsOver = known
	end
	return known
end

-- Whether a quest in the log can't be turned in because its item is gone, so you need another. One in the bank
-- isn't gone.
function reads.Lost(element, entry, id, quest, count)
	if count > 0 or entry.complete or entry.failed then return false end
	return reads.HandsOver(element, id, quest) and reads.Count(id, true) == 0
end

-- Judges "collect item,count,quest,objectives,flags,...": have this many of an item. Also sets element.have and
-- element.need.
--
--   quest        what the item is for. Once it's complete or turned in, so is the task. With no objectives named,
--                accepting it is enough (unless the item is gone: reads.Lost).
--   objectives   bitmask of the quest's objectives the item is for
--   flags    1   only show a count, the step doesn't wait for it
--            2   subtract what those objectives already count (times the next argument)
--            4   done when those objectives are
--            8   count the bank too
--           16   the quest being complete or turned in doesn't count
--           32   subtract for a profession or another item: name, per point, from, at least
--                (name "item": per item carried, and `from` is its id)
--           64   nothing to do while you have none
--          128   done once the bags have held it since the quest was taken, as it's used up on the way (L.Had)
--   a negative number means 3, with that many subtracted per count
local function Collect(element)
	local list = Args(element)
	local id = list[1] and tonumber(list[1]:match("^%d+"))
	if not id then return false end
	local need, quest = tonumber(list[2]) or 1, tonumber(list[3])
	local objectives, flags = tonumber(list[4]) or 0, tonumber(list[5]) or 0
	local per, profession = 1, nil
	if flags < 0 then per, profession, flags = -flags, list[6], 3 end
	local function Has(bit) return flags % (bit * 2) >= bit end
	if list[6] and Has(2) and per == 1 then per = tonumber(list[6]) or 1 end
	local from, least = 0, 0
	if Has(32) then profession, per, from, least = list[6], tonumber(list[7]) or 1, tonumber(list[8]) or 0, tonumber(list[9]) or 0 end

	local settled, counted = false, false
	if quest then
		if profession == "item" then
			need = math.max(0, need - reads.Count(from) * per)
		elseif profession then
			local skill = SkillLevel(profession)
			if skill >= 0 then need = math.max(0, need - math.max(0, skill - from) * per) end
		elseif Has(2) or Has(4) then
			local infos = C_QuestLog.GetQuestObjectives(quest) or {}
			local named, finished = 0, 0
			for i = 1, 8 do
				if objectives % (2 ^ i) >= 2 ^ (i - 1) then
					named = named + 1
					local info = infos[i]
					if info then
						if Has(2) then need = need - (info.numFulfilled or 0) * per end
						if info.finished then finished = finished + 1 end
					end
				end
			end
			counted = Has(2) and named > 0 and need <= 0
			need = math.max(0, need)
			settled = not Has(2) and named > 0 and finished == named
		end
	end
	need = math.max(math.ceil(need), least)

	local count = reads.Count(id, Has(8))
	if count == 0 and Has(64) and (list[6] ~= nil or reads.Count(id, true) == 0) then need = 0 end
	if count < need and Has(128) and L.Had(id) then count = need end
	if quest and quest > 0 then
		local entry = L.entries[quest]
		if (objectives == 0 and entry ~= nil and not reads.Lost(element, entry, id, quest, count)) or (not Has(16) and (settled or L.Done(quest) or (entry ~= nil and entry.complete))) then
			count = need
		end
	end
	element.have, element.need = math.min(count, need), need
	-- Nothing to collect is no task. But if that's because the quest counted them all, the task is done, so a step
	-- with only this line is done too.
	if need <= 0 then
		if counted and not Has(1) then return true, true end
		return false
	end
	return true, count >= need, Has(1) and "soft" or nil
end

local LATCH = {
	-- Latched tasks.
	once = { fly = true, fp = true, hs = true, home = true },
	-- Latched too, but only a task when the line has text.
	onceIfSaid = { vendor = true, trainer = true },
	-- Tasks the game can always answer for. A step with none of them is passed once you're clearly beyond it (Scan).
	hard = { accept = true, turnin = true, complete = true, xp = true, collect = true, abandon = true, train = true, skill = true },
}

-- What the checks in GuideChecks.lua get. One table, filled again for each call.
local env = {}

-- Some quests come in one version per town, and a version can be nothing but a walk to the NPC who gives another.
-- (Divine Grace from Goldshire is "Speak to Laurena in Stormwind", and Laurena has her own.) When you're nearer
-- that NPC than the walk's giver, the walk is skipped. Only if this guide has a step for the other version.
local Walk = { quests = {} }

-- Returns { to = the NPC the walk ends with, from = { the NPCs who give it }, other = the version `to` gives }, or
-- false when the quest isn't a walk: it has something to do, or taking it doesn't rule out the other.
function Walk.Of(quest)
	local known = Walk.quests[quest]
	if known ~= nil then return known end
	known = false
	local q = D.Quest(quest)
	if q and q.exclusive and #q.goals == 0 and #q.trigger == 0 then
		local ends, from = {}, {}
		for _, token in ipairs(q.ends) do
			if token.kind == "n" then ends[token.id] = true end
		end
		for _, token in ipairs(q.starts) do
			if token.kind == "n" then from[#from + 1] = token.id end
		end
		for _, other in ipairs(q.exclusive) do
			local o = D.Quest(other)
			for _, token in ipairs(o and o.starts or NONE) do
				if not known and token.kind == "n" and ends[token.id] and #from > 0 then
					known = { to = token.id, from = from, other = other }
				end
			end
		end
	end
	Walk.quests[quest] = known
	return known
end

-- The steps of a guide that accept a quest. Found in the raw text, as parsing a whole guide is slow.
function Walk.Takes(guide, quest)
	local at = guide.takesAt
	if not at then
		at = {}
		for index, raw in ipairs(guide.raw) do
			if type(raw) == "string" then
				for digits in raw:gmatch('type="accept",quest=(%d+)') do
					local id = tonumber(digits)
					at[id] = at[id] or {}
					table.insert(at[id], index)
				end
			end
		end
		guide.takesAt = at
	end
	return at[quest] or NONE
end

-- Yards to the nearest place of an NPC on your continent, or nil.
function Walk.Yards(npc)
	if not (W.continent and W.north) then return nil end
	local record = D.Npc(npc)
	local least
	for _, place in ipairs(record and record.places or NONE) do
		if not place.dungeon then
			for i = 1, #place.points - 1, 2 do
				local continent, north, west = W.ToWorld(place.map, place.points[i], place.points[i + 1])
				if continent == W.continent and north then
					local yards = W.Between(W.north, W.west, north, west)
					if not least or yards < least then least = yards end
				end
			end
		end
	end
	return least
end

function Walk.Beside(step)
	for _, tag in ipairs(step.tags) do
		if tag.name == "sticky" or tag.name == "completewith" then return true end
	end
	return false
end

-- Whether the step at `index`, which accepts `quest`, is a walk to skip now. The other version's step must be yours
-- and still to come.
function Walk.Skip(guide, quest, index)
	local walk = Walk.Of(quest)
	if not walk then return false end
	local mine = false
	for _, at in ipairs(Walk.Takes(guide, walk.other)) do
		local step = Step(guide, at)
		if step and Wanted(step) and (at > index or Walk.Beside(step)) then
			mine = true
			break
		end
	end
	if not mine then return false end
	reads.Loose()
	local there = Walk.Yards(walk.to)
	if not there then return false end
	for _, giver in ipairs(walk.from) do
		local here = Walk.Yards(giver)
		if here and here <= there then return false end
	end
	return true
end

-- Judges one element from live state. Returns one of:
--   "skip"          the whole step doesn't apply now
--   "done"          the whole step is done
--   isTask, isDone, and "soft" for a task the step doesn't wait for
local function Judge(guide, step, number, element, latched)
	local command, args = element.command, element.args
	local ids = Ids(element)
	local id = ids[1]

	if command == "accept" then
		-- "accept 731,2,729" counts as done until quest 729 is turned in.
		local list = Args(element)
		local needs = (tonumber(list[2]) or 0) % 4 >= 2 and tonumber(list[3]) or nil
		-- L.Holds is false for a failed quest, so that one is still to accept.
		local done = id ~= nil and (L.Holds(id) or L.Done(id) or (needs ~= nil and not L.Done(needs)))
		-- A class quest has a separate row on the card, which leads to the nearest giver.
		if id and not done and ns.ClassQuests and ns.ClassQuests.Takes(id) then return true, true end
		if id and not done and Walk.Skip(guide, id, step.index) then return "skip" end
		return true, done
	elseif command == "turnin" then
		if element.held and id then
			-- "turnin -414" is done when the quest isn't in the log. "turnin -414,1" also while it isn't complete.
			local entry = L.entries[id]
			if not entry or ((tonumber(Args(element)[2]) or 0) > 0 and not entry.complete) then return true, true end
		end
		return true, id ~= nil and L.Done(id)
	elseif command == "complete" then
		local list = Args(element)
		local done = id ~= nil and (ObjectiveDone(id, Objective(element), tonumber(list[3])) or (element.held == true and not L.Has(id)))
		-- An odd fourth argument only hides the step once the objective is done.
		if (tonumber(list[4]) or 0) % 2 == 1 then
			if done then return "skip" end
			return false
		end
		return true, done
	elseif command == "+" then
		-- Only you can tick this one off.
		return true, false
	elseif command == "xp" then
		local spec, flag = args:match("^([^,]*),?%s*(%-?%d*)")
		local reverse = spec:find("<", 1, true) ~= nil or (tonumber(flag) or 0) < 0
		local met = Reached(spec) == not reverse
		if flag ~= "" then
			if met then return "skip" end
			return false
		end
		return true, met
	elseif command == "maxlevel" then
		if id and L.Level() > id then return "skip" end
	elseif command == "isOnQuest" then
		if not OnAny(ids) then return "skip" end
	elseif command == "isNotOnQuest" then
		if OnAny(ids) then return "skip" end
	elseif command == "isQuestComplete" then
		local entry = id and L.entries[id]
		if not (entry and entry.complete) then return "skip" end
	elseif command == "isQuestNotComplete" then
		local entry = id and L.entries[id]
		if entry and entry.complete then return "skip" end
	elseif command == "isQuestTurnedIn" then
		if not AnyDone(ids) then return "skip" end
	elseif command == "isQuestAvailable" then
		local open = false
		for _, quest in ipairs(ids) do
			if not L.Done(quest) then open = true end
		end
		if not open then return "skip" end
	elseif command == "zoneskip" then
		-- "zoneskip A+B" skips in either zone, "zoneskip A+B,1" anywhere else.
		local list = Args(element)
		if W.map then
			local inside = false
			for zone in (list[1] or ""):gmatch("[^%+/]+") do
				if InZone(zone) then inside = true end
			end
			if inside == ((tonumber(list[2]) or 0) % 2 == 0) then return "skip" end
		end
	elseif command == "itemcount" then
		-- "itemcount 159,<20" applies with fewer than 20. No sign means at least that many.
		local list = Args(element)
		local op, eq, total = (list[2] or ""):match("([<>]?)(=?)%s*(%d+)")
		total = tonumber(total)
		if id and total then
			local count = reads.Count(id, list[3] ~= nil)
			local ok = (eq == "=" and count == total) or (op == "<" and count < total) or (op == ">" and count > total)
				or (eq == "" and op == "" and count >= total)
			if not ok then return "skip" end
		end
	elseif command == "collect" then
		return Collect(element)
	elseif command == "goto" then
		local at = Place(element)
		-- With BARE, being there counts. Otherwise Back could land on a travel step that's done again at once.
		if at and at.task then return true, latched[number] == true or (latched == BARE and Arrived(at)) end
	elseif command == "zone" then
		if InZone(args) then return "done" end
		return true, false
	elseif command == "subzone" then
		-- Flags: 1 = done once you're out of it, 2 = only counts where there is no map.
		local flags = tonumber(Args(element)[2]) or 0
		return true, InArea(id, flags % 4 >= 2) == (flags % 2 == 0)
	elseif command == "bindlocation" then
		local area = id and C_Map.GetAreaInfo(id)
		local home = GetBindLocation()
		if reads.run then reads.run.bind = home or false end
		local bound = area ~= nil and area == home
		if (tonumber(Args(element)[2]) or 0) % 2 == 1 then
			-- Flag 1: only applies when your hearthstone is set there.
			if not bound then return "skip" end
			return false
		end
		if bound then return "done" end
		return true, false
	elseif command == "abandon" then
		return true, not OnAny(ids)
	elseif command == "train" then
		if id then
			-- Flags: 1 = only hides the step once you know the spell, 2 = the other way round.
			local flags = tonumber(Args(element)[2]) or 0
			if reads.run then reads.run.spells = reads.spells end
			local met = C_SpellBook.IsSpellKnown(id) ~= (flags % 4 >= 2)
			if flags % 2 == 1 then
				if met then return "skip" end
				return false
			end
			return true, met
		end
	elseif command == "fp" then
		-- With ShyWay and the flight point errand on (Flights.lua), the route sends you, not the guide.
		local routed = ns.Flights ~= nil and not Shy.Way.missing and T.db.flights.on
		return true, latched[number] == true or routed or HasFlight(Args(element)[1])
	elseif command == "fly" and not Shy.Way.missing then
		-- With ShyWay the route plans your flights. G.Describe leaves the line out too.
		return true, true
	elseif LATCH.once[command] then
		-- A bindlocation in the same step answers for it.
		if command == "home" and Shape(step).binds then return false end
		-- With the hearthstone errand on (Hearth.lua), the route says when to use it and where to set it.
		if (command == "hs" or command == "home") and ns.Hearth ~= nil and T.db.hearth and T.db.hearth.on then return true, true end
		return true, latched[number] == true
	elseif LATCH.onceIfSaid[command] and element.text then
		return true, latched[number] == true
	else
		local check = G.checks[command]
		if check then
			reads.Loose()
			env.guide, env.step, env.number, env.latched, env.bare = guide, step, number, latched, latched == BARE
			return check(element, env)
		end
	end
	return false
end

-- Evaluate(guide, step, bare, only) returns state, parts, total (how many tasks), hard (one is in LATCH.hard).
-- States:
--   "skip"      doesn't apply right now, or has nothing to say
--   "done"      by live state, or ticked off
--   "skipped"   you skipped it, or its quests were dropped and nothing else is left
--   "todo"
-- There is a part for each element that applies, and parts.of[n] is the one for element n:
--   can       a task the step waits for
--   soft      a task it doesn't wait for
--   done
--   dropped   why its quest was dropped (see Dropped)
--   parent    the number of the task it belongs to
--
-- `bare`: live state only, without ticks and latches.
-- `only`: true when you just need the state. The parts are then a shared empty list: never write to it.
--         "scratch" when you're finished with the parts before the next Evaluate, which reuses them.
local EVAL = { none = { of = {} }, depth = 0, pools = {}, DEEPEST = 8 }
function EVAL.Part(pool, element, number, can, done, dropped, soft, parent)
	if not pool then
		return { element = element, number = number, can = can, done = done, dropped = dropped, soft = soft, parent = parent }
	end
	pool.n = pool.n + 1
	local part = pool.records[pool.n]
	if not part then
		part = {}
		pool.records[pool.n] = part
	end
	part.element, part.number, part.can, part.done, part.dropped, part.soft, part.parent = element, number, can, done, dropped, soft, parent
	return part
end
local function Evaluated(guide, step, bare, only, pool)
	local saved = Saved(guide)
	local index = step.index
	local latched = bare and BARE or saved.latched[index] or NOTHING
	local shape = Shape(step)
	local parts = pool and pool.parts or (only and EVAL.none) or { of = {} }
	local total, finished, hard, said, dropped, over = 0, 0, false, false, false, false
	for number, element in ipairs(step.elements) do
		if not element.cond or Applies(element.cond) then
			local by = Dropped(saved, element, index, guide)
			local part
			if by then
				dropped = true
				if not only then part = EVAL.Part(pool, element, number, false, false, by) end
			else
				local can, done, how = Judge(guide, step, number, element, latched)
				if can == "skip" then return "skip", parts end
				if can == "done" then can, done, over = true, true, true end
				local soft = can and (shape.soft[number] or how == "soft") or false
				if can and not soft then
					total = total + 1
					if done then finished = finished + 1 end
					if LATCH.hard[element.command] then hard = true end
				end
				if can or element.text then said = true end
				if not only then
					part = EVAL.Part(pool, element, number, can and not soft, done and true or false, nil, soft or nil, shape.parent[number])
				end
			end
			if part then
				parts[#parts + 1] = part
				parts.of[number] = part
			end
		end
	end
	if dropped and total == 0 then return "skipped", parts, 0, false end
	if not said then return "skip", parts end
	-- Live state outranks a skip.
	if over or (total > 0 and finished == total) then return "done", parts, total, hard end
	local tick = not bare and saved.done[index]
	if tick == "skip" then return "skipped", parts, total, hard end
	if tick then return "done", parts, total, hard end
	return "todo", parts, total, hard
end
local function Evaluate(guide, step, bare, only)
	if only ~= "scratch" then return Evaluated(guide, step, bare, only) end
	-- Evaluating one step can evaluate another, so there is one pool per depth.
	local depth = EVAL.depth + 1
	if depth > EVAL.DEEPEST then depth = 1 end
	local pool = EVAL.pools[depth]
	if not pool then
		pool = { parts = { of = {} }, records = {}, n = 0 }
		EVAL.pools[depth] = pool
	end
	local parts = pool.parts
	for i = #parts, 1, -1 do parts[i] = nil end
	wipe(parts.of)
	pool.n = 0
	EVAL.depth = depth
	local state, _, total, hard = Evaluated(guide, step, bare, false, pool)
	EVAL.depth = depth - 1
	return state, parts, total, hard
end

-- Choosing a guide

-- Whether the picker lists a guide for this character.
local function Listed(guide)
	return not guide.internal and AppliesAll(guide.cond) and (not guide.xprate or RateFits(guide.xprate))
end

-- Whether it can be picked for you. A careful guide only with the hardcore setting.
local function Usable(guide)
	return Listed(guide) and (not guide.careful or T.db.guide.hardcore == true)
end

-- The guide a "next" names. The same group comes first, then any usable guide with that name.
local function Linked(guide, name)
	local found = byName[guide.group .. "\\" .. name]
	if found then return found end
	for _, other in ipairs(guides) do
		if other.name == name and other ~= guide and Usable(other) then return other end
	end
end

local function FirstMap(guide)
	local raw = guide.raw[1]
	if type(raw) == "string" then return tonumber(raw:match("map=(%d+)")) end
	return type(raw) == "table" and type(raw.at) == "table" and tonumber(raw.at.map) or nil
end

-- Notes once, at level 1, where a new character began (char.began). You can pick another race's starting zone when
-- you make a character, and then that race's guides are the right ones (facts.home).
-- Only counts on a starting map apart from both continents, as you could have walked anywhere on those.
-- false: you began where your race does.
local MAINLAND = { [0] = true, [1] = true }   -- continent ids: Eastern Kingdoms, Kalimdor
function G.Began()
	if not ns.char or ns.char.began ~= nil or L.Level() > 1 or not W.Known() or not W.map or not guides then return end
	if MAINLAND[W.continent] then
		ns.char.began = false
		return
	end
	if not facts then ReadFacts() end
	local here = W.MapName(W.map)
	local own, other
	for _, guide in ipairs(guides) do
		local first = guide.default and guide.default ~= "" and not guide.careful and FirstMap(guide)
		if first and (first == W.map or (here and W.MapName(first) == here)) then
			if Applies(guide.default) then own = guide else other = other or guide end
		end
	end
	local home = false
	if not own and other then
		local alternative = other.default:match("^[^/]+")
		if alternative:find(facts.faction, 1, true) then
			for word in alternative:gmatch("%w+") do
				if word ~= facts.faction then
					home = word
					break
				end
			end
		end
	end
	ns.char.began = home
	if home then
		ReadFacts()
		ForgetApplies()
		G.chain = nil
	end
end

-- Returns this character's guides in order: the starting guide, then each "next".
function G.Chain()
	if G.chain then return G.chain end
	if not facts then ReadFacts() end
	G.Began()
	local chain, seen = {}, {}
	local start, rank
	for _, guide in ipairs(guides) do
		-- You have to pick an AoE guide yourself.
		if Usable(guide) and guide.default and Applies(guide.default) and not guide.name:find("AoE", 1, true) and not guide.careful then
			-- With a home, that race's guide goes before your own race's.
			local this = guide.low + ((facts.home and not guide.default:find(facts.home, 1, true)) and 1000 or 0)
			if not start or this < rank then start, rank = guide, this end
		end
	end
	local guide = start
	while guide and not seen[guide] do
		seen[guide] = true
		chain[#chain + 1] = guide
		local following
		for _, link in ipairs(guide.next) do
			local candidate = Linked(guide, link.name)
			if candidate and Usable(candidate) and (not link.cond or Applies(link.cond)) then
				following = candidate
				break
			end
		end
		guide = following
	end
	-- Not cached until G.Began has its answer. The map isn't known yet as you log in.
	if not ns.char or ns.char.began ~= nil or L.Level() > 1 then G.chain = chain end
	return chain
end

-- Returns the share (0 to 1) and number of a guide's quests you've started. Quests in `given` don't count, as an
-- earlier guide has them too. This guide's are added to it.
local function Started(guide, given)
	local begun, all = 0, 0
	local own = {}
	for index = 1, #guide.raw do
		local step = Step(guide, index)
		if Wanted(step) then
			for _, element in ipairs(step.elements) do
				if element.command == "accept" and (not element.cond or Applies(element.cond)) then
					local id = tonumber(element.args:match("%d+"))
					if id and not given[id] then
						own[id] = true
						all = all + 1
						if L.Has(id) or L.Done(id) then begun = begun + 1 end
					end
				end
			end
		end
	end
	for id in pairs(own) do given[id] = true end
	return all > 0 and begun / all or 0, begun
end

-- The last step you've done of a guide you're joining, or 0. At least half of the steps just before it must be done
-- too, so one quest done far ahead doesn't count. Quests an earlier guide in the chain also has don't count: you may
-- have done them there, and this guide's first quests would be passed by.
local function Frontier(guide)
	local recent, frontier = {}, 0
	local given = Asks(guide).accept
	local earlier, before = {}, {}
	for _, each in ipairs(G.Chain()) do
		if each == guide then
			earlier = before
			break
		end
		for id in pairs(Asks(each).accept) do before[id] = true end
	end
	for index = 1, #guide.raw do
		local step = Step(guide, index)
		if Wanted(step) then
			local quest = false
			for _, element in ipairs(step.elements) do
				local command = element.command
				local id = Ids(element)[1]
				if command == "accept" then
					if not (id and earlier[id]) then quest = true end
				elseif command == "turnin" or command == "complete" then
					if id and given[id] and not earlier[id] then quest = true end
				end
			end
			if quest then
				local state = Evaluate(guide, step, nil, true)
				if state == "done" or state == "todo" then
					local done = state == "done"
					local around = 0
					for _, was in ipairs(recent) do
						if was then around = around + 1 end
					end
					if done and (#recent < 3 or around * 2 >= #recent) then frontier = index end
					recent[#recent + 1] = done
					if #recent > 6 then table.remove(recent, 1) end
				end
			end
		end
	end
	return frontier
end

-- Picks a guide for you: the last in the chain with a quarter of its quests started, or else the one for your level.
local function Detect()
	local chain = G.Chain()
	local pick
	local given = {}
	for _, guide in ipairs(chain) do
		local share, begun = Started(guide, given)
		if begun >= 2 and share >= 0.25 then pick = guide end
	end
	if not pick then
		local level = L.Level()
		for _, guide in ipairs(chain) do
			if guide.high + 1 >= level then
				pick = guide
				break
			end
		end
	end
	return pick
end

-- Makes a guide the current one, at its saved step or after the Frontier.
local function Select(guide, picked)
	local state = ns.char.guide
	state.key = guide and Key(guide) or nil
	state.picked = picked or nil
	if guide then
		local saved = Saved(guide)
		if saved.start == nil then
			saved.start = Frontier(guide) + 1
			if ns.Choice and not saved.floor then ns.Choice.Joined(guide) end
		end
	end
	-- The old guide's live steps go, or an event before the next refresh would latch their tasks in the new guide.
	if guide ~= G.current then G.active = {} end
	G.current = guide
end

-- What Following and Prior found, as every refresh needs them for many guides. false means none. Links() empties it
-- when anything they read has changed: the conditions (generation), the guides, or the settings Usable reads.
local links = {}
local function Links()
	local db = T.db.guide
	if links.generation ~= generation or links.guides ~= guides or links.hardcore ~= db.hardcore or links.xprate ~= db.xprate then
		links = { generation = generation, guides = guides, hardcore = db.hardcore, xprate = db.xprate, following = {}, prior = {} }
	end
	return links
end

-- The guide after this one: the first "next" that's for you.
local function Following(guide)
	local kept = Links().following
	local found = kept[guide]
	if found == nil then
		found = false
		for _, link in ipairs(guide.next) do
			local candidate = Linked(guide, link.name)
			if candidate and Usable(candidate) and (not link.cond or Applies(link.cond)) then
				found = candidate
				break
			end
		end
		kept[guide] = found
	end
	return found or nil
end

-- The guide before this one, or nil when several lead to it.
local function Prior(guide)
	local kept = Links().prior
	local found = kept[guide]
	if found == nil then
		found = false
		for _, other in ipairs(guides) do
			if Following(other) == guide then
				if found then
					found = false
					break
				end
				found = other
			end
		end
		kept[guide] = found
	end
	return found or nil
end

-- Live steps

-- The live steps. An entry is { step, parts } with
--   side      runs beside the main step
--   manual    only you can tick it off
--   ghosts    hidden steps whose waypoints it shows
-- and more from InsertBefore for an earlier step.
G.active = {}
G.waiting = nil    -- the main step, while a side step has to be done first
G.behind = {}      -- earlier steps to do before the main one (First, Catchup), in order
G.offered = {}     -- catch-up steps too far off the way, so only marked on the map

local function Tag(step, name)
	for _, tag in ipairs(step.tags) do
		if tag.name == name and (not tag.cond or Applies(tag.cond)) then return tag.value end
	end
end

local function Side(step)
	return Tag(step, "completewith") ~= nil or Tag(step, "sticky") ~= nil
		or (ns.elusiveActive == true and ns.ElusiveGuideStep(step))
end

local function Head()
	for _, entry in ipairs(G.active) do
		if not entry.side then return entry end
	end
	return G.waiting
end

-- True when only you can tick off what's left.
local function Manual(parts)
	for _, part in ipairs(parts) do
		if part.can and not part.done and part.element.command ~= "+" then return false end
	end
	return true
end

-- The step a `with = "next"` runs beside: the next one that's for you.
local function NextWanted(guide, index)
	for later = index + 1, #guide.raw do
		if Wanted(Step(guide, later)) then return later end
	end
	return index + 1
end

-- "maxlevel 14,endOfTheGuide" jumps to that label once you're past level 14. Returns the step to jump to, or nil.
local function Leap(guide, step, labels)
	for _, element in ipairs(step.elements) do
		if element.command == "maxlevel" and (not element.cond or Applies(element.cond)) then
			local list = Args(element)
			local level, to = tonumber(list[1] and list[1]:match("%d+")), list[2] and labels[list[2]]
			if level and to and to > step.index and L.Level() > level then return to end
		end
	end
end

-- Waypoints

-- A step's places in order, each { at, part, passed, quiet = its task is done }. Also returns the index of the first
-- one added. They're added to `into`, or a new list. `pooled` is a list of records to reuse, for G.Watch's sake,
-- which runs at every pulse.
local function Ways(parts, latched, into, pooled)
	local list = into or {}
	local first = #list + 1
	for _, part in ipairs(parts) do
		local command = part.element.command
		if (command == "goto" or command == "waypoint") and not part.dropped then
			local at = Place(part.element)
			if at then
				local owner = part.parent and parts.of[part.parent]
				local passed
				if at.task then passed = part.done else passed = at.reach ~= nil and latched[part.number] == true end
				local quiet = owner ~= nil and (owner.done or owner.dropped ~= nil) or false
				local n = #list + 1
				local way = pooled and pooled[n]
				if way then
					way.at, way.part, way.passed, way.quiet = at, part, passed, quiet
				else
					way = { at = at, part = part, passed = passed, quiet = quiet }
					if pooled then pooled[n] = way end
				end
				list[n] = way
			end
		end
	end
	return list, first
end

-- The place the arrow goes to: the first that isn't passed or quiet. Of places marked "nearest" only the nearest
-- counts, and last resorts come last.
local function Leads(list)
	local nearest, least
	if W.Known() then
		for _, way in ipairs(list) do
			local at = way.at
			if at.nearest and at.arrow and not way.quiet and at.north and at.continent == W.continent then
				reads.Loose()
				local yards = W.Between(W.north, W.west, at.north, at.west)
				if not least or yards < least then nearest, least = way, yards end
			end
		end
	end
	local resort
	for _, way in ipairs(list) do
		local at = way.at
		if at.arrow and not way.quiet and not way.passed then
			if at.low or (at.nearest and nearest and way ~= nearest) then
				resort = resort or way
			else
				return way
			end
		end
	end
	return resort
end

-- Prerequisite steps
-- Steps you left undone behind the main one normally stay behind. But when a step just ahead can't be done without
-- one (its quest was never accepted, or another quest has to be turned in first), the earliest of them is shown
-- first. Steps before saved.left ("Carry on from here") don't come back this way.

local LOOK = {
	ahead = 12,  -- how many open steps ahead are checked
	reach = 80,  -- and how far on they can be, in steps
	guides = 4,  -- how many guides back WorkOnQuest looks
	lent = 40,   -- how many guides back Lent looks: enough for the whole chain
	gate = 3,    -- how many of your steps back Gate looks
}

-- In the log with objectives still to do.
local function QuestOpen(id)
	if not id or not L.Has(id) or L.Done(id) or C_QuestLog.IsComplete(id) then return false end
	local entry = L.entries[id]
	return entry ~= nil and not entry.complete and not entry.failed
end

-- In the log and ready to turn in.
local function ReadyHand(id)
	if not id or not L.Has(id) or L.Done(id) then return false end
	local entry = L.entries[id]
	return entry ~= nil and entry.complete and not entry.failed
end

-- An entry for an earlier step that goes before the main one. `catch` is why a catch-up came back. `needed` is the
-- quest a later step needs it for.
local function InsertBefore(step, parts, catch, needed)
	return { step = step, parts = parts, manual = Manual(parts), first = true, catch = catch, needed = needed }
end

-- Adds the indexes in `steps` before `limit` to `found`. Those before `left` only with `anywhere`.
local function RootsAdd(found, steps, limit, left, quest, anywhere)
	for _, index in ipairs(steps or NOTHING) do
		if index < limit and (anywhere or index >= left) then found[#found + 1] = { index, quest } end
	end
end
-- Adds to `found`, as { step index, quest }, the steps before `limit` that get a quest to where it has to be:
--   want "have"   in the log
--   want "hand"   ready to turn in
--   want "done"   turned in
--   want "open"   available
local function Roots(guide, quest, limit, found, want, depth)
	if depth > CHAIN or L.Done(quest) then return end
	local asks = Asks(guide)
	local left = Saved(guide).left or 1
	local data = D.Quest(quest)
	if want == "done" or want == "hand" then
		local entry = L.entries[quest]
		if entry and not entry.complete then RootsAdd(found, asks.complete[quest], limit, left, quest) end
		RootsAdd(found, asks.collect[quest], limit, left, quest)
		if want == "done" then RootsAdd(found, asks.turnin[quest], limit, left, quest) end
	end
	if want ~= "open" and not L.Holds(quest) then
		if data and data.minLevel > L.Level() then return end
		-- A failed quest comes back even from before saved.left.
		RootsAdd(found, asks.accept[quest], limit, left, quest, L.Failed(quest))
	end
	if L.Has(quest) or not data then return end
	-- A quest needs all of preGroup and any one of preSingle.
	for _, before in ipairs(data.preGroup or NOTHING) do
		Roots(guide, before, limit, found, "done", depth + 1)
	end
	local open = data.preSingle == nil
	for _, before in ipairs(data.preSingle or NOTHING) do
		if L.Done(before) then open = true end
	end
	if not open then
		for _, before in ipairs(data.preSingle) do
			Roots(guide, before, limit, found, "done", depth + 1)
		end
	end
end

-- A needed step that doesn't apply yet may wait on something the steps just before it do, a skill say. Returns an
-- entry for the nearest of them that's still to do, and takes back its tick.
local function Gate(guide, index)
	local saved = Saved(guide)
	local seen, behind = 0, index - 1
	while behind >= (saved.left or 1) and seen < LOOK.gate do
		local step = Step(guide, behind)
		if Wanted(step) and not Side(step) then
			seen = seen + 1
			local state, _, _, hard = Evaluate(guide, step, true, true)
			if state == "todo" and hard then
				if saved.done[behind] then
					saved.done[behind] = nil
					reads.Marked()
				end
				local now, parts = Evaluate(guide, step)
				if now == "todo" then return InsertBefore(step, parts) end
			end
		end
		behind = behind - 1
	end
end

-- The step that finishes a quest in your log, from this guide or an earlier one in the chain. It can come after the
-- turn-in in its guide, or before where you chose to carry on from (saved.left).
-- `far` is how many guides back to look (LOOK.guides).
local function WorkOnQuest(home, quest, far)
	if not QuestOpen(quest) then return nil end
	local best
	local function Try(which)
		if not which then return end
		local asks = Asks(which)
		for _, command in ipairs({ "complete", "collect" }) do
			for _, index in ipairs(asks[command][quest] or NOTHING) do
				local step = Step(which, index)
				if Wanted(step) and not Side(step) then
					local state, parts = Evaluate(which, step)
					if state == "todo" then
						for _, part in ipairs(parts) do
							local cmd = part.element.command
							local list = Ids(part.element)
							local about = cmd == "collect" and list[3] or list[1]
							if about == quest and part.can and not part.done and not part.dropped
								and (cmd == "complete" or cmd == "collect") then
								local pick = not best or index < best.step.index
									or (index == best.step.index and which == home and best.guide ~= home)
								if pick then
									best = { step = step, parts = parts, manual = Manual(parts),
										guide = which ~= home and which or nil }
								end
							end
						end
					end
				end
			end
		end
	end
	Try(home)
	local back = home
	for _ = 1, far or LOOK.guides do
		back = Prior(back)
		if not back then break end
		Try(back)
	end
	return best
end

-- Returns a step for a quest in your log that the guide turns in at step `at` or before it: its objectives if some
-- are left, or else the turn-in. Then the same for quests only an earlier guide turns in.
local function CarriedWork(guide, at)
	local saved = Saved(guide)
	if saved.held[at] and saved.start == at then return nil end
	if saved.held[at] then
		local held = Step(guide, at)
		local state, parts = Evaluate(guide, held)
		if state == "todo" and W.Known() then
			local travel = true
			for _, part in ipairs(parts) do
				if part.can and not part.done and part.element.command ~= "+" and part.element.command ~= "" then
					local cmd = part.element.command
					if cmd ~= "zone" and cmd ~= "goto" and cmd ~= "subzone" and cmd ~= "fly" and cmd ~= "hs" and cmd ~= "fp" and cmd ~= "home" then
						travel = false
					end
				end
			end
			if travel then return nil end
		end
	end
	local function Work(id)
		return QuestOpen(id) and WorkOnQuest(guide, id) or nil
	end
	-- A quest you've outgrown never leads.
	local function Owed(id)
		local data = D.Quest(id)
		return not (data and L.Outgrown(data))
	end
	-- A guide's turn-ins as { id, index }, last first. `limit` is the last step index to include.
	local function HandIns(which, limit)
		local all = which.handIns
		if not all then
			all = {}
			for id, indices in pairs(Asks(which).turnin) do
				for _, index in ipairs(indices) do all[#all + 1] = { id = id, index = index } end
			end
			table.sort(all, function(a, b)
				if a.index ~= b.index then return a.index > b.index end
				return a.id < b.id
			end)
			which.handIns = all
		end
		local hand = {}
		for _, each in ipairs(all) do
			if (not limit or each.index <= limit) and Owed(each.id) then hand[#hand + 1] = each end
		end
		return hand
	end
	local asks = Asks(guide)
	for _, entry in ipairs(L.order) do
		if entry.failed and Owed(entry.id) then
			for _, index in ipairs(asks.accept[entry.id] or NOTHING) do
				if index < at and saved.done[index] ~= "skip" then
					local accept = Step(guide, index)
					if Wanted(accept) then
						local state, parts = Evaluate(guide, accept)
						if state == "todo" then
							return { step = accept, parts = parts, manual = Manual(parts), first = true, catch = "carried" }
						end
					end
				end
			end
		end
	end
	local step = Step(guide, at)
	if Wanted(step) and not Side(step) then
		local state, parts = Evaluate(guide, step)
		if state == "todo" then
			for _, part in ipairs(parts) do
				if part.can and not part.done and part.element.command == "turnin" then
					local work = Work(Ids(part.element)[1])
					if work then return work end
				end
			end
		end
	end
	local hand = HandIns(guide, at)
	for _, each in ipairs(hand) do
		local work = Work(each.id)
		if work then return work end
	end
	for _, each in ipairs(hand) do
		if ReadyHand(each.id) then
			local handStep = Step(guide, each.index)
			if Wanted(handStep) and not Side(handStep) then
				local state, parts = Evaluate(guide, handStep)
				if state == "todo" then
					return { step = handStep, parts = parts, manual = Manual(parts) }
				end
			end
		end
	end
	local back = guide
	for _ = 1, LOOK.guides do
		back = Prior(back)
		if not back then break end
		for _, each in ipairs(HandIns(back)) do
			local id = each.id
			if QuestOpen(id) then
				local work = Work(id)
				if work then return work end
			end
			if ReadyHand(id) then
				local handStep = Step(back, each.index)
				if Wanted(handStep) and not Side(handStep) then
					local state, parts = Evaluate(back, handStep)
					if state == "todo" then
						return { step = handStep, parts = parts, manual = Manual(parts), guide = back ~= guide and back or nil }
					end
				end
			end
		end
	end
end

-- Step `at` accepts a quest that needs another first, and only an earlier guide has steps for that one. Claws from
-- the Deep comes before Reclaiming Goods (28-30), but only the 20-22 guide has it. If you skipped it there, that
-- guide's steps are lent to this one. Returns an entry for the next of them, or nil.
local function Lent(guide, at)
	local step = Step(guide, at)
	if not (step and Wanted(step) and not Side(step)) then return nil end
	local state, parts = Evaluate(guide, step)
	if state ~= "todo" then return nil end
	local asks = Asks(guide)
	for _, part in ipairs(parts) do
		local id = part.element.command == "accept" and not part.done and not part.dropped and Ids(part.element)[1]
		local data = id and not L.Has(id) and D.Quest(id)
		local quest = data and L.Before(data)
		for _ = 1, CHAIN do
			-- First handles the quests this guide has steps for.
			if not quest or asks.accept[quest] or asks.turnin[quest] then break end
			local before = D.Quest(quest)
			if not before then break end
			local work = WorkOnQuest(guide, quest, LOOK.lent)
			if work then return work end
			local command = (L.Has(quest) and "turnin") or (Startable(before, guide) and "accept") or nil
			if command then
				local back = guide
				for _ = 1, LOOK.lent do
					back = Prior(back)
					if not back then break end
					for _, index in ipairs(Asks(back)[command][quest] or NOTHING) do
						local lent = Step(back, index)
						if Wanted(lent) and not Side(lent) then
							-- You skipped it before this step needed it, so take that back. Skipping it while it's
							-- lent skips this guide's step too (G.Skip), so that can't bring it back here.
							local theirSaved = Saved(back)
							if theirSaved.done[index] == "skip" then reads.SetTick(theirSaved, index, nil) end
							local now, theirs = Evaluate(back, lent)
							if now == "todo" then
								-- Leave out what the step does for other quests.
								for _, other in ipairs(theirs) do
									local about = QUEST[other.element.command] and Ids(other.element)[1]
									if about and about ~= quest then other.dropped, other.can, other.done = ABSENT, false, false end
								end
								local entry = InsertBefore(lent, theirs, nil, quest)
								entry.guide, entry.lentFor = back, { guide = guide, index = at }
								return entry
							end
						end
					end
				end
				break
			end
			quest = L.Before(before)
		end
	end
end

local function Takes(step, quest)
	for _, element in ipairs(step.elements) do
		if element.command == "accept" and Ids(element)[1] == quest then return true end
	end
	return false
end

-- Whether you can start this quest from an item in your bags. Startable says no to those, as there's nowhere to go.
function reads.InHand(data)
	for _, token in ipairs(data.starts) do
		if token.kind == "i" and reads.Count(token.id) > 0 then return L.CanStart(data, true) end
	end
	return false
end

-- The id of that item for quest `id`, or nil.
function reads.Starter(id)
	local data = id and not L.Has(id) and D.Quest(id)
	if not (data and reads.InHand(data)) then return nil end
	for _, token in ipairs(data.starts) do
		if token.kind == "i" and reads.Count(token.id) > 0 then return token.id end
	end
end

-- Returns an entry for the earliest step before `at` that a step from there on can't be done without, or nil.
local function First(guide, at)
	local found = {}
	local seen, index = 0, at
	while index <= #guide.raw and index < at + LOOK.reach and seen < LOOK.ahead do
		if index > at then ns.Pause("scan") end
		local step = Step(guide, index)
		if Wanted(step) and not Side(step) then
			local state, parts = Evaluate(guide, step)
			if state == "todo" then
				seen = seen + 1
				for _, part in ipairs(parts) do
					local command = part.element.command
					-- Parts you can't do yet count too, as those are the ones waiting on something.
					local quest = QUEST[command] and not part.done and not part.dropped and Ids(part.element)[1]
					if quest then
						Roots(guide, quest, at, found, command == "accept" and "open" or command == "turnin" and "hand" or "have", 1)
					end
				end
			end
		end
		index = index + 1
	end
	table.sort(found, function(a, b) return a[1] < b[1] end)
	local saved = Saved(guide)
	for _, behind in ipairs(found) do
		local step = Step(guide, behind[1])
		if Wanted(step) and not Side(step) then
			local state, parts = Evaluate(guide, step)
			-- The step is ticked, but the quest it accepts failed or isn't in the log. Take the tick back.
			if state == "done" and saved.done[behind[1]] == true
				and (L.Failed(behind[2]) or (not L.Has(behind[2]) and Takes(step, behind[2])))
				and Evaluate(guide, step, true, true) == "todo" then
				saved.done[behind[1]] = nil
				state, parts = Evaluate(guide, step)
			end
			if state == "todo" then
				-- Make sure that quest is what's left to do, not something else in the step.
				for _, part in ipairs(parts) do
					local list = Ids(part.element)
					local about = QUEST[part.element.command] and list[1] or part.element.command == "collect" and list[3]
					if about == behind[2] and not part.done and not part.dropped then
						if part.element.command == "turnin" then
							local entry = L.entries[behind[2]]
							if entry and not entry.complete then
								local work = WorkOnQuest(guide, behind[2])
								if work then return work end
								break
							end
							-- Without `first`, so it isn't shown as an extra you could skip.
							return { step = step, parts = parts, manual = Manual(parts) }
						elseif part.element.command == "accept" then
							local data = D.Quest(behind[2])
							if data and not Startable(data, guide) and not reads.InHand(data) then break end
						end
						return InsertBefore(step, parts, nil, behind[2])
					end
				end
			elseif state == "skip" then
				local gate = Gate(guide, behind[1])
				if gate then return gate end
			end
		end
	end
	return Lent(guide, at)
end

-- Returns an entry for a dungeon step before `at` that's still to do, or nil. That happens when you tick a dungeon, or
-- reach its level, after the guide has passed its steps.
local function DetourBehind(guide, at)
	if guide.far == nil then FarDetours(guide) end
	local saved = Saved(guide)
	local from = math.max(saved.start or 1, saved.left or 1)
	for _, index in ipairs(guide.detours or NOTHING) do
		if index >= at then return nil end
		local step = Step(guide, index)
		if index >= from and Wanted(step) and not Side(step) then
			local state, parts = Evaluate(guide, step)
			if state == "todo" then return InsertBefore(step, parts, "dungeon") end
		end
	end
end

-- Elusive quests
-- Some quests start with an item from a creature that's hard to find, which Scanner.lua watches for. Their step runs
-- beside the guide while you still have work in the creature's zone. It leads once you've looted the item, or before
-- the guide leaves that zone for good.
--   most    how many guides ahead are checked for a way back to the zone, and how many back still count
--   stay    how many steps in the zone make a stay there. Fewer is passing through.
--   gap     how many step numbers apart they can be without ending the stay
--   left    how many steps the stay you're in must still have
--   pays    how many levels over the quest's you still get its full XP (L.Share)
--   work    what a step needs in its raw text to count as work
reads.WATCH = { most = 4, stay = 5, gap = 2, left = 3, pays = 5,
	work = { 'type="turnin"', 'type="objective"', 'type="collect"', 'type="grind"', 'type="accept"' } }

-- The indexes of a guide's steps that start an elusive quest. Only a step that both collects and accepts can, so the
-- others aren't parsed.
function reads.Scattered(guide)
	local list = guide.scattered
	if not list then
		list = {}
		for index, raw in ipairs(guide.raw or NOTHING) do
			if (type(raw) ~= "string" or (raw:find('type="accept"', 1, true) and raw:find('type="collect"', 1, true)))
				and ns.ElusiveStepStarter(Step(guide, index)) then
				list[#list + 1] = index
			end
		end
		guide.scattered = list
	end
	return list
end

-- The indexes of a guide's steps with work for you on a map. Found in the raw text, without parsing. Steps for other
-- classes and dungeons don't count.
function reads.WorkOn(guide, map)
	guide.workOn = guide.workOn or {}
	local list = guide.workOn[map]
	if not list then
		list = {}
		local here = ("map=%d,"):format(map)
		for index, raw in ipairs(guide.raw or NOTHING) do
			if type(raw) == "string" and raw:find(here, 1, true) and not raw:find("dungeon=", 1, true) then
				local works = false
				for _, word in ipairs(reads.WATCH.work) do works = works or raw:find(word, 1, true) ~= nil end
				local class, mine = false, false
				for name in raw:gmatch('class="(%a+)"') do
					class, mine = true, mine or name:upper() == L.Class()
				end
				if works and (mine or not class) then list[#list + 1] = index end
			end
		end
		guide.workOn[map] = list
	end
	return list
end

-- Whether a guide has a stay on a map from step `from` on. With `now` you're in one already, so WATCH.left more steps
-- of it are enough.
function reads.Stays(guide, map, from, now)
	local count, last, need = 0, from, now and reads.WATCH.left or reads.WATCH.stay
	for _, index in ipairs(reads.WorkOn(guide, map)) do
		if index >= from then
			if index - last > reads.WATCH.gap then count, need = 0, reads.WATCH.stay end
			count, last = count + 1, index
			if count >= need then return true end
		end
	end
	return false
end

-- Whether an elusive quest can wait: this guide still has work on its creature's map, or one of the next does while
-- the quest gives full XP. Cached until the step or the guides change.
function reads.ComesBack(guide, at, info)
	guide.comesBack = guide.comesBack or {}
	local kept, links = guide.comesBack[info.quest], Links()
	if kept and kept.at == at and kept.links == links then return kept.answer end
	local data, answer = D.Quest(info.quest), false
	local pays = data and data.level > 0 and data.level + reads.WATCH.pays or math.huge
	local maps, which = ns.ElusiveMaps(info), guide
	for hop = 0, reads.WATCH.most do
		if not which or (hop > 0 and which.low > pays) then break end
		for _, map in ipairs(maps) do
			answer = answer or reads.Stays(which, map, hop == 0 and at or 1, hop == 0)
		end
		if answer then break end
		which = Following(which)
	end
	guide.comesBack[info.quest] = { at = at, links = links, answer = answer }
	return answer
end

-- The steps before `at` that start an elusive quest, as { guide, step, info }, from this guide and the ones you played
-- before it. Cached until the step you're on, or where you started, changes.
function reads.WatchedBehind(guide, at)
	if not ns.ElusiveStepStarter then return NOTHING end   -- Scanner.lua isn't loaded
	local saved, links = Saved(guide), Links()
	local kept = guide.watchedBehind
	if kept and kept.at == at and kept.links == links and kept.start == saved.start and kept.left == saved.left then return kept end
	kept = { at = at, links = links, start = saved.start, left = saved.left }
	local which, limit = guide, at
	for _ = 0, reads.WATCH.most do
		-- A guide you never played has no start. A string is one from another session, still packed.
		local played = which == guide and saved or ns.char.guides[Key(which)]
		if type(played) ~= "table" or not (which == guide or played.start) then break end
		played = Saved(which)
		local from = math.max(played.start or 1, played.left or 1)
		for _, index in ipairs(reads.Scattered(which)) do
			if index >= from and index < limit then
				local step = Step(which, index)
				kept[#kept + 1] = { guide = which, step = step, info = ns.ElusiveStepStarter(step) }
			end
		end
		which, limit = not guide.run and Prior(which) or nil, math.huge
		if not which then break end
	end
	guide.watchedBehind = kept
	return kept
end

-- Returns an entry for an elusive quest's step that leads now, or nil. It does when you have its item, when the guide
-- is about to leave the zone for good, or when its watch ended soon after the guide passed the step.
function reads.Returned(guide, at)
	for _, each in ipairs(reads.WatchedBehind(guide, at)) do
		local which, step, quest = each.guide, each.step, each.info.quest
		local data = not L.Has(quest) and not L.Done(quest) and Wanted(step) and D.Quest(quest)
		if data then
			local held = reads.InHand(data)
			if not held and ns.ElusiveGuideStep(step) then
				reads.Zone()
				if ns.ElusiveHere(each.info) and Startable(data, which) and not reads.ComesBack(guide, at, each.info)
					and Evaluate(which, step, nil, true) == "todo" then
					ns.ElusiveChase(quest)
				end
			end
			local leaving = not held and ns.ElusiveChased(quest)
			if held or leaving or (which == guide and not Side(step) and step.index >= at - STICKY_REACH and Startable(data, which)) then
				local state, parts = Evaluate(which, step)
				if state == "todo" then
					local entry = InsertBefore(step, parts, leaving and "leaving" or nil, quest)
					entry.guide = which ~= guide and which or nil
					return entry
				end
			end
		end
	end
end

-- Adds the ones still watched for where you are to `live`, as side steps.
function reads.Watching(guide, at, live)
	for _, each in ipairs(reads.WatchedBehind(guide, at)) do
		if ns.ElusiveGuideStep(each.step) and Wanted(each.step) then
			reads.Zone()
			local state, parts = "skip", nil
			if ns.ElusiveHere(each.info) then state, parts = Evaluate(each.guide, each.step) end
			if state == "todo" then
				live[#live + 1] = { step = each.step, parts = parts, side = true, manual = Manual(parts),
					guide = each.guide ~= guide and each.guide or nil }
			end
		end
	end
end

-- What can go before the main step. Scan calls these in order, and the first one with a step leads.
local LEAD_BEFORE = { reads.Returned, CarriedWork, First, DetourBehind }

-- Catch-up
-- Earlier steps still worth doing, each for a reason:
--   carried   you have the quest (unless you've outgrown it)
--   ahead     a later step in this guide or the next few needs it
--   easy      the whole quest is behind you, but you can still take it and it's worth the walk
-- One that's on the way goes before the main step. The others within CATCH.far are only marked on the map. Never one
-- you skipped, one before saved.left, or one on another continent.
local CATCH = {
	reach = 1000,  -- in yards. A step this near is on the way if it's nearer than the main step,
	extra = 400,   -- or adds no more than this to the walk.
	near = 500,    -- When the main step has no place, one this near is on the way.
	far = 5000,    -- yards within which the others are marked on the map
	most = 12,     -- most steps marked
	stay = 1.3,    -- how much further a step can be and still count, if it was on the way last time
	rank = { carried = 1, ahead = 2, easy = 3 },
}
local LOOSE = { "complete", "collect", "turnin" }   -- what's left to do for a quest you have
local caught = {}   -- step indexes that were on the way last time

-- Returns the quest a part is for, and whether you can do the part now.
local function About(part, guide)
	local command = part.element.command
	local list = Ids(part.element)
	if command == "accept" then
		local quest = list[1]
		local data = quest and D.Quest(quest)
		return quest, quest ~= nil and not L.Holds(quest) and not L.Done(quest)
			and (data == nil or Startable(data, guide))
	end
	local quest = (command == "complete" or command == "turnin") and list[1] or command == "collect" and list[3]
	if quest and quest > 0 then
		local entry = L.entries[quest]
		return quest, entry ~= nil and not entry.failed and (command ~= "turnin" or entry.complete)
	end
end

-- Finds catch-up steps before `at`. Returns step index -> { quest -> why }.
local function Behind(guide, at)
	local saved, asks = Saved(guide), Asks(guide)
	local left = saved.left or 1
	local wanted = {}
	local function Want(index, quest, why)
		if index >= at or index < left then return end
		local quests = wanted[index]
		if not quests then
			quests = {}
			wanted[index] = quests
		end
		if not quests[quest] or CATCH.rank[why] < CATCH.rank[quests[quest]] then quests[quest] = why end
	end
	-- "carried", without the quests of steps you skipped.
	local gone = {}
	for index, tick in pairs(saved.done) do
		local skipped = tick == "skip" and type(index) == "number" and index < at and Step(guide, index)
		if skipped then
			for _, element in ipairs(skipped.elements) do
				local list = Ids(element)
				local quest = element.command ~= "accept" and asks[element.command] and list[element.command == "collect" and 3 or 1]
				if quest then gone[quest] = true end
			end
		end
	end
	for _, entry in ipairs(L.order) do
		local data = D.Quest(entry.id)
		if not gone[entry.id] and not (data and L.Outgrown(data)) then
			for _, command in ipairs(LOOSE) do
				for _, index in ipairs(asks[command][entry.id] or NOTHING) do
					-- An open quest can't be turned in yet, and CarriedWork already leads to it.
					if command ~= "turnin" or not QuestOpen(entry.id) then
						Want(index, entry.id, "carried")
					end
				end
			end
			for _, index in ipairs(entry.failed and asks.accept[entry.id] or NOTHING) do Want(index, entry.id, "carried") end
		end
	end
	-- "ahead": what every step from `at` on needs. Each found is { index, quest, want }.
	local found = {}
	local searched = { open = {}, have = {}, hand = {} }
	local function Later(list, want)
		local done = searched[want]
		for quest, steps in pairs(list) do
			if not done[quest] and steps[#steps] >= at and not L.Done(quest) and Wanted(Step(guide, steps[#steps])) then
				done[quest] = true
				local from = #found
				Roots(guide, quest, at, found, want, 1)
				for k = from + 1, #found do found[k][3] = want end
				ns.Pause("scan")
			end
		end
	end
	Later(asks.accept, "open")
	Later(asks.complete, "have")
	Later(asks.collect, "have")
	Later(asks.turnin, "hand")
	local after, seen = Following(guide), 0
	while after and seen < 3 do
		local theirs = Asks(after)
		for _, list in ipairs({ theirs.complete, theirs.collect, theirs.turnin }) do
			for quest in pairs(list) do
				if not searched.have[quest] and not theirs.accept[quest] and not L.Done(quest) then
					searched.have[quest] = true
					Roots(guide, quest, at, found, "have", 1)
					ns.Pause("scan")
				end
			end
		end
		after, seen = Following(after), seen + 1
	end
	for _, each in ipairs(found) do
		-- For a quest you only accept later, its first quests count only if you can start them now.
		local data = D.Quest(each[2])
		if not (each[3] == "open" and data and not L.Has(each[2]) and not Startable(data, guide)) then
			Want(each[1], each[2], "ahead")
		end
	end
	-- "easy"
	for quest, steps in pairs(asks.accept) do
		if steps[#steps] < at and not L.Has(quest) and not L.Done(quest) and not saved.dropped[quest] then
			local data = D.Quest(quest)
			if data and Startable(data, guide) and not L.Outgrown(data) and ns.Route.WorthOffer(data) then
				for _, index in ipairs(steps) do Want(index, quest, "easy") end
			end
			ns.Pause("scan")
		end
	end
	return wanted
end

-- Returns the entries that go before `main`, in guide order, and those only marked on the map, nearest first.
-- `needed` is the entry LEAD_BEFORE found, if any. It's always among the first.
local function Catchup(guide, main, needed)
	local onWay, offered, now = {}, {}, {}
	if needed then onWay[1] = needed end
	if not W.Known() then
		caught = now
		return onWay, offered
	end
	local at = main.step.index
	local wanted = Behind(guide, at)
	local order = {}
	for index in pairs(wanted) do order[#order + 1] = index end
	table.sort(order)
	local lead = G.Describe(guide, main.step, main.parts)
	local leadYards = lead.north and lead.continent == W.continent and W.Between(W.north, W.west, lead.north, lead.west) or nil
	for _, index in ipairs(order) do
		ns.Pause("scan")
		local step = Step(guide, index)
		if not (needed and needed.step.index == index) and Wanted(step) and not Side(step) then
			local state, parts = Evaluate(guide, step)
			local why
			for _, part in ipairs(state == "todo" and parts or NOTHING) do
				local quest, open = About(part, guide)
				local reason = quest and open and part.can and not part.done and not part.dropped and wanted[index][quest]
				if reason and (not why or CATCH.rank[reason] < CATCH.rank[why]) then why = reason end
			end
			if why then
				-- Leave out what the step does for other quests.
				for _, part in ipairs(parts) do
					local quest, open = About(part, guide)
					if quest and not part.dropped and not (open and wanted[index][quest]) then
						part.dropped, part.can, part.done = ABSENT, false, false
					end
				end
				local view = G.Describe(guide, step, parts)
				if view.north and view.continent == W.continent then
					local yards = W.Between(W.north, W.west, view.north, view.west)
					local hold = caught[index] and CATCH.stay or 1
					local near
					if leadYards then
						near = yards <= CATCH.reach * hold and (yards <= leadYards * hold
							or yards + W.Between(view.north, view.west, lead.north, lead.west) - leadYards <= CATCH.extra * hold)
					else
						near = yards <= CATCH.near * hold
					end
					local entry = InsertBefore(step, parts, why)
					entry.yards = yards
					local retake
					for _, part in ipairs(parts) do
						if part.element.command == "accept" and L.Failed(Ids(part.element)[1]) then retake = true end
					end
					if retake or near then
						now[index] = true
						onWay[#onWay + 1] = entry
					elseif yards <= CATCH.far then
						entry.first = nil
						offered[#offered + 1] = entry
					end
				end
			end
		end
	end
	caught = now
	table.sort(onWay, function(a, b) return a.step.index < b.step.index end)
	-- "easy" ones go last, so they're the first cut by CATCH.most.
	table.sort(offered, function(a, b)
		if (a.catch == "easy") ~= (b.catch == "easy") then return b.catch == "easy" end
		if (a.yards or math.huge) ~= (b.yards or math.huge) then return (a.yards or math.huge) < (b.yards or math.huge) end
		return a.step.index < b.step.index
	end)
	for i = #offered, CATCH.most + 1, -1 do offered[i] = nil end
	return onWay, offered
end

-- Scan passes steps with only these tasks once you're beyond them. Not a vendor or trainer visit, a hearthstone to
-- set, a flight path to get, or a task only you can tick off.
local TRAVEL = { ["goto"] = true, zone = true, subzone = true, fly = true, hs = true }
local function OnlyTravel(parts)
	for _, part in ipairs(parts) do
		if part.can and not part.done and not TRAVEL[part.element.command] then return false end
	end
	return true
end

-- Your position and bags can't be trusted for a few seconds after a loading screen, so Scan saves nothing until then.
local SETTLE = 3
local quietUntil = 0
local settled = true

-- Finds the live steps of a guide. Returns live, main, waiting, behind, offered (see G.active above).
--
-- A build does this over several turns: over() is true when a turn's time is up, and `s` keeps where it was. Returns
-- nil until it's done.
local function Scan(guide, s, over)
	s = s or {}
	local saved = Saved(guide)
	local labels = Labels(guide)
	-- Thaw clears the start when that step isn't in the guide any more.
	if not s.stepped and saved.start == nil then
		saved.start = Frontier(guide) + 1
		if ns.Choice and not saved.floor then ns.Choice.Joined(guide) end
	end
	local from = s.from or math.max(saved.start or 1, saved.floor or 1)
	local active, main, waiting = s.active or {}, s.main, s.waiting

	-- Whether you're beyond a step: one of the next hard steps is done, before three that aren't.
	local function Passed(index)
		local seen = 0
		for later = index + 1, #guide.raw do
			local step = Step(guide, later)
			if Wanted(step) and not Side(step) then
				local state, _, _, hard = Evaluate(guide, step, nil, true)
				if hard and (state == "done" or state == "todo") then
					if state == "done" then return true end
					seen = seen + 1
					if seen >= 3 then return false end
				end
			end
		end
		return false
	end

	-- A step's first place, or nil.
	local function At(step)
		for _, element in ipairs(step.elements) do
			local place = element.command == "goto" and Place(element)
			if place and place.north then return place end
		end
	end
	-- Whether you got to where the travel steps from `index` on lead by some other way, so they'd only send you back.
	-- You have to be in the zone of the next step with more to do than travel, and nearer to it than to this one.
	-- Being nearer isn't enough outside that zone: the way on can start at a flight master further off.
	local function Arrived(index)
		if not W.Known() then return false end
		local here = At(Step(guide, index))
		if not here then return false end
		for later = index + 1, #guide.raw do
			local step = Step(guide, later)
			if Wanted(step) and not Side(step) then
				local state, parts = Evaluate(guide, step, nil, "scratch")
				if state == "todo" and not OnlyTravel(parts) then
					local there = At(step)
					if not there or there.map ~= W.map or there.continent ~= W.continent then return false end
					local toThere = W.Between(W.north, W.west, there.north, there.west)
					return here.continent ~= W.continent or toThere < W.Between(W.north, W.west, here.north, here.west)
				end
			end
		end
		return false
	end

	local function Flies(step)
		for _, element in ipairs(step.elements) do
			if element.command == "fly" and (not element.cond or Applies(element.cond)) then return true end
		end
		return false
	end
	-- Whether a step isn't for you, so it's no reason to travel there. nil for a side step, which doesn't count.
	local function FellAway(step)
		if Side(step) then return nil end
		if not Wanted(step) then return true end
		local state = Evaluate(guide, step, nil, true)
		return state ~= "todo" and state ~= "done"
	end
	-- Whether a flight step has lost its point. Either none of the steps it takes you to are for you, or it starts from
	-- a town you never flew to. With "fly to Lakeshire" passed, "fly to Stormwind" would first send you to Lakeshire,
	-- when the route can fly you from where you are.
	local function Idle(index)
		local step = Step(guide, index)
		if not Flies(step) then return false end
		-- Check the steps up to the next travel step.
		local gone = false
		for later = index + 1, #guide.raw do
			local after = Step(guide, later)
			local fell = FellAway(after)
			if fell == false then
				local state, parts = Evaluate(guide, after, nil, "scratch")
				if state == "todo" and OnlyTravel(parts) and gone then return true end
				break
			end
			gone = gone or fell == true
		end
		-- Then find the flight before it. If that was passed without flying, you never got to this flight master.
		-- It's fine if you're in its zone anyway.
		local here = At(step)
		if not (W.Known() and here) or (here.map == W.map and here.continent == W.continent) then return false end
		for earlier = index - 1, 1, -1 do
			local before = Step(guide, earlier)
			-- An undone dungeon step doesn't count. It can come in later, and isn't what brought you here.
			if Wanted(before) and not Side(before) and not G.Dungeon(earlier, guide) then
				local state = Evaluate(guide, before, nil, true)
				if state == "todo" then return false end
				if Flies(before) then
					for number in pairs(saved.latched[earlier] or NOTHING) do
						local element = before.elements[number]
						if element and element.command == "fly" then return false end
					end
					return true
				end
			end
		end
		return false
	end

	-- Whether a side step still runs at step `index`: until its target step is behind you, or while the target runs if
	-- that's a side step too.
	local function Lasts(entry, index, depth)
		local target = entry.target
		if not target or target >= index then return true end
		for _, other in ipairs(active) do
			if other.step.index == target then return (depth or 0) < 10 and Lasts(other, index, (depth or 0) + 1) end
		end
		return false
	end

	local function Running(label, index)
		local at = labels[label]
		if not at or at >= index then return false end
		for _, entry in ipairs(active) do
			if entry.step.index == at then return Lasts(entry, index) end
		end
		return false
	end

	-- Keeps the parts of a "scratch" Evaluate.
	local function CopyParts(src)
		local out = { of = {} }
		for i = 1, #src do
			local p = src[i]
			local copy = { element = p.element, number = p.number, can = p.can, done = p.done,
				dropped = p.dropped, soft = p.soft, parent = p.parent }
			out[i] = copy
			out.of[copy.number] = copy
		end
		return out
	end

	local index = s.stepped and math.huge or (s.scanIndex or math.max(saved.start or 1, from - STICKY_REACH))
	local checked = 0
	while index <= #guide.raw do
		if over and checked >= 4 then
			checked = 0
			if over() then
				s.from, s.active, s.main, s.waiting, s.scanIndex = from, active, main, waiting, index
				return nil
			end
		end
		checked = checked + 1
		local step = Step(guide, index)
		local leap
		if Wanted(step) then
			local state, parts, total, hard = Evaluate(guide, step, nil, "scratch")
			local clobbered = false   -- `parts` was reused by another Evaluate
			-- Pass a travel step you're beyond, unless you went back to it (held).
			if state == "todo" and not hard and index >= from and not saved.held[index] and OnlyTravel(parts) then
				if Passed(index) then
					if settled then
						saved.done[index] = true
						reads.Marked()
					end
					state = "done"
				else
					clobbered = true
					if Arrived(index) or Idle(index) then
						if settled then
							saved.done[index] = true
							reads.Marked()
						end
						state = "done"
					end
				end
			end
			if state == "todo" then
				if Side(step) then
					local owned = clobbered and select(2, Evaluate(guide, step)) or CopyParts(parts)
					local with = Tag(step, "completewith")
					local target
					if with then
						target = with == "next" and NextWanted(guide, index) or labels[with]
					else
						-- A sticky step ends with the step that requires it.
						local label = Tag(step, "label")
						target = label and guide.requiredBy[label] or nil
						if target and target <= index then target = nil end
					end
					local needs = Tag(step, "requires")
					active[#active + 1] = { step = step, parts = owned, side = true, target = target, manual = Manual(owned),
						needs = needs and labels[needs] or nil, ghost = Tag(step, "hidewindow") ~= nil }
				elseif index >= from then
					local owned = clobbered and select(2, Evaluate(guide, step)) or CopyParts(parts)
					local needs = Tag(step, "requires")
					local entry = { step = step, parts = owned, manual = Manual(owned) }
					-- Waits while a side step it requires is still running.
					if needs and Running(needs, index) then waiting = entry else main = entry end
					break
				end
			elseif state == "skip" and index >= from and not Side(step) then
				leap = Leap(guide, step, labels)
			end
		end
		index = leap or index + 1
	end
	if not s.stepped then
		s.stepped, s.scanIndex, s.from, s.active, s.main, s.waiting = true, nil, from, active, main, waiting
		if over and over() then return nil end
	end
	-- ns.Turned can spread one of these over several turns too.
	s.tag, s.every = "scan", 6
	while main and s.needed == nil do
		if not s.co then s.lead = (s.lead or 0) + 1 end
		local done, found = ns.Turned(s, over, LEAD_BEFORE[s.lead], guide, main.step.index)
		if not done then return nil end
		if found or s.lead == #LEAD_BEFORE then s.needed = found or false end
		if over and over() then return nil end
	end

	local live = {}
	local head = main or waiting
	local behind, offered = {}, {}
	if main then
		local done
		done, behind, offered = ns.Turned(s, over, Catchup, guide, main, s.needed or nil)
		if not done then return nil end
		live[1] = behind[1] or main
	end
	if head and settled and saved.floor ~= head.step.index then
		saved.floor = head.step.index
		reads.Marked()
	end
	-- A step you went back to stays held until the guide is past it.
	for held in pairs(saved.held) do
		if settled and (not head or held < head.step.index) then
			saved.held[held] = nil
			reads.Marked()
		end
	end
	-- Add the side steps still running, except those waiting for another step.
	local ghosts = {}
	for _, entry in ipairs(active) do
		local ahead = not head or Lasts(entry, head.step.index)
		-- reads.Watching adds the elusive ones below, however far back they are.
		local held = head ~= nil and ns.elusiveActive == true and ns.ElusiveStepStarter(entry.step) ~= nil
		if entry.needs then
			local required = Step(guide, entry.needs)
			held = held or (main ~= nil and entry.needs == main.step.index)
				or (required ~= nil and Wanted(required) and Side(required) and Evaluate(guide, required, nil, true) == "todo")
		end
		if ahead and not held and (not head or entry.step.index < head.step.index) then
			if entry.ghost then
				ghosts[#ghosts + 1] = entry
			elseif #live < 5 then
				live[#live + 1] = entry
			end
		end
	end
	if live[1] and #ghosts > 0 then live[1].ghosts = ghosts end
	if head and ns.elusiveActive then reads.Watching(guide, head.step.index, live) end
	return live, main, waiting, behind, offered
end

-- Dungeon runs
-- Run.lua makes a guide for a dungeon you're running, which replaces yours until it's done. Saved as
-- char.guide.run = { short = the dungeon, back = your guide's key, picked = whether you picked that one }.

-- Makes the run's guide current and returns it, or nil. If a saved run's guide can't be made, the run is dropped and
-- your guide is back.
function G.RunGuide(state)
	local run = state.run
	if type(run) ~= "table" then return nil end
	local guide = ns.Run and ns.Run.Guide(run)
	if guide then
		state.key = Key(guide)
		local saved = Saved(guide)
		if saved.start == nil then saved.start = 1 end
		G.current = guide
		return guide
	end
	state.run, state.key, state.picked = nil, run.back, run.picked
end

-- Adds a guide made while you play. `fresh` clears its saved progress. Returns its key.
function G.Adopt(guide, fresh)
	local key = Key(guide)
	byName[key] = guide
	links = {}   -- a "next" may name this one
	if fresh then
		ns.char.guides[key] = nil
		thawed[key] = nil
	end
	return key
end

function G.ByKey(key)
	return key and byName and byName[key] or nil
end

-- Ends the run, clears its progress and goes back to your guide, which it returns. `say` announces it as done. `kept`
-- means you picked a guide by hand, so Run.lua doesn't put the card back in the mode the run started from.
function G.EndRun(say, kept)
	local state = ns.char.guide
	local run, guide = state.run, G.current
	state.run = nil
	if ns.Run and ns.Run.Ended then ns.Run.Ended(run, kept, say) end
	if guide and guide.run then
		ns.char.guides[Key(guide)] = nil
		thawed[Key(guide)] = nil
		if say then
			T:Print((guide.doneWords or "|cffffffff%s|r are done. Back to your guide."):format(guide.name))
			G.Cheer(guide)
		end
	end
	G.current, G.active = nil, {}
	state.key, state.picked = nil, nil
	local back = type(run) == "table" and run.back and byName[run.back]
	if back and not Usable(back) then back = nil end
	back = back or Detect()
	if back then Select(back, type(run) == "table" and run.picked or nil) end
	return back
end

-- Refreshing
-- reads.live is the record of the last refresh: what it read, what it found and where you were. While none of that
-- has changed the live steps are kept. That means the exact spot too, as the guide compares many distances from you.

-- Makes the next refresh find the live steps again.
function G.InvalidateLive()
	reads.live = nil
end

-- Whether they can be kept.
function reads.Stands()
	local read = reads.live
	local state = ns.char and ns.char.guide
	if not (read and state) or G.current ~= read.guide or state.key ~= read.key or state.run ~= read.run
		or state.picked ~= read.picked then
		return false
	end
	if G.active ~= read.active or G.waiting ~= read.waiting or G.behind ~= read.behind or G.offered ~= read.offered
		or G.finished ~= nil or not ns.Following() or (GetTime() >= quietUntil) ~= read.settled then
		return false
	end
	if W.Known() ~= read.known or W.map ~= read.map or W.north ~= read.north or W.west ~= read.west then return false end
	return reads.Same(read)
end
-- Notes where you are on a record.
function reads.Here(read)
	read.known, read.map, read.north, read.west = W.Known(), W.map, W.north, W.west
	return read
end

-- Sets the current guide and its live steps. Returns "kept" when nothing changed. In a build's turns (see Scan) it
-- returns false until it's done, and G.reading keeps where it was.
local function FindLive(over)
	local r = over and G.reading
	G.reading = nil
	local state = ns.char and ns.char.guide
	if r then
		settled = r.settled
	else
		if not facts then ReadFacts() end
		-- A new level changes which steps apply. L.Level() only changes some time after the event.
		if reads.forLevel ~= L.Level() then
			reads.forLevel = L.Level()
			ForgetApplies()
			G.chain = nil
			for _, each in ipairs(guides or NOTHING) do each.order = nil end
			if G.current then G.current.order = nil end
		end
		if reads.Stands() then return "kept" end
		reads.live = nil
		-- Only a guide you were playing is announced when it ends.
		local playing = G.current ~= nil and (#G.active > 0 or G.waiting ~= nil)
		G.active, G.waiting, G.finished, G.behind, G.offered = {}, nil, nil, {}, {}
		settled = GetTime() >= quietUntil
		if not ns.Following() then
			G.current = nil
			return
		end
		local guide = G.current
		if not guide then guide = G.RunGuide(state) end
		if not guide then
			guide = state.key and byName[state.key]
			if guide and not Usable(guide) then guide = nil end
			if guide then G.current = guide else guide = Detect() end
			if guide and guide ~= G.current then Select(guide) end
		end
		r = { guide = guide, playing = playing, settled = settled, hop = 1, read = reads.Here(reads.Begin({})) }
	end
	local guide, playing = r.guide, r.playing
	-- A finished guide leads to the next, at most four in one call.
	while r.hop <= 4 do
		if not guide then return end
		if not r.scan then
			-- Brings back the steps that waited for a level you've now reached.
			if ns.Choice and ns.Choice.Before then ns.Choice.Before(guide) end
			r.scan = {}
		end
		local live, main, waiting, behind, offered = reads.Into(r.read, Scan, guide, r.scan, over)
		if not live then
			r.guide, r.playing = guide, playing
			G.reading = r
			return false
		end
		r.scan = nil
		if main or waiting then
			G.active, G.waiting, G.behind, G.offered = live, waiting, behind, offered
			-- Only keep this for the next refresh if you didn't move during the turns.
			local read = r.read
			if r.hop == 1 and W.Known() == read.known and W.map == read.map and W.north == read.north and W.west == read.west then
				read.guide, read.key, read.run, read.picked, read.settled = guide, state.key, state.run, state.picked, settled
				read.active, read.waiting, read.behind, read.offered = live, waiting, behind, offered
				reads.live = read
			end
			return
		end
		-- An open sticky step keeps the guide current after its last main step.
		local open = {}
		for _, entry in ipairs(live) do
			if Tag(entry.step, "sticky") ~= nil then open[#open + 1] = entry end
		end
		if #open > 0 then
			G.active = open
			return
		end
		if guide.run then
			guide = G.EndRun(playing and settled)
			playing = false
		else
			local following = Following(guide)
			if not following then
				G.active = live
				-- Route.lua suggests zones from here.
				G.finished = guide
				if playing and settled then
					T:Print(("|cffffffff%s|r is done. That was your last guide. The card now shows nearby quests and zones to try.")
						:format(guide.name))
					G.Cheer(guide)
				end
				return
			end
			if playing and settled then
				T:Print(("|cffffffff%s|r is done. Next: |cffffffff%s|r."):format(guide.name, following.name))
				G.Cheer(guide)
				playing = false
			end
			-- Lets Back return to this guide from the start of the next.
			Saved(following).after = Key(guide)
			guide = following
			Select(guide, state.picked)
		end
		r.hop = r.hop + 1
	end
end

-- The notice at the top of the screen when a guide is done.
local CHEER = 8   -- seconds
function G.Cheer(guide)
	PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE)
	if Shy.Notices and Shy.Notices.Voice then
		Shy.Notices.Voice("shyquest-done", { priority = 5, hold = CHEER, icon = "Interface\\AddOns\\ShyQuest\\Media\\ShyQuest",
			title = guide.name, under = "Guide done" })
	end
end

-- fn() runs after a refresh that changed something.
G.listeners = {}
function G.OnLive(fn)
	G.listeners[#G.listeners + 1] = fn
end

-- Finds the live steps again. Every route build calls it. In turns (see Scan) it returns false until it's done.
-- G.asked goes up every time, G.stamp only when something changed: the live steps, or the steps or places ahead.
function G.Refresh(over)
	local found = FindLive(over)
	if found == false then return false end
	G.asked = (G.asked or 0) + 1
	if found == "kept" and reads.AllStand() then return true end
	-- Having nothing live twice in a row is no change either.
	local empty = G.current == nil and #G.active == 0 and G.waiting == nil and G.finished == nil and #(G.behind or NOTHING) == 0
		and #(G.offered or NOTHING) == 0
	if empty and G.empty then return true end
	G.empty = empty
	G.stamp = G.stamp + 1
	if G.held then
		G.owed = true
		return true
	end
	for _, fn in ipairs(G.listeners) do fn() end
	return true
end

-- While ShyQuest.lua builds a new route over several turns, the old route still needs the live steps it was built on.
-- So the build swaps its live steps in and out. G.Take(into) copies the live steps to a table, and G.Put(from) puts them
-- back. With `done` the build is over: they stay, and the listeners run if a refresh had to wait (G.held, G.owed).
-- `from` can then be nil to keep the ones in place.
local LIVE = { "active", "waiting", "finished", "behind", "offered", "current", "reading" }
function G.Take(into)
	for _, field in ipairs(LIVE) do into[field] = G[field] end
	if G.walk then G.walk.Take(into) end
	return into
end
function G.Put(from, done)
	if from then
		for _, field in ipairs(LIVE) do G[field] = from[field] end
		if G.walk then G.walk.Put(from) end
	end
	if not done then return end
	G.held = nil
	if G.owed then
		G.owed = nil
		for _, fn in ipairs(G.listeners) do fn() end
	end
end

-- Latches

-- Calls fn(entry) for every live step, hidden ones too.
local function EachLive(fn)
	for _, entry in ipairs(G.active) do
		fn(entry)
		if entry.ghosts then
			for _, ghost in ipairs(entry.ghosts) do fn(ghost) end
		end
	end
end

-- Fills `into` with the items the live steps count, so other changes in your bags don't refresh the guide. The value
-- is the count that matters (only crossing it changes the step), or true when every change does.
G.ITEM_LINES = { collect = true, itemcount = true, destroy = true, bankdeposit = true, bankwithdraw = true, use = true, equip = true }
function G.ItemsNow(into)
	EachLive(function(entry)
		for _, part in ipairs(entry.parts or NOTHING) do
			local element = part.element
			if G.ITEM_LINES[element.command] then
				local list = Ids(element)
				if element.command == "collect" then
					-- element.need is what's left of the number in the guide (see Collect). Two lines can want
					-- different numbers of one item.
					local id, need = list[1], element.need or tonumber(list[2]) or 0
					if id and id > 0 then into[id] = need > 0 and (into[id] == nil or into[id] == need) and need or true end
					-- `lessItem`: each of that other item lowers the need, so every change matters.
					local args = Args(element)
					local other = args[6] == "item" and tonumber(args[8])
					if other then into[other] = true end
				else
					for _, id in ipairs(list) do
						if id > 0 then into[id] = true end
					end
				end
			end
		end
	end)
	return into
end

local function Remember(saved, index, number)
	saved.latched[index] = saved.latched[index] or {}
	saved.latched[index][number] = true
	reads.Marked()
end

-- Latches the open tasks of the live steps that test(element, part, entry) is true for. Returns whether any were.
local function Latch(test)
	local guide = G.current
	if not guide then return end
	local saved, changed = Saved(guide), false
	EachLive(function(entry)
		for _, part in ipairs(entry.parts) do
			if (part.can or part.soft) and not part.done and test(part.element, part, entry) then
				Remember(saved, entry.step.index, part.number)
				changed = true
			end
		end
	end)
	if changed then ns.Refresh() end
	return changed
end
G.Latch = Latch

-- Latches every open task with this command.
function G.Happened(command)
	return Latch(function(element) return element.command == command end)
end

-- brought: how near a flight step is to the step before it, in yards, for you to be there anyway (G.Upcoming).
local FLY = { brought = 1000 }

local INN = 60   -- yards from a step's place that count as being at its inn
local function BoundHere()
	local home = GetBindLocation()
	return home ~= nil and home ~= "" and (home == GetSubZoneText() or home == GetMinimapZoneText() or home == GetZoneText())
end

-- Checks one live step for G.Watch. Sets G.watched.changed when it latched something. The places go into the same
-- tables every pulse.
local WATCHED = { list = {}, pooled = {} }
function G.WatchEntry(entry)
	local seen = G.watched
	local saved = seen.saved
	local index = entry.step.index
	local latched = saved.latched[index] or NOTHING
	local list = WATCHED.list
	for i = #list, 1, -1 do list[i] = nil end
	Ways(entry.parts, latched, list, WATCHED.pooled)
	for _, way in ipairs(list) do
		if way.at.task and way.part.can and not way.passed and Arrived(way.at) then
			Remember(saved, index, way.part.number)
			seen.changed = true
		end
	end
	-- A "home" task is done if your hearthstone is already set there. Many don't name the inn, so you have to be at it
	-- to tell.
	for _, part in ipairs(entry.parts) do
		if part.element.command == "home" and part.can and not part.done and BoundHere() then
			for _, way in ipairs(list) do
				local at = way.at
				if at.north and (at.continent == nil or at.continent == W.continent)
					and W.Between(W.north, W.west, at.north, at.west) <= INN then
					Remember(saved, index, part.number)
					seen.changed = true
					break
				end
			end
		end
	end
	-- Waypoints are passed in order.
	local lead = Leads(list)
	if lead and not lead.at.task and Arrived(lead.at) then
		Remember(saved, index, lead.part.number)
		seen.changed = true
	elseif not lead and Tag(entry.step, "loop") ~= nil then
		-- A loop step starts its round again once every waypoint is passed.
		for _, way in ipairs(list) do
			if way.passed and not way.quiet and not way.at.task and saved.latched[index] then
				saved.latched[index][way.part.number] = nil
				reads.Marked()
				seen.changed = true
			end
		end
	end
	for i = 1, #list do
		local way = list[i]
		way.at, way.part = nil, nil
		list[i] = nil
	end
end

-- Latches the places you've reached and flights you've taken. Runs at every pulse.
function G.Watch()
	local guide = G.current
	if not guide or #G.active == 0 or not W.Known() then return end
	-- Nothing to do if you haven't moved and there was no refresh. G.asked rather than G.stamp, as setting your
	-- hearthstone doesn't move the stamp.
	local seen = G.watched or {}
	G.watched = seen
	if seen.north == W.north and seen.west == W.west and seen.active == G.active and seen.asked == G.asked
		and seen.guide == guide and not UnitOnTaxi("player") then
		return
	end
	seen.north, seen.west, seen.active, seen.asked, seen.guide = W.north, W.west, G.active, G.asked, guide
	seen.saved, seen.changed = Saved(guide), false
	EachLive(G.WatchEntry)
	seen.saved = nil
	if seen.changed then ns.Refresh() end
	-- Any flight counts, as there's no telling where it lands. With ShyWay on, "fly" is never an open task.
	if UnitOnTaxi("player") then G.Happened("fly") end
end

-- Player controls

-- Rebuilds at once after a change by hand, so a second click acts on the new state. `skipped` is what G.Unskip can
-- undo. Any other change clears it.
local function Moved(skipped)
	G.skipped = skipped
	ns.RefreshNow("a guide change by hand")
end

-- `tick` is true (done), "skip" or nil. Clearing a skip brings back the quests it dropped.
local function SetTick(saved, index, tick)
	if saved.done[index] == "skip" and tick ~= "skip" then
		for quest, by in pairs(saved.dropped) do
			if by == index then saved.dropped[quest] = nil end
		end
	end
	saved.done[index] = tick
	if tick then saved.held[index] = nil end
	reads.Marked()
end
reads.SetTick = SetTick   -- for Lent, above

-- Clears a step's tick and latches, and holds it so it isn't passed again. If it's before `place`, the main step's
-- index, the guide goes back to it.
local function Reopen(saved, index, place)
	SetTick(saved, index, nil)
	saved.latched[index] = nil
	saved.held[index] = true
	if saved.start and saved.start > index then saved.start = index end
	if saved.left and saved.left > index then saved.left = index end
	if not place or index < place then saved.floor = index end
end

function G.MarkDone(index, done, guide)
	if not done then return G.BackTo(index) end
	guide = guide or G.current
	if not guide then return end
	SetTick(Saved(guide), index, true)
	Moved()
end

function G.BackTo(index)
	local guide = G.current
	if not guide or not guide.raw[index] then return false end
	local main = Head()
	Reopen(Saved(guide), index, main and main.step.index)
	Moved()
	return true
end

-- The same without rebuilding at once, so Aside.lua can call it during a build. Not for a step before saved.left.
function G.Reopen(index)
	local guide = G.current
	if not guide or not guide.raw[index] then return false end
	local saved = Saved(guide)
	if saved.left and index < saved.left then return false end
	local main = Head()
	Reopen(saved, index, main and main.step.index or saved.floor)
	ns.Refresh()
	return true
end

-- "Carry on from here": continues from this step and leaves everything before it.
function G.StartAt(index)
	if not G.current then return end
	local saved = Saved(G.current)
	saved.start, saved.floor = index, nil
	saved.left = index
	SetTick(saved, index, nil)
	saved.held[index] = true
	Moved()
end

-- Switches to a guide you picked. Ends a dungeon run.
function G.Pick(guide)
	if ns.char.guide.run then G.EndRun(false, true) end
	Select(guide, true)
	Moved()
end

-- Starts a dungeon run's guide from its first step. Run.lua sets char.guide.run first.
function G.Run(guide)
	G.Adopt(guide, true)
	Saved(guide).start = 1
	reads.Marked()
	Select(guide, true)
	Moved()
end

-- Stops a dungeon run. `kept` and the return are as for G.EndRun.
function G.StopRun(kept)
	local back = G.EndRun(false, kept)
	Moved()
	return back
end

-- Picks the guide and step for you again, without your ticks and skips. The guides after it forget their step too, so
-- each is joined by the quests you've done. Ends a dungeon run.
function G.Auto()
	if ns.char.guide.run then G.EndRun(false, true) end
	local state = ns.char.guide
	state.key, state.picked = nil, nil
	G.current, G.finished = nil, nil
	local guide = Detect()
	if guide then
		local saved = Saved(guide)
		saved.start, saved.floor, saved.left = nil, nil, nil
		reads.Marked()
		wipe(saved.done)
		wipe(saved.dropped)
		wipe(saved.held)
		local after = false
		for _, later in ipairs(G.Chain()) do
			if after then
				local kept = Saved(later)
				kept.start, kept.floor, kept.left = nil, nil, nil
			end
			if later == guide then after = true end
		end
		Select(guide)
	end
	Moved()
end

-- Clears what the conditions and settings decided. Your step stays: Catchup and DetourBehind handle steps that a
-- setting brings in behind it.
function G.Forget()
	ForgetApplies()
	G.chain = nil
	if guides then
		for _, guide in ipairs(guides) do guide.order = nil end
	end
	-- A dungeon run's guide isn't in the list.
	if G.current then G.current.order = nil end
end

-- The guides the picker lists.
function G.List()
	local list = {}
	for _, guide in ipairs(guides) do
		if Listed(guide) then list[#list + 1] = guide end
	end
	return list
end

-- Describing a step

local MARK = { accept = "pickup", turnin = "turnin", complete = "goal" }

-- Guide text has color tags ("|cSHY_FRIENDLY_...|r"). These are the theme colors they become.
local TONES = { FRIENDLY = "good", ENEMY = "bad", LOOT = "hot", PICK = "head", WARN = "alert", BUY = "alert" }
local function Colored(text)
	local colors = Shy.UI.colors
	return (text:gsub("|cSHY_(%u+)_", function(name)
		return "|cff" .. Shy.UI.Hex(colors[TONES[name] or "text"])
	end))
end

-- Colors a view's lines again for a new theme, which saves describing the step again. Returns whether any changed.
-- G.tint goes up with every theme change.
G.tint = 0
Shy:On("SHY_THEME", function() G.tint = G.tint + 1 end)
function G.Recolor(view)
	local changed = false
	for _, line in ipairs(view and view.lines or NOTHING) do
		if line.tagged then
			local text = Colored(line.tagged)
			if text ~= line.text then line.text, changed = text, true end
		end
	end
	return changed
end

local function QuestName(id)
	local quest = D.Quest(id)
	if quest and quest.name then return quest.name end
	reads.Loose()   -- the name may still be loading
	return C_QuestLog.GetTitleForQuestID(id) or ("quest " .. id)
end

-- An item's name may not be loaded yet. `awaited` lists those, so GET_ITEM_INFO_RECEIVED refreshes only for them and
-- not for every item on an auction house page. MOST is how many it keeps.
local awaited = { ids = {}, count = 0, MOST = 200 }
local function ItemName(id)
	local name = C_Item.GetItemNameByID(id)
	if name then return name end
	reads.Loose()
	if not awaited.ids[id] then
		if awaited.count >= awaited.MOST then
			wipe(awaited.ids)
			awaited.count = 0
		end
		awaited.ids[id], awaited.count = true, awaited.count + 1
	end
	C_Item.RequestLoadItemDataByID(id)
	local item = D.Item(id)
	return item and item.name ~= "" and item.name or nil
end
if Shy.Memory then
	Shy.Memory.Cache("guide: item names awaited", function()
		wipe(awaited.ids)
		awaited.count = 0
	end, function() return awaited.count end)
end

-- Commands whose text isn't shown. A macro's text is its body.
local UNSAID = { macro = true }

-- Why you can't accept a quest yet, if it's your level. If it needs another quest, First or Lent leads you to that.
local function NotYet(id)
	local data = D.Quest(id)
	if not data or L.Has(id) or L.Done(id) then return nil end
	if data.minLevel > L.Level() then return "from level " .. data.minLevel end
end

-- The text for one part of a step, or nil.
local function Words(part)
	local element = part.element
	local command, id = element.command, element.ids and element.ids[1]
	if UNSAID[command] then return nil end
	local said = element.text
	if command == "complete" and id then
		local info = (C_QuestLog.GetQuestObjectives(id) or {})[Objective(element)]
		if info and info.text and info.text ~= "" then return info.text end
		if not L.Has(id) and not L.Done(id) then return said or ("Needs " .. QuestName(id)) end
		return said or QuestName(id)
	end
	if command == "collect" then
		local need, have = element.need, element.have
		if need == nil and id then
			-- Collect hasn't run on it yet.
			need = element.ids[2] or 1
			have = math.min(need, reads.Count(id))
		end
		if not need or need <= 0 then return nil end
		if said then return ("%s (%d/%d)"):format(said, have, need) end
		return id and ("%s: %d/%d"):format(ItemName(id) or "Item", have, need) or nil
	end
	if command == "accept" and id and part.can and not part.done then
		if L.Failed(id) then return "Failed: abandon and retake " .. QuestName(id) end
		local why = NotYet(id)
		if why then return ("%s (%s)"):format(said or ("Accept " .. QuestName(id)), why) end
	end
	if said then return said end
	if command == "accept" and id then return "Accept " .. QuestName(id) end
	if command == "turnin" and id then return "Turn in " .. QuestName(id) end
	if command == "xp" and part.can then return "Grind to level " .. (element.args:match("%d+") or "?") end
	if command == "goto" and part.can then
		local at = Place(element)
		return "Go to the mark" .. (at and W.MapName(at.map) and (" in " .. W.MapName(at.map)) or "")
	end
	if command == "destroy" and id then
		local name = ItemName(id)
		return name and ("Destroy " .. name) or nil
	end
	if command == "abandon" and id then return "Abandon " .. QuestName(id) end
	if command == "skill" and part.can then
		local list = Args(element)
		-- The game's name for it ("First Aid"), not the guides' ("firstaid").
		local line = list[1] and ns.data.routeInfo and ns.data.routeInfo.skills[list[1]:lower()]
		local info = line and C_SkillInfo.GetSkillLineInfoByID(line)
		local name = info and info.name or line and C_TradeSkillUI.GetTradeSkillDisplayName(line)
		if not name or name == "" then name = list[1] or "skill" end
		return ("Get your %s to %s"):format(name, (list[2] or "?"):match("%d+") or "?")
	end
end

-- The name of the item or creature a part counts. G.Describe matches notes to it.
local function Counted(part)
	local element = part.element
	local id = element.ids and element.ids[1]
	if not (part.can or part.soft) or not id then return nil end
	if element.command == "collect" then return ItemName(id) end
	if element.command == "complete" then
		local info = (C_QuestLog.GetQuestObjectives(id) or {})[Objective(element)]
		local name = info and info.text and info.text:match("^(.-)%s*:%s*%d+%s*/%s*%d+") or nil
		if name then return (name:gsub(" slain$", "")) end
	end
end

-- Parses the "Name::1234;Other Name" of a target, mob or unitscan into a list of { name, npc }.
local function Named(element)
	local names = element.names
	if not names then
		names = {}
		for entry in element.args:gmatch("[^;]+") do
			local plain = strtrim(entry):gsub("^%+", "")
			local name, npc = plain:match("^(.-)::(%d+)$")
			name = strtrim(name or plain)
			if name ~= "" then names[#names + 1] = { name = name, npc = tonumber(npc) } end
		end
		element.names = names
	end
	return names
end

-- What an "hs" task puts on a button.
local RECALL = {
	hearthstone = 6948,   -- item
	astral = 556,         -- spell, Astral Recall
}

-- Parses "line Elwynn Forest,53.68,47.29,52.82,48.78,...", a path to draw on a map. Points are in 1/10,000 of it.
local function Trail(element)
	local trail = element.trail
	if trail == nil then
		trail = false
		local list = Args(element)
		local zone = list[1] and list[1]:gsub("^%+", "")
		local map = zone and MapOf(zone)
		if map then
			local points = {}
			for i = 2, #list - 1, 2 do
				local x, y = tonumber(list[i]), tonumber(list[i + 1])
				if x and y then
					points[#points + 1] = math.floor(x * 100 + 0.5)
					points[#points + 1] = math.floor(y * 100 + 0.5)
				end
			end
			if #points >= 4 then trail = { map = map, points = points } end
		end
		element.trail = trail
	end
	return trail or nil
end

local function Sells(npc, item)
	local record = D.Item(item)
	for _, source in ipairs(record and record.sources or NOTHING) do
		if source.kind == "v" and source.id == npc then return true end
	end
	return false
end

-- Who a step is about: the first NPC or creature it names, except one that's only in finished notes. With `task` (an
-- element number) it's one named for that task or for the whole step, so the title fits where the arrow points.
function G.Who(view, task)
	local whole
	for _, named in ipairs(view.names or NOTHING) do
		if not task or named.task == nil or named.task == task then
			local name = named.name:lower()
			local spoken, open = 0, 0
			for _, line in ipairs(view.advice or NOTHING) do
				if line.plain:find(name, 1, true) then
					spoken = spoken + 1
					if not line.done then open = open + 1 end
				end
			end
			if spoken == 0 or open > 0 then
				if not task or named.task == task then return named.name end
				whole = whole or named.name
			end
		end
	end
	return whole
end

-- Finds notes that repeat the task under them, so the two can be shown as one line. Returns:
--   folds   the task's line -> what the note adds. For "Kill Verog the Dervish for Verog's Head (north)" that's
--           { who = "Kill Verog the Dervish", verb = "Kill", names = "Verog the Dervish", aside = "north" }. For a
--           note that adds nothing ("Loot Stolen Weapon") it's { names, same = true }.
--   skip    the notes, as line -> true
function G.Folds(lines)
	local folds, skip = {}, {}
	for index, line in ipairs(lines) do
		local below = lines[index + 1]
		if line.command == "" and not line.can and line.of and below and below.number == line.of
			and (below.command == "complete" or below.command == "collect") then
			local plain = Shy.UI.PlainText(line.text)
			local verb, names, rest = plain:match("^(%a+) (.-) for (.+)$")
			if verb == "Kill" or verb == "Loot" then
				skip[line] = true
				folds[below] = { who = verb .. " " .. names, verb = verb, names = names, aside = rest:match("%((.-)%)%s*$") }
			else
				verb, names = plain:match("^(%a+) (.+)$")
				local counted = Shy.UI.PlainText(below.text):gsub("^%s*%d+/%d+%s+", ""):gsub("%s*:%s*%d+/%d+%s*$", "")
				if (verb == "Kill" or verb == "Loot") and names:lower() == counted:lower() then
					skip[line] = true
					folds[below] = { names = names, same = true }
				end
			end
		end
	end
	return folds, skip
end

-- A key for a step's task that's the same in the next build. Card.lua and GuideButtons.lua use it to put a creature's
-- button under the right count.
function G.TaskKey(view, number)
	return ("%s:%s:%s"):format(view.guide and view.guide.name or "", view.step and view.step.index or 0, number)
end

-- Tables G.Describe reuses.
local DESCRIBE = { used = {}, gone = {}, above = {}, counted = {}, ways = {}, places = {} }
local function DescribeUse(view, used, kind, id, more)
	local key = kind .. ":" .. tostring(id)
	if used[key] then return end
	used[key] = true
	local use = more or {}
	use.kind, use.id = kind, id
	view.uses[#view.uses + 1] = use
end

-- Makes the view of a step for the card, the list and the pins. `whole` keeps the parts of dropped quests. `ghosts`
-- are hidden steps whose waypoints it shows.
--   lines      the lines to show
--   actions    the quests in it
--   who        who it's about (G.Who)
--   led        the number of the task its position is for
--   targets    { name, npc, kind = "target" | "mob" | "scan", of = the task it's named for }
--   sells      ids of vendors still to visit, or nil
--   buys       ids of vendors to buy a quest item from, or nil
--   uses       { kind = "item" | "spell" | "macro", id, name, icon, body }
--   talk       { kind = "option", ids }, { kind = "first" } or { kind = "order", npc, picks }
--   fly        where a flight goes
--   binds      true when it sets your hearthstone
--   timers     { number, seconds, label }: starts when part `number` is done
--   path       waypoints still ahead, each { map, x, y, continent, north, west }
--   trails     paths to draw, each { map, points = { x, y, x, y, ... } }
--   links      { text, url }
function G.Describe(guide, step, parts, whole, ghosts)
	local view = { guide = guide, step = step, lines = {}, actions = {}, gotos = {}, targets = {}, uses = {}, talk = {},
		timers = {}, path = {}, trails = {}, links = {} }
	local counted = wipe(DESCRIBE.counted)
	local used = wipe(DESCRIBE.used)
	local who = {}
	local shape = Shape(step)

	-- Find what's gone for good: dropped parts, objectives of quests you've turned in, and the note right above one.
	-- The note goes by position, as a task that's gone has no name to match any more.
	local gone, above, note = wipe(DESCRIBE.gone), wipe(DESCRIBE.above), nil
	for _, part in ipairs(parts) do
		local element = part.element
		local command = element.command
		local quest = command == "complete" and Ids(element)[1] or command == "collect" and Ids(element)[3]
		if part.dropped or (quest and quest > 0 and L.Done(quest)) then gone[part] = true end
		-- The route shows your flights.
		if command == "fly" and not Shy.Way.missing then gone[part] = true end
		if command == "" and element.text then
			note = part
		else
			if note and IsTask(element) then above[note] = part end
			note = nil
		end
	end

	local wanted   -- the item the last collect line still needs, in lower case
	for _, part in ipairs(parts) do
		local element = part.element
		local command = element.command
		local ids = Ids(element)
		local task = above[part]
		local shown = whole or not (gone[part] or (task ~= nil and gone[task]))
		local owner = part.parent and parts.of[part.parent]
		local quiet = owner ~= nil and (owner.done or owner.dropped ~= nil)
		local text = shown and Words(part)
		if command == "collect" and ids[1] and shown then
			wanted = not part.done and (ItemName(ids[1]) or ""):lower() or nil
		end
		-- "Accept X (use the item)" right under the line for that item becomes "Use it to accept X".
		if text and command == "accept" and (wanted or not part.done) then
			local quest, item = Shy.UI.PlainText(Colored(text)):match("^Accept (.-) %(use (.-)%)$")
			local held = item and not wanted and reads.Starter(ids[1])
			if item and (item:lower() == wanted or (held and (ItemName(held) or ""):lower() == item:lower())) then
				text = "Use it to accept " .. quest
			end
		end
		if text then
			-- `tagged` is the text before its colors, for G.Recolor. `of` is the task the line belongs to. For a note
			-- that's the task under it.
			local line = { tagged = text, done = (part.can or part.soft) and part.done, can = part.can,
				soft = part.soft, mark = MARK[command], command = command, id = ids[1], spec = element.args, number = part.number,
				dropped = part.dropped, manual = command == "+" or nil,
				objective = command == "complete" and Objective(element) or nil,
				of = task and task.number or ((part.can or part.soft) and part.number) or nil }
			-- line.failed is a failed quest, which you can click on the card to abandon. Words already says so on an
			-- accept line.
			local broken = MARK[command] and not part.done and ids[1] and L.Failed(ids[1]) and ids[1] or nil
			if broken then
				line.failed = broken
				if command ~= "accept" or not part.can then
					line.tagged = line.tagged .. " |cSHY_WARN_(failed: abandon and retake)|r"
				end
			end
			-- If you can't turn it in yet and no guide step does the objectives, say what's left and where.
			local entry = command == "turnin" and not part.done and not broken and ids[1] and L.entries[ids[1]]
			if entry and not entry.complete and QuestOpen(ids[1]) and not WorkOnQuest(guide, ids[1]) then
				for index, objective in ipairs(C_QuestLog.GetQuestObjectives(ids[1]) or NOTHING) do
					if not objective.finished and objective.text and objective.text ~= "" then
						local from = ns.Route and ns.Route.From and reads.Asked(ns.Route.From, ids[1], index)
						line.tagged = line.tagged .. " |cSHY_WARN_"
							.. "(first: " .. objective.text .. (from and (", " .. from:gsub("^%u", string.lower)) or "") .. ")|r"
						break
					end
				end
			end
			line.text = Colored(line.tagged)
			if command == "link" then
				line.url = strtrim(element.args)
				view.links[#view.links + 1] = { text = Shy.UI.PlainText(line.text), url = line.url }
			end
			view.lines[#view.lines + 1] = line
		end
		local name = shown and Counted(part)
		if name then counted[#counted + 1] = { name = name:lower(), done = part.done } end

		local open = shown and not quiet
		if command == "target" or command == "mob" or command == "unitscan" then
			if open then
				-- No creatures to fight for an item the route has you buy at auction, and none we've seen not drop it.
				local wants = owner and owner.element.counts
				local item = wants and wants.kind == "i" and wants.id
				local bought = item and command ~= "target" and ns.Route and ns.Route.Bought and reads.Asked(ns.Route.Bought, item)
				for _, named in ipairs(bought and NOTHING or Named(element)) do
					-- D.Internal are kill credits, which don't exist in the world.
					if not D.Internal(named.name) and not (item and named.npc and D.Dropless(named.npc, item)) then
						view.targets[#view.targets + 1] = { name = named.name, npc = named.npc,
							kind = command == "unitscan" and "scan" or command, of = part.parent }
						if command ~= "unitscan" then who[#who + 1] = { name = named.name, task = part.parent, kind = command } end
						-- A target who sells the item the task counts is where you buy it.
						local counts = command == "target" and named.npc and owner and not owner.done and owner.element.counts
						if counts and counts.kind == "i" and Sells(named.npc, counts.id) then
							view.buys = view.buys or {}
							view.buys[#view.buys + 1] = named.npc
						end
					end
				end
			end
		elseif command == "vendor" then
			-- For the mark on their nameplate (Plates.lua).
			if open and ids[1] and not part.done then
				view.sells = view.sells or {}
				view.sells[#view.sells + 1] = ids[1]
			end
		elseif command == "use" or command == "usespell" then
			if open then
				for _, entry in ipairs(Args(element)) do
					local id, how = entry:match("^(%d+):?(%S*)")
					if id then DescribeUse(view, used, command == "use" and "item" or "spell", tonumber(id), { always = how == "p" or nil }) end
				end
			end
		elseif command == "macro" then
			if open and element.text then
				local list = Args(element)
				DescribeUse(view, used, "macro", list[1] or "Macro", { name = list[1] or "Macro", icon = tonumber(list[2]), body = element.text })
			end
		elseif command == "hs" then
			if part.can and not part.done then
				DescribeUse(view, used, "item", RECALL.hearthstone)
				DescribeUse(view, used, "spell", RECALL.astral)
			end
		elseif command == "skipgossipid" then
			if open then
				local ids = {}
				for _, arg in ipairs(Args(element)) do ids[#ids + 1] = tonumber((arg:gsub("^%+", ""))) end
				if #ids > 0 then view.talk[#view.talk + 1] = { kind = "option", ids = ids, number = part.parent } end
			end
		elseif command == "gossipoption" then
			local id = ids[1]
			if id and shown and not part.done then
				view.talk[#view.talk + 1] = { kind = "option", ids = { id }, number = part.number, task = part.can }
			end
		elseif command == "skipgossip" then
			if open then
				local list = Args(element)
				if #list <= 1 then
					view.talk[#view.talk + 1] = { kind = "first", npc = tonumber(list[1]) }
				else
					local picks = {}
					for i = 2, #list do picks[#picks + 1] = tonumber(list[i]) end
					view.talk[#view.talk + 1] = { kind = "order", npc = tonumber(list[1]), picks = picks }
				end
			end
		elseif command == "fly" then
			if part.can and not part.done and element.args ~= "" then view.fly = strtrim(element.args) end
		elseif command == "home" then
			if shown and not part.done then view.binds = true end
		elseif command == "line" then
			local trail = open and Trail(element)
			if trail then view.trails[#view.trails + 1] = trail end
		elseif command == "collect" then
			-- An item that starts a quest gets a button to use it.
			local list = Args(element)
			local quest = tonumber(list[3])
			if open and ids[1] and quest and quest > 0 and (tonumber(list[4]) or 0) == 0 and not L.Has(quest) and not L.Done(quest) then
				DescribeUse(view, used, "item", ids[1])
			end
		end
		local timer = shape.timer[part.number]
		if timer and part.can then
			view.timers[#view.timers + 1] = { number = part.number, seconds = timer[1], label = timer[2], done = part.done }
		end
		if MARK[command] and ids[1] and not part.dropped then
			local id = ids[1]
			view.actions[#view.actions + 1] = { kind = MARK[command], id = id, title = QuestName(id), done = part.done,
				level = (D.Quest(id) or L.entries[id] or NOTHING).level or 0 }
		end
	end
	-- A note is done once everything it names that the step counts is.
	local advice = {}
	for _, line in ipairs(view.lines) do
		if not line.can and not line.soft then
			local plain = Shy.UI.PlainText(line.text):lower()
			local named, open = 0, 0
			for _, thing in ipairs(counted) do
				if plain:find(thing.name, 1, true) then
					named = named + 1
					if not thing.done then open = open + 1 end
				end
			end
			if named > 0 and open == 0 then line.done = true end
			advice[#advice + 1] = { plain = plain, done = line.done }
		end
	end
	view.names, view.advice = who, advice

	-- The hidden steps' waypoints come first, then the step's.
	local saved = Saved(guide)
	local ways = wipe(DESCRIBE.ways)
	for _, ghost in ipairs(ghosts or NOTHING) do
		Ways(ghost.parts, saved.latched[ghost.step.index] or NOTHING, ways)
	end
	local _, own = Ways(parts, saved.latched[step.index] or NOTHING, ways)
	-- line.at is where to do that task (R.Aim in Route.lua).
	local places = wipe(DESCRIBE.places)
	for i = own, #ways do
		local task = ways[i].part.parent
		if task and not places[task] and ways[i].at.north then places[task] = ways[i].at end
	end
	for _, line in ipairs(view.lines) do line.at = places[line.number] end
	local lead = Leads(ways)
	local at = lead and lead.at
	for i = own, #ways do
		if ways[i] == lead then view.led = lead.part.parent end
	end
	view.who = G.Who(view, view.led)
	for _, way in ipairs(ways) do
		view.gotos[#view.gotos + 1] = { at = way.at, reached = way.passed }
		if way.at.arrow and not way.quiet and not way.passed and way.at.x then
			view.path[#view.path + 1] = way.at
		end
		-- Without one for the arrow, use the first place still open.
		if not lead and not at and not way.quiet and not way.passed then at = way.at end
	end
	-- When all are passed, use the last.
	at = at or (ways[#ways] and ways[#ways].at)
	-- If all that's left is to accept quests from items in your bags, there's nowhere to go. The step gets no place,
	-- and view.deed is what the card and the arrow say instead.
	local starts
	for _, part in ipairs(parts) do
		if part.can and not part.done and not part.dropped and IsTask(part.element) then
			local item = part.element.command == "accept" and reads.Starter(Ids(part.element)[1])
			if not item then
				starts = false
				break
			end
			starts = starts or { item = item, quest = Ids(part.element)[1] }
		end
	end
	if starts then
		at, view.path = nil, {}
		for _, line in ipairs(view.lines) do line.at = nil end
		DescribeUse(view, used, "item", starts.item)
		local item = ItemName(starts.item)
		view.deed = { picture = "!", title = "Accept " .. QuestName(starts.quest),
			text = item and ("Use %s from your bags"):format(item) or "Use it from your bags" }
	end
	if at then
		view.map, view.north, view.west, view.continent = at.map, at.north, at.west, at.continent
		view.x, view.y = at.x, at.y
	end
	-- Guides put a boat step where the boat stops, out in the water. Move it to where you board, on the pier. If
	-- you're already on the other side, move it to where the boat lands, or you'd be sent across to sail back.
	-- For a step ahead, G.standing is the continent the steps before it leave you on.
	local standing = G.standing or W.continent
	local far = view.north and standing and view.continent ~= standing
	for _, line in ipairs(view.north and view.lines or NOTHING) do
		local landing, boarding
		local zone = line.command == "zone" and line.can and not line.done and MapOf(strtrim(line.spec or ""))
		if zone then landing, boarding = G.RideInto(view, zone) end
		-- The continent it takes you to, for the steps after it (upcoming.Add).
		if not far and landing then view.lands = landing.world end
		local onto = (far and landing and landing.world == standing and landing) or (not far and boarding)
		if onto and onto.x then
			-- The pier goes on the step's map. The landing goes on the zone's, as its data can name another map that
			-- reaches as far.
			local x, y
			if onto == boarding then
				x, y = W.ToMap(view.map, onto.world, onto.north, onto.west)
			elseif onto.map ~= zone then
				x, y = W.ToMap(zone, onto.world, onto.north, onto.west)
				if x then view.map = zone end
			end
			if x then
				view.x, view.y = x, y
			else
				view.map, view.x, view.y = onto.map, math.floor(onto.x * UNITS + 0.5), math.floor(onto.y * UNITS + 0.5)
			end
			view.north, view.west, view.continent, view.up = onto.north, onto.west, onto.world, onto.up
			if line.at then
				local at = {}
				for key, value in pairs(line.at) do at[key] = value end
				at.map, at.x, at.y, at.continent, at.north, at.west, at.up = view.map, view.x, view.y, view.continent, view.north, view.west, view.up
				line.at = at
			end
			break
		end
	end
	return view
end

local RIDE_NEAR = 60   -- yards. A step this near a ride's start is for that ride.
-- Whether a ride lands on a zone's map. Goes by the position, as zone maps overlap: Auberdine's docks are listed under
-- Felwood.
function G.LandsOn(to, map)
	if to.map == map then return true end
	local x, y = W.ToMap(map, to.world, to.north, to.west)
	return x ~= nil and x >= 0 and x <= UNITS and y >= 0 and y <= UNITS
end
-- For the ride from a step's place to a zone, returns where it lands and where you board. nil if your side has none.
function G.RideInto(view, map)
	if not (map and Shy.Way.Rides) then return nil end
	if reads.run then reads.run.ways = reads.ways end
	local side = (UnitFactionGroup("player") or ""):sub(1, 1)
	for _, ride in ipairs(Shy.Way.Rides()) do
		local from, to = ride.from, ride.to
		if to.x and G.LandsOn(to, map) and from.world == view.continent and (ride.whose == "" or side == "" or ride.whose:find(side, 1, true))
			and (from.north - view.north) ^ 2 + (from.west - view.west) ^ 2 <= RIDE_NEAR * RIDE_NEAR then
			return to, from
		end
	end
end

-- The short name of the dungeon a step is for, or nil. `guide` is the current one unless given.
function G.Dungeon(index, guide)
	guide = guide or G.current
	local step = guide and Step(guide, index)
	for _, element in ipairs(step and step.elements or {}) do
		if element.command == "dungeon" then return (element.args:match("^(%w+)")) end
	end
end

-- The short name of the dungeon a quest is for, or nil: the one whose steps accept it, in any guide. Read once, and
-- only steps whose raw text names a dungeon are parsed.
do
	local taken
	function G.DungeonOf(id)
		if not guides then return nil end
		if not taken then
			taken = {}
			for _, guide in ipairs(guides) do
				for index, raw in ipairs(guide.raw) do
					if type(raw) ~= "string" or raw:find("dungeon=", 1, true) then
						local step = G.lib.Read(raw, index)
						local short
						for _, element in ipairs(step.elements) do
							if element.command == "dungeon" then short = element.args:match("^(%w+)") end
						end
						for _, element in ipairs(short and step.elements or NOTHING) do
							local quest = element.command == "accept" and Ids(element)[1]
							if quest then taken[quest] = short end
						end
					end
				end
			end
		end
		return taken[id]
	end
end

-- Returns view, state for a step of the current guide. The view also has:
--   number    the step number to show
--   skipped   for a skipped step, the step whose skip caused it
--   absent    true when no skip did: its quest isn't available
function G.View(index)
	local guide = G.current
	local step = guide and Step(guide, index)
	if not step then return nil end
	if not Wanted(step) then return nil, "hidden" end
	local state, parts = Evaluate(guide, step)
	if state == "skip" then return nil, "skip" end
	local view = G.Describe(guide, step, parts, state == "skipped")
	view.number = G.Number(index)
	if state == "skipped" then
		view.skipped = index
		if Saved(guide).done[index] ~= "skip" then
			for _, part in ipairs(parts) do
				if part.dropped == ABSENT then
					view.absent = true
					break
				elseif part.dropped then
					view.skipped = part.dropped
					break
				end
			end
		end
	end
	return view, state
end

-- An entry for any step of the current guide that's still to do, or nil. For R.TakeStep in Route.lua, when you pick a
-- step the guide isn't on.
function G.Entry(index)
	local guide = G.current
	local step = guide and Step(guide, index)
	if not step or not Wanted(step) then return nil end
	local state, parts = Evaluate(guide, step)
	if state ~= "todo" then return nil end
	return { guide = guide, step = step, parts = parts }
end

-- The state (see Evaluate) of a step of the current guide, or nil when it isn't for you.
function G.State(index)
	local guide = G.current
	local step = guide and Step(guide, index)
	if not step or not Wanted(step) then return nil end
	return (Evaluate(guide, step, nil, true))
end

-- The view of a step in any state, for searching its text. nil when it isn't for you.
function G.Read(index)
	local guide = G.current
	local step = guide and Step(guide, index)
	if not step or not Wanted(step) then return nil end
	local _, parts = Evaluate(guide, step)
	return G.Describe(guide, step, parts, true)
end

-- To save a step, use its guide's key and its id, which survives an update of the guide. G.StepOf gives the index an
-- id has now, or nil if the step is gone.
function G.KeyOf(guide)
	return guide and Key(guide) or nil
end
function G.StepId(index, guide)
	guide = guide or G.current
	return guide and IdOf(guide, index) or nil
end
function G.StepOf(id, guide)
	guide = guide or G.current
	return guide and id ~= nil and Whereabouts(guide)[id] or nil
end

-- How many steps the current guide has.
function G.Count()
	return G.current and #G.current.raw or 0
end

-- Steps ahead
-- G.Upcoming(count) returns the views of the next steps with a place, the live one first.
--   G.Upcoming(count)               a new list
--   G.Upcoming(count, into)         fills your list
--   G.Upcoming(count, false)        the cached list, so don't write to it
--   G.Upcoming(count, false, over)  in a build's turns (see Scan). nil until it's done.
--
-- They come from one walk down the guide, kept in upcoming.run until something it read changes. Asking for more
-- steps carries on from where it stopped.
G.stamp = 0
G.asked = G.asked or 0
local upcoming = { stamp = -1, lists = {}, now = { behind = {} } }
-- The walk's part of G.Take and G.Put.
function upcoming.Take(into)
	into.walk, into.walkStamp, into.walkLists = upcoming.run, upcoming.stamp, upcoming.lists
end
function upcoming.Put(from)
	upcoming.run, upcoming.stamp, upcoming.lists = from.walk, from.walkStamp or -1, from.walkLists or {}
end
G.walk = upcoming

-- Fills `start` with where the walk begins: the leading live step, the earlier steps to do first (behind), and the
-- step to go on from (from).
function upcoming.Start(start)
	local guide, main = G.current, G.active[1]
	start.guide, start.main, start.index, start.of, start.side, start.first = guide, main ~= nil, nil, nil, nil, nil
	start.from, start.floor = nil, nil
	local behind = start.behind
	wipe(behind)
	if not guide or not main then return start end
	start.index, start.of, start.side, start.first = main.step.index, main.guide or false, main.side or false, main.first or false
	if main.side then return start end
	local from = main.step.index
	-- If an earlier guide's step leads, its index means nothing in this one. Go on from this guide's first live step.
	if main.guide then
		for _, entry in ipairs(G.active) do
			if not entry.guide and not entry.side then
				from = entry.step.index
				break
			end
		end
	end
	if main.first then
		start.floor = Saved(guide).floor or false
		from = start.floor or from
		for i, entry in ipairs(G.behind) do behind[i] = entry.step.index end
	end
	start.from = from
	return start
end

-- Whether a walk is still right: it would start from the same step, and nothing it read has changed.
function upcoming.Same(run)
	if not reads.Same(run) then return false end
	local was, now = run.start, upcoming.Start(upcoming.now)
	if was.guide ~= now.guide or was.main ~= now.main or was.index ~= now.index or was.of ~= now.of
		or was.side ~= now.side or was.first ~= now.first or was.from ~= now.from or was.floor ~= now.floor
		or #was.behind ~= #now.behind then
		return false
	end
	for i, index in ipairs(now.behind) do
		if was.behind[i] ~= index then return false end
	end
	return true
end

-- Whether nothing on a record (see `reads`) has changed.
function reads.Same(run)
	if run.loose then return false end
	if run.stamp ~= L.stamp or run.version ~= L.version or run.level ~= L.Level() or run.applies ~= generation
		or run.marked ~= reads.marked or run.applied ~= reads.applied or run.drops ~= D.dropsVersion
		or run.tint ~= G.tint or run.missing ~= (Shy.Way.missing == true) or run.continent ~= W.continent
		or run.trivial ~= C_Minimap.IsFilteredOut(Enum.MinimapTrackingFilter.TrivialQuests) then
		return false
	end
	if run.xp ~= nil and run.xp ~= UnitXP("player") then return false end
	if run.zone and (run.zone ~= (W.map or 0) or run.zoneText ~= GetZoneText() or run.realText ~= GetRealZoneText()
		or run.subText ~= GetSubZoneText()) then
		return false
	end
	if run.bind ~= nil and run.bind ~= (GetBindLocation() or false) then return false end
	if run.till and time() >= run.till then return false end
	for id, was in pairs(run.done or NOTHING) do
		if (C_QuestLog.IsQuestFlaggedCompleted(id) == true) ~= was then return false end
	end
	for _, ask in ipairs(run.asks or NOTHING) do
		if ask[1](ask[2], ask[3]) ~= ask[4] then return false end
	end
	if run.spells ~= nil and run.spells ~= reads.spells then return false end
	if run.ways ~= nil and run.ways ~= reads.ways then return false end
	local items = run.items
	for i = 1, #items, 3 do
		if C_Item.GetItemCount(items[i], items[i + 1]) ~= items[i + 2] then return false end
	end
	return true
end

function G.Upcoming(count, into, over)
	local Walk = upcoming.Walk
	local run = upcoming.run
	-- The route, the card and the maps all ask in the same refresh, so check that first.
	local fresh = run ~= nil and upcoming.stamp == G.stamp and run.guide == G.current and run.main == G.active[1]
		and run.tint == G.tint
	if not fresh and not (run and upcoming.Same(run)) then
		for _, list in pairs(upcoming.lists) do wipe(list) end
		run = Walk(nil, 0)
		upcoming.run = run
	end
	upcoming.stamp = G.stamp
	run.main = G.active[1]
	local kept = upcoming.lists[count]
	if not kept then
		kept = {}
		upcoming.lists[count] = kept
	end
	if #kept == 0 then
		if #run.out < count then Walk(run, count, over) end
		if #run.out < count and not run.ended and over then return nil end
		for i = 1, math.min(count, #run.out) do kept[i] = run.out[i] end
	end
	if into == false then return kept end
	local out = into and wipe(into) or {}
	for i, view in ipairs(kept) do out[i] = view end
	return out
end
-- Whether a flight is all that's left of a step.
function G.OnlyFlies(view)
	local any = false
	for _, line in ipairs(view.lines) do
		if not line.done then
			if line.command ~= "fly" then return false end
			any = true
		end
	end
	return any
end

-- Adds a step to run.out if it's still to do and has a place.
function upcoming.Add(run, index, count)
	local out, main = run.out, run.main
	G.standing = run.standing
	local outer = reads.run
	reads.run = run
	local ok, view, state = pcall(G.View, index)
	reads.run = outer
	-- A walk inside another record isn't noted on that one, so it can't be compared.
	if outer then outer.loose = true end
	G.standing = nil
	if not ok then error(view, 0) end
	if not (view and state == "todo" and view.north and #view.lines > 0 and #out < count) then return end
	-- Leave out a flight that starts far from where the step before it leaves you. You wouldn't walk there to board,
	-- as the route flies you from where you are. The first step is measured from you instead, unless it's the live
	-- one, which the route leads you to.
	local before = out[#out]
	local c, n, w
	if before then
		c, n, w = before.continent, before.north, before.west
	elseif not (index == main.step.index and not main.guide) and W.Known() then
		c, n, w = W.continent, W.north, W.west
	end
	if n and G.OnlyFlies(view) then
		if not before then run.loose = true end
		if c ~= view.continent or W.Between(n, w, view.north, view.west) > FLY.brought then return end
	end
	out[#out + 1] = view
	run.standing = view.lands or view.continent or run.standing
end

-- Walks down the guide until it has `count` views. Starts a new walk without `run`, or carries on with that one.
-- `run` is also a record of what it read (see `reads`), and has:
--   out        the views found
--   guide      the current guide, and main its leading live step, when it began
--   start      from upcoming.Start
--   standing   the continent the steps so far leave you on
--   behind     the next of G.behind to add, nil when there are none left
--   at, last   the next step to look at, and the last one it will
--   ended      true when there are no more
function upcoming.Walk(run, count, over)
	local Add = upcoming.Add
	if not run then
		local guide, main = G.current, G.active[1]
		run = reads.Begin({ out = {}, guide = guide, main = main, standing = W.continent, behind = 1,
			start = upcoming.Start({ behind = {} }) })
		if not guide or not main or main.side then
			run.ended = true
			return run
		end
		if not main.first then run.behind = nil end
		local from = run.start.from
		run.at, run.last = from, math.min(#guide.raw, from + 60)
	end
	if run.ended then return run end
	local out = run.out
	while run.behind and #out < count do
		local entry = G.behind[run.behind]
		if not entry then
			run.behind = nil
		else
			run.behind = run.behind + 1
			Add(run, entry.step.index, count)
			if over and #out < count and over() then return run end
		end
	end
	while #out < count and run.at <= run.last do
		local index = run.at
		run.at = index + 1
		Add(run, index, count)
		if over and #out < count and run.at <= run.last and over() then return run end
	end
	if run.at > run.last and not run.behind then run.ended = true end
	return run
end

-- The same views as G.Upcoming, from a separate walk that isn't cached.
function G.Ahead(count)
	return upcoming.Walk(upcoming.Walk(nil, 0), count).out
end

-- Whether one of the next `count` steps brings you back within `reach` yards of a point. Counts steps still to do and
-- steps that wait on something. `seen` has step indexes to leave out, as index -> true.
local COMES = { accept = 1, turnin = 1, complete = 1, collect = 3 }   -- which of the command's ids is the quest
function G.ComesBack(north, west, reach, count, seen)
	local guide, main = G.current, G.active[1]
	if not guide or not main or main.side then return false end
	local from = main.first and Saved(guide).floor or main.step.index
	for index = from + 1, math.min(#guide.raw, from + count) do
		local step = Step(guide, index)
		local state = Wanted(step) and not Side(step) and Evaluate(guide, step, nil, true)
		if state == "skip" or (state == "todo" and not (seen and seen[index])) then
			-- A waiting step is over once all its quests are turned in.
			local open, near = state == "todo", false
			for _, element in ipairs(step.elements) do
				local quest = COMES[element.command] and Ids(element)[COMES[element.command]]
				if quest and quest > 0 and not L.Done(quest) then open = true end
				local at = element.command == "goto" and Place(element)
				if at and at.north and at.continent == W.continent and W.Between(north, west, at.north, at.west) <= reach then near = true end
			end
			if open and near then return true end
		end
	end
	return false
end

-- G.Places(count, over) lists where the guide goes next, up to `count` steps that have a place and are still to do or
-- waiting. Lighter than G.Upcoming, for planning travel (Hearth.lua, and R.Passing in Route.lua). Each is:
--   index, continent, north, west
--   tasks      what there is to do, each { quest, objective, counts = item id } or { item, need }. tasks.people is
--              true when there's a quest to accept or turn in.
--   carried    true when you fly or hearth on from there
-- The list is cached until G.stamp moves, so don't write to it. In a build's turns (see Scan) it's nil until done.
local PLACES = { kept = {}, going = {} }   -- finished and unfinished lists: count -> { stamp, guide, from, list, read }
-- The auctioneer who sells everything a step needs, as text to compare, or false.
function PLACES.AuctionAt(tasks)
	local at = ns.Stock.At(tasks)
	return at and (at.continent .. ":" .. at.north .. ":" .. at.west) or false
end
function PLACES.Lay(guide, from, count, out)
	for index = from, math.min(#guide.raw, from + count * 4) do
		if (index - from) % 4 == 3 then ns.Pause("places") end
		local step = Step(guide, index)
		local state = Wanted(step) and not Side(step) and Evaluate(guide, step, nil, true)
		if state == "todo" or state == "skip" then
			local open, at, tasks, carried = state == "todo", nil, {}, nil
			for _, element in ipairs(step.elements) do
				local quest = COMES[element.command] and Ids(element)[COMES[element.command]]
				if quest and quest > 0 and not L.Done(quest) then open = true end
				if element.command == "complete" and quest then
					local counts = element.counts
					tasks[#tasks + 1] = { quest = quest, objective = Objective(element), counts = counts and counts.kind == "i" and counts.id or nil }
				elseif element.command == "collect" and Ids(element)[1] then
					tasks[#tasks + 1] = { item = Ids(element)[1], need = tonumber(Args(element)[2]) }
				elseif element.command == "fly" or element.command == "hs" then
					carried = true
				elseif element.command == "accept" or element.command == "turnin" then
					tasks.people = true
				end
				local place = not at and element.command == "goto" and Place(element)
				if place and place.north then at = place end
			end
			-- If you'd buy all of it at auction, the place is the auctioneer (Stock.lua).
			at = ns.Stock and reads.Asked(PLACES.AuctionAt, tasks) and ns.Stock.At(tasks) or at
			if open and at then
				out[#out + 1] = { index = index, continent = at.continent, north = at.north, west = at.west, tasks = tasks, carried = carried }
				if #out >= count then break end
			end
		end
	end
end
function G.Places(count, over)
	local guide, main = G.current, G.active[1]
	if not guide or not main or main.side then return {} end
	local from = main.first and Saved(guide).floor or main.step.index
	local kept = PLACES.kept[count]
	if kept and kept.stamp == G.stamp and kept.guide == guide and kept.from == from then return kept.list end
	local job = PLACES.going[count]
	if not (job and job.stamp == G.stamp and job.guide == guide and job.from == from) then
		job = { stamp = G.stamp, guide = guide, from = from, list = {}, read = reads.Begin({}), tag = "places", every = 2 }
		-- Cached before it runs, so one that errors isn't tried again at every call.
		if over then PLACES.going[count] = job else PLACES.kept[count] = job end
	elseif job.begun and not job.co then
		-- It errored partway. Keep what it has.
		PLACES.going[count], PLACES.kept[count] = nil, job
		return job.list
	end
	job.begun = true
	if not reads.Into(job.read, ns.Turned, job, over, PLACES.Lay, guide, from, count, job.list) then return nil end
	if PLACES.going[count] == job then PLACES.going[count], PLACES.kept[count] = nil, job end
	return job.list
end

-- For a file that caches steps by G.stamp, like the guide's window: G.stamp then also moves when something those steps
-- read changes. G.Reading(slot) starts a record in place of the slot's last one, and G.Noting(read, fn, ...) calls fn
-- and notes what it reads on it.
reads.slots = {}
function G.Reading(slot)
	local read = reads.Begin({})
	reads.slots[slot] = read
	return read
end
function G.Noting(read, fn, ...)
	return reads.Into(read, fn, ...)
end

-- Whether nothing read by what's cached for this G.stamp has changed: the steps and places ahead, and the slots.
function reads.AllStand()
	local run = upcoming.run
	if run and upcoming.stamp == G.stamp and not upcoming.Same(run) then return false end
	for _, kept in pairs(PLACES.kept) do
		if kept.stamp == G.stamp and not reads.Same(kept.read) then return false end
	end
	for _, read in pairs(reads.slots) do
		if not reads.Same(read) then return false end
	end
	return true
end

-- Progress, skip and back

-- Commands that are tasks even without text.
local TASK = { accept = true, turnin = true, complete = true, collect = true, abandon = true, train = true,
	zone = true, subzone = true, bindlocation = true }

-- Whether a step has a task or text for you.
local function Says(step)
	for _, element in ipairs(step.elements) do
		if not element.cond or Applies(element.cond) then
			local command = element.command
			-- "xp 12" is a task. With a second argument it only decides whether the step applies.
			if (element.text and not UNSAID[command]) or TASK[command] or LATCH.once[command]
				or (command == "xp" and not element.args:find(",", 1, true)) then
				return true
			end
		end
	end
	return false
end

-- The step numbers shown ("step 37 of 212") count only the steps that are for you. Cached until G.Forget.
local function Order(guide)
	local order = guide.order
	if not order then
		order = { number = {}, count = 0 }
		for index = 1, #guide.raw do
			local step = Step(guide, index)
			if Wanted(step) and Says(step) and Tag(step, "hidewindow") == nil then
				order.count = order.count + 1
				order.number[index] = order.count
			end
		end
		guide.order = order
	end
	return order
end

-- Returns a step's number to show, and the total. A step that isn't counted has the number of the one before it.
function G.Number(index, guide)
	guide = guide or G.current
	if not guide then return nil end
	local order = Order(guide)
	for at = math.min(index, #guide.raw), 1, -1 do
		if order.number[at] then return order.number[at], order.count end
	end
	return 1, order.count
end

-- Every counted step, as index -> number. It's the cached table, so don't write to it.
function G.Counted(guide)
	guide = guide or G.current
	return guide and Order(guide).number or {}
end

-- Returns the main step's number, the total, and how much is done (0 to 1). nil, total, 1 when the guide is done.
function G.Progress()
	local guide = G.current
	if not guide then return nil end
	local total = Order(guide).count
	local main = Head()
	if not main then return nil, total, 1 end
	local at = G.Number(main.step.index, guide)
	return at, total, (at - 1) / math.max(1, total)
end

-- Returns the step number you're at in any guide, and the total. nil, total if you never started it or it's done.
function G.Place(guide)
	local order = Order(guide)
	local key = Key(guide)
	local saved = ns.char.guides[key]
	if type(saved) ~= "table" then return nil, order.count end
	-- Progress from another session is still saved by step id. Saved() does the same.
	if not thawed[key] and guide.raw then
		thawed[key] = true
		Thaw(guide, saved)
		reads.Marked()
	end
	if not saved.start then return nil, order.count end
	for index = math.max(saved.start, saved.floor or 1), #guide.raw do
		if order.number[index] then return order.number[index], order.count end
	end
	return nil, order.count
end

-- Whether you can go back to a step: a main step that's for you, has text, and wouldn't be done again at once.
local function Returnable(guide, index)
	local step = Step(guide, index)
	if not step or not Wanted(step) or Side(step) then return false end
	local state, parts = Evaluate(guide, step, true)
	if state ~= "todo" then return false end
	for _, part in ipairs(parts) do
		if not part.dropped and Words(part) then return true end
	end
	return false
end

function G.Returnable(index)
	return G.current ~= nil and Returnable(G.current, index)
end

-- Skips a step, or the one shown first without `index`. `guide` is the guide it's in, as an earlier guide's step can
-- be shown. Quests it would accept are dropped from the rest of that guide (see Dropped).
function G.Skip(index, guide)
	local shown = G.active[1] or G.waiting
	if not index then
		index = shown and shown.step.index
		guide = guide or (shown and shown.guide)
	end
	guide = guide or G.current
	if not guide then return false end
	local step = index and Step(guide, index)
	if not step then return false end
	local dropped = {}
	reads.SkipOne(guide, step, dropped)
	-- If it was lent from an earlier guide (Lent), skip the step that needed it too.
	local also
	for _, entry in ipairs(G.behind) do
		local lentFor = entry.lentFor
		if lentFor and entry.guide == guide and entry.step.index == index then
			local waited = Step(lentFor.guide, lentFor.index)
			if waited then
				reads.SkipOne(lentFor.guide, waited, dropped)
				also = lentFor
			end
			break
		end
	end
	Moved({ guide = guide, index = index, dropped = dropped, also = also })
	return true
end

-- Marks one step as skipped, and adds the quests it dropped to `dropped`.
function reads.SkipOne(guide, step, dropped)
	local saved, index = Saved(guide), step.index
	SetTick(saved, index, "skip")
	for _, element in ipairs(step.elements) do
		if element.command == "accept" and (not element.cond or Applies(element.cond)) then
			local quest = Ids(element)[1]
			if quest and not saved.dropped[quest] and not L.Has(quest) and not L.Done(quest) then
				saved.dropped[quest] = index
				dropped[#dropped + 1] = quest
				reads.Marked()
			end
		end
	end
end

-- Undoes the last skip, with the quests it dropped. Works until your next change by hand, or until the step shown
-- after it is done (G.SkipShown).
function G.Unskip()
	local skip = G.skipped
	if not skip then return false end
	local guide = skip.guide
	local main = guide == G.current and Head() or nil
	Reopen(Saved(guide), skip.index, main and main.step.index)
	local also = skip.also
	if also then
		local head = also.guide == G.current and Head() or nil
		Reopen(Saved(also.guide), also.index, head and head.step.index)
	end
	Moved()
	return true
end

-- The card calls this with the step it shows. Returns the skip that can still be undone, or nil.
function G.SkipShown(index)
	local skip = G.skipped
	if not skip then return nil end
	-- The card can still show the skipped step until it's filled again.
	if index == skip.index and skip.guide == G.current then return skip end
	if skip.next == nil then
		skip.next = index or false
	elseif skip.next ~= (index or false) then
		G.skipped = nil
	end
	return G.skipped
end

-- Whether this guide or the next few have a quest. Class quests always count.
function G.Uses(id)
	local quest = D.Quest(id)
	if quest and quest.classes then return true end
	local guide, seen = G.current, 0
	while guide and seen < 4 do
		local asks = Asks(guide)
		if asks.accept[id] or asks.turnin[id] or asks.complete[id] or asks.collect[id] then return true end
		guide, seen = Following(guide), seen + 1
	end
	-- A live step can come from an earlier guide.
	for _, list in ipairs({ G.active, G.behind }) do
		for _, entry in ipairs(list) do
			for _, part in ipairs(entry.parts) do
				local command, ids = part.element.command, Ids(part.element)
				local about = (command == "collect" and ids[3]) or (QUEST[command] and ids[1])
				if about == id and not part.dropped then return true end
			end
		end
	end
	return false
end

-- Whether a live step, or one ahead in this guide or the next few, turns a quest in.
function G.HandsIn(id)
	for _, list in ipairs({ G.active, G.behind }) do
		for _, entry in ipairs(list) do
			for _, part in ipairs(entry.parts) do
				if part.element.command == "turnin" and Ids(part.element)[1] == id and not part.done and not part.dropped then
					return true
				end
			end
		end
	end
	local guide, seen = G.current, 0
	while guide and seen < 4 do
		local saved = seen == 0 and Saved(guide) or nil
		local from = saved and math.max(saved.start or 1, saved.floor or 1) or 1
		for _, index in ipairs(Asks(guide).turnin[id] or NOTHING) do
			if index >= from and not (saved and saved.done[index]) and Wanted(Step(guide, index)) then return true end
		end
		guide, seen = Following(guide), seen + 1
	end
	return false
end

-- For ShyQuest's other files. Plain(true) turns PLAIN on. Call Marked after writing to a guide's saved progress.
G.lib = { Args = Args, Ids = Ids, Objective = Objective, Applies = Applies, Reached = Reached, InZone = InZone, InArea = InArea, MapOf = MapOf,
	Place = Place, Shape = Shape, SkillLevel = SkillLevel, Named = Named, Saved = Saved, Step = Step,
	Parse = ReadStep, Read = ReadStep, Build = Build, Evaluate = Evaluate, Wanted = Wanted, Side = Side, Following = Following,
	Plain = function(on) PLAIN = on == true end,
	Marked = reads.Marked }

-- Whether element `number` of a step is done. GuideTimers.lua starts a countdown then.
function G.PartDone(guide, index, number)
	local step = guide and Step(guide, index)
	if not step then return false end
	local _, parts = Evaluate(guide, step)
	local part = parts.of and parts.of[number]
	return part ~= nil and part.done
end

-- Your ranks in the skills the guides name, as one text to compare.
function awaited.Skills()
	local skills = ns.data.routeInfo and ns.data.routeInfo.skills
	local out = {}
	for _, line in pairs(skills or NOTHING) do
		local info = C_SkillInfo.GetSkillLineInfoByID(line)
		out[#out + 1] = line .. "=" .. (info and info.rank or -1)
	end
	table.sort(out)
	return table.concat(out, ",")
end

function G.Setup()
	LoadGuides()
	awaited.skills = awaited.Skills()
	ns.char.guide = ns.char.guide or {}
	ns.char.guides = ns.char.guides or {}

	local events = CreateFrame("Frame")
	for _, event in ipairs({ "HEARTHSTONE_BOUND", "TAXIMAP_OPENED", "PLAYER_UNGHOST", "PLAYER_LEVEL_CHANGED", "MERCHANT_CLOSED",
		"TRAINER_CLOSED", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED",
		"SKILL_LINES_CHANGED", "PLAYER_LOGOUT", "PLAYER_XP_UPDATE", "GET_ITEM_INFO_RECEIVED", "MERCHANT_SHOW", "TRAINER_SHOW" }) do
		events:RegisterEvent(event)
	end
	Shy.Entered(events)
	local serving   -- NPC id of the vendor or trainer whose window is open
	-- "vendor 1234" needs that vendor. Without an id any will do.
	local function Served(command)
		Latch(function(element)
			if element.command ~= command then return false end
			local named = Ids(element)[1]
			return named == nil or serving == nil or named == serving
		end)
	end
	events:SetScript("OnEvent", function(_, event, arg)
		if event == "MERCHANT_SHOW" or event == "TRAINER_SHOW" then
			local guid = UnitGUID("npc")
			serving = guid ~= nil and not issecretvalue(guid) and tonumber((guid:match("^[^-]+%-[^-]*%-[^-]*%-[^-]*%-[^-]*%-(%d+)"))) or nil
			return
		elseif event == "PLAYER_LOGOUT" then
			Freeze()
			return
		elseif event == "PLAYER_XP_UPDATE" then
			-- Every kill fires this, so only refresh for a live step that waits on XP.
			local waits = false
			EachLive(function(entry)
				for _, part in ipairs(entry.parts) do
					if part.element.command == "xp" then waits = true end
				end
			end)
			if not waits then return end
		elseif event == "SKILL_LINES_CHANGED" then
			-- Weapon skills fire this every few swings, so only refresh for a skill the guides name.
			local now = awaited.Skills()
			if now == awaited.skills then return end
			awaited.skills = now
		elseif event == "GET_ITEM_INFO_RECEIVED" then
			if not awaited.ids[arg] then return end
			awaited.ids[arg], awaited.count = nil, awaited.count - 1
			if #G.active == 0 then return end
		elseif event == "HEARTHSTONE_BOUND" then
			G.Happened("home")
			ns.RefreshErrands()
			return
		elseif event == "MERCHANT_CLOSED" then
			-- Not as it opens, as the step says what to buy there.
			Served("vendor")
			return
		elseif event == "TRAINER_CLOSED" then
			Served("trainer")
			return
		elseif event == "TAXIMAP_OPENED" then
			-- Only this flight master's path counts.
			local here = {}
			for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(GetTaxiMapID()) or NOTHING) do
				if node.state == Enum.FlightPathState.Current and node.name then here[#here + 1] = node.name:upper() end
			end
			Latch(function(element)
				if element.command ~= "fp" then return false end
				local name = Args(element)[1]
				if not name or not name:find("%w") then return true end
				name = name:upper()
				for _, node in ipairs(here) do
					if node:find(name, 1, true) then return true end
				end
				return false
			end)
			return
		elseif event == "PLAYER_LEVEL_CHANGED" then
			-- UnitLevel can still return the old level during PLAYER_LEVEL_UP, so read it again.
			ns.Refresh(true, event)
			return
		elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
			if event == "PLAYER_ENTERING_WORLD" then
				quietUntil = GetTime() + SETTLE
				C_Timer.After(SETTLE + 0.1, ns.Refresh)
			end
			-- Arriving where your hearthstone is set counts as using it.
			local home = GetBindLocation()
			if home and (home == GetSubZoneText() or home == GetMinimapZoneText() or home == GetZoneText()) then
				G.Happened("hs")
			end
		end
		ns.Refresh()
	end)
	-- A live step can wait on an amount of gold ("money > 5"). Shy.MoneyEdges calls Gold only when yours crosses one.
	local function Gold() ns.Refresh(nil, "gold") end
	ns.OnRoute(function(rebuilt)
		if not rebuilt then return end
		local weighs = Shy.MoneyEdges("ShyQuest guide", Gold)
		EachLive(function(entry)
			for _, part in ipairs(entry.parts) do
				local element = part.element
				local amount = element.command == "money" and tonumber((element.args or ""):match("^%s*[<>]%s*([%d.]+)"))
				if amount then weighs[#weighs + 1] = math.ceil(amount * 10000) end
			end
		end)
	end, true)
	Shy:On("SHY_SPELLS", function()
		reads.spells = reads.spells + 1
		ns.Refresh(nil, "spells")
	end)
	-- For reads.Same.
	ns.OnApply(function() reads.applied = reads.applied + 1 end)
	Shy:On("SHY_TERRAIN", function(why)
		if why == "flights" or why == "way" or why == "roads" then reads.ways = reads.ways + 1 end
	end)
end
