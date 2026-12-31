-- The game's cast bars (CastingBarMixin): yours, your pet's, and the ones under the target, focus and boss frames.
--
-- Blizzard sets the fill's texture in UpdateBarFillTexture, from bar.barType. A post-hook replaces it. barType can be
-- secret for other units: then the type comes from UnitCastingInfo or UnitChannelInfo, and secret booleans are only
-- passed to setters.
-- Don't move or measure a target's bar: it's anchored to the aura row, whose size is restricted. Its regions can be
-- moved.
-- The bars use the same overlays as the nameplate cast bars (ShyCore's CastGuard.lua): UI.CastCoat over the fill,
-- UI.CastGuard for a cast that can't be interrupted, and UI.CastStop's color for one you can interrupt. In a look with
-- the game's art, Blizzard's fill is unchanged unless the look's tint option is on.
-- Icon and bar are in one panel in the theme's look, whose edge goes right round them. The icon is as tall as the bar,
-- and name and time are on the bar. Your bar's icon shows too, which Blizzard hides.
-- ShyDock's cockpit (its plate under your character) can hold your cast bar. The cockpit draws the panel then.

local ADDON, ns = ...
local B, UI, Skin, Theme = Shy.Brand, Shy.UI, Shy.Skin, Shy.Theme
local C = Skin.colors
local WHITE = { 1, 1, 1 }

local MINI = { mini = true }                             -- the panel round icon and bar has the look's small border
local LOOKS = { CLASSIC = true, UNITFRAME = true }       -- the values of bar.look (SetLook) we lay out
-- Sizes of the target, focus and boss bars in Blizzard's XML. Measuring those bars is restricted.
local FOE_WIDTH, BOSS_WIDTH, FOE_TALL = 150, 120, 10

-- Name and time. Sizes and distances are in units.
--   least       minimum font size of a long name, which is truncated below it
--   on          font size on the bar
--   share       font size on a docked bar, as a share of the bar's height. most: its maximum
--   time        width reserved for the time, as a multiple of the font size
local WORDS = { least = 9, on = 10, share = 0.78, most = 13, time = 3.4 }

local WAIT = 0.5      -- multiplies the fill's color while your interrupt is on cooldown
local SHIELD = 1.5    -- maximum height of the guard's shield, as a multiple of the icon size

-- Our spark: a thin line on the fill's end with a flare over it and a light behind it. Widths are in units. The empty part
-- of the bar stays dark, so the line is where the cast is.
--   flare         the flare's width and height, as multiples of the bar's height
--   glow          the light's alpha at the line. Low, because the name can be over it
--   low, breath   the flare fades between full and `low`, in `breath` seconds each way. The light doesn't: an animated
--                 alpha replaces the colors of a gradient, and the light would be a white block
--   ink, slash    in a look with a hard end (UI.CastArt): a black line, and a bright strip behind it with this alpha
local SPARK = { line = 1, trail = 24, flare = { 1.15, 1.6 }, alpha = 0.9, glow = 0.3, low = 0.7,
	breath = 1.1, ink = 2, slash = { 3, 0.75 } }
-- The empty part of our bars is the theme's well at this brightness, so the fill stands out.
local EMPTY = 0.45

-- Blizzard's glows for a finished cast, which we tint. They only fit a bar of the default size.
local FINISH = {
	"EnergyGlow", "Flakes01", "Flakes02", "Flakes03", "Shine", "BaseGlow", "WispGlow", "Sparkles01", "Sparkles02",
}
-- Blizzard's lights around the spark. Ours replaces them.
local AROUND = { "StandardGlow", "CraftGlow", "ChannelShadow" }
-- Glows in the outline of Blizzard's bar, which our panel doesn't have. Animations set their alpha, so they lose their
-- art instead.
local OUTER = { "InterruptGlow", "ChargeGlow" }
local NOTHING = { 0, 0, 0, 0 }

local hooked = {}
local full = setmetatable({}, { __mode = "k" })   -- bar -> true while it shows the art of a finished cast
local stopped = setmetatable({}, { __mode = "k" })   -- bar -> true while that cast was interrupted or failed
local hatched = setmetatable({}, { __mode = "k" })   -- fills we set to tile
local docked = setmetatable({}, { __mode = "k" })    -- bar -> true while name, time and icon are laid out in one row
local worn = setmetatable({}, { __mode = "k" })      -- bar -> true while it's painted with our art, nil with the game's
local tinted = setmetatable({}, { __mode = "k" })    -- bar -> true while GameFill has recolored Blizzard's fill
local locks = setmetatable({}, { __mode = "k" })     -- bar -> true if its last cast can't be interrupted. Can be secret
local sizes = setmetatable({}, { __mode = "k" })     -- bar -> font size of the name before Fit shrinks it
-- bar -> its overlay frames and their state:
--   coat, guard   UI.CastCoat and UI.CastGuard. guard is nil until the first cast that needs it
--   over          parent of the text, one frame level above the guard
--   k             the bar's height / UI.GUARD.TALL, the scale both overlays take
--   side          icon size
--   back          the dark background behind the icon
--   icon          true while the bar shows its icon because of us
--   shut          true while the guard is shown, also if a secret boolean sets its alpha to 0
--   shaded        true while Shade controls the icon's alpha
local dress = {}
local wasGameArt
local TEXT_IN = 4    -- text inset on a docked bar
local ICON_GAP = 1   -- the line between icon and bar outside the cockpit, which uses a different gap

-- Returns the icon size and its gap to the bar while the cockpit holds this bar, else nil.
local function Docked(bar)
	if bar ~= PlayerCastingBarFrame then return nil end
	if not Shy.Console.CockpitHolds("cast") then return nil end
	return Shy.Console.CockpitCast()
end

local function Bars()
	local list = { PlayerCastingBarFrame, PetCastingBarFrame, TargetFrameSpellBar, FocusFrameSpellBar }
	for _, frame in ipairs(BossTargetFrameContainer.BossTargetFrames) do list[#list + 1] = frame.spellbar end
	return list
end

-- Name and time are outlined, because the fill moves under them and its end is bright. On our fill they have a shadow too
-- (Shadow).
local function LabelFont(size)
	return UI.TitleFont(size, "OUTLINE")
end

-- NameFont because the time has a localized letter ("2.4 s").
local function TimeFont(size)
	return UI.NameFont(size, "OUTLINE")
end

-- Call it after setting a font object, which also sets the shadow.
local function Shadow(bar, fontString)
	if not worn[bar] then return end
	fontString:SetShadowOffset(1, -1)
	fontString:SetShadowColor(0, 0, 0, 1)
end

-- Whether the time shows on this bar. Only the bars from Blizzard's big template have one.
local function Timed(bar)
	return bar.CastTimeText and bar.showCastTimeSetting and true or false
end

-- The bar's height, or nil when it can't be measured.
local function Tall(bar)
	if bar.showShield then return FOE_TALL end
	local tall = bar:GetHeight()
	if issecretvalue(tall) or not tall or tall <= 0 then return nil end
	return tall
end

-- Returns the y offset that centers a font string's digits in a row `room` units tall (Theme.InkRise).
-- capitals: center capital letters instead. Reads the string's font, so set the font first.
local function Rise(bar, fontString, room, capitals)
	local per, screen = Shy.Per(bar), UIParent:GetEffectiveScale()
	local file, size, flags = fontString:GetFont()
	return Theme.InkRise(file, size, flags, per and screen * per / (UI.Per(UIParent) or per), room, per, capitals)
end

-- The room for the name, or nil when the bar can't be measured.
local function Room(bar, size)
	local width
	if bar.showShield then width = bar.boss and BOSS_WIDTH or FOE_WIDTH else width = bar:GetWidth() end
	if issecretvalue(width) or not width or width <= 0 then return nil end
	local time = Timed(bar) and size * WORDS.time or 0
	return width - 2 * TEXT_IN - time
end

-- Returns the colors of the name and the time. Blizzard's fill can be as gold as the theme's text, so on it both are
-- white, as in the game.
local function Ink(bar)
	if worn[bar] then return C.text, UI.colors.text end
	return WHITE, WHITE
end

-- Makes a long name smaller until it fits. A secret name keeps its size and is cut by the game.
local function Fit(bar)
	local size = sizes[bar]
	if not size then return end
	local text, room = bar.Text, Room(bar, size)
	text:SetFontObject(LabelFont(size))
	while room and size > WORDS.least do
		local ok, width = pcall(text.GetUnboundedStringWidth, text)
		if not ok or issecretvalue(width) or type(width) ~= "number" or width <= room then break end
		size = size - 1
		text:SetFontObject(LabelFont(size))
	end
	Shadow(bar, text)
	local ink = Ink(bar)
	text:SetTextColor(ink[1], ink[2], ink[3])   -- SetFontObject also sets the font's color
end

-- Places name and time in one row on the bar. A long name ends where the time starts.
local function InRow(kit, bar)
	local text, time = bar.Text, bar.CastTimeText
	local tall = Tall(bar) or FOE_TALL
	local up, timeUp = Rise(bar, text, tall, true), time and Rise(bar, time, tall) or 0
	kit:Justify(text, "LEFT")
	if Timed(bar) then
		kit:Place(text, 0, nil, { "LEFT", bar, "LEFT", TEXT_IN, up }, { "RIGHT", time, "LEFT", -TEXT_IN, up - timeUp })
	else
		kit:Place(text, 0, nil, { "LEFT", bar, "LEFT", TEXT_IN, up }, { "RIGHT", bar, "RIGHT", -TEXT_IN, up })
	end
	-- Width and height 0: as big as its text. The kit puts back the size it measured, which would cut a longer time.
	if time then kit:Place(time, 0, 0, { "RIGHT", bar, "RIGHT", -TEXT_IN, timeUp }) end
end

-- Sets the font, size and color of the name and time.
local function Face(kit, bar)
	local text, time = bar.Text, bar.CastTimeText
	local size = WORDS.on
	if docked[bar] then
		local tall = bar:GetHeight()
		if not issecretvalue(tall) and tall then
			size = math.min(WORDS.most, math.max(size, math.floor(tall * WORDS.share)))
		end
	end
	sizes[bar] = size
	local ink, timeInk = Ink(bar)
	kit:FontObject(text, LabelFont(size))
	Shadow(bar, text)
	kit:Text(text, ink)
	if time then
		kit:FontObject(time, TimeFont(size))
		Shadow(bar, time)
		kit:Text(time, timeInk)
	end
end

local function Letter(kit, bar)
	Face(kit, bar)
	InRow(kit, bar)
	Fit(bar)
end

-- Returns a CastingBarType, or nil when it's secret.
local function State(bar)
	local state = bar.barType
	if issecretvalue(state) then return nil end
	return state or CastingBarType.Standard
end

local function There(value)
	return issecretvalue(value) or value ~= nil
end

-- For a secret barType: the running cast's CastingBarType, and whether it can't be interrupted, which can be secret or
-- nil. Returns nothing when no cast is running.
local function Running(bar)
	if not bar.unit then return end
	local name, _, _, _, _, _, _, locked = UnitCastingInfo(bar.unit)
	if There(name) then return CastingBarType.Standard, locked end
	local empowered
	name, _, _, _, _, _, locked, _, empowered = UnitChannelInfo(bar.unit)
	if There(name) then return empowered and CastingBarType.Empowered or CastingBarType.Channel, locked end
end

-- Returns the cast's CastingBarType, and true if it can't be interrupted. The second value can be secret. UnitCastingInfo
-- returns nothing for a finished cast, so with a secret barType the value cached at its start is used.
local function Kind(bar)
	local state, locked = State(bar), nil
	if state == CastingBarType.Interrupted or stopped[bar] then return CastingBarType.Interrupted, false end
	if state then
		locked = state == CastingBarType.Uninterruptable
	else
		state, locked = Running(bar)
		if full[bar] then locked = locks[bar] end
		if not There(locked) then locked = false end
	end
	locks[bar] = locked
	return state, locked
end

-- Returns the state of your interrupt for this bar's cast: "now" (ready), "wait" (on cooldown), or nil if you have none,
-- can't attack the unit, or the cast has finished. Doesn't check whether the cast can be interrupted, because that can
-- be secret: the callers handle it.
local function Stand(bar)
	if not bar.showShield or not bar.unit or full[bar] then return nil end
	local can = UnitCanAttack("player", bar.unit)
	if issecretvalue(can) or not can then return nil end
	return (Shy.Stops.State())
end

-- Returns r, g, b. finished: the bar shows a finished cast. stand: the result of Stand.
local function FillColor(state, finished, stand)
	local c
	if state == CastingBarType.Interrupted then
		c = UI.colors.bad
	elseif state == CastingBarType.Uninterruptable then
		c = C.idle
	elseif finished then
		c = Theme.light
	elseif stand == "now" then
		c = UI.CastStop().fill
	else
		local r, g, b
		if state == CastingBarType.Channel then r, g, b = B.Ramp(0.8) else r, g, b = Theme.Accent() end
		local k = stand == "wait" and WAIT or 1
		return r * k, g * k, b * k
	end
	return c[1], c[2], c[3]
end

-- Blizzard's glows, in the theme's light.
local function PaintLights(kit, bar)
	kit:Tint(bar.Flash, Theme.light)
	if docked[bar] then return end
	for _, key in ipairs(FINISH) do kit:Tint(bar[key], Theme.light) end
end

-- Our spark. It's anchored to the fill, so it's on the fill's end even when the cast's times are secret. Blizzard's is
-- hidden by alpha and still says when one shows.
local sparks = {}   -- bar -> { line, trail, flare, breath: the flare's animation, fill: the fill it's anchored to }

local function RestSpark(bar)
	local spark = sparks[bar]
	if not spark then return end
	spark.line:Hide()
	spark.trail:Hide()
	spark.flare:Hide()
	spark.breath:Stop()
end

local function Spark(bar)
	-- An empowered cast has no fill of ours to follow.
	if not worn[bar] or State(bar) == CastingBarType.Empowered then return RestSpark(bar) end
	bar.Spark:SetAlpha(0)   -- an interrupt's animation sets it to 1
	if full[bar] or not bar.Spark:IsShown() then return RestSpark(bar) end
	local fill = bar:GetStatusBarTexture()
	if not fill then return end
	local spark = sparks[bar]
	if not spark then
		spark = { line = bar:CreateTexture(nil, "OVERLAY", nil, -1), trail = bar:CreateTexture(nil, "ARTWORK", nil, 3),
			flare = bar:CreateTexture(nil, "ARTWORK", nil, 5) }
		-- The light is cut at the bar's start.
		local mask = bar:CreateMaskTexture()
		mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(bar)
		spark.trail:SetBlendMode("ADD")
		spark.trail:SetTexture("Interface\\Buttons\\WHITE8X8")
		spark.trail:AddMaskTexture(mask)
		spark.flare:SetBlendMode("ADD")
		UI.Mipped(spark.flare, Shy.MEDIA .. "CastFlare", "CLAMP", "CLAMP")
		spark.breath = spark.flare:CreateAnimationGroup()
		spark.breath:SetLooping("BOUNCE")
		local fade = spark.breath:CreateAnimation("Alpha")
		fade:SetFromAlpha(1)
		fade:SetToAlpha(SPARK.low)
		fade:SetDuration(SPARK.breath)
		fade:SetSmoothing("IN_OUT")
		sparks[bar] = spark
	end
	if spark.fill ~= fill then
		spark.fill = fill
		for _, piece in ipairs({ spark.line, spark.trail }) do
			piece:ClearAllPoints()
			piece:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
			piece:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
		end
		spark.flare:ClearAllPoints()
		spark.flare:SetPoint("CENTER", fill, "RIGHT", 0, 0)
	end
	local light, per = Theme.light, Shy.Per(bar)
	local art = UI.CastArt()
	local hard = art ~= nil and art.hard == true
	if hard then
		local wide, alpha = SPARK.slash[1], SPARK.slash[2]
		spark.line:SetWidth(UI.Px(SPARK.ink, per, 1))
		spark.line:SetColorTexture(0, 0, 0, 1)
		spark.trail:SetWidth(wide + SPARK.ink)
		Shy.Gradient(spark.trail, "HORIZONTAL", light[1], light[2], light[3], alpha, light[1], light[2], light[3], alpha)
	else
		local tall = Tall(bar) or FOE_TALL
		local r, g, b = Theme.Accent()
		spark.line:SetWidth(UI.Px(SPARK.line, per, 1))
		spark.line:SetColorTexture(light[1], light[2], light[3], SPARK.alpha)
		spark.trail:SetWidth(SPARK.trail)
		Shy.Gradient(spark.trail, "HORIZONTAL", r, g, b, 0, light[1], light[2], light[3], SPARK.glow)
		spark.flare:SetSize(tall * SPARK.flare[1], tall * SPARK.flare[2])
		spark.flare:SetVertexColor((r + light[1]) / 2, (g + light[2]) / 2, (b + light[3]) / 2)
	end
	spark.line:Show()
	spark.trail:Show()
	spark.flare:SetShown(not hard)
	if hard then
		spark.breath:Stop()
	elseif not spark.breath:IsPlaying() then
		spark.breath:Play()
	end
end

-- Call it before Blizzard's art goes back on: our fill tiles, and theirs must not.
local function Unhatch(bar)
	local fill = bar:GetStatusBarTexture()
	if fill and hatched[fill] then
		hatched[fill] = nil
		Skin.Unhatch(bar)   -- or a new bar fill would put ours back on
		fill:SetHorizTile(false)
	end
end

-- Whether this bar's look has an icon. Icon:IsShown() isn't usable here: in HandleCastStart, UpdateBarFillTexture runs
-- before UpdateIconShown.
local function Iconed(bar)
	local d = dress[bar]
	return docked[bar] or d and d.icon or bar.showIcon and (bar.look == nil or bar.look == "UNITFRAME") or false
end

-- Hides the icon while the guard's shield covers it. Uses alpha, because locks[bar] can be secret.
local function Shade(bar)
	local d = dress[bar]
	local shut = d ~= nil and d.shut and Iconed(bar)
	if not shut and not (d and d.shaded) then return end
	d.shaded = shut
	-- Not `shut and locks[bar] or false`: that truth-tests the secret.
	local locked = false
	if shut and There(locks[bar]) then locked = locks[bar] end
	bar.Icon:SetAlphaFromBoolean(locked, 0, 1)
end

-- Shows the guard if the cast can't be interrupted, else the coat. With a secret `locked` both frames are shown, and
-- SetAlphaFromBoolean makes one of them transparent.
local function Protect(bar, locked)
	local d = dress[bar]
	local shut = issecretvalue(locked) or locked
	if not shut and not d.shut then return end
	d.shut = shut and true or nil
	if shut then
		local guard, k = d.guard, d.k
		if not guard then
			guard = UI.CastGuard(bar, true)
			d.guard = guard
		end
		guard:Lay(k, Iconed(bar) and bar.Icon, math.min(UI.GUARD.SHIELD * k, d.side * SHIELD))
		guard:Paint()
		guard:SetAlphaFromBoolean(locked, 1, 0)
		guard:Show()
		d.coat:SetAlphaFromBoolean(locked, 0, 1)
	else
		d.guard:Hide()
		d.coat:SetAlpha(1)
	end
	Shade(bar)
end

-- Sets the fill's texture and color, and shows the coat or the guard. An empowered cast is skipped: Blizzard draws its
-- stages instead of a fill.
local function PaintFill(bar)
	local state, locked = Kind(bar)
	local d = dress[bar]
	local stand = Stand(bar)
	if state == CastingBarType.Empowered then
		Unhatch(bar)
		if d then
			Protect(bar, false)
			d.coat:Hide()
		end
		return
	end
	Skin.HatchBar(bar)
	hatched[bar:GetStatusBarTexture()] = true
	local r, g, b = FillColor(state, full[bar], stand)
	if issecretvalue(locked) and not full[bar] then
		local idle, Pick = C.idle, C_CurveUtil.EvaluateColorValueFromBoolean
		r, g, b = Pick(locked, idle[1], r), Pick(locked, idle[2], g), Pick(locked, idle[3], b)
	end
	bar:SetStatusBarColor(r, g, b)
	if not d then return end
	d.coat:Lay(d.k, false)
	d.coat:Paint(stand == "now" and UI.CastStop().line or nil)
	d.coat:Show()
	Protect(bar, locked)
end

-- Colors Blizzard's fill in a look with the game's art. Does nothing unless the look's tint option is on (UI.GameTone
-- returns nil when it's off). With it on, the fill is desaturated and tinted. An interrupted cast keeps Blizzard's red.
local function GameFill(bar)
	local tone, fill = UI.GameTone(1), bar:GetStatusBarTexture()
	if not fill or not (tone or tinted[bar]) then return end
	tinted[bar] = tone and true or nil
	local state, locked = Kind(bar)
	if state == CastingBarType.Empowered then return end
	local plain = not tone or state == CastingBarType.Interrupted
	fill:SetDesaturated(not plain)
	local r, g, b = 1, 1, 1
	if not plain and state ~= CastingBarType.Uninterruptable then
		local stand = Stand(bar)
		if stand == "now" then
			local c = UI.CastStop().fill
			r, g, b = c[1], c[2], c[3]
		else
			local k = stand == "wait" and WAIT or 1
			r, g, b = tone()
			r, g, b = r * k, g * k, b * k
		end
		if issecretvalue(locked) then
			local Pick = C_CurveUtil.EvaluateColorValueFromBoolean
			r, g, b = Pick(locked, 1, r), Pick(locked, 1, g), Pick(locked, 1, b)
		end
	end
	bar:SetStatusBarColor(r, g, b)
end

-- Updates the fill after Blizzard changed it. Checks `worn` instead of ns.GameArt(), because after a theme change the bar
-- keeps the previous look's art until Paint runs.
local function Refill(bar)
	if worn[bar] then PaintFill(bar) elseif tinted[bar] then GameFill(bar) end
end

-- Does what Blizzard's UpdateBarFillTexture would. A secret kind gets the ordinary fill until its next cast.
local function BlizzardFill(bar)
	Unhatch(bar)
	local state = State(bar) or stopped[bar] and CastingBarType.Interrupted or CastingBarType.Standard
	if state == CastingBarType.Empowered then return end
	local info = CastingBarTypeInfo[state]
	bar:SetStatusBarTexture(full[bar] and info.full or info.filling)
	bar:SetStatusBarColor(1, 1, 1)
end

local function ShowIcon(bar)
	-- Blizzard hides the icon on your bar.
	if docked[bar] or dress[bar] and dress[bar].icon then bar.Icon:Show() end
	-- The icon of another unit's bar can be hidden by a secret value.
	if dress[bar] and dress[bar].back then
		local shown = bar.Icon:IsShown()
		dress[bar].back:SetShown(worn[bar] == true and not issecretvalue(shown) and shown)
	end
	Shade(bar)
end

-- The next cast mark (the `queue` option)
--
-- Lights the last part of your cast bar, where the game already accepts your next spell (its spell queue window). Your
-- latency is lit brighter inside it.
-- The cast's length can be secret, so we can't work out how wide that is. Instead two invisible status bars on top get
-- the cast's length as their maximum and our seconds as their value. The visible textures are anchored to their fills.
-- It's set when a cast starts or is pushed back. Nothing runs in between.
local MARK = { wash = 0.2, tip = 0.25, line = 0.85, sub = 2 }   -- sub: the ARTWORK sublevel (Blizzard's frame is 4)
-- bar -> { queue, lag: the invisible bars, queueFill, lagFill: their fills, wash, tip, line: what shows, way: see Aim }
local marks = {}

local function Rest(mark)
	mark.wash:Hide()
	mark.tip:Hide()
	mark.line:Hide()
end

-- 0 for anything secret or missing.
local function Ms(value)
	if issecretvalue(value) or type(value) ~= "number" or value <= 0 then return 0 end
	return value
end

local function Set(flag)
	return not issecretvalue(flag) and flag == true
end

-- Returns "cast", "channel", or nil when there's no next spell to press: crafting (the game starts the next one) and
-- empowered casts (you let go of the key instead).
local function Follows(bar)
	if Set(bar.reverseChanneling) or State(bar) == CastingBarType.ApplyingCrafting then return nil end
	if Set(bar.casting) then return "cast" end
	if Set(bar.channeling) then return "channel" end
end

-- Puts the mark at the end the bar runs to: the right for a cast, the left for a channel, which drains.
local function Aim(mark, way)
	if mark.way == way then return end
	mark.way = way
	local reverse = way == "cast"
	mark.queue:SetReverseFill(reverse)
	mark.lag:SetReverseFill(reverse)
	local side = reverse and "LEFT" or "RIGHT"
	mark.line:ClearAllPoints()
	mark.line:SetPoint("TOP" .. side, mark.queueFill, "TOP" .. side, 0, 0)
	mark.line:SetPoint("BOTTOM" .. side, mark.queueFill, "BOTTOM" .. side, 0, 0)
end

-- Returns false when there's nothing to mark: no cast yet, or the game's queue window is set to 0.
-- A window longer than the cast lights the whole bar, which is right: any press counts.
local function Lay(mark, bar, way)
	local length = bar.maxValue
	if not issecretvalue(length) and (type(length) ~= "number" or length <= 0) then return false end
	local window = Ms(C_Spell.GetSpellQueueWindow()) / 1000
	if window <= 0 then return false end
	local _, _, home, world = GetNetStats()
	local lag = Ms(world)
	if lag == 0 then lag = Ms(home) end
	lag = lag / 1000
	Aim(mark, way)
	mark.queue:SetMinMaxValues(0, length)
	mark.queue:SetValue(window)
	mark.lag:SetMinMaxValues(0, length)
	mark.lag:SetValue(lag)
	mark.line:SetWidth(UI.Px(1, Shy.Per(bar), 1))
	mark.wash:Show()
	mark.line:Show()
	mark.tip:SetShown(lag > 0)
	return true
end

local function Remark(m, bar)
	local mark = marks[bar]
	if not mark then return end
	local way = m.on and m.opt.queue and Follows(bar)
	if not (way and Lay(mark, bar, way)) then Rest(mark) end
end

local function Measure(bar)
	local measure = CreateFrame("StatusBar", nil, bar)
	measure:SetAllPoints(bar)
	measure:EnableMouse(false)
	measure:SetStatusBarTexture(Skin.BAR)
	local fill = measure:GetStatusBarTexture()
	fill:SetAlpha(0)
	return measure, fill
end

local function Band(bar, over, sublevel)
	local band = bar:CreateTexture(nil, "ARTWORK", nil, sublevel)
	band:SetAllPoints(over)
	band:Hide()
	return band
end

-- Runs the first time the setting is on. The end of a cast isn't hooked here: it always calls
-- UpdateBarFillTexture(true), which HookBar has.
local function MakeMark(m, bar)
	local mark = {}
	mark.queue, mark.queueFill = Measure(bar)
	mark.lag, mark.lagFill = Measure(bar)
	mark.wash = Band(bar, mark.queueFill, MARK.sub)
	mark.tip = Band(bar, mark.lagFill, MARK.sub + 1)
	mark.line = bar:CreateTexture(nil, "ARTWORK", nil, MARK.sub + 1)
	mark.line:Hide()
	marks[bar] = mark
	local again = Shy.Clocked("skin: your cast started or was pushed back", function(self) Remark(m, self) end)
	hooksecurefunc(bar, "HandleCastStart", again)
	hooksecurefunc(bar, "HandleCastDelayed", again)
	hooksecurefunc(bar, "HandleChannelUpdateDelayed", again)
	return mark
end

-- Reparents the text and the next cast mark: to dress[bar].over, so the coat and guard don't cover them, or to the bar.
local function Lift(bar, parent)
	bar.Text:SetParent(parent)
	if bar.CastTimeText then bar.CastTimeText:SetParent(parent) end
	local mark = marks[bar]
	if not mark then return end
	mark.wash:SetParent(parent)
	mark.tip:SetParent(parent)
	mark.line:SetParent(parent)
end

-- Colors the mark, and shows it if a cast is already running.
local function PaintMark(m)
	if not m.opt.queue then return end
	local bar = PlayerCastingBarFrame
	local mark = marks[bar]
	if not mark then
		mark = MakeMark(m, bar)
		if worn[bar] and dress[bar] then Lift(bar, dress[bar].over) end
	end
	local light = Theme.light
	mark.wash:SetColorTexture(light[1], light[2], light[3], MARK.wash)
	mark.tip:SetColorTexture(light[1], light[2], light[3], MARK.tip)
	mark.line:SetColorTexture(light[1], light[2], light[3], MARK.line)
	Remark(m, bar)
end

-- Creates and sizes the coat and the text's parent frame. PaintFill shows them. side: icon size. Does nothing if the
-- bar's height can't be read.
local function Dress(bar, side)
	local tall = Tall(bar)
	if not tall then return end
	local d, level = dress[bar], bar:GetFrameLevel()
	if not d then
		d = { coat = UI.CastCoat(bar, true), over = CreateFrame("Frame", nil, bar) }
		d.over:SetAllPoints(bar)
		d.over:EnableMouse(false)
		dress[bar] = d
	end
	d.coat:SetFrameLevel(level + 1)
	if d.guard then d.guard:SetFrameLevel(level + 2) end
	d.over:SetFrameLevel(level + 3)
	d.k, d.side = tall / UI.GUARD.TALL, side
	-- A pixel larger than the icon, as Blizzard's background is than the bar. It covers the inner lines of a thick edge.
	if not d.back then d.back = bar:CreateTexture(nil, "BACKGROUND", nil, 2) end
	local past = UI.Px(1, Shy.Per(bar), 1)
	d.back:ClearAllPoints()
	d.back:SetPoint("TOPLEFT", bar.Icon, -past, past)
	d.back:SetPoint("BOTTOM", bar.Icon, 0, -past)
	d.back:SetPoint("RIGHT", bar, "LEFT")
	Lift(bar, d.over)
end

local function Undress(bar)
	local d = dress[bar]
	if not d then return end
	Protect(bar, false)
	d.coat:Hide()
	if d.back then d.back:Hide() end
	if d.icon then
		d.icon = nil
		bar.Icon:SetShown(bar:ShouldIconBeShown() == true)
	end
	Lift(bar, bar)
end

-- Shy.Stops only fires SHY_STOPS while it has a watcher, so it's watched while a target, focus or boss bar is visible.
-- Visibility comes from the OnShow and OnHide of a child frame, so no script is added to Blizzard's bar.
local up = {}      -- bar -> true while it's visible
local eyes = {}    -- bar -> its child frame
local function Watch()
	local on = false
	for bar in pairs(up) do on = on or worn[bar] or tinted[bar] or false end
	Shy.Stops.Watch("castbars", on)
end
local function Eye(bar)
	if eyes[bar] or not bar.showShield then return end
	local eye = CreateFrame("Frame", nil, bar)
	eyes[bar] = eye
	local shown = bar:IsVisible()
	up[bar] = not issecretvalue(shown) and shown or nil
	eye:SetScript("OnShow", Shy.Clocked("skin: a target's cast bar shows", function()
		up[bar] = true
		Watch()
	end))
	eye:SetScript("OnHide", Shy.Clocked("skin: a target's cast bar hides", function()
		up[bar] = nil
		Watch()
	end))
end

local function HookBar(m, bar)
	if hooked[bar] then return end
	hooked[bar] = true
	hooksecurefunc(bar, "UpdateBarFillTexture", function(self, finished)
		full[self] = finished and true or nil
		stopped[self] = nil
		if finished and marks[self] then Rest(marks[self]) end
		if m.on then Refill(self) end
	end)
	-- Blizzard shows the spark for a new cast, and on a full bar only for an interrupted one. That's how we know when
	-- barType is secret.
	hooksecurefunc(bar, "ShowSpark", function(self)
		if full[self] then
			stopped[self] = true
			if m.on then Refill(self) end
		end
		if m.on then Spark(self) end
	end)
	hooksecurefunc(bar, "HideSpark", RestSpark)
	hooksecurefunc(bar.Text, "SetText", function()
		if m.on and (worn[bar] or docked[bar]) then Fit(bar) end
	end)
	hooksecurefunc(bar, "UpdateIconShown", function(self)
		if m.on then ShowIcon(self) end
	end)
	-- SetLook moves the name and resets its font. Those are what to put back from now on, not the last look's.
	hooksecurefunc(bar, "SetLook", function(self)
		if not m.on then return end
		local kept = m.kit.seen[self.Text]
		if kept then kept.points, kept.size, kept.font = nil, nil, nil end
		m:Refresh()
	end)
	-- The name makes room for the time.
	local timed = Timed(bar)
	hooksecurefunc(bar, "SetCastTimeTextShown", function(self)
		local now = Timed(self)
		if now == timed then return end
		timed = now
		if m.on then m:Refresh() end
	end)
end

-- Colors the empty part and what's behind the icon. Both the background and the track, because Blizzard's background
-- reaches a pixel past some bars and the track doesn't.
local empty = {}
local function Empty(kit, bar)
	local well = C.well
	empty[1], empty[2], empty[3], empty[4] = well[1] * EMPTY, well[2] * EMPTY, well[3] * EMPTY, well[4]
	kit:Art(bar.Background, empty)
	kit:Track(bar, empty)
	local back = dress[bar] and dress[bar].back
	if back then back:SetColorTexture(empty[1], empty[2], empty[3], 1) end
end

-- Sizes the panel's frame round icon and bar, and returns it. The look's edge decides how far out it goes, so call it
-- again after a change of look.
local hugs = {}   -- bar -> that frame
local function Hug(bar, side)
	local hug = hugs[bar]
	if not hug then
		hug = CreateFrame("Frame", nil, bar)
		hug:EnableMouse(false)
		hugs[bar] = hug
	end
	MINI.look = Theme.Look()
	local l, t, r, b = UI.LookHug(MINI, Shy.Per(bar))
	hug:ClearAllPoints()
	hug:SetPoint("TOPLEFT", bar, -l - side - ICON_GAP, t)
	hug:SetPoint("BOTTOMRIGHT", bar, r, -b)
	return hug
end

local function PaintBar(m, kit, bar)
	HookBar(m, bar)
	local side, gap = Docked(bar)
	-- In a look with the game's art, Blizzard's bars are unchanged except for the player's: name and time are placed on
	-- the bar and the icon left of it, with or without the cockpit.
	worn[bar] = nil
	if ns.GameArt() then
		UI.GameTint(bar.Border)
		Eye(bar)
		GameFill(bar)
		if bar ~= PlayerCastingBarFrame then
			docked[bar] = nil
			return
		end
		if not side then
			local tall = bar:GetHeight()
			if issecretvalue(tall) or not tall or tall <= 0 then return end
			side, gap = tall, ICON_GAP
		end
		docked[bar] = true
		kit:Hide(bar.TextBorder)
		kit:Place(bar.Icon, side, side, { "RIGHT", bar, "LEFT", -gap, 0 })
		kit:Crop(bar.Icon, unpack(UI.ICON_TRIM))
		Letter(kit, bar)
		ShowIcon(bar)
		return
	end
	UI.GameTint(bar.Border, false)
	local look = bar.look
	if not side and not (look == nil or LOOKS[look]) then return end   -- unknown look

	worn[bar] = true
	kit:Hide(bar.TextBorder)
	docked[bar] = side and true or nil
	if not side then
		side, gap = Tall(bar) or FOE_TALL, ICON_GAP
		kit:Plate(bar, { panel = true, brackets = false, to = Hug(bar, side), hud = true, mini = true })
	end
	kit:Place(bar.Icon, side, side, { "RIGHT", bar, "LEFT", -gap, 0 })
	kit:Crop(bar.Icon, unpack(UI.ICON_TRIM))
	kit:Hide(bar.Border)
	kit:Hide(bar.Spark)
	for _, key in ipairs(AROUND) do kit:Hide(bar[key]) end
	for _, key in ipairs(OUTER) do kit:Art(bar[key], NOTHING) end
	-- A docked bar can be any size, so Blizzard's glows wouldn't fit it.
	if docked[bar] then
		for _, key in ipairs(FINISH) do kit:Art(bar[key], NOTHING) end
	end
	PaintLights(kit, bar)
	kit:Hide(bar.BorderShield)
	Eye(bar)
	Dress(bar, side)
	Empty(kit, bar)
	if dress[bar] then dress[bar].icon = look ~= "UNITFRAME" and not bar.showShield or nil end
	PaintFill(bar)
	Spark(bar)
	Letter(kit, bar)
	ShowIcon(bar)
end

local m = ns.Module({
	id = "castbars",
	title = "Cast bars",
	desc = "Cast bars fill in your color. Casts you can interrupt get another color, and ones you can't get a shield.",
	group = "screen",
	console = true, plate = true,
	words = "casting spell",
	options = {
		{ key = "queue", piece = "game.PlayerCastingBarFrame", label = "Next cast mark", default = false,
			desc = "A light at the end of your cast bar marks where you can press your next spell, brighter at the tip for your lag." },
	},

	-- The bar's height sets the icon's size in a look with the game's art.
	sized = function() return PlayerCastingBarFrame end,

	Paint = function(m, kit)
		wasGameArt = ns.GameArt()
		for _, bar in ipairs(Bars()) do PaintBar(m, kit, bar) end
		PaintMark(m)
		Watch()
	end,

	-- Changing to or from a look with the game's art needs a full Paint.
	Recolors = function()
		return wasGameArt == ns.GameArt()
	end,
	Recolor = function(m, kit)
		if wasGameArt then
			for _, bar in ipairs(Bars()) do GameFill(bar) end
			Watch()
		end
		for bar in pairs(worn) do
			Empty(kit, bar)
			if not docked[bar] and dress[bar] then Hug(bar, dress[bar].side) end
			PaintLights(kit, bar)
			PaintFill(bar)
			Spark(bar)
			Letter(kit, bar)
		end
		PaintMark(m)
	end,

	-- Resets what the kit doesn't restore: the overlays, the fill, the spark, a docked bar's icon and the next cast mark.
	Clear = function(m)
		if not m.on then wipe(worn) end
		for _, bar in ipairs(Bars()) do
			Undress(bar)
			if tinted[bar] then
				tinted[bar] = nil
				bar:GetStatusBarTexture():SetDesaturated(false)
			end
			UI.GameTint(bar.Border, false)
			BlizzardFill(bar)
			RestSpark(bar)
			sizes[bar] = nil
			if bar.CastTimeText then bar.CastTimeText:SetSize(0, 0) end   -- Blizzard gives it no size
			if docked[bar] then
				docked[bar] = nil
				bar.Icon:SetShown(bar:ShouldIconBeShown() == true)
			end
		end
		for _, mark in pairs(marks) do Rest(mark) end
		if not m.on then Watch() end
	end,
})

-- Fires when your interrupt goes on cooldown or becomes ready. Only visible bars with a running cast use its state.
Shy:On("SHY_STOPS", Shy.Clocked("skin: your interrupt, on the cast bars", function()
	if not m.on then return end
	for bar in pairs(up) do
		if not full[bar] then Refill(bar) end
	end
end))

-- This fires whenever the cockpit moves. Only repaint when it takes or lets go of the bar, or the icon's size changes.
local held
Shy:On("SHY_COCKPIT", function()
	if not m.on then return end
	local size, gap = Docked(PlayerCastingBarFrame)
	local now = size and (size .. ":" .. tostring(gap)) or false
	if now == held then return end
	held = now
	m:Refresh()
end)
