-- The frame layouts as data, and the arithmetic that turns them into rectangles. Touches no frame.
-- A riser is a housing on a plate's top edge: plate-wide for combo points (L.COMBO), and as wide as its icons
-- for the buffs and debuffs ShyBuffs stands there (L.RISER).

local ADDON, ns = ...

local L = {}
ns.Layout = L

local MEDIA = "Interface\\AddOns\\ShyFrames\\Media\\"

-- (The bars' fill is the hatch of the theme's look: Shy.Skin.HatchBar and Shy.Skin.Hatch lay it and keep it current.)
L.NAME_FONT = MEDIA .. "BigNoodleTitling-Oblique.ttf"

L.SPACING = 1          -- between bars
L.TEXT_INSET = 4       -- a text from the end of its bar
L.TEXT_SPACING = 3     -- between a left text and the right text
L.MARK = 15            -- a mark's base size, before its own multiplier
L.MARK_SPACING = 3     -- between marks in a row

-- Nine slices with no bottom margin: a riser is open at the foot.
L.RISER_FILL, L.RISER_EDGE = MEDIA .. "RiserFill", MEDIA .. "RiserEdge"
L.RISER_SLICE = 8

-- The blade textures are drawn for 44.8 x 8, which these numbers give on a 248 wide plate.
L.COMBO = { count = 5, rise = 13, inset = 5, top = 3, height = 8, gap = 3.5, glow = 6 }
L.BLADE, L.BLADE_WELL, L.BLADE_GLOW = MEDIA .. "Blade", MEDIA .. "BladeWell", MEDIA .. "BladeGlow"

-- Icons on a plate's top edge: `size` square and `gap` apart, in `lines` rows at most (a raid boss's every
-- debuff), in a housing of the look's mini make that hugs them: `foot` between them and the edge, `pad` over them
-- (the housing's own room and its line reaching outward), the first `ends` in from the plate's end. A party
-- member's cell has one row of `cell`. Nothing ever stands past that room.
L.RISER = { size = 20, lines = 2, cell = 20, gap = 2, pad = 6, foot = 2, ends = 8 }

-- How far that housing rises over the edge: `lines` rows of icons of `size` (a plate's by default).
function L.Rise(size, lines)
	local riser = L.RISER
	size, lines = size or riser.size, lines or riser.lines
	return lines * size + (lines - 1) * riser.gap + riser.pad + riser.foot
end

-- Whether the icons on your target's plate stand on its combo points' housing: a class that builds them.
function L.Stacked(class)
	return class == "ROGUE" or class == "DRUID"
end

-- Height of what rises above a plate's top edge: combo points, and the icons when something stands them there
-- (on the combo points' housing, for a class that builds them).
function L.Overhang(icons, class)
	local combo = L.COMBO.rise
	if not icons then return combo end
	if L.Stacked(class) then return combo + L.Rise() end
	return math.max(combo, L.Rise())
end

-- Room for the panel's edge round the bars, where a plate can't say better (Plate:Pad: the look's own border and a
-- gap of whole screen pixels, `L.GAP` units rounded, the same on every side).
local PAD = { top = 3, side = 3, bottom = 3 }
L.GAP = 1

L.LAYOUTS = {
	-- Player and target.
	main = {
		width = 248, height = 51,
		fades = true,
		portrait = true,
		nameLimit = 18,   -- letters before a long name is abbreviated
		bars = {
			{ id = "health", size = 28 },
			{ id = "power", size = 14 },
			{ id = "druid", size = 4 },   -- a druid's mana while shapeshifted, player frame only
		},
		texts = {
			name = { on = "health", font = "name", size = 18 },
			health = { on = "health", font = "value", size = 12 },
			class = { on = "power", font = "value", size = 11 },
			power = { on = "power", font = "value", size = 11 },
			druid = { on = "power", font = "value", size = 10 },
		},
		-- Marks on the frame's edges: location, order within it, size.
		marks = {
			{ id = "raidTarget", location = "edge_top_right", position = 3, size = 1.3, stand = 1 },
			{ id = "leader", location = "edge_top_left", position = 29, size = 0.75 },
			{ id = "masterLooter", location = "edge_top_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "edge_bottom_right", position = 5, size = 1 },
			{ id = "voice", location = "edge_top_right", position = 28, size = 1 },
		},
	},
	-- A party member: one cell of the row over your plate and your target's. Its width comes from L.FitSquad.
	squad = {
		width = 121, height = 36,
		pad = { top = 3, side = 3, bottom = 3 },
		portrait = true,
		nameLimit = 10,
		first = true,        -- first name only
		short = true,        -- health says what is missing and no more
		role = true,         -- the role leads the name
		powerLine = true,    -- power is a line in its kind's color, with no text
		signals = true,      -- reach, an enemy on them, your target
		bars = {
			{ id = "health", size = 24 },
			{ id = "power", size = 5 },
		},
		texts = {
			name = { on = "health", font = "name", size = 15 },
			health = { on = "health", font = "value", size = 11 },
		},
		-- Buffs and debuffs stand on the top edge, so marks keep to the bottom one.
		marks = {
			{ id = "raidTarget", location = "edge_bottom", position = 3, size = 1 },
			{ id = "voice", location = "edge_bottom", position = 28, size = 0.9 },
			{ id = "masterLooter", location = "edge_bottom_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "edge_bottom_right", position = 5, size = 1 },
		},
	},
	-- A cell of the healing grid: the party and you, side by side and no wider than they need to be, so a heal is
	-- never far from the last one. The name and what is missing share the top line; the foot of the health bar is
	-- kept for what ShyBuffs marks there (L.GRID): your own heals in their seats, and a debuff.
	-- A name is its first five letters: what fits beside "-3200" whole, in the game's own letter widths (seven let
	-- "Borin" be cut to "Bo..." by the number beside it). A name cut at a letter reads as a name; one cut by three
	-- dots reads as broken.
	grid = {
		width = 88, height = 50,
		pad = { top = 3, side = 3, bottom = 3 },
		nameLimit = 5,
		first = true,
		short = true,
		role = true,
		roles = {},          -- nobody wears the role's picture: a tank is told by the first seat, and a name needs its room
		powerLine = true,
		signals = true,
		lift = 10,           -- the texts stand this far over the health bar's middle
		smooth = true,       -- health glides to its new value: a hit is seen arriving, not only landed
		bars = {
			{ id = "health", size = 39 },
			{ id = "power", size = 4 },
		},
		texts = {
			name = { on = "health", font = "name", size = 14 },
			health = { on = "health", font = "value", size = 10 },
		},
		marks = {
			{ id = "raidTarget", location = "edge_bottom", position = 3, size = 1 },
			{ id = "voice", location = "edge_bottom", position = 28, size = 0.9 },
			{ id = "masterLooter", location = "edge_bottom_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "edge_bottom_right", position = 5, size = 1 },
		},
	},
	-- A party member's pet: a bar at the end of its owner's cell.
	sliver = { width = 9, height = 24, gap = 1 },
	-- Pet, focus.
	small = {
		width = 135, height = 40,
		portrait = true,
		nameLimit = 12,
		bars = {
			{ id = "health", size = 20 },
			{ id = "power", size = 11 },
		},
		texts = {
			name = { on = "health", font = "name", size = 15 },
			health = { on = "health", font = "value", size = 11 },
			power = { on = "power", font = "value", size = 10 },
		},
		marks = {},
	},
	-- Target's target: health alone, as small as the game's, saying only what is missing. Its picture stands at its
	-- right end, as your target's does: it mirrors the focus frame across your plates.
	tot = {
		width = 120, height = 30,
		portrait = true,
		nameLimit = 10,
		first = true,
		short = true,
		bars = {
			{ id = "health", size = 22 },
		},
		texts = {
			name = { on = "health", font = "name", size = 15 },
			health = { on = "health", font = "value", size = 11 },
		},
		marks = {},
	},
}

for key, layout in pairs(L.LAYOUTS) do layout.key = key end   -- (each knows its own name: L.GAME_ROWS)

-- A portrait at one end of the frame, `seam` from the bars: set into the frame, a square as tall as the bars' room;
-- or like the game's, a circle as tall as the frame at its very end, as the game's frames of old stood theirs.
L.COLUMN = { seam = 2 }
-- The round portrait's dial (Media\PortraitFace<circle>, PortraitRing<circle>): the circles it is drawn for, the
-- room round each for its shadow, a dark line's half width, the steel's width (or that share of the circle when
-- more). Its picture reaches the middle of the ring's inner line.
-- Like the game's frames of old, the housing is shorter than the circle and runs in behind it, on the circle's
-- middle: its top and its foot each `inset` of the circle in from the frame's (the old frames' bars stood 70% as tall
-- as their portrait), its end at the circle's middle (`house`). Each bar
-- starts where the ring's edge crosses its row farthest from the circle's middle, `tuck` under it, so the ring lies
-- over its end with no gap and its fill grows out from the curve. A bar's words keep `clear` past the ring.
L.RING = { circles = { 28, 32, 36, 40, 45, 51, 58, 66, 75, 85 }, pad = 4, half = 0.41, band = 2.54, share = 0.075,
	inset = 0.15, house = 0.5, tuck = 1, clear = 2, media = "Interface\\AddOns\\ShyFrames\\Media\\" }

-- The circle drawn nearest `across` (by ratio), and the radii of its ring's lines at that size: the picture's edge
-- (the inner line's middle) and the ring's outer edge.
function L.Ring(across)
	local best, off = nil, math.huge
	for _, circle in ipairs(L.RING.circles) do
		local d = math.abs(math.log(across / circle))
		if d < off then best, off = circle, d end
	end
	local k = across / best
	local out = best / 2 - L.RING.half
	local inner = out - math.max(L.RING.band, L.RING.share * best)
	return best, inner * k, (out + L.RING.half) * k
end
-- Which setting (Portrait.lua) a kind's column follows, and the kinds whose column stands at the right end.
L.PORTRAITS = { player = "pair", target = "pair", pet = "small", focus = "small", targettarget = "small", party = "party" }
L.MIRRORED = { target = true, targettarget = true }

-- How tall your frame and your target's are (T.db.height): as the console was cut for, or as tall as the game's own
-- (its portrait is 60 across). The console plans round whichever (T:Sizes); set out of combat only (Place.Apply).
L.HEIGHTS = { compact = 51, game = 64 }

function L.MainHeight(pick)
	L.LAYOUTS.main.height = L.HEIGHTS[pick] or L.HEIGHTS.game
end

-- Which layout a unit uses, and a width multiplier.
L.UNITS = {
	player = { layout = "main" },
	target = { layout = "main" },
	party = { layout = "squad" },
	-- (game: the layout it takes standing in for the game's own, cut to its art (L.cut), as the game's is shaped: your
	-- target's target as small as your pet's, its picture at the left; your focus your target's frame, its picture at
	-- the right, at the game's focus size (`gameScale`: SMALL_FOCUS_SCALE, its frame not made larger in Edit Mode).)
	targettarget = { layout = "tot", game = "small", gameMirrored = false },
	pet = { layout = "small", widthMult = 1.3 },
	focus = { layout = "small", widthMult = 1.3, game = "main", gameMirrored = true, gameScale = 0.75 },
	partypet = { layout = "sliver" },
}

-- The layout a kind uses now: its game one while cut to the game's art.
function L.LayoutKey(unitKind)
	local def = L.UNITS[unitKind]
	return L.cut and def.game or def.layout
end
function L.Of(unitKind)
	return L.LAYOUTS[L.LayoutKey(unitKind)]
end
-- Whether its picture stands at its right end (L.MIRRORED, or the game's own shape's while cut).
function L.Mirrored(unitKind)
	local def = L.UNITS[unitKind]
	if L.cut and def.game then return def.gameMirrored == true end
	return L.MIRRORED[unitKind] == true
end
-- Its scale against the others: the game's focus is smaller than your target's frame.
function L.Scale(unitKind)
	local def = L.UNITS[unitKind]
	return L.cut and def.game and def.gameScale or 1
end

-- Standing in the game's own frames' places (Place.lua's GameHomes), a frame is cut to the game's art: as long for
-- its height as the game's from its portrait's edge to its bars' end, so its bars end where the game's do. GAME_CUT:
-- across over tall, by layout (your frame's and your target's art: 187 by 60 of the game's; its pet's and focus's:
-- 114 by 37). L.Cut(on): true when that changed.
L.GAME_CUT = { main = 187 / 60, small = 114 / 37 }
-- (By kind where its art reaches further: your target's target's mana runs to its frame's end, 115 from its portrait.)
L.GAME_CUT_OF = { targettarget = 115 / 37 }
-- Your pet's mood past its frame's end, as the game's happiness: in a ring `ring` across (the core's dial drawn for it,
-- no taller than the pet's two bars together, 18 of the game's units), `gap` past the housing, on the middle of the
-- two bars.
L.MOOD_OUT = { ring = 18, gap = 1 }
L.MOOD_IN = 16    -- ... and leading its name (a little over the name's 15)
-- Cut to the game's art, a frame's name and bars stand where the game's do: { from the art's top, height }, in the
-- game's units, its art `art` tall. Your frame (art from the portrait's top, 19 down): the name's 12 at 27 down, health
-- 20 at 40, mana 10 at 61. The pet's (art from 5 down): name 10, health 10 at 2 under, mana 7 at 1 under that.
L.GAME_NAME = 10   -- the game's name size on both (GameFontNormalSmall)
-- The game's frames ours stand in for (in its places: L.cut), by kind, as its art names them; and each one's measures
-- from its frame file, in the game's units: the whole frame (its art is laid on its middle), where its art's span
-- starts in it (ours stands on that span: L.GAME_CUT); each bar's { left, width, y = top, h = height } in it, with the
-- mask the game cuts its fill to its window with ({ atlas, x, y from the bar's top left, w or h where the game sizes
-- it }); its name's box (x, w, y, h, and how it stands in it, v); and its portrait ({ left, top, across, mask, inset:
-- the mask's corners in from the picture's }). As this client sets them: its frame files with its own game's Lua over
-- them (Blizzard_UnitFrame's Camelot files, which this client loads over the Mainline ones and which move the bars,
-- the masks and the names). (Your pet's masks are the party's, as the game's.)
-- (By kind, its measures' name; `atlas`: the art's own name where two share it: your pet's and your target's target's.)
L.GAME_FRAMES = { player = "Player", target = "Target", pet = "TargetofTarget", focus = "Target", targettarget = "ToT" }
function L.Atlas(name)
	local art = L.GAME_ART[name]
	return art and art.atlas or name
end
L.GAME_FRAME = "UI-HUD-UnitFrame-%s-PortraitOn"          -- its frame's art
L.GAME_FILL = "UI-HUD-UnitFrame-%s-PortraitOn-Bar-%s"    -- a bar's fill: Health, or its power's (Mana, Rage...)
L.GAME_ART = {
	-- Your frame: its health in a container at (87, -46) that lifts the bar 3 (a bar 20 tall from -43), its mask 32
	-- tall; mana at (87, -61); the name 116 wide on (149, -37).
	-- (round: the frame stands on whole pixels, its art drawn unsnapped, as its frame file has it; your pet's frame
	-- hangs between pixels, each of its textures snapping itself.)
	Player = { frame = { 232, 100 }, at = { 24, 19 }, round = true, level = "left",
		health = { 87, 124, y = 43, h = 20, mask = { "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health-Mask", -2, 6, h = 32 } },
		power = { 87, 124, y = 61, h = 10, mask = { "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask", -2, 2, w = 128 } },
		name = { x = 91, w = 116, y = 31, h = 12, v = "MIDDLE" },
		portrait = { 24, 19, 60, "UI-HUD-UnitFrame-Player-Portrait-Mask" },
		-- Its glows (Glow.lua): the whole frame's flash on its middle, the portrait's and name's from (17, -14).
		flash = { "UI-HUD-UnitFrame-Player-PortraitOn-InCombat", center = { 0, 0 } },
		status = { "UI-HUD-UnitFrame-Player-PortraitOn-Status", 17, 14 } },
	-- Your target's: its health's container with its foot right at (147, 9 under the middle), 126 wide, lifting the bar 3,
	-- the mask 9 over the container (6 over the bar); mana 134 wide, its top right 4 past the container's foot right
	-- and 1 under; the name 117 wide, 126 left of and 4 under the colored strip's top right at (-82, -26).
	Target = { frame = { 232, 100 }, at = { 21, 19 }, round = true, level = "right", band = true,
		health = { 21, 126, y = 41, h = 20, mask = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Health-Mask", -1, 6 } },
		power = { 17, 134, y = 60, h = 10, mask = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Mana-Mask", -61, 3 } },
		name = { x = 24, w = 117, y = 30, h = 12, v = "MIDDLE" },
		portrait = { 148, 19, 58, "CircleMask", inset = { 0, 1, 1, 0 } },
		flash = { "UI-HUD-UnitFrame-Target-PortraitOn-InCombat", center = { -1, 1 } } },
	-- Your pet's: health 11 tall, its foot left 3 past the portrait's right middle and 5 under; mana 77 wide, 3 left of
	-- and 1 under the health's foot left; the name 2 past the portrait's top right and 1 under, set to its box's foot.
	TargetofTarget = { frame = { 120, 49 }, at = { 5, 5 },
		health = { 45, 70, y = 17.5, h = 11, mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Mask", -28, 3 } },
		power = { 42, 77, y = 29.5, h = 7, mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Mana-Mask", -27, 4 } },
		name = { x = 44, w = 68, y = 6, h = 10, v = "BOTTOM" },
		portrait = { 5, 5, 37, "CircleMask" },
		flash = { "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-InCombat", 0, 0 },
		status = { "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-Status", 0, 0, add = true } },
	-- Your target's target (Camelot's TargetOfTargetMixin over its 120 by 49 frame): its pet's art and masks, health 70
	-- wide and 11 tall, its foot right 5 in from the frame's right middle and 4 under; mana 78 wide, 3 left of and 1 under
	-- the health's foot left; the name 68 by 10, 2 past the portrait's top right and 1 under, on its box's middle. No glows.
	ToT = { atlas = "TargetofTarget", frame = { 120, 49 }, at = { 5, 5 },
		health = { 45, 70, y = 17.5, h = 11, mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Mask", -28, 3 } },
		power = { 42, 78, y = 29.5, h = 7, mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Mana-Mask", -27, 4 } },
		name = { x = 44, w = 68, y = 6, h = 10, v = "MIDDLE" },
		portrait = { 5, 5, 37, "CircleMask" } },
}
-- The game's level circle (PlayerLevelBackgroundCircleTemplate): the face our level badge wears on a frame in the
-- game's art (art `level`), its size, number and place our own (Portrait.lua's BADGE).
-- The target's band behind its name (TargetFrameContentMain's ReputationColor, as Camelot anchors it): its top right
-- `right` in from the frame's right and `top` down, in the unit's selection color, grey when it is tapped by another.
L.GAME_LEVEL = { atlas = "UI-HUD-UnitFrame-SmallCircle" }
L.GAME_BAND = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Type", right = 82, top = 26, tapped = { 0.5, 0.5, 0.5 } }
-- The faction's badge by the portrait (PvpBackgroundIconTemplate, at `scale`): its top's middle `side` in from the
-- frame's end at the portrait and `top` down (Player 22 from its left, Target 24 from its right). Which badge, and
-- whether it shows, the game's own call says (UnitFrameUtil.UpdateUnitPvPIndicator), secret units too.
L.GAME_PVP = { scale = 0.8, top = 65, side = { left = 22, right = 24 } }
L.HOUSE_LIP = 3    -- the housing past the band's top and the last bar's foot, in the game's units
L.GAME_ROWS = {
	main = { band = { 8, 12 }, health = { 21, 20 }, power = { 42, 10 }, druid = { 53, 4 }, art = 60 },
	small = { band = { 0, 10 }, health = { 12, 10 }, power = { 23, 7 }, art = 37 },
}
L.cut = false
function L.Cut(on)
	on = on and true or false
	if L.cut == on then return false end
	L.cut = on
	return true
end

function L.Size(unitKind)
	local def = L.UNITS[unitKind]
	local key = L.LayoutKey(unitKind)
	local layout = L.LAYOUTS[key]
	local cut = L.cut and (L.GAME_CUT_OF[unitKind] or L.GAME_CUT[key])
	if cut then return layout.height * cut, layout.height end
	return layout.width * (def.widthMult or 1), layout.height
end

-- Four cells `gap` apart span `width`: the player's plate, the target's and what lies between them.
function L.FitSquad(width, gap)
	L.LAYOUTS.squad.width = (width - 3 * gap) / 4
end

-- What stands in the foot of a grid cell's health bar, from the bar's own corners: `seats` marks of `mark`
-- from its left, `gap` apart (your own heals, a hair `hair` high under each for the time left), and one debuff
-- of `harm` at its right; all `foot` over the bar's bottom edge and `ends` in from its ends.
L.GRID = { seats = 4, mark = 12, gap = 1, hair = 2, harm = 16, foot = 3, ends = 2 }

-- A party cell as it is made, by its layout: the row's and the column's (its width is the span's or its place's:
-- L.FitSquad, Place.lua) and the healing grid's. And the least and the most the player may make one (Place.lua):
-- a first name and what is missing fit the least, the grid's marks its height.
L.CELL = { squad = { 121, 36 }, grid = { 88, 50 } }
L.CELL_LEAST = { squad = { 70, 28 }, grid = { 64, 42 } }
L.CELL_MOST = { 320, 90 }

-- The party's cells at `width` and `height` (nil: the width as it stands, the height they are made at). A pet's
-- bar is as tall as its owner's health bar, whatever the cell's height.
function L.Cell(width, height)
	local name = L.UNITS.party.layout
	local layout = L.LAYOUTS[name]
	layout.width, layout.height = width or layout.width, height or L.CELL[name][2]
	local room = layout.height - layout.pad.top - layout.pad.bottom - L.SPACING * (#layout.bars - 1)
	local points = 0
	for _, bar in ipairs(layout.bars) do points = points + bar.size end
	L.LAYOUTS.sliver.height = layout.bars[1].size * room / points
end

-- The party's cells are the healing grid's (true) or the row's over your plates.
function L.Party(grid)
	L.UNITS.party.layout = grid and "grid" or "squad"
	L.Cell()
end

-- Room for the panel's edge round a layout's bars (`pad`: a plate's own, Plate:Pad).
function L.Pad(layout, pad)
	return pad or layout.pad or PAD
end

-- The side of the square a layout's portrait set into the frame is: as tall as its bars' room. 0 for a layout with
-- none.
function L.Column(layout, pad)
	if not layout.portrait then return 0 end
	pad = L.Pad(layout, pad)
	return layout.height - pad.top - pad.bottom
end

-- Where a layout's portrait stands, and what it takes from the bars: its box's side; how far in its box starts from
-- the frame's end and down from its top; the width the bars give up (set into the frame); how far the housing stands
-- in from the frame's top and foot; how far in from the frame's end the housing starts; and the ring's radius
-- (round: the bars start on its curve, L.Bars). Round (`ringed`): the circle as tall as the frame, at its very end,
-- the housing shorter, behind it and on its middle (L.RING). All 0 for a layout with none.
function L.Portrait(layout, ringed, pad)
	if not layout.portrait then return 0, 0, 0, 0, 0, 0, 0 end
	pad = L.Pad(layout, pad)
	if ringed then
		local side, ring = layout.height, L.RING
		-- (Cut to the game's art: the housing wraps the name's band and the bars as the game's does, its top and its
		-- foot each HOUSE_LIP past them; the foot is the eighth.)
		local rows = L.cut and L.GAME_ROWS[layout.key]
		if rows then
			local k, last = side / rows.art, 0
			for id, row in pairs(rows) do
				if type(row) == "table" and id ~= "druid" then last = math.max(last, row[1] + row[2]) end
			end
			local top = math.max(0, rows.band[1] - L.HOUSE_LIP) * k
			local foot = math.max(0, rows.art - last - L.HOUSE_LIP) * k
			return side, 0, 0, 0, top, side * ring.house, side / 2, foot
		end
		return side, 0, 0, 0, math.floor(side * ring.inset + 0.5), side * ring.house, side / 2
	end
	local side = L.Column(layout, pad)
	return side, pad.side, pad.top, side + L.COLUMN.seam, 0, 0, 0
end

-- Where a bar from `top` to `bottom` starts beside a ring of radius `r` standing at the frame's end, its top on the
-- frame's: on the ring's edge at the bar's row farthest from the ring's middle, tucked under it. And how far in from
-- that its words keep, past the ring.
function L.OnCurve(r, top, bottom, side)
	local dy = math.max(math.abs(top - r), math.abs(bottom - r))
	local edge = dy < r and r + math.sqrt(r * r - dy * dy) or side
	local left = math.max(side, edge - L.RING.tuck)
	return left, math.max(0, 2 * r + L.RING.clear - left)
end

-- The bars in `present` (by id) share the height in proportion to their `size`.
-- `trim` is taken off the health bar's right end (a pet's bar stands there).
-- `give` (a portrait's room) is taken off every bar's width, at the left end, or at the right end when `mirrored`;
-- `inset` off the top and the bottom of their room (the housing stood in). With `ring` (a round portrait's radius) each bar
-- instead starts on the ring's curve (L.OnCurve), and says how far its words keep in (`clear`).
--   -> { [id] = { left, top, width, height, clear = n } }, from the frame's top left, y downward
function L.Bars(layout, width, present, trim, give, mirrored, inset, ring, pad)
	pad = L.Pad(layout, pad)
	give = give or 0
	local start = mirrored and 0 or give
	local shown, points = {}, 0
	for _, bar in ipairs(layout.bars) do
		if present[bar.id] then
			shown[#shown + 1] = bar
			points = points + bar.size
		end
	end
	inset = inset or 0
	-- (Cut to the game's art: the band and the bars at the game's heights, from where its rows start.)
	local rows = L.cut and L.GAME_ROWS[layout.key] or nil
	local room = layout.height - 2 * inset - pad.top - pad.bottom - L.SPACING * (#shown - 1)
	local perPoint = room / points
	local rects, y = {}, inset + pad.top
	local k = rows and layout.height / rows.art
	if rows then rects.band = { y = rows.band[1] * k, h = rows.band[2] * k, font = L.GAME_NAME * k } end
	for _, bar in ipairs(shown) do
		local row = rows and rows[bar.id]
		if row then y = row[1] * k end
		local height = row and row[2] * k or bar.size * perPoint
		if ring and ring > 0 then
			local into, clear = L.OnCurve(ring, y, y + height, pad.side)
			rects[bar.id] = { mirrored and pad.side or into, y, width - pad.side - into, height, clear = clear }
		else
			rects[bar.id] = { pad.side + start, y, width - pad.side * 2 - give, height, clear = 0 }
		end
		y = y + height + L.SPACING
	end
	if trim and rects.health then rects.health[3] = rects.health[3] - trim end
	-- (The name's band as wide as the health bar under it.)
	if rects.band and rects.health then rects.band.x, rects.band.w = rects.health[1], rects.health[3] end
	return rects
end

-- A mark's size counts twice on purpose: a row starts a little left of center.
local function HalfWidth(row)
	local total = 0
	for _, item in ipairs(row) do
		total = total + item.size * item.size * L.MARK * item.aspect
	end
	return (total + (#row - 1) * L.MARK_SPACING) / 2
end

local MIDDLE = { edge_top = true, edge_bottom = true }

-- Marks on the edges: one alone is centered on its corner (or the middle of an edge), several run in a row from there.
-- `present[id]` = aspect (width/height) of each shown mark; `heights[id]` overrides a height;
-- `stand` sets a mark on the edge, that far into the frame; `lift[id]` raises it.
--   -> { [id] = { centerX, centerY, width, height } }, from the frame's top left, y downward
function L.Marks(layout, width, present, heights, lift)
	local rows = {}
	for _, def in ipairs(layout.marks) do
		local aspect = present[def.id]
		if aspect then
			local size = heights and heights[def.id] and heights[def.id] / L.MARK or def.size
			rows[def.location] = rows[def.location] or {}
			table.insert(rows[def.location], { id = def.id, size = size, position = def.position, aspect = aspect, stand = def.stand })
		end
	end
	local corner = {
		edge_top = { width / 2, 0 }, edge_top_left = { 0, 0 }, edge_top_right = { width, 0 },
		edge_bottom = { width / 2, layout.height }, edge_bottom_left = { 0, layout.height },
		edge_bottom_right = { width, layout.height },
	}
	local out = {}
	for location, row in pairs(rows) do
		table.sort(row, function(a, b) return a.position < b.position end)
		local at = corner[location]
		local x
		for i, item in ipairs(row) do
			local h = L.MARK * item.size
			local w = h * item.aspect
			if i == 1 then
				if #row == 1 or not MIDDLE[location] then
					x = at[1] - w / 2              -- centered on the corner
				else
					x = at[1] - HalfWidth(row)     -- a row on an edge's middle is centered as a whole
				end
			end
			local y = item.stand and at[2] - h / 2 + item.stand or at[2]
			out[item.id] = { x + w / 2, y - (lift and lift[item.id] or 0), w, h }
			x = x + w + L.MARK_SPACING
		end
	end
	return out
end
