-- The Heritage look: the bronze frame of the game's login dialog, desaturated and tinted in your color, over a black
-- background. All the frame art is one of the game's atlases.
local UI, Theme = Shy.UI, Shy.Theme
local floor, max, min = math.floor, math.max, math.min

local BORDER = "UI-DiamondDialogBox-Border"
-- The atlas, in units at full size: its side, its slice margin, and where its top bar starts and ends. That bar is
-- also cut out for the line under a header and over a typing row.
local SIDE, MARGIN, BAR_TOP, BAR_FOOT = 70, 26, 4, 13
-- OUT: how far the frame is drawn past the piece. INNER: the side bars' inner edge in the art, at full size.
local OUT, INNER = 2, 12
local SIZES = { fine = 0.5, bold = 0.75 }   -- scale, by the Frame option
local CALM = 0.55                           -- the Shine's share on a piece with buttons, so they stand out more
-- VEIL: the fill's alpha is Background times this. HEAD: the strip's alpha. SHADE: the shadow under a piece.
local VEIL, HEAD, SHADE = 1.15, 0.5, 0.7
local WHITE = { 1, 1, 1 }
local BRONZE = { 0.86, 0.66, 0.40 }   -- matches the frame, for our art next to it

-- x here and below: a housing, a frame, or nil for the theme's setting.
local function Option(x, key)
	return UI.LookOption(x, key, "heritage")
end

local RING = { grey = true, fine = true, tint = function()
	if Option(nil, "color") == "game" then return BRONZE[1], BRONZE[2], BRONZE[3] end
	return Theme.Accent()
end }

local function Size(x)
	return SIZES[Option(x, "frame")] or SIZES.fine
end

-- Returns the frame's scale on a piece: smaller where its corners wouldn't fit with ROOM units between them. A bar's
-- housing (`slim`) needs no gap: scaled down much, the frame's line is under a pixel wide and looks dark.
local ROOM = 8
local function Fitted(x, w, tall)
	local room = (x and x.slim) and 0 or ROOM
	return min(Size(x), (min(w, tall) + 2 * OUT - room) / (2 * MARGIN))
end

-- Alpha of the second, additive copy of the frame that makes it shine.
local function Shine(x)
	if Option(x, "color") == "game" then return 0 end
	return Option(x, "shine") / 100
end

-- Pass UI.LookAccent's function as it is: Theme.Tint only applies a gradient to Theme.Accent itself.
local function Wear(x, t, a, accent)
	local game = Option(x, "color") == "game"
	t:SetDesaturated(not game)
	Theme.Tint(t, game and WHITE or accent, a)
end

-- Crops a texture to the border's top bar, between its corners. Run it again after UI.LookWear sets the file.
local function Coords(t)
	local info = C_Texture.GetAtlasInfo(BORDER)
	if not info then return end
	local l, r, top, bottom = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
	t:SetTexCoord(l + (r - l) * MARGIN / SIDE, r - (r - l) * MARGIN / SIDE, top + (bottom - top) * BAR_TOP / SIDE, top + (bottom - top) * BAR_FOOT / SIDE)
end

local function Bar(t)
	local info = C_Texture.GetAtlasInfo(BORDER)
	if not info then return end
	UI.LookWear(t, info.file or info.filename)
	Coords(t)
end

-- The atlas tiles its sides, which repeats visibly on a small piece. Setting the atlas resets this.
local function Stretch(t)
	t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched)
end

-- The bars that replace a header's line.
local rails = setmetatable({}, { __mode = "k" })   -- bar -> { line, whether it's the shine, owner }

local function Rail(t, line, owner)
	local half = (BAR_FOOT - BAR_TOP) * Size(owner) / 2
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", line, "LEFT", 0, half)
	t:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, -half)
end

local function Relay(t, rail)
	local line, lit, owner = rail[1], rail[2], rail[3]
	Rail(t, line, owner)
	Coords(t)
	local shine = Shine(owner)
	Wear(owner, t, lit and shine or 1, UI.LookAccent(owner))
	if lit then t:SetAlpha(shine > 0 and 1 or 0) end
end

local function Line(owner, line)
	local bar = owner:CreateTexture(nil, "ARTWORK", nil, 0)
	local lit = owner:CreateTexture(nil, "ARTWORK", nil, 1)
	lit:SetBlendMode("ADD")
	for _, t in ipairs({ bar, lit }) do
		Bar(t)
		rails[t] = { line, t == lit, owner }
		Relay(t, rails[t])
	end
	return { bar, lit }, function()
		Relay(bar, rails[bar])
		Relay(lit, rails[lit])
	end
end

local function Build(_, kit)
	local owner = kit.owner
	local function Tex(name, layer, sublevel)
		return kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
	end
	-- The frame and its shine, then the same for the bar over a typing row.
	local frame, lit = Tex("heritageFrame", "ARTWORK", 2), Tex("heritageLit", "ARTWORK", 3)
	lit:SetBlendMode("ADD")
	for _, t in ipairs({ frame, lit }) do
		UI.LookWear(t, { atlas = BORDER })
		Stretch(t)
	end
	local foot, footLit = Tex("heritageFoot", "ARTWORK", 0), Tex("heritageFootLit", "ARTWORK", 1)
	footLit:SetBlendMode("ADD")
	Bar(foot)
	Bar(footLit)
end

-- Updates the header bars on this housing's owner.
local function Lines(h)
	for t, rail in pairs(rails) do
		if rail[3] == h.owner then Relay(t, rail) end
	end
end

local function Dress(h)
	h.heritageFrame:Show()
	Stretch(h.heritageFrame)
	Stretch(h.heritageLit)
	local accent = UI.LookAccent(h)
	Wear(h, h.heritageFrame, 1, accent)
	Wear(h, h.heritageFoot, 1, accent)
	Lines(h)
end

local function Fit(h, g)
	local s = max(0.1, Fitted(h, g.w, g.tall))
	local to, inset = g.to, g.inset
	for _, t in ipairs({ h.heritageFrame, h.heritageLit }) do
		Stretch(t)
		t:SetScale(s)
		t:ClearAllPoints()
		t:SetPoint("TOPLEFT", to, "TOPLEFT", (inset[1] - OUT) / s, (-inset[2] + OUT) / s)
		t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", (-inset[3] + OUT) / s, (inset[4] - OUT) / s)
	end
	local accent = UI.LookAccent(h)
	local shine = Shine(h) * ((g.content and (g.head or 0) == 0) and CALM or 1)
	Wear(h, h.heritageLit, shine, accent)
	h.heritageLit:SetShown(shine > 0)
	-- The bar over a typing row, between the side bars.
	local foot = g.foot or 0
	local floored = foot > 0
	if floored then
		local inner, half = INNER * s - OUT, (BAR_FOOT - BAR_TOP) * s / 2
		for _, t in ipairs({ h.heritageFoot, h.heritageFootLit }) do
			Coords(t)
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", to, "BOTTOMLEFT", inset[1] + inner, inset[4] + foot + half)
			t:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", -inset[3] - inner, inset[4] + foot - half)
		end
		Wear(h, h.heritageFootLit, shine, accent)
	end
	h.heritageFoot:SetShown(floored)
	h.heritageFootLit:SetShown(floored and shine > 0)
end

UI.LookKind("heritage", {
	name = "Heritage",
	docks = "ornate",
	divider = { lines = { { -1, RING.tint, 0.55 }, { 1, RING.tint, 0.55 } }, fade = 0.35 },
	strength = 95,
	words = "The game's bronze frame, in your color.",
	short = "The game's frame, recolored",
	options = {
		{ key = "color", label = "Color", kind = "choice", default = "yours", desc = "The frame in your color, or in the game's bronze.",
			choices = { { value = "yours", text = "Your color" }, { value = "game", text = "Bronze" } } },
		{ key = "shine", label = "Shine", kind = "slider", min = 0, max = 100, step = 5, default = 55,
			desc = "How brightly the metal catches the light." },
		{ key = "frame", label = "Frame", kind = "choice", default = "fine", desc = "How heavy the frame is.",
			choices = { { value = "fine", text = "Fine" }, { value = "bold", text = "Bold" } } },
	},
	density = function(a) return 1 - (1 - UI.LookArt.SHADE_MID * SHADE) * (1 - min(1, a * VEIL)) end,
	fill = function(_, _, _, a) return 0, 0, 0, a end,
	strip = function(_, _, _, a) return 0, 0, 0, a * HEAD, false end,
	toneFill = function(r, g, b) return UI.LookBlend(r, g, b, 0, 0, 0, 0.5) end,
	shade = SHADE,
	inset = 2,
	thick = 5,
	ring = function() return UI.LookRingFiles(Shy.MEDIA .. "RingHeritage", RING) end,
	border = function(h)
		local owner = h and h.owner
		if not owner then return 4 end
		local told = h.told
		local w, tall
		if told then w, tall = told[1], told[2] else w, tall = owner:GetWidth(), owner:GetHeight() end
		if not w or w <= 0 or issecretvalue(w) then return 4 end
		return max(2, INNER * max(0.1, Fitted(h, w, tall)) - OUT)
	end,
	rims = false,
	tail = function(h)
		local size = Option(h, "frame") == "bold" and "Bold" or "Fine"
		return "Heritage" .. size, { { layer = "Frame", color = Option(h, "color") == "game" and BRONZE or UI.LookAccent(h) } }
	end,
	edge = { "heritageFrame", "heritageLit", "heritageFoot", "heritageFootLit" },
	bar = "classic",
	slot = "band",
	ground = "bronze",
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})

-- Buttons: the game's red button, cut into nine slices so its rim is the same width at any size, then desaturated,
-- tinted and shined like the frame.
do
local RED = "128-RedButton"
local WHITE_EDGE = { 1, 1, 1 }
-- EDGE: the rim's width in the art, in texels. RIM: its width on a button, in units. GLOW: the highlight's alpha under
-- the mouse, and at rest on the primary button.
local HERITAGE_KEY = { EDGE = 32, RIM = 5, GLOW = { LIT = 0.6, PRIME = 0.3 } }
local Cut = UI.AtlasCut
-- parts: slices 1 to 9 row by row, 10 to 18 the same again for the shine, 19 the highlight.
local function HeritageMark(f, lit, down, primary)
	local parts = f.heritageButton
	local w, h = f:GetSize()
	if issecretvalue(w) or issecretvalue(h) or not (w and h) or w <= 0 or h <= 0 then return end
	local left, right = C_Texture.GetAtlasInfo(RED .. "-Left"), C_Texture.GetAtlasInfo(RED .. "-Right")
	if not (left and right and left.height > 0 and left.width > 0 and right.width > 0) then return end
	local game = Option(nil, "color") == "game"
	local shine = Shine(nil)
	local off = f.dimmed or (f.IsEnabled and not f:IsEnabled())
	-- Pressed: the art turned 180 degrees, so the light comes from below. The game's pressed art can't be sliced: its
	-- face is shifted.
	local state = off and "-Disabled" or ""
	local turned = down and not off
	local K = HERITAGE_KEY
	local rim = min(K.RIM, h * K.EDGE / left.height, w / 2, h / 2)
	-- Only on a change: a texture anchored again has no position until the next frame, and a gradient tint would flash
	-- as one flat color.
	if parts.rim ~= rim then
		parts.rim = rim
		-- Anchored to the nearest edge, so a resize keeps the rim's width.
		local xs = { { "LEFT", 0 }, { "LEFT", rim }, { "RIGHT", -rim }, { "RIGHT", 0 } }
		local ys = { { "TOP", 0 }, { "TOP", -rim }, { "BOTTOM", rim }, { "BOTTOM", 0 } }
		for i = 1, 18 do
			local at = (i - 1) % 9
			local row, col = floor(at / 3) + 1, at % 3 + 1
			local x0, x1, y0, y1 = xs[col], xs[col + 1], ys[row], ys[row + 1]
			local t = parts[i]
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", f, y0[1] .. x0[1], x0[2], y0[2])
			t:SetPoint("BOTTOMRIGHT", f, y1[1] .. x1[1], x1[2], y1[2])
		end
	end
	if parts.state ~= state or parts.turned ~= turned then
		parts.state, parts.turned = state, turned
		local ev = K.EDGE / left.height
		local cols = {   -- { atlas, left, right }
			{ RED .. "-Left" .. state, 0, K.EDGE / left.width },
			{ "_" .. RED .. "-Center" .. state, 0, 1 },
			{ RED .. "-Right" .. state, 1 - K.EDGE / right.width, 1 },
		}
		local rows = { { 0, ev }, { ev, 1 - ev }, { 1 - ev, 1 } }
		for i = 1, 18 do
			local at = (i - 1) % 9
			local col, row = at % 3 + 1, floor(at / 3) + 1
			if turned then
				-- The opposite slice, mirrored both ways.
				local c, v = cols[4 - col], rows[4 - row]
				parts[i].shyCut = Cut(parts[i], c[1], c[3], c[2], v[2], v[1])
			else
				local c, v = cols[col], rows[row]
				parts[i].shyCut = Cut(parts[i], c[1], c[2], c[3], v[1], v[2])
			end
		end
	end
	local glow = parts[19]
	if parts.game ~= game then
		parts.game = game
		for i = 1, 19 do parts[i]:SetDesaturated(not game) end
	end
	local accent = UI.LookAccent(f)
	for i = 1, 18 do
		local t, added = parts[i], i > 9
		Theme.Tint(t, game and WHITE_EDGE or accent, added and shine * (primary and 1.3 or 1) or 1)
		-- When a gradient ends, Theme.Tint sets the file again, which resets the texcoords.
		local uv = t.shyUV
		if uv then t:SetTexCoord(uv[1], uv[2], uv[3], uv[4]) end
		t:SetShown(t.shyCut and (not added or shine > 0))
	end
	Theme.Tint(glow, game and WHITE_EDGE or accent, 1)
	glow:Show()
	UI.KeyFade(glow, off and 0 or lit and K.GLOW.LIT or (primary and not down) and K.GLOW.PRIME or 0)
end
UI.KEY_MAKES.heritage = { edge = { UI.KEY_EDGE, UI.KEY_SLICE }, own = true,
	build = function(f)
		local parts = {}
		for i = 1, 18 do
			parts[i] = f:CreateTexture(nil, "BACKGROUND", nil, i <= 9 and 1 or 2)
			if i > 9 then parts[i]:SetBlendMode("ADD") end
		end
		for i = 1, 18 do parts[i]:SetHorizTile(false) end
		local glow = f:CreateTexture(nil, "ARTWORK", nil, 0)
		glow:SetAtlas(RED .. "-Highlight")
		glow:SetAllPoints()
		glow:SetBlendMode("ADD")
		glow:SetAlpha(0)   -- else it flashes at full for a frame
		parts[19] = glow
		f.heritageButton = parts
		return parts
	end,
	mark = HeritageMark }
end
