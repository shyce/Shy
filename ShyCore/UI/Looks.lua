-- Shy.UI's looks: the make every housing wears (forged, steel, clear, eclipse and the rest), their
-- kinds, inks, metals, grounds and how a housing is built, fitted and worn.
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.floor, math.max, math.min
local Blend, Color, KINDS, SLAB, SLAB_TONE, STEEL = P.Blend, P.Color, P.KINDS, P.SLAB, P.SLAB_TONE, P.STEEL
local STEEL_TONE, STRIP_FROST, STRIP_GLASS, STRIP_STEEL = P.STEEL_TONE, P.STRIP_FROST, P.STRIP_GLASS, P.STRIP_STEEL
local STRIP_STEEL_A = P.STRIP_STEEL_A

-- The looks
--
-- Every housing that stays on screen during play (UI.Panel or kit:Plate with `hud` or `cap`) and every window
-- (UI.Head, kit:Head, or `window = true`) wears the look the theme names (Theme.Look()); a window's ground follows
-- the Background as a piece's does, its header and frame solid. Menus, hovers and the layout editor's own pieces
-- keep the forged make. A piece standing inside another housing (a window's inner plate, a card docked in a
-- deck) carries no look of its own (`looks = false`, UI.SetLook(frame, false)): one housing, one shade and one
-- halo; a plate whose housing is wider than its own rect fits the look to that (`looks = { to, inset }`).
-- Four looks, all of the family's graphite, each reaching the Background strength its own way:
--   forged   Forged: the family's frame, the beveled steel edge (PanelEdge) with brackets in your color at
--            the corners, the caps and facets a piece has
--   steel    Glass: a pane in the nameplates' thin beveled rim (PlateEdge, its corners a little rounded),
--            the hover's soft shade round it, your color as light in the top edge itself (HoverLight); the
--            fill solved against the shade so the two together reach the strength, so the world shows through
--   clear    Frosted: frosted glass, the world softened behind it (Frost over a thin tint of graphite), the
--            sky in the top of the pane, a slanted band of light across it when it is wide enough (Sheen),
--            a darker foot (the pane's thickness), its cut edge catching the light (Pane); a lighter shade,
--            the same light. A window (solid) keeps the rim and the light: its content is never under glass
--   eclipse  Eclipse: a dark slab with your color behind it: the light gets round its edge (Halo, a bright
--            line hugging the slab and a soft glow dying away on the world, added to it); a deeper fill
--            under a dark hairline (Pane worn black), a lighter shade; no light in the top edge; a matte
--            header strip, its accent line lit with a glow
--   stitched Stitched: worked leather, its own file (Looks/Stitched.lua)
--   riveted  Riveted: a flat plate of brushed steel riveted along its seams. Metal reads as metal by sheen over
--            most of it, not by a highlight on a dark plate: the fill leans to steel (UI.LookFill), the soft light
--            it reflects lies over nearly all of it (MetalSheen, stretched to the plate, brightest in a band across
--            the brushing), the grooves run one way (Brushed, faint and dark everywhere; BrushedLit, light, masked
--            by the sheen so the grooves show where the light is). Its edge a hairline bevel (MetalEdge), rows of
--            low rivets SEW in from it all round, one at each corner and the rest about PERIOD apart (Rivet, each
--            drawn for its size on screen and laid on whole pixels, so all are alike), each only lightening and
--            darkening the plate. A lighter shade; a darker foot on screen. The
--            strip a darker band of the plate, the sheen through it; the accent line as it is, a painted stripe
-- The title strip and the accent line stay in every look (Frosted etches the line lighter, Eclipse lights it
-- with a glow; a look of its own file lays its own). Every dressed housing is dressed again on SHY_THEME when the look changed; one made with `look`
-- in its opts keeps that look (a sample). The slots every icon stands in (Shy.Slot) and the bars' fill
-- (Skin.HATCH) follow the look too. No look moves a thing: the gaps pieces keep, their insets and their
-- rows are the same in every look (the eclipse's glow dies away under its neighbours).
--   UI.LOOK_NAMES / UI.LOOK_WORDS / UI.LOOK_SHORT   a look's name, its sentence and its few words
--   UI.GroundAlpha(look, h)        how dense the ground is in that look at the Background (its `density`, UI.LookKind)
--   UI.LookGround(look, a, h)      the same at Background `a`; UI.LookAlpha(look, a, h): a shaded piece's fill for it
--   UI.LookFillAlpha(h, a)         a housing's fill: solved against its shade while that shows, else the ground itself
--   UI.SetLook(frame, look)        dress a UI.Panel in a look (nil: the theme's again; false: none, an inner piece)
--   UI.SetAccent(frame, color)     its look's parts in your color wear `color` instead, for what the piece means (a
--                                  yell's red on a chat bubble); nil: the theme's again
--   UI.SetWash(frame, color, alpha)   a wash of a meaning color over the whole piece, content and all (nil: none)
--   UI.LookTail(h), UI.LookEdges(h)   a tail off its foot in the look's own make; the regions drawing its edge
--   UI.LookCard(parent, w, look, opts)   a card showing a housing in that look over a scene (setup, the hub)
--   UI.LookArt                     the files and measures, for whoever draws a housing as a picture
--   UI.LookBuild / UI.LookDress    the regions and their dressing, for Shy.Skin's plates
--   UI.LookContent(h, keep)        where a housing's content stands: a look with a well sinks it there
--   UI.LookHold(h, per)            where a content placed in it stands: inside the frame's art, clear of its corners
--   UI.LookSunk(h)                 the shadow such a content sinks under: depth, dark, tight depth, tight dark
--   UI.LookLine(owner, line, look, strip)   a header's line by look (the eclipse's flare); an inner piece's too
-- More looks live in files of their own (Looks/*.lua), each registered with UI.LookKind (its comment lists the
-- fields) and worn like these; what they share:
--   UI.LookSeed(h, salt)           a housing's own pair 0 to 1 (where a tiling sheet starts on it)
--   UI.LookPool(h, name, layer, sub)   regions laid as many as its size calls for (:Get(i), :Done(used))
--   UI.LookPixel(h), UI.LookStamp(h, t, x, y, size, per, right, bottom)   art drawn a texel a pixel, on whole pixels
--   UI.LookAccent(h or owner)      the accent to tint with (a sample's own, else the theme's)
--   UI.LookOption(h or owner, key, look)   an option as it wears it (a sample's own, else Theme.LookOption): a look
--                                  reads every option through this, and dresses only its own housing's regions
--   UI.LookFace(h, under, behind)  a housing over its content lays its face (and any a look makes later) under it,
--                                  and what lies behind it (its shade, its halo) on `behind`
--   UI.LookZones(h, head, foot), UI.LookContent(h, keep), UI.LookFoot(h, info), UI.LookOwnsFoot(h)
--   UI.LookOptions(parent, opts)   a look's options as controls (Theme.LookOption keeps them)
--   UI.LookUnder(region)           a kind's region moved under a game window's own art
-- Every header is made of the same parts, whoever draws it (UI.Panel, UI.Head, a kit's plate or kit:Head):
--   UI.HeadLine(owner, under)      the accent line, the one make (UI.LINE fitted to the pixel: UI.LineFit)
--   UI.LineAlpha(line, a)          the alpha it is held at through every repaint (never line:SetAlpha)
--   UI.LineMark(owner, line, c)    a lit stretch of it (an open tab); kit:Mark on a game frame
--   UI.TitleText(parent, t, size)  a header's words in the title font; UI.HEAD's sizes
--   UI.OnHead(region, point, house, side, x)   placed on a header's middle (UI.HEAD_MID on a console piece)
--   UI.HeadRail.Pack(house, pack, kit)   a skinned game window's title strip: the × and pack.leading stood on
--                           UI.HeadStripMid, packed right to left from UI.HeadCloseRight (inside the look's
--                           border, UI.LookBorder), each UI.HEAD's `apart` from the one before.
--   UI.LookBorder(look or housing)   the look's border: left, top, right, bottom its frame's inner face stands in
--   UI.HeadLeft(house, size), UI.HeadCloseRight(house, size)   where a header's words begin and its × stands
--   UI.PanelHead(f, shown)         a panel's header put away whole, or shown (a piece docked under another's)
--   UI.FillSwatch / UI.SlotSwatch  a bar's fill, two slots, at true size: a pick seen before it is made

-- The looks' ids are older than their names: `steel` is Glass (a pane in a thin steel rim), `clear` is Frosted.
-- Every look's name, sentence and few words, by key: each look's own (UI.LOOK_BUILT, UI.LookKind), gathered here.
UI.LOOK_NAMES, UI.LOOK_WORDS, UI.LOOK_SHORT = {}, {}, {}

local LOOK = {
	EDGE = Shy.MEDIA .. "PlateEdge", PANE = Shy.MEDIA .. "Pane", HALO = Shy.MEDIA .. "Halo",
	SHADE = Shy.MEDIA .. "HoverShade", LIGHT = Shy.MEDIA .. "HoverLight", SHEEN = Shy.MEDIA .. "Sheen",
	EDGE_SLICE = 4,                    -- PlateEdge's and Pane's nine slice
	-- Every nine slice the looks wear is its two margins and this sliver between, each way: the game shrinks a nine
	-- slice's margins whenever its region is smaller than its file, so a file drawn larger squeezed its border on a
	-- short piece (a piece folded to its header stood wider, its border thicker). UI.LookLeast: how small a piece
	-- a part draws true on.
	SLIVER = 2,
	FILL_IN = 2,                       -- the fill is set this far in, under the edge's band
	CALM = 6,                          -- the sublevel of a tooltip's calm in the background: over every look's face
	-- A content placed in a housing (a map, a picture) stands HOLD in from where the frame's art ends (UI.LookHold), and
	-- sinks under a shadow SUNK[1] deep at its edge, SUNK[2] dark there, and a tight one SUNK[3] deep, SUNK[4] dark.
	HOLD = 2, SUNK = { 7, 0.34, 2, 0.3 },
	-- Halo reaches this far past the piece, at HALO_A; its nine slice. Pieces sit a seam apart, so a glow or a shade
	-- that reached far lay over the next piece.
	HALO_REACH = 12, HALO_SLICE = 20, HALO_A = 0.5,
	SHADE_SLICE = 28, SHADE_REACH = 14, SHADE_DROP = 2,   -- HoverShade's slice; it reaches this far past the piece, dropped a little
	SHADE_MID = 0.5,                   -- how dark the shade is under the whole piece: the steel fill is solved against it
	LIGHT_H = 12, LIGHT_IN = 4,        -- HoverLight's height; it stops this short of each end
	-- The light along the seam over a typing row (a chat window's edit box): its top row the lit seam, a glow
	-- under it, easing away to nothing at its right end. A texel a unit; tinted with the channel's color.
	SEAM = Shy.MEDIA .. "SeamLight", SEAM_H = 12,
	REST = 0.6,                        -- the light's strength at rest
	-- Clear: the shade under the pane is lighter (glass casts less); its ground is `ground[1]` dense at no Background
	-- and `ground[2]` more at full; the sky lies in the top of the pane (white, `sky` at the top edge, gone `down` of
	-- the height down); the band of light crosses it from `at` of its width when there is room; the foot is darker,
	-- `footH` tall at most.
	CLEAR = { shade = 0.7, ground = { 0.35, 0.55 }, sky = 0.16, down = 0.45, sheen = 0.08, at = 0.22, wide = 1.6, band = { 0.19, 0.56 }, foot = 0.30, footH = 10, frost = 0.5 },
	-- A glass look's window: it lets through `clear` of what its ground would (so text behind fades to a ghost), and
	-- the glaze over its fill is the panel's color lifted `lift` toward white and `lean` toward your color.
	GLAZE = { clear = 0.25, lift = 0.10, lean = 0.10 },
	-- Eclipse: the shade under the slab (the light has something dark to fall on); the fill set in under the hairline.
	ECLIPSE = { shade = 0.8, inset = 1 },
	-- A button's face of hide: the grain (a texel a unit, tiled), unless its make names its own face.
	GRAIN = Shy.MEDIA .. "Grain",
	-- Riveted: the edge (a nine slice, a texel a unit), the brushing (a texel a unit, tiled), the sheen (stretched),
	-- the rivet (RIVET: a cell for each size in pixels from RIVET_CELLS.least to .most, left to right a texel
	-- apart; four rows of them, most + 1 apart: the rivet's middle on texel S // 2 of cell S, on its left edge,
	-- on its top edge, on both; the file w x h).
	METAL_EDGE = Shy.MEDIA .. "MetalEdge", METAL_EDGE_SLICE = 4, BRUSHED = Shy.MEDIA .. "Brushed", BRUSHED_LIT = Shy.MEDIA .. "BrushedLit",
	METAL_SHEEN = Shy.MEDIA .. "MetalSheen", RIVET = Shy.MEDIA .. "Rivet", RIVET_CELLS = { least = 4, most = 24, w = 314, h = 99 },
	-- Its shade, lighter (a flat plate casts little); the fill set in under the edge's dark line; a rivet's middle
	-- SEW in from the edge (or, round a content sunk in a well, half way between the edge's bevel, EDGE in, and the
	-- well), the rivets about PERIOD apart, a rivet's cell ROW across, none on a piece under LEAST; the sheen's
	-- strength on screen and in a window (SOLID of it), the lit grooves', the foot's dark.
	RIVETED = { shade = 0.6, inset = 1, sew = 4.5, edge = 2, period = 24, row = 6, least = 24, sheen = 0.85, solid = 0.7, lit = 1, foot = 0.5 },
	-- A content well's edge (a nine slice, a texel a unit), and a head's line worn as a trim of metal (tiling across):
	-- see UI.LOOK_ZONES.
	METAL_WELL = Shy.MEDIA .. "MetalWell", WELL_SLICE = 4, METAL_TRIM = Shy.MEDIA .. "MetalTrim",
}
UI.LookArt = LOOK
-- The ground behind what every window and piece holds: one density by look (its `density`, UI.LookKind), and these
-- shares of it.
--   through   a look's own art over the ground shows at a ^ through (its `through` says otherwise)
--   track     a bar's empty part lays this much of the ground over it (a look's `track` says otherwise)
--   glaze     an empty slot's well on a see-through piece never goes clearer than this
--   focus     the ground of Edit Mode's frame round the piece in hand: none, so the picked piece and all it holds
--             show as they are, only outlined
--   read      the least ground behind a housing read at a glance over the world (UI.Panel's and kit:Plate's `read`:
--             the loot window, a loot roll), in every look and at every Background
--   tip       the least ground behind a tooltip's words (a hover's housing, UI.Panel's `tip`), in every look and at
--             every Background: bright and dark ground behind it then differ by under a third where the words are
--   calm      how much of what a look lays over its ground still shows behind a tooltip's words, unless the look says
--             its own (its `calm`, UI.LookCalm)
UI.GROUND = { through = 0.5, track = 0.5, glaze = 0.35, focus = 0, read = 0.85, tip = 0.92, calm = 0.15 }
-- The zones of a housing: its head (from its top edge down to where the title strip's line is), its content (from
-- there down to its foot) and its foot (a band along the bottom some pieces have: chat's typing row). A look may
-- wear each its own way; one that names no zones wears the housing whole. The housing knows its head and foot
-- (h.zoneHead, h.zoneFoot: UI.Panel and kit:Plate set the head from their title strip, an owner sets the rest through
-- UI.LookZones); a housing with no head has no zones, unless its owner says where its content stands
-- (UI.LookContent: the console's buttons): then that content is sunk, GAP round it, and the plate is a rim.
--   trim   the head's accent line worn as a trim of metal anodized in your color (art: lit along its top, darker
--          toward its foot, faintly brushed; tinted): the head itself stays the plate's, the color only in the line
--   well   the content sunk below the plate: a darker fill (color at alpha, following the strength on screen) under
--          an inset bevel (art, its slice), IN in from the sides and the foot, flush under the head: hairlines in
--          the margin a piece already keeps, so nothing moves. A look's own furniture keeps out of the well (the
--          riveted look's rivets stand only along the head, and along the foot when it is tall enough for them)
--   footWell  the foot band sunk the same way (color, alpha, solid, art, slice, IN): from IN over the bottom edge up
--          to a seam under the content's well, IN in from the sides
UI.LOOK_ZONES = {}   -- each look's own `zones`, gathered by key
-- Every region of the looks other than the forged make's (UI.LookBuild), by name: what a kit records and a fade
-- fades. The rivets are made as a housing's size calls for them (h.rivets, recorded as they are made): a fade
-- takes them with the rest from UI.LookParts(h).
UI.LOOK_PARTS = { "shade", "halo", "edge", "pane", "frost", "glaze", "sky", "sheen", "foot", "light",
	"brushed", "plateSheen", "brushedLit", "metalEdge",
	"wellFill", "well", "rimTop", "rimBottom", "rimLeft", "rimRight", "footFill", "footWell", "calm" }
-- The parts that lie over the whole of a housing's face, not its edge (the riveted plate's brushing and sheen, a
-- well's dark; a look of its own file adds its own). A housing standing over its content (a map's border frame over the map)
-- lays them on a frame under the content instead; h.litMask goes with brushedLit, which it masks.
UI.LOOK_FACE = { "glaze", "brushed", "plateSheen", "brushedLit", "wellFill" }
-- The parts that lie behind a housing, on the world round it (the shade, the halo; a look of its own file adds its
-- own). A housing standing over its content lays them on a frame of their own under it, never over the content.
UI.LOOK_BEHIND = { "halo", "shade" }
local DARK, WHITE = { 0, 0, 0 }, { 1, 1, 1 }
local looked = setmetatable({}, { __mode = "k" })   -- housing -> function dressing it in the theme's look again

-- A look's `density` that lets `clear` of the world through at no Background and closes toward full as `power`
-- says: 1 - clear * (1 - a) ^ power.
function UI.LookDense(clear, power)
	return function(a) return 1 - clear * (1 - a) ^ power end
end

-- The glaze's tint: the panel's color, a little lighter and a little in your color (milky glass).
function UI.GlazeColor()
	local p, G = C.panel, LOOK.GLAZE
	local r, g, b = Blend(p[1], p[2], p[3], 1, 1, 1, G.lift)
	local ar, ag, ab = Theme.Accent()
	return Blend(r, g, b, ar, ag, ab, G.lean)
end

-- The built-in looks, each described as a look of its own file describes itself (UI.LookKind's fields), so the UI
-- asks every look the same questions (UI.LookMeta, UI.LookSays) and never goes by a look's name. Their regions are
-- the core's shared ones (UI.LOOK_PARTS), made on every housing.
do
	local CL, EC, RV = LOOK.CLEAR, LOOK.ECLIPSE, LOOK.RIVETED
	local function Ring(name, spec)
		return function() return UI.LookRingFiles(Shy.MEDIA .. "Ring" .. name, spec) end
	end
	UI.LOOK_BUILT = {
		forged = {
			name = "Forged", docks = "ornate", words = "A beveled steel frame with brackets in your color at its corners.", short = "A bracketed steel frame",
			forged = true, crisp = true, border = LOOK.FILL_IN, inset = 0, shade = false, keyShade = 1,
			strip = function(r, g, b, a) return r, g, b, a, true end,
			bar = "hatch", ground = "forged", slot = "bevel", ring = Ring("Forged", { grey = true, fine = true }),
			edgeRim = { lines = { { 2, 0, true } }, corners = "bracket" },
			-- A groove in the steel, the menu's rule on end.
			divider = { lines = { { 0, "dark", 0.55 }, { 1, "text", 0.16 } } },
		},
		steel = {
			name = "Glass", docks = "thin", words = "A pane of glass in a thin steel rim, lit along the top in your color.", short = "Glass in a steel rim",
			crisp = true, border = LOOK.FILL_IN, inside = 3, strength = 70,
			-- (The pane is as dense as the Background: its shade alone is half that, so it is never clearer.)
			density = function(a) return max(a, LOOK.SHADE_MID) end,
			window = LOOK.GLAZE.clear,
			strip = function(r, g, b, a) return r, g, b, a * STRIP_GLASS, true end,
			toneBorder = function(r, g, b)
				local m = Theme.skin.metal
				return Blend(r, g, b, m[1], m[2], m[3], 0.3)
			end,
			parts = { edge = true, light = true, glaze = "window" },
			bar = "glass", ground = "glass", slot = "hairline",
			ring = Ring("Glass", { grey = true, key = true, light = true, glow = 0.5, fine = true }),
			edgeRim = { lines = { { 1, 0, true } }, lights = true },
			-- A hairline of its steel rim.
			divider = { lines = { { 0, "metal", 0.45 } }, fade = 0.45 },
		},
		clear = {
			name = "Frosted", docks = "thin", words = "Frosted glass that softens the world behind it.", short = "Frosted glass",
			crisp = true, border = LOOK.FILL_IN, strength = 66, shade = CL.shade, lineAlpha = 0.6,
			density = function(a) return CL.ground[1] + CL.ground[2] * a end,
			window = LOOK.GLAZE.clear,
			strip = function() return STRIP_FROST[1], STRIP_FROST[2], STRIP_FROST[3], STRIP_FROST[4], false end,
			toneFill = function(r, g, b) return Blend(r, g, b, 1, 1, 1, 0.08) end,
			toneBorder = function(r, g, b) return Blend(r, g, b, 1, 1, 1, 0.22) end,
			-- (The frost, sky, sheen and foot are a piece's. A window wears the smooth glaze instead, under its content.)
			parts = { pane = true, light = true, frost = "screen", sky = "piece", sheen = "piece", foot = "piece", glaze = "window" },
			calm = UI.GROUND.calm,   -- (its frost and its band of light, behind a tooltip's words)
			bar = "frosted", ground = "frost", slot = "etched", ring = Ring("Frosted", { key = true, fine = true }),
			edgeRim = { lines = { { 1, 0, false, tone = { 1, 1, 1, 0.6 } }, { 1, 2, true } } },
			-- Etched into the frost: the cut catching the light, its shadow beside it.
			divider = { lines = { { 0, "light", 0.24 }, { 1, "dark", 0.18 } } },
		},
		eclipse = {
			name = "Eclipse", docks = "glow", words = "A dark slab with your color glowing around its edge.", short = "A dark slab, lit from behind",
			crisp = true, border = EC.inset, inside = 2, inset = EC.inset, strength = 65, shade = EC.shade, keyShade = 0,
			density = UI.LookDense(0.6, 2),
			strip = function(_, _, _, a) return SLAB[1], SLAB[2], SLAB[3], a, false end,
			toneFill = function(r, g, b) return Blend(r, g, b, SLAB[1], SLAB[2], SLAB[3], SLAB_TONE) end,
			toneBorder = function(r, g, b)
				local ar, ag, ab = Theme.Accent()
				return Blend(r, g, b, ar, ag, ab, 0.35)
			end,
			parts = { halo = true, pane = true }, pane = DARK, flare = true,
			bar = "backlit", ground = "obsidian", slot = "dark",
			ring = Ring("Eclipse", { key = true, light = true, glow = 0.45, fine = true }),
			edgeRim = { lines = { { 1, 0, true }, { 1, 1, false, tone = { 0, 0, 0, 0.5 } } }, halo = true, glow = 0.75 },
			-- The slab's dark hairline, your light getting round it.
			divider = { lines = { { -1, "accent", 0.16 }, { 0, "dark", 0.8 }, { 1, "accent", 0.16 } }, fade = 0.45 },
		},
		riveted = {
			name = "Riveted", docks = "ornate", words = "A plate of brushed steel, riveted along its seams.", short = "Riveted brushed steel",
			crisp = true, border = RV.inset, inside = 2, inset = RV.inset, strength = 78, shade = RV.shade,
			density = UI.LookDense(0.7, 2),
			strip = function(_, _, _, a) return STRIP_STEEL[1], STRIP_STEEL[2], STRIP_STEEL[3], a * STRIP_STEEL_A, false end,
			fill = function(r, g, b, a)
				r, g, b = Blend(r, g, b, STEEL[1], STEEL[2], STEEL[3], STEEL_TONE)
				return r, g, b, a
			end,
			toneFill = function(r, g, b) return Blend(r, g, b, STEEL[1], STEEL[2], STEEL[3], STEEL_TONE * 0.6) end,
			zones = { trim = LOOK.METAL_TRIM, well = { color = { 0.035, 0.037, 0.042 }, alpha = 0.62, solid = 0.62, art = LOOK.METAL_WELL, slice = LOOK.WELL_SLICE, IN = 3, GAP = 1 } },
			parts = { brushed = true, plateSheen = true, brushedLit = true, metalEdge = true, foot = "piece" },
			calm = UI.GROUND.calm,   -- (its brushing and its sheen)
			footAlpha = RV.foot, rivets = true,
			bar = "machined", ground = "brushed", slot = "riveted", ring = Ring("Riveted", { fine = true }),
			-- A seam between two plates: its dark gap, the next plate's edge catching the light.
			divider = { lines = { { 0, { 0.02, 0.022, 0.026 }, 0.7 }, { 1, "metal", 0.4 } } },
			edgeRim = { lines = { { 1, 0, false, tone = function()
				local m = Shy.Skin.colors.metal
				return m[1], m[2], m[3], 0.9
			end }, { 1, 1, true } }, corners = "rivet" },
		},
	}
	for key, def in pairs(UI.LOOK_BUILT) do
		UI.LOOK_NAMES[key], UI.LOOK_WORDS[key], UI.LOOK_SHORT[key] = def.name, def.words, def.short
		UI.LOOK_ZONES[key] = def.zones
	end
end

-- What a look says of itself: its own file's description (UI.LookKind), or a built-in look's (UI.LOOK_BUILT); nil for
-- no such look. UI.LookSays(key, look): one thing it says, of the look worn when none is named.
function UI.LookMeta(look)
	return KINDS[look] or UI.LOOK_BUILT[look]
end

-- Docked groups by the family of a look's border (its `docks`), written once a family: every preset of a look wears
-- its family's. In every family a join drops the corners and ornaments there (UI.Meet), and a housing at the screen's
-- edge stands flush with it.
--   groups   "joined": docked panels meet border to border, one outline round them; "separate": each a whole housing
--   gap      units between two separate housings, frame to frame (none: the dock's seam)
--   seam     where two joined panels meet: "line", a thin line in your color; "border", a line in the border's tone
--   margin   units of blank between what a housing holds and where its frame's art ends (UI.LookReach), the same on
--            all four sides and in every housing of the look; never under UI.LOOK_MARGIN
-- The least margin, and the one a family that names none keeps: the bars' least gap between their buttons.
UI.LOOK_MARGIN = 2
UI.LOOK_DOCKS = {
	-- (A glow or soft edge joins too, its line between; picked apart, each pane stands whole this far off the next.
	-- Its light needs room before the buttons.)
	glow = { groups = "joined", seam = "line", gap = 6, margin = 4 },
	-- (A thick or ornate border joins, a thin line between, its ornaments on the outer corners alone. Its own weight
	-- frames the buttons: the least margin.)
	ornate = { groups = "joined", seam = "line", margin = UI.LOOK_MARGIN },
	-- (A plain thin border runs on across the join as the seam. A line that thin reads cramped close to the buttons.)
	thin = { groups = "joined", seam = "border", margin = 4 },
}
UI.LOOK_DOCKS_DEFAULT = "ornate"
-- (`look`: a look's key, or a housing wearing one; nil: the look worn.)
function UI.LookDocks(look)
	if type(look) == "table" then look = type(look.look) == "string" and look.look or look.building end
	local m = UI.LookMeta(look or Theme.Look())
	return UI.LOOK_DOCKS[m and m.docks] or UI.LOOK_DOCKS[UI.LOOK_DOCKS_DEFAULT]
end
function UI.LookSays(key, look)
	local m = UI.LookMeta(look or Theme.Look())
	return m and m[key]
end

-- Whether a housing shows one of the core's shared regions (UI.LOOK_PARTS) in the look it wears: its `parts` say so,
-- "piece" only on one the world shows through (not a window, whose housing may stand over its content), "screen"
-- only on such a piece that isn't a window at all (a glazed window wears none), "window" only on a window.
function UI.LookWindow(h)
	return h ~= nil and not h.tip and h.owner ~= nil and h.owner.shyWindow == true
end
function UI.LookShows(h, part)
	local parts = UI.LookSays("parts", h.look)
	local on = parts and parts[part]
	if on == true then return true end
	if on == "piece" then return not h.solid end
	if on == "screen" then return not h.solid and not UI.LookWindow(h) end
	return on == "window" and UI.LookWindow(h)
end

-- A look of its own file (Looks/*.lua), registered once at load. Every field is optional but `name`:
--   name, words, short     its name, sentence and few words (UI.LOOK_NAMES, LOOK_WORDS, LOOK_SHORT)
--   zones                  its UI.LOOK_ZONES entry: trim, well, footWell (the zones above)
--   options                its options (Theme.AddLook): { key, label, kind = "choice" | "switch" | "slider",
--                          choices = { { value, text, item } } | min, max, step, default, desc }, read with
--                          Theme.LookOption (a choice's item: a game item's ID, its icon shown beside the choice)
--   density(a, h)          the ground behind what a housing holds at Background `a`: how dense it is on screen, 0 to 1,
--                          its shade and its fill together (none: `a`). The one source of every ground's opacity: a
--                          piece showing its shade solves its fill against it (UI.LookAlpha), any other ground is
--                          painted at it (UI.LookGround, UI.GroundAlpha). Still showing at Theme.LEAST, the least
--                          the Background goes to. h only as h.tip (a hover) and h.cap (a housing
--                          on screen): the answer is kept by those (UI.LookDense makes the usual curve)
--   window                 how much of that a window lets through (none: all of it): a glass look's windows are
--                          denser than its pieces, so text behind them fades to a ghost (LOOK.GLAZE.clear)
--   shade                  the shared shade's alpha under a piece on screen (false: none): it lays SHADE_MID of it over
--                          the piece, that much of the density the shade carries; inset the fill's inset
--   through(a)             how strongly its own art over the ground (a grain, a sky, boards) shows at Background `a`
--                          (UI.LookThrough; none: a ^ UI.GROUND.through)
--   fill(r, g, b, a, h)    the fill's color (UI.LookFill); strip(r, g, b, a, h) -> r, g, b, a, gloss (UI.LookStrip);
--                          h the housing when there is one (its accent, UI.LookAccent)
--   toneFill(r, g, b), toneBorder(r, g, b)   a control's fill and edge (UI.Skin)
--   track                  how much of the ground a bar's empty part lays over it (Kit:Track's ground; none:
--                          UI.GROUND.track)
--   surface               { file, alpha, color }: the face a plaque, a card or a nameplate wears in it, for a look
--                          whose buttons lay their face in their own pieces (UI.LookMaterial)
--   miniArt() -> { rim, rimSlice, band, out, run, join, sides = { Top, Foot, Left, Right } }   its mini border (h.mini:
--                          the look's own smaller, simpler make, worn by `mini` housings: UI.Panel's and kit:Plate's
--                          `mini = true`) as files, for a piece that can't wear a housing (a nameplate): the rim's nine
--                          slice, and each side's run BAND across, OUT past the edge, RUN long (tiling), running JOIN on
--                          past each corner (<file>Key what of it is in your color); a look whose border is its rim alone
--                          (a bezel) names no sides. `face`: what lies over the piece's face, in layers laid by its size
--                          (each { file, tile = units a side (none: stretched), alpha, accent = in your color, add =
--                          added, at = { u, v } where it starts in the tile }): a look whose face is its own (a sky)
--   ring(size, tpu) -> { file, key, light, span, glow }   its border round a circle `size` across (UI.LookRing): the art,
--                          what of it is in your color, its light (added, your color lifted `glow` toward white), laid
--                          `span` across on the circle's middle. `tpu`: the texels a unit wanted (none: the HUD's two; 1
--                          on a nameplate, which is shown at about a pixel a unit and an addon's picture has no smaller
--                          copies to shrink to); a look with one set only gives that
--   margin                 how far its border stands out past a piece's edge (UI.LookMargin), in units: what stands
--                          beside the piece (a nameplate's name, a line of words over a bar) keeps that clear. A
--                          number, or margin(mini, x) -> number: mini for its mini border, x the piece when there is
--                          one (its own options). None: its border lies inside the edge
--   rims                   false: no band round a placed content's well (UI.LookContent; drawn in the strip's color)
--   band(h)                the title bar it lays a window's head on (UI.HeadBand), or nil
--   folded(h)              the least height of a window's header plate while it is folded, or nil: its header's own
--                          (a frame that hangs something under its bar, the native look's portrait)
--   titleText(h)           the words it says a window's name in on that bar (UI.TitleWords), nil while the head's own
--                          stand
--   undress(h)             a housing leaves it for another look: give back what it changed of the window's own (its
--                          head's words, its × moved)
--   unfilled(h)            true: the housing's fill is put away, the look laying the whole ground itself (the native
--                          look's windows: the game's own background inside the game's own frame)
--   bar, slot              the bars' fill and the slots' finish it wears ("auto" picks)
--   buttonSlot             the finish an action button of ours wears, where the look has one of its own for them,
--                          whatever finish the other slots wear ("The game's" picked by name wins). The "native"
--                          finish is the game's own button art in the look's metal, and with it the game's main
--                          bar frame behind the main bar (Shy.Slot.GameBar)
--   bagSlot                the same for a slot of your bags: "native" is the game's item button, untinted, its slot
--                          art the look's own where it has one (UI.GamePiece)
--   bagPicture             false: an empty slot of your bags shows the slot's art alone, never its bag's picture
--   slotMask               a file: the mask its item button puts on its frame and icon (a slot wearing the "native"
--                          item art; the icon told with slot:Icon)
--   gameBags               "bag": the slots of the game's own bag windows wear its bag finish too (bagSlot)
--   bankSlot               "bag": the bank's slots wear its bag finish, not the bank's own gold
--   gilt                 how far a gilt slot follows your color (Theme.Gilt's lean: 1 unless told, 0 keeps the gold)
--   strength, wells       the Background strength and the Icon wells (percents) it is at its best at: a preset in
--                          it puts them on as it goes on (Theme.BestStrength, Theme.BestWells)
--   ground                 its slots' well, under whatever finish frames them (a key of Shy.Slot.GROUNDS)
--   build(h, kit)          its regions on a housing, made the first time the housing is dressed in it: kit.Reg(name,
--                          region) records one (on h[name]; shown, hidden and faded with the look), kit.Out(region,
--                          out, drop) fits one to the housing `out` past its edges, kit.owner, kit.to, kit.inset
--   dress(h, p)            the housing dressed in it (p as UI.LookDress's): show and paint its regions. In any other
--                          look every region it recorded, and its pools', is hidden
--   fit(h, g)              laid out by size while it is worn and the housing shown, only when what it goes by
--                          changed (UI.LookFit; h.dressed counts its dresses, for what a fit sets once a dress):
--                          g = { w, tall, per, head, foot,
--                          inset, to, sunk, cleared (its content stands clear of `content`: a window's body,
--                          UI.Body; lay work inside the edge only then), well = { l, t, r, b } (units in from the
--                          plate) or nil, rim = { pixels
--                          each side } or nil, content, footInfo (UI.LookFoot), title (UI.LookTitle: the head's
--                          title words, or nil), titleOwn (they're ours to ink), texel (units a texel of its edge's
--                          art is drawn at: its `crisp`) }; again when the UI's scale changes or the title's words
--                          change. Lay what runs along the frame with UI.LookBox, on whole pixels
--   crisp                  its frame is its edge's nine slice, laid with kit.Out (Kin.Lay): drawn on whole pixels at
--                          every scale (UI.Crisp), and its border, inside and the work its fit lays along the frame
--                          measured in that art's texels (UI.LookBorder, g.texel). A look whose frame is other art
--                          (a garden, the game's own) leaves it out: its nine slices are drawn crisp all the same
--   line(owner, line, strip) -> regions   what it lays over a header's line, made once a line, shown with the line
--                          while it is worn; lineAlpha the line's own alpha under them (0: put away). A region marked
--                          shyUnder lies under the head's words (the head's own material, over its strip): it stays
--                          on the piece when the line is stood over a window's frames (UI.LineOver). A second return,
--                          lay(): lays them again in the look's options as they are now, once a theme change
--   title(fontString, on)  a header's words dressed in it (on), or given back (on false: the core's ink is put back)
--   titleInk() -> r, g, b  the ink that reads on the ground it sets a title off on (UI.TitleInk: words it doesn't letter)
--   face                   names of its regions and pools that lie over the face (UI.LOOK_FACE): a housing standing
--                          over its content (the world map's border) lays them under that content (UI.LookFace),
--                          with any mask they are cut by (h.faceMasks)
--   calm                   how much of that face still shows behind a tooltip's words, 0 to 1 (UI.LookCalm): the fill's
--                          color is laid again over the rest. None said, UI.GROUND.calm
--   edge                   names of the rest: on its edge, its head or its foot band. Every region and pool a look
--                          lays is named in one or the other (a test holds every look to it)
--   corners                its corner accents, what stands at a corner and could be left off it: { TL = { names },
--                          TR =, BL =, BR = }. A corner standing against another piece wears none (UI.Meet), so
--                          pieces side by side keep the corners of their whole shape alone. A look that sizes
--                          them by the piece asks UI.Meet.Reach for the side to go by, and sets h.noCorners in
--                          its fit on a piece it gives none of its frame (one that carries no outline on)
--   sides                  what it lays along each side over its rim, which a side can do without: { T = { names },
--                          B =, L =, R = }. Two pieces side on side wear none down the join (UI.Meet): each
--                          leaves its own off, a long side with a small piece against it alone keeping its
--   behind                 those of its edge's that lie behind the piece, on the world round it (a halo,
--                          UI.LOOK_BEHIND): a housing standing over its content lays them under it (UI.LookFace)
--   text                   its own text effect (a Theme.TEXTS key), worn while the player picks none
--   scroll(area, thumb, track, on)   a scroll area's bar dressed its way (on), or given back (on false): it lays
--                          its own regions round the thumb and the track, keeps them shown as those are, and puts
--                          away what it doesn't wear (the track's alpha); the core keeps the bar's moving parts
--   content                how much further in than the family's own margins a window lays its content, so it
--                          stands clear of the look's work (UI.LookContentIn: a number, a table of four, or a
--                          function(housing))
--   border                 how far in from the piece's edge the frame's inner face stands (UI.LookBorder: a
--                          number for all four sides, { left, top, right, bottom }, or function(housing) for a
--                          frame that sizes itself: Heritage's Frame option). A header's icon and title nest
--                          inside its left, its controls inside its right, native and custom alike; content
--                          on screen inside the widest (UI.LookFillIn). A built-in look's is in UI.LOOK_BUILT.
--   inside                 where its frame's art ends on each side, when that is further in than its border: what is
--                          laid over a housing (a head's alarm, a bar's fill) stands flush there (UI.LookInside: a
--                          number, a table of four, or function(housing)). A built-in look's is in UI.LOOK_BUILT
--   holds                  how far in from where its frame's art ends a content its owner places stands (a map, a
--                          picture: UI.LookHold): a number, or function(housing). None said, LOOK.HOLD
--   docks                  the family of its border, a key of UI.LOOK_DOCKS: how docked groups' housings stand in it
--   reach                  where its frame's art visibly ends, when its border keeps a gap past that (UI.LookReach): a
--                          number, a table of four, or function(housing). None said, its inside
--   flush                  where its frame's art stands over what the housing holds (its owner's shyLineOver): how
--                          far in content that sits flush stands, its edge under the art (UI.LookHold): a number, a
--                          table of four, or function(housing). None said, it stands clear by `holds`
--   sunk                   the shadow such a content sinks under at its edges (UI.LookSunk): { depth, dark, tight
--                          depth, tight dark }, or false for none. None said, LOOK.SUNK
--   under                  how far a fill may run on under its frame, where the frame stands over what the housing
--                          holds (its owner's shyLineOver): a number, a table of four, or function(housing). None
--                          said, a fill stops at its inside (UI.LookBed)
--   out                   how far past the piece's edge the frame is drawn (UI.LookOut: a number, or
--                          function(housing)); none said, it keeps inside the edge
--   kin                    another kind's key whose regions it wears as its own: one set on a housing for the two,
--                          never built twice (the retail look on the native look's)
--   gameArt                the game's own art stays where the game draws it while it is worn (UI.LookGameArt): the
--                          gryphons and the bands behind the action bars and the micro menu
--   metal                  { r, g, b } or function() -> it: the metal our rings, dials and frames wear in it (UI.LookMetal,
--                          Theme's skin.metal), where the theme's steel would stand apart from the look's own
--   unlit                  no light of your color on our pieces while it is worn (UI.LookLight: a plaque's top, a
--                          dial's beam): the game lights none of its own
--   letters                { object, title = { r, g, b }, under = { r, g, b } }: how it letters the words on our pieces
--                          at the top of the screen (UI.LookLetters): the game's font object's face at the piece's own
--                          size, a title's ink and the line's under it, where the theme's would stand apart
--   floor(t, to, inset)    lays the ground our plaques' words stand on over `to`, `inset` in (UI.LookFloor): the rock of
--                          the game's own windows
--   inks                   { head = { r, g, b } }: the ink our headings and names wear in it (UI.LookInks, Theme's
--                          ui.head), where the theme's would stand apart from the look's own lettering
--   key                    its buttons' make (UI.KEY_MAKES): a built-in look's; a look of its own file sets
--                          UI.KEY_MAKES[key] beside its kind
--   forged                 it wears the forged make: its edge, brackets, caps and facets, its brackets its corners
--   parts                  the core's shared regions it shows (UI.LOOK_PARTS: halo, edge, pane...), by name: true on
--                          every housing, "piece" on one the world shows through only, "window" on a window only
--                          (UI.LookShows); pane the pane's
--                          tint, footAlpha the foot's
--   flare                  its header line flares from its middle; rivets: rivets along its seams
--   keyShade               the shade under a key in it (UI.LookMaterial), where it isn't its `shade`
--   accentLines            false: no accent lines of ours in it (a header's line, a tab's mark, the brand's lines)
--   heads                  { lead, header }: the game's font whose color a page's title (UI.Lead) and a section's
--                          header (UI.Header) wear in it, by its name. None: the theme's heading ink
--   foot                   { fill, fillA, rule, ruleA }: a window's foot band its own way (UI.PaintFoot)
--   names                  how many points larger unit frames draw names in it (Theme.NameBoost; none: 1)
--   titleBar               its windows say their name in a title bar and hold the family's mark in a portrait: a
--                          window's own heading and mark over its words stand down
--   chrome() -> metal      the game's own windows keep the game's chrome in it, in this metal ("bronze", "silver")
--   chromeColors           { [metal] = { metal, edge, glyph, lit, idle, strip } }: the game's chrome in each metal `chrome`
--                          names, for our pieces standing in its place (the minimap's rim and tools)
--   caption                the talk stage names who speaks on a caption plaque
--   edgeRim                the screen edge's rim in it (ShyCore's Edge): { lines = { { width, inset, colored, tone =
--                          { r, g, b, a } or function }, ... }, lights (the hover's light along top and foot), corners
--                          ("bracket", "rivet"), halo (the corners' glow at the halo's size), glow (its strength) }.
--                          None: the forged look's
--   divider                the line between two things side by side on one line, its own way (UI.Divider: lines,
--                          tall, fade, dash). None: the family's groove
--   check                  its check box in art of its own (UI.LookCheck): { W, H, BOX, PIECES, Put(t, piece) }, the art
--                          W by H with the box BOX a side inside it. Put draws a piece on a texture: "box", "tick",
--                          and "off", the tick out of use. PIECES: the name the game gives each. None: the family's box
function UI.LookKind(key, def)
	KINDS[key] = def
	UI.LOOK_NAMES[key], UI.LOOK_WORDS[key], UI.LOOK_SHORT[key] = def.name, def.words or "", def.short or def.name
	UI.LOOK_ZONES[key] = def.zones
	for _, name in ipairs(def.face or {}) do UI.LOOK_FACE[#UI.LOOK_FACE + 1] = name end
	for _, name in ipairs(def.behind or {}) do UI.LOOK_BEHIND[#UI.LOOK_BEHIND + 1] = name end
	Theme.AddLook(key, def.options)
	Theme.SetLookText(key, def.text)   -- its own text effect, worn while none is picked
	return def
end

-- Whether a look keeps the game's own art (its kind's `gameArt`): the worn one when none is named.
function UI.LookGameArt(look)
	local kind = KINDS[look or Theme.Look()]
	return kind ~= nil and kind.gameArt == true
end

-- A look's own check box (its kind's `check`), or nil where it wears the family's: the worn one when none is named.
function UI.LookCheck(look)
	local kind = KINDS[look or Theme.Look()]
	return kind and kind.check or nil
end

-- A part kept as Forever's or ours (a plate's border, a frame's bars) as it is worn: "look" follows the look, the
-- game's ("game") while it wears the game's art, else ours (`ours`, "theme" unless told). Any other pick stands.
function UI.LookPart(value, ours)
	if value ~= "look" then return value end
	return UI.LookGameArt() and "game" or ours or "theme"
end

-- The same for a unit frame's or a nameplate's part (`kind`: "frames" or "plates"). On "look", the unit style worn
-- says first (Theme.StylePart), then the look. Any other pick is the player's own and stands.
function UI.StylePart(kind, part, value, ours)
	if value == "look" then
		local says = Theme.StylePart(kind, part)
		if says ~= nil then return says end
	end
	return UI.LookPart(value, ours)
end

-- Whether a look lights nothing of ours in your color (its kind's `unlit`): the worn one when none is named.
function UI.LookUnlit(look)
	local kind = KINDS[look or Theme.Look()]
	return kind ~= nil and kind.unlit == true
end

-- A light of your color on one of our pieces (a plaque's top, a dial's beam), registered once: put away while an unlit
-- look is worn, whatever its owner shows or hides; back as its owner last wanted it once another look is.
--   UI.LookLight(texture) -> texture
do
	local wanted = setmetatable({}, { __mode = "k" })   -- texture -> shown, as its owner last asked
	local busy = false
	local function Keep(t)
		if busy then return end
		wanted[t] = t:IsShown() and true or false
		if wanted[t] and UI.LookUnlit() then
			busy = true
			t:Hide()
			busy = false
		end
	end
	local function Wanted(t)
		if busy then return end
		wanted[t] = false
	end
	function UI.LookLight(t)
		if wanted[t] ~= nil then return t end
		hooksecurefunc(t, "Show", Keep)
		hooksecurefunc(t, "SetShown", Keep)
		hooksecurefunc(t, "Hide", Wanted)
		Keep(t)
		return t
	end
	local was   -- (Only a look that lights or unlights them changes anything.)
	Shy:On("SHY_THEME", function()
		local unlit = UI.LookUnlit() and true or false
		if unlit == was then return end
		was = unlit
		busy = true
		for t, want in pairs(wanted) do t:SetShown(want and not unlit) end
		busy = false
	end)
end

-- How a look letters the words on our pieces (its kind's `letters`), or nil: the theme's font and inks.
function UI.LookLetters(look)
	local kind = KINDS[look or Theme.Look()]
	local letters = kind and kind.letters
	if not letters then return nil end
	local object = _G[letters.object]
	local file = object and object:GetFont()
	if not file then return nil end
	return { file = file, title = letters.title, under = letters.under }
end

-- The ground a look lays under our plaques' words (its kind's `floor`), on texture `t` over `to`: true when one is
-- laid, else `t` is hidden.
function UI.LookFloor(t, to, inset)
	local kind = KINDS[Theme.Look()]
	if not (kind and kind.floor) then
		t:Hide()
		return false
	end
	kind.floor(t, to, inset or 0)
	t:Show()
	return true
end

-- The inks a look names for our words (its kind's `inks`), or nil: the theme's.
function UI.LookInks(look)
	local kind = KINDS[look or Theme.Look()]
	return kind and kind.inks or nil
end

-- The metal a look names for our own rings and dials (its kind's `metal`), or nil: the theme's steel.
function UI.LookMetal(look)
	local kind = KINDS[look or Theme.Look()]
	local metal = kind and kind.metal
	if type(metal) == "function" then metal = metal() end
	return type(metal) == "table" and metal or nil
end

-- A number pair 0 to 1 of a housing's own (salt: one use's), the same each time it is asked: where a tiling sheet
-- starts on it, so no two pieces are stamped from the same place. From its owner's shySeedKey or name, else its own identity.
-- (Its two sums are stirred into each other and squared round a prime a few times. Else names a letter apart, like
-- glint1 and glint2, land side by side and a look's scattered stars clump. The squares stay whole in a double.)
do
local SEED = { PRIME = 67108859, ROUNDS = 3, MIX = { 3, 5 }, ADD = { 7919, 104729 } }
function UI.LookSeed(h, salt)
	salt = salt or ""
	-- (A housing keeps each pair it was asked: they are asked at every fit.)
	local kept, keptB = h.seeds, h.seedsB
	if kept and kept[salt] then return kept[salt], keptB[salt] end
	local key = h.seedKey
	if not key then
		local owner = h.owner
		-- (An owner that stands for others with it (chat's windows, one a tab) names one key for them all, so each
		-- wears the same: shySeedKey. Else its own name.)
		key = owner.shySeedKey or (owner.GetName and owner:GetName()) or nil
		if type(key) ~= "string" then key = tostring(owner) end
		h.seedKey = key
	end
	local s = key .. salt
	local a, b = 5381, 7
	for i = 1, #s do
		local c = s:byte(i)
		a = (a * 33 + c) % 4294967296
		b = (b * 31 + c * 7) % 2147483647
	end
	local p = SEED.PRIME
	local x, y = (a + SEED.MIX[1] * b) % p, (b + SEED.MIX[2] * a) % p
	for _ = 1, SEED.ROUNDS do
		x, y = (x * x + SEED.ADD[1]) % p, (y * y + SEED.ADD[2]) % p
	end
	x, y = x / p, y / p
	if h.kinds then
		if not kept then
			kept, keptB = {}, {}
			h.seeds, h.seedsB = kept, keptB
		end
		kept[salt], keptB[salt] = x, y
	end
	return x, y
end
end

-- One of a list, a piece's own (salt: one use's), the same each time it is asked: a piece keeps its pick for as long
-- as it keeps its name (UI.LookSeed: a named window's for good, an unnamed frame's for the session). x: a housing, or
-- a frame (a header's owner, a button); nothing: the list's first.
--   local gem = UI.LookPick(h, GEMS, "gem")   -- this housing's gem
function UI.LookPick(x, list, salt)
	if not x or #list == 0 then return list[1] end
	local h = x.owner and x or { owner = x }
	local u = UI.LookSeed(h, salt)
	return list[min(#list, floor(u * #list) + 1)]
end

-- A look's movement, run by the game itself (an animation on the region: no Lua a frame, nothing on a hidden
-- region). Each is made once on a region and set again with every call; UI.LookStill stops them all. A region moving
-- so takes a ramp as one color (Theme's shyFlat: an animated alpha shows a gradient as white); tint it after.
--   UI.LookBreath(t, period, low)            a looping fade from whole to `low` and back over `period` seconds
--   UI.LookTwinkle(t, wait, long)            it comes up and goes over `long` seconds, then rests `wait` seconds; again
--   UI.LookDrift(t, dx, dy, time, rest)      it drifts dx, dy units over `time` seconds, coming up as it starts and
--                                            fading as it goes, rests `rest` seconds (none given: none); again
function UI.LookBreath(t, period, low)
	t.shyFlat = true
	local group = t.shyBreath
	if not group then
		group = t:CreateAnimationGroup()
		group:SetLooping("BOUNCE")
		local fade = group:CreateAnimation("Alpha")
		fade:SetFromAlpha(1)
		fade:SetSmoothing("IN_OUT")
		t.shyBreath, t.shyBreathFade = group, fade
	end
	low = low or 0.6
	if t.shyBreathLow ~= low or t.shyBreathPeriod ~= period then
		t.shyBreathLow, t.shyBreathPeriod = low, period
		t.shyBreathFade:SetToAlpha(low)
		t.shyBreathFade:SetDuration(period / 2)
	end
	if not group:IsPlaying() then group:Play() end
end

function UI.LookTwinkle(t, wait, long)
	t.shyFlat = true
	local group = t.shyTwinkle
	if not group then
		group = t:CreateAnimationGroup()
		group:SetLooping("REPEAT")
		local up = group:CreateAnimation("Alpha")
		up:SetFromAlpha(0)
		up:SetToAlpha(1)
		up:SetOrder(1)
		local down = group:CreateAnimation("Alpha")
		down:SetFromAlpha(1)
		down:SetToAlpha(0)
		down:SetOrder(2)
		local rest = group:CreateAnimation("Alpha")
		rest:SetFromAlpha(0)
		rest:SetToAlpha(0)
		rest:SetOrder(3)
		t.shyTwinkle, t.shyTwinkleParts = group, { up, down, rest }
	end
	long, wait = long or 0.9, max(0.01, wait or 0.01)
	-- (Durations are set only when the pace changed. A group already playing is left to run; a stopped one starts
	-- again from nothing.)
	local paced = t.shyTwinkleLong ~= long or t.shyTwinkleWait ~= wait
	if paced then
		t.shyTwinkleLong, t.shyTwinkleWait = long, wait
		local parts = t.shyTwinkleParts
		parts[1]:SetDuration(long * 0.35)
		parts[2]:SetDuration(long * 0.65)
		parts[3]:SetDuration(wait)
	end
	if group:IsPlaying() then
		if paced then t:SetAlpha(0) end
		return
	end
	t:SetAlpha(0)
	group:Play()
end

function UI.LookDrift(t, dx, dy, time, rest)
	t.shyFlat = true
	local group = t.shyDrift
	if not group then
		group = t:CreateAnimationGroup()
		group:SetLooping("REPEAT")
		local move = group:CreateAnimation("Translation")
		move:SetOrder(1)
		local up = group:CreateAnimation("Alpha")
		up:SetFromAlpha(0)
		up:SetToAlpha(1)
		up:SetOrder(1)
		local down = group:CreateAnimation("Alpha")
		down:SetFromAlpha(1)
		down:SetToAlpha(0)
		down:SetOrder(1)
		local pause = group:CreateAnimation("Alpha")
		pause:SetFromAlpha(0)
		pause:SetToAlpha(0)
		pause:SetOrder(2)
		t.shyDrift, t.shyDriftParts = group, { move, up, down, pause }
	end
	dx, dy, rest = dx or 0, dy or 0, max(0.01, rest or 0.01)
	-- (As a twinkle: set only when changed; a stopped group starts again from nothing.)
	local set = t.shyDriftSet
	local paced = not (set and set[1] == dx and set[2] == dy and set[3] == time and set[4] == rest)
	if paced then
		if not set then
			set = {}
			t.shyDriftSet = set
		end
		set[1], set[2], set[3], set[4] = dx, dy, time, rest
		local parts = t.shyDriftParts
		local move, up, down, pause = parts[1], parts[2], parts[3], parts[4]
		move:SetOffset(dx, dy)
		move:SetDuration(time)
		up:SetDuration(time * 0.3)
		down:SetStartDelay(time * 0.3)
		down:SetDuration(time * 0.7)
		pause:SetDuration(rest)
	end
	if group:IsPlaying() then
		if paced then t:SetAlpha(0) end
		return
	end
	t:SetAlpha(0)
	group:Play()
end

function UI.LookStill(t)
	if t.shyBreath then t.shyBreath:Stop() end
	if t.shyTwinkle then t.shyTwinkle:Stop() end
	if t.shyDrift then t.shyDrift:Stop() end
end

-- A small button that has something for you: a glow in the accent breathing under it and a sheen crossing it now and
-- then, both run by the game (UI.LookBreath, UI.LookDrift); nothing at all while it is off or hidden.
--   UI.Glimmer(button, on, color)   -- color: { r, g, b } for the glow, else the accent
local GLIMMER = { reach = 1.9, breath = 2.4, low = 0.35, cross = 0.8, rest = 4.5 }
function UI.Glimmer(button, on, color)
	on = on and true or false
	if button.shyGlimmer == on and button.shyGlimmerColor == color then return end
	button.shyGlimmer, button.shyGlimmerColor = on, color
	local g = button.shyGlimmerParts
	if on and not g then
		g = {}
		local w, h = button:GetWidth(), button:GetHeight()
		g.glow = button:CreateTexture(nil, "BACKGROUND", nil, 7)
		g.glow:SetTexture(Shy.MEDIA .. "Glow")
		g.glow:SetBlendMode("ADD")
		g.glow:SetPoint("CENTER")
		g.glow:SetSize(w * GLIMMER.reach, h * GLIMMER.reach)
		-- (The sheen crosses inside the button only: a frame of its own clips it.)
		g.clip = CreateFrame("Frame", nil, button)
		g.clip:SetAllPoints()
		g.clip:SetClipsChildren(true)
		g.sheen = g.clip:CreateTexture(nil, "OVERLAY")
		UI.Mipped(g.sheen, Shy.MEDIA .. "Sheen")
		g.sheen:SetBlendMode("ADD")
		g.sheen:SetSize(h, h)
		g.sheen:SetPoint("CENTER", button, "LEFT", -h / 2, 0)
		button.shyGlimmerParts = g
	end
	if not g then return end
	g.glow:SetShown(on)
	g.clip:SetShown(on)
	if on then
		Theme.Tint(g.glow, color or Theme.Accent)
		UI.LookBreath(g.glow, GLIMMER.breath, GLIMMER.low)
		UI.LookDrift(g.sheen, button:GetWidth() + g.sheen:GetWidth(), 0, GLIMMER.cross, GLIMMER.rest)
	else
		UI.LookStill(g.glow)
		UI.LookStill(g.sheen)
	end
end

-- The accent a housing (or a header's owner) wears: a sample's own (UI.Panel's opts.accent: a preset's card shows
-- that preset's color while another is worn), else the theme's; a function either way, giving r, g, b. Tint with it
-- as with Theme.Accent (the theme's, passed as itself, follows a ramp).
function UI.LookAccent(x)
	return x and (x.accent or x.shyAccent) or Theme.Accent
end

-- A look option as a housing (or a header's owner) wears it: a sample's own (UI.Panel's opts.options: a preset's
-- card shows that preset's Frame or Wear while others are worn), else the theme's (Theme.LookOption). `look`: the
-- look it is asked of (the housing's own unless told). A look kind reads every option through this.
function UI.LookOption(x, key, look)
	local own = x and (x.options or x.shyOptions)
	if own and own[key] ~= nil then return own[key] end
	look = look or (x and (x.building or x.look)) or Theme.Look()
	return Theme.LookOption(look, key)
end

-- Pixels a unit where a housing stands, or nil while it can't be told.
function UI.LookPixel(h)
	if h.told then return h.told[3] end
	return UI.Per(h.owner)
end

-- A texture `size` pixels square, `x` and `y` whole pixels in from the plate's left (or right) and top (or foot)
-- edge: a cell of art drawn a texel a pixel lands on whole pixels wherever the housing's edges fall (as the rivets).
function UI.LookStamp(h, t, x, y, size, per, right, bottom)
	local to, inset = h.to, h.inset
	local corner = (bottom and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
	t:ClearAllPoints()
	t:SetPoint(corner, to, corner, right and -inset[3] - x / per or inset[1] + x / per, bottom and inset[4] + y / per or -inset[2] - y / per)
	t:SetSize(size / per, size / per)
end

-- A region `l`, `top`, `r`, `b` units in from a fitted housing's left, top, right and foot (a look kind's fit: its
-- `g`), each edge on a whole pixel where it stands. A look lays what runs along its frame by this, its measures in its
-- edge art's texels times g.texel (the units a texel of that art is drawn at: UI.LookCrisp), so the work round a crisp
-- frame stays where it was drawn to stand on it.
function UI.LookBox(t, g, l, top, r, b)
	local per, inset = g.per, g.inset
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", g.to, "TOPLEFT", UI.Px(inset[1] + l, per), -UI.Px(inset[2] + top, per))
	t:SetPoint("BOTTOMRIGHT", g.to, "BOTTOMRIGHT", -UI.Px(inset[3] + r, per), UI.Px(inset[4] + b, per))
end

-- Whether a housing `w` by `tall` has room for a nine slice of its edge art `texels` across (its two margins), laid
-- `reach` past it. Its slices are drawn h.crisp units a texel (Kin.LayOne), so a floor in texels shrinks with them.
function UI.LookRoom(h, w, tall, texels, reach)
	local least = (h.crisp or 1) * texels - 2 * (reach or 0)
	return w >= least and tall >= least
end

-- A pool of like regions a look lays as many of as a housing's size calls for (rivets, bolts, ember spots): made
-- when first asked, recorded with the housing's parts, hidden with its look.
--   local pool = UI.LookPool(h, "bolt", "BORDER", 2)   -- made once; the same pool when asked again
--   pool:Get(i) -> the i-th texture; pool:Done(used) hides the ones past `used`
-- A pool over the housing's face (named in its look's `face`, or `face` true) is laid under the content on a housing
-- that stands over it (UI.LookFace), as the face's other parts are.
local Kin = { Pool = {}, UNDER = { BACKGROUND = 4, BORDER = 6, ARTWORK = 7, OVERLAY = 7 }, OPTION_GAP = 16, OPTION_ROW = 46 }   -- the kinds' machinery
Kin.Pool.__index = Kin.Pool
Kin.NONE = { 0, 0, 0, 0 }   -- no inset
Kin.NONE_OUTS = {}   -- (a housing with nothing laid past it)
Kin.NONE_LIST = {}

-- A region laid `out` past a housing's edges (`drop` lower: a shade), on whole pixels where the housing stands. A
-- frame's nine slice (art sliced a texel a unit, UI.LookWear's `slice`) is drawn crisp there (UI.Crisp): each texel
-- on whole pixels, or each pixel on a texel of a mip. Recorded, so every fit lays it again at the scale it stands at
-- then (Kin.LayAll). The one way a look lays its edge: kit.Out and the core's own (UI.LookBuild), a plate's edge too
-- (UI.LookLay).
-- `lazy`: a look's own part, shown only by its dress and its fit. It waits to be laid till the housing is fitted and
-- it shows (most of a housing's parts belong to other looks): Kin.LayShown lays it then.
function Kin.Lay(h, region, out, drop, lazy)
	h.outs = h.outs or {}
	local o = h.outs[region]
	if not o then
		o = {}
		h.outs[region] = o
	end
	o[1], o[2], o.lazy = out or 0, drop or 0, lazy
	if lazy and not h.fitted then
		o.stale = true
	else
		Kin.LayLive(h, region, o)
	end
end
-- Laid now, or a lazy part hidden now once it shows.
function Kin.LayLive(h, region, o)
	if o.lazy and not region:IsShown() then
		o.stale = true
	else
		Kin.LayOne(h, region, o)
	end
end
-- The lazy parts shown since they were left: at the end of every fit and every dress (one dressed before it has a size
-- is drawn all the same).
function Kin.LayShown(h)
	for region, o in pairs(h.outs or Kin.NONE_OUTS) do
		if o.stale and region:IsShown() then Kin.LayOne(h, region, o) end
	end
end
function Kin.LayOne(h, region, o)
	local to, inset, per = h.to, h.inset, h.per
	local a = Kin.art[region]
	local k = (a and a[4] and h.crisp) or 1
	o.stale = nil
	-- Its own scale says how big a texel is drawn. A scaled region reads its offsets in its own units, so each is over
	-- k (the game's own party pose divides a scaled shadow's offset so). Kept on it, not read: a nameplate's regions
	-- can't be measured. (A region starts at 1.)
	if (o.k or 1) ~= k then
		o.k = k
		region:SetScale(k)
	end
	local out, drop = o[1], o[2]
	-- (A face across a join reaches to the gap's middle, where the face beside it meets it: UI.LookJoin.)
	local j = h.joinOut and Kin.OfFace(h, region, o) and h.joinOut or Kin.NO_JOIN
	local l, t, r, b = Kin.Reach(inset[1] - out, j[1]), Kin.Reach(inset[2] - out, j[2]), Kin.Reach(inset[3] - out, j[3]), Kin.Reach(inset[4] - out, j[4])
	-- When a headered housing hides its header background (and border), start the shade/face (and outer border) below the header.
	local ch = UI.ChromeOf(h.owner)
	if ch and ch.role ~= "header" and (h.zoneHead or 0) > 0 and not h.owner.shyHeadless then
		if ch.headBg <= 0.001 and (region == rawget(h, "shade") or region == rawget(h, "halo")
			or region == rawget(h, "frost") or region == rawget(h, "glaze") or region == rawget(h, "sky")
			or region == rawget(h, "sheen") or region == rawget(h, "brushed") or region == rawget(h, "plateSheen")
			or region == rawget(h, "brushedLit") or region == rawget(h, "galaxyDepth") or Kin.OfFace(h, region, o)
			or (ch.headBorder <= 0.001 and (region == rawget(h, "edge") or region == rawget(h, "pane")
				or region == rawget(h, "metalEdge") or region == h.owner.shyEdge
				or (h.plateSet and region == h.plateSet.edge)))) then
			t = t + h.zoneHead
		end
	end
	-- (Its two corners set again replace the last: only this lays it, so nothing else is there to clear.)
	region:SetPoint("TOPLEFT", to, "TOPLEFT", UI.Px(l, per) / k, -UI.Px(t + drop, per) / k)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -UI.Px(r, per) / k, UI.Px(b - drop, per) / k)
end
-- How far in from the housing's frame a side of a region is laid: its own step, or past the edge to a join's middle.
function Kin.Reach(own, join)
	if join > 0 then return -join end
	return own
end
Kin.NO_JOIN = { 0, 0, 0, 0 }
-- Whether a region is one of its look's face (a kind's `face`, by name on the housing). Kept on its lay once found:
-- a region is the same part for good. (Read raw: a part not made yet is not this region, and asking would make it.)
function Kin.OfFace(h, region, o)
	if o.face then return true end
	local kind = KINDS[h.look]
	for _, name in ipairs(kind and kind.face or Kin.NONE_FACE) do
		if rawget(h, name) == region then
			o.face = true
			return true
		end
	end
	return false
end
Kin.NONE_FACE = {}
function Kin.LayAll(h)
	for region, o in pairs(h.outs or Kin.NONE_OUTS) do Kin.LayLive(h, region, o) end
	Kin.LayFill(h)
end
-- A housing's fill, set in under its frame by the look's `inset` (a crisp look's in its art's texels, drawn as its
-- frame is: UI.LookBorder's Fitted), on whole pixels. Laid when dressed and at each new scale.
function Kin.LayFill(h)
	local lay = h.fillLay
	if not lay then return end
	local inset = lay.inset
	local l, t, r, b = inset, inset, inset, inset
	if type(inset) == "table" then l, t, r, b = inset[1], inset[2], inset[3], inset[4] end
	l, t, r, b = Kin.Fitted(h.look, h, l, t, r, b)
	local per, at = h.per, lay.at
	local j = h.joinOut or Kin.NO_JOIN
	local ch = UI.ChromeOf(h.owner)
	if ch and ch.role ~= "header" and (h.zoneHead or 0) > 0 and not h.owner.shyHeadless
		and (ch.headBg < 0.999 or ch.bodyBg < 0.999) then
		t = max(t, h.zoneHead)
	end
	l, t = UI.Px(at[1] + Kin.Reach(l, j[1]), per), UI.Px(at[2] + Kin.Reach(t, j[2]), per)
	r, b = UI.Px(at[3] + Kin.Reach(r, j[3]), per), UI.Px(at[4] + Kin.Reach(b, j[4]), per)
	local was = h.fillAt
	if was and was[1] == l and was[2] == t and was[3] == r and was[4] == b then return end
	was = h.fillOwn or {}
	h.fillOwn, h.fillAt = was, was
	was[1], was[2], was[3], was[4] = l, t, r, b
	local fill, to = lay.fill, lay.to
	fill:ClearAllPoints()
	fill:SetPoint("TOPLEFT", to, "TOPLEFT", l, -t)
	fill:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r, b)
end
function UI.LookLay(h, region, out, drop)
	if h then Kin.Lay(h, region, out, drop) end
end
-- Where a side's border is left off for a join (UI.Meet), the face reaches out over the gap to the piece beside it:
-- left, top, right, bottom in the housing's own units (0: its own edge). Pieces joined read as one ground.
function UI.LookJoin(h, l, t, r, b)
	local was = h.joinOut or Kin.NO_JOIN
	if was[1] == l and was[2] == t and was[3] == r and was[4] == b then return end
	local out = nil
	if l ~= 0 or t ~= 0 or r ~= 0 or b ~= 0 then
		-- (Its own list, filled in place: joins change as pieces move.)
		out = h.joinOwn or {}
		h.joinOwn = out
		out[1], out[2], out[3], out[4] = l, t, r, b
	end
	h.joinOut = out
	Kin.LayAll(h)
end
function Kin.Pool:Get(i)
	local t = self.list[i]
	if t then Theme.Wake(t) else
		t = self.h.owner:CreateTexture(nil, self.layer, nil, self.sublevel)
		self.list[i] = t
		if self.h.make then self.h.make(self.name .. i, t, true) end
		Kin.Claim(t)
		if self.face and self.h.faceOn then t:SetParent(self.h.faceOn) end
	end
	return t
end
function Kin.Pool:Done(used)
	for i = used + 1, #self.list do self.list[i]:Hide() end
end
-- A look option's choice may name a game item (choice.item: its ID): its icon shows beside the choice (the grove's
-- gems), or its own picture (choice.icon).
function Kin.ChoiceIcon(choice)
	if choice.icon then return choice.icon end
	if choice.item then return C_Item.GetItemIconByID(choice.item) end
end
function Kin.Listed(list, name)
	for _, n in ipairs(list or {}) do
		if n == name then return true end
	end
	return false
end
function UI.LookPool(h, name, layer, sublevel, face)
	local pool = h.pools[name]
	if not pool then
		local kind = h.building or h.look
		pool = setmetatable({ h = h, name = name, layer = layer or "BORDER", sublevel = sublevel or 0, list = {},
			kind = kind, face = face == true or Kin.Listed(KINDS[kind] and KINDS[kind].face, name) }, Kin.Pool)
		h.pools[name] = pool
	end
	return pool
end

-- A region of a look kind's (or a pool's) moved under a game window's own art, keeping its order among the others
-- (a housing built round a window of the game's lays the looks' regions in its BACKGROUND layer: `make`'s third
-- argument says a region is a kind's).
function UI.LookUnder(region)
	local layer, sub = region:GetDrawLayer()
	local at = Kin.UNDER[layer] or 6
	if layer == "BACKGROUND" then at = min(5, max(4, at + floor((sub or 0) / 8))) end
	region:SetDrawLayer("BACKGROUND", at)
end

-- The art a look's region wears, set again every time its housing (or its line) is dressed: a region whose picture
-- something else replaced (a skin's sweep over a game frame it stands on, a restore) comes back with the next dress,
-- never drawn as a solid block of its tint until a reload. And it is marked ours, so a skin leaves it be.
--   UI.LookWear(region, file, wrapH, wrapV, slice, tiled)   -- a file: its wrap, a nine slice's margin, tiled both ways
--   UI.LookWear(region, { atlas = name })                   -- an atlas of the game's
-- (UI.LookArt is the looks' files and measures, a table.)
Kin.art = setmetatable({}, { __mode = "k" })   -- region -> its art
function Kin.Again(region)
	local a = region and Kin.art[region]
	if not a then return end
	if a.atlas then
		region:SetAtlas(a.atlas)
	else
		UI.Mipped(region, a[1], a[2], a[3])
		if a[4] then region:SetTextureSliceMargins(a[4], a[4], a[4], a[4]) end
		if a[5] then
			region:SetHorizTile(true)
			region:SetVertTile(true)
		end
	end
end
function Kin.Claim(region)
	local skin = Shy.Skin
	if skin and skin.Claim then skin.Claim(region) end
end
function UI.LookWear(region, file, wrapH, wrapV, slice, tiled)
	local a = Kin.art[region]
	if type(file) == "table" then
		Kin.art[region] = file
	elseif a and not a.atlas then
		a[1], a[2], a[3], a[4], a[5] = file, wrapH, wrapV, slice, tiled   -- (its own list, kept: nothing made at each fit)
	else
		Kin.art[region] = { file, wrapH, wrapV, slice, tiled }
	end
	Kin.Again(region)
	Kin.Claim(region)
	return region
end

-- Every housing a look dresses (the audit's).
Kin.all = setmetatable({}, { __mode = "k" })

-- A housing's art given back without dressing it again (every theme change, when its look and options stay): every
-- part's and its line's, then what goes by size laid on it again.
-- (Only the look worn: another's parts are put away, and take their art as it is worn again, UI.LookDress.)
-- A pool's regions are not worn again here: they are made by the pool, claimed so no skin touches them, and only their
-- kind's fit sets their art, as it needs.
function Kin.AgainWorn(h)
	local Shows = UI.LookShows
	for _, key in ipairs(UI.LOOK_PARTS) do
		local t = rawget(h, key)
		if t and (t:IsShown() or (key == "sheen" and Shows(h, "sheen"))) then Kin.Again(t) end
	end
	for _, t in ipairs(h.rivets) do
		if t:IsShown() then Kin.Again(t) end
	end
	local kind = KINDS[h.look]
	local kindList = h.kinds[kind and kind.kin or h.look]
	if kindList then
		for _, t in ipairs(kindList) do Kin.Again(t) end
	end
end
function UI.LookRestore(h)
	if not h then return end
	Kin.AgainWorn(h)
	local line = h.line
	if line then
		if line.shyFlare then
			for _, t in ipairs(line.shyFlare) do
				if t:IsShown() then
					Kin.Again(t)
					t:SetTexCoord(0, 1, 1, 0)
				end
			end
		end
		local kinds = line.shyKinds and line.shyKinds[h.look]
		if kinds then
			for _, t in ipairs(kinds) do Kin.Again(t) end
		end
	end
	UI.LookFit(h, true)
end

-- What every housing on screen wears, region by region, as text (/shy looks: pasted when something looks wrong).
-- A region shown without the art it should wear (its file or atlas gone: drawn as a block of its tint) is marked "!!".
function UI.LookAudit()
	local out, lost, count = {}, 0, 0
	local function Read(t, method)
		local ok, a, b, c, d = pcall(t[method], t)
		if not ok or issecretvalue(a) then return nil end
		return a, b, c, d
	end
	local function Num(v) return type(v) == "number" and string.format("%.1f", v) or "?" end
	local function Path(p) return (tostring(p):lower():gsub("\\", "/")) end
	for h in pairs(Kin.all) do
		local owner = h.owner
		if Read(owner, "IsVisible") then
			count = count + 1
			local name = Read(owner, "GetName")
			if type(name) ~= "string" then name = tostring(owner) end
			out[#out + 1] = string.format("%s  look %s  options %s/%s%s", name, tostring(h.look), tostring(h.stamp), tostring(Theme.LookStamp()),
				h.options and "  own options" or "")
			local named = {}
			for _, key in ipairs(UI.LOOK_PARTS) do if rawget(h, key) then named[rawget(h, key)] = key end end
			for key, parts in pairs(h.kinds) do
				for i, t in ipairs(parts) do named[t] = named[t] or (key .. i) end
			end
			for pname, pool in pairs(h.pools) do
				for i, t in ipairs(pool.list) do named[t] = pname .. i end
			end
			for i, t in ipairs(h.rivets) do named[t] = "rivet" .. i end
			-- Its line: the housing's own (a kit's plate on a game frame keeps it there, never on the frame), else
			-- the panel's.
			local line = h.line or owner.shyLine
			for _, t in ipairs(line and { line.shyTrim } or {}) do named[t] = "line extra" end
			for key, list in pairs(line and line.shyKinds or {}) do
				for i, t in ipairs(list) do named[t] = key .. " line " .. i end
			end
			for t, part in pairs(named) do
				if Read(t, "IsShown") then
					local art = Kin.art[t]
					local atlas = Read(t, "GetAtlas")
					local file = Read(t, "GetTextureFilePath")
					if type(file) ~= "string" then file = Read(t, "GetTexture") end
					local want = art and (art.atlas or art[1])
					local gone = art and ((art.atlas and atlas ~= art.atlas)
						or (not art.atlas and not (type(file) == "string" and Path(file):find(Path(art[1]), 1, true))))
					if gone then lost = lost + 1 end
					local r, g, b, a = Read(t, "GetVertexColor")
					out[#out + 1] = string.format("  %s%s: %s%s  scale %s  %sx%s  tint %s %s %s %s", gone and "!! " or "", part,
						tostring(atlas or file), want and gone and ("  (should be " .. tostring(want) .. ")") or "",
						Num(Read(t, "GetScale")), Num(Read(t, "GetWidth")), Num(Read(t, "GetHeight")), Num(r), Num(g), Num(b), Num(a))
				end
			end
		end
	end
	table.insert(out, 1, string.format("Looks: %s worn, %d housings on screen, %d regions without their art", Theme.Look(), count, lost))
	return table.concat(out, "\n"), lost
end

-- A housing standing over its content (a map's border frame over the map) lays the parts over its face (UI.LOOK_FACE)
-- on a frame under that content, and those behind it (UI.LOOK_BEHIND) on a frame under that: those it has now and
-- every one a look makes later.
function Kin.Faced(h)
	local behind = h.behindOn
	if behind then
		for _, key in ipairs(UI.LOOK_BEHIND) do
			local t = rawget(h, key)
			if t and t:GetParent() ~= behind then t:SetParent(behind) end
		end
	end
	local under = h.faceOn
	if not under then return end
	for _, key in ipairs(UI.LOOK_FACE) do
		local t = rawget(h, key)
		if t and t:GetParent() ~= under then t:SetParent(under) end
	end
	local mask = rawget(h, "litMask")
	if mask and mask:GetParent() ~= under then mask:SetParent(under) end
	for _, mask in ipairs(h.faceMasks or Kin.NONE_LIST) do
		if mask:GetParent() ~= under then mask:SetParent(under) end
	end
	for _, pool in pairs(h.pools) do
		if pool.face then
			for _, t in ipairs(pool.list) do
				if t:GetParent() ~= under then t:SetParent(under) end
			end
		end
	end
end
function UI.LookFace(h, under, behind)
	if not h then return end
	h.faceOn, h.behindOn = under, behind
	Kin.Faced(h)
end

-- A look kind's regions on a housing, made the first time it is dressed in it.
function Kin.Kindled(h, key, def)
	if h.kinds[key] then return end
	local parts = {}
	h.kinds[key] = parts
	local owner, to, inset = h.owner, h.to, h.inset
	local kit = { owner = owner, to = to, inset = inset }
	function kit.Reg(name, region)
		h[name] = region
		parts[#parts + 1] = region
		if h.make then h.make(name, region, true) end
		Kin.Claim(region)
		return region
	end
	function kit.Out(region, out, drop) Kin.Lay(h, region, out, drop, true) end
	-- A group of its regions made only when the look first shows it (UI.LookMade): build() records them with Reg.
	function kit.Later(group, build)
		local later = h.later
		if not later then
			later = {}
			h.later = later
		end
		later[group] = build
	end
	h.building = key
	if def.build then def.build(h, kit) end
	h.building = nil
	Kin.Faced(h)
end

-- A group a look's build left until it shows (kit.Later), made the first time it is asked for: true then, else false.
-- Its regions are the look's as any other, laid under the content and placed by the outline as the rest are.
function UI.LookMade(h, group)
	local later = h.later
	local build = later and later[group]
	if not build then return false end
	later[group] = nil
	local was = h.building
	h.building = h.look
	build()
	h.building = was
	Kin.Faced(h)
	if UI.Meet and UI.Meet.Made then UI.Meet.Made(h) end
	return true
end

-- Every region of every look kind on a housing but `but` hidden and put away (Theme.Sleep: no theme change paints
-- it meanwhile); the kind `but`'s woken, in the theme's colors now.
-- (A kind put away stays so until it is worn again: h.slept[key]. Only what a dress or a fit of it shows it.)
function Kin.Unkindle(h, but, worn)
	-- (A housing no look kind has made anything on has nothing to put away.)
	if next(h.kinds) == nil and next(h.pools) == nil then return end
	worn = worn or but   -- (a pool is its look's own, whoever's regions the look wears)
	local slept = h.slept
	if not slept then
		slept = {}
		h.slept = slept
	end
	for key, parts in pairs(h.kinds) do
		if key == but then
			slept[key] = nil
			for _, t in ipairs(parts) do Theme.Wake(t) end
		elseif not slept[key] then
			slept[key] = true
			for _, t in ipairs(parts) do
				t:Hide()
				Theme.Sleep(t)
			end
		end
	end
	for _, pool in pairs(h.pools) do
		if pool.kind ~= worn and not pool.slept then
			pool.slept = true
			pool:Done(0)
			for _, t in ipairs(pool.list) do Theme.Sleep(t) end
		elseif pool.kind == worn then
			pool.slept = nil
		end
	end
end

-- A look's options as controls (a page's theme section): a dropdown for a choice, a switch for on and off, a slider
-- for an amount, in rows of `perRow`, `width` each. It shows the theme's look's (again when that changes), or
-- `opts.look`'s; nothing for a look with none (f.count 0, its height 0). Live unless `get` and `set` are given
-- (a page keeping a plan): get(look, key) -> value, set(look, key, value). `changed(f)` is told when its height
-- changes (another look's options).
--   local f = UI.LookOptions(parent, { width = 190, perRow = 3, changed = Relayout })
--   f:SetLook(look)   -- show another look's (nil: the theme's again); f:Refresh()
function UI.LookOptions(parent, opts)
	opts = opts or {}
	local OPTION_GAP, OPTION_ROW = Kin.OPTION_GAP, Kin.OPTION_ROW
	local width, perRow = opts.width or 190, opts.perRow or 3
	local get = opts.get or Theme.LookOption
	local set = opts.set or Theme.SetLookOption
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(perRow * width + (perRow - 1) * OPTION_GAP, 1)
	f.controls, f.count = {}, 0
	local showing   -- the look whose options are built
	local function Build()
		local look = f.look or Theme.Look()
		if look == showing then return end
		showing = look
		for _, c in ipairs(f.controls) do c:Hide() end
		f.controls = {}
		-- (An option a preset sets, `preset`, is no control of its own: the game's look's metal is two presets.)
		local shown = {}
		for _, o in ipairs(Theme.LookOptions(look)) do
			if not o.preset then shown[#shown + 1] = o end
		end
		for i, o in ipairs(shown) do
			local function Get() return get(look, o.key) end
			local function Set(v) set(look, o.key, v) end
			local c
			if o.kind == "slider" then
				c = UI.Slider(f, o.label, o.min, o.max, o.step or 1, Get, Set, { width = width, desc = o.desc, format = o.format })
			elseif o.kind == "switch" then
				c = CreateFrame("Frame", nil, f)
				c:SetSize(width, OPTION_ROW)
				local label = UI.Text(c, o.label)
				label:SetPoint("TOPLEFT")
				local sw = UI.Switch(c, o.label, Get, Set, { desc = o.desc })
				sw:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
				function c:Refresh() sw:Refresh() end
			else
				local items = {}
				for _, choice in ipairs(o.choices or {}) do
					items[#items + 1] = { value = choice.value, text = choice.text, icon = Kin.ChoiceIcon(choice) }
				end
				c = UI.Dropdown(f, o.label, items, Get, Set, { width = width, desc = o.desc })
			end
			local row, col = floor((i - 1) / perRow), (i - 1) % perRow
			c:SetPoint("TOPLEFT", f, "TOPLEFT", col * (width + OPTION_GAP), -row * OPTION_ROW)
			f.controls[i] = c
		end
		f.count = #f.controls
		local rows = math.ceil(f.count / perRow)
		f:SetHeight(max(1, rows * OPTION_ROW))
		f:SetShown(f.count > 0)
		if opts.changed then opts.changed(f) end
	end
	function f:SetLook(look)
		f.look = look
		Build()
		f:Refresh()
	end
	function f:Refresh()
		Build()
		for _, c in ipairs(f.controls) do
			if c.Refresh then c:Refresh() end
		end
	end
	Shy:On("SHY_THEME", function() if not f.look and not Shy.WhenSeen(f, f, f.Refresh) then f:Refresh() end end)
	Build()
	return f
end

-- How strong the shade a look casts under a piece is (its `shade`): 0 for a look that casts none.
function UI.LookShade(look)
	local shade = UI.LookSays("shade", look or Theme.LOOK_DEFAULT)
	if shade == false then return 0 end
	return shade or 1
end

-- The ground's density and a shaded piece's fill, by look, by the kind of housing (the rest, a hover, a cap) and
-- by Background: asked for every region painted, worked out once. Let go with each change of the theme.
local Grounds = { by = {}, kept = false }
function Grounds.Clear() wipe(Grounds.by) end
function Grounds.Cell(look, h, solved)
	local by = Grounds.by[look]
	if not by then
		by = {}
		Grounds.by[look] = by
		if not Grounds.kept and Shy.Memory then
			Grounds.kept = true
			Shy.Memory.Cache("look grounds", Grounds.Clear, function()
				local n = 0
				for _ in pairs(Grounds.by) do n = n + 1 end
				return n
			end)
		end
	end
	-- (A housing read at a glance has a floor of its own: a window 8, a piece 9.)
	local window = h and UI.LookWindow(h)
	local kind = (h and (h.tip and 2 or h.cap and 3 or h.read and (window and 8 or 9) or window and 7) or 1) + (solved and 3 or 0)
	local cell = by[kind]
	if not cell then
		cell = {}
		by[kind] = cell
	end
	return cell
end
Shy:On("SHY_THEME", Grounds.Clear)

-- The ground behind what a housing holds in a look at Background `a` (its `density`; none: a). A window and every
-- ground with no shade of its own is painted at it. (A fill asked at none is none: a plate laid clear.)
function UI.LookGround(look, a, h)
	look = look or Theme.LOOK_DEFAULT
	local cell = Grounds.Cell(look, h)
	local d = cell[a]
	if d == nil then
		local density = a > 0 and UI.LookSays("density", look)
		d = a > 0 and max(0, min(1, density and density(a, h) or a)) or 0
		-- A window in a look that says how much of that it lets through (its `window`).
		local clear = d > 0 and UI.LookWindow(h) and UI.LookSays("window", look)
		if clear then d = 1 - clear * (1 - d) end
		-- One read at a glance over the world never goes clearer than the floor (a plate laid clear stays clear).
		if d > 0 and h and h.read then d = max(d, UI.GROUND.read) end
		-- Nor the ground behind a tooltip's words than its own floor.
		if d > 0 and h and h.tip then d = max(d, UI.GROUND.tip) end
		cell[a] = d
	end
	return d
end

-- The same at the Background setting, in the theme's look unless one is named: the reader every ground uses.
function UI.GroundAlpha(look, h)
	return UI.LookGround(look or Theme.Look(), Theme.Strength(), h)
end

-- A plain ground of ours with no housing (a reading page, a pill): the panel's color at the ground's density. A
-- color function for Theme.Paint and Theme.Tint.
function UI.GroundColor()
	local c = C.hud
	return c[1], c[2], c[3], UI.GroundAlpha()
end

-- A piece's fill when its shade shows under it: solved against the shade, so the two together are the ground.
function UI.LookAlpha(look, a, h)
	look = look or Theme.LOOK_DEFAULT
	local cell = Grounds.Cell(look, h, true)
	local fill = cell[a]
	if fill == nil then
		local d, s = UI.LookGround(look, a, h), LOOK.SHADE_MID * UI.LookShade(look)
		fill = max(0, 1 - (1 - d) / (1 - s))
		cell[a] = fill
	end
	return fill
end

-- A housing's fill at `a`: solved against its shade while that shows (UI.LookFit says), else the ground itself.
function UI.LookFillAlpha(h, a)
	if h.shadeOn then return UI.LookAlpha(h.look, a, h) end
	return UI.LookGround(h.look, a, h)
end

-- How strongly a look's own art over its ground shows at the Background (its `through`).
function UI.LookThrough(look)
	local through = UI.LookSays("through", look)
	local a = Theme.Strength()
	if through then return through(a) end
	return a ^ UI.GROUND.through
end

-- How much of what a look lays over its ground still shows behind a tooltip's words: its `calm`, else UI.GROUND.calm
-- for a look of its own file that names a face. 1 for any other: nothing to calm, and no plate is laid (LookDress).
function UI.LookCalm(look)
	look = look or Theme.LOOK_DEFAULT
	local own = UI.LookSays("calm", look)
	if own ~= nil then return own end
	local kind = KINDS[look]
	return kind and kind.face and #kind.face > 0 and UI.GROUND.calm or 1
end

-- A housing's fill painted again: its shade shown or put away changes what it is solved against.
function Kin.Refill(h)
	if h.repaint then h.repaint() end
	if h.refill then h.refill() end
end

-- Every region a housing's look has made so far: its parts and its rivets. `out`: a list to add them to, else a new one.
function UI.LookParts(h, out)
	out = out or {}
	for _, key in ipairs(UI.LOOK_PARTS) do out[#out + 1] = rawget(h, key) end
	for _, t in ipairs(h.rivets) do out[#out + 1] = t end
	for _, parts in pairs(h.kinds) do
		for _, t in ipairs(parts) do out[#out + 1] = t end
	end
	for _, pool in pairs(h.pools) do
		for _, t in ipairs(pool.list) do out[#out + 1] = t end
	end
	return out
end

-- A housing's edges as a region that draws nothing: where its look's border runs, the rect Meet joins by. Every
-- piece lines up, sizes and docks by it (HUD's Face), ours and the game's alike. `t`: the region to stand there,
-- else the housing's own, made the first time it is asked for.
function UI.LookOutline(h, t)
	if not t and h.outline then
		h.outline:Show()
		return h.outline
	end
	if not t then
		t = h.owner:CreateTexture(nil, "BACKGROUND")
		h.outline = t
	end
	local i = h.inset
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", h.to, "TOPLEFT", i[1], -i[2])
	t:SetPoint("BOTTOMRIGHT", h.to, "BOTTOMRIGHT", -i[3], i[4])
	t:Show()
	return t
end

-- The shared parts (UI.LOOK_PARTS), each made the first time a look shows it or anything asks for it: most of a
-- housing's parts belong to looks it never wears. Made hidden; the dress shows it. Kin.PART[name](h) makes one on
-- h[name]. A part made first makes the parts before it that share its layer, so they draw in the order they always did.
do
	local P = {}
	Kin.PART = P
	-- part -> the layer and sublevel it is drawn in, in the order made
	local ORDER = { { "shade", "B-8" }, { "halo", "B-7" }, { "frost", "B-5" }, { "sky", "B-5" }, { "glaze", "B-5" }, { "sheen", "B-4" },
		{ "foot", "B-3" }, { "edge", "R0" }, { "pane", "R0" }, { "light", "A1" }, { "brushed", "B-5" },
		{ "plateSheen", "B-4" }, { "brushedLit", "B-3" }, { "metalEdge", "R0" }, { "wellFill", "B-2" }, { "well", "R1" },
		{ "rims", "B-2" }, { "footFill", "B-2" }, { "footWell", "R1" }, { "calm", "B" .. LOOK.CALM } }
	Kin.PART_ORDER, Kin.BEFORE = {}, {}
	for i, part in ipairs(ORDER) do
		local before = {}
		for j = 1, i - 1 do
			if ORDER[j][2] == part[2] then before[#before + 1] = ORDER[j][1] end
		end
		Kin.PART_ORDER[i], Kin.BEFORE[part[1]] = part[1], before
	end
	-- What asking for a key makes: the part it belongs to.
	Kin.MADE_BY = { rimTop = "rims", rimBottom = "rims", rimLeft = "rims", rimRight = "rims", litMask = "brushedLit" }
	for _, part in ipairs(ORDER) do Kin.MADE_BY[part[1]] = part[1] end
	local function New(h, name, layer, sublevel)
		local t = h.owner:CreateTexture(nil, layer, nil, sublevel)
		t:Hide()
		h[name] = t
		if h.make then h.make(name, t) end
		return t
	end
	local function Out(h, t, out, drop) Kin.Lay(h, t, out, drop, true) end
	local function Slice(t, slice) t:SetTextureSliceMargins(slice, slice, slice, slice) end
	-- (The art each wears, set again whenever the housing is dressed: UI.LookWear.)
	local function Art(t, file, wrapH, wrapV, slice, tiled) Kin.art[t] = { file, wrapH, wrapV, slice, tiled } end
	local function Tiled(t)
		t:SetHorizTile(true)
		t:SetVertTile(true)
	end
	function P.shade(h)
		local t = New(h, "shade", "BACKGROUND", -8)
		UI.Mipped(t, LOOK.SHADE)
		Slice(t, LOOK.SHADE_SLICE)
		Out(h, t, LOOK.SHADE_REACH, LOOK.SHADE_DROP)
		Art(t, LOOK.SHADE, nil, nil, LOOK.SHADE_SLICE)
	end
	function P.halo(h)
		local t = New(h, "halo", "BACKGROUND", -7)
		UI.Mipped(t, LOOK.HALO, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		Slice(t, LOOK.HALO_SLICE)
		if Enum and Enum.UITextureSliceMode then t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched) end
		t:SetBlendMode("ADD")
		Out(h, t, LOOK.HALO_REACH)
		Theme.Tint(t, UI.LookAccent(h), 1)
		t:SetAlpha(LOOK.HALO_A)
		Art(t, LOOK.HALO, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", LOOK.HALO_SLICE)
	end
	-- Frosted: the frost (the hover's uneven layer) over the fill, so what is behind is softened, not seen.
	function P.frost(h)
		local t = New(h, "frost", "BACKGROUND", -5)
		UI.Frost(t, C.panel)
		t:SetAlpha(LOOK.CLEAR.frost)
		Out(h, t, -LOOK.FILL_IN)
		Art(t, UI.FROST, "REPEAT", "REPEAT", nil, true)
	end
	-- A glass look's window: the smooth glaze over its fill, so it reads as a pane of blurred glass.
	function P.glaze(h)
		local t = New(h, "glaze", "BACKGROUND", -5)
		UI.Mipped(t, UI.GLAZE, "REPEAT", "REPEAT")
		Tiled(t)
		Theme.Tint(t, UI.GlazeColor, 1)
		Out(h, t, -LOOK.FILL_IN)
		Art(t, UI.GLAZE, "REPEAT", "REPEAT", nil, true)
	end
	function P.sky(h)
		local t, to, inset = New(h, "sky", "BACKGROUND", -5), h.to, h.inset
		t:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(t, "VERTICAL", 1, 1, 1, 0, 1, 1, 1, LOOK.CLEAR.sky)
		t:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + 2, -inset[2] - 2)
		t:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - 2, -inset[2] - 2)
		t:SetHeight(1)
	end
	function P.sheen(h)
		local t = New(h, "sheen", "BACKGROUND", -4)
		UI.Mipped(t, LOOK.SHEEN)
		Theme.Tint(t, WHITE, LOOK.CLEAR.sheen)
		t:SetSize(1, 1)
		Art(t, LOOK.SHEEN)
	end
	function P.foot(h)
		local t, to, inset = New(h, "foot", "BACKGROUND", -3), h.to, h.inset
		t:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(t, "VERTICAL", 0, 0, 0, LOOK.CLEAR.foot, 0, 0, 0, 0)
		t:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", inset[1] + 2, inset[4] + 2)
		t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3] - 2, inset[4] + 2)
		t:SetHeight(1)
	end
	function P.edge(h)
		local t = New(h, "edge", "BORDER")
		UI.Mipped(t, LOOK.EDGE)
		Slice(t, LOOK.EDGE_SLICE)
		Out(h, t, 0)
		Art(t, LOOK.EDGE, nil, nil, LOOK.EDGE_SLICE)
	end
	function P.pane(h)
		local t = New(h, "pane", "BORDER")
		UI.Mipped(t, LOOK.PANE)
		Slice(t, LOOK.EDGE_SLICE)
		Out(h, t, 0)
		Art(t, LOOK.PANE, nil, nil, LOOK.EDGE_SLICE)
	end
	function P.light(h)
		local t, to, inset = New(h, "light", "ARTWORK", 1), h.to, h.inset
		UI.Mipped(t, LOOK.LIGHT)
		t:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + LOOK.LIGHT_IN, -inset[2])
		t:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - LOOK.LIGHT_IN, -inset[2])
		t:SetHeight(LOOK.LIGHT_H)
		Theme.Tint(t, UI.LookAccent(h), 1)
		t:SetAlpha(LOOK.REST)
		Art(t, LOOK.LIGHT)
	end
	-- Riveted: the brushing over the fill, the sheen over it, the lit grooves where the sheen falls (masked by
	-- it), the edge, and a row of rivets along each side (made and laid by LookFit).
	function P.brushed(h)
		local t = New(h, "brushed", "BACKGROUND", -5)
		UI.Mipped(t, LOOK.BRUSHED, "REPEAT", "REPEAT")
		Tiled(t)
		Out(h, t, -LOOK.RIVETED.inset)
		Art(t, LOOK.BRUSHED, "REPEAT", "REPEAT", nil, true)
	end
	function P.plateSheen(h)
		local t = New(h, "plateSheen", "BACKGROUND", -4)
		UI.Mipped(t, LOOK.METAL_SHEEN)
		Out(h, t, -LOOK.RIVETED.inset)
		Art(t, LOOK.METAL_SHEEN)
	end
	function P.brushedLit(h)
		local t = New(h, "brushedLit", "BACKGROUND", -3)
		UI.Mipped(t, LOOK.BRUSHED_LIT, "REPEAT", "REPEAT")
		Tiled(t)
		Out(h, t, -LOOK.RIVETED.inset)
		local mask = h.owner:CreateMaskTexture()
		UI.Mipped(mask, LOOK.METAL_SHEEN, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		Kin.Lay(h, mask, -LOOK.RIVETED.inset)   -- (a mask isn't shown or hidden: laid at once)
		t:AddMaskTexture(mask)
		h.litMask = mask
		Art(t, LOOK.BRUSHED_LIT, "REPEAT", "REPEAT", nil, true)
	end
	function P.metalEdge(h)
		local t = New(h, "metalEdge", "BORDER")
		UI.Mipped(t, LOOK.METAL_EDGE)
		Slice(t, LOOK.METAL_EDGE_SLICE)
		Out(h, t, 0)
		Art(t, LOOK.METAL_EDGE, nil, nil, LOOK.METAL_EDGE_SLICE)
	end
	-- (A well's part made outside a dress is dressed as it is made: the dress dresses those it makes itself.)
	local function Zoned(h, name, t)
		if not h.dressing then Kin.DressWell(h, name, t) end
	end
	-- The content's well (a look's zones; laid by LookFit under the head and over the foot).
	function P.wellFill(h)
		local t = New(h, "wellFill", "BACKGROUND", -2)
		t:SetColorTexture(1, 1, 1, 1)
		Zoned(h, "wellFill", t)
	end
	function P.well(h) Zoned(h, "well", New(h, "well", "BORDER", 1)) end
	-- Round a placed content the rim is the plate as a header is (laid by LookFit): the strip's band of darker
	-- steel at a header strip's strength (the look's, UI.LookAlpha), over the fill, in four pieces round the well.
	local RIMS = { "rimTop", "rimBottom", "rimLeft", "rimRight" }
	function P.rims(h)
		local rims = {}
		for i, name in ipairs(RIMS) do
			local t = New(h, name, "BACKGROUND", -2)   -- where a header's strip stands
			t:SetColorTexture(1, 1, 1, 1)
			rims[i] = t
		end
		h.rims = rims
		Zoned(h, "rims", rims)
	end
	-- A second well along the foot band (a look's zones.footWell): laid by LookFit under the band.
	function P.footFill(h)
		local t = New(h, "footFill", "BACKGROUND", -2)
		t:SetColorTexture(1, 1, 1, 1)
		Zoned(h, "footFill", t)
	end
	function P.footWell(h) Zoned(h, "footWell", New(h, "footWell", "BORDER", 1)) end
	-- A tooltip's calm: the fill's own color laid again over all a look lays on its ground (LOOK.CALM: over every part
	-- of a face, under the frame and the words), so only the look's share of that shows behind the words (UI.LookCalm).
	-- It stands where the fill does. Its color is asked again at each dress and each theme change.
	function P.calm(h)
		local t = New(h, "calm", "BACKGROUND", LOOK.CALM)
		Theme.Paint(t, function()
			local paint = h.fillPaint
			if not paint then return 0, 0, 0, 0 end
			local r, g, b = paint()
			return r, g, b, 1 - UI.LookCalm(h.look)
		end)
		t:SetAllPoints(h.fill)
	end

	-- Whether some look shows the two parts at once (by its `parts`). The wells and rims go by the zones: always.
	local ZONED, LOOKS = { wellFill = true, well = true, rims = true, footFill = true, footWell = true }, { UI.LOOK_BUILT, KINDS }
	local function Together(a, b)
		if ZONED[a] then return true end
		for _, looks in ipairs(LOOKS) do
			for _, m in pairs(looks) do
				local parts = m.parts
				if parts and parts[a] and parts[b] then return true end
			end
		end
		return false
	end
	-- The part `name` on h, made now if it wasn't (and before it, the parts drawn under it in its layer that a look
	-- shows with it).
	function Kin.Make(h, name)
		local made = rawget(h, name)
		if made then return made end
		for _, before in ipairs(Kin.BEFORE[name]) do
			if rawget(h, before) == nil and Together(name, before) then P[before](h) end
		end
		P[name](h)
		-- (A housing over its content keeps its face's parts and those behind it on frames of their own.)
		if h.faceOn or h.behindOn then Kin.Faced(h) end
		return rawget(h, name)
	end
	-- Asking a housing for a part it hasn't made makes it.
	Kin.LAZY = { __index = function(h, key)
		local name = Kin.MADE_BY[key]
		if not name then return nil end
		Kin.Make(h, name)
		return rawget(h, key)
	end }
	-- A part shown (made if need be) or hidden (only if it was made). Returns it, or nil when there is none.
	function Kin.Show(h, name, on)
		local t
		if on then
			t = Kin.Make(h, name)
			t:Show()
		else
			t = rawget(h, name)
			if t then t:Hide() end
		end
		return t
	end
end

-- The regions of the other looks, on `owner`, fitted to `to` inside `inset` ({ left, top, right, bottom }).
-- Returns them as h; `make(name, region)` is told of each as it is made (a kit records them to restore), the rivets
-- too as LookFit makes them. The shared parts are made as a look first shows them (Kin.Make).
--   h.shade, h.halo, h.edge, h.pane, h.sky, h.sheen, h.foot, h.light; h.look is the look dressed
--   h.rivets            the rivets made so far; h.rivetLayer { layer, sublevel } the ones made later go on
function UI.LookBuild(owner, to, inset, make)
	local h = setmetatable({ owner = owner, to = to, inset = inset, make = make, accent = owner.shyAccent,
		options = owner.shyOptions, outs = {} }, Kin.LAZY)
	h.rivets, h.rivetLayer = {}, { "BORDER", 2 }
	h.zoneHead, h.zoneFoot = 0, 0
	-- The look kinds made on it (key -> their regions) and its pools (UI.LookKind, UI.LookPool).
	h.kinds, h.pools = {}, {}
	Kin.all[h] = true
	-- The parts that go by the piece's size follow it (a plate fitted to a texture, which has no size script,
	-- is fitted again whenever it is dressed).
	-- (Never on a frame the game shows with a secret: a script of ours there makes the game's own show fail.)
	if to.HasScript and not (Shy.IsScriptless and Shy.IsScriptless(to)) and to:HasScript("OnSizeChanged") then
		to:HookScript("OnSizeChanged", function() UI.LookFit(h) end)
	end
	return h
end

-- The least a piece may be, each way, for a nine slice of the looks' with margins `slice` (a texel a unit) laid
-- `reach` past it to draw true: its file is the two margins and the sliver (LookArt.SLIVER), and the game
-- squeezes the margins of a region smaller than its file. Every border a look draws keeps its width down to it.
function UI.LookLeast(slice, reach)
	return 2 * slice + LOOK.SLIVER - 2 * (reach or 0)
end

-- The parts of a housing that go by its size: the clear look's band of light (in from the left end; none when
-- the pane is too narrow for it), the sky in its top and the dark at its foot. The shade needs room for its
-- corners: on a piece smaller than that (a drawer's strip of a pull) the game squeezes them, and the soft shadow
-- turns into a hard dark slab standing out round the piece, so such a piece casts none. (A piece folded to its
-- header, UI.FOLDED, has the room.)
local SHADE_ROOM = UI.LookLeast(LOOK.SHADE_SLICE, LOOK.SHADE_REACH)
-- The rivets go on whole pixels: each is the cell drawn for its size on screen (LOOK.RIVET), a texel to a pixel,
-- its middle a whole number of pixels in from the edges it is laid from, so every rivet of every housing comes
-- out alike wherever the housing's edges fall. Laid again when the UI's scale or a HUD piece's changes.
local studded = setmetatable({}, { __mode = "k" })   -- housing -> true while it wears rivets
Kin.housingOf = setmetatable({}, { __mode = "k" })    -- owner frame -> its housing (a box scaled finds its own)
local function Rivet(h, i)
	local t = h.rivets[i]
	if not t then
		t = h.owner:CreateTexture(nil, h.rivetLayer[1], nil, h.rivetLayer[2])
		h.rivets[i] = t
		if h.make then h.make("rivet" .. i, t) end
		Kin.art[t] = { LOOK.RIVET }
	end
	return t
end
-- A region laid from `point` of `to` at x0, y0 to its bottom right at x1, y1.
function Kin.Span(region, to, point, x0, y0, x1, y1)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", to, point, x0, y0)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", x1, y1)
end
-- The rivets' rows: a row along each side, a rivet at each corner and the rest spread evenly about PERIOD apart.
-- Worked out in one table kept for it (a fit makes nothing). Returns how many it laid.
Kin.RIV = { band = {}, CORNER = { { "BOTTOMRIGHT", "BOTTOMLEFT" }, { "TOPRIGHT", "TOPLEFT" } } }
-- One rivet, its middle `a` half pixels in from the left or right edge and `b` from the top or foot: on a pixel's
-- middle or between two, each way (the cell drawn for it: the file's rows).
function Kin.Rivet(R, top, left, a, b)
	local RC, s, mid, per = LOOK.RIVET_CELLS, R.s, R.mid, R.per
	R.used = R.used + 1
	local rivet = Rivet(R.h, R.used)
	local x = left and floor(a / 2) - mid or floor((a + 1) / 2) - s + mid
	local y = top and floor(b / 2) - mid or floor((b + 1) / 2) - s + mid
	local v = (a % 2 == 0 and 1 or 0) + (b % 2 == 0 and 2 or 0)
	local point = R.CORNER[top and 2 or 1][left and 2 or 1]
	rivet:ClearAllPoints()
	rivet:SetPoint(point, R.to, point, left and R.x0 + x / per or -R.x1 - x / per, top and -R.y0 - y / per or R.y1 + y / per)
	rivet:SetSize(R.size, R.size)
	local v0 = v * (RC.most + 1)
	Kin.Again(rivet)   -- its art as it should be, whatever was done to it
	rivet:SetTexCoord(R.u / RC.w, (R.u + s) / RC.w, v0 / RC.h, (v0 + s) / RC.h)
	rivet:Show()
end
-- Along a side `long` pixels: the first middle `from` half pixels in from its start, the last `upto` in from its
-- end, the rest spread evenly between, each counted from the end it is nearer. Across: the top and foot rows (the
-- foot's when `low`); else the sides' rows, which hold the rivets between the corners'.
function Kin.RivetRow(R, long, from, upto, across, low)
	local band = R.band
	local span = 2 * long - from - upto
	local n = max(1, floor(span / R.step + 0.5))
	for i = 0, n do
		local near = i * 2 <= n
		local p = (near and from or upto) + floor((near and i or n - i) * span / n + 0.5)
		if across then
			Kin.Rivet(R, true, near, p, band[2])
			if low then Kin.Rivet(R, false, near, p, band[4]) end
		elseif i > 0 and i < n then
			Kin.Rivet(R, near, true, band[1], p)
			Kin.Rivet(R, near, false, band[3], p)
		end
	end
end
-- Each row's middle SEW in from its edge, or round a content placed in a well, half way across the rim between the
-- edge's bevel and the well. A well under a head keeps them to the head, and to a foot tall enough for a row.
function Kin.Rivets(h, w, tall, per, rim, around, foot)
	local RV, RC, R = LOOK.RIVETED, LOOK.RIVET_CELLS, Kin.RIV
	local s = min(RC.most, max(RC.least, floor(RV.row * per + 0.5)))
	R.h, R.to, R.per, R.used, R.s = h, h.to, per, 0, s
	R.mid, R.size = floor(s / 2), s / per                      -- the rivet's middle in its cell, in texels
	R.u = (s - RC.least) * (s + RC.least + 1) / 2              -- the cell's left in the file
	local inset = h.inset
	R.x0, R.y0, R.x1, R.y1 = inset[1], inset[2], inset[3], inset[4]
	-- Where a row's middles stand in from each edge { left, top, right, bottom }, in half pixels.
	local band, sew = R.band, floor(2 * RV.sew * per + 0.5)
	for i = 1, 4 do band[i] = rim and floor(RV.edge * per + rim[i] + 0.5) or sew end
	R.step = 2 * RV.period * per
	Kin.RivetRow(R, w * per, band[1], band[3], true, around or foot >= 2 * RV.sew + 1)
	if around then Kin.RivetRow(R, tall * per, band[2], band[4], false) end
	R.h, R.to = nil, nil
	return R.used
end
-- Fitted only when what it goes by changed: the piece's size, the pixels a unit, its head and its foot, or its
-- fill put away or brought back. A housing's size script runs at every step of a glide, a title's words are set
-- again and again, and a new scale anywhere asks every housing: each costs a few readings unless something of
-- its own moved. `again`: fitted whatever it read (it was dressed, or what stands in it changed: its content, its
-- foot's words, its title).
Kin.FIT_HIDES = { "shade", "sheen", "wellFill", "well", "footFill", "footWell" }
Kin.fitClock, Kin.dressClock = Shy.Clock("look: a housing fitted", "ShyCore"), Shy.Clock("look: a housing dressed", "ShyCore")
function UI.LookFit(h, again)
	local to, inset, told = h.to, h.inset, h.told
	local w, tall, per
	if told then
		w, tall, per = told[1], told[2], told[3]
	else
		w, tall = to:GetWidth(), to:GetHeight()
	end
	if not (w and tall) then return end
	w, tall = w - inset[1] - inset[3], tall - inset[2] - inset[4]
	if tall <= 0 then return end
	if not told then per = UI.Per(h.owner) end   -- pixels a unit
	-- Its edge's art on whole pixels at this scale (Kin.Lay): laid again only when the scale changed.
	if h.per ~= per then
		h.per, h.crisp = per, per and UI.Crisp(per) or nil
		Kin.LayAll(h)
		UI.HeadLay(h)
	end
	local away = h.fill ~= nil and not h.fill:IsShown()
	local head, foot = h.zoneHead or 0, h.zoneFoot or 0
	local was = h.fitted
	if not was then
		was = {}
		h.fitted = was
	elseif not again and was[1] == w and was[2] == tall and was[3] == per and was[4] == head and was[5] == foot and was[6] == away then
		return
	end
	was[1], was[2], was[3], was[4], was[5], was[6] = w, tall, per, head, foot, away
	local began = debugprofilestop()
	-- A housing its owner has put away (its fill hidden: chat's panel for a width no longer used) is fitted but
	-- shows nothing: what goes by its size is only shown again when it is dressed again.
	if away then
		for _, key in ipairs(Kin.FIT_HIDES) do Kin.Show(h, key, false) end
		for _, t in ipairs(h.rivets) do t:Hide() end
		for _, t in ipairs(rawget(h, "rims") or Kin.NONE_LIST) do t:Hide() end
		Kin.Unkindle(h)
		if UI.Meet then UI.Meet.Fitted(h) end
		return
	end
	-- (The fill is solved against the shade while it shows: painted again when that changes, so a piece too small
	-- for it is as dense as one with it.)
	local shadeOn = h.shaded == true and w >= SHADE_ROOM and tall >= SHADE_ROOM
	Kin.Show(h, "shade", shadeOn)
	if shadeOn ~= h.shadeOn then
		h.shadeOn = shadeOn
		Kin.Refill(h)
	end
	-- Clamp eclipse halo nine-slice margins on thin housings (e.g. pet nameplates) so top/bottom slices never collide.
	local halo = rawget(h, "halo")
	if halo and halo:IsShown() then
		local k = h.crisp or 1
		local reach = 2 * LOOK.HALO_REACH
		local mx = min(LOOK.HALO_SLICE, max(1, floor(((w + reach) / k - 1) / 2)))
		local my = min(LOOK.HALO_SLICE, max(1, floor(((tall + reach) / k - 1) / 2)))
		if again or h.haloSliceX ~= mx or h.haloSliceY ~= my then
			h.haloSliceX, h.haloSliceY = mx, my
			halo:SetTextureSliceMargins(mx, my, mx, my)
		end
	end
	-- (The sheen's band runs corner to corner of its file: its middle rows alone, so the band leaves the pane through
	-- its top and foot, never cut square at its sides.) Each of these only once its look has made it.
	local at, wide = 2 + w * LOOK.CLEAR.at, tall * LOOK.CLEAR.wide
	local sheen = UI.LookShows(h, "sheen") and at + wide <= w - 2
	local glint = sheen and Kin.Make(h, "sheen") or rawget(h, "sheen")
	if glint then
		glint:ClearAllPoints()
		glint:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + at, -inset[2] - 2)
		glint:SetSize(wide, max(1, tall - 4))
		glint:SetShown(sheen)
		if sheen then glint:SetTexCoord(0, 1, LOOK.CLEAR.band[1], LOOK.CLEAR.band[2]) end
	end
	local sky, low = rawget(h, "sky"), rawget(h, "foot")
	if sky then sky:SetHeight(max(1, tall * LOOK.CLEAR.down)) end
	if low then low:SetHeight(max(1, min(LOOK.CLEAR.footH, tall * 0.3))) end
	-- The content's well, when the look sinks it: under a head, flush under it, IN in from the sides and from the
	-- foot (just over a foot band when there is one); round a content its owner placed (UI.LookContent), GAP
	-- round it, its edges whole pixels in from the plate's (`rim`, { left, top, right, bottom }).
	local zone = UI.LOOK_ZONES[h.look]
	local well = zone and zone.well
	local keep = h.content
	local rim, l, t, r, b
	if well and keep and per then
		rim = h.rimOwn or {}
		h.rimOwn = rim
		for i = 1, 4 do rim[i] = max(0, floor((keep[i] - well.GAP) * per + 0.5)) end
		l, t, r, b = rim[1] / per, rim[2] / per, rim[3] / per, rim[4] / per
	elseif well and head > 0 then
		l, t, r, b = well.IN, head, well.IN, foot > 0 and foot + 1 or well.IN
	end
	local sunk = l ~= nil and w - l - r > 2 * well.slice and tall - t - b > 2 * well.slice
	if sunk then
		Kin.Span(h.wellFill, to, "TOPLEFT", inset[1] + l, -inset[2] - t, -inset[3] - r, inset[4] + b)
		Kin.Span(h.well, to, "TOPLEFT", inset[1] + l, -inset[2] - t, -inset[3] - r, inset[4] + b)
	else
		rim = nil
	end
	Kin.Show(h, "wellFill", sunk)
	Kin.Show(h, "well", sunk)
	-- The foot band's own well (zones.footWell): under the band, IN in from the sides and the foot, a seam's two units
	-- clear of the content's well over it.
	local footWell = zone and zone.footWell
	local floored = footWell ~= nil and foot > 0 and w > 2 * (footWell.IN + footWell.slice) and foot - 1 - footWell.IN > 2 * footWell.slice
	if floored then
		local x0, y0, x1, y1 = inset[1] + footWell.IN, inset[4] + foot - 1, -inset[3] - footWell.IN, inset[4] + footWell.IN
		Kin.Span(h.footFill, to, "BOTTOMLEFT", x0, y0, x1, y1)
		Kin.Span(h.footWell, to, "BOTTOMLEFT", x0, y0, x1, y1)
	end
	Kin.Show(h, "footFill", floored)
	Kin.Show(h, "footWell", floored)
	-- Round a placed content the rim is the plate as a header is: the strip's band of darker steel (h.rims) over
	-- the fill, which stays whole, as a header's strip lies over its piece's fill. A look kind may wear none.
	local kind = KINDS[h.look]
	local rimPx = rim
	if kind and kind.rims == false then rim = nil end
	if rim then
		local n = LOOK.RIVETED.inset
		local x0, y0, x1, y1 = inset[1] + n, inset[2] + n, inset[3] + n, inset[4] + n   -- the plate, in under the edge
		local top, bottom, left, right = h.rims[1], h.rims[2], h.rims[3], h.rims[4]
		for _, region in ipairs(h.rims) do region:ClearAllPoints() end
		top:SetPoint("TOPLEFT", to, "TOPLEFT", x0, -y0)
		top:SetPoint("BOTTOMRIGHT", to, "TOPRIGHT", -x1, -inset[2] - t)
		bottom:SetPoint("TOPLEFT", to, "BOTTOMLEFT", x0, inset[4] + b)
		bottom:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x1, y1)
		left:SetPoint("TOPLEFT", to, "TOPLEFT", x0, -inset[2] - t)
		left:SetPoint("BOTTOMRIGHT", to, "BOTTOMLEFT", inset[1] + l, inset[4] + b)
		right:SetPoint("TOPLEFT", to, "TOPRIGHT", -inset[3] - r, -inset[2] - t)
		right:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -x1, inset[4] + b)
	end
	for _, region in ipairs(rawget(h, "rims") or Kin.NONE_LIST) do region:SetShown(rim ~= nil) end
	-- The rivets: a row along each side, a rivet at each corner and the rest spread evenly about PERIOD apart;
	-- the sides' rows hold the rivets between the corners'. Each row's middle SEW in from its edge, or round a
	-- content placed in a well, half way across the rim between the edge's bevel and the well. None on a piece
	-- too small for them, and a well under a head keeps them to the head, and to a foot tall enough for a row.
	local RV = LOOK.RIVETED
	local used = 0
	if per and UI.LookSays("rivets", h.look) and w >= RV.least and tall >= RV.least then
		used = Kin.Rivets(h, w, tall, per, rim, not sunk or rim ~= nil, foot)
	end
	for i = used + 1, #h.rivets do h.rivets[i]:Hide() end
	-- (Fitted again at a new scale: its rivets, and its edge's art laid on the pixels, Kin.Lay.)
	studded[h] = (used > 0 or (h.outs and next(h.outs) ~= nil)) or nil
	Kin.housingOf[h.owner] = h
	-- A look kind lays what goes by size itself (and again when the scale changes: it may lay on whole pixels).
	if kind and kind.fit then
		local g = h.fitting or {}
		h.fitting = g
		g.w, g.tall, g.per, g.head, g.foot, g.inset, g.to = w, tall, per, head, foot, inset, to
		g.texel = kind.crisp and h.crisp or 1   -- units a texel of its edge's art is drawn at (UI.LookBox)
		g.sunk, g.rim, g.content, g.footInfo, g.title, g.titleOwn = sunk, rimPx, keep, h.footInfo, h.titleText, h.titleOwn
		-- Whether its content stands clear of the look's work inside the edge (a window's body: UI.Body). A look
		-- lays that work (an inset band) only where it is: on any other piece it would lie under what the piece holds.
		g.cleared = h.owner.shyBody ~= nil
		if sunk then
			local gw = h.fittingWell or {}
			h.fittingWell = gw
			gw[1], gw[2], gw[3], gw[4] = l, t, r, b
			g.well = gw
		else
			g.well = nil
		end
		kind.fit(h, g)
		studded[h] = true
	end
	Kin.LayShown(h)
	if UI.LookChrome and (UI.ChromeOf(h.owner) or h.chromeApplied) then UI.LookChrome(h) end
	-- (Its corners against another piece's: looked at next frame, with every other fitted in this one.)
	if UI.Meet then UI.Meet.Fitted(h) end
	Kin.fitClock:Lap(debugprofilestop() - began)
end

-- A housing on a piece that can't be measured (a nameplate: UI.Panel's `told`) is told its size instead: `w` by
-- `tall` units, `per` pixels a unit. Fitted again at once.
function UI.LookTell(h, w, tall, per)
	local told = h.told or {}
	h.told = told
	told[1], told[2], told[3] = w, tall, per
	UI.LookFit(h)
end

-- A housing's zones (UI.LOOK_ZONES): how tall its head is (top edge down to its line's foot) and its foot (a band
-- along the bottom: chat's typing row while it is open). nil keeps what it was. Fitted again at once.
function UI.LookZones(h, head, foot)
	if not h then return end
	if head then h.zoneHead = head end
	if foot then h.zoneFoot = foot end
	UI.LookFit(h)
end

-- What stands in a housing's foot band, for a look that wears it its own way (a typing row's voice: { color =
-- { r, g, b }, voice = "say" | "yell" | "whisper" | "emote" | "channel", idle = true while the box isn't focused,
-- field = { left, right, mid } where its words stand: units in from the left and right edges of the housing's rect (its
-- `to`, before any inset) to where they start and end, and down from the band's top to their middle, or nil }), or nil. A look kind reads it as g.footInfo;
-- one with `ownsFoot` draws the band itself, framed round the field (UI.LookOwnsFoot: its owner puts its own seam and
-- light away and keeps its words where they are).
function UI.LookFoot(h, info)
	if not h then return end
	-- (Told at every change of the box, a new list each time: fitted again only for one that says something else.)
	local was = h.footInfo
	if was == info then return end
	if was and info and was.voice == info.voice and was.idle == info.idle then
		local a, b, f, g = was.color, info.color, was.field, info.field
		local same = a == b or (a and b and a[1] == b[1] and a[2] == b[2] and a[3] == b[3])
		if same and (f == g or (f and g and f.left == g.left and f.right == g.right and f.mid == g.mid)) then
			h.footInfo = info
			return
		end
	end
	h.footInfo = info
	UI.LookFit(h, true)
end

function UI.LookOwnsFoot(h)
	local kind = h and KINDS[h.look]
	return kind ~= nil and kind.ownsFoot == true
end

-- The words a housing's head is titled with (a font string), for a look that sets its title off on a ground of its own
-- (a caption box sized to the words): fitted again whenever the words change. `own`: the words are ours (UI.TitleText),
-- so the look may ink them for its ground; a game window's title is inked by its kit (UI.TitleInk) instead. A head
-- naming none (tabs, toggles, counts) has nothing set off: what stands there keeps the head's plain ground.
UI.LOOK_TITLED = setmetatable({}, { __mode = "k" })   -- font string -> the housing it titles
function UI.LookTitle(h, fs, own)
	if not h then return end
	h.titleText, h.titleOwn = fs, fs ~= nil and own == true
	if fs then
		if not UI.LOOK_TITLED[fs] then
			-- (Words set again as they were, as a piece refreshing itself does, change nothing: only for a look
			-- that sets its title off, and only words that read, show or measure otherwise, are a reason to fit.)
			local function Again()
				local by = UI.LOOK_TITLED[fs]
				if not (by and by.titleText == fs) then return end
				local kind = KINDS[by.look]
				if not (kind and kind.title) then return end
				local said, shown, wide = fs:GetText(), fs:IsShown(), fs:GetUnboundedStringWidth()
				local known = not issecretvalue(said) and not issecretvalue(shown) and not issecretvalue(wide)
				if known and said == by.titleSaid and shown == by.titleShown and wide == by.titleWide then return end
				by.titleSaid, by.titleShown, by.titleWide = nil, nil, nil
				if known then by.titleSaid, by.titleShown, by.titleWide = said, shown, wide end
				UI.LookFit(by, true)
			end
			hooksecurefunc(fs, "SetText", Again)
			hooksecurefunc(fs, "SetFormattedText", Again)
		end
		UI.LOOK_TITLED[fs] = h
	end
	h.titleSaid = nil
	UI.LookFit(h, true)
end

-- The ink of a head's title words in the look worn, resolved now: a look that sets its title off says what reads on
-- that ground (its `titleInk`), else `base` (a palette table or a color function). For words the core doesn't letter
-- (a game window's title through kit:Head, repainted on SHY_THEME as kit paint is).
function UI.TitleInk(base)
	local kind = KINDS[Theme.Look()]
	if kind and kind.titleInk then return kind.titleInk() end
	local r, g, b = Color(base)
	return r, g, b
end

-- Where a housing's content stands (the console's buttons): in from its edges, { left, top, right, bottom } in
-- units, or nil for none said. A look with a well sinks it there and rivets the rim round it (LookFit). Fitted
-- again when it moves.
function UI.LookContent(h, keep)
	if not h then return end
	local was = h.content
	if keep and was and keep[1] == was[1] and keep[2] == was[2] and keep[3] == was[3] and keep[4] == was[4] then return end
	if not keep and not was then return end
	-- (Kept as a copy, the housing's own table written over: a drawer's slide sets it every step.)
	if keep then
		local own = h.contentOwn or {}
		h.contentOwn = own
		own[1], own[2], own[3], own[4] = keep[1], keep[2], keep[3], keep[4]
		h.content = own
	else
		h.content = nil
	end
	UI.LookFit(h, true)
end

-- A header's accent line by look, its height the same in every one: Forged and Glass as it is; Frosted
-- etched, lighter; on the slab lit full, with a flare of your color rising from its middle into the strip
-- (the very light a window's open tab is lit with: the same wash, laid over the slab, brightest at the
-- line and gone before the strip's top), the line itself crisp under it. `strip`: the flare fills it; with
-- none it stands FLARE_H tall. (An inner piece's line is its housing's: Shy.Skin dresses it through this too.)
local FLARE_H, FLARE_ALPHA = 18, 1
local flares = setmetatable({}, { __mode = "k" })   -- flare texture -> { from, to } (its alpha at each end)
local function Flare(t, ends)
	local r, g, b = Color(t.shyAccent or Theme.Accent)
	Shy.Gradient(t, "HORIZONTAL", r, g, b, ends[1] * FLARE_ALPHA, r, g, b, ends[2] * FLARE_ALPHA)
end
do
	local function Reflare(t)
		local ends = flares[t]
		if ends then Flare(t, ends) end
	end
	Shy:On("SHY_THEME", function() Shy.EachSeen(flares, Reflare) end)
end
-- What a look lays over a line (the riveted trim, the eclipse's flare, a look kind's own) and its marks are shown with
-- the line: one hidden by its owner (a docked card's, the line of a panel put away, a kit's restored) takes them with it.
local function Over(line)
	if line.shyTrim then line.shyTrim:SetShown(line.shyTrimmed == true and line:IsShown()) end
	if line.shyMarks then line.shyMarks:SetShown(line:IsShown()) end
	if line.shyFlare then
		for _, t in ipairs(line.shyFlare) do t:SetShown(line.shyFlared == true and line:IsShown()) end
	end
	if line.shyKinds then
		for key, regions in pairs(line.shyKinds) do
			local on = key == line.shyKindOn and line:IsShown()
			for _, t in ipairs(regions) do t:SetShown(on) end
		end
	end
end
local function Follow(line)
	if line.shyFollowed then return end
	line.shyFollowed = true
	local function Again() Over(line) end
	hooksecurefunc(line, "Show", Again)
	hooksecurefunc(line, "Hide", Again)
	hooksecurefunc(line, "SetShown", Again)
end

-- A header's line in whole screen pixels: UI.LINE rounded up. Two units are rarely a whole number of pixels,
-- and the game rounds a line's edges to the pixel grid wherever it falls, so the same line came out two pixels
-- in one header and three in the next. Fitted again when the UI's scale or a HUD piece's changes.
-- UI.LineHeight(region): that height in units where `region` stands (a region of the game's, placed by a kit, takes it
-- once); UI.LineFit(line) gives it to a line of our own and keeps it so.
local fitted = setmetatable({}, { __mode = "k" })
function UI.LineHeight(region)
	local per = UI.Per(region)
	if not per then return UI.LINE end
	return max(1, math.ceil(UI.LINE * per - 0.05)) / per
end
-- UI.LineFit(line, false): let go of it (an owner that sets a line's thickness itself: a list's section rule).
function UI.LineFit(line, fit)
	if fit == false then
		fitted[line] = nil
		return
	end
	fitted[line] = true
	line:SetHeight(UI.LineHeight(line))
end
-- A glyph in whole screen pixels: `units` square, rounded to the nearest pixel where it stands (never under
-- one), and drawn on the pixel grid, so a glyph's edges fall on pixels and two of a size are drawn alike
-- wherever they stand. Fitted again when the UI's scale or a HUD piece's changes.
--   UI.GlyphFit(texture, units)
local glyphs = setmetatable({}, { __mode = "k" })
function UI.GlyphFit(texture, units)
	glyphs[texture] = units
	local side = UI.Px(units, UI.Per(texture), 1)
	texture:SetSize(side, side)
	texture:SetSnapToPixelGrid(true)
	texture:SetTexelSnappingBias(0)
end
-- A small box in whole screen pixels (a talent's rank pip): w by h units, each rounded to the nearest pixel where it
-- stands (never under one), drawn on the pixel grid. A box's units are rarely whole pixels: a 5 by 3 pip at 1.22
-- pixels a unit came out 6 or 7 wide and soft at its edges. UI.BoxPixels(region, units) is that rounding alone, for
-- the gap between boxes laid in a row. Fitted again when the UI's scale or a HUD piece's changes.
--   UI.BoxFit(texture, w, h)
local boxes = setmetatable({}, { __mode = "k" })
function UI.BoxPixels(region, units)
	return UI.Px(units, UI.Per(region), 1)
end
function UI.BoxFit(texture, w, h)
	local box = boxes[texture] or {}
	box[1], box[2] = w, h
	boxes[texture] = box
	texture:SetSize(UI.BoxPixels(texture, w), UI.BoxPixels(texture, h))
	texture:SetSnapToPixelGrid(true)
	texture:SetTexelSnappingBias(0)
end

-- A badge: a count on a faint wash of its meaning color, a glyph before it when one says what is counted (a
-- group head's skill-ups and ready ones, a batch's points so far). Sized to what it says.
--   local b = UI.Badge(parent)    b:Set({ text, color, glyph, turn })    b.fill, b.glyph, b.text
function UI.Badge(parent)
	local b = CreateFrame("Frame", nil, parent)
	b:SetHeight(16)
	b.fill = b:CreateTexture(nil, "ARTWORK")
	b.fill:SetAllPoints()
	b.fill:SetColorTexture(1, 1, 1, 1)
	b.glyph = b:CreateTexture(nil, "OVERLAY")
	UI.GlyphFit(b.glyph, 8)
	b.glyph:SetPoint("LEFT", 6, 0)
	b.text = UI.Words(b, UI.NameFont(UI.TYPE.small))
	function b:Set(item)
		self.glyph:SetShown(item.glyph ~= nil)
		if item.glyph then
			UI.Mipped(self.glyph, item.glyph)
			self.glyph:SetRotation(item.turn or 0)
			UI.Tint(self.glyph, item.color)
		end
		self.text:SetText(item.text or "")
		UI.Ink(self.text, item.color)
		self.text:ClearAllPoints()
		self.text:SetPoint("LEFT", item.glyph and 17 or 6, 0)
		UI.Paint(self.fill, item.color, 0.14)
		self:SetWidth(math.ceil(self.text:GetStringWidth()) + (item.glyph and 23 or 12))
	end
	return b
end

-- A group's head: where a group of rows begins in a list (a zone's quests on the quest card, a profession's
-- categories). A band under a hairline, the name over a dim line of what is in it, the fold on the rail, a glow
-- under the mouse. Open, its rows hang under it on a faint wash, with a rail of the hover color from the fold down
-- to the last of them and, when asked, a short branch into each. Rails and branches stand on whole screen pixels,
-- the rail ending where the last branch does, and are fitted again when the UI's scale changes.
--   local h = UI.GroupHead(parent, opts)
--     height (32), rail (23: the rail's middle from the left), gutter (46: where the words begin), right (8),
--     title (12), sub (10), fold (a region of yours, or function(h) making it, on the rail instead of the family's
--     UI.FoldMark; h:SetOpen calls its :Set("open"|"shut") and the hover its :SetHovered(on) when it has them),
--     foldSize (22, the quest card's), branches (where a branch ends, from the left: a branch into each row),
--     line (one line: the name on the band's middle, what is in it as badges at the right), click(h, mouse),
--     tip(h) -> title, text, opts
--   h:Set(name, sub)       h:SetOpen(open)       h:SetAccent(color | nil): a wash of a meaning color from the left
--   h:SetBadges({ { text, color, glyph, turn } ... })   counts at the right, the first rightmost
--   h:Hang(depth, nodes)   its rows: `depth` units under the head (the wash), `nodes` each row's middle down from
--                          the head's top (the rail runs to the last); h:Hang() takes them away
--   h.text, h.sub, h.fold, h.band, h.glow
do
	local heads = setmetatable({}, { __mode = "k" })
	local function Color(c)
		if c.GetRGB then return c:GetRGB() end
		return c[1] or c.r, c[2] or c.g, c[3] or c.b
	end
	local function Snapped(t)
		t:SetSnapToPixelGrid(true)
		t:SetTexelSnappingBias(0)
		return t
	end
	local function Lay(h)
		local o, nodes = h.opts, h.nodes
		local thick = UI.BoxPixels(h, 2)
		local railX = o.rail - thick / 2
		local from = o.height / 2 + o.foldSize / 2
		local last = nodes and nodes[#nodes]
		h.wash:SetShown(h.depth ~= nil and h.depth > 0)
		if h.depth and h.depth > 0 then h.wash:SetHeight(h.depth) end
		-- The rail closes on the last branch's foot, so the two meet in a corner and neither runs past the other.
		local foot = last and (last + (o.branches and thick / 2 or 0))
		local long = foot and foot - from or 0
		h.rail:SetShown(long > 0)
		if long > 0 then
			h.rail:ClearAllPoints()
			h.rail:SetPoint("TOPLEFT", h, "TOPLEFT", railX, -from)
			h.rail:SetSize(thick, long)
		end
		local n = (o.branches and nodes) and #nodes or 0
		for i = 1, n do
			local b = h.twigs[i]
			if not b then
				b = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 1))
				UI.Paint(b, C.hot, 0.3)
				h.twigs[i] = b
			end
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", h, "TOPLEFT", railX + thick, -(nodes[i] - thick / 2))
			b:SetSize(max(1, o.branches - railX - thick), thick)
			b:Show()
		end
		for i = n + 1, #h.twigs do h.twigs[i]:Hide() end
		if h.edge:IsShown() then h.edge:SetWidth(thick) end
	end
	local function Hover(h, on)
		h.glow:SetShown(on)
		UI.Ink(h.text, on and C.hot or C.text)
		if h.fold.SetHovered then h.fold:SetHovered(on) end
		if on and h.opts.tip then
			local title, text, opts = h.opts.tip(h)
			if title then UI.Tip(h, title, text, opts or { side = "LEFT" }) end
		elseif not on then
			UI.TipHide(h)
		end
	end
	function UI.GroupHead(parent, opts)
		opts = opts or {}
		local o = { height = opts.height or 32, rail = opts.rail or 23, gutter = opts.gutter or 46, right = opts.right or 8,
			foldSize = opts.foldSize or 22, branches = opts.branches, tip = opts.tip, click = opts.click, line = opts.line }
		local h = CreateFrame("Frame", nil, parent)
		h.opts, h.twigs = o, {}
		h:SetHeight(o.height)
		h.band = h:CreateTexture(nil, "BACKGROUND")
		h.band:SetAllPoints()
		UI.Paint(h.band, C.row, 0.9)
		h.accent = h:CreateTexture(nil, "BACKGROUND", nil, 1)
		h.accent:SetAllPoints()
		h.accent:SetColorTexture(1, 1, 1, 1)
		h.accent:Hide()
		h.edge = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 3))
		h.edge:SetPoint("TOPLEFT")
		h.edge:SetPoint("BOTTOMLEFT")
		h.edge:SetColorTexture(1, 1, 1, 1)
		h.edge:Hide()
		h.rule = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 4))
		h.rule:SetHeight(1)
		h.rule:SetPoint("TOPLEFT")
		h.rule:SetPoint("TOPRIGHT")
		UI.Paint(h.rule, C.border, UI.RULE.line)
		h.glow = h:CreateTexture(nil, "BACKGROUND", nil, 2)
		h.glow:SetAllPoints()
		UI.Paint(h.glow, C.hot, UI.HOVER.row)
		h.glow:Hide()
		-- The group under it: the wash from the head's foot down, the rail and branches on the head (so they move with it).
		h.wash = h:CreateTexture(nil, "BACKGROUND", nil, -1)
		h.wash:SetPoint("TOPLEFT", h, "BOTTOMLEFT")
		h.wash:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT")
		UI.Paint(h.wash, C.hot, UI.HOVER.open)
		h.wash:Hide()
		h.rail = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 1))
		UI.Paint(h.rail, C.hot, 0.55)
		h.rail:Hide()
		-- The fold: the family's fold mark (UI.FoldMark, the quest card's), or yours.
		local fold = opts.fold
		if type(fold) == "function" then fold = fold(h) end
		h.fold = fold or UI.FoldMark(h, o.foldSize)
		h.fold:ClearAllPoints()
		h.fold:SetPoint("CENTER", h, "TOPLEFT", o.rail, -o.height / 2)
		-- The words: the name over what is in it; or, on one line, the name on the band's middle and what is in it as
		-- badges at the right (h:SetBadges).
		h.badges = {}
		h.text = UI.Text(h, "", opts.title or UI.TYPE.body, true)
		h.text:SetJustifyH("LEFT")
		h.text:SetWordWrap(false)
		if o.line then
			h.text:SetPoint("LEFT", h, "LEFT", o.gutter, 0)
		else
			h.text:SetPoint("TOPLEFT", o.gutter, -4)
		end
		h.text:SetPoint("RIGHT", h, "RIGHT", -o.right, 0)
		h.sub = UI.Text(h, "", opts.sub or UI.TYPE.small, false, C.dim)
		h.sub:SetPoint("TOPLEFT", o.gutter, -(o.height - 13))
		h.sub:SetPoint("RIGHT", h, "RIGHT", -o.right, 0)
		h.sub:SetJustifyH("LEFT")
		h.sub:SetWordWrap(false)
		h:EnableMouse(true)
		h:SetScript("OnEnter", function(self) Hover(self, true) end)
		h:SetScript("OnLeave", function(self) Hover(self, false) end)
		h:SetScript("OnMouseUp", function(self, mouse)
			if self.opts.click then self.opts.click(self, mouse) end
		end)

		function h:Set(name, sub)
			self.text:SetText(name or "")
			self.sub:SetText(sub or "")
			self.sub:SetShown(sub ~= nil and sub ~= "")
		end
		function h:SetOpen(open)
			self.open = open == true
			if self.fold.Set then self.fold:Set(self.open and "open" or "shut") end
		end
		-- Badges at the right, the first rightmost: { text, color, glyph } each (a count in a meaning color, a glyph
		-- before it); the name gives way to them.
		function h:SetBadges(list)
			local x = self.opts.right
			for i, item in ipairs(list or {}) do
				local b = self.badges[i]
				if not b then
					b = UI.Badge(self)
					self.badges[i] = b
				end
				b:Set(item)
				b:ClearAllPoints()
				b:SetPoint("RIGHT", self, "RIGHT", -x, 0)
				b:Show()
				x = x + b:GetWidth() + 4
			end
			for i = #(list or {}) + 1, #self.badges do self.badges[i]:Hide() end
			self.text:SetPoint("RIGHT", self, "RIGHT", -(x + 2), 0)
		end
		function h:SetAccent(color)
			if self.accentColor == color then return end
			self.accentColor = color
			self.accent:SetShown(color ~= nil)
			self.edge:SetShown(color ~= nil)
			if not color then return end
			local r, g, b = Color(color)
			Shy.Gradient(self.accent, "HORIZONTAL", r, g, b, 0.14, r, g, b, 0)
			self.edge:SetVertexColor(r, g, b, 0.8)
			self.edge:SetWidth(UI.BoxPixels(self, 2))
		end
		function h:Hang(depth, nodes)
			-- (Laid only when it changes: a list lays its groups out often.)
			local same = depth == self.depth and (nodes == nil) == (self.nodes == nil)
			if same and nodes then
				same = #nodes == #self.nodes
				for i = 1, #nodes do same = same and nodes[i] == self.nodes[i] end
			end
			if same then return end
			self.depth, self.nodes = depth, nodes
			Lay(self)
		end
		h:SetOpen(false)
		heads[h] = true
		return h
	end
	function UI.GroupRefit()
		for h in pairs(heads) do Lay(h) end
	end
	-- One frame laid again if it is a group head (a box scaled: only what stands in it).
	function UI.GroupLay(f)
		if heads[f] then Lay(f) end
	end
end

-- A row of choices, one picked (the pick is the primary): a list's filter, the kinds of a search.
--   local s = UI.Segments(parent, labels, onSelect(i), opts)
--     opts.width: the row spread evenly over it (else each as wide as its words), opts.height (24)
--   s:Select(i)   s:SetLabel(i, text)   s:SetCount(i, n | nil): a dim number after the words   s.buttons
--   s:SetOffered(i, on): a choice with nothing in it leaves the row, and the rest close up   s:Offered(): how many stand
--   s:Add(label): one more choice at the end
do
	local GAP = 4
	local function Fit(s)
		local o = s.opts
		local at, n = 0, 0
		for _, b in ipairs(s.buttons) do
			if not b.out then n = n + 1 end
		end
		local each = o.width and n > 0 and (o.width - GAP * (n - 1)) / n
		for _, b in ipairs(s.buttons) do
			if not b.out then
				local words = b.text:GetStringWidth() + (b.count:IsShown() and b.count:GetStringWidth() + 4 or 0)
				b:SetWidth(each or (words + 22))
				b.text:ClearAllPoints()
				b.text:SetPoint("CENTER", b, "CENTER", -(b.count:IsShown() and (b.count:GetStringWidth() + 4) / 2 or 0), 0)
				b:ClearAllPoints()
				b:SetPoint("LEFT", s, "LEFT", at, 0)
				at = at + b:GetWidth() + GAP
			end
		end
		s.offered = n
		s:SetWidth(max(1, at - GAP))
	end
	function UI.Segments(parent, labels, onSelect, opts)
		local s = CreateFrame("Frame", nil, parent)
		s.opts = opts or {}
		s:SetHeight(s.opts.height or 24)
		s.buttons = {}
		local function Make(label)
			local i = #s.buttons + 1
			local b = UI.Button(s, label, 10, function()
				s:Select(i)
				onSelect(i)
			end)
			b:SetHeight(s.opts.height or 24)
			b.count = UI.Words(b, UI.NameFont(UI.TYPE.small))
			b.count:SetPoint("LEFT", b.text, "RIGHT", 4, 0)
			b.count:Hide()
			s.buttons[i] = b
			return b
		end
		for _, label in ipairs(labels) do Make(label) end
		-- One more choice at the end, the pick kept (a row made a button at a time, over a page's steps).
		function s:Add(label)
			Make(label)
			Fit(self)
			if self.selected then self:Select(self.selected) end
		end
		function s:Select(i)
			self.selected = i
			for j, b in ipairs(self.buttons) do
				b:SetPrimary(j == i)
				UI.Ink(b.text, j == i and C.onFill or C.dim)
				UI.Ink(b.count, j == i and C.onFill or C.dim, 0.7)
			end
		end
		function s:SetLabel(i, text)
			local b = self.buttons[i]
			if not b or b.text:GetText() == text then return end
			b.text:SetText(text)
			Fit(self)
		end
		function s:SetCount(i, n)
			local b = self.buttons[i]
			if not b then return end
			local text = n and tostring(n) or nil
			if b.count:IsShown() == (text ~= nil) and b.count:GetText() == text then return end
			b.count:SetText(text or "")
			b.count:SetShown(text ~= nil)
			Fit(self)
		end
		function s:SetOffered(i, on)
			local b = self.buttons[i]
			on = on and true or false
			if not b or (not b.out) == on then return end
			b.out = not on or nil
			b:SetShown(on)
			Fit(self)
		end
		function s:Offered() return self.offered end
		Fit(s)
		s:Select(1)
		return s
	end
end

local function Refit()
	for line in pairs(fitted) do UI.LineFit(line) end
	for texture, units in pairs(glyphs) do UI.GlyphFit(texture, units) end
	for texture, box in pairs(boxes) do UI.BoxFit(texture, box[1], box[2]) end
	for h in pairs(studded) do UI.LookFit(h) end
	UI.GroupRefit()
end
-- (The whole screen's scale: everything again. A HUD piece's own scale: only what stands in it, walked down from
-- it with the rivets, below.)
local refit = CreateFrame("Frame")
refit:RegisterEvent("UI_SCALE_CHANGED")
refit:RegisterEvent("DISPLAY_SIZE_CHANGED")
refit:SetScript("OnEvent", Shy.Clocked("ui: fitted again for the screen's scale", Refit))

-- (For the parts after this one.)
P.FLARE_H, P.Flare, P.Follow, P.Kin, P.LOOK, P.Over, P.WHITE = FLARE_H, Flare, Follow, Kin, LOOK, Over, WHITE
P.boxes, P.fitted, P.flares, P.glyphs, P.looked, P.studded = boxes, fitted, flares, glyphs, looked, studded
