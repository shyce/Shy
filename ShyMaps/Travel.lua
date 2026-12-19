-- Getting about: where boats, zeppelins, airboats and the tram are boarded, each the family's mark with
-- where it goes and how long it takes (ShyWay's rides, Shy.Way.Rides), side by side where two would overlap,
-- the way it sails lit while pointed at (as far as the map shows it: one to another world ends where its boat
-- sails out of sight, with the name of where it goes), its card clear of that way; the routes between the flight
-- points you know, faint under them (the lines the flights fly, Shy.Way.data.flightWays); and on a zone, where
-- spirit healers stand (Data/Travel.lua), the nearest lit while you are dead (by the ground where it is known).

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI
local Maps = Shy.Maps

local Travel = {}
ns.Travel = Travel

local MARK = ns.MarkSide("flight")   -- a dock's picture: its side, units on screen
local GAP = 0.1             -- docks' marks that would overlap stand side by side this far apart, in marks
local PASSES = 8            -- times the docks are looked over for any still overlapping
local SPIRIT = ns.MarkSide("spirit")   -- a spirit healer's picture: its side, units on screen
-- A spirit healer: the family's winged figure (Shy.Maps.SPIRIT), never a gravestone (the game shows your body as one).
-- The nearest while you're dead grows and glows: its light's color, size (of the picture) and alpha, and the growth.
local SPIRIT_LIGHT = { color = Shy.Theme.SIGN.spirit, size = 2.4, alpha = 0.6, grow = 1.3 }
local ROUTE_THICK, ROUTE_ALPHA = 1.4, 0.42
local BEND = 1.2            -- art pixels a route's drawn line may stray from the flown one
-- The change in zoom (a share) after which the routes are laid again at their width: while the zoom is
-- under way only a large one (laying every line again in the middle of a zoom costs it frames), and once
-- it has come to rest the smallest.
local RELAY_MOVING, RELAY_REST = 0.45, 0.02
local LOOK = 1              -- seconds between looks at whether you are dead, and which healer is nearest
local TRAVEL = Shy.Theme.TRAVEL.flight   -- the flight routes' color
-- Where a line jumps (a loading screen), the hop drawn from where it leaves to where it comes in: an arc risen this
-- share of its length at its middle, in this many pieces (across, over, apart: Bend).
local ARC = { rise = 0.08, pieces = 18, across = 0.3, over = 0.72, apart = 1.2 }
-- A way drawn (DrawWay), in units on screen. A stretch sailed is `wide`, its points no nearer than `least`. A hop
-- (no one sees that stretch sailed) is dashes `hop` wide, `dash` long, `gap` apart, at `faint`; `lead` of them
-- fade in before a stretch that sails in from out of sight. Arrows along it the way it runs are `arrow` long,
-- every `every`, their wings `spread` of their length out each side and `wing` wide.
-- In art pixels: a way off the map's edge is cut `inset` in from it; the way it heads at its end is read over
-- its last `heading`.
local WAY = { wide = 4.2, least = 3, hop = 2.2, dash = 8, gap = 7, faint = 0.9, lead = 3, arrow = 11, every = 120,
	spread = 0.55, wing = 2.6, inset = 6, heading = 8 }
Travel.WAY = WAY

-- What is boarded at a dock, and how each is called and drawn: ShyWay's (Shy.Way.RIDES).
local BOARDED = { boat = true, zeppelin = true, airboat = true, tram = true }
-- (Read from ShyWay as it stands: it can come in after this file, and its stand-in in ShyCore knows none.)
local KINDS = setmetatable({}, { __index = function(_, kind) return Shy.Way.RIDES[kind] end })
Travel.KINDS = KINDS

-- Docks

local boards                -- { kind, continent, north, west, to = { { town, continent, north, west } } }
local docks, usedDocks = {}, 0
local places = {}           -- where the docks shown stand: x, y, x, y, ... in shares of the art (Apart)

-- Marks `size` across (in the units of x * w) that would overlap are moved apart along the line between
-- them, about the middle they share, until they stand side by side; marks clear of all others stay where
-- they are. list: { x, y, x, y, ... } in shares of a w by h art, moved in place.
local function Apart(list, w, h, size)
	local need, n = size * (1 + GAP), #list / 2
	for _ = 1, PASSES do
		local moved = false
		for i = 1, n - 1 do
			for j = i + 1, n do
				local dx, dy = (list[2 * j - 1] - list[2 * i - 1]) * w, (list[2 * j] - list[2 * i]) * h
				local d = math.sqrt(dx * dx + dy * dy)
				if d < need * 0.999 then
					-- (Two on one spot stand side by side across it.)
					if d < 1e-6 then dx, dy, d = 1, 0, 1 end
					local push = (need - d) / 2 / d
					list[2 * i - 1], list[2 * i] = list[2 * i - 1] - dx * push / w, list[2 * i] - dy * push / h
					list[2 * j - 1], list[2 * j] = list[2 * j - 1] + dx * push / w, list[2 * j] + dy * push / h
					moved = true
				end
			end
		end
		if not moved then return end
	end
end
Travel.Apart = Apart

-- Where your side boards something (ShyWay's rides: Shy.Way.Rides): one per stop and kind, with
-- everywhere it goes.
function Travel.Boards()
	if boards then return boards end
	local mine = UnitFactionGroup("player") == "Horde" and "H" or "A"
	local list, by = {}, {}
	for _, ride in ipairs(Shy.Way.Rides()) do
		if BOARDED[ride.by] and (ride.whose == "" or ride.whose:find(mine, 1, true)) then
			local from, to = ride.from, ride.to
			local board = by[from] and by[from][ride.by]
			if not board then
				board = { kind = ride.by, stop = from, continent = from.world, north = from.north, west = from.west, to = {} }
				by[from] = by[from] or {}
				by[from][ride.by] = board
				list[#list + 1] = board
			end
			board.to[#board.to + 1] = { town = to.name, stop = to, continent = to.world, north = to.north, west = to.west, ride = ride }
		end
	end
	boards = list
	return list
end

-- The map a place is shown on when it is gone to: the zone it is in.
local mapAtVec
local function MapAt(continent, north, west)
	local v = mapAtVec
	if not v then
		v = CreateVector2D(north, west)
		mapAtVec = v
	elseif v.SetXY then
		v:SetXY(north, west)
	else
		v.x, v.y = north, west
	end
	local id = C_Map.GetMapPosFromWorldPos(continent, v)
	while id and id > 0 do
		local info = Shy.MapInfo(id)
		if not info then return nil end
		if info.mapType <= Enum.UIMapType.Zone then return C_Map.MapHasArt(id) and id or nil end
		id = info.parentMapID
	end
end
Travel.MapAt = MapAt

-- A way lit while what it leads from is pointed at (a dock's rides, a flight point's flight): each of its lines on
-- the map in its color (Travel.DrawWay), and where one sails on out of sight, the name of where it goes.
-- Travel.Light(owner, color, lines [, colors, names]), each line as a ride's is ({ { world, north, west, north,
-- west, ... }, ... }); colors, names: each line's own, where it has one. Travel.Unlight(owner).
local lit                   -- { pen, owner, color, lines, colors, names, at = the zoom it was laid at, used = its names,
                            --   open = the world goes on past the map's edges, and the ways with it }
local tags = {}             -- the names standing where a way sails on
-- A name: its font, how far it stands from the way's end, its height, the units kept clear round it, the units
-- between the looks along a way (Looks), and what a mark or another name under it counts as, in looks.
local TAG = { font = UI.TYPE.note, gap = 5, tall = 13, pad = 3, step = 6, mark = 8 }
local looks = { n = 0 }     -- points along the ways lit, a few units apart: x, y, x, y, ... in art pixels (stale: to be read again)
local ends = { n = 0 }      -- the ways lit that sail on: piece, name, color, ...

-- The points along the lit ways, for what stands clear of them (their names, the dock's card): read once a laying.
local function Looks(map, w, h, s)
	if not looks.stale then return end
	looks.stale = false
	local n, step = 0, TAG.step / s
	for _, line in ipairs(lit.lines or {}) do
		local shape = Travel.Shape(line, map, w, h, lit.open)
		for i = 1, shape.n do
			local flat = shape[i].flat
			for j = 1, #flat - 3, 2 do
				local ax, ay, bx, by = flat[j], flat[j + 1], flat[j + 2], flat[j + 3]
				local parts = math.max(1, math.ceil(math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / step))
				for p = 0, parts do
					looks[n + 1], looks[n + 2] = ax + (bx - ax) * p / parts, ay + (by - ay) * p / parts
					n = n + 2
				end
			end
		end
	end
	looks.n = n
end

-- How much lies under a box (art pixels): the looks along the lit ways in it, the docks' marks and the names
-- already standing (the first `named` of them).
local function Under(left, top, right, bottom, w, h, unit, named)
	local hits = 0
	for i = 1, looks.n - 1, 2 do
		local x, y = looks[i], looks[i + 1]
		if x >= left and x <= right and y >= top and y <= bottom then hits = hits + 1 end
	end
	local half = MARK / 2 * unit
	for i = 1, usedDocks do
		local x, y = docks[i].x * w, docks[i].y * h
		if x + half >= left and x - half <= right and y + half >= top and y - half <= bottom then hits = hits + TAG.mark end
	end
	for i = 1, named do
		local tag = tags[i]
		local box = tag.box
		local x, y = tag.x * w, tag.y * h
		if x + box[3] * unit >= left and x + box[1] * unit <= right and y + box[4] * unit >= top and y + box[2] * unit <= bottom then
			hits = hits + TAG.mark
		end
	end
	return hits
end

-- The name of where a way goes, at the end of the piece it sails out of sight on: past its arrow the way it heads,
-- or to either side of its end, whichever is on the map (where the world ends at its edges) and covers the least
-- of the ways, the marks and the other names (past the arrow where none covers any).
local function PutTag(i, piece, text, color, w, h, s)
	local tag = tags[i]
	if not tag then
		tag = View.Pin("PIN_FRAME_LEVEL_TRAVEL", 1)
		tag.icon:Hide()
		tag.name = UI.Words(tag, UI.NameFont(TAG.font, "OUTLINE"), nil, { world = true, wrap = false })
		tag.box = {}
		tags[i] = tag
	end
	local name, flat, box = tag.name, piece.flat, tag.box
	local x, y, dx, dy = flat[#flat - 1], flat[#flat], piece.dx, piece.dy
	name:SetText(text)
	UI.Ink(name, color)
	local wide, tall, off = name:GetStringWidth(), TAG.tall, WAY.arrow / 2 + TAG.gap
	-- (A unit of the name, in art pixels.)
	local unit = View.Grow() / s
	local across = math.abs(dx) >= math.abs(dy)
	local best, least
	for choice = 1, 3 do
		-- (Its words about the way's end, in its units, y down: left and top.)
		local left, top
		if across then
			if choice == 1 then
				left, top = dx > 0 and off or -off - wide, -tall / 2
			else
				left, top = dx > 0 and -wide or 0, choice == 2 and -off - tall or off
			end
		elseif choice == 1 then
			left, top = -wide / 2, dy > 0 and off or -off - tall
		else
			left, top = choice == 2 and off or -off - wide, dy > 0 and -tall or 0
		end
		local l, t = x + left * unit, y + top * unit
		local r, b = l + wide * unit, t + tall * unit
		-- (To the side of an end at the map's edge: slid along it onto the map. Past it: not at all.)
		if choice > 1 and not lit.open then
			local sx = math.max(0, WAY.inset - l) - math.max(0, r - (w - WAY.inset))
			local sy = math.max(0, WAY.inset - t) - math.max(0, b - (h - WAY.inset))
			l, r, t, b, left, top = l + sx, r + sx, t + sy, b + sy, left + sx / unit, top + sy / unit
		end
		if lit.open or (l >= 0 and r <= w and t >= 0 and b <= h) then
			local pad = TAG.pad * unit
			local hits = Under(l - pad, t - pad, r + pad, b + pad, w, h, unit, i - 1)
			if not least or hits < least then
				best, least = choice, hits
				box[1], box[2] = left, top
			end
		end
	end
	if not best then return false end
	box[3], box[4] = box[1] + wide, box[2] + tall
	name:ClearAllPoints()
	name:SetPoint("TOPLEFT", tag, "CENTER", box[1], -box[2])
	View.Stand(tag, x / w, y / h)
	return true
end

local function LayLit()
	if not (lit and lit.pen) then return end
	local map, s = View.Map(), View.Scale()
	local w, h = View.Size()
	local used = 0
	ends.n, looks.n, looks.stale = 0, 0, true
	Maps.Begin(lit.pen, 1 / s)
	if map and w and lit.owner then
		for i, line in ipairs(lit.lines) do
			local color = lit.colors and lit.colors[i] or lit.color
			local shape = Travel.DrawWay(lit.pen, line, map, w, h, color, nil, lit.open)
			local name = lit.names and lit.names[i]
			if name and shape and shape.out then
				local n = ends.n
				ends[n + 1], ends[n + 2], ends[n + 3], ends.n = shape.out, name, color, n + 3
			end
		end
		if ends.n > 0 then Looks(map, w, h, s) end
		for i = 1, ends.n - 2, 3 do
			if PutTag(used + 1, ends[i], ends[i + 1], ends[i + 2], w, h, s) then used = used + 1 end
		end
	end
	Maps.Finish(lit.pen)
	for i = used + 1, #tags do tags[i]:Hide() end
	lit.used, lit.at = used, s
end
function Travel.Light(owner, color, lines, colors, names)
	if not lit then return end
	lit.owner, lit.color, lit.lines, lit.colors, lit.names = owner, color, lines or {}, colors, names
	LayLit()
end

function Travel.Unlight(owner)
	if not (lit and lit.owner == owner) then return end
	lit.owner, lit.lines = nil, nil
	LayLit()
end

-- The zoom has changed: the names stay their size where they stand, and the way is laid again at its width once
-- it is far enough off (as the routes are: RELAY).
local function RelayLit()
	if not (lit and lit.owner and lit.at) then return end
	if math.abs(View.Scale() / lit.at - 1) > (View.Busy() and RELAY_MOVING or RELAY_REST) then LayLit() end
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

-- How long a stop takes from its dock, said: "about 3:04", or nil where it isn't known.
function Travel.Time(to)
	local seconds = to.seconds
	return seconds and seconds > 0 and ((to.sure and "" or "about ") .. Clock(seconds)) or nil
end

-- Where a dock's boats go, soonest first, each with its time from the dock (the wait in it), the stops its
-- boat calls at on the way (Shy.Way.Via), and its color (Shy.Theme.TRAVEL_STOPS, by that order): the hover's
-- rows and the round drawn on a click (Loop.lua) wear the same. { { town, stop, ride, seconds, sure, via, color,
-- n } }, kept on the board: the same list while its times are the same.
local STOPS = Shy.Theme.TRAVEL_STOPS
local function Sooner(a, b)
	local sa, sb = a.seconds or math.huge, b.seconds or math.huge
	if sa ~= sb then return sa < sb end
	return a.town < b.town
end

function Travel.Order(board)
	local order, same = board.order, true
	if not order then
		order, same = {}, false
		for i, to in ipairs(board.to) do
			order[i] = { town = to.town, stop = to.stop, ride = to.ride, via = to.ride and Shy.Way.Via and Shy.Way.Via(to.ride) or {} }
		end
		board.order = order
	end
	for _, to in ipairs(order) do
		local seconds, sure
		if to.ride and Shy.Way.RideSeconds then seconds, sure = Shy.Way.RideSeconds(to.ride) end
		if seconds ~= to.seconds or sure ~= to.sure then to.seconds, to.sure, same = seconds, sure, false end
	end
	if same then return order end
	table.sort(order, Sooner)
	for n, each in ipairs(order) do each.n, each.color = n, STOPS[(n - 1) % #STOPS + 1] end
	-- (What is drawn and said of it follows its order.)
	board.ways, board.said = nil, nil
	return order
end

-- The ways a dock's boats sail, for drawing: for each boat that leaves it, every leg of its round from the dock. A leg
-- wears the color of the stop it comes to (Travel.Order) on the boat you take there; the rest of the round, the way
-- back to the dock with it (home), is drawn faint, and only for a boat of three stops or more: one that goes back and
-- forth comes back the way it went. A leg between two stops another boat already sails is drawn once. A ride with no
-- boat known is one way. { { line, color, home, from, to } }, kept on the board while its order is the same.
local HOME = STOPS.home
function Travel.Ways(board)
	local order = Travel.Order(board)
	if board.ways then return board.ways end
	local colorOf, found, boats, out, drawn = {}, {}, {}, {}, {}
	for _, to in ipairs(order) do
		local boat = to.ride and to.ride.boat
		if boat then
			colorOf[boat] = colorOf[boat] or {}
			colorOf[boat][to.stop] = to.color
		end
	end
	for _, to in ipairs(order) do
		local ride = to.ride
		local boat = ride and ride.boat
		if boat and boat.legs and not boats[boat] then
			boats[boat] = true
			local count, start = #boat.calls, nil
			for n, call in ipairs(boat.calls) do
				if call.stop == board.stop then start = n end
			end
			for k = 0, start and count - 1 or -1 do
				local leg = boat.legs[(start + k - 1) % count + 1]
				local color = leg and leg.to ~= board.stop and colorOf[boat][leg.to] or nil
				if leg and leg.line and (color or count >= 3) then
					found[#found + 1] = { line = leg.line, color = color or HOME, home = color == nil, from = leg.from, to = leg.to }
				end
			end
		elseif ride and not boat and ride.line then
			found[#found + 1] = { line = ride.line, color = to.color, from = ride.from, to = ride.to }
		end
	end
	-- (The colored first: a leg two boats sail is drawn in the color of the one you take.)
	for pass = 1, 2 do
		for _, way in ipairs(found) do
			if (pass == 1) ~= (way.home == true) then
				drawn[way.from] = drawn[way.from] or {}
				if not drawn[way.from][way.to] then
					drawn[way.from][way.to] = true
					out[#out + 1] = way
				end
			end
		end
	end
	board.ways = out
	return out
end

-- What a dock's hover says and lights, kept on the board while its order is the same: its card, and each way out
-- to where it goes (not the way back) with that stop's color and name. { content, lines, colors, names }
local function Said(board)
	local order = Travel.Order(board)
	local said = board.said
	if said then return said end
	local kind = KINDS[board.kind]
	local rows = {}
	for _, to in ipairs(order) do
		rows[#rows + 1] = { glyph = "go", tint = to.color, text = to.town, name = true, right = Travel.Time(to) }
		-- (A boat that calls somewhere first: you stay aboard there.)
		if #to.via > 0 then
			local names = {}
			for _, stop in ipairs(to.via) do names[#names + 1] = stop.name end
			rows[#rows + 1] = { text = "Stay aboard past " .. table.concat(names, ", "), quiet = true, indent = 1 }
		end
	end
	local town = board.stop and board.stop.name
	said = { lines = {}, colors = {}, names = {},
		content = { title = town or kind.word, strip = town and kind.word or nil, sections = { { rows = rows } },
			hints = { { "left", "Show the whole trip" } } } }
	for _, way in ipairs(Travel.Ways(board)) do
		if not way.home then
			local n = #said.lines + 1
			said.lines[n], said.colors[n], said.names[n] = way.line, way.color, way.to and way.to.name or false
		end
	end
	board.said = said
	return said
end

-- A dock's card stands off a corner of its mark, clear of it both ways: the corner where it covers the least of
-- the ways lit and their names (up and to the right where none is covered), and stays on the screen.
-- { the card's point, the mark's, right or left of it, under or over it }; gap: from the mark; pad: kept clear
-- round the card; what counts against a corner: a look along a way 1, a look along a name `name`, another dock's
-- mark `mark`, being off the screen `off`.
local CORNER = { gap = 6, pad = 8, name = 3, mark = 4, off = 1e6,
	{ "BOTTOMLEFT", "TOPRIGHT", 1, -1 }, { "BOTTOMRIGHT", "TOPLEFT", -1, -1 },
	{ "TOPLEFT", "BOTTOMRIGHT", 1, 1 }, { "TOPRIGHT", "BOTTOMLEFT", -1, 1 } }
local corners = {}          -- each corner's card in the port's units ({ left, top, right, bottom }), what it covers, how it is shown
for c, corner in ipairs(CORNER) do
	corners[c] = { 0, 0, 0, 0, hits = 0,
		opts = { keep = false, at = { corner[1], false, corner[2], corner[3] * CORNER.gap, -corner[4] * CORNER.gap } } }
end

local function Hit(px, py, counts)
	for c = 1, #corners do
		local box = corners[c]
		if px >= box[1] and px <= box[3] and py >= box[2] and py <= box[4] then box.hits = box.hits + counts end
	end
end

-- The corner of `pin` a card `wide` by `tall` (the screen's units) goes off: its place in CORNER.
local function Corner(pin, wide, tall)
	local port, s, map = View.Port(), View.Scale(), View.Map()
	local w, h = View.Size()
	if not (lit and lit.owner == pin and lit.lines and map and w and pin.x) then return 1 end
	local k = port:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local px, py = View.ToPort(pin.x, pin.y)
	local half, grow = MARK * View.Grow() / 2, View.Grow()
	local gap, cw, ch, pad = CORNER.gap / k, wide / k, tall / k, CORNER.pad / k
	-- (The screen in the port's units, from the port's top left.)
	local left, top = port:GetLeft(), port:GetTop()
	local right, bottom = left and UIParent:GetWidth() / k - left, top
	for c, corner in ipairs(CORNER) do
		local box = corners[c]
		local x = corner[3] > 0 and px + half + gap or px - half - gap - cw
		local y = corner[4] > 0 and py + half + gap or py - half - gap - ch
		local off = left and top and (x < -left or x + cw > right or y < top - UIParent:GetHeight() / k or y + ch > bottom)
		box[1], box[2], box[3], box[4], box.hits = x - pad, y - pad, x + cw + pad, y + ch + pad, off and CORNER.off or 0
	end
	local ox, oy = View.ToPort(0, 0)
	Looks(map, w, h, s)
	for i = 1, looks.n - 1, 2 do Hit(ox + looks[i] * s, oy + looks[i + 1] * s, 1) end
	for i = 1, lit.used or 0 do
		local tag = tags[i]
		local box = tag.box
		local tx, ty = ox + tag.x * w * s, oy + tag.y * h * s
		for p = 0, 4 do Hit(tx + (box[1] + (box[3] - box[1]) * p / 4) * grow, ty + (box[2] + box[4]) / 2 * grow, CORNER.name) end
	end
	-- (The other docks' marks too: a card over one hides where else you could board.)
	for i = 1, usedDocks do
		if docks[i] ~= pin then Hit(ox + docks[i].x * w * s, oy + docks[i].y * h * s, CORNER.mark) end
	end
	local best = 1
	for c = 2, #corners do
		if corners[c].hits < corners[best].hits then best = c end
	end
	return best
end

local function DockTip(pin)
	local board = pin.board
	local said = Said(board)
	Travel.Light(pin, KINDS[board.kind].color, said.lines, said.colors, said.names)
	corners[1].opts.at[2] = pin
	local card = Shy.Hover.Show(pin, said.content, corners[1].opts)
	local best = card and Corner(pin, card:GetWidth(), card:GetHeight()) or 1
	if best ~= 1 then
		corners[best].opts.at[2] = pin
		Shy.Hover.Show(pin, said.content, corners[best].opts)
	end
	pin.corner = best
end

-- A click shows where its boats go, whole (Loop.lua); without that, the town a dock of one way goes to.
local function DockClick(pin, button)
	if button ~= "LeftButton" then return end
	Shy.Hover.Hide(pin)
	Travel.Unlight(pin)
	if ns.Loop and ns.Loop.Show(pin.board) then return end
	if pin.goes then View.Show(pin.goes) end
end

local function DockLeave(pin)
	Shy.Hover.Hide(pin)
	Travel.Unlight(pin)
end
local function Dock(i)
	local pin = docks[i]
	if pin then return pin end
	pin = View.Pin("PIN_FRAME_LEVEL_TRAVEL", MARK, DockTip, DockClick)
	pin:SetScript("OnLeave", DockLeave)
	docks[i] = pin
	return pin
end

-- The docks shown, each where it is or, where marks would overlap at this zoom, moved aside.
local function StandDocks()
	if usedDocks == 0 then return end
	if usedDocks == 1 then
		View.Stand(docks[1], docks[1].ax, docks[1].ay)
		return
	end
	local w, h = View.Size()
	local need = usedDocks * 2
	for i = 1, usedDocks do places[2 * i - 1], places[2 * i] = docks[i].ax, docks[i].ay end
	for i = need + 1, #places do places[i] = nil end
	if w then Apart(places, w, h, MARK * View.Grow() / View.Scale()) end
	for i = 1, usedDocks do View.Stand(docks[i], places[2 * i - 1], places[2 * i]) end
end

-- Where ShyQuest's numbered pins stand: one on a dock wears what it is for as its badge, so the dock's own picture
-- is not drawn under it.
local quested
local function Placed()
	local quest = Shy.addons.Quest
	return quest and quest.PinsSaid and quest:PinsSaid() or 0
end
local function Pinned(map, x, y)
	local quest = Shy.addons.Quest
	return quest ~= nil and quest.PinOn ~= nil and quest:PinOn(map, x, y) == true
end

local function Docks(map)
	quested = Placed()
	for _, board in ipairs(Travel.Boards()) do
		local x, y = ns.OnMap(map, board.continent, board.north, board.west)
		if KINDS[board.kind] and x and x >= 0 and x <= 1 and y >= 0 and y <= 1 and not Pinned(map, x, y) then
			usedDocks = usedDocks + 1
			local pin = Dock(usedDocks)
			pin.board = board
			pin.goes = nil
			if #board.to == 1 then
				local to = board.to[1]
				-- (Asked of the game once a ride: a new place each time.)
				if to.there == nil then to.there = MapAt(to.continent, to.north, to.west) or false end
				local there = to.there or nil
				if there ~= map then pin.goes = there end
			end
			pin.ax, pin.ay = x, y
			-- (Its ride's own picture: a boat, a zeppelin, a tram, a portal.)
			if pin.ride ~= board.kind then
				pin.ride = board.kind
				Shy.Art.Set(pin.icon, board.kind)
			end
		end
	end
	StandDocks()
end

-- Flight routes

local clip, sheet, pen
local routesFor = {}        -- map -> { { x, y, x, y, ... } }: the routes known there, in art pixels, thinned
local laid, laidAt          -- the routes laid, and at what zoom

-- Points that stray no more than `bend` from the line through the ones kept (Douglas-Peucker).
local function Thin(flat, bend)
	local n = #flat / 2
	if n <= 2 then return flat end
	local keep, stack = { [1] = true, [n] = true }, { 1, n }
	while #stack > 0 do
		local b = table.remove(stack)
		local a = table.remove(stack)
		local ax, ay = flat[2 * a - 1], flat[2 * a]
		local dx, dy = flat[2 * b - 1] - ax, flat[2 * b] - ay
		local length = math.sqrt(dx * dx + dy * dy)
		local far, at = 0, nil
		for i = a + 1, b - 1 do
			local px, py = flat[2 * i - 1] - ax, flat[2 * i] - ay
			local d = length > 1e-9 and math.abs(px * dy - py * dx) / length or math.sqrt(px * px + py * py)
			if d > far then far, at = d, i end
		end
		if at and far > bend then
			keep[at] = true
			stack[#stack + 1], stack[#stack + 2], stack[#stack + 3], stack[#stack + 4] = a, at, at, b
		end
	end
	local out = {}
	for i = 1, n do
		if keep[i] then out[#out + 1], out[#out + 2] = flat[2 * i - 1], flat[2 * i] end
	end
	return out
end
Travel.Thin = Thin

-- A way's shape
--
-- A ride's line on the map shown, as it is drawn: Travel.Shape(line, map, w, h) (w by h: the map's art) ->
-- { n, [i] = piece, length, out, x1, y1, x2, y2 }, in art pixels, which no zoom changes: made once a line and map,
-- and kept while that map is shown.
--   piece   { flat = { x, y, ... }, along = { 0, ... } (pixels along it to each point), length, dx, dy (the way it
--           heads at its end), hop, inn, out }
--   out     the piece the way sails out of sight on, if it does; x1 ... y2: the box round all of it
-- Only what the map shows is drawn. A map of one world shows that world's stretches and no other's: a line to
-- another world ends where its boat sails out of sight (out), and one from another begins where it sails in (inn),
-- never a line across to where the other world would lie. The world's map shows them all. A stretch that runs off
-- the map's edge is cut there (out, inn), unless the world goes on past the edge (open: the terrain look, a trip
-- looked at whole); a way that then ends off the map, where no mark stands, is named there too (out, with off).
-- Where the line jumps (a loading screen) between two stretches both in sight, a hop joins them, so the way reads
-- whole: an arc, bowed to the left of the way it goes (there and back between two docks are two arcs, apart).
--
-- A hop that would run back across the continent its boat has just sailed away from (a dock on the far coast:
-- Auberdine's boats leave to the west and land in the east) goes over that continent's near end instead, north
-- or south, whichever its dock is nearer: over the sea, as far as that can be told from where the world's map
-- lays the continent (View.Region; the map knows no coast). ARC.across: the share of the hop inside the
-- continent's piece of the map from which it goes round; ARC.over: how far toward that piece's edge it has
-- risen where it leaves the piece; ARC.apart: the way back that much higher, so the two don't lie on each other.

-- The share of the way from (ax, ay) to (bx, by) inside a box, and where along it (0 to 1) it leaves the box.
local function Inside(ax, ay, bx, by, x1, x2, y1, y2)
	local t0, t1 = 0, 1
	local dx, dy = bx - ax, by - ay
	if dx ~= 0 then
		local a, b = (x1 - ax) / dx, (x2 - ax) / dx
		t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
	elseif ax < x1 or ax > x2 then
		return 0, 0
	end
	if dy ~= 0 then
		local a, b = (y1 - ay) / dy, (y2 - ay) / dy
		t0, t1 = math.max(t0, math.min(a, b)), math.min(t1, math.max(a, b))
	elseif ay < y1 or ay > y2 then
		return 0, 0
	end
	if t1 <= t0 then return 0, 0 end
	return t1 - t0, t0 > 0 and t0 or t1
end

-- The point a hop bends toward (its curve's middle point of three): to its left, or over a continent's end.
-- from, to: the worlds it leaves and comes to, where the map lays each (the world's map).
local function Bend(map, ax, ay, bx, by, from, to, w, h)
	local mx, my = (ax + bx) / 2 + (by - ay) * ARC.rise * 2, (ay + by) / 2 - (bx - ax) * ARC.rise * 2
	if not from or from == to then return mx, my end
	local most, at, edge, near = ARC.across, nil, nil, nil
	for pass = 1, 2 do
		local x1, x2, y1, y2 = View.Region(map, pass == 1 and from or to)
		if x1 then
			x1, x2, y1, y2 = x1 * w, x2 * w, y1 * h, y2 * h
			local share, leaves = Inside(ax, ay, bx, by, x1, x2, y1, y2)
			if share > most and leaves > 0.1 and leaves < 0.9 then
				-- (Its dock's end of the hop: the end in this piece.)
				local y = pass == 1 and ay or by
				most, at, edge, near = share, leaves, y < (y1 + y2) / 2 and y1 or y2, y
			end
		end
	end
	if not at then return mx, my end
	-- (As far toward the piece's edge as ARC.over where the hop leaves the piece: the middle point that takes
	-- the curve through there.)
	local through = near + (edge - near) * ARC.over * (bx < ax and ARC.apart or 1)
	local u = 1 - at
	return (ax + bx) / 2, (through - u * u * ay - at * at * by) / (2 * u * at)
end

local function Arc(ax, ay, bx, by, mx, my)
	local out = {}
	for i = 0, ARC.pieces do
		local t = i / ARC.pieces
		local u = 1 - t
		out[#out + 1] = u * u * ax + 2 * u * t * mx + t * t * bx
		out[#out + 1] = u * u * ay + 2 * u * t * my + t * t * by
	end
	return out
end

-- Where the way from (ix, iy) on the art to (ox, oy) off it leaves it, WAY.inset in from its edge.
local function Leaves(ix, iy, ox, oy, w, h)
	local t, dx, dy, inset = 1, ox - ix, oy - iy, WAY.inset
	if dx > 0 then t = math.min(t, (w - inset - ix) / dx) elseif dx < 0 then t = math.min(t, (inset - ix) / dx) end
	if dy > 0 then t = math.min(t, (h - inset - iy) / dy) elseif dy < 0 then t = math.min(t, (inset - iy) / dy) end
	t = math.max(0, t)
	return ix + dx * t, iy + dy * t
end

-- The part of a line on the art: from where it first comes onto it to where it last leaves. The line (the same
-- one where none of it is off), whether its start was cut, and its end; nil where none of it is on the art.
local function OnArt(flat, w, h)
	local n, inset = #flat / 2, WAY.inset
	local first, last
	for i = 1, n do
		local x, y = flat[2 * i - 1], flat[2 * i]
		if x >= inset and x <= w - inset and y >= inset and y <= h - inset then
			first, last = first or i, i
		end
	end
	if not first then return nil end
	if first == 1 and last == n then return flat, false, false end
	local out = {}
	if first > 1 then out[1], out[2] = Leaves(flat[2 * first - 1], flat[2 * first], flat[2 * first - 3], flat[2 * first - 2], w, h) end
	for i = first, last do out[#out + 1], out[#out + 2] = flat[2 * i - 1], flat[2 * i] end
	if last < n then out[#out + 1], out[#out + 2] = Leaves(flat[2 * last - 1], flat[2 * last], flat[2 * last + 1], flat[2 * last + 2], w, h) end
	return out, first > 1, last < n
end

-- Every world lies on the world's map.
local function Whole(map)
	local info = Shy.MapInfo(map)
	return info ~= nil and info.mapType <= Enum.UIMapType.World
end

local function Add(shape, flat, hop)
	local along, length = { 0 }, 0
	for i = 3, #flat - 1, 2 do
		length = length + math.sqrt((flat[i] - flat[i - 2]) ^ 2 + (flat[i + 1] - flat[i - 1]) ^ 2)
		along[#along + 1] = length
	end
	for i = 1, #flat - 1, 2 do
		shape.x1, shape.x2 = math.min(shape.x1, flat[i]), math.max(shape.x2, flat[i])
		shape.y1, shape.y2 = math.min(shape.y1, flat[i + 1]), math.max(shape.y2, flat[i + 1])
	end
	local piece = { flat = flat, along = along, length = length, hop = hop, dx = 0, dy = 0 }
	-- (The way it heads at its end: over its last pixels, not its last point's twitch.)
	for i = #flat - 3, 1, -2 do
		local dx, dy = flat[#flat - 1] - flat[i], flat[#flat] - flat[i + 1]
		local d = math.sqrt(dx * dx + dy * dy)
		if d > 0 then piece.dx, piece.dy = dx / d, dy / d end
		if d >= WAY.heading then break end
	end
	shape.n = shape.n + 1
	shape[shape.n] = piece
	shape.length = shape.length + length
	return piece
end

local function Shape(line, map, w, h, open)
	local shape = { n = 0, length = 0, x1 = math.huge, x2 = -math.huge, y1 = math.huge, y2 = -math.huge }
	local whole, own = Whole(map), View.World(map)
	local last, on          -- the piece drawn last; whether the way could go on from it in sight (its end not cut)
	for k, stretch in ipairs(line or {}) do
		local flat, cutStart, cutEnd
		local n0, w0, n1, w1
		if whole or stretch[1] == own then n0, w0, n1, w1 = View.Corners(map, stretch[1]) end
		if n0 and n0 ~= n1 and w0 ~= w1 then
			flat = {}
			for i = 2, #stretch - 1, 2 do
				flat[#flat + 1] = (stretch[i + 1] - w0) / (w1 - w0) * w
				flat[#flat + 1] = (stretch[i] - n0) / (n1 - n0) * h
			end
			flat = Thin(flat, BEND)
			if not open then flat, cutStart, cutEnd = OnArt(flat, w, h) end
			if flat and #flat < 4 then flat = nil end
		end
		if flat then
			local hopped = last and on and not cutStart
			if hopped then
				local from = last.flat
				local ax, ay = from[#from - 1], from[#from]
				local mx, my = Bend(map, ax, ay, flat[1], flat[2], whole and line[k - 1][1], whole and stretch[1], w, h)
				Add(shape, Arc(ax, ay, flat[1], flat[2], mx, my), true)
			end
			local piece = Add(shape, flat, false)
			-- (In from out of sight: off the map's edge, or from a world this map doesn't show.)
			piece.inn = not hopped and (cutStart or k > 1)
			piece.cut = cutStart
			if cutEnd then piece.out, shape.out = true, piece end
			last, on = piece, not cutEnd
		else
			-- (On out of sight, from the piece before.)
			if last and on then last.out, shape.out = true, last end
			on = false
		end
	end
	-- (All of it in sight, to an end off the map: no mark stands there to say where it is.)
	if last and on and not shape.out then
		local flat = last.flat
		local x, y = flat[#flat - 1], flat[#flat]
		if x < 0 or x > w or y < 0 or y > h then last.off, shape.out = true, last end
	end
	return shape
end

-- line -> its shape on the map `shaped`: cut at the map's edges, and open.
local shapes = { cut = setmetatable({}, { __mode = "k" }), open = setmetatable({}, { __mode = "k" }) }
local shaped
function Travel.Shape(line, map, w, h, open)
	if shaped ~= map then
		wipe(shapes.cut)
		wipe(shapes.open)
		shaped = map
	end
	local kept = open and shapes.open or shapes.cut
	local shape = kept[line]
	if not shape then
		shape = Shape(line, map, w, h, open)
		kept[line] = shape
	end
	return shape
end

if Shy.Memory then
	Shy.Memory.Cache("ShyMaps: ways' shapes", function()
		wipe(shapes.cut)
		wipe(shapes.open)
	end, function()
		local n = 0
		for _ in pairs(shapes.cut) do n = n + 1 end
		for _ in pairs(shapes.open) do n = n + 1 end
		return n
	end)
end

-- Drawing a way
--
-- Travel.DrawWay(pen, line, map, w, h, color, wide, open) -> its shape. With `pen` (laid in art pixels, Maps.Begin
-- at 1 / the scale): each stretch sailed in a journey's case (Maps.JOURNEY), `wide` across (WAY.wide); a hop as
-- fine dashes; arrows along it the way it runs, every WAY.every units, the first half that in; an arrow at the end
-- it sails out of sight on; a few dashes fading in before a stretch that sails in from out of sight. open: the
-- world goes on past the map's edges, and the way with it (Travel.Shape). faint: all of it at this alpha (1).
local JOURNEY = Maps.JOURNEY

-- The point `far` pixels along a piece, and the way it heads there. from: the stretch to look from (a point
-- further along than the last asked is found from where that one was). x, y, dx, dy, stretch.
local function Along(piece, far, from)
	local flat, along = piece.flat, piece.along
	local i, last = from or 1, #along - 1
	while i < last and along[i + 1] < far do i = i + 1 end
	local ax, ay, bx, by = flat[2 * i - 1], flat[2 * i], flat[2 * i + 1], flat[2 * i + 2]
	local span = along[i + 1] - along[i]
	local f = span > 0 and math.max(0, math.min(1, (far - along[i]) / span)) or 0
	local dx, dy = 0, 0
	if span > 0 then dx, dy = (bx - ax) / span, (by - ay) / span end
	return ax + (bx - ax) * f, ay + (by - ay) * f, dx, dy, i
end

-- An arrow at (x, y) pointing along (dx, dy), `size` art pixels long.
local function Head(pen, x, y, dx, dy, size, color, alpha)
	local bx, by = x - dx * size / 2, y - dy * size / 2
	local nx, ny = -dy * size * WAY.spread, dx * size * WAY.spread
	local tx, ty = x + dx * size / 2, y + dy * size / 2
	Maps.Segment(pen, bx + nx, by + ny, tx, ty, WAY.wing, alpha, color, nil, JOURNEY)
	Maps.Segment(pen, tx, ty, bx - nx, by - ny, WAY.wing, alpha, color, nil, JOURNEY)
end

-- A stretch sailed: one stroke between each two of its points (the ones under WAY.least units apart joined: a
-- stroke that short is not drawn).
local function Stroke(pen, piece, s, color, wide, alpha)
	local flat = piece.flat
	local least = (WAY.least / s) ^ 2
	local ax, ay, n = flat[1], flat[2], #flat
	for i = 3, n - 1, 2 do
		local bx, by = flat[i], flat[i + 1]
		if i == n - 1 or (bx - ax) ^ 2 + (by - ay) ^ 2 >= least then
			Maps.Segment(pen, ax, ay, bx, by, wide, alpha, color, nil, JOURNEY)
			ax, ay = bx, by
		end
	end
end

-- A hop: dashes along it, WAY.dash long and WAY.gap apart, the first and the last at its ends.
local function Dashes(pen, piece, s, color, alpha)
	local dash, gap = WAY.dash / s, WAY.gap / s
	local count = math.max(1, math.floor((piece.length + gap) / (dash + gap)))
	local step = count > 1 and (piece.length - dash) / (count - 1) or 0
	local from
	for i = 0, count - 1 do
		local ax, ay, _, _, at = Along(piece, i * step, from)
		local bx, by = Along(piece, i * step + dash, at)
		Maps.Segment(pen, ax, ay, bx, by, WAY.hop, WAY.faint * alpha, color, nil, JOURNEY)
		from = at
	end
end

-- Before a stretch that sails in from out of sight: dashes back along the way it comes, fainter the further.
local function Lead(pen, piece, s, color, alpha)
	local flat = piece.flat
	local dx, dy = flat[3] - flat[1], flat[4] - flat[2]
	local d = math.sqrt(dx * dx + dy * dy)
	if d <= 0 then return end
	dx, dy = dx / d, dy / d
	local dash, gap = WAY.dash / s, WAY.gap / s
	for i = 1, WAY.lead do
		local far = i * (dash + gap)
		Maps.Segment(pen, flat[1] - dx * far, flat[2] - dy * far, flat[1] - dx * (far - dash), flat[2] - dy * (far - dash),
			WAY.hop, WAY.faint * alpha * (1 - i / (WAY.lead + 1)), color, nil, JOURNEY)
	end
end

function Travel.DrawWay(pen, line, map, w, h, color, wide, open, faint)
	local s = View.Scale()
	if not (s and s > 0 and line) then return nil end
	local shape = Travel.Shape(line, map, w, h, open)
	faint = faint or 1
	for i = 1, shape.n do
		local piece = shape[i]
		if piece.hop then
			Dashes(pen, piece, s, color, faint)
		else
			-- (One cut at the map's edge comes in from past it: nothing to lead it in.)
			if piece.inn and not piece.cut then Lead(pen, piece, s, color, faint) end
			Stroke(pen, piece, s, color, wide or WAY.wide, faint)
		end
	end
	local size = WAY.arrow / s
	for i = 1, shape.n do
		local piece = shape[i]
		if piece.out and not piece.off then
			local flat = piece.flat
			Head(pen, flat[#flat - 1], flat[#flat], piece.dx, piece.dy, size, color, faint)
		end
	end
	-- Arrows, by the way's length on screen: none on a way too short for one, none on its last few units (where
	-- it ends at a mark, or in the arrow it sails out on).
	local total = shape.length * s
	if total >= WAY.arrow * 3 then
		local at, gone = math.min(WAY.every / 2, total / 2), 0
		for i = 1, shape.n do
			local piece = shape[i]
			local span, from = piece.length * s, nil
			while at <= gone + span and at <= total - WAY.arrow * 1.5 do
				local x, y, dx, dy, stretch = Along(piece, (at - gone) / s, from)
				Head(pen, x, y, dx, dy, size, color, faint)
				from = stretch
				at = at + WAY.every
			end
			gone = gone + span
		end
	end
	return shape
end
-- The flight points you know on the map's continent (the map itself where it lies on none).
local function Known(map)
	local top, id = map, map
	while id and id > 0 do
		local info = Shy.MapInfo(id)
		if not info then break end
		if info.mapType == Enum.UIMapType.Continent then
			top = id
			break
		end
		id = info.parentMapID
	end
	local known = {}
	for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(top) or {}) do
		if ns.Ours(node) and not node.isUndiscovered then known[node.nodeID] = true end
	end
	return known
end

-- w, h: the map's art size.
function Travel.Routes(map, w, h)
	local found = routesFor[map]
	if found then return found end
	found = {}
	local ways = Shy.Way.data.flightWays
	local world = View.World(map)
	if ways and world and w and ns.OnMap(map, world, 0, 0) and C_TaxiMap.ShouldMapShowTaxiNodes(map) then
		local known = Known(map)
		for from, list in pairs(ways) do
			if known[from] then
				for to, way in pairs(list) do
					-- Each pair once: a route flown both ways is one line.
					local once = from < to or not (ways[to] and ways[to][from])
					if known[to] and once and way[1] == world then
						local flat, inside = {}, false
						for i = 2, #way - 1, 2 do
							local x, y = ns.OnMap(map, world, way[i], way[i + 1])
							flat[#flat + 1], flat[#flat + 2] = x * w, y * h
							if x >= 0 and x <= 1 and y >= 0 and y <= 1 then inside = true end
						end
						if inside and #flat >= 4 then found[#found + 1] = Thin(flat, BEND) end
					end
				end
			end
		end
	end
	routesFor[map] = found
	return found
end

local function Lay()
	local s = View.Scale()
	Maps.Begin(pen, 1 / s)
	for _, flat in ipairs(laid or {}) do
		for i = 1, #flat - 3, 2 do
			Maps.Segment(pen, flat[i], flat[i + 1], flat[i + 2], flat[i + 3], ROUTE_THICK, ROUTE_ALPHA, TRAVEL)
		end
	end
	Maps.Finish(pen)
	laidAt = s
end

-- Spirit healers

local spirits, usedSpirits = {}, 0
local nearest               -- the healer lit while you are dead: its place in ns.travel.spirits (its continent's)
local dead = false
local goals = {}            -- continent -> { flat = { north, west, ... }, at = { index, ... } } (kept: Terrain asks it)
local lookIn = 0

local function Goals(continent)
	local found = goals[continent]
	if found then return found end
	found = { flat = {}, at = {} }
	local list = ns.travel and ns.travel.spirits or {}
	for i = 1, #list - 2, 3 do
		if list[i] == continent then
			found.flat[#found.flat + 1], found.flat[#found.flat + 2] = list[i + 1], list[i + 2]
			found.at[#found.at + 1] = i
		end
	end
	goals[continent] = found
	return found
end

-- Where you are in the world.
local function Here()
	return Shy.Here(true)
end

-- The healer nearest you: by the ground where the ground is known, else as the crow flies.
function Travel.Nearest()
	local continent, north, west = Here()
	if not continent then return nil end
	local found = Goals(continent)
	if #found.at == 0 then return nil end
	if Shy.Way.Has(continent) then
		-- (Still "working", or no way known: as the crow flies, below.)
		local seconds, goal = Shy.Way.Ask(continent, north, west, found.flat)
		if seconds and goal then return found.at[goal] end
	end
	local best, at = math.huge, nil
	for k = 1, #found.at do
		local dn, dw = found.flat[2 * k - 1] - north, found.flat[2 * k] - west
		local d = dn * dn + dw * dw
		if d < best then best, at = d, found.at[k] end
	end
	return at
end

local function SpiritTip(pin)
	UI.Tip(pin, "Spirit healer", pin.lit and "Nearest to you" or nil)
end

local function Spirit(i)
	local pin = spirits[i]
	if pin then return pin end
	pin = View.Pin("PIN_FRAME_LEVEL_SPIRIT_HEALER", SPIRIT, SpiritTip)
	UI.Mipped(pin.icon, Maps.SPIRIT)
	pin.icon:ClearAllPoints()
	pin.icon:SetPoint("CENTER")
	pin.icon:SetSize(SPIRIT, SPIRIT)
	pin.light = pin:CreateTexture(nil, "BACKGROUND")
	pin.light:SetTexture(Shy.MEDIA .. "Glow")
	pin.light:SetPoint("CENTER")
	spirits[i] = pin
	return pin
end

-- (Set only when it changes: the map is laid again often.)
local function Light(pin, on)
	if pin.lit == on then return end
	pin.lit = on
	local look, color = SPIRIT_LIGHT, SPIRIT_LIGHT.color
	pin.light:SetShown(on)
	pin.light:SetSize(SPIRIT * look.size, SPIRIT * look.size)
	pin.light:SetVertexColor(color[1], color[2], color[3], look.alpha)
	local grow = on and look.grow or 1
	pin.icon:SetSize(SPIRIT * grow, SPIRIT * grow)
end

local function Spirits(map)
	local info = Shy.MapInfo(map)
	if not (info and info.mapType == Enum.UIMapType.Zone) then return end
	local list = ns.travel and ns.travel.spirits or {}
	for i = 1, #list - 2, 3 do
		local x, y = ns.OnMap(map, list[i], list[i + 1], list[i + 2])
		if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
			usedSpirits = usedSpirits + 1
			local pin = Spirit(usedSpirits)
			pin.index = i
			Light(pin, dead and nearest == i)
			View.Stand(pin, x, y)
		end
	end
end

-- The map

local function Refresh()
	local map = View.Map()
	usedDocks, usedSpirits, laid = 0, 0, nil
	if map and View.IsOpen() and not C_Map.GetMapDisplayInfo(map) then
		if T.db.travel and not ns.Inside() then Docks(map) end
		if T.db.spirits then Spirits(map) end
		if T.db.routes then laid = Travel.Routes(map, View.Size()) end
	end
	for i = usedDocks + 1, #docks do docks[i]:Hide() end
	for i = usedSpirits + 1, #spirits do spirits[i]:Hide() end
	-- (The terrain look's world goes on past the map's edges, and the lines with it; a drawn map's end at them.)
	if lit then
		local open = map ~= nil and ns.Terrain ~= nil and ns.Terrain.Covers(map) == true
		if lit.open ~= open then
			lit.open = open
			clip:SetClipsChildren(not open)
		end
	end
	if pen then Lay() end
	if lit and lit.owner then
		lit.owner = nil
		LayLit()
	end
end

local function Relay()
	local off = laid and laidAt and math.abs(View.Scale() / laidAt - 1)
	if off and off > (View.Busy() and RELAY_MOVING or RELAY_REST) then Lay() end
end

local function Restand()
	StandDocks()
	if lit and lit.owner then
		for i = 1, lit.used or 0 do View.Stand(tags[i], tags[i].x, tags[i].y) end
		RelayLit()
	end
	for i = 1, usedSpirits do View.Stand(spirits[i], spirits[i].x, spirits[i].y) end
	Relay()
end

-- The pen a lit way is laid with, and the names standing where it sails on out of sight.
function Travel.Lit()
	local names = {}
	for i = 1, lit and lit.used or 0 do names[i] = tags[i] end
	return lit and lit.pen, names
end

-- What stands on the view now: { docks = { pin }, spirits = { pin }, routes = { flat } }.
function Travel.Shown()
	return { docks = { unpack(docks, 1, usedDocks) }, spirits = { unpack(spirits, 1, usedSpirits) }, routes = laid or {} }
end

-- While you are dead, which healer is nearest; lit as it changes.
local function Look(now)
	local was, lit = dead, nearest
	dead = UnitIsDeadOrGhost("player") == true
	nearest = dead and T.db.spirits and Travel.Nearest() or nil
	if now or was ~= dead or lit ~= nearest then
		for i = 1, usedSpirits do Light(spirits[i], dead and spirits[i].index == nearest) end
	end
end

local function Build()
	clip = CreateFrame("Frame", nil, View.Canvas())
	clip:SetAllPoints()
	clip:SetClipsChildren(true)
	clip:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_FLIGHT_ROUTES"))
	sheet = CreateFrame("Frame", nil, clip)
	sheet:SetAllPoints()
	sheet:SetFrameLevel(clip:GetFrameLevel())
	pen = Maps.Pen(sheet, "TOPLEFT", sheet, true)
	lit = { pen = Maps.Pen(sheet, "TOPLEFT", sheet, true, true) }
end

-- (Kept while the map is closed: laid again only for another map, or once something of theirs changed.)
local layer = ns.Layer({
	id = "travel",
	Use = function(on)
		if on and not pen then Build() end
		if not on then Refresh() end
	end,
	later = true,
	keep = true,
	Kept = function() return not T.db.travel or quested == Placed() end,
	Map = function()
		Look()
		Refresh()
	end,
	-- (Whether you are dead, and the healer nearest, in the first frame.)
	Open = function() lookIn = 0 end,
	Close = function()
		if lit and lit.owner then
			lit.owner = nil
			LayLit()
		end
	end,
	Scale = Restand,
	Tick = function(dt)
		lookIn = lookIn - dt
		if lookIn <= 0 then
			lookIn = LOOK
			Look()
		end
		-- (The zoom at rest: the routes and a lit way at their width again.)
		if not View.Busy() then
			Relay()
			RelayLit()
		end
	end,
})

-- Dead or alive again: the healers are lit or put out at once. (The one nearest changes only as you move.)
do
	local life = CreateFrame("Frame")
	life:RegisterEvent("PLAYER_DEAD")
	life:RegisterEvent("PLAYER_ALIVE")
	life:RegisterEvent("PLAYER_UNGHOST")
	life:SetScript("OnEvent", function()
		if not View.IsOpen() then return end
		lookIn = 0
		View.Wake()
	end)
end

ns.OnApply(function()
	if View.Again(layer) then Refresh() end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("TAXI_NODE_STATUS_CHANGED")
events:SetScript("OnEvent", function()
	wipe(routesFor)
	if View.Again(layer) then Refresh() end
end)

Shy:On("SHY_TERRAIN", function(why)
	-- (ShyWay turned off or on: its docks and flights go or come.)
	if why == "way" then
		boards = nil
		wipe(routesFor)
		if View.Again(layer) then Refresh() end
	end
	if dead and View.IsOpen() then Look(true) end
end)

-- ShyQuest drew your route again: laid again only where its numbered pins moved, while the map is up.
Shy:On("SHY_QUEST_PLACES", function()
	if View.IsOpen() and T.db.travel and quested ~= Placed() and View.Again(layer) then Refresh() end
end)

-- What your side boards is worked out a while after you log in, out of a fight, not on the map's first opening.
Shy:On("SHY_LOGIN", function()
	C_Timer.After(5, function()
		if not InCombatLockdown() then Travel.Boards() end
	end)
end)
