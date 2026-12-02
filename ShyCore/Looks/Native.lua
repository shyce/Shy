-- The native look: the frame the game's windows wear (the character window, the bags, the group finder), laid on our
-- windows as the game lays it on its own: its round portrait at the top left (the window's mark in it), its title in
-- the title bar. Its pieces and their offsets are read from the game's own layout (NineSliceUtil's
-- PortraitFrameTemplate, with this client's adjustments already in it), its background, portrait and title stand as
-- PortraitFrameTexturedBaseTemplate stands them, and its buttons and × are the game's (UI.KEY_MAKES.native).
-- A window's head is the title bar, at the bar's own height: its words, tabs and buttons stand on the bar's dark, past
-- the portrait (UI.HeadBand). What the window holds starts under the portrait, as in the game's windows.
-- Nothing of it is ours, so a window of ours stands beside one of the game's as its twin. A piece on screen (chat, the
-- meter) wears the game's thin frame, as its simple panels do. A window too small for the frame wears it smaller.
local UI = Shy.UI
local max, min = math.max, math.min

-- The game's frame with the small portrait its bags wear (HeldBagLayout: the corner's ring sized for a 36 portrait); a
-- window with a maximize takes the top right corner of the minimizable layout, its socket for two.
local LAYOUT, MINIMIZABLE = "HeldBagLayout", "PortraitFrameTemplateMinimizable"
-- A piece on screen (chat, the meter): the game's thin metal frame, as its simple panels wear (SimplePanelTemplate).
local SIMPLE = "SimplePanelTemplate"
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
-- A piece on screen in the thin frame: in from its sides as our fill stands (4), and under its top metal as the
-- game's own simple panels keep their ground (SimplePanelTemplate's Bg, 6 under the top).
local SIMPLE_IN = { SIDE = 4, TOP = 6 }
-- Where the game seats a simple panel's background (SimplePanelTemplate's Bg): left, top, right, bottom in from its edges.
local SIMPLE_BG = { 0, 6, 2, 3 }
-- A housing of the action bars (the bars' own, the pet's deck, the side bars' racks: UI.Panel's `bars`) wears the
-- frame the game's own action bars wear (MainActionBar.xml's BorderArt), laid from its nine-slice pieces at their own
-- size, the rock inside it as in any housing here (the joined atlas has a black middle). In the game's own metal;
-- greyed and lit cool white in silver, as every piece here (Wear).
local BAR_PIECES = {
	TopLeftCorner = { atlas = "UI-HUD-ActionBar-Frame-NineSlice-CornerTopLeft" },
	TopRightCorner = { atlas = "UI-HUD-ActionBar-Frame-NineSlice-CornerTopRight" },
	BottomLeftCorner = { atlas = "UI-HUD-ActionBar-Frame-NineSlice-CornerBottomLeft" },
	BottomRightCorner = { atlas = "UI-HUD-ActionBar-Frame-NineSlice-CornerBottomRight" },
	TopEdge = { atlas = "_UI-HUD-ActionBar-Frame-NineSlice-EdgeTop" },
	BottomEdge = { atlas = "_UI-HUD-ActionBar-Frame-NineSlice-EdgeBottom" },
	LeftEdge = { atlas = "!UI-HUD-ActionBar-Frame-NineSlice-EdgeLeft" },
	RightEdge = { atlas = "!UI-HUD-ActionBar-Frame-NineSlice-EdgeRight" },
}
local function Barred(h) return h.bars == true and not (h.owner and h.owner.shyWindow == true) end
-- A hover of ours (h.tip) wears the game's own tooltip: its frame (TooltipDefaultLayout) round the game's tooltip
-- ground (the layout's Center, in TOOLTIP_DEFAULT_BACKGROUND_COLOR), its metal greyed and lit as the gryphons are. The
-- accent stays ours: the light in its top edge and its title's band. IN: how far in its ground starts (the Center's
-- offset into the corners); GROUND: the color while the game's can't be read.
local TIP = { LAYOUT = "TooltipDefaultLayout", CENTER = "Tooltip-NineSlice-Center", IN = 4, GROUND = { 0.09, 0.09, 0.19 } }
local function Tipped(h) return h ~= nil and h.tip == true and not (h.owner and h.owner.shyWindow == true) end
-- The bronze the bars' frame is lit in: the gryphons' warm metal, at full strength (it lights a grey piece, which
-- darkens it by its own grey).
local BAR_BRONZE = { 1.00, 0.80, 0.52 }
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
-- The game's bronze, as its frames' and its gryphons' metal reads: what our own rings and dials wear in this look
-- (the look's `metal`, UI.LookMetal), so they stand beside the game's as its own.
local BRONZE = { 0.80, 0.62, 0.38 }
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
UI.NATIVE = { BAR = BAR, TITLE = TITLE, PORTRAIT = PORTRAIT, UNDER = UNDER }

-- The game's layout piece, as it stands in this client (nil should the game not have it). A window with a maximize
-- wears the minimizable layout (its top right corner seats two buttons), as the game's own do.
local function Piece(name, h)
	local owner = h and h.owner
	local layout
	if h and Barred(h) then
		layout = BAR_PIECES
	elseif Tipped(h) then
		layout = NineSliceUtil.GetLayout(TIP.LAYOUT)
	elseif owner and owner.shyWindow ~= true then
		layout = NineSliceUtil.GetLayout(SIMPLE)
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
local function Framed(h) return h.owner ~= nil and h.owner.shyWindow == true end
-- ... and one of them made without a portrait.
local function Bare(h) return Framed(h) and h.owner.shyPortraitless == true end
-- Where the bar's words and what stands on it begin, from the window's left: past the portrait, or near the edge.
local function BarLeft(h) return Bare(h) and BARE.LEFT or BAR.LEFT end

local function Scale(w, tall)
	if not w or not tall or issecretvalue(w) or issecretvalue(tall) or w <= 0 or tall <= 0 then return 1 end
	return max(0.25, min(1, min(w, tall) / N.SMALL))
end

-- A piece of the frame as NineSlice sets one up: its atlas at its own size, tiled as the atlas says, mirrored as the
-- layout asks, unsharpened (the layout's disableSharpening). False when the game has no such piece.
local function Wear(t, def, h)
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
	-- The metal: silver greys a piece and lights it cool white. The bars' frame is the game's grey action bar art: in
	-- bronze greyed and lit the bars' bronze (BAR_BRONZE), so it stands with the gryphons; every other frame is the
	-- game's own colours in bronze.
	local silver = Silver(h)
	local color = silver and SILVER or (h and (Barred(h) or Tipped(h)) and BAR_BRONZE) or nil
	t:SetDesaturated(color ~= nil)
	if color then t:SetVertexColor(color[1], color[2], color[3]) else t:SetVertexColor(1, 1, 1) end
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
	if not Framed(h) then
		holder:SetFrameLevel(base)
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
	local owner = h.owner
	local b = owner and owner.head and owner.head.close
	if not b or b.nativePlacing then return end
	local on = Framed(h) and Shy.Theme.Look() == "native" and h.nativeInset ~= nil
	if not b.nativeSize then b.nativeSize = { b:GetWidth(), b:GetHeight() } end
	b.nativePlacing = true
	local maxi = owner.maxButton
	if maxi and not maxi.nativeSize then maxi.nativeSize = { maxi:GetWidth(), maxi:GetHeight() } end
	if on then
		local inset = h.nativeInset
		b:SetSize(CLOSE.SIZE, CLOSE.SIZE)
		b:ClearAllPoints()
		b:SetPoint("TOPRIGHT", h.nativeTo, "TOPRIGHT", CLOSE.X - inset[3], CLOSE.Y - inset[2])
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
	if icon then
		h.nativePortrait:SetVertexColor(1, 1, 1)
	elseif mark and (owner.shyPortraitTint or not owner.shyPortrait) then
		Shy.Theme.Tint(h.nativePortrait, Shy.Theme.Accent)
	else
		h.nativePortrait:SetVertexColor(1, 1, 1)
	end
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
local function Line(h, on)
	local owner = h.owner
	local line = owner and owner.shyLine
	if not line then return end
	if on then
		line.nativeHid = true
		line:Hide()
	elseif line.nativeHid then
		line.nativeHid = nil
		line:SetShown(not owner.shyHeadless)
	end
end

-- The window's own head (its words, its logotype and its icon) put away while this look titles it: the title bar's
-- words and the portrait stand for them. Given back when another look is worn.
local function Head(h, on)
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
	fox:AddMaskTexture(mask)   -- (a game icon in it is square: cut round with the ground)
	h.nativeMask = mask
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
	-- (In silver the rock and its streaks greyed with the frame, so the two metals are each one set. A flat ground is
	-- the game's panel color in either.)
	local silver = Silver(h)
	for _, t in ipairs({ h.nativeBg, h.nativeBgTop, h.nativeStreaks }) do
		local grey = silver and not (flat and t == h.nativeBg)
		t:SetDesaturated(grey)
		if grey then t:SetVertexColor(SILVER[1], SILVER[2], SILVER[3]) else t:SetVertexColor(1, 1, 1) end
	end
	h.nativePortraitBg:SetShown(framed and not Bare(h))
	h.nativePortrait:SetShown(framed and not Bare(h))
	Face(h, framed)
	Head(h, framed)
	Line(h, true)
	-- (The window's body sheet put away: the game's rock is the ground all the way down, as in its own windows.)
	local body = h.owner and h.owner.shyBody
	if body and body.shySheet then body.shySheet:SetAlpha(framed and 0 or 1) end
	if framed then Stack(h) end
end

local function Fit(h, g)
	local framed = Framed(h)
	Stack(h)
	local sheet = framed and h.owner.shyBody and h.owner.shyBody.shySheet
	if sheet then sheet:SetAlpha(0) end   -- (made after the window was dressed: put away here too)
	-- (The bars' frame's pieces are small, and a tooltip's: at their own size on any housing, as the game lays them.)
	local s = (Barred(h) or Tipped(h)) and 1 or Scale(g.w, g.tall)
	local to, inset = g.to, g.inset
	h.nativeTo, h.nativeInset = to, inset
	-- (A maximize come since it was dressed: its corner seats two buttons. Worn again.)
	local maxi = framed and h.owner.maxButton ~= nil or false
	if h.nativeMaxi ~= maxi then
		h.nativeMaxi = maxi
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
		-- (Round the bars, its right and foot laid further out: BAR_ROCK.OUT.)
		if Barred(h) then
			if c.point:find("RIGHT") then sx = sx + BAR_ROCK.OUT end
			if c.point:find("BOTTOM") then sy = sy - BAR_ROCK.OUT end
		end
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
		h.nativeTipBg:SetPoint("TOPLEFT", to, "TOPLEFT", inset[1] + TIP.IN, -inset[2] - TIP.IN)
		h.nativeTipBg:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3] - TIP.IN, inset[4] + TIP.IN)
	end
	if h.cap and not framed then
		-- (A housing: the rock inside the frame's line, all round. Round the bars, half way under their frame's edges,
		-- each side by its own corner's size, so none of it shows past the metal.)
		local l, t, r, b = BG.SIDE * s, BG.SIDE * s, BG.SIDE * s, BG.SIDE * s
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
	local fill = h.nativeIcon and 1 or PORTRAIT.FOX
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
	metal = function() return UI.NativeSilver() and SILVER or BRONZE end,
	unlit = true,     -- (the game lights none of its frames in a color)
	-- (The game's own lettering on what stands at the top of the screen: its face, names in its gold, lines in white.)
	letters = { object = "GameFontNormal", title = { 1, 0.82, 0 }, under = { 1, 1, 1 } },
	-- (Our headings and names in the game's gold, as it letters its own.)
	inks = { head = { 1, 0.82, 0 } },
	-- (The rock its windows stand on, under our plaques' words.)
	floor = function(t, to, inset)
		t:SetTexture(BG.FILE, "REPEAT", "REPEAT")
		t:SetHorizTile(true)
		t:SetVertTile(true)
		t:SetVertexColor(1, 1, 1, 1)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", to, "TOPLEFT", inset, -inset)
		t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset, inset)
	end,
	-- (Its metal is two presets, Native Bronze and Native Silver: no control of its own.)
	options = {
		{ key = "metal", label = "Metal", kind = "choice", default = "bronze", preset = true,
			desc = "The game's frames, its action bars and the minimap in bronze, as it ships them, or in silver.",
			choices = { { value = "bronze", text = "Bronze" }, { value = "silver", text = "Silver" } } },
	},
	-- (Pieces on screen, chat and the meter, on a light veil as the game's own chat is: windows lay the game's rock.
	-- A hover keeps its own: the game's tooltips are near solid.)
	-- A housing, the console's deck behind the bars, is the game's solid ground as its windows are.
	alpha = function(a, h) return (h and (h.tip or h.cap)) and a or a * 0.45 end,
	fill = function(_, _, _, a) return DARK[1], DARK[2], DARK[3], a end,
	-- (The head is the frame's own title bar: no strip of ours over it.)
	strip = function() return 0, 0, 0, 0, false end,
	toneFill = function(r, g, b) return UI.LookBlend(r, g, b, 0, 0, 0, 0.5) end,
	-- (No shadow round it, as the game's windows have none. Our fill stands inside a window's frame, 4 in; on a simple
	-- panel where the game seats that panel's background, SIMPLE_BG: its border hangs further out at the left.)
	shade = false,
	inset = function(h) return (h.owner and h.owner.shyWindow ~= true and not Barred(h) and not Tipped(h)) and SIMPLE_BG or 4 end,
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
		if Tipped(h) then return TIP.IN end
		if not Framed(h) then return { SIMPLE_IN.SIDE, SIMPLE_IN.TOP, SIMPLE_IN.SIDE, SIMPLE_IN.SIDE } end
		local s = Scale(owner:GetWidth(), owner:GetHeight())
		return { N.SIDE * s, N.TOP * s, N.SIDE * s, N.FOOT * s }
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
	-- (Its icons wear the game's own frame and slot, in its metal: bronze as the game ships them, or silver.)
	slot = "game",
	ground = "game",
	build = Build,
	dress = Dress,
	fit = Fit,
	-- Another look worn: the head's own words and icon back, the × at its own size (the header stands it again).
	undress = function(h)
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
