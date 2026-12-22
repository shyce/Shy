-- The retail look: the frame the modern game's windows wear, laid on ours as that game lays it on its own. Its metal
-- corners 75 a side round a 62 portrait, its title 6 under the window's top, its red buttons 24 a side at the top
-- right. It wears the native look's regions (Looks\Native.lua) and differs in what it lays on them: the modern game's
-- layouts and measures, and its art.
-- This client keeps that art in its files under the names its own art has, so a name gives this client's. Each piece
-- is drawn from its file by its rect instead (Data\RetailWindows.lua). An edge repeats by its coordinates: its file
-- holds one tile from side to side.
-- A piece on screen is bare, as that game's are. Only what it grounds itself has a ground here (HOUSE).
local UI = Shy.UI
local max, abs = math.max, math.abs

local DATA = Shy.RetailWindowArt or { art = {} }
local ART, SAME, SLICED = DATA.art, DATA.same or {}, DATA.slice or {}

-- Whether the game draws twice as large now: the larger drawing of a piece that has two.
local function Large()
	local R = Shy.Retail
	return R ~= nil and R.Large ~= nil and R.Large() == true
end

-- A drawing's files asked for once, as the look is first worn, so no piece is late when a window opens.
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

-- A piece by its name, as C_Texture.GetAtlasInfo tells one: its size on screen, its file and where it lies in it.
-- per: texels a unit. sheetW, sheetH: its file's size. One table a piece and size, kept.
local infos = { {}, {} }
-- A part of a piece as a piece of its own: PARTS[name] = { piece, left, top, right, bottom }, in the piece's units.
-- An end said before its start turns the part over.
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
			-- (The drawing at the size in use, else the one it has.)
			local d = piece[4]
			for i = 4, #piece do
				if piece[i][1] == size then d = piece[i] end
			end
			-- (same: this client's own name gives this art. run: a repeating piece's length along its run, in texels.
			-- sliced: drawn in nine parts by its margins.)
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

-- A piece of the frame worn: its file, cut to its rect (turned as `l, r, top, bottom` say), at its own size. One that
-- tiles wraps its file that way, and is told how far it runs once it is laid (Run).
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

-- An edge `length` units long: its file repeated along it at the art's own size, a whole file a tile.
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

-- The modern game's layouts (its NineSliceLayouts), by the names this client's have: each piece and how far from its
-- corner it stands.
local METAL = "UI-Frame-Metal-"
-- OUT: how far its right corners stand past the window's edge, and its foot corners under it.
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
-- The layouts a game window may wear, the commonest of two with the same corners first.
local LIKE = { "PortraitFrameTemplate", "PortraitFrameTemplateMinimizable", "ButtonFrameTemplateNoPortrait",
	"ButtonFrameTemplateNoPortraitMinimizable", "ButtonFrameTemplateNoPortraitLessPadding", "HeldBagLayout" }

-- Its measures, where they differ from this client's (PortraitFrameBaseTemplate and its close button):
--   the portrait 62 a side at (-5, 7), its mask 2 in at each side and 4 up from its foot
--   the title's top 6 under the window's, between 58 from the left and 24 from the right
--   the × 24 a side, 1 past the window's right edge at its top, the maximize the same beside it
--   what a window holds starts 60 down, where the game's inset does
-- N: a window under SMALL wears it smaller, so its corners never meet. BEND and STRAIGHT are read off the art: a
-- foot corner's rail and bend, and how far down each top corner its side runs straight.
-- STEEL: its frame's metal, the color of its edges' solid line. A piece on screen wears its line in it, and what of
-- ours stands in the game's chrome (a foot's strip, a glyph) is in it too: lit for a glyph, dark for a strip.
local STEEL = { 0.396, 0.384, 0.361 }
local CHROME = { metal = { 0.62, 0.61, 0.59 }, edge = STEEL, glyph = { 0.80, 0.79, 0.77 }, lit = { 1, 1, 1 },
	idle = { 0.52, 0.51, 0.49 }, strip = { 0.07, 0.07, 0.07, 0.9 } }
-- What fills the portrait: a picture the whole circle (ICON), a mark FOX of it in its own colors (PLAIN). And by what
-- a window is (its `is`), what the modern game shows in that window's portrait: someone's face (`unit`, and the art
-- beside it when no one is there), art (`file`, `atlas`), the picture the window says (`said`: a profession's), a
-- spec's icon and with none the class in its circle (`spec`), or your guild's tabard (`tabard`).
-- All fill the circle whole, as the game sets them. A window that is none of these shows its own picture.
-- One of the game's own windows is listed only where this client shows another picture in it than the modern game.
local BOOK = "Interface\\QuestFrame\\UI-QuestLog-BookIcon"
-- Your guild's tabard in the ring, as the modern game's guild window lays it: its cloth, its emblem (by its middle) and
-- its rim, each from the window's top left. The game paints them (SetLargeGuildTabardTextures).
local GUILD = "Interface\\GuildFrame\\GuildFrame"
local TABARD = {
	CLOTH = { file = GUILD, w = 60, h = 60, x = -5, y = 8, cut = { 0.63183594, 0.69238281, 0.61914063, 0.74023438 } },
	EMBLEM = { h = 64, x = 25, y = -23 },
	RIM = { file = GUILD, w = 60, h = 59, x = -5, y = 7, cut = { 0.63183594, 0.69238281, 0.74414063, 0.86523438 } },
}
local PORTRAIT = { SIZE = 62, X = -5, Y = 7, MASK_IN = { 2, 0, 2, 4 }, ICON = 1, FOX = 0.8, PLAIN = true,
	PICTURES = {
		vendor = { unit = "npc" }, trainer = { unit = "npc" }, auction = { unit = "npc" }, bank = { unit = "npc" },
		buyback = { file = "Interface\\MerchantFrame\\UI-BuyBack-Icon" },
		spells = { spec = true },
		talk = { unit = "npc", file = BOOK },
		mail = { file = "Interface\\MailFrame\\Mail-Icon" },
		quests = { file = BOOK },
		bags = { file = "Interface\\Icons\\INV_Misc_Bag_08" },
		flight = { file = "Interface\\Icons\\icon_petfamily_flying" },
		group = { atlas = "groupfinder-eye-frame" },
		journal = { file = "Interface\\EncounterJournal\\UI-EJ-PortraitIcon" },
		professions = { said = true },
		guild = { tabard = TABARD },
	} }
-- Its check box (MinimalCheckboxTemplate): 30 by 29, the box with the tick over it, each from the modern game's file.
-- The box itself is BOX a side inside that art.
local CHECK = { W = 30, H = 29, BOX = 24,
	PIECES = { box = "checkbox-minimal", tick = "checkmark-minimal", off = "checkmark-minimal-disabled" } }
function CHECK.Put(t, piece)
	local name = CHECK.PIECES[piece]
	local info = Info(name)
	-- (Whole: an atlas keeps a crop set before it.)
	if not info then return t:SetAtlas(name, false, nil, true) end
	t:SetTexture(info.file)
	t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
end
-- Its tabs along a top edge (PanelTopTabButtonTemplate), which a row of choices wears where each opens a page under
-- the row: a tab's two ends and
-- its middle, at rest and picked (`lit`). Each is that game's foot tab turned over, KEEP of its height shown from
-- the tab's foot up. ends, tall: the ends' widths and the art's height. LEFT, RIGHT: how far the ends stand past
-- the tab's own edges. WORDS: the middle of its words, up from the foot. APART: tabs stand this far apart. OVER:
-- the rest art again, added this strongly under the mouse. Words are the game's gold at rest, white when picked or
-- pointed at.
local TABS = { KEEP = 0.75, APART = 3, OVER = 0.4,
	rest = { left = "uiframe-tab-left", mid = "_uiframe-tab-center", right = "uiframe-tab-right",
		ends = { 35, 37 }, tall = 36, LEFT = -3, RIGHT = 7, WORDS = 8 },
	lit = { left = "uiframe-activetab-left", mid = "_uiframe-activetab-center", right = "uiframe-activetab-right",
		ends = { 35, 37 }, tall = 42, LEFT = -1, RIGHT = 8, WORDS = 12 },
	inks = { rest = { 1, 0.82, 0 }, lit = { 1, 1, 1 }, over = { 1, 1, 1 } } }
-- A tab's piece on a texture, turned over: from `l` to `r` of its width (0 to 1) and KEEP of its height. A piece one
-- texel wide is read at that texel's middle, so it draws out to any width.
function TABS.Put(t, name, l, r)
	local info = Info(name)
	local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	if info.width * info.per <= 1 then l, r = 0.5, 0.5 end
	t:SetTexture(info.file)
	t:SetTexCoord(u0 + (u1 - u0) * l, u0 + (u1 - u0) * r, v1, v1 - (v1 - v0) * TABS.KEEP)
end
-- One value picked from a few in a row, as its raid manager's role filters stand (CRFManagerFilterRoleButtonTemplate):
-- each choice a small dark button over its whole part, edge to edge with the next, the picked one lit. Its art by
-- state: at rest, under the mouse, held, picked. Words gold, white under the mouse.
local PICKS = { rest = "common-button-tertiary-normal-small", over = "common-button-tertiary-hover-small",
	down = "common-button-tertiary-pressed-small", lit = "common-button-tertiary-selected-small",
	inks = { rest = { 1, 0.82, 0 }, lit = { 1, 0.82, 0 }, over = { 1, 1, 1 } } }
-- A state's art on three textures, a left end, a middle and a right end, cut by the art's own margins. Answers the
-- ends' widths: they keep them at any width.
function PICKS.Put(parts, state)
	local info = Info(PICKS[state])
	local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local l, r = info.slice[1], info.slice[3]
	local a, b = u0 + (u1 - u0) * l / info.width, u1 - (u1 - u0) * r / info.width
	for i = 1, 3 do parts[i]:SetTexture(info.file) end
	parts[1]:SetTexCoord(u0, a, v0, v1)
	parts[2]:SetTexCoord(a, b, v0, v1)
	parts[3]:SetTexCoord(b, u1, v0, v1)
	return l, r
end
-- A tab down a window's side (LargeSideTabButtonTemplate): its art W by TALL on the tab's left edge, at rest, under
-- the mouse and picked. ICON: where a picture stands from the art's middle (X), and one that fills the tab: FILL
-- across, TRIM cut off each side. FACE: the art's inside, from its top left: x, y, w, h. A picture that fills is
-- seen through it. MASK: how far from the art's middle this client's tab mask stands for its cut corners to lie on
-- the face's.
local SIDE = { rest = "common-sidetab", over = "common-sidetab-hover", lit = "common-sidetab-selected",
	W = 45, TALL = 60, ICON = { X = -3, FILL = 50, TRIM = 0.03125 }, FACE = { 3, 8, 34, 44 }, MASK = -4 }
-- A menu's ground (MenuStyle1Mixin): its dark box with a fine line, cut in nine by the art's margins, ALPHA dense.
-- PAD: how far the line stands past the frame the rows fill, so they keep that game's room to it: left, top, right,
-- bottom. SHADE: how far the art's shadow reaches past its line.
-- Its rows (MenuVariants): `over` lights the row under the mouse, added over it. A rule is `divider`, `more` the arrow
-- of a row that opens a list, whose line laps the row's end by LAP. Words in `font`: white, a title gold, out of use
-- grey. A row that is on or off wears SQUARE, one picked of several ROUND: the box, and the tick `at` that point of
-- it when on. GAME: the game's own menus keep the game's rows, which are these, and get the ground alone.
local MENUS = { ground = "common-dropdown-bg", PAD = { 7, 2, 7, 3 }, SHADE = { 9, 6, 9, 12 }, ALPHA = 0.925,
	ACROSS = { "LEFT", "LEFT", "RIGHT", "RIGHT" }, DOWN = { "TOP", "TOP", "BOTTOM", "BOTTOM" },
	us = {}, vs = {}, xs = {}, ys = {},
	GAME = true, LAP = 1,
	over = "Interface\\QuestFrame\\UI-QuestTitleHighlight",
	divider = { file = "Interface\\Common\\UI-TooltipDivider-Transparent", tall = 13 },
	more = { file = "Interface\\ChatFrame\\ChatFrameExpandArrow", size = 16 },
	font = "GameFontHighlight", inks = { text = { 1, 1, 1 }, title = { 1, 0.82, 0 }, off = { 0.5, 0.5, 0.5 } },
	SQUARE = { box = "common-dropdown-ticksquare", tick = "common-dropdown-icon-checkmark-yellow", at = { "CENTER", 2, 1 } },
	ROUND = { box = "common-dropdown-tickradial", tick = "common-dropdown-icon-radialtick-yellow", at = { "TOPLEFT", 0, 0 } } }
-- A piece on a texture, whole, at its own size.
function MENUS.Art(t, name)
	local info = Info(name)
	if info and not info.same then
		t:SetTexture(info.file)
		t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
	else
		t:SetAtlas(name, false, nil, true)
	end
	if info then t:SetSize(info.width, info.height) end
end
-- A row's box and its tick, square or round. The tick stands on the box.
function MENUS.Tick(box, tick, round)
	local T = round and MENUS.ROUND or MENUS.SQUARE
	MENUS.Art(box, T.box)
	MENUS.Art(tick, T.tick)
	tick:ClearAllPoints()
	tick:SetPoint(T.at[1], box, T.at[1], T.at[2], T.at[3])
end
-- The ground on nine textures round `f`, a row at a time from the top left.
function MENUS.Put(nine, f)
	local info = Info(MENUS.ground)
	local s, pad, shade = info.slice, MENUS.PAD, MENUS.SHADE
	local us, vs, xs, ys = MENUS.us, MENUS.vs, MENUS.xs, MENUS.ys
	local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	us[1], us[2], us[3], us[4] = u0, u0 + (u1 - u0) * s[1] / info.width, u1 - (u1 - u0) * s[3] / info.width, u1
	vs[1], vs[2], vs[3], vs[4] = v0, v0 + (v1 - v0) * s[2] / info.height, v1 - (v1 - v0) * s[4] / info.height, v1
	local left, top, right, bottom = pad[1] + shade[1], pad[2] + shade[2], pad[3] + shade[3], pad[4] + shade[4]
	xs[1], xs[2], xs[3], xs[4] = -left, s[1] - left, right - s[3], right
	ys[1], ys[2], ys[3], ys[4] = top, top - s[2], s[4] - bottom, -bottom
	for row = 1, 3 do
		for col = 1, 3 do
			local t = nine[(row - 1) * 3 + col]
			t:SetTexture(info.file)
			t:SetTexCoord(us[col], us[col + 1], vs[row], vs[row + 1])
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", f, MENUS.DOWN[row] .. MENUS.ACROSS[col], xs[col], ys[row])
			t:SetPoint("BOTTOMRIGHT", f, MENUS.DOWN[row + 1] .. MENUS.ACROSS[col + 1], xs[col + 1], ys[row + 1])
			t:SetAlpha(MENUS.ALPHA)
		end
	end
end
-- A chooser's button, what opens a list (WowStyle1DropdownTemplate): the dark holder OUT past the button (left, top,
-- right, bottom), its ends kept by the art's margins, and the arrow button on the right end AT (x, y), by state.
-- Words in `font`, TEXT in from the left, ending ROOM short of the right end. (A few values all in sight wear `picks`.)
local DROP = { holder = "common-dropdown-textholder", OUT = { 8, 7, 8, 9 }, AT = { 1, -3 }, TEXT = 8, ROOM = 26,
	ARROWS = { rest = "common-dropdown-a-button", over = "common-dropdown-a-button-hover",
		down = "common-dropdown-a-button-pressed", downOver = "common-dropdown-a-button-pressedhover",
		open = "common-dropdown-a-button-open", off = "common-dropdown-a-button-disabled" },
	font = "GameFontHighlight", inks = { rest = { 1, 1, 1 }, off = { 0.5, 0.5, 0.5 } } }
-- The holder on three textures, a left end, a middle and a right end. Answers the ends' widths.
function DROP.Put(parts)
	local info = Info(DROP.holder)
	local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	local l, r = info.slice[1], info.slice[3]
	local a, b = u0 + (u1 - u0) * l / info.width, u1 - (u1 - u0) * r / info.width
	for i = 1, 3 do parts[i]:SetTexture(info.file) end
	parts[1]:SetTexCoord(u0, a, v0, v1)
	parts[2]:SetTexCoord(a, b, v0, v1)
	parts[3]:SetTexCoord(b, u1, v0, v1)
	return l, r
end
-- The arrow in a state (an ARROWS key).
function DROP.Arrow(t, state) MENUS.Art(t, DROP.ARROWS[state]) end
-- What a piece on screen wears, by kind (Looks\Native.lua's House). In the modern game what stands over the world
-- has no ground and no line: its minimap, its quests, its bars and its menu are bare. Only these have one:
--   chat     its chat: black under the lines, a quarter dense, none under the tabs
--            (alpha: how dense with the Background at 100, the look's own. A lower Background is that much fainter.)
--   tracker  its quests: the header's band alone, drawn 300 by 40 for a header 260 by 32
--   deck, drawer, meter   what stands in a column with the quests wears their band: the deck, the menu's drawer, the
--            damage and threat meters. Chosen, not that game's own: it ships its meter with a header bar of its own
--            (ui-damagemeters-header-bar) over a soft dark half as dense as its art (damagemeters-background). Here
--            the meter has no ground, whatever the Background: its rows keep their bars.
--   tip      a hover: the tooltip's frame (TooltipDefaultLayout) round its ground, in the tooltip's color
--   card     a notice, a chat bubble, what is read at a glance: the tooltip's frame round black
--   tool     a tool of ours it has no like of (arranging the screen): the meter's dark from under its soft top
-- IN: where a ground inside a frame starts. LEAST: the smallest piece its corners fit. A smaller one wears them smaller.
local TIP = "Tooltip-NineSlice-"
local TOOLTIP = {
	TopLeftCorner = { atlas = TIP .. "CornerTopLeft" }, TopRightCorner = { atlas = TIP .. "CornerTopRight" },
	BottomLeftCorner = { atlas = TIP .. "CornerBottomLeft" }, BottomRightCorner = { atlas = TIP .. "CornerBottomRight" },
	TopEdge = { atlas = "_" .. TIP .. "EdgeTop" }, BottomEdge = { atlas = "_" .. TIP .. "EdgeBottom" },
	LeftEdge = { atlas = "!" .. TIP .. "EdgeLeft" }, RightEdge = { atlas = "!" .. TIP .. "EdgeRight" },
	IN = 3, LEAST = 14,
}
-- The meter's dark is 154 by 148: whole from its row 50 down, its rim and round corners in its last 8 rows and
-- columns. Its foot corners, turned over, are a top's.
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
-- (rim: its frame is the ground's own edge, in the ground's color and as dense.)
local BLACK = { 0, 0, 0 }
local CARD = { layout = TOOLTIP, fill = BLACK }
local HEADED = { band = "ui-questtracker-primary-objective-header", wide = 300 / 260, tall = 40 / 32 }
-- The meter in a column wears the quests' header and no ground. Alone it has that game's ground for it, half as dense
-- as the Background, and a section's header ("Errands"): no curl, its line fading out inside either side.
local METERED = { band = HEADED.band, wide = HEADED.wide, tall = HEADED.tall,
	alone = { band = "ui-questtracker-secondary-objective-header", tall = 30 / 26, ground = METER, alpha = 0.5 } }
local HOUSE = {
	piece = {},
	bars = {},
	tip = { layout = TOOLTIP, veil = true, center = TIP .. "Center", color = "TOOLTIP_DEFAULT_BACKGROUND_COLOR" },
	card = CARD,
	by = {
		meter = METERED, deck = HEADED, drawer = HEADED,
		chat = { fill = BLACK, alpha = 0.25, under = true },
		tracker = HEADED,
		-- (Its minimap: the plaque under the zone's name and the clock, black at 72 of 255. Nothing round the map.)
		minimap = { band = BLACK, bandAlpha = 72 / 255 },
		bubble = CARD,
		tool = { layout = SOFT, fill = BLACK, rim = true },
	},
}
-- The character window as the modern game draws it (its CharacterFrame.xml and PaperDollFrame.xml), for this client's
-- wider one. Sizes are that game's. A picture given more room than its own is scaled whole, never stretched.
local DOLL = { PARTS = "Interface\\CharacterFrame\\Char-Paperdoll-Parts", TABS_ART = "Interface\\PaperDollInfoFrame\\PaperDollSidebarTabs" }
-- Its stats: a section's header, the line behind every other row at 0.3, the class's picture under them.
DOLL.STATS = { head = "ui-character-info-title", line = "ui-character-info-line-bounce", faint = 0.3,
	class = "ui-character-info-%s-bg" }
-- The line under the title wears this font. No light of ours falls under the title bar.
DOLL.LEVEL, DOLL.LIGHT = "GameFontNormalSmall2", false
-- Its two insets stand IN from the window's sides and foot, GAP apart. What an inset holds starts CONTENT inside it.
DOLL.INSET = { IN = 4, GAP = 1, CONTENT = 3 }
-- Behind the model: W by H of the race's picture from (X, Y), greyed, under black by race. Its border stands SLOTS from
-- the gear either side, TOP under the inset's top and FOOT over the weapons, the picture IN inside it.
-- The border: a corner SIZE a side by its tex coords, an edge THICK across, one out past the corners (OUT).
DOLL.MODEL = { W = 231, H = 320, X = 44, Y = 2560 / 255, SLOTS = 5, TOP = 4, FOOT = 4, IN = 2,
	DARK = { BLOODELF = 0.8, NIGHTELF = 0.6, SCOURGE = 0.3, TROLL = 0.6, ORC = 0.6, WORGEN = 0.5, GOBLIN = 0.6, other = 0.7 },
	BORDER = { SIZE = 7, THICK = 5, OUT = 1,
		ACROSS = "Interface\\CharacterFrame\\Char-Paperdoll-Horizontal", DOWN = "Interface\\CharacterFrame\\Char-Paperdoll-Vertical",
		TOPLEFT = { 0.40625, 0.43359375, 0.8046875, 0.859375 }, TOPRIGHT = { 0.40625, 0.43359375, 0.734375, 0.7890625 },
		BOTTOMLEFT = { 0.40625, 0.43359375, 0.6640625, 0.71875 }, BOTTOMRIGHT = { 0.40625, 0.43359375, 0.59375, 0.6484375 },
		TOP = { 0.5, 0.8125 }, BOTTOM = { 0.0625, 0.375 }, LEFT = { 0.0625, 0.375 }, RIGHT = { 0.5, 0.8125 } } }
-- The stone seat behind a gear slot SLOT a side, by where the slot stands: its size, its corner on the slot's and how
-- far out, its tex coords. Seats meet where slots stand ROOM apart. Further apart, a seat is cut at its `run` texel
-- (a row going down, a column going across: the straight middle of its rails, behind the icon) and that texel is
-- drawn out over SHARE of the rest, so the bar and studs at its end keep their size and stand in the gap's middle.
-- A slot on a seat wears `tile` (the slot's options). `ends`: the caps before the first weapon's seat and after the
-- last one's.
DOLL.SEATS = { SLOT = 37, ROOM = { down = 4, across = 5 }, SHARE = 0.5, tile = { style = "native", well = false },
	left = { 49, 44, "TOPLEFT", -4, 0, { 0.20703125, 0.3984375, 0.59375, 0.9375 }, run = { "down", 20 } },
	right = { 50, 44, "TOPRIGHT", 4, 0, { 0.00390625, 0.19921875, 0.59375, 0.9375 }, run = { "down", 20 } },
	foot = { 42, 53, "TOPLEFT", -4, 8, { 0.671875, 0.8359375, 0.0078125, 0.421875 }, run = { "across", 20 } },
	ends = { first = { 6, 54, "TOPRIGHT", { 0.70703125, 0.73046875, 0.4375, 0.859375 } },
		last = { 7, 54, "TOPLEFT", { 0.671875, 0.69921875, 0.4375, 0.859375 } } } }
-- The buttons over the model: the game's own tile in this art, up and down.
DOLL.CONTROLS = { up = "common-button-square-gray-up", down = "common-button-square-gray-down" }
-- A small tab over the stats, W by H: each piece's size, its point on the tab's and how far from it, its tex coords.
-- The plate is cut lower in the art while its page is open; the cover and the light show while it is not.
-- A tab that shows a face holds it smaller (`face`), inside the open plate's ring, cut as the last four say.
-- The ornaments stand at the row's two ends, AWAY from the first and the last tab.
DOLL.TABS = { W = 33, H = 35,
	plate = { 50, 43, "BOTTOMLEFT", -9, -2, { 0.015625, 0.796875, 0.61328125, 0.78125 }, open = { 0.015625, 0.796875, 0.7890625, 0.95703125 } },
	icon = { 33, 35, "BOTTOM", 1, -2 },
	face = { 29, 31, "BOTTOM", 1, 0, { 0.109375, 0.890625, 0.09375, 0.90625 } },
	cover = { 34, 19, "BOTTOM", 0, 0, { 0.015625, 0.546875, 0.11328125, 0.1875 } },
	light = { 31, 31, "TOPLEFT", 2, -3, { 0.015625, 0.5, 0.1953125, 0.31640625 } },
	ends = { left = { 28, 11, { 0.015625, 0.453125, 0.00390625, 0.046875 }, AWAY = 3 },
		right = { 28, 13, { 0.015625, 0.453125, 0.0546875, 0.10546875 }, AWAY = 2 } } }
local FRAME = {
	plain = true, own = true, small = false,
	LINE = CHROME.metal,
	HOUSE = HOUSE,
	LAYOUT = "PortraitFrameTemplate", MINIMIZABLE = "PortraitFrameTemplateMinimizable", LIKE = LIKE,
	N = { SMALL = 136, BEND = 13, STRAIGHT = { default = 57, ["ui-frame-metal-cornertopleft"] = 43,
		["ui-frame-portraitmetal-cornertopleft"] = 72, ["ui-frame-portraitmetal-cornertopleftsmall"] = 59 } },
	PORTRAIT = PORTRAIT,
	TITLE = { TOP = 6 },
	BAR = { MID = 12, LEFT = PORTRAIT.X + PORTRAIT.SIZE + 7 },
	CLOSE = { SIZE = 24, X = 1, Y = 0 },
	UNDER = 60,
	-- (Its frame's line, read off its art: 6 in from a right corner's edge and 5 up from a foot corner's. The ground
	-- ends under it.)
	BG = { RIGHT = 6, FOOT = 5 },
	-- (The flat ground: under its options window too, where SettingsFrameTemplate has it, from 18 under the top and 3 in
	-- at the right and the foot. Its foot's corners are rounded.)
	FLAT = { IS = { bags = true, loot = true, settings = true }, AT = { settings = { TOP = 18, RIGHT = 1, FOOT = 1 } },
		ROUND = { "uiframebackground-nineslice-cornerbottomleft", "uiframebackground-nineslice-cornerbottomright" } },
	DOLL = DOLL,
	Layout = function(name) return LAYOUTS[name] end,
	Info = Info,
	Put = Put,
	Run = Run,
}

UI.GameFrame("retail", FRAME, {
	name = "Retail",
	words = "The modern game's window frame, its round portrait and its red buttons, on every window of yours.",
	short = "The modern game's windows",
	options = {},
	-- (Nothing in this client's bronze: its chrome, its foot and our rings in its steel.)
	chrome = function() return "steel" end,
	chromeColors = { steel = CHROME, bronze = CHROME, silver = CHROME },
	foot = { fill = CHROME.strip, fillA = CHROME.strip[4], rule = CHROME.edge, ruleA = 0.6 },
	metal = CHROME.metal,
	check = CHECK,
	tabs = TABS,
	picks = PICKS,
	sideTabs = SIDE,
	menu = MENUS,
	drop = DROP,
	-- (An empty bag slot is the slot's own art, as the modern game's bags have it.)
	bagPicture = false,
	-- (Its item button masks its frame and icon, corners rounded. The game's own bags wear the same button.)
	slotMask = "Interface\\Common\\common-iconmask",
	gameBags = "bag",
	bankSlot = "bag",   -- (the modern bank's slots are its bags' own)
	-- (A page's title and a section's header in the colors of its options' own: SettingsListTemplate's title and
	-- SettingsListSectionHeaderTemplate's.)
	heads = { lead = "GameFontHighlightHuge", header = "GameFontHighlightLarge" },
	-- (No line of ours under a head: that game's has none, or its band's own rule.)
	line = function() return {} end,
	-- (Its grounds are that game's own at a whole Background. Words over the world wear a shadow, as its do.)
	strength = 100,
	text = "shadow",
	-- (Its minimap: the zone's name in the color the game gives it, the time white, the day on the calendar's page,
	-- its own tracking glass, no line of ours round the map.)
	minimap = {
		zone = "game", clock = { 1, 1, 1 }, line = false,
		calendar = { up = "ui-hud-calendar-%d-up", over = "ui-hud-calendar-%d-mouseover", w = 21, h = 19 },
		tracking = { up = "ui-hud-minimap-tracking-up", over = "ui-hud-minimap-tracking-mouseover", w = 16, h = 15 },
	},
	-- (Pieces of the game's it wears under another of the client's names: the middle of the main bar's dividers.)
	gameNames = {
		["!UI-HUD-ActionBar-Frame-Divider-ThreeSlice-Center"] = "!ui-hud-actionbar-frame-divider-bordercenter",
	},
	-- (Its bar ends, as its end caps stand: 104.5 by 98, 9 in over the bar's end. A wyvern for the Horde.)
	ends = { w = 104.5, h = 98, into = 9,
		Horde = { left = "ui-hud-actionbar-wyvern-left", right = "ui-hud-actionbar-wyvern-right" } },
	-- (The client's frames round the menu and the bags are put away: the modern game draws none. In a row with the main
	-- bar both wear the main bar's.)
	barFrames = false, ownBarFrames = true,
})

-- The frame with the small ring, as the modern game's bags wear it (HeldBagLayout): the portrait 36 a side at (-4, 1),
-- the title from 35. What a window holds starts right under the ring, 38 down. BAR.LEFT: where the bar's words
-- begin, as far past the ring's metal as the large one's.
-- A window of ours wears this one. It keeps the large ring when it says what stands at that corner (UI.Window's
-- `corner`): "beside", something of its own beside the ring, in a window the modern game rings large (LARGE, by what
-- the window is); or "centred", its content in the middle, clear of the ring. One of the game's own keeps the game's.
local RING = { SIZE = 36, X = -4, Y = 1, TITLE = 35, BAR = 43, UNDER = 3,
	LARGE = { vendor = true, buyback = true, trainer = true, auction = true, bank = true, talk = true, mail = true,
		quests = true, group = true, journal = true, professions = true, guild = true, spells = true, flight = true } }
-- A tabard laid for the large ring, for this one: as far from the ring's corner, by the ring's size.
local function Shrunk(T, to)
	local k = to.SIZE / PORTRAIT.SIZE
	local out = {}
	for name, part in pairs(T) do
		local p = {}
		for key, value in pairs(part) do p[key] = value end
		p.x, p.y = to.X + (part.x - PORTRAIT.X) * k, to.Y + (part.y - PORTRAIT.Y) * k
		p.w, p.h = part.w and part.w * k, part.h and part.h * k
		out[name] = p
	end
	return out
end
local function Over(base, own) return setmetatable(own, { __index = base }) end
local SMALL = Over(FRAME, {
	small = true, LAYOUT = "HeldBagLayout",
	PORTRAIT = Over(PORTRAIT, { SIZE = RING.SIZE, X = RING.X, Y = RING.Y,
		PICTURES = Over(PORTRAIT.PICTURES, { guild = { tabard = Shrunk(TABARD, RING) } }) }),
	TITLE = Over(FRAME.TITLE, { LEFT = RING.TITLE }),
	BAR = Over(FRAME.BAR, { LEFT = RING.BAR }),
	UNDER = RING.SIZE - RING.Y + RING.UNDER,
})
-- The frame one window wears: `h`, its housing.
function FRAME.For(h)
	local owner = h and h.owner
	local window = owner and (owner.shyFoldFor or owner)
	if not window or window.shyWindow ~= true then return FRAME end
	local corner = window.shyCorner
	if corner == "centred" or (corner == "beside" and RING.LARGE[window.shyIs]) then return FRAME end
	return SMALL
end

-- Its buttons: the game's own make, the red buttons (the ×, the maximize) drawn from the modern game's files. A
-- button's words as UIPanelButtonTemplate letters them: gold, white under the mouse, grey out of use. Quiet: words or
-- a glyph with no button of their own (a label over the map, a tool in a strip) stand alone until they are in use.
UI.KEY_MAKES.retail = UI.GameKeyMake("retailButton", function(t, name)
	local info = Info(name)
	if not info then return t:SetAtlas(name, false, nil, true) end
	t:SetTexture(info.file)
	t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
end, { rest = { 1, 0.82, 0 }, lit = { 1, 1, 1 }, off = { 0.5, 0.5, 0.5 } }, true)

-- For the family's checks: a piece's art, and the layouts.
UI.RETAIL = { Info = Info, LAYOUTS = LAYOUTS, FRAME = FRAME, SMALL = SMALL }
