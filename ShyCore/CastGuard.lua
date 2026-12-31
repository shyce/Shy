-- Overlay frames for cast bars, used by the nameplates and by the unit frame and player cast bars.
--
-- UI.CastCoat, for a cast that can be interrupted: a gloss over the fill and a metal rim around the bar and its icon.
--   local coat = UI.CastCoat(bar)     creates the frame, one frame level above `bar`
--   UI.CastCoat(bar, true)            for a bar that's framed by the theme's art: the metal rim is hidden until
--                                     coat:Paint gets a line. The fill is darkened toward its start, so a name on it is
--                                     readable without a heavy outline, and gets the look's material (UI.CastArt)
--   coat:Lay(k, icon, per)            sets sizes and anchors. k: scale, the bar's height / GUARD.TALL. icon: the region
--                                     to put a rim around, or false for none. per: screen pixels per unit, to round the
--                                     icon's rim to whole pixels. nil: not rounded
--   coat:Paint(line)                  sets the colors. line: rim color { r, g, b } for a cast you can interrupt, drawn
--                                     brighter. nil: the theme's metal. Returns early if nothing changed
--
-- UI.CastGuard, for a cast that can't be interrupted: a gem texture over the fill, and a shield over the icon.
--   local guard = UI.CastGuard(bar)   creates a StatusBar two frame levels above `bar`, hidden. The caller sets the same
--                                     values or timer on it as on `bar`
--   UI.CastGuard(bar, true)           creates a Frame anchored to the end of the bar's fill texture instead. It follows
--                                     the fill without values, for a bar whose values Blizzard sets
--   guard:Lay(k, badge, tall)         sets sizes and anchors. k: as for the coat. badge: false hides the shield, a region
--                                     centers the shield on it, true or nil places it left of the bar. tall: the
--                                     shield's height, nil for GUARD.SHIELD * k
--   guard:Paint()                     sets the theme's colors. Returns early if nothing changed
-- A guard has nine textures or more, so create it on the first cast that needs it.
--
-- Whether a cast can be interrupted can be secret, so callers switch the two frames by alpha:
-- guard:SetAlphaFromBoolean(locked, 1, 0) and coat:SetAlphaFromBoolean(locked, 0, 1). Neither has an OnUpdate.
--
--   UI.CastSlices(owner, file, share, layer, sub) -> { left, middle, right }   creates one image as three textures. The
--                                     ends are `share` (0 to 1) of the image each, and the middle is stretched
--   UI.CastRimRound(slices, region, k)   anchors three slices of CastRim around a region. k: as for the coat
--   UI.CastColors() -> colors, stamp  the theme's colors: colors.stone, fire, rim and setting. stamp increases each time
--                                     they change
--   UI.CastArt() -> { file, color, dark, alpha, hard } or nil   the look's `castArt` (UI.LookKind)
--   UI.CastStop() -> { fill, line }   colors for a cast you can interrupt: the bar's fill, and `line` for coat:Paint

local ADDON, ns = ...
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA

-- Sizes for a bar TALL units high. The art is drawn for these.
--   AT          from the shield's middle to the bar's left edge
--   SHIELD      the shield's square
--   CUT, LAP    the stone's cut end: its width, and how far it overlaps the fill
--   RIM         the metal round the bar: its height, how far it runs past the left and right edge, and one end's width
--   ENDS        that end as a share of the texture
--   PAST        how far the icon's metal goes past the icon
--   SHINE       how strong the second, added rim of a cast you can stop is
--   BACK, BODY, FIRE   how bright the stone's color is on the empty bar, the full bar and the shield's inner light
--   SATURATE    the stone's saturation, as a multiple of the accent's
--   NEAR        an accent this close to the metal (0 to 1 a channel) gets a lighter stone and darker metal
--   DEPTH, ART  for UI.CastCoat(bar, true): alpha of the shade at the fill's start, and of the look's material
--   METAL       how bright the rim and the shield's setting are. METAL_NEAR: the same for an accent that is NEAR
local GUARD = { TALL = 9, AT = 6.3, SHIELD = 22, CUT = 3, LAP = 0.5, RIM = { 12.67, 1.6, 1.63, 5.07 }, ENDS = 48 / 240,
	PAST = 1.83, SHINE = 0.6, BACK = 0.05, BODY = 0.92, FIRE = 0.45, SATURATE = 1.35, NEAR = 0.24,
	METAL = { rim = 0.92, setting = 1 }, METAL_NEAR = { rim = 0.80, setting = 0.88 }, DEPTH = 0.38, ART = 0.5 }
UI.GUARD = GUARD

-- Worked out again after a theme change. `stamp` goes up each time.
local colors, stamp, stale = { stone = {}, fire = {}, rim = {}, setting = {} }, 0, true
local function Mix(out, r, g, b, k, white)
	white = white or 0
	out[1], out[2], out[3] = r * k + white, g * k + white, b * k + white
end
function UI.CastColors()
	if not stale then return colors, stamp end
	stale, stamp = false, stamp + 1
	local r, g, b = Theme.Accent()
	local metal = Theme.skin.metal
	local h, s, l = Theme.ToHSL(r, g, b)
	local near = math.max(math.abs(r - metal[1]), math.abs(g - metal[2]), math.abs(b - metal[3])) < GUARD.NEAR
	if not near then
		r, g, b = Theme.FromHSL(h, math.min(1, s * GUARD.SATURATE), l)
	elseif s < 0.25 then
		-- A grey accent has no more color to give, so its stone is close to white.
		r, g, b = r + (1 - r) * 0.6, g + (1 - g) * 0.6, b + (1 - b) * 0.6
	else
		r, g, b = Theme.FromHSL(h, math.min(1, s * 1.8), math.min(0.7, l + 0.08))
	end
	local dark = near and GUARD.METAL_NEAR or GUARD.METAL
	Mix(colors.stone, r, g, b, 1)
	Mix(colors.fire, r, g, b, 1 - GUARD.FIRE, GUARD.FIRE)
	Mix(colors.rim, metal[1], metal[2], metal[3], dark.rim)
	Mix(colors.setting, metal[1], metal[2], metal[3], dark.setting)
	return colors, stamp
end
Shy:On("SHY_THEME", function() stale = true end)

-- Colors for a cast you can interrupt. CastStop returns the entry whose hue is further from the accent's, so the bar is
-- distinct from a normal cast. hue: the fill's, in degrees.
local STOP = {
	{ hue = 198, fill = { 0.10, 0.60, 0.86 }, line = { 0.62, 0.92, 1.00 } },
	{ hue = 32,  fill = { 0.90, 0.51, 0.09 }, line = { 1.00, 0.86, 0.52 } },
}
local stop = {}   -- cached result: r, g, b is the accent it was picked for, now is the entry
function UI.CastStop()
	local r, g, b = Theme.Accent()
	if stop.r == r and stop.g == g and stop.b == b then return stop.now end
	stop.r, stop.g, stop.b = r, g, b
	local hue, best = Theme.ToHSL(r, g, b), -1
	for _, each in ipairs(STOP) do
		local off = math.abs(hue - each.hue)
		off = math.min(off, 360 - off)
		if off > best then best, stop.now = off, each end
	end
	return stop.now
end

local function Piece(owner, file, layer, sub)
	local t = owner:CreateTexture(nil, layer, nil, sub)
	UI.Mipped(t, MEDIA .. file, "CLAMP", "CLAMP")
	return t
end

function UI.CastSlices(owner, file, share, layer, sub)
	local left, middle, right = Piece(owner, file, layer, sub), Piece(owner, file, layer, sub), Piece(owner, file, layer, sub)
	left:SetTexCoord(0, share, 0, 1)
	middle:SetTexCoord(share, 1 - share, 0, 1)
	right:SetTexCoord(1 - share, 1, 0, 1)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
	return { left, middle, right }
end

-- Puts the metal's three slices round `bar`.
local function LayRim(slices, bar, k)
	local rim, left, right = GUARD.RIM, slices[1], slices[3]
	left:SetPoint("LEFT", bar, "LEFT", -rim[2] * k, 0)
	left:SetSize(rim[4] * k, rim[1] * k)
	right:SetPoint("RIGHT", bar, "RIGHT", rim[3] * k, 0)
	right:SetSize(rim[4] * k, rim[1] * k)
end
UI.CastRimRound = LayRim
local function Tint(slices, color, alpha)
	for _, piece in ipairs(slices) do piece:SetVertexColor(color[1], color[2], color[3], alpha or 1) end
end

function UI.CastArt()
	local art = UI.LookSays("castArt")
	if type(art) == "function" then art = art() end
	return art or nil
end

-- Lays the look's material over the fill. The texture repeats every 256 units from the fill's left edge, so it's
-- uncovered as the fill grows and isn't stretched. The region's scale of 0.5 gives it two texels a unit.
local function LayArt(coat)
	local art, t = UI.CastArt(), coat.art
	if not art then
		if t then t:Hide() end
		return
	end
	if not t then
		t = coat:CreateTexture(nil, "ARTWORK", nil, -1)
		coat.art = t
		t:SetScale(0.5)
		if coat.fill then t:SetAllPoints(coat.fill) end
	end
	UI.Mipped(t, MEDIA .. "CastArt" .. art.file, "REPEAT", "CLAMP")
	t:SetHorizTile(true)
	t:SetBlendMode(art.dark and "BLEND" or "ADD")
	local light = Theme.light
	if art.dark then
		t:SetVertexColor(0, 0, 0)
	elseif art.color then
		t:SetVertexColor(1, 1, 1)
	else
		t:SetVertexColor(light[1], light[2], light[3])
	end
	t:SetAlpha(art.alpha or GUARD.ART)
	t:Show()
end

local Coat = {}
function Coat:Lay(k, icon, per)
	-- A status bar can get a new fill texture with the theme.
	local fill = self.bar:GetStatusBarTexture()
	if fill ~= self.fill then
		self.fill = fill
		self.gloss:SetAllPoints(fill)
		if self.depth then self.depth:SetAllPoints(fill) end
		if self.art then self.art:SetAllPoints(fill) end
	end
	if self.k ~= k then
		self.k = k
		LayRim(self.rim, self.bar, k)
		if self.shine then LayRim(self.shine, self.bar, k) end
	end
	local ring = self.ring
	ring:SetShown(icon ~= false)
	if icon and (self.icon ~= icon or self.ringK ~= k) then
		self.icon, self.ringK = icon, k
		local past = UI.Px(GUARD.PAST * k, per)
		ring:SetPoint("TOPLEFT", icon, -past, past)
		ring:SetPoint("BOTTOMRIGHT", icon, past, -past)
	end
end
function Coat:Paint(line)
	local c, now = UI.CastColors()
	line = line or c.rim
	if self.stamp == now and self.line == line then return end
	Tint(self.rim, line)
	if self.stamp ~= now then
		self.ring:SetVertexColor(c.rim[1], c.rim[2], c.rim[3])
		if self.depth then LayArt(self) end
	end
	self.stamp, self.line = now, line
	local bright = line ~= c.rim
	if self.depth then
		for _, piece in ipairs(self.rim) do piece:SetShown(bright) end
	end
	if bright and not self.shine then
		self.shine = UI.CastSlices(self, "CastRim", GUARD.ENDS, "OVERLAY", 2)
		for _, piece in ipairs(self.shine) do piece:SetBlendMode("ADD") end
		if self.k then LayRim(self.shine, self.bar, self.k) end
	end
	local shine = self.shine
	if not shine then return end
	if shine.on ~= bright then
		shine.on = bright
		for _, piece in ipairs(shine) do piece:SetShown(bright) end
	end
	if bright and shine.line ~= line then
		shine.line = line
		Tint(shine, line, GUARD.SHINE)
	end
end

function UI.CastCoat(bar, deep)
	local coat = CreateFrame("Frame", nil, bar)
	coat:SetAllPoints()
	coat:SetFrameLevel(bar:GetFrameLevel() + 1)
	coat.bar = bar
	for name, fn in pairs(Coat) do coat[name] = fn end
	coat.gloss = Piece(coat, "CastGloss", "ARTWORK", 1)
	if deep then
		coat.depth = coat:CreateTexture(nil, "ARTWORK", nil, 0)
		coat.depth:SetTexture("Interface\\Buttons\\WHITE8X8")
		Shy.Gradient(coat.depth, "HORIZONTAL", 0, 0, 0, GUARD.DEPTH, 0, 0, 0, 0)
	end
	coat.rim = UI.CastSlices(coat, "CastRim", GUARD.ENDS, "OVERLAY", 1)
	coat.ring = Piece(coat, "CastIconRim", "OVERLAY", 3)
	return coat
end

-- Anchors for UI.CastGuard(bar, true). The gem texture (`stone`) always has the bar's full width, and `back`, a dark
-- texture, covers the part to the right of the fill's end.
local function Follow(guard, k)
	local bar, fill = guard.bar, guard.bar:GetStatusBarTexture()
	if not fill or guard.fill == fill and guard.k == k then return end
	guard.fill = fill
	guard.stone:SetPoint("TOPLEFT", bar)
	guard.stone:SetPoint("BOTTOMRIGHT", bar, -GUARD.CUT * k, 0)
	guard.back:SetPoint("TOPLEFT", fill, "TOPRIGHT", (GUARD.LAP - GUARD.CUT) * k, 0)
	guard.back:SetPoint("BOTTOMRIGHT", bar)
	guard.cut:SetPoint("TOPRIGHT", fill)
	guard.cut:SetPoint("BOTTOMRIGHT", fill)
	guard.cut:SetWidth(GUARD.CUT * k)
end

local Guard = {}
function Guard:Lay(k, badge, tall)
	local over = type(badge) == "table" and badge or nil
	badge, tall = badge ~= false, tall or GUARD.SHIELD * k
	if self.stone then Follow(self, k) end
	if self.k ~= k then
		if not self.stone then
			self:SetPoint("TOPLEFT", self.bar)
			self:SetPoint("BOTTOMRIGHT", self.bar, -GUARD.CUT * k, 0)
			self.cut:SetPoint("TOPLEFT", self.fill, "TOPRIGHT", -GUARD.LAP * k, 0)
			self.cut:SetPoint("BOTTOMLEFT", self.fill, "BOTTOMRIGHT", -GUARD.LAP * k, 0)
			self.cut:SetWidth(GUARD.CUT * k)
		end
		LayRim(self.rim, self.bar, k)
	end
	if self.k ~= k or self.over ~= over or self.tall ~= tall then
		for _, layer in ipairs(self.shield) do
			if over then
				layer:SetPoint("CENTER", over)
			else
				layer:SetPoint("CENTER", self.bar, "LEFT", -GUARD.AT * k, 0)
			end
			layer:SetSize(tall, tall)
		end
	end
	self.k, self.over, self.tall = k, over, tall
	if self.badge ~= badge then
		self.badge = badge
		for _, layer in ipairs(self.shield) do layer:SetShown(badge) end
	end
end
function Guard:Paint()
	local c, now = UI.CastColors()
	if self.stamp == now then return end
	self.stamp = now
	local stone, body = c.stone, GUARD.BODY
	if self.stone then
		self.back:SetVertexColor(stone[1] * GUARD.BACK, stone[2] * GUARD.BACK, stone[3] * GUARD.BACK, 1)
		self.stone:SetVertexColor(stone[1] * body, stone[2] * body, stone[3] * body)
	else
		self.back:SetColorTexture(stone[1] * GUARD.BACK, stone[2] * GUARD.BACK, stone[3] * GUARD.BACK, 1)
		self:SetStatusBarColor(stone[1] * body, stone[2] * body, stone[3] * body)
	end
	self.cut:SetVertexColor(stone[1] * body, stone[2] * body, stone[3] * body)
	Tint(self.rim, c.rim)
	self.shield[1]:SetVertexColor(stone[1], stone[2], stone[3])
	self.shield[2]:SetVertexColor(c.fire[1], c.fire[2], c.fire[3])
	self.shield[3]:SetVertexColor(c.setting[1], c.setting[2], c.setting[3])
end

function UI.CastGuard(bar, follows)
	local guard = CreateFrame(follows and "Frame" or "StatusBar", nil, bar)
	guard:Hide()
	guard:SetFrameLevel(bar:GetFrameLevel() + 2)
	guard.bar = bar
	for name, fn in pairs(Guard) do guard[name] = fn end
	guard.back = guard:CreateTexture(nil, "BACKGROUND", nil, 2)
	guard.cut = Piece(guard, "CastBarEnd", "ARTWORK", 1)
	if follows then
		guard:SetAllPoints(bar)
		guard.stone = Piece(guard, "CastBar", "BACKGROUND", 1)
		guard.back:SetTexture("Interface\\Buttons\\WHITE8X8")
		-- Clips both to the bar: while the fill is narrower than `cut`, they would extend past the bar's left edge.
		local mask = guard:CreateMaskTexture()
		mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(bar)
		guard.back:AddMaskTexture(mask)
		guard.cut:AddMaskTexture(mask)
	else
		guard.back:SetAllPoints(bar)
		guard:SetStatusBarTexture(MEDIA .. "CastBar")
		guard.fill = guard:GetStatusBarTexture()
		UI.Mipped(guard.fill, MEDIA .. "CastBar", "CLAMP", "CLAMP")
		guard.fill:SetHorizTile(false)   -- a status bar's texture set to tile draws nothing
	end
	guard.rim = UI.CastSlices(guard, "CastRim", GUARD.ENDS, "OVERLAY", 1)
	guard.shield = { Piece(guard, "CastStone", "OVERLAY", 2), Piece(guard, "CastFire", "OVERLAY", 3), Piece(guard, "CastSetting", "OVERLAY", 4) }
	guard.shield[2]:SetBlendMode("ADD")
	return guard
end
