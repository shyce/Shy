-- The Retail look: windows, menus and HUD pieces drawn as in the modern game (retail WoW). It uses the code in
-- Looks\Native.lua, with the modern game's art, layouts and sizes.
-- Most of that art is in this client's files, but its atlas names show this client's version. So each piece is drawn
-- from its file and rect (Data\RetailWindows.lua), never with SetAtlas. An edge's file is one tile across the way it
-- repeats, so edges repeat through their texcoords.
-- HUD pieces have no frame or background, except the ones the modern game gives one (HOUSE).
local UI = Shy.UI
local max, abs = math.max, math.abs
local LOOK = "retail"

local DATA = Shy.RetailWindowArt or { art = {} }
local ART, SAME, SLICED = DATA.art, DATA.same or {}, DATA.slice or {}

-- True if the game uses the double-size art now. Some pieces have a file for each size.
local function Large()
	local R = Shy.Retail
	return R ~= nil and R.Large ~= nil and R.Large() == true
end

-- Loads the look's files the first time it's used, so a window doesn't open with parts missing.
local held = false
local function Hold()
	if held then return end
	held = true
	local Art = Shy.Load and Shy.Load.Art
	if not Art then return end
	local seen = {}
	for _, piece in pairs(ART) do
		for i = 4, #piece do
			local file = piece[i][2]
			if not seen[file] then
				seen[file] = true
				Art(file)
			end
		end
	end
end

-- Info(atlas) returns a piece like C_Texture.GetAtlasInfo does, or nil if the look has no such piece. Extra fields:
--   per              texels a unit
--   sheetW, sheetH   the file's size in texels
--   same             this client's atlas of that name is the same art
--   run              the length of one tile in texels, for a piece that repeats
--   sliced, slice    it's drawn in nine parts, with these margins
-- The tables are cached by size (1 or 2) and name. false: no such piece.
local infos = { {}, {} }
-- Pieces that are a part of another one: PARTS[name] = { piece, left, top, right, bottom }, in that piece's units.
-- With an end before its start (top > bottom), the part is drawn flipped.
local PARTS = {}
local function Info(atlas)
	if not atlas then return nil end
	Hold()
	local key = atlas:lower()
	local size = Large() and 2 or 1
	local info = infos[size][key]
	if info == nil then
		local piece, part = ART[key], PARTS[key]
		info = false
		local whole = part and Info(part[1])
		if whole then
			local u, v = whole.rightTexCoord - whole.leftTexCoord, whole.bottomTexCoord - whole.topTexCoord
			info = { width = abs(part[4] - part[2]), height = abs(part[5] - part[3]), tilesHorizontally = false,
				tilesVertically = false, file = whole.file, per = whole.per, sheetW = whole.sheetW, sheetH = whole.sheetH,
				same = false, sliced = false,
				leftTexCoord = whole.leftTexCoord + u * part[2] / whole.width,
				rightTexCoord = whole.leftTexCoord + u * part[4] / whole.width,
				topTexCoord = whole.topTexCoord + v * part[3] / whole.height,
				bottomTexCoord = whole.topTexCoord + v * part[5] / whole.height }
		elseif piece then
			-- The file for the size in use, or the only one there is.
			local d = piece[4]
			for i = 4, #piece do
				if piece[i][1] == size then d = piece[i] end
			end
			local run = piece[3] == 1 and d[6] - d[5] or piece[3] == 2 and d[8] - d[7] or nil
			info = { width = piece[1], height = piece[2], tilesHorizontally = piece[3] == 1, tilesVertically = piece[3] == 2,
				file = d[2], per = d[1], sheetW = d[3], sheetH = d[4], same = SAME[key] == true, run = run,
				sliced = SLICED[key] ~= nil, slice = SLICED[key],
				leftTexCoord = d[5] / d[3], rightTexCoord = d[6] / d[3], topTexCoord = d[7] / d[4], bottomTexCoord = d[8] / d[4] }
		end
		infos[size][key] = info
	end
	return info or nil
end

-- Puts a frame piece on a texture, at its normal size. l, r, top, bottom: the part of the piece to show, 0 to 1 (swap a
-- pair to flip it). For an edge, call Run too once its length is known.
local function Put(t, _, info, l, r, top, bottom)
	local across, down = info.tilesHorizontally, info.tilesVertically
	UI.LookWear(t, info.file, across and "REPEAT" or "CLAMP", down and "REPEAT" or "CLAMP")
	t:SetHorizTile(false)
	t:SetVertTile(false)
	local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local cut = t.shyRect
	if not cut then
		cut = {}
		t.shyRect = cut
	end
	cut[1], cut[2], cut[3], cut[4] = u0 + (u1 - u0) * l, u0 + (u1 - u0) * r, v0 + (v1 - v0) * top, v0 + (v1 - v0) * bottom
	t:SetTexCoord(cut[1], cut[2], cut[3], cut[4])
	t:SetSize(info.width, info.height)
	t.shyRun = nil
end

-- Repeats an edge's art along `length` units, without stretching it.
local function Run(t, info, length)
	length = max(length, 0)
	if t.shyRun == length then return end
	t.shyRun = length
	local cut = t.shyRect
	if not cut then return end
	if info.tilesHorizontally then
		t:SetTexCoord(0, length * info.per / info.sheetW, cut[3], cut[4])
	elseif info.tilesVertically then
		t:SetTexCoord(cut[1], cut[2], 0, length * info.per / info.sheetH)
	end
end

-- The modern game's NineSliceLayouts, under the names this client's layouts have. x, y: a piece's offset from the
-- window's corner.
local METAL = "UI-Frame-Metal-"
-- The default offsets: x of the right corners, y of the bottom corners.
local OUT = { RIGHT = 4, FOOT = -3 }
local function Layout(topLeft, left, topRight, right, foot)
	right, foot = right or OUT.RIGHT, foot or OUT.FOOT
	return {
		TopLeftCorner = { atlas = topLeft, x = left, y = 16 },
		TopRightCorner = { atlas = METAL .. topRight, x = right, y = 16 },
		BottomLeftCorner = { atlas = METAL .. "CornerBottomLeft", x = left, y = foot },
		BottomRightCorner = { atlas = METAL .. "CornerBottomRight", x = right, y = foot },
		TopEdge = { atlas = "_" .. METAL .. "EdgeTop" }, BottomEdge = { atlas = "_" .. METAL .. "EdgeBottom" },
		LeftEdge = { atlas = "!" .. METAL .. "EdgeLeft" }, RightEdge = { atlas = "!" .. METAL .. "EdgeRight" },
	}
end
local PORTRAIT_CORNER = "UI-Frame-PortraitMetal-CornerTopLeft"
local LAYOUTS = {
	PortraitFrameTemplate = Layout(PORTRAIT_CORNER, -13, "CornerTopRight"),
	PortraitFrameTemplateMinimizable = Layout(PORTRAIT_CORNER, -13, "CornerTopRightDouble"),
	ButtonFrameTemplateNoPortrait = Layout(METAL .. "CornerTopLeft", -8, "CornerTopRight"),
	ButtonFrameTemplateNoPortraitMinimizable = Layout(METAL .. "CornerTopLeft", -12, "CornerTopRightDouble"),
	ButtonFrameTemplateNoPortraitLessPadding = Layout(METAL .. "CornerTopLeft", -8, "CornerTopRight", 0, 0),
	HeldBagLayout = Layout("ui-frame-portraitmetal-cornertopleftsmall", -13, "CornerTopRight"),
}
-- The layouts to match a game window's corners against, in order. Where two have the same corners, the more common one
-- is first.
local LIKE = { "PortraitFrameTemplate", "PortraitFrameTemplateMinimizable", "ButtonFrameTemplateNoPortrait",
	"ButtonFrameTemplateNoPortraitMinimizable", "ButtonFrameTemplateNoPortraitLessPadding", "HeldBagLayout" }

-- The sizes in PORTRAIT and FRAME below that differ from this client's come from the modern PortraitFrameBaseTemplate
-- and its close button:
--   the portrait is 62 wide at (-5, 7). Its mask is 2 in at each side and 4 up from the bottom
--   the title's top is 6 below the window's, from 58 off the left edge to 24 off the right
--   the close button is 24 wide, 1 past the window's right edge. The maximize button beside it is the same size
--   content starts 60 down, like the inset there

-- STEEL: the color of the line in the frame's edges. CHROME: the colors of our parts next to that metal, such as
-- glyphs and the strip along a window's bottom (`steel` in UI.GameFrame).
local STEEL = { 0.396, 0.384, 0.361 }
local CHROME = { metal = { 0.62, 0.61, 0.59 }, edge = STEEL, glyph = { 0.80, 0.79, 0.77 }, lit = { 1, 1, 1 },
	idle = { 0.52, 0.51, 0.49 }, strip = { 0.07, 0.07, 0.07, 0.9 } }
-- The portrait. ICON, FOX: the size of an icon or our fox mark, over the circle's. PLAIN: the fox isn't tinted.
-- PICTURES: what the modern game shows there.
local PORTRAIT = { SIZE = 62, X = -5, Y = 7, MASK_IN = { 2, 0, 2, 4 }, ICON = 1, FOX = 0.8, PLAIN = true,
	PICTURES = UI.GAME_PICTURES }
-- Check boxes, tabs, rows of choices, menus and dropdowns, all with the modern art from Info.
local CONTROLS = UI.GameControls(LOOK, Info)
-- Tabs down a window's side, from LargeSideTabButtonTemplate.
--   W, TALL   the art's size. It's on the tab's left edge
--   ICON      X: an icon's offset from the art's center. FILL: the size of a picture that fills the tab. TRIM: how much
--             is cropped off each of its sides, 0 to 1
--   FACE      the area such a picture shows in: x, y, w, h from the art's top left
--   MASK      the x offset of this client's tab mask, so its cut corners match FACE's
local SIDE = { rest = "common-sidetab", over = "common-sidetab-hover", lit = "common-sidetab-selected",
	W = 45, TALL = 60, ICON = { X = -3, FILL = 50, TRIM = 0.03125 }, FACE = { 3, 8, 34, 44 }, MASK = -4 }
-- The housings of HUD pieces (see House in Looks\Native.lua). In the modern game the minimap, quests, action bars and
-- menu have no background or frame. These differ:
--   chat      no housing from us. Chat windows have the game's background (the "chat" dress)
--   tracker   the quests: only the header's band. Its art is 300 by 40 for a header of 260 by 32
--   deck, drawer, meter   the quest header's band too, because they can be in one column with the quests. The modern
--             game has other art for its meter (ui-damagemeters-header-bar over damagemeters-background)
--   tip       tooltips: the frame of TooltipDefaultLayout, with a background in the tooltip color
--   card      notices and chat bubbles: the tooltip's frame around black
--   tool      our tools for arranging the screen: the bottom part of the meter's background
local TIP = "Tooltip-NineSlice-"
local TOOLTIP = {
	TopLeftCorner = { atlas = TIP .. "CornerTopLeft" }, TopRightCorner = { atlas = TIP .. "CornerTopRight" },
	BottomLeftCorner = { atlas = TIP .. "CornerBottomLeft" }, BottomRightCorner = { atlas = TIP .. "CornerBottomRight" },
	TopEdge = { atlas = "_" .. TIP .. "EdgeTop" }, BottomEdge = { atlas = "_" .. TIP .. "EdgeBottom" },
	LeftEdge = { atlas = "!" .. TIP .. "EdgeLeft" }, RightEdge = { atlas = "!" .. TIP .. "EdgeRight" },
	IN = 3, LEAST = 14,
}
-- A frame cut out of the meter's background, for `tool`. That art is W by H and fades in at its top, so only the part
-- below its row 50 is solid. The rim and round corners are its outer SIZE texels. The top corners are the bottom ones,
-- flipped. ROW, COL: where the straight sides are cut, RUN long.
local METER = "damagemeters-background"
local RIM = { SIZE = 8, W = 154, H = 148, ROW = 96, COL = 75, RUN = 4 }
RIM.FOOT, RIM.RIGHT = RIM.H - RIM.SIZE, RIM.W - RIM.SIZE
PARTS[METER .. ":footleft"] = { METER, 0, RIM.FOOT, RIM.SIZE, RIM.H }
PARTS[METER .. ":footright"] = { METER, RIM.RIGHT, RIM.FOOT, RIM.W, RIM.H }
PARTS[METER .. ":topleft"] = { METER, 0, RIM.H, RIM.SIZE, RIM.FOOT }
PARTS[METER .. ":topright"] = { METER, RIM.RIGHT, RIM.H, RIM.W, RIM.FOOT }
PARTS[METER .. ":left"] = { METER, 0, RIM.ROW, RIM.SIZE, RIM.ROW + RIM.RUN }
PARTS[METER .. ":right"] = { METER, RIM.RIGHT, RIM.ROW, RIM.W, RIM.ROW + RIM.RUN }
PARTS[METER .. ":foot"] = { METER, RIM.COL, RIM.FOOT, RIM.COL + RIM.RUN, RIM.H }
PARTS[METER .. ":top"] = { METER, RIM.COL, RIM.H, RIM.COL + RIM.RUN, RIM.FOOT }
local SOFT = {
	TopLeftCorner = { atlas = METER .. ":topleft" }, TopRightCorner = { atlas = METER .. ":topright" },
	BottomLeftCorner = { atlas = METER .. ":footleft" }, BottomRightCorner = { atlas = METER .. ":footright" },
	TopEdge = { atlas = METER .. ":top" }, BottomEdge = { atlas = METER .. ":foot" },
	LeftEdge = { atlas = METER .. ":left" }, RightEdge = { atlas = METER .. ":right" },
	IN = RIM.SIZE, LEAST = 2 * RIM.SIZE,
}
local BLACK = { 0, 0, 0 }
local CARD = { layout = TOOLTIP, fill = BLACK }
local HEADED = { band = "ui-questtracker-primary-objective-header", wide = 300 / 260, tall = 40 / 32 }
-- In a column the meter only has the quest header's band. Alone it also has the modern meter's background, at half the
-- Background setting, and the band of a smaller section header.
local METERED = { band = HEADED.band, wide = HEADED.wide, tall = HEADED.tall,
	alone = { band = "ui-questtracker-secondary-objective-header", tall = 30 / 26, ground = METER, alpha = 0.5 } }
local HOUSE = {
	piece = {},
	bars = {},
	tip = { layout = TOOLTIP, veil = true, center = TIP .. "Center", color = "TOOLTIP_DEFAULT_BACKGROUND_COLOR" },
	card = CARD,
	by = {
		meter = METERED, deck = HEADED, drawer = HEADED,
		chat = {},
		tracker = HEADED,
		-- The square minimap has a dark band behind the zone name and clock. The round one has nothing here: that strip
		-- is part of MAP.face.
		minimap = { band = BLACK, bandAlpha = 72 / 255, ringed = {} },
		bubble = CARD,
		tool = { layout = SOFT, fill = BLACK, rim = true },
		-- The same art as the strip over the minimap.
		info = { plate = { look = LOOK, art = "ui-hud-minimap-button", ends = { 6, 7 }, tall = 18 }, alpha = 1 },
	},
}
-- The character window, with art and sizes from the modern game's CharacterFrame.xml and PaperDollFrame.xml. This
-- client's window is wider, so pictures are scaled up evenly to fill it.
local DOLL = { PARTS = "Interface\\CharacterFrame\\Char-Paperdoll-Parts", TABS_ART = "Interface\\PaperDollInfoFrame\\PaperDollSidebarTabs" }
-- The stats. head: a heading's strip. line: the strip behind every other row, at alpha `faint`. class: the class
-- picture behind them all, with the class file name for %s.
DOLL.STATS = { head = "ui-character-info-title", line = "ui-character-info-line-bounce", faint = 0.3,
	class = "ui-character-info-%s-bg" }
-- LEVEL: the font object of your level under the title. LIGHT: false leaves out our light below the title bar.
DOLL.LEVEL, DOLL.LIGHT = "GameFontNormalSmall2", false
-- The two insets. IN: from the window's sides and bottom. GAP: between them. CONTENT: the padding inside one.
DOLL.INSET = { IN = 4, GAP = 1, CONTENT = 3 }
-- The race picture behind the model.
--   X, Y, W, H   the part of the picture to show, in texels
--   DARK         the alpha of the black over it, by race
--   SLOTS, TOP, FOOT   its border's distance from the gear slots, the inset's top and the weapon slots
--   IN           the picture's inset inside the border
--   BORDER       SIZE: a corner's size. THICK: an edge's. OUT: how far the edges are past the corners. The rest are
--                texcoords: corners in DOLL.PARTS, top and bottom in ACROSS, left and right in DOWN
DOLL.MODEL = { W = 231, H = 320, X = 44, Y = 2560 / 255, SLOTS = 5, TOP = 4, FOOT = 4, IN = 2,
	DARK = { BLOODELF = 0.8, NIGHTELF = 0.6, SCOURGE = 0.3, TROLL = 0.6, ORC = 0.6, WORGEN = 0.5, GOBLIN = 0.6, other = 0.7 },
	BORDER = { SIZE = 7, THICK = 5, OUT = 1,
		ACROSS = "Interface\\CharacterFrame\\Char-Paperdoll-Horizontal", DOWN = "Interface\\CharacterFrame\\Char-Paperdoll-Vertical",
		TOPLEFT = { 0.40625, 0.43359375, 0.8046875, 0.859375 }, TOPRIGHT = { 0.40625, 0.43359375, 0.734375, 0.7890625 },
		BOTTOMLEFT = { 0.40625, 0.43359375, 0.6640625, 0.71875 }, BOTTOMRIGHT = { 0.40625, 0.43359375, 0.59375, 0.6484375 },
		TOP = { 0.5, 0.8125 }, BOTTOM = { 0.0625, 0.375 }, LEFT = { 0.0625, 0.375 }, RIGHT = { 0.5, 0.8125 } } }
-- The stone frame ("seat") behind each gear slot. left, right and foot are the two columns and the weapon row, each
-- { width, height, point, x, y, texcoords }, anchored to the same point of a slot SLOT wide.
--   ROOM    the gap between slots the art is made for. Here the slots are further apart
--   run     so the seat is cut at this texel, where its rails are straight, and that texel is stretched
--   SHARE   over this part of the extra gap, which leaves the bar at the seat's end in the middle of the gap
--   tile    the slot's options (kit:Tile)
--   ends    the caps at both ends of the weapon row: { width, height, point, texcoords }
DOLL.SEATS = { SLOT = 37, ROOM = { down = 4, across = 5 }, SHARE = 0.5, tile = { style = "native", well = false },
	left = { 49, 44, "TOPLEFT", -4, 0, { 0.20703125, 0.3984375, 0.59375, 0.9375 }, run = { "down", 20 } },
	right = { 50, 44, "TOPRIGHT", 4, 0, { 0.00390625, 0.19921875, 0.59375, 0.9375 }, run = { "down", 20 } },
	foot = { 42, 53, "TOPLEFT", -4, 8, { 0.671875, 0.8359375, 0.0078125, 0.421875 }, run = { "across", 20 } },
	ends = { first = { 6, 54, "TOPRIGHT", { 0.70703125, 0.73046875, 0.4375, 0.859375 } },
		last = { 7, 54, "TOPLEFT", { 0.671875, 0.69921875, 0.4375, 0.859375 } } } }
-- The art of the buttons over the model, normal and pressed.
DOLL.CONTROLS = { up = "common-button-square-gray-up", down = "common-button-square-gray-down" }
-- The small tabs over the stats, W by H. Each piece is { width, height, point, x, y, texcoords }.
--   plate          the tab. open: its texcoords while its page is open
--   icon, face     the picture. face is for a tab that shows a portrait, so it fits inside the open plate's ring
--   cover, light   the shade over a closed tab, and its highlight under the mouse
--   ends           the ornaments beside the row: { width, height, texcoords }, AWAY from the first or last tab
DOLL.TABS = { W = 33, H = 35,
	plate = { 50, 43, "BOTTOMLEFT", -9, -2, { 0.015625, 0.796875, 0.61328125, 0.78125 }, open = { 0.015625, 0.796875, 0.7890625, 0.95703125 } },
	icon = { 33, 35, "BOTTOM", 1, -2 },
	face = { 29, 31, "BOTTOM", 1, 0, { 0.109375, 0.890625, 0.09375, 0.90625 } },
	cover = { 34, 19, "BOTTOM", 0, 0, { 0.015625, 0.546875, 0.11328125, 0.1875 } },
	light = { 31, 31, "TOPLEFT", 2, -3, { 0.015625, 0.5, 0.1953125, 0.31640625 } },
	ends = { left = { 28, 11, { 0.015625, 0.453125, 0.00390625, 0.046875 }, AWAY = 3 },
		right = { 28, 13, { 0.015625, 0.453125, 0.0546875, 0.10546875 }, AWAY = 2 } } }
-- The window frame for UI.GameFrame, which lists the fields. BEND and STRAIGHT are measured on the art.
local FRAME = {
	own = true, small = false, REST = { steel = true },
	LINE = CHROME.metal,
	HOUSE = HOUSE,
	LAYOUT = "PortraitFrameTemplate", MINIMIZABLE = "PortraitFrameTemplateMinimizable", LIKE = LIKE,
	N = { SMALL = 136, BEND = 13, STRAIGHT = { default = 57, ["ui-frame-metal-cornertopleft"] = 43,
		["ui-frame-portraitmetal-cornertopleft"] = 72, ["ui-frame-portraitmetal-cornertopleftsmall"] = 59 } },
	PORTRAIT = PORTRAIT,
	TITLE = { TOP = 6 },
	BAR = { MID = 12, LEFT = PORTRAIT.X + PORTRAIT.SIZE + 7, SEAM = 16.5, LIFT = 3.5 },
	CLOSE = { SIZE = 24, X = 1, Y = 0 },
	UNDER = 60,
	-- Measured on the art: the frame's line is 6 in from the right corners' edge and 5 up from the bottom corners'.
	BG = { RIGHT = 6, FOOT = 5 },
	-- The options window is flat too, as in SettingsFrameTemplate. There the background starts 18 below the top and ends
	-- 3 in from the window's right and bottom. RIGHT and FOOT are what that adds to BG's.
	FLAT = { IS = { bags = true, loot = true, settings = true }, AT = { settings = { TOP = 18, RIGHT = 1, FOOT = 1 } },
		ROUND = { "uiframebackground-nineslice-cornerbottomleft", "uiframebackground-nineslice-cornerbottomright" } },
	DOLL = DOLL,
	Layout = function(name) return LAYOUTS[name] end,
	Info = Info,
	Put = Put,
	Run = Run,
}

-- The minimap. zone "game": the zone name keeps the color the game gives it. clock: the time's color. line: no line of
-- ours around the map. calendar: its atlases have the day of the month for %d. w, h: a button's art size.
local MAP = {
	zone = "game", clock = { 1, 1, 1 }, line = false,
	calendar = { up = "ui-hud-calendar-%d-up", over = "ui-hud-calendar-%d-mouseover", down = "ui-hud-calendar-%d-down", w = 19, h = 18 },
	tracking = { up = "ui-hud-minimap-tracking-up", over = "ui-hud-minimap-tracking-mouseover", down = "ui-hud-minimap-tracking-down",
		w = 13, h = 14 },
}
-- The round minimap: its ring, its buttons and the strip above it. The fields are explained in ShySkin's Face.lua.
-- Offsets and sizes are the modern game's, for a map 198 wide.
MAP.face = {
	look = "retail", across = 198, grows = true, mask = 186178,
	fit = { w = 215, h = 226, under = 18 },
	ring = { art = "ui-hud-minimap-frame", w = 215, h = 226, x = 0, y = 0, turns = true },
	zoomIn = { up = "ui-hud-minimap-zoom-in", down = "ui-hud-minimap-zoom-in-down", light = "ui-hud-minimap-zoom-in-mouseover",
		blend = "BLEND", hover = true, w = 17, h = 17, inset = 0, at = { x = 88, y = -68 } },
	zoomOut = { up = "ui-hud-minimap-zoom-out", down = "ui-hud-minimap-zoom-out-down", light = "ui-hud-minimap-zoom-out-mouseover",
		blend = "BLEND", hover = true, w = 17, h = 9, inset = -2, at = { x = 72, y = -84 } },
	-- At the ring's lower left, where the modern game has its one round button.
	queue = { bare = true, side = 45, at = { x = -84, y = -63.5 } },
	foot = { bare = 6, clock = 6, words = 92, inner = 188, gap = 2 },
	strip = {
		-- One bar over the whole ring, with the tracking button and the calendar in its ends. The modern game has a strip 16
		-- high with the two beside it, which is narrower than the ring.
		w = 215, h = 22, x = 0, art = "ui-hud-minimap-button-nineslice-",
		name = { x = 29, alone = 9, day = 24, clock = 41, bare = 8, words = { font = "GameFontNormal" } },
		tracking = { x = 13, y = 0, w = 20, h = 20, button = { 15, 16 } },
		clock = { x = -47, y = -1, w = 40, h = 16, alone = -25, words = { 3, 1 } },
		calendar = { x = -13, y = 0, w = 19, h = 18 },
		rule = { x = 23, h = 12, alpha = 0.16 },
		mail = { art = "ui-hud-minimap-mail-up", x = 13, y = -21, w = 20, h = 15, low = { x = 13, y = 21 },
			fresh = { art = "ui-hud-minimap-mail-new-flipbook", rows = 5, columns = 4, frames = 20, time = 0.5, side = 52 },
			again = { art = "ui-hud-minimap-mail-reminder-flipbook", rows = 3, columns = 4, frames = 12, time = 0.4, side = 52 } },
		row = { x = -5, y = -21, low = 21, clear = 20 },
		rim = { row = true, plate = { look = "retail", art = "ui-hud-minimap-button", h = 18, ends = { 6, 7 } } },
	},
}

UI.GameFrame(LOOK, FRAME, {
	name = "Retail",
	words = "The modern game's window frame, round portrait and red buttons, on all your windows.",
	short = "The modern game's windows",
	steel = CHROME,
	check = CONTROLS.check,
	tabs = CONTROLS.tabs,
	picks = CONTROLS.picks,
	sideTabs = SIDE,
	menu = CONTROLS.menu,
	drop = CONTROLS.drop,
	-- An empty bag slot shows the slot art and no bag picture, like the modern bags.
	bagPicture = false,
	-- The modern item button masks its frame and icon, which rounds the corners.
	slotMask = "Interface\\Common\\common-iconmask",
	gameBags = "bag",   -- Blizzard's bags get the same slot as ours
	bankSlot = "bag",
	-- A page's title and its section headers have the fonts of SettingsListTemplate and SettingsListSectionHeaderTemplate.
	heads = { lead = "GameFontHighlightHuge", header = "GameFontHighlightLarge" },
	-- No line of ours under a header: the modern ones have none, or it's in the band's art.
	line = function() return {} end,
	-- No line between two joined pieces, since most have no background.
	separator = false,
	-- The Background setting that shows this art as the modern game does.
	strength = 100,
	text = "shadow",
	minimap = MAP,
	-- Atlases to use in place of this client's usual ones: { the usual one = the one with the modern art }.
	gameNames = {
		["!UI-HUD-ActionBar-Frame-Divider-ThreeSlice-Center"] = "!ui-hud-actionbar-frame-divider-bordercenter",
	},
	-- The art at the main bar's ends. into: how far it overlaps the bar.
	ends = { w = 104.5, h = 98, into = 9,
		Horde = { left = "ui-hud-actionbar-wyvern-left", right = "ui-hud-actionbar-wyvern-right" } },
	-- The look's card in the picker (UI.LookCard explains the fields). The land and map files are this client's. art gives
	-- the normal size unit art, because the double-size files have no mipmaps and look rough when shrunk.
	card = { tall = 64, art = function() return Shy.Retail and Shy.Retail.once end,
		land = { file = 427941, left = 0, right = 1, top = 0.28, bottom = 0.8, across = 2.56 },
		frame = { style = "retail", k = 0.44, x = 4, y = 4 },
		map = { across = 28, x = 2, y = 2,
			Alliance = { file = 204454, left = 0.6, right = 0.9, top = 0.5, bottom = 0.8 },
			Horde = { file = 208335, left = 0.62, right = 0.92, top = 0.28, bottom = 0.58 } },
		bar = { k = 0.36, foot = 8, trim = 10, least = 3, drop = 22 } },
	-- The modern game has no frames around the menu and bag bars, so this client's are hidden. In one row with the main
	-- bar, both get the main bar's frame.
	barFrames = false, ownBarFrames = true,
})

-- The frame with the small portrait ring, which most of our windows have.
local SMALL = UI.GameRings(FRAME)

-- Buttons: the same as in Native, with the red ones' art from the modern files. The text colors are
-- UIPanelButtonTemplate's: gold, white under the mouse, gray when disabled. The last argument (quiet) shows no plate
-- behind a button that is only text or a glyph until you use it.
UI.KEY_MAKES.retail = UI.GameKeyMake("retailButton", function(t, name)
	local info = Info(name)
	if not info then return t:SetAtlas(name, false, nil, true) end
	t:SetTexture(info.file)
	t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
end, { rest = { 1, 0.82, 0 }, lit = { 1, 1, 1 }, off = { 0.5, 0.5, 0.5 } }, true)

-- For reading this look's art and layouts from outside.
UI.RETAIL = { Info = Info, LAYOUTS = LAYOUTS, FRAME = FRAME, SMALL = SMALL }
