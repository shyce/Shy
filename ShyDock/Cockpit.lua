-- The cockpit: the art behind the HUD under the character. One plate round the personal
-- resource display and the cooldowns' rows (Layout.lua plans the rows; nothing is drawn
-- round a row: the rows stand in the plate). While a cast is up the cast bar is a row of it, and
-- while your weapons swing the swing timer is, in the same place (the hand row; a cast takes it):
-- joined to the display's block (one frame round the bars and the row, hairlines of its steel
-- between): the plate grows down round it, quickly, the foot row riding its foot down with it, and
-- shrinks back after a moment's hold. With the display out of the vessel the
-- row stands where the block would, framed alone in the same steel. Beside it, a flap of the same make
-- for the tracked bars while any is up, joined to the plate by a rib.
--
-- Layout.lua seats the Blizzard frames (Layout.Cockpit); this file draws behind
-- them. The art is placed by coordinates from the plan: never anchored to a
-- Blizzard frame (the stance bar is protected, the rest belong to Edit Mode) and
-- never drawn on one. Each row is measured from what currently shows in it.
-- The plate shows only while the console layout is active and the display (or the
-- essential cooldowns) is at its seat; if the player moved it in Edit Mode the plate hides.
-- Blizzard only sizes the cast bar in SetLook, so its size is set when the plate
-- is drawn and after each SetLook, and the original size is restored on release.
--
-- The plate and the flap are housings of the family's make (ShyCore's UI.Panel, as the bar housing is),
-- so they wear the theme's look (Theme.Look: forged, steel, clear or eclipse; ShyCore's UI\Looks.lua, "The looks") like
-- every piece on screen, and follow the Background strength unless "See-through" is off (cockpitFollow).
-- The display is one block whatever the look: one steel frame round its bars (and the hand row), with
-- nothing drawn in the gaps between them, so the plate shows through. The art eases between plans; the
-- look's light (in the top edge, or round the slab) brightens in a fight; a row lights gold for a moment
-- when an essential cooldown ends (the gems').
--
-- API (other addons ask through ShyCore's Shy.Console, which ShyDock.lua fills with these):
--   T:Cockpit() -> left, bottom, right, top   UIParent units; nil while hidden
--   T:CockpitHolds(key)   "display" | "essential" | "utility" | "stances" | "blades" | "cast" | "buffs" | "bars" | "swing"
--   T:CockpitCast() -> side, gap   spell icon size and its gap to the bar; nil unless the cockpit holds the cast bar
--   T:BarsHousing() -> frame   the housing the tracked bars stand in (the flap, or their home of their
--                              own); nil while they stand loose or no plan gives them one
--   "SHY_TRACKED_HOUSING" on the bus (frame)   that housing came or went, or the bars' scale in it changed
--   T:StripBays() -> rest, fight   the Shift strip's bay at the plate's end (Layout.lua's Bay), now and as
--                                  a fight will have it: where ShyTip's pings and markers stand
--   T:CockpitWing(out, rider)      the plate grows over the bay (false: back in), sliding like a hover's
--                                  foot; `rider` is a frame faded in as it slides out (ShyTip's pings and markers)
--   "SHY_COCKPIT" on the bus (up)       the plate showed, hid or moved, the strip's bay changed, the cast bar's numbers
--                                       changed, or the hand row passed between the swing and a cast (or its hands changed)

local ADDON, ns = ...
local T = ns.T
local UI, Theme, Skin = Shy.UI, Shy.Theme, Shy.Skin
local abs, max, min, floor = math.abs, math.max, math.min, math.floor

local K = {}
ns.Cockpit = K
-- The plate is dressed the first time it shows (Fade, K.Dress): a cockpit you never use makes no art.
K.undressed = setmetatable({}, { __mode = "k" })

-- The housings' make: the bar housing's (Housing.lua), following the Background strength.
local HOUSING = { cap = true, facets = false, line = false, brackets = UI.BRACKET_SIZE, hud = true, mini = true }   -- (the look's mini border)
K.HOUSING = HOUSING
local function FillIn(frame)
	return UI.LookFillIn(frame and frame.shyLook)
end
local SETTLE = 0.3
local SLACK = 3        -- a piece within this of its seat counts as seated
local SLIDE = 0.16     -- seconds the wing takes to slide out; a hover's foot takes the same
local EASE = UI.MOTION.fade    -- seconds the art takes to a new plan, and a row's light to fade
local PULSE = 0.4      -- seconds a row's gold light lasts
local REST, FIGHT = 0.6, 1   -- the accent light's strength out of a fight, and in one
local EVENTS = { "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
	"PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }
-- The first of these on screen decides whether the plate shows.
local HELD = { { key = "display", rect = "display" }, { key = "essential", rect = "gems" } }
local INSIDE = { display = true, essential = true, utility = true, stances = true, blades = true, cast = true, buffs = true,
	bars = true, swing = true }
local box, gems, tiles, buffs, flap, driver, pending
local plan         -- the plan the plate was last drawn from
local flapPlan     -- the plan the flap was last drawn from (a home of the bars' own outlives the plate)
local tilesAt, gemsAt, buffsAt, stancesAt   -- the rows' rects as last measured
local buffsSoon
local pulsing = setmetatable({}, { __mode = "k" })   -- essential item -> last known isOnActualCooldown state
local docksWas     -- last value of "blades dock in the top edge"
local dressScale, dressSide     -- the scale and bars' side last applied
local casting      -- the cockpit holds the cast bar
local castWas      -- the cast bar's own size, to restore: { width, height }
local castSaid     -- signature last fired for the cast bar
local wing, slider -- the floor of the plate's grown part, and the frame that slides it
local wingWant, wingNow, wingSpan = 0, 0, 0   -- the bay's width while it is out, slid out so far, and the last width
local wingRider    -- frame faded in as the wing slides out
local wingOut = false   -- the Shift strip is up: the plate reaches over its bay
local bayWas, bayGen = {}, 0   -- last Shift strip bay geometry fired (side, left, bottom, width, height, cell, rows)
local rowsWas      -- how much stood in the gems' row and the foot row's groups when the plate was last drawn
-- The plate glides to a new shape (a fight begins and the cooldowns come, one is learned, a row grows): it is
-- drawn at `drawn`, on its way to K.rect, which stays the plate as planned. The cast bar's row opens
-- quickly (the bar is there at once; the plate catches it up) and closes a little slower, and only after
-- a moment's hold: casts come back to back, and the row stays open for the next one.
local GLIDE = 0.22
local CAST_OPEN, CAST_CLOSE, CAST_HOLD = 0.1, 0.2, 0.35
local castEnded   -- when the last cast ended (GetTime), while the row is held open for the next
local drawn, glide, glider
local shapedTo     -- where the plate was last sent: its plan (K.rect), or round the hand row alone
local later        -- the layout shows the essential cooldowns only in combat
local fighting = false
local apart = false   -- the vessel is taken apart (Pieces.lua): the plate stays up whatever stands in it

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

-- Is a core piece on screen and seated? nil when the rect is secret or nothing shows (keep the
-- current state). A piece dragged off in Edit Mode is loose (Move.lua), so a seated one on screen
-- holds the plate up wherever the game last stood it: its seat follows a frame later. Taken apart, the
-- plate stays; with both core pieces out, whatever is left holds it up.
local function Held(c)
	if apart then return true end
	local rows = Rows()
	local present = Present(c)
	for _, def in ipairs(HELD) do
		if not ns.char.loose[def.key] then
			local l = ns.Layout.RowRect(rows[def.key])
			if l == false then return nil end
			if l then return true end
		end
	end
	-- Neither core piece can hold it up: both taken out, or neither there by design (a layout by role has no
	-- display, and the gems wait for a fight). Then whatever is left holds it up, from the first draw on (with
	-- nothing of it showing, Draw leaves the plate out of sight, or round the hand row alone).
	local noDisplay = ns.char.loose.display or not present.display
	local noGems = ns.char.loose.essential or not present.gems or ns.Layout.CombatOnly("essential")
	if noDisplay and noGems then
		return (present.tiles or present.buffs or present.swing) and true or false
	end
	return nil
end

-- Eases: an object's alpha drifts to a target over EASE seconds.

local eases = {}   -- frame -> target alpha
local easer       -- its driver: runs while anything drifts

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

-- Place a frame or region at a plan rect (x from the screen's centre). Only what changed is set: a plan drawn
-- again unchanged (a fight's edge, a buff coming) moves nothing. Every frame and region placed here is ours and
-- placed only here, so what it was last given is where it stands.
local placedAt = setmetatable({}, { __mode = "k" })   -- frame -> { x, y, w, h } last given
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

-- Show a frame, fading in unless `quiet` (a drag); or hide it at once.
local function Fade(frame, on, quiet)
	if on then
		if not frame:IsShown() then
			if K.undressed[frame] then K.Dress(frame) end
			if quiet then
				frame:SetAlpha(1)
			else
				frame:SetAlpha(0)
				Drift(frame, 1)
			end
			frame:Show()
		end
	else
		eases[frame] = nil
		frame:SetAlpha(1)
		frame:Hide()
	end
end

local function Seat(frame, rect, quiet)
	Place(frame, rect)
	Fade(frame, true, quiet)
end

-- The cast bar

-- Size the cast bar from plan `c`, or restore its own size with nil. Skipped
-- while protected in combat; PLAYER_REGEN_ENABLED measures again.
local function SizeCast(c)
	local bar = PlayerCastingBarFrame
	if not bar or (bar:IsProtected() and InCombatLockdown()) then return end
	if c then
		-- The plan is in screen units; SetSize takes the frame's own.
		local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
		local width, height = c.castWidth / scale, c.castHeight / scale
		if not castWas then castWas = { bar:GetWidth(), bar:GetHeight() } end
		if abs(bar:GetWidth() - width) > 0.01 or abs(bar:GetHeight() - height) > 0.01 then bar:SetSize(width, height) end
	elseif castWas then
		bar:SetSize(castWas[1], castWas[2])
		castWas = nil
		-- Its own size back: stood again where the game has it, by the new width.
		local adopted = Shy.HUD.Adopted(bar)
		if adopted then Shy.HUD.Apply(adopted) end
	end
end

-- Take or release the cast bar for plan `c` (nil: the plate is hidden).
-- Returns true when CockpitCast's answer or the bar's size changed.
local function Cast(c)
	casting = c ~= nil and PlayerCastingBarFrame ~= nil and ns.Layout.WasSeated("cast") and not ns.char.loose.cast
	SizeCast(casting and c or nil)
	local said = casting and table.concat({ c.castSide, c.castGap, c.castWidth, c.castHeight }, " ") or false
	if said == castSaid then return false end
	castSaid = said
	return true
end

-- The personal resource display

-- Since build 70291 the display also shows combo points (ClassFrameContainer)
-- and a druid's mana in form (AlternatePowerBar) under its two bars. The plate
-- makes room for the mana bar (the plan's altH); the class bar would stand in
-- the gems, so while the cockpit holds the display it is kept hidden, and on
-- release it follows the Edit Mode settings again. Every Blizzard path that
-- shows it ends in UpdateFrameHeight; a ticker in K.Start follows that height (never post-hook it: UNIT_AURA).
local EXTRAS = { "ClassFrameContainer" }
local bare = false   -- the cockpit holds the display

local function Strip()
	if not bare then return end
	local display = PersonalResourceDisplayFrame
	for _, key in ipairs(EXTRAS) do
		if display[key]:IsShown() then display[key]:Hide() end
	end
end

-- In the cockpit the display's bars stand a seam apart (Layout.lua's BARS_GAP), not the 4 the display keeps
-- at the least: after the display anchors its power bar (and a druid's mana bar) they are anchored again a
-- seam under the bar over them, and after it sets its height it is set to the bars' span. Hooked in
-- K.Start; nothing else of the display is touched, and released it lays itself out again.
local function Tighten()
	if not bare then return end
	local display = PersonalResourceDisplayFrame
	-- The seam is the plan's, in the display's own units: a whole pixel or two at the scale it is seated at.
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
	-- Called by hand: before the display's first setup its pieces have no scripts that would. Released, the
	-- display's own anchors and height come back.
	display:UpdatePowerBarAnchor()
	display:UpdateAdditionalBarAnchors()
	display:UpdateFrameHeight()
	Tighten()
end

-- The plate, its rows, the cast piece

-- Told only when something it announces is not as it was last told: whether the plate is up and where, the strip's
-- bay, the cast bar's numbers, the plate's size and side, and the hand row.
local told = { n = 0 }
local function Tell(changed)
	if not changed then return end
	local r, p = K.rect, plan
	local hand = p and p.hand and p.hand.bars
	local now = told.now or {}
	now[1], now[2], now[3], now[4] = r ~= nil, r and r[1] or 0, r and r[2] or 0, r and r[3] or 0
	now[5], now[6], now[7], now[8] = r and r[4] or 0, bayGen, castSaid or false, dressWas or false
	now[9], now[10], now[11] = p and p.casting or false, p and p.swinging or false, hand and #hand or 0
	local was = told.was
	if was then
		local same = true
		for i = 1, 11 do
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

-- The tracked bars' housing came or went (T:BarsHousing), or their pixels changed: told, so their own art is laid
-- for it on whole pixels (ShySkin).
function K.Housed()
	local now = T:BarsHousing()
	local c = now and flapPlan
	local pixels = c and c.ppu and c.scales and c.scales.bars and c.ppu * c.scales.bars or nil
	if now == K.housed and pixels == K.housedAt then return end
	K.housed, K.housedAt = now, pixels
	Shy:Fire("SHY_TRACKED_HOUSING", now)
end

-- keep: the flap stays as it is (a home of the bars' own: Apart redraws it); else it goes with the plate.
local function Down(keep)
	local had = K.rect ~= nil
	K.rect, plan, drawn, glide, rowsWas, shapedTo = nil, nil, nil, nil, nil, nil
	wipe(bayWas)
	bayGen = 0
	glider:Hide()
	box:Hide()
	box.shyCast:Hide()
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

-- One group of the foot row as it shows (the utility cooldowns at its left end, the stance bar at its
-- right), a pad round it, in plan units. nil when it doesn't show; `last` (else the plan's) when its rect is
-- secret.
local function TileSlot(c, key, last)
	if ns.char.loose[key] then return nil end
	local middle, pad = UIParent:GetWidth() / 2, c.m.slot
	local band = c.rects.tiles[4] - pad   -- planned top of the tiles
	local l, b, r, t = ns.Layout.RowRect(Rows()[key])
	if l == false then
		local planned = c.rects[key]
		return last or (planned and { planned[1] - pad, planned[2] - pad, planned[3] + pad, planned[4] + pad })
	end
	-- A row moved elsewhere in Edit Mode isn't in the row.
	if not (l and t > c.row + SLACK and b < band - SLACK) then return nil end
	return { l - middle - pad, b - pad, r - middle + pad, t + pad }
end

-- The row of tracked buffs that show, a pad round them, while their row is seated. nil with no buff up
-- or the row elsewhere (moved in Edit Mode); the last rect when secret.
local function BuffSlot(c)
	if ns.char.loose.buffs or c.buffsIn == "over" then return nil end
	local l, b, r, t = ns.Layout.RowRect(Rows().buffs)
	if l == false then return buffsAt end
	if not l then return nil end
	local middle = UIParent:GetWidth() / 2
	if abs(b - c.buffs) > SLACK or r - middle > c.buffsRight + SLACK then return nil end
	local pad = c.m.slot
	return { l - middle - pad, b - pad, r - middle + pad, t + pad }
end

local Flap

-- The game keeps a place in the column for every tracked bar, up or not (CooldownViewer.xml:
-- includeAsLayoutChildWhenHidden), so a bar that is down between two that are up left a hole. The bars that show
-- are stood in the column's first places, in their own order. A place is an anchor the game gave (kept as its
-- layout hands them out), so the spacing stays the game's. Only the items' anchors are set (C API: nothing of
-- the viewer is written or hooked); the game's next layout puts every bar back in its own place, which PollBars
-- sees by `at` and has closed up again.
local stack = {
	places = {},                                  -- place -> { point, to, relativePoint, x, y } as the game laid it out
	stood = setmetatable({}, { __mode = "k" }),   -- item -> the place it was last stood in here
	up = {},                                      -- the bars that show, in the column's order
	at = nil,                                     -- what the anchors of the bars that show add up to, as left here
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
		-- Not where it was last stood: the game has laid the column out again, and this is its own place's anchor.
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

-- The 30x220 template at the health bar's height, width put back (or, in a home of their own, the home's width:
-- c.barsWidth over the plan's bar width), and the bars that show closed up (Stack). Only the items are scaled
-- and anchored (C API). Writing iconScale / barWidthScale onto BuffBarCooldownViewer taints its aura map.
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

-- A buff or a tracked bar showed or hid: redo only its row or the flap, next frame. Runs throughout
-- combat, so it stays cheap.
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
			-- The plate is down, the bars' home of their own isn't.
			if InCombatLockdown() then K.owed = true end
			FitItems(flapPlan)
			Flap(flapPlan)
			if ns.Move then ns.Move.Touch() end
		end
	end)
end

-- Tracked buff icons and bars show and hide without a new layout. The buff row and flap are remeasured on
-- K.Buffs (next frame). Never post-hook CooldownViewer or PersonalResourceDisplay from UNIT_AURA: that
-- taints the cooldown manager's aura map (RegisterAuraInstanceIDItemFrame).
-- How long the display and the tracked bars are looked at, every frame, once something that moves them is told: the
-- game lays them out a frame or two after.
local LOOK = { seconds = 0.3, EVENTS = { "PLAYER_TARGET_CHANGED", "UNIT_DISPLAYPOWER", "UPDATE_SHAPESHIFT_FORM",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" } }
-- The display as last seen: its height (to a thousandth) and whether its mana and class bars show. Compared as
-- numbers: nothing is made for it.
local display = { seen = false }

-- The display's state now, or nil when it can't be read.
local function DisplayNow()
	local d = PersonalResourceDisplayFrame
	if not d then return nil end
	-- Hidden, nothing of it is drawn: what changed meanwhile is found the first look after it shows.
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

-- The tracked bars that show, as a bit per item, last seen. A bar comes and goes with any unit's aura (a debuff on
-- your target is one), not only yours, so the flap is told by this rather than by UNIT_AURA alone. Nothing of the
-- viewer's pool is written, and no bar is given a script: the game shows and hides a bar with a value kept from
-- us in a fight, and refuses to once a script is on it. The look wakes on what moves them (LOOK). So too when the
-- game lays the column out again with the same bars up: they are back in their own places, off where Stack left
-- them (their anchors' sum).
local barsSeen = 0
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
			-- By its place in the column (the pool's order isn't kept).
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
		if moved then stack.at = at end   -- told once, whether or not the bars are fitted again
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

-- The wing: the plate grown rightward under a piece that comes and goes. The
-- housing grows, as a hover's does by its foot; K.rect stays the plate without it.

-- The wing's floor at the plate's end the bay is at, its groove on the side that joins the plate.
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
	local eased = 1 - (1 - glide.t) ^ 3   -- quick off the mark, settling in
	for i = 1, 4 do drawn[i] = glide.from[i] + (glide.to[i] - glide.from[i]) * eased end
	if glide.t >= 1 then
		glide = nil
		self:Hide()
	end
	Grow()
end

-- The plate to rect `r`: gliding there from where it is drawn in `span` seconds (GLIDE unless said), or
-- there at once (`still`: it is dragged, or it was not up).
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

-- The plate reaches over the bay as the plan has it now (a fight's start can change the bay while it is out).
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

-- The Shift strip's bay, in UIParent units: as the plate has it now, and as a fight will have it (the rows
-- that wait for one showing), since a fight can start while the strip is up. Each is { side, left, bottom,
-- width, height, cell, at }; `at` is every button's top left corner from the resting bay's top left (x
-- rightward, y downward), the four pings and then the markers. nil while the plate is down.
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

-- The tracked bars' flap while a bar is up: beside the plate, the plan's barsWing rect, as tall as the bars that
-- show, joined to the plate by its rib (the plan's rib rect, as tall as the shorter of the two); or, in a home of
-- their own (c.barsApart, a layout by role), from the edge the home keeps (c.barsGrow) round the bars that show,
-- up whether the plate is or not. Fades in; goes at once. Returns whether it is up (secret: taken as up).
function Flap(c, quiet)
	local r = c.rects.barsWing
	flapPlan = r and c or nil
	K.Housed()
	if not r or ns.char.loose.bars then
		Fade(flap, false, quiet)
		return false
	end
	local l, b, _, t = ns.Layout.RowRect(Rows().bars)
	if l == false then return true end   -- secret: as it was
	if not l then
		Fade(flap, false, quiet)
		return false
	end
	-- The icon fills the row and the bar fills the icon, so the flap hugs the row. The bottom follows the
	-- bars, and a hidden row under the one that is up leaves no empty band.
	local pixel = 1 / (c.ppu or 1)
	local function Snap(v) return floor(v / pixel + 0.5) * pixel end
	-- (The room the plan keeps round the bars: more than the plate's padding inside a thick frame, Console.BarsPad.)
	local pad = c.barsPad or c.m.pad
	local top = Snap(t + pad)
	local bottom = Snap(b - pad)
	local least = c.m.barH + 2 * pad
	if c.barsApart and c.barsGrow == "down" then
		-- The edge the home keeps stays put, whatever shows: the bars grow away from it.
		top = r[4]
		bottom = min(bottom, top - least)
	elseif c.barsApart then
		bottom = r[2]
		top = max(top, bottom + least)
	elseif top < bottom + pad then
		top = bottom + c.m.barH + 2 * pad
	end
	Seat(flap, { r[1], bottom, r[3], top }, quiet)
	local rib, box = c.rects.rib, c.rects.box
	if rib and box then
		-- The rib is the strip between plate and flap, only as tall as they overlap.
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

-- The look is the theme's and ShyCore dresses the housings; track scale and bars' side so changes notify listeners.
local function Dress(c)
	local scale, side = c.scale or 1, c.barsSide or ""
	if dressScale ~= scale or dressSide ~= side then
		dressScale, dressSide = scale, side
		return true
	end
	return false
end

-- The look's light rests out of combat and brightens in combat.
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

-- A row's light, for a moment. Gold: an essential cooldown ended (the gems'), unless an alert of yours lights
-- its icon. In `color` (your own): the row came or grew.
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

-- Detect when an essential item finishes a real cooldown without attaching script handlers to Blizzard frames.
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

-- The display's block: one frame round the display's bars and the hand row, which stand a seam apart
-- (Tighten); each seam a hairline of the frame's steel, so the block reads as one piece cut by its own frame.
local SEAM_ALPHA = UI.RULE.line

-- One frame round a rect, hairlines of its steel across it (`lines`: rects; b.seams is their pool).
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

-- The block, and the hand row while it is open (a cast up, or your weapons swinging): joined to the block (a
-- seam under its last bar, in its frame) or with no block in a frame of its own where the block would be; in the
-- row a hairline between each picture and its bar (and between the two hands' bars). The grid's measures:
-- the frame, the bars and their seams are whole pixels.
local function Block(c, present)
	local b, own = box.shyBlock, box.shyCast
	local d = c.rects.display
	local m = c.m
	local F, seam = m.frame, m.seam
	local castUp = casting and c.casting
	local rowUp = (castUp or (c.swinging and c.hand ~= nil)) and c.rects.cast ~= nil
	local joined = rowUp and c.castIn == "block" and d ~= nil and present.display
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
		-- It fades in as the plate glides open round it.
		if fresh then
			own:SetAlpha(0)
			Drift(own, 1)
		end
	else
		eases[own] = nil
		own:SetAlpha(1)
		own:Hide()
	end
	if not (d and present.display) then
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

-- Where the display's power bar stands now, and a druid's own mana bar under it, as plan rects: nil while the
-- cockpit doesn't hold the display, or it shows only one of its two bars (their places aren't the plan's then).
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

-- Draw everything from plan `c`. quiet: don't fire SHY_COCKPIT for a move, and no easing.
local function Draw(c, quiet)
	local middle = UIParent:GetWidth() / 2
	local r = c.rects.box
	local was = K.rect
	local changed = not (was and was[1] == r[1] and was[2] == r[2] and was[3] == r[3] and was[4] == r[4])
	local present = Present(c)
	local span
	local opened, wasOpen = c.casting or c.swinging or false, plan ~= nil and (plan.casting or plan.swinging) or false
	if plan ~= nil and opened ~= wasOpen then span = opened and CAST_OPEN or CAST_CLOSE end
	-- The hand row handed from the swing to a cast or back, or the swing's hands changed: the plate keeps its shape,
	-- so the swing timer is told all the same.
	local handed = plan ~= nil and ((plan.casting or false) ~= (c.casting or false) or (plan.swinging or false) ~= (c.swinging or false)
		or #(plan.hand and plan.hand.bars or "") ~= #(c.hand and c.hand.bars or ""))
	plan = c
	local dressed = Dress(c)
	if changed then K.rect = { r[1], r[2], r[3], r[4] } end
	-- The display's class bar is kept off only while the display is seated.
	Bare(present.display)
	Block(c, present)
	if ns.Fight then ns.Fight.Lay() end
	-- The gems' row is measured; the plan's rect is used until the viewer shows, unless the
	-- viewer waits for a fight: then there is no row until it shows.
	local rows = Rows()
	local l, b, rr, t = nil, nil, nil, nil
	-- A loose row stands elsewhere (taken apart, its seat waits empty): the plan's rect, not a measure.
	if present.gems and not ns.char.loose.essential then l, b, rr, t = ns.Layout.RowRect(rows.essential) end
	if not present.gems or (l == nil and later) then
		Fade(gems, false, quiet)
		gemsAt = nil
	else
		local slot = c.rects.gems
		local pad = c.gems - slot[2]
		if l then slot = { l - middle - pad, b - pad, rr - middle + pad, t + pad } end
		Seat(gems, slot, quiet)
		gemsAt = slot
	end
	tilesAt = TileSlot(c, "utility", tilesAt)
	if tilesAt then Seat(tiles, tilesAt, quiet) else Fade(tiles, false, quiet) end
	-- (The stance bar has no well of its own: protected, it lags the plate round a fight, and a well would show the gap.
	-- With nothing else showing, the plate stands round it all the same: it never floats alone. A bare plan stands it
	-- on the bars' block instead, no part of the plate: Layout.lua's Bare.)
	stancesAt = present.stances and TileSlot(c, "stances", stancesAt) or nil
	-- A row that came (a fight began) or grew (a cooldown or a stance learned) lights for a moment in your color.
	local grown = { gems = gemsAt and gemsAt[3] - gemsAt[1] or 0, tall = gemsAt and gemsAt[4] - gemsAt[2] or 0,
		tiles = tilesAt and tilesAt[3] - tilesAt[1] or 0 }
	if rowsWas and not quiet then
		if grown.gems > rowsWas.gems + 1 or grown.tall > rowsWas.tall + 1 then K.Pulse(gems, Theme.Accent) end
		if grown.tiles > rowsWas.tiles + 1 then K.Pulse(tiles, Theme.Accent) end
	end
	rowsWas = grown
	K.blades = c.rects.blades ~= nil   -- ShyRogue draws the blades and their slot
	buffsAt = BuffSlot(c)
	if buffsAt then Seat(buffs, buffsAt, quiet) else Fade(buffs, false, quiet) end
	FitItems(c)
	local flapUp = Flap(c, quiet)
	-- Nothing of the plate's own shows (a layout by role out of a fight): no empty plate. With the hand row open
	-- (a cast, your weapons swinging) or the stance bar up, the plate is round those alone, its padding on every
	-- side; with neither, nothing is drawn. Not empty: taken apart (it stays up), the tracked bars' flap joined to
	-- it, or the Shift strip out over its bay.
	local empty = not apart and not (flapUp and not c.barsApart) and not wingOut
		and not (present.display and not ns.char.loose.display) and not gemsAt and not tilesAt
		and not buffsAt and not K.blades
	local rowUp = ((casting and c.casting) or (c.swinging and c.hand ~= nil)) and c.rects.cast ~= nil
	local lone = rowUp or stancesAt ~= nil
	local shape = r
	if empty and lone then
		local P, s = c.m.pad, c.m.slot
		local l, b, rr, t = math.huge, math.huge, -math.huge, -math.huge
		if rowUp then
			local row = c.rects.cast
			l, b, rr, t = row[1] - P, row[2] - P, row[3] + P, row[4] + P
		end
		-- (The stance bar's slot is its rect a slot's pad out: the plate's pad instead.)
		local st = stancesAt
		if st then
			l, b = min(l, st[1] + s - P), min(b, st[2] + s - P)
			rr, t = max(rr, st[3] - s + P), max(t, st[4] - s + P)
		end
		shape = { l, b, rr, t }
	end
	local to = shapedTo
	if not (to and to[1] == shape[1] and to[2] == shape[2] and to[3] == shape[3] and to[4] == shape[4]) then
		shapedTo = { shape[1], shape[2], shape[3], shape[4] }
		Shape(shape, quiet or not box:IsShown() or (empty and not lone), span)
	end
	Fade(box, not empty or lone, quiet)
	-- The Shift strip's bay goes by the plate: notify only when its geometry changed.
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
	if cast or handed or ((changed or dressed or bayChanged) and not quiet) then Tell(true) end
end

-- The plate is down (or not yet up): the tracked bars' home of their own (a layout by role) is drawn all the same,
-- since your bars show out of a fight too; the flap beside the plate goes with it.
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

-- `now`, `c`: the plan's inputs and the cockpit's plan, when the caller has just made them from the screen as it
-- stands (Move.Sync, when seating moved nothing); else they are made here.
local function Measured(now, c)
	-- Measured in a fight, the plate is looked at again once it ends (rects can be secret, sizes held).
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
		if not K.rect then return Apart(c) end   -- stay hidden until the seats can be read
	elseif not held then
		Down(c.barsApart)
		return Apart(c)
	end
	Draw(c)
	PulseEssential()
end

function K.Measure() return Measured() end
function K.MeasureFrom(now, c) return Measured(now, c) end

-- Carried in Edit Mode (Move.lua): what the plate draws hangs on what carries it, where it stands (`tl`, `tb`: that
-- one's left and foot), so the game moves it along. A region whose frame is drawn too hangs on that frame. `part`:
-- "flap" for the tracked bars' flap alone, "plate" for all but it, nil for all. Let go (K.Unhang), each stands where
-- the carry left it, and the plate glides on from there to where the plan has it.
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
-- dx, dy: how far it was carried.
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

-- Taken apart (Pieces.lua): the plate stays up while its pieces are dragged about.
function K.SetApart(on)
	apart = on and true or false
	K.Measure()
end

local vesselWas = {}
function K.Apply()
	if box and not K.undressed[box] then UI.SetFill(box, ns.CockpitGraphite) end
	if flap and not K.undressed[flap] then UI.SetFill(flap, ns.CockpitGraphite) end
	-- Docking or undocking the blades moves the tracked buffs to the other edge; another size or side for
	-- the bars moves every piece.
	local docks = T.db.arrange and T.db.blades
	local scale, side = T.db.cockpitScale or 1, T.db.barsSide or ""
	local swingOn, joinedOn = T.db.swing and true or false, T.db.joined and true or false
	local vesselChanged = vesselWas.set and (vesselWas.scale ~= scale or vesselWas.side ~= side
		or vesselWas.swing ~= swingOn or vesselWas.joined ~= joinedOn)
	local changed = (docksWas ~= nil and docksWas ~= docks) or vesselChanged
	docksWas = docks
	vesselWas.set, vesselWas.scale, vesselWas.side, vesselWas.swing, vesselWas.joined = true, scale, side, swingOn, joinedOn
	if changed then
		-- Every seat moves: the pieces are seated at once (Move.Sync measures the cockpit after), not a frame on.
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
	if key == "buffs" then return plan ~= nil and plan.buffsIn ~= "over" and not ns.char.loose.buffs end
	if key == "bars" then return plan ~= nil and plan.rects.barsWing ~= nil end
	if key == "swing" then return plan ~= nil and plan.rects.swing ~= nil end
	if key == "stances" and plan ~= nil and plan.bare then return false end
	return not ns.char.loose[key == "essential" and "essential" or key]
end

function T:BarsHousing()
	if not (flapPlan and flapPlan.rects.barsWing) then return nil end
	local loose = ns.char and ns.char.loose
	if loose and loose.bars then return nil end
	return flap
end

function T:CockpitCast()
	if not (casting and plan) then return nil end
	return plan.castSide, plan.castGap
end

-- The plan the plate was last drawn from (Pieces.lua's sockets), or nil.
function K.Plan() return plan end

-- Is the cast bar's row held open after a cast, waiting for the next one? (Layout.Casting asks.)
function K.CastHeld()
	return castEnded ~= nil and GetTime() - castEnded < CAST_HOLD
end

-- A housing of the family's make (the bar housing's), in the theme's look; its fill the HUD's graphite,
-- solid when the cockpit doesn't follow the Background setting.
local function Boxed(frame)
	UI.Panel(frame, HOUSING)
	UI.SetFill(frame, ns.CockpitGraphite)
	if Shy.Chrome then
		local cid = frame == box and "shydock-cockpit" or frame == flap and "shydock-bars" or nil
		if cid then Shy.Chrome.Bind(cid, frame) end
	end
end

-- The plate's housing, made as it first shows. What stood by its edge before (the wing's floor, the light) stands
-- by it again.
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

-- A row's area: invisible, the gold light's home.
local function Area()
	local slot = CreateFrame("Frame", nil, box)
	slot:SetFrameLevel(box:GetFrameLevel() + 1)
	return slot
end

function K.Start()
	box = CreateFrame("Frame", "ShyDockCockpit", UIParent)
	-- BACKGROUND: under every frame seated in it.
	box:SetFrameStrata("BACKGROUND")
	box:SetFrameLevel(5)
	box:EnableMouse(false)
	box:Hide()
	K.undressed[box] = true
	-- The display's block: its frame. And the cast bar's row's, for when it stands apart from the block.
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
	-- The hand row's own frame stands beside the plate's frame, not in it: it shows while the plate is out of sight.
	box.shyCast = Steel(UIParent)
	K.frame = box

	gems = Area()
	K.gems = gems
	tiles = Area()
	tiles:Hide()
	K.tiles = tiles
	buffs = Area()
	buffs:Hide()
	K.buffs = buffs

	-- The wing's floor: as wide as has slid out, darker than the plate, with a groove where it joins.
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
	-- A foot's paint, though it stands on its side.
	local function Floor() UI.PaintFoot(wing.floor, wing.groove, wing.lip) end
	Floor()
	-- (Painted as it shows, if it's shut.)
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

	-- The tracked bars' flap: the plate's make, beside it, and its rib; or their home of their own in a layout by
	-- role, which shows with the plate down too. Its own frame, hidden with the plate where it is the plate's (Down).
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
	driver:RegisterUnitEvent("UNIT_AURA", "player")   -- every nameplate and raid member would wake it otherwise
	-- All vessel rows and totems that combat visibility settings can show or hide.
	local rowFrames = { "MultiCastActionBarFrame" }
	for _, def in ipairs(ns.Layout.ROWS) do
		if def.frame then rowFrames[#rowFrames + 1] = def.frame end
		if def.stead then rowFrames[#rowFrames + 1] = def.stead end
	end
	-- Move.Sync measures the plate from the plan it seats the pieces by: a sync due next frame is the plate's
	-- measure too, and the plate isn't planned twice in a frame. With only a settle's sync to come, it is measured itself.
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
			-- The plate is drawn again only where the fight's edge changes it: a row shown in fights only, or
			-- after a fight that drew it while the game kept rects to itself and the cast bar's size could not be set.
			local owed = K.owed
			K.owed = nil
			if not (ns.Layout.FightShows(rowFrames) or (not fighting and owed)) then return end
			-- (The pieces seated again with it: the stance bar, held through the fight, back at its seat after.)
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
	-- A look dressed anew rests its light; a fight already on brightens it again.
	Shy:On("SHY_THEME", function() LightStrength(true) end)
	EventRegistry:RegisterCallback("CooldownViewerSettings.OnDataChanged", function()
		C_Timer.After(0, Changed)
	end, K)
	local function SoonChanged()
		C_Timer.After(0, Changed)
	end
	-- Never attach HookScript/SetScript to Blizzard CooldownViewer, PersonalResourceDisplay, or CastingBar frames:
	-- Blizzard calls Frame:SetShown(secretBool) in combat and the engine blocks it if addon script handlers exist.
	-- Use safe method post-hooks (hooksecurefunc) and unit/game events instead.
	local function SafeHook(frame, method, fn)
		if frame and type(frame[method]) == "function" then hooksecurefunc(frame, method, fn) end
	end
	for _, name in ipairs({ "EssentialCooldownViewer", "UtilityCooldownViewer" }) do
		local viewer = rawget(_G, name)
		if viewer then
			-- Keep cooldown viewers above action bars (MEDIUM) out of combat.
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
	-- Poll display and tracked bars briefly after relevant events or safe method calls, then rest.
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
		PollDisplay()   -- baseline: only subsequent changes trigger Redisplay
	end
	if BuffBarCooldownViewer then
		SafeHook(BuffBarCooldownViewer, "Show", Look)
		SafeHook(BuffBarCooldownViewer, "Hide", Look)
		SafeHook(BuffBarCooldownViewer, "SetShown", Look)
		SafeHook(BuffBarCooldownViewer, "RefreshLayout", Look)
	end
	-- SetLook resets the cast bar's size: remember the new original, then size it again. A cast beginning
	-- opens the bar's row in the plate at once; the cast ending closes it after a brief hold.
	local bar = PlayerCastingBarFrame
	if bar then
		local function CastShown()
			if casting then SizeCast(plan) end
			castEnded = nil
			Changed()
		end
		local function Ended()
			if not (plan and plan.casting) then return end
			if castEnded and GetTime() - castEnded < CAST_HOLD then return end
			castEnded = GetTime()
			C_Timer.After(CAST_HOLD + 0.05, Changed)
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

-- Layout mode's undo: the cockpit keeps its place and size in its own settings.
if Shy.HUD.Undo then
	Shy.HUD.Undo.Keeper({
		id = "shydock-cockpit", title = "Cooldown manager",
		take = function() return { x = T.db.cockpitX, top = T.db.cockpit, scale = T.db.cockpitScale } end,
		put = function(kept)
			if type(kept) ~= "table" then return end
			local sized = kept.scale ~= T.db.cockpitScale
			T.db.cockpitX, T.db.cockpit, T.db.cockpitScale = kept.x, kept.top, kept.scale
			-- (The size is a setting: every drawing of the vessel follows.)
			if sized then T:Apply() elseif ns.Move then ns.Move.Sync() end
			if ns.Arrange then ns.Arrange.Soon("cockpit undone") end
		end,
	})
end
