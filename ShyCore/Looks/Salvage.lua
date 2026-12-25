-- The Salvage look: dark steel with olive painted plates bolted over it, worn and rusty. The plates are a header's
-- strip, the "kick" plate along a footer, and the "rim" around a piece that is only a content well. The well stays
-- clean. Rust is separate grey art over the wear and the bolts, so it can have a tint.
local UI, Theme = Shy.UI, Shy.Theme
local C = UI.colors
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend
local floor, max, min = math.floor, math.max, math.min

local ART = {
	grime = MEDIA .. "SalvageGrime", scratch = MEDIA .. "SalvageScratch", scuff = MEDIA .. "SalvageScuff",
	bolt = MEDIA .. "SalvageBolt", streak = MEDIA .. "SalvageStreak", foot = MEDIA .. "SalvageFoot",
	corners = MEDIA .. "SalvageWearCorners", top = MEDIA .. "SalvageWearTop", bottom = MEDIA .. "SalvageWearBottom",
	left = MEDIA .. "SalvageWearLeft", right = MEDIA .. "SalvageWearRight",
	paint = MEDIA .. "SalvagePaint", paintEnd = MEDIA .. "SalvagePaintEnd",
	bare = MEDIA .. "SalvagePaintBare", bareEnd = MEDIA .. "SalvagePaintBareEnd",
	boltRust = MEDIA .. "SalvageBoltRust", cornersRust = MEDIA .. "SalvageWearCornersRust", bottomRust = MEDIA .. "SalvageWearBottomRust",
}
-- The fill blends to BODY by TONE. PAINT: the olive plates. LINE: the steel under a header line's paint. RIM: how far
-- the rim's paint blends to BODY, so it doesn't distract from the buttons.
local BODY, TONE, PAINT, LINE, RIM = { 0.075, 0.080, 0.072 }, 0.85, { 0.150, 0.158, 0.120 }, { 0.20, 0.205, 0.20 }, 0.45
-- The colors as drawn for these presets. Theme.Kin shifts them with your color.
local BESIDE = { "grunge", "junkyard", "toxic" }
local KIN = {
	paint = PAINT, scratch = { 0.75, 0.76, 0.70 }, hover = { 0.55, 0.56, 0.5 },
	rust = { 0.36, 0.192, 0.108 }, run = { 0.432, 0.228, 0.12 }, ringPaint = { 0.225, 0.237, 0.18 }, ringRust = { 0.36, 0.17, 0.07 },
}
local kins = setmetatable({}, { __mode = "k" })   -- an accent -> its colors
local function Kin(accent)
	accent = accent or Theme.Accent
	local set = kins[accent]
	if not set then
		set = {}
		for name, color in pairs(KIN) do set[name] = Theme.Kin(color, BESIDE, accent) end
		kins[accent] = set
	end
	return set
end
-- Sizes of the art, in units.
local GRIME, SCRATCH = 128, 128                -- tile sides
local WEAR, RUN = 8, 256                       -- the worn edge: its corners' side, its tiles' length
local SCUFF, BOLT, BOLT_RIM = 16, 8, 7         -- the wear beside a bolt; a bolt; a bolt on the rim
-- The bolt file has one bolt per size from least to most pixels, left to right, 1 texel apart. w, h: the file's size.
local BOLTS = { least = 4, most = 24, w = 314, h = 24 }
local STREAK_W, STREAK_H = 5, 48               -- a streak of rust
local FOOT_W, FOOT_H = 256, 16                 -- the rust along the bottom
local TRIM, TRIM_END = 512, 32                 -- the header line: its tile, and each end
-- Alphas. RUNS_EVERY: about one streak from a header's top per this many units.
local GRIME_A, SCRATCH_A, FOOT_A, RUNS_A, RUNS_EVERY = 0.75, 0.30, 0.8, 0.55, 70
-- The Wear option: multipliers for the alphas and for the number of streaks (runs). scuffs: wear beside the bolts.
local WORN = {
	light = { wear = 0.45, grime = 0.6, scratch = 0.5, runs = 0, scuffs = false },
	worn = { wear = 1, grime = 1, scratch = 1, runs = 1, scuffs = true },
	battered = { wear = 1, grime = 1.3, scratch = 1.6, runs = 2, scuffs = true },
}
-- Weaker values for a piece that is only a well with a rim, such as the action bars. bolt: the bolts' brightness.
local CALM = { wear = 0.35, bolt = 0.6, grime = 0.7, scratch = 0.6, foot = 0.35 }

-- The face fades with the Background setting. On a window the painted plates stay solid.
local function Through() return UI.LookThrough("salvage") end
local function StripAlpha(h) return h.solid and 1 or UI.LookAlpha("salvage", C.hudStrip[4]) end

local Place = UI.LookBox

-- Stick and Band anchor to the nearest corner or side, so art stays in place while a piece is being resized.
-- Stick: a w x h region, x and y units in from a corner of the plate.
local function Stick(t, g, corner, x, y, w, h)
	local to, inset = g.to, g.inset
	local right, bottom = corner:find("RIGHT") ~= nil, corner:find("BOTTOM") ~= nil
	local per, Px = g.per, UI.Px
	t:ClearAllPoints()
	t:SetPoint(corner, to, corner, Px(right and -inset[3] - x or inset[1] + x, per), Px(bottom and inset[4] + y or -inset[2] - y, per))
	t:SetSize(Px(w, per, 1), Px(h, per, 1))
end

-- Band: a strip along a side ("TOP", "BOTTOM", "LEFT", "RIGHT"). off: units in from the side. thick: its thickness.
-- from, upto: units in from the side's two ends (left or top first).
local function Band(t, g, side, off, thick, from, upto)
	local to, inset, per, Px = g.to, g.inset, g.per, UI.Px
	t:ClearAllPoints()
	if side == "TOP" or side == "BOTTOM" then
		local y = Px(side == "TOP" and -inset[2] - off or inset[4] + off, per)
		t:SetPoint(side .. "LEFT", to, side .. "LEFT", Px(inset[1] + from, per), y)
		t:SetPoint(side .. "RIGHT", to, side .. "RIGHT", -Px(inset[3] + upto, per), y)
		t:SetHeight(Px(thick, per, 1))
	else
		local x = Px(side == "LEFT" and inset[1] + off or -inset[3] - off, per)
		t:SetPoint("TOP" .. side, to, "TOP" .. side, x, -Px(inset[2] + from, per))
		t:SetPoint("BOTTOM" .. side, to, "BOTTOM" .. side, x, Px(inset[4] + upto, per))
		t:SetWidth(Px(thick, per, 1))
	end
end

-- Sheet: a Band with a tiling texture. size: the tile's side in units. u, v: the piece's offset in it. All bands of a
-- piece use the same offset, so the pattern continues from one to the next.
-- wide: the band's width, to stretch one tile across it. A title bar would show the repeats.
local function Sheet(t, g, side, off, thick, from, upto, size, u, v, wide)
	Band(t, g, side, off, thick, from, upto)
	local w, tall = g.w, g.tall
	local l, top, r, b
	if side == "TOP" then l, top, r, b = from, off, w - upto, off + thick
	elseif side == "BOTTOM" then l, top, r, b = from, tall - off - thick, w - upto, tall - off
	elseif side == "LEFT" then l, top, r, b = off, from, off + thick, tall - upto
	else l, top, r, b = w - off - thick, from, w - off, tall - upto end
	local hSize = wide and max(size, wide) or size
	t:SetTexCoord(u + l / hSize, u + r / hSize, v + top / size, v + b / size)
end

local function Option(h, key)
	return UI.LookOption(h, key, "salvage")
end

-- Lays out a header line: steel, then paint in your color, then `bare`, the spots where the paint is gone. The right
-- end is the left one mirrored. u: where the line starts in the tile.
local function Lay(line, parts, u)
	local wide = line:GetWidth()
	if not wide or issecretvalue(wide) or wide <= 0 then return end
	local e = min(TRIM_END, wide / 2)
	for _, pair in ipairs({ { parts.paintLeft, parts.paintRight, parts.paint }, { parts.bareLeft, parts.bareRight, parts.bare } }) do
		local left, right, run = pair[1], pair[2], pair[3]
		left:ClearAllPoints()
		left:SetPoint("TOPLEFT", line, "TOPLEFT")
		left:SetPoint("BOTTOMRIGHT", line, "BOTTOMLEFT", e, 0)
		left:SetTexCoord(0, e / TRIM_END, 0, 1)
		right:ClearAllPoints()
		right:SetPoint("TOPRIGHT", line, "TOPRIGHT")
		right:SetPoint("BOTTOMLEFT", line, "BOTTOMRIGHT", -e, 0)
		right:SetTexCoord(e / TRIM_END, 0, 0, 1)
		run:ClearAllPoints()
		run:SetPoint("TOPLEFT", line, "TOPLEFT", e, 0)
		run:SetPoint("BOTTOMRIGHT", line, "BOTTOMRIGHT", -e, 0)
		run:SetTexCoord(u, u + (wide - 2 * e) / TRIM, 0, 1)
	end
end

local lined = 0
local function Line(owner, line)
	local parts = {}
	local function Make(name, file, sublevel, color)
		local t = owner:CreateTexture(nil, "ARTWORK", nil, sublevel)
		t:SetAllPoints(line)   -- until Lay knows the width
		if file then UI.LookWear(t, file, "REPEAT", "CLAMP") end
		if color then Theme.Tint(t, color, 1) end
		parts[name] = t
		return t
	end
	local base = owner:CreateTexture(nil, "ARTWORK", nil, -2)
	base:SetAllPoints(line)
	Theme.Paint(base, LINE, 1)
	local accent = UI.LookAccent(owner)
	Make("paint", ART.paint, -1, accent)
	Make("paintLeft", ART.paintEnd, -1, accent)
	Make("paintRight", ART.paintEnd, -1, accent)
	Make("bare", ART.bare, 0)
	Make("bareLeft", ART.bareEnd, 0)
	Make("bareRight", ART.bareEnd, 0)
	lined = lined + 1
	local u = (lined * 0.618) % 1
	local function Again() Lay(line, parts, u) end
	line.salvageLay = Again   -- called by Fit: wearing the look again resets the texcoords
	if owner.HookScript and owner:HasScript("OnSizeChanged") and not (Shy.IsScriptless and Shy.IsScriptless(owner)) then
		owner:HookScript("OnSizeChanged", Again)
	end
	Again()
	C_Timer.After(0, Again)   -- a new line has no width yet
	return { base, parts.paint, parts.paintLeft, parts.paintRight, parts.bare, parts.bareLeft, parts.bareRight }, Again
end

local function Build(h, kit)
	local owner = kit.owner
	local function Tex(name, layer, sublevel, file, wrapX, wrapY)
		local t = kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
		if file then UI.LookWear(t, file, wrapX or "CLAMP", wrapY or "CLAMP") else t:SetColorTexture(1, 1, 1, 1) end
		t:Hide()   -- until Fit has a size
		return t
	end
	-- kit.Later parts are made when first needed (UI.LookMade in Fit).
	h.salvageRims = {}
	kit.Later("salvagePlates", function()
		for i = 1, 4 do h.salvageRims[i] = Tex("salvageRim" .. i, "BACKGROUND", -2) end
		Tex("salvageKick", "BACKGROUND", -2)
	end)
	Tex("salvageKickSeam", "BACKGROUND", -1)
	Tex("salvageKickLit", "BACKGROUND", -1)
	Tex("salvageLip", "BACKGROUND", -1)
	-- Four bands each, around the well.
	h.salvageGrime, h.salvageScratch = {}, {}
	for i = 1, 4 do
		h.salvageGrime[i] = Tex("salvageGrime" .. i, "BACKGROUND", -1, ART.grime, "REPEAT", "REPEAT")
		h.salvageScratch[i] = Tex("salvageScratch" .. i, "BACKGROUND", -1, ART.scratch, "REPEAT", "REPEAT")
	end
	Tex("salvageFoot", "BACKGROUND", -1, ART.foot, "REPEAT", "CLAMP")
	-- The worn edge.
	h.salvageCorners, h.salvageCornersRust = {}, {}
	for i = 1, 4 do
		h.salvageCorners[i] = Tex("salvageCorner" .. i, "BORDER", -2, ART.corners)
		h.salvageCornersRust[i] = Tex("salvageCornerRust" .. i, "BORDER", -1, ART.cornersRust)
	end
	h.salvageTop = Tex("salvageWearTop", "BORDER", -2, ART.top, "REPEAT", "CLAMP")
	h.salvageBottom = Tex("salvageWearBottom", "BORDER", -2, ART.bottom, "REPEAT", "CLAMP")
	h.salvageBottomRust = Tex("salvageWearBottomRust", "BORDER", -1, ART.bottomRust, "REPEAT", "CLAMP")
	kit.Later("salvageSides", function()
		h.salvageLeft = Tex("salvageWearLeft", "BORDER", -2, ART.left, "CLAMP", "REPEAT")
		h.salvageRight = Tex("salvageWearRight", "BORDER", -2, ART.right, "CLAMP", "REPEAT")
	end)
end

local function DressPlates(h, kin)
	if not h.salvageKick then return end
	for i = 1, 4 do
		Theme.Paint(h.salvageRims[i], function()
			local pr, pg, pb = kin.paint()
			local r, g, b = Blend(pr, pg, pb, BODY[1], BODY[2], BODY[3], RIM)
			return r, g, b, StripAlpha(h)
		end)
	end
	Theme.Paint(h.salvageKick, function()
		local r, g, b = kin.paint()
		return r, g, b, StripAlpha(h)
	end)
end

local function Dress(h)
	local kin = Kin(UI.LookAccent(h))
	local function Face() return 1, 1, 1, Through(h) end
	for i = 1, 4 do
		Theme.Tint(h.salvageGrime[i], Face)
		Theme.Tint(h.salvageScratch[i], function()
			local r, g, b = kin.scratch()
			return r, g, b, Through(h)
		end)
		Theme.Tint(h.salvageCornersRust[i], kin.rust, 1)
	end
	Theme.Tint(h.salvageBottomRust, kin.rust, 1)
	Theme.Tint(h.salvageFoot, function()
		local r, g, b = kin.rust()
		return r, g, b, Through(h)
	end)
	DressPlates(h, kin)
	Theme.Paint(h.salvageKickSeam, { 0, 0, 0, 0.75 })
	Theme.Paint(h.salvageKickLit, { 1, 1, 1, 0.10 })
	Theme.Paint(h.salvageLip, { 1, 1, 1, 0.10 })
end

-- Shows the bolt drawn for s pixels. file: the rust file, or nil for the bolt.
local function BoltCell(t, s, file)
	local u = (s - BOLTS.least) * (s + BOLTS.least + 1) / 2
	UI.LookWear(t, file or ART.bolt)
	t:SetTexCoord(u / BOLTS.w, (u + s) / BOLTS.w, 0, s / BOLTS.h)
end

-- tone: the bolt's brightness, as a number or a function returning it.
local function BoltRust(t, rust, tone)
	Theme.Tint(t, function()
		local r, g, b = rust()
		local k = type(tone) == "function" and tone() or tone
		return r * k, g * k, b * k
	end, 1)
end

local function Fit(h, g)
	local w, tall, per = g.w, g.tall, g.per
	if h.line and h.line.salvageLay then h.line.salvageLay() end
	local level = WORN[Option(h, "wear")] or WORN.worn
	local rust = Option(h, "rust") ~= false
	local head, foot, well = g.head or 0, g.foot or 0, g.well
	local calm = g.content ~= nil and head == 0 and well ~= nil
	local u, v = UI.LookSeed(h, "face")
	-- Grime and scratches: four bands around the well, or the whole plate without one.
	local grime = GRIME_A * level.grime * (calm and CALM.grime or 1)
	local scratch = SCRATCH_A * level.scratch * (calm and CALM.scratch or 1)
	local bands
	if well then
		local l, t, r, b = well[1], well[2], well[3], well[4]
		bands = { { "TOP", 1, t - 1, 1, 1 }, { "BOTTOM", 1, b - 1, 1, 1 }, { "LEFT", 1, l - 1, t, b }, { "RIGHT", 1, r - 1, t, b } }
	end
	for i = 1, 4 do
		local gt, st = h.salvageGrime[i], h.salvageScratch[i]
		local band = bands and bands[i]
		local on = (band == nil and i == 1) or (band ~= nil and band[3] > 0)
		if band and on then
			local side, from, upto = band[1], band[4], band[5]
			local headWide = head > 0 and side == "TOP" and (w - from - upto)
			Sheet(gt, g, side, band[2], band[3], from, upto, GRIME, u, v, headWide)
			Sheet(st, g, side, band[2], band[3], from, upto, SCRATCH, v, u, headWide)
		elseif on then
			for _, t in ipairs({ gt, st }) do Place(t, g, 1, 1, 1, 1) end
			gt:SetTexCoord(u, u + (w - 2) / GRIME, v, v + (tall - 2) / GRIME)
			st:SetTexCoord(v, v + (w - 2) / SCRATCH, u, u + (tall - 2) / SCRATCH)
		end
		local ga, sa = grime, scratch
		if band and band[1] == "TOP" and head > 0 then
			ga, sa = ga * 0.82, sa * 0.75   -- weaker behind the title
		end
		gt:SetAlpha(min(1, ga))
		st:SetAlpha(min(1, sa))
		gt:SetShown(on)
		st:SetShown(on)
	end
	local kicked = foot > 2
	if (calm or kicked) and UI.LookMade(h, "salvagePlates") then DressPlates(h, Kin(UI.LookAccent(h))) end
	for i, t in ipairs(h.salvageRims) do
		if calm then
			local l, top, r, b = well[1], well[2], well[3], well[4]
			local band = ({ { "TOP", 2, top - 2, 2, 2 }, { "BOTTOM", 2, b - 2, 2, 2 }, { "LEFT", 2, l - 2, top, b }, { "RIGHT", 2, r - 2, top, b } })[i]
			Band(t, g, band[1], band[2], max(0.01, band[3]), band[4], band[5])
		end
		t:SetShown(calm)
	end
	if kicked then
		Band(h.salvageKick, g, "BOTTOM", 2, foot - 2, 2, 2)
		Band(h.salvageKickSeam, g, "BOTTOM", foot - 1, 1, 2, 2)
		Band(h.salvageKickLit, g, "BOTTOM", foot - 2, 1, 2, 2)
	end
	if h.salvageKick then h.salvageKick:SetShown(kicked) end
	h.salvageKickSeam:SetShown(kicked)
	h.salvageKickLit:SetShown(kicked)
	-- A light line along the top edge.
	local lipped = head > 0 or calm
	if lipped then Band(h.salvageLip, g, "TOP", 2, 1, 2, 2) end
	h.salvageLip:SetShown(lipped)
	-- Rust along the bottom, below the well.
	local deep = min(FOOT_H, well and well[4] - 1 or tall - 2)
	local rusted = rust and deep > 0
	if rusted then
		Band(h.salvageFoot, g, "BOTTOM", 1, deep, 1, 1)
		h.salvageFoot:SetTexCoord(u, u + (w - 2) / FOOT_W, 1 - deep / FOOT_H, 1)
		h.salvageFoot:SetAlpha(FOOT_A * (calm and CALM.foot or 1))
	end
	h.salvageFoot:SetShown(rusted)
	-- The worn edge, cropped to the margin around the well.
	local ml, mt, mr, mb = WEAR, WEAR, WEAR, WEAR
	if well then ml, mt, mr, mb = min(WEAR, well[1]), min(WEAR, well[2]), min(WEAR, well[3]), min(WEAR, well[4]) end
	local wear = level.wear * (calm and CALM.wear or 1)
	local q = 0.25   -- the file has the four corners side by side
	local cells = {   -- { corner, width, height, left, right, top, bottom } (texcoords within a corner)
		{ "TOPLEFT", ml, mt, 0, ml / WEAR, 0, mt / WEAR },
		{ "TOPRIGHT", mr, mt, 1 - mr / WEAR, 1, 0, mt / WEAR },
		{ "BOTTOMLEFT", ml, mb, 0, ml / WEAR, 1 - mb / WEAR, 1 },
		{ "BOTTOMRIGHT", mr, mb, 1 - mr / WEAR, 1, 1 - mb / WEAR, 1 },
	}
	for i, t in ipairs(h.salvageCorners) do
		local c = cells[i]
		local on = c[2] > 0 and c[3] > 0
		for _, each in ipairs({ t, h.salvageCornersRust[i] }) do
			if on then
				Stick(each, g, c[1], 0, 0, c[2], c[3])
				each:SetTexCoord((i - 1 + c[4]) * q, (i - 1 + c[5]) * q, c[6], c[7])
			end
			each:SetAlpha(wear)
			each:SetShown(on)
		end
	end
	local a, b = UI.LookSeed(h, "edge")
	local across, down = w - 2 * WEAR, tall - 2 * WEAR
	if across > 0 and mt > 0 then Band(h.salvageTop, g, "TOP", 0, mt, WEAR, WEAR) end
	h.salvageTop:SetTexCoord(a, a + across / RUN, 0, mt / WEAR)
	for _, t in ipairs({ h.salvageBottom, h.salvageBottomRust }) do
		if across > 0 and mb > 0 then Band(t, g, "BOTTOM", 0, mb, WEAR, WEAR) end
		t:SetTexCoord(b, b + across / RUN, 1 - mb / WEAR, 1)
	end
	if down > 0 and (ml > 0 or mr > 0) then UI.LookMade(h, "salvageSides") end
	local left, right = h.salvageLeft, h.salvageRight
	if left then
		if down > 0 and ml > 0 then Band(left, g, "LEFT", 0, ml, WEAR, WEAR) end
		left:SetTexCoord(0, ml / WEAR, a, a + down / RUN)
		if down > 0 and mr > 0 then Band(right, g, "RIGHT", 0, mr, WEAR, WEAR) end
		right:SetTexCoord(1 - mr / WEAR, 1, b, b + down / RUN)
		left:SetAlpha(wear)
		right:SetAlpha(wear)
		left:SetShown(down > 0 and ml > 0)
		right:SetShown(down > 0 and mr > 0)
	end
	for _, t in ipairs({ h.salvageTop, h.salvageBottom, h.salvageBottomRust }) do t:SetAlpha(wear) end
	h.salvageTop:SetShown(across > 0 and mt > 0)
	h.salvageBottom:SetShown(across > 0 and mb > 0)
	h.salvageBottomRust:SetShown(across > 0 and mb > 0)
	-- Bolts: one at each end of a header and of the kick plate, and one in each corner of a rim.
	local bolts, scuffs, streaks = UI.LookPool(h, "salvageBolt", "BORDER", 2), UI.LookPool(h, "salvageScuff", "BORDER", 0),
		UI.LookPool(h, "salvageStreak", "BORDER", 1)
	local rusts = UI.LookPool(h, "salvageBoltRust", "BORDER", 3)
	local kin = Kin(UI.LookAccent(h))
	local nb, ns, nr = 0, 0, 0
	-- A streak of rust. near, far: units in from the top (from the bottom if low). cx: its middle, in from the left (from
	-- the right if right). k: its alpha.
	local function Streak(cx, near, far, k, right, low)
		if far - near <= 1 then return end
		nr = nr + 1
		local t = streaks:Get(nr)
		UI.LookWear(t, ART.streak)
		Stick(t, g, (low and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT"), cx - STREAK_W / 2, near, STREAK_W, far - near)
		t:SetTexCoord(0, 1, 0, min(1, (far - near) / STREAK_H))
		Theme.Tint(t, function()
			local r, g, b = kin.run()
			return r, g, b, k * Through(h)
		end)
		t:Show()
	end
	-- The wear around a bolt at cx, cy (in from a corner, as above), cropped to between lo and hi.
	local function Scuff(cx, cy, lo, hi, right, low)
		ns = ns + 1
		local t = scuffs:Get(ns)
		local pick, turn = UI.LookSeed(h, "scuff" .. ns)
		local j = floor(pick * 4)
		local x0, y0 = cx - SCUFF / 2, cy - SCUFF / 2
		local l, r, near, far = max(x0, 2), x0 + SCUFF, max(y0, lo), min(y0 + SCUFF, hi)
		if r <= l or far <= near then return end
		-- Texcoords within one of the file's four stamps, flipped for the right and the bottom.
		local s0, s1 = (l - x0) / SCUFF, (r - x0) / SCUFF
		if right then s0, s1 = 1 - s1, 1 - s0 end
		local t0, t1 = (near - y0) / SCUFF, (far - y0) / SCUFF
		if low then t0, t1 = 1 - t1, 1 - t0 end
		if turn < 0.5 then s0, s1 = 1 - s0, 1 - s1 end
		UI.LookWear(t, ART.scuff)
		Stick(t, g, (low and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT"), l, near, r - l, far - near)
		t:SetTexCoord((j + s0) / 4, (j + s1) / 4, t0, t1)
		t:Show()
	end
	local function Bolt(units, x, y, right, bottom, tone)
		local s = min(BOLTS.most, max(BOLTS.least, floor(units * per + 0.5)))
		nb = nb + 1
		local t, rust = bolts:Get(nb), rusts:Get(nb)
		BoltCell(t, s)
		BoltCell(rust, s, ART.boltRust)
		for _, each in ipairs({ t, rust }) do
			UI.LookStamp(h, each, floor(x * per - s / 2 + 0.5), floor(y * per - s / 2 + 0.5), s, per, right, bottom)
			each:Show()
		end
		t:SetVertexColor(tone, tone, tone, 1)
		BoltRust(rust, kin.rust, tone)
	end
	if per and w >= 3 * WEAR and tall >= 2 * WEAR then
		if head > 0 then
			local cy = 2 + (head - 2) / 2
			-- Not on menus and tooltips: their title starts at the left margin, where the bolt would be behind it.
			if not h.tip then
				for _, right in ipairs({ false, true }) do
					if level.scuffs then Scuff(8, cy, 2, head - 2, right) end
					if rust then Streak(8, cy + 2, head - 2, 1, right) end
					Bolt(BOLT, 8, cy, right, false, 1)
				end
			end
			if rust then
				-- Steps of the golden ratio, so no two streaks are close together. Capped: many would look like a pattern.
				local at = UI.LookSeed(h, "runs")
				local n = min(floor(w / RUNS_EVERY * level.runs), level.runs + 1)
				for i = 1, n do
					Streak(30 + ((at + i * 0.618) % 1) * (w - 50), 1, head - 2, RUNS_A)
				end
			end
		end
		if kicked then
			local cy = foot / 2   -- from the bottom
			for _, right in ipairs({ false, true }) do
				if level.scuffs then Scuff(8, cy, 2, foot - 2, right, true) end
				if rust then Streak(8, 2, cy - 2, 1, right, true) end
				Bolt(BOLT, 8, cy, right, true, 1)
			end
		end
		if calm then
			local x, y = well[1] / 2 + 0.5, well[2] / 2 + 0.5
			local xr, yb = well[3] / 2 + 0.5, well[4] / 2 + 0.5
			Bolt(BOLT_RIM, x, y, false, false, CALM.bolt)
			Bolt(BOLT_RIM, xr, y, true, false, CALM.bolt)
			Bolt(BOLT_RIM, x, yb, false, true, CALM.bolt)
			Bolt(BOLT_RIM, xr, yb, true, true, CALM.bolt)
		end
	end
	bolts:Done(nb)
	rusts:Done(nb)
	scuffs:Done(ns)
	streaks:Done(nr)
end

-- Buttons: grime over the face, a worn corner top left and bottom right, and a bolt in the other two.
-- In units: KEY_BOLT a bolt's size, KEY_IN its center from the edges, KEY_CHIP a worn corner's side, KEY_WIDE and
-- KEY_TALL the smallest button with bolts, KEY_FACE the grime's inset.
local KEY_BOLT, KEY_CHIP, KEY_IN, KEY_WIDE, KEY_TALL, KEY_FACE = 5, 6, 4.5, 40, 20, 1.5
local built = 0

local function KeyLay(f)
	local s = f.salvageKey
	if not s then return end
	local w, tall = f:GetSize()
	local on = f.shyKeyMake == UI.KEY_MAKES.salvage and f.shyPlate ~= false
		and w and tall and not issecretvalue(w) and not issecretvalue(tall) and w > 2 * KEY_CHIP and tall > 2 * KEY_FACE
	s.grime:SetShown(on)
	for _, t in ipairs(s.chips) do t:SetShown(on) end
	local per = UI.Per(f)
	local bolted = on and per and w >= KEY_WIDE and tall >= KEY_TALL
	for _, t in ipairs(s.bolts) do t:SetShown(bolted or false) end
	if not on then return end
	s.grime:SetTexCoord(s.u, s.u + (w - 2 * KEY_FACE) / GRIME, s.v, s.v + (tall - 2 * KEY_FACE) / GRIME)
	local c = KEY_CHIP / WEAR
	for i = 1, #s.chips, 2 do
		s.chips[i]:SetTexCoord(0, c * 0.25, 0, c)                  -- top left
		s.chips[i + 1]:SetTexCoord(1 - c * 0.25, 1, 1 - c, 1)      -- bottom right
	end
	if bolted then
		local px = min(BOLTS.most, max(BOLTS.least, floor(KEY_BOLT * per + 0.5)))
		local x = floor(KEY_IN * per - px / 2 + 0.5) / per
		for i, t in ipairs(s.bolts) do
			BoltCell(t, px, i > 2 and ART.boltRust or nil)
			local top = i % 2 == 1
			local corner = top and "TOPRIGHT" or "BOTTOMLEFT"
			t:ClearAllPoints()
			t:SetPoint(corner, f, corner, top and -x or x, top and -x or x)
			t:SetSize(px / per, px / per)
		end
	end
end

local function KeyBuild(f)
	local s = { chips = {}, bolts = {} }
	f.salvageKey = s
	built = built + 1
	s.u, s.v = (built * 0.618) % 1, (built * 0.382) % 1   -- a different part of the grime on each button
	s.grime = f:CreateTexture(nil, "BACKGROUND", nil, 2)
	UI.LookWear(s.grime, ART.grime, "REPEAT", "REPEAT")
	s.grime:SetPoint("TOPLEFT", KEY_FACE, -KEY_FACE)
	s.grime:SetPoint("BOTTOMRIGHT", -KEY_FACE, KEY_FACE)
	-- In both lists 1 and 2 are the art, 3 and 4 the rust over it.
	local kin = Kin()
	for i, corner in ipairs({ "TOPLEFT", "BOTTOMRIGHT", "TOPLEFT", "BOTTOMRIGHT" }) do
		local t = f:CreateTexture(nil, "BORDER", nil, i > 2 and 2 or 1)
		UI.LookWear(t, i > 2 and ART.cornersRust or ART.corners)
		t:SetPoint(corner)
		t:SetSize(KEY_CHIP, KEY_CHIP)
		if i > 2 then Theme.Tint(t, kin.rust, 1) end
		s.chips[i] = t
	end
	s.tone = CALM.bolt
	for i = 1, 4 do
		s.bolts[i] = f:CreateTexture(nil, "BORDER", nil, i > 2 and 3 or 2)
		if i > 2 then BoltRust(s.bolts[i], kin.rust, function() return s.tone end) end
	end
	if not (InCombatLockdown() and f:IsProtected()) and not (Shy.IsScriptless and Shy.IsScriptless(f)) then
		f:HookScript("OnSizeChanged", KeyLay)
	end
	local all = { s.grime }
	for _, list in ipairs({ s.chips, s.bolts }) do
		for _, t in ipairs(list) do all[#all + 1] = t end
	end
	return all
end

local function KeyMark(f, lit, _, primary)
	local s = f.salvageKey
	if not s then return end
	s.grime:SetVertexColor(1, 1, 1, primary and 0.3 or 0.6)
	local tone = lit and 0.8 or CALM.bolt
	for i = 1, 2 do s.bolts[i]:SetVertexColor(tone, tone, tone, 1) end
	if tone ~= s.tone then
		s.tone = tone
		for i = 3, 4 do Theme.Rewear(s.bolts[i]) end
	end
	KeyLay(f)
end

UI.KEY_MAKES.salvage = { edge = { UI.LookArt.METAL_EDGE, UI.LookArt.METAL_EDGE_SLICE }, rim = "dark", hot = true,
	lean = UI.KeyLean(PAINT, 0.4, BESIDE), prime = "dye", dye = 0.5,
	art = { name = "Salvage", rim = "white", hot = false, over = { color = Kin().hover, a = 0.9 } },
	hover = { color = Kin().hover, lift = 0.08, light = 0 },
	build = KeyBuild, mark = KeyMark }

local RING = { grey = true, key = true, fine = true, tint = Kin().ringPaint, keyTint = Kin().ringRust }

UI.LookKind("salvage", {
	name = "Salvage",
	docks = "ornate",
	divider = { lines = { { 0, "dark", 0.75 }, { 1, "metal", 0.22 } } },
	strength = 88,
	words = "Scrap steel plates bolted on, the paint chipped and streaked with rust.",
	short = "Bolted scrap steel",
	zones = { well = { color = { 0.024, 0.026, 0.024 }, alpha = 0.72, solid = 0.72, art = UI.LookArt.METAL_WELL, slice = UI.LookArt.WELL_SLICE, IN = 3, GAP = 1 } },
	options = {
		{ key = "wear", label = "Wear", kind = "choice", default = "worn", desc = "How chipped and scuffed the paint is.",
			choices = { { value = "light", text = "Light" }, { value = "worn", text = "Worn" }, { value = "battered", text = "Battered" } } },
		{ key = "rust", label = "Rust", kind = "switch", default = true, desc = "Rust runs down from the bolts and gathers along the bottom." },
	},
	density = UI.LookDense(0.625, 2),
	fill = function(r, g, b, a)
		r, g, b = Blend(r, g, b, BODY[1], BODY[2], BODY[3], TONE)
		return r, g, b, a
	end,
	strip = function(_, _, _, a, h)
		local r, g, b = Kin(UI.LookAccent(h)).paint()
		return r, g, b, a, false
	end,
	toneFill = function(r, g, b)
		local pr, pg, pb = Kin().paint()
		return Blend(r, g, b, pr, pg, pb, 0.5)
	end,
	shade = 0.75, inset = 1, border = 2, rims = false,
	ring = function() return UI.LookRingFiles(Shy.MEDIA .. "RingSalvage", RING) end,
	surface = { file = ART.grime, alpha = 0.6 },
	bar = "chipped", slot = "sunken", ground = "rust",
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line, lineAlpha = 0,
	face = { "salvageGrime1", "salvageGrime2", "salvageGrime3", "salvageGrime4",
		"salvageScratch1", "salvageScratch2", "salvageScratch3", "salvageScratch4", "salvageFoot", "salvageStreak" },
	tail = function(h)
		local level = WORN[Option(h, "wear")] or WORN.worn
		return "Salvage", { { layer = "Edge", color = { 1, 1, 1 }, alpha = level.wear } },
			{ { fill = true }, { file = ART.grime, tile = GRIME, color = { 1, 1, 1 }, alpha = GRIME_A * level.grime } }
	end,
	edge = { "salvageRim1", "salvageRim2", "salvageRim3", "salvageRim4", "salvageKick", "salvageKickSeam", "salvageKickLit",
		"salvageLip", "salvageCorner1", "salvageCorner2", "salvageCorner3", "salvageCorner4", "salvageCornerRust1",
		"salvageCornerRust2", "salvageCornerRust3", "salvageCornerRust4", "salvageWearTop", "salvageWearBottom",
		"salvageWearBottomRust", "salvageWearLeft", "salvageWearRight", "salvageBolt", "salvageBoltRust", "salvageScuff" },
})
