-- Part of Shy.UI: the looks. A look is a style of frame art (Forged, Glass, Heritage, ...). A housing is that art around one
-- panel: its background, border, header strip and shadow. This file has the built-in looks, the format for new ones
-- (UI.LookKind), and the code that makes a housing and sizes its art. UI.lua lists all the parts.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, floor, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.floor, math.max, math.min
local Blend, Color, KINDS, SLAB, SLAB_TONE, STEEL = P.Blend, P.Color, P.KINDS, P.SLAB, P.SLAB_TONE, P.STEEL
local STEEL_TONE, STRIP_FROST, STRIP_GLASS, STRIP_STEEL = P.STEEL_TONE, P.STRIP_FROST, P.STRIP_GLASS, P.STRIP_STEEL
local STRIP_STEEL_A = P.STRIP_STEEL_A

-- The looks
--
-- HUD pieces (UI.Panel or kit:Plate with `hud` or `cap`) and windows (UI.Head, kit:Head, or `window = true`) use the theme's
-- look, Theme.Look(). Menus and tooltips use other art. A panel inside another housing has none (`looks = false`, or
-- UI.SetLook(frame, false)), or there'd be two shadows. A panel made with `look` in its options keeps that look, for samples.
-- When the look changes, all others are updated on SHY_THEME. Shy.Slot and the bars' fill also follow the look. The spacing
-- between pieces is the same in all of them.
--
-- The built-in looks. Their keys are older than their names:
--   forged   "Forged". A beveled steel edge with brackets in the accent color at the corners
--   steel    "Glass". A thin steel rim and a soft shadow, with light in the accent color along the top
--   clear    "Frosted". Frosted glass: lighter at the top, a slanted band of light if it's wide enough, darker at the bottom.
--            Windows only have the rim, the light and a smooth tint, since text is hard to read on frost
--   eclipse  "Eclipse". A dark plate with a glow in the accent color around it
--   riveted  "Riveted". Brushed steel: dark grooves all over, light ones where the shine is (masked by it), and rivets along
--            the edges
-- The others are in Looks/*.lua.
--
-- For any look (`h`: a housing):
--   UI.LOOK_NAMES, UI.LOOK_WORDS, UI.LOOK_SHORT   its name, description and short description, by key
--   UI.GroundAlpha(look, h)        how opaque its background is at the current Background setting
--   UI.LookGround(look, a, h)      the same at Background `a`. UI.LookAlpha(look, a, h): the fill's alpha over a shadow
--   UI.LookFillAlpha(h, a)         the fill's alpha for a housing, with or without its shadow
--   UI.SetLook(frame, look)        changes a UI.Panel's look. nil: the theme's. false: none
--   UI.SetAccent(frame, color)     another accent color for one panel, like red on a yell's chat bubble. nil: the theme's
--   UI.LookTail(h), UI.LookEdges(h)   a chat bubble's tail, and the textures of the edge
--   UI.LookCard(parent, w, look, opts)   a card with a sample of a look
--   UI.LookArt                     the art files and sizes below
--   UI.LookBuild, UI.LookDress     make a housing and apply a look to it. UI.Panel and Shy.Skin's plates call these
--   UI.LookContent(h, keep)        says where the content is, for looks that draw a sunken area around it
--   UI.LookHold(h, per)            how far in to place a map or a picture
--   UI.LookSunk(h)                 the inner shadow over the edges of such content
--   UI.LookLine(owner, line, look, strip)   draws a header's accent line in a look
-- For the files in Looks/:
--   UI.LookKind(key, def)          registers a look. Lists all its fields
--   UI.LookSeed(h, salt)           two numbers from 0 to 1 that are always the same for a housing
--   UI.LookPool(h, name, layer, sub)   any number of similar textures (:Get(i), :Done(used))
--   UI.LookStamp(h, t, x, y, size, per, right, bottom)   for art drawn at one texel per pixel
--   UI.LookAccent(h or owner)      the accent color to use
--   UI.LookOption(h or owner, key, look)   the value of one of the look's options. Read them only through this, since a
--                                  sample has separate ones
--   UI.LookFace(h, under, behind)  puts the background on other frames, for a housing on top of its content
--   UI.LookZones(h, head, foot), UI.LookFoot(h, info), UI.LookOwnsFoot(h)   the header's and footer's height, and what's
--                                  in the footer
--   UI.LookOptions(parent, opts)   the controls for a look's options
--   UI.LookUnder(region)           moves a texture below a game window's art
-- For headers:
--   UI.HeadLine(owner, under)      the accent line. UI.LineFit keeps it on whole pixels
--   UI.LineAlpha(line, a)          its alpha. Don't use line:SetAlpha, since the next repaint would undo it
--   UI.LineMark(owner, line, c)    a bright part of it, for the open tab. kit:Mark on a game frame
--   UI.TitleText(parent, t, size)  a title. UI.HEAD has the sizes
--   UI.OnHead(region, point, house, side, x)   places something at the title's height
--   UI.HeadRail.Pack(house, pack, kit)   places the buttons in a skinned game window's header
--   UI.LookBorder(look or housing)   the border's thickness: left, top, right, bottom
--   UI.HeadLeft(house, size), UI.HeadCloseRight(house, size)   where the title starts, and where the × is
--   UI.PanelHead(f, shown)         shows or hides a panel's header art
--   UI.FillSwatch, UI.SlotSwatch   samples of a bar's fill and of the icon slots

UI.LOOK_NAMES, UI.LOOK_WORDS, UI.LOOK_SHORT = {}, {}, {}

local LOOK = {
	EDGE = Shy.MEDIA .. "PlateEdge", PANE = Shy.MEDIA .. "Pane", HALO = Shy.MEDIA .. "Halo",
	SHADE = Shy.MEDIA .. "HoverShade", LIGHT = Shy.MEDIA .. "HoverLight", SHEEN = Shy.MEDIA .. "Sheen",
	EDGE_SLICE = 4,                    -- nine-slice margin of PlateEdge and Pane
	-- Every nine-slice file is only its two margins and this many texels between them. If a region is smaller than its file,
	-- the game shrinks the margins, and the border gets thinner. UI.LookLeast: the smallest size without that.
	SLIVER = 2,
	FILL_IN = 2,                       -- how far the fill is inset, so it ends under the edge
	CALM = 6,                          -- sublevel of `calm`, the layer that makes a tooltip's text easier to read
	HOLD = 2, SUNK = { 7, 0.34, 2, 0.3 },   -- the defaults for `holds` and `sunk` in UI.LookKind
	-- How far the glow reaches outside, its nine-slice margin and its alpha. The reach is in texels of the art, not in units: the
	-- bright line is on the last texel before the piece's edge, so a smaller reach hides it under the piece.
	HALO_REACH = 16, HALO_SLICE = 20, HALO_A = 0.5,
	SHADE_SLICE = 28, SHADE_REACH = 14, SHADE_DROP = 2,   -- the shadow: nine-slice margin, reach, and how far it's moved down
	SHADE_MID = 0.5,                   -- its alpha under the piece. The fill's alpha is worked out from this
	LIGHT_H = 12, LIGHT_IN = 4,        -- the light along the top: height, and distance from both ends
	-- The light above a chat window's edit box: a bright line on top and a glow below, fading to the right. Tinted in the
	-- channel's color. One texel per unit.
	SEAM = Shy.MEDIA .. "SeamLight", SEAM_H = 12,
	REST = 0.6,                        -- alpha of the light along the top
	-- Frosted. ground: its density at Background 0, and how much full Background adds. sky: alpha of the white at the top, which
	-- ends at `down` of the height. at: where the band of light starts, as a share of the width. wide: its width per height.
	-- foot: alpha of the dark bottom. footH: its largest height.
	CLEAR = { shade = 0.7, ground = { 0.35, 0.55 }, sky = 0.16, down = 0.45, sheen = 0.08, at = 0.22, wide = 1.6, band = { 0.19, 0.56 }, foot = 0.30, footH = 10, frost = 0.5 },
	-- Windows in the glass looks. clear: `window` in UI.LookKind. lift, lean: how far the tint is moved from the panel's color
	-- toward white and toward the accent.
	GLAZE = { clear = 0.25, lift = 0.10, lean = 0.10 },
	ECLIPSE = { shade = 0.8, inset = 1 },
	GRAIN = Shy.MEDIA .. "Grain",      -- the default texture of leather buttons. One texel per unit, tiled
	-- Riveted. The edge and the brushed texture have one texel per unit. RIVET has a drawing for each size in pixels, from
	-- RIVET_CELLS.least to .most, from left to right with 1 texel between them. There are four rows of them, most + 1 apart.
	-- In a drawing of size S, the middle is on texel floor(S / 2), on that texel's left edge, on its top edge, or on both.
	-- w, h: the file's size.
	METAL_EDGE = Shy.MEDIA .. "MetalEdge", METAL_EDGE_SLICE = 4, BRUSHED = Shy.MEDIA .. "Brushed", BRUSHED_LIT = Shy.MEDIA .. "BrushedLit",
	METAL_SHEEN = Shy.MEDIA .. "MetalSheen", RIVET = Shy.MEDIA .. "Rivet", RIVET_CELLS = { least = 4, most = 24, w = 314, h = 99 },
	-- sew: how far a rivet's middle is from the edge. If the content is in a well, it's halfway between the well and the
	-- edge's bevel, which is `edge` thick. period: the distance between rivets. row: a drawing's size. least: smaller housings
	-- have no rivets. sheen: the shine's alpha, times `solid` in windows. lit: alpha of the light grooves. foot: `footAlpha`.
	RIVETED = { shade = 0.6, inset = 1, sew = 4.5, edge = 2, period = 24, row = 6, least = 24, sheen = 0.85, solid = 0.7, lit = 1, foot = 0.5 },
	-- The edge of a well (nine-slice) and the metal trim (tiled across). See UI.LOOK_ZONES.
	METAL_WELL = Shy.MEDIA .. "MetalWell", WELL_SLICE = 4, METAL_TRIM = Shy.MEDIA .. "MetalTrim",
}
UI.LookArt = LOOK
-- How opaque the backgrounds are. The base is each look's `density` (UI.LookKind).
--   through   the default for a look's `through`: its art over the background is at alpha a ^ through
--   track     the default for a look's `track`
--   glaze     the least alpha of an empty slot's background on a see-through piece
--   focus     the background of Edit Mode's frame around the selected piece. 0, to show the piece unchanged
--   read      the least for windows you read in a hurry (`read` in UI.Panel and kit:Plate), like loot
--   tip       the least for tooltips (`tip` in UI.Panel)
--   calm      the default for a look's `calm`
UI.GROUND = { through = 0.5, track = 0.5, glaze = 0.35, focus = 0, read = 0.85, tip = 0.92, calm = 0.15 }
-- Each look's `zones`, by key: art for the parts of a housing. The header goes from the top to its line (h.zoneHead), the
-- footer is a strip along the bottom, like chat's edit box (h.zoneFoot), and the content is between them. Without a header
-- there's only a well if the owner says where the content is (UI.LookContent).
--   trim      a metal texture for the header's accent line, tinted in the accent color
--   well      a sunken area for the content. color, alpha: its fill. solid: the alpha in windows. art, slice: its bevel.
--             IN: the distance from the sides and the bottom. GAP: the space around content from UI.LookContent
--   footWell  the same for the footer (color, alpha, solid, art, slice, IN)
UI.LOOK_ZONES = {}
-- The textures the built-in looks share, as keys on a housing. Those only the forged look uses aren't here, and the rivets
-- are in h.rivets. UI.LookParts(h) returns every texture a housing has.
UI.LOOK_PARTS = { "shade", "halo", "edge", "pane", "frost", "glaze", "sky", "sheen", "foot", "light",
	"brushed", "plateSheen", "brushedLit", "metalEdge",
	"wellFill", "well", "rimTop", "rimBottom", "rimLeft", "rimRight", "footFill", "footWell", "calm" }
-- Which parts cover the inside of a housing, and which are behind it. UI.LookKind adds each look's `face` and `behind`. If the
-- housing's frame is above its content, like the border over the world map, they have to go on frames below the content
-- (UI.LookFace). h.litMask, the mask of brushedLit, goes along.
UI.LOOK_FACE = { "glaze", "brushed", "plateSheen", "brushedLit", "wellFill" }
UI.LOOK_BEHIND = { "halo", "shade" }
local DARK, WHITE = { 0, 0, 0 }, { 1, 1, 1 }
local looked = setmetatable({}, { __mode = "k" })   -- housing -> a function that applies the theme's look again

-- Returns a function for a look's `density`. clear: how see-through it is at Background 0. power: how fast that goes away.
function UI.LookDense(clear, power)
	return function(a) return 1 - clear * (1 - a) ^ power end
end

-- The tint of windows in the glass looks: the panel's color, a bit toward white and the accent.
function UI.GlazeColor()
	local p, G = C.panel, LOOK.GLAZE
	local r, g, b = Blend(p[1], p[2], p[3], 1, 1, 1, G.lift)
	local ar, ag, ab = Theme.Accent()
	return Blend(r, g, b, ar, ag, ab, G.lean)
end

-- The built-in looks, with the same fields as UI.LookKind. Read them with UI.LookSays and don't check for a look's name. Their
-- art is the shared parts (UI.LOOK_PARTS).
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
			divider = { lines = { { 0, "dark", 0.55 }, { 1, "text", 0.16 } } },
		},
		steel = {
			name = "Glass", docks = "thin", words = "A pane of glass in a thin steel rim, lit along the top in your color.", short = "Glass in a steel rim",
			crisp = true, border = LOOK.FILL_IN, inside = 3, strength = 70,
			-- Never less than its shadow, which is already that dark.
			density = function(a) return max(a, LOOK.SHADE_MID) end,
			window = LOOK.GLAZE.clear,
			strip = function(r, g, b, a) return r, g, b, a * STRIP_GLASS, true end,
			toneBorder = function(r, g, b)
				local m = Theme.skin.metal
				return Blend(r, g, b, m[1], m[2], m[3], 0.3)
			end,
			parts = { edge = true, light = true, glaze = "window" },
			bar = "glass", ground = "glass", slot = "hairline", castArt = { file = "Pane" },
			ring = Ring("Glass", { grey = true, key = true, light = true, glow = 0.5, fine = true }),
			edgeRim = { lines = { { 1, 0, true } }, lights = true },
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
			-- Windows get the smooth tint instead of the frost.
			parts = { pane = true, light = true, frost = "screen", sky = "piece", sheen = "piece", foot = "piece", glaze = "window" },
			calm = UI.GROUND.calm,   -- for the frost and the band of light
			bar = "frosted", ground = "frost", slot = "etched", ring = Ring("Frosted", { key = true, fine = true }),
			castArt = { file = "Ice" },
			edgeRim = { lines = { { 1, 0, false, tone = { 1, 1, 1, 0.6 } }, { 1, 2, true } } },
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
			calm = UI.GROUND.calm,   -- for the brushed texture and the shine
			footAlpha = RV.foot, rivets = true,
			bar = "machined", ground = "brushed", slot = "riveted", ring = Ring("Riveted", { fine = true }),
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

-- UI.LookMeta(look) returns a look's definition, with the fields of UI.LookKind, or nil if there's no such look.
-- look: its key, or a housing.
-- UI.LookSays(key, look) returns one field of it. Nil look: the current one.
function UI.LookMeta(look)
	if type(look) == "table" then look = type(look.look) == "string" and look.look or look.building end
	return KINDS[look] or UI.LOOK_BUILT[look]
end

UI.LOOK_MARGIN = 2   -- the least `margin` below, and the default. Also the least gap between action buttons
-- How docked panels look next to each other, by kind of border (a look's `docks`). UI.Meet hides the corners where they meet.
--   groups   "joined": one outline around all of them. "separate": one around each
--   gap      the space between separate ones, in units. Nil: as wide as the dock's seam
--   seam     what's drawn between joined ones: "line" in the accent color, or "border" in the border's color
--   margin   the space between the content and the frame's visible art (UI.LookReach), in units, on all sides
UI.LOOK_DOCKS = {
	glow = { groups = "joined", seam = "line", gap = 6, margin = 4 },   -- the glow needs space next to buttons
	ornate = { groups = "joined", seam = "line", margin = UI.LOOK_MARGIN },
	thin = { groups = "joined", seam = "border", margin = 4 },          -- a thin border looks cramped close to buttons
}
UI.LOOK_DOCKS_DEFAULT = "ornate"
-- look: a key, a housing, or nil for the current look.
function UI.LookDocks(look)
	local m = UI.LookMeta(look or Theme.Look())
	return UI.LOOK_DOCKS[m and m.docks] or UI.LOOK_DOCKS[UI.LOOK_DOCKS_DEFAULT]
end
function UI.LookSays(key, look)
	local m = UI.LookMeta(look or Theme.Look())
	return m and m[key]
end

-- UI.LookShows(h, part): whether a housing shows one of the shared parts, by its look's `parts`:
--   true       always
--   "piece"    unless its background is solid (h.solid)
--   "screen"   the same, and never in a window
--   "window"   only in a window (UI.LookWindow)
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

-- UI.LookKind(key, def): registers a look from a file in Looks/ while loading. Only `name` is required. Distances
-- are in units, or in the edge's texels if `crisp` is set. "4 sides" means a number for all sides, a table { left, top,
-- right, bottom }, or a function(housing) that returns one of those. `a` is the Background setting, 0 to 1.
-- Text and settings:
--   name, words, short     its name, description and short description (UI.LOOK_NAMES, LOOK_WORDS, LOOK_SHORT)
--   offered                false: loaded, but not listed among the looks to pick
--   options                the look's options: { key, label, kind = "choice" | "switch" | "slider", choices = { { value, text,
--                          item } } | min, max, step, default, desc }. item: the ID of a game item whose icon is shown with
--                          the choice. Read them with UI.LookOption
--   strength, wells        the Background and Icon wells settings (in percent) that its presets come with
--   text                   its text effect (a key of Theme.TEXTS), used until the player picks one
-- Colors and opacity:
--   density(a, h)          how opaque the background is, 0 to 1, with its shadow and fill together. Default: a. It should be
--                          visible even at Theme.LEAST, the lowest Background. h: a housing or nil. Only use h.tip and h.cap
--                          of it, since the result is cached by those. UI.LookDense makes the usual function
--   window                 how much of the see-through part is left in windows, 0 to 1. Default: all of it. The glass looks
--                          use little, so you can still read a window on top of text
--   shade                  alpha of the shared shadow. false: none
--   through(a)             alpha of its art over the background, like a grain (UI.LookThrough). Default: a ^ UI.GROUND.through
--   fill(r, g, b, a, h)    changes the fill's color (UI.LookFill)
--   strip(r, g, b, a, h)   changes the header strip's. Also returns whether it's glossy (UI.LookStrip). h can be nil
--   toneFill(r, g, b), toneBorder(r, g, b)   change the colors of controls (UI.Skin)
--   track                  how opaque a bar's empty part is, as a share of the background. Default: UI.GROUND.track
--   surface                { file, alpha, color }: the texture on buttons, cards and nameplates (UI.LookMaterial)
--   inset                  how far in the fill starts. A number, or function(housing) that returns one or 4 sides
--   fillIn                 how far in a plaque's bar starts (UI.LookFillInset)
-- Art for small and round pieces:
--   miniArt()              its small border (h.mini, from `mini = true`) as files, for nameplates, which have no housing:
--                          { rim, rimSlice = a nine-slice and its margin, sides = { Top, Foot, Left, Right } = a tiled texture
--                          for each side, band = how wide it is, out = how far it reaches outside, run = its length per
--                          tile, join = how far it continues past each corner, face = layers over the inside }. <file>Key
--                          is the part of a texture in the accent color. No sides: only the rim. A layer of face is { file,
--                          tile = units per side (nil: stretched), alpha, accent = true to tint it, add = true for the ADD
--                          blend mode, at = { u, v } = where the texture starts }
--   ring(x)                its border around a circle: what UI.LookRingFiles returns. x: the frame it's drawn on, for
--                          UI.LookOption, or nil
--   margin                 how far its border reaches outside a piece, for placing text next to it (UI.LookMargin). A number,
--                          or margin(mini, x). mini: for the small border. x: the piece, if there is one. Default: 0
--   rims                   false: no band around the well of placed content (UI.LookContent)
-- Its art on a housing:
--   build(h, kit)          makes its textures, the first time a housing gets the look. kit.Reg(name, region) registers one as
--                          h[name], so it's shown, hidden and faded with the look. kit.Out(region, out, drop) anchors one to
--                          the housing, `out` units outside its edges. kit.Later(group, build): see UI.LookMade. Also
--                          kit.owner, kit.to, kit.inset
--   dress(h, p)            shows and paints them. p: see UI.LookDress
--   fit(h, g)              lays them out. Called when the size, the scale, the header, the footer or the title changed, and
--                          after a dress (h.dressed counts those). UI.LookBox keeps them on whole pixels. g has:
--                          w, tall, per = size in units, and pixels per unit; head, foot = the zones' heights; to, inset;
--                          sunk, well = whether there's a well, and its { left, top, right, bottom };
--                          rim = the space around placed content, in pixels per side, or nil; content (UI.LookContent);
--                          footInfo (UI.LookFoot); title, titleOwn (UI.LookTitle); texel = units per texel of the edge's art;
--                          cleared = there's free space inside the edge for `content` (a window with a UI.Body). Only then
--                          draw art there
--   undress(h)             called when a housing changes to another look, to undo changes to the window itself
--   unfilled(h)            true: hides the fill, since the look draws the whole background
--   crisp                  its frame is one nine-slice made with kit.Out. That's drawn at whole pixels per texel at every
--                          scale, and the look's distances are in its texels. Leave it out if the frame is other art
--   zones                  art for the header's line, the content and the footer. See UI.LOOK_ZONES
--   parts                  which shared parts it shows: { edge = true, frost = "screen", ... }, see UI.LookShows. pane: the
--                          pane's color. footAlpha: the foot's alpha
--   forged                 uses the forged look's art: the edge, brackets, caps and facets
--   rivets                 rivets along the edges
--   face                   the names of its regions and pools that cover the inside (UI.LOOK_FACE). h.faceMasks: their masks
--   calm                   how much of the face is left behind a tooltip's text, 0 to 1 (UI.LookCalm)
--   edge                   the names of all its others. Each one has to be in face or edge
--   behind                 those in edge that are outside or behind the piece, like a glow (UI.LOOK_BEHIND)
--   backs                  those in edge that are its background (UI.LookBacks)
--   rimPools               the pools in face that are part of its border, not its background (UI.LookBacks)
--   corners                its corner decorations: { TL = { names }, TR = , BL = , BR = }. UI.Meet hides those where two
--                          pieces meet. A look that sizes them asks UI.Meet.Reach how big they can be. Its fit sets
--                          h.noCorners on pieces that get no frame
--   sides                  its art along each side: { T = { names }, B = , L = , R = }. UI.Meet hides those between two pieces
--   joins                  true: its fit reads UI.Meet.Joined, so UI.Meet runs it again when a corner is joined or freed. Needs
--                          `corners` ({} without corner art). Looks with `sides` don't need it
--   kin                    the key of a look with the same regions, to share them on a housing
--   tail(h)                its chat bubble tail (UI.LookTail)
-- Headers and footers:
--   line(owner, line, strip) -> regions, lay   art over the header's line, made once per line. lay() updates it after a theme
--                          change. shyUnder on a region: it's below the text, and stays there when UI.LineOver moves the line
--   lineUnder              how far that art reaches below the line in the small border, in units. Menus start their rows
--                          that much lower. Default: 0
--   lineAlpha              the alpha of the plain line. 0 hides it
--   flare                  a glow on the header's line
--   title(fontString, on)  changes a title's style, or restores it
--   titleInk() -> r, g, b  the color for titles that title() isn't called for (UI.TitleInk)
--   band(h)                the title bar it draws for windows, or nil (UI.HeadBand)
--   folded(h)              the least height of a window that's folded to its header, or nil
--   titleText(h)           the font string with a window's title, if it isn't head.title (UI.TitleWords)
--   titleBar               true: windows show their name and an icon in the title bar, so pages don't repeat them
--   ownsFoot               true: it draws the footer itself (UI.LookFoot)
--   foot                   { fill, fillA, rule, ruleA }: the colors and alphas of a window's footer (UI.PaintFoot)
--   accentLines            false: no lines in the accent color, like under headers and tabs
--   heads                  { lead, header }: names of the game's fonts to take the colors for UI.Lead and UI.Header from
-- Sizes, for placing content. The functions are in LookParts.lua:
--   border                 the frame's thickness (UI.LookBorder). 4 sides
--   inside                 where a background can start, if the art reaches further in than border (UI.LookInside). 4 sides
--   reach                  where the visible art ends, if border includes empty space (UI.LookReach). 4 sides
--   empty                  the space between the edge and the frame, included in border (UI.LookEmpty). 4 sides
--   headIn                 the frame's thickness around a header, if it's thinner there. A number or function(housing)
--   content                extra space for a window's content (UI.LookContentIn). 4 sides
--   out                    how far the frame is drawn outside the edge (UI.LookOut). A number or function(housing)
--   cut                    how much of each corner the frame cuts off (UI.LookCut). A number or function(housing)
--   holds                  the gap between the frame and a map or picture (UI.LookHold). A number or function(housing).
--                          Default: LOOK.HOLD
--   sunk                   the inner shadow over the edges of those (UI.LookSunk): { depth, alpha, depth, alpha }, first the
--                          soft layer, then the tight one. false: none. Default: LOOK.SUNK
--   flush, under           for a frame drawn on top of the content (shyLineOver). flush: where a map or picture starts, so
--                          the frame hides its edge. under: how far a bar's fill goes under the frame (UI.LookBed). 4 sides
--   hug                    how far in the mini border's solid part reaches, where a thin bar's content starts (UI.LookHug).
--                          nil: 2 units of the border and a gap of 1. 4 sides
--   thick                  how wide the border's solid line is, in units, if that's neither `flush` nor where the
--                          background begins. Where a tab joins a housing, the lines run on by this much (Housings.lua, G.Solid)
--   docks                  the kind of border for docked panels, a key of UI.LOOK_DOCKS
--   separator              the alpha of the line between two joined panels. false: none
-- Other pieces. bar, slot and ground can each be a function(x) that returns the key instead. x is the frame it's for, or
-- nil. Pass x to UI.LookOption, so a sample of another preset uses that preset's look options.
--   bar                    the fill of bars (a key in Skin.BARS)
--   castArt                the material over a cast bar's fill (UI.CastArt): { file = the end of its texture's name, CastArt...,
--                          alpha, color = true if the art has colors (else it gets the theme's light), dark = true to draw it
--                          in black, hard = true for a cast bar whose fill ends in an ink line instead of a light }, or a
--                          function() that returns that
--   slot                   the style of icon slots (Shy.Slot) while that setting is on "auto"
--   ground                 the background of an empty slot (a key of Shy.Slot.GROUNDS)
--   slotRow                true: a gradient runs across the whole pet bar, stance bar and row of bag slots, where Blizzard
--                          has container frames between the slots and the bar. Default: across each container
--   buttonSlot             the slot style of our action buttons, if they have a different one. The player's choice of the
--                          game's style comes first. "native": the game's button art, with its frame behind the main bar
--                          (Shy.Slot.GameBar)
--   buttonFace             changes ShyBars' buttons with the game's art to match the game's (ActionButtonTemplate.xml). Any
--                          field can be nil for ours: { crop = share of the icon cut off on each side, gloss = false,
--                          sweep = { inset, charge = insets of the cooldowns, in units of a 45-unit button, color },
--                          pushedLayer = the draw layer of the pushed art, which is under the frame by default,
--                          pager = the main bar's page number and arrows, in the game's layouts (see Forever.lua) }
--   auraSlot               the slot style of your buffs in ShyBuffs' "Icons" style. As with buttonSlot, only the player's
--                          choice of the game's style comes first. "none": only the icon, uncropped. Debuffs and weapon
--                          coatings keep their colored frame
--   bagSlot                the same for bag slots. "native": the game's item button, or the look's art for it (UI.GamePiece)
--   bagPicture             false: empty bag slots don't show the bag's picture
--   gameBags               "bag": the game's bag windows use bagSlot too
--   bankSlot               "bag": the bank uses bagSlot, instead of its gold slots
--   slotMask               a mask file for the frame and the icon of the "native" item button
--   slab                   one long stone behind the main bar, the menu, the bags and the experience bar, in the game's
--                          layouts (Slab.lua). In texels: PITCH = from one cell to the next, TALL, RAIL = the height of the
--                          experience bar's part, MIDDLE = a button's middle above the bottom, BUTTON = a button's size,
--                          GAP = the least space next to a button. CAP = { w, h, into }: the art at both ends, `into` of it
--                          over the slab. art: the textures' name, with %d for the number from the left, each SHEET wide.
--                          parts: where each part starts and ends
--   gilt                   how far the "gilt" slot's gold is moved toward the accent color, 0 to 1. Default: 1
--   key                    the button style of a built-in look (UI.KEY_MAKES). Other looks set UI.KEY_MAKES[key] themselves
--   keyShade               the shadow under buttons, if it isn't `shade` (UI.LookMaterial)
--   scroll(area, thumb, track, on)   draws the look's scroll bar, or removes it (on = false). It has to show and hide its art
--                          along with the thumb and the track. ShyCore moves them
--   metal                  { r, g, b } or a function that returns it: the color of our rings and dials (UI.LookMetal)
--   rows                   bars with text, like the damage meter's and the threat meter's (UI.BAR_ROW): { font = a key of
--                          Theme.FONTS, plain = no highlight on the fill's edges, mine = { line, wash } = the alphas of the
--                          outline and the highlight of your own row }
--   timer                  the bar of a tracked buff (ShySkin's Cooldowns.lua): { fill, ground, ring, spark, ... }, or "game"
--                          for the game's
--   unlit                  true: no lights in the accent color on our pieces (UI.LookLight)
--   letters                { object = the name of a font object, title = { r, g, b }, under = { r, g, b } }: the font and
--                          colors for the pieces at the top of the screen (UI.LookLetters)
--   floor(t, to, inset)    draws the background behind their text on texture t (UI.LookFloor)
--   inks                   { head = { r, g, b } }: the color of our headings (UI.LookInks)
--   names                  how many points larger names on unit frames are (Theme.NameBoost). Default: 1
--   caption                the conversation window shows the speaker's name on a plaque
--   edgeRim                the border around the screen's edge (Edge.lua): { lines = { { width, inset, colored, tone = { r, g,
--                          b, a } or a function }, ... }, lights = light along the top and bottom, corners = "bracket" or
--                          "rivet", halo = a glow in the corners, glow = its alpha }. Default: the forged look's
--   divider                the line between two things next to each other (UI.Divider): lines, tall, fade, dash
--   searchArt              true: a search field has this client's magnifying glass and clear button (UI.FieldGlyph)
--   check                  the look's checkbox: { W, H = the art's size, BOX = the box's size inside it, PIECES = the game's
--                          atlas names, Put(t, piece) = draws "box", "tick" or "off" (a disabled tick) } (UI.LookCheck)
-- Looks that copy one of the game's styles:
--   gameArt                true: the game's art stays, like the gryphons (UI.LookGameArt)
--   chrome() -> metal      the game's windows keep the game's frames, in this metal: "bronze" or "silver"
--   chromeColors           { [metal] = { metal, edge, glyph, lit, idle, strip } }: colors for our pieces next to those
--   gameTabs               the tabs of the game's windows, if the look's have another size: { top, foot, Put(parts, state) ->
--                          the ends' widths, PutOver(t) }. top, foot: { EDGE, OUT, WORDS, OVER = { left, top, right, foot },
--                          rest, lit }, for tabs along that side. rest, lit: { art, tall, DROP }
--   card                   the look's screen on its card (UI.LookCard). Its fields are listed over SCREEN in Panels.lua
--   drop, menu, minimap, ends, sideTabs, gameNames, barFrames, ownBarFrames   see the look files that set them
function UI.LookKind(key, def)
	KINDS[key] = def
	UI.LOOK_NAMES[key], UI.LOOK_WORDS[key], UI.LOOK_SHORT[key] = def.name, def.words or "", def.short or def.name
	UI.LOOK_ZONES[key] = def.zones
	for _, name in ipairs(def.face or {}) do UI.LOOK_FACE[#UI.LOOK_FACE + 1] = name end
	for _, name in ipairs(def.behind or {}) do UI.LOOK_BEHIND[#UI.LOOK_BEHIND + 1] = name end
	Theme.AddLook(key, def.options)
	Theme.SetLookText(key, def.text)
	return def
end

-- The functions below return one of a look's fields. Nil look: the current one.
function UI.LookGameArt(look)
	local kind = KINDS[look or Theme.Look()]
	return kind ~= nil and kind.gameArt == true
end

function UI.LookCheck(look)
	local kind = KINDS[look or Theme.Look()]
	return kind and kind.check or nil
end

-- Resolves a setting for a part that can look like the game's or like ours, such as a nameplate's border. "look" becomes
-- "game" in a look with the game's art, else `ours` ("theme" by default). Other values are returned as they are.
function UI.LookPart(value, ours)
	if value ~= "look" then return value end
	return UI.LookGameArt() and "game" or ours or "theme"
end

-- The same for unit frames and nameplates (kind: "frames" or "plates"), where the unit style comes before the look.
function UI.StylePart(kind, part, value, ours)
	if value == "look" then
		local says = Theme.StylePart(kind, part)
		if says ~= nil then return says end
	end
	return UI.LookPart(value, ours)
end

function UI.LookUnlit(look)
	local kind = KINDS[look or Theme.Look()]
	return kind ~= nil and kind.unlit == true
end

-- UI.LookLight(texture) -> texture: registers a light in the accent color, so looks with `unlit` hide it. The owner can keep
-- calling Show and Hide. The last call counts again when the look changes.
do
	local wanted = setmetatable({}, { __mode = "k" })   -- texture -> whether its owner wants it shown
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
	local was   -- unlit at the last theme change
	Shy:On("SHY_THEME", function()
		local unlit = UI.LookUnlit() and true or false
		if unlit == was then return end
		was = unlit
		busy = true
		for t, want in pairs(wanted) do t:SetShown(want and not unlit) end
		busy = false
	end)
end

-- Returns { file = the font file, title = color, under = color }, or nil to use the theme's.
function UI.LookLetters(look)
	local kind = KINDS[look or Theme.Look()]
	local letters = kind and kind.letters
	if not letters then return nil end
	local object = _G[letters.object]
	local file = object and object:GetFont()
	if not file then return nil end
	return { file = file, title = letters.title, under = letters.under }
end

-- Draws the look's background for a plaque on texture t, over `to`. If it has none, hides t and returns false.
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

function UI.LookInks(look)
	local kind = KINDS[look or Theme.Look()]
	return kind and kind.inks or nil
end

function UI.LookMetal(look)
	local kind = KINDS[look or Theme.Look()]
	local metal = kind and kind.metal
	if type(metal) == "function" then metal = metal() end
	return type(metal) == "table" and metal or nil
end

-- UI.LookSeed(h, salt) -> x, y: two numbers from 0 to 1 that are always the same for a housing, for example to start a tiled
-- texture at a different place on each piece. salt: a name for each use, to get other numbers. They come from the
-- frame's shySeedKey or name. A frame without a name gets new ones every session.
-- The hash is squared modulo a prime a few times. Without that, similar names like glint1 and glint2 give similar numbers. The
-- prime is below 2^26, so the squares are exact in a double.
do
local SEED = { PRIME = 67108859, ROUNDS = 3, MIX = { 3, 5 }, ADD = { 7919, 104729 } }
function UI.LookSeed(h, salt)
	salt = salt or ""
	local kept, keptB = h.seeds, h.seedsB
	if kept and kept[salt] then return kept[salt], keptB[salt] end
	local key = h.seedKey
	if not key then
		local owner = h.owner
		-- shySeedKey lets several frames share the same numbers, like the chat windows behind one set of tabs.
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

-- Returns an entry of a list, always the same one for a housing (see UI.LookSeed). x: a housing or a frame. Nil: the first
-- entry.
--   local gem = UI.LookPick(h, GEMS, "gem")   -- this housing's gem
function UI.LookPick(x, list, salt)
	if not x or #list == 0 then return list[1] end
	local h = x.owner and x or { owner = x }
	local u = UI.LookSeed(h, salt)
	return list[min(#list, floor(u * #list) + 1)]
end

-- Looping animations on a texture. The game runs them, so they cost no Lua. Calling one again changes its values.
--   UI.LookBreath(t, period, low)         fades from full to `low` and back. period: seconds for both
--   UI.LookTwinkle(t, wait, long)         fades in and out in `long` seconds, then stays hidden for `wait` seconds
--   UI.LookDrift(t, dx, dy, time, rest)   moves by dx, dy units in `time` seconds while fading in and out, then stays hidden
--                                         for `rest` seconds
--   UI.LookStill(t)                       stops them all
-- Tint the texture after the call. While its alpha is animated, the game draws a gradient as white, so shyFlat makes the theme
-- use a single color.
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
	-- Don't restart it if it's already playing.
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

-- UI.Glimmer(button, on, color): makes a small button stand out with a pulsing glow and a shine that crosses it now and then.
-- color: { r, g, b } for the glow, the accent by default. Size the button first.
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
		-- Clips the shine to the button.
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

-- Returns the accent color for a housing or a header's owner, as a function: x.accent (opts.accent of UI.Panel, for a sample of
-- another preset) or Theme.Accent. Pass it to Theme.Tint without calling it. Tinting with Theme.Accent also gets the theme's
-- gradient.
function UI.LookAccent(x)
	return x and (x.accent or x.shyAccent) or Theme.Accent
end

-- Returns the value of a look's option for a housing or a header's owner: from x.options (opts.options of UI.Panel,
-- for a sample), or the player's setting. look: nil for the housing's.
function UI.LookOption(x, key, look)
	local own = x and (x.options or x.shyOptions)
	if own and own[key] ~= nil then return own[key] end
	look = look or (x and (x.building or x.look)) or Theme.Look()
	return Theme.LookOption(look, key)
end

-- Places a square texture, for art drawn at one texel per pixel. size, x, y: in pixels. x and y count inward from the
-- top left, or from the right or the bottom if those are true.
function UI.LookStamp(h, t, x, y, size, per, right, bottom)
	local to, inset = h.to, h.inset
	local corner = (bottom and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT")
	t:ClearAllPoints()
	t:SetPoint(corner, to, corner, right and -inset[3] - x / per or inset[1] + x / per, bottom and inset[4] + y / per or -inset[2] - y / per)
	t:SetSize(size / per, size / per)
end

-- Places a region in a look's fit function, on whole pixels. l, top, r, b: how far in from the housing's edges, in units. To
-- line it up with a `crisp` edge, multiply texels by g.texel.
function UI.LookBox(t, g, l, top, r, b)
	local per, inset = g.per, g.inset
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", g.to, "TOPLEFT", UI.Px(inset[1] + l, per), -UI.Px(inset[2] + top, per))
	t:SetPoint("BOTTOMRIGHT", g.to, "BOTTOMRIGHT", -UI.Px(inset[3] + r, per), UI.Px(inset[4] + b, per))
end

-- Whether a nine-slice fits on a housing of w by tall units. texels: its two margins together. reach: how far it goes outside
-- the edges.
function UI.LookRoom(h, w, tall, texels, reach)
	local least = (h.crisp or 1) * texels - 2 * (reach or 0)
	return w >= least and tall >= least
end

-- UI.LookPool(h, name, layer, sublevel, face) -> pool: any number of similar textures on a housing, like rivets. Call it again
-- to get the same pool. They're hidden and faded with the look. face: true if they cover the inside, or name the pool in the
-- look's `face`.
--   pool:Get(i)       the i-th texture, made if needed
--   pool:Done(used)   hides those after `used`
-- Kin is a table of private functions, shared with the other files of Shy.UI. UNDER: see UI.LookUnder.
local Kin = { Pool = {}, UNDER = { BACKGROUND = 4, BORDER = 6, ARTWORK = 7, OVERLAY = 7 }, OPTION_GAP = 16, OPTION_ROW = 46 }
Kin.Pool.__index = Kin.Pool
Kin.NONE = { 0, 0, 0, 0 }
Kin.NONE_OUTS = {}
Kin.NONE_LIST = {}

-- Anchors a region to a housing, `out` units outside its edges, and `drop` units lower for a shadow. The edges are on whole
-- pixels, and a nine-slice is scaled so each of its texels is a whole number of pixels, or the other way around when it's
-- smaller (UI.Crisp). It's remembered in h.outs and placed again when the scale changes. Outside this file it's UI.LookLay.
--   lazy   for parts that only some looks show: it's not anchored until it's shown and the housing has a size
--   texels   `out` is in texels of the region's art (UI.Texels), so the same texel is at the edge at every scale
function Kin.Lay(h, region, out, drop, lazy, texels)
	h.outs = h.outs or {}
	local o = h.outs[region]
	if not o then
		o = {}
		h.outs[region] = o
	end
	o[1], o[2], o.lazy, o.texels = out or 0, drop or 0, lazy, texels
	if lazy and not h.fitted then
		o.stale = true
	else
		Kin.LayLive(h, region, o)
	end
end
-- A hidden lazy part is marked stale instead, for Kin.LayShown.
function Kin.LayLive(h, region, o)
	if o.lazy and not region:IsShown() then
		o.stale = true
	else
		Kin.LayOne(h, region, o)
	end
end
-- Places the lazy parts that are shown now. Called after every fit and dress.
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
	-- The region's scale sets the size of a texel. Its anchor offsets are scaled too, so they're divided by k below. The scale
	-- is remembered in o.k, since regions on a nameplate can't be read.
	if (o.k or 1) ~= k then
		o.k = k
		region:SetScale(k)
	end
	local out, drop = o[1], o[2]
	if o.texels and per then out = UI.Texels(out, per) end
	-- Between joined pieces, the background reaches into the gap (UI.LookJoin).
	local j = h.joinOut and Kin.OfFace(h, region, o) and h.joinOut or Kin.NO_JOIN
	local l, t, r, b = Kin.Reach(inset[1] - out, j[1]), Kin.Reach(inset[2] - out, j[2]), Kin.Reach(inset[3] - out, j[3]), Kin.Reach(inset[4] - out, j[4])
	-- If the player hid the header's background, start the background parts below the header. The same for the border.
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
	-- No ClearAllPoints needed, since it always has the same two points.
	region:SetPoint("TOPLEFT", to, "TOPLEFT", UI.Px(l, per) / k, -UI.Px(t + drop, per) / k)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -UI.Px(r, per) / k, UI.Px(b - drop, per) / k)
end
-- One side's inset: `own`, or outward by `join` if that's over 0.
function Kin.Reach(own, join)
	if join > 0 then return -join end
	return own
end
Kin.NO_JOIN = { 0, 0, 0, 0 }
-- Whether a region is in its look's `face`. Uses rawget, since reading a missing part from a housing makes it.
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
-- Whether a region is part of a housing's background: its fill, in UI.LOOK_FACE, or in its look's `backs`.
function UI.LookBacks(h, region)
	if region == h.fill or (h.fillLay and region == h.fillLay.fill) then return true end
	local kind = KINDS[h.look]
	for _, name in ipairs(kind and kind.rimPools or Kin.NONE_LIST) do
		local pool = (rawget(h, "pools") or Kin.NONE_LIST)[name]
		if pool and Kin.Listed(pool.list, region) then return false end
	end
	for _, name in ipairs(UI.LOOK_FACE) do
		if rawget(h, name) == region then return true end
	end
	for _, name in ipairs(kind and kind.backs or Kin.NONE_LIST) do
		if rawget(h, name) == region then return true end
	end
	for _, pool in pairs(rawget(h, "pools") or Kin.NONE_LIST) do
		if pool.face and Kin.Listed(pool.list, region) then return true end
	end
	return false
end
-- Whether a region is behind a housing: a shadow or a glow (UI.LOOK_BEHIND).
function UI.LookBehind(h, region)
	for _, name in ipairs(UI.LOOK_BEHIND) do
		if rawget(h, name) == region then return true end
	end
	return false
end
-- Places the fill, inset by the look's `inset`, on whole pixels. h.fillLay is from UI.LookDress.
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
-- For UI.Meet: how far the background reaches outside on each side, in units, to fill the gap to a joined piece.
function UI.LookJoin(h, l, t, r, b)
	local was = h.joinOut or Kin.NO_JOIN
	if was[1] == l and was[2] == t and was[3] == r and was[4] == b then return end
	local out = nil
	if l ~= 0 or t ~= 0 or r ~= 0 or b ~= 0 then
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
-- The icon for a choice of a look's option: choice.icon, or that of the game item choice.item. Nil without either.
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

-- Moves a look's texture to the BACKGROUND layer, below a game window's art. Kin.UNDER has the sublevel for each layer, to
-- keep them in order. For the `make` callback of UI.LookBuild.
function UI.LookUnder(region)
	local layer, sub = region:GetDrawLayer()
	local at = Kin.UNDER[layer] or 6
	if layer == "BACKGROUND" then at = min(5, max(4, at + floor((sub or 0) / 8))) end
	region:SetDrawLayer("BACKGROUND", at)
end

-- UI.LookWear sets a texture's art and remembers it, so it can be restored. Skinning a game frame clears the frame's textures,
-- and a tinted texture without a file is a solid block of color. It also marks the texture as ours, so skins skip it.
--   UI.LookWear(region, file, wrapH, wrapV, slice, tiled)   slice: nine-slice margin. tiled: in both directions
--   UI.LookWear(region, { atlas = name })                   for the game's atlases
Kin.art = setmetatable({}, { __mode = "k" })   -- region -> { file, wrapH, wrapV, slice, tiled } or { atlas = name }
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
		a[1], a[2], a[3], a[4], a[5] = file, wrapH, wrapV, slice, tiled
	else
		Kin.art[region] = { file, wrapH, wrapV, slice, tiled }
	end
	Kin.Again(region)
	Kin.Claim(region)
	return region
end

Kin.all = setmetatable({}, { __mode = "k" })   -- every housing

-- Restores the art of the current look's textures. Pools aren't included, since the look's fit sets theirs.
-- UI.LookRestore also does the header's line and the sizes. It's for a theme change that keeps the look and its options.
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

-- Returns a text that lists the textures of every housing on screen, and how many have lost their art (marked "!!"). For
-- /shy looks.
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
			-- The line is on the housing for a kit plate, since we don't write to game frames, else on the panel.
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

-- UI.LookFace(h, under, behind): for a housing whose frame is above its content, like the border over the world map. Moves the
-- parts in UI.LOOK_FACE to the frame `under`, and those in UI.LOOK_BEHIND to `behind`. Both should be below the content. Parts
-- made later follow.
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

-- Makes a look's regions on a housing with its `build`, once.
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
	-- For regions that aren't always needed. build() makes them with Reg, when the look calls UI.LookMade(h, group).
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

-- Makes a group from kit.Later. Returns true if it made it now, false if it already was.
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

-- Hides the regions of all looks on a housing except `but`, and keeps the theme from painting them until they're used again
-- (Theme.Sleep). Wakes those of `but`, without showing them.
--   but    the key the regions are stored under: the look's `kin` if it has one. Nil: hides all
--   worn   the look's key. Pools aren't shared through `kin`
function Kin.Unkindle(h, but, worn)
	if next(h.kinds) == nil and next(h.pools) == nil then return end
	worn = worn or but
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

-- UI.LookOptions(parent, opts) -> f: the controls for a look's options. It follows the current look. f.count: how many there
-- are. With none, it's hidden and 1 unit tall. opts:
--   width, perRow   of the controls. 190 and 3 by default
--   get, set        get(look, key) and set(look, key, value), to use something else than the settings
--   changed(f)      called when it was filled for another look, so its height can be different
-- f:SetLook(look) shows another look's options, or the current look's again for nil. f:Refresh() updates the values.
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
		-- Options with `preset` are only set by presets, like the metal of the native look.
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

-- The alpha of a look's shadow (its `shade`). 0 if it has none.
function UI.LookShade(look)
	local shade = UI.LookSays("shade", look or Theme.LOOK_DEFAULT)
	if shade == false then return 0 end
	return shade or 1
end

-- Caches the results of UI.LookGround and UI.LookAlpha, by look, kind of housing (see Cell) and Background. Cleared on every
-- theme change. kept: whether it's in Shy.Memory's list yet.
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
	-- 1 other, 2 tooltip, 3 `cap`, 7 window, 8 `read` window, 9 `read` piece. `solved` adds 3, and is never used in windows.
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

-- How opaque a look's background is at Background `a`, from 0 to 1. This is the fill's alpha if there's no shadow.
-- h: a housing, or nil. If a is 0, it's always 0, for panels without a background.
function UI.LookGround(look, a, h)
	look = look or Theme.LOOK_DEFAULT
	local cell = Grounds.Cell(look, h)
	local d = cell[a]
	if d == nil then
		local density = a > 0 and UI.LookSays("density", look)
		d = a > 0 and max(0, min(1, density and density(a, h) or a)) or 0
		local clear = d > 0 and UI.LookWindow(h) and UI.LookSays("window", look)
		if clear then d = 1 - clear * (1 - d) end
		if d > 0 and h and h.read then d = max(d, UI.GROUND.read) end
		if d > 0 and h and h.tip then d = max(d, UI.GROUND.tip) end
		cell[a] = d
	end
	return d
end

-- The same at the player's Background setting. Nil look: the current one.
function UI.GroundAlpha(look, h)
	return UI.LookGround(look or Theme.Look(), Theme.Strength(), h)
end

-- A color function for Theme.Paint and Theme.Tint, for a plain background without a housing.
function UI.GroundColor()
	local c = C.hud
	return c[1], c[2], c[3], UI.GroundAlpha()
end

-- The fill's alpha over a shadow, so that both together are as opaque as UI.LookGround says.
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

-- The fill's alpha for a housing, with or without its shadow.
function UI.LookFillAlpha(h, a)
	if h.shadeOn then return UI.LookAlpha(h.look, a, h) end
	return UI.LookGround(h.look, a, h)
end

-- The alpha of a look's art over its background (its `through`) at the current Background setting.
function UI.LookThrough(look)
	local through = UI.LookSays("through", look)
	local a = Theme.Strength()
	if through then return through(a) end
	return a ^ UI.GROUND.through
end

-- How much of a look's background art is left behind a tooltip's text, 0 to 1: its `calm`, or UI.GROUND.calm if it has a
-- `face`, else 1.
function UI.LookCalm(look)
	look = look or Theme.LOOK_DEFAULT
	local own = UI.LookSays("calm", look)
	if own ~= nil then return own end
	local kind = KINDS[look]
	return kind and kind.face and #kind.face > 0 and UI.GROUND.calm or 1
end

-- Paints the fill again, since its alpha depends on whether the shadow is shown.
function Kin.Refill(h)
	if h.repaint then h.repaint() end
	if h.refill then h.refill() end
end

-- Returns every texture made for a housing so far, in all looks. out: a table to add them to.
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

-- Returns an empty texture that covers the housing. Snapping, docking and UI.Meet use its edges. t: another region to place
-- there instead.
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

-- The shared parts (UI.LOOK_PARTS). Each is made, hidden, when a look shows it or when something reads h[name].
-- Kin.PART[name](h) makes one. In the same layer and sublevel, the game draws textures in the order they were made. So if
-- two parts there are used together, Kin.Make makes the lower one first.
do
	local P = {}
	Kin.PART = P
	-- { part, layer and sublevel }, bottom to top within a layer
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
	-- A key on the housing -> the part that makes it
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
	-- As in UI.LookWear.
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
		Kin.Lay(h, t, LOOK.HALO_REACH, nil, true, true)
		Theme.Tint(t, UI.LookAccent(h), 1)
		t:SetAlpha(LOOK.HALO_A)
		Art(t, LOOK.HALO, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", LOOK.HALO_SLICE)
	end
	-- The Frosted look's texture.
	function P.frost(h)
		local t = New(h, "frost", "BACKGROUND", -5)
		UI.Frost(t, C.panel)
		t:SetAlpha(LOOK.CLEAR.frost)
		Out(h, t, -LOOK.FILL_IN)
		Art(t, UI.FROST, "REPEAT", "REPEAT", nil, true)
	end
	-- The smooth tint of windows in the glass looks.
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
	-- The Riveted look, bottom to top: dark grooves, the shine, light grooves (masked by the shine) and the edge.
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
		Kin.Lay(h, mask, -LOOK.RIVETED.inset)   -- not lazy, since a mask is never shown or hidden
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
	-- Sets the art of a well's part. During UI.LookDress that's done later, for all of them.
	local function Zoned(h, name, t)
		if not h.dressing then Kin.DressWell(h, name, t) end
	end
	-- The parts of the two wells (UI.LOOK_ZONES). UI.LookFit places them.
	function P.wellFill(h)
		local t = New(h, "wellFill", "BACKGROUND", -2)
		t:SetColorTexture(1, 1, 1, 1)
		Zoned(h, "wellFill", t)
	end
	function P.well(h) Zoned(h, "well", New(h, "well", "BORDER", 1)) end
	-- The band around the well of placed content, in the header strip's color.
	local RIMS = { "rimTop", "rimBottom", "rimLeft", "rimRight" }
	function P.rims(h)
		local rims = {}
		for i, name in ipairs(RIMS) do
			local t = New(h, name, "BACKGROUND", -2)   -- as the header strip
			t:SetColorTexture(1, 1, 1, 1)
			rims[i] = t
		end
		h.rims = rims
		Zoned(h, "rims", rims)
	end
	function P.footFill(h)
		local t = New(h, "footFill", "BACKGROUND", -2)
		t:SetColorTexture(1, 1, 1, 1)
		Zoned(h, "footFill", t)
	end
	function P.footWell(h) Zoned(h, "footWell", New(h, "footWell", "BORDER", 1)) end
	-- For tooltips: the fill's color again on top of the look's background art, to make the text easier to read (UI.LookCalm).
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

	-- Whether any look uses both parts. The wells aren't in `parts`, so for those it's always true.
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
	-- Returns the part, made if needed.
	function Kin.Make(h, name)
		local made = rawget(h, name)
		if made then return made end
		for _, before in ipairs(Kin.BEFORE[name]) do
			if rawget(h, before) == nil and Together(name, before) then P[before](h) end
		end
		P[name](h)
		if h.faceOn or h.behindOn then Kin.Faced(h) end
		return rawget(h, name)
	end
	-- A housing's metatable: reading a missing part makes it. Use rawget to only check for it.
	Kin.LAZY = { __index = function(h, key)
		local name = Kin.MADE_BY[key]
		if not name then return nil end
		Kin.Make(h, name)
		return rawget(h, key)
	end }
	-- Shows or hides a part. Showing makes it if needed. Returns it, or nil if it was never made.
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

-- UI.LookBuild(owner, to, inset, make) -> h: makes a housing. Its textures are made on `owner` and cover `to`.
-- inset: { left, top, right, bottom }. Then call UI.LookDress.
--   make(name, region, own)   called for each texture when it's made, now or later. own: true if it's from a look in Looks/
-- On h: every name in UI.LOOK_PARTS (see Kin.LAZY), h.look = its look, h.rivets = the rivets so far, h.rivetLayer = { layer,
-- sublevel } for new ones, h.kinds = regions by look, h.pools = pools by name.
function UI.LookBuild(owner, to, inset, make)
	local h = setmetatable({ owner = owner, to = to, inset = inset, make = make, accent = owner.shyAccent,
		options = owner.shyOptions, outs = {} }, Kin.LAZY)
	h.rivets, h.rivetLayer = {}, { "BORDER", 2 }
	h.zoneHead, h.zoneFoot = 0, 0
	h.kinds, h.pools = {}, {}
	Kin.all[h] = true
	-- Follow its size. A texture has no OnSizeChanged, so with one the art is only sized on a dress. Frames marked with
	-- Shy.Scriptless can't have a script from us.
	if to.HasScript and not (Shy.IsScriptless and Shy.IsScriptless(to)) and to:HasScript("OnSizeChanged") then
		to:HookScript("OnSizeChanged", function() UI.LookFit(h) end)
	end
	return h
end

-- The smallest width or height, in units, where a nine-slice isn't squeezed (see LOOK.SLIVER). slice: its margin. reach: how
-- far it goes outside the piece.
function UI.LookLeast(slice, reach)
	return 2 * slice + LOOK.SLIVER - 2 * (reach or 0)
end

-- Smaller pieces have no shadow. The game would squeeze its soft corners into a hard dark block.
local SHADE_ROOM = UI.LookLeast(LOOK.SHADE_SLICE, LOOK.SHADE_REACH)
local studded = setmetatable({}, { __mode = "k" })   -- housings to fit again when the scale changes
Kin.housingOf = setmetatable({}, { __mode = "k" })    -- owner frame -> its housing
-- The rivets are drawn at one texel per pixel on whole pixels, so they all look the same.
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
-- Anchors a region's top left to `point` of `to`, and its bottom right to that of `to`.
function Kin.Span(region, to, point, x0, y0, x1, y1)
	region:ClearAllPoints()
	region:SetPoint("TOPLEFT", to, point, x0, y0)
	region:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", x1, y1)
end
-- The state of Kin.Rivets, reused so it makes no garbage: h, to, per, used = how many so far, s = a drawing's size in pixels,
-- mid = the middle in it, size = s in units, u = its x in the file, x0, y0, x1, y1 = the housing's inset, step, band.
Kin.RIV = { band = {}, CORNER = { { "BOTTOMRIGHT", "BOTTOMLEFT" }, { "TOPRIGHT", "TOPLEFT" } } }
-- Places one rivet. a, b: how far its middle is from the left or right and from the top or bottom, in half pixels. An even
-- number is between two pixels. The file has a separate row of drawings for that (v).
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
	Kin.Again(rivet)
	rivet:SetTexCoord(R.u / RC.w, (R.u + s) / RC.w, v0 / RC.h, (v0 + s) / RC.h)
	rivet:Show()
end
-- Places the rivets along two opposite sides. Each is positioned from the nearer end, so both halves match.
--   long         the side's length in pixels
--   from, upto   how far the first and the last are from the ends, in half pixels
--   across       true: the top, and the bottom too if `low`. false: the left and right, without the corners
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
-- Places all the rivets of a housing and returns how many. They're LOOK.RIVETED.sew from the edges, or in the middle of the
-- band around placed content (rim, in pixels). around: false if there's a well below a header. Then they're only along the
-- top, and along a footer that's tall enough.
function Kin.Rivets(h, w, tall, per, rim, around, foot)
	local RV, RC, R = LOOK.RIVETED, LOOK.RIVET_CELLS, Kin.RIV
	local s = min(RC.most, max(RC.least, floor(RV.row * per + 0.5)))
	R.h, R.to, R.per, R.used, R.s = h, h.to, per, 0, s
	R.mid, R.size = floor(s / 2), s / per
	R.u = (s - RC.least) * (s + RC.least + 1) / 2              -- the widths of all smaller drawings, each plus 1
	local inset = h.inset
	R.x0, R.y0, R.x1, R.y1 = inset[1], inset[2], inset[3], inset[4]
	-- band: how far the rivets' middles are from each edge { left, top, right, bottom }, in half pixels.
	local band, sew = R.band, floor(2 * RV.sew * per + 0.5)
	for i = 1, 4 do band[i] = rim and floor(RV.edge * per + rim[i] + 0.5) or sew end
	R.step = 2 * RV.period * per
	Kin.RivetRow(R, w * per, band[1], band[3], true, around or foot >= 2 * RV.sew + 1)
	if around then Kin.RivetRow(R, tall * per, band[2], band[4], false) end
	R.h, R.to = nil, nil
	return R.used
end
-- UI.LookFit(h, again): sizes everything on a housing that depends on its size, its scale, or the height of its header and
-- footer. It's called often, during animations for example, so it returns early if none of those changed. again: do it anyway,
-- after a dress or a change of the content, the footer's info or the title.
Kin.FIT_HIDES = { "shade", "sheen", "wellFill", "well", "footFill", "footWell" }
Kin.fitClock, Kin.dressClock = Shy.Clock("look: a housing fitted", "ShyCore"), Shy.Clock("look: a housing dressed", "ShyCore")
function UI.LookFit(h, again)
	local to, inset, told = h.to, h.inset, h.told
	local w, tall, per
	if told then
		w, tall, per = told[1], told[2], told[3]
	else
		w, tall = to:GetWidth(), to:GetHeight()
		-- Something behind a game menu can have a secret size (housing:Blind in UI.MenuHousing).
		if issecretvalue(w) or issecretvalue(tall) then return end
	end
	if not (w and tall) then return end
	w, tall = w - inset[1] - inset[3], tall - inset[2] - inset[4]
	if tall <= 0 then return end
	if not told then per = UI.Per(h.owner) end
	-- h.per: pixels per unit. h.crisp: units per texel of its edge.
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
	-- An owner that hides its fill has hidden the whole panel, so don't show anything until the next dress.
	if away then
		for _, key in ipairs(Kin.FIT_HIDES) do Kin.Show(h, key, false) end
		for _, t in ipairs(h.rivets) do t:Hide() end
		for _, t in ipairs(rawget(h, "rims") or Kin.NONE_LIST) do t:Hide() end
		Kin.Unkindle(h)
		if UI.Meet then UI.Meet.Fitted(h) end
		return
	end
	local shadeOn = h.shaded == true and w >= SHADE_ROOM and tall >= SHADE_ROOM
	Kin.Show(h, "shade", shadeOn)
	if shadeOn ~= h.shadeOn then
		h.shadeOn = shadeOn
		Kin.Refill(h)
	end
	-- Smaller nine-slice margins for the glow on thin housings, like a pet's nameplate, or they'd overlap.
	local halo = rawget(h, "halo")
	if halo and halo:IsShown() then
		local k = h.crisp or 1
		local reach = 2 * LOOK.HALO_REACH
		local mx = min(LOOK.HALO_SLICE, max(1, floor((w / k + reach - 1) / 2)))
		local my = min(LOOK.HALO_SLICE, max(1, floor((tall / k + reach - 1) / 2)))
		if again or h.haloSliceX ~= mx or h.haloSliceY ~= my then
			h.haloSliceX, h.haloSliceY = mx, my
			halo:SetTextureSliceMargins(mx, my, mx, my)
		end
	end
	-- The band of light goes from corner to corner in its file. Only the middle rows are used (CLEAR.band), so it ends at the
	-- pane's top and bottom instead of being cut off at the sides.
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
	-- The well (UI.LOOK_ZONES): around placed content (UI.LookContent), or from the header to the footer. rim: the space between
	-- the edge and the well in the first case, in pixels, { left, top, right, bottom }.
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
	-- The footer's well, 2 units below the other one.
	local footWell = zone and zone.footWell
	local floored = footWell ~= nil and foot > 0 and w > 2 * (footWell.IN + footWell.slice) and foot - 1 - footWell.IN > 2 * footWell.slice
	if floored then
		local x0, y0, x1, y1 = inset[1] + footWell.IN, inset[4] + foot - 1, -inset[3] - footWell.IN, inset[4] + footWell.IN
		Kin.Span(h.footFill, to, "BOTTOMLEFT", x0, y0, x1, y1)
		Kin.Span(h.footWell, to, "BOTTOMLEFT", x0, y0, x1, y1)
	end
	Kin.Show(h, "footFill", floored)
	Kin.Show(h, "footWell", floored)
	-- The band around placed content.
	local kind = KINDS[h.look]
	local rimPx = rim
	if kind and kind.rims == false then rim = nil end
	if rim then
		local n = LOOK.RIVETED.inset
		local x0, y0, x1, y1 = inset[1] + n, inset[2] + n, inset[3] + n, inset[4] + n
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
	local RV = LOOK.RIVETED
	local used = 0
	if per and UI.LookSays("rivets", h.look) and w >= RV.least and tall >= RV.least then
		used = Kin.Rivets(h, w, tall, per, rim, not sunk or rim ~= nil, foot)
	end
	for i = used + 1, #h.rivets do h.rivets[i]:Hide() end
	studded[h] = (used > 0 or (h.outs and next(h.outs) ~= nil)) or nil
	Kin.housingOf[h.owner] = h
	-- g: see `fit` in UI.LookKind.
	if kind and kind.fit then
		local g = h.fitting or {}
		h.fitting = g
		g.w, g.tall, g.per, g.head, g.foot, g.inset, g.to = w, tall, per, head, foot, inset, to
		g.texel = kind.crisp and h.crisp or 1
		g.sunk, g.rim, g.content, g.footInfo, g.title, g.titleOwn = sunk, rimPx, keep, h.footInfo, h.titleText, h.titleOwn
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
	-- UI.Meet checks the corners on the next frame, for all housings fitted in this one.
	if UI.Meet then UI.Meet.Fitted(h) end
	Kin.fitClock:Lap(debugprofilestop() - began)
end

-- Sets the size of a housing that can't be measured, like on a nameplate (`told` in UI.Panel).
-- w, tall: in units. per: pixels per unit.
function UI.LookTell(h, w, tall, per)
	local told = h.told or {}
	h.told = told
	told[1], told[2], told[3] = w, tall, per
	UI.LookFit(h)
end

-- Sets the height of a housing's header (from the top to below its line) and its footer (UI.LOOK_ZONES). Nil: no change.
function UI.LookZones(h, head, foot)
	if not h then return end
	if head then h.zoneHead = head end
	if foot then h.zoneFoot = foot end
	UI.LookFit(h)
end

-- UI.LookFoot(h, info): what a housing's footer is for, so looks can draw it differently. A look gets it as g.footInfo. If
-- it has `ownsFoot`, it draws the footer itself, and the owner should hide its line and light (UI.LookOwnsFoot).
-- info: nil, or for a chat edit box:
--   color   { r, g, b } of the channel
--   voice   "say", "yell", "whisper", "emote" or "channel"
--   idle    true while the box isn't focused
--   field   { left, right, mid }: where the text is. left, right: from the edges of h.to. mid: its middle, from the footer's
--           top. Can be nil
function UI.LookFoot(h, info)
	if not h then return end
	-- The owner sends a new table every time, so compare the values.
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

-- UI.LookTitle(h, fs, own): tells a look which font string is the title, so it can draw a box around it (`title` in
-- UI.LookKind). It's sized again when the text changes. own: it's our font string, so the look can change its color. For a
-- game window's title, kit:Head does that with UI.TitleInk. fs: nil if the header has no title, only tabs for example.
UI.LOOK_TITLED = setmetatable({}, { __mode = "k" })   -- font string -> the housing it titles
function UI.LookTitle(h, fs, own)
	if not h then return end
	h.titleText, h.titleOwn = fs, fs ~= nil and own == true
	if fs then
		if not UI.LOOK_TITLED[fs] then
			-- Titles are often set to the same text again, so only fit if something changed.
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

-- Returns r, g, b for a title that the look doesn't color itself, like a game window's: the look's `titleInk`, or base (a
-- color table or function). It doesn't follow theme changes, so call it again on SHY_THEME.
function UI.TitleInk(base)
	local kind = KINDS[Theme.Look()]
	if kind and kind.titleInk then return kind.titleInk() end
	local r, g, b = Color(base)
	return r, g, b
end

-- Sets where the content of a housing without a header is, like action buttons: { left, top, right, bottom } from its edges,
-- in units, or nil. A look with a well draws it there. The table is copied.
function UI.LookContent(h, keep)
	if not h then return end
	local was = h.content
	if keep and was and keep[1] == was[1] and keep[2] == was[2] and keep[3] == was[3] and keep[4] == was[4] then return end
	if not keep and not was then return end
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

-- The glow above a header's line (`flare` in UI.LookKind), made in UI.LookLine. FLARE_H: its height without a title strip.
local FLARE_H, FLARE_ALPHA = 18, 1
local flares = setmetatable({}, { __mode = "k" })   -- texture -> its alpha at the left and right end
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
-- Shows or hides a look's art over a header line along with the line. Follow does that whenever the line is shown or hidden.
local function Over(line)
	if line.shyTrim then line.shyTrim:SetShown(line.shyTrimmed == true and line:IsShown()) end
	-- Marks stay when only the look hides the line (UI.LineAway): they can be on a line in its art.
	if line.shyMarks then line.shyMarks:SetShown(line:IsShown() or (line.shyAway == true and line.shyWanted ~= false)) end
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

-- Sizes in whole pixels. The game rounds each edge to a pixel separately, so without this, equal lines and glyphs come out in
-- different sizes. The Fit functions also update their texture when the scale changes.
--   UI.LineHeight(region) -> units     the thickness of a header line (UI.LINE) at the region's scale
--   UI.LineFit(line)                   sets that. UI.LineFit(line, false) stops updating it
--   UI.GlyphFit(texture, units)        a square glyph
--   UI.BoxPixels(region, units) -> units   rounded to whole pixels, at least one
--   UI.BoxFit(texture, w, h)           a small box, like a talent's rank dots
local fitted = setmetatable({}, { __mode = "k" })
function UI.LineHeight(region)
	local per = UI.Per(region)
	if not per then return UI.LINE end
	return max(1, math.ceil(UI.LINE * per - 0.05)) / per
end
function UI.LineFit(line, fit)
	if fit == false then
		fitted[line] = nil
		return
	end
	fitted[line] = true
	line:SetHeight(UI.LineHeight(line))
end
local glyphs = setmetatable({}, { __mode = "k" })
function UI.GlyphFit(texture, units)
	glyphs[texture] = units
	local side = UI.Px(units, UI.Per(texture), 1)
	texture:SetSize(side, side)
	texture:SetSnapToPixelGrid(true)
	texture:SetTexelSnappingBias(0)
end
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

-- UI.Badge(parent) -> b: a short text on a tinted background, sized to it. Used for counts.
--   b:Set({ text = , color = , glyph = a file, turn = the glyph's rotation in radians })
--   b.fill, b.glyph, b.text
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

-- UI.GroupHead(parent, opts) -> h: the header row of a foldable group in a list, like a zone's quests. When it's open, a
-- vertical line (the rail) goes from the fold button down to the last row. opts, all in units and optional:
--   height       32
--   rail         the rail's middle from the left (23)
--   gutter       where the text starts (46)
--   right        the space on the right (8)
--   title, sub   the font sizes
--   fold         a region to use instead of UI.FoldMark, or a function(h) that makes one. If it has them, fold:Set("open" or
--                "shut") and fold:SetHovered(on) are called
--   foldSize     22
--   branches     draws a short line from the rail to each row, ending at this x
--   line         true: only one line of text, with the badges on the right
--   click(h, mouse), tip(h) -> title, text, opts
-- Methods:
--   h:Set(name, sub)       its two texts
--   h:SetOpen(open)        only changes the fold button. Show the rows yourself
--   h:SetAccent(color)     tints it from the left. Nil: no tint
--   h:SetBadges(list)      items for UI.Badge, from right to left
--   h:Hang(depth, nodes)   the open rows. depth: their total height. nodes: each row's middle, from the header's top. h:Hang()
--                          removes the rail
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
		-- The rail ends at the bottom of the last branch, so they form a clean corner.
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
		-- The background of the open rows, and the rail. They're on the header, so they move with it.
		h.wash = h:CreateTexture(nil, "BACKGROUND", nil, -1)
		h.wash:SetPoint("TOPLEFT", h, "BOTTOMLEFT")
		h.wash:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT")
		UI.Paint(h.wash, C.hot, UI.HOVER.open)
		h.wash:Hide()
		h.rail = Snapped(h:CreateTexture(nil, "BACKGROUND", nil, 1))
		UI.Paint(h.rail, C.hot, 0.55)
		h.rail:Hide()
		local fold = opts.fold
		if type(fold) == "function" then fold = fold(h) end
		h.fold = fold or UI.FoldMark(h, o.foldSize)
		h.fold:ClearAllPoints()
		h.fold:SetPoint("CENTER", h, "TOPLEFT", o.rail, -o.height / 2)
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
			-- Lists call this often, so skip it if nothing changed.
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
	-- After a scale change: for all of them, and for one frame if it's a group header.
	function UI.GroupRefit()
		for h in pairs(heads) do Lay(h) end
	end
	function UI.GroupLay(f)
		if heads[f] then Lay(f) end
	end
end

-- UI.Segments(parent, labels, onSelect, opts) -> s: a row of buttons where one is selected, like a list's filter.
-- onSelect(i) runs on a click. opts.width: spreads them evenly over it. Without it, each is as wide as its text.
-- opts.height: 24.
--   s:Select(i)            doesn't call onSelect. The first is selected at the start
--   s:SetLabel(i, text)
--   s:SetCount(i, n)       a dim number after the text. Nil: none
--   s:SetOffered(i, on)    false removes a button from the row
--   s:Offered()            how many buttons are left in it
--   s:Add(label)           adds one at the end
--   s.buttons, s.selected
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
	for f in pairs(UI.edged) do UI.EdgeFit(f) end
	for texture, units in pairs(glyphs) do UI.GlyphFit(texture, units) end
	for texture, box in pairs(boxes) do UI.BoxFit(texture, box[1], box[2]) end
	for h in pairs(studded) do UI.LookFit(h) end
	UI.GroupRefit()
end
-- When a single HUD piece is scaled, UI/Keys.lua does this for the piece alone.
local refit = CreateFrame("Frame")
refit:RegisterEvent("UI_SCALE_CHANGED")
refit:RegisterEvent("DISPLAY_SIZE_CHANGED")
refit:SetScript("OnEvent", Shy.Clocked("ui: fitted again for the screen's scale", Refit))

P.FLARE_H, P.Flare, P.Follow, P.Kin, P.LOOK, P.Over, P.WHITE = FLARE_H, Flare, Follow, Kin, LOOK, Over, WHITE
P.boxes, P.fitted, P.flares, P.glyphs, P.looked, P.studded = boxes, fitted, flares, glyphs, looked, studded
