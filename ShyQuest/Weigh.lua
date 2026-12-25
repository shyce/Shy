-- Decides if a trip is worth making. A choice is a trip to a place and the quests done there. Its rate is the XP it
-- gives per second, and that's compared to just grinding mobs where the player is.
--
-- Nothing here calls the game. The player ("me") and the choices are plain records (Weigh.FIELDS), so other code can
-- use the same rules for a plan made in advance.

local _, ns = ...
local Weigh = {}
ns.Weigh = Weigh
local WEIGHTS = ns.data.weights

-- Every field the rules read, with its unit and the value it has when it's left out.
Weigh.FIELDS = {
	me = {
		level = { unit = "level", default = 1 },
		floor = { unit = "XP a second", default = nil },     -- grinding here. nil: estimated from the level
		grind = { unit = "XP a second", default = nil },     -- grinding at a camp of the player's level, as measured
		route = { unit = "XP a second", default = nil },     -- what the player's route has given lately
	},
	choice = {
		there = { unit = "seconds", default = 0 },           -- the way there
		onward = { unit = "seconds", default = 0 },          -- from there to what comes next
		direct = { unit = "seconds", default = 0 },          -- from here to what comes next, skipping the trip
		parts = { unit = "list", default = {} },             -- one part for each quest done there
		begun = { unit = "flag", default = false },          -- the player is already on this trip
		pinned = { unit = "flag", default = false },         -- the player asked for it
		sea = { unit = "flag", default = false },            -- the way there crosses the sea
		faults = { unit = "count", default = 0 },            -- times it goes back for something it passed, or to a zone
	},
	part = {
		pays = { unit = "XP", default = 0 },                 -- the quest's reward at the player's level
		kills = { unit = "XP", default = 0 },                -- from the kills it asks for
		work = { unit = "seconds", default = 0 },            -- fights, talking and the turn-in
		later = { unit = "XP", default = 0 },                -- from the quests it unlocks
		later_work = { unit = "seconds", default = 0 },      -- their work, and the way to their givers
		level = { unit = "level", default = nil },           -- the quest's level. nil when it only has to be turned in
	},
}

local function Sum(choice, field)
	local total = 0
	for _, part in ipairs(choice.parts or {}) do total = total + (part[field] or 0) end
	return total
end

-- What a choice's rate is made of. side: "worth" adds XP, "cost" adds seconds. `reads` lists the fields it uses.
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
Term("chain", "worth", "What the quests it opens pay", { "part.later" }, function(choice)
	return Sum(choice, "later")
end)
Term("chain_work", "cost", "The work of the quests it opens", { "part.later_work" }, function(choice)
	return Sum(choice, "later_work")
end)
Term("faults", "cost", "Things passed on the way and come back for", { "choice.faults" }, function(choice, _, weights)
	if not choice.faults or choice.faults <= 0 then return 0 end
	return math.min(choice.faults, weights.faults_most) * weights.fault_seconds
end)

-- Returns a choice's XP a second, each term's amount by name, the total XP and the total seconds.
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

-- XP a second from grinding where the player is.
function Weigh.Floor(me)
	return me.floor or (WEIGHTS.fight_base + WEIGHTS.fight_per_level * (me.level or 1)) / 60
end

-- A choice's rate divided by that of grinding here, and each term's amount.
function Weigh.Share(choice, me)
	local rate, parts = Weigh.Score(choice, me)
	return rate / Weigh.Floor(me), parts
end

-- The lowest share a trip needs to be taken. For `was`, see Weigh.Take.
-- When me.grind or me.route is known, the trip has to match the higher of the two instead. Grinding is divided by
-- grind_price first, so quests are preferred over it.
function Weigh.Bar(me, was)
	local bar = was == "taken" and WEIGHTS.aside_under or was == "aside" and WEIGHTS.back_over or WEIGHTS.bar
	local owed = me.grind and me.grind / WEIGHTS.grind_price
	if me.route then owed = math.max(owed or 0, me.route * WEIGHTS.route_share) end
	if owed then bar = bar / WEIGHTS.bar * owed / Weigh.Floor(me) end
	return bar
end

-- Why a trip is never made, whatever it pays, or nil:
--   "sea"  it crosses the sea for too little. Each quest counts as its work, or as the time it takes to grind the same
--          XP if that's longer, and together that has to be sea_work seconds
--   "low"  every quest there is low_under or more levels below the player. A turn-in never counts as low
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

-- Whether to make a trip, then its share and each term's amount. A trip the player asked for, one already begun and one
-- within `far` seconds are always made, and then the last two values are nil.
--   was  "taken" or "aside" (left out) as it was judged last time, which moves the bar so it doesn't flip. nil if new
function Weigh.Take(choice, me, was)
	if choice.pinned or choice.begun then return true end
	if (choice.there or 0) <= WEIGHTS.far then return true end
	local share, parts = Weigh.Share(choice, me)
	if Weigh.Refused(choice, me) then return false, share, parts end
	return share >= Weigh.Bar(me, was), share, parts
end

-- Sorts choices by share, best first, as { choice, share, take, refused }. Equal ones keep their order.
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
