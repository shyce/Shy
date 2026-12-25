-- The Stitched look: leather in four kinds (the Leather option). All have a rolled edge, the "welt". They differ
-- in grain, edge decoration and the line under a header:
--   scaled  matte black scales; veins in your color grow from the corners; the line is a stitched scar
--   seared  smooth black; the edge glows in your color; the line is thin and in your color
--   tooled  leather in your color; a stitch around the edge and a carved band inside it on large windows; the line is a
--           braid
--   bound   polished leather in your color with a gold double rule; the line is a gold rule with a lozenge
-- Repeating art along a side is stretched a little to show whole stitches, braids or turns.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend
local Breathe
local floor, max, min = math.floor, math.max, math.min

-- The fill blends to HIDE by TONE. STRAP: how far a header's strip then blends to SLAB, which is darker.
local HIDE, TONE, STRAP = { 0.17, 0.15, 0.135 }, 0.55, 0.45
local SLAB = UI.LookSlab
local WELT, WELT_SLICE = MEDIA .. "Welt", 8

-- The leathers:
--   face, faced        its grain texture, and that texture's alpha (FACE_A if nil)
--   dyed or steep      the dye over the fill: a color, or { k, base }: your color times k, plus base
--   dye, sheen         the alphas of the dye and of the sheen
--   border             the content's inset, past the edge decoration
--   slot, ground, bar  icon frame, icon background and bar fill (UI.LookKind)
--   veins, glow        its edge decoration
--   art                the leather whose chat bubble tail it uses, if it's another one
local LEATHERS = {
	scaled = { face = MEDIA .. "LeatherScaled", dyed = { 0.01, 0.012, 0.01 }, dye = 0.82, faced = 0.28, sheen = 0.05, border = 5,
		slot = "sunken", ground = "scales", bar = "scaled", veins = true },
	seared = { face = MEDIA .. "LeatherBound", dyed = { 0.012, 0.011, 0.012 }, dye = 0.86, faced = 0.6, sheen = 0.1, border = 5,
		slot = "sunken", ground = "scales", bar = "polished", glow = true, art = "scaled" },
	tooled = { face = MEDIA .. "LeatherTooled", steep = { 0.26, { 0.035, 0.018, 0.008 } }, dye = 0.62, sheen = 0.07, border = 6,
		slot = "saddle", ground = "hide", bar = "grain" },
	bound = { face = MEDIA .. "LeatherBound", steep = { 0.34, { 0.015, 0, 0.008 } }, dye = 0.72, sheen = 0.16, border = 7,
		slot = "gilt", ground = "bound", bar = "polished" },
}
local FACE_A = 0.9
-- Bound's gold is grey art tinted with Theme.Gilt, a metal that goes with your color. LEAF and RING_LEAF scale its
-- red, green and blue to the brightest gold in the art, for the edge and for the ring.
local LEAF, RING_LEAF = { 1 / 0.88, 1 / 0.88, 1 / 0.88 }, { 0.90 / 0.88, 0.71 / 0.70, 0.35 / 0.34 }
local function GiltAt(k, accent)
	return function()
		local r, g, b = Theme.Gilt(accent)
		return min(1, r * k[1]), min(1, g * k[2]), min(1, b * k[3])
	end
end
local GILT, RING_GILT = GiltAt(LEAF), GiltAt(RING_LEAF)
local gilts = setmetatable({}, { __mode = "k" })   -- accent function -> its gilt
local function Gilt(accent)
	if not accent or accent == Theme.Accent then return GILT end
	local gilt = gilts[accent]
	if not gilt then
		gilt = GiltAt(LEAF, accent)
		gilts[accent] = gilt
	end
	return gilt
end
local WHITE = { 1, 1, 1 }
-- The lozenge's highlight: up to GLEAM of the gilt added on top, no more than each channel has left before 1.
local GLEAM = 0.88 * 1.4 - 1
local gleams = setmetatable({}, { __mode = "k" })   -- a gilt -> its gleam
local function Gleam(gilt)
	local kin = gleams[gilt]
	if not kin then
		kin = function()
			local r, g, b = gilt()
			return min(r * GLEAM, 1 - r), min(g * GLEAM, 1 - g), min(b * GLEAM, 1 - b)
		end
		gleams[gilt] = kin
	end
	return kin
end

-- Each leather's ring (UI.LookRingFiles). name: part of its file names.
local RINGS = {
	scaled = { name = "Scaled", fine = true },
	seared = { name = "Scaled", key = true, light = true, glow = 0.35, fine = true },
	tooled = { name = "Tooled", grey = true, key = true, fine = true },
	bound = { name = "Bound", grey = true, key = true, keyTint = RING_GILT, fine = true },
}

-- The edge decorations, in units. Names ending in _A are alphas.
--   LEAST                    the smallest side with a glow or a stitch. Small pieces (h.mini) only need room for the
--                            glow's two corners
--   NEON_SLICE, GILT_SLICE   slice margins of Seared's glow and Bound's rule
--   VEINS, VEINS_LEAST       Scaled's veins: their side in a corner, and the smallest side that has them
--   VEINS_TIP                their side on tooltips and menus, where the text starts close to the corners
--   BREATH                   the glow and the veins fade to this share of their alpha and back, in this many seconds
--   SADDLE, _BAND, _AT       Tooled's stitch: one stitch's length, its height, and its middle from the edge
--   CARVE, _BAND, _IN        Tooled's carved band: one turn's length, its width, and how far in it is
--   CARVE_HEAD               how far below a header's line it starts
--   CARVE_LEAST, CARVE_WIDE  the smallest height and width with a band
--   CARVE_TONE               its color: the dye times [1] plus [2], at alpha [3]
--   CARVE_CLEAR              the gap from the band to the content
--   MARGIN                   the margin every window already has, which `content` leaves out
local E = {
	LEAST = 20, NEON_SLICE = 8, NEON_A = 0.5, VEINS = 56, VEINS_LEAST = 40, VEINS_TIP = 24, VEINS_A = 0.7, BREATH = { 0.62, 3.6 }, SADDLE = 3, SADDLE_BAND = 4, SADDLE_AT = 3.4,
	SADDLE_A = 0.8, CARVE_TONE = { 1.9, 0.25, 0.75 },
	CARVE = 16, CARVE_BAND = 8, CARVE_IN = 6, CARVE_HEAD = 4, CARVE_LEAST = 64, CARVE_WIDE = 120, GILT_SLICE = 8,
	CARVE_CLEAR = 2, MARGIN = 5,
}
-- The header lines, in units: SCAR and BRAID are tile lengths, the _BAND values heights, LOZENGE a width and height.
-- RULE_IN: how far in Bound's rule starts, to meet the inner rule of its edge. SEAM_A: Seared's line, the same rule.
local LINE = { SCAR = 128, SCAR_BAND = 8, BRAID = 4, BRAID_BAND = 6, BRAID_A = 0.75, RULE_BAND = 6, RULE_IN = 3.6, LOZENGE = { 12, 7 },
	SEAM_A = 0.7 }

-- x here and below: a housing, a frame, or nil for the theme's setting.
local function Leather(x)
	local key = UI.LookOption(x, "leather", "stitched")
	return LEATHERS[key] and key or "tooled"
end

-- Theme.Wide keeps a strong color from being too much on a large surface.
local function Dye(key, accent)
	local L = LEATHERS[key]
	if L.dyed then return L.dyed[1], L.dyed[2], L.dyed[3] end
	local r, g, b = accent()
	local k, base = L.steep[1], L.steep[2]
	return Theme.Wide(r * k + base[1], g * k + base[2], b * k + base[3])
end

-- A grey ring is tinted as the leather is: the dye over the hide.
for key, spec in pairs(RINGS) do
	if spec.grey then
		spec.tint = function()
			local r, g, b = Dye(key, Theme.Accent)
			local k = LEATHERS[key].dye
			return r * k + HIDE[1] * (1 - k), g * k + HIDE[2] * (1 - k), b * k + HIDE[3] * (1 - k)
		end
	end
end

-- The share of alpha from the Background setting.
local function Through()
	return UI.LookThrough("stitched")
end

local Box = UI.LookBox

local function Whole(long, period)
	return max(1, floor(long / period + 0.5))
end

-- Texcoords for a side showing n tiles. across: a top or bottom side. turned: flipped, for the bottom and right sides.
local function Along(t, n, across, turned)
	if across then
		if turned then t:SetTexCoord(n, 0, 1, 0) else t:SetTexCoord(0, n, 0, 1) end
	elseif turned then
		t:SetTexCoord(1, 0, n, 0)
	else
		t:SetTexCoord(0, 1, 0, n)
	end
end

local function Build(h, kit)
	local owner = kit.owner
	local function Tex(name, layer, sublevel)
		return kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
	end
	Tex("leatherDye", "BACKGROUND", -6):SetColorTexture(1, 1, 1, 1)
	kit.Out(h.leatherDye, -1)
	UI.LookWear(Tex("leatherFace", "BACKGROUND", -5), LEATHERS.tooled.face, "REPEAT", "REPEAT", nil, true)
	kit.Out(h.leatherFace, -1)
	UI.LookWear(Tex("leatherSheen", "BACKGROUND", -4), MEDIA .. "LeatherSheen")
	kit.Out(h.leatherSheen, -2)
	UI.LookWear(Tex("leatherWelt", "BORDER", 0), WELT, nil, nil, WELT_SLICE)
	kit.Out(h.leatherWelt, 0)
	-- kit.Later parts are made when first shown (UI.LookMade in Fit).
	-- shyFlat: one color instead of a gradient, as the fade animates the alpha.
	kit.Later("leatherGlow", function()
		UI.LookWear(Tex("leatherNeon", "BORDER", 3), MEDIA .. "LeatherNeon", nil, nil, E.NEON_SLICE)
		h.leatherNeon:SetBlendMode("ADD")
		h.leatherNeon.shyFlat = true
		kit.Out(h.leatherNeon, 0)
	end)
	h.leatherVeins, h.leatherSaddle, h.leatherCarve, h.leatherCorners = {}, {}, {}, {}
	local SIDES = { "Top", "Foot", "Left", "Right" }
	kit.Later("leatherVeins", function()
		for i = 1, 4 do
			-- One of two drawings, always the same one on this piece.
			local u = UI.LookSeed(h, "veins" .. i)
			h.leatherVeins[i] = UI.LookWear(Tex("leatherVeins" .. i, "BORDER", 1), MEDIA .. "LeatherVeins" .. (u < 0.5 and 1 or 2))
			h.leatherVeins[i]:SetBlendMode("ADD")
			h.leatherVeins[i].shyFlat = true
		end
	end)
	kit.Later("leatherSaddle", function()
		for i, side in ipairs(SIDES) do
			local across = i <= 2
			h.leatherSaddle[i] = UI.LookWear(Tex("leatherSaddle" .. side, "BORDER", 2), MEDIA .. (across and "LeatherSaddle" or "LeatherSaddleV"),
				across and "REPEAT" or "CLAMP", across and "CLAMP" or "REPEAT")
		end
	end)
	kit.Later("leatherCarve", function()
		for i, side in ipairs(SIDES) do
			local across = i <= 2
			h.leatherCarve[i] = UI.LookWear(Tex("leatherCarve" .. side, "BORDER", 1), MEDIA .. (across and "LeatherCarve" or "LeatherCarveV"),
				across and "REPEAT" or "CLAMP", across and "CLAMP" or "REPEAT")
			h.leatherCorners[i] = UI.LookWear(Tex("leatherCorner" .. i, "BORDER", 1), MEDIA .. "LeatherCarveCorner")
		end
	end)
	kit.Later("leatherGilt", function()
		UI.LookWear(Tex("leatherGilt", "BORDER", 2), MEDIA .. "LeatherGilt", nil, nil, E.GILT_SLICE)
		kit.Out(h.leatherGilt, 0)
	end)
end

-- ------------------------------------------------------------------ the header line
-- A line has the regions of every leather. The unused ones have alpha 0: UI.LookLine shows and hides all of a line's
-- regions together.
local lines = setmetatable({}, { __mode = "k" })   -- line -> its regions, by name (Line)

local function LayLine(set)
	local line, owner = set.line, set.owner
	local w = line:GetWidth()
	local key = Leather(owner)
	local accent = UI.LookAccent(owner)
	local seam = key == "seared"
	set.scar:SetAlpha(key == "scaled" and 1 or 0)
	set.thread:SetAlpha(key == "scaled" and 1 or 0)
	set.braid:SetAlpha(key == "tooled" and 1 or 0)
	for _, t in ipairs({ set.lozenge, set.gleam }) do t:SetAlpha(key == "bound" and 1 or 0) end
	set.ruleLeft:SetAlpha((key == "bound" or seam) and 1 or 0)
	set.ruleRight:SetAlpha(key == "bound" and 1 or 0)
	Theme.Tint(set.thread, accent, 1)
	Theme.Tint(set.braid, accent, LINE.BRAID_A)
	local gilt = Gilt(accent)
	Theme.Tint(set.ruleLeft, seam and accent or gilt, seam and LINE.SEAM_A or 1)
	Theme.Tint(set.ruleRight, gilt, 1)
	Theme.Tint(set.lozenge, gilt, 1)
	Theme.Tint(set.gleam, Gleam(gilt), 1)
	-- Seared uses the left half of Bound's rule, over the whole line.
	if set.seam ~= seam then
		set.seam = seam
		local lw = LINE.LOZENGE[1]
		set.ruleLeft:ClearAllPoints()
		set.ruleLeft:SetPoint("TOPLEFT", line, "LEFT", LINE.RULE_IN, LINE.RULE_BAND / 2)
		if seam then
			set.ruleLeft:SetPoint("BOTTOMRIGHT", line, "RIGHT", -LINE.RULE_IN, -LINE.RULE_BAND / 2)
		else
			set.ruleLeft:SetPoint("BOTTOMRIGHT", line, "CENTER", -lw / 2 - 1, -LINE.RULE_BAND / 2)
		end
	end
	if not w or issecretvalue(w) or w <= 0 then return end
	-- Each piece shows a different part of the scar.
	local u = UI.LookSeed({ owner = owner }, "scar") * LINE.SCAR
	local long = w / LINE.SCAR
	set.scar:SetTexCoord(u / LINE.SCAR, u / LINE.SCAR + long, 0, 1)
	set.thread:SetTexCoord(u / LINE.SCAR, u / LINE.SCAR + long, 0, 1)
	set.braid:SetTexCoord(0, Whole(w, LINE.BRAID), 0, 1)
end

local function Line(owner, line)
	local set = { owner = owner, line = line }
	local function Tex(file, sublevel, wrapH)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, sublevel)
		UI.LookWear(t, file, wrapH, wrapH and "CLAMP" or nil)
		return t
	end
	set.scar = Tex(MEDIA .. "LeatherScar", -1, "REPEAT")
	set.thread = Tex(MEDIA .. "LeatherScarThread", 0, "REPEAT")
	set.thread:SetBlendMode("ADD")
	set.braid = Tex(MEDIA .. "LeatherBraid", 0, "REPEAT")
	set.ruleLeft = Tex(MEDIA .. "LeatherRule", 0)
	set.ruleRight = Tex(MEDIA .. "LeatherRule", 0)
	set.lozenge = Tex(MEDIA .. "LeatherLozenge", 1)
	set.gleam = Tex(MEDIA .. "LeatherLozengeGleam", 2)
	set.gleam:SetBlendMode("ADD")
	for _, key in ipairs({ "scar", "thread" }) do
		set[key]:SetPoint("TOPLEFT", line, "LEFT", 0, LINE.SCAR_BAND / 2)
		set[key]:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, -LINE.SCAR_BAND / 2)
	end
	set.braid:SetPoint("TOPLEFT", line, "LEFT", 0, LINE.BRAID_BAND / 2)
	set.braid:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, -LINE.BRAID_BAND / 2)
	local lw, lh = LINE.LOZENGE[1], LINE.LOZENGE[2]
	set.ruleLeft:SetPoint("TOPLEFT", line, "LEFT", LINE.RULE_IN, LINE.RULE_BAND / 2)
	set.ruleLeft:SetPoint("BOTTOMRIGHT", line, "CENTER", -lw / 2 - 1, -LINE.RULE_BAND / 2)
	set.ruleRight:SetPoint("TOPLEFT", line, "CENTER", lw / 2 + 1, LINE.RULE_BAND / 2)
	set.ruleRight:SetPoint("BOTTOMRIGHT", line, "RIGHT", -LINE.RULE_IN, -LINE.RULE_BAND / 2)
	set.lozenge:SetPoint("CENTER", line, "CENTER")
	set.lozenge:SetSize(lw, lh)
	set.gleam:SetAllPoints(set.lozenge)
	lines[line] = set
	if owner.HookScript and owner:HasScript("OnSizeChanged") and not (Shy.IsScriptless and Shy.IsScriptless(owner)) then
		owner:HookScript("OnSizeChanged", function() LayLine(set) end)
	end
	C_Timer.After(0, function() LayLine(set) end)
	LayLine(set)
	return { set.scar, set.thread, set.braid, set.ruleLeft, set.ruleRight, set.lozenge, set.gleam }, function() LayLine(set) end
end

-- ------------------------------------------------------------------ the slow fade of the glow and the veins
-- A looping animation, so nothing runs per frame.
local function Breath(t, on)
	local group = t.shyBreath
	if on then
		if not group then
			group = t:CreateAnimationGroup()
			group:SetLooping("BOUNCE")
			local fade = group:CreateAnimation("Alpha")
			fade:SetFromAlpha(1)
			fade:SetToAlpha(E.BREATH[1])
			fade:SetDuration(E.BREATH[2] / 2)
			fade:SetSmoothing("IN_OUT")
			t.shyBreath = group
		end
		if not group:IsPlaying() then group:Play() end
	elseif group then
		group:Stop()
		t:SetAlpha(1)
	end
end

function Breathe(h, on)
	local neon = rawget(h, "leatherNeon")
	if neon then Breath(neon, on) end
	for _, t in ipairs(h.leatherVeins) do Breath(t, on) end
end

-- ------------------------------------------------------------------ dress and fit
-- Tints the edge decorations that exist so far. Called on each dress, and by Fit when it makes one.
local function Worked(h, key, L, accent)
	local neon, gilt = rawget(h, "leatherNeon"), rawget(h, "leatherGilt")
	if neon then Theme.Tint(neon, accent, E.NEON_A) end
	for _, t in ipairs(h.leatherVeins) do Theme.Tint(t, accent, E.VEINS_A) end
	Breathe(h, L.veins or L.glow)
	for _, t in ipairs(h.leatherSaddle) do Theme.Tint(t, accent, E.SADDLE_A) end
	local carve = function()
		local r, g, b = Dye(key, accent)
		local k, lift = E.CARVE_TONE[1], E.CARVE_TONE[2]
		return min(1, r * k + lift), min(1, g * k + lift), min(1, b * k + lift)
	end
	for _, t in ipairs(h.leatherCarve) do Theme.Tint(t, carve, E.CARVE_TONE[3]) end
	for _, t in ipairs(h.leatherCorners) do Theme.Tint(t, carve, E.CARVE_TONE[3]) end
	if gilt then Theme.Tint(gilt, Gilt(accent), 1) end
end

local function Dress(h)
	local key = Leather(h)
	local L = LEATHERS[key]
	local accent = UI.LookAccent(h)
	UI.LookWear(h.leatherFace, L.face, "REPEAT", "REPEAT", nil, true)
	Theme.Tint(h.leatherDye, function()
		local r, g, b = Dye(key, accent)
		return r, g, b, L.dye * Through(h)
	end)
	Theme.Tint(h.leatherFace, function() return 1, 1, 1, (L.faced or FACE_A) * Through(h) end)
	Theme.Tint(h.leatherSheen, function() return 1, 1, 1, L.sheen * Through(h) end)
	Worked(h, key, L, accent)
	h.leatherWelt:Show()
	h.leatherDye:Show()
	h.leatherFace:Show()
	h.leatherSheen:Show()
	for _, set in pairs(lines) do
		if set.owner == h.owner then LayLine(set) end
	end
end

local function Fit(h, g)
	local key = Leather(h)
	local w, tall, head = g.w or 0, g.tall or 0, g.head or 0
	-- The grain tile is 128 units. The seed is fixed per piece, so neighbors show different parts of it.
	local u, v = UI.LookSeed(h, "face")
	local fw = w / 128
	h.leatherFace:SetTexCoord(u, u + fw, v, v + tall / 128)
	local roomy = h.mini and UI.LookRoom(h, w, tall, 2 * E.NEON_SLICE) or not h.mini and w >= E.LEAST and tall >= E.LEAST
	local L = LEATHERS[key]
	local glow = L.glow and roomy or false
	local side = floor(min(h.tip and E.VEINS_TIP or E.VEINS, min(w, tall) / 2))
	local veined = L.veins and roomy and min(w, tall) >= E.VEINS_LEAST or false
	local x = g.texel or 1   -- units per texel of the welt, to keep in line with it
	local stitched = key == "tooled" and roomy
	local CI, CB = E.CARVE_IN * x, E.CARVE_BAND * x
	local ctop = head > 0 and head + E.CARVE_HEAD * x or CI
	-- g.cleared: a window, whose content keeps clear of the band (`content` below). Elsewhere text would cover it.
	local carved = key == "tooled" and g.cleared and w >= E.CARVE_WIDE and tall - ctop - CI >= E.CARVE_LEAST
	-- h.slim: a bar's housing. Its bar is so close to the edge that a short one has no room for the rule.
	local gilt = key == "bound" and w >= 2 * E.GILT_SLICE and tall >= 2 * E.GILT_SLICE + (h.slim == true and E.LEAST or 0)
	local made = glow and UI.LookMade(h, "leatherGlow")
	made = veined and UI.LookMade(h, "leatherVeins") or made
	made = stitched and UI.LookMade(h, "leatherSaddle") or made
	made = carved and UI.LookMade(h, "leatherCarve") or made
	made = gilt and UI.LookMade(h, "leatherGilt") or made
	if made then Worked(h, key, L, UI.LookAccent(h)) end
	local neon = rawget(h, "leatherNeon")
	if neon then neon:SetShown(glow) end
	if veined then
		local v = h.leatherVeins
		Box(v[1], g, 0, 0, w - side, tall - side)
		v[1]:SetTexCoord(0, 1, 0, 1)
		Box(v[2], g, w - side, 0, 0, tall - side)
		v[2]:SetTexCoord(1, 0, 0, 1)
		Box(v[3], g, 0, tall - side, w - side, 0)
		v[3]:SetTexCoord(0, 1, 1, 0)
		Box(v[4], g, w - side, tall - side, 0, 0)
		v[4]:SetTexCoord(1, 0, 1, 0)
	end
	for _, t in ipairs(h.leatherVeins) do t:SetShown(veined) end
	local AT, SB = E.SADDLE_AT * x, E.SADDLE_BAND / 2 * x
	if stitched then
		local top, foot, left, right = h.leatherSaddle[1], h.leatherSaddle[2], h.leatherSaddle[3], h.leatherSaddle[4]
		local across, down = Whole(w - 2 * AT, E.SADDLE * x), Whole(tall - 2 * AT, E.SADDLE * x)
		Box(top, g, AT, AT - SB, AT, tall - AT - SB)
		Along(top, across, true, false)
		Box(foot, g, AT, tall - AT - SB, AT, AT - SB)
		Along(foot, across, true, true)
		Box(left, g, AT - SB, AT, w - AT - SB, AT)
		Along(left, down, false, false)
		Box(right, g, w - AT - SB, AT, AT - SB, AT)
		Along(right, down, false, true)
	end
	for _, t in ipairs(h.leatherSaddle) do t:SetShown(stitched) end
	if carved then
		local top, foot, left, right = h.leatherCarve[1], h.leatherCarve[2], h.leatherCarve[3], h.leatherCarve[4]
		local across, down = Whole(w - 2 * CI - 2 * CB, E.CARVE * x), Whole(tall - ctop - CI - 2 * CB, E.CARVE * x)
		Box(top, g, CI + CB, ctop, CI + CB, tall - ctop - CB)
		Along(top, across, true, false)
		Box(foot, g, CI + CB, tall - CI - CB, CI + CB, CI)
		Along(foot, across, true, true)
		Box(left, g, CI, ctop + CB, w - CI - CB, CI + CB)
		Along(left, down, false, false)
		Box(right, g, w - CI - CB, ctop + CB, CI, CI + CB)
		Along(right, down, false, true)
		local c = h.leatherCorners
		Box(c[1], g, CI, ctop, w - CI - CB, tall - ctop - CB)
		c[1]:SetTexCoord(0, 1, 0, 1)
		Box(c[2], g, w - CI - CB, ctop, CI, tall - ctop - CB)
		c[2]:SetTexCoord(1, 0, 0, 1)
		Box(c[3], g, CI, tall - CI - CB, w - CI - CB, CI)
		c[3]:SetTexCoord(0, 1, 1, 0)
		Box(c[4], g, w - CI - CB, tall - CI - CB, CI, CI)
		c[4]:SetTexCoord(1, 0, 1, 0)
	end
	for _, t in ipairs(h.leatherCarve) do t:SetShown(carved) end
	for _, t in ipairs(h.leatherCorners) do t:SetShown(carved) end
	local giltRegion = rawget(h, "leatherGilt")
	if giltRegion then giltRegion:SetShown(gilt) end
end

-- ------------------------------------------------------------------ buttons
local KEY_RIM, KEY_OVER = Theme.Kin({ 0.74, 0.60, 0.48 }, { "monster", "saddle", "oxblood", "felfire" }), { color = { 1, 0.92, 0.80 }, a = 0.8 }
local KEYS = {
	plain = { name = "Stitched", rim = KEY_RIM, over = KEY_OVER },
	tooled = { name = "Stitched", rim = KEY_RIM, over = KEY_OVER, run = { period = 6, thick = 2, sides = "TB", lift = 0.3, rest = 0.6 } },
	bound = { name = "Stitched", rim = KEY_RIM, over = KEY_OVER, key = { color = GILT } },
}
UI.KEY_MAKES.stitched = { edge = { WELT, WELT_SLICE }, rim = "white", grain = 0.85, face = function(f) return LEATHERS[Leather(f)].face end,
	prime = "dye", dye = 0.55, hover = { color = Theme.Kin({ 0.55, 0.46, 0.38 }, { "monster", "saddle", "oxblood", "felfire" }), lift = 0.08,
		light = 0 },
	art = function(f) return KEYS[Leather(f)] or KEYS.plain end }

local EDGE = { "leatherWelt", "leatherGilt", "leatherNeon" }
for i, side in ipairs({ "Top", "Foot", "Left", "Right" }) do
	EDGE[#EDGE + 1] = "leatherVeins" .. i
	EDGE[#EDGE + 1] = "leatherSaddle" .. side
	EDGE[#EDGE + 1] = "leatherCarve" .. side
end
for i = 1, 4 do EDGE[#EDGE + 1] = "leatherCorner" .. i end
-- Scaled's veins are corner art: UI.Meet drops them where two pieces join. The welt is one closed frame and stays whole.
local CORNER = {}
for i, c in ipairs({ "TL", "TR", "BL", "BR" }) do CORNER[c] = { "leatherVeins" .. i } end

UI.LookKind("stitched", {
	name = "Stitched",
	docks = "ornate",
	divider = { lines = { { 0, "accent", 0.85 } }, dash = { 2, 2 }, tall = 0.7, fade = 0.3 },
	strength = 85,
	words = "Leather worked four ways: scaled, seared, tooled or bound.",
	short = "Worked leather",
	edgeRim = { lines = { { 2, 0, false, tone = { 0.02, 0.02, 0.02, 0.75 } }, { 1, 2, true } } },
	options = {
		{ key = "leather", label = "Leather", kind = "choice", default = "tooled", desc = "The leather your pieces are made of.",
			choices = { { value = "tooled", text = "Tooled" }, { value = "scaled", text = "Scaled" }, { value = "seared", text = "Seared" },
				{ value = "bound", text = "Bound" } } },
	},
	density = UI.LookDense(0.575, 1.5),
	fill = function(r, g, b, a)
		r, g, b = Blend(r, g, b, HIDE[1], HIDE[2], HIDE[3], TONE)
		return r, g, b, a
	end,
	strip = function(r, g, b, a)
		r, g, b = Blend(r, g, b, HIDE[1], HIDE[2], HIDE[3], TONE)
		r, g, b = Blend(r, g, b, SLAB[1], SLAB[2], SLAB[3], STRAP)
		return r, g, b, a, false
	end,
	toneFill = function(r, g, b) return Blend(r, g, b, HIDE[1], HIDE[2], HIDE[3], TONE * 0.6) end,
	shade = 0.85,
	inset = 1,
	thick = 1,
	border = function(h) return LEATHERS[Leather(h)].border end,
	ring = function(x)
		local key = Leather(x)
		return UI.LookRingFiles(MEDIA .. "Ring" .. RINGS[key].name, RINGS[key])
	end,
	-- On a window, fills across it must stop at the carved band. The top needs no more: the body starts under the band.
	inside = function(h)
		local key = Leather(h)
		local border = LEATHERS[key].border
		if key ~= "tooled" or not (h and h.owner and h.owner.shyBody) then return border end
		local carve = E.CARVE_IN + E.CARVE_BAND
		return { carve, border, carve, carve }
	end,
	crisp = true,
	lineUnder = 3,
	-- Keeps a window's content clear of Tooled's carved band.
	content = function(h)
		if Leather(h) ~= "tooled" then return 0 end
		local side = E.CARVE_IN + E.CARVE_BAND + E.CARVE_CLEAR - E.MARGIN
		return { side, E.CARVE_HEAD + E.CARVE_BAND + E.CARVE_CLEAR, side, side }
	end,
	face = { "leatherDye", "leatherFace", "leatherSheen" },
	tail = function(h)
		local key = Leather(h)
		local accent = UI.LookAccent(h)
		local layers = { { layer = "Welt", color = { 1, 1, 1 } } }
		if key == "seared" then layers[2] = { layer = "Neon", color = accent, alpha = E.NEON_A, blend = "ADD" }
		elseif key == "tooled" then layers[2] = { layer = "Saddle", color = accent, alpha = E.SADDLE_A }
		elseif key == "bound" then layers[2] = { layer = "Gilt", color = Gilt(accent) } end
		local L = LEATHERS[key]
		local inside = { { fill = true },
			{ color = function()
				local r, g, b = Dye(key, accent)
				return r, g, b
			end, alpha = L.dye },
			{ file = L.face, tile = 128, color = { 1, 1, 1 }, alpha = L.faced or FACE_A } }
		local art = L.art or key
		return "Stitched" .. art:sub(1, 1):upper() .. art:sub(2), layers, inside
	end,
	edge = EDGE,
	corners = CORNER,
	bar = function(x) return LEATHERS[Leather(x)].bar end,
	slot = function(x) return LEATHERS[Leather(x)].slot end,
	ground = function(x) return LEATHERS[Leather(x)].ground end,
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
