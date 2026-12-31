-- Draws the cooldown manager's background (the plate) under your character. Layout.lua plans where the game's frames
-- go; this file draws behind them. Names used here:
--   display   the personal resource display (health, power, a druid's mana)
--   gems      the essential cooldowns' row
--   tiles     the bottom row: utility cooldowns at the left end, stances at the right. With T.db.rowOrder on "utility" the
--             gems and the utility cooldowns swap rows
--   hand row  one row under the display for the cast bar or the swing timer. A cast replaces the swing timer. The plate
--             grows down for it, moves the bottom row with it, and shrinks back shortly after. Without the display the
--             row is under the cooldowns, the plate goes round it only, and no other row moves.
--   flap      the panel beside the plate for the tracked bars; the rib is the piece that joins them
--   bay       the space beside the plate for ShyTip's ping and marker buttons; the wing is the plate grown over it
--
-- The art is placed by coordinates from the plan, never anchored to or drawn on a Blizzard frame: the stance bar is
-- protected and the rest belong to Edit Mode. Each row is measured from what shows in it.
--
-- API (other addons call these through Shy.Console, which ShyDock.lua fills):
--   T:Cockpit() -> left, bottom, right, top   UIParent units; nil while hidden
--   T:CockpitHolds(key)   whether a piece is in the plate; the keys are in INSIDE
--   T:CockpitCast() -> side, gap   the spell icon's size and its gap to the bar; nil if the cast bar isn't in the
--                                  plate. Both are in the cast bar's units, not UIParent's
--   T:BarsHousing() -> frame       the frame behind the tracked bars; nil if they have none
--   T:StripBays() -> rest, fight   the bay (see L.Bay in Layout.lua) now, and as it will be in combat
--   T:CockpitWing(out, rider)      slides the plate out over the bay, or back in; `rider` is a frame that fades with it
-- Bus:
--   SHY_COCKPIT (up)               the plate showed, hid or moved, or the bay, cast bar size or hand row changed
--   SHY_TRACKED_HOUSING (frame)    BarsHousing's answer or the bars' scale in it changed

local ADDON, ns = ...
local T = ns.T
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local abs, max, min, floor = math.abs, math.max, math.min, math.floor

local K = {}
ns.Cockpit = K
-- Frames whose art isn't made yet. Fade makes it the first time one shows, so an unused plate costs nothing.
K.undressed = setmetatable({}, { __mode = "k" })

-- UI.Panel options, the same as the bar housing's (Housing.lua). `mini` is the look's thin border.
local HOUSING = { cap = true, facets = false, line = false, brackets = UI.BRACKET_SIZE, hud = true, mini = true }
K.HOUSING = HOUSING
local function FillIn(frame)
	return UI.LookFillIn(frame and frame.shyLook)
end
local SETTLE = 0.3
local SLACK = 3        -- how far (units) a row may be from its planned place and still count as in it
local SLIDE = 0.16     -- seconds the wing takes to slide out
local EASE = UI.MOTION.fade    -- seconds a full fade takes
local PULSE = 0.4      -- seconds a row's gold light lasts
local REST, FIGHT = 0.6, 1   -- the accent light's alpha out of combat and in combat
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }
-- The plate shows while either of these is on screen.
local HELD = { { key = "display", rect = "display" }, { key = "essential", rect = "gems" } }
local INSIDE = { display = true, essential = true, utility = true, stances = true, blades = true, cast = true, buffs = true,
	bars = true, swing = true }
local box, gems, tiles, buffs, flap, driver, pending
local plan         -- the plan the plate was last drawn from
local flapPlan     -- the plan the flap was last drawn from; tracked bars with a separate place outlive the plate
local tilesAt, gemsAt, buffsAt, stancesAt   -- the rows' last measured rects
local buffsSoon    -- K.Buffs is already queued for the next frame
local pulsing = setmetatable({}, { __mode = "k" })   -- essential item -> last known isOnActualCooldown state
local docksWas     -- at the last K.Apply: whether combo points are set to go in the plate
local casting      -- the cast bar is in the plate
local castWas      -- the cast bar's original { width, height }, to restore
local castSaid     -- signature of the cast bar's size and icon, to detect changes
local wing, slider -- the wing's background, and the frame that runs its slide
local wingWant, wingNow, wingSpan = 0, 0, 0   -- the wing's target width, its width now, and its last full width
local wingRider    -- frame that fades with the wing
local wingOut = false   -- the wing is open or opening
local bayWas, bayGen = {}, 0   -- the bay's last geometry, and a counter that goes up when it changes
local rowsWas      -- signature of what the gems and tiles rows showed at the last draw
-- The plate glides to a new shape. `drawn` is its rect on screen now; K.rect is the target. The hand row opens fast,
-- because the cast bar shows at once. It closes CAST_HOLD after a cast ends, so back-to-back casts keep it open.
local GLIDE = 0.22
-- An interrupted cast keeps it open for CAST_STOPPED: the bar stays that long before it fades (HoldFadeOutAnim).
local CAST_OPEN, CAST_CLOSE, CAST_HOLD, CAST_STOPPED = 0.1, 0.2, 0.35, 1
local castEnded   -- GetTime() when the last cast ended, while the row is still held open
local castHold = CAST_HOLD   -- how long the row is held open after the last cast, in seconds
local drawn, glide, glider
local shapedTo     -- the rect the plate was last sent to: K.rect, or one round the hand row only
local later        -- the layout shows the essential cooldowns only in combat
local fighting = false

local rowsByKey
local function Rows()
	if not rowsByKey then
		rowsByKey = {}
		for _, def in ipairs(ns.Layout.ROWS) do rowsByKey[def.key] = def end
	end
	return rowsByKey
end

local function Present(c)
	if c.present then return c.present end
	local _, now = ns.Layout.Plan()
	return ns.Layout.Present(now)
end

-- Whether the plate should show. nil: the rect is secret or nothing shows, so keep the current state. The rect isn't
-- compared with the plan: a piece dragged off is in ns.char.loose, and one still in place may be moved a frame later.
local function Held(c)
	local rows = Rows()
	local present = Present(c)
	for _, def in ipairs(HELD) do
		if not ns.char.loose[def.key] then
			local l = ns.Layout.RowRect(rows[def.key])
			if l == false then return nil end
			if l then return true end
		end
	end
	-- Both can be missing on purpose: taken out, a role layout without the display, or gems that only show in combat.
	-- Then any other row in the plan is enough. If none of it is on screen, Draw hides the plate anyway.
	local loose = ns.char.loose
	local noDisplay = loose.display or not present.display
	local noGems = loose.essential or not present.gems or ns.Layout.CombatOnly("essential")
	if noDisplay and noGems then
		return (present.utility and not loose.utility) or (present.stances and not loose.stances) or (present.buffs and not loose.buffs)
			or present.swing or false
	end
	return nil
end

-- Fades

local eases = {}   -- frame -> target alpha
local easer       -- the driver; runs only while something fades

local function Easing(elapsed)
	local any = false
	for frame, target in pairs(eases) do
		local now = frame:GetAlpha()
		local step = elapsed / EASE
		if now < target then now = min(target, now + step) else now = max(target, now - step) end
		frame:SetAlpha(now)
		if now == target then eases[frame] = nil else any = true end
	end
	return any
end

local function Drift(frame, target)
	eases[frame] = target
	if easer then easer:Wake() else easer = Shy.Driver(CreateFrame("Frame"), "dock: cockpit fades", Easing) end
end

-- Places a frame or region at a plan rect (x is from the screen's center). Skips the call when nothing changed, so
-- anything placed here must not be moved anywhere else.
local placedAt = setmetatable({}, { __mode = "k" })   -- frame -> { x, y, w, h } last set
local function Place(frame, rect)
	local x, y = UIParent:GetWidth() / 2 + rect[1], rect[2]
	local w, h = max(1, rect[3] - rect[1]), max(1, rect[4] - rect[2])
	local at = placedAt[frame]
	if at and at[1] == x and at[2] == y and at[3] == w and at[4] == h then return end
	if not at then
		at = {}
		placedAt[frame] = at
	end
	at[1], at[2], at[3], at[4] = x, y, w, h
	frame:ClearAllPoints()
	frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
	frame:SetSize(w, h)
end

-- Fades a frame in, or hides it at once.
local function Fade(frame, on)
	if on then
		if not frame:IsShown() then
			if K.undressed[frame] then K.Dress(frame) end
			frame:SetAlpha(0)
			Drift(frame, 1)
			frame:Show()
		end
	else
		eases[frame] = nil
		frame:SetAlpha(1)
		frame:Hide()
	end
end

local function Seat(frame, rect)
	Place(frame, rect)
	Fade(frame, true)
end

-- The cast bar

-- Sizes the cast bar from plan `c`, or restores its original size (nil). Blizzard sizes it only in SetLook, so this
-- also runs after each SetLook. Skipped while the bar is protected in combat; PLAYER_REGEN_ENABLED does it then.
local function SizeCast(c)
	local bar = PlayerCastingBarFrame
	if not bar or (bar:IsProtected() and InCombatLockdown()) then return end
	if c then
		-- The plan is in UIParent units; SetSize takes the bar's units.
		local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local width, height = c.castWidth / scale, c.castHeight / scale
		if not castWas then castWas = { bar:GetWidth(), bar:GetHeight() } end
		if abs(bar:GetWidth() - width) > 0.01 or abs(bar:GetHeight() - height) > 0.01 then bar:SetSize(width, height) end
	elseif castWas then
		bar:SetSize(castWas[1], castWas[2])
		castWas = nil
		-- Its place depends on its width, so place it again.
		local adopted = Shy.HUD.Adopted(bar)
		if adopted then Shy.HUD.Apply(adopted) end
	end
end

-- Takes the cast bar into plan `c`, or releases it (nil: the plate is hidden). Returns true when CockpitCast's answer
-- or the bar's size changed.
local function Cast(c)
	casting = c ~= nil and PlayerCastingBarFrame ~= nil and ns.Layout.WasSeated("cast") and not ns.char.loose.cast
	SizeCast(casting and c or nil)
	local said = casting and table.concat({ c.castSide, c.castGap, c.castWidth, c.castHeight, c.castIn }, " ") or false
	if said == castSaid then return false end
	castSaid = said
	return true
end

-- The personal resource display

-- Under its two bars the display can show a druid's mana in form (AlternatePowerBar) and combo points
-- (ClassFrameContainer). The plan has room for the mana bar (altH). The combo points would cover the gems, so they
-- stay hidden while the display is in the plate, and follow Edit Mode's settings again after.
local EXTRAS = { "ClassFrameContainer" }
local bare = false   -- the display is in the plate

local function Strip()
	if not bare then return end
	local display = PersonalResourceDisplayFrame
	for _, key in ipairs(EXTRAS) do
		if display[key]:IsShown() then display[key]:Hide() end
	end
end

-- The game leaves at least 4 units between the display's bars. In the plate the gap is Layout.lua's BARS.gap, so the
-- bars and the display's height are set again after the game does it (Redisplay).
local function Tighten()
	if not bare then return end
	local display = PersonalResourceDisplayFrame
	-- The plan's gap is a whole number of pixels. Convert it to the display's units.
	local seam = ns.Layout.BARS.gap
	if plan and plan.scales.display then seam = plan.m.seam / plan.scales.display end
	local health, power, alt = display.HealthBarsContainer, display.PowerBar, display.AlternatePowerBar
	local healthH, powerH, altH = health:GetHeight(), power:GetHeight(), alt:GetHeight()
	local altShown = alt:IsShown()
	if issecretvalue(healthH) or issecretvalue(powerH) or issecretvalue(altH) or issecretvalue(altShown) then return end
	local hideHealth, hidePower = display.hideHealth == true, display.hidePower == true
	local height, over = 0, nil
	if not hideHealth then
		height, over = healthH, health
	end
	if not hidePower then
		if over then
			power:ClearAllPoints()
			power:SetPoint("TOP", over, "BOTTOM", 0, -seam)
			height = height + seam
		end
		height, over = height + powerH, power
	end
	if altShown then
		if over then
			alt:ClearAllPoints()
			alt:SetPoint("TOP", over, "BOTTOM", 0, -seam)
			height = height + seam
		end
		height = height + altH
	end
	display:SetHeight(max(height, 15))
end

local function Bare(on)
	local display = PersonalResourceDisplayFrame
	if not display or bare == on then return end
	bare = on
	if on then
		Strip()
	else
		display.ClassFrameContainer:SetShown(not display.hideClassInfo and display:GetClassFrameInfo() ~= nil)
		display.AlternatePowerBar:SetShown(not display.hideAltPower and display:HasAlternatePowerBar() == true)
	end
	-- Before the display's first setup nothing else calls these. On release they restore the game's anchors and height.
	display:UpdatePowerBarAnchor()
	display:UpdateAdditionalBarAnchors()
	display:UpdateFrameHeight()
	Tighten()
end

-- The plate and its rows

-- Fires SHY_COCKPIT, but only if something listeners read differs from the last time it fired.
local told = {}
local function Tell(changed)
	if not changed then return end
	local r, p = K.rect, plan
	local hand = p and p.hand and p.hand.bars
	local now = told.now or {}
	now[1], now[2], now[3], now[4] = r ~= nil, r and r[1] or 0, r and r[2] or 0, r and r[3] or 0
	now[5], now[6], now[7] = r and r[4] or 0, bayGen, castSaid or false
	now[8], now[9], now[10] = p and p.casting or false, p and p.swinging or false, hand and #hand or 0
	now[11], now[12] = p and p.scale or 0, p and p.barsSide or false
	local was = told.was
	if was then
		local same = true
		for i = 1, 12 do
			if was[i] ~= now[i] then
				same = false
				break
			end
		end
		if same then return end
	end
	told.was, told.now = now, was
	Shy:Fire("SHY_COCKPIT", r ~= nil)
end

-- Fires SHY_TRACKED_HOUSING when T:BarsHousing's answer changes, or the bars' size in pixels does. ShySkin needs the
-- second to draw their borders on whole pixels.
function K.Housed()
	local now = T:BarsHousing()
	local c = now and flapPlan
	local pixels = c and c.ppu and c.scales and c.scales.bars and c.ppu * c.scales.bars or nil
	if now == K.housed and pixels == K.housedAt then return end
	K.housed, K.housedAt = now, pixels
	Shy:Fire("SHY_TRACKED_HOUSING", now)
end

-- Hides the plate and gives the game's frames back. `keep` leaves the flap up, for tracked bars with a separate place.
local function Down(keep)
	local had = K.rect ~= nil
	K.rect, plan, drawn, glide, rowsWas, shapedTo = nil, nil, nil, nil, nil, nil
	wipe(bayWas)
	bayGen = 0
	glider:Hide()
	box:Hide()
	box.shyBlock:Hide()
	box.shyCast:Hide()
	for _, area in ipairs({ gems, tiles, buffs }) do Fade(area, false) end
	gemsAt, tilesAt, buffsAt = nil, nil, nil
	if not keep then
		Fade(flap, false)
		flapPlan = nil
	end
	K.Housed()
	Bare(false)
	local cast = Cast(nil)
	Tell(had or cast)
	if ns.Fight then ns.Fight.Lay() end
end

-- The rect round what shows of "utility" or "stances", in plan units with a margin. nil when nothing shows or it was
-- moved elsewhere. When the rect is secret: `last`, or the planned rect.
local function TileSlot(c, key, last)
	if ns.char.loose[key] then return nil end
	local middle, pad = UIParent:GetWidth() / 2, c.m.slot
	-- The planned top of the row.
	local band = (key == "stances" and c.swapped) and c.row + c.m.tile or c.rects.tiles[4] - pad
	local low, high = c.row, band
	if key == "utility" and c.swapped then low = c.rects.utility[2] end
	local l, b, r, t = ns.Layout.RowRect(Rows()[key])
	if l == false then
		local planned = c.rects[key]
		return last or (planned and { planned[1] - pad, planned[2] - pad, planned[3] + pad, planned[4] + pad })
	end
	if not (l and t > low + SLACK and b < high - SLACK) then return nil end
	return { l - middle - pad, b - pad, r - middle + pad, t + pad }
end

-- The same for the tracked buffs' row. When the rect is secret: the last one.
local function BuffSlot(c)
	if ns.char.loose.buffs then return nil end
	local l, b, r, t = ns.Layout.RowRect(Rows().buffs)
	if l == false then return buffsAt end
	if not l then return nil end
	local middle = UIParent:GetWidth() / 2
	if abs(b - c.buffs) > SLACK or r - middle > c.buffsRight + SLACK then return nil end
	local pad = c.m.slot
	return { l - middle - pad, b - pad, r - middle + pad, t + pad }
end

local Flap

-- The game reserves a place in the column for every tracked bar, shown or hidden (includeAsLayoutChildWhenHidden in
-- CooldownViewer.xml), which leaves holes. Stack moves the shown bars into the first places, using the anchors the
-- game gave, so the spacing doesn't change. Only the items' anchors are set: writing to or hooking the viewer taints
-- it. The game's next layout undoes this; PollBars notices through `at` and stacks them again.
local stack = {
	places = {},                                  -- place -> { point, to, relativePoint, x, y } as the game set it
	stood = setmetatable({}, { __mode = "k" }),   -- item -> the place Stack last put it in
	up = {},                                      -- the shown bars, in the column's order
	at = nil,                                     -- checksum of the shown bars' offsets after Stack
	order = function(a, b) return a.layoutIndex < b.layoutIndex end,
}

local function Stack(pool)
	local places, stood, up = stack.places, stack.stood, stack.up
	local n = 0
	stack.at = nil
	for item in pool:EnumerateActive() do
		if issecretvalue(item) then return end
		local index, shown = item.layoutIndex, item:IsShown()
		if issecretvalue(index) or issecretvalue(shown) or type(index) ~= "number" then return end
		local point, to, relativePoint, x, y = item:GetPoint(1)
		if issecretvalue(point) or issecretvalue(x) or issecretvalue(y) or point == nil then return end
		-- Not where Stack left it: the game has laid out the column again, and this is the game's anchor for `index`.
		local mine = places[stood[item] or 0]
		if not (mine and mine[1] == point and mine[2] == to and mine[3] == relativePoint
			and abs(mine[4] - x) < 0.01 and abs(mine[5] - y) < 0.01) then
			stood[item] = nil
			local place = places[index]
			if not place then
				place = {}
				places[index] = place
			end
			place[1], place[2], place[3], place[4], place[5] = point, to, relativePoint, x, y
		end
		if shown then
			n = n + 1
			up[n] = item
		end
	end
	for i = #up, n + 1, -1 do up[i] = nil end
	table.sort(up, stack.order)
	local at = 0
	for k = 1, n do
		local item, place = up[k], places[k]
		if place and (stood[item] or item.layoutIndex) ~= k then
			item:ClearAllPoints()
			item:SetPoint(place[1], place[2], place[3], place[4], place[5])
			stood[item] = k
		end
		local _, _, _, x, y = item:GetPoint(1)
		at = at + 2 * x + y
	end
	stack.at = at
end

-- Scales the tracked bars (30x220 in the template) to the health bar's height and sets their width: the plan's, or
-- c.barsWidth when they have a separate place. Only the items are scaled: writing iconScale or barWidthScale onto
-- BuffBarCooldownViewer taints its aura map.
local function FitItems(c)
	local viewer = BuffBarCooldownViewer
	local want = ns.Layout.TRACKED
	if not (viewer and want) then return end
	local width = (viewer.baseBarWidth or 220) * want.width
	if c and c.barsWidth and c.m and c.m.barW > 0 then width = width * c.barsWidth / c.m.barW end
	local pool = viewer.itemFramePool
	if not (pool and pool.EnumerateActive) then return end
	for item in pool:EnumerateActive() do
		if item.Bar and not issecretvalue(item) then
			item:SetScale(want.icon)
			item:SetWidth(width)
		end
	end
	Stack(pool)
end

-- Call when a tracked buff or bar shows or hides. Redoes only the buffs' row and the flap, next frame. Runs all
-- through combat, so it must stay cheap.
function K.Buffs()
	if buffsSoon then return end
	buffsSoon = true
	C_Timer.After(0, function()
		buffsSoon = nil
		if K.rect and plan then
			if InCombatLockdown() then K.owed = true end
			FitItems(plan)
			buffsAt = BuffSlot(plan)
			if buffsAt then Seat(buffs, buffsAt) else Fade(buffs, false) end
			Flap(plan)
			if ns.Move then ns.Move.Touch() end
		elseif flapPlan and flapPlan.barsApart then
			-- The plate is hidden, but the bars have a separate place.
			if InCombatLockdown() then K.owed = true end
			FitItems(flapPlan)
			Flap(flapPlan)
			if ns.Move then ns.Move.Touch() end
		end
	end)
end

-- Work done inside a post-hook of the cooldown viewers can run from their UNIT_AURA code and taint their aura map
-- (RegisterAuraInstanceIDItemFrame). So hooks and events only wake a poll (PollDisplay), which runs every frame for
-- LOOK.seconds. That's long enough: the game lays these frames out within a frame or two.
local LOOK = { seconds = 0.3, EVENTS = { "PLAYER_TARGET_CHANGED", "UNIT_DISPLAYPOWER", "UPDATE_SHAPESHIFT_FORM",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" } }
-- The display's state as last polled: `seen` and the values DisplayNow returns.
local display = { seen = false }

-- The display's height (in thousandths), and whether its mana bar and class bar show. nil while hidden or secret.
local function DisplayNow()
	local d = PersonalResourceDisplayFrame
	if not d then return nil end
	local up = d:IsShown()
	if issecretvalue(up) or not up then return nil end
	local h = d:GetHeight()
	if issecretvalue(h) then return nil end
	local alt = d.AlternatePowerBar and d.AlternatePowerBar:IsShown()
	local cls = d.ClassFrameContainer and d.ClassFrameContainer:IsShown()
	if issecretvalue(alt) or issecretvalue(cls) then return nil end
	return floor((h or 0) * 1000 + 0.5), alt and true or false, cls and true or false
end

local function Redisplay()
	Strip()
	Tighten()
	K.Touch()
	if ns.Move then ns.Move.Touch() end
end

-- Calls K.Buffs when a different set of tracked bars shows, or when the game has laid the column out again and undone
-- Stack. Polled because the bars can't have scripts: in combat the game shows and hides them with a secret value,
-- which it refuses to do on a frame with an addon's script.
local barsSeen = 0   -- the bars shown at the last poll, one bit per layoutIndex
local function PollBars()
	local viewer = BuffBarCooldownViewer
	local pool = viewer and viewer.itemFramePool
	if not (pool and pool.EnumerateActive and (flapPlan or plan)) then return end
	local seen, at = 0, stack.at and 0 or nil
	for item in pool:EnumerateActive() do
		if issecretvalue(item) then return end
		local shown = item:IsShown()
		if issecretvalue(shown) then return end
		if shown then
			-- By layoutIndex, because the pool's order changes.
			seen = seen + 2 ^ min(40, tonumber(item.layoutIndex) or 0)
			if at then
				local _, _, _, x, y = item:GetPoint(1)
				if issecretvalue(x) or issecretvalue(y) or x == nil then at = nil else at = at + 2 * x + y end
			end
		end
	end
	local moved = at ~= nil and abs(at - stack.at) > 0.01
	if seen ~= barsSeen or moved then
		barsSeen = seen
		if moved then stack.at = at end   -- so one move calls K.Buffs only once
		K.Buffs()
	end
end

local function PollDisplay()
	PollBars()
	local h, alt, cls = DisplayNow()
	if h == nil then return end
	local was = display.seen
	if was and display.h == h and display.alt == alt and display.cls == cls then return end
	display.seen, display.h, display.alt, display.cls = true, h, alt, cls
	if was then C_Timer.After(0, Redisplay) end
end

-- The wing: the plate grown sideways over the bay. K.rect stays the plate without it.

-- Puts the wing at the plate's `side` end, with its groove where it meets the plate. `pixel` is one screen pixel.
local function WingSide(side, pixel)
	if wing.side == side and wing.pixel == pixel then return end
	wing.side, wing.pixel = side, pixel
	local left = side == "left"
	wing:ClearAllPoints()
	local inset = FillIn(box)
	wing:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and inset or -inset, -inset)
	wing:SetPoint(left and "BOTTOMLEFT" or "BOTTOMRIGHT", left and inset or -inset, inset)
	wing.groove:ClearAllPoints()
	wing.groove:SetWidth(pixel)
	wing.groove:SetPoint(left and "TOPRIGHT" or "TOPLEFT")
	wing.groove:SetPoint(left and "BOTTOMRIGHT" or "BOTTOMLEFT")
	wing.lip:ClearAllPoints()
	wing.lip:SetWidth(pixel)
	wing.lip:SetPoint(left and "TOPRIGHT" or "TOPLEFT", left and -pixel or pixel, 0)
	wing.lip:SetPoint(left and "BOTTOMRIGHT" or "BOTTOMLEFT", left and -pixel or pixel, 0)
end

local function Grow()
	local r, bay = drawn or K.rect, plan and plan.strip
	if r and bay then
		WingSide(bay.side, 1 / (plan.ppu or 1))
		local left = bay.side == "left" and r[1] - wingNow or r[1]
		Place(box, { left, r[2], left + r[3] - r[1] + wingNow, r[4] })
		wing:SetShown(wingNow > 0)
		wing:SetWidth(max(1, wingNow))
	end
	if wingRider then wingRider:SetAlpha(wingSpan > 0 and wingNow / wingSpan or 1) end
end

local function Slide(self, elapsed)
	local step = wingSpan * elapsed / SLIDE
	if wingNow < wingWant then wingNow = min(wingWant, wingNow + step) else wingNow = max(wingWant, wingNow - step) end
	Grow()
	if wingNow == wingWant then self:Hide() end
end

local function Gliding(self, elapsed)
	glide.t = min(1, glide.t + elapsed / glide.span)
	local eased = 1 - (1 - glide.t) ^ 3   -- fast at first, then slowing
	for i = 1, 4 do drawn[i] = glide.from[i] + (glide.to[i] - glide.from[i]) * eased end
	if glide.t >= 1 then
		glide = nil
		self:Hide()
	end
	Grow()
end

-- Moves the plate to rect `r`: at once if `still`, else gliding over `span` seconds (nil: GLIDE).
local function Shape(r, still, span)
	if still or not drawn then
		drawn, glide = { r[1], r[2], r[3], r[4] }, nil
		glider:Hide()
	else
		glide = { from = { drawn[1], drawn[2], drawn[3], drawn[4] }, to = { r[1], r[2], r[3], r[4] }, t = 0, span = span or GLIDE }
		glider:Show()
	end
	Grow()
end

-- Sets the wing's target from the current plan. Called after every draw, because combat can change the bay while the
-- wing is out.
local function Reach()
	local bay = plan and plan.strip
	wingWant = (wingOut and bay) and bay.width or 0
	if wingWant > 0 then wingSpan = wingWant end
	Grow()
	slider:SetShown(wingNow ~= wingWant)
end

function T:CockpitWing(out, rider)
	wingOut = out and true or false
	wingRider = wingOut and rider or nil
	Reach()
end

-- Returns the bay twice: as it is now, and as it will be in combat, which can start while the buttons are out. Each is
-- { side, left, bottom, width, height, cell, at } in UIParent units. `at` lists each button's top left corner, pings
-- first, then markers. Both lists are offsets from the first bay's top left (x to the right, y down). nil while the
-- plate is hidden.
function T:StripBays()
	if not (K.rect and plan and plan.strip) then return nil end
	local middle = UIParent:GetWidth() / 2
	local rest = plan.strip
	local function Out(bay)
		local out = { side = bay.side, left = bay.left + middle, bottom = bay.bottom, width = bay.width, height = bay.height,
			cell = bay.cell, at = {} }
		local dx, dy = bay.left - rest.left, (rest.bottom + rest.height) - (bay.bottom + bay.height)
		for i, at in ipairs(bay.at) do out.at[i] = { at[1] + dx, at[2] + dy } end
		return out
	end
	local _, now = ns.Layout.Plan()
	return Out(rest), Out(ns.Layout.Fighting(now).strip)
end

-- Draws the flap at the plan's barsWing rect, as tall as the bars that show, and the rib that joins it to the plate.
-- In role layouts the bars have a separate place (c.barsApart): no rib, and the flap grows from one fixed edge
-- (c.barsGrow). Returns whether the flap shows; true when that's secret.
function Flap(c)
	local r = T.db.cockpitPlate and c.rects.barsWing or nil
	flapPlan = r and c or nil
	K.Housed()
	if not r or ns.char.loose.bars then
		Fade(flap, false)
		return false
	end
	local l, b, _, t = ns.Layout.RowRect(Rows().bars)
	if l == false then return true end   -- secret: leave it as it is
	if not l then
		Fade(flap, false)
		return false
	end
	-- The bottom follows the shown bars, so hidden ones leave no empty space.
	local pixel = 1 / (c.ppu or 1)
	local function Snap(v) return floor(v / pixel + 0.5) * pixel end
	-- barsPad is larger than the plate's padding when the look has a thick frame (Console.BarsPad).
	local pad = c.barsPad or c.m.pad
	local top = Snap(t + pad)
	local bottom = Snap(b - pad)
	local least = c.m.barH + 2 * pad
	if c.barsApart and c.barsGrow == "down" then
		-- The top edge stays put and the bars grow down.
		top = r[4]
		bottom = min(bottom, top - least)
	elseif c.barsApart then
		bottom = r[2]
		top = max(top, bottom + least)
	elseif top < bottom + pad then
		top = bottom + c.m.barH + 2 * pad
	end
	Seat(flap, { r[1], bottom, r[3], top })
	local rib, box = c.rects.rib, c.rects.box
	if rib and box then
		-- The rib is only as tall as the plate and flap overlap.
		local foot, head = max(bottom, box[2]), min(top, box[4])
		if head < foot then
			foot, head = min(top, box[4]), min(top, box[4]) + c.m.barH
		end
		Place(flap.rib, { rib[1], foot, rib[3], head })
		flap.rib:Show()
	else
		flap.rib:Hide()
	end
	return true
end

-- The look's accent light is brighter in combat.
local function SetFrameLight(f, strength, quiet)
	local h = f and f.shyLook
	if not h then return end
	if h.light then
		if quiet then h.light:SetAlpha(strength) else Drift(h.light, strength) end
	end
	if h.halo then
		if quiet then h.halo:SetAlpha(strength) else Drift(h.halo, strength) end
	end
end
local function LightStrength(quiet)
	local strength = fighting and FIGHT or REST
	SetFrameLight(box, strength, quiet)
	SetFrameLight(flap, strength, quiet)
end

-- Flashes a light round a row: gold (no `color`) when an essential cooldown is ready, or `color` when the row appeared
-- or got bigger.
function K.Pulse(slot, color)
	if not (K.rect and slot and slot:IsShown()) then return end
	local lit = slot.lit
	if not lit then
		lit = slot:CreateTexture(nil, "OVERLAY")
		lit:SetPoint("TOPLEFT", -2, 2)
		lit:SetPoint("BOTTOMRIGHT", 2, -2)
		lit:SetTexture(Skin.GLOW)
		lit:SetTextureSliceMargins(Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE, Skin.GLOW_SLICE)
		lit:SetBlendMode("ADD")
		lit:SetAlpha(0)
		lit.fade = lit:CreateAnimationGroup()
		local alpha = lit.fade:CreateAnimation("Alpha")
		alpha:SetFromAlpha(0.85)
		alpha:SetToAlpha(0)
		alpha:SetDuration(PULSE)
		alpha:SetSmoothing("OUT")
		lit.fade:SetScript("OnFinished", function() lit:SetAlpha(0) end)
		slot.lit = lit
	end
	UI.Tint(lit, color or UI.colors.alert, 1)
	lit.fade:Stop()
	lit.fade:Play()
end

-- Pulses the gems when an essential cooldown ends, unless an alert already lights that icon. isOnActualCooldown leaves
-- out the global cooldown. Read on SPELL_UPDATE_COOLDOWN, because the game's items can't have an addon's scripts.
local function CheckItemCooldown(item, notify)
	if issecretvalue(item) then return end
	local real = item.isOnActualCooldown
	if issecretvalue(real) then return end
	local on = real and true or false
	local was = pulsing[item]
	pulsing[item] = on
	if notify and was == true and not on and gemsAt then
		local alerts = Shy.Alerts
		if alerts and alerts.Lights and alerts.Lights(item) then return end
		K.Pulse(gems)
	end
end

local function PulseEssential(notify)
	local essential = EssentialCooldownViewer
	if not essential then return end
	if essential.itemFramePool and essential.itemFramePool.EnumerateActive then
		for item in essential.itemFramePool:EnumerateActive() do CheckItemCooldown(item, notify) end
	elseif essential.items then
		for _, item in ipairs(essential.items) do CheckItemCooldown(item, notify) end
	end
end

-- The block: one metal frame round the display's bars and the hand row, with thin lines in the gaps between them.
local SEAM_ALPHA = UI.RULE.line

-- Places frame `b` at `rect` and draws the thin lines (`lines` is a list of rects; b.seams is the texture pool).
local function Framed(b, rect, lines)
	Place(b, rect)
	b:Show()
	for i, line in ipairs(lines) do
		local t = b.seams[i]
		if not t then
			t = b:CreateTexture(nil, "BORDER", nil, 1)
			b.seams[i] = t
		end
		Theme.Paint(t, Theme.skin.metal, SEAM_ALPHA)
		Place(t, line)
		t:Show()
	end
	for i = #lines + 1, #b.seams do b.seams[i]:Hide() end
end

-- Whether the cast bar's row is drawn. Swing.lua can hold the row open for a whole fight without a cast. With health and
-- power on the plate that leaves an empty row. Without them the row's plate would be empty, so it needs a cast.
local function CastUp(c, present)
	if not (casting and c.casting) then return false end
	return (present.display and not ns.char.loose.display) or ns.Layout.Casting(true)
end

-- Draws the block, with the hand row joined to it while that's open. In the row a line separates the icon from its bar,
-- and one weapon's bar from the other's. Without the display those lines are in a separate frame (box.shyCast). It only
-- has a steel edge in a look with the game's art, where the plate has none round the row, and with the plate off.
-- plated: whether the plate can show. The block is part of it then, so they fade together.
local function Block(c, present, plated)
	local b, own = box.shyBlock, box.shyCast
	local host = plated and box or UIParent
	if b:GetParent() ~= host then
		b:SetParent(host)
		b:SetFrameStrata(box:GetFrameStrata())
		b:SetFrameLevel(box:GetFrameLevel() + 1)
	end
	local d = present.display and not ns.char.loose.display and c.rects.display or nil
	local m = c.m
	local F, seam = m.frame, m.seam
	local castUp = CastUp(c, present)
	local rowUp = (castUp or (c.swinging and c.hand ~= nil)) and c.rects.cast ~= nil
	local joined = rowUp and c.castIn == "block" and d ~= nil
	local function RowLines(lines)
		if castUp then
			lines[#lines + 1] = { c.castLeft - c.castGap, c.cast, c.castLeft, c.cast + c.castHeight }
		else
			for _, line in ipairs(c.hand.seams) do lines[#lines + 1] = line end
		end
	end
	if rowUp and not joined then
		local lines = {}
		RowLines(lines)
		local fresh = not own:IsShown()
		Framed(own, c.rects.cast, lines)
		own.frame:SetShown(UI.LookGameArt() or not plated)
		-- Fade in while the plate glides open.
		if fresh then
			own:SetAlpha(0)
			Drift(own, 1)
		end
	else
		eases[own] = nil
		own:SetAlpha(1)
		own:Hide()
	end
	if not d then
		b:Hide()
		return
	end
	local foot = d[2]
	if joined then foot = c.cast end
	local lines = {}
	local y = d[4] - m.health
	lines[#lines + 1] = { d[1], y - seam, d[3], y }
	y = y - seam - m.power
	if d[2] < y - seam / 2 then lines[#lines + 1] = { d[1], y - seam, d[3], y } end
	if joined then
		local top = c.cast + c.castHeight
		lines[#lines + 1] = { d[1], top, d[3], top + seam }
		RowLines(lines)
	end
	Framed(b, { d[1] - F, foot - F, d[3] + F, d[4] + F }, lines)
end

-- Returns the plan rects of the display's power bar and of a druid's mana bar (nil if none). nil when the display isn't
-- in the plate, or shows only one of its two bars: they aren't at the planned places then.
function K.PowerRects()
	local c, display = plan, PersonalResourceDisplayFrame
	local d = c and c.rects.display
	if not (d and display and K.rect and box and box.shyBlock:IsShown()) then return nil end
	if display.hideHealth == true or display.hidePower == true then return nil end
	local m = c.m
	local top = d[4] - m.health - m.seam
	local foot = top - m.power
	local mana = d[2] < foot - m.seam / 2 and { d[1], d[2], d[3], foot - m.seam } or nil
	return { d[1], foot, d[3], top }, mana
end
K.Place = Place

-- Draws everything from plan `c`.
local function Draw(c)
	local middle = UIParent:GetWidth() / 2
	local r = c.rects.box
	local was = K.rect
	local changed = not (was and was[1] == r[1] and was[2] == r[2] and was[3] == r[3] and was[4] == r[4])
	local present = Present(c)
	local span
	local opened, wasOpen = c.casting or c.swinging or false, plan ~= nil and (plan.casting or plan.swinging) or false
	if plan ~= nil and opened ~= wasOpen then span = opened and CAST_OPEN or CAST_CLOSE end
	-- The hand row changed between swing timer and cast, or between one weapon and two. The plate's rect can stay the
	-- same then, but listeners (Swing.lua) still need to know.
	local handed = plan ~= nil and ((plan.casting or false) ~= (c.casting or false) or (plan.swinging or false) ~= (c.swinging or false)
		or #(plan.hand and plan.hand.bars or "") ~= #(c.hand and c.hand.bars or ""))
	-- Listeners place things by the plate's scale and the tracked bars' side, so tell them even if the rect is the same.
	local dressed = plan ~= nil and (plan.scale ~= c.scale or plan.barsSide ~= c.barsSide)
	plan = c
	if changed then K.rect = { r[1], r[2], r[3], r[4] } end
	Bare(present.display and not ns.char.loose.display)
	-- With the plate switched off it still shows behind the ping and marker buttons while those are out.
	local plated = T.db.cockpitPlate or wingOut
	Block(c, present, plated)
	if ns.Fight then ns.Fight.Lay() end
	-- The gems' row is measured. The planned rect is used while the row is hidden (unless it only shows in combat) and
	-- while it's taken out, to mark its empty place.
	local rows = Rows()
	local l, b, rr, t = nil, nil, nil, nil
	if present.gems and not ns.char.loose.essential then l, b, rr, t = ns.Layout.RowRect(rows.essential) end
	if not present.gems or (l == nil and later) then
		Fade(gems, false)
		gemsAt = nil
	else
		local slot = c.rects.gems
		local pad = c.gems - slot[2]
		if l then slot = { l - middle - pad, b - pad, rr - middle + pad, t + pad } end
		Seat(gems, slot)
		gemsAt = slot
	end
	tilesAt = TileSlot(c, "utility", tilesAt)
	if tilesAt then Seat(tiles, tilesAt) else Fade(tiles, false) end
	-- The stance bar gets no slot frame, because it's protected: it can't follow the plate in combat, and a slot would
	-- show the gap. In a bare plan (Bare in Layout.lua) it sits on the action bars and isn't part of the plate.
	stancesAt = present.stances and TileSlot(c, "stances", stancesAt) or nil
	-- Flash a row that appeared (combat started) or got bigger (you learned a spell).
	local grown = { gems = gemsAt and gemsAt[3] - gemsAt[1] or 0, tall = gemsAt and gemsAt[4] - gemsAt[2] or 0,
		tiles = tilesAt and tilesAt[3] - tilesAt[1] or 0 }
	if rowsWas then
		if grown.gems > rowsWas.gems + 1 or grown.tall > rowsWas.tall + 1 then K.Pulse(gems, Theme.Accent) end
		if grown.tiles > rowsWas.tiles + 1 then K.Pulse(tiles, Theme.Accent) end
	end
	rowsWas = grown
	K.blades = c.rects.blades ~= nil   -- ShyRogue draws them
	buffsAt = BuffSlot(c)
	if buffsAt then Seat(buffs, buffsAt) else Fade(buffs, false) end
	FitItems(c)
	local flapUp = Flap(c)
	-- With health and power, joined tracked bars or the ping strip on it, the plate is drawn at the planned rect. Otherwise
	-- it goes round the hand row only: the look's edge right round it, as round a unit frame's bars. The other rows are
	-- icons with a border each and get no plate, so with the hand row closed the plate is hidden.
	local whole = (flapUp and not c.barsApart) or wingOut or (present.display and not ns.char.loose.display)
	local rowUp = (CastUp(c, present) or (c.swinging and c.hand ~= nil)) and c.rects.cast ~= nil
	-- While it fades out the plate keeps its last shape.
	local shape = whole and r or shapedTo or r
	if whole and c.held then
		local out = c.m.pad - c.rim
		shape = { r[1], r[2] - out, r[3], r[4] + out }
	end
	if not whole and rowUp then
		-- The row's rect includes F on every side.
		local row, F = c.rects.cast, c.m.frame
		local pl, pt, pr, pb = UI.LookHug(box.shyLook, UI.Per(box))
		shape = { row[1] + F - pl, row[2] + F - pb, row[3] - F + pr, row[4] - F + pt }
	end
	local to = shapedTo
	if not (to and to[1] == shape[1] and to[2] == shape[2] and to[3] == shape[3] and to[4] == shape[4]) then
		shapedTo = { shape[1], shape[2], shape[3], shape[4] }
		Shape(shape, not box:IsShown(), span)
	end
	Fade(box, plated and (whole or rowUp))
	local bay = c.strip
	local bayChanged = bayWas[1] ~= bay.side or bayWas[2] ~= bay.left or bayWas[3] ~= bay.bottom
		or bayWas[4] ~= bay.width or bayWas[5] ~= bay.height or bayWas[6] ~= bay.cell or bayWas[7] ~= bay.rows
	if bayChanged then
		bayGen = bayGen + 1
		bayWas[1], bayWas[2], bayWas[3], bayWas[4], bayWas[5], bayWas[6], bayWas[7] =
			bay.side, bay.left, bay.bottom, bay.width, bay.height, bay.cell, bay.rows
	end
	Reach()
	local cast = Cast(c)
	Tell(cast or handed or changed or dressed or bayChanged)
end

-- Draws the flap while the plate is hidden. Only for tracked bars with a separate place, which can show out of combat;
-- a flap beside the plate hides with it.
local function Apart(c)
	if c and c.barsApart then
		FitItems(c)
		Flap(c)
	else
		Fade(flap, false)
		flapPlan = nil
		K.Housed()
	end
end

-- Measures the screen and redraws. `now` and `c` are the plan's inputs and the plan, if the caller has just made them
-- (Move.Sync); nil makes them here.
local function Measured(now, c)
	-- In combat rects can be secret and the cast bar can't be sized, so this is done again afterwards (K.owed).
	if InCombatLockdown() then K.owed = true end
	if not ns.Layout.Plated() then return Down() end
	later = ns.Layout.CombatOnly("essential")
	if not (now and c) then
		local _
		_, now = ns.Layout.Plan()
		c = ns.Layout.Cockpit(now)
	end
	local held = Held(c)
	if held == nil then
		if not K.rect then return Apart(c) end   -- stay hidden until the rects can be read
	elseif not held then
		Down(c.barsApart)
		return Apart(c)
	end
	Draw(c)
	PulseEssential()
end

function K.Measure() return Measured() end
function K.MeasureFrom(now, c) return Measured(now, c) end

-- While the cooldown manager is dragged in Edit Mode (Move.lua), Hang anchors our art to the dragged frame `to`, so it
-- moves along with no work per frame. `tl`, `tb` are that frame's left and bottom. `part` is "flap", "plate" (all but
-- the flap) or nil for everything.
K.hung = {}
function K.Hang(to, tl, tb, part)
	if #K.hung > 0 then return end
	if glide then
		drawn, glide = { glide.to[1], glide.to[2], glide.to[3], glide.to[4] }, nil
		glider:Hide()
	end
	if slider:IsShown() then
		wingNow = wingWant
		slider:Hide()
	end
	Grow()
	for frame, at in pairs(placedAt) do
		local parent = frame:GetParent()
		local ofFlap = frame == flap or parent == flap
		if (part == nil or (part == "flap") == ofFlap) and frame:IsShown() then
			local on, x, y = to, at[1] - tl, at[2] - tb
			local up = placedAt[parent]
			if up then on, x, y = parent, at[1] - up[1], at[2] - up[2] end
			frame:ClearAllPoints()
			frame:SetPoint("BOTTOMLEFT", on, "BOTTOMLEFT", x, y)
			K.hung[#K.hung + 1] = frame
		end
	end
end
-- Ends Hang and anchors the art to UIParent again. dx, dy: how far it was dragged.
function K.Unhang(dx, dy)
	local hung, plate = K.hung, false
	if #hung == 0 then return end
	for i = #hung, 1, -1 do
		local frame = hung[i]
		hung[i] = nil
		plate = plate or frame == box
		local at = placedAt[frame]
		at[1], at[2] = at[1] + dx, at[2] + dy
		frame:ClearAllPoints()
		frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", at[1], at[2])
	end
	if plate and drawn then drawn[1], drawn[2], drawn[3], drawn[4] = drawn[1] + dx, drawn[2] + dy, drawn[3] + dx, drawn[4] + dy end
end

-- Measures next frame, and again after SETTLE seconds, when the game's frames have settled.
function K.Touch()
	if pending then return end
	pending = true
	C_Timer.After(0, function()
		K.Measure()
	end)
	C_Timer.After(SETTLE, function()
		pending = nil
		K.Measure()
	end)
end

local vesselWas = {}
function K.Apply()
	if box and not K.undressed[box] then UI.SetFill(box, ns.CockpitGraphite) end
	if flap and not K.undressed[flap] then UI.SetFill(flap, ns.CockpitGraphite) end
	-- These settings move the game's frames too, not only the art.
	local docks = T.db.arrange and T.db.blades
	local scale, side = T.db.cockpitScale or 1, T.db.barsSide or ""
	local swingOn, joinedOn, order = T.db.swing and true or false, T.db.joined and true or false, T.db.rowOrder
	local vesselChanged = vesselWas.set and (vesselWas.scale ~= scale or vesselWas.side ~= side
		or vesselWas.swing ~= swingOn or vesselWas.joined ~= joinedOn or vesselWas.order ~= order)
	local changed = (docksWas ~= nil and docksWas ~= docks) or vesselChanged
	docksWas = docks
	vesselWas.set, vesselWas.scale, vesselWas.side, vesselWas.swing, vesselWas.joined, vesselWas.order = true, scale, side, swingOn, joinedOn, order
	if changed then
		-- Move.Sync places the frames and then calls K.Measure.
		ns.Move.Sync()
		ns.Arrange.Soon("cockpit reshaped")
	else
		K.Measure()
	end
end

function T:Cockpit()
	local r = K.rect
	if not r then return nil end
	local middle = UIParent:GetWidth() / 2
	return r[1] + middle, r[2], r[3] + middle, r[4]
end

function T:CockpitHolds(key)
	if K.rect == nil or not INSIDE[key] then return false end
	if key == "blades" then return K.blades == true end
	if key == "cast" then return casting == true end
	if key == "bars" then return plan ~= nil and plan.rects.barsWing ~= nil end
	if key == "swing" then return plan ~= nil and plan.rects.swing ~= nil end
	if key == "stances" and plan ~= nil and plan.stancesOff then return false end
	return not ns.char.loose[key]
end

function T:BarsHousing()
	if not (flapPlan and flapPlan.rects.barsWing) then return nil end
	local loose = ns.char and ns.char.loose
	if loose and loose.bars or not T.db.cockpitPlate then return nil end
	return flap
end

function T:CockpitCast()
	if not (casting and plan) then return nil end
	local scale = PlayerCastingBarFrame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return plan.castSide / scale, plan.castGap / scale
end

-- The plan the plate was last drawn from; nil while it's hidden.
function K.Plan() return plan end

-- Whether the cast bar's row is still held open after a cast (Layout.Casting).
function K.CastHeld()
	return castEnded ~= nil and GetTime() - castEnded < castHold
end

-- Dresses a frame in the theme's look. The fill is solid when cockpitFollow is off (ns.CockpitGraphite).
local function Boxed(frame)
	UI.Panel(frame, HOUSING)
	UI.SetFill(frame, ns.CockpitGraphite)
	if Shy.Chrome then
		local cid = frame == box and "shydock-cockpit" or frame == flap and "shydock-bars" or nil
		if cid then Shy.Chrome.Bind(cid, frame) end
	end
end

-- Makes a frame's art the first time it shows. The plate's inset is only known then, so the wing is placed again.
function K.Dress(frame)
	K.undressed[frame] = nil
	Boxed(frame)
	if frame ~= box then return end
	local side, pixel = wing.side, wing.pixel
	if side then
		wing.side = nil
		WingSide(side, pixel)
	else
		local inset = FillIn(box)
		wing:ClearAllPoints()
		wing:SetPoint("TOPRIGHT", -inset, -inset)
		wing:SetPoint("BOTTOMRIGHT", -inset, inset)
	end
	local h = box.shyLook
	if h then
		local strength = fighting and FIGHT or REST
		for _, light in ipairs({ h.light, h.halo }) do light:SetAlpha(strength) end
	end
end

-- An invisible frame over a row, for K.Pulse's light. A child of UIParent, because rows show while the plate is hidden.
local function Area()
	local slot = CreateFrame("Frame", nil, UIParent)
	slot:SetFrameStrata(box:GetFrameStrata())
	slot:SetFrameLevel(box:GetFrameLevel() + 1)
	slot:Hide()
	return slot
end

function K.Start()
	box = CreateFrame("Frame", "ShyDockCockpit", UIParent)
	-- BACKGROUND keeps it under every frame that goes in it.
	box:SetFrameStrata("BACKGROUND")
	box:SetFrameLevel(5)
	box:EnableMouse(false)
	box:Hide()
	K.undressed[box] = true
	-- A metal frame for the block or the hand row.
	local function Steel(parent)
		local f = CreateFrame("Frame", nil, parent or box)
		f:SetFrameStrata(box:GetFrameStrata())
		f:SetFrameLevel(box:GetFrameLevel() + 1)
		f.frame = f:CreateTexture(nil, "BORDER")
		f.frame:SetAllPoints()
		f.frame:SetTexture(Skin.FRAME)
		f.frame:SetTextureSliceMargins(Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE, Skin.FRAME_SLICE)
		Theme.Tint(f.frame, Theme.skin.metal)
		f.seams = {}
		f:Hide()
		return f
	end
	box.shyBlock = Steel()
	-- A child of UIParent, because it can show while the plate is hidden.
	box.shyCast = Steel(UIParent)
	K.frame = box

	gems = Area()
	K.gems = gems
	tiles = Area()
	K.tiles = tiles
	buffs = Area()
	K.buffs = buffs

	-- The wing's background: darker than the plate, with a groove where they meet.
	wing = CreateFrame("Frame", nil, box)
	local inset = FillIn(box)
	wing:SetPoint("TOPRIGHT", -inset, -inset)
	wing:SetPoint("BOTTOMRIGHT", -inset, inset)
	wing:SetWidth(1)
	wing:Hide()
	wing.floor = wing:CreateTexture(nil, "BACKGROUND")
	wing.floor:SetAllPoints()
	wing.groove = wing:CreateTexture(nil, "BORDER")
	wing.groove:SetWidth(1)
	wing.groove:SetPoint("TOPLEFT")
	wing.groove:SetPoint("BOTTOMLEFT")
	wing.lip = wing:CreateTexture(nil, "BORDER")
	wing.lip:SetWidth(1)
	wing.lip:SetPoint("TOPLEFT", 1, 0)
	wing.lip:SetPoint("BOTTOMLEFT", 1, 0)
	-- Painted like a window's footer, turned on its side.
	local function Floor() UI.PaintFoot(wing.floor, wing.groove, wing.lip) end
	Floor()
	-- A hidden wing is repainted when it next shows.
	Shy:On("SHY_THEME", function()
		if not Shy.WhenSeen(wing, "theme", Floor) then Floor() end
	end)
	K.wing = wing
	slider = CreateFrame("Frame")
	slider:Hide()
	slider:SetScript("OnUpdate", Slide)
	K.slider = slider
	glider = CreateFrame("Frame")
	glider:Hide()
	glider:SetScript("OnUpdate", Gliding)
	K.glider = glider

	-- The flap is a child of UIParent, because in role layouts it shows while the plate is hidden.
	flap = CreateFrame("Frame", "ShyDockCockpitBars", UIParent)
	flap:SetFrameStrata(box:GetFrameStrata())
	flap:SetFrameLevel(box:GetFrameLevel())
	flap:EnableMouse(false)
	flap:Hide()
	Boxed(flap)
	flap.rib = flap:CreateTexture(nil, "BORDER")
	flap.rib:SetTexture(UI.RIB, "REPEAT", "REPEAT")
	flap.rib:SetVertTile(true)
	Theme.Tint(flap.rib, Theme.skin.metal)
	flap.rib:Hide()
	K.flap = flap

	driver = CreateFrame("Frame")
	for _, event in ipairs(EVENTS) do driver:RegisterEvent(event) end
	driver:RegisterEvent("SPELL_UPDATE_COOLDOWN")
	Shy.Entered(driver)
	driver:RegisterUnitEvent("UNIT_AURA", "player")   -- not for every nameplate and raid member
	-- Every frame in the cooldown manager that Edit Mode can show or hide by combat.
	local rowFrames = { "MultiCastActionBarFrame" }
	for _, def in ipairs(ns.Layout.ROWS) do
		if def.frame then rowFrames[#rowFrames + 1] = def.frame end
		if def.stead then rowFrames[#rowFrames + 1] = def.stead end
	end
	-- Move.Sync also measures the plate. If one is due next frame (Move.Touch returns true), don't plan twice.
	local function Changed()
		if ns.Move and ns.Move.Touch() == true and ns.Layout.Plated() then return end
		K.Touch()
	end
	driver:SetScript("OnEvent", function(_, event)
		if event == "SPELL_UPDATE_COOLDOWN" then
			PulseEssential(true)
			return
		elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
			fighting = event == "PLAYER_REGEN_DISABLED"
			LightStrength()
			-- Redraw only if combat shows or hides a row, or if something was drawn during the fight (K.owed). Changed
			-- also moves the stance bar back into place, which can't be done in combat.
			local owed = K.owed
			K.owed = nil
			if not (ns.Layout.FightShows(rowFrames) or (not fighting and owed)) then return end
			return Changed()
		elseif event == "UNIT_AURA" then
			K.Buffs()
			return
		end
		K.Touch()
	end)
	EventRegistry:RegisterCallback("EditMode.SavedLayouts", K.Touch, K)
	EventRegistry:RegisterCallback("EditMode.Enter", function()
		driver:SetScript("OnUpdate", K.Measure)
	end, K)
	EventRegistry:RegisterCallback("EditMode.Exit", function()
		driver:SetScript("OnUpdate", nil)
		K.Touch()
	end, K)
	-- A theme change resets the light's alpha.
	Shy:On("SHY_THEME", function() LightStrength(true) end)
	EventRegistry:RegisterCallback("CooldownViewerSettings.OnDataChanged", function()
		C_Timer.After(0, Changed)
	end, K)
	local function SoonChanged()
		C_Timer.After(0, Changed)
	end
	-- Never use HookScript or SetScript on the cooldown viewers, the display or the cast bar. In combat Blizzard calls
	-- SetShown on them with a secret value, which the engine blocks if the frame has an addon's script. Hook methods.
	local function SafeHook(frame, method, fn)
		if frame and type(frame[method]) == "function" then hooksecurefunc(frame, method, fn) end
	end
	for _, name in ipairs({ "EssentialCooldownViewer", "UtilityCooldownViewer" }) do
		local viewer = rawget(_G, name)
		if viewer then
			-- Draw above the action bars, which are MEDIUM too.
			local function Lift()
				if InCombatLockdown() then return end
				if viewer:GetFrameStrata() ~= "MEDIUM" then viewer:SetFrameStrata("MEDIUM") end
				if viewer:GetFrameLevel() < 200 then viewer:SetFrameLevel(200) end
			end
			local function ViewerShown()
				Lift()
				SoonChanged()
			end
			Lift()
			SafeHook(viewer, "Show", ViewerShown)
			SafeHook(viewer, "Hide", SoonChanged)
			SafeHook(viewer, "SetShown", ViewerShown)
		end
	end
	PulseEssential(false)
	-- Look wakes the poll (see LOOK).
	local looker = CreateFrame("Frame", nil, UIParent)
	local look = Shy.Driver(looker, "ShyDock cockpit: the display and the tracked bars looked at", PollDisplay)
	local function Look() look:Wake(LOOK.seconds) end
	K.looker, K.Look = looker, Look
	looker:RegisterUnitEvent("UNIT_AURA", "player", "target")
	for _, event in ipairs(LOOK.EVENTS) do looker:RegisterEvent(event) end
	looker:SetScript("OnEvent", Look)
	EventRegistry:RegisterCallback("CooldownViewerSettings.OnDataChanged", Look, LOOK)
	EventRegistry:RegisterCallback("EditMode.Exit", Look, LOOK)
	local display = PersonalResourceDisplayFrame
	if display then
		local function DisplayChanged()
			Changed()
			Look()
		end
		SafeHook(display, "Show", DisplayChanged)
		SafeHook(display, "Hide", DisplayChanged)
		SafeHook(display, "SetShown", DisplayChanged)
		SafeHook(display, "UpdateFrameHeight", Look)
		SafeHook(display, "UpdateAdditionalBarAnchors", Look)
		SafeHook(display.AlternatePowerBar, "Show", Look)
		SafeHook(display.AlternatePowerBar, "Hide", Look)
		SafeHook(display.AlternatePowerBar, "SetShown", Look)
		SafeHook(display.ClassFrameContainer, "Show", Look)
		SafeHook(display.ClassFrameContainer, "Hide", Look)
		SafeHook(display.ClassFrameContainer, "SetShown", Look)
		PollDisplay()   -- the first poll only records the state; later changes call Redisplay
	end
	if BuffBarCooldownViewer then
		SafeHook(BuffBarCooldownViewer, "Show", Look)
		SafeHook(BuffBarCooldownViewer, "Hide", Look)
		SafeHook(BuffBarCooldownViewer, "SetShown", Look)
		SafeHook(BuffBarCooldownViewer, "RefreshLayout", Look)
	end
	-- A cast opens the hand row at once. When it ends, the row closes after CAST_HOLD. SetLook resets the bar's size, so
	-- the new original is kept and our size set again.
	local bar = PlayerCastingBarFrame
	if bar then
		local function CastShown()
			if casting then SizeCast(plan) end
			castEnded, castHold = nil, CAST_HOLD
			Changed()
		end
		local function Ended()
			if not (plan and plan.casting) then return end
			if castEnded and GetTime() - castEnded < castHold then return end
			castEnded = GetTime()
			C_Timer.After(castHold + 0.05, Changed)
		end
		local function Interrupted()
			if not (plan and plan.casting) then return end
			castEnded, castHold = GetTime(), CAST_STOPPED
			C_Timer.After(CAST_STOPPED + 0.05, Changed)
		end
		local function CastSetShown(_, shown)
			if issecretvalue(shown) then
				Changed()
			elseif shown then
				CastShown()
			else
				Ended()
			end
		end
		SafeHook(bar, "Show", CastShown)
		SafeHook(bar, "Hide", Ended)
		SafeHook(bar, "SetShown", CastSetShown)
		SafeHook(bar, "PlayFadeAnim", Ended)
		SafeHook(bar, "PlayInterruptAnims", Interrupted)
		SafeHook(bar, "SetLook", function(self)
			if castWas then castWas = { self:GetWidth(), self:GetHeight() } end
			if casting then SizeCast(plan) end
		end)
		local castEvents = CreateFrame("Frame")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_START", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_STOP", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
		castEvents:RegisterUnitEvent("UNIT_SPELLCAST_EMPOWER_STOP", "player")
		castEvents:SetScript("OnEvent", function(_, event)
			if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_EMPOWER_START" then
				CastShown()
			else
				Ended()
			end
		end)
	end
end

-- Edit Mode's undo: the cooldown manager's place, size and row order are ShyDock settings, so it needs a keeper.
if Shy.HUD.Undo then
	Shy.HUD.Undo.Keeper({
		id = "shydock-cockpit", title = "Cooldown manager",
		take = function() return { x = T.db.cockpitX, top = T.db.cockpit, scale = T.db.cockpitScale, order = T.db.rowOrder } end,
		put = function(kept)
			if type(kept) ~= "table" then return end
			local laid = kept.scale ~= T.db.cockpitScale or kept.order ~= T.db.rowOrder
			T.db.cockpitX, T.db.cockpit, T.db.cockpitScale, T.db.rowOrder = kept.x, kept.top, kept.scale, kept.order
			-- A new size or order affects everything drawn from the plan, so apply all of it.
			if laid then T:Apply() elseif ns.Move then ns.Move.Sync() end
			if ns.Arrange then ns.Arrange.Soon("cockpit undone") end
		end,
	})
end
