-- Shy.UI's panels: UI.Panel and its accent, wash, glass and look, and the look's card (UI.LookCard).
-- (A part of Shy.UI: what it shares with the others comes and goes through ns.ui. UI.lua says what each holds.)

local _, ns = ...
local P = ns.ui
local UI, Theme, C, max, min = Shy.UI, Shy.Theme, Shy.UI.colors, math.max, math.min
local BRACKETS, Cap, Color, Flare, Kin, Ramp, flares = P.BRACKETS, P.Cap, P.Color, P.Flare, P.Kin, P.Ramp, P.flares
local looked = P.looked

-- A UI.Panel's housing, dressed in `look`, or in the theme's when nil (and again whenever that changes);
-- false: in none, as a piece standing inside another housing (a card docked in a deck).
-- A housing's own accent in place of the theme's, for what it means (a chat bubble's yell, in yell red): every part
-- of its look that wears your color wears this one instead, in every look (a galaxy's halo and glow, a grove's gems
-- and leaves, the terminal's phosphor, a leather's neon and stitching), and it is dressed again at once. A table
-- of r, g, b (kept: asking again for the same one changes nothing), or nil for the theme's again.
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
	-- What took the accent as it was made (the brackets, a look's own line and trim) wears the new one, and what
	-- asks for it through a function of its own asks again (Theme.Rewear).
	if f.shyHousing then
		for _, region in ipairs(f.shyHousing) do Theme.Rewear(region, was, accent or Theme.Accent) end
	end
	-- The line under the header: one color, or the theme's ramp (Ramp); a look's flare over it.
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

-- A wash of a meaning color over the whole of a piece, its content too: a state anyone tells at a glance (the quest
-- card while you've taken a step out of your guide's order). A frame of its own over the piece's, taking no clicks.
-- nil takes it away. Asking again for the color it has changes nothing.
local WASH = { alpha = 0.15, over = 30 }   -- how strong; how many frame levels over the piece it lies
function UI.SetWash(f, color, alpha)
	local wash = f.shyWash
	if not color then
		if wash then wash:Hide() end
		return
	end
	if not wash then
		wash = CreateFrame("Frame", nil, f)
		wash:SetAllPoints()
		wash:EnableMouse(false)
		wash.fill = wash:CreateTexture(nil, "OVERLAY")
		wash.fill:SetAllPoints()
		f.shyWash = wash
	end
	wash:SetFrameLevel(f:GetFrameLevel() + WASH.over)
	if wash.color ~= color or wash.alpha ~= alpha then
		wash.color, wash.alpha = color, alpha
		Theme.Paint(wash.fill, color, alpha or WASH.alpha)
	end
	wash:Show()
end

function UI.SetLook(f, look)
	local h = f.shyLook
	if not h then return end
	f.shyLookFixed = look
	looked[f] = look == nil and Kin.PanelDress or nil
	Kin.PanelDress(f)
end

-- A piece's own background strength, in place of the family's Background setting. For a UI.Panel made with `hud`.
--   UI.SetGlass(f, percent)   0 to 100; nil: the Background setting's again
--   UI.Glass(f)               its own percent, nil while it follows the setting
--   UI.GlassThin(f)           true while its ground is too thin to carry small words: its owner outlines them
-- From 1 to 100 its ground is painted at that strength and its frame stays whole. At 0 it is clear: no ground, no
-- frame, nothing of its look. Only what it holds is drawn. One repaint per change, nothing per frame.
UI.GLASS_THIN = 40   -- percent: under it small words are outlined
function UI.SetGlass(f, percent)
	if percent ~= nil then percent = max(0, min(100, percent)) end
	if f.shyGlassAt == percent then return end
	local was = f.shyGlassAt
	f.shyGlassAt, f.shyGlass = percent, percent and percent / 100 or nil
	local h = f.shyLook
	if not h then return end
	if percent == 0 then
		-- Clear: the look is taken off (every region of it put away) and the forged edge with it.
		f.shyGlassLook = f.shyLookFixed
		UI.SetLook(f, false)
		f.shyEdge:Hide()
	elseif was == 0 then
		-- (Dressed again in the look it had: the dress shows the edge where that look wears it.)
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
	-- (One read at a glance keeps a ground no clearer than UI.GROUND.read.)
	if a > 0 and f.shyLook and f.shyLook.read then return false end
	return a * 100 < UI.GLASS_THIN
end
-- A panel dressed in its look (the one it is fixed to, else the theme's). One function for every panel, and one list
-- of what it is dressed with a panel, filled in place: a theme change dresses many.
function Kin.PanelDress(f)
	local h = f.shyLook
	local wear = f.shyLookFixed
	if wear == nil then wear = Theme.Look() end
	local p = f.shyDressWith or {}
	f.shyDressWith = p
	p.fill, p.fitTo, p.fitInset, p.forged, p.metal = f.shyBg, h.fitTo, h.fitInset, h.forged, f.shyMetal or Theme.skin.metal
	-- (A header put away, UI.PanelHead, stays so: its gloss isn't shown again.)
	p.gloss, p.line, p.strip = not f.shyHeadless and f.shyGloss or nil, f.shyLine, f.shyStrip
	UI.LookDress(h, wear, p)
	UI.PlaceBody(f)   -- its content clear of this look's work round the edge (UI.Body)
	-- (The head's ground goes where the fill goes: a look laying its own ground puts both away.)
	if f.shyHeadBack then f.shyHeadBack:SetAlpha(f.shyBg:GetAlpha()) end
	UI.SetFill(f, f.shyFill)
	if f.shyStrip then
		-- The strip by look (UI.LookStrip), at the look's alpha for a solid strip (a window's as it is).
		local strip = f.shyStripColor
		-- Kept on the panel too: what its tabs' words stand on (UI.Tabs).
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

-- A housing in the theme's look, dressed again as the theme changes: in turns when in sight, else as it comes into
-- sight (a shut window as it opens). Dressed whole for another look or its options, else its art given back and fitted.
local function Redress(f)
	Shy.Turns.Drop(Redress, f)
	local dress, h = looked[f], f.shyLook
	if not (dress and h and h.owed) then return end
	h.owed = nil
	-- (Same look, same colors and font: only the words' effect changed, and nothing of the housing's.)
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
		-- Every region of the housing (not the content): the faded HUD's watch fades these alone.
		local house = {}
		f.shyHousing = house
		Shy.Skin.NewHome()
		local function House(region)
			house[#house + 1] = region
			return region
		end
		-- A sample's own accent (a preset's card), worn by its brackets, its line and its look's parts: always a
		-- function, as Theme.Accent is (a look may call it).
		local accent = opts.accent
		if type(accent) == "table" then
			local c = accent
			accent = function() return c[1], c[2], c[3] end
		end
		f.shyAccent = accent
		-- Its own look options too (a preset's), read by its look through UI.LookOption.
		f.shyOptions = opts.options
		-- A window, not a piece on screen (a look may frame the two apart: the native look frames windows alone).
		f.shyWindow = opts.window and true or nil
		-- A piece on screen during play, and a window, wears the theme's look: its fill, strip and gloss stand a
		-- few sublevels up, leaving the shade and the halo room under them (BACKGROUND -8 and -7, the sky, sheen
		-- and foot -5 to -3). looks = false: an inner piece, none; looks = { to, inset }: fitted to that rect.
		local looks = opts.looks ~= false and (opts.hud or opts.cap or opts.look or opts.window or opts.looks) and true or false
		local forged = {}   -- the regions of the forged make alone
		f.shyBg = House(f:CreateTexture(nil, "BACKGROUND", nil, looks and -6 or -8))
		f.shyBg:SetAllPoints()
		f.shyEdge = House(f:CreateTexture(nil, "BORDER"))
		f.shyEdge:SetAllPoints()
		UI.Mipped(f.shyEdge, UI.EDGE)
		f.shyEdge:SetTextureSliceMargins(UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE, UI.EDGE_SLICE)
		forged[#forged + 1] = f.shyEdge
		local top = 2   -- the title strip starts inside the edge
		-- A console piece's `title` is its whole header height, so the strip is that less the edge.
		local strip = opts.title and (opts.cap and opts.title - top or opts.title)
		local brackets = opts.brackets
		if opts.cap then
			f.shyCap = {}   -- always empty: a header has no cap art over it
			-- A console piece has brackets only when it has a title.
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
			-- Its middle (UI.OnHead): a piece on screen keeps a console piece's lip, a window a window's (opts.lip: UI.Head's).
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
			-- The forged make's edge is a frame's nine slice too: drawn crisp with the look's own (Kin.Lay), its
			-- strip and line inside it on the same pixels (UI.HeadLay).
			if not fit then
				Kin.art[f.shyEdge] = { UI.EDGE, nil, nil, UI.EDGE_SLICE }
				Kin.Lay(f.shyLook, f.shyEdge, 0)
			end
			-- (A piece that can't be measured tells its size: { w, tall, per }, UI.LookTell.)
			f.shyLook.told = opts.told
			UI.HeadParts(f.shyLook, { strip = f.shyStrip, line = f.shyLine, to = f, rim = top, height = strip or 0 })
			-- Under the strip, the head's own ground at the fill's sublevel (UI.SetFill paints it): in a look whose strip
			-- lets the plate show, the head stays as solid as the frame whatever the Background. (Where it meets the fill
			-- the two are one color, so neither lies over the other.)
			if f.shyStrip then
				f.shyHeadBack = House(f:CreateTexture(nil, "BACKGROUND", nil, -6))
				f.shyHeadBack:SetAllPoints(f.shyStrip)
			end
			f.shyLook.mini = opts.mini == true   -- the look's mini border (its own simpler, smaller make: h.mini)
			-- A bar's housing (h.slim): long, and barely taller than a frame's corners. A look whose frame is sized by
			-- the piece keeps it whole on one while its corners fit at all (Heritage).
			f.shyLook.slim = opts.slim == true
			-- A row of icons on a frame's edge (h.row): a look whose nameplates wear a make of their own wears it here
			-- too (Native: its small line, as a plate's).
			f.shyLook.row = opts.row == true
			f.shyLook.tip = opts.tip == true   -- a hover's (a look may wear its tooltip's make: Native, the game's own)
			f.shyLook.read = opts.read == true   -- read at a glance over the world: its ground no clearer than UI.GROUND.read
			-- What the piece is, for a look that houses pieces by what they are ("meter", "chat", "tracker", "tool"...),
			-- and whether it asked for the tooltip's fill: a notice, housed as a hover is.
			f.shyLook.is = opts.is
			f.shyLook.notice = opts.fill ~= nil and opts.fill == UI.colors.tip
			if strip then
				local lip = (opts.cap or opts.hud) and UI.HEAD.piece.lip or UI.HEAD.window.lip
				f.shyLook.headStripTop = top
				f.shyLook.headStripH = strip
				f.shyLook.headStripH0, f.shyLook.headLip = strip, lip   -- (as made: UI.HeadFit grows it from there)
				f.shyLook.headLine = top + strip
				f.shyLook.headTo = f
				f.shyLook.headY = UI.HeadMiddle(top, strip, lip)
			end
			f.shyLook.forged = forged
			f.shyLook.brackets = f.shyBrackets   -- (the forged make's corner accents: UI.LookCorners)
			-- A window: no shade or glass round it, its ground at the Background itself rather than through the look's curve.
			f.shyLook.solid = not (opts.hud or opts.cap or opts.glazed)
			f.shyLook.cap = opts.cap and true or nil   -- a housing (the console's deck behind the bars): a look may ground it
			f.shyLook.bars = opts.bars and true or nil   -- the action bars' own housing: a look may frame it as the game's bars
			-- (`fill`: the fill's own inset in the panel's rect, when it goes with the look's: a housing standing past it.)
			if fit then f.shyLook.fitTo, f.shyLook.fitInset = f, fit.fill or { 0, 0, 0, 0 } end
			-- Its head (the zones, UI.LOOK_ZONES): its strip down to its line's foot; a look fitted elsewhere says its own.
			f.shyLook.zoneHead = (fit and fit.head) or (strip and not fit and top + strip + UI.LINE) or 0
		end
	end
	-- A window's ground and a piece's are the one Background setting's (a plain plate's, a card's, stay solid).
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

-- A look's card (the setup window's Theme page, the hub): a scene of dusk sky over dark ground with a
-- housing of that look standing in it, a row of cooldowns riding its top edge and two bars in it (the
-- vessel's silhouette, in the real art at true size), its name and its sentence under. The housing is a
-- UI.Panel in the look, so it carries the accent and the Background strength as the real ones do.
--   UI.LookCard(parent, width, look, { onClick(look), onEnter(look), onLeave(look), scene = height, accent = color })
--   (accent: a color or a function giving one, the card's own: a preset shown in its color while another is worn;
--   options: its look's options, the card's own, read through UI.LookOption)
--   card:Paint(on, inUse)   lit when picked; "in use" at its corner for the look the theme wears
-- The theme cards' scene: its world's colors, and the pieces standing in it.
local STAGE = { badgeIn = 6, badgeLevel = 10,
	sky = { 0.20, 0.26, 0.36 },
	haze = { 0.44, 0.40, 0.36 },
	ground = { 0.17, 0.17, 0.13 },
	deep = { 0.07, 0.07, 0.065 },
	health = { 0.17, 0.76, 0.31 },
	pieceH = 38,
	tile = 16,
	tiles = 4,
}
-- The scene's colors, for whoever draws a housing standing in the same world (the theme chooser's preview).
UI.SCENE = { sky = STAGE.sky, haze = STAGE.haze, ground = STAGE.ground, deep = STAGE.deep, health = STAGE.health }

local cardSlotOpts = { size = STAGE.tile, hover = false }
local function CardSetSlots(self, key)
	cardSlotOpts.look, cardSlotOpts.style = self.look, key
	for _, slot in ipairs(self.tiles) do slot:Set(cardSlotOpts) end
end
local function CardSetBar(self, file)
	for _, fill in ipairs(self.fills) do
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
local function CardPaint(self, on, inUse)
	self.on = on
	self.used:SetShown(inUse and true or false)
	UI.SetFill(self, on and C.row or C.bg)
	UI.SetBorder(self, (on or self.hover) and C.hot or C.border)
	UI.Ink(self.name, on and C.head or C.text)
	self.glow:SetShown(on and true or false)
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
	-- Its sentence under the name, or on a narrow card its few words on one line (opts.short).
	card:SetSize(width, sceneH + (opts.short and 44 or 64))
	UI.Skin(card)
	card.look = look
	card.shyOnClick, card.shyOnEnter, card.shyOnLeave = opts.onClick, opts.onEnter, opts.onLeave
	card.glow = card:CreateTexture(nil, "BORDER", nil, -1)
	card.glow:SetTexture(Shy.MEDIA .. "Glow")
	card.glow:SetTextureSliceMargins(24, 24, 24, 24)
	card.glow:SetPoint("TOPLEFT", -3, 3)
	card.glow:SetPoint("BOTTOMRIGHT", 3, -3)
	Theme.Tint(card.glow, C.hot, 0.6)
	card.glow:Hide()

	-- The scene: sky to a hazy horizon, then the ground falling dark; the world the housing stands over.
	local scene = CreateFrame("Frame", nil, card)
	scene:SetPoint("TOPLEFT", 1, -1)
	scene:SetPoint("TOPRIGHT", -1, -1)
	scene:SetHeight(sceneH)
	scene:SetClipsChildren(true)
	local sky = scene:CreateTexture(nil, "BACKGROUND")
	sky:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(sky, "VERTICAL", STAGE.haze[1], STAGE.haze[2], STAGE.haze[3], 1, STAGE.sky[1], STAGE.sky[2], STAGE.sky[3], 1)
	sky:SetPoint("TOPLEFT")
	sky:SetPoint("TOPRIGHT")
	sky:SetHeight(sceneH * 0.56)
	local ground = scene:CreateTexture(nil, "BACKGROUND")
	ground:SetColorTexture(1, 1, 1, 1)
	Shy.Gradient(ground, "VERTICAL", STAGE.deep[1], STAGE.deep[2], STAGE.deep[3], 1, STAGE.ground[1], STAGE.ground[2], STAGE.ground[3], 1)
	ground:SetPoint("TOPLEFT", sky, "BOTTOMLEFT")
	ground:SetPoint("BOTTOMRIGHT")
	card.scene = scene
	-- The card's hairline stands over the scene and everything in it: under them, the scene (a frame, a unit in)
	-- covered its edge wherever that unit lands between two pixels.
	local rim = CreateFrame("Frame", nil, card)
	rim:SetAllPoints()
	rim:SetFrameLevel(card:GetFrameLevel() + 20)
	for _, edge in ipairs(card.shyEdges) do edge:SetParent(rim) end

	-- The housing, a little under the scene's middle, with the row of cooldowns riding its top edge.
	local piece = CreateFrame("Frame", nil, scene)
	local pieceW = max(60, width - 2 - 2 * 24)
	piece:SetSize(pieceW, STAGE.pieceH)
	piece:SetPoint("CENTER", 0, -(STAGE.tile / 2) + 2)
	-- (In the bars' housing's own make, `bars`: the look's best frame on show. The game's look frames it as the game's bars.)
	UI.Panel(piece, { cap = true, facets = false, line = false, brackets = 10, hud = true, bars = true, look = look, accent = opts.accent,
		options = opts.options })
	card.piece = piece
	local tiles = CreateFrame("Frame", nil, piece)
	tiles:SetFrameLevel(piece:GetFrameLevel() + 2)
	tiles:SetSize(STAGE.tiles * (STAGE.tile + 2) - 2, STAGE.tile)
	tiles:SetPoint("TOP", piece, "TOP", 0, STAGE.tile / 2)
	-- Real slots, in the card's look: they wear the finish the look gives (card:SetSlots(key) another: the one picked).
	card.tiles = {}
	cardSlotOpts.look, cardSlotOpts.style = look, nil
	for i = 1, STAGE.tiles do
		local tile = CreateFrame("Frame", nil, tiles)
		tile:SetSize(STAGE.tile, STAGE.tile)
		tile:SetPoint("LEFT", (i - 1) * (STAGE.tile + 2), 0)
		card.tiles[i] = Shy.Slot.New(tile, cardSlotOpts)
	end
	card.SetSlots = CardSetSlots
	-- Two bars in the housing, in its block: health, then power in your color, filled as the look's bars are
	-- (card:SetBar(file) fills them with another design: the one picked).
	card.fills = {}
	CardBar(piece, pieceW, card.fills, STAGE.tile / 2 + 5, 9, STAGE.health)
	CardBar(piece, pieceW, card.fills, STAGE.tile / 2 + 16, 6, opts.accent or Theme.Accent)
	card.SetBar = CardSetBar
	card:SetBar(Shy.Skin and Shy.Skin.HatchFor(look) or Shy.MEDIA .. "Bar")

	card.name = UI.Text(card, UI.LOOK_NAMES[look], UI.TYPE.card, true)
	card.name:SetPoint("TOPLEFT", 10, -sceneH - 8)
	-- "In use" on the picture's corner, a badge over it: never on the name's line, which a long name fills.
	card.used = UI.Badge(card)
	card.used:SetFrameLevel(card:GetFrameLevel() + STAGE.badgeLevel)
	card.used:SetPoint("TOPRIGHT", scene, "TOPRIGHT", -STAGE.badgeIn, -STAGE.badgeIn)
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
