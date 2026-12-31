-- Shared code for the holiday looks (Yule, Valentine and NewYear.lua). Each calls UI.HolidayLook with a table of its
-- art, styles and options.
-- What a holiday look draws: a garland along each side ("run"), a decoration in each corner ("growth") with a large
-- bauble on it, a background texture ("face") with blurred lights and falling flakes, and a ribbon behind the title
-- with a decorated line under it. The string lights are two textures ("circuits") that fade in turn. All movement is
-- game animations, so nothing runs per frame.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend

-- Registers a look. def.key: the look's key, which also starts its region names. def.art: starts its file names.
-- The other fields are explained where they're used, and def.styles at STYLES.
function UI.HolidayLook(def)
local K, P = def.key, def.art
-- Field names on a housing: KEY.Rim is "yuleRim".
local KEY = setmetatable({}, { __index = function(t, k)
	local v = K .. k
	t[k] = v
	return v
end })

-- Returns an art file's path. Cached, as one dress needs dozens.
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
-- TONE: how far the fill blends to the style's night color. RIBBON: brightness of your color in the title's ribbon, and
-- STRIP how far the strip blends to it. DEEP: brightness of your color when a night color blends toward it.
local TONE, RIBBON, STRIP, DEEP = 0.84, 0.40, 0.72, 0.2

-- Sizes in units, times in seconds.
--   SHARE, MOST          a corner's size: this share of the piece's shorter side, at most MOST
--   LUSH_AT, LEAST       smaller corners use the "sprig" art below LUSH_AT, and are hidden below LEAST
--   TRIM                 a corner's largest size with the Corners option on Small
--   FIXED_LEAST          the smallest side that shows the corners of a style with `fixed`
--   PLATE                where the piece's corner is in the corner art, as a share in from its outer edges
--   SPEC                 the big bauble's size, as a share of the corner's
--   TOP_AT, FOOT_AT      where the piece's corner is in the bauble art, as shares: top ones; bottom ones (x, y)
--   FIT                  how far a side may be squeezed or stretched to show whole cells
--   OUT, IN, RUN         a side's garland: how far outside and inside the edge it goes, and its tile's length
--   LINE, LINE_BAND      the title line's tile length and height
--   BOW, BOW_LEAST       the bow on that line (width, height), and the narrowest line that has one
--   LINE_BAUBLE, LINE_AT the bauble under the bow (width, height), and where the line's middle is in its art
--   FACE                 the face tile's side
--   GLOW_BAND, _TILE     the blurred lights' height and tile length; GLOW_PACE their fade
--   LOW, PACE            the lights' lowest alpha, and each circuit's fade time; PACE_STEP is added per side and corner
--   STAR                 a glint shows on a bauble every STAR[2] to STAR[3]
--   FLAKE_AREA, FLAKES   one flake per this many square units, at most FLAKES
--   FLAKE, FALL          a flake's size and how far it falls, over FLAKE_TIME; it starts FLAKE_CLEAR in from the edge
local M = {
	PLATE = 30 / 96, MOST = 76, SHARE = 0.5, LUSH_AT = 48, LEAST = 18, TRIM = 34, FIXED_LEAST = 30, FIT = { 0.8, 1.25 },
	SPEC = 0.5, TOP_AT = 17 / 48, FOOT_AT = { 20 / 48, 34 / 48 },
	OUT = 12, IN = 8, RUN = 256,
	LINE = 128, LINE_BAND = 8, BOW = { 30, 12 }, BOW_LEAST = 120, LINE_BAUBLE = { 12, 12 }, LINE_AT = { 6, 5 },
	FACE = 256, GLOW_BAND = 128, GLOW_TILE = 256, GLOW_PACE = 9,
	LOW = 0.3, PACE = { 3.4, 4.7 }, PACE_STEP = 0.35, STAR = { 0.9, 3.5, 7.5 },
	FLAKE_AREA = 6000, FLAKES = 10, FLAKE = 8, FALL = 30, FLAKE_TIME = { 7, 12 }, FLAKE_CLEAR = 14, FLAKE_ALPHA = 0.75,
	-- GAP: from the garland's inner edge (the style's `reach`) to the content. CLEAR: extra inset for a window's content;
	-- 0, as the garland is drawn over it.
	GAP = 3.5, CLEAR = 0,
	OVER = 20,                -- frame levels the garland's frame is above the window's
	HEAD_IN = 4,              -- how far in the garland reaches at a header, which its words and buttons avoid
	-- The title's ribbon: its tile's length, the alpha of its sheen and hem, and the shadow under it (CAST tall, SHADE
	-- its alpha at the top).
	HEAD = { TILE = 256, SHEEN = 0.55, HEM = 0.8, CAST = 9, SHADE = 0.42 },
	-- The simpler border on small pieces (h.mini): no blurred lights or flakes, and only sprigs in the corners. K: its
	-- scale. MOST, LEAST, OUT, IN: as above. JOIN: how far sides run past a corner, so they cross. RIM: the rim's slice
	-- margin. BORDER: the content's inset. HUG: how far in a garland is solid. SLIM: a bar's housing (h.slim) shorter
	-- than this has only the rim.
	MINI = { K = 0.625, MOST = 25, LEAST = 16, OUT = 6.25, IN = 3.75, JOIN = 2.5, RIM = 6, BORDER = 4, HUG = 1.75, SLIM = 15 },
}
-- The lights' color for the "warm" choice.
local WARM = def.warm or { 1, 0.80, 0.50 }
local CORNERS = { "TL", "TR", "BL", "BR" }
local SIDES = { "Top", "Foot", "Left", "Right" }
local lines = setmetatable({}, { __mode = "k" })   -- owner -> its title lines (Line)
-- Region names, made once as every fit uses them. The parts are in drawing order. Key: tinted in your color. "": the
-- untinted art. Light: highlights, additive. A, B: the two light circuits. Star: the glint.
local PARTS = { run = { "Key", "", "Light", "A", "B" }, corner = { "Key", "", "Light", "A", "B", "Star" }, bauble = { "Key", "", "Light" } }
local NAMES = { side = {}, corner = {}, bauble = {}, flake = {}, cap = def.cap and { TL = KEY.CapTL, TR = KEY.CapTR } or {} }   -- cap: snow on a bauble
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

-- The big bauble's finishes: { key = option value, text = label, file = part of its file names }.
local FINISHES = def.finishes
local FINISH_FILE, FINISH_FILES = {}, {}
for i, finish in ipairs(FINISHES) do
	FINISH_FILE[finish.key] = finish.file
	FINISH_FILES[i] = finish.file
end

-- x here and below: a housing, a frame, or nil for the theme's setting.
local function Option(x, key)
	return UI.LookOption(x, key, K)
end

-- The styles, one per choice of the Decorations option (key "style"). Pairs are { full size, mini }, in units.
--   files     part of its art's file names
--   key, lit  it has art tinted in your color, and the two light circuits
--   corner    it has corner art
--   bauble    the corners with a big bauble: { T = true, B = true } for top and bottom
--   star      false: no glint on that bauble
--   cells     cells per tile of its side art, as a pair. A side then shows whole cells, so a corner cuts no light
--   short     for sides shorter than one cell: at this share of a cell or more they show its middle (the light),
--             below it the gap between two
--   join      how far the sides run past every corner. nil: 0
--   close     how far they run past an open corner without art, so they meet there. For thin art, whose margin is mostly
--             empty. nil: join, else UI.LookEnds picks it by the margin
--   most      its largest corner, instead of M.MOST. fixed: every corner is that size, drawn as a sprig
--   line      its title line, a key of def.lines. At its middle: tie, a bow in your color; sprigs, the greenery behind
--             it; hang, a bauble under it
--   hem       the color of the title ribbon's hem; white if nil
--   face      its background, a key of def.faces; def.face if nil
--   night     the color the fill blends to. lean: how far that follows your color
--   snowed    its big baubles have snow on top
--   show      it has the fireworks show
--   margin    how far its art goes outside the edge, as a pair: neighbors keep that distance
--   reach     how far its art goes inside the edge
--   flush     how far in the art is solid. Content with no padding (the minimap) starts there
local STYLES = def.styles
local RINGS = { lit = { light = true, glow = 0.35 }, keyed = { key = true, light = true } }

local function Style(x)
	return STYLES[Option(x, "style")] or STYLES[def.default]
end

-- c: a color table, or a function returning r, g, b.
local function Rgb(c)
	if type(c) == "function" then return c() end
	return c[1], c[2], c[3]
end

local function Night(h)
	local style = Style(h)
	local n, k = style.night, style.lean or 0
	if k <= 0 then return n[1], n[2], n[3] end
	local r, g, b = Rgb(UI.LookAccent(h))
	return Blend(n[1], n[2], n[3], r * DEEP, g * DEEP, b * DEEP, k)
end

local function Join(style, mini)
	local j = style.join
	if not j then return mini and M.MINI.JOIN or 0 end
	return mini and j * M.MINI.K or j
end

-- Returns how much of the tile a side shows (1: all of it) and the offset to add to its start. It rounds to whole
-- cells, unless that would squeeze or stretch them past M.FIT.
-- long: the side in units. cell: a cell's length. cells: per tile. short: the style's.
local function Whole(long, cell, cells, short)
	local n = max(1, floor(long / cell + 0.5))
	local fit = long / (n * cell)
	if fit >= M.FIT[1] and fit <= M.FIT[2] then return n / cells, 0 end
	local part = long / cell
	if short and part < 1 then return part / cells, ((part >= short) and (1 - part) / 2 or 1 - part / 2) / cells end
	return long / (cell * cells), 0
end

-- Whether a style's side art has part k of PARTS.run. The mini art of a style with lights has no Key part.
local function Has(style, k, mini)
	if k == 1 then return style.key == true and not (mini and style.lit == true) end
	if k >= 4 then return style.lit == true end
	return true
end

-- The same for corner c ("TL") and PARTS.corner. The star (6) needs a big bauble to glint on.
local function CornerHas(style, k, c)
	if k == 6 then return style.star ~= false and style.bauble[c:sub(1, 1)] == true end
	return style.corner == true and Has(style, k)
end

-- Returns the file part of a big bauble's finish. "assorted" picks one per piece, "mixed" one per corner, always the
-- same for a piece. corner nil: the title line's, which matches the top left corner.
local function Finish(x, corner)
	local pick = Option(x, def.pieceKey)
	if pick == "assorted" then return UI.LookPick(x, FINISH_FILES, def.pieceKey) end
	if pick == "mixed" or pick == nil then return UI.LookPick(x, FINISH_FILES, def.pieceKey .. (corner or "TL")) end
	return FINISH_FILE[pick] or FINISHES[1].file
end

-- The face's share of alpha, from the Background setting.
local function Through()
	return UI.LookThrough(K)
end

-- Returns a function for your color blended k of the way to white. Cached: Theme.Tint tracks each color function it's
-- given, so a new one per dress would add up.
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

-- The tints of the faces and the blurred lights, cached the same way.
-- def.faces: { file, tint, alpha, follow = how far the tint blends to your color }.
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

-- File name endings, in the order of PARTS.corner. The m files are white lights, to be tinted.
local ENDS = { A = { "Key", "", "Light", "A", "B", "Twinkle" }, Am = { "Key", "", "Light", "Am", "Bm", "Twinkle" } }

-- Returns the two circuits' file endings and their tint.
local function Lights(x)
	local pick = Option(x, "lights")
	if pick == "warm" then return "Am", "Bm", WARM end
	if pick == "accent" then return "Am", "Bm", Lifted(UI.LookAccent(x), 0.15) end
	return "A", "B", WHITE
end

-- ------------------------------------------------------------------ movement
local Twinkle, Still = UI.LookTwinkle, UI.LookStill

-- Starts or stops a circuit's fade. circuit: 1 or 2. step: a number per side or corner, so they don't fade together.
local function Fade(t, x, circuit, step)
	t[KEY.Fades] = Option(x, "twinkle") ~= false
	if not t[KEY.Fades] then
		if t.shyBreath then t.shyBreath:Stop() end
		return
	end
	UI.LookBreath(t, M.PACE[circuit] + (step or 0) * M.PACE_STEP, M.LOW)
end

-- Moves a region to the frame over the piece. UI.Meet waits with that while the piece is joined to another.
local function Home(t, over)
	if UI.Meet then UI.Meet.Home(t, over) else t:SetParent(over) end
end

-- ------------------------------------------------------------------ build, dress, fit
local function Build(h, kit)
	local owner = kit.owner
	-- Raised: the regions that Over moves to a frame above the content.
	h[KEY.Owner], h[KEY.Raised] = owner, {}
	local function Tex(name, layer, sublevel, raised, added)
		local t = kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
		if raised then h[KEY.Raised][#h[KEY.Raised] + 1] = t end
		if added then t:SetBlendMode("ADD") end
		return t
	end
	Tex(KEY.Glow, "BACKGROUND", -5, false, true)
	Tex(KEY.Face, "BACKGROUND", -4)
	kit.Out(h[KEY.Face], -1)
	UI.LookWear(Tex(KEY.Rim, "BORDER", 0), MEDIA .. def.rim, nil, nil, 8)
	kit.Out(h[KEY.Rim], 0)
	for _, side in ipairs(SIDES) do
		for i, name in ipairs(NAMES.side[side]) do Tex(name, "BORDER", i, true, i >= 3) end
	end
	-- Corners are made when first shown (UI.LookMade in Fit); many pieces are too small to ever have them. The star is
	-- drawn over the bauble.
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

-- Returns the file names of a corner's growth and its bauble, without the part's ending.
local function CornerFiles(h, c, lush)
	local where = c:sub(1, 1) == "B" and "Foot" or "Top"
	local side = c:sub(2, 2) == "R" and "R" or "L"
	local growth = P .. Style(h).files .. (lush and "Lush" or "Sprig") .. where .. side
	return growth, P .. def.piece .. Finish(h, c) .. where .. side
end

-- Moves the garland to a frame above the content, for windows and pieces like the minimap. On any other piece
-- UI.LookOver returns nil and the garland stays under the content, so it can't cover a portrait or a health bar.
local function Over(h)
	if h[KEY.Over] or not h[KEY.Owner] then return end
	local over = UI.LookOver(h, M.OVER)
	if not over then return end
	h[KEY.Over] = over
	for _, t in ipairs(h[KEY.Raised]) do Home(t, over) end
end

-- names: region names in the order of PARTS.
local function Paint(h, names, accent, lit)
	Theme.Tint(h[names[1]], accent, 1)
	Theme.Tint(h[names[2]], WHITE, 1)
	Theme.Tint(h[names[3]], WHITE, 1)
	if names[4] then
		Theme.Tint(h[names[4]], lit, 1)
		Theme.Tint(h[names[5]], lit, 1)
	end
end

-- Whether a piece's sides use the mini art. A mini docked to a full-size piece (`grand`) uses the full art, to match.
local function Small(h)
	if h.mini ~= true then return false end
	if UI.Meet then
		local _, grand = UI.Meet.Reach(h, 0)
		if grand then return false end
	end
	return true
end

-- Sets the art and tints of the sides and the rim. Returns whether they're the mini ones.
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

-- Sets the corners' tints and movement. Their art depends on size, so Fit sets it.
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
	local face = Style(h).face or def.face
	UI.LookWear(h[KEY.Face], Art(def.faces[face].file), "REPEAT", "REPEAT")
	Theme.Tint(h[KEY.Face], FaceTint(face, accent))
	h[KEY.Face]:Show()
	-- The blurred lights match the string lights; a look with no Lights option uses your color.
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
	for _, set in ipairs(lines[h.owner] or {}) do set.lay() end
end

-- Anchors a region to the plate (g.to) at whole pixels.
local function Hang(t, g, point, at, x, y)
	t:SetPoint(point, g.to, at, UI.Px(x, g.per), UI.Px(y, g.per))
end

-- Places corner c. D: its size. p: how far its art goes past the plate's corner. s: its bauble's size.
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

-- Whether nothing the anchors depend on changed since the last call: the plate, its scale and inset, and a, b, c.
-- was[key] keeps the last values. Saves anchoring dozens of regions again.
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

-- ------------------------------------------------------------------ the fireworks show
-- Fireworks behind a window's content, for a style with `show`. def.show: { option = its switch's key,
-- color = function(i, n, kind, h, Lifted): firework i's color on round n }.
-- Each firework has five parts (SHOW_PARTS), each with one looping animation group. All groups of a firework are the
-- same length, so they stay in step. On each loop it moves to a new place and may change kind (OnLoop).
-- Sizes in units, times in seconds:
--   AREA, MOST        one firework per this many square units, at most MOST
--   LEAST, TALL       the smallest window (width, height) with a show
--   K, SIZE           a burst's size: K of the window's shorter side, between SIZE[1] and SIZE[2]
--   CLEAR, HIGH       its distance from the edges; its center is in the top HIGH of the window
--   RISE, CLIMB       how far the rocket climbs (least, most), and for how long
--   FLASH, FLASH_A    the flash's fade in and out, and its alpha
--   FROM, GROW, HANG  the burst grows from FROM of its size over GROW, then stays for HANG
--   FADE, DROP        its fade time and how far it falls, as a share of its size: { others, a willow }
--   SPREAD            its scale at the end of the fade
--   HOT               the bright center's fade time
--   CRACKLE           when the crackle starts, as a share of the fade
--   REST, WAIT        the pause between rounds (least, most), and the delay from one firework's start to the next's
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

-- Sets a looping animation that plays the steps in order. A step: { seconds, alpha from, alpha to, smoothing,
-- scale from, scale to, units up, smoothing of that move }. The last five may be nil.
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
-- An invisible step that pads a part to the firework's full length.
local function Pause(long) return { long, 0, 0 } end

-- Returns the burst's center (from the top left) and how far its rocket climbs. The same each time for round n.
local function ShowPlace(f, n)
	local u = (f.fx * 7.919 + n * 0.6180339) % 1
	local v = (f.fy * 3.137 + n * 0.4142136) % 1
	local S, C = f.size, SHOW_M.CLEAR
	local x = C + S / 2 + u * max(0, f.w - S - 2 * C)
	local y = C + S * 0.45 + v * max(0, f.tall * SHOW_M.HIGH - S * 0.45 - C)
	local rise = min(SHOW_M.RISE[2], max(SHOW_M.RISE[1], f.tall - C - y))
	return x, y, rise
end

-- Places a firework for round f.n and picks its kind and color.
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
		-- cycle: the full length every part must add up to.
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
				-- Hidden by a change of look.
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
	-- UI.LookSeed: numbers fixed per piece, so neighbors don't show the same part of a tile.
	local u, v = UI.LookSeed(h, "boughs")
	h[KEY.Face]:SetTexCoord(u, u + w / M.FACE, v, v + tall / M.FACE)
	-- The blurred lights: a band under the header, cut off at the bottom on a short piece.
	if not mini and Option(h, "glow") ~= false then
		local along = UI.LookSeed(h, "glow")
		local wide, head, foot = w - 2, g.head or 0, g.foot or 0
		local k = min(M.GLOW_BAND, tall - 2 - head - foot)
		UI.LookBox(h[KEY.Glow], g, 1, 1 + head, 1, tall - 1 - head - k)
		h[KEY.Glow]:SetTexCoord(along, along + wide / M.GLOW_TILE, 0, k / M.GLOW_BAND)
		h[KEY.Glow]:SetShown(k >= 1)
	end
	-- The sides. `was` keeps what the last fit set, so a resize only changes how much of the tiles they show.
	local style = Style(h)
	local a, b = UI.LookSeed(h, "garland")
	local dressed = h.dressed or 0   -- nil if fitted before the first dress
	local was = h[KEY.Laid]
	if not was then
		was = {}
		h[KEY.Laid] = was
	end
	-- Docking to a full-size piece, or undocking, swaps the sides' art.
	local small = Small(h)
	if h[KEY.Small] ~= nil and small ~= h[KEY.Small] then
		local la, lb, lit = Lights(h)
		h[KEY.Small] = WearSides(h, UI.LookAccent(h), la, lb, lit)
		was.bandsAt, was.sides = nil, nil
	end
	local OUT, IN, RUN = M.OUT, M.IN, M.RUN
	if small then OUT, IN = M.MINI.OUT, M.MINI.IN end
	-- The corners' size, which decides where the sides end. UI.Meet.Reach: on joined pieces, the size of the whole shape,
	-- and whether it has a full-size piece.
	local trim = Option(h, "growth") == "trim"
	local most = style.most or M.MOST
	local side, grand = min(w, tall), false
	if UI.Meet then side, grand = UI.Meet.Reach(h, side) end
	local D = floor(min(trim and min(M.TRIM, most) or most, side * M.SHARE))
	local lush = not trim and D >= M.LUSH_AT
	local grown = D >= M.LEAST
	if mini and not grand then
		D, lush = floor(min(M.MINI.MOST, side * M.SHARE)), false
		grown = D >= M.MINI.LEAST
		if style.fixed then D, grown = M.MINI.MOST, side >= M.MINI.LEAST end
	elseif style.fixed then
		D, lush, grown = most, false, side >= M.FIXED_LEAST
	end
	-- On a bar's housing this short a garland would cover the bar.
	local bare = h.slim == true and tall < M.MINI.SLIM
	h.noCorners = bare or nil   -- read by UI.Meet
	if bare then grown = false end
	local J = Join(style, small)
	local close = style.close or style.join
	if close and small then close = close * M.MINI.K end
	local ends = UI.LookEnds(h, grown, J, style.margin[small and 2 or 1], close)
	local runs, Run = NAMES.side, UI.LookRun
	if not Same(was, "bandsAt", g, OUT, ends.code) then
		was.sides = nil
		UI.LookBands(h, g, runs, OUT, IN, ends)
	end
	local across, down = w + 2 * J, tall + 2 * J
	local cells = style.cells and style.cells[small and 2 or 1]
	if cells then
		-- Start each side on a cell's edge.
		local cell = RUN / cells
		local wide, wa = Whole(across, cell, cells, style.short)
		local high, ha = Whole(down, cell, cells, style.short)
		local ka, kb = floor(a * cells), floor(b * cells)
		Run(h, runs, "Top", ends, ka / cells + wa, wide, across, J)
		Run(h, runs, "Foot", ends, ((ka + 5) % cells) / cells + wa, wide, across, J)
		Run(h, runs, "Left", ends, kb / cells + ha, high, down, J)
		Run(h, runs, "Right", ends, ((kb + 9) % cells) / cells + ha, high, down, J)
	else
		Run(h, runs, "Top", ends, a, across / RUN, across, J)
		Run(h, runs, "Foot", ends, (a + 0.37) % 1, across / RUN, across, J)
		Run(h, runs, "Left", ends, b, down / RUN, down, J)
		Run(h, runs, "Right", ends, (b + 0.53) % 1, down / RUN, down, J)
	end
	local shown = not bare and w >= 2 * IN and tall >= 2 * IN
	-- Also after each dress: another look may have hidden them since.
	if was.sides ~= shown or was.sidesFor ~= dressed then
		was.sides, was.sidesFor = shown, dressed
		for _, side in ipairs(SIDES) do
			for k, name in ipairs(NAMES.side[side]) do h[name]:SetShown(shown and Has(style, k, small)) end
		end
	end
	-- The corners.
	-- UI.LookMade is true only on the call that makes them.
	if grown and UI.LookMade(h, KEY.Corners) then
		local _, _, lit = Lights(h)
		DressCorners(h, UI.LookAccent(h), lit)
		was.art, was.cornersAt, was.grown = nil, nil, nil
	end
	-- Art, position and visibility are each set only when they change, to keep a resize cheap.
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
	-- Falling flakes. def.mote: { option = its switch's key, file, tint = function(i, h) or nil for white }.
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

-- ------------------------------------------------------------------ the title's line and ribbon
-- def.lines: { file, band = it has a part in your color, gloss = highlights, lit = the light circuits }.
local LINES = def.lines
-- runs: tiled along the line. head: tiled along the ribbon. hung: the bauble under the bow.
local LINE_PARTS = { runs = { "band", "cord", "gloss", "a", "b" }, head = { "satin", "sheen", "hem" }, hung = { "key", "bauble", "light" } }
-- strip: the header's strip texture, or nil for a line with no header, which gets no ribbon.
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
	-- sized true: the owner changed size, so only the texcoords and the bow need updating.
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
			-- Parts this line doesn't have get alpha 0 with their tint. Not Hide: UI.LookLine shows and hides all parts together.
			local lights = L.lit and 1 or 0
			Theme.Tint(set.band, accent, L.band and 1 or 0)
			UI.LookWear(set.bowKey, Art(def.bow .. "Key"))
			UI.LookWear(set.bow, Art(def.bow))
			UI.LookWear(set.key, Art(file .. "Key"))
			UI.LookWear(set.bauble, Art(file))
			UI.LookWear(set.light, Art(file .. "Light"))
			Theme.Tint(set.cord, WHITE, 1)
			Theme.Tint(set.gloss, WHITE, L.gloss and 1 or 0)
			Theme.Tint(set.a, lit, lights)
			Theme.Tint(set.b, lit, lights)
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
			-- A fade sets alpha, which would show the circuits of a line without lights.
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
-- def.keys(Lifted): a button edge per style, as UI.KEY_MAKES' `art`.
local KEYS = def.keys(Lifted)
UI.KEY_MAKES[K] = { edge = { MEDIA .. def.keyEdge, 6 }, rim = "white",
	art = function(f) return KEYS[Option(f, "style")] or KEYS[def.default] end,
	lean = function()
		local r, g, b = Theme.Accent()
		return r * RIBBON, g * RIBBON, b * RIBBON, 0.45
	end,
	grain = 0.4, face = function() return MEDIA .. def.keyFace end,
	hover = { color = Lifted(Theme.Accent, 0.5), lift = 0.12, light = 0 } }

-- ------------------------------------------------------------------ registration
-- CORNER and SIDE let UI.Meet hide the art where two joined pieces touch.
local EDGE, CORNER = { KEY.Rim }, {}
for _, side in ipairs(SIDES) do
	for _, name in ipairs(NAMES.side[side]) do EDGE[#EDGE + 1] = name end
end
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
	strip = function(r, g, b, a, h)
		r, g, b = Tone(r, g, b, TONE, h)
		local ar, ag, ab = Rgb(UI.LookAccent(h))
		r, g, b = Blend(r, g, b, ar * RIBBON, ag * RIBBON, ab * RIBBON, STRIP)
		return r, g, b, a, false   -- false: no gloss, as the ribbon has a sheen
	end,
	toneFill = function(r, g, b) return Tone(r, g, b, 0.55) end,
	shade = 0.8,
	inset = 1,
	border = function(h) return h and h.mini and M.MINI.BORDER or Style(h).reach + M.GAP end,
	reach = function(h) return not (h and h.mini) and Style(h).reach or nil end,
	flush = function(h) return not (h and h.mini) and Style(h).flush or nil end,
	hug = M.MINI.HUG,
	-- Unit frames and cards draw their content over the garland (Over), so it needs less room. nil: use `border`.
	inside = function(h)
		local owner = h and h.owner
		if not owner or h.mini or owner.shyWindow then return nil end
		return M.HEAD_IN
	end,
	headIn = function(h) return h and h.mini and M.MINI.BORDER or M.HEAD_IN end,
	out = function(h) return h and h.mini and M.MINI.OUT or M.OUT end,
	-- The mini border's files and sizes, for nameplates: their size is secret, so they can't have a housing. Each side
	-- file also has a <file>Key, the lights, to tint in your color.
	miniArt = function()
		local style = Style()
		local files = MEDIA .. P .. style.files .. "Mini"
		return { rim = MEDIA .. def.rim .. "Mini", rimSlice = M.MINI.RIM, band = M.MINI.OUT + M.MINI.IN, out = M.MINI.OUT,
			run = M.RUN, join = Join(style, true),
			sides = { Top = files .. "Top", Foot = files .. "Foot", Left = files .. "Left", Right = files .. "Right" } }
	end,
	ring = function()
		local style = Style()
		return UI.LookRingFiles(MEDIA .. P .. style.files .. "Ring", style.lit and RINGS.lit or RINGS.keyed)
	end,
	-- A bar's housing has none: its bars decide where it is.
	margin = function(mini, x)
		if x and x.slim == true then return 0 end
		return Style(x).margin[mini and 2 or 1]
	end,
	content = M.CLEAR,
	lineUnder = 3,
	text = "shadow",  -- the text effect unless you picked one; words are hard to read on the face without it
	face = { KEY.Glow, KEY.Face, KEY.Flake, KEY.ShowClimb, KEY.ShowFlash, KEY.ShowBurst, KEY.ShowHot, KEY.ShowCrackle },
	-- The holiday looks share Yule's tail art. def.tail(style): its layers.
	tail = function(h)
		local style = Style(h)
		local face = def.faces[style.face or def.face]
		return "Yule", def.tail(style), { { fill = true }, { file = MEDIA .. face.file, tile = M.FACE, color = face.tint, alpha = face.alpha } }
	end,
	edge = EDGE,
	corners = CORNER,
	sides = SIDE,
	bar = def.bar,
	castArt = def.castArt,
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
