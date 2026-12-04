-- Weighing what to do next
-- A choice is a trip to a place and what you do there. It is worth what it pays over the time it takes, and
-- it is held against fighting where you stand. Nothing here asks the game anything: who you are and what the
-- choice is come in as plain records (Weigh.FIELDS), so a plan made ahead of time is weighed by the same rules.

local _, ns = ...
local Weigh = {}
ns.Weigh = Weigh
local WEIGHTS = ns.data.weights

-- Every field the rules read: its unit, and what a record that leaves it out is taken to say.
Weigh.FIELDS = {
	me = {
		level = { unit = "level", default = 1 },
		floor = { unit = "XP a second", default = nil },     -- fighting here, where it is known: else the guess by level
	},
	choice = {
		there = { unit = "seconds", default = 0 },           -- the way there
		onward = { unit = "seconds", default = 0 },          -- from there to what comes next
		direct = { unit = "seconds", default = 0 },          -- from here to what comes next, not going there
		parts = { unit = "list", default = {} },             -- what is done there, a part each quest
		begun = { unit = "flag", default = false },          -- the trip is under way
		pinned = { unit = "flag", default = false },         -- the player asked for it
	},
	part = {
		pays = { unit = "XP", default = 0 },                 -- the quest's own, at your level
		kills = { unit = "XP", default = 0 },                -- the kills it asks for
		work = { unit = "seconds", default = 0 },            -- its fights, its talk, its hand-in
	},
}

local function Sum(choice, field)
	local total = 0
	for _, part in ipairs(choice.parts or {}) do total = total + (part[field] or 0) end
	return total
end

-- The terms, in the order they are summed. side: "worth" adds XP, "cost" adds seconds.
local TERMS = {}
Weigh.TERMS = TERMS
local function Term(name, side, why, reads, amount)
	TERMS[#TERMS + 1] = { name = name, side = side, why = why, reads = reads, amount = amount }
end

Term("pay_now", "worth", "What its quests pay at your level", { "part.pays" }, function(choice)
	return Sum(choice, "pays")
end)
Term("kills_on_way", "worth", "What the kills it asks for pay", { "part.kills" }, function(choice)
	return Sum(choice, "kills")
end)
Term("there", "cost", "The way there", { "choice.there" }, function(choice)
	return choice.there or 0
end)
Term("onward", "cost", "How far out of your way it is", { "choice.onward", "choice.direct" }, function(choice)
	return (choice.onward or 0) - (choice.direct or 0)
end)
Term("work", "cost", "The work once you are there", { "part.work" }, function(choice)
	return Sum(choice, "work")
end)

-- XP a second a choice pays, then each term's amount by name, the XP and the seconds.
function Weigh.Score(choice, me)
	local worth, cost, parts = 0, 0, {}
	for _, term in ipairs(TERMS) do
		local amount = term.amount(choice, me, WEIGHTS)
		parts[term.name] = amount
		if term.side == "worth" then worth = worth + amount else cost = cost + amount end
	end
	cost = math.max(cost, WEIGHTS.min_seconds)
	return worth / cost, parts, worth, cost
end

-- XP a second from fighting where you stand.
function Weigh.Floor(me)
	return me.floor or (WEIGHTS.fight_base + WEIGHTS.fight_per_level * (me.level or 1)) / 60
end

-- A choice's rate as a share of fighting here.
function Weigh.Share(choice, me)
	local rate, parts = Weigh.Score(choice, me)
	return rate / Weigh.Floor(me), parts
end

-- Whether a choice is taken, then its share and each term's amount. was: "taken" for a trip being made, "aside"
-- for one set aside, nil for one never judged. The player's word and a trip under way are never weighed, nor is
-- a short one.
function Weigh.Take(choice, me, was)
	if choice.pinned or choice.begun then return true end
	if (choice.there or 0) <= WEIGHTS.far then return true end
	local share, parts = Weigh.Share(choice, me)
	local bar = was == "taken" and WEIGHTS.aside_under or was == "aside" and WEIGHTS.back_over or WEIGHTS.bar
	return share >= bar, share, parts
end

-- Choices best first: { choice, share, take } each. Equal shares keep the order they came in.
function Weigh.Rank(list, me)
	local ranked = {}
	for i, choice in ipairs(list) do
		local take, share = Weigh.Take(choice, me)
		ranked[i] = { choice = choice, share = share or Weigh.Share(choice, me), take = take, at = i }
	end
	table.sort(ranked, function(a, b)
		if a.share ~= b.share then return a.share > b.share end
		return a.at < b.at
	end)
	return ranked
end
