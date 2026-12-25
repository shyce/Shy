-- The lit quest areas on the world map and the minimap: where to find what a quest needs.
--
-- One stop is lit at a time: the pin you hover or clicked, or else what the leading stop needs now. Pins.lua picks it.
--
-- Words used here:
--   kind      what you do there (ns.KIND: kill, loot, gather...). It sets the color.
--   ground    an outline around the spawns of one kind, with a faint fill. For enemies, which roam.
--   pointer   an icon at an exact place: an object, a person, an enemy with few spawns
--   dot       one spawn on a ground
--   area      the game's polygon for a quest. It becomes the ground when the data has no spawns (made.Blobs).
--   set       everything to draw for one stop on one map (made.Make)
--   under     underground, as in a cave. Drawn dashed, and gray until you're down there (Ink).
--   rim       where a ground goes past the minimap's edge, its outline continues along that edge
--   plate     the frame the minimap's ground is drawn on. Walking only slides it.
--
-- Tracing a large outline and asking the game for an area take too long for one frame, so they run as jobs, and the
-- maps are drawn again when one is done. The route is rebuilt often, so outlines and sets are cached by what they were
-- made from. The minimap's code runs every frame while you move: set only what changed there, and make no tables.

local ADDON, ns = ...
local D, W, L, R = ns.Data, ns.World, ns.Log, ns.Route
local UI = Shy.UI
local C = UI.colors

local Ground = {}
ns.Ground = Ground

local UNITS = 10000    -- map units across a map. Places in the data are in these.
local SHAPE = {
	radius = 40,  -- yards from a spawn to the outline: how far it roams, and room to pull it
	floor = 13,  -- but at least this many screen pixels on the world map
	step = 1.3,  -- the radius grows in steps of this factor, so a zoom seldom needs a new outline
	reach = 1.5,  -- radii from a spawn that the grid covers
	fine = 3,  -- grid cells per radius
	hole = 14,  -- a gap smaller than this is filled, in square radii
	slack = 0.03,  -- how far the simplified outline may be off, in radii
	most = 1500,  -- spawns per set
	few = 12,  -- up to this many spawns, nearly all far apart, get pointers and no ground
}
SHAPE.level = 1 - 1 / SHAPE.reach  -- the grid's value one radius from a spawn, where the outline is (Ground.Loops)
-- Scratch tables for Gather: one list's spawns on the map, and which of them are underground.
SHAPE.lows = {}
SHAPE.mine = { n = 0, x = {}, y = {}, north = {}, west = {} }
-- Sizes are screen pixels on the world map, and minimap units on the minimap.
local DRAW = {
	miniMost = 70,  -- pointers on the minimap
	miniDots = 160,  -- dots on the minimap. They only show while you stand on the ground.
	miniDot = 16,  -- size of a cell of Spawns.blp. The dot itself is about ten of it.
	dotLight = 0.45,  -- a dot's face: this far from its color to white
	dotDeep = 0.32,  -- its dark rim: this much of its color
	miniFar = 80,  -- yards past the minimap's corner that are still chosen, since you walk on before the next choice
	miniNear = 25,  -- yards from you where a pointer starts to fade, to keep your arrow clear
	miniNearAlpha = 0,
	-- A pointer is as big as a quest objective's mark on the same map.
	spot = Shy.Art.Side(Shy.Maps.MARKER.map.quest),
	miniSpot = Shy.Art.Side(Shy.Maps.MARKER.mini.quest),
	mapDot = 14,
	mapDots = 400,  -- dots on the world map
	-- Thickness of the outline and its glow. Both textures are centered on the outline: Edge has its shadow on the outer
	-- half, Glow is empty there.
	edge = 8,
	glow = 28,
	miniEdge = 6,
	miniGlow = 16,
	widthSlack = 0.03,  -- widths and icons are only resized once a zoom puts them off by this share
	-- The fill is rows of plain lines. They're opaque, and this is the alpha of the frame they're on.
	fillAlpha = 0.16,
	miniFillAlpha = 0.14,
	fillRow = 3,
	miniFillRow = 6,
	fillMost = 600,  -- rows per ground, however far you zoom in
	-- Underground: the length of the dashes and gaps, and how strong the fill and glow are.
	dash = 7, dashGap = 5, miniDash = 5, miniDashGap = 4,
	dashMost = 240,  -- dashes per outline. A longer outline gets longer dashes.
	underFill = 0.5, underGlow = 0.4,
	underGrey = { 0.6, 0.61, 0.64 },
	breath = 2.4,  -- seconds for the glow to fade from full to breathLow
	breathLow = 0.78,
	-- The light that runs along a clicked ground's outline. Speed is per second.
	gleamLength = 90,
	gleamSpeed = 190,
	gleamWide = 2.6,
	apart = 100,  -- map units: a quest giver object whose spawns span more than this could be at any of them
	names = 2,  -- names in a hover's row before "+3"
}
-- Each kind's column in Spawns.blp: 8 columns, the dark rim in the top row and the face below it.
local SPAWN_CELL = { kill = 0, loot = 1, gather = 2, talk = 3, go = 4, find = 5, escort = 6, body = 7, farm = 1 }
local SOLID = "Interface\\Buttons\\WHITE8X8"
local MEDIA = ns.MEDIA
local EDGE_ART, GLOW_ART, DASH = MEDIA .. "Edge", MEDIA .. "Glow", MEDIA .. "Dash"
local Art = Shy.Art
local DOT_ART = ns.MEDIA .. "Spawns"
local STRIPE = { 0.25, 0.5 } -- the solid part of Dash.blp, left to right
-- The game's areas. A QuestPOIFrame can only draw Blizzard's textures (ours come out solid green) and can't be tinted.
-- So it's asked for the shape instead: UpdateMouseOverTooltip(x, y) returns whether a point is inside. The points of a
-- grid that are inside become a ground like any other. If there are none, the frame itself is shown, with the game's
-- white border and no fill.
local BLOB = {
	sample = 160,  -- grid points across the map. There are two thirds as many down.
	fill = 0,
	border = 255,
	scalar = 1.0,
	spline = 12,
	reach = 1.15,  -- grid cells from a point to the outline
	near = 2,  -- a spawn up to this many cells away belongs to a piece of the area (Live)
}
local BLIZZARD_BORDER_WHITE = "Interface\\WorldMap\\UI-QuestBlob-Outside-white"
local BLIZZARD_FILL = "Interface\\WorldMap\\UI-QuestBlob-Inside"

-- A line's texture has its top on the left of the direction it's drawn in. Outlines run so that this is the outside.

-- Marks, grounds and pointers of a kind share its color (Marks.lua).
local KIND = ns.KIND
Ground.KIND = KIND
-- Drawing order. The last is on top.
local ORDER = { "kill", "loot", "gather", "talk", "buy", "go", "escort", "farm", "find" }
-- Lists of places come with a `what`: { how, name, id, quest, objective, pinned, needs, object }. `how` is what you do
-- there, from GoalPlaces in Route.lua, or "start", "find" or "farm" from this file. HOW gives its kind.
local HOW = ns.HOW
local UNDER = 1        -- W.SpawnLevel's and Shy.Way.Level's value for underground
-- For hovers, where the kind's word doesn't fit.
local WORD = { use = "Use", sells = "Buy", auction = "Buy at", start = "Quest" }
local FOUND = { how = "find" }
-- True for an object. It doesn't roam, so it gets pointers and never a ground.
local STILL = { use = true, holds = true }
local function Still(what)
	return what ~= nil and (STILL[what.how] or what.object) == true
end
-- Only these get a ground. A search ("find") mostly looks for creatures.
local ENEMY = { kill = true, drops = true, find = true, farm = true }

-- Jobs

-- For tracing a large outline and asking the game for an area. A job is a coroutine that calls Breathe() often, which
-- yields once the jobs have used their share of the frame.
local SHARE = 2              -- milliseconds a frame for all jobs
local jobs = {}              -- oldest first: { run (the coroutine), name, took, fail }
local working = false        -- a job is running right now
local sliceFrom = 0          -- when this frame's share began
local stepping = false       -- Step will run in the next frame
local failed, failedTold     -- the last job's error, and whether chat has mentioned one

-- Drawing the world map's ground is split over frames too, but not as a job (Ground.Map). TURN is milliseconds a frame.
local laying = { TURN = 3 }
local function Breathe()
	if working then
		if debugprofilestop() - sliceFrom >= SHARE then coroutine.yield() end
	elseif laying.on and debugprofilestop() - laying.from >= laying.TURN then
		coroutine.yield()
	end
end

local Step
local function StepSoon()
	if stepping then return end
	stepping = true
	C_Timer.After(0, Step)
end

-- Runs jobs for one frame's share. A job that yields "frame" ends the share early, because it has to wait for the game.
function Step()
	stepping = false
	sliceFrom = debugprofilestop()
	local finished, broke = false, nil
	repeat
		local job = jobs[1]
		local from = debugprofilestop()
		working = true
		local ok, wish = coroutine.resume(job.run)
		working = false
		job.took = job.took + debugprofilestop() - from
		if not ok or coroutine.status(job.run) == "dead" then
			table.remove(jobs, 1)
			Shy.Clock(job.name):Lap(job.took)
			if ok then
				finished = true
			else
				broke = tostring(wish)
				if job.fail then job.fail() end
			end
		end
	until not jobs[1] or wish == "frame" or debugprofilestop() - sliceFrom >= SHARE
	Shy.Clock("jobs, a frame's share"):Lap(debugprofilestop() - sliceFrom)
	if jobs[1] then StepSoon() end
	if finished and ns.ApplyPins then ns.ApplyPins() end
	if broke then
		failed = broke
		if not failedTold then
			failedTold = true
			ns.T:Print("a quest area couldn't be drawn. |cff888888/shy errors|r has the error.")
		end
		geterrorhandler()(broke)
	end
end

-- Runs fn as a job. `fail` runs if it errors, to undo what the caller set up.
local function Later(name, fn, fail)
	jobs[#jobs + 1] = { run = coroutine.create(fn), name = name, took = 0, fail = fail }
	StepSoon()
end

-- Returns the outline around the n points, cached by `key`. With `wait`, more than SOON points are traced as a job, and
-- it returns nil until that's done.
local SOON = 150
local MOST_TRACED = 60
local traced, tracedCount = {}, 0   -- by key: Ground.Loops' result, or false while a job is on it
-- By key: when it was last asked for, as a count of calls (clock). done: goes up when a job finishes one.
local tracedAt = { clock = 0, done = 0 }
local function Traced(key, xs, ys, n, radius, wait)
	local loops = traced[key]
	tracedAt.clock = tracedAt.clock + 1
	if loops then
		tracedAt[key] = tracedAt.clock
		return loops
	end
	if loops == false and wait then return nil end
	if loops == nil then
		-- Full: drop only the one unused the longest. Dropping all would trace everything again and again on a big route.
		if tracedCount >= MOST_TRACED then
			local oldest, stamp
			for k, at in pairs(tracedAt) do
				if k ~= "clock" and traced[k] and (not stamp or at < stamp) then oldest, stamp = k, at end
			end
			if oldest then
				traced[oldest], tracedAt[oldest] = nil, nil
				tracedCount = tracedCount - 1
			end
		end
		tracedAt[key] = tracedAt.clock
		if wait and n > SOON then
			tracedCount = tracedCount + 1
			-- The caller reuses its lists, so the job needs copies.
			local px, py = {}, {}
			for i = 1, n do px[i], py[i] = xs[i], ys[i] end
			traced[key] = false
			Later("outline, as a job", function()
				traced[key] = Ground.Loops(px, py, n, radius)
				tracedAt.done = tracedAt.done + 1
			end, function()
				traced[key], tracedAt[key] = nil, nil
				tracedCount = tracedCount - 1
			end)
			return nil
		end
	end
	local from = debugprofilestop()
	loops = Ground.Loops(xs, ys, n, radius)
	Shy.Clock("outline, at once"):Lap(debugprofilestop() - from)
	-- Counted only now, because Ground.Map can abandon its coroutine in the middle of Loops.
	if traced[key] == nil then tracedCount = tracedCount + 1 end
	traced[key] = loops
	return loops
end

-- What a stop is about

-- Turns { map, x, y } points into the data's format: a list of { map, points = { x, y, x, y, ... } }.
local function AsPlaces(points)
	local places, by = {}, {}
	for _, point in ipairs(points) do
		local place = by[point.map]
		if not place then
			place = { map = point.map, points = {} }
			by[point.map] = place
			places[#places + 1] = place
		end
		place.points[#place.points + 1] = point.x
		place.points[#place.points + 1] = point.y
	end
	return places
end

-- Ground.Of(stop, live) collects what to light for a stop. Returns the lists of places, the names of what's there, and
-- a `what` for each list. The next call reuses all three tables.
--   live   only what's left to do, for a stop you didn't pick yourself: no quests to accept or turn in.
-- OF holds its helpers and the tables they fill. kills and starts cache the `what` tables made here.
local OF = { lists = {}, names = {}, whats = {}, seen = {}, named = {}, asked = {}, NONE = {}, more = {}, called = {},
	groundNames = {}, kills = setmetatable({}, { __mode = "k" }), starts = setmetatable({}, { __mode = "k" }) }
-- Adds the lists in `more` and the names in `called`. what: one for all of them, or a table with one for each list.
function OF.Take(more, called, what)
	local lists, whats, seen = OF.lists, OF.whats, OF.seen
	for i, places in ipairs(more or OF.NONE) do
		if not seen[places] then
			seen[places] = true
			lists[#lists + 1] = places
			whats[#lists] = what and (what.how and what or what[i]) or FOUND
		end
	end
	local names, named = OF.names, OF.named
	for _, name in ipairs(called or OF.NONE) do
		if not named[name] then
			named[name] = true
			names[#names + 1] = name
		end
	end
end
function OF.One(places, name, what)
	OF.more[1], OF.called[1] = places, name
	OF.Take(OF.more, OF.called, what)
end
-- objective: nil for the whole quest.
function OF.Quest(id, objective)
	local key = id * 100 + (objective or 0)
	if OF.asked[key] then return end
	OF.asked[key] = true
	OF.Take(R.Ground(id, objective))
end
-- True if a quest you haven't taken only starts from items, and you have none of them.
function OF.AwaitsStarterItem(id)
	if not id or L.Has(id) or L.Done(id) then return false end
	local quest = D.Quest(id)
	if not (quest and quest.starts and quest.starts[1]) then return false end
	local hasItem = false
	for _, token in ipairs(quest.starts) do
		if token.kind ~= "i" then return false end
		hasItem = true
		if (C_Item.GetItemCount(token.id) or 0) > 0 then return false end
	end
	return hasItem
end
-- Adds the places of one goal token. R.GroundOf returns no names, so they're taken from its sources.
function OF.TakeGroundOf(token)
	local lists, called, from = R.GroundOf(token)
	if (not called or not called[1]) and from then
		local buf, n = OF.groundNames, 0
		for i = 1, #lists do
			local w = from[i]
			if w and w.name and w.name ~= "" then
				n = n + 1
				buf[n] = w.name
			end
		end
		for i = n + 1, #buf do buf[i] = nil end
		called = buf
	end
	OF.Take(lists, called, from)
end
-- Adds where to start a quest you haven't taken, when its pin alone doesn't show it: an item you don't have (what drops
-- or sells it), or an object that could be at any of several far apart spawns.
function OF.Starter(id)
	if not id or L.Has(id) or L.Done(id) then return end
	local quest = D.Quest(id)
	for _, token in ipairs(quest and quest.starts or OF.NONE) do
		if token.kind == "i" and (C_Item.GetItemCount(token.id) or 0) == 0 then OF.TakeGroundOf(token) end
		local object = token.kind == "o" and D.Object(token.id)
		local ground = object and D.Ground(object)
		local map, left, right, top, bottom, apart
		for _, place in ipairs(ground or OF.NONE) do
			if not place.dungeon and place.points[1] then
				apart = apart or (map ~= nil and map ~= place.map)
				map = place.map
				for i = 1, #place.points, 2 do
					local x, y = place.points[i], place.points[i + 1]
					left, right = math.min(left or x, x), math.max(right or x, x)
					top, bottom = math.min(top or y, y), math.max(bottom or y, y)
				end
			end
		end
		if apart or (map and (right - left > DRAW.apart or bottom - top > DRAW.apart)) then
			local by = OF.starts[object] or {}
			OF.starts[object] = by
			by[id] = by[id] or { how = "start", name = object.name, quest = id, object = true }
			OF.One(ground, object.name, by[id])
		end
	end
end
-- Adds what a guide step needs (its view from G.View).
function OF.View(view, live)
	if not view then return end
	for _, line in ipairs(view.lines) do
		-- With `live`, objectives and items show even if another line has to be done first (not line.can). The step's one
		-- pin is for all of them.
		local objective = line.command == "complete" or line.command == "collect"
		if line.id and not line.done and (not live or line.can or objective) then
			if line.command == "complete" then
				OF.Quest(line.id, line.objective or tonumber((line.spec or ""):match("^%s*%-?%d+%s*,%s*(%d+)")) or 1)
			elseif line.command == "accept" then
				if not live and not OF.AwaitsStarterItem(line.id) then OF.Quest(line.id) end
				OF.Starter(line.id)
			elseif line.command == "collect" then
				OF.TakeGroundOf({ kind = "i", id = line.id })
			elseif not live and line.command == "turnin" then
				OF.Quest(line.id)
			end
		end
	end
	local vt = view.targets
	if vt and vt[1] then
		local anyOpen = false
		for _, line in ipairs(view.lines) do
			if not line.done and (not live or line.can) then anyOpen = true break end
		end
		if anyOpen then
			for _, target in ipairs(vt) do
				local parentDone = false
				if target.of then
					for _, line in ipairs(view.lines) do
						if line.number == target.of and line.done then parentDone = true break end
					end
				end
				local npc = not parentDone and target.kind == "mob" and target.npc and D.Npc(target.npc)
				if npc then
					OF.kills[npc] = OF.kills[npc] or { how = "kill", name = npc.name, id = npc.id }
					OF.One(D.Ground(npc), npc.name, OF.kills[npc])
				end
			end
		end
	end
end
-- True if a stop should light only one objective, not all of its quest's: it's one objective's pin (key
-- "goal766:2"), or you pointed the arrow at a stop other than the leading one.
function OF.Alone(each)
	local key = each.key
	if key and key:find("^goal%d+:") then return true end
	local target = ns.Arrow and ns.Arrow.Target and ns.Arrow.Target()
	return target ~= nil and not target.lead and target.about == each
end
-- Adds what one stop needs. A merged pin has several (stop.members).
function OF.Member(each, live)
	for _, action in ipairs(each.actions or OF.NONE) do
		-- While you're in its area (each.among), a quest with several objectives lights them all, each in a different shade.
		local several = each.among and action.kind == "goal" and ns.Objectives(action.id) ~= nil and not OF.Alone(each)
		local skipObjectives = action.kind == "pickup" and (OF.AwaitsStarterItem(action.id) or L.Has(action.id) or L.Done(action.id))
		if (not live or action.kind == "goal") and not skipObjectives then
			OF.Quest(action.id, not several and each.objective or nil)
		end
		if action.kind == "pickup" then OF.Starter(action.id) end
	end
end
function Ground.Of(stop, live)
	-- A search result or ShyFarm's farm has its places in stop.places.
	if not stop.ground and stop.places then stop.ground = { AsPlaces(stop.places) } end
	if stop.ground then
		local whats = {}
		local how = stop.farm and "farm" or "find"
		for i = 1, #stop.ground do whats[i] = { how = how, name = stop.who } end
		return stop.ground, { stop.who }, whats
	end
	local lists, names, whats = wipe(OF.lists), wipe(OF.names), wipe(OF.whats)
	wipe(OF.seen)
	wipe(OF.named)
	wipe(OF.asked)
	-- A zone's pin shows its quest givers.
	if stop.kind == "zone" then
		if live then return lists, names, whats end
		for _, quest in ipairs(stop.zone.quests) do
			for _, token in ipairs(quest.starts) do
				local thing = (token.kind == "n" or token.kind == "o") and D.Thing(token.kind, token.id)
				if thing and (token.kind == "o" or L.Friendly(thing)) then
					local found = {}
					for _, place in ipairs(thing.places) do
						if place.map == stop.zone.map and not place.dungeon and place.points[1] then
							found[#found + 1] = { map = place.map, points = { place.points[1], place.points[2] } }
						end
					end
					OF.One(found, thing.name, { how = "start", name = thing.name, object = token.kind == "o" })
				end
			end
		end
		return lists, names, whats
	end
	if live or not stop.views then
		OF.View(stop.view, live)
	else
		for _, view in ipairs(stop.views) do OF.View(view, live) end
	end
	if not stop.view then
		if stop.members then
			for _, each in ipairs(stop.members) do OF.Member(each, live) end
		else
			OF.Member(stop, live)
		end
	end
	return lists, names, whats
end

-- Ground.Working returns the stop to light when you haven't picked one: `stop` if it has places to show, or the first
-- of the next AHEAD that does, so a turn-in on the way doesn't hide the area you're working in. If none does, `stop`.
local AHEAD = 4
function OF.Looks(each)
	for _, places in ipairs((Ground.Of(each, true))) do
		for _, place in ipairs(places) do
			if not place.dungeon and place.points[1] then return true end
		end
	end
	return false
end
function Ground.Working(stop)
	local Looks = OF.Looks
	if stop and Looks(stop) then return stop end
	for i = 1, math.min(#R.stops, AHEAD) do
		local each = R.stops[i]
		if each ~= stop and each.kind ~= "zone" and each.kind ~= "fly" and each.kind ~= "errand" and Looks(each) then return each end
	end
	return stop
end

-- Map to world

-- Three corners of a zone's map in the world are enough to work out any point, without asking the game for each spawn.
-- Returns nil if the game can't place the map. frames has a frame by map, plus n (how many) and missed (failed tries),
-- which Prepare uses.
local frames = {}
local function Frame(map)
	local frame = frames[map]
	if not frame then
		local c, n0, w0 = W.ToWorld(map, 0, 0)
		local cx, nx, wx = W.ToWorld(map, UNITS, 0)
		local cy, ny, wy = W.ToWorld(map, 0, UNITS)
		if not c or cx ~= c or cy ~= c then
			frames.missed = (frames.missed or 0) + 1
			return nil
		end
		frame = { continent = c, n0 = n0, w0 = w0, nx = (nx - n0) / UNITS, wx = (wx - w0) / UNITS,
			ny = (ny - n0) / UNITS, wy = (wy - w0) / UNITS, yards = math.sqrt((nx - n0) ^ 2 + (wx - w0) ^ 2) }
		frame.tall = math.sqrt((ny - n0) ^ 2 + (wy - w0) ^ 2)
		if frame.yards <= 0 then
			frames.missed = (frames.missed or 0) + 1
			return nil
		end
		frames[map] = frame
		frames.n = (frames.n or 0) + 1
	end
	return frame
end

-- Map units to world yards: north, west.
local function ToWorld(frame, x, y)
	return frame.n0 + frame.nx * x + frame.ny * y, frame.w0 + frame.wx * x + frame.wy * y
end

-- Outlines

-- The outline around everything within a radius of any spawn, by marching squares. A grid node's value says how near
-- its nearest spawn is: 1 on it, SHAPE.level one radius away, 0 from SHAPE.reach radii on. The outline is where it's
-- SHAPE.level.

-- The edges where the outline enters and leaves a grid square (1 top, 2 right, 3 bottom, 4 left), with the ground on
-- its left when y points down. The index is the sum of the corners inside: top left 1, top right 2, bottom right 4,
-- bottom left 8. SADDLE is for two opposite corners, which count as separate or joined.
local SEGMENTS = {
	{ 4, 1 }, { 1, 2 }, { 4, 2 }, { 2, 3 }, false, { 1, 3 }, { 4, 3 }, { 3, 4 }, { 3, 1 }, false, { 3, 2 }, { 2, 4 }, { 2, 1 }, { 1, 4 },
}
local SADDLE = { [5] = { { 4, 1, 2, 3 }, { 4, 3, 2, 1 } }, [10] = { { 1, 2, 3, 4 }, { 1, 4, 3, 2 } } }

-- Where the outline crosses an edge of the square at column i, row j. Returns a key for the edge, the same for both
-- squares that share it, and the point in cells. a to d: the corners' values, in SEGMENTS' order.
local function Crossing(edge, i, j, cols, a, b, c, d)
	local node = j * cols + i
	if edge == 1 then return node * 2, i + (SHAPE.level - a) / (b - a), j end
	if edge == 2 then return (node + 1) * 2 + 1, i + 1, j + (SHAPE.level - b) / (c - b) end
	if edge == 3 then return (node + cols) * 2, i + (SHAPE.level - d) / (c - d), j + 1 end
	return node * 2 + 1, i, j + (SHAPE.level - a) / (d - a)
end

-- Simplifies a closed line of `count` points (x, y, x, y, ...): drops those within `slack` of a straight line between
-- the ones it keeps. Returns a new list, with .n points.
local function Thin(loop, count, slack)
	local out, n = { loop[1], loop[2] }, 1
	local held, h = {}, 0
	for i = 2, count + 1 do
		local at = (i - 1) % count + 1
		local ax, ay = out[n * 2 - 1], out[n * 2]
		local dx, dy = loop[at * 2 - 1] - ax, loop[at * 2] - ay
		local reach = math.sqrt(dx * dx + dy * dy) * slack
		local straight = reach > 0
		if straight then
			for k = 1, h do
				local off = (loop[held[k] * 2 - 1] - ax) * dy - (loop[held[k] * 2] - ay) * dx
				if off > reach or off < -reach then
					straight = false
					break
				end
			end
		end
		if not straight and h > 0 then
			n = n + 1
			out[n * 2 - 1], out[n * 2] = loop[held[h] * 2 - 1], loop[held[h] * 2]
			h = 0
		end
		h = h + 1
		held[h] = at
	end
	out.n = n
	return out
end

-- Sorts the outlines' pieces into bands one cell high, from .top to .bottom, so Cross only checks those near a row:
-- loops.bands[band] = { ax, ay, bx, by, ... }.
local function Band(loops)
	local cell, top, bottom = loops.cell, math.huge, -math.huge
	for _, loop in ipairs(loops) do
		for i = 1, loop.n do
			local y = loop[i * 2]
			if y < top then top = y end
			if y > bottom then bottom = y end
		end
	end
	local bands = {}
	for _, loop in ipairs(loops) do
		local n = loop.n
		for i = 1, n do
			local k = i % n + 1
			local ax, ay, bx, by = loop[i * 2 - 1], loop[i * 2], loop[k * 2 - 1], loop[k * 2]
			if ay ~= by then
				for band = math.floor((math.min(ay, by) - top) / cell), math.floor((math.max(ay, by) - top) / cell) do
					local list = bands[band]
					if not list then
						list = {}
						bands[band] = list
					end
					local m = #list
					list[m + 1], list[m + 2], list[m + 3], list[m + 4] = ax, ay, bx, by
				end
			end
		end
	end
	loops.top, loops.bottom, loops.bands = top, bottom, bands
end

-- Fills `out` with every x where the row at `y` crosses the outlines, left to right, and returns how many. The ground
-- is between the first and second, the third and fourth, and so on.
local function Cross(loops, y, out)
	local list = loops.bands and loops.bands[math.floor((y - loops.top) / loops.cell)]
	if not list then return 0 end
	local n = 0
	for e = 1, #list, 4 do
		local ay, by = list[e + 1], list[e + 3]
		if (ay <= y) ~= (by <= y) then
			local x = list[e] + (y - ay) / (by - ay) * (list[e + 2] - list[e])
			local at = n
			while at >= 1 and out[at] > x do
				out[at + 1] = out[at]
				at = at - 1
			end
			out[at + 1] = x
			n = n + 1
		end
	end
	return n
end
local cuts = {}              -- Cross's `out`. Don't call Breathe while reading it.

-- Scratch lists for Ground.Loops, reused because every zoom traces again. Traces can overlap, since one that's a job
-- pauses between frames, so each takes a set of lists and gives it back.
local tracing = { spare = {}, LISTS = { "grid", "first", "last", "onward", "px", "py", "loop" } }
function tracing.Take()
	local lists = table.remove(tracing.spare)
	if not lists then
		lists = {}
		for _, name in ipairs(tracing.LISTS) do lists[name] = {} end
	end
	return lists
end
function tracing.Give(lists)
	for _, name in ipairs(tracing.LISTS) do wipe(lists[name]) end
	tracing.spare[#tracing.spare + 1] = lists
end
if Shy.Memory then
	Shy.Memory.Cache("Quest ground: the lists outlines are traced in", function() wipe(tracing.spare) end,
		function() return #tracing.spare end)
end

-- Returns the outlines around everything within `radius` of the n points: a list of closed lines { x, y, x, y, ... },
-- each with .n points and .hole if it's around a gap. With y pointing down, the ground is on a line's left. The list
-- itself has .cell and what Band adds.
function Ground.Loops(xs, ys, n, radius)
	local loops = { cell = radius / SHAPE.fine }
	if n == 0 then return loops end
	local lists = tracing.Take()
	local cell, reach = radius / SHAPE.fine, radius * SHAPE.reach
	local left, right, top, bottom = xs[1], xs[1], ys[1], ys[1]
	for i = 2, n do
		local x, y = xs[i], ys[i]
		if x < left then left = x elseif x > right then right = x end
		if y < top then top = y elseif y > bottom then bottom = y end
	end
	-- The grid has room around the points, so every outline closes.
	local far = reach / cell
	local room = math.ceil(far) + 1
	local ox, oy = left - room * cell, top - room * cell
	local cols = math.ceil((right - left) / cell) + room * 2 + 1
	local rows = math.ceil((bottom - top) / cell) + room * 2 + 1
	-- first and last: the columns in each row where the grid has values.
	local grid, first, last = lists.grid, lists.first, lists.last
	local share = 1 / reach
	for p = 1, n do
		local gx, gy = (xs[p] - ox) / cell, (ys[p] - oy) / cell
		local i0, i1 = math.ceil(gx - far), math.floor(gx + far)
		for j = math.ceil(gy - far), math.floor(gy + far) do
			local dy = (j - gy) * cell
			local row = j * cols
			for i = i0, i1 do
				local dx = (i - gx) * cell
				local near = 1 - math.sqrt(dx * dx + dy * dy) * share
				if near > (grid[row + i] or 0) then grid[row + i] = near end
			end
			if not first[j] or i0 < first[j] then first[j] = i0 end
			if not last[j] or i1 > last[j] then last[j] = i1 end
		end
		if p % 16 == 0 then Breathe() end
	end
	-- Each square's piece of outline: onward[key of the edge it enters] = key of the edge it leaves.
	local onward, px, py = lists.onward, lists.px, lists.py
	for j = 0, rows - 2 do
		local from, to = first[j], last[j]
		if first[j + 1] and (not from or first[j + 1] < from) then from = first[j + 1] end
		if last[j + 1] and (not to or last[j + 1] > to) then to = last[j + 1] end
		if from then
			local row, under = j * cols, (j + 1) * cols
			for i = from - 1, to do
				local a, b, c, d = grid[row + i] or 0, grid[row + i + 1] or 0, grid[under + i + 1] or 0, grid[under + i] or 0
				local cut = (a >= SHAPE.level and 1 or 0) + (b >= SHAPE.level and 2 or 0) + (c >= SHAPE.level and 4 or 0) + (d >= SHAPE.level and 8 or 0)
				if cut ~= 0 and cut ~= 15 then
					local pieces = SEGMENTS[cut] or SADDLE[cut][(a + b + c + d) / 4 >= SHAPE.level and 2 or 1]
					for piece = 1, #pieces, 2 do
						local key, x, y = Crossing(pieces[piece], i, j, cols, a, b, c, d)
						onward[key], px[key], py[key] = Crossing(pieces[piece + 1], i, j, cols, a, b, c, d), x, y
					end
				end
			end
		end
	end
	-- Follow the pieces until they close.
	for start in pairs(onward) do
		if onward[start] then
			local loop, count, key = lists.loop, 0, start
			repeat
				local after = onward[key]
				onward[key] = nil
				count = count + 1
				loop[count * 2 - 1], loop[count * 2] = px[key] * cell + ox, py[key] * cell + oy
				key = after
			until not onward[key]
			local area, edge = 0, 0
			for i = 1, count do
				local k = i % count + 1
				local ax, ay, bx, by = loop[i * 2 - 1], loop[i * 2], loop[k * 2 - 1], loop[k * 2]
				area = area + ax * by - bx * ay
				edge = edge + math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
			end
			-- An outer line and a gap's line run in opposite directions, so their areas have opposite signs.
			local hole = area > 0
			if count >= 3 and edge > 0 and (not hole or area / 2 > SHAPE.hole * radius * radius) then
				local kept = Thin(loop, count, SHAPE.slack * radius)
				if kept.n >= 3 then
					kept.hole = hole
					loops[#loops + 1] = kept
				end
			end
		end
	end
	tracing.Give(lists)
	Band(loops)
	return loops
end

-- What is on a map

-- Sorts the spawns of `lists` on `map` into the set, as fractions of the map:
--   set.groups[kind]   those that make up a ground, with the underground ones in .under
--   set.dots           the same spawns, one dot each
--   set.spots          those that get a pointer
--   set.rows           what hovers list, one row for each objective
-- Takes up to `room` spawns, thinned evenly, and returns how many it took. The first pass takes this map's spawns,
-- the second those listed on other maps that also fall on this one: a continent shows its zones' spawns, and some of
-- Forever's new zones have spawns listed under an old neighbor.
local function Gather(set, lists, whats, map, room)
	local own, far = 0, 0
	for _, places in ipairs(lists) do
		for _, place in ipairs(places) do
			if not place.dungeon then
				if place.map == map then own = own + #place.points / 2 else far = far + #place.points / 2 end
			end
		end
	end
	local taken = 0
	local groups, spots = set.groups, set.spots
	local frame = Frame(map)
	for pass = 1, 2 do
		local count = pass == 1 and own or far
		local left = room - taken
		if count > 0 and left > 0 then
			local every, turn = math.max(1, math.ceil(count / left)), 0
			for index, places in ipairs(lists) do
				local what = whats[index] or FOUND
				local kind = HOW[what.how] or "find"
				local here = false
				local mine = SHAPE.mine
				mine.n = 0
				for _, place in ipairs(places) do
					if not place.dungeon and (place.map == map) == (pass == 1) then
						local points = place.points
						local from = pass == 2 and Frame(place.map)
						-- Coordinates are per continent, so spawns from another would land in the wrong place.
						if from and frame and from.continent ~= frame.continent then from = nil end
						for i = 1, (pass == 1 or from) and #points or 0, 2 do
							turn = turn + 1
							if turn % every == 0 and taken < room then
								local x, y, north, west
								if pass == 1 then
									x, y = points[i] / UNITS, points[i + 1] / UNITS
									if frame then north, west = ToWorld(frame, points[i], points[i + 1]) end
								else
									local px, py = points[i], points[i + 1]
									north, west = ToWorld(from, px, py)
									x, y = ns.WorldOnMap(map, from.continent, north, west, true)
									if x and (x < 0.02 or x > 0.98 or y < 0.02 or y > 0.98) then x = nil end
								end
								if x then
									taken = taken + 1
									mine.n = mine.n + 1
									mine.x[mine.n], mine.y[mine.n], mine.north[mine.n], mine.west[mine.n] = x, y, north, west
									here = true
								end
							end
						end
					end
				end
				if here then
					-- spread: only a few spawns, nearly all far enough apart to have an outline each.
					local places_ = 0
					if mine.n <= SHAPE.few and mine.north[1] then
						places_ = mine.n <= 2 and mine.n or #Ground.Loops(mine.north, mine.west, mine.n, SHAPE.radius)
					end
					local spread = what.pinned or mine.n <= 2 or (mine.n <= SHAPE.few and places_ >= mine.n - 1)
					local key = (what.quest or "") .. ":" .. (what.objective or kind)
					local row = set.rowsBy[key]
					if not row then
						-- Only an objective of a quest with several has a letter and a shade (ns.Objective).
						local one = what.quest and what.objective and ns.Objective(what.quest, what.objective)
						row = { kind = kind, how = what.how, names = {}, quest = what.quest, objective = what.objective, letter = one,
							shade = one and one.shade }
						set.rowsBy[key] = row
						set.rows[#set.rows + 1] = row
					end
					local point = Still(what) or not ENEMY[what.how] or spread
					local lows = SHAPE.lows
					for i = 1, mine.n do
						lows[i] = frame ~= nil and mine.north[i] ~= nil and W.SpawnLevel(frame.continent, mine.north[i], mine.west[i]) == UNDER
						if lows[i] then set.anyUnder = true end
					end
					if point then
						for i = 1, mine.n do
							local n = spots.n + 1
							spots.n = n
							spots.x[n], spots.y[n], spots.kind[n], spots.north[n], spots.west[n] = mine.x[i], mine.y[i], kind, mine.north[i], mine.west[i]
							spots.row[n], spots.what[n], spots.under[n] = row, what, lows[i]
						end
					else
						local dots = set.dots
						for i = 1, dots and mine.n or 0 do
							if mine.north[i] then
								local n = dots.n + 1
								dots.n = n
								dots.north[n], dots.west[n], dots.kind[n] = mine.north[i], mine.west[i], kind
								dots.x[n], dots.y[n], dots.shade[n], dots.what[n] = mine.x[i], mine.y[i], row.shade or false, what
								dots.under[n] = lows[i]
							end
						end
					end
					if not point then
						local group = groups[kind]
						if not group then
							group = { n = 0, x = {}, y = {} }
							groups[kind] = group
						end
						for i = 1, mine.n do
							local into = group
							if lows[i] then
								into = group.under or { n = 0, x = {}, y = {} }
								group.under = into
							end
							into.n = into.n + 1
							into.x[into.n], into.y[into.n] = mine.x[i], mine.y[i]
						end
					end
					if what.name and what.name ~= "" and not row.names[what.name] then
						row.names[what.name] = true
						row.names[#row.names + 1] = what.name
					end
				end
			end
		end
	end
	return taken
end

-- True if the game has an area for the quest. The server sends one for many quests, Forever's new ones too.
local function HasBlob(id)
	local counted = rawget(_G, "GetQuestPOIBlobCount")
	if not counted or not id then return false end
	local ok, count = pcall(counted, id)
	return ok and type(count) == "number" and count > 0
end

-- Reading the game's areas (see BLOB). Each takes thousands of calls, so it runs as a job, and Ground.Sampled returns
-- the cached points.
--
-- After a fresh login the quest is in the log at once, but its area arrives later and in pieces, with QUEST_POI_UPDATE.
-- A /reload has it right away. So areas are read again:
--   on that event, all of them. A found one stays on the map meanwhile.
--   if nothing was found, when it's next needed after `wait` seconds. The wait doubles each time, up to `most`. For the
--   first MISS.timed misses a timer asks, because the game can draw an area some time after the event.
--   if it came out the same, MISS.timed more times, for pieces that are still missing.
--
-- sampled[map][quest] is one of these:
--   { n, x, y }             the points found. due: read it again. again: a job is doing that. checks: how often it came
--                           out the same.
--   { miss, wait, misses }  nothing found. miss: when. misses: how often. due: as above.
--   { asking = true, ... }  a job is reading it for the first time, or again after a miss (then with the miss's fields)
local sampled = {}
local sampler
local MISS = {
	wait = 2,
	most = 60,
	timed = 3,
}
local heard = 0              -- counts QUEST_POI_UPDATE, to notice one that came while an area was being read
local function Sampler()
	if sampler == nil then
		-- Shaped like a zone's map and invisible. It has to be on screen: the game's hit test only works for the part
		-- that is.
		local ok, frame = pcall(CreateFrame, "QuestPOIFrame", nil, UIParent)
		sampler = ok and frame or false
		if sampler then
			sampler:SetSize(1002, 668)
			sampler:SetPoint("CENTER")
			sampler:SetFrameStrata("BACKGROUND")
			sampler:SetFrameLevel(0)
			sampler:SetAlpha(0)
			pcall(sampler.SetFillTexture, sampler, BLIZZARD_FILL)
			pcall(sampler.SetBorderTexture, sampler, BLIZZARD_BORDER_WHITE)
			pcall(sampler.SetFillAlpha, sampler, 0)
			pcall(sampler.SetBorderAlpha, sampler, 0)
		end
	end
	return sampler
end

-- Runs in a job. Returns the grid's points that are in the area. The game only builds the area in the frame after
-- DrawBlob, so it waits for that first.
local function Ask(id, map)
	local frame = sampler
	local points = { n = 0, x = {}, y = {} }
	local ok = pcall(function()
		frame:SetMapID(map)
		frame:DrawNone()
		frame:DrawBlob(id, true)
	end)
	if not ok then return points end
	coroutine.yield("frame")
	local rows = math.floor(BLOB.sample * 2 / 3 + 0.5)
	local step, drop = 1 / BLOB.sample, 1 / rows
	local test = frame.UpdateMouseOverTooltip
	for j = 0, rows - 1 do
		local y = (j + 0.5) * drop
		for i = 0, BLOB.sample - 1 do
			local x = (i + 0.5) * step
			local inside, hit = pcall(test, frame, x, y)
			if inside and hit then
				points.n = points.n + 1
				points.x[points.n], points.y[points.n] = x, y
			end
		end
		Breathe()
	end
	pcall(frame.DrawNone, frame)
	return points
end

local function Same(a, b)
	if a.n ~= b.n then return false end
	for i = 1, a.n do
		if a.x[i] ~= b.x[i] or a.y[i] ~= b.y[i] then return false end
	end
	return true
end

-- For an area that came out the same when it was read again, or as nothing, which also keeps the old one. Sets a timer
-- to read it once more. since: `heard` when the reading began.
local function Settled(onMap, id, found, since)
	found.again = nil
	found.due = heard ~= since or nil
	if found.due or (found.checks or 0) >= MISS.timed then return end
	found.checks = (found.checks or 0) + 1
	C_Timer.After(MISS.wait * 2 ^ (found.checks - 1) + 0.05, function()
		if onMap[id] == found and not found.again then
			found.due = true
			if ns.ApplyPins then ns.ApplyPins() end
		end
	end)
end

-- Returns the points of the game's area for a quest, as fractions of the map, or false if none are known. Starts a job
-- if it's time to read them. The second result is true while they're being read for the first time.
function Ground.Sampled(id, map)
	local onMap = sampled[map]
	if not onMap then
		onMap = {}
		sampled[map] = onMap
	end
	local found = onMap[id]
	if found then
		if found.n and (found.again or not found.due) then return found end
		if found.asking then return false, found.miss == nil end
		if not found.n and not found.due and GetTime() - found.miss < found.wait then return false end
	end
	local hit = found and found.n and found or false
	local frame = Sampler()
	if not frame or type(frame.UpdateMouseOverTooltip) ~= "function" then return hit end
	local was = found
	local since = heard
	if hit then
		hit.again = true
	else
		onMap[id] = { asking = true, miss = was and was.miss, wait = was and was.wait, misses = was and was.misses }
	end
	Later("area asked of the game", function()
		local points = Ask(id, map)
		if hit and (points.n == 0 or Same(hit, points)) then
			Settled(onMap, id, hit, since)
		elseif points.n > 0 then
			points.checks = hit and hit.checks or nil
			onMap[id] = points
			-- If the event came during the reading, more pieces may be there now.
			points.due = heard ~= since or nil
			-- The route uses the area too (Ground.Known).
			ns.Refresh()
		else
			local miss = { miss = GetTime(), wait = was and math.min(MISS.most, was.wait * 2) or MISS.wait,
				misses = (was and was.misses or 0) + 1 }
			miss.due = heard ~= since
			onMap[id] = miss
			-- If it's due there's no need for a timer: the maps are drawn when a job ends, and that reads it again.
			if not miss.due and miss.misses <= MISS.timed then
				C_Timer.After(miss.wait + 0.05, function()
					if onMap[id] == miss and ns.ApplyPins then ns.ApplyPins() end
				end)
			end
		end
	end, function()
		if hit then
			hit.again, hit.due = nil, nil
		else
			onMap[id] = { miss = GetTime(), wait = MISS.most, misses = (was and was.misses or 0) + 1 }
		end
	end)
	return hit, was == nil
end

-- On QUEST_POI_UPDATE: marks every area to be read again. ShyQuest.lua rebuilds the route on the same event, and
-- drawing the maps then reads them.
function Ground.AreasSent()
	heard = heard + 1
	for _, onMap in pairs(sampled) do
		for _, found in pairs(onMap) do
			if found.n and not found.again then
				found.due, found.checks = true, 0
			elseif found.miss and not found.asking then
				found.due = true
			end
		end
	end
end
do
	local listen = CreateFrame("Frame")
	listen:RegisterEvent("QUEST_POI_UPDATE")
	listen:SetScript("OnEvent", function() Ground.AreasSent() end)
end

-- The game's area is for the whole quest, finished objectives included. This returns only the separate pieces with a
-- spawn of something left to do, or all of it if the data has no spawn in any piece. found: the points from
-- Ground.Sampled. Results are cached on it, by which objectives are done.
local function Live(id, map, found)
	local progress = {}
	for i, goal in ipairs(L.Has(id) and L.Goals(id) or {}) do progress[i] = goal.finished and "1" or "0" end
	local key = table.concat(progress)
	found.live = found.live or {}
	local kept = found.live[key]
	if kept then return kept end
	kept = found
	local rows = math.floor(BLOB.sample * 2 / 3 + 0.5)
	local cell = {}
	for k = 1, found.n do cell[math.floor(found.y[k] * rows) * BLOB.sample + math.floor(found.x[k] * BLOB.sample)] = k end
	local piece, pieces = {}, 0
	for k = 1, found.n do
		if not piece[k] then
			pieces = pieces + 1
			piece[k] = pieces
			local stack = { k }
			while #stack > 0 do
				local at = table.remove(stack)
				local i, j = math.floor(found.x[at] * BLOB.sample), math.floor(found.y[at] * rows)
				for dj = -1, 1 do
					for di = -1, 1 do
						local other = i + di >= 0 and i + di < BLOB.sample and cell[(j + dj) * BLOB.sample + i + di]
						if other and not piece[other] then
							piece[other] = pieces
							stack[#stack + 1] = other
						end
					end
				end
			end
		end
	end
	if pieces > 1 then
		local lit, any = {}, false
		local lists, _, whats = R.Ground(id)
		for index, places in ipairs(lists) do
			local what = whats[index]
			if not (what and (what.how == "sells" or what.how == "auction" or what.pinned)) then
				for _, place in ipairs(places) do
					local points = not place.dungeon and place.map == map and place.points or {}
					for p = 1, #points, 2 do
						local i, j = math.floor(points[p] / UNITS * BLOB.sample), math.floor(points[p + 1] / UNITS * rows)
						for dj = -BLOB.near, BLOB.near do
							for di = -BLOB.near, BLOB.near do
								local k = i + di >= 0 and i + di < BLOB.sample and cell[(j + dj) * BLOB.sample + i + di]
								if k then lit[piece[k]], any = true, true end
							end
						end
					end
				end
			end
		end
		local all = true
		for p = 1, pieces do
			if not lit[p] then all = false end
		end
		if any and not all then
			kept = { n = 0, x = {}, y = {} }
			for k = 1, found.n do
				if lit[piece[k]] then
					kept.n = kept.n + 1
					kept.x[kept.n], kept.y[kept.n] = found.x[k], found.y[k]
				end
			end
		end
	end
	found.live[key] = kept
	return kept
end

-- For the route: the game's area for a quest in the format of the data's spawns, { { map, points } }, or nil if it
-- hasn't been read. .radius is how many yards each point covers. An area with more than KNOWN_MOST points is thinned.
local KNOWN_MOST = 2000
function Ground.Known(id, map)
	local found = sampled[map] and sampled[map][id]
	if not (found and found.n and found.n > 0) then return nil end
	found = Live(id, map, found)
	if not found.places then
		local frame = Frame(map)
		if not frame then return nil end
		local rows = math.floor(BLOB.sample * 2 / 3 + 0.5)
		local every = math.ceil(math.sqrt(found.n / KNOWN_MOST))
		local points = {}
		for i = 1, found.n do
			if math.floor(found.x[i] * BLOB.sample) % every == 0 and math.floor(found.y[i] * rows) % every == 0 then
				points[#points + 1] = math.floor(found.x[i] * UNITS + 0.5)
				points[#points + 1] = math.floor(found.y[i] * UNITS + 0.5)
			end
		end
		found.places = { { map = map, points = points }, radius = frame.yards / BLOB.sample * BLOB.reach * every }
	end
	return found.places
end

-- Sets. Prepare returns everything to draw for one stop on one map. The fields made.Make adds to what Gather fills:
--   .areas[kind]   the points of the game's areas
--   .blobs         quests whose area is used. blobs[id] is false if its points are, or the kind if the game's frame
--                  has to draw it.
--   .names         what's there
--   .sig           a text that's the same for two sets with the same grounds
--
-- Sets are cached. One is found again by comparing everything it was made from (its "items": the map, the lists, their
-- whats, areas), so a rebuilt route with the same stop costs nothing. made.sets has { n, set, frames, the n items }.
-- Ground.Forget drops those that weren't used since the last time.
local made = { sets = {}, used = {}, MOST = 48 }
made.states, made.items, made.SEP = {}, {}, {}   -- SEP goes between two lists' items
-- For each list, whether the game's area is used (.has) and what Ground.Sampled returned (.found, .asking). Only for
-- enemies the data has no spawns of. Not for a pinned objective, which has exact places, or one that needs an item you
-- don't have yet (what.needs), because the area shows where to use it, not where to get it.
function made.Blobs(lists, whats, map)
	local states = made.states
	for i, places in ipairs(lists) do
		local what = whats[i] or FOUND
		local id = what.quest
		local spawned = false
		for _, place in ipairs(places) do
			if not place.dungeon and place.points and #place.points >= 2 then spawned = true end
		end
		local has = id and ENEMY[what.how] and not what.pinned and not what.needs and not spawned and HasBlob(id)
		local state = states[i] or {}
		states[i] = state
		state.has, state.found, state.asking = has or false, false, false
		if has then
			local found, asking = Ground.Sampled(id, map)
			state.found, state.asking = found or false, asking or false
		end
	end
	return states
end
-- Fills made.items and returns how many there are.
function made.Items(lists, names, whats, states, map, live, own)
	local items = made.items
	items[1], items[2], items[3], items[4] = map, live and true or false, own and true or false, #lists
	local n = 4
	for i, places in ipairs(lists) do
		n = n + 1
		items[n] = places
		for k, v in pairs(whats[i] or FOUND) do
			items[n + 1], items[n + 2] = k, v
			n = n + 2
		end
		local state = states[i]
		if state.has then
			items[n + 1], items[n + 2] = state.found, state.asking
			n = n + 2
			local id = (whats[i] or FOUND).quest
			for _, goal in ipairs(L.Has(id) and L.Goals(id) or OF.NONE) do
				items[n + 1], items[n + 2] = goal.finished and true or false, goal.text or false
				n = n + 2
			end
			n = n + 1
			items[n] = L.entries[id] and L.entries[id].title or ""
		end
		n = n + 1
		items[n] = made.SEP
	end
	for _, name in ipairs(names) do
		n = n + 1
		items[n] = name
	end
	return n
end
-- Returns the cached entry with the items now in made.items, or nil. slot.frames is only set if a map couldn't be
-- placed while making it. It's good until another map has been placed, since that one may work now too.
function made.Find(n)
	local items = made.items
	for _, slot in ipairs(made.sets) do
		if slot.n == n and (not slot.frames or slot.frames == (frames.n or 0)) then
			local same = true
			for i = 1, n do
				if slot[i] ~= items[i] then
					same = false
					break
				end
			end
			if same then return slot end
		end
	end
end

-- live: see Ground.Of. own: for the minimap, which can't show the game's frame.
local function Prepare(stop, live, map, own)
	if not stop then return made.Make(nil, map, own) end
	local lists, names, whats = Ground.Of(stop, live)
	local states = made.Blobs(lists, whats, map)
	local n = made.Items(lists, names, whats, states, map, live, own)
	local slot = made.Find(n)
	if not slot then
		-- A copy, because Ground.Of reuses its table.
		local own_ = {}
		for i, name in ipairs(names) do own_[i] = name end
		local missed = frames.missed
		local set = made.Make(stop, map, own, lists, own_, whats, states)
		local sets = made.sets
		if #sets >= made.MOST then
			wipe(sets)
			wipe(made.used)
		end
		local items = made.items
		slot = { n = n, set = set, frames = frames.missed ~= missed and (frames.n or 0) or nil }
		for i = 1, n do slot[i] = items[i] end
		sets[#sets + 1] = slot
	end
	made.used[slot] = true
	return slot.set
end

function made.Make(stop, map, own, lists, names, whats, states)
	local set = { own = 0, names = {}, groups = {}, areas = {}, rows = {}, rowsBy = {}, blobs = {},
		spots = { n = 0, x = {}, y = {}, kind = {}, north = {}, west = {}, row = {}, what = {}, under = {} },
		dots = { n = 0, x = {}, y = {}, north = {}, west = {}, kind = {}, shade = {}, what = {}, under = {} } }
	if stop then
		set.names = names
		local kept, keptWhats = {}, {}
		local inArea = {}            -- areas already added, by quest and kind
		for i, places in ipairs(lists) do
			local what = whats[i] or FOUND
			local id = what.quest
			local has, found, asking = states[i].has, states[i].found, states[i].asking
			if has and (found or asking or not own) then
				local kind = HOW[what.how] or ns.QuestKind(id) or "go"
				if not asking and set.blobs[id] == nil then
					set.blobs[#set.blobs + 1] = id
					set.blobs[id] = not found and kind
				end
				if found and not inArea[id .. kind] then
					inArea[id .. kind] = true
					found = Live(id, map, found)
					local area = set.areas[kind]
					if not area then
						area = { n = 0, x = {}, y = {} }
						set.areas[kind] = area
					end
					for k = 1, found.n do
						area.n = area.n + 1
						area.x[area.n], area.y[area.n] = found.x[k], found.y[k]
					end
				end
			else
				kept[#kept + 1] = places
				keptWhats[#kept] = what
			end
		end
		set.own = Gather(set, kept, keptWhats, map, SHAPE.most)
	end
	local sig = {}
	for _, kind in ipairs(ORDER) do
		local group = set.groups[kind]
		if group then
			local sx, sy = 0, 0
			for i = 1, group.n do sx, sy = sx + group.x[i], sy + group.y[i] end
			group.sig = ("%s%d:%.5f:%.5f"):format(kind, group.n, sx, sy)
			sig[#sig + 1] = group.sig
			local under = group.under
			if under then
				sx, sy = 0, 0
				for i = 1, under.n do sx, sy = sx + under.x[i], sy + under.y[i] end
				under.sig = ("under %s%d:%.5f:%.5f"):format(kind, under.n, sx, sy)
				sig[#sig + 1] = under.sig
			end
		end
		local area = set.areas[kind]
		if area then
			local sx, sy = 0, 0
			for i = 1, area.n do sx, sy = sx + area.x[i], sy + area.y[i] end
			area.sig = ("area %s%d:%.5f:%.5f"):format(kind, area.n, sx, sy)
			sig[#sig + 1] = area.sig
		end
	end
	-- Gather made no rows for a quest that only has an area. Name its open objectives instead.
	for _, id in ipairs(set.blobs) do
		local kind = set.blobs[id] or (set.areas and ns.QuestKind(id)) or "go"
		if not set.rowsBy[id .. ":area"] then
			local named = false
			for _, row in ipairs(set.rows) do
				if row.quest == id then named = true end
			end
			if not named then
				local names = {}
				for _, goal in ipairs(L.Has(id) and L.Goals(id) or OF.NONE) do
					local text = goal.text and goal.text:match("^(.-):%s*%d") or goal.text
					if text and text ~= "" and not goal.finished then names[#names + 1] = text end
				end
				if #names == 0 then names[1] = L.entries[id] and L.entries[id].title or D.Name("quests", id) or "" end
				local row = { kind = kind, how = kind, names = names, quest = id }
				set.rowsBy[id .. ":area"] = row
				set.rows[#set.rows + 1] = row
			end
		end
	end
	set.sig = table.concat(sig, "|")
	for _, row in ipairs(set.rows) do
		local names = row.names
		local text = table.concat(names, ", ", 1, math.min(DRAW.names, #names))
		if #names > DRAW.names then text = ("%s +%d"):format(text, #names - DRAW.names) end
		row.text, row.word = text, WORD[row.how] or KIND[row.kind].word
	end
	return set
end

-- Shapes returns a set's outlines on a map `width` by `height`: by kind, a list of closed lines, and in .fills the
-- lists they came from (Ground.Loops' results, which Fill needs). radius: how far a ground goes from its spawns. The
-- second result is false if some are still being traced by a job. Then those are missing and nothing is cached.
local shaped, shapes = {}, 0    -- the cache, and how many are in it
local shapeXs, shapeYs = {}, {}
local function AddShape(made, kind, loops, under)
	if not loops then return false end
	if under then
		loops.under = true
		for _, loop in ipairs(loops) do loop.under = true end
	end
	local into = made[kind]
	if not into then
		into = {}
		made[kind] = into
	end
	for _, loop in ipairs(loops) do into[#into + 1] = loop end
	local fills = made.fills[kind]
	if not fills then
		fills = {}
		made.fills[kind] = fills
	end
	fills[#fills + 1] = loops
	return true
end
local function Shapes(set, width, height, radius, wait)
	local key = set.shapeKey
	if not (key and set.shapeWidth == width and set.shapeHeight == height and set.shapeRadius == radius) then
		key = ("%s|%s|%s|%s"):format(set.sig, width, height, radius)
		set.shapeKey, set.shapeWidth, set.shapeHeight, set.shapeRadius = key, width, height, radius
	end
	local made = shaped[key]
	if not made then
		made = { fills = {} }
		local whole = true
		local xs, ys = shapeXs, shapeYs
		for kind, top in pairs(set.groups) do
			if top.n > 0 then
				for i = 1, top.n do xs[i], ys[i] = top.x[i] * width, top.y[i] * height end
				if not AddShape(made, kind, Traced(("%s|%s|%s|%s"):format(top.sig or kind, width, height, radius), xs, ys, top.n, radius, wait), false) then
					whole = false
				end
			end
			local sub = top.under
			if sub and sub.n > 0 then
				for i = 1, sub.n do xs[i], ys[i] = sub.x[i] * width, sub.y[i] * height end
				if not AddShape(made, kind, Traced(("%s|%s|%s|%s"):format(sub.sig or kind, width, height, radius), xs, ys, sub.n, radius, wait), true) then
					whole = false
				end
			end
		end
		for kind, area in pairs(set.areas) do
			for i = 1, area.n do xs[i], ys[i] = area.x[i] * width, area.y[i] * height end
			if not AddShape(made, kind, Traced(("%s|%s|%s"):format(area.sig or kind, width, height), xs, ys, area.n, width / BLOB.sample * BLOB.reach, wait), false) then
				whole = false
			end
		end
		if not whole then return made, false end
		if shapes >= 24 then
			wipe(shaped)
			shapes = 0
		end
		shaped[key] = made
		shapes = shapes + 1
	end
	return made, true
end

-- Pointers

-- A sheet is the frame for one map's ground. Its pointers are sheet[1] to sheet[sheet.used], and those after that are
-- spare. SetupMap and SetupMini add the pools of lines (.fill, .edge, .glow, .gleam) and .dots. The minimap's also has
-- .mask, which everything on it needs, because clipping alone would leave it square.
local function Sheet(parent, frameLevel)
	local sheet = CreateFrame("Frame", nil, parent)
	sheet:SetAllPoints()
	sheet:SetFrameLevel(frameLevel)
	sheet.used, sheet.kind = 0, 1
	return sheet
end

-- Returns the sheet's next pointer: .point is its icon, .base the glow behind it.
local function Light(sheet)
	sheet.used = sheet.used + 1
	local light = sheet[sheet.used]
	if not light then
		light = { point = sheet:CreateTexture(nil, "ARTWORK"), base = sheet:CreateTexture(nil, "ARTWORK", nil, -1) }
		light.point:SetSnapToPixelGrid(false)
		light.point:SetTexelSnappingBias(0)
		light.base:SetSnapToPixelGrid(false)
		light.base:SetTexelSnappingBias(0)
		if sheet.mask then
			light.point:AddMaskTexture(sheet.mask)
			light.base:AddMaskTexture(sheet.mask)
		end
		light.base:Hide()
		sheet[sheet.used] = light
	end
	light.on = true
	return light
end

-- Hides the spare pointers.
local function Douse(sheet)
	for i = sheet.used + 1, #sheet do
		local light = sheet[i]
		if light.on ~= false then
			light.point:Hide()
			light.base:Hide()
			light.on, light.shown = false, nil
		end
	end
end

-- A kind's icon and glow. Only the glow is tinted.
local pointers = {}
function Ground.Pointer(kind)
	local key = kind or "go"
	local look = pointers[key]
	if not look then
		local art = Art.File(key) or Art.File("go")
		local glow = Art.Glow(key) or Art.Glow("go")
		look = { art = art, glow = glow }
		pointers[key] = look
	end
	return look
end
for _, kind in ipairs(ORDER) do Ground.Pointer(kind) end

-- Shows a pointer (from Light) centered at x, y from `anchor` of `parent`. shade: the glow's color, nil for the kind's.
local function Spot(light, parent, anchor, x, y, kind, size, alpha, shade)
	local point, base = light.point, light.base
	local look = Ground.Pointer(kind)
	if light.look ~= look then
		light.look = look
		UI.Mipped(point, look.art)
		point:SetTexCoord(0, 1, 0, 1)
		if look.glow then
			UI.Mipped(base, look.glow)
			base:SetTexCoord(0, 1, 0, 1)
		end
		light.shown = nil
	end
	-- A turning minimap places these every frame, so set only what changed.
	local color = shade or (KIND[kind] or KIND.go).color
	if light.color ~= color or light.alpha ~= alpha then
		light.color, light.alpha = color, alpha
		point:SetVertexColor(1, 1, 1, alpha)
		base:SetVertexColor(color[1], color[2], color[3], alpha)
	end
	if light.size ~= size then
		light.size = size
		point:SetSize(size, size)
		local halo = size / Art.glow
		base:SetSize(halo, halo)
	end
	if light.x ~= x or light.y ~= y or light.parent ~= parent or light.anchor ~= anchor then
		light.x, light.y, light.parent, light.anchor = x, y, parent, anchor
		point:SetPoint("CENTER", parent, anchor, x, y)
		base:SetPoint("CENTER", parent, anchor, x, y)
	end
	if not light.shown then
		light.shown = true
		point:Show()
		base:SetShown(look.glow ~= nil)
	end
end

-- Shows the next of a sheet's dots: a light face in a dark rim, because the ground under it has the same hue. shade: as
-- for Spot. Without parent, anchor and size it's on the minimap.
local function Dot(dots, x, y, kind, alpha, parent, anchor, size, shade)
	size = size or DRAW.miniDot
	dots.used = dots.used + 1
	local dot = dots[dots.used]
	if not dot then
		dot = { rim = dots.sheet:CreateTexture(nil, "ARTWORK", nil, -2), face = dots.sheet:CreateTexture(nil, "ARTWORK", nil, -1) }
		UI.Mipped(dot.rim, DOT_ART)
		UI.Mipped(dot.face, DOT_ART)
		if dots.sheet.mask then
			dot.rim:AddMaskTexture(dots.sheet.mask)
			dot.face:AddMaskTexture(dots.sheet.mask)
		end
		dots[dots.used] = dot
	end
	shade = shade or nil
	if dot.kind ~= kind or dot.shade ~= shade then
		dot.kind, dot.shade = kind, shade
		local cell = SPAWN_CELL[kind] or SPAWN_CELL.go
		dot.rim:SetTexCoord(cell / 8, (cell + 1) / 8, 0, 0.5)
		dot.face:SetTexCoord(cell / 8, (cell + 1) / 8, 0.5, 1)
		local r, g, b = unpack(shade or KIND[kind].color)
		dot.face:SetVertexColor(r + (1 - r) * DRAW.dotLight, g + (1 - g) * DRAW.dotLight, b + (1 - b) * DRAW.dotLight)
		dot.rim:SetVertexColor(r * DRAW.dotDeep, g * DRAW.dotDeep, b * DRAW.dotDeep)
	end
	if dot.alpha ~= alpha then
		dot.alpha = alpha
		dot.face:SetAlpha(alpha)
		dot.rim:SetAlpha(alpha)
	end
	if dot.size ~= size then
		dot.size = size
		dot.rim:SetSize(size, size)
		dot.face:SetSize(size, size)
	end
	parent, anchor = parent or Minimap, anchor or "CENTER"
	if dot.x ~= x or dot.y ~= y or dot.parent ~= parent or dot.anchor ~= anchor then
		dot.x, dot.y, dot.parent, dot.anchor = x, y, parent, anchor
		dot.rim:SetPoint("CENTER", parent, anchor, x, y)
		dot.face:SetPoint("CENTER", parent, anchor, x, y)
	end
	if not dot.on then
		dot.rim:Show()
		dot.face:Show()
		dot.on = true
	end
end

local function DouseDots(dots)
	for i = dots.used + 1, #dots do
		local dot = dots[i]
		if dot.on then
			dot.rim:Hide()
			dot.face:Hide()
			dot.on = false
		end
	end
end

local PIN_REACH = 0.40    -- how near its middle the mouse is on a pointer, as a share of its size

-- The pointers or dots a map shows, to find the one under the mouse. x and y are in the units the mouse is given in:
-- the layer's on the world map, shares of the range on the minimap. size: how wide each is, in the same units. at: its
-- number in the list Put took it from.
local function Shown()
	return { n = 0, at = {}, x = {}, y = {}, kind = {}, row = {}, what = {}, shade = {}, north = {}, west = {}, size = 0 }
end

-- Adds spawn i of `from`, which is drawn at x, y. from: a set's spots or dots, or the minimap's choice of them.
local function Put(shown, x, y, from, i)
	local n = shown.n + 1
	shown.n, shown.at[n] = n, i
	local row = from.row and from.row[i] or false
	shown.x[n], shown.y[n], shown.kind[n], shown.row[n] = x, y, from.kind[i], row
	shown.what[n] = from.what and from.what[i] or false
	shown.shade[n] = (from.shade and from.shade[i]) or (row and row.shade) or false
	shown.north[n], shown.west[n] = from.north[i], from.west[i]
end

-- Returns the rows of the pointers of `kind` at a point, the nearest one's first, or nil. The next call for the same
-- kind reuses the table.
local pointedRows = {}
local function Pointed(shown, kind, x, y)
	local reach = (shown.size * PIN_REACH) ^ 2
	local rows, nearest
	for i = 1, shown.n do
		local row = shown.row[i]
		if row and shown.kind[i] == kind then
			local far = (x - shown.x[i]) ^ 2 + (y - shown.y[i]) ^ 2
			if far <= reach then
				if not rows then
					rows = pointedRows[kind]
					if rows then wipe(rows) else rows = {}; pointedRows[kind] = rows end
				end
				local known
				for k = 1, #rows do
					if rows[k] == row then known = k end
				end
				if not known then
					table.insert(rows, (nearest and far < nearest) and 1 or #rows + 1, row)
				elseif far < nearest then
					table.insert(rows, 1, table.remove(rows, known))
				end
				nearest = math.min(nearest or far, far)
			end
		end
	end
	return rows
end

local DOT_REACH = 0.35    -- the same for a dot. Small enough that the ground between dots keeps its hover.
-- What `what.id` is, by its `how`: "n" a creature or person, "o" an object.
local THING = { kill = "n", drops = "n", gives = "n", sells = "n", auction = "n", use = "o", holds = "o" }

-- SpawnIn returns the nearest pointer or dot at a point as { thing, of, kind, shade, north, west, continent, whats },
-- or nil. thing: from D.Thing. of: "n" or "o", as in THING. whats: one for each objective it's for, in quest order.
-- A place that isn't anyone's, like one to go to, doesn't count.
local spawnSeen = {}
local function SortWhats(a, b)
	if (a.quest or 0) ~= (b.quest or 0) then return (a.quest or 0) < (b.quest or 0) end
	return (a.objective or 0) < (b.objective or 0)
end
local function CheckShown(shown, share, x, y, best, from, far)
	local reach = (shown.size * share) ^ 2
	for i = 1, shown.n do
		local what = shown.what[i]
		if what and what.id and THING[what.how] then
			local d = (x - shown.x[i]) ^ 2 + (y - shown.y[i]) ^ 2
			if d <= reach and (not far or d < far) then best, from, far = i, shown, d end
		end
	end
	return best, from, far
end
local function CollectWhats(shown, whatId, of, whats)
	for i = 1, shown.n do
		local each = shown.what[i]
		if each and not spawnSeen[each] and each.id == whatId and THING[each.how] == of then
			spawnSeen[each] = true
			whats[#whats + 1] = each
		end
	end
end
local function SpawnIn(spots, dots, x, y, continent)
	local best, from, far = CheckShown(spots, PIN_REACH, x, y)
	best, from, far = CheckShown(dots, DOT_REACH, x, y, best, from, far)
	if not best then return nil end
	local what = from.what[best]
	local of = THING[what.how]
	local thing = D.Thing(of, what.id)
	if not thing then return nil end
	local whats = {}
	wipe(spawnSeen)
	CollectWhats(spots, what.id, of, whats)
	CollectWhats(dots, what.id, of, whats)
	table.sort(whats, SortWhats)
	return { thing = thing, of = of, kind = from.kind[best], shade = from.shade[best] or nil, north = from.north[best],
		west = from.west[best], continent = continent, whats = whats }
end

-- Lines

-- A pool of lines on one frame, each with the texture `art`. .used: in use. .shown: visible, which can be more until
-- Finish hides the rest.
--   clip   for the minimap. The game doesn't clip a Line to its frame, so these are textures shaped like lines.
--   mask   cuts them to the minimap's shape
local function Lines(owner, layer, sub, art, clip, mask)
	return { used = 0, shown = 0, owner = owner, layer = layer, sub = sub, art = art, clip = clip, mask = mask }
end

-- Draws the pool's next line from a to b, measured from `point` of `anchor`. down: y points down. color: compared as a
-- table, so pass the same one for the same color. Only what changed is set, because a turning minimap draws its lines
-- every frame.
local function Stroke(pool, anchor, point, down, ax, ay, bx, by, thick, color, alpha)
	local used = pool.used + 1
	pool.used = used
	local line = pool[used]
	if not line then
		line = pool.clip and pool.owner:CreateTexture(nil, pool.layer, nil, pool.sub) or pool.owner:CreateLine(nil, pool.layer, nil, pool.sub)
		-- Snapped to pixels, it would jitter as the minimap's plate slides.
		line:SetSnapToPixelGrid(false)
		line:SetTexelSnappingBias(0)
		line:SetTexture(pool.art)
		if pool.art == DASH then line:SetTexCoord(STRIPE[1], STRIPE[2], 0, 1) end
		if pool.art == SOLID then line:SetBlendMode("BLEND") end
		if pool.mask then line:AddMaskTexture(pool.mask) end
		pool[used] = line
	end
	local sign = down and -1 or 1
	ay, by = ay * sign, by * sign
	if line.ax ~= ax or line.ay ~= ay or line.bx ~= bx or line.by ~= by or line.anchor ~= anchor or line.wide ~= thick then
		line.ax, line.ay, line.bx, line.by, line.anchor, line.wide = ax, ay, bx, by, anchor, thick
		if pool.clip then
			-- The texture's rect is the box around the line, with its corners moved in to the line's. The game clips by
			-- the rect, so no corner may be outside it.
			local dx, dy = bx - ax, by - ay
			local length = math.sqrt(dx * dx + dy * dy)
			local nx, ny = 0, 1
			if length > 0 then nx, ny = -dy / length, dx / length end
			local h = thick / 2
			local lx, ly, rx, ry = ax + nx * h, ay + ny * h, ax - nx * h, ay - ny * h
			local ex, ey, fx, fy = bx + nx * h, by + ny * h, bx - nx * h, by - ny * h
			local left, right = math.min(lx, rx, ex, fx), math.max(lx, rx, ex, fx)
			local bottom, top = math.min(ly, ry, ey, fy), math.max(ly, ry, ey, fy)
			if right - left < 1 then left, right = (left + right) / 2 - 0.5, (left + right) / 2 + 0.5 end
			if top - bottom < 1 then bottom, top = (bottom + top) / 2 - 0.5, (bottom + top) / 2 + 0.5 end
			line:SetSize(right - left, top - bottom)
			line:SetPoint("CENTER", anchor, point, (left + right) / 2, (bottom + top) / 2)
			-- square: the line is upright or level, so its corners need no offsets. True for every row of the fill on a
			-- minimap that doesn't turn.
			local ulx, uly, llx, lly = lx - left, ly - top, rx - left, ry - bottom
			local urx, ury, lrx, lry = ex - right, ey - top, fx - right, fy - bottom
			local square = math.abs(ulx) + math.abs(uly) + math.abs(llx) + math.abs(lly) + math.abs(urx) + math.abs(ury)
				+ math.abs(lrx) + math.abs(lry) < 0.01
			if not (square and line.square) then
				line:SetVertexOffset(UPPER_LEFT_VERTEX, ulx, uly)
				line:SetVertexOffset(LOWER_LEFT_VERTEX, llx, lly)
				line:SetVertexOffset(UPPER_RIGHT_VERTEX, urx, ury)
				line:SetVertexOffset(LOWER_RIGHT_VERTEX, lrx, lry)
			end
			line.square = square
		else
			line:SetStartPoint(point, anchor, ax, ay)
			line:SetEndPoint(point, anchor, bx, by)
		end
	end
	if not pool.clip and line.thick ~= thick then
		line.thick = thick
		line:SetThickness(thick)
	end
	if line.tint ~= color or line.tintAlpha ~= alpha then
		line.tint, line.tintAlpha = color, alpha
		line:SetVertexColor(color[1], color[2], color[3], alpha)
		line.gleamed = nil   -- this replaced the alpha Gleam had set
	end
	if used > pool.shown then
		pool.shown = used
		line:Show()
	end
	return line
end

local function HideRest(pool)
	for i = pool.used + 1, pool.shown do pool[i]:Hide() end
	pool.shown = pool.used
end

local function Begin(...)
	for i = 1, select("#", ...) do
		local pool = select(i, ...)
		if pool then pool.used = 0 end
	end
end

local function Finish(...)
	for i = 1, select("#", ...) do
		local pool = select(i, ...)
		if pool then HideRest(pool) end
	end
end

-- Draws a dashed line from a to b. on, off: the length of a dash and of a gap. phase: where in the pattern it starts.
-- Returns the phase at b, for the next piece, so the dashes continue around corners. It counts the dashes first: adding
-- up lengths until b is reached could loop forever when rounding leaves a step of 0.
local function Dashes(pool, anchor, point, down, ax, ay, bx, by, thick, color, on, off, phase)
	local length = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
	local period = on + off
	if not (length > 0 and on > 0 and period > 0) then return phase end
	local dx, dy = (bx - ax) / length, (by - ay) / length
	local start = -(phase % period)
	for k = 0, math.ceil((length - start) / period) do
		local a = start + k * period
		local b = math.min(a + on, length)
		if a < 0 then a = 0 end
		if b > a then Stroke(pool, anchor, point, down, ax + dx * a, ay + dy * a, ax + dx * b, ay + dy * b, thick, color, 1) end
	end
	return (phase + length) % period
end
Ground.Dashes = Dashes

-- True if you're underground, and that isn't just a guess.
local function Below()
	local look, how = Shy.Way.Level()
	return look == UNDER and how ~= "guess"
end
Ground.Below = Below

-- True if something on the surface shouldn't be drawn. bury: you're underground, and the set has spawns there. Then
-- only those show.
local function Buried(under, bury)
	return bury and not under
end

-- Returns the color to draw with. under: it's underground. shade: the objective's color, or nil. below: from Below().
local function Ink(kind, under, shade, below)
	if under and not below then return DRAW.underGrey end
	return shade or KIND[kind].color
end

-- Returns the factor that makes an outline's dashes long enough to need no more than DRAW.dashMost of them. by: the
-- scale of its points. period: the length of a dash and a gap.
local function DashStretch(xs, ys, n, by, period)
	local around = 0
	for i = 1, n do
		local k = i % n + 1
		around = around + math.sqrt((xs[k] - xs[i]) ^ 2 + (ys[k] - ys[i]) ^ 2)
	end
	return math.max(1, around * by / (period * DRAW.dashMost))
end

-- Draws one outline on the world map: its glow, edge and with `gleam` the lines Gleam lights. unit: one screen pixel.
-- Each gleam line has .run, how far along the outline its middle is, and .total, the outline's length.
local WHITE = { 1, 1, 1 }
local function Region(sheet, anchor, point, down, loop, color, edge, glow, unit, gleam)
	local n = loop.n
	local run, phase = 0, 0
	local under = loop.under
	local on, off
	if under then
		local stretch = 1
		local around = 0
		for i = 1, n do
			local k = i % n + 1
			around = around + math.sqrt((loop[k * 2 - 1] - loop[i * 2 - 1]) ^ 2 + (loop[k * 2] - loop[i * 2]) ^ 2)
		end
		stretch = math.max(1, around / ((DRAW.dash + DRAW.dashGap) * unit * DRAW.dashMost))
		on, off = DRAW.dash * unit * stretch, DRAW.dashGap * unit * stretch
	end
	for i = 1, n do
		local k = i % n + 1
		local ax, ay, bx, by = loop[i * 2 - 1], loop[i * 2], loop[k * 2 - 1], loop[k * 2]
		Stroke(sheet.glow, anchor, point, down, ax, ay, bx, by, glow * unit, color, under and DRAW.underGlow or 1)
		if under then
			phase = Dashes(sheet.edge, anchor, point, down, ax, ay, bx, by, edge * unit, color, on, off, phase)
		else
			Stroke(sheet.edge, anchor, point, down, ax, ay, bx, by, edge * unit, color, 1)
		end
		if gleam then
			local line = Stroke(sheet.gleam, anchor, point, down, ax, ay, bx, by, DRAW.gleamWide * unit, WHITE, 0)
			line:SetAlpha(0)
			line.gleamed = 0
			line.run, line.total = run + math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / 2, false
			run = run + math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
		end
	end
	if gleam then
		for i = sheet.gleam.used - n + 1, sheet.gleam.used do sheet.gleam[i].total = run end
	end
end

-- Fills a ground with rows of lines, `pitch` high.
local function Fill(sheet, anchor, point, down, loops, color, pitch)
	if not loops.bands then return end
	pitch = math.max(pitch, (loops.bottom - loops.top) / DRAW.fillMost)
	for row = math.floor(loops.top / pitch), math.floor(loops.bottom / pitch) do
		local y = (row + 0.5) * pitch
		local n = Cross(loops, y, cuts)
		for i = 1, n - 1, 2 do
			Stroke(sheet.fill, anchor, point, down, cuts[i], y, cuts[i + 1], y, pitch, color, loops.under and DRAW.underFill or 1)
		end
		if row % 8 == 0 then Breathe() end
	end
end

-- Moves the light along a clicked ground's outline, by setting each gleam line's alpha. Runs every frame. Alpha is
-- rounded to steps the screen can show, so most lines don't need setting.
local function Gleam(sheet, now, unit)
	local pool = sheet.gleam
	if not pool then return end
	local half = DRAW.gleamLength * unit / 2
	for i = 1, pool.used do
		local line = pool[i]
		local total = line.total
		if total and total > 0 then
			local at = (now * DRAW.gleamSpeed * unit) % total
			local along = (line.run - at + total / 2) % total - total / 2
			local strength = math.max(0, 1 - math.abs(along) / half)
			local alpha = math.floor(strength * strength * 0.9 * 255 + 0.5) / 255
			if line.gleamed ~= alpha then
				line.gleamed = alpha
				line:SetAlpha(alpha)
			end
		end
	end
end

-- World map

local mapLayer
local mapSheet
local prepared = {}          -- sets by request (stop, live and map), until Ground.Forget
local drawn = {}             -- what the map shows now, and everything it was drawn for (LayMap)
local mapShown = Shown()     -- its pointers. From the layer's top left, y down.
local mapDots = Shown()
local blobs = {}             -- QuestPOIFrames, for areas whose shape couldn't be read

-- Returns a row's height for the fill, in the layer's units. It changes in steps, so most zooms don't redraw the fill.
local function Grain(canvas)
	return SHAPE.step ^ math.floor(math.log(DRAW.fillRow / canvas) / math.log(SHAPE.step))
end

-- Draws all grounds. made: from Shapes. unit: one screen pixel, in the layer's units. grain: a row's height.
local function Regions(made, unit, kept, grain, shade, below, bury)
	Begin(mapSheet.fill, mapSheet.edge, mapSheet.glow, mapSheet.gleam)
	for _, kind in ipairs(ORDER) do
		for _, loops in ipairs(made.fills[kind] or OF.NONE) do
			if not Buried(loops.under, bury) then
				Fill(mapSheet, mapLayer, "TOPLEFT", true, loops, Ink(kind, loops.under, shade, below), grain)
			end
		end
		for _, loop in ipairs(made[kind] or OF.NONE) do
			if not Buried(loop.under, bury) then
				Region(mapSheet, mapLayer, "TOPLEFT", true, loop, Ink(kind, loop.under, shade, below), DRAW.edge, DRAW.glow, unit, kept)
				Breathe()
			end
		end
	end
	Finish(mapSheet.fill, mapSheet.edge, mapSheet.glow, mapSheet.gleam)
end

-- Rescale keeps the outlines as wide on screen after a zoom. The fill's rows zoom with the map.
local function RescalePool(pool, thick)
	for i = 1, pool.used do
		pool[i].thick = thick
		pool[i]:SetThickness(thick)
	end
end
local function Rescale(unit)
	RescalePool(mapSheet.edge, DRAW.edge * unit)
	RescalePool(mapSheet.glow, DRAW.glow * unit)
	RescalePool(mapSheet.gleam, DRAW.gleamWide * unit)
end

-- Shows the game's frame for each area whose shape couldn't be read, and hides the rest.
local function Blobs(set, map)
	local used = 0
	for _, id in ipairs(set.blobs) do
		if not set.blobs[id] then
			-- Regions draws it.
		else
		used = used + 1
		local frame = blobs[used]
		if not frame then
			local ok, made = pcall(CreateFrame, "QuestPOIFrame", nil, mapLayer)
			if not ok or not made then break end
			frame = made
			frame:SetAllPoints(mapLayer)
			frame:SetFrameLevel(math.max(1, mapLayer:GetFrameLevel() - 2))
			blobs[used] = frame
		end
		pcall(frame.SetMapID, frame, map)
		pcall(frame.SetFillTexture, frame, BLIZZARD_FILL)
		pcall(frame.SetBorderTexture, frame, BLIZZARD_BORDER_WHITE)
		pcall(frame.SetFillAlpha, frame, BLOB.fill)
		pcall(frame.SetBorderAlpha, frame, BLOB.border)
		pcall(frame.SetBorderScalar, frame, BLOB.scalar)
		pcall(frame.EnableSmoothing, frame, true)
		pcall(frame.SetNumSplinePoints, frame, BLOB.spline)
		pcall(frame.EnableMerging, frame, true)
		pcall(frame.DrawNone, frame)
		pcall(frame.DrawBlob, frame, id, true)
		frame:Show()
		end
	end
	for i = used + 1, #blobs do
		pcall(blobs[i].DrawNone, blobs[i])
		blobs[i]:Hide()
	end
end

-- Returns how far a ground goes from its spawns, in the layer's units: SHAPE.radius yards, or more when zoomed out
-- (SHAPE.floor). It changes in steps, so most zooms don't need new outlines.
local function Reach(map, width, canvas)
	local frame = Frame(map)
	local base = frame and SHAPE.radius / frame.yards * width or width / 250
	local steps = math.max(0, math.ceil(math.log(SHAPE.floor / canvas / base) / math.log(SHAPE.step) - 0.001))
	return base * SHAPE.step ^ steps
end

-- Lights a stop on the world map, or nothing if it's nil. Returns how many of its spawns are on the map, and the names
-- of what's there.
--   live            see Ground.Of
--   width, height   the layer's size
--   canvas          the canvas scale
--   kept            you clicked it, so the gleam runs
--   shade           draw it in this color instead, for one objective of a quest with several
-- Drawing takes turns of laying.TURN ms, one a frame. The first runs right away and is enough for most. The coroutine
-- laying.co runs laying.Body. busy: it hasn't finished. Calling this again with the same arguments lets it go on, and
-- with others starts a new one.
function Ground.Map(stop, live, map, width, height, canvas, kept, shade)
	if not mapLayer then return 0, OF.NONE end
	local a = laying
	local request = a.request
	local alone = stop ~= nil and OF.Alone(stop)
	if not (request and a.stop == stop and a.stopKey == (stop and stop.key) and a.live == live and a.onMap == map
		and a.alone == alone) then
		request = (stop and (stop.key or tostring(stop)) or "-") .. (live and "|live|" or "|all|") .. map .. (alone and "|alone" or "")
		a.request, a.stop, a.stopKey, a.live, a.onMap, a.alone = request, stop, stop and stop.key, live, map, alone
	end
	local set = prepared[request]
	if not set then
		set = Prepare(stop, live, map)
		prepared[request] = set
	end
	kept, shade = kept and true or false, shade or false
	-- Nothing to do if the map already shows this, unless a job has finished an outline that was missing.
	if not a.busy and (drawn.whole or drawn.tracedDone == tracedAt.done) and drawn.set == set and drawn.map == map
		and drawn.width == width and drawn.height == height and drawn.canvas == canvas and drawn.kept == kept
		and drawn.shade == shade and drawn.below == Below() and drawn.stepGen == (ns.MapStepGen and ns.MapStepGen() or 0) then
		return set.own, set.names
	end
	if not (a.busy and a.set == set and a.map == map and a.width == width and a.height == height and a.canvas == canvas
		and a.kept == kept and a.shade == shade) then
		if a.busy or not a.co then a.co = coroutine.create(laying.Body) end
		a.set, a.map, a.width, a.height, a.canvas, a.kept, a.shade = set, map, width, height, canvas, kept, shade
		a.busy = true
		laying.Turn()
	end
	if a.busy then laying.Soon() end
	return set.own, set.names
end
function laying.Step()
	laying.stepping = false
	if laying.Turn() then laying.Soon() end
end
function laying.Soon()
	if laying.stepping then return end
	laying.stepping = true
	C_Timer.After(0, laying.Step)
end
laying.DONE = {}    -- yielded when a drawing is finished. Breathe yields nothing.
function laying.Body(...)
	local set, map, width, height, canvas, kept, shade = ...
	while true do
		Ground.LayMap(set, map, width, height, canvas, kept, shade)
		set, map, width, height, canvas, kept, shade = coroutine.yield(laying.DONE)
	end
end
-- Returns true if there's more to draw.
function laying.Turn()
	local a = laying
	if not a.busy then return false end
	a.on, a.from = true, debugprofilestop()
	local ok, said = coroutine.resume(a.co, a.set, a.map, a.width, a.height, a.canvas, a.kept, a.shade)
	a.on = false
	Shy.Clock("world map: the lit ground laid"):Lap(debugprofilestop() - a.from)
	if not ok then
		a.co, a.busy = nil, false
		geterrorhandler()(said)
	elseif said == laying.DONE then
		-- Once more if a missing outline was finished meanwhile. Nothing else would draw it.
		a.busy = not drawn.whole and drawn.tracedDone ~= tracedAt.done
	end
	return a.busy
end
-- Draws what changed since the last time. It can be abandoned at any Breathe, so a field of `drawn` is cleared before
-- the part it's for is redrawn, and set when that's done.
function Ground.LayMap(set, map, width, height, canvas, kept, shade)
	local radius = Reach(map, width, canvas)
	local done = tracedAt.done    -- read before Shapes, so laying.Turn sees an outline that's finished while this draws
	local made, whole = Shapes(set, width, height, radius, true)
	-- After a zoom, keep the old outlines until a job has traced the new ones.
	if not whole and drawn.shapes and drawn.sig == set.sig and drawn.width == width then made = drawn.shapes end
	local unit = 1 / canvas
	local grain = Grain(canvas)
	local below = Below()
	local bury = below and set.anyUnder == true
	drawn.bury = bury
	if drawn.shapes ~= made or drawn.kept ~= kept or drawn.grain ~= grain or drawn.shade ~= shade or drawn.below ~= below then
		drawn.shade, drawn.below, drawn.shapes = shade, below, false
		Regions(made, unit, kept, grain, shade or nil, below, bury)
		drawn.unit = unit
	elseif drawn.canvas ~= canvas and math.abs(unit / drawn.unit - 1) > DRAW.widthSlack then
		Rescale(unit)
		drawn.unit = unit
	end
	-- Pointers and dots. They're also placed again when the numbered pins move, because those cover pointers.
	local stepGen = ns.MapStepGen and ns.MapStepGen() or 0
	if drawn.set ~= set or drawn.width ~= width or not drawn.dotUnit or math.abs(unit / drawn.dotUnit - 1) > DRAW.widthSlack
		or drawn.dotsBelow ~= below or drawn.stepGen ~= stepGen then
		drawn.dotUnit = nil
		local spots = set.spots
		local covers = ns.MapStepCovers
		mapSheet.used = 0
		mapShown.n, mapShown.size = 0, DRAW.spot * unit
		for i = 1, spots.n do
			if not Buried(spots.under[i], bury) then
				local x, y = spots.x[i] * width, spots.y[i] * height
				local kind = spots.kind[i]
				if kind == "find" or not (covers and covers(map, x, y)) then
					Spot(Light(mapSheet), mapLayer, "TOPLEFT", x, -y, kind, DRAW.spot * unit, 1,
						Ink(kind, spots.under[i], spots.row[i] and spots.row[i].shade, below))
					Put(mapShown, x, y, spots, i)
				end
			end
		end
		Douse(mapSheet)
		-- More dots than DRAW.mapDots are thinned evenly.
		local dots, sheet = set.dots, mapSheet.dots
		sheet.used = 0
		mapDots.n, mapDots.size = 0, DRAW.mapDot * unit
		local every = math.max(1, math.ceil(dots.n / DRAW.mapDots))
		for i = 1, dots.n, every do
			if dots.x[i] and not Buried(dots.under[i], bury) then
				local x, y = dots.x[i] * width, dots.y[i] * height
				Dot(sheet, x, -y, dots.kind[i], 1, mapLayer, "TOPLEFT", DRAW.mapDot * unit, Ink(dots.kind[i], dots.under[i], dots.shade[i] or nil, below))
				Put(mapDots, x, y, dots, i)
				if sheet.used % 16 == 0 then Breathe() end
			end
		end
		DouseDots(sheet)
		drawn.dotUnit, drawn.dotsBelow, drawn.stepGen = unit, below, stepGen
	end
	if drawn.set ~= set then
		Blobs(set, map)
	end
	local frame = Frame(map)
	drawn.continent = frame and frame.continent
	if kept and not drawn.kept and mapSheet.driver then mapSheet.driver:Wake() end
	drawn.set, drawn.sig, drawn.shapes, drawn.whole, drawn.tracedDone = set, set.sig, made, whole, done
	drawn.canvas, drawn.width, drawn.height, drawn.map, drawn.kept, drawn.grain = canvas, width, height, map, kept, grain
end

-- True if a point is inside the outlines. loops: a result of Ground.Loops.
local function Covers(loops, x, y)
	local n = Cross(loops, y, cuts)
	for i = 1, n - 1, 2 do
		if x >= cuts[i] and x <= cuts[i + 1] then return true end
	end
	return false
end

-- What's under the mouse, for Ground.Under and Ground.UnderMini. Kinds returns { { kind, rows }, ... } for every kind
-- at that point, the one drawn on top first, or nil. The next call reuses the tables. .under is true if only something
-- underground is there.
--   on(kind)   true if the point is on that kind's ground, which gives all of the kind's rows. The rows themselves if
--              it's only on its pointers. Otherwise nil.
-- underCtx has the arguments for `on`, so a hover doesn't make a closure.
local underCtx = { hits = {}, pool = {}, rows = {} }
local function Kinds(rows, on)
	local hits, pool, rowPool = underCtx.hits, underCtx.pool, underCtx.rows
	local count = 0
	for at = #ORDER, 1, -1 do
		local kind = ORDER[at]
		local mine = on(kind)
		if mine then
			count = count + 1
			if mine == true then
				mine = rowPool[count]
				if mine then wipe(mine) else mine = {}; rowPool[count] = mine end
				for _, row in ipairs(rows) do
					if row.kind == kind then mine[#mine + 1] = row end
				end
			end
			local slot = pool[count]
			if not slot then
				slot = {}
				pool[count] = slot
			end
			slot.kind, slot.rows = kind, mine
			hits[count] = slot
		end
	end
	if count == 0 then return nil end
	for i = count + 1, #hits do hits[i] = nil end
	hits.under = nil
	return hits
end

local function UnderMapKind(kind)
	local on = false
	local fills = underCtx.made.fills[kind]
	if fills then
		local x, y, bury = underCtx.x, underCtx.y, drawn.bury
		for _, loops in ipairs(fills) do
			if not Buried(loops.under, bury) and Covers(loops, x, y) then
				on = true
				if loops.under then underCtx.under = true else underCtx.top = true end
			end
		end
	end
	if on then return true end
	return Pointed(mapShown, kind, underCtx.x, underCtx.y)
end

-- x, y: from the world map layer's top left, in its units, y down.
function Ground.Under(x, y)
	local made, set = drawn.shapes, drawn.set
	if not (made and set) then return nil end
	underCtx.made, underCtx.x, underCtx.y, underCtx.under, underCtx.top = made, x, y, false, false
	local hits = Kinds(set.rows, UnderMapKind)
	underCtx.made = nil
	if hits then hits.under = underCtx.under and not underCtx.top end
	return hits
end

-- The spawn there (SpawnIn), or nil. x, y: as for Ground.Under.
function Ground.SpawnAt(x, y)
	if not drawn.set then return nil end
	return SpawnIn(mapShown, mapDots, x, y, drawn.continent)
end

-- Call when the route or the quest log changes.
function Ground.Forget()
	wipe(prepared)
	local sets, used, kept = made.sets, made.used, 0
	for i = 1, #sets do
		local slot = sets[i]
		sets[i] = nil
		if used[slot] then
			kept = kept + 1
			sets[kept] = slot
		end
	end
	wipe(used)
end

-- The names of what a stop needs now on `map`, for its hover. The request is the same text Ground.Map makes.
function Ground.Names(stop, map)
	local request = (stop.key or tostring(stop)) .. "|live|" .. map .. (OF.Alone(stop) and "|alone" or "")
	local set = prepared[request]
	if not set then
		set = Prepare(stop, true, map)
		prepared[request] = set
	end
	return set.names
end

-- Hides the world map's ground, when the map closes or shows another zone that isn't drawn yet. SetupMap's driver
-- shows it again.
function Ground.Away()
	if not mapSheet then return end
	mapSheet:Hide()
	mapSheet.tint:Hide()
	mapSheet.wash:Hide()
	mapSheet.coming = 1
	if mapSheet.driver then mapSheet.driver:Wake() end
end

-- layer: the frame for the pins, over the world map's canvas. The fill (tint) and the glow (wash) are in separate
-- frames: the fill's has a low alpha, and the glow's pulses.
function Ground.SetupMap(layer)
	mapLayer = layer
	local level = math.max(2, layer:GetFrameLevel() - 1)
	mapSheet = Sheet(layer, level)
	mapSheet.dots = { used = 0, sheet = mapSheet }
	mapSheet.edge = Lines(mapSheet, "BORDER", 1, EDGE_ART)
	mapSheet.gleam = Lines(mapSheet, "BORDER", 2, DASH)
	local tint = CreateFrame("Frame", nil, layer)
	tint:SetAllPoints()
	tint:SetFrameLevel(math.max(0, level - 2))
	tint:SetAlpha(DRAW.fillAlpha)
	mapSheet.fill = Lines(tint, "BACKGROUND", -1, SOLID)
	local wash = CreateFrame("Frame", nil, layer)
	wash:SetAllPoints()
	wash:SetFrameLevel(level - 1)
	mapSheet.glow = Lines(wash, "BACKGROUND", 0, GLOW_ART)
	local breath = wash:CreateAnimationGroup()
	breath:SetLooping("BOUNCE")
	local fade = breath:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(DRAW.breathLow)
	fade:SetDuration(DRAW.breath)
	fade:SetSmoothing("IN_OUT")
	breath:Play()
	-- Showing hundreds of lines in the frame the map opens would stutter. So the three frames are hidden with the map and
	-- shown again one a frame. mapSheet.coming is the next one.
	local coming = {
		Shy.Clocked("ground: its edges into sight", function() mapSheet:Show() end),
		Shy.Clocked("ground: its fill into sight", function() tint:Show() end),
		Shy.Clocked("ground: its glow into sight", function() wash:Show() end),
	}
	mapSheet.tint, mapSheet.wash = tint, wash
	local driver = CreateFrame("Frame", nil, layer)
	driver:SetScript("OnHide", Ground.Away)
	-- Runs while frames are still to be shown or a gleam runs. Ground.Away and LayMap wake it.
	mapSheet.driver = Shy.Driver(driver, "frame: ground layer", function()
		local next = mapSheet.coming
		if next then
			coming[next]()
			mapSheet.coming = coming[next + 1] and next + 1 or nil
		end
		if drawn.kept then Gleam(mapSheet, GetTime(), drawn.canvas and 1 / drawn.canvas or 1) end
		return mapSheet.coming ~= nil or drawn.kept
	end)
end

-- Minimap

local miniSheet
-- What the minimap shows, from Ground.ChooseMini. The pointers are in mini.north, .west and so on, dots in mini.dots.
--   loops, fills   the outlines, and { loops, kind, under } for each ground
--   fresh          it has changed since PlaceMini last drew it
--   grown          the factor that keeps pointers and dots the same size on a scaled minimap
--   why            why it's empty, for Ground.Report
local mini = { n = 0, north = {}, west = {}, kind = {}, row = {}, what = {}, under = {}, loops = {}, fills = {}, fresh = true, grown = 1,
	dots = { n = 0, north = {}, west = {}, kind = {}, shade = {}, what = {}, under = {} } }
local miniShown = Shown()    -- the pointers on it. Shares of its range from the middle, y up.
local miniDots = Shown()
local miniContinent
local miniKept = false       -- the stop was clicked, so the gleam runs

-- chosen counts the choices. stood caches mini.Stands for the place you're at, for up to KEPT seconds, because it
-- checks every outline up to nine times. NEAR: yards that count as beside a ground.
mini.chosen, mini.stood = 0, { KEPT = 0.5, NEAR = 40 }
-- mini.Shown returns the fills and loops to draw now, and `bury` (see Buried).
mini.kept = { fills = {}, loops = {} }
function mini.Shown()
	local kept, bury = mini.kept, Below() and mini.anyUnder == true
	if kept.chosen ~= mini.chosen or kept.bury ~= bury then
		kept.chosen, kept.bury = mini.chosen, bury
		wipe(kept.fills)
		wipe(kept.loops)
		for _, fill in ipairs(mini.fills) do
			if not Buried(fill.under, bury) then kept.fills[#kept.fills + 1] = fill end
		end
		for _, loop in ipairs(mini.loops) do
			if not Buried(loop.under, bury) then kept.loops[#kept.loops + 1] = loop end
		end
	end
	return kept.fills, kept.loops, bury
end

-- Returns whether you're on the minimap's ground, and whether you're on it or beside it.
function mini.Stands()
	local north, west, beside, near = W.north, W.west, false, mini.stood.NEAR
	local shown = mini.Shown()
	for _, fill in ipairs(shown) do
		local loops = fill.loops
		if Covers(loops, north, west) then return true, true end
		if loops.top and west >= loops.top - near and west <= loops.bottom + near then beside = true end
	end
	-- So far that's only by its north and south ends. Check eight points around you too.
	if not beside then return false, false end
	for step = 0, 7 do
		local turn = step * math.pi / 4
		local n, w = north + math.cos(turn) * near, west + math.sin(turn) * near
		for _, fill in ipairs(shown) do
			if Covers(fill.loops, n, w) then return false, true end
		end
	end
	return false, false
end
-- True if you're on the ground the minimap shows. beside: also if you're just outside it.
function Ground.Standing(beside)
	if not (W.north and W.continent == miniContinent) then return false end
	local stood, now = mini.stood, GetTime()
	if not (stood.north == W.north and stood.west == W.west and stood.chosen == mini.chosen and stood.at and now - stood.at < stood.KEPT) then
		stood.north, stood.west, stood.chosen, stood.at = W.north, W.west, mini.chosen, now
		stood.on, stood.near = mini.Stands()
	end
	if beside then return stood.near end
	return stood.on
end

-- laid is a copy of the last choice. A new route often leads to the same one, and then nothing is drawn again.
local laid = { continent = false, kept = false, loops = {}, fills = {}, n = 0, north = {}, west = {}, kind = {}, shade = {},
	dots = { n = 0, north = {}, west = {}, kind = {}, shade = {} } }
laid.POINTER, laid.DOT = { "north", "west", "kind" }, { "north", "west", "kind", "shade" }
-- Copies the first n of each field, and returns true if they were already the same.
function laid.Keep(into, from, n, fields)
	local same = into.n == n
	for _, field in ipairs(fields) do
		local a, b = into[field], from[field]
		for i = 1, n do
			if a[i] ~= b[i] then
				same = false
				a[i] = b[i]
			end
		end
	end
	into.n = n
	return same
end
-- Copies the new choice and returns true if it looks different.
function laid.Changed()
	local same = laid.continent == miniContinent and laid.kept == miniKept
	laid.continent, laid.kept = miniContinent, miniKept
	-- Outlines are cached, so the same ground has the same tables.
	local loops, fills = laid.loops, laid.fills
	if #loops ~= #mini.loops or #fills ~= #mini.fills * 2 then same = false end
	for i, loop in ipairs(mini.loops) do
		if loops[i] ~= loop then same, loops[i] = false, loop end
	end
	for i = #loops, #mini.loops + 1, -1 do loops[i] = nil end
	for i, fill in ipairs(mini.fills) do
		if fills[i * 2 - 1] ~= fill.loops or fills[i * 2] ~= fill.kind then
			same, fills[i * 2 - 1], fills[i * 2] = false, fill.loops, fill.kind
		end
	end
	for i = #fills, #mini.fills * 2 + 1, -1 do fills[i] = nil end
	for i = 1, mini.n do
		local shade = mini.row[i] and mini.row[i].shade or false
		if laid.shade[i] ~= shade then same, laid.shade[i] = false, shade end
	end
	if not laid.Keep(laid, mini, mini.n, laid.POINTER) then same = false end
	if not laid.Keep(laid.dots, mini.dots, mini.dots.n, laid.DOT) then same = false end
	return not same
end

-- PlaceMini doesn't draw a choice that looks the same, but another stop can be at the same places. This gives the marks
-- already there the new stop's rows, for hovers.
function laid.Relabel()
	local shown, dots = miniShown, miniDots
	for i = 1, shown.n do
		local at = shown.at[i]
		shown.row[i], shown.what[i] = mini.row[at] or false, mini.what[at] or false
	end
	for i = 1, dots.n do dots.what[i] = mini.dots.what[dots.at[i]] or false end
end

-- Chooses what the minimap lights. PlaceMini draws it.
--   stop    the stop, or nil for none
--   reach   the minimap's range in yards
--   asked   you hover or clicked its pin, so all its quests count, not only what's left to do (Ground.Of's `live`)
--   kept    you clicked it
--   here    you're in its area. Then the spawns around you are dots, and only objects keep their pointer.
function Ground.ChooseMini(...)
	local waiting = mini.fresh
	laid.Choose(...)
	mini.fresh = laid.Changed() or waiting
	if not mini.fresh then laid.Relabel() end
end

-- Returns a group's outlines in world yards, or nil (false) while a job traces them.
function laid.Loops(map, frame, kind, group, radius, under)
	local name = ("%s|mini|%s"):format(group.sig or kind, map)
	local loops = traced[name]
	if loops then
		-- Traced would do this, but it needs the points.
		tracedAt.clock = tracedAt.clock + 1
		tracedAt[name] = tracedAt.clock
	elseif loops == nil then
		local xs, ys = {}, {}
		for i = 1, group.n do xs[i], ys[i] = ToWorld(frame, group.x[i] * UNITS, group.y[i] * UNITS) end
		loops = Traced(name, xs, ys, group.n, radius, true)
	end
	if loops and under and not loops.under then
		loops.under = true
		for _, loop in ipairs(loops) do loop.under = true end
	end
	return loops
end

-- Prepares the minimap's ground for a stop that may lead next, so that choosing it later is quick.
function Ground.Warm(stop)
	local frame = W.Known() and W.map and Frame(W.map)
	if not (stop and miniSheet and frame and frame.continent == W.continent) then return end
	local set = Prepare(stop, true, W.map, true)
	for _, kind in ipairs(ORDER) do
		local group = set.groups[kind]
		if group and group.n > 0 then laid.Loops(W.map, frame, kind, group, SHAPE.radius) end
		if group and group.under then laid.Loops(W.map, frame, kind, group.under, SHAPE.radius, true) end
		if set.areas[kind] then laid.Loops(W.map, frame, kind, set.areas[kind], frame.yards / BLOB.sample * BLOB.reach) end
	end
end

mini.found, mini.spare, mini.fillPool = {}, {}, {}    -- tables that laid.Choose reuses
function mini.Nearer(a, b) return a[1] < b[1] end
-- Adds one group's ground, unless a job is still tracing it.
function mini.Take(map, frame, kind, group, radius, under)
	local loops = laid.Loops(map, frame, kind, group, radius, under)
	if not loops then return end
	for _, loop in ipairs(loops) do
		loop.kind = kind
		mini.loops[#mini.loops + 1] = loop
	end
	local n = #mini.fills + 1
	local fill = mini.fillPool[n] or {}
	mini.fillPool[n] = fill
	fill.loops, fill.kind, fill.under = loops, kind, under
	mini.fills[n] = fill
end
-- The work of Ground.ChooseMini.
function laid.Choose(stop, reach, asked, kept, here)
	mini.n, mini.dots.n = 0, 0
	mini.rows = nil
	wipe(mini.loops)
	wipe(mini.fills)
	mini.chosen = mini.chosen + 1
	miniContinent = W.continent
	miniKept = kept and true or false
	mini.why = not miniSheet and "not set up" or not W.Known() and "your position isn't known yet"
		or not (reach and reach > 0) and "the minimap's range isn't known yet" or not stop and "nothing is lit"
		or not W.map and "no map for where you are" or nil
	if mini.why then return end
	local frame = Frame(W.map)
	if not frame or frame.continent ~= W.continent then
		mini.why = "the map isn't placed in the world yet"
		return
	end
	local map = W.map
	local set = Prepare(stop, not asked, map, true)
	mini.rows = set.rows
	mini.anyUnder = set.anyUnder
	local Take = mini.Take
	for _, kind in ipairs(ORDER) do
		local group = set.groups[kind]
		if group and group.n > 0 then Take(map, frame, kind, group, SHAPE.radius) end
		if group and group.under then Take(map, frame, kind, group.under, SHAPE.radius, true) end
		if set.areas[kind] then Take(map, frame, kind, set.areas[kind], frame.yards / BLOB.sample * BLOB.reach) end
	end
	-- The nearest pointers. 1.45 reaches the corners of a square minimap.
	local near = (reach * 1.45 + DRAW.miniFar) ^ 2
	local found, spare = wipe(mini.found), mini.spare
	local spots = set.spots
	for i = 1, spots.n do
		local north, west = spots.north[i], spots.west[i]
		if north then
			local far = (north - W.north) ^ 2 + (west - W.west) ^ 2
			if far < near then
				local k = #found + 1
				local entry = spare[k] or {}
				spare[k] = entry
				entry[1], entry[2], entry[3], entry[4], entry[5], entry[6], entry[7] = far, north, west, spots.kind[i], spots.row[i],
					spots.what[i], spots.under[i]
				found[k] = entry
			end
		end
	end
	if #found > DRAW.miniMost then table.sort(found, mini.Nearer) end
	local n = math.min(#found, DRAW.miniMost)
	for i = 1, n do
		mini.north[i], mini.west[i], mini.kind[i], mini.row[i] = found[i][2], found[i][3], found[i][4], found[i][5]
		mini.what[i], mini.under[i] = found[i][6], found[i][7]
	end
	mini.n = n
	-- In the area, everything except objects becomes a dot, what had a pointer too.
	if not here then return end
	local still = 0
	for i = 1, n do
		if Still(mini.what[i]) then
			still = still + 1
			mini.north[still], mini.west[still], mini.kind[still] = mini.north[i], mini.west[i], mini.kind[i]
			mini.row[still], mini.what[still], mini.under[still] = mini.row[i], mini.what[i], mini.under[i]
		end
	end
	mini.n = still
	wipe(found)
	for _, dots in ipairs({ set.dots, spots }) do
		for i = 1, dots.n do
			local north, west = dots.north[i], dots.west[i]
			if north and not (dots == spots and Still(spots.what[i])) then
				local far = (north - W.north) ^ 2 + (west - W.west) ^ 2
				if far < near then
					local shade = dots.shade and dots.shade[i] or (dots.row and dots.row[i] and dots.row[i].shade)
					found[#found + 1] = { far, north, west, dots.kind[i], shade or false, dots.what[i], dots.under[i] }
				end
			end
		end
	end
	if #found > DRAW.miniDots then table.sort(found, function(a, b) return a[1] < b[1] end) end
	local into = mini.dots
	into.n = math.min(#found, DRAW.miniDots)
	for i = 1, into.n do
		into.north[i], into.west[i], into.kind[i], into.shade[i] = found[i][2], found[i][3], found[i][4], found[i][5]
		into.what[i], into.under[i] = found[i][6], found[i][7]
	end
end

-- The rim. From here to LayRims, points are shares of the minimap's range from its middle, y up. Its edge counts as
-- MINI_EDGE_AT of the range. A place on the edge is a "share" of the way around it, 0 to 1, clockwise from the top.

-- Returns the ends of the part of a line that's inside the edge, or nil.
local MINI_EDGE_AT = 0.98
local function Within(ax, ay, bx, by, square)
	local dx, dy = bx - ax, by - ay
	local from, to = 0, 1
	if square then
		for side = 1, 4 do
			local p = side == 1 and -dx or side == 2 and dx or side == 3 and -dy or dy
			local q = side == 1 and ax + MINI_EDGE_AT or side == 2 and MINI_EDGE_AT - ax or side == 3 and ay + MINI_EDGE_AT or MINI_EDGE_AT - ay
			if p == 0 then
				if q < 0 then return nil end
			elseif p < 0 then
				from = math.max(from, q / p)
			else
				to = math.min(to, q / p)
			end
		end
	else
		local a = dx * dx + dy * dy
		local b = 2 * (ax * dx + ay * dy)
		local crossed = b * b - 4 * a * (ax * ax + ay * ay - MINI_EDGE_AT * MINI_EDGE_AT)
		if a == 0 or crossed <= 0 then return nil end
		local root = math.sqrt(crossed)
		from, to = math.max(from, (-b - root) / (2 * a)), math.min(to, (-b + root) / (2 * a))
	end
	if from >= to then return nil end
	return ax + dx * from, ay + dy * from, ax + dx * to, ay + dy * to
end

-- Where an outline crosses the edge, an arc along the edge leads to the next crossing, so the ground looks closed.
-- Where two grounds have arcs at the same place, the smaller one's is on the edge and the larger one's a step outside.
-- Lengths are in the minimap's units.
local RIM = {
	step = 3.5,  -- how far outside
	ramp = 10,  -- length of the slope from the edge to the step
	join = 0.6,  -- an arc goes this far past each crossing, to overlap the outline
	arc = 1 / 60,  -- length of the straight pieces a round edge is drawn with, as a share
	most = 3,  -- grounds with arcs
}
local rimLines = {}          -- the lines LayRims drew last: { kind, level, ax, ay, bx, by }. For tests.

-- A ground's area without its gaps, cached.
local function Size(loops)
	if loops.size then return loops.size end
	local sum = 0
	for _, loop in ipairs(loops) do
		local n = loop.n
		for i = 1, n do
			local k = i % n + 1
			sum = sum + loop[i * 2 - 1] * loop[k * 2] - loop[k * 2 - 1] * loop[i * 2]
		end
	end
	loops.size = math.abs(sum) / 2
	return loops.size
end

local function Inner(x, y, square)
	if square then return math.max(math.abs(x), math.abs(y)) < MINI_EDGE_AT end
	return x * x + y * y < MINI_EDGE_AT * MINI_EDGE_AT
end

-- The share of a point on the edge.
local function EdgeShare(x, y, square)
	if not square then return (math.atan2(x, y) / (2 * math.pi)) % 1 end
	x, y = x / MINI_EDGE_AT, y / MINI_EDGE_AT
	if math.abs(y) >= math.abs(x) then
		if y > 0 then return (x >= 0 and x or 8 + x) / 8 end
		return (4 - x) / 8
	end
	if x > 0 then return (2 - y) / 8 end
	return (6 + y) / 8
end

-- The point at share s, moved outward by `out` of the range.
local function EdgeAt(s, out, square)
	s = s % 1
	local reach = MINI_EDGE_AT + out
	if not square then
		local t = s * 2 * math.pi
		return math.sin(t) * reach, math.cos(t) * reach
	end
	local run = s * 8
	local x, y
	if run < 1 then
		x, y = run, 1
	elseif run < 3 then
		x, y = 1, 2 - run
	elseif run < 5 then
		x, y = 4 - run, -1
	elseif run < 7 then
		x, y = -1, run - 6
	else
		x, y = run - 8, 1
	end
	return x * reach, y * reach
end

-- Ground.Rims works out the arcs. Returns { { kind, color, size, arcs = { from, to, from, to... } }, ... }, one for
-- each kind, the smallest ground first. from and to are shares. `to` can be over 1, and 0 to 1 is the whole edge.
--   fills         { { kind, loops, under }, ... } in world yards
--   north, west   where you are
--   reach         yards from the middle to the edge
--   sin, cos      of the minimap's turn
--   into          tables to reuse, from RIM.Store, or nil for new ones
function RIM.Store()
	return { kinds = {}, order = {}, bands = {}, made = {}, laid = {} }
end
function RIM.Smaller(a, b) return a.size < b.size end
-- True if the edge at share s is on the kind's ground.
function RIM.On(kind, s, north, west, reach, sin, cos, square)
	local x, y = EdgeAt(s, 0, square)
	local east, up = x * cos - y * sin, x * sin + y * cos
	local n, w = north + up * reach, west - east * reach
	for _, loops in ipairs(kind.lists) do
		if Covers(loops, n, w) then return true end
	end
	return false
end
-- Turns the world place north_, west_ into a point on the minimap. You're at north, west.
function RIM.At(north_, west_, north, west, reach, sin, cos)
	local east, up = -(west_ - west) / reach, (north_ - north) / reach
	return east * cos + up * sin, -east * sin + up * cos
end
function Ground.Rims(fills, north, west, reach, sin, cos, square, into)
	local At = RIM.At
	into = into or RIM.Store()
	local kinds, order, made = wipe(into.kinds), wipe(into.order), into.made
	for _, fill in ipairs(fills) do
		local kind = kinds[fill.kind]
		if not kind then
			kind = made[fill.kind] or { kind = fill.kind, lists = {}, crossed = {} }
			made[fill.kind] = kind
			wipe(kind.lists)
			wipe(kind.crossed)
			kind.size, kind.under = 0, true
			kinds[fill.kind] = kind
			order[#order + 1] = kind
		end
		kind.under = kind.under and fill.under or false
		kind.lists[#kind.lists + 1] = fill.loops
		kind.size = kind.size + Size(fill.loops)
		for _, loop in ipairs(fill.loops) do
			local n = loop.n
			local fx, fy = At(loop[1], loop[2], north, west, reach, sin, cos)
			local ax, ay, inA = fx, fy, Inner(fx, fy, square)
			for i = 1, n do
				local bx, by, inB
				if i == n then
					bx, by = fx, fy
				else
					bx, by = At(loop[i * 2 + 1], loop[i * 2 + 2], north, west, reach, sin, cos)
				end
				inB = Inner(bx, by, square)
				if not (inA and inB) then
					local x1, y1, x2, y2 = Within(ax, ay, bx, by, square)
					if x1 then
						if not inA then kind.crossed[#kind.crossed + 1] = EdgeShare(x1, y1, square) end
						if not inB then kind.crossed[#kind.crossed + 1] = EdgeShare(x2, y2, square) end
					end
				end
				ax, ay, inA = bx, by, inB
			end
		end
	end
	local bands, On = wipe(into.bands), RIM.On
	for _, kind in ipairs(order) do
		local band = into.laid[kind.kind] or { arcs = {} }
		into.laid[kind.kind] = band
		local arcs = wipe(band.arcs)
		local crossed = kind.crossed
		if #crossed == 0 then
			-- Nothing crosses the edge, so it's all on the ground or not at all.
			if On(kind, 0, north, west, reach, sin, cos, square) then arcs[1], arcs[2] = 0, 1 end
		else
			table.sort(crossed)
			for i = 1, #crossed do
				local a, b = crossed[i], crossed[i + 1] or crossed[1] + 1
				if b - a > 1e-6 and On(kind, (a + b) / 2, north, west, reach, sin, cos, square) then
					arcs[#arcs + 1], arcs[#arcs + 2] = a, b
				end
			end
		end
		if #arcs > 0 then
			-- The color of its outline. Gray only if all of the kind's ground here is underground.
			band.kind, band.size = kind.kind, kind.size
			band.color = Ink(kind.kind, kind.under, nil, kind.under and Below())
			bands[#bands + 1] = band
		end
	end
	table.sort(bands, RIM.Smaller)
	for i = #bands, RIM.most + 1, -1 do bands[i] = nil end
	return bands
end

-- Returns 1 if s is in one of the band's arcs, 0 if not, and in between near an arc's end. ramp: RIM.ramp as a share.
local function Into(band, s, ramp)
	local arcs, most = band.arcs, 0
	for i = 1, #arcs - 1, 2 do
		local a, b = arcs[i], arcs[i + 1]
		if b - a >= 1 then return 1 end
		local ds = (s - a) % 1
		local d = ds <= b - a and math.min(ds, b - a - ds) or -math.min(ds - (b - a), 1 - ds)
		local u = math.max(0, math.min(1, 0.5 + d / ramp))
		u = u * u * (3 - 2 * u)
		if u > most then most = u end
	end
	return most
end

-- Draws the arcs. bands: from Ground.Rims. radius: units from the minimap's middle to its edge.
RIM.spare, RIM.points = {}, {}
function Ground.LayRims(bands, radius, square)
	local spare = RIM.spare
	for i = #rimLines, 1, -1 do
		spare[#spare + 1], rimLines[i] = rimLines[i], nil
	end
	-- Works without a minimap too, for tests.
	local edge = miniSheet and miniSheet.rimEdge or nil
	local glow = miniSheet and miniSheet.rimGlow or nil
	local length = (square and 8 or 2 * math.pi) * MINI_EDGE_AT * radius
	local ramp, join, step = RIM.ramp / length, RIM.join / length, RIM.step / radius
	local points = RIM.points
	for level, band in ipairs(bands) do
		local color = band.color
		local arcs = band.arcs
		for i = 1, #arcs - 1, 2 do
			local a, b = arcs[i], arcs[i + 1]
			if b - a < 1 then a, b = a - join, b + join end
			wipe(points)
			points[1], points[2] = a, b
			-- Where to start a new straight piece: along a round edge, at a square's corners, and closer together where the
			-- arc moves outward.
			if square then
				for c = math.floor(a * 4 - 0.5), math.ceil(b * 4) do
					local corner = (c + 0.5) / 4
					if corner > a and corner < b then points[#points + 1] = corner end
				end
			else
				for s = math.ceil(a / RIM.arc) * RIM.arc, b, RIM.arc do points[#points + 1] = s end
			end
			for j = 1, level - 1 do
				local inner = bands[j].arcs
				for e = 1, #inner do
					for wrap = -1, 1 do
						local at = inner[e] + wrap
						for k = -3, 3 do
							local s = at + k * ramp / 6
							if s > a and s < b then points[#points + 1] = s end
						end
					end
				end
			end
			table.sort(points)
			local px, py
			for k = 1, #points do
				local s = points[k]
				if k == 1 or s - points[k - 1] > 1e-7 then
					-- One step outward for each smaller ground with an arc here.
					local out = 0
					for j = 1, level - 1 do out = out + Into(bands[j], s, ramp) end
					local x, y = EdgeAt(s, out * step, square)
					x, y = x * radius, y * radius
					if px then
						-- Clockwise, so the texture's outer side is outside, as on the outline.
						if glow then Stroke(glow, Minimap, "CENTER", false, px, py, x, y, DRAW.miniGlow, color, 1) end
						if edge then Stroke(edge, Minimap, "CENTER", false, px, py, x, y, DRAW.miniEdge, color, 1) end
						local line = spare[#spare] or {}
						spare[#spare] = nil
						line.kind, line.level, line.ax, line.ay, line.bx, line.by = band.kind, level, px, py, x, y
						rimLines[#rimLines + 1] = line
					end
					px, py = x, y
				end
			end
		end
	end
end

-- For tests.
function Ground.RimLines()
	return rimLines
end

-- Drawing the minimap. The ground is drawn on a plate, for a "shot": where you were, the zoom, the turn and so on.
-- While you walk only the plate moves (Slide). It's drawn again for a new choice, zoom or turn, or after a long walk.
local mx, my = {}, {}    -- the points of the outline being drawn
--   plate, clip   the frame that slides, and the one the size of the minimap that clips it
--   shot          what it was drawn for. gen: goes up with each new one. ok: it can be used. held: see Ground.Carry.
--   cover         yards you can walk before it's drawn again. That much more than the minimap's range is drawn.
--   keep          yards. Ground.Carry stops using a shot when you're half of this from where it was made.
local placed = { shot = {}, keep = 500, cover = 250 }
-- A fill can be triangles, if that takes fewer textures than rows. An outline of n points needs n - 2. Not for a ground
-- with a gap, which triangles would cover, nor for an outline of more than TRI_MOST points.
placed.TRI_MOST = 120
-- True if p is in the triangle a, b, c.
function placed.TriInside(px, py, ax, ay, bx, by, cx, cy)
	local d1 = (px - bx) * (ay - by) - (ax - bx) * (py - by)
	local d2 = (px - cx) * (by - cy) - (bx - cx) * (py - cy)
	local d3 = (px - ax) * (cy - ay) - (cx - ax) * (py - ay)
	return not (((d1 < 0) or (d2 < 0) or (d3 < 0)) and ((d1 > 0) or (d2 > 0) or (d3 > 0)))
end
-- Cuts an outline into triangles by clipping ears. Returns the numbers of their corner points, three for each, or
-- false if it can't. Cached in loop.tris.
function placed.Tris(loop)
	if loop.tris ~= nil then return loop.tris end
	local n = loop.n or 0
	loop.tris = false
	if n < 3 or n > placed.TRI_MOST then return false end
	local area = 0
	for i = 1, n do
		local k = i % n + 1
		area = area + loop[i * 2 - 1] * loop[k * 2] - loop[k * 2 - 1] * loop[i * 2]
	end
	local turn = area > 0 and 1 or -1
	local left, out = {}, {}
	for i = 1, n do left[i] = i end
	local guard = n * n
	while #left > 3 and guard > 0 do
		guard = guard - 1
		local m, cut = #left, false
		for j = 1, m do
			local a, b, c = left[(j - 2) % m + 1], left[j], left[j % m + 1]
			local ax, ay, bx, by, cx, cy = loop[a * 2 - 1], loop[a * 2], loop[b * 2 - 1], loop[b * 2], loop[c * 2 - 1], loop[c * 2]
			local cross = ((bx - ax) * (cy - ay) - (by - ay) * (cx - ax)) * turn
			if cross >= 0 then
				local ear = true
				if cross > 0 then
					for _, p in ipairs(left) do
						if p ~= a and p ~= b and p ~= c and placed.TriInside(loop[p * 2 - 1], loop[p * 2], ax, ay, bx, by, cx, cy) then
							ear = false
							break
						end
					end
				end
				if ear then
					if cross > 0 then out[#out + 1], out[#out + 2], out[#out + 3] = a, b, c end
					table.remove(left, j)
					cut = true
					break
				end
			end
		end
		if not cut then return false end   -- the outline crosses itself
	end
	if #left == 3 then out[#out + 1], out[#out + 2], out[#out + 3] = left[1], left[2], left[3] end
	loop.tris = out
	return out
end
-- True if one of the outlines is inside another. Cached.
function placed.Holed(loops)
	if loops.holed ~= nil then return loops.holed end
	local holed = false
	for i, outer in ipairs(loops) do
		for j, inner in ipairs(loops) do
			if i ~= j and inner.n and inner.n > 0 and outer.n and outer.n > 2 then
				local px, py, inside = inner[1], inner[2], false
				local k = outer.n
				for q = 1, outer.n do
					local xi, yi, xk, yk = outer[q * 2 - 1], outer[q * 2], outer[k * 2 - 1], outer[k * 2]
					if (yi > py) ~= (yk > py) and px < (xk - xi) * (py - yi) / (yk - yi) + xi then inside = not inside end
					k = q
				end
				if inside then holed = true end
			end
		end
	end
	loops.holed = holed
	return holed
end
-- Draws a triangle with the pool's next texture: the box around it, with two of its corners moved to c.
function placed.Tri(pool, anchor, ax, ay, bx, by, cx, cy, color, alpha)
	alpha = alpha or 1
	local used = pool.used + 1
	pool.used = used
	local t = pool[used]
	if not t then
		t = pool.owner:CreateTexture(nil, pool.layer, nil, pool.sub)
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
		t:SetTexture(pool.art)
		if pool.art == SOLID then t:SetBlendMode("BLEND") end
		if pool.mask then t:AddMaskTexture(pool.mask) end
		pool[used] = t
	end
	local left, right = math.min(ax, bx, cx), math.max(ax, bx, cx)
	local bottom, top = math.min(ay, by, cy), math.max(ay, by, cy)
	if right - left < 1 then right = left + 1 end
	if top - bottom < 1 then top = bottom + 1 end
	t:SetSize(right - left, top - bottom)
	t:SetPoint("CENTER", anchor, "CENTER", (left + right) / 2, (bottom + top) / 2)
	t:SetVertexOffset(UPPER_LEFT_VERTEX, ax - left, ay - top)
	t:SetVertexOffset(LOWER_LEFT_VERTEX, bx - left, by - bottom)
	t:SetVertexOffset(UPPER_RIGHT_VERTEX, cx - right, cy - top)
	t:SetVertexOffset(LOWER_RIGHT_VERTEX, cx - right, cy - bottom)
	-- Stroke uses the same pool. This makes it place the texture anew.
	t.ax, t.square = nil, false
	if t.tint ~= color or t.tintAlpha ~= alpha then
		t.tint, t.tintAlpha = color, alpha
		t:SetVertexColor(color[1], color[2], color[3], alpha)
	end
	if used > pool.shown then
		pool.shown = used
		t:Show()
	end
end
-- True if all of a ground can be filled with triangles.
function placed.AreaTris(loops)
	if placed.Holed(loops) then return false end
	for _, loop in ipairs(loops) do
		if not placed.Tris(loop) then return false end
	end
	return true
end
function placed.TriCount(loops)
	if loops.triCount then return loops.triCount end
	local count = 0
	for _, loop in ipairs(loops) do count = count + (loop.tris and #loop.tris / 3 or 0) end
	loops.triCount = count
	return count
end
-- Pointers and dots move with the plate. Where they are now only matters for what's under the mouse, so Slide only
-- notes how far they moved (placed.dx, dy, unslid) and placed.Hit applies it before a hover.
function placed.Slid(shown, dx, dy)
	local base = shown.base
	if base then
		for i = 1, shown.n do
			shown.x[i], shown.y[i] = base.x[i] + dx, base.y[i] + dy
		end
	end
end
function placed.Hit()
	if not placed.unslid then return end
	placed.unslid = nil
	placed.Slid(miniShown, placed.dx, placed.dy)
	placed.Slid(miniDots, placed.dx, placed.dy)
end
-- Moves the plate for where you are now.
local function Slide(north, west)
	local shot = placed.shot
	local reach, radius, sin, cos = shot.reach, shot.radius, shot.sin, shot.cos
	-- Stop if nothing changed since the last slide (placed.slid).
	local s = placed.slid
	if s and s.north == north and s.west == west and s.sn == shot.north and s.sw == shot.west and s.sin == sin and s.cos == cos
		and s.reach == reach and s.radius == radius and s.shown == miniShown.base and s.dots == miniDots.base
		and s.n == miniShown.n and s.dn == miniDots.n then
		return
	end
	if not s then
		s = {}
		placed.slid = s
	end
	s.north, s.west, s.sn, s.sw, s.sin, s.cos, s.reach, s.radius = north, west, shot.north, shot.west, sin, cos, reach, radius
	s.shown, s.dots, s.n, s.dn = miniShown.base, miniDots.base, miniShown.n, miniDots.n
	local dx = ((west - shot.west) * cos + (shot.north - north) * sin) / reach
	local dy = (-(west - shot.west) * sin + (shot.north - north) * cos) / reach
	placed.plate:SetPoint("CENTER", placed.clip, "CENTER", dx * radius, dy * radius)
	placed.dx, placed.dy, placed.unslid = dx, dy, true
	-- The arcs are fixed to the minimap's edge and wouldn't meet the outline anymore, so hide them. rimUp: they're shown.
	if placed.rimUp and dx * dx + dy * dy > 1e-4 then
		placed.rimUp = false
		placed.rimFrame:Hide()
	end
end
-- Pins.lua slides the pins' plate with this one, so pins and ground move together. v: the minimap, from Shy.Maps.Mini.
-- Slides the plate there and returns the shot and the plate, or nil if the ground was drawn for another zoom or turn.
-- With no ground on the minimap it makes a shot anyway, just for the pins (shot.held).
function Ground.Carry(v)
	local plate, shot = placed.plate, placed.shot
	if not (plate and v and v.north and v.reach and v.reach > 0 and v.radius and v.radius > 0) then return nil end
	local match = shot.ok and shot.reach == v.reach and shot.radius == v.radius and shot.continent == v.continent
		and shot.square == v.square and math.abs((shot.sin or 0) - v.sin) < 0.004 and math.abs((shot.cos or 1) - v.cos) < 0.004
	local near = (v.north - (shot.north or v.north)) ^ 2 + (v.west - (shot.west or v.west)) ^ 2 < (placed.keep * 0.5) ^ 2
	if placed.on and shot.ok then
		if not match or not near then return nil end
		Slide(v.north, v.west)
		placed.north, placed.west = v.north, v.west
		return shot, plate
	end
	if shot.held and match and near then
		Slide(v.north, v.west)
		placed.north, placed.west = v.north, v.west
		return shot, plate
	end
	shot.ok, shot.held = true, true
	shot.gen = (shot.gen or 0) + 1
	shot.north, shot.west, shot.reach, shot.radius = v.north, v.west, v.reach, v.radius
	shot.sin, shot.cos, shot.square, shot.continent = v.sin, v.cos, v.square, v.continent
	plate:SetPoint("CENTER", placed.clip, "CENTER", 0, 0)
	placed.north, placed.west = v.north, v.west
	return shot, plate
end
placed.MINI_JOB = 120    -- fill pieces a frame
-- Saves where the pointers and dots were drawn, before any slide.
function placed.KeepBase(shown)
	local base = shown.base or { x = {}, y = {} }
	shown.base = base
	for i = 1, shown.n do base.x[i], base.y[i] = shown.x[i], shown.y[i] end
end
-- Draws the minimap's fill, a few pieces each frame. placed.job, from PlaceMini, has what to fill and how far it got:
--   fills, fi       the grounds, and the current one's number
--   row, to         the next row of that ground and its last, or nil if it hasn't begun
--   pitch           yards between rows. A row runs north to south, at one `west`.
--   cover, n0, n1   how far from you it fills, in yards, and the northings that makes
--   hold            the plate
-- One ground's triangles are all drawn at once, since there are few.
function placed.RunJob()
	local j = placed.job
	if not j then return end
	local pool, drawn, most = miniSheet.fill, 0, placed.MINI_JOB
	local pitch, cover, west, n0, n1, radius, hold = j.pitch, j.cover, j.west, j.n0, j.n1, j.radius, j.hold
	local At, north, reach, sin, cos = RIM.At, j.north, j.reach, j.sin, j.cos
	while j.fi <= #j.fills do
		local fill = j.fills[j.fi]
		local loops = fill.loops
		local color = Ink(fill.kind, fill.under, nil, j.below)
		local alpha = fill.under and DRAW.underFill or 1
		if not loops.bands then
			j.fi = j.fi + 1
		elseif not j.row then
			local from = math.max(math.floor((west - cover) / pitch), math.floor(loops.top / pitch))
			local to = math.min(math.floor((west + cover) / pitch), math.floor(loops.bottom / pitch))
			if placed.AreaTris(loops) and placed.TriCount(loops) < to - from + 1 then
				for _, loop in ipairs(loops) do
					local tris = loop.tris
					for i = 1, #tris, 3 do
						local a, b, c = tris[i], tris[i + 1], tris[i + 2]
						local ax, ay = At(loop[a * 2 - 1], loop[a * 2], north, west, reach, sin, cos)
						local bx, by = At(loop[b * 2 - 1], loop[b * 2], north, west, reach, sin, cos)
						local cx, cy = At(loop[c * 2 - 1], loop[c * 2], north, west, reach, sin, cos)
						placed.Tri(pool, hold, ax * radius, ay * radius, bx * radius, by * radius, cx * radius, cy * radius, color, alpha)
						drawn = drawn + 1
					end
				end
				j.fi = j.fi + 1
			else
				j.row, j.to = from, to
			end
		else
			while j.row <= j.to and drawn < most do
				local y = (j.row + 0.5) * pitch
				local n = Cross(loops, y, cuts)
				for i = 1, n - 1, 2 do
					local a, b = cuts[i], cuts[i + 1]
					if b >= n0 and a <= n1 then
						if a < n0 then a = n0 end
						if b > n1 then b = n1 end
						local ax, ay = At(a, y, north, west, reach, sin, cos)
						local bx, by = At(b, y, north, west, reach, sin, cos)
						Stroke(pool, hold, "CENTER", false, ax * radius, ay * radius, bx * radius, by * radius, DRAW.miniFillRow, color, alpha)
						drawn = drawn + 1
					end
				end
				j.row = j.row + 1
			end
			if j.row > j.to then
				j.row, j.to = nil, nil
				j.fi = j.fi + 1
			end
		end
		if drawn >= most then return end
	end
	placed.job = nil
end
-- True if PlaceMini has nothing to do while you stand still: no new choice, no unfinished fill, no gleam.
function Ground.MiniRests()
	return not mini.fresh and not placed.job and not miniKept
end
-- Draws the minimap's ground or slides it. Pins.lua calls it when the minimap may look different, up to every frame.
-- No arguments: hide it.
--   north, west   where you are, in world yards
--   reach         yards from the minimap's middle to its edge
--   radius        the same in the minimap's units
--   sin, cos      of the minimap's turn
--   square        whether it's square
function Ground.PlaceMini(continent, north, west, reach, radius, sin, cos, square)
	if not miniSheet then return end
	local on = continent == miniContinent and reach ~= nil and reach > 0 and (mini.n > 0 or mini.dots.n > 0 or #mini.loops > 0)
	local rim = ns.T.db.minimapRim ~= false
	local shot = placed.shot
	local below = Below()
	local stepGen = ns.MiniStepGen and ns.MiniStepGen() or 0
	local same = on and shot.ok and not mini.fresh and shot.reach == reach and shot.radius == radius and shot.below == below
		and (mini.n == 0 or shot.stepGen == stepGen) and shot.square == square and shot.rim == rim and shot.continent == continent
		and math.abs(shot.sin - sin) < 0.004 and math.abs(shot.cos - cos) < 0.004
		and (north - shot.north) ^ 2 + (west - shot.west) ^ 2 < placed.cover ^ 2
	if same then
		Slide(north, west)
		if placed.job then placed.RunJob() end
		placed.on, placed.north, placed.west, placed.reach = true, north, west, reach
		placed.sin, placed.cos, placed.radius = sin, cos, radius
		if miniKept then Gleam(miniSheet, GetTime(), 1) end
		return
	end
	if not mini.fresh and placed.on == on and not on then return end
	if mini.fresh then placed.rimKey, placed.rimBands = nil, nil end
	mini.fresh = false
	placed.on, placed.north, placed.west, placed.reach, placed.radius = on, north, west, reach, radius
	placed.sin, placed.cos, placed.square, placed.rim = sin, cos, square, rim
	shot.ok = on and true or false
	shot.held = nil
	shot.gen = (shot.gen or 0) + 1
	shot.north, shot.west, shot.reach, shot.radius = north, west, reach, radius
	shot.sin, shot.cos, shot.square, shot.rim, shot.continent = sin, cos, square, rim, continent
	shot.below, shot.stepGen = below, stepGen
	if placed.plate then placed.plate:SetPoint("CENTER", placed.clip, "CENTER", 0, 0) end
	for i = #rimLines, 1, -1 do
		RIM.spare[#RIM.spare + 1], rimLines[i] = rimLines[i], nil
	end
	miniSheet.used, miniSheet.dots.used = 0, 0
	miniShown.n, miniShown.size = 0, on and radius > 0 and DRAW.miniSpot * mini.grown / radius or 0
	miniDots.n, miniDots.size = 0, on and radius > 0 and DRAW.miniDot * mini.grown / radius or 0
	Begin(miniSheet.fill)
	Finish(miniSheet.fill)
	placed.job = nil
	Begin(miniSheet.edge, miniSheet.glow, miniSheet.gleam, miniSheet.rimEdge, miniSheet.rimGlow)
	if on then
		Shy.Maps.RimMask(miniSheet.mask, radius, square, true)
		local per = radius / reach
		local At = RIM.At
		local pitch = DRAW.miniFillRow / per
		local cover = reach + placed.cover
		local hold = placed.plate
		local n0, n1 = north - cover, north + cover
		-- Only the fill is spread over frames. Drawing all of it at once would stutter when a new stop leads.
		local shownFills, shownLoops, bury = mini.Shown()
		local job = placed.jobKept or { fills = {} }
		placed.jobKept = job
		local fills = wipe(job.fills)
		for i, fill in ipairs(shownFills) do fills[i] = fill end
		job.fi, job.row, job.to, job.pitch, job.cover, job.n0, job.n1 = 1, nil, nil, pitch, cover, n0, n1
		job.north, job.west, job.reach, job.sin, job.cos = north, west, reach, sin, cos
		job.radius, job.hold, job.below = radius, hold, below
		placed.job = job
		placed.RunJob()
		local reach2 = cover * cover
		for _, loop in ipairs(shownLoops) do
			local n = loop.n
			local color = Ink(loop.kind, loop.under, nil, below)
			for i = 1, n do mx[i], my[i] = At(loop[i * 2 - 1], loop[i * 2], north, west, reach, sin, cos) end
			local run, phase = 0, 0
			local stretch = loop.under and DashStretch(mx, my, n, radius, DRAW.miniDash + DRAW.miniDashGap) or 1
			-- Skip pieces whose nearest point to you (cn, cw) is further than `cover`.
			for i = 1, n do
				local k = i % n + 1
				local nA, wA, nB, wB = loop[i * 2 - 1], loop[i * 2], loop[k * 2 - 1], loop[k * 2]
				local dn, dw = nB - nA, wB - wA
				local len = dn * dn + dw * dw
				local t = len > 0 and ((north - nA) * dn + (west - wA) * dw) / len or 0
				if t < 0 then t = 0 elseif t > 1 then t = 1 end
				local cn, cw = nA + dn * t, wA + dw * t
				if (cn - north) ^ 2 + (cw - west) ^ 2 <= reach2 then
					local ax, ay, bx, by_ = mx[i], my[i], mx[k], my[k]
					local length = math.sqrt((bx - ax) ^ 2 + (by_ - ay) ^ 2)
					-- No glow on the minimap, to save a texture for each piece.
					if loop.under then
						phase = Dashes(miniSheet.edge, placed.plate, "CENTER", false, ax * radius, ay * radius, bx * radius, by_ * radius,
							DRAW.miniEdge, color, DRAW.miniDash * stretch, DRAW.miniDashGap * stretch, phase)
					else
						Stroke(miniSheet.edge, placed.plate, "CENTER", false, ax * radius, ay * radius, bx * radius, by_ * radius, DRAW.miniEdge, color, 1)
					end
					if miniKept then
						local line = Stroke(miniSheet.gleam, placed.plate, "CENTER", false, ax * radius, ay * radius, bx * radius, by_ * radius,
							DRAW.gleamWide * 0.8, WHITE, 0)
						line.run, line.total = (run + length / 2) * radius, false
					end
					run = run + length
				end
			end
			if miniKept then
				for i = 1, miniSheet.gleam.used do
					if not miniSheet.gleam[i].total then miniSheet.gleam[i].total = run * radius end
				end
			end
		end
		if rim and #shownFills > 0 and miniSheet.rimEdge then
			local started = debugprofilestop()
			-- The arcs are only worked out again if one of these has changed, rounded.
			local qn = math.floor(north * 4 + 0.5)
			local qw = math.floor(west * 4 + 0.5)
			local qr = math.floor(reach * 2 + 0.5)
			local qs = math.floor(sin * 200 + 0.5)
			local qc = math.floor(cos * 200 + 0.5)
			local k = placed.rimKey
			if not (k and placed.rimBands and k.n == qn and k.w == qw and k.r == qr and k.s == qs and k.c == qc
				and k.square == square and k.bury == bury) then
				k = placed.rimKept or {}
				placed.rimKept, placed.rimKey = k, k
				k.n, k.w, k.r, k.s, k.c, k.square, k.bury = qn, qw, qr, qs, qc, square, bury
				placed.rimStore = placed.rimStore or RIM.Store()
				placed.rimBands = Ground.Rims(shownFills, north, west, reach, sin, cos, square, placed.rimStore)
			end
			Ground.LayRims(placed.rimBands, radius, square)
			placed.rimUp = #rimLines > 0
			placed.rimFrame:SetShown(placed.rimUp)
			Shy.Clock("minimap rim"):Lap(debugprofilestop() - started)
		elseif placed.rimFrame then
			placed.rimUp = false
			placed.rimFrame:Hide()
		end
		-- Dots and pointers fade out over the last 8% before the edge.
		local dots = mini.dots
		for i = 1, dots.n do
			local x, y = At(dots.north[i], dots.west[i], north, west, reach, sin, cos)
			local out = square and math.max(math.abs(x), math.abs(y)) or math.sqrt(x * x + y * y)
			local show = math.max(0, math.min(1, (0.96 - out) / 0.08))
			if show > 0 and not Buried(dots.under[i], bury) then
				Dot(miniSheet.dots, x * radius, y * radius, dots.kind[i], show, placed.plate, "CENTER", DRAW.miniDot * mini.grown,
					Ink(dots.kind[i], dots.under[i], dots.shade[i] or nil, below))
				Put(miniDots, x, y, dots, i)
			end
		end
		local covers = ns.MiniStepCovers
		for i = 1, mini.n do
			local east, up = -(mini.west[i] - west) / reach, (mini.north[i] - north) / reach
			local x, y = east * cos + up * sin, -east * sin + up * cos
			local out = square and math.max(math.abs(x), math.abs(y)) or math.sqrt(x * x + y * y)
			local show = math.max(0, math.min(1, (0.96 - out) / 0.08))
			if show > 0 and not Buried(mini.under[i], bury) then
				local kind = mini.kind[i]
				if kind == "find" or not (covers and covers(miniContinent, mini.north[i], mini.west[i], reach, radius)) then
					local yards = math.sqrt(x * x + y * y) * reach
					local fade = yards < DRAW.miniNear and (DRAW.miniNearAlpha + (1 - DRAW.miniNearAlpha) * yards / DRAW.miniNear) or 1
					Spot(Light(miniSheet), placed.plate, "CENTER", x * radius, y * radius, kind, DRAW.miniSpot * mini.grown, show * fade,
						Ink(kind, mini.under[i], mini.row[i] and mini.row[i].shade, below))
					Put(miniShown, x, y, mini, i)
				end
			end
		end
		if miniKept then
			for i = 1, miniSheet.gleam.used do miniSheet.gleam[i].total = miniSheet.gleam[i].total or 0 end
			Gleam(miniSheet, GetTime(), 1)
		end
		placed.KeepBase(miniShown)
		placed.KeepBase(miniDots)
		-- Makes the next Slide run.
		if placed.slid then placed.slid.n = nil end
		placed.unslid = nil
	elseif placed.rimFrame then
		placed.rimUp = false
		placed.rimFrame:Hide()
	end
	Finish(miniSheet.edge, miniSheet.glow, miniSheet.gleam, miniSheet.rimEdge, miniSheet.rimGlow)
	Douse(miniSheet)
	DouseDots(miniSheet.dots)
end

-- True if something is chosen for the minimap.
function Ground.OnMini()
	return mini.n > 0 or mini.dots.n > 0 or #mini.loops > 0
end

local function UnderMiniKind(kind)
	local on = false
	local north, west = underCtx.north, underCtx.west
	for _, fill in ipairs(underCtx.fills) do
		if fill.kind == kind and Covers(fill.loops, north, west) then
			on = true
			if fill.under then underCtx.under = true else underCtx.top = true end
		end
	end
	if on then return true end
	return Pointed(miniShown, kind, underCtx.x, underCtx.y)
end

-- Ground.Under for the minimap. x, y: shares of its range from the middle, y up.
function Ground.UnderMini(x, y)
	if not placed.on or not mini.rows then return nil end
	placed.Hit()
	local east, up = x * placed.cos - y * placed.sin, x * placed.sin + y * placed.cos
	underCtx.north, underCtx.west = placed.north + up * placed.reach, placed.west - east * placed.reach
	underCtx.x, underCtx.y, underCtx.fills = x, y, mini.Shown()
	underCtx.under, underCtx.top = false, false
	local hits = Kinds(mini.rows, UnderMiniKind)
	underCtx.fills = nil
	if hits then hits.under = underCtx.under and not underCtx.top end
	return hits
end

function Ground.SpawnAtMini(x, y)
	if not placed.on then return nil end
	placed.Hit()
	return SpawnIn(miniShown, miniDots, x, y, miniContinent)
end

function Ground.SetupMini()
	local level = Minimap:GetFrameLevel() + 1
	local clip = CreateFrame("Frame", nil, Minimap)
	placed.clip = clip
	clip:SetAllPoints()
	clip:SetFrameLevel(level)
	clip:SetClipsChildren(true)
	local plate = CreateFrame("Frame", nil, clip)
	placed.plate = plate
	plate:SetSize(1, 1)
	plate:SetPoint("CENTER")
	plate:SetFrameLevel(level)
	local tint = CreateFrame("Frame", nil, clip)
	tint:SetAllPoints()
	tint:SetFrameLevel(level)
	tint:SetAlpha(DRAW.miniFillAlpha)
	mini.grown = 1 / Minimap:GetScale()
	Shy:On("SHY_MINIMAP_PLACED", function()
		local grown = 1 / Minimap:GetScale()
		if grown ~= mini.grown then mini.grown, mini.fresh = grown, true end
	end)
	-- clip only cuts to a square. PlaceMini fits this to the minimap's shape.
	local mask = clip:CreateMaskTexture()
	mask:SetPoint("CENTER", clip, "CENTER", 0, 0)
	miniSheet = Sheet(clip, level)
	miniSheet.mask = mask
	miniSheet.fill = Lines(tint, "BACKGROUND", -1, SOLID, true, mask)
	miniSheet.glow = Lines(miniSheet, "BACKGROUND", 0, GLOW_ART, true, mask)
	miniSheet.edge = Lines(miniSheet, "BORDER", 1, EDGE_ART, true, mask)
	miniSheet.gleam = Lines(miniSheet, "BORDER", 2, DASH, true, mask)
	-- The arcs don't slide with the plate, so they have a frame that Slide can hide.
	local rim = CreateFrame("Frame", nil, clip)
	placed.rimFrame = rim
	placed.rimUp = rim:IsShown()
	rim:SetAllPoints()
	rim:SetFrameLevel(level)
	rim:Hide()
	miniSheet.rimGlow = Lines(rim, "BACKGROUND", 0, GLOW_ART, true, mask)
	miniSheet.rimEdge = Lines(rim, "BORDER", 1, EDGE_ART, true, mask)
	miniSheet.dots = { used = 0, sheet = miniSheet }
end

-- Ground.Report is a text for bug reports, from "/shy quest areas": what the game knows about the areas of quests in
-- your log, and what the minimap shows.
local function Try(fn, ...)
	local ok, a, b, c = pcall(fn, ...)
	if ok then return a, b, c end
	return nil, "error: " .. tostring(a)
end

function Ground.Report()
	local out = {}
	local function Say(line, ...)
		out[#out + 1] = select("#", ...) > 0 and line:format(...) or line
	end
	local map = W.map
	Say("Quest areas the game knows of  (map %s, %s)", tostring(map), date("%Y-%m-%d %H:%M"))
	Say("questPOI: %s   super-tracked quest: %s   quest POI map: %s   blob border %s", tostring(C_CVar.GetCVarBool("questPOI")),
		tostring(C_SuperTrack.GetSuperTrackedQuestID()), tostring(C_QuestLog.GetMapForQuestPOIs()), tostring(BLOB.scalar))
	Say("areas sampled %d across; the frame itself only where sampling fails", BLOB.sample)
	local counted = rawget(_G, "GetQuestPOIBlobCount")
	Say("GetQuestPOIBlobCount: %s", counted and "exists" or "missing")
	local onMap = {}
	for _, each in ipairs(map and C_QuestLog.GetQuestsOnMap(map) or {}) do
		if each.questID then onMap[each.questID] = each end
	end
	Say("")
	Say("Log (%d quests): id, blobs, inside, waypoint, on this map", #L.order)
	for _, entry in ipairs(L.order) do
		local id = entry.id
		local count = counted and Try(counted, id)
		local inside = Try(C_Minimap.IsInsideQuestBlob, id)
		local wmap, wx, wy = Try(C_QuestLog.GetNextWaypoint, id)
		local here = onMap[id]
		local asked = map and sampled[map] and sampled[map][id]
		local state = "-"
		if asked and asked.n then
			state = asked.n .. " points"
		elseif asked and asked.asking then
			state = "being asked"
		elseif asked and asked.miss then
			state = ("missed %d times, %s"):format(asked.misses or 1, asked.due and "asked again at the next draw"
				or ("asked again in %d s"):format(math.max(0, math.ceil(asked.wait - (GetTime() - asked.miss)))))
		elseif count and type(count) == "number" and count > 0 then
			state = "not asked yet"
		end
		Say("  %d %s: blobs %s, sampled %s, inside %s, waypoint %s, here %s", id, entry.title or "?", tostring(count), state, tostring(inside),
			wmap and ("%s %.3f %.3f"):format(tostring(wmap), tonumber(wx) or -1, tonumber(wy) or -1) or tostring(wx or "none"),
			here and ("%.3f %.3f obj %s%s"):format(here.x or -1, here.y or -1, tostring(here.numObjectives), here.inProgress and " in progress" or "") or "no")
	end
	Say("")
	local kinds = {}
	for _, fill in ipairs(mini.fills) do kinds[#kinds + 1] = fill.kind end
	Say("Minimap: %d grounds%s, %d pointers%s", #mini.fills, #kinds > 0 and (" (" .. table.concat(kinds, ", ") .. ")") or "", mini.n,
		mini.why and (", nothing drawn: " .. mini.why) or "")
	Say("")
	local pins = 0
	if WorldMapFrame and WorldMapFrame.EnumeratePinsByTemplate then
		for pin in WorldMapFrame:EnumeratePinsByTemplate("QuestBlobPinTemplate") do
			pins = pins + 1
			Say("The game's area pin: shown %s, quest %s, blobs allowed on this map %s", tostring(pin:IsShown()), tostring(pin.questID),
				tostring(pin.mapAllowsBlobs))
		end
	end
	if pins == 0 then Say("The game's area pin: none on the world map (open it once and run this again)") end
	Say("Our area frames: %d made, %d shown", #blobs, (function()
		local shown = 0
		for _, frame in ipairs(blobs) do
			if frame:IsShown() then shown = shown + 1 end
		end
		return shown
	end)())
	return table.concat(out, "\n")
end

-- For the task manager, which can empty these caches.
if Shy.Memory and Shy.Counters then
Shy.Memory.Cache("Quest ground: outlines traced", function()
	if jobs[1] then return end
	local done = tracedAt.done
	wipe(traced)
	wipe(tracedAt)
	tracedAt.clock, tracedAt.done, tracedCount = 0, done, 0
end, function() return tracedCount end)
Shy.Memory.Cache("Quest ground: shapes", function()
	wipe(shaped)
	shapes = 0
end, function() return shapes end)
Shy.Memory.Cache("Quest ground: areas read off the game's map", function() wipe(sampled) end, function()
	local n = 0
	for _ in pairs(sampled) do n = n + 1 end
	return n
end)
Shy.Counters("Ground jobs", function(row)
	row("Jobs waiting", #jobs, "idle")
	row("Outlines kept", tracedCount, "of", MOST_TRACED)
	row("Last job error", failed or "none")
end, { idle = true, reset = function() failed = nil end })
end
