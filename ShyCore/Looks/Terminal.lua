-- The Terminal look: a dark screen with falling glyphs ("rain") and scanlines, a glowing line around the edge, and a
-- line of glyphs under a header with a bright spot (the "scan") running along it. All light is additive, in your color.
-- The game can't scroll a texture, so a timer moves the rain and the scans. It sleeps while none are visible.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend

-- How far the fill blends to the screen color, and then the strip to SLAB.
local TONE, STRIP = 0.9, 0.5
local SLAB = UI.LookSlab
-- The colors as drawn for the Terminal preset. Theme.Kin shifts them with your color.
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
-- Blends a color to the screen color by k. h: the housing, or nil for the theme's accent.
local function Screen(r, g, b, k, h)
	local sr, sg, sb = Kin(UI.LookAccent(h)).screen()
	return Blend(r, g, b, sr, sg, sb, k)
end
-- Sizes in units, speeds in units per second. Names ending in _A are alphas.
--   W, TALL              the rain's tile
--   SPEED, LAYER         the two rain layers' speeds, and their shares of the rain's alpha
--   RAIN                 the rain's alpha, by the Rain option
--   SCAN                 the scanlines' tile, in texels (1 texel per pixel)
--   EDGE_SLICE, _A       the edge's slice margin and alpha
--   STREAM, BAND         the header line's tile length and height
--   BEAM, BEAM_SPEED     the scan's length and speed
--   KEY_SLICE            the button edge's slice margin
--   KEY_REST, KEY_LIT    a button's glow at rest, and under the mouse or on the primary button
--   KEY_DYE              how much of your color the primary button's face has
--   FPS                  updates per second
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

-- The share of alpha from the Background setting.
local function Through()
	return UI.LookThrough("terminal")
end

-- ------------------------------------------------------------------ the rain
local falling = setmetatable({}, { __mode = "k" })   -- housing -> true
local clock = CreateFrame("Frame")
local hooked = setmetatable({}, { __mode = "k" })    -- owner -> true once OnShow is hooked

-- t: GetTime(), or nil for still rain. The offset is kept below 1 tile: the game rejects a texcoord far out of range.
local function LayRain(h, t)
	local w, tall, u = h.terminalW or 0, h.terminalTall or 0, h.terminalU or 0
	for i, region in ipairs(h.terminalRain) do
		local v = (h.terminalV[i] - (t and t * M.SPEED[i] / M.TALL or 0)) % 1
		local x = (u + i * 0.37) % 1
		region:SetTexCoord(x, x + w / M.W, v, v + (tall - 2) / M.TALL)
	end
end

-- The scan on a header line: it runs left to right and fades at both ends. Its position comes from the time, so showing
-- or resizing the line doesn't restart it.
local scans = setmetatable({}, { __mode = "k" })     -- a line's set (Line) -> true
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

-- Returning false stops the timer. Wake starts it again when a piece is dressed or shown.
local driver = Shy.Driver(clock, "look: the terminal's rain and scans", function()
	local t, shown = GetTime(), false
	for h in pairs(falling) do
		if h.look ~= "terminal" or not h.terminalFalls then
			falling[h] = nil
		elseif h.terminalRain[1]:IsVisible() then
			shown = true
			LayRain(h, t)
		end
	end
	for set in pairs(scans) do
		-- shyKindOn: the look the line has now (UI.LookLine). SHY_THEME wakes the timer when it's this one again.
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

-- ------------------------------------------------------------------ build, dress, fit
local function Build(h, kit)
	local owner = kit.owner
	local function Tex(name, layer, sublevel)
		return kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
	end
	-- One sublevel above the header's strip (-2), so the rain also shows behind a title. The two layers may share it:
	-- both are additive, so their order doesn't matter.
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
	-- h.told: a nameplate's housing. There can be many, so their rain stays still.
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
	-- g.per: pixels per unit, nil if unknown.
	local per = g.per or 1
	h.terminalScan:SetTexCoord(0, h.terminalW * per / M.SCAN, 0, h.terminalTall * per / M.SCAN)
	h.terminalEdge:SetShown(UI.LookRoom(h, h.terminalW, h.terminalTall, 2 * M.EDGE_SLICE))
end

-- The header line: a strip of glyphs (stream) and the scan over it (beam).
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
		-- Not the local accent: UI.SetAccent may have changed the color of this frame since.
		local r, g, b = UI.LookAccent(owner)()
		return r + (1 - r) * 0.4, g + (1 - g) * 0.4, b + (1 - b) * 0.4, 0.9
	end)
	-- An offset, so the scans on a screen don't all run together.
	set.seed = math.random() * 1000
	LayScan(set, GetTime())
	scans[set] = true
	Watch(owner)
	Wake()
	return { set.stream, set.beam }
end

-- ------------------------------------------------------------------ buttons
UI.KEY_MAKES.terminal = { edge = { MEDIA .. "TerminalKey", M.KEY_SLICE }, rim = "dark", prime = "dye", dye = M.KEY_DYE,
	art = { name = "Terminal", key = { rest = M.KEY_REST, lit = M.KEY_LIT, add = true }, over = { a = 0.9 } },
	hover = { color = Kin().hover, lift = 0.06, light = 0 } }

local RING = { grey = true, key = true, light = true, glow = 0.5, fine = true, tint = Kin().screen }

UI.LookKind("terminal", {
	name = "Terminal",
	docks = "thin",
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
	surface = { file = MEDIA .. "TerminalScan", alpha = M.SCAN_A, color = { 0, 0, 0 } },
	inset = 1,
	border = 3,
	ring = function() return UI.LookRingFiles(Shy.MEDIA .. "RingTerminal", RING) end,
	crisp = true,
	face = { "terminalRain1", "terminalRain2", "terminalScan" },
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
