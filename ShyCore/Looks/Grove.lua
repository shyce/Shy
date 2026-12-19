-- The grove look: every housing grown round with a garden, the Garden option saying which:
--   Wild grove     vines braided along each side with leaves and blossoms; bouquets of great leaves, hibiscus and
--                  orchids at the top corners, mossy mounds with ferns and glowing mushrooms at the foot; pearls;
--                  a canopy of leaves behind the piece; fireflies
--   Deep woods     bark-covered branches and fallen sticks along the edges, ivy, shelf fungi, hanging moss; oak leaves
--                  and acorns, a cut log, red toadstools at the corners; trunks fading into the dark behind
--   Flower garden  a climbing rose along each side thick with roses, daisies, lavender and blossom; tulips and a
--                  spray of cherry blossom at the corners, butterflies; petals drifting down behind the piece
--   Gem cave       a ledge of dark fractured rock along each side, druses of crystals in your color grown out of it,
--                  their glow on the rock; raw gems broken through the rock in pockets, veins of gold and pyrite; at
--                  the corners a knot of rock the gem grows from, a boulder under it at the foot; the cave wall
--                  behind; glints of light
-- In every corner one of the game's gems grows as it does in nature (the Gem option: one you pick, or Assorted, a gem
-- of each window's own that it keeps, or Mixed, a gem of each corner's own), or crystals in your color.
-- Light falls through the garden behind what a piece holds (the Light option: the garden's own, or one you pick):
-- morning sun through the canopy, a golden haze, dusk between the trunks, mist rising off the floor, an evening glow,
-- or moonlight on still water. It keeps near the edge it falls from, soft, so words stand on calm ground.
-- Each garden has its own bar fill, icon frame and well. The game runs every movement itself (the light breathing,
-- a star now and then on a gem, the motes: the kit's UI.LookBreath, LookTwinkle and LookDrift): no Lua a frame, and
-- none on a housing not shown.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend
local floor, min = math.floor, math.min

local SLAB = UI.LookSlab
local WHITE = { 1, 1, 1 }
local TONE, STRIP = 0.84, 0.45   -- how far the fill leans to the garden's tone, and how much further the strip leans
-- A head's strip: how deep your color is in it, how far the strip leans to that, and how solid it is (the garden's
-- light shows through the rest); then the shadow it casts on the piece: how far down, how dark under the head.
local HEAD = { 0.42, 0.5, 0.55, 9, 0.4 }

-- The measures (units). A corner is SHARE of the piece's shorter side (MOST at most), lush from LUSH_AT, a sprig under
-- it, none under LEAST; Trim keeps every corner a sprig, TRIM at most. Its art (one file shown at any size) has the
-- plate's corner PLATE of it in from its outer edges, lush or sprig. A gem's specimen is SPEC of the corner (the
-- plate's corner TOP_AT of it in from a top one's outer edges, FOOT_AT from a foot one's outer side and top). A side's run: a band OUT outside the edge and IN inside, VINE long (tiling). A head's line: LINE long,
-- standing LINE_UP over the line and hanging LINE_DOWN under it; at its middle, on a line WREATH_LEAST wide, a wreath (WREATH) and a gem (LINE_GEM, the line's
-- middle LINE_AT in it). The face: a tile FACE a side, its strength the garden's own, following the Background
-- strength on screen. The garden's light: bands LIGHT_BAND tall (unless it says), LIGHT_TILE long. A light breathes from 1 to BREATH[1] and back over BREATH[2] seconds (each
-- corner its own pace, BREATH_STEP apart); a gem's star shows for STAR[1] seconds, every STAR[2] to STAR[3]. Motes:
-- one for each MOTE_AREA square units of a piece (MOTES at most), each MOTE across, drifting MOTE_RISE over
-- MOTE_TIME[1] to MOTE_TIME[2] seconds, from a place MOTE_CLEAR clear of the edge.
local M = {
	PLATE = 30 / 96, MOST = 88, SHARE = 0.57, LUSH_AT = 60, LEAST = 18, TRIM = 36,
	SPEC = 0.5, TOP_AT = 15 / 32, FOOT_AT = { 17 / 32, 24 / 32 },
	OUT = 12, IN = 8, VINE = 256,
	LINE = 256, LINE_UP = 7, LINE_DOWN = 5, WREATH = { 30, 12 }, WREATH_LEAST = 120, LINE_GEM = { 16, 10 }, LINE_AT = { 8, 6 },
	FACE = 256, LIGHT_BAND = 128, LIGHT_TILE = 256,
	BREATH ={ 0.6, 4.2 }, BREATH_STEP = 0.55, STAR = { 0.9, 3.5, 7.5 },
	MOTE_AREA = 7000, MOTES = 8, MOTE = 8, MOTE_RISE = 26, MOTE_TIME = { 5, 9 }, MOTE_CLEAR = 14, MOTE_LIFT = { fall = 0.5, rise = 0.45, glint = 0.45 },
	-- GAP: the frame's inner face stands this far past where a garden's vines reach in (its `reach`). CLEAR: how much
	-- further in a window's content stands: none, the garland grows over it (OVER).
	GAP = 3.5, CLEAR = 0,
	OVER = 20,                -- the garland's frame stands this many levels over the piece's: over what it holds (Build)
	-- How far in from an edge a run's bark and its fringe reach: its band runs IN, but its art does not (measured off
	-- every world's VineTop, VineLeft and VineRight: solid to 2 or 2.5, the fringe to 3). A header's words clear that.
	HEAD_IN = 3,
	-- The mini border (h.mini: a piece's simpler companion: a drawer, a card, a plaque, a meter): the garden's own
	-- border at K of its size, its sides drawn for that size, with fewer accents. A side's run OUT outside the edge and
	-- IN inside (VINE long, as the border's), running JOIN on past each corner so two sides cross there (a small
	-- piece's corner); a corner the garden's sprig, MOST at most (none on a piece with no room for it, LEAST, which
	-- keeps the crossing sides); the finer rim (RIM its slice); no rays, no motes; its frame's inner face BORDER in. A
	-- circle's border (the look's `ring`): the run bent round it, one file shown at any size (UI.LookRingFiles).
	MINI = { K = 0.625, MOST = 25, LEAST = 16, OUT = 6.25, IN = 3.75, JOIN = 2.5, RIM = 6, BORDER = 4 },
}
local CORNERS = { "TL", "TR", "BL", "BR" }
local SIDES = { "Top", "Foot", "Left", "Right" }
local lines = setmetatable({}, { __mode = "k" })   -- owner -> the sets of its lines (below)
-- The regions' names, written once (a fit names every one of them): each side's three runs, each corner's growth
-- (its own colors, yours, their light, a star: the files' endings beside) and its gem's three, and each mote's salt.
local NAMES = { side = {}, corner = {}, gem = {}, mote = {}, growth = { "", "Key", "Light", "Twinkle" } }
for _, side in ipairs(SIDES) do NAMES.side[side] = { "groveVine" .. side, "groveVineKey" .. side, "groveVineLight" .. side } end
for _, c in ipairs(CORNERS) do
	NAMES.corner[c] = { "groveCorner" .. c, "groveCornerKey" .. c, "groveCornerLight" .. c, "groveCornerStar" .. c }
	NAMES.gem[c] = { "groveGem" .. c, "groveGemKey" .. c, "groveGemLight" .. c }
end
for i = 1, M.MOTES do NAMES.mote[i] = "mote" .. i end

-- The gardens: each its files' name, the tone its fill leans to (a color of its own, never black: moss, umber, plum,
-- the cave's blue), its face's strength, its own light (none in the
-- cave), how far its glow lifts your color toward white (its gems and mushrooms), how its motes move (rising
-- fireflies, falling petals, glints in place), how much of your color its own blossoms take (blush: the flowers'
-- whites and lilacs warm to your color, so they never fight it), and its bars' fill, its icons' frame and their well.
-- margin: how far its vines really stand out past a piece's edge, and its mini's (measured off the art, the furthest
-- of the four): what stands beside the piece keeps that clear (the look's `margin`). reach: how far they reach in
-- past the edge, leaves and light too (measured the same way): the frame's inner face stands GAP past it (the look's
-- `border`): the padding buttons and words keep. flush: how far in its art lies solid along most of a side. Content
-- that sits flush with the frame (the minimap's map) meets it there, its edge under the art (the look's `flush`).
local WORLDS = {
	wild = { files = "Wild", tone = { 0.030, 0.085, 0.050 }, face = 0.5, light = "sun", glow = 0.55, motes = "rise",
		bar = "gem", slot = "vine", ground = "moss", margin = { 9.5, 5.25 }, reach = 5, flush = 2.5, head = "swag" },
	woods = { files = "Woods", tone = { 0.075, 0.058, 0.034 }, face = 0.55, light = "dusk", glow = 0.5, motes = "rise",
		bar = "bark", slot = "vine", ground = "moss", margin = { 6.5, 4.25 }, reach = 5, flush = 3, head = "bough" },
	flowers = { files = "Flowers", tone = { 0.080, 0.050, 0.085 }, face = 0.45, light = "evening", glow = 0.6, motes = "fall",
		blush = 0.22, bar = "gem", slot = "vine", ground = "lichen", margin = { 12, 5.25 }, reach = 6.5, flush = 2, head = "bed" },
	cave = { files = "Cave", tone = { 0.030, 0.034, 0.090 }, face = 0.92, light = "none", glow = 0.25, motes = "glint",
		bar = "gem", slot = "gilt", ground = "obsidian", margin = { 12, 5.25 }, reach = 7.5, flush = 2.5, head = "ledge" },
}

-- What grows along the line under a head (the Header option; a garden's own is its `head`): its files' name. No two
-- have the same outline, so a preset is known by its head alone. bare: the gem stands at its middle alone, no wreath
-- round it (a garden's own head keeps the garden's wreath).
local HEADS = { swag = { files = "Swag" }, orchid = { files = "Orchid", bare = true }, bough = { files = "Bough" },
	deadwood = { files = "Deadwood", bare = true }, bed = { files = "Bed" }, moonflower = { files = "Moonflower", bare = true },
	ledge = { files = "Ledge" }, druse = { files = "Druse", bare = true } }

-- The light falling through a garden: its files' name, its color beside the preset it was made for (moving with
-- your accent: Theme.Kin), and its layers: under the face (back: the leaves or trunks stand dark against it) and
-- over it (front), each a band along the top or the foot (band: its height, LIGHT_BAND unless told), its strength in
-- its art, following the Background strength on screen. The moon's is one light placed once along a piece, its
-- water under it (once); the rest repeat along.
local LIGHTS = {
	sun = { files = "Sun", color = { 0.86, 1, 0.70 }, beside = "grove", back = { at = "top" } },
	haze = { files = "Haze", color = { 1, 0.80, 0.42 }, beside = "arcanegarden", back = { at = "top" }, front = { at = "top" } },
	dusk = { files = "Dusk", color = { 1, 0.70, 0.40 }, beside = "deepwood", back = { at = "foot" } },
	mist = { files = "Mist", color = { 0.58, 1, 0.32 }, beside = "felbloom", back = { at = "foot" }, front = { at = "foot" } },
	evening = { files = "Evening", color = { 1, 0.64, 0.72 }, beside = "bloom", back = { at = "top" }, front = { at = "top" } },
	moon = { files = "Moon", color = { 0.80, 0.90, 1 }, beside = "moonwell", once = true, back = { at = "top" },
		front = { at = "foot", band = 64 } },
}
local LIGHT_LAYERS = { { "groveLight", "back", "Back" }, { "groveLightFront", "front", "Front" } }   -- a region, its layer, its file's ending

-- The game's gems (their item IDs: each choice shows its icon), each drawn as it grows in nature; "accent" crystals
-- in your color.
local GEMS = {
	{ key = "Malachite", text = "Malachite", item = 774 },
	{ key = "Tigerseye", text = "Tigerseye", item = 818 },
	{ key = "Shadowgem", text = "Shadowgem", item = 1210 },
	{ key = "MossAgate", text = "Moss Agate", item = 1206 },
	{ key = "Moonstone", text = "Lesser Moonstone", item = 1705 },
	{ key = "Jade", text = "Jade", item = 1529 },
	{ key = "Citrine", text = "Citrine", item = 3864 },
	{ key = "Aquamarine", text = "Aquamarine", item = 7909 },
	{ key = "StarRuby", text = "Star Ruby", item = 7910 },
	{ key = "Opal", text = "Large Opal", item = 12799 },
	{ key = "Sapphire", text = "Blue Sapphire", item = 12361 },
	{ key = "Diamond", text = "Azerothian Diamond", item = 12800 },
	{ key = "Emerald", text = "Huge Emerald", item = 12364 },
	{ key = "Arcane", text = "Arcane Crystal", item = 12363 },
	{ key = "BlackDiamond", text = "Black Diamond", item = 11754 },
	{ key = "Souldarite", text = "Souldarite", item = 19774 },
	{ key = "Fel", text = "Fel Crystal", item = 248819 },
	{ key = "Torbernite", text = "Torbernite", item = 248820 },
	{ key = "Pyrite", text = "Pyrite", item = 249391 },
	{ key = "Quartz", text = "Huge Quartz Gem", item = 272015 },
	{ key = "Corrupted", text = "Corrupted Gemstone", item = 277154 },
}
local GEM_KEY = { accent = "Key" }
local GEM_KEYS = {}   -- the gems' files' keys, in order: a piece's own pick is one of these
for _, gem in ipairs(GEMS) do
	GEM_KEY[gem.key] = gem.key
	GEM_KEYS[#GEM_KEYS + 1] = gem.key
end

local function Option(x, key)
	return UI.LookOption(x, key, "grove")
end

-- The garden a housing (or a line's owner, a button) is grown round with: its own (a card showing a preset), else
-- the theme's.
local function World(x)
	local key = Option(x, "garden")
	return WORLDS[key] or WORLDS.wild
end

-- What grows along a head's line: the one picked, or the garden's own.
local function Head(x)
	local key = Option(x, "head")
	return HEADS[key] or HEADS[World(x).head]
end

-- The light through it: the one picked, or the garden's own; nil for none.
local function Light(x)
	local key = Option(x, "light")
	if key == "garden" then key = World(x).light end
	return LIGHTS[key]
end

-- The gem a housing (or a line's owner) grows in a corner: its files' key ("Key" for your color). Assorted: one gem
-- of the piece's own, the same every time (UI.LookPick: for good on a named window); Mixed: a gem of each corner's
-- own (the line's its top left's).
local function Gem(x, corner)
	local pick = Option(x, "gem")
	if pick == "assorted" then return UI.LookPick(x, GEM_KEYS, "gem") end
	if pick == "mixed" then return UI.LookPick(x, GEM_KEYS, "gem" .. (corner or "TL")) end
	return GEM_KEY[pick] or "Key"
end

-- How far the face's parts follow the Background, on a window as on a piece: the face is the ground.
local function Through()
	return UI.LookThrough("grove")
end

-- Your color lifted toward white: the light the garden gives off.
local function Lifted(accent, k)
	return function()
		local r, g, b = accent()
		return r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
	end
end

-- The garden's own growth: its colors, blushed with yours as far as the garden takes it.
local function Grown(accent, world)
	return world.blush and Lifted(accent, 1 - world.blush) or WHITE
end

-- ------------------------------------------------------------------ the movement (the kit's: UI.LookBreath and kin)
local function Breath(t, period)
	UI.LookBreath(t, period, M.BREATH[1])
end
local Twinkle, Still = UI.LookTwinkle, UI.LookStill
local function Drift(t, rise, time)
	UI.LookDrift(t, 0, rise, time)
end

-- A region of the garland onto the frame over the piece (UI.Meet keeps it off while the piece is joined).
local function Home(t, over)
	if UI.Meet then UI.Meet.Home(t, over) else t:SetParent(over) end
end

-- ------------------------------------------------------------------ built, dressed, fitted
local function Build(h, kit)
	local owner = kit.owner
	-- The garland grows over what the piece holds, as a garden does over a wall: its runs, corners and gems go onto a
	-- frame over the piece's own the first time it is worn (Over), the face and the rim staying under.
	h.groveOwner, h.groveRaised = owner, {}
	local function Tex(name, layer, sublevel, raised)
		local t = kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
		if raised then h.groveRaised[#h.groveRaised + 1] = t end
		return t
	end
	-- The face: the garden behind the piece, its light under it and over it (both added).
	Tex("groveLight", "BACKGROUND", -5):SetBlendMode("ADD")
	Tex("groveFace", "BACKGROUND", -4)
	kit.Out(h.groveFace, -1)
	Tex("groveLightFront", "BACKGROUND", -3):SetBlendMode("ADD")
	-- The edge: its shade, then each side's run (its own colors, what is in your color, its light).
	UI.LookWear(Tex("groveRim", "BORDER", 0), MEDIA .. "GroveRim", nil, nil, 8)
	kit.Out(h.groveRim, 0)
	for _, side in ipairs(SIDES) do
		Tex("groveVine" .. side, "BORDER", 1, true)
		Tex("groveVineKey" .. side, "BORDER", 2, true)
		Tex("groveVineLight" .. side, "BORDER", 3, true):SetBlendMode("ADD")
	end
	-- Each corner: its growth (its own colors, what is in your color, their light, a star), and its gem. Made the first
	-- time a corner grows on the piece (a nameplate's never does), on the garland's frame if it has one.
	kit.Later("groveCorners", function()
		local over, from = h.groveOver, #h.groveRaised + 1
		for _, c in ipairs(CORNERS) do
			Tex("groveCorner" .. c, "ARTWORK", 0, true)
			Tex("groveCornerKey" .. c, "ARTWORK", 1, true)
			Tex("groveCornerLight" .. c, "ARTWORK", 2, true):SetBlendMode("ADD")
			Tex("groveCornerStar" .. c, "ARTWORK", 3, true):SetBlendMode("ADD")
			Tex("groveGem" .. c, "OVERLAY", 0, true)
			Tex("groveGemKey" .. c, "OVERLAY", 1, true)
			Tex("groveGemLight" .. c, "OVERLAY", 2, true):SetBlendMode("ADD")
		end
		if over then
			for i = from, #h.groveRaised do Home(h.groveRaised[i], over) end
		end
		h.groveCornered = true
	end)
end

-- The hands a housing's corners are drawn in (its top's, its foot's): its own, the same every time it is asked. Asked
-- by whichever comes first, its dress or its fit (a line laid while the housing is dressed can fit it first).
local function Hands(h)
	if not h.groveHands then
		local top, foot = UI.LookSeed(h, "hands")
		h.groveHands = { top < 0.5 and 1 or 2, foot < 0.5 and 1 or 2 }
	end
	return h.groveHands
end

-- A corner's files: its growth's (the garden's lush corner in its hand, or its sprig; left or right) and its gem's.
local function CornerFiles(h, c, lush)
	local foot = c:sub(1, 1) == "B"
	local where = foot and "Foot" or "Top"
	local side = c:sub(2, 2) == "R" and "R" or "L"
	local hand = Hands(h)[foot and 2 or 1]
	local growth = MEDIA .. "Grove" .. World(h).files .. (lush and "Lush" .. where .. hand or "Sprig" .. where) .. side
	local gem = Gem(h, c)
	return growth, MEDIA .. "GroveGem" .. gem .. where .. side, gem ~= "Key"
end

-- The frame the garland stands on, over a window's own (M.OVER levels up) or over the frame a piece says is drawn over
-- it (the minimap's map): the core's (UI.LookOver), asked for the first time the housing wears the garden. It takes no
-- mouse: what is under it is clicked through it. Any other piece on screen (a unit frame, a card, the bars' housing)
-- keeps its garland under what it holds, its portrait and its bars whole.
local function Over(h)
	if h.groveOver or not h.groveOwner then return end
	local over = UI.LookOver(h, M.OVER)
	if not over then return end
	h.groveOver = over
	for _, t in ipairs(h.groveRaised) do Home(t, over) end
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
local function WearSides(h)
	local world = World(h)
	local accent = UI.LookAccent(h)
	local glow = Lifted(accent, world.glow)
	local grown = Grown(accent, world)
	local files = MEDIA .. "Grove" .. world.files
	local mini = Small(h)
	UI.LookWear(h.groveRim, MEDIA .. (mini and "GroveRimMini" or "GroveRim"), nil, nil, mini and M.MINI.RIM or 8)
	for i, side in ipairs(SIDES) do
		local across = i <= 2
		local wrapH, wrapV = across and "REPEAT" or "CLAMP", across and "CLAMP" or "REPEAT"
		local run = files .. (mini and "Mini" or "Vine") .. side
		UI.LookWear(h["groveVine" .. side], run, wrapH, wrapV)
		UI.LookWear(h["groveVineKey" .. side], run .. "Key", wrapH, wrapV)
		UI.LookWear(h["groveVineLight" .. side], run .. "Light", wrapH, wrapV)
		Theme.Tint(h["groveVine" .. side], grown, 1)
		Theme.Tint(h["groveVineKey" .. side], accent, 1)
		Theme.Tint(h["groveVineLight" .. side], glow, 1)
		Breath(h["groveVineLight" .. side], M.BREATH[2] + i * M.BREATH_STEP * 0.5)
	end
	return mini
end

-- The corners and gems in the piece's colors, their light breathing and their stars twinkling (once they are made:
-- Fit).
local function DressCorners(h, accent, glow, grown)
	for i, c in ipairs(CORNERS) do
		Theme.Tint(h["groveCorner" .. c], grown, 1)
		Theme.Tint(h["groveCornerKey" .. c], accent, 1)
		Theme.Tint(h["groveCornerLight" .. c], glow, 1)
		Theme.Tint(h["groveCornerStar" .. c], WHITE, 1)
		Theme.Tint(h["groveGem" .. c], WHITE, 1)
		Theme.Tint(h["groveGemKey" .. c], accent, 1)
		Theme.Tint(h["groveGemLight" .. c], Gem(h, c) ~= "Key" and WHITE or glow, 1)
		local pace = M.BREATH[2] + (i - 1) * M.BREATH_STEP
		Breath(h["groveCornerLight" .. c], pace)
		Breath(h["groveGemLight" .. c], pace + M.BREATH_STEP / 2)
		local u = UI.LookSeed(h, "star" .. c)
		Twinkle(h["groveCornerStar" .. c], M.STAR[2] + u * (M.STAR[3] - M.STAR[2]))
	end
end

local function Dress(h)
	Over(h)
	local world = World(h)
	local accent = UI.LookAccent(h)
	local glow = Lifted(accent, world.glow)
	local grown = Grown(accent, world)
	local files = MEDIA .. "Grove" .. world.files
	local mini = h.mini == true
	UI.LookWear(h.groveFace, files .. "Face", "REPEAT", "REPEAT")
	Theme.Tint(h.groveFace, function() return 1, 1, 1, world.face * Through(h) end)
	h.groveFace:Show()
	-- The light: each layer its file, in the light's color moving with yours, breathing at a pace of its own.
	local light = not mini and Light(h) or nil
	local tint = light and Theme.Kin(light.color, light.beside, accent)
	for i, part in ipairs(LIGHT_LAYERS) do
		local t, layer = h[part[1]], light and light[part[2]]
		if layer then
			local wrap = light.once and "CLAMP" or "REPEAT"
			UI.LookWear(t, MEDIA .. "GroveLight" .. light.files .. part[3], wrap, "CLAMP")
			Theme.Tint(t, function()
				local r, g, b = tint()
				return r, g, b, Through(h)
			end)
			Breath(t, M.BREATH[2] * (2.2 - 0.5 * i))
		end
		t:SetShown(layer ~= nil)
	end
	h.groveRim:Show()
	h.groveSmall = WearSides(h)
	if h.groveCornered then DressCorners(h, accent, glow, grown) end
	-- The lines on this housing's own owner, as it wears its garden and its gem now.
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

-- One side's three runs: where along the tile they start, and how much of it they show.
local function Run(h, side, at, across, long)
	for _, name in ipairs(NAMES.side[side]) do
		if across then h[name]:SetTexCoord(at, at + long, 0, 1) else h[name]:SetTexCoord(0, 1, at, at + long) end
	end
end

-- A corner's growth D a side, the plate's corner p in from its outer edges, and its gem s a side where the art has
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
	for _, name in ipairs(NAMES.gem[c]) do
		local t = h[name]
		t:ClearAllPoints()
		Hang(t, g, top, point, gx, gy)
		t:SetSize(s, s)
	end
end

local function Fit(h, g)
	local world = World(h)
	local w, tall = g.w or 0, g.tall or 0
	local mini = h.mini == true
	-- The face, a texel a unit, from a place of the piece's own.
	local u, v = UI.LookSeed(h, "canopy")
	h.groveFace:SetTexCoord(u, u + w / M.FACE, v, v + tall / M.FACE)
	-- The light: each layer a band along its edge (under a head, over a foot band), a texel a unit, as tall as its art
	-- (a shorter piece shows the part nearest the edge, none with no room), from a place of the piece's own along its
	-- tile; the moon once, somewhere along the middle.
	local light = not mini and Light(h) or nil
	if light then
		local along = UI.LookSeed(h, "light")
		local wide, head, foot = w - 2, g.head or 0, g.foot or 0
		local room = tall - 2 - head - foot
		local u0 = light.once and 0.5 - (0.3 + 0.4 * along) * wide / M.LIGHT_TILE or along
		for _, part in ipairs(LIGHT_LAYERS) do
			local t, layer = h[part[1]], light[part[2]]
			if layer then
				local band = layer.band or M.LIGHT_BAND
				local k = min(band, room)
				if layer.at == "top" then
					UI.LookBox(t, g, 1, 1 + head, 1, tall - 1 - head - k)
					t:SetTexCoord(u0, u0 + wide / M.LIGHT_TILE, 0, k / band)
				else
					UI.LookBox(t, g, 1, tall - 1 - foot - k, 1, 1 + foot)
					t:SetTexCoord(u0, u0 + wide / M.LIGHT_TILE, 1 - k / band, 1)
				end
				t:SetShown(k >= 1)
			end
		end
	end
	-- The runs along the sides: each from a place of its own along the tile. (A mini's sides run J on past each
	-- corner, crossing there.) Hung once a dress; a fit lays only how much of the tile each shows.
	local a, b = UI.LookSeed(h, "garland")
	local dressed = h.dressed or 0   -- (0: fitted before its first dress, as a head's line laid while it is dressed can)
	local was = h.groveLaid
	if not was then
		was = {}
		h.groveLaid = was
	end
	-- (Docked to a piece that is no mini, or let go of it: its sides worn again, the full ones or the mini's.)
	local small = Small(h)
	if h.groveSmall ~= nil and small ~= h.groveSmall then
		h.groveSmall = WearSides(h)
		was.bands, was.sides = nil, nil
	end
	local OUT, IN, RUN, J = M.OUT, M.IN, M.VINE, 0
	if small then OUT, IN, J = M.MINI.OUT, M.MINI.IN, M.MINI.JOIN end
	if was.bands ~= dressed or was.per ~= g.per then
		was.bands, was.per, was.sides = dressed, g.per, nil
		Bands(h, g, OUT, IN, J)
	end
	local wide, high = (w + 2 * J) / RUN, (tall + 2 * J) / RUN
	Run(h, "Top", a, true, wide)
	Run(h, "Foot", (a + 0.37) % 1, true, wide)
	Run(h, "Left", b, false, high)
	Run(h, "Right", (b + 0.53) % 1, false, high)
	local shown = w >= 2 * IN and tall >= 2 * IN
	if was.sides ~= shown then
		was.sides = shown
		for _, side in ipairs(SIDES) do
			for _, name in ipairs(NAMES.side[side]) do h[name]:SetShown(shown) end
		end
	end
	-- The corners: as big as the piece has room for; the sprig on a small piece (or always, trimmed).
	-- (Standing against other pieces, as big as the whole shape's run there has room for: UI.Meet.)
	local trim = Option(h, "growth") == "trim"
	local side, grand = min(w, tall), false
	if UI.Meet then side, grand = UI.Meet.Reach(h, side) end
	local D = floor(min(trim and M.TRIM or M.MOST, side * M.SHARE))
	local lush = not trim and D >= M.LUSH_AT
	local grown = D >= M.LEAST
	if mini and not grand then
		-- The mini's corner: the sprig, smaller; none on a piece too small for it. (One shape with a piece that is no
		-- mini, it wears that piece's corner.)
		D, lush = floor(min(M.MINI.MOST, side * M.SHARE)), false
		grown = D >= M.MINI.LEAST
	end
	-- A corner's art is the piece's for a dress and its growth (lush or the sprig), its place for a dress and a size,
	-- and what of it shows for a dress and whether it has grown: each set when it is another (a piece gliding wider
	-- keeps all three).
	-- (The corners made the first time one grows: dressed then, and laid below as after a dress. None while no corner
	-- has grown: they aren't made.)
	if grown and UI.LookMade(h, "groveCorners") then
		local accent = UI.LookAccent(h)
		DressCorners(h, accent, Lifted(accent, world.glow), Grown(accent, world))
		was.art, was.corners, was.grown = nil, nil, nil
	end
	local owns = h.groveOwn or {}   -- corner -> its gem is one of the game's (no crystals of your color on it)
	h.groveOwn = owns
	if h.groveCornered then
		if was.art ~= dressed or was.lush ~= lush then
			was.art, was.lush = dressed, lush
			for _, c in ipairs(CORNERS) do
				local growth, gem, own = CornerFiles(h, c, lush)
				owns[c] = own
				for i, name in ipairs(NAMES.corner[c]) do UI.LookWear(h[name], growth .. NAMES.growth[i]) end
				UI.LookWear(h[NAMES.gem[c][1]], gem)
				UI.LookWear(h[NAMES.gem[c][2]], own and gem or gem .. "Key")
				UI.LookWear(h[NAMES.gem[c][3]], gem .. "Light")
			end
		end
		if was.corners ~= dressed or was.D ~= D then
			was.corners, was.D = dressed, D
			for _, c in ipairs(CORNERS) do Corner(h, g, c, D, D * M.PLATE, D * M.SPEC) end
		end
		if was.grown ~= dressed or was.grew ~= grown then
			was.grown, was.grew = dressed, grown
			for _, c in ipairs(CORNERS) do
				for _, name in ipairs(NAMES.corner[c]) do h[name]:SetShown(grown) end
				h[NAMES.gem[c][1]]:SetShown(grown)
				h[NAMES.gem[c][2]]:SetShown(grown and not owns[c])
				h[NAMES.gem[c][3]]:SetShown(grown)
			end
		end
	end
	-- The motes over the face, as many as the piece is big, each from a place of its own: fireflies rising, petals
	-- falling, or glints coming and going where they are. A mote is dressed once a dress (its art, its light) and
	-- set moving once: a fit only puts it where the piece's size has it now.
	local pool = UI.LookPool(h, "groveMote", "BACKGROUND", -3, true)
	local count = 0
	if not mini and Option(h, "motes") ~= false and w > 2 * M.MOTE_CLEAR and tall > 2 * M.MOTE_CLEAR + M.MOTE_RISE then
		count = min(M.MOTES, floor(w * tall / M.MOTE_AREA))
	end
	local kind = world.motes
	local light
	for i = 1, count do
		local t = pool:Get(i)
		if t.groveDressed ~= h.dressed then
			t.groveDressed = h.dressed
			light = light or Lifted(UI.LookAccent(h), M.MOTE_LIFT[kind] or 0.45)
			UI.LookWear(t, MEDIA .. "Grove" .. world.files .. "Mote")
			t:SetBlendMode(kind == "fall" and "BLEND" or "ADD")
			Theme.Tint(t, light, 1)
			t:SetSize(M.MOTE, M.MOTE)
		end
		local fx, fy = UI.LookSeed(h, NAMES.mote[i])
		local mx = M.MOTE_CLEAR + fx * (w - 2 * M.MOTE_CLEAR)
		local my = M.MOTE_CLEAR + fy * (tall - 2 * M.MOTE_CLEAR - M.MOTE_RISE) + (kind == "fall" and 0 or M.MOTE_RISE)
		t:ClearAllPoints()
		t:SetPoint("CENTER", g.to, "TOPLEFT", g.inset[1] + mx, -g.inset[2] - my)
		t:Show()
		if t.groveMove ~= kind then
			Still(t)
			t.groveMove = kind
		end
		local time = M.MOTE_TIME[1] + fy * (M.MOTE_TIME[2] - M.MOTE_TIME[1])
		if kind == "rise" then
			Drift(t, M.MOTE_RISE * (0.7 + 0.3 * fx), time)
		elseif kind == "fall" then
			Drift(t, -M.MOTE_RISE * (0.7 + 0.3 * fx), time * 1.3)
		else
			Twinkle(t, time * 0.6, 1.6)
		end
	end
	for i = count + 1, #pool.list do
		local t = pool.list[i]
		if t.groveMove then
			Still(t)
			t.groveMove = nil
		end
	end
	pool:Done(count)
end

-- ------------------------------------------------------------------ a head's line
-- What grows along it (the Header option's pick or the garden's own, from a place of the piece's own; what is in your
-- color on a layer of its own), and on a line wide enough the piece's gem at its middle, in the garden's wreath unless
-- the head is a bare one; the line itself put away. Laid again when the line changes width and when the
-- piece is dressed (its garden or its gem may have changed).
local function Line(owner, line, strip)
	local set = { owner = owner, line = line }
	-- The head stands over the garden as a bough does: its shadow falls on the piece under it.
	if strip then set.cast = UI.HeadCast(strip, HEAD[4], HEAD[5]) end
	local function Tex(sublevel, blend)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, sublevel)
		if blend then t:SetBlendMode(blend) end
		return t
	end
	set.vine, set.vineKey = Tex(4), Tex(4)
	for _, t in ipairs({ set.vine, set.vineKey }) do
		t:SetPoint("TOPLEFT", line, "LEFT", 0, M.LINE_UP)
		t:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, -M.LINE_DOWN)
	end
	set.wreath, set.wreathKey = Tex(5), Tex(5)
	for _, t in ipairs({ set.wreath, set.wreathKey }) do
		t:SetSize(M.WREATH[1], M.WREATH[2])
		t:SetPoint("CENTER", line, "CENTER")
	end
	set.gem, set.key, set.light = Tex(6), Tex(7), Tex(7, "ADD")
	for _, t in ipairs({ set.gem, set.key, set.light }) do
		t:SetSize(M.LINE_GEM[1], M.LINE_GEM[2])
		t:SetPoint("TOPLEFT", line, "CENTER", -M.LINE_AT[1], M.LINE_AT[2])
	end
	set.u = UI.LookSeed({ owner = owner }, "line")
	-- Dressed (its garden's art, its gem, their colors) when its piece is, and laid by its width; `sized`: only laid,
	-- and only at another width (its owner's size script runs at every step of a glide).
	function set.lay(sized)
		if sized ~= true then
			local world = World(owner)
			local gem = Gem(owner)
			local own = gem ~= "Key"
			local file = MEDIA .. "GroveGem" .. gem .. "Line"
			local accent = UI.LookAccent(owner)
			local grows = Head(owner)
			local head = MEDIA .. "GroveHead" .. grows.files
			set.bare = grows.bare
			UI.LookWear(set.vine, head, "REPEAT", "CLAMP")
			UI.LookWear(set.vineKey, head .. "Key", "REPEAT", "CLAMP")
			UI.LookWear(set.wreath, MEDIA .. "Grove" .. world.files .. "Wreath")
			UI.LookWear(set.wreathKey, MEDIA .. "Grove" .. world.files .. "WreathKey")
			UI.LookWear(set.gem, file)
			UI.LookWear(set.key, own and file or file .. "Key")
			UI.LookWear(set.light, file .. "Light")
			local grown = Grown(accent, world)
			Theme.Tint(set.vine, grown, 1)
			Theme.Tint(set.vineKey, accent, 1)
			Theme.Tint(set.wreath, grown, 1)
			Theme.Tint(set.wreathKey, accent, 1)
			Theme.Tint(set.gem, WHITE, 1)
			Theme.Tint(set.key, accent, 1)
			Theme.Tint(set.light, own and WHITE or Lifted(accent, world.glow), 1)
			set.own, set.wide = own, nil
		end
		local w = line:GetWidth()
		if not w or issecretvalue(w) or w <= 0 or w == set.wide then return end
		set.wide = w
		local u, own = set.u, set.own
		set.vine:SetTexCoord(u, u + w / M.LINE, 0, 1)
		set.vineKey:SetTexCoord(u, u + w / M.LINE, 0, 1)
		local crowned = w >= M.WREATH_LEAST
		local wreathed = crowned and not set.bare
		set.wreath:SetAlpha(wreathed and 1 or 0)
		set.wreathKey:SetAlpha(wreathed and 1 or 0)
		set.gem:SetAlpha(crowned and 1 or 0)
		set.key:SetAlpha((crowned and not own) and 1 or 0)
		set.light:SetAlpha(crowned and 1 or 0)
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
	return { set.vine, set.vineKey, set.wreath, set.wreathKey, set.gem, set.key, set.light, set.cast }, set.lay
end

-- ------------------------------------------------------------------ buttons
-- A button: its garden's own edge (a vine in leaf, bark, a stem with petals in your color, rock with crystals grown
-- in it), the garden's face over it, and your color's light inside the edge, brighter under the mouse.
local KEY_OVER, KEY_GROWN = { lift = 0.3, a = 0.9, rest = 0.3 }, { lift = 0.3 }
local KEYS = {
	Wild = { name = "GroveWild", over = KEY_OVER },
	Woods = { name = "GroveWoods", over = KEY_OVER },
	Flowers = { name = "GroveFlowers", key = KEY_GROWN, over = KEY_OVER },
	Cave = { name = "GroveCave", key = KEY_GROWN, over = KEY_OVER },
}

UI.KEY_MAKES.grove = { edge = { MEDIA .. "GroveKey", 6 }, rim = "white", grain = 0.5, face = function() return MEDIA .. "Grove" .. World().files .. "Face" end,
	art = function(f) return KEYS[World(f).files] or KEYS.Wild end,
	hover = { color = Lifted(Theme.Accent, 0.5), lift = 0.12, light = 0 } }

-- ------------------------------------------------------------------ the kind
-- (CORNER: what grows at each corner, left off one that stands against another piece.)
local EDGE, CORNER = { "groveRim" }, {}
for _, side in ipairs(SIDES) do
	for _, part in ipairs({ "groveVine", "groveVineKey", "groveVineLight" }) do EDGE[#EDGE + 1] = part .. side end
end
-- (SIDE: a side's vine, left off where the piece beside it wears the one between them.)
local SIDE = { T = NAMES.side.Top, B = NAMES.side.Foot, L = NAMES.side.Left, R = NAMES.side.Right }
for _, c in ipairs(CORNERS) do
	CORNER[c] = {}
	for _, part in ipairs({ "groveCorner", "groveCornerKey", "groveCornerLight", "groveCornerStar", "groveGem", "groveGemKey", "groveGemLight" }) do
		EDGE[#EDGE + 1] = part .. c
		CORNER[c][#CORNER[c] + 1] = part .. c
	end
end

local GEM_CHOICES = { { value = "accent", text = "Your color" }, { value = "assorted", text = "Assorted" }, { value = "mixed", text = "Mixed" } }
for _, gem in ipairs(GEMS) do GEM_CHOICES[#GEM_CHOICES + 1] = { value = gem.key, text = gem.text, item = gem.item } end

local function Tone(r, g, b, k)
	local tone = World().tone
	return Blend(r, g, b, tone[1], tone[2], tone[3], k)
end

UI.LookKind("grove", {
	name = "Grove",
	docks = "ornate",
	-- A soft line of your color, as the light falls through leaves.
	divider = { lines = { { 0, "accent", 0.35 } }, fade = 0.5 },
	strength = 72, wells = 100,
	words = "A garden grown round every piece, the game's gems growing in it.",
	short = "Garden",
	options = {
		{ key = "garden", label = "Garden", kind = "choice", default = "wild", desc = "The garden grown round your pieces.",
			choices = { { value = "wild", text = "Wild grove" }, { value = "woods", text = "Deep woods" }, { value = "flowers", text = "Flower garden" },
				{ value = "cave", text = "Gem cave" } } },
		{ key = "gem", label = "Gem", kind = "choice", default = "accent", choices = GEM_CHOICES,
			desc = "The gem growing in your corners: your color's crystals, one gem a window, one gem a corner, or a gem you pick." },
		{ key = "growth", label = "Growth", kind = "choice", default = "lush", desc = "How much the garden grows at the corners.",
			choices = { { value = "lush", text = "Lush" }, { value = "trim", text = "Trim" } } },
		{ key = "head", label = "Header", kind = "choice", default = "garden", desc = "What grows along the line under a title.",
			choices = { { value = "garden", text = "The garden's own" }, { value = "swag", text = "Hanging vines" }, { value = "orchid", text = "Orchids" },
				{ value = "bough", text = "Mossy bough" }, { value = "deadwood", text = "Fallen sticks" }, { value = "bed", text = "Flower bed" },
				{ value = "moonflower", text = "Still water" }, { value = "ledge", text = "Rock ledge" }, { value = "druse", text = "Crystal crust" } } },
		{ key = "light", label = "Light", kind = "choice", default = "garden", desc = "The light falling through the garden behind your pieces.",
			choices = { { value = "garden", text = "The garden's own" }, { value = "sun", text = "Morning sun" }, { value = "haze", text = "Golden haze" },
				{ value = "dusk", text = "Dusk" }, { value = "mist", text = "Rising mist" }, { value = "evening", text = "Evening glow" },
				{ value = "moon", text = "Moonlight" }, { value = "none", text = "None" } } },
		{ key = "motes", label = "Motes", kind = "switch", default = true, desc = "Fireflies, petals or glints drifting behind your pieces." },
	},
	density = UI.LookDense(0.6, 1.6),
	fill = function(r, g, b, a)
		r, g, b = Tone(r, g, b, TONE)
		return r, g, b, a
	end,
	-- A head: the garden's tone with your color's deep shade in it and a sheen on it, the garden's light showing
	-- through: never a black band across a lit piece.
	strip = function(r, g, b, a, h)
		r, g, b = Tone(r, g, b, TONE)
		r, g, b = Blend(r, g, b, SLAB[1], SLAB[2], SLAB[3], STRIP)
		local accent = UI.LookAccent(h)
		local ar, ag, ab
		if type(accent) == "function" then ar, ag, ab = accent() else ar, ag, ab = accent[1], accent[2], accent[3] end
		r, g, b = Blend(r, g, b, ar * HEAD[1], ag * HEAD[1], ab * HEAD[1], HEAD[2])
		return r, g, b, a * HEAD[3], true
	end,
	toneFill = function(r, g, b) return Tone(r, g, b, 0.55) end,
	shade = 0.8,
	inset = 1,
	border = function(h) return h and h.mini and M.MINI.BORDER or World(h).reach + M.GAP end,
	reach = function(h) return not (h and h.mini) and World(h).reach or nil end,
	flush = function(h) return not (h and h.mini) and World(h).flush or nil end,
	-- A piece on screen (a unit frame, a card) keeps its garland under what it holds (Over): its bars and rows clear
	-- the bark alone, HEAD_IN in. A window, a mini or a look asked by name keeps the border.
	inside = function(h)
		local owner = h and h.owner
		if not owner or h.mini or owner.shyWindow then return nil end
		return M.HEAD_IN
	end,
	-- (Round a header its words and controls clear the garland's bark itself, HEAD_IN in: its clear gap is content's.)
	headIn = function(h) return h and h.mini and M.MINI.BORDER or M.HEAD_IN end,
	-- (The garland grows past the piece's edge too: what stands against a piece from outside keeps clear of it.)
	out = function(h) return h and h.mini and M.MINI.OUT or M.OUT end,
	-- The mini border as files, for whoever lays it with no housing (a nameplate: nothing on it may be measured).
	-- What stands beside a piece keeps clear of the garden's vines.
	margin = function(mini, x) return World(x).margin[mini and 2 or 1] end,
	miniArt = function()
		local files = MEDIA .. "Grove" .. World().files .. "Mini"
		return { rim = MEDIA .. "GroveRimMini", rimSlice = M.MINI.RIM, band = M.MINI.OUT + M.MINI.IN, out = M.MINI.OUT,
			run = M.VINE, join = M.MINI.JOIN,
			sides = { Top = files .. "Top", Foot = files .. "Foot", Left = files .. "Left", Right = files .. "Right" } }
	end,
	-- A circle's border (UI.LookRingFiles): the garden's own run bent round it, its light lifted as the world's.
	ring = function()
		local world = World()
		return UI.LookRingFiles(MEDIA .. "Grove" .. world.files .. "Ring", { key = true, light = true, glow = world.glow })
	end,
	content = M.CLEAR,
	text = "shadow",   -- words are set off from the garden behind them while no text effect is picked
	face = { "groveLight", "groveFace", "groveLightFront", "groveMote" },
	-- A chat bubble's tail (UI.LookTail): the mini rim and the garden's run along the foot, grown on round it, over
	-- the garden's own ground.
	tail = function(h)
		local world = World(h)
		local accent = UI.LookAccent(h)
		return "Grove" .. world.files, { { layer = "Rim", color = WHITE }, { layer = "Vine", color = Grown(accent, world) },
			{ layer = "Key", color = accent }, { layer = "Light", color = Lifted(accent, world.glow), blend = "ADD" } },
			{ { fill = true }, { file = MEDIA .. "Grove" .. world.files .. "Face", tile = M.FACE, color = WHITE, alpha = world.face } }
	end,
	edge = EDGE,
	corners = CORNER,
	sides = SIDE,
	bar = function() return World().bar end,
	slot = function() return World().slot end,
	gilt = 0,   -- the cave's gems stay set in gold
	ground = function() return World().ground end,
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
