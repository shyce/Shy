-- The threat art a nameplate style can have around the health bar (L.AGGRO): flames above the bar as in the modern game,
-- or the classic game's glow around it. It shows while your threat on the unit is close to bad or bad, with the bar's
-- own color saying the same (Plate:UpdateColor). A style without L.AGGRO has only the bar's color and its pulse.

local ADDON, ns = ...
local L, P = ns.Layout, ns.Plate
local Theme = Shy.Theme

local Aggro = {}
ns.Aggro = Aggro

local NEAR = 0.5      -- shown below this margin (Shy.Threat: 1 is safe, 0 is bad)
local FADE = 0.3      -- seconds to fade in or out
local FLASH = 0.25    -- seconds for one flash. There are two when threat goes bad
local BREATH = 0.45   -- how much of the alpha a warning takes away at its lowest
local SCROLL = 40     -- seconds for the flames to move by their whole width
local SHEEN = 0.4     -- alpha of the second layer of flames, which moves the other way
local MASK_WRAP = "CLAMPTOBLACKADDITIVE"

-- The art for a plate as it is now, or nil. The glow fits only the style's border.
local function Def(plate)
	local def = L.AGGRO
	if not def or plate.mode ~= "full" or ns.T.db.threat == "off" then return nil end
	if def.glow and not plate.game.arted then return nil end
	return def
end

-- Loads an art piece by atlas and returns { file, left, right, top, bottom, width, height }. Returns nil while its file is
-- loading, and P.ArtIn runs once it's there. `wrap` is for a mask, which cuts away everything until its file is loaded.
local function Art(atlas, wrap)
	local art = Theme.StyleArt("plates", atlas)
	if art and Shy.Load.Art(art[1], wrap, P.ArtIn) then return art end
	return nil
end

local function Flames(plate, def)
	local f = plate.aggro
	local flare, mask = Art(def.flare), Art(def.mask, MASK_WRAP)
	if not (flare and mask) then return false end
	if not f.flames then
		f.flames = {}
		f.mask = f:CreateMaskTexture()
		f.scroll = f:CreateAnimationGroup()
		f.scroll:SetLooping("REPEAT")
		for i = 1, 2 do
			local t = f:CreateTexture(nil, "BACKGROUND", nil, i)
			t:AddMaskTexture(f.mask)
			f.flames[i] = t
			-- From Lua the type is "TextureCoord". Any other name, the XML one included, gives an animation without SetOffset.
			local move = f.scroll:CreateAnimation("TextureCoord")
			move:SetTarget(t)
			move:SetDuration(SCROLL)
			move:SetOffset(i == 1 and 1 or -1, 0)
		end
		f.flames[2]:SetBlendMode("ADD")
		f.flames[2]:SetAlpha(SHEEN)
	end
	-- The file is as wide as the art, so it can repeat across. u: how much of it fits on the bar without stretching.
	local u = (plate.width - 2 * L.INSET) / (flare[6] * def.scale)
	for _, t in ipairs(f.flames) do
		t:SetTexture(flare[1], "REPEAT", "CLAMP")
		t:SetTexCoord(0, u, flare[4], flare[5])
		t:ClearAllPoints()
		t:SetPoint("BOTTOMLEFT", plate.health, "TOPLEFT", 0, def.up)
		t:SetPoint("BOTTOMRIGHT", plate.health, "TOPRIGHT", 0, def.up)
		t:SetHeight(flare[7] * def.scale)
	end
	f.mask:SetTexture(mask[1], MASK_WRAP, MASK_WRAP)
	f.mask:ClearAllPoints()
	f.mask:SetPoint("BOTTOMLEFT", plate.health, "TOPLEFT", 0, def.up)
	f.mask:SetPoint("BOTTOMRIGHT", plate.health, "TOPRIGHT", 0, def.up)
	f.mask:SetHeight(mask[7] * def.scale)
	return true
end

local function Glow(plate, def)
	local f = plate.aggro
	if not f.glow then
		f.glow = { gone = {}, shown = false }
		for i = 1, 9 do
			local t = i ~= 5 and f:CreateTexture(nil, "BACKGROUND") or false
			if t then
				t:SetRoundLayoutToNearestPixel(true)
				t:SetDesaturated(true)   -- the art is red, which would make amber look red too
				t:Hide()
			end
			f.glow[i] = t
		end
	end
	local per = plate:Pixel()
	local wide, tall = P.ArtBar(plate.width, per)
	if not wide then wide, tall = plate.width - 2 * L.INSET, L.ART.tall end
	return P.LayNine(f.glow, def.glow, plate.health, wide, tall, per or 1)
end

-- Lays out the art for the plate's size and style. Returns false if there is none to show. Does nothing when nothing it
-- depends on changed.
local function Lay(plate)
	local def = Def(plate)
	local f = plate.aggro
	if not def then
		if f then
			f:Hide()
			if f.scroll then f.scroll:Stop() end
		end
		return false
	end
	if not f then
		f = CreateFrame("Frame", nil, plate.root)
		f:SetAllPoints(plate.health)
		f:Hide()
		plate.aggro = f
		plate:Levels()
	end
	local per = plate:Pixel()
	if f.def ~= def or f.per ~= per or f.width ~= plate.width or f.artIn ~= P.artIn then
		f.def, f.per, f.width, f.artIn = def, per, plate.width, P.artIn
		f.ready = (def.glow and Glow or Flames)(plate, def)
		if f.flames then
			for _, t in ipairs(f.flames) do t:SetShown(f.ready and def.flare ~= nil) end
		end
		if f.glow then P.NineShown(f.glow, f.ready and def.glow ~= nil) end
		if f.scroll and f:IsShown() then
			if def.flare then f.scroll:Play() else f.scroll:Stop() end
		end
	end
	return f.ready
end

local function Dye(set, r, g, b)
	for i = 1, set and #set or 0 do
		if set[i] then set[i]:SetVertexColor(r, g, b) end
	end
end
-- One color while threat is close and another once it's bad, with nothing between, so the two can't be mixed up.
local function Ink(f, margin)
	local ink = margin > 0 and f.def.ink.near or f.def.ink.bad
	if f.ink == ink and f.inked == f.def then return end
	f.ink, f.inked = ink, f.def
	Dye(f.flames, ink[1], ink[2], ink[3])
	Dye(f.glow, ink[1], ink[2], ink[3])
end

local function Shown(f, on)
	if f:IsShown() == on then return end
	f:SetShown(on)
	if f.scroll then
		if on and f.def.flare then f.scroll:Play() else f.scroll:Stop() end
	end
end

-- Shows the art for the unit's threat now. margin, tanking, flip: as Shy.Threat returns them. warned: threat is about to
-- change and the warning setting is on. Returns true if the plate shows its threat this way, so the bar needn't pulse.
function Aggro.Update(plate, margin, warned, tanking, flip)
	local secret = margin == nil and (issecretvalue(tanking) or tanking ~= nil)
	local number = type(margin) == "number" and margin or nil
	local was = plate.aggroWas
	plate.aggroWas = number
	local on = secret or (number ~= nil and number < NEAR)
	local f = plate.aggro
	if not on and not (f and f:IsShown()) then return false end
	if not Lay(plate) then return false end
	f = plate.aggro
	f.warned = warned
	if secret then
		-- `tanking` can be secret, so the client picks the alpha. No fade and no flash then.
		f.now, f.to, f.flash = nil, nil, nil
		if plate.health.wrong then plate.health.wrong:SetAlpha(0) end
		Ink(f, 0)
		f:SetAlphaFromBoolean(tanking, flip and 1 or 0, flip and 0 or 1)
		Shown(f, true)
		return true
	end
	f.to = on and 1 or 0
	if on then Ink(f, number) end
	if plate.fresh or f.now == nil then f.now = plate.fresh and f.to or f.now or 0 end
	if on and number == 0 and was and was > 0 and not plate.fresh and f.def.flash then f.flash = 2 * FLASH end
	Shown(f, f.now > 0 or on)
	if not warned then f.breath = nil end
	f:SetAlpha(f.now)
	if Aggro.Busy(plate) then plate:Animate() end
	return on
end

function Aggro.Busy(plate)
	local f = plate.aggro
	return f ~= nil and f:IsShown() and f.to ~= nil and (f.now ~= f.to or f.warned or f.flash) and true or false
end

-- One frame of the fade, the warning and the flash. Returns true while there's more.
function Aggro.Step(plate, elapsed)
	if not Aggro.Busy(plate) then return false end
	local f = plate.aggro
	if f.now < f.to then
		f.now = math.min(f.to, f.now + elapsed / FADE)
	elseif f.now > f.to then
		f.now = math.max(f.to, f.now - elapsed / FADE)
	end
	local alpha = f.now
	if f.warned then
		f.breath = ((f.breath or 0) + elapsed) % L.WARN.period
		alpha = alpha * (1 - BREATH * (0.5 - 0.5 * math.cos(f.breath / L.WARN.period * 2 * math.pi)))
	end
	f:SetAlpha(alpha)
	if f.flash then
		local health = plate.health
		if not health.wrong then
			health.wrong = health:CreateTexture(nil, "OVERLAY", nil, 2)
			health.wrong:SetAllPoints()
			health.wrong:SetBlendMode("ADD")
		end
		local ink = f.def.flash
		f.flash = f.flash - elapsed
		if f.flash <= 0 then f.flash = nil end
		health.wrong:SetColorTexture(ink[1], ink[2], ink[3])
		health.wrong:SetAlpha(f.flash and (f.flash % FLASH) / FLASH or 0)
	end
	if f.now == 0 and f.to == 0 then Shown(f, false) end
	return Aggro.Busy(plate)
end

-- For a plate that shows another unit.
function Aggro.Clear(plate)
	plate.aggroWas = nil
	local f = plate.aggro
	if not f then return end
	f.now, f.to, f.warned, f.breath, f.flash = nil, nil, nil, nil, nil
	Shown(f, false)
	if plate.health.wrong then plate.health.wrong:SetAlpha(0) end
end

-- After the plate's size, style or mode changed.
function Aggro.Refresh(plate)
	local f = plate.aggro
	if f and f:IsShown() and not Lay(plate) then Shown(f, false) end
end
