-- The New Year look: every housing dressed for the turn of the year, one of three ways (the Decorations option).
--   Fireworks   a thin gold rule with small stars along every edge, a sunburst in your color at each corner; the
--               show goes off behind
--   Champagne   gold tinsel with curls of ribbon in your color and confetti; two glasses raised in each top corner,
--               curls and a bow at each foot
--   Party       crepe paper swags in your color and gold; streamers and a mirror ball in each top corner, balloons,
--               a horn and confetti at each foot
-- With fireworks, more go off behind what a window holds (the Fireworks show option): rockets climb, burst, hang and
-- fall. Behind the fireworks and the party is smoke in the night, behind the champagne its bubbles. The fireworks fade in
-- turn (the Sparkle option), in your color, gold or many colors (the Lights option). Confetti falls behind your
-- pieces, every third flake in your color. A corner's mirror ball comes in four finishes (the Mirror balls option).
local UI = Shy.UI

local WHITE = { 1, 1, 1 }
local KEY_GILT, KEY_OVER = { 0.96, 0.78, 0.38 }, { lift = 0.3, a = 0.9, rest = 0.25 }
-- A firework's gold and silver.
local GOLD, SILVER = { 1, 0.80, 0.42 }, { 0.86, 0.90, 1 }
-- Confetti's colors, one flake after another.
local CONFETTI = { { 1, 0.82, 0.40 }, { 0.95, 0.40, 0.55 }, { 0.45, 0.75, 1 }, { 0.70, 0.95, 0.55 }, { 0.85, 0.60, 1 }, WHITE }

-- The dressings, as Yule's (Looks/Yule.lua) are told. night: midnight blue, a dark amber, a party's violet.
local STYLES = {
	fireworks = { files = "Spark", show = true, lit = true, corner = true, bauble = {}, cells = { 3, 4 }, short = 0.72, line = "spark", tie = true,
		hang = true, face = "smoke", night = { 0.030, 0.040, 0.120 }, lean = 0.2, hem = { 1, 0.84, 0.56 }, margin = { 11, 5.75 }, reach = 1.5, flush = 1 },
	champagne = { files = "Fizz", key = true, corner = true, bauble = {}, cells = { 5, 10 }, line = "tinsel", tie = true, hang = true,
		sprigs = true, face = "bubbles", night = { 0.085, 0.060, 0.030 }, lean = 0.3, hem = { 0.96, 0.78, 0.38 }, margin = { 10, 4.25 }, reach = 7.5, flush = 1 },
	party = { files = "Party", key = true, corner = true, bauble = { T = true }, cells = { 4, 8 }, line = "crepe", tie = true, hang = true,
		sprigs = true, face = "smoke", night = { 0.070, 0.030, 0.110 }, lean = 0.4, hem = { 0.96, 0.78, 0.38 }, margin = { 6.5, 2.75 }, reach = 5.5, flush = 1 },
}

UI.HolidayLook({
	key = "newyear", art = "NewYear", name = "New Year", short = "Party", default = "fireworks",
	words = "Every piece dressed for New Year's Eve: fireworks, champagne, or a party with balloons and a mirror ball.",
	-- A gilt line, as on an invitation.
	divider = { lines = { { 0, "light", 0.4 }, { 1, "dark", 0.15 } } },
	styles = STYLES,
	piece = "Ball", pieceKey = "ball", warm = { 1, 0.82, 0.45 },
	finishes = {
		{ key = "mirror", text = "Mirror", file = "Mirror" },
		{ key = "gold", text = "Gold leaf", file = "Gold" },
		{ key = "glitter", text = "Glitter", file = "Glitter" },
		{ key = "disco", text = "Disco", file = "Disco" },
	},
	face = "smoke",
	faces = {
		smoke = { file = "NewYearFace", tint = { 0.78, 0.80, 1 }, alpha = 0.55, follow = 0.5 },
		bubbles = { file = "NewYearBubbles", tint = { 1, 0.90, 0.66 }, alpha = 0.5 },
	},
	glow = "NewYearGlow", rim = "YuleRim", head = "YuleHead", bow = "NewYearBow",
	lines = {
		spark = { file = "NewYearSparkLine", gloss = true, lit = true },
		tinsel = { file = "YuleGlassLine" },
		crepe = { file = "NewYearCrepeLine", band = true, gloss = true },
	},
	-- The fireworks going off in a window: your color, a gold one now and then; gold; or the classic colors in turn. A
	-- willow is always gold.
	show = { option = "show", color = function(i, n, kind, h, Lifted)
		local pick = UI.LookOption(h, "lights", "newyear")
		if kind == "Willow" or pick == "warm" then return GOLD end
		if pick == "classic" then return CONFETTI[(i + n) % (#CONFETTI - 1) + 1] end
		if (i + n) % 4 == 0 then return SILVER end
		return Lifted(UI.LookAccent(h), 0.2)
	end },
	mote = { option = "confetti", file = "NewYearMote", tint = function(i, h) return i % 3 == 0 and UI.LookAccent(h) or CONFETTI[(i - 1) % #CONFETTI + 1] end },
	tail = function() return { { layer = "Rim", color = WHITE } } end,
	keyEdge = "YuleKey", keyFace = "NewYearFace",
	keys = function(Lifted)
		return {
			-- (The lights come on under the mouse: at rest the face reads plain.)
			fireworks = { name = "YuleLights", run = { period = 10, thick = 5, sides = "TB", lift = 0.35, rest = 0 }, over = KEY_OVER },
			champagne = { name = "YuleTrim", rim = KEY_GILT, key = { color = KEY_GILT }, over = KEY_OVER },
			party = { name = "YuleCanes", key = {}, run = { period = 4, thick = 4, sides = "TRBL" }, over = KEY_OVER },
		}
	end,
	options = function(pieces) return {
		{ key = "style", label = "Decorations", kind = "choice", default = "fireworks", desc = "What your pieces are dressed in.",
			choices = { { value = "fireworks", text = "Fireworks" }, { value = "champagne", text = "Champagne" },
				{ value = "party", text = "Party" } } },
		{ key = "lights", label = "Fireworks", kind = "choice", default = "accent", desc = "The color of the fireworks.",
			choices = { { value = "accent", text = "Your color" }, { value = "warm", text = "Gold" }, { value = "classic", text = "Many colors" } } },
		{ key = "show", label = "Fireworks show", kind = "switch", default = true, desc = "Fireworks going off behind your words." },
		{ key = "twinkle", label = "Sparkle", kind = "switch", default = true, desc = "The fireworks fade in turn." },
		{ key = "ball", label = "Mirror balls", kind = "choice", default = "mixed", choices = pieces,
			desc = "The mirror ball in a corner: one finish a corner, one a window, or one you pick." },
		{ key = "growth", label = "Corners", kind = "choice", default = "lush", desc = "How big the corners are.",
			choices = { { value = "lush", text = "Big" }, { value = "trim", text = "Small" } } },
		{ key = "glow", label = "Far lights", kind = "switch", default = true, desc = "Lights out of focus behind your pieces." },
		{ key = "confetti", label = "Confetti", kind = "switch", default = true, desc = "Confetti falling behind your pieces." },
	} end,
	bar = "gem",
	slot = "gilt",
	gilt = 0,   -- a ball's cap is gold whatever your color
	ground = "galaxy",
})
