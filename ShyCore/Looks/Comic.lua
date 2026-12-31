-- The Comic look: hand-inked panels.
--
--   Panel    a black brush line with uneven width, heavier on the right and foot, and a shadow of printed dots.
--   Head     dark, with a brush swipe in your color along its foot. Its title (UI.LookTitle) gets a caption box in
--            your color. Everything else on the head stays on the dark.
--   Foot     chat's typing row is a speech balloon: plain for Say and channels, a burst for a yell, dashed for a
--            whisper, a square caption for an emote. Its outline takes the chat type's color.
--   Buttons  inked, with a thin light outline (the "keyline") that sets them off the dark panel.
--
-- Regions are anchored to the edge they're measured from, so they stay right while a piece changes size.
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend
local floor, max, min = math.floor, math.max, math.min

-- A line is a run that tiles (INK_H across, INK_V down) with a tapered cap (INK_CAP) at each end. The art has one row
-- per weight. TILE is a run's length, BAND its thickness, CAP a cap's length. INK_SEGMENTS are the lengths of the
-- wobbles in the art: each starts and ends on the line's middle, so a run cut to whole segments meets its caps.
local INK_H, INK_V, INK_CAP = MEDIA .. "ComicInkH", MEDIA .. "ComicInkV", MEDIA .. "ComicInkCap"
local TILE, BAND, CAP = 512, 8, 8
local INK_SEGMENTS = { 58, 91, 44, 77, 103, 39, 66, 34 }
local ROWS = 6
-- The art's rows, { top and left, right and foot }, by the Ink option. "detail" is the ink inside a panel.
local WEIGHT = { bold = { panel = { 1, 2 }, detail = { 3, 4 } }, fine = { panel = { 3, 4 }, detail = { 5, 6 } } }
-- Units from the plate's edge to the middle of a panel's line and a detail's. OVER: the least and most a line runs past
-- a corner.
local EDGE, DETAIL_EDGE, OVER = 1.9, 1.2, { 0.5, 3.5 }
-- Dots, drawn one texel per screen pixel: TONE thickens into its bottom right corner, DOTS is even and tiles.
local TONE, TONE_W, TONE_H = MEDIA .. "ComicTone", 200, 120
local DOTS, DOTS_N = MEDIA .. "ComicDots", 48
local SOLID = MEDIA .. "ComicSolid"   -- the panel's shadow with Halftone off
-- PAD_X, PAD_Y: a caption's margin around its title. DROP: the panel shadow's offset, then its alpha solid and dotted.
local PAD_X, PAD_Y, DROP, DROP_SOLID, DROP_DOTS = 6, 2.5, 3, 0.5, 0.85
-- The Halftone option. Light: dots in the panel's shadow. Heavy: also in a caption's shadow and a colored rim's corner.
-- Never over content or behind text, where they make it hard to read.
local HALFTONE = { off = 0, light = 1, heavy = 2 }
-- A caption's shadow: its alpha, then { right, down }. It drops little, since a subtitle may sit just under it.
local CAPTION_DOTS, CAPTION_DROP, RIM_DOTS = 0.9, { 4, 1.5 }, 0.4
-- The brush swipe under a head: SWIPES rows of art, SWIPE_BAND tall, stretched and never tiled. SWIPE_FINE scales its
-- height with fine ink. REACH: the least and most of the head's width it covers.
local SWIPE, SWIPES, SWIPE_BAND, SWIPE_FINE = MEDIA .. "ComicSwipe", 4, 8, 0.7
local REACH = { 0.62, 0.9 }
local NIGHT, DARK_CAPTION, INK = { 0.07, 0.072, 0.09 }, { 0.025, 0.025, 0.03 }, { 0.015, 0.015, 0.022 }
local NIGHT_TONE = 0.8   -- how far a panel's fill blends to NIGHT

-- The balloon's art: a left end, a middle that tiles in whole segments and a right end, each with ink, keyline and
-- inside. B_PAD is the blank margin in B_TALL.
local B_TILE, B_PAD, B_END, B_TALL = 256, 3, 14, 26
local B_SEGMENTS = { 41, 63, 29, 52, 71 }
local TAIL_W, TAIL_H, TAIL_X, TAIL_RISE = 19, 13, 3, 7.5
local BALLOON, PAPER = { 0.11, 0.11, 0.135 }, { 0.94, 0.91, 0.82 }
local KEY_TONE, KEY_A, INSIDE_TONE, INSIDE_A, IDLE = 0.6, 0.9, 0.06, 0.96, 0.35
local KINDS = { yell = "Yell", whisper = "Whisper" }   -- any other voice uses Say's art
local B_LEAST = 8                                      -- no balloon while the foot band is shorter (it's opening)
-- The balloon goes around the text field (UI.LookFoot). In its art, FIELD_MID is the field's middle down from the top,
-- and INNER_L and INNER_R the ink's inner edges in from the ends. PAD: the gap between ink and text.
-- FIELD: chat's typing row, used when the owner gives no field.
local FIELD_MID, INNER_L, INNER_R, PAD = 12.8, 5, 5.5, 4
local FIELD = { left = 11.5, right = 11.5, mid = 10 }

-- h here and below: a housing, or nil for the theme's setting.
local function Option(h, key)
	return UI.LookOption(h, key, "comic")
end

local function Weights(h, which)
	return WEIGHT[Option(h, "ink")][which] or WEIGHT.bold[which]
end

local function Level(h)
	return HALFTONE[Option(h, "halftone")] or 1
end

local function StripAlpha(h)
	return h.solid and 1 or UI.LookAlpha("comic", C.hudStrip[4])
end

-- A position is a distance in from a named edge: x with ex "L" or "R", y with ey "T" or "B".
-- Fwd moves one right or down by d.
local SIDE = { L = "LEFT", R = "RIGHT", T = "TOP", B = "BOTTOM" }
local NEAR = { L = true, T = true }
local function Fwd(v, e, d) return NEAR[e] and v + d or v - d end
local function Corner(g, x, ex, y, ey)
	return SIDE[ey] .. SIDE[ex], NEAR[ex] and g.inset[1] + x or -g.inset[3] - x, NEAR[ey] and -g.inset[2] - y or g.inset[4] + y
end
-- Anchors t by its top left (0) and bottom right (1).
local function Rect(t, g, x0, ex0, y0, ey0, x1, ex1, y1, ey1)
	t:ClearAllPoints()
	local p, x, y = Corner(g, x0, ex0, y0, ey0)
	t:SetPoint("TOPLEFT", g.to, p, x, y)
	p, x, y = Corner(g, x1, ex1, y1, ey1)
	t:SetPoint("BOTTOMRIGHT", g.to, p, x, y)
end
-- Converts a position to one from the left or top, for working out lengths.
local function From(v, e, size) return NEAR[e] and v or size - v end

-- Returns the texcoords of the whole segments nearest `long` units in total. `u` (0 to 1) picks the first.
local function Segments(list, tile, long, u)
	local first = floor(u * #list) % #list + 1
	local start = 0
	for i = 1, first - 1 do start = start + list[i] end
	local got, i = 0, first
	while true do
		local nxt = got + list[(i - 1) % #list + 1]
		if got > 0 and math.abs(nxt - long) > math.abs(got - long) then break end
		got, i = nxt, i + 1
	end
	return start / tile, (start + got) / tile
end
UI.ComicSegments = Segments   -- (tests)

-- Draws a line from a to b at `at`: horizontal with `across`, else vertical. row: the weight's row in the art.
-- n counts the pool regions used so far. shortA, shortB: that end runs only OVER's least past its corner.
local function Stroke(h, g, n, a, ea, b, eb, at, eat, across, row, salt, shortA, shortB)
	local runs, caps = UI.LookPool(h, "comicRun", "ARTWORK", 1), UI.LookPool(h, "comicCap", "ARTWORK", 1)
	local _, v = UI.LookSeed(h, salt)
	local u2, v2 = UI.LookSeed(h, salt .. "+")
	local size = across and g.w or g.tall
	local s0 = Fwd(a, ea, -(OVER[1] + (shortA and 0 or (OVER[2] - OVER[1]) * v)))
	local s1 = Fwd(b, eb, OVER[1] + (shortB and 0 or (OVER[2] - OVER[1]) * v2))
	local long = From(s1, eb, size) - From(s0, ea, size)
	local cap = max(0.5, min(CAP, long / 2))
	local c0, c1 = Fwd(s0, ea, cap), Fwd(s1, eb, -cap)
	local lo, hi = Fwd(at, eat, -BAND / 2), Fwd(at, eat, BAND / 2)
	local v0, v1 = (row - 1) / ROWS, row / ROWS
	local run = runs:Get(n.run + 1)
	local first, last = caps:Get(n.cap + 1), caps:Get(n.cap + 2)
	n.run, n.cap = n.run + 1, n.cap + 2
	local l, r = Segments(INK_SEGMENTS, TILE, max(1, long - 2 * cap), u2)
	UI.LookWear(first, INK_CAP)
	UI.LookWear(last, INK_CAP)
	local c = cap / CAP   -- a short line shows only the inner part of its caps
	if across then
		UI.LookWear(run, INK_H, "REPEAT", "CLAMP")
		run:SetTexCoord(l, r, v0, v1)
		Rect(run, g, c0, ea, lo, eat, c1, eb, hi, eat)
		Rect(first, g, s0, ea, lo, eat, c0, ea, hi, eat)
		first:SetTexCoord(1 - c, 1, v0, v1)
		Rect(last, g, c1, eb, lo, eat, s1, eb, hi, eat)
		last:SetTexCoord(1, 1 - c, v0, v1)
	else
		UI.LookWear(run, INK_V, "CLAMP", "REPEAT")
		run:SetTexCoord(v0, v1, l, r)
		Rect(run, g, lo, eat, c0, ea, hi, eat, c1, eb)
		-- The caps turned upright, their tips outward.
		Rect(first, g, lo, eat, s0, ea, hi, eat, c0, ea)
		first:SetTexCoord(1 - c, v0, 1, v0, 1 - c, v1, 1, v1)
		Rect(last, g, lo, eat, c1, eb, hi, eat, s1, eb)
		last:SetTexCoord(1, v0, 1 - c, v0, 1, v1, 1 - c, v1)
	end
	for _, t in ipairs({ run, first, last }) do t:SetVertexColor(1, 1, 1, 1); t:Show() end
end

-- Inks a rect's four sides, each line's middle `e` units inside it. which: a WEIGHT key. joined: UI.Meet's bits for the
-- corners at a neighbor. The lines stop short there, or they'd stick out over its border.
local function Box(h, g, n, x0, ex0, y0, ey0, x1, ex1, y1, ey1, e, which, salt, joined)
	local w = Weights(h, which)
	local left, top, right, foot = Fwd(x0, ex0, e), Fwd(y0, ey0, e), Fwd(x1, ex1, -e), Fwd(y1, ey1, -e)
	joined = joined or 0
	local tl, tr, bl, br = joined % 2 >= 1, joined % 4 >= 2, joined % 8 >= 4, joined % 16 >= 8
	Stroke(h, g, n, left, ex0, right, ex1, top, ey0, true, w[1], salt .. "t", tl, tr)
	Stroke(h, g, n, top, ey0, foot, ey1, left, ex0, false, w[1], salt .. "l", tl, bl)
	Stroke(h, g, n, left, ex0, right, ex1, foot, ey1, true, w[2], salt .. "b", bl, br)
	Stroke(h, g, n, top, ey0, foot, ey1, right, ex1, false, w[2], salt .. "r", tr, br)
end

-- Lays TONE on whole pixels into a rect's bottom right corner at x, y, cut to `wide` by `tall` units. Returns false and
-- hides t when there's no room or no pixel size.
local function Dots(t, g, x, ex, y, ey, wide, tall)
	local per = g.per
	if not per then t:Hide() return false end
	local w, ht = min(TONE_W, floor(wide * per)), min(TONE_H, floor(tall * per))
	if w < 8 or ht < 8 then t:Hide() return false end
	local p, px, py = Corner(g, floor(x * per + 0.5) / per, ex, floor(y * per + 0.5) / per, ey)
	t:ClearAllPoints()
	t:SetPoint("BOTTOMRIGHT", g.to, p, px, py)
	t:SetSize(w / per, ht / per)
	t:SetTexCoord(1 - w / TONE_W, 1, 1 - ht / TONE_H, 1)
	t:Show()
	return true
end

-- Returns the typing row's voice, color and whether it's idle (UI.LookFoot's info).
local SAY = { 1, 1, 1 }
local function Voice(h)
	local info = h.footInfo
	return info and info.voice or "say", info and info.color or SAY, info and info.idle
end

local function Balloon(h, g)
	local voice, color, idle = Voice(h)
	local foot = g.foot or 0
	local shown = foot >= B_LEAST
	if shown then UI.LookMade(h, "comicBalloon") end
	local B = h.comicBalloon
	if not B then return end
	local emote = voice == "emote"
	for _, list in ipairs({ B.key, B.inside, B.ink, B.tail }) do
		for _, t in ipairs(list) do t:SetShown(shown and not emote) end
	end
	B.box:SetShown(shown and emote)
	B.boxKey:SetShown(shown and emote)
	if not shown then return end
	-- Fades in as the band opens. Idle, only the inside fades.
	local open = min(1, foot / B_TALL)
	local r, gr, b = color[1], color[2], color[3]
	local kr, kg, kb = Blend(PAPER[1], PAPER[2], PAPER[3], r, gr, b, KEY_TONE)
	local ir, ig, ib = Blend(BALLOON[1], BALLOON[2], BALLOON[3], r, gr, b, INSIDE_TONE)
	local inside = INSIDE_A * (idle and IDLE or 1) * open
	local field = h.footInfo and h.footInfo.field or FIELD
	local words = foot - field.mid                               -- the text's middle, up from the plate's foot
	local x0, x1 = field.left - g.inset[1] - PAD - INNER_L, field.right - g.inset[3] - PAD - INNER_R
	local top = words + FIELD_MID                                -- the art's top, up from the plate's foot
	if emote then
		local half = (B_TALL - 2 * B_PAD) / 2
		local cx0, cx1 = field.left - g.inset[1] - PAD - DETAIL_EDGE, field.right - g.inset[3] - PAD - DETAIL_EDGE
		Rect(B.boxKey, g, cx0 - 1.1, "L", words + half + 1.1, "B", cx1 - 1.1, "R", words - half - 1.1, "B")
		B.boxKey:SetColorTexture(kr, kg, kb, KEY_A * open)
		Rect(B.box, g, cx0, "L", words + half, "B", cx1, "R", words - half, "B")
		B.box:SetColorTexture(ir, ig, ib, inside)
		Box(h, g, h.comicN, cx0, "L", words + half, "B", cx1, "R", words - half, "B", DETAIL_EDGE, "detail", "emote")
		return
	end
	local name = "ComicBalloon" .. (KINDS[voice] or "Say")
	local u = UI.LookSeed(h, "balloon")
	local l, rr = Segments(B_SEGMENTS, B_TILE, max(1, g.w - x0 - x1 - 2 * B_END), u)
	for _, part in ipairs({ "key", "inside", "ink" }) do
		local list, suffix = B[part], (part == "key" and "Key") or (part == "inside" and "Fill") or ""
		local left, mid, right = list[1], list[2], list[3]
		UI.LookWear(left, MEDIA .. name .. suffix .. "L")
		UI.LookWear(mid, MEDIA .. name .. suffix .. "M", "REPEAT", "CLAMP")
		UI.LookWear(right, MEDIA .. name .. suffix .. "R")
		Rect(left, g, x0, "L", top, "B", x0 + B_END, "L", top - B_TALL, "B")
		Rect(mid, g, x0 + B_END, "L", top, "B", x1 + B_END, "R", top - B_TALL, "B")
		mid:SetTexCoord(l, rr, 0, 1)
		Rect(right, g, x1 + B_END, "R", top, "B", x1, "R", top - B_TALL, "B")
		for _, t in ipairs(list) do
			if part == "key" then t:SetVertexColor(kr, kg, kb, KEY_A * open)
			elseif part == "inside" then t:SetVertexColor(ir, ig, ib, inside)
			else t:SetVertexColor(1, 1, 1, open) end
		end
	end
	-- The tail, at the top left. Its inside covers the balloon's ink where they join.
	local key, fill, ink = B.tail[1], B.tail[2], B.tail[3]
	UI.LookWear(key, MEDIA .. "ComicTailKey")
	UI.LookWear(fill, MEDIA .. "ComicTailFill")
	UI.LookWear(ink, MEDIA .. (voice == "whisper" and "ComicTailDash" or "ComicTail"))
	for _, t in ipairs(B.tail) do
		Rect(t, g, x0 + TAIL_X, "L", top + TAIL_RISE, "B", x0 + TAIL_X + TAIL_W, "L", top + TAIL_RISE - TAIL_H, "B")
	end
	key:SetVertexColor(kr, kg, kb, KEY_A * open)
	fill:SetVertexColor(ir, ig, ib, inside)
	ink:SetVertexColor(1, 1, 1, open)
end

-- The ink around a placed content (the action bars' buttons), and outside it the colored rim (Bar rim: your color).
local function Rim(h, g)
	local keep = g.content
	local placed = keep and g.head == 0
	local colored = Option(h, "rim") == "color"
	if placed and colored then UI.LookMade(h, "comicRim") end
	local bands, dots = h.comicRims, h.comicRimDots
	if not placed then
		if bands then
			for _, t in ipairs(bands) do t:Hide() end
			dots:Hide()
		end
		return
	end
	local l, t, r, b = keep[1] - 1, keep[2] - 1, keep[3] - 1, keep[4] - 1
	if bands then
		Rect(bands[1], g, 2, "L", 2, "T", 2, "R", t, "T")
		Rect(bands[2], g, 2, "L", b, "B", 2, "R", 2, "B")
		Rect(bands[3], g, 2, "L", t, "T", l, "L", b, "B")
		Rect(bands[4], g, r, "R", t, "T", 2, "R", b, "B")
		for _, band in ipairs(bands) do band:SetShown(colored) end
		if not (colored and Level(h) >= HALFTONE.heavy and Dots(dots, g, 2, "R", 2, "B", g.w - 4, g.tall - 4)) then dots:Hide() end
	end
	Box(h, g, h.comicN, l - DETAIL_EDGE, "L", t - DETAIL_EDGE, "T", r - DETAIL_EDGE, "R", b - DETAIL_EDGE, "B", DETAIL_EDGE, "detail", "content")
end

-- Theme.FaceFor makes your color just light or dark enough for text to read on it. Some, like a warrior's tan, have
-- too little contrast with both white and black.
local function CaptionColor(h)
	if Option(h, "caption") == "dark" then return DARK_CAPTION[1], DARK_CAPTION[2], DARK_CAPTION[3] end
	return Theme.FaceFor(UI.LookAccent(h)())
end

local function DressCaption(h)
	Theme.Paint(h.comicCaption, function()
		local r, g, b = CaptionColor(h)
		return r, g, b, min(1, StripAlpha(h) + 0.15)
	end)
	Theme.Tint(h.comicCaptionDots, function()
		local r, g, b = CaptionColor(h)
		return r, g, b, CAPTION_DOTS
	end)
end
local function DressRim(h)
	local accent = UI.LookAccent(h)
	for _, band in ipairs(h.comicRims) do
		Theme.Paint(band, function()
			local r, g, b = accent()
			return r, g, b, StripAlpha(h)
		end)
	end
	Theme.Tint(h.comicRimDots, function() return INK[1], INK[2], INK[3], RIM_DOTS end)
end

local function Titled(g)
	local fs = g.title
	if not (fs and fs:IsShown()) then return false end
	local text = fs:GetText()
	return text ~= nil and not issecretvalue(text) and text ~= ""
end
-- Returns the text's full width and font size, or nil if it can't be measured. Set the font first (Letter).
local function Width(fs)
	local sw = fs:GetUnboundedStringWidth()
	if not sw or issecretvalue(sw) or sw <= 0 then return end
	local _, size = fs:GetFont()
	if not size or issecretvalue(size) then size = 12 end
	return sw, size
end
-- Text justification -> the caption's anchor point, and which way PAD_X goes.
local JUSTIFY = { LEFT = { "LEFT", -1 }, CENTER = { "CENTER", 0 }, RIGHT = { "RIGHT", 1 } }
-- A caption's ink: a nine slice with its lines CAPTION_IN from its edges.
local CAPTION_INK, CAPTION_IN, CAPTION_SLICE = MEDIA .. "ComicCaption", 4, 8

-- Titles with a caption behind them get a text color readable on it. Only our titles: a game window's title gets its
-- color from UI.TitleInk.
local captioned = setmetatable({}, { __mode = "k" })   -- font string -> the housing with the caption
local function Letter(fs, h)
	Theme.Letter(fs, { ground = function() return CaptionColor(h) end })
end
local function Unletter(fs)
	captioned[fs] = nil
	Theme.Letter(fs, { ground = false })
	Theme.Ink(fs, C.head)
end

-- The brush swipe that replaces the head's accent line.
local function Swipe(h, g)
	local t, head = h.comicRule, g.head or 0
	if head <= 0 then t:Hide() return end
	local u, v = UI.LookSeed(h, "swipe")
	local row = floor(u * SWIPES) % SWIPES
	local half = SWIPE_BAND * (Option(h, "ink") == "fine" and SWIPE_FINE or 1) / 2
	local at = head - UI.LINE / 2
	local short = (1 - (REACH[1] + (REACH[2] - REACH[1]) * v)) * max(0, (g.w or 0) - 2 * EDGE)
	Rect(t, g, EDGE, "L", at - half, "T", EDGE + short, "R", at + half, "T")
	t:SetTexCoord(0, 1, row / SWIPES, (row + 1) / SWIPES)
	t:Show()
end

-- The caption is anchored to the title itself, so it follows wherever the owner puts it. Its size comes from the text,
-- so a new font means a new fit.
local captions = setmetatable({}, { __mode = "k" })   -- housings showing a caption
Shy:On("SHY_FONT", function()
	for h in pairs(captions) do UI.LookFit(h, true) end
end)
local function Caption(h, g)
	local head = g.head or 0
	local ink = h.comicCaptionInk
	local titled = head > 0 and Titled(g)
	local fs, was = g.title, h.comicLettered   -- the title now, and the one last inked
	if was and (was ~= fs or not titled) and captioned[was] == h then Unletter(was) end
	h.comicLettered = nil
	-- Before Width: this can change the font.
	if titled and g.titleOwn then
		captioned[fs] = h
		h.comicLettered = fs
		Letter(fs, h)
	end
	local sw, size
	if titled then sw, size = Width(fs) end
	captions[h] = sw and true or nil
	if sw then UI.LookMade(h, "comicCaption") end
	local cap, dots = rawget(h, "comicCaption"), rawget(h, "comicCaptionDots")
	if sw then
		local w, ht = sw + 2 * PAD_X, size + 2 * PAD_Y
		local at = JUSTIFY[fs:GetJustifyH()] or JUSTIFY.LEFT
		cap:ClearAllPoints()
		cap:SetPoint(at[1], fs, at[1], at[2] * PAD_X, 0)
		cap:SetSize(w, ht)
		cap:Show()
		ink:ClearAllPoints()
		ink:SetPoint("TOPLEFT", cap, "TOPLEFT", -CAPTION_IN, CAPTION_IN)
		ink:SetPoint("BOTTOMRIGHT", cap, "BOTTOMRIGHT", CAPTION_IN, -CAPTION_IN)
		ink:Show()
		if Level(h) >= HALFTONE.heavy and g.per then
			dots:ClearAllPoints()
			dots:SetPoint("TOPLEFT", cap, "TOPLEFT", CAPTION_DROP[1], -CAPTION_DROP[2])
			dots:SetPoint("BOTTOMRIGHT", cap, "BOTTOMRIGHT", CAPTION_DROP[1], -CAPTION_DROP[2])
			dots:SetTexCoord(0, w * g.per / DOTS_N, 0, ht * g.per / DOTS_N)
			dots:Show()
		else
			dots:Hide()
		end
	else
		if cap then
			cap:Hide()
			dots:Hide()
		end
		ink:Hide()
	end
	Swipe(h, g)
end

-- Buttons. The keyline is off-white at rest, and in your color under the mouse and on the primary button. A button with
-- no plate shows it only under the mouse.
local KEY_PLATE, KEY_REACH, KEY_SLICE = MEDIA .. "ComicKeyPlate", 2, 8
local PLATE_TONE, PLATE_REST = 0.2, 0.85   -- at rest: how far the keyline blends to your color, and its alpha
local function KeyBuild(f)
	local plate = f:CreateTexture(nil, "BACKGROUND", nil, -2)
	UI.LookWear(plate, KEY_PLATE, nil, nil, KEY_SLICE)
	plate:SetPoint("TOPLEFT", -KEY_REACH, KEY_REACH)
	plate:SetPoint("BOTTOMRIGHT", KEY_REACH, -KEY_REACH)
	f.comicKey = plate
	return { plate }
end
local function KeyMark(f, lit, _, primary)
	local plate = f.comicKey
	if not plate then return end
	local accent = UI.LookAccent(f)
	local hot = lit or primary
	Theme.Tint(plate, function()
		local r, g, b = accent()
		if hot then return r, g, b, 1 end
		r, g, b = Blend(PAPER[1], PAPER[2], PAPER[3], r, g, b, PLATE_TONE)
		return r, g, b, PLATE_REST
	end)
	plate:SetShown(f.shyPlate ~= false or lit == true)
end
UI.KEY_MAKES.comic = { edge = { MEDIA .. "ComicKey", 6 }, rim = "dark", hover = { color = { 1, 1, 1 }, lift = 0.1, light = 0 },
	art = { name = "Comic", over = { color = { 1, 1, 1 }, a = 0.9, blend = true } },
	build = KeyBuild, mark = KeyMark }

-- Scroll bars (UI.LookKind's scroll): a column of dots over the core's track, and ink around its thumb.
local SCROLL_DOTS, SCROLL_W, SCROLL_INK = 0.55, 4, 1   -- the dots' alpha and width; the ink's thickness
local function ScrollLay(s)
	local area = s.area
	local on = s.on
	s.dots:SetShown(on and s.track:IsShown())
	s.ink:SetShown(on and s.thumb:IsShown())
	if not on then return end
	local _, tall = s.track:GetSize()
	local per = UI.Per(area)
	if issecretvalue(tall) or not (tall and per) then return end
	s.dots:SetTexCoord(0, SCROLL_W * per / DOTS_N, 0, tall * per / DOTS_N)
end
local function Scroll(area, thumb, track, on)
	local s = area.comicScroll
	if not s then
		if not on then return end
		s = { area = area, thumb = thumb, track = track }
		area.comicScroll = s
		s.dots = area:CreateTexture(nil, "BACKGROUND", nil, 1)
		UI.LookWear(s.dots, DOTS, "REPEAT", "REPEAT")
		s.dots:SetPoint("TOPRIGHT", track, "TOPRIGHT")
		s.dots:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT")
		s.dots:SetWidth(SCROLL_W)
		s.ink = area:CreateTexture(nil, "ARTWORK", nil, -1)
		s.ink:SetPoint("TOPLEFT", thumb, "TOPLEFT", -SCROLL_INK, SCROLL_INK)
		s.ink:SetPoint("BOTTOMRIGHT", thumb, "BOTTOMRIGHT", SCROLL_INK, -SCROLL_INK)
		s.ink:SetColorTexture(1, 1, 1, 1)
		local function Follow() ScrollLay(s) end
		for _, method in ipairs({ "Show", "Hide", "SetShown" }) do
			hooksecurefunc(thumb, method, Follow)
			hooksecurefunc(track, method, Follow)
		end
		area:HookScript("OnSizeChanged", Follow)
	end
	s.on = on
	area:ShowSlim(true, not on)
	if on then
		local accent = UI.LookAccent(area)
		Theme.Tint(s.dots, accent, SCROLL_DOTS)
		Theme.Tint(s.ink, INK, 1)
	end
	ScrollLay(s)
end

UI.LookKind("comic", {
	name = "Comic",
	docks = "ornate",
	divider = { lines = { { 0, "dark", 0.95 }, { 1, "dark", 0.95 } }, tall = 0.7, fade = 0.2 },
	strength = 92, wells = 100,
	words = "Hand-inked panels with caption boxes in your color.",
	short = "Inked comic panels",
	caption = true,
	options = {
		{ key = "halftone", label = "Halftone", kind = "choice", default = "light",
			choices = { { value = "off", text = "Off" }, { value = "light", text = "Light" }, { value = "heavy", text = "Heavy" } },
			desc = "How much dot shading your panels show." },
		{ key = "ink", label = "Ink", kind = "choice", default = "bold",
			choices = { { value = "bold", text = "Bold" }, { value = "fine", text = "Fine" } },
			desc = "How heavy the hand-inked outlines are." },
		{ key = "caption", label = "Caption", kind = "choice", default = "color",
			choices = { { value = "color", text = "Your color" }, { value = "dark", text = "Dark" } },
			desc = "The color of the boxes behind titles." },
		{ key = "rim", label = "Bar rim", kind = "choice", default = "dark",
			choices = { { value = "dark", text = "Dark" }, { value = "color", text = "Your color" } },
			desc = "The frame around your action bars." },
	},
	density = UI.LookDense(1, 2),
	fill = function(r, g, b, a)
		r, g, b = Blend(r, g, b, NIGHT[1], NIGHT[2], NIGHT[3], NIGHT_TONE)
		return r, g, b, a
	end,
	-- No strip: the head is the bare panel.
	strip = function(r, g, b) return r, g, b, 0, false end,
	toneFill = function(r, g, b) return Blend(r, g, b, NIGHT[1], NIGHT[2], NIGHT[3], 0.5) end,
	toneBorder = function(r, g, b) return Blend(r, g, b, INK[1], INK[2], INK[3], 0.5) end,
	shade = false,
	inset = 1,
	border = 4,
	ring = function() return UI.LookRingFiles(Shy.MEDIA .. "RingComic", { key = true, fine = true }) end,
	rims = false,
	tail = function(h) return "Comic" .. (Option(h, "ink") == "fine" and "Fine" or "Bold"), { { layer = "Ink", color = { 1, 1, 1 } } } end,
	-- No `face`: this look lays nothing across a housing's face.
	edge = { "comicRun", "comicCap", "comicDropRight", "comicDropFoot", "comicRimTop", "comicRimBottom", "comicRimLeft",
		"comicRimRight", "comicRimDots", "comicCaption", "comicCaptionDots", "comicCaptionInk", "comicCaptionKey", "comicRule",
		"comicCaptionInside", "comicBallooninkL", "comicBallooninkM", "comicBallooninkR", "comicBallooninsideL",
		"comicBallooninsideM", "comicBallooninsideR", "comicBalloonkeyL", "comicBalloonkeyM", "comicBalloonkeyR",
		"comicTailInk", "comicTailFill", "comicTailKey" },
	corners = {},    -- no corner art, but UI.Meet has to find the joined corners for Box
	joins = true,
	ownsFoot = true,
	bar = "inked",
	castArt = { file = "Dots", alpha = 0.5, dark = true, hard = true },
	slot = "inked",
	ground = "ink",
	lineAlpha = 0,   -- Swipe draws the head's line
	scroll = Scroll,
	text = "outline",

	build = function(h, kit)
		local owner = kit.owner
		-- The panel's shadow: one band along the right, one along the foot.
		h.comicDrop = { kit.Reg("comicDropRight", owner:CreateTexture(nil, "BACKGROUND", nil, -7)),
			kit.Reg("comicDropFoot", owner:CreateTexture(nil, "BACKGROUND", nil, -7)) }
		-- Later: made the first time they're needed (UI.LookMade).
		kit.Later("comicCaption", function()
			kit.Reg("comicCaption", owner:CreateTexture(nil, "BORDER", nil, 1))
			UI.LookWear(kit.Reg("comicCaptionDots", owner:CreateTexture(nil, "BORDER", nil, 0)), DOTS, "REPEAT", "REPEAT")
			DressCaption(h)
		end)
		-- comicCaptionInk isn't left for later: it shares a sublevel with the panel's ink, so its order counts.
		UI.LookWear(kit.Reg("comicRule", owner:CreateTexture(nil, "BORDER", nil, -1)), SWIPE)
		UI.LookWear(kit.Reg("comicCaptionInk", owner:CreateTexture(nil, "ARTWORK", nil, 1)), CAPTION_INK, nil, nil, CAPTION_SLICE)
		kit.Later("comicRim", function()
			h.comicRims = {}
			for i, side in ipairs({ "Top", "Bottom", "Left", "Right" }) do
				h.comicRims[i] = kit.Reg("comicRim" .. side, owner:CreateTexture(nil, "BORDER", nil, 0))
				h.comicRims[i]:SetColorTexture(1, 1, 1, 1)
			end
			h.comicRimDots = kit.Reg("comicRimDots", owner:CreateTexture(nil, "BORDER", nil, 2))
			UI.LookWear(h.comicRimDots, TONE)
			DressRim(h)
		end)
		kit.Later("comicBalloon", function()
			local B = { key = {}, inside = {}, ink = {}, tail = {} }
			for i, part in ipairs({ "key", "inside", "ink" }) do
				for j, end_ in ipairs({ "L", "M", "R" }) do
					B[part][j] = kit.Reg("comicBalloon" .. part .. end_, owner:CreateTexture(nil, "ARTWORK", nil, 2 + i))
				end
			end
			for i, part in ipairs({ "Key", "Fill", "Ink" }) do
				B.tail[i] = kit.Reg("comicTail" .. part, owner:CreateTexture(nil, "ARTWORK", nil, i == 1 and 2 or 4 + i))
			end
			-- An emote's caption. Its ink is drawn over it by Box, at ARTWORK 1.
			B.boxKey = kit.Reg("comicCaptionKey", owner:CreateTexture(nil, "ARTWORK", nil, -1))
			B.box = kit.Reg("comicCaptionInside", owner:CreateTexture(nil, "ARTWORK", nil, 0))
			h.comicBalloon = B
		end)
	end,

	dress = function(h)
		local accent = UI.LookAccent(h)
		for _, t in ipairs(h.comicDrop) do
			Theme.Tint(t, function() return INK[1], INK[2], INK[3], (Level(h) > 0 and DROP_DOTS or DROP_SOLID) * UI.LookThrough("comic") end)
		end
		if rawget(h, "comicCaption") then DressCaption(h) end
		Theme.Tint(h.comicRule, accent, 1)
		Theme.Tint(h.comicCaptionInk, INK, 1)
		if h.comicRims then DressRim(h) end
	end,

	fit = function(h, g)
		local n = { run = 0, cap = 0 }
		h.comicN = n
		-- The panel's shadow. None on a window (h.solid), whose housing may be drawn over its content.
		local right, below = h.comicDrop[1], h.comicDrop[2]
		Rect(right, g, 0, "R", DROP, "T", -DROP, "R", -DROP, "B")
		Rect(below, g, DROP, "L", 0, "B", 0, "R", -DROP, "B")
		local dotted = Level(h) > 0 and g.per ~= nil
		for i, t in ipairs(h.comicDrop) do
			if dotted then
				local across = i == 2
				local long = (across and g.w or g.tall) * g.per / DOTS_N
				local thick = DROP * g.per / DOTS_N
				UI.LookWear(t, DOTS, "REPEAT", "REPEAT")
				t:SetTexCoord(0, across and long or thick, 0, across and thick or long)
			else
				UI.LookWear(t, SOLID)
				t:SetTexCoord(0, 1, 0, 1)
			end
			t:SetShown(not h.solid)
		end
		Caption(h, g)
		Rim(h, g)
		Balloon(h, g)
		-- Last, so the panel's ink is over the rest.
		Box(h, g, n, 0, "L", 0, "T", 0, "R", 0, "B", EDGE, "panel", "panel", UI.Meet and UI.Meet.Joined(h))
		UI.LookPool(h, "comicRun"):Done(n.run)
		UI.LookPool(h, "comicCap"):Done(n.cap)
	end,

	-- The core calls this for each of its titles. Only those with a caption need different ink.
	title = function(fs, on)
		if not on then
			if captioned[fs] then Theme.Letter(fs, { ground = false }) end
			captioned[fs] = nil
			return
		end
		local h = captioned[fs]
		if h then Letter(fs, h) end
	end,
	titleInk = function() return Theme.OnColor(CaptionColor()) end,
})
