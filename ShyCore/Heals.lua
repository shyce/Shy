-- Shy.Heals: what your heals do, told by whoever follows them (Shy.Contract, Console.lua).
--
-- With no provider, or with it turned off, every answer is nil or false: nothing is known about your heals.
--   Shy.Heals.Present()         true while a provider is here and on
--   Shy.Heals.IsOn()            true while casts are being followed
--   Shy.Heals.Size(spell)       what one cast of that heal (a spell ID, any rank) heals on a friend; nil for a spell
--                               that is no heal on one friend
--   Shy.Heals.BreakdownOn(unit) each of your heals' share still to come on that friend, oldest first, as
--                               { school, coming, name }, and the total. One table, filled again by the next call
-- Bus: SHY_HEAL_SIZES when a heal's size may have changed; SHY_HOTS (guid) when a friend's coming healing changed.

Shy.Heals = Shy.Contract({ "IsOn", "Size", "BreakdownOn" }, { IsOn = false })
