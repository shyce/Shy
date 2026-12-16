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
		grind = { unit = "XP a second", default = nil },     -- fighting at a camp of your level, as measured: grinding is priced from it
		route = { unit = "XP a second", default = nil },     -- what your route has made lately: a trip has to keep up with it
	},
	choice = {
		there = { unit = "seconds", default = 0 },           -- the way there
		onward = { unit = "seconds", default = 0 },          -- from there to what comes next
		direct = { unit = "seconds", default = 0 },          -- from here to what comes next, not going there
		parts = { unit = "list", default = {} },             -- what is done there, a part each quest
		begun = { unit = "flag", default = false },          -- the trip is under way
		pinned = { unit = "flag", default = false },         -- the player asked for it
		sea = { unit = "flag", default = false },            -- the way there crosses the sea
		faults = { unit = "count", default = 0 },            -- things passed on the way and come back for, a zone come back to
	},
	part = {
		pays = { unit = "XP", default = 0 },                 -- the quest's own, at your level
		kills = { unit = "XP", default = 0 },                -- the kills it asks for
		work = { unit = "seconds", default = 0 },            -- its fights, its talk, its hand-in
		later = { unit = "XP", default = 0 },                -- the quests it opens, as they will pay
		later_work = { unit = "seconds", default = 0 },      -- their work and the way to their givers
		level = { unit = "level", default = nil },           -- the quest's level, for one still to do (nil: a hand-in)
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
-- (A quest that opens others is weighed with them. Without the fields both are 0 and nothing moves.)
Term("chain", "worth", "What the quests it opens pay", { "part.later" }, function(choice)
	return Sum(choice, "later")
end)
Term("chain_work", "cost", "The work of the quests it opens", { "part.later_work" }, function(choice)
	return Sum(choice, "later_work")
end)
-- (A trip that walks past things and leaves them for later, or goes back to a zone already left. Without the
-- field it is 0.)
Term("faults", "cost", "Things passed on the way and come back for", { "choice.faults" }, function(choice, _, weights)
	if not choice.faults or choice.faults <= 0 then return 0 end
	return math.min(choice.faults, weights.faults_most) * weights.fault_seconds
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

-- The share of fighting here a trip has to pay. was moves it as Take says. Where a camp's rate (me.grind) or the
-- route's (me.route) is known, the bar is the more of those instead: a grind as priced (grinding counts
-- grind_price times its clock, so a quest wins over it) and what the route has made lately.
function Weigh.Bar(me, was)
	local bar = was == "taken" and WEIGHTS.aside_under or was == "aside" and WEIGHTS.back_over or WEIGHTS.bar
	local owed = me.grind and me.grind / WEIGHTS.grind_price
	if me.route then owed = math.max(owed or 0, me.route * WEIGHTS.route_share) end
	if owed then bar = bar / WEIGHTS.bar * owed / Weigh.Floor(me) end
	return bar
end

-- Why a trip is never made, whatever it pays, or nil: "sea" across the sea for less than sea_work seconds of what
-- is done there (its work, or the fighting its pay is worth where that is more); "low" only for quests low_under
-- levels or more under you. A part with no level (a hand-in) is always worth the trip.
function Weigh.Refused(choice, me)
	local parts = choice.parts or {}
	if choice.sea then
		local floor, held = Weigh.Floor(me), 0
		for _, part in ipairs(parts) do
			held = held + math.max(part.work or 0, ((part.pays or 0) + (part.kills or 0)) / floor)
		end
		if held < WEIGHTS.sea_work then return "sea" end
	end
	local low = false
	for _, part in ipairs(parts) do
		if not part.level or (me.level or 1) - part.level < WEIGHTS.low_under then return nil end
		low = true
	end
	return low and "low" or nil
end

-- Whether a choice is taken, then its share and each term's amount. was: "taken" for a trip being made, "aside"
-- for one set aside, nil for one never judged. The player's word and a trip under way are never weighed, nor is
-- a short one.
function Weigh.Take(choice, me, was)
	if choice.pinned or choice.begun then return true end
	if (choice.there or 0) <= WEIGHTS.far then return true end
	local share, parts = Weigh.Share(choice, me)
	if Weigh.Refused(choice, me) then return false, share, parts end
	return share >= Weigh.Bar(me, was), share, parts
end

-- Choices best first: { choice, share, take, refused } each. Equal shares keep the order they came in.
function Weigh.Rank(list, me)
	local ranked = {}
	for i, choice in ipairs(list) do
		local take, share = Weigh.Take(choice, me)
		ranked[i] = { choice = choice, share = share or Weigh.Share(choice, me), take = take, at = i,
			refused = Weigh.Refused(choice, me) }
	end
	table.sort(ranked, function(a, b)
		if a.share ~= b.share then return a.share > b.share end
		return a.at < b.at
	end)
	return ranked
end
