-- The Love is in the Air look: every housing dressed for Valentine's Day, one of two ways (the Decorations option).
--   Roses             long stems wound along every edge, thorns and leaves, buds and open roses in your color; a
--                     great heart in each top corner on a spray of roses, a bunch tied with a ribbon at each foot
--   Glass hearts      a slim satin ribbon close along every edge, small glass hearts threaded on it, bows between;
--                     great hearts on every corner
-- Behind the roses is velvet in shadow, behind the hearts a faint damask. Petals fall behind your pieces, soft lights out of
-- focus behind what a piece holds. A corner's great heart comes in four finishes (the Big hearts option).
local UI = Shy.UI

local WHITE = { 1, 1, 1 }
local KEY_GILT, KEY_OVER = { 0.96, 0.78, 0.38 }, { lift = 0.3, a = 0.9, rest = 0.25 }

-- The dressings, as Yule's (Looks/Yule.lua) are told. star = false: no glint off its great heart. night: a wine red,
-- a plum.
local STYLES = {
	roses = { files = "Rose", key = true, corner = true, bauble = { T = true }, star = false, cells = { 5, 10 }, line = "rose", tie = true, hang = true,
		sprigs = true, face = "velvet", night = { 0.150, 0.030, 0.055 }, lean = 0.5, hem = { 1, 0.86, 0.62 }, margin = { 10.5, 5.25 }, reach = 7.5, flush = 2 },
	hearts = { files = "Glass", key = true, corner = true, bauble = { T = true, B = true }, cells = { 7, 14 }, line = "pearl", tie = true,
		hang = true, night = { 0.110, 0.035, 0.090 }, lean = 0.4, hem = { 0.95, 0.95, 1 }, margin = { 4.5, 2.25 }, reach = 4.5, flush = 1 },
}

UI.HolidayLook({
	key = "valentine", art = "Valentine", name = "Love is in the Air", short = "Sweet", default = "roses",
	words = "Every piece dressed for Valentine's Day: roses or glass hearts on a ribbon.",
	-- A line drawn in gold, as on a card.
	divider = { lines = { { 0, "light", 0.35 }, { 1, "dark", 0.15 } } },
	styles = STYLES,
	piece = "Heart", pieceKey = "heart",
	finishes = {
		{ key = "glass", text = "Glass", file = "Glass" },
		{ key = "satin", text = "Satin", file = "Satin" },
		{ key = "mercury", text = "Mercury glass", file = "Mercury" },
		{ key = "gilt", text = "Gilded", file = "Gilt" },
	},
	face = "damask",
	faces = {
		velvet = { file = "ValentineFace", tint = { 0.95, 0.62, 0.70 }, alpha = 0.6, follow = 0.6 },
		damask = { file = "ValentineDamask", tint = { 1, 0.84, 0.88 }, alpha = 0.07, follow = 0.6 },
	},
	glow = "ValentineGlow", rim = "YuleRim", head = "YuleHead", bow = "ValentineBow",
	lines = {
		rose = { file = "ValentineRoseLine", band = true, gloss = true },
		pearl = { file = "ValentinePearlLine", gloss = true },
	},
	-- Petals in your color.
	mote = { option = "petals", file = "ValentineMote", tint = function(_, h) return UI.LookAccent(h) end },
	tail = function() return { { layer = "Rim", color = WHITE } } end,
	keyEdge = "YuleKey", keyFace = "ValentineFace",
	keys = function(Lifted)
		return {
			roses = { name = "GroveFlowers", key = {}, over = KEY_OVER },
			hearts = { name = "YuleBaubles", rim = KEY_GILT, over = KEY_OVER },
		}
	end,
	options = function(pieces) return {
		{ key = "style", label = "Decorations", kind = "choice", default = "roses", desc = "What your pieces are dressed in.",
			choices = { { value = "roses", text = "Roses" }, { value = "hearts", text = "Glass hearts" } } },
		{ key = "heart", label = "Big hearts", kind = "choice", default = "mixed", choices = pieces,
			desc = "The big heart in a corner: one finish a corner, one a window, or one you pick." },
		{ key = "growth", label = "Corners", kind = "choice", default = "lush", desc = "How big the corners are.",
			choices = { { value = "lush", text = "Big" }, { value = "trim", text = "Small" } } },
		{ key = "glow", label = "Soft lights", kind = "switch", default = true, desc = "Lights out of focus behind your pieces." },
		{ key = "petals", label = "Petals", kind = "switch", default = true, desc = "Petals falling behind your pieces." },
	} end,
	bar = "gem",
	slot = "gilt",
	gilt = 0,   -- a heart's cap is gold whatever your color
	ground = "frost",
})
