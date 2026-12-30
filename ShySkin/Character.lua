-- The character window (CharacterFrame and its six pages) and the gear set icon picker.
-- Blizzard's frames aren't moved, and only the side tabs are resized.
-- "Ground" is the first page's background. It's drawn on CharacterFrame, so the window's edge stays on top of it.
-- A "game look" keeps the game's art (own.game). What it changes in this window is in its DOLL table.

local ADDON, ns = ...
local UI = Shy.UI
local Skin = Shy.Skin
local Theme = Shy.Theme
local C = Skin.colors
local WIN = ns.WINDOW

local CHECK = Shy.MEDIA .. "GlyphCheck"
local ICON = UI.ICON_TRIM
local FACE = UI.FACE_TRIM
local DIM = UI.TAB_DIM
local WHITE = { 1, 1, 1 }
local WELL_SLICE = 12                     -- the same slice margin kit:Tile uses for Skin.WELL

local TAB = ns.SIDE_TAB
local TAB_ICON = TAB.slot

local GROUND = "Interface\\AddOns\\ShySkin\\Media\\Ground"
local PANE = { x = 3, w = 395 }   -- the ground's left edge and width in the left pane
-- A race's painting is four files, 256 and 64 wide by 256 and 128 tall. Only 318 by 332 of it is painted.
local ART = { w = 318, h = 332, trim = 3, cut = 256, right = 64, low = 128 }
-- A tint for each painting that brings its average brightness down to 0.33.
local HOME = { Human = 0.70, Orc = 1.00, Dwarf = 0.71, NightElf = 1.00, Scourge = 1.00, Tauren = 0.96, Gnome = 1.00, Troll = 0.94 }
local HOME_TINT = 0.85
-- Round glows: x, y, half width, half height, alpha.
local BEHIND = { 197, 208, 315, 449, 0.10 }   -- behind the model
local SHADOW = { 197, 392, 246, 35, 0.50 }    -- under its feet
local POOL = { 197, 398, 352, 45, 0.20 }      -- the accent color on the floor
-- Two layers of drifting haze. Each: tile width, seconds to move one tile (negative goes the other way), first tex
-- coord, alpha.
local HAZE = { top = 242, h = 190, { 420, 90, 0, 0.17 }, { 640, -140, 0.3125, 0.12 } }
local SHED = { h = 48, alpha = 0.085 }       -- the light under the header
-- A few texels of the painting's sky, stretched over the top of the stats: left, right, top, texels down per unit.
-- Then two linear fades that look like one eased fade together: height, alpha.
local SKY = { 149, 169, 66, 3 / 130, { 190, 0.09 }, { 70, 0.07 } }
local CREST = { layers = 2, inset = { -6, 100, -6, -6 } }   -- the class crest. inset is its mask's: left, top, right, bottom

local BAR_H = 13
-- Blizzard picks a bar's color by atlas (ColoredProgressBarMixin:SetFillTextureByColorType). These are their colors.
local BAR_ART = {
	["common-stat-bar-red"] = { 0.80, 0.22, 0.17 },
	["common-stat-bar-green"] = { 0.25, 0.69, 0.29 },
	["common-stat-bar-blue"] = { 0.24, 0.50, 0.92 },
}

local RACE = { "BackgroundTopLeft", "BackgroundTopRight", "BackgroundBotLeft", "BackgroundBotRight" }
local MODEL_BUTTONS = { "zoomInButton", "zoomOutButton", "rotateLeftButton", "rotateRightButton", "resetButton" }
local PAGES = { "ReputationFrame", "SkillsFrame", "TokenFrame", "StatisticsFrame" }

local M   -- the module

local weak = { __mode = "k" }
local tiles = setmetatable({}, weak)    -- gear slot -> its tile (kit:Tile)
local art = setmetatable({}, weak)      -- tab -> our textures on it
local rows = setmetatable({}, weak)     -- list entry -> its "selected" and "at war" marks
local bars = setmetatable({}, weak)     -- progress bar -> our fill
local inks = setmetatable({}, weak)     -- a gear set's name -> the color we gave it
local folds = setmetatable({}, weak)    -- Blizzard's plus or minus texture -> our glyph
local hooked = setmetatable({}, weak)
local drift = setmetatable({}, weak)    -- haze layer -> { from, span, seconds, gone }
local clock                             -- scrolls the haze while the first page shows
local sizes = {}                        -- side tab -> Blizzard's size
local own = {}                          -- face, caret (a kit:Key), spine, game (the game look's key), sideGame
local sky = {}                          -- the first page's regions that show only while the stats pane is open
local ground = {}                       -- its other regions

local function Once(key)
	if hooked[key] then return false end
	hooked[key] = true
	return true
end

-- Helpers

-- Blizzard's unnamed textures can only be found by atlas. Ours never have one here.
local function EachAtlas(frame, atlas, fn)
	for _, region in ipairs({ frame:GetRegions() }) do
		if region:IsObjectType("Texture") and region:GetAtlas() == atlas then fn(region) end
	end
end

-- Finds one texture for each frame and remembers it, because kit:Art takes its atlas away.
local found = setmetatable({}, weak)
local function ByAtlas(frame, atlas)
	if not found[frame] then
		EachAtlas(frame, atlas, function(region) found[frame] = found[frame] or region end)
	end
	return found[frame]
end

local function HideAtlas(kit, frame, atlas)
	EachAtlas(frame, atlas, function(region) kit:Hide(region) end)
end

-- Setting a font object also sets its color, so the text's color (or `color`) is set again after it.
local function Font(kit, text, object, color)
	if not text then return end
	local r, g, b, a = text:GetTextColor()
	kit:Text(text, color or { r, g, b })
	kit:FontObject(text, object)
	if color then r, g, b = color[1], color[2], color[3] end
	text:SetTextColor(r, g, b, a)
end

local function Figure(kit, text, size, color)
	if not text then return end
	kit:Font(text, Shy.FONT_ROUNDED, size)
	if color then kit:Text(text, color) end
end

local function Faded(color, alpha)
	return { color[1], color[2], color[3], alpha }
end

local function Accent(alpha)
	local r, g, b = Theme.Accent()
	return { r, g, b, alpha }
end

-- A texture of ours that covers the whole frame.
local function Sheet(kit, owner, key, layer, sublevel)
	return ns.Own(kit, owner, key, function(o)
		local t = o:CreateTexture(nil, layer, nil, sublevel or 0)
		t:SetAllPoints(o)
		return t
	end)
end

-- A gradient fading out to the right.
local function Wash(texture, color, alpha)
	texture:SetColorTexture(1, 1, 1, 1)
	texture:SetGradient("HORIZONTAL", CreateColor(color[1], color[2], color[3], alpha), CreateColor(color[1], color[2], color[3], 0))
end

-- A short line on each side of a section's name.
local function Flanks(kit, row)
	local c = UI.colors.border
	local clear, solid = CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], 1)
	local left = ns.Own(kit, row, "flankLeft", function(o)
		local t = o:CreateTexture(nil, "ARTWORK")
		t:SetSize(52, 1)
		t:SetPoint("LEFT", o, "LEFT", 2, 0)
		return t
	end)
	left:SetColorTexture(1, 1, 1, 1)
	left:SetGradient("HORIZONTAL", clear, solid)
	local right = ns.Own(kit, row, "flankRight", function(o)
		local t = o:CreateTexture(nil, "ARTWORK")
		t:SetSize(52, 1)
		t:SetPoint("RIGHT", o, "RIGHT", -2, 0)
		return t
	end)
	right:SetColorTexture(1, 1, 1, 1)
	right:SetGradient("HORIZONTAL", solid, clear)
end

-- Bars

local function InkBar(bar)
	local fill = bars[bar]
	if not fill then return end
	local base = BAR_ART[bar.Fill:GetAtlas()] or WHITE
	local r, g, b = bar.Fill:GetVertexColor()
	fill:SetVertexColor(base[1] * r, base[2] * g, base[3] * b)
end

local function FollowBar(self)
	if M.on then InkBar(self) end
end

local function ProgressBar(kit, bar)
	if not bar then return end
	HideAtlas(kit, bar, "common-stat-bar-BG")
	kit:Hide(bar.Fill)
	local rim = ns.Own(kit, bar, "rim", function(o)
		local t = o:CreateTexture(nil, "BACKGROUND", nil, 0)
		t:SetPoint("TOPLEFT", o, "LEFT", -1, BAR_H / 2 + 1)
		t:SetPoint("BOTTOMRIGHT", o, "RIGHT", 1, -BAR_H / 2 - 1)
		return t
	end)
	rim:SetColorTexture(0, 0, 0, 1)
	local track = ns.Own(kit, bar, "track", function(o)
		local t = o:CreateTexture(nil, "BACKGROUND", nil, 1)
		t:SetPoint("TOPLEFT", o, "LEFT", 0, BAR_H / 2)
		t:SetPoint("BOTTOMRIGHT", o, "RIGHT", 0, -BAR_H / 2)
		Skin.Hatch(t)
		return t
	end)
	track:SetVertexColor(C.well[1], C.well[2], C.well[3])
	-- It isn't a StatusBar: Blizzard sets the width of `Fill`, so our fill ends where that does.
	bars[bar] = ns.Own(kit, bar, "fill", function(o)
		local t = o:CreateTexture(nil, "BORDER", nil, 1)
		t:SetPoint("TOPLEFT", o, "LEFT", 0, BAR_H / 2)
		t:SetPoint("BOTTOMRIGHT", o.Fill, "RIGHT", 0, -BAR_H / 2)
		Skin.Hatch(t)
		return t
	end)
	kit:Font(bar.Text, Shy.FONT_ROUNDED, 10, "OUTLINE")
	if Once(bar) then
		hooksecurefunc(bar, "SetFillTextureByColorType", FollowBar)
		if bar.UpdateBarColor then hooksecurefunc(bar, "UpdateBarColor", FollowBar) end
	end
	InkBar(bar)
end

-- The window

-- The title in the color the game sets for the open page.
local function GameTitle()
	local info = characterFrameDisplayInfo[CharacterFrame.activeSubframe] or characterFrameDisplayInfo.Default
	CharacterFrame.TitleContainer.TitleText:SetTextColor(info.titleColor:GetRGBA())
end

local function InkTitle()
	if own.game then return end
	CharacterFrame.TitleContainer.TitleText:SetTextColor(C.text[1], C.text[2], C.text[3])
end

-- The game look's DOLL table. nil in one of our looks, and in a game look without one.
local function Doll()
	local F = own.game and UI.GameFrameOf and UI.GameFrameOf(own.game)
	return F and F.DOLL or nil
end

local function ShowFace()
	if not own.face then return end
	SetPortraitTexture(own.face, "player")
	own.face:SetTexCoord(unpack(FACE))
end

local function PaintWindow(kit)
	local frame = CharacterFrame
	-- `picture` is for game looks: your class icon goes in the portrait ring.
	local _, class = UnitClass("player")
	local set = ns.Window(kit, frame, { portrait = "own", game = true, picture = "Interface\\Icons\\ClassIcon_" .. class })
	own.game = set.native and set.gameLook or nil
	if set.native then return GameTitle() end
	local holder = frame.PortraitContainer
	-- Your portrait goes where other windows have their icon. iconX and iconY depend on the look.
	local rim = ns.Own(kit, holder, "faceRim", function(o)
		local t = o:CreateTexture(nil, "OVERLAY", nil, 0)
		t:SetSize(WIN.icon + 2, WIN.icon + 2)
		return t
	end)
	rim:ClearAllPoints()
	rim:SetPoint("TOPLEFT", frame, "TOPLEFT", set.iconX - 1, set.iconY + 1)
	rim:SetColorTexture(0, 0, 0, 1)
	own.face = ns.Own(kit, holder, "face", function(o)
		local t = o:CreateTexture(nil, "OVERLAY", nil, 1)
		t:SetSize(WIN.icon, WIN.icon)
		return t
	end)
	own.face:ClearAllPoints()
	own.face:SetPoint("TOPLEFT", frame, "TOPLEFT", set.iconX, set.iconY)
	ShowFace()
end

-- The first page: the ground, the model, the panes, the pane button

local function PaneHeight()
	return CHARACTER_FRAME_HEIGHT - WIN.head - PANE.x
end

-- x and y are from the ground's top left. LeftPaneHost starts 20 below the window's top.
local function InPane(t, x, y, w, h)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", CharacterFrame.LeftPaneHost, "TOPLEFT", PANE.x + x, -(WIN.head - 20) - y)
	t:SetSize(w, h)
end

-- A texture on CharacterFrame, under the window's edge. Use sublevel -1 or higher: the look's background art is
-- on -5 to -2.
local function Layer(kit, key, sublevel, blend)
	return ns.Own(kit, CharacterFrame, key, function(o)
		local t = o:CreateTexture(nil, "BACKGROUND", nil, sublevel)
		if blend then t:SetBlendMode(blend) end
		return t
	end)
end

-- Draws one of the round glows above, cropped to the pane.
local function Round(t, spec, h)
	local x, y, hw, hh, alpha = unpack(spec)
	local left, right = math.max(0, x - hw), math.min(PANE.w, x + hw)
	local top, bottom = math.max(0, y - hh), math.min(h, y + hh)
	t:SetTexture(Shy.Brand.GLOW)
	t:SetTexCoord((left - x + hw) / (2 * hw), (right - x + hw) / (2 * hw), (top - y + hh) / (2 * hh), (bottom - y + hh) / (2 * hh))
	t:SetAlpha(alpha)
	InPane(t, left, top, right - left, bottom - top)
	return t
end

-- Draws part of a race's painting, one texture for each of its four files. All coordinates are texels.
-- each(t, x0, y0, x1, y1) must place the texture that shows those texels.
local function Cut(kit, key, sublevel, path, left, top, right, bottom, each)
	for i = 1, 4 do
		local wide, low = i % 2 == 0, i > 2
		local x0, x1 = wide and ART.cut or left, wide and right or ART.cut
		local y0, y1 = low and ART.cut or top, low and bottom or ART.cut
		local fx, fy = wide and ART.cut or 0, low and ART.cut or 0   -- where the file starts in the painting
		local fw, fh = wide and ART.right or ART.cut, low and ART.low or ART.cut
		local t = Layer(kit, key .. i, sublevel)
		t:SetTexture(path .. i)
		t:SetTexCoord((x0 - fx) / fw, (x1 - fx) / fw, (y0 - fy) / fh, (y1 - fy) / fh)
		each(t, x0, y0, x1, y1)
		ground[#ground + 1] = t
	end
end

-- Your race's painting, cropped to fill the pane. Returns the path of its files, or nil without one.
local function Painting(kit, h)
	local _, race = UnitRace("player")
	if issecretvalue(race) or race == nil then return end
	local path = DressUpTexturePath(race)
	local tint = HOME[race] or HOME_TINT
	local scale = h / (ART.h - 2 * ART.trim)   -- units a texel
	local keep = PANE.w / scale                -- texels across
	local left, top = (ART.w - keep) / 2, ART.trim
	Cut(kit, "home", -1, path, left, top, left + keep, ART.h - ART.trim, function(t, x0, y0, x1, y1)
		t:SetVertexColor(tint, tint, tint)
		InPane(t, (x0 - left) * scale, (y0 - top) * scale, (x1 - x0) * scale, (y1 - y0) * scale)
	end)
	return path
end

-- Below the "burn" texture, so it fades out at the edges with the painting.
local function Haze(kit)
	local light = Theme.light
	for i, spec in ipairs(HAZE) do
		local t = ns.Own(kit, CharacterFrame, "haze" .. i, function(o)
			local t = o:CreateTexture(nil, "BACKGROUND", nil, 0)
			t:SetTexture(GROUND .. "Haze", "REPEAT", "CLAMP")
			t:SetBlendMode("ADD")
			drift[t] = { gone = 0 }
			return t
		end)
		local width, seconds, from, alpha = unpack(spec)
		local d = drift[t]
		d.from, d.span, d.seconds = from, PANE.w / width, seconds
		t:SetTexCoord(from + d.gone, from + d.gone + d.span, 0, 1)
		t:SetVertexColor(light[1], light[2], light[3])
		t:SetAlpha(alpha)
		InPane(t, 0, HAZE.top, PANE.w, HAZE.h)
		ground[#ground + 1] = t
	end
end

local function Ground(kit)
	local h = PaneHeight()
	local path = Painting(kit, h)
	Haze(kit)
	local burn = Layer(kit, "burn", 1)
	burn:SetTexture(GROUND .. "Burn")
	burn:SetVertexColor(C.panel[1], C.panel[2], C.panel[3])
	InPane(burn, 0, 0, PANE.w, h)
	local light, r, g, b = Theme.light, Theme.Accent()
	local behind = Round(Layer(kit, "behind", 3, "ADD"), BEHIND, h)
	behind:SetVertexColor(light[1], light[2], light[3])
	local shadow = Round(Layer(kit, "shadow", 4), SHADOW, h)
	shadow:SetVertexColor(0, 0, 0)
	local pool = Round(Layer(kit, "pool", 5, "ADD"), POOL, h)
	pool:SetVertexColor(r, g, b)
	for _, t in ipairs({ burn, behind, shadow, pool }) do ground[#ground + 1] = t end
	if not path then return end
	-- Light from the painting's sky over the stats. So few texels stretched this far look blurred.
	for i = 5, #SKY do
		local fall, alpha = SKY[i][1], SKY[i][2]
		local t = Layer(kit, "sky" .. i, 2, "ADD")
		t:SetTexture(path .. 1)
		t:SetTexCoord(SKY[1] / ART.cut, SKY[2] / ART.cut, SKY[3] / ART.cut, (SKY[3] + SKY[4] * fall) / ART.cut)
		t:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, alpha))
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", CharacterFrame.LeftPaneHost, "TOPRIGHT", 1, -(WIN.head - 20))
		t:SetSize(CHARACTER_FRAME_WIDTH - CHARACTER_FRAME_COLLAPSED_WIDTH - 4, fall)
		sky[#sky + 1] = t
	end
end

local function Drift(_, elapsed)
	for t, d in pairs(drift) do
		if t:IsShown() then
			d.gone = (d.gone + elapsed / d.seconds) % 1
			local u = d.from + d.gone
			t:SetTexCoord(u, u + d.span, 0, 1)
		end
	end
end

-- The first page in a game look with a DOLL table: GAME's functions draw it.
-- HERE has this client's layout, from CharacterFrame.xml and PaperDollFrame.xml:
--   pane       how far the panes start below the window's top
--   strip      the bottom of the strip behind your level
--   slotLeft, slotRight   from the pane's sides to the gear columns
--   weapons    from the pane's bottom to the top of the weapon slots
--   tabsFoot   the bottom of the small tabs over the stats
--   stats      the stats pane's width
--   room       the gap between two slots
--   last       the slots with no slot right after them
local HERE = { pane = 20, strip = 36, slotLeft = 24, slotRight = 20, slot = 37, weapons = 67, tabsFoot = 47, stats = 233,
	room = { down = 6, across = 6 },
	last = { CharacterWristSlot = true, CharacterTrinket1Slot = true, CharacterRangedSlot = true, CharacterAmmoSlot = true } }
-- The plate is on sublevel -1 because the tab's icon is on BACKGROUND too.
local GAME = { CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" },
	TAB_PARTS = { { "plate", "BACKGROUND", -1 }, { "cover", "OVERLAY", 0 }, { "light", "HIGHLIGHT", 0 } } }

-- Coordinates are from host's top left, and y goes down.
function GAME.Place(t, host, x0, y0, x1, y1)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", host, "TOPLEFT", x0, -y0)
	t:SetPoint("BOTTOMRIGHT", host, "TOPLEFT", x1, -y1)
end

-- Makes an inset's nine textures and adds them to `list` (ground or sky).
function GAME.Inset(kit, key, list)
	local parts = {}
	for i = 1, 9 do
		parts[i] = Layer(kit, key .. i, i == 1 and -1 or 2)
		list[#list + 1] = parts[i]
	end
	return parts
end

-- With the stats pane closed, the left inset stops at the window's edge art.
function GAME.Insets()
	local lay = GAME.lay
	if not lay then return end
	local frame, I = CharacterFrame, lay.inset
	local tall = CHARACTER_FRAME_HEIGHT - HERE.pane
	local right = CHARACTER_FRAME_COLLAPSED_WIDTH - (frame:IsRightPaneCollapsed() and lay.edge or I.GAP)
	UI.GameInsetLay(lay.left, frame.LeftPaneHost, I.IN, HERE.strip, right, tall - I.IN)
	UI.GameInsetLay(lay.right, frame.RightPaneHost, 0, HERE.tabsFoot - 1, HERE.stats - I.IN, tall - I.IN)
end

-- Your race's painting behind the model, gray and darkened.
function GAME.Picture(kit, model, host, x0, y0, x1, y1)
	local _, race = UnitRace("player")
	if issecretvalue(race) or race == nil then return end
	local scale = (x1 - x0) / model.W   -- units a texel
	local left, top = model.X, model.Y
	local bottom = top + math.min(model.H, (y1 - y0) / scale)
	Cut(kit, "gameHome", 0, DressUpTexturePath(race), left, top, left + model.W, bottom, function(t, tx0, ty0, tx1, ty1)
		t:SetDesaturated(true)
		GAME.Place(t, host, x0 + (tx0 - left) * scale, y0 + (ty0 - top) * scale, x0 + (tx1 - left) * scale, y0 + (ty1 - top) * scale)
	end)
	local dark = Layer(kit, "gameDark", 1)
	dark:SetColorTexture(0, 0, 0, model.DARK[race:upper()] or model.DARK.other)
	GAME.Place(dark, host, x0, y0, x1, y0 + (bottom - top) * scale)
	ground[#ground + 1] = dark
end

-- The border around that painting. It's on the model scene, so it draws over the model.
function GAME.Border(kit, doll, host, x0, y0, x1, y1)
	local B, scene = doll.MODEL.BORDER, CharacterModelScene
	local function Piece(key)
		local t = ns.Own(kit, scene, "border" .. key, function(o) return o:CreateTexture(nil, "OVERLAY") end)
		t:ClearAllPoints()
		return t
	end
	local at = {}
	for _, corner in ipairs(GAME.CORNERS) do
		local t = Piece(corner)
		t:SetTexture(doll.PARTS)
		t:SetTexCoord(unpack(B[corner]))
		t:SetSize(B.SIZE, B.SIZE)
		t:SetPoint(corner, host, "TOPLEFT", corner:find("LEFT") and x0 or x1, corner:find("TOP") and -y0 or -y1)
		at[corner] = t
	end
	local top, bottom, left, right = Piece("Top"), Piece("Bottom"), Piece("Left"), Piece("Right")
	for t, cut in pairs({ [top] = B.TOP, [bottom] = B.BOTTOM }) do
		t:SetTexture(B.ACROSS, "REPEAT", "CLAMP")
		t:SetHorizTile(true)
		t:SetTexCoord(0, 1, cut[1], cut[2])
		t:SetHeight(B.THICK)
	end
	for t, cut in pairs({ [left] = B.LEFT, [right] = B.RIGHT }) do
		t:SetTexture(B.DOWN, "CLAMP", "REPEAT")
		t:SetVertTile(true)
		t:SetTexCoord(cut[1], cut[2], 0, 1)
		t:SetWidth(B.THICK)
	end
	top:SetPoint("TOPLEFT", at.TOPLEFT, "TOPRIGHT", 0, B.OUT)
	top:SetPoint("TOPRIGHT", at.TOPRIGHT, "TOPLEFT", 0, B.OUT)
	bottom:SetPoint("BOTTOMLEFT", at.BOTTOMLEFT, "BOTTOMRIGHT", 0, -B.OUT)
	bottom:SetPoint("BOTTOMRIGHT", at.BOTTOMRIGHT, "BOTTOMLEFT", 0, -B.OUT)
	left:SetPoint("TOPLEFT", at.TOPLEFT, "BOTTOMLEFT", -B.OUT, 0)
	left:SetPoint("BOTTOMLEFT", at.BOTTOMLEFT, "TOPLEFT", -B.OUT, 0)
	right:SetPoint("TOPRIGHT", at.TOPRIGHT, "BOTTOMRIGHT", B.OUT, 0)
	right:SetPoint("BOTTOMRIGHT", at.BOTTOMRIGHT, "TOPRIGHT", B.OUT, 0)
	at.Top, at.Bottom, at.Left, at.Right = top, bottom, left, right
	for _, t in pairs(at) do UI.GameTint(t, 1, own.game) end
end

function GAME.Ground(kit, doll, home)
	local model, host = doll.MODEL, CharacterFrame.LeftPaneHost
	-- BG.RIGHT is how far in from the right the window's edge art reaches.
	local F = UI.GameFrameOf(own.game)
	GAME.lay = { inset = doll.INSET, edge = F.BG and F.BG.RIGHT or doll.INSET.IN,
		left = GAME.Inset(kit, "insetLeft", ground), right = GAME.Inset(kit, "insetRight", sky) }
	GAME.Insets()
	local x0 = HERE.slotLeft + HERE.slot + model.SLOTS
	local x1 = CHARACTER_FRAME_COLLAPSED_WIDTH - HERE.slotRight - HERE.slot - model.SLOTS
	local y0 = HERE.strip + model.TOP
	local y1 = CHARACTER_FRAME_HEIGHT - HERE.pane - HERE.weapons - model.FOOT
	if home then GAME.Picture(kit, model, host, x0 + model.IN, y0 + model.IN, x1 - model.IN, y1 - model.IN) end
	GAME.Border(kit, doll, host, x0, y0, x1, y1)
end

-- Your class's picture behind the stats, as wide as the inset.
function GAME.Class(kit, doll)
	local _, class = UnitClass("player")
	local piece = UI.GamePiece(doll.STATS.class:format(class:lower()), own.game)
	if not piece then return end
	local t = ns.Own(kit, CharacterStatsPaneScrollBox, "classArt", function(o) return o:CreateTexture(nil, "BACKGROUND") end)
	local I = doll.INSET
	local wide = HERE.stats - I.IN - 2 * I.CONTENT
	t:SetTexture(piece.file)
	t:SetTexCoord(unpack(piece.coords))
	t:SetSize(wide, wide * piece.height / piece.width)
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", CharacterFrame.RightPaneHost, "TOPLEFT", I.CONTENT, -(HERE.tabsFoot - 1) - I.CONTENT)
end

-- These are on CharacterFrame, so they have to be hidden by hand when another page opens.
local function ShowGround()
	local page = M.on and PaperDollFrame:IsShown()
	if page and own.game then GAME.Insets() end
	for _, t in ipairs(ground) do t:SetShown(page) end
	local open = page and not CharacterFrame:IsRightPaneCollapsed()
	for _, t in ipairs(sky) do t:SetShown(open) end
end

-- A faint light under the header, on every page.
local function Shed(kit)
	local t = ns.Own(kit, CharacterFrame, "shed", function(o)
		local t = o:CreateTexture(nil, "BACKGROUND", nil, 2)
		t:SetPoint("TOPLEFT", o, "TOPLEFT", PANE.x, -WIN.head)
		t:SetPoint("TOPRIGHT", o, "TOPRIGHT", -PANE.x, -WIN.head)
		t:SetHeight(SHED.h)
		t:SetBlendMode("ADD")
		return t
	end)
	local r, g, b = Theme.Accent()
	t:SetColorTexture(1, 1, 1, 1)
	t:SetGradient("VERTICAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, SHED.alpha))
end

-- Blizzard's class crest behind the stats, in the accent color with soft edges.
local function Crest(kit)
	local pane = CharacterStatsPaneScrollBox
	local atlas = pane.ClassBackground:GetAtlas()
	if not atlas then return end
	local mask = ns.Own(kit, pane, "crestMask", function(o)
		local m = o:CreateMaskTexture()
		m:SetTexture(GROUND .. "Feather", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		return m
	end)
	local r, g, b = Theme.Ramp(1)
	local first
	for i = 1, CREST.layers do   -- stacked, because one ADD layer is too faint
		local t = ns.Own(kit, pane, "crest" .. i, function(o)
			local t = o:CreateTexture(nil, "BACKGROUND", nil, i)
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 5)   -- same place as Blizzard's
			t:SetBlendMode("ADD")
			t:AddMaskTexture(mask)
			return t
		end)
		t:SetAtlas(atlas, true)
		t:SetDesaturated(true)
		t:SetVertexColor(r, g, b)
		first = first or t
	end
	local inset = CREST.inset
	mask:ClearAllPoints()
	mask:SetPoint("TOPLEFT", first, "TOPLEFT", inset[1], -inset[2])
	mask:SetPoint("BOTTOMRIGHT", first, "BOTTOMRIGHT", -inset[3], inset[4])
end

local function PointToggle()
	if own.caret then own.caret:Turn(CharacterFrame:IsRightPaneCollapsed() and math.pi / 2 or -math.pi / 2) end
end

local function PaintDoll(m, kit)
	local frame = CharacterFrame
	local left, right = frame.LeftPaneHost, frame.RightPaneHost
	HideAtlas(kit, left, "UI-Character-Info-General-BG")
	HideAtlas(kit, right, "UI-Character-Info-Stat-BG")
	kit:Hide(right.StoneBg)
	for _, child in ipairs({ right:GetChildren() }) do HideAtlas(kit, child, "common-framedivider") end
	-- With a MODEL, insets separate the panes and no line is needed.
	local doll = Doll()
	local game = doll and doll.MODEL
	if not game then
		local divider = ns.Hairline(kit, right, "divider")
		divider:ClearAllPoints()
		divider:SetPoint("TOPLEFT", right, "TOPLEFT", 0, -(WIN.head - 20))
		divider:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 0, 2)
		divider:SetWidth(1)
	end

	local strip = PaperDollFrame.TopBackgroundStripHost
	kit:Hide(strip.TopBackgroundStrip)
	kit:Hide(strip.TopBackgroundStripBottomEdge)

	-- Blizzard's race painting is gray and stretched unevenly, so we hide it and draw another.
	local scene = CharacterModelScene
	for _, key in ipairs(RACE) do kit:Fade(scene[key], 0) end
	kit:Hide(scene.BackgroundOverlay)
	wipe(ground)
	wipe(sky)
	GAME.lay = nil
	if game then
		GAME.Ground(kit, doll, m.opt.home)
	elseif m.opt.home then
		Ground(kit)
	else
		local well = ns.Own(kit, scene, "well", function(o)
			local t = o:CreateTexture(nil, "BACKGROUND", nil, -8)
			t:SetTexture(Skin.WELL)
			t:SetTextureSliceMargins(WELL_SLICE, WELL_SLICE, WELL_SLICE, WELL_SLICE)
			t:SetPoint("TOPLEFT", left, "TOPLEFT", 5, -(WIN.head + 2 - 20))
			t:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -3, 5)
			return t
		end)
		well:SetVertexColor(C.well[1], C.well[2], C.well[3])
	end
	-- A game look can give these buttons different art.
	local controls = doll and doll.CONTROLS
	local up = controls and UI.GamePiece(controls.up, own.game)
	local down = controls and UI.GamePiece(controls.down, own.game)
	local metal = UI.NativeMetal()
	for _, key in ipairs(MODEL_BUTTONS) do
		local button = scene.ControlFrame[key]
		local normal, pushed = button:GetNormalTexture(), button:GetPushedTexture()
		if up and down then
			kit:Fade(normal, 1)
			kit:Fade(pushed, 1)
			kit:Art(normal, up.file, { coords = up.coords })
			kit:Art(pushed, down.file, { coords = down.coords })
			if metal then
				kit:Tint(normal, metal)
				kit:Tint(pushed, metal)
			end
			kit:Tint(button.Icon, WHITE, true)
		else
			kit:Hide(normal)
			kit:Hide(pushed)
			kit:Key(button, { inset = { 5, 5, 5, 5 } })
			kit:Tint(button.Icon, C.glyph)
		end
	end

	-- LEVEL is the name of a font object.
	local level = doll and doll.LEVEL and _G[doll.LEVEL]
	local ink = level and { level:GetTextColor() } or C.text
	Font(kit, CharacterLevelText, level or UI.TextFont(UI.TYPE.body), ink)
	Font(kit, PetCharacterLevelText, level or UI.TextFont(UI.TYPE.body), ink)
	ProgressBar(kit, PetPaperDollFrameExpBar)

	local toggle = frame.RightPaneToggleButton
	kit:Hide(toggle:GetNormalTexture())     -- stays hidden: Blizzard changes the file but not the alpha
	kit:Hide(toggle:GetPushedTexture())
	kit:Hide(toggle:GetHighlightTexture())
	own.caret = kit:Key(toggle, { inset = { 4, 4, 4, 4 }, icon = Skin.GLYPH.caret })
	PointToggle()
end

-- Gear

local AMMO_ARROW = { air = 2 }   -- the gap between the arrow and the slot on each side
local AMMO_COUNT = { least = 3, most = 4 }   -- how many digits the count is sized for. The game never shows over four

local function Slots()
	local list = {}
	for _, slot in ipairs(PaperDollItemsFrame.EquipmentSlots) do list[#list + 1] = slot end
	for _, slot in ipairs(PaperDollItemsFrame.WeaponSlots) do list[#list + 1] = slot end
	list[#list + 1] = CharacterAmmoSlot
	return list
end

local function SlotEmpty(slot)
	local picture = GetInventoryItemTexture("player", slot:GetID())
	return not issecretvalue(picture) and picture == nil
end

local function ShowSlot(slot)
	local tile = tiles[slot]
	if not (tile and M.on) then return end
	local empty = SlotEmpty(slot)
	local doll = Doll()
	local dim = empty and not (doll and doll.SEATS)
	M.kit:Fade(slot.icon, dim and 0.35 or 1)
	-- Leave a filled slot's icon alone: Blizzard grays it while the slot is locked.
	if dim then
		slot.icon:SetDesaturated(true)
	elseif empty then
		slot.icon:SetDesaturated(false)
	end
	tile:Empty(empty)
	M.kit:Hide(slot.IconBorder)
	tile:Quality(not empty and GetInventoryItemQuality("player", slot:GetID()) or nil)
end

-- The ammo slot is smaller than the others, and Blizzard's count font is too big for it. This sizes the count to fit
-- its digits inside the slot.
local function AmmoDigits()
	local said = CharacterAmmoSlot.Count:GetText()
	if type(said) ~= "string" or issecretvalue(said) then return AMMO_COUNT.least end
	return math.max(AMMO_COUNT.least, math.min(AMMO_COUNT.most, #said))
end

local function AmmoCount(kit)
	local ammo, Slot = CharacterAmmoSlot, Shy.Slot
	local digits, wide = AmmoDigits(), ammo:GetWidth()
	M.ammoDigits = digits
	local face = Slot.Face(wide) + 1 / (Shy.Per(ammo) or 1)
	local size = Slot.NumberSize(wide - 2 * Slot.Face(wide), ("9"):rep(digits), Slot.CountSize(wide))
	local side, x, y = Slot.NumberSeat("BOTTOMRIGHT", face, size)
	kit:Font(ammo.Count, Shy.FONT_NUMBER, size, "OUTLINE")
	kit:Place(ammo.Count, nil, nil, { side, ammo, "BOTTOMRIGHT", x, y })
end

local function FollowAmmoCount()
	if M and M.on and M.kit and AmmoDigits() ~= M.ammoDigits then AmmoCount(M.kit) end
end

-- The stone frame ("seat") a game look puts behind a gear slot. The art is made for slots closer together than they are
-- here, so it's drawn in three parts and the middle one is stretched: spec.run is the texel to stretch, and which way.
function GAME.Seat(kit, slot, doll)
	local S = doll.SEATS
	local side = slot.IsLeftSide
	local spec = (side == true and S.left) or (side == false and S.right) or S.foot
	local wide = slot:GetWidth()
	local k = (type(wide) == "number" and not issecretvalue(wide) and wide > 0) and wide / S.SLOT or 1
	local run, c = spec.run, spec[6]
	local down = not run or run[1] == "down"
	local long = down and spec[2] or spec[1]
	local more = run and not HERE.last[slot:GetName()] and (HERE.room[run[1]] - S.ROOM[run[1]]) * S.SHARE or 0
	-- Each part: first texel, last texel, and its length on screen.
	local cuts = more > 0 and { { 0, run[2], run[2] }, { run[2] + 0.5, run[2] + 0.5, more }, { run[2], long, long - run[2] } }
		or { { 0, long, long } }
	local off = 0
	for i, cut in ipairs(cuts) do
		local t = ns.Own(kit, slot, "seat" .. i, function(o) return o:CreateTexture(nil, "BACKGROUND", nil, -1) end)
		local from, to = cut[1] / long, cut[2] / long
		t:SetTexture(doll.PARTS)
		t:ClearAllPoints()
		if down then
			t:SetTexCoord(c[1], c[2], c[3] + (c[4] - c[3]) * from, c[3] + (c[4] - c[3]) * to)
			t:SetSize(spec[1] * k, cut[3] * k)
			t:SetPoint(spec[3], slot, spec[3], spec[4] * k, (spec[5] - off) * k)
		else
			t:SetTexCoord(c[1] + (c[2] - c[1]) * from, c[1] + (c[2] - c[1]) * to, c[3], c[4])
			t:SetSize(cut[3] * k, spec[2] * k)
			t:SetPoint(spec[3], slot, spec[3], (spec[4] + off) * k, spec[5] * k)
		end
		UI.GameTint(t, 1, own.game)
		off = off + cut[3]
	end
end

-- The end caps on the row of weapon seats.
function GAME.SeatEnds(kit, doll)
	local S, row = doll.SEATS, PaperDollItemsFrame.WeaponSlots
	if not S.ends then return end
	for key, slot in pairs({ first = row[1], last = row[#row] }) do
		local spec = S.ends[key]
		local t = ns.Own(kit, slot, "seatEnd" .. key, function(o) return o:CreateTexture(nil, "BACKGROUND") end)
		t:SetTexture(doll.PARTS)
		t:SetTexCoord(unpack(spec[4]))
		t:SetSize(spec[1], spec[2])
		t:ClearAllPoints()
		t:SetPoint(spec[3], slot, "TOPLEFT", S.foot[4] + (key == "last" and S.foot[1] or 0), S.foot[5])
		UI.GameTint(t, 1, own.game)
	end
end

local function PaintSlots(kit)
	local doll = Doll()
	local wear = doll and doll.SEATS and doll.SEATS.tile
	for _, slot in ipairs(Slots()) do
		if doll and doll.SEATS then GAME.Seat(kit, slot, doll) end
		kit:Hide(slot.BorderFrame)          -- nil on the ammo slot
		-- The ammo slot has these textures but not the keys (NormalTexture...) other slots have, so use the getters.
		kit:Hide(slot:GetNormalTexture())
		kit:Hide(slot:GetHighlightTexture())
		tiles[slot] = kit:Tile(slot, { icon = slot.icon, style = wear and wear.style or nil, well = not (wear and wear.well == false) })
		ns.Lit(kit, slot:GetPushedTexture(), slot, C.lit)
		ns.Number(kit, slot.Count)
		if slot.popoutButton then kit:Button(slot.popoutButton, C.metal, C.lit, C.hover) end
		ShowSlot(slot)
	end
	if doll and doll.SEATS then GAME.SeatEnds(kit, doll) end
	local ammo = CharacterAmmoSlot
	HideAtlas(kit, ammo, "UI-Character-Info-GearSlotSmall")
	AmmoCount(kit)
	if Once(ammo.Count) then hooksecurefunc(ammo.Count, "SetText", FollowAmmoCount) end
	-- The arrow between the ranged and ammo slots is made for the stone frames and would overlap our tiles, so shrink it
	-- to fit the gap. The ammo slot is anchored to the ranged slot, so its x offset is that gap.
	local _, _, _, room = ammo:GetPoint(1)
	local fits = type(room) == "number" and not issecretvalue(room) and room > 2 * AMMO_ARROW.air
	for _, child in ipairs({ ammo:GetChildren() }) do
		EachAtlas(child, "UI-Character-Info-GearSlot-Arrow", function(arrow)
			kit:Tint(arrow, C.metal)
			local wide, tall = arrow:GetSize()
			if fits and wide > 0 then
				local across = room - 2 * AMMO_ARROW.air
				kit:Place(arrow, across, across * tall / wide, { "CENTER", ammo, "LEFT", -room / 2, 0 })
			end
		end)
	end
end

-- The small tabs over the stats

local function SideTabs()
	return { PaperDollSidebarTab1, PaperDollSidebarTab2, PaperDollSidebarTab3, PaperDollSidebarTab4 }
end

-- The look's tab art is narrower than this client's tabs, so it's centered: x0 is where it starts.
-- Returns the anchor for one piece of it, from the button's bottom left.
function GAME.TabPoint(tab, T, spec, x0)
	local point, x, y = spec[3], spec[4], spec[5]
	if point == "BOTTOM" then return { point, tab, "BOTTOMLEFT", x0 + T.W / 2 + x, y } end
	if point == "TOPLEFT" then return { point, tab, "BOTTOMLEFT", x0 + x, T.H + y } end
	return { point, tab, "BOTTOMLEFT", x0 + x, y }
end

-- Updates which tab is open, and moves the right ornament to the last tab that shows.
function GAME.SyncTabs(T)
	local last
	for _, tab in ipairs(SideTabs()) do
		local a = art[tab]
		if a and a.plate then
			local open = tab:GetChecked() == true
			a.plate:SetTexCoord(unpack(open and T.plate.open or T.plate[6]))
			a.cover:SetShown(not open)
			a.light:SetShown(not open)
			if tab:IsShown() then last = tab end
		end
	end
	local right = GAME.tabsEnd
	if right and last then
		right:ClearAllPoints()
		right:SetPoint("BOTTOMLEFT", last, "BOTTOMLEFT", art[last].x0 + T.W + T.ends.right.AWAY, 0)
	end
end

function GAME.Tabs(kit, doll)
	local T, list = doll.TABS, SideTabs()
	for _, tab in ipairs(list) do
		HideAtlas(kit, tab, "UI-Character-Info-StatTab")
		kit:Hide(tab:GetCheckedTexture())
		local wide = tab:GetWidth()
		local x0 = math.floor(((type(wide) == "number" and not issecretvalue(wide)) and wide - T.W or 0) / 2)
		local a = { x0 = x0 }
		for _, part in ipairs(GAME.TAB_PARTS) do
			local spec = T[part[1]]
			local t = ns.Own(kit, tab, "game" .. part[1], function(o) return o:CreateTexture(nil, part[2], nil, part[3]) end)
			t:SetDrawLayer(part[2], part[3])
			t:SetTexture(doll.TABS_ART)
			t:SetTexCoord(unpack(spec[6]))
			t:SetSize(spec[1], spec[2])
			t:ClearAllPoints()
			t:SetPoint(unpack(GAME.TabPoint(tab, T, spec, x0)))
			UI.GameTint(t, 1, own.game)
			a[part[1]] = t
		end
		-- A tab without an icon file shows a portrait: yours or your pet's.
		local said = PAPERDOLL_SIDEBARS[tab:GetID()]
		local icon = (said and said.icon == nil and T.face) or T.icon
		kit:Place(tab.Icon, icon[1], icon[2], GAME.TabPoint(tab, T, icon, x0))
		if icon[6] then kit:Crop(tab.Icon, unpack(icon[6])) end
		kit:Tint(tab.Icon, WHITE, true)
		art[tab] = a
	end
	local ends = {}
	for _, side in ipairs({ "left", "right" }) do
		local spec = T.ends[side]
		local t = ns.Own(kit, PaperDollSidebarTabs, "gameEnd" .. side, function(o) return o:CreateTexture(nil, "ARTWORK") end)
		t:SetTexture(doll.TABS_ART)
		t:SetTexCoord(unpack(spec[3]))
		t:SetSize(spec[1], spec[2])
		UI.GameTint(t, 1, own.game)
		ends[side] = t
	end
	ends.left:ClearAllPoints()
	ends.left:SetPoint("BOTTOMRIGHT", list[1], "BOTTOMLEFT", art[list[1]].x0 - T.ends.left.AWAY, 0)
	GAME.tabsEnd = ends.right
	GAME.SyncTabs(T)
end

local function SyncSideTabs()
	if not M.on then return end
	local doll = Doll()
	if doll and doll.TABS then return GAME.SyncTabs(doll.TABS) end
	for _, tab in ipairs(SideTabs()) do
		local a = art[tab]
		if a and a.tile then
			local open = tab:GetChecked() == true
			a.tile:Steel(open and C.hover or nil)
			a.line:SetShown(open)
			local v = open and 1 or DIM
			tab.Icon:SetVertexColor(v, v, v)
		end
	end
end

local function PaintSideTabs(kit)
	local doll = Doll()
	if doll and doll.TABS then return GAME.Tabs(kit, doll) end
	for i, tab in ipairs(SideTabs()) do
		HideAtlas(kit, tab, "UI-Character-Info-StatTab")
		kit:Hide(tab:GetCheckedTexture())
		local tile = kit:Tile(tab, { x = 4, y = 4 })
		kit:Place(tab.Icon, 32, 32, { "CENTER", tab, "CENTER", 0, 0 })
		if i == 1 then kit:Crop(tab.Icon, unpack(FACE)) end
		kit:Tint(tab.Icon, WHITE, true)
		local line = ns.Own(kit, tab, "line", function(o)
			local t = o:CreateTexture(nil, "ARTWORK")
			t:SetPoint("TOPLEFT", o, "BOTTOMLEFT", 8, 0)
			t:SetPoint("TOPRIGHT", o, "BOTTOMRIGHT", -8, 0)
			t:SetHeight(2)
			return t
		end)
		line:SetColorTexture(Theme.light[1], Theme.light[2], Theme.light[3], 1)
		art[tab] = { tile = tile, line = line }
	end
	local rule = ns.Hairline(kit, PaperDollSidebarTabs, "rule")
	rule:ClearAllPoints()
	rule:SetPoint("TOPLEFT", CharacterFrame.RightPaneHost.StoneBg, "BOTTOMLEFT", 1, 0)
	rule:SetSize(230, 1)
	SyncSideTabs()
end

-- Stats, titles, gear sets

local function Pane(kit, pane)
	kit:Hide(pane.Border)
	HideAtlas(kit, pane, "UI-Character-Info-ScrollLine")
	ns.ScrollBar(kit, pane.ScrollBar)
end

-- The stats are rebuilt on every aura change. Blizzard doesn't undo our changes to a row it reuses, so skip those.
-- Only what this function sets counts: covers change the background's alpha too.
local function StatRow(kit, row)
	if kit:Has(row.Background, "art") or (row.Title and kit:Has(row.Title, "text")) then return end
	-- A game look can have art for these.
	local doll = Doll()
	local stats = doll and doll.STATS
	local piece = stats and UI.GamePiece(row.Title and stats.head or stats.line, own.game)
	if piece then
		kit:Art(row.Background, piece.file, { coords = piece.coords })
		local metal = UI.NativeMetal()
		if metal then kit:Tint(row.Background, metal) end
		if row.Title then return end
		kit:Place(row.Background, piece.width, piece.height, { "CENTER", row, "CENTER", 0, 0 })
		kit:Fade(row.Background, stats.faint)
		return
	end
	if row.Title then
		kit:Hide(row.Background)
		Font(kit, row.Title, UI.TitleFont(UI.TYPE.body), UI.colors.head)
		Flanks(kit, row)
		return
	end
	-- Blizzard shows and hides this, so it's on every other row.
	kit:Art(row.Background, Faded(UI.colors.row, 0.78), { fit = row, x = 3 })
	Font(kit, row.Label, UI.TextFont(UI.TYPE.note), UI.colors.dim)
	Figure(kit, row.Value, 11, C.text)
end

local function TitleRow(kit, row)
	if kit:Has(row.Stripe) then return end
	kit:Art(row.Stripe, Faded(UI.colors.row, 0.78), { fit = row })
	kit:Art(row.Check, CHECK, { color = C.on })
	kit:Fade(row.SelectedBar, 1)
	kit:Art(row.SelectedBar, Accent(0.24), { blend = "BLEND" })
	kit:Art(row:GetHighlightTexture(), Faded(C.hover, UI.HOVER.row), { blend = "BLEND" })
	Font(kit, row.text, UI.TextFont(UI.TYPE.note), C.text)
end

local function SetRow(kit, row)
	kit:Art(ByAtlas(row, "UI-Character-Info-OutfitCard"), Faded(UI.colors.row, 0.78))
	kit:Art(row.HighlightBar, Faded(C.hover, UI.HOVER.row))
	kit:Art(row.SelectedBar, Accent(0.24))
	kit:Art(row.Check, CHECK, { color = C.on })
	HideAtlas(kit, row, "UI-Character-Info-OutfitIcon-Frame")
	kit:Tile(row, { to = row.icon, icon = row.icon })
	kit:Crop(row.icon, unpack(ICON))
	kit:Tint(row.DeleteButton.texture, C.glyph)
	kit:Tint(row.EditButton.texture, C.glyph)
	-- Blizzard makes the name gold, or red while pieces are missing. Keep the red, and replace gold with our text color.
	-- After a theme change it still has our old color, so replace that too.
	Font(kit, row.text, UI.TextFont(UI.TYPE.body))
	local r, g, b = row.text:GetTextColor()
	local gold, ink = NORMAL_FONT_COLOR, inks[row.text]
	local function Is(c) return math.abs(r - c[1]) < 0.01 and math.abs(g - c[2]) < 0.01 and math.abs(b - c[3]) < 0.01 end
	if Is({ gold.r, gold.g, gold.b }) or (ink and Is(ink)) then
		row.text:SetTextColor(C.text[1], C.text[2], C.text[3])
		inks[row.text] = { C.text[1], C.text[2], C.text[3] }
	end
end

local function PaintSets(kit)
	local pane = PaperDollFrame.EquipmentManagerPane
	Pane(kit, pane)
	ns.Button(kit, pane.EquipSet, { 2, 3, 2, 3 })
	ns.Button(kit, pane.SaveSet, { 2, 3, 2, 3 })
	local new = pane.NewSet
	kit:Hide(new.StateTexture)
	kit:Key(new, { inset = { 2, 3, 2, 3 } })
	kit:Art(ByAtlas(new, "UI-Character-Info-Icon-Add"), Skin.GLYPH.plus, { color = UI.colors.good })
	for _, region in ipairs({ new:GetRegions() }) do
		if region:IsObjectType("FontString") then Font(kit, region, UI.TextFont(UI.TYPE.body), UI.colors.good) end
	end
	ns.IconPicker(kit, GearManagerPopupFrame)
end

-- The detail panes (CharacterFrameSidePaneTemplate)

local function PaneRows(kit, pane)
	for _, row in ipairs({ pane.Content:GetChildren() }) do
		if row.Background then
			kit:Hide(row.Background)
			Font(kit, row.Label, UI.TitleFont(UI.TYPE.body), UI.colors.head)
			Flanks(kit, row)
		elseif row.IconSlot then
			kit:Hide(row.IconSlot)
			kit:Tile(row, { to = row.Icon, icon = row.Icon })
			Font(kit, row.Label, UI.TextFont(UI.TYPE.body))
		else
			Font(kit, row.Label, UI.TextFont(UI.TYPE.body))
			Figure(kit, row.Value, 12)
		end
	end
end

local function InkPane(pane)
	-- Blizzard colors the title with SetVertexColor, which multiplies the text color. Reset it first.
	pane.Title:SetVertexColor(1, 1, 1)
	pane.Title:SetTextColor(C.text[1], C.text[2], C.text[3])
	local fill = pane.StandingBar and bars[pane.StandingBar]
	if fill then pane.Subtitle:SetTextColor(fill:GetVertexColor()) end
end

local function PaintPane(kit, pane)
	Font(kit, pane.Title, UI.TitleFont(UI.TYPE.card), C.text)
	Font(kit, pane.Subtitle, UI.NameFont(UI.TYPE.note))
	Font(kit, pane.EmptyText, UI.TextFont(UI.TYPE.body), UI.colors.dim)
	Font(kit, pane.Description.ScrollBox.FontStringContainer.FontString, UI.TextFont(UI.TYPE.note))
	ns.ScrollBar(kit, pane.DescriptionScrollBar)
	kit:Hide(pane.Divider)
	-- Our line is on the footer because Blizzard shows and hides that with the divider.
	local rule = ns.Hairline(kit, pane.Footer, "rule")
	rule:ClearAllPoints()
	rule:SetPoint("LEFT", pane.Divider, "CENTER", -98, 0)
	rule:SetPoint("RIGHT", pane.Divider, "CENTER", 98, 0)
	rule:SetHeight(1)
	PaneRows(kit, pane)
	InkPane(pane)
end

local function Checkbox(kit, check, color)
	ns.Check(kit, check, { color = color })
	Font(kit, check.Label, UI.TextFont(UI.TYPE.note))
end

local function PaintPanes(kit)
	for _, pane in ipairs(CharacterFrame.SidePanes) do PaintPane(kit, pane) end

	local faction = ReputationFrame.ReputationDetailFrame
	ProgressBar(kit, faction.StandingBar)
	Checkbox(kit, faction.AtWarCheckbox, UI.colors.bad)
	Checkbox(kit, faction.MakeInactiveCheckbox)
	Checkbox(kit, faction.WatchFactionCheckbox)
	ns.Button(kit, faction.ViewRenownButton)
	InkPane(faction)

	ProgressBar(kit, SkillsFrame.SkillDetailFrame.RankBar)

	local currency = TokenFrame.DetailFrame
	Checkbox(kit, currency.InactiveCheckbox)
	Checkbox(kit, currency.BackpackCheckbox)
	ns.Button(kit, currency.CurrencyTransferToggleButton)
end

-- The list pages

local function ShowFold(source, atlas)
	local glyph = folds[source]
	if not glyph then return end
	local shut = atlas == "common-button-list-plus" or atlas == "campaign_headericon_closed"
	UI.Mipped(glyph, shut and Skin.GLYPH.plus or Skin.GLYPH.minus)
end

-- Replaces Blizzard's collapse icon with our plus or minus, picked by the atlas Blizzard sets on it.
local function Fold(kit, owner, source, x)
	kit:Hide(source)
	local glyph = ns.Own(kit, owner, "fold", function(o)
		local t = o:CreateTexture(nil, "ARTWORK")
		t:SetSize(10, 10)
		t:SetPoint("LEFT", o, "LEFT", x, 0)
		return t
	end)
	glyph:SetVertexColor(C.glyph[1], C.glyph[2], C.glyph[3], 0.8)
	folds[source] = glyph
	if Once(source) then hooksecurefunc(source, "SetAtlas", ShowFold) end
	ShowFold(source, source:GetAtlas())
end

local function Header(kit, row)
	HideAtlas(kit, row, "common-button-list-collapseExpand")   -- the bar and its hover glow
	Fold(kit, row, row.StateIcon, 3)
	Font(kit, row.Name, UI.TitleFont(UI.TYPE.body), UI.colors.head)
	kit:Place(row.Name, nil, nil, { "LEFT", row, "LEFT", 20, 0 })
	local rule = ns.Hairline(kit, row, "rule")
	rule:ClearAllPoints()
	rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
	rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
	rule:SetHeight(1)
	UI.Paint(Sheet(kit, row, "hot", "HIGHLIGHT"), C.hover, UI.HOVER.row)
end

-- Shows our mark on an entry that's selected or a faction you're at war with.
local function SyncRow(row)
	local marks = rows[row]
	if not marks then return end
	local picked = M.on and row:IsSelected() == true
	marks.wash:SetShown(picked)
	marks.line:SetShown(picked)
	marks.war:SetShown(M.on and not picked and row.IsAtWar ~= nil and row:IsAtWar() == true)
end

local function Entry(kit, row, content)
	local glow = content.BackgroundHighlight
	if glow then
		for _, region in ipairs(glow.TextureRegions) do kit:Hide(region) end
	end
	Sheet(kit, row, "hot", "HIGHLIGHT"):SetColorTexture(UI.colors.row[1], UI.colors.row[2], UI.colors.row[3], 0.8)
	if row.IsSelected then
		local wash = Sheet(kit, row, "wash", "BACKGROUND", 1)
		Wash(wash, { Theme.Accent() }, 0.3)
		local war = Sheet(kit, row, "war", "BACKGROUND", 0)
		Wash(war, UI.colors.bad, 0.22)
		local line = ns.Own(kit, row, "line", function(o)
			local t = o:CreateTexture(nil, "BACKGROUND", nil, 2)
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 0)
			t:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", 0, 0)
			t:SetWidth(2)
			return t
		end)
		line:SetColorTexture(Theme.light[1], Theme.light[2], Theme.light[3], 1)
		rows[row] = { wash = wash, war = war, line = line }
		if Once(row) then hooksecurefunc(row, "RefreshBackgroundHighlightOpacity", SyncRow) end
		SyncRow(row)
	end
	-- Only currency rows have RefreshTextColor. Blizzard grays the ones you have none of, so they keep their color.
	Font(kit, content.Name, UI.TextFont(UI.TYPE.body), (not row.RefreshTextColor) and C.text or nil)
	Figure(kit, content.Value, 11)
	Figure(kit, content.Count, 11)
	ProgressBar(kit, content.ReputationBar)
	ProgressBar(kit, content.SkillsBar)
	kit:Art(content.WatchedCurrencyCheck, CHECK, { color = C.on })
	kit:Crop(content.CurrencyIcon, unpack(ICON))
end

-- Dress each row once. Clicking a header initializes it again between mouse down and mouse up, while Blizzard has its
-- name moved by a unit. Placing the name then would leave it a unit off.
local function ListRow(kit, row)
	if row.StateIcon then
		if not kit:Has(row.StateIcon) then Header(kit, row) end
		return
	end
	local toggle = row.ToggleCollapseButton
	if toggle and not kit:Has(toggle:GetNormalTexture()) then
		kit:Hide(toggle:GetPushedTexture())
		kit:Hide(toggle:GetHighlightTexture())
		Fold(kit, toggle, toggle:GetNormalTexture(), 5)
	end
	if row.Content then
		if not kit:Has(row.Content.Name) then Entry(kit, row, row.Content) end
	elseif row.Text then
		Font(kit, row.Text, UI.TitleFont(UI.TYPE.note))   -- a currency list's second-level header
	end
end

local function PaintLists(kit)
	for _, name in ipairs(PAGES) do
		local page = _G[name]
		for _, child in ipairs({ page.ScrollBox:GetChildren() }) do HideAtlas(kit, child, "UI-Character-Info-ScrollLine-Long") end
		ns.ScrollBar(kit, page.ScrollBar)
	end
	ns.Dropdown(kit, ReputationFrame.filterDropdown)
end

-- The PvP page

local function PaintPvP(kit)
	local page = PVPRankFrame
	Font(kit, page.SeasonTimerField, UI.TextFont(UI.TYPE.body), UI.colors.dim)
	local info = page.MainInfoFrame
	Font(kit, info.CurrentSeasonField, UI.TitleFont(UI.TYPE.label), UI.colors.head)
	Font(kit, info.CurrentRankField, UI.TitleFont(UI.TYPE.lead), C.text)
	Font(kit, info.CurrentRankProgressField, UI.TextFont(UI.TYPE.body), UI.colors.dim)
	kit:Hide(info.Line)   -- a gold band behind the rank's name
	local rule = ns.Hairline(kit, info, "rule")
	rule:ClearAllPoints()
	rule:SetPoint("TOP", info.CurrentRankField, "BOTTOM", 0, -8)
	rule:SetSize(220, 1)
	-- The rank medal and its progress arc stay. Only the gold rings around them go.
	local medal = info.RankProgressBarDisplay
	HideAtlas(kit, medal, "UI-Character-Info-Honor-Bar-BG-Glow")
	kit:Hide(medal.Bar)
	local reward = medal.NextRewardLevel
	kit:Hide(reward.RingBorder)
	kit:Font(reward.LevelLabel, Shy.FONT_ROUNDED, 14, "OUTLINE")
	kit:Text(reward.LevelLabel, C.text)
end

-- The window's side tabs

local function Tabs()
	return CharacterFrame.ModeTabs.Tabs
end

-- Blizzard resets the icon's size and tex coords whenever a tab is checked (UpdateIconInterior).
local function FitIcon(tab, i)
	tab.Icon:SetSize(TAB_ICON, TAB_ICON)
	tab.Icon:SetTexCoord(unpack(i == 1 and FACE or ICON))   -- the first tab is your portrait
end

-- The "spine" is the strip behind the tabs. It ends at the last tab that shows.
local function SyncTabs()
	if not M.on or own.sideGame then return end
	local last
	for _, tab in ipairs(Tabs()) do
		if tab:IsShown() then last = tab end
	end
	for _, tab in ipairs(Tabs()) do
		local a = art[tab]
		if a then
			local open = tab.SelectedTexture:IsShown()
			a.tile:Steel(open and C.hover or nil)
			a.wash:SetShown(open)
			a.line:SetShown(open)
			ns.SideRule(a.rule, tab ~= last)
			local v = (open or a.over) and 1 or DIM
			tab.Icon:SetVertexColor(v, v, v)
		end
	end
	if own.spine then own.spine:Fit(last) end
end

local function SizeTabs()
	local function Size()
		for _, tab in ipairs(Tabs()) do
			if M.on and not own.sideGame then
				if not sizes[tab] then sizes[tab] = { tab:GetSize() } end
				tab:SetSize(TAB.w, TAB.h)
			elseif sizes[tab] then
				tab:SetSize(sizes[tab][1], sizes[tab][2])
				sizes[tab] = nil
			end
		end
	end
	if Tabs()[1]:IsProtected() then ns.AfterCombat("character:tabs", Size) else Size() end
end

local function PaintTabs(kit)
	-- If the look has side tab art, ns.Window already put it on.
	own.sideGame = own.game ~= nil and ns.LookSideTabs(own.game)
	SizeTabs()
	if own.sideGame then
		if own.spine then own.spine:Fit(nil) end   -- the kit doesn't hide the look's regions
		return
	end
	own.spine = ns.Spine(kit, CharacterFrame, "spine")
	local accent = { Theme.Accent() }
	for i, tab in ipairs(Tabs()) do
		kit:Hide(tab.Background)
		kit:Hide(tab.SelectedTexture)    -- only sets its alpha: SyncTabs still uses IsShown to find the open tab
		kit:Hide(tab.HighlightTexture)
		-- The tile and Blizzard's pulsing TabGlow are fitted to this, so a click moves only the icon.
		local seat = ns.Own(kit, tab, "seat", function(o)
			local t = o:CreateTexture(nil, "BACKGROUND")
			t:SetSize(TAB_ICON, TAB_ICON)
			t:SetPoint("CENTER", o, "CENTER", TAB.x, 0)
			return t
		end)
		kit:Lit(tab.TabGlow, seat, accent)
		local tile = kit:Tile(tab, { to = seat })
		kit:Place(tab.Icon, TAB_ICON, TAB_ICON, { "CENTER", tab, "CENTER", TAB.x, 0 })
		kit:Unmask(tab.Icon, tab.Mask)
		kit:Crop(tab.Icon, unpack(ICON))
		kit:Tint(tab.Icon, WHITE, true)
		FitIcon(tab, i)

		-- One unit past the tab on both ends, to fill the gap of 2 between tabs.
		local wash = ns.Own(kit, tab, "wash", function(o)
			local t = o:CreateTexture(nil, "BACKGROUND", nil, -7)
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 1)
			t:SetPoint("BOTTOMRIGHT", o, "BOTTOMRIGHT", 0, -1)
			return t
		end)
		Wash(wash, accent, 0.3)
		local hot = ns.Own(kit, tab, "hot", function(o)
			local t = o:CreateTexture(nil, "HIGHLIGHT")
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 1)
			t:SetPoint("BOTTOMRIGHT", o, "BOTTOMRIGHT", 0, -1)
			return t
		end)
		Wash(hot, C.hover, 0.16)
		local line = ns.Own(kit, tab, "line", function(o)
			local t = o:CreateTexture(nil, "ARTWORK")
			t:SetPoint("TOPLEFT", o, "TOPLEFT", 0, 0)
			t:SetPoint("BOTTOMLEFT", o, "BOTTOMLEFT", 0, 0)
			t:SetWidth(2)
			return t
		end)
		line:SetColorTexture(1, 1, 1, 1)
		line:SetGradient("VERTICAL", CreateColor(Shy.Brand.Ramp(0)), CreateColor(Shy.Brand.Ramp(1)))
		local rule = ns.Hairline(kit, tab, "rule")
		rule:ClearAllPoints()
		rule:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 5, 0)
		rule:SetPoint("TOPRIGHT", tab, "BOTTOMRIGHT", -5, 0)
		rule:SetHeight(1)
		art[tab] = { tile = tile, wash = wash, line = line, rule = rule, over = art[tab] and art[tab].over }
	end
	SyncTabs()
end

-- The scroll boxes, each with the function that dresses one of its rows.
local function Lists()
	local doll = PaperDollFrame
	return {
		{ CharacterStatsPaneScrollBox.ScrollBox, StatRow },
		{ CharacterStatsPanePetScrollBox.ScrollBox, StatRow },
		{ doll.TitleManagerPane.ScrollBox, TitleRow },
		{ doll.EquipmentManagerPane.ScrollBox, SetRow },
		{ ReputationFrame.ScrollBox, ListRow },
		{ SkillsFrame.ScrollBox, ListRow },
		{ TokenFrame.ScrollBox, ListRow },
		{ StatisticsFrame.ScrollBox, ListRow },
	}
end

local function HookTabs()
	for i, tab in ipairs(Tabs()) do
		hooksecurefunc(tab, "SetChecked", function(self)
			if not M.on or own.sideGame then return end
			FitIcon(self, i)
			SyncTabs()
		end)
		-- Blizzard moves the icon on a click, from the default anchor. Redo that from ours.
		tab:HookScript("OnMouseDown", function(self, button)
			if M.on and not own.sideGame and button == "LeftButton" then self.Icon:SetPoint("CENTER", self, "CENTER", TAB.x + 1, -1) end
		end)
		tab:HookScript("OnMouseUp", function(self, button)
			if M.on and not own.sideGame and button == "LeftButton" then self.Icon:SetPoint("CENTER", self, "CENTER", TAB.x, 0) end
		end)
		tab:HookScript("OnEnter", function(self)
			if art[self] then art[self].over = true end
			SyncTabs()
		end)
		tab:HookScript("OnLeave", function(self)
			if art[self] then art[self].over = false end
			SyncTabs()
		end)
	end
end

-- Your numbers

-- Three stats under your level, picked for your build, and your repair cost under the weapons. Secret values are left
-- out. Blizzard's hit row shows the highest of melee, ranged and spell hit. Ours is the one your build uses.
-- The stats line has to end 4 below the level's strip: the model's buttons start there.
local SHORT = {
	-- under: how far the stats line ends below the strip. foot: the repair line's middle, from the pane's bottom.
	-- over: frame levels above the model.
	w = 262, line = 13, under = 4, foot = 16, size = 11, over = 20,
	-- How each class does damage. A table is by talent tab, and `build` has the builds that differ from their class.
	how = { WARRIOR = "melee", ROGUE = "melee", PALADIN = "melee", HUNTER = "ranged", MAGE = "spell", WARLOCK = "spell",
		PRIEST = "spell", SHAMAN = { "spell", "melee", "spell" }, DRUID = { "spell", "melee", "spell" } },
	build = { HUNTER = { survival = "melee" } },
	cap = { melee = 1, ranged = 1, spell = 2, dual = 3 },   -- index into the lists Caps returns
	resists = { 2, 6 },                                     -- first and last spell school: fire to arcane
}
do
	local function Plain(v)
		if v == nil or issecretvalue(v) then return nil end
		return v
	end

	-- nil if any value is missing or secret.
	local function Sum(...)
		local total = 0
		for i = 1, select("#", ...) do
			local v = Plain((select(i, ...)))
			if type(v) ~= "number" then return nil end
			total = total + v
		end
		return total
	end

	local function Percent(v) return v and ("%.1f%%"):format(v) or nil end
	local function Whole(v) return v and BreakUpLargeNumbers(math.floor(v + 0.5)) or nil end

	-- Returns "melee", "ranged", "spell", "healer" or "tank", then your class and your build.
	local function How()
		local _, class = UnitClass("player")
		class = Plain(class)
		local build = Shy.Build and Shy.Build.Played and Shy.Build.Played() or nil
		local role = build and build.role or "damage"
		if role ~= "damage" then return role, class, build end
		local how = class and SHORT.how[class]
		local own = build and class and SHORT.build[class] and SHORT.build[class][build.id]
		if type(how) == "table" then how = how[build and build.tab or 1] end
		return own or how or "melee", class, build
	end

	local function Numbers(words)
		local list = {}
		for n in words:gmatch("([%d%.,]+)%s*%%") do list[#list + 1] = tonumber((n:gsub(",", "."))) end
		return list
	end

	-- The hit chance you need to never miss, read from the text of Blizzard's hit tooltip: no API has it.
	-- `boss` is against raid bosses and `even` against your own level. Each lists melee and ranged, spells, dual wield.
	-- nil if the text can't be read.
	local function Caps(class)
		local words = class and _G["CR_" .. class .. "_HIT_CAP_TOOLTIP"] or CR_DEFAULT_HIT_CAP_TOOLTIP
		local level = Plain(UnitLevel("player"))
		if type(words) ~= "string" or type(level) ~= "number" then return nil end
		local ok, said = pcall(string.format, words, level)
		if not ok then return nil end
		local first, second = said:match("^%s*(.-)\n%s*\n(.*)$")
		if not first then return nil end
		local boss, even = Numbers(first), Numbers(second)
		if #boss < 2 or #even < 2 then return nil end
		return { boss = boss, even = even, level = level }
	end

	local function Hit(how)
		if how == "ranged" then return Sum(GetCombatRatingBonus(CR_HIT_RANGED), GetRangedHitModifier()) end
		if how == "spell" then return Sum(GetCombatRatingBonus(CR_HIT_SPELL), GetSpellHitModifier()) end
		return Sum(GetCombatRatingBonus(CR_HIT_MELEE), GetHitModifier())
	end

	local function SpellDamage()
		local most
		for school = 2, MAX_SPELL_SCHOOLS do
			local bonus = Plain(GetSpellBonusDamage(school))
			if type(bonus) ~= "number" then return nil end
			if not most or bonus > most then most = bonus end
		end
		return most
	end

	-- Mana every 5 seconds, in combat and out of combat. nil without mana.
	local function Mana()
		local most = Plain(UnitPowerMax("player", Enum.PowerType.Mana))
		if type(most) ~= "number" or most <= 0 then return nil end
		local base, fight = GetManaRegen()
		base, fight = Plain(base), Plain(fight)
		if type(base) ~= "number" or type(fight) ~= "number" then return nil end
		return math.floor(fight * 5), math.floor(base * 5)
	end

	-- Returns how many pieces are damaged, the repair cost (nil if the game doesn't say), then the most damaged piece:
	-- its durability from 0 to 1, and its slot.
	local function Worn()
		local pieces, cost, low, where = 0, 0, 1, nil
		for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
			local now, most = GetInventoryItemDurability(slot)
			now, most = Plain(now), Plain(most)
			if type(now) == "number" and type(most) == "number" and most > 0 and now < most then
				pieces = pieces + 1
				if now / most < low then low, where = now / most, slot end
				local data = Plain(C_TooltipInfo.GetInventoryItem("player", slot))
				local price = type(data) == "table" and Plain(data.repairCost) or nil
				if type(price) == "number" then cost = cost + price end
			end
		end
		return pieces, cost > 0 and cost or nil, low, where
	end

	-- Everything the lines and their tooltip show. `figures` are the three stats: { text, label, color }.
	local function Read()
		local how, class, build = How()
		local s = { how = how, build = build, figures = {}, caps = Caps(class) }
		local function Add(text, label, tone)
			if text then s.figures[#s.figures + 1] = { text, label, tone } end
		end
		s.mana, s.rest = Mana()
		if how == "tank" then
			s.dodge, s.parry, s.block = Plain(GetDodgeChance()), Plain(GetParryChance()), Plain(GetBlockChance())
			local _, armor = UnitArmor("player")
			armor = Plain(armor)
			Add(Whole(Sum(UnitDefenseSkill("player"))), "defense")
			Add(Percent(Sum(s.dodge, s.parry)), "avoid")
			Add(type(armor) == "number" and Percent(Plain(PaperDollFrame_GetArmorReduction(armor, UnitEffectiveLevel("player")))) or nil, "armor")
		elseif how == "healer" then
			Add(Whole(Plain(GetSpellBonusHealing())), "healing")
			Add(Percent(Plain(GetSpellCritChance())), "crit")
			Add(Whole(s.mana), "mana per 5")
		else
			s.hit = Hit(how)
			s.dual = how == "melee" and Plain(IsDualWielding()) == true
			local cap = s.caps and s.caps.boss[SHORT.cap[how]]
			Add(Percent(s.hit), "hit", s.hit and cap and s.hit >= cap and UI.colors.good or nil)
			if how == "spell" then
				Add(Percent(Plain(GetSpellCritChance())), "crit")
				Add(Whole(SpellDamage()), "spell damage")
			elseif how == "ranged" then
				Add(Percent(Plain(GetRangedCritChance())), "crit")
				Add(Whole(Sum(UnitRangedAttackPower("player"))), "attack power")
			else
				Add(Percent(Plain(GetCritChance())), "crit")
				Add(Whole(Sum(UnitAttackPower("player"))), "attack power")
			end
		end
		s.pieces, s.cost, s.low, s.where = Worn()
		return s
	end

	local function ToGo(hit, cap)
		if not cap then return nil end
		if hit >= cap then return "Never misses", UI.colors.good end
		return ("%.1f%% to go"):format(cap - hit), UI.colors.alert
	end

	local function Tip(self)
		local s = Read()
		local dim, text = UI.colors.dim, UI.colors.text
		local sections = {}
		if s.hit and s.caps then
			local rows = {}
			local function Row(words, cap)
				local said, tone = ToGo(s.hit, cap)
				if said then rows[#rows + 1] = { text = words, color = dim, right = said, rightColor = tone } end
			end
			local at = SHORT.cap[s.how]
			Row("Raid bosses", s.caps.boss[at])
			if s.dual then Row("Raid bosses, dual wielding", s.caps.boss[SHORT.cap.dual]) end
			Row(("Level %d"):format(s.caps.level), s.caps.even[at])
			if #rows > 0 then sections[#sections + 1] = { title = "Your hit, " .. Percent(s.hit), rows = rows } end
		end
		if s.how == "tank" then
			local rows = {}
			for _, part in ipairs({ { STAT_DODGE, s.dodge }, { STAT_PARRY, s.parry }, { STAT_BLOCK, s.block } }) do
				if part[2] and part[2] > 0 then rows[#rows + 1] = { text = part[1], color = dim, right = Percent(part[2]), rightColor = text } end
			end
			if #rows > 0 then sections[#sections + 1] = { title = "You avoid", rows = rows } end
		end
		if s.mana then
			sections[#sections + 1] = { title = "Mana back every 5 sec", rows = {
				{ text = "In combat", color = dim, right = Whole(s.mana), rightColor = text },
				{ text = "Out of combat", color = dim, right = Whole(s.rest), rightColor = text },
			} }
		end
		local resists = {}
		for school = SHORT.resists[1], SHORT.resists[2] do
			local _, _, now = UnitResistance("player", school)
			now = Plain(now)
			local name = _G["RESISTANCE" .. school .. "_NAME"]
			if type(now) == "number" and now > 0 and name then
				resists[#resists + 1] = { text = name, color = dim, right = Whole(now), rightColor = text }
			end
		end
		if #resists > 0 then sections[#sections + 1] = { title = "You resist", rows = resists } end
		if s.pieces > 0 then
			local rows = {}
			if s.cost then rows[#rows + 1] = { text = "To repair what you wear", color = dim, right = UI.Money(s.cost, true, 11), rightColor = text } end
			local id = s.where and Plain(GetInventoryItemID("player", s.where))
			local name = id and Plain(C_Item.GetItemNameByID(id))
			if name then
				rows[#rows + 1] = { text = name, color = dim, right = ("%d%%"):format(math.floor(s.low * 100)),
					rightColor = s.low < 0.2 and UI.colors.alert or text }
			end
			if #rows > 0 then sections[#sections + 1] = { title = s.pieces == 1 and "1 piece worn down" or ("%d pieces worn down"):format(s.pieces), rows = rows } end
		end
		if #sections == 0 then return end
		UI.Tip(self, "Your numbers", nil, { side = "TOP", note = s.build and s.build.name or nil, sections = sections })
	end

	local function Fill()
		local box = SHORT.box
		if not box then return end
		local s = Read()
		local dim, parts = UI.colors.dim, {}
		for _, figure in ipairs(s.figures) do
			parts[#parts + 1] = UI.Wrap(figure[3] or C.text, figure[1]) .. " " .. UI.Wrap(dim, figure[2])
		end
		box.line:SetText(table.concat(parts, "    "))
		local repair = ""
		if s.cost then
			repair = UI.Money(s.cost, true, SHORT.size - 1) .. " " .. UI.Wrap(dim, "to repair")
		elseif s.pieces > 0 then
			repair = UI.Wrap(C.text, ("%d%%"):format(math.floor(s.low * 100))) .. " " .. UI.Wrap(dim, "left on your weakest piece")
		end
		box.repair:SetText(repair)
		box.foot:SetShown(repair ~= "")
	end
	local Later = Shy.Shop.Later(Fill)

	-- Call this when a stat may have changed. Many calls at once make one update, and none while the page is hidden.
	function SHORT.Stale()
		if M and M.on and M.opt.short and SHORT.box and PaperDollFrame:IsVisible() then Later() end
	end

	function SHORT.Paint(kit)
		SHORT.box = ns.Own(kit, PaperDollFrame, "short", function(o)
			local f = CreateFrame("Frame", nil, o)
			f:SetFrameLevel(CharacterModelScene:GetFrameLevel() + SHORT.over)
			f:SetSize(SHORT.w, SHORT.line)
			f:SetPoint("BOTTOM", o.TopBackgroundStripHost, "BOTTOM", 0, -SHORT.under)
			f.line = UI.Words(f, UI.TextFont(SHORT.size), C.text, { justify = "CENTER", wrap = false })
			f.line:SetPoint("CENTER")
			f.foot = CreateFrame("Frame", nil, f)
			f.foot:SetSize(SHORT.w, SHORT.line)
			f.foot:SetPoint("CENTER", CharacterFrame.LeftPaneHost, "BOTTOM", 0, SHORT.foot)
			f.repair = UI.Words(f.foot, UI.TextFont(SHORT.size - 1), C.text, { justify = "CENTER", wrap = false })
			f.repair:SetPoint("CENTER")
			-- Motion only, so dragging over the text still turns the model.
			for _, heard in ipairs({ f, f.foot }) do
				heard:EnableMouseMotion(true)
				heard:SetScript("OnEnter", Tip)
				heard:SetScript("OnLeave", function(self) UI.TipHide(self) end)
			end
			return f
		end)
		Fill()
	end

	function SHORT.Hook()
		hooksecurefunc("PaperDollFrame_UpdateStats", SHORT.Stale)
		PaperDollFrame:HookScript("OnShow", SHORT.Stale)
		local events = CreateFrame("Frame")
		events:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
		events:SetScript("OnEvent", SHORT.Stale)
		Shy:On("SHY_BUILD", SHORT.Stale)
	end

	-- The same three stats for ShyPanel's info bars. BAR has shorter labels that fit there.
	if Shy.Panel then
		local BAR = { ["spell damage"] = "damage", ["attack power"] = "power", ["mana per 5"] = "mana" }
		local function Awake() return Shy.addons.Skin == ns.T and not ns.T.asleep end
		Shy.Panel.Add({ id = "stats", group = "character", priority = 40, order = 66, bar = "right", at = "mid", side = "mid", mark = "power",
			label = "Your numbers", desc = "Your build's three key stats, like hit, crit and damage.",
			events = { "UNIT_STATS", "PLAYER_EQUIPMENT_CHANGED", "COMBAT_RATING_UPDATE", "UNIT_ATTACK_POWER",
				"UNIT_RANGED_ATTACK_POWER", "SPELL_POWER_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_DAMAGE_DONE_MODS" },
			tip = function(owner) if Awake() then Tip(owner) end end,
			-- A click has to press Blizzard's character button. If our code opens the window, its code runs tainted and
			-- errors when it reads your health.
			secure = "character",
			say = function()
				if not Awake() then return nil end
				local s, colors, parts = Read(), UI.colors, {}
				for _, figure in ipairs(s.figures) do
					parts[#parts + 1] = UI.Wrap(figure[3] or colors.text, figure[1]) .. " " .. UI.Wrap(colors.dim, BAR[figure[2]] or figure[2])
				end
				if #parts == 0 then return nil end
				return table.concat(parts, "   "), colors.text
			end })
		Shy:On("SHY_BUILD", function() Shy.Panel.Changed("stats") end)
	end
end

M = ns.Module({
	id = "character",
	title = "Character",
	desc = "Your character window matches your theme, with gear in quality-colored slots.",
	group = "window",
	words = "paper doll gear stats reputation skills",
	options = {
		{ key = "home", label = "Your race's home", default = true,
			desc = "A painting of your race's home hangs behind your character. With this off, the background is plain." },
		{ key = "short", label = "Your numbers", default = true,
			desc = "Your build's three key stats show under your level, and your repair cost under your weapons." },
	},

	Ready = function()
		return CharacterFrame ~= nil and PaperDollFrame ~= nil and ReputationFrame ~= nil and SkillsFrame ~= nil
			and PVPRankFrame ~= nil and TokenFrame ~= nil and StatisticsFrame ~= nil
	end,
	opens = function() return CharacterFrame end,

	Hook = function(m)
		local frame = CharacterFrame
		hooksecurefunc(frame, "SetTitleColor", function()
			if m.on then InkTitle() end
		end)
		hooksecurefunc(frame, "UpdatePortrait", function()
			if m.on then ShowFace() end
		end)
		hooksecurefunc(frame, "UpdateRightPaneToggleButton", function()
			if m.on then
				PointToggle()
				ShowGround()
			end
		end)
		clock = CreateFrame("Frame", nil, PaperDollFrame)
		clock:SetScript("OnUpdate", Drift)
		PaperDollFrame:HookScript("OnShow", ShowGround)
		PaperDollFrame:HookScript("OnHide", ShowGround)
		hooksecurefunc(frame, "UpdateCharacterModeTabPortrait", function()
			if m.on and not own.sideGame then FitIcon(Tabs()[1], 1) end
		end)
		hooksecurefunc(frame, "UpdateTabLayout", SyncTabs)
		HookTabs()
		hooksecurefunc("PaperDollItemSlotButton_Update", ShowSlot)
		hooksecurefunc("PaperDollItemSlotButton_UpdateLock", ShowSlot)
		hooksecurefunc("PaperDollFrame_UpdateSidebarTabs", SyncSideTabs)
		SHORT.Hook()
		for _, list in ipairs(Lists()) do
			local dress = list[2]
			list[1]:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, row)
				if m.on then dress(m.kit, row) end
			end, m)
		end
		for _, pane in ipairs(frame.SidePanes) do
			hooksecurefunc(pane, "LayoutRows", function(self)
				if m.on then PaneRows(m.kit, self) end
			end)
			hooksecurefunc(pane, "SetPaneTitleColor", function(self)
				if m.on then InkPane(self) end
			end)
		end
	end,

	-- Restores what the kit doesn't track. If the module stays on, Paint runs next and this isn't needed.
	Clear = function(m)
		if m.on then return end
		SizeTabs()
		if own.spine then own.spine:Fit(nil) end   -- the kit doesn't hide the look's regions
		GameTitle()
		for _, slot in ipairs(Slots()) do
			if SlotEmpty(slot) then slot.icon:SetDesaturated(false) end
		end
	end,

	Paint = function(m, kit)
		PaintWindow(kit)
		PaintDoll(m, kit)
		PaintSlots(kit)
		PaintSideTabs(kit)
		Pane(kit, CharacterStatsPaneScrollBox)
		kit:Hide(CharacterStatsPaneScrollBox.ClassBackground)
		Pane(kit, CharacterStatsPanePetScrollBox)
		Pane(kit, PaperDollFrame.TitleManagerPane)
		PaintSets(kit)
		PaintLists(kit)
		PaintPvP(kit)
		for _, list in ipairs(Lists()) do
			local dress = list[2]
			list[1]:ForEachFrame(function(row) dress(kit, row) end)
		end
		PaintPanes(kit)
		PaintTabs(kit)
		local doll = Doll()
		if not (doll and doll.LIGHT == false) then Shed(kit) end
		if doll and doll.STATS and doll.STATS.class then GAME.Class(kit, doll) else Crest(kit) end
		if m.opt.short then SHORT.Paint(kit) end
		ShowGround()
	end,
})
