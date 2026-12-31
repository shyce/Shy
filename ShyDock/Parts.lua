-- Works out where each piece goes in a layout, from the plans below. It moves no frame: Arrange.lua and Layout.lua
-- place the real ones with these functions, and Preview.lua draws P.List.
-- Rects are { left, bottom, right, top } in screen units: x from the screen's middle, y up from its bottom.
--
-- The plans passed around:
--   g      Console.Build's plan of the bars, chat and the damage meter; g.role is set in a layout by role
--   now    the inputs and measurements g was built from: screen, height, plates, rise, under, map, column, raid
--   c      the cooldown manager's plan (Layout.Cockpit; "cockpit" is our cooldown manager), or nil while it's off
--   piece  the threat meter's { id, width, height, scale, head, row, rows }, or nil while it's off
--
--   ns.Parts.List(g, now, c, s)  ->  { { l, b, r, t, kind, label, group, cells, color, share }, ... }
--     s            what else to include:
--                    deck     the quest guide docks under the minimap
--                    arrange  Arrange.lua is on: the guide can dock, and the menu and bags shrink to fit the column
--                    top      the pieces down from the top middle, as Shy.Top plans them
--                    stand    the armor stand's { id, width, height, scale, sample, passing }
--                    threat   the threat meter's piece
--                    farm     the farming session's { id, width, height, scale, passing }
--                    quests   the quest list's height, P.OBJECTIVES without it. It's drawn shorter if there's less room
--     kind        what the piece is; each kind is drawn one way
--     label        the piece's name; without one it's part of a labelled piece
--     group        true for an outline around smaller pieces
--     cells        how many cells are in the row, counted from the right end with `fromRight`
--     color        a unit frame's fill: "health", "bad", "mana"
--     accent       true for a cooldown manager part that uses the accent color
--     faint        true for a piece that only shows at times
--     piece        a "top" part's entry in Shy.Top's plan, or the threat meter's, farm's or armor stand's from `s`
--     unit         "pet" on your pet's frame
--     side         on a "pull" (a drawer's handle): which edge of the drawer it's on; the drawer opens away from it
--
-- Kinds: chat, meter, housing, button, rack, pull, tray, plate, small, party, raid, xp, deck, petbar, map, buffs, buff,
-- debuffs, debuff, column, guide, objectives, menu, bags, cockpit, cast, tracked, bars, extra, top, stand, threat, farm

local ADDON, ns = ...
local Console = ns.Console
local max, min = math.max, math.min

local P = { topKept = {} }   -- topKept: the list Shy.Top.Plan refills on each call
ns.Parts = P

-- Your buffs and debuffs, left of the minimap: icon size, row height with the time under it, room for the game's
-- collapse arrow, gap between icons.
P.AURA, P.CELL, P.FOLD, P.AURA_GAP = 30, 40, 15, 4
P.BUFFS, P.DEBUFFS = 7, 2   -- how many a plan makes room for

-- Adds a rect to `into` for each piece down from the top middle, shown or not.
local function TopRects(now, into)
	local top = Shy.Top and Shy.Top.Plan and Shy.Top.Plan(true, P.topKept)
	for _, piece in ipairs(top or P.topKept) do
		into[#into + 1] = { -piece.width / 2, now.height - piece.y - piece.height, piece.width / 2, now.height - piece.y }
	end
	return into
end

-- How the buffs wrap: a row ends where a piece at the top middle is in the way.
-- Returns icons per row, buff rows, and all rows with the debuffs' one.
local auraTop = {}
function P.AuraRows(now)
	local H, SEAM = now.height, Console.SEAM
	local right, top = now.screen / 2 - Console.CORNER - now.map.width - SEAM, H - Console.CORNER
	local step = P.AURA + P.AURA_GAP
	local across = P.BUFFS
	for _ = 1, 2 do   -- twice: extra rows reach lower and can meet another piece
		local rows = math.ceil(P.BUFFS / across)
		local foot = top - (rows + 1) * P.CELL
		local limit = -math.huge
		for i = #auraTop, 1, -1 do auraTop[i] = nil end
		for _, r in ipairs(TopRects(now, auraTop)) do
			if r[2] < top and r[4] > foot and r[1] < right then limit = max(limit, r[3] + SEAM) end
		end
		across = max(1, min(P.BUFFS, math.floor((right - P.FOLD - limit + P.AURA_GAP) / step)))
	end
	local rows = math.ceil(P.BUFFS / across)
	return across, rows, rows + 1
end
-- Used when nothing was measured: a small frame's width as a share of half the bars and its height as a share of a
-- player frame, and how far the cooldown manager's ends are inside the bars' ends.
P.GUESS = { smallWide = 0.5, smallTall = 0.75, vesselIn = 80 }
-- Party and raid cells. The healing grid has five because it includes you. cellMost is the tallest a cell is drawn.
P.PARTY = { cells = 4, grid = 5, raid = 10, raidAcross = 5, cellMost = 44 }
P.XP_FILL = 0.3          -- how full the drawn XP bar is
P.OBJECTIVES_DRAWN = 40  -- the quest list isn't drawn in less room than this
P.OBJECTIVES = 140       -- the quest list's height when drawn
P.DECK_LEAST = 200       -- the least height for the quest guide under the minimap (P.Tight)
-- The top left corner's inset (y down). The farming session goes here, with the keys guide under it.
P.TOP_LEFT = { x = 16, y = -16 }
P.MENU_CELLS, P.BAG_TILES, P.RAID_ROWS = 10, 5, 2   -- how many are drawn
-- The cooldown manager's parts: key in c.rects, label, kind, and whether it uses the accent color.
P.COCKPIT = {
	{ "box", "Cooldown manager", "cockpit", true }, { "cast", "Cast bar", "cast" }, { "buffs", "Tracked buffs", "tracked" },
	{ "barsWing", "Tracked bars", "bars" },
}

-- The width of ShyFrames' party row in a layout by role.
function P.PartyRow(now)
	local cell = now.units and now.units.squad
	local seats = P.Seats(now, false)
	return cell and (seats * cell[1] + (seats - 1) * Console.SEAM) or P.UNITS.row[1]
end

-- The small unit frames of a classic layout: pet and focus on the left, your target's target on the right.
-- They go beside your player and target frames, or on top of chat and the meter (or the side bars' racks) when those
-- are taller than the bars.
-- Returns { foot, top (both of the player and target frames), pet, focus, tot }.
-- The last result is cached and shared, so don't change it.
local platesKept = {}
function P.Plates(g, now)
	if platesKept.g == g and platesKept.now == now then return platesKept.p end
	local p = P.PlatesMade(g, now)
	platesKept.g, platesKept.now, platesKept.p = g, now, p
	return p
end
function P.PlatesMade(g, now)
	local SEAM = Console.SEAM
	local h = g.housing
	local foot, top = h.top + SEAM, h.top + now.plates
	local guess = (h.right - h.left) / 2 * P.GUESS.smallWide
	local beside = now.beside
	local small = { w = beside and beside.left or guess, right = beside and beside.right or guess, h = now.plates * P.GUESS.smallTall }
	local p = { foot = foot, top = top }
	-- The top edge they can sit on: chat and the meter's, or that of the racks beside the bars.
	local roof = (g.line == nil and g.wingTop) or (g.roofed and g.line)
		or (g.rack.kind == "flank" and (g.rack.left or g.rack.right) and g.rack.top) or nil
	-- A roof higher than the bars would overlap small frames placed beside the big ones, so they go on it.
	if roof and roof > h.top + Console.HAIR then
		-- They line up with the inner ends of chat and the meter (T:WingEdges uses the same ends), else with the racks
		-- past the gryphons (g.cap).
		roof = roof + SEAM
		local rack = g.rack
		local windows = g.roofed or (g.line == nil and rack.kind == "flank" and (rack.left or rack.right))
		local cap = g.line and g.cap or 0
		local l, r = h.left - cap - SEAM, h.right + cap + SEAM
		if windows then
			l = g.chat.art[3]
			r = g.meter and g.meter.art[1] or (not g.roofed and rack.rects[1] and rack.rects[1][3] + SEAM) or h.right + SEAM
		end
		p.pet = { l - small.w, roof, l, roof + small.h }
		p.focus = { l - small.w, roof + small.h + SEAM, l, roof + 2 * small.h + SEAM }
		p.tot = { r, roof, r + small.right, roof + small.h }
	else
		p.pet = { h.left - SEAM - small.w, foot, h.left - SEAM, foot + small.h }
		p.focus = { h.left - SEAM - small.w, foot + small.h + SEAM, h.left - SEAM, foot + 2 * small.h + SEAM }
		p.tot = { h.right + SEAM, foot, h.right + SEAM + small.right, foot + small.h }
	end
	return p
end

-- One rect around the small frames on a side in a classic layout, or nil with none there.
-- "left" is focus and pet, "right" is your target's target.
function P.Small(g, now, side)
	if (now.plates or 0) <= 0 then return nil end
	local p = P.Plates(g, now)
	if side == "right" then
		local r = p.tot
		return r[3] > r[1] and { r[1], r[2], r[3], r[4] } or nil
	end
	local f, e = p.focus, p.pet
	if f[3] <= f[1] then return nil end
	return { min(f[1], e[1]), min(f[2], e[2]), max(f[3], e[3]), max(f[4], e[4]) }
end

-- The armor stand's usual place: left of the minimap, level with its bottom. When it's too tall to fit there under
-- the buff rows, it goes below the map's bottom. w, h are in screen units.
-- Returns l, b, r, t in whole units.
function P.StandHome(now, w, h)
	local SEAM, CORNER = Console.SEAM, Console.CORNER
	local r = math.floor(now.screen / 2 - CORNER - now.map.width - SEAM)
	local foot = now.height - CORNER - now.map.height
	local ceiling = now.height - CORNER - select(3, P.AuraRows(now)) * P.CELL - SEAM
	local b = math.floor(foot + 0.5)
	if b + h > ceiling then b = math.floor(min(foot - SEAM, ceiling)) - h end
	return r - w, b, r, b + h
end

-- The armor stand's place in the layout `g`. On a crowded screen the threat meter or your target's frames can reach
-- its usual place. The stand moves out of their way, because it only shows at times. It tries above them first, then
-- under them (only in a layout by role), then left of them.
function P.Stand(now, w, h, g, piece, c)
	local l, b, r, t = P.StandHome(now, w, h)
	if not g then return l, b, r, t end
	local SEAM = Console.SEAM
	local beside = {}
	if g.role then
		local plan = P.Role(g, now, c, piece)
		for _, key in ipairs({ "threat", "target", "targettarget" }) do
			if plan and plan[key] then beside[#beside + 1] = plan[key] end
		end
		-- Upright side bars at the screen's right edge.
		if g.stand == "right" or g.stand == "edges" then
			beside[#beside + 1] = g.rack.rects[1]
			beside[#beside + 1] = g.rack.rects[-1]
		end
	else
		beside[#beside + 1] = P.Small(g, now, "right")
		if piece then
			local tl, tb, tr, tt = P.Threat(g, now, piece, { w, h })
			beside[#beside + 1] = { tl, tb, tr, tt }
		end
	end
	local function Hit(l2, b2, r2, t2)
		for _, o in ipairs(beside) do
			if o[1] < r2 and o[3] > l2 and o[2] < t2 and o[4] > b2 then return o end
		end
	end
	if not Hit(l, b, r, t) then return l, b, r, t end
	-- Up, as long as it stays under the debuffs.
	local ceiling = now.height - Console.CORNER - select(3, P.AuraRows(now)) * P.CELL - SEAM
	local ub = b
	for _ = 1, #beside do
		local o = Hit(l, ub, r, ub + h)
		if not o then break end
		ub = math.ceil(o[4] + SEAM)
	end
	if ub + h <= ceiling and not Hit(l, ub, r, ub + h) then return l, ub, r, ub + h end
	-- Under them, if that's clear of the bars, the meter and a low map.
	if g.role then
		local db = b
		for _ = 1, #beside do
			local o = Hit(l, db, r, db + h)
			if not o then break end
			db = math.floor(o[2] - SEAM) - h
		end
		for _, side in ipairs({ 1, -1 }) do beside[#beside + 1] = g.rack and g.rack.rects and g.rack.rects[side] end
		beside[#beside + 1] = g.meter and g.meter.art
		beside[#beside + 1] = g.low
		local house = g.housing
		beside[#beside + 1] = { house.left, house.bottom, house.right, house.top }
		if db > SEAM and not Hit(l, db, r, db + h) then return l, db, r, db + h end
	end
	-- Left. Twice, as moving off one can put it on another.
	for _ = 1, 2 do
		local o = Hit(l, b, r, t)
		if o then r = math.floor(o[1] - SEAM); l = r - w end
	end
	return l, b, r, t
end

-- The armor stand's { w, h } in screen units, or nil while it's off.
function P.StandSize()
	local skin = Shy.addons.Skin
	local piece = skin and skin.StandPiece and skin:StandPiece()
	if not piece then return nil end
	return { piece.width, piece.height }
end

-- How far down the column under the minimap may reach: above the meter, and above the small unit frames when they
-- sit on it.
function P.ColumnFloor(g, now)
	if g.line then
		local floor = g.line + 2 * Console.SEAM + ((g.roofed and now.plates > 0) and now.plates or 0)
		-- A low map, with the meter on top of it (g.corner).
		if g.low and g.role.map == "low" then floor = max(floor, (g.corner or g.low)[4] + 2 * Console.SEAM) end
		-- A side bar along the meter's top. Without a meter the bar still stands there, but g.corner can be nil.
		if g.stand == "roofs" then
			local top = g.rack and g.rack.by == "roofs" and g.rack.rects[1] or g.corner
			if top then floor = max(floor, top[4] + 2 * Console.SEAM) end
		end
		return floor
	end
	return g.wingTop + 2 * Console.SEAM + (now.plates > 0 and now.plates or 0)
end

-- Where the stack of pieces over chat starts (Arrange.lua): above chat, and above the small unit frames when they
-- sit on it.
function P.StackFloor(g, now)
	local SEAM = Console.SEAM
	-- g.leftTop is the meter's top where the meter sits on chat.
	if g.line then return (g.leftTop or g.line) + SEAM + ((g.roofed and g.plates > 0 and now.plates > 0) and now.plates or 0) end
	return g.wingTop + SEAM + (now.plates > 0 and now.plates or 0)
end

-- The layouts by role: the unit frames, party, raid, threat meter, tracked bars, and the pings and markers. The
-- numbers for each role are in Console.ROLE.
--
--   P.Role(g, now, c, piece, strip)  ->  nil in a classic layout, else:
--     player, target, targettarget, focus, pet    rects
--     frames       where those went: nil (either side of your character), "low", "corner", "roofs" or "ends"
--     housed       how far your frame's bars are above its bottom
--     group        rect for the raid, and for the game's party frames
--     partyAt      rect for ShyFrames' party
--     party, raid  "row" or "column"; an Enum.RaidGroupDisplayType key
--     partyLow     true when the party is a row under your character; partyColumn is then the rect for a column
--     onRoof       the group's rect before it was widened for a raid
--     threat, rows           the threat meter's rect and how many rows it has
--     bars, barsRows, barsGrow   the tracked bars' rect, its rows, and "down" or "up" (P.BarsHome)
--     strip, stripGrow       the pings and markers (P.StripHome)
--
--     c      nil counts the cooldown manager as P.VESSEL tall
--     strip  the pings and markers' { w, h } (P.StripSize), or nil to leave them out
-- The result is cached and shared, so don't change it.

-- Unit frame sizes { w, h } when now.units has none. Only the column's height is used.
P.UNITS = { player = { 178, 60 }, target = { 175, 56 }, targettarget = { 105, 39 }, focus = { 131, 42 }, pet = { 105, 39 },
	column = { 165, 245 }, row = { 600, 70 } }

-- The threat meter's piece, or nil while ShyThreat is off. For a layout you don't use yet, pass the bar height and
-- spacing its damage meter will have.
function P.ThreatPiece(tall, gap)
	local threat = Shy.addons.Threat
	return threat and threat.Piece and threat:Piece(tall, gap) or nil
end

-- One cell of the healing grid { w, h }, or nil when the party isn't shown as the grid in this layout.
function P.GridCell(now)
	local frames = Shy.addons.Frames
	local cell = now.units and now.units.cell
	if now.raiding or not (cell and frames and frames.GridIn) then return nil end
	return frames:GridIn(Console.Plays(now.style) == "healer" and "healer" or nil) and cell or nil
end

-- How many cells ShyFrames' party has.
function P.Seats(now, grid)
	local units = now.units
	if units and units.seats then return units.seats end
	return grid and P.PARTY.grid or P.PARTY.cells
end

-- The width of the healing grid as one row.
function P.GridRow(now, cell)
	local seats = P.Seats(now, true)
	return seats * cell[1] + (seats - 1) * Console.SEAM
end

-- The rect for the party as one centered row with its bottom at `foot`. `cell` is the healing grid's, or nil.
function P.RowRoom(now, wide, foot, cell)
	local tall = cell and cell[2] or ((now.units and now.units.row) or P.UNITS.row)[2]
	return { -wide / 2, foot, wide / 2, foot + tall, shape = "row" }
end
-- The height of that row.
function P.RowTall(now)
	local cell = P.GridCell(now)
	return cell and cell[2] or ((now.units and now.units.row) or P.UNITS.row)[2]
end

-- Adds to `room` (a rect with a `shape`) the shapes allowed there and its anchor, room.home: { point, "BOTTOM", x, y }.
-- The anchored corner stays where it is when the party's size changes. It's the one nearest your frames, except for a
-- column at the screen's edge.
P.PARTY_SHAPES = { row = { "row" }, column = { "column" } }
function P.PartyHome(room, now)
	room.shapes = P.PARTY_SHAPES[room.shape] or P.PARTY_SHAPES.column
	local edge = -now.screen / 2 + Console.CORNER + Console.RAID_TAB + Console.SEAM
	if room.shape == "row" then
		room.home = { "BOTTOM", "BOTTOM", (room[1] + room[3]) / 2, room[2] }
	elseif room[1] <= edge + Console.HAIR or room[1] + room[3] >= 0 then
		room.home = { "TOPLEFT", "BOTTOM", room[1], room[4] }
	else
		room.home = { "TOPRIGHT", "BOTTOM", room[3], room[4] }
	end
	return room
end

-- ShyFrames' party in a classic layout: a column at the screen's left edge, halfway up. The healing grid is a row over
-- the cooldown manager instead, unless it would cover your character or `upright` asks for the column.
-- c is the plan with the rows that only show in combat. Returns { l, b, r, t, shape }.
function P.ClassicParty(g, now, c, upright)
	local SEAM = Console.SEAM
	local cell = not upright and P.GridCell(now)
	if cell then
		local foot = g.housing.top + now.rise
		local box = c and c.rects and c.rects.box
		if box then foot = max(foot, max(box[4], c.above or box[4]) + SEAM) end
		local row = P.RowRoom(now, P.GridRow(now, cell), foot, cell)
		if Console.ClearOfCharacter(row, now.screen, now.height) then return row end
	end
	-- Low enough to leave a raid of 40 its room above. Clearing chat comes first: the raid's cells can shrink.
	local l = -now.screen / 2 + Console.CORNER + Console.RAID_TAB + SEAM
	local tall = ((now.units and now.units.column) or P.UNITS.column)[2]
	local raid = now.raid and now.raid.h or Console.RAID_H.compact
	local b = min(now.height / 2 - tall / 2, now.height - Console.CORNER - P.RAID_DOWN * raid - SEAM - tall)
	local chat = g.chat and g.chat.art
	if chat and chat[1] < l + P.COLUMN_WIDE and chat[3] > l then b = max(b, (g.leftTop or chat[4]) + SEAM) end
	-- On a narrow screen pet and focus can be in the way: the column gets narrower, or goes above them.
	local wide = P.COLUMN_WIDE
	local small = P.Small(g, now, "left")
	if small and small[1] < l + wide and small[3] > l and small[2] < b + tall then
		if small[1] - SEAM - l >= P.COLUMN_LEAST then wide = small[1] - SEAM - l else b = max(b, small[4] + SEAM) end
	end
	return { l, b, l + wide, b + tall, shape = "column" }
end
P.RAID_DOWN = 8    -- groups in a raid of 40, one under the other
P.RAID_TALL = 240  -- the least height for a raid of 40; its cells shrink to fit

-- The size { w, h } of ShyTip's pings and markers in screen units, or nil while they're off.
P.STRIP_ID = "shytip-strip"
function P.StripSize()
	local tip = Shy.addons.Tip
	if not (tip and tip.db and tip.db.strip == true) then return nil end
	local box = Shy.HUD.Find(P.STRIP_ID)
	if not box then return nil end
	local s = box:GetScale()
	return { box:GetWidth() * s, box:GetHeight() * s }
end
P.UNIT_GAP = 8        -- between unit frames, and between them and most of what's around them
-- The gap between your frame and your pet's in the game's units, where the game's player frame is SPAN wide.
P.GAME = { SPAN = 189, PET_GAP = 1 }
P.SIDE_GAP = 18       -- between a unit frame and a piece beside it; both borders are drawn past the edges
P.VESSEL = 70         -- the cooldown manager's height when there's no plan for it
P.GROUP_LEAST = 150   -- least height of a group above chat or the meter
P.BAND_LEAST = 138    -- least height of a raid under your character: five rows of the smallest cells
P.ROOF_LEAST = 165    -- least width of a piece above chat or the meter: a party column's
P.GROUP_WIDE = 288    -- least width of a raid: five of the smallest cells side by side
P.COLUMN_WIDE = 165   -- most width of a party column
P.COLUMN_LEAST = 130  -- least width of a classic layout's party column beside pet and focus
local function Centred(x, y, w, h) return { x - w / 2, y - h / 2, x + w / 2, y + h / 2 } end

local function Role(g, now, c, piece, strip)
	local role = g.role
	if not role then return nil end
	local U, k = P.UNIT_GAP, g.k
	local units = now.units or P.UNITS
	local function Size(kind)
		local s = units[kind] or P.UNITS[kind]
		return s[1], s[2]
	end
	-- How much of a frame's height is the combo points or buff icons on top of it.
	local function Rise(kind)
		local s = units[kind]
		return s and s[4] or 0
	end
	local h = g.housing
	local floorTop = max(h.top, g.rack and g.rack.top or 0)
	-- The top without the rows that only show while you point at the bars.
	local shownTop = role.reveal and floorTop - (#(g.stacked or {}) - 1) * g.lane or floorTop
	-- The cooldown manager's top and half its width.
	local box = c and c.rects and c.rects.box
	local vesselTop = box and max(box[4], c.above or box[4]) or (max(h.top, g.x and g.low and g.low[4] or 0) + U + P.VESSEL)
	local vesselHalf = box and max(math.abs(box[1]), math.abs(box[3])) or (g.width / 2 - P.GUESS.vesselIn)
	-- With the party on top of it, the extra ability button goes beside it. Both sides count that width, so your frame
	-- and your target's stay symmetric.
	if box and c.partyRow then
		local extra = ns.Layout.Over(c, nil, ns.Layout.TopFloor(now)).button
		vesselHalf = max(vesselHalf, math.abs(extra[1]), math.abs(extra[3]))
	end
	local out = { party = role.group.party, raid = role.group.raid }
	-- How far your frame's bars are above its bottom (a round portrait reaches lower). The tracked bars line up there.
	out.housed = (units.player or P.UNITS.player)[3] or 0
	local pw, ph = Size("player")
	local tw, th = Size("target")
	local mode = role.frames
	local half = max(pw, tw) / 2
	-- x is how far each frame's middle is from the screen's. unitX = "rack" centers them over the racks, there or not.
	local x = role.unitX == "rack" and h.right + (g.cap or 0) + Console.SEAM + Console.RackWidth() / 2 or (role.unitX or 0) * k
	local edge = now.screen / 2 - Console.CORNER
	-- How far out your frames may reach beside the bars before they meet chat, the meter or a low map.
	local inner = edge
	if g.chat then inner = min(inner, -g.chat.art[3]) end
	if g.meter then inner = min(inner, g.meter.art[1]) end
	if g.low and role.map ~= "west" then inner = min(inner, g.low[1]) end
	inner = inner - Console.SEAM
	if role.unitX == "rack" then x = min(x, inner - half) end
	-- Half the width of the bars with their gryphons and racks. Side bars placed elsewhere (g.stand) don't count.
	local block = h.right + (g.cap or 0)
	if g.rack and g.rack.rects and not g.stand then
		for _, r in pairs(g.rack.rects) do block = max(block, math.abs(r[1]), math.abs(r[3])) end
	end
	-- "ends" puts your frames past that. Returns nil when chat or the meter leaves no room for it.
	local side
	local function Ends()
		side = block + Console.ENDS_GAP
		if side + max(pw, tw) > inner then return nil end
		return "ends"
	end
	if mode == "ends" then mode = Ends() end
	-- The furthest left a group may go: past the raid manager's tab.
	local column = -now.screen / 2 + Console.CORNER + Console.RAID_TAB + Console.SEAM
	-- low: the party is a row on top of the cooldown manager. If that would cover your character (a short screen),
	-- it's a column at the group's place instead.
	local low = role.group.low and not now.partyOurs and not now.raiding
	local wide
	local cell = low and P.GridCell(now)
	-- The width of a raid under your character, at most half the screen. Your frames go at its ends.
	local band = role.group.under and min(role.group.w * k, now.screen / 2) or nil
	local row
	if low then
		wide = cell and P.GridRow(now, cell) or P.PartyRow(now)
		row = P.RowRoom(now, wide, vesselTop + U, cell)
		if not Console.ClearOfCharacter(row, now.screen, now.height) then
			low, wide, cell, row = false, nil, nil, nil
			out.party = "column"
		end
	end
	-- Your frames go right beside the healing grid. The role's distance grows with the screen but the grid doesn't.
	if cell then
		wide = P.GridRow(now, cell)
		x = wide / 2 + P.SIDE_GAP + half
	end
	-- Clear of the cooldown manager, the party row and the raid.
	x = max(x, vesselHalf + U + half)
	if wide and not cell then x = max(x, wide / 2 + U + half) end
	if band then x = max(x, band / 2 + P.SIDE_GAP + half) end
	-- g.x: the map is in the middle with half the bars on each side. Each frame is centered over a half.
	if g.x then x = max(-g.x, vesselHalf + U + half) end
	-- "low" keeps your frames wholly above the bars. If the cooldown manager leaves no room for that, they go at the
	-- bars' ends.
	if mode == "low" and not g.x and x + half > block then
		x = block - half
		local least = max(vesselHalf, wide and wide / 2 or 0) + U + half
		if x < least then
			mode = Ends() or "low"
			if mode == "low" then x = least end
		end
	end
	-- With no unitY they start at the screen's bottom, and Short() below lifts them just over the bars.
	local y = role.unitY and now.height / 2 + role.unitY * k or 0
	local unit = pw / P.GAME.SPAN
	local sw, sh = Size("targettarget")
	local fw, fh = Size("focus")
	local ew, eh = Size("pet")
	local gap = P.GAME.PET_GAP * unit
	-- role.side = "hung" puts a side bar under your frame and one under your target's. The small frames go below those.
	local hung = g.stand == "hung" and g.rack.rects or nil
	-- The small frames under the big ones, as the game has your pet's: pet and focus level with your frame's right end,
	-- your target's target with your target's left end.
	local function Hang()
		local p, t = out.player, out.target
		local pb, tb = p[2] - gap, t[2] - gap
		if hung then pb, tb = hung[-1][2] - U, hung[1][2] - U end
		out.pet = { p[3] - ew, pb - eh, p[3], pb }
		out.targettarget = { t[1], tb - sh, t[1] + sw, tb }
		out.focus = { p[3] - fw, out.pet[2] - U - fh, p[3], out.pet[2] - U }
	end
	-- The small frames above the big ones, at the ends nearest the middle with `inner`, else at the outer ends.
	local function Over(inner)
		local p, t = out.player, out.target
		local pr, tl = inner and p[3] or p[1] + max(ew, fw), inner and t[1] or t[3] - sw
		out.pet = { pr - ew, p[4] + U, pr, p[4] + U + eh }
		out.focus = { pr - fw, out.pet[4] + U, pr, out.pet[4] + U + fh }
		out.targettarget = { tl, t[4] + U, tl + sw, t[4] + U + sh }
	end
	local chat = g.chat and g.chat.art
	-- The top of what's in the bottom left corner: chat, or the meter on top of it.
	local chatTop = chat and (g.leftTop or chat[4])
	-- What's in the bottom right corner (the topmost piece): the meter, a low map, or nil.
	local corner = g.corner
	-- The map when it's at the bottom of the screen.
	local floored = role.map ~= "west" and g.low or nil
	if hung then x = (hung[1][1] + hung[1][3]) / 2 end
	-- Places all five frames for `mode`, moved up by dy.
	local function Lay(dy)
		if mode == "ends" then
			-- Level with the bars' top, not counting combo points and buff icons. The small frames go above when there's
			-- no room below.
			local top = h.top - (floorTop - shownTop) - Console.LIP + dy
			-- Both start at the same height, because ShyFrames lines their bars up from there (Place.lua's Level).
			local foot = top - ph + Rise("player")
			out.player = { -side - pw, foot, -side, foot + ph }
			out.target = { side, foot, side + tw, foot + th }
			Hang()
			if min(out.focus[2], out.targettarget[2]) < Console.CORNER then Over(not low) end
		elseif mode == "low" then
			-- On top of the bars, either side of the cooldown manager.
			local foot = floorTop + U + dy
			out.player = { -x - pw / 2, foot, -x + pw / 2, foot + ph }
			out.target = { x - tw / 2, foot, x + tw / 2, foot + th }
			Over(not (role.group.under or low or g.x))   -- outer ends when the group or the map is in the middle
		elseif mode == "corner" then
			-- The screen's top left corner.
			local foot = now.height - Console.CORNER - max(ph, th)
			out.player = { column, foot, column + pw, foot + ph }
			out.target = { column + pw + U, foot, column + pw + U + tw, foot + th }
			Hang()
		elseif mode == "roofs" then
			-- You on top of chat, your target on top of what's in the other corner.
			local l = max(-edge, chat[3] - pw)
			out.player = { l, chatTop + U, l + pw, chatTop + U + ph }
			local tl = min(corner and corner[1] or -chat[3], edge - tw)
			local tb = (corner and corner[4] or chatTop) + U
			out.target = { tl, tb, tl + tw, tb + th }
			Over(true)
		else
			out.player = Centred(-x, y + dy, pw, ph)
			local p = out.player
			out.target = { x - tw / 2, p[2], x + tw / 2, p[2] + th }
			Hang()
		end
	end
	Lay(0)
	-- How far the frames have to move up to clear the bars, chat, the meter and a low map. The big frames count as well
	-- as the small ones below them, because they reach further out.
	local dy = 0
	local function Short()
		local lift = 0
		for _, r in ipairs(mode and { out.player, out.target } or { out.focus, out.targettarget, out.player, out.target }) do
			lift = max(lift, floorTop + U - r[2])
			for _, under in ipairs({ chat or false, g.meter and g.meter.art or false, floored or false }) do
				if under and under[1] < r[3] + U and under[3] > r[1] - U then lift = max(lift, under[4] + U - r[2]) end
			end
		end
		return lift
	end
	if (mode == nil or mode == "low") and not hung then
		dy = Short()
		if dy > 0 then Lay(dy) end
	end
	-- On a short, narrow screen your target can be under the minimap's column. Your frames then move down until the
	-- quest list has its planned height, but not into what Short() keeps clear.
	if mode == nil and role.unitY and now.map and not hung then
		local t = out.target
		local most = Console.QuestFoot(now) - 2 * Console.SEAM
		if t[3] > edge - Console.ColumnWide(now) - Console.SEAM and t[4] > most then
			dy = dy - (t[4] - most)
			Lay(dy)
			local back = Short()
			if back > 0 then Lay(dy + back) end
		end
	end

	out.frames = mode
	-- The lowest the tracked bars, pings and markers may go. With your frames at the bars' ends, that's level with them.
	local homeFloor = mode == "ends" and min(out.player[2], out.target[2]) - U or floorTop

	-- What the group keeps clear of on your side. `beside` is where the tracked bars go if they fit next to your
	-- frame; the group leaves that free when it can.
	local frames = { out.focus, out.player, out.pet }
	local beside = c and c.barsUp and c.m and P.BarsBeside(g, c, out) or nil

	-- The top edge of chat, or of what's in the bottom right corner (a mirror of chat when that's empty).
	-- Returns { left, right, top }.
	local function Roof(which)
		if which == "chat" then return { max(chat[1], column), chat[3], chatTop } end
		if corner then return { corner[1], corner[3], corner[4] } end
		return { -chat[3], -chat[1], chat[4] }
	end
	-- The group.
	local G = role.group
	if G.under then
		-- Under your character. On a short screen it gets shorter instead of covering them.
		local b, Z = vesselTop + U, Console.CHARACTER
		local top = min(b + G.h, now.height * (Z.foot + Z.band))
		out.group = { -band / 2, b, band / 2, max(top, b + P.BAND_LEAST) }
	elseif G.left then
		local cy = now.height / 2 + G.y * k
		out.group = { column, cy - G.h / 2, column + G.w, cy + G.h / 2 }
	elseif G.over then
		-- Under the minimap's column it leaves the quest list its least height.
		local roof = Roof(G.over)
		local b, tall = roof[3] + U, G.h
		if now.map and roof[2] > edge - now.map.width then
			tall = max(P.GROUP_LEAST, min(tall, Console.Column(now).foot - P.OBJECTIVES_LEAST - 3 * Console.SEAM - b))
		end
		out.group = { roof[1], b, roof[2], b + tall }
	elseif G.corner then
		local top = now.height - Console.CORNER
		if mode == "corner" then top = min(out.focus[2], out.targettarget[2]) - U end
		-- With the map in that corner: under it and what's docked to it, but above chat.
		local foot = top - G.h
		if role.map == "west" and g.low then
			top = min(top, g.low[2] - (now.mapStack or 0) - U)
			foot = min(max(top - G.h, (chatTop or 0) + U), top - P.GROUP_LEAST)
		end
		out.group = { column, foot, column + G.w, top }
	else
		out.group = Centred(max(G.x * k, column + G.w / 2), now.height / 2 + G.y * k, G.w, G.h)
	end
	-- Moves `rect` up until it's clear of the racks and the rects in `mine` and `more`.
	local function Lift(rect, mine, more)
		local beneath = {}
		for _, r in ipairs(more or {}) do beneath[#beneath + 1] = r end
		if g.rack and g.rack.rects then
			for _, side in ipairs({ -1, 1 }) do
				if g.rack.rects[side] then beneath[#beneath + 1] = g.rack.rects[side] end
			end
		end
		for _, r in ipairs(mine) do beneath[#beneath + 1] = r end
		-- Repeats, as clearing one can put it on another.
		for _ = 1, #beneath do
			local rose = false
			for _, r in ipairs(beneath) do
				if r[1] < rect[3] and r[3] > rect[1] and r[2] < rect[4] and r[4] + U > rect[2] then
					local rise = r[4] + U - rect[2]
					rect[2], rect[4] = rect[2] + rise, rect[4] + rise
					rose = true
				end
			end
			if not rose then break end
		end
	end
	local function Hits(r, g2) return r[1] < g2[3] + U and r[3] > g2[1] - U and r[2] < g2[4] and r[4] > g2[2] end
	-- For a piece on top of chat or the meter that meets your unit frames there (a narrow screen): makes it narrower
	-- from the inner end, or moves it above them if it would get too narrow.
	local function OnRoof(rect, which)
		local l, r = rect[1], rect[3]
		for _, key in ipairs({ "player", "target", "pet", "focus", "targettarget" }) do
			local f = out[key]
			if Hits(f, rect) then
				if which == "chat" then r = min(r, f[1] - U) else l = max(l, f[3] + U) end
			end
		end
		if r - l >= P.ROOF_LEAST then
			rect[1], rect[3] = l, r
		else
			Lift(rect, { out.player, out.target, out.pet, out.focus, out.targettarget })
		end
	end
	if G.over then
		OnRoof(out.group, G.over)
		-- Too narrow for a raid: the group's rect gets GROUP_WIDE from the outer end and moves above what it then meets.
		-- The party keeps the narrow rect, and later pieces keep clear of both.
		local at = out.group
		if at[3] - at[1] < P.GROUP_WIDE then
			out.onRoof = { at[1], at[2], at[3], at[4] }
			out.partyAt = out.onRoof
			local roof, tall = Roof(G.over), at[4] - at[2]
			if G.over == "chat" then
				at[1], at[3] = roof[1], roof[1] + P.GROUP_WIDE
			else
				at[1], at[3] = roof[2] - P.GROUP_WIDE, roof[2]
			end
			at[2], at[4] = roof[3] + U, roof[3] + U + tall
			local box = c and c.rects and c.rects.box
			Lift(at, { out.player, out.target, out.pet, out.focus, out.targettarget },
				{ { h.left, h.bottom, h.right, h.top }, box and { box[1], box[2], box[3], vesselTop } or nil })
			at[4] = min(at[4], now.height - Console.CORNER)
		end
	elseif not (G.under or G.corner) then
		-- Beside your frames it moves out to clear them, as far as `column`, and up if that isn't enough.
		local g2 = out.group
		for _, r in ipairs(frames) do
			if Hits(r, g2) then
				local shift = (g2[3] + U) - r[1]
				if g2[1] - shift < column then shift = g2[1] - column end
				g2[1], g2[3] = g2[1] - shift, g2[3] - shift
			end
		end
		-- Past the tracked bars' place too if there's room. If not, the bars go elsewhere.
		if beside and Hits(beside, g2) then
			local shift = (g2[3] + U) - beside[1]
			if g2[1] - shift >= column then g2[1], g2[3] = g2[1] - shift, g2[3] - shift end
		end
		Lift(g2, frames, { g.chat and g.chat.art, g.leftTop and g.meter.art or nil })
		g2[4] = min(g2[4], now.height - Console.CORNER)
	end

	-- The tracked bars, with room for all of them, active or not (c.barsUp). Needs out.threat, so it runs at the end.
	local function Bars()
		if not (c and c.barsUp and c.m) then return end
		out.bars, out.barsRows, out.barsGrow = P.BarsHome(g, now, c, out, homeFloor, vesselTop)
	end

	-- ShyFrames' party. The game's party frames and raids use out.group instead.

	-- A party column inside the raid's rect `at`, from its top. A column as wide as a raid would have cells twice the
	-- width of your own frame. It takes the side at the screen's edge if `at` is there, else the side nearest your
	-- frames, and the other side when that one is taken.
	local function Strip(at)
		local edged = G.over or G.corner or G.left
		at = { at[1], at[4] - select(2, Size("column")), at[3], at[4] }
		local byRight = (edged and G.over and G.over ~= "chat") or (not edged and at[1] + at[3] < 0)
		local l = byRight and at[3] - P.COLUMN_WIDE or at[1]
		local strip = { l, at[2], l + P.COLUMN_WIDE, at[4] }
		for _, key in ipairs({ "player", "target", "pet", "focus", "targettarget", "bars" }) do
			if out[key] and Hits(out[key], strip) then
				l = byRight and at[1] or at[3] - P.COLUMN_WIDE
				return { l, at[2], l + P.COLUMN_WIDE, at[4] }
			end
		end
		return strip
	end
	-- A column G.near wide just outside your frames, level with the top of the highest. It keeps the party close to you
	-- on a wide screen.
	local function Near()
		local mine = { out.focus, out.player, out.pet, out.bars }
		local outer, top = math.huge, -math.huge
		for _, r in pairs(mine) do outer, top = min(outer, r[1]), max(top, r[4]) end
		local l = max(column, outer - P.SIDE_GAP - G.near)
		local _, tall = Size("column")
		local at = { l, top - tall, l + G.near, top }
		Lift(at, mine, { g.chat and g.chat.art, g.leftTop and g.meter.art or nil })
		at[4] = min(at[4], now.height - Console.CORNER)
		return at
	end
	local function Party()
		out.partyAt = out.onRoof or out.group
		if row then
			out.partyAt, out.partyLow = row, true
			-- Where the party goes if you pick a column or a grid instead of the row.
			if not now.partyOurs then
				out.partyColumn = (G.under and G.near) and Near() or Strip(out.onRoof or out.group)
			end
		elseif G.over and out.party == "row" and not now.partyOurs then
			-- One row on top of chat or the meter, or a column if the row is too wide for it.
			local at = out.partyAt
			local cell = P.GridCell(now)
			local wide = cell and P.GridRow(now, cell) or P.PartyRow(now)
			if wide <= at[3] - at[1] + Console.HAIR then
				out.partyAt = { at[1], at[2], at[3], at[2] + P.RowTall(now) }
			else
				out.party = "column"
			end
		elseif G.near and not now.partyOurs then
			out.partyAt = Near()
		end
		local at = out.partyAt
		if out.party == "column" and not now.partyOurs and at[3] - at[1] > P.COLUMN_WIDE + 0.5 then out.partyAt = Strip(at) end
	end

	-- The threat meter: the first place below with room for THREAT_LEAST rows, up to as many as the role asks for.
	if piece then
		local T = role.threat
		local want = min(T.rows, piece.rows or T.rows)
		local under = { { h.left, h.bottom, h.right, h.top }, g.chat and g.chat.art, g.meter and g.meter.art, out.group,
			out.partyAt, g.low }
		for _, side in ipairs({ -1, 1 }) do
			if g.rack and g.rack.rects and g.rack.rects[side] then under[#under + 1] = g.rack.rects[side] end
		end
		-- How many rows fit below `top` with the left side at `l`. None if something there reaches past `top`.
		local function Rows(l, top)
			local floorAt = 0
			for _, r in pairs(under) do
				if r and r[1] < l + T.w + U and r[3] > l - U and r[2] < top then floorAt = max(floorAt, min(r[4], top) + U) end
			end
			return min(want, math.floor((top - floorAt - piece.head) / piece.row))
		end
		local edge = edge
		if now.map then edge = min(edge, edge - Console.ColumnWide(now) - Console.SEAM) end
		local least = piece.head + P.THREAT_LEAST * piece.row
		-- Moves the meter left until it's clear of the minimap column, then down below any unit frame it now meets.
		local function OnScreen(l, top)
			l = min(l, edge - T.w)
			for _, key in ipairs({ "targettarget", "target", "focus", "player", "pet" }) do
				local r = out[key]
				if r[1] < l + T.w + U and r[3] > l - U and r[2] - U < top and r[4] > top - least then top = r[2] - U end
			end
			return l, top
		end
		-- Tried in this order: on top of chat or the damage meter, or under a unit frame, as the role says; beside your
		-- target; under your target. Above your target if none of them has room.
		local tries = {}
		if T.over == "chat" or T.over == "meter" then
			-- As wide as what's under it. It has fewer rows when the minimap column above needs the room.
			local roof = Roof(T.over)
			local b, rows = roof[3] + U, min(want, T.over == "meter" and g.threatRows or want)
			if now.map and now.column and roof[2] > edge then
				local function Fit(tall)
					return math.floor((Console.QuestFoot(now, tall) - 2 * Console.SEAM - b - piece.head) / piece.row + Console.EPS)
				end
				rows = min(rows, Fit())
				-- On the damage meter, the quest list gives up height for the least rows, down to QUESTS_LEAST.
				if rows < P.THREAT_LEAST and T.over == "meter" then rows = min(P.THREAT_LEAST, Fit(Console.QUESTS_LEAST)) end
			end
			if rows >= P.THREAT_LEAST then
				out.rows = rows
				out.threat = { roof[1], b, roof[2], b + piece.head + rows * piece.row }
				OnRoof(out.threat, T.over)
			end
		elseif T.under then
			local over = out[T.under]
			tries[#tries + 1] = { OnScreen(over[1], over[2] - U) }
		end
		if not out.threat then
			local side = max(out.target[3], out.targettarget[3]) + P.SIDE_GAP
			if side + T.w <= edge then tries[#tries + 1] = { side, out.target[4] } end
			tries[#tries + 1] = { OnScreen(out.target[3] - T.w, out.target[2] - U) }
		end
		for _, at in ipairs(tries) do
			local rows = Rows(at[1], at[2])
			if rows >= P.THREAT_LEAST then
				out.rows = rows
				out.threat = { at[1], at[2] - (piece.head + rows * piece.row), at[1] + T.w, at[2] }
				break
			end
		end
		-- Above your target.
		if not out.threat then
			local tops = TopRects(now, {})
			-- The free height with its left side at `l`: from above the unit frames, the damage meter and the party row
			-- to below the pieces at the top middle. Returns bottom, top.
			local function Span(l)
				local b = out.target[4]
				for _, key in ipairs({ "targettarget", "target", "focus", "player" }) do
					local r = out[key]
					if r[1] < l + T.w + U and r[3] > l - U then b = max(b, r[4]) end
				end
				local art = g.meter and g.meter.art
				if art and art[1] < l + T.w + U and art[3] > l - U then b = max(b, art[4]) end
				if row and row[1] < l + T.w + U and row[3] > l - U then b = max(b, row[4]) end
				b = b + U
				local roof = now.height - Console.CORNER
				for _, r in ipairs(tops) do
					if r[1] < l + T.w + U and r[3] > l - U and r[2] > b then roof = min(roof, r[2] - Console.SEAM) end
				end
				return b, roof
			end
			local l = min(out.target[1], edge - T.w)
			-- If the party row is over that end, line up with your target's outer end to clear the row.
			if row and row[3] > l - U and row[3] + U <= out.target[3] - T.w then l = min(out.target[3], edge) - T.w end
			local b, roof = Span(l)
			-- Too little height under the pieces at the top middle: try just right of each.
			if roof - b < least then
				for _, r in ipairs(tops) do
					local aside = r[3] + U
					if aside > l and aside + T.w <= edge then
						local b2, roof2 = Span(aside)
						if roof2 - b2 >= least then l, b, roof = aside, b2, roof2 break end
					end
				end
			end
			-- Under the armor stand: leave it room between the meter and the debuffs (P.Stand moves it up).
			local stand = now.map and P.StandSize()
			if stand then
				local sl, _, sr = P.StandHome(now, stand[1], stand[2])
				if sl < l + T.w + U and sr > l - U then
					local ceiling = now.height - Console.CORNER - select(3, P.AuraRows(now)) * P.CELL - Console.SEAM
					roof = min(roof, ceiling - stand[2] - Console.SEAM)
				end
			end
			out.rows = max(P.THREAT_LEAST, min(want, math.floor((roof - b - piece.head) / piece.row)))
			out.threat = { l, b, l + T.w, b + piece.head + out.rows * piece.row }
		end
	end

	-- The order matters, as the later one keeps clear of the earlier. A row that turned into a column goes before the
	-- tracked bars; any other party goes after them.
	if G.low and out.party == "column" then
		Party()
		Bars()
	else
		out.partyAt = out.partyAt or row   -- set early so the tracked bars keep clear of the row
		Bars()
		Party()
	end
	if strip then out.strip, out.stripGrow = P.StripHome(g, now, c, out, strip, homeFloor, vesselTop) end
	return out
end

-- Caches the last MOST results of Role, as arranging the screen calls it many times. g, now and c are compared as
-- tables, so it only works while Layout.lua caches them too (KeptAt gives their generation, or nil when it doesn't).
-- The threat meter and the strip come in new tables each call, so their numbers are compared.
local Roles = { MOST = 4, at = 0, KEYS = { "width", "height", "scale", "head", "row", "rows" } }
function Roles.Same(e, g, now, c, piece, strip, gen)
	if e.g ~= g or e.now ~= now or e.c ~= c or e.gen ~= gen or (e.piece ~= nil) ~= (piece ~= nil)
		or (e.strip ~= nil) ~= (strip ~= nil) then return false end
	if piece then
		for i, key in ipairs(Roles.KEYS) do
			if e.piece[i] ~= piece[key] then return false end
		end
	end
	return not strip or (e.strip[1] == strip[1] and e.strip[2] == strip[2])
end
function Roles.Clear()
	for i = 1, Roles.MOST do Roles[i] = nil end
end
if Shy.Memory then Shy.Memory.Cache("ShyDock: plans by role", Roles.Clear, function() return #Roles end) end

function P.Role(g, now, c, piece, strip)
	if not g.role then return nil end
	local L = ns.Layout
	local gen = L and L.KeptAt and L.KeptAt(now)
	if not gen then return Role(g, now, c, piece, strip) end
	for i = 1, Roles.MOST do
		local e = Roles[i]
		if e and Roles.Same(e, g, now, c, piece, strip, gen) then return e.out end
	end
	local out = Role(g, now, c, piece, strip)
	local e = { g = g, now = now, c = c, gen = gen, out = out }
	if piece then
		e.piece = {}
		for i, key in ipairs(Roles.KEYS) do e.piece[i] = piece[key] end
	end
	if strip then e.strip = { strip[1], strip[2] } end
	Roles.at = Roles.at % Roles.MOST + 1
	Roles[Roles.at] = e
	return out
end

-- The cooldown manager's bottom without the cast or swing row. Pieces beside it use this so they don't move when that
-- row shows.
function P.PlateFoot(c) return c.restFoot or c.rects.box[2] end
-- Its rect with that row included.
local function PlateRoom(c)
	local box = c.rects.box
	return { box[1], min(box[2], c.low or box[2]), box[3], box[4] }
end

-- Everything the tracked bars, pings and markers keep clear of in a layout by role, plus the rects in `more`.
local function RoleClear(g, c, out, more)
	local h = g.housing
	local clear = { { h.left, h.bottom, h.right, h.top } }
	for _, r in ipairs({ out.player or false, out.pet or false, out.focus or false, out.target or false,
		out.targettarget or false, out.group or false, out.partyAt ~= out.group and out.partyAt or false,
		c and c.rects and c.rects.box and PlateRoom(c) or false, out.threat or false, g.chat and g.chat.art or false,
		g.meter and g.meter.art or false, g.low or false, g.rack and g.rack.rects and g.rack.rects[-1] or false,
		g.rack and g.rack.rects and g.rack.rects[1] or false, g.second and g.second.art or false,
		c and c.stancesOff and c.rects.stances or false }) do
		if r then clear[#clear + 1] = r end
	end
	for _, r in ipairs(more or {}) do clear[#clear + 1] = r end
	return clear
end

-- Finds a place for a piece `w` wide and Tall(n) high with n rows. Takes the first try with room for `want` rows, else
-- the one with the most. With no room anywhere it's the last try, overlapping what's there.
--   tries     { left, y, "up" } with y its bottom, or { left, y, "down" } with y its top
--   clear     rects to stay `gap` away from (P.UNIT_GAP when nil)
--   floorTop  it stays above this
-- Returns the rect, its rows, and "up" or "down".
local function Pick(now, w, Tall, want, tries, clear, floorTop, gap)
	local U = gap or P.UNIT_GAP
	local edge = now.screen / 2 - Console.CORNER
	local HAIR = 0.5   -- rounding: a place exactly one gap away counts as clear
	local function Clear(l, b, top)
		if l < -edge - HAIR or l + w > edge + HAIR or b < floorTop + U - HAIR or top > now.height - Console.CORNER + HAIR then
			return false
		end
		for _, r in ipairs(clear) do
			if r[1] < l + w + U - HAIR and r[3] > l - U + HAIR and r[2] < top + U - HAIR and r[4] > b - U + HAIR then
				return false
			end
		end
		return true
	end
	local function Rect(at, n)
		if at[3] == "up" then return { at[1], at[2], at[1] + w, at[2] + Tall(n) } end
		return { at[1], at[2] - Tall(n), at[1] + w, at[2] }
	end
	local function Rows(at)
		for n = want, 1, -1 do
			local r = Rect(at, n)
			if Clear(r[1], r[2], r[4]) then return n end
		end
		return 0
	end
	local best, bestRows = nil, 0
	for _, at in ipairs(tries) do
		local rows = Rows(at)
		if rows == want then
			best, bestRows = at, rows
			break
		end
		if rows > bestRows then best, bestRows = at, rows end
	end
	if not best then best, bestRows = tries[#tries], want end
	return Rect(best, bestRows), bestRows, best[3]
end

-- The height of n tracked bars with their frame's padding.
local function BarsTall(c, n)
	local m = c.m
	return n * (m.barH + m.barGap) - m.barGap + 2 * Console.BarsPad(c, c.ppu or 1)
end

-- The tracked bars' first choice in a layout by role: outside your unit frames, level with your frame's bars.
function P.BarsBeside(g, c, out)
	local p = out.player
	local bw = min(g.role.threat.w, p[3] - p[1])
	local left = min(p[1], out.pet[1], out.focus[1])
	local l = left - P.SIDE_GAP - bw
	local foot = p[2] + (out.housed or 0)
	return { l, foot, l + bw, foot + BarsTall(c, max(1, c.barsUp)) }
end

-- The tracked bars' place in a layout by role. Returns what Pick does.
function P.BarsHome(g, now, c, out, floorTop, vesselTop)
	local U, m = P.UNIT_GAP, c.m
	local function Tall(n) return BarsTall(c, n) end
	local p, t = out.player, out.target
	local bw = min(g.role.threat.w, p[3] - p[1])
	local foot, high = math.huge, -math.huge
	for _, r in ipairs({ out.player, out.pet, out.focus }) do
		foot, high = min(foot, r[2]), max(high, r[4])
	end
	-- Beside, above and below your frames.
	local beside = P.BarsBeside(g, c, out)
	local tries = {
		{ beside[1], beside[2], "up" },
		{ p[1], high + U, "up" },
		{ p[1], foot - U, "down" },
	}
	-- Above your frames, moved in to clear the group.
	for _, G in ipairs({ out.group or false, out.partyAt ~= out.group and out.partyAt or false }) do
		if G and G[3] + U > p[1] and G[3] + U < p[3] + bw and G[1] < p[1] then
			tries[#tries + 1] = { G[3] + U, high + U, "up" }
		end
	end
	-- Above your target, at its outer end and then its inner one.
	tries[#tries + 1] = { t[3] - bw, max(t[4], out.targettarget[4]) + U, "up" }
	tries[#tries + 1] = { t[1], max(t[4], out.targettarget[4]) + U, "up" }
	-- On the inner side of your frames, above the party, then past your target.
	tries[#tries + 1] = { max(p[3], out.pet[3], out.focus[3]) + P.SIDE_GAP, beside[2], "up" }
	for _, G in ipairs({ out.partyAt or false, out.group ~= out.partyAt and out.group or false }) do
		if G and G[3] < p[3] then tries[#tries + 1] = { G[3] - bw, max(high, G[4]) + U, "up" } end
	end
	tries[#tries + 1] = { max(t[3], out.targettarget[3]) + P.SIDE_GAP, t[4], "down" }
	-- Above the cooldown manager and its extra ability button.
	local L = ns.Layout
	local extra = L.Over(c, nil, L.TopFloor(now)).button
	tries[#tries + 1] = { -bw / 2, max(vesselTop, extra[4]) + U, "up" }
	local more = TopRects(now, { extra })
	local stand = now.map and P.StandSize()
	if stand then more[#more + 1] = { P.StandHome(now, stand[1], stand[2]) } end
	return Pick(now, bw, Tall, max(1, c.barsUp), tries, RoleClear(g, c, out, more), floorTop)
end

-- Tries for the tracked bars around the cooldown manager: beside it, then above it from `over`, first on the side you
-- picked (c.barsSide) and then on the other. `first(tries, right)` can add more tries ahead of each side's.
local function RoundPlate(c, w, over, first)
	local SEAM, box = Console.SEAM, c.rects.box
	local tries = {}
	for _, side in ipairs({ c.barsSide == "right" and "right" or "left", c.barsSide == "right" and "left" or "right" }) do
		local right = side == "right"
		if first then first(tries, right) end
		tries[#tries + 1] = { right and box[3] + SEAM or box[1] - SEAM - w, P.PlateFoot(c), "up" }
		tries[#tries + 1] = { right and box[3] - w or box[1], over, "up" }
	end
	return tries
end

-- Returns the rects around the cooldown manager to keep clear of, and the lowest y for a piece above it. The pings and
-- markers are on the side the tracked bars don't use (Arrange.lua places them there).
local function OverPlate(c, now)
	local L, box, SEAM = ns.Layout, c.rects.box, Console.SEAM
	local extra = L.Over(c, nil, L.TopFloor(now)).button
	local around = TopRects(now, { PlateRoom(c), extra })
	local strip = P.StripSize()
	if strip then
		local l = c.barsSide == "right" and box[1] - SEAM - strip[1] or box[3] + SEAM
		local foot = P.PlateFoot(c)
		around[#around + 1] = { l, foot, l + strip[1], foot + strip[2] }
	end
	return around, max(box[4], c.above or box[4], extra[4]) + SEAM
end

-- The tracked bars' rect in a classic layout, with room for all of them (c.barsUp). They grow up.
-- For each side it tries above the small unit frames first, then around the cooldown manager (RoundPlate).
function P.ClassicBars(g, now, c)
	local SEAM, m, h = Console.SEAM, c.m, g.housing
	local w = m.barW + 2 * Console.BarsPad(c, c.ppu or 1)
	local piece = P.ThreatPiece()
	local threat = piece and { P.Threat(g, now, piece) }
	local clear, over = OverPlate(c, now)
	local function Add(r)
		if r and r[3] > r[1] and r[4] > r[2] then clear[#clear + 1] = r end
	end
	Add({ h.left, h.bottom, h.right, h.top })
	Add(g.chat and g.chat.art)
	Add(g.meter and g.meter.art)
	if g.rack and g.rack.rects then
		Add(g.rack.rects[-1])
		Add(g.rack.rects[1])
	end
	Add(threat)
	if (now.plates or 0) > 0 then
		local p = P.Plates(g, now)
		Add({ h.left, p.foot, h.right, p.top })
		Add(p.pet)
		Add(p.focus)
		Add(p.tot)
	end
	local party = not now.partyOurs and P.ClassicParty(g, now, c) or nil
	Add(party)
	local stand = P.StandSize()
	if stand then Add({ P.Stand(now, stand[1], stand[2], g, piece, c) }) end
	if now.map then
		local half = now.screen / 2
		local mapLeft = half - Console.CORNER - now.map.width
		Add({ mapLeft, P.ColumnClear(g, now, piece, P.ColumnFloor(g, now), mapLeft, half, c), half, now.height })
	end
	for _, r in ipairs(TopRects(now, {})) do Add(r) end
	-- Above the small frames on a side, and above the threat meter, chat or damage meter there.
	local function Small(tries, right)
		local small = P.Small(g, now, right and "right" or "left")
		if not small then return end
		local l = right and small[1] or small[3] - w
		local foot = small[4]
		for _, r in ipairs({ threat or false, right and g.meter and g.meter.art or (not right and g.chat and g.chat.art) or false }) do
			if r and r[1] < l + w and r[3] > l then foot = max(foot, r[4]) end
		end
		tries[#tries + 1] = { l, foot + SEAM, "up" }
		-- On a narrow screen they can be in the way beside the cooldown manager. There, go above them.
		local box = c.rects.box
		local bl = right and box[3] + SEAM or box[1] - SEAM - w
		if small[1] < bl + w + SEAM and small[3] > bl - SEAM and small[4] + SEAM > P.PlateFoot(c) then
			tries[#tries + 1] = { bl, small[4] + SEAM, "up" }
		end
	end
	local tries = RoundPlate(c, w, over, Small)
	-- Last: right of the party column, when that's above the left small frames.
	local small = party and party.shape == "column" and P.Small(g, now, "left")
	if small and party[1] < small[3] and party[3] > small[3] - w then
		local l, foot = party[3] + SEAM, small[4]
		for _, r in ipairs({ threat or false, g.chat and g.chat.art or false }) do
			if r and r[1] < l + w and r[3] > l then foot = max(foot, r[4]) end
		end
		tries[#tries + 1] = { l, foot + SEAM, "up" }
	end
	local function Tall(n) return BarsTall(c, n) end
	return (Pick(now, w, Tall, max(1, c.barsUp), tries, clear, max(h.top, g.rack and g.rack.top or 0), SEAM))
end

-- The tracked bars' rect when our cooldown manager is used on the game's layout: beside your unit frame, or around the
-- cooldown manager. It keeps clear of the game's bars, unit frames and chat (now.gameFrames).
function P.AloneBars(now, c)
	local m = c.m
	local w = m.barW + 2 * Console.BarsPad(c, c.ppu or 1)
	local clear, over = OverPlate(c, now)
	for _, r in ipairs(now.gameFrames or {}) do clear[#clear + 1] = r end
	local function Tall(n) return BarsTall(c, n) end
	local tries = RoundPlate(c, w, over)
	-- On a gamepad, above the cooldown manager is where your character is, so both sides are tried before that.
	if now.gamePad then tries[2], tries[3] = tries[3], tries[2] end
	-- First choice: beside your unit frame, toward the middle. On a gamepad the action bars are there, so toward the
	-- screen's edge.
	local p = now.gamePlayer
	if p then
		local left = (p[1] + p[3]) / 2 < 0
		local inner = left and p[3] + P.SIDE_GAP or p[1] - P.SIDE_GAP - w
		local outer = left and p[1] - P.SIDE_GAP - w or p[3] + P.SIDE_GAP
		table.insert(tries, 1, { now.gamePad and outer or inner, p[2], "up" })
		-- A 16:9 screen has no room there on a gamepad, so next is above your frame and its buffs.
		if now.gamePad then
			local mine = (now.units or P.UNITS).player
			local rise = mine and mine[4] or 0
			table.insert(tries, 2, { left and p[1] or p[3] - w, p[4] + rise + P.UNIT_GAP, "up" })
		end
	end
	-- Your unit frame is beside the gamepad's bars, not above them, so they count as a rect instead of a floor.
	local floorTop = now.gameBars or 0
	if now.gamePad then
		clear[#clear + 1] = now.gamePad
		floorTop = 0
	end
	return (Pick(now, w, Tall, max(1, c.barsUp), tries, clear, floorTop, Console.SEAM))
end

-- Where the pings and markers go in a layout by role: near your target, as that's what they act on.
-- `size` is their { w, h }. Returns the rect, and "up" or "down".
function P.StripHome(g, now, c, out, size, floorTop, vesselTop)
	local U, w, h = P.UNIT_GAP, size[1], size[2]
	local t, tt = out.target, out.targettarget
	-- The bottom that clears your target's frames, the threat meter and the tracked bars, with the left side at `l`.
	local function Over(l)
		local top = t[4]
		for _, r in ipairs({ t, tt, out.threat or false, out.bars or false }) do
			if r and r[1] < l + w + U and r[3] > l - U then top = max(top, r[4]) end
		end
		return top + U
	end
	-- Above your target (two ways), opposite your focus, past your target, under your target.
	local low = out.focus
	local tries = {
		{ t[3] - w, Over(t[3] - w), "up" },
		{ tt[3] - w, Over(tt[3] - w), "up" },
		{ -(low[1] + low[3]) / 2 - w / 2, low[4], "down" },
		{ max(t[3], tt[3]) + P.SIDE_GAP, t[4], "down" },
		{ t[3] - w, t[2] - U, "down" },
	}
	-- Past the tracked bars, when they're already beside your target.
	local bars = out.bars
	if bars and bars[1] >= t[3] then tries[#tries + 1] = { bars[3] + P.SIDE_GAP, t[4], "down" } end
	-- Above your own frames, then above the cooldown manager.
	local p, high = out.player, out.player[4]
	for _, r in ipairs({ out.pet, out.focus, bars or false }) do
		if r and r[1] < p[1] + w + U and r[3] > p[1] - U then high = max(high, r[4]) end
	end
	tries[#tries + 1] = { p[1], high + U, "up" }
	tries[#tries + 1] = { -w / 2, vesselTop + U, "up" }
	local rect, _, grow = Pick(now, w, function() return h end, 1, tries, RoleClear(g, c, out, { out.bars }), floorTop)
	return rect, grow
end

-- Where the damage meter would go in a classic layout while it's off: chat's mirror image, up to a meter's widest.
function P.MeterRoom(g, now)
	local chat = g.chat.art
	local most = now.limits and now.limits.meterWidth and now.limits.meterWidth[2]
	local w = min(chat[3] - chat[1], most or math.huge)
	return { -chat[1] - w, chat[2], -chat[1], chat[4] }
end

P.OBJECTIVES_LEAST = 120   -- the quest list's least height; same as Arrange.lua's TRACKER_MIN
P.THREAT_LEAST = 2         -- the fewest rows the threat meter has
-- The threat meter in a classic layout: on top of the damage meter and as wide. With the damage meter off it's at the
-- same height, or lower if the quest list needs the room.
-- It drops rows, down to THREAT_LEAST, to stay out of the minimap's column and below the armor stand. If that isn't
-- enough for the stand, the stand moves (P.Stand).
-- `stand` is the armor stand's { w, h }, or nil to look it up. Returns l, b, r, t, rows.
function P.Threat(g, now, piece, stand)
	stand = stand or P.StandSize()
	local SEAM, scale = Console.SEAM, piece.scale or 1
	local room = not g.meter and P.MeterRoom(g, now) or nil
	local art = g.meter and g.meter.art or room
	local r, w = art[3], art[3] - art[1]
	local b = P.StackFloor(g, now)
	-- The damage meter can be lower than chat (Console.lua's Share).
	if g.meter and g.line and not g.roofed and not g.leftTop then b = art[4] + SEAM end
	local rows = min(piece.rows or P.THREAT_LEAST, g.threatRows or math.huge)
	-- How many rows fit between `foot` and `top`.
	local function Fit(foot, top) return math.floor(((top - foot) / scale - piece.head) / piece.row + Console.EPS) end
	local function Tall(n) return (piece.head + n * piece.row) * scale end
	if now.map and now.column and r > now.screen / 2 - Console.CORNER - Console.ColumnWide(now) then
		local top = Console.QuestFoot(now) - 2 * SEAM
		if room then b = max(room[2], min(b, top - Tall(rows))) end
		-- If it doesn't fit above your target's target on the damage meter, it goes beside that frame and gets narrower.
		local small, line = P.Small(g, now, "right"), g.line or g.wingTop
		if b + Tall(rows) > top and small and small[2] >= line then
			b = line + SEAM
			w = min(w, r - small[3] - SEAM)
		end
		rows = max(P.THREAT_LEAST, min(rows, Fit(b, top)))
	end
	if stand and now.map and now.column then
		local sl, sb, sr = P.StandHome(now, stand[1], stand[2])
		if r - w < sr and r > sl then
			local fit = Fit(b, sb - 2 * SEAM)
			if fit >= P.THREAT_LEAST then rows = min(rows, fit) end
		end
	end
	return r - w, b, r, b + Tall(rows), rows
end

-- Raises the minimap column's bottom (`foot`) above the pieces that reach under it, as the guide and quest list can
-- shrink and those can't: the threat meter, and by role the unit frames, the group and the tracked bars too.
-- l and r are the column's sides. c is the plan with the rows that only show in combat.
P.UNDER_COLUMN = { "player", "target", "targettarget", "focus", "pet", "threat", "bars" }
function P.ColumnClear(g, now, piece, foot, l, r, c)
	if g.role then
		local plan = P.Role(g, now, c, piece)
		if not plan then return foot end
		local function Clear(rect)
			if rect and rect[1] < r and rect[3] > l then foot = max(foot, rect[4] + 2 * Console.SEAM) end
		end
		for _, key in ipairs(P.UNDER_COLUMN) do Clear(plan[key]) end
		Clear(now.raiding and plan.group or plan.partyAt)
		Clear(g.meter and g.meter.art)
		Clear(g.low)
		return foot
	end
	if not piece then return foot end
	local tl, _, tr, tt = P.Threat(g, now, piece)
	if tl < r and tr > l then return max(foot, tt + 2 * Console.SEAM) end
	return foot
end

-- Where the pieces in the top left corner start, as an offset from the screen's top (negative). That's below any unit
-- frames, map or, with `grouped`, party that a layout by role has there.
function P.CornerTop(g, now, c, grouped)
	local SEAM = Console.SEAM
	local corner = P.TOP_LEFT.y - (now.topStack or 0)
	local role = g.role
	local map = role and role.map == "west" and g.low or nil
	if not (role and (role.frames == "corner" or role.group.corner or map)) then return corner end
	local plan = P.Role(g, now, c)
	local foot = now.height + corner + SEAM
	if map then foot = min(foot, map[2] - (now.mapStack or 0)) end
	if role.frames == "corner" then foot = min(plan.focus[2], plan.targettarget[2]) end
	if role.group.corner and grouped then foot = min(foot, plan.group[2], plan.partyAt[2]) end
	return foot - now.height - SEAM
end

-- Lists every piece of a layout. The file's header describes the arguments and the list.
function P.List(g, now, c, s)
	s = s or {}
	local SEAM, CORNER = Console.SEAM, Console.CORNER
	local half, H = now.screen / 2, now.height
	local list = {}
	local function Add(kind, l, b, r, t, more)
		if r - l < 1 or t - b < 1 then return nil end
		local part = { l, b, r, t, kind = kind }
		for key, value in pairs(more or {}) do part[key] = value end
		list[#list + 1] = part
		return part
	end
	local function Rect(kind, rect, more)
		if rect then return Add(kind, rect[1], rect[2], rect[3], rect[4], more) end
	end

	-- Chat and the damage meter
	Rect("chat", g.chat.art, { label = "Chat" })
	if g.second then Rect("chat", g.second.art, { label = "Chat window" }) end
	if g.meter then Rect("meter", g.meter.art, { label = "Damage meter" }) end

	-- The bottom bars
	local h = g.housing
	Add("housing", h.left, h.bottom, h.right, h.top, { label = "Action bars" })
	for _, bar in ipairs(g.stacked) do
		local columns = bar == "main" and g.columns or Console.BUTTONS
		for i = 0, Console.BUTTONS - 1 do
			local l, b = (g.x or 0) - g.width / 2 + i % columns * g.pitch, g.rows[bar] + math.floor(i / columns) * g.pitch
			Add("button", l, b, l + g.button, b + g.button)
		end
	end
	for _, apart in pairs(g.aparts or {}) do
		if apart.on then
			local r = apart.rect
			Add("housing", r[1], r[2], r[3], r[4], { label = "Action bar" })
			for i = 0, Console.BUTTONS - 1 do
				local column, line = i % apart.columns, math.floor(i / apart.columns)
				local l, b = r[1] + Console.PAD + column * g.pitch, apart.y + line * g.pitch
				Add("button", l, b, l + g.button, b + g.button)
			end
		end
	end

	-- The side bars
	local rack = g.rack
	-- Adds the buttons of the side bar `of` (-1 left, 1 right) inside the rack's rect `r`.
	local function Buttons(r, of)
		local shape = Console.RackShape(rack, of)
		local size = Console.BUTTON * shape.percent / 100
		local step = size + Console.SPACING * shape.percent / 100
		local foot = rack.slots[of][2]
		local first = r[1] + Console.PAD
		-- Two upright bars in one rack: the right one starts at its slot.
		if rack.joined and not shape.flat and of > 0 then first = rack.slots[of][1] end
		for column = 0, shape.columns - 1 do
			for row = 0, shape.rows - 1 do
				local l, b = first + column * step, foot + row * step
				Add("button", l, b, l + size, b + size)
			end
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		local r = rack.rects[side]
		if r then
			Add("rack", r[1], r[2], r[3], r[4], { label = rack.joined and "Side bars" or "Side bar" })
			Buttons(r, side)
			-- A joined rack has both side bars.
			if rack.joined then Buttons(r, -side) end
			-- The handle of the rack's drawer
			local grip, faces = Console.Grip(g, side)
			Rect("pull", grip, { side = faces or (side > 0 and "left" or "right") })
		end
	end

	-- The XP and reputation bars under the bottom bars. ShyXP's label can say there's only a line of text there, which
	-- is drawn empty.
	if now.under > 0 then
		local foot = g.xp or 0
		local xp, label, bars = Shy.addons.XP, "XP bar", true
		if xp and xp.UnderLabel then
			local said, has = xp:UnderLabel()
			if said then label, bars = said, has end
		end
		Add("xp", g.span.left, foot + SEAM, g.span.right, foot + now.under, { label = label, share = bars and P.XP_FILL or 0 })
	end
	-- The pet bar and the frame behind it
	do
		local row = g.petBar or Console.PET.row
		local left = g.pet.left + Console.PAD
		Rect("deck", { g.pet.left, g.pet.bottom, g.pet.right, g.pet.top }, { label = "Pet bar" })
		Add("petbar", left, g.petRow, left + row.width, g.petRow + row.button, { cells = Console.PET.count, faint = true })
	end

	-- A layout by role, or any layout with written places: unit frames, group and threat meter
	local role = g.set and ns.Places.Role(g.set) or P.Role(g, now, c, s.threat)
	if role then
		-- One outline around the unit frames, or one per side when they're far apart.
		local function Round(keys)
			local l, b, r, t = math.huge, math.huge, -math.huge, -math.huge
			for _, key in ipairs(keys) do
				local q = role[key]
				l, b, r, t = min(l, q[1]), min(b, q[2]), max(r, q[3]), max(t, q[4])
			end
			Add("plates", l, b, r, t, { label = "Unit frames", group = true })
		end
		local mode = g.role and g.role.frames
		if mode == nil or mode == "low" or mode == "corner" then
			Round({ "player", "pet", "focus", "target", "targettarget" })
		else
			Round({ "player", "pet", "focus" })
			Round({ "target", "targettarget" })
		end
		Rect("plate", role.player, { color = "health" })
		Rect("plate", role.target, { color = "bad" })
		Rect("small", role.targettarget, { color = "bad" })
		Rect("small", role.focus, { color = "mana" })
		Rect("small", role.pet, { color = "health", faint = true, unit = "pet" })
		local G = now.raiding and role.group or role.partyAt
		Rect("party", G, { label = now.raiding and "Raid frames" or "Party", group = true })
		local seats = P.Seats(now, false)
		local cells, across = seats, role.party == "row" and seats or 1
		if now.raiding then cells, across = P.PARTY.raid, P.PARTY.raidAcross end
		-- The healing grid's cells keep their size; other cells are sized to fill the rect.
		local grid = not now.raiding and P.GridCell(now)
		if grid then
			seats = P.Seats(now, true)
			cells, across = seats, role.party == "row" and seats or 1
		end
		local down = math.ceil(cells / across)
		local cw = grid and grid[1] or (G[3] - G[1] - (across - 1) * SEAM) / across
		local ch = grid and grid[2] or min(P.PARTY.cellMost, (G[4] - G[2] - (down - 1) * SEAM) / down)
		local left, top = G[1], G[4]
		if grid and across > 1 then
			left, top = (G[1] + G[3]) / 2 - (across * cw + (across - 1) * SEAM) / 2, G[2] + ch
		end
		for i = 0, cells - 1 do
			local col, row = i % across, math.floor(i / across)
			local l, t = left + col * (cw + SEAM), top - row * (ch + SEAM)
			Add("small", l, t - ch, l + cw, t, { color = "health", faint = true })
		end
		if role.threat then Rect("threat", role.threat, { label = "Threat meter", piece = s.threat, faint = true }) end
	elseif s.threat then
		local l, b, r, t = P.Threat(g, now, s.threat, s.stand and { s.stand.width, s.stand.height })
		Add("threat", l, b, r, t, { label = "Threat meter", piece = s.threat, faint = true })
	end

	-- A classic layout: unit frames, then the party
	if now.plates > 0 and not role then
		local p = P.Plates(g, now)
		Add("plates", h.left, p.foot, h.right, p.top, { label = "Unit frames", group = true })
		Add("plate", h.left, p.foot, 0, p.top, { color = "health" })
		Add("plate", 0, p.foot, h.right, p.top, { color = "bad" })
		Rect("small", p.focus, { color = "mana" })
		Rect("small", p.pet, { color = "health", unit = "pet" })
		Rect("small", p.tot, { color = "bad" })
	end
	if not role and not now.partyOurs and not now.raiding then
		local party = P.ClassicParty(g, now, c)
		Rect("party", party, { label = "Party", group = true })
		local grid = P.GridCell(now)
		local cells = P.Seats(now, grid ~= nil)
		local across = party.shape == "row" and cells or 1
		local down = math.ceil(cells / across)
		local cw = grid and party.shape == "row" and grid[1] or (party[3] - party[1] - (across - 1) * SEAM) / across
		local ch = (party[4] - party[2] - (down - 1) * SEAM) / down
		for i = 0, cells - 1 do
			local l, t = party[1] + (i % across) * (cw + SEAM), party[4] - math.floor(i / across) * (ch + SEAM)
			Add("small", l, t - ch, l + cw, t, { color = "health", faint = true })
		end
	end

	-- The cooldown manager, as outlines
	if c then
		for _, def in ipairs(P.COCKPIT) do
			Rect(def[3], c.rects[def[1]], { label = def[2], group = true, accent = def[4] })
		end
		-- The extra ability button, and Request Stop on a flight, go above it but below the pieces at the top middle.
		local ceiling
		for _, piece in ipairs(s.top or {}) do
			local foot = H - piece.y - piece.height
			ceiling = ceiling and min(ceiling, foot) or foot
		end
		Rect("extra", ns.Layout.Over(c, nil, ceiling).button, { label = "Extra ability, Request Stop", faint = true })
	end

	-- The minimap, your buffs and debuffs left of it, and the column under it
	local mapLeft, mapRight = half - CORNER - now.map.width, half - CORNER
	local mapFoot, mapTop = H - CORNER - now.map.height, H - CORNER
	-- With the map elsewhere (g.low), the column stays at the top right.
	if g.set then
		Rect("map", g.set.map, { label = "Minimap" })
	elseif g.low then
		Add("map", g.low[1], g.low[2], g.low[3], g.low[4], { label = "Minimap" })
	else
		Add("map", mapLeft, mapFoot, mapRight, mapTop, { label = "Minimap" })
	end
	local AURA, CELL, FOLD, GAP = P.AURA, P.CELL, P.FOLD, P.AURA_GAP
	local right, top = mapLeft - SEAM, H - CORNER
	local set = g.set   -- written places: each piece is drawn at its rectangle
	if set then right, top = set.buffs[3], set.buffs[4] end
	local across, rows = P.AuraRows(now)
	Add("buffs", right - across * (AURA + GAP) - FOLD, top - rows * CELL, right, top, { label = "Buffs", group = true })
	for i = 1, P.BUFFS do
		local row, col = math.floor((i - 1) / across), (i - 1) % across
		local r = right - FOLD - col * (AURA + GAP)
		Add("buff", r - AURA, top - row * CELL - AURA, r, top - row * CELL)
	end
	local dtop = top - rows * CELL
	if set then right, dtop = set.debuffs[3], set.debuffs[4] end
	Add("debuffs", right - FOLD - P.DEBUFFS * (AURA + GAP), dtop - CELL, right - FOLD, dtop, { label = "Debuffs", group = true })
	for i = 1, P.DEBUFFS do
		local r = right - FOLD - (i - 1) * (AURA + GAP)
		Add("debuff", r - AURA, dtop - AURA, r, dtop)
	end
	if set then
		-- The menu's header, and the guide with the quest list in it. Without the guide the quests have its place.
		local guide = set.guide
		Rect("tray", set.menu, { label = "Menu" })
		if s.deck and s.arrange then
			Rect("guide", guide, { label = "Guide", group = true })
			Rect("guide", guide)
		else
			Rect("column", guide, { label = "Objectives", group = true })
			Add("objectives", guide[1], max(guide[2], guide[4] - (s.quests or P.OBJECTIVES)), guide[3], guide[4])
		end
	else
		-- Down from the map: the guide if it's docked, the micro menu and bags, then the quest list down to `roof`.
		local roof = P.ColumnClear(g, now, s.threat, P.ColumnFloor(g, now), mapLeft, mapRight, c)
		local docked = s.deck and s.arrange
		local deckFoot
		if docked then
			-- Its planned height, or less if the menu under it needs the room.
			local y = mapFoot - SEAM
			local menu = Console.Column(now, y, s.arrange and true or false).rows
			deckFoot = max(roof + (menu > 0 and menu + SEAM or 0), y - Console.HEAD - Console.QUESTS)
			Add("guide", mapLeft, deckFoot, mapRight, y, { label = "Guide", group = true })
			Add("guide", mapLeft, deckFoot, mapRight, y)
		end
		local column = Console.Column(now, deckFoot, s.arrange and true or false)
		-- The menu's drawer: its handle, and its rows unless it's closed (now.tucked).
		if column.pull then Rect("pull", column.pull, { label = "Menu", side = "top" }) end
		if not (column.pull and now.tucked) then
			Rect("tray", column.tray)
			Rect("menu", column.menu, { label = "Micro menu", cells = P.MENU_CELLS })
			Rect("bags", column.bags, { label = "Bags", cells = P.BAG_TILES, fromRight = true })
		end
		local y = column.foot - SEAM
		Add("column", mapLeft, roof, mapRight, y, { label = "Objectives", group = true })
		if y - P.OBJECTIVES_DRAWN > roof then Add("objectives", mapLeft, max(roof, y - (s.quests or P.OBJECTIVES)), mapRight, y) end
	end

	-- The farming session in the top left corner, below a group or raid there
	if s.farm then
		local k = s.farm.scale or 1
		local t = H + P.CornerTop(g, now, c, true)
		if now.raiding and now.raid and not role then t = min(t, H - CORNER - P.RAID_ROWS * now.raid.h - SEAM) end
		local l = -half + P.TOP_LEFT.x
		Add("farm", l, t - s.farm.height * k, l + s.farm.width * k, t, { label = "Farming", piece = s.farm, faint = true })
	end

	-- The armor stand beside the minimap
	if s.stand then
		local l, b, r, t = P.Stand(now, s.stand.width, s.stand.height, g, s.threat, c)
		Add("stand", l, b, r, t, { label = "Armor stand", piece = s.stand, faint = true })
	end

	-- A classic layout's raid frames in the top left corner, past the raid manager's tab
	local groupLeft = -half + CORNER + Console.RAID_TAB + SEAM
	local gy = H - CORNER
	if now.raiding and now.raid and not role then
		Add("raid", groupLeft, gy - P.RAID_ROWS * now.raid.h, groupLeft + Console.RAID_CELLS * now.raid.w, gy,
			{ label = "Raid frames", group = true })
		for row = 0, P.RAID_ROWS - 1 do
			for i = 0, Console.RAID_CELLS - 1 do
				local l, t = groupLeft + i * now.raid.w, gy - row * now.raid.h
				Add("small", l, t - now.raid.h, l + now.raid.w, t, { color = "health", faint = true })
			end
		end
	end

	-- The pieces at the top middle, such as the waypoint arrow and the zone's name
	for _, piece in ipairs(s.top or {}) do
		Add("top", -piece.width / 2, H - piece.y - piece.height, piece.width / 2, H - piece.y, { piece = piece })
	end
	return list
end

-- Whether a layout is a tight fit on its screen, from P.List's list. Returns "quests" when the guide gets too little
-- height (or the quest list, with no guide docked), "pieces" when two pieces that are always shown overlap, else nil.
P.ALWAYS = { chat = true, meter = true, housing = true, rack = true, deck = true, xp = true, plate = true, small = true,
	map = true, guide = true, objectives = true, menu = true, bags = true, bars = true, cockpit = true }
function P.Tight(list)
	local guide, column, docked = 0, 0, false
	local solid = {}
	for _, part in ipairs(list) do
		local kind, tall = part.kind, part[4] - part[2]
		if kind == "guide" then
			docked, guide = true, tall
		elseif kind == "column" then
			column = tall
		end
		-- Outlines don't count, except the tracked bars and the cooldown manager, which have no other rect in the list.
		if P.ALWAYS[kind] and (not part.group or kind == "bars" or kind == "cockpit") then
			solid[#solid + 1] = part
		elseif kind == "pull" and part.side == "top" then
			solid[#solid + 1] = part
		end
	end
	if docked and guide < P.DECK_LEAST or not docked and column < P.OBJECTIVES_LEAST then return "quests" end
	local HAIR = Console.HAIR
	for i, a in ipairs(solid) do
		for j = i + 1, #solid do
			local b = solid[j]
			if min(a[3], b[3]) - max(a[1], b[1]) > HAIR and min(a[4], b[4]) - max(a[2], b[2]) > HAIR then return "pieces" end
		end
	end
	return nil
end

-- Loot: finds free places for the loot rolls and the loot window next to your character, where you're looking.
-- The rolls go on the right and the window on the left if there's room, each as close as it gets without covering a
-- piece of P.List. Only the loot window may cover a piece that's shown at times, and only when nothing else is free.
--   P.Loot(g, now, c, s, rolls, loot) -> { rolls = rect, rows = n, loot = rect }
--     rolls   { width, a row's height with its gap, rows }, or nil
--     loot    { width, height }, or nil
--   A missing rect means there's no room: that piece stays where the game puts it.
-- The result is one shared table, refilled when the plan or the sizes change.

-- step   distance between the places tried
-- fine   the same, for the rolls and the window as one block, which has less room to spare
-- least  the fewest rolls to go down to so the loot window gets a place
-- skip   kinds to ignore: a larger piece covers them, or (plates) the outline goes around your character too
P.LOOT = { step = 8, fine = 2, least = 2, skip = { button = true, plates = true, buff = true, debuff = true, petbar = true } }
local Loot = { list = {}, band = {}, out = {}, SIDES = { 1, -1 }, threat = {}, stand = {}, farm = {} }

-- The threat meter, armor stand and farm session come in new tables each call, so P.Loot compares the numbers.
-- `was` is Loot.threat, Loot.stand or Loot.farm, and `piece` the new table or nil.
function Loot.Same(was, piece)
	if was.on ~= (piece ~= nil) then return false end
	if piece then
		for i, key in ipairs(Roles.KEYS) do
			if was[i] ~= piece[key] then return false end
		end
	end
	return true
end
function Loot.Note(was, piece)
	was.on = piece ~= nil
	for i, key in ipairs(Roles.KEYS) do was[i] = piece and piece[key] end
end

-- Whether the rect l, b, r, t is a gap away from the first n rects in `list` and from `also` (a rect or nil).
function Loot.Clear(list, n, l, b, r, t, also)
	local S = Console.SEAM - Console.HAIR
	for i = 1, n do
		local q = list[i]
		if l < q[3] + S and r > q[1] - S and b < q[4] + S and t > q[2] - S then return false end
	end
	if also and l < also[3] + S and r > also[1] - S and b < also[4] + S and t > also[2] - S then return false end
	return true
end

-- Finds the free place of size w by h nearest to `room` (the rect around your character) on `side` (1 right, -1 left),
-- clear of the first n rects of Loot.list and of `also`. Returns its left and bottom, or nil.
-- It searches outward and stops once nothing closer is possible. `fine` replaces P.LOOT.step.
function Loot.Find(n, w, h, side, room, half, H, also, fine)
	local S, CORNER, step, HAIR = Console.SEAM, Console.CORNER, fine or P.LOOT.step, Console.HAIR
	local near = side > 0 and room[3] + S or room[1] - S - w   -- the left edge nearest the room
	local far = side > 0 and half - CORNER - w or -half + CORNER
	local across = math.floor(((far - near) * side + HAIR) / step)
	local low, high = CORNER, H - CORNER - h
	if across < 0 or high < low then return nil end
	-- Only pieces within the searched width can be in the way.
	local x1, x2 = min(near, far) - S, max(near, far) + w + S
	local band, m = Loot.band, 0
	for i = 1, n do
		local q = Loot.list[i]
		if q[3] > x1 and q[1] < x2 then
			m = m + 1
			band[m] = q
		end
	end
	local mid = max(low, min(high, (room[2] + room[4]) / 2 - h / 2))   -- the bottom at the room's middle height
	local reach = math.ceil(max(mid - low, high - mid) / step)
	local best, bestL, bestB
	for i = 0, across do
		local dx = i * step
		if best and dx * dx >= best then break end
		local l = near + side * dx
		-- k goes 0, -1, 1, -2, 2...
		for j = 0, 2 * reach do
			local k = j % 2 == 0 and j / 2 or -(j + 1) / 2
			local dy = k * step
			if best and dx * dx + dy * dy >= best then break end
			local b = mid + dy
			if b >= low - HAIR and b <= high + HAIR then
				if Loot.Clear(band, m, l, b, l + w, b + h, also) then
					best, bestL, bestB = dx * dx + dy * dy, l, b
				elseif i == 0 then
					-- The space next to the room can be too narrow by a rounding error, so try slightly closer to it.
					local lean = l - side * HAIR / 2
					if Loot.Clear(band, m, lean, b, lean + w, b + h, also) then
						best, bestL, bestB = dx * dx + dy * dy, lean, b
					end
				end
			end
		end
	end
	return bestL, bestB
end

function P.Loot(g, now, c, s, rolls, loot)
	local out = Loot.out
	local rw, rp, rn = rolls and rolls[1], rolls and rolls[2], rolls and rolls[3]
	local lw, lh = loot and loot[1], loot and loot[2]
	s = s or {}
	-- s.top and s.arrange aren't compared: when they change, Layout.lua makes a new `c`.
	if Loot.g == g and Loot.now == now and Loot.c == c and Loot.rw == rw and Loot.rp == rp and Loot.rn == rn
		and Loot.lw == lw and Loot.lh == lh and Loot.deck == s.deck and Loot.Same(Loot.threat, s.threat)
		and Loot.Same(Loot.stand, s.stand) and Loot.Same(Loot.farm, s.farm) then return out end
	Loot.g, Loot.now, Loot.c, Loot.rw, Loot.rp, Loot.rn, Loot.lw, Loot.lh = g, now, c, rw, rp, rn, lw, lh
	Loot.deck = s.deck
	Loot.Note(Loot.threat, s.threat)
	Loot.Note(Loot.stand, s.stand)
	Loot.Note(Loot.farm, s.farm)
	-- Loot.list: the room around your character and the pieces that are always there (Loot.firm of them), then the ones
	-- that only show at times, up to Loot.n.
	local list, n = Loot.list, 1
	local half, H = now.screen / 2, now.height
	local room = Console.Character(now.screen, H)
	list[1] = room
	local parts = P.List(g, now, c, s)
	for pass = 1, 2 do
		for _, part in ipairs(parts) do
			if not P.LOOT.skip[part.kind] and (part.faint == true) == (pass == 2) then
				n = n + 1
				list[n] = part
			end
		end
		if pass == 1 then Loot.firm = n end
	end
	for i = n + 1, #list do list[i] = nil end
	Loot.n, Loot.room, Loot.half, Loot.H = n, room, half, H
	out.rolls, out.rows, out.loot = nil, nil, nil
	if not rw then
		out.loot = Loot.Window(lw, lh, -1, nil)
		return out
	end
	-- Starts with every row and drops one at a time until the loot window has a place too, down to P.LOOT.least rows.
	-- If it never gets one, the rolls take the most rows that fit (`alone`).
	local alone, aloneRows
	for rows = rn, 1, -1 do
		local h = rows * rp - Console.SEAM
		for _, side in ipairs(Loot.SIDES) do
			local l, b = Loot.Find(n, rw, h, side, room, half, H)
			if l then
				local rect = { l, b, l + rw, b + h }
				local window = (rows >= min(rn, P.LOOT.least) or not alone) and Loot.Window(lw, lh, -side, rect) or nil
				if window or not lw then
					out.rolls, out.rows, out.loot = rect, rows, window
					return out
				end
				if not alone then alone, aloneRows = rect, rows end
			end
		end
		if lw and rows >= P.LOOT.least and Loot.Block(out, rows, rw, h, lw, lh) then return out end
	end
	out.rolls, out.rows = alone, aloneRows
	return out
end

-- Tries both as one block, the loot window on top of the rolls. Fills `out` and returns true if it fits.
-- h is the height of the rolls.
function Loot.Block(out, rows, rw, h, lw, lh)
	local w = max(rw, lw)
	for _, side in ipairs(Loot.SIDES) do
		local l, b = Loot.Find(Loot.n, w, h + Console.SEAM + lh, side, Loot.room, Loot.half, Loot.H, nil, P.LOOT.fine)
		if l then
			local near = side > 0 and 0 or 1   -- lines up the narrower one on your character's side
			local foot = b + h + Console.SEAM
			out.rolls, out.rows = { l + near * (w - rw), b, l + near * (w - rw) + rw, b + h }, rows
			out.loot = { l + near * (w - lw), foot, l + near * (w - lw) + lw, foot + lh }
			return true
		end
	end
	return false
end

-- A rect for the loot window, on `side` or else the other, clear of the rolls (`also`). If there's none, it tries again
-- ignoring the pieces that only show at times. Returns nil with no window (w is nil) or no place.
function Loot.Window(w, h, side, also)
	if not w then return nil end
	local room, half, H = Loot.room, Loot.half, Loot.H
	for _, n in ipairs({ Loot.n, Loot.firm }) do
		local l, b = Loot.Find(n, w, h, side, room, half, H, also)
		if not l then l, b = Loot.Find(n, w, h, -side, room, half, H, also) end
		if l then return { l, b, l + w, b + h } end
	end
	return nil
end
