-- Shy.Maps: draws lines, marks and pins on the world map and the minimap, for every addon.
--
-- A "pen" draws on one map. Its positions are in the units of the frame it draws on: from the top left with y down on
-- the world map's canvas, from the middle with y up on the minimap. Thicknesses are in pen.unit, one screen pixel in
-- those units, so a line looks the same at any zoom.
--
-- Draw everything a pen shows between Begin and Finish, each time something changes. Its textures are reused, and
-- Finish hides the ones left over. Drawing is slow, but a finished pen costs nothing.
--
-- "Level" or `depth`: 0 is on the ground, -1 under it (a cave, a building), 1 above it. Values in between fade.
--
-- Lines
--   Shy.Maps.Pen(owner, point, anchor, down, over) -> pen
--        owner: the frame to draw on. point, anchor: where positions are measured from. down: y goes down.
--        over: draw on top of other pens on the same frame.
--     pen.mask     a mask for its textures. Set it before drawing (see RimMask).
--     pen.quiet    Segment draws no halo
--     pen.link     a second pen for the piece from you to a trail you've left (see Start)
--     pen.far      how long that piece can be, in pen units
--     pen.arrow    { x, y, scale }: the trail starts at the minimap's player arrow (see Maps.ARROW)
--     pen.yield    called after each stroke, so a coroutine can draw over several frames
--   Shy.Maps.Begin(pen, unit), Shy.Maps.Finish(pen)
--   Shy.Maps.Segment(pen, ax, ay, bx, by, thick, alpha, color, depth, look, glow, halo)   one straight line
--   Shy.Maps.Ribbon(pen, xs, ys, count, color, look)      a line through points: a trail that gets thinner toward its
--        end, or with `look` a journey's even line (Maps.JOURNEY). color: nil for the trail's. Changes xs and ys.
--        xs.depth[i]: point i's level. xs.fall[i], xs.water[i]: how much of the stretch that ends at point i is a slow
--        fall or on water, 0 to 1. All optional.
--   Shy.Maps.Start(pen, x, y, head, toward) -> stray      hides the part of a ribbon behind you, without redrawing it.
--        Returns how far you are from it (see "Start").
--   Shy.Maps.Link(pen, ax, ay, bx, by, color, from, to, depth)   one straight piece that looks like a trail's
--   Shy.Maps.Tag(pen, tag)                                marks the strokes drawn after it, for Hit (nil: no mark)
--   Shy.Maps.Hit(pen, x, y, reach) -> tag                 the tag of the closest visible stroke within `reach`, or nil.
--        This is how to find the line under the mouse.
--   Shy.Maps.TrailColor() -> r, g, b                      the trail's color: the accent, unless SetTrail changed it
--   Shy.Maps.LIGHT                                        the color of a Segment without one, a pale blue
--   Shy.Maps.Trim(xs, ys, count, head, tail) -> count     cuts `head` off a line's start and `tail` off its end.
--        Changes xs and ys. 0 if nothing is left.
--   Shy.Maps.Smooth(flat, bend) -> line                   a curve through world points (see below)
--   Shy.Maps.Nearest(line, north, west, from, to) -> i, yards   the closest point of a line
--   Shy.Maps.TRAIL, CASE, JOURNEY, DEPTH, BELOW, AIR      how lines look
--
-- The minimap
--   Shy.Maps.Mini(view) -> view                           what the minimap shows now, or nil if unknown. Reuses `view`:
--        reach (yards to its edge), radius (units), continent, north, west (you), sin, cos, facing (its rotation), square
--   Shy.Maps.OnMini(view, north, west) -> x, y            a place on the minimap: 0, 0 is the middle, 1 the edge
--   Shy.Maps.Within(ax, ay, bx, by, square, edge) -> x1, y1, x2, y2, cut   the part of a line that's on the minimap, or
--        nil. In OnMini's coordinates. edge: Maps.EDGE (where pins stop, the default) or Maps.RIM. cut: the far end was
--        outside.
--   Shy.Maps.RimMask(mask, radius, square, crisp)         shapes a mask to the minimap, with a soft edge or a crisp one
--   Shy.Maps.ArrowReach(arrow, ux, uy) -> units           from the player arrow's middle to its outline
--
-- The world map (see "The world map" for more)
--   Shy.Maps.MapLayer(above) -> frame                     a frame on the map's canvas, `above` levels over the game's
--        quest pins
--   Shy.Maps.LineLayer(above) -> frame                    the same, for lines: over the land, under every pin
--   Shy.Maps.Open(map) -> opened                          opens ShyMaps' map if it's in use, or else the game's, which
--        can't be opened in combat
--   Shy.Maps.Hush(who, on)                                hides every layer while anyone asks for it. `who` is any key.
--   Shy.Maps.MapScale() -> unit, grow                     the unit for a pen on the canvas, and how much bigger pins
--        are at this zoom (1 to 1 + GROW). nil if unknown.
--   Shy.Maps.OnMap(fn)                                    fn(why) when the map opens or changes (see below)
--   Shy.Maps.OnPan(fn)                                    fn() for each step of a pan. Keep it cheap.
--   Shy.Maps.Seen(margin) -> left, right, top, bottom     the part of the map in view, 0 to 1, plus `margin` times its
--        size on every side. nil if no map is open.
--   Shy.Maps.Lead, Shy.Maps.Led                           where you're being guided (see "Guidance")
--   Shy.Maps.ToMap(map, continent, north, west) -> x, y   a place on a map, 0 to 1 (outside that if it's off the map)
--   Shy.Maps.LineToMap(map, continent, norths, wests, count, xs, ys, bare)   the same for a whole line (see below)
--   Shy.Maps.You(map, seen) -> x, y                       your place on a map, even outside 0 to 1. nil if the map
--        isn't part of the world you're in. seen: nil too if you're too far off the map to be in view.
--
-- Marks and pins
--   Shy.Maps.Mark(parent, size) -> mark                   a round mark with a sign (see "Marks")
--   Shy.Maps.Body(parent, size) -> body                   the skull where your body is (see "Your body")
--   Shy.Maps.Clear(far, touch) -> alpha                   fades a mark as your arrow gets close to it
--   Shy.Maps.MARKER                                       pin sizes, the same as the game's (see "Pin sizes")

local UI = Shy.UI

local Maps = {}
Shy.Maps = Maps

local AREA = Shy.MEDIA .. "Area"
-- The Stroke texture holds one cross-section ("band") for each of `count` widths, from `from` to `to` screen pixels.
-- Each has an edge that fades over one pixel. A stroke uses the band for its width on screen, so its edge is sharp at any
-- size. `texels` is a band's width in the texture, `wide` the texture's.
local BAND = { count = 32, from = 2.5, to = 48, texels = 4, wide = 128 }
BAND.step = math.log(BAND.to / BAND.from) / (BAND.count - 1)
local STROKE = Shy.MEDIA .. "Stroke"
local PAD = 2         -- screen pixels a stroke's texture is wider than the stroke, for the fade
local CRISP = 0.75    -- a stroke is drawn this share of the `thick` it's given
local HALO, HALO_ALPHA = 9, 0.22   -- extra width of the halo round a stroke, and its alpha
-- The shadow under a stroke: extra width and alpha. It fades faster than the color, so a faint line doesn't look like a
-- dark band.
local SHADE, SHADE_ALPHA = 4.5, 0.5
local function Shade(alpha)
	return SHADE_ALPHA * alpha * alpha
end
-- Shares of the minimap's radius: where pins stop, and where lines are cut.
Maps.EDGE = 0.86
Maps.RIM = 0.98
Maps.OVER = 0.85             -- scale of what's laid over the map's window (Maps.Over)
-- A trail. In pen.unit:
--   wide, fine    thickness at the start and the end
--   piece         how long a piece may be
--   least         points closer together than this are dropped
--   bend          points this close to the line without them are dropped
-- fade is the alpha at the end. steps and even limit the number of pieces, so zooming in doesn't add more: `steps` for
-- a stretch where the level, fall or water changes, `even` for the whole ribbon everywhere else.
Maps.TRAIL = { wide = 5.4, fine = 3, piece = 9, least = 3, fade = 0.92, steps = 32, even = 8, bend = 0.25 }
-- A ribbon's "case": the dark edge and shadow that keep it readable on any ground.
--   edge, least    the dark edge's width on each side, and its minimum in screen pixels
--   ink, alpha     its color
--   core           the colored part's minimum width in screen pixels
--   gleam          the pale stripe down the middle, as a share of the width. Only on wide lines, because on thin ones
--                  it looks like two lines: it fades in between `none` and `full` screen pixels, up to alpha `shine`.
--   light          how much paler than the line it is, 0 to 1
--   spread, shadow the shadow's extra width and alpha
Maps.CASE = { edge = 1.2, least = 1.25, ink = { 0.02, 0.02, 0.03 }, alpha = 0.95, core = 1.5,
	gleam = 0.34, light = 0.6, shine = 0.6, full = 7, none = 4.5, spread = 4, shadow = 0.4 }
-- The `look` of a journey (a flight, a boat: Shy.Maps.Trip). The same width all the way and no gleam, so it doesn't
-- look like a trail you walk.
Maps.JOURNEY = { wide = 4.6 }
-- A line above the ground: how much is added to its halo's alpha, its shadow's alpha and width, and the line's width.
-- edge: for a line to a place off the world map, how close to the map's edge it stops, as a share of the map.
Maps.DEPTH = { overHalo = 0.45, shade = 0.7, shadow = 1.5, wide = 0.2, edge = 0.004 }
-- A line under the ground: the dark edge fades to `edge` of its alpha, the shadow becomes a glow in the line's color
-- (alpha `glow`, `spread` wider), the line turns `pale` of the way to white and `thin` of its width.
Maps.BELOW = { edge = 0.25, glow = 0.42, spread = 7, pale = 0.28, thin = 0.86 }
-- A slow fall or water (Ribbon's xs.fall and xs.water): its color moves `share` of the way to `color`, and its width is
-- multiplied by `thin`.
Maps.AIR = { fall = { color = { 0.84, 0.94, 1.00 }, share = 0.85, thin = 0.6 }, water = { color = { 0.40, 0.86, 0.92 }, share = 0.55, thin = 1.12 } }

-- Guidance
--
-- Whatever guides you says where to, so a map centered on you can show more of what's ahead.
--   Shy.Maps.Lead(who, continent, north, west [, line, first, last])
--        who: any key. If several guide you, the one that started last counts.
--        line: { north = {}, west = {}, n }, for a flight or a boat. first: its next point ahead of you. last: its end.
--        Without a line, the way is the trail to the place (Shy.Way.Trailed), or straight.
--        No continent: `who` is done.
--   Shy.Maps.Led() -> continent, north, west, line, first, last     nil if nothing guides you
local leads, leading, began = {}, nil, 0
function Maps.Lead(who, continent, north, west, line, first, last)
	local lead = leads[who]
	if not (continent and north and west) then
		if not (lead and lead.continent) then return end
		lead.continent, lead.line = nil, nil
		if leading == lead then
			leading = nil
			for _, other in pairs(leads) do
				if other.continent and (not leading or other.since > leading.since) then leading = other end
			end
		end
		return
	end
	if not lead then
		lead = {}
		leads[who] = lead
	end
	if not lead.continent then
		began = began + 1
		lead.since, leading = began, lead
	end
	lead.continent, lead.north, lead.west, lead.line, lead.first, lead.last = continent, north, west, line, first, last
end

function Maps.Led()
	local lead = leading
	if not lead then return nil end
	return lead.continent, lead.north, lead.west, lead.line, lead.first, lead.last
end

-- Lines are redrawn many times a second, mostly unchanged. So each region remembers what it was last given (.up,
-- .alpha, .r, .g, .b, .a), and only changes are sent to the game. Nothing outside this file may show, hide or color them.
--
-- The game can lose a region's color and alpha when it's shown again or moved (a shadow came back solid black). So both
-- are set again then.
local function Up(region)
	if not region.up then
		region.up = true
		region:Show()
		-- Makes the next Tint, Color and Alpha set them.
		region.r, region.alpha = nil, nil
	end
end

-- After a move (Fit).
local function Again(region)
	if region.r ~= nil then region:SetVertexColor(region.r, region.g, region.b, region.a) end
	if region.alpha ~= nil then region:SetAlpha(region.alpha) end
end

local function Down(region)
	if region.up ~= false then
		region.up = false
		region:Hide()
	end
end

local function Alpha(region, alpha)
	if region.alpha ~= alpha then
		region.alpha = alpha
		region:SetAlpha(alpha)
	end
end

-- color: { r, g, b, a }, or a function that returns them, like Theme.Accent. UI.Tint makes that follow the theme.
local function Tint(region, color, alpha)
	local r, g, b, a
	if type(color) == "function" then
		r, g, b, a = color()
	else
		r, g, b, a = color[1], color[2], color[3], color[4]
	end
	a = alpha or a or 1
	if region.r ~= r or region.g ~= g or region.b ~= b or region.a ~= a then
		region.r, region.g, region.b, region.a = r, g, b, a
		UI.Tint(region, color, alpha)
	end
end

-- For colors that don't follow the theme.
local function Color(region, r, g, b, a)
	if region.r ~= r or region.g ~= g or region.b ~= b or region.a ~= a then
		region.r, region.g, region.b, region.a = r, g, b, a
		region:SetVertexColor(r, g, b, a)
	end
end

-- Pens

function Maps.Pen(owner, point, anchor, down, over)
	return { owner = owner, point = point, anchor = anchor, down = down, unit = 1, px = 1, pad = PAD, lines = { used = 0 }, sub = over and 3 or 0 }
end

-- pen.px: screen pixels per pen unit. pen.pad: PAD in pen units.
local function Pixels(pen)
	local per = UI.Per(pen.owner)
	if per then
		pen.px = per
		pen.pad = PAD / pen.px
	end
end

local Settle
local Whole
local Unlink

function Maps.Begin(pen, unit)
	Settle(pen)
	Whole(pen)
	if pen.link then Unlink(pen) end
	Pixels(pen)
	pen.unit, pen.lines.used, pen.path, pen.trail, pen.tag = unit, 0, nil, nil, nil
	if pen.traced then pen.traced.n = 0 end
end

-- pen.traced lists the tagged strokes: their ends, half their width, and the `set` (the textures) of each.
function Maps.Tag(pen, tag)
	pen.tag = tag
	if tag ~= nil and not pen.traced then pen.traced = { n = 0, ax = {}, ay = {}, bx = {}, by = {}, half = {}, tag = {}, set = {} } end
end

local function Trace(pen, set, ax, ay, bx, by, half)
	local t = pen.traced
	local n = t.n + 1
	t.n, t.ax[n], t.ay[n], t.bx[n], t.by[n], t.half[n], t.tag[n], t.set[n] = n, ax, ay, bx, by, half, pen.tag, set
end

function Maps.Hit(pen, x, y, reach)
	local t = pen.traced
	if not t then return nil end
	local best, tag = reach, nil
	for i = 1, t.n do
		local ax, ay = t.ax[i], t.ay[i]
		local dx, dy = t.bx[i] - ax, t.by[i] - ay
		local span = dx * dx + dy * dy
		local along = span > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / span)) or 0
		local off = math.sqrt((x - ax - dx * along) ^ 2 + (y - ay - dy * along) ^ 2) - t.half[i]
		if off <= best and not t.set[i][1].corner[30] then best, tag = off, t.tag[i] end
	end
	return tag
end

function Maps.Finish(pen)
	Settle(pen)
	local pool = pen.lines
	for i = pool.used + 1, pool.shown or #pool do
		local set = pool[i]
		for j = 1, #set do Down(set[j]) end
		if pen.yield then pen.yield() end
	end
	pool.shown = pool.used
end

local function Lighter(color, by)
	return { color[1] + (1 - color[1]) * by, color[2] + (1 - color[2]) * by, color[3] + (1 - color[3]) * by }
end

Maps.LIGHT = { 0.62, 0.78, 1.00 }

local Theme = Shy.Theme
local function Toward(r, g, b, by)
	return r + (1 - r) * by, g + (1 - g) * by, b + (1 - b) * by
end
-- Maps.SetTrail({ r, g, b }): changes the trail's color, like while you follow a quest chain. nil goes back to the
-- accent. It shows the next time the trail is drawn.
local trailOwn
function Maps.SetTrail(color)
	trailOwn = color
end
function Maps.TrailColor()
	if trailOwn then return trailOwn[1], trailOwn[2], trailOwn[3] end
	return Theme.Accent()
end
local function TrailGleam()
	local r, g, b = Maps.TrailColor()
	return Toward(r, g, b, Maps.CASE.light)
end

-- A color moved `by` (0 to 1) toward white. A function gives a function, so it still follows the theme.
local function Pale(color, by)
	if type(color) == "function" then
		return function()
			local r, g, b = color()
			return Toward(r, g, b, by)
		end
	end
	return Lighter(color, by)
end

-- Regions snap to whole pixels by default, which makes a slanted line jagged and a moving one shimmer.
local function Unsnapped(region)
	region:SetSnapToPixelGrid(false)
	region:SetTexelSnappingBias(0)
	return region
end

-- Gives a texture the sharp Stroke art. Band picks the part for its width.
local function Crisp(texture)
	texture:SetTexture(STROKE, "CLAMP", "CLAMP")
	texture.crisp, texture.band = true, nil
	return texture
end

-- A stroke's texture width in pen units: the stroke's width (.wide), plus room for a sharp one's fade.
local function Span(pen, texture)
	if texture.crisp then return texture.wide + (pen.pad or PAD) end
	return texture.wide
end

-- The same at the end of its piece, which can be narrower (Taper).
local function SpanEnd(pen, set, texture)
	local far = set[1].corner[29] and texture.far
	if not far then return Span(pen, texture) end
	return texture.crisp and far + (pen.pad or PAD) or far
end

-- span: the texture's width, from Span.
local function Band(pen, texture, span)
	local k = math.floor(math.log(math.max(span * (pen.px or 1), BAND.from) / BAND.from) / BAND.step + 1.5)
	if k > BAND.count then k = BAND.count end
	if texture.band ~= k then
		texture.band = k
		local u = (k - 0.5) * BAND.texels / BAND.wide
		texture:SetTexCoord(u, u, 0, 1)
	end
end

-- Makes a piece's second stroke the dark edge of a ribbon (case), or a soft shadow.
local function Under(line, case)
	local c = line.corner
	if c[26] == case then return end
	c[26] = case
	if case then
		Crisp(line)
	else
		line.crisp = nil
		line:SetTexture(AREA)
		line:SetTexCoord(0.49, 0.51, 0, 1)
	end
end

-- Pieces and strokes
--
-- A line is made of straight pieces. A piece (`set`) is three or four strokes on top of each other: [1] halo or shadow,
-- [2] shadow or dark edge, [3] the color, [4] the gleam. Each stroke is a texture whose four corners are moved with
-- SetVertexOffset. Where a piece starts at the end of the last one, the two share their corners, so a see-through line
-- has no seams or gaps.
--
-- A shared corner sticks out at most MITER half-widths, which cuts the point off a sharp turn.
local MITER = 3

-- texture.corner:
--   1-4, 5-8   the corners at its start and end: left x, y, right x, y
--   9-12       the start's corners before Start moved them
--   13-25      what Fit last set
--   26         what Under last set
-- and on a piece's first stroke, for the whole piece (here so `set` stays at 8 hash keys):
--   27         pen.turn when it was drawn, or false
--   28         its start needs placing when it's shown again (Loose)
--   29         it gets narrower toward its end (Taper)
--   30         hidden by Start (Cut)
local function Piece(pen, sub)
	local texture = Unsnapped(pen.owner:CreateTexture(nil, "ARTWORK", nil, sub))
	texture.corner = {
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, false,
		0, false, false, false, false,
	}
	if pen.mask then texture:AddMaskTexture(pen.mask) end
	return texture
end

-- Sets two corners, `h` to each side of (x, y) along (nx, ny). from: 1 for the start, 5 for the end. y is up here.
local function Ends(corner, from, x, y, nx, ny, h)
	corner[from], corner[from + 1], corner[from + 2], corner[from + 3] = x + nx * h, y + ny * h, x - nx * h, y - ny * h
end

-- Places a stroke's texture on its corners. The game hides a region by its rect, not by its moved corners, so the rect
-- holds all four corners and is at least a pixel wide and high. A smaller one can hide a stroke that's on screen.
local function Fit(pen, texture)
	local c = texture.corner
	local left, right = math.min(c[1], c[3], c[5], c[7]), math.max(c[1], c[3], c[5], c[7])
	local bottom, top = math.min(c[2], c[4], c[6], c[8]), math.max(c[2], c[4], c[6], c[8])
	local least = pen.unit
	if right - left < least then
		local middle = (left + right) / 2
		left, right = middle - least / 2, middle + least / 2
	end
	if top - bottom < least then
		local middle = (bottom + top) / 2
		bottom, top = middle - least / 2, middle + least / 2
	end
	if c[13] == left and c[14] == right and c[15] == bottom and c[16] == top and c[17] == c[1] and c[18] == c[2] and c[19] == c[3]
		and c[20] == c[4] and c[21] == c[5] and c[22] == c[6] and c[23] == c[7] and c[24] == c[8] and c[25] == pen.anchor then
		return
	end
	c[13], c[14], c[15], c[16], c[17], c[18], c[19], c[20], c[21], c[22], c[23], c[24], c[25] = left, right, bottom, top, c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], pen.anchor
	texture:SetSize(right - left, top - bottom)
	texture:SetPoint("CENTER", pen.anchor, pen.point, (left + right) / 2, (bottom + top) / 2)
	texture:SetVertexOffset(UPPER_LEFT_VERTEX, c[1] - left, c[2] - top)
	texture:SetVertexOffset(LOWER_LEFT_VERTEX, c[3] - left, c[4] - bottom)
	texture:SetVertexOffset(UPPER_RIGHT_VERTEX, c[5] - right, c[6] - top)
	texture:SetVertexOffset(LOWER_RIGHT_VERTEX, c[7] - right, c[8] - bottom)
	Again(texture)
end

-- Places the last piece. That waits until the next one is drawn or the pen is finished, because the next can move its
-- end. Hidden strokes are skipped.
Settle = function(pen)
	local set = pen.pending
	if not set then return end
	pen.pending = nil
	for i = 1, set.count do
		if set[i].up ~= false then
			Fit(pen, set[i])
			if pen.yield then pen.yield() end
		end
	end
end

-- Works out the corners of a piece's first `count` strokes, from a to b, and joins it to the last piece if it starts
-- where that one ended.
local function Lay(pen, set, ax, ay, bx, by, count)
	local sign = pen.down and -1 or 1
	ay, by = ay * sign, by * sign
	local dx, dy = bx - ax, by - ay
	local length = math.sqrt(dx * dx + dy * dy)
	local nx, ny = 0, 1
	if length > 0 then nx, ny = -dy / length, dx / length end
	local pool = pen.lines
	local before = pool.used > 1 and pool[pool.used - 1]
	local mx, my, cos, sin, reach
	if before and before.length > 0 and length > 0 and math.abs(before.bx - ax) + math.abs(before.by - ay) <= pen.unit * 0.01 then
		mx, my = before.nx + nx, before.ny + ny
		local m = math.sqrt(mx * mx + my * my)
		if m > 0.01 then
			mx, my = mx / m, my / m
			cos = mx * nx + my * ny
			sin = math.sqrt(math.max(0, 1 - cos * cos))
			-- How far along the shared corner may go: half the shorter piece, or it would fold over itself. pen.turn is the
			-- length to use for a long piece that replaces several short ones.
			reach = math.min(before[1].corner[27] or before.length, pen.turn or length) / 2
		else
			-- It turns straight back, so they share nothing.
			mx = nil
		end
	end
	local tapered = set[1].corner[29]
	for i = 1, count do
		local texture = set[i]
		if texture.up ~= false then
			local corner = texture.corner
			local span = Span(pen, texture)
			if texture.crisp then Band(pen, texture, span) end
			Ends(corner, 5, bx, by, nx, ny, (tapered and SpanEnd(pen, set, texture) or span) / 2)
			local prior = mx and i <= before.count and before[i]
			if prior and prior.up == false then prior = nil end
			local h, s
			if prior then
				h = (SpanEnd(pen, before, prior) + span) / 4
				s = math.min(MITER, 1 / cos)
				if h * s * sin > reach then s = reach / (h * sin) end
				-- Too short for this turn: a shared corner would make the line thinner here.
				if s < 1 then prior = nil end
			end
			if prior then
				Ends(corner, 1, ax, ay, mx, my, h * s)
				Ends(prior.corner, 5, ax, ay, mx, my, h * s)
			else
				Ends(corner, 1, ax, ay, nx, ny, span / 2)
			end
		end
	end
	Settle(pen)
	pen.pending = set
	set.ax, set.ay, set.bx, set.by, set.nx, set.ny, set.length, set.count = ax, ay, bx, by, nx, ny, length, count
	local s1 = set[1].corner
	s1[27], s1[28] = pen.turn or false, false
end

-- Creates and shows an extra stroke, on top of the others.
local function Over(pen, set, i)
	if not set[i] then set[i] = Crisp(Piece(pen, pen.sub + i - 1)) end
	-- Before Alpha and any color, because Up clears both.
	Up(set[i])
	Alpha(set[i], 1)
	return set[i]
end

local function RGB(color)
	if type(color) == "function" then
		local r, g, b = color()
		return r, g, b
	end
	return color[1], color[2], color[3]
end

-- How far under the ground: 0 on it, 1 fully under, eased in between.
local function Below(depth)
	local below = depth and depth < 0 and math.min(1, -depth) or 0
	return below * below * (3 - 2 * below)
end

-- A ribbon's widths in pen units: its color, the dark edge on each side, and the shadow's extra width. Also returns
-- how far above and under the ground it is, 0 to 1.
local function CaseWide(pen, thick, depth)
	local CASE, DEPTH, BELOW, px = Maps.CASE, Maps.DEPTH, Maps.BELOW, pen.px or 1
	local raised = depth and depth > 0 and depth or 0
	local below = Below(depth)
	local core = math.max(thick * CRISP * (1 + DEPTH.wide * raised) * (1 + (BELOW.thin - 1) * below) * pen.unit, CASE.core / px)
	local edge = math.max(CASE.edge * pen.unit, CASE.least / px)
	return core, edge, (CASE.spread * (1 + DEPTH.shadow * raised) + (BELOW.spread - CASE.spread) * below) * pen.unit, raised, below
end

-- Makes a piece narrow to `thick` at its end. .far is each stroke's width there, for Lay.
local function Taper(pen, set, thick, depth)
	local core, edge, spread = CaseWide(pen, thick, depth)
	set[1].far, set[2].far, set[3].far = core + 2 * edge + spread, core + 2 * edge, core
	if set[4] then set[4].far = core * Maps.CASE.gleam end
	set[1].corner[29] = true
end

-- Colors a ribbon's piece and sets its widths. Returns the same as Dress.
local function Cased(pen, set, thick, alpha, color, depth, journey)
	local CASE, DEPTH, BELOW, px = Maps.CASE, Maps.DEPTH, Maps.BELOW, pen.px or 1
	local core, edge, spread, raised, below = CaseWide(pen, thick, depth)
	-- The shadow turns into a glow under the ground.
	local shadow = CASE.shadow * (1 + DEPTH.shade * raised)
	if below > 0 then
		local r, g, b = RGB(color)
		Color(set[1], r * below, g * below, b * below, math.min(1, (shadow + (BELOW.glow - shadow) * below) * alpha))
	else
		Color(set[1], 0, 0, 0, math.min(1, shadow * alpha))
	end
	set[1].wide = core + 2 * edge + spread
	Under(set[2], true)
	local ink = CASE.ink
	Color(set[2], ink[1], ink[2], ink[3], CASE.alpha * alpha * (1 - (1 - BELOW.edge) * below))
	set[2].wide = core + 2 * edge
	Alpha(set[2], 1)
	if below > 0 then
		local r, g, b = RGB(color)
		r, g, b = Toward(r, g, b, BELOW.pale * below)
		Color(set[3], r, g, b, alpha)
	else
		Tint(set[3], color, alpha)
	end
	set[3].wide = core
	local shine = journey and 0 or CASE.shine * (1 - below) * math.min(1, math.max(0, (core * px - CASE.none) / (CASE.full - CASE.none)))
	if shine <= 0 then
		if set[4] then Down(set[4]) end
		return 3, 3
	end
	local gleam = Over(pen, set, 4)
	Tint(gleam, pen.gleam or color, shine * alpha)
	gleam.wide = core * CASE.gleam
	return 3, 4
end

-- Colors a piece's strokes and sets their widths (.wide, in pen units). bare: no halo.
-- Returns the number of the colored stroke, and how many strokes the piece uses.
local function Dress(pen, set, thick, alpha, color, depth, look, glow, halo, bare)
	if not bare then Alpha(set[1], 1) end
	Alpha(set[3], 1)
	color = color or Maps.LIGHT
	glow, halo = glow or 1, halo or color
	if look then return Cased(pen, set, thick, alpha, color, depth, true) end
	if pen.cased then return Cased(pen, set, thick, alpha, color, depth) end
	if set[4] then Down(set[4]) end
	if depth and depth > 0 then
		local DEPTH = Maps.DEPTH
		local raised = depth
		if not bare then
			Tint(set[1], halo, math.min(1, HALO_ALPHA * glow * alpha * (1 + DEPTH.overHalo * raised)))
			set[1].wide = (thick + HALO) * pen.unit
		end
		Under(set[2], false)
		Color(set[2], 0, 0, 0, math.min(1, Shade(alpha) * (1 + DEPTH.shade * raised)))
		set[2].wide = (thick + SHADE * (1 + DEPTH.shadow * raised)) * pen.unit
		Alpha(set[2], 1)
		Tint(set[3], color, alpha)
		set[3].wide = thick * (1 + DEPTH.wide * raised) * pen.unit * CRISP
		return 3, 3
	end
	-- On the ground or under it
	local BELOW, below = Maps.BELOW, Below(depth)
	if not bare then
		Tint(set[1], halo, math.min(1, HALO_ALPHA * glow * alpha * (1 + 2 * below)))
		set[1].wide = (thick + HALO + BELOW.spread * below) * pen.unit
	end
	Under(set[2], false)
	Color(set[2], 0, 0, 0, Shade(alpha) * (1 - (1 - BELOW.edge) * below))
	set[2].wide = (thick + SHADE) * pen.unit
	Alpha(set[2], 1)
	if below > 0 then
		local r, g, b = RGB(color)
		r, g, b = Toward(r, g, b, BELOW.pale * below)
		Color(set[3], r, g, b, alpha)
	else
		Tint(set[3], color, alpha)
	end
	set[3].wide = thick * (1 + (BELOW.thin - 1) * below) * pen.unit * CRISP
	return 3, 3
end

-- look: Maps.JOURNEY, for a dark edge instead of the halo.
-- glow: the halo's strength (default 1, 0 for none). halo: its color, if it isn't the line's.
-- Returns the number of the colored stroke in its set.
function Maps.Segment(pen, ax, ay, bx, by, thick, alpha, color, depth, look, glow, halo)
	local pool = pen.lines
	pool.used = pool.used + 1
	local set = pool[pool.used]
	if not set then
		local sub = pen.sub
		set = { Piece(pen, sub), Piece(pen, sub + 1), Piece(pen, sub + 2),
			ax = 0, ay = 0, bx = 0, by = 0, nx = 0, ny = 0, length = 0, count = 0 }
		-- A thin slice through the middle of a soft disc, so it fades toward both sides.
		set[1]:SetTexture(AREA)
		set[1]:SetTexCoord(0.49, 0.51, 0, 1)
		Under(set[2], look ~= nil or pen.cased == true)
		Crisp(set[3])
		pool[pool.used] = set
	end
	if pen.tag ~= nil then Trace(pen, set, ax, ay, bx, by, thick * pen.unit / 2) end
	if glow == nil and pen.quiet then glow = 0 end
	local bare = glow == 0 and not look and not pen.cased
	if bare then Down(set[1]) else Up(set[1]) end
	Up(set[2])
	Up(set[3])
	local lit, count = Dress(pen, set, thick, alpha, color, depth, look, glow, halo, bare)
	-- pen.taper: the thickness this piece ends at, if it narrows.
	if pen.taper then Taper(pen, set, pen.taper, depth) else set[1].corner[29] = false end
	Lay(pen, set, ax, ay, bx, by, count)
	return lit
end

-- Lines of points

function Maps.Trim(xs, ys, count, head, tail)
	local whole = 0
	for i = 2, count do whole = whole + math.sqrt((xs[i] - xs[i - 1]) ^ 2 + (ys[i] - ys[i - 1]) ^ 2) end
	if whole <= head + tail then return 0 end
	local left = tail
	while left > 0 do
		local dx, dy = xs[count] - xs[count - 1], ys[count] - ys[count - 1]
		local length = math.sqrt(dx * dx + dy * dy)
		if length > left then
			xs[count], ys[count] = xs[count] - dx * left / length, ys[count] - dy * left / length
			left = 0
		else
			left = left - length
			count = count - 1
		end
	end
	local first = 1
	left = head
	while left > 0 do
		local dx, dy = xs[first + 1] - xs[first], ys[first + 1] - ys[first]
		local length = math.sqrt(dx * dx + dy * dy)
		if length > left then
			xs[first], ys[first] = xs[first] + dx * left / length, ys[first] + dy * left / length
			left = 0
		else
			left = left - length
			first = first + 1
		end
	end
	if first > 1 then
		local depth, fall, water = xs.depth, xs.fall, xs.water
		for i = first, count do
			xs[i - first + 1], ys[i - first + 1] = xs[i], ys[i]
			if depth then depth[i - first + 1] = depth[i] end
			if fall then fall[i - first + 1] = fall[i] end
			if water then water[i - first + 1] = water[i] end
		end
		count = count - first + 1
	end
	return count
end

-- How much of a fall or water (`list`: xs.fall or xs.water) stretch i has at `t`, 0 to 1 along it. Over the first and
-- last EASE of the stretch it blends into its neighbours.
local EASE = 0.25
local function Share(list, i, t, count)
	local here = list[i] or 0
	if t < EASE then
		local before = i > 2 and (list[i - 1] or 0) or here
		return before + (here - before) * (0.5 + 0.5 * t / EASE)
	elseif t > 1 - EASE then
		local after = i < count and (list[i + 1] or 0) or here
		return after + (here - after) * (0.5 + 0.5 * (1 - t) / EASE)
	end
	return here
end

-- Whether Share is over 0 anywhere on stretch i.
local function Aloft(list, i, count)
	return (list[i] or 0) > 0 or (i > 2 and (list[i - 1] or 0) > 0) or (i < count and (list[i + 1] or 0) > 0)
end

-- Returns a piece's thickness and color in a fall or on water. The color tables are kept on the pen and reused.
local function Air(pen, piece, i, t, thick, color, fall, water, count)
	local fell, wet = fall and Share(fall, i, t, count) or 0, water and Share(water, i, t, count) or 0
	if fell <= 0 and wet <= 0 then return thick, color end
	local AIR = Maps.AIR
	local base = color or Maps.LIGHT
	-- color.plain: only the width changes.
	if type(base) == "table" and base.plain then
		return thick * (1 + (AIR.fall.thin - 1) * fell) * (1 + (AIR.water.thin - 1) * wet), color
	end
	local r, g, b
	if type(base) == "function" then r, g, b = base() else r, g, b = base[1], base[2], base[3] end
	local a, w = fell * AIR.fall.share, wet * AIR.water.share
	local sky, sea = AIR.fall.color, AIR.water.color
	pen.air = pen.air or {}
	local mixed = pen.air[piece] or {}
	pen.air[piece] = mixed
	mixed[1] = r + (sea[1] - r) * w
	mixed[2] = g + (sea[2] - g) * w
	mixed[3] = b + (sea[3] - b) * w
	mixed[1], mixed[2], mixed[3] = mixed[1] + (sky[1] - mixed[1]) * a, mixed[2] + (sky[2] - mixed[2]) * a, mixed[3] + (sky[3] - mixed[3]) * a
	return thick * (1 + (AIR.fall.thin - 1) * fell) * (1 + (AIR.water.thin - 1) * wet), mixed
end

-- none: the depths of a ribbon without any. Only nil is ever written to it.
-- pales: color function -> its gleam. Cached, because ribbons are drawn many times a second.
local KEEP = { none = {}, pales = setmetatable({}, { __mode = "k" }) }
-- Sets pen.gleam for a color (color.gleam, or a paler version of it), and returns the color, or the trail's for nil.
local function Wear(pen, color)
	if not color then
		pen.gleam = TrailGleam
		return Maps.TrailColor
	end
	local pale = pen.pale
	if not pale then
		pale = { light = {} }
		pen.pale = pale
	end
	if pale.of ~= color then
		pale.of = color
		if type(color) == "function" then
			local gleam = KEEP.pales[color]
			if not gleam then
				gleam = Pale(color, Maps.CASE.light)
				KEEP.pales[color] = gleam
			end
			pale.gleam = gleam
		elseif color.gleam then
			pale.gleam = color.gleam
		else
			local light = pale.light
			light[1], light[2], light[3] = Toward(color[1], color[2], color[3], Maps.CASE.light)
			pale.gleam = light
		end
	end
	pen.gleam = pale.gleam
	return color
end

-- Drops the points a ribbon doesn't need (Douglas-Peucker, within TRAIL.bend), in place, and returns the new count.
-- Points where the level, fall or water changes stay. `of` maps each point the caller gave (`fed` of them) to the one
-- that's left for it. BEND holds lists it reuses.
local BEND = { keep = {}, stack = {}, to = {} }
local function Bends(pen, xs, ys, count, depth, fall, water, of, fed)
	if count < 3 then return count end
	local reach = Maps.TRAIL.bend * pen.unit
	reach = reach * reach
	local keep, stack = BEND.keep, BEND.stack
	keep[1], keep[count] = true, true
	for i = 2, count - 1 do
		local d = depth[i] or 0
		keep[i] = d ~= (depth[i - 1] or 0) or d ~= (depth[i + 1] or 0)
			or (fall ~= nil and ((fall[i] or 0) > 0 or (fall[i + 1] or 0) > 0))
			or (water ~= nil and ((water[i] or 0) > 0 or (water[i + 1] or 0) > 0))
	end
	local top, from = 0, 1
	for i = 2, count do
		if keep[i] then
			if i - from > 1 then
				top = top + 2
				stack[top - 1], stack[top] = from, i
			end
			from = i
		end
	end
	while top > 0 do
		local a, b = stack[top - 1], stack[top]
		top = top - 2
		local ax, ay = xs[a], ys[a]
		local dx, dy = xs[b] - ax, ys[b] - ay
		local span = dx * dx + dy * dy
		local far, at = -1, nil
		for i = a + 1, b - 1 do
			local px, py = xs[i] - ax, ys[i] - ay
			local t = span > 0 and (px * dx + py * dy) / span or 0
			local off
			if t <= 0 then
				off = px * px + py * py
			elseif t >= 1 then
				off = (px - dx) ^ 2 + (py - dy) ^ 2
			else
				local cross = px * dy - py * dx
				off = cross * cross / span
			end
			if off > far then far, at = off, i end
		end
		if far > reach then
			keep[at] = true
			if at - a > 1 then
				top = top + 2
				stack[top - 1], stack[top] = a, at
			end
			if b - at > 1 then
				top = top + 2
				stack[top - 1], stack[top] = at, b
			end
		end
	end
	local n, to = 0, BEND.to
	for i = 1, count do
		if keep[i] then
			n = n + 1
			xs[n], ys[n], depth[n] = xs[i], ys[i], depth[i]
			if fall then fall[n] = fall[i] end
			if water then water[n] = water[i] end
		end
		if of then to[i] = n end
	end
	if of then
		for i = 1, fed do of[i] = to[of[i]] end
	end
	return n
end

-- from, to: which part of a trail it looks like. 0 is as thick as a trail's start, 1 as thin as its end.
function Maps.Link(pen, ax, ay, bx, by, color, from, to, depth)
	local TRAIL = Maps.TRAIL
	color = Wear(pen, color)
	pen.cased, pen.taper = true, TRAIL.wide + (TRAIL.fine - TRAIL.wide) * to
	Maps.Segment(pen, ax, ay, bx, by, TRAIL.wide + (TRAIL.fine - TRAIL.wide) * from, 1 + (TRAIL.fade - 1) * (from + to) / 2, color, depth)
	pen.cased, pen.taper = nil, nil
end

-- Keeps the line for Start, in pen.trail (or pen.path for a journey):
--   x, y, n         the points that are left
--   along, level    each point's distance from the start in pen units, and its level
--   of, fed         of[i]: the point left for the caller's point i. fed: how many the caller gave. Trails only.
--   leadX, leadY    where the line goes after its last point, if the caller cut it short. The caller sets these.
--   toX, toY        where the link leads, while there is one (Start)
--   from, walked    set by Start: how far along the visible part begins, and how far along you are
function Maps.Ribbon(pen, xs, ys, count, color, look)
	local TRAIL = Maps.TRAIL
	-- Drop points that are too close together. The game doesn't draw a line shorter than a pixel, so several in a row
	-- would leave a gap.
	local least, kept = (TRAIL.least * pen.unit) ^ 2, 1
	local depth = xs.depth or KEEP.none
	local path = pen.kept
	if not path then
		path = { x = {}, y = {}, along = {}, level = {}, n = 0, fed = 0, from = 0, walked = 0 }
		pen.kept = path
	end
	local of
	if not look then
		of = path.of
		if not of then
			of = {}
			path.of = of
		end
		of[1] = 1
	end
	path.fed = count
	-- A dropped stretch passes its fall and water on to the next.
	local fall, water, fell, wet = xs.fall, xs.water, 0, 0
	for i = 2, count do
		if fall then fell = math.max(fell, fall[i] or 0) end
		if water then wet = math.max(wet, water[i] or 0) end
		if (xs[i] - xs[kept]) ^ 2 + (ys[i] - ys[kept]) ^ 2 >= least then
			kept = kept + 1
			xs[kept], ys[kept], depth[kept] = xs[i], ys[i], depth[i]
			if fall then fall[kept] = fell end
			if water then water[kept] = wet end
			fell, wet = 0, 0
		elseif i == count and kept > 1 then
			-- The end always stays.
			xs[kept], ys[kept], depth[kept] = xs[i], ys[i], depth[i]
			if fall then fall[kept] = math.max(fall[kept] or 0, fell) end
			if water then water[kept] = math.max(water[kept] or 0, wet) end
		end
		if of then of[i] = kept end
	end
	count = Bends(pen, xs, ys, kept, depth, fall, water, of, path.fed)
	local whole = 0
	for i = 2, count do whole = whole + math.sqrt((xs[i] - xs[i - 1]) ^ 2 + (ys[i] - ys[i - 1]) ^ 2) end
	local sofar, pieces = 0, pen.lines.used
	-- Where each piece starts and ends along the line, for Start. Start works on the pen's trail if it has one, or else
	-- its journey.
	pen.span0, pen.span1 = pen.span0 or {}, pen.span1 or {}
	if not look or not pen.trail then pen.firstPiece = pieces + 1 end
	if look then color = color or Maps.TrailColor end
	if not look then
		pen.wore = color   -- for its link
		color = Wear(pen, color)
	end
	pen.cased = true
	if look then pen.path = path else pen.trail = path end
	path.n, path.along[1], path.from, path.walked = count, 0, 0, 0
	path.leadX, path.leadY, path.toX, path.toY = nil, nil, nil, nil
	for i = 1, count do
		path.x[i], path.y[i], path.level[i] = xs[i], ys[i], depth[i] or 0
		if i > 1 then path.along[i] = path.along[i - 1] + math.sqrt((xs[i] - xs[i - 1]) ^ 2 + (ys[i] - ys[i - 1]) ^ 2) end
	end
	for i = 2, count do
		local ax, ay = xs[i - 1], ys[i - 1]
		local dx, dy = xs[i] - ax, ys[i] - ay
		local length = math.sqrt(dx * dx + dy * dy)
		local parts = math.ceil(length / (TRAIL.piece * pen.unit))
		local from, to = depth[i - 1] or 0, depth[i] or 0
		-- A plain stretch (no change of level, no fall, no water) needs only a few pieces that get narrower toward their
		-- end, and just one on a journey. pen.turn makes it bend at the corners like TRAIL.piece-long pieces would.
		local plain = from == to and not (fall and Aloft(fall, i, count)) and not (water and Aloft(water, i, count))
		if parts > 1 then
			pen.turn = length / parts
			local most = TRAIL.steps
			if plain then most = look and 1 or math.max(1, math.ceil(TRAIL.even * length / whole)) end
			if parts > most then parts = most end
		else
			pen.turn = nil
		end
		for part = 1, parts do
			local along = (sofar + length * (part - 0.5) / parts) / whole
			pieces = pieces + 1
			if look then
				Maps.Segment(pen, ax + dx * (part - 1) / parts, ay + dy * (part - 1) / parts, ax + dx * part / parts, ay + dy * part / parts,
					look.wide, 1, color, nil, look)
			elseif plain then
				local a0, a1 = (sofar + length * (part - 1) / parts) / whole, (sofar + length * part / parts) / whole
				pen.taper = TRAIL.wide + (TRAIL.fine - TRAIL.wide) * a1
				Maps.Segment(pen, ax + dx * (part - 1) / parts, ay + dy * (part - 1) / parts, ax + dx * part / parts, ay + dy * part / parts,
					TRAIL.wide + (TRAIL.fine - TRAIL.wide) * a0, 1 + (TRAIL.fade - 1) * along, color, from)
				pen.taper = nil
			else
				local thick, tint = TRAIL.wide + (TRAIL.fine - TRAIL.wide) * along, color
				if fall or water then thick, tint = Air(pen, pieces, i, (part - 0.5) / parts, thick, color, fall, water, count) end
				Maps.Segment(pen, ax + dx * (part - 1) / parts, ay + dy * (part - 1) / parts, ax + dx * part / parts, ay + dy * part / parts,
					thick, 1 + (TRAIL.fade - 1) * along, tint, from + (to - from) * (part - 0.5) / parts)
			end
			pen.span0[pieces], pen.span1[pieces] = sofar + length * (part - 1) / parts, sofar + length * part / parts
			if pen.yield then pen.yield() end
		end
		sofar = sofar + length
	end
	pen.cased, pen.turn, pen.taper = nil, nil, nil
	if not look or not pen.trail then pen.lastPiece = pieces end
end

-- Start
--
-- The minimap draws a trail once and then moves the frame it's on as you walk. Start keeps that trail up to date
-- without drawing it again: it hides the pieces behind you and shortens the first one left, so the line starts `head`
-- from you. Begin undoes that.
--
-- If you're off the trail and the pen has a pen.link, the link is a straight piece from you to the end of the stretch
-- you're on, and that stretch is hidden. It never goes to the closest point, because that looks like "go back".
--
-- With pen.arrow, the line starts at the minimap's player arrow instead of on the `head` circle, and moves every call:
--   on the trail     the first piece shown is bent, to run from the arrow's outline to the piece's end
--   off the trail    the link starts on the arrow's outline
--
-- In pen.unit, except where noted:
--   ahead   how many stretches you can pass in one call. A bend is made of many short ones.
--   cut     you've cut the corner once the next stretch is this much closer than yours
--   step    how far the start may lag behind you. Moving it costs several calls per stroke.
--   link    how far either end of the link may lag
--   back    how far inside `head` you must be before the link goes away
--   bent    with an arrow, the link starts at this share of `head`, so the bent piece turns at most about 45 degrees
local WALK = { ahead = 16, cut = 2, step = 4, link = 3, back = 2, bent = 0.7 }

-- The game's player arrow (Interface\Minimap\MinimapArrow, 32 texels square), a kite. In texels from its middle, when
-- it points up: the tip at (0, tip), the widest points at (wing, -back) and (-wing, -back), the tail at (0, -tail).
-- One texel is one minimap unit, times the minimap's icon scale.
--   tuck    how far inside the outline a line starts, so there's no gap
--   clear   the shortest link past the outline, and how much bigger than the arrow the `head` circle is
-- pen.arrow = { x, y, scale }: the direction it points (length 1, y up) and the icon scale. x is nil while the game
-- doesn't say which way you face. Then the arrow counts as a circle that reaches as far as its tip.
Maps.ARROW = { tip = 9, wing = 7.5, back = 4.5, tail = 9, tuck = 1, clear = 1 }

-- ux, uy: a direction of length 1. The result is less ARROW.tuck.
function Maps.ArrowReach(arrow, ux, uy)
	local A = Maps.ARROW
	local scale = arrow.scale or 1
	local fx, fy = arrow.x, arrow.y
	if not fx then return math.max(0, A.tip * scale - A.tuck) end
	local fwd, side = ux * fx + uy * fy, math.abs(ux * fy - uy * fx)
	-- The closer of the kite's front edge (tip to wing) and back edge (wing to tail).
	local front = (A.tip + A.back) * side + A.wing * fwd
	local rear = (A.tail - A.back) * side - A.wing * fwd
	local reach = math.huge
	if front > 0 then reach = A.wing * A.tip / front end
	if rear > 0 then reach = math.min(reach, A.wing * A.tail / rear) end
	return math.max(0, reach * scale - A.tuck)
end

-- Stretch k ends at point k. Returns how far (x, y) is from it, how far along it the closest point is (0 to 1, or
-- outside that if it's past an end), and the same clamped to 0 to 1.
function WALK.Stretch(px, py, x, y, k)
	local ax, ay = px[k - 1], py[k - 1]
	local dx, dy = px[k] - ax, py[k] - ay
	local span = dx * dx + dy * dy
	local share = span > 0 and ((x - ax) * dx + (y - ay) * dy) / span or 1
	local t = math.max(0, math.min(1, share))
	return math.sqrt((ax + dx * t - x) ^ 2 + (ay + dy * t - y) ^ 2), share, t
end

-- Hides a piece's strokes, or shows them again.
local function Cut(set, out, pen)
	local s1 = set[1].corner
	s1[30] = out and true or false
	for i = 1, 5 do
		local texture = set[i]
		if texture and texture.up then texture:SetShown(not out) end
	end
	-- Loose reset its start while it was hidden, so it's placed now.
	if pen and not out and s1[28] then
		s1[28] = false
		for i = 1, set.count do
			if set[i].up ~= false then Fit(pen, set[i]) end
		end
	end
end

-- KeepStart saves the start of the first piece before it's moved. PutStart puts it back. They're saved in the corner
-- list itself, so walking on to the next piece creates no tables.
local function KeepStart(set)
	for i = 1, set.count do
		local c = set[i].corner
		c[9], c[10], c[11], c[12] = c[1], c[2], c[3], c[4]
	end
end
local function PutStart(pen, set)
	for i = 1, set.count do
		local c = set[i].corner
		c[1], c[2], c[3], c[4] = c[9], c[10], c[11], c[12]
		Fit(pen, set[i])
	end
end
-- PutStart for a hidden piece: Cut places it if it's shown again.
local function Loose(set)
	for i = 1, set.count do
		local c = set[i].corner
		c[1], c[2], c[3], c[4] = c[9], c[10], c[11], c[12]
	end
	set[1].corner[28] = true
end

-- Shows every piece again, before a new trail is drawn.
Whole = function(pen)
	local pool = pen.lines
	if pen.cutTo then
		for i = pen.firstPiece or 1, pen.cutTo - 1 do
			if pool[i] and pool[i][1].corner[30] then
				Cut(pool[i], false)
				if pen.yield then pen.yield() end
			end
		end
	end
	pen.cutTo, pen.headPiece, pen.headAt, pen.seek, pen.firstPiece, pen.lastPiece = nil, nil, nil, nil, nil, nil
	pen.headBent = nil
end

-- Shows the ribbon from `at` pen units along it. arrow, x, y: the arrow to bend the first piece to, and its middle.
local function From(pen, at, arrow, x, y)
	local first, last = pen.firstPiece, pen.lastPiece
	local pool, span0, span1 = pen.lines, pen.span0, pen.span1
	local k = pen.headPiece or first
	while k > first and span0[k] > at do k = k - 1 end
	while k <= last and span1[k] <= at do k = k + 1 end
	local cutTo = pen.cutTo or first
	for i = cutTo, math.min(k, last + 1) - 1 do Cut(pool[i], true) end
	for i = k, cutTo - 1 do Cut(pool[i], false, pen) end
	pen.cutTo = k
	local old = pen.headPiece
	if old and old ~= k then
		if pool[old][1].corner[30] then Loose(pool[old]) else PutStart(pen, pool[old]) end
	end
	if k <= last then
		local set = pool[k]
		if pen.headPiece ~= k then
			KeepStart(set)
			pen.headPiece, pen.headAt = k, nil
		end
		local t = span1[k] > span0[k] and math.min(1, math.max(0, (at - span0[k]) / (span1[k] - span0[k]))) or 0
		local dx, dy = 0, 0
		if arrow then dx, dy = set.bx - x, set.by - y end
		local long = math.sqrt(dx * dx + dy * dy)
		if long > 0 then
			local ux, uy = dx / long, dy / long
			local reach = math.min(Maps.ArrowReach(arrow, ux, uy), long)
			local sx, sy = x + ux * reach, y + uy * reach
			pen.headAt, pen.headBent = t, true
			for i = 1, set.count do
				local near = Span(pen, set[i])
				Ends(set[i].corner, 1, sx, sy, -uy, ux, (near + (SpanEnd(pen, set, set[i]) - near) * t) / 2)
				Fit(pen, set[i])
			end
		elseif pen.headBent or not pen.headAt or math.abs(pen.headAt - t) * (span1[k] - span0[k]) > pen.unit * WALK.step then
			pen.headAt, pen.headBent = t, nil
			local sx, sy = set.ax + (set.bx - set.ax) * t, set.ay + (set.by - set.ay) * t
			for i = 1, set.count do
				-- The piece may get narrower along the way, so this uses its width at `t`.
				local near = Span(pen, set[i])
				Ends(set[i].corner, 1, sx, sy, set.nx, set.ny, (near + (SpanEnd(pen, set, set[i]) - near) * t) / 2)
				Fit(pen, set[i])
			end
		end
	else
		pen.headPiece = nil
	end
	local path = pen.trail or pen.path
	path.from = at
end

Unlink = function(pen)
	local link = pen.link
	if link.laid then
		link.laid = false
		Maps.Begin(link, 1)
		Maps.Finish(link)
	end
	local path = pen.trail
	if path then path.toX, path.toY = nil, nil end
end

-- Draws the link from you at (x, y), starting `head` away, to (tx, ty), where the trail goes on from its point k. Its
-- thickness goes from that of a trail's start to the trail's at point k, so they look like one line. At most pen.far long.
-- Returns false if it's too short to show.
local function Linked(pen, path, x, y, tx, ty, head, k)
	local link = pen.link
	path.toX, path.toY = tx, ty
	local dx, dy = tx - x, ty - y
	local long = math.sqrt(dx * dx + dy * dy)
	local step = WALK.link * pen.unit
	local arrow = pen.arrow
	if arrow and long > 0 then head, step = Maps.ArrowReach(arrow, dx / long, dy / long), Maps.ARROW.clear end
	if long <= head + step then
		if link.laid then
			link.laid = false
			Maps.Begin(link, 1)
			Maps.Finish(link)
		end
		return false
	end
	local whole, n = path.along[path.n], path.n
	local to = (k >= n or whole <= 0) and 1 or path.along[k] / whole
	local run, far = long, pen.far
	if far and far > head and long > far then to, run = to * far / long, far end
	local ax, ay = x + dx * head / long, y + dy * head / long
	local bx, by = x + dx * run / long, y + dy * run / long
	local laid = link.laid
	if laid and laid.k == k then
		if arrow then
			-- Only its ends moved, so its look stays.
			if laid.ax ~= ax or laid.ay ~= ay or laid.bx ~= bx or laid.by ~= by then
				laid.ax, laid.ay, laid.bx, laid.by = ax, ay, bx, by
				local set, traced = link.lines[1], link.traced
				if traced and traced.n == 1 then traced.ax[1], traced.ay[1], traced.bx[1], traced.by[1] = ax, ay, bx, by end
				Lay(link, set, ax, ay, bx, by, set.count)
				Settle(link)
			end
			return true
		elseif math.abs(laid.ax - ax) + math.abs(laid.ay - ay) < step and math.abs(laid.bx - bx) + math.abs(laid.by - by) < step then
			return true
		end
	end
	laid = laid or link.was or {}
	link.laid, link.was = laid, laid
	laid.k, laid.ax, laid.ay, laid.bx, laid.by = k, ax, ay, bx, by
	Maps.Begin(link, pen.unit)
	link.anchor = pen.anchor
	if pen.tag ~= nil then Maps.Tag(link, pen.tag) end
	-- At the level of the stretch it replaces.
	local level = path.level
	Maps.Link(link, ax, ay, bx, by, pen.wore, 0, to, ((level[k - 1] or 0) + (level[k] or 0)) / 2)
	Maps.Finish(link)
	return true
end

-- x, y: you, in the units the points were given in.
-- head: how far from you the line starts, a radius.
-- toward: the point you're walking to, if the caller knows better. An earlier one than Start found is ignored.
-- Returns how far you are from the line. If you haven't reached its start yet, `head` is taken off. nil: no trail.
function Maps.Start(pen, x, y, head, toward)
	local path = pen.trail or pen.path
	local link = pen.link
	if not path or path.n < 2 or not pen.firstPiece or pen.lastPiece < pen.firstPiece then
		if link then Unlink(pen) end
		return nil
	end
	local px, py, along, n = path.x, path.y, path.along, path.n
	local arrow, linkAt = pen.arrow, head
	if arrow then
		local A = Maps.ARROW
		head = math.max(head, math.max(A.tip, A.tail) * (arrow.scale or 1) + A.clear)
		linkAt = head * WALK.bent
	end
	-- Which stretch you're on (Shy.Way.Along does the same). It only moves to the next one, when you're past the end or
	-- have cut the corner. Taking the closest stretch would be wrong: a route around a wall passes close to you again
	-- later, and everything before that would be hidden.
	local bestAt = math.max(2, math.min(math.max(pen.seek or 2, toward or 2), n))
	local off, share, bestT = WALK.Stretch(px, py, x, y, bestAt)
	local cut = WALK.cut * pen.unit
	for _ = 1, WALK.ahead do
		if bestAt >= n then break end
		local nextOff, nextShare, nextT = WALK.Stretch(px, py, x, y, bestAt + 1)
		if not (share >= 1 or (nextShare > 0 and nextOff + cut < off)) then break end
		bestAt, off, share, bestT = bestAt + 1, nextOff, nextShare, nextT
	end
	pen.seek = bestAt
	local at = along[bestAt - 1] + (along[bestAt] - along[bestAt - 1]) * bestT
	-- Off the trail.
	if link and off >= (link.laid and linkAt - WALK.back * pen.unit or linkAt) then
		local tx, ty = px[bestAt], py[bestAt]
		if bestAt == n and path.leadX then tx, ty = path.leadX, path.leadY end
		-- If the link is too short to show, the trail's first piece is bent to the arrow instead.
		local shown = Linked(pen, path, x, y, tx, ty, head, bestAt)
		From(pen, along[bestAt], not shown and arrow or nil, x, y)
		path.walked = at
		return off
	end
	if link then Unlink(pen) end
	if off < head then
		-- Where it leaves the `head` circle: the larger root of |A + D s - P| = head, after the closest point.
		at = along[n]
		local t0 = bestT
		for k = bestAt, n do
			local ax, ay = px[k - 1], py[k - 1]
			local dx, dy = px[k] - ax, py[k] - ay
			local a = dx * dx + dy * dy
			if a > 0 then
				local fx, fy = ax - x, ay - y
				local b = 2 * (fx * dx + fy * dy)
				local disc = b * b - 4 * a * (fx * fx + fy * fy - head * head)
				if disc >= 0 then
					local s = (-b + math.sqrt(disc)) / (2 * a)
					if s >= t0 and s <= 1 then
						at = along[k - 1] + (along[k] - along[k - 1]) * s
						break
					end
				end
			end
			t0 = 0
		end
	end
	From(pen, at, arrow, x, y)
	path.walked = at
	if bestAt == 2 and bestT == 0 then return math.max(0, off - head) end
	return off
end

-- A Catmull-Rom curve, which is how the game moves flights and ships between points.
-- flat: { north, west, north, west, ... }. bend: the longest a piece may be, in yards.
-- Returns { north, west, n, along (yards from the start to each point), point (point[i]: the index of the i-th given
-- point) }, or nil for fewer than two points.
function Maps.Smooth(flat, bend)
	local m = math.floor(#flat / 2)
	if m < 2 then return nil end
	local line = { north = { flat[1] }, west = { flat[2] }, n = 1, along = { 0 }, point = { 1 } }
	local north, west, along = line.north, line.west, line.along
	for i = 1, m - 1 do
		local a, d = math.max(1, i - 1), math.min(m, i + 2)
		local an, aw, bn, bw = flat[a * 2 - 1], flat[a * 2], flat[i * 2 - 1], flat[i * 2]
		local cn, cw, dn, dw = flat[i * 2 + 1], flat[i * 2 + 2], flat[d * 2 - 1], flat[d * 2]
		local pieces = math.max(1, math.ceil(math.sqrt((cn - bn) ^ 2 + (cw - bw) ^ 2) / bend))
		for step = 1, pieces do
			local t = step / pieces
			local t2, t3 = t * t, t * t * t
			local n = line.n + 1
			line.n = n
			north[n] = 0.5 * (2 * bn + (cn - an) * t + (2 * an - 5 * bn + 4 * cn - dn) * t2 + (3 * bn - an - 3 * cn + dn) * t3)
			west[n] = 0.5 * (2 * bw + (cw - aw) * t + (2 * aw - 5 * bw + 4 * cw - dw) * t2 + (3 * bw - aw - 3 * cw + dw) * t3)
			along[n] = along[n - 1] + math.sqrt((north[n] - north[n - 1]) ^ 2 + (west[n] - west[n - 1]) ^ 2)
		end
		line.point[i + 1] = line.n
	end
	return line
end

-- from, to: which points to look at (default all).
function Maps.Nearest(line, north, west, from, to)
	local best, least = from or 1, math.huge
	for i = from or 1, to or line.n do
		local away = (line.north[i] - north) ^ 2 + (line.west[i] - west) ^ 2
		if away < least then best, least = i, away end
	end
	return best, math.sqrt(least)
end

-- The minimap

function Maps.Within(ax, ay, bx, by, square, edge)
	edge = edge or Maps.EDGE
	local dx, dy = bx - ax, by - ay
	local from, to = 0, 1
	if square then
		for side = 1, 4 do
			-- left, right, bottom, top
			local p = side == 1 and -dx or side == 2 and dx or side == 3 and -dy or dy
			local q = side == 1 and ax + edge or side == 2 and edge - ax or side == 3 and ay + edge or edge - ay
			if p == 0 then
				if q < 0 then return nil end
			elseif p < 0 then
				from = math.max(from, q / p)
			else
				to = math.min(to, q / p)
			end
		end
	else
		local a = dx * dx + dy * dy
		local b = 2 * (ax * dx + ay * dy)
		local crossed = b * b - 4 * a * (ax * ax + ay * ay - edge * edge)
		if a == 0 or crossed <= 0 then return nil end
		local root = math.sqrt(crossed)
		from, to = math.max(from, (-b - root) / (2 * a)), math.min(to, (-b + root) / (2 * a))
	end
	if from >= to then return nil end
	-- The last value says the far end was cut. Callers can't compare the points for that, because of rounding.
	return ax + dx * from, ay + dy * from, ax + dx * to, ay + dy * to, to < 1
end

-- The soft edge ends at Maps.RIM and fades over the outer eighth of the texture. Cheap to call often: it only sets what
-- changed.
-- crisp: no fade, for areas on the ground (always the same for one mask). On a square map it's the map's size. On a
-- round one it's ROUND_CUT of it, because the game's round mask ends there. Anything further out shows past a thin ring.
local ROUND_CUT = 0.97
local RIM_FADE = { [true] = Shy.MEDIA .. "RimFade", [false] = Shy.MEDIA .. "RimFadeRound" }
local RIM_CRISP = { [true] = "Interface\\Buttons\\WHITE8X8", [false] = "Interface\\CharacterFrame\\TempPortraitAlphaMask" }
function Maps.RimMask(mask, radius, square, crisp)
	square = square and true or false
	if mask.rimRadius ~= radius or mask.rimSquare ~= square then
		mask.rimRadius = radius
		local side = 2 * radius * (crisp and (square and 1 or ROUND_CUT) or Maps.RIM)
		mask:SetSize(side, side)
	end
	if mask.rimSquare ~= square then
		mask.rimSquare = square
		mask:SetTexture((crisp and RIM_CRISP or RIM_FADE)[square], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	end
end

-- on: the rotateMinimap CVar, nil when it needs to be read again.
local miniTurns = { on = nil, heard = CreateFrame("Frame") }
miniTurns.heard:RegisterEvent("CVAR_UPDATE")
miniTurns.heard:SetScript("OnEvent", function(_, _, name)
	if type(name) == "string" and name:lower() == "rotateminimap" then miniTurns.on = nil end
end)

function Maps.Mini(view)
	local reach = C_Minimap.GetViewRadius()
	local radius = Minimap:GetWidth() / 2
	if not reach or reach <= 0 or radius <= 0 then return nil end
	local continent, north, west = Shy.Here()
	if not continent then return nil end
	if miniTurns.on == nil then miniTurns.on = C_CVar.GetCVarBool("rotateMinimap") and true or false end
	local facing = miniTurns.on and GetPlayerFacing() or 0
	view = view or {}
	view.reach, view.radius, view.continent = reach, radius, continent
	view.north, view.west = north, west
	view.sin, view.cos, view.facing = math.sin(facing), math.cos(facing), facing
	view.square = Shy.MinimapShape() == "SQUARE"
	return view
end

function Maps.OnMini(view, north, west)
	local east, up = -(west - view.west) / view.reach, (north - view.north) / view.reach
	return east * view.cos + up * view.sin, -east * view.sin + up * view.cos
end

-- The world map
--
-- The world map is either the game's (WorldMapFrame) or ShyMaps' view (Shy.addons.Maps:View()) while that's in use.
-- Both have the same methods. Everything here uses the current one, and layers and Over frames move when it changes.
--   Shy.Maps.Canvas() -> canvas            WorldMapFrame, or ShyMaps' view
--   Shy.Maps.ShownMap() -> map             the uiMapID it shows
--   Shy.Maps.PinLevel(name) -> level       the frame level for one of the game's PIN_FRAME_LEVEL_* names
--   Shy.Maps.LineLevel() -> level          the frame level for lines (LineLayer)
--   Shy.Maps.Beyond() -> share             how far past the map's edges the view can show, as a share of the map
--   Shy.Maps.PinLayer(above) -> frame      a layer that doesn't scale with the zoom, so its pins keep their size. Anchor
--                                          a pin to a region on a MapLayer, and it follows the zoom without any code.
--   Shy.Maps.Over(frame, point, x, y)      puts a frame over the map's window, at `point`, at Maps.OVER scale. Offsets
--                                          are in the window's units.
--   Shy.Maps.Top(frame)                    says a frame is at the map's top middle, so the map's name goes under it.
--                                          Fires SHY_MAP_TOP when it shows or hides.
--   Shy.Maps.TopFoot() -> pixels           the lowest bottom edge of those frames, in screen pixels, or nil

local GROW = 0.4             -- how much bigger pins are at the closest zoom

local function View()
	local maps = Shy.addons.Maps
	return maps and maps.View and maps:View() or nil
end

function Maps.Canvas()
	return View() or WorldMapFrame
end

function Maps.ShownMap()
	return Maps.Canvas():GetMapID()
end

function Maps.Open(map)
	local own = Shy.addons.Maps
	if own and own.ShowMap and own:ShowMap(map) then return true end
	if InCombatLockdown() then return false end
	OpenWorldMap(map)
	return true
end

-- Always 0 on the game's map. ShyMaps can show land past the map, so lines go on that far instead of stopping in the
-- middle of the window.
function Maps.Beyond()
	local view = View()
	return view and view.GetBeyond and view:GetBeyond() or 0
end

function Maps.PinLevel(name)
	local view = View()
	if view then return view:GetPinFrameLevel(name) end
	return WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel(name)
end

-- Lines go over the land and the flight routes, but under every pin. On the game's map that's LINES levels over its
-- highlight, which the game doesn't use. The levels in between are for the caller's backgrounds.
Maps.LINES = 4
function Maps.LineLevel()
	local view = View()
	if view then return view:GetPinFrameLevel("PIN_FRAME_LEVEL_GUIDE_LINES") end
	return WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel("PIN_FRAME_LEVEL_MAP_HIGHLIGHT") + Maps.LINES
end

-- layers: { frame, above, lines (a LineLayer), still (a PinLayer), show, coming (waiting to be shown), faded }
-- overs: { frame, point, x, y, on }
local layers, overs = {}, {}

-- Puts a layer on the current map. A PinLayer goes on the canvas's container, which the zoom doesn't scale.
local function Home(entry)
	local canvas = Maps.Canvas():GetCanvas()
	local on = entry.still and Maps.Canvas():GetCanvasContainer() or canvas
	local frame = entry.frame
	if frame:GetParent() ~= on then
		frame:SetParent(on)
		frame:ClearAllPoints()
		frame:SetAllPoints(on)
	end
	local level = (entry.lines and Maps.LineLevel() or Maps.PinLevel("PIN_FRAME_LEVEL_ACTIVE_QUEST")) + entry.above
	if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
	if entry.still then
		layers.Follow(canvas)
		layers.Fade(entry, canvas:GetAlpha())
	end
end

local function Place(entry)
	-- ShyMaps has a separate frame for these, because its canvas can leave the window for the map overlay.
	local view = View()
	local container = view and view.GetOverContainer and view:GetOverContainer() or Maps.Canvas():GetCanvasContainer()
	local frame = entry.frame
	if entry.on == container and frame:GetParent() == container then return end
	entry.on = container
	if frame:GetParent() ~= container then frame:SetParent(container) end
	-- Offsets are in the scaled frame's units, so the scale is divided out.
	frame:SetScale(Maps.OVER)
	frame:ClearAllPoints()
	frame:SetPoint(entry.point, container, entry.point, entry.x / Maps.OVER, entry.y / Maps.OVER)
end

local Rehome = Shy.Clocked("maps: layers onto the map in use", function()
	for i = 1, #layers do Home(layers[i]) end
	for i = 1, #overs do Place(overs[i]) end
end)

-- Showing layers
--
-- Addons draw when their layer is shown. So that opening the map isn't slow, layers on ShyMaps' view are hidden when it
-- closes, and shown a few at a time once it says it's open: at least one per frame, and more while BUDGET milliseconds
-- last. Hiding is immediate.
local seated = true         -- false while ShyMaps' view is closed or opening
local hushed = {}           -- Maps.Hush: { [who] = true }
local seat = {
	BUDGET = 3,
	-- addon -> a function that shows a layer, timed for that addon, because the drawing is its work.
	shows = {},
	hide = Shy.Clocked("maps: layers out of sight", function(frame) frame:Hide() end),
}
function seat.Show(owner)
	local show = seat.shows[owner]
	if not show then
		local name = "maps: a layer into sight, " .. owner
		Shy.Clock(name, owner)
		show = Shy.Clocked(name, function(frame) frame:Show() end)
		seat.shows[owner] = show
	end
	return show
end
-- Shows the next waiting layers. Returns true while there are more.
function seat.Turn()
	local from, served = debugprofilestop(), false
	for i = 1, #layers do
		local entry = layers[i]
		if entry.coming then
			if served and debugprofilestop() - from >= seat.BUDGET then return true end
			entry.coming = nil
			served = true
			if not entry.frame:IsShown() then entry.show(entry.frame) end
		end
	end
	return false
end
seat.frame = CreateFrame("Frame")
seat.driver = Shy.Driver(seat.frame, "maps: layers coming into sight", seat.Turn)
Maps.seat = seat

local function Seat(on)
	seated = on
	local show = on and next(hushed) == nil
	local waiting = false
	for i = 1, #layers do
		local entry = layers[i]
		local want = show and not entry.faded
		if not want then
			entry.coming = nil
			if entry.frame:IsShown() then seat.hide(entry.frame) end
		elseif not entry.frame:IsShown() then
			entry.coming, waiting = true, true
		end
	end
	if waiting then seat.driver:Wake() end
end

-- A PinLayer isn't on the canvas, so it copies the canvas's alpha (ShyMaps fades it). At 0 it's hidden, or its pins
-- would still take the mouse.
local faders = setmetatable({}, { __mode = "k" })   -- canvases already hooked
function layers.Fade(entry, alpha)
	entry.frame:SetAlpha(alpha)
	local faded = alpha <= 0
	if faded == (entry.faded == true) then return end
	entry.faded = faded or nil
	Seat(seated)
end
function layers.Follow(canvas)
	if faders[canvas] then return end
	faders[canvas] = true
	hooksecurefunc(canvas, "SetAlpha", function(self, alpha)
		if Maps.Canvas():GetCanvas() ~= self then return end
		for i = 1, #layers do
			local entry = layers[i]
			if entry.still then layers.Fade(entry, alpha) end
		end
	end)
end

function Maps.Hush(who, on)
	if (hushed[who] == true) == (on == true) then return end
	hushed[who] = on and true or nil
	Seat(seated)
end

-- owner: the addon that made it.
function layers.New(above, lines, owner)
	local entry = { frame = CreateFrame("Frame", nil, Maps.Canvas():GetCanvas()), above = above or 0, lines = lines,
		show = seat.Show(owner) }
	layers[#layers + 1] = entry
	entry.frame:SetAllPoints()
	entry.frame:SetShown(seated and next(hushed) == nil)
	Home(entry)
	return entry.frame
end

function Maps.MapLayer(above)
	local frame = layers.New(above, nil, Shy.AddonOf(2))   -- no tail call: AddonOf reads the stack
	return frame
end

function Maps.LineLayer(above)
	local frame = layers.New(above, true, Shy.AddonOf(2))
	return frame
end

function Maps.PinLayer(above)
	local entry = { frame = CreateFrame("Frame", nil, Maps.Canvas():GetCanvasContainer()), above = above or 0, still = true,
		show = seat.Show(Shy.AddonOf(2)) }
	layers[#layers + 1] = entry
	entry.frame:SetAllPoints()
	entry.frame:SetClipsChildren(true)
	entry.frame:SetShown(seated and next(hushed) == nil)
	Home(entry)
	return entry.frame
end

function Maps.Over(frame, point, x, y)
	local entry = { frame = frame, point = point, x = x or 0, y = y or 0 }
	overs[#overs + 1] = entry
	Place(entry)
end

local tops = {}
local function TopMoved() Shy:Fire("SHY_MAP_TOP") end

function Maps.Top(frame)
	tops[#tops + 1] = frame
	frame:HookScript("OnShow", TopMoved)
	frame:HookScript("OnHide", TopMoved)
end

function Maps.TopFoot()
	local foot
	for i = 1, #tops do
		local frame = tops[i]
		local bottom = frame:IsVisible() and frame:GetBottom()
		if bottom then
			bottom = bottom * frame:GetEffectiveScale()
			if not foot or bottom < foot then foot = bottom end
		end
	end
	return foot
end

function Maps.MapScale()
	local canvas = Maps.Canvas()
	local zoomed = canvas:GetCanvasZoomPercent()
	-- nil or NaN on a map with a single zoom level.
	if not zoomed or zoomed ~= zoomed then zoomed = 0 end
	local grow = 1 + GROW * math.max(0, math.min(1, zoomed))
	local scale = canvas:GetCanvasScale()
	if not scale or scale <= 0 then return nil end
	return grow / scale, grow
end

-- Maps.OnMap's `why`:
--   "map"      the map was opened, or shows another map
--   "scale"    the zoom changed
--   "size"     the window's size changed
--   "use"      ShyMaps' view was turned on or off
--   While ShyMaps' view is in use, any other word it passes to its OnView, like "open".
local onMap, hooked = {}, false
-- Timers: one per `why`, and in detailed profiling one per addon too.
local tellers, onMapBy, toldBy = {}, {}, {}
local function Tell(why)
	if Shy.ClockDetail() then
		local by = toldBy[why]
		if not by then
			by = {}
			toldBy[why] = by
		end
		for i = 1, #onMap do
			local fn = onMap[i]
			local addon = onMapBy[fn] or "ShyCore"
			local clock = by[addon]
			if not clock then
				clock = Shy.Clock("maps: the map's " .. tostring(why) .. " \226\134\146 " .. addon, addon)
				by[addon] = clock
			end
			local from, heap = debugprofilestop(), collectgarbage("count")
			local ok, err = pcall(fn, why)
			clock:Lap(debugprofilestop() - from, collectgarbage("count") - heap)
			if not ok then geterrorhandler()(err) end
		end
		return
	end
	for i = 1, #onMap do
		local ok, err = pcall(onMap[i], why)
		if not ok then geterrorhandler()(err) end
	end
end
local function MapChanged(why)
	local tell = tellers[why]
	if not tell then
		tell = Shy.Clocked("maps: the map's " .. tostring(why) .. ", told every addon", Tell)
		tellers[why] = tell
	end
	tell(why)
end
function Maps.OnMap(fn)
	onMap[#onMap + 1] = fn
	onMapBy[fn] = Shy.AddonOf(2)
	if hooked then return end
	hooked = true
	-- ShyMaps' view reports map changes itself, so the game's are ignored while it's in use.
	local function Game(why)
		if not View() then MapChanged(why) end
	end
	-- The game sets the new map's size and zoom after OnMapChanged. So this checks again next frame, and calls the
	-- listeners a second time only if something changed.
	local told = {}
	local function Measure()
		local canvas = WorldMapFrame:GetCanvas()
		return WorldMapFrame:GetMapID(), WorldMapFrame:GetCanvasScale(), canvas:GetWidth(), canvas:GetHeight()
	end
	local function Settled()
		if View() then return end
		local map, scale, w, h = Measure()
		if map == told.map and scale == told.scale and w == told.w and h == told.h then return end
		MapChanged("map")
	end
	hooksecurefunc(WorldMapFrame, "OnMapChanged", function()
		if View() then return end
		told.map, told.scale, told.w, told.h = Measure()
		MapChanged("map")
		C_Timer.After(0, Settled)
	end)
	hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", function() Game("scale") end)
	hooksecurefunc(WorldMapFrame, "OnCanvasSizeChanged", function() Game("size") end)
	WorldMapFrame:HookScript("OnShow", function() Game("map") end)
end

-- If this returns nil, draw everything.
function Maps.Seen(margin)
	local view = View()
	local left, right, top, bottom
	if view then
		if not view.Shown then return nil end
		left, right, top, bottom = view.Shown()
	else
		local rect = WorldMapFrame:IsShown() and WorldMapFrame:GetViewRect()
		if type(rect) ~= "table" then return nil end
		left, right, top, bottom = rect:GetLeft(), rect:GetRight(), rect:GetTop(), rect:GetBottom()
	end
	if not (left and right > left and bottom > top) then return nil end
	margin = margin or 0
	local across, down = (right - left) * margin, (bottom - top) * margin
	return left - across, right + across, top - down, bottom + down
end

-- Everything on the canvas moves with a pan, so this is only for addons that draw just the part in view (Seen). It runs
-- every frame of a pan: compare, return early, and create nothing.
local onPan, panHooked = {}, false
local Panned = Shy.Clocked("maps: a pan, told every addon", function()
	for i = 1, #onPan do
		local ok, err = pcall(onPan[i])
		if not ok then geterrorhandler()(err) end
	end
end)
function Maps.OnPan(fn)
	onPan[#onPan + 1] = fn
	if panHooked then return end
	panHooked = true
	hooksecurefunc(WorldMapFrame, "OnCanvasPanChanged", function()
		if not View() then Panned() end
	end)
end

-- ShyMaps' view reports every frame of a zoom. If the listeners take over SHARE milliseconds together, they're called
-- less often, so the zoom stays smooth, and always once more when it stops.
--
-- It has stopped when a whole frame passed without a report. `owing.seen` is when `owing` last ran. One frame isn't
-- enough, because `owing` can run before or after the view does.
local SHARE = 3
local FRAME = 1 / 60
-- How long the last call took (ms), when it was, and when the view last reported.
local scaleCost, scaleAt, scaleAsked = 0, 0, 0
local owing = CreateFrame("Frame")   -- shown while the listeners still need a call
owing:Hide()
local function TellScale()
	owing:Hide()
	local from = debugprofilestop()
	MapChanged("scale")
	scaleCost, scaleAt = debugprofilestop() - from, GetTime()
end
local function Wait()
	return scaleCost > SHARE and (scaleCost / SHARE - 1) * FRAME or 0
end
owing:SetScript("OnUpdate", function(self)
	local now = GetTime()
	if now - scaleAt >= Wait() or (self.seen and scaleAsked < self.seen) then
		TellScale()
	else
		self.seen = now
	end
end)
local function Scaled()
	scaleAsked = GetTime()
	if scaleAsked - scaleAt >= Wait() then
		TellScale()
	elseif not owing:IsShown() then
		owing.seen = nil
		owing:Show()
	end
end

-- ShyMaps loads after ShyCore, or during play.
local viewHooked
local function HookView()
	local maps = Shy.addons.Maps
	if maps and maps.OnView and not viewHooked then
		viewHooked = true
		maps:OnView(function(why)
			if why == "pan" then
				if #onPan > 0 then Panned() end
				return
			end
			if why == "use" then return end   -- SHY_MAPS, below, handles it
			if why == "close" then
				owing:Hide()
				Seat(false)
				return
			end
			if why == "scale" then
				Scaled()
				return
			end
			if why == "open" then Rehome() end
			owing:Hide()   -- this call covers the zoom too
			MapChanged(why)
			-- Hidden layers skipped that call. They draw when they're shown.
			if why == "open" then Seat(true) end
		end)
	end
end
Shy:On("SHY_LOGIN", HookView)
Shy:On("SHY_JOINED", HookView)
Shy:On("SHY_MAPS", function(on)
	Rehome()
	-- ShyMaps' view shows them once it opens. The game's map shows them at once.
	Seat(not on)
	MapChanged("use")
end)

-- World places to map places
--
-- C_Map.GetMapPosFromWorldPos creates tables on every call. Most maps are a plain rectangle of their continent
-- (Shy.MapFrame), so their places are calculated instead, where the game has confirmed the result.
--   box[map]      { lowest north, highest north, lowest west, highest west } of every place where the game agreed with
--                 the rectangle. Inside it, places are calculated. A place outside it is asked for, and makes it bigger.
--   uneven[map]   the game disagreed once, so it's asked about every place on this map
--   seeded[map]   its corners have been checked (Seed)
--   SAME          how far apart the two may be, as a share of the map
local flat = { uneven = {}, box = {}, seeded = {}, SAME = 0.0005 }
Maps.flat = flat

function flat.Ask(map, continent, north, west)
	local v = flat.vec
	if not v then
		v = CreateVector2D(north, west)
		flat.vec = v
	elseif v.SetXY then
		v:SetXY(north, west)
	else
		v.x, v.y = north, west
	end
	local _, spot = C_Map.GetMapPosFromWorldPos(continent, v, map)
	if not spot then return nil end
	return spot:GetXY()
end

-- Returns the map's rectangle { continent, north, west, height, width }, or nil if places on it can't be calculated.
function flat.Frame(map, continent)
	if flat.uneven[map] then return nil end
	local frame = Shy.MapFrame(map)
	if frame and frame[1] == continent and frame[4] ~= 0 and frame[5] ~= 0 then return frame end
end

function flat.Within(map, north, west)
	local box = flat.box[map]
	return box ~= nil and north >= box[1] and north <= box[2] and west >= box[3] and west <= box[4]
end

-- Asks the game about a place and compares. Returns true if they agree, false if not (the map is then uneven), or nil
-- if the game has no answer. Then the game's x, y.
function flat.Hold(map, continent, north, west, frame)
	local x, y = flat.Ask(map, continent, north, west)
	if not x then return nil end
	if math.abs((west - frame[3]) / frame[5] - x) > flat.SAME or math.abs((north - frame[2]) / frame[4] - y) > flat.SAME then
		flat.uneven[map], flat.box[map] = true, nil
		return false, x, y
	end
	local box = flat.box[map]
	if not box then
		flat.box[map] = { north, north, west, west }
	else
		if north < box[1] then box[1] = north elseif north > box[2] then box[2] = north end
		if west < box[3] then box[3] = west elseif west > box[4] then box[4] = west end
	end
	return true, x, y
end

-- Checks two opposite corners, the first time a map is used. If both agree, the box is the whole map.
function flat.Seed(map, continent, frame)
	flat.seeded[map] = true
	if flat.Hold(map, continent, frame[2], frame[3], frame) then
		flat.Hold(map, continent, frame[2] + frame[4], frame[3] + frame[5], frame)
	end
end

function Maps.ToMap(map, continent, north, west)
	if not map or not continent then return nil end
	local frame = flat.Frame(map, continent)
	if frame and not flat.seeded[map] then
		flat.Seed(map, continent, frame)
		frame = flat.Frame(map, continent)
	end
	if not frame then return flat.Ask(map, continent, north, west) end
	if flat.Within(map, north, west) then return (west - frame[3]) / frame[5], (north - frame[2]) / frame[4] end
	local _, x, y = flat.Hold(map, continent, north, west, frame)
	return x, y
end

-- Fills xs and ys with the points of a line, or false for a point the game has no place for. On a rectangular map only
-- the line's outermost points are checked with the game, because the box around them covers the rest.
-- bare: if the whole line can be calculated, xs and ys stay as they are, and it returns the map's rectangle: north,
-- west, height, width. A point is then ((its west - west) / width, (its north - north) / height). Saves filling two
-- long lists.
function Maps.LineToMap(map, continent, norths, wests, count, xs, ys, bare)
	local frame = map and continent and count > 0 and flat.Frame(map, continent)
	if frame and not flat.seeded[map] then
		flat.Seed(map, continent, frame)
		frame = flat.Frame(map, continent)
	end
	if frame then
		local lowN, highN, lowW, highW = 1, 1, 1, 1
		for i = 2, count do
			local north, west = norths[i], wests[i]
			if north < norths[lowN] then lowN = i elseif north > norths[highN] then highN = i end
			if west < wests[lowW] then lowW = i elseif west > wests[highW] then highW = i end
		end
		local even = true
		for turn = 1, 4 do
			local i = turn == 1 and lowN or turn == 2 and highN or turn == 3 and lowW or highW
			if not flat.Within(map, norths[i], wests[i]) then
				even = flat.Hold(map, continent, norths[i], wests[i], frame)
				if not even then break end
			end
		end
		if even then
			local north, west, tall, wide = frame[2], frame[3], frame[4], frame[5]
			if bare then return north, west, tall, wide end
			for i = 1, count do xs[i], ys[i] = (wests[i] - west) / wide, (norths[i] - north) / tall end
			return
		end
	end
	if not (map and continent) then
		for i = 1, count do xs[i], ys[i] = false, false end
		return
	end
	if not flat.Frame(map, continent) then
		for i = 1, count do
			local x, y = flat.Ask(map, continent, norths[i], wests[i])
			xs[i], ys[i] = x or false, y or false
		end
		return
	end
	for i = 1, count do
		local x, y = Maps.ToMap(map, continent, norths[i], wests[i])
		xs[i], ys[i] = x or false, y or false
	end
end

-- The game only gives your position on a map you're on. ShyMaps can show the zone next to yours with you still in view,
-- so on zones and continents your place is calculated from Shy.Here. Other maps, like dungeons, use the game's answer.
local you = { straight = {} }   -- map -> whether it can be calculated, checked with the game once
function you.Straight(map, continent, north, west, x, y)
	if Shy.here.loose[map] then return false end
	local known = you.straight[map]
	if known == nil then
		local info = Shy.MapInfo(map)
		local kind = info and info.mapType
		if kind ~= Enum.UIMapType.Zone and kind ~= Enum.UIMapType.Continent then
			known = false
		else
			-- Always the game's answer, never ToMap's, because this checks the calculation.
			local gx, gy = flat.Ask(map, continent, north, west)
			if not gx then return false end   -- not saved, so it's checked again next time
			known = math.abs(gx - x) <= flat.SAME and math.abs(gy - y) <= flat.SAME
		end
		you.straight[map] = known
	end
	return known
end

-- seen: nil if you're further off the map than Maps.Beyond. For lines from you, which make sense on the zone next to
-- yours but not across the continent.
function Maps.You(map, seen)
	if not map then return nil end
	local continent, north, west = Shy.Here()
	local frame = continent and Shy.MapFrame(map)
	if frame and frame[1] == continent and frame[4] ~= 0 and frame[5] ~= 0 then
		local x, y = (west - frame[3]) / frame[5], (north - frame[2]) / frame[4]
		if you.Straight(map, continent, north, west, x, y) then
			if seen then
				local past = Maps.Beyond()
				if x < -past or x > 1 + past or y < -past or y > 1 + past then return nil end
			end
			return x, y
		end
	end
	local position = C_Map.GetPlayerMapPosition(map, "player")
	if not position then return nil end
	local x, y = position:GetXY()
	-- The game returns 0, 0 for a map you aren't on.
	if x == nil or issecretvalue(x) or issecretvalue(y) or (x <= 0 and y <= 0) then return nil end
	return x, y
end

-- Marks
--
-- A mark is a round dark plate with a ring and a sign in one color. Lit, the plate is in the color, with a glow, and
-- the sign is dark.
--   Shy.Maps.Mark(parent, size) -> mark
--   mark:Set(sign, color, lit, ink)
--        sign: a key of Maps.SIGNS or Shy.Hover.GLYPHS, a subject with a painted icon (Shy.Art), nil for an empty plate,
--        or { sheet, cell, cols, rows, subject } for another addon's sheet, with mipmaps. `subject`'s painted icon is used
--        first if there is one. Painted icons have no plate and keep their colors.
--        { display = id }: the portrait of a creature, by its display ID, inside the ring.
--        color: a table or a function, like Theme.Accent. ink: the sign's color, if it's different.
-- The art is Mark.blp, a sheet of 64 px cells.
local SHEET = Shy.MEDIA .. "Mark"
local GLYPH_SHARE = 0.56     -- a Shy.Hover glyph's size, as a share of the mark's
local PORTRAIT_SHARE = 0.88  -- a portrait's size, as a share of the mark's
local COLS, ROWS = 8, 4
local CELL = { badge = 0, lit = 1, ring = 2, bloom = 3, flight = 4, sail = 5, tram = 6, zeppelin = 7, shut = 8, open = 9,
	pin = 10 }
local DIGIT = 11             -- the cell of "0"; 1 to 9 follow
-- "zeppelin" is for the airboat too. Their colors are in Shy.Theme.TRAVEL.
Maps.SIGNS = { flight = true, sail = true, tram = true, zeppelin = true }
local BLOOM_SCALE = 1.6      -- the glow's texture, relative to the mark
local LIT_BEZEL, LIT_BLOOM = 0.45, 0.25   -- how much paler than its color a lit mark's ring and glow are
local GRAPHITE = Theme.MARK.graphite      -- the sign on a lit plate
local WHITE = { 1, 1, 1 }

local function CellAt(texture, cell)
	local col, row = cell % COLS, math.floor(cell / COLS)
	texture:SetTexCoord(col / COLS, (col + 1) / COLS, row / ROWS, (row + 1) / ROWS)
	texture:Show()
end

local function Cell(texture, name)
	CellAt(texture, CELL[name])
end

function Maps.Mark(parent, size)
	local mark = CreateFrame("Frame", nil, parent)
	mark:SetSize(size, size)
	local bloom = mark:CreateTexture(nil, "BACKGROUND")
	bloom:SetPoint("CENTER")
	bloom:SetSize(size * BLOOM_SCALE, size * BLOOM_SCALE)
	local glyphed = false        -- shows a Shy.Hover glyph (GLYPH_SHARE)
	local pictured = false       -- shows a painted icon, with that icon's glow
	local sign
	mark:SetScript("OnSizeChanged", function(_, width)
		if pictured then
			bloom:SetSize(width / Shy.Art.glow, width / Shy.Art.glow)
		else
			bloom:SetSize(width * BLOOM_SCALE, width * BLOOM_SCALE)
		end
		if glyphed then sign:SetSize(width * GLYPH_SHARE, width * GLYPH_SHARE) end
	end)
	local plate = mark:CreateTexture(nil, "BORDER")
	plate:SetAllPoints()
	local face = mark:CreateTexture(nil, "BORDER", nil, 1)
	face:SetAllPoints()
	local bezel = mark:CreateTexture(nil, "BORDER", nil, 3)
	bezel:SetAllPoints()
	sign = mark:CreateTexture(nil, "ARTWORK")
	sign:SetAllPoints()
	for _, region in ipairs({ bloom, plate, face, bezel }) do UI.Mipped(region, SHEET) end
	local portrait   -- created for the first mark that needs it
	function mark:Set(name, color, lit, ink)
		local display = type(name) == "table" and name.display or nil
		if portrait then portrait:SetShown(display ~= nil) end
		if display then
			if not portrait then
				-- Above the plate and below the ring, which covers the portrait's edge.
				portrait = mark:CreateTexture(nil, "BORDER", nil, 2)
				portrait:SetPoint("CENTER")
			end
			if portrait.display ~= display then
				portrait.display = display
				SetPortraitTextureFromCreatureDisplayID(portrait, display)
			end
			portrait:SetSize(mark:GetWidth() * PORTRAIT_SHARE, mark:GetWidth() * PORTRAIT_SHARE)
			name = nil
		end
		if type(name) == "table" then name = name.subject and Shy.Art.File(name.subject) and name.subject or name end
		if type(name) == "string" and Shy.Art.File(name) then
			pictured, glyphed = true, false
			plate:Hide()
			face:Hide()
			bezel:Hide()
			sign:ClearAllPoints()
			sign:SetAllPoints()
			UI.Tint(sign, WHITE, 1)
			Shy.Art.Set(sign, name)
			sign:Show()
			if lit then
				UI.Mipped(bloom, Shy.Art.Glow(name))
				bloom:SetTexCoord(0, 1, 0, 1)
				bloom:SetSize(mark:GetWidth() / Shy.Art.glow, mark:GetWidth() / Shy.Art.glow)
				UI.Tint(bloom, color, 1)
				bloom:Show()
			else
				bloom:Hide()
			end
			return
		end
		if pictured then
			pictured = false
			UI.Mipped(bloom, SHEET)
			bloom:SetSize(mark:GetWidth() * BLOOM_SCALE, mark:GetWidth() * BLOOM_SCALE)
		end
		UI.Tint(plate, WHITE, 1)
		Cell(plate, "badge")
		if lit then
			UI.Tint(face, color, 1)
			Cell(face, "lit")
			UI.Tint(bezel, Pale(color, LIT_BEZEL), 1)
			UI.Tint(bloom, Pale(color, LIT_BLOOM), 1)
			Cell(bloom, "bloom")
			UI.Tint(sign, ink or GRAPHITE, 1)
		else
			face:Hide()
			bloom:Hide()
			UI.Tint(bezel, color, 1)
			UI.Tint(sign, ink or color, 1)
		end
		Cell(bezel, "ring")
		sign:ClearAllPoints()
		if name == nil then
			glyphed = false
			sign:Hide()
		elseif type(name) == "table" then
			glyphed = false
			UI.Mipped(sign, name.sheet)
			sign:SetAllPoints()
			local col, row = name.cell % name.cols, math.floor(name.cell / name.cols)
			sign:SetTexCoord(col / name.cols, (col + 1) / name.cols, row / name.rows, (row + 1) / name.rows)
			sign:Show()
		elseif CELL[name] then
			glyphed = false
			UI.Mipped(sign, SHEET)
			sign:SetAllPoints()
			Cell(sign, name)
		else
			glyphed = true
			local width = mark:GetWidth() * GLYPH_SHARE
			sign:SetPoint("CENTER")
			sign:SetSize(width, width)
			Shy.Hover.Glyph(sign, name, width)
			sign:Show()
		end
	end
	return mark
end

-- The arrow of a group you can fold (UI.GroupHead, the quest list's zones).
--   local fold = UI.FoldMark(parent, size)
--   fold:Set("open" | "shut")
--   fold:SetHovered(on)     lights it in the accent color. The caller handles the mouse.
local FOLD_STEEL, FOLD_SIGN = Theme.MARK.steel, Theme.MARK.white
function UI.FoldMark(parent, size)
	local mark = Maps.Mark(parent, size)
	local paint, state, hovered = mark.Set, "shut", false
	local function Draw()
		if hovered then
			paint(mark, state, Theme.Accent, true, UI.colors.onAccent)
		else
			paint(mark, state, FOLD_STEEL, false, FOLD_SIGN)
		end
	end
	function mark:Set(open)
		state = (open == "open") and "open" or "shut"
		Draw()
	end
	function mark:SetHovered(on)
		hovered = on and true or false
		Draw()
	end
	Draw()
	return mark
end

-- A map pin with a number, 0 to 99.
--   local mark = UI.NumberMark(parent, size, opts)
--       opts.round    a round plate instead of a pin
--       opts.tipped   for a map: the pin's tip is at the mark's middle, and the mouse area moves up to its head
--   mark:Set(n, lit, color, ink)   color, ink: the lit pin's and its number's (default: the accent and
--       UI.colors.onAccent). Unlit ones are always gray. Cheap to call again with the same values.
--   mark.number, mark.lit          what it shows
UI.NUMBER = Theme.MARK
-- Measured from the art, as shares of a cell:
--   tip, head         how far the pin's tip is below the cell's middle, and its head's middle above it
--   scale             a number's size on the pin
--   side              the empty space on each side of the head
--   gap, fit, most    for two digits: the space between them, the width they share, and their biggest size
--   ink               each digit's width
local NUMBER = { tip = 0.46, head = 0.14, scale = 0.78, side = 0.12, gap = 0.045, fit = 0.58, most = 0.92,
	ink = { [0] = 0.404, 0.359, 0.393, 0.395, 0.420, 0.393, 0.400, 0.389, 0.412, 0.400 } }

function UI.NumberMark(parent, size, opts)
	opts = opts or {}
	local round = opts.round == true
	local mark = CreateFrame("Frame", nil, parent)
	mark:SetSize(size, size)
	local lift = (not round and opts.tipped) and NUMBER.tip or 0   -- the texture's middle above the mark's
	local head = round and 0 or NUMBER.head                         -- the number's middle above the texture's
	local bloom = mark:CreateTexture(nil, "BACKGROUND")
	local plate = mark:CreateTexture(nil, "BORDER")
	local face = mark:CreateTexture(nil, "BORDER", nil, 1)
	local bezel = mark:CreateTexture(nil, "BORDER", nil, 2)
	local digits = { mark:CreateTexture(nil, "ARTWORK"), mark:CreateTexture(nil, "ARTWORK") }
	for _, t in ipairs({ plate, face, bezel }) do
		t:SetPoint("CENTER", mark, "CENTER", 0, lift * size)
		t:SetSize(size, size)
	end
	bloom:SetPoint("CENTER", plate, "CENTER")
	bloom:SetSize(size * BLOOM_SCALE, size * BLOOM_SCALE)
	face:Hide()
	bezel:Hide()
	bloom:Hide()
	if opts.tipped and not round then
		local up = lift * size
		mark:SetHitRectInsets(NUMBER.side * size, NUMBER.side * size, -up, up)
	end
	for _, region in ipairs({ bloom, plate, face, bezel, digits[1], digits[2] }) do UI.Mipped(region, SHEET) end
	local cellOf = {}            -- texture -> the cell it shows
	local function Show(texture, cell)
		if cellOf[texture] ~= cell then
			cellOf[texture] = cell
			CellAt(texture, cell)
		else
			texture:Show()
		end
	end
	-- share: its size. offset: how far right of the middle. Both as shares of the mark.
	local function Digit(i, d, ink, share, offset)
		local t = digits[i]
		t:ClearAllPoints()
		t:SetPoint("CENTER", mark, "CENTER", offset * size, (lift + head) * size)
		t:SetSize(size * share, size * share)
		UI.Tint(t, ink, 1)
		Show(t, DIGIT + d)
	end

	local was = {}
	function mark:Set(n, lit, color, ink)
		n = math.max(0, math.min(99, math.floor(tonumber(n) or 0)))
		lit = lit and true or false
		color = lit and (color or Theme.Accent) or nil
		ink = lit and (ink or UI.colors.onAccent) or UI.NUMBER.white
		if was.n == n and was.lit == lit and was.color == color and was.ink == ink then return end
		was.n, was.lit, was.color, was.ink = n, lit, color, ink
		self.number, self.lit = n, lit
		if round then
			UI.Tint(plate, WHITE, 1)
			Show(plate, CELL.badge)
			if lit then
				UI.Tint(face, color, 1)
				Show(face, CELL.lit)
				UI.Tint(bezel, Pale(color, LIT_BEZEL), 1)
				UI.Tint(bloom, Pale(color, LIT_BLOOM), 1)
				Show(bloom, CELL.bloom)
			else
				face:Hide()
				bloom:Hide()
				UI.Tint(bezel, UI.NUMBER.steel, 1)
			end
			Show(bezel, CELL.ring)
		else
			UI.Tint(plate, lit and color or UI.NUMBER.slate, 1)
			Show(plate, CELL.pin)
		end
		local scale = round and 1 or NUMBER.scale
		if n < 10 then
			Digit(1, n, ink, scale, 0)
			digits[2]:Hide()
			return
		end
		local tens, ones = math.floor(n / 10), n % 10
		local inkT, inkO = NUMBER.ink[tens], NUMBER.ink[ones]
		local width = inkT + NUMBER.gap + inkO
		local share = math.min(NUMBER.most, NUMBER.fit / width) * scale
		Digit(1, tens, ink, share, (-width / 2 + inkT / 2) * share)
		Digit(2, ones, ink, share, (width / 2 - inkO / 2) * share)
	end
	return mark
end

-- Your body
--
-- The skull that shows where your body is while you're a ghost, the same on both maps.
--   Shy.Maps.Body(parent, size) -> body     place its middle on the body's position. Has .skull, .eyes and .shade.
--   Shy.Maps.BodyReach(dx, dy) -> share     how far the skull reaches from the middle in a direction (length 1, y up),
--                                           as a share of its size
--   Shy.Maps.Clear(far, touch) -> alpha     for any mark: 1 while your arrow is `touch` away or more (where their edges
--                                           meet), down to 0 before their middles meet
--   Shy.Maps.SPIRIT                         the spirit healer's icon
--
-- On the minimap the game draws a gravestone at your body, and addons can't hide it. So the skull is drawn to cover it.
-- Shares are of the skull's size:
--   bone, color        the tints of the skull and of the eyes (the game's red for "Corpse")
--   half               how far it reaches, roughly the same on every side
--   stone              the skull's smallest size that covers the gravestone, in the gravestone's texels
--   sink               how far the art is moved down
--   dome, jaw          two circles around the skull: { how far up the middle is, radius }
--   shade, wide, drop  the shadow's color, its size, and how far down it is
--   gone               for Clear: the alpha is 0 at this share of `touch`
--   blood              the color of the trail to your body, on every theme. `plain`: it stays this color on water,
--                      because mixed with blue it turns gray.
Maps.BODY = { bone = { 1.00, 0.97, 0.90 }, color = { 1.00, 0.20, 0.20 }, half = 0.45, stone = 24, sink = 0.06,
	dome = { 0.09, 0.38 }, jaw = { -0.215, 0.335 },
	shade = { 0.02, 0.02, 0.03, 0.4 }, wide = 1.45, drop = 0.06, gone = 0.4,
	blood = { 0.46, 0.02, 0.03, gleam = { 0.72, 0.06, 0.05 }, plain = true } }

Maps.SPIRIT = Shy.Art.File("spirit")

-- Pin sizes
--
-- The longer side of what you see, not of the texture. Measured from the game's pins, so ours are the same size.
--   map: on the world map at its widest zoom, in the window's units. Pins grow to `grow` times this at the closest, like
--   the game's.
--     glyph     a place or a service
--     quest     a quest to take, do or hand in
--     number    a numbered stop
--     door      a dungeon's entrance
--     flight    a flight master
--     spirit    a spirit healer
--     body      your body
--     way       a place you're being sent to
--     badge     the smallest size for the small icon on a numbered pin
--   mini: on the minimap, in pixels at scale 1. The game's sizes there aren't in its files, so these are chosen by eye.
Maps.MARKER = {
	grow = 1.2,
	map = { glyph = 16, quest = 20, number = 20, door = 21, flight = 19, spirit = 16, body = 18, way = 22, badge = 10 },
	mini = { glyph = 14, quest = 14, number = 16, door = 14, flight = 14, spirit = 14, body = 14, way = 14, badge = 10 },
}

function Maps.Body(parent, size)
	local look = Maps.BODY
	local body = CreateFrame("Frame", nil, parent)
	body:SetSize(size, size)
	local sink = -size * look.sink
	local shade = body:CreateTexture(nil, "BACKGROUND")
	shade:SetTexture(Shy.MEDIA .. "Glow")
	shade:SetPoint("CENTER", 0, sink - size * look.drop)
	shade:SetSize(size * look.wide, size * look.wide)
	shade:SetVertexColor(look.shade[1], look.shade[2], look.shade[3], look.shade[4])
	local skull = body:CreateTexture(nil, "ARTWORK")
	skull:SetSize(size, size)
	skull:SetPoint("CENTER", 0, sink)
	UI.Mipped(skull, Shy.MEDIA .. "Body")
	UI.Tint(skull, look.bone, 1)
	local eyes = body:CreateTexture(nil, "ARTWORK", nil, 1)
	eyes:SetAllPoints(skull)
	UI.Mipped(eyes, Shy.MEDIA .. "BodyEyes")
	UI.Tint(eyes, look.color, 1)
	body.skull, body.eyes, body.shade = skull, eyes, shade
	return body
end

function Maps.BodyReach(dx, dy)
	local dome, jaw = Maps.BODY.dome, Maps.BODY.jaw
	return math.max(dome[2] + dome[1] * dy, jaw[2] + jaw[1] * dy)
end

function Maps.Clear(far, touch)
	local gone = Maps.BODY.gone
	local share = (far / touch - gone) / (1 - gone)
	return share <= 0 and 0 or share >= 1 and 1 or share
end
