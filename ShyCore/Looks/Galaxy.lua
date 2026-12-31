-- The Galaxy look: black glass with a night sky inside it, in an iridescent rim. Your color is the halo around a piece,
-- the glow under its head's line and a tint in the clouds.
--
-- There is one sky for the whole screen, in three layers, and each piece is a window onto the part behind it. The
-- layers shift by different amounts as you move the cursor or turn (parallax), nearest most. One clock does that, only
-- while a piece is shown, and it stops once nothing moves. The game animates the stars and the halo, with no Lua.
local UI, Theme = Shy.UI, Shy.Theme
local MEDIA = Shy.MEDIA
local Blend = UI.LookBlend
local floor, min = math.floor, math.min

local SLAB = UI.LookSlab
local WHITE = { 1, 1, 1 }
-- The glass color by sky (the Space option).
--   TONE           how far the fill blends to it
--   STRIP          how far a header's strip blends on, to UI.LookSlab
--   FILL, STRIP_A  alpha of the fill and the strip over the sky, so it shows through
--   SHADE          the shadow under a piece
local GLASSES = { violet = { 0.012, 0.014, 0.035 }, ember = { 0.040, 0.012, 0.012 }, deep = { 0.004, 0.020, 0.048 } }
local TONE, STRIP, FILL, STRIP_A, SHADE = 0.9, 0.5, 0.78, 0.5, 0.9

-- Sizes are in units, times in seconds. A..._SLICE is a nine slice's margin.
--   SKY, SKY_A      the sky's tile, and its alpha by the Sky option
--   KEY_A, GLASS_A  alpha of the clouds in your color, and of the reflection
--   LAYERS          far to near. cursor: units of shift with the cursor at the screen's edge. turns: tiles per full
--                   turn of your character, whole numbers so the sky meets itself.
--   PERIOD          seconds between the clock's ticks
--   EASE            share of the remaining way the view moves each tick; SETTLED: near enough to stop
--   HALO, HALO_A    how far the halo reaches past the piece, and its alpha
--   BREATH          { lowest alpha, seconds } of the halo's pulse
--   HAIR, HAIR_BAND the head line's tile and height
--   GLINT...        twinkling stars: size, square units for each, most on a piece, seconds lit, { least, most } seconds
--                   between, and how far they stay from the edge
--   STREAK...       shooting stars: length, height, square units for each, most on a piece, how far they travel, then
--                   { least, most } seconds to cross and to rest
local M = {
	SKY = 1024, SKY_A = { dim = 0.65, bright = 0.95 }, KEY_A = 0.45, GLASS_A = 0.9,
	-- Without it the ember sky's yellows look olive through the glass.
	SKY_TINT = { ember = { 1, 0.72, 0.5 } },
	-- Alpha of the far and near stars. The near ones are soft because text sits over them.
	STARS_A = { 0.85, 0.55 },
	-- { alpha, size share } of a twinkling star below the head, so it isn't taken for a mark in the text.
	GLINT_FAINT = { 0.35, 0.75 },
	LAYERS = { { name = "galaxyNeb", tile = 1024, cursor = 10, turns = 1 }, { name = "galaxyFar", tile = 192, cursor = 26, turns = 2 },
		{ name = "galaxyNear", tile = 256, cursor = 70, turns = 4 } },
	PERIOD = 1 / 30, EASE = 0.22, SETTLED = 0.0015,
	DEPTH_SLICE = 32, BEZEL_SLICE = 10, HALO_SLICE = 16, HALO = 12, HALO_A = 0.36, BREATH = { 0.7, 5.5 },
	HAIR = 128, HAIR_BAND = 6,
	GLINT = 16, GLINT_AREA = 2600, GLINTS = 24, GLINT_LONG = 1.4, GLINT_WAIT = { 2.5, 9 }, GLINT_CLEAR = 10,
	STREAK = 48, STREAK_TALL = 8, STREAK_AREA = 24000, STREAKS = 3, STREAK_RUN = 70, STREAK_TIME = { 1.2, 2.0 }, STREAK_REST = { 9, 22 },
	-- The Line option: { file name part, border }. The border is the rim, its glow and a gap, so nothing in a piece
	-- touches the rim. CLEAR: how much further in a window's content starts.
	WEIGHTS = { fine = { "Fine", 5 }, medium = { "Medium", 6 }, bold = { "Bold", 7 } }, CLEAR = 2,
	-- Mini housings (h.mini: plaques, tooltips, drawers) have a finer rim. RING: UI.LookRingFiles' spec.
	MINI_SLICE = 6, MINI_BORDER = 4, RING = { key = true, light = true, glow = 0.5 },
	PARTS = { "galaxyHalo", "galaxyNeb", "galaxySkyKey", "galaxyFar", "galaxyNear", "galaxyGlass", "galaxyDepth", "galaxyBezel" },
	STAR_POOLS = { "galaxyGlint", "galaxyStreak" }, NONE = {},
	GLINT_SALT = {}, STREAK_SALT = {},   -- each star's seed salt, made once so Fit builds no strings
}
for i = 1, M.GLINTS do M.GLINT_SALT[i] = "glint" .. i end
for i = 1, M.STREAKS do M.STREAK_SALT[i] = "streak" .. i end
local lines = setmetatable({}, { __mode = "k" })   -- owner -> the sets Line made on it
local SPACES = { violet = "Violet", ember = "Ember", deep = "Deep" }   -- Space option -> file name part
local CAST_ART = {}   -- the same -> the cast bar's material
for key, name in pairs(SPACES) do CAST_ART[key] = { file = "Stars" .. name, color = true, alpha = 0.8 } end

-- x here and below: a housing, a frame, or nil for the theme's setting.
local function Option(x, key)
	return UI.LookOption(x, key, "galaxy")
end

local function Weight(x)
	return M.WEIGHTS[Option(x, "edge")] or M.WEIGHTS.medium
end

local function Glass(x)
	return GLASSES[Option(x, "space")] or GLASSES.violet
end

-- The same for windows, so their sky is never brighter than the pieces around them.
local function Through()
	return UI.LookThrough("galaxy")
end

local function Lift(accent, k)
	local r, g, b = accent()
	return r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
end

-- Returns a housing's color functions for Theme.Tint, made once and kept on it.
local function Inks(h)
	local inks = h.galaxyInks
	if inks then return inks end
	inks = {
		neb = function()
			local tint = h.galaxyTint or WHITE
			return tint[1], tint[2], tint[3], (h.galaxySkyA or M.SKY_A.dim) * Through()
		end,
		far = function() return 1, 1, 1, M.STARS_A[1] * Through() end,
		near = function() return 1, 1, 1, M.STARS_A[2] * Through() end,
		key = function()
			local r, g, b = UI.LookAccent(h)()
			return r, g, b, M.KEY_A * Through()
		end,
		glass = function() return 1, 1, 1, M.GLASS_A * Through() end,
		halo = function()
			local r, g, b = Lift(UI.LookAccent(h), 0.2)
			return r, g, b, M.HALO_A * Through()
		end,
		glint = function() return Lift(UI.LookAccent(h), 0.75) end,
		streak = function() return Lift(UI.LookAccent(h), 0.6) end,
	}
	h.galaxyInks = inks
	return inks
end

-- ------------------------------------------------------------------ the sky and its parallax
-- The view: x and y from the cursor, spin from turning. It eases toward tx, ty and tspin.
--   lx, ly, lspin  the view the sky was last drawn for
--   n              counts those redraws
--   last           your facing at the last tick
local eye = { x = 0, y = 0, spin = 0, tx = 0, ty = 0, tspin = 0, lx = 0, ly = 0, lspin = 0, n = 0, last = nil }
local live = setmetatable({}, { __mode = "k" })    -- housing -> true while it has this look
local seen = {}                                    -- a list of those visible at the last sweep
local clock = CreateFrame("Frame")
local driver
local hooked = setmetatable({}, { __mode = "k" })  -- owner -> true once its OnShow is hooked
local sweep, swept = 0, true                       -- ticks since the last sweep; whether one ran since the clock woke
local abs, pi = math.abs, math.pi
-- Every SWEEP ticks the clock checks which pieces are visible and where. MOVED and SHIFT: the units a piece, or the
-- nearest layer, must move before the sky is drawn again.
local SWEEP, MOVED, SHIFT = 3, 0.4, 0.3
local NEAR = M.LAYERS[#M.LAYERS]
local NEAR_SPIN = NEAR.turns * NEAR.tile

-- Draws the three layers for a housing's place on screen and the view.
-- h.galaxyAt: { left, top (down from the screen's top), scale }, all in UIParent's units.
local function Coords(h)
	local w, tall, at = h.galaxyW, h.galaxyH, h.galaxyAt
	if not (w and at) then return end
	local x, y, k = at[1], at[2], at[3]
	local ex, ey, spin = 0, 0, 0
	if h.galaxyParallax then ex, ey, spin = eye.x, eye.y, eye.spin end
	for i = 1, #M.LAYERS do
		local layer = M.LAYERS[i]
		local tile = layer.tile
		local u = ((x - ex * layer.cursor) / tile + spin * layer.turns) % 1
		local v = ((y - ey * layer.cursor) / tile) % 1
		h[layer.name]:SetTexCoord(u, u + w * k / tile, v, v + tall * k / tile)
	end
	h.galaxyEye = eye.n   -- a piece hidden for a while has an old one, and the next sweep draws it again
end

-- Reads where a housing is into h.galaxyAt. Returns true if it moved. us, height: UIParent's scale and height.
-- A place that can't be read (h.told: a nameplate; or a secret) becomes a fixed one from the seed.
local function Place(h, us, height)
	local owner = h.owner
	local os, left, top
	if not h.told then os, left, top = owner:GetEffectiveScale(), owner:GetLeft(), owner:GetTop() end
	local k = (us and os and us > 0 and not issecretvalue(us) and not issecretvalue(os)) and os / us or 1
	local x, y
	if left and top and height and not issecretvalue(left) and not issecretvalue(top) then
		x, y = left * k, height - top * k
	else
		x, y = UI.LookSeed(h, "sky")
		x, y = x * M.SKY, y * M.SKY
	end
	local at = h.galaxyAt
	if not at then
		at = {}
		h.galaxyAt = at
	elseif abs(x - at[1]) <= MOVED and abs(y - at[2]) <= MOVED and k == at[3] then
		return false
	end
	at[1], at[2], at[3] = x, y, k
	return true
end

-- Coords, plus the clouds in your color, which have no parallax.
local function Whole(h)
	Coords(h)
	local at, w, tall = h.galaxyAt, h.galaxyW, h.galaxyH
	local ku, kv = (at[1] / M.SKY + 0.41) % 1, (at[2] / M.SKY + 0.23) % 1
	h.galaxySkyKey:SetTexCoord(ku, ku + w * at[3] / M.SKY, kv, kv + tall * at[3] / M.SKY)
end

local function Lay(h)
	if not h.galaxyW then return end
	local us, height = UIParent:GetEffectiveScale(), UIParent:GetHeight()
	if issecretvalue(height) then height = nil end
	Place(h, us, height)
	Whole(h)
end

-- Reads the view to ease toward. tx, ty: the cursor, -0.5 to 0.5 across the screen. tspin: turns made so far, summed
-- from each change of facing so it doesn't jump where facing wraps.
local function Look()
	local cx, cy = GetCursorPosition()
	local scale, width, height = UIParent:GetEffectiveScale(), UIParent:GetWidth(), UIParent:GetHeight()
	if cx and scale and scale > 0 and width and width > 0 and height and height > 0 then
		eye.tx = math.max(-0.5, math.min(0.5, cx / scale / width - 0.5))
		eye.ty = math.max(-0.5, math.min(0.5, 0.5 - cy / scale / height))
	end
	local facing = GetPlayerFacing and GetPlayerFacing()
	if facing and not issecretvalue(facing) then
		if eye.last then
			local d = (facing - eye.last + pi) % (2 * pi) - pi
			eye.tspin = eye.tspin + d / (2 * pi)
		end
		eye.last = facing
	end
end

-- The clock. It ticks every M.PERIOD on a timer, until it returns false.
driver = Shy.Driver(clock, "look: the galaxy's sky", function()
	Look()
	local settled, easing = M.SETTLED / 4, false
	local d = eye.tx - eye.x
	if abs(d) > settled then eye.x, easing = eye.x + d * M.EASE, true end
	d = eye.ty - eye.y
	if abs(d) > settled then eye.y, easing = eye.y + d * M.EASE, true end
	d = eye.tspin - eye.spin
	if abs(d) > settled then eye.spin, easing = eye.spin + d * M.EASE, true end
	local slid = abs(eye.x - eye.lx) * NEAR.cursor > SHIFT or abs(eye.y - eye.ly) * NEAR.cursor > SHIFT
		or abs(eye.spin - eye.lspin) * NEAR_SPIN > SHIFT
	if slid then eye.lx, eye.ly, eye.lspin, eye.n = eye.x, eye.y, eye.spin, eye.n + 1 end
	sweep = sweep + 1
	if sweep >= SWEEP then
		sweep, swept = 0, true
		local us, height = UIParent:GetEffectiveScale(), UIParent:GetHeight()
		if issecretvalue(height) then height = nil end
		local n = 0
		for h in pairs(live) do
			if h.look ~= "galaxy" then
				live[h] = nil
			elseif h.galaxyW and h.owner:IsVisible() then
				n = n + 1
				seen[n] = h
				if Place(h, us, height) then
					Whole(h)
				elseif h.galaxyParallax and h.galaxyEye ~= eye.n then
					Coords(h)
				end
			end
		end
		for i = n + 1, #seen do seen[i] = nil end
		if n == 0 then return false end
	elseif slid then
		for i = 1, #seen do
			local h = seen[i]
			if h.look == "galaxy" and h.galaxyParallax then Coords(h) end
		end
	end
	-- While you move or turn, your facing can change at any tick.
	return easing or slid or not swept or (seen[1] ~= nil and Shy.Moving())
end, nil, M.PERIOD)

-- Starts the clock with a sweep, if any piece is visible. A hidden one starts it from its OnShow (Watch).
local function Wake()
	local any = false
	for h in pairs(live) do
		if h.look ~= "galaxy" then
			live[h] = nil
		else
			local visible = h.owner:IsVisible()
			if issecretvalue(visible) or visible then
				any = true
				break
			end
		end
	end
	if not any then
		-- Emptied so moving the cursor doesn't start the clock.
		for i = #seen, 1, -1 do seen[i] = nil end
		return
	end
	swept = false
	driver:Wake()
end
local function Cursor()
	if seen[1] then driver:Wake() end
end
Shy:On("SHY_MOVING", function(on) if on then Cursor() end end)
local function Watch(owner)
	if hooked[owner] or not owner.HookScript or (Shy.IsScriptless and Shy.IsScriptless(owner)) then return end
	if owner.IsProtected and owner:IsProtected() and InCombatLockdown() then return end
	hooked[owner] = pcall(owner.HookScript, owner, "OnShow", Wake)
end
for _, event in ipairs({ "SHY_HUD_MOVED", "SHY_HUD_RESIZED", "SHY_HUD_SCALED", "SHY_HUD_LAYOUT", "SHY_HUD_RELAID",
	"SHY_HUD_PLACES", "SHY_CONSOLE", "SHY_WINGS", "SHY_COCKPIT", "SHY_THEME" }) do
	Shy:On(event, Wake)
end

-- ------------------------------------------------------------------ built, dressed, fitted
local function Build(h, kit)
	local owner = kit.owner
	local function Tex(name, layer, sublevel)
		return kit.Reg(name, owner:CreateTexture(nil, layer, nil, sublevel))
	end
	UI.LookWear(Tex("galaxyHalo", "BACKGROUND", -7), MEDIA .. "GalaxyHalo", nil, nil, M.HALO_SLICE)
	h.galaxyHalo:SetBlendMode("ADD")
	kit.Out(h.galaxyHalo, M.HALO)
	-- The face, bottom up. The nebula is under the housing's fill, the rest over it.
	Tex("galaxyNeb", "BACKGROUND", -7)
	UI.LookWear(Tex("galaxySkyKey", "BACKGROUND", -5), MEDIA .. "GalaxySkyKey", "REPEAT", "REPEAT")
	UI.LookWear(Tex("galaxyFar", "BACKGROUND", -4), MEDIA .. "GalaxyStarsFar", "REPEAT", "REPEAT")
	UI.LookWear(Tex("galaxyNear", "BACKGROUND", -3), MEDIA .. "GalaxyStarsNear", "REPEAT", "REPEAT")
	for _, name in ipairs({ "galaxyNeb", "galaxySkyKey", "galaxyFar", "galaxyNear" }) do kit.Out(h[name], -1) end
	UI.LookWear(Tex("galaxyGlass", "BACKGROUND", -2), MEDIA .. "GalaxyGlass")
	h.galaxyGlass:SetBlendMode("ADD")
	kit.Out(h.galaxyGlass, -1)
	-- The shadow inside the rim, then the rim.
	UI.LookWear(Tex("galaxyDepth", "BORDER", 0), MEDIA .. "GalaxyDepth", nil, nil, M.DEPTH_SLICE)
	kit.Out(h.galaxyDepth, -1)
	Tex("galaxyBezel", "BORDER", 2)
	kit.Out(h.galaxyBezel, 0)
end

local function Dress(h)
	local inks = Inks(h)
	h.galaxySkyA = M.SKY_A[Option(h, "sky")] or M.SKY_A.dim
	UI.LookWear(h.galaxyNeb, MEDIA .. "GalaxyNebula" .. (SPACES[Option(h, "space")] or "Violet"), "REPEAT", "REPEAT")
	h.galaxyTint = M.SKY_TINT[Option(h, "space")] or WHITE
	Theme.Tint(h.galaxyNeb, inks.neb)
	Theme.Tint(h.galaxyFar, inks.far)
	Theme.Tint(h.galaxyNear, inks.near)
	Theme.Tint(h.galaxySkyKey, inks.key)
	Theme.Tint(h.galaxyGlass, inks.glass)
	UI.LookWear(h.galaxyBezel, MEDIA .. "GalaxyBezel" .. (h.mini and "Mini" or "") .. Weight(h)[1], nil, nil,
		h.mini and M.MINI_SLICE or M.BEZEL_SLICE)
	Theme.Tint(h.galaxyDepth, WHITE, 1)
	Theme.Tint(h.galaxyBezel, WHITE, 1)
	Theme.Tint(h.galaxyHalo, inks.halo)
	UI.LookBreath(h.galaxyHalo, M.BREATH[2], M.BREATH[1])
	for _, name in ipairs(M.PARTS) do h[name]:Show() end
	-- Fit tints stars only when it makes them, so an accent changed by UI.SetAccent is applied here.
	local accent = UI.LookAccent(h)
	if h.galaxyAccent ~= accent then
		h.galaxyAccent = accent
		for _, name in ipairs(M.STAR_POOLS) do
			local pool = h.pools[name]
			for _, t in ipairs(pool and pool.list or M.NONE) do Theme.Rewear(t) end
		end
	end
	-- Not on nameplates (h.told), which already move with the world.
	h.galaxyParallax = Option(h, "parallax") ~= false and not h.told
	live[h] = true
	Watch(h.owner)
	if not hooked[clock] and Shy.Hover and Shy.Hover.OnCursor then
		hooked[clock] = true
		Shy.Hover.OnCursor(Cursor)
	end
	Wake()
	for _, set in ipairs(lines[h.owner] or {}) do set.lay() end
end

local function Fit(h, g)
	local w, tall = g.w or 0, g.tall or 0
	h.galaxyW, h.galaxyH = w, tall
	Lay(h)
	h.galaxyDepth:SetShown(UI.LookRoom(h, w, tall, 2 * M.DEPTH_SLICE))
	local slice = h.mini and M.MINI_SLICE or M.BEZEL_SLICE
	h.galaxyBezel:SetShown(UI.LookRoom(h, w, tall, 2 * slice))
	-- Twinkling stars. Their art, tint and size are set only when a star is made or crosses the head's line, and they're
	-- anchored again only when they move: this runs at every step of a resize.
	local glints = UI.LookPool(h, "galaxyGlint", "BACKGROUND", -2, true)
	local count, head = 0, g.head or 0
	if w > 2 * M.GLINT_CLEAR and tall > 2 * M.GLINT_CLEAR then count = min(M.GLINTS, floor(w * tall / M.GLINT_AREA)) end
	local inks = Inks(h)
	local to, left, top = g.to, g.inset[1], g.inset[2]
	for i = 1, count do
		local t = glints:Get(i)
		local fx, fy = UI.LookSeed(h, M.GLINT_SALT[i])
		local x, y = M.GLINT_CLEAR + fx * (w - 2 * M.GLINT_CLEAR), M.GLINT_CLEAR + fy * (tall - 2 * M.GLINT_CLEAR)
		local faint = y > head
		if t.galaxyFaint ~= faint then
			t.galaxyFaint = faint
			UI.LookWear(t, MEDIA .. "GalaxyGlint")
			t:SetBlendMode("ADD")
			Theme.Tint(t, inks.glint, faint and M.GLINT_FAINT[1] or 1)
			local size = M.GLINT * (0.5 + 0.7 * fx) * (faint and M.GLINT_FAINT[2] or 1)
			t:SetSize(size, size)
		end
		x, y = left + x, -top - y
		if t.galaxyX ~= x or t.galaxyY ~= y or t.galaxyTo ~= to then
			t.galaxyX, t.galaxyY, t.galaxyTo = x, y, to
			t:ClearAllPoints()
			t:SetPoint("CENTER", to, "TOPLEFT", x, y)
		end
		t:Show()
		t.galaxyMoves = true
		UI.LookTwinkle(t, M.GLINT_WAIT[1] + ((fx + fy) % 1) * (M.GLINT_WAIT[2] - M.GLINT_WAIT[1]), M.GLINT_LONG)
	end
	for i = count + 1, #glints.list do
		local t = glints.list[i]
		if t.galaxyMoves then
			UI.LookStill(t)
			t.galaxyMoves = nil
		end
	end
	glints:Done(count)
	-- Shooting stars, down to the left.
	local streaks = UI.LookPool(h, "galaxyStreak", "BACKGROUND", -2, true)
	count = 0
	if not h.mini and Option(h, "streaks") ~= false and w > M.STREAK_RUN + M.STREAK and tall > M.STREAK_RUN * 0.55 + M.STREAK_TALL then
		count = min(M.STREAKS, floor(w * tall / M.STREAK_AREA))
	end
	for i = 1, count do
		local t = streaks:Get(i)
		local fx, fy = UI.LookSeed(h, M.STREAK_SALT[i])
		if not t.galaxyStreak then
			t.galaxyStreak = true
			UI.LookWear(t, MEDIA .. "GalaxyStreak")
			t:SetBlendMode("ADD")
			Theme.Tint(t, inks.streak, 1)
			t:SetSize(M.STREAK, M.STREAK_TALL)
			t:SetRotation(0.5)
		end
		local x = left + M.STREAK_RUN + M.STREAK / 2 + fx * (w - M.STREAK_RUN - M.STREAK)
		local y = -top - M.STREAK_TALL - fy * (tall - M.STREAK_RUN * 0.55 - M.STREAK_TALL)
		if t.galaxyX ~= x or t.galaxyY ~= y or t.galaxyTo ~= to then
			t.galaxyX, t.galaxyY, t.galaxyTo = x, y, to
			t:ClearAllPoints()
			t:SetPoint("CENTER", to, "TOPLEFT", x, y)
		end
		t:Show()
		t.galaxyMoves = true
		UI.LookDrift(t, -M.STREAK_RUN, -M.STREAK_RUN * 0.55, M.STREAK_TIME[1] + fx * (M.STREAK_TIME[2] - M.STREAK_TIME[1]),
			M.STREAK_REST[1] + fy * (M.STREAK_REST[2] - M.STREAK_REST[1]))
	end
	for i = count + 1, #streaks.list do
		local t = streaks.list[i]
		if t.galaxyMoves then
			UI.LookStill(t)
			t.galaxyMoves = nil
		end
	end
	streaks:Done(count)
end

-- ------------------------------------------------------------------ a head's line
-- Replaces the accent line with an iridescent hairline and a glow in your color.
local function Line(owner, line)
	local set = { owner = owner, line = line }
	set.hair = owner:CreateTexture(nil, "ARTWORK", nil, 4)
	set.glow = owner:CreateTexture(nil, "ARTWORK", nil, 3)
	set.glow:SetBlendMode("ADD")
	for _, t in ipairs({ set.hair, set.glow }) do
		t:SetPoint("TOPLEFT", line, "LEFT", 0, M.HAIR_BAND / 2)
		t:SetPoint("BOTTOMRIGHT", line, "RIGHT", 0, -M.HAIR_BAND / 2)
	end
	set.u = UI.LookSeed({ owner = owner }, "hair")
	set.light = function() return Lift(UI.LookAccent(owner), 0.2) end
	-- sized true: the owner changed size, so only the texcoords are set, and only for a new width.
	function set.lay(sized)
		if sized ~= true then
			local weight = Weight(owner)[1]
			UI.LookWear(set.hair, MEDIA .. "GalaxyHair" .. weight, "REPEAT", "CLAMP")
			UI.LookWear(set.glow, MEDIA .. "GalaxyHairKey" .. weight, "REPEAT", "CLAMP")
			Theme.Tint(set.hair, WHITE, 1)
			Theme.Tint(set.glow, set.light, 1)
			set.wide = nil
		end
		local w = line:GetWidth()
		if not w or issecretvalue(w) or w <= 0 or w == set.wide then return end
		set.wide = w
		local u = set.u
		set.hair:SetTexCoord(u, u + w / M.HAIR, 0, 1)
		set.glow:SetTexCoord(u, u + w / M.HAIR, 0, 1)
	end
	local function Sized() set.lay(true) end
	local mine = lines[owner] or {}
	lines[owner] = mine
	mine[#mine + 1] = set
	if owner.HookScript and owner:HasScript("OnSizeChanged") and not (Shy.IsScriptless and Shy.IsScriptless(owner)) then
		owner:HookScript("OnSizeChanged", Sized)
	end
	C_Timer.After(0, Sized)
	set.lay()
	return { set.hair, set.glow }, set.lay
end

-- ------------------------------------------------------------------ buttons
UI.KEY_MAKES.galaxy = { edge = { MEDIA .. "GalaxyKey", 6 }, rim = "white", grain = 0.45, face = function(f) return MEDIA .. "GalaxyNebula" .. (SPACES[Option(f, "space")] or "Violet") end,
	art = { name = "Galaxy", over = { lift = 0.25, a = 0.8, rest = 0.25 } },
	hover = { color = { 0.70, 0.80, 1.0 }, lift = 0.08, light = 0 } }

-- ------------------------------------------------------------------ the kind
UI.LookKind("galaxy", {
	name = "Galaxy",
	divider = { lines = { { 0, "accent", 0.45 }, { 1, "light", 0.12 } }, fade = 0.5 },
	strength = 85, wells = 100,
	docks = "glow",
	words = "Deep space inside glossy black glass, lit at its edge in oil-slick colors.",
	short = "Galaxy glass",
	options = {
		{ key = "space", label = "Space", kind = "choice", default = "violet", desc = "The sky inside the glass.",
			choices = { { value = "violet", text = "Violet nebula" }, { value = "ember", text = "Ember supernova" }, { value = "deep", text = "Deep spiral" } } },
		{ key = "edge", label = "Line", kind = "choice", default = "medium", desc = "How thick the edges and the lines under titles are.",
			choices = { { value = "fine", text = "Fine" }, { value = "medium", text = "Medium" }, { value = "bold", text = "Bold" } } },
		{ key = "parallax", label = "Parallax", kind = "switch", default = true,
			desc = "The sky shifts as you move the cursor and turn, as if you were looking into it." },
		{ key = "sky", label = "Sky", kind = "choice", default = "dim", desc = "How bright the sky is behind text and icons.",
			choices = { { value = "dim", text = "Dim" }, { value = "bright", text = "Bright" } } },
		{ key = "streaks", label = "Shooting stars", kind = "switch", default = true, desc = "A shooting star across the sky now and then." },
	},
	-- The shadow and the fill together: at full Background the fill's alpha is FILL.
	density = function(a) return 1 - (1 - UI.LookArt.SHADE_MID * SHADE) * (1 - FILL * (1 - (1 - a) ^ 2)) end,
	fill = function(r, g, b, a, h)
		local glass = Glass(h)
		r, g, b = Blend(r, g, b, glass[1], glass[2], glass[3], TONE)
		return r, g, b, a
	end,
	strip = function(r, g, b, a, h)
		local glass = Glass(h)
		r, g, b = Blend(r, g, b, glass[1], glass[2], glass[3], TONE)
		r, g, b = Blend(r, g, b, SLAB[1], SLAB[2], SLAB[3], STRIP)
		return r, g, b, a * STRIP_A, false
	end,
	toneFill = function(r, g, b)
		local glass = Glass()
		return Blend(r, g, b, glass[1], glass[2], glass[3], 0.6)
	end,
	shade = SHADE,
	inset = 1,
	thick = 2,
	border = function(h) return h and h.mini and M.MINI_BORDER or Weight(h)[2] end,
	crisp = true,
	-- For nameplates (UI.LookKind's miniArt): no parallax and no moving stars.
	miniArt = function()
		local sky = M.SKY_A[Option(nil, "sky")] or M.SKY_A.dim
		return { rim = MEDIA .. "GalaxyBezelMini" .. Weight()[1], rimSlice = M.MINI_SLICE,
			face = {
				{ file = MEDIA .. "GalaxyNebula" .. (SPACES[Option(nil, "space")] or "Violet"), tile = M.SKY, alpha = sky },
				{ file = MEDIA .. "GalaxySkyKey", tile = M.SKY, alpha = M.KEY_A, accent = true, at = { 0.41, 0.23 } },
				-- One texel per unit, a nameplate's density.
				{ file = MEDIA .. "GalaxyStarsFarPlate", tile = M.LAYERS[2].tile, alpha = 0.85 },
				{ file = MEDIA .. "GalaxyStarsNearPlate", tile = M.LAYERS[3].tile, alpha = 1 },
				{ file = MEDIA .. "GalaxyGlass", alpha = M.GLASS_A, add = true },
			} }
	end,
	ring = function() return UI.LookRingFiles(MEDIA .. "GalaxyRing", M.RING) end,
	content = M.CLEAR,
	text = "shadow",
	face = { "galaxyNeb", "galaxySkyKey", "galaxyFar", "galaxyNear", "galaxyGlass", "galaxyGlint", "galaxyStreak" },
	tail = function(h) return "Galaxy" .. Weight(h)[1], { { layer = "Edge", color = WHITE } } end,
	edge = { "galaxyHalo", "galaxyDepth", "galaxyBezel" },
	behind = { "galaxyHalo" },
	bar = "galaxy",
	castArt = function() return CAST_ART[Option(nil, "space")] or CAST_ART.violet end,
	slot = "dark",
	ground = "galaxy",
	build = Build,
	dress = Dress,
	fit = Fit,
	line = Line,
	lineAlpha = 0,
})
