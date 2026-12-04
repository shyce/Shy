-- The native look: the frame the game's windows wear (the character window, the bags, the group finder), laid on our
-- windows as the game lays it on its own: its round portrait at the top left (the window's mark in it), its title in
-- the title bar. Its pieces and their offsets are read from the game's own layout (NineSliceUtil's
-- PortraitFrameTemplate, with this client's adjustments already in it), its background, portrait and title stand as
-- PortraitFrameTexturedBaseTemplate stands them, and its buttons and × are the game's (UI.KEY_MAKES.native).
-- A window's head is the title bar, at the bar's own height: its words, tabs and buttons stand on the bar's dark, past
-- the portrait (UI.HeadBand). What the window holds starts under the portrait, as in the game's windows.
-- Nothing of it is ours, so a window of ours stands beside one of the game's as its twin. A piece on screen (chat, the
-- meter, a hover) wears a thin line of ours, drawn white and lit in the look's metal. A window too small for the frame
-- wears it smaller.
local UI = Shy.UI
local max, min = math.max, math.min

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
-- wears the frame smaller, so its corners never meet.
local N = { TOP = 21, SIDE = 6, FOOT = 6, SMALL = 120 }
-- The look a piece wears as its own (Mine): a second made on a window (the housing behind its side tabs) is a piece,
-- lined as any is, and leaves the window's frame, head, ×, line and page to the window's own look.
local function Mine(h)
	local owner = h.owner
	return owner ~= nil and (owner.shyLook == nil or owner.shyLook == h)
end
local function Window(h) return h ~= nil and Mine(h) and h.owner.shyWindow == true end
-- A housing of the action bars (the bars' own, the pet's deck, the side bars' racks: UI.Panel's `bars`) stands on the
-- rock inside its frame, as in any housing here (BAR_ROCK).
local function Barred(h) return h.bars == true and not Window(h) end
-- A hover of ours (h.tip) stands on the game's own tooltip ground (TooltipDefaultLayout's Center, in
-- TOOLTIP_DEFAULT_BACKGROUND_COLOR) inside our line. The accent stays ours: the light in its top edge and its title's
-- band. IN: how far in what stands on any lined piece starts; GROUND: the color while the game's can't be read. (Its
-- ground starts at METAL.GROUND.)
local TIP = { CENTER = "Tooltip-NineSlice-Center", IN = 4, GROUND = { 0.09, 0.09, 0.19 } }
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
local METAL = {
	FRAME = { FILE = Shy.MEDIA .. "NativeFrame", CORNER = { 17, 16, 22, 23 } },
	-- CUT: how far its inner keyline cuts across a corner of what it holds (from IN, along each side); the small
	-- line's inside is square.
	LINE = { FILE = Shy.MEDIA .. "NativeLine", CORNER = { 12, 12, 14, 14 }, CUT = 3 },
	SMALL = { FILE = Shy.MEDIA .. "NativeLineSmall", CORNER = { 7, 7, 11, 11 }, CUT = 0 },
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
-- ... for a piece `w` by `tall`: the smaller line where they can't be read.
local function Fitting(w, tall)
	if type(w) ~= "number" or type(tall) ~= "number" or issecretvalue(w) or issecretvalue(tall) then return METAL.LINE end
	local least = min(w, tall)
	if least >= METAL.FRAME.LEAST then return METAL.FRAME end
	if least >= METAL.LINE.LEAST then return METAL.LINE end
	return METAL.SMALL
end
-- The rock inside it, as the game's own backgrounds inside a cut frame: to the middle of its metal line, which runs 2 in
-- from its left and top and 6 in from its right and bottom (its pieces' shadow falls outside there), each corner cut at
-- 45 degrees `CUT` along each side, on the metal's own diagonal (Media\Bevel<corner>: a mask taking the corner's
-- triangle off, white past it). A texture takes three masks at most: the rock's top `CUT` is a strip of its own with
-- the two top corners' (its join with the rest under the frame's top shadow), the rest takes the two bottom ones.
-- OUT: the frame laid that much further out at its right and its foot, so its metal stands as far from the bars on
-- every side (the game's own lays it 6 out at the top left and 5 at the foot right: MainActionBar.xml's BorderArt).
local BAR_ROCK = { LEFT = 2, TOP = 2, RIGHT = 6, BOTTOM = 6, CUT = 5, OUT = 4,
	MASKS = { { "TL", "TOPLEFT", top = true }, { "TR", "TOPRIGHT", top = true }, { "BL", "BOTTOMLEFT" },
		{ "BR", "BOTTOMRIGHT" } } }
local DARK = { 0.06, 0.06, 0.06 }
-- The grounds in a piece's color: the game's rock greyed and lit ROCK of the way to the color at full strength (in
-- Bronze it reads as the game's own warm rock); a piece's dark fill the color at full strength, darkened to FILL.
local GROUND = { ROCK = 0.5, FILL = 0.16 }
-- `color` (a function) at full strength, `k` of the way from white: what lights grey art in it.
local function Lit(color, k)
	return function()
		local r, g, b = color()
		local top = max(r, g, b, 0.01)
		return 1 + (r / top - 1) * k, 1 + (g / top - 1) * k, 1 + (b / top - 1) * k
	end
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
UI.NATIVE_GROUND = 0.5   -- how far the game's grounds are lit toward your color
-- The game's own metal, its bronze or silver as the look's option says, while this look is worn (nil otherwise): what
-- stays out of your color (a bag slot's frame, whose color says an item's quality).
local BRONZE = { 0.80, 0.62, 0.38 }
function UI.NativeGameMetal()
	if Shy.Theme.Look() ~= "native" then return nil end
	return UI.NativeSilver() and SILVER or BRONZE
end
-- What our own rings and dials wear in this look (the look's `metal`, UI.LookMetal): your color, as the game's metal
-- beside them.
local ownMetal = {}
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
local BAR = { H = 21, MID = 11, LEFT = PORTRAIT.X + PORTRAIT.SIZE + 12, CONTROL = 19, GAP = 6, AFTER = 18, TEXT = 14 }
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
	elseif owner and owner.shyPortraitless then
		layout = (owner.maxButton and NineSliceUtil.GetLayout(BARE.LAYOUT .. "Minimizable")) or NineSliceUtil.GetLayout(BARE.LAYOUT)
	else
		layout = NineSliceUtil.GetLayout(LAYOUT)
		if owner and owner.maxButton and name == "TopRightCorner" then
			local double = NineSliceUtil.GetLayout(MINIMIZABLE)
			if double and double[name] then return double[name], double end
		end
	end
	return layout and layout[name], layout
end

-- A window of ours (UI.Panel's `window`): the only kind that wears the frame.
local function Framed(h) return Window(h) end
-- ... and one of them made without a portrait.
local function Bare(h) return Framed(h) and h.owner.shyPortraitless == true end
-- Where the bar's words and what stands on it begin, from the window's left: past the portrait, or near the edge.
local function BarLeft(h) return Bare(h) and BARE.LEFT or BAR.LEFT end

local function Scale(w, tall)
	if not w or not tall or issecretvalue(w) or issecretvalue(tall) or w <= 0 or tall <= 0 then return 1 end
	return max(0.25, min(1, min(w, tall) / N.SMALL))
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
	t:SetTexCoord(p[1], p[2], p[3], p[4])
	t:SetHorizTile(false)
	t:SetVertTile(false)
	if p.w then t:SetWidth(p.w) end
	if p.h then t:SetHeight(p.h) end
	t:SetSnapToPixelGrid(false)
	t:SetTexelSnappingBias(0)
	t:SetDesaturated(false)
	Shy.Theme.Tint(t, color)
end

-- A piece of the frame as NineSlice sets one up: its atlas at its own size, tiled as the atlas says, mirrored as the
-- layout asks, unsharpened (the layout's disableSharpening). False when the game has no such piece. Any piece but a
-- window wears its part of our line instead.
local function Wear(t, def, h)
	if Metal(h) then
		LineWear(t, Spec(h), def.piece, LineColor(h))
		return true
	end
	local layout, whole = Piece(def.piece, h)
	local info = layout and C_Texture.GetAtlasInfo(layout.atlas)
	if not info then return false end
	UI.LookWear(t, { atlas = layout.atlas })
	local l, r, top, bottom = 0, 1, 0, 1
	if layout.mirrorLayout or (whole and whole.mirrorLayout) then
		if def.flipX then l, r = r, l end
		if def.flipY then top, bottom = bottom, top end
	end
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
	local head = owner.head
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
	local b = owner and owner.head and owner.head.close
	if not b or b.nativePlacing then return end
	local on = Framed(h) and Shy.Theme.Look() == "native" and h.nativeInset ~= nil
	if not b.nativeSize then b.nativeSize = { b:GetWidth(), b:GetHeight() } end
	b.nativePlacing = true
	local maxi = owner.maxButton
	if maxi and not maxi.nativeSize then maxi.nativeSize = { maxi:GetWidth(), maxi:GetHeight() } end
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
		if maxi then
			maxi:SetSize(CLOSE.SIZE, CLOSE.SIZE)
			maxi:ClearAllPoints()
			maxi:SetPoint("RIGHT", b, "LEFT", 0, 0)
		end
	elseif b.nativeMoved then
		b:SetSize(b.nativeSize[1], b.nativeSize[2])
		if maxi then maxi:SetSize(maxi.nativeSize[1], maxi.nativeSize[2]) end
	end
	b.nativeMoved = on or nil
	b.nativePlacing = nil
	-- (Each stood again after the header stands it: the × first, the maximize after it.)
	for _, button in ipairs({ b, maxi or false }) do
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
	if Busy(h.owner) then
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
	local owner = h.owner
	local words = Titled(owner)
	h.nativeTitle:SetText(words or "")
	h.nativeTitle:SetShown(framed and words ~= nil and words ~= "")
	PlaceTitle(h)
	-- (A game icon fills the circle, in its own colors.)
	local icon = owner and owner.shyPortraitIcon or nil
	h.nativeIcon = icon ~= nil
	local mark = icon or (owner and (owner.shyPortrait or (owner.shyIcon ~= Shy.core.mark and owner.shyIcon))) or nil
	h.nativePortrait:SetTexture(mark or PORTRAIT.ART)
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

-- Its head placed again (UI.lua's PlaceHead): the × seated as this look seats it, one come since it was dressed too.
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

-- A housing's accent line, and what any look laid over it, put away while this look is worn: the game's windows and
-- pieces (its chat) wear none, a window's title bar has the frame's own line. Given back when another look is worn.
-- (The look's half of it alone, UI.LineAway: a fold or a head that wants it shows it again once another look is worn.
-- A fold's line isn't the look's to put away: it shows the piece is open.)
local function Line(h, on)
	if not Mine(h) then return end
	local owner = h.owner
	local line = owner and owner.shyLine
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
	local head = owner and owner.head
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
	-- The portrait, under the corner's ring (the ring is the corner piece's own art).
	local ground = kit.Reg("nativePortraitBg", holder:CreateTexture(nil, "OVERLAY", nil, -2))
	ground:SetColorTexture(PORTRAIT.GROUND[1], PORTRAIT.GROUND[2], PORTRAIT.GROUND[3], 1)
	local fox = kit.Reg("nativePortrait", holder:CreateTexture(nil, "OVERLAY", nil, -1))
	fox:SetTexture(PORTRAIT.ART)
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
	for _, c in ipairs(CORNERS) do Wear(kit.Reg(c.key, holder:CreateTexture(nil, "OVERLAY", nil, 2)), c) end
	for _, e in ipairs(EDGES) do Wear(kit.Reg(e.key, holder:CreateTexture(nil, "OVERLAY", nil, 1)), e) end
	-- (Over our fill, under everything a window holds.)
	local bg = kit.Reg("nativeBg", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
	bg:SetTexture(BG.FILE, "REPEAT", "REPEAT")
	bg:SetHorizTile(true)
	bg:SetVertTile(true)
	-- (The rock's top strip round the bars, and the corners' masks: Dress, Fit.)
	local strip = kit.Reg("nativeBgTop", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
	strip:SetTexture(BG.FILE, "REPEAT", "REPEAT")
	strip:SetHorizTile(true)
	strip:SetVertTile(true)
	h.nativeCuts = {}
	for _, def in ipairs(BAR_ROCK.MASKS) do
		local m = owner:CreateMaskTexture()
		m:SetTexture(Shy.MEDIA .. "Bevel" .. def[1], "CLAMPTOWHITE", "CLAMPTOWHITE")
		h.nativeCuts[#h.nativeCuts + 1] = { mask = m, point = def[2], top = def.top == true }
	end
	-- (A hover's ground: the game's tooltip's own, over our fill.)
	local tipGround = kit.Reg("nativeTipBg", owner:CreateTexture(nil, "BACKGROUND", nil, -5))
	tipGround:SetAtlas(TIP.CENTER)
	local streaks = kit.Reg("nativeStreaks", owner:CreateTexture(nil, "BACKGROUND", nil, -4))
	streaks:SetAtlas(BG.STREAKS, true)
	streaks:SetHorizTile(true)
end

local function Dress(h)
	local framed = Framed(h)
	for _, list in ipairs({ CORNERS, EDGES }) do
		for _, def in ipairs(list) do
			local t = h[def.key]
			t:SetShown(Wear(t, def, h))
		end
	end
	-- (A housing, the console's deck behind the bars, stands on the game's rock too, inside its frame; round the bars,
	-- cut at the corners as their frame is.)
	h.nativeBg:SetShown(framed or h.cap == true)
	local tipped = Tipped(h)
	h.nativeTipBg:SetShown(tipped)
	if tipped then
		local c = rawget(_G, "TOOLTIP_DEFAULT_BACKGROUND_COLOR")
		local r, g, b = TIP.GROUND[1], TIP.GROUND[2], TIP.GROUND[3]
		if c and c.GetRGB then r, g, b = c:GetRGB() end
		h.nativeTipBg:SetVertexColor(r, g, b, 1)
	end
	local cut = Barred(h)
	h.nativeBgTop:SetShown(cut)
	if h.nativeCut ~= cut then
		h.nativeCut = cut
		for _, c in ipairs(h.nativeCuts or {}) do
			local t = c.top and h.nativeBgTop or h.nativeBg
			if cut then t:AddMaskTexture(c.mask) else t:RemoveMaskTexture(c.mask) end
		end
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
	h.nativeStreaks:SetShown(framed and not flat)
	-- (The rock and its streaks greyed and lit in the piece's color while the switch is on, else the game's. A flat
	-- ground is the game's panel color.)
	local rock = Tinted(h) and Lit(UI.LookAccent(h), GROUND.ROCK) or nil
	for _, t in ipairs({ h.nativeBg, h.nativeBgTop, h.nativeStreaks }) do
		local own = rock ~= nil and not (flat and t == h.nativeBg)
		t:SetDesaturated(own)
		Shy.Theme.Tint(t, own and rock or WHITE)
	end
	h.nativePortraitBg:SetShown(framed and not Bare(h))
	h.nativePortrait:SetShown(framed and not Bare(h))
	Face(h, framed)
	Head(h, framed)
	Line(h, true)
	-- (The window's body sheet put away: the game's rock is the ground all the way down, as in its own windows.)
	local body = Mine(h) and h.owner.shyBody
	if body and body.shySheet then body.shySheet:SetAlpha(framed and 0 or 1) end
	if framed then Stack(h) end
end

local function Fit(h, g)
	local framed = Framed(h)
	Stack(h)
	local sheet = framed and h.owner.shyBody and h.owner.shyBody.shySheet
	if sheet then sheet:SetAlpha(0) end   -- (made after the window was dressed: put away here too)
	-- (Our line's pieces are small: at their own size on any piece.)
	local metal = Metal(h)
	local s = metal and 1 or Scale(g.w, g.tall)
	local to, inset = g.to, g.inset
	h.nativeTo, h.nativeInset = to, inset
	-- (A maximize come since it was dressed: its corner seats two buttons. A piece grown past the game's corners or
	-- shrunk under them: the other picture. Worn again.)
	local maxi = framed and h.owner.maxButton ~= nil or false
	local spec = metal and Fitting(g.w, g.tall) or METAL.FRAME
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
	local box = { inset[1] / s, inset[2] / s, inset[3] / s, inset[4] / s }
	-- (As NineSlice lays a corner: on the window's own corner, at the layout's offset.)
	for _, c in ipairs(CORNERS) do
		local t, layout = h[c.key], Piece(c.piece, h) or {}
		t:SetScale(s)
		t:ClearAllPoints()
		local sx = c.point:find("LEFT") and box[1] or -box[3]
		local sy = c.point:find("TOP") and -box[2] or box[4]
		t:SetPoint(layout.point or c.point, to, layout.relativePoint or c.point, sx + (layout.x or 0), sy + (layout.y or 0))
	end
	-- (And an edge: from one corner along to the other.)
	for _, e in ipairs(EDGES) do
		local t, layout = h[e.key], Piece(e.piece, h) or {}
		t:SetScale(s)
		t:ClearAllPoints()
		t:SetPoint(e.point, h[e.a], e.rel, layout.x or 0, layout.y or 0)
		t:SetPoint(e.rel, h[e.b], e.point, layout.x1 or 0, layout.y1 or 0)
	end
	if Tipped(h) then
		h.nativeTipBg:ClearAllPoints()
		h.nativeTipBg:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + METAL.GROUND, -inset[2] - METAL.GROUND)
		h.nativeTipBg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3] - METAL.GROUND, inset[4] + METAL.GROUND)
	end
	if h.cap and not framed then
		-- (A housing: the rock inside the frame's line, all round. Round the bars, half way under their frame's edges,
		-- each side by its own corner's size, so none of it shows past the metal.)
		-- (Inside our line where it is lined: none of the rock shows past its cut corners.)
		local side = Lined(h) and METAL.GROUND or BG.SIDE * s
		local l, t, r, b = side, side, side, side
		local barred = Barred(h)
		if barred then
			l, t, r, b = BAR_ROCK.LEFT, BAR_ROCK.TOP, BAR_ROCK.RIGHT - BAR_ROCK.OUT, BAR_ROCK.BOTTOM - BAR_ROCK.OUT
		end
		-- (Round the bars: the top strip first, the rest under it.)
		local strip = barred and BAR_ROCK.CUT or 0
		h.nativeBg:ClearAllPoints()
		h.nativeBg:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + l, -inset[2] - t - strip)
		h.nativeBg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3] - r, inset[4] + b)
		if barred then
			h.nativeBgTop:ClearAllPoints()
			h.nativeBgTop:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + l, -inset[2] - t)
			h.nativeBgTop:SetPoint("TOPRIGHT", to, "TOPRIGHT", -inset[3] - r, -inset[2] - t)
			h.nativeBgTop:SetHeight(strip)
		end
		for _, c in ipairs(barred and h.nativeCuts or {}) do
			c.mask:ClearAllPoints()
			c.mask:SetPoint(c.point, c.top and h.nativeBgTop or h.nativeBg, c.point)
			c.mask:SetSize(BAR_ROCK.CUT, BAR_ROCK.CUT)
		end
	end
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
	-- (From under the title bar: the frame's art is the bar's own dark.)
	h.nativeBg:SetPoint("TOPLEFT", to, "TOPLEFT", l + BG.SIDE * s, -top - BG.TOP * s)
	h.nativeBg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -r - BG.SIDE * s, b + BG.SIDE * s)
	h.nativeStreaks:ClearAllPoints()
	h.nativeStreaks:SetPoint("TOPLEFT", to, "TOPLEFT", l + BG.STREAK_IN * s, -top - BG.TOP * s)
	h.nativeStreaks:SetPoint("TOPRIGHT", to, "TOPRIGHT", -r - BG.SIDE * s, -top - BG.TOP * s)
	local streaks = C_Texture.GetAtlasInfo(BG.STREAKS)
	if streaks and streaks.height then h.nativeStreaks:SetHeight(streaks.height * s) end
end

-- The title bar a window's head stands on (UI.HeadBand), while this look frames it: nil otherwise.
local function Band(h)
	if not (Framed(h) and h.look == "native") then return nil end
	local inset = h.nativeInset or { 0, 0, 0, 0 }
	local band = h.nativeBand or {}
	h.nativeBand = band
	band.height, band.mid, band.control, band.text = BAR.H, inset[2] + BAR.MID, BAR.CONTROL, BAR.TEXT
	band.font = TITLE.FONT   -- (the title's own words' face: what follows them on the bar wears it too)
	band.left = inset[1] + BarLeft(h)
	-- (Clear of the ×, and the maximize beside it.)
	band.right = inset[3] + CLOSE.SIZE * (h.owner.maxButton and 2 or 1) + BAR.GAP
	-- (Past the title's words, when they stand at its left.)
	local title = h.nativeTitle
	local words = title and title:IsShown() and Busy(h.owner) and title:GetUnboundedStringWidth() or 0
	if issecretvalue(words) then words = 0 end
	band.after = band.left + (words > 0 and words + BAR.AFTER or 0)
	return band
end

UI.LookKind("native", {
	name = "Native",
	strength = 95,
	words = "The game's own window frame, buttons and background, as every window of the game wears them.",
	short = "The game's own windows",
	gameArt = true,   -- (the game's gryphons and bar bands stay as the game draws them)
	metal = OwnMetal,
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
	-- (Pieces on screen, chat and the meter, on a light veil as the game's own chat is: windows lay the game's rock.
	-- A hover keeps its own: the game's tooltips are near solid.)
	-- A housing, the console's deck behind the bars, is the game's solid ground as its windows are.
	alpha = function(a, h) return (h and (h.tip or h.cap)) and a or a * 0.45 end,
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
		local s = Scale(owner:GetWidth(), owner:GetHeight())
		return { N.SIDE * s, N.TOP * s, N.SIDE * s, N.FOOT * s }
	end,
	-- (A lined piece's corner cuts across what it holds by its line's CUT.)
	cut = function(h)
		return Lined(h) and (Spec(h).CUT or 0) or 0
	end,
	rims = false,
	-- (A framed window's ground is the game's: its rock inside the frame, the frame's own title band over it. Nothing
	-- of ours shows between the window's edge and the frame's line.)
	-- (Nor round the bars: their frame's metal stands in from its edge, and a fill of ours would show square past it.
	-- The rock lies inside it instead: Fit.)
	unfilled = function(h) return Framed(h) or Barred(h) end,
	lineAlpha = 0,   -- no line of ours under the head: the frame's title bar is the head
	band = Band,
	edge = { "nativeTL", "nativeTR", "nativeBL", "nativeBR", "nativeTop", "nativeBottom", "nativeLeft", "nativeRight",
		"nativeBg", "nativeBgTop", "nativeTipBg", "nativeStreaks", "nativePortraitBg", "nativePortrait", "nativeTitle" },
	bar = "classic",
	-- (Its icons wear the game's own frame and slot lit in your color; a bag slot's frame as the game ships it:
	-- Slot.GameMetal.)
	slot = "game",
	ground = "game",
	build = Build,
	dress = Dress,
	fit = Fit,
	-- Another look worn: the head's own words and icon back, the × at its own size (the header stands it again).
	undress = function(h)
		if not Mine(h) then return end
		Head(h, false)
		Line(h, false)
		local body = h.owner and h.owner.shyBody
		if body and body.shySheet then body.shySheet:SetAlpha(1) end
		local head = h.owner and h.owner.head
		local b, maxi = head and head.close, h.owner and h.owner.maxButton
		if b and b.nativeMoved then
			b:SetSize(b.nativeSize[1], b.nativeSize[2])
			if maxi and maxi.nativeSize then maxi:SetSize(maxi.nativeSize[1], maxi.nativeSize[2]) end
			b.nativeMoved = nil
		end
	end,
})
