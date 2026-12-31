-- Frame layouts as data, and the math that turns them into rectangles. Touches no frame.
-- A riser is a housing on a plate's top edge. L.COMBO is plate-wide for combo points. L.RISER is as wide as the
-- buff and debuff icons ShyBuffs puts there.

local ADDON, ns = ...

local L = {}
ns.Layout = L

local MEDIA = "Interface\\AddOns\\ShyFrames\\Media\\"

L.NAME_FONT = MEDIA .. "BigNoodleTitling-Oblique.ttf"

L.SPACING = 1          -- between bars
L.TEXT_INSET = 4       -- a text from the end of its bar
L.BAND_INSET = 2       -- a name from the ends of its art band, in game units
L.TEXT_SPACING = 3     -- between a left text and the right text
L.SECRET_TEXT = 12     -- a secret text gets a font whose size is its room divided by this: about 24 letters fit
L.MARK = 15            -- a mark's base size, before each mark's multiplier
L.MARK_SPACING = 3     -- between marks in a row

-- Nine slices with no bottom margin: a riser is open at the foot.
L.RISER_FILL, L.RISER_EDGE = MEDIA .. "RiserFill", MEDIA .. "RiserEdge"
L.RISER_SLICE = 8

-- The blade textures are drawn for 44.8 x 8, which these numbers give on a 248 wide plate.
L.COMBO = { count = 5, rise = 13, inset = 5, top = 3, height = 8, gap = 3.5, glow = 6 }
L.BLADE, L.BLADE_WELL, L.BLADE_GLOW = MEDIA .. "Blade", MEDIA .. "BladeWell", MEDIA .. "BladeGlow"

-- Icons on a plate's top edge. `size` square, `gap` apart, at most `lines` rows (a raid boss has many debuffs).
-- `foot` sits between them and the frame's line, `pad` over them. The first is `ends` in from the plate's end.
-- A party cell has one row of `cell`. Nothing goes past that room.
L.RISER = { size = 24, lines = 2, cell = 24, gap = 2, ends = 8 }
L.RISER.foot = L.RISER.gap
L.RISER.pad = L.RISER.gap

-- How far the icons rise over the edge. `size` and `lines` default to a plate's.
function L.Rise(size, lines)
	local riser = L.RISER
	size, lines = size or riser.size, lines or riser.lines
	return lines * size + (lines - 1) * riser.gap + riser.pad + riser.foot
end

-- True for a class that builds combo points. Your target's icons then sit on the combo points' housing.
function L.Stacked(class)
	return class == "ROGUE" or class == "DRUID"
end

-- Height above a plate's top edge. That's the combo points, plus the icons when they sit on top (L.Stacked).
function L.Overhang(icons, class)
	local combo = L.COMBO.rise
	if not icons then return combo end
	if L.Stacked(class) then return combo + L.Rise() end
	return math.max(combo, L.Rise())
end

-- Fallback room for the panel's edge round the bars. Plate:Pad gives the real one from the look's border and L.GAP.
local PAD = { top = 3, side = 3, bottom = 3 }
L.GAP = 1
-- The most of a look's frame the bars keep clear of: the rim's two units. A thicker `border` is room for text, not
-- rim. So the bars start a pixel inside the rim on every side, in every look.
L.EDGE = 2

L.LAYOUTS = {
	-- Your frame, and your target's (L.LAYOUTS.target). Its width comes from its art (L.GAME_CUT).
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
		-- Marks on the frame's edges. `position` orders marks that share a location.
		marks = {
			{ id = "raidTarget", location = "edge_top_right", position = 3, size = 1.3, stand = 1 },
			{ id = "leader", location = "edge_top_left", position = 29, size = 0.75 },
			{ id = "masterLooter", location = "edge_top_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "edge_bottom_right", position = 5, size = 1 },
			{ id = "voice", location = "edge_top_right", position = 28, size = 1 },
		},
	},
	-- A party member's cell. Its width comes from L.FitSquad.
	squad = {
		width = 150, height = 50,
		pad = { top = 3, side = 3, bottom = 3 },
		portrait = true,
		first = true,        -- names are fitted to the width, in the same form in every cell of the group (P.Agree)
		inset = 0.1,         -- instead of L.RING.inset: the bar is high enough for a first name over a surname
		folds = { 106, 23 }, -- a health bar narrower and at least as tall as this has its number on a second line
		short = true,        -- health shows only what's missing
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
		-- Buffs and debuffs sit on the top edge, so marks keep to the bottom.
		marks = {
			{ id = "raidTarget", location = "edge_bottom", position = 3, size = 1 },
			{ id = "voice", location = "edge_bottom", position = 28, size = 0.9 },
			{ id = "masterLooter", location = "edge_bottom_left", position = 33, size = 0.75 },
			{ id = "readyCheck", location = "edge_bottom_right", position = 5, size = 1 },
		},
	},
	-- A cell of the healing grid. ShyBuffs uses the health bar's foot (L.GRID).
	grid = {
		width = 88, height = 50,
		pad = { top = 3, side = 3, bottom = 3 },
		first = true,
		short = true,
		role = true,
		roles = {},          -- no role icons. The tank sits in the first seat and the name needs the room
		powerLine = true,
		signals = true,
		lift = 10,           -- texts sit this far above the health bar's middle
		smooth = true,       -- health animates to its new value, so you see a hit land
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
	-- A raid member: the healing grid's cell, sized for forty. ShyBuffs uses the health bar's foot (L.RAID.room).
	-- L.RaidCell sets its size and where the texts are. A tank or healer sign has a fixed place, so every name starts at
	-- the same one. Main tank or main assist wins over it. Marks stay inside the cell because a neighbour is a seam away.
	raid = {
		width = 98, height = 44,
		pad = { top = 3, side = 3, bottom = 3 },
		first = "cell",      -- the first name alone, fitted to the width (Plate:FitCell)
		short = true,
		role = true,
		roles = { TANK = true, HEALER = true },
		powerLine = true,
		signals = true,
		cell = true,         -- one of many: raid marks, no combo points, an outline on your target
		inside = 2,          -- marks keep this far in from the edges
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
			-- At the right end, where a name never reaches. L.RaidCell sets its size and `line`.
			{ id = "readyCheck", location = "edge_right", position = 5, size = 1.2 },
		},
	},
	raidpet = {
		width = 98, height = 20,
		pad = { top = 3, side = 3, bottom = 3 },
		first = "cell",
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
	-- Your pet and your target's target. Width comes from the art (L.GAME_CUT).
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
-- Your target and focus use your frame's layout, at their art's height (L.MainHeight).
L.LAYOUTS.target = setmetatable({}, { __index = L.LAYOUTS.main })

for key, layout in pairs(L.LAYOUTS) do layout.key = key end   -- L.GAME_ROWS looks a layout up by key

-- A portrait at one end, `seam` from the bars. Either a square set into the frame, as tall as the bars' room, or a
-- circle as tall as the frame at its very end, like the game's old frames.
L.COLUMN = { seam = 2 }
-- The round portrait's dial (Media\PortraitFace, PortraitRing), one file for every size. Each measure is a share of
-- the circle. `pad` is the shadow room round it, `half` a dark line's half width, `band` the steel between the lines'
-- middles. The picture reaches the middle of the inner line. It's as thin as a look's fine ring (UI.LookRing's
-- `fine`), which lies over it.
-- As on the game's old frames, the housing is shorter than the circle and runs in behind it. Its top and foot sit
-- `inset` of the circle in from the frame's (the old bars were 70% as tall as the portrait). It ends at the circle's
-- middle (`house`). Each bar starts where the ring reaches farthest across its rows, `tuck` under it. The ring barely
-- laps the bar's end so the thinnest sliver of health still shows. Bar text keeps `clear` past the ring.
L.RING = { pad = 0.08, half = 0.008, band = 0.045,
	inset = 0.15, house = 0.5, tuck = 1, clear = 2, media = "Interface\\AddOns\\ShyFrames\\Media\\" }

-- The dial's radii for a circle `across` wide. Returns the picture's edge (the inner line's middle) and the ring's
-- outer edge.
function L.Ring(across)
	return across * (0.5 - L.RING.half - L.RING.band), across / 2
end
-- Which Portrait.lua setting each kind's portrait follows.
L.PORTRAITS = { player = "pair", target = "pair", pet = "small", focus = "small", targettarget = "small", party = "party",
	boss = "pair" }

-- Your frame's height (T.db.height): compact, as the console was cut for, or the game's art height. Every frame shaped
-- as the game's scales by the same share, so they keep its proportions. The console plans round either (T:Sizes).
-- Set out of combat only (Place.Apply).
L.HEIGHTS = { compact = 51, game = 64 }

function L.MainHeight(pick)
	if L.Styled then L.Styled() end   -- the unit frame style first: it may set the art these heights come from
	local k = (L.HEIGHTS[pick] or L.HEIGHTS.game) / L.GAME_ART[L.GAME_SHAPES.main].box[4]
	for key, name in pairs(L.GAME_SHAPES) do L.LAYOUTS[key].height = L.GAME_ART[name].box[4] * k end
end

-- Which layout a kind uses, whether its portrait sits at the right end (`mirrored`), and its relative `scale`. Your
-- focus is your target's frame at the game's focus size (SMALL_FOCUS_SCALE). That assumes Edit Mode didn't enlarge it.
L.UNITS = {
	player = { layout = "main" },
	target = { layout = "target", mirrored = true },
	party = { layout = "squad" },
	targettarget = { layout = "small", mirrored = true },
	pet = { layout = "small" },
	focus = { layout = "target", mirrored = true, scale = 0.75 },
	boss = { layout = "target", mirrored = true, scale = 0.9 },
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

-- Your pet's mood past its frame's end, like the game's happiness icon. It's a ring `ring` across, drawn with the
-- core's dial, no taller than the pet's two bars (18 game units). It sits `gap` past the housing and a `line` more,
-- centered on the bars. Its room is rounded up to whole pixels, less `slack` of a pixel for float error.
L.MOOD_OUT = { ring = 18, gap = 1, line = 0.41, slack = 0.01 }
L.MOOD_IN = 16    -- the mood leading its name instead (a little over the name's 15)
-- Hawks and totems (Totems.lua), each a round icon in the game's totem ring. `ring` is the ring's width, `pitch` the
-- distance between two centers, `lap` how far a ring overlaps the frame it's placed against. `row` has the ring and
-- pitch for icons side by side in the pet's place, the same as the game's.
-- The rest are in texels of the art, which is `art` wide. The ring takes up the first `span` of those from the top left.
-- `icon` is the icon's width. With health shown, from the outside in: metal `rim`, dark `line`, health `band`, dark
-- `line`, then the icon.
L.TOTEMS = { ring = 24, pitch = 22.5, lap = 1.5, row = { ring = 27, pitch = 31 },
	atlas = "UI-HUD-UnitFrame-TotemFrame", art = 30, span = 27, icon = 22, rim = 3, band = 2, line = 0.45 }
L.GAME_NAME = 10   -- the game's name size on both (GameFontNormalSmall)
-- The names. A unit frame style can change these. `flags` is the outline, "" for a shadow only. `object` is the game's
-- font object to take the font from, and `ink` the color, instead of the look's (L.Letters).
L.NAMES = { flags = "OUTLINE" }
-- The font and color for names, { file, title }, or nil for ours.
local styled = {}
function L.Letters()
	local object = L.NAMES.object and _G[L.NAMES.object]
	if not object then return Shy.UI.LookLetters() end
	styled.file, styled.title = object:GetFont(), L.NAMES.ink
	return styled
end
-- The numbers on the bars. A unit frame style can change these. `align` is the alignment while T.db.barAlign is "look".
-- `room` is the most height the text and its outline may take, as a share of the bar's height. Above 1 it can go past
-- the bar's top and bottom. `file` is the font (nil: ours).
L.NUMBERS = { align = "outer", room = 1 }
-- Your frames have the shape of the game's in every look and layout, so changing the look moves nothing. A frame's box
-- is where the game's art has its border, and each look draws its frame inside that box.
-- L.GAME_ART has the measures of the game's frames, in game units. They come from the client's frame files, where
-- Blizzard_UnitFrame's Camelot files change the Mainline ones: the bars, the masks and the names are moved.
-- Offsets are from the frame's top left, and y goes down.
--   frame           the size of the whole frame. The art is centered in it
--   box             { left, top, width, height } of the art's solid border, without the faint shadow around it
--   health, power   { left, width, y = top, h = height }
--                   mask   { atlas, x, y } from the bar's top left, with w or h if the game sets them. loose: it isn't
--                          snapped to pixels, as in the game's files
--                   show   { left, top, right, bottom }: the insets of the part you can see. Bar text stays inside it
--   name            its box, x, w, y, h, and vertical alignment v
--   plaque          the band the art has for the name, which is centered on it, or at the box's side with `justify`
--   portrait        { left, top, size, mask, inset }. inset: the mask's corners, in from the picture's
-- Your pet's masks are the party's, as in the game.
-- A unit frame style can add:
--   levelText       the level as text: point, x, y, size
--   circle          the level circle (`level`) at its atlas size. x, y: its middle. size: the text size. drop: how far
--                   the number is under the middle. own, calm: its color for you and for what you can't attack. skull: the atlas shown for a hidden level
--   ranks           [rank] = the dragon around the portrait: atlas, and right, top: how far its top right corner is
--                   past the frame's. `frame` names other art for the frame (as in L.GAME_FRAME). Ranks: UI.UnitRank
--   corner          { atlas, left, top }: art over the portrait's bottom
--   ground          { left, top, width, height, alpha }: black behind the name and the bars. alpha nil: half
--   role            { left, top, size }: the role icon, not tinted
--   marks           [id] = { left, top, width, height }. The leader's also has `atlas` and `guide`, the guide's atlas.
--                   beside: { left, top } while ShyBuffs is on, for a mark its icon row would cover
--   pvp             the faction badges: atlases as ffa, Horde and Alliance, and scale, point, x, y
--   gone            { file, left, top, size }: the icon over someone offline
--   pet             { left, top, width, height } of a party member's pet frame. In that frame:
--                   art, flash   { atlas, left, top, scale }
--                   portrait     { left, top, size, mask }
--                   health       { left, top, width, height, fill = atlas }
--                   reach        how far down the frame its art goes
-- L.GAME_FRAMES maps a kind to its measures. `atlas` names the art when two kinds share it.
L.GAME_FRAMES = { player = "Player", target = "Target", pet = "TargetofTarget", focus = "Target", targettarget = "ToT",
	boss = "Target" }
function L.Atlas(name)
	local art = L.GAME_ART[name]
	return art and art.atlas or name
end

-- An atlas's width, height and file, or nil if the game has no such atlas. C_Texture.GetAtlasInfo returns a new table
-- on every call, so each is cached. The frames use a few dozen.
local sizes, sized = {}, 0
local SIZES = 200   -- cache cap. It wipes when full
function L.AtlasSize(atlas)
	local size = sizes[atlas]
	if size == nil then
		local own = Shy.Theme.StyleArt("frames", atlas)   -- the unit frame style's art for it
		local info = not own and C_Texture.GetAtlasInfo(atlas)
		size = own and { own[6], own[7], own[1] } or info and { info.width, info.height, info.file or info.filename } or false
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
-- Puts an atlas on a texture or a mask. The unit frame style's art for it is set by file and rect, mirrored left
-- to right with `flip`. `wrap` is a mask's wrap mode. The game's atlas keeps a turn set before it (Plate's P.Turn).
-- A mask takes a style's file only once the file is loaded (Shy.Load.Mask). Until then it cuts nothing in its rect.
function L.SetAtlas(t, atlas, flip, wrap)
	local own = Shy.Theme.StyleArt("frames", atlas)
	if not own then
		if wrap then Shy.Load.Unmask(t) end
		if t.shyOwnArt then   -- it wore a style's rect: back to the whole atlas
			t.shyOwnArt = nil
			if flip then t:SetTexCoord(1, 0, 0, 1) else t:SetTexCoord(0, 1, 0, 1) end
		end
		return t:SetAtlas(atlas)
	end
	t.shyOwnArt = true
	local left, right = own[2], own[3]
	if flip then left, right = right, left end
	if wrap then return Shy.Load.Mask(t, own[1], wrap, left, right, own[4], own[5]) end
	t:SetTexture(own[1])
	t:SetTexCoord(left, right, own[4], own[5])
end
-- Whether the current unit frame style replaces the art of an atlas.
function L.OwnArt(atlas)
	return Shy.Theme.StyleArt("frames", atlas) ~= nil
end
L.GAME_FRAME = "UI-HUD-UnitFrame-%s-PortraitOn"          -- its frame's art
L.GAME_FILL = "UI-HUD-UnitFrame-%s-PortraitOn-Bar-%s"    -- a bar's fill: Health, or its power's (Mana, Rage...)
L.GAME_ART = {
	-- Your frame. Health sits in a container at (87, -46) that lifts the bar 3, so the bar is 20 tall from -43.
	-- Its mask is 32 tall. Mana is at (87, -61). The name is 116 wide on (149, -37).
	-- `round`: the frame sits on whole pixels and its art draws unsnapped, as its frame file has it. Your pet's frame
	-- sits between pixels and each of its textures snaps itself.
	Player = { frame = { 232, 100 }, box = { 22, 17.5, 189, 64 }, round = true, level = "left",
		health = { 87, 124, y = 43, h = 20, show = { 2, 3.5, 2, 4 },
			mask = { "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health-Mask", -2, 6, h = 32 } },
		power = { 87, 124, y = 61, h = 10, show = { 2, 2, 2, 0.5 },
			mask = { "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Mana-Mask", -2, 2, w = 128, loose = true } },
		name = { x = 91, w = 116, y = 31, h = 12, v = "MIDDLE" }, plaque = { x = 89, w = 120, y = 29.5, h = 14 },
		-- The game's mask for it has a square corner, which our black back would show in.
		portrait = { 24, 19, 60, "CircleMask" },
		-- Glows (Glow.lua). The flash centers on the frame. The portrait and name glow (`status`) sits at (17, -14).
		flash = { "UI-HUD-UnitFrame-Player-PortraitOn-InCombat", center = { 0, 0 } },
		status = { "UI-HUD-UnitFrame-Player-PortraitOn-Status", 17, 14 } },
	-- Your target's. Health's container has its bottom right at (147, 9 under the middle). It's 126 wide and lifts the
	-- bar 3. The mask is 9 over the container, 6 over the bar. Mana is 134 wide, its top right 4 past the container's
	-- bottom right and 1 under. The name is 117 wide, 126 left of and 4 under the colored strip's top right
	-- at (-82, -26).
	Target = { frame = { 232, 100 }, box = { 21, 18.5, 186, 60 }, round = true, level = "right", band = true,
		health = { 21, 126, y = 41, h = 20, show = { 3, 4, 3, 3 },
			mask = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Health-Mask", -1, 6 } },
		power = { 17, 134, y = 60, h = 10, show = { 7, 1, 7, 1 },
			mask = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Mana-Mask", -61, 3, loose = true } },
		name = { x = 24, w = 117, y = 30, h = 12, v = "MIDDLE" }, plaque = { x = 24, w = 120, y = 28, h = 14 },
		portrait = { 148, 19, 58, "CircleMask", inset = { 0, 1, 1, 0 } },
		flash = { "UI-HUD-UnitFrame-Target-PortraitOn-InCombat", center = { -1, 1 } } },
	-- Your pet's. Health is 11 tall, its bottom left 3 past the portrait's right middle and 5 under. Mana is 77 wide,
	-- 3 left of and 1 under the health's bottom left. The name is 2 past the portrait's top right and 1 under.
	-- It's set to its box's bottom.
	TargetofTarget = { frame = { 120, 49 }, box = { 4, 3, 112, 41 },
		health = { 45, 70, y = 17.5, h = 11, show = { 1, 1.5, 1, 1 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Mask", -28, 3 } },
		power = { 42, 77, y = 29.5, h = 7, show = { 4, 1.5, 5, 0.5 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Mana-Mask", -27, 4 } },
		name = { x = 44, w = 68, y = 6, h = 10, v = "BOTTOM" }, plaque = { x = 46, w = 68, y = 7, h = 9 },
		portrait = { 5, 5, 37, "CircleMask" },
		flash = { "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-InCombat", 0, 0 },
		status = { "UI-HUD-UnitFrame-TargetofTarget-PortraitOn-Status", 0, 0, add = true },
		-- What the glows light, { left, top, width, height }: the ring, and the bars from their top line down.
		-- The rest of their art washes over the name, so it's cut away.
		lit = { ring = { 0.7, 1.1, 45, 45 }, bars = { 41.5, 15.4, 78.5, 33.6 } } },
	-- Your target's target (Camelot's TargetOfTargetMixin, 120 by 49). It uses your pet's art and masks. Health is
	-- 70 by 11, its bottom right 5 in from the frame's right middle and 4 under. Mana is 78 wide, 3 left of and 1
	-- under the health's bottom left. The name is 68 by 10, 2 past the portrait's top right and 1 under, centered.
	-- No glows.
	-- Turned left for right, its bars are cut by plain rectangles (Plate:MaskBar). `window` is where each mask is solid
	-- in its file ({ left, right, top, bottom }). The health mask sits 5 left of the file's middle.
	ToT = { atlas = "TargetofTarget", frame = { 120, 49 }, box = { 4, 3, 112, 41 },
		health = { 45, 70, y = 17.5, h = 11, show = { 1, 1.5, 1, 1 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Health-Mask", -28, 3, window = { 26, 97, 4, 13 } } },
		power = { 42, 78, y = 29.5, h = 7, show = { 4, 1.5, 6, 0.5 },
			mask = { "UI-HUD-UnitFrame-Party-PortraitOn-Bar-Mana-Mask", -27, 4, loose = true, window = { 29, 99, 4, 11 } } },
		name = { x = 44, w = 68, y = 6, h = 10, v = "MIDDLE" }, plaque = { x = 46, w = 68, y = 7, h = 9 },
		portrait = { 5, 5, 37, "CircleMask" } },
}
-- The game's level circle (PlayerLevelBackgroundCircleTemplate). Our level badge wears it on frames in the game's
-- art (art `level`). Its size, number and place are ours (Portrait.lua's BADGE).
-- The target's name band (TargetFrameContentMain's ReputationColor, as Camelot anchors it). Its top right is `right`
-- in from the frame's right and `top` down. It takes the unit's selection color, grey when another player tapped it.
L.GAME_LEVEL = { atlas = "UI-HUD-UnitFrame-SmallCircle" }
L.GAME_BAND = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Type", right = 82, top = 26, tapped = { 0.5, 0.5, 0.5 } }
-- The faction badge by the portrait (PvpBackgroundIconTemplate at `scale`). Its top middle is `side` in from the
-- frame's portrait end and `top` down. UnitFrameUtil.UpdateUnitPvPIndicator picks the badge and whether it shows.
-- That works for secret units too.
L.GAME_PVP = { scale = 0.8, top = 65, side = { left = 22, right = 24 } }
-- Where a mark goes on a frame in the game's art when the art sets no place for it (`marks` in L.GAME_ART).
-- Shares of the portrait's size: the mark's middle from the portrait's middle, across (minus is away from the bars) and
-- down, then the mark's size. The raid mark is on the portrait's top edge, as on the game's target frame.
-- `voice` goes past the bars' end, level with the name. Its size and its gap to the frame are in game units.
L.GAME_MARKS = {
	raidTarget = { 0, -0.5, 26 / 64 },
	leader = { -0.35, -0.35, 0.25 },
	masterLooter = { 0.36, -0.36, 0.25 },
	readyCheck = { 0, 0, 40 / 64 },
	voice = { size = 16, gap = 2 },
}
L.HOUSE_LIP = 3    -- housing past the band's top and the last bar's foot, in game units
-- Each layout's art. GAME_CUT is its box's width over height. L.MainHeight sets the heights.
L.GAME_SHAPES = { main = "Player", target = "Target", small = "TargetofTarget" }
L.GAME_CUT = {}
-- What is worked out from the art: done at load and again when a unit frame style changes it (L.Styled).
local derived = {}
function derived.Cut()
	wipe(L.GAME_CUT)   -- a style may shape a layout the next doesn't
	for key, name in pairs(L.GAME_SHAPES) do L.GAME_CUT[key] = L.GAME_ART[name].box[3] / L.GAME_ART[name].box[4] end
	for _, art in pairs(L.GAME_ART) do art.at = { art.box[1], art.box[2] } end   -- measured from the box's corner
end
derived.Cut()
-- How far a game frame's health bar ends above its box's bottom, in game units. Your frame and your target's line up
-- on it side by side (Place.lua's Level).
function L.GameSink(name)
	local art = L.GAME_ART[name]
	return art.box[2] + art.box[4] - (art.health.y + art.health.h)
end
-- A frame's name band and bars sit where the game's do, in every look. Each row is { from the box's top, height } in
-- game units, on a box `art` tall. Your target's rows are yours, shifted by L.GameSink so the two frames' bars meet.
L.GAME_ROWS = {
	main = { band = { 9.5, 12 }, health = { 22.5, 20 }, power = { 43.5, 10 }, druid = { 54.5, 4 }, art = 64 },
	small = { band = { 2, 10 }, health = { 14, 10 }, power = { 25, 7 }, art = 41 },
}
function derived.Rows()
	local mine, its = L.GAME_SHAPES.main, L.GAME_SHAPES.target
	local main, target = L.GAME_ART[mine].box, L.GAME_ART[its].box
	local shift = target[4] - main[4] + L.GameSink(mine) - L.GameSink(its)
	local rows = { art = target[4] }
	for id, row in pairs(L.GAME_ROWS.main) do
		if type(row) == "table" then rows[id] = { row[1] + shift, row[2] } end
	end
	L.GAME_ROWS.target = rows
end
derived.Rows()
L.MainHeight("game")

-- The boss frames: your target's frame, with a cast row under the bars and a light at the open end of the one you target
-- (Boss.lua). Measures are in game units, on a box as tall as the target's art.
--   seats       how many bosses the game has units for
--   gap, tall   the cast row: its distance to the frame's housing, and its height. The icon is a square of that height
--   seam        between one boss's cast row and the next boss's frame
--   text        the size of the spell's name
--   words       between the text and the ends of the bar
--   light       the target light: `wide`, `gap` from the housing, and its glow's width and alpha
L.BOSS = { seats = 5, gap = 2, tall = 14, seam = 6, text = 10, words = 4, light = { wide = 2, gap = 2, glow = 18, alpha = 0.55 } }
-- The cast row's art on a frame in the game's art. A unit frame style can change it.
--   ground, stopped, shield   atlases
--   rim          { atlas, how far it reaches past the bar }, or false for none
--   spark        { atlas, width, height }
--   fills        by kind of cast: an atlas or a file for a status bar, and a tint
-- The sizes are shares of the bar's height.
L.BOSS_CAST = { ground = "UI-CastingBar-Background", stopped = "UI-CastingBar-Interrupted",
	shield = "nameplates-InterruptShield", rim = { "UI-CastingBar-Frame", 0.23 }, spark = { "UI-CastingBar-Pip", 0.4, 1.9 },
	fills = { cast = { fill = "UI-CastingBar-Filling-Standard" }, channel = { fill = "UI-CastingBar-Filling-Channel" },
		locked = { fill = "UI-CastingBar-Uninterruptable" } } }

-- The cast row's top from the frame's top, its height, and the distance between two boss frames' tops, in layout units.
function L.BossRow()
	local rows, boss = L.GAME_ROWS.target, L.BOSS
	local k = L.LAYOUTS.target.height / rows.art
	local top = rows.power[1] + rows.power[2] + L.HOUSE_LIP + boss.gap
	return top * k, boss.tall * k, (math.max(top + boss.tall, rows.art) + boss.seam) * k
end

-- How far the ringed mood reaches past the pet frame's right end, in layout units.
function L.MoodReach()
	local out = L.MOOD_OUT
	return out.gap * L.Of("pet").height / L.GAME_ROWS.small.art + out.ring + out.line
end

-- Returns the game art's measures (L.GAME_ART) for a kind of frame, or nil if it has none. If the art has its portrait
-- at the other end than our frame, as for your target's target, the result is mirrored: measured from the other side,
-- with `flip` set so textures and masks are drawn mirrored too.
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
	local lv, corner, dark = art.levelText, art.corner, art.ground
	local sides = { LEFT = "RIGHT", RIGHT = "LEFT", TOPLEFT = "TOPRIGHT", TOPRIGHT = "TOPLEFT" }
	local out = { atlas = art.atlas, frame = art.frame, round = art.round, band = art.band, flip = true,
		levelText = lv and { point = sides[lv.point] or lv.point, x = W - lv.x, y = lv.y, size = lv.size },
		corner = corner and { corner[1], W - corner[2], corner[3], right = true },
		ground = dark and { W - dark[1] - dark[3], dark[2], dark[3], dark[4], dark[5] },
		box = { W - box[1] - box[3], box[2], box[3], box[4] }, at = { W - box[1] - box[3], box[2] },
		level = art.level == "left" and "right" or art.level == "right" and "left" or nil,
		health = Bar(art.health), power = Bar(art.power),
		name = { x = W - n.x - n.w, w = n.w, y = n.y, h = n.h, v = n.v, justify = n.justify and (sides[n.justify] or n.justify) },
		plaque = q and { x = W - q.x - q.w, w = q.w, y = q.y, h = q.h },
		portrait = { W - p[1] - p[3], p[2], p[3], p[4], inset = inset and { inset[3], inset[2], inset[1], inset[4] } },
		flash = art.flash, status = art.status }
	local pvp = art.pvp
	if pvp then out.pvp = setmetatable({ x = W - pvp.x, point = sides[pvp.point] or pvp.point }, { __index = pvp }) end
	turned[unitKind] = out
	return out
end

-- Returns the left, top, width and height of a mark on a frame in the game's art, in game units from the art's top left:
-- the art's place for it, or the shared one (L.GAME_MARKS). nil if neither has one.
function L.MarkIn(art, id)
	local own = art.marks and art.marks[id]
	if own then
		local at = own.beside and Shy.addons.Buffs and own.beside or own
		return at[1], at[2], own[3], own[4]
	end
	local def, p, box = L.GAME_MARKS[id], art.portrait, art.box
	if not (def and p) then return nil end
	local x, side = p[1] + p[3] / 2, p[3]
	local onLeft = x < art.frame[1] / 2
	if def.gap then
		local name, size = art.name, def.size
		return onLeft and box[1] + box[3] + def.gap or box[1] - def.gap - size, name.y + (name.h - size) / 2, size, size
	end
	local size = def[3] * side
	return x + (onLeft and def[1] or -def[1]) * side - size / 2, p[2] + (0.5 + def[2]) * side - size / 2, size, size
end

-- The space screen layouts reserve for a cell, for styles whose cells are smaller ([layout] = { width, height }). The
-- cell and the pet frame under it both fit in that space, so changing the style moves nothing else on the screen.
L.CELL_ROOM = {}
-- [layout] = true: ShyBuffs' icon row spans the frame from end to end, over a round portrait too. For styles with
-- nothing above the portrait. Without it the row starts past the portrait.
L.ICONS_ACROSS = {}
-- The frame of a party member's pet, for party art that has one (`pet`). nil without. Returns:
--   left, top       from the owner's cell
--   width, height
--   pet             the art's measures (`pet` in L.GAME_ART)
--   k               our units per game unit
--   foot            how far it goes below the cell
-- It's scaled down if L.CELL_ROOM has too little space for it, unless you changed the cell's height yourself.
function L.PetFrame()
	local key = L.UNITS.party.layout
	local rows, name = L.GAME_ROWS[key], L.GAME_FRAMES.party
	local art = rows and name and L.GAME_ART[name]
	local pet = art and art.pet
	if not pet then return nil end
	local layout, room, made = L.LAYOUTS[key], L.CELL_ROOM[key], L.CELL[key]
	local k = layout.height / rows.art
	local over = (pet[2] - art.box[2] - art.box[4]) * k   -- its frame's top from the cell's bottom
	local reach = (pet.reach or pet[4]) * k               -- how far down its frame its art goes
	local s = 1
	if room and made and layout.height == made[2] and over + reach > room[2] - made[2] then
		s = math.max(0, room[2] - made[2] - over) / reach
	end
	return (pet[1] - art.at[1]) * k, (pet[2] - art.at[2]) * k, pet[3] * k * s, pet[4] * k * s, pet, k * s,
		math.max(0, over + reach * s)
end
-- How far that frame goes below its owner's cell, in layout units. 0 if the art has none.
function L.PetFoot()
	return select(7, L.PetFrame()) or 0
end

-- Applies the current unit frame style (Shy.Theme.Style("frames")) by writing its `over` table into this file's
-- tables. A style can change anything in them except the target's rows, which are calculated. Returns true if the
-- tables changed. Then every frame has to be laid out again.
function L.Styled()
	if not Shy.Theme.StyleWear("frames", L) then return false end
	L.styled = Shy.Theme.StyleKey("frames")   -- the style applied last (Frames.lua compares it)
	derived.Cut()
	derived.Rows()
	wipe(turned)
	wipe(sizes)
	sized = 0
	return true
end

function L.Size(unitKind)
	local key = L.UNITS[unitKind].layout
	local layout, cut = L.LAYOUTS[key], L.GAME_CUT[key]
	if cut then return layout.height * cut, layout.height end
	return layout.width, layout.height
end

-- Sets the party cell width so `cells` (default 4) `gap` apart span `width`. Never narrower than L.CELL, which fits a
-- first name and missing health beside the portrait. A narrower span lets the row hang past it.
-- fit: the row has to stay inside `width`, so the cells may get as narrow as L.CELL_LEAST and no wider than L.CELL_MOST.
function L.FitSquad(width, gap, cells, fit)
	cells = cells or 4
	local share = (width - (cells - 1) * gap) / cells
	if fit then share = math.min(L.CELL_MOST[1], share) end
	L.LAYOUTS.squad.width = math.max((fit and L.CELL_LEAST or L.CELL).squad[1], share)
end

-- The party grid's width in cells. It's one more when you're among them.
L.SQUARE = 2

-- What sits in the foot of a grid cell's health bar, measured from the bar's corners. `seats` marks of `mark` from
-- the left, `gap` apart, for your own heals. Each has a `hair` high timer under it. One debuff of `harm` sits at the
-- right. All sit `foot` above the bar's bottom and `ends` in from its ends.
L.GRID = { seats = 4, mark = 12, gap = 1, hair = 2, harm = 16, foot = 3, ends = 2 }

-- A party cell's default size by layout. Row and column widths then follow the span or the place (L.FitSquad,
-- Place.lua). L.CELL_LEAST and L.CELL_MOST bound what the player can set. The least fits a first name and missing
-- health. The grid's least height fits its marks.
L.CELL = { squad = { 150, 50 }, grid = { 88, 50 } }
L.CELL_LEAST = { squad = { 70, 28 }, grid = { 64, 42 } }
L.CELL_MOST = { 320, 90 }

-- Sizes the party's cells. A nil width keeps the current one. A nil height uses the default. A pet's bar matches its
-- owner's health bar at any cell height.
function L.Cell(width, height)
	local name = L.UNITS.party.layout
	local layout = L.LAYOUTS[name]
	layout.width, layout.height = width or layout.width, height or L.CELL[name][2]
	local room = layout.height - layout.pad.top - layout.pad.bottom - L.SPACING * (#layout.bars - 1)
	local points = 0
	for _, bar in ipairs(layout.bars) do points = points + bar.size end
	L.LAYOUTS.sliver.height = layout.bars[1].size * room / points
end

function L.Party(grid)
	L.UNITS.party.layout = grid and "grid" or "squad"
	L.Cell()
end

-- The raid (Raid.lua). `cell` matches the game's default raid frames. `least` and `most` bound the size (`most` is the
-- game's). `seam` is the gap between cells. A pet cell is `pet` of its owner's height. `room` is what ShyBuffs marks
-- in the health bar's foot, as L.GRID with a seat fewer and a little smaller. L.RaidCell sets its `scale`.
L.RAID = { cell = { 98, 44 }, least = { 52, 26 }, most = { 144, 72 }, group = 5, groups = 8, seam = 2, pet = 0.5,
	room = { seats = 3, mark = 11, gap = 1, hair = 2, harm = 14, foot = 2, ends = 2, scale = 1 },
	-- From `wide` on, the name and the missing health share one line, after a `gutter` that holds the role icon (`sign`:
	-- its size). A narrower cell has the health on a second line, and its role icon there too.
	wide = 88, gutter = 11, sign = 9,
	-- From `tall` on the texts have their full size, and from `low` on the middle one.
	tall = 38, low = 30,
	-- top, apart: the least and the most room over a name, between two lines and over the marks. cap: a figure's height as
	-- a factor of the font size.
	top = 1, apart = 5, cap = 0.72,
	-- The marks have their full size over a health bar `full` tall and in a wide cell. narrow: their most in a narrow one.
	marks = { full = 40, least = 0.6, narrow = 0.7 },
	-- ready: the most size of the ready check mark, as a factor of L.MARK.
	ready = 1.2,
	-- The least width in a place written for a layout (ShyDock's Data/Places.lua). The narrowest screens need it.
	tight = 47 }

-- The height of a name's capitals at a layout's font size. Plate.lua replaces this estimate with the measured height.
function L.Capitals(size) return size * L.RAID.cap end

L.PET_LEAST = 16   -- the least height of a raid pet's cell
-- The height of a raid pet's cell under members' cells of this height.
function L.PetHeight(height) return math.max(L.PET_LEAST, math.floor(height * L.RAID.pet + 0.5)) end

-- Sizes the raid's cells and their pets' cells. Sets the texts' sizes and places, the same in every cell of the raid.
-- Bumps `stamp` so a plate letters itself again (Plate:Arrange). Sets on the layout:
--   line    how far the name's middle is below the health bar's top. From the top, because a power line makes some
--           cells' bars shorter
--   second  the same for missing health on a second line, nil on one line
--   gutter  the room before every name, for the role icon. nil: the icon is on the second line
--   clear   the room kept at the right end of the second line, for the debuff in a low cell's foot
--   brief   a low, narrow cell: no role icon, short words
function L.RaidCell(width, height)
	local R, cell, pet = L.RAID, L.LAYOUTS.raid, L.LAYOUTS.raidpet
	local wide, tall = width >= R.wide, height >= R.tall
	local name = (tall and 12 or height >= R.low and 11 or 10) + (wide and 1 or 0)
	local caps = L.Capitals(name)
	if cell.width == width and cell.height == height and cell.caps == caps then return end
	cell.width, cell.height, cell.caps = width, height, caps
	local number = tall and 9 or 8
	cell.texts.name.size, cell.texts.health.size = name, number
	cell.brief = not wide and not tall
	-- `whole`: the health bar of a cell without a power line. `bar`: with one.
	local whole = height - cell.pad.top - cell.pad.bottom
	local bar = (whole - L.SPACING) * cell.bars[1].size / (cell.bars[1].size + cell.bars[2].size)   -- as L.Bars shares it
	local room = R.room
	room.scale = math.max(R.marks.least, math.min(wide and 1 or R.marks.narrow, bar / R.marks.full))
	local marks = (room.foot + room.harm) * room.scale
	local figures = number * R.cap
	if wide then
		-- In the middle of a bar over a power line, or as near to it as the marks allow: your heals under the name, the
		-- debuff under the number.
		cell.gutter, cell.second = R.gutter, nil
		cell.clear = 0
		local heals = (room.foot + room.mark) * room.scale
		cell.line = math.max(R.top + caps / 2, math.min(bar / 2, bar - heals - 1 - caps / 2, bar - marks - 1 - figures / 2))
	else
		-- Both lines, with the room left shared over, between and under them. A low cell has none left for the marks. They
		-- sit beside the number then: your heals before it, the debuff after it.
		local gap = math.max(R.top, math.min(R.apart, (bar - caps - figures - (tall and marks or 0)) / 3))
		cell.gutter = nil
		cell.clear = tall and 0 or (room.ends + room.harm) * room.scale + 1 - L.TEXT_INSET
		cell.line = gap + caps / 2
		cell.second = gap + caps + gap + figures / 2
	end
	-- The ready check mark: beside the name in the room kept for the number, else under the name in what is left of the cell.
	for _, mark in ipairs(cell.marks) do
		if mark.id == "readyCheck" then
			if wide then
				mark.size, mark.line = R.ready, cell.pad.top + cell.line
			else
				local top, foot = cell.pad.top + cell.line + caps / 2, height - cell.inside
				mark.size, mark.line = math.min(R.ready, (foot - top) / L.MARK), (top + foot) / 2
			end
		end
	end
	cell.stamp = (cell.stamp or 0) + 1
	pet.width, pet.height = width, L.PetHeight(height)
	pet.stamp = cell.stamp
end
L.RaidCell(L.RAID.cell[1], L.RAID.cell[2])

function L.Pad(layout, pad)
	return pad or layout.pad or PAD
end

-- The side of a set-in portrait's square: the height of the bars' room. 0 when the layout has none.
function L.Column(layout, pad)
	if not layout.portrait then return 0 end
	pad = L.Pad(layout, pad)
	return layout.height - pad.top - pad.bottom
end

-- Where a layout's portrait sits and what it takes from the bars. Returns its side, its box's inset from the frame's
-- end and top, the width the bars give up, the housing's top inset, where the housing starts from the frame's end,
-- and the ring's radius. Round (`ringed`) is a circle as tall as the frame at its very end, with the housing shorter
-- and behind it (L.RING). All 0 for a layout with none.
function L.Portrait(layout, ringed, pad)
	if not layout.portrait then return 0, 0, 0, 0, 0, 0, 0 end
	pad = L.Pad(layout, pad)
	if ringed then
		local side, ring = layout.height, L.RING
		-- Shaped as the game's, the housing wraps the name band and the bars, HOUSE_LIP past each. The foot inset is an
		-- eighth return.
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
		return side, 0, 0, 0, math.floor(side * (layout.inset or ring.inset) + 0.5), side * ring.house, side / 2
	end
	local side = L.Column(layout, pad)
	return side, pad.side, pad.top, side + L.COLUMN.seam, 0, 0, 0
end

-- Where a bar from `top` to `bottom` starts beside a ring of radius `r` at the frame's end. That's on the ring's edge
-- at the bar's row nearest the ring's middle, tucked under it. Also returns how far in from there its text keeps.
function L.OnCurve(r, top, bottom, side)
	local dy = (top <= r and bottom >= r) and 0 or math.min(math.abs(top - r), math.abs(bottom - r))
	local edge = dy < r and r + math.sqrt(r * r - dy * dy) or side
	local left = math.max(side, edge - L.RING.tuck)
	return left, math.max(0, 2 * r + L.RING.clear - left)
end

-- The bars in `present` (by id) share the height by their `size`. `trim` comes off the health bar's right end for a
-- pet's bar. `give` (a portrait's room) comes off every bar's width, at the left, or at the right when `mirrored`.
-- `inset` comes off the top and bottom for the housing. With `ring` (a round portrait's radius) each bar starts on
-- the curve (L.OnCurve) and sets `clear`. `into` is the last answer for this layout, refilled.
-- Returns { [id] = { left, top, width, height, clear = n } } from the frame's top left, y down.
function L.Bars(layout, width, present, trim, give, mirrored, inset, ring, pad, into)
	pad = L.Pad(layout, pad)
	give = give or 0
	local start = mirrored and 0 or give
	local shown, points = 0, 0
	for _, bar in ipairs(layout.bars) do
		if present[bar.id] then shown, points = shown + 1, points + bar.size end
	end
	inset = inset or 0
	local rows = L.GAME_ROWS[layout.key]
	local room = layout.height - 2 * inset - pad.top - pad.bottom - L.SPACING * (shown - 1)
	local perPoint = room / points
	local rects, y = into or {}, inset + pad.top
	local k = rows and layout.height / rows.art
	local band = rows and (rects.band or {}) or nil
	rects.band = band
	if band then
		band.y, band.h, band.font, band.v, band.inset = rows.band[1] * k, rows.band[2] * k, L.GAME_NAME * k, nil, nil
		band.justify = nil
	end
	for _, bar in ipairs(layout.bars) do
		local id = bar.id
		if present[id] then
			local row = rows and rows[id]
			if row then y = row[1] * k end
			local height = row and row[2] * k or bar.size * perPoint
			local rect = rects[id] or {}
			rects[id] = rect
			rect.show = nil   -- Plate:Arrange sets it, only for the game's art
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
	edge_right = { 1, 0.5 }, center = { 0.5, 0.5 },
}
local function ByPosition(a, b) return a.position < b.position end
-- Reused between calls. A frame lays all its marks every time it's laid out whole.
local marking = { rows = {}, items = {}, spots = {}, out = {} }

-- Marks on the edges. One alone centers on its corner or edge middle. Several run in a row from there.
-- `present[id]` is each shown mark's aspect (width / height). `heights[id]` overrides a height. `lift[id]` raises it.
-- A def's `stand` sets a mark on the edge, that far into the frame. Its `line` is the height of the mark's middle, from the
-- frame's top.
-- Returns { [id] = { centerX, centerY, width, height } } from the top left, y down. The tables are reused and
-- refilled on the next call, so read them first.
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
			item.id, item.size, item.position, item.aspect, item.stand, item.line = def.id, size, def.position, aspect, def.stand, def.line
			row[#row + 1] = item
		end
	end
	-- A cell among many keeps its marks `inside` its edges by moving each row in whole.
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
					x = atX - w / 2
				else
					x = atX - HalfWidth(row)     -- a row on an edge's middle is centered as a whole
				end
				left = x
			end
			local y = item.line or item.stand and atY - h / 2 + item.stand or atY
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
