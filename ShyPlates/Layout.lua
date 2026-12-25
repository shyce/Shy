-- Sizes, offsets and colors for plates, in UI units.
--
-- The game doesn't let addons measure anything on a nameplate, so all positions are worked out from these numbers.
-- Slice and texture sizes must match the files in Media.
--
-- Names used here and in Plate.lua:
--   housing  the frame around the health bar
--   keel     the tray under the housing, with combo points and the cast bar
--   tag      an icon and count from another addon, like a quest mob's. On a full plate it's right of the bar
--   seal     the round badge on the left end that shows the level of an elite, rare or boss
--   plaque   the housing behind the name on a plate with no health bar, for some tags
--
-- The theme can change values while it's on (Theme.AddStyle's `over`), so read them from L each time.

local ADDON, ns = ...

local L = {}
ns.Layout = L

local MEDIA = ns.MEDIA

L.EDGE, L.EDGE_SLICE = MEDIA .. "Edge", 4            -- the housing's edge. Most themes use their button edge instead
L.EDGE_MOST = 6      -- the largest slice for a theme's edge. More doesn't fit a housing this low
L.SHADE, L.SHADE_SLICE, L.SHADE_REACH = MEDIA .. "Shade", 12, 7   -- the shadow, and how far it goes past the plate
L.GLYPHS = MEDIA .. "Glyphs"                          -- four side by side, numbered in GLYPH
L.GLYPH = { skull = 0, star = 1, shield = 2, wings = 3 }

L.HOUSING = 14       -- the housing's height in our style
L.HEALTH = L.HOUSING -- its height right now. P.Measure changes it to fit the game's bar
L.INSET = 2          -- thickness of the housing's edge
L.WIDTH = 124        -- used while a kind's width is "look"
L.NAME_GAP = 3       -- from the housing to the name above it
-- A theme can also set these. They're nil otherwise.
--
--   L.NAME_AT = { point, relativePoint, x, y, over }: where a full plate's name goes. `over` draws it over the border.
--
--   L.NAME_IN: puts the name on the bar, in white and without a level.
--     left, right   space before the name, and between it and the health text
--     threat        space between your threat number and the health text
--     click         { x, y }, how far past the bar you can click
--     tapped        the name's color on a mob someone else tapped
--
--   L.BESIDE: puts the raid mark, the seal and the PvP crest in a row left of the bar.
--     mark, seal    the raid mark's size and the seal's scale
--     gap           space between them
--     from          how far left of the bar the row starts (optional)
--     ranks, rank   atlases by rank ({ elite, boss, rareelite, rare }) and their size. Shown when there's no raid mark
--                   (optional)
--
--   L.LEVEL_BOX: puts the level in a box right of the bar, instead of before the name or in the seal.
--     x, y          from the bar's right end to the middle of the box
--     size          text size
--     out           how far the box goes past the bar
--     calm          the color on units you can't attack
--     art, rim      the box's art and its border on your target and focus, as in L.ART (optional). x, y and size
--                   are then at the plate's scale
--     skull         { atlas, size }, for a hidden level (optional)
--     shade         { width, height, alpha } of a black background behind the level (optional)
--
--   L.HEALTH_TEXT: size of the health text, instead of L.TEXT.
--
--   L.ART: art around the bar. See Plate:LayArt. A piece is { atlas, slice, at, middle, dense, metal, real, past }:
--     real          keeps the plate's scale. Without it, one unit of the art is a whole number of pixels
--     past          `at` is measured from the bar's right end on both sides
--
--   L.AGGRO: art that shows while your threat is close to bad or bad. See Aggro.lua. One of the first two:
--     flare, mask   atlases of the flames above the bar and their mask, with `scale` (units per unit of the art) and `up`
--                   (from the bar's top)
--     glow          a piece like those in L.ART, around the bar. It needs the style's border
--     ink           { near, bad }: its color when threat is close, and when it's bad
--     flash         the bar's color when it flashes as threat goes bad (optional)
--
--   L.CAST_ROW: a cast bar under the health bar, instead of the one in the keel. Art is { atlas, dense }. See Cast.lua.
--     gap, bar      space above it, and its height
--     icon          the icon's size
--     shield        { w, h }, shown in place of the icon when a cast can't be interrupted. With `at` (offsets from the
--                   bar's corners) it goes around the icon instead
--     text, words   text size, and the space before the spell name
--     aim           { gap, right }, the space around the name of the cast's target
--     ground        { art, inset }
--     fills         { cast, channel, locked, stopped }. The moving ones are { fill = atlas or file, tint }, because a
--                   status bar can't use part of a file. `stopped` is art like the rest
--     spark, badge  { art, wide, over }, and the shield's art
--     light, glow   for a cast you can interrupt: the outline's color, or { atlas, dense, at } drawn around the bar
--                   instead of it
--     border        { atlas, slice, at, clear }, optional. `clear` is how much of the bar it covers on each side. It
--                   puts the spell name on the bar and the target's name centered under it, and aim is then
--                   { down, in }
--     inset         { left, right }, the bar's ends compared to the health bar's (with a border)
--     inside        the icon's offset from the bar's left end (with a border)
--
--   L.AURA_ROW: the debuff icons.
--     size          the icon size
--     left          starts the row at the bar's left end while the name is on the bar
L.NAME_SIZE = 11    -- used while a kind's name size is "look"
-- What "look" means for these settings.
L.LEVEL = true
L.CAST_TIME = true
L.CAST_TIME_FROM = 104   -- the least plate width that shows them in the keel's cast row (Cast.lua)
L.GROW = false
L.SMALL = false
-- Scales for your target's plate and for minor mobs, if the game's settings have no useful value. `glide` is how many
-- seconds the change takes.
L.SWELL = { target = 1.2, small = 0.6, glide = 0.12 }
-- How much brighter a plate gets under the mouse, and as your target or focus.
L.STATE = { hover = { lift = 0.55, shine = 0.25 }, active = { lift = 1, shine = 0.45 } }
L.TEXT = 9          -- text on the health bar, the cast bar and a tag
L.TEXT_INSET = 3
L.RANK = 11          -- the icon after an elite's, rare's or boss's name
L.CELL_GAP = 2       -- the edge on the far side of a tag
L.MARK = 20          -- the raid mark
L.MARK_GAP = 3
L.AURA_W, L.AURA_H = 24, 24
L.AURA_TIME = 11     -- the largest size for an icon's timer. It shrinks to fit
L.AURA_GAP = 2
L.AURA_RISE = 4      -- from the name to the debuffs above it, before the game's Debuff Padding (Game.Rise)
L.AURA_SCALE = { min = 0.7, max = 1.4, step = 0.05 }   -- the range of the game's Buff/Debuff Scale slider
L.CONTROL = 1.3      -- crowd control icons are this much larger
L.TITLE = 9          -- text size of the line under a name
L.TITLE_GAP = 1
-- A pet's, totem's or guardian's name is `step` smaller than a player's, but never under `least`.
L.PET = { step = 1, least = 9 }
-- Your pet's plate is drawn over the others. Damage numbers also use LOW, a few tens of levels up, so 100 clears them
-- and stays under your windows.
L.PET_OVER = { strata = "LOW", level = 100 }
-- Plates behind walls. The game fades a nameplate it can't see, and that's the only way to tell. So we turn its other
-- fades off (`cvars`), and a nameplate with less opacity than `cut` is behind something.
--   tick, rest     seconds between checks, while you move and while you stand still
--   reads, reveal  how many checks in a row must agree to hide a plate, and to show it again. Showing takes more, as
--                  the game's answer flickers at the edge of a wall
--   alpha, glide   opacity of a faded plate, and how many seconds a fade takes
L.WALL = { tick = 0.1, rest = 0.3, reads = 2, reveal = 4, cut = 0.7, alpha = 0.45, glide = 0.25,
	cvars = { nameplateOccludedAlphaMult = "0.4", nameplateMinAlpha = "1", nameplateMaxAlpha = "1",
		nameplateSelectedAlpha = "1", nameplateNotSelectedAlpha = "1" } }
L.EXECUTE = 0.2      -- where the finisher line goes until your class's value is known
-- The glow when your finisher works: how far it goes past the sides and past the top and bottom.
L.FINISH = { reach = 16, rise = 11, alpha = 0.7 }
-- The pulse when a mob is about to change target: below this threat margin, and how many seconds one pulse takes.
L.WARN = { under = 0.34, light = 0.3, period = 1.1 }
L.THREAT_TEXT = 15   -- from the bar's left end to your threat number, past the seal
-- Sample plates (Test.lua): columns, the least size of a cell, how far above the middle of the screen they are, the
-- space under each plate for its cast bar, and the least space between two plates.
L.TEST = { across = 5, w = 176, h = 84, up = 150, foot = 30, gap = 14 }

-- Marks for your target. The art is for the left side, the right side is mirrored.
L.CORNER = { top = MEDIA .. "CornerTop", bottom = MEDIA .. "CornerBottom", size = 8, t = 2.5, gap = 1 }
L.LINE = { ending = MEDIA .. "LineEnd", mid = MEDIA .. "LineMid", w = 4, h = 3, inset = 2 }

-- Tag, from left to right: gap, icon, gap, count, gap.
L.TAG = 15           -- width with only an icon, both gaps included
L.TAG_GAP = 2
L.TAG_DIGIT = 6      -- width of a digit. P.MeasureDigit replaces it with the font's real one
L.SEAT = 14          -- the tag's icon next to a name with no health bar
L.CREST, L.CREST_GAP = 15, 2   -- the PvP crest before a player's name
-- The seal's size, how far its middle is from the housing's left end, and its text size.
L.SEAL, L.SEAL_AT, L.SEAL_TEXT = 20, -6, 9
-- How much the seal's color is darkened (Theme.Deep), so white digits stay readable. SEAL_CLASS_DEEP is for enemy
-- players.
L.SEAL_RIM, L.SEAL_FACE, L.SEAL_DEEP = MEDIA .. "Seal", MEDIA .. "SealFace", 90
L.SEAL_CLASS_DEEP = 70
L.SEAT_GAP = 3

-- Rounds units to whole screen pixels. `per` is pixels per unit, or nil if it isn't known yet (no rounding).
L.Px = Shy.UI.Px

-- The sizes inside a tag: gap, icon, count, and the total width without the housing's edge.
function L.TagParts(count, per)
	local gap, art = L.Px(L.TAG_GAP, per), L.Px(L.TAG - 2 * L.TAG_GAP, per)
	if per then
		-- Keeps a pixel free above and below the icon.
		local inside = math.floor(L.HEALTH * per) - 2 * Shy.UI.Pixels(L.INSET, per) - 2
		art = math.min(art, math.max(1, inside) / per)
	end
	local digits = count and #tostring(count) or 0
	local room = digits > 0 and L.Px(L.TAG_DIGIT * digits, per) or 0
	return gap, art, room, gap + art + gap + (digits > 0 and room + gap or 0)
end

function L.TagWidth(count, per)
	local _, _, _, width = L.TagParts(count, per)
	return width
end

-- Plaque
--   rise, round    the plaque is this much taller than the name, and its ring this much taller than the plaque
--   gap, reach     from the ring to the name, and from the name to the plaque's end
--   face, art      icon size in the ring, with and without a background
--   shadow         how far the ring's shadow goes past it
--   usual          the plaque's length if the name is secret and can't be measured
L.PLAQUE = { ring = MEDIA .. "Ring", shade = MEDIA .. "RingShade",
	rise = 7, round = 7, gap = 2, reach = 9, art = 15, face = 18, shadow = 6, usual = 110 }

-- `top` is the top slice margin. It's small so the keel can be a single row tall. `side`: how much narrower than the
-- plate it is, on each side.
L.KEEL = { art = MEDIA .. "Stem", slice = 9, top = 2, side = 5.5, foot = 1 }

-- Combo points, in the top row of the keel. `w` is a point's width at most, `edge` the least space left and right of
-- the row.
L.COMBO = { edge = 5, pip = MEDIA .. "Pip", well = MEDIA .. "PipWell", light = MEDIA .. "PipGlow",
	count = 5, row = 10, w = 19, h = 7, gap = 2, top = 1.5, glow = 5 }

L.CAST = 13          -- height of the cast bar's row in the keel
-- The tag under the keel that names the cast's target.
--   tall, pad         its height without the metal, and the space left and right of the name
--   drop              from the row's bottom to its top
--   ground            how bright the theme's stone is behind a name
--   gold, metal, you  the colors of the one for you: stone, metal and text
--   cut               the part of the stone's picture it uses, 0 to 1
--   pale              how far a name's class color goes to white
L.AIM = { tall = 9, pad = 4, drop = 2, ground = 0.42, gold = { 1, 0.66, 0.14 }, metal = { 1, 0.84, 0.46 }, you = { 1, 0.96, 0.84 },
	cut = { 0.30, 0.62 }, pale = 0.35 }

-- How far the housing is above the bottom of the nameplate. The keel goes in between.
L.LIFT = 20
L.NAME_LIFT = 14     -- the same for a plate with only a name

-- The space a plate takes up when the game stacks nameplates (Plate:Berth).
--   side, air, foot  space past the sides, above and below, and below when there's no cast bar
--   wide             the game lets stacked nameplates overlap sideways by part of their width. We report plates this
--                    many times wider, so they never really overlap. Driver.lua works it out from the game's setting
--   widest           the most `wide` can be
L.BERTH = { side = 4, air = 2, foot = 3, wide = 1, widest = 2 }

-- These don't change with the accent color.
L.COLORS = {
	hostile  = Shy.Theme.REACTION.hostile,
	neutral  = Shy.Theme.REACTION.neutral,
	friendly = Shy.Theme.REACTION.friendly,
	tapped   = Shy.Theme.REACTION.tapped,   -- tagged by someone else
	-- Threat. `held` is good for your role and `lost` is bad: a tank holds the mob, everyone else doesn't have it.
	-- `tanked` is `held` for a tank. A style can make `held` the color of any enemy, but a tank has to see which mobs
	-- they hold, so styles leave `tanked` alone. `theirs` is a mob on another tank.
	held     = Shy.Theme.THREAT.held,
	tanked   = Shy.Theme.THREAT.held,
	slipping = Shy.Theme.THREAT.slipping,
	lost     = Shy.Theme.THREAT.lost,
	theirs   = Shy.Theme.THREAT.theirs,
	guild    = { 0.40, 0.88, 0.44 },
	pet      = { 0.64, 0.82, 0.66 },   -- a friendly pet's name
	kin      = { 0.58, 0.63, 0.60 },   -- the owner line under it
	silver   = Shy.Theme.CLASSIFICATION.rare,    -- the edge of a rare
	gold     = Shy.Theme.CLASSIFICATION.elite,   -- the edge of an elite or boss
	name     = { 1.00, 1.00, 1.00 },
	unknown  = { 1.00, 0.30, 0.25 },   -- a hidden level
}

-- The size inside the housing's edge, for a housing `span` wide or tall.
function L.Fill(span, per)
	return span - 2 * L.Px(L.INSET, per)
end

-- `margin` runs from 0 (lost) through 0.5 (slipping) to 1 (held). tank: you're the tank.
function L.ThreatColor(margin, tank)
	local c = L.COLORS
	local lo, hi, t
	if margin < 0.5 then
		lo, hi, t = c.lost, c.slipping, margin * 2
	else
		lo, hi, t = c.slipping, tank and c.tanked or c.held, (margin - 0.5) * 2
	end
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	return lo[1] + (hi[1] - lo[1]) * t, lo[2] + (hi[2] - lo[2]) * t, lo[3] + (hi[3] - lo[3]) * t
end

-- Texture coordinates for a glyph in GLYPHS.
function L.GlyphCoords(name)
	local cell = L.GLYPH[name]
	return cell / 4, (cell + 1) / 4, 0, 1
end
