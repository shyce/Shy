-- Shy.Alarm: big urgent alerts, such as breath running out, fatigue or low health. One shows at a time. "The head" is
-- the round piece at the top of the screen that also shows the guide's arrow (Notices.lua, Top.lua).
--
--   warning (`warn`)  shown in the head, in place of the arrow. Amber unless `color` is given.
--   urgent (`fly`)    the head flashes red, then the alert moves down to its place under your character (the
--                     "Urgent alerts" piece) and pulses there, faster once `share` is low. When cleared, it moves
--                     back up into the head and disappears.
--   quiet (neither)   shows under your character only, without moving, with a slow pulse. For things that come and go
--                     often in combat, such as low health.
--
--   Shy.Alarm.Raise(id, {
--       priority = 10,                    -- the highest one shows
--       warn = true, or fly = true,       -- see above
--       title = "Breath",
--       under = "Major Healing Potion",   -- optional: a second line
--       right = "13s",                    -- optional: text at the right end
--       icon = fileID | path,             -- a round picture in the circle (dim = true greys it), or
--       sign = name | path,               -- a head sign (Shy.Top.Make.SIGNS), a hover glyph's name or a file drawn
--                                         -- for 24 units. Default: an exclamation mark
--       color = { r, g, b },              -- optional: a warning's color. Urgent and quiet are always crimson.
--       share = 0.6,                      -- optional: how full the bar behind the text is, 0 to 1. Below LOW it
--                                         -- pulses faster. May be secret, but then the pulse stays slow.
--       alpha = function() end,           -- optional, quiet only: returns the opacity, called on Raise and Update.
--                                         -- May be secret.
--       covers = "BREATH",                -- optional: the mirror timer it replaces (see Covers)
--   })                                    -- with the same id again, it's updated in place
--   Shy.Alarm.Update(id)                  -- redraws it after you changed its table
--   Shy.Alarm.Clear(id)
--   Shy.Alarm.Up()                        -- the id of the alert showing, or nil
--   Shy.Alarm.Covers(what)                -- whether the alert showing has this as its `covers`
-- Bus: SHY_ALARM when the alert showing, or its `covers`, changes.

local Shy = Shy
local HUD, UI, B, Theme = Shy.HUD, Shy.UI, Shy.Brand, Shy.Theme
local MEDIA = Shy.MEDIA

local A = {}
Shy.Alarm = A

local CIRCLE, FACE = 46, 56        -- the circle, and the canvas it's drawn in (Dial). Same as the head's.
local R = CIRCLE / 2
local TALL = 34                    -- the plate's height
local PLATE_Y = (CIRCLE - TALL) / 2
local INSET, END, GAP = 10, 12, 12 -- circle to text, text to the pointed end, text to `right`
local POINT = 15                   -- width of the plate's pointed end
local LIGHT = 12
local PICTURE = 40                 -- the picture in the circle, just inside the ring's dark line
local ZOOM = 0.08                  -- cut off each side of an icon, to hide its square border
local ALERT = "alert"              -- the exclamation mark's name in Shy.Top.Make.SIGNS
local BEAM, BEAM_ALPHA = 0.8, 0.35 -- the light in the circle's middle, same as the head's
local TITLE, UNDER, RIGHT = 16, 11, 18
local LEAST = 150                  -- the text area's least width
local HALO = 26                    -- how far the glow reaches past the plate
-- Seconds. The head stays red for HOLD, the alert moves down for TRAVEL and shrinks to its size in SETTLE. HOME is the
-- way back up. A pulse comes every BEAT (every QUICK when `share` is below LOW) and takes the SWELL part of it.
local HOLD, TRAVEL, SETTLE, HOME = 0.45, 0.65, 0.3, 0.25
local BEAT, QUICK, LOW, SWELL = 1.1, 0.55, 0.35, 0.4
local OVER = 1.07                  -- it arrives this much larger than its final size
local VOICE = 100                  -- its priority in the head, above everything else
local CRIMSON = Theme.COMBO[#Theme.COMBO]   -- urgent
local AMBER = Theme.COMBO[3]                -- warning
local WHITE = { 1, 1, 1 }
local SAMPLE = { title = "Breath", sign = "breath", right = "13s", share = 0.45 }

local alarms = {}                  -- id -> def
local up                           -- the id showing
local head, to                     -- the frames it moves from and to
local card
local stage, since                 -- "warn", "fly", "quiet" or "home", and the GetTime() it began
local driver                       -- runs Tick each frame while the card moves or pulses by script
local back                         -- where "home" started: { x, y, scale }
local unseen = false               -- a quiet alert with opacity 0
-- fresh: Tick has to place the quiet alert again. beating: its pulse animation is running.
local quiet = { fresh = true, beating = false }

-- Everything an alert says except `share`. Compared with last time, so a new share alone redraws nothing else. A
-- secret can't be compared and counts as changed.
local SAID = { "title", "under", "right", "icon", "sign", "dim" }
local function Same(a, b)
	if issecretvalue(a) or issecretvalue(b) then return false end
	return a == b
end

-- Card(parent) -> c, the alert's frame. It's half a circle wider than the plate on both sides, to keep the plate
-- centered. c:Set(def) fills and sizes it. Set c.laid = nil first to redo everything even if the text is the same.
local function Card(parent)
	local Make = Shy.Top.Make
	local c = CreateFrame("Frame", nil, parent)
	c:SetSize(LEAST + 2 * R, CIRCLE)
	c:EnableMouse(false)
	c.plate = CreateFrame("Frame", nil, c)
	c.plate:SetPoint("TOP", 0, -PLATE_Y)
	c.plate:SetHeight(TALL)
	c.halo = c:CreateTexture(nil, "BACKGROUND", nil, -8)
	c.halo:SetTexture(B.GLOW)
	c.halo:SetPoint("TOPLEFT", c.plate, "TOPLEFT", -HALO - R, HALO)
	c.halo:SetPoint("BOTTOMRIGHT", c.plate, "BOTTOMRIGHT", HALO, -HALO)
	c.p = Make.Plaque(c.plate, true)
	Make.Shape(c.plate, c.p, 0, 0, true, TALL)
	Make.Look(c.p)
	c.drain = Make.Drain(c.plate, true)
	Make.Fill(c.p, c.drain)
	local over = CreateFrame("Frame", nil, c)
	over:SetAllPoints()
	over:SetFrameLevel(c.drain:GetFrameLevel() + 3)
	c.light = over:CreateTexture(nil, "ARTWORK")
	UI.Mipped(c.light, MEDIA .. "HoverLight")
	c.light:SetHeight(LIGHT)
	c.light:SetPoint("TOPLEFT", c.plate, "TOPLEFT", R, 0)
	c.light:SetPoint("TOPRIGHT", c.plate, "TOPRIGHT", -POINT, 0)
	UI.Tint(c.light, WHITE, 0.6)
	c.glow = over:CreateTexture(nil, "BACKGROUND")
	c.glow:SetTexture(B.GLOW)
	c.glow:SetSize(CIRCLE * 1.8, CIRCLE * 1.8)
	c.glow:SetPoint("CENTER", c.plate, "LEFT")
	-- The flash when it lands.
	c.burst = over:CreateTexture(nil, "OVERLAY", nil, 2)
	c.burst:SetTexture(B.GLOW)
	c.burst:SetPoint("CENTER", c.plate, "LEFT")
	c.burst:SetBlendMode("ADD")
	c.burst:SetAlpha(0)
	c.face = over:CreateTexture(nil, "ARTWORK", nil, 2)
	UI.Mipped(c.face, MEDIA .. "Dial")
	c.face:SetSize(FACE, FACE)
	c.face:SetPoint("CENTER", c.plate, "LEFT")
	UI.Tint(c.face, Theme.skin.metal)
	c.picture = over:CreateTexture(nil, "ARTWORK", nil, 3)
	c.picture:SetSize(PICTURE, PICTURE)
	c.picture:SetPoint("CENTER", c.face, "CENTER")
	c.round = over:CreateMaskTexture()
	c.round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	c.round:SetAllPoints(c.picture)
	c.picture:AddMaskTexture(c.round)
	-- weave, beam: behind a sign, drawn like the head's arrow.
	c.weave = over:CreateTexture(nil, "ARTWORK", nil, 3)
	UI.Mipped(c.weave, MEDIA .. "HatchDisc")
	c.weave:SetSize(PICTURE, PICTURE)
	c.weave:SetPoint("CENTER", c.face, "CENTER")
	c.beam = over:CreateTexture(nil, "ARTWORK", nil, 4)
	c.beam:SetTexture(B.GLOW)
	c.beam:SetSize(CIRCLE * BEAM, CIRCLE * BEAM)
	c.beam:SetPoint("CENTER", c.face, "CENTER")
	c.sign = over:CreateTexture(nil, "OVERLAY")
	c.sign:SetPoint("CENTER", c.face, "CENTER")
	UI.Concentric(c.glow, c.burst, c.face, c.picture, c.weave, c.beam, c.sign)
	-- Moves along the plate on each pulse. The bar's mask keeps it inside the plate.
	c.sweep = c.drain.window:CreateTexture(nil, "OVERLAY")
	UI.Mipped(c.sweep, MEDIA .. "Sheen")
	c.sweep:SetBlendMode("ADD")
	c.sweep:SetSize(TALL * 2.5, TALL)
	c.sweep:AddMaskTexture(c.drain.mask)
	c.sweep:SetAlpha(0)
	local function Words(size, font)
		return UI.Words(over, font(size), WHITE, { wrap = false })
	end
	c.title = Words(TITLE, UI.TitleFont)
	c.under = Words(UNDER, UI.NameFont)
	c.right = Words(RIGHT, UI.TitleFont)
	c.right:SetJustifyH("RIGHT")

	function c:Set(def)
		local tone = def.warn and (def.color or AMBER) or CRIMSON
		-- Breath raises this ten times a second and health on every change, mostly with only a new share.
		local laid = self.laid
		local same = laid ~= nil and laid.tone == tone
		for _, key in ipairs(SAID) do
			if not same then break end
			same = Same(laid[key], def[key])
		end
		if same then
			self.drain:Share(def.share or 1)
			return
		end
		laid = laid or {}
		self.laid, laid.tone = laid, tone
		for _, key in ipairs(SAID) do laid[key] = def[key] end
		UI.Tint(self.drain.fill, tone, 1)
		UI.Tint(self.halo, tone, 1)
		UI.Tint(self.glow, tone, 1)
		UI.Tint(self.burst, tone, 1)
		self.title:SetText(def.title or "")
		self.under:SetText(def.under or "")
		self.right:SetText(def.right or "")
		local pictured = def.icon ~= nil
		self.picture:SetShown(pictured)
		self.sign:SetShown(not pictured)
		self.weave:SetShown(not pictured)
		self.beam:SetShown(not pictured)
		if pictured then
			UI.Tint(self.face, Theme.skin.metal)
			UI.Mipped(self.picture, def.icon)
			self.picture:SetTexCoord(ZOOM, 1 - ZOOM, ZOOM, 1 - ZOOM)
			self.picture:SetDesaturated(def.dim == true)
		else
			local light = Shy.Top.Make.Light(tone)
			Shy.Top.Make.SeatSign(self.sign, def.sign or ALERT, CIRCLE, self.face)
			UI.Tint(self.sign, light)
			UI.Tint(self.face, light)
			Shy.Skin.WeaveTint(self.weave, light)
			UI.Tint(self.beam, light, BEAM_ALPHA)
		end
		local function Width(fs)
			local w = fs:GetStringWidth()
			if w == nil or issecretvalue(w) then return 0 end
			return math.ceil(w)
		end
		local right = Width(self.right)
		local words = math.max(LEAST, Width(self.title), Width(self.under))
		local plate = 2 * math.ceil((R + INSET + words + (right > 0 and GAP + right or 0) + END + POINT) / 2)
		self.plate:SetWidth(plate)
		self:SetWidth(plate + 2 * R)
		local under = def.under ~= nil and def.under ~= ""
		self.title:ClearAllPoints()
		self.under:ClearAllPoints()
		self.right:ClearAllPoints()
		self.title:SetPoint("LEFT", self.plate, "LEFT", R + INSET, under and 6 or 0)
		self.under:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -2)
		self.right:SetPoint("RIGHT", self.plate, "RIGHT", -(END + POINT), 0)
		self.under:SetShown(under)
		self.drain:Share(def.share or 1)
		Shy.Top.Make.Look(self.p)
	end
	return c
end

-- A frame's center in UIParent's units, and its scale.
local function Spot(box)
	local x, y = box:GetCenter()
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return x * k, y * k, box:GetScale()
end

local function Out(u) return 1 - (1 - u) ^ 3 end
local function In(u) return u ^ 3 end
local function InOut(u) return u < 0.5 and 4 * u ^ 3 or 1 - (2 - 2 * u) ^ 3 / 2 end

-- Centers the alert on x, y (UIParent's units) at a scale. Skips the work when nothing changed.
local put = {}
local function Put(x, y, scale)
	if put.x == x and put.y == y and put.scale == scale then return end
	put.x, put.y, put.scale = x, y, scale
	card:SetScale(scale)
	card:ClearAllPoints()
	card:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end
-- Sets a region's alpha only when it differs by a step the screen can show (1/255).
local function Alpha(region, a)
	a = math.floor(a * 255 + 0.5) / 255
	if region.shyAlpha ~= a then
		region.shyAlpha = a
		region:SetAlpha(a)
	end
end

-- Seconds from one pulse to the next. A secret share can't be compared.
local function Period(def)
	local plain = def.share ~= nil and not issecretvalue(def.share)
	return (plain and def.share < LOW) and QUICK or BEAT
end
-- The pulse at `now`: its strength (0 to 1), and how far through it is (0 to 1, nil during the rest after it).
local function Beat(now, def)
	local period = Period(def)
	local u = (now % period) / period
	if u >= SWELL then return 0, nil end
	return math.sin(math.pi * u / SWELL), u / SWELL
end

-- The same pulse for a quiet alert as an animation group on a region's alpha, `low` to `high` and back, so no Lua runs
-- each frame. Stays in step with Beat.
local function Beats(region, low, high, period)
	local group = region.shyBeat
	if not group then
		group = region:CreateAnimationGroup()
		group:SetLooping("REPEAT")
		local rise, fall, rest = group:CreateAnimation("Alpha"), group:CreateAnimation("Alpha"), group:CreateAnimation("Alpha")
		rise:SetOrder(1)
		rise:SetSmoothing("OUT")
		fall:SetOrder(2)
		fall:SetSmoothing("IN")
		rest:SetOrder(3)
		region.shyBeat, region.shyBeatParts = group, { rise, fall, rest }
	end
	if region.shyBeatPeriod ~= period or region.shyBeatLow ~= low then
		region.shyBeatPeriod, region.shyBeatLow = period, low
		local rise, fall, rest = unpack(region.shyBeatParts)
		rise:SetFromAlpha(low)
		rise:SetToAlpha(high)
		rise:SetDuration(period * SWELL / 2)
		fall:SetFromAlpha(high)
		fall:SetToAlpha(low)
		fall:SetDuration(period * SWELL / 2)
		rest:SetFromAlpha(low)
		rest:SetToAlpha(low)
		rest:SetDuration(period * (1 - SWELL))
		group:Stop()
	end
	if not group:IsPlaying() then group:Play(false, GetTime() % period) end
end

local function Unbeat()
	quiet.beating = false
	card.halo.shyBeat:Stop()
	card.glow.shyBeat:Stop()
end

-- Places the light that moves along the plate. along: 0 to 1, nil hides it.
local function Sweep(along)
	local sweep = card.sweep
	if not along then
		Alpha(sweep, 0)
		return
	end
	local w = card.plate:GetWidth()
	local span = sweep:GetWidth()
	sweep:ClearAllPoints()
	sweep:SetPoint("LEFT", card.drain, "LEFT", -span + (w + span) * along, 0)
	Alpha(sweep, 0.55 * math.sin(math.pi * along))
end

-- Shows the alert in the head, or removes it (def nil). When only the share changed, Shy.Notices.Share is enough.
local voiced                       -- the table last given to Shy.Notices.Voice
local revoice = false              -- send it in full next time: the look or font changed
local function Voice(def, tone)
	if not def then
		if voiced then
			voiced = nil
			Shy.Notices.Voice("alarm", nil)
		end
		return
	end
	local glyph = def.sign or ALERT
	if voiced and not revoice and voiced.color == tone and voiced.glyph == glyph and Same(voiced.title, def.title)
		and Same(voiced.under, def.under) and Same(voiced.right, def.right) then
		Shy.Notices.Share("alarm", def.share)
		return
	end
	revoice = false
	voiced = { priority = VOICE, glyph = glyph, color = tone, fill = tone, share = def.share, pulse = true, title = def.title, titleColor = WHITE,
		under = def.under, right = def.right }
	Shy.Notices.Voice("alarm", voiced)
end

-- One step of the movement. Runs from `driver`, because the card is hidden while the head shows the alert.
local function Tick()
	if quiet.beating and (stage ~= "quiet" or unseen) then Unbeat() end
	if not stage or stage == "warn" then
		if driver then driver:Hide() end
		return
	end
	local now = GetTime()
	local t = now - since
	-- A quiet alert is placed once and then needs no more frames.
	if stage == "quiet" then
		driver:Hide()
		if not quiet.fresh then return end
		quiet.fresh = false
		Alpha(card.burst, 0)
		Sweep(nil)
		Put(Spot(to))
		if not unseen then
			local period = Period(alarms[up])
			Beats(card.halo, 0.25, 0.55, period)
			Beats(card.glow, 0.55, 1, period)
			quiet.beating = true
		end
		return
	end
	if driver and not driver:IsShown() then driver:Show() end
	quiet.fresh = false
	Alpha(card.burst, 0)
	Sweep(nil)
	local x1, y1, s1 = Spot(to)
	if stage == "home" then
		local x0, y0, s0 = Spot(head)
		local u = math.min(1, t / HOME)
		local e = In(u)
		Put(back.x + (x0 - back.x) * e, back.y + (y0 - back.y) * e, back.scale + (s0 - back.scale) * e)
		card:SetAlpha(1 - u)
		if u >= 1 then
			stage = nil
			card:Hide()
		end
		return
	end
	local def = alarms[up]
	-- "fly" from here on.
	local x0, y0, s0 = Spot(head)
	t = t - HOLD
	if t < 0 then return end
	if not card:IsShown() then
		Voice(nil)
		card:SetAlpha(1)
		card:Show()
	end
	if t < TRAVEL then
		local e = InOut(t / TRAVEL)
		Put(x0 + (x1 - x0) * e, y0 + (y1 - y0) * e, s0 + (s1 * OVER - s0) * e)
		Alpha(card.halo, 1)
		Alpha(card.glow, 1)
	elseif t < TRAVEL + SETTLE then
		local u = (t - TRAVEL) / SETTLE
		Put(x1, y1, s1 * (OVER - (OVER - 1) * Out(u)))
		Alpha(card.burst, 1 - u)
		local reach = CIRCLE * (1.2 + 2.2 * Out(u))
		card.burst:SetSize(reach, reach)
	else
		local b, along = Beat(now, def)
		Put(x1, y1, s1 * (1 + 0.035 * b))
		Alpha(card.halo, 0.45 + 0.55 * b)
		Alpha(card.glow, 0.55 + 0.45 * b)
		Sweep(along)
	end
end

-- Takes the alert off the screen. An urgent one under your character moves back up into the head first.
local function Away()
	Voice(nil)
	-- A quiet alert may be up but invisible, so moving it would make it appear.
	if card:IsShown() and stage == "fly" then
		local x, y = card:GetCenter()
		local scale = card:GetScale()
		local k = card:GetEffectiveScale() / UIParent:GetEffectiveScale()
		back = { x = x * k, y = y * k, scale = scale }
		stage, since = "home", GetTime()
		if driver then driver:Show() end
		return
	end
	if stage ~= "home" then
		stage = nil
		card:Hide()
	end
end

local function Show()
	if not card then return end
	local best, rank
	for id, def in pairs(alarms) do
		local p = def.priority or 0
		if not rank or p > rank then best, rank = id, p end
	end
	local was = up
	up = best
	local def = up and alarms[up]
	if not def or HUD.IsUnlocked() then
		Away()
		return
	end
	local now = def.fly and "fly" or def.warn and "warn" or "quiet"
	if up ~= was or now ~= stage then
		-- A warning that turns urgent is already in the head, so it waits there only half as long.
		if now == "fly" and stage == "warn" and up == was then since = GetTime() - HOLD / 2 else since = GetTime() end
		if now ~= "quiet" then card:Hide() end
		stage = now
	end
	card:Set(def)
	if stage == "warn" then
		Voice(def, def.color or AMBER)
		card:Hide()
	elseif stage == "fly" then
		if not card:IsShown() then Voice(def, CRIMSON) end
	else
		Voice(nil)
		local strength
		if def.alpha then strength = def.alpha() end
		-- SetAlpha takes a secret. We can't tell whether it's 0, so the alert pulses.
		local plain = not issecretvalue(strength)
		if plain and strength == nil then strength = 1 end
		unseen = plain and strength == 0
		card:SetAlpha(strength)
		card:Show()
	end
	quiet.fresh = true
	Tick()
end

function A.Up()
	return up
end

function A.Covers(what)
	local def = up and alarms[up]
	return def ~= nil and def.covers == what
end

-- Redraws, and fires SHY_ALARM if the alert showing or its `covers` changed.
local said = {}
local function Tell()
	Show()
	local def = up and alarms[up]
	local covers = def and def.covers or false
	if (up or false) ~= said.up or covers ~= said.covers then
		said.up, said.covers = up or false, covers
		Shy:Fire("SHY_ALARM")
	end
end

function A.Raise(id, def)
	alarms[id] = def
	Tell()
end

function A.Update(id)
	if alarms[id] then Tell() end
end

function A.Clear(id)
	if not alarms[id] then return end
	alarms[id] = nil
	Tell()
end

-- The example Edit Mode shows.
local function Sample(parent)
	local c = Card(parent)
	c:Set(SAMPLE)
	c.halo:SetAlpha(0.5)
	return c
end

local function Build()
	if card then return end
	head = Shy.Notices.Plate():GetParent()
	local probe = Sample(UIParent)
	local w, h = probe:GetWidth(), probe:GetHeight()
	probe:Hide()
	to = HUD.Create({
		id = "shy.alarm.end", title = "Urgent alerts", width = w, height = h, point = { "CENTER", "CENTER", 0, -140 },
		group = "alerts",
		shown = function() return false end,
	})
	Sample(to):SetPoint("CENTER")
	card = Card(UIParent)
	-- Above the HUD pieces (MEDIUM), below our windows.
	card:SetFrameStrata("HIGH")
	card:Hide()
	driver = CreateFrame("Frame")
	driver:SetScript("OnUpdate", Shy.Clocked("alarm: frame", Tick))
	-- A quiet alert runs no frames, so it has to be told when its place moves.
	hooksecurefunc(to, "SetPoint", Shy.Clocked("alarm: its end moved", function()
		if stage ~= "quiet" or unseen then return end
		quiet.fresh = true
		driver:Show()
	end))
	Shy:On("SHY_HUD_LAYOUT", Show)
	-- After a new look or font the text has to be measured again.
	local function Again()
		card.laid, revoice = nil, true
		Show()
	end
	Shy:On("SHY_THEME", Again)
	Shy:On("SHY_FONT", Again)
	Show()
end

Shy:On("SHY_HEAD", Build)
