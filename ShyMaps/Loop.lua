-- Where a dock's boats go, looked at whole: a click on a dock (Travel.lua). Everything else on the map fades
-- (View.Focus) and the view turns to the map that holds every stop its boats call at (the continent, or the
-- world's map where they cross to another), framed close round them with room for their names. Each stop you can
-- ride to stands numbered in the order you reach it, in its color (Travel.Order: the dock's hover wears the same),
-- with its name and how long it takes. Each leg of the way is drawn as a journey is, in the color of the stop it
-- comes to, arrows along it the way the boat sails (Travel.DrawWay); where it sails out of sight (a loading screen)
-- a dashed hop carries it across; the way back to the dock is faint. A click on the map lets it go and the view
-- goes back to where it was; the wheel lets it go too, and zooms from where it is.
--
-- The view turns to the holding map in place (View.Rebase: nothing moves on screen) and glides to the trip from
-- there. A focus keeps the map the map it is, so nothing else would turn it on the way.
-- Everything stands on a stage of its own on the land, not on the lift: the terrain look's world's map is bare
-- (View.Bare: what stands on the view is out of sight there), and a trip across the sea is looked at on it.
-- The marks and their words are set once a map (Fill) and only stood again as the zoom changes; the ways are laid
-- again at their width once the zoom is far enough off (Relay), their shapes kept by Travel.Shape (open: a trip
-- is drawn whole, past the edges of the map shown).

local ADDON, ns = ...
local View = ns.View
local UI = Shy.UI
local Maps = Shy.Maps

local Loop = {}
ns.Loop = Loop

local K = {
	HOME = 3,               -- the way back to the dock, units wide (the rest: Travel.WAY.wide)
	FAINT = 0.6,            -- ... and its alpha
	MARK = 22,              -- a stop's mark
	DOCK = 24,              -- the dock's mark
	NUMBER = 12,            -- a stop's number
	NAME = 12,              -- a mark's name
	UNDER = 10,             -- ... and the line under it
	ROOM = 28,              -- units kept clear between the trip and the port's edges
	HEAD = 30,              -- ... and more at the top and the bottom, for what stands over the map there
	FOOT = 20,
	LABEL = 6,              -- from a mark's edge to its words
	BACK = 0.8,             -- seconds at most the view takes going back before all else comes in again
	MOST = 6,               -- framed no closer than this many times the map's whole size
	FILL = 0.6,             -- a trip that fills this share of its dock's zone is looked at on that zone's map
	REACH = 0.18,           -- a stop's words go away from the ways within this share of the trip's width
	NEAR = 0.25,            -- ... not counting those this share of that reach from it
	-- The change in zoom (a share) after which the ways are laid again at their width: while the zoom is under way
	-- only a large one, at rest the smallest (as the map's routes are: Travel.lua).
	MOVING = 0.45,
	REST = 0.02,
	GLOW = Shy.MEDIA .. "Glow",
	-- How often one leaves, by what it is.
	EVERY = { boat = "A boat every %s", zeppelin = "A zeppelin every %s", airboat = "An airship every %s", tram = "A tram every %s" },
}

local stage                 -- what a trip stands on: over the land, whatever the map
local sheet, pen            -- the ways
local catch                 -- over the map while a trip is shown: a click or the wheel lets it go
local held                  -- the trip shown: { board, kind, stops = { to }, ways = { { line, color, home } } }
local was                   -- the view before it: { map, x, y, zoom, following }
local pending               -- the map to go to once all else is out of sight
local leaving               -- going back: until when all else waits to come in again
local laidAt                -- the zoom the ways were laid at
local marks, usedMarks = {}, 0
local dock                  -- the dock's own mark

-- Where a place of `world` lies on map `id`, in shares of it (the world's map lays every world on it).
local function At(id, world, north, west)
	local n0, w0, n1, w1 = View.Corners(id, world)
	if not n0 or n0 == n1 or w0 == w1 then return nil end
	return (west - w0) / (w1 - w0), (north - n0) / (n1 - n0)
end

-- The map up from `id` of the given kind (Enum.UIMapType), or nil.
local function Up(id, kind)
	local info, guard = C_Map.GetMapInfo(id), 0
	while info and info.mapType > kind and guard < 8 do
		info = info.parentMapID and info.parentMapID > 0 and C_Map.GetMapInfo(info.parentMapID) or nil
		guard = guard + 1
	end
	return info and info.mapType == kind and info.mapID or nil
end

-- What is drawn for a dock: its stops (Travel.Order) and its boats' ways (Travel.Ways). nil with none.
local function Model(board)
	local ways = ns.Travel.Ways(board)
	if #ways == 0 then return nil end
	return { board = board, kind = ns.Travel.KINDS[board.kind], stops = ns.Travel.Order(board), ways = ways }
end

-- The map that holds the trip: the world's map where its boats cross to another world; else the dock's zone
-- where the trip, framed, fills K.FILL of that map's whole size (below that a map gives way to the one round it:
-- Steps.lua), else its continent. A trip is drawn past a map's edges, so the zone need not hold every stop.
local function Holder(model)
	local map, stop = View.Map(), model.board.stop
	local n1, n2, w1, w2 = stop.north, stop.north, stop.west, stop.west
	for _, way in ipairs(model.ways) do
		for _, stretch in ipairs(way.line) do
			if stretch[1] ~= stop.world then return Up(map, Enum.UIMapType.World) or map end
			for i = 2, #stretch - 1, 2 do
				n1, n2 = math.min(n1, stretch[i]), math.max(n2, stretch[i])
				w1, w2 = math.min(w1, stretch[i + 1]), math.max(w2, stretch[i + 1])
			end
		end
	end
	local zone = ns.Travel.MapAt(stop.world, stop.north, stop.west)
	local world, zn0, zw0, zn1, zw1
	if zone then world, zn0, zw0, zn1, zw1 = View.World(zone) end
	local port = View.Port()
	local pw, ph = port:GetWidth(), port:GetHeight()
	if world == stop.world and pw > 0 and ph > 0 then
		-- (Port units a yard: the zone whole, and the trip framed.)
		local whole = math.min(pw / math.abs(zw0 - zw1), ph / math.abs(zn0 - zn1))
		local framed = math.min(pw / math.max(w2 - w1, 1), ph / math.max(n2 - n1, 1))
		if framed >= whole * K.FILL then return zone end
	end
	return Up(map, Enum.UIMapType.Continent) or map
end

local function Clock(seconds)
	return ("%d:%02d"):format(math.floor(seconds / 60), math.floor(seconds % 60))
end

-- The stops

-- A mark's words: its name and a line under it, on a soft dark so they read on any ground (no box: the map shows
-- round it).
local function Words(frame)
	local words = CreateFrame("Frame", nil, frame)
	words:SetSize(1, 1)
	frame.words = words
	frame.name = UI.Words(words, UI.NameFont(K.NAME, "OUTLINE"), nil, { world = true, wrap = false })
	frame.under = UI.Words(words, UI.NameFont(K.UNDER, "OUTLINE"), UI.colors.dim, { world = true, wrap = false })
	local back = words:CreateTexture(nil, "BACKGROUND", nil, -7)
	back:SetTexture(K.GLOW)
	back:SetVertexColor(0, 0, 0, 0.72)
	back:SetPoint("TOPLEFT", -14, 9)
	back:SetPoint("BOTTOMRIGHT", 14, -9)
end

-- Its words on `side` of the mark ("left" or "right"), as wide as the wider line, level with it.
local function Side(frame, side)
	local words, name, under = frame.words, frame.name, frame.under
	local wide = math.max(name:GetStringWidth(), under:GetStringWidth())
	local tall = name:GetStringHeight() + (under:GetText() ~= "" and under:GetStringHeight() + 1 or 0)
	words:SetSize(math.max(wide, 1), math.max(tall, 1))
	local edge = side == "left" and "RIGHT" or "LEFT"
	words:ClearAllPoints()
	words:SetPoint(edge, frame, side == "left" and "LEFT" or "RIGHT", side == "left" and -K.LABEL or K.LABEL, 0)
	name:ClearAllPoints()
	name:SetPoint("TOP" .. edge, words, "TOP" .. edge, 0, 0)
	name:SetJustifyH(edge)
	under:ClearAllPoints()
	under:SetPoint("TOP" .. edge, name, "BOTTOM" .. edge, 0, -1)
	under:SetJustifyH(edge)
	frame.side, frame.wide = side, wide
end

-- Which side of a stop at (x, y) its words go: away from the ways that run beside it, by how much of them does
-- (art pixels; reach: how far either way counts). The pier's own few yards don't count: where the ways go does.
-- At the right where neither side has more.
local function Away(x, y, reach, map, w, h)
	local right, left = 0, 0
	for _, way in ipairs(held.ways) do
		local shape = ns.Travel.Shape(way.line, map, w, h, true)
		for i = 1, shape.n do
			local flat = shape[i].flat
			for j = 1, #flat - 3, 2 do
				local ax, ay, bx, by = flat[j], flat[j + 1], flat[j + 2], flat[j + 3]
				local length = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
				local parts = math.max(1, math.ceil(length / (reach / 4)))
				for p = 1, parts do
					local f = (p - 0.5) / parts
					local dx, dy = ax + (bx - ax) * f - x, ay + (by - ay) * f - y
					if math.abs(dy) < reach / 2 and math.abs(dx) < reach and math.abs(dx) > reach * K.NEAR then
						if dx > 0 then right = right + length / parts else left = left + length / parts end
					end
				end
			end
		end
	end
	return right > left and "left" or "right"
end

-- A stop: the family's mark in its color, its number written on it.
local function Mark(i)
	local mark = marks[i]
	if mark then return mark end
	mark = View.Pin("PIN_FRAME_LEVEL_GROUP_MEMBER", K.MARK)
	mark:SetParent(stage)
	mark:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_GROUP_MEMBER") + 6)
	mark.icon:Hide()
	mark.badge = Maps.Mark(mark, K.MARK)
	mark.badge:SetPoint("CENTER")
	mark.number = UI.Words(mark.badge, K.NUMBER, nil, { world = true, justify = "CENTER" })
	Shy.Theme.Centre(mark.number, mark.badge)
	Words(mark)
	marks[i] = mark
	return mark
end

local function Dock()
	if dock then return dock end
	dock = View.Pin("PIN_FRAME_LEVEL_GROUP_MEMBER", K.DOCK)
	dock:SetParent(stage)
	dock:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_GROUP_MEMBER") + 7)
	dock.icon:Hide()
	dock.mark = Maps.Mark(dock, K.DOCK)
	dock.mark:SetPoint("CENTER")
	Words(dock)
	return dock
end

-- How often one leaves the dock, said: a round of its boat, the wait being half of one. Nothing where its boats
-- don't all leave as often.
local function Every()
	local wait
	for _, to in ipairs(held.stops) do
		local each = to.ride and to.ride.wait
		if not each or each <= 0 or (wait and wait ~= each) then return "" end
		wait = each
	end
	local says = wait and K.EVERY[held.board.kind]
	return says and says:format(Clock(wait * 2)) or ""
end

-- The marks of the trip held on the map shown: what each says, where it is and which side its words go. Set once
-- a map; Stand keeps them where they are as the zoom changes.
local function Fill(map, w, h)
	local x1, x2 = math.huge, -math.huge
	for _, way in ipairs(held.ways) do
		local shape = ns.Travel.Shape(way.line, map, w, h, true)
		x1, x2 = math.min(x1, shape.x1), math.max(x2, shape.x2)
	end
	local reach = math.max(x2 - x1, 1) * K.REACH
	usedMarks = 0
	for _, to in ipairs(held.stops) do
		local x, y = At(map, to.stop.world, to.stop.north, to.stop.west)
		if x then
			usedMarks = usedMarks + 1
			local mark = Mark(usedMarks)
			mark.badge:Set(nil, to.color, false)
			UI.Ink(mark.number, to.color)
			mark.number:SetText(tostring(to.n))
			mark.name:SetText(to.town)
			local said = ns.Travel.Time(to) or ""
			if #to.via > 0 then said = said .. (said ~= "" and ", " or "") .. "after " .. to.via[#to.via].name end
			mark.under:SetText(said)
			Side(mark, Away(x * w, y * h, reach, map, w, h))
			mark.at, mark.ay = x, y
		end
	end
	local stop = held.board.stop
	local here = Dock()
	here.at, here.ay = At(map, stop.world, stop.north, stop.west)
	here.mark:Set(held.kind.sign, held.kind.color)
	here.name:SetText(stop.name or "")
	here.under:SetText(Every())
	if here.at then Side(here, Away(here.at * w, here.ay * h, reach, map, w, h)) end
end

local function Stand()
	for i = 1, usedMarks do View.Stand(marks[i], marks[i].at, marks[i].ay) end
	for i = usedMarks + 1, #marks do marks[i]:Hide() end
	if dock then View.Stand(dock, held and dock.at, held and dock.ay) end
end

-- The ways, on the map shown at its zoom.
local function Draw()
	local map = View.Map()
	local w, h = View.Size()
	local s = View.Scale()
	Maps.Begin(pen, 1 / (s or 1))
	if held and map and w then
		-- (The way back first, under the ways out.)
		for _, way in ipairs(held.ways) do
			if way.home then ns.Travel.DrawWay(pen, way.line, map, w, h, way.color, K.HOME, true, K.FAINT) end
		end
		for _, way in ipairs(held.ways) do
			if not way.home then ns.Travel.DrawWay(pen, way.line, map, w, h, way.color, nil, true) end
		end
	end
	Maps.Finish(pen)
	laidAt = s
end

-- Everything drawn, on the map shown: a new trip, or a new map.
local function Lay()
	local map = View.Map()
	local w, h = View.Size()
	if held and map and w then
		Fill(map, w, h)
	else
		usedMarks = 0
	end
	Stand()
	Draw()
end

local function Relay()
	if not (held and laidAt) then return end
	if math.abs(View.Scale() / laidAt - 1) > (View.Busy() and K.MOVING or K.REST) then Draw() end
end

-- Framing: all of the trip (its ways, hops and all, and its stops) inside the port with K.ROOM clear round it
-- (more at the top and the bottom: K.HEAD, K.FOOT), room kept on each side for the words of the stops there, and
-- the zoom no closer than K.MOST.
local function Frame()
	if not held then return end
	local map = View.Map()
	local w, h = View.Size()
	local port = View.Port()
	local pw, ph = port:GetWidth(), port:GetHeight()
	local fit = View.Fit()
	if not (map and w and fit and pw > 0 and ph > 0) then return end
	local x1, x2, y1, y2 = math.huge, -math.huge, math.huge, -math.huge
	for _, way in ipairs(held.ways) do
		local shape = ns.Travel.Shape(way.line, map, w, h, true)
		x1, x2, y1, y2 = math.min(x1, shape.x1 / w), math.max(x2, shape.x2 / w), math.min(y1, shape.y1 / h), math.max(y2, shape.y2 / h)
	end
	-- (Each stop's words stand on one side of it: room on each side for the widest there.)
	local wide = { left = 0, right = 0 }
	local function Room(frame)
		if not (frame and frame.at) then return end
		x1, x2, y1, y2 = math.min(x1, frame.at), math.max(x2, frame.at), math.min(y1, frame.ay), math.max(y2, frame.ay)
		if frame.side then wide[frame.side] = math.max(wide[frame.side], frame.wide + K.LABEL) end
	end
	for i = 1, usedMarks do Room(marks[i]) end
	Room(dock)
	if x1 > x2 then return end
	local left, right = K.ROOM + K.MARK / 2 + wide.left, K.ROOM + K.MARK / 2 + wide.right
	local top, bottom = K.ROOM + K.MARK / 2 + K.HEAD, K.ROOM + K.MARK / 2 + K.FOOT
	local k = math.min((pw - left - right) / math.max((x2 - x1) * w, 1), (ph - top - bottom) / math.max((y2 - y1) * h, 1))
	k = math.min(k, View.Deep() or fit * K.MOST, fit * K.MOST)
	View.Glide((x1 + x2) / 2 + (right - left) / 2 / (w * k), (y1 + y2) / 2 + (bottom - top) / 2 / (h * k), k / fit)
end

-- Showing one, and letting it go

local function Unfocus()
	leaving = nil
	View.Focus(false)
end

-- The view turned to map `id` where it is, nothing moving on screen; shown whole where it can't be turned.
local function Turn(id)
	if id ~= View.Map() and not View.Rebase(id) then View.Show(id, "whole") end
end

-- back: the view goes back to where it was, and all else comes in again once it is there.
local function Let(back)
	if not held then return end
	held, pending = nil, nil
	if catch then catch:Hide() end
	Lay()
	if back and was then
		View.Focus(true, nil)
		leaving = GetTime() + K.BACK
		Turn(was.map)
		if not (was.following and View.Seek(was.zoom)) then View.Glide(was.x, was.y, was.zoom) end
	else
		Unfocus()
	end
	was = nil
end

-- The view on the trip, once all else is out of sight: turned to the map that holds it, and framed.
local function Go()
	local target = pending
	pending = nil
	Turn(target)
	Frame()
end

-- Shows where a dock's boats go (a board of Travel.Boards). False where there is nothing to draw.
function Loop.Show(board)
	if not (pen and board and View.IsOpen()) then return false end
	local model = Model(board)
	if not model then return false end
	if held then Let(false) end
	if leaving then Unfocus() end
	local x, y = View.Center()
	was = { map = View.Map(), x = x, y = y, zoom = View.Scale() / View.Fit(), following = View.Following() }
	held = model
	pending = Holder(model)
	View.Focus(true, nil)
	catch:Show()
	Lay()
	return true
end

function Loop.Let() Let(true) end
-- What is over the map while a trip is shown, to take a click or the wheel.
function Loop.Catch() return catch end

-- What is shown: the trip held (nil: none), how many strokes are drawn, and how many stops stand.
function Loop.Shown()
	return held, pen and pen.lines.used or 0, usedMarks
end

-- The marks standing: each stop's, and the dock's.
function Loop.Marks()
	local out = {}
	for i = 1, usedMarks do out[i] = marks[i] end
	return out, held and dock or nil
end

local function Tick()
	if pending and View.Clear() then Go() end
	if leaving and (GetTime() >= leaving or not View.Busy()) then Unfocus() end
	-- (The zoom at rest: the ways at their width again.)
	if held and not View.Busy() then Relay() end
end

local function Build()
	stage = CreateFrame("Frame", nil, View.Land())
	stage:SetAllPoints()
	stage:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_FLIGHT_ROUTES"))
	sheet = CreateFrame("Frame", nil, stage)
	sheet:SetAllPoints()
	sheet:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_FLIGHT_ROUTES"))
	pen = Maps.Pen(sheet, "TOPLEFT", sheet, true, true)
	catch = CreateFrame("Frame", nil, View.Chrome())
	catch:SetAllPoints()
	catch:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 20)
	catch:EnableMouse(true)
	catch:EnableMouseWheel(true)
	catch:SetScript("OnMouseDown", function() Let(true) end)
	-- (The wheel lets it go and zooms from where it is, as the map's own wheel does.)
	catch:SetScript("OnMouseWheel", function(_, delta)
		Let(false)
		local port = View.Port()
		local wheel = port:GetScript("OnMouseWheel")
		if wheel then wheel(port, delta) end
	end)
	catch:Hide()
end

-- (Not one that comes in after the opening: nothing is drawn until a dock is clicked.)
ns.Layer({
	id = "loop",
	Use = function(on)
		if on and not pen then Build() end
		if not on then Let(false) end
	end,
	Map = function() if held then Lay() end end,
	Scale = function()
		if not held then return end
		Stand()
		Relay()
	end,
	Tick = Tick,
	Close = function()
		Let(false)
		if leaving then Unfocus() end
	end,
})
