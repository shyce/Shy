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
local BG = { FILE = "Interface\\FrameGeneral\\UI-Background-Rock", STREAKS = "_UI-Frame-TopTileStreaks", TOP = 21, SIDE = 2, STREAK_IN = 6 }
-- The rock our windows lay, on a texture of the caller's over `to`: a game window kept in this look whose own ground
-- was put away stands on it too.
function UI.NativeGround(t, to)
	t:SetTexture(BG.FILE, "REPEAT", "REPEAT")
	t:SetHorizTile(true)
	t:SetVertTile(true)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", to, "TOPLEFT", BG.SIDE, -BG.TOP)
	t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -BG.SIDE, BG.SIDE)
end
-- How far in its content keeps from each side (the template's inset). SMALL: a window shorter or narrower than this
-- wears the frame smaller, so its corners never meet. BEND: how much of a foot corner is its rail and the bend up into
-- the side (the game's art, in its units); above that it is the side's straight line. STRAIGHT: how far down a top
-- corner its side runs straight, past the flare under its title bar (the portrait's corner flares longer).
local N = { TOP = 21, SIDE = 6, FOOT = 6, SMALL = 120, BEND = 15,
	STRAIGHT = { default = 41, ["ui-frame-portraitmetal-cornertopleftsmall"] = 54 } }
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
	return UI.LookOption(h, "metal", "native") == "silver"
end
-- Whether the game's art wears your color (the look's switch `tint`; a housing's own, a preset card's, first).
local function Tinted(h)
	if not h then return Shy.Theme.Look() == "native" and Shy.Theme.LookOption("native", "tint") == true end
	return UI.LookOption(h, "tint", "native") == true
end
UI.NativeTinted = function() return Tinted() end
local WHITE = { 1, 1, 1 }
-- A housing's ground colors in this look, one function each, made once a housing: the meter's dark at its share of
-- the Background (h.nativeShare), the rock lit in the piece's color (h.nativeRockAccent), and the game's own.
local function NativeTones(h)
	local function Ground() return UI.GroundAlpha("native") end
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
-- The game's flat ground (FlatPanelBackgroundTemplate), its bags' a little see-through: a window that asks for it
-- (`shyFlatGround`) stands on it in place of the rock. Its color is the game's; this only while that can't be read.
local FLAT = { 0.06, 0.06, 0.06, 0.88 }
-- A window made without a portrait (UI.Window's `portrait = false`: the map and the quests beside it) wears the game's
-- frame without one (ButtonFrameTemplateNoPortrait): its title centered on the whole bar, what stands on the bar from
-- BARE_LEFT in, and its content right under the bar.
-- IN: its left metal stands that much further in than the portrait frame's (the layout's corners at -8, not -13), and
-- its content with it. UNDER: what the window holds starts this far under the bar, whatever its head was made for.
local BARE = { LAYOUT = "ButtonFrameTemplateNoPortrait", LEFT = 10, IN = 5, UNDER = 3 }
-- For a game window a part dresses in this look, laid out to the same measures (ShySkin's spellbook): the title bar,
-- the title, the portrait and where content starts.
UI.NATIVE = { BAR = BAR, TITLE = TITLE, PORTRAIT = PORTRAIT, UNDER = UNDER, CLOSE = CLOSE }

-- The game's layout piece, as it stands in this client (nil should the game not have it). A window with a maximize
-- wears the minimizable layout (its top right corner seats two buttons), as the game's own do.
local function Piece(name, h)
	local owner = h and h.owner
	local layout
	if Metal(h) then
		layout = Spec(h).PIECES
	elseif Lidded(h) then
		layout = NineSliceUtil.GetLayout(BARE.LAYOUT)
		name = LID[name] or name
	elseif Portraitless(owner) then
		layout = (Speaker(owner).maxButton and NineSliceUtil.GetLayout(BARE.LAYOUT .. "Minimizable")) or NineSliceUtil.GetLayout(BARE.LAYOUT)
	else
		layout = NineSliceUtil.GetLayout(LAYOUT)
		if owner and Speaker(owner).maxButton and name == "TopRightCorner" then
			local double = NineSliceUtil.GetLayout(MINIMIZABLE)
			if double and double[name] then return double[name], double end
		end
	end
	return layout and layout[name], layout
end

-- A window of ours (UI.Panel's `window`): the only kind that wears the frame.
local function Framed(h) return Window(h) end
-- ... and one of them made without a portrait (or a body over its header, whose portrait is the header's).
local function Bare(h) return Framed(h) and (Portraitless(h.owner) or Lidded(h)) end
-- Where the bar's words and what stands on it begin, from the window's left: past the portrait, or near the edge.
local function BarLeft(h) return Bare(h) and BARE.LEFT or BAR.LEFT end

local function Scale(w, tall)
	if not w or not tall or issecretvalue(w) or issecretvalue(tall) or w <= 0 or tall <= 0 then return 1 end
	return max(0.25, min(1, min(w, tall) / N.SMALL))
end
-- ... as a housing's frame wears it: a folded window's plates at their window's open size (Speaker).
local function FrameScale(h, w, tall)
	local window = h.owner and (h.owner.shyFoldFor or h.owner.shyFoldBody)
	if not window then return Scale(w, tall) end
	local F = window.shyFold
	local open = F and F.open and window:GetHeight() or window.foldOpen or (F and F.openH) or N.SMALL
	return Scale(window:GetWidth(), open)
end

-- Where our fill stands in from the housing (the look's `inset`): 4 in, in a window's frame and inside our line.
local function Inset(_) return METAL.IN end

-- The line's light: the piece's color (yours, a preset card's, a meaning's). Native Bronze and Native Silver are the
-- Bronze and Silver colors: in Bronze it reads as the game's own bars.
local function LineColor(h) return UI.LookAccent(h) end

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
	if Metal(h) then
		LineWear(t, Spec(h), def.piece, LineColor(h))
		-- (A row of icons wears it as a nameplate does: on whole pixels.)
		if h.row then t:SetSnapToPixelGrid(true) end
		return true
	end
	local layout, whole = Piece(def.piece, h)
	local info = layout and C_Texture.GetAtlasInfo(layout.atlas)
	if not info then return false end
	t.shyLineCut = nil
	UI.LookWear(t, { atlas = layout.atlas })
	local l, r, top, bottom = 0, 1, 0, 1
	-- (A lid wears its foot piece, flipped as the foot wears it, then turned over.)
	local lid = Lidded(h) and LID[def.piece]
	local flipX, flipY = def.flipX, def.flipY
	if lid then flipY = true end
	if layout.mirrorLayout or (whole and whole.mirrorLayout) then
		if flipX then l, r = r, l end
		if flipY then top, bottom = bottom, top end
	end
	if lid then top, bottom = bottom, top end
	t:SetTexCoord(l, r, top, bottom)
	t:SetAtlas(layout.atlas, true)
	t:SetHorizTile(info.tilesHorizontally or false)
	t:SetVertTile(info.tilesVertically or false)
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	-- The metal: a window's frame greyed and lit in its color at full strength (the switch on), following a new one;
	-- else silver, or the game's own colors.
	local tint = Tinted(h)
	local silver = not tint and Silver(h)
	t:SetDesaturated(tint or silver)
	Shy.Theme.Tint(t, tint and Lit(UI.LookAccent(h), 1) or silver and SILVER or WHITE)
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
					and top - ct < LEVEL.BAND and ch < LEVEL.BAND and cl - left > (Bare(h) and 0 or TITLE.LEFT)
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
	local on = Framed(h) and h.look == "native" and h.nativeInset ~= nil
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
	title:ClearAllPoints()
	if Busy(Speaker(h.owner)) then
		title:SetJustifyH("LEFT")
		title:SetPoint("LEFT", to, "TOPLEFT", l + BarLeft(h), -top - BAR.MID)
	else
		title:SetJustifyH("CENTER")
		-- (With no portrait, as far in from the left as from the right: the middle of the whole bar.)
		title:SetPoint("LEFT", to, "TOPLEFT", l + (Bare(h) and TITLE.RIGHT or TITLE.LEFT), -top - BAR.MID)
		title:SetPoint("RIGHT", to, "TOPRIGHT", -r - TITLE.RIGHT, -top - BAR.MID)
	end
end

-- The portrait and the title bar's words, as the window says them now (its head and mark are made after it is
-- first dressed: read again at every fit).
--   The portrait: a window's own mark (an addon's, grey, worn in your color), else the fox in its own colors.
local function Face(h, framed)
	if not h.nativeTitle then return end   -- (not a window: made with its window's parts)
	local owner = h.owner
	local words = Titled(Speaker(owner))
	h.nativeTitle:SetText(words or "")
	h.nativeTitle:SetShown(framed and words ~= nil and words ~= "")
	PlaceTitle(h)
	-- (A game icon fills the circle, in its own colors.)
	owner = Speaker(owner)
	local icon = owner and owner.shyPortraitIcon or nil
	h.nativeIcon = icon ~= nil
	local mark = icon or (owner and (owner.shyPortrait or (owner.shyIcon ~= Shy.core.mark and owner.shyIcon))) or nil
	UI.Mipped(h.nativePortrait, mark or PORTRAIT.ART)
	local crop = icon and PORTRAIT.CROP or 0
	h.nativePortrait:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
	h.nativePortrait:RemoveMaskTexture(h.nativeMask)
	h.nativePortrait:RemoveMaskTexture(h.nativeIconMask)
	h.nativePortrait:AddMaskTexture(icon and h.nativeIconMask or h.nativeMask)
	if icon then
		h.nativePortrait:SetVertexColor(1, 1, 1)
	elseif mark and (owner.shyPortraitTint or not owner.shyPortrait) then
		Shy.Theme.Tint(h.nativePortrait, Shy.Theme.Accent)
	else
		h.nativePortrait:SetVertexColor(1, 1, 1)
	end
end

-- Its head placed again (UI\Windows.lua's PlaceHead): the × seated as this look seats it, one come since it was dressed too.
function UI.OnHeadPlaced(h)
	if h.look == "native" then Close(h) end
end

-- Said anew (UI.WindowTitle), or its bar busier or quieter (UI.HeadBusy): its title bar's words with it.
function UI.OnWindowTitle(box)
	local h = box and box.shyLook
	if not (h and h.nativeTitle and h.look == "native") then return end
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
	LineWear(t, HAIR.spec, "TopEdge", UI.LookAccent(owner))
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
	h.refill = function()
		if not h.nativeVeil then return end
		Shy.Theme.Rewear(h.nativeVeilTop)
		Shy.Theme.Rewear(h.nativeVeil)
	end
end

-- The parts of the kind the piece is, made as it first wears them (Build): a window's, or the ground it stands on.
local function Made(h)
	if Framed(h) then return UI.LookMade(h, "nativeWindow") end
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

local function Dress(h)
	Made(h)
	local framed = Framed(h)
	for _, list in ipairs({ CORNERS, EDGES }) do
		for _, def in ipairs(list) do
			local t = h[def.key]
			t:SetShown(Wear(t, def, h))
		end
	end
	Shown(h.nativeBg, framed)
	-- A piece on screen (the bars' housings too): the game's ground, the tooltip's, or a veil of its own fill, each cut
	-- at the line's corners.
	local tipped, grounded = Tipped(h), Grounded(h)
	local veiled = Lined(h) and not tipped and not grounded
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
	-- A window on the game's flat ground (its bags'): the panel's color, a little see-through, no rock or streaks.
	local flat = framed and h.owner.shyFlatGround == true
	if flat then
		local c = rawget(_G, "PANEL_BACKGROUND_COLOR")
		local r, g, b, a = FLAT[1], FLAT[2], FLAT[3], FLAT[4]
		if c and c.GetRGBA then r, g, b, a = c:GetRGBA() end
		h.nativeBg:SetColorTexture(r, g, b, a)
	elseif h.nativeFlat then
		h.nativeBg:SetTexture(BG.FILE, "REPEAT", "REPEAT")
		h.nativeBg:SetHorizTile(true)
		h.nativeBg:SetVertTile(true)
	end
	h.nativeFlat = flat or nil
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
local function Cut(t, atlas, from, to)
	local info = atlas and C_Texture.GetAtlasInfo(atlas)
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
	for _, side in ipairs({ { "TopLeftCorner", "BottomLeftCorner" }, { "TopRightCorner", "BottomRightCorner" } }) do
		local tl, bl = Piece(side[1], h), Piece(side[2], h)
		local high = tl and C_Texture.GetAtlasInfo(tl.atlas)
		local low = bl and C_Texture.GetAtlasInfo(bl.atlas)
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
	for _, def in ipairs(CORNERS) do
		local t = h[def.key]
		local layout = Piece(def.piece, h)
		local shown = cut and cut[def.piece]
		local info = shown and layout and C_Texture.GetAtlasInfo(layout.atlas)
		if info then
			local top = def.point:find("TOP") ~= nil
			t.nativeCut = Cut(t, layout.atlas, top and 0 or 1 - shown / info.height, top and shown / info.height or 1)
		elseif t.nativeCut then
			-- (Whole again, at the art's own size.)
			t.nativeCut = nil
			Wear(t, def, h)
			local whole = layout and C_Texture.GetAtlasInfo(layout.atlas)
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
local function LayGround(h, g)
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

local function Fit(h, g)
	if Made(h) then Dress(h) end   -- (fitted before it was dressed: its parts dressed as they are made)
	local framed = Framed(h)
	Stack(h)
	-- (Our line's pieces are small: at their own size on any piece.)
	local metal = Metal(h)
	local s = metal and 1 or FrameScale(h, g.w, g.tall)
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
	-- (Every piece on screen, the bars' housings too: its ground inside our line.)
	if metal then LayGround(h, g) end
	if not framed then return end
	local l, top, r, b = inset[1], inset[2], inset[3], inset[4]
	-- (A window worn smaller, its corners smaller: the portrait and the ground under the bar with them.)
	h.nativePortraitBg:ClearAllPoints()
	h.nativePortraitBg:SetPoint("TOPLEFT", to, "TOPLEFT", l + PORTRAIT.X * s, -top + PORTRAIT.Y * s)
	h.nativePortraitBg:SetSize(PORTRAIT.SIZE * s, PORTRAIT.SIZE * s)
	h.nativePortrait:ClearAllPoints()
	h.nativePortrait:SetPoint("CENTER", h.nativePortraitBg, "CENTER")
	local fill = h.nativeIcon and PORTRAIT.ICON or PORTRAIT.FOX
	h.nativePortrait:SetSize(PORTRAIT.SIZE * fill * s, PORTRAIT.SIZE * fill * s)
	PlaceTitle(h)
	h.nativeBg:ClearAllPoints()
	-- (From under the title bar: the frame's art is the bar's own dark. A lid has none.)
	h.nativeBg:SetPoint("TOPLEFT", to, "TOPLEFT", l + BG.SIDE * s, -top - (lidded and BG.SIDE or BG.TOP) * s)
	h.nativeBg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r - BG.SIDE * s, b + BG.SIDE * s)
	h.nativeStreaks:ClearAllPoints()
	h.nativeStreaks:SetPoint("TOPLEFT", to, "TOPLEFT", l + BG.STREAK_IN * s, -top - BG.TOP * s)
	h.nativeStreaks:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r - BG.SIDE * s, -top - BG.TOP * s)
	local streaks = C_Texture.GetAtlasInfo(BG.STREAKS)
	if streaks and streaks.height then h.nativeStreaks:SetHeight(streaks.height * s) end
end

-- The title bar a window's head stands on (UI.HeadBand), while this look frames it: nil otherwise.
local function Band(h)
	if not (Framed(h) and h.look == "native") or Lidded(h) then return nil end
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

UI.LookKind("native", {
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
		if Framed(h) and not Bare(h) then return UNDER end
	end,
	edge = { "nativeTL", "nativeTR", "nativeBL", "nativeBR", "nativeTop", "nativeBottom", "nativeLeft", "nativeRight",
		"nativeBg", "nativeTipBg", "nativeStreaks", "nativePortraitBg", "nativePortrait", "nativeTitle",
		"nativeTipTop", "nativeRockTop", "nativeRock", "nativeVeilTop", "nativeVeil", "nativeHudTop", "nativeHud",
		"nativeHudBand" },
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
})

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
-- The ends and rims at the art's own size (its texel a unit at a button's 22), smaller only on a piece too small for
-- them, never past half of it: a header's small tools wear the same red button, only smaller. (Fitted as it is sized
-- too.)
local function NativeCaps(f)
	local parts = f.nativeButton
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
local INSET = { GROUND = "Interface\\FrameGeneral\\UI-Background-Marble",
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
	f.nativeButton.inset = { ground = ground, edges = edges }
	local all = { ground }
	for _, t in ipairs(edges) do all[#all + 1] = t end
	return all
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
	local parts = f.nativeButton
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
	local parts = f.nativeButton
	if parts.inset then return InsetMark(f, lit) end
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
			parts.exit:SetAtlas(art)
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
UI.KEY_MAKES.native = { edge = { UI.KEY_EDGE, UI.KEY_SLICE }, own = true,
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
		exitLit:SetAtlas(EXIT.lit)
		exitLit:SetBlendMode("ADD")
		exitLit:SetAllPoints()
		local parts = { slices = slices, glow = glow, exit = exit, exitLit = exitLit }
		f.nativeButton = parts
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
