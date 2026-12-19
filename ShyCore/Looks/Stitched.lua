-- The stitched look: every housing a piece of leather, its Leather option the kind. Each is the fill dyed its own way
-- with its face laid over it (a relief: light where the leather catches it, dark where it falls away), a rolled edge
-- (the welt), the work round its edge, and its own line under a head:
--   Scaled  black hide, matte, its scales showing only where the light catches them; veins of your color creeping in
--           from its corners, breathing slowly; the head's line a scar sutured shut in your color
--   Seared  smooth black hide, its edge glowing softly in your color as if just pulled from the fire, breathing
--           slowly; the head's line a thin seam of your color
--   Tooled  saddle leather in your color, a band of carved scrollwork tooled into it inside the edge on a window big
--           enough for it, a saddle stitch of your color outside it; the head's line a flat braided lace of your color
--   Bound   polished leather dyed deep in your color, a gilt double rule pressed in round it; the head's line a gilt
--           rule, a lozenge at its middle
-- Its icons, their wells and the bars are the leather's too. Every region stands from the plate's edge it is
-- measured from; every run along a side is a whole number of stitches (or plaits, or turns of the vine).
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend
local Breathe   -- Seared's glow and Scaled's veins breathing (below)
local floor, max, min = math.floor, math.max, math.min

-- The hide the fill leans to (by TONE) and how much darker the strap (the strip) is, from the forged make's color.
local HIDE, TONE, STRAP = { 0.17, 0.15, 0.135 }, 0.55, 0.45
local SLAB = UI.LookSlab
local WELT, WELT_SLICE = MEDIA .. "Welt", 8

-- Each leather: its face, the dye over the fill (a color, or your color steeped toward a base, held as every wide
-- surface is: Theme.Wide) at `dye`, the sheen's strength, how far in the frame's inner face stands (UI.LookBorder:
-- past the work round its edge), its icons' finish, their well and the bars' fill; the work round its edge (`veins`
-- from the corners, a `glow` along it) and whose art its ring and a bubble's tail wear (`art`).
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
local FACE_A = 0.9   -- the face's strength, unless the leather says its own (`faced`)
-- Bound's gilt is the metal your color gilds in (Theme.Gilt: Oxblood's gold), its art drawn grey and tinted so. LEAF
-- lifts it to the gilt at its brightest (the edge, the rule, the lozenge, a button's keyline), RING_LEAF to the ring's
-- (each channel its own: the gold of each as drawn).
local LEAF, RING_LEAF = { 1 / 0.88, 1 / 0.88, 1 / 0.88 }, { 0.90 / 0.88, 0.71 / 0.70, 0.35 / 0.34 }
local function GiltAt(k, accent)
	return function()
		local r, g, b = Theme.Gilt(accent)
		return min(1, r * k[1]), min(1, g * k[2]), min(1, b * k[3])
	end
end
local GILT, RING_GILT = GiltAt(LEAF), GiltAt(RING_LEAF)
local gilts = setmetatable({}, { __mode = "k" })   -- a piece's own accent -> its gilt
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
-- The lozenge's gleam: its light past the gilt's brightest (GLEAM at the most), added in what each of the gilt's
-- channels has room for, so it runs on toward white as gold does.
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

-- Each leather's ring: its files, and how it is tinted (a steeped leather: its dye over the hide, as its face wears it).
local RINGS = {
	scaled = { name = "Scaled", fine = true },
	seared = { name = "Scaled", key = true, light = true, glow = 0.35, fine = true },
	tooled = { name = "Tooled", grey = true, key = true, fine = true },
	bound = { name = "Bound", grey = true, key = true, keyTint = RING_GILT, fine = true },
}

-- The work round the edge (units): Seared's glow a nine slice (NEON_SLICE) at NEON_A, Scaled's veins VEINS a side at
-- a corner (half the piece's shorter side on a smaller one; none under VEINS_LEAST) at VEINS_A, each breathing between
-- BREATH[1] and 1 of that every BREATH[2] seconds; Tooled's saddle stitch at SADDLE_A,
-- a stitch SADDLE long, SADDLE_BAND tall, its middle SADDLE_AT in, and its carved band CARVE a turn, CARVE_BAND across,
-- CARVE_IN in (under a head, CARVE_HEAD below its line), on a piece at least CARVE_LEAST wide and tall, tooled into
-- the leather: its light the leather's dye times CARVE_TONE[1] and CARVE_TONE[2] lighter, at CARVE_TONE[3]; Bound's gilt
-- a nine slice, its margin GILT_SLICE. No lace or stitch on a piece under LEAST either way. A mini piece (a plate's, a
-- tooltip's) is thin by nature: it gets both wherever the glow's two corners have room.
local E = {
	LEAST = 20, NEON_SLICE = 8, NEON_A = 0.5, VEINS = 56, VEINS_LEAST = 40, VEINS_A = 0.7, BREATH = { 0.62, 3.6 }, SADDLE = 3, SADDLE_BAND = 4, SADDLE_AT = 3.4,
	SADDLE_A = 0.8, CARVE_TONE = { 1.9, 0.25, 0.75 },
	CARVE = 16, CARVE_BAND = 8, CARVE_IN = 6, CARVE_HEAD = 4, CARVE_LEAST = 64, CARVE_WIDE = 120, GILT_SLICE = 8,
	CARVE_CLEAR = 2, MARGIN = 5,   -- a window's content this far clear of the band; the family's own margin it adds to
}
-- A head's line: Scaled's scar SCAR long (it repeats no sooner), SCAR_BAND tall; Tooled's braid a plait BRAID long,
-- BRAID_BAND tall, at BRAID_A; Bound's rule RULE_BAND tall, its lozenge LOZENGE wide and tall, a unit clear of the rule
-- each side, its ends RULE_IN in from the line's (which stands 2 in from the piece's): on the gilt round the piece's
-- inner rule. Seared's seam the rule whole, unbroken, in your color at SEAM_A.
local LINE = { SCAR = 128, SCAR_BAND = 8, BRAID = 4, BRAID_BAND = 6, BRAID_A = 0.75, RULE_BAND = 6, RULE_IN = 3.6, LOZENGE = { 12, 7 },
	SEAM_A = 0.7 }

-- The leather a housing (or a header's owner, a button) wears: its own (a card showing a preset), else the theme's.
local function Leather(x)
	local key = UI.LookOption(x, "leather", "stitched")
	return LEATHERS[key] and key or "tooled"
end

-- The dye over the fill: its color (from your color for a steeped one) and how far the fill shows under it.
local function Dye(key, accent)
	local L = LEATHERS[key]
	if L.dyed then return L.dyed[1], L.dyed[2], L.dyed[3] end
	local r, g, b = accent()
	local k, base = L.steep[1], L.steep[2]
	return Theme.Wide(r * k + base[1], g * k + base[2], b * k + base[3])
end

-- A steeped leather's ring wears its dye over the hide as its pieces do.
for key, spec in pairs(RINGS) do
	if spec.grey then
		spec.tint = function()
			local r, g, b = Dye(key, Theme.Accent)
			local k = LEATHERS[key].dye
			return r * k + HIDE[1] * (1 - k), g * k + HIDE[2] * (1 - k), b * k + HIDE[3] * (1 - k)
		end
	end
end

-- How far the face's and the dye's alpha follow the Background, on a window as on a piece (the world through it
-- is never speckled).
local function Through()
	return UI.LookThrough("stitched")
end

local Box = UI.LookBox   -- (on whole pixels; what stands along the welt measured in its texels, g.texel)

-- Whole periods along a run `long` units: at least one.
local function Whole(long, period)
	return max(1, floor(long / period + 0.5))
end

-- A run's coordinates: across (a top) or down (a side), `n` periods, turned round for the foot and the right.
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
	-- Over the fill: the dye, the face, the sheen.
	Tex("leatherDye", "BACKGROUND", -6):SetColorTexture(1, 1, 1, 1)
	kit.Out(h.leatherDye, -1)
	UI.LookWear(Tex("leatherFace", "BACKGROUND", -5), LEATHERS.tooled.face, "REPEAT", "REPEAT", nil, true)
	kit.Out(h.leatherFace, -1)
	UI.LookWear(Tex("leatherSheen", "BACKGROUND", -4), MEDIA .. "LeatherSheen")
	kit.Out(h.leatherSheen, -2)
	-- The rolled edge.
	UI.LookWear(Tex("leatherWelt", "BORDER", 0), WELT, nil, nil, WELT_SLICE)
	kit.Out(h.leatherWelt, 0)
	-- Seared's glow and Scaled's veins (added), Tooled's saddle stitch and carved band (its sides and corners), Bound's
	-- gilt: each made the first time its leather shows it on the piece (Fit).
	kit.Later("leatherGlow", function()
		UI.LookWear(Tex("leatherNeon", "BORDER", 3), MEDIA .. "LeatherNeon", nil, nil, E.NEON_SLICE)
		h.leatherNeon:SetBlendMode("ADD")
		h.leatherNeon.shyFlat = true   -- (it breathes: one color of a ramp, Theme's)
		kit.Out(h.leatherNeon, 0)
	end)
	h.leatherVeins, h.leatherSaddle, h.leatherCarve, h.leatherCorners = {}, {}, {}, {}
	local SIDES = { "Top", "Foot", "Left", "Right" }
	kit.Later("leatherVeins", function()
		for i = 1, 4 do
			-- A corner's veins, in a hand of the piece's own.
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

-- ------------------------------------------------------------------ a head's line
-- Each line's regions (made once a line, all three leathers' on it, the ones not worn put away by their alpha: the
-- core shows every region of a line with it).
local lines = setmetatable({}, { __mode = "k" })   -- line -> { owner, scar, thread, braid, ruleLeft, ruleRight, lozenge }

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
	-- Bound's rule breaks for its lozenge; Seared's seam runs unbroken.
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
	-- The scar starts at a place of the piece's own, so no two pieces wear the same wound.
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
	set.gleam = Tex(MEDIA .. "LeatherLozengeGleam", 2)   -- (its brightest light, whiter than the gilt: added)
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
	-- Laid again when the line has a width (a piece made before it is placed) and whenever it changes.
	if owner.HookScript and owner:HasScript("OnSizeChanged") and not (Shy.IsScriptless and Shy.IsScriptless(owner)) then
		owner:HookScript("OnSizeChanged", function() LayLine(set) end)
	end
	C_Timer.After(0, function() LayLine(set) end)
	LayLine(set)
	return { set.scar, set.thread, set.braid, set.ruleLeft, set.ruleRight, set.lozenge, set.gleam }, function() LayLine(set) end
end

-- ------------------------------------------------------------------ the breath
-- Seared's glow and Scaled's veins breathe slowly: each a looping fade the game runs itself (no Lua a frame), from whole to
-- BREATH[1] and back every BREATH[2] seconds, only while the leather is worn (a hidden region's animation costs
-- nothing). Each piece breathes on its own, started as it is dressed.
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

function Breathe(h, on)   -- (the local declared above)
	local neon = rawget(h, "leatherNeon")
	if neon then Breath(neon, on) end
	for _, t in ipairs(h.leatherVeins) do Breath(t, on) end
end

-- ------------------------------------------------------------------ dressed and fitted
-- What the leather is worked with, in the piece's colors: whichever of its parts are made. At every dress, and as a
-- part is first made.
local function Worked(h, key, L, accent)
	local neon, gilt = rawget(h, "leatherNeon"), rawget(h, "leatherGilt")
	if neon then Theme.Tint(neon, accent, E.NEON_A) end
	for _, t in ipairs(h.leatherVeins) do Theme.Tint(t, accent, E.VEINS_A) end
	Breathe(h, L.veins or L.glow)
	for _, t in ipairs(h.leatherSaddle) do Theme.Tint(t, accent, E.SADDLE_A) end
	-- The carved band is tooled into the leather: its light the leather's own, lifted.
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
	-- The lines on this housing's own owner, as it wears its leather now.
	for _, set in pairs(lines) do
		if set.owner == h.owner then LayLine(set) end
	end
end

local function Fit(h, g)
	local key = Leather(h)
	local w, tall, head = g.w or 0, g.tall or 0, g.head or 0
	-- The face: a texel a unit, tiled from a place of the piece's own.
	local u, v = UI.LookSeed(h, "face")
	local fw = w / 128
	h.leatherFace:SetTexCoord(u, u + fw, v, v + tall / 128)
	-- Seared: the glow round the edge. Scaled: the veins creeping in from each corner (turned to it), as big as the
	-- corner has room for.
	local roomy = h.mini and UI.LookRoom(h, w, tall, 2 * E.NEON_SLICE) or not h.mini and w >= E.LEAST and tall >= E.LEAST
	local L = LEATHERS[key]
	local glow = L.glow and roomy or false
	local side = floor(min(E.VEINS, min(w, tall) / 2))
	local veined = L.veins and roomy and min(w, tall) >= E.VEINS_LEAST or false
	local x = g.texel or 1
	local stitched = key == "tooled" and roomy
	local CI, CB = E.CARVE_IN * x, E.CARVE_BAND * x
	local ctop = head > 0 and head + E.CARVE_HEAD * x or CI
	-- (only round a content that stands clear of it, a window's body: on any other piece it would lie under what
	-- the piece holds, the game's chat lines, a meter's bars)
	local carved = key == "tooled" and g.cleared and w >= E.CARVE_WIDE and tall - ctop - CI >= E.CARVE_LEAST
	local gilt = key == "bound" and w >= 2 * E.GILT_SLICE and tall >= 2 * E.GILT_SLICE + (h.slim == true and E.LEAST or 0)
	-- (Each part made the first time its leather shows it, and worked in the piece's colors then.)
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
	-- Tooled: the saddle stitch round the edge; the carved band inside it on a window big enough.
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
	-- Bound: the gilt round it. (A bar's housing holds its bars nearer the edge than the gilt's inner line: it is gilt
	-- only with a button's room inside: worked out above.)
	local giltRegion = rawget(h, "leatherGilt")
	if giltRegion then giltRegion:SetShown(gilt) end
end

-- ------------------------------------------------------------------ buttons
-- A button: a rolled welt for its edge, the leather's face over it, and what the leather is worked with: Tooled's
-- saddle stitch in your color along its top and foot, Bound's gilt line pressed in inside the welt.
local KEY_RIM, KEY_OVER = Theme.Kin({ 0.74, 0.60, 0.48 }, { "monster", "saddle", "oxblood", "felfire" }), { color = { 1, 0.92, 0.80 }, a = 0.8 }
local KEYS = {
	plain = { name = "Stitched", rim = KEY_RIM, over = KEY_OVER },
	tooled = { name = "Stitched", rim = KEY_RIM, over = KEY_OVER, run = { period = 6, thick = 2, sides = "TB", lift = 0.3, rest = 0.6 } },
	bound = { name = "Stitched", rim = KEY_RIM, over = KEY_OVER, key = { color = GILT } },
}
-- Under the mouse a wash of the hide's own brown comes over the face, moving with your color as the rest does.
UI.KEY_MAKES.stitched = { edge = { WELT, WELT_SLICE }, rim = "white", grain = 0.85, face = function() return LEATHERS[Leather()].face end,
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

UI.LookKind("stitched", {
	name = "Stitched",
	docks = "ornate",
	-- A saddle stitch in your color.
	divider = { lines = { { 0, "accent", 0.85 } }, dash = { 2, 2 }, tall = 0.7, fade = 0.3 },
	strength = 85,
	words = "Leather worked four ways: scaled, seared, tooled or bound.",
	short = "Worked leather",
	-- (The screen edge's rim: the welt, a line of your color inside it.)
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
	-- The strip a strap of darker hide, matte.
	strip = function(r, g, b, a)
		r, g, b = Blend(r, g, b, HIDE[1], HIDE[2], HIDE[3], TONE)
		r, g, b = Blend(r, g, b, SLAB[1], SLAB[2], SLAB[3], STRAP)
		return r, g, b, a, false
	end,
	toneFill = function(r, g, b) return Blend(r, g, b, HIDE[1], HIDE[2], HIDE[3], TONE * 0.6) end,
	shade = 0.85,
	inset = 1,
	border = function(h) return LEATHERS[Leather(h)].border end,
	-- Its ring round a circle (UI.LookRingFiles): a strap of the leather bent round, its work along it (Seared's glow,
	-- Tooled's saddle stitch in your color, Bound's gilt); a leather steeped in your color is drawn grey and dyed so.
	ring = function()
		local key = Leather()
		return UI.LookRingFiles(MEDIA .. "Ring" .. RINGS[key].name, RINGS[key])
	end,
	-- Round a window's body the tooled leather's work reaches on to the carved band's inner edge: a fill laid across
	-- the window stops there, as it does at the welt. (Under a head, the body's own clearance keeps the top.)
	inside = function(h)
		local key = Leather(h)
		local border = LEATHERS[key].border
		if key ~= "tooled" or not (h and h.owner and h.owner.shyBody) then return border end
		local carve = E.CARVE_IN + E.CARVE_BAND
		return { carve, border, carve, carve }
	end,
	crisp = true,   -- (its welt is a nine slice: UI.LookKind)
	-- A window's content stands clear of the carved band (Tooled's): past it at the sides and the foot, and past it
	-- under the head.
	content = function(h)
		if Leather(h) ~= "tooled" then return 0 end
		local side = E.CARVE_IN + E.CARVE_BAND + E.CARVE_CLEAR - E.MARGIN
		return { side, E.CARVE_HEAD + E.CARVE_BAND + E.CARVE_CLEAR, side, side }
	end,
	face = { "leatherDye", "leatherFace", "leatherSheen" },
	-- A chat bubble's tail (UI.LookTail): the welt running on round it, and the leather's own work along it (the
	-- seared hide's glow, the tooled leather's saddle stitch, the bound leather's gilt rule), over the same leather.
	tail = function(h)
		local key = Leather(h)
		local accent = UI.LookAccent(h)
		local layers = { { layer = "Welt", color = { 1, 1, 1 } } }
		if key == "seared" then layers[2] = { layer = "Neon", color = accent, alpha = E.NEON_A, blend = "ADD" }
		elseif key == "tooled" then layers[2] = { layer = "Saddle", color = accent, alpha = E.SADDLE_A }
		elseif key == "bound" then layers[2] = { layer = "Gilt", color = Gilt(accent) } end
		-- Its inside the same leather: the hide's fill, its dye, its face.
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
	bar = function() return LEATHERS[Leather()].bar end,
	slot = function() return LEATHERS[Leather()].slot end,
	ground = function() return LEATHERS[Leather()].ground end,
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
