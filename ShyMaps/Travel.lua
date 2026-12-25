-- Docks (boats, zeppelins, airships, the tram), flight routes and spirit healers on the map.
--
-- Docks and flight routes come from ShyWay. Without it Shy.Way is a stand-in with empty data, so there are none. It can
-- be switched on or off mid-session (SHY_TERRAIN with "way"). Spirit healers come from Data/Travel.lua.
--
-- Words used here:
--   board    a dock: one stop and one kind of ride. Two kinds at one stop are two boards
--   ride     from ShyWay: one trip from a stop to another. Its `line` is the way it goes, as a list of stretches
--   stretch  { world, north, west, north, west, ... }. A line has a new one after each loading screen, which can be on
--            another continent (`world` is its instance ID)
--   way      a line with its color, ready to draw (Travel.Ways)
--   shape    a line turned into pieces in art pixels for one map (Travel.Shape)
--   lit      the ways drawn while the mouse is on a dock or flight point (Travel.Light)
-- "Art pixels" are pixels of the map's art. Divide by the scale (s) to turn screen units into them.

local ADDON, ns = ...
local T, View = ns.T, ns.View
local UI = Shy.UI
local Maps = Shy.Maps

local Travel = {}
ns.Travel = Travel

local MARK = ns.MarkSide("flight")   -- size of a dock's icon
local GAP = 0.1             -- space between marks moved apart, as a share of their size
local PASSES = 8            -- how often Apart tries again if some still overlap
local SPIRIT = ns.MarkSide("spirit")   -- size of a spirit healer's icon
-- The nearest healer while you're dead. size: the glow's size, times the icon's. grow: how much larger the icon gets.
local SPIRIT_LIGHT = { color = Shy.Theme.SIGN.spirit, size = 2.4, alpha = 0.6, grow = 1.3 }
local ROUTE_THICK, ROUTE_ALPHA = 1.4, 0.42
local BEND = 1.2            -- how far a simplified line may be off, in art pixels
-- Lines are redrawn when the zoom has changed by this share since the last time. During a zoom that's rare, because
-- redrawing them all is slow.
local RELAY_MOVING, RELAY_REST = 0.45, 0.02
local LOOK = 1              -- seconds between checks of whether you're dead and which healer is nearest
local TRAVEL = Shy.Theme.TRAVEL.flight   -- the flight routes' color
-- The arc drawn across a loading screen (a "hop"). rise: its height as a share of its length. pieces: how many
-- segments. The rest is explained at Bend.
local ARC = { rise = 0.08, pieces = 18, across = 0.3, over = 0.72, apart = 1.2 }
-- How ways are drawn, in screen units:
--   wide     width of a line                    least    points closer together than this are skipped
--   hop      width of a hop's dashes            dash, gap, faint    their length, spacing and alpha
--   lead     dashes that fade in before a line that starts out of sight
--   arrow    length of an arrow                 every    distance between arrows
--   spread   width of its wings, as a share of its length    wing    their thickness
-- And in art pixels:
--   inset    lines are cut this far inside the map's edge
--   heading  how much of a line's end is used to work out its direction
local WAY = { wide = 4.2, least = 3, hop = 2.2, dash = 8, gap = 7, faint = 0.9, lead = 3, arrow = 11, every = 120,
	spread = 0.55, wing = 2.6, inset = 6, heading = 8 }
Travel.WAY = WAY

local BOARDED = { boat = true, zeppelin = true, airboat = true, tram = true }
-- Name and color of each kind of ride. Read when used, because ShyWay can load after this file.
local KINDS = setmetatable({}, { __index = function(_, kind) return Shy.Way.RIDES[kind] end })
Travel.KINDS = KINDS

-- Docks

local boards                -- from Travel.Boards
local docks, usedDocks = {}, 0
local places = {}           -- x, y, x, y, ... of the docks shown, for Apart

-- Moves overlapping marks apart, in place. list: { x, y, x, y, ... } in map shares. w, h: the art's size. size: a
-- mark's size in art pixels.
local function Apart(list, w, h, size)
	local need, n = size * (1 + GAP), #list / 2
	for _ = 1, PASSES do
		local moved = false
		for i = 1, n - 1 do
			for j = i + 1, n do
				local dx, dy = (list[2 * j - 1] - list[2 * i - 1]) * w, (list[2 * j] - list[2 * i]) * h
				local d = math.sqrt(dx * dx + dy * dy)
				if d < need * 0.999 then
					if d < 1e-6 then dx, dy, d = 1, 0, 1 end   -- on the same spot: move them sideways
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

-- Your faction's docks:
-- { kind, stop, continent, north, west, to = { { town, stop, continent, north, west, ride }, ... } }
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

-- The zone map of a world position, or nil if it has none.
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

-- The lit ways
--
-- Travel.Light(owner, color, lines [, colors, names]) draws lines until Travel.Unlight(owner). owner: the frame under
-- the mouse. colors, names: one for each line. A line that leaves the map gets its name written at the end (a "tag").
local lit                   -- { pen, owner, color, lines, colors, names, at, used, open }. at: the zoom it was drawn at.
                            -- used: how many tags. open: lines can go past the map's edges
local tags = {}
-- gap: from the end of the line. pad: space kept clear around it. step: distance between the points in `looks`. mark: a
-- mark or tag underneath counts as this many of those points.
local TAG = { font = UI.TYPE.note, gap = 5, tall = 13, pad = 3, step = 6, mark = 8 }
local looks = { n = 0 }     -- points along the lit lines, in art pixels: x, y, x, y, ... For finding free spots.
local ends = { n = 0 }      -- lines that need a tag: piece, name, color, piece, name, color, ...

-- Fills `looks`, once after each LayLit.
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

-- How much a box would cover: lines, docks and the first `named` tags. Everything is in art pixels. unit: art pixels
-- per screen unit.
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

-- Places a tag at the end of a piece. It tries past the end first, then both sides of it, and takes the one that covers
-- the least. Returns false if none fits on the map.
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
	local unit = View.Grow() / s   -- art pixels per screen unit
	local across = math.abs(dx) >= math.abs(dy)
	local best, least
	for choice = 1, 3 do
		-- The text's top left from the end of the line, in screen units, with y down.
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
		-- Beside the end, it can be moved back onto the map.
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

-- Draws the lit lines and their tags, or clears them without an owner.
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

-- Draws the lit lines again if the zoom has changed enough.
local function RelayLit()
	if not (lit and lit.owner and lit.at) then return end
	if math.abs(View.Scale() / lit.at - 1) > (View.Busy() and RELAY_MOVING or RELAY_REST) then LayLit() end
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

-- "3:04", or "about 3:04" if it's an estimate. nil if it isn't known. to: from Travel.Order.
function Travel.Time(to)
	local seconds = to.seconds
	return seconds and seconds > 0 and ((to.sure and "" or "about ") .. Clock(seconds)) or nil
end

-- Travel.Order(board) returns where a dock's rides go, soonest first:
-- { { town, stop, ride, seconds, sure, via, color, n }, ... }. seconds: with the wait. sure: false for an estimate. via:
-- the stops on the way. n: the place in the order. It's cached on the board and sorted again when the times change.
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
	board.ways, board.said = nil, nil   -- cached by Travel.Ways and Said, and out of date now
	return order
end

-- The lines to draw for a dock: { { line, color, home, from, to }, ... }, cached on the board. Each leg of a boat's
-- round has the color of the stop it goes to. home: a leg you wouldn't take, like the way back to the dock. A boat with
-- only two stops comes back the way it went, so its way back is left out.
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
	-- Each leg once. The colored ones go first, so they win over another boat's way home.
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

-- A dock's tooltip and the lines to light: { content, lines, colors, names }, cached on the board.
local function Said(board)
	local order = Travel.Order(board)
	local said = board.said
	if said then return said end
	local kind = KINDS[board.kind]
	local rows = {}
	for _, to in ipairs(order) do
		rows[#rows + 1] = { glyph = "go", tint = to.color, text = to.town, name = true, right = Travel.Time(to) }
		if #to.via > 0 then
			local names = {}
			for _, stop in ipairs(to.via) do names[#names + 1] = stop.name end
			rows[#rows + 1] = { text = "Stay aboard past " .. table.concat(names, ", "), quiet = true, indent = 1 }
		end
	end
	local town = board.stop and board.stop.name
	said = { lines = {}, colors = {}, names = {},
		content = { title = town or kind.word, strip = town and kind.word or nil, sections = { { rows = rows } } } }
	for _, way in ipairs(Travel.Ways(board)) do
		if not way.home then
			local n = #said.lines + 1
			said.lines[n], said.colors[n], said.names[n] = way.line, way.color, way.to and way.to.name or false
		end
	end
	board.said = said
	return said
end

-- The four corners of a dock's mark where its tooltip can go: { the tooltip's point, the mark's point, x and y
-- direction }. We take the one that covers the least. Each point of `looks` counts 1, a point on a tag `name`, another
-- dock `mark`, and being off the screen `off`. gap: from the mark. pad: space kept clear around the tooltip.
local CORNER = { gap = 6, pad = 8, name = 3, mark = 4, off = 1e6,
	{ "BOTTOMLEFT", "TOPRIGHT", 1, -1 }, { "BOTTOMRIGHT", "TOPLEFT", -1, -1 },
	{ "TOPLEFT", "BOTTOMRIGHT", 1, 1 }, { "TOPRIGHT", "BOTTOMLEFT", -1, 1 } }
-- For each corner: { left, top, right, bottom } of the tooltip there, `hits` it covers, and `opts` for Shy.Hover.Show.
local corners = {}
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

-- The best corner for a tooltip of this size, as an index into CORNER. wide, tall: in UIParent's units. All the rest is
-- in the view's units, from its top left with y down.
local function Corner(pin, wide, tall)
	local port, s, map = View.Port(), View.Scale(), View.Map()
	local w, h = View.Size()
	if not (lit and lit.owner == pin and lit.lines and map and w and pin.x) then return 1 end
	local k = port:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local px, py = View.ToPort(pin.x, pin.y)
	local half, grow = MARK * View.Grow() / 2, View.Grow()
	local gap, cw, ch, pad = CORNER.gap / k, wide / k, tall / k, CORNER.pad / k
	-- The screen's edges.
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
	-- Show it once to learn its size.
	corners[1].opts.at[2] = pin
	local card = Shy.Hover.Show(pin, said.content, corners[1].opts)
	local best = card and Corner(pin, card:GetWidth(), card:GetHeight()) or 1
	if best ~= 1 then
		corners[best].opts.at[2] = pin
		Shy.Hover.Show(pin, said.content, corners[best].opts)
	end
	pin.corner = best
end

-- Shows the whole trip (Loop.lua), or, if there's nothing to draw, the map it goes to.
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

-- Places the docks shown. ax, ay: a dock's real place.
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

-- A dock is left out if one of ShyQuest's route pins is on it, because that pin already shows the ride's icon.
-- `quested` is a number that changes when those pins move.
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
			pin.goes = nil   -- the map a click opens if there's no trip to show
			if #board.to == 1 then
				local to = board.to[1]
				if to.there == nil then to.there = MapAt(to.continent, to.north, to.west) or false end
				local there = to.there or nil
				if there ~= map then pin.goes = there end
			end
			pin.ax, pin.ay = x, y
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
local routesFor = {}        -- map -> Travel.Routes' result
local laid, laidAt          -- the routes drawn, and at what zoom

-- Removes points from a line (Douglas-Peucker). bend: how far the result may be off.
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

-- A line's shape
--
-- Travel.Shape(line, map, w, h [, open]) -> { n, [1..n] = piece, length, out, x1, y1, x2, y2 }, in art pixels. w, h: the
-- art's size. out: the piece that needs a tag. x1 to y2: the box around it all.
--   piece  { flat = { x, y, ... }, along, length, dx, dy, hop, inn, out, cut, off }
--     along   the distance along the piece to each point
--     dx, dy  its direction at the end
--     hop     it's the arc across a loading screen
--     inn     it starts out of sight: on another continent, or off the map's edge (`cut` too)
--     out     it goes on out of sight. With `off` it does end here, but past the map's edge
-- Only the world map can show more than one continent. On other maps, stretches on another continent are left out.
-- Lines are cut at the map's edge unless `open`.

-- How much of the line from a to b is inside a box, as a share, and where along it (0 to 1) it crosses the box's edge.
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

-- The control point of a hop's curve, which decides how it bends. from, to: the continents, only on the world map.
--
-- Normally it bends to the left, so the ways there and back don't overlap. But some would cross a whole continent:
-- Auberdine's boats leave to the west and arrive in the east. Those go around the continent's north or south end,
-- whichever is closer to the dock. ARC.across: how much of the hop must be over the continent for that. ARC.over: how
-- far out toward its end the curve goes. ARC.apart: how much farther on the way back.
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
				local y = pass == 1 and ay or by   -- the end of the hop on this continent
				most, at, edge, near = share, leaves, y < (y1 + y2) / 2 and y1 or y2, y
			end
		end
	end
	if not at then return mx, my end
	-- `through` is the height the curve should have at `at`. Solve the quadratic curve for its control point.
	local through = near + (edge - near) * ARC.over * (bx < ax and ARC.apart or 1)
	local u = 1 - at
	return (ax + bx) / 2, (through - u * u * ay - at * at * by) / (2 * u * at)
end

-- The points of a quadratic curve from a to b with the control point m.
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

-- Where the line from a point on the art (ix, iy) to one off it (ox, oy) has to be cut.
local function Leaves(ix, iy, ox, oy, w, h)
	local t, dx, dy, inset = 1, ox - ix, oy - iy, WAY.inset
	if dx > 0 then t = math.min(t, (w - inset - ix) / dx) elseif dx < 0 then t = math.min(t, (inset - ix) / dx) end
	if dy > 0 then t = math.min(t, (h - inset - iy) / dy) elseif dy < 0 then t = math.min(t, (inset - iy) / dy) end
	t = math.max(0, t)
	return ix + dx * t, iy + dy * t
end

-- Cuts a line to the art, from the first point on it to the last. Returns the line, whether its start was cut, and
-- whether its end was. nil if none of it is on the art.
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

-- Whether it's the world map, with all continents on it.
local function Whole(map)
	local info = Shy.MapInfo(map)
	return info ~= nil and info.mapType <= Enum.UIMapType.World
end

-- Adds a piece to a shape and returns it.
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
	-- The direction at the end, measured over WAY.heading pixels. The last two points alone can be very close.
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
	local last, on          -- the last piece added, and whether the next can connect to it (its end wasn't cut)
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
			piece.inn = not hopped and (cutStart or k > 1)
			piece.cut = cutStart
			if cutEnd then piece.out, shape.out = true, piece end
			last, on = piece, not cutEnd
		else
			-- This stretch isn't on the map, so the line goes out of sight after the piece before.
			if last and on then last.out, shape.out = true, last end
			on = false
		end
	end
	-- An open line can end past the map's edge, where there's no mark, so it needs a tag as well.
	if last and on and not shape.out then
		local flat = last.flat
		local x, y = flat[#flat - 1], flat[#flat]
		if x < 0 or x > w or y < 0 or y > h then last.off, shape.out = true, last end
	end
	return shape
end

-- Caches line -> shape for one map (`shaped`).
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

-- Drawing a line
--
-- Travel.DrawWay(pen, line, map, w, h, color [, wide, open, faint]) -> its shape. Call it between Maps.Begin(pen, 1 / s)
-- and Maps.Finish(pen). wide: the line's width (WAY.wide). open: see Travel.Shape. faint: alpha (1).
local JOURNEY = Maps.JOURNEY

-- The point `far` pixels along a piece and its direction there: x, y, dx, dy, i. Pass i back as `from` when the next
-- point is farther along, to start searching there.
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

-- An arrow pointing along dx, dy.
local function Head(pen, x, y, dx, dy, size, color, alpha)
	local bx, by = x - dx * size / 2, y - dy * size / 2
	local nx, ny = -dy * size * WAY.spread, dx * size * WAY.spread
	local tx, ty = x + dx * size / 2, y + dy * size / 2
	Maps.Segment(pen, bx + nx, by + ny, tx, ty, WAY.wing, alpha, color, nil, JOURNEY)
	Maps.Segment(pen, tx, ty, bx - nx, by - ny, WAY.wing, alpha, color, nil, JOURNEY)
end

-- A solid line. Points closer than WAY.least are joined, because segments that short aren't drawn.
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

-- A dashed line, with a dash at each end.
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

-- Dashes that fade in before a line that starts out of sight.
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
	-- Arrows along the line, measured in screen units. None near its end, where there's a mark or an arrow already.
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

-- The flight points you know on a map's continent: { [nodeID] = true }.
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

-- The flight routes between points you know, as lines in art pixels. w, h: the art's size.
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
					-- A route listed in both directions is drawn once.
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

-- Draws the flight routes for the current zoom.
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
-- ns.travel.spirits is a flat list: continent, north, west, continent, north, west, ... A healer's index is where its
-- three values start.
local nearest               -- the index of the healer nearest to you while you're dead
local dead = false
local goals = {}            -- continent -> { flat = { north, west, ... }, at = { index, ... } }
local lookIn = 0            -- seconds until the next Look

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

local function Here()
	return Shy.Here(true)
end

-- The index of the nearest healer: the quickest to walk to if ShyWay can tell, else the closest in a straight line.
function Travel.Nearest()
	local continent, north, west = Here()
	if not continent then return nil end
	local found = Goals(continent)
	if #found.at == 0 then return nil end
	if Shy.Way.Has(continent) then
		-- nil while ShyWay is still working it out.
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

-- Marks a healer as the nearest.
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
	-- The terrain look has ground past the map's edges, so lines can go on there too.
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

-- Returns the pen the lit lines are drawn with, and the tags shown.
function Travel.Lit()
	local names = {}
	for i = 1, lit and lit.used or 0 do names[i] = tags[i] end
	return lit and lit.pen, names
end

-- What's shown now: { docks = { pin }, spirits = { pin }, routes = { line } }.
function Travel.Shown()
	return { docks = { unpack(docks, 1, usedDocks) }, spirits = { unpack(spirits, 1, usedSpirits) }, routes = laid or {} }
end

-- Checks whether you're dead and which healer is nearest. now: update the marks even if nothing changed.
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

-- keep, Kept: reopening the same map doesn't lay it all again while Kept returns true.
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
		if not View.Busy() then
			Relay()
			RelayLit()
		end
	end,
})

-- Look at once when you die or come back to life. The view's Tick may be asleep while you stand still.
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
	-- "way": ShyWay was switched on or off. The other reasons can only change which healer is nearest.
	if why == "way" then
		boards = nil
		wipe(routesFor)
		if View.Again(layer) then Refresh() end
	end
	if dead and View.IsOpen() then Look(true) end
end)

-- ShyQuest drew your route again.
Shy:On("SHY_QUEST_PLACES", function()
	if View.IsOpen() and T.db.travel and quested ~= Placed() and View.Again(layer) then Refresh() end
end)

-- Finds the docks ahead of time, so opening the map for the first time is faster.
Shy:On("SHY_LOGIN", function()
	C_Timer.After(5, function()
		if not InCombatLockdown() then Travel.Boards() end
	end)
end)
