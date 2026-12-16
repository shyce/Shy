-- The shelf beside the minimap: what you carry between fights, and every debuff on you under it.
--
--     [f][f][long][long][long][weapon] [B] +---- minimap ----
--                 [debuff][debuff][debuff] [D]
--
-- From the minimap outward: your weapon's coating (framed in your color), then timed buffs, the one soonest out
-- first, then the buffs that never run out, in the same run. Rows wrap downward. Your debuffs start a row of their
-- own under them in the same form, framed in their kind's color. Every buff stands here, short ones too. The look is
-- a setting (T.db.look), each built when first wanted:
--   run     icons, a hair of your color draining under each, the time under that
--   pills   each a pill: its icon and its time beside it, its foot draining
--   bars    one to a line: name, time, the bar running down (a debuff's in its kind's color)
--   watch   larger icons, the time in the icon's foot, the frame a bezel of your color running out round it
-- In every look a time is gold in its last half minute and beats in its last ten, and one that comes slides in
-- from its row's start. The tooltip of the one under the mouse is Caster.lua's.
--
-- The buffs and the debuffs are two windows, each with a handle at its row's start, inside its edge: the buffs'
-- in your color, the debuffs' in the look's red. While the debuffs stand under the buffs the two handles make one
-- bar, split between the two. A click on a handle slides its row in under it, and a click slides it back out, in a
-- fight too. Lit in its color, the row is out; dark, it's away. Its chevron points the way a click sends the row.
-- Pressed and moved, a handle drags its window anywhere, as a title bar does. The debuffs are docked under the buffs
-- (the core's dock: brought back near them, the seat shows and they join again). Taken away, they carry their
-- handle with them, a bar of their own. Free, they run from their handle toward the screen's middle, and the handle
-- stays where you let go of it when they turn. With none on you, their row shows a quiet line and its name while you
-- hold it, a moment after, and under the mouse (Ghost). What you'd ask for and what you'd give stand in the buffs'
-- row and go with it (S.End).
-- The buffs dock beside the map's panel and go with it: left of it while the screen has room there, else right of
-- it. Where another piece stands nearer than their rows run (the head at the screen's top, by a map made wide), the
-- rows are cut shorter and wrap down: they stay by the map, clear of it (Line, HUD.DockRoom). What stands past their
-- end gets the room that is left: past it, it folds down onto another line, a slot to an icon, so it stays clear of
-- that piece too (BEYOND, S.Fold).
-- Dragged near any side of the map they dock there (an outline shows where). Let go anywhere else, they stay
-- where you put them. Each row's handle stands on the side it rests against, the map or another piece or the edge
-- of the screen, and the row runs away from it; with nothing beside it, from the nearer edge of the screen. As you
-- drag a row it turns the moment that changes. Run rightward everything is the mirror: the handle at its left, what
-- you'd ask for and give past its right end (S.Side, S.Beyond, S.Along).
-- Buffs and debuffs are each a container of their own, in a frame of ours that slides (its lay) inside one that cuts
-- off what passes its edge (its veil), clipping only while it moves. A row put away is hidden, so the game stops
-- laying it out. Under the buffs, the debuffs hang from a bar told how tall the buffs' rows stand (the game may keep
-- that from us in a fight, and a bar takes it), so they start under the buffs wherever those end. Only what is drawn
-- hangs from that bar: the two windows and what their movers cover stand by sizes of our own, so the game never
-- keeps their place from us.

local ADDON, ns = ...
local T, K = ns.T, ns.Kit
local HUD, Skin, UI, Theme = Shy.HUD, Shy.Skin, Shy.UI, Shy.Theme
local C = UI.colors

local S = {}
ns.Shelf = S

local ICON = 26                  -- an icon at the default size; the setting scales the row
local GAP, APART = 3, 9          -- between two icons, and before the debuffs
-- A row no taller than this holds nothing. An empty container is a unit square, give or take the screen's pixels;
-- the smallest row there is (a bar's) is many times that.
local NONE = 4
-- The gap bar's reach, in a row's own units. empty: an empty row's height (a unit); floor: the bar's least, a hair
-- under that, so it is never quite at nothing; least: the least row there is (a bar's), where the gap is whole.
local ROWS = { floor = 0.9, empty = 1, least = 18 }
local PER_ROW = 8
local LASTING = 30 * 86400       -- any duration counts as timed; none at all does not
local WIDTH = PER_ROW * ICON + (PER_ROW - 1) * GAP
local PILL = 64                  -- a pill's width: four to a row, on a row of their own width
local WATCH = 30                 -- the watch's icons: seven to a row
local BAR_GAP = 1                -- between two bars: a hairline, so they read as one list

-- The slide. edge: how far past a row's start it is still drawn (an icon's glow), and where it goes under as it
-- slides; deep: the depth bar's reach, in a row's units; spill: how far down and outward a veil reaches past its
-- window (every row, and what you'd ask for and give beside them); follow: frames the depth is told after anything
-- stirs it. A row slides as a drawer does (Shy.Drawer's Ease, OUT and BACK).
local PULL = { edge = 3, deep = 2000, spill = 1600, follow = 6 }

-- The run past the rows' far end: what you give, what you lack and the ask button, one slot each, and under them
-- what you'd offer your target. keep: the slots the rows always leave it beside the map, so the rows don't jump
-- about as it comes and goes. Where more come than fit before the next piece, it folds down onto more lines.
local BEYOND = { keep = 3 }

-- The handles. width: a handle's width (a drawer's is 10); gap: between it and its row; least: its least height;
-- ends, sides: texels the art's round ends and sides take (two texels a unit); caret: the chevron's size; shade: its
-- shadow; out, away: how much of its color a handle has while its row is out and while it's away; press: the more
-- it darkens pressed; glow: its light under the mouse; fade: seconds it takes to change.
local SPINE = { width = 14, gap = 4, least = 26, ends = 14, sides = 7, caret = 10, shade = 0.55,
	out = 0.85, away = 0.28, press = UI.PRESS, glow = 0.18, fade = UI.MOTION.quick }
-- The chevron's color while its row is out, and while it's away.
local CARET = { out = { 1, 1, 1 }, away = { 0.6, 0.62, 0.66 } }
local TURN = { right = math.pi / 2, left = -math.pi / 2 }

-- The empty debuffs' row, taken away (Ghost). linger: seconds it stays after you let go; fade: seconds to come and
-- go; alpha: how much it shows; line: the strength of its line at the handle, fading to none at the row's end;
-- size: its words.
local GHOST = { linger = 4, fade = 0.25, alpha = 0.85, line = 0.7, size = 12, words = "No debuffs" }

-- The two ways a row runs. near: the corner it starts from (its handle's side); far: the other; foot: the veil's
-- far foot; toward: x toward the handle, where a row goes away; across: the flow; inward, outward: the chevron's
-- way in under the handle and back out.
local SIDES = {
	LEFT = { near = "TOPRIGHT", far = "TOPLEFT", foot = "BOTTOMLEFT", toward = 1, across = "Left", inward = "right", outward = "left" },
	RIGHT = { near = "TOPLEFT", far = "TOPRIGHT", foot = "BOTTOMRIGHT", toward = -1, across = "Right", inward = "left", outward = "right" },
}

local SLOTS = { AuraContainerItemEnchantmentSlot.MainHand, AuraContainerItemEnchantmentSlot.OffHand }

-- Each look: its pieces' specs (Kit.Maker's or Kit.BarMaker's), a line's height, and how many lines each window
-- keeps room for (rows: the buffs; harm: the debuffs). `shelf` names the row a piece arrives in, from its start.
-- step: a piece and the gap after it, and fewest: the fewest a line is cut to where room runs short (Line).
-- body: how tall a piece is drawn, its time under it left out. A handle is that tall.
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
		-- One that never runs out has no time: its pill is its icon in a plate of the same make.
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

-- What stands past the buffs wears the look (Kit.Entry): an icon of the row's size, an icon in a pill's plate, a bar.
-- Past bars they stand down a column of shorter bars, beside the buffs' own, one list from the first to the last.
-- gap: between two of them; out: past the buffs' end; between: what you give and what you lack.
local SIDE = 180   -- a bar past the bars: room for a buff's whole name and its time
local SHAPES = {
	run = { kind = "icon", size = ICON, gap = GAP, out = 8, between = 4 },
	watch = { kind = "icon", size = WATCH, gap = GAP, out = 8, between = 4 },
	pills = { kind = "pill", size = ICON, pill = PILL, gap = GAP, out = 8, between = 4 },
	bars = { kind = "bar", size = K.BAR, width = SIDE, gap = BAR_GAP, out = 3, between = BAR_GAP, down = true },
}

S.LOOKS, S.WIDTH, S.GAP, S.APART, S.PULL, S.SPINE, S.SIDES, S.GHOST = LOOKS, WIDTH, GAP, APART, PULL, SPINE, SIDES, GHOST

local box, hbox                  -- the buffs' window, and the debuffs'
local sided = {}                 -- told when the buffs' side changes (S.OnSide)
local made = {}                  -- look -> { buffs = its container, harm = its debuffs' }, built when first wanted
local set = setmetatable({}, { __mode = "k" })   -- frame -> the width Refit gave it
local depth                      -- the bar the debuffs hang from under the buffs
local apart                      -- under it, the gap over the debuffs: none under an empty row
-- The two rows: what says they're put away, their window, its veil, the lay that slides in it, their handle (pull),
-- the frame their mover covers (area), the side they run from, and how far out they stand (1 out, 0 away).
local parts = {
	buffs = { key = "buffsTucked", out = 1, side = "LEFT" },
	harm = { key = "debuffsTucked", out = 1, side = "LEFT", harm = true },
}

-- The room a handle takes at its row's start, inside its window.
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

-- How many pieces a look's line holds, as it comes.
local function Across(L)
	return math.floor(((L.line or WIDTH) + GAP) / L.step + 0.5)
end

-- The rows as you sized their windows (T.db.fit: icons a line, lines kept room for), else as the look has them:
-- the buffs' line, the buffs' lines, the debuffs' lines, and the debuffs' line while they stand on their own.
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

-- How tall each window is made: never read back, for the debuffs hang from what the game may keep secret.
local function Tall(part)
	local _, lines, harms = Fitted()
	return (part.harm and harms or lines) * LOOKS[Look()].row * Scale()
end

local function Way(part)
	return SIDES[part.side]
end

-- What a row holds is on: your buffs or what stands with them; your debuffs.
local function Wanted(part)
	if part.harm then return T.db.debuffs and true or false end
	return (T.db.shelf or T.db.missing or T.db.give or T.db.offer) and true or false
end

local function Away(part)
	return T.db[part.key] == true
end

-- The debuffs docked under the buffs (the core's dock: dockedBy is what a docked box hangs from).
local function Under()
	return hbox ~= nil and HUD.Docked(hbox) ~= nil and hbox.dockedBy == box
end

-- The debuffs stand on their own: placed, docked by another piece, or in your hand. Else they hang under the buffs.
local function Loose()
	return hbox ~= nil and (HUD.IsDragging(hbox) or not Under())
end

-- Placed where you let go of it, nothing holding it: its handle is where it stands. (The debuffs when none is named.)
local function Free(part)
	if part and not part.harm then
		return box ~= nil and not HUD.IsDragging(box) and HUD.Docked(box) == nil and HUD.IsPlaced(box)
	end
	return hbox ~= nil and not HUD.IsDragging(hbox) and HUD.Docked(hbox) == nil
end

local Turn, Haunt, Examples
local Plan, Keep, Flowed, Sided   -- (the windows' sizes and sides: over S.Start)
-- What the buffs dock to: the map's piece. None while ShyDock's layout stands the map low (a bottom corner, the
-- floor's middle): the buffs keep the top right, where ShyDock homes them, and don't go down onto the bars.
local function MapBox()
	if Shy.Console.MapLow() then return nil end
	return MinimapCluster and HUD.Adopted(MinimapCluster) or nil
end

-- UIParent units a unit of `frame`'s.
local function Scaled(frame)
	return frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

-- The middle of a row's handle and its top, UIParent units: x across the handle, so a turn keeps it put.
local function Handle(part)
	part = part or parts.harm
	local own, way = part.box, Way(part)
	if not way then return nil end
	local k = Scaled(own)
	local near, top = way.toward == 1 and own:GetRight() or own:GetLeft(), own:GetTop()
	if not (near and top) or issecretvalue(near) or issecretvalue(top) then return nil end
	return { near * k - way.toward * (part.pull.wide or SPINE.width) * k / 2, top * k }
end

-- With nothing beside it, a row runs away from the nearer edge of the screen, its handle on that edge.
local function Halves(part)
	local at = part.box
	local left, right = at:GetLeft(), at:GetRight()
	if not (left and right) then return part.side end
	local k = at:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return (left + right) / 2 * k < UIParent:GetWidth() / 2 and "RIGHT" or "LEFT"
end

-- The way a row runs from the side its handle rests against: a handle at its right runs it leftward.
local RUNS = { RIGHT = "LEFT", LEFT = "RIGHT" }

-- Free with nothing beside it: its handle says which way it runs, and stays where you let go of it.
local function Alone(part)
	if not Free(part) then return false end
	if part.harm then return true end
	local against, level = HUD.Against(part.box)
	return not (RUNS[against] or RUNS[level])
end

-- The side each row runs from now, or in your hand where it would land: away from what it rests against (the side
-- facing the map, or over or under it the edge it lines up with), else from the nearer edge of the screen. With no
-- map to dock to, the buffs stand by the screen's top right and run leftward.
-- The debuffs go with the buffs while under them, and away from another piece they dock by. Free or in your hand, a
-- row runs from its handle toward the screen's middle: as you carry it across, it turns round the handle (Regrip).
local function SideOf(part)
	if part.harm and not Loose() then return parts.buffs.side end
	if not part.box then return part.side end
	local against, level = HUD.Against(part.box)
	local held = part.side and HUD.IsDragging(part.box)
	-- (By a piece or a seat it would dock to, it waits: turned there it would leave the seat. Letting go decides.)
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

-- A free row stood so its handle's middle is at `at` again (Handle), kept as your place: a turn or a new size
-- leaves the handle where you let go of it.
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

-- A row in your hand, turned: taken up again with its handle's middle at `at` (Handle), still under the mouse.
local function Regrip(part, at)
	local own = part.box
	local way, k = Way(part), Scaled(own)
	local x = at[1] + way.toward * (part.pull.wide or SPINE.width) * k / 2
	own:StopMovingOrSizing()
	own:ClearAllPoints()
	own:SetPoint(way.near, UIParent, "BOTTOMLEFT", x / k, at[2] / k)
	own:StartMoving()
end

-- Every timed buff, and the ones known never to run out. Neither shows a spell on your "Never show" list.
local function Filters()
	local never = ns.Never and ns.Never.Set() or nil
	return { maxDuration = LASTING, excludeSpellIDs = never }, { includeSpellIDs = T.db.known.forever, excludeSpellIDs = never }
end

-- A piece's spec with the group's own fields.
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
	-- The coating's piece is a group's piece in all but its filters, so it lays out as one of the row.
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

-- Every look's rows take the same settings; only the look's watch you.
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

-- Under the buffs, the debuffs' top: under the buffs' rows while they stand out (APART under them, none while
-- they're empty), the top while they're away, and under the whole of the buffs' window in layout mode (so the two
-- windows never lie over each other there). The game keeps the rows' height from us, so two bars hang the debuffs:
-- the depth, as tall as the rows, and the gap bar under it (Start). Where the height can be read it glides with the
-- buffs as they slide.
local hung   -- the debuffs' veil hangs from the gap bar
local function Tell()
	if not depth then return end
	local buffs, pair = parts.buffs, made[Look()]
	-- (The rows' height, and what the gap bar is told: an empty row's height, none; the least row's, all of the gap.)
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
	-- (Each told again only as it changes, where that can be seen: the debuffs hang from both.)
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
	-- (The depth's fill starts a unit long, so it never stands at nothing: that unit is taken back here. The fill is as
	-- wide as the buffs' window: the row starts a handle's room in from its corner.)
	local scale, way = Scale(), Way(parts.harm)
	local veil = parts.harm.veil
	veil:ClearAllPoints()
	veil:SetPoint(way.near, apart:GetStatusBarTexture(), way.toward == 1 and "BOTTOMRIGHT" or "BOTTOMLEFT",
		way.toward * (PULL.edge - Room()), scale + PULL.edge)
end

-- The game lays a row out a frame or two after what changes it, and tells nobody: the depth is told for a few
-- frames after anything stirs it, then rests.
local follow = 0
local teller = CreateFrame("Frame")
teller:Hide()
teller:SetScript("OnUpdate", Shy.Clocked("buffs: the debuffs kept under the buffs", function(self)
	Tell()
	Haunt()   -- (the debuffs came or went: an empty row taken away shows)
	Examples()   -- (and a row's example goes as something real comes)
	follow = follow - 1
	if follow <= 0 then self:Hide() end
end))
local function Stir()
	follow = PULL.follow
	teller:Show()
end

-- The handles

local function Px(frame)
	local per = Shy.Per(frame)
	return per and 1 / per or 1
end

-- The chevron and its shade, a pixel the way it points while pressed.
local function Seat(pull)
	local px = Px(pull)
	local x = pull.pressed and (pull.way == "right" and px or -px) or 0
	pull.caret:ClearAllPoints()
	pull.caret:SetPoint("CENTER", pull, "CENTER", x, 0)
	pull.shade:ClearAllPoints()
	pull.shade:SetPoint("CENTER", pull, "CENTER", x, -px)
end

-- Its color changing over a moment, from wherever it stands.
local Fade = Shy.Clocked("buffs: a handle changing", function(pull, elapsed)
	pull.t = math.min(1, pull.t + elapsed / SPINE.fade)
	local p = Shy.Drawer.Ease(pull.t)
	local a, b, now = pull.from, pull.goal, pull.now
	for i = 1, 3 do now[i] = a[i] + (b[i] - a[i]) * p end
	pull.fill:SetVertexColor(now[1], now[2], now[3])
	if pull.t >= 1 then pull:SetScript("OnUpdate", nil) end
end)

-- A handle's color, the look's own: your color for the buffs, the look's red for the debuffs.
local function Hue(part)
	if part.harm then return C.bad[1], C.bad[2], C.bad[3] end
	return Theme.Accent()
end

-- Lit in its color while its row is out, dark while it's away, deeper pressed. Under the mouse its rim lights, its
-- steel takes a glow and its chevron is bright either way. `now`: at once, no fade.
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

-- The chevron points the way the row will go: in under the handle while it's out, back out while it's away. It
-- turns as the row slides, `p` of the way round.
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

-- A handle `tall` high on whole pixels. `join` "top": the top half of one bar (its round end up, cut straight at
-- the foot, a seam there); "foot": the bottom half.
local function Fit(pull, tall, join)
	local px = Px(pull)
	local function Whole(v) return math.max(1, math.floor(v / px + 0.5)) * px end
	local h = Whole(tall)
	pull.wide, pull.tall = Whole(SPINE.width), h   -- (kept: never read back)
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
		-- (A groove: dark under the buffs' half, a light edge on the debuffs'.)
		if join == "top" then pull.seam:SetColorTexture(0, 0, 0, 0.75) else pull.seam:SetColorTexture(1, 1, 1, 0.14) end
	end
	Seat(pull)
end

-- A lay `x` toward its handle from where it stands, its near corner on its veil's, `edge` in.
local function Put(part, x)
	local way = Way(part)
	part.lay:ClearAllPoints()
	part.lay:SetPoint(way.near, part.veil, way.near, way.toward * (x - PULL.edge), -PULL.edge)
end

-- How far a row slides to be gone under its veil's edge: from the far end of what stands in it (what you'd ask for
-- and give, beside the buffs) to that edge, in the lay's units. A window and more where a place is kept from us.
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

-- The row slides away (in under its handle) or back out, from wherever it stands now.
local function Slide(part, away)
	local to = away and 0 or 1
	if part.to == to and not part.mover:IsShown() and part.out == to then
		Point(part)
		return
	end
	-- (A slide turned round partway takes what is left of its time.)
	part.time = (away and Shy.Drawer.BACK or Shy.Drawer.OUT) * math.max(0.25, math.abs(to - part.out))
	Point(part, 0)
	if not away and not part.lay:IsShown() then
		K.Hush()   -- (shown again, the game lays every icon anew: none arrives on its own)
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

-- Where the row stands with nothing moving: out, or away and hidden.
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

-- The empty debuffs, taken away: a line of the look's red from the handle along where the row will run, fading out
-- toward its end, and its words over it. You see where the row is and which way it grows. It comes while you hold
-- the row, stays a moment after you let go, and comes under the mouse; never while debuffs stand there.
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

-- The line's color and the way it fades: strong at the handle, none at the row's end.
local function Shade(ghost, way)
	local c = C.bad
	local strong, none = CreateColor(c[1], c[2], c[3], GHOST.line), CreateColor(c[1], c[2], c[3], 0)
	if way.toward == 1 then ghost.line:SetGradient("HORIZONTAL", none, strong) else ghost.line:SetGradient("HORIZONTAL", strong, none) end
end

-- Laid for the side the row runs from: beside the handle, as long as the row.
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

-- Shown or put away as it should be now, over a moment.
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

-- A handle: steel in its row's color, the chevron on it, cut to its own height (joined, it shows its half of the
-- one bar). A click slides its row; a press that moves drags its window.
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
	-- (Taken hold of by its handle, a row keeps the handle in your hand as it comes away: SHY_HUD_MOVING below.)
	pull:HookScript("OnMouseDown", function() part.grabbed = true end)
	pull:HookScript("OnMouseUp", function() part.grabbed = false end)
	HUD.Carry(part.box, pull)
	part.pull = pull
end

-- A row's mover lies over `over`, `tall` high.
local function Cover(part, over, tall)
	local way, area = Way(part), part.area
	area:ClearAllPoints()
	area:SetPoint(way.near, over, way.near)
	area:SetPoint(way.far, over, way.far)
	area:SetHeight(tall)
end

-- Each handle at its row's start, inside its window, as tall as a piece (or the least a handle needs). Under the
-- buffs, the debuffs' handle stands right under the buffs' one: the two make one bar.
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
	-- (Each mover over its own window, sized by our own numbers: never over what hangs from the game's.)
	Cover(buffs, box, Tall(buffs))
	Cover(harm, hbox, Tall(harm))
	Ghost(set[harm.lay], harm.pull.tall or tall)
	Haunt()
end

-- A row's veil on its own window, reaching past its foot and its far end (what stands beyond the buffs).
local function Veil(part)
	local way, veil = Way(part), part.veil
	veil:ClearAllPoints()
	veil:SetPoint(way.near, part.box, way.near, way.toward * (PULL.edge - Room()), PULL.edge)
	veil:SetPoint(way.foot, part.box, way.far, -way.toward * PULL.spill, -PULL.spill)
end

-- The example. While the screen is arranged, a row with nothing in it shows made-up ones: in its look, at its size,
-- running its way, as many as its window holds. Ours alone, in the row's own lay, so it goes away with the row.
-- Each: a spell, the seconds it has left (none: it never runs out), a debuff's kind. of: the longest any lasts, what
-- a bar and a hair are a share of. text, hair, under: a time under an icon, the hair over it, its gap.
local EXAMPLE = {
	buffs = { { 1243, 1740 }, { 1126, 1500 }, { 1459, 1080 }, { 14752, 600 }, { 467, 25 }, { 19740 } },
	harm = { { 172, 14, "Magic" }, { 2818, 9, "Poison" }, { 11196, 48, "None" } },
	shapes = {
		run = { kind = "icon", size = ICON }, watch = { kind = "icon", size = WATCH },
		pills = { kind = "pill", size = ICON, pill = PILL }, bars = { kind = "bar", size = K.BAR, width = WIDTH },
	},
	of = 1800, text = 10, hair = 2, under = 1,
}

-- Whether a row shows its example now: asked for while the screen is arranged, switched on, and holding nothing.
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

-- A row's example and its `i`th icon, made once and kept.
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

-- Both rows' examples made ahead, out of sight, as the loading screen comes down: the screen arranged for the first
-- time only lays them.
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
	-- (A row filled or emptied while the screen is arranged: its piece is up, or waits for its group again.)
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
	-- (Laid again only as what it goes by changes: this is asked whenever the rows stir.)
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
			-- (Icons with the time under them say it there, the hair over it running out; the rest say it as their look does.)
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

-- Both rows' examples, as they should be now. `again`: laid anew (another look's colors).
function Examples(again)
	for _, part in pairs(parts) do
		if again and part.example then part.example.key = nil end
		Example(part)
	end
end

-- For tests: a row's example, its frame (shown while it stands) with its entries.
function S.Example(harm) return parts[harm and "harm" or "buffs"].example end

-- Where the debuffs hang: from their own window while it stands alone, else from the depth bar under the buffs.
local function Hang()
	if Loose() then Veil(parts.harm) else hung = nil end
	Tell()   -- (the buffs' depth, their face, either way)
	Stand()
	Examples()
end

-- A row laid for the side it runs from: its flow and first corner, its veil, the way one that comes arrives from.
-- The containers turn only while auras can be read.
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

-- A slot of the run past the rows, and the step from one to the next, in the look's units.
local function Slot(shape)
	return shape.size + (shape.kind == "pill" and 2 * K.PILL_PAD or 0)
end

-- How the run past the rows folds (BEYOND): across, the slots a line holds (nil: one line, as long as it likes);
-- room, the width it has (nil: no end).
local fold = { across = nil, room = nil }

-- How long a row runs, in its own units: its look's line, cut short where the room beside the map ends sooner
-- (another piece stands there: the head at the screen's top, by a map made wide). Cut in whole icons, room kept past
-- it for what you'd ask for and give, never under the look's fewest. Bars are one to a line and keep theirs.
-- What is left past the rows is the run's: it folds to fit it (fold).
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

-- The rows as long as there is room for (Line): the windows, the lays and every look's containers. The windows keep
-- their right side (docked, the map's): narrower, they no longer lie over what stands beside them.
-- Taken away on their own, the debuffs keep the look's line.
-- (A width told only when it is another. Never read back: a frame the auras stand in can give a secret width.)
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
	-- (The run past the rows folds another way now: it is laid again, as when the rows turn.)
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

-- Each row's side looked at again (one let go of, the map moved, a setting): laid again where it changed.
local Turned
function Turn()
	if not box then return end
	ns.WhenFree("shelf-side", Turned)
end

function Turned()
	local buffs, harm = parts.buffs, parts.harm
	-- (Where the free debuffs' handle stands before anything turns or sizes them: it stays there.)
	local at = Free() and (harm.at or Handle()) or nil
	harm.at = nil
	local held = Alone(buffs) and Handle(buffs) or nil
	-- (A row in your hand: where its handle is, so it turns round it.)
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
	-- (Kept: where the handle is says which way they run only once you know which end it's at.)
	if Free() then T.db.debuffsSide = harm.side end
	Refit()
	Pin(held, buffs)
	Hang()
	Pin(at)
end

-- The mouse on a row means the icons are yours. The second answer is a place past that row's far end, for whoever
-- stands something beside it.
function S.Under()
	if not box then return nil end
	local pair = made[Look()]
	for key, part in pairs(parts) do
		local own = part.box
		if own:IsShown() and Wanted(part) then
			local over = own:IsMouseOver()
			if issecretvalue(over) then return nil end
			-- Rows that run past the window's foot are the row's too.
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

-- (A row switched on or off, wherever that was done: its piece is told, so Edit Mode has it up or down.)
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
			-- (The game lays the row out as it likes and says nothing: its new size is what says the depth changed.)
			made[look].buffs:HookScript("OnSizeChanged", Stir)
		end
		local scale = Scale()
		local L = LOOKS[look]
		Plan(L, scale)
		local line, lines, harms = Fitted()
		local wide = line * scale
		if Free() and not parts.harm.at then parts.harm.at = Handle() end   -- (sized anew, its handle stays put: Turn)
		box:SetSize(wide + Room(), lines * L.row * scale)
		hbox:SetSize(wide + Room(), harms * L.row * scale)
		parts.buffs.lay:SetSize(wide, lines * L.row * scale)
		parts.harm.lay:SetSize(wide, 1)
		parts.harm.veil:SetSize(wide + 2 * PULL.edge, PULL.spill)
		wipe(set)   -- (sized whole again: Refit cuts them anew)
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

-- The far end of the buffs' first row, for what stands beyond it (Missing.lua, Give.lua, Offer.lua): the buffs'
-- lay, which goes away with them, and an icon's size there.
function S.End()
	local L = LOOKS[Look()]
	return parts.buffs.lay, (L.long.size or ICON) * Scale()
end

-- The side the buffs run from ("LEFT": their start at the right, running leftward; "RIGHT": the mirror), and so
-- which way what stands past them runs.
function S.Side() return parts.buffs.side end

-- Told each time what stands past the buffs is to be laid again: their side changed, or how the run folds (S.Fold).
-- fn(side).
function S.OnSide(fn) sided[#sided + 1] = fn end

-- `frame` past `to`'s far end: its near top corner on `to`'s far one, `gap` out and `y` down.
function S.Beyond(frame, to, gap, y)
	local way = Way(parts.buffs)
	frame:ClearAllPoints()
	frame:SetPoint(way.near, to, way.far, -way.toward * gap, y or 0)
end

-- An entry `x` in from a tray's near end (the end toward the buffs) and `y` down from its top.
function S.Place(entry, tray, x, y)
	local way = Way(parts.buffs)
	entry:ClearAllPoints()
	entry:SetPoint(way.near, tray, way.near, -way.toward * x, -(y or 0))
end

-- How the run past the rows folds: the slots a line holds and the width it has (each nil: no end), and a slot's
-- step along a line and down to the next, in the look's units.
function S.Fold()
	local shape = SHAPES[Look()]
	local slot = Slot(shape)
	return fold.across, fold.room, slot + shape.gap, slot + shape.gap
end

-- The lines `slots` slots of the run take.
function S.Lines(slots)
	local across = fold.across
	if not across or slots <= across then return 1 end
	return math.ceil(slots / across)
end

-- The shape, and the scale it stands at (the Size setting's).
function S.Shape() return SHAPES[Look()], Scale() end

-- An entry `at` out from a tray's near end along the way it runs: across past icons, down past bars. Across, a run
-- that reaches the end of its line goes on at the start of the next one down (S.Fold): an entry gliding along it
-- steps down to the next line half a slot past the end of its own.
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

-- A tray after another, `gap` apart: past its far end, or under it past bars.
function S.After(frame, to, gap)
	if not SHAPES[Look()].down then
		S.Beyond(frame, to, gap)
		return
	end
	local right = parts.buffs.side == "RIGHT"
	frame:ClearAllPoints()
	frame:SetPoint(right and "TOPLEFT" or "TOPRIGHT", to, right and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -gap)
end

-- For tests: the rows (window, veil, lay, handle, area, how far out), the depth bar, each look's containers, the gap bar.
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

-- The least each window is sized to, and the size the look gives it: what "Reset size" goes back to. Told again
-- whenever the look or the icons' size changes.
local LEAST = { buffs = { 1, 1 }, harm = { 1, 1 } }
local planning = false
Plan = function(L, scale)
	T.db.fit = T.db.fit or {}
	local wide = (L.step and L.fewest * L.step - GAP or L.line or WIDTH) * scale + Room()
	for _, least in pairs(LEAST) do least[1], least[2] = wide, L.row * scale end
	if not HUD.Made then return end
	-- (A size of your own is put on again here: its rows are worked out for this look, nothing laid out twice.)
	planning = true
	local full = (L.line or WIDTH) * scale + Room()
	HUD.Made(box, full, L.rows * L.row * scale)
	HUD.Made(hbox, full, L.harms * L.row * scale)
	planning = false
	local fit = T.db.fit
	for _, part in pairs(parts) do
		if not HUD.HasSize(part.box) then
			-- (No size of your own kept: the look's rows.)
			part.asked = nil
			if part.harm then fit.harmAcross, fit.harms = nil, nil else fit.across, fit.lines = nil, nil end
		elseif part.asked then
			Keep(part, part.asked[1], part.asked[2])
		end
	end
end

-- A window's size as its handles gave it, in whole pieces: how many a line and how many lines (T.db.fit). As the
-- look has them, nothing is kept. Under the buffs, the debuffs are as wide as they are. True where it changed.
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

-- What a window's handles ask of it. In your hand nothing is laid out: the rows take the size as you let go.
Flowed = function(part)
	return function(_, width, height)
		part.asked = part.asked or {}
		part.asked[1], part.asked[2] = width, height
		if planning or (HUD.Sizing and HUD.Sizing()) then return end
		if Keep(part, width, height) then S.Apply() end
	end
end

-- A row's side put back by a step taken back.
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
		-- (Its own setting: your buffs here, or in the game's row. The window stays under the debuffs either way.)
		switch = {
			get = function() return T.db.shelf == true end,
			set = function(on) Shy.Settings.Change("Buffs", "look", on and Look() or "off") end,
		},
		width = wide + Room(), height = lines * L.row * Scale(),
		point = { "TOPRIGHT", "TOPRIGHT", -260, -6 },
		dock = { to = MapBox, side = "LEFT", label = "Beside the map" },
		-- (Up with the debuffs alone too: they hang from it, and what you'd ask for stands in it.)
		shown = function() return (T.db.shelf or T.db.debuffs) and true or false end,
		-- (No buff on you: it waits for its group, and shows its example then.)
		empty = function() return Empty(parts.buffs) end,
		host = true,   -- the debuffs dock under it
		seat = false,  -- and nothing else docks to it
		-- (Arranging the screen: the debuffs hang under the whole of the buffs' window, clear of it, and a row with
		-- nothing in it shows its example. It stands so whenever the window is up to arrange.)
		sample = function()
			hung = nil
			Hang()
		end,
		grip = { flow = Flowed(parts.buffs), min = LEAST.buffs },
		shows = { secure = true },   -- (your buffs are the game's own frames, and what you click to cast stands by them)
	})
	parts.buffs.box = box
	MakeRow(parts.buffs)
	parts.buffs.side = (Alone(parts.buffs) and SIDES[T.db.buffsSide or ""] and T.db.buffsSide) or SideOf(parts.buffs)
	-- The bar the debuffs hang from: as wide as the buffs' window, it fills down from its top as far as their rows reach.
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
	-- The gap under the rows. The game keeps their height from us, so this bar works it out: told that height, it
	-- fills by a hair under an empty row (a unit tall) and wholly under any row there is.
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
	-- The debuffs dock under it anywhere from its top to its foot: they hang under its rows wherever those end.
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
		-- (With none on you, its example stands whenever the window is up to arrange.)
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
	-- Which way each row runs is kept here, not with its place: a step taken back in layout mode puts it back too.
	if HUD.Undo then
		HUD.Undo.Keeper({ id = "shybuffs-shelf", title = "Buffs",
			take = function() return T.db.buffsSide end,
			put = function(kept) Sided(parts.buffs, "buffsSide", kept) end })
		HUD.Undo.Keeper({ id = "shybuffs-debuffs", title = "Debuffs",
			take = function() return T.db.debuffsSide end,
			put = function(kept) Sided(parts.harm, "debuffsSide", kept) end })
	end
	-- (Placed before they docked: they stay where you put them.)
	local spot = HUD.Spot(hbox)
	if spot and HUD.Docked(hbox) then HUD.SetSpot(hbox, spot) end
	MakeRow(parts.harm)
	parts.harm.lay:SetSize(wide, 1)
	parts.harm.veil:SetSize(wide + 2 * PULL.edge, PULL.spill)
	parts.harm.side = (Free() and SIDES[T.db.debuffsSide or ""] and T.db.debuffsSide) or SideOf(parts.harm)
	Lay(parts.harm)
	if Shy.AfterLoading then Shy.AfterLoading(ExamplesAhead) end
	-- What changes the buffs' rows: their auras, a fight's start and end, a weapon's coating, a new place.
	local events = CreateFrame("Frame")
	events:RegisterUnitEvent("UNIT_AURA", "player")
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED",
		"PLAYER_ENTERING_WORLD" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", Stir)
	-- A new screen size: a row you placed may stand on the other half now.
	local screen = CreateFrame("Frame")
	screen:RegisterEvent("UI_SCALE_CHANGED")
	screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
	screen:SetScript("OnEvent", Turn)
	-- Taken from under the buffs, the debuffs stand on their own from where you took hold of them: by the handle, it
	-- stays in your hand; by their mover (layout mode), the row does. Empty, their row shows as you hold it.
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
		-- (Where nothing can be read, it comes away from where it stood docked.)
		if x then
			hbox:ClearAllPoints()
			hbox:SetPoint(way.near, UIParent, "BOTTOMLEFT", x / s, y / s)
		end
		Hang()
	end)
	-- A window let go of, or the map: each row's side looked at again once what docks to it is placed; the debuffs hang
	-- by where they stand now. Let go of on their own, their empty row stays a moment where you can see it.
	Shy:On("SHY_HUD_MOVED", function(moved)
		if moved == hbox then
			if Loose() then
				parts.harm.lingers = GetTime() + GHOST.linger
				C_Timer.After(GHOST.linger, Haunt)
			end
			Hang()
		end
		-- (A handle let go of: the rows take the size it was given.)
		local sized = moved == box and parts.buffs or moved == hbox and parts.harm or nil
		if sized and sized.asked and Keep(sized, sized.asked[1], sized.asked[2]) then S.Apply() end
		Turn()
		C_Timer.After(0, Turn)
	end)
	Shy:On("SHY_MINIMAP_PLACED", Turn)
	-- Carried along by the map in your hand: each row's side and room as it goes, not once it's let go of.
	Shy:On("SHY_HUD_CARRIED", function(carried)
		if carried == box then Turn() end
	end)
	-- In your hand, a row turns the moment it crosses the screen's middle or meets what it would rest against.
	Shy:On("SHY_HUD_AGAINST", function(moved)
		if moved == box or moved == hbox then Turn() end
	end)
	Shy:On("SHY_HUD_DRAGGING", function(moved)
		local part = moved == box and parts.buffs or moved == hbox and parts.harm or nil
		if part and SideOf(part) ~= part.side then Turn() end
	end)
	-- A new look: the handles' steel in its colors, and the empty debuffs' line.
	Shy:On("SHY_THEME", function()
		for _, part in pairs(parts) do Ink(part.pull, true) end
		Examples(true)
		Shade(parts.harm.ghost, Way(parts.harm))
	end)
	-- A buff that never runs out was seen for the first time: the forever group takes it.
	Shy:On("SHY_BUFFS_KNOWN", function()
		ns.WhenFree("shelf-known", function()
			local _, kept = Filters()
			for _, pair in pairs(made) do K.Filters(pair.buffs, "forever", kept) end
		end)
	end)
	-- Your "Never show" list changed: both groups of buffs take it.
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
