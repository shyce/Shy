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
-- the slots past their end fold onto more lines (BEYOND, S.Fold). A row grows away from the piece it's docked to.
-- Each row is an aura container in a sliding frame (the lay) inside a frame that clips while it moves (the veil).
-- A tucked-away row is hidden so the game stops laying it out.
-- The game can make the buff rows' height secret in combat. A status bar still accepts it, so the debuffs are
-- anchored to one. The windows and movers use sizes worked out here, so their positions stay readable.
-- Where a layout has written places for both windows, the debuffs stay at theirs and move down only for buff rows that
-- don't fit the buffs' room (Sinks).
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

-- near: the handle's corner. foot: the veil's far bottom/top corner. toward: x sign toward the handle.
-- vdir: y sign toward the anchor (+1 wraps down from top, -1 wraps up from bottom).
-- inward, outward: the chevron's direction to tuck under the handle and to come back out.
local CORNERS = {
	LEFT = {
		DOWN = { near = "TOPRIGHT", far = "TOPLEFT", foot = "BOTTOMLEFT", toward = 1, vdir = 1, across = "Left", up = "Down", inward = "right", outward = "left" },
		UP = { near = "BOTTOMRIGHT", far = "BOTTOMLEFT", foot = "TOPLEFT", toward = 1, vdir = -1, across = "Left", up = "Up", inward = "right", outward = "left" },
	},
	RIGHT = {
		DOWN = { near = "TOPLEFT", far = "TOPRIGHT", foot = "BOTTOMRIGHT", toward = -1, vdir = 1, across = "Right", up = "Down", inward = "left", outward = "right" },
		UP = { near = "BOTTOMLEFT", far = "BOTTOMRIGHT", foot = "TOPRIGHT", toward = -1, vdir = -1, across = "Right", up = "Up", inward = "left", outward = "right" },
	},
}
local SIDES = { LEFT = CORNERS.LEFT.DOWN, RIGHT = CORNERS.RIGHT.DOWN }
local GROW = { LEFT = true, RIGHT = true }
local WRAP = { DOWN = true, UP = true }

local SLOTS = { AuraContainerItemEnchantmentSlot.MainHand, AuraContainerItemEnchantmentSlot.OffHand }

-- Piece specs per style (Kit.Maker or Kit.BarMaker). row: line height. rows, harms: lines kept for buffs and
-- debuffs. step: a piece plus its gap. fewest: the least a line is cut to (Line). body: a piece's height without
-- its timer; handles are this tall.
local LOOKS = {
	run = {
		coating = { size = ICON, time = "under", drain = true, plain = true, cancel = true, arrive = true, shelf = "buffs" },
		long = { size = ICON, time = "under", drain = true, plain = true, cancel = true, arrive = true, shelf = "buffs", aura = true },
		forever = { size = ICON, plain = true, cancel = true, arrive = true, shelf = "buffs", aura = true },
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

-- The give, missing and offer icons past the buffs, in the same style (Kit.Entry). out: gap past the buffs.
-- between: gap between give and missing.
local SIDE = 180   -- bar width past the bars: fits a full name and its time
local SHAPES = {
	run = { kind = "icon", size = ICON, gap = GAP, out = 8, between = 4 },
	watch = { kind = "icon", size = WATCH, gap = GAP, out = 8, between = 4 },
	pills = { kind = "pill", size = ICON, pill = PILL, gap = GAP, out = 8, between = 4 },
	bars = { kind = "bar", size = K.BAR, width = SIDE, gap = BAR_GAP, out = 3, between = BAR_GAP, down = true },
}

S.LOOKS, S.WIDTH, S.GAP, S.APART, S.PULL, S.SPINE, S.SIDES, S.GHOST = LOOKS, WIDTH, GAP, APART, PULL, SPINE, SIDES, GHOST

local box, hbox, rbox            -- the buffs', debuffs', and missing/request buffs' windows
local sided = {}                 -- S.OnSide callbacks
local made = {}                  -- style -> { buffs = container, harm = debuff container }, built on first use
local set = setmetatable({}, { __mode = "k" })   -- frame -> the width Refit gave it
local planning = false           -- true while HUD.Made runs: the size it sets isn't a size you picked
local depth                      -- a status bar as tall as the buff rows, which places the debuffs
local apart                      -- the gap bar below it, just above the debuffs (no gap under an empty row)
local cap                        -- a status bar as tall as the buff rows, but at most as the ones that fit their room
local sinking = false            -- Sinks() at the last Hang
-- Each row. key: its saved "tucked away" flag. out: 1 out, 0 tucked. Start adds the window (box), veil, lay, handle
-- (pull) and mover's frame (area).
local parts = {
	buffs = { key = "buffsTucked", growKey = "buffsGrow", wrapKey = "buffsWrap", out = 1, side = "LEFT", wrap = "DOWN" },
	harm = { key = "debuffsTucked", growKey = "debuffsGrow", wrapKey = "debuffsWrap", out = 1, side = "LEFT", wrap = "DOWN", harm = true },
}
local ask = { key = "missingTucked", growKey = "missingGrow", wrapKey = "missingWrap", out = 1, side = "LEFT", wrap = "DOWN", ask = true }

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

local function Slot(shape)
	return shape.size + (shape.kind == "pill" and 2 * K.PILL_PAD or 0)
end

-- The height of a line of requests, in row units. At a written place that grows up (HUD.Fix) it's an icon and its gap, so
-- the window is as tall as the icons in it. Elsewhere it's a line of the buffs.
local function AskRow(L)
	local shape = SHAPES[Look()]
	return rbox and rbox.fixed and rbox.fixed[4] and L.step and Slot(shape) + shape.gap or L.row
end

local NONE_FIT = {}

-- How many pieces fit on one line in a style's default layout.
local function Across(L)
	return math.floor(((L.line or WIDTH) + GAP) / L.step + 0.5)
end

-- Whether the debuffs are docked right under the buffs. `dockedBy` (ShyCore's dock) is the window a box is docked to.
local function Under()
	return hbox ~= nil and HUD.Docked(hbox) == "BOTTOM" and hbox.dockedBy == box
end

-- Whether the debuffs are anywhere but under the buffs: placed, docked elsewhere, or being dragged.
local function Loose()
	return hbox ~= nil and (HUD.IsDragging(hbox) or not Under())
end

-- Whether the debuffs follow the buff rows' height through the depth bar, with the two handles joined.
local function Riding()
	local buffs, harm = parts.buffs, parts.harm
	return not Loose() and buffs.side == harm.side and buffs.wrap == "DOWN" and harm.wrap == "DOWN"
end

-- Whether a layout's written places (HUD.Fix) have the debuffs somewhere below the buffs, with nothing moved by hand.
-- Extra buff rows would run into the debuffs there.
local function Sinks()
	local buffs, harm = parts.buffs, parts.harm
	local room, under = box and box.fixed, hbox and hbox.fixed
	if not (room and under) or room[3] ~= under[3] then return false end
	if buffs.side ~= harm.side or buffs.wrap ~= "DOWN" or harm.wrap ~= "DOWN" or HUD.Sampling(box) then return false end
	for _, own in ipairs({ box, hbox }) do
		if HUD.IsDragging(own) or HUD.IsPlaced(own) or HUD.Docked(own) then return false end
	end
	local top, left, right = box:GetTop(), box:GetLeft(), box:GetRight()
	local harmTop, harmLeft, harmRight = hbox:GetTop(), hbox:GetLeft(), hbox:GetRight()
	if not (top and left and right and harmTop and harmLeft and harmRight) then return false end
	for _, at in ipairs({ top, left, right, harmTop, harmLeft, harmRight }) do
		if issecretvalue(at) then return sinking end
	end
	local whole = UIParent:GetEffectiveScale()
	local k, harmK = box:GetEffectiveScale() / whole, hbox:GetEffectiveScale() / whole
	return harmTop * harmK <= top * k - room[2] + 1 and harmLeft * harmK < right * k and left * k < harmRight * harmK
end

-- The width and height of a window's written room (HUD.Fix), in the window's units. A layout can give the window a
-- smaller scale, and then more fits. A scale the player picked isn't counted: the rows keep their number and get bigger.
local function RoomOf(own)
	local room = own.fixed
	local k = room[5] or 1
	return room[1] / k, room[2] / k
end

-- The height of the buff rows that fit the buffs' written room, in row units, without the gap after the last one.
local function RoomTall()
	local L = LOOKS[Look()]
	local _, tall = RoomOf(box)
	local rows = math.max(1, math.floor(tall / (L.row * Scale()) + 0.01))
	return rows * L.row - (L.bars and BAR_GAP or GAP)
end

-- Whether the missing buffs are docked beside the buffs at their default place and width.
local function AskBeside()
	return rbox ~= nil and not HUD.IsDragging(rbox) and rbox.dockedBy == box
		and not HUD.IsPlaced(rbox) and not HUD.DockedByHand(rbox)
		and not (T.db.fit and T.db.fit.askAcross) and not HUD.HasSize(rbox)
end

-- A window's default number of lines. With the debuffs away from the buffs it's 1. With the debuffs under them (Under)
-- and in the bars style it's the style's full count. While you drag, the count from before the drag (wasLoose) stays,
-- so the window keeps its height under the mouse.
local wasLoose
local function DefaultLines(part, L)
	local room = part.box and part.box.fixed
	if room then
		local most = L.bars and part.ask and BEYOND.keep or part.harm and L.harms or L.rows
		local _, tall = RoomOf(part.box)
		return math.max(1, math.min(most, math.floor(tall / ((part.ask and AskRow(L) or L.row) * Scale()) + 0.01)))
	end
	if L.bars then return part.ask and BEYOND.keep or (part.harm and L.harms or L.rows) end
	if part.ask then return 1 end
	local separated
	if (box and HUD.IsDragging(box)) or (hbox and HUD.IsDragging(hbox)) then
		separated = wasLoose == true
	else
		separated = not Under()
	end
	if separated then return 1 end
	return part.harm and L.harms or L.rows
end

-- How many pieces go on a line: `most`, or as many as fit the row's written place (HUD.Fix).
local function Within(part, L, most)
	local room = part.box and part.box.fixed
	if not (room and L.step) then return most end
	local step = part.ask and room[4] and AskRow(L) or L.step
	return math.max(1, math.floor(((RoomOf(part.box) - Room()) / Scale() + GAP) / step + 0.01))
end

-- Returns, in this order: a buff line's width, buff lines, debuff lines, a loose debuff line's width, missing slots per
-- line, and missing lines.
local function Fitted()
	local L = LOOKS[Look()]
	local fit = T.db.fit or NONE_FIT
	local full = L.line or WIDTH
	local line, harm = full, full
	if L.step then
		local most = Across(L)
		local across, harmAcross = fit.across or Within(parts.buffs, L, most), fit.harmAcross or Within(parts.harm, L, most)
		if fit.across or across ~= most then line = across * L.step - GAP end
		if fit.harmAcross or harmAcross ~= most then harm = harmAcross * L.step - GAP end
	end
	return line, fit.lines or DefaultLines(parts.buffs, L), fit.harms or DefaultLines(parts.harm, L), harm,
		fit.askAcross or Within(ask, L, BEYOND.keep), fit.askLines or DefaultLines(ask, L)
end

-- A window's height, worked out from its lines. Reading it back from the rows could give a secret value.
local function Tall(part)
	local _, lines, harms, _, _, askLines = Fitted()
	local L = LOOKS[Look()]
	return (part.ask and askLines * AskRow(L) or (part.harm and harms or lines) * L.row) * Scale()
end

local function Way(part)
	return (CORNERS[part.side] or CORNERS.LEFT)[part.wrap or "DOWN"]
end

-- Whether a row is switched on in settings.
local function Wanted(part)
	if part.ask then return (T.db.shelf or T.db.debuffs) and (T.db.missing or T.db.give or T.db.offer) and true or false end
	if part.harm then return T.db.debuffs and true or false end
	return T.db.shelf and true or false
end

local function Away(part)
	return part.key ~= nil and T.db[part.key] == true or false
end

-- Whether a row's window is docked to nothing, so its handle is its anchor. No `part` means the debuffs.
local function Free(part)
	if part and part.ask then
		return rbox ~= nil and not HUD.IsDragging(rbox) and HUD.Docked(rbox) == nil and HUD.IsPlaced(rbox)
	end
	if part and not part.harm then
		return box ~= nil and not HUD.IsDragging(box) and HUD.Docked(box) == nil and HUD.IsPlaced(box)
	end
	return hbox ~= nil and not HUD.IsDragging(hbox) and HUD.Docked(hbox) == nil and not (hbox.fixed and not HUD.IsPlaced(hbox))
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

-- Returns the center and anchor edge (top when wrapping down, bottom when wrapping up) of a row's handle in UIParent units.
local function Handle(part)
	part = part or parts.harm
	local own, way = part.box, Way(part)
	if not (way and part.pull) then return nil end
	local k = Scaled(own)
	local near = way.toward == 1 and own:GetRight() or own:GetLeft()
	local edgeY = way.vdir == 1 and own:GetTop() or own:GetBottom()
	if not (near and edgeY) or issecretvalue(near) or issecretvalue(edgeY) then return nil end
	return { near * k - way.toward * (part.pull.wide or SPINE.width) * k / 2, edgeY * k }
end

-- Screen edge zone (fraction of screen width, capped in UI units): free rows only auto-flip when approaching an edge.
local EDGE_SHARE, EDGE_MOST = 0.15, 220

local function EdgeSide(part)
	local at = part.box
	local left, right = at:GetLeft(), at:GetRight()
	if not (left and right) or issecretvalue(left) or issecretvalue(right) then return part.side end
	local k = at:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local sw = UIParent:GetWidth()
	local margin = math.min(EDGE_MOST, sw * EDGE_SHARE)
	local l, r = left * k, right * k
	if part.side == "LEFT" then
		if l <= margin then return "RIGHT" end
		return "LEFT"
	elseif part.side == "RIGHT" then
		if r >= sw - margin then return "LEFT" end
		return "RIGHT"
	end
	return (l + r) / 2 < sw / 2 and "RIGHT" or "LEFT"
end

local RUNS = { RIGHT = "LEFT", LEFT = "RIGHT" }

-- Undocked with nothing beside it: the handle sets the direction and stays where you dropped it.
local function Alone(part)
	if not Free(part) then return false end
	if part.harm then return true end
	local against, level = HUD.Against(part.box)
	return not (RUNS[against] or RUNS[level])
end

-- The direction more lines go. "auto" is only offered for the requests: their written place's direction, else down.
local function WrapOf(part)
	local wrap = part.wrapKey and T.db[part.wrapKey]
	if WRAP[wrap] then return wrap end
	local own = part.box
	local up = own and own.fixed and own.fixed[4] and not HUD.Docked(own)
	return up and "UP" or "DOWN"
end

-- The side a row runs from, or while dragging, where it would land. An explicit Grow setting wins; otherwise it runs
-- away from what it docks to or rests against, and only auto-flips when approaching a screen edge (never at center).
local function SideOf(part)
	local forced = part.growKey and T.db[part.growKey]
	if GROW[forced] then return forced end
	local own = part.box
	if own and own.fixed and not (HUD.IsDragging(own) or HUD.IsPlaced(own) or HUD.Docked(own)) then
		return own.fixed[3] and "RIGHT" or "LEFT"
	end
	if part.harm and not Loose() then return parts.buffs.side end
	if part.ask and rbox and not HUD.IsDragging(rbox) and rbox.dockedBy == box then
		if not HUD.IsPlaced(rbox) and not HUD.DockedByHand(rbox) then return parts.buffs.side end
		local on = HUD.Docked(rbox)
		if on == "LEFT" or on == "RIGHT" then return on end
	end
	if not part.box then return part.side end
	local held = part.side and HUD.IsDragging(part.box)
	if held then
		local d = part.box.docking
		if d then
			local side, host = d[1], d[2]
			if side == "LEFT" or side == "RIGHT" then return side end
			if part.harm and host == box and side == "BOTTOM" then return parts.buffs.side end
			return part.side
		end
		if part.preDockSide then return part.preDockSide end
		return EdgeSide(part)
	end
	local against, level = HUD.Against(part.box)
	if RUNS[against] or RUNS[level] then return RUNS[against] or RUNS[level] end
	if part.harm or part.ask or HUD.IsPlaced(part.box) then return EdgeSide(part) end
	return "LEFT"
end

-- Re-anchors an undocked row so its handle's center is back at `at` and saves that, so a flip or resize keeps it.
local function Pin(at, part)
	part = part or parts.harm
	if not (at and Free(part) and part.pull) then return end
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
	if HUD.Regrab then HUD.Regrab(own) end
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
		local c = K.Container(part.lay, { point = way.near, across = way.across, up = way.up, line = L.line or WIDTH })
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

-- The rows' height can be secret, so two status bars place the debuffs: the depth bar as tall as the rows, and the gap
-- bar below it. In Edit Mode they go below the whole buff window so the windows never overlap.
-- At a written place (sinking) the depth bar starts above the debuffs' window, higher by the cap bar's fill. Its lower
-- end is then at the window's top while the rows fit their room, and below it by the height of the rows that don't.
local hung   -- whether the debuffs' veil is anchored to the bars yet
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
		cap:SetValue(tall)
		depth.told = readable and tall or nil
	end
	if not readable or room ~= apart.told then
		apart:SetValue(room)
		apart.told = readable and room or nil
	end
	if hung or not (sinking or Riding()) then return end
	hung = true
	local scale, way = Scale(), Way(parts.harm)
	local veil, from, rise = parts.harm.veil, nil, PULL.edge
	depth:ClearAllPoints()
	if sinking then
		local most = RoomTall()
		cap:SetPoint("BOTTOMLEFT", hbox, "TOPLEFT")
		cap:SetPoint("BOTTOMRIGHT", hbox, "TOPRIGHT")
		cap:SetHeight((most + 1) * scale)
		cap:SetMinMaxValues(-1, most)
		cap:SetValue(tall)
		depth:SetPoint("TOPLEFT", cap:GetStatusBarTexture(), "TOPLEFT")
		depth:SetPoint("TOPRIGHT", cap:GetStatusBarTexture(), "TOPRIGHT")
		from = depth:GetStatusBarTexture()
	else
		depth:SetPoint("TOPLEFT", box, "TOPLEFT")
		depth:SetPoint("TOPRIGHT", box, "TOPRIGHT")
		from = apart:GetStatusBarTexture()
		-- The depth fill starts one unit long so it's never zero, and that unit comes off here. The cap fill has the
		-- same unit, so there's nothing to take off while sinking.
		rise = rise + scale
	end
	-- Room() is the handle's.
	veil:ClearAllPoints()
	veil:SetPoint(way.near, from, way.toward == 1 and "BOTTOMRIGHT" or "BOTTOMLEFT", way.toward * (PULL.edge - Room()), rise)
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
	if pull.aFrom ~= nil and pull.aGoal ~= nil then
		pull.aNow = pull.aFrom + (pull.aGoal - pull.aFrom) * p
		pull:SetAlpha(pull.aNow)
	end
	if pull.t >= 1 then pull:SetScript("OnUpdate", nil) end
end)

local function Hue(part)
	if part.harm then return C.bad[1], C.bad[2], C.bad[3] end
	if part.ask then return C.alert[1], C.alert[2], C.alert[3] end
	return Theme.Accent()
end

-- Alpha goal for a toggle handle: 1 when fading is off, in Edit Mode, tucked away, hovered/pressed, or dragged;
-- 0 at rest when `fadeHandles` is on. Joined buffs+debuffs handles fade in together when either is hovered.
local function PullAlpha(pull)
	if T.db.fadeHandles == false or HUD.IsUnlocked() then return 1 end
	local part = pull.part
	if part.to == 0 or Away(part) or pull.over or pull.pressed or HUD.IsDragging(part.box) then return 1 end
	if (part == parts.buffs or part == parts.harm) and Riding() then
		local mate = (part == parts.buffs and parts.harm or parts.buffs).pull
		if mate and (mate.over or mate.pressed) then return 1 end
	end
	return 0
end

-- `now`: skip the fade.
local function Ink(pull, now)
	local part, over = pull.part, pull.over
	local out = part.to ~= 0
	pull.open = out
	local k = (out and SPINE.out or SPINE.away) * (pull.pressed and SPINE.press or 1)
	local r, g, b = Hue(part)
	local goal = { r * k, g * k, b * k }
	local aGoal = PullAlpha(pull)
	if now or not pull.now then
		pull:SetScript("OnUpdate", nil)
		pull.now = goal
		pull.fill:SetVertexColor(goal[1], goal[2], goal[3])
		pull.aNow, pull.aFrom, pull.aGoal = aGoal, aGoal, aGoal
		pull:SetAlpha(aGoal)
	else
		pull.from, pull.goal, pull.t = { pull.now[1], pull.now[2], pull.now[3] }, goal, 0
		pull.aFrom, pull.aGoal = pull.aNow ~= nil and pull.aNow or aGoal, aGoal
		pull:SetScript("OnUpdate", Fade)
	end
	pull.glow:SetShown(over == true)
	UI.Tint(pull.rim, over and C.hot or Theme.skin.metal)
	local c = (out or over) and CARET.out or CARET.away
	pull.caret:SetVertexColor(c[1], c[2], c[3])
end

local function InkPair(pull, now)
	Ink(pull, now)
	local part = pull.part
	if (part == parts.buffs or part == parts.harm) and Riding() then
		local mate = (part == parts.buffs and parts.harm or parts.buffs).pull
		if mate then Ink(mate, now) end
	end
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
	part.lay:SetPoint(way.near, part.veil, way.near, way.toward * (x - PULL.edge), -way.vdir * PULL.edge)
end

-- How far a row slides to vanish under its veil's edge, in the lay's units. Includes ask and give past the buffs.
-- Where the position is secret, a window and more.
local function Reach(part)
	local lay, left = part.lay, part.side == "LEFT"
	local s = lay:GetEffectiveScale()
	local edge = left and part.veil:GetRight() or part.veil:GetLeft()
	local reach = left and lay:GetLeft() or lay:GetRight()
	local most = (set[part.box] or (LOOKS[Look()].line or WIDTH) * Scale() + Room()) + 2 * PULL.edge + ((part.harm or part.ask) and 0 or WIDTH)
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
	if not part.harm and not part.ask then Tell() end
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
	if not part.harm and not part.ask then Stir() end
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

-- Whether a row has no icons. A secret height counts as not empty.
local function Empty(part)
	if part.ask then
		local given = ns.Give and ns.Give.Shown and ns.Give.Shown() or 0
		local missed = ns.Missing and ns.Missing.Shown and ns.Missing.Shown("player") or 0
		local asked = ns.Missing and ns.Missing.AskButton and ns.Missing.AskButton()
		local offered = ns.Offer and ns.Offer.Shown and ns.Offer.Shown() or 0
		return given == 0 and missed == 0 and offered == 0 and not (asked and asked:IsShown())
	end
	local pair = made[Look()]
	if not pair then return true end
	local tall = pair[part.harm and "harm" or "buffs"]:GetHeight()
	if issecretvalue(tall) then return false end
	return tall <= NONE
end

-- The ghost marks the debuffs' row while it's empty and away from the buffs: a fading line from the handle with a
-- label, showing which way the row grows. It shows while you drag the row, for a moment after, and under the mouse.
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

-- A row's handle. A click slides the row in or out, a drag moves the window. When the two handles are joined, each
-- draws half of one bar.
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
		InkPair(self)
		if part.harm then Haunt() end
	end)
	pull:SetScript("OnLeave", function(self)
		self.over, self.pressed = false, false
		InkPair(self)
		Seat(self)
		if part.harm then Haunt() end
	end)
	pull:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		self.pressed = true
		InkPair(self, true)
		Seat(self)
	end)
	pull:SetScript("OnMouseUp", function(self)
		self.pressed = false
		InkPair(self)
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

-- Places the handles and the movers' frames. With the debuffs under the buffs, their handle sits right below the
-- buffs' handle, so the two form one bar.
local function Stand()
	local L = LOOKS[Look()]
	local tall = math.max(SPINE.least, L.body * Scale())
	local buffs, harm = parts.buffs, parts.harm
	local up, down = Wanted(buffs), Wanted(harm)
	buffs.pull:SetShown(up)
	harm.pull:SetShown(down)
	local riding = Riding()
	local joined = up and down and riding
	local bw, hw = Way(buffs), Way(harm)
	buffs.pull:ClearAllPoints()
	buffs.pull:SetPoint(bw.near, box, bw.near)
	harm.pull:ClearAllPoints()
	if sinking then
		harm.pull:SetPoint(hw.near, depth:GetStatusBarTexture(), hw.toward == 1 and "BOTTOMRIGHT" or "BOTTOMLEFT")
	elseif not riding then
		harm.pull:SetPoint(hw.near, hbox, hw.near)
	elseif up then
		harm.pull:SetPoint("TOP", buffs.pull, "BOTTOM")
	else
		harm.pull:SetPoint(bw.near, box, bw.near)
	end
	Fit(buffs.pull, tall, joined and "top" or nil)
	Fit(harm.pull, tall, joined and "foot" or nil)
	-- The movers use worked-out heights, since the rows' real height can be secret.
	Cover(buffs, box, Tall(buffs))
	Cover(harm, hbox, Tall(harm))
	if rbox and ask.pull then
		local aw = Way(ask)
		ask.pull:SetShown(Wanted(ask))
		ask.pull:ClearAllPoints()
		ask.pull:SetPoint(aw.near, rbox, aw.near)
		Fit(ask.pull, tall, nil)
	end
	if rbox and ask.area then Cover(ask, rbox, Tall(ask)) end
	Ghost(set[harm.lay], harm.pull.tall or tall)
	Haunt()
	for _, part in ipairs({ buffs, harm, ask }) do
		if part.pull then Ink(part.pull, true) end
	end
end

-- Anchors a row's clipping frame to its window. It reaches past the window's far end and last line, so icons there
-- aren't clipped.
local function Veil(part)
	local way, veil = Way(part), part.veil
	veil:ClearAllPoints()
	veil:SetPoint(way.near, part.box, way.near, way.toward * (PULL.edge - Room()), way.vdir * PULL.edge)
	veil:SetPoint(way.foot, part.box, way.far, -way.toward * PULL.spill, -way.vdir * PULL.spill)
end

-- The size of one slot past the rows, in the style's units.
-- Edit Mode samples: made-up auras in an empty row. They're in the row's lay, so they hide with it.
-- Entry: spell, seconds left (none: permanent), debuff type. of: the longest duration, which timers measure against.
-- text, hair, under: the timer below an icon, the thin bar above it, their gap.
local EXAMPLE = {
	buffs = { { 1243, 1740 }, { 1126, 1500 }, { 1459, 1080 }, { 14752, 600 }, { 467, 25 }, { 19740 } },
	harm = { { 172, 14, "Magic" }, { 2818, 9, "Poison" }, { 11196, 48, "None" } },
	ask = { { 1459, "missing" }, { 1243, "missing" }, { nil, "ask" } },
	shapes = {
		run = { kind = "icon", size = ICON }, watch = { kind = "icon", size = WATCH },
		pills = { kind = "pill", size = ICON, pill = PILL }, bars = { kind = "bar", size = K.BAR, width = WIDTH },
	},
	of = 1800, text = 10, hair = 2, under = 1,
}

local function Exampled(part)
	if not (part.box and part.lay) or not HUD.Sampling(part.box) then return false end
	if part.ask then
		if not Wanted(part) or not T.db.missing then return false end
	elseif part.harm then
		if not T.db.debuffs then return false end
	elseif not T.db.shelf then
		return false
	end
	return Empty(part)
end

local function Left(seconds) return Shy.UI.TimeLeft(seconds) end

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

-- Builds the samples hidden as the loading screen ends, so opening Edit Mode only has to lay them out.
local function ExamplesAhead()
	for _, part in ipairs({ parts.buffs, parts.harm, ask }) do
		if part.lay and not Exampled(part) then
			local ex = ExampleOf(part)
			ex:Hide()
			local list = part.ask and EXAMPLE.ask or part.harm and EXAMPLE.harm or EXAMPLE.buffs
			for i = 1, #list do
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
	local L = LOOKS[look]
	local shape = part.ask and SHAPES[look] or EXAMPLE.shapes[look]
	local list = part.ask and EXAMPLE.ask or part.harm and EXAMPLE.harm or EXAMPLE.buffs
	local _, lines, harms, _, askAcross, askLines = Fitted()
	local wide = (set[part.lay] or part.lay:GetWidth()) / scale
	local slot = part.ask and Slot(shape) or nil
	local step = part.ask and (slot + shape.gap) or L.step
	local per
	if part.ask then
		per = shape.down and 1 or math.max(1, math.floor((wide + shape.gap) / step + 0.5))
	else
		per = L.step and math.max(1, math.floor((wide + GAP) / L.step + 0.5)) or 1
	end
	local maxRows = part.ask and askLines or part.harm and harms or lines
	local count = math.min(#list, per * maxRows)
	ex:Show()
	-- Only re-laid when its inputs change, since this runs every time the rows move.
	local key = look .. part.side .. part.wrap .. scale .. " " .. count .. " " .. per
	if ex.key == key then return end
	ex.key = key
	ex:SetScale(scale)
	ex:ClearAllPoints()
	ex:SetPoint(way.near, part.lay, way.near)
	local rowH = part.ask and (shape.down and (shape.size + shape.gap) or step) or L.row
	ex:SetSize(math.max(1, wide), math.max(1, math.ceil(count / per) * rowH))
	ex.count = count
	local r, g, b = Theme.Accent()
	local gold = C.alert
	for i, def in ipairs(list) do
		local e = ex.entries[i]
		if i > count then
			if e then e:Hide() end
		else
			e = ExampleEntry(ex, i)
			K.Shape(e, shape)
			if part.ask then
				local isAsk = def[2] == "ask"
				e.slot:Set({ icon = e.picture, size = shape.size, hover = false, color = gold })
				if isAsk then
					UI.Mipped(e.picture, Shy.MEDIA .. "GlyphPeople")
					e.picture:SetVertexColor(gold[1], gold[2], gold[3])
					e.picture:SetAlpha(1)
					K.Say(e, "Ask for buffs", "")
				else
					e.picture:SetTexture(C_Spell.GetSpellTexture(def[1]))
					e.picture:SetVertexColor(1, 1, 1)
					e.picture:SetAlpha(0.75)
					K.Say(e, C_Spell.GetSpellName(def[1]) or "", "")
				end
				K.Mark(e, gold[1], gold[2], gold[3])
				K.Run(e, 0)
				e.under:Hide()
				e.hair:Hide()
				local col, row = (i - 1) % per, math.floor((i - 1) / per)
				e:ClearAllPoints()
				if shape.down then
					e:SetPoint(way.near, ex, way.near, 0, -way.vdir * (i - 1) * (shape.size + shape.gap))
				else
					e:SetPoint(way.near, ex, way.near, -way.toward * col * step, -way.vdir * row * step)
				end
			else
				local spell, seconds, kind = def[1], def[2], def[3]
				local color = kind and Theme.HARM[kind] or nil
				local aura = not kind and L.long.aura
				e.slot:Set({ icon = e.picture, size = shape.size, hover = false, color = color, aura = aura })
				K.Crop(e.picture, aura)
				e.picture:SetTexture(C_Spell.GetSpellTexture(spell))
				e.picture:SetVertexColor(1, 1, 1)
				e.picture:SetAlpha(1)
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
				e:SetPoint(way.near, ex, way.near, -way.toward * col * (L.step or 0), -way.vdir * row * L.row)
			end
			e:Show()
		end
	end
end

-- `again`: re-lay all samples (another style's colors).
function Examples(again)
	for _, part in ipairs({ parts.buffs, parts.harm, ask }) do
		if again and part.example then part.example.key = nil end
		Example(part)
	end
end

-- For tests: a row's sample frame (shown while it's up) with its entries.
function S.Example(which)
	if which == "ask" then return ask.example end
	return parts[which and "harm" or "buffs"].example
end

-- The gamepad reaches the piece only while it holds something to press: missing buffs, the ask button, or what you
-- give or offer.
ask.pad = { can = function()
	local M, V, O = ns.Missing, ns.Give, ns.Offer
	return (M and M.Slots() or 0) + (V and V.Slots() or 0) + (O and O.Shown() or 0) > 0
end }
function S.AskReachable() return ask.pad.can() end

-- Missing, Give and Offer call this when their icons change. It updates the missing piece's Edit Mode sample and
-- whether the gamepad's View button can reach the piece.
function S.AskChanged()
	if ask.box then Example(ask) end
	if ask.box and UI.PadPiece then UI.PadPiece(ask.box, ask.pad) end
end

-- Anchors the debuffs: to the bars while they follow the buffs' height (Riding, Sinks), else to their window.
local function Hang()
	local riding = Riding()
	sinking = not riding and Sinks()
	hung = nil
	if not (riding or sinking) then Veil(parts.harm) end
	Tell()   -- anchors the debuffs that follow
	Stand()
	Examples()
end

-- Containers only change direction while auras are readable.
local function Lay(part)
	if part.ask then
		Veil(part)
		Settle(part)
		for _, fn in ipairs(sided) do fn(part.side) end
		Examples()
		return
	end
	local way = Way(part)
	for _, pair in pairs(made) do
		local c = pair[part.harm and "harm" or "buffs"]
		K.Flow(c, way.near, way.across, way.up)
		K.Place(c, part.lay, way.near, 0, 0)
	end
	K.ArriveFrom(part.harm and "harm" or "buffs", way.toward)
	if part.harm then
		Hang()
	else
		Veil(part)
		if not Riding() then hung = nil end
	end
	Settle(part)
end

-- across: slots per line. room: the width they have. nil means unlimited.
local fold = { across = nil, room = nil }

-- A row's length in its scaled units: the style's line, cut in whole icons where another piece sits closer unless the
-- user set an explicit width. Never below the style's fewest. Bars keep their length.
local function Line()
	local L = LOOKS[Look()]
	local full = Fitted()
	local fit = T.db.fit or NONE_FIT
	local beside = AskBeside()
	local shape = SHAPES[Look()]
	local step = Slot(shape) + shape.gap
	-- The missing buffs' row is laid out inside this room (`keep`), so it only counts where you moved it yourself.
	local missing = rbox and not HUD.IsPlaced(rbox) and not HUD.DockedByHand(rbox) and rbox or nil
	local room = L.step and not fit.across and not box.fixed and HUD.DockRoom(box, nil, hbox, missing)
	if not room then
		local across = fit.askAcross
		if not across and rbox and rbox.fixed and not HUD.IsPlaced(rbox) then across = select(5, Fitted()) end
		if across and not shape.down then
			fold.across = across
			fold.room = across * step - shape.gap
		else
			fold.across, fold.room = nil, nil
		end
		return full
	end
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local keep = beside and (T.db.missing or T.db.give or T.db.offer) and BEYOND.keep * step + shape.out or 0
	local free = (room / k - Room()) / Scale()
	local line = math.min(full, math.max(L.fewest, math.floor((free - keep + GAP) / L.step)) * L.step - GAP)
	if fit.askAcross and not shape.down then
		fold.across = fit.askAcross
		fold.room = fit.askAcross * step - shape.gap
	elseif beside then
		local left = math.max(0, free - line - shape.out)
		fold.room = left
		fold.across = math.max(1, math.floor((left + shape.gap) / step))
	else
		fold.across, fold.room = nil, nil
	end
	return line
end

-- A width is only set when it changes and never read back: a frame holding auras can report a secret width.
local function Width(frame, wide)
	if set[frame] ~= wide then
		set[frame] = wide
		frame:SetWidth(wide)
	end
end

local function AskWidth(askAcross)
	local shape = SHAPES[Look()]
	if shape.down then return shape.width end
	return askAcross * (Slot(shape) + shape.gap) - shape.gap
end

local function Refit()
	local scale = Scale()
	local across, room = fold.across, fold.room
	local line = Line()
	-- Line() changed how the slots fold, so they're laid out again.
	if fold.across ~= across or fold.room ~= room then
		for _, fn in ipairs(sided) do fn(ask.side) end
	end
	local _, _, _, own, askAcross = Fitted()
	local harm = Loose() and own or line
	local askW = AskWidth(askAcross) * scale
	-- The core sets a window to its default size (HUD.Made) whenever it places it, so the fitted width has to be that one.
	-- Without it the width depends on which of the two ran last.
	if HUD.Made and (set[box] ~= line * scale + Room() or set[hbox] ~= harm * scale + Room()) then
		local L = LOOKS[Look()]
		planning = true
		HUD.Made(box, line * scale + Room(), DefaultLines(parts.buffs, L) * L.row * scale)
		HUD.Made(hbox, harm * scale + Room(), DefaultLines(parts.harm, L) * L.row * scale)
		planning = false
	end
	Width(box, line * scale + Room())
	Width(hbox, harm * scale + Room())
	Width(parts.buffs.lay, line * scale)
	Width(parts.harm.lay, harm * scale)
	Width(parts.harm.veil, harm * scale + 2 * PULL.edge)
	if rbox then
		Width(rbox, askW + Room())
		Width(ask.lay, askW)
	end
	for _, pair in pairs(made) do
		K.Line(pair.buffs, line)
		K.Line(pair.harm, harm)
	end
end

-- Rechecks each row's side and wrap (after a drop, a map move or a setting) and re-lays any that changed.
local Turned, inMoved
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
	local carried = HUD.IsDragging(box) and buffs or HUD.IsDragging(hbox) and harm or (rbox and HUD.IsDragging(rbox) and ask) or nil
	local grip = carried and Handle(carried)
	local loose = Loose()
	-- Switching between combined (Under) and separate (Loose) adjusts default Edit Mode heights when not custom-sized.
	-- Deferred past synchronous SHY_HUD_MOVED (inMoved) so HUD's drop glide finishes first; keeps anchor edge pinned.
	if wasLoose ~= nil and wasLoose ~= loose and not inMoved and not HUD.IsDragging(box) and not HUD.IsDragging(hbox) then
		wasLoose = loose
		local L, scale = LOOKS[Look()], Scale()
		local bOldH, hOldH = box:GetHeight(), hbox:GetHeight()
		local bTop = Free(buffs) and (buffs.wrap == "UP" and box:GetBottom() or box:GetTop()) or nil
		local bLeft = Free(buffs) and box:GetLeft() or nil
		Plan(L, scale)
		local _, lines, harms = Fitted()
		local bNewH, hNewH = lines * L.row * scale, harms * L.row * scale
		box:SetHeight(bNewH)
		hbox:SetHeight(hNewH)
		buffs.lay:SetHeight(bNewH)
		if HUD.Docked(box) then
			HUD.Apply(box)
		elseif Free(buffs) then
			if bLeft and bTop and not issecretvalue(bLeft) and not issecretvalue(bTop) and math.abs(bOldH - bNewH) > 0.5 then
				box:ClearAllPoints()
				local newB = buffs.wrap == "UP" and bTop or (bTop - bNewH)
				box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bLeft, newB)
			end
			HUD.Release(box)
		end
		if Free(harm) then
			if at then
				local hw, hk = Way(harm), Scaled(hbox)
				local hx = at[1] + hw.toward * (harm.pull.wide or SPINE.width) * hk / 2
				hbox:ClearAllPoints()
				hbox:SetPoint(hw.near, UIParent, "BOTTOMLEFT", hx / hk, at[2] / hk)
			end
			HUD.Release(hbox)
		elseif HUD.Docked(hbox) then
			HUD.Apply(hbox)
		end
	elseif wasLoose == nil then
		wasLoose = loose
	end
	local turned, fromDock
	local function ApplySide(part)
		local to, toWrap = SideOf(part), WrapOf(part)
		if to ~= part.side or toWrap ~= part.wrap then
			local wasSide = part.side
			part.side, part.wrap = to, toWrap
			Lay(part)
			if carried == part and to ~= wasSide then
				turned = true
				if part.box.docking then
					part.preDockSide = part.preDockSide or wasSide
					fromDock = true
				elseif part.preDockSide then
					part.preDockSide = nil
					fromDock = true
				end
			end
		elseif carried == part and not part.box.docking and part.preDockSide then
			part.preDockSide = nil
		end
	end
	ApplySide(buffs)
	-- A piece with a written place (HUD.Fix) has no default dock.
	if rbox and rbox.dock and not HUD.IsDragging(box) and not HUD.IsPlaced(rbox) and not HUD.DockedByHand(rbox)
		and (rbox.dock.side ~= buffs.side or HUD.Docked(rbox) ~= buffs.side) then
		rbox.dock.side = buffs.side
		HUD.Apply(rbox)
	end
	if Alone(buffs) and not GROW[T.db.buffsGrow] then T.db.buffsSide = buffs.side end
	ApplySide(harm)
	-- Saved, because the handle only tells the direction once you know which end it's on.
	if Free() and not GROW[T.db.debuffsGrow] then T.db.debuffsSide = harm.side end
	ApplySide(ask)
	if turned and grip and carried.grabbed and not fromDock and not carried.box.docking then Regrip(carried, grip) end
	if Free(ask) and not GROW[T.db.missingGrow] then T.db.missingSide = ask.side end
	Refit()
	Pin(held, buffs)
	Hang()
	Pin(at)
	Stir()
end

-- Whether the mouse is over a row's icons. Also returns a spot past that row's far end.
function S.Under()
	if not box then return nil end
	local pair = made[Look()]
	for key, part in pairs(parts) do
		local own = part.box
		if not part.ask and own and own:IsShown() and Wanted(part) then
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
	if rbox then Switched(rbox, T.db.missing == true) end
	HUD.Update(box)
	HUD.Update(hbox)
	if rbox then HUD.Update(rbox) end
	ns.WhenFree("shelf", function()
		local look = Look()
		if not made[look] then
			made[look] = Build(look)
		end
		local scale = Scale()
		local L = LOOKS[look]
		Plan(L, scale)
		local line, lines, harms, harm, askAcross, askLines = Fitted()
		local wide = line * scale
		local harmWide = (Loose() and harm or line) * scale
		local askWide = AskWidth(askAcross) * scale
		if Free() and not parts.harm.at then parts.harm.at = Handle() end   -- resized, its handle stays put (Turn)
		box:SetSize(wide + Room(), lines * L.row * scale)
		hbox:SetSize(harmWide + Room(), harms * L.row * scale)
		parts.buffs.lay:SetSize(wide, lines * L.row * scale)
		parts.harm.lay:SetSize(harmWide, 1)
		parts.harm.veil:SetSize(harmWide + 2 * PULL.edge, PULL.spill)
		if rbox then
			rbox:SetSize(askWide + Room(), askLines * AskRow(L) * scale)
			ask.lay:SetSize(askWide, askLines * AskRow(L) * scale)
		end
		wipe(set)   -- so Refit recomputes every width
		depth:SetHeight((PULL.deep + 1) * scale)
		apart:SetHeight(APART * scale)
		hung = nil
		for which, pair in pairs(made) do Set(pair, which == look) end
		for _, part in ipairs({ parts.buffs, parts.harm, ask }) do
			if part.mover and not part.mover:IsShown() then Settle(part) end
		end
		Turn()
		Hang()
		Stir()
	end)
end

-- Returns the buffs' lay (for Caster.lua) and the icon size there.
function S.End()
	local L = LOOKS[Look()]
	return parts.buffs.lay, (L.long.size or ICON) * Scale()
end

-- Returns the missing/request buffs' lay (inside rbox) and the icon size there. For Missing, Give and Offer.
function S.AskEnd()
	local L = LOOKS[Look()]
	return ask.lay or parts.buffs.lay, (L.long.size or ICON) * Scale()
end

-- "LEFT": starts at the right and runs leftward. "RIGHT": the mirror.
function S.Side() return parts.buffs.side end
function S.AskSide() return ask.side end
function S.AskWrap() return ask.wrap end
function S.UnderBuffs() return Under() end

-- fn(side) runs whenever what sits in the missing/request piece needs re-laying: side, wrap, or fold changed.
function S.OnSide(fn) sided[#sided + 1] = fn end

-- Places `frame` at the missing/request piece's starting corner, offset `y` along its wrap direction.
function S.AskAnchor(frame, y)
	local way = Way(ask)
	local to = ask.lay or parts.buffs.lay
	frame:ClearAllPoints()
	frame:SetPoint(way.near, to, way.near, 0, -way.vdir * (y or 0))
end

-- Places `frame` past `to`'s far end: its near corner on `to`'s far one, `gap` out and `y` along its wrap direction.
function S.Beyond(frame, to, gap, y)
	local way = Way(ask)
	frame:ClearAllPoints()
	frame:SetPoint(way.near, to, way.far, -way.toward * gap, -way.vdir * (y or 0))
end

-- Places an entry `x` in from a tray's near end and `y` along its wrap direction.
function S.Place(entry, tray, x, y)
	local way = Way(ask)
	entry:ClearAllPoints()
	entry:SetPoint(way.near, tray, way.near, -way.toward * x, -way.vdir * (y or 0))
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

-- Places an entry `at` out from a tray's near end: across past icons, down/up past bars. Across, it wraps to the next
-- line (S.Fold). An entry gliding along steps to the next line once it's half a slot past the end of its line.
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
	local way = Way(ask)
	entry:ClearAllPoints()
	entry:SetPoint(way.near, tray, way.near, 0, -way.vdir * at)
end

-- Places a tray `gap` after another: past its far end, or below/above it in the bars style.
function S.After(frame, to, gap)
	if not SHAPES[Look()].down then
		S.Beyond(frame, to, gap)
		return
	end
	local way = Way(ask)
	local edge = way.vdir == 1 and (way.toward == -1 and "BOTTOMLEFT" or "BOTTOMRIGHT")
		or (way.toward == -1 and "TOPLEFT" or "TOPRIGHT")
	frame:ClearAllPoints()
	frame:SetPoint(way.near, to, edge, 0, -way.vdir * gap)
end

-- Default and current icons-per-row helpers for Options.lua sliders.
function S.DefaultAcross(which)
	local L = LOOKS[Look()]
	if which == "ask" then return Within(ask, L, BEYOND.keep) end
	return L.step and Within(parts[which] or parts.buffs, L, Across(L)) or 1
end
function S.GetAcross(which)
	local fit = T.db.fit or NONE_FIT
	local key = which == "ask" and "askAcross" or which == "harm" and "harmAcross" or "across"
	return fit[key] or S.DefaultAcross(which)
end
function S.SetAcross(which, count)
	T.db.fit = T.db.fit or {}
	local key = which == "ask" and "askAcross" or which == "harm" and "harmAcross" or "across"
	local part = which == "ask" and ask or parts[which]
	local def = S.DefaultAcross(which)
	T.db.fit[key] = count ~= def and count or nil
	if part then
		part.asked = nil
		-- Drop stale grip width so the new count takes effect right away without Plan overwriting it.
		if part.box and Shy.core and Shy.core.db and Shy.core.db.hud and Shy.core.db.hud[part.box.id] then
			Shy.core.db.hud[part.box.id].w = nil
		end
		part.hadSize = part.box and HUD.HasSize(part.box) or false
	end
	S.Apply()
end

-- For tests: the rows, the depth bar, each style's containers, the gap bar and the cap bar.
function S.Parts() return parts, depth, made, apart, cap end
function S.AskPart() return ask end

-- An invisible vertical status bar that things are anchored to. `down`: it fills from the top.
local function Bar(down)
	local bar = CreateFrame("StatusBar", nil, box)
	bar:SetOrientation("VERTICAL")
	bar:SetReverseFill(down)
	bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	bar:GetStatusBarTexture():SetAlpha(0)
	return bar
end

local function MakeBars()
	depth = Bar(true)
	depth:SetPoint("TOPLEFT", box, "TOPLEFT")
	depth:SetPoint("TOPRIGHT", box, "TOPRIGHT")
	depth:SetHeight((PULL.deep + 1) * Scale())
	depth:SetMinMaxValues(-1, PULL.deep)
	depth:SetValue(0)
	-- The gap bar gets the rows' height too: almost empty for an empty row, full for any real row (ROWS).
	apart = Bar(true)
	apart:SetPoint("TOPLEFT", depth:GetStatusBarTexture(), "BOTTOMLEFT")
	apart:SetPoint("TOPRIGHT", depth:GetStatusBarTexture(), "BOTTOMRIGHT")
	apart:SetHeight(APART * Scale())
	apart:SetMinMaxValues(ROWS.floor, ROWS.least)
	apart:SetValue(ROWS.empty)
	cap = Bar(false)
	cap:SetHeight(Scale())
	cap:SetMinMaxValues(-1, 0)
	cap:SetValue(0)
end

local NO_GRIP = {}
local function EditOnly() return not HUD.IsUnlocked() and NO_GRIP or nil end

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
local LEAST = { buffs = { 1, 1 }, harm = { 1, 1 }, ask = { 1, 1 } }
Plan = function(L, scale)
	T.db.fit = T.db.fit or {}
	local wide = (L.step and L.fewest * L.step - GAP or L.line or WIDTH) * scale + Room()
	LEAST.buffs[1], LEAST.buffs[2] = wide, L.row * scale
	LEAST.harm[1], LEAST.harm[2] = wide, L.row * scale
	local shape = SHAPES[Look()]
	local askMinW = (shape.down and shape.width or Slot(shape)) * scale + Room()
	LEAST.ask[1], LEAST.ask[2] = askMinW, AskRow(L) * scale
	if not HUD.Made then return end
	-- A custom size is reapplied here, worked out for this style without laying out twice.
	planning = true
	local line, _, _, own, askAcross = Fitted()
	HUD.Made(box, line * scale + Room(), DefaultLines(parts.buffs, L) * L.row * scale)
	HUD.Made(hbox, (Loose() and own or line) * scale + Room(), DefaultLines(parts.harm, L) * L.row * scale)
	if rbox then HUD.Made(rbox, AskWidth(askAcross) * scale + Room(), DefaultLines(ask, L) * AskRow(L) * scale) end
	planning = false
	set[box], set[hbox] = nil, nil   -- Refit passes the fitted widths again
	local fit = T.db.fit
	for _, part in ipairs({ parts.buffs, parts.harm, ask }) do
		if part.box then
			local has = HUD.HasSize(part.box)
			if not has then
				part.asked = nil
				if part.hadSize then
					if part.ask then fit.askAcross, fit.askLines = nil, nil
					elseif part.harm then fit.harmAcross, fit.harms = nil, nil
					else fit.across, fit.lines = nil, nil end
				end
			elseif part.asked then
				Keep(part, part.asked[1], part.asked[2])
			end
			part.hadSize = has
		end
	end
end

-- Saves a window's size in whole pieces (T.db.fit). Matching the style's default saves nothing. Under the buffs the
-- debuffs keep their width. Returns true if it changed.
Keep = function(part, width, height)
	local L, scale = LOOKS[Look()], Scale()
	local fit = T.db.fit
	local lines = math.max(1, math.floor(height / ((part.ask and AskRow(L) or L.row) * scale) + 0.5))
	if lines == DefaultLines(part, L) then lines = nil end
	local was, were, across
	if part.ask then
		local shape = SHAPES[Look()]
		local step = Slot(shape) + shape.gap
		across = not shape.down and math.max(1, math.floor(((width - Room()) / scale + shape.gap) / step + 0.5)) or nil
		if across == Within(ask, L, BEYOND.keep) then across = nil end
		was, were = fit.askAcross, fit.askLines
		fit.askAcross, fit.askLines = across, lines
	else
		across = L.step and math.max(L.fewest, math.floor(((width - Room()) / scale + GAP) / L.step + 0.5)) or nil
		if across == (L.step and Within(part, L, Across(L))) then across = nil end
		if part.harm then
			was, were = fit.harmAcross, fit.harms
			if not Loose() then across = was end
			fit.harmAcross, fit.harms = across, lines
		else
			was, were = fit.across, fit.lines
			fit.across, fit.lines = across, lines
		end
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

-- Restores a row's direction, wrap and fit settings when a layout step is undone.
local function TakeState(sideKey, growKey, wrapKey, acrossKey, linesKey)
	local fit = T.db.fit or NONE_FIT
	return { T.db[sideKey], T.db[growKey], T.db[wrapKey], fit[acrossKey], fit[linesKey] }
end
local function PutState(part, sideKey, growKey, wrapKey, acrossKey, linesKey, kept)
	if type(kept) ~= "table" then
		Sided(part, sideKey, kept)
		return
	end
	T.db[sideKey], T.db[growKey], T.db[wrapKey] = kept[1], kept[2] or "auto", kept[3] or (part.ask and "auto" or "DOWN")
	T.db.fit = T.db.fit or {}
	T.db.fit[acrossKey], T.db.fit[linesKey] = kept[4], kept[5]
	part.asked = nil
	S.Apply()
	if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
	if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
end

-- Resets a piece's direction, wrap, and/or width/height settings (called on SHY_HUD_RESET and HUD.ResetAll).
local function ResetPiece(target, what)
	T.db.fit = T.db.fit or {}
	local hit = false
	if target == box or target == nil then
		hit = true
		if what ~= "size" then T.db.buffsGrow, T.db.buffsWrap, T.db.buffsSide = "auto", "DOWN", nil end
		if what ~= "place" then T.db.fit.across, T.db.fit.lines, parts.buffs.asked = nil, nil, nil end
	end
	if target == hbox or target == nil then
		hit = true
		if what ~= "size" then T.db.debuffsGrow, T.db.debuffsWrap, T.db.debuffsSide = "auto", "DOWN", nil end
		if what ~= "place" then T.db.fit.harmAcross, T.db.fit.harms, parts.harm.asked = nil, nil, nil end
	end
	if (rbox and target == rbox) or target == nil then
		hit = true
		if what ~= "size" then T.db.missingGrow, T.db.missingWrap, T.db.missingSide = "auto", "DOWN", nil end
		if what ~= "place" then T.db.fit.askAcross, T.db.fit.askLines, ask.asked = nil, nil, nil end
	end
	if not hit then return end
	wasLoose = Loose()
	S.Apply()
	if Shy.Settings and Shy.Settings.Refresh then Shy.Settings.Refresh() end
	if HUD.Panel and HUD.Panel.Refresh then HUD.Panel.Refresh() end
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
		strata = "LOW",   -- under every window, like the game's aura frames
		switch = {
			get = function() return T.db.shelf == true end,
			set = function(on) Shy.Settings.Change("Buffs", "look", on and Look() or "off") end,
		},
		width = wide + Room(), height = lines * L.row * Scale(),
		point = { "TOPRIGHT", "TOPRIGHT", -260, -6 },
		dock = { to = MapBox, side = "LEFT", label = "Beside the map" },
		-- Also up with only the debuffs on, since the debuffs and the missing buffs dock to it.
		shown = function() return (T.db.shelf or T.db.debuffs) and true or false end,
		empty = function() return Empty(parts.buffs) end,
		host = true,   -- the debuffs dock under it
		seat = false,  -- nothing else docks to it
		-- In Edit Mode the debuffs go below the whole buff window, and an empty row shows its sample.
		sample = function()
			hung = nil
			Hang()
		end,
		grip = { flow = Flowed(parts.buffs), min = LEAST.buffs, points = EditOnly },
		shows = { secure = true },   -- your buffs are secure frames, and click-to-cast buttons sit by them
	})
	parts.buffs.box = box
	MakeRow(parts.buffs)
	parts.buffs.wrap = WrapOf(parts.buffs)
	parts.buffs.side = (not GROW[T.db.buffsGrow] and Alone(parts.buffs) and SIDES[T.db.buffsSide or ""] and T.db.buffsSide) or SideOf(parts.buffs)
	MakeBars()
	-- The debuffs can dock anywhere from its top to its bottom, so they sit right under the last row.
	box.dockSlack = true
	parts.buffs.lay:SetSize(wide, Tall(parts.buffs))
	Lay(parts.buffs)
	hbox = HUD.Create({
		id = "shybuffs-debuffs", title = "Debuffs",
		group = "buffs",
		strata = "LOW",   -- under every window, like the game's aura frames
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
		grip = { flow = Flowed(parts.harm), min = LEAST.harm, points = EditOnly },
		shows = { secure = true },
	})
	parts.harm.box = hbox
	local _, _, _, _, askAcross, askLines = Fitted()
	local askWide = AskWidth(askAcross) * Scale()
	rbox = HUD.Create({
		id = "shybuffs-missing", title = "Missing buffs",
		group = "buffs",
		strata = "LOW",   -- under every window, like the game's aura frames
		switch = {
			get = function() return T.db.missing == true end,
			set = function(on) Shy.Settings.Change("Buffs", "missing", on) end,
		},
		sample = function()
			if ask.lay then Examples() end
		end,
		width = askWide + Room(), height = askLines * L.row * Scale(),
		point = { "TOPRIGHT", "TOPRIGHT", -510, -6 },
		shown = function() return Wanted(ask) end,
		dock = { to = box, side = parts.buffs.side, label = "Beside the buffs", back = "Beside missing buffs" },
		seat = false,   -- nothing docks to it
		grip = { flow = Flowed(ask), min = LEAST.ask, points = EditOnly },
		shows = { secure = true },
	})
	ask.box = rbox
	MakeRow(ask)
	ask.lay:SetSize(askWide, askLines * L.row * Scale())
	ask.wrap = WrapOf(ask)
	ask.side = (not GROW[T.db.missingGrow] and Free(ask) and SIDES[T.db.missingSide or ""] and T.db.missingSide) or SideOf(ask)
	Lay(ask)
	Plan(L, Scale())
	-- The gamepad's View button reaches the missing buffs' ask button and icons, when there are any. It can't reach the
	-- buff rows: the pad cursor can't select the game's aura buttons inside an addon's frame.
	if UI.PadPiece then UI.PadPiece(rbox, ask.pad) end
	-- Each row's direction, wrap and fit are saved in this addon, not with its position, so Edit Mode's undo needs
	-- these to restore them.
	if HUD.Undo then
		HUD.Undo.Keeper({ id = "shybuffs-shelf", title = "Buffs",
			take = function() return TakeState("buffsSide", "buffsGrow", "buffsWrap", "across", "lines") end,
			put = function(kept) PutState(parts.buffs, "buffsSide", "buffsGrow", "buffsWrap", "across", "lines", kept) end })
		HUD.Undo.Keeper({ id = "shybuffs-debuffs", title = "Debuffs",
			take = function() return TakeState("debuffsSide", "debuffsGrow", "debuffsWrap", "harmAcross", "harms") end,
			put = function(kept) PutState(parts.harm, "debuffsSide", "debuffsGrow", "debuffsWrap", "harmAcross", "harms", kept) end })
		HUD.Undo.Keeper({ id = "shybuffs-missing", title = "Missing buffs",
			take = function() return TakeState("missingSide", "missingGrow", "missingWrap", "askAcross", "askLines") end,
			put = function(kept) PutState(ask, "missingSide", "missingGrow", "missingWrap", "askAcross", "askLines", kept) end })
	end
	-- Placed before they docked, so they stay where you put them.
	local spot = HUD.Spot(hbox)
	if spot and HUD.Docked(hbox) then HUD.SetSpot(hbox, spot) end
	MakeRow(parts.harm)
	parts.harm.lay:SetSize(wide, 1)
	parts.harm.veil:SetSize(wide + 2 * PULL.edge, PULL.spill)
	parts.harm.wrap = WrapOf(parts.harm)
	parts.harm.side = (not GROW[T.db.debuffsGrow] and Free() and SIDES[T.db.debuffsSide or ""] and T.db.debuffsSide) or SideOf(parts.harm)
	Lay(parts.harm)
	wasLoose = Loose()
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
	-- Dragged out from under the buffs, the debuffs' window moves to where the row was drawn, so nothing jumps.
	-- In Edit Mode the window is already there, so it isn't moved or resized mid-drag.
	Shy:OnFor("SHY_HUD_MOVING", hbox, function()
		local wasRiding = sinking
			or Under() and parts.buffs.side == parts.harm.side and parts.buffs.wrap == "DOWN" and parts.harm.wrap == "DOWN"
		if HUD.IsUnlocked() or not wasRiding then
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
	Shy:On("SHY_HUD_RESET", ResetPiece)
	hooksecurefunc(HUD, "ResetAll", function() ResetPiece(nil, nil) end)
	-- Rows recheck their side once what docks to the dropped window is placed.
	Shy:On("SHY_HUD_MOVED", function(moved)
		parts.buffs.preDockSide, parts.harm.preDockSide, ask.preDockSide = nil, nil, nil
		if moved == hbox then
			if Loose() then
				parts.harm.lingers = GetTime() + GHOST.linger
				C_Timer.After(GHOST.linger, Haunt)
			end
			Hang()
		end
		local sized = moved == box and parts.buffs or moved == hbox and parts.harm or moved == rbox and ask or nil
		if sized and sized.asked and Keep(sized, sized.asked[1], sized.asked[2]) then S.Apply() end
		inMoved = true
		Turn()
		inMoved = false
		C_Timer.After(0, Turn)
	end)
	Shy:On("SHY_MINIMAP_PLACED", Turn)
	-- Without a written place the lines are as wide as the room beside the map, and the unit frames in it only move to
	-- their places in the new layout on the next frames.
	Shy:On("SHY_LAYOUT_ARRIVE", function() C_Timer.After(0.2, Turn) end)
	-- Dragging the map updates each row's side and room as it moves, not just on drop.
	Shy:OnFor("SHY_HUD_CARRIED", box, Turn)
	-- A dragged row flips the moment it crosses the screen center or meets something it would rest against.
	Shy:OnFor("SHY_HUD_AGAINST", box, Turn)
	Shy:OnFor("SHY_HUD_AGAINST", hbox, Turn)
	Shy:OnFor("SHY_HUD_AGAINST", rbox, Turn)
	local function Dragging(moved)
		local part = moved == box and parts.buffs or moved == hbox and parts.harm or ask
		if SideOf(part) ~= part.side then Turn() end
	end
	Shy:OnFor("SHY_HUD_DRAGGING", box, Dragging)
	Shy:OnFor("SHY_HUD_DRAGGING", hbox, Dragging)
	Shy:OnFor("SHY_HUD_DRAGGING", rbox, Dragging)
	Shy:On("SHY_THEME", function()
		for _, part in ipairs({ parts.buffs, parts.harm, ask }) do
			if part.pull then Ink(part.pull, true) end
		end
		Examples(true)
		Shade(parts.harm.ghost, Way(parts.harm))
	end)
	Shy:On("SHY_HUD_LAYOUT", function()
		for _, part in ipairs({ parts.buffs, parts.harm, ask }) do
			if part.pull then Ink(part.pull) end
		end
	end)
	Shy:On("SHY_HUD_FIXED", function(fixed)
		if fixed ~= box and fixed ~= hbox and fixed ~= rbox then return end
		S.Apply()
		-- The message comes before the row gets its new place, and the lines depend on what it's docked to.
		C_Timer.After(0, Turn)
	end)
	Shy:On("SHY_BUFFS_KNOWN", function()
		ns.WhenFree("shelf-known", function()
			local _, kept = Filters()
			for _, pair in pairs(made) do K.Filters(pair.buffs, "forever", kept) end
			Stir()
		end)
	end)
	Shy:On("SHY_BUFFS_NEVER", function()
		ns.WhenFree("shelf-never", function()
			local timed, kept = Filters()
			for _, pair in pairs(made) do
				K.Filters(pair.buffs, "long", timed)
				K.Filters(pair.buffs, "forever", kept)
			end
			Stir()
		end)
	end)
end
