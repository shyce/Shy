-- Counters: numbers an addon keeps about itself, for ShyMonitor to show. Nothing is read until the monitor asks.
--
--   Shy.Counters(title, rows[, opts])   rows(row) runs while the monitor shows the addon. It calls
--                                       row(label, value[, mark[, limit]]) for each line. value: a number or text.
--                                       mark "idle": it shouldn't change while you stand still.
--                                       mark "of": it's a share of `limit`.
--                                       opts.group: a heading. opts.reset: called to start counting again.
--                                       opts.idle = true: the monitor also checks the "idle" rows every few
--                                       seconds while it's open.
--   Shy.CounterSets() -> { { title, rows, addon, group, reset, idle }, ... }

local sets = {}

function Shy.Counters(title, rows, opts)
	local set = { title = title, rows = rows, addon = Shy.AddonOf(2), group = opts and opts.group, reset = opts and opts.reset,
		idle = opts and opts.idle or nil }
	sets[#sets + 1] = set
	return set
end

function Shy.CounterSets()
	return sets
end
