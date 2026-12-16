-- What each thing weighs when the guide chooses what you do next (Weigh.lua). One number a line.
local _, ns = ...
ns.data = ns.data or {}
ns.data.weights = {
	-- The bar: a trip is taken when it pays this share of fighting where you stand, or more.
	bar = 0.6,
	-- No flipping at the bar: a trip being made is set aside only under this share,
	aside_under = 0.5,
	-- and one set aside comes back only over this.
	back_over = 0.7,
	-- Fighting where you stand, in XP a minute: this at level 0,
	fight_base = 45,
	-- and this more a level. A guess, used until a place's own rate is known.
	fight_per_level = 5,
	-- Seconds: a trip no longer than this isn't weighed. It is just made.
	far = 150,
	-- Seconds: the least any trip is reckoned to take.
	min_seconds = 30,
	-- Places ahead in the guide that could be done now and are weighed against the one it leads to. 0: none.
	ahead = 4,
	-- A quest that opens others is weighed with them: one up to this many levels above you counts,
	chain_ahead = 6,
	-- valued as you will do it, at its level less this when that is above yours,
	chain_above = 2,
	-- and this many links on at most.
	chain_depth = 3,
	-- The guide's order wins near-ties: a place ahead leads first only at this many times the lead's share.
	switch_over = 1.25,
	-- Grinding counts this many times its clock: where a camp's rate is known, a trip has to beat a grind priced so.
	grind_price = 2.5,
	-- Where the route's own rate is known, a trip has to pay this share of what the route has made lately.
	route_share = 1.0,
	-- Seconds: a trip across the sea needs this much to do there, counted in its work or the fighting its pay is worth.
	sea_work = 900,
	-- Levels: a trip only for quests this far under you, or more, isn't made.
	low_under = 3,
	-- Seconds: what each thing passed on the way and come back for costs a trip, or a zone come back to,
	fault_seconds = 300,
	-- and this many of them are counted at most.
	faults_most = 2,
	-- Seconds: something players sell is bought at auction when fighting for one of it would take longer than this.
	buy_over = 600,
	-- Nothing is bought for a quest under this level: early gold goes to your trainer. (What only players have is.)
	buy_from = 30,
	-- Copper to spare for each one bought while nobody knows its price. Spare: what the trainer isn't owed.
	buy_spare = 10000,
	-- Copper each for what only players have while nobody knows its price. It's cheap (Rough Dynamite).
	buy_crafted = 100,
}
