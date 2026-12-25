-- The cast row on a nameplate: icon, bar, spell name, time left and the cast's target.
--
-- By default it's the bottom row of the "keel", the tray under the health bar (see Plate.lua). A nameplate style can
-- define a different row under the health bar instead (L.CAST_ROW, described in Layout.lua). The code calls that `own`.
--
-- Cast times and "not interruptible" can be secret. A duration object drives the bar, a text binding writes the
-- seconds, and secret booleans go straight to setters like SetAlphaFromBoolean.
--
-- The bar shows whether you can interrupt the cast (Shy.Stops):
--   ready           the fill and outline of UI.CastStop. A style's row keeps its fill and gets an outline or a glow
--   on cooldown     your accent, dimmed, with your cooldown before the spell name
--   uninterruptible a stone bar with a shield where the icon is (UI.CastGuard). A style's row has different art
-- It stays plain if your class has no interrupt or the setting is off. A tag under the keel names the cast's target in
-- its class color, or a gold one says "You". The game's Cast Bar Information setting also hides parts (Game.Cast): the
-- name, the icon and the gold.

local ADDON, ns = ...
local L = ns.Layout
local B, UI, Theme, Skin = Shy.Brand, Shy.UI, Shy.Theme, Shy.Skin
local Secret = ns.Secret

local Cast = {}
ns.Cast = Cast

local HOLD = 0.8                 -- how long "Interrupted" shows, in seconds
local REVEAL = UI.MOTION.quick   -- fade-in time
local WAIT = 0.5                 -- brightness of the bar while your interrupt is on cooldown
local LIGHT = 0.16               -- alpha of the light on a bar you can interrupt

-- Plate.lua listens for these and passes them to Cast.OnEvent.
local EVENTS = {
	"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
	"UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
	"UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}
Cast.EVENTS = EVENTS
-- Ignored while "Interrupted" is showing.
local ENDS = { UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_CHANNEL_STOP = true }

-- How many plates show a cast. Your interrupt's cooldown is watched only while at least one does.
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

-- Whether to show the seconds left. "look" means you haven't set it, so the nameplate style decides.
function Cast.Time()
	local on = ns.T.db.castTime
	if on == "look" then return L.CAST_TIME end
	return on
end

-- The same for one plate. The spell's name can be secret, so its width can't be compared with the room there is: a plate
-- narrower than L.CAST_TIME_FROM leaves the seconds out. A style's cast row has room for both.
local function Timed(plate)
	return Cast.Time() == true and (L.CAST_ROW ~= nil or plate.width >= L.CAST_TIME_FROM)
end

-- Font size of the row's text.
local function Size()
	return L.CAST_ROW and L.CAST_ROW.text or L.TEXT - 1
end

-- Creates the row's parts. Lay positions them.
function Cast.Build(plate)
	local row = CreateFrame("Frame", nil, plate.keel)
	row:Hide()

	local icon = CreateFrame("Frame", nil, row)
	icon.line = icon:CreateTexture(nil, "BACKGROUND")
	icon.line:SetAllPoints()
	Theme.Paint(icon.line, UI.colors.pressed, 1)
	icon.art = icon:CreateTexture(nil, "ARTWORK")

	local bar = ns.Plate.Bar(row)
	-- The fill for "Interrupted". A bar driven by SetTimerDuration may keep its value for a moment, so it can't be
	-- reused for this.
	bar.stop = bar:CreateTexture(nil, "ARTWORK", nil, 1)
	bar.stop:SetAllPoints()
	Skin.Hatch(bar.stop)
	bar.stop:Hide()

	local over = CreateFrame("Frame", nil, row)   -- holds the text, above the bar
	over:SetAllPoints()
	over:SetFrameLevel(bar:GetFrameLevel() + 3)   -- see Cast.Levels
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

-- Creates the row on the plate's first cast. Most plates never show one, so P.Create leaves it out.
local function Made(plate)
	if plate.cast then return end
	local P = ns.Plate
	P.PARTS.cast(plate)
	Cast.Arrange(plate)
	P.Fill(plate.cast, P.Part("bar"))
	PixelUtil.SetRoundLayoutToNearestPixelRecursively(plate.castRow, true)
end

-- The rarer parts below (outline, cooldown, target name) are also created on first use.

local function Words(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFontObject(ns.Plate.Font(Size()))
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(UI.WORLD_SHADOW, -UI.WORLD_SHADOW)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

-- The outline's four lines: the two corners each runs between, then 1, 0 for a vertical one.
local SIDES = { { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 },
	{ "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }
-- Places the outline on the bar's edge, or inside the style's border (border.clear is how far it covers the bar).
local function LayLights(bar)
	if not bar.light then return end
	local border = bar.owned ~= false and L.CAST_ROW and L.CAST_ROW.border
	local clear, unit = border and border.clear, bar.unit or 1
	local key = clear and unit or 0
	if bar.frame.at == key then return end
	bar.frame.at = key
	for i, at in ipairs(SIDES) do
		local line = bar.frame[i]
		for n = 1, 2 do
			local point, x, y = at[n], 0, 0
			if clear then
				x = (point:find("LEFT", 1, true) and clear[1] or -clear[3]) * unit
				y = (point:find("TOP", 1, true) and -clear[2] or clear[4]) * unit
			end
			line:SetPoint(point, x, y)
		end
	end
end

-- Creates the light and outline for a cast you can interrupt.
local function Lights(bar)
	if bar.light then return end
	bar.light = bar:CreateTexture(nil, "ARTWORK", nil, 2)
	bar.light:SetAllPoints()
	bar.light:SetColorTexture(1, 1, 1, LIGHT)
	bar.light:SetBlendMode("ADD")
	bar.halo = bar:CreateTexture(nil, "OVERLAY", nil, 1)
	bar.frame = {}
	for i, at in ipairs(SIDES) do
		local line = bar:CreateTexture(nil, "OVERLAY")
		line:SetColorTexture(1, 1, 1, 0.9)
		if at[3] == 1 then line:SetWidth(1) else line:SetHeight(1) end
		bar.frame[i] = line
	end
	LayLights(bar)
end

-- Shows that you can interrupt on a style's row, with an outline (row.light) or a glow around the bar (row.glow). `alpha`
-- is 1 or 0. If you pass `locked` (can be secret), it's hidden while that is true.
local function Ready(bar, alpha, locked)
	if not bar.light then return end
	local row = bar.owned and L.CAST_ROW or nil
	local glow = row and row.glow
	local function Set(texture, on)
		if on and locked ~= nil then texture:SetAlphaFromBoolean(locked, 0, 1) else texture:SetAlpha(on and 1 or 0) end
	end
	local lit = alpha > 0
	-- The halo needs hiding only once it has been drawn.
	if glow or bar.haloOf then Set(bar.halo, lit and glow ~= nil) end
	Set(bar.light, lit and not glow)
	for _, line in ipairs(bar.frame) do Set(line, lit and not glow) end
	if not lit then return end
	if glow then
		if bar.haloOf ~= glow then
			bar.haloOf = glow
			local at = glow.at
			bar.halo:ClearAllPoints()
			bar.halo:SetPoint("TOPLEFT", at[1], at[2])
			bar.halo:SetPoint("BOTTOMRIGHT", at[3], at[4])
		end
		local art = (bar.dense and glow.dense and Theme.StyleArt("plates", glow.dense)) or Theme.StyleArt("plates", glow.atlas)
		bar.halo:SetTexture(art[1])
		bar.halo:SetTexCoord(art[2], art[3], art[4], art[5])
		return
	end
	local ink = row.light
	if bar.inked == ink then return end
	bar.inked = ink
	for _, line in ipairs(bar.frame) do line:SetVertexColor(ink[1], ink[2], ink[3]) end
end

-- Puts the gloss and metal rim (UI.CastCoat) on the keel's row. `now` makes them brighter, for a cast you can
-- interrupt. They're hidden while `locked` is true (can be secret), because the stone bar is over them.
local function Coat(plate, now, locked)
	local bar = plate.cast
	local coat = bar.coat
	if bar.owned then
		if coat then coat:Hide() end
		return
	end
	if not coat then
		coat = UI.CastCoat(bar)
		bar.coat = coat
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(coat, true)
	end
	if not coat:IsShown() then coat:Show() end
	coat:Lay(bar.high / UI.GUARD.TALL, bar.iconShown and plate.castIcon, plate:Pixel())
	coat:Paint(now and UI.CastStop().line or nil)
	if Secret(locked) then coat:SetAlphaFromBoolean(locked, 0, 1) else coat:SetAlpha(locked and 0 or 1) end
end

local Lines, Aimed

-- Sets the text colors that never change. SetFontObject resets them, so call this after it.
local function Inks(bar)
	local silver, gold = L.COLORS.silver, L.CAST_ROW and UI.colors.alert or L.AIM.you
	if bar.wait then bar.wait:SetTextColor(silver[1], silver[2], silver[3]) end
	if bar.aimMe then bar.aimMe.text:SetTextColor(gold[1], gold[2], gold[3]) end
end

-- Creates the text for your interrupt's cooldown. It takes no room while empty.
local function Waits(plate)
	local bar = plate.cast
	if bar.wait then return end
	bar.wait = Words(bar.over)
	Inks(bar)
	Lines(plate)
	bar.waiting = C_DurationUtil.CreateDurationTextBinding()
	bar.waiting:SetFontString(bar.wait)
	bar.waiting:SetFormatter(Tenths())
end

-- Creates a tag for the cast's target. In the keel's row Plated adds a small plate around the name. `mine` is true for
-- the tag that says it's you.
local function Tag(bar, mine)
	local tag = CreateFrame("Frame", nil, bar.over)
	tag:SetAllPoints(bar.row)
	tag:Hide()
	tag.text, tag.mine = Words(tag), mine
	PixelUtil.SetRoundLayoutToNearestPixelRecursively(tag, true)
	return tag
end

-- Shows a tag's plate, `tall` high, or hides it with tall = nil. The art is anchored to the text's ends, so it fits any
-- name without measuring one (names can be secret). rise: how far the text is above the plate's middle.
local function Plated(tag, tall, rise)
	local A, back, rim = L.AIM, tag.back, tag.rim
	if tall and not back then
		back = tag:CreateTexture(nil, "BACKGROUND")
		UI.Mipped(back, Shy.MEDIA .. "CastBar", "CLAMP", "CLAMP")
		-- "You" is short, so it uses only a part of the stone texture.
		if tag.mine then back:SetTexCoord(A.cut[1], A.cut[2], 0, 1) end
		rim = UI.CastSlices(tag, "CastRim", UI.GUARD.ENDS, "BORDER", 1)
		tag.back, tag.rim = back, rim
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(tag, true)
	end
	if not back then return end
	back:SetShown(tall ~= nil)
	for _, piece in ipairs(rim) do piece:SetShown(tall ~= nil) end
	if not tall then return end
	back:SetHeight(tall)
	back:SetPoint("LEFT", tag.text, "LEFT", -A.pad, -rise)
	back:SetPoint("RIGHT", tag.text, "RIGHT", A.pad, -rise)
	UI.CastRimRound(rim, back, tall / UI.GUARD.TALL)
end

-- Colors a tag's plate, again only after a theme change. The one for you is gold in every theme.
local function TagInk(tag)
	local c, stamp = UI.CastColors()
	if not tag.back or tag.stamp == stamp then return end
	tag.stamp = stamp
	local A = L.AIM
	local ground, k, metal = c.stone, A.ground, c.rim
	if tag.mine then ground, k, metal = A.gold, 1, A.metal end
	tag.back:SetVertexColor(ground[1] * k, ground[2] * k, ground[3] * k)
	for _, piece in ipairs(tag.rim) do piece:SetVertexColor(metal[1], metal[2], metal[3]) end
end

-- Creates two tags for the cast's target: one with its name, and a gold one that says it's you. Whether it's you can be
-- secret, so the alpha of each decides which one shows.
local function Aims(plate)
	local bar = plate.cast
	if bar.aim then return Aimed(plate) end
	bar.aim, bar.aimMe = Tag(bar), Tag(bar, true)
	bar.aimMe.text:SetText(YOU)
	bar.aimed = nil
	Inks(bar)
	Aimed(plate)
end

local function NoAim(bar)
	if not bar.aim then return end
	bar.aim:Hide()
	bar.aimMe:Hide()
end

-- Shows or hides the icon. Without it the bar starts where the icon was, except in a style's row, where the icon
-- takes no room from the bar.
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
		bar:SetHeight(bar.tall or own.bar)
		return
	end
	local inset = bar.inset
	bar:SetPoint("TOPLEFT", bar.row, "TOPLEFT", shown and 2 * inset + bar.high or inset, -inset)
	bar:SetPoint("BOTTOMRIGHT", bar.row, "BOTTOMRIGHT", -inset, inset)
end

-- For a style's row with text on the bar (`inside`): ends the spell name at the time, or at the bar's end without it.
local function Reach(plate)
	local bar, own = plate.cast, L.CAST_ROW
	if not (own and own.inside) then return end
	local key = bar.timed and 2 or 1
	if bar.reached == key then return end
	bar.reached = key
	if bar.timed then
		bar.spell:SetPoint("RIGHT", bar.time, "LEFT", -own.words, 0)
	else
		bar.spell:SetPoint("RIGHT", bar, "RIGHT", -own.words, 0)
	end
end

-- Places the target's tag: under the middle of the keel by default. A style's row has the name alone, after the spell's
-- name, or centered under the bar's border when that row has its text on the bar.
function Aimed(plate)
	local bar, own = plate.cast, L.CAST_ROW
	if not bar.aim then return end
	local key = own and (own.inside and 3 or bar.timed and 2 or 1) or 0
	if bar.aimed == key then return end
	bar.aimed = key
	local A, per = L.AIM, plate:Pixel()
	local tall = L.Px(A.tall, per)
	local rise = own and 0 or ns.Plate.Rise(Size(), tall, per)
	for i = 1, 2 do
		local tag = i == 1 and bar.aim or bar.aimMe
		local fs = tag.text
		fs:ClearAllPoints()
		Plated(tag, not own and tall or nil, rise)
		if own and own.inside then
			fs:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", own.aim[2], -own.aim[1])
			fs:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", -own.aim[2], -own.aim[1])
			fs:SetJustifyH("CENTER")
		elseif own then
			fs:SetPoint("LEFT", bar.spell, "RIGHT", own.aim[1], 0)
			if bar.timed then
				fs:SetPoint("RIGHT", bar.time, "LEFT", -own.aim[1], 0)
			else
				fs:SetPoint("RIGHT", bar.time, "RIGHT", 0, 0)
			end
			fs:SetJustifyH("RIGHT")
		else
			fs:SetPoint("CENTER", bar.row, "BOTTOM", 0, rise - L.Px(A.drop, per) - tall / 2)
			fs:SetJustifyH("CENTER")
		end
	end
end

-- Places the text: your interrupt's cooldown, the spell name, then the time on the right. All on the bar, or beside
-- the icon under it in a style's row without `inside`.
function Lines(plate)
	local bar, own = plate.cast, L.CAST_ROW
	local time, spell, wait = bar.time, bar.spell, bar.wait
	time:ClearAllPoints()
	spell:ClearAllPoints()
	if wait then wait:ClearAllPoints() end
	local first = wait or spell
	local middle = own and own.inside ~= nil
	if middle ~= (bar.middle or false) then
		bar.middle = middle
		spell:SetJustifyH(middle and "CENTER" or "LEFT")
	end
	local per = plate:Pixel()
	local rise = ns.Plate.Rise(Size(), not own and bar.high or middle and (bar.tall or own.bar) or own.icon, per)
	if middle then
		time:SetPoint("RIGHT", bar, "RIGHT", -own.words, rise)
		first:SetPoint("LEFT", bar, "LEFT", own.words, rise)
		bar.reached = nil
		Reach(plate)
	elseif own then
		time:SetPoint("RIGHT", bar.row, "BOTTOMRIGHT", -own.aim[2], own.icon / 2 + rise)
		first:SetPoint("LEFT", plate.castIcon, "RIGHT", own.words, rise)
	else
		time:SetPoint("RIGHT", bar, "RIGHT", -L.TEXT_INSET + 1, rise)
		first:SetPoint("LEFT", bar, "LEFT", L.TEXT_INSET - 1, rise)
		spell:SetPoint("RIGHT", time, "LEFT", -2, 0)   -- cuts a long name short
	end
	if wait then spell:SetPoint("LEFT", wait, "RIGHT", 3, 0) end
	bar.aimed = nil
	Aimed(plate)
end

-- Returns a piece of the style's art, in double resolution if the plate is drawn that large and there is one.
local function Piece(bar, def)
	return (bar.dense and def.dense and Theme.StyleArt("plates", def.dense)) or Theme.StyleArt("plates", def.atlas)
end

-- art[8] is an optional tint.
local function Wear(texture, art)
	texture:SetTexture(art[1])
	texture:SetTexCoord(art[2], art[3], art[4], art[5])
	local tint = art[8] or nil
	if tint ~= texture.tint then
		texture.tint = tint
		if tint then texture:SetVertexColor(tint[1], tint[2], tint[3]) else texture:SetVertexColor(1, 1, 1) end
	end
end

-- Places the shield for an uninterruptible cast: over the icon, or by offsets from the bar's corners (shield.at).
local function Badge(bar, own, icon)
	local badge, at = bar.art.badge, own.shield.at
	badge:ClearAllPoints()
	if at then
		local unit = bar.unit or 1
		badge:SetPoint("TOPLEFT", bar, "TOPLEFT", at[1] * unit, at[2] * unit)
		badge:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", at[3] * unit, at[4] * unit)
	else
		badge:SetPoint("RIGHT", icon, "RIGHT")
		badge:SetSize(own.shield[1], own.shield[2])
	end
end

-- Gives a status bar one of the style's fills: { fill = atlas or file, tint }. `dim` darkens it.
local function Fill(bar, def, dim)
	if bar.wears ~= def then
		bar.wears = def
		bar:SetStatusBarTexture(def.fill)
		bar.fill = bar:GetStatusBarTexture()
		bar.fill:SetHorizTile(false)   -- an atlas set to tile draws nothing
	end
	local tint = def.tint
	if tint then bar:SetStatusBarColor(tint[1] * dim, tint[2] * dim, tint[3] * dim) else bar:SetStatusBarColor(dim, dim, dim) end
end

-- Applies the style's art. Whether a cast can be interrupted can be secret, so the fill for one that can't is on a
-- second bar (`lock`) that runs along, and alpha decides which shows.
local function Own(plate)
	local bar, def = plate.cast, L.CAST_ROW
	local art = bar.art
	if not art then
		art = {}
		bar.art = art
		art.ground = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
		art.lock = CreateFrame("StatusBar", nil, bar)
		art.lock:SetAllPoints()
		art.lock:SetFrameLevel(bar:GetFrameLevel())
		art.stopped = bar:CreateTexture(nil, "ARTWORK", nil, 1)
		art.stopped:SetAllPoints()
		art.stopped:Hide()
		art.spark = bar:CreateTexture(nil, "OVERLAY")
		art.spark:SetBlendMode("ADD")
		-- Not on the icon's frame, because the shield still shows when the icon is hidden.
		art.badge = bar.over:CreateTexture(nil, "ARTWORK")
		art.badge:SetAlpha(0)
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(plate.castRow, true)
	end
	art.ground:ClearAllPoints()
	art.ground:SetPoint("TOPLEFT", def.ground.inset, 0)
	art.ground:SetPoint("BOTTOMRIGHT", -def.ground.inset, 0)
	Wear(art.ground, Piece(bar, def.ground.art))
	Skin.Unhatch(bar)
	bar.worn, bar.wears = nil, nil   -- P.Fill and Fill start over
	Fill(bar, def.fills.cast, 1)
	Fill(art.lock, def.fills.locked, 1)
	art.lock.fill:SetAlpha(0)
	Wear(art.stopped, Piece(bar, def.fills.stopped))
	Wear(art.spark, Piece(bar, def.spark.art))
	art.spark:SetSize(def.spark.wide, def.bar + def.spark.over)
	Wear(art.badge, Piece(bar, def.badge))
	Badge(bar, def, plate.castIcon)
	if art.border and not def.border then ns.Plate.NineShown(art.border, false) end
	LayLights(bar)
	art.ground:Show()
	art.lock:Show()
	bar.trough:SetAlpha(0)
	if bar.guard then bar.guard:Hide() end
	bar.owned = true
	bar.sparkOn = nil
end

-- Goes back to the default look.
local function Disown(plate)
	local bar = plate.cast
	if not bar.owned then return end
	bar.owned = false
	local art = bar.art
	art.ground:Hide()
	art.lock:Hide()
	art.stopped:Hide()
	art.spark:Hide()
	art.badge:SetAlpha(0)
	if art.border then ns.Plate.NineShown(art.border, false) end
	LayLights(bar)
	plate.castIcon.art:SetAlpha(1)
	bar.trough:SetAlpha(1)
	bar.worn = nil
	ns.Plate.Fill(bar, ns.Plate.Part("bar"))
	bar.fill:SetAlpha(1)
end

-- Anchors a style's row under the health bar, and under the combo points while they show.
function Cast.Place(plate)
	local own, row = L.CAST_ROW, plate.castRow
	if not (own and row) then return end
	-- The keel's height below the health bar, in the whole pixels Plate:Arrange gave it.
	local per = plate:Pixel()
	local drop = plate.combo.up == true and (L.Px(L.INSET, per) - L.Px(1, per) + plate.comboTall + plate.footTall) or 0
	if plate.cast.dropped == drop then return end
	plate.cast.dropped = drop
	local unit, inset = plate.cast.unit or 1, own.inset
	local down = -own.gap * unit - drop
	row:SetPoint("TOPLEFT", plate.health, "BOTTOMLEFT", inset and inset[1] * unit or 0, down)
	row:SetPoint("TOPRIGHT", plate.health, "BOTTOMRIGHT", inset and inset[2] * unit or 0, down)
end

-- Sizes a style's row that has a border, with the icon in the border's box. Everything snaps to whole pixels, and
-- `unit` is one art pixel in frame units (see P.LayNine).
function Cast.Fit(plate)
	local bar, own = plate.cast, L.CAST_ROW
	if not (own and own.border and bar.laid == own) then return end
	local P, art, icon = ns.Plate, bar.art, plate.castIcon
	local per = plate:Pixel() or 1
	local step = math.max(1, math.floor(per + 0.5))
	local unit = step / per
	local wide = UI.Pixels(plate.width - 2 * L.INSET, per, 1) + (own.inset[2] - own.inset[1]) * step
	local tall = UI.Pixels(own.bar, per, 1)
	bar.unit, bar.tall, bar.dropped = unit, tall / per, nil
	bar.fitPer, bar.fitWide = per, plate.width
	plate.castRow:SetHeight(bar.tall)
	bar:SetHeight(bar.tall)
	Cast.Place(plate)
	icon:ClearAllPoints()
	icon:SetSize(own.icon * unit, own.icon * unit)
	icon:SetPoint("TOPLEFT", bar, "TOPLEFT", own.inside * unit, -math.floor((tall - own.icon * step) / 2) / per)
	art.spark:SetSize(own.spark.wide * unit, bar.tall + own.spark.over * unit)
	Badge(bar, own, icon)
	LayLights(bar)
	local set = art.border
	if not set then
		set = { gone = {}, shown = false }
		for i = 1, 9 do
			-- The middle piece is empty, so it's left out.
			local t = i ~= 5 and bar:CreateTexture(nil, "OVERLAY", nil, -1) or false
			if t then
				t:SetRoundLayoutToNearestPixel(true)
				t:Hide()
			end
			set[i] = t
		end
		art.border = set
	end
	P.NineShown(set, P.LayNine(set, own.border, bar, wide, tall, per))
end

-- Lays out the row, as the keel's bottom row or as the style has it. Does nothing if neither the style nor the art's
-- resolution changed.
local function Lay(plate)
	local bar, icon, row = plate.cast, plate.castIcon, plate.castRow
	local own = L.CAST_ROW or false
	local per = plate:Pixel()
	local dense = own and per ~= nil and math.floor(per + 0.5) > 1
	if bar.laid == own and bar.laidPer == per then return end
	bar.laid, bar.dense, bar.laidPer = own, dense, per
	bar.iconShown, bar.dropped = nil, nil
	bar.unit, bar.tall, bar.reached = nil, nil, nil
	-- The icon draws above the border when it sits in the border's box.
	local over = own and own.inside ~= nil
	if over ~= (icon.raised or false) then
		icon.raised = over
		icon:SetFrameLevel(bar:GetFrameLevel() + (over and 1 or 0))
	end
	-- The bar can still be anchored to the icon, and Fit anchors the icon to the bar. The game refuses a loop.
	bar:ClearAllPoints()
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
		Cast.Fit(plate)
	else
		-- Whole pixels, so the edges are equally thick all round. `high` is the bar's height, and the square icon's.
		bar.inset = L.Px(L.INSET, per)
		bar.high = plate.castTall - 2 * bar.inset
		local line = L.Px(1, per)
		row:SetPoint("BOTTOMLEFT", plate.keel, "BOTTOMLEFT", 0, plate.footTall)
		row:SetPoint("BOTTOMRIGHT", plate.keel, "BOTTOMRIGHT", 0, plate.footTall)
		row:SetHeight(plate.castTall)
		icon:SetSize(bar.high, bar.high)
		icon:SetPoint("TOPLEFT", bar.inset, -bar.inset)
		icon.line:Show()
		icon.art:SetPoint("TOPLEFT", line, -line)
		icon.art:SetPoint("BOTTOMRIGHT", -line, line)
		icon.art:SetTexCoord(unpack(UI.ICON_TRIM))
		Disown(plate)
	end
	Icon(plate)
	Lines(plate)
end

function Cast.Arrange(plate)
	local bar = plate.cast
	if not bar then return end
	Lay(plate)
	-- Lay skips a plate that only changed size.
	if bar.fitWide ~= plate.width or bar.fitPer ~= (plate:Pixel() or 1) then Cast.Fit(plate) end
	Icon(plate)
	local font = ns.Plate.Font(Size())
	bar.time:SetFontObject(font)
	bar.spell:SetFontObject(font)
	if bar.wait then bar.wait:SetFontObject(font) end
	if bar.aim then
		bar.aim.text:SetFontObject(font)
		bar.aimMe.text:SetFontObject(font)
	end
	if bar.font ~= font then
		bar.font = font
		Lines(plate)   -- digits sit at another height in each font
	end
	Inks(bar)
end

-- Frame levels, from the bar's. The game resets them when a plate gets a new parent, and then the text would end up
-- under UI.CastGuard. Plate:Levels calls this.
function Cast.Levels(plate)
	local bar, icon = plate.cast, plate.castIcon
	local base = bar:GetFrameLevel()
	icon:SetFrameLevel(base + (icon.raised and 1 or 0))
	if bar.art then bar.art.lock:SetFrameLevel(base) end
	if bar.coat then bar.coat:SetFrameLevel(base + 1) end
	if bar.guard then bar.guard:SetFrameLevel(base + 2) end
	bar.over:SetFrameLevel(base + 3)
	if bar.aim then
		bar.aim:SetFrameLevel(base + 4)
		bar.aimMe:SetFrameLevel(base + 4)
	end
end

-- Fades the row in while the keel grows down to make room. plate.castGrow is the share of the row's height so far,
-- 0 to 1, or nil when it's done.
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

-- A cast that can't be interrupted, or might not be (`locked` can be secret), has a second bar over the first. A style's
-- row always has one (art.lock). The default row's is made on the plate's first such cast. Returns it, or nil.
local function Second(plate, locked)
	local bar = plate.cast
	if bar.owned then return bar.art.lock end
	if not (Secret(locked) or locked) then return nil end
	local guard = bar.guard
	if not guard then
		guard = UI.CastGuard(bar)
		bar.guard = guard
		PixelUtil.SetRoundLayoutToNearestPixelRecursively(guard, true)
	end
	return guard
end

-- Drives the bars when the cast's duration is secret.
local Run = Shy.Clocked("plates: a cast bar runs", function(bar)
	local now = GetTime() * 1000
	bar:SetValue(now)
	if bar.second then bar.second:SetValue(now) end
end)

-- Starts a bar on a cast. from, to: its start and end, used when the duration is secret.
local function Start(bar, duration, channel, from, to)
	if not Secret(duration) then
		bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate,
			channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
	else
		-- SetTimerDuration doesn't take a secret, but SetMinMaxValues does.
		bar:SetMinMaxValues(from, to)
	end
end

local function Show(plate, casting)
	local row, bar = plate.castRow, plate.cast
	local was = plate.casting
	plate.casting = casting
	if casting then plate.castStopped = nil end
	if not bar.owned then bar.fill:SetAlpha(1) end   -- Dress sets it on a style's row
	bar.stop:Hide()
	if casting ~= was then
		showing = showing + (casting and 1 or -1)
		Watch()
		plate:Fade()   -- casting plates aren't dimmed while you have a target
	end
	if casting then
		if not was then
			row:Show()
			-- No fade-in if the unit was already casting when its plate appeared.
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

local function Unlit(bar) Ready(bar, 0) end

local function NoWait(bar)
	if not bar.wait then return end
	bar.waiting:SetEnabled(false)
	bar.wait:SetText("")
end

local function Plain(bar)
	Unlit(bar)
	NoWait(bar)
end

-- Called often on plates with no cast, so castStopped skips the repeats.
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

-- Returns "now" if you can interrupt, "wait" and the spell that's on cooldown, or nil for a plain bar.
local function Stand(plate)
	local sample = plate.sample
	if sample then return sample.cast and sample.cast.stand, nil end
	if not ns.T.db.stops then return nil end
	return Shy.Stops.State()
end

-- Colors the bar and shows the shield, outline and cooldown. `locked` (not interruptible) can be secret.
local function Dress(plate, locked, channel)
	local bar = plate.cast
	plate.castLocked, plate.castChannel = locked, channel
	local stand, id = Stand(plate)
	local r, g, b
	if channel then r, g, b = B.Ramp(0.8) else r, g, b = Theme.Accent() end
	if stand == "wait" then
		r, g, b = r * WAIT, g * WAIT, b * WAIT
	elseif stand == "now" then
		local fill = UI.CastStop().fill
		r, g, b = fill[1], fill[2], fill[3]
	end
	local open = not Secret(locked) and not locked
	if bar.owned then
		local art, def, icon = bar.art, L.CAST_ROW, plate.castIcon.art
		Fill(bar, channel and def.fills.channel or def.fills.cast, stand == "wait" and WAIT or 1)
		local fill, gray = bar.fill, art.lock.fill
		if fill ~= bar.sparkOn then
			bar.sparkOn = fill
			art.spark:ClearAllPoints()
			art.spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
		end
		art.stopped:Hide()
		art.spark:Show()
		-- The shield replaces the icon, unless it's drawn around it (shield.at).
		local kept = open or def.shield.at ~= nil
		if kept then icon:SetAlpha(1) else icon:SetAlphaFromBoolean(locked, 0, 1) end
		if open then
			fill:SetAlpha(1)
			gray:SetAlpha(0)
			art.badge:SetAlpha(0)
		else
			fill:SetAlphaFromBoolean(locked, 0, 1)
			gray:SetAlphaFromBoolean(locked, 1, 0)
			art.badge:SetAlphaFromBoolean(locked, 1, 0)
		end
	else
		bar:SetStatusBarColor(r, g, b)
		local guard = bar.guard
		if open then
			if guard then guard:Hide() end
		else
			guard:Lay(bar.high / UI.GUARD.TALL, bar.iconShown)
			guard:Paint()
			guard:SetAlphaFromBoolean(locked, 1, 0)
			guard:Show()
		end
	end
	Coat(plate, stand == "now", locked)
	if stand == "now" and bar.owned then
		Lights(bar)
		if open then Ready(bar, 1) else Ready(bar, 1, locked) end
	else
		Unlit(bar)
	end
	-- The cooldown can be secret, so the text binding writes it.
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

-- Colors the target's name by its class (can be secret), as the game does. White without one.
local function AimInk(bar, class)
	local color
	if Secret(class) or (class ~= nil and class ~= "") then color = C_ClassColor.GetClassColor(class) end
	local A = L.AIM
	local r, g, b = 1, 1, 1
	if color then
		r, g, b = color.r, color.g, color.b
		-- Lighter, so a dark class color reads at this size. A secret one can't be changed.
		if not Secret(r) then r, g, b = r + (1 - r) * A.pale, g + (1 - g) * A.pale, b + (1 - b) * A.pale end
	end
	bar.aim.text:SetTextColor(r, g, b)
	TagInk(bar.aim)
	TagInk(bar.aimMe)
end

-- Shows the cast's target. Its name can be secret.
local function Aim(plate, unit)
	local bar = plate.cast
	local shown = ns.T.db.castTarget and UnitShouldDisplaySpellTargetName(unit)
	if Secret(shown) or not shown then return NoAim(bar) end
	local who = UnitSpellTargetName(unit)
	if not Secret(who) and (who == nil or who == "") then return NoAim(bar) end
	local me = false
	if ns.Game.Cast("you") then me = PlayerIsSpellTarget(unit) end
	Aims(plate)
	AimInk(bar, UnitSpellTargetClass(unit))
	bar.aim.text:SetText(who)
	bar.aim:Show()
	bar.aimMe:Show()
	bar.aim:SetAlphaFromBoolean(me, 0, 1)
	bar.aimMe:SetAlphaFromBoolean(me, 1, 0)
end

-- Shows a sample plate's cast (Test.lua), frozen partway.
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
	bar.second = Second(plate, cast.locked == true)
	if bar.second then
		bar.second:SetMinMaxValues(0, 1)
		bar.second:SetValue(cast.at or 0.6)
	end
	Icon(plate)
	bar.spell:SetText(cast.name)
	bar.spell:SetTextColor(1, 1, 1)
	bar.spell:SetShown(ns.Game.Cast("name"))
	plate.castIcon.art:SetTexture(cast.icon)
	Dress(plate, cast.locked == true, false)
	Show(plate, true)
	bar.binding:SetEnabled(false)
	bar.timed = Timed(plate)
	Reach(plate)
	bar.time:SetShown(bar.timed)
	bar.time:SetText(bar.timed and cast.left or "")   -- the spell's name ends where this text starts, hidden or not
	local aimed = ns.T.db.castTarget and cast.aim ~= nil
	if not aimed then NoAim(bar) end
	if aimed then
		local me = cast.me == true and ns.Game.Cast("you")
		Aims(plate)
		AimInk(bar, cast.class)
		bar.aim:SetShown(not me)
		bar.aimMe:SetShown(me)
		bar.aim.text:SetText(cast.aim)
		bar.aim:SetAlpha(1)
		bar.aimMe:SetAlpha(1)
	end
end

-- Shows the unit's current cast, or hides the row if there is none.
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
	Start(bar, duration, channel, from, to)
	bar.second = Second(plate, locked)
	if bar.second then Start(bar.second, duration, channel, from, to) end
	bar:SetScript("OnUpdate", not timed and Run or nil)
	bar.spell:SetText(text)
	bar.spell:SetTextColor(1, 1, 1)
	bar.spell:SetShown(ns.Game.Cast("name"))
	plate.castIcon.art:SetTexture(texture)
	Dress(plate, locked, channel)
	bar.timed = timed and Timed(plate)
	Reach(plate)
	Aim(plate, unit)
	Show(plate, true)
	bar.time:SetShown(bar.timed)
	if timed then bar.binding:SetDuration(duration) end
	bar.binding:SetEnabled(bar.timed)
	if not bar.timed then bar.time:SetText("") end   -- the last cast's seconds would still take room from the name
end

-- Shows "Interrupted" for a moment. `by` is the interrupter's GUID, which can be nil or secret.
function Cast.Interrupted(plate, by)
	if not plate.casting then return end
	local bar, bad = plate.cast, UI.colors.bad
	bar.binding:SetEnabled(false)
	bar.time:SetText("")
	bar:SetScript("OnUpdate", nil)
	bar.fill:SetAlpha(0)
	if bar.owned then
		local art = bar.art
		art.lock.fill:SetAlpha(0)
		art.spark:Hide()
		art.badge:SetAlpha(0)
		art.stopped:Show()
		plate.castIcon.art:SetAlpha(1)
	else
		if bar.guard then bar.guard:Hide() end
		bar.stop:SetVertexColor(bad[1], bad[2], bad[3])
		bar.stop:Show()
	end
	Plain(bar)
	Coat(plate, false, false)
	NoAim(bar)
	bar.spell:Show()   -- hidden if spell names are off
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
	plate.castHold, plate.heldRow = hold, bar.laid
	C_Timer.After(HOLD, function()
		if plate.castHold == hold then Cast.Read(plate) end
	end)
end

function Cast.OnEvent(plate, event, by)
	-- CHANNEL_STOP has `by` only when the channel was interrupted.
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

-- "Interrupted" is showing and may stay: cast bars are still on, and the row still has the same style.
local function Held(plate)
	return plate.castHold ~= nil and GetTime() < plate.castHold and ns.T.db.casts and plate.mode == "full"
		and plate.heldRow == plate.cast.laid
end

-- Called on a theme or settings change.
function Cast.Paint(plate)
	Watch()
	if plate.unit and not Held(plate) then Cast.Read(plate) end
end

-- Your interrupt came off cooldown or went on it.
Shy:On("SHY_STOPS", Shy.Clocked("plates: your stop, on the cast bars", function()
	for plate in pairs(ns.Plate.all) do
		if plate.casting and not plate.sample and not plate.castHold then
			Dress(plate, plate.castLocked, plate.castChannel)
		end
	end
end))
