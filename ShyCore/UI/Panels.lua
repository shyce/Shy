-- UI.Panel, the background and frame of our windows and screen pieces: its accent, wash, background strength and look.
-- Also UI.LookCard, the card that shows a look. The files in UI\ share functions through ns.ui (listed in UI.lua).
-- In here a "housing" is a panel's background, frame and header. Its look data is f.shyLook, usually called h.

local _, ns = ...
local P = ns.ui
local UI, Theme, C, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.max, math.min
local BRACKETS, Cap, Color, Flare, Kin, Ramp, flares = P.BRACKETS, P.Cap, P.Color, P.Flare, P.Kin, P.Ramp, P.flares
local looked = P.looked

-- Uses `color` ({ r, g, b }) instead of your accent color for everything on this panel, for example red for a yelled
-- chat bubble. nil goes back to your accent color. The table is kept, so passing the same one again does nothing.
function UI.SetAccent(f, color)
	if f.shyAccentOf == color then return end
	f.shyAccentOf = color
	local accent = nil
	if type(color) == "table" then
		accent = function() return color[1], color[2], color[3] end
	end
	local was = f.shyAccent or Theme.Accent
	f.shyAccent = accent
	local h = f.shyLook
	if h then h.accent = accent end
	-- Regions tinted with the old accent switch to the new one.
	if f.shyHousing then
		for _, region in ipairs(f.shyHousing) do Theme.Rewear(region, was, accent or Theme.Accent) end
	end
	-- The line under the header, and the flare some looks draw over it.
	local line = f.shyLine
	if line then
		line.shyAccent = accent
		Ramp(line)
		if line.shyFlare then
			for _, t in ipairs(line.shyFlare) do
				t.shyAccent = accent
				Flare(t, flares[t])
			end
		end
	end
	if h then UI.SetLook(f, f.shyLookFixed) end
end

-- look: a look's key. nil: your theme's look, updated when it changes. false: no look, for a piece inside another one.
function UI.SetLook(f, look)
	local h = f.shyLook
	if not h then return end
	f.shyLookFixed = look
	looked[f] = look == nil and Kin.PanelDress or nil
	Kin.PanelDress(f)
end

-- The background strength of one piece, instead of the Background setting. For a UI.Panel made with `hud`.
--   UI.SetGlass(f, percent)   0 to 100, or nil to follow the setting. 0 also hides the frame, so only the content shows
--   UI.Glass(f)               the percent set, nil while it follows the setting
--   UI.GlassThin(f)           true when the background is too faint for small text, so the caller should outline it
UI.GLASS_THIN = 40   -- percent
function UI.SetGlass(f, percent)
	if percent ~= nil then percent = max(0, min(100, percent)) end
	if f.shyGlassAt == percent then return end
	local was = f.shyGlassAt
	f.shyGlassAt, f.shyGlass = percent, percent and percent / 100 or nil
	local h = f.shyLook
	if not h then return end
	if percent == 0 then
		f.shyGlassLook = f.shyLookFixed
		UI.SetLook(f, false)
		f.shyEdge:Hide()
	elseif was == 0 then
		-- SetLook shows f.shyEdge again if the look uses it.
		local look = f.shyGlassLook
		f.shyGlassLook = nil
		UI.SetLook(f, look)
	else
		Kin.Refill(h)
	end
end
function UI.Glass(f)
	return f.shyGlassAt
end
function UI.GlassThin(f)
	local a = f.shyGlass
	if a == nil then a = Theme.Strength() end
	-- A panel made with `read` never gets fainter than UI.GROUND.read.
	if a > 0 and f.shyLook and f.shyLook.read then return false end
	return a * 100 < UI.GLASS_THIN
end

-- Applies the panel's look. A theme change runs it for many panels, so the table it passes on is kept and reused.
function Kin.PanelDress(f)
	local h = f.shyLook
	local wear = f.shyLookFixed
	if wear == nil then wear = Theme.Look() end
	local p = f.shyDressWith or {}
	f.shyDressWith = p
	p.fill, p.fitTo, p.fitInset, p.forged, p.metal = f.shyBg, h.fitTo, h.fitInset, h.forged, f.shyMetal or Theme.skin.metal
	-- shyHeadless: UI.PanelHead hid the header, so its gloss stays hidden too.
	p.gloss, p.line, p.strip = not f.shyHeadless and f.shyGloss or nil, f.shyLine, f.shyStrip
	UI.LookDress(h, wear, p)
	UI.PlaceBody(f)   -- keeps the content clear of the look's border (UI.Body)
	-- A look that draws a background hides the fill, so the header's fill is hidden with it.
	if f.shyHeadBack then f.shyHeadBack:SetAlpha(f.shyBg:GetAlpha()) end
	UI.SetFill(f, f.shyFill)
	if f.shyStrip then
		-- The color of the header strip. Also kept on the panel because UI.Tabs reads it to pick a readable text color.
		local strip = f.shyStripColor
		f.shyStripFace = f.shyStripFace or function()
			local r, g, b, a = Color(strip)
			r, g, b, a = UI.LookStrip(h.look, r, g, b, h.solid and a or UI.LookAlpha(h.look, a), h)
			local ch = UI.ChromeOf(f)
			if ch then a = a * ch.headBg end
			return r, g, b, a
		end
		Theme.Paint(f.shyStrip, f.shyStripFace)
		if f.shyGloss then
			f.shyGloss:SetShown(not f.shyHeadless and (select(5, UI.LookStrip(h.look, 0, 0, 0, 1))) or false)
			if not h.solid then
				f.shyGlossTone = f.shyGlossTone or function()
					return 1, 1, 1, UI.LookAlpha(f.shyLook.look, (select(4, Color(f.shyStripColor)))) * UI.ChromeScale(f, "headBg")
				end
				Theme.Tint(f.shyGloss, f.shyGlossTone)
			else
				f.shyGloss:SetAlpha(UI.ChromeScale(f, "headBg"))
			end
		end
	end
end

-- After a theme change, updates the panels that follow it: visible ones over a few frames, hidden ones when they show.
-- A new look or look option redoes the whole panel. A new color or font only needs UI.LookRestore. h.owed: still to do.
local function Redress(f)
	Shy.Turns.Drop(Redress, f)
	local dress, h = looked[f], f.shyLook
	if not (dress and h and h.owed) then return end
	h.owed = nil
	local painted, font = Theme.Painted(), Theme.FontShown()
	if h.look ~= Theme.Look() or h.stamp ~= Theme.LookStamp() then
		dress(f)
	elseif h.painted ~= painted or h.paintedFont ~= font then
		UI.LookRestore(h)
	end
	h.painted, h.paintedFont = painted, font
end
function P.Due(h)
	local due = h.owed
	h.owed = nil
	if type(due) == "function" then
		due(h)
		return
	end
	local f = h.owner
	if f and f.shyLook == h then
		h.owed = true
		Redress(f)
	end
end
local lastPanelLook, lastPanelStamp, lastPanelPainted, lastPanelFont
Shy:On("SHY_THEME", function()
	local look, stamp, painted, font = Theme.Look(), Theme.LookStamp(), Theme.Painted(), Theme.FontShown()
	if look == lastPanelLook and stamp == lastPanelStamp and painted == lastPanelPainted and font == lastPanelFont then return end
	lastPanelLook, lastPanelStamp, lastPanelPainted, lastPanelFont = look, stamp, painted, font
	local first = Shy.Turns.RANK.first
	for f in pairs(looked) do
		if f.shyLook then f.shyLook.owed = true end
		Shy.Turns.Seen(f, Redress, f, first)
	end
end)

local FACET = 30   -- size of a bottom corner fold

function UI.Panel(f, opts)
	opts = opts or {}
	if not f.shyBg then
		-- Every region except the content. Fading a piece's background fades only these.
		local house = {}
		f.shyHousing = house
		Shy.Skin.NewHome()
		local function House(region)
			house[#house + 1] = region
			return region
		end
		-- An accent for this panel only, such as a preset's card. Looks call it, so a color becomes a function.
		local accent = opts.accent
		if type(accent) == "table" then
			local c = accent
			accent = function() return c[1], c[2], c[3] end
		end
		f.shyAccent = accent
		-- Look options for this panel only. UI.LookOption reads them before yours.
		f.shyOptions = opts.options
		f.shyWindow = opts.window and true or nil   -- some looks draw windows and screen pieces differently
		-- bar: false for a window without a title bar. Some looks draw one on every window otherwise.
		f.shyBarless = opts.window and opts.bar == false or nil
		-- looks: false for a piece without a look, or { to, inset } to fit the look to that frame. A panel with a look
		-- draws its fill, strip and gloss some sublevels higher: the look's art uses BACKGROUND -8, -7 and -5 to -3.
		local looks = opts.looks ~= false and (opts.hud or opts.cap or opts.look or opts.window or opts.looks) and true or false
		local forged = {}   -- the regions only the forged look shows
		f.shyBg = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and -6 or -8))
		f.shyBg:SetAllPoints()
		f.shyEdge = House(f:CreateTexture(nil, "BORDER"))
		f.shyEdge:SetAllPoints()
		UI.Mipped(f.shyEdge, UI.EDGE)
		f.shyEdge:SetTextureSliceMargins(UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE)
		forged[#forged + 1] = f.shyEdge
		local top = 2   -- the title strip starts inside the edge
		-- With `cap`, `title` is the whole header height, so the strip is that minus the edge.
		local strip = opts.title and (opts.cap and opts.title - top or opts.title)
		local brackets = opts.brackets
		if opts.cap then
			if brackets == nil then brackets = opts.title and UI.BRACKET_SIZE or false end
			local floor = 3
			if opts.cap == "both" then
				f.shyFoot = Cap(f, true)
				for _, t in ipairs(f.shyFoot) do
					House(t)
					forged[#forged + 1] = t
				end
				floor = UI.CAP_H - 1
			end
			if opts.facets ~= false then
				for i = 1, 2 do
					local t = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and 0 or -5))
					t:SetTexture(UI.FACET)
					t:SetSize(FACET, FACET)
					if i == 1 then
						t:SetPoint("BOTTOMLEFT", 3, floor)
					else
						t:SetTexCoord(1, 0, 0, 1)
						t:SetPoint("BOTTOMRIGHT", -3, floor)
					end
					forged[#forged + 1] = t
				end
			end
		end
		if brackets ~= false then
			local size = UI.BRACKET_SIZE   -- always this size; a number in opts.brackets is ignored
			f.shyBrackets = {}
			for i, def in ipairs(BRACKETS) do
				local t = House(f:CreateTexture(nil, "BORDER", nil, 1))
				UI.Mipped(t, UI.BRACKET)
				t:SetTexCoord(def[2], def[3], def[4], def[5])
				t:SetSize(size, size)
				t:SetPoint(def[1])
				-- The bracket art is white, so it is tinted with the accent itself.
				Theme.Tint(t, UI.LookAccent(f))
				f.shyBrackets[i] = t
				forged[#forged + 1] = t
			end
		end
		if opts.title then
			f.shyStrip = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and -2 or -7))
			f.shyStrip:SetPoint("TOPLEFT", 2, -top)
			f.shyStrip:SetPoint("TOPRIGHT", -2, -top)
			f.shyStrip:SetHeight(strip)
			f.shyStripColor = (opts.hud or opts.glazed) and C.hudStrip or C.bgHot
			Theme.Paint(f.shyStrip, f.shyStripColor)
			-- The middle of the header, for UI.OnHead. opts.lip comes from UI.Head.
			f.shyHeadMid = UI.HeadMiddle(top, strip, opts.lip or ((opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip))
			local gloss = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and -1 or -6))
			gloss:SetAllPoints(f.shyStrip)
			UI.Mipped(gloss, UI.GLOSS)
			f.shyGloss = gloss
			-- The gloss takes the strip's opacity.
			if opts.hud or opts.glazed then Theme.Tint(gloss, function() return 1, 1, 1, C.hudStrip[4] end) end
		end
		if opts.line ~= false then
			-- Under the title strip, or just inside the top edge without one.
			f.shyLine = House(UI.HeadLine(f))
			local y = strip and -(top + strip) or -top
			f.shyLine:SetPoint("TOPLEFT", 2, y)
			f.shyLine:SetPoint("TOPRIGHT", -2, y)
		end
		if looks then
			local fit = type(opts.looks) == "table" and opts.looks or nil
			f.shyLook = UI.LookBuild(f, fit and fit.to or f, fit and fit.inset or { 0, 0, 0, 0 }, function(_, region) House(region) end)
			f.shyLook.plate = true
			-- The forged edge is a nine-slice, so Kin.Lay keeps it pixel sharp like the art of a look.
			if not fit then
				Kin.art[f.shyEdge] = { UI.EDGE, nil, nil, UI.EDGE_SLICE }
				Kin.Lay(f.shyLook, f.shyEdge, 0)
			end
			-- The size of a piece the game won't let us measure: { w, tall, per }. See UI.LookTell.
			f.shyLook.told = opts.told
			UI.HeadParts(f.shyLook, { strip = f.shyStrip, line = f.shyLine, to = f, rim = top, height = strip or 0 })
			-- A solid fill behind the header (painted by UI.SetFill). Without it, a look with a see-through strip would
			-- let a low Background setting fade the header.
			if f.shyStrip then
				f.shyHeadBack = House(f:CreateTexture(nil, "BACKGROUND", nil, -6))
				f.shyHeadBack:SetAllPoints(f.shyStrip)
			end
			-- What kind of piece this is. Looks read these to pick their art:
			--   mini     a small piece with the look's simpler border
			--   slim     a long bar, barely taller than a frame's corners
			--   row      a row of icons on a frame's edge
			--   tip      a tooltip
			--   read     read at a glance over the world, so its background is never fainter than UI.GROUND.read
			--   is       "meter", "chat", "tracker", "tool"...
			--   notice   has the tooltip fill
			f.shyLook.mini = opts.mini == true
			f.shyLook.slim = opts.slim == true
			f.shyLook.row = opts.row == true
			f.shyLook.tip = opts.tip == true
			f.shyLook.read = opts.read == true
			f.shyLook.is = opts.is
			f.shyLook.notice = opts.fill ~= nil and opts.fill == UI.colors.tip
			if strip then
				local lip = (opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip
				f.shyLook.headStripTop = top
				f.shyLook.headStripH = strip
				f.shyLook.headStripH0, f.shyLook.headLip = strip, lip   -- the starting height; UI.HeadFit adds to it
				f.shyLook.headLine = top + strip
				f.shyLook.headTo = f
				f.shyLook.headY = UI.HeadMiddle(top, strip, lip)
			end
			f.shyLook.forged = forged
			f.shyLook.brackets = f.shyBrackets   -- used by UI.LookCorners
			-- solid: a window. It has no shadow around it and uses the Background setting as it is, without the look's curve.
			f.shyLook.solid = not (opts.hud or opts.cap or opts.glazed)
			f.shyLook.cap = opts.cap and true or nil   -- the panel behind the action bars and similar pieces
			f.shyLook.bars = opts.bars and true or nil   -- the action bars, which some looks frame like the game's bars
			-- looks.fill: the inset of the fill, for a look that reaches past the panel.
			if fit then f.shyLook.fitTo, f.shyLook.fitInset = f, fit.fill or { 0, 0, 0, 0 } end
			-- The height of the header zone (UI.LOOK_ZONES), down to the bottom of its line.
			f.shyLook.zoneHead = (fit and fit.head) or (strip and not fit and top + strip + UI.LINE) or 0
		end
	end
	-- C.hud follows the Background setting. C.panel is always solid.
	UI.SetFill(f, opts.fill or ((opts.hud or opts.glazed or opts.window) and C.hud) or C.panel)
	UI.SetBorder(f, opts.border or Theme.skin.metal)
	if f.shyLook then UI.SetLook(f, opts.look or f.shyLookFixed) end
	if UI.ChromeOf(f) then UI.ApplyChrome(f) end
	return f
end

-- Repaints a UI.Panel, plain UI.Skin, or Kit:Plate surface after its UI.chromeOf multipliers change.
function UI.ApplyChrome(f)
	if not f then return end
	local h = f.shyLook
	if h then
		Kin.Refill(h)
		if f.shyStrip and f.shyStripFace then Theme.Paint(f.shyStrip, f.shyStripFace) end
		if f.shyGloss then
			if f.shyGlossTone then
				Theme.Tint(f.shyGloss, f.shyGlossTone)
			else
				f.shyGloss:SetAlpha(UI.ChromeScale(f, "headBg"))
			end
		end
		UI.LookChrome(h)
	elseif f.shyBg or f.shyEdge or f.shyEdges or f.shyStrip or f.shyLine then
		local ch = UI.ChromeOf(f)
		local isHeader = ch and ch.role == "header"
		local bgM = ch and (isHeader and ch.headBg or ch.bodyBg) or 1
		local borderM = ch and (isHeader and ch.headBorder or ch.bodyBorder) or 1
		local headBgM = ch and ch.headBg or 1
		UI.ScaleChrome(f.shyBg, bgM)
		UI.ScaleChrome(f.shyEdge, borderM)
		if f.shyEdges then
			for _, t in ipairs(f.shyEdges) do UI.ScaleChrome(t, borderM) end
		end
		if f.shyBrackets then
			for _, t in ipairs(f.shyBrackets) do UI.ScaleChrome(t, borderM) end
		end
		if f.shyFoot then
			for _, t in ipairs(f.shyFoot) do UI.ScaleChrome(t, borderM) end
		end
		UI.ScaleChrome(f.shyStrip, headBgM)
		UI.ScaleChrome(f.shyGloss, headBgM)
		UI.ScaleChrome(f.shyHeadBack, headBgM)
		if f.shyLine then UI.LineChrome(f.shyLine) end
	end
	if Shy.Skin and Shy.Skin.ApplyChrome then Shy.Skin.ApplyChrome(f) end
end

-- What the cards of every picker share: a theme's (UI.LookCard) and a gallery's (UI.GalleryCard).
--   GLOW, GLOW_A, GLOW_SLICE   a picked card's glow: how far it reaches, its alpha, its art's margin
--   LINE_A, WASH_A             alphas of the second line in its border and of the tint behind its name
--   WORDS                      the height of that tint
--   BADGE, BADGE_IN, BADGE_A   the badge's frame levels above the card, its inset, its back's alpha
UI.CARD = { GLOW = 11, GLOW_A = 0.9, GLOW_SLICE = 24, LINE_A = 0.9, WASH_A = 0.13, WORDS = 44,
	BADGE = 50, BADGE_IN = 6, BADGE_A = 0.92 }
local CARD = UI.CARD

-- A picked card's light: the accent glowing out from under it, a second line inside its border, and a tint behind its
-- name. UI.CardGlow adds the glow. UI.CardShine turns all of it on or off. The line and tint are made the first time.
function UI.CardGlow(card)
	local glow, slice, out = card:CreateTexture(nil, "BACKGROUND", nil, -8), CARD.GLOW_SLICE, CARD.GLOW
	glow:SetTexture(Shy.Brand.GLOW)
	glow:SetTextureSliceMargins(slice, slice, slice, slice)
	glow:SetPoint("TOPLEFT", -out, out)
	glow:SetPoint("BOTTOMRIGHT", out, -out)
	UI.Tint(glow, C.hot, CARD.GLOW_A)
	glow:Hide()
	card.glow = glow
end
local function CardLight(card)
	local light = CreateFrame("Frame", nil, card)
	light:SetAllPoints()
	light:SetFrameLevel(card:GetFrameLevel() + CARD.BADGE - 1)
	for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local line = light:CreateTexture(nil, "OVERLAY")
		local a, b = side[1], side[2]
		line:SetPoint(a, a:find("LEFT") and 1 or -1, a:find("TOP") and -1 or 1)
		line:SetPoint(b, b:find("LEFT") and 1 or -1, b:find("TOP") and -1 or 1)
		if a:sub(1, 3) == b:sub(1, 3) then line:SetHeight(1) else line:SetWidth(1) end
		UI.Paint(line, C.hot, CARD.LINE_A)
	end
	local wash = card:CreateTexture(nil, "BORDER", nil, 1)
	wash:SetPoint("BOTTOMLEFT", 1, 1)
	wash:SetPoint("BOTTOMRIGHT", -1, 1)
	wash:SetHeight(CARD.WORDS)
	UI.Paint(wash, C.hot, CARD.WASH_A)
	light.wash, card.light = wash, light
	return light
end
function UI.CardShine(card, on)
	on = on and true or false
	card.glow:SetShown(on)
	local light = card.light or on and CardLight(card)
	if not light then return end
	light:SetShown(on)
	light.wash:SetShown(on)
end
-- A badge in the corner of a card's picture. Its dark back keeps the words clear of what's drawn there.
function UI.CardBadge(card, picture)
	local badge = UI.Badge(card)
	badge:SetPoint("TOPRIGHT", picture, "TOPRIGHT", -CARD.BADGE_IN, -CARD.BADGE_IN)
	badge:SetFrameLevel(card:GetFrameLevel() + CARD.BADGE)
	local back = badge:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	UI.Paint(back, C.well or C.bg, CARD.BADGE_A)
	return badge
end

-- UI.LookCard(parent, width, look, opts): a card that shows a look. Its picture is a small real UI.Panel in front of a
-- dusk sky, with four icons on its top edge and two bars. The name and a line of text are below. look nil: your theme's.
--   opts.onClick, onEnter, onLeave   each called with the look
--   opts.scene     height of the picture
--   opts.short     one short line of text, not a wrapped sentence
--   opts.accent    a color, or a function that returns one, used instead of your accent color
--   opts.options   look options, used instead of yours
--   card:Paint(on, inUse)   on: lit. inUse: shows the "In use" badge
--   card:SetScene(look)     changes the look. nil follows your theme. A look with a `card` (see SCREEN below) shows a
--                           small screen instead of the panel. The panel is card.piece, the screen card.screen
--   card:SetSlots(key), card:SetBar(file)   the icon frames and the bar texture
--   card:SetOptions(options)                changes opts.options. Call SetScene, SetBar and SetSlots after it
-- STAGE: the picture's colors, sizes, and `horizon`, the sky's part of the height.
local STAGE = {
	sky = { 0.20, 0.26, 0.36 },
	haze = { 0.44, 0.40, 0.36 },
	ground = { 0.17, 0.17, 0.13 },
	deep = { 0.07, 0.07, 0.065 },
	health = { 0.17, 0.76, 0.31 },
	pieceH = 38,
	tile = 16,
	tiles = 4,
	horizon = 0.56,
}
-- For other small pictures. health: a health bar's color. map: a piece of land for a small minimap.
UI.SCENE = { health = STAGE.health, map = { file = 204454, left = 0.6, right = 0.9, top = 0.5, bottom = 0.8 } }

-- Draws a dusk sky over dark ground behind everything in `scene`. Returns the sky: give it the height of the horizon.
function UI.Dusk(scene)
	local function Fade(low, high)
		local t = scene:CreateTexture(nil, "BACKGROUND")
		t:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(t, "VERTICAL", low[1], low[2], low[3], 1, high[1], high[2], high[3], 1)
		return t
	end
	local sky, ground = Fade(STAGE.haze, STAGE.sky), Fade(STAGE.deep, STAGE.ground)
	sky:SetPoint("TOPLEFT")
	sky:SetPoint("TOPRIGHT")
	ground:SetPoint("TOPLEFT", sky, "BOTTOMLEFT")
	ground:SetPoint("BOTTOMRIGHT")
	return sky
end

-- A look that copies one of the game's screens, like Retail, shows a small screen on its card: some land, your unit
-- frame top left, the minimap top right and the main bar at the bottom, all in the game's art and colors. The look
-- describes it in `card`:
--   tall    the picture height the other numbers are for. Another height scales everything
--   art     function() -> smaller unit frame art by atlas name. Without it the style's art is used
--   land    { file, left, right, top, bottom, across }: the background picture and the part to use. across: that part's
--           width divided by its height
--   frame   { style, k, x, y, unit }: the unit frame style (Theme.NamedStyle), its scale, and its distance from the corner.
--           unit: the player frame's measures, if the style has none (fields as in ShyFrames' GAME_ART)
--   map     { across, x, y, face, Alliance, Horde }: the map's width, the ring's distance from the corner, and the land in
--           it for each faction, { file, left, right, top, bottom }. face: the ring, if the look has no `minimap.face`
--   bar     { k, foot, trim, least, drop }: its scale, the space below it, how much of each gryphon may be cut off at the
--           card's edge, the fewest buttons, and how far the gryphons hang below the bar. foot is in the card's units,
--           trim and drop in the game's
local SCREEN = {
	WRAP = "CLAMPTOBLACKADDITIVE", ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask",
	FRAME = "UI-HUD-UnitFrame-%s-PortraitOn", FILL = "UI-HUD-UnitFrame-%s-PortraitOn-Bar-%s",
	ENDS = { left = "UI-HUD-ActionBar-Gryphon-Left", right = "UI-HUD-ActionBar-Gryphon-Right" },
	ROUND_MAP = { "dial", "zoomIn", "zoomOut" },   -- fields of a look's `minimap.face`
	MOST = 12,   -- buttons on a bar
	NONE = { 0, 0, 0, 0 },
	WAIT = 3,    -- seconds to wait for the files before showing the picture anyway
	POWERS = { MANA = "Mana", RAGE = "Rage", FOCUS = "Focus", ENERGY = "Energy" },
	-- Frame levels above the picture.
	LEVEL = { bar = 1, dividers = 4, ends = 5, frame = 6, map = 6 },
}

-- A look's `card`, or nil if it has none or its unit frame style isn't loaded.
function SCREEN.Of(look)
	local def = UI.LookSays("card", look)
	return def and Theme.NamedStyle("frames", def.frame.style) and def or nil
end

local function Side()
	local side = UnitFactionGroup("player")
	return not issecretvalue(side) and side or nil
end

function SCREEN.Part(g, level)
	local f = CreateFrame("Frame", nil, g)
	f:SetFrameLevel(g:GetFrameLevel() + level)
	return f
end

-- The land, cropped to the picture's shape.
function SCREEN.Land(g, land, w, h)
	local t = g:CreateTexture(nil, "BACKGROUND", nil, 2)
	t:SetAllPoints()
	t:SetTexture(land.file, nil, nil, "TRILINEAR")
	local l, r, top, bottom = land.left, land.right, land.top, land.bottom
	local shape = w / h / land.across
	if shape < 1 then
		local off = (r - l) * (1 - shape) / 2
		l, r = l + off, r - off
	else
		local off = (bottom - top) * (1 - 1 / shape) / 2
		top, bottom = top + off, bottom - off
	end
	t:SetTexCoord(l, r, top, bottom)
	g.files[land.file] = false
end

-- Your unit frame. The files in Styles\ explain the measurements.
function SCREEN.Frame(g, def, s)
	local style = Theme.NamedStyle("frames", def.frame.style)
	local own, over = def.art and def.art() or style.art, style.over
	local A = def.frame.unit
	local name = A and A.atlas or over.GAME_FRAMES.player
	A = A or over.GAME_ART[name]
	local k = def.frame.k * s
	local left, top = A.box[1], A.box[2]
	local f = SCREEN.Part(g, SCREEN.LEVEL.frame)
	f:SetSize(A.box[3] * k, A.box[4] * k)
	f:SetPoint("TOPLEFT", def.frame.x * s, -def.frame.y * s)
	g.unit = f
	local function Seat(t, x, y, w, h)
		t:SetSize(w * k, h * k)
		t:SetPoint("TOPLEFT", (x - left) * k, -(y - top) * k)
	end
	local function Piece(sub, atlas, x, y, w, h)
		local a = own[atlas]
		if not a then return nil end
		local t = f:CreateTexture(nil, "ARTWORK", nil, sub)
		t:SetTexture(a[1])
		t:SetTexCoord(a[2], a[3], a[4], a[5])
		if a[8] then t:SetVertexColor(a[8][1], a[8][2], a[8][3]) end
		w, h = w or a[6], h or a[7]
		Seat(t, x or (A.frame[1] - w) / 2, y or (A.frame[2] - h) / 2, w, h)
		g.files[a[1]] = false
		return t
	end
	local function Masked(t, atlas, x, y, w, h)
		local a = t and own[atlas]
		if not a then return end
		local mask = f:CreateMaskTexture()
		Seat(mask, x, y, w or a[6], h or a[7])
		Shy.Load.Mask(mask, a[1], SCREEN.WRAP, a[2], a[3], a[4], a[5])
		g.cuts[a[1]] = false
		t:AddMaskTexture(mask)
	end
	local ground = A.ground
	if ground then
		local t = f:CreateTexture(nil, "BACKGROUND")
		t:SetColorTexture(0, 0, 0, ground[5] or 0.5)
		Seat(t, ground[1], ground[2], ground[3], ground[4])
	end
	local kind = A.atlas or name
	Piece(0, SCREEN.FRAME:format(kind))
	local _, power = UnitPowerType("player")
	power = not issecretvalue(power) and SCREEN.POWERS[power or ""] or SCREEN.POWERS.MANA
	for id, fill in pairs({ health = "Health", power = power }) do
		local at = A[id]
		local t = Piece(1, SCREEN.FILL:format(kind, fill), at[1], at.y, at[2], at.h)
		local mask = at.mask
		if mask then Masked(t, mask[1], at[1] + mask[2], at.y - mask[3], mask.w, mask.h) end
	end
	-- Your portrait on black, below the art, whose ring covers its edge.
	local P = A.portrait
	local inset = P.inset or SCREEN.NONE
	for sub = 1, 2 do
		local t = f:CreateTexture(nil, "BACKGROUND", nil, sub)
		if sub == 1 then t:SetColorTexture(0, 0, 0, 1) else g.face = t end
		Seat(t, P[1], P[2], P[3], P[3])
		Masked(t, P[4], P[1] + inset[1], P[2] + inset[2], P[3] - inset[1] - inset[3], P[3] - inset[2] - inset[4])
	end
	if A.corner then Piece(3, A.corner[1], A.corner[2], A.corner[3]) end
end

-- The minimap in the look's ring, showing land of your faction.
function SCREEN.Map(g, def, look, s)
	local M, says = def.map, UI.LookSays("minimap", look)
	local face = M and M.face or says and says.face
	local land = M and (M[Side() or ""] or M.Alliance)
	if not (face and land) then return end
	local k = M.across / face.across * s
	local ring = face.ring
	local f = SCREEN.Part(g, SCREEN.LEVEL.map)
	f:SetSize(ring.w * k, ring.h * k)
	f:SetPoint("TOPRIGHT", -M.x * s, -M.y * s)
	g.map = f
	local t = f:CreateTexture(nil, "ARTWORK")
	t:SetSize(M.across * s, M.across * s)
	t:SetPoint("CENTER", -ring.x * k, -ring.y * k)
	t:SetTexture(land.file)
	t:SetTexCoord(land.left, land.right, land.top, land.bottom)
	g.files[land.file] = false
	local mask = f:CreateMaskTexture()
	mask:SetAllPoints(t)
	Shy.Load.Mask(mask, SCREEN.ROUND, SCREEN.WRAP)
	g.cuts[SCREEN.ROUND] = false
	t:AddMaskTexture(mask)
	local rim = f:CreateTexture(nil, "ARTWORK", nil, 1)
	rim:SetAllPoints()
	-- The buttons on the ring. `hover`: only shown under the mouse, so not here. `at`: the angle, and the distance from
	-- the map's edge.
	local function Lay(piece, art)
		local own = Shy.Slot.GameWear(piece, art, look)
		if own then g.files[own.file] = false end
	end
	Lay(rim, ring.art)
	for i, name in ipairs(SCREEN.ROUND_MAP) do
		local on = face[name]
		if on and not on.hover then
			local p = f:CreateTexture(nil, "ARTWORK", nil, 1 + i)
			Lay(p, on.day or on.up)
			p:SetSize(on.w * k, on.h * k)
			local angle, out = math.rad(on.at.angle), face.across / 2 + on.at.out
			p:SetPoint("CENTER", t, "CENTER", (math.cos(angle) * out + (on.x or 0)) * k,
				(math.sin(angle) * out + (on.y or 0)) * k)
		end
	end
end

-- The main bar with as many buttons as fit and a gryphon on each side. Behind it is the look's `slab`, or else the game's
-- bar frame and dividers.
function SCREEN.Bar(g, def, look, w, s)
	local B, S, game = def.bar, UI.LookSays("slab", look), Shy.Slot.GameBar(look)
	local ends = UI.LookSays("ends", look)
	if not (ends and (S or game)) then return end
	local k, cap = B.k * s, S and S.CAP or ends
	local side = S and S.BUTTON or game.button
	local gap = S and S.PITCH - side or game.divider.gap
	local pitch = side + gap
	local n = math.floor((w / k - 2 * (cap.w - cap.into - B.trim)) / pitch)
	n = max(B.least, min(n, SCREEN.MOST))
	local width, first, step, mid = (n * pitch - gap) * k, side / 2 * k, pitch * k, side / 2 * k
	if S then
		width, first, step = Shy.Housings.SlabBar(n, k, look)
		mid = S.MIDDLE * k
	end
	local f = SCREEN.Part(g, SCREEN.LEVEL.bar)
	f:SetSize(width, (S and S.TALL or side) * k)
	f:SetPoint("BOTTOM", 0, B.foot * s)
	g.bar, g.buttons = f, {}
	local function Wear(t, atlas)
		local own = Shy.Slot.GameWear(t, atlas, look)
		if own then g.files[own.file] = false end
		return own
	end
	if S then
		Shy.Housings.Slab(f, { { "bar", 0, width, n } }, k, look)
	else
		local own, out = UI.GamePiece(game.frame, look), game.out
		if own and own.slice then
			local nine = {}
			Shy.Slot.BarNine(nine, f, f, own, -out[1] * k, out[2] * k, out[3] * k, -out[4] * k, k)
			for _, t in ipairs(nine) do
				t:SetDesaturated(false)
				t:SetVertexColor(1, 1, 1)
			end
			g.files[own.file] = false
		elseif not own then
			-- The client's frame art. Its atlas has the nine-slice margins, which only scale with the texture.
			local t = f:CreateTexture(nil, "BACKGROUND", nil, -3)
			t:SetAtlas(game.frame)
			t:SetScale(k)
			t:SetPoint("TOPLEFT", -out[1], out[2])
			t:SetPoint("BOTTOMRIGHT", out[3], -out[4])
		end
	end
	for i = 1, n do
		local b = CreateFrame("Frame", nil, f)
		b:SetSize(side * k, side * k)
		b:SetPoint("CENTER", f, "BOTTOMLEFT", first + (i - 1) * step, mid)
		b.icon = b:CreateTexture(nil, "BACKGROUND")
		b.icon:SetAllPoints()
		b.slot = Shy.Slot.New(b, { size = side * k, hover = false, button = true, look = look, style = "native" })
		local mask = b:CreateMaskTexture()
		Shy.Slot.Follow(mask, "iconMask", b)
		b.icon:AddMaskTexture(mask)
		g.buttons[i] = b
	end
	if not S then
		local d = game.divider
		local holder = SCREEN.Part(g, SCREEN.LEVEL.dividers)
		for i = 2, n do
			local b, wide = g.buttons[i], d.width * k
			local top, foot, middle = holder:CreateTexture(nil, "ARTWORK"), holder:CreateTexture(nil, "ARTWORK"),
				holder:CreateTexture(nil, "ARTWORK")
			local a, z = Wear(top, d.top), Wear(foot, d.bottom)
			top:SetSize(wide, (a and a.height or d.width) * k)
			top:SetPoint("TOPRIGHT", b, "TOPLEFT", d.over * k, 0)
			foot:SetSize(wide, (z and z.height or d.width) * k)
			foot:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", d.over * k, 0)
			Wear(middle, d.center)
			middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
			middle:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT")
		end
	end
	local own = ends[Side() or ""] or SCREEN.ENDS
	local caps = SCREEN.Part(g, SCREEN.LEVEL.ends)
	local l, r = caps:CreateTexture(nil, "ARTWORK"), caps:CreateTexture(nil, "ARTWORK")
	Wear(l, own.left)
	Wear(r, own.right)
	l:SetSize(cap.w * k, cap.h * k)
	r:SetSize(cap.w * k, cap.h * k)
	l:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", cap.into * k, -B.drop * k)
	r:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", -cap.into * k, -B.drop * k)
end

-- Your portrait and the icons of your main bar. Runs each time the picture shows.
function SCREEN.Yours(g)
	SetPortraitTexture(g.face, "player", true)
	local at = 0
	for _, b in ipairs(g.buttons or {}) do
		local picture
		while not picture and at < SCREEN.MOST do
			at = at + 1
			picture = C_ActionBar.GetActionTexture(at)
		end
		b.icon:SetShown(picture ~= nil)
		if picture then b.icon:SetTexture(picture) end
	end
end

-- The small screen, w by h. It stays invisible until its files are loaded, so it doesn't pop in bit by bit.
function SCREEN.New(scene, look, w, h)
	local def = SCREEN.Of(look)
	local s = h / def.tall
	local g = CreateFrame("Frame", nil, scene)
	g:SetAllPoints()
	g.files, g.cuts, g.look = {}, {}, look   -- cuts: the mask files
	SCREEN.Land(g, def.land, w, h)
	SCREEN.Frame(g, def, s)
	SCREEN.Map(g, def, look, s)
	SCREEN.Bar(g, def, look, w, s)
	SCREEN.Yours(g)
	g:SetScript("OnShow", SCREEN.Yours)
	local late = 0
	local function In()
		late = late - 1
		if late <= 0 then g:SetAlpha(1) end
	end
	for file in pairs(g.files) do
		if not Shy.Load.Art(file, nil, In) then late = late + 1 end
	end
	for file in pairs(g.cuts) do
		if not Shy.Load.Art(file, SCREEN.WRAP, In) then late = late + 1 end
	end
	if late > 0 then
		g:SetAlpha(0)
		C_Timer.After(SCREEN.WAIT, function() g:SetAlpha(1) end)
	end
	return g
end

local cardSlotOpts = { size = STAGE.tile, hover = false }
local function CardSetSlots(self, key)
	self.slotKey = key
	if not self.tiles then return end
	cardSlotOpts.look, cardSlotOpts.style = self.look, key
	for _, slot in ipairs(self.tiles) do slot:Set(cardSlotOpts) end
end
local function CardSetBar(self, file)
	self.barFile = file
	for _, fill in ipairs(self.fills or {}) do
		UI.Mipped(fill, file, "REPEAT", "CLAMP")
		fill:SetHorizTile(true)
	end
end
local function CardBar(piece, pieceW, fills, y, h, color)
	local track = piece:CreateTexture(nil, "ARTWORK")
	track:SetPoint("TOPLEFT", 8, -y)
	track:SetPoint("TOPRIGHT", -8, -y)
	track:SetHeight(h)
	UI.Paint(track, C.track)
	local fill = piece:CreateTexture(nil, "ARTWORK", nil, 1)
	fill:SetPoint("TOPLEFT", track, "TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 1, 1)
	fill:SetWidth((pieceW - 18) * 0.72)
	Theme.Tint(fill, color)
	fills[#fills + 1] = fill
end
-- The panel in the picture, with its icons and bars.
local function CardHousing(card, look)
	local piece = CreateFrame("Frame", nil, card.scene)
	local pieceW = max(60, card.wide - 2 * 24)
	piece:SetSize(pieceW, STAGE.pieceH)
	piece:SetPoint("CENTER", 0, -(STAGE.tile / 2) + 2)
	-- bars: draws the frame the look has for action bars, which is usually its best.
	UI.Panel(piece, { cap = true, facets = false, line = false, brackets = 10, hud = true, bars = true, look = look, accent = card.accent,
		options = card.options })
	card.piece = piece
	local tiles = CreateFrame("Frame", nil, piece)
	tiles:SetFrameLevel(piece:GetFrameLevel() + 2)
	tiles:SetSize(STAGE.tiles * (STAGE.tile + 2) - 2, STAGE.tile)
	tiles:SetPoint("TOP", piece, "TOP", 0, STAGE.tile / 2)
	card.tiles = {}
	cardSlotOpts.look, cardSlotOpts.style = look, card.slotKey
	for i = 1, STAGE.tiles do
		local tile = CreateFrame("Frame", nil, tiles)
		tile:SetSize(STAGE.tile, STAGE.tile)
		tile:SetPoint("LEFT", (i - 1) * (STAGE.tile + 2), 0)
		card.tiles[i] = Shy.Slot.New(tile, cardSlotOpts)
	end
	-- Health, and power in the accent color.
	card.fills = {}
	CardBar(piece, pieceW, card.fills, STAGE.tile / 2 + 5, 9, STAGE.health)
	CardBar(piece, pieceW, card.fills, STAGE.tile / 2 + 16, 6, card.accent or Theme.Accent)
	card:SetBar(card.barFile)
end
-- The panel and each look's small screen are made when first needed, then kept and hidden.
local function CardSetScene(self, look)
	local worn = look or Theme.Look()
	local screens = self.screens
	local own = SCREEN.Of(worn) and worn or nil
	if own and not (screens and screens[own]) then
		screens = screens or {}
		self.screens = screens
		screens[own] = SCREEN.New(self.scene, own, self.wide, self.tall)
	end
	for key, screen in pairs(screens or {}) do screen:SetShown(key == own) end
	self.screen = own and screens[own] or nil
	if own then
		if self.piece then self.piece:Hide() end
	elseif not self.piece then
		CardHousing(self, look)
	else
		self.piece:Show()
		UI.SetLook(self.piece, look)
	end
end
local function CardSetOptions(self, options)
	if self.options == options then return end
	self.options = options
	local piece = self.piece
	if not piece then return end
	piece.shyOptions, piece.shyLook.options = options, options
	-- A slot skips a Set with the same values, and it can't see that the options changed.
	for _, slot in ipairs(self.tiles) do slot:Undress() end
end
local function CardPaint(self, on, inUse)
	self.on = on
	self.used:SetShown(inUse and true or false)
	UI.SetFill(self, on and C.row or C.bg)
	UI.SetBorder(self, (on or self.hover) and C.hot or C.border)
	UI.Ink(self.name, on and C.head or C.text)
	UI.CardShine(self, on)
end
local function CardClick(self)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	if self.shyOnClick then self.shyOnClick(self.look) end
end
local function CardEnter(self)
	self.hover = true
	UI.SetBorder(self, C.hot)
	if self.shyOnEnter then self.shyOnEnter(self.look) end
end
local function CardLeave(self)
	self.hover = false
	UI.SetBorder(self, self.on and C.hot or C.border)
	if self.shyOnLeave then self.shyOnLeave(self.look) end
end

function UI.LookCard(parent, width, look, opts)
	opts = opts or {}
	local sceneH = opts.scene or 96
	local card = CreateFrame("Button", nil, parent)
	card:SetSize(width, sceneH + (opts.short and 44 or 64))
	UI.Skin(card)
	card.look = look
	card.shyOnClick, card.shyOnEnter, card.shyOnLeave = opts.onClick, opts.onEnter, opts.onLeave
	UI.CardGlow(card)

	local scene = CreateFrame("Frame", nil, card)
	scene:SetPoint("TOPLEFT", 1, -1)
	scene:SetPoint("TOPRIGHT", -1, -1)
	scene:SetHeight(sceneH)
	scene:SetClipsChildren(true)
	UI.Dusk(scene):SetHeight(sceneH * STAGE.horizon)
	card.scene = scene
	-- Draws the card's 1px border above the picture. The picture's edge can fall between two pixels and cover it.
	local rim = CreateFrame("Frame", nil, card)
	rim:SetAllPoints()
	rim:SetFrameLevel(card:GetFrameLevel() + 20)
	for _, edge in ipairs(card.shyEdges) do edge:SetParent(rim) end

	card.wide, card.tall, card.accent, card.options = width - 2, sceneH, opts.accent, opts.options
	card.SetSlots, card.SetBar, card.SetScene, card.SetOptions = CardSetSlots, CardSetBar, CardSetScene, CardSetOptions
	card:SetBar(Shy.Skin and Shy.Skin.HatchFor(look, nil, card) or Shy.MEDIA .. "Bar")
	card:SetScene(look)

	card.name = UI.Text(card, UI.LOOK_NAMES[look], UI.TYPE.card, true)
	card.name:SetPoint("TOPLEFT", 10, -sceneH - 8)
	-- On the picture, because a long name fills its line.
	card.used = UI.CardBadge(card, scene)
	card.used:Set({ text = "In use", color = C.good })
	card.words = UI.Text(card, opts.short and UI.LOOK_SHORT[look] or UI.LOOK_WORDS[look], UI.TYPE.note, false, C.dim)
	card.words:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
	card.words:SetWidth(width - 20)
	card.words:SetWordWrap(not opts.short)
	card.words:SetJustifyH("LEFT")

	card.Paint = CardPaint
	card:SetScript("OnClick", CardClick)
	card:SetScript("OnEnter", CardEnter)
	card:SetScript("OnLeave", CardLeave)
	return card
end
