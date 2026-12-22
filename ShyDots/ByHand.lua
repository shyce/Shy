-- What the client's tables don't say about a tick. Each entry gives its reason.

local _, ns = ...

-- Ticks that differ in size, as a share of the average, first to last. The tables give one base per tick.
-- The ramp is the server's rule. Bane of Agony (every rank) ticks at half, then whole, then one and a half
-- times its average: 12 ticks over 24 seconds.
local AGONY = { 0.5, 0.5, 0.5, 0.5, 1, 1, 1, 1, 1.5, 1.5, 1.5, 1.5 }
ns.ramps = {
	[980] = AGONY, [1014] = AGONY, [6217] = AGONY, [11711] = AGONY, [11712] = AGONY, [11713] = AGONY,
}
