-- The Native look, and the code for every look built from the game's art (Retail and Classic register their frames
-- through UI.GameFrame below).
-- Windows get the frame Blizzard's windows have: portrait, title bar, close button and background. Its art and offsets
-- come from NineSliceUtil's layouts, so our windows match the game's.
-- Other pieces (chat, the meter, tooltips) get "our line", a thin metal frame from Media, around one of the game's
-- backgrounds. A look can replace that with other frames (House).
local UI = Shy.UI
local floor, max, min = math.floor, math.max, math.min

-- HeldBagLayout is the bags' frame, whose portrait ring fits a 36 unit portrait. A window with a maximize button takes
-- its top right corner from the other layout, which has room for two buttons.
local LAYOUT, MINIMIZABLE = "HeldBagLayout", "PortraitFrameTemplateMinimizable"
-- piece: its name in the layout. key: its field on the housing. Edges run from piece a to piece b.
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
-- A window's background: tiled rock with streaks along its top. TOP, SIDE: its insets. STREAK_IN: the streaks' inset.
-- It must end under the frame's metal. LEFT, RIGHT, FOOT: where the metal is within a corner's art, measured from the
-- corner's outer edge. BG.In adds the corner's offset, which differs with and without a portrait.
local BG = { FILE = "Interface\\FrameGeneral\\UI-Background-Rock", STREAKS = "_UI-Frame-TopTileStreaks", TOP = 21, SIDE = 2, STREAK_IN = 6,
	LEFT = 15, RIGHT = 4, FOOT = 10 }
-- Returns the background's left, right and bottom insets. left, right, foot: the corners' offsets from the window, nil
-- if unknown. B: a look's BG table.
function BG.In(B, left, right, foot)
	return left and B.LEFT + left or B.SIDE, right and B.RIGHT - right or B.SIDE, foot and B.FOOT + foot or B.SIDE
end
-- Returns the x, y offset of a piece of a game frame's NineSlice, or nil if it can't be read.
function BG.Stands(nine, piece)
	local t = type(nine) == "table" and rawget(nine, piece) or nil
	if type(t) ~= "table" or not t.GetPoint then return nil end
	local _, _, _, x, y = t:GetPoint(1)
	if type(x) ~= "number" or type(y) ~= "number" or issecretvalue(x) or issecretvalue(y) then return nil end
	return x, y
end
-- Puts the window background on a texture, over the frame `to`. For game windows whose own background is hidden.
-- nine: the game frame's NineSlice. laid: or the frame UI.GameFrameLay was used on. They give the insets.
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
	UI.GameTint(t, UI.NATIVE_GROUND_LIT)
end
-- TOP, SIDE, FOOT: the content's insets. SMALL: below this width or height the frame is scaled down, so its corners
-- don't overlap. BEND: the height of a bottom corner's art before its side is straight. STRAIGHT: how far down a top
-- corner's art its side becomes straight, by atlas.
local N = { TOP = 21, SIDE = 6, FOOT = 6, SMALL = 120, BEND = 15,
	STRAIGHT = { default = 41, ["ui-frame-portraitmetal-cornertopleftsmall"] = 54 } }
-- Look key -> its frame table (FRAMES.native below; others through UI.GameFrame).
local FRAMES = {}
-- Returns the frame table for a housing. A look can give a housing another one, with its For(h).
local function Of(h)
	local F = FRAMES[h and h.look] or FRAMES[Shy.Theme.Look()] or FRAMES.native
	local For = F.For
	return For and For(h) or F
end
-- Whether h is the main housing of the frame h.owner. A window can have a second one, behind its side tabs, which must
-- not touch the window's frame, header or close button.
local function Mine(h)
	local owner = h.owner
	return owner ~= nil and (owner.shyLook == nil or owner.shyLook == h)
end
local function Window(h) return h ~= nil and Mine(h) and h.owner.shyWindow == true end
-- While a window folds, Fold.lua uses two extra frames ("plates") in its place: one for the header (shyFoldFor is the
-- window) and one for the body (shyFoldBody). Speaker returns the window the title, portrait and buttons come from.
local function Speaker(owner) return owner and owner.shyFoldFor or owner end
local function Portraitless(owner) return owner ~= nil and Speaker(owner).shyPortraitless == true end
-- Returns the window header that is on this housing now, or nil. While folded, that's the header plate's housing.
local function Titles(h)
	local owner = h and h.owner
	local head = owner and Speaker(owner).head
	if not head or (head._house or owner) ~= owner then return nil end
	return head
end
-- The body plate has no title bar, and neither has a window panel made with `bar` = false (shyBarless). Its top uses the
-- bottom's art, flipped (LID: top piece -> bottom piece).
local LID = { TopLeftCorner = "BottomLeftCorner", TopRightCorner = "BottomRightCorner", TopEdge = "BottomEdge" }
local function Lidded(h)
	local owner = h and h.owner
	return owner ~= nil and (owner.shyFoldBody ~= nil or owner.shyBarless == true)
end
-- A housing around action bars (UI.Panel's `bars`).
local function Barred(h) return h.bars == true and not Window(h) end
-- Our tooltips (h.tip) use the game's tooltip background (CENTER) inside our line.
--   IN      the content's inset
--   GROUND  its color if TOOLTIP_DEFAULT_BACKGROUND_COLOR is missing
--   ART     the alpha in that art. The piece's fill is drawn below it, at sublevel UNDER, to make up the difference
local TIP = { CENTER = "Tooltip-NineSlice-Center", IN = 4, GROUND = { 0.09, 0.09, 0.19 }, ART = 0.765, UNDER = -6 }
local function Tipped(h) return h ~= nil and h.tip == true and not Window(h) end
-- Our line, for every piece that isn't a window: white art to tint, 1 texel per unit, with cut corners and a shadow at
-- the right and bottom. Three sizes, as corners that overlap look wrong on a small piece (Fitting picks one).
--   CORNER   the widths of the art's corners: left, top, right, bottom. Between them is 1 texel for the edges
--   NOTCH    how far the line cuts off a corner, in texels
--   CUT      how far its inner edge cuts off a corner of the content, along each side from IN
--   OUT      how far the shadow goes past the piece
--   IN       the content's inset
--   GROUND   the background's inset. Less than IN: it must reach under the line's soft inner edge, or a pale seam shows
local METAL = {
	FRAME = { FILE = Shy.MEDIA .. "NativeFrame", CORNER = { 17, 16, 22, 23 }, NOTCH = 5 },
	LINE = { FILE = Shy.MEDIA .. "NativeLine", CORNER = { 12, 12, 14, 14 }, CUT = 3, NOTCH = 5 },
	SMALL = { FILE = Shy.MEDIA .. "NativeLineSmall", CORNER = { 7, 7, 11, 11 }, CUT = 0, NOTCH = 2 },
	OUT = 4, IN = 4, GROUND = 3,
}
do
	for _, spec in ipairs({ METAL.FRAME, METAL.LINE, METAL.SMALL }) do
		local l, t, r, f = spec.CORNER[1], spec.CORNER[2], spec.CORNER[3], spec.CORNER[4]
		local w, h, o = l + 1 + r, t + 1 + f, METAL.OUT
		-- xm, ym: the middle of the 1 texel strip, so an edge can be stretched to any length.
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
		-- The smallest side on which the corners don't overlap.
		spec.LEAST = math.max(l + r, t + f) - o
	end
end
local function Lined(h)
	return h ~= nil and not Barred(h) and not Window(h)
end
local function Metal(h) return h ~= nil and (Barred(h) or Lined(h)) end
-- Which size of our line a housing has. Fit sets h.nativeSpec.
local function Spec(h)
	if h == nil then return METAL.LINE end
	return h.nativeSpec or METAL.FRAME
end
-- How much to cut off the background's corners, along each side. The line's inner edge is 5 texels from its outer one.
local function Notch(h)
	return max(1, Spec(h).NOTCH + 5 - 2 * METAL.GROUND)
end
-- The background of these pieces: the rock, then the art of the game's damage meter over it.
--   GROUND, BAND  the meter's dark background (154 x 148 texels) and its title band
--   FADE          the share of GROUND that fades in at the top. It's drawn over the header; with no header it covers
--                 this share of the piece, at most FADE_MAX units
--   SIDES, FOOT   where to crop GROUND's soft edges
--   RULE          where the gold rule ends in BAND, which goes on the header's line
--   BARS          GROUND's alpha behind action bars, to let some rock show
local HUD = { GROUND = "damagemeters-background", FADE = 51 / 148, FADE_MAX = 60, SIDES = { 6 / 154, 148 / 154 },
	FOOT = 141 / 148, BAND = "ui-damagemeters-header-bar", RULE = 24 / 28, BARS = 0.8 }
-- Whether a piece has that background. Tooltips have the game's; panels in a window (solid), small pieces (mini) and
-- rows of icons (row) only have their fill, called the "veil" below.
local function Grounded(h)
	if not Metal(h) or Tipped(h) then return false end
	if Barred(h) or h.cap or h.slim then return true end
	return not h.solid and not h.mini and not h.row
end
-- AWAY: how far outside a corner's mask is moved when nothing is cut. WHITE: the file for a plain color.
local HOUSED = { AWAY = 64, WHITE = "Interface\\Buttons\\WHITE8X8" }
-- Returns a look's housing for a piece, or nil for our line. They're in the HOUSE field of its frame table, and the
-- first that fits is used:
--   tip      a tooltip
--   bars     around action bars
--   by       by UI.Panel's `is`, such as by.meter. It may have an `alone` one, for a piece that isn't in a column
--            (UI.ColumnDress), and a `ringed` one, for the round minimap (UI.RingDress)
--   panel    a panel in a window
--   card     a notice
--   piece    any other piece
-- The fields of a housing, all optional:
--   layout   its frame, like a NineSliceUtil layout. IN: the background's inset. LEAST: a smaller piece has the frame
--            scaled down
--   ground   an atlas under the whole piece
--   center   or an atlas inside the frame, tinted `color`, the name of a global color
--   fill     or a color inside the frame
--   band     an atlas or a color along the header. wide, tall: the art's size over the size of the header it's for
--   plate    or art in three parts under the whole piece: { look, art, ends = { left, right }, tall }. look: the one the
--            art belongs to. ends, tall: the widths of the parts that don't stretch and the height, in the art's units
--   alpha    the background's alpha, instead of the Background setting
--   veil     true: also show the piece's fill
--   rim      true: the frame has the background's color and alpha
local function House(h)
	local H = Of(h).HOUSE
	if not H or not Metal(h) then return nil end
	if Tipped(h) then return H.tip end
	if Barred(h) then return H.bars end
	local own = h.is and H.by and H.by[h.is]
	if own then return h.alone and own.alone or h.ringed and own.ringed or own end
	if h.solid then return H.panel end
	if h.read or h.notice then return H.card end
	return H.piece
end
-- Returns the largest size of our line that fits a piece. LINE if its size is secret or unknown.
local function Fitting(w, tall)
	if type(w) ~= "number" or type(tall) ~= "number" or issecretvalue(w) or issecretvalue(tall) then return METAL.LINE end
	local least = min(w, tall)
	if least >= METAL.FRAME.LEAST then return METAL.FRAME end
	if least >= METAL.LINE.LEAST then return METAL.LINE end
	return METAL.SMALL
end
-- The masks that cut a background's corners at 45 degrees: { Media\Bevel file, point }.
local NOTCHES = { { "TL", "TOPLEFT", top = true }, { "TR", "TOPRIGHT", top = true }, { "BL", "BOTTOMLEFT" },
	{ "BR", "BOTTOMRIGHT" } }
local DARK = { 0.06, 0.06, 0.06 }
-- Backgrounds in your color. ROCK: how far the grey rock is tinted toward it. FILL: the brightness of a dark fill.
local GROUND = { ROCK = 0.5, FILL = 0.16 }
-- Returns a function for a color at full brightness, blended k of the way from white, to tint grey art. Cached:
-- Theme.Tint skips a texture that already has the same function.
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
-- The `metal` option: "bronze" leaves the game's art as it is, "silver" desaturates and tints it. ShySkin's Silver.lua
-- does the same to the game's bars and minimap.
local SILVER = { 0.86, 0.88, 0.92 }
function UI.NativeSilver() return Shy.Theme.Look() == "native" and Shy.Theme.LookOption("native", "metal") == "silver" end
UI.NATIVE_SILVER = SILVER
-- h nil: the theme's setting. Only Native has this option.
local function Silver(h)
	if not h then return UI.NativeSilver() end
	return UI.LookOption(h, "metal", Of(h).key) == "silver"
end
-- The `tint` option, which every look built here has: the game's art in your color. h nil: the current look's.
local function Tinted(h)
	if not h then
		local look = Shy.Theme.Look()
		return FRAMES[look] ~= nil and Shy.Theme.LookOption(look, "tint") == true
	end
	return UI.LookOption(h, "tint", Of(h).key) == true
end
UI.NativeTinted = function() return Tinted() end
local WHITE = { 1, 1, 1 }
-- UI.GameTone(k, look) returns the color function for art tinted that way, for Theme.Tint, or nil while the look leaves
-- its art as it is. k: how far from white, 1 if nil. look nil: the current one.
-- UI.GameTint(t, k, look, grey) tints a texture that shows a look's art, and keeps it right as the theme changes: gray
-- and in your color, or untouched. Call it after setting the art. look: the one the art belongs to; in another one the
-- texture is left untouched. nil: any. grey: the art is gray without the tint too. k false: the texture is used for
-- something else now.
do
	local worn = setmetatable({}, { __mode = "k" })   -- texture -> { k, look, grey, on = the tone it has, or false }
	function UI.GameTone(k, look)
		look = look or Shy.Theme.Look()
		if not FRAMES[look] or Shy.Theme.LookOption(look, "tint") ~= true then return nil end
		return Lit(Shy.Theme.Accent, k or 1)
	end
	local function ToneOf(e)
		if e.look and e.look ~= Shy.Theme.Look() then return false end
		return UI.GameTone(e.k) or false
	end
	local function Put(t, tone, grey)
		t:SetDesaturated(grey)
		-- A texture's alpha is part of its tint, so pass on the one it has.
		local a = t:GetAlpha()
		if issecretvalue(a) then a = nil end
		Shy.Theme.Tint(t, tone or WHITE, a)
	end
	local function Color(t, e)
		local tone = ToneOf(e)
		if not tone and not e.on then return end
		e.on = tone
		Put(t, tone, tone ~= false or e.grey == true)
	end
	function UI.GameTint(t, k, look, grey)
		local e = worn[t]
		if k == false then
			if e and e.on then Put(t, false, false) end
			worn[t] = nil
			return
		end
		if not e then
			e = { on = false }
			worn[t] = e
		end
		e.k, e.look, e.grey = k or 1, look, grey
		Color(t, e)
	end
	-- Theme.Tint follows the color. Only tinting itself going on or off is handled here.
	Shy:On("SHY_THEME", function()
		for t, e in pairs(worn) do
			if ToneOf(e) ~= e.on then Color(t, e) end
		end
	end)
end
-- Returns a housing's background tints, all at the Background setting's alpha. hud: the meter art, times h.nativeShare.
-- rock: in the color h.nativeRockAccent, a function or nil. plain: untinted.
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
-- UI.NativeMetal returns the tint for the game's desaturated art, as { r, g, b }: your color or silver. nil: leave the
-- art as it is (untinted metal, or a look of ours). k: blend only this far from white, 1 if nil. The table is reused.
-- Your color's table is a Theme.Tone: pass it to Theme.Tint (or a kit's Tint) and the texture follows a gradient. With
-- SetVertexColor it gets one color.
local nativeMetals, silverMetals = {}, {}   -- k -> table
local function LitMetal(k, r, g, b)
	k = k or 1
	local t = nativeMetals[k]
	if not t then
		t = Shy.Theme.Tone({}, function(r1, g1, b1)
			local top = max(r1, g1, b1, 0.01)
			return 1 + (r1 / top - 1) * k, 1 + (g1 / top - 1) * k, 1 + (b1 / top - 1) * k
		end)
		nativeMetals[k] = t
	end
	local top = max(r, g, b, 0.01)
	t[1], t[2], t[3] = 1 + (r / top - 1) * k, 1 + (g / top - 1) * k, 1 + (b / top - 1) * k
	return t
end
local function SilverMetal(k)
	k = k or 1
	local t = silverMetals[k]
	if not t then
		local top = max(SILVER[1], SILVER[2], SILVER[3])
		t = { 1 + (SILVER[1] / top - 1) * k, 1 + (SILVER[2] / top - 1) * k, 1 + (SILVER[3] / top - 1) * k }
		silverMetals[k] = t
	end
	return t
end
function UI.NativeMetal(k)
	if Tinted() then return LitMetal(k, Shy.Theme.Accent()) end
	if UI.NativeSilver() then return SilverMetal(k) end
	return nil
end
-- The same for the game's art used in a look of ours: always your color there.
function UI.ForeverMetal(k)
	if FRAMES[Shy.Theme.Look()] then return UI.NativeMetal(k) end
	return LitMetal(k, Shy.Theme.Accent())
end
-- Tints a texture of ours that shows the game's art with UI.ForeverMetal, and follows your color and gradient from then
-- on. Call it again when the look or its options change. It does nothing if the tint is the same.
do
	local SILVERED = { SILVER[1] / SILVER[3], SILVER[2] / SILVER[3], 1 }
	function UI.ForeverTint(t)
		local tone = nil
		if not FRAMES[Shy.Theme.Look()] or Tinted() then
			tone = Lit(Shy.Theme.Accent, 1)
		elseif UI.NativeSilver() then
			tone = SILVERED
		end
		if t.shyMetal == tone then return end
		t.shyMetal = tone
		t:SetDesaturated(tone ~= nil)
		Shy.Theme.Tint(t, tone or WHITE)
	end
end
-- Turns `tint` on when you change from the color of a look's preset (its REST) to another one. Only on that change, so
-- you can turn it off again. Back on the preset's color, a look with `own` or `UNTINT` turns it off.
do
	local wasLook, wasPick
	Shy:On("SHY_THEME", function()
		local look, pick = Shy.Theme.Look(), Shy.Theme.Pick()
		local F = FRAMES[look]
		if F and look == wasLook and pick ~= wasPick then
			local tinted = Tinted()
			if F.REST[wasPick] and not F.REST[pick] and not tinted then
				Shy.Theme.SetLookOption(look, "tint", true)
			elseif (F.own or F.UNTINT) and F.REST[pick] and tinted then
				Shy.Theme.SetLookOption(look, "tint", false)
			end
		end
		wasLook, wasPick = look, pick
	end)
end
-- Whether a look's art would show nothing of the color you have now, so that picking the look should turn `tint` on.
function UI.GameUntinted(look)
	local F = FRAMES[look]
	return F ~= nil and not F.REST[Shy.Theme.Pick()] and Shy.Theme.LookOption(look, "tint") ~= true
end
UI.NATIVE_GROUND_LIT = 0.5   -- the k of UI.NativeMetal for backgrounds
-- The metal without your color, for art where color means something, like an item's quality. nil in a look whose art
-- isn't this client's.
local BRONZE = { 0.80, 0.62, 0.38 }
function UI.NativeGameMetal()
	local F = FRAMES[Shy.Theme.Look()]
	if not F or F.own then return nil end
	return UI.NativeSilver() and SILVER or BRONZE
end
-- Colors for our controls next to the game's art, such as the minimap's. idle: a control at rest. strip: a dark
-- background, with alpha.
local CHROME = {
	bronze = { metal = BRONZE, edge = { 0.55, 0.42, 0.26 }, glyph = { 0.90, 0.75, 0.50 }, lit = { 1, 0.86, 0.55 },
		idle = { 0.55, 0.45, 0.32 }, strip = { 0.09, 0.065, 0.045, 0.9 } },
	silver = { metal = SILVER, edge = { 0.55, 0.57, 0.62 }, glyph = SILVER, lit = { 1, 1, 1 },
		idle = { 0.50, 0.52, 0.56 }, strip = { 0.07, 0.07, 0.08, 0.9 } },
}
-- The color of our rings and dials (UI.LookMetal). The table is reused.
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
-- Frame levels above the window's: the frame is over the content, and the header and close button over the frame, as in
-- the game (NineSlicePanelTemplate). BAND: children this close to the top, in units, count as part of the header.
local LEVEL = { FRAME = 400, HEAD = 410, BAND = 40 }
-- The close button: UIPanelCloseButtonDefaultAnchorsMixin's size and offset from the top right.
local CLOSE = { SIZE = 28, X = 0, Y = 3 }
-- The portrait, as on the game's bags. SIZE, X, Y: its size and offset from the top left. FOX, ICON: the share of it
-- our mark or a game icon fills. CROP: cut off each side of an icon, for its dark border.
local PORTRAIT = { SIZE = 36, X = -4, Y = 1, MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask", FOX = 0.72,
	ICON = 0.8, CROP = 0.07,
	ART = Shy.MEDIA .. "ShyCoreMarkColor", GROUND = { 0.05, 0.04, 0.035 } }
-- The title is centered between these insets.
local TITLE = { LEFT = 58, RIGHT = 24, FONT = "GameFontNormal" }
-- The title bar: its height, its middle from the top, and for what's on it the start past the portrait (LEFT), the
-- buttons' height (CONTROL), their gap to the close button (GAP), the tabs' gap after the title (AFTER) and font size.
-- SEAM: from the top to the metal line under the bar, measured on the art. The open tab lights it up. LIFT: how much higher
-- the text is in a bar with tabs, so that letters like p don't touch that line.
local BAR = { H = 21, MID = 11, LEFT = PORTRAIT.X + PORTRAIT.SIZE + 12, CONTROL = 19, GAP = 6, AFTER = 18, TEXT = UI.TYPE.body,
	SEAM = 18, LIFT = 1.5 }
-- The content's top inset, below the portrait.
local UNDER = PORTRAIT.SIZE - PORTRAIT.Y + 3
-- The flat background (FlatPanelBackgroundTemplate), instead of the rock: for windows with shyFlatGround, and by a
-- window's `is` (IS).
--   COLOR   used if PANEL_BACKGROUND_COLOR is missing
--   TOP     its top inset
--   IN, UP  differences from the rock's insets: less at the left without a portrait, more at the bottom with one
-- Only in other looks' frames:
--   AT      by `is`, other insets: TOP, and RIGHT and FOOT, added to the rock's
--   ROUND   the atlases of rounded bottom corners, { left, right }
local FLAT = { COLOR = { 0.122, 0.118, 0.129, 0.8 }, TOP = 20, IN = 1, UP = 1, IS = { bags = true, loot = true } }
-- Returns the look's FLAT table and its AT entry if the housing's window has a flat background, else nil.
function FLAT.On(h)
	local owner = h.owner
	local window = owner and (owner.shyFoldFor or owner.shyFoldBody or owner)
	if not window then return nil end
	local flat = Of(h).FLAT
	local is = window.shyIs
	if window.shyFlatGround == true or (flat and is and flat.IS[is] == true) then return flat, is and flat.AT and flat.AT[is] or nil end
	return nil
end
function FLAT.Color(flat)
	local c = rawget(_G, "PANEL_BACKGROUND_COLOR")
	if c and c.GetRGBA then return c:GetRGBA() end
	return flat.COLOR[1], flat.COLOR[2], flat.COLOR[3], flat.COLOR[4]
end
-- Its tint: the color, with the Background setting in its alpha.
function FLAT.Tone(h)
	return function()
		local r, g, b, a = FLAT.Color(Of(h).FLAT)
		return r, g, b, a * UI.GroundAlpha(Of(h).key)
	end
end
-- Whether it has rounded corners. Not on the plates of a folding window.
function FLAT.Round(h, flat)
	return flat ~= nil and flat.ROUND ~= nil and h.owner.shyFoldFor == nil and h.owner.shyFoldBody == nil
end
-- Whether a game window has the game's flat background (FlatPanelBackgroundTemplate), which stays instead of the rock.
function UI.GameFlat(frame)
	local bg = rawget(frame, "Bg")
	return type(bg) == "table" and rawget(bg, "TopSection") ~= nil
end
-- A window without a portrait (UI.Window's portrait = false).
-- LEFT: where things on its title bar start, plus IN: how much further in its left metal is than with a portrait (its
-- corners' offset is -8, not -13). UNDER: the content's gap below the title bar.
local BARE = { LAYOUT = "ButtonFrameTemplateNoPortrait", LEFT = 10, IN = 5, UNDER = 3 }
-- The same sizes, for a game window laid out like ours (ShySkin's spellbook). BRONZE: the colors of this client's metal.
UI.NATIVE = { BAR = BAR, TITLE = TITLE, PORTRAIT = PORTRAIT, UNDER = UNDER, CLOSE = CLOSE, BRONZE = CHROME.bronze }
-- Layout(name): a NineSliceUtil layout. Info(atlas): like C_Texture.GetAtlasInfo. Put: sets a piece's art on a texture,
-- cropped to those texcoords.
-- REST: the colors its presets have, by key. In those the art is left as it is.
FRAMES.native = { key = "native", REST = { bronze = true, silver = true }, small = true, LAYOUT = LAYOUT, MINIMIZABLE = MINIMIZABLE, N = N, BG = BG, CLOSE = CLOSE, PORTRAIT = PORTRAIT,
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

-- Returns the tints for a housing made with House.
local function HouseTones(h)
	local tones = h.nativeHouseTones
	if tones then return tones end
	-- A housing's `alpha` is for the Background setting at full, and is scaled by it.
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
		-- The same in your color, for the `tint` option.
		tinted = function()
			local r, g, b = Lit(UI.LookAccent(h), GROUND.ROCK)()
			return r, g, b, Ground()
		end,
		plated = function()
			local r, g, b = Lit(UI.LookAccent(h), 1)()
			return r, g, b, Ground()
		end,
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

-- Returns a piece's entry in the housing's layout, and that layout. nil if it has none.
local function Piece(name, h)
	local owner = h and h.owner
	local layout
	if Metal(h) then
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

-- Whether it gets the window frame.
local function Framed(h) return Window(h) end
-- Whether that frame has no portrait.
local function Bare(h) return Framed(h) and (Portraitless(h.owner) or Lidded(h)) end
-- Where the title bar's content starts, from the left.
local function BarLeft(h)
	local F = Of(h)
	return Bare(h) and F.BARE.LEFT + F.BARE.IN or F.BAR.LEFT
end

-- The scale of a frame's art: 1, less when a side is under `small`.
local function Scale(w, tall, small)
	if not w or not tall or issecretvalue(w) or issecretvalue(tall) or w <= 0 or tall <= 0 then return 1 end
	return max(0.25, min(1, min(w, tall) / small))
end
-- The same for a housing. The plates of a folding window use its open size, so the frame doesn't change scale.
local function FrameScale(h, w, tall)
	local F = Of(h)
	local small = F.N.SMALL
	if h.owner and h.owner.shyBarless then
		-- All four corners are the bottom's, which are smaller than the top's.
		local layout = F.Layout(F.BARE.LAYOUT)
		local a, b = layout.BottomLeftCorner, layout.BottomRightCorner
		local ia, ib = F.Info(a.atlas), F.Info(b.atlas)
		if ia and ib then
			small = max(ia.width + (a.x or 0) + ib.width - (b.x or 0), 2 * max(ia.height + (a.y or 0), ib.height + (b.y or 0)))
		end
	end
	local window = h.owner and (h.owner.shyFoldFor or h.owner.shyFoldBody)
	if not window then return Scale(w, tall, small) end
	local F = window.shyFold
	local open = F and F.open and window:GetHeight() or window.foldOpen or (F and F.openH) or small
	return Scale(window:GetWidth(), open, small)
end

local function Inset(_) return METAL.IN end

-- Our line's color for a frame or housing: the look's LINE, if it has one and neither the piece nor the `tint` option
-- gives another color, else the piece's accent.
local function LineColor(x)
	local h = x and x.shyLook or x
	local line = Of(h).LINE
	if line and not (x and (x.accent or x.shyAccent)) and not Tinted(h) then return line end
	return UI.LookAccent(x)
end

-- Puts a piece of our line on a texture. spec: METAL.FRAME, LINE or SMALL. name: a key of its PIECES. color: a table,
-- or a function to follow the theme.
local function LineWear(t, spec, name, color)
	local p = spec.PIECES[name]
	UI.LookWear(t, spec.FILE, "CLAMP", "CLAMP")
	-- The crop and size are only set when the piece changes. Wear clears shyLineCut when it puts other art here.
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

-- Puts a piece of the housing's frame on a texture, the way NineSlice does it, or of our line. def: an entry of CORNERS
-- or EDGES. Returns false if there's nothing to show.
local function Wear(t, def, h)
	local house = Metal(h) and h.nativeHouse or nil
	if Metal(h) and not house then
		LineWear(t, Spec(h), def.piece, LineColor(h))
		-- On whole pixels, as on nameplates (UI.NativeLine).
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
	-- lid: this top piece uses a bottom one, so it's flipped vertically after the layout's mirroring.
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
	local tint = Tinted(h)
	local silver = not tint and Silver(h)
	local meant = house ~= nil and (h.accent or h.shyAccent) ~= nil   -- the piece sets an accent color
	if house and house.rim then
		t:SetDesaturated(false)
		Shy.Theme.Tint(t, HouseTones(h).fill)
		return true
	end
	t:SetDesaturated(tint or silver or meant)
	Shy.Theme.Tint(t, meant and UI.LookAccent(h) or tint and Lit(UI.LookAccent(h), 1) or silver and SILVER or WHITE)
	return true
end

-- The insets of what's inside UI.NativeLine's line: the content, and the background, which must reach under the line.
UI.NATIVE_LINE = METAL.IN
UI.NATIVE_GROUND = METAL.GROUND
-- Puts our line around a frame whose size can't be read, such as a nameplate. Call again to change the color.
-- color: nil for yours. tall: the frame's height if known, to pick the small line for a short one.
-- It snaps to whole pixels like the bar inside it. Nameplates are scaled, so it would shift against the bar otherwise.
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

-- Sets the frame levels: see LEVEL.
local function Stack(h)
	local owner, holder = h.owner, h.nativeHolder
	if not (owner and holder) then return end
	local base = owner:GetFrameLevel()
	-- Not a window: the line is below the content. shyLineOver: a frame the line must be above, such as the Minimap.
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
	-- The open tab's line, above the frame's metal and the tabs, which are children of the header.
	local marks = owner.shyLine and owner.shyLine.shyMarks
	if marks then marks:SetFrameLevel((head and head:GetFrameLevel() or base + LEVEL.HEAD) + 4) end
	-- Children in the title bar must be above the frame too, like the bags' search box: those with shyHeadPiece, and
	-- small ones at the top, right of the portrait.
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

-- Places the close, maximize and minimize buttons in the frame's corner. The header moves them on every layout, so a
-- hook on their SetPoint places them again. In another look it restores their sizes.
local function Close(h)
	if not Mine(h) then return end
	local owner = h.owner
	local head = Titles(h)
	local b = head and head.close
	if not b or b.nativePlacing then return end
	-- A folding window has its look taken off, and one of its plates has the buttons.
	local on = Framed(h) and FRAMES[h.look] ~= nil and h.nativeInset ~= nil
	local CLOSE = Of(h).CLOSE
	if not b.nativeSize then b.nativeSize = { b:GetWidth(), b:GetHeight() } end
	b.nativePlacing = true
	local maxi, mini = Speaker(owner).maxButton, Speaker(owner).minButton
	for _, button in ipairs({ maxi or false, mini or false }) do
		if button and not button.nativeSize then button.nativeSize = { button:GetWidth(), button:GetHeight() } end
	end
	-- A secure close button can't be moved in combat, and can only be anchored to a frame. If nativeTo is a texture, it's
	-- anchored to the owner instead, with the difference as an offset.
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
		-- From right to left: close, maximize, minimize.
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
	for _, button in ipairs({ b, maxi or false, mini or false }) do
		if button and not button.nativeHooked then
			button.nativeHooked = true
			hooksecurefunc(button, "SetPoint", function() Close(h) end)
		end
	end
end

-- Returns a window's title: set by UI.WindowTitle, its logo's text, or its header's text.
local function Titled(owner)
	if not owner then return nil end
	local title = owner.shyTitle
	if issecretvalue(title) or title then return title end
	local head = owner.head
	if head and head.brandWords then return head.brandWords end
	local words = head and head.title and head.title.GetText and head.title:GetText()
	if issecretvalue(words) then return words end
	if words and words ~= "" then return words end
	return nil
end

-- Whether the title bar has more than the title, such as tabs. The title is then at the left, not centered.
local function Busy(owner)
	local head = owner and owner.head
	return head ~= nil and (head.tabs ~= nil or owner.shyHeadBusy == true)
end

local function PlaceTitle(h)
	local title, to, inset = h.nativeTitle, h.nativeTo, h.nativeInset
	if not (title and to and inset) then return end
	local l, top, r = inset[1], inset[2], inset[3]
	local F = Of(h)
	local TITLE = F.TITLE
	-- TITLE.TOP, in some looks: the distance from the window's top to the text's. Without it the text's middle is on
	-- the bar's.
	local side, down = TITLE.TOP and "TOP" or "", TITLE.TOP or F.BAR.MID
	title:ClearAllPoints()
	if Busy(Speaker(h.owner)) then
		title:SetJustifyH("LEFT")
		title:SetPoint(side .. "LEFT", to, "TOPLEFT", l + BarLeft(h), -top - down + F.BAR.LIFT)
	else
		title:SetJustifyH("CENTER")
		-- Without a portrait the insets are equal, to center it on the whole bar.
		title:SetPoint(side .. "LEFT", to, "TOPLEFT", l + (Bare(h) and TITLE.RIGHT or TITLE.LEFT), -top - down)
		title:SetPoint(side .. "RIGHT", to, "TOPRIGHT", -r - TITLE.RIGHT, -top - down)
	end
end

-- The portrait. A window shows its addon's mark, tinted, or our fox. A look can show other pictures, by the window's
-- `is`, with PORTRAIT.PICTURES. The fields of an entry, tried in this order:
--   unit     a unit's face. The window can name another one in shyWho, or false for nobody
--   spec     true: a spec's icon, or the class icon if there's none
--   book     true: the icon of your spellbook's first tab
--   said     true: the picture the window sets in shyPicture
--   tabard   your guild's tabard, if you're in a guild: the layout of its three textures (SizePortrait)
--   atlas, file   art. Used too when there's nobody to show
--   icon     true: the picture is square like a game icon, so it's cropped and sized like one
-- PORTRAIT.PLAIN, on a look: marks aren't tinted.
local function Someone(unit)
	local there = UnitExists(unit)
	return not issecretvalue(there) and there == true
end
local CLASSES = "Interface\\TargetingFrame\\UI-Classes-Circles"   -- cropped with CLASS_ICON_TCOORDS
-- Returns your spec's icon, or nil.
local function SpecIcon()
	local spec = C_SpecializationInfo.GetSpecialization()
	if spec == nil or issecretvalue(spec) then return nil end
	local _, _, _, icon = C_SpecializationInfo.GetSpecializationInfo(spec)
	if issecretvalue(icon) then return nil end
	return icon or nil
end
local NO_ONE = {}
-- Returns the PICTURES entry for a window's `is`, a kind ("unit", "file" or "tabard"), its value (a unit, a file, the
-- tabard's layout) and a file's texcoords, if cropped. nil if the look has no picture for it.
-- said: what the window sets: { who, picture, class, spec }. class nil: your class and spec.
local function Pictured(F, is, said)
	local P = F.PORTRAIT
	local picture = is and P.PICTURES and P.PICTURES[is] or nil
	if not picture then return nil end
	if picture.unit then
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
	if picture.book then
		local first = C_SpellBook.GetSpellBookSkillLineInfo(Enum.SpellBookSkillLineIndex.General)
		if first and first.iconID then return picture, "file", first.iconID end
	end
	if picture.said and said.picture then return picture, "file", said.picture end
	if picture.tabard and IsInGuild() then return picture, "tabard", picture.tabard end
	if picture.atlas then
		-- The look's art for that atlas name, or this client's (`same`: they're the same).
		local info = F.own and F.Info(picture.atlas) or nil
		if not info or info.same then info = C_Texture.GetAtlasInfo(picture.atlas) end
		if info then
			return picture, "file", info.file, info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
		end
	end
	if picture.file then return picture, "file", picture.file end
	return nil
end
-- Sizes and places the portrait's picture, at the scale from the last Fit. A tabard is three textures (CLOTH, EMBLEM,
-- RIM), with offsets from the window's top left.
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
	-- Sets the emblem's picture and width, and all three colors.
	SetLargeGuildTabardTextures("player", emblem, t, rim)
end
-- Updates the title and portrait. Fit calls it too, as a window's header and mark are set after the first Dress.
local function Face(h, framed)
	if not h.nativeTitle then return end   -- not a window
	local owner = h.owner
	local words = Titled(Speaker(owner))
	if issecretvalue(words) then
		h.nativeTitle:SetText(words)
		h.nativeTitle:SetShown(framed)
	else
		h.nativeTitle:SetText(words or "")
		h.nativeTitle:SetShown(framed and words ~= nil and words ~= "")
	end
	PlaceTitle(h)
	owner = Speaker(owner)
	local P = Of(h).PORTRAIT
	local t = h.nativePortrait
	local said = h.nativeSaid
	if not said then
		said = {}
		h.nativeSaid = said
	end
	said.who, said.picture = nil, nil
	if owner then said.who, said.picture = owner.shyWho, owner.shyPicture end
	local picture, how, what, l, r, top, bottom
	if owner then picture, how, what, l, r, top, bottom = Pictured(Of(h), owner.shyIs, said) end
	-- icon: a file shown untinted. whole: a picture that isn't cropped like a game icon.
	local icon = owner and owner.shyPortraitIcon or nil
	if how == "file" then icon = what end
	local whole = picture ~= nil and not picture.icon
	h.nativeIcon = icon ~= nil or picture ~= nil
	local mark = icon or (owner and (owner.shyPortrait or (owner.shyIcon ~= Shy.core.mark and owner.shyIcon))) or nil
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
		-- Or the theme would set the last UI.Mipped file again, over the face.
		Shy.Theme.mipped[t] = nil
		SetPortraitTexture(t, what)
	else
		-- Our marks are two files: "...Mark", grey to tint, and "...MarkColor".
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
	-- nativeIconMask is the icon's size, nativeMask the portrait's.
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

-- Called by UI/Windows.lua after it lays out a header.
function UI.OnHeadPlaced(h)
	if FRAMES[h.look] then Close(h) end
end

-- Called when a window's title or Busy state changes (UI.WindowTitle, UI.HeadBusy).
function UI.OnWindowTitle(box)
	local h = box and box.shyLook
	if not (h and h.nativeTitle and FRAMES[h.look]) then return end
	Face(h, Framed(h))
	if box.head and box.head.Place then box.head:Place() end
end

-- The line under a header: the top edge of our small line. over: raised by this, as the art has a dark texel above its
-- metal. The normal flat line is hidden (lineAlpha).
local HAIR = { spec = METAL.SMALL, over = 1 }
local function HeadLine(owner, line)
	local t = owner:CreateTexture(nil, "ARTWORK", nil, 0)
	LineWear(t, HAIR.spec, "TopEdge", LineColor(owner))
	t:SetPoint("TOPLEFT", line, "TOPLEFT", 0, HAIR.over)
	t:SetPoint("TOPRIGHT", line, "TOPRIGHT", 0, HAIR.over)
	return { t }
end

-- Hides a window's header line (on) or brings it back. The frame has a title bar instead.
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

-- Hides the header's title and icon (on) or shows them again. The title bar and portrait replace them.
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
	-- The frame's art is on a separate frame, to be above a window's content (Stack).
	local holder = CreateFrame("Frame", nil, owner)
	holder:SetAllPoints(owner)
	holder:EnableMouse(false)
	h.nativeHolder = holder
	for _, c in ipairs(CORNERS) do Wear(kit.Reg(c.key, holder:CreateTexture(nil, "OVERLAY", nil, 2)), c) end
	for _, e in ipairs(EDGES) do Wear(kit.Reg(e.key, holder:CreateTexture(nil, "OVERLAY", nil, 1)), e) end
	-- The rest is made when first needed (Made). Most housings only ever use one of these sets.
	kit.Later("nativeWindow", function()
		-- Under the top left corner, whose art has the portrait's ring.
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
		h.nativeIconMask = holder:CreateMaskTexture()
		h.nativeIconMask:SetTexture(PORTRAIT.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		h.nativeIconMask:SetAllPoints(fox)
		-- The tabard's cloth is on nativePortrait.
		kit.Later("nativeTabard", function()
			kit.Reg("nativeEmblem", holder:CreateTexture(nil, "OVERLAY", nil, 0)):Hide()
			kit.Reg("nativeTabardRim", holder:CreateTexture(nil, "OVERLAY", nil, 1)):Hide()
		end)
		-- On a separate frame, to be above the holder.
		local titleHost = CreateFrame("Frame", nil, owner)
		titleHost:SetAllPoints(owner)
		titleHost:EnableMouse(false)
		h.nativeTitleHost = titleHost
		local title = kit.Reg("nativeTitle", titleHost:CreateFontString(nil, "OVERLAY", TITLE.FONT))
		title:SetWordWrap(false)
		local bg = kit.Reg("nativeBg", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
		bg:SetTexture(BG.FILE, "REPEAT", "REPEAT")
		bg:SetHorizTile(true)
		bg:SetVertTile(true)
		local streaks = kit.Reg("nativeStreaks", owner:CreateTexture(nil, "BACKGROUND", nil, -4))
		streaks:SetAtlas(BG.STREAKS, true)
		streaks:SetHorizTile(true)
	end)
	-- The rounded bottom of a flat background (FLAT.ROUND): two corners and the part between them.
	kit.Later("nativeFlat", function()
		for _, key in ipairs({ "nativeFlatL", "nativeFlatR", "nativeFlatFoot" }) do
			kit.Reg(key, owner:CreateTexture(nil, "BACKGROUND", nil, -5))
		end
	end)
	-- The masks that cut the background's corners. A texture can have at most three, so each background is two textures:
	-- a top strip with the top corners' masks, and the rest with the bottom ones' (LayPair).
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
		-- Both are cropped from one atlas: the part that fades in, and the part below it.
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
	-- The veil: the piece's fill (UI.SetFill), with cut corners.
	kit.Later("nativeVeil", function()
		for _, key in ipairs({ "nativeVeilTop", "nativeVeil" }) do
			Shy.Theme.Paint(kit.Reg(key, owner:CreateTexture(nil, "BACKGROUND", nil, -5)), function()
				local paint = h.fillPaint
				if not paint then return 0, 0, 0, 0 end
				if not Tipped(h) then return paint() end
				-- Under a tooltip's background: the alpha that, with TIP.ART above it, adds up to a.
				local r, g, b, a = paint()
				return r, g, b, max(0, 1 - (1 - a) / (1 - TIP.ART))
			end)
		end
		Notched(h.nativeVeilTop, h.nativeVeil)
	end)
	kit.Later("nativeHouse", function()
		kit.Reg("nativeHouseBg", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
		kit.Reg("nativeHouseBand", owner:CreateTexture(nil, "BACKGROUND", nil, -3))
	end)
	kit.Later("nativePlate", function()
		local plate = UI.DressThree(owner, "BACKGROUND", -5)
		plate.tint = false   -- PlateDress tints it, since its alpha is the Background setting's
		h.nativePlate = plate
		kit.Reg("nativePlateL", plate.left)
		kit.Reg("nativePlateRun", plate.run)
		kit.Reg("nativePlateR", plate.right)
	end)
	h.refill = function()
		if not h.nativeVeil then return end
		Shy.Theme.Rewear(h.nativeVeilTop)
		Shy.Theme.Rewear(h.nativeVeil)
	end
end

-- Makes the set of parts the housing needs. Returns true if it made any.
local function Made(h)
	if Framed(h) then return UI.LookMade(h, "nativeWindow") end
	local house = House(h)
	if house then
		local made = UI.LookMade(h, "nativeHouse")
		if house.plate and UI.LookMade(h, "nativePlate") then made = true end
		if house.veil and UI.LookMade(h, "nativeVeil") then made = true end
		if house.veil and Tipped(h) then
			h.nativeVeilTop:SetDrawLayer("BACKGROUND", TIP.UNDER)
			h.nativeVeil:SetDrawLayer("BACKGROUND", TIP.UNDER)
		end
		return made
	end
	if Tipped(h) then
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

local ROCKS = { "nativeBg", "nativeStreaks", "nativeRockTop", "nativeRock" }
-- t is nil if the housing hasn't made that part.
local function Shown(t, on)
	if t then t:SetShown(on) end
end

-- Puts a housing's art on a texture. name: an atlas, or a color table. This client's atlas (`same`) is set by name,
-- which keeps its nine-slice; a look's art is set by file and texcoords.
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
		t:SetAtlas(name, false, nil, true)   -- true resets the texcoords, which SetAtlas keeps otherwise
	else
		F.Put(t, name, info, 0, 1, 0, 1)
	end
end
-- Shows and tints a House housing's background and band. house nil: hides them.
local function HouseDress(h, house)
	local bg, band = h.nativeHouseBg, h.nativeHouseBand
	if not bg then return end
	local art = house and (house.ground or house.center or house.fill) or nil
	bg:SetShown(art ~= nil)
	band:SetShown(house ~= nil and house.band ~= nil and (h.zoneHead or 0) > METAL.GROUND + 2)
	if not house then return end
	local F = Of(h)
	local tones = HouseTones(h)
	local tinted = Tinted(h)
	if art then
		HouseArt(bg, F, art)
		local own = tinted and house.ground ~= nil
		bg:SetDesaturated(own)
		Shy.Theme.Tint(bg, own and tones.tinted or house.ground and tones.art or house.center and tones.center or tones.fill)
	end
	if house.band then
		HouseArt(band, F, house.band)
		local own = tinted and type(house.band) ~= "table"
		band:SetDesaturated(own)
		Shy.Theme.Tint(band, own and Lit(UI.LookAccent(h), 1) or type(house.band) == "table" and tones.band or WHITE)
	end
end

-- The same for a House housing's plate.
local function PlateDress(h, house)
	local three, plate = h.nativePlate, house and house.plate or nil
	if not three then return end
	three:SetShown(plate ~= nil)
	if not plate then return end
	three:Wear(plate, plate.art, plate.ends[1], plate.ends[2])
	local tones, own = HouseTones(h), Tinted(h)
	for _, t in ipairs({ three.left, three.run, three.right }) do
		t:SetDesaturated(own)
		Shy.Theme.Tint(t, own and tones.plated or tones.art)
	end
end

local function Dress(h)
	Made(h)
	local framed = Framed(h)
	local house = House(h)
	h.nativeHouse = house
	h.nativeRim = house and house.rim or nil
	for _, list in ipairs({ CORNERS, EDGES }) do
		for _, def in ipairs(list) do
			local t = h[def.key]
			t:SetShown(Wear(t, def, h))
		end
	end
	Shown(h.nativeBg, framed)
	-- The background: a House housing's, the game's tooltip's, the rock and meter art, or only the veil.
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
	h.nativeShare = Barred(h) and HUD.BARS or 1
	local tones = h.nativeTones or NativeTones(h)
	h.nativeTones = tones
	if h.nativeHud then
		for _, t in ipairs({ h.nativeHudTop, h.nativeHud }) do Shy.Theme.Tint(t, tones.hud) end
		Shy.Theme.Tint(h.nativeHudBand, WHITE)
	end
	HouseDress(h, house)
	PlateDress(h, house)
	-- nativeBg is the rock or the flat color.
	local flat = framed and FLAT.On(h) or nil
	if flat then
		h.nativeBg:SetColorTexture(FLAT.Color(flat))
	elseif h.nativeFlat then
		h.nativeBg:SetTexture(BG.FILE, "REPEAT", "REPEAT")
		h.nativeBg:SetHorizTile(true)
		h.nativeBg:SetVertTile(true)
	end
	h.nativeFlat = flat or nil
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
	-- The `tint` option colors the rock, but not a flat background.
	local tinted = Tinted(h)
	h.nativeRockAccent = tinted and UI.LookAccent(h) or nil
	for _, key in ipairs(ROCKS) do
		local t = h[key]
		if t then
			local own = tinted and not (flat and key == "nativeBg")
			t:SetDesaturated(own)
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

-- On a window shorter than its corners' art, such as a folded one, the corners are cropped to meet and the side edges
-- are hidden (Cut, Sides and Short). If it's too short even for that, they overlap where both are straight.
-- Crops a corner's art to a part of its height: from, to are 0 to 1, from the top.
local function Cut(t, info, from, to)
	if not info then return false end
	local top, bottom = info.topTexCoord, info.bottomTexCoord
	t:SetTexture(info.file or info.filename)
	t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, top + (bottom - top) * from, top + (bottom - top) * to)
	t:SetSize(info.width, info.height * (to - from))
	return true
end
-- Returns the height to show of each corner, by piece, or nil if they fit. tall: the frame's height in the art's units.
local function Sides(h, tall)
	local cut = nil
	local F = Of(h)
	local N = F.N
	for _, side in ipairs({ { "TopLeftCorner", "BottomLeftCorner" }, { "TopRightCorner", "BottomRightCorner" } }) do
		local tl, bl = Piece(side[1], h), Piece(side[2], h)
		local high = tl and F.Info(tl.atlas)
		local low = bl and F.Info(bl.atlas)
		-- span: from the top corner's top to the bottom corner's bottom, with their offsets.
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
			t.nativeCut = nil
			Wear(t, def, h)
			local whole = layout and F.Info(layout.atlas)
			if whole then t:SetSize(whole.width, whole.height) end
		end
	end
	h.nativeLeft:SetShown(not cut)
	h.nativeRight:SetShown(not cut)
end

-- Places a background's two textures: the top one `split` high, the other below it. l, t, r, b: insets.
local function LayPair(top, body, to, l, t, r, b, split)
	top:ClearAllPoints()
	top:SetPoint("TOPLEFT", to, "TOPLEFT", l, -t)
	top:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r, -t)
	top:SetHeight(split)
	body:ClearAllPoints()
	body:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
	body:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r, b)
end
-- Places the background and band of a House housing. Its corners aren't cut, so the masks are moved off the piece.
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
	bg:SetPoint("TOPLEFT", to, "TOPLEFT", l + within, -t - within)
	bg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r - within, b + within)
	if house.plate then
		h.nativePlate:Stand(to, l, t, g.tall, g.tall / house.plate.tall)
		h.nativePlate:SetWidth(g.w)
	end
	local band = h.nativeHouseBand
	local headed = house.band ~= nil and head > METAL.GROUND + 2
	band:SetShown(headed)
	if headed then
		-- Art made larger than the header extends past it equally on both sides.
		local out = house.wide and g.w * (house.wide - 1) / 2 or 0
		local up = house.tall and head * (house.tall - 1) / 2 or 0
		band:ClearAllPoints()
		band:SetPoint("TOPLEFT", to, "TOPLEFT", l - out, -t + up)
		band:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r + out, -t + up)
		band:SetHeight(head + 2 * up)
	end
end
-- Places the background of a piece that isn't a window.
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

-- Edge -> the corners it runs between. true: a horizontal one.
local RUNS = { nativeTop = { "TopLeftCorner", "TopRightCorner", true }, nativeBottom = { "BottomLeftCorner", "BottomRightCorner", true },
	nativeLeft = { "TopLeftCorner", "BottomLeftCorner" }, nativeRight = { "TopRightCorner", "BottomRightCorner" } }
-- Calls the look's Run with each edge's length, for art that has to be repeated with texcoords. w, tall: the frame's
-- size in the art's units.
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
				-- A flipped bottom corner's offset is flipped too.
				local up = (lidded and LID[run[1]]) and -(a.y or 0) or (a.y or 0)
				length = tall - (ia.height - up) - (ib.height + (b.y or 0))
			end
			F.Run(h[e.key], info, length)
		end
	end
end

local function Fit(h, g)
	if Made(h) then Dress(h) end
	local framed = Framed(h)
	Stack(h)
	local metal = Metal(h)
	-- House can return another housing than at the last Dress, for example once the piece has a header.
	local house = metal and House(h) or nil
	if h.nativeHouse ~= house then
		h.nativeHouse = house
		Dress(h)
	end
	local frame = house and house.layout
	local s = metal and (frame and frame.LEAST and Scale(g.w, g.tall, frame.LEAST) or 1) or FrameScale(h, g.w, g.tall)
	local to, inset = g.to, g.inset
	h.nativeTo, h.nativeInset = to, inset
	-- The art changes with a maximize button (its corner has room for two) and with the size our line needs.
	local maxi = framed and Speaker(h.owner).maxButton ~= nil or false
	-- Tooltips and menus always get the small line, for its nearly square corners.
	local spec = metal and ((h.row or Tipped(h)) and METAL.SMALL or Fitting(g.w, g.tall)) or METAL.FRAME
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
	-- Anchored as NineSlice does it. On a lidded housing the top uses the bottom's offsets, flipped.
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
	if metal then LayGround(h, g) end
	if not framed then return end
	local PORTRAIT, BG = F.PORTRAIT, F.BG
	local l, top, r, b = inset[1], inset[2], inset[3], inset[4]
	-- MASK_IN, in some looks: the mask's insets from the portrait, { left, top, right, bottom }.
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
	h.nativePortraitBg:ClearAllPoints()
	h.nativePortraitBg:SetPoint("TOPLEFT", to, "TOPLEFT", l + PORTRAIT.X * s, -top + PORTRAIT.Y * s)
	h.nativePortraitBg:SetSize(PORTRAIT.SIZE * s, PORTRAIT.SIZE * s)
	h.nativePortrait:ClearAllPoints()
	h.nativePortrait:SetPoint("CENTER", h.nativePortraitBg, "CENTER")
	h.nativePortraitScale = s
	SizePortrait(h)
	PlaceTitle(h)
	h.nativeBg:ClearAllPoints()
	-- gl, gt, gr, gb: the background's insets. See BG and FLAT.
	local tl, tr, bl = Piece("TopLeftCorner", h), Piece("TopRightCorner", h), Piece("BottomLeftCorner", h)
	local gl, gr, gb = BG.In(BG, tl and (tl.x or 0), tr and (tr.x or 0), bl and (bl.y or 0))
	local flat, at = FLAT.On(h)
	local gt = flat and flat.TOP or BG.TOP
	if at then
		gt, gr, gb = at.TOP or gt, gr + (at.RIGHT or 0), gb + (at.FOOT or 0)
	elseif flat and Bare(h) then
		gl = gl - flat.IN
	elseif flat then
		gb = gb + flat.UP
	end
	-- A lidded housing has no title bar, so its top inset is the bottom's.
	h.nativeBg:SetPoint("TOPLEFT", to, "TOPLEFT", l + gl * s, -top - (lidded and gb or gt) * s)
	-- With rounded corners nativeBg ends above them.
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

-- Returns the title bar's sizes for the window's header (UI.HeadBand), or nil. left, right: insets of its content,
-- clear of the portrait and the buttons. after: where content can start after the title. The table is reused.
local function Band(h)
	if not (Framed(h) and FRAMES[h.look]) or Lidded(h) then return nil end
	local F = Of(h)
	local BAR, TITLE, CLOSE = F.BAR, F.TITLE, F.CLOSE
	local inset = h.nativeInset or { 0, 0, 0, 0 }
	local band = h.nativeBand or {}
	h.nativeBand = band
	local speaker = Speaker(h.owner)
	band.height, band.control, band.text = BAR.H, BAR.CONTROL, BAR.TEXT
	band.mid = inset[2] + BAR.MID - (Busy(speaker) and BAR.LIFT or 0)
	band.seam = inset[2] + BAR.SEAM
	band.font = TITLE.FONT
	band.left = inset[1] + BarLeft(h)
	band.right = inset[3] + CLOSE.SIZE * (1 + (speaker.maxButton and 1 or 0) + (speaker.minButton and 1 or 0)) + BAR.GAP
	local title = h.nativeTitle
	local words = 0
	if title and title:IsShown() and Busy(speaker) then
		local width = title:GetUnboundedStringWidth()
		if type(width) == "number" and not issecretvalue(width) then words = width end
	end
	band.after = band.left + (words > 0 and words + BAR.AFTER or 0)
	return band
end

-- The option every look built here has (Tinted).
local TINT = { key = "tint", label = "Tint the game's art", kind = "switch", default = false,
	desc = "The game's frames, bars and buttons in your color. Turns on when you pick a color of your own." }
-- UI.LookKind in UI/Looks.lua explains these fields.
local KIND = {
	name = "Native",
	docks = "ornate",
	divider = { lines = { { 0, "dark", 0.6 }, { 1, "metal", 0.35 } } },
	strength = 95,
	words = "The same frames, buttons and backgrounds as the game's windows.",
	short = "The game's windows",
	gameArt = true,
	metal = OwnMetal,
	accentLines = false,
	titleBar = true,
	foot = { fill = CHROME.bronze.strip, fillA = CHROME.bronze.strip[4], rule = CHROME.bronze.edge, ruleA = 0.6 },
	names = 0,
	chrome = function() return UI.NativeSilver() and "silver" or "bronze" end,
	chromeColors = CHROME,
	letters = { object = "GameFontNormal", title = { 1, 0.82, 0 }, under = { 1, 1, 1 } },   -- the game's gold and white
	inks = { head = { 1, 0.82, 0 } },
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
	-- `metal` has no row in Settings: it's set by the Native Bronze and Native Silver presets.
	options = {
		{ key = "metal", label = "Metal", kind = "choice", default = "bronze", preset = true,
			desc = "Bronze or silver for the game's frames, action bars and minimap.",
			choices = { { value = "bronze", text = "Bronze" }, { value = "silver", text = "Silver" } } },
		TINT,
	},
	-- The accent darkened until its brightest channel is GROUND.FILL.
	fill = function(r, g, b, a)
		local top = max(r, g, b, 0.01) / GROUND.FILL
		return r / top, g / top, b / top, a
	end,
	strip = function() return 0, 0, 0, 0, false end,
	toneFill = function(r, g, b) return UI.LookBlend(r, g, b, 0, 0, 0, 0.5) end,
	shade = false,
	inset = Inset,
	ring = function() return UI.LookRingFiles(Shy.MEDIA .. "RingNative", RING) end,
	fillIn = METAL.IN,
	-- Extra insets for a window's content: left, top, right, bottom. It normally starts below the header (tall), but here
	-- it must start below the portrait.
	content = function(h)
		if not Framed(h) then return 0 end
		local F = Of(h)
		local BARE, BAR, N, UNDER = F.BARE, F.BAR, F.N, F.UNDER
		local owner = h.owner
		local head = owner and owner.head
		local tall = head and (head.shyUnder or head:GetHeight()) or 0
		if Lidded(h) then return { BARE.IN, 0, 0, N.FOOT } end
		if Bare(h) then return { BARE.IN, BAR.H + BARE.UNDER - tall, 0, N.FOOT } end
		return { 0, math.max(0, UNDER - tall), 0, N.FOOT }
	end,
	border = function(h)
		local owner = h and h.owner
		local N = Of(h).N
		if not owner then return N.SIDE end
		if Lined(h) then return TIP.IN end
		if not Framed(h) then return N.SIDE end
		local s = FrameScale(h, owner:GetWidth(), owner:GetHeight())
		local left = N.SIDE + (Bare(h) and Of(h).BARE.IN or 0)
		return { left * s, (Lidded(h) and N.FOOT or N.TOP) * s, N.SIDE * s, N.FOOT * s }
	end,
	empty = function(h)
		if not (h and Bare(h)) then return 0 end
		return { Of(h).BARE.IN * FrameScale(h, h.owner:GetWidth(), h.owner:GetHeight()), 0, 0, 0 }
	end,
	cut = function(h)
		return Lined(h) and (Spec(h).CUT or 0) or 0
	end,
	-- With shyLineOver the line is above the content, so a fill can reach under its soft inner edge (METAL.GROUND).
	under = function(h)
		local owner = Lined(h) and h.owner
		return owner and owner.shyLineOver and METAL.IN - METAL.GROUND or 0
	end,
	rims = false,
	-- The normal fill is square and would show past the frames' cut corners. Fit places the backgrounds instead.
	unfilled = function() return true end,
	lineAlpha = 0,   -- HeadLine replaces it
	line = HeadLine,
	band = Band,
	-- The height a window folds to: the portrait has to fit in it.
	folded = function(h)
		if Framed(h) and not Bare(h) then return Of(h).UNDER end
	end,
	edge = { "nativeTL", "nativeTR", "nativeBL", "nativeBR", "nativeTop", "nativeBottom", "nativeLeft", "nativeRight",
		"nativeBg", "nativeTipBg", "nativeStreaks", "nativePortraitBg", "nativePortrait", "nativeEmblem", "nativeTabardRim", "nativeTitle",
		"nativeTipTop", "nativeRockTop", "nativeRock", "nativeVeilTop", "nativeVeil", "nativeHudTop", "nativeHud",
		"nativeHudBand", "nativeHouseBg", "nativeHouseBand", "nativePlateL", "nativePlateRun", "nativePlateR", "nativeFlatL", "nativeFlatR", "nativeFlatFoot" },
	backs = { "nativeBg", "nativeTipBg", "nativeStreaks", "nativeTipTop", "nativeRockTop", "nativeRock", "nativeVeilTop", "nativeVeil",
		"nativeHudTop", "nativeHud", "nativeHouseBg" },
	bar = "classic",
	slot = "game",
	buttonSlot = "native",
	bagSlot = "native",
	ground = "game",
	build = Build,
	dress = Dress,
	fit = Fit,
	titleText = function(h)
		local title = h.nativeTitle
		return title and title:IsShown() and title or nil
	end,
	-- Only the buttons' sizes are restored: the header places them again itself.
	undress = function(h)
		if not Mine(h) then return end
		Head(h, false)
		Line(h, false)
		local window = h.owner and Speaker(h.owner)
		local head = window and window.head
		local b = head and head.close
		-- A secure close button can't be resized in combat. nativeMoved stays set, so Close restores the sizes when the
		-- header is placed again after combat.
		if b and b.nativeMoved and not (b:IsProtected() and InCombatLockdown()) then
			b:SetSize(b.nativeSize[1], b.nativeSize[2])
			for _, button in ipairs({ window.maxButton or false, window.minButton or false }) do
				if button and button.nativeSize then button:SetSize(button.nativeSize[1], button.nativeSize[2]) end
			end
			b.nativeMoved = nil
		end
	end,
}
UI.LookKind("native", KIND)

-- Registers another look built like this one, with different art and sizes.
--   frame   what differs from FRAMES.native, merged one table deep. It can also have
--             own     its art isn't in this client's atlases, so other files must use its Info and Put
--             UNTINT  picking its preset's color again turns `tint` off. Always so with `own`
--             REST    the colors its art is left as it is in, { [Theme.Pick() key] = true }. Not merged
--             Run(t, info, length)   called with each edge's length when it changes
--             HOUSE, LINE, For, LIKE   see House, LineColor, Of and UI.GameFrameLay
--   kind    what differs from KIND (UI.LookKind). Its only option is TINT, unless it lists others. steel: the colors of
--           its metal, like an entry of CHROME, for the `metal`, `chrome`, `chromeColors` and `foot` fields
function UI.GameFrame(key, frame, kind)
	local base = FRAMES.native
	for name, value in pairs(base) do
		local own = frame[name]
		if own == nil then
			frame[name] = value
		elseif type(value) == "table" and name ~= "REST" then
			for k, v in pairs(value) do
				if own[k] == nil then own[k] = v end
			end
		end
	end
	frame.key = key
	FRAMES[key] = frame
	local def = { kin = "native", options = { TINT } }
	for k, v in pairs(KIND) do
		if k ~= "options" then def[k] = v end
	end
	for k, v in pairs(kind) do def[k] = v end
	local steel = kind.steel
	if steel then
		-- In your color our controls next to the art take the theme's colors, which follow it (`metal`).
		def.chrome = function() return Tinted() and "tint" or "steel" end
		def.chromeColors = { steel = steel, bronze = steel, silver = steel, tint = { strip = steel.strip } }
		def.metal = function() return Tinted() and OwnMetal() or steel.metal end
		def.foot = { fill = steel.strip, fillA = steel.strip[4], ruleA = 0.6, rule = function()
			local c = steel.edge
			if not Tinted() then return c[1], c[2], c[3] end
			local r, g, b = Lit(Shy.Theme.Accent, 1)()
			local top = max(c[1], c[2], c[3])
			return r * top, g * top, b * top
		end }
	end
	return UI.LookKind(key, def)
end

-- Returns a look's frame table, for code that restyles the game's windows: Native's if the look has none. look nil: the
-- current one. `small`: its portrait is the small one, as on the game's bags.
function UI.GameFrameOf(look)
	return FRAMES[look or Shy.Theme.Look()] or FRAMES.native
end

-- Returns a look's art for an atlas name, like GetAtlasInfo, with its texcoords also as a list in `coords`. nil if
-- the client's atlas of that name is what the look uses.
function UI.GamePiece(atlas, look)
	local F = UI.GameFrameOf(look)
	if not F.own then return nil end
	local info = F.Info(atlas)
	if not info or info.same then return nil end
	if not info.coords then info.coords = { info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord } end
	return info
end

-- Returns how far to tint a look's piece (UI.GameTint's k), or false for a picture that keeps its colors: a class's
-- background, and a bag slot, whose color would look like an item's quality.
do
	local PICTURES = { "^ui%-character%-info%-%a+%-bg$", "^bags%-item%-" }
	function UI.GamePieceTint(atlas)
		atlas = atlas:lower()
		for _, pattern in ipairs(PICTURES) do
			if atlas:find(pattern) then return false end
		end
		return 1
	end
end

-- Puts a look's picture for a window (PORTRAIT.PICTURES) on a texture over a game window's portrait. is: as for
-- UI.Window. said: as for Pictured. Returns false if the look has no picture for it. t nil: only checks that.
function UI.GamePortrait(t, look, is, said)
	local picture, how, what, l, r, top, bottom = Pictured(UI.GameFrameOf(look), is, said or NO_ONE)
	if not picture then return false end
	if not t then return true end
	if how == "unit" then SetPortraitTexture(t, what) else t:SetTexture(what) end
	t:SetTexCoord(l or 0, r or 1, top or 0, bottom or 1)
	return true
end

-- UI.GameFrameLay(frame, opts) puts a look's window frame on a frame of ours that covers a game window. Can be called
-- again. Returns false if Blizzard's frame should stay: the look uses it, or has no layout like it.
--   look       nil for the current one
--   like       the game window's NineSlice. The look's layout is picked by its corners' atlases, from the list F.LIKE
--   portrait, maximize   used when `like` can't be read. false: no portrait. true: room for a maximize button
do
	-- OnSizeChanged: like Runs.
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
	-- Returns a NineSlice piece's atlas in lower case, or nil.
	local function Worn(nine, piece)
		local t = nine and rawget(nine, piece)
		local atlas = type(t) == "table" and t.GetAtlas and t:GetAtlas() or nil
		if not atlas or issecretvalue(atlas) or atlas == "" then return nil end
		return atlas:lower()
	end
	-- Returns a NineSlice corner's x offset, or nil.
	local function Out(nine, piece)
		local t = rawget(nine, piece)
		local _, _, _, x = t:GetPoint(1)
		if type(x) ~= "number" or issecretvalue(x) then return nil end
		return floor(x + 0.5)
	end
	-- Returns the layout with the same top corners as the NineSlice. Some share their corners: the one with the same
	-- offsets, else the first. false: none has them. nil: they can't be read.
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
				UI.GameTint(t, 1, F.key)
				t:SetSnapToPixelGrid(false)
				t:SetTexelSnappingBias(0)
				t:ClearAllPoints()
				if def.a then
					t:SetPoint(def.point, lay[def.a], def.rel, piece.x or 0, piece.y or 0)
					t:SetPoint(def.rel, lay[def.b], def.point, piece.x1 or 0, piece.y1 or 0)
				else
					t:SetPoint(def.point, frame, def.point, piece.x or 0, piece.y or 0)
				end
			end
		end
		Sized(frame)
		return true
	end
end

-- Our buttons in this look (UI.KEY_MAKES) use the game's button art: UI-Panel-Button for normal ones, RedButton for a
-- window's close, maximize and minimize. Colored by Slot.GameMetal: the game's red, or your color with `tint` on.
do
local PANEL = "Interface\\Buttons\\UI-Panel-Button-"
-- The art is cut in nine, so tall buttons don't get stretched ends. In texels: the file is 128 x 32, the art 80 x 22 at
-- its top left. END: its ends' width. ROW: its top and bottom rows' height. L, M, R, V: the cuts as texcoords.
local SLICE = { END = 12, TALL = 22, ROW = 7, FILE_W = 128, FILE_H = 32, ART_W = 80,
	L = { 0, 0.09375 }, M = { 0.09375, 0.53125 }, R = { 0.53125, 0.625 }, V = 0.6875 }
local ROWS = { { 0, SLICE.ROW / SLICE.FILE_H }, { SLICE.ROW / SLICE.FILE_H, (SLICE.TALL - SLICE.ROW) / SLICE.FILE_H },
	{ (SLICE.TALL - SLICE.ROW) / SLICE.FILE_H, SLICE.V } }
local COLS = { SLICE.L, SLICE.M, SLICE.R }
local EXIT = { up = "RedButton-Exit", down = "RedButton-exit-pressed", off = "RedButton-Exit-Disabled", lit = "RedButton-Highlight" }
-- The highlight's alpha: under the mouse, and on a primary button at rest.
local GLOW = { LIT = 1, REST = 0.45 }
local EXPAND = { up = "RedButton-Expand", down = "RedButton-Expand-Pressed", off = "RedButton-Expand-Disabled" }
local CONDENSE = { up = "RedButton-Condense", down = "RedButton-Condense-Pressed", off = "RedButton-Condense-disabled" }
local HIDE = { up = "RedButton-MiniCondense", down = "RedButton-MiniCondense-pressed", off = "RedButton-MiniCondense-disabled" }
-- Returns a UI.KEY_MAKES entry. Other looks call it as UI.GameKeyMake.
--   field   the button's field for this entry's textures
--   Put     (texture, atlas): sets a RedButton atlas
--   inks    the text's colors, { rest, lit, off }. nil: the theme's
--   quiet   true: buttons with plate = false have no art at rest
local function Make(field, Put, inks, quiet)
-- Sizes the nine slices. The ends and rows are only scaled down, on buttons under 22 high. Returns false if the size
-- can't be read.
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
-- UI.KeyPlate's plates (cards, pills) use the game's inset frame instead (InsetFrameTemplate).
-- FOOT: the y offset of its bottom corners. SIDES: { atlas, corner a, corner b, its point at a, its point at b, a's
-- point, b's point }.
local INSET = { GROUND = "Interface\\FrameGeneral\\UI-Background-Marble", FOOT = -1,
	CORNERS = { { "UI-Frame-InnerTopLeft", "TOPLEFT" }, { "UI-Frame-InnerTopRight", "TOPRIGHT" },
		{ "UI-Frame-InnerBotLeftCorner", "BOTTOMLEFT" }, { "UI-Frame-InnerBotRight", "BOTTOMRIGHT" } },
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
-- Puts the game's inset on nine textures: the background, four corners, four edges. left, top, right, bottom: its
-- sides, as distances from the top left of `to`.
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
	for i = 1, 9 do UI.GameTint(parts[i], i == 1 and UI.NATIVE_GROUND_LIT or 1) end
end
-- Colors a texture with c (from Slot.GameMetal), or with tone if there is one. Only when it changed. c's numbers are
-- kept to compare, as that table is reused. Call NativeFresh after changing the texture's art.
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
	-- shyUnplated: its owner draws something else instead.
	if f.shyUnplated or (quiet and f.shyPlate == false and not (f.cross or f.maxi or f.mini)) then
		for _, t in ipairs(parts.slices) do t:Hide() end
		parts.glow:Hide()
		parts.exit:Hide()
		parts.exitLit:Hide()
		return
	end
	local off = f.dimmed or (f.IsEnabled and not f:IsEnabled())
	local metal, grey = Shy.Slot.GameMetal(nil, true)
	if f.cross or f.maxi or f.mini then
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
	if not NativeCaps(f) then
		-- No size yet, so nothing is drawn. NativeSized draws this state once it has one.
		parts.waits, parts.waitLit, parts.waitDown, parts.waitPrimary = true, lit, down, primary
		parts.glow:Hide()
		return
	end
	parts.waits = nil
	-- A toggle that's off uses the disabled art.
	local s = f.shyPress
	local idle = s and s.toggle and not s.on and not down
	if parts.lit ~= "panel" then
		parts.lit = "panel"
		parts.glow:SetTexture(PANEL .. "Highlight")
		parts.glow:SetTexCoord(0, 0.625, 0, SLICE.V)
		NativeFresh(parts.glow)
	end
	-- A button's tone only colors the art when it's desaturated. With the game's red, only the text has it.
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
-- OnSizeChanged.
local function NativeSized(f)
	local parts = f[field]
	if NativeCaps(f) and parts.waits then NativeMark(f, parts.waitLit, parts.waitDown, parts.waitPrimary) end
end
return { edge = { UI.KEY_EDGE, UI.KEY_SLICE }, own = true, inks = inks,
	-- Repaints it at rest, for a change that isn't the mouse's: a maximize button that becomes a restore one.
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
		-- The RedButton art includes a symbol, so it covers ours.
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
			f:HookScript("OnSizeChanged", NativeSized)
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

-- UI.GameControls(look, Info) -> { check, tabs, picks, menu, drop }: the game's check boxes, tabs, menus and dropdowns,
-- for the fields of those names in UI.LookKind. Info: the look's (see FRAMES.native), whose pieces also have `per`,
-- the texels a unit, and `slice`, the margins of one drawn in nine parts. The numbers are the same in every client with
-- these templates.
function UI.GameControls(LOOK, Info)
	-- The check box, from MinimalCheckboxTemplate. W, H: the art's size. BOX: the size of the box you see in it.
	local CHECK = { W = 30, H = 29, BOX = 24,
		PIECES = { box = "checkbox-minimal", tick = "checkmark-minimal", off = "checkmark-minimal-disabled" } }
	function CHECK.Put(t, piece)
		local name = CHECK.PIECES[piece]
		local info = Info(name)
		-- The last argument resets the texcoords. SetAtlas keeps old ones without it.
		if not info then return t:SetAtlas(name, false, nil, true) end
		t:SetTexture(info.file)
		t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
		UI.GameTint(t, 1, LOOK)
	end
	-- Tabs above a page, from PanelTopTabButtonTemplate. The art is the game's bottom tab, flipped.
	--   rest, lit     a normal tab and the picked one: the atlases of its left end, middle and right end
	--   ends, tall    the ends' widths and the art's height
	--   LEFT, RIGHT   how far the art goes past the tab's edges
	--   WORDS         from the tab's bottom to the middle of its text
	--   KEEP          how much of the art's height shows, 0 to 1, from the tab's bottom up
	--   APART         the gap between two tabs
	--   OVER          under the mouse, the normal art is added again at this alpha
	--   inks          text colors
	local TABS = { KEEP = 0.75, APART = 3, OVER = 0.4,
		rest = { left = "uiframe-tab-left", mid = "_uiframe-tab-center", right = "uiframe-tab-right",
			ends = { 35, 37 }, tall = 36, LEFT = -3, RIGHT = 7, WORDS = 8 },
		lit = { left = "uiframe-activetab-left", mid = "_uiframe-activetab-center", right = "uiframe-activetab-right",
			ends = { 35, 37 }, tall = 42, LEFT = -1, RIGHT = 8, WORDS = 12 },
		inks = { rest = { 1, 0.82, 0 }, lit = { 1, 1, 1 }, over = { 1, 1, 1 } } }
	-- Puts a tab piece on a texture, flipped. l, r: the part of its width to show, 0 to 1. A piece one texel wide uses
	-- the middle of that texel, so it can stretch without blending into its neighbors.
	function TABS.Put(t, name, l, r)
		local info = Info(name)
		local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
		if info.width * info.per <= 1 then l, r = 0.5, 0.5 end
		t:SetTexture(info.file)
		t:SetTexCoord(u0 + (u1 - u0) * l, u0 + (u1 - u0) * r, v1, v1 - (v1 - v0) * TABS.KEEP)
		UI.GameTint(t, 1, LOOK)
	end
	-- Puts a piece on three textures: left end, middle, right end. Returns the ends' widths. Only the middle may
	-- stretch.
	local function Thirds(parts, name)
		local info = Info(name)
		local u0, u1, v0, v1 = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
		local l, r = info.slice[1], info.slice[3]
		local a, b = u0 + (u1 - u0) * l / info.width, u1 - (u1 - u0) * r / info.width
		for i = 1, 3 do parts[i]:SetTexture(info.file) end
		parts[1]:SetTexCoord(u0, a, v0, v1)
		parts[2]:SetTexCoord(a, b, v0, v1)
		parts[3]:SetTexCoord(b, u1, v0, v1)
		for i = 1, 3 do UI.GameTint(parts[i], 1, LOOK) end
		return l, r
	end
	-- A row of choices where one is picked, like the raid manager's role filters (CRFManagerFilterRoleButtonTemplate).
	-- Each choice is a small dark button with no gap to the next. The atlases are by state: normal, under the mouse,
	-- held and picked (lit).
	local PICKS = { rest = "common-button-tertiary-normal-small", over = "common-button-tertiary-hover-small",
		down = "common-button-tertiary-pressed-small", lit = "common-button-tertiary-selected-small",
		inks = { rest = { 1, 0.82, 0 }, lit = { 1, 0.82, 0 }, over = { 1, 1, 1 } } }
	function PICKS.Put(parts, state) return Thirds(parts, PICKS[state]) end
	-- Menus, from MenuStyle1Mixin and MenuVariants.
	--   ground          the background, drawn in nine parts at ALPHA
	--   PAD             how far its line is outside the frame the rows fill: left, top, right, bottom
	--   SHADE           how far the art's shadow goes past that line, in the same order
	--   ACROSS, DOWN    the anchor points of the nine parts' columns and rows
	--   us, vs, xs, ys  scratch tables for MENUS.Put
	--   GAME            Blizzard's menus have these rows already, so they only get the background
	--   LAP             how far a submenu overlaps the end of its row
	--   MARK, WORDS     from a row's left end to its box's middle and to its text, as in MenuVariants
	--   HEAD            height of a section heading
	--   over            the highlight under the mouse
	--   more            the arrow of a row that opens a submenu
	--   inks            text colors: normal, a title, disabled
	--   SQUARE, ROUND   the box of a row you switch on or off, and of one you pick out of several. at: the tick's point
	--                   on the box and its offset
	local MENUS = { ground = "common-dropdown-bg", PAD = { 7, 2, 7, 3 }, SHADE = { 9, 6, 9, 12 }, ALPHA = 0.925,
		ACROSS = { "LEFT", "LEFT", "RIGHT", "RIGHT" }, DOWN = { "TOP", "TOP", "BOTTOM", "BOTTOM" },
		us = {}, vs = {}, xs = {}, ys = {},
		GAME = true, LAP = 1, MARK = 6, WORDS = 19, HEAD = 26,
		over = "Interface\\QuestFrame\\UI-QuestTitleHighlight",
		divider = { file = "Interface\\Common\\UI-TooltipDivider-Transparent", tall = 13 },
		more = { file = "Interface\\ChatFrame\\ChatFrameExpandArrow", size = 16 },
		font = "GameFontHighlight", inks = { text = { 1, 1, 1 }, title = { 1, 0.82, 0 }, off = { 0.5, 0.5, 0.5 } },
		SQUARE = { box = "common-dropdown-ticksquare", tick = "common-dropdown-icon-checkmark-yellow", at = { "CENTER", 2, 1 } },
		ROUND = { box = "common-dropdown-tickradial", tick = "common-dropdown-icon-radialtick-yellow", at = { "TOPLEFT", 0, 0 } } }
	-- Puts a whole piece on a texture, at its normal size.
	function MENUS.Art(t, name)
		local info = Info(name)
		if info and not info.same then
			t:SetTexture(info.file)
			t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
		else
			t:SetAtlas(name, false, nil, true)
		end
		if info then t:SetSize(info.width, info.height) end
		UI.GameTint(t, 1, LOOK)
	end
	-- Sets a row's box and tick. round: see ROUND above.
	function MENUS.Tick(box, tick, round)
		local T = round and MENUS.ROUND or MENUS.SQUARE
		MENUS.Art(box, T.box)
		MENUS.Art(tick, T.tick)
		tick:ClearAllPoints()
		tick:SetPoint(T.at[1], box, T.at[1], T.at[2], T.at[3])
	end
	-- Puts the background on nine textures around `f`, in rows from the top left.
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
				UI.GameTint(t, 1, LOOK)
			end
		end
	end
	-- The button that opens a dropdown, from WowStyle1DropdownTemplate.
	--   holder       its dark box. OUT: how far that goes past the button: left, top, right, bottom
	--   ARROWS, AT   the arrow button's atlases by state, and its offset from the button's right end
	--   TEXT, ROOM   the text's left and right insets
	local DROP = { holder = "common-dropdown-textholder", OUT = { 8, 7, 8, 9 }, AT = { 1, -3 }, TEXT = 8, ROOM = 26,
		ARROWS = { rest = "common-dropdown-a-button", over = "common-dropdown-a-button-hover",
			down = "common-dropdown-a-button-pressed", downOver = "common-dropdown-a-button-pressedhover",
			open = "common-dropdown-a-button-open", off = "common-dropdown-a-button-disabled" },
		font = "GameFontHighlight", inks = { rest = { 1, 1, 1 }, off = { 0.5, 0.5, 0.5 } } }
	function DROP.Put(parts) return Thirds(parts, DROP.holder) end
	-- state: a key of ARROWS.
	function DROP.Arrow(t, state) MENUS.Art(t, DROP.ARROWS[state]) end
	return { check = CHECK, tabs = TABS, picks = PICKS, menu = MENUS, drop = DROP }
end

-- UI.GameScroll(S) -> scroll function, for UI.LookKind's `scroll`: a scroll bar with an arrow button at each end. The normal
-- slim bar is still there, but invisible. It handles the mouse between the arrows, and our art shows its position. S:
--   field      the scroll area's field for this bar, a table { area, thumb, track, up, down, on } (thumb, track: the slim
--              bar's)
--   K          the art's scale. An area with little room for a bar gets a smaller one
--   LEAST      with less room than this, an area keeps the slim bar, because the arrows would be too small to read
--   Size(name) -> width, height, Put(t, name, off)   a piece's normal size, and putting it on a texture. off: it's for a
--              disabled arrow
--   up, down   the arrows' art: { rest, down, off, lit }. lit is laid over the others under the mouse, in the blend mode BLEND
--   Make(s, area, k) -> regions   makes the rest of the bar. k: the scale for this area. The regions show and hide with it
--   Lay(s, view, far, at)         places it. view: the area's height. far: how far it can scroll. at: 0 (top) to 1
do
	local FOLLOW = { "Show", "Hide", "SetShown", "SetPoint", "SetWidth" }   -- the slim thumb's methods that move or change it
	local WHEEL = { up = 1, down = -1 }   -- how far a press on an arrow turns the mouse wheel
	local function Lay(S, s)
		local on = s.on == true and s.track:IsShown()
		s.up:SetShown(on)
		s.down:SetShown(on)
		for _, region in ipairs(s.regions) do region:SetShown(on) end
		if not on then return end
		local view, far, now = s.area:GetHeight(), s.area:Range(), s.area:At()
		if issecretvalue(view) or not (view and far and now) then return end
		local at = far > 0 and min(1, max(0, now / far)) or 0
		S.Lay(s, view, far, at)
		-- An arrow with nothing left to scroll to is disabled.
		local up, down = at > 0, at < 1
		if s.canUp ~= up then
			s.canUp = up
			s.up:SetEnabled(up)
		end
		if s.canDown ~= down then
			s.canDown = down
			s.down:SetEnabled(down)
		end
	end
	local function Arrow(S, area, side, k)
		local art, b = S[side], CreateFrame("Button", nil, area)
		local w, h = S.Size(art.rest)
		b:SetSize(w * k, h * k)
		b:SetFrameLevel(area:GetFrameLevel() + 12)   -- above the slim bar, which would take the click
		b:SetPoint(side == "up" and "TOPRIGHT" or "BOTTOMRIGHT")
		local function Piece(name, off)
			local t = b:CreateTexture()
			t:SetAllPoints()
			S.Put(t, name, off)
			return t
		end
		b:SetNormalTexture(Piece(art.rest))
		b:SetPushedTexture(Piece(art.down))
		b:SetDisabledTexture(Piece(art.off, true))
		b:SetHighlightTexture(Piece(art.lit), S.BLEND or "ADD")
		b:SetScript("OnClick", function()
			local wheel = area:GetScript("OnMouseWheel")
			if wheel then wheel(area, WHEEL[side]) end
		end)
		UI.PadSkip(b, true, true)
		return b
	end
	function UI.GameScroll(S)
		return function(area, thumb, track, on)
			local s = area[S.field]
			if not s then
				if not on or (area.barRoom or S.LEAST) < S.LEAST then return end
				s = { area = area, thumb = thumb, track = track }
				area[S.field] = s
				local wide = S.Size(S.up.rest)
				local k = min(S.K, (area.barRoom or wide) / wide)
				s.up, s.down = Arrow(S, area, "up", k), Arrow(S, area, "down", k)
				s.regions = S.Make(s, area, k)
				local function Follow() Lay(S, s) end
				for _, method in ipairs(FOLLOW) do hooksecurefunc(thumb, method, Follow) end
				area:HookScript("OnSizeChanged", Follow)
			end
			s.on = on == true
			area:ShowSlim(not on, not on)
			-- This also runs while an area is being made, before it has Range and At.
			if not on or area.Range and area.At then Lay(S, s) end
		end
	end
end

-- UI.GAME_PICTURES: what the game's windows show in a large portrait, for a look's PORTRAIT.PICTURES. By a window's `is`,
-- with the fields explained above Pictured. Windows without an entry keep their picture.
do
	local BOOK, GUILD = "Interface\\QuestFrame\\UI-QuestLog-BookIcon", "Interface\\GuildFrame\\GuildFrame"
	-- Your guild's tabard, placed as in the guild window. x, y: from the window's top left, to the emblem's center but to
	-- the others' top left. SetLargeGuildTabardTextures colors them.
	local TABARD = {
		CLOTH = { file = GUILD, w = 60, h = 60, x = -5, y = 8, cut = { 0.63183594, 0.69238281, 0.61914063, 0.74023438 } },
		EMBLEM = { h = 64, x = 25, y = -23 },
		RIM = { file = GUILD, w = 60, h = 59, x = -5, y = 7, cut = { 0.63183594, 0.69238281, 0.74414063, 0.86523438 } },
	}
	UI.GAME_PICTURES = {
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
	}
end

-- UI.GameRings(F) -> small. Gives most of our windows the small portrait ring of the game's bags (HeldBagLayout), in a
-- look whose frame table F has the large one. Returns the small ring's frame table. Call it after UI.GameFrame.
--   SIZE, X, Y   the portrait's size and offset
--   TITLE, BAR   where the title and the title bar's content start, from the left
--   UNDER        the gap from the ring down to the content, which so starts 38 down
--   LARGE        the windows that have the large ring in the game, by `is`
-- Two kinds have the large ring, by UI.Window's `corner`: "centred" (nothing is near the ring) and "beside" (something is
-- next to it) if the window is in LARGE. Blizzard's windows keep the ring they have.
do
	local RING = { SIZE = 36, X = -4, Y = 1, TITLE = 35, BAR = 43, UNDER = 3,
		LARGE = { vendor = true, buyback = true, trainer = true, auction = true, bank = true, talk = true, mail = true,
			quests = true, group = true, journal = true, professions = true, guild = true, spells = true, flight = true } }
	-- Returns a copy of the tabard table T, scaled and moved from the portrait P to the small ring.
	local function Shrunk(T, P)
		local k = RING.SIZE / P.SIZE
		local out = {}
		for name, part in pairs(T) do
			local p = {}
			for key, value in pairs(part) do p[key] = value end
			p.x, p.y = RING.X + (part.x - P.X) * k, RING.Y + (part.y - P.Y) * k
			p.w, p.h = part.w and part.w * k, part.h and part.h * k
			out[name] = p
		end
		return out
	end
	local function Over(base, own) return setmetatable(own, { __index = base }) end
	function UI.GameRings(F)
		local P = F.PORTRAIT
		local small = Over(F, {
			small = true, LAYOUT = "HeldBagLayout",
			PORTRAIT = Over(P, { SIZE = RING.SIZE, X = RING.X, Y = RING.Y,
				PICTURES = Over(P.PICTURES, { guild = { tabard = Shrunk(P.PICTURES.guild.tabard, P) } }) }),
			TITLE = Over(F.TITLE, { LEFT = RING.TITLE }),
			BAR = Over(F.BAR, { LEFT = RING.BAR }),
			UNDER = RING.SIZE - RING.Y + RING.UNDER,
		})
		-- Returns the frame table for the housing h.
		function F.For(h)
			local owner = h and h.owner
			local window = owner and (owner.shyFoldFor or owner)
			if not window or window.shyWindow ~= true then return F end
			local corner = window.shyCorner
			if corner == "centred" or (corner == "beside" and RING.LARGE[window.shyIs]) then return F end
			return small
		end
		return small
	end
end
