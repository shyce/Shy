-- The Winter Veil look: every housing dressed for the holiday, one of five ways (the Decorations option).
--   Snowy garland     snow first: deep along the top, in clumps on the boughs, on every needle that faces up, little
--                     snowballs here and there, icicles under the foot. Under it boughs of fir, a string of lights
--                     wound through, pine cones, holly, small baubles and canes; a great glass bauble in each top
--                     corner, a candy cane laid along each foot one
--   String lights     the string alone: hung in swags along every edge, a fat light low in each, one out of each corner
--   Tree and baubles  a Christmas tree's boughs along every edge, glass hung in them, no two alike in size, finish,
--                     glass or shape, gold tinsel draped through; a great bauble in each corner. No snow on it
--   Candy canes       a stick of candy along every edge, two canes crossed over holly under a satin bow in each corner
--   All the trimmings each of them in its own place: snow, fir and fat lights along the top, baubles hung down the
--                     sides, candy canes hung along the foot; a great bauble in each top corner, two canes crossed
--                     under a bow in each foot one
-- Behind the tree and the trimmings is fir in shadow, behind the others frost on glass.
-- The lights: two circuits fading in turn (the Twinkle option), in the classic colors, warm white or your color (the
-- Lights option); far lights out of focus behind what a piece holds; snow falling. What is in your color: a cane's
-- stripes, every ribbon, a berry, the glass of most baubles (some are pearl, silver or gold). A corner's great bauble comes in six finishes (the Baubles option: one
-- you pick, or Assorted, a finish of each window's own that it keeps, or Mixed, one of each corner's own). The game
-- runs every movement itself (the kit's UI.LookBreath, LookTwinkle and LookDrift): no Lua a frame, and none on a
-- housing not shown.
local UI = Shy.UI

local WHITE = { 1, 1, 1 }
local KEY_GILT, KEY_OVER = { 0.96, 0.78, 0.38 }, { lift = 0.3, a = 0.9, rest = 0.25 }

-- The dressings (the Decorations option). files: its art's key. key, lit: it has parts in your color, and the
-- string's two circuits. corner: its corners have art of their own. bauble: which corners wear the great bauble (T,
-- B). join: how far its sides run on so their lines meet at a corner (units; K of it on a mini): the dressings whose
-- corners are no boughs to lie over the sides' ends. cells: how many cells its run has to its length, and its mini's
-- (a light, a bauble or a cane, or a pair, in each): a side shows whole ones, a little closer or wider as its length
-- has it, so none is ever cut at a corner. short: a side too short for one shows the middle of a cell, round its
-- light, where it is this share of a cell or more; shorter, round the clip between two (the string's). most: its own
-- corner size. fixed: its corner is one size (most), the
-- sprig, on any piece. line: what a head's line is (the string in swags, a strand of tinsel, a thin stick of candy),
-- tie and hang whether a bow is tied at its middle and a bauble hung from it, sprigs whether the bow lies on two
-- sprigs of fir. face: frost on glass (the others': fir in shadow). night: the color a piece's fill
-- leans to, never black: a winter night's blue behind snow and lights, a fir's green behind the tree, the candy's own
-- color deep; lean: how far that follows your color's deep shade. snowed: it has snowed on it (its great bauble wears
-- a cap of snow). hem: the color of the hems along its head's ribbon (white unless told: gold thread, frosted silk).
-- margin: how far its sides really stand out past a piece's edge, and its mini's (measured off the art, its lights
-- lit, the furthest of the four): what stands beside the piece keeps that clear (the look's `margin`). reach: how far
-- they reach in past the edge, the rim's shade too (measured the same way): the frame's inner face stands GAP past it
-- (the look's `border`): the padding buttons and words keep, as near the slim canes as a lush garland lets them.
-- flush: how far in its art lies solid along most of a side, the rim's line at least. Content that sits flush with
-- the frame (the minimap's map) meets it there, its edge under the art (the look's `flush`).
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
	-- A frosted line, as a pane is etched with ice.
	divider = { lines = { { 0, "light", 0.4 }, { 1, "dark", 0.15 } } },
	styles = STYLES,
	-- A great bauble's finishes: the option's value, its files' key.
	piece = "Bauble", pieceKey = "bauble", cap = "YuleBaubleSnowTop",
	finishes = {
		{ key = "glass", text = "Glass", file = "Glass" },
		{ key = "satin", text = "Satin", file = "Satin" },
		{ key = "mercury", text = "Mercury glass", file = "Mercury" },
		{ key = "banded", text = "Banded", file = "Banded" },
		{ key = "peppermint", text = "Peppermint", file = "Peppermint" },
		{ key = "reflector", text = "Reflector", file = "Reflector" },
	},
	-- The face behind it all: frost on glass, or fir in shadow behind the tree's boughs.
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
	-- A chat bubble's tail: the mini rim, and with the garland its snowy fir carried on round it.
	tail = function(style)
		local layers = { { layer = "Rim", color = WHITE } }
		if style == STYLES.garland then layers[2] = { layer = "Fir", color = WHITE } end
		return layers
	end,
	-- A button: its dressing's own edge (fir with berries in your color, a cord of bulbs, a gilt collar, a cane striped
	-- in your color, a satin ribbon with a gilt thread).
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
		{ key = "style", label = "Decorations", kind = "choice", default = "garland", desc = "What your pieces are dressed in.",
			choices = { { value = "garland", text = "Snowy garland" }, { value = "lights", text = "String lights" },
				{ value = "baubles", text = "Tree and baubles" }, { value = "canes", text = "Candy canes" },
				{ value = "trimmings", text = "All the trimmings" } } },
		{ key = "lights", label = "Lights", kind = "choice", default = "classic", desc = "The color of your lights.",
			choices = { { value = "classic", text = "Classic colors" }, { value = "warm", text = "Warm white" }, { value = "accent", text = "Your color" } } },
		{ key = "twinkle", label = "Twinkle", kind = "switch", default = true, desc = "The lights fade in turn." },
		{ key = "bauble", label = "Big baubles", kind = "choice", default = "mixed", choices = pieces,
			desc = "The big bauble in a corner: one finish a corner, one a window, or one you pick." },
		{ key = "growth", label = "Corners", kind = "choice", default = "lush", desc = "How big the corners are.",
			choices = { { value = "lush", text = "Big" }, { value = "trim", text = "Small" } } },
		{ key = "glow", label = "Far lights", kind = "switch", default = true, desc = "Lights out of focus behind your pieces." },
		{ key = "snow", label = "Snowfall", kind = "switch", default = true, desc = "Snowflakes falling behind your pieces." },
	} end,
	bar = "cane",
	slot = "gilt",
	gilt = 0,   -- a bauble's cap is gold whatever your color
	ground = "frost",
})
