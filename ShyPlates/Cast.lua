-- The cast row: the keel's bottom row (Plate.lua). It fades in while the keel grows downward, so nothing above moves.
-- Cast times can be secret: the bar takes the duration object (SetTimerDuration) and a text binding writes the seconds.
-- "Not interruptible" can be secret too: colors, the shield and the lights go through the boolean-evaluating setters.
--
-- What you can do about a cast, said three ways at once (Shy.Stops reads what your class stops casts with):
--   you can stop it now      your color, a bright line round the bar and a light on it
--   yours is on cooldown     the color dimmed, and how long yours still needs before the spell's name
--   it can't be stopped      grey, a shield on the icon
-- A class that stops no casts, or with the setting off, has the plain bar.
-- Who it is aimed at stands past the bar's end: in gold when it is you.
-- The game's Cast Bar Information says what the row shows (Game.Cast): the spell's name, its icon, the gold.

local ADDON, ns = ...
local L = ns.Layout
local B, UI, Theme, Skin = Shy.Brand, Shy.UI, Shy.Theme, Shy.Skin
local Secret = ns.Secret

local Cast = {}
ns.Cast = Cast

local HOLD = 0.8      -- how long "interrupted" stays up
local REVEAL = UI.MOTION.quick   -- how long the row takes to fade in
local WAIT = 0.5      -- the fill's share of its color while your stop is on cooldown
local LIGHT = 0.22    -- the light on a bar you can stop now
local AIM_GAP = 4     -- from the row's end to who the cast is aimed at

-- Heard through the plate's unit's listener (Plate.lua), which hands each to Cast.OnEvent.
local EVENTS = {
	"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
	"UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
	"UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}
Cast.EVENTS = EVENTS
-- Ignored while "Interrupted" is still showing.
local ENDS = { UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_CHANNEL_STOP = true }

-- How many plates show a cast: your stop's cooldown is followed only while one does.
local showing = 0
local function Watch()
	Shy.Stops.Watch("plates", showing > 0 and ns.T.db.stops == true)
end

local tenths
local function Tenths()
	if not tenths then
		tenths = C_StringUtil.CreateNumericRuleFormatter()
		tenths:AddBreakpoint({ threshold = 0, step = 0.1, format = "%.1f" })
	end
	return tenths
end

-- The seconds left of a cast: on or off once you set it, your theme's until then (L.CAST_TIME).
function Cast.Time()
	local on = ns.T.db.castTime
	if on == "look" then return L.CAST_TIME end
	return on
end

-- The size of the row's words: a nameplate style's own row says its own.
local function Size()
	return L.CAST_ROW and L.CAST_ROW.text or L.TEXT - 1
end

-- The row's parts. Where each stands is laid after (Lay): as the keel's bottom row, or as a nameplate style has it.
function Cast.Build(plate)
	local row = CreateFrame("Frame", nil, plate.keel)
	row:Hide()

	local icon = CreateFrame("Frame", nil, row)
	icon.line = icon:CreateTexture(nil, "BACKGROUND")
	icon.line:SetAllPoints()
	Theme.Paint(icon.line, UI.colors.pressed, 1)
	icon.art = icon:CreateTexture(nil, "ARTWORK")
	icon.shield = ns.Plate.Glyph(icon, "shield", 8)
	icon.shield:SetPoint("BOTTOMRIGHT", 2, -2)
	icon.shield:SetVertexColor(L.COLORS.silver[1], L.COLORS.silver[2], L.COLORS.silver[3])
	icon.shield:SetAlpha(0)

	local bar = ns.Plate.Bar(row)
	-- "Interrupted" is a separate texture: a bar driven by SetTimerDuration may not release its value at once.
	bar.stop = bar:CreateTexture(nil, "ARTWORK", nil, 1)
	bar.stop:SetAllPoints()
	Skin.Hatch(bar.stop)
	bar.stop:Hide()

	local over = CreateFrame("Frame", nil, row)   -- texts over the bar
	over:SetAllPoints()
	over:SetFrameLevel(bar:GetFrameLevel() + 2)
	bar.time = over:CreateFontString(nil, "OVERLAY")
	bar.time:SetJustifyH("RIGHT")
	bar.time:SetWordWrap(false)
	bar.spell = over:CreateFontString(nil, "OVERLAY")
	bar.spell:SetJustifyH("LEFT")
	bar.spell:SetWordWrap(false)
	for _, fs in ipairs({ bar.time, bar.spell }) do
		fs:SetShadowColor(0, 0, 0, 1)
		fs:SetShadowOffset(UI.WORLD_SHADOW, -UI.WORLD_SHADOW)
	end

	bar.binding = C_DurationUtil.CreateDurationTextBinding()
	bar.binding:SetFontString(bar.time)
	bar.binding:SetFormatter(Tenths())

	bar.over, bar.row = over, row
	plate.castRow, plate.cast, plate.castIcon = row, bar, icon
	row.plate = plate
end

-- The row is made the first time its plate shows a cast: most plates never do. Made late, it is given what a plate
-- built gives its parts: its fonts, its fill and whole pixels.
local function Made(plate)
	if plate.cast then return end
	local P = ns.Plate
	P.PARTS.cast(plate)
	Cast.Arrange(plate)
	P.Fill(plate.cast, P.Part("bar"))
	PixelUtil.SetRoundLayoutToNearestPixelRecursively(plate.castRow, true)
end

-- What a cast row says beyond the spell and its time is made the first time a plate needs it: most plates never do.

local function Words(bar)
	local fs = bar.over:CreateFontString(nil, "OVERLAY")
	fs:SetFontObject(ns.Plate.Font(Size()))
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(UI.WORLD_SHADOW, -UI.WORLD_SHADOW)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

-- You can stop it now: a light over the bar and a bright line round it. Their alpha is the game's answer where
-- "can it be stopped" is kept.
local function Lights(bar)
	if bar.light then return end
	bar.light = bar:CreateTexture(nil, "ARTWORK", nil, 2)
	bar.light:SetAllPoints()
	bar.light:SetColorTexture(1, 1, 1, LIGHT)
	bar.light:SetBlendMode("ADD")
	bar.frame = {}
	for i, at in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 },
		{ "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
		local line = bar:CreateTexture(nil, "OVERLAY")
		line:SetColorTexture(1, 1, 1, 0.9)
		line:SetPoint(at[1])
		line:SetPoint(at[2])
		if at[3] == 1 then line:SetWidth(1) else line:SetHeight(1) end
		bar.frame[i] = line
	end
end

-- How long your stop still needs, before the spell's name (empty, it takes no room).
local Lines, Aimed   -- where the row's words stand (below)
local function Waits(plate)
	local bar = plate.cast
	if bar.wait then return end
	bar.wait = Words(bar)
	bar.wait:SetTextColor(L.COLORS.silver[1], L.COLORS.silver[2], L.COLORS.silver[3])
	Lines(plate)
	bar.waiting = C_DurationUtil.CreateDurationTextBinding()
	bar.waiting:SetFontString(bar.wait)
	bar.waiting:SetFormatter(Tenths())
end

-- Who it is aimed at, past the row's end: one string in white, one in gold over it for when it is you. Which
-- shows is the game's answer, which may be kept: each takes its alpha from it.
local function Aims(plate)
	local bar = plate.cast
	if bar.aim then return Aimed(plate) end
	bar.aim, bar.aimMe = Words(bar), Words(bar)
	bar.aim:SetTextColor(1, 1, 1)
	bar.aimMe:SetTextColor(UI.colors.alert[1], UI.colors.alert[2], UI.colors.alert[3])
	bar.aimed = nil
	Aimed(plate)
end

local function NoAim(bar)
	if not bar.aim then return end
	bar.aim:Hide()
	bar.aimMe:Hide()
end

-- The icon shown or left out (the game's Spell Icon): without it the bar starts where the icon would. In a style's
-- own row the bar lies over the icon and stays as it is.
local function Icon(plate)
	local bar, icon = plate.cast, plate.castIcon
	local shown = ns.Game.Cast("icon")
	if bar.iconShown == shown then return end
	bar.iconShown = shown
	icon:SetShown(shown)
	bar:ClearAllPoints()
	local own = L.CAST_ROW
	if own then
		bar:SetPoint("TOPLEFT", bar.row, "TOPLEFT")
		bar:SetPoint("TOPRIGHT", bar.row, "TOPRIGHT")
		bar:SetHeight(own.bar)
		return
	end
	if shown then
		bar:SetPoint("TOPLEFT", icon, "TOPRIGHT", L.INSET, 0)
	else
		bar:SetPoint("TOPLEFT", bar.row, "TOPLEFT", L.INSET, -2)
	end
	bar:SetPoint("BOTTOMRIGHT", bar.row, "BOTTOMRIGHT", -L.INSET, 2)
end

-- Who it is aimed at stands past the row's end. In a style's own row it stands after the spell's name and ends inside
-- the bar's right end, before the time while that shows.
function Aimed(plate)
	local bar, own = plate.cast, L.CAST_ROW
	if not bar.aim then return end
	local key = own and (bar.timed and 2 or 1) or 0
	if bar.aimed == key then return end
	bar.aimed = key
	for i = 1, 2 do
		local fs = i == 1 and bar.aim or bar.aimMe
		fs:ClearAllPoints()
		if own then
			fs:SetPoint("LEFT", bar.spell, "RIGHT", own.aim[1], 0)
			if bar.timed then
				fs:SetPoint("RIGHT", bar.time, "LEFT", -own.aim[1], 0)
			else
				fs:SetPoint("RIGHT", bar.time, "RIGHT", 0, 0)
			end
			fs:SetJustifyH("RIGHT")
		else
			fs:SetPoint("LEFT", bar.row, "RIGHT", AIM_GAP, 1)
			fs:SetJustifyH("LEFT")
		end
	end
end

-- Where the row's words stand: the time at the bar's right end, the spell's name from its left end to the time, the
-- wait for your stop before the name. In a style's own row they stand under the bar, beside the icon.
function Lines(plate)
	local bar, own = plate.cast, L.CAST_ROW
	local time, spell, wait = bar.time, bar.spell, bar.wait
	time:ClearAllPoints()
	spell:ClearAllPoints()
	if wait then wait:ClearAllPoints() end
	local first = wait or spell
	if own then
		time:SetPoint("RIGHT", bar.row, "BOTTOMRIGHT", -own.aim[2], own.icon / 2)
		first:SetPoint("LEFT", plate.castIcon, "RIGHT", own.words, 0)
	else
		time:SetPoint("RIGHT", bar, "RIGHT", -L.TEXT_INSET + 1, 0)
		first:SetPoint("LEFT", bar, "LEFT", L.TEXT_INSET - 1, 0)
		spell:SetPoint("RIGHT", time, "LEFT", -2, 0)   -- a long name gives way to the time
	end
	if wait then spell:SetPoint("LEFT", wait, "RIGHT", 1, 0) end
	bar.aimed = nil
	Aimed(plate)
end

-- A piece of a style's art: the one drawn twice as fine where the plate is drawn that large.
local function Piece(bar, def)
	return (bar.dense and def.dense and Theme.StyleArt("plates", def.dense)) or Theme.StyleArt("plates", def.atlas)
end
local function Wear(texture, art)
	texture:SetTexture(art[1])
	texture:SetTexCoord(art[2], art[3], art[4], art[5])
end

-- A style's own row, in its own art. A status bar takes no rect of a file, so the bar's own fill is unseen and only
-- carries the value: a frame clipped to that fill holds the art, laid over the whole bar.
local function Own(plate)
	local bar, def = plate.cast, L.CAST_ROW
	local art = bar.art
	if not art then
		art = {}
		bar.art = art
		art.ground = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
		art.clip = CreateFrame("Frame", nil, bar)
		art.clip:SetFrameLevel(bar:GetFrameLevel())
		art.clip:SetClipsChildren(true)
		art.cast = art.clip:CreateTexture(nil, "ARTWORK")
		art.cast:SetAllPoints(bar)
		art.locked = art.clip:CreateTexture(nil, "ARTWORK", nil, 1)
		art.locked:SetAllPoints(bar)
		art.locked:SetAlpha(0)
		art.stopped = bar:CreateTexture(nil, "ARTWORK", nil, 1)
		art.stopped:SetAllPoints()
		art.stopped:Hide()
		art.spark = bar:CreateTexture(nil, "OVERLAY")
		art.spark:SetBlendMode("ADD")
		-- (On the words' frame: the shield stays with the icon left out.)
		art.badge = bar.over:CreateTexture(nil, "ARTWORK")
		art.badge:SetPoint("RIGHT", plate.castIcon, "RIGHT")
		art.badge:SetAlpha(0)
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(plate.castRow, true)
	end
	art.ground:ClearAllPoints()
	art.ground:SetPoint("TOPLEFT", def.ground.inset, 0)
	art.ground:SetPoint("BOTTOMRIGHT", -def.ground.inset, 0)
	Wear(art.ground, Piece(bar, def.ground.art))
	Wear(art.locked, Piece(bar, def.fills.locked))
	Wear(art.stopped, Piece(bar, def.fills.stopped))
	Wear(art.spark, Piece(bar, def.spark.art))
	art.spark:SetSize(def.spark.wide, def.bar + def.spark.over)
	Wear(art.badge, Piece(bar, def.badge))
	art.badge:SetSize(def.shield[1], def.shield[2])
	art.ground:Show()
	art.clip:Show()
	bar.trough:SetAlpha(0)
	bar.owned = true
	bar.clipOn, bar.castWorn = nil, nil
end

-- The row as the family draws it again.
local function Disown(plate)
	local bar = plate.cast
	if not bar.owned then return end
	bar.owned = false
	local art = bar.art
	art.ground:Hide()
	art.clip:Hide()
	art.stopped:Hide()
	art.spark:Hide()
	art.badge:SetAlpha(0)
	plate.castIcon.art:SetAlpha(1)
	bar.trough:SetAlpha(1)
	bar:GetStatusBarTexture():SetAlpha(1)
end

-- A style's own row hangs under the health bar, and under the combo points while those are up.
function Cast.Place(plate)
	local own, row = L.CAST_ROW, plate.castRow
	if not (own and row) then return end
	local drop = plate.combo.up == true and (L.INSET - 1 + L.COMBO.row + L.KEEL.foot) or 0
	if plate.cast.dropped == drop then return end
	plate.cast.dropped = drop
	row:SetPoint("TOPLEFT", plate.health, "BOTTOMLEFT", 0, -own.gap - drop)
	row:SetPoint("TOPRIGHT", plate.health, "BOTTOMRIGHT", 0, -own.gap - drop)
end

-- Lays the row: the keel's bottom row (the icon, then the bar, each 2 in at the top and bottom), or a nameplate
-- style's own (L.CAST_ROW): the bar under the health bar, the icon under its left end, the words beside the icon.
local function Lay(plate)
	local bar, icon, row = plate.cast, plate.castIcon, plate.castRow
	local own = L.CAST_ROW or false
	local per = plate:Pixel()
	local dense = own and per ~= nil and math.floor(per + 0.5) > 1
	if bar.laid == own and bar.dense == dense then return end
	bar.laid, bar.dense = own, dense
	bar.iconShown, bar.dropped = nil, nil
	row:ClearAllPoints()
	icon:ClearAllPoints()
	icon.art:ClearAllPoints()
	if own then
		row:SetHeight(own.bar + own.icon)
		Cast.Place(plate)
		icon:SetSize(own.icon, own.icon)
		icon:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -own.bar)
		icon.line:Hide()
		icon.art:SetAllPoints()
		icon.art:SetTexCoord(0, 1, 0, 1)
		Own(plate)
	else
		row:SetPoint("BOTTOMLEFT", plate.keel, "BOTTOMLEFT", 0, L.KEEL.foot)
		row:SetPoint("BOTTOMRIGHT", plate.keel, "BOTTOMRIGHT", 0, L.KEEL.foot)
		row:SetHeight(L.CAST)
		icon:SetSize(L.CAST_ICON, L.CAST_ICON)
		icon:SetPoint("TOPLEFT", L.INSET, -2)
		icon.line:Show()
		icon.art:SetPoint("TOPLEFT", 1, -1)
		icon.art:SetPoint("BOTTOMRIGHT", -1, 1)
		icon.art:SetTexCoord(unpack(UI.ICON_TRIM))   -- inside the icon's own border
		Disown(plate)
	end
	Icon(plate)
	Lines(plate)
end

function Cast.Arrange(plate)
	local bar = plate.cast
	if not bar then return end
	Lay(plate)
	Icon(plate)
	local font = ns.Plate.Font(Size())
	bar.time:SetFontObject(font)
	bar.spell:SetFontObject(font)
	if bar.wait then bar.wait:SetFontObject(font) end
	if bar.aim then
		bar.aim:SetFontObject(font)
		bar.aimMe:SetFontObject(font)
	end
end

-- Fade in while the keel grows; plate.castGrow is the eased share of the row's height.
local Rise = Shy.Clocked("plates: a cast row opens", function(row, elapsed)
	local plate = row.plate
	row.risen = row.risen + elapsed
	local k = math.min(1, row.risen / REVEAL)
	row:SetAlpha(k)
	plate.castGrow = 1 - (1 - k) * (1 - k)
	if k >= 1 then
		plate.castGrow = nil
		row:SetScript("OnUpdate", nil)
	end
	plate:Stack()
end)
local function Reveal(plate)
	local row = plate.castRow
	row.risen = 0
	row:SetAlpha(0)
	plate.castGrow = 0
	plate:Stack()
	row:SetScript("OnUpdate", Rise)
end

-- A cast whose length the game keeps: the bar is told the time each frame.
local Run = Shy.Clocked("plates: a cast bar runs", function(bar) bar:SetValue(GetTime() * 1000) end)

local function Show(plate, casting)
	local row, bar = plate.castRow, plate.cast
	local was = plate.casting
	plate.casting = casting
	if casting then plate.castStopped = nil end
	bar.fill:SetAlpha(bar.owned and 0 or 1)
	bar.stop:Hide()
	if casting ~= was then
		showing = showing + (casting and 1 or -1)
		Watch()
		plate:Fade()   -- (a plate that casts isn't dimmed beside your target)
	end
	if casting then
		if not was then
			row:Show()
			-- No reveal on a plate that was just attached.
			if plate.fresh then
				row:SetAlpha(1)
				plate.castGrow = nil
				plate:Stack()
			else
				Reveal(plate)
			end
		end
	else
		row:SetScript("OnUpdate", nil)
		bar:SetScript("OnUpdate", nil)
		row:Hide()
		plate.castGrow = nil
		plate:Stack()
	end
end

-- The lights of a bar you can stop now, and the wait before its name, put out.
local function Unlit(bar)
	if not bar.light then return end
	bar.light:SetAlpha(0)
	for _, line in ipairs(bar.frame) do line:SetAlpha(0) end
end

local function NoWait(bar)
	if not bar.wait then return end
	bar.waiting:SetEnabled(false)
	bar.wait:SetText("")
end

local function Plain(bar)
	Unlit(bar)
	NoWait(bar)
end

-- A plate with no cast is stopped once: every plate let go of, and every end of a cast, asks again.
function Cast.Stop(plate)
	plate.castHold = nil
	if plate.castStopped then return end
	if not plate.cast then
		plate.castStopped = true
		return
	end
	plate.cast.binding:SetEnabled(false)
	Plain(plate.cast)
	NoAim(plate.cast)
	plate.castLocked = nil
	Show(plate, false)
	plate.castStopped = true
end

-- What you can do about it: "now", "wait" (and which of yours to wait for), or nil for the plain bar. A sample
-- says its own.
local function Stand(plate)
	local sample = plate.sample
	if sample then return sample.cast and sample.cast.stand, nil end
	if not ns.T.db.stops then return nil end
	return Shy.Stops.State()
end

-- `locked` (not interruptible) may be secret: the game then picks the color, the shield's alpha and the lights'.
local function Dress(plate, locked, channel)
	local bar, shield = plate.cast, plate.castIcon.shield
	plate.castLocked, plate.castChannel = locked, channel
	local stand, id = Stand(plate)
	local r, g, b
	if channel then r, g, b = B.Ramp(0.8) else r, g, b = Theme.Accent() end
	if stand == "wait" then r, g, b = r * WAIT, g * WAIT, b * WAIT end
	local open = not Secret(locked) and not locked
	if bar.owned then
		-- A style's own art says it: the cast's or the channel's fill, another on one nobody can stop, and the shield
		-- in the icon's place then. The fill the bar carries its value on is never seen.
		local art, def, icon = bar.art, L.CAST_ROW, plate.castIcon.art
		local fill = bar:GetStatusBarTexture()
		if fill ~= bar.clipOn then
			bar.clipOn = fill
			art.clip:ClearAllPoints()
			art.clip:SetAllPoints(fill)
			art.spark:ClearAllPoints()
			art.spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
		end
		fill:SetAlpha(0)
		local worn = channel and def.fills.channel or def.fills.cast
		if worn ~= bar.castWorn then
			bar.castWorn = worn
			Wear(art.cast, Piece(bar, worn))
		end
		local dim = stand == "wait" and WAIT or 1
		art.cast:SetVertexColor(dim, dim, dim)
		art.stopped:Hide()
		art.clip:Show()
		art.spark:Show()
		shield:SetAlpha(0)
		if open then
			art.cast:SetAlpha(1)
			art.locked:SetAlpha(0)
			art.badge:SetAlpha(0)
			icon:SetAlpha(1)
		else
			art.cast:SetAlphaFromBoolean(locked, 0, 1)
			art.locked:SetAlphaFromBoolean(locked, 1, 0)
			art.badge:SetAlphaFromBoolean(locked, 1, 0)
			icon:SetAlphaFromBoolean(locked, 0, 1)
		end
	elseif open then
		bar:SetStatusBarColor(r, g, b)
		shield:SetAlpha(0)
	else
		local idle, Pick = Skin.colors.idle, C_CurveUtil.EvaluateColorValueFromBoolean
		bar:SetStatusBarColor(Pick(locked, idle[1], r), Pick(locked, idle[2], g), Pick(locked, idle[3], b))
		shield:SetAlphaFromBoolean(locked, 1, 0)
	end
	if stand == "now" then
		Lights(bar)
		if open then
			bar.light:SetAlpha(1)
			for _, line in ipairs(bar.frame) do line:SetAlpha(1) end
		else
			bar.light:SetAlphaFromBoolean(locked, 0, 1)
			for _, line in ipairs(bar.frame) do line:SetAlphaFromBoolean(locked, 0, 1) end
		end
	else
		Unlit(bar)
	end
	-- The wait is written by the game from your stop's own cooldown, which may be kept: nothing here reads it.
	if stand == "wait" then
		Waits(plate)
		if plate.sample then
			bar.waiting:SetEnabled(false)
			bar.wait:SetText(plate.sample.cast.wait or "")
		else
			local left = id and Shy.Stops.Left(id) or nil
			if left ~= nil then bar.waiting:SetDuration(left) end
			bar.waiting:SetEnabled(left ~= nil)
			if left == nil then bar.wait:SetText("") end
		end
		if open then bar.wait:SetAlpha(1) else bar.wait:SetAlphaFromBoolean(locked, 0, 1) end
	else
		NoWait(bar)
	end
end

-- Who it is aimed at. The name may be kept, and whether it is you: the name goes to both strings, and each takes
-- its alpha from the game's answer.
local function Aim(plate, unit)
	local bar = plate.cast
	local shown = ns.T.db.castTarget and UnitShouldDisplaySpellTargetName(unit)
	if Secret(shown) or not shown then return NoAim(bar) end
	local who = UnitSpellTargetName(unit)
	if not Secret(who) and (who == nil or who == "") then return NoAim(bar) end
	-- (The game's Flash When Targeted By Enemy off: no gold for you.)
	local me = false
	if ns.Game.Cast("you") then me = PlayerIsSpellTarget(unit) end
	Aims(plate)
	bar.aim:SetText(who)
	bar.aimMe:SetText(who)
	bar.aim:Show()
	bar.aimMe:Show()
	bar.aim:SetAlphaFromBoolean(me, 0, 1)
	bar.aimMe:SetAlphaFromBoolean(me, 1, 0)
end

-- A sample's cast (Test.lua): the row as a real one stands, held at a share of its length.
local function Sample(plate)
	local cast = plate.sample.cast
	if not cast or not ns.T.db.casts or plate.mode ~= "full" then
		Cast.Stop(plate)
		return
	end
	Made(plate)
	local bar = plate.cast
	plate.castHold = nil
	bar:SetScript("OnUpdate", nil)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(cast.at or 0.6)
	Icon(plate)
	bar.spell:SetText(cast.name)
	bar.spell:SetTextColor(1, 1, 1)
	bar.spell:SetShown(ns.Game.Cast("name"))
	plate.castIcon.art:SetTexture(cast.icon)
	Dress(plate, cast.locked == true, false)
	Show(plate, true)
	bar.binding:SetEnabled(false)
	bar.timed = Cast.Time() == true
	bar.time:SetShown(bar.timed)
	bar.time:SetText(cast.left or "")
	local aimed = ns.T.db.castTarget and cast.aim ~= nil
	if not aimed then NoAim(bar) end
	if aimed then
		local me = cast.me == true and ns.Game.Cast("you")
		Aims(plate)
		bar.aim:SetShown(not me)
		bar.aimMe:SetShown(me)
		bar.aim:SetText(cast.aim)
		bar.aimMe:SetText(cast.aim)
		bar.aim:SetAlpha(1)
		bar.aimMe:SetAlpha(1)
	end
end

function Cast.Read(plate)
	local unit = plate.unit
	if not unit then return end
	if plate.sample then return Sample(plate) end
	if not ns.T.db.casts or plate.mode ~= "full" then
		Cast.Stop(plate)
		return
	end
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
	if not (Secret(name) or name ~= nil) or (not Secret(duration) and duration == nil) then
		Cast.Stop(plate)
		return
	end

	Made(plate)
	local bar = plate.cast
	plate.castHold = nil
	Icon(plate)
	local timed = not Secret(duration)
	if timed then
		bar:SetScript("OnUpdate", nil)
		bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate,
			channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
	else
		-- A secret duration can't drive the timer, but secret start and end times can be passed to the bar.
		bar:SetMinMaxValues(from, to)
		bar:SetScript("OnUpdate", Run)
	end
	bar.spell:SetText(text)
	bar.spell:SetTextColor(1, 1, 1)
	bar.spell:SetShown(ns.Game.Cast("name"))
	plate.castIcon.art:SetTexture(texture)
	Dress(plate, locked, channel)
	bar.timed = timed and Cast.Time() == true
	Aim(plate, unit)
	Show(plate, true)
	bar.time:SetShown(bar.timed)
	if timed then bar.binding:SetDuration(duration) end
	bar.binding:SetEnabled(bar.timed)
end

function Cast.Interrupted(plate, by)
	if not plate.casting then return end
	local bar, bad = plate.cast, UI.colors.bad
	bar.binding:SetEnabled(false)
	bar.time:SetText("")
	bar:SetScript("OnUpdate", nil)
	bar.fill:SetAlpha(0)
	if bar.owned then
		-- (A style's own art for a cast that was stopped, over the whole bar.)
		local art = bar.art
		art.clip:Hide()
		art.spark:Hide()
		art.badge:SetAlpha(0)
		art.stopped:Show()
		plate.castIcon.art:SetAlpha(1)
	else
		bar.stop:SetVertexColor(bad[1], bad[2], bad[3])
		bar.stop:Show()
	end
	plate.castIcon.shield:SetAlpha(0)
	Plain(bar)
	NoAim(bar)
	bar.spell:Show()   -- ("Interrupted" shows whether the spell's name does or not)
	local who = nil
	if not Secret(by) and by ~= nil then who = UnitNameFromGUID(by) end
	if Secret(who) then
		bar.spell:SetFormattedText(SPELL_INTERRUPTED_BY, who)
	elseif who and who ~= "" and who ~= UNKNOWNOBJECT then
		bar.spell:SetText(SPELL_INTERRUPTED_BY:format(who))
	else
		bar.spell:SetText(INTERRUPTED)
	end
	local hold = GetTime() + HOLD
	plate.castHold = hold
	C_Timer.After(HOLD, function()
		if plate.castHold == hold then Cast.Read(plate) end   -- unless something happened since
	end)
end

function Cast.OnEvent(plate, event, by)
	-- CHANNEL_STOP carries the interrupter's GUID (possibly secret) only when the channel was interrupted.
	if event == "UNIT_SPELLCAST_INTERRUPTED" or (event == "UNIT_SPELLCAST_CHANNEL_STOP" and (Secret(by) or by ~= nil)) then
		Cast.Interrupted(plate, by)
	elseif ENDS[event] and plate.castHold and GetTime() < plate.castHold then
		return
	else
		Cast.Read(plate)
	end
end

function Cast.Attach(plate)
	Cast.Read(plate)
end

function Cast.Detach(plate)
	Cast.Stop(plate)
end

-- Called on a theme or settings change.
function Cast.Paint(plate)
	Watch()
	if plate.unit then Cast.Read(plate) end
end

-- Your stop came off cooldown, or went on it: every bar that shows a cast is dressed again, by what was last
-- said of it. Nothing is read from the game again.
Shy:On("SHY_STOPS", Shy.Clocked("plates: your stop, on the cast bars", function()
	for plate in pairs(ns.Plate.all) do
		if plate.casting and not plate.sample and not plate.castHold then
			Dress(plate, plate.castLocked, plate.castChannel)
		end
	end
end))
