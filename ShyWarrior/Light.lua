-- The light round the screen: the family's own (Shy.Edge), in the look you picked. A warrior's comes before
-- any other light there (order 1). Threat.lua says what it shows.
--
--   Light.Setup(onUpdate)           Light.Dress()   (again on SHY_THEME: the look may have changed)
--   Light.Color(r, g, b)            only when it changed
--   Light.Strength(fall, rim, shade)   each layer's alpha
--   Light.Gate(alpha)               over all of them: may be a secret the game evaluated (your rage)
--   Light.Shown(on)

local ADDON, ns = ...

ns.Light = Shy.Edge.New(1)
