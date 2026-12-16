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
L.BAND_INSET = 2       -- a name from the ends of the band the game's art draws for it, in the game's units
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
-- debuff), with nothing round them: `foot` between them and the frame's line, `pad` over them, the first `ends` in
-- from the plate's end. A party member's cell has one row of `cell`. Nothing ever stands past that room.
L.RISER = { size = 24, lines = 2, cell = 24, gap = 2, ends = 8 }
L.RISER.foot = L.RISER.gap
L.RISER.pad = L.RISER.gap

-- How far the icons rise over the edge: `lines` rows of `size` (a plate's by default).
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
-- The most of a look's frame the bars keep clear of: the rim's own two units. A thicker `border` (a mini look's words
-- keep clear of its garland, its leather or its vines) is room for words, not rim: the bars start a pixel inside the
-- rim in every look, the ends as the top and the foot do (Forged's 2 + the gap).
L.EDGE = 2

L.LAYOUTS = {
	-- Your frame (and your target's: L.LAYOUTS.target). Its width is its art's (L.GAME_CUT).
	main = {
		height = 64,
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
			health = { on = "health", font = "value", size = 9 },
			class = { on = "power", font = "value", size = 9 },
			power = { on = "power", font = "value", size = 8 },
			druid = { on = "power", font = "value", size = 8 },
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
	-- A party member: one cell of the square over your plate and your target's, or of a row or column a layout by
	-- role asks for. Its width comes from L.FitSquad.
	squad = {
		width = 150, height = 50,
		pad = { top = 3, side = 3, bottom = 3 },
		portrait = true,
		nameLimit = 10,
		first = true,        -- first name only
		short = true,        -- health says what is missing and no more
		role = true,         -- the role leads the name
		powerLine = true,    -- power is a line in its kind's color, with no text
		signals = true,      -- reach, an enemy on them, your target
		bars = {
			{ id = "health", size = 38 },
			{ id = "power", size = 5 },
		},
		texts = {
			name = { on = "health", font = "name", size = 17 },
			health = { on = "health", font = "value", size = 10 },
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
			health = { on = "health", font = "value", size = 9 },
		},
		marks = {
			{ id = "raidTarget", location = "edge_bottom", position = 3, size = 1 },
			{ id = "voice", location = "edge_bottom", position = 28, size = 0.9 },
			{ id = "masterLooter", location = "edge_bottom_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "edge_bottom_right", position = 5, size = 1 },
		},
	},
	-- A raid member: the healing grid's cell, made for forty. The name and what is missing share the top line; the
	-- health bar's foot is ShyBuffs' (L.RAID.room). Its size is the raid's (L.RaidCell), its name as many letters
	-- as fit beside the number. What leads the name is a tank's or a healer's sign, a main tank's or main assist's
	-- over it. Its marks stand inside it: a neighbour is a seam away.
	raid = {
		width = 98, height = 44,
		pad = { top = 3, side = 3, bottom = 3 },
		nameLimit = 6,
		first = true,
		short = true,
		role = true,
		roles = { TANK = true, HEALER = true },
		powerLine = true,
		signals = true,
		cell = true,         -- one of many: marks for a raid, no combo points, a line round your target
		inside = 2,          -- its marks keep this far in from its edges
		lift = 8,
		smooth = true,
		bars = {
			{ id = "health", size = 36 },
			{ id = "power", size = 3 },
		},
		texts = {
			name = { on = "health", font = "name", size = 13 },
			health = { on = "health", font = "value", size = 9 },
		},
		marks = {
			{ id = "raidTarget", location = "edge_bottom", position = 3, size = 0.8, stand = -7 },
			{ id = "masterLooter", location = "edge_bottom", position = 33, size = 0.6, stand = -7 },
			{ id = "readyCheck", location = "center", position = 5, size = 1.2 },
		},
	},
	-- A raid member's pet: a low cell with its name and its health.
	raidpet = {
		width = 98, height = 20,
		pad = { top = 3, side = 3, bottom = 3 },
		nameLimit = 6,
		first = true,
		short = true,
		signals = true,
		cell = true,
		inside = 2,
		smooth = true,
		bars = {
			{ id = "health", size = 14 },
		},
		texts = {
			name = { on = "health", font = "name", size = 11 },
			health = { on = "health", font = "value", size = 8 },
		},
		marks = {},
	},
	-- A party member's pet: a bar at the end of its owner's cell.
	sliver = { width = 9, height = 24, gap = 1 },
	-- Your pet and your target's target. Its width is its art's (L.GAME_CUT).
	small = {
		height = 41,
		portrait = true,
		nameLimit = 12,
		bars = {
			{ id = "health", size = 20 },
			{ id = "power", size = 11 },
		},
		texts = {
			name = { on = "health", font = "name", size = 15 },
			health = { on = "health", font = "value", size = 8 },
			power = { on = "power", font = "value", size = 7 },
		},
		marks = {},
	},
}
-- Your target's and your focus's: your frame's, at their art's height (L.MainHeight).
L.LAYOUTS.target = setmetatable({}, { __index = L.LAYOUTS.main })

for key, layout in pairs(L.LAYOUTS) do layout.key = key end   -- (each knows its own name: L.GAME_ROWS)

-- A portrait at one end of the frame, `seam` from the bars: set into the frame, a square as tall as the bars' room;
-- or like the game's, a circle as tall as the frame at its very end, as the game's frames of old stood theirs.
L.COLUMN = { seam = 2 }
-- The round portrait's dial (Media\PortraitFace, PortraitRing), one file a piece for every size, each measure a
-- share of the circle: the room past it all round for its shadow, a dark line's half width, the steel's width
-- between the lines' middles. Its picture reaches the middle of the ring's inner line. As thin as a look's fine ring
-- (UI.LookRing's `fine`), which lies over it: the circle's border as thin as the frame's beside it.
-- Like the game's frames of old, the housing is shorter than the circle and runs in behind it, on the circle's
-- middle: its top and its foot each `inset` of the circle in from the frame's (the old frames' bars stood 70% as tall
-- as their portrait), its end at the circle's middle (`house`). Each bar
-- starts where the ring reaches farthest across its rows, `tuck` under it. The ring barely laps its end, so the
-- thinnest sliver of health still shows. A bar's words keep `clear` past the ring.
L.RING = { pad = 0.08, half = 0.008, band = 0.045,
	inset = 0.15, house = 0.5, tuck = 1, clear = 2, media = "Interface\\AddOns\\ShyFrames\\Media\\" }

-- The radii of the dial's lines round a circle `across`: the picture's edge (the inner line's middle) and the
-- ring's outer edge (the circle's).
function L.Ring(across)
	return across * (0.5 - L.RING.half - L.RING.band), across / 2
end
-- Which setting (Portrait.lua) a kind's column follows.
L.PORTRAITS = { player = "pair", target = "pair", pet = "small", focus = "small", targettarget = "small", party = "party" }

-- How tall your frame is (T.db.height): as the console was cut for, or as tall as the game's own art. Every frame
-- shaped as the game's takes the same share of the game's size, so they keep its proportions in every layout and look.
-- The console plans round whichever (T:Sizes); set out of combat only (Place.Apply).
L.HEIGHTS = { compact = 51, game = 64 }

function L.MainHeight(pick)
	local k = (L.HEIGHTS[pick] or L.HEIGHTS.game) / L.GAME_ART[L.GAME_SHAPES.main].box[4]
	for key, name in pairs(L.GAME_SHAPES) do L.LAYOUTS[key].height = L.GAME_ART[name].box[4] * k end
end

-- Which layout a kind uses, whether its picture stands at its right end (`mirrored`), and its scale against the others
-- (`scale`). Your target's target is as small as your pet's, its picture at the right as your target's (the game's art
-- turned: L.GameArt); your focus is your target's frame at the game's focus size (SMALL_FOCUS_SCALE, its frame not
-- made larger in Edit Mode).
L.UNITS = {
	player = { layout = "main" },
	target = { layout = "target", mirrored = true },
	party = { layout = "squad" },
	targettarget = { layout = "small", mirrored = true },
	pet = { layout = "small" },
	focus = { layout = "target", mirrored = true, scale = 0.75 },
	partypet = { layout = "sliver" },
	raid = { layout = "raid" },
	raidpet = { layout = "raidpet" },
}

function L.LayoutKey(unitKind)
	return L.UNITS[unitKind].layout
end
function L.Of(unitKind)
	return L.LAYOUTS[L.UNITS[unitKind].layout]
end
function L.Mirrored(unitKind)
	return L.UNITS[unitKind].mirrored == true
end
function L.Scale(unitKind)
	return L.UNITS[unitKind].scale or 1
end

-- Your pet's mood past its frame's end, as the game's happiness: in a ring `ring` across (the core's dial drawn for it,
-- no taller than the pet's two bars together, 18 of the game's units), `gap` past the housing, on the middle of the
-- two bars.
L.MOOD_OUT = { ring = 18, gap = 1 }
L.MOOD_IN = 16    -- ... and leading its name (a little over the name's 15)
L.GAME_NAME = 10   -- the game's name size on both (GameFontNormalSmall)
-- Every frame of yours is shaped as the game's, in every look and layout, so a change of look moves nothing: its box is
-- where the game's art draws its border, and each look draws its frame inside it (the game's art too).
-- The game's frames ours are shaped as, by kind, as its art names them; and each one's measures from its frame file,
-- in the game's units: the whole frame (its art is laid on its middle); `box`, where its art's border is drawn in it
-- ({ left, top, width, height }: its outer edge, read off the art where it is solid, the faint shadow past it aside),
-- which is our frame's box; each bar's { left, width, y = top, h = height } in it, with the mask the game cuts its fill
-- to its window with ({ atlas, x, y from the bar's top left, w or h where the game sizes it }) and `show`, how far in
-- from the bar's own edges the window its art leaves of it stands ({ left, top, right, bottom }, read off the art:
-- the bar's words keep to it); its name's box (x, w, y, h, and how it stands in it, v) and `plaque`, the band its art
-- draws for the name (read off the art: the name stands on its middle); and its portrait ({ left, top, across, mask,
-- inset: the mask's corners in from the picture's }). As this client sets them: its frame files with its own game's
-- Lua over them (Blizzard_UnitFrame's Camelot files, which this client loads over the Mainline ones and which move
-- the bars, the masks and the names).
-- (Your pet's masks are the party's, as the game's.)
-- (By kind, its measures' name; `atlas`: the art's own name where two share it: your pet's and your target's target's.)
L.GAME_FRAMES = { player = "Player", target = "Target", pet = "TargetofTarget", focus = "Target", targettarget = "ToT" }
function L.Atlas(name)
	local art = L.GAME_ART[name]
	return art and art.atlas or name
end

-- An atlas's own width, height and file, nil where the game has no such atlas. The game hands out a new table for
-- every read, so each is read once: the frames know a few dozen.
local sizes, sized = {}, 0
local SIZES = 200   -- the most kept
function L.AtlasSize(atlas)
	local size = sizes[atlas]
	if size == nil then
		local info = C_Texture.GetAtlasInfo(atlas)
		size = info and { info.width, info.height, info.file or info.filename } or false
		if sized >= SIZES then
			wipe(sizes)
			sized = 0
		end
		sizes[atlas], sized = size, sized + 1
	end
	if not size then return nil end
	return size[1], size[2], size[3]
end
if Shy.Memory then
	Shy.Memory.Cache("frames: atlas sizes", function()
		wipe(sizes)
		sized = 0
	end, function() return sized end)
end
L.GAME_FRAME = "UI-HUD-UnitFrame-%s-PortraitOn"          -- its frame's art
L.GAME_FILL = "UI-HUD-UnitFrame-%s-PortraitOn-Bar-%s"    -- a bar's fill: Health, or its power's (Mana, Rage...)
L.GAME_ART = {
	-- Your frame: its health in a container at (87, -46) that lifts the bar 3 (a bar 20 tall from -43), its mask 32
	-- tall; mana at (87, -61); the name 116 wide on (149, -37).
	-- (round: the frame stands on whole pixels, its art drawn unsnapped, as its frame file has it; your pet's frame
	-- hangs between pixels, each of its textures snapping itself.)
	Player = { frame = { 232, 100 }, box = { 22, 17.5, 189, 64 }, round = true, level = "left",
		health = { 87, 124, y = 43, h = 20, show = { 2, 3.5, 2, 4 },
			mask = { "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health-Mask", -2, 6, h = 32 } },
		power = { 87, 124, y = 61, h = 10, show = { 2, 2, 2, 0.5 },
			mask = { "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask", -2, 2, w = 128 } },
		name = { x = 91, w = 116, y = 31, h = 12, v = "MIDDLE" }, plaque = { x = 89, w = 120, y = 29.5, h = 14 },
		portrait = { 24, 19, 60, "UI-HUD-UnitFrame-Player-Portrait-Mask" },
		-- Its glows (Glow.lua): the whole frame's flash on its middle, the portrait's and name's from (17, -14).
		flash = { "UI-HUD-UnitFrame-Player-PortraitOn-InCombat", center = { 0, 0 } },
		status = { "UI-HUD-UnitFrame-Player-PortraitOn-Status", 17, 14 } },
	-- Your target's: its health's container with its foot right at (147, 9 under the middle), 126 wide, lifting the bar 3,
	-- the mask 9 over the container (6 over the bar); mana 134 wide, its top right 4 past the container's foot right
	-- and 1 under; the name 117 wide, 126 left of and 4 under the colored strip's top right at (-82, -26).
	Target = { frame = { 232, 100 }, box = { 21, 18.5, 186, 60 }, round = true, level = "right", band = true,
		health = { 21, 126, y = 41, h = 20, show = { 3, 4, 3, 3 },
			mask = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Health-Mask", -1, 6 } },
		power = { 17, 134, y = 60, h = 10, show = { 7, 1, 7, 1 },
			mask = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Mana-Mask", -61, 3 } },
		name = { x = 24, w = 117, y = 30, h = 12, v = "MIDDLE" }, plaque = { x = 24, w = 120, y = 28, h = 14 },
		portrait = { 148, 19, 58, "CircleMask", inset = { 0, 1, 1, 0 } },
		flash = { "UI-HUD-UnitFrame-Target-PortraitOn-InCombat", center = { -1, 1 } } },
	-- Your pet's: health 11 tall, its foot left 3 past the portrait's right middle and 5 under; mana 77 wide, 3 left of
	-- and 1 under the health's foot left; the name 2 past the portrait's top right and 1 under, set to its box's foot.
	TargetofTarget = { frame = { 120, 49 }, box = { 4, 3, 112, 41 },
		health = { 45, 70, y = 17.5, h = 11, show = { 1, 1.5, 1, 1 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Mask", -28, 3 } },
		power = { 42, 77, y = 29.5, h = 7, show = { 4, 1.5, 5, 0.5 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Mana-Mask", -27, 4 } },
		name = { x = 44, w = 68, y = 6, h = 10, v = "BOTTOM" }, plaque = { x = 46, w = 68, y = 7, h = 9 },
		portrait = { 5, 5, 37, "CircleMask" },
		flash = { "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-InCombat", 0, 0 },
		status = { "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-Status", 0, 0, add = true } },
	-- Your target's target (Camelot's TargetOfTargetMixin over its 120 by 49 frame): its pet's art and masks, health 70
	-- wide and 11 tall, its foot right 5 in from the frame's right middle and 4 under; mana 78 wide, 3 left of and 1 under
	-- the health's foot left; the name 68 by 10, 2 past the portrait's top right and 1 under, on its box's middle. No glows.
	-- (Turned left for right, its bars are cut by plain rectangles: Plate:MaskBar. `window`: where each mask is solid
	-- in its file, read off its art ({ left, right, top, bottom }); the health's sits 5 left of the file's middle.)
	ToT = { atlas = "TargetofTarget", frame = { 120, 49 }, box = { 4, 3, 112, 41 },
		health = { 45, 70, y = 17.5, h = 11, show = { 1, 1.5, 1, 1 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Mask", -28, 3, window = { 26, 97, 4, 13 } } },
		power = { 42, 78, y = 29.5, h = 7, show = { 4, 1.5, 6, 0.5 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Mana-Mask", -27, 4, window = { 29, 99, 4, 11 } } },
		name = { x = 44, w = 68, y = 6, h = 10, v = "MIDDLE" }, plaque = { x = 46, w = 68, y = 7, h = 9 },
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
-- Each layout's art (its box: GAME_CUT, across over tall; the heights, L.MainHeight).
L.GAME_SHAPES = { main = "Player", target = "Target", small = "TargetofTarget" }
L.GAME_CUT = {}
for key, name in pairs(L.GAME_SHAPES) do L.GAME_CUT[key] = L.GAME_ART[name].box[3] / L.GAME_ART[name].box[4] end
for _, art in pairs(L.GAME_ART) do art.at = { art.box[1], art.box[2] } end   -- (every measure inside is from its corner)
-- How far a game frame's health bar ends over its box's foot, in its units. Your frame and your target's side by side
-- stand so these meet (Place.lua's Level).
function L.GameSink(name)
	local art = L.GAME_ART[name]
	return art.box[2] + art.box[4] - (art.health.y + art.health.h)
end
-- In every look, a frame's name and bars stand where the game's do: { from the box's top, height }, in the game's
-- units, its box `art` tall. Your frame: the name's 12 at 27 down its frame, health 20 at 40, mana 10 at 61. Your pet's:
-- name 10 at 5 down, health 10 at 17, mana 7 at 28. Your target's: yours, each as far from its foot as yours, less what
-- it stands higher (L.GameSink), so the two frames' bars meet.
L.GAME_ROWS = {
	main = { band = { 9.5, 12 }, health = { 22.5, 20 }, power = { 43.5, 10 }, druid = { 54.5, 4 }, art = 64 },
	small = { band = { 2, 10 }, health = { 14, 10 }, power = { 25, 7 }, art = 41 },
}
do
	local main, target = L.GAME_ART.Player.box, L.GAME_ART.Target.box
	local shift = target[4] - main[4] + L.GameSink("Player") - L.GameSink("Target")
	local rows = { art = target[4] }
	for id, row in pairs(L.GAME_ROWS.main) do
		if type(row) == "table" then rows[id] = { row[1] + shift, row[2] } end
	end
	L.GAME_ROWS.target = rows
end
L.MainHeight("game")

-- The game's art a kind wears (L.GAME_ART), turned left for right where its picture stands at the other end of ours
-- (your target's target: the game's at its left, yours at its right). Every measure is then taken from the frame's
-- other side, with `flip` set: its textures and masks are drawn turned too. nil for a kind the game has no art for.
local turned = {}
function L.GameArt(unitKind)
	local name = L.GAME_FRAMES[unitKind]
	local art = name and L.GAME_ART[name]
	if not art then return nil end
	local p = art.portrait
	if (p[1] + p[3] / 2 > art.frame[1] / 2) == L.Mirrored(unitKind) then return art end
	if turned[unitKind] then return turned[unitKind] end
	local W, box = art.frame[1], art.box
	local function Bar(b)
		local s = b and b.show
		return b and { W - b[1] - b[2], b[2], y = b.y, h = b.h, mask = b.mask, show = s and { s[3], s[2], s[1], s[4] } }
	end
	local n, inset, q = art.name, p.inset, art.plaque
	local out = { atlas = art.atlas, frame = art.frame, round = art.round, band = art.band, flip = true,
		box = { W - box[1] - box[3], box[2], box[3], box[4] }, at = { W - box[1] - box[3], box[2] },
		level = art.level == "left" and "right" or art.level == "right" and "left" or nil,
		health = Bar(art.health), power = Bar(art.power),
		name = { x = W - n.x - n.w, w = n.w, y = n.y, h = n.h, v = n.v },
		plaque = q and { x = W - q.x - q.w, w = q.w, y = q.y, h = q.h },
		portrait = { W - p[1] - p[3], p[2], p[3], p[4], inset = inset and { inset[3], inset[2], inset[1], inset[4] } },
		flash = art.flash, status = art.status }
	turned[unitKind] = out
	return out
end

-- A kind's box in its own units: as the game's art for a kind shaped as the game's, else its layout's.
function L.Size(unitKind)
	local key = L.UNITS[unitKind].layout
	local layout, cut = L.LAYOUTS[key], L.GAME_CUT[key]
	if cut then return layout.height * cut, layout.height end
	return layout.width, layout.height
end

-- A row's `cells` (four unless said) `gap` apart span `width`. Never narrower than a cell is made (L.CELL): a first
-- name and what is missing fit beside the portrait. Where the span is narrower, the row reaches past it.
function L.FitSquad(width, gap, cells)
	cells = cells or 4
	L.LAYOUTS.squad.width = math.max(L.CELL.squad[1], (width - (cells - 1) * gap) / cells)
end

-- The party's "grid" shape: this many across, one more with you among them.
L.SQUARE = 2

-- What stands in the foot of a grid cell's health bar, from the bar's own corners: `seats` marks of `mark`
-- from its left, `gap` apart (your own heals, a hair `hair` high under each for the time left), and one debuff
-- of `harm` at its right; all `foot` over the bar's bottom edge and `ends` in from its ends.
L.GRID = { seats = 4, mark = 12, gap = 1, hair = 2, harm = 16, foot = 3, ends = 2 }

-- A party cell as it is made, by its layout: the row's and the column's (its width is the span's or its place's:
-- L.FitSquad, Place.lua) and the healing grid's. And the least and the most the player may make one (Place.lua):
-- a first name and what is missing fit the least, the grid's marks its height.
L.CELL = { squad = { 150, 50 }, grid = { 88, 50 } }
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

-- The raid (Raid.lua). A cell as the game's own default layout makes its raid frames (`cell`), the least and the
-- most one may be (the game's own most), a group's five, the groups there are and the seam between two cells. A
-- pet's cell is `pet` of its owner's height. What ShyBuffs marks in the foot of a cell's health bar (`room`: as
-- L.GRID, a seat fewer and a little smaller). `letter`, `words`: about how wide a letter of a name is, and what
-- the rest of the top line takes, for how many letters fit. `tall`: a cell this tall has the name's full size.
L.RAID = { cell = { 98, 44 }, least = { 56, 26 }, most = { 144, 72 }, group = 5, groups = 8, seam = 2, pet = 0.5,
	room = { seats = 3, mark = 11, gap = 1, hair = 2, harm = 14, foot = 2, ends = 2 },
	letter = 6, words = 46, tall = 38, low = 30 }

-- The raid's cells at `width` and `height`: their name's size and how many of its letters fit, how far the top
-- line stands over the bar's middle, and their pets' cells with them. `stamp` says they were made anew: a plate
-- letters itself again by it (Plate:Arrange).
function L.RaidCell(width, height)
	local R, cell, pet = L.RAID, L.LAYOUTS.raid, L.LAYOUTS.raidpet
	if cell.width == width and cell.height == height then return end
	cell.width, cell.height = width, height
	local name = height >= R.tall and 13 or height >= R.low and 12 or 11
	cell.texts.name.size, cell.texts.health.size = name, name >= 13 and 9 or 8
	cell.nameLimit = math.max(3, math.min(12, math.floor((width - R.words) / R.letter)))
	local bar = height - cell.pad.top - cell.pad.bottom
	cell.lift = math.floor(math.max(0, math.min(9, (bar - name) / 2 - 3)))
	cell.stamp = (cell.stamp or 0) + 1
	pet.width, pet.height = width, math.max(16, math.floor(height * R.pet + 0.5))
	pet.nameLimit = cell.nameLimit + 2
	pet.stamp = cell.stamp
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
		-- (Shaped as the game's: the housing wraps the name's band and the bars as the game's does, its top and its
		-- foot each HOUSE_LIP past them; the foot is the eighth.)
		local rows = L.GAME_ROWS[layout.key]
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
-- frame's: on the ring's edge at the bar's row nearest the ring's middle, where the ring reaches farthest, tucked
-- under it. And how far in from that its words keep, past the ring.
function L.OnCurve(r, top, bottom, side)
	local dy = (top <= r and bottom >= r) and 0 or math.min(math.abs(top - r), math.abs(bottom - r))
	local edge = dy < r and r + math.sqrt(r * r - dy * dy) or side
	local left = math.max(side, edge - L.RING.tuck)
	return left, math.max(0, 2 * r + L.RING.clear - left)
end

-- The bars in `present` (by id) share the height in proportion to their `size`.
-- `trim` is taken off the health bar's right end (a pet's bar stands there).
-- `give` (a portrait's room) is taken off every bar's width, at the left end, or at the right end when `mirrored`;
-- `inset` off the top and the bottom of their room (the housing stood in). With `ring` (a round portrait's radius) each bar
-- instead starts on the ring's curve (L.OnCurve), and says how far its words keep in (`clear`).
-- `into`: the answer last given for this layout, written over (nothing is made for a frame only sized again).
--   -> { [id] = { left, top, width, height, clear = n } }, from the frame's top left, y downward
function L.Bars(layout, width, present, trim, give, mirrored, inset, ring, pad, into)
	pad = L.Pad(layout, pad)
	give = give or 0
	local start = mirrored and 0 or give
	local shown, points = 0, 0
	for _, bar in ipairs(layout.bars) do
		if present[bar.id] then shown, points = shown + 1, points + bar.size end
	end
	inset = inset or 0
	-- (Shaped as the game's: the band and the bars at the game's heights, from where its rows start.)
	local rows = L.GAME_ROWS[layout.key]
	local room = layout.height - 2 * inset - pad.top - pad.bottom - L.SPACING * (shown - 1)
	local perPoint = room / points
	local rects, y = into or {}, inset + pad.top
	local k = rows and layout.height / rows.art
	local band = rows and (rects.band or {}) or nil
	rects.band = band
	if band then
		band.y, band.h, band.font, band.v, band.inset = rows.band[1] * k, rows.band[2] * k, L.GAME_NAME * k, nil, nil
	end
	for _, bar in ipairs(layout.bars) do
		local id = bar.id
		if present[id] then
			local row = rows and rows[id]
			if row then y = row[1] * k end
			local height = row and row[2] * k or bar.size * perPoint
			local rect = rects[id] or {}
			rects[id] = rect
			rect.show = nil   -- (only the game's art leaves less of a bar than its rect: Plate:Arrange)
			if ring and ring > 0 then
				local left, clear = L.OnCurve(ring, y, y + height, pad.side)
				rect[1], rect[2], rect[3], rect[4], rect.clear = mirrored and pad.side or left, y, width - pad.side - left, height, clear
			else
				rect[1], rect[2], rect[3], rect[4], rect.clear = pad.side + start, y, width - pad.side * 2 - give, height, 0
			end
			y = y + height + L.SPACING
		else
			rects[id] = nil
		end
	end
	if trim and rects.health then rects.health[3] = rects.health[3] - trim end
	-- (The name's band as wide as the health bar under it.)
	if band and rects.health then band.x, band.w = rects.health[1], rects.health[3] end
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

local MIDDLE = { edge_top = true, edge_bottom = true, center = true }
-- Each place's corner as shares of the frame's width and height.
local CORNER_AT = {
	edge_top = { 0.5, 0 }, edge_top_left = { 0, 0 }, edge_top_right = { 1, 0 },
	edge_bottom = { 0.5, 1 }, edge_bottom_left = { 0, 1 }, edge_bottom_right = { 1, 1 },
	center = { 0.5, 0.5 },
}
local function ByPosition(a, b) return a.position < b.position end
-- What L.Marks works with, kept from one call to the next: a frame's marks are laid every time it is laid whole.
local marking = { rows = {}, items = {}, spots = {}, out = {} }

-- Marks on the edges: one alone is centered on its corner (or the middle of an edge), several run in a row from there.
-- `present[id]` = aspect (width/height) of each shown mark; `heights[id]` overrides a height;
-- `stand` sets a mark on the edge, that far into the frame; `lift[id]` raises it.
--   -> { [id] = { centerX, centerY, width, height } }, from the frame's top left, y downward. The same tables come
--   back filled anew at the next call: read them before.
function L.Marks(layout, width, present, heights, lift)
	local rows, items, spots, out = marking.rows, marking.items, marking.spots, marking.out
	for _, row in pairs(rows) do
		for i = #row, 1, -1 do row[i] = nil end
	end
	for id in pairs(out) do out[id] = nil end
	for _, def in ipairs(layout.marks) do
		local aspect = present[def.id]
		if aspect then
			local size = heights and heights[def.id] and heights[def.id] / L.MARK or def.size
			local row = rows[def.location]
			if not row then
				row = {}
				rows[def.location] = row
			end
			local item = items[def.id]
			if not item then
				item = {}
				items[def.id] = item
			end
			item.id, item.size, item.position, item.aspect, item.stand = def.id, size, def.position, aspect, def.stand
			row[#row + 1] = item
		end
	end
	-- (A cell among many keeps its marks inside it, `inside` from its edges: each row moved in whole.)
	local inside = layout.inside
	for location, row in pairs(rows) do
		if #row > 1 then table.sort(row, ByPosition) end
		local share = CORNER_AT[location]
		local atX, atY = width * share[1], layout.height * share[2]
		local x
		local left, right
		for i, item in ipairs(row) do
			local h = L.MARK * item.size
			local w = h * item.aspect
			if i == 1 then
				if #row == 1 or not MIDDLE[location] then
					x = atX - w / 2              -- centered on the corner
				else
					x = atX - HalfWidth(row)     -- a row on an edge's middle is centered as a whole
				end
				left = x
			end
			local y = item.stand and atY - h / 2 + item.stand or atY
			local spot = spots[item.id]
			if not spot then
				spot = {}
				spots[item.id] = spot
			end
			spot[1], spot[2], spot[3], spot[4], spot.ring = x + w / 2, y - (lift and lift[item.id] or 0), w, h, nil
			out[item.id] = spot
			right = x + w
			x = x + w + L.MARK_SPACING
		end
		if inside and left then
			local dx = 0
			if left < inside then dx = inside - left elseif right > width - inside then dx = width - inside - right end
			for _, item in ipairs(row) do
				local spot = out[item.id]
				spot[1] = spot[1] + dx
				spot[2] = math.max(spot[4] / 2 + inside, math.min(layout.height - spot[4] / 2 - inside, spot[2]))
			end
		end
	end
	return out
end
