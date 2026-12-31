-- The Winter Veil look. Holiday.lua draws it, and explains the fields used here.
-- Its styles (STYLES):
--   garland    snowy fir with string lights, cones and holly; a big bauble in each top corner, a candy cane in each
--              bottom one
--   lights     string lights only
--   baubles    fir with baubles and gold tinsel, a big bauble in every corner, no snow
--   canes      candy canes along the edges, two crossed under a bow in each corner
--   trimmings  a mix: fir and lights on top, baubles down the sides, candy canes along the bottom
-- Tinted in your color: ribbons, berries, a cane's stripes and most baubles.
local UI = Shy.UI

local WHITE = { 1, 1, 1 }
local KEY_GILT, KEY_OVER = { 0.96, 0.78, 0.38 }, { lift = 0.3, a = 0.9, rest = 0.25 }

-- The fields are listed at STYLES in Holiday.lua. margin, reach and flush are measured from the art.
local STYLES = {
	garland = { files = "", key = true, lit = true, corner = true, bauble = { T = true }, line = "string", tie = true, hang = true, sprigs = true,
		face = "frost", snowed = true, night = { 0.045, 0.095, 0.180 }, lean = 0.25, hem = { 0.80, 0.90, 1 }, margin = { 11, 5.25 }, reach = 7.5, flush = 2.5 },
	lights = { files = "String", lit = true, corner = true, bauble = {}, join = 0.6, cells = { 6, 6 }, short = 0.72, line = "string", most = 40, fixed = true,
		face = "frost", night = { 0.055, 0.065, 0.165 }, lean = 0.25, hem = { 1, 0.84, 0.56 }, margin = { 10.5, 5.75 }, reach = 4, flush = 1 },
	baubles = { files = "Glass", key = true, corner = true, bauble = { T = true, B = true }, cells = { 7, 14 }, line = "tinsel", tie = true,
		hang = true, sprigs = true, night = { 0.030, 0.115, 0.070 }, hem = { 0.96, 0.78, 0.38 }, margin = { 11.5, 5.75 }, reach = 7.5, flush = 1 },
	canes = { files = "Candy", key = true, corner = true, bauble = {}, join = 3.6, line = "candy", tie = true, most = 68, face = "frost",
		night = { 0.150, 0.030, 0.050 }, lean = 0.85, margin = { 7, 3.75 }, reach = 3, flush = 1.5 },
	trimmings = { files = "Trim", key = true, lit = true, corner = true, bauble = { T = true }, cells = { 5 }, line = "string", tie = true,
		hang = true, sprigs = true, snowed = true, night = { 0.030, 0.115, 0.070 }, hem = { 0.96, 0.78, 0.38 }, margin = { 10.5, 5.25 }, reach = 7.5, flush = 2 },
}

UI.HolidayLook({
	key = "yule", art = "Yule", name = "Winter Veil", short = "Festive", default = "garland",
	words = "Every piece dressed for the holiday: a snowy garland, string lights, a tree hung with baubles, candy canes, or all of it.",
	divider = { lines = { { 0, "light", 0.4 }, { 1, "dark", 0.15 } } },
	styles = STYLES,
	piece = "Bauble", pieceKey = "bauble", cap = "YuleBaubleSnowTop",
	finishes = {
		{ key = "glass", text = "Glass", file = "Glass" },
		{ key = "satin", text = "Satin", file = "Satin" },
		{ key = "mercury", text = "Mercury glass", file = "Mercury" },
		{ key = "banded", text = "Banded", file = "Banded" },
		{ key = "peppermint", text = "Peppermint", file = "Peppermint" },
		{ key = "reflector", text = "Reflector", file = "Reflector" },
	},
	face = "fir",
	faces = {
		frost = { file = "YuleFrost", tint = { 0.78, 0.90, 1 }, alpha = 0.5 },
		fir = { file = "YuleFace", tint = { 0.62, 0.92, 0.72 }, alpha = 0.75 },
	},
	glow = "YuleGlow", rim = "YuleRim", head = "YuleHead", bow = "YuleBow",
	lines = {
		string = { file = "YuleLine", gloss = true, lit = true },
		tinsel = { file = "YuleGlassLine" },
		candy = { file = "YuleCandyLine", band = true, gloss = true },
	},
	mote = { option = "snow", file = "YuleMote" },
	tail = function(style)
		local layers = { { layer = "Rim", color = WHITE } }
		if style == STYLES.garland then layers[2] = { layer = "Fir", color = WHITE } end
		return layers
	end,
	keyEdge = "YuleKey", keyFace = "YuleFace",
	keys = function(Lifted)
		return {
			garland = { name = "YuleGarland", key = {}, run = { period = 6, thick = 4, sides = "TRBL", color = WHITE }, over = KEY_OVER },
			lights = { name = "YuleLights", run = { period = 10, thick = 5, sides = "TB", lift = 0.35, rest = 0.9 }, over = KEY_OVER },
			baubles = { name = "YuleBaubles", rim = KEY_GILT, over = KEY_OVER },
			canes = { name = "YuleCanes", key = {}, run = { period = 4, thick = 4, sides = "TRBL" }, over = KEY_OVER },
			trimmings = { name = "YuleTrim", rim = Lifted(Shy.Theme.Accent, 0.12), key = { color = KEY_GILT }, over = KEY_OVER },
		}
	end,
	options = function(pieces) return {
		{ key = "style", label = "Decorations", kind = "choice", default = "garland", desc = "The decorations on your pieces.",
			choices = { { value = "garland", text = "Snowy garland" }, { value = "lights", text = "String lights" },
				{ value = "baubles", text = "Tree and baubles" }, { value = "canes", text = "Candy canes" },
				{ value = "trimmings", text = "All the trimmings" } } },
		{ key = "lights", label = "Lights", kind = "choice", default = "classic", desc = "The color of your lights.",
			choices = { { value = "classic", text = "Classic colors" }, { value = "warm", text = "Warm white" }, { value = "accent", text = "Your color" } } },
		{ key = "twinkle", label = "Twinkle", kind = "switch", default = true, desc = "The lights fade in turn." },
		{ key = "bauble", label = "Big baubles", kind = "choice", default = "mixed", choices = pieces,
			desc = "The big baubles' finish: one per corner, one per window, or one you pick." },
		{ key = "growth", label = "Corners", kind = "choice", default = "lush", desc = "How big the corners are.",
			choices = { { value = "lush", text = "Big" }, { value = "trim", text = "Small" } } },
		{ key = "glow", label = "Far lights", kind = "switch", default = true, desc = "Lights out of focus behind your pieces." },
		{ key = "snow", label = "Snowfall", kind = "switch", default = true, desc = "Snowflakes falling behind your pieces." },
	} end,
	bar = "cane",
	castArt = { file = "Snow", alpha = 0.6 },
	slot = "gilt",
	gilt = 0,   -- the slot's gold isn't tinted in your color
	ground = "frost",
})
