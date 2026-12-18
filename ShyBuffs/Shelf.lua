-- The shelf beside the minimap: your buffs, with your debuffs in a row under them.
--
--     [f][f][long][long][long][weapon] [B] +---- minimap ----
--                 [debuff][debuff][debuff] [D]
--
-- Order from the minimap outward: weapon enchant, timed buffs soonest to expire first, then permanent buffs. Rows
-- wrap downward. Four styles (T.db.look: run, pills, bars, watch), each built the first time it's used.
-- Buffs and debuffs are two HUD windows, each with a handle at its row's start. A click slides the row in or out,
-- in combat too. A drag moves the window. Debuffs dock under the buffs through ShyCore's dock.
-- Buffs dock beside the minimap's panel. Rows shorten to stay clear of nearby HUD pieces (Line, HUD.DockRoom), and
-- the slots past their end fold onto more lines (BEYOND, S.Fold). A row runs away from what it rests against.
-- Each row is an aura container in a sliding frame (the lay) inside a frame that clips while it moves (the veil).
-- A tucked-away row is hidden so the game stops laying it out.
-- The game can make the buff rows' height secret in combat. A status bar still accepts it, so the debuffs hang from
-- one. The windows and movers use our own sizes, so their positions stay readable.
-- Exports S.End, S.Side, S.OnSide, S.Beyond, S.Place, S.Fold, S.Lines, S.Shape, S.Seat and S.After for what sits
-- past the buffs, and S.Under, S.Apply, S.Start.

local ADDON, ns = ...
local T, K = ns.T, ns.Kit
local HUD, Skin, UI, Theme = Shy.HUD, Shy.Skin, Shy.UI, Shy.Theme
local C = UI.colors

local S = {}
ns.Shelf = S

local ICON = 26                  -- icon size at default scale; the Size setting scales the row
local GAP, APART = 3, 9          -- between two icons, and above the debuffs
-- A row no taller than this is empty. An empty container is about one unit square.
local NONE = 4
-- Gap bar fill range in row units. empty: an empty row's height. floor: just under it, so the bar never reads as
-- zero. least: the smallest real row (a bar), where the gap is full.
local ROWS = { floor = 0.9, empty = 1, least = 18 }
local PER_ROW = 8
local LASTING = 30 * 86400       -- any duration counts as timed; no duration means permanent
local WIDTH = PER_ROW * ICON + (PER_ROW - 1) * GAP
local PILL = 64                  -- pill width
local WATCH = 30                 -- watch-style icon size
local BAR_GAP = 1                -- one pixel, so bars read as one list

-- edge: how far past a row's start it still draws (an icon's glow), and where it tucks under. deep: the depth
-- bar's range in row units. spill: how far a veil reaches past its window. follow: frames to keep updating depth.
local PULL = { edge = 3, deep = 2000, spill = 1600, follow = 6 }

-- keep: slots past the rows' end (give, missing, ask) always left free, so the rows don't jump as these come and go.
local BEYOND = { keep = 3 }

-- Handles. ends, sides: texels the art's rounded ends and sides take (two per unit). shade: chevron shadow.
-- out, away: how much class color shows while the row is out or tucked away. glow: mouseover light.
local SPINE = { width = 14, gap = 4, least = 26, ends = 14, sides = 7, caret = 10, shade = 0.55,
	out = 0.85, away = 0.28, press = UI.PRESS, glow = 0.18, fade = UI.MOTION.quick }
local CARET = { out = { 1, 1, 1 }, away = { 0.6, 0.62, 0.66 } }
local TURN = { right = math.pi / 2, left = -math.pi / 2 }

-- The empty pulled-away debuff row (Ghost). linger: seconds it stays after you let go. line: line strength.
local GHOST = { linger = 4, fade = 0.25, alpha = 0.85, line = 0.7, size = 12, words = "No debuffs" }

-- near: the handle's corner. foot: the veil's far bottom corner. toward: x sign toward the handle.
-- inward, outward: the chevron's direction to tuck under the handle and to come back out.
local SIDES = {
	LEFT = { near = "TOPRIGHT", far = "TOPLEFT", foot = "BOTTOMLEFT", toward = 1, across = "Left", inward = "right", outward = "left" },
	RIGHT = { near = "TOPLEFT", far = "TOPRIGHT", foot = "BOTTOMRIGHT", toward = -1, across = "Right", inward = "left", outward = "right" },
}

local SLOTS = { AuraContainerItemEnchantmentSlot.MainHand, AuraContainerItemEnchantmentSlot.OffHand }

-- Piece specs per style (Kit.Maker or Kit.BarMaker). row: line height. rows, harms: lines kept for buffs and
-- debuffs. step: a piece plus its gap. fewest: the least a line is cut to (Line). body: a piece's height without
-- its timer; handles are this tall.
local LOOKS = {
	run = {
		coating = { size = ICON, time = "under", drain = true, plain = true, cancel = true, arrive = true, shelf = "buffs" },
		long = { size = ICON, time = "under", drain = true, plain = true, cancel = true, arrive = true, shelf = "buffs" },
		forever = { size = ICON, plain = true, cancel = true, arrive = true, shelf = "buffs" },
		harm = { size = ICON, time = "under", drain = true, plain = true, harm = true, arrive = true, shelf = "harm" },
		row = ICON + K.DRAIN + K.TIME_UNDER + GAP, rows = 3, harms = 2, step = ICON + GAP, fewest = 4,
		body = ICON + K.DRAIN,
	},
	pills = {
		coating = { size = ICON, pill = PILL, time = "beside", plain = true, cancel = true, arrive = true, shelf = "buffs" },
		long = { size = ICON, pill = PILL, time = "beside", plain = true, cancel = true, arrive = true, shelf = "buffs" },
		-- No timer, so the pill is just the icon on its plate.
		forever = { size = ICON, pill = ICON + 2 * K.PILL_PAD, plain = true, cancel = true, arrive = true, shelf = "buffs" },
		harm = { size = ICON, pill = PILL, time = "beside", plain = true, harm = true, arrive = true, shelf = "harm" },
		row = ICON + 2 * K.PILL_PAD + GAP, rows = 5, harms = 2, step = PILL + GAP, fewest = 2,
		line = 4 * PILL + 3 * GAP, body = ICON + 2 * K.PILL_PAD,
	},
	watch = {
		coating = { size = WATCH, time = "foot", watch = true, cancel = true, arrive = true, shelf = "buffs" },
		long = { size = WATCH, time = "foot", watch = true, cancel = true, arrive = true, shelf = "buffs" },
		forever = { size = WATCH, plain = true, cancel = true, arrive = true, shelf = "buffs" },
		harm = { size = WATCH, time = "foot", watch = true, harm = true, arrive = true, shelf = "harm" },
		row = WATCH + GAP, rows = 3, harms = 2, step = WATCH + GAP, fewest = 4, body = WATCH,
	},
	bars = {
		coating = { width = WIDTH, time = true, cancel = true, arrive = true, shelf = "buffs" },
		long = { width = WIDTH, time = true, cancel = true, arrive = true, shelf = "buffs" },
		forever = { width = WIDTH, cancel = true, arrive = true, shelf = "buffs" },
		harm = { width = WIDTH, time = true, harm = true, arrive = true, shelf = "harm" },
		row = K.BAR + BAR_GAP, rows = 10, harms = 4, body = K.BAR,
		bars = true,
	},
}

-- What sits past the buffs, in the same style (Kit.Entry). out: gap past the buffs. between: between give and missing.
local SIDE = 180   -- bar width past the bars: fits a full name and its time
local SHAPES = {
	run = { kind = "icon", size = ICON, gap = GAP, out = 8, between = 4 },
	watch = { kind = "icon", size = WATCH, gap = GAP, out = 8, between = 4 },
	pills = { kind = "pill", size = ICON, pill = PILL, gap = GAP, out = 8, between = 4 },
	bars = { kind = "bar", size = K.BAR, width = SIDE, gap = BAR_GAP, out = 3, between = BAR_GAP, down = true },
}

S.LOOKS, S.WIDTH, S.GAP, S.APART, S.PULL, S.SPINE, S.SIDES, S.GHOST = LOOKS, WIDTH, GAP, APART, PULL, SPINE, SIDES, GHOST

local box, hbox                  -- the buffs' window, and the debuffs' window
local sided = {}                 -- S.OnSide callbacks
local made = {}                  -- style -> { buffs = container, harm = debuff container }, built on first use
local set = setmetatable({}, { __mode = "k" })   -- frame -> the width Refit gave it
local depth                      -- the status bar the debuffs hang from under the buffs
local apart                      -- below it, the gap above the debuffs (none under an empty row)
-- Each row: hidden flag, window, veil, lay, handle (pull), the mover's frame (area), side, and out (1 out, 0 tucked).
local parts = {
	buffs = { key = "buffsTucked", out = 1, side = "LEFT" },
	harm = { key = "debuffsTucked", out = 1, side = "LEFT", harm = true },
}

-- Returns the width a handle takes at its row's start.
local function Room()
	return SPINE.width + SPINE.gap
end

local function Scale()
	return T.db.size / ICON
end

local function Look()
	return LOOKS[T.db.look] and T.db.look or "run"
end

local NONE_FIT = {}

-- How many pieces fit on one line in a style's default layout.
local function Across(L)
	return math.floor(((L.line or WIDTH) + GAP) / L.step + 0.5)
end

-- Returns buffs per line, buff lines, debuff lines, and loose debuffs per line. T.db.fit if set, else the style's.
local function Fitted()
	local L = LOOKS[Look()]
	local fit = T.db.fit or NONE_FIT
	local full = L.line or WIDTH
	local line, harm = full, full
	if L.step then
		if fit.across then line = fit.across * L.step - GAP end
		if fit.harmAcross then harm = fit.harmAcross * L.step - GAP end
	end
	return line, fit.lines or L.rows, fit.harms or L.harms, harm
end

-- Never read back: the debuffs hang from a size the game may make secret.
local function Tall(part)
	local _, lines, harms = Fitted()
	return (part.harm and harms or lines) * LOOKS[Look()].row * Scale()
end

local function Way(part)
	return SIDES[part.side]
end

-- Whether a row is switched on in settings.
local function Wanted(part)
	if part.harm then return T.db.debuffs and true or false end
	return (T.db.shelf or T.db.missing or T.db.give or T.db.offer) and true or false
end

local function Away(part)
	return T.db[part.key] == true
end

-- In ShyCore's dock, dockedBy is what a docked box hangs from.
local function Under()
	return hbox ~= nil and HUD.Docked(hbox) ~= nil and hbox.dockedBy == box
end

-- Debuffs standing on their own: placed, docked to another piece, or being dragged.
local function Loose()
	return hbox ~= nil and (HUD.IsDragging(hbox) or not Under())
end

-- Placed with nothing holding it, so its handle is its anchor. Defaults to the debuffs.
local function Free(part)
	if part and not part.harm then
		return box ~= nil and not HUD.IsDragging(box) and HUD.Docked(box) == nil and HUD.IsPlaced(box)
	end
	return hbox ~= nil and not HUD.IsDragging(hbox) and HUD.Docked(hbox) == nil
end

local Turn, Haunt, Examples
local Plan, Keep, Flowed, Sided   -- defined above S.Start
-- None while ShyDock puts the map low. The buffs then stay top right instead of dropping onto the action bars.
local function MapBox()
	if Shy.Console.MapLow() then return nil end
	return MinimapCluster and HUD.Adopted(MinimapCluster) or nil
end

-- How many UIParent units one unit of `frame` is.
local function Scaled(frame)
	return frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- Returns the center and top of a row's handle in UIParent units. A flip keeps x in place.
local function Handle(part)
	part = part or parts.harm
	local own, way = part.box, Way(part)
	if not way then return nil end
	local k = Scaled(own)
	local near, top = way.toward == 1 and own:GetRight() or own:GetLeft(), own:GetTop()
	if not (near and top) or issecretvalue(near) or issecretvalue(top) then return nil end
	return { near * k - way.toward * (part.pull.wide or SPINE.width) * k / 2, top * k }
end

local function Halves(part)
	local at = part.box
	local left, right = at:GetLeft(), at:GetRight()
	if not (left and right) then return part.side end
	local k = at:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return (left + right) / 2 * k < UIParent:GetWidth() / 2 and "RIGHT" or "LEFT"
end

local RUNS = { RIGHT = "LEFT", LEFT = "RIGHT" }

-- Undocked with nothing beside it: the handle sets the direction and stays where you dropped it.
local function Alone(part)
	if not Free(part) then return false end
	if part.harm then return true end
	local against, level = HUD.Against(part.box)
	return not (RUNS[against] or RUNS[level])
end

-- The side a row runs from, or while dragging, where it would land. It runs away from what it rests against, else
-- from the nearer screen edge. Docked debuffs follow the buffs. A dragged row flips around its handle (Regrip).
local function SideOf(part)
	if part.harm and not Loose() then return parts.buffs.side end
	if not part.box then return part.side end
	local against, level = HUD.Against(part.box)
	local held = part.side and HUD.IsDragging(part.box)
	-- Near a seat it would join it waits, since flipping there would leave the seat. Dropping decides.
	if held and (RUNS[against] or RUNS[level] or part.box.docking) then return part.side end
	if held or (part.side and Alone(part)) then
		local at = Handle(part)
		if not at then return part.side end
		return at[1] < UIParent:GetWidth() / 2 and "RIGHT" or "LEFT"
	end
	if RUNS[against] or RUNS[level] then return RUNS[against] or RUNS[level] end
	if part.harm or HUD.IsPlaced(part.box) or HUD.IsDragging(part.box) then return Halves(part) end
	return "LEFT"
end

-- Re-anchors an undocked row so its handle's center is back at `at` and saves that, so a flip or resize keeps it.
local function Pin(at, part)
	part = part or parts.harm
	if not (at and Free(part)) then return end
	local own = part.box
	local now = Handle(part)
	local way, k = Way(part), Scaled(own)
	local x = at[1] + way.toward * (part.pull.wide or SPINE.width) * k / 2
	if now and math.abs(now[1] - at[1]) < 0.5 and math.abs(now[2] - at[2]) < 0.5 then return end
	own:ClearAllPoints()
	own:SetPoint(way.near, UIParent, "BOTTOMLEFT", x / k, at[2] / k)
	HUD.Release(own)
end

-- Picks a dragged, flipped row up again with its handle's center at `at`, still under the mouse.
local function Regrip(part, at)
	local own = part.box
	local way, k = Way(part), Scaled(own)
	local x = at[1] + way.toward * (part.pull.wide or SPINE.width) * k / 2
	own:StopMovingOrSizing()
	own:ClearAllPoints()
	own:SetPoint(way.near, UIParent, "BOTTOMLEFT", x / k, at[2] / k)
	own:StartMoving()
end

-- Both skip spells on your "Never show" list.
local function Filters()
	local never = ns.Never and ns.Never.Set() or nil
	return { maxDuration = LASTING, excludeSpellIDs = never }, { includeSpellIDs = T.db.known.forever, excludeSpellIDs = never }
end

local function With(spec, more)
	local out = {}
	for key, value in pairs(spec) do out[key] = value end
	for key, value in pairs(more) do out[key] = value end
	return out
end

local function Build(look)
	local L = LOOKS[look]
	local function Row(part)
		local way = Way(part)
		local c = K.Container(part.lay, { point = way.near, across = way.across, up = "Down", line = L.line or WIDTH })
		K.Place(c, part.lay, way.near, 0, 0)
		return c
	end
	local c, h = Row(parts.buffs), Row(parts.harm)
	local timed, kept = Filters()
	local coat = With(L.coating, { steel = Skin.colors.on })
	if L.bars then
		for _, slot in ipairs(SLOTS) do K.AddCoating(c, slot, K.BarMaker(coat), { WIDTH, K.BAR }) end
		K.CoatingLayout(c, {
			placement = CustomAuraContainerItemEnchantmentPlacement.BeforeAuraGroups,
			elementSpacing = BAR_GAP, groupSpacing = BAR_GAP, lineSpacing = BAR_GAP, groupLineSpacing = BAR_GAP,
			elementWidth = WIDTH, elementHeight = K.BAR,
		})
		K.AddGroup(c, "long", "HELPFUL", K.BarGroup(With(L.long, { gap = BAR_GAP, filters = timed, sort = AuraContainerSortMethod.ExpirationOnly })))
		K.AddGroup(c, "forever", "HELPFUL", K.BarGroup(With(L.forever, { gap = BAR_GAP, filters = kept, sort = AuraContainerSortMethod.NameOnly })))
		K.AddGroup(h, "harm", "HARMFUL", K.BarGroup(With(L.harm, { gap = BAR_GAP })))
		return { buffs = c, harm = h }
	end
	-- A group piece apart from its filters, so the enchant lays out as part of the row.
	local piece = K.Group(coat)
	for _, slot in ipairs(SLOTS) do
		K.AddCoating(c, slot, piece.initializeFrame, { piece.layout.elementWidth, coat.size })
	end
	K.CoatingLayout(c, {
		placement = CustomAuraContainerItemEnchantmentPlacement.BeforeAuraGroups,
		elementSpacing = GAP, groupSpacing = GAP, lineSpacing = GAP, groupLineSpacing = GAP,
		elementWidth = piece.layout.elementWidth, elementHeight = piece.layout.elementHeight,
	})
	K.AddGroup(c, "long", "HELPFUL", K.Group(With(L.long, { gap = GAP, filters = timed, sort = AuraContainerSortMethod.ExpirationOnly })))
	K.AddGroup(c, "forever", "HELPFUL", K.Group(With(L.forever, { gap = GAP, filters = kept, sort = AuraContainerSortMethod.NameOnly })))
	K.AddGroup(h, "harm", "HARMFUL", K.Group(With(L.harm, { gap = GAP })))
	return { buffs = c, harm = h }
end

-- Only the current style's rows are watched.
local function Set(pair, on)
	local scale = Scale()
	K.Scale(pair.buffs, scale)
	K.Scale(pair.harm, scale)
	local buffs = T.db.shelf and true or false
	local debuffs = T.db.debuffs and true or false
	K.Enable(pair.buffs, "long", buffs)
	K.Enable(pair.buffs, "forever", buffs)
	for _, slot in ipairs(SLOTS) do K.EnableCoating(pair.buffs, slot, buffs) end
	K.Enable(pair.harm, "harm", debuffs)
	K.Watch(pair.buffs, "player", on and buffs)
	K.Watch(pair.harm, "player", on and debuffs)
end

-- The game hides the rows' height from us, so two status bars place the debuffs: the depth bar as tall as the
-- rows, and the gap bar below it. In layout mode they go below the whole buff window so the windows never overlap.
local hung   -- whether the debuffs' veil is anchored to the gap bar yet
local function Tell()
	if not depth then return end
	local buffs, pair = parts.buffs, made[Look()]
	local tall, room, readable = 0, ROWS.empty, true
	if HUD.Sampling(box) then
		tall, room = Tall(parts.buffs) / Scale(), ROWS.least
	elseif pair and T.db.shelf and buffs.out > 0 and buffs.lay:IsShown() then
		tall = pair.buffs:GetHeight()
		room = tall
		readable = not issecretvalue(tall)
		if readable then
			tall = tall * buffs.out
			room = tall > ROWS.empty and tall or ROWS.empty
		end
	end
	if not readable or tall ~= depth.told then
		depth:SetValue(tall)
		depth.told = readable and tall or nil
	end
	if not readable or room ~= apart.told then
		apart:SetValue(room)
		apart.told = readable and room or nil
	end
	if Loose() or hung then return end
	hung = true
	-- The depth fill starts one unit long so it's never zero; that unit comes off here. The row starts a handle in.
	local scale, way = Scale(), Way(parts.harm)
	local veil = parts.harm.veil
	veil:ClearAllPoints()
	veil:SetPoint(way.near, apart:GetStatusBarTexture(), way.toward == 1 and "BOTTOMRIGHT" or "BOTTOMLEFT",
		way.toward * (PULL.edge - Room()), scale + PULL.edge)
end

-- The game lays a row out a frame or two after a change, with no event. So depth is followed for a few frames.
local follow = 0
local teller = CreateFrame("Frame")
teller:Hide()
teller:SetScript("OnUpdate", Shy.Clocked("buffs: the debuffs kept under the buffs", function(self)
	Tell()
	Haunt()   -- an empty pulled-away row may need to show
	Examples()   -- samples hide once real auras arrive
	follow = follow - 1
	if follow <= 0 then self:Hide() end
end))
local function Stir()
	follow = PULL.follow
	teller:Show()
end

local function Px(frame)
	local per = Shy.Per(frame)
	return per and 1 / per or 1
end

-- The chevron and its shadow, nudged a pixel in its direction while pressed.
local function Seat(pull)
	local px = Px(pull)
	local x = pull.pressed and (pull.way == "right" and px or -px) or 0
	pull.caret:ClearAllPoints()
	pull.caret:SetPoint("CENTER", pull, "CENTER", x, 0)
	pull.shade:ClearAllPoints()
	pull.shade:SetPoint("CENTER", pull, "CENTER", x, -px)
end

local Fade = Shy.Clocked("buffs: a handle changing", function(pull, elapsed)
	pull.t = math.min(1, pull.t + elapsed / SPINE.fade)
	local p = Shy.Drawer.Ease(pull.t)
	local a, b, now = pull.from, pull.goal, pull.now
	for i = 1, 3 do now[i] = a[i] + (b[i] - a[i]) * p end
	pull.fill:SetVertexColor(now[1], now[2], now[3])
	if pull.t >= 1 then pull:SetScript("OnUpdate", nil) end
end)

local function Hue(part)
	if part.harm then return C.bad[1], C.bad[2], C.bad[3] end
	return Theme.Accent()
end

-- `now`: skip the fade.
local function Ink(pull, now)
	local part, over = pull.part, pull.over
	local out = part.to ~= 0
	pull.open = out
	local k = (out and SPINE.out or SPINE.away) * (pull.pressed and SPINE.press or 1)
	local r, g, b = Hue(part)
	local goal = { r * k, g * k, b * k }
	if now or not pull.now then
		pull:SetScript("OnUpdate", nil)
		pull.now = goal
		pull.fill:SetVertexColor(goal[1], goal[2], goal[3])
	else
		pull.from, pull.goal, pull.t = { pull.now[1], pull.now[2], pull.now[3] }, goal, 0
		pull:SetScript("OnUpdate", Fade)
	end
	pull.glow:SetShown(over == true)
	UI.Tint(pull.rim, over and C.hot or Theme.skin.metal)
	local c = (out or over) and CARET.out or CARET.away
	pull.caret:SetVertexColor(c[1], c[2], c[3])
end

-- The chevron points where a click sends the row, turning `p` of the way round as it slides.
local function Point(part, p)
	local pull, way = part.pull, Way(part)
	local to = Away(part) and way.outward or way.inward
	local from = to == way.inward and way.outward or way.inward
	local turn = TURN[to]
	if p and p < 1 then turn = TURN[from] + (turn - TURN[from]) * p end
	pull.caret:SetRotation(turn)
	pull.shade:SetRotation(turn)
	pull.way = to
	Seat(pull)
end

-- `join` "top": the top half of one bar (rounded end up, flat seamed bottom). "foot": the bottom half.
local function Fit(pull, tall, join)
	local px = Px(pull)
	local function Whole(v) return math.max(1, math.floor(v / px + 0.5)) * px end
	local h = Whole(tall)
	pull.wide, pull.tall = Whole(SPINE.width), h   -- stored because the size is never read back
	pull:SetSize(pull.wide, h)
	local paint = pull.paint
	paint:ClearAllPoints()
	if join then
		local edge = join == "top" and "TOP" or "BOTTOM"
		paint:SetPoint(edge .. "LEFT")
		paint:SetPoint(edge .. "RIGHT")
		paint:SetHeight(2 * h)
	else
		paint:SetAllPoints()
	end
	pull.seam:SetShown(join ~= nil)
	if join then
		local edge = join == "top" and "BOTTOM" or "TOP"
		pull.seam:ClearAllPoints()
		pull.seam:SetPoint(edge .. "LEFT", pull, edge .. "LEFT", px, 0)
		pull.seam:SetPoint(edge .. "RIGHT", pull, edge .. "RIGHT", -px, 0)
		pull.seam:SetHeight(px)
		if join == "top" then pull.seam:SetColorTexture(0, 0, 0, 0.75) else pull.seam:SetColorTexture(1, 1, 1, 0.14) end
	end
	Seat(pull)
end

-- Positions a lay `x` toward its handle, its near corner on its veil's, `edge` inward.
local function Put(part, x)
	local way = Way(part)
	part.lay:ClearAllPoints()
	part.lay:SetPoint(way.near, part.veil, way.near, way.toward * (x - PULL.edge), -PULL.edge)
end

-- How far a row slides to vanish under its veil's edge, in the lay's units. Includes ask and give past the buffs.
-- Where the position is secret, a window and more.
local function Reach(part)
	local lay, left = part.lay, part.side == "LEFT"
	local s = lay:GetEffectiveScale()
	local edge = left and part.veil:GetRight() or part.veil:GetLeft()
	local reach = left and lay:GetLeft() or lay:GetRight()
	local most = (set[part.box] or (LOOKS[Look()].line or WIDTH) * Scale() + Room()) + 2 * PULL.edge + (part.harm and 0 or WIDTH)
	if not (edge and reach) or issecretvalue(edge) or issecretvalue(reach) then return most end
	edge, reach = edge * part.veil:GetEffectiveScale(), reach * s
	for _, child in ipairs({ lay:GetChildren() }) do
		if child:IsShown() then
			local at = left and child:GetLeft() or child:GetRight()
			if at and not issecretvalue(at) then
				at = at * child:GetEffectiveScale()
				reach = left and math.min(reach, at) or math.max(reach, at)
			end
		end
	end
	return math.abs(edge - reach) / s
end

local Move = Shy.Clocked("buffs: a row slid away or back", function(mover, elapsed)
	local part = mover.part
	part.t = math.min(1, part.t + elapsed / part.time)
	local p = Shy.Drawer.Ease(part.t)
	part.out = part.from + (part.to - part.from) * p
	Put(part, (1 - part.out) * part.reach)
	Point(part, p)
	if part.t >= 1 then
		mover:Hide()
		if part.to == 0 then part.lay:Hide() end
		Put(part, 0)
		part.veil:SetClipsChildren(false)
	end
	if not part.harm then Tell() end
end)

local function Slide(part, away)
	local to = away and 0 or 1
	if part.to == to and not part.mover:IsShown() and part.out == to then
		Point(part)
		return
	end
	-- A slide reversed partway takes only the remaining time.
	part.time = (away and Shy.Drawer.BACK or Shy.Drawer.OUT) * math.max(0.25, math.abs(to - part.out))
	Point(part, 0)
	if not away and not part.lay:IsShown() then
		K.Hush()   -- shown again, the game re-lays every icon; none should play its arrival slide
		Put(part, 0)
		part.lay:Show()
		part.reach = Reach(part)
		part.out = 0
		Put(part, part.reach)
	elseif not part.mover:IsShown() then
		part.reach = Reach(part)
	end
	part.from, part.to, part.t = part.out, to, 0
	Ink(part.pull)
	part.veil:SetClipsChildren(true)
	part.mover:Show()
	if not part.harm then Stir() end
end

local function Settle(part)
	part.mover:Hide()
	part.veil:SetClipsChildren(false)
	part.out = Away(part) and 0 or 1
	part.to = part.out
	Put(part, 0)
	part.lay:SetShown(part.out == 1)
	Point(part)
	Ink(part.pull, true)
end

-- The empty pulled-away debuff row: a fading line from the handle with a label, showing which way it grows.
-- Never while there are debuffs.
local function Empty(part)
	local pair = made[Look()]
	if not pair then return true end
	local tall = pair[part.harm and "harm" or "buffs"]:GetHeight()
	if issecretvalue(tall) then return false end
	return tall <= NONE
end

local function Haunts()
	local part = parts.harm
	if not (hbox and hbox:IsShown() and Loose() and Wanted(part)) or HUD.IsUnlocked() then return false end
	local held = HUD.IsDragging(hbox) or part.pull.over or (part.lingers and GetTime() < part.lingers)
	return held and Empty(part) or false
end

local Glide = Shy.Clocked("buffs: the empty debuffs' row coming and going", function(ghost, elapsed)
	local step = elapsed / GHOST.fade * GHOST.alpha
	local a = ghost.goal > ghost.alpha and math.min(ghost.goal, ghost.alpha + step) or math.max(ghost.goal, ghost.alpha - step)
	ghost.alpha = a
	ghost:SetAlpha(a)
	if a == ghost.goal then
		ghost:SetScript("OnUpdate", nil)
		if a == 0 then ghost:Hide() end
	end
end)

local function Shade(ghost, way)
	local c = C.bad
	local strong, none = CreateColor(c[1], c[2], c[3], GHOST.line), CreateColor(c[1], c[2], c[3], 0)
	if way.toward == 1 then ghost.line:SetGradient("HORIZONTAL", none, strong) else ghost.line:SetGradient("HORIZONTAL", strong, none) end
end

local function Ghost(wide, tall)
	local part = parts.harm
	local ghost, way, pull = part.ghost, Way(part), part.pull
	local px = Px(pull)
	ghost:ClearAllPoints()
	ghost:SetPoint(way.near, pull, way.far, -way.toward * SPINE.gap, 0)
	if wide then ghost:SetWidth(math.max(1, wide)) end
	ghost:SetHeight(math.max(1, tall))
	ghost.line:SetHeight(px)
	ghost.words:ClearAllPoints()
	ghost.words:SetPoint(way.toward == 1 and "RIGHT" or "LEFT", ghost, way.toward == 1 and "RIGHT" or "LEFT", -way.toward * SPINE.gap, 0)
	ghost.words:SetJustifyH(way.toward == 1 and "RIGHT" or "LEFT")
	Shade(ghost, way)
end

function Haunt()
	local ghost = parts.harm.ghost
	if not ghost then return end
	local goal = Haunts() and GHOST.alpha or 0
	if goal == ghost.goal then return end
	ghost.goal = goal
	if goal > 0 then ghost:Show() end
	ghost:SetScript("OnUpdate", Glide)
end

local function MakeGhost(part)
	local ghost = CreateFrame("Frame", nil, part.box)
	ghost:SetFrameLevel(part.box:GetFrameLevel() + 4)
	ghost.alpha, ghost.goal = 0, 0
	ghost:SetAlpha(0)
	ghost:Hide()
	ghost.line = ghost:CreateTexture(nil, "ARTWORK")
	ghost.line:SetColorTexture(1, 1, 1, 1)
	ghost.line:SetPoint("BOTTOMLEFT")
	ghost.line:SetPoint("BOTTOMRIGHT")
	ghost.words = UI.Text(ghost, GHOST.words, GHOST.size, true, C.dim)
	ghost.words:SetWordWrap(false)
	part.ghost = ghost
end

-- A click slides the row. A press that moves drags the window. Joined, it shows its half of the shared bar.
local function MakePull(part)
	local pull = CreateFrame("Button", nil, part.box)
	pull.part = part
	pull:SetFrameLevel(part.box:GetFrameLevel() + 6)
	pull:RegisterForClicks("LeftButtonUp")
	pull.cut = CreateFrame("Frame", nil, pull)
	pull.cut:SetAllPoints()
	pull.cut:SetClipsChildren(true)
	local paint = CreateFrame("Frame", nil, pull.cut)
	pull.paint = paint
	local function Art(file, layer, sublevel)
		local t = paint:CreateTexture(nil, layer, nil, sublevel)
		UI.Mipped(t, Shy.MEDIA .. file)
		t:SetTextureSliceMargins(SPINE.sides, SPINE.ends, SPINE.sides, SPINE.ends)
		t:SetAllPoints()
		return t
	end
	pull.fill = Art("SpineFill", "BACKGROUND")
	pull.glow = Art("SpineFill", "BACKGROUND", 1)
	pull.glow:SetBlendMode("ADD")
	pull.glow:SetVertexColor(1, 1, 1, SPINE.glow)
	pull.glow:Hide()
	pull.rim = Art("SpineRim", "BORDER")
	pull.seam = paint:CreateTexture(nil, "ARTWORK", nil, 1)
	pull.shade = paint:CreateTexture(nil, "ARTWORK", nil, 2)
	UI.Mipped(pull.shade, Shy.MEDIA .. "GlyphCaret")
	pull.shade:SetSize(SPINE.caret, SPINE.caret)
	pull.shade:SetVertexColor(0, 0, 0, SPINE.shade)
	pull.caret = paint:CreateTexture(nil, "OVERLAY")
	UI.Mipped(pull.caret, Shy.MEDIA .. "GlyphCaret")
	pull.caret:SetSize(SPINE.caret, SPINE.caret)
	pull:SetScript("OnEnter", function(self)
		self.over = true
		Ink(self)
		if part.harm then Haunt() end
	end)
	pull:SetScript("OnLeave", function(self)
		self.over, self.pressed = false, false
		Ink(self)
		Seat(self)
		if part.harm then Haunt() end
	end)
	pull:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		self.pressed = true
		Ink(self, true)
		Seat(self)
	end)
	pull:SetScript("OnMouseUp", function(self)
		self.pressed = false
		Ink(self)
		Seat(self)
	end)
	pull:SetScript("OnHide", function(self) self.pressed = false end)
	pull:SetScript("OnClick", function()
		if HUD.WasDragged(part.box) then return end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		T.db[part.key] = not Away(part)
		Slide(part, Away(part))
	end)
	-- A row grabbed by its handle keeps the handle under the mouse as it pulls away (SHY_HUD_MOVING).
	pull:HookScript("OnMouseDown", function() part.grabbed = true end)
	pull:HookScript("OnMouseUp", function() part.grabbed = false end)
	HUD.Carry(part.box, pull)
	part.pull = pull
end

local function Cover(part, over, tall)
	local way, area = Way(part), part.area
	area:ClearAllPoints()
	area:SetPoint(way.near, over, way.near)
	area:SetPoint(way.far, over, way.far)
	area:SetHeight(tall)
end

-- Under the buffs, the debuffs' handle sits right below the buffs' handle, so the two form one bar.
local function Stand()
	local L = LOOKS[Look()]
	local tall = math.max(SPINE.least, L.body * Scale())
	local buffs, harm = parts.buffs, parts.harm
	local up, down = Wanted(buffs), Wanted(harm)
	buffs.pull:SetShown(up)
	harm.pull:SetShown(down)
	local loose = Loose()
	local joined = up and down and not loose
	local bw, hw = Way(buffs), Way(harm)
	buffs.pull:ClearAllPoints()
	buffs.pull:SetPoint(bw.near, box, bw.near)
	harm.pull:ClearAllPoints()
	if loose then
		harm.pull:SetPoint(hw.near, hbox, hw.near)
	elseif up then
		harm.pull:SetPoint("TOP", buffs.pull, "BOTTOM")
	else
		harm.pull:SetPoint(bw.near, box, bw.near)
	end
	Fit(buffs.pull, tall, joined and "top" or nil)
	Fit(harm.pull, tall, joined and "foot" or nil)
	-- Movers use our own sizes, never anything hung from the game's secret ones.
	Cover(buffs, box, Tall(buffs))
	Cover(harm, hbox, Tall(harm))
	Ghost(set[harm.lay], harm.pull.tall or tall)
	Haunt()
end

-- Reaches past the window's bottom and far end to cover what sits beyond the buffs.
local function Veil(part)
	local way, veil = Way(part), part.veil
	veil:ClearAllPoints()
	veil:SetPoint(way.near, part.box, way.near, way.toward * (PULL.edge - Room()), PULL.edge)
	veil:SetPoint(way.foot, part.box, way.far, -way.toward * PULL.spill, -PULL.spill)
end

-- Layout-mode samples: made-up auras in an empty row. They live in the row's lay, so they hide with it.
-- Entry: spell, seconds left (none: permanent), debuff type. of: the longest duration, which timers measure against.
-- text, hair, under: the timer below an icon, the thin bar above it, their gap.
local EXAMPLE = {
	buffs = { { 1243, 1740 }, { 1126, 1500 }, { 1459, 1080 }, { 14752, 600 }, { 467, 25 }, { 19740 } },
	harm = { { 172, 14, "Magic" }, { 2818, 9, "Poison" }, { 11196, 48, "None" } },
	shapes = {
		run = { kind = "icon", size = ICON }, watch = { kind = "icon", size = WATCH },
		pills = { kind = "pill", size = ICON, pill = PILL }, bars = { kind = "bar", size = K.BAR, width = WIDTH },
	},
	of = 1800, text = 10, hair = 2, under = 1,
}

local function Exampled(part)
	if not (part.box and part.lay) or not HUD.Sampling(part.box) then return false end
	if part.harm then
		if not T.db.debuffs then return false end
	elseif not T.db.shelf then
		return false
	end
	return Empty(part)
end

local function Left(seconds)
	if not seconds then return "" end
	if seconds >= 60 then return math.floor(seconds / 60) .. "m" end
	return seconds .. "s"
end

local function ExampleOf(part)
	local ex = part.example
	if not ex then
		ex = CreateFrame("Frame", nil, part.lay)
		ex.entries = {}
		part.example = ex
	end
	return ex
end
local function ExampleEntry(ex, i)
	local e = ex.entries[i]
	if e then return e, false end
	e = K.Entry(ex)
	e.under = UI.Words(e, UI.NameFont(EXAMPLE.text, "OUTLINE"), C.text, { world = true, justify = "CENTER" })
	e.under:SetPoint("TOP", e.cell, "BOTTOM", 0, -(K.DRAIN + EXAMPLE.under))
	e.hair = e:CreateTexture(nil, "ARTWORK")
	e.hair:SetColorTexture(1, 1, 1, 1)
	e.hair:SetPoint("TOPLEFT", e.cell, "BOTTOMLEFT", 0, -(K.DRAIN - EXAMPLE.hair))
	e.hair:SetHeight(EXAMPLE.hair)
	ex.entries[i] = e
	return e, true
end

-- Built out of sight as the loading screen ends, so the first layout mode only has to lay them out.
local function ExamplesAhead()
	for _, part in pairs(parts) do
		if part.lay and not Exampled(part) then
			local ex = ExampleOf(part)
			ex:Hide()
			for i = 1, #(part.harm and EXAMPLE.harm or EXAMPLE.buffs) do
				local e, new = ExampleEntry(ex, i)
				if new then e:Hide() end
			end
		end
	end
end

local function Example(part)
	local empty = Empty(part)
	if part.empty ~= empty then
		part.empty = empty
		if part.box and HUD.IsUnlocked() then HUD.Update(part.box) end
	end
	local ex = part.example
	if not Exampled(part) then
		if ex then ex:Hide() end
		return
	end
	ex = ExampleOf(part)
	local look, way, scale = Look(), Way(part), Scale()
	local L, shape = LOOKS[look], EXAMPLE.shapes[look]
	local list = part.harm and EXAMPLE.harm or EXAMPLE.buffs
	local _, lines, harms = Fitted()
	local wide = (set[part.lay] or part.lay:GetWidth()) / scale
	local per = L.step and math.max(1, math.floor((wide + GAP) / L.step + 0.5)) or 1
	local count = math.min(#list, per * (part.harm and harms or lines))
	ex:Show()
	-- Only re-laid when its inputs change, since this runs every time the rows move.
	local key = look .. part.side .. scale .. " " .. count .. " " .. per
	if ex.key == key then return end
	ex.key = key
	ex:SetScale(scale)
	ex:ClearAllPoints()
	ex:SetPoint(way.near, part.lay, way.near)
	ex:SetSize(math.max(1, wide), math.max(1, math.ceil(count / per) * L.row))
	ex.count = count
	local r, g, b = Theme.Accent()
	for i, def in ipairs(list) do
		local e = ex.entries[i]
		if i > count then
			if e then e:Hide() end
		else
			e = ExampleEntry(ex, i)
			local spell, seconds, kind = def[1], def[2], def[3]
			local color = kind and Theme.HARM[kind] or nil
			K.Shape(e, shape)
			e.slot:Set({ icon = e.picture, size = shape.size, hover = false, color = color })
			e.picture:SetTexture(C_Spell.GetSpellTexture(spell))
			local under = look == "run"
			K.Say(e, C_Spell.GetSpellName(spell) or "", under and "" or Left(seconds), seconds ~= nil)
			K.Run(e, seconds and seconds / EXAMPLE.of or 1, color)
			e.under:SetShown(under)
			e.under:SetText(under and Left(seconds) or "")
			e.hair:SetShown(under and seconds ~= nil)
			if color then e.hair:SetVertexColor(color[1], color[2], color[3]) else e.hair:SetVertexColor(r, g, b) end
			e.hair:SetWidth(math.max(1, shape.size * (seconds or 0) / EXAMPLE.of))
			local col, row = (i - 1) % per, math.floor((i - 1) / per)
			e:ClearAllPoints()
			e:SetPoint(way.near, ex, way.near, -way.toward * col * (L.step or 0), -row * L.row)
			e:Show()
		end
	end
end

-- `again`: re-lay both samples (another style's colors).
function Examples(again)
	for _, part in pairs(parts) do
		if again and part.example then part.example.key = nil end
		Example(part)
	end
end

-- For tests: a row's sample frame (shown while it's up) with its entries.
function S.Example(harm) return parts[harm and "harm" or "buffs"].example end

-- From their own window when loose, else from the depth bar under the buffs.
local function Hang()
	if Loose() then Veil(parts.harm) else hung = nil end
	Tell()   -- the debuffs hang from the buffs' depth either way
	Stand()
	Examples()
end

-- Containers only change direction while auras are readable.
local function Lay(part)
	local way = Way(part)
	for _, pair in pairs(made) do
		local c = pair[part.harm and "harm" or "buffs"]
		K.Flow(c, way.near, way.across)
		K.Place(c, part.lay, way.near, 0, 0)
	end
	K.ArriveFrom(part.harm and "harm" or "buffs", way.toward)
	if part.harm then
		Hang()
	else
		Veil(part)
		if not Loose() then hung = nil end
	end
	Settle(part)
end

-- Returns a slot past the rows and the step to the next one, in the style's units.
local function Slot(shape)
	return shape.size + (shape.kind == "pill" and 2 * K.PILL_PAD or 0)
end

-- across: slots per line. room: the width they have. nil means unlimited.
local fold = { across = nil, room = nil }

-- A row's length in its own units: the style's line, cut in whole icons where another piece sits closer. Never
-- below the style's fewest. Bars keep their length. The room left past the rows goes to the slots (fold).
local function Line()
	local L = LOOKS[Look()]
	local full = Fitted()
	local room = L.step and HUD.DockRoom(box, nil, hbox)
	if not room then
		fold.across, fold.room = nil, nil
		return full
	end
	local shape = SHAPES[Look()]
	local step = Slot(shape) + shape.gap
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local keep = (T.db.missing or T.db.give or T.db.offer) and BEYOND.keep * step + shape.out or 0
	local free = (room / k - Room()) / Scale()
	local line = math.min(full, math.max(L.fewest, math.floor((free - keep + GAP) / L.step)) * L.step - GAP)
	local left = math.max(0, free - line - shape.out)
	fold.room = left
	fold.across = math.max(1, math.floor((left + shape.gap) / step))
	return line
end

-- A width is only set when it changes and never read back: a frame holding auras can report a secret width.
local function Width(frame, wide)
	if set[frame] ~= wide then
		set[frame] = wide
		frame:SetWidth(wide)
	end
end

local function Refit()
	local scale = Scale()
	local across, room = fold.across, fold.room
	local line = Line()
	-- Line() changed how the slots fold, so they're laid out again.
	if fold.across ~= across or fold.room ~= room then
		for _, fn in ipairs(sided) do fn(parts.buffs.side) end
	end
	local _, _, _, own = Fitted()
	local harm = Loose() and own or line
	Width(box, line * scale + Room())
	Width(hbox, harm * scale + Room())
	Width(parts.buffs.lay, line * scale)
	Width(parts.harm.lay, harm * scale)
	Width(parts.harm.veil, harm * scale + 2 * PULL.edge)
	for _, pair in pairs(made) do
		K.Line(pair.buffs, line)
		K.Line(pair.harm, harm)
	end
end

-- Rechecks each row's side (after a drop, a map move or a setting) and re-lays any that changed.
local Turned
function Turn()
	if not box then return end
	ns.WhenFree("shelf-side", Turned)
end

function Turned()
	local buffs, harm = parts.buffs, parts.harm
	-- The loose debuffs' handle before anything flips or resizes them, so it stays there.
	local at = Free() and (harm.at or Handle()) or nil
	harm.at = nil
	local held = Alone(buffs) and Handle(buffs) or nil
	-- A dragged row flips around its handle.
	local carried = HUD.IsDragging(box) and buffs or HUD.IsDragging(hbox) and harm or nil
	local grip = carried and Handle(carried)
	local turned
	local to = SideOf(buffs)
	if to ~= buffs.side then
		buffs.side = to
		Lay(buffs)
		for _, fn in ipairs(sided) do fn(to) end
		turned = turned or carried == buffs
	end
	if Alone(buffs) then T.db.buffsSide = buffs.side end
	to = SideOf(harm)
	if to ~= harm.side then
		harm.side = to
		Lay(harm)
		turned = turned or carried == harm
	end
	if turned and grip then Regrip(carried, grip) end
	-- Saved, because the handle only tells the direction once you know which end it's on.
	if Free() then T.db.debuffsSide = harm.side end
	Refit()
	Pin(held, buffs)
	Hang()
	Pin(at)
end

-- Whether the mouse is over a row's icons. Also returns a spot past that row's far end.
function S.Under()
	if not box then return nil end
	local pair = made[Look()]
	for key, part in pairs(parts) do
		local own = part.box
		if own:IsShown() and Wanted(part) then
			local over = own:IsMouseOver()
			if issecretvalue(over) then return nil end
			-- Rows that wrap below the window's bottom count as the row too.
			if not over and pair then
				local ok, on = pcall(pair[key].IsMouseOver, pair[key])
				over = ok and not issecretvalue(on) and on
			end
			if over then
				if part.side == "RIGHT" then return "player", { "TOPLEFT", part.lay, "TOPRIGHT", GAP, 0 } end
				return "player", { "TOPRIGHT", part.lay, "TOPLEFT", -GAP, 0 }
			end
		end
	end
	return nil
end

-- A row switched on or off anywhere tells its piece, so Edit Mode shows or hides it.
local switched = {}
local function Switched(piece, on)
	if switched[piece] ~= nil and switched[piece] ~= on then HUD.Switched(piece) end
	switched[piece] = on
end

function S.Apply()
	if not box then return end
	Switched(box, T.db.shelf == true)
	Switched(hbox, T.db.debuffs == true)
	HUD.Update(box)
	HUD.Update(hbox)
	ns.WhenFree("shelf", function()
		local look = Look()
		if not made[look] then
			made[look] = Build(look)
			-- The game re-lays the row without an event, so a size change is the signal the depth changed.
			made[look].buffs:HookScript("OnSizeChanged", Stir)
		end
		local scale = Scale()
		local L = LOOKS[look]
		Plan(L, scale)
		local line, lines, harms = Fitted()
		local wide = line * scale
		if Free() and not parts.harm.at then parts.harm.at = Handle() end   -- resized, its handle stays put (Turn)
		box:SetSize(wide + Room(), lines * L.row * scale)
		hbox:SetSize(wide + Room(), harms * L.row * scale)
		parts.buffs.lay:SetSize(wide, lines * L.row * scale)
		parts.harm.lay:SetSize(wide, 1)
		parts.harm.veil:SetSize(wide + 2 * PULL.edge, PULL.spill)
		wipe(set)   -- so Refit recomputes every width
		depth:SetHeight((PULL.deep + 1) * scale)
		apart:SetHeight(APART * scale)
		hung = nil
		for which, pair in pairs(made) do Set(pair, which == look) end
		for _, part in pairs(parts) do
			if not part.mover:IsShown() then Settle(part) end
		end
		Turn()
		Hang()
		Stir()
	end)
end

-- Returns the buffs' lay (which hides with them) and the icon size there. For Missing, Give and Offer.
function S.End()
	local L = LOOKS[Look()]
	return parts.buffs.lay, (L.long.size or ICON) * Scale()
end

-- "LEFT": starts at the right and runs leftward. "RIGHT": the mirror. What sits past the buffs follows.
function S.Side() return parts.buffs.side end

-- fn(side) runs whenever what sits past the buffs needs re-laying: their side changed, or how the slots fold.
function S.OnSide(fn) sided[#sided + 1] = fn end

-- Places `frame` past `to`'s far end: its near top corner on `to`'s far one, `gap` out and `y` down.
function S.Beyond(frame, to, gap, y)
	local way = Way(parts.buffs)
	frame:ClearAllPoints()
	frame:SetPoint(way.near, to, way.far, -way.toward * gap, y or 0)
end

-- Places an entry `x` in from a tray's near end (toward the buffs) and `y` down from its top.
function S.Place(entry, tray, x, y)
	local way = Way(parts.buffs)
	entry:ClearAllPoints()
	entry:SetPoint(way.near, tray, way.near, -way.toward * x, -(y or 0))
end

-- Returns slots per line and width (nil means unlimited), and a slot's step along a line and down, in style units.
function S.Fold()
	local shape = SHAPES[Look()]
	local slot = Slot(shape)
	return fold.across, fold.room, slot + shape.gap, slot + shape.gap
end

function S.Lines(slots)
	local across = fold.across
	if not across or slots <= across then return 1 end
	return math.ceil(slots / across)
end

-- Returns the style's shape and its scale from the Size setting.
function S.Shape() return SHAPES[Look()], Scale() end

-- Places an entry `at` out from a tray's near end: across past icons, down past bars. Across, it wraps to the next
-- line (S.Fold). An entry gliding along steps down once it's half a slot past the end of its line.
function S.Seat(entry, tray, at)
	if not SHAPES[Look()].down then
		local across, _, step, down = S.Fold()
		local line = 0
		if across then
			local long = across * step
			line = math.max(0, math.floor((at + step / 2) / long))
			at = at - line * long
		end
		S.Place(entry, tray, at, line * down)
		return
	end
	local top = parts.buffs.side == "RIGHT" and "TOPLEFT" or "TOPRIGHT"
	entry:ClearAllPoints()
	entry:SetPoint(top, tray, top, 0, -at)
end

-- Places a tray `gap` after another: past its far end, or below it in the bars style.
function S.After(frame, to, gap)
	if not SHAPES[Look()].down then
		S.Beyond(frame, to, gap)
		return
	end
	local right = parts.buffs.side == "RIGHT"
	frame:ClearAllPoints()
	frame:SetPoint(right and "TOPLEFT" or "TOPRIGHT", to, right and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -gap)
end

-- For tests: the rows, the depth bar, each style's containers and the gap bar.
function S.Parts() return parts, depth, made, apart end

local function MakeRow(part)
	part.area = CreateFrame("Frame", nil, part.box)
	HUD.Cover(part.box, part.area)
	part.veil = CreateFrame("Frame", nil, part.box)
	part.lay = CreateFrame("Frame", nil, part.veil)
	part.mover = CreateFrame("Frame", nil, part.box)
	part.mover.part = part
	part.mover:Hide()
	part.mover:SetScript("OnUpdate", Move)
	MakePull(part)
	if part.harm then MakeGhost(part) end
end

-- Each window's minimum size and its style default, which "Reset size" returns to.
local LEAST = { buffs = { 1, 1 }, harm = { 1, 1 } }
local planning = false
Plan = function(L, scale)
	T.db.fit = T.db.fit or {}
	local wide = (L.step and L.fewest * L.step - GAP or L.line or WIDTH) * scale + Room()
	for _, least in pairs(LEAST) do least[1], least[2] = wide, L.row * scale end
	if not HUD.Made then return end
	-- A custom size is reapplied here, worked out for this style without laying out twice.
	planning = true
	local full = (L.line or WIDTH) * scale + Room()
	HUD.Made(box, full, L.rows * L.row * scale)
	HUD.Made(hbox, full, L.harms * L.row * scale)
	planning = false
	local fit = T.db.fit
	for _, part in pairs(parts) do
		if not HUD.HasSize(part.box) then
			part.asked = nil
			if part.harm then fit.harmAcross, fit.harms = nil, nil else fit.across, fit.lines = nil, nil end
		elseif part.asked then
			Keep(part, part.asked[1], part.asked[2])
		end
	end
end

-- Saves a window's size in whole pieces (T.db.fit). Matching the style's default saves nothing. Under the buffs the
-- debuffs keep their width. Returns true if it changed.
Keep = function(part, width, height)
	local L, scale = LOOKS[Look()], Scale()
	local fit = T.db.fit
	local across = L.step and math.max(L.fewest, math.floor(((width - Room()) / scale + GAP) / L.step + 0.5)) or nil
	if across == (L.step and Across(L)) then across = nil end
	local lines = math.max(1, math.floor(height / (L.row * scale) + 0.5))
	if lines == (part.harm and L.harms or L.rows) then lines = nil end
	local was, were
	if part.harm then
		was, were = fit.harmAcross, fit.harms
		if not Loose() then across = was end
		fit.harmAcross, fit.harms = across, lines
	else
		was, were = fit.across, fit.lines
		fit.across, fit.lines = across, lines
	end
	return was ~= across or were ~= lines
end

-- Nothing re-lays mid-drag. The rows take the size when you let go.
Flowed = function(part)
	return function(_, width, height)
		part.asked = part.asked or {}
		part.asked[1], part.asked[2] = width, height
		if planning or (HUD.Sizing and HUD.Sizing()) then return end
		if Keep(part, width, height) then S.Apply() end
	end
end

-- Restores a row's side when a layout step is undone.
Sided = function(part, key, kept)
	T.db[key] = kept
	if SIDES[kept or ""] and kept ~= part.side then
		ns.WhenFree("shelf-sided-" .. key, function()
			part.side = kept
			Lay(part)
			if not part.harm then
				for _, fn in ipairs(sided) do fn(kept) end
			end
		end)
	end
	Turn()
end

function S.Start()
	local L = LOOKS[Look()]
	local line, lines, harms = Fitted()
	local wide = line * Scale()
	box = HUD.Create({
		id = "shybuffs-shelf", title = "Buffs",
		group = "buffs",
		switch = {
			get = function() return T.db.shelf == true end,
			set = function(on) Shy.Settings.Change("Buffs", "look", on and Look() or "off") end,
		},
		width = wide + Room(), height = lines * L.row * Scale(),
		point = { "TOPRIGHT", "TOPRIGHT", -260, -6 },
		dock = { to = MapBox, side = "LEFT", label = "Beside the map" },
		-- Also up with only the debuffs on: they hang from it and the ask button sits in it.
		shown = function() return (T.db.shelf or T.db.debuffs) and true or false end,
		empty = function() return Empty(parts.buffs) end,
		host = true,   -- the debuffs dock under it
		seat = false,  -- nothing else docks to it
		-- In layout mode the debuffs hang below the whole buff window, and an empty row shows its sample.
		sample = function()
			hung = nil
			Hang()
		end,
		grip = { flow = Flowed(parts.buffs), min = LEAST.buffs },
		shows = { secure = true },   -- your buffs are secure frames, and click-to-cast buttons sit by them
	})
	parts.buffs.box = box
	MakeRow(parts.buffs)
	parts.buffs.side = (Alone(parts.buffs) and SIDES[T.db.buffsSide or ""] and T.db.buffsSide) or SideOf(parts.buffs)
	depth = CreateFrame("StatusBar", nil, box)
	depth:SetOrientation("VERTICAL")
	depth:SetReverseFill(true)
	depth:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	depth:GetStatusBarTexture():SetAlpha(0)
	depth:SetPoint("TOPLEFT", box, "TOPLEFT")
	depth:SetPoint("TOPRIGHT", box, "TOPRIGHT")
	depth:SetHeight((PULL.deep + 1) * Scale())
	depth:SetMinMaxValues(-1, PULL.deep)
	depth:SetValue(0)
	-- The game hides the rows' height, so this bar derives the gap: just under full for an empty row, full for any
	-- real row.
	apart = CreateFrame("StatusBar", nil, box)
	apart:SetOrientation("VERTICAL")
	apart:SetReverseFill(true)
	apart:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	apart:GetStatusBarTexture():SetAlpha(0)
	apart:SetPoint("TOPLEFT", depth:GetStatusBarTexture(), "BOTTOMLEFT")
	apart:SetPoint("TOPRIGHT", depth:GetStatusBarTexture(), "BOTTOMRIGHT")
	apart:SetHeight(APART * Scale())
	apart:SetMinMaxValues(ROWS.floor, ROWS.least)
	apart:SetValue(ROWS.empty)
	-- Debuffs can dock anywhere from its top to its bottom, so they hang under the rows wherever those end.
	box.dockSlack = true
	parts.buffs.lay:SetSize(wide, Tall(parts.buffs))
	Lay(parts.buffs)
	hbox = HUD.Create({
		id = "shybuffs-debuffs", title = "Debuffs",
		group = "buffs",
		switch = {
			get = function() return T.db.debuffs == true end,
			set = function(on) Shy.Settings.Change("Buffs", "debuffs", on) end,
		},
		sample = function()
			if parts.harm.lay then Hang() end
		end,
		width = wide + Room(), height = harms * L.row * Scale(),
		point = { "TOPRIGHT", "TOPRIGHT", -260, -110 },
		shown = function() return Wanted(parts.harm) end,
		empty = function() return Empty(parts.harm) end,
		dock = { to = box, side = "BOTTOM", label = "Under the buffs", back = "Over the debuffs" },
		seat = false,   -- nothing docks to it
		grip = { flow = Flowed(parts.harm), min = LEAST.harm },
		shows = { secure = true },
	})
	parts.harm.box = hbox
	Plan(L, Scale())
	-- Each row's direction is saved here, not with its position, so undoing a layout step restores it too.
	if HUD.Undo then
		HUD.Undo.Keeper({ id = "shybuffs-shelf", title = "Buffs",
			take = function() return T.db.buffsSide end,
			put = function(kept) Sided(parts.buffs, "buffsSide", kept) end })
		HUD.Undo.Keeper({ id = "shybuffs-debuffs", title = "Debuffs",
			take = function() return T.db.debuffsSide end,
			put = function(kept) Sided(parts.harm, "debuffsSide", kept) end })
	end
	-- Placed before they docked, so they stay where you put them.
	local spot = HUD.Spot(hbox)
	if spot and HUD.Docked(hbox) then HUD.SetSpot(hbox, spot) end
	MakeRow(parts.harm)
	parts.harm.lay:SetSize(wide, 1)
	parts.harm.veil:SetSize(wide + 2 * PULL.edge, PULL.spill)
	parts.harm.side = (Free() and SIDES[T.db.debuffsSide or ""] and T.db.debuffsSide) or SideOf(parts.harm)
	Lay(parts.harm)
	if Shy.AfterLoading then Shy.AfterLoading(ExamplesAhead) end
	local events = CreateFrame("Frame")
	events:RegisterUnitEvent("UNIT_AURA", "player")
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED",
		"PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", Stir)
	-- A new screen size: a placed row may now be on the other half.
	local screen = CreateFrame("Frame")
	screen:RegisterEvent("UI_SCALE_CHANGED")
	screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
	screen:SetScript("OnEvent", Turn)
	-- Pulled out from under the buffs, the debuffs stand on their own from where you grabbed them.
	Shy:On("SHY_HUD_MOVING", function(moved)
		if moved ~= hbox then return end
		if not Under() then
			Hang()
			return
		end
		local part, way = parts.harm, Way(parts.harm)
		local s = hbox:GetEffectiveScale()
		local x, y
		if not part.grabbed then
			local lay = part.lay
			local at, top = way.toward == 1 and lay:GetRight() or lay:GetLeft(), lay:GetTop()
			if at and top and not issecretvalue(at) and not issecretvalue(top) then
				local ls = lay:GetEffectiveScale()
				x, y = at * ls + way.toward * Room() * s, top * ls
			end
		end
		if not x then
			local pull = part.pull
			local at, top = way.toward == 1 and pull:GetRight() or pull:GetLeft(), pull:GetTop()
			if at and top and not issecretvalue(at) and not issecretvalue(top) then
				local ps = pull:GetEffectiveScale()
				x, y = at * ps, top * ps
			end
		end
		-- Where nothing is readable, it pulls away from where it was docked.
		if x then
			hbox:ClearAllPoints()
			hbox:SetPoint(way.near, UIParent, "BOTTOMLEFT", x / s, y / s)
		end
		Hang()
	end)
	-- Rows recheck their side once what docks to the dropped window is placed.
	Shy:On("SHY_HUD_MOVED", function(moved)
		if moved == hbox then
			if Loose() then
				parts.harm.lingers = GetTime() + GHOST.linger
				C_Timer.After(GHOST.linger, Haunt)
			end
			Hang()
		end
		local sized = moved == box and parts.buffs or moved == hbox and parts.harm or nil
		if sized and sized.asked and Keep(sized, sized.asked[1], sized.asked[2]) then S.Apply() end
		Turn()
		C_Timer.After(0, Turn)
	end)
	Shy:On("SHY_MINIMAP_PLACED", Turn)
	-- Dragging the map updates each row's side and room as it moves, not just on drop.
	Shy:On("SHY_HUD_CARRIED", function(carried)
		if carried == box then Turn() end
	end)
	-- A dragged row flips the moment it crosses the screen center or meets something it would rest against.
	Shy:On("SHY_HUD_AGAINST", function(moved)
		if moved == box or moved == hbox then Turn() end
	end)
	Shy:On("SHY_HUD_DRAGGING", function(moved)
		local part = moved == box and parts.buffs or moved == hbox and parts.harm or nil
		if part and SideOf(part) ~= part.side then Turn() end
	end)
	Shy:On("SHY_THEME", function()
		for _, part in pairs(parts) do Ink(part.pull, true) end
		Examples(true)
		Shade(parts.harm.ghost, Way(parts.harm))
	end)
	Shy:On("SHY_BUFFS_KNOWN", function()
		ns.WhenFree("shelf-known", function()
			local _, kept = Filters()
			for _, pair in pairs(made) do K.Filters(pair.buffs, "forever", kept) end
		end)
	end)
	Shy:On("SHY_BUFFS_NEVER", function()
		ns.WhenFree("shelf-never", function()
			local timed, kept = Filters()
			for _, pair in pairs(made) do
				K.Filters(pair.buffs, "long", timed)
				K.Filters(pair.buffs, "forever", kept)
			end
		end)
	end)
end
