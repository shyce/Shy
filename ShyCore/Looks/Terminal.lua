-- The terminal look: every housing a dark screen. Glyph rain falls behind what it holds (two layers of glyph
-- columns, each falling at its own speed; the Rain option stills it or puts it away), scanlines over it, a thin line
-- of phosphor round its edge with its glow; under a head a stream of small glyphs with a scan running along it.
-- Its icons sit in phosphor frames over wells with a little rain in them; its bars are lit phosphor. All of it in
-- your color, added to the dark: light on a screen.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend

-- The screen the fill leans to (by TONE), and how much further the strip leans (STRIP).
local TONE, STRIP = 0.9, 0.5
local SLAB = UI.LookSlab
-- The screen's color and the hover's phosphor as the Terminal preset wears them, each moving with your color
-- (Theme.Kin): a screen of your color's own dark.
local KIN = { screen = { 0.008, 0.022, 0.012 }, hover = { 0.55, 1, 0.65 } }
local kins = setmetatable({}, { __mode = "k" })   -- an accent -> its colors
local function Kin(accent)
	accent = accent or Theme.Accent
	local set = kins[accent]
	if not set then
		set = {}
		for name, color in pairs(KIN) do set[name] = Theme.Kin(color, "terminal", accent) end
		kins[accent] = set
	end
	return set
end
-- The fill (and the strip) leaning to the screen, as a piece's accent has it.
local function Screen(r, g, b, k, h)
	local sr, sg, sb = Kin(UI.LookAccent(h)).screen()
	return Blend(r, g, b, sr, sg, sb, k)
end
-- The measures (units): the rain's tile W x TALL, its layers falling at SPEED units a second, each at LAYER of the
-- rain's strength (RAIN by the option); the scanlines a SCAN-texel tile a texel a pixel at SCAN_A; the edge a nine
-- slice (EDGE_SLICE) at EDGE_A; a head's line: the stream STREAM long, BAND tall, at STREAM_A, its scan BEAM long
-- running BEAM_SPEED units a second; a button's glow a nine slice (KEY_SLICE), at KEY_REST at rest and KEY_LIT under
-- the mouse or on the one to press, that one's face KEY_DYE your color. The rain falls and the scans run FPS times a
-- second (the game can't scroll a texture itself), only on what is shown.
local M = {
	W = 96, TALL = 192, SPEED = { 6, 10 }, LAYER = { 1, 0.55 }, RAIN = { falling = 0.55, still = 0.55, off = 0 },
	SCAN = 64, SCAN_A = 0.22, EDGE_SLICE = 8, EDGE_A = 0.55,
	STREAM = 64, BAND = 6, STREAM_A = 0.6, BEAM = 32, BEAM_SPEED = 70,
	KEY_SLICE = 5, KEY_REST = 0.4, KEY_LIT = 0.8, KEY_DYE = 0.5, FPS = 24,
}

local function Option(x, key)
	return UI.LookOption(x, key, "terminal")
end

local function Rain(x)
	return M.RAIN[Option(x, "rain")] and Option(x, "rain") or "falling"
end

-- How far the rain and the scanlines follow the Background, on a window as on a piece.
local function Through()
	return UI.LookThrough("terminal")
end

-- ------------------------------------------------------------------ the rain falling
local falling = setmetatable({}, { __mode = "k" })   -- housing -> true, while its rain falls
local clock = CreateFrame("Frame")
local hooked = setmetatable({}, { __mode = "k" })    -- owner -> true once its showing wakes the clock

-- Where each layer has fallen to: its offset kept within one tile (the rain repeats, so it looks the same), as the
-- game refuses a texture coordinate far out of range.
local function LayRain(h, t)
	local w, tall, u = h.terminalW or 0, h.terminalTall or 0, h.terminalU or 0
	for i, region in ipairs(h.terminalRain) do
		local v = (h.terminalV[i] - (t and t * M.SPEED[i] / M.TALL or 0)) % 1
		local x = (u + i * 0.37) % 1
		region:SetTexCoord(x, x + w / M.W, v, v + (tall - 2) / M.TALL)
	end
end

-- A head's scan: where it is on its line is the time's, never a slide begun anew. Showing the line again, laying it
-- again or a new width can't send it back to the start. It runs from the line's left end to its right, fading in
-- as it sets out and out as it gets there, inside the line.
local scans = setmetatable({}, { __mode = "k" })     -- a line's set -> true
local function LayScan(set, t)
	local line, beam = set.line, set.beam
	local w = line:GetWidth()
	if not w or issecretvalue(w) or w <= M.BEAM then
		beam:SetAlpha(0)
		return
	end
	if w ~= set.wide then
		set.wide = w
		set.stream:SetTexCoord(0, w / M.STREAM, 0, 1)
	end
	local span = w - M.BEAM
	local along = ((t * M.BEAM_SPEED + set.seed) % span) / span
	beam:ClearAllPoints()
	beam:SetPoint("LEFT", line, "LEFT", span * along, 0)
	beam:SetAlpha(math.sin(math.pi * along))
end

-- The clock runs while rain or a scan is shown, and rests while none is: a housing or a line shown, dressed or worn
-- again wakes it.
-- (Run by a timer FPS times a second: no frame in between runs anything.)
local driver = Shy.Driver(clock, "look: the terminal's rain and scans", function()
	local t, shown = GetTime(), false
	for h in pairs(falling) do
		-- (h.terminalFalls: what its dress read of the Rain option; a change of it dresses the housing again.)
		if h.look ~= "terminal" or not h.terminalFalls then
			falling[h] = nil
		elseif h.terminalRain[1]:IsVisible() then
			shown = true
			LayRain(h, t)
		end
	end
	for set in pairs(scans) do
		-- (A line wears the look while UI.LookLine says so. Worn again, SHY_THEME wakes the clock.)
		if set.line.shyKindOn == "terminal" and set.beam:IsVisible() then
			shown = true
			LayScan(set, t)
		end
	end
	return shown
end, nil, 1 / M.FPS)
local function Wake()
	if next(falling) or next(scans) then driver:Wake() end
end
local function Watch(owner)
	if hooked[owner] or not owner.HookScript or (Shy.IsScriptless and Shy.IsScriptless(owner)) then return end
	if owner.IsProtected and owner:IsProtected() and InCombatLockdown() then return end
	hooked[owner] = pcall(owner.HookScript, owner, "OnShow", Wake)
end
Shy:On("SHY_THEME", Wake)

-- ------------------------------------------------------------------ built, dressed, fitted
local function Build(h, kit)
	local owner = kit.owner
	local function Tex(name, layer, sublevel)
		return kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
	end
	-- Over the head's strip (BACKGROUND -2), in the gloss's and the facets' places: the rain falls behind a head's
	-- words too. (Both rain layers are added, so either may go first.)
	h.terminalRain, h.terminalV = {}, {}
	for i = 1, 2 do
		local t = UI.LookWear(Tex("terminalRain" .. i, "BACKGROUND", -1), MEDIA .. "TerminalRain" .. i, "REPEAT", "REPEAT")
		t:SetBlendMode("ADD")
		kit.Out(t, -1)
		h.terminalRain[i] = t
		h.terminalV[i] = select(i, UI.LookSeed(h, "rain"))
	end
	h.terminalU = UI.LookSeed(h, "rain+")
	UI.LookWear(Tex("terminalScan", "BACKGROUND", 0), MEDIA .. "TerminalScan", "REPEAT", "REPEAT")
	kit.Out(h.terminalScan, -1)
	UI.LookWear(Tex("terminalEdge", "BORDER", 2), MEDIA .. "TerminalEdge", nil, nil, M.EDGE_SLICE)
	h.terminalEdge:SetBlendMode("ADD")
	kit.Out(h.terminalEdge, 0)
end

local function Dress(h)
	local accent = UI.LookAccent(h)
	local rain = Rain(h)
	for i, t in ipairs(h.terminalRain) do
		Theme.Tint(t, function()
			local r, g, b = accent()
			return r, g, b, M.RAIN[rain] * M.LAYER[i] * Through(h)
		end)
		t:SetShown(rain ~= "off")
	end
	Theme.Tint(h.terminalScan, function() return 0, 0, 0, M.SCAN_A * Through(h) end)
	Theme.Tint(h.terminalEdge, accent, M.EDGE_A)
	h.terminalScan:Show()
	h.terminalEdge:Show()
	h.terminalFalls = rain == "falling"
	-- (A housing told its size stands on a nameplate: its rain stays still there, as small as it is and as many.)
	if h.terminalFalls and not h.told then
		falling[h] = true
		Watch(h.owner)
		Wake()
	else
		falling[h] = nil
	end
end

local function Fit(h, g)
	h.terminalW, h.terminalTall = g.w or 0, g.tall or 0
	LayRain(h, Rain(h) == "falling" and GetTime() or nil)
	-- Scanlines a texel a pixel: as many as the piece is pixels tall (a texel a unit where that can't be told).
	local per = g.per or 1
	h.terminalScan:SetTexCoord(0, h.terminalW * per / M.SCAN, 0, h.terminalTall * per / M.SCAN)
	h.terminalEdge:SetShown(UI.LookRoom(h, h.terminalW, h.terminalTall, 2 * M.EDGE_SLICE))
end

-- A head's line: the stream of glyphs along it, the scan running over it from its start to its end, over and over
-- (LayScan); the line itself put away.
local function Line(owner, line)
	local set = { owner = owner, line = line }
	set.stream = owner:CreateTexture(nil, "ARTWORK", nil, 0)
	UI.LookWear(set.stream, MEDIA .. "TerminalStream", "REPEAT", "CLAMP")
	set.stream:SetBlendMode("ADD")
	set.stream:SetPoint("TOPLEFT", line, "LEFT", 0, M.BAND / 2)
	set.stream:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, -M.BAND / 2)
	set.beam = owner:CreateTexture(nil, "ARTWORK", nil, 1)
	UI.LookWear(set.beam, MEDIA .. "TerminalBeam")
	set.beam:SetBlendMode("ADD")
	set.beam:SetSize(M.BEAM, M.BAND)
	local accent = UI.LookAccent(owner)
	Theme.Tint(set.stream, accent, M.STREAM_A)
	Theme.Tint(set.beam, function()
		-- (The piece's accent as it is now: UI.SetAccent asks again.)
		local r, g, b = UI.LookAccent(owner)()
		return r + (1 - r) * 0.4, g + (1 - g) * 0.4, b + (1 - b) * 0.4, 0.9
	end)
	-- (Each line's scan a little apart from the others', so the heads on a screen don't run together.)
	set.seed = math.random() * 1000
	LayScan(set, GetTime())
	scans[set] = true
	Watch(owner)
	Wake()
	return { set.stream, set.beam }
end

-- ------------------------------------------------------------------ buttons
-- A button: a dark keyline with the phosphor round it glowing (its art's key), brighter under the mouse.

-- The one to press: the screen steeped halfway in your color, its phosphor lit round it.
UI.KEY_MAKES.terminal = { edge = { MEDIA .. "TerminalKey", M.KEY_SLICE }, rim = "dark", prime = "dye", dye = M.KEY_DYE,
	art = { name = "Terminal", key = { rest = M.KEY_REST, lit = M.KEY_LIT, add = true }, over = { a = 0.9 } },
	hover = { color = Kin().hover, lift = 0.06, light = 0 } }

-- Its ring: the screen (grey, in the screen's color) under its scanlines, its phosphor over them.
local RING = { grey = true, key = true, light = true, glow = 0.5, fine = true, tint = Kin().screen }

UI.LookKind("terminal", {
	name = "Terminal",
	docks = "thin",
	-- A line of phosphor with its glow.
	divider = { lines = { { -1, "accent", 0.15 }, { 0, "accent", 0.6 }, { 1, "accent", 0.15 } }, fade = 0.45 },
	strength = 80, wells = 100,
	words = "Glyphs raining down a phosphor screen.",
	short = "Glyph rain",
	options = {
		{ key = "rain", label = "Rain", kind = "choice", default = "falling", desc = "The glyph rain behind your pieces.",
			choices = { { value = "falling", text = "Falling" }, { value = "still", text = "Still" }, { value = "off", text = "Off" } } },
	},
	density = UI.LookDense(0.6, 2),
	fill = function(r, g, b, a, h)
		r, g, b = Screen(r, g, b, TONE, h)
		return r, g, b, a
	end,
	strip = function(r, g, b, a, h)
		r, g, b = Screen(r, g, b, TONE, h)
		r, g, b = Blend(r, g, b, SLAB[1], SLAB[2], SLAB[3], STRIP)
		return r, g, b, a, false
	end,
	toneFill = function(r, g, b) return Screen(r, g, b, 0.5) end,
	shade = 0.8,
	surface = { file = MEDIA .. "TerminalScan", alpha = M.SCAN_A, color = { 0, 0, 0 } },   -- a plaque or a card: the scanlines
	inset = 1,
	border = 3,
	-- Its ring round a circle (UI.LookRingFiles): a dark screen round it, its phosphor line and a scope's graduations in your color.
	ring = function() return UI.LookRingFiles(Shy.MEDIA .. "RingTerminal", RING) end,
	crisp = true,   -- (its edge is a nine slice: UI.LookKind)
	face = { "terminalRain1", "terminalRain2", "terminalScan" },
	-- A chat bubble's tail (UI.LookTail): the phosphor line running on round it, added in your color.
	tail = function(h) return "Terminal", { { layer = "Edge", color = UI.LookAccent(h), alpha = M.EDGE_A, blend = "ADD" } } end,
	edge = { "terminalEdge" },
	bar = "phosphor",
	slot = "phosphor",
	ground = "rain",
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
