-- The Forever look: windows, menus and HUD pieces as this client draws them. It uses the code in Looks\Native.lua.
-- All its art is in this client's atlases, so every piece is set by name. HUD pieces have no frame or background, except
-- the ones the game gives one (HOUSE).
local UI = Shy.UI
local max, min = math.max, math.min
local LOOK = "forever"

-- Info(atlas) returns C_Texture.GetAtlasInfo's answer with the fields UI.GameControls needs, or nil if there's no such
-- atlas. same: a texture can be set to it by name. The tables are cached; false: no such atlas. This art has one file
-- for every screen size, so the cache never goes out of date.
local infos = {}
local UNCUT = { 0, 0, 0, 0 }
local function Info(atlas)
	if not atlas then return nil end
	local info = infos[atlas]
	if info == nil then
		local a = C_Texture.GetAtlasInfo(atlas)
		info = false
		if a then
			local raw, cut = a.rawSize, a.sliceData
			info = { width = a.width, height = a.height, file = a.file or a.filename, same = true,
				leftTexCoord = a.leftTexCoord, rightTexCoord = a.rightTexCoord, topTexCoord = a.topTexCoord,
				bottomTexCoord = a.bottomTexCoord, tilesHorizontally = a.tilesHorizontally, tilesVertically = a.tilesVertically,
				per = raw and raw.x > 0 and raw.x / a.width or 1,
				slice = cut and { cut.marginLeft, cut.marginTop, cut.marginRight, cut.marginBottom } or UNCUT }
		end
		infos[atlas] = info
	end
	return info or nil
end

local CONTROLS = UI.GameControls(LOOK, Info)
local BRONZE = UI.NATIVE.BRONZE

-- The portrait, title and close button, from PortraitFrameBaseTemplate and this client's
-- UIPanelCloseButtonDefaultAnchorsMixin:
--   the portrait is 62 wide at (-5, 7). Its mask is 2 in at each side and 4 up from the bottom
--   the title's top is 6 below the window's
--   content starts 60 down, like the inset there
-- The close button's size and place are Native's already. PLAIN: our fox isn't tinted.
local PORTRAIT = { SIZE = 62, X = -5, Y = 7, MASK_IN = { 2, 0, 2, 4 }, ICON = 1, FOX = 0.8, PLAIN = true,
	PICTURES = setmetatable({ spells = { book = true, spec = true } }, { __index = UI.GAME_PICTURES }) }

-- The scroll bar, from MinimalScrollBar.
--   GAP     from an arrow to the track
--   SHORT   the shortest thumb
--   thumb   its three pieces from top to bottom, at rest and under the mouse
local SCROLL = { field = "foreverScroll", K = 1, LEAST = 14, BLEND = "BLEND", GAP = 8, SHORT = 23 }
do
	local BAR, THUMB = "minimal-scrollbar-", "minimal-scrollbar-small-thumb-"
	for side, tip in pairs({ up = "top", down = "bottom" }) do
		local art = BAR .. "arrow-" .. tip
		SCROLL[side] = { rest = art, down = art .. "-down", off = art, lit = art .. "-over" }
	end
	SCROLL.thumb = { [false] = { THUMB .. "top", THUMB .. "middle", THUMB .. "bottom" },
		[true] = { THUMB .. "top-over", THUMB .. "middle-over", THUMB .. "bottom-over" } }
	local TRACK = { BAR .. "track-top", "!" .. BAR .. "track-middle", BAR .. "track-bottom" }
	function SCROLL.Size(name)
		local info = Info(name)
		return info and info.width or 0, info and info.height or 0
	end
	function SCROLL.Put(t, name, off)
		t:SetAtlas(name, false, nil, true)
		UI.GameTint(t, 1, LOOK, off)
		if off then t:SetDesaturated(true) end   -- UI.GameTint only does it for a tint
	end
	-- Three textures in a column: the ends keep their size, the middle fills what's between.
	local function Column(area, sub, names)
		local top, mid, foot = area:CreateTexture(nil, "ARTWORK", nil, sub), area:CreateTexture(nil, "ARTWORK", nil, sub),
			area:CreateTexture(nil, "ARTWORK", nil, sub)
		for i, t in ipairs({ top, mid, foot }) do
			SCROLL.Put(t, names[i])
			if t ~= mid then t:SetSize(SCROLL.Size(names[i])) end
		end
		mid:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
		mid:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT")
		return { top, mid, foot }
	end
	function SCROLL.Make(s, area)
		local track, thumb = Column(area, 1, TRACK), Column(area, 2, SCROLL.thumb[false])
		track[1]:SetPoint("TOP", s.up, "BOTTOM", 0, -SCROLL.GAP)
		track[3]:SetPoint("BOTTOM", s.down, "TOP", 0, SCROLL.GAP)
		thumb[1]:SetPoint("TOP", s.up, "BOTTOM", 0, -SCROLL.GAP)
		thumb[3]:SetPoint("BOTTOM", thumb[1], "TOP", 0, -SCROLL.SHORT)
		s.pieces, s.over, s.thin = thumb, false, s.thumb:GetWidth()
		return { track[1], track[2], track[3], thumb[1], thumb[2], thumb[3] }
	end
	function SCROLL.Lay(s, view, far, at)
		local thumb = s.pieces
		local room = max(0, view - 2 * (s.up:GetHeight() + SCROLL.GAP))
		local tall = min(room, max(SCROLL.SHORT, room * view / (view + far)))
		-- The slim thumb gets wider under the mouse.
		local over = s.thumb:GetWidth() > s.thin
		if s.over ~= over then
			s.over = over
			for i, name in ipairs(SCROLL.thumb[over]) do SCROLL.Put(thumb[i], name) end
			s.tall = nil   -- a new atlas needs its crop again
		end
		if s.tall ~= tall then
			s.tall = tall
			thumb[3]:SetPoint("BOTTOM", thumb[1], "TOP", 0, -tall)
			-- The middle isn't stretched: it shows as much of its art as fits, like the game's.
			local _, top = SCROLL.Size(SCROLL.thumb[over][1])
			local _, whole = SCROLL.Size(SCROLL.thumb[over][2])
			thumb[2]:SetTexCoord(0, 1, 0, whole > 0 and min(1, max(0, tall - 2 * top) / whole) or 1)
		end
		local off = (room - tall) * at   -- from the track's top to the thumb's
		if s.off ~= off then
			s.off = off
			thumb[1]:SetPoint("TOP", s.up, "BOTTOM", 0, -SCROLL.GAP - off)
		end
	end
end

-- The housings of HUD pieces (see House in Looks\Native.lua). The game's action bars, quests, chat and menu have no
-- background or frame. These differ:
--   tip, card      tooltips and notices: TooltipDefaultLayout over our fill (veil), because the game's background alone
--                  is more see-through than UI.GROUND.tip allows
--   meter          the band of the game's damage meter
--   deck, drawer   the band of the "All Objectives" header. Its art is 300 by 40 for a header of 260 by 32
--   tracker        the band of the "Quests" header: 300 by 30 for 260 by 26
--   minimap        a dark band behind the square map's zone name and clock
local TIP = "Tooltip-NineSlice-"
local TOOLTIP = {
	TopLeftCorner = { atlas = TIP .. "CornerTopLeft" }, TopRightCorner = { atlas = TIP .. "CornerTopRight" },
	BottomLeftCorner = { atlas = TIP .. "CornerBottomLeft" }, BottomRightCorner = { atlas = TIP .. "CornerBottomRight" },
	TopEdge = { atlas = "_" .. TIP .. "EdgeTop" }, BottomEdge = { atlas = "_" .. TIP .. "EdgeBottom" },
	LeftEdge = { atlas = "!" .. TIP .. "EdgeLeft" }, RightEdge = { atlas = "!" .. TIP .. "EdgeRight" },
	IN = 3, LEAST = 14,
}
local GROUND, TINT = TIP .. "Center", "TOOLTIP_DEFAULT_BACKGROUND_COLOR"
local CARD = { layout = TOOLTIP, veil = true, center = GROUND, color = TINT }
local HEADED = { band = "ui-questtracker-primary-objective-header", wide = 300 / 260, tall = 40 / 32 }
local HOUSE = {
	piece = {},
	bars = {},
	tip = CARD,
	card = CARD,
	by = {
		meter = { band = "ui-damagemeters-header-bar" }, deck = HEADED, drawer = HEADED,
		tracker = { band = "ui-questtracker-secondary-objective-header", wide = 300 / 260, tall = 30 / 26 },
		chat = {},
		minimap = { band = { 0, 0, 0 }, bandAlpha = 72 / 255, ringed = {} },
		bubble = CARD, tool = CARD,
		-- The art of the zone name's button over the minimap.
		info = { plate = { look = LOOK, art = "ui-hud-minimap-header-button", ends = { 12, 12 }, tall = 23 }, alpha = 1 },
	},
}

-- The window frame for UI.GameFrame, which lists the fields. BEND and STRAIGHT are measured on the art.
local FRAME = {
	UNTINT = true, small = false, REST = { bronze = true },
	LINE = BRONZE.metal,
	HOUSE = HOUSE,
	LAYOUT = "PortraitFrameTemplate", MINIMIZABLE = "PortraitFrameTemplateMinimizable",
	N = { BEND = 16, STRAIGHT = { default = 43, ["ui-frame-portraitmetal-cornertopleft"] = 70,
		["ui-frame-portraitmetal-cornertopleftsmall"] = 56 } },
	PORTRAIT = PORTRAIT,
	TITLE = { TOP = 6 },
	BAR = { MID = 12, LEFT = PORTRAIT.X + PORTRAIT.SIZE + 7, LIFT = 2.5 },
	UNDER = 60,
	-- The options window is flat too, as in SettingsFrameTemplate. There the background starts 18 below the top and ends
	-- 3 in from the window's right and bottom. RIGHT and FOOT are what that adds to the rock's.
	FLAT = { IS = { bags = true, loot = true, settings = true }, AT = { settings = { TOP = 18, RIGHT = 1, FOOT = 1 } },
		ROUND = { "uiframebackground-nineslice-cornerbottomleft", "uiframebackground-nineslice-cornerbottomright" } },
	Info = Info,
}

-- The default minimap (`game = true`). ShySkin's Face.lua describes the fields of `face`, its Minimap.lua `zone`. The
-- sizes and offsets are from Blizzard_Minimap: Minimap.xml, MinimapZoneTextButton.xml and DielFrame.
local MAP = { zone = "game", stand = { x = -8, y = -19 } }
MAP.face = {
	look = LOOK, game = true, across = 198,
	ring = { art = "ui-hud-minimap-frame", w = 253, h = 253, x = 0, y = 0 },
	header = 30,
	dial = { x = 55, y = 86 },
	coords = -18,
	bar = { wide = 240, ends = 39, least = 152, cap = 12, scale = 1.15, mail = -24.5 },
	name = { x = 8, y = -1, room = 48, bare = 20, free = 44, words = { font = "GameFontHighlight" } },
	queue = { at = { x = -68, y = -68 } },
	foot = 19,
	rim = {},
}

-- The look's card in the picker (SCREEN in UI\Panels.lua explains the fields). The files are this client's.
local UF = "UI-HUD-UnitFrame-Player-"
local CARD_ART = setmetatable({}, { __index = function(_, atlas)
	local i = Info(atlas)
	return i and { i.file, i.leftTexCoord, i.rightTexCoord, i.topTexCoord, i.bottomTexCoord, i.width, i.height } or nil
end })
local SCREEN = { tall = 64, art = function() return CARD_ART end,
	land = { file = 131847, left = 0.03, right = 0.97, top = 0.275, bottom = 0.79, across = 2.43 },
	frame = { style = LOOK, k = 0.44, x = 4, y = 4,
		-- Your frame, with its level circle as `corner`.
		unit = { atlas = "Player", frame = { 232, 100 }, box = { 22, 17.5, 189, 64 },
			health = { 87, 124, y = 43, h = 20, mask = { UF .. "PortraitOn-Bar-Health-Mask", -2, 6, h = 32 } },
			power = { 87, 124, y = 61, h = 10, mask = { UF .. "PortraitOn-Bar-Mana-Mask", -2, 2, w = 128 } },
			portrait = { 24, 19, 60, UF .. "Portrait-Mask" },
			corner = { "UI-HUD-UnitFrame-SmallCircle", 13, 54 } } },
	map = { across = 28, x = 0, y = 0,
		face = { across = MAP.face.across, ring = MAP.face.ring },
		Alliance = { file = 204454, left = 0.6, right = 0.9, top = 0.5, bottom = 0.8 },
		Horde = { file = 208335, left = 0.62, right = 0.92, top = 0.28, bottom = 0.58 } },
	-- The bar and its gryphons stand on the foot of the screen, as in the game.
	bar = { k = 0.36, foot = 2, trim = 30, least = 3, drop = 1 } }

-- Our action buttons, with the sizes from ActionButtonTemplate.xml (buttonFace in UI\Looks.lua).
-- pager is ActionBarPageNumber in MainActionBar.xml: a w by h frame with its bottom right corner at x, y from the main
-- bar's bottom left. Both arrows are `button` in size, `step` above and below its middle. Each arrow's art is an atlas
-- name without its state ("up", "down", "mouseover"). It gets smaller with the buttons but never larger. `level` is the
-- frame level of its parent, which keeps it above the gryphon (level 100).
local BUTTONS = {
	crop = 0,
	gloss = false,
	sweep = { inset = 3, charge = 2, color = { 0, 0, 0, 0.64 } },
	pushedLayer = "OVERLAY",
	pager = { level = 100, w = 18, h = 34, x = -4, y = 9, button = { 17, 14 }, step = 10,
		words = { font = "GameFontNormal", w = 17, h = 10, x = -1 },
		forward = "ui-hud-actionbar-pageuparrow-", back = "ui-hud-actionbar-pagedownarrow-" },
}

UI.GameFrame(LOOK, FRAME, {
	name = "Forever",
	words = "The window frame, round portrait and red buttons you know, on all your windows.",
	short = "The game as you know it",
	steel = BRONZE,
	check = CONTROLS.check,
	tabs = CONTROLS.tabs,
	picks = CONTROLS.picks,
	minimap = MAP,
	menu = CONTROLS.menu,
	drop = CONTROLS.drop,
	scroll = UI.GameScroll(SCROLL),
	searchArt = true,
	buttonFace = BUTTONS,
	auraSlot = "none",
	-- A page's title and its section headers have the fonts of SettingsListTemplate and SettingsListSectionHeaderTemplate.
	heads = { lead = "GameFontHighlightHuge", header = "GameFontHighlightLarge" },
	-- The game has no line under a header (or it's in the band's art), and none between two joined pieces.
	line = function() return {} end,
	separator = false,
	-- The Background setting that shows this art as the game does.
	strength = 100,
	text = "shadow",
	-- The art at the main bar's ends, at the size of its end caps. into: how far it overlaps the bar.
	ends = { w = 154, h = 95, into = 30,
		Horde = { left = "ui-hud-actionbar-wyvern-left", right = "ui-hud-actionbar-wyvern-right" } },
	card = SCREEN,
})
local SMALL = UI.GameRings(FRAME)

-- Buttons: the same as in Native, with UIPanelButtonTemplate's text colors: gold, white under the mouse, gray when
-- disabled. The last argument (quiet) shows no plate behind a button that is only text or a glyph until you use it.
UI.KEY_MAKES.forever = UI.GameKeyMake("foreverButton", function(t, name) t:SetAtlas(name) end,
	{ rest = { 1, 0.82, 0 }, lit = { 1, 1, 1 }, off = { 0.5, 0.5, 0.5 } }, true)

-- For reading this look's art and frames from outside.
UI.FOREVER = { Info = Info, FRAME = FRAME, SMALL = SMALL }
