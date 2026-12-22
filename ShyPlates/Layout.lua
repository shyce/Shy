-- Every size and offset on a plate. Nameplate regions are restricted and can't be measured,
-- so layout uses these numbers alone. Slice and art sizes must match the files in Media.

local ADDON, ns = ...

local L = {}
ns.Layout = L

local MEDIA = ns.MEDIA

L.EDGE, L.EDGE_SLICE = MEDIA .. "Edge", 4            -- the housing's edge (Forged's; another look wears its buttons')
L.EDGE_MOST = 6      -- a look's edge's corners at most, on a housing HEALTH tall
L.SHADE, L.SHADE_SLICE, L.SHADE_REACH = MEDIA .. "Shade", 12, 7   -- the shadow a plate throws, drawn this far past it
L.GLYPHS = MEDIA .. "Glyphs"                          -- four across
L.GLYPH = { skull = 0, star = 1, shield = 2, wings = 3 }

L.HOUSING = 14       -- our housing, with nothing but health in it
L.HEALTH = L.HOUSING -- the housing now: ours, or round the game's bar at its own height (Plate's P.Measure)
L.INSET = 2          -- the edge: from the housing's outline to what it holds
L.WIDTH = 124        -- the housing's width while a kind's is left on "look" (Plate's P.Width)
L.NAME_GAP = 3       -- from the housing's top to the foot of the name
-- A nameplate style may lay more here (Theme.AddStyle's `over`). None is set without one.
--   L.NAME_AT = { point, the plate's point, x, y }: where a full plate's name stands
--   L.NAME_IN = { left, right, threat, click = { x, y }, tapped }: a full plate's name stands in the bar, from `left` inside its
--     left end to `right` short of the health text, cut short there, with no level before it. Your threat's number
--     stands `threat` before the health text, and the name stops short of it. A click lands on the bar and `x` past
--     its ends and `y` over and under it. The name is white there, a player's too; `tapped` is its color on a mob
--     someone else has tapped
--   L.BESIDE = { mark, seal, gap }: the raid mark (that size), a rank's seal (at that scale) and a PvP flag's crest
--     stand in a row left of the bar, `gap` between two (Plate:Beside)
--   L.HEALTH_TEXT: the size of the number on the bar (else L.TEXT)
--   L.ART: art of its own round the bar (Plate's LayArt)
--   L.CAST_ROW: a cast row of its own under the health bar, in place of the keel's (Cast.lua): gap (under the health
--     bar), bar (its height), icon (its size, under the bar's left end), shield = { w, h } (in the icon's place on a
--     cast nobody can stop), text (the words' size), words (from the icon to the spell's name), aim = { gap, right }
--     (who it is aimed at: after the name, ending `right` inside the bar), ground = { art, inset }, fills = { cast,
--     channel, locked, stopped }, spark = { art, wide, over }, badge (the shield's art). An art is { atlas, dense }
--   L.AURA_ROW = { size, left }: the debuff row's icons are `size` across at the usual Buff/Debuff Scale, and with
--     `left` the row starts over the bar's left end, on the bar's top, while the name is in the bar (Auras.lua)
L.NAME_SIZE = 11    -- a name's size while a kind's is left on "look" (Plate's P.NameSize)
L.LEVEL = true       -- the level before a name while Level is left on "look" (Plate's P.Level)
L.CAST_TIME = true   -- the seconds left of a cast while Cast time left is left on "look" (Cast.Time)
L.GROW = false       -- your target's plate grows while that is left on "look" (Plate's P.Grows)
L.SMALL = false      -- a minor mob's plate is small and bare until you target it, the same way (P.Small)
-- How much, where the game's own setting says nothing of use (Game.Selected, Game.Simple), and the seconds it takes.
L.SWELL = { target = 1.2, small = 0.6, glide = 0.12 }
-- A plate's states in its own colors (Theme.Lift) and art (UI.Shine): under the mouse part way, your target's or
-- focus's all the way while it is marked by "lift".
L.STATE = { hover = { lift = 0.55, shine = 0.25 }, active = { lift = 1, shine = 0.45 } }
L.TEXT = 9          -- the number on the bar, and what the cast row and a tag say
L.TEXT_INSET = 3
L.RANK = 11          -- the glyph after the name: elite, rare, a boss
L.CELL_GAP = 2       -- a tag's compartment: the housing reaches on past the bar by the tag's width and this (its edge)
L.MARK = 20          -- the raid mark, right of everything
L.MARK_GAP = 3
L.AURA_W, L.AURA_H = 24, 24      -- square, matching ShyBuffs on your frames
L.AURA_FACE = 2      -- an aura's edge (EDGE) ends this far in: its time and count stand inside
L.AURA_TIME = 11     -- the time's size at most, matching ShyBuffs; smaller where the widest wouldn't fit inside
L.AURA_GAP = 2
L.AURA_RISE = 4      -- from the top of the name to the foot of that row (the game's Debuff Padding adds to it: Game.Rise)
L.AURA_SCALE = { min = 0.7, max = 1.4, step = 0.05 }   -- the icons' size: the game's Buff/Debuff Scale, as its slider goes
L.CONTROL = 1.3      -- crowd control is this much larger
L.TITLE = 9          -- what an NPC does, under its name
L.TITLE_GAP = 1
-- A player's pet, totem or guardian as a name: this much smaller than a player's, never under `least` (where the
-- game draws their nameplates smaller itself, no smaller again: Units.Simplified).
L.PET = { step = 1, least = 9 }
-- Your own pet's plate, off its nameplate: in the layer the damage numbers are in (LOW), but well over them (they
-- stand at most a few tens of levels over their frame), so no enemy's number covers it. Windows are higher still.
L.PET_OVER = { strata = "LOW", level = 100 }
-- Behind a wall. The game fades a nameplate it can't see to `mult` of its alpha. While the plates are on, its other
-- fades are held at none, so a nameplate under `cut` is behind something. It must read so `reads` times in a row,
-- one each `tick` seconds (`rest` while you stand still). Ours then keeps `alpha` of its own. A hidden plate shows again
-- only after `reveal` reads in sight (the game's test flickers at a wall's edge). Hidden or shown, it fades over `glide`
-- seconds.
L.WALL = { tick = 0.1, rest = 0.3, reads = 2, reveal = 4, cut = 0.7, alpha = 0.45, glide = 0.25,
	cvars = { nameplateOccludedAlphaMult = "0.4", nameplateMinAlpha = "1", nameplateMaxAlpha = "1",
		nameplateSelectedAlpha = "1", nameplateNotSelectedAlpha = "1" } }
L.EXECUTE = 0.2      -- health share of the execute line, until your finisher says its own
-- In range of your finisher: a glow behind the housing, this far past its ends and over and under it.
L.FINISH = { reach = 16, rise = 11, alpha = 0.7 }
-- Threat about to change hands (a margin under `under`, not yet lost): the bar's light breathes, `period` seconds a breath.
L.WARN = { under = 0.34, light = 0.3, period = 1.1 }
L.THREAT_TEXT = 15   -- your threat's number: this far in from the bar's left end, past the seal
-- Sample plates (Test.lua): cells across, a cell's size, how far over the screen's middle the stage stands.
-- `foot`: a plate's foot over its cell's, room for its cast row.
L.TEST = { across = 4, w = 176, h = 84, up = 150, foot = 26 }

-- Target mark: corner brackets (top-left art, mirrored) or a line (end, mirrored end, middle).
L.CORNER = { top = MEDIA .. "CornerTop", bottom = MEDIA .. "CornerBottom", size = 8, t = 2.5, gap = 1 }
L.LINE = { ending = MEDIA .. "LineEnd", mid = MEDIA .. "LineMid", w = 4, h = 3, inset = 2 }

-- Tag: another addon's icon and count, in a compartment of the housing at its right end (the housing runs on past the
-- bar to hold it, a seam between them).
-- One gap through it, TAG_GAP: the seam, a gap, the icon, a gap, the count, a gap, the housing's edge (CELL_GAP).
L.TAG = 15           -- icon alone: TAG_GAP, the icon (TAG - 2 * TAG_GAP), TAG_GAP
L.TAG_GAP = 2
L.TAG_DIGIT = 6      -- a digit's width at the count's size: read off the plate's own font by Plate:Arrange (text on a
                     -- plate can't be measured), this until it is; a count is as wide as its digits
L.COUNT_LIFT = 0.5   -- the count's rise: a digit's ink sits a little under its line's middle
L.TAG_LINE = 9       -- the count's line height, read off the plate's font with the digits (Plate's P.MeasureDigit)
L.SEAT = 14          -- the same mark beside a name-only plate
L.CREST, L.CREST_GAP = 15, 2   -- a PvP flag's crest before a player's name (its height), and the gap to the name
-- A rank's seal on a full plate (an elite, a rare, a rare elite, a boss): a ring SEAL across, its middle SEAL_AT from the
-- housing's left end (over the end, a little into the bar), holding the level; the rank's dragon curled round it
-- (Shy.UI.RankDragon). The name then has no level before it and no glyph after it: the seal says both.
-- Its rim wears the edge's color; its face, a dome of enamel under the rim, a deep shade of the level's color
-- (Theme.Deep at SEAL_DEEP), and the level stands on it in white.
L.SEAL, L.SEAL_AT, L.SEAL_TEXT = 20, -6, 9
L.SEAL_RIM, L.SEAL_FACE, L.SEAL_DEEP = MEDIA .. "Seal", MEDIA .. "SealFace", 90
-- An enemy player's seal: its face a lighter shade of their class color (its hue still seen), white digits still read.
L.SEAL_CLASS_DEEP = 70
L.SEAT_GAP = 3

-- A measure in units as a whole number of pixels, where `per` (pixels a unit on the plate) is known.
L.Px = Shy.UI.Px

-- The compartment's measures, each whole pixels: its gap, its picture, the count's room (as many of the widest digit
-- as it has) and the width of them all, the housing's edge past it left out. The picture stands inside the housing's
-- inner face with a pixel clear over and under it, however the plate's height rounds to the pixel.
function L.TagParts(count, per)
	local gap, art = L.Px(L.TAG_GAP, per), L.Px(L.TAG - 2 * L.TAG_GAP, per)
	if per then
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

-- Plaque: behind the name of a name-only plate whose tag is a lead, a housing of the look worn. Strip height =
-- name size + rise; ring = strip + round; gap ring to name; reach name to the strip's end;
-- face / art = icon size in the ring with / without a back texture; shadow = ring shadow overhang; usual = the plaque's
-- length for a name whose own can't be read (a secret one), for laying a look's face on it.
L.PLAQUE = { ring = MEDIA .. "Ring", shade = MEDIA .. "RingShade",
	rise = 7, round = 7, gap = 2, reach = 9, art = 15, face = 18, shadow = 6, usual = 110 }

-- Keel: the tray under the housing for combo points and the cast row. Top slice margin is small so it can be one row tall.
L.KEEL = { art = MEDIA .. "Stem", slice = 9, top = 2, width = 113, foot = 1 }

-- Combo points: five pips in the keel's top row.
L.COMBO = { pip = MEDIA .. "Pip", well = MEDIA .. "PipWell", light = MEDIA .. "PipGlow",
	count = 5, row = 10, w = 19, h = 7, gap = 2, top = 1.5, glow = 5 }

-- Cast row: the keel's bottom row; icon, then bar, each inset 2 top and bottom.
L.CAST = 13
L.CAST_ICON = 9

-- Housing bottom above the nameplate's bottom; the space below is for the keel.
L.LIFT = 20
L.NAME_LIFT = 14     -- a name-only plate sits lower: no housing under it

-- The room a plate keeps among other nameplates when the game stacks them (Plate:Berth): past its ends (side),
-- over the name or the row of debuffs and under the cast row (air), under a housing with no cast row (foot).
-- `wide` is how much wider than the plate that room is: the game lets stacked plates overlap sideways by a
-- share of their width, so the room is that much wider and plates meet at their true ends (Driver.lua reads it).
L.BERTH = { side = 4, air = 2, foot = 3, wide = 1, widest = 2 }

-- Fixed meaning colors; they don't follow the accent.
L.COLORS = {
	-- How a unit stands to you, the family's (Theme.REACTION).
	hostile  = Shy.Theme.REACTION.hostile,
	neutral  = Shy.Theme.REACTION.neutral,
	friendly = Shy.Theme.REACTION.friendly,
	tapped   = Shy.Theme.REACTION.tapped,   -- tagged by someone else
	-- Threat, in a group: a tank's bar runs from held down to lost as the lead over the next player shrinks;
	-- a damage dealer's or healer's the other way, from held while far from pulling to lost once it is on them.
	-- The family's own threat colors (Theme.THREAT), so the threat meter reads the same.
	held     = Shy.Theme.THREAT.held,
	slipping = Shy.Theme.THREAT.slipping,
	lost     = Shy.Theme.THREAT.lost,
	theirs   = Shy.Theme.THREAT.theirs,
	guild    = { 0.40, 0.88, 0.44 },   -- a player's guild, under their name: green, as guilds are in the game
	pet      = { 0.64, 0.82, 0.66 },   -- a friend's pet, as a name: the friend's green, softer than whoever it belongs to
	kin      = { 0.58, 0.63, 0.60 },   -- whose it is, under that name: quieter than the name it stands under
	silver   = Shy.Theme.CLASSIFICATION.rare,    -- round a rare
	gold     = Shy.Theme.CLASSIFICATION.elite,   -- round an elite or a boss
	name     = { 1.00, 1.00, 1.00 },
	unknown  = { 1.00, 0.30, 0.25 },   -- a level the game won't tell
}

-- The bar's length (or its height) in a housing `span` long: less the edge each side, whole pixels at `per` as the bar
-- is set in (Plate:Arrange). As written without one.
function L.Fill(span, per)
	return span - 2 * L.Px(L.INSET, per)
end

-- The threat color at a margin from 0 (lost) through 0.5 (slipping) to 1 (held), by the colors a plate wears now.
function L.ThreatColor(margin)
	local c = L.COLORS
	local lo, hi, t
	if margin < 0.5 then
		lo, hi, t = c.lost, c.slipping, margin * 2
	else
		lo, hi, t = c.slipping, c.held, (margin - 0.5) * 2
	end
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	return lo[1] + (hi[1] - lo[1]) * t, lo[2] + (hi[2] - lo[2]) * t, lo[3] + (hi[3] - lo[3]) * t
end

-- What your damage over time still has to deal (ShyDots), on the health bar: one segment a spell in its
-- school's color (up to DOOM_SEGS; the rest join the last), at DOOM_ALPHA over the fill, a DOOM_SEAM wide
-- dark line at each one's far end; and the check at the bar's start: its size (the bar's inner height, so
-- it sits on whole units), and the length of the bar it rides, shown only over its last DOOM units (the
-- check comes into view only when the damage reaches the health).
L.DOOM_MOST = 12     -- the check is drawn for this and under
-- The window's size for a housing `tall` (the bar's inner height, at most DOOM_MOST): L.DOOM, set by P.Measure.
function L.DoomFor(tall) return math.min(tall - 2 * L.INSET, L.DOOM_MOST) end
L.DOOM = L.DoomFor(L.HEALTH)
L.DOOM_REACH = 2000
L.DOOM_SEGS = 4
L.DOOM_ALPHA = 0.7
L.DOOM_SEAM = 1

function L.GlyphCoords(name)
	local cell = L.GLYPH[name]
	return cell / 4, (cell + 1) / 4, 0, 1
end
