-- The holiday looks' engine: every housing dressed for a holiday, one of a few ways (the Decorations option). Each
-- look is a def (Looks/Yule.lua and its kin): its art, dressings, finishes, face and words. A side's run of art in
-- whole cells, a corner's growth with a great piece in it, a head's ribbon with a line and a bow, a face behind it all,
-- far lights out of focus and motes falling. The lights: two circuits fading in turn (the Twinkle option). The game
-- runs every movement itself (the kit's UI.LookBreath, LookTwinkle and LookDrift): no Lua a frame, and none on a
-- housing not shown.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend

-- A holiday look from its def (Looks/Yule.lua and its kin): one engine, each look its own art, dressings, finishes,
-- face and words. def.key names its option set and its regions; def.art starts its files' names.
function UI.HolidayLook(def)
local K, P = def.key, def.art
-- A region's name on a housing: the look's key and the part (yuleRaised).
local KEY = setmetatable({}, { __index = function(t, k)
	local v = K .. k
	t[k] = v
	return v
end })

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
	SPEC = 0.5, TOP_AT = 17 / 48, FOOT_AT = { 20 / 48, 34 / 48 },
	OUT = 12, IN = 8, RUN = 256,
	LINE = 128, LINE_BAND = 8, BOW = { 30, 12 }, BOW_LEAST = 120, LINE_BAUBLE = { 12, 12 }, LINE_AT = { 6, 5 },
	FACE = 256, GLOW_BAND = 128, GLOW_TILE = 256, GLOW_PACE = 9,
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
-- Warm white light. (The night its fill leans to is its dressing's: STYLES.)
local WARM = def.warm or { 1, 0.80, 0.50 }
local CORNERS = { "TL", "TR", "BL", "BR" }
local SIDES = { "Top", "Foot", "Left", "Right" }
local lines = setmetatable({}, { __mode = "k" })   -- owner -> the sets of its lines (below)
-- The regions' names, written once (a fit names every one of them). A side's run and a corner's growth are laid
-- bottom up: what is in your color, the piece's own colors over it, its highlights, the string's two circuits (and on
-- a corner a star). A bauble: its glass in your color, its own colors over it, its highlights.
local PARTS = { run = { "Key", "", "Light", "A", "B" }, corner = { "Key", "", "Light", "A", "B", "Star" }, bauble = { "Key", "", "Light" } }
local NAMES = { side = {}, corner = {}, bauble = {}, flake = {}, cap = def.cap and { TL = KEY.CapTL, TR = KEY.CapTR } or {} }   -- (cap: snow on a top corner's bauble)
for _, side in ipairs(SIDES) do
	NAMES.side[side] = {}
	for i, part in ipairs(PARTS.run) do NAMES.side[side][i] = KEY.Run .. part .. side end
end
for _, c in ipairs(CORNERS) do
	NAMES.corner[c], NAMES.bauble[c] = {}, {}
	for i, part in ipairs(PARTS.corner) do NAMES.corner[c][i] = KEY.Corner .. part .. c end
	for i, part in ipairs(PARTS.bauble) do NAMES.bauble[c][i] = KEY.Bauble .. part .. c end
end
for i = 1, M.FLAKES do NAMES.flake[i] = "flake" .. i end

-- The great piece's finishes: the option's value, its files' key.
local FINISHES = def.finishes
local FINISH_FILE, FINISH_FILES = {}, {}
for i, finish in ipairs(FINISHES) do
	FINISH_FILE[finish.key] = finish.file
	FINISH_FILES[i] = finish.file
end

local function Option(x, key)
	return UI.LookOption(x, key, K)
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
local STYLES = def.styles
local RINGS = { lit = { light = true, glow = 0.35 }, keyed = { key = true, light = true } }

local function Style(x)
	return STYLES[Option(x, "style")] or STYLES[def.default]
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
	if k == 6 then return style.star ~= false and style.bauble[c:sub(1, 1)] == true end
	return style.corner == true and Has(style, k)
end

-- The finish of a housing's (or a line's owner's) bauble in a corner: its files' key. Assorted: one finish of the
-- piece's own, the same every time (UI.LookPick); Mixed: one of each corner's own (the line's its top left's).
local function Finish(x, corner)
	local pick = Option(x, def.pieceKey)
	if pick == "assorted" then return UI.LookPick(x, FINISH_FILES, def.pieceKey) end
	if pick == "mixed" or pick == nil then return UI.LookPick(x, FINISH_FILES, def.pieceKey .. (corner or "TL")) end
	return FINISH_FILE[pick] or FINISHES[1].file
end

-- How far the face's parts follow the Background, on a window as on a piece: the face is the ground.
local function Through()
	return UI.LookThrough(K)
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

-- The face's tint, frost or fir, and the far lights' in each string's color: kept the same way. A face that follows
-- your color (follow: how far) leans its own tint toward your color, lifted.
local FACE_TINT, FOLLOW = {}, {}
for name, face in pairs(def.faces) do
	FACE_TINT[name] = function() return face.tint[1], face.tint[2], face.tint[3], face.alpha * Through() end
	if face.follow then FOLLOW[name] = setmetatable({}, { __mode = "k" }) end
end
local function FaceTint(name, accent)
	local made = FOLLOW[name]
	if not made then return FACE_TINT[name] end
	local f = made[accent]
	if not f then
		local face, lit = def.faces[name], Lifted(accent, 0.3)
		local t, k = face.tint, face.follow
		f = function()
			local r, g, b = lit()
			return t[1] + (r - t[1]) * k, t[2] + (g - t[2]) * k, t[3] + (b - t[3]) * k, face.alpha * Through()
		end
		made[accent] = f
	end
	return f
end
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
	if pick == "accent" then return "Am", "Bm", Lifted(UI.LookAccent(x), 0.15) end
	return "A", "B", WHITE
end

-- ------------------------------------------------------------------ the movement (the kit's: UI.LookBreath and kin)
local Twinkle, Still = UI.LookTwinkle, UI.LookStill

-- A circuit (1 or 2) fading at its own pace, `step` paces on from the first piece's; steady with Twinkle off.
local function Fade(t, x, circuit, step)
	t[KEY.Fades] = Option(x, "twinkle") ~= false
	if not t[KEY.Fades] then
		if t.shyBreath then t.shyBreath:Stop() end
		return
	end
	UI.LookBreath(t, M.PACE[circuit] + (step or 0) * M.PACE_STEP, M.LOW)
end

-- A region of the garland onto the frame over the piece (UI.Meet keeps it off while the piece is joined).
local function Home(t, over)
	if UI.Meet then UI.Meet.Home(t, over) else t:SetParent(over) end
end

-- ------------------------------------------------------------------ built, dressed, fitted
local function Build(h, kit)
	local owner = kit.owner
	-- The garland hangs over what the piece holds: its runs, corners and baubles go onto a frame over the piece's own
	-- the first time it is worn (Over), the face and the rim staying under.
	h[KEY.Owner], h[KEY.Raised] = owner, {}
	local function Tex(name, layer, sublevel, raised, added)
		local t = kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
		if raised then h[KEY.Raised][#h[KEY.Raised] + 1] = t end
		if added then t:SetBlendMode("ADD") end
		return t
	end
	-- The face: far lights (added), fir in shadow over them.
	Tex(KEY.Glow, "BACKGROUND", -5, false, true)
	Tex(KEY.Face, "BACKGROUND", -4)
	kit.Out(h[KEY.Face], -1)
	-- The edge: its shade, then each side's run.
	UI.LookWear(Tex(KEY.Rim, "BORDER", 0), MEDIA .. def.rim, nil, nil, 8)
	kit.Out(h[KEY.Rim], 0)
	for _, side in ipairs(SIDES) do
		for i, name in ipairs(NAMES.side[side]) do Tex(name, "BORDER", i, true, i >= 3) end
	end
	-- Each corner: its growth, its great bauble over it, and the star over the bauble (it glints off its glass). Made
	-- the first time a corner grows on the piece (a nameplate's never does), on the garland's frame if it has one.
	kit.Later(KEY.Corners, function()
		local over = h[KEY.Over]
		for _, c in ipairs(CORNERS) do
			for i, name in ipairs(NAMES.corner[c]) do
				if i == 6 then Tex(name, "OVERLAY", 3, true, true) else Tex(name, "ARTWORK", i - 1, true, i >= 3) end
			end
			for i, name in ipairs(NAMES.bauble[c]) do Tex(name, "OVERLAY", i - 1, true, i >= 3) end
			if NAMES.cap[c] then Tex(NAMES.cap[c], "OVERLAY", 4, true) end
		end
		if over then
			for _, c in ipairs(CORNERS) do
				for _, name in ipairs(NAMES.corner[c]) do Home(h[name], over) end
				for _, name in ipairs(NAMES.bauble[c]) do Home(h[name], over) end
				if NAMES.cap[c] then Home(h[NAMES.cap[c]], over) end
			end
		end
		h[KEY.Cornered] = true
	end)
end

-- A corner's files: its growth's in the housing's dressing (the lush corner or the sprig; left or right) and its
-- bauble's. Their names before each part's ending (Art takes the whole name).
local function CornerFiles(h, c, lush)
	local where = c:sub(1, 1) == "B" and "Foot" or "Top"
	local side = c:sub(2, 2) == "R" and "R" or "L"
	local growth = P .. Style(h).files .. (lush and "Lush" or "Sprig") .. where .. side
	return growth, P .. def.piece .. Finish(h, c) .. where .. side
end

-- The frame the garland hangs on, over a window's own (M.OVER levels up) or over the frame a piece says is drawn over
-- it (the minimap's map): the core's (UI.LookOver), asked for the first time the housing wears the look. It takes no
-- mouse: what is under it is clicked through it. Any other piece on screen (a unit frame, a card, the bars' housing)
-- keeps its garland under what it holds, its portrait and its bars whole.
local function Over(h)
	if h[KEY.Over] or not h[KEY.Owner] then return end
	local over = UI.LookOver(h, M.OVER)
	if not over then return end
	h[KEY.Over] = over
	for _, t in ipairs(h[KEY.Raised]) do Home(t, over) end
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
	UI.LookWear(h[KEY.Rim], Art(mini and def.rim .. "Mini" or def.rim), nil, nil, mini and M.MINI.RIM or 8)
	local style = Style(h)
	local ends = ENDS[a]
	for i, side in ipairs(SIDES) do
		local across = i <= 2
		local wrapH, wrapV = across and "REPEAT" or "CLAMP", across and "CLAMP" or "REPEAT"
		local run = P .. style.files .. (mini and "Mini" or "Run") .. side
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
			UI.LookWear(h[cap], Art(def.cap .. c:sub(2, 2)))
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
	local face = Style(h).face or def.face
	UI.LookWear(h[KEY.Face], Art(def.faces[face].file), "REPEAT", "REPEAT")
	Theme.Tint(h[KEY.Face], FaceTint(face, accent))
	h[KEY.Face]:Show()
	-- The far lights: in the classic colors, or white ones in the string's color (in yours, with no string).
	local far = not mini and Option(h, "glow") ~= false
	if far then
		local classic = a == "A" and Option(h, "lights") ~= nil
		UI.LookWear(h[KEY.Glow], Art(classic and def.glow .. "Classic" or def.glow), "REPEAT", "CLAMP")
		Theme.Tint(h[KEY.Glow], GlowTint(classic and lit or Option(h, "lights") and lit or Lifted(accent, 0.35)))
		UI.LookBreath(h[KEY.Glow], M.GLOW_PACE, 0.6)
	end
	h[KEY.Glow]:SetShown(far)
	h[KEY.Rim]:Show()
	h[KEY.Small] = WearSides(h, accent, a, b, lit)
	if h[KEY.Cornered] then DressCorners(h, accent, lit) end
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

-- ------------------------------------------------------------------ a show
-- A dressing with a show (its STYLES line's `show`, the def's `show`) sets fireworks off behind what a window holds.
-- Each one is a rocket climbing, a flash, then its burst. The burst grows from its middle, hangs, and falls as it
-- fades. Its hot heads go first, and a peony crackles at the end. The game runs each part on its own clock, all of a
-- firework's parts one length, so they keep together. Each time round it moves to a new place and may turn into
-- another kind (OnLoop): a little Lua every few seconds, none a frame.
-- The measures (units, seconds). A firework for each AREA square units of a window (MOST at most), none on a window
-- under LEAST wide or TALL high. A burst is K of the window's shorter side (SIZE[1] to SIZE[2]), CLEAR in from its
-- edges, its middle in the top HIGH of the window. Its rocket climbs RISE over CLIMB from below; the flash lasts
-- FLASH. The burst grows from FROM of its size over GROW, hangs HANG, then fades over FADE (a willow's: the second),
-- falling DROP of its size and growing to SPREAD. Its hot heads fade over HOT. The crackle comes CRACKLE into the fade.
-- A firework rests REST[1] to REST[2] between goes, the first WAIT after the one before.
local SHOW_M = {
	AREA = 20000, MOST = 4, LEAST = 150, TALL = 120, K = 0.55, SIZE = { 46, 120 }, CLEAR = 8, HIGH = 0.5,
	RISE = { 24, 90 }, CLIMB = 0.85, FLASH = { 0.06, 0.4 }, FLASH_A = 0.8, FROM = 0.1, GROW = 0.7, HANG = 0.2,
	FADE = { 1.9, 3.2 }, DROP = { 0.08, 0.22 }, SPREAD = 1.15, HOT = 0.8, CRACKLE = 0.4, REST = { 0.8, 2.6 }, WAIT = 1.1,
}
local SHOW = def.show
local SHOW_PARTS = { "Climb", "Flash", "Burst", "Hot", "Crackle" }
local SHOW_KEYS = {}
for _, part in ipairs(SHOW_PARTS) do SHOW_KEYS[part] = KEY["Show" .. part] end
local HOT_WHITE, CLIMB_GOLD, CRACKLE_GOLD = { 1, 0.97, 0.9 }, { 1, 0.86, 0.6 }, { 1, 0.9, 0.62 }

-- A part's moves, one after another, run by the game. Each step: { seconds, alpha from, to, smoothing, scale from,
-- to, rise, its smoothing } (no scale: whole; no rise: none). Made once on a region and set again each call.
local function Steps(t, steps)
	t.shyFlat = true
	local s = t.shyShow
	if not s then
		s = { group = t:CreateAnimationGroup(), steps = {} }
		s.group:SetLooping("REPEAT")
		t.shyShow = s
	end
	for i, step in ipairs(steps) do
		local made = s.steps[i]
		if not made then
			made = { alpha = s.group:CreateAnimation("Alpha"), scale = s.group:CreateAnimation("Scale"),
				move = s.group:CreateAnimation("Translation") }
			for _, anim in pairs(made) do anim:SetOrder(i) end
			made.scale:SetOrigin("CENTER", 0, 0)
			s.steps[i] = made
		end
		local long = max(0.01, step[1])
		made.alpha:SetFromAlpha(step[2])
		made.alpha:SetToAlpha(step[3])
		made.alpha:SetSmoothing(step[4] or "NONE")
		made.scale:SetScaleFrom(step[5] or 1, step[5] or 1)
		made.scale:SetScaleTo(step[6] or 1, step[6] or 1)
		made.scale:SetSmoothing(step[4] or "NONE")
		made.move:SetOffset(0, step[7] or 0)
		made.move:SetSmoothing(step[8] or "NONE")
		for _, anim in pairs(made) do anim:SetDuration(long) end
	end
	t:SetAlpha(0)
end
-- A pause, so each part's steps add up to the firework's length.
local function Pause(long) return { long, 0, 0 } end

-- Where a firework goes off on round n: its middle, and how far its rocket climbs. The same for a window and a
-- round, a new place each round.
local function ShowPlace(f, n)
	local u = (f.fx * 7.919 + n * 0.6180339) % 1
	local v = (f.fy * 3.137 + n * 0.4142136) % 1
	local S, C = f.size, SHOW_M.CLEAR
	local x = C + S / 2 + u * max(0, f.w - S - 2 * C)
	local y = C + S * 0.45 + v * max(0, f.tall * SHOW_M.HIGH - S * 0.45 - C)
	local rise = min(SHOW_M.RISE[2], max(SHOW_M.RISE[1], f.tall - C - y))
	return x, y, rise
end

-- One firework's round: placed, its kind and colors picked, its parts shown or put away.
local function ShowRound(f)
	local n, parts = f.n, f.parts
	local x, y, rise = ShowPlace(f, n)
	local kind = f.willow and "Willow" or ((n + f.i) % 2 == 0 and "Peony" or "Ring")
	local burst = parts.Burst
	burst:ClearAllPoints()
	burst:SetPoint("CENTER", f.to, "TOPLEFT", f.x0 + x, f.y0 - y)
	parts.Climb:ClearAllPoints()
	parts.Climb:SetPoint("TOP", burst, "CENTER", 0, -rise)
	if parts.Climb.shyShowRise ~= rise then
		parts.Climb.shyShowRise = rise
		f.climb[2][7] = rise
		Steps(parts.Climb, f.climb)
	end
	UI.LookWear(burst, Art(P .. "Burst" .. kind))
	burst:SetBlendMode("ADD")
	local color = SHOW.color(f.i, n, kind, f.h, Lifted)
	Theme.Tint(burst, color)
	Theme.Tint(parts.Flash, color)
	parts.Hot:SetShown(kind ~= "Willow")
	if kind ~= "Willow" then
		UI.LookWear(parts.Hot, Art(P .. "Burst" .. kind .. "Hot"))
		parts.Hot:SetBlendMode("ADD")
	end
	parts.Crackle:SetShown(kind == "Peony")
end

-- A firework put away: its parts stopped and hidden, to go off again when next shown.
local function ShowStop(f)
	f.playing = false
	for _, part in ipairs(SHOW_PARTS) do
		local t = f.parts[part]
		if t.shyShow then t.shyShow.group:Stop() end
		t:Hide()
	end
end

local function Show(h, g, w, tall, mini, style)
	local pools = {}
	for part, key in pairs(SHOW_KEYS) do pools[part] = UI.LookPool(h, key, "BACKGROUND", -3, true) end
	local count = 0
	if SHOW and style.show and not mini and Option(h, SHOW.option) ~= false and w >= SHOW_M.LEAST and tall >= SHOW_M.TALL then
		count = min(SHOW_M.MOST, max(1, floor(w * tall / SHOW_M.AREA)))
	end
	h.shows = h.shows or {}
	local S_M, wait = SHOW_M, 0.2
	for i = 1, count do
		local parts = {}
		for _, part in ipairs(SHOW_PARTS) do parts[part] = pools[part]:Get(i) end
		local f = h.shows[i]
		if not f then
			f = { i = i, h = h, n = 0 }
			f.fx, f.fy = UI.LookSeed(h, "show" .. i)
			h.shows[i] = f
		end
		f.parts, f.willow = parts, i == 3
		f.to, f.x0, f.y0, f.w, f.tall = g.to, g.inset[1], -g.inset[2], w, tall
		local S = max(S_M.SIZE[1], min(S_M.SIZE[2], min(w, tall) * S_M.K))
		f.size = S
		if parts.Burst[KEY.Dressed] ~= h.dressed then
			parts.Burst[KEY.Dressed] = h.dressed
			UI.LookWear(parts.Climb, Art(P .. "Climb"))
			UI.LookWear(parts.Flash, MEDIA .. "Glow")
			UI.LookWear(parts.Crackle, Art(P .. "Crackle"))
			for _, part in ipairs(SHOW_PARTS) do parts[part]:SetBlendMode("ADD") end
			Theme.Tint(parts.Climb, CLIMB_GOLD)
			Theme.Tint(parts.Hot, HOT_WHITE)
			Theme.Tint(parts.Crackle, CRACKLE_GOLD)
		end
		parts.Burst:SetSize(S, S)
		parts.Hot:SetSize(S, S)
		parts.Crackle:SetSize(S, S)
		parts.Flash:SetSize(S * 0.55, S * 0.55)
		parts.Climb:SetSize(max(3, S * 0.05), max(12, S * 0.2))
		for _, part in ipairs({ "Hot", "Crackle", "Flash" }) do
			parts[part]:ClearAllPoints()
			parts[part]:SetPoint("CENTER", parts.Burst, "CENTER")
		end
		-- The firework's clock: the wait before it, the climb, the burst, then a rest. Every part runs that long.
		local fade = S_M.FADE[f.willow and 2 or 1]
		local drop = -S * S_M.DROP[f.willow and 2 or 1]
		local lead = wait + f.fy * 0.4
		wait = lead + S_M.WAIT
		local rest = S_M.REST[1] + f.fx * (S_M.REST[2] - S_M.REST[1])
		local boom = lead + S_M.CLIMB
		local cycle = boom + S_M.GROW + S_M.HANG + fade + rest
		if f.cycle ~= cycle or f.S ~= S then
			f.cycle, f.S, f.playing = cycle, S, false
			local hot = S_M.HOT / fade
			f.climb = { Pause(lead), { S_M.CLIMB, 0, 1, "IN", nil, nil, 0, "OUT" }, Pause(cycle - boom) }
			parts.Climb.shyShowRise = nil
			Steps(parts.Climb, f.climb)
			Steps(parts.Flash, { Pause(boom), { S_M.FLASH[1], 0, S_M.FLASH_A }, { S_M.FLASH[2], S_M.FLASH_A, 0, "OUT" },
				Pause(cycle - boom - S_M.FLASH[1] - S_M.FLASH[2]) })
			Steps(parts.Burst, { Pause(boom), { S_M.GROW, 0, 1, "OUT", S_M.FROM, 1 }, { S_M.HANG, 1, 1 },
				{ fade, 1, 0, "IN", 1, S_M.SPREAD, drop }, Pause(rest) })
			Steps(parts.Hot, { Pause(boom), { S_M.GROW, 0, 1, "OUT", S_M.FROM, 1 }, { S_M.HANG / 2, 1, 1 },
				{ S_M.HOT, 1, 0, "IN", 1, 1 + (S_M.SPREAD - 1) * hot, drop * hot },
				Pause(cycle - boom - S_M.GROW - S_M.HANG / 2 - S_M.HOT) })
			Steps(parts.Crackle, { Pause(boom + S_M.GROW + S_M.HANG + fade * S_M.CRACKLE), { 0.07, 0, 0.9 }, { 0.16, 0.9, 0.1 },
				{ 0.07, 0.1, 0.8 }, { 0.3, 0.8, 0, "IN" }, Pause(rest + fade * (1 - S_M.CRACKLE) - 0.6) })
			parts.Burst.shyShow.group:SetScript("OnLoop", function()
				-- (Another look worn put its parts away: it stops here, not a round later.)
				if not f.parts.Burst:IsShown() then return ShowStop(f) end
				f.n = f.n + 1
				ShowRound(f)
			end)
		end
		parts.Burst:Show()
		parts.Climb:Show()
		parts.Flash:Show()
		ShowRound(f)
		if not f.playing then
			f.playing = true
			for _, part in ipairs(SHOW_PARTS) do
				local group = parts[part].shyShow.group
				group:Stop()
				group:Play()
			end
		end
	end
	for i = count + 1, #h.shows do
		if h.shows[i].parts then ShowStop(h.shows[i]) end
	end
	for _, pool in pairs(pools) do pool:Done(count) end
end

local function Fit(h, g)
	local w, tall = g.w or 0, g.tall or 0
	local mini = h.mini == true
	-- The face, from a place of the piece's own.
	local u, v = UI.LookSeed(h, "boughs")
	h[KEY.Face]:SetTexCoord(u, u + w / M.FACE, v, v + tall / M.FACE)
	-- The far lights: a band under the head, as tall as its art (a shorter piece shows the part nearest the top, none
	-- with no room), from a place of the piece's own along its tile.
	if not mini and Option(h, "glow") ~= false then
		local along = UI.LookSeed(h, "glow")
		local wide, head, foot = w - 2, g.head or 0, g.foot or 0
		local k = min(M.GLOW_BAND, tall - 2 - head - foot)
		UI.LookBox(h[KEY.Glow], g, 1, 1 + head, 1, tall - 1 - head - k)
		h[KEY.Glow]:SetTexCoord(along, along + wide / M.GLOW_TILE, 0, k / M.GLOW_BAND)
		h[KEY.Glow]:SetShown(k >= 1)
	end
	-- The runs along the sides: each from a place of its own along the tile. (A mini's sides run J on past each
	-- corner, crossing there.) Hung once a dress; a fit lays only how much of the tile each shows.
	local style = Style(h)
	local a, b = UI.LookSeed(h, "garland")
	local dressed = h.dressed or 0   -- (0: fitted before its first dress, as a head's line laid while it is dressed can)
	local was = h[KEY.Laid]
	if not was then
		was = {}
		h[KEY.Laid] = was
	end
	-- (Docked to a piece that is no mini, or let go of it: its sides worn again, the full ones or the mini's.)
	local small = Small(h)
	if h[KEY.Small] ~= nil and small ~= h[KEY.Small] then
		local la, lb, lit = Lights(h)
		h[KEY.Small] = WearSides(h, UI.LookAccent(h), la, lb, lit)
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
	-- (Shown again at each dress: another look worn in between put them away.)
	if was.sides ~= shown or was.sidesFor ~= dressed then
		was.sides, was.sidesFor = shown, dressed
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
	if grown and UI.LookMade(h, KEY.Corners) then
		local _, _, lit = Lights(h)
		DressCorners(h, UI.LookAccent(h), lit)
		was.art, was.cornersAt, was.grown = nil, nil, nil
	end
	-- A corner's art is the piece's for a dress and its growth (lush or the sprig), its place for a dress and a size,
	-- and whether it shows for a dress and whether it has grown: each set when it is another (a piece gliding wider
	-- keeps all three). None while no corner has grown: they aren't made.
	if h[KEY.Cornered] then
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
	local pool = UI.LookPool(h, KEY.Flake, "BACKGROUND", -3, true)
	local count = 0
	if not mini and Option(h, def.mote.option) ~= false and w > 2 * M.FLAKE_CLEAR and tall > 2 * M.FLAKE_CLEAR + M.FALL then
		count = min(M.FLAKES, floor(w * tall / M.FLAKE_AREA))
	end
	for i = 1, count do
		local t = pool:Get(i)
		if t[KEY.Dressed] ~= h.dressed then
			t[KEY.Dressed] = h.dressed
			UI.LookWear(t, Art(def.mote.file))
			Theme.Tint(t, def.mote.tint and def.mote.tint(i, h) or WHITE, M.FLAKE_ALPHA)
		end
		local fx, fy = UI.LookSeed(h, NAMES.flake[i])
		local size = M.FLAKE * (0.6 + 0.4 * fx)
		local mx = M.FLAKE_CLEAR + fx * (w - 2 * M.FLAKE_CLEAR)
		local my = M.FLAKE_CLEAR + fy * (tall - 2 * M.FLAKE_CLEAR - M.FALL)
		-- (Where it stood already, at its size: left there.)
		local x, y = g.inset[1] + mx, -g.inset[2] - my
		if t[KEY.To] ~= g.to or t[KEY.X] ~= x or t[KEY.Y] ~= y or t[KEY.Size] ~= size then
			t[KEY.To], t[KEY.X], t[KEY.Y], t[KEY.Size] = g.to, x, y, size
			t:SetSize(size, size)
			t:ClearAllPoints()
			t:SetPoint("CENTER", g.to, "TOPLEFT", x, y)
		end
		t:Show()
		t[KEY.Falls] = true
		UI.LookDrift(t, (fy - 0.5) * 8, -M.FALL * (0.7 + 0.3 * fx), M.FLAKE_TIME[1] + fy * (M.FLAKE_TIME[2] - M.FLAKE_TIME[1]))
	end
	for i = count + 1, #pool.list do
		local t = pool.list[i]
		if t[KEY.Falls] then
			Still(t)
			t[KEY.Falls] = nil
		end
	end
	pool:Done(count)
	Show(h, g, w, tall, mini, style)
end

-- ------------------------------------------------------------------ a head's line
-- In the piece's dressing (its STYLES line): the string hung along it in swags, a small light every few units; a
-- strand of gold tinsel; or a thin stick of candy. From a place of the piece's own; on a line wide enough a bow at
-- its middle (on two sprigs of fir where the dressing has fir) and the piece's bauble hung under it, where the
-- dressing has them; the line itself put away. Laid again when the line changes width and when the piece is dressed.
-- The head over it is a satin ribbon, not a painted band: over the strip (your color's deep shade) its folds and
-- creases, the sheen along it, a hem sewn along its top in the dressing's own thread, and under the line the shadow
-- the ribbon casts on the piece. They lie under the head's words (shyUnder).
local LINES = def.lines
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
			local file = P .. def.piece .. Finish(owner) .. "Line"
			local style = Style(owner)
			local kind = style.line
			local L = LINES[kind]
			local cord = L.file
			set.style = style
			UI.LookWear(set.cord, Art(cord), "REPEAT", "CLAMP")
			if L.band then UI.LookWear(set.band, Art(cord .. "Key"), "REPEAT", "CLAMP") end
			if L.gloss then UI.LookWear(set.gloss, Art(cord .. "Light"), "REPEAT", "CLAMP") end
			if L.lit then
				UI.LookWear(set.a, Art(cord .. a), "REPEAT", "CLAMP")
				UI.LookWear(set.b, Art(cord .. b), "REPEAT", "CLAMP")
			end
			-- (By alpha: the line shows all its parts whenever it is shown, UI.LookLine.)
			set.band:SetAlpha(L.band and 1 or 0)
			set.gloss:SetAlpha(L.gloss and 1 or 0)
			set.a:SetAlpha(L.lit and 1 or 0)
			set.b:SetAlpha(L.lit and 1 or 0)
			Theme.Tint(set.band, accent, 1)
			UI.LookWear(set.bowKey, Art(def.bow .. "Key"))
			UI.LookWear(set.bow, Art(def.bow))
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
				UI.LookWear(set.satin, Art(def.head), "REPEAT", "CLAMP")
				UI.LookWear(set.sheen, Art(def.head .. "Light"), "REPEAT", "CLAMP")
				UI.LookWear(set.hem, Art(def.head .. "Hem"), "REPEAT", "CLAMP")
				Theme.Tint(set.satin, WHITE, 1)
				Theme.Tint(set.sheen, Lifted(accent, 0.6), M.HEAD.SHEEN)
				Theme.Tint(set.hem, style.hem or WHITE, M.HEAD.HEM)
			end
			-- (Only a string of lights twinkles: a fade's alpha would show a circuit the dressing has none of.)
			if L.lit then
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
		local style = set.style or STYLES[def.default]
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
	if owner.HookScript and owner:HasScript("OnSizeChanged") and not (Shy.IsScriptless and Shy.IsScriptless(owner)) then
		owner:HookScript("OnSizeChanged", Sized)
	end
	C_Timer.After(0, Sized)
	set.lay()
	return { set.band, set.cord, set.gloss, set.a, set.b, set.bowKey, set.bow, set.key, set.bauble, set.light,
		set.cast, set.satin, set.sheen, set.hem }, set.lay
end

-- ------------------------------------------------------------------ buttons
-- A button: its dressing's own edge (fir with berries in your color, a cord of bulbs, a gilt collar, a cane striped
-- in your color, a satin ribbon with a gilt thread), its face glass in your color's deep shade as a bauble's is, fir
-- in shadow over it, and your color's light inside the edge, brighter under the mouse.
local KEYS = def.keys(Lifted)
UI.KEY_MAKES[K] = { edge = { MEDIA .. def.keyEdge, 6 }, rim = "white",
	art = function(f) return KEYS[Option(f, "style")] or KEYS[def.default] end,
	lean = function()
		local r, g, b = Theme.Accent()
		return r * RIBBON, g * RIBBON, b * RIBBON, 0.45
	end,
	grain = 0.4, face = function() return MEDIA .. def.keyFace end,
	hover = { color = Lifted(Theme.Accent, 0.5), lift = 0.12, light = 0 } }

-- ------------------------------------------------------------------ the kind
-- (CORNER: what stands at each corner, left off one that stands against another piece.)
local EDGE, CORNER = { KEY.Rim }, {}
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

local PIECE_CHOICES = { { value = "mixed", text = "Mixed" }, { value = "assorted", text = "Assorted" } }
for _, finish in ipairs(FINISHES) do PIECE_CHOICES[#PIECE_CHOICES + 1] = { value = finish.key, text = finish.text } end

local function Tone(r, g, b, k, h)
	local nr, ng, nb = Night(h)
	return Blend(r, g, b, nr, ng, nb, k)
end

local OPTIONS = def.options(PIECE_CHOICES)
UI.LookKind(K, {
	name = def.name,
	docks = "ornate",
	divider = def.divider,
	strength = 72, wells = 100,
	words = def.words,
	short = def.short,
	options = OPTIONS,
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
		local files = MEDIA .. P .. style.files .. "Mini"
		return { rim = MEDIA .. def.rim .. "Mini", rimSlice = M.MINI.RIM, band = M.MINI.OUT + M.MINI.IN, out = M.MINI.OUT,
			run = M.RUN, join = Join(style, true),
			sides = { Top = files .. "Top", Foot = files .. "Foot", Left = files .. "Left", Right = files .. "Right" } }
	end,
	-- A circle's border (UI.LookRingFiles): the dressing's calm run bent round it (the garland a wreath), its lights
	-- in your color.
	ring = function()
		local style = Style()
		return UI.LookRingFiles(MEDIA .. P .. style.files .. "Ring", style.lit and RINGS.lit or RINGS.keyed)
	end,
	-- What stands beside a piece keeps clear of the dressing's sides. (A bar's housing asks for none: it stands where
	-- its bars put it.)
	margin = function(mini, x)
		if x and x.slim == true then return 0 end
		return Style(x).margin[mini and 2 or 1]
	end,
	content = M.CLEAR,
	text = "shadow",   -- words are set off from the frost or the fir behind them while no text effect is picked
	face = { KEY.Glow, KEY.Face, KEY.Flake, KEY.ShowClimb, KEY.ShowFlash, KEY.ShowBurst, KEY.ShowHot, KEY.ShowCrackle },
	-- A chat bubble's tail (UI.LookTail): the mini rim, and with the garland its snowy fir along the foot carried on
	-- round it, over the dressing's own ground.
	tail = function(h)
		local style = Style(h)
		local face = def.faces[style.face or def.face]
		return "Yule", def.tail(style), { { fill = true }, { file = MEDIA .. face.file, tile = M.FACE, color = face.tint, alpha = face.alpha } }
	end,
	edge = EDGE,
	corners = CORNER,
	sides = SIDE,
	bar = def.bar,
	slot = def.slot,
	gilt = def.gilt,
	ground = def.ground,
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
end
