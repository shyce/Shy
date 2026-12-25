-- The Road look: glass over a night sky, framed by a rail of lit tiles in the accent color. A header is a stretch of the
-- same tiles lying flat, seen in perspective. Nothing here is animated.
--
-- The rail is white art, tinted and added over a dark rim. A tinted texture can only blend between two colors, so along
-- the top and the foot it's cut into segments. With six, the cuts are where a ramp with evenly spaced stops bends.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min

local WHITE = { 1, 1, 1 }
-- Sizes are in units. The rail's are in texels of the rim, like the other `crisp` art (g.texel).
--   GLASS, TONE, TONE_KEY  the glass's color, how far the fill blends to it, and how far a control's fill does
--   SKY, SKY_A       the sky's tile and its alpha
--   OUT, IN          how far the rail's art reaches past the piece's edge, and into it
--   CORNER           a corner's length along each side, from the piece's edge
--   TILE             the rail's tile. It's stretched a little so whole tiles fit between the corners
--   MINI             the rail's scale on mini housings (h.mini: plaques, tooltips, nameplates)
--   SEGMENTS, SEGMENT  the most segments per side, and the least length of one
--   DECK, DECK_A     the length of the header's art, and its alpha
--   LEAST            smaller pieces only get the rim
local M = {
	GLASS = { 0.020, 0.018, 0.046 }, TONE = 0.85, TONE_KEY = 0.6,
	SKY = 256, SKY_A = 0.9,
	RIM_SLICE = 8, MINI_SLICE = 6,
	OUT = 12, IN = 12, CORNER = 12, TILE = 32, MINI = 0.6,
	SEGMENTS = 6, SEGMENT = 44,
	DECK = 512, DECK_A = 0.85, LEAST = 8,
	CORNERS = { "TL", "TR", "BL", "BR" },
	NONE = {},
}
-- Region names by segment, made once so Fit builds no strings.
local TOP, FOOT, DECK = {}, {}, {}
for i = 1, M.SEGMENTS do TOP[i], FOOT[i], DECK[i] = "roadTop" .. i, "roadFoot" .. i, "roadDeck" .. i end
local CORNER = { TL = "roadTL", TR = "roadTR", BL = "roadBL", BR = "roadBR" }
-- Groups for kit.Later: the rail's segments from the second up, and the header's from the first.
local MORE, HEAD = {}, {}
for i = 1, M.SEGMENTS do MORE[i], HEAD[i] = "roadMore" .. i, "roadHead" .. i end

local function Blend(r, g, b, k)
	local c = M.GLASS
	return UI.LookBlend(r, g, b, c[1], c[2], c[3], k)
end

-- The sky fades with the Background setting.
local function Sky()
	return 1, 1, 1, M.SKY_A * UI.LookThrough("road")
end

local function Build(h, kit)
	local owner = kit.owner
	local function Tex(name, layer, sublevel, file, wrapH, wrapV)
		local t = UI.LookWear(kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel)), MEDIA .. file, wrapH, wrapV)
		if layer == "BORDER" or sublevel == -1 then t:SetBlendMode("ADD") end
		return t
	end
	local function Rail(name, file, wrapH, wrapV)
		return Tex(name, "BORDER", 1, file, wrapH, wrapV)
	end
	Tex("roadSky", "BACKGROUND", -5, "RoadSpace", "REPEAT", "REPEAT")
	kit.Out(h.roadSky, -1)
	kit.Reg("roadRim", owner:CreateTexture(nil, "BORDER", nil, 0))
	kit.Out(h.roadRim, 0)
	Rail(TOP[1], "RoadRail", "REPEAT", "CLAMP")
	Rail(FOOT[1], "RoadRail", "REPEAT", "CLAMP")
	Rail("roadLeft", "RoadRailSide", "CLAMP", "REPEAT")
	Rail("roadRight", "RoadRailSide", "CLAMP", "REPEAT")
	for _, c in ipairs(M.CORNERS) do Rail(CORNER[c], "RoadRailCorner") end
	for i = 1, M.SEGMENTS do
		if i > 1 then
			kit.Later(MORE[i], function()
				Rail(TOP[i], "RoadRail", "REPEAT", "CLAMP")
				Rail(FOOT[i], "RoadRail", "REPEAT", "CLAMP")
			end)
		end
		-- Above the header's strip (-2).
		kit.Later(HEAD[i], function() Tex(DECK[i], "BACKGROUND", -1, "RoadDeck") end)
	end
end

local function Dress(h)
	Theme.Tint(h.roadSky, Sky)
	h.roadSky:Show()
	UI.LookWear(h.roadRim, MEDIA .. (h.mini and "RoadRimMini" or "RoadRim"), nil, nil, h.mini and M.MINI_SLICE or M.RIM_SLICE)
	Theme.Tint(h.roadRim, WHITE, 1)
	h.roadRim:Show()
	-- The rail is shown, tinted and laid out by Fit.
end

-- Anchors a texture by offsets from the housing's edges. right, foot: whether its left and its right end, or its top and
-- its bottom, are measured from the right or bottom edge. Neighboring segments get the same number for the end they
-- share, so they neither overlap nor leave a gap.
local function Hang(t, g, x0, right0, y0, foot0, x1, right1, y1, foot1)
	local i = g.inset
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", g.to, (foot0 and "BOTTOM" or "TOP") .. (right0 and "RIGHT" or "LEFT"),
		right0 and -i[3] - x0 or i[1] + x0, foot0 and i[4] + y0 or -i[2] - y0)
	t:SetPoint("BOTTOMRIGHT", g.to, (foot1 and "BOTTOM" or "TOP") .. (right1 and "RIGHT" or "LEFT"),
		right1 and -i[3] - x1 or i[1] + x1, foot1 and i[4] + y1 or -i[2] - y1)
end

local function Shown(h, name, on)
	local t = rawget(h, name)
	if t then t:SetShown(on) end
end

local function Fit(h, g)
	local w, tall, per, head = g.w or 0, g.tall or 0, g.per, g.head or 0
	if h.mini then head = 0 end
	local dressed = h.dressed or 0   -- 0: Fit can run before the first dress
	local was = h.roadLaid
	if not was then
		was = {}
		h.roadLaid = was
	elseif was[1] == w and was[2] == tall and was[3] == per and was[4] == head and was[5] == dressed and was[6] == g.texel then
		return
	end
	was[1], was[2], was[3], was[4], was[5], was[6] = w, tall, per, head, dressed, g.texel
	h.roadRim:SetShown(UI.LookRoom(h, w, tall, 2 * (h.mini and M.MINI_SLICE or M.RIM_SLICE)))
	local u, v = UI.LookSeed(h, "sky")
	h.roadSky:SetTexCoord(u, u + w / M.SKY, v, v + tall / M.SKY)

	local accent = UI.LookAccent(h)
	local k = g.texel * (h.mini and M.MINI or 1)
	local OUT, IN, C, TILE = UI.Px(M.OUT * k, per), M.IN * k, M.CORNER * k, M.TILE * k
	local on = w >= M.LEAST and tall >= M.LEAST
	-- A piece too small for the whole art gets as much of it as fits in half the piece. ix and iy: how far in the rail's
	-- light reaches on the left and right, and on the top and foot. sx, sy: the same as a texcoord.
	local ix, iy = UI.Px(min(IN, w / 2), per), UI.Px(min(IN, tall / 2), per)
	local sx, sy = (OUT + ix) / (OUT + IN), (OUT + iy) / (OUT + IN)

	-- The corners. The file is the top left one, with OUT + C a side.
	for _, c in ipairs(M.CORNERS) do
		local t = h[CORNER[c]]
		local right, foot = c:sub(2, 2) == "R", c:sub(1, 1) == "B"
		Hang(t, g, right and ix or -OUT, right, foot and iy or -OUT, foot, right and -OUT or ix, right, foot and -OUT or iy, foot)
		t:SetTexCoord(right and sx or 0, right and 0 or sx, foot and sy or 0, foot and 0 or sy)
		Theme.Tint(t, accent, 1)
		t:SetShown(on)
	end

	-- The left and right sides.
	local run = tall - 2 * iy
	local up = on and run > 0
	if up then
		local tiles = max(1, floor(run / TILE + 0.5))
		Hang(h.roadLeft, g, -OUT, false, iy, false, ix, false, iy, true)
		h.roadLeft:SetTexCoord(0, sx, 0, tiles)
		Hang(h.roadRight, g, ix, true, iy, false, -OUT, true, iy, true)
		h.roadRight:SetTexCoord(sx, 0, 0, tiles)
		Theme.Tint(h.roadLeft, accent, 1)
		Theme.Tint(h.roadRight, accent, 1)
	end
	h.roadLeft:SetShown(up)
	h.roadRight:SetShown(up)

	-- The top, the foot and the header.
	run = w - 2 * ix
	local across = on and run > 0
	local tiles = 2 * max(1, floor(run / (2 * TILE) + 0.5))
	if run < 1.5 * TILE then tiles = 1 end
	-- On a nameplate, regions can't be measured, so a ramp gives them one color and one segment is enough. A single accent
	-- color would need only one everywhere, but a change of color alone doesn't call Fit again.
	local parts = across and (Theme.Measurable(h[TOP[1]]) and max(1, min(M.SEGMENTS, ceil(w / M.SEGMENT))) or 1) or 0
	local deck = across and head > 2 and parts or 0
	local x0 = ix
	for i = 1, parts do
		if i > 1 then UI.LookMade(h, MORE[i]) end
		local last = i == parts
		local x1 = last and ix or UI.Px(w * i / parts, per)
		local u0, u1 = (x0 - ix) / run * tiles, last and tiles or (x1 - ix) / run * tiles
		local top, foot = h[TOP[i]], h[FOOT[i]]
		Hang(top, g, x0, false, -OUT, false, x1, last, iy, false)
		Hang(foot, g, x0, false, iy, true, x1, last, -OUT, true)
		top:SetTexCoord(u0, u1, 0, sy)
		foot:SetTexCoord(u0, u1, sy, 0)
		Theme.Tint(top, accent, 1)
		Theme.Tint(foot, accent, 1)
		top:Show()
		foot:Show()
		if deck > 0 then
			UI.LookMade(h, HEAD[i])
			local t = h[DECK[i]]
			-- The first and the last one also cover the corners, up to the rim.
			local edge = UI.Px(g.texel, per)
			local d0, d1 = i == 1 and edge or x0, last and edge or x1
			Hang(t, g, d0, false, edge, false, d1, last, UI.Px(head, per), false)
			-- The middle of the file is the middle of the header. Only a header longer than the file stretches it.
			local wide = max(w, M.DECK * k)
			t:SetTexCoord(0.5 + (d0 - w / 2) / wide, 0.5 + ((last and w - edge or x1) - w / 2) / wide, 0, 1)
			Theme.Tint(t, accent, M.DECK_A)
			t:Show()
		end
		x0 = x1
	end
	for i = parts + 1, M.SEGMENTS do
		Shown(h, TOP[i], false)
		Shown(h, FOOT[i], false)
	end
	for i = deck + 1, M.SEGMENTS do Shown(h, DECK[i], false) end
end

-- ------------------------------------------------------------------ buttons
UI.KEY_MAKES.road = { edge = { UI.LookArt.PANE, UI.LookArt.EDGE_SLICE }, rim = "dark", halo = true, haloRest = 0, prime = "halo",
	art = { name = "Road", rim = "white", halo = true, key = { rest = 0.5, lit = 1, add = true }, over = { a = 0.9 } },
	hover = { lift = 0, light = 0, halo = 0.75 } }

-- ------------------------------------------------------------------ the kind
local EDGE, FACE = { "roadRim", "roadLeft", "roadRight" }, { "roadSky" }
for _, c in ipairs(M.CORNERS) do EDGE[#EDGE + 1] = CORNER[c] end
for i = 1, M.SEGMENTS do
	EDGE[#EDGE + 1], EDGE[#EDGE + 2] = TOP[i], FOOT[i]
	FACE[#FACE + 1] = DECK[i]
end
local RING = { key = true, light = true, glow = 0.4, fine = true }

UI.LookKind("road", {
	name = "Glass road",
	docks = "glow",
	words = "Glass over a starry sky, with a rail of lit tiles in your color around it.",
	short = "Lit glass tiles",
	divider = { lines = { { -1, "accent", 0.18 }, { 0, "accent", 0.7 }, { 1, "accent", 0.18 } }, fade = 0.45 },
	edgeRim = { lines = { { 1, 0, true }, { 1, 1, false, tone = { 0, 0, 0, 0.5 } } }, halo = true, glow = 0.75 },
	strength = 65, wells = 100,
	density = UI.LookDense(0.6, 2),
	fill = function(r, g, b, a)
		r, g, b = Blend(r, g, b, M.TONE)
		return r, g, b, a
	end,
	strip = function(_, _, _, a)
		return M.GLASS[1], M.GLASS[2], M.GLASS[3], a, false
	end,
	toneFill = function(r, g, b) return Blend(r, g, b, M.TONE_KEY) end,
	toneBorder = function(r, g, b)
		local ar, ag, ab = Theme.Accent()
		return UI.LookBlend(r, g, b, ar, ag, ab, 0.35)
	end,
	shade = 0.8, keyShade = 0,
	crisp = true, border = 1, inside = 2, inset = 1,
	text = "shadow",
	-- For nameplate pieces without a housing (UI.LookKind's miniArt).
	miniArt = function()
		return { rim = MEDIA .. "RoadRimMini", rimSlice = M.MINI_SLICE, face = { { file = MEDIA .. "RoadSpace", tile = M.SKY, alpha = M.SKY_A } } }
	end,
	ring = function() return UI.LookRingFiles(MEDIA .. "RingRoad", RING) end,
	tail = function() return "Eclipse", { { layer = "Edge", color = M.GLASS } } end,
	face = FACE,
	edge = EDGE,
	-- No `corners` or `sides`: the rail is a closed line, so UI.Meet leaves it whole where two pieces touch.
	bar = "road",
	slot = "tile",
	slotRow = true,
	ground = "tile",
	build = Build,
	dress = Dress,
	fit = Fit,
})
