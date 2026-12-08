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
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend

-- A file of the look's by its name: each path made once (a dress asks for dozens).
local ART = {}
local function Art(name)
	local file = ART[name]
	if not file then
		file = MEDIA .. name
		ART[name] = file
	end
	return file
end
local floor, min, max = math.floor, math.min, math.max

local WHITE = { 1, 1, 1 }
-- How far the fill leans to its dressing's night; a head's ribbon: how deep your color is in it, and how far the strip
-- leans to that; your color's deep shade a night leans to.
local TONE, RIBBON, STRIP, DEEP = 0.84, 0.40, 0.72, 0.2

-- The measures (units). A corner is SHARE of the piece's shorter side (MOST at most; a dressing may have its own),
-- lush from LUSH_AT, a sprig under it, none under LEAST; Trim keeps every corner a sprig, TRIM at most. A dressing
-- whose corner is one size shows it on any piece FIXED_LEAST across or more. Its art (one file shown at any size) has
-- the plate's corner PLATE of it in from its outer edges, lush or sprig. A side laid in whole cells is squeezed or
-- stretched to FIT[1] to FIT[2] of its size at most (past that it is laid at its own size). Its bauble's art is SPEC of the corner (the
-- plate's corner TOP_AT of it in from a top one's outer edges, FOOT_AT from a foot one's outer side and top). A side's
-- run: a band OUT outside the edge and IN inside, RUN long (tiling). A head's line: LINE long, LINE_BAND tall; at its
-- middle, on a line BOW_LEAST wide, a bow on two sprigs (BOW) and a bauble (LINE_BAUBLE, the line's middle LINE_AT in
-- it). The face: a tile FACE a side. The far lights: a band GLOW_BAND tall, GLOW_TILE long. The string's two circuits
-- fade from 1 to LOW and back, each at its own pace (PACE, each side and corner PACE_STEP apart) so they come and go
-- in turn; a bauble's star shows for STAR[1] seconds, every STAR[2] to STAR[3]. Snow: a flake for each FLAKE_AREA
-- square units of a piece (FLAKES at most), each FLAKE across, falling FALL over FLAKE_TIME[1] to FLAKE_TIME[2]
-- seconds, from a place FLAKE_CLEAR clear of the edge.
local M = {
	PLATE = 30 / 96, MOST = 76, SHARE = 0.5, LUSH_AT = 48, LEAST = 18, TRIM = 34, FIXED_LEAST = 30, FIT = { 0.8, 1.25 },
	SPEC = 0.5, TOP_AT = 30 / 48, FOOT_AT = { 33 / 48, 36 / 48 },
	OUT = 12, IN = 8, RUN = 256,
	LINE = 128, LINE_BAND = 8, BOW = { 30, 12 }, BOW_LEAST = 120, LINE_BAUBLE = { 12, 12 }, LINE_AT = { 6, 5 },
	FACE = 256, FACE_ALPHA = 0.75, FROST_ALPHA = 0.5, GLOW_BAND = 128, GLOW_TILE = 256, GLOW_PACE = 9,
	LOW = 0.3, PACE = { 3.4, 4.7 }, PACE_STEP = 0.35, STAR = { 0.9, 3.5, 7.5 },
	FLAKE_AREA = 6000, FLAKES = 10, FLAKE = 8, FALL = 30, FLAKE_TIME = { 7, 12 }, FLAKE_CLEAR = 14, FLAKE_ALPHA = 0.75,
	-- GAP: the frame's inner face stands this far past where a dressing's sides reach in (its `reach`). CLEAR: how much
	-- further in a window's content stands: none, the garland hangs over it (OVER).
	GAP = 3.5, CLEAR = 0,
	OVER = 20,                -- the garland's frame stands this many levels over the piece's: over what it holds (Build)
	HEAD_IN = 4,              -- how far in from an edge a run's needles reach: a header's words clear that
	-- A head's ribbon over its strip: its art TILE long (stretched to the head's height), its sheen and hems this
	-- strong, and the shadow it casts on the piece under it (CAST tall, SHADE dark at the head's foot).
	HEAD = { TILE = 256, SHEEN = 0.55, HEM = 0.8, CAST = 9, SHADE = 0.42 },
	-- The mini border (h.mini: a piece's simpler companion: a drawer, a card, a plaque, a meter): the garland at K of
	-- its size, drawn calm for that size (fir and lights alone). A side's run OUT outside the edge and IN inside (RUN
	-- long), running JOIN on past each corner so two sides cross there; a corner the sprig, MOST at most (none on a
	-- piece with no room for it, LEAST); the finer rim (RIM its slice); no far lights, no snow; its frame's inner face
	-- BORDER in. A circle's border (the look's `ring`): the calm run bent round it, a wreath.
	-- SLIM: a bar's housing (h.slim) shorter than this wears the rim alone: twice IN, and a line of words between.
	MINI = { K = 0.625, MOST = 25, LEAST = 16, OUT = 6.25, IN = 3.75, JOIN = 2.5, RIM = 6, BORDER = 4, SLIM = 15 },
}
-- The colors that are the look's own: the fir its face is tinted (or the frost), warm white light. (The night its fill
-- leans to is its dressing's: STYLES.)
local FIR, WARM = { 0.62, 0.92, 0.72 }, { 1, 0.80, 0.50 }
local FROST = { 0.78, 0.90, 1 }
local CORNERS = { "TL", "TR", "BL", "BR" }
local SIDES = { "Top", "Foot", "Left", "Right" }
local lines = setmetatable({}, { __mode = "k" })   -- owner -> the sets of its lines (below)
-- The regions' names, written once (a fit names every one of them). A side's run and a corner's growth are laid
-- bottom up: what is in your color, the piece's own colors over it, its highlights, the string's two circuits (and on
-- a corner a star). A bauble: its glass in your color, its own colors over it, its highlights.
local PARTS = { run = { "Key", "", "Light", "A", "B" }, corner = { "Key", "", "Light", "A", "B", "Star" }, bauble = { "Key", "", "Light" } }
local NAMES = { side = {}, corner = {}, bauble = {}, flake = {}, cap = { TL = "yuleCapTL", TR = "yuleCapTR" } }   -- (cap: snow on a top corner's bauble)
for _, side in ipairs(SIDES) do
	NAMES.side[side] = {}
	for i, part in ipairs(PARTS.run) do NAMES.side[side][i] = "yuleRun" .. part .. side end
end
for _, c in ipairs(CORNERS) do
	NAMES.corner[c], NAMES.bauble[c] = {}, {}
	for i, part in ipairs(PARTS.corner) do NAMES.corner[c][i] = "yuleCorner" .. part .. c end
	for i, part in ipairs(PARTS.bauble) do NAMES.bauble[c][i] = "yuleBauble" .. part .. c end
end
for i = 1, M.FLAKES do NAMES.flake[i] = "flake" .. i end

-- A bauble's finishes: the option's value, its files' key.
local FINISHES = {
	{ key = "glass", text = "Glass", file = "Glass" },
	{ key = "satin", text = "Satin", file = "Satin" },
	{ key = "mercury", text = "Mercury glass", file = "Mercury" },
	{ key = "banded", text = "Banded", file = "Banded" },
	{ key = "peppermint", text = "Peppermint", file = "Peppermint" },
	{ key = "reflector", text = "Reflector", file = "Reflector" },
}
local FINISH_FILE, FINISH_FILES = {}, {}
for i, finish in ipairs(FINISHES) do
	FINISH_FILE[finish.key] = finish.file
	FINISH_FILES[i] = finish.file
end

local function Option(x, key)
	return UI.LookOption(x, key, "yule")
end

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
-- sprigs of fir. frost: its face is frost on glass (the others': fir in shadow). night: the color a piece's fill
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
		frost = true, snowed = true, night = { 0.045, 0.095, 0.180 }, lean = 0.25, hem = { 0.80, 0.90, 1 }, margin = { 11, 5.25 }, reach = 7.5, flush = 2.5 },
	lights = { files = "String", lit = true, corner = true, bauble = {}, join = 0.6, cells = { 6, 6 }, short = 0.72, line = "string", most = 40, fixed = true,
		frost = true, night = { 0.055, 0.065, 0.165 }, lean = 0.25, hem = { 1, 0.84, 0.56 }, margin = { 10.5, 5.75 }, reach = 4, flush = 1 },
	baubles = { files = "Glass", key = true, corner = true, bauble = { T = true, B = true }, cells = { 7, 14 }, line = "tinsel", tie = true,
		hang = true, sprigs = true, night = { 0.030, 0.115, 0.070 }, hem = { 0.96, 0.78, 0.38 }, margin = { 11.5, 5.75 }, reach = 7.5, flush = 1 },
	canes = { files = "Candy", key = true, corner = true, bauble = {}, join = 3.6, line = "candy", tie = true, most = 68, frost = true,
		night = { 0.150, 0.030, 0.050 }, lean = 0.85, margin = { 7, 3.75 }, reach = 3, flush = 1.5 },
	trimmings = { files = "Trim", key = true, lit = true, corner = true, bauble = { T = true }, cells = { 7 }, line = "string", tie = true,
		hang = true, sprigs = true, snowed = true, night = { 0.030, 0.115, 0.070 }, hem = { 0.96, 0.78, 0.38 }, margin = { 10.5, 5.25 }, reach = 7.5, flush = 2 },
}
local RINGS = { lit = { light = true, glow = 0.35 }, keyed = { key = true, light = true } }

local function Style(x)
	return STYLES[Option(x, "style")] or STYLES.garland
end

-- A color given as a table or as a function.
local function Rgb(c)
	if type(c) == "function" then return c() end
	return c[1], c[2], c[3]
end

-- The night a piece's fill leans to: its dressing's, toward your color's deep shade as far as the dressing follows it.
local function Night(h)
	local style = Style(h)
	local n, k = style.night, style.lean or 0
	if k <= 0 then return n[1], n[2], n[3] end
	local r, g, b = Rgb(UI.LookAccent(h))
	return Blend(n[1], n[2], n[3], r * DEEP, g * DEEP, b * DEEP, k)
end

-- How far a dressing's sides run on past each corner (see STYLES). A mini with none of its own crosses its sides JOIN.
local function Join(style, mini)
	local j = style.join
	if not j then return mini and M.MINI.JOIN or 0 end
	return mini and j * M.MINI.K or j
end

-- How much of its tile a side of whole cells shows, and how far past a cell's end it starts: the nearest whole count
-- of them, or its own length when that would squeeze or stretch them too far. A side shorter than a cell, with a
-- dressing that says (short), shows the middle of one round its light, or round the clip between two.
local function Whole(long, cell, cells, short)
	local n = max(1, floor(long / cell + 0.5))
	local fit = long / (n * cell)
	if fit >= M.FIT[1] and fit <= M.FIT[2] then return n / cells, 0 end
	local part = long / cell
	if short and part < 1 then return part / cells, ((part >= short) and (1 - part) / 2 or 1 - part / 2) / cells end
	return long / (cell * cells), 0
end

-- Whether a dressing has part k of a run (1 yours, 2 its own, 3 its highlights, 4 and 5 the two circuits). A mini
-- with lights has nothing in your color.
local function Has(style, k, mini)
	if k == 1 then return style.key == true and not (mini and style.lit == true) end
	if k >= 4 then return style.lit == true end
	return true
end

-- ... and of corner c (6: its star, which glints off its great bauble).
local function CornerHas(style, k, c)
	if k == 6 then return style.bauble[c:sub(1, 1)] == true end
	return style.corner == true and Has(style, k)
end

-- The finish of a housing's (or a line's owner's) bauble in a corner: its files' key. Assorted: one finish of the
-- piece's own, the same every time (UI.LookPick); Mixed: one of each corner's own (the line's its top left's).
local function Finish(x, corner)
	local pick = Option(x, "bauble")
	if pick == "assorted" then return UI.LookPick(x, FINISH_FILES, "bauble") end
	if pick == "mixed" or pick == nil then return UI.LookPick(x, FINISH_FILES, "bauble" .. (corner or "TL")) end
	return FINISH_FILE[pick] or "Glass"
end

-- How far the face's parts follow the Background, on a window as on a piece: the face is the ground.
local function Through()
	return UI.LookThrough("yule")
end

-- Your color lifted toward white: the light it gives off. One function a color and a lift, kept: the theme knows a
-- color by what it is worn in, and a new one each dress would be learned again each time.
local lifted = {}
local function Lifted(accent, k)
	local made = lifted[k]
	if not made then
		made = setmetatable({}, { __mode = "k" })
		lifted[k] = made
	end
	local f = made[accent]
	if not f then
		f = function()
			local r, g, b = Rgb(accent)
			return r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
		end
		made[accent] = f
	end
	return f
end

-- The face's tint, frost or fir, and the far lights' in each string's color: kept the same way.
local FACE_TINT = {
	[true] = function() return FROST[1], FROST[2], FROST[3], M.FROST_ALPHA * Through() end,
	[false] = function() return FIR[1], FIR[2], FIR[3], M.FACE_ALPHA * Through() end,
}
local glows = setmetatable({}, { __mode = "k" })
local function GlowTint(lit)
	local f = glows[lit]
	if not f then
		f = function()
			local r, g, b = Rgb(lit)
			return r, g, b, Through()
		end
		glows[lit] = f
	end
	return f
end

-- The string's lights on a housing (or a line's owner): the endings of its two circuits' files and the color they are
-- tinted. Classic: lit in their own colors. Warm white and your color: white ones, tinted.
-- The endings of a run's or a corner's files, part by part (see Has; 6 a corner's star), by the lights' files.
local ENDS = { A = { "Key", "", "Light", "A", "B", "Twinkle" }, Am = { "Key", "", "Light", "Am", "Bm", "Twinkle" } }

local function Lights(x)
	local pick = Option(x, "lights")
	if pick == "warm" then return "Am", "Bm", WARM end
	if pick == "accent" then return "Am", "Bm", Lifted(UI.LookAccent(x), 0.35) end
	return "A", "B", WHITE
end

-- ------------------------------------------------------------------ the movement (the kit's: UI.LookBreath and kin)
local Twinkle, Still = UI.LookTwinkle, UI.LookStill

-- A circuit (1 or 2) fading at its own pace, `step` paces on from the first piece's; steady with Twinkle off.
local function Fade(t, x, circuit, step)
	t.yuleFades = Option(x, "twinkle") ~= false
	if not t.yuleFades then
		if t.shyBreath then t.shyBreath:Stop() end
		return
	end
	UI.LookBreath(t, M.PACE[circuit] + (step or 0) * M.PACE_STEP, M.LOW)
end

-- ------------------------------------------------------------------ built, dressed, fitted
local function Build(h, kit)
	local owner = kit.owner
	-- The garland hangs over what the piece holds: its runs, corners and baubles go onto a frame over the piece's own
	-- the first time it is worn (Over), the face and the rim staying under.
	h.yuleOwner, h.yuleRaised = owner, {}
	local function Tex(name, layer, sublevel, raised, added)
		local t = kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
		if raised then h.yuleRaised[#h.yuleRaised + 1] = t end
		if added then t:SetBlendMode("ADD") end
		return t
	end
	-- The face: far lights (added), fir in shadow over them.
	Tex("yuleGlow", "BACKGROUND", -5, false, true)
	Tex("yuleFace", "BACKGROUND", -4)
	kit.Out(h.yuleFace, -1)
	-- The edge: its shade, then each side's run.
	UI.LookWear(Tex("yuleRim", "BORDER", 0), MEDIA .. "YuleRim", nil, nil, 8)
	kit.Out(h.yuleRim, 0)
	for _, side in ipairs(SIDES) do
		for i, name in ipairs(NAMES.side[side]) do Tex(name, "BORDER", i, true, i >= 3) end
	end
	-- Each corner: its growth, its great bauble over it, and the star over the bauble (it glints off its glass). Made
	-- the first time a corner grows on the piece (a nameplate's never does), on the garland's frame if it has one.
	kit.Later("yuleCorners", function()
		local over = h.yuleOver
		for _, c in ipairs(CORNERS) do
			for i, name in ipairs(NAMES.corner[c]) do
				if i == 6 then Tex(name, "OVERLAY", 3, true, true) else Tex(name, "ARTWORK", i - 1, true, i >= 3) end
			end
			for i, name in ipairs(NAMES.bauble[c]) do Tex(name, "OVERLAY", i - 1, true, i >= 3) end
			if NAMES.cap[c] then Tex(NAMES.cap[c], "OVERLAY", 4, true) end
		end
		if over then
			for _, c in ipairs(CORNERS) do
				for _, name in ipairs(NAMES.corner[c]) do h[name]:SetParent(over) end
				for _, name in ipairs(NAMES.bauble[c]) do h[name]:SetParent(over) end
				if NAMES.cap[c] then h[NAMES.cap[c]]:SetParent(over) end
			end
		end
		h.yuleCornered = true
	end)
end

-- A corner's files: its growth's in the housing's dressing (the lush corner or the sprig; left or right) and its
-- bauble's. Their names before each part's ending (Art takes the whole name).
local function CornerFiles(h, c, lush)
	local where = c:sub(1, 1) == "B" and "Foot" or "Top"
	local side = c:sub(2, 2) == "R" and "R" or "L"
	local growth = "Yule" .. Style(h).files .. (lush and "Lush" or "Sprig") .. where .. side
	return growth, "YuleBauble" .. Finish(h, c) .. where .. side
end

-- The frame the garland hangs on, over a window's own (M.OVER levels up) or over the frame a piece says is drawn over
-- it (the minimap's map): the core's (UI.LookOver), asked for the first time the housing wears the look. It takes no
-- mouse: what is under it is clicked through it. Any other piece on screen (a unit frame, a card, the bars' housing)
-- keeps its garland under what it holds, its portrait and its bars whole.
local function Over(h)
	if h.yuleOver or not h.yuleOwner then return end
	local over = UI.LookOver(h, M.OVER)
	if not over then return end
	h.yuleOver = over
	for _, t in ipairs(h.yuleRaised) do t:SetParent(over) end
end

-- A set of regions tinted as its parts are (bottom up: yours, its own, its highlights, then the two circuits).
local function Paint(h, names, accent, lit)
	Theme.Tint(h[names[1]], accent, 1)
	Theme.Tint(h[names[2]], WHITE, 1)
	Theme.Tint(h[names[3]], WHITE, 1)
	if names[4] then
		Theme.Tint(h[names[4]], lit, 1)
		Theme.Tint(h[names[5]], lit, 1)
	end
end

-- Whether a piece wears the mini border round its sides: a mini, unless it is one shape with a piece that is none
-- (a strip docked under the chat): then it wears that piece's, so the two read as one (UI.Meet's grand).
local function Small(h)
	if h.mini ~= true then return false end
	if UI.Meet then
		local _, grand = UI.Meet.Reach(h, 0)
		if grand then return false end
	end
	return true
end

-- The sides' runs and the rim, the mini's or the full ones (Small), in the piece's colors.
local function WearSides(h, accent, a, b, lit)
	local mini = Small(h)
	UI.LookWear(h.yuleRim, Art(mini and "YuleRimMini" or "YuleRim"), nil, nil, mini and M.MINI.RIM or 8)
	local style = Style(h)
	local ends = ENDS[a]
	for i, side in ipairs(SIDES) do
		local across = i <= 2
		local wrapH, wrapV = across and "REPEAT" or "CLAMP", across and "CLAMP" or "REPEAT"
		local run = "Yule" .. style.files .. (mini and "Mini" or "Run") .. side
		local names = NAMES.side[side]
		for k = 1, #names do
			if Has(style, k, mini) then UI.LookWear(h[names[k]], Art(run .. ends[k]), wrapH, wrapV) end
		end
		Paint(h, names, accent, lit)
		Fade(h[names[4]], h, 1, i)
		Fade(h[names[5]], h, 2, i)
	end
	return mini
end

-- The corners in the piece's colors, its lights fading and its stars twinkling (once they are made: Fit).
local function DressCorners(h, accent, lit)
	for i, c in ipairs(CORNERS) do
		local names = NAMES.corner[c]
		Paint(h, names, accent, lit)
		Theme.Tint(h[names[6]], WHITE, 1)
		Paint(h, NAMES.bauble[c], accent)
		local cap = NAMES.cap[c]
		if cap then
			UI.LookWear(h[cap], Art("YuleBaubleSnowTop" .. c:sub(2, 2)))
			Theme.Tint(h[cap], WHITE, 1)
		end
		Fade(h[names[4]], h, 1, i + 4)
		Fade(h[names[5]], h, 2, i + 4)
		local u = UI.LookSeed(h, "star" .. c)
		Twinkle(h[names[6]], M.STAR[2] + u * (M.STAR[3] - M.STAR[2]))
	end
end

local function Dress(h)
	Over(h)
	local accent = UI.LookAccent(h)
	local a, b, lit = Lights(h)
	local mini = h.mini == true
	-- The face: frost on glass, or fir in shadow behind the tree's boughs.
	local icy = Style(h).frost == true
	UI.LookWear(h.yuleFace, Art(icy and "YuleFrost" or "YuleFace"), "REPEAT", "REPEAT")
	Theme.Tint(h.yuleFace, FACE_TINT[icy])
	h.yuleFace:Show()
	-- The far lights: in the classic colors, or white ones in the string's color.
	local far = not mini and Option(h, "glow") ~= false
	if far then
		UI.LookWear(h.yuleGlow, Art(a == "A" and "YuleGlowClassic" or "YuleGlow"), "REPEAT", "CLAMP")
		Theme.Tint(h.yuleGlow, GlowTint(lit))
		UI.LookBreath(h.yuleGlow, M.GLOW_PACE, 0.6)
	end
	h.yuleGlow:SetShown(far)
	h.yuleRim:Show()
	h.yuleSmall = WearSides(h, accent, a, b, lit)
	if h.yuleCornered then DressCorners(h, accent, lit) end
	-- The lines on this housing's own owner, as it wears its lights and its bauble now.
	for _, set in ipairs(lines[h.owner] or {}) do set.lay() end
end

-- A region hung from one corner of the plate: its `point` on the plate's `at`, x and y from there, on whole pixels.
local function Hang(t, g, point, at, x, y)
	t:SetPoint(point, g.to, at, UI.Px(x, g.per), UI.Px(y, g.per))
end

-- The sides' runs laid along their edges, each a band OUT outside its edge and IN inside, running J on past each
-- corner: hung from the edge itself, so a piece of another size moves none of them.
local function Bands(h, g, OUT, IN, J)
	local i = g.inset
	for _, name in ipairs(NAMES.side.Top) do
		local t = h[name]
		t:ClearAllPoints()
		Hang(t, g, "TOPLEFT", "TOPLEFT", i[1] - J, -i[2] + OUT)
		Hang(t, g, "BOTTOMRIGHT", "TOPRIGHT", -i[3] + J, -i[2] - IN)
	end
	for _, name in ipairs(NAMES.side.Foot) do
		local t = h[name]
		t:ClearAllPoints()
		Hang(t, g, "TOPLEFT", "BOTTOMLEFT", i[1] - J, i[4] + IN)
		Hang(t, g, "BOTTOMRIGHT", "BOTTOMRIGHT", -i[3] + J, i[4] - OUT)
	end
	for _, name in ipairs(NAMES.side.Left) do
		local t = h[name]
		t:ClearAllPoints()
		Hang(t, g, "TOPLEFT", "TOPLEFT", i[1] - OUT, -i[2] + J)
		Hang(t, g, "BOTTOMRIGHT", "BOTTOMLEFT", i[1] + IN, i[4] - J)
	end
	for _, name in ipairs(NAMES.side.Right) do
		local t = h[name]
		t:ClearAllPoints()
		Hang(t, g, "TOPLEFT", "TOPRIGHT", -i[3] - IN, -i[2] + J)
		Hang(t, g, "BOTTOMRIGHT", "BOTTOMRIGHT", -i[3] + OUT, i[4] - J)
	end
end

-- One side's runs: where along the tile they start, and how much of it they show.
local function Run(h, side, at, across, long)
	for _, name in ipairs(NAMES.side[side]) do
		if across then h[name]:SetTexCoord(at, at + long, 0, 1) else h[name]:SetTexCoord(0, 1, at, at + long) end
	end
end

-- A corner's growth D a side, the plate's corner p in from its outer edges, and its bauble s a side where the art has
-- the plate's corner: each hung from its own corner of the plate.
local function Corner(h, g, c, D, p, s)
	local right, foot = c:sub(2, 2) == "R", c:sub(1, 1) == "B"
	local i = g.inset
	local point = (foot and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
	local x = right and -i[3] + p or i[1] - p
	local y = foot and i[4] - p or -i[2] + p
	for _, name in ipairs(NAMES.corner[c]) do
		local t = h[name]
		t:ClearAllPoints()
		Hang(t, g, point, point, x, y)
		t:SetSize(D, D)
	end
	local ax = foot and M.FOOT_AT[1] * s or M.TOP_AT * s
	local ay = foot and M.FOOT_AT[2] * s or M.TOP_AT * s
	local top = right and "TOPRIGHT" or "TOPLEFT"
	local gx = right and -i[3] + ax or i[1] - ax
	local gy = foot and i[4] + ay or -i[2] + ay
	for _, name in ipairs(NAMES.bauble[c]) do
		local t = h[name]
		t:ClearAllPoints()
		Hang(t, g, top, point, gx, gy)
		t:SetSize(s, s)
	end
	local cap = NAMES.cap[c] and h[NAMES.cap[c]]
	if cap then
		cap:ClearAllPoints()
		Hang(cap, g, top, point, gx, gy)
		cap:SetSize(s, s)
	end
end

-- Whether anchors hung from the plate would land where they stand: the plate, its scale, its inset and up to three
-- measures of their own, kept in `was[key]`. Hung again only when one moved: a look worn again keeps its garland's
-- places (nothing of another look moves them).
local function Same(was, key, g, a, b, c)
	local k = was[key]
	if not k then
		k = {}
		was[key] = k
	end
	local i = g.inset
	if k[1] == g.to and k[2] == g.per and k[3] == i[1] and k[4] == i[2] and k[5] == i[3] and k[6] == i[4]
		and k[7] == a and k[8] == b and k[9] == c then return true end
	k[1], k[2], k[3], k[4], k[5], k[6], k[7], k[8], k[9] = g.to, g.per, i[1], i[2], i[3], i[4], a, b, c
	return false
end

local function Fit(h, g)
	local w, tall = g.w or 0, g.tall or 0
	local mini = h.mini == true
	-- The face, from a place of the piece's own.
	local u, v = UI.LookSeed(h, "boughs")
	h.yuleFace:SetTexCoord(u, u + w / M.FACE, v, v + tall / M.FACE)
	-- The far lights: a band under the head, as tall as its art (a shorter piece shows the part nearest the top, none
	-- with no room), from a place of the piece's own along its tile.
	if not mini and Option(h, "glow") ~= false then
		local along = UI.LookSeed(h, "glow")
		local wide, head, foot = w - 2, g.head or 0, g.foot or 0
		local k = min(M.GLOW_BAND, tall - 2 - head - foot)
		UI.LookBox(h.yuleGlow, g, 1, 1 + head, 1, tall - 1 - head - k)
		h.yuleGlow:SetTexCoord(along, along + wide / M.GLOW_TILE, 0, k / M.GLOW_BAND)
		h.yuleGlow:SetShown(k >= 1)
	end
	-- The runs along the sides: each from a place of its own along the tile. (A mini's sides run J on past each
	-- corner, crossing there.) Hung once a dress; a fit lays only how much of the tile each shows.
	local style = Style(h)
	local a, b = UI.LookSeed(h, "garland")
	local dressed = h.dressed or 0   -- (0: fitted before its first dress, as a head's line laid while it is dressed can)
	local was = h.yuleLaid
	if not was then
		was = {}
		h.yuleLaid = was
	end
	-- (Docked to a piece that is no mini, or let go of it: its sides worn again, the full ones or the mini's.)
	local small = Small(h)
	if h.yuleSmall ~= nil and small ~= h.yuleSmall then
		local la, lb, lit = Lights(h)
		h.yuleSmall = WearSides(h, UI.LookAccent(h), la, lb, lit)
		was.bandsAt, was.sides = nil, nil
	end
	local OUT, IN, RUN = M.OUT, M.IN, M.RUN
	if small then OUT, IN = M.MINI.OUT, M.MINI.IN end
	local J = Join(style, small)
	if not Same(was, "bandsAt", g, OUT, IN, J) then
		was.sides = nil
		Bands(h, g, OUT, IN, J)
	end
	local across, down = w + 2 * J, tall + 2 * J
	local cells = style.cells and style.cells[small and 2 or 1]
	if cells then
		-- Whole cells, from one of the piece's own: each side begins and ends between two of its lights (or baubles).
		local cell = RUN / cells
		local wide, wa = Whole(across, cell, cells, style.short)
		local high, ha = Whole(down, cell, cells, style.short)
		local ka, kb = floor(a * cells), floor(b * cells)
		Run(h, "Top", ka / cells + wa, true, wide)
		Run(h, "Foot", ((ka + 5) % cells) / cells + wa, true, wide)
		Run(h, "Left", kb / cells + ha, false, high)
		Run(h, "Right", ((kb + 9) % cells) / cells + ha, false, high)
	else
		Run(h, "Top", a, true, across / RUN)
		Run(h, "Foot", (a + 0.37) % 1, true, across / RUN)
		Run(h, "Left", b, false, down / RUN)
		Run(h, "Right", (b + 0.53) % 1, false, down / RUN)
	end
	-- (A bar's housing too short for it wears the rim alone: a garland would lie over what it holds.)
	local bare = h.slim == true and tall < M.MINI.SLIM
	h.noCorners = bare or nil   -- (it carries no outline on: UI.Meet)
	local shown = not bare and w >= 2 * IN and tall >= 2 * IN
	if was.sides ~= shown then
		was.sides = shown
		for _, side in ipairs(SIDES) do
			for k, name in ipairs(NAMES.side[side]) do h[name]:SetShown(shown and Has(style, k, small)) end
		end
	end
	-- The corners: as big as the piece has room for; the sprig on a small piece (or always, trimmed).
	-- (Standing against other pieces, as big as the whole shape's run there has room for: UI.Meet.)
	local trim = Option(h, "growth") == "trim"
	local most = style.most or M.MOST
	local side, grand = min(w, tall), false
	if UI.Meet then side, grand = UI.Meet.Reach(h, side) end
	local D = floor(min(trim and min(M.TRIM, most) or most, side * M.SHARE))
	local lush = not trim and D >= M.LUSH_AT
	local grown = D >= M.LEAST
	if mini and not grand then
		-- The mini's corner: the sprig, smaller; none on a piece too small for it. (One shape with a piece that is no
		-- mini, it wears that piece's corner.)
		D, lush = floor(min(M.MINI.MOST, side * M.SHARE)), false
		grown = D >= M.MINI.LEAST
		if style.fixed then D, grown = M.MINI.MOST, side >= M.MINI.LEAST end
	elseif style.fixed then
		-- One size on any piece: as big as the same thing along a side.
		D, lush, grown = most, false, side >= M.FIXED_LEAST
	end
	if bare then grown = false end
	-- (The corners made the first time one grows: dressed then, and laid below as after a dress.)
	if grown and UI.LookMade(h, "yuleCorners") then
		local _, _, lit = Lights(h)
		DressCorners(h, UI.LookAccent(h), lit)
		was.art, was.cornersAt, was.grown = nil, nil, nil
	end
	-- A corner's art is the piece's for a dress and its growth (lush or the sprig), its place for a dress and a size,
	-- and whether it shows for a dress and whether it has grown: each set when it is another (a piece gliding wider
	-- keeps all three). None while no corner has grown: they aren't made.
	if h.yuleCornered then
		if was.art ~= dressed or was.lush ~= lush then
			was.art, was.lush = dressed, lush
			local ends = ENDS[(Lights(h))]
			for _, c in ipairs(CORNERS) do
				local growth, bauble = CornerFiles(h, c, lush)
				for i, name in ipairs(NAMES.corner[c]) do
					if CornerHas(style, i, c) then UI.LookWear(h[name], Art(growth .. ends[i])) end
				end
				for i, name in ipairs(NAMES.bauble[c]) do UI.LookWear(h[name], Art(bauble .. ends[i])) end
			end
		end
		if not Same(was, "cornersAt", g, D) then
			for _, c in ipairs(CORNERS) do Corner(h, g, c, D, D * M.PLATE, D * M.SPEC) end
		end
		if was.grown ~= dressed or was.grew ~= grown then
			was.grown, was.grew = dressed, grown
			for _, c in ipairs(CORNERS) do
				local hung = grown and style.bauble[c:sub(1, 1)] == true
				for i, name in ipairs(NAMES.corner[c]) do h[name]:SetShown(grown and CornerHas(style, i, c)) end
				for _, name in ipairs(NAMES.bauble[c]) do h[name]:SetShown(hung) end
				if NAMES.cap[c] then h[NAMES.cap[c]]:SetShown(hung and style.snowed == true) end
			end
		end
	end
	-- Snow falling over the face, as many flakes as the piece is big, each from a place of its own. A flake is dressed
	-- once a dress and set falling once: a fit only puts it where the piece's size has it now.
	local pool = UI.LookPool(h, "yuleFlake", "BACKGROUND", -3, true)
	local count = 0
	if not mini and Option(h, "snow") ~= false and w > 2 * M.FLAKE_CLEAR and tall > 2 * M.FLAKE_CLEAR + M.FALL then
		count = min(M.FLAKES, floor(w * tall / M.FLAKE_AREA))
	end
	for i = 1, count do
		local t = pool:Get(i)
		if t.yuleDressed ~= h.dressed then
			t.yuleDressed = h.dressed
			UI.LookWear(t, Art("YuleMote"))
			Theme.Tint(t, WHITE, M.FLAKE_ALPHA)
		end
		local fx, fy = UI.LookSeed(h, NAMES.flake[i])
		local size = M.FLAKE * (0.6 + 0.4 * fx)
		local mx = M.FLAKE_CLEAR + fx * (w - 2 * M.FLAKE_CLEAR)
		local my = M.FLAKE_CLEAR + fy * (tall - 2 * M.FLAKE_CLEAR - M.FALL)
		-- (Where it stood already, at its size: left there.)
		local x, y = g.inset[1] + mx, -g.inset[2] - my
		if t.yuleTo ~= g.to or t.yuleX ~= x or t.yuleY ~= y or t.yuleSize ~= size then
			t.yuleTo, t.yuleX, t.yuleY, t.yuleSize = g.to, x, y, size
			t:SetSize(size, size)
			t:ClearAllPoints()
			t:SetPoint("CENTER", g.to, "TOPLEFT", x, y)
		end
		t:Show()
		t.yuleFalls = true
		UI.LookDrift(t, (fy - 0.5) * 8, -M.FALL * (0.7 + 0.3 * fx), M.FLAKE_TIME[1] + fy * (M.FLAKE_TIME[2] - M.FLAKE_TIME[1]))
	end
	for i = count + 1, #pool.list do
		local t = pool.list[i]
		if t.yuleFalls then
			Still(t)
			t.yuleFalls = nil
		end
	end
	pool:Done(count)
end

-- ------------------------------------------------------------------ a head's line
-- In the piece's dressing (its STYLES line): the string hung along it in swags, a small light every few units; a
-- strand of gold tinsel; or a thin stick of candy. From a place of the piece's own; on a line wide enough a bow at
-- its middle (on two sprigs of fir where the dressing has fir) and the piece's bauble hung under it, where the
-- dressing has them; the line itself put away. Laid again when the line changes width and when the piece is dressed.
-- The head over it is a satin ribbon, not a painted band: over the strip (your color's deep shade) its folds and
-- creases, the sheen along it, a hem sewn along its top in the dressing's own thread, and under the line the shadow
-- the ribbon casts on the piece. They lie under the head's words (shyUnder).
local LINES = { string = "YuleLine", tinsel = "YuleGlassLine", candy = "YuleCandyLine" }
-- A line's parts by what its length moves: the runs along it, the head's ribbon, what hangs from its bow.
local LINE_PARTS = { runs = { "band", "cord", "gloss", "a", "b" }, head = { "satin", "sheen", "hem" }, hung = { "key", "bauble", "light" } }
local function Line(owner, line, strip)
	local set = { owner = owner, line = line }
	if strip then
		local host = strip:GetParent()
		local function Under(sublevel, added)
			local t = host:CreateTexture(nil, "BACKGROUND", nil, sublevel)
			if added then t:SetBlendMode("ADD") end
			t.shyUnder = true
			t:SetAllPoints(strip)
			return t
		end
		set.cast = UI.HeadCast(strip, M.HEAD.CAST, M.HEAD.SHADE)
		set.satin, set.sheen, set.hem = Under(0), Under(1, true), Under(2)
		set.v = UI.LookSeed({ owner = owner }, "head")
	end
	local function Tex(sublevel, added)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, sublevel)
		if added then t:SetBlendMode("ADD") end
		return t
	end
	set.band, set.cord, set.gloss, set.a, set.b = Tex(0), Tex(1), Tex(2, true), Tex(2, true), Tex(2, true)
	for _, t in ipairs({ set.band, set.cord, set.gloss, set.a, set.b }) do
		t:SetPoint("TOPLEFT", line, "LEFT", 0, M.LINE_BAND / 2)
		t:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, -M.LINE_BAND / 2)
	end
	set.bowKey, set.bow = Tex(3), Tex(4)
	for _, t in ipairs({ set.bowKey, set.bow }) do
		t:SetSize(M.BOW[1], M.BOW[2])
		t:SetPoint("CENTER", line, "CENTER")
	end
	set.key, set.bauble, set.light = Tex(5), Tex(6), Tex(7, true)
	for _, t in ipairs({ set.key, set.bauble, set.light }) do
		t:SetSize(M.LINE_BAUBLE[1], M.LINE_BAUBLE[2])
		t:SetPoint("TOPLEFT", line, "CENTER", -M.LINE_AT[1], M.LINE_AT[2])
	end
	set.u = UI.LookSeed({ owner = owner }, "line")
	-- Dressed (its lights, its bauble, their colors) when its piece is, and laid by its width; `sized`: only laid, and
	-- only at another width (its owner's size script runs at every step of a glide).
	function set.lay(sized)
		if sized ~= true then
			local accent = UI.LookAccent(owner)
			local a, b, lit = Lights(owner)
			local file = "YuleBauble" .. Finish(owner) .. "Line"
			local style = Style(owner)
			local kind = style.line
			local cord = LINES[kind]
			set.style = style
			UI.LookWear(set.cord, Art(cord), "REPEAT", "CLAMP")
			if kind == "candy" then UI.LookWear(set.band, Art(cord .. "Key"), "REPEAT", "CLAMP") end
			if kind ~= "tinsel" then UI.LookWear(set.gloss, Art(cord .. "Light"), "REPEAT", "CLAMP") end
			if kind == "string" then
				UI.LookWear(set.a, Art(cord .. a), "REPEAT", "CLAMP")
				UI.LookWear(set.b, Art(cord .. b), "REPEAT", "CLAMP")
			end
			-- (By alpha: the line shows all its parts whenever it is shown, UI.LookLine.)
			set.band:SetAlpha(kind == "candy" and 1 or 0)
			set.gloss:SetAlpha(kind ~= "tinsel" and 1 or 0)
			set.a:SetAlpha(kind == "string" and 1 or 0)
			set.b:SetAlpha(kind == "string" and 1 or 0)
			Theme.Tint(set.band, accent, 1)
			UI.LookWear(set.bowKey, Art("YuleBowKey"))
			UI.LookWear(set.bow, Art("YuleBow"))
			UI.LookWear(set.key, Art(file .. "Key"))
			UI.LookWear(set.bauble, Art(file))
			UI.LookWear(set.light, Art(file .. "Light"))
			Theme.Tint(set.cord, WHITE, 1)
			Theme.Tint(set.gloss, WHITE, 1)
			Theme.Tint(set.a, lit, 1)
			Theme.Tint(set.b, lit, 1)
			Theme.Tint(set.bowKey, accent, 1)
			Theme.Tint(set.bow, WHITE, 1)
			Theme.Tint(set.key, accent, 1)
			Theme.Tint(set.bauble, WHITE, 1)
			Theme.Tint(set.light, WHITE, 1)
			if set.satin then
				UI.LookWear(set.satin, Art("YuleHead"), "REPEAT", "CLAMP")
				UI.LookWear(set.sheen, Art("YuleHeadLight"), "REPEAT", "CLAMP")
				UI.LookWear(set.hem, Art("YuleHeadHem"), "REPEAT", "CLAMP")
				Theme.Tint(set.satin, WHITE, 1)
				Theme.Tint(set.sheen, Lifted(accent, 0.6), M.HEAD.SHEEN)
				Theme.Tint(set.hem, style.hem or WHITE, M.HEAD.HEM)
			end
			-- (Only a string of lights twinkles: a fade's alpha would show a circuit the dressing has none of.)
			if kind == "string" then
				Fade(set.a, owner, 1, 9)
				Fade(set.b, owner, 2, 9)
			else
				Still(set.a)
				Still(set.b)
			end
			set.wide = nil
		end
		local w = line:GetWidth()
		if not w or issecretvalue(w) or w <= 0 or w == set.wide then return end
		set.wide = w
		local u = set.u
		for _, k in ipairs(LINE_PARTS.runs) do set[k]:SetTexCoord(u, u + w / M.LINE, 0, 1) end
		if set.satin then
			local v = set.v
			for _, k in ipairs(LINE_PARTS.head) do set[k]:SetTexCoord(v, v + w / M.HEAD.TILE, 0, 1) end
		end
		local style = set.style or STYLES.garland
		local room = w >= M.BOW_LEAST
		set.bowKey:SetAlpha(room and style.tie and 1 or 0)
		set.bow:SetAlpha(room and style.sprigs and 1 or 0)
		local hung = room and style.hang and 1 or 0
		for _, k in ipairs(LINE_PARTS.hung) do set[k]:SetAlpha(hung) end
	end
	local function Sized() set.lay(true) end
	local mine = lines[owner] or {}
	lines[owner] = mine
	mine[#mine + 1] = set
	if owner.HookScript and owner:HasScript("OnSizeChanged") then owner:HookScript("OnSizeChanged", Sized) end
	C_Timer.After(0, Sized)
	set.lay()
	return { set.band, set.cord, set.gloss, set.a, set.b, set.bowKey, set.bow, set.key, set.bauble, set.light,
		set.cast, set.satin, set.sheen, set.hem }, set.lay
end

-- ------------------------------------------------------------------ buttons
-- A button: its dressing's own edge (fir with berries in your color, a cord of bulbs, a gilt collar, a cane striped
-- in your color, a satin ribbon with a gilt thread), its face glass in your color's deep shade as a bauble's is, fir
-- in shadow over it, and your color's light inside the edge, brighter under the mouse.
local KEY_GILT, KEY_OVER = { 0.96, 0.78, 0.38 }, { lift = 0.3, a = 0.9, rest = 0.25 }
local KEYS = {
	garland = { name = "YuleGarland", key = {}, run = { period = 6, thick = 4, sides = "TRBL", color = WHITE }, over = KEY_OVER },
	lights = { name = "YuleLights", run = { period = 10, thick = 5, sides = "TB", lift = 0.35, rest = 0.9 }, over = KEY_OVER },
	baubles = { name = "YuleBaubles", rim = KEY_GILT, over = KEY_OVER },
	canes = { name = "YuleCanes", key = {}, run = { period = 4, thick = 4, sides = "TRBL" }, over = KEY_OVER },
	trimmings = { name = "YuleTrim", rim = Lifted(Theme.Accent, 0.12), key = { color = KEY_GILT }, over = KEY_OVER },
}

UI.KEY_MAKES.yule = { edge = { MEDIA .. "YuleKey", 6 }, rim = "white",
	art = function(f) return KEYS[Option(f, "style")] or KEYS.garland end,
	lean = function()
		local r, g, b = Theme.Accent()
		return r * RIBBON, g * RIBBON, b * RIBBON, 0.45
	end,
	grain = 0.4, face = function() return MEDIA .. "YuleFace" end,
	hover = { color = Lifted(Theme.Accent, 0.5), lift = 0.12, light = 0 } }

-- ------------------------------------------------------------------ the kind
-- (CORNER: what stands at each corner, left off one that stands against another piece.)
local EDGE, CORNER = { "yuleRim" }, {}
for _, side in ipairs(SIDES) do
	for _, name in ipairs(NAMES.side[side]) do EDGE[#EDGE + 1] = name end
end
-- (SIDE: a side's run, left off where the piece beside it wears the one between them.)
local SIDE = { T = NAMES.side.Top, B = NAMES.side.Foot, L = NAMES.side.Left, R = NAMES.side.Right }
for _, c in ipairs(CORNERS) do
	local at = {}
	CORNER[c] = at
	for _, name in ipairs(NAMES.corner[c]) do at[#at + 1] = name end
	for _, name in ipairs(NAMES.bauble[c]) do at[#at + 1] = name end
	if NAMES.cap[c] then at[#at + 1] = NAMES.cap[c] end
	for _, name in ipairs(at) do EDGE[#EDGE + 1] = name end
end

local BAUBLE_CHOICES = { { value = "mixed", text = "Mixed" }, { value = "assorted", text = "Assorted" } }
for _, finish in ipairs(FINISHES) do BAUBLE_CHOICES[#BAUBLE_CHOICES + 1] = { value = finish.key, text = finish.text } end

local function Tone(r, g, b, k, h)
	local nr, ng, nb = Night(h)
	return Blend(r, g, b, nr, ng, nb, k)
end

UI.LookKind("yule", {
	name = "Winter Veil",
	-- A frosted line, as a pane is etched with ice.
	divider = { lines = { { 0, "light", 0.4 }, { 1, "dark", 0.15 } } },
	strength = 72, wells = 100,
	words = "Every piece dressed for the holiday: a snowy garland, string lights, a tree hung with baubles, candy canes, or all of it.",
	short = "Festive",
	options = {
		{ key = "style", label = "Decorations", kind = "choice", default = "garland", desc = "What your pieces are dressed in.",
			choices = { { value = "garland", text = "Snowy garland" }, { value = "lights", text = "String lights" },
				{ value = "baubles", text = "Tree and baubles" }, { value = "canes", text = "Candy canes" },
				{ value = "trimmings", text = "All the trimmings" } } },
		{ key = "lights", label = "Lights", kind = "choice", default = "classic", desc = "The color of your lights.",
			choices = { { value = "classic", text = "Classic colors" }, { value = "warm", text = "Warm white" }, { value = "accent", text = "Your color" } } },
		{ key = "twinkle", label = "Twinkle", kind = "switch", default = true, desc = "The lights fade in turn." },
		{ key = "bauble", label = "Big baubles", kind = "choice", default = "mixed", choices = BAUBLE_CHOICES,
			desc = "The big bauble in a corner: one finish a corner, one a window, or one you pick." },
		{ key = "growth", label = "Corners", kind = "choice", default = "lush", desc = "How big the corners are.",
			choices = { { value = "lush", text = "Big" }, { value = "trim", text = "Small" } } },
		{ key = "glow", label = "Far lights", kind = "switch", default = true, desc = "Lights out of focus behind your pieces." },
		{ key = "snow", label = "Snowfall", kind = "switch", default = true, desc = "Snowflakes falling behind your pieces." },
	},
	density = UI.LookDense(0.6, 1.6),
	fill = function(r, g, b, a, h)
		r, g, b = Tone(r, g, b, TONE, h)
		return r, g, b, a
	end,
	-- A head: a satin ribbon in your color's deep shade across the piece, a sheen on it; its words stand on that.
	strip = function(r, g, b, a, h)
		r, g, b = Tone(r, g, b, TONE, h)
		local ar, ag, ab = Rgb(UI.LookAccent(h))
		r, g, b = Blend(r, g, b, ar * RIBBON, ag * RIBBON, ab * RIBBON, STRIP)
		return r, g, b, a, false   -- (no plain gloss: the ribbon over it has its own sheen, Line)
	end,
	toneFill = function(r, g, b) return Tone(r, g, b, 0.55) end,   -- (a control's: the theme's dressing's night)
	shade = 0.8,
	inset = 1,
	border = function(h) return h and h.mini and M.MINI.BORDER or Style(h).reach + M.GAP end,
	reach = function(h) return not (h and h.mini) and Style(h).reach or nil end,
	flush = function(h) return not (h and h.mini) and Style(h).flush or nil end,
	-- A piece on screen (a unit frame, a card) keeps its garland under what it holds (Over): its bars and rows clear
	-- the needles alone, HEAD_IN in. A window, a mini or a look asked by name keeps the border.
	inside = function(h)
		local owner = h and h.owner
		if not owner or h.mini or owner.shyWindow then return nil end
		return M.HEAD_IN
	end,
	-- (Round a header its words and controls clear the garland's needles, HEAD_IN in: its clear gap is content's.)
	headIn = function(h) return h and h.mini and M.MINI.BORDER or M.HEAD_IN end,
	-- (The garland hangs past the piece's edge too: what stands against a piece from outside keeps clear of it.)
	out = function(h) return h and h.mini and M.MINI.OUT or M.OUT end,
	-- The mini border as files, for whoever lays it with no housing (a nameplate: nothing on it may be measured). Its
	-- <file>Key there is the string's lights, lit in your color.
	miniArt = function()
		local style = Style()
		local files = MEDIA .. "Yule" .. style.files .. "Mini"
		return { rim = MEDIA .. "YuleRimMini", rimSlice = M.MINI.RIM, band = M.MINI.OUT + M.MINI.IN, out = M.MINI.OUT,
			run = M.RUN, join = Join(style, true),
			sides = { Top = files .. "Top", Foot = files .. "Foot", Left = files .. "Left", Right = files .. "Right" } }
	end,
	-- A circle's border (UI.LookRingFiles): the dressing's calm run bent round it (the garland a wreath), its lights
	-- in your color.
	ring = function()
		local style = Style()
		return UI.LookRingFiles(MEDIA .. "Yule" .. style.files .. "Ring", style.lit and RINGS.lit or RINGS.keyed)
	end,
	-- What stands beside a piece keeps clear of the dressing's sides. (A bar's housing asks for none: it stands where
	-- its bars put it.)
	margin = function(mini, x)
		if x and x.slim == true then return 0 end
		return Style(x).margin[mini and 2 or 1]
	end,
	content = M.CLEAR,
	text = "shadow",   -- words are set off from the frost or the fir behind them while no text effect is picked
	face = { "yuleGlow", "yuleFace", "yuleFlake" },
	-- A chat bubble's tail (UI.LookTail): the mini rim, and with the garland its snowy fir along the foot carried on
	-- round it, over the dressing's own ground.
	tail = function(h)
		local style = Style(h)
		local layers = { { layer = "Rim", color = WHITE } }
		if style == STYLES.garland then layers[2] = { layer = "Fir", color = WHITE } end
		if style.frost then
			return "Yule", layers, { { fill = true }, { file = MEDIA .. "YuleFrost", tile = M.FACE, color = FROST, alpha = M.FROST_ALPHA } }
		end
		return "Yule", layers, { { fill = true }, { file = MEDIA .. "YuleFace", tile = M.FACE, color = FIR, alpha = M.FACE_ALPHA } }
	end,
	edge = EDGE,
	corners = CORNER,
	sides = SIDE,
	bar = "cane",
	slot = "gilt",
	gilt = 0,   -- a bauble's cap is gold whatever your color
	ground = "frost",
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
