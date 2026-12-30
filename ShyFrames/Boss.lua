-- What a boss's frame has that your target's hasn't: a cast row under the bars, and a light at the frame's open end while
-- the boss is your target. Everything else is the target's plate (L.UNITS.boss). Sizes are in L.BOSS and L.BossRow.
--
-- The row is an icon and a bar with the spell's name and the seconds left. In our look it's drawn with UI.CastCoat and
-- UI.CastGuard, as on nameplates, and its color shows whether your interrupt is ready (Shy.Stops). On a frame in the
-- game's art it has the game's cast bar art (L.BOSS_CAST) and no seconds.
--
-- A cast's times, its name and "not interruptible" can be secret. A duration object drives the bar, a text binding writes
-- the seconds, and secret booleans go straight to SetAlphaFromBoolean.

local ADDON, ns = ...
local L, P = ns.Layout, ns.Plate
local B, UI, Theme, Skin = Shy.Brand, Shy.UI, Shy.Theme, Shy.Skin
local Secret = ns.Units.Secret

local HOLD = 0.8       -- seconds "Interrupted" shows
local WAIT = 0.5       -- brightness of the bar while your interrupt is on cooldown
local TROUGH = 0.85    -- alpha of the bar's empty part in our look
local DIGITS = 2.1     -- room for the seconds, as a multiple of the font size
local EVENTS = {
	"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
	"UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
	"UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}
-- Ignored while "Interrupted" is showing.
local ENDS = { UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_CHANNEL_STOP = true }

local casting, casts = {}, 0   -- the plates showing a cast, and how many
local tenths

local function Tenths()
	if not tenths then
		tenths = C_StringUtil.CreateNumericRuleFormatter()
		tenths:AddBreakpoint({ threshold = 0, step = 0.1, format = "%.1f" })
	end
	return tenths
end

-- Your interrupt's cooldown is watched only while a boss casts.
local function Casting(plate, on)
	on = on or nil
	if casting[plate] == on then return end
	casting[plate] = on
	casts = casts + (on and 1 or -1)
	Shy.Stops.Watch("bosses", casts > 0)
end

-- Creates the row on the first cast.
local function Build(self)
	local level = self.owner:GetFrameLevel() + P.LEVELS.heal
	local row = CreateFrame("Frame", nil, self.owner)
	row:Hide()
	row:SetFrameLevel(level)
	row.edge = row:CreateTexture(nil, "BACKGROUND")   -- the dark line around the icon
	row.edge:SetColorTexture(0, 0, 0, 0.9)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetTexCoord(unpack(UI.ICON_TRIM))

	local bar = CreateFrame("StatusBar", nil, row)
	bar:SetFrameLevel(level)
	bar.trough = bar:CreateTexture(nil, "BACKGROUND")
	bar.trough:SetAllPoints()
	bar.trough:SetColorTexture(0, 0, 0, TROUGH)
	-- "Interrupted" gets a separate texture: a bar driven by SetTimerDuration may keep its value for a moment.
	bar.stop = bar:CreateTexture(nil, "ARTWORK", nil, 1)
	bar.stop:SetAllPoints()
	bar.stop:Hide()
	row.bar = bar

	local over = CreateFrame("Frame", nil, row)
	over:SetAllPoints()
	over:SetFrameLevel(level + 4)   -- over UI.CastGuard, two levels above the bar
	row.over = over
	row.spell = UI.Words(over, P.BandFont(L.BOSS.text), nil, { world = true, justify = "LEFT", wrap = false })
	row.time = UI.Words(over, P.BandFont(L.BOSS.text), nil, { world = true, justify = "RIGHT", wrap = false })
	row.binding = C_DurationUtil.CreateDurationTextBinding()
	row.binding:SetFontString(row.time)
	row.binding:SetFormatter(Tenths())
	-- Sets the font of the spell's name and centers its capitals in the bar.
	row.letter = function(points)
		if row.points == points and row.lettered == self.lettered then return end
		row.points, row.lettered = points, self.lettered
		P.Letter(row.spell, P.BandFont(points))
		row.spell:SetTextColor(1, 1, 1)
	end
	self.castRow = row
	return row
end

-- Creates the parts of the game's cast bar.
local function GameArt(row)
	local art, bar = row.art, row.bar
	if art then return art end
	art = { ground = bar:CreateTexture(nil, "BACKGROUND", nil, 1), spark = bar:CreateTexture(nil, "OVERLAY", nil, 1),
		rim = bar:CreateTexture(nil, "OVERLAY"), shield = row.over:CreateTexture(nil, "ARTWORK") }
	art.ground:SetAllPoints()
	art.spark:SetBlendMode("ADD")
	art.shield:SetPoint("CENTER", row.icon)
	art.lock = CreateFrame("StatusBar", nil, bar)
	art.lock:SetAllPoints()
	art.lock:SetFrameLevel(bar:GetFrameLevel())
	row.art = art
	return art
end

-- Gives a status bar one of the fills in L.BOSS_CAST.
local function Fill(bar, def)
	bar:SetStatusBarTexture(def.fill)
	bar:GetStatusBarTexture():SetHorizTile(false)   -- an atlas set to tile draws nothing
	local tint = def.tint
	if tint then bar:SetStatusBarColor(tint[1], tint[2], tint[3]) else bar:SetStatusBarColor(1, 1, 1) end
end

-- Switches the row between our look and the game's art.
local function Wear(self, row, game)
	local style = game and L.BOSS_CAST or nil
	local key = game and (L.styled or "game") or "look"
	if row.worn == key then return end
	row.worn = key
	local bar, art = row.bar, game and GameArt(row) or row.art
	bar.trough:SetShown(not game)
	row.edge:SetShown(not game)
	if art then
		for _, piece in ipairs({ art.ground, art.spark, art.lock }) do piece:SetShown(game) end
		art.rim:SetShown(game and style.rim ~= false)
		art.shield:SetAlpha(0)
	end
	if not game then
		Skin.Hatch(bar.stop)
		Skin.HatchBar(bar)
		return
	end
	if row.coat then row.coat:Hide() end
	if row.guard then row.guard:Hide() end
	Skin.Unhatch(bar)
	Skin.Unhatch(bar.stop)
	bar.stop:SetHorizTile(false)
	bar.stop:SetVertexColor(1, 1, 1)
	L.SetAtlas(bar.stop, style.stopped)
	L.SetAtlas(art.ground, style.ground)
	L.SetAtlas(art.spark, style.spark[1])
	L.SetAtlas(art.shield, style.shield)
	if style.rim then L.SetAtlas(art.rim, style.rim[1]) end
	Fill(art.lock, style.fills.locked)
end

-- Places the row under the bars, as wide as the name's band.
local function Lay(self)
	local row, band = self.castRow, self.rects and self.rects.band
	if not row or not band then return end
	local game = self.gameFramed == true
	Wear(self, row, game)
	local boss, k, per = L.BOSS, self.layout.height / L.GAME_ROWS.target.art, self.per
	local top, tall = L.BossRow()
	top, tall = UI.Px(top, per), UI.Px(tall, per)
	local line = UI.Px(1, per, 1)
	self:At(row, "TOPLEFT", UI.Px(band.x, per), -top)
	row:SetSize(UI.Px(band.w, per), tall)
	row.icon:ClearAllPoints()
	row.icon:SetPoint("TOPLEFT", line, -line)
	row.icon:SetSize(tall - 2 * line, tall - 2 * line)
	row.edge:SetPoint("TOPLEFT")
	row.edge:SetSize(tall, tall)
	local bar, gap = row.bar, UI.Px(boss.gap * k, per, 1)
	bar:SetPoint("TOPLEFT", tall + gap, 0)
	bar:SetPoint("BOTTOMRIGHT")
	row.tall, row.width, row.k = tall, band.w - tall - gap, k
	row.timed = not game
	if game then
		local style, art = L.BOSS_CAST, row.art
		art.spark:SetSize(style.spark[2] * tall, style.spark[3] * tall)
		art.shield:SetSize(tall, tall)
		if style.rim then
			local past = style.rim[2] * tall
			art.rim:SetPoint("TOPLEFT", -past, past)
			art.rim:SetPoint("BOTTOMRIGHT", past, -past)
		end
	end
	row.points, row.fit = nil, nil
end

-- Writes the spell's name in the largest font that fits beside the seconds, and places both by their ink.
local function Say(self, text)
	local row = self.castRow
	local want = math.max(6, math.floor(L.BOSS.text * row.k + 0.5))
	local words = L.BOSS.words * row.k
	local room = row.width - 2 * words - (row.timed and want * DIGITS or 0)
	row.spell:SetText(text)
	local size = P.FitWidth(row.spell, want, room, row.letter)
	if row.fit ~= size then
		row.fit = size
		P.Letter(row.time, P.BandFont(want))
		row.time:SetTextColor(1, 1, 1)
		local per = self.per
		local scale = per and per * PixelUtil.GetPixelToUIUnitFactor()
		local function Rise(fs, capitals)
			local file, points, flags = fs:GetFont()
			return file and Theme.InkRise(file, points, flags, scale, row.tall, per, capitals) or 0
		end
		row.spell:ClearAllPoints()
		row.spell:SetPoint("LEFT", row.bar, "LEFT", words, Rise(row.spell, true))
		row.spell:SetPoint("RIGHT", row.bar, "LEFT", words + room, Rise(row.spell, true))
		row.time:ClearAllPoints()
		row.time:SetPoint("RIGHT", row.bar, "RIGHT", -words, Rise(row.time))
	end
end

-- "now" if you can interrupt, "wait" while your interrupt is on cooldown, nil without one or on a unit you can't attack.
local function Stand(self)
	local can = UnitCanAttack("player", self.unit)
	if Secret(can) or not can then return nil end
	return (Shy.Stops.State())
end

-- Colors the row. `locked` (not interruptible) can be secret, so both states are drawn and alpha shows the right one.
local function Dress(self, locked, channel)
	local row = self.castRow
	local bar, open = row.bar, not Secret(locked) and not locked
	row.locked, row.channel = locked, channel
	bar.stop:Hide()
	if row.worn ~= "look" then
		local style, art = L.BOSS_CAST, row.art
		Fill(bar, channel and style.fills.channel or style.fills.cast)
		local fill, gray = bar:GetStatusBarTexture(), art.lock:GetStatusBarTexture()
		art.spark:ClearAllPoints()
		art.spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
		art.spark:Show()
		if open then
			fill:SetAlpha(1)
			gray:SetAlpha(0)
			art.shield:SetAlpha(0)
			row.icon:SetAlpha(1)
		else
			fill:SetAlphaFromBoolean(locked, 0, 1)
			gray:SetAlphaFromBoolean(locked, 1, 0)
			art.shield:SetAlphaFromBoolean(locked, 1, 0)
			row.icon:SetAlphaFromBoolean(locked, 0, 1)
		end
		return
	end
	local stand = Stand(self)
	local r, g, b
	if stand == "now" then
		local fill = UI.CastStop().fill
		r, g, b = fill[1], fill[2], fill[3]
	else
		if channel then r, g, b = B.Ramp(0.8) else r, g, b = Theme.Accent() end
		if stand == "wait" then r, g, b = r * WAIT, g * WAIT, b * WAIT end
	end
	bar:GetStatusBarTexture():SetAlpha(1)
	bar:SetStatusBarColor(r, g, b)
	row.icon:SetAlpha(1)
	local k = row.tall / UI.GUARD.TALL
	local coat = row.coat
	if not coat then
		coat = UI.CastCoat(bar)
		row.coat = coat
	end
	coat:Lay(k, row.icon, self.per)
	coat:Paint(stand == "now" and UI.CastStop().line or nil)
	coat:Show()
	if open then coat:SetAlpha(1) else coat:SetAlphaFromBoolean(locked, 0, 1) end
	local guard = row.guard
	if open then
		if guard then guard:Hide() end
		return
	end
	guard:Lay(k, row.icon, row.tall * 1.3)
	guard:Paint()
	guard:SetAlphaFromBoolean(locked, 1, 0)
	guard:Show()
end

-- Drives the bars when the cast's duration is secret.
local Run = Shy.Clocked("frames: a boss's cast bar runs", function(bar)
	local now = GetTime() * 1000
	bar:SetValue(now)
	if bar.second then bar.second:SetValue(now) end
end)

-- Starts a bar on a cast. from, to: its start and end, used when the duration is secret, which SetTimerDuration refuses.
local function Start(bar, duration, channel, from, to)
	if Secret(duration) then return bar:SetMinMaxValues(from, to) end
	bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate,
		channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
end

local function Stop(self)
	self.castHold = nil
	local row = self.castRow
	if not row or not casting[self] then return end
	Casting(self, false)
	row.binding:SetEnabled(false)
	row.bar:SetScript("OnUpdate", nil)
	row:Hide()
end

-- Shows the unit's current cast, or hides the row if there is none.
local function Read(self)
	local unit = self.unit
	if not (unit and self.awake) then return Stop(self) end
	local channel, duration = false, nil
	local name, text, texture, from, to, _, _, locked = UnitCastingInfo(unit)
	if Secret(name) or name ~= nil then
		duration = UnitCastingDuration(unit)
	else
		name, text, texture, from, to, _, locked = UnitChannelInfo(unit)
		if Secret(name) or name ~= nil then
			channel = true
			duration = UnitChannelDuration(unit)
		end
	end
	if not (Secret(name) or name ~= nil) or (not Secret(duration) and duration == nil) then return Stop(self) end

	self.castHold = nil
	local row = self.castRow
	if not row then
		row = Build(self)
		Lay(self)
	end
	local bar, timed = row.bar, not Secret(duration)
	-- The second bar shows a cast that can't be interrupted, or might not be.
	local second = row.art and row.worn ~= "look" and row.art.lock or nil
	if row.worn == "look" and (Secret(locked) or locked) then
		row.guard = row.guard or UI.CastGuard(bar)
		second = row.guard
	end
	bar.second = second
	Start(bar, duration, channel, from, to)
	if second then Start(second, duration, channel, from, to) end
	bar:SetScript("OnUpdate", not timed and Run or nil)
	row.icon:SetTexture(texture)
	Say(self, text)
	Dress(self, locked, channel)
	timed = timed and row.timed
	row.time:SetShown(timed)
	if timed then row.binding:SetDuration(duration) end
	row.binding:SetEnabled(timed)
	Casting(self, true)
	row:Show()
end

-- Shows "Interrupted" for a moment. `by` is the interrupter's GUID, which can be nil or secret.
local function Interrupted(self, by)
	if not casting[self] then return end
	local row = self.castRow
	local bar = row.bar
	row.binding:SetEnabled(false)
	row.time:SetText("")
	bar:SetScript("OnUpdate", nil)
	bar:GetStatusBarTexture():SetAlpha(0)
	if row.worn == "look" then
		local bad = UI.colors.bad
		bar.stop:SetVertexColor(bad[1], bad[2], bad[3])
		if row.guard then row.guard:Hide() end
		if row.coat then row.coat:SetAlpha(1) end
	else
		row.art.lock:GetStatusBarTexture():SetAlpha(0)
		row.art.shield:SetAlpha(0)
		row.art.spark:Hide()
	end
	row.icon:SetAlpha(1)
	bar.stop:Show()
	local who
	if not Secret(by) and by ~= nil then who = UnitNameFromGUID(by) end
	if Secret(who) then
		Say(self, string.format(SPELL_INTERRUPTED_BY, who))
	elseif who and who ~= "" and who ~= UNKNOWNOBJECT then
		Say(self, SPELL_INTERRUPTED_BY:format(who))
	else
		Say(self, INTERRUPTED)
	end
	local hold = GetTime() + HOLD
	self.castHold = hold
	C_Timer.After(HOLD, function()
		if self.castHold == hold then Read(self) end
	end)
end

local Heard = Shy.Clocked("frames: a boss casts", function(ears, event, _, _, _, by)
	local self = ears.plate
	-- CHANNEL_STOP has `by` only when the channel was interrupted.
	if event == "UNIT_SPELLCAST_INTERRUPTED" or (event == "UNIT_SPELLCAST_CHANNEL_STOP" and (Secret(by) or by ~= nil)) then
		Interrupted(self, by)
	elseif ENDS[event] and self.castHold and GetTime() < self.castHold then
		return
	else
		Read(self)
	end
end)

-- The light at the open end of the frame, along the name and the bars.
local function LayLight(self)
	local lit, band, health = self.aimed, self.rects and self.rects.band, self.rects and self.rects.health
	if not (band and health) then return end
	local def, per, rows = L.BOSS.light, self.per, L.GAME_ROWS.target
	local k = self.layout.height / rows.art
	local foot = (rows.power[1] + rows.power[2] + L.HOUSE_LIP) * k
	local top = math.max(0, (rows.band[1] - L.HOUSE_LIP) * k)
	local left = math.min(band.x, health[1]) - (L.HOUSE_LIP + def.gap + def.wide) * k
	lit.line:ClearAllPoints()
	self:At(lit.line, "TOPLEFT", UI.Px(left, per), -UI.Px(top, per))
	lit.line:SetSize(UI.Px(def.wide * k, per, 1), UI.Px(foot - top, per))
	lit.glow:SetSize(def.glow * k, (foot - top) * 1.5)
end

local function Light(self)
	local lit = CreateFrame("Frame", nil, self.owner)
	lit:SetAllPoints()
	lit:SetFrameLevel(self.owner:GetFrameLevel() + P.LEVELS.marks)
	lit:SetAlpha(0)
	lit.line = lit:CreateTexture(nil, "ARTWORK")
	lit.line:SetTexture("Interface\\Buttons\\WHITE8X8")
	UI.Tint(lit.line, Theme.Accent)
	lit.glow = lit:CreateTexture(nil, "BACKGROUND")
	lit.glow:SetTexture(B.GLOW)
	lit.glow:SetBlendMode("ADD")
	UI.Tint(lit.glow, Theme.Accent, L.BOSS.light.alpha)
	lit.glow:SetPoint("CENTER", lit.line)
	self.aimed = lit
end

local woven = false
local function Weave(class)
	if woven then return end
	woven = true
	local arrange, wake, sleep, update, brackets = class.Arrange, class.Wake, class.Sleep, class.Update, class.UpdateBrackets
	function class:Arrange()
		arrange(self)
		if not self.aimed then return end
		LayLight(self)
		if self.castRow then
			Lay(self)
			if casting[self] and not self.castHold then Read(self) end
		end
	end
	function class:Wake()
		wake(self)
		local ears = self.castEars
		if not ears or ears.on or not self.awake then return end
		ears.on = true
		for _, event in ipairs(EVENTS) do ears:RegisterUnitEvent(event, self.unit) end
	end
	function class:Sleep()
		sleep(self)
		local ears = self.castEars
		if not ears or not ears.on then return end
		ears.on = nil
		ears:UnregisterAllEvents()
		Stop(self)
	end
	function class:Update(newUnit)
		update(self, newUnit)
		if newUnit and self.castEars then Read(self) end
	end
	function class:UpdateBrackets()
		brackets(self)
		local lit = self.aimed
		if not lit then return end
		local mine = UnitIsUnit(self.unit, "target")
		if Secret(mine) then lit:SetAlphaFromBoolean(mine, 1, 0) else lit:SetAlpha(mine and 1 or 0) end
	end
end

local create = P.Create
function P.Create(owner, kind, defer)
	local self = create(owner, kind, defer)
	Weave(getmetatable(self))
	if kind == "boss" then
		Light(self)
		LayLight(self)   -- `create` can lay the frame out before the light exists
		self.castEars = CreateFrame("Frame", nil, owner)
		self.castEars.plate = self
		self.castEars:SetScript("OnEvent", Heard)
	end
	return self
end

-- Redraws the casts on screen for a new theme or your interrupt's new state.
local function Again()
	for plate in pairs(casting) do
		if not plate.castHold then Dress(plate, plate.castRow.locked, plate.castRow.channel) end
	end
end
Shy:On("SHY_STOPS", Shy.Clocked("frames: your interrupt, on a boss's cast bar", Again))
Shy:On("SHY_THEME", Again)
