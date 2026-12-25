-- Draws the round minimap for looks with a `minimap.face` table. There are two kinds:
--   - A ring around the map with the zoom, mail, tracking and queue buttons on it, a day/night icon, and the clock at
--     the bottom.
--   - With `strip`: a plain ring with only the zoom and queue buttons, and a bar above it with the zone name and the
--     other buttons.
-- Minimap.lua positions the map and its header, and calls F.Lay for the rest.
--
-- Fields of `minimap.face`. Sizes are for a map `across` wide, except in `strip`. x and y are offsets from the map's
-- center to the center of the region.
--
--   look         the look whose art is used
--   across       the map width the other sizes are for
--   hold, up     hold: inset of the round map from the area of a square one. up: how much the map is moved up in it
--   fit          replaces hold and up: the map is as large as the panel allows.
--                { w, h = size of the whole ring, under = distance from the header's center down to the ring's top }
--   size, full, least
--                size: scale of the buttons on a map at least `full` wide. On smaller maps the scale is reduced in
--                proportion, to no less than size * least
--   grows        true: replaces size, full and least. The buttons always scale with the map
--   mask         the map's mask texture. nil: the default round one
--   ring, north  { art, w, h, x, y }. north: optional north pointer. ring.turns: the ring rotates with the map if the
--                rotateMinimap CVar is on
--   clock        { art, ends = { left, right }, tall, w, h, at }. ends: widths at both sides of the art that aren't
--                stretched. tall: height of the art in the texture
--   disc         art of a round button, for Shy.MinimapDisc
--   dial         the day/night icon: { day, night, w, h, x, y, side, at, sky }. side: size of the clickable area. sky:
--                { w, x, y }, the circle inside the icon's border, from the art's center. It's never tinted
--   zoomIn, zoomOut
--                { up, down, off, light, w, h, inset, at, blend, hover }. off: nil uses a desaturated `up`. inset: hit
--                rect inset, negative for a larger clickable area. blend: blend mode of `light`. hover: only visible
--                while the mouse is over the map
--   mail         { icon, side, at }
--   tracking     { icon, idle, side, at }. icon: used while no tracking spell is active, at size `idle`. side: size of
--                a spell's icon
--   queue        { side, at, bare }. bare: no round button behind the queue button
--   family       { out }. out: distance of ShyCore's minimap buttons from the map's edge
--   foot         { clock, bare }: height of the label at the map's bottom, with and without the clock. With
--                { words, inner, gap } it's raised, if needed, until text `words` wide fits in a circle `inner` wide
--   at           position of a button: { angle = degrees, out = distance from the map's edge }, or { x, y }
--   strip        the bar above the ring. disc, dial, clock, mail, tracking and family aren't used with it. Only its width
--                scales with the map. x and y are from one end of the bar:
--     w, h, x      the bar's size, and its offset from the map's center. It's shorter if the panel is too narrow
--     art          prefix of the names of its nine textures (see NINE)
--     name         the zone name: { x, alone, day, clock, bare, words }. alone: its x without the tracking button. day,
--                  clock, bare: the widths kept free at the right end for the calendar and the clock, and always.
--                  words: its font, for UI.DressWords
--     tracking     { x, y, w, h, button = { w, h } }, from the left end
--     clock        { x, y, w, h, alone, words = { x, y } }, from the right end. alone: its x without the calendar.
--                  words: the text's offset in the button
--     calendar     { x, y, w, h }, from the right end
--     rule         { x, h, alpha }: the thin lines beside the tracking button and the calendar, x from their ends
--     mail         { art, x, y, w, h, low, fresh, again }, from the left end. low: { x, y } to use if the header is
--                  below the map. fresh, again: flipbook animations for new mail and for a reminder, { art, rows,
--                  columns, frames, time, side }
--     row          right end of ShyCore's minimap buttons: { x, y, low, clear }, from the bar's right end. low: y to use
--                  if the header is below the map. clear: minimum distance from the map's center
--     rim          passed to Shy.SetMinimapRim
--
-- With `game = true` the default minimap is used, with the default art and positions. This file does nothing then:
-- Minimap.lua adds folding, resizing and ShyCore's buttons (ROUNDED.Stay). The fields are different:
--   look, across  as above
--   ring          { art, w, h, x, y }. w is also the default size of MinimapContainer
--   header        how far the zone button extends above the container
--   dial          { x, y }: DielFrame's offset from the container's center
--   coords        y offset of PlayerCoords' bottom from the map's bottom
--   bar           the header: { wide, ends, least, cap, scale, mail }. scale: its buttons' scale. The row is `wide` wide for
--                 a map at its default size and scales with it. ends: how much of that the buttons beside ZoneTextButton
--                 take. least: ZoneTextButton's minimum width. cap: width of its art's ends that isn't stretched. mail:
--                 x of IndicatorFrame from ZoneTextButton's left. All but `wide` and `scale` are before scaling
--   name          the zone name: { x, y, room, bare, free, words }, from the left of ZoneTextButton. Its maximum width is
--                 the button's minus `room`, or minus `bare` if the clock is hidden. free: width at the right end the
--                 fold arrow must not cover while the clock is shown. words: its font, for UI.DressWords
--   queue         { at = { x, y } }
--   foot          height of our label at the map's bottom
--   rim           passed to Shy.SetMinimapRim
local ADDON, ns = ...
local UI = Shy.UI

local F = { on = false }   -- on: the round layout is shown
ns.Face = F
local face                 -- the look's `minimap.face`, set by F.Lay
local made = {}            -- our frames and textures, created on first use, and the current sizes set by F.Lay

-- Returns the current look's `minimap.face`, or nil.
function F.Says()
	local says = UI.LookSays("minimap")
	return says and says.face or nil
end

-- Returns the round map's insets from the area of a square one: side, top, bottom.
--   wide   the square map's width, or nil if it isn't known yet
--   rim    how far the panel extends past the square map
--   mid    distance from the square map's edge to the header's center
--   low    whether the header is below the map
function F.Hold(says, wide, rim, mid, low)
	local fit = says.fit
	if not fit then return says.hold, says.hold - says.up, says.hold + says.up end
	if not wide then return 0, 0, 0 end
	local k = math.min((wide + rim + mid - fit.under) / fit.h, (wide + 2 * rim) / fit.w)
	local across = k * says.across
	local near = fit.under + (fit.h * k - across) / 2 - mid
	local far = wide - across - near
	if low then near, far = far, near end
	return (wide - across) / 2, near, far
end

-- Returns the scale of the buttons on a map of this width.
function F.Size(says, wide)
	if says.grows then return wide / says.across end
	return says.size * math.max(says.least, math.min(1, wide / says.full))
end

-- Whether the round layout is shown and its look has this field.
function F.Has(key)
	return F.on and face[key] ~= nil
end

-- tint: false for art that must not be tinted, see UI.DressArt.
local function Dress(t, art, tint) UI.DressArt(t, face, art, false, tint) end

-- Sets up a texture that scales with the map, like the ring. piece: { art, w, h, x, y }.
local function Lay(t, piece)
	Dress(t, piece.art)
	local k = made.across / face.across
	t:SetSize(piece.w * k, piece.h * k)
	t:ClearAllPoints()
	t:SetPoint("CENTER", Minimap, "CENTER", piece.x * k, piece.y * k)
end

-- Converts an `at` table to x and y from the map's center, in the buttons' scale.
local function Spot(at)
	if at.x then return at.x, at.y end
	local angle = math.rad(at.angle)
	local reach = made.wide / 2 / made.size + at.out
	return math.cos(angle) * reach, math.sin(angle) * reach
end

-- Anchors a frame at an `at` position and sets its scale.
function F.Seat(frame, at, scale)
	frame:SetScale(scale)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", Minimap, "CENTER", Spot(at))
end

local function Over(frame, above)
	frame:SetFrameLevel(Minimap:GetFrameLevel() + Shy.MINIMAP_LEVEL.over + (above or 0))
end

-- If the rotateMinimap CVar is on, the game rotates MinimapCompassTexture, so a rotating ring is drawn on that texture.
-- The game resets its art when the CVar or the Edit Mode layout changes, so this has to run again after both.
local function Turn()
	local t = MinimapCompassTexture
	if not made.turned then made.turned = { atlas = t:GetAtlas(), size = { t:GetSize() } } end
	t:SetDesaturated(false)
	t:SetVertexColor(1, 1, 1)
	Dress(t, face.ring.art)
	t:SetSize(face.ring.w, face.ring.h)
end
-- Restores MinimapCompassTexture. If the CVar has been turned off, the game has already reset the atlas and size.
local function Unturn()
	local was = made.turned
	made.turned = nil
	if not was then return end
	UI.GameTint(MinimapCompassTexture, false)
	MinimapCompassTexture:SetVertexColor(1, 1, 1)
	if not GetCVarBool("rotateMinimap") then return end
	if was.atlas then MinimapCompassTexture:SetAtlas(was.atlas) end
	MinimapCompassTexture:SetSize(was.size[1], was.size[2])
end

local function Ring()
	local ring = made.ring
	if not ring then
		ring = CreateFrame("Frame", nil, Minimap)
		ring:SetAllPoints()
		ring:EnableMouse(false)
		ring.art = ring:CreateTexture(nil, "ARTWORK")
		ring.north = ring:CreateTexture(nil, "OVERLAY")
		made.ring = ring
	end
	Over(ring, -1)
	Lay(ring.art, face.ring)
	local turning = GetCVarBool("rotateMinimap")
	local whole = turning and face.ring.turns == true
	if whole then Turn() else Unturn() end
	ring.art:SetShown(not whole)
	if face.north then Lay(ring.north, face.north) end
	-- On a rotating map, the game's north pointer is visible.
	ring.north:SetShown(face.north ~= nil and not turning)
	ring:Show()
end

local function Zoom(key, click)
	local b, says = made[key], face[key]
	if not b then
		b = CreateFrame("Button", nil, Minimap)
		for _, name in ipairs({ "up", "down", "off", "light" }) do
			local t = b:CreateTexture(nil, name == "light" and "HIGHLIGHT" or "ARTWORK")
			t:SetAllPoints()
			b[name] = t
		end
		b:SetNormalTexture(b.up)
		b:SetPushedTexture(b.down)
		b:SetDisabledTexture(b.off)
		b:SetHighlightTexture(b.light, "ADD")
		b:SetScript("OnClick", function()
			click()
			F.Zoomed()
		end)
		b:SetScript("OnEnter", function() ns.WakeMap() end)
		made[key] = b
	end
	b.off:SetDesaturated(says.off == nil)
	for _, name in ipairs({ "up", "down", "off", "light" }) do Dress(b[name], says[name] or says.up) end
	UI.GameTint(b.off, 1, face.look, says.off == nil)
	b.light:SetBlendMode(says.blend or "ADD")
	b:SetSize(says.w, says.h)
	b:SetHitRectInsets(says.inset, says.inset, says.inset, says.inset)
	Over(b)
	F.Seat(b, says.at, made.scale)
	if not says.hover then b:SetAlpha(1) end
	b:Show()
end

-- Disables the zoom button that has no effect at the current zoom level.
function F.Zoomed()
	if not (F.on and made.zoomIn) then return end
	local at, levels = Minimap:GetZoom(), Minimap:GetZoomLevels()
	made.zoomIn:SetEnabled(at < levels - 1)
	made.zoomOut:SetEnabled(at > 0)
end

-- Sets the alpha of the zoom buttons with `hover`. Called by Minimap.lua while it fades the other hover buttons.
function F.Furnish(alpha)
	if not F.on then return end
	if face.zoomIn.hover then made.zoomIn:SetAlpha(alpha) end
	if face.zoomOut.hover then made.zoomOut:SetAlpha(alpha) end
end

-- Sets the day/night icon for the time of day.
local SKY = { CUT = "Interface\\CharacterFrame\\TempPortraitAlphaMask", WRAP = "CLAMPTOBLACKADDITIVE" }
function F.Sky()
	if not (F.on and made.dial and face.dial) then return end
	local dial, says = made.dial, face.dial
	local art, round = C_DateAndTime.IsDayTime() and says.day or says.night, says.sky
	Dress(dial.art, art)
	-- The border and the sky are one texture. If it's tinted, an untinted copy masked to the sky is drawn on top.
	local own = round ~= nil and UI.GameTone() ~= nil
	local sky = dial.sky
	if own and not sky then
		sky = dial:CreateTexture(nil, "ARTWORK", nil, 1)
		sky:SetAllPoints(dial.art)
		dial.sky = sky
		dial.cut = dial:CreateMaskTexture()
		Shy.Load.Mask(dial.cut, SKY.CUT, SKY.WRAP)
		sky:AddMaskTexture(dial.cut)
	end
	if not sky then return end
	sky:SetShown(own)
	if not own then return end
	Dress(sky, art, false)
	dial.cut:SetSize(round.w, round.w)
	dial.cut:SetPoint("CENTER", dial.art, "CENTER", round.x, round.y)
end
local function Dial()
	local dial, says = made.dial, face.dial
	if not dial then
		dial = CreateFrame("Frame", nil, Minimap)
		dial:EnableMouse(false)
		dial.art = dial:CreateTexture(nil, "ARTWORK")
		dial:RegisterEvent("DIEL_CYCLE_CHANGED")
		dial:SetScript("OnEvent", F.Sky)
		made.dial = dial
	end
	dial:SetSize(says.side, says.side)
	dial.art:SetSize(says.w, says.h)
	dial.art:ClearAllPoints()
	dial.art:SetPoint("CENTER", says.x, says.y)
	F.Sky()
	Over(dial)
	F.Seat(dial, says.at, made.scale)
	dial:Show()
end

-- The art behind the clock's text.
local function Clock(on)
	local plate, says = made.clock, face.clock
	if not plate then
		if not on then return end
		plate = CreateFrame("Frame", nil, Minimap)
		plate:EnableMouse(false)
		plate.art = UI.DressThree(plate, "ARTWORK", 1)
		made.clock = plate
	end
	plate:SetSize(says.w, says.h)
	plate.art:Wear(face, says.art, says.ends[1], says.ends[2])
	plate.art:Stand(plate, 0, 0, says.h, says.h / says.tall)
	plate.art:SetWidth(says.w)
	plate.art:SetShown(true)
	Over(plate)
	F.Seat(plate, says.at, made.scale)
	plate:SetShown(on)
end

-- Places one of the game's buttons on the ring. keep: see F.Lay.
local function Theirs(frame, at, w, h, keep)
	keep(frame)
	frame:SetSize(w, h)
	F.Seat(frame, at, made.size)
	Over(frame, 2)
end

-- The strip's nine textures. The corners have a fixed size. The others are stretched between two corners:
-- { name, corner and its point for TOPLEFT, corner and its point for BOTTOMRIGHT }. %s is the look's `art`.
local NINE = {
	corners = { TOPLEFT = "cornertopleft", TOPRIGHT = "cornertopright", BOTTOMLEFT = "cornerbottomleft", BOTTOMRIGHT = "cornerbottomright" },
	{ "_%sedgetop", "TOPLEFT", "TOPRIGHT", "TOPRIGHT", "BOTTOMLEFT" },
	{ "_%sedgebottom", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMLEFT" },
	{ "!%sedgeleft", "TOPLEFT", "BOTTOMLEFT", "BOTTOMLEFT", "TOPRIGHT" },
	{ "!%sedgeright", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "TOPRIGHT" },
	{ "%scenter", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMRIGHT", "TOPLEFT" },
}
-- UI.Tint callback of the strip's art: the look's tint color, or white if there's none. The alpha is the Background
-- setting.
local function Ground()
	local tone = UI.GameTone()
	if not tone then return 1, 1, 1, Shy.Theme.Strength() end
	local r, g, b = tone()
	return r, g, b, Shy.Theme.Strength()
end

-- Draws the strip's nine textures on `owner`. art: prefix of their names.
local function Plaque(owner, art)
	local grey = UI.GameTone() ~= nil
	if owner.grey ~= grey and owner.parts then
		owner.grey = grey
		for _, t in pairs(owner.parts) do t:SetDesaturated(grey) end
	end
	if owner.art == art then return end
	owner.art = art
	local parts = owner.parts
	if not parts then
		parts = {}
		owner.parts = parts
		for point in pairs(NINE.corners) do
			parts[point] = owner:CreateTexture(nil, "BACKGROUND")
			parts[point]:SetPoint(point)
			UI.Tint(parts[point], Ground)
		end
		for i, e in ipairs(NINE) do
			local t = owner:CreateTexture(nil, "BACKGROUND")
			t:SetPoint("TOPLEFT", parts[e[2]], e[3])
			t:SetPoint("BOTTOMRIGHT", parts[e[4]], e[5])
			UI.Tint(t, Ground)
			parts[i] = t
		end
	end
	-- No tint from UI.DressArt, because Ground sets the color.
	for point, name in pairs(NINE.corners) do UI.DressArt(parts[point], face, art .. name, true, false) end
	for i, e in ipairs(NINE) do UI.DressArt(parts[i], face, e[1]:format(art), false, false) end
	owner.grey = grey
	for _, t in pairs(parts) do t:SetDesaturated(grey) end
end

-- Places one of the game's buttons on the strip. side: "LEFT" or "RIGHT", the end its x is from. keep: see F.Lay.
local function Put(frame, says, side, keep)
	keep(frame)
	frame:SetSize(says.w, says.h)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", made.strip, side, says.x, says.y)
end

-- Lays out the strip and everything on it. keep, pieces: see F.Lay.
local function Strip(keep, pieces)
	local says, strip = face.strip, made.strip
	if not strip then
		strip = CreateFrame("Frame", nil, pieces.under)
		strip:EnableMouse(false)
		-- The art is on a separate frame, so F.Shade can set its alpha without fading the buttons.
		strip.ground = CreateFrame("Frame", nil, strip)
		strip.ground:SetAllPoints()
		strip.ground:EnableMouse(false)
		strip.rules = {}
		for i = 1, 2 do
			strip.rules[i] = strip.ground:CreateTexture(nil, "ARTWORK")
			strip.rules[i]:SetColorTexture(1, 1, 1, says.rule.alpha)
		end
		-- ShyCore's minimap buttons are anchored to this frame (Shy.MinimapStrip).
		strip.anchor = CreateFrame("Frame", nil, pieces.header)
		strip.anchor.ignoreInLayout = true
		strip.anchor:SetSize(1, says.h)
		strip.anchor:EnableMouse(false)
		made.strip = strip
	end
	local mail = pieces.low and says.mail.low or says.mail
	local w = math.min(says.w * made.size, pieces.panel)
	local x = math.max((w - pieces.panel) / 2, math.min(says.x, (pieces.panel - w) / 2))
	strip:SetSize(w, says.h)
	strip:ClearAllPoints()
	strip:SetPoint("CENTER", Minimap, pieces.edge, x, pieces.y)
	Plaque(strip.ground, says.art)
	strip.mail = mail   -- for Post
	F.Shade()
	strip:Show()
	Put(GameTimeFrame, says.calendar, "RIGHT", keep)
	if TimeManagerClockButton then
		Put(TimeManagerClockButton, says.clock, "RIGHT", keep)
		if not pieces.calendar then TimeManagerClockButton:SetPoint("CENTER", strip, "RIGHT", says.clock.alone, says.clock.y) end
	end
	local tracking = MinimapCluster.Tracking
	Put(tracking, says.tracking, "LEFT", keep)
	keep(tracking.Button)
	tracking.Button:SetSize(says.tracking.button[1], says.tracking.button[2])
	local rule, pixel = says.rule, 1 / (UI.Per(strip) or 1)
	for i, t in ipairs(strip.rules) do
		t:ClearAllPoints()
		t:SetSize(pixel, rule.h)
		t:SetPoint("CENTER", strip, i == 1 and "LEFT" or "RIGHT", i == 1 and rule.x or -rule.x, 0)
	end
	strip.rules[1]:SetShown(pieces.tracking)
	strip.rules[2]:SetShown(pieces.calendar)
	-- The position of the zone name, see F.Name.
	local seat, name = made.seat or {}, says.name
	made.seat = seat
	seat.to, seat.x, seat.words = strip, pieces.tracking and name.x or name.alone, name.words
	seat.free = w - name.bare - (pieces.calendar and name.day or 0) - (pieces.clock and name.clock or 0)
	seat.room = seat.free - seat.x
	local row = says.row
	strip.anchor:ClearAllPoints()
	strip.anchor:SetPoint("LEFT", strip, "RIGHT", row.x, pieces.low and row.low or row.y)
	Shy.SetMinimapRim(says.rim)
	Shy.MinimapStrip(strip.anchor, 0)
	Shy.MinimapFit(math.max(0, x + w / 2 + row.x - row.clear * made.size))
end

-- Sets the strip's alpha to that of a panel header's background.
function F.Shade()
	local strip = made.strip
	if strip then strip.ground:SetAlpha(UI.ChromeScale(strip:GetParent(), "headBg")) end
end

-- Returns the table for head:SetSeat that puts the header's title on the strip, or nil if the look has no strip.
function F.Name()
	return F.on and face.strip and made.seat or nil
end

-- Returns the x and y offset of the clock's text in its button.
function F.Hour()
	local words = F.on and (face.strip or face).clock.words
	if words then return words[1], words[2] end
	return 0, 0
end

-- Shows the round layout and positions everything in it.
--   says    the table from F.Says()
--   scale   the scale a child of the Minimap needs to have the same size as our frames outside it
--   wide    the map's width in the units of those frames
--   keep    function(frame): called before one of the game's frames is changed, so Minimap.lua can restore it
--   pieces  clock, tracking: whether to show each
--           under: the panel behind the map. panel: its width. header: parent for frames in the header
--           edge, y: the header's center, as an offset from this edge of the map ("TOP" or "BOTTOM")
--           low: whether the header is below the map
function F.Lay(says, scale, wide, keep, pieces)
	face, F.on = says, true
	made.size = F.Size(says, wide)
	made.wide, made.scale, made.across = wide, scale * made.size, Minimap:GetWidth()
	made.screen = scale
	Ring()
	Zoom("zoomIn", function() Minimap_ZoomIn() end)
	Zoom("zoomOut", function() Minimap_ZoomOut() end)
	F.Zoomed()
	if says.strip then return Strip(keep, pieces) end
	Dial()
	Clock(pieces.clock)
	Theirs(GameTimeFrame, says.dial.at, says.dial.side, says.dial.side, keep)
	if TimeManagerClockButton then Theirs(TimeManagerClockButton, says.clock.at, says.clock.w, says.clock.h, keep) end
	local tracking = MinimapCluster.Tracking
	Theirs(tracking, says.tracking.at, says.disc.size, says.disc.size, keep)
	keep(tracking.Button)
	tracking.Button:SetSize(says.disc.size, says.disc.size)
	Shy.SetMinimapRim({ disc = says.disc, scale = made.scale, out = says.family.out * made.scale })
end

-- Hides the round layout. Doesn't restore the game's buttons, Minimap.lua does that.
function F.Off()
	if not F.on then return end
	F.on = false
	for _, key in ipairs({ "ring", "zoomIn", "zoomOut", "dial", "clock", "eye", "strip" }) do
		if made[key] then made[key]:Hide() end
	end
	Unturn()
	if made.track then made.track:Wear(nil) end
	if made.letter then made.letter:Wear(nil) end
	if made.post then F.Post() made.post.icon:Hide() end
	Shy.SetMinimapRim(nil)
end

-- Returns the height of the label above the map's bottom. clock: whether the clock is shown.
function F.Foot(clock)
	if not F.on then return 0 end
	local foot = face.foot
	local high = (clock and foot.clock or foot.bare) * made.size
	if foot.words then
		local r, half = foot.inner / 2 * made.size, foot.words / 2
		if r > half then high = math.max(high, made.wide / 2 - math.sqrt(r * r - half * half) + foot.gap) end
	end
	return high
end

-- Sets up the mail icon on the strip and its two animations (see F.Post). letter: Minimap.lua's mail icon frame.
local function Post(letter)
	local post, says = made.post, face.strip.mail
	if not post then
		post = { icon = letter:CreateTexture(nil, "ARTWORK") }
		post.icon:SetPoint("CENTER")
		for _, key in ipairs({ "fresh", "again" }) do
			local film = says[key]
			local t = letter:CreateTexture(nil, "ARTWORK", nil, 1)
			t:SetPoint("CENTER")
			t:SetSize(film.side, film.side)
			t:Hide()
			local group = letter:CreateAnimationGroup()
			local book = group:CreateAnimation("FlipBook")
			book:SetTarget(t)
			book:SetDuration(film.time)
			book:SetSmoothing("NONE")
			book:SetFlipBookRows(film.rows)
			book:SetFlipBookColumns(film.columns)
			book:SetFlipBookFrames(film.frames)
			book:SetFlipBookFrameWidth(0)
			book:SetFlipBookFrameHeight(0)
			group:SetScript("OnFinished", function() F.Post() end)
			post[key] = { art = t, group = group }
		end
		made.post = post
	end
	Dress(post.icon, says.art, false)
	Dress(post.fresh.art, says.fresh.art, false)
	Dress(post.again.art, says.again.art, false)
	post.icon:SetSize(says.w, says.h)
	post.icon:SetShown(post.playing == nil)
	letter:SetSize(says.w, says.h)
	letter:SetScale(made.screen)
	Over(letter)
	letter:ClearAllPoints()
	letter:SetPoint("CENTER", made.strip, "LEFT", made.strip.mail.x, made.strip.mail.y)
end

-- Plays a mail animation instead of showing the icon. key: "fresh" for new mail, "again" for a reminder, or nil to stop
-- the animation and show the icon. Has no effect if another animation is playing.
function F.Post(key)
	local post = made.post
	if not post or key and (post.playing or not (F.on and face.strip)) then return end
	local was = post.playing
	post.playing = key
	if was then
		post[was].group:Stop()
		post[was].art:Hide()
	end
	if key then
		post[key].art:Show()
		post[key].group:Play()
	end
	post.icon:SetShown(key == nil and F.on and face.strip ~= nil)
end

-- Draws and positions the mail icon. letter: Minimap.lua's frame for it.
function F.Letter(letter)
	if not F.on then return end
	if face.strip then return Post(letter) end
	if not made.letter then made.letter = Shy.MinimapDisc(letter) end
	made.letter:Wear(face.disc)
	made.letter:Icon(face.mail.icon, face.mail.side)
	letter:SetSize(face.disc.size, face.disc.size)
	Over(letter)
	F.Seat(letter, face.mail.at, made.scale)
end
-- Shows or hides the mail icon's highlight.
function F.LetterLit(on)
	if made.letter then made.letter:Light(on) end
end

-- Returns the icon of the active tracking spell, or nil.
local function Tracked()
	for index = 1, C_Minimap.GetNumTrackingTypes() do
		local filter, info = C_Minimap.GetTrackingFilter(index), C_Minimap.GetTrackingInfo(index)
		if filter and filter.spellID and info and not issecretvalue(info.active) and info.active and not issecretvalue(info.texture) then
			return info.texture
		end
	end
	return nil
end

-- Draws the round tracking button on `holder`. Returns false if the round layout is off or has no tracking button. The
-- caller then has to draw an icon. lit: show the highlight.
function F.Track(holder, lit)
	if not F.Has("tracking") then
		if made.track then made.track:Wear(nil) end
		return false
	end
	if not made.track then
		made.track = Shy.MinimapDisc(holder)
		holder:RegisterEvent("MINIMAP_UPDATE_TRACKING")
		holder:SetScript("OnEvent", function() if F.on then F.Track(holder, made.trackLit) end end)
	end
	made.trackLit = lit
	made.track:Wear(face.disc)
	local file = Tracked()
	made.track:Icon(file or face.tracking.icon, file and face.tracking.side or face.tracking.idle)
	made.track:Light(lit)
	return true
end

-- Places the group finder's queue button (QueueStatusButton) on the ring, with a round button behind it.
-- Edit Mode replaces SetPoint on the frames it manages. SetPointBase is the original.
function F.Eye(eye)
	if not F.on then return end
	local queue, back = face.queue, made.eye
	if not queue.bare then
		if not back then
			back = CreateFrame("Frame", nil, Minimap)
			back:EnableMouse(false)
			back.disc = Shy.MinimapDisc(back)
			made.eye = back
		end
		back:SetSize(face.disc.size, face.disc.size)
		back.disc:Wear(face.disc)
		Over(back)
		F.Seat(back, queue.at, made.scale)
		back:SetShown(eye:IsShown())
	end
	local k = queue.side / eye:GetWidth()
	eye:SetScale(made.size * k)
	local x, y = Spot(queue.at)
	eye:SetPointBase("CENTER", Minimap, "CENTER", x / k, y / k)
end

-- Draws the art behind the header, for round and square maps, in looks with `minimap.plate`. It has two parts: one behind
-- the zone name and one behind the fold button. Returns the width of the second, or nil if the look has no `plate`.
--   fold          the frame it's drawn on
--   under         the frame whose top left corner is the header's
--   wide, strip   the header's width and height
-- Fields of `plate`: { look, art, ends = { left, right }, tall, box, lap }. ends, tall: as in `clock` above. box: width of
-- the part behind the fold button. lap: overlap of the two parts.
function F.Plate(fold, under, wide, strip)
	local says = UI.LookSays("minimap")
	says = says and says.plate
	local plate = made.plate
	if not says then
		if plate then
			plate.name:SetShown(false)
			plate.box:SetShown(false)
		end
		return nil
	end
	if not plate then
		plate = { name = UI.DressThree(fold, "BACKGROUND", 1), box = UI.DressThree(fold, "BACKGROUND", 1) }
		made.plate = plate
	end
	local y = (strip - says.tall) / 2
	for key, at in pairs({ name = { 0, wide - says.box + says.lap }, box = { wide - says.box, says.box } }) do
		local three = plate[key]
		three:Wear(says, says.art, says.ends[1], says.ends[2])
		three:Stand(under, at[1], y, says.tall, 1)
		three:SetWidth(at[2])
		three:SetShown(true)
	end
	return says.box
end

-- For tests.
function F.Pieces() return made end
