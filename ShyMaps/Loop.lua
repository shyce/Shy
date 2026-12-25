-- Clicking a dock (Travel.lua) shows where its boats go. The rest of the map fades out (View.Focus), and the view zooms
-- to fit the whole trip, with the stops numbered in the order you reach them. A click goes back to where you were. The
-- mouse wheel also ends it, and zooms from there.
--
-- A trip is one dock's round: `stops` are where you can get off (Travel.Order), `ways` the lines between them
-- (Travel.Ways). It's drawn on `stage`, on the land, and not with the other pins, because the terrain look hides pins
-- on the world map and a trip across the sea is shown there.

local ADDON, ns = ...
local View = ns.View
local UI = Shy.UI
local Maps = Shy.Maps

local Loop = {}
ns.Loop = Loop

local K = {
	HOME = 3,               -- line width of the way back to the dock (the others use Travel.WAY.wide)
	FAINT = 0.6,            -- its alpha
	MARK = 22,              -- size of a stop's mark
	DOCK = ns.MarkSide("way"),   -- size of the dock's icon
	NUMBER = 12,            -- font sizes: a stop's number, its name, and the line under it
	NAME = 12,
	UNDER = 10,
	ROOM = 28,              -- space between the trip and the edges of the map area
	HEAD = 30,              -- extra space at the top and bottom, for the controls there
	FOOT = 20,
	LABEL = 6,              -- gap between a mark and its text
	BACK = 0.8,             -- the longest wait, in seconds, before the rest of the map fades back in
	MOST = 6,               -- the closest zoom (1 shows the whole map)
	FILL = 0.6,             -- if the trip fills this much of the dock's zone, show it on the zone's map
	REACH = 0.18,           -- lines within this share of the trip's width decide which side a stop's text goes
	NEAR = 0.25,            -- lines closer than this share of that distance don't count
	-- Lines are redrawn when the zoom has changed by this share since the last time.
	MOVING = 0.45,          -- while zooming
	REST = 0.02,            -- once it stops
	GLOW = Shy.MEDIA .. "Glow",
	EVERY = { boat = "A boat every %s", zeppelin = "A zeppelin every %s", airboat = "An airship every %s", tram = "A tram every %s" },
}

local stage                 -- the parent of everything drawn here
local sheet, pen            -- the lines
local catch                 -- covers the map while a trip is shown, to end it on a click or the wheel
local held                  -- the trip shown: { board, kind, stops = { to }, ways = { { line, color, home } } }
local was                   -- the view before it: { map, x, y, zoom, following }
local pending               -- the map to switch to once the rest has faded out
local leaving               -- when the rest fades back in, at the latest. Set while the view goes back
local laidAt                -- the zoom the lines were drawn at
local marks, usedMarks = {}, 0
local dock                  -- the dock's mark

-- Turns a world position into map shares. Unlike ns.OnMap, it works on the world map.
local function At(id, world, north, west)
	local n0, w0, n1, w1 = View.Corners(id, world)
	if not n0 or n0 == n1 or w0 == w1 then return nil end
	return (west - w0) / (w1 - w0), (north - n0) / (n1 - n0)
end

-- The nearest parent of a map (or itself) of a given Enum.UIMapType. The guard stops a loop in the parents.
local function Up(id, kind)
	local info, guard = Shy.MapInfo(id), 0
	while info and info.mapType > kind and guard < 8 do
		info = info.parentMapID and info.parentMapID > 0 and Shy.MapInfo(info.parentMapID) or nil
		guard = guard + 1
	end
	return info and info.mapType == kind and info.mapID or nil
end

local function Model(board)
	local ways = ns.Travel.Ways(board)
	if #ways == 0 then return nil end
	return { board = board, kind = ns.Travel.KINDS[board.kind], stops = ns.Travel.Order(board), ways = ways }
end

-- The map to show a trip on: the world map if it crosses to another continent, the dock's zone if the trip fills enough
-- of it (K.FILL), else the continent. Any smaller in the zone, and the map would step out to the continent anyway
-- (Steps.lua). Lines can run past a map's edges, so the zone doesn't have to hold every stop.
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
		-- Screen units per yard, with the whole zone shown and with just the trip.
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

-- Adds a mark's text: a name and a line under it, over a soft shadow.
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

-- Puts the text to the "left" or "right" of the mark.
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

-- Which side of a stop its text goes: the one with less line beside it. x, y and reach are in art pixels. Each piece
-- of line is split up so a long one counts only where it's near. Lines right at the stop are ignored, as they don't
-- show which way the boat goes.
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
	Words(dock)
	return dock
end

-- "A boat every 4:10", or "" if the dock's boats differ. `wait` is the average wait, so half of the real interval.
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

-- Sets up the marks for the map shown. Only needed for a new trip or map: when the zoom changes, Stand is enough.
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
	Shy.Art.Set(here.icon, held.board.kind)
	here.name:SetText(stop.name or "")
	here.under:SetText(Every())
	if here.at then Side(here, Away(here.at * w, here.ay * h, reach, map, w, h)) end
end

local function Stand()
	for i = 1, usedMarks do View.Stand(marks[i], marks[i].at, marks[i].ay) end
	for i = usedMarks + 1, #marks do marks[i]:Hide() end
	if dock then View.Stand(dock, held and dock.at, held and dock.ay) end
end

-- Draws the lines for the current zoom.
local function Draw()
	local map = View.Map()
	local w, h = View.Size()
	local s = View.Scale()
	Maps.Begin(pen, 1 / (s or 1))
	if held and map and w then
		-- The way back first, so it's underneath.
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

-- For a new trip or a new map. Clears everything when there's no trip.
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

-- Zooms to fit the whole trip and its text.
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
	-- The widest text on each side.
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

-- Starting and ending a trip

local function Unfocus()
	leaving = nil
	View.Focus(false)
end

-- Switches the map. View.Rebase does it without anything moving on screen, but not between all maps.
local function Turn(id)
	if id ~= View.Map() and not View.Rebase(id) then View.Show(id, "whole") end
end

-- Ends the trip. back: also return to the view from before it, and only then show the rest of the map again.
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

local function Go()
	local target = pending
	pending = nil
	Turn(target)
	Frame()
end

-- Shows a dock's trip. board: from Travel.Boards. Returns false if there's nothing to draw. The view moves later, once
-- the rest has faded out (Tick).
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
function Loop.Catch() return catch end

-- Returns the trip or nil, the number of line pieces drawn, and the number of stops.
function Loop.Shown()
	return held, pen and pen.lines.used or 0, usedMarks
end

-- Returns the list of stop marks shown, and the dock's mark.
function Loop.Marks()
	local out = {}
	for i = 1, usedMarks do out[i] = marks[i] end
	return out, held and dock or nil
end

local function Tick()
	if pending and View.Clear() then Go() end
	if leaving and (GetTime() >= leaving or not View.Busy()) then Unfocus() end
	if held and not View.Busy() then Relay() end
	return pending ~= nil or leaving ~= nil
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
	-- `catch` covers the map, so pass the wheel on to it.
	catch:SetScript("OnMouseWheel", function(_, delta)
		Let(false)
		local port = View.Port()
		local wheel = port:GetScript("OnMouseWheel")
		if wheel then wheel(port, delta) end
	end)
	catch:Hide()
end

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

-- "way": ShyWay was switched on or off. The trip came from it.
Shy:On("SHY_TERRAIN", function(why)
	if why == "way" then Let(false) end
end)
