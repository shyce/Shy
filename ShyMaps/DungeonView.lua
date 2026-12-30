-- The journal's 3D view of a dungeon: its rooms without roofs, with the route and the boss marks in them.
--
-- A left drag moves, a right drag turns, the wheel zooms. A click on a floor goes there, and a click on a mark opens the
-- boss and goes to it. A right-click goes back to the view it opened with. The buttons for turning and zooming are in
-- DungeonWindow.lua.
--
-- The camera looks at a place (the aim) from a distance, at an angle (yaw and tilt). DungeonModel.lua explains these and
-- draws the model.
--
-- At home the view is as close as it can be with everything ahead of the entrance in it, at any angle. It opens turned the
-- way you face as you come in, with the entrance near the bottom. In a dungeon that runs on behind its entrance, a wheel
-- step out goes to a second home (pane.all) with the whole dungeon in it.
--
-- Away from home, a storey between the camera and the aim is hidden around that line, such as the streets over a sewer.
-- The rest of the dungeon stays.
--
--   View.Has(map, floor)         whether there is a 3D view of the place this floor is in
--   View.Pane(parent) -> pane
--   pane:Open(map, floor, opts)  opts: as for Floors.Pane, without onFloor and others
--   pane:Lay(width, height)      resizes and redraws
--   pane:Hover(boss)             highlights a mark, or none with nil
--   pane:Focus(boss)             goes to a boss, unless it went there last
--   pane:Seek(name)              goes to the places of that name (J.Points) and highlights them. nil: none
--   pane:Home()                  goes back to the view it opened with. Returns false if that is what is shown
--   pane:Go(n, w, u, dist, yaw, tilt)   flies to a place. Without yaw or tilt they stay
--   pane:Turn(by)                turns by an angle in radians. Positive turns left
--   pane:Zoom(factor, x, y)      goes closer to the place at x, y: units right and up from the sheet's middle. Without
--                                them, to the middle
--   pane:PadZoom(factor, mark)   the same for a gamepad: closer to the mark it's on, or to the middle without one
--   pane:Spin(left, down)        turns at once, by angles in radians
--   pane:Flying()                whether the camera is on its way somewhere
--   pane.onStill                 function() to run when it arrives. Yours to set
--   pane.home, pane.all          whether it is at home, and whether that is the one with the whole dungeon
--   pane.eye                     the camera: aim (an, aw, au are its axes), yaw, tilt, dist

local _, ns = ...
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors
local Floors, Model = ns.Journal.Floors, ns.Journal.Model

local View = {}
ns.Journal.View = View

local L = {
	pad = 14,                  -- space around the dungeon at home
	stem = 25,                 -- how far a mark stands above its place
	line = 1.5,                -- width of the line from a mark to its place
	apart = 29,                -- marks closer than this are pushed apart
	route = 2.4, side = 1.5,   -- line width of the route to the boss you're looking at, and of the rest
	main = 0.6, quiet = 0.35, gone = 0.2,      -- alpha of the rest: the main route, side trips, the route to a dead boss
	faint = 0.3,               -- alpha of the rest while one boss's route is highlighted
	piece = 8,                 -- shortest route segment, in units
	lens = 1.25,               -- the camera's lens, times the smaller side of the view
	yaw = 0.0065, tilt = 0.005, -- radians per unit dragged
	low = math.rad(6), high = math.rad(88),   -- the least and the most the camera looks down
	start = math.rad(42),      -- the tilt when a dungeon opens
	boss = 54, bossTilt = math.rad(38),       -- how far from a boss the camera stops, in yards, and its tilt there
	spread = 1.7,              -- how far from several places at once, times the distance between them
	before = 16,               -- yards of the way to a boss that set the direction it is seen from
	walk = 48,                 -- a click on a floor goes at least this close, in yards
	near = 7,                  -- the least distance to the aim, in yards
	wheel = 1.3,               -- how much closer a wheel step goes
	storey = 7,                -- a floor at least this many yards above the aim's floor is a storey above it. Walls are up to 6
	open = 32,                 -- how far around the line of sight a storey above is hidden, in yards
	reach = 4,                 -- a drag holds on to a place no farther from the camera than this, times the aim's distance
	click = 16,                -- squared distance in units. A press that moves less is a click
	fly = 0.75, step = 0.16, turn = 0.3,   -- seconds a flight takes, a wheel step, and pane:Turn
	rise = 0.35,               -- how much higher a long flight goes
	cloud = 160,               -- points of the model used to measure its size on the screen
	behind = 10,               -- yards behind the entrance that still count as ahead of it
	most = 0.12,               -- with no more of the dungeon than this behind the entrance, home shows all of it
	sink = 0.45,               -- how far down the entrance goes at home, from the middle (0) to the edge (1), if there's room
	room = 90,                 -- the least distance to the aim at home, in yards
	rest = 20,                 -- seconds out of sight before the memory of the view is freed
}
local NONE = {}
local STEEL = Floors.STEEL
-- key -> { bosses, ways, door, doors, entries, cloud, from }. door: the entrance { n, w, u, face }. face: the yaw of a
-- character who comes in, or nil. doors: the other entrances. entries: boss -> the one of them its wing is entered by.
-- cloud: points of the whole model. from: the model's middle in the world { n, w, u }
local places = {}

---------------------------------------------------------------------------
-- The data
---------------------------------------------------------------------------
local function Key(map, floor)
	local all = Floors.Of(map)
	local here = all and all[floor or 1]
	if here and here.wing then return map .. "_" .. here.wing end
	if here and here.alone then return map .. "_a" .. (floor or 1) end
	return tostring(map)
end

-- In 3D the models are loaded here, so a missing or disabled ShyMaps_Views shows the map instead.
function View.Has(map, floor)
	local key = Key(map, floor)
	if Model.Has(key) and ns.T.db.journal.view == "3d" then Model.Load() end
	return Model.Has(key)
end

-- Some of the model's points: every few of them, and the outermost in 16 directions. among: indexes of the points to take
-- them from. nil: all.
local function Cloud(model, among)
	local cloud, count = {}, among and #among or #model.N
	local function Add(k)
		local i = among and among[k] or k
		cloud[#cloud + 1], cloud[#cloud + 2], cloud[#cloud + 3] = model.N[i], model.W[i], model.U[i]
	end
	if count == 0 then return cloud end
	for k = 1, count, math.max(1, math.floor(count / (L.cloud - 16))) do Add(k) end
	for turn = 0, 15 do
		local n, w = math.cos(turn * math.pi / 8), math.sin(turn * math.pi / 8)
		local best, most = 1, -math.huge
		for k = 1, count do
			local i = among and among[k] or k
			local far = model.N[i] * n + model.W[i] * w
			if far > most then best, most = k, far end
		end
		Add(best)
	end
	return cloud
end

local function Place(key)
	local place = places[key]
	if place then return place end
	local data = Model.Load()[key]
	place = { key = key, bosses = {}, ways = {}, doors = {}, entries = {} }
	for each in (data.bosses or ""):gmatch("[^;]+") do
		local boss, point = each:match("^(%d+):(.+)$")
		local n, w, u = Model.Triple(point)
		place.bosses[#place.bosses + 1] = { index = tonumber(boss), n = n, w = w, u = u }
	end
	if data.from then place.from = { Model.Triple(data.from) } end
	if data.door then
		local n, w, u = Model.Triple(data.door)
		place.door = { n = n, w = w, u = u, face = tonumber((data.face or ""):match("^[%d.]+")) }
	end
	for each in (data.doors or ""):gmatch("[^;]+") do
		local point, what, face, bosses = each:match("^([^:]+:[^:]+:[^:]+):([^:]*):([^:]*):(.*)$")
		local n, w, u = Model.Triple(point)
		local door = { n = n, w = w, u = u, what = what ~= "" and what or nil, face = tonumber(face) }
		place.doors[#place.doors + 1] = door
		for boss in bosses:gmatch("%d+") do place.entries[tonumber(boss)] = door end
	end
	for each in (data.ways or ""):gmatch("[^;]+") do
		local off, to, points = each:match("^(s?)(%d+)|%d+|(.+)$")
		local way = { main = off == "", to = tonumber(to) }
		if way.to == 0 then way.to = nil end
		for point in points:gmatch("%S+") do
			local n, w, u = Model.Triple(point)
			way[#way + 1], way[#way + 2], way[#way + 3] = n, w, u
		end
		place.ways[#place.ways + 1] = way
	end
	place.cloud = Cloud(Model.Get(key))
	places[key] = place
	return place
end

-- The points home shows from an entrance: those ahead of it, or the whole cloud if few are behind it. door: nil if no
-- entrance is known.
local function Ahead(place, door)
	if not door or not door.face then return place.cloud end
	if not door.ahead then
		local model = Model.Get(place.key)
		local n, w = math.cos(door.face), math.sin(door.face)
		local ahead = {}
		for i = 1, #model.N do
			if (model.N[i] - door.n) * n + (model.W[i] - door.w) * w >= -L.behind then ahead[#ahead + 1] = i end
		end
		door.ahead = place.cloud
		if #ahead < (1 - L.most) * #model.N then
			door.ahead = Cloud(model, ahead)
			local at = #door.ahead
			door.ahead[at + 1], door.ahead[at + 2], door.ahead[at + 3] = door.n, door.w, door.u
		end
	end
	return door.ahead
end

-- The direction the way to a boss comes from, as a yaw. nil: no way leads there.
local function Arrival(place, index)
	for _, way in ipairs(place.ways) do
		if way.to == index and #way >= 6 then
			local n, w = way[#way - 2], way[#way - 1]
			for j = #way - 5, 1, -3 do
				local dn, dw = n - way[j], w - way[j + 1]
				if dn * dn + dw * dw >= L.before ^ 2 or j == 1 then return math.atan2(dw, dn) end
			end
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- The pane
---------------------------------------------------------------------------
function View.Pane(parent)
	local pane = Floors.Sheet(parent)
	local sheet, Fit = pane.sheet, pane.Fit
	pane.marks, pane.stems, pane.shownMarks = {}, {}, 0
	pane.width, pane.height, pane.clear = 300, 300, 0
	pane.home = true
	-- The camera, and what it looks at: gn, gw, gu.
	local eye = { gn = 0, gw = 0, gu = 0, yaw = math.pi / 4, tilt = L.start, dist = 100, n = 0, w = 0, u = 0, lens = 300, x = 0, y = 0, wide = 300, tall = 300,
		open = L.open }
	pane.eye = eye
	local canvas = Model.Canvas(sheet)
	pane.canvas = canvas

	local written = CreateFrame("Frame", nil, sheet)
	written:SetAllPoints()
	written:SetFrameLevel(sheet:GetFrameLevel() + canvas.LEVELS)
	local pen = Shy.Maps.Pen(written, "CENTER", sheet, true)
	pane.pen = pen
	local you = UI.Words(written, UI.NameFont(10))
	you:SetPoint("TOP", sheet, "TOP", 0, -8)
	you:Hide()
	pane.you = you

	-- Puts the camera at its distance from the aim.
	local function Stand()
		Model.Aim(eye)
		eye.n, eye.w, eye.u = eye.gn - eye.an * eye.dist, eye.gw - eye.aw * eye.dist, eye.gu - eye.au * eye.dist
	end

	-- Hides the storey above a place, or nothing without one. Too slow to run on every frame of a flight. It is measured
	-- from the floor there, because a drag or a zoom can leave the aim under the floor or between two of them.
	-- eye.ground: the height of that floor, or nil without one.
	local function Open(n, w, u)
		local model = n and Model.Get(pane.place.key)
		eye.ground = model and Model.Ground(model, n, w, u)
		local floor = eye.ground or u
		local above = model and Model.Above(model, n, w, floor + L.storey)
		eye.over, eye.under = above and above - 1, above and floor + 2
	end

	-- The aim and the distance that just hold everything home shows at an angle. all: the whole dungeon instead.
	local function Whole(yaw, tilt, all)
		local place = pane.place
		local door = pane.entry
		local cloud = all and place.cloud or Ahead(place, door)
		local axes = { yaw = yaw, tilt = tilt }
		Model.Aim(axes)
		local tx = math.max(20, eye.wide / 2 - L.pad) / eye.lens
		local ty = math.max(20, eye.tall / 2 - math.abs(eye.y) - L.pad - L.stem) / eye.lens
		-- Seen from far away, each side of the view is a plane. The outermost point against each gives where it has to stand.
		-- They are measured from the middle of the points, so the aim is among them.
		local left, right, low, high = -math.huge, -math.huge, -math.huge, -math.huge
		local mn, mw, mu, count = 0, 0, 0, #cloud / 3
		for i = 1, #cloud, 3 do mn, mw, mu = mn + cloud[i] / count, mw + cloud[i + 1] / count, mu + cloud[i + 2] / count end
		for i = 1, #cloud, 3 do
			local n, w, u = cloud[i] - mn, cloud[i + 1] - mw, cloud[i + 2] - mu
			local x, y = n * axes.rn + w * axes.rw, n * axes.un + w * axes.uw + u * axes.uu
			local z = n * axes.an + w * axes.aw + u * axes.au
			left, right = math.max(left, -x - z * tx), math.max(right, x - z * tx)
			low, high = math.max(low, -y - z * ty), math.max(high, y - z * ty)
		end
		local x, y = (right - left) / 2, (high - low) / 2
		local back = math.max(L.near, (left + right) / 2 / tx, (low + high) / 2 / ty)
		if door and door.face then
			if cloud ~= place.cloud then back = math.max(back, L.room) end
			-- Room left above and below goes above, so the entrance is near the bottom. Less so the more the view is turned.
			local n, w, u = door.n - mn, door.w - mw, door.u - mu
			local depth = n * axes.an + w * axes.aw + u * axes.au + back
			local sunk = n * axes.un + w * axes.uw + u * axes.uu + L.sink * ty * depth
			sunk = math.max(high - back * ty, math.min(back * ty - low, sunk))
			y = y + (sunk - y) * math.max(0, math.cos(yaw - door.face))
		end
		-- The camera is at (x, y) across and `back` behind the middle of the points. The aim is as far ahead as the middle.
		return mn + axes.rn * x + axes.un * y, mw + axes.rw * x + axes.uw * y, mu + axes.uu * y, back
	end

	local function Home()
		eye.gn, eye.gw, eye.gu, eye.dist = Whole(eye.yaw, eye.tilt, pane.all)
	end

	-- Whether home is turned the way it opens.
	local function Straight(yaw, tilt)
		local off = (yaw - pane.start + math.pi) % (2 * math.pi) - math.pi
		return math.abs(off) < 0.01 and math.abs(tilt - L.start) < 0.01
	end

	-- The route. The part to one boss is highlighted: the one under the mouse, the open one, or the next of the run.
	local function Route()
		local lead = pane.hot or pane.picked or pane.next
		pane.routed = lead
		Shy.Maps.Begin(pen, 1)
		for _, main in ipairs({ false, true }) do
			for _, way in ipairs(pane.place.ways) do
				if way.main == main then
					local gone = way.to ~= nil and pane.done ~= nil and pane.done[way.to] == true
					local here = lead ~= nil and way.to == lead
					local color = (here or not lead) and Shy.Theme.Accent or STEEL
					local alpha = (here and 1) or (gone and L.gone) or (lead and L.faint) or (main and L.main or L.quiet)
					local ax, ay
					for j = 1, #way - 2, 3 do
						local x, y = Model.Spot(eye, way[j], way[j + 1], way[j + 2])
						if not x then
							ax = nil
						else
							y = -y
							if not ax then
								ax, ay = x, y
							elseif j == #way - 2 or (x - ax) ^ 2 + (y - ay) ^ 2 >= L.piece ^ 2 then
								if math.max(ax, x) > -eye.wide / 2 and math.min(ax, x) < eye.wide / 2 and math.max(ay, y) > -eye.tall / 2
									and math.min(ay, y) < eye.tall / 2 then
									Shy.Maps.Segment(pen, ax, ay, x, y, here and L.route or L.side, alpha, color, nil, Shy.Maps.JOURNEY)
								end
								ax, ay = x, y
							end
						end
					end
				end
			end
		end
		Shy.Maps.Finish(pen)
	end

	function pane:Paint()
		if self.place and self.routed ~= (self.hot or self.picked or self.next) then Route() end
		Floors.Paint(self)
	end

	-- The marks stand a little above their places, each with a line down to it.
	local function Marks()
		local stood = {}
		for i = 1, pane.shownMarks do
			local mark, stem = pane.marks[i], pane.stems[i]
			if not stem then
				stem = written:CreateLine(nil, "OVERLAY", nil, 7)
				stem:SetThickness(L.line)
				pane.stems[i] = stem
			end
			local x, y = Model.Spot(eye, mark.n, mark.w, mark.u)
			stem:SetShown(x ~= nil)
			if x then
				local px, py = x, y + L.stem
				for _ = 1, 6 do
					local moved = false
					for _, other in ipairs(stood) do
						local dx, dy = px - other[1], py - other[2]
						local far = math.sqrt(dx * dx + dy * dy)
						if far < L.apart then
							if far < 0.01 then dx, dy, far = math.cos(i * 2.4), math.sin(i * 2.4), 1 end
							px, py = other[1] + dx / far * L.apart, other[2] + dy / far * L.apart
							moved = true
						end
					end
					if not moved then break end
				end
				stood[#stood + 1] = { px, py }
				-- The sheet clips a mark outside it, but a gamepad would still stop there.
				mark:SetShown(math.abs(px) < (eye.wide + L.apart) / 2 and math.abs(py) < (eye.tall + L.apart) / 2)
				mark:ClearAllPoints()
				mark:SetPoint("CENTER", sheet, "CENTER", px, py)
				UI.Paint(stem, C.head, 0.8)
				stem:SetStartPoint("CENTER", sheet, px, py)
				stem:SetEndPoint("CENTER", sheet, x, y)
			else
				mark:Hide()
			end
		end
		for i = pane.shownMarks + 1, #pane.stems do pane.stems[i]:Hide() end
		pane.stood = stood
	end

	local rested = false   -- the canvas has been emptied (see OnHide)
	local function Draw()
		if not pane.place then return end
		rested = false
		if pane.home then Home() end
		Stand()
		canvas:Draw(Model.Get(pane.place.key), eye)
		Route()
		Marks()
		pane:Paint()
	end

	local function Room()
		local rim = Fit()
		eye.wide, eye.tall = math.max(40, pane.width - 2 * rim), math.max(40, pane.height - 2 * rim)
		eye.lens = L.lens * math.min(eye.wide, eye.tall)
		eye.x, eye.y = 0, pane.clear / 2   -- the middle of what the corner buttons leave free
	end

	-- A flight: from where the camera is to `goal`. Its yaw goes the short way round.
	local goal
	local function Advance(elapsed)
		if not goal or not pane.place then return false end
		goal.at = math.min(1, goal.at + (elapsed or 0) / goal.time)
		local s = goal.at * goal.at * (3 - 2 * goal.at)
		local from = goal.from
		eye.gn, eye.gw, eye.gu = from.gn + (goal.gn - from.gn) * s, from.gw + (goal.gw - from.gw) * s, from.gu + (goal.gu - from.gu) * s
		eye.yaw, eye.tilt = from.yaw + goal.turn * s, from.tilt + (goal.tilt - from.tilt) * s
		eye.dist = from.dist * (goal.dist / from.dist) ^ s * (1 + goal.rise * math.sin(math.pi * s))
		if s >= 0.5 and not goal.opened then
			goal.opened = true
			if goal.home then Open() else Open(goal.gn, goal.gw, goal.gu) end
		end
		if goal.at >= 1 then
			pane.home, pane.all = goal.home, goal.all
			goal = nil
		end
		Draw()
		if not goal and pane.onStill then pane.onStill() end
		return goal ~= nil
	end
	function pane:Flying() return goal ~= nil end
	local flight = Shy.Driver(pane, "ShyMaps: the 3D dungeon moving", Advance)

	local function Fly(gn, gw, gu, dist, yaw, tilt, time, home, all)
		local turn = ((yaw or eye.yaw) - eye.yaw + math.pi) % (2 * math.pi) - math.pi
		local far = math.sqrt((gn - eye.gn) ^ 2 + (gw - eye.gw) ^ 2)
		goal = { gn = gn, gw = gw, gu = gu, dist = dist, turn = turn, tilt = tilt or eye.tilt, at = 0, time = time or L.fly,
			home = home or false, all = all or false,
			rise = math.min(1, far / (eye.dist + dist)) * L.rise,
			from = { gn = eye.gn, gw = eye.gw, gu = eye.gu, yaw = eye.yaw, tilt = eye.tilt, dist = eye.dist } }
		pane.home = false
		flight:Wake()
	end

	function pane:Go(n, w, u, dist, yaw, tilt)
		if self.place then Fly(n, w, u, dist, yaw, tilt) end
	end

	function pane:Home()
		self.at = nil
		if not self.place or goal and goal.home and not goal.all then return true end
		if not goal and self.home and not self.all and Straight(eye.yaw, eye.tilt) then return false end
		local n, w, u, dist = Whole(self.start, L.start)
		Fly(n, w, u, dist, self.start, L.start, nil, true)
		return true
	end

	function pane:Hover(index)
		if self.hot == index then return end
		self.hot = index
		self:Paint()
	end

	function pane:Focus(index)
		if not self.place or self.at == index then return end
		for _, spot in ipairs(self.place.bosses) do
			if spot.index == index then
				self.at = index
				Fly(spot.n, spot.w, spot.u + 1, L.boss, Arrival(self.place, index), L.bossTilt)
			end
		end
	end

	function pane:Seek(name)
		self.sought = name
		if not self.place then return end
		local n, w, u, count, far = 0, 0, 0, 0, 0
		for i = 1, self.shownMarks do
			local mark = self.marks[i]
			if name and mark.point and mark.point.name == name then n, w, u, count = n + mark.n, w + mark.w, u + mark.u, count + 1 end
		end
		if count > 0 then
			n, w, u = n / count, w / count, u / count
			for i = 1, self.shownMarks do
				local mark = self.marks[i]
				if mark.point and mark.point.name == name then far = math.max(far, math.sqrt((mark.n - n) ^ 2 + (mark.w - w) ^ 2)) end
			end
			self.at = nil
			Fly(n, w, u + 1, math.max(L.boss, 2 * far * L.spread), nil, math.max(eye.tilt, L.bossTilt))
		end
		self:Paint()
	end

	function pane:Lay(width, height)
		self.width, self.height = width or self.width, height or self.height
		self:SetSize(self.width, self.height)
		Room()
		Draw()
	end

	function pane:Turn(by)
		if not self.place then return end
		-- Several turns in a row add up.
		local gn, gw, gu, dist, yaw, tilt = eye.gn, eye.gw, eye.gu, eye.dist, eye.yaw, eye.tilt
		local home, all = self.home, self.all
		if goal then
			gn, gw, gu, dist, yaw, tilt = goal.gn, goal.gw, goal.gu, goal.dist, goal.from.yaw + goal.turn, goal.tilt
			home, all = goal.home, goal.all
		end
		yaw = yaw + by
		if home then gn, gw, gu, dist = Whole(yaw, tilt, all) end
		Fly(gn, gw, gu, dist, yaw, tilt, L.turn, home, all)
	end

	function pane:Zoom(factor, x, y)
		if not self.place then return end
		-- Several wheel steps in a row add up.
		local gn, gw, gu, dist = eye.gn, eye.gw, eye.gu, eye.dist
		if goal then gn, gw, gu, dist = goal.gn, goal.gw, goal.gu, goal.dist end
		local home, all = self.home, self.all
		if goal then home, all = goal.home, goal.all end
		if Ahead(self.place, self.entry) == self.place.cloud then all = home end
		local n, w, u, most = Whole(eye.yaw, eye.tilt, true)
		local to = math.max(L.near, dist / factor)
		if factor < 1 and (home or to >= most * 0.97) then
			if not all then Fly(n, w, u, most, nil, nil, home and L.fly or L.step, true, true) end
			return
		end
		local share = 1 - to / dist
		if factor > 1 then
			local hn, hw, hu = Model.Ray(Model.Get(self.place.key), eye, x or eye.x, y or eye.y)
			if hn then n, w, u = hn, hw, hu else share = 0 end
		else
			share = math.min(1, (to - dist) / (most - dist))
		end
		Fly(gn + (n - gn) * share, gw + (w - gw) * share, gu + (u - gu) * share, to, nil, nil, L.step)
	end

	function pane:PadZoom(factor, mark)
		if not self.place then return end
		if factor > 1 and mark and mark.n then
			local dist = goal and goal.dist or eye.dist
			self.at = nil
			Fly(mark.n, mark.w, mark.u + 1, math.max(L.near, math.min(dist / factor, L.boss * 2)), nil, nil, L.turn)
		else
			self:Zoom(factor)
		end
	end

	-- Stops a flight where it is.
	local function Halt()
		if not goal then return end
		if goal.home and goal.at > 0.6 then pane.home, pane.all = true, goal.all end
		goal = nil
	end
	local function Tilted(left, down)
		eye.yaw = (eye.yaw + left) % (2 * math.pi)
		eye.tilt = math.max(L.low, math.min(L.high, eye.tilt + down))
	end
	function pane:Spin(left, down)
		if not self.place then return end
		Halt()
		Tilted(left, down)
		Draw()
	end

	local book
	local function Take(n, w, u, name, under)
		pane.shownMarks = pane.shownMarks + 1
		local mark = pane.marks[pane.shownMarks]
		if not mark then
			mark = Floors.Mark(pane)
			mark:SetFrameLevel(written:GetFrameLevel() + 2)
			pane.marks[pane.shownMarks] = mark
		end
		mark.hover, mark.rare, mark.way, mark.index, mark.point, mark.start = false, nil, nil, nil, nil, nil
		mark.n, mark.w, mark.u, mark.name, mark.under = n, w, u, name, under
		mark:Show()
		return mark
	end

	function pane:Open(map, floor, opts)
		opts = opts or NONE
		local has = View.Has(map, floor)
		self:SetShown(has)
		if not has then
			self.place = nil
			return
		end
		local place = Place(Key(map, floor))
		self.clear = opts.clear or 0
		if map ~= self.map or opts.picked ~= self.picked then self.sought = nil end
		-- While a boss is open, home is at the entrance of its wing.
		local entry, new = opts.picked and place.entries[opts.picked] or place.door, place ~= self.place
		local other = entry ~= self.entry
		if new or other then
			self.place, self.entry, self.start = place, entry, entry and entry.face
			if not self.start then   -- no known entrance: the angle that shows the dungeon largest
				Room()
				local least = math.huge
				for k = 0, 11 do
					local _, _, _, dist = Whole(k * math.pi / 6, L.start)
					if dist < least * 0.99 then least, self.start = dist, k * math.pi / 6 end
				end
			end
		end
		if new then
			self.home, self.all, self.at, goal = true, false, nil, nil
			eye.tilt, eye.yaw = L.start, self.start
			Open()
		end
		self.map = map
		local was = self.picked
		self.picked, self.onBoss, self.onDoor, self.onOut, self.door = opts.picked, opts.onBoss, opts.onDoor, opts.onOut, opts.door
		self.tones, self.onHover, self.hot = opts.tones, opts.onHover, nil
		self.done, self.next = opts.done, opts.next
		if was and not self.picked or other and not new and self.home then self:Home() end
		you:SetShown(opts.room ~= nil)
		if opts.room then
			you:SetText("YOU ARE IN  " .. opts.room:upper())
			UI.Ink(you, Shy.Theme.Accent)
		end
		book = J.Book(map)
		self.shownMarks = 0
		-- An instance's points are in the world, and may be in another of its models.
		local from, box = place.from, Model.Get(place.key).box
		-- The next boss and the open one go first, because later marks are the ones pushed aside.
		local order = {}
		for _, spot in ipairs(place.bosses) do order[#order + 1] = spot end
		table.sort(order, function(a, b)
			local first, second = a.index == self.picked, b.index == self.picked
			if first ~= second then return first end
			return J.Step(map, a.index) < J.Step(map, b.index)
		end)
		for _, spot in ipairs(order) do
			local boss = book and book.bosses[spot.index]
			local n, w, u, under = spot.n, spot.w, spot.u, Floors.Under(self, spot.index)
			if J.Guide(map, spot.index).rough then
				-- Where you looted it replaces a rough place.
				local at = from and J.Met(map, spot.index)
				if at then n, w, u = at[1] - from[1], at[2] - from[2], (at[3] or 0) - from[3] end
				under = under .. (at and "\nWhere you looted it" or "\nRoughly here, from guides")
			end
			Take(n, w, u, boss and boss.name or "", under).index = spot.index
		end
		for _, point in ipairs(from and J.Points(map) or NONE) do
			local n, w, u = point.north - from[1], point.west - from[2], point.up - from[3]
			if n >= box[1][1] and n <= box[1][2] and w >= box[2][1] and w <= box[2][2] then
				Take(n, w, u, point.name, Floors.Says(point)).point = point
			end
		end
		if place.door then
			Take(place.door.n, place.door.w, place.door.u, Floors.START, self.door and ("From " .. self.door) or nil).start = true
		end
		for _, door in ipairs(place.doors) do
			Take(door.n, door.w, door.u, Floors.Entry(door.what), self.door and ("From " .. self.door) or nil)
		end
		for i = self.shownMarks + 1, #self.marks do self.marks[i]:Hide() end
		self:Lay()
	end

	-- The mouse, in units right and up from the sheet's middle.
	local function Cursor()
		local x, y = GetCursorPosition()
		local s = sheet:GetEffectiveScale()
		local cx, cy = sheet:GetCenter()
		return x / s - (cx or 0), y / s - (cy or 0)
	end

	-- The button held, where the mouse was, and `held`: the place { n, w, u } a left drag keeps under the mouse. nil: not
	-- looked for yet. false: none, so the drag moves by its distance.
	local drag

	-- Moves the aim across the ground by a drag that is now at x, y, and gradually to the height of the floor there.
	local function Move(dx, dy, x, y)
		local model = Model.Get(pane.place.key)
		local ground = eye.ground or Model.Ground(model, eye.gn, eye.gw, eye.gu)
		if ground then eye.gu = eye.gu + (ground - eye.gu) * 0.25 end
		local n, w
		local held = drag.held
		if held then
			-- The line from the camera through the mouse has to meet the held place. far: how far along it that is.
			local across, up = (x - eye.x) / eye.lens, (y - eye.y) / eye.lens
			local slope = eye.au + eye.uu * up
			local far = slope < 0 and (held.u - eye.gu + eye.au * eye.dist) / slope or 0
			if far > 0 and far < L.reach * eye.dist then
				n = held.n - (eye.an + eye.rn * across + eye.un * up) * far + eye.an * eye.dist
				w = held.w - (eye.aw + eye.rw * across + eye.uw * up) * far + eye.aw * eye.dist
			else
				drag.held = false   -- too near the horizon, where a small drag would go very far
			end
		end
		if not n then
			local k = eye.dist / eye.lens
			local ahead = dy * k / math.max(0.35, math.sin(eye.tilt))
			n = eye.gn - dx * k * eye.rn - ahead * math.cos(eye.yaw)
			w = eye.gw - dx * k * eye.rw - ahead * math.sin(eye.yaw)
		end
		local box = model.box
		eye.gn, eye.gw = math.max(box[1][1], math.min(box[1][2], n)), math.max(box[2][1], math.min(box[2][2], w))
		Open(eye.gn, eye.gw, eye.gu)
	end

	local function Dragged()
		local x, y = Cursor()
		local dx, dy = x - drag.x, y - drag.y
		if not drag.moved and dx * dx + dy * dy < L.click then return end
		if dx == 0 and dy == 0 then return end
		drag.moved = true
		if drag.button == "LeftButton" then
			if drag.held == nil then
				local n, w, u = Model.Ray(Model.Get(pane.place.key), eye, drag.x, drag.y)
				drag.held = n and { n = n, w = w, u = u } or false
			end
			pane.home = false
			Move(dx, dy, x, y)
		else
			Tilted(-dx * L.yaw, -dy * L.tilt)
		end
		drag.x, drag.y = x, y
		Draw()
	end
	sheet:SetScript("OnMouseDown", function(_, button)
		if drag or not pane.place or (button ~= "LeftButton" and button ~= "RightButton") then return end
		Halt()
		local x, y = Cursor()
		drag = { button = button, x = x, y = y, moved = false }
		sheet:SetScript("OnUpdate", Dragged)
	end)
	sheet:SetScript("OnMouseUp", function(_, button)
		if not drag or drag.button ~= button then return end
		local was = drag
		drag = nil
		sheet:SetScript("OnUpdate", nil)
		if was.moved or not pane.place then return end
		if button == "LeftButton" then
			local n, w, u = Model.Ray(Model.Get(pane.place.key), eye, Cursor())
			if n then pane:Go(n, w, u, math.min(eye.dist, L.walk)) end
		elseif not pane:Home() and pane.onOut then
			pane.onOut()
		end
	end)
	sheet:EnableMouseWheel(true)
	sheet:SetScript("OnMouseWheel", function(_, delta)
		local x, y = Cursor()
		pane:Zoom(L.wheel ^ delta, x, y)
		if not drag then return end
		-- During a drag the zoom is instant, and the drag goes on from here.
		if goal then Advance(math.huge) end
		drag.x, drag.y, drag.held, drag.moved = x, y, nil, true
	end)
	-- Out of sight for L.rest seconds, the model, its picture and the canvas's working tables are dropped. They come back
	-- when the sheet is shown again, which can also happen without Open (the whole interface hidden and shown).
	local hides = 0
	sheet:SetScript("OnHide", function()
		drag = nil
		sheet:SetScript("OnUpdate", nil)
		hides = hides + 1
		local this = hides
		C_Timer.After(L.rest, function()
			if this ~= hides or sheet:IsVisible() then return end
			rested = true
			canvas:Rest()
			Model.Forget()
		end)
	end)
	sheet:SetScript("OnShow", function()
		hides = hides + 1
		if not rested then return end
		-- Open draws right after this when the journal opens, and may be about another dungeon. Wait for it.
		C_Timer.After(0, function()
			if rested and sheet:IsVisible() then Draw() end
		end)
	end)
	Shy:On("SHY_THEME", function()
		pane.rim = nil
		if pane:IsShown() then pane:Lay() end
	end)
	return pane
end
