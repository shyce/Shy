-- The Classic look: windows, menus and HUD pieces drawn as in the classic game (WoW Classic Era). It uses the code in
-- Looks\Native.lua, with the classic game's art, layouts and sizes. Its key is "vanilla".
-- That art is still in this client's files, but not as atlases. So each piece is drawn from its file and rect
-- (Data\Classic.lua).
-- HUD pieces have no frame or background, except the ones listed in HOUSE.
local UI = Shy.UI
local max = math.max

local DATA = Shy.ClassicArt or { art = {} }
local ART, SLICED = DATA.art, DATA.slice or {}
local ACROSS, DOWN, TURNED = 1, 2, 3   -- how a piece repeats. TURNED: across, but rotated a quarter turn in its file
local LOOK = "vanilla"

-- Loads the look's files the first time it's used, so a window doesn't open with parts missing.
local held = false
local function Hold()
	if held then return end
	held = true
	local Art = Shy.Load and Shy.Load.Art
	if not Art then return end
	local seen = {}
	for _, piece in pairs(ART) do
		local file = piece[4][2]
		if not seen[file] then
			seen[file] = true
			Art(file)
		end
	end
end

-- Info(name) returns a piece like C_Texture.GetAtlasInfo does, or nil if the look has no such piece. Extra fields:
--   per              texels a unit
--   sheetW, sheetH   the file's size in texels
--   repeats, turned  it repeats at all, and its file is TURNED
--   run              the length of one tile in texels, for a piece that repeats
--   sliced, slice    it's drawn in parts, with these margins
-- The tables are cached by name. false: no such piece.
local infos = {}
local function Info(name)
	if not name then return nil end
	Hold()
	local key = name:lower()
	local info = infos[key]
	if info == nil then
		local piece = ART[key]
		info = false
		if piece then
			local d, tiles = piece[4], piece[3]
			info = { width = piece[1], height = piece[2], tilesHorizontally = tiles == ACROSS, tilesVertically = tiles == DOWN,
				turned = tiles == TURNED, repeats = tiles ~= 0, file = d[2], per = d[1], sheetW = d[3], sheetH = d[4], same = false,
				sliced = SLICED[key] ~= nil, slice = SLICED[key],
				run = tiles == ACROSS and d[6] - d[5] or tiles ~= 0 and d[8] - d[7] or nil,
				leftTexCoord = d[5] / d[3], rightTexCoord = d[6] / d[3], topTexCoord = d[7] / d[4], bottomTexCoord = d[8] / d[4] }
		end
		infos[key] = info
	end
	return info or nil
end

-- Rotates a TURNED piece back: the file's left edge ends up on top. runs: how many times it repeats to the right.
local function Turn(t, u0, u1, runs)
	t:SetTexCoord(u0, runs, u1, runs, u0, 0, u1, 0)
end

-- Puts a frame piece on a texture, at its normal size. l, r, top, bottom: the part of the piece to show, 0 to 1 (swap a
-- pair to flip it). A TURNED piece is always whole. For an edge, call Run too once its length is known.
local function Put(t, _, info, l, r, top, bottom)
	local across = info.tilesHorizontally and "REPEAT" or "CLAMP"
	local down = (info.tilesVertically or info.turned) and "REPEAT" or "CLAMP"
	UI.LookWear(t, info.file, across, down)
	t:SetHorizTile(false)
	t:SetVertTile(false)
	local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local cut = t.shyRect
	if not cut then
		cut = {}
		t.shyRect = cut
	end
	cut[1], cut[2], cut[3], cut[4] = u0 + (u1 - u0) * l, u0 + (u1 - u0) * r, v0 + (v1 - v0) * top, v0 + (v1 - v0) * bottom
	if info.turned then Turn(t, u0, u1, 1) else t:SetTexCoord(cut[1], cut[2], cut[3], cut[4]) end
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
	if info.turned then
		Turn(t, cut[1], cut[2], length * info.per / info.sheetH)
	elseif info.tilesHorizontally then
		t:SetTexCoord(0, length * info.per / info.sheetW, cut[3], cut[4])
	elseif info.tilesVertically then
		t:SetTexCoord(cut[1], cut[2], 0, length * info.per / info.sheetH)
	end
end

-- Puts a whole piece on a texture, without tinting it.
local function Bared(t, name)
	local info = Info(name)
	t:SetTexture(info.file)
	t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
	return info
end
-- The same, but tinted if the look's art is. sized: also set its normal size.
local function Whole(t, name, sized)
	local info = Bared(t, name)
	if sized then t:SetSize(info.width, info.height) end
	UI.GameTint(t, 1, LOOK)
end
-- Puts a piece on three textures: left end, middle, right end. Returns the ends' widths.
-- grey: the art stays desaturated without a tint too.
local function Three(parts, name, grey)
	local info = Info(name)
	local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local l, r = info.slice[1], info.slice[3]
	local a, b = u0 + (u1 - u0) * l / info.width, u1 - (u1 - u0) * r / info.width
	for i = 1, 3 do parts[i]:SetTexture(info.file) end
	parts[1]:SetTexCoord(u0, a, v0, v1)
	parts[2]:SetTexCoord(a, b, v0, v1)
	parts[3]:SetTexCoord(b, u1, v0, v1)
	for i = 1, 3 do UI.GameTint(parts[i], 1, LOOK, grey) end
	return l, r
end

-- The classic game's window frames, under the names this client's layouts have.
--   a corner   x, y: its offset from the window's corner
--   an edge    x, y and x1, y1: the offsets of its start and end from the two corner pieces it connects
-- With a portrait, the top left corner is the gold ring. The top edge then starts 10 below the ring's top (`top`), and
-- the left edge 8 in from its left (`left`).
local METAL = "UI-Frame-Metal-"
local function Layout(topLeft, x, y, top, left)
	local corner = { atlas = METAL .. "CornerTopRight", x = 0, y = 1 }
	return {
		TopLeftCorner = { atlas = topLeft, x = x, y = y }, TopRightCorner = corner,
		BottomLeftCorner = { atlas = METAL .. "CornerBottomLeft", x = -6, y = -5 },
		BottomRightCorner = { atlas = METAL .. "CornerBottomRight", x = 0, y = -5 },
		TopEdge = { atlas = "_" .. METAL .. "EdgeTop", x = 0, y = top, x1 = 0, y1 = 0 },
		BottomEdge = { atlas = "_" .. METAL .. "EdgeBottom" },
		LeftEdge = { atlas = "!" .. METAL .. "EdgeLeft", x = left, y = 0, x1 = 0, y1 = 0 },
		RightEdge = { atlas = "!" .. METAL .. "EdgeRight", x = 1, y = 0, x1 = 1, y1 = 0 },
	}
end
local function Ringed() return Layout("UI-Frame-PortraitMetal-CornerTopLeft", -14, 11, -10, 8) end
local function Square() return Layout(METAL .. "CornerTopLeft", -6, 1, 0, 0) end
-- The layout for a window with a maximize button. In the classic game that button is on the title bar.
local function Double(layout)
	layout.TopRightCorner = { atlas = METAL .. "CornerTopRightDouble", x = 0, y = 1 }
	return layout
end
local LAYOUTS = {
	PortraitFrameTemplate = Ringed(),
	PortraitFrameTemplateMinimizable = Double(Ringed()),
	ButtonFrameTemplateNoPortrait = Square(),
	ButtonFrameTemplateNoPortraitMinimizable = Double(Square()),
	ButtonFrameTemplateNoPortraitLessPadding = Square(),
}
-- The layouts to match a game window's corners against, in order. Where two have the same corners, the more common one
-- is first.
local LIKE = { "PortraitFrameTemplate", "PortraitFrameTemplateMinimizable", "ButtonFrameTemplateNoPortrait",
	"ButtonFrameTemplateNoPortraitMinimizable", "ButtonFrameTemplateNoPortraitLessPadding" }

-- STEEL: the color of the frame's line. CHROME: the colors of our parts next to that metal, such as glyphs and the
-- strip along a window's bottom (`steel` in UI.GameFrame).
local STEEL = { 0.50, 0.48, 0.45 }
local CHROME = { metal = { 0.66, 0.64, 0.60 }, edge = STEEL, glyph = { 0.80, 0.78, 0.72 }, lit = { 1, 1, 1 },
	idle = { 0.52, 0.51, 0.49 }, strip = { 0.05, 0.05, 0.05, 0.9 } }
local GOLD, WHITE, GREY, BLACK = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }, { 0, 0, 0 }

-- The portrait. ICON, FOX: the size of an icon or our fox mark, over the circle's. PLAIN: the fox isn't tinted.
-- PICTURES: what the classic game shows there, by a window's `is`. Other windows keep their picture.
--   unit    this unit's face. With no such unit, the file next to it
--   file    this art
--   said    the picture the window gives, such as a profession's
local BOOK = "Interface\\QuestFrame\\UI-QuestLog-BookIcon"
local PORTRAIT = { SIZE = 61, X = -6, Y = 8, ICON = 1, FOX = 0.8, PLAIN = true,
	PICTURES = {
		vendor = { unit = "npc" }, trainer = { unit = "npc" }, auction = { unit = "npc" }, bank = { unit = "npc" },
		flight = { unit = "npc" },
		buyback = { file = "Interface\\MerchantFrame\\UI-BuyBack-Icon" },
		spells = { file = "Interface\\Spellbook\\Spellbook-Icon" },
		talk = { unit = "npc", file = BOOK },
		mail = { file = "Interface\\MailFrame\\Mail-Icon" },
		quests = { file = BOOK },
		group = { file = "Interface\\LFGFrame\\UI-LFG-PORTRAIT" },
		guild = { file = "Interface\\FriendsFrame\\FriendsFrameScrollIcon" },
		professions = { said = true },
	} }

-- The check box, from UICheckButtonTemplate. W, H: the art's size. BOX: the size of the box you see in it.
local CHECK = { W = 32, H = 32, BOX = 21,
	PIECES = { box = "checkbox-minimal", tick = "checkmark-minimal", off = "checkmark-minimal-disabled" } }
function CHECK.Put(t, piece) Whole(t, CHECK.PIECES[piece]) end

-- Tabs above a page, from TabButtonTemplate. The fields are explained at TABS in Retail.lua. Here a tab is one piece of
-- art, W wide with ends of END, cut into the parts ":left", ":mid" and ":right". FROM, TO: each part's start and end in
-- it, 0 to 1.
local TABS = { KEEP = 1, APART = 0, OVER = 0.4, W = 64, END = 16,
	inks = { rest = GOLD, lit = WHITE, over = WHITE } }
for state, art in pairs({ rest = "classic tab", lit = "classic tab lit" }) do
	TABS[state] = { left = art .. ":left", mid = art .. ":mid", right = art .. ":right", ends = { TABS.END, TABS.END }, tall = 32,
		LEFT = 0, RIGHT = 0, WORDS = 11.5 }
end
TABS.FROM = { left = 0, mid = TABS.END / TABS.W, right = 1 - TABS.END / TABS.W }
TABS.TO = { left = TABS.END / TABS.W, mid = 1 - TABS.END / TABS.W, right = 1 }
-- Puts a tab part ("<art>:<part>") on a texture. l, r: how much of the part's width to show, 0 to 1.
function TABS.Put(t, name, l, r)
	local art, part = name:match("^(.*):(%a+)$")
	local info = Info(art)
	local from, to = TABS.FROM[part], TABS.TO[part]
	t:SetTexture(info.file)
	t:SetTexCoord(from + (to - from) * l, from + (to - from) * r, info.topTexCoord, info.bottomTexCoord)
	UI.GameTint(t, 1, LOOK)
end

-- The tabs of Blizzard's windows. `top` ones have the art above. `foot` ones, along the bottom, have the art of
-- CharacterFrameTabButtonTemplate.
--   EDGE    the side of the tab that touches the window
--   OUT     how far the art goes past the tab on each side. The bottom tab's line is 10 in from its art's ends
--   DROP    how far the art is below EDGE
--   WORDS   from the tab's bottom to the middle of its text. nil: Blizzard's position
--   OVER    the highlight's insets
--   grey    the art is desaturated
local GAME_TABS = {
	top = { EDGE = "BOTTOM", OUT = 0, WORDS = TABS.rest.WORDS, OVER = { 4, 6, 4, 0 },
		rest = { art = "classic tab", tall = 32, DROP = 0 }, lit = { art = "classic tab lit", tall = 32, DROP = 0 } },
	foot = { EDGE = "TOP", OUT = 9, OVER = { -6, -5, -6, 0 },
		rest = { art = "classic foot tab", tall = 32, DROP = 1 }, lit = { art = "classic foot tab lit", tall = 38, DROP = 0, grey = true } },
}
-- Puts the art of `spec` (a rest or lit table) on a tab's three textures. Returns the ends' widths.
function GAME_TABS.Put(parts, spec)
	for i = 1, 3 do parts[i]:SetDesaturated(spec.grey == true) end
	return Three(parts, spec.art, spec.grey == true)
end
function GAME_TABS.PutOver(t) Whole(t, "classic tab over") end

-- A row of choices where one is picked. They're plain buttons side by side: the picked one is red, the others dark.
local PICKS = { rest = "classic button dark", over = "classic button dark", down = "classic button down", lit = "classic button",
	inks = { rest = GOLD, lit = WHITE, over = WHITE } }
function PICKS.Put(parts, state) return Three(parts, PICKS[state]) end

-- Returns a layout for one of the old eight-part borders. name: the start of its pieces' names. size: a corner's size.
-- within: the background's inset.
local function Bordered(name, size, within)
	return {
		TopLeftCorner = { atlas = name .. " topleft" }, TopRightCorner = { atlas = name .. " topright" },
		BottomLeftCorner = { atlas = name .. " bottomleft" }, BottomRightCorner = { atlas = name .. " bottomright" },
		TopEdge = { atlas = name .. " top" }, BottomEdge = { atlas = name .. " bottom" },
		LeftEdge = { atlas = name .. " left" }, RightEdge = { atlas = name .. " right" },
		IN = within, LEAST = 2 * size,
	}
end
local TIP = Bordered("classic tip", 16, 3)     -- the tooltip's thin border
local BOX = Bordered("classic box", 32, 9)      -- the dialogs' thick one

-- Menus, like the classic dropdown list: black at alpha DARK inside the dialogs' border. The fields not listed here are
-- explained at MENUS in Retail.lua.
--   OUT     how far the border goes past the frame the rows fill: left, top, right, bottom
--   IN      how far inside the border's outer edge the black starts
--   CELLS   the nine parts in rows from the top left, each a piece of BOX's border. false: the black
-- A row you switch on or off (SQUARE) only has a tick, without a box.
local MENUS = { PAD = { 8, 8, 8, 8 }, SHADE = { 8, 6, 8, 6 }, ALPHA = 1, OUT = { 16, 14, 16, 14 }, IN = 7, DARK = 0.8, GAME = true, LAP = 1,
	MARK = 8, WORDS = 20, HEAD = 26,
	CELLS = { "topleft", "top", "topright", "left", false, "right", "bottomleft", "bottom", "bottomright" },
	over = "Interface\\QuestFrame\\UI-QuestTitleHighlight",
	divider = { file = "Interface\\Common\\UI-TooltipDivider-Transparent", tall = 13 },
	more = { file = "Interface\\ChatFrame\\ChatFrameExpandArrow", size = 16 },
	font = "GameFontHighlightSmall", inks = { text = WHITE, title = GOLD, off = GREY },
	SQUARE = { tick = "classic menu tick", at = { "CENTER", 0, 0 } },
	ROUND = { box = "classic menu ring", tick = "classic menu dot", at = { "CENTER", 0, 0 } } }
function MENUS.Art(t, name) Whole(t, name, true) end
function MENUS.Tick(box, tick, round)
	local T = round and MENUS.ROUND or MENUS.SQUARE
	MENUS.Art(tick, T.tick)
	if T.box then
		MENUS.Art(box, T.box)
	else
		box:SetColorTexture(0, 0, 0, 0)
		box:SetSize(tick:GetSize())
	end
	tick:ClearAllPoints()
	tick:SetPoint(T.at[1], box, T.at[1], T.at[2], T.at[3])
end
-- Puts the background on nine textures around `f`. The border overlaps the black, so it's one sublevel higher. Its sides
-- look the same all along, so they can stretch.
function MENUS.Put(nine, f)
	local out, within = MENUS.OUT, MENUS.IN
	for i, cell in ipairs(MENUS.CELLS) do
		local t = nine[i]
		t:ClearAllPoints()
		t:SetAlpha(MENUS.ALPHA)
		if not cell then
			t:SetColorTexture(0, 0, 0, MENUS.DARK)
			t:SetPoint("TOPLEFT", f, "TOPLEFT", within - out[1], out[2] - within)
			t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", out[3] - within, within - out[4])
		else
			local info = Info("classic box " .. cell)
			local size = info.width
			t:SetDrawLayer("BORDER", -7)
			t:SetTexture(info.file)
			if info.turned then
				Turn(t, info.leftTexCoord, info.rightTexCoord, 1)
			else
				t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
			end
			UI.GameTint(t, 1, LOOK)
			local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
			local left = col < 2 and "LEFT" or "RIGHT"
			local right = col < 1 and "LEFT" or "RIGHT"
			local top = row < 2 and "TOP" or "BOTTOM"
			local foot = row < 1 and "TOP" or "BOTTOM"
			local x0 = col == 0 and -out[1] or col == 1 and size - out[1] or out[3] - size
			local x1 = col == 0 and size - out[1] or col == 1 and out[3] - size or out[3]
			local y0 = row == 0 and out[2] or row == 1 and out[2] - size or size - out[4]
			local y1 = row == 0 and out[2] - size or row == 1 and size - out[4] or -out[4]
			t:SetPoint("TOPLEFT", f, top .. left, x0, y0)
			t:SetPoint("BOTTOMRIGHT", f, foot .. right, x1, y1)
		end
	end
end

-- The button that opens a dropdown. The fields are explained at DROP in Retail.lua.
local DROP = { holder = "classic drop", OUT = { 4, 5, 4, 5 }, AT = { 0, 0 }, TEXT = 8, ROOM = 24,
	ARROWS = { rest = "classic drop arrow", over = "classic drop arrow", down = "classic drop arrow down",
		downOver = "classic drop arrow down", open = "classic drop arrow down", off = "classic drop arrow off" },
	font = "GameFontHighlightSmall", inks = { rest = WHITE, off = GREY } }
function DROP.Put(parts) return Three(parts, DROP.holder) end
function DROP.Arrow(t, state) Whole(t, DROP.ARROWS[state], true) end

-- The scroll bar (UI.GameScroll): two arrow buttons and a knob between them, without a track.
local SCROLL = { field = "classicScroll", K = 0.8, LEAST = 14, Put = function(t, name) Whole(t, name) end }
for _, side in ipairs({ "up", "down" }) do
	local art = "classic scroll " .. side
	SCROLL[side] = { rest = art, down = art .. " down", off = art .. " off", lit = art .. " lit" }
end
function SCROLL.Size(name)
	local info = Info(name)
	return info.width, info.height
end
function SCROLL.Make(s, area)
	local knob = area:CreateTexture(nil, "ARTWORK", nil, 1)
	Whole(knob, "classic scroll knob")
	local w, h = SCROLL.Size("classic scroll knob")
	local k = math.min(SCROLL.K, (area.barRoom or w) / w)
	knob:SetSize(w * k, h * k)
	knob:SetPoint("TOP", s.up, "BOTTOM")
	s.knob = knob
	return { knob }
end
function SCROLL.Lay(s, view, far, at)
	local room = view - 2 * s.up:GetHeight() - s.knob:GetHeight()
	s.knob:SetPoint("TOP", s.up, "BOTTOM", 0, -max(0, room) * at)
end

-- The housings of HUD pieces (see House in Looks\Native.lua). In the classic game the action bars, quests and minimap
-- have no background or frame. The zone name has a plate (MAP.plate). These differ:
--   chat      no housing from us. Chat windows have the game's background (the "chat" dress)
--   tip       tooltips: nearly black (NIGHT) in the tooltip's border
--   card      notices and chat bubbles: the same
--   deck, drawer, meter   the classic game has none of these. They have the tooltip's border around black
--   tool      our tools for arranging the screen: the dialogs' border around black
-- alpha is for a Background setting of 100, and lower settings scale it down. Tooltips and cards use the look's
-- `density` instead, and are never fainter than their text needs. NIGHT_DENSE is their alpha at 100.
local NIGHT, NIGHT_DENSE = { 0.012, 0.014, 0.036 }, 0.9
local CARD = { layout = TIP, fill = NIGHT }
local PANEL = { layout = TIP, fill = BLACK, alpha = 0.55 }
local HOUSE = {
	piece = {},
	bars = {},
	tip = CARD,
	card = CARD,
	by = {
		meter = PANEL, deck = PANEL, drawer = PANEL,
		chat = {},
		tracker = {},
		minimap = {},
		bubble = CARD,
		tool = { layout = BOX, fill = BLACK, alpha = 0.8 },
		-- The same art as the zone name's plate over the minimap (MAP.plate).
		info = { plate = { look = LOOK, art = "classic zone plate", ends = { 12, 13 }, tall = 25 }, alpha = 1 },
	},
}

-- The window frame for UI.GameFrame, which lists the fields. The sizes that differ from this client's come from the
-- classic PortraitFrameTemplate and its close button:
--   the title's top is 5 below the window's, and it's centered between 60 from the left and 60 from the right
--   the red buttons are 22 wide with the empty space in their art, 1 in from the window's right edge
--   the rock starts 21 below the top and ends 2 in from the other sides
-- BEND and STRAIGHT are measured on the art.
-- RING, PLAIN: where the content (UNDER, from the top) and the title bar's content (BAR, from the left) start, with a
-- portrait ring and without.
local RING = { UNDER = PORTRAIT.SIZE - PORTRAIT.Y + 3, BAR = 70 }
local PLAIN = { UNDER = 24, BAR = 10 }
local FRAME = {
	own = true, small = false, REST = { steel = true },
	LINE = CHROME.metal,
	HOUSE = HOUSE,
	LAYOUT = "PortraitFrameTemplate", MINIMIZABLE = "PortraitFrameTemplateMinimizable", LIKE = LIKE,
	N = { SMALL = 120, BEND = 14, STRAIGHT = { default = 26, ["ui-frame-portraitmetal-cornertopleft"] = 68 } },
	PORTRAIT = PORTRAIT,
	TITLE = { TOP = 5, LEFT = 60, RIGHT = 60 },
	BAR = { MID = 11, LEFT = RING.BAR, SEAM = 16.5, LIFT = 2.5 },
	CLOSE = { SIZE = 22, X = -1, Y = 0 },
	UNDER = RING.UNDER,
	BG = { LEFT = 16, RIGHT = 2, FOOT = 7 },
	BARE = { LEFT = PLAIN.BAR, IN = 0 },
	-- No window has a flat background. The bags have the rock too.
	FLAT = { IS = {} },
	Layout = function(name) return LAYOUTS[name] end,
	Info = Info,
	Put = Put,
	Run = Run,
}

-- The minimap: round in a stone ring, with its buttons on the ring and the zone name on a plate above it. The fields are
-- explained in ShySkin's Face.lua. Offsets and sizes are the classic game's, for a map 140 wide. A button that would go
-- past the panel is moved closer to the ring.
local MAP = { zone = "game", clock = WHITE, line = false }
MAP.plate = { look = LOOK, art = "classic zone plate", ends = { 12, 13 }, tall = 25, box = 27, lap = 3 }
MAP.face = {
	look = LOOK, across = 140,
	hold = 16, up = 15, size = 1.3, full = 225, least = 0.65,
	ring = { art = "classic map ring", w = 192, h = 192, x = -8, y = -24 },
	north = { art = "classic map north", w = 16, h = 16, x = 0, y = 67 },
	disc = { look = LOOK, size = 33, icon = 21,
		ground = { art = "classic map ground", w = 25, h = 25 },
		ring = { art = "classic map rim", w = 42, h = 42, x = 2, y = -3 },
		light = { art = "classic map light", w = 32, h = 32 } },
	dial = { day = "classic map day", night = "classic map night", w = 50, h = 50, x = 1, y = -1, side = 40, sky = { w = 32, x = -1, y = 1 },
		at = { angle = 35.6, out = 8 } },
	zoomIn = { up = "classic map zoom in", down = "classic map zoom in down", off = "classic map zoom in off",
		light = "classic map light", w = 32, h = 32, inset = 4, at = { angle = -28.2, out = 7 } },
	zoomOut = { up = "classic map zoom out", down = "classic map zoom out down", off = "classic map zoom out off",
		light = "classic map light", w = 32, h = 32, inset = 4, at = { angle = -56.5, out = 7 } },
	mail = { icon = "classic map mail", side = 18, at = { angle = 12, out = 3 } },
	tracking = { icon = "classic map track", idle = 24, side = 21, at = { angle = 160, out = 5 } },
	queue = { side = 52, at = { angle = 132, out = 5 } },
	family = { out = 5 },
	clock = { art = "classic zone plate", ends = { 12, 13 }, tall = 25, w = 47, h = 17, at = { angle = -90, out = 2 } },
	foot = { clock = 16, bare = 6 },
}
UI.PieceDress(LOOK, "minimap", { head = { tall = UI.HEAD.piece.line, x = 9, right = 30,
	fold = { w = 20, h = 20, x = -4, light = "redbutton-highlight",
		open = { up = "redbutton-exit", down = "redbutton-exit-pressed" },
		shut = { up = "redbutton-expand", down = "redbutton-expand-pressed" } } } })

local KIND = UI.GameFrame(LOOK, FRAME, {
	name = "Classic",
	words = "The classic game's window frame, gold ring and red buttons, on all your windows.",
	short = "The classic game's windows",
	steel = CHROME,
	check = CHECK,
	tabs = TABS,
	gameTabs = GAME_TABS,
	picks = PICKS,
	menu = MENUS,
	drop = DROP,
	scroll = UI.GameScroll(SCROLL),
	-- Every slot has the classic button art, a gray ring around the icon. Empty bag slots show the slot art only.
	slot = "native",
	bagPicture = false,
	gameBags = "bag",
	bankSlot = "bag",
	heads = { lead = "GameFontNormalHuge", header = "GameFontNormalLarge" },
	-- The classic game uses one texture for every bar, with small white text over it.
	bar = "original",
	rows = { font = "friz", plain = true, mine = { line = 0, wash = 0.18 } },
	-- A tracked buff's bar, drawn as the small classic cast bar. ring: how far it goes past a bar 10 high (x, y), and its
	-- own height and ends. IN: the bar's inset from the top and bottom of its row, as a part of the row's height.
	timer = { look = LOOK, IN = 0.18, SEAM = 4, fill = { 1, 0.7, 0 }, ground = { 0, 0, 0, 0.5 },
		ring = { art = "classic bar ring", ends = 14, tall = 19.25, x = 2, y = 3.75 },
		spark = { art = "classic bar spark", size = 32 } },
	-- No line of ours under a header. The classic game has none.
	line = function() return {} end,
	-- No line between two joined pieces, since most have no background.
	separator = false,
	-- The Background setting that shows this art as the classic game does.
	strength = 100,
	density = function(a, h) return h and (h.tip or h.read) and a * NIGHT_DENSE or a end,
	text = "shadow",
	minimap = MAP,
	-- The gryphons at the main bar's ends, the same for both factions. into: how far they overlap the bar.
	ends = { w = 128, h = 128, into = 28 },
	-- The look's card in the picker (UI.LookCard explains the fields). The land and map files are this client's.
	card = { tall = 64,
		land = { file = 131840, left = 0.0725, right = 0.9275, top = 0.24, bottom = 0.8, across = 2.04 },
		frame = { style = LOOK, k = 0.44, x = 4, y = 4 },
		map = { across = 30, x = 1, y = 1,
			Alliance = { file = 204454, left = 0.6, right = 0.9, top = 0.5, bottom = 0.8 },
			Horde = { file = 208335, left = 0.62, right = 0.92, top = 0.28, bottom = 0.58 } },
		bar = { k = 0.42, foot = 0, trim = 12, least = 3, drop = 0 } },
	-- This client's frames around the menu and bag bars are hidden. In the classic game both are on the main bar's stone.
	barFrames = false, ownBarFrames = true,
	-- The stone behind the whole main bar, 1024 by 43. parts: where each part starts and ends along it: twelve button
	-- cells, the page arrows' cell, the board under the menu, a post, five bag cells and the right end. MIDDLE and the
	-- board's middle: how high the center of a button cell and of the board's dark opening is. lap: how far a post beside
	-- the menu can go over the part next to it, so the menu has a margin.
	slab = { PITCH = 42, TALL = 43, RAIL = 10, MIDDLE = 22, BUTTON = 36, GAP = 6, SHEET = 256, art = "classic slab %d",
		CAP = { w = 128, h = 128, into = 32 },
		parts = { bar = { 0, 512, lead = 5 }, arrows = { 512, 546 }, board = { 546, 794, keep = 60, middle = 21 },
			post = { 794, 802, lap = 4 }, cell = { 812, 1022, n = 5, right = 12 }, finish = { 1022, 1024 } } },
})

-- FLUSH: the frame without a portrait, which most of our windows have. Two kinds have the ring, by UI.Window's `corner`:
-- "centred" (nothing is near the ring) and "beside" (something is next to it) if the window is in LARGE, the windows
-- with a portrait in the classic game, by `is`. Blizzard's windows keep the frame they have.
local LARGE = { vendor = true, buyback = true, trainer = true, auction = true, bank = true, talk = true, mail = true,
	quests = true, group = true, professions = true, guild = true, spells = true, flight = true }
local function Over(base, own) return setmetatable(own, { __index = base }) end
local FLUSH = Over(FRAME, {
	LAYOUT = "ButtonFrameTemplateNoPortrait", MINIMIZABLE = "ButtonFrameTemplateNoPortraitMinimizable",
	BAR = Over(FRAME.BAR, { LEFT = PLAIN.BAR }),
	BG = Over(FRAME.BG, { LEFT = 8 }),
	UNDER = PLAIN.UNDER,
})
-- Returns the frame table for the housing h.
function FRAME.For(h)
	local owner = h and h.owner
	local window = owner and (owner.shyFoldFor or owner)
	if not window or window.shyWindow ~= true then return FRAME end
	local corner = window.shyCorner
	if corner == "centred" or (corner == "beside" and LARGE[window.shyIs]) then return FRAME end
	return FLUSH
end

-- Two strips across a window's top that Native.lua doesn't draw: the dark bar behind the title, which stops before the
-- close button, and the streaks below it, which replace nativeStreaks. LEFT, RIGHT, TOP: their insets.
local BAR = { ART = "classic title bar", LEFT = 2, RIGHT = 25, TOP = 3 }
local STREAKS = { ART = "classic streaks", LEFT = 2, RIGHT = 2, TOP = 21 }
-- Puts one of them on a texture. to, inset: the window and its insets. s: the frame's scale.
local function LayStrip(t, piece, to, inset, s)
	local info = Info(piece.ART)
	if not info then return end
	if not t.shyRect then Put(t, nil, info, 0, 1, 0, 1) end
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + piece.LEFT * s, -inset[2] - piece.TOP * s)
	t:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - piece.RIGHT * s, -inset[2] - piece.TOP * s)
	t:SetHeight(info.height * s)
	local w = to:GetWidth()
	if w and not issecretvalue(w) then Run(t, info, w / s) end
	UI.GameTint(t, UI.NATIVE_GROUND_LIT, LOOK)
	t:Show()
end
-- Shows one of them on a window of ours. key: the housing's field for the texture.
local function Strip(h, key, piece)
	local t = h[key]
	if not t then
		t = h.owner:CreateTexture(nil, "BACKGROUND", nil, -4)
		if Shy.Skin and Shy.Skin.Claim then Shy.Skin.Claim(t) end
		h[key] = t
	end
	LayStrip(t, piece, h.nativeTo, h.nativeInset, h.nativePortraitScale or 1)
end
-- For ShySkin, which draws the same strips on Blizzard's windows. Call LayStrip again when the window's width changes.
local NO_INSET = { 0, 0, 0, 0 }
FRAME.STRIPS = { STREAKS, BAR }
function FRAME.LayStrip(t, piece, to) LayStrip(t, piece, to, NO_INSET, 1) end
local function Bare(h)
	if h.classicBar then h.classicBar:Hide() end
	if h.classicStreaks then h.classicStreaks:Hide() end
end
-- Native.lua's textures to hide in the frame without a portrait.
local HIDDEN = { "nativePortraitBg", "nativePortrait", "nativeEmblem", "nativeTabardRim" }
local function Framed(h)
	local owner = h.owner
	return owner ~= nil and owner.shyWindow == true and (owner.shyLook == nil or owner.shyLook == h) and h.nativeTitle ~= nil
end
local function Finish(h)
	if not Framed(h) then return Bare(h) end
	if FRAME.For(h) == FLUSH then
		for _, key in ipairs(HIDDEN) do
			local t = h[key]
			if t then t:Hide() end
		end
	end
	if h.owner.shyFoldBody ~= nil or h.owner.shyBarless or not (h.nativeTo and h.nativeInset) then return Bare(h) end
	if h.nativeStreaks then h.nativeStreaks:Hide() end
	Strip(h, "classicBar", BAR)
	Strip(h, "classicStreaks", STREAKS)
end
do
	local dress, fit, undress = KIND.dress, KIND.fit, KIND.undress
	KIND.dress = function(h, ...)
		dress(h, ...)
		Finish(h)
	end
	KIND.fit = function(h, ...)
		fit(h, ...)
		Finish(h)
	end
	KIND.undress = function(h, ...)
		Bare(h)
		return undress(h, ...)
	end
	-- The height a window folds to: the ring has to fit in it. nil: the header's height.
	KIND.folded = function(h)
		if Framed(h) and h.owner.shyPortraitless ~= true and FRAME.For(h) == FRAME then return RING.UNDER end
	end
end

-- Buttons: the same as in Native, with the red ones' art from the classic files. Text is gold, white under the mouse
-- and gray when disabled. The last argument (quiet) shows no plate behind a button that is only text or a glyph until
-- you use it.
UI.KEY_MAKES[LOOK] = UI.GameKeyMake("classicButton", function(t, name)
	if not Info(name) then return t:SetAtlas(name, false, nil, true) end
	Bared(t, name)   -- GameKeyMake tints it
end, { rest = GOLD, lit = WHITE, off = GREY }, true)

-- For reading this look's art and layouts from outside.
UI.CLASSIC = { Info = Info, LAYOUTS = LAYOUTS, FRAME = FRAME, FLUSH = FLUSH, MENUS = MENUS, TIP = TIP, BOX = BOX, KIND = KIND }
