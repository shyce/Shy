-- The journal's 3D view of a dungeon: its rooms without roofs, with the route and the boss marks in them.
--
-- There are two ways to look at it.
--
-- From above, the dungeon is a model on a table. A left drag holds the place you grabbed under the mouse. A right drag turns
-- around the place under the mouse. The wheel goes toward the place under the mouse, or back out to the whole dungeon. A
-- click on a floor goes down to it. The wheel never does, because a drag means something else there. Once you've moved the
-- view, only Home, another boss or another place moves it for you. Opening the same place again doesn't.
--
-- Walking, the camera follows a few yards behind an arrow on the floor and looks down at it, so the next bend is in view. A
-- drag looks around, a click on the floor walks there, the wheel walks forward and back, both buttons held walk forward.
-- The game's movement keys walk too while the mouse is over the view, until you click outside the window. Opening a
-- boss walks to it along the way through the dungeon. A right-click, Escape or the small map in the corner goes back up.
-- Walking needs the model's floor data (DungeonPath.lua). Without it, a click only goes closer.
--
-- A click on a mark opens the boss. The buttons for turning and zooming are in DungeonWindow.lua.
--
-- At home the view is as close as it can be with everything ahead of the entrance in it, at any angle. It opens turned the
-- way you face as you come in, with the entrance near the bottom. In a dungeon that runs on behind its entrance, a wheel
-- step out goes to a second home (pane.all) with the whole dungeon in it.
--
-- From above and away from home, a storey between the camera and the place in the middle is hidden around that line, such as
-- the streets over a sewer. The rest of the dungeon stays.
--
-- The first time a dungeon is opened, its floor and its route are worked out over the next frames, L.budget milliseconds in
-- each. The model and the marks are there at once. What needs the floor before that finishes the work right away.
--
-- As a dungeon opens, the route draws itself from the entrance on, and each boss's mark lights up once as the route reaches it.
-- When a boss is opened, the route to it does the same (pane:Reveal). Going down to a floor ends it.
--
-- Every movement can be interrupted by the next one, and takes the same time at every frame rate.
--
--   View.Has(map, floor)         whether there is a 3D view of the place this floor is in
--   View.Walks(map, floor)       whether you can walk through it. Without that the view has no "Walk"
--   View.Pane(parent) -> pane
--   pane:Open(map, floor, opts)  opts: as for Floors.Pane, without onFloor and others
--   pane:Lay(width, height)      resizes and redraws
--   pane:Hover(boss)             highlights a mark, or none with nil
--   pane:Focus(boss, asked)      goes to a boss, unless it went there last. While walking it walks there. asked: goes there again
--                                if the view has been moved since
--   pane:Boss(boss) -> spot      a boss's place { index, n, w, u }, or nil
--   pane:Seek(name)              goes to the places of that name (J.Points) and highlights them. nil: none
--   pane:Home()                  goes back to the view it opened with. Returns false if that is what is shown
--   pane:Reveal(boss)            draws the route to a boss again from its start, at L.draw yards a second, then lights the boss's mark
--                                once. nil: the whole route, one boss after the other. Open calls it
--   pane:Drawing()               how far that is: the share of the time that has passed, 0 to 1. nil: the route is all there
--   pane:Revealed()              shows all of the route now
--   pane:Go(n, w, u, dist, yaw, tilt)   flies to a view of a place from `dist` yards. Without yaw or tilt they stay
--   pane:Walk(n, w, u, yaw)      goes down to the floor nearest to a place. Without n: to the open boss, else the entrance.
--                                yaw nil: along the route or the corridor. Returns false if the model has no floor data
--   pane:Walking()               whether you're on the floor. pane.onWalk: function(on) to run when that changes. Yours to set
--   pane:Turn(by)                turns by an angle in radians. Positive turns left
--   pane:Zoom(factor, x, y)      goes closer to the place at x, y: units right and up from the sheet's middle. Without
--                                them, to the middle. While walking: forward, or back with a factor below 1
--   pane:PadZoom(factor, mark)   the same for a gamepad: closer to the mark it's on, or to the middle without one
--   pane:Spin(left, down)        turns at once, by angles in radians
--   pane:Listen(on)              takes the movement keys, if they may be taken now (see "The movement keys")
--   pane:Flying()                whether the camera is on its way somewhere
--   pane:Building()              whether the floor and the route are still being worked out
--   pane.onStill                 function() to run when it arrives. Yours to set
--   pane.home, pane.all          whether it is at home, and whether that is the one with the whole dungeon
--   pane.eye                     the camera: n, w, u is its place (DungeonModel.lua explains the rest), gn, gw, gu what it looks
--                                at, dist yards away

local _, ns = ...
local J = ns.Dungeons
local UI = Shy.UI
local C = UI.colors
local Floors, Model, Path, Way = ns.Journal.Floors, ns.Journal.Model, ns.Journal.Path, ns.Journal.Way

local View = {}
ns.Journal.View = View

local L = {
	pad = 14,                  -- space around the dungeon at home
	roof = 34,                 -- height kept free at the top of the view at home, for the buttons over it
	stem = 28,                 -- how far a mark stands above its place
	line = 1.5,                -- width of the line from a mark to its place
	grow = 1.2,                -- the marks are this much larger than on the flat map
	apart = 35,                -- marks closer than this are pushed apart
	wide = 2.1,                -- half the width of the route with its glow, in yards
	route = 20, side = 14.5,   -- ... and its least on the screen, in units: the route to the boss you're looking at, and the rest
	soft = 3,                  -- yards over which it fades in and out at its ends while you walk
	fill = 0.6, thin = 8,      -- ... which is at most this share of the corridor's width, and never less than this many units
	arrow = 5.5, arrows = 46,  -- the arrows on it are this many yards apart, or twice, four times... to be this many units apart
	hitch = 0.1,               -- a frame counts as this many seconds at most, so a stutter doesn't skip an animation
	budget = 5,                -- milliseconds of a frame in which a dungeon's floor and route are worked out
	draw = 100, drawTime = { 3, 45 },   -- how fast it draws itself: yards a second, and the least and the most seconds
	spark = 34,                -- size of the light at its end while it does
	ring = 3.2, rings = 26,    -- half the size of the ring on the floor under a boss's mark, in yards, and its least in units
	crowd = 0.46, small = 7,   -- ... which is at most this share of the distance to the next boss, and never less than this many units
	bare = 16,                 -- while walking, the thickness of floors nearer than this isn't drawn, in yards
	clear = 3.5,               -- a walk starts and ends this far from walls, in yards, if there is room
	looks = 4,                 -- while walking, lines of sight worked out again in one frame, by turns
	hides = 2,                 -- something this many yards in front of a place hides it
	still = 0.15,              -- units. From above, a movement that is smaller on the screen isn't drawn
	gap = 16,                  -- a route that stops within this many yards of its boss is drawn on to the ring
	rim = 0.72,                -- where the ring's line is in its picture: 0 in the middle, 1 at the edge
	flare = 2.6, kindle = 0.15, fall = 0.6,   -- a mark that lights up: size of the light, times the mark's, and its seconds
	shine = 0.32,              -- alpha of the light that stays behind the mark the route leads to
	halo = 2.2, ember = 0.20, squat = 0.5,    -- the glow over lava: its size, times the light's reach, its alpha, and its least height, as a share of its width
	motes = 70, sway = 46, lift = 34,        -- the dust behind the dungeon: how many, and how far it moves aside and up as the camera turns, in units
	main = 0.9, quiet = 0.45, gone = 0.2,      -- alpha of the rest: the main route, side trips, the route to a dead boss
	faint = 0.3,               -- alpha of the rest while one boss's route is highlighted
	lens = 1.25, walkLens = 0.72,   -- the camera's lens, times the smaller side of the view. The second while walking
	yaw = 0.0065, tilt = 0.005, look = 0.0042,  -- radians per unit dragged. The last while walking
	low = math.rad(6), high = math.rad(88),   -- the least and the most the camera looks down
	up = math.rad(5), down = math.rad(65),    -- ... while walking
	start = math.rad(42),      -- the tilt when a dungeon opens
	walkTilt = math.rad(22),   -- the tilt on arrival on a floor
	boss = 54, bossTilt = math.rad(25),       -- how far from a boss the camera stops at least, in yards, and its tilt there
	bossMost = 150, bossRoom = 2.3,           -- ... at most, and how many times the distance to the walls, so they are in view
	probe = 100, probes = 12,  -- how far from a boss walls are looked for, in yards, and in how many directions
	spread = 1.7,              -- how far from several places at once, times the distance between them
	before = 16,               -- yards of the way to a boss that set the direction it is seen from
	walk = 48,                 -- without floor data, a click on a floor goes at least this close, in yards
	near = 7,                  -- the least distance to a place from above, in yards
	above = 1.5,               -- yards the camera stays above the place it turns around
	wheel = 1.6,               -- how much closer a wheel step goes
	enter = 11,                -- a gamepad's zoom that would end closer to a mark than this goes down to the floor there, in yards
	past = 10,                 -- how far past the dungeon's edge the middle of the view can go, in yards
	storey = 7,                -- a floor at least this many yards above the aim's floor is a storey above it. Walls are up to 6
	open = 32,                 -- how far around the line of sight a storey above is hidden, in yards
	reach = 4,                 -- a drag moves the camera at most this many times the distance to the place grabbed
	click = 16,                -- squared distance in units. A press that moves less is a click
	fly = 0.6, turn = 0.3, land = 0.45,  -- seconds: a flight, pane:Turn, and the way down to a floor
	follow = 14,               -- how fast the wheel's movement catches up, per second
	rise = 0.35,               -- how much higher a long flight goes
	eyes = 2.2,                -- while walking the camera looks at a place this high above the floor, in yards. Walls are about 6
	follows = 7.5,             -- ... from this many yards away
	close = 2.5,               -- ... or from as little as this, if a wall is in between
	pull = 22, back = 7,       -- how fast it comes closer, and how fast it moves away again, per second
	sunk = 0.14,               -- ... and that place is this far below the middle of the view, as a share of its height
	walker = 1.2,              -- half the width of the arrow on the floor, in yards
	walkerLong = 2.04,         -- ... and half its length. The camera looks along the floor, which makes everything on it look shorter
	beneath = 8,               -- the entrance's mark is hidden while you are this near to it, in yards, as it would cover the arrow
	speed = 15, spin = 3,      -- walking by hand: yards and radians a second. The game turns a character by pi
	launch = 45, brake = 60,   -- how fast that starts, and how fast it stops, per second: 90 % of it in 2.3 / launch seconds
	notch = 6,                 -- yards a wheel step walks
	pace = 20, walkTime = { 0.4, 40 },  -- a walk to a click or a boss: yards a second, and the least and the most seconds
	off = 0.1, stop = 0.3,     -- ... and the seconds in which it gets to its full speed, and in which it slows down at the end
	lead = 7,                  -- yards ahead on the way that the camera looks at
	swing = 10, climb = 18,    -- how fast it turns there, and follows the height of the floor, per second
	short = 9,                 -- yards a walk stops before a boss
	drop = 3,                  -- a step in height over this many yards on a way is a jump
	beside = 9,                -- the route is this near for its direction to count, in yards
	free = 40,                 -- yards ahead that are tried for the direction with the most floor
	sight = 90,                -- while walking, marks farther than this are hidden, in yards
	trail = 75, dim = 25,      -- while walking, this many yards of the route are shown, as far as no wall is in between. It fades
	                           -- out over the last `dim` of them
	haze = 95,                 -- while walking, the dungeon has the full color of the air from this many yards on
	air = { 0.11, 0.17, 0.30 },   -- the light behind it, along the horizon
	inset = 124,               -- side of the small map in the corner
	cloud = 160,               -- points of the model used to measure its size on the screen
	behind = 10,               -- yards behind the entrance that still count as ahead of it
	most = 0.12,               -- with no more of the dungeon than this behind the entrance, home shows all of it
	aside = 0.35,              -- ... and so it does with less than this ahead of it: the way in turns off to a side
	sink = 0.45,               -- how far down the entrance goes at home, from the middle (0) to the edge (1), if there's room
	room = 90,                 -- the least distance to the aim at home, in yards
	rest = 20,                 -- seconds out of sight before the memory of the view is freed
}
local NONE = {}
local STEEL = Floors.STEEL
local BLACK = { 0, 0, 0 }
-- key -> { bosses, ways, door, doors, entries, cloud, from, mesh }. door: the entrance { n, w, u, face }. face: the yaw of a
-- character who comes in, or nil. doors: the other entrances. entries: boss -> the one of them its wing is entered by.
-- cloud: points of the whole model. from: the model's middle in the world { n, w, u }. mesh: its floor (DungeonPath.lua), nil
-- until it's needed, false without one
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

function View.Walks(map, floor) return Model.Walks(Key(map, floor)) end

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
		-- goal: the boss whose ring the way ends at, or nil. short: how far from the boss it ends, in yards.
		local way = { main = off == "", to = tonumber(to) }
		if way.to == 0 then way.to = nil end
		for point in points:gmatch("%S+") do
			local n, w, u = Model.Triple(point)
			way[#way + 1], way[#way + 2], way[#way + 3] = n, w, u
		end
		-- On to the edge of the ring under the boss's mark.
		for _, spot in ipairs(way.to and #way >= 3 and place.bosses or NONE) do
			if spot.index == way.to then
				local n, w, u = way[#way - 2], way[#way - 1], way[#way]
				local far = math.sqrt((spot.n - n) ^ 2 + (spot.w - w) ^ 2)
				if far < L.gap and math.abs(spot.u - u) < L.drop then
					way.goal, way.short = spot, math.min(far, L.ring * L.rim)
					if far > way.short + 0.1 then
						local s = (far - way.short) / far
						way[#way + 1], way[#way + 2], way[#way + 3] = n + (spot.n - n) * s, w + (spot.w - w) * s, u + (spot.u - u) * s
					end
				end
			end
		end
		place.ways[#place.ways + 1] = way
	end
	-- Lava: places, and how far the light of each reaches, in yards.
	place.glows = {}
	for n, w, u, reach in (data.glow or ""):gmatch("([^:;]+):([^:;]+):([^:;]+):([^:;]+)") do
		place.glows[#place.glows + 1] = { n = tonumber(n), w = tonumber(w), u = tonumber(u), reach = tonumber(reach) }
	end
	place.cloud = Cloud(Model.Get(key))
	places[key] = place
	return place
end

-- The points home shows from an entrance: those ahead of it, or the whole cloud if few are behind it. The whole cloud too if
-- most are behind the main entrance, whose way in then turns off to a side: door.aside. door: nil if no entrance is known.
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
		door.aside = door == place.door and #ahead < L.aside * #model.N
		if #ahead < (1 - L.most) * #model.N and not door.aside then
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
-- The camera's shortest turn from one yaw to another.
local function Short(by) return (by + math.pi) % (2 * math.pi) - math.pi end
local function Ease(s) return s * s * (3 - 2 * s) end
-- The share of a distance to cover in `elapsed` seconds, to approach a goal the same way at every frame rate.
local function Share(rate, elapsed) return 1 - math.exp(-rate * elapsed) end
-- A speed after `elapsed` seconds in which it goes toward `to`.
local function Toward(speed, to, elapsed) return speed + (to - speed) * Share(to == 0 and L.brake or L.launch, elapsed) end
-- How far a walk of `long` yards in `time` seconds is after `at` seconds. It has an even speed between its start and its end.
local function Along(at, time, long)
	local off, stop = math.min(L.off, time / 4), math.min(L.stop, time / 2)
	local speed = long / (time - (off + stop) / 2)
	if at < off then return speed * at * at / (2 * off) end
	if at < time - stop then return speed * (at - off / 2) end
	return long - speed * math.max(0, time - at) ^ 2 / (2 * stop)
end

local SIDES_FIRST = { false, true }   -- the main route is drawn over the side trips

function View.Pane(parent)
	local pane = Floors.Sheet(parent)
	local sheet, Fit = pane.sheet, pane.Fit
	pane.marks, pane.stems, pane.rings, pane.shownMarks = {}, {}, {}, 0
	pane.width, pane.height, pane.clear = 300, 300, 0
	pane.grow, pane.roof = L.grow, L.roof
	pane.least = L.route   -- the least half width of the route, in units. The other lines are thinner by the same share
	pane.fill, pane.shine = L.fill, L.shine
	pane.home = true
	-- The camera: n, w, u is where it is. gn, gw, gu is a place in the middle of the view, `dist` yards ahead of it.
	local eye = { gn = 0, gw = 0, gu = 0, yaw = math.pi / 4, tilt = L.start, dist = 100, n = 0, w = 0, u = 0, lens = 300, glass = L.lens, unit = 300,
		x = 0, y = 0, wide = 300, tall = 300, open = L.open }
	pane.eye = eye
	local canvas = Model.Canvas(sheet)
	pane.canvas = canvas

	local written = CreateFrame("Frame", nil, sheet)
	written:SetAllPoints()
	written:SetFrameLevel(sheet:GetFrameLevel() + canvas.LEVELS)
	local pen = Way.Pen(written, sheet)
	pane.pen = pen
	-- The light at the end of the route while it draws itself.
	local spark = written:CreateTexture(nil, "ARTWORK", nil, 1)
	spark:SetTexture(Shy.MEDIA .. "Area")
	spark:SetBlendMode("ADD")
	spark:SetSize(L.spark, L.spark)
	spark:Hide()
	pane.spark = spark
	-- The air behind the dungeon while walking: a glow above and below the horizon.
	local sky, deep = sheet:CreateTexture(nil, "BORDER"), sheet:CreateTexture(nil, "BORDER")
	for _, t in ipairs({ sky, deep }) do
		t:SetTexture("Interface\\Buttons\\WHITE8X8")
		t:Hide()
	end
	-- Dust far behind the dungeon. It has a frame that moves as a whole, and only when the camera does.
	local dust = CreateFrame("Frame", nil, sheet)
	dust:SetSize(1, 1)
	dust:SetPoint("CENTER", sheet, "CENTER")
	dust:SetFrameLevel(sheet:GetFrameLevel())
	pane.dust = dust
	local function Motes()
		dust.wide, dust.tall = eye.wide, eye.tall
		local seed = 7
		-- The same dust every time, from 0 to 1.
		local function Any()
			seed = seed * 16807 % 2147483647
			return seed / 2147483647
		end
		for i = 1, L.motes do
			local t = dust[i]
			if not t then
				t = dust:CreateTexture(nil, "ARTWORK")
				t:SetTexture(Shy.MEDIA .. "Area")
				t:SetBlendMode("ADD")
				dust[i] = t
			end
			local x, y, bright = Any() - 0.5, Any() - 0.5, Any()
			local size = 2.5 + 4 * bright * bright
			t:SetSize(size, size)
			t:SetPoint("CENTER", dust, "CENTER", x * (eye.wide + 2 * L.sway), y * (eye.tall + 2 * L.lift))
			UI.Tint(t, Shy.Theme.AccentSolid, 0.15 + 0.5 * bright)
		end
	end
	-- What is in the air: the dust, and the glow over lava.
	local halos = {}
	pane.halos = halos
	local function Air()
		if dust.wide ~= eye.wide or dust.tall ~= eye.tall then Motes() end
		local shown = 1 - eye.walk
		dust:SetAlpha(shown)
		dust:SetPoint("CENTER", sheet, "CENTER", math.sin(eye.yaw) * L.sway, -math.sin(eye.tilt) * L.lift)
		local glows = pane.place.glows
		local flat = math.max(L.squat, math.sin(eye.tilt))
		for i = 1, math.max(#glows, #halos) do
			local each, t = glows[i], halos[i]
			local x, y, depth
			if each and shown > 0.02 and not (eye.over and each.u > eye.over) then x, y, depth = Model.Spot(eye, each.n, each.w, each.u) end
			if x and not t then
				t = written:CreateTexture(nil, "ARTWORK", nil, -8)
				t:SetTexture(Shy.MEDIA .. "Area")
				t:SetBlendMode("ADD")
				halos[i] = t
			end
			if t then t:SetShown(x ~= nil) end
			if x then
				local size = math.min(each.reach * L.halo * eye.lens / depth, eye.wide * 1.5)
				t:SetSize(size, size * flat)
				t:SetPoint("CENTER", sheet, "CENTER", x, y)
				t:SetVertexColor(1, 0.42, 0.1, L.ember * shown)
			end
		end
	end
	local you = UI.Words(written, UI.NameFont(10))
	you:SetPoint("TOP", sheet, "TOP", 0, -8)
	you:Hide()
	pane.you = you

	-- What moves the camera now. At most one of the first four is set.
	local goal            -- a flight: see Fly, Orbit and Land
	local chase           -- the wheel: { n, w, u, dist }, where the camera is going in a straight line
	local stride          -- a walk along a way: see Follow. at: seconds since it started
	local foot            -- while walking: { t, n, w, u }, the triangle and the place on the floor
	-- Walking by hand: yards a second ahead and to the left, yards the wheel still adds, radians a second.
	local push = { speed = 0, side = 0, roll = 0, turn = 0 }
	local keys = {}       -- movement keys held: "ahead", "back", "left", "right", "aside" or "beside" -> the key
	local stepping = false   -- the flight draws a frame of walking in every frame now
	local drag            -- see OnMouseDown
	local low = false     -- the camera is on its way down to the floor, there, or on its way up again
	-- The route drawing itself: { at, boss, wait }. at: 0 to 1. wait: it hasn't been on the screen yet, so its time hasn't started.
	local show
	local building        -- the coroutine that works out the floor and the route of pane.place, or nil
	local flares = {}     -- boss -> seconds since its mark lit up

	-- Places the camera from what it looks at.
	local function Stand()
		Model.Aim(eye)
		eye.n, eye.w, eye.u = eye.gn - eye.an * eye.dist, eye.gw - eye.aw * eye.dist, eye.gu - eye.au * eye.dist
	end
	-- The other way round: what it looks at from its place.
	local function Look()
		Model.Aim(eye)
		eye.gn, eye.gw, eye.gu = eye.n + eye.an * eye.dist, eye.w + eye.aw * eye.dist, eye.u + eye.au * eye.dist
	end
	-- The lens for the view's size. The dungeon gets darker with distance as the lens changes to the one for walking.
	local function Lens()
		eye.lens = eye.glass * eye.unit
		local share = low and (L.lens - eye.glass) / (L.lens - L.walkLens) or 0
		if share <= 0 and not goal then low = false end
		eye.haze = share > 0.02 and L.haze / share or nil
		eye.bare = share > 0.5 and L.bare or nil
		-- The middle of what the buttons leave free. Walking, the place looked at is below the middle.
		eye.y = (pane.clear - pane.roof) / 2 * (1 - share) - eye.tall * L.sunk * share
		eye.walk = share
	end

	-- The walk along a place's ways to each boss in turn (Way.Tour).
	local function Tour(place)
		if not place.tour then
			place.tour = Way.Tour(place.ways, J.Order(tonumber(place.key:match("^%d+"))), place.mesh or nil, place.bosses, place.door)
		end
		return place.tour
	end
	local function Prepare(place)
		if place.mesh == nil then place.mesh = Path.Read(Model.Load()[place.key], place.ways) or false end
		for _, way in ipairs(place.ways) do Way.Line(way, place.mesh or nil) end
		Tour(place)
		place.ready = true
	end
	-- Goes on with that work. all: to its end, else until the frame's budget is used up. Returns true if it ended.
	local function Build(all)
		if not building then return false end
		local thread, till = building, debugprofilestop() + L.budget
		Path.pause = not all and function()
			if debugprofilestop() > till then coroutine.yield() end
		end or nil
		local okay, err = coroutine.resume(thread, pane.place)
		Path.pause = nil
		if okay and coroutine.status(thread) ~= "dead" then return false end
		building = nil
		if not okay then geterrorhandler()(err) end
		return true
	end

	local function Mesh()
		local place = pane.place
		if not place then return nil end
		if building then Build(true) end
		if place.mesh == nil then place.mesh = Path.Read(Model.Load()[place.key], place.ways) or false end
		return place.mesh or nil
	end

	-- Hides the storey above a place, or nothing without one. It is measured from the floor there. eye.ground: the height of
	-- that floor, or nil without one.
	local function Open(n, w, u)
		local ground, above
		if n then
			local mesh = Mesh()
			if mesh then
				local _, height = Path.At(mesh, n, w, u)
				ground = height
				above = Path.Above(mesh, n, w, (ground or u) + L.storey)
			else
				local model = Model.Get(pane.place.key)
				ground = Model.Ground(model, n, w, u)
				above = Model.Above(model, n, w, (ground or u) + L.storey)
			end
		end
		eye.ground = ground
		eye.over, eye.under = above and above - 1, above and (ground or u) + 2
	end

	-- The place at a point of the sheet on the level of the floor in the middle. Never nil.
	local function Level(x, y)
		local across, up = (x - eye.x) / eye.lens, (y - eye.y) / eye.lens
		local slope = eye.au + eye.uu * up
		local far = eye.dist
		if slope < -0.05 then far = math.min((eye.gu - eye.u) / slope, eye.dist * L.reach) end
		if far <= 0 then far = eye.dist end
		return eye.n + (eye.an + eye.rn * across + eye.un * up) * far, eye.w + (eye.aw + eye.rw * across + eye.uw * up) * far, eye.u + slope * far
	end
	-- What is seen at a point of the sheet: the model there, else that level.
	local function Seen(x, y)
		local n, w, u = Model.Ray(Model.Get(pane.place.key), eye, x, y)
		if n then return n, w, u end
		return Level(x, y)
	end

	-- Sets the distance to what is in the middle of the view, so the camera never measures from a point in the air.
	-- zoom: the distance the player zoomed to. The distance is kept if what is in the middle is much nearer or farther than that:
	-- it also sets how far a drag goes, and a wall right in front of the camera would make every drag tiny. nil: any distance.
	local zoomed = 0
	local function Rest(zoom)
		local n, w, u = Seen(eye.x, eye.y)
		local far = math.max(L.near, math.sqrt((n - eye.n) ^ 2 + (w - eye.w) ^ 2 + (u - eye.u) ^ 2))
		if not zoom or far > zoom / 2 and far < zoom * 2 then eye.dist = far end
		zoomed = zoom or far
		Look()
		Open(eye.gn, eye.gw, eye.gu)
	end

	-- How far the middle of the view is past the edges of the dungeon, for an aim at n, w, u. Returns the yards north and west
	-- it has to move to be over the dungeon, and how far that is. Floors are at many heights, so the whole line of sight between
	-- the lowest and the highest one counts, at the height where it is closest.
	local function Outside(n, w, u)
		local box = Model.Get(pane.place.key).box
		local kn, kw = eye.an / eye.au, eye.aw / eye.au
		local function At(high)
			local pn, pw = n + kn * (high - u), w + kw * (high - u)
			local dn = math.max(box[1][1], math.min(box[1][2], pn)) - pn
			local dw = math.max(box[2][1], math.min(box[2][2], pw)) - pw
			return dn, dw, math.sqrt(dn * dn + dw * dw)
		end
		-- The distance has one minimum along the line.
		-- What is higher than the camera isn't in the middle of the view.
		local low, high = box[3][1], math.max(box[3][1], math.min(box[3][2], u - eye.au * eye.dist))
		for _ = 1, 24 do
			local a, b = low + (high - low) / 3, high - (high - low) / 3
			local _, _, da = At(a)
			local _, _, db = At(b)
			if da <= db then high = b else low = a end
		end
		return At((low + high) / 2)
	end
	-- The yards north and west that bring an aim back to at most `most` yards past the edge.
	local function Inward(n, w, u, most)
		local dn, dw, far = Outside(n, w, u)
		if far <= most then return 0, 0 end
		local s = 1 - most / far
		return dn * s, dw * s
	end

	-- The aim and the distance that just hold everything home shows at an angle. all: the whole dungeon instead.
	local function Whole(yaw, tilt, all)
		local place = pane.place
		local door = pane.entry
		local cloud = all and place.cloud or Ahead(place, door)
		local axes = { yaw = yaw, tilt = tilt }
		Model.Aim(axes)
		local lens = L.lens * eye.unit
		local tx = math.max(20, eye.wide / 2 - L.pad) / lens
		local ty = math.max(20, (eye.tall - pane.clear - pane.roof) / 2 - L.pad - L.stem) / lens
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
		if door and door.face and not door.aside then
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
		eye.glass = L.lens
		Lens()
		eye.gn, eye.gw, eye.gu, eye.dist = Whole(eye.yaw, eye.tilt, pane.all)
		Stand()
	end

	-- Whether home is turned the way it opens.
	local function Straight(yaw, tilt)
		return math.abs(Short(yaw - pane.start)) < 0.01 and math.abs(tilt - L.start) < 0.01
	end

	-- While walking: how visible a place on the floor is, 0 to 1. Only what is near and what the camera sees is.
	-- line, i: which point of a route or which mark this is. Whether it is hidden is kept, and `looks` of those in view are
	-- worked out again in each frame, by turns. Once the camera is still, all of them are.
	local sights = setmetatable({}, { __mode = "k" })   -- line -> { point -> true if the camera sees it }
	local checked = setmetatable({}, { __mode = "k" })  -- line -> { point -> the round it was last worked out in }
	local round, looks = 0, 0                           -- the round, and how many this frame may still work out
	local function InSight(n, w, u, line, i)
		local far = math.sqrt((n - foot.n) ^ 2 + (w - foot.w) ^ 2)
		if far >= L.trail then return 0 end
		local known, turn = sights[line], checked[line]
		if not known then
			known, turn = {}, {}
			sights[line], checked[line] = known, turn
		end
		if known[i] == nil or looks > 0 and turn[i] ~= round then
			-- A little above the floor, so the floor itself isn't in the way.
			local x, y = Model.Spot(eye, n, w, u + 0.6)
			if not x then return 0 end
			looks, turn[i] = looks - 1, round
			local seen = true
			if math.abs(x) < eye.wide / 2 and math.abs(y) < eye.tall / 2 then
				local hn, hw, hu = Model.Ray(Model.Get(pane.place.key), eye, x, y)
				if hn then
					local hit = math.sqrt((hn - eye.n) ^ 2 + (hw - eye.w) ^ 2 + (hu - eye.u) ^ 2)
					seen = hit > math.sqrt((n - eye.n) ^ 2 + (w - eye.w) ^ 2 + (u + 0.6 - eye.u) ^ 2) - L.hides
				end
			end
			known[i] = seen
		end
		return known[i] and math.min(1, (L.trail - far) / L.dim) or 0
	end
	-- Before each frame. all: every line of sight is worked out again, because the camera stops here.
	local function Glance(all)
		if looks > 0 or all then round = round + 1 end   -- everything in view has had its turn
		looks = all and math.huge or L.looks
	end

	-- How far the walk along the route is while it draws itself, in the units of tour.long. nil: all of it is there.
	local function Reached()
		if not show then return nil end
		local tour = Tour(pane.place)
		local leg = show.boss and tour.legs[show.boss]
		local from, to = leg and leg[3] or 0, leg and leg[4] or tour.long
		return from + (show.time and Along(show.at * show.time, show.time, to - from) or 0)
	end

	-- Half the size of a boss's ring in yards, at a distance from the viewer. Bosses close together have smaller ones, so they don't overlap.
	local function Ring(index, depth)
		local place = pane.place
		place.next = place.next or {}   -- boss -> yards to the nearest other boss
		local near = place.next[index]
		if not near then
			near = math.huge
			local spot = pane:Boss(index)
			for _, other in ipairs(place.bosses) do
				if spot and other.index ~= index then
					near = math.min(near, math.sqrt((other.n - spot.n) ^ 2 + (other.w - spot.w) ^ 2 + (other.u - spot.u) ^ 2))
				end
			end
			place.next[index] = near
		end
		return math.min(math.max(L.ring, L.rings * depth / eye.lens), math.max(near * L.crowd, L.small * depth / eye.lens))
	end

	-- The yards at a way's end that its ring covers. The ring is larger in yards the farther away it is.
	local function Under(way)
		if not way.goal then return 0 end
		local _, _, depth = Model.Spot(eye, way.goal.n, way.goal.w, way.goal.u)
		return depth and math.max(0, Ring(way.to, depth) * L.rim - way.short) or 0
	end

	-- The route. The part to one boss is highlighted: the one under the mouse, the open one, or the next of the run.
	local function Route()
		local place = pane.place
		local lead = pane.hot or pane.picked or pane.next
		pane.routed = lead
		if building then
			-- Not known yet. The route of the dungeon before this one goes.
			pen:Begin(L.arrow)
			pen:Finish()
			spark:Hide()
			return
		end
		Mesh()
		local period = L.arrow
		while not foot and period * eye.lens / eye.dist < L.arrows do period = period * 2 end
		pen:Begin(period)
		local opts = pane.stroke or {}
		pane.stroke = opts
		opts.wide, opts.seen, opts.few = L.wide, foot and InSight or nil, not foot
		opts.near, opts.reach = foot, L.trail
		opts.fill, opts.thin, opts.soft = pane.fill, L.thin, foot and L.soft or nil
		local tour, reached = Tour(place), Reached()
		local leg = lead and tour.legs[lead]
		-- How much of a step is drawn, in yards. now: how far the walk is. nil: all of it.
		local function Yards(step, now)
			local long = step.line.long
			if not now or now >= step.at + step.time then return long end
			return math.max(0, (now - step.at) / step.time * long)
		end
		local function Lay(step, yards, bright)
			local gone = pane.done ~= nil and pane.done[step.boss] == true
			opts.color = (bright or not lead) and Shy.Theme.AccentSolid or STEEL
			opts.alpha = (bright and 1) or (gone and L.gone) or (lead and L.faint) or (step.way.main and (foot and 1 or L.main) or L.quiet)
			opts.least = bright and pane.least or pane.least * L.side / L.route
			opts.to = math.min(yards, step.line.long - (step.ends and Under(step.way) or 0))
			pen:Draw(eye, step.line, opts)
		end
		-- All ground is drawn once. The walk to the lead is drawn over it, with the parts of it that were walked before.
		for _, main in ipairs(SIDES_FIRST) do
			for i, step in ipairs(tour.steps) do
				if step.fresh and step.way.main == main then
					local now = show and not show.boss and reached or nil
					if not leg or i < leg[1] or i > leg[2] or show and show.boss then Lay(step, Yards(step, now)) end
				end
			end
		end
		for i = leg and leg[1] or 1, leg and leg[2] or 0 do
			local step = tour.steps[i]
			if step.way then Lay(step, Yards(step, reached), true) end
		end
		pen:Finish()
		local x, y
		if reached and show.at > 0 then
			for _, step in ipairs(tour.steps) do
				if reached >= step.at and reached < step.at + step.time then
					if step.line then
						local line, far, k = step.line, Yards(step, reached), 1
						while k < line.count - 1 and line.along[k + 1] < far do k = k + 1 end
						local s = math.min(1, (far - line.along[k]) / math.max(1e-6, line.along[k + 1] - line.along[k]))
						x, y = Model.Spot(eye, line.n[k] + (line.n[k + 1] - line.n[k]) * s, line.w[k] + (line.w[k + 1] - line.w[k]) * s,
							line.u[k] + (line.u[k + 1] - line.u[k]) * s)
					end
					break
				end
			end
		end
		if x then
			UI.Tint(spark, Shy.Theme.AccentSolid, 0.9)
			spark:SetPoint("CENTER", sheet, "CENTER", x, y)
		end
		spark:SetShown(x ~= nil)
	end

	-- The light behind the marks that light up, and the color of the rings under all of them.
	local function Flares()
		if not pane.place then return end
		local lead = pane.hot or pane.picked or pane.next
		for i = 1, pane.shownMarks do
			local mark, ring = pane.marks[i], pane.rings[i]
			local at = mark.index and flares[mark.index]
			local here = lead == nil or lead == mark.index
			local steady = 0   -- alpha of the light that stays: at the boss the route leads to, or the only one there is
			if mark.index and (lead == mark.index or lead == nil and #pane.place.bosses == 1) and not show and not foot then steady = pane.shine end
			if ring and mark.index then
				-- A ring is dim until the route has reached it, without any route, and at a boss that is dead.
				local dim = #pane.place.ways == 0 or show ~= nil and (show.boss == nil or show.boss == mark.index) or pane.done ~= nil and pane.done[mark.index] == true
				ring:Tint(here and Shy.Theme.AccentSolid or STEEL, dim and L.gone or here and 1 or L.quiet)
			end
			if (at or steady > 0) and not mark.flare then
				mark.flare = mark:CreateTexture(nil, "BACKGROUND")
				mark.flare:SetTexture(Shy.MEDIA .. "Area")
				mark.flare:SetBlendMode("ADD")
				mark.flare:SetPoint("CENTER")
			end
			if mark.flare then
				mark.flare:SetShown(at ~= nil or steady > 0)
				if at or steady > 0 then
					local size = mark:GetWidth() * L.flare
					mark.flare:SetSize(size, size)
					local s = steady
					if at then s = math.max(s, at < L.kindle and at / L.kindle or math.max(0, 1 - (at - L.kindle) / L.fall) ^ 2) end
					UI.Tint(mark.flare, Shy.Theme.AccentSolid, s)
				end
			end
		end
	end

	pane.Glow = Flares

	-- The seconds in which the route that is drawing itself is drawn: the whole one, or the walk to show.boss.
	local function Takes()
		local tour = Tour(pane.place)
		local leg = show.boss and tour.legs[show.boss]
		return math.max(L.drawTime[1], math.min(L.drawTime[2], (leg and leg[4] - leg[3] or tour.long) / L.draw))
	end

	-- One frame of the route drawing itself and the marks lighting up. Returns whether there is more to come.
	local function Bring(elapsed)
		if show and show.wait then
			-- This frame shows it at its start.
			show.wait = nil
			return true
		end
		for boss, at in pairs(flares) do
			-- A new value for a key that is there is allowed while pairs runs, and so is nil.
			at = at + elapsed
			flares[boss] = at < L.kindle + L.fall and at or nil
		end
		if show then
			local was = show
			was.time = was.time or Takes()
			if was.boss then
				was.at = math.min(1, was.at + elapsed / was.time)
				if was.at >= 1 then flares[was.boss] = 0 end
			else
				local before = Reached()
				was.at = math.min(1, was.at + elapsed / was.time)
				local now = was.at >= 1 and math.huge or Reached()
				for boss, leg in pairs(Tour(pane.place).legs) do
					if leg[4] > before and leg[4] <= now then flares[boss] = 0 end
				end
			end
			if was.at >= 1 then show = nil end
		end
		return show ~= nil or next(flares) ~= nil
	end

	function pane:Paint()
		if self.place and self.routed ~= (self.hot or self.picked or self.next) then Route() end
		Floors.Paint(self)
		self:Glow()
	end

	-- The marks stand a little above their places, each with a line down to it.
	local stood = {}   -- the marks placed so far: x, y, x, y ...
	pane.stood = stood
	local function Marks()
		local count = 0
		for i = 1, pane.shownMarks do
			local mark, stem = pane.marks[i], pane.stems[i]
			if not stem then
				stem = written:CreateLine(nil, "OVERLAY", nil, 7)
				stem:SetThickness(L.line)
				pane.stems[i] = stem
			end
			local x, y, depth = Model.Spot(eye, mark.n, mark.w, mark.u)
			-- While walking, only the marks nearby and the one you're after.
			if x and foot and (depth > L.sight or InSight(mark.n, mark.w, mark.u, pane.marks, i) == 0) and mark.index ~= (pane.picked or pane.next) then
				x = nil
			end
			if x and foot and mark.start and (mark.n - foot.n) ^ 2 + (mark.w - foot.w) ^ 2 < L.beneath ^ 2 then x = nil end
			stem:SetShown(x ~= nil)
			local ring = pane.rings[i]
			if x and mark.index then
				if not ring then
					ring = Way.Mat(written, sheet, 0, "Interface\\AddOns\\ShyMaps\\Media\\DungeonRing")
					pane.rings[i] = ring
				end
				local size = Ring(mark.index, depth)
				ring:Lay(eye, mark.n, mark.w, mark.u, size, size, eye.yaw)
			elseif ring then
				ring:Hide()
			end
			if x then
				local px, py = x, y + L.stem
				for _ = 1, 6 do
					local moved = false
					for k = 1, count * 2, 2 do
						local dx, dy = px - stood[k], py - stood[k + 1]
						local far = math.sqrt(dx * dx + dy * dy)
						if far < L.apart then
							if far < 0.01 then dx, dy, far = math.cos(i * 2.4), math.sin(i * 2.4), 1 end
							px, py = stood[k] + dx / far * L.apart, stood[k + 1] + dy / far * L.apart
							moved = true
						end
					end
					if not moved then break end
				end
				count = count + 1
				stood[count * 2 - 1], stood[count * 2] = px, py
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
		for i = pane.shownMarks + 1, #pane.stems do
			pane.stems[i]:Hide()
			if pane.rings[i] then pane.rings[i]:Hide() end
		end
		for k = #stood, count * 2 + 1, -1 do stood[k] = nil end
	end

	-- The arrow on the floor that the camera follows, with a shadow under it, and the air behind the dungeon.
	local arrow, shadow
	local horizon, lit   -- where the horizon was last drawn, and the share of its colors
	local function Walker()
		if foot and not arrow then
			shadow = Way.Mat(written, sheet, 2, Shy.MEDIA .. "Area")
			shadow:Tint(BLACK, 0.5)
			arrow = Way.Mat(written, sheet, 3, "Interface\\AddOns\\ShyMaps\\Media\\DungeonYou")
			pane.arrow = arrow
		end
		if foot then
			shadow:Lay(eye, foot.n, foot.w, foot.u, L.walker * 1.25, L.walkerLong * 1.15, eye.yaw)
			arrow:Lay(eye, foot.n, foot.w, foot.u, L.walker, L.walkerLong, eye.yaw)
		elseif arrow then
			shadow:Hide()
			arrow:Hide()
		end
		local shown = eye.walk > 0.02
		sky:SetShown(shown)
		deep:SetShown(shown)
		if not shown then return end
		-- The horizon is this far above the middle of the view.
		local at = math.max(-eye.tall / 2 + 1, math.min(eye.tall / 2 - 1, eye.y + eye.lens * math.tan(eye.tilt)))
		if not horizon or math.abs(horizon - at) > 0.2 then
			horizon = at
			sky:SetPoint("TOPLEFT", sheet, "TOPLEFT")
			sky:SetPoint("BOTTOMRIGHT", sheet, "RIGHT", 0, at)
			deep:SetPoint("TOPLEFT", sheet, "LEFT", 0, at)
			deep:SetPoint("BOTTOMRIGHT", sheet, "BOTTOMRIGHT")
		end
		if lit == eye.walk then return end
		lit = eye.walk
		local r, g, b = L.air[1], L.air[2], L.air[3]
		Shy.Gradient(sky, "VERTICAL", r, g, b, lit * 0.9, r * 0.4, g * 0.4, b * 0.4, 0)
		Shy.Gradient(deep, "VERTICAL", r * 0.3, g * 0.3, b * 0.3, lit * 0.5, r, g, b, lit * 0.9)
	end

	-- The small map in the corner while you walk: the whole dungeon from above, north up, with an arrow where you are.
	local inset
	local function Inset()
		if not foot then
			if inset then inset:Hide() end
			return
		end
		if not inset then
			inset = CreateFrame("Button", nil, sheet)
			inset:SetSize(L.inset, L.inset)
			inset:SetPoint("TOPRIGHT", sheet, "TOPRIGHT", -8, -8)
			inset:SetFrameLevel(written:GetFrameLevel() + 40)
			inset:SetClipsChildren(true)
			UI.PadSkip(inset, true)
			UI.Panel(inset, { brackets = false, line = false })
			inset.canvas = Model.Canvas(inset)
			inset.eye = { yaw = 0, tilt = math.rad(89.9), x = 0, y = 0, wide = L.inset, tall = L.inset }
			local over = CreateFrame("Frame", nil, inset)
			over:SetAllPoints()
			over:SetFrameLevel(inset:GetFrameLevel() + inset.canvas.LEVELS)
			inset.arrow = over:CreateTexture(nil, "OVERLAY")
			inset.arrow:SetTexture("Interface\\AddOns\\ShyMaps\\Media\\DungeonYou")
			inset.arrow:SetSize(22, 22)
			inset:SetScript("OnClick", function() pane:Home() end)
			inset:SetScript("OnEnter", function(self) UI.Tip(self, "Back to the whole dungeon", nil, { side = "LEFT" }) end)
			inset:SetScript("OnLeave", function(self) UI.TipHide(self) end)
			pane.inset = inset
		end
		local model = Model.Get(pane.place.key)
		if inset.key ~= model.key then
			inset.key = model.key
			local box, view = model.box, inset.eye
			local far = 4000   -- so high above that nothing leans
			local side = math.max(box[1][2] - box[1][1], box[2][2] - box[2][1])
			view.n, view.w, view.u = (box[1][1] + box[1][2]) / 2, (box[2][1] + box[2][2]) / 2, box[3][2] + far
			view.lens = (L.inset - 12) / side * far
			Model.Aim(view)
			inset.canvas:Draw(model, view)
		end
		local x, y = Model.Spot(inset.eye, foot.n, foot.w, foot.u)
		inset.arrow:ClearAllPoints()
		inset.arrow:SetPoint("CENTER", inset, "CENTER", x or 0, y or 0)
		inset.arrow:SetRotation(eye.yaw)
		inset:Show()
	end

	local rested = false   -- the canvas has been emptied (see OnHide)
	local was = {}         -- the camera as it was last drawn
	-- moved: only the camera has moved, so the marks look as they did. more: it moves on, so a frame can be left out.
	local function Draw(moved, more)
		if not pane.place then return end
		if pane.home and not goal then Home() end
		Model.Aim(eye)
		Lens()
		if more and moved and not foot and not rested and not show and not next(flares) and was.key == pane.place.key and was.lens == eye.lens and was.over == eye.over then
			local by = (math.abs(eye.n - was.n) + math.abs(eye.w - was.w) + math.abs(eye.u - was.u)) / math.max(1, eye.dist)
				+ math.abs(eye.yaw - was.yaw) + math.abs(eye.tilt - was.tilt)
			if by * eye.lens < L.still then return end
		end
		was.key, was.lens, was.over = pane.place.key, eye.lens, eye.over
		was.n, was.w, was.u, was.yaw, was.tilt = eye.n, eye.w, eye.u, eye.yaw, eye.tilt
		Glance(not more)
		canvas:Draw(Model.Get(pane.place.key), eye)
		Route()
		Marks()
		Walker()
		Inset()
		Air()
		if moved and not rested then pane:Glow() else pane:Paint() end
		rested = false
	end

	local function Room()
		local rim = Fit()
		eye.wide, eye.tall = math.max(40, pane.width - 2 * rim), math.max(40, pane.height - 2 * rim)
		eye.unit = math.min(eye.wide, eye.tall)
		Lens()
		eye.x = 0
	end

	-----------------------------------------------------------------------
	-- Moving the camera
	-----------------------------------------------------------------------
	local flight

	-- Starts a movement and ends whatever moved the camera before.
	local function Start(what)
		goal, chase, stride = what, nil, nil
		push.roll = 0
		if not foot then pane:Listen(false) end
		if flight then flight:Wake() end
	end

	local function Leave()
		if not foot then return end
		foot = nil
		wipe(sights)
		wipe(checked)
		push.speed, push.side, push.turn = 0, 0, 0
		pane:Listen(false)
		if pane.onWalk then pane.onWalk(false) end
	end
	function pane:Walking() return foot ~= nil end

	local function From()
		return { n = eye.n, w = eye.w, u = eye.u, gn = eye.gn, gw = eye.gw, gu = eye.gu, yaw = eye.yaw, tilt = eye.tilt, dist = eye.dist, glass = eye.glass }
	end

	-- To a view of a place: it is in the middle at the end, dist yards away.
	local function Fly(gn, gw, gu, dist, yaw, tilt, time, home, all)
		if foot then
			-- From inside, the flight starts with the floor ahead in the middle.
			Leave()
			Rest()
		end
		local far = math.sqrt((gn - eye.gn) ^ 2 + (gw - eye.gw) ^ 2)
		local from = From()
		pane.home = false
		Start({ kind = "fly", gn = gn, gw = gw, gu = gu, dist = dist, turn = Short((yaw or eye.yaw) - eye.yaw), tilt = tilt or eye.tilt, at = 0,
			time = time or L.fly, home = home or false, all = all or false, rise = math.min(1, far / (eye.dist + dist)) * L.rise, from = from })
	end

	-- A turn around a place that stays where it is on the screen.
	local function Orbit(n, w, u, by)
		local dn, dw, du = n - eye.n, w - eye.w, u - eye.u
		pane.home = false
		Start({ kind = "orbit", n = n, w = w, u = u, right = dn * eye.rn + dw * eye.rw, up = dn * eye.un + dw * eye.uw + du * eye.uu,
			ahead = dn * eye.an + dw * eye.aw + du * eye.au, turn = by, at = 0, time = L.turn, from = From() })
	end

	-- Puts the camera where a place is again `right`, `up` and `ahead` of it, after a turn.
	local function Around(n, w, u, right, up, ahead)
		Model.Aim(eye)
		eye.n = n - eye.rn * right - eye.un * up - eye.an * ahead
		eye.w = w - eye.rw * right - eye.uw * up - eye.aw * ahead
		eye.u = u - eye.uu * up - eye.au * ahead
	end

	-- Down to the floor.
	local function Land(t, n, w, u, yaw)
		pane.home, pane.all = false, false
		pane:Revealed()
		Leave()
		Open()
		Start({ kind = "land", t = t, n = n, w = w, u = u, turn = Short(yaw - eye.yaw), tilt = L.walkTilt, at = 0, time = L.land, from = From() })
		low = true
		pane:Listen(true)
	end

	-- The direction to look in at a place on the floor: along the route if it passes, else where most of the floor is.
	local function Facing(n, w, u)
		local best, bn, bw = L.beside ^ 2, nil, nil
		for _, way in ipairs(pane.place.ways) do
			for j = 1, #way - 5, 3 do
				local far = (way[j] - n) ^ 2 + (way[j + 1] - w) ^ 2 + ((way[j + 2] - u) * 3) ^ 2
				if far < best then
					for k = j + 3, #way - 2, 3 do
						local dn, dw = way[k] - way[j], way[k + 1] - way[j + 1]
						if dn * dn + dw * dw >= L.lead ^ 2 or k == #way - 2 then
							best, bn, bw = far, dn, dw
							break
						end
					end
				end
			end
		end
		if bn and bn * bn + bw * bw > 1 then return math.atan2(bw, bn) end
		local mesh, t = Mesh(), nil
		t = Path.At(mesh, n, w, u)
		local most, yaw = 0, eye.yaw
		for k = 0, 15 do
			local at = eye.yaw + k * math.pi / 8
			local dn, dw = math.cos(at) * L.free, math.sin(at) * L.free
			if t then
				local _, tn, tw = Path.Move(mesh, t, n, w, dn, dw)
				local far = ((tn - n) * dn + (tw - w) * dw) / L.free * (1 + 0.3 * math.cos(at - eye.yaw))
				if far > most then most, yaw = far, at end
			end
		end
		return yaw
	end

	-- Goes to the floor nearest to a place and looks along the corridor there. Returns false without floor data.
	function pane:Walk(n, w, u, yaw)
		local mesh = self.place and Mesh()
		if not mesh then return false end
		local boss
		if not n then
			-- Where the open boss is, else the entrance.
			boss = self.picked and self:Boss(self.picked)
			local spot = boss or self.entry or self.place.door or self.place.bosses[1]
			if not spot then return false end
			n, w, u = spot.n, spot.w, spot.u
		end
		local t
		t, n, w, u = Path.Near(mesh, n, w, u)
		if boss then
			-- Some yards before it on the way there, looking at it.
			local came = yaw or Arrival(self.place, boss.index) or eye.yaw
			local bn, bw = n, w
			t, n, w = Path.Move(mesh, t, n, w, -math.cos(came) * L.short, -math.sin(came) * L.short)
			u = Path.Height(mesh, t, n, w)
			yaw = (bn - n) ^ 2 + (bw - w) ^ 2 > 1 and math.atan2(bw - w, bn - n) or came
		end
		self.moved = true
		yaw = yaw or Facing(n, w, u)
		t, n, w = Path.Clear(mesh, t, n, w, L.clear)
		Land(t, n, w, Path.Height(mesh, t, n, w), yaw)
		return true
	end

	function pane:Boss(index)
		for _, spot in ipairs(self.place and self.place.bosses or NONE) do
			if spot.index == index then return spot end
		end
	end

	-- How far from a boss the camera stops. In a larger room that is farther away, so its walls are in the view.
	local function Back(spot)
		local mesh = Mesh()
		local t, n, w
		if mesh then t, n, w = Path.Near(mesh, spot.n, spot.w, spot.u) end
		if not t then return L.boss end
		local sum = 0
		for k = 1, L.probes do
			local dn, dw = math.cos(k / L.probes * 2 * math.pi), math.sin(k / L.probes * 2 * math.pi)
			local _, tn, tw = Path.Move(mesh, t, n, w, dn * L.probe, dw * L.probe)
			-- At a wall, Move goes on along it. Only the part in the direction looked in counts.
			sum = sum + math.max(0, (tn - n) * dn + (tw - w) * dw)
		end
		return math.max(L.boss, math.min(L.bossMost, sum / L.probes * L.bossRoom))
	end

	-- Walks to a place on the floor. short: yards to stop before it. face: a place to look at in the end, { n, w }.
	local function Follow(n, w, u, short, face)
		local mesh = Mesh()
		local t2, n2, w2 = Path.Near(mesh, n, w, u)
		if not face then t2, n2, w2 = Path.Clear(mesh, t2, n2, w2, L.clear) end
		local way = Path.Find(mesh, foot.t, foot.n, foot.w, t2, n2, w2)
		if not way then return false end
		-- With round corners and clear of walls, as the route is drawn.
		local line = Way.Line(way, mesh)
		local along = line.along
		way = {}
		for i = 1, line.count do way[i * 3 - 2], way[i * 3 - 1], way[i * 3] = line.n[i], line.w[i], line.u[i] end
		local long = math.max(0, line.long - (short or 0))
		Start(nil)
		stride = { way = way, along = along, air = line.air, long = long, at = 0, step = 1, face = face,
			time = math.max(L.walkTime[1], math.min(L.walkTime[2], long / L.pace)) }
		flight:Wake()
		return true
	end

	-- A place on a way, `far` yards along it. step: the stretch to start looking from.
	local function On(line, far, step)
		local way, along = line.way, line.along
		while step < #along - 1 and along[step + 1] < far do step = step + 1 end
		local j = step * 3 - 2
		local span = (along[step + 1] or 0) - along[step]
		local s = span > 0 and math.max(0, math.min(1, (far - along[step]) / span)) or 0
		local k = way[j + 3] and j + 3 or j
		return way[j] + (way[k] - way[j]) * s, way[j + 1] + (way[k + 1] - way[j + 1]) * s, way[j + 2] + (way[k + 2] - way[j + 2]) * s, step
	end

	-- Puts the camera behind the place where you are, a little later in height than the floor, so stairs and edges don't jolt
	-- it. It comes closer while a wall that faces it is in between. Walls seen from behind aren't drawn. Returns true once it
	-- has the distance it is going to.
	local function Rise(height, elapsed)
		foot.u = foot.u + (height - foot.u) * Share(L.climb, elapsed)
		eye.gn, eye.gw, eye.gu = foot.n, foot.w, foot.u + L.eyes
		eye.dist = L.follows
		Stand()
		local far = L.follows
		local n, w, u = Model.Ray(Model.Get(pane.place.key), eye, eye.x, eye.y)
		if n then
			local hit = math.sqrt((n - eye.n) ^ 2 + (w - eye.w) ^ 2 + (u - eye.u) ^ 2)
			if hit < L.follows - 0.5 then far = math.max(L.close, L.follows - hit - 0.3) end
		end
		foot.dist = foot.dist or far
		foot.dist = foot.dist + (far - foot.dist) * Share(far < foot.dist and L.pull or L.back, elapsed)
		if math.abs(far - foot.dist) < 0.02 then foot.dist = far end
		eye.dist = foot.dist
		Stand()
		return foot.dist == far
	end

	-- One frame of walking. Returns whether there is more to come.
	local function Step(elapsed)
		local mesh = Mesh()
		if stride then
			stride.at = math.min(stride.time, stride.at + elapsed)
			local far = Along(stride.at, stride.time, stride.long)
			local n, w, u
			n, w, u, stride.step = On(stride, far, stride.step)
			local t, height = Path.At(mesh, n, w, u)
			-- On a jump, and between two floors that don't touch, there is no ground, or the ground of another storey.
			if not t or stride.air[stride.step] or math.abs(height - u) > L.drop then height = u else foot.t = t end
			foot.n, foot.w = n, w
			local an, aw = On(stride, math.min(far + L.lead, stride.long), stride.step)
			local face = stride.face
			if face and stride.long - far < L.lead then an, aw = face[1], face[2] end
			if (an - n) ^ 2 + (aw - w) ^ 2 > 0.25 then
				eye.yaw = eye.yaw + Short(math.atan2(aw - w, an - n) - eye.yaw) * Share(L.swing, elapsed)
			end
			eye.tilt = eye.tilt + (L.walkTilt - eye.tilt) * Share(L.swing, elapsed)
			local settled = Rise(height, elapsed)
			if stride.at >= stride.time then
				local still = settled and (not face or math.abs(Short(math.atan2(face[2] - w, face[1] - n) - eye.yaw)) < 0.02)
				if still then stride = nil end
			end
			return true
		end
		-- The release of a key is missed if the game loses the keyboard while it's down.
		for move, key in pairs(keys) do
			if not IsKeyDown(key) then keys[move] = nil end
		end
		local ahead = (keys.ahead and 1 or 0) - (keys.back and 1 or 0)
		if drag and drag.both then ahead = 1 end
		local aside = (keys.aside and 1 or 0) - (keys.beside and 1 or 0)
		local turn = (keys.left and 1 or 0) - (keys.right and 1 or 0)
		local speed = ahead ~= 0 and aside ~= 0 and L.speed * math.sqrt(0.5) or L.speed   -- as fast at a slant
		push.speed = Toward(push.speed, ahead * speed, elapsed)
		push.side = Toward(push.side, aside * speed, elapsed)
		push.turn = Toward(push.turn, turn * L.spin, elapsed)
		local roll = push.roll * Share(L.follow, elapsed)
		push.roll = push.roll - roll
		eye.yaw = eye.yaw + push.turn * elapsed
		local go, side = push.speed * elapsed + roll, push.side * elapsed
		local cy, sy = math.cos(eye.yaw), math.sin(eye.yaw)
		foot.t, foot.n, foot.w = Path.Move(mesh, foot.t, foot.n, foot.w, cy * go - sy * side, sy * go + cy * side)
		local height = Path.Height(mesh, foot.t, foot.n, foot.w)
		local still = ahead == 0 and aside == 0 and turn == 0 and math.abs(push.speed) + math.abs(push.side) < 0.05 and math.abs(push.turn) < 0.005
			and math.abs(push.roll) < 0.02 and math.abs(height - foot.u) < 0.01
		if not Rise(height, elapsed) then still = false end
		if still then push.speed, push.side, push.turn, push.roll = 0, 0, 0, 0 end
		return not still
	end

	local function Advance(elapsed)
		elapsed = elapsed or 0
		if not pane.place then return false end
		local more, moved = false, true
		if goal then
			goal.at = math.min(1, goal.at + elapsed / goal.time)
			local s, from = Ease(goal.at), goal.from
			if goal.kind == "orbit" then
				eye.yaw = from.yaw + goal.turn * s
				Around(goal.n, goal.w, goal.u, goal.right, goal.up, goal.ahead)
				Look()
			elseif goal.kind == "land" then
				eye.yaw, eye.tilt = from.yaw + goal.turn * s, from.tilt + (goal.tilt - from.tilt) * s
				eye.glass = from.glass + (L.walkLens - from.glass) * s
				-- The place comes to the middle first and closer after, so it is always in view.
				local across = Ease(math.min(1, goal.at * 1.25))
				eye.gn, eye.gw = from.gn + (goal.n - from.gn) * across, from.gw + (goal.w - from.gw) * across
				eye.gu = from.gu + (goal.u + L.eyes - from.gu) * across
				eye.dist = from.dist * (L.follows / from.dist) ^ s
				Stand()
			else
				eye.gn, eye.gw, eye.gu = from.gn + (goal.gn - from.gn) * s, from.gw + (goal.gw - from.gw) * s, from.gu + (goal.gu - from.gu) * s
				eye.yaw, eye.tilt = from.yaw + goal.turn * s, from.tilt + (goal.tilt - from.tilt) * s
				eye.dist = from.dist * (goal.dist / from.dist) ^ s * (1 + goal.rise * math.sin(math.pi * s))
				eye.glass = from.glass + (L.lens - from.glass) * s
				if s >= 0.5 and not goal.opened then
					goal.opened = true
					if goal.home then Open() else Open(goal.gn, goal.gw, goal.gu) end
				end
				Stand()
			end
			if goal.at >= 1 then
				local was = goal
				goal = nil
				if was.kind == "fly" then
					pane.home, pane.all = was.home, was.all
					zoomed = eye.dist
				elseif was.kind == "land" then
					foot = { t = was.t, n = was.n, w = was.w, u = was.u }
					Rise(was.u, 0)
					if pane.onWalk then pane.onWalk(true) end
					more = next(keys) ~= nil or drag ~= nil and drag.both == true   -- held since before
				elseif foot then
					Rise(foot.u, 0)
				else
					Rest()
				end
			else
				more = true
			end
		elseif chase then
			local s = Share(L.follow, elapsed)
			local dn, dw, du = chase.n - eye.n, chase.w - eye.w, chase.u - eye.u
			if dn * dn + dw * dw + du * du < (chase.dist * 0.001) ^ 2 then s = 1 end
			eye.n, eye.w, eye.u = eye.n + dn * s, eye.w + dw * s, eye.u + du * s
			-- With the distance it has here, the aim stays at the height of the floor. The next wheel step and a drag measure from it.
			eye.dist = eye.dist + (chase.dist - eye.dist) * s
			Look()
			if s >= 1 then
				-- Rest keeps this distance if nothing is in the middle of the view.
				eye.dist = chase.dist
				Look()
				local zoom = chase.dist
				chase = nil
				Rest(zoom)
			else
				more = true
			end
		elseif foot then
			more = Step(elapsed)
		else
			moved = false
		end
		stepping = foot ~= nil and more
		local built = Build()
		local drawing = show ~= nil or built
		local bringing = show ~= nil or next(flares) ~= nil
		if not (moved or bringing or built) then return building ~= nil end
		if bringing and not building then bringing = Bring(elapsed) end
		if moved then
			Draw(true, more)
			if not more and pane.onStill then pane.onStill() end
		else
			-- The camera is still, so the model stays as it is.
			if drawing then Route() end
			Flares()
		end
		return more or bringing or building ~= nil
	end
	function pane:Building() return building ~= nil end
	function pane:Flying() return goal ~= nil or stride ~= nil end
	flight = Shy.Driver(pane, "ShyMaps: the 3D dungeon moving", function(elapsed) return Advance(math.min(elapsed or 0, L.hitch)) end)

	-- Stops a movement where it is.
	local function Halt()
		local was = goal
		goal, chase, stride = nil, nil, nil
		push.roll = 0
		if not was then return end
		if was.kind == "fly" and was.home and was.at > 0.6 then pane.home, pane.all = true, was.all end
		if was.kind == "land" and was.at > 0.6 then
			foot = { t = was.t, n = was.n, w = was.w, u = was.u }
			eye.glass, eye.tilt = L.walkLens, was.tilt
			Rise(was.u, 0)
			if pane.onWalk then pane.onWalk(true) end
		elseif was.kind == "land" then
			pane:Listen(false)
			Rest()
		end
	end

	function pane:Reveal(index)
		if not self.place or foot then return end
		wipe(flares)
		show = { at = 0, boss = index, wait = true }
		flight:Wake()
	end

	function pane:Drawing() return show and show.at or nil end
	function pane:Revealed()
		if not show and not next(flares) then return end
		show = nil
		wipe(flares)
		if self.place then Route() end
		Flares()
	end

	function pane:Go(n, w, u, dist, yaw, tilt)
		if self.place then Fly(n, w, u, dist, yaw, tilt) end
	end

	function pane:Home()
		self.moved = true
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

	function pane:Focus(index, asked)
		if not self.place or self.at == index and not (asked and self.moved) then return end
		local spot = self:Boss(index)
		if not spot then return end
		self.at, self.moved = index, false
		if foot and Follow(spot.n, spot.w, spot.u, L.short, { spot.n, spot.w }) then return end
		Fly(spot.n, spot.w, spot.u + 1, Back(spot), Arrival(self.place, index), L.bossTilt)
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
			self.moved = true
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

	-- Around the open boss if it's in view, else around the floor in the middle.
	function pane:Turn(by)
		if not self.place then return end
		self.moved = true
		if goal and goal.kind == "orbit" then by = by + goal.turn * (1 - Ease(goal.at)) end   -- several turns in a row add up
		if foot then
			Start({ kind = "orbit", n = eye.gn, w = eye.gw, u = eye.gu, right = 0, up = 0, ahead = eye.dist, turn = by, at = 0, time = L.turn, from = From() })
			return
		end
		local home, all = self.home, self.all
		if goal and goal.home then
			home, all, by = true, goal.all, by + goal.turn * (1 - Ease(goal.at))
		end
		if home then
			local yaw = eye.yaw + by
			local gn, gw, gu, dist = Whole(yaw, goal and goal.tilt or eye.tilt, all)
			local tilt = goal and goal.tilt or eye.tilt
			Fly(gn, gw, gu, dist, yaw, tilt, L.turn, true, all)
			goal.turn = by   -- not the short way round: half a turn and more is asked for
			return
		end
		local spot = self.picked and self:Boss(self.picked)
		local x, y
		if spot then x, y = Model.Spot(eye, spot.n, spot.w, spot.u) end
		if x and math.abs(x) < eye.wide / 2 and math.abs(y) < eye.tall / 2 then
			Orbit(spot.n, spot.w, spot.u, by)
		else
			local n, w, u = Seen(eye.x, eye.y)
			Orbit(n, w, u, by)
		end
	end

	function pane:Zoom(factor, x, y)
		if not self.place then return end
		if foot then
			-- Forward and back, on the floor.
			goal, stride, self.moved = nil, nil, true
			push.roll = push.roll + math.log(factor) / math.log(L.wheel) * L.notch
			flight:Wake()
			return
		end
		if goal and goal.kind == "land" then return end
		local home, all = self.home, self.all
		if goal and goal.home then home, all = true, goal.all end
		if Ahead(self.place, self.entry) == self.place.cloud then all = home end
		self.moved = true
		-- Several wheel steps in a row add up: they go on from where the camera is going.
		local tn, tw, tu, dist = eye.n, eye.w, eye.u, eye.dist
		if chase then tn, tw, tu, dist = chase.n, chase.w, chase.u, chase.dist end
		if factor > 1 then
			local n, w, u = Seen(x or eye.x, y or eye.y)
			local s = 1 / factor
			local far = math.sqrt((tn - n) ^ 2 + (tw - w) ^ 2 + (tu - u) ^ 2) * s
			if far < L.near then s = math.min(1, s * L.near / far) end
			Start(nil)
			self.home = false
			chase = { n = n + (tn - n) * s, w = w + (tw - w) * s, u = u + (tu - u) * s, dist = math.max(L.near, dist * s) }
		else
			local n, w, u, most = Whole(eye.yaw, eye.tilt, true)
			local to = dist / factor
			if home or to >= most * 0.97 then
				if not (home and all) then Fly(n, w, u, most, nil, nil, L.fly, true, true) end
				return
			end
			-- Toward the place from which the whole dungeon is seen, so it always comes back into view.
			local s = math.min(1, (to - dist) / (most - dist))
			n, w, u = n - eye.an * most, w - eye.aw * most, u - eye.au * most
			Start(nil)
			chase = { n = tn + (n - tn) * s, w = tw + (w - tw) * s, u = tu + (u - tu) * s, dist = to }
		end
		-- It ends with the middle of the view over the dungeon, or the next drag would have to pull it back there.
		local to = chase.dist
		local dn, dw = Inward(chase.n + eye.an * to, chase.w + eye.aw * to, chase.u + eye.au * to, L.past)
		chase.n, chase.w = chase.n + dn, chase.w + dw
		flight:Wake()
	end

	function pane:PadZoom(factor, mark)
		if not self.place then return end
		if factor > 1 and mark and mark.n and not foot then
			local dist = goal and goal.dist or eye.dist
			if dist / factor < L.enter then
				self:Walk(mark.n, mark.w, mark.u)
				return
			end
			self.moved = true
			Fly(mark.n, mark.w, mark.u + 1, math.min(dist / factor, L.boss * 2), nil, nil, L.turn)
		else
			self:Zoom(factor)
		end
	end

	-- Turns by angles. n, w, u: the place it turns around, nil: the place it looks at.
	local function Tilted(left, down, n, w, u)
		local low, high = L.low, L.high
		if foot then low, high = L.up, L.down end
		local yaw, tilt = (eye.yaw + left) % (2 * math.pi), math.max(low, math.min(high, eye.tilt + down))
		if not n then
			eye.yaw, eye.tilt = yaw, tilt
			Stand()
			if foot then Rise(foot.u, 0) end
			return
		end
		local dn, dw, du = n - eye.n, w - eye.w, u - eye.u
		local right, up, ahead = dn * eye.rn + dw * eye.rw, dn * eye.un + dw * eye.uw + du * eye.uu, dn * eye.an + dw * eye.aw + du * eye.au
		local was = eye.tilt
		eye.yaw, eye.tilt = yaw, tilt
		Around(n, w, u, right, up, ahead)
		if eye.u < u + L.above then   -- never under the floor
			eye.tilt = was
			Around(n, w, u, right, up, ahead)
		end
		Look()
	end
	function pane:Spin(left, down)
		if not self.place then return end
		self.moved = true
		Halt()
		if foot then
			Tilted(left, down)
		elseif self.home then
			eye.yaw, eye.tilt = (eye.yaw + left) % (2 * math.pi), math.max(L.low, math.min(L.high, eye.tilt + down))
		else
			Tilted(left, down, Seen(eye.x, eye.y))
		end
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
		if new then building = nil end
		if new or other then
			if entry then Ahead(place, entry) end   -- sets entry.aside
			self.place, self.entry, self.start = place, entry, entry and not entry.aside and entry.face or nil
			if not self.start then   -- no known way in, or one that turns off to a side: the angle that shows the dungeon largest
				Room()
				local least = math.huge
				for k = 0, 11 do
					local _, _, _, dist = Whole(k * math.pi / 6, L.start)
					if dist < least * 0.99 then least, self.start = dist, k * math.pi / 6 end
				end
			end
		end
		-- The whole route draws itself in a dungeon that comes into view, and the route to a boss that is opened. A boss
		-- opened before the whole route is drawn doesn't end that.
		local whole = new or self.unseen
		if whole or opts.picked and opts.picked ~= self.picked and not (show and not show.boss) then
			wipe(flares)
			show = { at = 0, boss = not whole and opts.picked or nil, wait = true }
			self.unseen = false
		end
		if new then
			Leave()
			Start(nil)
			self.home, self.all, self.at, self.moved = true, false, nil, false
			eye.tilt, eye.yaw = L.start, self.start
			Open()
			building = not place.ready and coroutine.create(Prepare) or nil
		end
		self.map = map
		local was = self.picked
		self.picked, self.onBoss, self.onDoor, self.onOut, self.door = opts.picked, opts.onBoss, opts.onDoor, opts.onOut, opts.door
		self.tones, self.onHover, self.hot = opts.tones, opts.onHover, nil
		self.done, self.next = opts.done, opts.next
		-- With the boss closed it goes back, unless you've looked elsewhere since.
		if not foot and (was and not self.picked and not self.moved or other and not new and self.home) then self:Home() end
		if not self.picked then self.at = nil end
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
		if foot then show = nil end
		self:Lay()
		if show or building then flight:Wake() end
	end

	-----------------------------------------------------------------------
	-- The mouse
	-----------------------------------------------------------------------
	-- The mouse, in units right and up from the sheet's middle.
	local function Cursor()
		local x, y = GetCursorPosition()
		local s = sheet:GetEffectiveScale()
		local cx, cy = sheet:GetCenter()
		return x / s - (cx or 0), y / s - (cy or 0)
	end

	-- drag: button: the first one pressed. x, y: where the mouse was last. n, w, u: the place under it when it was pressed, which
	-- a left drag keeps under the mouse and a right drag turns around. far: how far away it was. both: the other button is down
	-- too. moved: it isn't a click any more. out: how far past the dungeon's edge the middle was, in yards. rough: the last frame left out what is only worked out once the camera is still.

	-- Moves the camera level, so the place that was grabbed is under the mouse at x, y again.
	local function Move(x, y)
		local across, up = (x - eye.x) / eye.lens, (y - eye.y) / eye.lens
		local slope = eye.au + eye.uu * up
		-- Near the horizon a small drag would go very far.
		local far = slope < 0 and (drag.u - eye.u) / slope or math.huge
		far = math.max(0, math.min(far, L.reach * drag.far))
		eye.n = drag.n - (eye.an + eye.rn * across + eye.un * up) * far
		eye.w = drag.w - (eye.aw + eye.rw * across + eye.uw * up) * far
		Look()
		-- The middle of the view stays over the dungeon. A drag that starts farther out isn't pulled back, it only can't go on out.
		local dn, dw = Inward(eye.gn, eye.gw, eye.gu, math.max(L.past, drag.out))
		eye.n, eye.w = eye.n + dn, eye.w + dw
		eye.gn, eye.gw = eye.gn + dn, eye.gw + dw
		Open(eye.gn, eye.gw, eye.gu)
	end

	local function Grab(x, y)
		drag.x, drag.y = x, y
		drag.n, drag.w, drag.u = Seen(x, y)
		-- A wall right in front of the camera isn't what you mean to hold. The floor behind it is.
		if not foot and drag.button == "LeftButton" and (drag.n - eye.n) ^ 2 + (drag.w - eye.w) ^ 2 + (drag.u - eye.u) ^ 2 < (eye.dist / 2) ^ 2 then
			drag.n, drag.w, drag.u = Level(x, y)
		end
		drag.far = math.max(L.near, math.sqrt((drag.n - eye.n) ^ 2 + (drag.w - eye.w) ^ 2 + (drag.u - eye.u) ^ 2))
		drag.out = not foot and select(3, Outside(eye.gn, eye.gw, eye.gu)) or 0
	end

	local function Dragged()
		local x, y = Cursor()
		local dx, dy = x - drag.x, y - drag.y
		if not drag.moved and dx * dx + dy * dy < L.click then return end
		if dx == 0 and dy == 0 then
			if drag.rough then
				drag.rough = false
				Draw(true)
			end
			return
		end
		drag.moved, pane.moved = true, true
		if foot then
			Tilted(-dx * L.look, -dy * L.look)
		elseif drag.button == "LeftButton" then
			if pane.home then zoomed = eye.dist end
			pane.home = false
			Move(x, y)
		else
			if pane.home then
				pane.home = false
				Grab(drag.x, drag.y)
			end
			Tilted(-dx * L.yaw, -dy * L.tilt, drag.n, drag.w, drag.u)
		end
		drag.x, drag.y = x, y
		-- While you walk, the flight draws.
		if not (foot and stepping) then
			drag.rough = true
			Draw(true, true)
		end
	end
	local function Released()
		drag = nil
		sheet:SetScript("OnUpdate", nil)
	end
	sheet:SetScript("OnMouseDown", function(_, button)
		if not pane.place or (button ~= "LeftButton" and button ~= "RightButton") then return end
		if drag then
			if button ~= drag.button and foot then
				drag.both, drag.moved = true, true
				flight:Wake()
			end
			return
		end
		Halt()
		drag = { button = button, moved = false }
		Grab(Cursor())
		pane:Listen(true)
		sheet:SetScript("OnUpdate", Dragged)
	end)
	sheet:SetScript("OnMouseUp", function(_, button)
		if not drag then return end
		if drag.both then
			-- The other one goes on looking around.
			drag.both = false
			if button == drag.button then drag.button = button == "LeftButton" and "RightButton" or "LeftButton" end
			return
		end
		if drag.button ~= button then return end
		local was = drag
		Released()
		if not pane.place then return end
		if was.moved then
			if not foot and not pane.home then
				-- After a turn the middle is somewhere else, at a distance that has nothing to do with the zoom before.
				Rest(was.button == "LeftButton" and zoomed or nil)
				Draw()
			elseif was.rough then
				Draw(true)
			end
			return
		end
		if button == "LeftButton" then
			local n, w, u = Model.Ray(Model.Get(pane.place.key), eye, Cursor())
			if foot then
				pane.moved = true
				if n then Follow(n, w, u) end
			elseif n and not pane:Walk(n, w, u) then
				Fly(n, w, u, math.min(eye.dist, L.walk))
			end
		elseif not pane:Home() and pane.onOut then
			pane.onOut()
		end
	end)
	sheet:EnableMouseWheel(true)
	sheet:SetScript("OnMouseWheel", function(_, delta)
		local x, y = Cursor()
		pane:Zoom(L.wheel ^ delta, x, y)
		if not drag or foot then return end
		-- During a drag the zoom is instant, and the drag goes on from here.
		if goal or chase then Advance(math.huge) end
		drag.moved = true
		Grab(x, y)
	end)

	-----------------------------------------------------------------------
	-- The movement keys
	-----------------------------------------------------------------------
	-- The keys the player moves with, by the game's bindings. Only on the floor or on the way down to it, with the mouse over
	-- the view and out of combat. A click outside the window gives them to the game until the next one into the view. Any
	-- other key, and every key at any other time, goes to the game.
	local MOVES = { MOVEFORWARD = "ahead", MOVEBACKWARD = "back", TURNLEFT = "left", TURNRIGHT = "right", STRAFELEFT = "aside", STRAFERIGHT = "beside" }
	local ear
	function pane:Listen(on)
		on = on and (foot ~= nil or goal ~= nil and goal.kind == "land") and not InCombatLockdown() and not UI.PadOn()
		if not on then
			wipe(keys)
			if ear then ear:Hide() end
			return
		end
		if not ear then
			ear = CreateFrame("Frame", nil, sheet)
			ear:Hide()
			ear:SetPropagateKeyboardInput(true)
			ear:EnableKeyboard(true)
			ear:SetScript("OnKeyDown", function(self, key)
				-- Only ESCAPE and the movement keys stay here. SetPropagateKeyboardInput is protected in combat, and the ear is hidden then.
				if InCombatLockdown() then return end
				-- By the mouse's place, because the marks and buttons on the view take OnEnter and OnLeave from the sheet.
				local here = drag ~= nil or sheet:IsMouseOver()
				local move = here and MOVES[GetBindingAction(key) or ""]
				self:SetPropagateKeyboardInput(not (move or here and key == "ESCAPE"))
				if move then
					keys[move] = key
					-- On the way down it counts from the first moment on the floor.
					if foot then goal, stride = nil, nil end
					pane.moved = true
					flight:Wake()
				elseif here and key == "ESCAPE" then
					pane:Home()
				end
			end)
			-- A key that was down before the ear listened has to come up in the game.
			ear:SetScript("OnKeyUp", function(self, key)
				if InCombatLockdown() then return end
				self:SetPropagateKeyboardInput(true)
				local move = MOVES[GetBindingAction(key) or ""]
				if move then keys[move] = nil end
			end)
			ear:SetScript("OnHide", function(self)
				self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
				wipe(keys)
			end)
			ear:RegisterEvent("PLAYER_REGEN_DISABLED")
			ear:SetScript("OnEvent", function(_, event)
				if event == "GLOBAL_MOUSE_DOWN" and parent:IsMouseOver() then return end
				pane:Listen(false)
			end)
			pane.ear = ear
		end
		ear:RegisterEvent("GLOBAL_MOUSE_DOWN")
		ear:Show()
	end

	-- Out of sight for L.rest seconds, the model, its picture and the canvas's working tables are dropped. They come back
	-- when the sheet is shown again, which can also happen without Open (the whole interface hidden and shown).
	local hides = 0
	sheet:SetScript("OnHide", function()
		pane.unseen = true
		Released()
		pane:Listen(false)
		hides = hides + 1
		local this = hides
		C_Timer.After(L.rest, function()
			if this ~= hides or sheet:IsVisible() then return end
			rested = true
			canvas:Rest()
			if inset then
				inset.canvas:Rest()
				inset.key = nil
			end
			Model.Forget()
		end)
	end)
	sheet:SetScript("OnShow", function()
		hides = hides + 1
		-- Shown again without Open, which would have come by then: the route is as it was.
		C_Timer.After(0, function() pane.unseen = false end)
		if not rested then return end
		-- Open draws right after this when the journal opens, and may be about another dungeon. Wait for it.
		C_Timer.After(0, function()
			if rested and sheet:IsVisible() then Draw() end
		end)
	end)
	Shy:On("SHY_THEME", function()
		pane.rim, dust.wide = nil, nil
		if pane:IsShown() then pane:Lay() end
	end)
	return pane
end
