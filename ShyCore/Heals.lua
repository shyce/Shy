-- Shy.Heals: what your heals do. ShyHots answers these (Shy.Contract, Console.lua). While it's missing or off, IsOn is
-- false and the others return nil.
--
--   Shy.Heals.Present()         whether an addon is answering
--   Shy.Heals.IsOn()            whether it's following your casts
--   Shy.Heals.Size(spell)       how much one cast heals. spell: a spell ID, any rank. nil if it doesn't heal one friend
--   Shy.Heals.BreakdownOn(unit) your heals over time on a friend, oldest first: { { school, coming, name }, ... }, then
--                               the total. coming: healing still to come. The list is reused by the next call.
-- Bus: SHY_HEAL_SIZES when Size may have changed; SHY_HOTS (guid) when a friend's coming healing changed.

Shy.Heals = Shy.Contract({ "IsOn", "Size", "BreakdownOn" }, { IsOn = false })
