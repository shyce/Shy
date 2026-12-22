-- The native look: the frame the game's windows wear (the character window, the bags, the group finder), laid on our
-- windows as the game lays it on its own: its round portrait at the top left (the window's mark in it), its title in
-- the title bar. Its pieces and their offsets are read from the game's own layout (NineSliceUtil's
-- PortraitFrameTemplate, with this client's adjustments already in it), its background, portrait and title stand as
-- PortraitFrameTexturedBaseTemplate stands them, and its buttons and × are the game's (UI.KEY_MAKES.native), a plate
-- (a card, a well) the game's inset.
-- A window's head is the title bar, at the bar's own height: its words, tabs and buttons stand on the bar's dark, past
-- the portrait (UI.HeadBand). What the window holds starts under the portrait, as in the game's windows.
-- Nothing of it is ours, so a window of ours stands beside one of the game's as its twin. A piece on screen (chat, the
-- meter, a hover) wears a thin line of ours, drawn white and lit in the look's metal. Inside it, cut at its corners,
-- the piece stands on the game's ground: the rock under the dark of the game's damage meter, its title band along the
-- head. A window too small for the frame wears it smaller.
local UI = Shy.UI
local floor, max, min = math.floor, math.max, math.min

-- The game's frame with the small portrait its bags wear (HeldBagLayout: the corner's ring sized for a 36 portrait); a
-- window with a maximize takes the top right corner of the minimizable layout, its socket for two.
local LAYOUT, MINIMIZABLE = "HeldBagLayout", "PortraitFrameTemplateMinimizable"
-- The pieces, in NineSlice's order: its name in the layout, ours, the corner it stands on (corners), or the two pieces
-- it runs between and their points (edges).
local CORNERS = {
	{ piece = "TopLeftCorner", key = "nativeTL", point = "TOPLEFT" },
	{ piece = "TopRightCorner", key = "nativeTR", point = "TOPRIGHT", flipX = true },
	{ piece = "BottomLeftCorner", key = "nativeBL", point = "BOTTOMLEFT", flipY = true },
	{ piece = "BottomRightCorner", key = "nativeBR", point = "BOTTOMRIGHT", flipX = true, flipY = true },
}
local EDGES = {
	{ piece = "TopEdge", key = "nativeTop", a = "nativeTL", b = "nativeTR", point = "TOPLEFT", rel = "TOPRIGHT" },
	{ piece = "BottomEdge", key = "nativeBottom", a = "nativeBL", b = "nativeBR", point = "BOTTOMLEFT", rel = "BOTTOMRIGHT", flipY = true },
	{ piece = "LeftEdge", key = "nativeLeft", a = "nativeTL", b = "nativeBL", point = "TOPLEFT", rel = "BOTTOMLEFT" },
	{ piece = "RightEdge", key = "nativeRight", a = "nativeTR", b = "nativeBR", point = "TOPRIGHT", rel = "BOTTOMRIGHT", flipX = true },
}
-- The template's background: the rock tiled from (2, -21) to (-2, 2), its streaks along the top of it from (6, -21).
-- The ground ends under the frame's metal on each side. The metal stands LEFT in from a left corner's outer edge,
-- RIGHT from a right one's and FOOT up from a foot one's (read off the art), so the ground goes as far in as the
-- layout's corners stand out: 2 on each side with a portrait, 7 from the left without one, as the game's own windows
-- have it (ButtonFrameTemplate_UpdateAnchors).
local BG = { FILE = "Interface\\FrameGeneral\\UI-Background-Rock", STREAKS = "_UI-Frame-TopTileStreaks", TOP = 21, SIDE = 2, STREAK_IN = 6,
	LEFT = 15, RIGHT = 4, FOOT = 10 }
-- How far in a ground ends for corners standing `left`, `right` and `foot` from the window's own (each nil: unread).
-- B: the look's own measures of it.
function BG.In(B, left, right, foot)
	return left and B.LEFT + left or B.SIDE, right and B.RIGHT - right or B.SIDE, foot and B.FOOT + foot or B.SIDE
end
-- Where a piece of a game frame's border stands from the frame's corner: x, y. Nil when it can't be read.
function BG.Stands(nine, piece)
	local t = type(nine) == "table" and rawget(nine, piece) or nil
	if type(t) ~= "table" or not t.GetPoint then return nil end
	local _, _, _, x, y = t:GetPoint(1)
	if type(x) ~= "number" or type(y) ~= "number" or issecretvalue(x) or issecretvalue(y) then return nil end
	return x, y
end
-- The rock our windows lay, on a texture of the caller's over `to`: a game window kept in this look whose own ground
-- was put away stands on it too. It ends under the metal of the frame round it: nine, the game's own (its NineSlice),
-- or laid, the frame of ours a look's own was laid on (UI.GameFrameLay).
function UI.NativeGround(t, to, nine, laid)
	t:SetTexture(BG.FILE, "REPEAT", "REPEAT")
	t:SetHorizTile(true)
	t:SetVertTile(true)
	t:ClearAllPoints()
	local B, left, right, foot, _ = BG
	local lay = laid and laid.shyGameFrame
	if lay then
		local layout = lay.layout
		B = lay.F.BG
		left, right, foot = layout.TopLeftCorner.x or 0, layout.TopRightCorner.x or 0, layout.BottomLeftCorner.y or 0
	else
		left, right = BG.Stands(nine, "TopLeftCorner"), BG.Stands(nine, "TopRightCorner")
		_, foot = BG.Stands(nine, "BottomLeftCorner")
	end
	local gl, gr, gb = BG.In(B, left, right, foot)
	t:SetPoint("TOPLEFT", to, "TOPLEFT", gl, -B.TOP)
	t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -gr, gb)
end
-- How far in its content keeps from each side (the template's inset). SMALL: a window shorter or narrower than this
-- wears the frame smaller, so its corners never meet. BEND: how much of a foot corner is its rail and the bend up into
-- the side (the game's art, in its units); above that it is the side's straight line. STRAIGHT: how far down a top
-- corner its side runs straight, past the flare under its title bar (the portrait's corner flares longer).
local N = { TOP = 21, SIDE = 6, FOOT = 6, SMALL = 120, BEND = 15,
	STRAIGHT = { default = 41, ["ui-frame-portraitmetal-cornertopleftsmall"] = 54 } }
-- The frame each look lays on a window, by look (UI.GameFrame): this look's below, read from the game.
local FRAMES = {}
-- (A look may frame one window otherwise than another: its frame's `For(h)`, the frame that housing wears.)
local function Of(h)
	local F = FRAMES[h and h.look] or FRAMES[Shy.Theme.Look()] or FRAMES.native
	local For = F.For
	return For and For(h) or F
end
-- The look a piece wears as its own (Mine): a second made on a window (the housing behind its side tabs) is a piece,
-- lined as any is, and leaves the window's frame, head, ×, line and page to the window's own look.
local function Mine(h)
	local owner = h.owner
	return owner ~= nil and (owner.shyLook == nil or owner.shyLook == h)
end
local function Window(h) return h ~= nil and Mine(h) and h.owner.shyWindow == true end
-- A window's header plate while it is folded (Fold.lua's shyFoldFor) speaks for the window: its words, its portrait,
-- its tabs, its buttons, and its frame at the window's scale, not the strip's. Folding moves none of them.
local function Speaker(owner) return owner and owner.shyFoldFor or owner end
local function Portraitless(owner) return owner ~= nil and Speaker(owner).shyPortraitless == true end
-- The head a piece titles: its own, or its window's while it is that window's header plate. Only while the head
-- stands on it: a window's head is the plate's to title while folded, and the window's again once open.
local function Titles(h)
	local owner = h and h.owner
	local head = owner and Speaker(owner).head
	if not head or (head._house or owner) ~= owner then return nil end
	return head
end
-- The plate over a window's header while the window stands over it (Fold.lua's shyFoldBody) has no title bar: its top
-- is its foot's art turned over, so it closes as its foot does. The window's portrait and words are on the header
-- plate under it. LID: the foot's piece each top piece wears.
local LID = { TopLeftCorner = "BottomLeftCorner", TopRightCorner = "BottomRightCorner", TopEdge = "BottomEdge" }
local function Lidded(h) return h ~= nil and h.owner ~= nil and h.owner.shyFoldBody ~= nil end
-- A housing of the action bars (the bars' own, the pet's deck, the side bars' racks: UI.Panel's `bars`) stands on the
-- game's ground inside our line, as every piece on screen does (Grounded).
local function Barred(h) return h.bars == true and not Window(h) end
-- A hover of ours (h.tip) stands on the game's own tooltip ground (TooltipDefaultLayout's Center, in
-- TOOLTIP_DEFAULT_BACKGROUND_COLOR) inside our line. The accent stays ours: the light in its top edge and its title's
-- band. IN: how far in what stands on any lined piece starts; GROUND: the color while the game's can't be read. (Its
-- ground starts at METAL.GROUND.) ART: how dense the game's ground art is. It lets the rest of the world through, so
-- the piece's own fill lies under it (UNDER: its sublevel), as dense as brings the two to the ground a hover keeps
-- (UI.GROUND.tip).
local TIP = { CENTER = "Tooltip-NineSlice-Center", IN = 4, GROUND = { 0.09, 0.09, 0.19 }, ART = 0.765, UNDER = -6 }
local function Tipped(h) return h ~= nil and h.tip == true and not Window(h) end
-- Every piece on screen but a window (the bars, chat, the meter, quests, the XP bar, a hover) wears our metal line
-- (Media\NativeFrame), as the game's action bars wear theirs: two texels of lit metal in a black keyline, a soft
-- shadow falling down and to the right, the corners cut. Drawn white, so the look's metal (or a meaning's color) is
-- all its tint. Laid at its own size, a texel a unit. Each picture is a nine-slice: its corners CORNER across (left,
-- top, right, foot), a one-texel strip between them for the edges. Its line runs round the piece's edge, its shadow
-- falling OUT past the piece's right and foot. A piece too short or narrow for those corners wears the same line round
-- smaller ones (Media\NativeLine), and one shorter still smaller ones again, with a shorter cut (Media\NativeLineSmall):
-- corners laid over each other would meet in a point. IN: what stands inside the line starts this far in (its square
-- corners hide under the cut metal). GROUND: a ground inside the line starts a texel sooner, under its inner keyline and
-- soft inner shadow: started at IN, the world showed through them as a pale seam between the line and what it holds.
-- (Each corner's texel there lies under the cut's own keyline.)
-- NOTCH: how far its line cuts each corner as drawn. Its inside starts where a texel's distance from the two sides
-- (u + v, in from the edge) reaches NOTCH + 5: a ground is cut that far (Notch).
local METAL = {
	FRAME = { FILE = Shy.MEDIA .. "NativeFrame", CORNER = { 17, 16, 22, 23 }, NOTCH = 5 },
	-- CUT: how far its inner keyline cuts across a corner of what it holds (from IN, along each side); the small
	-- line's inside is square.
	LINE = { FILE = Shy.MEDIA .. "NativeLine", CORNER = { 12, 12, 14, 14 }, CUT = 3, NOTCH = 5 },
	SMALL = { FILE = Shy.MEDIA .. "NativeLineSmall", CORNER = { 7, 7, 11, 11 }, CUT = 0, NOTCH = 2 },
	OUT = 4, IN = 4, GROUND = 3,
}
do
	for _, spec in ipairs({ METAL.FRAME, METAL.LINE, METAL.SMALL }) do
		local l, t, r, f = spec.CORNER[1], spec.CORNER[2], spec.CORNER[3], spec.CORNER[4]
		local w, h, o = l + 1 + r, t + 1 + f, METAL.OUT
		-- (An edge samples its strip's middle: it reads the same however long it is laid.)
		local x0, x1, xm = l / w, (l + 1) / w, (l + 0.5) / w
		local y0, y1, ym = t / h, (t + 1) / h, (t + 0.5) / h
		spec.PIECES = {
			TopLeftCorner = { 0, x0, 0, y0, w = l, h = t, x = 0, y = 0 },
			TopRightCorner = { x1, 1, 0, y0, w = r, h = t, x = o, y = 0 },
			BottomLeftCorner = { 0, x0, y1, 1, w = l, h = f, x = 0, y = -o },
			BottomRightCorner = { x1, 1, y1, 1, w = r, h = f, x = o, y = -o },
			TopEdge = { xm, xm, 0, y0, h = t }, BottomEdge = { xm, xm, y1, 1, h = f },
			LeftEdge = { 0, x0, ym, ym, w = l }, RightEdge = { x1, 1, ym, ym, w = r },
		}
		-- (The least a piece may be for these corners never to meet.)
		spec.LEAST = math.max(l + r, t + f) - o
	end
end
local function Lined(h)
	return h ~= nil and not Barred(h) and not Window(h)
end
local function Metal(h) return h ~= nil and (Barred(h) or Lined(h)) end
-- The picture a piece wears: the largest whose corners fit it (Fit keeps h.nativeSpec; the game's until then).
local function Spec(h)
	if h == nil then return METAL.LINE end
	return h.nativeSpec or METAL.FRAME
end
-- How far a ground inside the line is cut at each corner, along each side from where it starts (METAL.GROUND in).
local function Notch(h)
	return max(1, Spec(h).NOTCH + 5 - 2 * METAL.GROUND)
end
-- The ground a piece on screen stands on: the game's rock under the ground of the game's own damage meter (its dark,
-- soft at the top) and the meter's title band along its head. Untinted: the game's art as it ships. GROUND: the meter's
-- dark, 154 by 148. FADE: its soft top, in rows of its height: laid over the head, so the dark is whole from the head's
-- line down (no head: FADE of the piece, FADE_MAX at most). SIDES and FOOT: where its soft rim ends, cut off so the dark
-- meets our line evenly on every side. BAND: the title band; RULE: its gold rule's foot, in rows, laid on the head's line.
-- BARS: the dark's share under the action bars' housings, so the rock shows faintly round the buttons set in it.
local HUD = { GROUND = "damagemeters-background", FADE = 51 / 148, FADE_MAX = 60, SIDES = { 6 / 154, 148 / 154 },
	FOOT = 141 / 148, BAND = "ui-damagemeters-header-bar", RULE = 24 / 28, BARS = 0.8 }
-- A piece on the game's ground: the action bars' housings and the thin bars beside them (the pet's, the XP bar), a
-- console piece, or any other on screen with a ground of its own. A hover stands on the tooltip's; a unit's or a
-- nameplate's small frame and a row of icons on a veil of their own fill.
local function Grounded(h)
	if not Metal(h) or Tipped(h) then return false end
	if Barred(h) or h.cap or h.slim then return true end
	return not h.solid and not h.mini and not h.row
end
-- What a piece on screen wears where its look has housings of its own (its frame's HOUSE), nil for our line and the
-- grounds under it. By kind, the first that fits:
--   tip      a hover
--   bars     the bars' housing
--   by       by what the piece is (UI.Panel's `is`): by.meter, by.chat
--   panel    a panel that stands in a window
--   card     a notice, or what is read at a glance over the world
--   piece    any other piece on screen
-- Each says what it lays:
--   layout   its frame, as a window's is said (each piece's art and how far from its corner it stands). None: no line.
--            Its IN: where a ground inside it starts. Its LEAST: a piece smaller than this wears it smaller.
--   ground   art laid whole under the piece
--   band     art along its head; `wide` and `tall`: the art's size over the header's it was drawn for
--   center   art inside its frame, in `color` (the name of one of the game's colors)
--   fill     a color inside its frame; `under`: from under the head
--   alpha    how dense its ground is (none: as dense as the Background says)
--   veil     the piece's own fill inside its frame
--   rim      its frame is the ground's own edge: in the ground's color and as dense
-- One that says nothing lays nothing. A frame wears a meaning's color where the piece has one.
-- AWAY: how far off a corner's mask stands while nothing is cut there. WHITE: what a plain color is drawn from.
local HOUSED = { AWAY = 64, WHITE = "Interface\\Buttons\\WHITE8X8" }
local function House(h)
	local H = Of(h).HOUSE
	if not H or not Metal(h) then return nil end
	if Tipped(h) then return H.tip end
	if Barred(h) then return H.bars end
	local own = h.is and H.by and H.by[h.is]
	-- (`alone`: its housing away from a column of pieces, UI.ColumnDress.)
	if own then return h.alone and own.alone or own end
	if h.solid then return H.panel end
	if h.read or h.notice then return H.card end
	return H.piece
end
-- ... for a piece `w` by `tall`: the smaller line where they can't be read.
local function Fitting(w, tall)
	if type(w) ~= "number" or type(tall) ~= "number" or issecretvalue(w) or issecretvalue(tall) then return METAL.LINE end
	local least = min(w, tall)
	if least >= METAL.FRAME.LEAST then return METAL.FRAME end
	if least >= METAL.LINE.LEAST then return METAL.LINE end
	return METAL.SMALL
end
-- A ground's corners, each cut at 45 degrees on the line's own diagonal (Media\Bevel<corner>: a mask taking the
-- corner's triangle off, white past it): the top's two on its top strip, the foot's on the rest (LayGround).
local NOTCHES = { { "TL", "TOPLEFT", top = true }, { "TR", "TOPRIGHT", top = true }, { "BL", "BOTTOMLEFT" },
	{ "BR", "BOTTOMRIGHT" } }
local DARK = { 0.06, 0.06, 0.06 }
-- The grounds in a piece's color: the game's rock greyed and lit ROCK of the way to the color at full strength (in
-- Bronze it reads as the game's own warm rock); a piece's dark fill the color at full strength, darkened to FILL.
local GROUND = { ROCK = 0.5, FILL = 0.16 }
-- `color` (a function) at full strength, `k` of the way from white: what lights grey art in it.
-- (One for each color and strength, kept: the same asked again is the same function, nothing new to paint.)
local litMade = setmetatable({}, { __mode = "k" })
local function Lit(color, k)
	local by = litMade[color]
	if not by then
		by = {}
		litMade[color] = by
	end
	local fn = by[k]
	if fn then return fn end
	fn = function()
		local r, g, b = color()
		local top = max(r, g, b, 0.01)
		return 1 + (r / top - 1) * k, 1 + (g / top - 1) * k, 1 + (b / top - 1) * k
	end
	by[k] = fn
	return fn
end
-- The frame's metal (the look's option `metal`): the game's bronze as its art draws it, or silver (its art greyed and
-- lit a cool white). The game's bars and minimap follow it (ShySkin's Silver.lua).
local SILVER = { 0.86, 0.88, 0.92 }
function UI.NativeSilver() return Shy.Theme.Look() == "native" and Shy.Theme.LookOption("native", "metal") == "silver" end
UI.NATIVE_SILVER = SILVER
-- A housing's metal: its own (a preset's card, Native Silver while bronze is worn), else the theme's.
local function Silver(h)
	if not h then return UI.NativeSilver() end
	if Of(h).plain then return false end
	return UI.LookOption(h, "metal", "native") == "silver"
end
-- Whether the game's art wears your color (the look's switch `tint`; a housing's own, a preset card's, first).
local function Tinted(h)
	if not h then return Shy.Theme.Look() == "native" and Shy.Theme.LookOption("native", "tint") == true end
	if Of(h).plain then return false end
	return UI.LookOption(h, "tint", "native") == true
end
UI.NativeTinted = function() return Tinted() end
local WHITE = { 1, 1, 1 }
-- A housing's ground colors in this look, one function each, made once a housing: the meter's dark at its share of
-- the Background (h.nativeShare), the rock lit in the piece's color (h.nativeRockAccent), and the game's own.
local function NativeTones(h)
	local function Ground() return UI.GroundAlpha(Of(h).key) end
	return {
		hud = function() return 1, 1, 1, Ground() * h.nativeShare end,
		rock = function()
			local color = h.nativeRockAccent
			if not color then return 1, 1, 1, Ground() end
			local r, g, b = color()
			local top, k = max(r, g, b, 0.01), GROUND.ROCK
			return 1 + (r / top - 1) * k, 1 + (g / top - 1) * k, 1 + (b / top - 1) * k, Ground()
		end,
		plain = function() return 1, 1, 1, Ground() end,
	}
end
-- The game's art in this look (its windows' frames, its bars, the gryphons): greyed and lit in your color at full
-- strength while the switch is on; else in its metal (silver, or nil: as the game ships it). `k` lights it only that
-- far toward the color (its grounds take half). nil while another look is worn. (A table per strength, filled anew.)
local nativeMetals = {}
local function LitMetal(k, r, g, b)
	k = k or 1
	local t = nativeMetals[k]
	if not t then
		t = {}
		nativeMetals[k] = t
	end
	local top = max(r, g, b, 0.01)
	t[1], t[2], t[3] = 1 + (r / top - 1) * k, 1 + (g / top - 1) * k, 1 + (b / top - 1) * k
	return t
end
function UI.NativeMetal(k)
	if Shy.Theme.Look() ~= "native" then return nil end
	if Tinted() then return LitMetal(k, Shy.Theme.Accent()) end
	if UI.NativeSilver() then return LitMetal(k, SILVER[1], SILVER[2], SILVER[3]) end
	return nil
end
-- Forever's art picked in any look (a frame's): greyed and lit in your color, as this look lights its own. In this
-- look, its own metal (UI.NativeMetal).
function UI.ForeverMetal(k)
	if Shy.Theme.Look() == "native" then return UI.NativeMetal(k) end
	return LitMetal(k, Shy.Theme.Accent())
end
-- The switch turns itself on as you leave the presets' Bronze or Silver for a color of your own. Only then: off
-- again, it stays off.
do
	local was
	Shy:On("SHY_THEME", function()
		local pick = Shy.Theme.Pick()
		local preset = pick == "bronze" or pick == "silver"
		if (was == "bronze" or was == "silver") and not preset and Shy.Theme.Look() == "native"
			and not Tinted() then
			Shy.Theme.SetLookOption("native", "tint", true)
		end
		was = pick
	end)
end
UI.NATIVE_GROUND_LIT = 0.5   -- how far the game's grounds are lit toward your color
-- The game's own metal, its bronze or silver as the look's option says, while this look is worn (nil otherwise): what
-- stays out of your color (a bag slot's frame, whose color says an item's quality).
local BRONZE = { 0.80, 0.62, 0.38 }
function UI.NativeGameMetal()
	if Shy.Theme.Look() ~= "native" then return nil end
	return UI.NativeSilver() and SILVER or BRONZE
end
-- The game's chrome in each metal, for our pieces that stand in its place (the minimap's, a window's foot): the metal
-- itself, an edge's line, a glyph, a glyph lit, a control at rest and a strip's dark (its alpha the fourth).
local CHROME = {
	bronze = { metal = BRONZE, edge = { 0.55, 0.42, 0.26 }, glyph = { 0.90, 0.75, 0.50 }, lit = { 1, 0.86, 0.55 },
		idle = { 0.55, 0.45, 0.32 }, strip = { 0.09, 0.065, 0.045, 0.9 } },
	silver = { metal = SILVER, edge = { 0.55, 0.57, 0.62 }, glyph = SILVER, lit = { 1, 1, 1 },
		idle = { 0.50, 0.52, 0.56 }, strip = { 0.07, 0.07, 0.08, 0.9 } },
}
-- What our own rings and dials wear in this look (the look's `metal`, UI.LookMetal): your color, as the game's metal
-- beside them.
local ownMetal = {}
local RING = { base = false, grey = true, fine = true, tint = function()
	local r, g, b = Shy.Theme.Accent()
	local top = max(r, g, b, 0.01)
	return r / top, g / top, b / top
end }

local function OwnMetal()
	ownMetal[1], ownMetal[2], ownMetal[3] = Shy.Theme.Accent()
	return ownMetal
end
-- As the game stacks its own: the frame over everything the window holds (NineSlicePanelTemplate's level 500), its
-- head and × over the frame (TitleContainer and the close button, 510). Levels over the window's own.
local LEVEL = { FRAME = 400, HEAD = 410, BAND = 40 }   -- BAND: how far down a window's head reaches, for what stands in it
-- The ×: the game's size and place for this client (UIPanelCloseButtonDefaultAnchorsMixin: 28 a side, its top right
-- corner 3 over the window's), over the frame's corner.
local CLOSE = { SIZE = 28, X = 0, Y = 3 }
-- The portrait: as the game's bags have it (ContainerFrame's SetPortraitTextureSizeAndOffset), 36 a side at (-4, 1)
-- from the window's top left, under the small ring of their frame's corner, cut round by the game's mask; the window's
-- mark in it, on the dark of a portrait, FOX of its size, or a game icon filling it (a window's `shyPortraitIcon`).
-- The title: the game's normal font (gold), centered between 58 in from the left and 24 in from the right (the ×), as
-- the game's TitleContainer stands.
local PORTRAIT = { SIZE = 36, X = -4, Y = 1, MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask", FOX = 0.72,
	ICON = 0.8, CROP = 0.07,   -- a game icon's share of it, its own dark rim trimmed
	ART = Shy.MEDIA .. "ShyCoreMarkColor", GROUND = { 0.05, 0.04, 0.035 } }
local TITLE = { LEFT = 58, RIGHT = 24, FONT = "GameFontNormal" }
-- The title bar, the head of every window here: its dark runs 21 down from the window's top, its middle 11 down.
-- What stands on it: from LEFT in (past the portrait), its buttons CONTROL tall, GAP from the ×, the tabs AFTER the
-- title's words, in TEXT's size.
local BAR = { H = 21, MID = 11, LEFT = PORTRAIT.X + PORTRAIT.SIZE + 12, CONTROL = 19, GAP = 6, AFTER = 18, TEXT = UI.TYPE.title }
-- Content keeps clear of the portrait: it starts this far under the window's top (the portrait's foot, and a little).
local UNDER = PORTRAIT.SIZE - PORTRAIT.Y + 3
-- The game's flat ground (FlatPanelBackgroundTemplate), the panel's color a little see-through, in place of the rock:
-- under a window that asks for it (`shyFlatGround`) and under those a look's frame names by what they are (IS: a
-- window's `is`), as the game's own bags and loot. COLOR: the game's, read from it; this only while that can't be.
-- TOP: how far under the window's top. IN: how much nearer the left line than the rock, with no portrait. UP: how
-- much higher at the foot, with one. (PortraitFrameFlatTemplate: 2,-20 and -2,3. DefaultPanelFlatTemplate: 6,-20
-- and -2,2.)
-- A look's frame may say more: AT[kind], that kind's own place (its TOP, and how much further in at the RIGHT and the
-- FOOT than the rock); ROUND, the art of the ground's two rounded foot corners, left then right.
local FLAT = { COLOR = { 0.122, 0.118, 0.129, 0.8 }, TOP = 20, IN = 1, UP = 1, IS = { bags = true, loot = true } }
-- The flat ground of the frame a housing wears, where its window stands on it, and that kind's own place if it has one.
function FLAT.On(h)
	local owner = h.owner
	local window = owner and (owner.shyFoldFor or owner.shyFoldBody or owner)
	if not window then return nil end
	local flat = Of(h).FLAT
	local is = window.shyIs
	if window.shyFlatGround == true or (flat and is and flat.IS[is] == true) then return flat, is and flat.AT and flat.AT[is] or nil end
	return nil
end
-- Its color: the game's panel color.
function FLAT.Color(flat)
	local c = rawget(_G, "PANEL_BACKGROUND_COLOR")
	if c and c.GetRGBA then return c:GetRGBA() end
	return flat.COLOR[1], flat.COLOR[2], flat.COLOR[3], flat.COLOR[4]
end
-- The tone its art wears: that color, as dense as the Background says. One function a housing.
function FLAT.Tone(h)
	return function()
		local r, g, b, a = FLAT.Color(Of(h).FLAT)
		return r, g, b, a * UI.GroundAlpha(Of(h).key)
	end
end
-- Its rounded foot corners on a window: not on a folded window's plates.
function FLAT.Round(h, flat)
	return flat ~= nil and flat.ROUND ~= nil and h.owner.shyFoldFor == nil and h.owner.shyFoldBody == nil
end
-- A game window on the game's own flat ground (its bags, its loot): it keeps that, and takes no rock.
function UI.GameFlat(frame)
	local bg = rawget(frame, "Bg")
	return type(bg) == "table" and rawget(bg, "TopSection") ~= nil
end
-- A window made without a portrait (UI.Window's `portrait = false`: the map and the quests beside it) wears the game's
-- frame without one (ButtonFrameTemplateNoPortrait): its title centered on the whole bar, what stands on the bar from
-- BARE_LEFT in, and its content right under the bar.
-- IN: its left metal stands that much further in than the portrait frame's (the layout's corners at -8, not -13), and
-- its content with it. UNDER: what the window holds starts this far under the bar, whatever its head was made for.
local BARE = { LAYOUT = "ButtonFrameTemplateNoPortrait", LEFT = 10, IN = 5, UNDER = 3 }
-- For a game window a part dresses in this look, laid out to the same measures (ShySkin's spellbook): the title bar,
-- the title, the portrait and where content starts.
UI.NATIVE = { BAR = BAR, TITLE = TITLE, PORTRAIT = PORTRAIT, UNDER = UNDER, CLOSE = CLOSE }
-- This look's frame. Layout(name): the game's layout of that name. Info(atlas): a piece's size and place, as
-- C_Texture.GetAtlasInfo tells it. Put(t, atlas, info, l, r, top, bottom): the piece worn, cut by those coordinates.
FRAMES.native = { key = "native", small = true, LAYOUT = LAYOUT, MINIMIZABLE = MINIMIZABLE, N = N, BG = BG, CLOSE = CLOSE, PORTRAIT = PORTRAIT,
	TITLE = TITLE, BAR = BAR, UNDER = UNDER, BARE = BARE, FLAT = FLAT,
	Layout = function(name) return NineSliceUtil.GetLayout(name) end,
	Info = function(atlas) return C_Texture.GetAtlasInfo(atlas) end,
	Put = function(t, atlas, info, l, r, top, bottom)
		UI.LookWear(t, { atlas = atlas })
		t:SetTexCoord(l, r, top, bottom)
		t:SetAtlas(atlas, true)
		t:SetHorizTile(info.tilesHorizontally or false)
		t:SetVertTile(info.tilesVertically or false)
	end }

-- The colors of a look's own housing (House): one function each, made once a housing.
local function HouseTones(h)
	local tones = h.nativeHouseTones
	if tones then return tones end
	-- (As dense as its look says with the Background whole, fainter under it. Else as the Background does.)
	local function Ground()
		local house = h.nativeHouse
		local own = house and house.alpha
		if own then return own * Shy.Theme.Strength() end
		return UI.GroundAlpha(Of(h).key, h)
	end
	tones = {
		fill = function()
			local c = h.nativeHouse and h.nativeHouse.fill or DARK
			return c[1], c[2], c[3], Ground()
		end,
		art = function() return 1, 1, 1, Ground() end,
		-- (A band that is a color: as dense as its look says with the Background whole.)
		band = function()
			local house = h.nativeHouse
			local c = house and house.band
			if type(c) ~= "table" then return 1, 1, 1, 1 end
			return c[1], c[2], c[3], (house.bandAlpha or 1) * Shy.Theme.Strength()
		end,
		center = function()
			local house = h.nativeHouse
			local c = house and house.color and rawget(_G, house.color)
			if c and c.GetRGB then
				local r, g, b = c:GetRGB()
				return r, g, b, 1
			end
			return TIP.GROUND[1], TIP.GROUND[2], TIP.GROUND[3], 1
		end,
	}
	h.nativeHouseTones = tones
	return tones
end

-- The layout piece a window wears, as its look has it (nil should it not have it). A window with a maximize
-- wears the minimizable layout (its top right corner seats two buttons), as the game's own do.
local function Piece(name, h)
	local owner = h and h.owner
	local layout
	if Metal(h) then
		-- (Its look's own frame for such a piece, else our line.)
		local house = h.nativeHouse
		layout = house and house.layout or Spec(h).PIECES
	else
		local F = Of(h)
		if Lidded(h) then
			layout = F.Layout(F.BARE.LAYOUT)
			name = LID[name] or name
		elseif Portraitless(owner) then
			layout = (Speaker(owner).maxButton and F.Layout(F.BARE.LAYOUT .. "Minimizable")) or F.Layout(F.BARE.LAYOUT)
		else
			layout = F.Layout(F.LAYOUT)
			if owner and Speaker(owner).maxButton and name == "TopRightCorner" then
				local double = F.Layout(F.MINIMIZABLE)
				if double and double[name] then return double[name], double end
			end
		end
	end
	return layout and layout[name], layout
end

-- A window of ours (UI.Panel's `window`): the only kind that wears the frame.
local function Framed(h) return Window(h) end
-- ... and one of them made without a portrait (or a body over its header, whose portrait is the header's).
local function Bare(h) return Framed(h) and (Portraitless(h.owner) or Lidded(h)) end
-- Where the bar's words and what stands on it begin, from the window's left: past the portrait, or near the edge.
local function BarLeft(h) return Bare(h) and Of(h).BARE.LEFT or Of(h).BAR.LEFT end

local function Scale(w, tall, small)
	if not w or not tall or issecretvalue(w) or issecretvalue(tall) or w <= 0 or tall <= 0 then return 1 end
	return max(0.25, min(1, min(w, tall) / small))
end
-- ... as a housing's frame wears it: a folded window's plates at their window's open size (Speaker).
local function FrameScale(h, w, tall)
	local small = Of(h).N.SMALL
	local window = h.owner and (h.owner.shyFoldFor or h.owner.shyFoldBody)
	if not window then return Scale(w, tall, small) end
	local F = window.shyFold
	local open = F and F.open and window:GetHeight() or window.foldOpen or (F and F.openH) or small
	return Scale(window:GetWidth(), open, small)
end

-- Where our fill stands in from the housing (the look's `inset`): 4 in, in a window's frame and inside our line.
local function Inset(_) return METAL.IN end

-- The line's light: the piece's color (yours, a preset card's, a meaning's). Native Bronze and Native Silver are the
-- Bronze and Silver colors: in Bronze it reads as the game's own bars.
-- A look with a metal of its own (its frame's LINE) wears that, under a meaning's color.
local function LineColor(x)
	local line = Of(x and x.shyLook or x).LINE
	if line and not (x and (x.accent or x.shyAccent)) then return line end
	return UI.LookAccent(x)
end

-- A piece of our line on `t`: its part of `spec`'s picture at its own size (a corner; an edge as deep as its
-- corners, as long as it is laid), lit `color` (a function, or a color), through the theme: it follows a new color.
local function LineWear(t, spec, name, color)
	local p = spec.PIECES[name]
	UI.LookWear(t, spec.FILE, "CLAMP", "CLAMP")
	-- (How the piece is cut from the picture and sized is set as it first wears it: worn again, only its color is
	-- new. Wear lets it go as it lays the game's frame there.)
	if t.shyLineCut ~= p then
		t.shyLineCut = p
		t:SetTexCoord(p[1], p[2], p[3], p[4])
		t:SetHorizTile(false)
		t:SetVertTile(false)
		if p.w then t:SetWidth(p.w) end
		if p.h then t:SetHeight(p.h) end
		t:SetTexelSnappingBias(0)
	end
	t:SetSnapToPixelGrid(false)
	t:SetDesaturated(false)
	Shy.Theme.Tint(t, color)
end

-- A piece of the frame as NineSlice sets one up: its atlas at its own size, tiled as the atlas says, mirrored as the
-- layout asks, unsharpened (the layout's disableSharpening). False when the game has no such piece. Any piece but a
-- window wears its part of our line instead.
local function Wear(t, def, h)
	-- (A piece in its look's own housing wears that housing's frame as a window wears its own, or no line at all.)
	local house = Metal(h) and h.nativeHouse or nil
	if Metal(h) and not house then
		LineWear(t, Spec(h), def.piece, LineColor(h))
		-- (A row of icons wears it as a nameplate does: on whole pixels.)
		if h.row then t:SetSnapToPixelGrid(true) end
		return true
	end
	if house and not house.layout then return false end
	local F = Of(h)
	local layout, whole = Piece(def.piece, h)
	local info = layout and F.Info(layout.atlas)
	if not info then return false end
	t.shyLineCut = nil
	local l, r, top, bottom = 0, 1, 0, 1
	-- (A lid wears its foot piece, flipped as the foot wears it, then turned over.)
	local lid = not house and Lidded(h) and LID[def.piece]
	local flipX, flipY = def.flipX, def.flipY
	if lid then flipY = true end
	if layout.mirrorLayout or (whole and whole.mirrorLayout) then
		if flipX then l, r = r, l end
		if flipY then top, bottom = bottom, top end
	end
	if lid then top, bottom = bottom, top end
	F.Put(t, layout.atlas, info, l, r, top, bottom)
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	-- The metal: a window's frame greyed and lit in its color at full strength (the switch on), following a new one;
	-- else silver, or the game's own colors.
	local tint = Tinted(h)
	local silver = not tint and Silver(h)
	-- (A housing's frame in a meaning's color, where the piece has one: greyed first, as our line is lit.)
	local meant = house ~= nil and (h.accent or h.shyAccent) ~= nil
	-- (A frame that is its ground's own edge: the ground's color, as dense as it.)
	if house and house.rim then
		t:SetDesaturated(false)
		Shy.Theme.Tint(t, HouseTones(h).fill)
		return true
	end
	t:SetDesaturated(tint or silver or meant)
	Shy.Theme.Tint(t, meant and UI.LookAccent(h) or tint and Lit(UI.LookAccent(h), 1) or silver and SILVER or WHITE)
	return true
end

-- Our line laid on `frame` for a piece nothing may measure (a nameplate), round the smaller corners: its inside
-- UI.NATIVE_LINE in from the frame's edge, over what the frame's parent holds. Lit in your color, or in `color` (a
-- meaning's). Again: lit anew. Its pieces keep to whole pixels, as what it frames does: a nameplate's unit is rarely
-- one, and a line left between pixels drifts off its bar. `tall`: the frame's height, when the caller knows it. A
-- frame too short for the line's corners wears the small line: corners laid over each other darken where they meet.
UI.NATIVE_LINE = METAL.IN
-- A ground inside the line starts this far in from its edge: under its keyline, inside its cut corners.
UI.NATIVE_GROUND = METAL.GROUND
function UI.NativeLine(frame, color, tall)
	local pieces = frame.nativeLine
	local made = pieces == nil
	if made then
		pieces = {}
		frame.nativeLine = pieces
	end
	color = color or Shy.Theme.Accent
	local spec = (tall and tall < METAL.LINE.LEAST) and METAL.SMALL or METAL.LINE
	for _, c in ipairs(CORNERS) do
		local t = pieces[c.key] or frame:CreateTexture(nil, "BORDER", nil, 2)
		pieces[c.key] = t
		LineWear(t, spec, c.piece, color)
		t:SetSnapToPixelGrid(true)
		local p = spec.PIECES[c.piece]
		if made then t:SetPoint(c.point, frame, c.point, p.x, p.y) end
	end
	for _, e in ipairs(EDGES) do
		local t = pieces[e.key] or frame:CreateTexture(nil, "BORDER", nil, 1)
		pieces[e.key] = t
		LineWear(t, spec, e.piece, color)
		t:SetSnapToPixelGrid(true)
		if made then
			t:SetPoint(e.point, pieces[e.a], e.rel)
			t:SetPoint(e.rel, pieces[e.b], e.point)
		end
	end
	return true
end

-- The frame's own holder over the window's content, and the head raised over it (the game's order), set again as the
-- window is raised.
local function Stack(h)
	local owner, holder = h.owner, h.nativeHolder
	if not (owner and holder) then return end
	local base = owner:GetFrameLevel()
	-- (A piece on screen's frame lies at the piece's own level, under all it holds: what stands on it, a portrait's
	-- ring, stands over the frame's line, as on every other look.)
	-- (A piece that holds a frame of another's, drawn over the piece, names it: `shyLineOver`, the minimap. The line
	-- stands just over that frame, so its cut corners and its shadow fall over it.)
	if not Framed(h) then
		local over = owner.shyLineOver
		if over then
			holder:SetFrameStrata(over:GetFrameStrata())
			holder:SetFrameLevel(over:GetFrameLevel() + 1)
		else
			holder:SetFrameLevel(base)
		end
		return
	end
	holder:SetFrameLevel(base + LEVEL.FRAME)
	local head = Titles(h)
	if head and head:GetFrameLevel() < base + LEVEL.HEAD then head:SetFrameLevel(base + LEVEL.HEAD) end
	if h.nativeTitleHost then h.nativeTitleHost:SetFrameLevel(base + LEVEL.HEAD) end
	-- What a window stands in its head of its own (the bags' name and search): over the frame's title bar as well, as
	-- the game's TitleContainer is. Those it says are its head's (`shyHeadPiece`), and those standing in the bar.
	local top, left = owner:GetTop(), owner:GetLeft()
	local placed = top and left and not issecretvalue(top) and not issecretvalue(left)
	for _, child in ipairs({ owner:GetChildren() }) do
		if child ~= holder and child ~= head and child ~= h.nativeTitleHost and child ~= owner.shyBody
			and child:GetFrameLevel() < base + LEVEL.HEAD then
			local up = child.shyHeadPiece
			if not up and placed then
				local ct, cl, ch = child:GetTop(), child:GetLeft(), child:GetHeight()
				up = ct and cl and ch and not issecretvalue(ct) and not issecretvalue(cl) and not issecretvalue(ch)
					and top - ct < LEVEL.BAND and ch < LEVEL.BAND and cl - left > (Bare(h) and 0 or Of(h).TITLE.LEFT)
			end
			if up then child:SetFrameLevel(base + LEVEL.HEAD) end
		end
	end
end

-- The window's × where the game stands its own, while this look frames the window; where the header put it otherwise.
-- The header stands it again whenever it lays itself out: it is stood here again after.
local function Close(h)
	if not Mine(h) then return end
	local owner = h.owner
	local head = Titles(h)
	local b = head and head.close
	if not b or b.nativePlacing then return end
	-- (Dressed in this look now: a window that put its look away for its plates leaves the × to them.)
	local on = Framed(h) and FRAMES[h.look] ~= nil and h.nativeInset ~= nil
	local CLOSE = Of(h).CLOSE
	if not b.nativeSize then b.nativeSize = { b:GetWidth(), b:GetHeight() } end
	b.nativePlacing = true
	local maxi, mini = Speaker(owner).maxButton, Speaker(owner).minButton
	for _, button in ipairs({ maxi or false, mini or false }) do
		if button and not button.nativeSize then button.nativeSize = { button:GetWidth(), button:GetHeight() } end
	end
	-- (A secure × is moved out of a fight only, and only against a frame: where the window's art is a texture, against
	-- its owner, by as much as the art stands in from it.)
	local secure = b:IsProtected()
	if secure and InCombatLockdown() then
		b.nativePlacing = nil
		return
	end
	if on then
		local inset = h.nativeInset
		local to, dx, dy = h.nativeTo, 0, 0
		if secure and not to:IsObjectType("Frame") then
			local r, t, ro, tt = to:GetRight(), to:GetTop(), owner:GetRight(), owner:GetTop()
			if r and t and ro and tt and not (issecretvalue(r) or issecretvalue(t) or issecretvalue(ro) or issecretvalue(tt)) then
				dx, dy = r - ro, t - tt
			end
			to = owner
		end
		b:SetSize(CLOSE.SIZE, CLOSE.SIZE)
		b:ClearAllPoints()
		b:SetPoint("TOPRIGHT", to, "TOPRIGHT", CLOSE.X - inset[3] + dx, CLOSE.Y - inset[2] + dy)
		-- (The maximize right beside it, as the game seats its own: MaxMinButtonFrame on the ×'s left.)
		-- (Then the minimize on its left, the game's hide button at the same size.)
		local left = b
		for _, button in ipairs({ maxi or false, mini or false }) do
			if button then
				button:SetSize(CLOSE.SIZE, CLOSE.SIZE)
				button:ClearAllPoints()
				button:SetPoint("RIGHT", left, "LEFT", 0, 0)
				left = button
			end
		end
	elseif b.nativeMoved then
		b:SetSize(b.nativeSize[1], b.nativeSize[2])
		for _, button in ipairs({ maxi or false, mini or false }) do
			if button then button:SetSize(button.nativeSize[1], button.nativeSize[2]) end
		end
	end
	b.nativeMoved = on or nil
	b.nativePlacing = nil
	-- (Each stood again after the header stands it: the × first, the maximize and minimize after it.)
	for _, button in ipairs({ b, maxi or false, mini or false }) do
		if button and not button.nativeHooked then
			button.nativeHooked = true
			hooksecurefunc(button, "SetPoint", function() Close(h) end)
		end
	end
end

-- A window's name: what it says of itself now (UI.WindowTitle), its logotype's name, else its head's words.
local function Titled(owner)
	if not owner then return nil end
	if owner.shyTitle then return owner.shyTitle end
	local head = owner.head
	if head and head.brandWords then return head.brandWords end
	local words = head and head.title and head.title.GetText and head.title:GetText()
	if words and words ~= "" then return words end
	return nil
end

-- A title bar holding more than its words (tabs, what the window is doing): its words stand at its left, past the
-- portrait, and the rest after them. Else they stand in its middle, as the game's windows say theirs.
local function Busy(owner)
	local head = owner and owner.head
	return head ~= nil and (head.tabs ~= nil or owner.shyHeadBusy == true)
end

-- The title bar's words placed: at its left when it is busy, else in its middle.
local function PlaceTitle(h)
	local title, to, inset = h.nativeTitle, h.nativeTo, h.nativeInset
	if not (title and to and inset) then return end
	local l, top, r = inset[1], inset[2], inset[3]
	local F = Of(h)
	local TITLE = F.TITLE
	-- (By its middle on the bar's, or by its top where the look says how far down its words start.)
	local side, down = TITLE.TOP and "TOP" or "", TITLE.TOP or F.BAR.MID
	title:ClearAllPoints()
	if Busy(Speaker(h.owner)) then
		title:SetJustifyH("LEFT")
		title:SetPoint(side .. "LEFT", to, "TOPLEFT", l + BarLeft(h), -top - down)
	else
		title:SetJustifyH("CENTER")
		-- (With no portrait, as far in from the left as from the right: the middle of the whole bar.)
		title:SetPoint(side .. "LEFT", to, "TOPLEFT", l + (Bare(h) and TITLE.RIGHT or TITLE.LEFT), -top - down)
		title:SetPoint(side .. "RIGHT", to, "TOPRIGHT", -r - TITLE.RIGHT, -top - down)
	end
end

-- The portrait and the title bar's words, as the window says them now (its head and mark are made after it is
-- first dressed: read again at every fit).
--   The portrait: a window's own mark (an addon's, grey, worn in your color), else the fox in its own colors.
--   A look that fills portraits by what a window is (its frame's PORTRAIT.PICTURES, the window's `shyIs`) shows that:
--   someone's face (`unit`, or who the window says: `shyWho`), art (`file`, `atlas`), or the picture the window says
--   for itself (`said`: its `shyPicture`). A face there is no one for, or one the game keeps to itself, is the
--   look's art for that (a `file` beside the `unit`), else the window's own picture: never an empty circle.
--   `spec`: the spec's icon of whoever the window is about, with none their class in its circle (one of the game's
--   windows says a class and a spec's icon: UI.GamePortrait; unsaid, yours).
--   PORTRAIT.PLAIN: a mark in its own colors, not yours.
local function Someone(unit)
	local there = UnitExists(unit)
	return not issecretvalue(there) and there == true
end
-- Every class in a circle, one sheet (as the game's SetPortraitToClassIcon shows one): cut by CLASS_ICON_TCOORDS.
local CLASSES = "Interface\\TargetingFrame\\UI-Classes-Circles"
-- Your spec's icon, as the game's SetPortraitToSpecIcon reads it. Nil with none.
local function SpecIcon()
	local spec = C_SpecializationInfo.GetSpecialization()
	if spec == nil or issecretvalue(spec) then return nil end
	local _, _, _, icon = C_SpecializationInfo.GetSpecializationInfo(spec)
	if issecretvalue(icon) then return nil end
	return icon or nil
end
local NO_ONE = {}
-- What a look's portrait shows in a window that is `is`: the look's entry, how ("unit": a face, "file": art), what, and
-- a file's cut (none: all of it). said: what the window says of itself (who, picture, class, spec). Nil: nothing of
-- the look's, the window's own stays.
local function Pictured(F, is, said)
	local P = F.PORTRAIT
	local picture = is and P.PICTURES and P.PICTURES[is] or nil
	if not picture then return nil end
	if picture.unit then
		-- (Who the window says it deals with, false for no one. Unsaid: who the look says such a window does.)
		local unit = picture.unit
		if said.who ~= nil then unit = said.who end
		if unit and Someone(unit) then return picture, "unit", unit end
	end
	if picture.spec then
		local class, spec = said.class, said.spec
		if class == nil then
			class = select(2, UnitClass("player"))
			if spec == nil then spec = SpecIcon() end
		end
		if spec then return picture, "file", spec end
		local cut = type(class) == "string" and not issecretvalue(class) and CLASS_ICON_TCOORDS[class:upper()] or nil
		if cut then return picture, "file", CLASSES, cut[1], cut[2], cut[3], cut[4] end
	end
	if picture.said and said.picture then return picture, "file", said.picture end
	if picture.tabard and IsInGuild() then return picture, "tabard", picture.tabard end
	if picture.atlas then
		-- (By its file and rect, never its name: the look's own drawing of it, else the client's.)
		local info = F.own and F.Info(picture.atlas) or nil
		if not info or info.same then info = C_Texture.GetAtlasInfo(picture.atlas) end
		if info then
			return picture, "file", info.file, info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
		end
	end
	if picture.file then return picture, "file", picture.file end
	return nil
end
-- The picture's size and place in its ring, at the scale the frame was last fitted at: a picture the look's ICON of it,
-- a mark FOX. A guild's tabard is laid as the look says: its cloth, emblem and rim, each from the window's top left.
local function SizePortrait(h)
	local P, s = Of(h).PORTRAIT, h.nativePortraitScale
	if not s then return end
	local t, ground, T = h.nativePortrait, h.nativePortraitBg, h.nativeTabard
	t:ClearAllPoints()
	if not T then
		local fill = h.nativeIcon and P.ICON or P.FOX
		t:SetPoint("CENTER", ground, "CENTER")
		t:SetSize(P.SIZE * fill * s, P.SIZE * fill * s)
		return
	end
	local emblem, rim = h.nativeEmblem, h.nativeTabardRim
	t:SetPoint("TOPLEFT", ground, "TOPLEFT", (T.CLOTH.x - P.X) * s, (T.CLOTH.y - P.Y) * s)
	t:SetSize(T.CLOTH.w * s, T.CLOTH.h * s)
	emblem:ClearAllPoints()
	emblem:SetPoint("CENTER", ground, "TOPLEFT", (T.EMBLEM.x - P.X) * s, (T.EMBLEM.y - P.Y) * s)
	emblem:SetHeight(T.EMBLEM.h * s)
	rim:ClearAllPoints()
	rim:SetPoint("TOPLEFT", ground, "TOPLEFT", (T.RIM.x - P.X) * s, (T.RIM.y - P.Y) * s)
	rim:SetSize(T.RIM.w * s, T.RIM.h * s)
	-- (The game's own painter: the cloth's and the rim's colors, the emblem's picture, its color and its width.)
	SetLargeGuildTabardTextures("player", emblem, t, rim)
end
local function Face(h, framed)
	if not h.nativeTitle then return end   -- (not a window: made with its window's parts)
	local owner = h.owner
	local words = Titled(Speaker(owner))
	h.nativeTitle:SetText(words or "")
	h.nativeTitle:SetShown(framed and words ~= nil and words ~= "")
	PlaceTitle(h)
	owner = Speaker(owner)
	local P = Of(h).PORTRAIT
	local t = h.nativePortrait
	-- (What the look shows in such a window, by what the window says of itself.)
	local said = h.nativeSaid
	if not said then
		said = {}
		h.nativeSaid = said
	end
	said.who, said.picture = nil, nil
	if owner then said.who, said.picture = owner.shyWho, owner.shyPicture end
	local picture, how, what, l, r, top, bottom
	if owner then picture, how, what, l, r, top, bottom = Pictured(Of(h), owner.shyIs, said) end
	-- (A game icon fills the circle, in its own colors.)
	local icon = owner and owner.shyPortraitIcon or nil
	if how == "file" then icon = what end
	local whole = picture ~= nil and not picture.icon
	h.nativeIcon = icon ~= nil or picture ~= nil
	local mark = icon or (owner and (owner.shyPortrait or (owner.shyIcon ~= Shy.core.mark and owner.shyIcon))) or nil
	-- (A guild's tabard: its cloth on the portrait, its emblem and rim on two more, made the first time one shows.)
	local T = how == "tabard" and what or nil
	if T then UI.LookMade(h, "nativeTabard") end
	h.nativeTabard = T
	if h.nativeEmblem then
		local on = T ~= nil and framed and not Bare(h)
		h.nativeEmblem:SetShown(on)
		h.nativeTabardRim:SetShown(on)
	end
	if T then
		Shy.Theme.mipped[t] = nil
		t:SetTexture(T.CLOTH.file)
		t:SetTexCoord(T.CLOTH.cut[1], T.CLOTH.cut[2], T.CLOTH.cut[3], T.CLOTH.cut[4])
		h.nativeTabardRim:SetTexture(T.RIM.file)
		h.nativeTabardRim:SetTexCoord(T.RIM.cut[1], T.RIM.cut[2], T.RIM.cut[3], T.RIM.cut[4])
		t:RemoveMaskTexture(h.nativeMask)
		t:RemoveMaskTexture(h.nativeIconMask)
		return SizePortrait(h)
	end
	if how == "unit" then
		-- (Not a file: what UI.Mipped kept of the last one is let go, so nothing lays that file again.)
		Shy.Theme.mipped[t] = nil
		SetPortraitTexture(t, what)
	else
		-- (Its own colors: the mark's color drawing, where it has the family's two.)
		if P.PLAIN and not icon and type(mark) == "string" and mark:find("Mark$") then mark = mark .. "Color" end
		UI.Mipped(t, mark or PORTRAIT.ART)
	end
	if l then
		t:SetTexCoord(l, r, top, bottom)
	else
		local crop = (icon and not whole) and PORTRAIT.CROP or 0
		t:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
	end
	t:RemoveMaskTexture(h.nativeMask)
	t:RemoveMaskTexture(h.nativeIconMask)
	-- (An icon smaller than the ring is cut round at its own size. One that fills it is cut as the ring is.)
	t:AddMaskTexture((icon and not whole and P.ICON < 1) and h.nativeIconMask or h.nativeMask)
	if h.nativeIcon or P.PLAIN then
		t:SetVertexColor(1, 1, 1)
	elseif mark and (owner.shyPortraitTint or not owner.shyPortrait) then
		Shy.Theme.Tint(t, Shy.Theme.Accent)
	else
		t:SetVertexColor(1, 1, 1)
	end
	SizePortrait(h)
end

-- Its head placed again (UI\Windows.lua's PlaceHead): the × seated as this look seats it, one come since it was dressed too.
function UI.OnHeadPlaced(h)
	if FRAMES[h.look] then Close(h) end
end

-- Said anew (UI.WindowTitle), or its bar busier or quieter (UI.HeadBusy): its title bar's words with it.
function UI.OnWindowTitle(box)
	local h = box and box.shyLook
	if not (h and h.nativeTitle and FRAMES[h.look]) then return end
	Face(h, Framed(h))
	if box.head and box.head.Place then box.head:Place() end
end

-- A head's line: a hairline of our metal along it, the top edge of the small line round a piece (its keyline, two
-- texels of lit metal, its inner keyline and the soft shadow under them). Lit in the piece's color as our line round
-- the piece is, so it follows yours. The metal lies on the line, its keyline a texel over it; the flat line itself is
-- put away (lineAlpha).
local HAIR = { spec = METAL.SMALL, over = 1 }
local function HeadLine(owner, line)
	local t = owner:CreateTexture(nil, "ARTWORK", nil, 0)
	LineWear(t, HAIR.spec, "TopEdge", LineColor(owner))
	t:SetPoint("TOPLEFT", line, "TOPLEFT", 0, HAIR.over)
	t:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, HAIR.over)
	return { t }
end

-- A window's own head line, and all laid on it, put away while this look is worn: the frame's title bar is its head,
-- as in the game's own windows. A piece on screen keeps its hairline. Given back when another look is worn.
-- (The look's half of it alone, UI.LineAway: a fold or a head that wants it shows it again once another look is worn.)
local function Line(h, on)
	if not Window(h) then return end
	local line = h.owner.shyLine
	if not line then return end
	if on then
		UI.LineAway(line, true)
	elseif line.shyAway then
		UI.LineAway(line, false)
	end
end

-- The window's own head (its words, its logotype and its icon) put away while this look titles it: the title bar's
-- words and the portrait stand for them. Given back when another look is worn.
local function Head(h, on)
	if not Mine(h) then return end
	local owner = h.owner
	local head = on and Titles(h) or (owner and Speaker(owner).head)
	if not head then return end
	if head.title then head.title:SetAlpha(on and 0 or 1) end
	if head.icon then head.icon:SetAlpha(on and 0 or 1) end
end

local function Build(h, kit)
	local owner = kit.owner
	-- (Its pieces on a frame of their own over what the window holds, as the game's NineSlice is: never covered.)
	local holder = CreateFrame("Frame", nil, owner)
	holder:SetAllPoints(owner)
	holder:EnableMouse(false)
	h.nativeHolder = holder
	for _, c in ipairs(CORNERS) do Wear(kit.Reg(c.key, holder:CreateTexture(nil, "OVERLAY", nil, 2)), c) end
	for _, e in ipairs(EDGES) do Wear(kit.Reg(e.key, holder:CreateTexture(nil, "OVERLAY", nil, 1)), e) end
	-- A window's own parts, and each ground a piece on screen stands on: made the first time the piece wears them
	-- (Made). A housing is mostly one kind all its life, so it makes one set.
	kit.Later("nativeWindow", function()
		-- The portrait, under the corner's ring (the ring is the corner piece's own art).
		local ground = kit.Reg("nativePortraitBg", holder:CreateTexture(nil, "OVERLAY", nil, -2))
		ground:SetColorTexture(PORTRAIT.GROUND[1], PORTRAIT.GROUND[2], PORTRAIT.GROUND[3], 1)
		local fox = kit.Reg("nativePortrait", holder:CreateTexture(nil, "OVERLAY", nil, -1))
		UI.Mipped(fox, PORTRAIT.ART)
		local mask = holder:CreateMaskTexture()
		mask:SetTexture(PORTRAIT.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(ground)
		ground:AddMaskTexture(mask)
		fox:AddMaskTexture(mask)
		h.nativeMask = mask
		-- (A game icon in it is square: cut round at its own size, a ring of the ground round it.)
		h.nativeIconMask = holder:CreateMaskTexture()
		h.nativeIconMask:SetTexture(PORTRAIT.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		h.nativeIconMask:SetAllPoints(fox)
		-- (A guild's tabard in the ring, for a look that shows one there: its emblem and its rim, over the cloth.)
		kit.Later("nativeTabard", function()
			kit.Reg("nativeEmblem", holder:CreateTexture(nil, "OVERLAY", nil, 0)):Hide()
			kit.Reg("nativeTabardRim", holder:CreateTexture(nil, "OVERLAY", nil, 1)):Hide()
		end)
		-- The title, in the game's own font, over the frame (the head's level: its TitleContainer's).
		local titleHost = CreateFrame("Frame", nil, owner)
		titleHost:SetAllPoints(owner)
		titleHost:EnableMouse(false)
		h.nativeTitleHost = titleHost
		local title = kit.Reg("nativeTitle", titleHost:CreateFontString(nil, "OVERLAY", TITLE.FONT))
		title:SetWordWrap(false)
		-- (Over our fill, under everything a window holds.)
		local bg = kit.Reg("nativeBg", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
		bg:SetTexture(BG.FILE, "REPEAT", "REPEAT")
		bg:SetHorizTile(true)
		bg:SetVertTile(true)
		local streaks = kit.Reg("nativeStreaks", owner:CreateTexture(nil, "BACKGROUND", nil, -4))
		streaks:SetAtlas(BG.STREAKS, true)
		streaks:SetHorizTile(true)
	end)
	-- A flat ground's foot, where the look rounds its corners: the two corners and the run between them.
	kit.Later("nativeFlat", function()
		for _, key in ipairs({ "nativeFlatL", "nativeFlatR", "nativeFlatFoot" }) do
			kit.Reg(key, owner:CreateTexture(nil, "BACKGROUND", nil, -5))
		end
	end)
	-- A piece's ground, cut at its line's notched corners. A texture takes three masks at most, so each that runs top to
	-- foot is two: its top takes the top corners' masks, the rest the foot's. Laid by Fit (LayGround).
	h.nativeNotch = {}
	for _, def in ipairs(NOTCHES) do
		local m = owner:CreateMaskTexture()
		UI.Mipped(m, Shy.MEDIA .. "Bevel" .. def[1], "CLAMPTOWHITE", "CLAMPTOWHITE")
		h.nativeNotch[#h.nativeNotch + 1] = { mask = m, point = def[2], top = def.top == true }
	end
	local function Notched(top, body)
		for _, c in ipairs(h.nativeNotch) do
			if c.top then top:AddMaskTexture(c.mask) elseif body then body:AddMaskTexture(c.mask) end
		end
	end
	-- (A hover's ground: the game's tooltip's own, in place of our fill.)
	kit.Later("nativeTip", function()
		local tipGround = kit.Reg("nativeTipBg", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
		tipGround:SetAtlas(TIP.CENTER)
		kit.Reg("nativeTipTop", owner:CreateTexture(nil, "BACKGROUND", nil, -5)):SetAtlas(TIP.CENTER)
		Notched(h.nativeTipTop, tipGround)
	end)
	kit.Later("nativeGround", function()
		for _, key in ipairs({ "nativeRockTop", "nativeRock" }) do
			local t = kit.Reg(key, owner:CreateTexture(nil, "BACKGROUND", nil, -5))
			t:SetTexture(BG.FILE, "REPEAT", "REPEAT")
			t:SetHorizTile(true)
			t:SetVertTile(true)
		end
		-- (The meter's dark, its soft top and its body cut from the one picture, its soft sides and foot cut off.)
		local info = C_Texture.GetAtlasInfo(HUD.GROUND)
		local file = info and (info.file or info.filename)
		h.nativeHudArt = file ~= nil
		for i, key in ipairs({ "nativeHudTop", "nativeHud" }) do
			local t = kit.Reg(key, owner:CreateTexture(nil, "BACKGROUND", nil, -4))
			if file then
				local l, r, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
				local cut, foot = top + (bottom - top) * HUD.FADE, top + (bottom - top) * HUD.FOOT
				t:SetTexture(file)
				t:SetTexCoord(l + (r - l) * HUD.SIDES[1], l + (r - l) * HUD.SIDES[2], i == 1 and top or cut, i == 1 and cut or foot)
			end
		end
		kit.Reg("nativeHudBand", owner:CreateTexture(nil, "BACKGROUND", nil, -3)):SetAtlas(HUD.BAND)
		Notched(h.nativeRockTop, h.nativeRock)
		Notched(h.nativeHudTop, h.nativeHud)
		Notched(h.nativeHudBand)
	end)
	-- (A veil of the piece's own fill, where it stands on no ground of the game's: the fill's color, UI.SetFill.)
	kit.Later("nativeVeil", function()
		for _, key in ipairs({ "nativeVeilTop", "nativeVeil" }) do
			Shy.Theme.Paint(kit.Reg(key, owner:CreateTexture(nil, "BACKGROUND", nil, -5)), function()
				local paint = h.fillPaint
				if not paint then return 0, 0, 0, 0 end
				if not Tipped(h) then return paint() end
				-- (Under a hover's ground: only what the game's art lets through is filled in.)
				local r, g, b, a = paint()
				return r, g, b, max(0, 1 - (1 - a) / (1 - TIP.ART))
			end)
		end
		Notched(h.nativeVeilTop, h.nativeVeil)
	end)
	-- (What a look's own housing lays under a piece: its ground, and its head's band over it. HouseDress.)
	kit.Later("nativeHouse", function()
		kit.Reg("nativeHouseBg", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
		kit.Reg("nativeHouseBand", owner:CreateTexture(nil, "BACKGROUND", nil, -3))
	end)
	h.refill = function()
		if not h.nativeVeil then return end
		Shy.Theme.Rewear(h.nativeVeilTop)
		Shy.Theme.Rewear(h.nativeVeil)
	end
end

-- The parts of the kind the piece is, made as it first wears them (Build): a window's, or the ground it stands on.
local function Made(h)
	if Framed(h) then return UI.LookMade(h, "nativeWindow") end
	-- (In its look's own housing: that housing's ground, and the piece's own fill where it keeps it.)
	local house = House(h)
	if house then
		local made = UI.LookMade(h, "nativeHouse")
		if house.veil and UI.LookMade(h, "nativeVeil") then made = true end
		if house.veil and Tipped(h) then
			h.nativeVeilTop:SetDrawLayer("BACKGROUND", TIP.UNDER)
			h.nativeVeil:SetDrawLayer("BACKGROUND", TIP.UNDER)
		end
		return made
	end
	if Tipped(h) then
		-- (Its own fill too, a sublevel under the game's ground.)
		if UI.LookMade(h, "nativeVeil") then
			h.nativeVeilTop:SetDrawLayer("BACKGROUND", TIP.UNDER)
			h.nativeVeil:SetDrawLayer("BACKGROUND", TIP.UNDER)
		end
		return UI.LookMade(h, "nativeTip")
	end
	if Grounded(h) then return UI.LookMade(h, "nativeGround") end
	if Lined(h) then return UI.LookMade(h, "nativeVeil") end
	return false
end

-- The rock and its streaks, tinted alike.
local ROCKS = { "nativeBg", "nativeStreaks", "nativeRockTop", "nativeRock" }
-- A part shown or hidden, if the piece made it.
local function Shown(t, on)
	if t then t:SetShown(on) end
end

-- A look's own housing under a piece (House), in the look's art.
-- Art of the look's on `t`, by its name: the name itself where it gives this art (cut in nine as the game cuts it),
-- else its file and rect. A color in its place: `name` a list.
local function HouseArt(t, F, name)
	local info = type(name) == "string" and F.Info(name) or nil
	local art = info or name
	if t.nativeArt == art then return end
	t.nativeArt = art
	t:ClearTextureSlice()
	if type(name) ~= "string" then
		UI.LookWear(t, HOUSED.WHITE, "CLAMP", "CLAMP")
		t:SetTexCoord(0, 1, 0, 1)
	elseif not info or info.same then
		UI.LookWear(t, { atlas = name })
		t:SetAtlas(name, false, nil, true)   -- (whole: an atlas keeps a crop set before it)
	else
		F.Put(t, name, info, 0, 1, 0, 1)
	end
end
local function HouseDress(h, house)
	local bg, band = h.nativeHouseBg, h.nativeHouseBand
	if not bg then return end
	local art = house and (house.ground or house.center or house.fill) or nil
	bg:SetShown(art ~= nil)
	band:SetShown(house ~= nil and house.band ~= nil and (h.zoneHead or 0) > METAL.GROUND + 2)
	if not house then return end
	local F = Of(h)
	local tones = HouseTones(h)
	if art then
		HouseArt(bg, F, art)
		Shy.Theme.Tint(bg, house.ground and tones.art or house.center and tones.center or tones.fill)
	end
	if house.band then
		HouseArt(band, F, house.band)
		Shy.Theme.Tint(band, type(house.band) == "table" and tones.band or WHITE)
	end
end

local function Dress(h)
	Made(h)
	local framed = Framed(h)
	local house = House(h)
	h.nativeHouse = house
	-- (Its frame the ground's own edge: as see-through as the ground is, where a piece says how much.)
	h.nativeRim = house and house.rim or nil
	for _, list in ipairs({ CORNERS, EDGES }) do
		for _, def in ipairs(list) do
			local t = h[def.key]
			t:SetShown(Wear(t, def, h))
		end
	end
	Shown(h.nativeBg, framed)
	-- A piece on screen (the bars' housings too): the game's ground, the tooltip's, or a veil of its own fill, each cut
	-- at the line's corners. One in its look's own housing stands on that housing's (HouseDress).
	local tipped, grounded = not house and Tipped(h), not house and Grounded(h)
	local veiled = not house and Lined(h) and not tipped and not grounded
	if house then veiled = house.veil == true end
	Shown(h.nativeTipBg, tipped)
	Shown(h.nativeTipTop, tipped)
	if tipped then
		local c = rawget(_G, "TOOLTIP_DEFAULT_BACKGROUND_COLOR")
		local r, g, b = TIP.GROUND[1], TIP.GROUND[2], TIP.GROUND[3]
		if c and c.GetRGB then r, g, b = c:GetRGB() end
		h.nativeTipBg:SetVertexColor(r, g, b, 1)
		h.nativeTipTop:SetVertexColor(r, g, b, 1)
	end
	Shown(h.nativeVeilTop, veiled or tipped)
	Shown(h.nativeVeil, veiled or tipped)
	if veiled or tipped then h.refill() end
	local dark = grounded and h.nativeHudArt
	Shown(h.nativeRockTop, grounded)
	Shown(h.nativeRock, grounded)
	Shown(h.nativeHudTop, dark)
	Shown(h.nativeHud, dark)
	Shown(h.nativeHudBand, grounded and (h.zoneHead or 0) > METAL.GROUND + 2)
	-- (The meter's dark at the Background's strength, softer under the bars; the band solid as every header's strip is.)
	-- (Its colors: one function each for the housing, made once, reading what it wears now.)
	h.nativeShare = Barred(h) and HUD.BARS or 1
	local tones = h.nativeTones or NativeTones(h)
	h.nativeTones = tones
	if h.nativeHud then
		for _, t in ipairs({ h.nativeHudTop, h.nativeHud }) do Shy.Theme.Tint(t, tones.hud) end
		Shy.Theme.Tint(h.nativeHudBand, WHITE)
	end
	HouseDress(h, house)
	-- A window on the game's flat ground (its bags'): the panel's color, a little see-through, no rock or streaks.
	local flat = framed and FLAT.On(h) or nil
	if flat then
		h.nativeBg:SetColorTexture(FLAT.Color(flat))
	elseif h.nativeFlat then
		h.nativeBg:SetTexture(BG.FILE, "REPEAT", "REPEAT")
		h.nativeBg:SetHorizTile(true)
		h.nativeBg:SetVertTile(true)
	end
	h.nativeFlat = flat or nil
	-- (Its foot's rounded corners in the look's art, in the panel's color, and the same color between them.)
	local round = FLAT.Round(h, flat)
	if round then
		UI.LookMade(h, "nativeFlat")
		local F = Of(h)
		tones.flat = tones.flat or FLAT.Tone(h)
		for i, key in ipairs({ "nativeFlatL", "nativeFlatR" }) do
			local t, info = h[key], F.Info(flat.ROUND[i])
			if info then F.Put(t, flat.ROUND[i], info, 0, 1, 0, 1) end
			Shy.Theme.Tint(t, tones.flat)
		end
		h.nativeFlatFoot:SetColorTexture(FLAT.Color(flat))
		Shy.Theme.Tint(h.nativeFlatFoot, tones.plain)
	end
	Shown(h.nativeFlatL, round)
	Shown(h.nativeFlatR, round)
	Shown(h.nativeFlatFoot, round)
	Shown(h.nativeStreaks, framed and not flat and not Lidded(h))
	-- (The rock and its streaks greyed and lit in the piece's color while the switch is on, else the game's. A flat
	-- ground is the game's panel color.)
	local tinted = Tinted(h)
	h.nativeRockAccent = tinted and UI.LookAccent(h) or nil
	for _, key in ipairs(ROCKS) do
		local t = h[key]
		if t then
			local own = tinted and not (flat and key == "nativeBg")
			t:SetDesaturated(own)
			-- (The rock is the ground under what a window or a piece holds: it follows the Background.)
			Shy.Theme.Tint(t, own and tones.rock or tones.plain)
		end
	end
	Shown(h.nativePortraitBg, framed and not Bare(h))
	Shown(h.nativePortrait, framed and not Bare(h))
	Face(h, framed)
	Head(h, framed)
	Line(h, true)
	if framed then Stack(h) end
end

-- A frame shorter than its corners (a folded window's strip, at its window's scale): each foot corner shows its bend
-- and rail, each top corner down to where that begins, and the sides between them go. A strip too short for both
-- keeps the top corner's flare whole: the two overlap on the straight side they share, so no seam shows. Cut through
-- the atlas's own coordinates. `tall`: the frame's height inside its insets, in the corners' own units.
local function Cut(t, info, from, to)
	if not info then return false end
	local top, bottom = info.topTexCoord, info.bottomTexCoord
	t:SetTexture(info.file or info.filename)
	t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, top + (bottom - top) * from, top + (bottom - top) * to)
	t:SetSize(info.width, info.height * (to - from))
	return true
end
-- How much of each corner a side shows: { [piece] = units }, or nil where both corners show whole.
local function Sides(h, tall)
	local cut = nil
	local F = Of(h)
	local N = F.N
	for _, side in ipairs({ { "TopLeftCorner", "BottomLeftCorner" }, { "TopRightCorner", "BottomRightCorner" } }) do
		local tl, bl = Piece(side[1], h), Piece(side[2], h)
		local high = tl and F.Info(tl.atlas)
		local low = bl and F.Info(bl.atlas)
		-- (From the top corner's top to the foot corner's foot.)
		local span = high and low and tall + (tl.y or 0) - (bl.y or 0)
		if span and high.height + low.height > span + 0.01 then
			local straight = N.STRAIGHT[tl.atlas:lower()] or N.STRAIGHT.default
			local foot = min(low.height, N.BEND, span)
			local upper = min(high.height, span, max(span - foot, straight))
			cut = cut or {}
			cut[side[1]], cut[side[2]] = upper, max(foot, min(low.height, span - upper))
		end
	end
	return cut
end

local function Short(h, tall)
	local cut = Sides(h, tall)
	local F = Of(h)
	for _, def in ipairs(CORNERS) do
		local t = h[def.key]
		local layout = Piece(def.piece, h)
		local shown = cut and cut[def.piece]
		local info = shown and layout and F.Info(layout.atlas)
		if info then
			local top = def.point:find("TOP") ~= nil
			t.nativeCut = Cut(t, info, top and 0 or 1 - shown / info.height, top and shown / info.height or 1)
		elseif t.nativeCut then
			-- (Whole again, at the art's own size.)
			t.nativeCut = nil
			Wear(t, def, h)
			local whole = layout and F.Info(layout.atlas)
			if whole then t:SetSize(whole.width, whole.height) end
		end
	end
	h.nativeLeft:SetShown(not cut)
	h.nativeRight:SetShown(not cut)
end

-- One ground in two: its top `split` tall, the rest under it, over `to` that far in.
local function LayPair(top, body, to, l, t, r, b, split)
	top:ClearAllPoints()
	top:SetPoint("TOPLEFT", to, "TOPLEFT", l, -t)
	top:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r, -t)
	top:SetHeight(split)
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
	body:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r, b)
end
-- A piece's ground inside our line, from under its inner keyline (METAL.GROUND): even on every side, as the line's art
-- is (its shadow falls outside it), each corner cut on the line's notch. The meter's soft top lies over the head, so
-- its dark is whole from the head's line down; the title band's gold rule lies on that line.
-- A piece in its look's own housing (House): its ground laid whole under it or inside its frame, its band as tall as
-- its head, the piece's own fill inside its frame. Nothing is cut at a corner: the masks stand off the piece.
local function LayHouse(h, g, house)
	local to, inset = g.to, g.inset
	local l, t, r, b = inset[1], inset[2], inset[3], inset[4]
	for _, c in ipairs(h.nativeNotch) do
		local m = c.mask
		m:ClearAllPoints()
		m:SetPoint(c.point, to, c.point, c.point:find("LEFT") and -HOUSED.AWAY or HOUSED.AWAY, c.top and HOUSED.AWAY or -HOUSED.AWAY)
		m:SetSize(1, 1)
	end
	local frame = house.layout
	local within = frame and frame.IN or 0
	if house.veil then
		LayPair(h.nativeVeilTop, h.nativeVeil, to, l + within, t + within, r + within, b + within, 1)
	end
	local bg = h.nativeHouseBg
	local head = g.head or 0
	bg:ClearAllPoints()
	bg:SetPoint("TOPLEFT", to, "TOPLEFT", l + within, -t - within - (house.under and head or 0))
	bg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r - within, b + within)
	local band = h.nativeHouseBand
	local headed = house.band ~= nil and head > METAL.GROUND + 2
	band:SetShown(headed)
	if headed then
		-- (Art drawn larger than the header it lies on stands past the head by as much, on every side.)
		local out = house.wide and g.w * (house.wide - 1) / 2 or 0
		local up = house.tall and head * (house.tall - 1) / 2 or 0
		band:ClearAllPoints()
		band:SetPoint("TOPLEFT", to, "TOPLEFT", l - out, -t + up)
		band:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r + out, -t + up)
		band:SetHeight(head + 2 * up)
	end
end
local function LayGround(h, g)
	local house = h.nativeHouse
	if house then return LayHouse(h, g, house) end
	local to, inset, G = g.to, g.inset, METAL.GROUND
	local l, t, r, b = inset[1] + G, inset[2] + G, inset[3] + G, inset[4] + G
	local cut = Notch(h)
	for _, c in ipairs(h.nativeNotch) do
		local m = c.mask
		m:ClearAllPoints()
		m:SetPoint(c.point, to, c.point, c.point:find("LEFT") and l or -r, c.top and -t or b)
		m:SetSize(cut, cut)
	end
	local tall = g.tall - 2 * G
	if Tipped(h) then
		LayPair(h.nativeVeilTop, h.nativeVeil, to, l, t, r, b, cut)
		return LayPair(h.nativeTipTop, h.nativeTipBg, to, l, t, r, b, cut)
	end
	if not Grounded(h) then return LayPair(h.nativeVeilTop, h.nativeVeil, to, l, t, r, b, cut) end
	LayPair(h.nativeRockTop, h.nativeRock, to, l, t, r, b, cut)
	local head = g.head or 0
	local headed = head > G + 2
	local fade = headed and head - G or min(tall * HUD.FADE, HUD.FADE_MAX)
	LayPair(h.nativeHudTop, h.nativeHud, to, l, t, r, b, max(cut, min(fade, tall - cut)))
	local band = h.nativeHudBand
	band:SetShown(headed)
	band:ClearAllPoints()
	band:SetPoint("TOPLEFT", to, "TOPLEFT", l, -t)
	band:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r, -t)
	band:SetHeight(max(1, (head - G) / HUD.RULE))
end

-- How far each edge of a window's frame runs between its corners, told to a look whose art repeats by its own
-- coordinates (its Run). `w` by `tall`: the frame inside its insets, in its pieces' own units.
local RUNS = { nativeTop = { "TopLeftCorner", "TopRightCorner", true }, nativeBottom = { "BottomLeftCorner", "BottomRightCorner", true },
	nativeLeft = { "TopLeftCorner", "BottomLeftCorner" }, nativeRight = { "TopRightCorner", "BottomRightCorner" } }
local function Runs(h, F, w, tall)
	local lidded = Lidded(h)
	for _, e in ipairs(EDGES) do
		local run = RUNS[e.key]
		local a, b = Piece(run[1], h), Piece(run[2], h)
		local edge = Piece(e.piece, h)
		local ia, ib, info = a and F.Info(a.atlas), b and F.Info(b.atlas), edge and F.Info(edge.atlas)
		if ia and ib and info then
			local length
			if run[3] then
				length = w + (b.x or 0) - ib.width - (a.x or 0) - ia.width
			else
				-- (A lid's top corner is its foot's, turned over: its offset up for down.)
				local up = (lidded and LID[run[1]]) and -(a.y or 0) or (a.y or 0)
				length = tall - (ia.height - up) - (ib.height + (b.y or 0))
			end
			F.Run(h[e.key], info, length)
		end
	end
end

local function Fit(h, g)
	if Made(h) then Dress(h) end   -- (fitted before it was dressed: its parts dressed as they are made)
	local framed = Framed(h)
	Stack(h)
	-- (Our line's pieces are small: at their own size on any piece.)
	local metal = Metal(h)
	-- (In its look's own housing: a head come or gone since it was dressed is another housing, dressed again. Its
	-- frame at its own size, smaller only on a piece too small for its corners.)
	local house = metal and House(h) or nil
	if h.nativeHouse ~= house then
		h.nativeHouse = house
		Dress(h)
	end
	local frame = house and house.layout
	local s = metal and (frame and frame.LEAST and Scale(g.w, g.tall, frame.LEAST) or 1) or FrameScale(h, g.w, g.tall)
	local to, inset = g.to, g.inset
	h.nativeTo, h.nativeInset = to, inset
	-- (A maximize come since it was dressed: its corner seats two buttons. A piece grown past the game's corners or
	-- shrunk under them: the other picture. Worn again.)
	local maxi = framed and Speaker(h.owner).maxButton ~= nil or false
	-- (A row of icons on a frame's edge wears the small line, as a nameplate does: UI.NativeLine.)
	local spec = metal and (h.row and METAL.SMALL or Fitting(g.w, g.tall)) or METAL.FRAME
	if h.nativeMaxi ~= maxi or h.nativeSpec ~= spec then
		h.nativeMaxi, h.nativeSpec = maxi, spec
		for _, list in ipairs({ CORNERS, EDGES }) do
			for _, def in ipairs(list) do Wear(h[def.key], def, h) end
		end
	end
	if framed then
		Close(h)
		Face(h, true)
		Head(h, true)
	end
	Line(h, true)
	local box ={ inset[1] / s, inset[2] / s, inset[3] / s, inset[4] / s }
	-- (As NineSlice lays a corner: on the window's own corner, at the layout's offset.)
	-- (A lid's top pieces stand as its foot's do, turned over: on its own corner, their offsets up for down.)
	local lidded = Lidded(h)
	for _, c in ipairs(CORNERS) do
		local t, layout = h[c.key], Piece(c.piece, h) or {}
		t:SetScale(s)
		t:ClearAllPoints()
		local sx = c.point:find("LEFT") and box[1] or -box[3]
		local sy = c.point:find("TOP") and -box[2] or box[4]
		if lidded and LID[c.piece] then
			t:SetPoint(c.point, to, c.point, sx + (layout.x or 0), sy - (layout.y or 0))
		else
			t:SetPoint(layout.point or c.point, to, layout.relativePoint or c.point, sx + (layout.x or 0), sy + (layout.y or 0))
		end
	end
	-- (And an edge: from one corner along to the other.)
	for _, e in ipairs(EDGES) do
		local t, layout = h[e.key], Piece(e.piece, h) or {}
		local turn = (lidded and LID[e.piece]) and -1 or 1
		t:SetScale(s)
		t:ClearAllPoints()
		t:SetPoint(e.point, h[e.a], e.rel, layout.x or 0, turn * (layout.y or 0))
		t:SetPoint(e.rel, h[e.b], e.point, layout.x1 or 0, turn * (layout.y1 or 0))
	end
	if not metal and not lidded then Short(h, g.tall / s) end
	local F = Of(h)
	if F.Run and (not metal or frame) then Runs(h, F, g.w / s, g.tall / s) end
	-- (Every piece on screen, the bars' housings too: its ground inside our line.)
	if metal then LayGround(h, g) end
	if not framed then return end
	local PORTRAIT, BG = F.PORTRAIT, F.BG
	local l, top, r, b = inset[1], inset[2], inset[3], inset[4]
	-- (Its mask as far inside the portrait as the look says, the whole of it otherwise.)
	local cut = PORTRAIT.MASK_IN
	if h.nativeMaskIn ~= cut or (cut and h.nativeMaskScale ~= s) then
		h.nativeMaskIn, h.nativeMaskScale = cut, s
		local mask, ground = h.nativeMask, h.nativePortraitBg
		mask:ClearAllPoints()
		if cut then
			mask:SetPoint("TOPLEFT", ground, "TOPLEFT", cut[1] * s, -cut[2] * s)
			mask:SetPoint("BOTTOMRIGHT", ground, "BOTTOMRIGHT", -cut[3] * s, cut[4] * s)
		else
			mask:SetAllPoints(ground)
		end
	end
	-- (A window worn smaller, its corners smaller: the portrait and the ground under the bar with them.)
	h.nativePortraitBg:ClearAllPoints()
	h.nativePortraitBg:SetPoint("TOPLEFT", to, "TOPLEFT", l + PORTRAIT.X * s, -top + PORTRAIT.Y * s)
	h.nativePortraitBg:SetSize(PORTRAIT.SIZE * s, PORTRAIT.SIZE * s)
	h.nativePortrait:ClearAllPoints()
	h.nativePortrait:SetPoint("CENTER", h.nativePortraitBg, "CENTER")
	h.nativePortraitScale = s
	SizePortrait(h)
	PlaceTitle(h)
	h.nativeBg:ClearAllPoints()
	-- (Under the frame's line on each side, as far in as this layout's corners stand out.)
	local tl, tr, bl = Piece("TopLeftCorner", h), Piece("TopRightCorner", h), Piece("BottomLeftCorner", h)
	local gl, gr, gb = BG.In(BG, tl and (tl.x or 0), tr and (tr.x or 0), bl and (bl.y or 0))
	-- (The flat ground where the game's template has it: a little off the rock's place.)
	local flat, at = FLAT.On(h)
	local gt = flat and flat.TOP or BG.TOP
	if at then
		gt, gr, gb = at.TOP or gt, gr + (at.RIGHT or 0), gb + (at.FOOT or 0)
	elseif flat and Bare(h) then
		gl = gl - flat.IN
	elseif flat then
		gb = gb + flat.UP
	end
	-- (From under the title bar: the frame's art is the bar's own dark. A lid has none: its top is its foot's.)
	h.nativeBg:SetPoint("TOPLEFT", to, "TOPLEFT", l + gl * s, -top - (lidded and gb or gt) * s)
	-- (Rounded at the foot: the two corners in the ground's own, the run between them, and the rest over them.)
	local corner = FLAT.Round(h, flat) and h.nativeFlatL and Of(h).Info(flat.ROUND[1])
	if corner then
		local cw, ch = corner.width * s, corner.height * s
		for _, key in ipairs({ "nativeFlatL", "nativeFlatR", "nativeFlatFoot" }) do h[key]:ClearAllPoints() end
		h.nativeFlatL:SetSize(cw, ch)
		h.nativeFlatL:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", l + gl * s, b + gb * s)
		h.nativeFlatR:SetSize(cw, ch)
		h.nativeFlatR:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r - gr * s, b + gb * s)
		h.nativeFlatFoot:SetPoint("TOPLEFT", h.nativeFlatL, "TOPRIGHT")
		h.nativeFlatFoot:SetPoint("BOTTOMRIGHT", h.nativeFlatR, "BOTTOMLEFT")
		gb = gb + corner.height
	end
	h.nativeBg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r - gr * s, b + gb * s)
	h.nativeStreaks:ClearAllPoints()
	h.nativeStreaks:SetPoint("TOPLEFT", to, "TOPLEFT", l + max(BG.STREAK_IN, gl) * s, -top - BG.TOP * s)
	h.nativeStreaks:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r - gr * s, -top - BG.TOP * s)
	local streaks = C_Texture.GetAtlasInfo(BG.STREAKS)
	if streaks and streaks.height then h.nativeStreaks:SetHeight(streaks.height * s) end
end

-- The title bar a window's head stands on (UI.HeadBand), while this look frames it: nil otherwise.
local function Band(h)
	if not (Framed(h) and FRAMES[h.look]) or Lidded(h) then return nil end
	local F = Of(h)
	local BAR, TITLE, CLOSE = F.BAR, F.TITLE, F.CLOSE
	local inset = h.nativeInset or { 0, 0, 0, 0 }
	local band = h.nativeBand or {}
	h.nativeBand = band
	band.height, band.mid, band.control, band.text = BAR.H, inset[2] + BAR.MID, BAR.CONTROL, BAR.TEXT
	band.font = TITLE.FONT   -- (the title's own words' face: what follows them on the bar wears it too)
	band.left = inset[1] + BarLeft(h)
	-- (Clear of the ×, and the maximize and minimize beside it.)
	local speaker = Speaker(h.owner)
	band.right = inset[3] + CLOSE.SIZE * (1 + (speaker.maxButton and 1 or 0) + (speaker.minButton and 1 or 0)) + BAR.GAP
	-- (Past the title's words, when they stand at its left.)
	local title = h.nativeTitle
	local words = title and title:IsShown() and Busy(Speaker(h.owner)) and title:GetUnboundedStringWidth() or 0
	if issecretvalue(words) then words = 0 end
	band.after = band.left + (words > 0 and words + BAR.AFTER or 0)
	return band
end

local KIND = {
	name = "Native",
	docks = "ornate",
	-- A groove in the game's own chrome.
	divider = { lines = { { 0, "dark", 0.6 }, { 1, "metal", 0.35 } } },
	strength = 95,
	words = "The game's own window frame, buttons and background, as every window of the game wears them.",
	short = "The game's own windows",
	gameArt = true,   -- (the game's gryphons and bar bands stay as the game draws them)
	metal = OwnMetal,
	-- (Its windows wear no accent lines; their title bar says their name, their portrait holds the fox.)
	accentLines = false,
	titleBar = true,
	-- (A foot band in its frame's warm dark under a line of its bronze; names as the game draws them; the game's own
	-- windows keep its chrome, in the metal picked.)
	foot = { fill = CHROME.bronze.strip, fillA = CHROME.bronze.strip[4], rule = CHROME.bronze.edge, ruleA = 0.6 },
	names = 0,
	chrome = function() return UI.NativeSilver() and "silver" or "bronze" end,
	chromeColors = CHROME,
	-- (The game's own lettering on what stands at the top of the screen: its face, names in its gold, lines in white.)
	letters = { object = "GameFontNormal", title = { 1, 0.82, 0 }, under = { 1, 1, 1 } },
	-- (Our headings and names in the game's gold, as it letters its own.)
	inks = { head = { 1, 0.82, 0 } },
	-- (The rock its windows stand on, under our plaques' words: lit toward your color as theirs is, switch on.)
	floor = function(t, to, inset)
		t:SetTexture(BG.FILE, "REPEAT", "REPEAT")
		t:SetHorizTile(true)
		t:SetVertTile(true)
		local tint = Tinted()
		t:SetDesaturated(tint)
		Shy.Theme.Tint(t, tint and Lit(Shy.Theme.Accent, GROUND.ROCK) or WHITE)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", to, "TOPLEFT", inset, -inset)
		t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset, inset)
	end,
	-- (Its metal is two presets, Native Bronze and Native Silver: no control of its own.)
	options = {
		{ key = "metal", label = "Metal", kind = "choice", default = "bronze", preset = true,
			desc = "The game's frames, its action bars and the minimap in bronze, as it ships them, or in silver.",
			choices = { { value = "bronze", text = "Bronze" }, { value = "silver", text = "Silver" } } },
		{ key = "tint", label = "Tint the game's art", kind = "switch", default = false,
			desc = "The game's frames, bars and buttons in your color. Turns on when you pick a color of your own." },
	},
	-- (Windows lay the game's rock, pieces the game's rock and its meter's dark (Grounded), the rest a veil of their
	-- fill: each as dense as the Background's ground, the core's own density.)
	fill = function(r, g, b, a)
		local top = max(r, g, b, 0.01) / GROUND.FILL
		return r / top, g / top, b / top, a
	end,
	-- (The head is the frame's own title bar: no strip of ours over it.)
	strip = function() return 0, 0, 0, 0, false end,
	toneFill = function(r, g, b) return UI.LookBlend(r, g, b, 0, 0, 0, 0.5) end,
	-- (No shadow round it, as the game's windows have none. Our fill stands inside a window's frame, 4 in; on a piece on
	-- screen inside our line.)
	shade = false,
	inset = Inset,
	-- Its ring round a circle (UI.LookRingFiles): the game's own make of portrait ring, in its metal at full strength
	-- (Bronze's reads as the game's gold).
	ring = function() return UI.LookRingFiles(Shy.MEDIA .. "RingNative", RING) end,
	-- (A bar's fill in a plaque stands inside our line, its square corners under the cut metal.)
	fillIn = METAL.IN,
	-- What the window holds starts under the portrait, whatever its head's height was made for: the head is the title
	-- bar now. A window whose content keeps clear of the portrait's corner by itself (its `shyPortraitClear`: setup's
	-- walk, its page in the middle) starts under the bar instead. Its foot's band and rule stay inside the frame's foot.
	content = function(h)
		if not Framed(h) then return 0 end
		local F = Of(h)
		local BARE, BAR, N, UNDER = F.BARE, F.BAR, F.N, F.UNDER
		local owner = h.owner
		local head = owner and owner.head
		local tall = head and (head.shyUnder or head:GetHeight()) or 0
		-- (No portrait: right under the bar, though the head was made taller than the bar; its left as far in as its metal.)
		if Lidded(h) then return { BARE.IN, 0, 0, N.FOOT } end
		if Bare(h) then return { BARE.IN, BAR.H + BARE.UNDER - tall, 0, N.FOOT } end
		local clear = owner and owner.shyPortraitClear
		if type(clear) == "function" then clear = clear() end
		return { 0, math.max(0, (clear and BAR.H or UNDER) - tall), 0, N.FOOT }
	end,
	-- Content keeps clear of the frame as the game's windows keep theirs.
	border = function(h)
		local owner = h and h.owner
		local N = Of(h).N
		if not owner then return N.SIDE end
		if Lined(h) then return TIP.IN end
		if not Framed(h) then return N.SIDE end
		local s = FrameScale(h, owner:GetWidth(), owner:GetHeight())
		return { N.SIDE * s, (Lidded(h) and N.FOOT or N.TOP) * s, N.SIDE * s, N.FOOT * s }
	end,
	-- (A lined piece's corner cuts across what it holds by its line's CUT.)
	cut = function(h)
		return Lined(h) and (Spec(h).CUT or 0) or 0
	end,
	-- (Its line raised over what a lined piece holds: a fill runs on under the inner keyline to where the ground
	-- starts, so no pale seam shows between them.)
	under = function(h)
		local owner = Lined(h) and h.owner
		return owner and owner.shyLineOver and METAL.IN - METAL.GROUND or 0
	end,
	rims = false,
	-- (A framed window's ground is the game's: its rock inside the frame, the frame's own title band over it. Nothing
	-- of ours shows between the window's edge and the frame's line.)
	-- (Nor round the bars: their frame's metal stands in from its edge, and a fill of ours would show square past it.
	-- The rock lies inside it instead: Fit. A piece on screen lays its ground itself, cut at the line's corners, where
	-- our square fill would show past them: LayGround.)
	unfilled = function() return true end,
	lineAlpha = 0,   -- the flat line put away: our metal hairline stands on it
	line = HeadLine,
	band = Band,
	-- (A window with a portrait folds to a plate that holds the portrait whole. One without folds to its header's row.)
	folded = function(h)
		if Framed(h) and not Bare(h) then return Of(h).UNDER end
	end,
	edge = { "nativeTL", "nativeTR", "nativeBL", "nativeBR", "nativeTop", "nativeBottom", "nativeLeft", "nativeRight",
		"nativeBg", "nativeTipBg", "nativeStreaks", "nativePortraitBg", "nativePortrait", "nativeEmblem", "nativeTabardRim", "nativeTitle",
		"nativeTipTop", "nativeRockTop", "nativeRock", "nativeVeilTop", "nativeVeil", "nativeHudTop", "nativeHud",
		"nativeHudBand", "nativeHouseBg", "nativeHouseBand", "nativeFlatL", "nativeFlatR", "nativeFlatFoot" },
	bar = "classic",
	-- (Its icons wear the game's own frame and slot lit in your color; a bag slot's frame as the game ships it:
	-- Slot.GameMetal.)
	slot = "game",
	-- (An action button of ours wears the game's own button art itself, as the game's bars do, in its metal.)
	buttonSlot = "native",
	-- (A slot of your bags wears the game's item button, as the game's bags have it.)
	bagSlot = "native",
	ground = "game",
	build = Build,
	dress = Dress,
	fit = Fit,
	-- (A framed window's name stands in its title bar's own words: the fold's caret goes after them.)
	titleText = function(h)
		local title = h.nativeTitle
		return title and title:IsShown() and title or nil
	end,
	-- Another look worn: the head's own words and icon back, the × at its own size (the header stands it again).
	undress = function(h)
		if not Mine(h) then return end
		Head(h, false)
		Line(h, false)
		local window = h.owner and Speaker(h.owner)
		local head = window and window.head
		local b = head and head.close
		if b and b.nativeMoved then
			b:SetSize(b.nativeSize[1], b.nativeSize[2])
			for _, button in ipairs({ window.maxButton or false, window.minButton or false }) do
				if button and button.nativeSize then button:SetSize(button.nativeSize[1], button.nativeSize[2]) end
			end
			b.nativeMoved = nil
		end
	end,
}
UI.LookKind("native", KIND)

-- Another look that frames windows as this one does: its own layouts, art and measures, on this look's regions.
--   UI.GameFrame(key, frame, kind)
-- frame: what differs from this look's frame (FRAMES.native), table by table. `plain`: its art is never tinted.
-- `Run(t, info, length)`: an edge told how far it runs. kind: what its look kind says differently (UI.LookKind).
function UI.GameFrame(key, frame, kind)
	local base = FRAMES.native
	for name, value in pairs(base) do
		local own = frame[name]
		if own == nil then
			frame[name] = value
		elseif type(value) == "table" then
			for k, v in pairs(value) do
				if own[k] == nil then own[k] = v end
			end
		end
	end
	frame.key = key
	FRAMES[key] = frame
	local def = { kin = "native" }
	for k, v in pairs(KIND) do def[k] = v end
	for k, v in pairs(kind) do def[k] = v end
	return UI.LookKind(key, def)
end

-- The frame a look lays on a window, for a part that dresses one of the game's own: the worn look's, or `look`'s.
-- Its CLOSE, PORTRAIT, BAR, TITLE and UNDER are the measures. `own`: its art is not this client's, so the part lays
-- it over the game's frame (UI.GameFrameLay) and puts the game's away. `small`: it wears the small portrait.
function UI.GameFrameOf(look)
	return FRAMES[look or Shy.Theme.Look()] or FRAMES.native
end

-- A look's own art for a piece this client names `atlas`: its file and rect, as GetAtlasInfo tells one (and `coords`,
-- the rect as a list; `run`, a repeating piece's length along its run in texels). Nil for a look that draws the
-- client's own, a piece it has no art for, and one the client's own name gives already (`same`).
function UI.GamePiece(atlas, look)
	local F = UI.GameFrameOf(look)
	if not F.own then return nil end
	local info = F.Info(atlas)
	if not info or info.same then return nil end
	if not info.coords then info.coords = { info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord } end
	return info
end

-- A look's picture for the portrait of one of the game's own windows, put on `t`: a texture of the caller's laid over
-- the game's portrait. is: what the window is (as UI.Window's `is`). said: { who, picture, class, spec }, as a window
-- of ours says them. False where the look shows nothing of its own in such a window: the game's stays. With no
-- texture it only answers.
function UI.GamePortrait(t, look, is, said)
	local picture, how, what, l, r, top, bottom = Pictured(UI.GameFrameOf(look), is, said or NO_ONE)
	if not picture then return false end
	if not t then return true end
	if how == "unit" then SetPortraitTexture(t, what) else t:SetTexture(what) end
	t:SetTexCoord(l or 0, r or 1, top or 0, bottom or 1)
	return true
end

-- A look's frame laid on `frame`, a frame of the caller's that covers a game window. Again: laid anew.
--   UI.GameFrameLay(frame, { look, like = the game's NineSlice, portrait = false (none), maximize = true (two buttons) })
-- The layout is the one whose corners `like` wears. portrait and maximize say it only when they can't be read.
-- False for a look whose frame is the client's own, or a game frame of another kind: the game's stays.
do
	-- Each edge's run, as the frame is sized.
	local function Sized(frame)
		local lay = frame.shyGameFrame
		local F, layout = lay.F, lay.layout
		local w, tall = frame:GetSize()
		if not (w and tall) or issecretvalue(w) or issecretvalue(tall) then return end
		for _, e in ipairs(EDGES) do
			local run = RUNS[e.key]
			local a, b, edge = layout[run[1]], layout[run[2]], layout[e.piece]
			local ia, ib, info = F.Info(a.atlas), F.Info(b.atlas), F.Info(edge.atlas)
			if ia and ib and info then
				local length
				if run[3] then
					length = w + (b.x or 0) - ib.width - (a.x or 0) - ia.width
				else
					length = tall - (ia.height - (a.y or 0)) - (ib.height + (b.y or 0))
				end
				F.Run(lay[e.key], info, length)
			end
		end
	end
	-- The art a corner of the game's frame wears, in lower case. Nil when it can't be read.
	local function Worn(nine, piece)
		local t = nine and rawget(nine, piece)
		local atlas = type(t) == "table" and t.GetAtlas and t:GetAtlas() or nil
		if not atlas or issecretvalue(atlas) or atlas == "" then return nil end
		return atlas:lower()
	end
	-- How far a corner of the game's frame stands from the window's. Nil when it can't be read.
	local function Out(nine, piece)
		local t = rawget(nine, piece)
		local _, _, _, x = t:GetPoint(1)
		if type(x) ~= "number" or issecretvalue(x) then return nil end
		return floor(x + 0.5)
	end
	-- The look's layout (F.LIKE) whose top corners are the ones the game's frame wears: of two with the same corners,
	-- the one that stands as far out, else the first. False when it wears none of them, nil when it can't be read.
	local function Like(F, nine)
		local left, right = Worn(nine, "TopLeftCorner"), Worn(nine, "TopRightCorner")
		if not (left and right and F.LIKE) then return nil end
		local first
		for _, name in ipairs(F.LIKE) do
			local layout = F.Layout(name)
			local a, b = layout and layout.TopLeftCorner, layout and layout.TopRightCorner
			if a and a.atlas:lower() == left and b.atlas:lower() == right then
				if Out(nine, "TopLeftCorner") == a.x and Out(nine, "TopRightCorner") == b.x then return layout end
				first = first or layout
			end
		end
		return first or false
	end
	function UI.GameFrameLay(frame, opts)
		opts = opts or {}
		local F = UI.GameFrameOf(opts.look)
		if not F.own then return false end
		local layout = Like(F, opts.like)
		if layout == nil then
			local name = opts.portrait == false and F.BARE.LAYOUT or F.LAYOUT
			if opts.maximize then name = opts.portrait == false and (F.BARE.LAYOUT .. "Minimizable") or F.MINIMIZABLE end
			layout = F.Layout(name)
		end
		if not layout then return false end
		local lay = frame.shyGameFrame
		if not lay then
			lay = {}
			frame.shyGameFrame = lay
			for _, c in ipairs(CORNERS) do lay[c.key] = frame:CreateTexture(nil, "OVERLAY", nil, 2) end
			for _, e in ipairs(EDGES) do lay[e.key] = frame:CreateTexture(nil, "OVERLAY", nil, 1) end
			frame:SetScript("OnSizeChanged", Sized)
		end
		lay.F, lay.layout = F, layout
		for _, list in ipairs({ CORNERS, EDGES }) do
			for _, def in ipairs(list) do
				local t, piece = lay[def.key], layout[def.piece]
				local info = F.Info(piece.atlas)
				if not info then return false end
				F.Put(t, piece.atlas, info, 0, 1, 0, 1)
				t:SetSnapToPixelGrid(false)
				t:SetTexelSnappingBias(0)
				t:ClearAllPoints()
				if def.a then
					t:SetPoint(def.point, lay[def.a], def.rel)
					t:SetPoint(def.rel, lay[def.b], def.point)
				else
					t:SetPoint(def.point, frame, def.point, piece.x or 0, piece.y or 0)
				end
			end
		end
		Sized(frame)
		return true
	end
end

-- Its button (UI.KEY_MAKES): the game's own, as its templates make it. A button is UI-Panel-Button
-- (UIPanelButtonTemplate's), Down while held, Disabled out of use, and the template's highlight under the mouse. Cut in
-- nine: its ends 12 texels wide and its rims ROW texels tall at the art's own size (less on a piece too small for
-- them), only the middle stretched, so a tall card wears the same rim as a button (three slices sized by the height
-- swelled a card's ends and corners). At a button's own 22 the same picture as the template's. A window's × (UI.Close)
-- is the game's red close button (UIPanelCloseButton's RedButton-Exit), over the whole of it. Each wears the game art's
-- color (Slot.GameMetal): red as the game ships it, greyed and lit in the metal while the art is tinted.
do
local PANEL = "Interface\\Buttons\\UI-Panel-Button-"
-- (Texels of its 128 by 32 file: the art 80 by 22 from its top left; columns at 0, 12, 68, 80, rows at 0, ROW, 22 - ROW,
-- 22.)
local SLICE = { END = 12, TALL = 22, ROW = 7, FILE_W = 128, FILE_H = 32, ART_W = 80,
	L = { 0, 0.09375 }, M = { 0.09375, 0.53125 }, R = { 0.53125, 0.625 }, V = 0.6875 }
local ROWS = { { 0, SLICE.ROW / SLICE.FILE_H }, { SLICE.ROW / SLICE.FILE_H, (SLICE.TALL - SLICE.ROW) / SLICE.FILE_H },
	{ (SLICE.TALL - SLICE.ROW) / SLICE.FILE_H, SLICE.V } }
local COLS = { SLICE.L, SLICE.M, SLICE.R }
local EXIT = { up = "RedButton-Exit", down = "RedButton-exit-pressed", off = "RedButton-Exit-Disabled", lit = "RedButton-Highlight" }
-- The game's highlight over a button: full under the mouse, and at REST on the primary, the one button to press, so it
-- stands apart from a plain one beside it.
local GLOW = { LIT = 1, REST = 0.45 }
local EXPAND = { up = "RedButton-Expand", down = "RedButton-Expand-Pressed", off = "RedButton-Expand-Disabled" }
local CONDENSE = { up = "RedButton-Condense", down = "RedButton-Condense-Pressed", off = "RedButton-Condense-disabled" }
local HIDE = { up = "RedButton-MiniCondense", down = "RedButton-MiniCondense-pressed", off = "RedButton-MiniCondense-disabled" }
-- The make itself, for this look and any that wears the game's buttons its own way (UI.GameKeyMake). field: where a
-- button keeps this make's parts. Put(t, name): a red button's art worn by its name. inks: the ink of a button's
-- words where the look letters them itself, { rest, lit, off } (nil: the theme's). quiet: a bare button (its words or
-- glyph alone at rest) wears the button only under the mouse, held or on.
local function Make(field, Put, inks, quiet)
-- The ends and rims at the art's own size (its texel a unit at a button's 22), smaller only on a piece too small for
-- them, never past half of it: a header's small tools wear the same red button, only smaller. (Fitted as it is sized
-- too.)
local function NativeCaps(f)
	local parts = f[field]
	local w, h = f:GetSize()
	if not parts or issecretvalue(w) or issecretvalue(h) or not (w and h) or w <= 0 or h <= 0 then return false end
	local tall, edge, row = SLICE.TALL, SLICE.END, SLICE.ROW
	local k = min(1, h / tall)
	local cap, rim = min(edge * k, w / 2), min(row * k, h / 2)
	if parts.cap ~= cap or parts.rim ~= rim then
		parts.cap, parts.rim = cap, rim
		local xs = { { "LEFT", 0 }, { "LEFT", cap }, { "RIGHT", -cap }, { "RIGHT", 0 } }
		local ys = { { "TOP", 0 }, { "TOP", -rim }, { "BOTTOM", rim }, { "BOTTOM", 0 } }
		for i, t in ipairs(parts.slices) do
			local row, col = floor((i - 1) / 3) + 1, (i - 1) % 3 + 1
			local x0, x1, y0, y1 = xs[col], xs[col + 1], ys[row], ys[row + 1]
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", f, y0[1] .. x0[1], x0[2], y0[2])
			t:SetPoint("BOTTOMRIGHT", f, y1[1] .. x1[1], x1[2], y1[2])
		end
	end
	return true
end
-- A plate (UI.KeyPlate: a card, a count's well, a pill) is no button: it wears the game's inset, the inner frame its
-- windows hold their content in (InsetFrameTemplate: the marble ground inside the inner edge), never the red button
-- stretched across it. It wears the game art's color as the rest of the look does (Slot.GameMetal): the edge greyed and
-- lit in the metal while the art is tinted, the marble lit halfway as the game's grounds are. A meaning's color (its
-- tone), or your hot color while it's lit, takes the edge over that.
local INSET = { GROUND = "Interface\\FrameGeneral\\UI-Background-Marble", FOOT = -1,
	CORNERS = { { "UI-Frame-InnerTopLeft", "TOPLEFT" }, { "UI-Frame-InnerTopRight", "TOPRIGHT" },
		{ "UI-Frame-InnerBotLeftCorner", "BOTTOMLEFT" }, { "UI-Frame-InnerBotRight", "BOTTOMRIGHT" } },
	-- An edge runs between two corners, as NineSlice lays it: its atlas, its corners, their points.
	SIDES = { { "_UI-Frame-InnerTopTile", 1, 2, "TOPLEFT", "TOPRIGHT", "TOPRIGHT", "TOPLEFT" },
		{ "_UI-Frame-InnerBotTile", 3, 4, "BOTTOMLEFT", "BOTTOMRIGHT", "BOTTOMRIGHT", "BOTTOMLEFT" },
		{ "!UI-Frame-InnerLeftTile", 1, 3, "TOPLEFT", "BOTTOMLEFT", "BOTTOMLEFT", "TOPLEFT" },
		{ "!UI-Frame-InnerRightTile", 2, 4, "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMRIGHT", "TOPRIGHT" } } }
local function InsetBuild(f)
	local ground = f:CreateTexture(nil, "BACKGROUND", nil, 0)
	ground:SetTexture(INSET.GROUND, "REPEAT", "REPEAT")
	ground:SetHorizTile(true)
	ground:SetVertTile(true)
	ground:SetAllPoints()
	local corners, edges = {}, {}
	for i, c in ipairs(INSET.CORNERS) do
		local t = f:CreateTexture(nil, "BACKGROUND", nil, 2)
		t:SetAtlas(c[1], true)
		t:SetPoint(c[2])
		corners[i], edges[#edges + 1] = t, t
	end
	for _, side in ipairs(INSET.SIDES) do
		local t = f:CreateTexture(nil, "BACKGROUND", nil, 2)
		t:SetAtlas(side[1], true)
		t:SetPoint(side[4], corners[side[2]], side[6])
		t:SetPoint(side[5], corners[side[3]], side[7])
		edges[#edges + 1] = t
	end
	f[field].inset = { ground = ground, edges = edges }
	local all = { ground }
	for _, t in ipairs(edges) do all[#all + 1] = t end
	return all
end
-- The game's inset laid on nine textures of the caller's: the marble first, then the four corners and the four edges.
-- It runs from (left, top) to (right, bottom), counted from `to`'s top left. The foot's corners stand one under it, as
-- the inset's layout has them.
function UI.GameInsetLay(parts, to, left, top, right, bottom)
	local ground = parts[1]
	ground:SetTexture(INSET.GROUND, "REPEAT", "REPEAT")
	ground:SetHorizTile(true)
	ground:SetVertTile(true)
	ground:ClearAllPoints()
	ground:SetPoint("TOPLEFT", to, "TOPLEFT", left, -top)
	ground:SetPoint("BOTTOMRIGHT", to, "TOPLEFT", right, -bottom)
	for i, c in ipairs(INSET.CORNERS) do
		local t = parts[1 + i]
		t:SetAtlas(c[1], true)
		t:ClearAllPoints()
		t:SetPoint(c[2], to, "TOPLEFT", i % 2 == 1 and left or right, i > 2 and -bottom + INSET.FOOT or -top)
	end
	for i, side in ipairs(INSET.SIDES) do
		local t = parts[5 + i]
		t:SetAtlas(side[1], true)
		t:ClearAllPoints()
		t:SetPoint(side[4], parts[1 + side[2]], side[6])
		t:SetPoint(side[5], parts[1 + side[3]], side[7])
	end
end
-- A piece of the game's art in the metal (Slot.GameMetal), or in a meaning's color (`tone`) over it, set only when it
-- changed (the metal's table is filled anew: its numbers are kept). A tone is greyed first, so it reads as itself over
-- the bronze too. (Its art changed: NativeFresh, and it is set again.)
local function InsetWear(t, c, grey, tone)
	if tone then
		if t.nativeEdge ~= tone then
			t.nativeEdge, t.nativeR = tone, nil
			t:SetDesaturated(true)
			Shy.Theme.Tint(t, tone)
		end
		return
	end
	t.nativeEdge = nil
	if t.nativeR == c[1] and t.nativeG == c[2] and t.nativeB == c[3] and t.nativeGrey == grey then return end
	t.nativeR, t.nativeG, t.nativeB, t.nativeGrey = c[1], c[2], c[3], grey
	t:SetDesaturated(grey)
	t:SetVertexColor(c[1], c[2], c[3])
end
local function NativeFresh(t) t.nativeEdge, t.nativeR = nil, nil end
local function InsetMark(f, lit)
	local parts = f[field]
	for _, t in ipairs(parts.slices) do t:Hide() end
	parts.glow:Hide()
	parts.exit:Hide()
	parts.exitLit:Hide()
	local s = f.shyPress
	local tone = (s and s.tone) or (lit and UI.colors.hot) or nil
	local GameMetal = Shy.Slot.GameMetal
	local ground, groundGrey = GameMetal("well", true)
	parts.inset.ground:Show()
	InsetWear(parts.inset.ground, ground, groundGrey)
	local metal, grey = GameMetal(nil, true)
	for _, t in ipairs(parts.inset.edges) do
		t:Show()
		InsetWear(t, metal, grey, tone)
	end
end
local function NativeMark(f, lit, down, primary)
	local parts = f[field]
	if parts.inset then return InsetMark(f, lit) end
	-- (Its owner draws the look's own control in the button's place, or it is bare and at rest in a quiet make: nothing
	-- of the button shows.)
	if f.shyUnplated or (quiet and f.shyPlate == false and not (f.cross or f.maxi or f.mini)) then
		for _, t in ipairs(parts.slices) do t:Hide() end
		parts.glow:Hide()
		parts.exit:Hide()
		parts.exitLit:Hide()
		return
	end
	local off = f.dimmed or (f.IsEnabled and not f:IsEnabled())
	-- Every button in the game art's color, as the rest of the look (Slot.GameMetal): greyed and lit in the metal while
	-- its art is tinted, else the game's red. Its highlight with it.
	local metal, grey = Shy.Slot.GameMetal(nil, true)
	if f.cross or f.maxi or f.mini then
		-- (The ×, the maximize and the minimize: the game's red buttons over our glyph, the highlight added under the mouse.)
		for _, t in ipairs(parts.slices) do t:Hide() end
		parts.glow:Hide()
		local art = f.cross and EXIT or f.mini and HIDE or f.maxed and CONDENSE or EXPAND
		art = off and art.off or down and art.down or art.up
		if parts.exitArt ~= art then
			parts.exitArt = art
			Put(parts.exit, art)
			NativeFresh(parts.exit)
		end
		InsetWear(parts.exit, metal, grey)
		InsetWear(parts.exitLit, metal, grey)
		parts.exit:Show()
		parts.exitLit:SetShown(lit and not off)
		return
	end
	parts.exit:Hide()
	parts.exitLit:Hide()
	if not NativeCaps(f) then return end
	-- (A choice that is on or off: the game's button while it is on, its dark one while it isn't.)
	local s = f.shyPress
	local idle = s and s.toggle and not s.on and not down
	if parts.lit ~= "panel" then
		parts.lit = "panel"
		parts.glow:SetTexture(PANEL .. "Highlight")
		parts.glow:SetTexCoord(0, 0.625, 0, SLICE.V)
		NativeFresh(parts.glow)
	end
	-- (A meaning's color, as a plate's edge takes it, once the art is greyed. The game's red keeps its words' color.)
	local tone = grey and s and s.tone or nil
	local file = PANEL .. ((off or idle) and "Disabled" or down and "Down" or "Up")
	for i, t in ipairs(parts.slices) do
		if t.nativeFile ~= file then
			local u, v = COLS[(i - 1) % 3 + 1], ROWS[floor((i - 1) / 3) + 1]
			t.nativeFile = file
			t:SetTexture(file)
			t:SetTexCoord(u[1], u[2], v[1], v[2])
			NativeFresh(t)
		end
		InsetWear(t, metal, grey, tone)
		t:Show()
	end
	InsetWear(parts.glow, metal, grey)
	local glow = off and 0 or lit and GLOW.LIT or (primary and not down) and GLOW.REST or 0
	parts.glow:SetShown(glow > 0)
	if parts.glow:GetAlpha() ~= glow and glow > 0 then parts.glow:SetAlpha(glow) end
end
return { edge = { UI.KEY_EDGE, UI.KEY_SLICE }, own = true, inks = inks,
	-- (Painted again at rest: a maximize turned to restore while nothing about the pointer changed.)
	again = function(f)
		local s = f.shyButton
		NativeMark(f, false, false, s ~= nil and s.fill == UI.colors.fill)
	end,
	build = function(f)
		local slices = {}
		for i = 1, 9 do slices[i] = f:CreateTexture(nil, "BACKGROUND", nil, 1) end
		local glow = f:CreateTexture(nil, "ARTWORK", nil, 0)
		glow:SetTexture(PANEL .. "Highlight")
		glow:SetTexCoord(0, 0.625, 0, SLICE.V)
		glow:SetBlendMode("ADD")
		glow:SetAllPoints()
		-- The ×: over its cross (OVERLAY), the whole button.
		local exit = f:CreateTexture(nil, "OVERLAY", nil, 6)
		exit:SetAllPoints()
		local exitLit = f:CreateTexture(nil, "OVERLAY", nil, 7)
		Put(exitLit, EXIT.lit)
		exitLit:SetBlendMode("ADD")
		exitLit:SetAllPoints()
		local parts = { slices = slices, glow = glow, exit = exit, exitLit = exitLit }
		f[field] = parts
		if f.HasScript and f:HasScript("OnSizeChanged") and not (InCombatLockdown() and f:IsProtected())
			and not (Shy.IsScriptless and Shy.IsScriptless(f)) then
			f:HookScript("OnSizeChanged", NativeCaps)
		end
		local all = { glow, exit, exitLit }
		for _, t in ipairs(slices) do all[#all + 1] = t end
		if f.shyKeyPlate then
			for _, t in ipairs(InsetBuild(f)) do all[#all + 1] = t end
		end
		return all
	end,
	mark = NativeMark }
end
UI.GameKeyMake = Make
UI.KEY_MAKES.native = Make("nativeButton", function(t, atlas) t:SetAtlas(atlas) end)
end
