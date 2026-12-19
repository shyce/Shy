-- Shy.Maps: lines on the world map and the minimap, for every addon that draws there.
--
-- A pen draws on one map: on a frame of the world map's canvas (from its top left, y down, in canvas
-- units) or on the minimap (from its middle, y up). pen.unit is one screen pixel at the world map's size,
-- in the pen's units: every thickness below is in those pixels, so a line keeps its look at any zoom.
--
--   Shy.Maps.Pen(owner, point, anchor, down, over) -> pen
--        owner: the frame its lines are made on; point, anchor: what positions are measured from;
--        down: y grows downward (the world map); over: its strokes go over those of other pens on the
--        same frame
--   Shy.Maps.Begin(pen, unit), Shy.Maps.Finish(pen)       -- a pen's strokes are laid between the two
--   Shy.Maps.Segment(pen, ax, ay, bx, by, thick, alpha, color, depth) -> which of its lines is lit
--        one straight piece: `color` (moonlight, Maps.LIGHT, for none) over a soft shadow, on a soft halo of the color.
--        depth: the level it runs on: 0 the ground, down to -1 under it (its edge melting into a glow of its
--        color: Maps.BELOW), up to 1 a level over it (broader, over a wider shadow), by degrees between
--        pen.quiet: the pen's plain strokes have no halo (a quiet line: the halo is a lit one's)
--   Shy.Maps.Ribbon(pen, xs, ys, count, color)            -- a ribbon through count points, wide and bright at
--        the first and fine at the last, in `color` (the trail's, Maps.TrailColor, for none) in a crisp dark case
--        (Maps.CASE);
--        xs.depth[i]: point i's level;
--        xs.fall[i], xs.water[i]: how much of the stretch ending at point i is a slowed fall or crosses
--        water (swum or walked on), 0 to 1 (Maps.AIR)
--   Shy.Maps.Start(pen, x, y, head [, toward]) -> stray    -- a trail laid once (on a plate that slides) begins
--        where the player at (x, y) now is, clear of a circle `head` round them: the pieces behind are out of
--        sight, the first cut short. Off it, a trail with a link leads on from where they stand (see "Start").
--        toward: the point of it they walk toward, where the caller knows better. Returns how far the player
--        has strayed from it (a journey: lay it again past a little)
--   pen.link: a pen of the trail's own for the piece that leads to it from off it; pen.far: the furthest
--        that piece runs, in pen units
--   pen.arrow = { x, y, scale }: the trail starts on the minimap's player arrow, not on the `head` circle
--        (see Maps.ARROW). Shy.Maps.ArrowReach(arrow, ux, uy) -> how far the arrow's outline is from its centre
--   Shy.Maps.Link(pen, ax, ay, bx, by, color, from, to, depth)   -- one piece of a trail by itself, however long
--   pen.mask: a mask texture every region the pen makes is masked by (the minimap's round rim)
--   Shy.Maps.TrailColor() -> r, g, b                      -- the trail's color: the theme's accent, as it is now
--   Shy.Maps.LIGHT                                        -- moonlight: a journey's, or a stroke's, given no color
--   Shy.Maps.Trim(xs, ys, count, head, tail) -> count     -- cut `head` off a line's start and `tail` off its end
--   Shy.Maps.Smooth(flat, bend) -> line                   -- a smooth line through world points (flat: north, west,
--        ...), as a flight or a ship follows one: { north, west, n, along (yards to each), point }
--   Shy.Maps.Nearest(line, north, west, from, to) -> i, yards   -- the point of a line nearest a place
--   Shy.Maps.Within(ax, ay, bx, by, square, edge)         -- the part of a segment inside the minimap (points as
--        shares of its range): x1, y1, x2, y2, and whether the far end was cut; nil when none is inside.
--        edge: Maps.EDGE (where a pin waits at the rim, the default) or Maps.RIM (a line with no pin at its end)
--   Shy.Maps.RimMask(mask, radius, square)                -- shape a mask texture to the minimap's rim, its edge a
--        soft fade (set it on a pen's .mask: every line on the minimap melts away at the rim)
--   Shy.Maps.Mini(view) -> view or nil                   -- the minimap now: reach (yards to its rim), radius,
--        continent, north, west (where the player is), sin, cos (its turn), square; nil while unknown
--   Shy.Maps.OnMini(view, north, west) -> x, y            -- a place on the minimap, as shares of its range
--   Shy.Maps.MapLayer(above) -> frame                     -- a frame over the world map's canvas, at the level
--        of the game's quest pins (+ above)
--   Shy.Maps.LineLayer(above) -> frame                    -- one for lines and lit ground: over the land, under
--        every marker that stands on the map (the map's own and the pins)
--   Shy.Maps.Open(map) -> opened                          -- the map you use opened on `map`: ShyMaps' window
--        while ShyMaps is on (its :ShowMap), else the game's (not in a fight: the game's map is not ours to open)
--   Shy.Maps.Hush(who, on)                                -- every addon's layers out of sight while any `who` hushes
--        them (ShyMaps inside an instance), back as the last lets go
--   Shy.Maps.MapScale() -> unit, grow                     -- one screen pixel in canvas units, and the growth
--        with zoom ShyQuest's pins have
--   Shy.Maps.OnMap(fn)                                    -- fn() when the world map opens, changes map, zoom or size
--   Shy.Maps.OnPan(fn)                                    -- fn() at each step of a pan (cheap work only: see OnPan)
--   Shy.Maps.Seen(margin) -> left, right, top, bottom     -- the part of the shown map in view, in shares, grown by
--        `margin` times its own size on every side (nil: nothing shown)
--   Shy.Maps.Lead(who, continent, north, west [, line, first, last]), Shy.Maps.Led()   -- where you are led, for
--        a map that looks ahead (see "Where you are led")
--   Shy.Maps.ToMap(map, continent, north, west) -> x, y   -- a place as shares of a map (beyond 0-1 off it)
--   Shy.Maps.LineToMap(map, continent, norths, wests, count, xs, ys[, bare])   -- a line's points likewise, into
--        xs and ys (false where one has no place), without asking the game of each; bare: the map's rectangle
--        instead, where the whole line lies on it as one
--   Shy.Maps.You(map, seen) -> x, y                       -- where you stand as shares of a map, past its edges too;
--        nil where the map is no part of the world you are in. seen: nil too where its window can't show you
--   Shy.Maps.Mark(parent, size) -> mark                   -- the family's mark on a map (see "Marks");
--        mark:Set(sign, color, lit), sign one of Shy.Maps.SIGNS
--   Shy.Maps.Body(parent, size) -> body                   -- the mark of where your body lies (see "Your body")
--   Shy.Maps.Clear(far, touch) -> alpha                   -- how strongly a mark shows as your arrow comes over it
--   Shy.Maps.MARKER                                       -- how big a marker stands on each map, by its class
--        (see "Marker sizes"): every addon sizes its pins from it, so they stand as large as the game's beside them
--   Shy.Maps.TRAIL                                       -- the ribbon's look (thicknesses, gleam)
--   Shy.Maps.DEPTH                                        -- how a stroke off the ground looks
--   Shy.Maps.Tag(pen, tag)                                -- the strokes laid from now on are `tag`'s (nil: no one's)
--   Shy.Maps.Hit(pen, x, y, reach) -> tag                 -- the tag of the stroke nearest (x, y) (in the pen's units,
--        as strokes are laid), if its edge is within `reach`; nil for none. Lines take no mouse: this is how
--        the line under the mouse is found. A trail's link is its trail's (its tag); what Start put out of
--        sight is nobody's
--
-- A pen keeps its lines and reuses them stroke after stroke: lay every stroke of a pen between Begin and
-- Finish each time anything moves (Finish hides what this round didn't use). Several ribbons may share a
-- pen. Nothing on a pen moves by itself: once laid, a pen costs nothing until it is laid again.

local UI = Shy.UI

local Maps = {}
Shy.Maps = Maps

local AREA = Shy.MEDIA .. "Area"
-- Crisp strokes. The Stroke texture holds `count` cross-sections side by side (`texels` each, `wide` in all),
-- band k for a stroke `from` * (`to` / `from`) ^ ((k - 1) / (count - 1)) screen pixels across its texture:
-- solid, an edge one screen pixel wide, half a pixel clear past it. A stroke wears the band for its width on
-- screen, so its edge fades over one pixel at any width, scale or zoom: sharp, and never a staircase. (An
-- edge that fades over a share of the width is under a pixel on a fine line: stepped; over a wide one: blurred.)
local BAND = { count = 32, from = 2.5, to = 48, texels = 4, wide = 128 }
BAND.step = math.log(BAND.to / BAND.from) / (BAND.count - 1)
local STROKE = Shy.MEDIA .. "Stroke"
local PAD = 2         -- screen pixels a crisp stroke's texture runs past its edges: the fade, and clear room
local CRISP = 0.75    -- a crisp stroke's edge, as a share of the width it is given (the soft strip's that it replaced)
local HALO, HALO_ALPHA = 9, 0.22   -- extra width of the soft halo round a stroke, and its alpha
-- The soft shadow under a stroke, which lets it stand off light ground as well as dark: its extra width
-- and its alpha. Soft all the way out, so it never shows as a rim (a hard one is jagged where pieces meet).
-- A fainter stroke's shadow fades faster than its color (Shade): a quiet line fades into the ground, not
-- into a dark band with a dull color down it.
local SHADE, SHADE_ALPHA = 4.5, 0.5
local function Shade(alpha)
	return SHADE_ALPHA * alpha * alpha
end
Maps.EDGE = 0.86             -- how far toward the minimap's rim a pin may sit
Maps.RIM = 0.98              -- where a line that runs on off the minimap is cut: the rim
Maps.OVER = 0.85             -- the scale of everything laid over the map's window (Maps.Over, ShyMaps' plate): the map gets the room
-- The ribbon: a tube of light in its case (Maps.CASE), so it stands off any ground whatever the color. Its
-- core's thickness at the start and the end; pieces no longer than `piece` and points no nearer than `least`;
-- its alpha at the end.
-- A long stretch is cut no finer than its look needs, so a ribbon zoomed in close is no more pieces than zoomed out:
-- where its level, fall or water changes along it, `steps` pieces over that stretch (past that a step in width or
-- shade is under a tenth of a pixel); elsewhere `even` over the whole ribbon, each narrowing along itself, so only its
-- fade steps, by a hundredth. A point is kept only where the line bends: one that stands within `bend` screen pixels of
-- the line through its neighbours is left out, so a smooth way is no more pieces than its turns need.
Maps.TRAIL = { wide = 5.4, fine = 3, piece = 9, least = 3, fade = 0.92, steps = 32, even = 8, bend = 0.25 }
-- A ribbon's case (every ribbon but a journey's): its color inked round with a crisp dark edge, which stands it
-- off any ground, light or dark, whatever the color. The edge `edge` pixels (pen units) each side and never
-- under `least` screen pixels, `ink` at `alpha`; the color's own stroke never under `core` screen pixels. Down
-- its middle a gleam, `gleam` of its width, its color `light` of the way to white at `shine`, only on a broad
-- stroke: fading in as it widens from `none` screen pixels to `full`. Under it all a soft shadow, `spread`
-- pixels wider than the case, at `shadow`. (A glow of the color round the dark edge, or a gleam down a fine
-- line, read as stripes: the line looked doubled, not crisp.)
Maps.CASE = { edge = 1.2, least = 1.25, ink = { 0.02, 0.02, 0.03 }, alpha = 0.95, core = 1.5,
	gleam = 0.34, light = 0.6, shine = 0.6, full = 7, none = 4.5, spread = 4, shadow = 0.4 }
-- A journey's look (Ribbon's `look`; Shy.Maps.Trip): in its case as a trail is (Maps.CASE), in the color of
-- its kind (a flight's, a boat's, a zeppelin's), and told from a trail at a glance: it keeps its width `wide`
-- all the way (a trail tapers), with no gleam down it.
Maps.JOURNEY = { wide = 4.6 }
-- A stroke off the ground. A level up: its halo's share gained, how much darker and wider its shadow, how
-- much broader the stroke. edge: how near the world map's edge a line to a place off the map runs, as a
-- share of the map.
Maps.DEPTH = { overHalo = 0.45, shade = 0.7, shadow = 1.5, wide = 0.2, edge = 0.004 }
-- Under the ground (a cave, a hall, a tunnel, a city's covered ways) a stroke is light seen through it: its
-- dark edge dissolves into a soft glow of its own color and the stroke itself grows paler, as though lit from
-- beneath. All by degrees as the way goes under (depth 0 to -1, eased), so a line going in at a door melts
-- into its glow and comes back out of it, one line all the way. At full depth: the edge kept at `edge` of its
-- strength (a pale color still reads on pale ground), the glow `glow` strong and `spread` pixels wider than
-- the edge, the stroke `pale` of the way to white and `thin` of its width.
Maps.BELOW = { edge = 0.25, glow = 0.42, spread = 7, pale = 0.28, thin = 0.86 }
-- A stretch of a ribbon not walked on the ground (Ribbon's xs.fall and xs.water): a fall slowed off a cliff
-- turns toward the pale of the open sky and fines down, a contrail; water crossed turns partly toward
-- the sea's glass. `share` of the way to the color, the stroke's width times `thin`.
Maps.AIR = { fall = { color = { 0.84, 0.94, 1.00 }, share = 0.85, thin = 0.6 }, water = { color = { 0.40, 0.86, 0.92 }, share = 0.55, thin = 1.12 } }

-- Where you are led
--
-- Whoever draws the way you follow says where it goes, and a map that keeps you in its middle looks ahead
-- along it. `who`: a key of the leader's own (several may lead; the one that began last is followed).
--   Shy.Maps.Lead(who, continent, north, west [, line, first, last])
--        the place led to, and the line there where the leader has one of its own (a flight's, a boat's:
--        { north = {}, west = {}, n }, from its point `first`, the next ahead of you, to `last`). With no
--        line the way is the trail kept to the place (Shy.Way.Trailed), or straight at it.
--        No continent: `who` leads nowhere now.
--   Shy.Maps.Led() -> continent, north, west, line, first, last     nil while nobody leads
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

-- A line's regions are set only where something changed: the maps lay every line again many times a
-- second, mostly as it already stands. Each region keeps what it was last given (.up, .alpha, .r, .g, .b,
-- .a); only this file shows, hides, fades or colors them.
-- The game rebuilds a region's picture where it is shown again or placed anew (Fit), and what it keeps of
-- the color and alpha then is not always what it was given (a leg's shadow came back black and solid, and
-- stayed so until a zoom placed it again). So at those two moments a region is given its color and alpha
-- over again; between them, nothing is set that already stands.
local function Up(region)
	if not region.up then
		region.up = true
		region:Show()
		-- (Back in sight: colored and faded again by whoever lays it, this round.)
		region.r, region.alpha = nil, nil
	end
end

-- The color and alpha a region was last given, given again (Fit).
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

-- Its color, through the theme (UI.Tint) whenever it changes, so a theme color still follows the accent.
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

-- A color of its own (a shadow), not the theme's.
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

-- Screen pixels a pen unit (pen.px) where its owner stands now, and a crisp stroke's room in pen units.
local function Pixels(pen)
	local per = UI.Per(pen.owner)
	if per then
		pen.px = per
		pen.pad = PAD / pen.px
	end
end

local Settle   -- (Joints, below.)
local Whole    -- (Start, below.)
local Unlink   -- (Start, below.)

function Maps.Begin(pen, unit)
	Settle(pen)
	Whole(pen)
	if pen.link then Unlink(pen) end
	Pixels(pen)
	pen.unit, pen.lines.used, pen.path, pen.trail, pen.tag = unit, 0, nil, nil, nil
	if pen.traced then pen.traced.n = 0 end
end

-- Tagged strokes: each one's ends and half its width, kept in the pen's own lists as it is laid.
function Maps.Tag(pen, tag)
	pen.tag = tag
	if tag ~= nil and not pen.traced then pen.traced = { n = 0, ax = {}, ay = {}, bx = {}, by = {}, half = {}, tag = {}, set = {} } end
end

-- (set: the piece it is, for one put out of sight.)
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

-- Moonlight, a cool white-blue: a journey's light where it is given no color of its own.
Maps.LIGHT = { 0.62, 0.78, 1.00 }

-- The trail's color: the theme's accent, as the theme has it now, so the trail follows it. Its dark case
-- (Maps.CASE) stands it off any ground. The gleam down its middle is paler: of the way to white.
local Theme = Shy.Theme
local function Toward(r, g, b, by)
	return r + (1 - r) * by, g + (1 - g) * by, b + (1 - b) * by
end
-- Maps.SetTrail({ r, g, b }): a color of its own for a while (a quest chain followed, in the chain's color); nil
-- gives it back to the accent. Whoever lays the trail lays it again to wear it.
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

-- A caller's color `by` of the way to white: a color as it was given (a table, or a function the theme reads).
local function Pale(color, by)
	if type(color) == "function" then
		return function()
			local r, g, b = color()
			return Toward(r, g, b, by)
		end
	end
	return Lighter(color, by)
end

-- A region of a line, laid where its points fall to the fraction of a pixel. Snapped to the screen's
-- pixels, as regions are unless told, a thin line at a slant is a staircase, and one that moves shimmers.
local function Unsnapped(region)
	region:SetSnapToPixelGrid(false)
	region:SetTexelSnappingBias(0)
	return region
end

-- A crisp stroke: the Stroke texture, its band chosen as it is laid (Band).
local function Crisp(texture)
	texture:SetTexture(STROKE, "CLAMP", "CLAMP")
	texture.crisp, texture.band = true, nil
	return texture
end

-- How wide a stroke's texture is laid, in pen units: a crisp one's edge (.wide) and the room for its fade.
local function Span(pen, texture)
	if texture.crisp then return texture.wide + (pen.pad or PAD) end
	return texture.wide
end

-- ... at the end of its piece (`set`): narrower where the piece narrows along itself (Taper).
local function SpanEnd(pen, set, texture)
	local far = set[1].corner[29] and texture.far
	if not far then return Span(pen, texture) end
	return texture.crisp and far + (pen.pad or PAD) or far
end

-- A crisp stroke's band, for `span` pen units across (Span) on screen.
local function Band(pen, texture, span)
	local k = math.floor(math.log(math.max(span * (pen.px or 1), BAND.from) / BAND.from) / BAND.step + 1.5)
	if k > BAND.count then k = BAND.count end
	if texture.band ~= k then
		texture.band = k
		local u = (k - 0.5) * BAND.texels / BAND.wide
		texture:SetTexCoord(u, u, 0, 1)
	end
end

-- A stroke's second line: the soft shadow under it, or (case) the crisp dark case round a ribbon.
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

-- Joints
-- A line of pieces is drawn as one band, as the game draws its quest areas. Each of a piece's strokes is
-- a texture whose four corners are set where they belong (SetVertexOffset), and where a piece starts where
-- the one before it ended, the two share their corners at the turn, on the line that halves it. Nothing
-- overlaps and nothing gaps, so a see-through line shows no seam where its pieces meet. A shared corner
-- comes in no farther along than half the shorter piece (a piece is never folded over itself) and sits no
-- more than MITER half-widths out (a hairpin's point is cut short).
local MITER = 3

-- One stroke of a piece: a texture, its corners moved where they belong (Fit).
-- corner layout: [1..8] current corners, [9..12] saved start corners (Start), [13..25] last Fit cache
-- (left, right, bottom, top, c1..c8, anchor), [26] case (0/true/false).
-- On set[1], [27..30] also hold the piece flags (turn, loose, tapered, cut) so `set` stays at 8 hash keys.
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

-- A stroke's ends across: its left and right corners at the start (from 1) or the end (from 5), half `h`
-- either side of (x, y) along the normal (nx, ny). Pen units, y up.
local function Ends(corner, from, x, y, nx, ny, h)
	corner[from], corner[from + 1], corner[from + 2], corner[from + 3] = x + nx * h, y + ny * h, x - nx * h, y - ny * h
end

-- A stroke where its corners are: its rect is the box round all four, each corner moved from that box's
-- own. Its texture's top runs down the left of its way, as a Line's does.
-- The game culls and clips a region by its rect, never by where its corners were moved: a rect smaller
-- than the stroke would take the stroke out of sight wherever the rect left the map's window or fell
-- under a pixel, however much of the stroke was on screen. So the rect holds the whole stroke, and is
-- never under a screen pixel across (pen.unit).
-- (Set only where it moved: corner[13..25] holds what it was last given.)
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

-- The last piece laid is placed only once the next one is laid (which may share its end) or the pen is
-- finished: each stroke is placed once a round. One out of sight is not placed at all: it is when a round
-- lays it in sight again. (A quiet leg's halo, never seen, was a third of what laying the leg asked of the game.)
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

-- Lay a piece's first `count` strokes (each .wide across) from a to b, joined to the piece before it when
-- it starts where that one ended.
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
			-- (A ribbon's long piece turns as the short ones it stands for would: pen.turn.)
			reach = math.min(before[1].corner[27] or before.length, pen.turn or length) / 2
		else
			-- (It turns straight back: two square ends.)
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
			-- (A piece that ends finer than it begins: each stroke's own width there, Taper.)
			Ends(corner, 5, bx, by, nx, ny, (tapered and SpanEnd(pen, set, texture) or span) / 2)
			local prior = mx and i <= before.count and before[i]
			if prior and prior.up == false then prior = nil end
			local h, s
			if prior then
				h = (SpanEnd(pen, before, prior) + span) / 4
				s = math.min(MITER, 1 / cos)
				if h * s * sin > reach then s = reach / (h * sin) end
				-- (A piece too short for the turn would bring the shared corner in under the stroke's own width,
				-- and the long piece beside it is drawn down to a point: the two keep their square ends there.)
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
	-- (The piece before, its end now known; this one once the next is laid.)
	Settle(pen)
	pen.pending = set
	set.ax, set.ay, set.bx, set.by, set.nx, set.ny, set.length, set.count = ax, ay, bx, by, nx, ny, length, count
	local s1 = set[1].corner
	s1[27], s1[28] = pen.turn or false, false
end

-- A piece's fourth stroke, over its others, made the first time it is asked for, in sight: a ribbon's
-- gleam, or a journey's core.
local function Over(pen, set, i)
	if not set[i] then set[i] = Crisp(Piece(pen, pen.sub + i - 1)) end
	-- (In sight first: Up forgets what a region back in sight was given, so it is faded and colored after.)
	Up(set[i])
	Alpha(set[i], 1)
	return set[i]
end

-- A color as it was given (a table, or a function the theme reads): r, g, b.
local function RGB(color)
	if type(color) == "function" then
		local r, g, b = color()
		return r, g, b
	end
	return color[1], color[2], color[3]
end

-- How far under the ground a stroke at `depth` is, eased (Maps.BELOW): 0 on it, 1 fully under.
local function Below(depth)
	local below = depth and depth < 0 and math.min(1, -depth) or 0
	return below * below * (3 - 2 * below)
end

-- A ribbon in its case (Maps.CASE): its color, in a crisp dark edge, with a pale gleam down its middle where
-- it is broad, on a soft shadow. Raised (depth over 0), broader on a deeper shadow. Under the ground (depth
-- under 0, Maps.BELOW) the edge melts into a glow of its color and the stroke pales. Which is lit, and how
-- many strokes it has.
-- A cased stroke's widths in pen units, for a core `thick` at `depth`: the color's stroke, its dark edge
-- either side, how far its shadow spreads past that; and how raised and how far under it is.
local function CaseWide(pen, thick, depth)
	local CASE, DEPTH, BELOW, px = Maps.CASE, Maps.DEPTH, Maps.BELOW, pen.px or 1
	local raised = depth and depth > 0 and depth or 0
	local below = Below(depth)
	local core = math.max(thick * CRISP * (1 + DEPTH.wide * raised) * (1 + (BELOW.thin - 1) * below) * pen.unit, CASE.core / px)
	local edge = math.max(CASE.edge * pen.unit, CASE.least / px)
	return core, edge, (CASE.spread * (1 + DEPTH.shadow * raised) + (BELOW.spread - CASE.spread) * below) * pen.unit, raised, below
end

-- A cased piece that ends finer than it begins: each stroke's width at its far end (.far), for a core
-- `thick` there. Lay reads them.
local function Taper(pen, set, thick, depth)
	local core, edge, spread = CaseWide(pen, thick, depth)
	set[1].far, set[2].far, set[3].far = core + 2 * edge + spread, core + 2 * edge, core
	if set[4] then set[4].far = core * Maps.CASE.gleam end
	set[1].corner[29] = true
end

local function Cased(pen, set, thick, alpha, color, depth, journey)
	local CASE, DEPTH, BELOW, px = Maps.CASE, Maps.DEPTH, Maps.BELOW, pen.px or 1
	local core, edge, spread, raised, below = CaseWide(pen, thick, depth)
	-- The soft shadow under it, turning into a glow of its color as it goes under.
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
	-- (A journey: even, its color its kind's, no gleam down it.)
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

-- How the strokes of a piece look; their widths (.wide, in pen units: a crisp one's to its edges), laid by
-- Lay. Which is lit, and how many strokes it has.
local function Dress(pen, set, thick, alpha, color, depth, look, glow, halo, bare)
	-- (Whole, as it is laid: nothing changes a stroke's alpha after.)
	if not bare then Alpha(set[1], 1) end
	Alpha(set[3], 1)
	color = color or Maps.LIGHT
	glow, halo = glow or 1, halo or color
	-- A journey: in its case as a trail is, even all the way, in its own color (Maps.JOURNEY).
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
	-- (Under the ground, Maps.BELOW: its shadow fades, its halo grows into a glow and the stroke pales.)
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

-- look: a journey's (Maps.JOURNEY): even all the way, in its case, no gleam.
-- glow: the halo this many times a plain stroke's. halo: its color, where that isn't the stroke's.
function Maps.Segment(pen, ax, ay, bx, by, thick, alpha, color, depth, look, glow, halo)
	local pool = pen.lines
	pool.used = pool.used + 1
	local set = pool[pool.used]
	if not set then
		local sub = pen.sub
		set = { Piece(pen, sub), Piece(pen, sub + 1), Piece(pen, sub + 2),
			ax = 0, ay = 0, bx = 0, by = 0, nx = 0, ny = 0, length = 0, count = 0 }
		-- Across the soft disc's middle: full along the halo's own middle, gone at its edges.
		set[1]:SetTexture(AREA)
		set[1]:SetTexCoord(0.49, 0.51, 0, 1)
		Under(set[2], look ~= nil or pen.cased == true)
		Crisp(set[3])
		pool[pool.used] = set
	end
	if pen.tag ~= nil then Trace(pen, set, ax, ay, bx, by, thick * pen.unit / 2) end
	-- (pen.quiet: a plain stroke given no glow has no halo: its first line stays out of sight.)
	if glow == nil and pen.quiet then glow = 0 end
	local bare = glow == 0 and not look and not pen.cased
	if bare then Down(set[1]) else Up(set[1]) end
	Up(set[2])
	Up(set[3])
	local lit, count = Dress(pen, set, thick, alpha, color, depth, look, glow, halo, bare)
	-- (pen.taper: the core it ends at, a link's. A piece laid plain after one is as wide all the way again.)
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

-- How much of a stretch is in the air or on water at `t` of the way along it: its own share in the middle,
-- easing over its first and last EASE to halfway toward the stretch either side, so it fades in and out.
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

-- Whether any of stretch i is in the air or on water, as Share reads it (its neighbours' ends too).
local function Aloft(list, i, count)
	return (list[i] or 0) > 0 or (i > 2 and (list[i - 1] or 0) > 0) or (i < count and (list[i + 1] or 0) > 0)
end

-- A piece's width and color where it falls or crosses water (Maps.AIR), in the pen's own color tables.
local function Air(pen, piece, i, t, thick, color, fall, water, count)
	local fell, wet = fall and Share(fall, i, t, count) or 0, water and Share(water, i, t, count) or 0
	if fell <= 0 and wet <= 0 then return thick, color end
	local AIR = Maps.AIR
	local base = color or Maps.LIGHT
	-- A color marked `plain` keeps its tint over water and in a fall. Only the width changes.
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

-- A trail's color on a pen: a caller's own, or the trail's (the theme's accent) for none, and the paler gleam
-- down it (a color's own `gleam` where it has one). Returns the color.
-- (Laid many times a second: nothing is made for a color already seen. none: no levels given, every point on the
-- ground; it stays empty, as only nil is copied into it. pales: a color function's gleam, made once.)
local KEEP = { none = {}, pales = setmetatable({}, { __mode = "k" }) }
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

-- The points a ribbon keeps where its line bends (TRAIL.bend): Douglas and Peucker's way, from each point where its
-- level, fall or water changes to the next (those are always kept). A point left out goes into its stretch: of[i] is
-- the point before it. The lists are written over in place; the new count. (BEND: lists kept from ribbon to ribbon.)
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
			-- (How far the point is from the stretch a to b: from its ends where it falls past them.)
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

-- One piece of a trail by itself, from a to b, however long: in its case and `color` (the trail's for none)
-- as a ribbon is. from, to: how far down a ribbon's taper each end is (0 as broad and bright as a ribbon
-- begins, 1 as fine as it ends). A ribbon is many short pieces, each set again when it moves. This is one.
function Maps.Link(pen, ax, ay, bx, by, color, from, to, depth)
	local TRAIL = Maps.TRAIL
	color = Wear(pen, color)
	pen.cased, pen.taper = true, TRAIL.wide + (TRAIL.fine - TRAIL.wide) * to
	Maps.Segment(pen, ax, ay, bx, by, TRAIL.wide + (TRAIL.fine - TRAIL.wide) * from, 1 + (TRAIL.fade - 1) * (from + to) / 2, color, depth)
	pen.cased, pen.taper = nil, nil
end

-- Short pieces, each a little finer and fainter than the one before. look: a journey's (Maps.JOURNEY)
-- instead: even all the way.
-- With no `color`, a trail wears the trail's color (Maps.TrailColor) in its case (CASE, TRAIL).
-- The line it was laid along is kept for Start (pen.trail, a journey's pen.path): x, y, along (pen units to
-- each point), level (each point's depth), n; of[i]: which of them the i-th point given is (a point too near
-- the last is left out), fed of them given. leadX, leadY: where its last stretch runs on to, for a line laid
-- cut short (whoever lays it says, after).
function Maps.Ribbon(pen, xs, ys, count, color, look)
	local TRAIL = Maps.TRAIL
	-- A point nearer the last one than a piece is worth drawing is left out: a line a fraction of a pixel
	-- long isn't drawn at all, and a stretch made of those (a twist seen from afar, a way on a map
	-- zoomed out) would be a gap in the ribbon.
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
	-- (A stretch left out is joined to the one after it, which then is as much fall or water as either.)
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
			-- (It still ends where it ends.)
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
	-- (Where each of a trail's pieces begins and ends along it, for Start.)
	pen.span0, pen.span1 = pen.span0 or {}, pen.span1 or {}
	-- (A journey's too, for Start, where no trail shares the pen: a trail's come first.)
	if not look or not pen.trail then pen.firstPiece = pieces + 1 end
	-- A journey: in its kind's color, or the trail's (the theme's accent) for none.
	if look then color = color or Maps.TrailColor end
	-- A trail: in its case (Maps.CASE), in the trail's color (the theme's accent) or a caller's own, with a
	-- paler gleam down it. (pen.wore: the color it was given, for its link.)
	if not look then
		pen.wore = color
		color = Wear(pen, color)
	end
	pen.cased = true
	-- The way Start follows the player along: its points, and the pixels along it to each.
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
		-- (The level changes over the pieces between two points: a way goes under by degrees.)
		local from, to = depth[i - 1] or 0, depth[i] or 0
		-- A plain stretch (its level, fall and water the same all along) is laid in as few pieces as its fade needs
		-- (TRAIL.even over the whole), each narrowing along itself as the ribbon does; a journey's, even all the
		-- way, in one. One whose look changes along it, in pieces enough for that (TRAIL.steps). Each piece still
		-- turns into the next stretch as a piece of TRAIL.piece pixels would (pen.turn).
		local plain = from == to and not (fall and Aloft(fall, i, count)) and not (water and Aloft(water, i, count))
		if parts > 1 then
			pen.turn = length / parts
			local most = TRAIL.steps
			if plain then most = look and 1 or math.max(1, math.ceil(TRAIL.even * length / whole)) end
			if parts > most then parts = most end
		else
			pen.turn = nil
		end
		-- (Each piece starts where the last ended: Segment joins them.)
		for part = 1, parts do
			local along = (sofar + length * (part - 0.5) / parts) / whole
			pieces = pieces + 1
			if look then
				Maps.Segment(pen, ax + dx * (part - 1) / parts, ay + dy * (part - 1) / parts, ax + dx * part / parts, ay + dy * part / parts,
					look.wide, 1, color, nil, look)
			elseif plain then
				-- (Its width from where it begins to where it ends: pen.taper.)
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
			-- (pen.yield: laid a piece at a time, from a coroutine, on a frame out of sight.)
			if pen.yield then pen.yield() end
		end
		sofar = sofar + length
	end
	-- (A stroke laid on the same pen after the ribbon is a plain one.)
	pen.cased, pen.turn, pen.taper = nil, nil, nil
	if not look or not pen.trail then pen.lastPiece = pieces end
end

-- Start: a trail laid once and slid under the player (on a plate) begins where the player now is.
-- Pieces behind are put out of sight, the first one left is cut short to begin there. Laid again (Begin), the
-- ribbon is whole.
-- How the player is followed along it (Start): stretches they may get on in one look (a bend is many short
-- ones), and pixels nearer the next stretch than this one that say a corner was cut. step: pixels the start
-- may lag the player before its piece is cut again: it begins `head` out from them (clear of their arrow) and
-- comes no nearer than this short of it. (Cutting a piece fits each of its strokes again, a handful of calls
-- apiece: done at every hundredth of a pixel it was most of a walking frame's cost.)
--
-- Off it (`head` or more from the stretch they walk), a trail with a link (pen.link, a pen of its own) leads on
-- from where the player stands: one piece from them to the end of that stretch, and the trail from there. The
-- stretch itself goes out of sight. Never a line back to the nearest point of it: that reads as "go back".
-- The link is one piece however long (Maps.Link), laid again once either end has moved `link` pixels, and let
-- go once they are `back` pixels inside `head` again. It runs no further than pen.far.
--
-- A pen with pen.arrow starts its trail on the minimap's player arrow instead of on a circle round the
-- player. Start then runs every time it is called, with no `step` or `link` lag:
--   on the trail    the first piece shown is bent: its start is moved to the arrow's outline, on the straight
--                   line from the arrow's centre to that piece's end. The trail is still cut on the `head` circle.
--   off the trail   the link starts on the arrow's outline. It takes over at `bent` of `head` off the trail,
--                   so the bent piece never turns more than about 45 degrees from the trail.
local WALK = { ahead = 16, cut = 2, step = 4, link = 3, back = 2, bent = 0.7 }

-- The game's player arrow at the minimap's centre (Interface\Minimap\MinimapArrow, 32 texels square). The game
-- draws it with its centre on the player and turns it to the player's facing. Its ink is a kite. In texels from
-- the centre, the arrow pointing up: the tip at (0, tip), the widest points at (wing, -back) and (-wing, -back),
-- the tail at (0, -tail). Taken as one minimap unit a texel, times the minimap's Icon Scale.
--   tuck: how far inside the outline a line starts, so no ground shows between the line and the arrow
--   clear: the shortest link drawn past the outline, and how much wider than the arrow the cut circle is
-- pen.arrow = { x, y, scale }: the direction the arrow points in the pen's units (y up; nil while the facing
-- isn't known: the arrow is then taken as a disc of its tip's reach), and the Icon Scale.
Maps.ARROW = { tip = 9, wing = 7.5, back = 4.5, tail = 9, tuck = 1, clear = 1 }

-- How far the arrow's outline is from its centre toward (ux, uy), a direction of length 1, less ARROW.tuck.
function Maps.ArrowReach(arrow, ux, uy)
	local A = Maps.ARROW
	local scale = arrow.scale or 1
	local fx, fy = arrow.x, arrow.y
	if not fx then return math.max(0, A.tip * scale - A.tuck) end
	local fwd, side = ux * fx + uy * fy, math.abs(ux * fy - uy * fx)
	-- The kite's front edge (tip to wing) and back edge (wing to tail): the nearer one the ray crosses.
	local front = (A.tip + A.back) * side + A.wing * fwd
	local rear = (A.tail - A.back) * side - A.wing * fwd
	local reach = math.huge
	if front > 0 then reach = A.wing * A.tip / front end
	if rear > 0 then reach = math.min(reach, A.wing * A.tail / rear) end
	return math.max(0, reach * scale - A.tuck)
end

-- How far (x, y) is from stretch k of points px, py (ending at point k), how far along it its nearest point
-- falls (unclamped), and that clamped to the stretch.
function WALK.Stretch(px, py, x, y, k)
	local ax, ay = px[k - 1], py[k - 1]
	local dx, dy = px[k] - ax, py[k] - ay
	local span = dx * dx + dy * dy
	local share = span > 0 and ((x - ax) * dx + (y - ay) * dy) / span or 1
	local t = math.max(0, math.min(1, share))
	return math.sqrt((ax + dx * t - x) ^ 2 + (ay + dy * t - y) ^ 2), share, t
end

-- A piece's strokes out of sight, or back.
local function Cut(set, out, pen)
	local s1 = set[1].corner
	s1[30] = out and true or false
	for i = 1, 5 do
		local texture = set[i]
		if texture and texture.up then texture:SetShown(not out) end
	end
	-- (Its start put back while out of sight is placed only now, back in sight with no round to place it: Loose.)
	if pen and not out and s1[28] then
		s1[28] = false
		for i = 1, set.count do
			if set[i].up ~= false then Fit(pen, set[i]) end
		end
	end
end

-- The first piece's start corners, as laid (kept), or as laid again (put back).
-- (Kept in the corners' own list, after the four: nothing is made as you walk on to the next piece.)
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
-- ... for one just put out of sight: placed only if it comes back in sight before the trail is laid again (Cut).
local function Loose(set)
	for i = 1, set.count do
		local c = set[i].corner
		c[1], c[2], c[3], c[4] = c[9], c[10], c[11], c[12]
	end
	set[1].corner[28] = true
end

-- Every piece in sight again, before a trail is laid anew.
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

-- The ribbon from `at` pen units along it on.
-- arrow, x, y: the pen's arrow and its centre. The first piece shown is bent to start on the arrow's outline
-- (WALK, above).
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
			-- Bent: the start's two corners on the arrow's outline, square to the line from the arrow's centre to the
			-- piece's end. Placed at every call (Fit sets only a stroke that moved).
			local ux, uy = dx / long, dy / long
			local reach = math.min(Maps.ArrowReach(arrow, ux, uy), long)
			local sx, sy = x + ux * reach, y + uy * reach
			pen.headAt, pen.headBent = t, true
			for i = 1, set.count do
				local near = Span(pen, set[i])
				Ends(set[i].corner, 1, sx, sy, -uy, ux, (near + (SpanEnd(pen, set, set[i]) - near) * t) / 2)
				Fit(pen, set[i])
			end
		-- (Moved under WALK.step pixels: as it stands. A start that was bent is always cut square again.)
		elseif pen.headBent or not pen.headAt or math.abs(pen.headAt - t) * (span1[k] - span0[k]) > pen.unit * WALK.step then
			pen.headAt, pen.headBent = t, nil
			local sx, sy = set.ax + (set.bx - set.ax) * t, set.ay + (set.by - set.ay) * t
			for i = 1, set.count do
				-- (As wide as the piece is there: it may narrow along itself.)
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

-- A trail's link out of sight.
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

-- A trail's link: from the player at (x, y), clear of `head` round them, to (tx, ty), where the trail takes
-- over at its point `k`. As broad as a trail begins where they stand and as fine as the trail is where it
-- takes over (all of it out of sight: as fine as it ends), so the two read as one line. No further than
-- pen.far. path.toX, path.toY: where it leads, for whoever asks where the line goes.
-- With pen.arrow it starts on the arrow's outline toward (tx, ty), and its ends are placed again at every call.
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
			-- The same piece with its ends moved: only its corners are set again, not its look.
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
	-- (Found under the mouse as the trail is.)
	if pen.tag ~= nil then Maps.Tag(link, pen.tag) end
	-- (On the level of the stretch it stands in for.)
	local level = path.level
	Maps.Link(link, ax, ay, bx, by, pen.wore, 0, to, ((level[k - 1] or 0) + (level[k] or 0)) / 2)
	Maps.Finish(link)
	return true
end

-- The trail begins clear of a circle `head` across round (x, y) (the player, in the pen's units, as its
-- points were given): where it leaves that circle on from the point of it nearest (x, y). Off it, with a
-- link: at the end of the stretch they walk, the link leading there (above). toward: the point of it they
-- walk toward as the caller knows it (a bend cut across is followed on its far side at once); never back
-- from the one found here. Returns how far (x, y) has strayed from it (from its start, past `head`, while
-- short of it), or nil with no trail.
function Maps.Start(pen, x, y, head, toward)
	local path = pen.trail or pen.path
	local link = pen.link
	if not path or path.n < 2 or not pen.firstPiece or pen.lastPiece < pen.firstPiece then
		if link then Unlink(pen) end
		return nil
	end
	local px, py, along, n = path.x, path.y, path.along, path.n
	-- An arrow pen: the cut circle holds the whole arrow, and the link takes over at WALK.bent of it.
	local arrow, linkAt = pen.arrow, head
	if arrow then
		local A = Maps.ARROW
		head = math.max(head, math.max(A.tip, A.tail) * (arrow.scale or 1) + A.clear)
		linkAt = head * WALK.bent
	end
	-- The stretch walked on, as a way is walked (Shy.Way.Along): on from the one found last to the next once
	-- past its end, or plainly on the next (a corner cut); never to a later stretch for being near it, nor
	-- back. A way round a corner, or in at a door and along the wall, passes near the player again further
	-- on: taken for where they are, all the trail before it was put out of sight.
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
	-- Off it: on from where they stand, to the end of the stretch they walk (where a line laid cut short runs
	-- on to, on its last). path.walked: how far along it they are, whatever of it shows.
	if link and off >= (link.laid and linkAt - WALK.back * pen.unit or linkAt) then
		local tx, ty = px[bestAt], py[bestAt]
		if bestAt == n and path.leadX then tx, ty = path.leadX, path.leadY end
		-- (An arrow pen with the stretch's end too near the arrow for a link: the trail's first piece from there is
		-- bent to the arrow instead.)
		local shown = Linked(pen, path, x, y, tx, ty, head, bestAt)
		From(pen, along[bestAt], not shown and arrow or nil, x, y)
		path.walked = at
		return off
	end
	if link then Unlink(pen) end
	if off < head then
		-- On to where it leaves the circle: the far root of |A + D s - P| = head, on from where it was nearest.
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

-- A smooth line through points (flat: north, west, north, west, ...), as the game moves a flight or a
-- ship along such a line: Catmull-Rom, in pieces of no more than `bend` yards. Returns { north = {},
-- west = {}, n, along = {} (yards along it to each of its points), point = {} (the point of it each given
-- point is) }; nil for fewer than two points.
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

-- The point of a line nearest (north, west), looked for from `from` (default 1) to `to` (default its
-- last): its index and how far away it is in yards.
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
	-- (Last: whether its far end was cut off. Told here, not by comparing what comes back with what went
	-- in: a sum of fractions is seldom the number it started from.)
	return ax + dx * from, ay + dy * from, ax + dx * to, ay + dy * to, to < 1
end

-- A mask the minimap's lines are cut by: the rim (Maps.RIM), round or square, its edge a soft fade (the
-- RimFade textures fade over their outer eighth), so a line melts away there rather than stopping on a
-- hard edge. Set again only where the minimap's size or shape has changed.
local RIM_FADE = { [true] = Shy.MEDIA .. "RimFade", [false] = Shy.MEDIA .. "RimFadeRound" }
function Maps.RimMask(mask, radius, square)
	square = square and true or false
	if mask.rimRadius ~= radius then
		mask.rimRadius = radius
		mask:SetSize(2 * radius * Maps.RIM, 2 * radius * Maps.RIM)
	end
	if mask.rimSquare ~= square then
		mask.rimSquare = square
		mask:SetTexture(RIM_FADE[square], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	end
end

-- (Whether the minimap turns with you: read as it is first wanted, then again only as the game says the setting
-- changed.)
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
-- What shows the world map is the game's canvas in its map window, or ShyMaps' view while that is in use
-- (Shy.addons.Maps:View()), in ShyMaps' own window (the map then). Both answer
-- alike: a canvas the size of the map's art, scaled by the zoom, with the map shown, the zoom and the pin
-- levels. Everything here goes by the one in use, and a layer (MapLayer) or a frame over the map (Over)
-- moves to the other when that changes, so what is drawn there shows whichever draws the map.
--   Shy.Maps.Canvas() -> what answers as the canvas in use: WorldMapFrame, or ShyMaps' view
--   Shy.Maps.ShownMap() -> the map shown;   Shy.Maps.PinLevel(name) -> a pin level on the canvas in use
--   Shy.Maps.LineLevel() -> the level lines stand at on the canvas in use (LineLayer)
--   Shy.Maps.Beyond() -> how far past the map's edges the canvas in use may show, in shares of the map
--   Shy.Maps.PinLayer(above) -> a frame over the map's window that the zoom never scales: pins on it hang from a
--                                           point on a MapLayer and keep their size on screen
--   Shy.Maps.Over(frame, point, x, y)       a frame of one's own over the map's window (a note, a key), at Maps.OVER scale, placed
--                                           at `point` of the canvas's frame in use, and kept there; it stays with the
--                                           window when ShyMaps lays its view over the whole screen (its overlay)
--   Shy.Maps.Top(frame)                     a frame that stands at the map's top middle (a note, a status). The name
--                                           over the map stands under it while it shows. Bus: SHY_MAP_TOP as one
--                                           shows or hides
--   Shy.Maps.TopFoot() -> the lowest bottom of those showing, in screen pixels; nil when none shows

local GROW = 0.4             -- extra size at the closest zoom, linear from the widest (ShyQuest's pins)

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

-- How far past the shown map's edges what draws the map may show, in shares of the map: 0 on the game's
-- canvas; ShyMaps' view on a look whose ground goes on past the map says how far (GetBeyond). A line that
-- leaves the map is drawn that far, where a cut at the map's edge would end it in the middle of the window.
function Maps.Beyond()
	local view = View()
	return view and view.GetBeyond and view:GetBeyond() or 0
end

function Maps.PinLevel(name)
	local view = View()
	if view then return view:GetPinFrameLevel(name) end
	return WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel(name)
end

-- Where lines stand: over the land, its highlights and the flight routes, under every marker. A line that ran
-- over a flight point or a town hid what you were looking for. ShyMaps' view keeps a level for them. On the
-- game's canvas it is LINES over the map's highlight, the levels the game leaves for itself and never uses.
-- (The LINES - 1 levels under it are a layer's own: a lit ground's fill, wash and sheet.)
Maps.LINES = 4
function Maps.LineLevel()
	local view = View()
	if view then return view:GetPinFrameLevel("PIN_FRAME_LEVEL_GUIDE_LINES") end
	return WorldMapFrame:GetPinFrameLevelsManager():GetValidFrameLevel("PIN_FRAME_LEVEL_MAP_HIGHLIGHT") + Maps.LINES
end

local layers, overs = {}, {}  -- { frame, above, lines }; { frame, point, x, y }

-- (Asked at every opening: only what is no longer so is set. A pin layer stands on the canvas's container, the
-- window the map shows in, which the zoom never scales.)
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
	-- (ShyMaps' view keeps what is over the window apart: its canvas may leave the window for the overlay.)
	local view = View()
	local container = view and view.GetOverContainer and view:GetOverContainer() or Maps.Canvas():GetCanvasContainer()
	local frame = entry.frame
	if entry.on == container and frame:GetParent() == container then return end
	entry.on = container
	if frame:GetParent() ~= container then frame:SetParent(container) end
	-- (Smaller over the map, by Maps.OVER; the offsets are the frame's own units, so they are kept in screen terms.)
	frame:SetScale(Maps.OVER)
	frame:ClearAllPoints()
	frame:SetPoint(entry.point, container, entry.point, entry.x / Maps.OVER, entry.y / Maps.OVER)
end

-- Every layer and frame over the map onto what is in use now.
local Rehome = Shy.Clocked("maps: layers onto the map in use", function()
	for i = 1, #layers do Home(layers[i]) end
	for i = 1, #overs do Place(overs[i]) end
end)

-- On ShyMaps' view the layers stay out of sight from a close until the view has opened (it shows the
-- map at once and tells its opening a few frames after): each then draws itself once, as it comes into
-- sight, never in the frame the map window opens. They come into sight in turns, in the order they were
-- made: one a frame at least, more while the frame's share (seat.BUDGET ms) lasts. Out of sight is at once.
-- (Each owner's layers come into sight on a clock of its own, "maps: a layer into sight, <addon>": what a
-- layer draws as it shows is its owner's work.)
local seated = true
local hushed = {}           -- why every layer is out of sight besides (Maps.Hush): { [who] = true }
local seat = {
	BUDGET = 3,
	shows = {},             -- owner -> the clocked show of its layers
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
-- A frame's turn: the next layers waiting, while the share lasts. True while any still wait.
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
Maps.seat = seat   -- (for a test: what the layers come into sight by)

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

-- A pin layer fades as the canvas it stands for does (ShyMaps' view fades what stands on the map for a focus), and
-- is out of sight with it at none, so nothing unseen takes the mouse.
local faders = setmetatable({}, { __mode = "k" })   -- canvas -> true once its fading is followed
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

-- Every addon's layers out of sight for a while (who: whoever asks, on: true to hush, false to let them back):
-- ShyMaps keeps the map clear inside an instance so.
function Maps.Hush(who, on)
	if (hushed[who] == true) == (on == true) then return end
	hushed[who] = on and true or nil
	Seat(seated)
end

-- (owner: the addon whose layer it is.)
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
	local frame = layers.New(above, nil, Shy.AddonOf(2))   -- (not a tail call: the owner is read from the caller)
	return frame
end

-- A layer for lines and lit ground (Maps.LineLevel): the markers stand over it, whoever's they are.
function Maps.LineLayer(above)
	local frame = layers.New(above, true, Shy.AddonOf(2))
	return frame
end

-- A layer for pins that keep their size on screen whatever the zoom: over the map's window at the layer's level,
-- cut to the window, moved with the canvas in use, and out of sight with the layers. A pin hangs from a point on a
-- MapLayer (anchored to a region there), so the zoom carries it to its place and nothing is told of a zoom's step.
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
	-- (A map with a single zoom level can give nil or NaN.)
	if not zoomed or zoomed ~= zoomed then zoomed = 0 end
	local grow = 1 + GROW * math.max(0, math.min(1, zoomed))
	local scale = canvas:GetCanvasScale()
	if not scale or scale <= 0 then return nil end
	return grow / scale, grow
end

-- fn(why) when the map shows, changes map ("map"), zoom ("scale") or size ("size"), or ShyMaps' view is
-- taken into use or given up ("use"); why is the view's own word for what changed while it is in use.
local onMap, hooked = {}, false
-- (Each word timed apart with every addon that hears it; in detail, each addon's listeners apart too.)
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
	-- The game's canvas tells only while it draws the map: under ShyMaps' view it is out of sight, and the
	-- view tells its own changes (each would otherwise be told twice, the open four times).
	local function Game(why)
		if not View() then MapChanged(why) end
	end
	-- The map's size and zoom are set after OnMapChanged: told now, and again next frame where the map, its zoom or
	-- its size moved meanwhile. (Told again as it was, every addon laid the same map twice.)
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

-- The part of the shown map in view: ShyMaps' view where it is in use, else the game's canvas. Nil where that can't
-- be told: what lays by it lays everything.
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

-- fn() at each step of a pan, of the game's canvas or ShyMaps' view. A pan carries everything on the canvas, so
-- most need nothing: this is for what lays only the part in view (Seen), to lay more as the view nears its edge.
-- Heard every frame of a pan: a listener compares and returns, and makes no table or closure.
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

-- A zoom tells its every frame. While the listeners take no more than SHARE milliseconds they hear each;
-- slower, they hear one every so many frames as their cost asks while the zoom moves, and always one
-- more as it stops: a slow listener never costs the zoom its smoothness.
-- Stopped: a whole frame went by with nothing asked (owing.seen: when this frame last looked). The game may
-- run this frame before the view's or after it. Taken as stopped the frame after an asking, run first it
-- told every frame of a zoom, however slow the listeners.
local SHARE = 3
local FRAME = 1 / 60
local scaleCost, scaleAt, scaleAsked = 0, 0, 0
local owing = CreateFrame("Frame")   -- shown while a zoom is owed to the listeners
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

-- ShyMaps (loaded after ShyCore, if at all): its view's changes are the map's, and taking it into use or
-- giving it up moves everything onto what now draws the map. Hooked once, at login or as ShyMaps comes in later.
local viewHooked
local function HookView()
	local maps = Shy.addons.Maps
	if maps and maps.OnView and not viewHooked then
		viewHooked = true
		maps:OnView(function(why)
			-- (A pan carries the canvas and all on it: only what lays the part in view hears it, OnPan. A close
			-- shows nothing; being taken up or given up comes on the bus, below, once.)
			if why == "pan" then
				if #onPan > 0 then Panned() end
				return
			end
			if why == "use" then return end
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
			-- (Everything is laid as it is now: no zoom is owed.)
			owing:Hide()
			MapChanged(why)
			-- (Told while out of sight, a layer drew nothing: it draws as it comes into sight.)
			if why == "open" then Seat(true) end
		end)
	end
end
Shy:On("SHY_LOGIN", HookView)
Shy:On("SHY_JOINED", HookView)
Shy:On("SHY_MAPS", function(on)
	Rehome()
	-- (Taken up, the layers wait for the view's opening; given up, the game's canvas has them at once.)
	Seat(not on)
	MapChanged("use")
end)

-- A place in the world as shares of a map. Asked of the game, a place makes two vectors. On a map that lies on its
-- continent as one rectangle (Shy.MapFrame) it is worked out instead, over the ground the game has borne out: the
-- box round every place it has put where the rectangle does (flat.box). The game lays a map out in boxes of the
-- world, so what holds at a box's edges holds inside it. A place outside the box is asked, and widens it. One the
-- game puts elsewhere marks the map uneven: asked place by place from then on.
local flat = { uneven = {}, box = {}, seeded = {}, SAME = 0.0005 }
Maps.flat = flat   -- (for a test, and to see which maps the game lays out otherwise)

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

-- The map's rectangle, where a place on it may be worked out at all.
function flat.Frame(map, continent)
	if flat.uneven[map] then return nil end
	local frame = Shy.MapFrame(map)
	if frame and frame[1] == continent and frame[4] ~= 0 and frame[5] ~= 0 then return frame end
end

function flat.Within(map, north, west)
	local box = flat.box[map]
	return box ~= nil and north >= box[1] and north <= box[2] and west >= box[3] and west <= box[4]
end

-- One place asked of the game and held against the rectangle: true where they agree (the box takes it in), false
-- where the game puts it elsewhere (the map is uneven from now), nil where it has no place. Then the game's answer.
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

-- A map's first use: the game asked of its two far corners. Where it agrees at both, the whole map is borne out at
-- once, and nothing on it is asked again.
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

-- A line's points on a map (norths[i], wests[i], `count` of them), as shares of it, into xs and ys; false
-- where the game has no place for one. A way over the ground has hundreds of points. On a map that lies as one
-- rectangle they are worked out, and the game is asked only of the points at the line's four edges that lie
-- outside what it has borne out: the box round those holds the whole line. A line inside it asks nothing.
-- `bare`: where the whole line lies so, nothing is filled, and the map's rectangle is given instead (north, west,
-- tall, wide: a point is ((west - w) / wide, (north - n) / tall)), so a long line needs no lists of its own.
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

-- Where you stand on a map, as shares of it: past its edges too. The game says where you are only on a map you are
-- on, and what draws the map may show the land round it: the zone next to yours in the middle, and you still in
-- sight. A zone or a continent of the world you are in lies there as one rectangle (Shy.MapFrame), so your place on
-- it is worked out from where you stand (Shy.Here), and the game is asked nothing. On any other map (a dungeon's,
-- one the game lays some other way) the game's own answer: nil off that map.
local you = { straight = {} }   -- map -> whether your place on it may be worked out (held against the game's once)
function you.Straight(map, continent, north, west, x, y)
	if Shy.here.loose[map] then return false end
	local known = you.straight[map]
	if known == nil then
		local info = Shy.MapInfo(map)
		local kind = info and info.mapType
		if kind ~= Enum.UIMapType.Zone and kind ~= Enum.UIMapType.Continent then
			known = false
		else
			-- (The game's own answer, asked: this is what the working out is held against.)
			local gx, gy = flat.Ask(map, continent, north, west)
			-- (Nothing said just now: asked again next time.)
			if not gx then return false end
			known = math.abs(gx - x) <= flat.SAME and math.abs(gy - y) <= flat.SAME
		end
		you.straight[map] = known
	end
	return known
end

-- seen: only where what draws the map may show you, on it or as far past its edges as its window shows (Maps.Beyond):
-- a line from you is laid on the map next to yours, and none on a map across the continent.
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
	-- (The game gives 0, 0 for a map you aren't on.)
	if x == nil or issecretvalue(x) or issecretvalue(y) or (x <= 0 and y <= 0) then return nil end
	return x, y
end

-- Marks
-- What ShyCore itself stands on the maps wears the family's mark (ShyQuest's look): a dark glass plate
-- with one bezel and a sign, both in the sign's color; lit, the face in the color, the bezel a lighter
-- tint of it, a soft bloom round it and the sign dark. One sheet, Mark.blp: 64px cells, and every smaller size
-- drawn at its own (never shrunk from the largest), so the game takes the one nearest a mark on screen by itself.
--   Shy.Maps.Mark(parent, size) -> mark;   mark:Set(sign, color, lit)   sign: Maps.SIGNS, one of Shy.Hover.GLYPHS,
--                                           nil for a plate its owner writes on (a number),
--                                           or another addon's own: { sheet, cell, cols, rows, subject }, a cell of
--                                           its sheet (a BLP with its smaller sizes, as Mark.blp)
--                                           A sign with a painted picture (Shy.Art; a table's `subject`) wears that.
local SHEET = Shy.MEDIA .. "Mark"
local GLYPH_SHARE = 0.56     -- a hover glyph as the sign: this share of the mark's width
local COLS, ROWS = 8, 4
local CELL = { badge = 0, lit = 1, ring = 2, bloom = 3, flight = 4, sail = 5, tram = 6, zeppelin = 7, shut = 8, open = 9,
	pin = 10 }
local DIGIT = 11             -- the cell of "0"; 1 to 9 follow
-- flight: the wing (a flight); sail: a boat; tram: the tram's car; zeppelin: a zeppelin or the airboat. Each in
-- its way's color (Shy.Theme.TRAVEL).
Maps.SIGNS = { flight = true, sail = true, tram = true, zeppelin = true }
local BLOOM_SCALE = 1.6      -- the bloom's picture is shown this many times the mark's size
local LIT_BEZEL, LIT_BLOOM = 0.45, 0.25   -- a lit plate's bezel and bloom: this far from its color toward white
local GRAPHITE = Theme.MARK.graphite      -- the sign on a lit plate
local WHITE = { 1, 1, 1 }

-- A color a share toward white: a table's, or the accent's as it is now (a function, so it follows the theme).
local function Paler(color, by)
	if type(color) ~= "function" then return Lighter(color, by) end
	return function()
		local r, g, b = color()
		return r + (1 - r) * by, g + (1 - g) * by, b + (1 - b) * by
	end
end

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
	local glyphed = false        -- the sign is a hover glyph, sized apart from the mark
	local pictured = false       -- it wears a painted picture: no plate, and the bloom is the picture's glow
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
	local bezel = mark:CreateTexture(nil, "BORDER", nil, 2)
	bezel:SetAllPoints()
	sign = mark:CreateTexture(nil, "ARTWORK")
	sign:SetAllPoints()
	for _, region in ipairs({ bloom, plate, face, bezel }) do UI.Mipped(region, SHEET) end
	-- ink: the sign's own color, where it isn't the bezel's (unlit) or graphite (lit).
	function mark:Set(name, color, lit, ink)
		-- A sign with a painted picture (Shy.Art: a way of travelling, another addon's sign naming its `subject`)
		-- wears it whole: no plate and no bezel round it. Lit, its color is a light of its own shape under it.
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
			UI.Tint(bezel, Paler(color, LIT_BEZEL), 1)
			UI.Tint(bloom, Paler(color, LIT_BLOOM), 1)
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
			-- No sign of its own: its owner writes on it (a number).
			glyphed = false
			sign:Hide()
		elseif type(name) == "table" then
			-- Another addon's sign: a cell of its own sheet.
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

-- A group's fold (UI.GroupHead's own, the quest card's zones): the family's mark with a chevron, pointing on while
-- shut and down while open, a steel bezel and a white sign; under the mouse it lights in your color.
--   local fold = UI.FoldMark(parent, size);   fold:Set("open" | "shut");   fold:SetHovered(on)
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

-- A numbered mark: the family's map pin (or its round plate) with a number on it, for any order to follow: the
-- route's places on the maps (ShyQuest's), a talent's turn, the next of anything. Unlit, slate with a white number;
-- lit, in your color with the number in the ink that reads on it, or in the owner's own colors (ShyQuest's live
-- place: the route's white, a graphite number). One digit stands in the middle; two share it by their ink widths.
--   local mark = UI.NumberMark(parent, size, opts)
--       opts.round    the round plate (glass, a steel bezel; lit, a face, a lighter bezel and a bloom) for the pin
--       opts.tipped   a pin on a map: its point on the mark's middle, its head above, the hit rect moved onto it
--   mark:Set(n, lit, color, ink)   n: 0 to 99. color, ink: the lit plate's and its number's, your color and the ink
--       on it unless told (a function follows the theme). Set again as it is, it does nothing at all.
--   mark.number, mark.lit          what it shows
-- It costs nothing at rest: its sheet is set once (the game takes the size of it nearest the mark on screen), a
-- texture's place in it and its color are set only when what it shows changes, and nothing is made as it draws.
UI.NUMBER = Theme.MARK   -- slate an unlit pin, white its number and an unlit round plate's, steel that plate's bezel
-- The pin's geometry and the numbers' (as shares of a cell; the media builder draws the same): its point and its
-- head's middle above the cell's middle, a number's scale on its head, the head's empty margin each side; two digits'
-- gap, the width they share and their largest scale; each digit's ink width.
local NUMBER = { tip = 0.46, head = 0.14, scale = 0.78, side = 0.12, gap = 0.045, fit = 0.58, most = 0.92,
	ink = { [0] = 0.404, 0.359, 0.393, 0.395, 0.420, 0.393, 0.400, 0.389, 0.412, 0.400 } }

function UI.NumberMark(parent, size, opts)
	opts = opts or {}
	local round = opts.round == true
	local mark = CreateFrame("Frame", nil, parent)
	mark:SetSize(size, size)
	local lift = (not round and opts.tipped) and NUMBER.tip or 0   -- the picture's middle above the mark's, in sizes
	local head = round and 0 or NUMBER.head                         -- the number's middle above the picture's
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
	local cellOf = {}            -- region -> the cell it shows (its place in the sheet set only when that changes)
	local function Show(texture, cell)
		if cellOf[texture] ~= cell then
			cellOf[texture] = cell
			CellAt(texture, cell)
		else
			texture:Show()
		end
	end
	-- One digit: its cell, its share of the mark, `offset` sizes to the side of the head's middle.
	local function Digit(i, d, ink, share, offset)
		local t = digits[i]
		t:ClearAllPoints()
		t:SetPoint("CENTER", mark, "CENTER", offset * size, (lift + head) * size)
		t:SetSize(size * share, size * share)
		UI.Tint(t, ink, 1)
		Show(t, DIGIT + d)
	end

	local was = {}               -- what it was last set to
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
				UI.Tint(bezel, Paler(color, LIT_BEZEL), 1)
				UI.Tint(bloom, Paler(color, LIT_BLOOM), 1)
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
-- Where your body lies while you are a ghost: a skull of bone on a soft shadow, an ember in each eye. It stands
-- bare, with no plate and no ring, and is the same mark on both maps for every addon that stands one.
--   Shy.Maps.Body(parent, size) -> body     a frame for its owner to place, its middle on the body's place; size:
--                                           its picture's side. Faded with SetAlpha. body.skull, body.eyes,
--                                           body.shade: its pictures
--   Shy.Maps.BodyReach(dx, dy) -> share     how far the skull reaches from the mark's middle toward (dx, dy), a
--                                           direction of length 1 with y up: a share of the picture's side
--   Shy.Maps.Clear(far, touch) -> alpha     how strongly a mark shows as your arrow comes over it: whole while they are
--                                           `touch` apart (where their edges meet) or more, gone well before their middles
--                                           meet. far, touch: in the same units
--   Shy.Maps.SPIRIT                         a spirit healer's picture, for every addon that marks one: a winged
--                                           figure in white, drawn to stand beside the skull
-- The skull is taller than wide, as a real one is, and its picture is drawn to hide the gravestone the game stands on
-- the minimap where your body lies, which no addon can take away. The stone lies behind the skull's face, its foot at
-- the jaw's corners: BODY.stone is the picture's side in that stone's own texels when the stone just fits, and the
-- picture hangs BODY.sink of its side under the mark's middle (the media builder holds the art to both).
--   bone, color: the skull's tint and the embers' (the red the game writes "Corpse" in);  half: the skull's reach
--   from the mark's middle where one figure does for every side, as a share of its side;  dome, jaw: the two rounds
--   the whole skull lies within, each { how far up its middle is, its reach }, in sides (BodyReach);  shade, wide,
--   drop: the faint shadow under it (a tight one is drawn in), its size and how far under the picture's middle it
--   lies, in sides;  gone: Clear's share of `touch` at which a mark is gone
--   blood: the trail to it, whatever the theme: old blood, its gleam a fresher red (not paled toward white).
--   plain: it is not tinted over water or in a fall (mixed with the water's blue it turned grey).
Maps.BODY = { bone = { 1.00, 0.97, 0.90 }, color = { 1.00, 0.20, 0.20 }, half = 0.45, stone = 24, sink = 0.06,
	dome = { 0.09, 0.38 }, jaw = { -0.215, 0.335 },
	shade = { 0.02, 0.02, 0.03, 0.4 }, wide = 1.45, drop = 0.06, gone = 0.4,
	blood = { 0.46, 0.02, 0.03, gleam = { 0.72, 0.06, 0.05 }, plain = true } }

Maps.SPIRIT = Shy.Art.File("spirit")

-- Marker sizes. What of a marker is drawn (the longer side of its picture's ink, not its texture's square), by class:
-- the game's own pins measured, so ours stand as large as its beside them.
--   map: on the world map, in the map window's units at its widest zoom; a pin grows to `grow` times that at the
--   closest, as the game's do (their scaling limits run from 1 to 1.2).
--     glyph: a place's or a service's picture (the game's point of interest drawn without an atlas: 16 square)
--     quest: a quest's mark, to take, hand in or work on (the game's quest giver: 22 across, its "!" inked 0.91 of it)
--     number: a numbered stop (the game's numbered quest button: 20 across)
--     door: a dungeon's way in (its door atlas: 32 across, inked 0.66 of it)
--     flight: a flight master (its node atlas: 21 across, inked 0.91 of it)
--     spirit: a spirit healer (its graveyard picture: 16 tall)
--     body: where your body lies (its corpse pin: 24 across at 0.8, inked 0.94 of it)
--     way: a place you were sent (its waypoint pin: 30 across, inked 0.73 of it)
--     badge: the least a numbered pin's badge is drawn at (what the stop is for, small on the pin's head)
--   mini: on the minimap, in its pixels at scale 1. The game draws its own blips there and no file of its says how
--   big: these are the family's, to be held against the game's blips beside them.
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
