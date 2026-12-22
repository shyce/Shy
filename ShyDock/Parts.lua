-- The screen as the console plans it, as a list of rectangles: every piece the
-- layout places and what stands with it, each with its kind. Touches no frame:
-- everything comes from the console's plan (Console.Build), what was measured
-- for it (Layout's `now`) and the cockpit's plan (Layout.Cockpit). The preview
-- draws the list (Preview.lua), the ghost labels it, and so can anything else
-- that has a plan and no screen.
--
--   ns.Parts.List(g, now, c, s)  ->  { { l, b, r, t, kind, label, group, cells, color, share }, ... }
--     g      Console.Build's plan
--     now    its inputs and measurements: screen, height, plates, rise, under, map, column, raid
--     c      the cockpit's plan (Layout.Cockpit), or nil to leave the cockpit out
--     s      switches: deck (the guide docks under the minimap), arrange; top: the column down from the
--            top's middle as Shy.Top plans it, or nil to leave it out; stand: the armor stand's piece
--            ({ id, width, height, scale, sample, passing }), or nil while there is none; threat: the threat
--            meter's piece ({ id, width, height, scale, head, row, rows }: standing on the damage meter in a
--            classic layout, by your target in one by role), or nil while it is off; farm: ShyFarm's session piece
--            ({ id, width, height, scale, passing }: the top left's corner, over how to play), or nil while it is off
--   l, b, r, t   x from the screen's middle, y up from its foot, in screen units
--   kind         what the piece is (KINDS below); a kind is drawn one way
--   label        the name the ghost shows; a piece with none is part of a labelled one
--   group        true: the piece is a labelled outline round smaller pieces, not drawn itself
--   cells        a row of cells: how many, drawn from the rect's right end when `fromRight`
--   color        a plate's fill: "health", "bad", "mana"
--   piece        a "top" part's entry in Shy.Top's plan: its picture's builder, its scale, whether it comes and goes
--   unit         "pet" on your pet's frame: its place holds a hunter's mood ring at its right end
--
-- Kinds: chat, meter, housing, button, rack, pull, tray, plate, small, party, raid, xp, deck, petbar, map, buffs, buff,
-- debuffs, debuff, column, guide, objectives, menu, bags, cockpit, cast, tracked, bars, extra, top, stand, threat, farm.
-- A pull is a drawer's (Shy.Drawer): the menu's on top of its tray (the panel its rows stand in), a
-- rack's astride the seam beside it; `side` says which edge of the drawer it is on (the drawer slides
-- out away from it).

local ADDON, ns = ...
local Console = ns.Console
local max, min = math.max, math.min

local P = { topKept = {} }   -- (topKept: a list for Shy.Top to plan into)
ns.Parts = P

-- The buff and debuff rows at the top right, left of the minimap (Auras.lua): rows of CELL, the icons AURA
-- square, the debuffs a row under the buffs' right end. How many are drawn.
P.AURA, P.CELL, P.FOLD, P.AURA_GAP = 30, 40, 15, 4
P.BUFFS, P.DEBUFFS = 7, 2

-- The column down from the top's middle, each piece where Shy.Top plans it, as rects added to `into`.
local function TopRects(now, into)
	local top = Shy.Top and Shy.Top.Plan and Shy.Top.Plan(true, P.topKept)
	for _, piece in ipairs(top or P.topKept) do
		into[#into + 1] = { -piece.width / 2, now.height - piece.y - piece.height, piece.width / 2, now.height - piece.y }
	end
	return into
end

-- The buffs' rows left of the column's head (the map, or its head with the map low): as ShyBuffs lays them, cut short
-- where a piece of the column down from the top's middle stands nearer, and wrapped down (its Line). -> icons a row,
-- buff rows, and every aura row with the debuffs' under them.
local auraTop = {}
function P.AuraRows(now)
	local H, SEAM = now.height, Console.SEAM
	local right, top = now.screen / 2 - Console.CORNER - now.map.width - SEAM, H - Console.CORNER
	local step = P.AURA + P.AURA_GAP
	local across = P.BUFFS
	for _ = 1, 2 do   -- (More rows reach lower: looked at again for the rows they come to.)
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
-- A plan made without ShyFrames' measure (a drawing tool's): a small frame as wide as this share of the plates' half,
-- as tall as this share of a plate; the cooldown manager's half this far in from the bars' ends.
P.GUESS = { smallWide = 0.5, smallTall = 0.75, vesselIn = 80 }
-- The party as drawn: your four; the healing grid's five (you too); a raid's ten, five to a row; a cell at most this tall.
P.PARTY = { cells = 4, grid = 5, raid = 10, raidAcross = 5, cellMost = 44 }
P.XP_FILL = 0.3          -- how full the XP bar is drawn
P.OBJECTIVES_DRAWN = 40  -- the objectives are drawn with at least this much room
-- The guide card and the objectives, as drawn: about this tall.
P.GUIDE, P.OBJECTIVES = 270, 140
P.DECK_LEAST = 200       -- the least height the guide under the minimap is given (Arrange.lua)
-- The top left's corner, from it (x right, y down): how to play's own home (ShyCore's keys guide), where a farming
-- session (ShyFarm) stands while you farm, how to play under it. (In a raid on a classic layout the raid's frames
-- have the corner: Arrange.lua.)
P.TOP_LEFT = { x = 16, y = -16 }
-- Cells in the micro menu's row, tiles in the bags', rows of raid frames drawn.
P.MENU_CELLS, P.BAG_TILES, P.RAID_ROWS = 10, 5, 2
-- The cockpit's labelled outlines: its rect's key, the label, and whether it is the accent's.
P.COCKPIT = {
	{ "box", "Cooldown manager", "cockpit", true }, { "cast", "Cast bar", "cast" }, { "buffs", "Tracked buffs", "tracked" },
	{ "barsWing", "Tracked bars", "bars" },
}

-- How wide ShyFrames' party row (a layout by role's) is: its seats as it makes them, a seam apart (P.UNITS' row
-- when it doesn't say).
function P.PartyRow(now)
	local cell = now.units and now.units.squad
	local seats = P.Seats(now, false)
	return cell and (seats * cell[1] + (seats - 1) * Console.SEAM) or P.UNITS.row[1]
end

-- ShyFrames' plates over the housing, and what goes with them: the party row over the plates
-- (Place.lua, P.Lift), the small frames (focus and pet left, the target's target right) on the
-- wings' roofs in the console, beside the plates in the corner layouts. Beside them they stand on the
-- plates' foot: the target's target down at your target's right, your pet its mirror, your focus over it.
-- In the plates' proportions. The answer for the last plan and inputs asked is kept: an arrange asks it several times,
-- and what it hands out is only read.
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
	-- Their widths as ShyFrames has them (Layout.lua's now.beside); a plan made without ShyFrames' measure
	-- (a drawing tool's) draws them in the plates' proportions.
	local guess = (h.right - h.left) / 2 * P.GUESS.smallWide
	local beside = now.beside
	local small = { w = beside and beside.left or guess, right = beside and beside.right or guess, h = now.plates * P.GUESS.smallTall }
	local p = { foot = foot, top = top }
	-- What they can stand on: the wings' roof (a corner layout's too, where they don't fit beside the
	-- plates: g.roofed), or racks beside the bars (the flanks', the open one's on a narrow screen: Housing.lua, T:Roof).
	local roof = (g.line == nil and g.wingTop) or (g.roofed and g.line)
		or (g.rack.kind == "flank" and (g.rack.left or g.rack.right) and g.rack.top) or nil
	-- (Anything rising over the bars' top: beside the plates the small frames would stand on it.)
	if roof and roof > h.top + Console.HAIR then
		-- On the roofs, flush with the wings' (or racks') inner ends: past the gryphons' room (g.cap).
		roof = roof + SEAM
		local cap = g.cap or 0
		local l = g.roofed and g.chat.art[3] or h.left - cap - SEAM
		local r = g.roofed and g.meter and g.meter.art[1] or h.right + cap + SEAM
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

-- The small frames on one side of the plates in a classic layout ("left": focus and pet; "right": your target's
-- target), as one rect { l, b, r, t }; nil with none there.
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

-- The armor stand (ShySkin's): a seam left of the minimap, its foot on the map's foot, as ShySkin stands it on
-- its own. A map too short for it under the aura rows (P.AuraRows, from the screen's top) has it under the map's
-- corner instead, a seam under, beside the column's head. Never higher than a seam under the buff rows: with the
-- map low the head is short or nothing, and its foot is the screen's top. w, h: the piece's size in screen units.
-- Returns l, b, r, t on whole units.
function P.StandHome(now, w, h)
	local SEAM, CORNER = Console.SEAM, Console.CORNER
	local r = math.floor(now.screen / 2 - CORNER - now.map.width - SEAM)
	local foot = now.height - CORNER - now.map.height
	local ceiling = now.height - CORNER - select(3, P.AuraRows(now)) * P.CELL - SEAM
	local b = math.floor(foot + 0.5)
	if b + h > ceiling then b = math.floor(min(foot - SEAM, ceiling)) - h end
	return r - w, b, r, b + h
end

-- Where it stands in the layout `g` (piece: the threat meter's, or nil): at home, unless a classic layout's threat
-- meter (at its least, P.Threat) or your target's target reaches up into it on a crowded screen. It comes and goes,
-- so it steps up beside the map, a seam over them, as far as the debuffs' foot; with no room there, by role under
-- them; else left of them.
function P.Stand(now, w, h, g, piece, c)
	local l, b, r, t = P.StandHome(now, w, h)
	if not g then return l, b, r, t end
	local SEAM = Console.SEAM
	local beside = {}
	if g.role then
		-- (By role: the threat meter and your target's frames by your target. c: the cockpit's plan, the fight's.)
		local plan = P.Role(g, now, c, piece)
		for _, key in ipairs({ "threat", "target", "targettarget" }) do
			if plan and plan[key] then beside[#beside + 1] = plan[key] end
		end
		-- (Side bars upright at the screen's right, one or two.)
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
	-- Up: over the highest it touches, while it stays under the debuffs (the map's left, P.AURA rows).
	local ceiling = now.height - Console.CORNER - select(3, P.AuraRows(now)) * P.CELL - SEAM
	local ub = b
	for _ = 1, #beside do
		local o = Hit(l, ub, r, ub + h)
		if not o then break end
		ub = math.ceil(o[4] + SEAM)
	end
	if ub + h <= ceiling and not Hit(l, ub, r, ub + h) then return l, ub, r, ub + h end
	-- By role, under the lowest of them, clear of the bars and what stands in the corner.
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
	-- Left, a seam clear of them. (Twice: stepping past one may bring it onto the other.)
	for _ = 1, 2 do
		local o = Hit(l, b, r, t)
		if o then r = math.floor(o[1] - SEAM); l = r - w end
	end
	return l, b, r, t
end

-- The armor stand's size as ShySkin's box stands ({ w, h }, screen units), or nil while it's off.
function P.StandSize()
	local skin = Shy.addons.Skin
	local piece = skin and skin.StandPiece and skin:StandPiece()
	if not piece then return nil end
	return { piece.width, piece.height }
end

-- Where the minimap column stops above the console (in the corner layouts, above chat's and the meter's roof,
-- and over the small frames where they stand on it: g.roofed).
function P.ColumnFloor(g, now)
	if g.line then
		local floor = g.line + 2 * Console.SEAM + ((g.roofed and now.plates > 0) and now.plates or 0)
		-- (The map low: the column stops over it and the meter on its roof.)
		if g.low and g.role.map == "low" then floor = max(floor, (g.corner or g.low)[4] + 2 * Console.SEAM) end
		-- (A side bar along the meter's roof: over it.)
		if g.stand == "roofs" then floor = max(floor, g.corner[4] + 2 * Console.SEAM) end
		return floor
	end
	return g.wingTop + 2 * Console.SEAM + (now.plates > 0 and now.plates or 0)
end

-- Where the pieces that stand on the wings start: a seam over their roof (in the corner layouts the corners' line),
-- clear of the small frames where they stand on it. The stack over chat's outer end (Arrange.lua) goes up from here.
function P.StackFloor(g, now)
	local SEAM = Console.SEAM
	-- (The meter on chat's roof, a layout's meter = "chat": over the two.)
	if g.line then return (g.leftTop or g.line) + SEAM + ((g.roofed and g.plates > 0 and now.plates > 0) and now.plates or 0) end
	return g.wingTop + SEAM + (now.plates > 0 and now.plates or 0)
end

-- The layouts by role: where each of your frames, the group and the threat meter stand (Console.ROLE has the
-- design board's numbers). One plan: the game's layout (Layout.lua), the live homes (Arrange.lua, ShyFrames
-- through Dock:UnitHomes) and every drawing read it.
--   P.Role(g, now, c, piece)  ->  { player, target, targettarget, focus, pet, group, threat, bars = rects { l, b, r, t }
--                                  (group: the raid's place, never under GROUP_WIDE across, and the game's own
--                                  party frames'; partyAt: where
--                                  ShyFrames' party stands, the group's unless the role stands it by your frames;
--                                  bars: the tracked bars' home, while c has them: P.BarsHome; barsRows the
--                                  rows it holds, barsGrow "down" or "up"; strip: the pings and markers, with
--                                  `strip`: P.StripHome);
--                                  party = "row" | "column", raid = an Enum.RaidGroupDisplayType key, rows = the
--                                  threat meter's most rows }, or nil in a classic layout
--     c      the cockpit's plan (the healer's group stands over it), or nil (it is reckoned at VESSEL tall)
--     piece  the threat meter's piece (ShyThreat's T:Piece), or nil for none
--     strip  the pings and markers' block { w, h } (P.StripSize), or nil to leave them out
-- Where your frames stand is the role's `frames` (Console.ROLE): either side of your character with the small ones
-- hung under them, or "low", "corner", "roofs", "ends".
-- now.units has each frame's size ({ w, h }, ShyFrames' T:Sizes, or the game's frames' when ShyFrames isn't
-- there); P.UNITS stands in for a plan made without them (a drawing tool's): ShyFrames' shapes at its size.
-- (`column`: ShyFrames' party as a column, four cells with what rises over each; only its height is read.)
P.UNITS = { player = { 178, 60 }, target = { 175, 56 }, targettarget = { 105, 39 }, focus = { 131, 42 }, pet = { 105, 39 },
	column = { 165, 245 }, row = { 600, 70 } }

-- The threat meter's piece (ShyThreat's T:Piece), or nil while ShyThreat is off.
function P.ThreatPiece()
	local threat = Shy.addons.Threat
	return threat and threat.Piece and threat:Piece() or nil
end

-- One cell of ShyFrames' healing grid ({ w, h }, screen units) where the party stands as it in the layout drawn
-- (the healer's by default, any while your group made you its healer: ShyFrames' T:GridIn); nil otherwise.
function P.GridCell(now)
	local frames = Shy.addons.Frames
	local cell = now.units and now.units.cell
	if now.raiding or not (cell and frames and frames.GridIn) then return nil end
	return frames:GridIn(Console.Plays(now.style) == "healer" and "healer" or nil) and cell or nil
end

-- How many seats ShyFrames' party has: four, and you in the healing grid (now.units.seats says, where it does).
function P.Seats(now, grid)
	local units = now.units
	if units and units.seats then return units.seats end
	return grid and P.PARTY.grid or P.PARTY.cells
end

-- The healing grid's row: its seats side by side, a seam apart.
function P.GridRow(now, cell)
	local seats = P.Seats(now, true)
	return seats * cell[1] + (seats - 1) * Console.SEAM
end

-- Your party as one row `wide` across standing on `foot` in the middle: one cell tall (the grid's `cell`, else the
-- row's cells with what rises over them).
function P.RowRoom(now, wide, foot, cell)
	local tall = cell and cell[2] or ((now.units and now.units.row) or P.UNITS.row)[2]
	return { -wide / 2, foot, wide / 2, foot + tall, shape = "row" }
end
-- How tall that row stands in a layout by role: the healing grid's cell, else the plain row's.
function P.RowTall(now)
	local cell = P.GridCell(now)
	return cell and cell[2] or ((now.units and now.units.row) or P.UNITS.row)[2]
end

-- The shapes a party's room takes as the console has it, in order, and where it is hung from: a row on its foot's
-- middle; a column at the screen's edge from its top there, else from its top by the side nearest the middle, where
-- your frames are. Fills in `room` (Arrange.lua's T:PartyRoom) and returns it.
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

-- Your party in a classic layout (ShyFrames' own cells; the game's party frames keep the group column): a column at
-- the group column's left edge with its middle at the screen's, as tall as its cells and over chat where chat reaches
-- it. With the healing grid one row in the middle, standing on the cooldown manager (c: the fight's plan; nil while
-- it is down) or on what rises over the plates, while that keeps out of your character's room; else, or `upright` (a
-- column or a grid you pick), the column. { l, b, r, t, shape }.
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
	-- (Its middle at the screen's, under the raid's room: a raid of forty at its planned cells hangs from the top
	-- corner over it. Over chat all the same: there the raid gives way, its cells smaller.)
	local l = -now.screen / 2 + Console.CORNER + Console.RAID_TAB + SEAM
	local tall = ((now.units and now.units.column) or P.UNITS.column)[2]
	local raid = now.raid and now.raid.h or Console.RAID_H.compact
	local b = min(now.height / 2 - tall / 2, now.height - Console.CORNER - P.RAID_DOWN * raid - SEAM - tall)
	local chat = g.chat and g.chat.art
	if chat and chat[1] < l + P.COLUMN_WIDE and chat[3] > l then b = max(b, (g.leftTop or chat[4]) + SEAM) end
	-- (Your pet and focus on chat's roof reach under it on a narrow screen: it ends a seam short of them, its cells as
	-- wide as it is; with less than COLUMN_LEAST left, over them. The tracked bars stand over them: P.ClassicBars.)
	local wide = P.COLUMN_WIDE
	local small = P.Small(g, now, "left")
	if small and small[1] < l + wide and small[3] > l and small[2] < b + tall then
		if small[1] - SEAM - l >= P.COLUMN_LEAST then wide = small[1] - SEAM - l else b = max(b, small[4] + SEAM) end
	end
	return { l, b, l + wide, b + tall, shape = "column" }
end
P.RAID_DOWN = 8   -- a raid of forty, its groups down: the room our own party's column leaves over it
P.RAID_TALL = 240  -- the least room a raid of forty is ever given (its cells shrink to it): a corner group's

-- The pings and markers' block as it stands alone ({ w, h }, screen units), or nil while ShyTip's is off.
P.STRIP_ID = "shytip-strip"
function P.StripSize()
	local tip = Shy.addons.Tip
	if not (tip and tip.db and tip.db.strip == true) then return nil end
	local box = Shy.HUD.Find(P.STRIP_ID)
	if not box then return nil end
	local s = box:GetScale()
	return { box:GetWidth() * s, box:GetHeight() * s }
end
P.UNIT_GAP = 8        -- between two of your frames, and between them and what they hang under
-- The small frames as the game hangs your pet, in its units (your frame's art 189 across, SPAN): right under your
-- frame, PET_GAP under it, its right end on your frame's (PlayerFrame.xml's pet slot); your focus under your pet the
-- same way; your target's target its mirror, under your target by its left end. Each box is where its border is
-- drawn, in every look, so the ends meet.
P.GAME = { SPAN = 189, PET_GAP = 1 }
P.SIDE_GAP = 18       -- between a frame and a piece standing beside it: their looks' borders reach past their edges
P.VESSEL = 70         -- the cooldown manager's height over the bars, for a plan made without its own
P.GROUP_LEAST = 150   -- a group standing on a roof under the minimap's column is never shorter than this
P.BAND_LEAST = 138    -- a raid's band under your character is never shorter than this: five rows of the least cells
P.ROOF_LEAST = 165    -- a piece standing on chat's roof or the meter's is never narrower than this (a party column)
P.GROUP_WIDE = 288    -- a raid's room is never narrower than this: five of its cells side by side, at their least
P.COLUMN_WIDE = 165   -- a party column is never wider than this, wherever it stands: your small frames' width
P.COLUMN_LEAST = 130  -- a classic layout's party column cut short by your small frames is never narrower than this
-- A frame `w` x `h` centred on x, y.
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
	-- What rises over a frame's own top, inside its height (ShyFrames' Sizes: combo points, buff icons).
	local function Rise(kind)
		local s = units[kind]
		return s and s[4] or 0
	end
	-- Under what the frames must stand clear of: the bars and their racks, and the cooldown manager over them.
	local h = g.housing
	local floorTop = max(h.top, g.rack and g.rack.top or 0)
	-- (Rows that only show while you point at the bars: what stands beside them keeps clear of the floor's row.
	-- The housing's whole rect stays in what pieces keep clear of.)
	local shownTop = role.reveal and floorTop - (#(g.stacked or {}) - 1) * g.lane or floorTop
	-- The cooldown manager's plate (in a layout by role the tracked bars stand apart from it: out.bars, below).
	local box = c and c.rects and c.rects.box
	local vesselTop = box and max(box[4], c.above or box[4]) or (max(h.top, g.x and g.low and g.low[4] or 0) + U + P.VESSEL)
	local vesselHalf = box and max(math.abs(box[1]), math.abs(box[3])) or (g.width / 2 - P.GUESS.vesselIn)
	-- (Your party in a row on the plate: the extra ability comes up beside the plate, so that is the plate's reach.
	-- Both sides alike: your frames stay mirrors.)
	if box and c.partyRow then
		local extra = ns.Layout.Over(c, nil, ns.Layout.TopFloor(now)).button
		vesselHalf = max(vesselHalf, math.abs(extra[1]), math.abs(extra[3]))
	end
	local out = { party = role.group.party, raid = role.group.raid }
	-- How far your frame's bars stand up from its foot (a round portrait hangs under them): the tracked bars stand there.
	out.housed = (units.player or P.UNITS.player)[3] or 0
	local pw, ph = Size("player")
	local tw, th = Size("target")
	local mode = role.frames
	local half = max(pw, tw) / 2
	-- (unitX = "rack": your frames' middles over the racks' middles, where the racks stand or would: an edge of each
	-- lines up with the bars' end or the rack's.)
	local x = role.unitX == "rack" and h.right + (g.cap or 0) + Console.SEAM + Console.RackWidth() / 2 or (role.unitX or 0) * k
	local edge = now.screen / 2 - Console.CORNER
	-- How far out from the middle your frames may reach at the bars' height: a seam inside chat, the meter and a
	-- low map, the nearest of them.
	local inner = edge
	if g.chat then inner = min(inner, -g.chat.art[3]) end
	if g.meter then inner = min(inner, g.meter.art[1]) end
	if g.low and role.map ~= "west" then inner = min(inner, g.low[1]) end
	inner = inner - Console.SEAM
	-- (On a narrow screen the racks' place belongs to chat, the meter and a low map.)
	if role.unitX == "rack" then x = min(x, inner - half) end
	-- At the bars' ends: past them, their racks and the gryphons, a gap off. With no room there before chat or the
	-- meter (a narrow screen) your frames stand over the bars' shoulders instead.
	-- What stands on the floor: the bars and the gryphons, and their racks. (Your frames stand on it or past it.)
	local block = h.right + (g.cap or 0)
	-- (Side bars away from the rows, Console.STANDS, aren't on the floor.)
	if g.rack and g.rack.rects and not g.stand then
		for _, r in pairs(g.rack.rects) do block = max(block, math.abs(r[1]), math.abs(r[3])) end
	end
	local side
	local function Ends()
		side = block + Console.ENDS_GAP
		if side + max(pw, tw) > inner then return nil end
		return "ends"
	end
	if mode == "ends" then mode = Ends() end
	-- The group column's left edge: the screen's, past the raid manager's tab.
	local column = -now.screen / 2 + Console.CORNER + Console.RAID_TAB + Console.SEAM
	-- Your party a row under your character (`low`), on the cooldown manager, the group's place the raid's: as wide as
	-- its cells, ShyFrames' healing grid or its plain row. Round the grid your frames come in to its sides, a side's
	-- gap off, however large the screen: the board's distance grows with the screen and the grid doesn't, which would
	-- leave them far out from the five you heal. A row that would stand in your character's room (Console.CHARACTER,
	-- its give aside: a short screen) is a column at the group's place instead. (In a raid there is no party row:
	-- your frames come in, and leave the raid its room.)
	local low = role.group.low and not now.partyOurs and not now.raiding
	local wide
	local cell = low and P.GridCell(now)
	-- A raid's band under your character (`under`): its width the board's, grown with the screen, never past the
	-- screen's middle half. Your frames stand out at its ends.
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
	if cell then
		wide = P.GridRow(now, cell)
		x = wide / 2 + P.SIDE_GAP + half
	end
	-- Never over the cooldown manager, nor over the group: their inner edges a gap outside them.
	x = max(x, vesselHalf + U + half)
	if wide and not cell then x = max(x, wide / 2 + U + half) end
	if band then x = max(x, band / 2 + P.SIDE_GAP + half) end
	-- (The map in the middle, the bars a block either side: each of you over the middle of your block.)
	if g.x then x = max(-g.x, vesselHalf + U + half) end
	-- On the bars' shoulders your frames stand wholly over what is on the floor, never half off its end (fewer rows:
	-- no racks there). With no room for that beside the cooldown manager, at the bars' ends instead.
	if mode == "low" and not g.x and x + half > block then
		x = block - half
		-- (Your party's row between you, where the layout has it: its width too.)
		local least = max(vesselHalf, wide and wide / 2 or 0) + U + half
		if x < least then
			mode = Ends() or "low"
			if mode == "low" then x = least end
		end
	end
	-- (No height of their own: as low as the bars let them, the lift below.)
	local y = role.unitY and now.height / 2 + role.unitY * k or 0
	-- The small frames where the game hangs your pet (P.GAME, in its units at your frame's size): your pet right under
	-- your frame, its right end on yours, your focus under your pet the same way; your target's target their mirror
	-- under your target, its left end on your target's. Your frame and your target's on one foot (your target's is a
	-- little smaller, as the game's). Nothing stands over your frames' auras.
	local unit = pw / P.GAME.SPAN
	local sw, sh = Size("targettarget")
	local fw, fh = Size("focus")
	local ew, eh = Size("pet")
	local gap = P.GAME.PET_GAP * unit
	-- (A side bar hung under your frame and one under your target's, role.side = "hung": the small ones hang under the
	-- bars. Your frames stand where the bars were planned under them.)
	local hung = g.stand == "hung" and g.rack.rects or nil
	-- The small frames hung under yours and your target's (the game's way), or stood over them at `end`: 1 their
	-- inner ends (your right, your target's left), -1 their outer.
	local function Hang()
		local p, t = out.player, out.target
		local pb, tb = p[2] - gap, t[2] - gap
		if hung then pb, tb = hung[-1][2] - U, hung[1][2] - U end
		out.pet = { p[3] - ew, pb - eh, p[3], pb }
		out.targettarget = { t[1], tb - sh, t[1] + sw, tb }
		out.focus = { p[3] - fw, out.pet[2] - U - fh, p[3], out.pet[2] - U }
	end
	local function Over(inner)
		local p, t = out.player, out.target
		local pr, tl = inner and p[3] or p[1] + max(ew, fw), inner and t[1] or t[3] - sw
		out.pet = { pr - ew, p[4] + U, pr, p[4] + U + eh }
		out.focus = { pr - fw, out.pet[4] + U, pr, out.pet[4] + U + fh }
		out.targettarget = { tl, t[4] + U, tl + sw, t[4] + U + sh }
	end
	local chat = g.chat and g.chat.art
	-- The roof of what stands in the bottom left corner: chat's, or the meter's where it stands on chat.
	local chatTop = chat and (g.leftTop or chat[4])
	-- What stands in the bottom right corner, highest: the meter, the low map, or nothing.
	local corner = g.corner
	-- The map where it stands on the floor (low, or in its middle): what stands over the floor keeps clear of it.
	local floored = role.map ~= "west" and g.low or nil
	if hung then x = (hung[1][1] + hung[1][3]) / 2 end
	local function Lay(dy)
		if mode == "ends" then
			-- Your frames' tops level with the bars' top, the small ones hung under them; stood over them where
			-- hung ones would reach the screen's foot.
			local top = h.top - (floorTop - shownTop) - Console.LIP + dy
			-- (The frame's own top, not what rises over it: combo points and buff icons stand over the bars' top.)
			local pr, tr = Rise("player"), Rise("target")
			out.player = { -side - pw, top - ph + pr, -side, top + pr }
			out.target = { side, top - th + tr, side + tw, top + tr }
			Hang()
			if min(out.focus[2], out.targettarget[2]) < Console.CORNER then Over(not low) end
		elseif mode == "low" then
			-- On the bars' shoulders, either side of the cooldown manager; the small ones over them.
			local foot = floorTop + U + dy
			out.player = { -x - pw / 2, foot, -x + pw / 2, foot + ph }
			out.target = { x - tw / 2, foot, x + tw / 2, foot + th }
			Over(not (role.group.under or low or g.x))   -- (the group or the map between you: the small ones at your outer ends)
		elseif mode == "corner" then
			-- The top left's: you, your target right of you, the small ones hung under each.
			local top = now.height - Console.CORNER
			out.player = { column, top - ph, column + pw, top }
			out.target = { column + pw + U, top - th, column + pw + U + tw, top }
			Hang()
		elseif mode == "roofs" then
			-- You on chat's roof, your target on the meter's (chat's mirror with none), at their inner ends.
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
	-- Either side of your character, the lowest of them (your focus and your target's target, or your frames with
	-- the small ones over them) stay a gap over the bars and their racks, and over chat, the meter and a low map
	-- where they stand over them (a short screen).
	local dy = 0
	local function Short()
		local lift = 0
		-- (Hung under yours the small ones are the lowest, at your inner ends. Yours reach further out, over a wing
		-- the small ones stand clear of.)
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
	-- Your target under the minimap's column, so high the objectives would be left under their least (a short
	-- screen): your frames come down until the objectives have it, never under the gap above.
	if mode == nil and role.unitY and now.map and not hung then
		local t = out.target
		local most = Console.Column(now).foot - P.OBJECTIVES_LEAST - 3 * Console.SEAM
		if t[3] > edge - now.map.width - Console.SEAM and t[4] > most then
			dy = dy - (t[4] - most)
			Lay(dy)
			local back = Short()
			if back > 0 then Lay(dy + back) end
		end
	end

	-- Where your frames went (out.frames), and what the tracked bars and the pings stand over: the bars' top, or your
	-- frames' foot where your frames stand at the bars' ends (they keep clear of the bars by their rects).
	out.frames = mode
	local homeFloor = mode == "ends" and min(out.player[2], out.target[2]) - U or floorTop

	-- Your frames: what the group and your party stand clear of on your side. The tracked bars' home wants the place
	-- outside them (P.BarsBeside): the group gives way to it where it has the room, and your party always does.
	local frames = { out.focus, out.player, out.pet }
	local beside = c and c.barsUp and c.m and P.BarsBeside(g, c, out) or nil

	-- A roof to stand on: chat's, or the bottom right corner's (the meter's, the low map's; chat's mirror with
	-- neither). { l, r, the roof }
	local function Roof(which)
		if which == "chat" then return { max(chat[1], column), chat[3], chatTop } end
		if corner then return { corner[1], corner[3], corner[4] } end
		return { -chat[3], -chat[1], chat[4] }
	end
	-- The group: on the group column's left edge, at its own place, (the healer's) under your character over
	-- the cooldown manager, on chat's roof or the meter's, or in the top left corner (under your frames there).
	local G = role.group
	if G.under then
		-- (Its top never in your character's room, the band's give under your feet aside: its cells shorter there.)
		local b, Z = vesselTop + U, Console.CHARACTER
		local top = min(b + G.h, now.height * (Z.foot + Z.band))
		out.group = { -band / 2, b, band / 2, max(top, b + P.BAND_LEAST) }
	elseif G.left then
		local cy = now.height / 2 + G.y * k
		out.group = { column, cy - G.h / 2, column + G.w, cy + G.h / 2 }
	elseif G.over then
		-- (Under the minimap's column it stops where the objectives keep their least, never under GROUP_LEAST.)
		local roof = Roof(G.over)
		local b, tall = roof[3] + U, G.h
		if now.map and roof[2] > edge - now.map.width then
			tall = max(P.GROUP_LEAST, min(tall, Console.Column(now).foot - P.OBJECTIVES_LEAST - 3 * Console.SEAM - b))
		end
		out.group = { roof[1], b, roof[2], b + tall }
	elseif G.corner then
		local top = now.height - Console.CORNER
		if mode == "corner" then top = min(out.focus[2], out.targettarget[2]) - U end
		-- (The map in the corner: under it, and under what is docked to its foot.
		-- Never down on chat: a raid's cells are smaller in what is left.)
		local foot = top - G.h
		if role.map == "west" and g.low then
			top = min(top, g.low[2] - (now.mapStack or 0) - U)
			foot = min(max(top - G.h, (chatTop or 0) + U), top - P.GROUP_LEAST)
		end
		out.group = { column, foot, column + G.w, top }
	else
		-- (At its own place, never past the group column's left edge.)
		out.group = Centred(max(G.x * k, column + G.w / 2), now.height / 2 + G.y * k, G.w, G.h)
	end
	-- A group beside your frames gives way to them: outward (away from the middle), a gap clear of the outermost it
	-- would touch, never past the group column's left edge.
	-- At the column's edge and still on one of them (a narrow screen), or down on the bars' racks (or on what is in
	-- `more`): it rises over it.
	local function Rise(rect, mine, more)
		local beneath = {}
		for _, r in ipairs(more or {}) do beneath[#beneath + 1] = r end
		if g.rack and g.rack.rects then
			for _, side in ipairs({ -1, 1 }) do
				if g.rack.rects[side] then beneath[#beneath + 1] = g.rack.rects[side] end
			end
		end
		for _, r in ipairs(mine) do beneath[#beneath + 1] = r end
		-- (Risen a gap clear of what is under it: on it, or nearer than a gap. Looked at again while it rose: risen
		-- over one, it may stand on another.)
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
	-- A piece on a roof (`which`) where one of your frames stands on it too (a narrow screen: the wing reaches under
	-- them): it keeps to the roof's outer end, a gap clear of them, while that leaves it ROOF_LEAST wide; else it
	-- rises over them.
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
			Rise(rect, { out.player, out.target, out.pet, out.focus, out.targettarget })
		end
	end
	if G.over then
		OnRoof(out.group, G.over)
		-- A raid needs GROUP_WIDE. On a narrower roof, or what your frames leave of it, its room is that wide from the
		-- roof's outer end and rises over what it reaches there. Your party keeps the roof's own place (Party).
		local at = out.group
		if at[3] - at[1] < P.GROUP_WIDE then
			-- (Your party's from here on, so what is laid next keeps clear of both.)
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
			Rise(at, { out.player, out.target, out.pet, out.focus, out.targettarget },
				{ { h.left, h.bottom, h.right, h.top }, box and { box[1], box[2], box[3], vesselTop } or nil })
			-- (A low screen: risen that far it stops at the screen's top. Forty still fit under it.)
			at[4] = min(at[4], now.height - Console.CORNER)
		end
	elseif not (G.under or G.corner) then
		local g2 = out.group
		for _, r in ipairs(frames) do
			if Hits(r, g2) then
				local shift = (g2[3] + U) - r[1]
				if g2[1] - shift < column then shift = g2[1] - column end
				g2[1], g2[3] = g2[1] - shift, g2[3] - shift
			end
		end
		-- Past the bars' place too, when that keeps it inside the column's edge (else the bars go elsewhere).
		if beside and Hits(beside, g2) then
			local shift = (g2[3] + U) - beside[1]
			if g2[1] - shift >= column then g2[1], g2[3] = g2[1] - shift, g2[3] - shift end
		end
		-- (On a low screen chat reaches up under it: over chat, and the meter where it stands on that side.)
		Rise(g2, frames, { g.chat and g.chat.art, g.leftTop and g.meter.art or nil })
		-- (A low screen: risen that far it stops at the screen's top, a raid's cells smaller in what is left.)
		g2[4] = min(g2[4], now.height - Console.CORNER)
	end

	-- The tracked bars' home: outside your frame if it is clear, else the next place (P.BarsHome). It keeps room for
	-- every bar you track (c.barsUp), so a class tracking many never spills. Laid once the threat meter is (below).
	local function Bars()
		if not (c and c.barsUp and c.m) then return end
		out.bars, out.barsRows, out.barsGrow = P.BarsHome(g, now, c, out, homeFloor, vesselTop)
	end

	-- Your party (ShyFrames' own cells; a raid, and the game's party frames, keep the group's place). A column
	-- (the role gives it a width of its own, `near`) stands a side's gap outside the outermost of your frames,
	-- hung from the top of the highest of them (as the tank's threat meter hangs from the top of your target's,
	-- the other side): the four you play with stand by you however wide the screen is, in cells no wider than
	-- your small frames: at the edge and as wide as the group they would be far away and too wide. Never past the
	-- group column's edge; on one of your frames there (a narrow screen), or down on chat or the bars' racks, it
	-- rises over it. A row under your character stands on the cooldown manager (`row`, above).
	-- (Laid after the bars, which it steps out past; a row that gave way to a column, before them.)
	--
	-- A column is never wider than COLUMN_WIDE, wherever its place is: as wide as a raid's room its cells would be
	-- twice your own frame. The room stays the raid's. Your party is a strip of it from its top, as tall as its
	-- cells: at the screen's edge side where the room stands at the edge (a roof, a corner, the group's column), else
	-- the side nearest the middle, where your frames are; the other side where that one's would stand on one of your
	-- frames or the tracked bars (taller than the place on a short screen, it reaches down past it).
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
	-- A column `near` wide beside your frames, hung from the top of the highest of them.
	local function Near()
		local mine = { out.focus, out.player, out.pet, out.bars }
		local outer, top = math.huge, -math.huge
		for _, r in pairs(mine) do outer, top = min(outer, r[1]), max(top, r[4]) end
		local l = max(column, outer - P.SIDE_GAP - G.near)
		local _, tall = Size("column")
		local at = { l, top - tall, l + G.near, top }
		Rise(at, mine, { g.chat and g.chat.art, g.leftTop and g.meter.art or nil })
		-- (A low screen: risen that far it stops at the screen's top, its cells shorter.)
		at[4] = min(at[4], now.height - Console.CORNER)
		return at
	end
	local function Party()
		out.partyAt = out.onRoof or out.group
		if row then
			out.partyAt, out.partyLow = row, true
			-- (A column or a grid you pick stands at the group's place, away from your character: `partyColumn`. The
			-- group's place under you is the raid's band: by your frames then.)
			if not now.partyOurs then
				out.partyColumn = (G.under and G.near) and Near() or Strip(out.onRoof or out.group)
			end
		elseif G.over and out.party == "row" and not now.partyOurs then
			-- (A row on the roof: as wide as the roof, one cell tall, at the group's foot. A raid takes the whole place.
			-- A row of cells wider than the roof (a narrow screen, the healing grid's five) is a column there instead.)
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
		-- (The game's own party frames keep the group's place: they come at a size of their own.)
		local at = out.partyAt
		if out.party == "column" and not now.partyOurs and at[3] - at[1] > P.COLUMN_WIDE + 0.5 then out.partyAt = Strip(at) end
	end

	-- The threat meter: under the frame it hangs from, or beside your target, as many rows as the role asks and as
	-- fit over what stands under it (the bars, their racks, the damage meter, chat, the group); with not even
	-- THREAT_LEAST rows' room under the frame, beside your target instead.
	if piece then
		local T = role.threat
		local want = min(T.rows, piece.rows or T.rows)
		local under = { { h.left, h.bottom, h.right, h.top }, g.chat and g.chat.art, g.meter and g.meter.art, out.group,
			out.partyAt, g.low }
		for _, side in ipairs({ -1, 1 }) do
			if g.rack and g.rack.rects and g.rack.rects[side] then under[#under + 1] = g.rack.rects[side] end
		end
		-- The most rows that fit hanging from `top` at `l`, down to whatever stands under it.
		-- (What reaches up past `top` there, a meter on a low map, leaves it no room at all.)
		local function Rows(l, top)
			local floorAt = 0
			for _, r in pairs(under) do
				if r and r[1] < l + T.w + U and r[3] > l - U and r[2] < top then floorAt = max(floorAt, min(r[4], top) + U) end
			end
			return min(want, math.floor((top - floorAt - piece.head) / piece.row))
		end
		-- Kept a corner's inset inside the screen's right edge, and a seam clear of the minimap column hanging down it
		-- (the guide and the objectives keep their room); moved in that far, it hangs under every frame it now stands
		-- under.
		local edge = edge
		if now.map then edge = min(edge, edge - now.map.width - Console.SEAM) end
		local least = piece.head + P.THREAT_LEAST * piece.row
		local function OnScreen(l, top)
			l = min(l, edge - T.w)
			for _, key in ipairs({ "targettarget", "target", "focus", "player", "pet" }) do
				local r = out[key]
				if r[1] < l + T.w + U and r[3] > l - U and r[2] - U < top and r[4] > top - least then top = r[2] - U end
			end
			return l, top
		end
		-- Where it may hang, in order: under its frame, flush with its border's inner end as your focus is under your
		-- pet (the right side one column); beside your target (when the screen has room); under your target. The first
		-- with THREAT_LEAST rows' room wins.
		local tries = {}
		if T.over == "chat" or T.over == "meter" then
			-- Standing on that roof at its width, growing up: fewer rows where the minimap column over it would be
			-- left under its least (as on the damage meter in a classic layout, P.Threat).
			-- (Not even THREAT_LEAST rows there, a short screen with a tall stack under it: by your target instead.)
			local roof = Roof(T.over)
			local b, rows = roof[3] + U, want
			if now.map and now.column and roof[2] > edge - now.map.width then
				local room = Console.Column(now).foot - Console.SEAM - P.OBJECTIVES_LEAST - 2 * Console.SEAM - b
				rows = min(rows, math.floor((room - piece.head) / piece.row))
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
			-- (Beside your target clear of your target's target too, wherever that stands.)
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
		-- No room under any of them (a short screen, your frames close over the bars): it stands over your target
		-- and the frames over it, a gap above the highest.
		if not out.threat then
			local tops = TopRects(now, {})
			-- Its foot a gap over the frames under `l`, its roof under the screen's top and the column down from the
			-- top's middle there (a low screen).
			local function Span(l)
				local b = out.target[4]
				for _, key in ipairs({ "targettarget", "target", "focus", "player" }) do
					local r = out[key]
					if r[1] < l + T.w + U and r[3] > l - U then b = max(b, r[4]) end
				end
				local art = g.meter and g.meter.art   -- (and over the damage meter, where it reaches in beside them)
				if art and art[1] < l + T.w + U and art[3] > l - U then b = max(b, art[4]) end
				-- (And over your party's row under you, where that reaches over your target.)
				if row and row[1] < l + T.w + U and row[3] > l - U then b = max(b, row[4]) end
				b = b + U
				local roof = now.height - Console.CORNER
				for _, r in ipairs(tops) do
					if r[1] < l + T.w + U and r[3] > l - U and r[2] > b then roof = min(roof, r[2] - Console.SEAM) end
				end
				return b, roof
			end
			local l = min(out.target[1], edge - T.w)
			-- (Your party's row over its inner end: flush with your target's outer end, clear of the row if it can be.)
			if row and row[3] > l - U and row[3] + U <= out.target[3] - T.w then l = min(out.target[3], edge) - T.w end
			local b, roof = Span(l)
			-- (Too little room under the top's pieces: a step out past them, where the screen has it.)
			if roof - b < least then
				for _, r in ipairs(tops) do
					local aside = r[3] + U
					if aside > l and aside + T.w <= edge then
						local b2, roof2 = Span(aside)
						if roof2 - b2 >= least then l, b, roof = aside, b2, roof2 break end
					end
				end
			end
			-- (Under the armor stand's home it leaves the stand room to step up over it, under the debuffs.)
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

	-- (A row that gave way to a column stands at the group's place before the tracked bars find theirs, clear of it.
	-- A column by your frames steps out past the bars: after them.)
	if G.low and out.party == "column" then
		Party()
		Bars()
	else
		out.partyAt = out.partyAt or row   -- (a row under you is where it is already: the tracked bars keep clear of it)
		Bars()
		Party()
	end
	-- The pings and markers (`strip`, their block's { w, h }), by your target's frames: they act on your target.
	if strip then out.strip, out.stripGrow = P.StripHome(g, now, c, out, strip, homeFloor, vesselTop) end
	return out
end

-- The last few plans by role, kept: a pass asks for the same one many times (every piece it stands reads it), and so
-- does the next while the console's plans are kept (Layout.lua). One is the same while its plans are the same tables,
-- kept as they were (Layout.KeptAt), and the threat meter's piece and the strip measure the same. Nobody writes into
-- one. A plan not kept is planned each time.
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

-- The cooldown manager's foot at rest. A cast or a swing opens a row under it: what stands beside it stays put.
function P.PlateFoot(c) return c.restFoot or c.rects.box[2] end
-- Its plate with that row open, as { l, b, r, t }: the room to keep clear, the same in a fight and out of one.
local function PlateRoom(c)
	local box = c.rects.box
	return { box[1], min(box[2], c.low or box[2]), box[3], box[4] }
end

-- What a layout by role keeps its pieces clear of: the bars and their racks, the cooldown manager, the group's place
-- and your party's (at their full size), the threat meter, chat, the meter, every unit frame and what is in `more`.
local function RoleClear(g, c, out, more)
	local h = g.housing
	local clear = { { h.left, h.bottom, h.right, h.top } }
	for _, r in ipairs({ out.player or false, out.pet or false, out.focus or false, out.target or false,
		out.targettarget or false, out.group or false, out.partyAt ~= out.group and out.partyAt or false,
		c and c.rects and c.rects.box and PlateRoom(c) or false, out.threat or false, g.chat and g.chat.art or false,
		g.meter and g.meter.art or false, g.low or false, g.rack and g.rack.rects and g.rack.rects[-1] or false,
		g.rack and g.rack.rects and g.rack.rects[1] or false, g.second and g.second.art or false,
		c and c.bare and c.rects.stances or false }) do
		if r then clear[#clear + 1] = r end
	end
	for _, r in ipairs(more or {}) do clear[#clear + 1] = r end
	return clear
end

-- The first try with room for every row of a piece `w` wide (`Tall(n)` tall with n rows, `want` rows), else the one
-- with the most (never under one row); { l, b, r, t }, the rows, and which way it grows. A try is { left edge,
-- the edge it keeps, "down" (hung from that top edge) or "up" (standing on that foot) }. Room is `gap` (a unit
-- gap unless given) clear of each rect in `clear`, over `floorTop` and inside the screen's edges.
local function Pick(now, w, Tall, want, tries, clear, floorTop, gap)
	local U = gap or P.UNIT_GAP
	local edge = now.screen / 2 - Console.CORNER
	local HAIR = 0.5   -- a place a gap from a frame, worked out from the frame's own edge, is a gap from it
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

-- Where the tracked bars live in a layout by role: the home { l, b, r, t }, how many rows it holds, and which way
-- they grow ("down" from its top edge, "up" from its foot). Laid before the group and your party, which give way
-- to it (P.Role). Tried in order: beside your frames outward, standing on your frame's foot and growing up;
-- standing a gap over your frame, flush with its outer end (the pings and markers stand so over your target:
-- P.StripHome); under your frames, flush with your frame's left edge, hung from a gap under them; over them slid
-- in clear of the group; over your target's; over the cooldown manager.
-- (Each bars' home keeps the padding the housing will: more inside a thick frame, Console.BarsPad.)
local function BarsTall(c, n)
	local m = c.m
	return n * (m.barH + m.barGap) - m.barGap + 2 * Console.BarsPad(c, c.ppu or 1)
end

-- The tracked bars' place beside your frames outward, its foot level with your frame's bars, with room for every
-- bar you track: { l, b, r, t }. As wide as the threat meter, never wider than your frame.
function P.BarsBeside(g, c, out)
	local p = out.player
	local bw = min(g.role.threat.w, p[3] - p[1])
	local left = min(p[1], out.pet[1], out.focus[1])
	local l = left - P.SIDE_GAP - bw
	local foot = p[2] + (out.housed or 0)
	return { l, foot, l + bw, foot + BarsTall(c, max(1, c.barsUp)) }
end

function P.BarsHome(g, now, c, out, floorTop, vesselTop)
	local U, m = P.UNIT_GAP, c.m
	local function Tall(n) return BarsTall(c, n) end
	local p, t = out.player, out.target
	local bw = min(g.role.threat.w, p[3] - p[1])
	local foot, high = math.huge, -math.huge
	for _, r in ipairs({ out.player, out.pet, out.focus }) do
		foot, high = min(foot, r[2]), max(high, r[4])
	end
	local beside = P.BarsBeside(g, c, out)
	local tries = {
		{ beside[1], beside[2], "up" },
		{ p[1], high + U, "up" },
		{ p[1], foot - U, "down" },
	}
	for _, G in ipairs({ out.group or false, out.partyAt ~= out.group and out.partyAt or false }) do
		-- (Still by your frames where the group ends past them: within a home's width of their inner end.)
		if G and G[3] + U > p[1] and G[3] + U < p[3] + bw and G[1] < p[1] then
			tries[#tries + 1] = { G[3] + U, high + U, "up" }
		end
	end
	tries[#tries + 1] = { t[3] - bw, max(t[4], out.targettarget[4]) + U, "up" }
	-- (Flush with your target's inner edge where its outer reaches toward the meter.)
	tries[#tries + 1] = { t[1], max(t[4], out.targettarget[4]) + U, "up" }
	-- Beside your frames inward, on your frame's foot (you at the screen's edge); beside your target outward, hung
	-- from its top (your frames in the top left corner).
	tries[#tries + 1] = { max(p[3], out.pet[3], out.focus[3]) + P.SIDE_GAP, beside[2], "up" }
	-- (Before that, over your party, flush with its inner end: still on your side.)
	for _, G in ipairs({ out.partyAt or false, out.group ~= out.partyAt and out.group or false }) do
		if G and G[3] < p[3] then tries[#tries + 1] = { G[3] - bw, max(high, G[4]) + U, "up" } end
	end
	tries[#tries + 1] = { max(t[3], out.targettarget[3]) + P.SIDE_GAP, t[4], "down" }
	-- (Over the cooldown manager: over the slot its extra ability comes up in, where that stands over it.)
	local L = ns.Layout
	local extra = L.Over(c, nil, L.TopFloor(now)).button
	tries[#tries + 1] = { -bw / 2, max(vesselTop, extra[4]) + U, "up" }
	-- (Clear of the column down from the top's middle too: your frames in the top left reach toward it. And of the
	-- extra ability's slot: it comes and goes. And of the armor stand's home beside the map.)
	local more = TopRects(now, { extra })
	local stand = now.map and P.StandSize()
	if stand then more[#more + 1] = { P.StandHome(now, stand[1], stand[2]) } end
	return Pick(now, bw, Tall, max(1, c.barsUp), tries, RoleClear(g, c, out, more), floorTop)
end

-- The tracked bars' tries round the cooldown manager's plate, on their side (c.barsSide) and then the other: a seam
-- off it, on its foot at rest; over it, flush with its outer end, a seam over its extra ability's slot. Each grows up.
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

-- What stands round the cooldown manager's plate: the plate, the slot its extra ability comes up in (Layout.Over),
-- the column down from the top's middle, and the pings and markers a seam off its other side (Arrange.lua's
-- StripAt). And the foot of a place over the plate and its slot.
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

-- The tracked bars' home in a classic layout, { l, b, r, t }: a bar wide, with room for every bar you track
-- (c.barsUp), growing up. A seam clear of the bars and their racks, chat, the meter, the threat meter, your frames
-- and the party's row, the cooldown manager and its extra ability's slot, the armor stand and the minimap column.
-- Tried on their side first: a seam over the small frames there, flush with their inner end (over the threat meter
-- or the wing where either reaches over them), or beside the plate a seam over them where they reach under it; then
-- round the plate (RoundPlate).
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
	-- (What stands down from the screen's top middle, as in a layout by role.)
	for _, r in ipairs(TopRects(now, {})) do Add(r) end
	-- Over the small frames on a side, flush with their inner end.
	local function Small(tries, right)
		local small = P.Small(g, now, right and "right" or "left")
		if not small then return end
		local l = right and small[1] or small[3] - w
		local foot = small[4]
		for _, r in ipairs({ threat or false, right and g.meter and g.meter.art or (not right and g.chat and g.chat.art) or false }) do
			if r and r[1] < l + w and r[3] > l then foot = max(foot, r[4]) end
		end
		tries[#tries + 1] = { l, foot + SEAM, "up" }
		-- (Beside the plate, a seam over them where they reach under that place: a narrow screen.)
		local box = c.rects.box
		local bl = right and box[3] + SEAM or box[1] - SEAM - w
		if small[1] < bl + w + SEAM and small[3] > bl - SEAM and small[4] + SEAM > P.PlateFoot(c) then
			tries[#tries + 1] = { bl, small[4] + SEAM, "up" }
		end
	end
	local tries = RoundPlate(c, w, over, Small)
	-- Last, where your party's column stands over the left small frames: over them, a seam inside the column.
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

-- The tracked bars' home over the game's own layout (the cooldown manager's plate alone on it): as in a classic
-- layout, round the plate, a seam clear of the game's bars and the frames that stand there (`frames`, Layout's
-- now.gameFrames: your frames, the small ones and chat, as the game has them).
function P.AloneBars(now, c)
	local m = c.m
	local w = m.barW + 2 * Console.BarsPad(c, c.ppu or 1)
	local clear, over = OverPlate(c, now)
	for _, r in ipairs(now.gameFrames or {}) do clear[#clear + 1] = r end
	local function Tall(n) return BarsTall(c, n) end
	local tries = RoundPlate(c, w, over)
	-- (On the gamepad the plate stands under your character: both sides of the plate before any place over it.)
	if now.gamePad then tries[2], tries[3] = tries[3], tries[2] end
	-- (First beside your frame, on its foot: a place nothing in a fight moves. Toward the screen's middle with keys
	-- and mouse. On the gamepad its bars stand there, so toward the edge, as a layout by role has it: P.BarsBeside.)
	local p = now.gamePlayer
	if p then
		local left = (p[1] + p[3]) / 2 < 0
		local inner = left and p[3] + P.SIDE_GAP or p[1] - P.SIDE_GAP - w
		local outer = left and p[1] - P.SIDE_GAP - w or p[3] + P.SIDE_GAP
		table.insert(tries, 1, { now.gamePad and outer or inner, p[2], "up" })
		-- (On the gamepad with no room there, as on a 16:9 screen: over your frame, flush with its outer end, past the
		-- room your buffs take over it.)
		if now.gamePad then
			local mine = (now.units or P.UNITS).player
			local rise = mine and mine[4] or 0
			table.insert(tries, 2, { left and p[1] or p[3] - w, p[4] + rise + P.UNIT_GAP, "up" })
		end
	end
	-- (The gamepad's bars are a block to keep clear of, not a floor across the screen: your frame stands beside them.)
	local floorTop = now.gameBars or 0
	if now.gamePad then
		clear[#clear + 1] = now.gamePad
		floorTop = 0
	end
	return (Pick(now, w, Tall, max(1, c.barsUp), tries, clear, floorTop, Console.SEAM))
end

-- Where the pings and markers stand in a layout by role (`size` their block's { w, h }): by your target's frames,
-- since they act on your target. Tried in order: standing a gap over the highest of what is over your target (the
-- threat meter, where it stands there), flush with your target's outer edge; then flush with your target's target's; hung a gap under your target's target, where your focus hangs on your side; beside them
-- outward, hung from your target's top; hung a gap under your target's; over the cooldown manager. Clear of
-- everything P.BarsHome keeps clear of, and the bars.
function P.StripHome(g, now, c, out, size, floorTop, vesselTop)
	local U, w, h = P.UNIT_GAP, size[1], size[2]
	local t, tt = out.target, out.targettarget
	-- A gap over the highest of your target's frames, the threat meter and the tracked bars under a block at `l`.
	local function Over(l)
		local top = t[4]
		for _, r in ipairs({ t, tt, out.threat or false, out.bars or false }) do
			if r and r[1] < l + w + U and r[3] > l - U then top = max(top, r[4]) end
		end
		return top + U
	end
	local low = out.focus
	local tries = {
		{ t[3] - w, Over(t[3] - w), "up" },
		{ tt[3] - w, Over(tt[3] - w), "up" },
		{ -(low[1] + low[3]) / 2 - w / 2, low[4], "down" },
		{ max(t[3], tt[3]) + P.SIDE_GAP, t[4], "down" },
		{ t[3] - w, t[2] - U, "down" },
	}
	-- Past the tracked bars where they took the place beside your target (your frames in the top left corner).
	local bars = out.bars
	if bars and bars[1] >= t[3] then tries[#tries + 1] = { bars[3] + P.SIDE_GAP, t[4], "down" } end
	-- No room by your target (a narrow screen): over your own frames, flush with your frame's left, over the
	-- tracked bars where they stand there.
	local p, high = out.player, out.player[4]
	for _, r in ipairs({ out.pet, out.focus, bars or false }) do
		if r and r[1] < p[1] + w + U and r[3] > p[1] - U then high = max(high, r[4]) end
	end
	tries[#tries + 1] = { p[1], high + U, "up" }
	tries[#tries + 1] = { -w / 2, vesselTop + U, "up" }
	local rect, _, grow = Pick(now, w, function() return h end, 1, tries, RoleClear(g, c, out, { out.bars }), floorTop)
	return rect, grow
end

-- Where the damage meter would stand in a classic layout with none: chat's mirror, never wider than a meter gets.
function P.MeterRoom(g, now)
	local chat = g.chat.art
	local most = now.limits and now.limits.meterWidth and now.limits.meterWidth[2]
	local w = min(chat[3] - chat[1], most or math.huge)
	return { -chat[1] - w, chat[2], -chat[1], chat[4] }
end

-- The threat meter in a classic layout: a meter window standing on the damage meter at its width, its foot a seam
-- over the meter's top (where the stack over chat starts, its mirror), growing up as far as its rows go; with the
-- meter off it keeps that place (P.MeterRoom). Its rows are the piece's, fewer where the minimap column
-- over it would be left under OBJECTIVES_LEAST. Returns l, b, r, t, rows.
P.OBJECTIVES_LEAST = 120   -- the least the objectives keep under the menu's tray (Arrange.lua's TRACKER_MIN)
P.THREAT_LEAST = 2         -- the threat meter never shows fewer rows than this
-- Fewer rows under the armor stand too (stand: its size, { w, h }; ShySkin's box's when not given), where it
-- stands over the meter; never under the least: then the stand steps aside (P.Stand).
function P.Threat(g, now, piece, stand)
	stand = stand or P.StandSize()
	local scale = piece.scale or 1
	local art = g.meter and g.meter.art or P.MeterRoom(g, now)
	local r, w = art[3], art[3] - art[1]
	local b = P.StackFloor(g, now)
	local rows = piece.rows or P.THREAT_LEAST
	if now.map and now.column then
		-- Where the column would stand over it: under the map and the rows' tray, with the objectives' least.
		local mapLeft = now.screen / 2 - Console.CORNER - now.map.width
		if r - w < now.screen / 2 - Console.CORNER and r > mapLeft then
			local room = Console.Column(now).foot - Console.SEAM - P.OBJECTIVES_LEAST - 2 * Console.SEAM - b
			local fit = math.floor((room / scale - piece.head) / piece.row)
			rows = max(P.THREAT_LEAST, min(rows, fit))
		end
		if stand then
			local sl, sb, sr = P.StandHome(now, stand[1], stand[2])
			if r - w < sr and r > sl then
				local fit = math.floor(((sb - 2 * Console.SEAM - b) / scale - piece.head) / piece.row)
				if fit >= P.THREAT_LEAST then rows = min(rows, fit) end
			end
		end
	end
	local tall = (piece.head + rows * piece.row) * scale
	-- A crowded screen: the small frames on the meter's roof leave it no room under the map even at its least. It
	-- stands on the meter's top beside your target's target instead, narrower. (The console's wings: their roof.)
	local line = g.line or g.wingTop
	if now.map and line then
		local mapLeft = now.screen / 2 - Console.CORNER - now.map.width
		local mapFoot = now.height - Console.CORNER - now.map.height
		local small = P.Small(g, now, "right")
		if r > mapLeft and b + tall > mapFoot - 2 * Console.SEAM and small and small[2] >= line then
			local low = line + Console.SEAM
			return max(r - w, small[3] + Console.SEAM), low, r, low + tall, rows
		end
	end
	return r - w, b, r, b + tall, rows
end

-- The minimap column's foot, raised clear of the threat meter where the meter stands under the column (in the
-- corner layouts the meter is the bottom right corner, under it). l, r: the column's sides, from the screen's middle.
-- By role (c: the cockpit's plan, the fight's), it stops over whatever of the role stands under it: your frames, the
-- small ones, the group, the threat meter and the tracked bars. On a narrow screen they reach under the column, and
-- the guide and the objectives are the windows that can give way.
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

-- The top left column's top as an offset from the screen's top: the corner, or under what a layout by role stands
-- there (your frames, the map, and your group while `grouped`).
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

	-- The wings
	Rect("chat", g.chat.art, { label = "Chat" })
	if g.second then Rect("chat", g.second.art, { label = "Chat window" }) end
	if g.meter then Rect("meter", g.meter.art, { label = "Damage meter" }) end

	-- The housing and its rows of buttons
	local h = g.housing
	Add("housing", h.left, h.bottom, h.right, h.top, { label = "Action bars" })
	for _, bar in ipairs(g.stacked) do
		for i = 0, Console.BUTTONS - 1 do
			local l = (g.x or 0) - g.width / 2 + i * g.pitch
			Add("button", l, g.rows[bar], l + g.button, g.rows[bar] + g.button)
		end
	end

	-- The racks, with their buttons
	local rack = g.rack
	local size = Console.BUTTON * rack.percent / 100
	local step = size + Console.SPACING * rack.percent / 100
	-- A side's bar in the rack `r`: its buttons, from its own foot up.
	local function Buttons(r, of)
		local foot = rack.slots[of][2]
		for column = 0, rack.columns - 1 do
			for row = 0, rack.rows - 1 do
				local l, b = r[1] + Console.PAD + column * step, foot + row * step
				Add("button", l, b, l + size, b + size)
			end
		end
	end
	for _, side in ipairs({ -1, 1 }) do
		local r = rack.rects[side]
		if r then
			Add("rack", r[1], r[2], r[3], r[4], { label = rack.joined and "Side bars" or "Side bar" })
			Buttons(r, side)
			-- (One block holds the other side's bar too, a row over this one.)
			if rack.joined then Buttons(r, -side) end
			-- The rack's drawer, out: its pull astride the seam beside it, as tall as the dock; the rack tucks
			-- toward it (`side`: the edge of the drawer the pull is on).
			local grip, faces = Console.Grip(g, side)
			Rect("pull", grip, { side = faces or (side > 0 and "left" or "right") })
		end
	end

	-- The XP and reputation bars under the floor: as wide as the main housing, at the top of their room, a seam
	-- over its foot (ShyXP's Under.lua stands them so).
	-- (ShyXP says what stands there: its bars, or only its line of small facts, which is no bar to fill.)
	if now.under > 0 then
		local foot = g.xp or 0
		local xp, label, bars = Shy.addons.XP, "XP bar", true
		if xp and xp.UnderLabel then
			local said, has = xp:UnderLabel()
			if said then label, bars = said, has end
		end
		Add("xp", g.span.left, foot + SEAM, g.span.right, foot + now.under, { label = label, share = bars and P.XP_FILL or 0 })
	end
	-- The pet deck: the housing's make round its ten buttons, the bars' own. Under that in the bars' middle, or
	-- over the housing's right end (Console.Build's g.pet).
	do
		local row = Console.PET.row
		local left = g.pet.left + Console.PAD
		Rect("deck", { g.pet.left, g.pet.bottom, g.pet.right, g.pet.top }, { label = "Pet bar" })
		Add("petbar", left, g.petRow, left + row.width, g.petRow + row.button, { cells = Console.PET.count, faint = true })
	end

	-- By role: your frames round your character, the group where the role wants it, the threat meter by your target.
	local role = P.Role(g, now, c, s.threat)
	if role then
		-- (One outline round them all while they stand either side of your character, else one a side.)
		local function Round(keys)
			local l, b, r, t = math.huge, math.huge, -math.huge, -math.huge
			for _, key in ipairs(keys) do
				local q = role[key]
				l, b, r, t = min(l, q[1]), min(b, q[2]), max(r, q[3]), max(t, q[4])
			end
			Add("plates", l, b, r, t, { label = "Unit frames", group = true })
		end
		local mode = g.role.frames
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
		-- ShyFrames' healing grid: you and the party's four, each cell its own size (now.units.cell), a row
		-- centred along the group's foot or a column down from its top.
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
		-- Classic: a meter window standing on the damage meter (P.Threat)
		local l, b, r, t = P.Threat(g, now, s.threat, s.stand and { s.stand.width, s.stand.height })
		Add("threat", l, b, r, t, { label = "Threat meter", piece = s.threat, faint = true })
	end

	-- ShyFrames' plates, the small frames and the party's row (where it stands while you're in a group)
	if now.plates > 0 and not role then
		local p = P.Plates(g, now)
		Add("plates", h.left, p.foot, h.right, p.top, { label = "Unit frames", group = true })
		Add("plate", h.left, p.foot, 0, p.top, { color = "health" })
		Add("plate", 0, p.foot, h.right, p.top, { color = "bad" })
		Rect("small", p.focus, { color = "mana" })
		Rect("small", p.pet, { color = "health", unit = "pet" })
		Rect("small", p.tot, { color = "bad" })
	end
	-- Your party in a classic layout (ShyFrames' own): a column at the left edge, or the healing grid's row in the
	-- middle, each cell its own size.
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

	-- The cockpit (drawn by Picker.lua; here its labelled outlines)
	if c then
		for _, def in ipairs(P.COCKPIT) do
			Rect(def[3], c.rects[def[1]], { label = def[2], group = true, accent = def[4] })
		end
		-- Over it: the slot an extra ability comes up in (Layout.Over), and Request Stop on a flight. Each comes and goes.
		-- (Clear of the column down from the top's middle, as far as its pieces reach: Layout.TopFloor's, from `top`.)
		local ceiling
		for _, piece in ipairs(s.top or {}) do
			local foot = H - piece.y - piece.height
			ceiling = ceiling and min(ceiling, foot) or foot
		end
		Rect("extra", ns.Layout.Over(c, nil, ceiling).button, { label = "Extra ability, Request Stop", faint = true })
	end

	-- The system column: the minimap, the buffs left of it, the rows under it, the guide and the objectives
	local mapLeft, mapRight = half - CORNER - now.map.width, half - CORNER
	local mapFoot, mapTop = H - CORNER - now.map.height, H - CORNER
	-- (Low, it has the bottom right corner; the column keeps the top right, under your target where that leads it.)
	if g.low then
		Add("map", g.low[1], g.low[2], g.low[3], g.low[4], { label = "Minimap" })
	else
		Add("map", mapLeft, mapFoot, mapRight, mapTop, { label = "Minimap" })
	end
	local AURA, CELL, FOLD, GAP = P.AURA, P.CELL, P.FOLD, P.AURA_GAP
	local right, top = mapLeft - SEAM, H - CORNER
	-- (Rows cut short and wrapped down where the column down from the top's middle stands nearer: P.AuraRows.)
	local across, rows = P.AuraRows(now)
	Add("buffs", right - across * (AURA + GAP) - FOLD, top - rows * CELL, right, top, { label = "Buffs", group = true })
	for i = 1, P.BUFFS do
		local row, col = math.floor((i - 1) / across), (i - 1) % across
		local r = right - FOLD - col * (AURA + GAP)
		Add("buff", r - AURA, top - row * CELL - AURA, r, top - row * CELL)
	end
	local dtop = top - rows * CELL
	Add("debuffs", right - FOLD - P.DEBUFFS * (AURA + GAP), dtop - CELL, right - FOLD, dtop, { label = "Debuffs", group = true })
	for i = 1, P.DEBUFFS do
		local r = right - FOLD - (i - 1) * (AURA + GAP)
		Add("debuff", r - AURA, dtop - AURA, r, dtop)
	end
	-- Under the map: the guide, then the rows under it (Arrange.lua hangs them there), then the objectives down to
	-- the console, stopping over the threat meter where that stands on the damage meter under them; with no guide
	-- docked, the rows hang under the map as the layout has them.
	local roof = P.ColumnClear(g, now, s.threat, P.ColumnFloor(g, now), mapLeft, mapRight, c)
	local docked = s.deck and s.arrange
	local deckFoot
	if docked then
		local y = mapFoot - SEAM
		deckFoot = max(roof, y - P.GUIDE)
		Add("guide", mapLeft, deckFoot, mapRight, y, { label = "Guide", group = true })
		Add("guide", mapLeft, deckFoot, mapRight, y)
	end
	local column = Console.Column(now, deckFoot, s.arrange and true or false)
	-- The menu's drawer: its pull, and (unless it is tucked: they slide down out of the pull) the rows under it.
	if column.pull then Rect("pull", column.pull, { label = "Menu", side = "top" }) end
	if not (column.pull and now.tucked) then
		Rect("tray", column.tray)
		Rect("menu", column.menu, { label = "Micro menu", cells = P.MENU_CELLS })
		Rect("bags", column.bags, { label = "Bags", cells = P.BAG_TILES, fromRight = true })
	end
	local y = column.foot - SEAM
	Add("column", mapLeft, roof, mapRight, y, { label = "Objectives", group = true })
	if y - P.OBJECTIVES_DRAWN > roof then Add("objectives", mapLeft, max(roof, y - P.OBJECTIVES), mapRight, y) end

	-- A farming session (ShyFarm) in the top left's corner, where how to play stands (that goes under it while it
	-- shows: Arrange.lua); it comes and goes.
	if s.farm then
		local k = s.farm.scale or 1
		-- (Under your group's place by role, as the list draws the group; under a classic raid's rows.)
		local t = H + P.CornerTop(g, now, c, true)
		if now.raiding and now.raid and not role then t = min(t, H - CORNER - P.RAID_ROWS * now.raid.h - SEAM) end
		local l = -half + P.TOP_LEFT.x
		Add("farm", l, t - s.farm.height * k, l + s.farm.width * k, t, { label = "Farming", piece = s.farm, faint = true })
	end

	-- The armor stand beside the column's head (P.Stand), drawn by its own picture; it comes and goes.
	if s.stand then
		local l, b, r, t = P.Stand(now, s.stand.width, s.stand.height, g, s.threat, c)
		Add("stand", l, b, r, t, { label = "Armor stand", piece = s.stand, faint = true })
	end

	-- The raid frames in the top left corner, past the raid manager's folded tab, five to a row, the groups
	-- stacked (by role they stand where the role has them, above).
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

	-- The column down from the top's middle (Shy.Top's plan): the death recap's line, the way back to the
	-- graveyard, the waypoint arrow, the zone's name, each in its place.
	for _, piece in ipairs(s.top or {}) do
		Add("top", -piece.width / 2, H - piece.y - piece.height, piece.width / 2, H - piece.y, { piece = piece })
	end
	return list
end

-- Whether a planned layout is tight on its screen: "quests" where the guide, or the objectives with no guide docked,
-- get less than their least height; "pieces" where two pieces that are always there overlap. nil: it fits well.
-- list: P.List's.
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
		-- (Outlines round other pieces are left out. The tracked bars and the cooldown manager are listed as outlines.)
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

-- Loot: where the loot window and the loot rolls stand. Beside your character's room (Console.Character), where the
-- eye is: the rolls right of it, the loot window left, each as near the room's side and its middle height as it can
-- stand clear of every piece the plan lists (P.List), a seam off. The rolls stand on their foot and grow up, a row a
-- roll (all of them where they fit, else as many as do, the loot window keeping a home before a row more does); the
-- loot window hangs from its top, and only where nothing else is left may it stand over what shows only at times
-- (the threat meter, a farming session). A side with no room sends a piece to the other; one with no room at all
-- gets nil (the game's own place).
--   P.Loot(g, now, c, s, rolls, loot) -> { rolls = { l, b, r, t }, rows = n, loot = { l, b, r, t } }
--     rolls   { width, pitch (a row's height, its seam included), rows }, or nil
--     loot    { width, height }, or nil
--   c, s as P.List's. Kept while the plan, the cockpit and the sizes are the same.
-- step: how far apart the places tried stand. skip: kinds a larger piece already covers (a housing's buttons, the
-- buff row's icons, the pet bar in its deck), and the outline round the unit frames, which takes in the room itself.
-- least: the rows the rolls keep for the loot window's sake; under that the window goes to the game's own place.
P.LOOT = { step = 8, fine = 2, least = 2, skip = { button = true, plates = true, buff = true, debuff = true, petbar = true } }
local Loot = { list = {}, band = {}, out = {}, SIDES = { 1, -1 } }

-- Whether l, b, r, t stands a seam clear of the first n rects in `list` and of `also`.
function Loot.Clear(list, n, l, b, r, t, also)
	local S = Console.SEAM - Console.HAIR
	for i = 1, n do
		local q = list[i]
		if l < q[3] + S and r > q[1] - S and b < q[4] + S and t > q[2] - S then return false end
	end
	if also and l < also[3] + S and r > also[1] - S and b < also[4] + S and t > also[2] - S then return false end
	return true
end

-- The nearest place w by h clear of the first n rects of Loot.list, beside the room on `side` (1: right, -1: left):
-- its left and bottom, or nil. Tried outward from the room's side at its middle height, nearest first, so the search
-- stops as soon as nothing nearer is left.
-- `fine`: places this far apart are tried instead, for a fit with little to spare.
function Loot.Find(n, w, h, side, room, half, H, also, fine)
	local S, CORNER, step, HAIR = Console.SEAM, Console.CORNER, fine or P.LOOT.step, Console.HAIR
	local near = side > 0 and room[3] + S or room[1] - S - w   -- the left edge nearest the room
	local far = side > 0 and half - CORNER - w or -half + CORNER
	local across = math.floor(((far - near) * side + HAIR) / step)
	local low, high = CORNER, H - CORNER - h
	if across < 0 or high < low then return nil end
	-- Only what stands across the band searched can be in the way.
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
		-- 0, -1, 1, -2, 2...: ever further from the middle height.
		for j = 0, 2 * reach do
			local k = j % 2 == 0 and j / 2 or -(j + 1) / 2
			local dy = k * step
			if best and dx * dx + dy * dy >= best then break end
			local b = mid + dy
			if b >= low - HAIR and b <= high + HAIR then
				if Loot.Clear(band, m, l, b, l + w, b + h, also) then
					best, bestL, bestB = dx * dx + dy * dy, l, b
				elseif i == 0 then
					-- (A gap short of the two seams by less than Clear allows: half a hair nearer the room.)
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
	-- (The pieces that come and go are kept by their addons: one that changes is a new table.)
	if Loot.g == g and Loot.now == now and Loot.c == c and Loot.rw == rw and Loot.rp == rp and Loot.rn == rn
		and Loot.lw == lw and Loot.lh == lh and Loot.threat == s.threat and Loot.stand == s.stand and Loot.farm == s.farm
		and Loot.deck == s.deck then return out end
	Loot.g, Loot.now, Loot.c, Loot.rw, Loot.rp, Loot.rn, Loot.lw, Loot.lh = g, now, c, rw, rp, rn, lw, lh
	Loot.threat, Loot.stand, Loot.farm, Loot.deck = s.threat, s.stand, s.farm, s.deck
	-- What stands on the screen, less what a larger piece covers: your character's room and what stays first, then
	-- what shows only at times (`faint`: the threat meter in a fight, a farming session).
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
	-- The rolls clear of everything: every row, right then left, with the loot window somewhere, else the two as one
	-- block (Loot.Block); fewer rows (down to P.LOOT.least) before the window goes without a home; else the most rows
	-- alone.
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

-- Where each nearest the room leaves the other no place: the two as one block, the window on the rolls' top. True
-- when it fits, told in `out`. `h`: how tall the rolls are.
function Loot.Block(out, rows, rw, h, lw, lh)
	local w = max(rw, lw)
	for _, side in ipairs(Loot.SIDES) do
		local l, b = Loot.Find(Loot.n, w, h + Console.SEAM + lh, side, Loot.room, Loot.half, Loot.H, nil, P.LOOT.fine)
		if l then
			local near = side > 0 and 0 or 1   -- (a narrower one by the room)
			local foot = b + h + Console.SEAM
			out.rolls, out.rows = { l + near * (w - rw), b, l + near * (w - rw) + rw, b + h }, rows
			out.loot = { l + near * (w - lw), foot, l + near * (w - lw) + lw, foot + lh }
			return true
		end
	end
	return false
end

-- The loot window's place, w by h: on `side` of the room, else the other, clear of the rolls (`also`); where it
-- finds none, it may stand over what shows only at times (it comes up as you loot, mostly out of a fight). nil for
-- no window, or no place.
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
