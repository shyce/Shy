-- The Grove look: a garden grown around every piece, one of four (WORLDS, the Garden option).
--
--   vine     the growth along each side
--   corner   a clump at each corner, "lush" on a big piece or a "sprig" on a small one, with a gem in it
--   head     what grows along the line under a title (HEADS)
--   light    a soft glow behind the content, from the top or the foot (LIGHTS)
--   motes    fireflies, petals or glints drifting over the background
--
-- Most of that art comes in up to three layers: the natural colors, the parts in your color (Key), and a glow (Light).
-- The game runs all the animations, with no Lua per frame.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend
local floor, min = math.floor, math.min

local SLAB = UI.LookSlab
local WHITE = { 1, 1, 1 }
local TONE, STRIP = 0.84, 0.45   -- how far the fill blends to the garden's tone, and then the strip to UI.LookSlab
-- A head's strip: your color's brightness in it, how far the strip blends to that, its alpha, then the height and alpha
-- of the shadow under the head.
local HEAD = { 0.42, 0.5, 0.55, 9, 0.4 }

-- Units and seconds.
--   SHARE, MOST     a corner's size: a share of the piece's shorter side, up to MOST
--   LUSH_AT, LEAST  a corner this big is lush; under LEAST there's none
--   TRIM            the most with Growth on Trim, always a sprig
--   PLATE           in a corner's art, where the plate's corner is: this share in from its outer edges
--   SPEC            a gem's size, as a share of its corner
--   TOP_AT, FOOT_AT where the plate's corner is in a gem's art (FOOT_AT: across, down)
--   OUT, IN, VINE   how far a vine reaches outside and inside the edge, and its tile's length
--   LINE, LINE_UP, LINE_DOWN   the head's growth: tile length, and how far it reaches above and below the line
--   WREATH, LINE_GEM, LINE_AT  the wreath's and gem's size on that line, and the line's middle in the gem's art. Both
--                   need a line WREATH_LEAST wide.
--   FACE, LIGHT_BAND, LIGHT_TILE   the background's tile; the light's height and tile length
--   BREATH          { lowest alpha, seconds } of a glow's pulse. Each corner is BREATH_STEP seconds slower than the one
--                   before
--   STAR            a gem's star: { unused, least, most } seconds between twinkles
--   MOTE...         motes: square units for each, most on a piece, size, how far they drift, { least, most } seconds
--                   that takes, distance from the edge, and how far your color is lifted to white by how they move
local M = {
	PLATE = 30 / 96, MOST = 88, SHARE = 0.57, LUSH_AT = 60, LEAST = 18, TRIM = 36,
	SPEC = 0.5, TOP_AT = 15 / 32, FOOT_AT = { 17 / 32, 24 / 32 },
	OUT = 12, IN = 8, VINE = 256,
	LINE = 256, LINE_UP = 7, LINE_DOWN = 5, WREATH = { 30, 12 }, WREATH_LEAST = 120, LINE_GEM = { 16, 10 }, LINE_AT = { 8, 6 },
	FACE = 256, LIGHT_BAND = 128, LIGHT_TILE = 256,
	BREATH ={ 0.6, 4.2 }, BREATH_STEP = 0.55, STAR = { 0.9, 3.5, 7.5 },
	MOTE_AREA = 7000, MOTES = 8, MOTE = 8, MOTE_RISE = 26, MOTE_TIME = { 5, 9 }, MOTE_CLEAR = 14, MOTE_LIFT = { fall = 0.5, rise = 0.45, glint = 0.45 },
	-- GAP: from where the vines reach (WORLDS' reach) to the frame's inner edge. CLEAR: a window's extra content margin.
	GAP = 3.5, CLEAR = 0,
	OVER = 20,                -- frame levels the vines and corners are raised over a window's content (Over)
	-- How far in the visible part of the vines reaches, measured from the art. Less than IN, which has a blank margin.
	HEAD_IN = 3,
	-- The mini border (h.mini: drawers, cards, plaques), with no light and no motes. K: its scale. OUT, IN: as above.
	-- JOIN: how far each side runs past the corners, so the sides cross there. MOST, LEAST: a corner's size, always a
	-- sprig. RIM: the rim's slice margin. BORDER: the frame's inner edge. HUG: how far in the vine is solid.
	MINI = { K = 0.625, MOST = 25, LEAST = 16, OUT = 6.25, IN = 3.75, JOIN = 2.5, RIM = 6, BORDER = 4, HUG = 1.75 },
}
local CORNERS = { "TL", "TR", "BL", "BR" }
local SIDES = { "Top", "Foot", "Left", "Right" }
local lines = setmetatable({}, { __mode = "k" })   -- owner -> the sets Line made on it
-- Region names and mote salts, made once so Fit builds no strings. growth: the file endings for NAMES.corner's four.
local NAMES = { side = {}, corner = {}, gem = {}, mote = {}, growth = { "", "Key", "Light", "Twinkle" } }
for _, side in ipairs(SIDES) do NAMES.side[side] = { "groveVine" .. side, "groveVineKey" .. side, "groveVineLight" .. side } end
for _, c in ipairs(CORNERS) do
	NAMES.corner[c] = { "groveCorner" .. c, "groveCornerKey" .. c, "groveCornerLight" .. c, "groveCornerStar" .. c }
	NAMES.gem[c] = { "groveGem" .. c, "groveGemKey" .. c, "groveGemLight" .. c }
end
for i = 1, M.MOTES do NAMES.mote[i] = "mote" .. i end

-- The gardens.
--   files    their files' name
--   tone     what the fill blends to
--   face     the background's alpha
--   light, head   the LIGHTS and HEADS key when the option is "garden" (Match the garden)
--   glow     how far your color is lifted to white in its glows
--   motes    "rise", "fall" or "glint"
--   blush    how much of your color goes into its flowers, so the two don't clash
--   bar, slot, ground   see UI.LookKind
-- Measured from the art, in units:
--   margin   how far the vines stick out past the edge: { full, mini }
--   reach    how far they reach in, leaves and glow included
--   flush    how far in they're solid along most of a side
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

-- What grows along the line under a head (the Header option). bare: no wreath around the gem.
local HEADS = { swag = { files = "Swag" }, orchid = { files = "Orchid", bare = true }, bough = { files = "Bough" },
	deadwood = { files = "Deadwood", bare = true }, bed = { files = "Bed" }, moonflower = { files = "Moonflower", bare = true },
	ledge = { files = "Ledge" }, druse = { files = "Druse", bare = true } }

-- The light behind the content (the Light option).
--   color, beside   its color with the preset `beside`; Theme.Kin shifts it for other accents
--   back, front     its layers, under and over the background. at: the edge it comes from. band: its height, if not
--                   LIGHT_BAND.
--   once            shown once along the piece, not tiled
local LIGHTS = {
	sun = { files = "Sun", color = { 0.86, 1, 0.70 }, beside = "grove", back = { at = "top" } },
	haze = { files = "Haze", color = { 1, 0.80, 0.42 }, beside = "arcanegarden", back = { at = "top" }, front = { at = "top" } },
	dusk = { files = "Dusk", color = { 1, 0.70, 0.40 }, beside = "deepwood", back = { at = "foot" } },
	mist = { files = "Mist", color = { 0.58, 1, 0.32 }, beside = "felbloom", back = { at = "foot" }, front = { at = "foot" } },
	evening = { files = "Evening", color = { 1, 0.64, 0.72 }, beside = "bloom", back = { at = "top" }, front = { at = "top" } },
	moon = { files = "Moon", color = { 0.80, 0.90, 1 }, beside = "moonwell", once = true, back = { at = "top" },
		front = { at = "foot", band = 64 } },
}
-- { region, LIGHTS key, file ending }
local LIGHT_LAYERS = { { "groveLight", "back", "Back" }, { "groveLightFront", "front", "Front" } }

-- item: the item ID whose icon the option shows.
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
local GEM_KEY = { accent = "Key" }   -- Gem option -> file name part. "Key": crystals in your color.
local GEM_KEYS = {}   -- the parts, in order, for Assorted and Mixed to pick from
for _, gem in ipairs(GEMS) do
	GEM_KEY[gem.key] = gem.key
	GEM_KEYS[#GEM_KEYS + 1] = gem.key
end

-- x here and below: a housing, a frame, or nil for the theme's setting.
local function Option(x, key)
	return UI.LookOption(x, key, "grove")
end

local function World(x)
	local key = Option(x, "garden")
	return WORLDS[key] or WORLDS.wild
end

local function Head(x)
	local key = Option(x, "head")
	return HEADS[key] or HEADS[World(x).head]
end

-- Returns nil for no light.
local function Light(x)
	local key = Option(x, "light")
	if key == "garden" then key = World(x).light end
	return LIGHTS[key]
end

-- Returns the file name part of the gem in a corner (none given: the head's line, the same as the top left's).
-- Assorted picks one gem per piece, Mixed one per corner. A piece keeps its picks (UI.LookPick).
local function Gem(x, corner)
	local pick = Option(x, "gem")
	if pick == "assorted" then return UI.LookPick(x, GEM_KEYS, "gem") end
	if pick == "mixed" then return UI.LookPick(x, GEM_KEYS, "gem" .. (corner or "TL")) end
	return GEM_KEY[pick] or "Key"
end

local function Through()
	return UI.LookThrough("grove")
end

-- Returns a color function: `accent` blended to white by k.
local function Lifted(accent, k)
	return function()
		local r, g, b = accent()
		return r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
	end
end

-- The tint of the growth's natural-color layer.
local function Grown(accent, world)
	return world.blush and Lifted(accent, 1 - world.blush) or WHITE
end

-- ------------------------------------------------------------------ animation
local function Breath(t, period)
	UI.LookBreath(t, period, M.BREATH[1])
end
local Twinkle, Still = UI.LookTwinkle, UI.LookStill
local function Drift(t, rise, time)
	UI.LookDrift(t, 0, rise, time)
end

-- Moves a region to the raised frame. Through UI.Meet, which holds regions elsewhere while two pieces are joined.
local function Home(t, over)
	if UI.Meet then UI.Meet.Home(t, over) else t:SetParent(over) end
end

-- ------------------------------------------------------------------ built, dressed, fitted
local function Build(h, kit)
	local owner = kit.owner
	-- groveRaised: the vines, corners and gems, which Over moves above the content.
	h.groveOwner, h.groveRaised = owner, {}
	local function Tex(name, layer, sublevel, raised)
		local t = kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
		if raised then h.groveRaised[#h.groveRaised + 1] = t end
		return t
	end
	Tex("groveLight", "BACKGROUND", -5):SetBlendMode("ADD")
	Tex("groveFace", "BACKGROUND", -4)
	kit.Out(h.groveFace, -1)
	Tex("groveLightFront", "BACKGROUND", -3):SetBlendMode("ADD")
	UI.LookWear(Tex("groveRim", "BORDER", 0), MEDIA .. "GroveRim", nil, nil, 8)
	kit.Out(h.groveRim, 0)
	for _, side in ipairs(SIDES) do
		Tex("groveVine" .. side, "BORDER", 1, true)
		Tex("groveVineKey" .. side, "BORDER", 2, true)
		Tex("groveVineLight" .. side, "BORDER", 3, true):SetBlendMode("ADD")
	end
	-- Made the first time a corner shows (Fit). A nameplate never needs them.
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

-- Returns which of two drawings (1 or 2) a housing's lush corners use: { top, foot }.
local function Hands(h)
	if not h.groveHands then
		local top, foot = UI.LookSeed(h, "hands")
		h.groveHands = { top < 0.5 and 1 or 2, foot < 0.5 and 1 or 2 }
	end
	return h.groveHands
end

-- Returns a corner's file, its gem's, and whether that's one of the game's gems (not crystals in your color).
local function CornerFiles(h, c, lush)
	local foot = c:sub(1, 1) == "B"
	local where = foot and "Foot" or "Top"
	local side = c:sub(2, 2) == "R" and "R" or "L"
	local hand = Hands(h)[foot and 2 or 1]
	local growth = MEDIA .. "Grove" .. World(h).files .. (lush and "Lush" .. where .. hand or "Sprig" .. where) .. side
	local gem = Gem(h, c)
	return growth, MEDIA .. "GroveGem" .. gem .. where .. side, gem ~= "Key"
end

-- Raises the vines and corners over the content of a window or the minimap, on a frame that ignores the mouse.
-- UI.LookOver returns nil for anything else: there they stay under the portrait, bars and buttons.
local function Over(h)
	if h.groveOver or not h.groveOwner then return end
	local over = UI.LookOver(h, M.OVER)
	if not over then return end
	h.groveOver = over
	for _, t in ipairs(h.groveRaised) do Home(t, over) end
end

-- Whether a piece's sides use the mini border. A mini joined to a full-size piece (a strip docked under the chat)
-- uses the full one, so the two look like one.
local function Small(h)
	if h.mini ~= true then return false end
	if UI.Meet then
		local _, grand = UI.Meet.Reach(h, 0)
		if grand then return false end
	end
	return true
end

-- Sets the art and colors of the vines and rim. Returns Small(h).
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

-- Only once the corners are made (h.groveCornered).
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
	for _, set in ipairs(lines[h.owner] or {}) do set.lay() end
end

-- SetPoint on whole pixels.
local function Hang(t, g, point, at, x, y)
	t:SetPoint(point, g.to, at, UI.Px(x, g.per), UI.Px(y, g.per))
end

-- Anchors a corner's art, D a side with the plate's corner p in from its outer edges, and its gem, s a side.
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
	local u, v = UI.LookSeed(h, "canopy")
	h.groveFace:SetTexCoord(u, u + w / M.FACE, v, v + tall / M.FACE)
	-- The light, below the head and above the foot band. A piece shorter than the art shows the part nearest the edge.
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
	-- `was` keeps what each part was last laid for, so a resize sets only the texcoords.
	local a, b = UI.LookSeed(h, "garland")
	local dressed = h.dressed or 0   -- 0: Fit can run before the first dress
	local was = h.groveLaid
	if not was then
		was = {}
		h.groveLaid = was
	end
	-- Joining a bigger piece, or leaving it, changes which border the sides use.
	local small = Small(h)
	if h.groveSmall ~= nil and small ~= h.groveSmall then
		h.groveSmall = WearSides(h)
		was.bands, was.sides = nil, nil
	end
	local OUT, IN, RUN, J = M.OUT, M.IN, M.VINE, 0
	if small then OUT, IN, J = M.MINI.OUT, M.MINI.IN, M.MINI.JOIN end
	-- The corners' size, which decides where the vines end. For joined pieces, UI.Meet.Reach returns the side of the whole
	-- shape, and `grand`: whether that includes a full-size piece.
	local trim = Option(h, "growth") == "trim"
	local side, grand = min(w, tall), false
	if UI.Meet then side, grand = UI.Meet.Reach(h, side) end
	local D = floor(min(trim and M.TRIM or M.MOST, side * M.SHARE))
	local lush = not trim and D >= M.LUSH_AT
	local grown = D >= M.LEAST
	if mini and not grand then
		D, lush = floor(min(M.MINI.MOST, side * M.SHARE)), false
		grown = D >= M.MINI.LEAST
	end
	local ends = UI.LookEnds(h, grown, J, world.margin[small and 2 or 1])
	local runs, Run = NAMES.side, UI.LookRun
	if was.bands ~= dressed or was.per ~= g.per or was.ends ~= ends.code then
		was.bands, was.per, was.ends, was.sides = dressed, g.per, ends.code, nil
		UI.LookBands(h, g, runs, OUT, IN, ends)
	end
	local across, down = w + 2 * J, tall + 2 * J
	Run(h, runs, "Top", ends, a, across / RUN, across, J)
	Run(h, runs, "Foot", ends, (a + 0.37) % 1, across / RUN, across, J)
	Run(h, runs, "Left", ends, b, down / RUN, down, J)
	Run(h, runs, "Right", ends, (b + 0.53) % 1, down / RUN, down, J)
	local shown = w >= 2 * IN and tall >= 2 * IN
	if was.sides ~= shown then
		was.sides = shown
		for _, side in ipairs(SIDES) do
			for _, name in ipairs(NAMES.side[side]) do h[name]:SetShown(shown) end
		end
	end
	if grown and UI.LookMade(h, "groveCorners") then
		local accent = UI.LookAccent(h)
		DressCorners(h, accent, Lifted(accent, world.glow), Grown(accent, world))
		was.art, was.corners, was.grown = nil, nil, nil
	end
	local owns = h.groveOwn or {}   -- corner -> whether its gem is one of the game's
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
	-- The motes.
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
-- Replaces the accent line with the head's growth, and on a wide line a gem at its middle.
local function Line(owner, line, strip)
	local set = { owner = owner, line = line }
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
	-- sized true: the owner changed size, so only what depends on the width is set, and only for a new width.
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
-- The button edge of each garden.
local KEY_OVER, KEY_GROWN = { lift = 0.3, a = 0.9, rest = 0.3 }, { lift = 0.3 }
local KEYS = {
	Wild = { name = "GroveWild", over = KEY_OVER },
	Woods = { name = "GroveWoods", over = KEY_OVER },
	Flowers = { name = "GroveFlowers", key = KEY_GROWN, over = KEY_OVER },
	Cave = { name = "GroveCave", key = KEY_GROWN, over = KEY_OVER },
}

UI.KEY_MAKES.grove = { edge = { MEDIA .. "GroveKey", 6 }, rim = "white", grain = 0.5, face = function(f) return MEDIA .. "Grove" .. World(f).files .. "Face" end,
	art = function(f) return KEYS[World(f).files] or KEYS.Wild end,
	hover = { color = Lifted(Theme.Accent, 0.5), lift = 0.12, light = 0 } }

-- ------------------------------------------------------------------ the kind
-- CORNER and SIDE list the regions left out where a piece joins another (UI.LookKind's corners and sides).
local EDGE, CORNER = { "groveRim" }, {}
for _, side in ipairs(SIDES) do
	for _, part in ipairs({ "groveVine", "groveVineKey", "groveVineLight" }) do EDGE[#EDGE + 1] = part .. side end
end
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

local function Tone(r, g, b, k, h)
	local tone = World(h).tone
	return Blend(r, g, b, tone[1], tone[2], tone[3], k)
end

UI.LookKind("grove", {
	name = "Grove",
	docks = "ornate",
	divider = { lines = { { 0, "accent", 0.35 } }, fade = 0.5 },
	strength = 72, wells = 100,
	words = "A garden around every piece, with the game's gems growing in it.",
	short = "Garden",
	options = {
		{ key = "garden", label = "Garden", kind = "choice", default = "wild", desc = "The garden around your pieces.",
			choices = { { value = "wild", text = "Wild grove" }, { value = "woods", text = "Deep woods" }, { value = "flowers", text = "Flower garden" },
				{ value = "cave", text = "Gem cave" } } },
		{ key = "gem", label = "Gem", kind = "choice", default = "accent", choices = GEM_CHOICES,
			desc = "The corner gems: crystals in your color, one kind per window, one per corner, or one you pick." },
		{ key = "growth", label = "Growth", kind = "choice", default = "lush", desc = "How much the garden grows at the corners.",
			choices = { { value = "lush", text = "Lush" }, { value = "trim", text = "Trim" } } },
		{ key = "head", label = "Header", kind = "choice", default = "garden", desc = "What grows along the line under a title.",
			choices = { { value = "garden", text = "Match the garden" }, { value = "swag", text = "Hanging vines" }, { value = "orchid", text = "Orchids" },
				{ value = "bough", text = "Mossy bough" }, { value = "deadwood", text = "Fallen sticks" }, { value = "bed", text = "Flower bed" },
				{ value = "moonflower", text = "Still water" }, { value = "ledge", text = "Rock ledge" }, { value = "druse", text = "Crystal crust" } } },
		{ key = "light", label = "Light", kind = "choice", default = "garden", desc = "The light falling through the garden behind your pieces.",
			choices = { { value = "garden", text = "Match the garden" }, { value = "sun", text = "Morning sun" }, { value = "haze", text = "Golden haze" },
				{ value = "dusk", text = "Dusk" }, { value = "mist", text = "Rising mist" }, { value = "evening", text = "Evening glow" },
				{ value = "moon", text = "Moonlight" }, { value = "none", text = "None" } } },
		{ key = "motes", label = "Motes", kind = "switch", default = true, desc = "Fireflies, petals or glints drifting behind your pieces." },
	},
	density = UI.LookDense(0.6, 1.6),
	fill = function(r, g, b, a, h)
		r, g, b = Tone(r, g, b, TONE, h)
		return r, g, b, a
	end,
	-- Kept see-through, and tinted with your color, so it isn't a black band across the light.
	strip = function(r, g, b, a, h)
		r, g, b = Tone(r, g, b, TONE, h)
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
	hug = M.MINI.HUG,
	-- On a piece on screen the vines are under the content (Over), so it only has to clear their solid part. nil: the
	-- border.
	inside = function(h)
		local owner = h and h.owner
		if not owner or h.mini or owner.shyWindow then return nil end
		return M.HEAD_IN
	end,
	-- A header's border: its text and buttons only have to clear the vines' solid part.
	headIn = function(h) return h and h.mini and M.MINI.BORDER or M.HEAD_IN end,
	out = function(h) return h and h.mini and M.MINI.OUT or M.OUT end,
	margin = function(mini, x) return World(x).margin[mini and 2 or 1] end,
	miniArt = function()
		local files = MEDIA .. "Grove" .. World().files .. "Mini"
		return { rim = MEDIA .. "GroveRimMini", rimSlice = M.MINI.RIM, band = M.MINI.OUT + M.MINI.IN, out = M.MINI.OUT,
			run = M.VINE, join = M.MINI.JOIN,
			sides = { Top = files .. "Top", Foot = files .. "Foot", Left = files .. "Left", Right = files .. "Right" } }
	end,
	ring = function(x)
		local world = World(x)
		return UI.LookRingFiles(MEDIA .. "Grove" .. world.files .. "Ring", { key = true, light = true, glow = world.glow })
	end,
	content = M.CLEAR,
	lineUnder = 3,
	text = "shadow",
	face = { "groveLight", "groveFace", "groveLightFront", "groveMote" },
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
	bar = function(x) return World(x).bar end,
	castArt = { file = "Leaves" },
	slot = function(x) return World(x).slot end,
	gilt = 0,   -- the Gem cave's slots stay gold
	ground = function(x) return World(x).ground end,
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
