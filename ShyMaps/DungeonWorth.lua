-- What a dungeon has for you: quests, the chance of an upgrade, your runs, how risky the way in is, and what its bosses
-- need from a group. The journal shows it in its list (DungeonPicks.lua) and on a dungeon's overview.
--
-- `one` is a record from J.List, or the journal's record for one wing of an instance (one.wing, an index in
-- Floors.Wings). Only the drops are cached: they need every item judged. Quests and runs are read on each call.
--   Worth.Of(one) -> worth
--     carried, ahead    quests in your log, and quests to pick up
--     quests, xp        both together, and the experience they pay (0 if ShyQuest is off)
--     upgrades          drops that are an upgrade for you
--     chance            0 to 1: how likely at least one of them drops in a run. nil without upgrades or drop chances
--     runs, best        saved runs, and the shortest in seconds (nil if none ended)
--     danger, whose     "city" or "land", and the faction that owns it. nil if the way in is safe
--     zone              the entrance's zone, or nil
--   Worth.Reasons(worth) -> { { glyph, text, color } }   the same as short lines, most important first
--   Worth.Short(worth) -> text, color   the most important of it on one short line: "2 quests, 35% upgrade"
--   Worth.Chance(chance) -> text        "An upgrade in 7 of 10 runs"
--   Worth.Fits(one) -> "now" | "soon" | "later" | "behind"   your level against the dungeon's
--   Worth.Best(list, most) -> { { one, worth } }   the dungeons to run now, best first
--   Worth.Needs(map, bosses) -> { { key, word, bosses, mine } }   what the bosses call for, most bosses first.
--                                       bosses: boss indexes. mine: whether your class can do it
--   Worth.Forget()                      clears the cached drops

local ADDON, ns = ...
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors

ns.Journal = ns.Journal or {}
local Worth = {}
ns.Journal.Worth = Worth

local W = {
	soon = 3,                              -- levels below a dungeon's lowest that still count as "soon"
	quest = 9, quests = 6,                 -- score for a quest, and how many count
	drop = 40,                             -- score for a certain upgrade
	fit = 20,                              -- score for being in the middle of its levels
	fresh = 8,                             -- score for one you haven't run
	risk = { land = 12, city = 30 },       -- taken off for a way in through the other faction's land
	least = 6,                             -- a pick needs at least this score besides its level fit
}
local NONE = {}
local SIDES = { A = "Alliance", H = "Horde" }
local drops, dropCount = {}, 0             -- key -> { upgrades, chance }

function Worth.Forget()
	wipe(drops)
	dropCount = 0
end
-- Drops counts an item that hasn't loaded as no upgrade.
ns.Journal.Loot.OnLate(Worth.Forget)
if Shy.Memory then Shy.Memory.Cache("dungeons: what drops for you", Worth.Forget, function() return dropCount end) end

local function Count(n, singular, plural)
	return n == 1 and ("1 " .. singular) or (n .. " " .. plural)
end

local function Bosses(one)
	local floors = ns.Journal.Floors
	local wings = one.wing and floors and floors.Wings(one.map)
	if wings and wings[one.wing] then return wings[one.wing].bosses end
	return J.Order(one.map)
end
Worth.Bosses = Bosses

-- A boss drops one item from its list, so chances add up within a boss and multiply across bosses.
local function Drops(one)
	local key = one.key or one.map
	local known = drops[key]
	if known then return known end
	local Loot = ns.Journal.Loot
	local upgrades, none, seen, rated = 0, 1, {}, false
	for _, index in ipairs(Bosses(one)) do
		local sum = 0
		for _, row in ipairs(J.Loot(one.map, index)) do
			local verdict = Loot.Verdict(row.item)
			if verdict and verdict.kind == "upgrade" then
				if not seen[row.item] then
					seen[row.item] = true
					upgrades = upgrades + 1
				end
				if row.chance then
					sum = sum + row.chance / 100
					rated = true
				end
			end
		end
		none = none * (1 - math.min(1, sum))
	end
	known = { upgrades = upgrades, chance = rated and 1 - none or nil }
	drops[key] = known
	dropCount = dropCount + 1
	return known
end

-- Whether a quest belongs to this wing. A quest that needs no known boss counts for every wing.
local function InWing(one, quest)
	if not one.wing then return true end
	local here = {}
	for _, index in ipairs(Bosses(one)) do here[index] = true end
	local elsewhere = false
	for index, boss in ipairs(J.Book(one.map).bosses) do
		for _, creature in ipairs(boss.npc > 0 and quest.needs or NONE) do
			if creature == boss.npc then
				if here[index] then return true end
				elsewhere = true
			end
		end
	end
	return not elsewhere
end

function Worth.Of(one)
	local quest = Shy.addons.Quest
	local out = { carried = 0, ahead = 0, quests = 0, xp = 0 }
	local listed = quest and quest.DungeonQuests and quest:DungeonQuests(one.map) or NONE
	for _, each in ipairs(listed) do
		if each.state ~= "done" and InWing(one, each) then
			if each.state == "carried" then out.carried = out.carried + 1 else out.ahead = out.ahead + 1 end
			out.quests = out.quests + 1
			out.xp = out.xp + (each.xp or 0)
		end
	end
	local known = Drops(one)
	out.upgrades, out.chance = known.upgrades, known.chance
	local Run = ns.DungeonRun
	out.runs, out.best = #Run.History(one.map), Run.Best(one.map)
	if quest and quest.DungeonDanger then out.danger, out.whose = quest:DungeonDanger(one.map) end
	local door = ns.Journal.Door and ns.Journal.Door(one.map)
	out.zone = door and door.name or nil
	return out
end

function Worth.Chance(chance)
	local tenths = math.floor(chance * 10 + 0.5)
	if tenths >= 10 then return "An upgrade nearly every run" end
	if tenths < 1 then return "An upgrade now and then" end
	return ("An upgrade in %d of 10 runs"):format(tenths)
end

function Worth.Reasons(worth)
	local out = {}
	local function Add(glyph, text, color) out[#out + 1] = { glyph = glyph, text = text, color = color } end
	if worth.quests > 0 then
		local words = Count(worth.quests, "quest", "quests")
		if worth.carried > 0 then words = ("%s, %d in your log"):format(words, worth.carried) end
		if worth.xp > 0 then words = ("%s  \194\183  %s XP"):format(words, BreakUpLargeNumbers(worth.xp)) end
		Add("book", words, C.alert)
	end
	if worth.chance then
		Add("up", Worth.Chance(worth.chance), C.good)
	elseif worth.upgrades > 0 then
		Add("up", Count(worth.upgrades, "upgrade for you", "upgrades for you"), C.good)
	end
	if worth.danger then
		local side = SIDES[worth.whose] or "the other side"
		Add("kill", worth.danger == "city" and ("Way in by the %s capital"):format(side) or ("Way in through %s land"):format(side),
			worth.danger == "city" and C.bad or C.alert)
	end
	if worth.runs == 0 then
		Add("star", "You haven't run it yet", C.text)
	else
		Add("clock", worth.best and ("%s, best %s"):format(Count(worth.runs, "run", "runs"), ns.DungeonRun.Time(worth.best))
			or Count(worth.runs, "run", "runs"), C.dim)
	end
	return out
end

function Worth.Short(worth)
	local parts = {}
	if worth.quests > 0 then parts[1] = Count(worth.quests, "quest", "quests") end
	local share = worth.chance and math.floor(worth.chance * 100 + 0.5) or 0
	if share > 0 then
		parts[#parts + 1] = share .. "% upgrade"
	elseif worth.upgrades > 0 then
		parts[#parts + 1] = Count(worth.upgrades, "upgrade", "upgrades")
	end
	if #parts == 0 then return worth.runs == 0 and "New to you" or Count(worth.runs, "run", "runs"), C.dim end
	return table.concat(parts, ", "), worth.quests > 0 and C.alert or C.good
end

function Worth.Fits(one)
	local level = UnitLevel("player")
	if one.high > 0 and level > one.high then return "behind" end
	if level >= one.low then return "now" end
	return level >= one.low - W.soon and "soon" or "later"
end

local function Score(one, worth)
	local level = UnitLevel("player")
	local score = math.min(worth.quests, W.quests) * W.quest + (worth.chance or 0) * W.drop
	if worth.runs == 0 then score = score + W.fresh end
	if score < W.least then return nil end
	if worth.danger then score = score - W.risk[worth.danger] end
	local high = one.high > 0 and one.high or one.low
	local half = math.max(1, (high - one.low) / 2)
	return score + W.fit * math.max(0, 1 - math.abs(level - (one.low + high) / 2) / half)
end

function Worth.Best(list, most)
	local out = {}
	for at, one in ipairs(list) do
		if one.kind == "dungeon" and Worth.Fits(one) == "now" then
			local worth = Worth.Of(one)
			local score = Score(one, worth)
			if score then out[#out + 1] = { one = one, worth = worth, score = score, at = at } end
		end
	end
	table.sort(out, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.at < b.at
	end)
	for i = #out, most + 1, -1 do out[i] = nil end
	return out
end

-- What a spell's letters (see J.Spells) call for. "u" is a spell the boss casts on itself: its magic is purged.
local CALLS = {
	{ key = "kick", letter = "c", word = "Interrupt" },
	{ key = "M", letter = "M", word = "Dispel magic", onYou = true },
	{ key = "C", letter = "C", word = "Remove curses", onYou = true },
	{ key = "P", letter = "P", word = "Cure poison", onYou = true },
	{ key = "D", letter = "D", word = "Cure disease", onYou = true },
	{ key = "purge", letter = "M", word = "Purge", onSelf = true },
	{ key = "fear", letter = "f", word = "Break fear", onYou = true },
}
function Worth.Needs(map, bosses)
	local out = {}
	for at, call in ipairs(CALLS) do
		local who = {}
		for _, index in ipairs(bosses) do
			for _, row in ipairs(J.Spells(map, index)) do
				local own = row.cues:find("u", 1, true) ~= nil
				if row.cues:find(call.letter, 1, true) and not (call.onYou and own) and not (call.onSelf and not own) then
					who[#who + 1] = index
					break
				end
			end
		end
		if #who > 0 then
			out[#out + 1] = { key = call.key, word = call.word, bosses = who, at = at,
				mine = call.key ~= "fear" and J.Can(call.key) }
		end
	end
	table.sort(out, function(a, b)
		if #a.bosses ~= #b.bosses then return #a.bosses > #b.bosses end
		return a.at < b.at
	end)
	return out
end

Shy:On("SHY_GEAR", Worth.Forget)
Shy:On("SHY_MAPS_SEEN", Worth.Forget)
