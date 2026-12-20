-- Pins on the world map and minimap: quest givers (!) and turn-ins (?), objective marks where the
-- game marks nothing, zones worth travelling to (numbered by quest count), and the route's next places
-- numbered in the card's order with lines between them. Marks.lua draws a pin; Ground.lua draws the
-- ground a quest is done on.
--
-- Taint: the world map's pin pools are for Blizzard's code (addon pins can block the map's protected
-- actions in combat), so these are our own frames on a layer over the map's canvas (Shy.Maps.MapLayer: the
-- game's, or ShyMaps' view while that draws the map), placed by
-- fraction and kept at one on-screen size as the map zooms.
--
-- Rules the layout keeps:
--   * A place has one number on every map, every zoom and the minimap.
--   * No pin overlaps another or a default quest marker: the less important one moves aside (Clear).
--     Route places never move.
--   * Nothing is shown twice: one pin per NPC, nearby marks of one kind merge, a quest giver covered
--     by a numbered step gets no pin.
--   * Route places that would overlap at the current zoom are one pin, and a line is drawn only where
--     there is room, so a continent map is an overview.
--   * A hover shows the ground of a pin's quests on its map; a left click keeps it on both maps (with a note
--     at the top of the world map) until clicked again; a right click heads there.
--   * A kept pin with quests to take has their page on the world map (Offer.lua: what each asks for and
--     gives), and a click on such a pin on the minimap opens the map there.
--   * The minimap shows the same route and numbers; the leading place waits at the rim when out of range.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, Z, G, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Zones, ns.Guide, ns.Tips
local UI = Shy.UI
local C = UI.colors

local UNITS = 10000
-- Pins and marks: their sizes, room and how many.
local PIN = {
	mapSize = 27,
	miniSize = 16,  -- (on both maps a mark is its emblem alone: NewPin)
	grow = Shy.Maps.MARKER.grow - 1,  -- extra pin size at the world map's closest zoom, as the game's own pins grow
	miniGrow = 0.3,  -- extra pin size at the closest zoom, linear from the widest
	edge = 0.86,  -- how far toward the minimap's rim a pin may sit
	waiting = 0.7,  -- alpha of the leading pin while it waits at the rim
	zones = 5,  -- zones numbered on the world map
	guide = 8,  -- guide steps looked ahead on the minimap and the card
	guideFar = 40,  -- and on the world map, at every zoom (a zone shows what its continent does)
	room = 0.92,  -- clearance a pin keeps, in pin sizes
	merge = 1.15,  -- route places nearer than this many pin sizes are one pin
	place = 60,  -- yards: guide steps nearer than this are one route place, on every map
	levels = Shy.MINIMAP_LEVEL.pins,  -- pins with a frame level of their own, most important on top
	names = 3,  -- names listed in the note at the top of the map
	together = 0.8,  -- marks of one kind nearer than this many pin sizes merge
	same = 12,  -- yards: objectives nearer than this are one mark on a zone map
	goalNear = 600,  -- map units (of 10000): objectives of one quest nearer than this share a mark
	goalArrive = 60,  -- yards: a mark moves to another of its places once the player is this near it
}
-- A painted pin's picture, of its mark's size, for each size class (the marker table's): its square, whose ink is
-- the picture's fill of it. One table a map, kept.
PIN.shares = {}
function PIN.Painted(mini)
	local key = mini and "mini" or "map"
	local shares = PIN.shares[key]
	if not shares then
		shares = {}
		local size = mini and PIN.miniSize or PIN.mapSize
		for class, drawn in pairs(Shy.Maps.MARKER[key]) do shares[class] = drawn / ns.PAINT.fill / size end
		PIN.shares[key] = shares
	end
	return shares
end
-- zoomed: 0 at a map's widest zoom to 1 at its closest. most: its PIN.grow.
local function Grown(zoomed, most)
	-- A map with a single zoom level can give nil or NaN.
	if not zoomed or zoomed ~= zoomed then zoomed = 0 end
	return 1 + most * math.max(0, math.min(1, zoomed))
end
-- Size of a mark relative to a lit one, a turn-in or a zone. guide: a catch-up step off the route.
local WEIGHT = { pickup = 0.85, goal = 0.85, step = 0.9, guide = 0.85, sell = 0.85, train = 0.85, buy = 0.85,
	weapon = 0.85, aid = 0.85, flight = 0.85, home = 0.85, potion = 0.85, herb = 0.85, sail = 0.85,
	zeppelin = 0.85, bank = 0.85, mail = 0.85 }
-- The trail and the route's legs between pins.
local LEG = {
	rim = 0.56,  -- a line ends this far from a pin's middle, in pin sizes
	way = 0.5,  -- alpha of the live step's own path
	walkLine = 3,  -- thickness of a walker's way on the minimap, in screen pixels at the world map's size
	youRoom = 0.45,  -- the trail starts this far from the player, in pin sizes
	youEvery = 0.2,  -- seconds between position checks while the map is open
	-- Route lines, in screen pixels at the world map's size
	bow = 0.16,  -- a leg's bow to the right of its direction, as a share of its length
	flowWide = 9.4,
	flowFine = 2.4,  -- a leg's thickness at its start and end
	flowLater = 2.8,  -- start thickness of the last leg shown
	flowEnd = 0.7,  -- a leg's alpha at its end, relative to its start
	askEnd = 0.8,  -- the same for a leg of a hovered route
	flowFade = 0.25,  -- each leg moves this far toward the last leg's look
	flowRoom = 0.8,  -- a leg needs pins at least this many pin sizes apart
	reveal = 0.16,  -- seconds a hovered route takes to draw in and out
	miniLine = 0.65,  -- scale of lines on the minimap
	miniClear = 0.16,
	miniClearLow = 0,  -- a pin within this share of the minimap's range fades, to this much at its middle
	miniYou = 10,  -- the minimap trail is cut this far from the player; its first piece then runs in to the arrow's outline
	glide = 0.3,  -- seconds the leading pin takes to slide along the rim to where the trail now leaves
	homeEvery = 0.2,  -- seconds a reading of whether the player is home on the lit ground is kept (ns.Home)
}
-- How a way over the ground is made smooth (Smoothed), for the whole way and (close) its beginning found up
-- close: wiggle: yards a way may stray from its points and leave them out (the ground's ways step along a
-- grid); round: yards either side of a turn that are rounded; steps: pieces a rounded turn is drawn in.
local TURN = { wiggle = 9, round = 45, closeWiggle = 1.5, closeRound = 8, steps = 8 }

-- Room for every pin

-- Offsets tried when a pin's place is taken, in pin sizes, nearest first.
local ASIDE = {
	{ 1, 0 }, { -1, 0 }, { 0, -1 }, { 0, 1 }, { 1, -1 }, { 1, 1 }, { -1, -1 }, { -1, 1 },
	{ 2, 0 }, { -2, 0 }, { 0, -2 }, { 0, 2 }, { 2, -1 }, { 2, 1 }, { -2, -1 }, { -2, 1 }, { 3, 0 },
}

local function Free(taken, x, y, room)
	for _, spot in ipairs(taken) do
		local dx, dy = x - spot[1], y - spot[2]
		if dx * dx + dy * dy < room * room then return false end
	end
	return true
end

-- The spot nearest (x, y) that is `room` clear of everything in `taken` (the caller adds it there). With none
-- free it stays at (x, y).
local function Clear(taken, x, y, room)
	local px, py = x, y
	if not Free(taken, x, y, room) then
		for _, step in ipairs(ASIDE) do
			local tx, ty = x + step[1] * room, y + step[2] * room
			if Free(taken, tx, ty, room) then
				px, py = tx, ty
				break
			end
		end
	end
	return px, py
end

-- Quest givers and turn-ins on a map

-- What a quest's mark does there ({ kind, id, title, level }), kept by quest: it is read, never written, and every
-- gather made one a quest. (A quest named or levelled anew gets a new one.)
local ACTS = { turnin = {}, pickup = {}, goal = {}, n = 0, MOST = 600 }
function ACTS.Get(kind, id, title, level)
	local by = ACTS[kind]
	local action = by[id]
	if action and action.title == title and action.level == level then return action end
	if not action then
		if ACTS.n >= ACTS.MOST then
			wipe(ACTS.turnin)
			wipe(ACTS.pickup)
			wipe(ACTS.goal)
			ACTS.n = 0
		end
		ACTS.n = ACTS.n + 1
	end
	action = { kind = kind, id = id, title = title, level = level }
	by[id] = action
	return action
end
if Shy.Memory then
	Shy.Memory.Cache("Quest pins: what each quest's mark does", function()
		wipe(ACTS.turnin)
		wipe(ACTS.pickup)
		wipe(ACTS.goal)
		ACTS.n = 0
	end, function() return ACTS.n end)
end

-- Scratch state for StopsOn to avoid per-call closures and temporary tables.
ACTS.stopsCtx = { at = {}, stops = {} }
function ACTS.AddStop(token, action)
	if token.kind ~= "n" and token.kind ~= "o" then return false end
	local ctx = ACTS.stopsCtx
	local thing = D.Thing(token.kind, token.id)
	if not thing or (token.kind == "n" and not L.Friendly(thing)) then return false end
	local key = token.kind .. token.id
	local at = ctx.at
	local stop = at[key]
	if stop == nil then
		local map = ctx.map
		local count, bx, by, byards, bdungeon = 0, nil, nil, nil, nil
		for _, place in ipairs(thing.places) do
			if place.map == map then
				local pts = place.points
				for i = 1, #pts, 2 do
					count = count + 1
					local x, y = pts[i], pts[i + 1]
					local yards = W.Distance(map, x, y)
					if count == 1 or (yards and (not byards or yards < byards)) then
						bx, by, byards, bdungeon = x, y, yards, place.dungeon
					end
				end
			end
		end
		stop = false
		if count == 1 then
			stop = { who = thing.name, thing = thing, kind = action.kind, map = map, x = bx, y = by, key = key,
				dungeon = bdungeon, actions = {}, yards = byards }
			stop.continent, stop.north, stop.west = W.ToWorld(map, bx, by)
			ctx.stops[#ctx.stops + 1] = stop
		elseif count > 1 then
			local name = "on" .. map .. ":" .. key
			local hold = W.Kept(name)
			local wx, wy, wyards, wdungeon
			if hold then
				for _, place in ipairs(thing.places) do
					if place.map == map then
						local pts = place.points
						for i = 1, #pts, 2 do
							if hold.x == pts[i] and hold.y == pts[i + 1] then
								local yards = W.Distance(map, hold.x, hold.y)
								if yards then wx, wy, wyards, wdungeon = hold.x, hold.y, yards, place.dungeon end
								break
							end
						end
						if wx then break end
					end
				end
			end
			local was = wx and hold or nil
			if was then was.map, was.yards, was.dungeon = map, wyards, wdungeon end
			local best = was ~= nil and bx == wx and by == wy and was
				or { map = map, x = bx, y = by, yards = byards, dungeon = bdungeon }
			best = W.Steady(name, best, was)
			if best then
				stop = { who = thing.name, thing = thing, kind = action.kind, map = map, x = best.x, y = best.y, key = key,
					dungeon = best.dungeon, actions = {}, yards = best.yards }
				stop.continent, stop.north, stop.west = W.ToWorld(map, best.x, best.y)
				ctx.stops[#ctx.stops + 1] = stop
			end
		end
		at[key] = stop
	end
	if not stop then return false end
	stop.actions[#stop.actions + 1] = action
	if action.kind == "turnin" then stop.kind = "turnin" end
	return true
end

-- Every quest giver and turn-in NPC on `map` as a stop: { who, thing, kind, map, x, y, actions }.
local function StopsOn(map, covered)
	local ctx = ACTS.stopsCtx
	local stops = wipe(ctx.stops)
	ctx.map, ctx.covered = map, covered
	local at = wipe(ctx.at)
	local Add = ACTS.AddStop

	for _, entry in ipairs(L.order) do
		if entry.complete and not covered["turnin" .. entry.id] then
			local quest = D.Quest(entry.id)
			if quest then
				local action = ACTS.Get("turnin", entry.id, entry.title, entry.level)
				for _, token in ipairs(quest.ends) do Add(token, action) end
			end
		end
	end
	if ns.Pickups() then
		for _, quest in ipairs(L.StartsOn(map)) do
			if not covered["pickup" .. quest.id] then
				local action = ACTS.Get("pickup", quest.id, quest.name, quest.level)
				local offered = false
				for _, token in ipairs(quest.starts) do
					if Add(token, action) then offered = true end
				end
				-- Started by an item: one pin at the nearest source on this map.
				if not offered then
					local best, bestToken, bestSource, bx, by
					for _, token in ipairs(quest.starts) do
						local start = token.kind == "i" and D.StartItem(token.id)
						for _, source in ipairs(start and start.sources or ns.OTHERS.none) do
							local thing = D.Thing(source.kind, source.id)
							for _, place in ipairs(thing and (source.kind ~= "v" or L.Friendly(thing)) and thing.places or ns.OTHERS.none) do
								if place.map == map and not place.dungeon then
									for i = 1, #place.points, 2 do
										local x, y = place.points[i], place.points[i + 1]
										local yards = W.Distance(map, x, y)
										if not bestToken or (yards or math.huge) < (best or math.huge) then
											best, bestToken, bestSource, bx, by = yards, token, source, x, y
										end
									end
								end
							end
						end
					end
					if bestToken then
						local thing = D.Thing(bestSource.kind, bestSource.id)
						local key = "d" .. bestSource.kind .. thing.id
						local stop = at[key]
						if not stop then
							stop = { who = thing.name, thing = thing, kind = "pickup", map = map, x = bx, y = by, key = key,
								actions = {}, yards = best }
							stop.continent, stop.north, stop.west = W.ToWorld(map, bx, by)
							at[key] = stop
							stops[#stops + 1] = stop
						end
						stop.actions[#stop.actions + 1] = { kind = "pickup", id = quest.id, title = quest.name, level = quest.level,
							item = bestToken.id, from = bestSource.kind, chance = bestSource.chance }
					end
				end
			end
		end
	end
	ctx.covered = nil
	return stops
end

-- Objective marks for log quests the game doesn't mark on `map` but the data places there: one per
-- open objective, where its stop would stand (R.Best: at the heart of the best camp of what is killed,
-- looted or gathered, not on a lone spawn that happens to be near), or at its nearest place on a map
-- the player isn't on. Objectives of one quest within PIN.goalNear share a mark.
--   marked: quests the game marks on this map. covered: as for StopsOn.
--   pass: what has been chosen for the map shown (MapPass): each objective's best camp is chosen once for
--   all the maps a gather draws (a continent asks it of every zone on it), and each map's spot kept until
--   the route is built again; the minimap shares its zone's. With none, it is all chosen afresh.
-- An objective's best camp stands on its own ground (R.Ground's lists, the ones R.Best weighs). A map with none of
-- that ground asks R.Best nothing: the camp can't be there, and the map marks its nearest place anyway.
-- pass.grounds[key]: the maps its ground is on, by R.Best's key; true where it may be bought (its ground then moves
-- with your gold: always asked). Kept while what the lists are made of is the same: the log, what drops what and
-- what the vendors have.
-- Chosen: the objective's best camp for the pass (pass.bests, by R.Best's key), or nil where none is or it is asked
-- of no map shown.
local function Chosen(pass, key, id, index, map)
	local best = pass.bests[key]
	if best ~= nil then return best or nil end
	-- (Where the live step aims is asked once a build: one asked here, kept for no map shown, is asked again.)
	local aims = ns.OTHERS.aims
	if aims.built ~= R.built then
		wipe(aims)
		aims.built = R.built
	end
	best = aims[key]
	if best == nil then
		best = R.Aimed(id, index) or false
		aims[key] = best
	end
	best = best or nil
	local kept, stock = pass.grounds, ns.Stock and ns.Stock.version or 0
	if kept.version ~= L.version or kept.stamp ~= L.stamp or kept.drops ~= D.dropsVersion or kept.stock ~= stock then
		wipe(kept)
		kept.version, kept.stamp, kept.drops, kept.stock = L.version, L.stamp, D.dropsVersion, stock
	end
	local maps = best and true or kept[key]
	if maps == nil then
		for at, goal in ipairs(L.Has(id) and L.Goals(id) or ns.LEGS.none) do
			if not index or at == index then
				for _, token in ipairs(L.Asked(goal) or ns.LEGS.none) do
					if token.kind ~= "c" and token.kind ~= "o" and token.kind ~= "k" and R.Sold(token.id) then maps = true end
				end
			end
		end
		if not maps then
			maps = {}
			for _, places in ipairs((R.Ground(id, index))) do
				for _, place in ipairs(places) do
					if not place.dungeon then maps[place.map] = true end
				end
			end
		end
		kept[key] = maps
	end
	if not (maps == true or maps[map] == true) then
		-- (Asked all the same a little later, a few a frame: the choice each holds stays as it was. OTHERS.Hold.)
		local later = ns.OTHERS.later
		if not later.has[key] then
			local n = #later.key + 1
			later.key[n], later.id[n], later.index[n], later.has[key] = key, id, index or false, true
			ns.OTHERS.Due()
		end
		return nil
	end
	if not best then
		best = R.Best(id, index, key) or false
		-- (Counted: look.Choose asks a few a turn.)
		ns.OTHERS.asked = ns.OTHERS.asked + 1
	end
	pass.bests[key] = best
	return best or nil
end
-- Shared helpers for GoalsOn to avoid per-call closures and temporary tables.
ACTS.goalsOwn, ACTS.goalStops = {}, {}
function ACTS.GoalSpot(map, pass, id, index)
	local key = "pin:" .. id .. ":" .. (index or 0)
	local best
	if pass then
		best = Chosen(pass, key, id, index, map)
	else
		best = R.Aimed(id, index) or R.Best(id, index, key)
	end
	if best and best.map == map then return best end
	local points = R.WhereOn(id, index, map)
	local count = #points
	if count == 0 then return nil end
	if count == 1 then
		local p = points[1]
		return { map = map, x = p.x, y = p.y, yards = W.Distance(map, p.x, p.y) }
	end
	key = "pin" .. map .. ":" .. id .. ":" .. (index or 0)
	local hold = W.Kept(key)
	local least, wx, wy, wyards
	best = nil
	for i = 1, count do
		local point = points[i]
		local yards = W.Distance(map, point.x, point.y)
		if not best or (yards and (not least or yards < least)) then best, least = point, yards or least end
		if hold and yards and hold.x == point.x and hold.y == point.y then wx, wy, wyards = point.x, point.y, yards end
	end
	if not best then return nil end
	local was = wx and hold or nil
	if was then was.map, was.yards = map, wyards end
	local pick = was ~= nil and best.x == wx and best.y == wy and was or { map = map, x = best.x, y = best.y, yards = least }
	return W.Steady(key, pick, was, PIN.goalArrive)
end
function ACTS.GoalPin(map, pass, stops, own, action, index)
	local best
	if pass then
		local key = map .. ":" .. action.id .. ":" .. (index or 0)
		best = pass.spots[key]
		if best == nil then
			best = ACTS.GoalSpot(map, pass, action.id, index) or false
			pass.spots[key] = best
		end
	else
		best = ACTS.GoalSpot(map, pass, action.id, index)
	end
	if not best then return false end
	local least = best.yards
	for _, stop in ipairs(own) do
		if (stop.x - best.x) ^ 2 + (stop.y - best.y) ^ 2 < PIN.goalNear ^ 2 then
			stop.objective = nil
			return true
		end
	end
	local stop = { kind = "goal", map = map, x = best.x, y = best.y, yards = least, actions = { action },
		objective = index, key = "goal" .. action.id .. ":" .. (index or 0) }
	stop.continent, stop.north, stop.west = W.ToWorld(map, best.x, best.y)
	stops[#stops + 1] = stop
	own[#own + 1] = stop
	return true
end

local function GoalsOn(map, marked, covered, pass)
	local stops = wipe(ACTS.goalStops)
	local own, Pin = ACTS.goalsOwn, ACTS.GoalPin
	for _, entry in ipairs(L.order) do
		local id = entry.id
		if not entry.complete and not entry.failed and not marked[id] and not covered["goal" .. id] then
			local action = ACTS.Get("goal", id, entry.title, entry.level)
			wipe(own)
			for index, goal in ipairs(L.Goals(id) or ns.LEGS.none) do
				if not goal.finished and goal.tokens and #goal.tokens > 0 then Pin(map, pass, stops, own, action, index) end
			end
			if #own == 0 then Pin(map, pass, stops, own, action, nil) end
		end
	end
	return stops
end

-- Pin frames

-- Hover and click behave the same on both maps, and the clicked pin is shared between them.
local Pick, Over   -- a pin was clicked; the mouse entered or left one
-- .pin: the pin under the mouse. .mini: it is a minimap pin. .hushed: its light was just clicked off
-- and stays off until the mouse leaves.
local over = {}
-- Spawn lights as each map last laid them out (LayMap, DrawMini):
--   map, mini: the clicked pin's stop on that map.
--   headed, miniHeaded: the leading stop there, lit unasked.
--   rest, width, height: the world map's other lights, and its layer's size.
-- (What comes and goes is false while it is off, never nil: a key given again after nil can grow the table anew.)
local look = { owed = false, late = false, zoning = false, open = false, litOn = false, map = false, mini = false, headed = false,
	miniHeaded = false }

local function Hints(pin)
	local stop = pin.stop
	local first = { "left", pin.picked and "Hide where to look" or "Show where to look" }
	-- (With quests to take, the click is their page too: Offer.lua.)
	if stop.kind ~= "zone" and ns.Offer and #ns.Offer.Quests(stop) > 0 then
		first[2] = pin.picked and "Hide the details" or "Show the details"
	end
	if stop.kind == "zone" then
		first[2] = pin.picked and "Hide quest givers" or "Show quest givers"
		return { first, { "right", ns.GoWords(stop) } }
	end
	-- (A step or an errand is taken as on the card: ns.TakeHint. A ride or your own place, the route goes by already.)
	local take = ns.TakeHint and ns.TakeHint(stop)
	if stop.kind == "errand" or stop.kind == "way" then return { take and { "right", take } or nil } end
	if stop.party then return { first } end
	if stop.kind == "guide" or stop.kind == "fly" then return { first, take and { "right", take } or nil } end
	-- (A right click on a pin acts at once, so the hint names the action, in the menus' words: ns.GoWords.)
	return { first, { "right", ns.GoWords(stop) } }
end

-- Shared pin script handlers to avoid allocating 3 closures per pooled pin.
function PIN.OnEnter(self)
	local stop = self.stop
	if not stop then return end
	-- Compute exact ground-walked yards on demand when hovered (Stands uses straight distance during lay).
	if stop.kind == "guide" and not stop.walkYards and stop.north and stop.continent == W.continent and W.Known() then
		stop.yards = W.WalkTo(stop.north, stop.west)
		stop.walkYards = true
	end
	self:SetHovered(true)
	Tips.ShowStop(self, stop, "RIGHT", Hints(self), self.minimap)
	Over(self, self.minimap)
	if not self.minimap then ns.RevealWay(stop) end
end
function PIN.OnLeave(self)
	self:SetHovered(false)
	Tips.Close(self)
	if over.pin == self then Over(nil, self.minimap) end
	if not self.minimap then ns.RevealWay(nil) end
end
function PIN.OnMouseUp(self, button)
	if not self.stop then return end
	if button == "LeftButton" then
		local on = Pick(self)
		if ns.CardHover and ns.CardHover.KeepPin then ns.CardHover.KeepPin(self, on) end
	elseif button == "RightButton" and not self.stop.party then
		local kind = self.stop.kind
		if kind == "guide" or kind == "errand" then
			if ns.TakeHint and ns.TakeHint(self.stop) then ns.TakeStop(self.stop) end
		elseif kind ~= "fly" and kind ~= "way" then
			R.Go(self.stop)
		end
	end
	if over.pin == self and self.stop then
		Tips.ShowStop(self, self.stop, "RIGHT", Hints(self), self.minimap)
	end
end

local function NewPin(parent, size, mini)
	local pin = ns.CreateMark(parent, size, true)
	pin:SetFlat(true)
	pin:SetPainted(PIN.Painted(mini))
	pin:SetMouseMotionEnabled(true)
	pin:SetMouseClickEnabled(true)
	pin.minimap = mini
	pin:SetScript("OnEnter", PIN.OnEnter)
	pin:SetScript("OnLeave", PIN.OnLeave)
	pin:SetScript("OnMouseUp", PIN.OnMouseUp)
	return pin
end

-- A pin pool. Pins are taken in order of importance; the first is on top.
-- Every pin rides off the pixel grid (mark:Loosen), as the trail beside it does.
local function Pool(parent, size, mini)
	local pool = { used = 0 }
	-- The pool's next pin, made: hidden until it is used.
	function pool:Make()
		local n = #self + 1
		local pin = NewPin(parent, size, mini)
		pin:Loosen()
		-- (rise: how far over its layer it stands. The layer's own level is another on another canvas.)
		pin.rise = 1 + math.max(0, PIN.levels - n)
		pin:SetFrameLevel(parent:GetFrameLevel() + pin.rise)
		self[n] = pin
		return pin
	end
	function pool:Next()
		self.used = self.used + 1
		local pin = self[self.used]
		if not pin then pin = self:Make() end
		return pin
	end
	function pool:Done()
		for i = self.used + 1, #self do
			local pin = self[i]
			pin:Hide()
			pin.stop = nil
			if pin.was then pin.was.shown = false end
			if over.pin == pin then over.pin = nil end
		end
		self.used = 0
	end
	return pool
end

-- Town services kept on the map
-- Each kind switched on in T.db.services gets a small mark (the minimap tracking icon) at every such
-- NPC or object on the shown map, on its own place. A click puts one on your route, or takes it off.

-- kind -> the label under the name; objects: the kind is objects, not people; file: the painted picture it wears
-- on both maps (the family's of that subject, Shy.Art: a kind's name is its subject), drawn to stand with the pins.
-- Which of the game's minimap tracking finds each is Shy.Art.TRACKING's.
local SERVICES = {
	inn = { what = "Innkeeper", file = "Home" }, flight = { what = "Flight master", file = "Flight" },
	repair = { what = "Repairs", file = "Repair" }, mail = { what = "Mailbox", objects = true, file = "Mail" },
	bank = { what = "Banker", file = "Bank" }, auction = { what = "Auctioneer", file = "Auction" },
	stable = { what = "Stable master", file = "Pet" }, trainer = { what = "Class trainer", file = "Train" },
	profession = { what = "Profession trainer", file = "Skill" },
	battle = { what = "Battlemaster", file = "Battle" },
	spirit = { what = "Spirit healer", file = "Spirit" },
	stone = { what = "Meeting stone", file = "Stone", objects = true },
	food = { what = "Food and drink", file = "Food" },
	reagents = { what = "Reagents", file = "Reagents" },
	poisons = { what = "Poisons", file = "Poisons" },
	ammo = { what = "Ammunition", file = "Ammo" },
	trade = { what = "Trade goods", file = "Trade" },
	-- (The finder's alone: not one to keep on the map.)
	bags = { what = "Bags", file = "Interface\\Icons\\INV_Misc_Bag_08" },
}
ns.SERVICES = { "inn", "flight", "repair", "mail", "bank", "auction", "stable", "trainer", "profession", "battle", "spirit",
	"stone", "food", "reagents", "poisons", "ammo", "trade" }
local SERVICE = {
	-- (A service's picture is a painted pin's: the glyph's square.)
	size = Shy.Maps.MARKER.map.glyph / ns.PAINT.fill,
	near = 120, -- one NPC's spots nearer than this (map units) are one: where they stand and wander
	-- Only those in view and `margin` views round it are laid (the window); a pan nearing its edge (`edge` views of
	-- it left) lays a new one round the view (LayServices).
	margin = 1,
	edge = 0.5,
}

-- The world map's service pins: every one made (1..n); at: service -> its pin; spare: pins out of use; l, r, t, b:
-- the window laid (shares of the map), for the layer's width and height.
local servicePins = { at = {}, spare = {}, l = 0, r = 0, t = 0, b = 0, width = false, height = false }
local services = {}          -- on the shown map: { kind, thing, x, y }
local pictures               -- kind -> its picture's file

local function Picture(kind)
	if not pictures then
		pictures = {}
		for name, service in pairs(SERVICES) do
			local file = service.file
			-- (The family's picture of the kind, Shy.Art; the finder's bags keep their icon.)
			pictures[name] = file and (file:find("\\", 1, true) and file or Shy.Art.File(name)) or nil
		end
	end
	return pictures[kind]
end
ns.ServicePicture = Picture

-- Cache enabled town services per map; list (map units) and shares (0..1) are populated lazily on demand.
local gathered = { by = {}, count = 0, KEEP = 16 }

SERVICE.told = {}
SERVICE.kept = {}
function SERVICE.Same()
	local on, was = T.db.services, gathered.on
	if not was or gathered.version ~= D.shopsVersion then return false end
	for _, kind in ipairs(ns.SERVICES) do
		if (on and on[kind] and true or false) ~= (was[kind] or false) then return false end
	end
	return true
end
function SERVICE.Kept(map)
	if not SERVICE.Same() then
		local on = T.db.services
		gathered.on = gathered.on or {}
		for _, kind in ipairs(ns.SERVICES) do gathered.on[kind] = on and on[kind] and true or false end
		gathered.version = D.shopsVersion
		wipe(gathered.by)
		gathered.count = 0
	end
	local kept = gathered.by[map]
	if not kept then
		if gathered.count >= gathered.KEEP then
			wipe(gathered.by)
			gathered.count = 0
		end
		kept = {}
		gathered.by[map], gathered.count = kept, gathered.count + 1
	end
	return kept
end
local function ServicesOn(map)
	local kept = SERVICE.Kept(map)
	if not kept.list then kept.list = SERVICE.Gather(map, T.db.services, {}) end
	return kept.list
end

-- Each kind's NPCs and objects by the map they stand on, in the order the shops know them: where.by[kind] = { ids = the
-- shops' list it is made from, at = the next of those to place, done, [map] = the ids there }. Each kind lists the whole
-- world's, and walking all of them for one map's few held that map's first frame. Made a few a frame ahead of need
-- (SetupMini), and again for a kind whose list the shops made anew (a vendor seen for the first time). (Class trainers
-- are few: each class's are asked of the shops as they are.)
SERVICE.where = { by = {}, maps = {}, TURN = 1.5 }
-- A kind's, made as the shops know it now; nil while it isn't.
function SERVICE.Made(kind)
	local made = SERVICE.where.by[kind]
	return made and made.done and made.ids == D.Town(kind) and made or nil
end
-- Made on from where it stopped, until where.TURN milliseconds have gone since `from`. True once all of it is made.
function SERVICE.Where(from)
	local where, maps = SERVICE.where, SERVICE.where.maps
	for _, kind in ipairs(ns.SERVICES) do
		local ids = kind ~= "trainer" and D.Town(kind)
		local made = where.by[kind]
		if ids and not (made and made.ids == ids) then
			made = { ids = ids, at = 1, done = false }
			where.by[kind] = made
		end
		local objects = SERVICES[kind].objects
		local of = objects and "o" or "n"
		while made and not made.done do
			local id = ids[made.at]
			if id == nil then
				made.done = true
			else
				made.at = made.at + 1
				wipe(maps)
				local _, rowChunk, rowFrom, rowTo = D.MapsOf(of, id, maps)
				for map in pairs(maps) do
					local on = made[map]
					if not on then
						on = {}
						made[map] = on
					end
					local n = #on
					on[n + 1], on[n + 2], on[n + 3], on[n + 4] = id, rowChunk or false, rowFrom or 0, rowTo or 0
				end
				if made.at % 8 == 0 and debugprofilestop() - from >= where.TURN then return false end
			end
		end
	end
	return true
end

-- Gather friendly NPCs/objects of enabled kinds on `map` into `list`.
-- Uses D.ThingOnMap to scan raw rows directly without parsing full NPC/object records or place tables.
SERVICE.pts = {}
function SERVICE.Gather(map, wanted, list, asShares)
	local kept, pts = SERVICE.kept, SERVICE.pts
	local near2 = SERVICE.near * SERVICE.near
	local mySide = L.Side()
	for _, kind in ipairs(ns.SERVICES) do
		if wanted and wanted[kind] then
			local ids, step
			if kind == "trainer" then
				local title = ns.Find and ns.Find.ClassTrainer and ns.Find.ClassTrainer()
				ids, step = title and D.Town(nil, title) or ns.LEGS.none, 1
			else
				local made = SERVICE.Made(kind)
				if made then
					ids, step = made[map] or ns.LEGS.none, 4
				else
					ids, step = D.Town(kind), 1
					if SERVICE.ahead then SERVICE.ahead:Wake() end
				end
			end
			local info = SERVICES[kind]
			local objects, what, pic = info.objects, info.what, asShares and Picture(kind) or nil
			local of = objects and "o" or "n"
			for idx = 1, #ids, step do
				local id = ids[idx]
				local name, side, title, np
				if step == 4 then
					name, side, title, np = D.ThingOnMap(of, id, map, pts, ids[idx + 1] or nil, ids[idx + 2], ids[idx + 3])
				else
					name, side, title, np = D.ThingOnMap(of, id, map, pts)
				end
				if name and (objects or side == "" or mySide == "" or side:find(mySide, 1, true) ~= nil) then
					local kn, brief = 0, nil
					for i = 1, np, 2 do
						local x, y = pts[i], pts[i + 1]
						local near = false
						for j = 1, kn - 1, 2 do
							if (kept[j] - x) ^ 2 + (kept[j + 1] - y) ^ 2 < near2 then
								near = true
								break
							end
						end
						if not near then
							kn = kn + 2
							kept[kn - 1], kept[kn] = x, y
							if asShares then
								list[#list + 1] = { kind = kind, name = name, what = title or what,
									x = x / UNITS, y = y / UNITS, picture = pic }
							else
								if not brief then brief = { name = name, title = title } end
								list[#list + 1] = { kind = kind, thing = brief, x = x, y = y }
							end
						end
					end
				end
			end
		end
	end
	return list
end

-- A service as told outside: { kind, name, what, x, y (shares), picture }.
function SERVICE.Shares(service)
	return { kind = service.kind, name = service.thing.name, what = service.thing.title or SERVICES[service.kind].what,
		x = service.x / UNITS, y = service.y / UNITS, picture = Picture(service.kind) }
end

-- Enabled services on `map` in share coordinates (0..1) for ShyMaps.
-- Filters shared record tables from ns.Places(map) so Places and Services do not duplicate per-NPC tables.
function ns.Services(map)
	local kept = SERVICE.Kept(map)
	if kept.shares then return kept.shares end
	local on = T.db.services
	local out = {}
	if on then
		for _, place in ipairs(ns.Places(map)) do
			if on[place.kind] then out[#out + 1] = place end
		end
	end
	kept.shares = out
	return out
end
if Shy.Memory then
	Shy.Memory.Cache("Quest pins: town services by map", function()
		wipe(gathered.by)
		gathered.count = 0
	end, function() return gathered.count end)
end

-- Every kind's places on a map, as ns.Services tells them, whichever the map shows.
SERVICE.every = { by = {}, count = 0, KEEP = 16, version = false, all = {} }
for _, kind in ipairs(ns.SERVICES) do SERVICE.every.all[kind] = true end
function SERVICE.every.Forget()
	local every = SERVICE.every
	wipe(every.by)
	every.count = 0
end
function ns.Places(map)
	local every = SERVICE.every
	if every.version ~= D.shopsVersion then
		every.Forget()
		every.version = D.shopsVersion
	end
	local kept = every.by[map]
	if kept then return kept end
	if every.count >= every.KEEP then every.Forget() end
	local out = SERVICE.Gather(map, every.all, {}, true)
	every.by[map], every.count = out, every.count + 1
	return out
end
if Shy.Memory then
	Shy.Memory.Cache("Quest pins: every kind's places", SERVICE.every.Forget, function() return SERVICE.every.count end)
end

-- The town service a stop stands at, of any kind, within PIN.same yards: { kind, name, what, x, y (shares of
-- map), picture, map, continent, north, west }, else nil. The one answer for every map, whichever kinds it shows.
-- Kept on the stop while the shops known stay the same.
function SERVICE.At(stop)
	local map = stop.map or W.map
	if not (map and stop.north) then return nil end
	if stop.serviceAt == D.shopsVersion and stop.serviceMap == map then return stop.atService or nil end
	local best, least = false, PIN.same
	for _, place in ipairs(ns.Places(map)) do
		if place.north == nil then
			place.map = map
			place.continent, place.north, place.west = W.ToWorld(map, place.x * UNITS, place.y * UNITS)
			place.north = place.north or false
		end
		if place.north and place.continent == stop.continent then
			local d = W.Between(stop.north, stop.west, place.north, place.west)
			if d < least then best, least = place, d end
		end
	end
	stop.serviceAt, stop.serviceMap, stop.atService = D.shopsVersion, map, best
	return best or nil
end
ns.ServiceAt = SERVICE.At

-- Whether `place` (SERVICE.At's) is the service on `map` at x, y (its units) of `kind`.
function SERVICE.Is(place, kind, map, x, y)
	return place.kind == kind and place.map == map and math.abs(place.x * UNITS - x) < 1 and math.abs(place.y * UNITS - y) < 1
end

-- What a numbered stop's badge shows (mark:SetBadge), on the card and both maps alike: what the stop is for
-- (ns.StopSign), as the card says it. At a town service, its picture where the stop says nothing of its own (a place
-- you were sent, a search's find) or says the same thing (a flight to learn at the flight master). Returns sign, tone,
-- subject (one of sign and subject), and the service it stands at.
local BADGE = {
	bare = { way = true, found = true },
	-- (A stop's sign and the town services that are the same thing.)
	same = { flight = { flight = true }, fly = { flight = true }, home = { inn = true }, train = { trainer = true },
		skill = { profession = true }, pet = { stable = true }, bank = { bank = true }, mail = { mail = true },
		buy = { food = true, reagents = true, poisons = true, ammo = true, trade = true }, sell = { repair = true } },
}
function ns.StopBadge(stop)
	local sign, tone = ns.StopSign(stop)
	local service = SERVICE.At(stop)
	local kind = service and service.kind
	if kind and Shy.Art.File(kind) and (not sign or BADGE.bare[sign] or (BADGE.same[sign] and BADGE.same[sign][kind])) then
		return nil, nil, kind, service
	end
	return sign, tone, nil, service
end

-- The service's stop on your route, if it has one.
local function ServiceStop(service)
	return ns.Plan and ns.Plan.Has(service.map, service.x, service.y)
end

local function ServiceTip(pin)
	local service = pin.service
	if not service then return end
	local hints = ns.Plan and { { "left", ServiceStop(service) and ns.SAY.untake or ns.SAY.take } } or nil
	UI.Tip(pin, service.thing.name, service.thing.title or SERVICES[service.kind].what,
		{ side = "RIGHT", note = W.Yards(W.Distance(service.map, service.x, service.y)), hints = hints })
end

function SERVICE.OnLeave(self)
	UI.TipHide(self)
end
function SERVICE.OnMouseUp(self)
	local service = self.service
	if not (service and ns.Plan) then return end
	local at = ServiceStop(service)
	if at then
		ns.Plan.Remove(at)
	else
		ns.Plan.Go({ map = service.map, x = service.x, y = service.y, title = service.thing.name,
			where = service.thing.title or SERVICES[service.kind].what })
	end
	ServiceTip(self)
end

-- The world map's next service pin, made on `parent` the first time.
local function ServicePin(parent)
	local pool = servicePins
	local pin = table.remove(pool.spare)
	if not pin then
		pin = CreateFrame("Frame", nil, parent)
		pin:SetSize(SERVICE.size, SERVICE.size)
		pin:SetFrameLevel(parent:GetFrameLevel())
		pin.picture = pin:CreateTexture(nil, "ARTWORK")
		pin.picture:SetAllPoints()
		pin:SetMouseMotionEnabled(true)
		pin:SetMouseClickEnabled(true)
		pin:SetScript("OnEnter", ServiceTip)
		pin:SetScript("OnLeave", SERVICE.OnLeave)
		pin:SetScript("OnMouseUp", SERVICE.OnMouseUp)
		pool[#pool + 1] = pin
	end
	return pin
end

-- A service's pin given back: out of the window, under a pin of ours, or its kind switched off.
local function ReleaseService(service)
	local pool = servicePins
	local pin = pool.at[service]
	pool.at[service] = nil
	pin:Hide()
	pin.service = nil
	pool.spare[#pool.spare + 1] = pin
end

-- World map

local layer, mapPins, note
local lines = { used = 0 }   -- dashed path lines, in pairs: a dark line under a light one
-- Contents of the shown map: gathered when the map or route changes (DrawMap), laid out on each zoom (LayMap).
local shownMap
local steps = {}             -- the route ahead (Ahead): { stop } or { view }
local wayPlaces, wayWalk = {}, {}   -- its numbered places with their (x, y) on this map, and the legs between them (TheWay)
local others = {}            -- quest givers, turn-ins and zones: { stop, x, y, kind, count }
local theirs = {}            -- positions of the default quest markers: { x, y }
local theirMarks = {}        -- quests the game marks here, by ID
local picked                 -- key of the clicked pin
local found                  -- a search result shown in place of a pin's stop (ns.ShowOnMap)

-- A world position on the shown map (a continent, or an overlapping zone), as fractions; nil for one on
-- another continent, whose yards would land anywhere on this one. loose: past the map's edges too (a
-- route place beyond a zone, which its legs in and out still reach).
-- (Shy.Maps.ToMap: worked out where the game has borne the map out, asked of it elsewhere.)
local function WorldOnMap(map, continent, north, west, loose)
	if not continent or not map then return nil end
	local frame = Shy.MapFrame(map)
	if frame and frame[1] ~= continent then return nil end
	local x, y = Shy.Maps.ToMap(map, continent, north, west)
	if not x then return nil end
	if loose then return x, y end
	-- (In sight: on the map, or as far past its edges as what draws it may show, Maps.Beyond. Held to the
	-- map's own edges, a boat's arc and the walk on from where it lands went out in the middle of the window.)
	local maps = Shy.Maps
	local past = maps and maps.Beyond and maps.Beyond() or 0
	if x > 0.02 - past and x < 0.98 + past and y > 0.02 - past and y < 0.98 + past then return x, y end
end
ns.WorldOnMap = WorldOnMap

local function OnMap(map, zone)
	return WorldOnMap(map, W.ToWorld(zone.map, zone.hub.x, zone.hub.y))
end

-- A map's kind and the map it lies in (Shy.MapInfo: the game's table, asked once a map).
local function MapKind(map)
	local info = Shy.MapInfo(map)
	if not info then return nil end
	return info.mapType, info.parentMapID
end

-- A continent, world or cosmic map.
local function Wide(map)
	local info = Shy.MapInfo(map)
	local kind = info and info.mapType
	return kind == Enum.UIMapType.Continent or kind == Enum.UIMapType.World or kind == Enum.UIMapType.Cosmic
end

-- A pair of regions from a pool, created on demand.
local function Pair(pool, make)
	pool.used = pool.used + 1
	local pair = pool[pool.used]
	if not pair then
		pair = { make(0), make(1) }
		pool[pool.used] = pair
	end
	if pool.used > (pool.shown or 0) then
		pair[1]:Show()
		pair[2]:Show()
	end
	return pair[1], pair[2]
end

-- Hide what a pool no longer uses. pool.shown: how many of its entries were in use the last time, so
-- a pool laid again every frame hides only what was showing.
local function HideRest(pool)
	for i = pool.used + 1, pool.shown or #pool do
		for _, region in ipairs(pool[i]) do region:Hide() end
	end
	pool.shown = pool.used
end

-- A dashed line between two points in canvas units: Media\Dash (soft edges and ends) tiled by the
-- line's on-screen length, in the trail's light (or `color`) over a dark shadow. strength: 1 down to LEG.way,
-- thinner and fainter as it falls.
local DASHES = {
	art = ns.MEDIA .. "Dash",
	period = 14,  -- screen pixels per dash and gap
}
function DASHES.Lay(line, ax, ay, bx, by, tiles)
	if line._ax ~= ax or line._ay ~= ay or line._bx ~= bx or line._by ~= by then
		line._ax, line._ay, line._bx, line._by = ax, ay, bx, by
		line:SetStartPoint("TOPLEFT", layer, ax, -ay)
		line:SetEndPoint("TOPLEFT", layer, bx, -by)
	end
	if not line._textured then
		line._textured = true
		line:SetTexture(DASHES.art, "REPEAT", "CLAMP")
	end
	if line._tiles ~= tiles then
		line._tiles = tiles
		line:SetTexCoord(0, tiles, 0, 1)
	end
end
-- (A line of the layer's: made once for the pool's pair, a shadow under its light.)
function DASHES.Make(sub)
	return layer:CreateLine(nil, "ARTWORK", nil, sub)
end
local function Draw(shadow, light, ax, ay, bx, by, canvas, strength, color)
	local tiles = math.max(1, math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) * canvas / DASHES.period)
	DASHES.Lay(shadow, ax, ay, bx, by, tiles)
	DASHES.Lay(light, ax, ay, bx, by, tiles)
	local sAlpha = 0.30 + 0.35 * strength
	if shadow._alpha ~= sAlpha then
		shadow._alpha = sAlpha
		shadow:SetVertexColor(0, 0, 0, sAlpha)
	end
	local sThick = (4 + 3 * strength) / canvas
	if shadow._thick ~= sThick then
		shadow._thick = sThick
		shadow:SetThickness(sThick)
	end
	local tint = color or Shy.Maps.LIGHT
	local lAlpha = 0.45 + 0.55 * strength
	if light._tint ~= tint or light._alpha ~= lAlpha then
		light._tint, light._alpha = tint, lAlpha
		UI.Tint(light, tint, lAlpha)
	end
	local lThick = (2 + 1.5 * strength) / canvas
	if light._thick ~= lThick then
		light._thick = lThick
		light:SetThickness(lThick)
	end
end

-- pool: the lines it is one of (default: `lines`).
local function Stroke(ax, ay, bx, by, canvas, strength, pool, color)
	local shadow, light = Pair(pool or lines, DASHES.Make)
	Draw(shadow, light, ax, ay, bx, by, canvas, strength, color)
end

-- Route lines
-- A leg is one stroke bowed to the right of its direction (so out-and-back legs never share a line),
-- wide and bright at its start, fine at its end. Both maps draw the trail from the player to the leading
-- place: a ribbon along the way to walk, in the theme's accent in a crisp dark case, with a comet running
-- along it. The world map draws the route's next few legs (LEGS.ahead), quiet, later ones finer and
-- fainter; the minimap only a lead from each place. Hovering a pin or a card row, or clicking a pin, lights
-- the whole route to that place on the world map: its legs broader and glowing, never as bright as the trail.
--
-- The pens, strokes, ribbon and gleam are ShyCore's (Shy.Maps), as every addon that draws on the maps
-- has them. (Missing until the game is restarted after ShyCore gained them: ns.SetupPins draws nothing.)
local Maps = Shy.Maps or {}
local Pen, Begin, Finish, Segment = Maps.Pen, Maps.Begin, Maps.Finish, Maps.Segment

-- The legs' look and their ways over the ground (Legs over the ground, below). On the addon's table, as
-- ns.VOYAGE: this file has no local to spare.
-- A leg is a fine line in the color of what it leads to, on a soft shadow, even from end to end and with
-- no glow round it; lit (its route hovered or clicked), broader, full strength and glowing, a little
-- finer where it arrives. The trail outshines both.
--   near, far: a standing leg's alpha at its start, the next leg's and the last's.
--   wide, later: a standing leg's thickness, and how much finer the last is.
--   lit: a lit leg's extra thickness; fine: its thickness where it arrives, less that; glow: its halo,
--   times a plain stroke's.
--   stub: screen pixels; a point of a leg's way this near either of its ends is left out (LEGS.Draw).
--   bend: screen pixels; a leg's way is drawn with as few points as keep it within this of itself, so
--   a map zoomed out has few lines to carry when it pans.
--   close: yards; places nearer than this are joined by a bow.
--   reach: screen pixels; a line is under the mouse this near its edge.
--   round: screen pixels; a way's turn is rounded off this far either side of it. arc: radians; the most
--   of a turn one piece of its curve takes.
--   loose: how many times too broad or too fine on screen the map's lines may be and wait `settle` seconds
--   of a zoom's rest to be laid as they should be; further off, `pause` seconds. Nothing is laid while a zoom
--   moves: the pins hang from their places meanwhile (LayMap).
--   budget: milliseconds of a frame spent laying legs; the rest are laid in the frames after (LayLegs).
--   again: seconds before a leg not found within reach is asked again (Path).
--   ahead: the legs that stand on the world map, the route's first with a line on it. (A leg is hundreds
--   of pieces for the game to show at every opening and to draw at every frame: a long route's were most
--   of both.)
ns.LEGS = { reach = 6, near = 0.92, far = 0.62, wide = 3.6, fine = 2.4, later = 1.2, lit = 1.2, glow = 1.8, bend = 0.8, close = 30,
	round = 8, arc = 0.2, loose = 2, settle = 0.5, pause = 0.15, budget = 4, ahead = 3, stub = 2, again = 30,
	-- (ride: yards, straight, from which a leg is asked of the journey, which may ride: Path. Nearer, nothing
	-- that is ridden beats the walk.)
	ride = 1000,
	-- (floorsAt: yards of ground to a unit of screen at which a leg's beginning is found floor by floor: a city's
	-- map, or a zone's zoomed in. A zone's whole map is twice that and more: LEGS.floors.)
	floorsAt = 2.5,
	-- (afar: on a continent's map a zone's ground is lit only while the zone is at least this share of the
	-- window across: Near, Shade.)
	afar = 0.45,
	-- (ways: far legs' journeys; walks: ways over the ground, a leg's or a piece's of one that rides. most: records
	-- each holds. LEGS.Record.)
	ways = { n = 0 }, walks = { n = 0 }, most = 80,
	x = {}, y = {}, depth = {}, keep = {}, stack = {}, line = { x = {}, y = {}, depth = {} },
	fromPlace = {},
	pens = {}, heard = {}, asks = {} }

-- A leg's color: that of what the place it leads to is for (ns.StopColor), so the route reads as the kinds
-- of thing done along it; the explorer's ice blue where it only goes somewhere.
function ns.LEGS.Color(stop)
	return stop and ns.StopColor(stop) or ns.ToneColor(nil)
end

-- A leg from a to b: a quadratic curve built from short straight pieces, tapering from `wide` to `fine`.
--   strength: alpha at the start. upto: share of the leg drawn (a lead is its start only).
--   fade: alpha at the end, relative to the start. color: the trail's light for none.
local function Flow(pen, ax, ay, bx, by, strength, wide, fine, upto, fade, color)
	local dx, dy = bx - ax, by - ay
	local turn = pen.down and 1 or -1
	local cx, cy = (ax + bx) / 2 - dy * LEG.bow * turn, (ay + by) / 2 + dx * LEG.bow * turn
	local pieces = math.max(4, math.min(16, math.ceil(math.sqrt(dx * dx + dy * dy) * upto / (9 * pen.unit))))
	local lx, ly = ax, ay
	for i = 1, pieces do
		local t = i / pieces * upto
		local u = 1 - t
		local x, y = u * u * ax + 2 * u * t * cx + t * t * bx, u * u * ay + 2 * u * t * cy + t * t * by
		local along = (i - 0.5) / pieces
		Segment(pen, lx, ly, x, y, wide + (fine - wide) * along, strength * (1 + (fade - 1) * along), color)
		lx, ly = x, y
	end
end

-- Smooth a ground way with Douglas-Peucker and rounded corners.
-- Self-contained (no external helpers or tables) and reuses scratch arrays on `path`.
-- bare: omit first/fall/water tables (used by world-map legs that only read north, west, depth).
local function Smoothed(path, way, toNorth, toWest, bare)
	if path.way == way then return path end
	path.way = way
	local first = not bare and (path.first or {}) or nil
	local depth = path.depth or {}
	local fall = not bare and (path.fall or {}) or nil
	local water = not bare and (path.water or {}) or nil
	path.depth = depth
	if not bare then path.first, path.fall, path.water = first, fall, water end
	local levels = way.look
	-- (A jump down off an edge is drawn as a slowed fall is: Shy.Way.Jumps.)
	local drop = way.drop
	local jump = Shy and Shy.Way.Jumps and Shy.Way.Jumps(way)
	if jump then
		local both = path.dropped or {}
		path.dropped = both
		wipe(both)
		for i in pairs(jump) do both[i] = true end
		for i in pairs(drop or both) do both[i] = true end
		drop = both
	end
	if not bare then fall[1], water[1] = 0, 0 end
	local count, n = way.n, 1
	if way.cut then toNorth, toWest = way[count * 3 - 2], way[count * 3 - 1] end
	local wiggle = way.close and TURN.closeWiggle or TURN.wiggle
	local turn = way.close and TURN.closeRound or TURN.round
	local keep = TURN._keep
	if not keep then keep = {}; TURN._keep = keep end
	local stack = TURN._stack
	if not stack then stack = {}; TURN._stack = stack end
	for i = 1, count do keep[i] = i == 1 or i == count or (drop ~= nil and drop[i] ~= nil) end
	for i = 2, count do
		local lv, plv = levels and levels[i], levels and levels[i - 1]
		local d1 = lv == 1 and -1 or lv == 2 and 1 or 0
		local d0 = plv == 1 and -1 or plv == 2 and 1 or 0
		local s1, s0 = way[i * 3], way[(i - 1) * 3]
		local w1 = s1 ~= nil and s1 ~= false and s1 ~= 0
		local w0 = s0 ~= nil and s0 ~= false and s0 ~= 0
		if d1 ~= d0 or w1 ~= w0 or (keep[i] and drop and drop[i]) then
			keep[i - 1], keep[i] = true, true
		end
	end
	local top, last = 0, 1
	for i = 2, count do
		if keep[i] then
			stack[top + 1], stack[top + 2] = last, i
			top, last = top + 2, i
		end
	end
	local fine = way.fine
	local most, fineMost = wiggle * wiggle, TURN.closeWiggle * TURN.closeWiggle
	while top > 0 do
		local a, b = stack[top - 1], stack[top]
		top = top - 2
		local an, aw = a == count and toNorth or way[a * 3 - 2], a == count and toWest or way[a * 3 - 1]
		local bn, bw = b == count and toNorth or way[b * 3 - 2], b == count and toWest or way[b * 3 - 1]
		local dn, dw = bn - an, bw - aw
		local span = dn * dn + dw * dw
		local far, at = 0, nil
		for i = a + 1, b - 1 do
			local pn, pw = way[i * 3 - 2] - an, way[i * 3 - 1] - aw
			local off = span > 0 and (pn * dw - pw * dn) ^ 2 / span or pn * pn + pw * pw
			off = off - (fine and fine[i] and fineMost or most)
			if off > far then far, at = off, i end
		end
		if at then
			keep[at] = true
			stack[top + 1], stack[top + 2], stack[top + 3], stack[top + 4] = a, at, at, b
			top = top + 4
		end
	end
	path.north[1], path.west[1] = way[1], way[2]
	if first then first[1] = 1 end
	local lv1 = levels and levels[1]
	depth[1] = lv1 == 1 and -1 or lv1 == 2 and 1 or 0
	local steps, prior = TURN.steps, 1
	for i = 2, count - 1 do
		if first then first[i] = n + 1 end
		if keep[i] then
			local beyond = i + 1
			while not keep[beyond] do beyond = beyond + 1 end
			local fromNorth, fromWest = prior == count and toNorth or way[prior * 3 - 2], prior == count and toWest or way[prior * 3 - 1]
			local north, west = way[i * 3 - 2], way[i * 3 - 1]
			local toN, toW = beyond == count and toNorth or way[beyond * 3 - 2], beyond == count and toWest or way[beyond * 3 - 1]
			prior = i
			local before = math.sqrt((fromNorth - north) ^ 2 + (fromWest - west) ^ 2)
			local after = math.sqrt((toN - north) ^ 2 + (toW - west) ^ 2)
			if before > 0 and after > 0 then
				local round = (fine and fine[i]) and TURN.closeRound or turn
				local a, b = math.min(0.5, round / before), math.min(0.5, round / after)
				local an, aw = north + (fromNorth - north) * a, west + (fromWest - west) * a
				local bn, bw = north + (toN - north) * b, west + (toW - west) * b
				local inFall, inWater, outFall, outWater
				if not bare then
					local sp, sc = way[(i - 1) * 3], way[i * 3]
					local wp = sp ~= nil and sp ~= false and sp ~= 0
					local wc = sc ~= nil and sc ~= false and sc ~= 0
					inFall = (drop and drop[i]) and 1 or 0
					inWater = (wp and wc) and 1 or (wp or wc) and 0.5 or 0
					if i + 1 <= count then
						local sn = way[(i + 1) * 3]
						local wn = sn ~= nil and sn ~= false and sn ~= 0
						outFall = (drop and drop[i + 1]) and 1 or 0
						outWater = (wc and wn) and 1 or (wc or wn) and 0.5 or 0
					else
						outFall, outWater = 0, 0
					end
				end
				local lvi = levels and levels[i]
				local d = lvi == 1 and -1 or lvi == 2 and 1 or 0
				for step = 0, steps do
					local t = step / steps
					local u = 1 - t
					n = n + 1
					path.north[n], path.west[n] = u * u * an + 2 * u * t * north + t * t * bn, u * u * aw + 2 * u * t * west + t * t * bw
					depth[n] = d
					if not bare then
						local share = step == 0 and 0 or (step - 0.5) / steps
						fall[n], water[n] = inFall + (outFall - inFall) * share, inWater + (outWater - inWater) * share
					end
				end
			end
		end
	end
	n = n + 1
	path.north[n], path.west[n] = toNorth, toWest
	local lvc = levels and levels[count]
	depth[n] = lvc == 1 and -1 or lvc == 2 and 1 or 0
	if not bare then
		if count >= 2 then
			local sp, sc = way[(count - 1) * 3], way[count * 3]
			local wp = sp ~= nil and sp ~= false and sp ~= 0
			local wc = sc ~= nil and sc ~= false and sc ~= 0
			fall[n] = (drop and drop[count]) and 1 or 0
			water[n] = (wp and wc) and 1 or (wp or wc) and 0.5 or 0
		else
			fall[n], water[n] = 0, 0
		end
		first[count] = n
	end
	for i = n + 1, #path.north do
		path.north[i], path.west[i], depth[i] = nil, nil, nil
		if not bare then fall[i], water[i] = nil, nil end
	end
	if first then
		for i = count + 1, #first do first[i] = nil end
	end
	path.n = n
	return path
end

-- The first of a path's points still ahead of a player who is walking toward the way's point `at`
-- (W.Way). That point's turn begins a little before it: of the points up to the turn's middle, those
-- the player has already passed (along the stretch they are on) are left out. Nothing beyond is ever
-- left out: where a way doubles back, what comes after the turn lies "behind" by any other measure,
-- and the turn would be drawn as a line straight across it.
local function Onward(path, at, north, west)
	local way = path.way
	local index = path.first[at] or path.n
	local dn, dw = way[at * 3 - 2] - way[at * 3 - 5], way[at * 3 - 1] - way[at * 3 - 4]
	local middle = math.min(index + 2, (path.first[at + 1] or path.n) - 1, path.n)
	while index < middle and (path.north[index] - north) * dn + (path.west[index] - west) * dw < 0 do
		index = index + 1
	end
	return index
end

-- A trail's points on the screen, in its pen's units: filled anew for each trail laid. xs.depth[i]: the
-- level point i is on (Segment's depth; none: the ground).
local xs, ys = { depth = {}, fall = {}, water = {} }, {}

-- Cuts `head` off the start of the trail's first `count` points and `tail` off its end (Shy.Maps.Trim).
local function Trim(count, head, tail)
	return Maps.Trim(xs, ys, count, head, tail)
end

-- The ribbon through the trail's first `count` points (Shy.Maps.Ribbon).
local function Ribbon(pen, count, color)
	Maps.Ribbon(pen, xs, ys, count, color)
end

-- Legs over the ground
-- On the world map a leg follows the way over the ground between its two places, as the trail does:
-- round the hill, over the bridge. A route's places stand still, so each leg's way is asked of the
-- ground once and kept (smoothed as the trail's is, and where it lies on the shown map); only the trail
-- moves with the player. Until the ground knows the way (or where it knows none) the leg is a bow.
-- ns.LEGS.walks: a walk's record, { kept = { path (Smoothed), map, x = {}, y = {} (fractions of it) } or false (none
-- known), retry = when one not found within reach is asked again }. ns.LEGS.ways: a far leg's record, { rides = its
-- journey's pieces, ready } or { walked = true } (the journey walks it: its walk is one of LEGS.walks).

-- The legs as last laid, in route order, for the map's status (Ways.lua): { n, [i] = { stop, number,
-- state } }, state "working" (its way being worked out: a bow meanwhile), "ground" (along it), "far" (too
-- long a walk to work out now: a bow, asked again in a moment, not waited on) or "none" (the ground knows
-- none: a bow). LEGS.leg: the one being laid, which Path tells its state.
ns.LEGS.status = { n = 0 }
ns.LEGS.none = {}            -- a walk of no legs: the route's lines stood down (LayMap)

-- The way from place a to place b ({ continent, north, west }) as a leg is drawn: its kept way over the
-- ground; or nil and the pieces of its journey, where it rides (LEGS.Pieces); or nil. Then how it stands:
-- "ground", "ride", "none" (the ground knows no way: a bow), "far" (too long to work out now: a bow, asked
-- again in a moment), "working" (being worked out) or "held" (not begun: another is being worked out).
-- One question a leg. A far one (LEGS.ride yards, straight) is asked of the journey: the walk to a ride, the
-- ride, the walk on, each walk then one of these in its turn. The walk all the way is only worked out where
-- the journey says it is the way. (It was worked out first, the swim round the coast from Ironforge to
-- Stormwind's docks, then its journey, and the line changed under you twice.) A near one is its walk.
-- One at a time, each drawn once. While a way is being worked out the next is not begun (LEGS.hold, for one
-- laying of the legs), and nothing is drawn of a leg until it is known whole: a leg that rides, once every
-- walk of it is. (Drawn as they came in, the lines were laid again and again.) Sets ways.waiting meanwhile.
-- The ground has no news for a way's beginning found floor by floor, so each leg waits to be told of its own
-- (LEGS.Heard).
-- Its beginning is found floor by floor only where the map shows the ground that closely (LEGS.floors: a
-- city's halls and stairs); else over the ground's nodes alone, a tenth of the work. One kept so is asked
-- again once the map shows more, and stands as it is until that is known.
-- Each is asked as the way led along, as the trail is (Shy.Way's `lead`): your route's next places are walked
-- next, and a search everyone else's asking has worn out is begun anew for them rather than answered "far". A
-- leg not found within reach is no leg without a way: it is kept as unknown for LEGS.again seconds and asked
-- again then (Retry), the map laid again for it.
function ns.LEGS.Path(a, b)
	local LEGS, terrain = ns.LEGS, Shy.Way
	if not (a.north and b.north and a.continent and a.continent == b.continent) then return nil end
	local straight = W.Between(a.north, a.west, b.north, b.west)
	if straight < LEGS.close then return nil end
	-- (A walk of a leg that rides tells the leg only that it is still worked out: the leg's state is the ride's.)
	local leg, piece = LEGS.leg, LEGS.riding
	local own = not piece and leg or nil
	-- A walk of a leg that rides, or a near leg: a walk. (A walk is only ever read from LEGS.walks: one with the
	-- ends of the leg it belongs to, or of another leg, never reads that leg's journey.)
	if piece or straight < LEGS.ride or not (terrain.Journey and terrain.Place) then return LEGS.Walk(a, b, own, leg) end
	local rec = LEGS.Record(LEGS.ways, a, b)
	if rec.walked then
		-- (Its walk was out of the ground's reach, and is due to be asked again: so is the journey, which may ride now.)
		local retry = LEGS.Record(LEGS.walks, a, b).retry
		if not retry or GetTime() < retry then return LEGS.Walk(a, b, own, leg) end
		rec.walked = nil
	end
	if not rec.rides then
		if LEGS.hold and LEGS.hold ~= rec then
			-- Another is being worked out: this one isn't begun.
			if own then own.state = "held" end
			return nil, nil, "held"
		end
		-- (Asked already in this laying, and still being worked out: not asked twice.)
		local going
		if LEGS.hold ~= rec then
			LEGS.asks.done = LEGS.Heard(rec)
			LEGS.fromPlace.up = a.up
			local journey
			journey, going = terrain.Journey(terrain.Place(a.continent, a.north, a.west, LEGS.fromPlace),
				terrain.Place(b.continent, b.north, b.west), LEGS.asks)
			if going ~= "working" then
				LEGS.heard[rec] = nil
				-- (A ride on it, or a long walk by stops: drawn piece by piece, each a walk the ground finds quickly.)
				for i = 1, journey and journey.n or 0 do
					if journey[i].by ~= "walk" or journey[i].via or journey.n > 1 then
						rec.rides = LEGS.Pieces(journey)
						break
					end
				end
				-- (The journey walks it, or knows no way: its walk is the leg.)
				if not rec.rides then
					rec.walked = true
					return LEGS.Walk(a, b, own, leg)
				end
			end
		end
		if not rec.rides then
			LEGS.ways.waiting, LEGS.hold = true, LEGS.laying and rec or nil
			if leg then leg.state = "working" end
			return nil, nil, "working"
		end
	end
	-- (Whole once each of its walks is known: asked in their turn, one at a time.)
	if not rec.ready then
		local ready = true
		LEGS.riding = true
		for i = 1, rec.rides.n do
			local part = rec.rides[i]
			if part.by == "walk" then
				local _, _, how = LEGS.Path(part.a, part.b)
				if how == "working" or how == "held" then
					ready = false
					break
				end
			end
		end
		LEGS.riding = piece
		if not ready then
			if own then own.state = "working" end
			return nil, nil, "working"
		end
		rec.ready = true
	end
	if own then own.state = "ride" end
	return nil, rec.rides, "ride"
end

-- The record of the way from place a to place b in `store` (LEGS.ways or LEGS.walks), made empty where there is
-- none. Found by both ends' whole yards as numbers (both on one continent: Path), so finding one builds nothing.
-- A store holds LEGS.most records; one full is let go whole.
function ns.LEGS.Record(store, a, b)
	local floor = math.floor
	-- (Yards from -32768 to 32767 each, a continent under 2^20: exact as a number.)
	local from = (a.continent * 65536 + floor(a.north) + 32768) * 65536 + floor(a.west) + 32768
	local to = (floor(b.north) + 32768) * 65536 + floor(b.west) + 32768
	local row = store[from]
	local rec = row and row[to]
	if rec then return rec end
	if store.n >= ns.LEGS.most then
		local waiting = store.waiting
		wipe(store)
		store.n, store.waiting, row = 0, waiting, nil
	end
	if not row then
		row = {}
		store[from] = row
	end
	rec = {}
	row[to], store.n = rec, store.n + 1
	return rec
end

-- Every leg's journey and walk forgotten: each is asked again as it is next drawn.
function ns.LEGS.Forget()
	local LEGS = ns.LEGS
	wipe(LEGS.ways)
	wipe(LEGS.walks)
	LEGS.ways.n, LEGS.walks.n = 0, 0
end
if Shy.Memory then
	Shy.Memory.Cache("Quest pins: the legs' ways and journeys", ns.LEGS.Forget, function()
		return ns.LEGS.ways.n + ns.LEGS.walks.n
	end)
end

-- A walk over the ground from a to b, as Path answers: its kept way, nil, how it stands. own: the leg whose state
-- this is (none for a walk of a leg that rides); leg: the one being laid, told while it is worked out.
function ns.LEGS.Walk(a, b, own, leg)
	local LEGS, terrain = ns.LEGS, Shy.Way
	local rec = LEGS.Record(LEGS.walks, a, b)
	if rec.retry then
		if GetTime() < rec.retry then
			if own then own.state = "far" end
			return nil, nil, "far"
		end
		rec.retry = nil
	end
	local kept = rec.kept
	-- (Kept over the nodes alone, and the map shows more now: asked again, and it stands meanwhile.)
	local stands
	if kept and kept.coarse and LEGS.floors then stands, kept = kept, nil end
	local waits
	if kept == nil and LEGS.hold and LEGS.hold ~= rec then
		-- Another is being worked out: this one isn't begun.
		if not stands then
			if own then own.state = "held" end
			return nil, nil, "held"
		end
		kept = stands
	elseif kept == nil then
		if LEGS.hold == rec then
			-- (Asked already in this laying, and still being worked out: not asked twice.)
			waits = true
		else
			local fine = LEGS.floors == true
			local way, state = terrain.AskWay(a.continent, a.north, a.west, b.north, b.west, nil, nil, fine or "nodes", nil, LEGS.Heard(rec))
			if state == "working" then
				waits = true
			else
				LEGS.heard[rec] = nil
				if not way and state == "far" then
					rec.retry = GetTime() + LEGS.again
					-- (Not being worked out: the map's plate doesn't wait on it, or it would turn for as long as the leg
					-- stays out of the ground's reach.)
					if own then own.state = "far" end
					LEGS.Retry()
					return nil, nil, "far"
				end
				kept = way and way.n >= 2 and { path = Smoothed({ north = {}, west = {} }, way, b.north, b.west, true), x = {}, y = {} } or false
				if kept then
					kept.path.way = nil
					kept.coarse = not fine or nil
				end
			end
		end
		if waits then
			LEGS.ways.waiting, LEGS.hold = true, LEGS.laying and rec or nil
			if leg then leg.state = "working" end
			if not stands then return nil, nil, "working" end
			kept = stands
		else
			rec.kept = kept
		end
	end
	local state = waits and "working" or kept and "ground" or "none"
	if own then own.state = state end
	if not kept then return nil, nil, state end
	if kept.map ~= shownMap then
		kept.map = shownMap
		local path = kept.path
		Maps.LineToMap(shownMap, a.continent, path.north, path.west, path.n, kept.x, kept.y)
	end
	return kept, nil, state
end

-- How many legs stand: one fewer than the steps the map draws the way to (the setting "Steps drawn ahead",
-- T.db.mapSteps: the trail leads to the first, a leg to each after it). Read at login and when it is set.
function ns.LEGS.Steps()
	ns.LEGS.ahead = math.max(1, (T.db.mapSteps or 3) - 1)
end

-- What the ground calls once the way a record (LEGS.Record) waits on is known (Shy.Way.AskWay's `done`): the legs
-- are laid again in the map's next frame, once however many came in. One a record, made once: the ground keeps a
-- function waiting for one way only. LEGS.heard holds those still waited on.
function ns.LEGS.Heard(rec)
	local LEGS = ns.LEGS
	local heard = rec.heard
	if not heard then
		heard = function()
			LEGS.heard[rec] = nil
			LEGS.more = LEGS.more or GetTime()
			look.Wake()
		end
		rec.heard = heard
	end
	LEGS.heard[rec] = heard
	return heard
end

-- A journey as the pieces a leg is drawn from: { n, [i] = { by, a, b (places: continent, north, west, up),
-- flight (a flight's, as the pin VOYAGE.Flown asks for), sign (a crossing's, for its color), seconds } }, with the
-- journey's seconds. A walk by stops (part.via) is a piece from each to the next, as the journey reckoned it.
function ns.LEGS.AddPiece(out, by, from, to, seconds)
	local piece = { by = by, seconds = seconds,
		a = { continent = from.world, north = from.north, west = from.west, up = from.up },
		b = { continent = to.world, north = to.north, west = to.west, up = to.up } }
	out.n = out.n + 1
	out[out.n] = piece
	return piece
end
function ns.LEGS.Pieces(journey)
	local out = { n = 0, seconds = journey.seconds }
	local AddPiece = ns.LEGS.AddPiece
	for i = 1, journey.n do
		local part = journey[i]
		local from, to = part.from, part.to
		local parts = part.parts
		for k, stop in ipairs(part.via or ns.LEGS.none) do
			AddPiece(out, part.by, from, stop, parts and parts[k])
			from = stop
		end
		local piece = AddPiece(out, part.by, from, to, parts and parts[#parts] or part.seconds)
		if part.by == "flight" and from.node and to.node then
			piece.flight = { stop = { leg = "flight" .. from.node .. ">" .. to.node } }
		end
		local look = part.by ~= "walk" and Shy.Way.RIDES and Shy.Way.RIDES[part.by]
		piece.sign = look and look.sign ~= "flight" and look.sign or nil
	end
	return out
end

-- A leg kept as unknown for now (Path): the map is laid again once LEGS.again seconds have passed, once however
-- many legs wait, while it is open.
function ns.LEGS.Retry()
	local LEGS = ns.LEGS
	if LEGS.retrying then return end
	LEGS.retrying = true
	C_Timer.After(LEGS.again, function()
		LEGS.retrying = false
		look.owed = true
		if layer and layer:IsVisible() and ns.ApplyPins then ns.ApplyPins(true) end
	end)
end

-- Which of the first `count` points (LEGS.x, LEGS.y) a line keeps to stay within `tolerance` of them all
-- (Douglas-Peucker): LEGS.keep[i] true for those. Its ends and every change of level are always kept.
function ns.LEGS.Simplify(count, tolerance)
	local LEGS = ns.LEGS
	local xs, ys, depths, keep, stack = LEGS.x, LEGS.y, LEGS.depth, LEGS.keep, LEGS.stack
	for i = 1, count do keep[i] = i == 1 or i == count or depths[i] ~= depths[i - 1] end
	local most = tolerance * tolerance
	local top = 2
	stack[1], stack[2] = 1, count
	while top > 0 do
		local first, last = stack[top - 1], stack[top]
		top = top - 2
		local ax, ay = xs[first], ys[first]
		local dx, dy = xs[last] - ax, ys[last] - ay
		local span = dx * dx + dy * dy
		local far, at = most, nil
		for i = first + 1, last - 1 do
			local px, py = xs[i] - ax, ys[i] - ay
			-- (Squared distance from the chord, or from its start where the chord is a point.)
			local off = span > 0 and (px * dy - py * dx) ^ 2 / span or px * px + py * py
			if off > far then far, at = off, i end
		end
		if at then
			keep[at] = true
			stack[top + 1], stack[top + 2], stack[top + 3], stack[top + 4] = first, at, at, last
			top = top + 4
		end
	end
end

-- A leg from place `a` to place `b`, drawn from (ax, ay) to (bx, by) in canvas units (their pins): along
-- the ground where its way is known, else bowed (Flow). glow: its halo, times a plain stroke's. The rest
-- as Flow's.
function ns.LEGS.Draw(pen, a, b, ax, ay, bx, by, strength, wide, fine, fade, color, glow)
	local LEGS = ns.LEGS
	local kept, rides, state = LEGS.Path(a, b)
	if rides then return LEGS.Ride(pen, rides, ax, ay, bx, by, strength, wide, fine, fade, color, glow) end
	if not kept then
		-- (Still to be known: nothing yet. It is drawn once, whole.)
		if state == "working" or state == "held" then return end
		return Flow(pen, ax, ay, bx, by, strength, wide, fine, 1, fade, color)
	end
	local xs, ys, depths = LEGS.x, LEGS.y, LEGS.depth
	local width, height = layer:GetWidth(), layer:GetHeight()
	local path = kept.path
	local count = 1
	xs[1], ys[1], depths[1] = ax, ay, path.depth[1] or 0
	for i = 1, path.n do
		if kept.x[i] then
			count = count + 1
			xs[count], ys[count], depths[count] = kept.x[i] * width, kept.y[i] * height, path.depth[i] or 0
		end
	end
	count = count + 1
	xs[count], ys[count], depths[count] = bx, by, path.depth[path.n] or 0
	LEGS.Simplify(count, LEGS.bend * pen.unit)
	-- The kept points in turn (in LEGS.stack, Simplify's no longer), then the line drawn through them
	-- (LEGS.line): each turn rounded off on a curve `round` pixels either side of it (less where a stretch
	-- is short), in pieces of no more than `arc` of the turn. A point on a curve is on its turn's level.
	-- (Not one within LEGS.stub of either end: the way's own end beside the pin's place makes a piece too
	-- short to turn in, and the stroke beside it is drawn down to a point.)
	local order, kepts = LEGS.stack, 0
	local stub = (LEGS.stub * pen.unit) ^ 2
	for i = 1, count do
		if LEGS.keep[i] and (i == 1 or i == count
			or ((xs[i] - ax) ^ 2 + (ys[i] - ay) ^ 2 > stub and (xs[i] - bx) ^ 2 + (ys[i] - by) ^ 2 > stub)) then
			kepts = kepts + 1
			order[kepts] = i
		end
	end
	local line = LEGS.line
	local lx, ly, ld = line.x, line.y, line.depth
	local n = 1
	lx[1], ly[1], ld[1] = xs[order[1]], ys[order[1]], depths[order[1]]
	local round = LEGS.round * pen.unit
	for k = 2, kepts - 1 do
		local p, q = order[k], order[k + 1]
		local px, py = xs[p], ys[p]
		local ux, uy = xs[order[k - 1]] - px, ys[order[k - 1]] - py
		local vx, vy = xs[q] - px, ys[q] - py
		local lu, lv = math.sqrt(ux * ux + uy * uy), math.sqrt(vx * vx + vy * vy)
		local r = math.min(round, lu * 0.45, lv * 0.45)
		local cos = r > 0 and -(ux * vx + uy * vy) / (lu * lv) or 1
		if cos > 0.9999 then
			n = n + 1
			lx[n], ly[n], ld[n] = px, py, depths[p]
		else
			local sx, sy = px + ux / lu * r, py + uy / lu * r
			local ex, ey = px + vx / lv * r, py + vy / lv * r
			local steps = math.max(2, math.ceil(math.acos(math.max(-1, cos)) / LEGS.arc))
			for s = 0, steps do
				local t = s / steps
				local u = 1 - t
				n = n + 1
				lx[n], ly[n], ld[n] = u * u * sx + 2 * u * t * px + t * t * ex, u * u * sy + 2 * u * t * py + t * t * ey, depths[p]
			end
		end
	end
	n = n + 1
	lx[n], ly[n], ld[n] = xs[order[kepts]], ys[order[kepts]], depths[order[kepts]]
	local whole = 0
	for k = 2, n do whole = whole + math.sqrt((lx[k] - lx[k - 1]) ^ 2 + (ly[k] - ly[k - 1]) ^ 2) end
	if whole <= 0 then return end
	-- (Each piece starts where the last ended: Shy.Maps.Segment joins them.)
	local sofar = 0
	for k = 2, n do
		local length = math.sqrt((lx[k] - lx[k - 1]) ^ 2 + (ly[k] - ly[k - 1]) ^ 2)
		if length > 0 then
			local along = (sofar + length / 2) / whole
			Segment(pen, lx[k - 1], ly[k - 1], lx[k], ly[k], wide + (fine - wide) * along, strength * (1 + (fade - 1) * along),
				color, (ld[k - 1] + ld[k]) / 2, nil, glow)
			sofar = sofar + length
		end
	end
end

-- A leg that rides, drawn as its journey (LEGS.Pieces) from the first pin to the last: each walk over the
-- ground, each ride as a crossing's arc, a flight as the line it is flown along. A piece with an end on no
-- part of this map's world is left out.
function ns.LEGS.Ride(pen, pieces, ax, ay, bx, by, strength, wide, fine, fade, color, glow)
	local LEGS, look = ns.LEGS, ns.VOYAGE
	local width, height = layer:GetWidth(), layer:GetHeight()
	local least = pen.unit * pen.unit
	-- (Rides by way of another continent, two boats through Auberdine: one arc from where the first leaves this
	-- map's world to where the last comes back to it.)
	local leftX, leftY, leftSign
	LEGS.riding = true
	for i = 1, pieces.n do
		local piece = pieces[i]
		local x1, y1, x2, y2 = ax, ay, bx, by
		if i > 1 then
			x1, y1 = WorldOnMap(shownMap, piece.a.continent, piece.a.north, piece.a.west, true)
			if x1 then x1, y1 = x1 * width, y1 * height end
		end
		if i < pieces.n then
			x2, y2 = WorldOnMap(shownMap, piece.b.continent, piece.b.north, piece.b.west, true)
			if x2 then x2, y2 = x2 * width, y2 * height end
		end
		if piece.by == "walk" then
			if x1 and x2 and (x2 - x1) ^ 2 + (y2 - y1) ^ 2 > least then
				LEGS.Draw(pen, piece.a, piece.b, x1, y1, x2, y2, strength, wide, fine, fade, color, glow)
			end
		else
			local flown = piece.flight and look.Flown(piece.flight)
			if flown then
				look.Line(pen, flown, strength)
			elseif x1 and x2 then
				look.Arc(pen, x1, y1, x2, y2, strength, piece.sign and ns.SignColor(piece.sign) or nil)
			elseif x1 then
				leftX, leftY, leftSign = x1, y1, piece.sign
			elseif x2 and leftX then
				look.Arc(pen, leftX, leftY, x2, y2, strength, leftSign and ns.SignColor(leftSign) or nil)
				leftX = nil
			end
		end
	end
	LEGS.riding = nil
end

-- The way over the ground to a stop, as its trail is drawn on both maps (W.Way: none while the journey to the
-- place is still being found).
-- Asked of the ground once a frame for a place, whoever asks: the minimap, the world map and whoever reads
-- whether the level changes ahead are given the one answer. The last answers are kept by place (TRAIL.n of
-- them, the oldest let go).
--   age: seconds old an answer may be and still do, for whoever only looks whether the way is another (0: this
--   frame's). Standing where it was asked from, with a way found and nothing new for STILL_AFTER seconds (no
--   other way, no news of the ground, no route built again), one STILL seconds old does: ShyWay says nothing
--   of a way found anew, so it is still asked, seldom.
--   None: this frame's, from where the player stands, whatever was kept.
ns.TRAIL = { n = 4, next = 0, STILL_AFTER = 3, STILL = 1 }
function ns.TrailWay(stop, age)
	local TRAIL = ns.TRAIL
	local continent, north, west = stop.continent, stop.north, stop.west
	local level, up = W.Prefer(stop)
	local now = GetTime()
	local hereNorth, hereWest = W.Here()
	local kept
	for i = 1, TRAIL.n do
		local each = TRAIL[i]
		if each and each.north == north and each.west == west and each.continent == continent and each.level == level and each.up == up then
			kept = each
			break
		end
	end
	local still = false
	if kept then
		local old = now - kept.at
		still = kept.fromNorth == hereNorth and kept.fromWest == hereWest
		if old == 0 then
			if still then return kept.way, kept.point, kept.short end
		elseif age and old > 0 then
			if still and kept.point ~= "working" and now - kept.stirred >= TRAIL.STILL_AFTER then age = math.max(age, TRAIL.STILL) end
			if old < age then return kept.way, kept.point, kept.short end
		end
	else
		TRAIL.next = TRAIL.next % TRAIL.n + 1
		kept = TRAIL[TRAIL.next] or {}
		TRAIL[TRAIL.next] = kept
		kept.continent, kept.north, kept.west, kept.level, kept.up = continent, north, west, level, up
		kept.way, kept.point, kept.short = nil, nil, nil
	end
	-- (With the memory the ground's answer left: the map's lap of the trail counts it too.)
	local from, heap = debugprofilestop(), collectgarbage("count")
	local way, point, short = W.Way(continent, north, west, level, up)
	if not still or way ~= kept.way or (point == "working") ~= (kept.point == "working") then kept.stirred = now end
	kept.at, kept.fromNorth, kept.fromWest = now, hereNorth, hereWest
	kept.way, kept.point, kept.short = way, point, short
	TRAIL.clock = TRAIL.clock or Shy.Clock("trail: asked of the ground")
	TRAIL.clock:Lap(debugprofilestop() - from, collectgarbage("count") - heap)
	return way, point, short
end
-- (News of the ground, or the route built again: asked anew. news: another way may be on its way too.)
function ns.TRAIL.Forget(news)
	local TRAIL = ns.TRAIL
	local now = GetTime()
	for i = 1, TRAIL.n do
		local each = TRAIL[i]
		if each then
			each.at = -1
			if news then each.stirred = now end
		end
	end
end
if Shy.Memory then
	Shy.Memory.Cache("Quest pins: the trail as last asked", function()
		for i = 1, ns.TRAIL.n do ns.TRAIL[i] = nil end
	end, function()
		local count = 0
		for i = 1, ns.TRAIL.n do
			if ns.TRAIL[i] then count = count + 1 end
		end
		return count
	end)
end

-- A stop the ground knows no way up to: the line leads to the foot of it (Shy.Way.Trail's `short`), and the
-- card says the rest is yours to find. A way through ground that would kill you (way.deadly: the way round is
-- too long to send you) says so. Read from the trail kept, nothing asked.
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, function(stop)
	if not stop.north or not stop.continent or not W.Known() or stop.continent ~= W.continent then return nil end
	local fromNorth, fromWest = W.Here()
	local way, _, short = Shy.Way.Trailed(stop.continent, stop.north, stop.west, fromNorth, fromWest)
	-- (A long walk is led a stop at a time: the line ends at the next one, and goes on from there.)
	if short and short.stop then return "The line leads by " .. (short.via or "a stop on the way") .. " first." end
	if short then
		-- (At the line's end the arrow and the leading row say where to look: Glide.Cue.)
		local cue = ns.Glide and ns.Glide.Cue(stop.continent, stop.north, stop.west, W.Prefer(stop))
		if cue and cue.kind == "climb" then return nil end
		return "Find the way up from where the line ends. Look for a ladder, a cart or rocks to climb."
	end
	if type(way) == "table" and way.deadly then return "This way crosses ground far above your level." end
end)

-- Where a leg from route pin `from` sets out walking: where its flight or crossing lands, else its place.
function ns.LEGS.Setout(from)
	return from.stop and from.stop.land or from
end

-- The world map's pens (SetupMap): the player's trail (with its link, the piece that leads to it from off
-- it) and a hovered route. Each leg has a pen of its own (LEGS.pens, LayLegs).
local youPen, askPen

-- The trail on the world map. It moves with the player, so it is looked at on a timer while the map is
-- open (SetupMap), not only on a route rebuild. Along a way it is laid once for the stretch walked, and only
-- its start follows them (Shy.Maps.Start, as the minimap's): laid again for the next stretch, or the map.
--   you.to: its end in canvas units, with .rim (how far short of the pin it stops), .from (how far
--   from the player it starts) and .stop (the stop the pin is, for the way to it).
--   you.path: the way to it, smoothed (Smoothed), with where each of its points is on the shown map
--   (fx, fy; false off it), kept for as long as the way and the map are the same.
--   you.to.off: the place isn't on the shown map (a city's, with the way leading out of its gate): the
--   ribbon runs along the way to where it leaves the map, and ends there.
--   you.road: all it was laid from, in order (you.Kept).
local you = { path = { north = {}, west = {}, fx = {}, fy = {}, rx = {}, ry = {} } }
-- Whether the trail stands as laid: everything it is laid from is what it was. Kept for the next time if not.
function you.Kept(a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13, a14, a15, a16, a17, a18, a19, a20, a21)
	local road = you.road
	if not road then
		road = {}
		you.road = road
	elseif road[1] == a1 and road[2] == a2 and road[3] == a3 and road[4] == a4 and road[5] == a5 and road[6] == a6
		and road[7] == a7 and road[8] == a8 and road[9] == a9 and road[10] == a10 and road[11] == a11 and road[12] == a12
		and road[13] == a13 and road[14] == a14 and road[15] == a15 and road[16] == a16 and road[17] == a17
		and road[18] == a18 and road[19] == a19 and road[20] == a20 and road[21] == a21 then
		return true
	end
	road[1], road[2], road[3], road[4], road[5], road[6], road[7] = a1, a2, a3, a4, a5, a6, a7
	road[8], road[9], road[10], road[11], road[12], road[13], road[14] = a8, a9, a10, a11, a12, a13, a14
	road[15], road[16], road[17], road[18], road[19], road[20], road[21] = a15, a16, a17, a18, a19, a20, a21
	return false
end
-- Whether a place (shares of the map) is inside a window of it.
function you.Within(x, y, lo, hi)
	return x >= lo and x <= hi and y >= lo and y <= hi
end

-- Whether the way from the player to a stop's place changes level ahead of them: into a cave or a mine, up or down a
-- floor. Standing on a place's lit ground (Ground.Standing, a stop `among`) can be on the hill over its cave: there
-- the ground says nothing of the way in, and both maps' trail still leads there (ns.Home, Inside). The way begins on
-- the floor you're on (Shy.Way.Floor), so it knows. Read from the way the maps draw (its points' levels, way.look), from the
-- stretch walked on: once down, the rest of it is on one level, and the ground is the direction again. A reading is
-- kept LEG.homeEvery seconds for a stop (the minimap asks at every frame); one that turns lays both maps again, the
-- frame after (the way may come in after they were laid).
local turns = setmetatable({}, { __mode = "k" })   -- way -> the last of its points where the level changes (0: none)
local function LastTurn(way)
	local kept = turns[way]
	if kept then return kept end
	local look, last = way.look, 0
	if look then
		for i = 1, (way.n or 0) - 1 do
			if (look[i] or 0) ~= (look[i + 1] or 0) then last = i end
		end
	end
	turns[way] = last
	return last
end
local ahead = setmetatable({}, { __mode = "k" })   -- stop -> { at = when read, on = whether it changes level ahead }
local again = false
local function Again()
	if again then return end
	again = true
	C_Timer.After(0, function()
		again = false
		if ns.ApplyPins then ns.ApplyPins(true) end
	end)
end
function ns.LevelAhead(stop)
	if not (stop and stop.north and stop.continent == W.continent and W.Known()) then return false end
	local kept, now = ahead[stop], GetTime()
	if kept and now - kept.at < LEG.homeEvery then return kept.on end
	local way, at = ns.TrailWay(stop, LEG.homeEvery)
	-- (A change of level at or past the stretch walked on, the one that ends at point `at`.)
	local on = type(way) == "table" and type(at) == "number" and LastTurn(way) >= at - 1 or false
	if not kept then
		kept = {}
		ahead[stop] = kept
	end
	local was = kept.on
	kept.at, kept.on = now, on
	if was ~= nil and was ~= on then Again() end
	return on
end

-- Whether a stop's place is known to be under the ground (W.Level: a camp in a cave, a hall under a mountain), not
-- only maybe: its pin wears the down mark. Read where the pins are laid, not by the frame.
function ns.Underground(stop)
	if not (stop and stop.north) then return false end
	local level, maybe = W.Level(stop)
	return level == "under" and not maybe
end
-- The same for the minimap, which shows where you are: not while you're under the ground yourself, where every place
-- round you would wear the down mark. (Your floor changing lays the pins again.)
function ns.Beneath(stop)
	if not ns.Underground(stop) then return false end
	local floor, how = Shy.Way.Floor()
	return not (floor == Shy.Way.UNDER and how ~= "guess")
end

-- Whether the player is home: on foot on the lit ground, the stop led to `stop` found there, where the area is the
-- direction and no trail is drawn. Not while the way to it changes level ahead (ns.LevelAhead). Nor while which
-- floor you're on is a guess: the trail stays until you point at a creature or pick one.
function ns.Home(stop)
	local ground = ns.Ground
	if ns.Carried() or not (ground and ground.Standing()) then return false end
	-- Only the stop whose work is found here: another quest's ground never takes the trail from a goal.
	if not (stop and stop.north) then return false end
	local found = stop.among ~= nil
	if not found then
		for _, each in ipairs(R.stops) do
			if each.among and not each.urgent and each.north == stop.north and each.west == stop.west then found = true break end
		end
	end
	if not found then return false end
	return ns.OnItsLevel(stop)
end
-- Whether you're on the level a stop's work is on: your floor isn't a guess, and the way there stays on it.
function ns.OnItsLevel(stop)
	if select(2, Shy.Way.Floor()) == "guess" then return false end
	return not ns.LevelAhead(stop)
end
-- (Your floor known, or another: both maps laid again, the frame after.)
-- (Any news of the ground: the way is asked anew by whoever reads it next.)
Shy:On("SHY_TERRAIN", function(why)
	ns.TRAIL.Forget(true)
	look.owed = true
	if why == "floor" or why == "way" then Again() end
end)

function you.Home()
	return ns.Home(you.to and you.to.stop)
end

-- Your body's mark gives way as your arrow comes over it, so the two never stand one on the other
-- (Shy.Maps.Clear). x, y: where you are on the map shown, as shares of it; none where you aren't on it.
-- YOU: your arrow's reach from its middle, in screen units.
you.YOU = 11
function you.Clears(x, y, width, height)
	local to = you.to
	local pin = to and to.pin
	if not (pin and to.stop and to.stop.tone == "body") then return end
	local alpha = 1
	if x then
		-- (In the line's pixels, to.unit: a pin's size in them, and how far apart the two are.)
		local size = to.from / LEG.youRoom / to.unit
		local far = math.sqrt((x * width - to.x) ^ 2 + (y * height - to.y) ^ 2) / to.unit
		alpha = Maps.Clear(far, you.YOU + size * ns.BODY_SIDE * Maps.BODY.half)
	end
	if math.abs(pin:GetAlpha() - alpha) > 0.004 then pin:SetAlpha(alpha) end
end

local function LayYou()
	-- Carried (a flight, a ride) or walking an escort: no trail. Its own line is drawn (ns.Trailless).
	-- you.aloft: it was, when last laid (so the trail comes back after).
	you.aloft = ns.Trailless()
	-- Already on the lit ground: the area is the direction, as on the minimap, and a line to a spot of it
	-- says nothing, unless the way in changes level (ns.Home). you.home: it was, when last laid (so the trail
	-- comes back on leaving it).
	you.home = you.Home()
	you.laid = nil
	-- (Where the trail leads is said for a map that looks ahead along it: Shy.Maps.Lead.)
	local led = not you.aloft and not you.home and you.to and you.to.stop
	if led and led.north then Maps.Lead(you, led.continent, led.north, led.west) else Maps.Lead(you) end
	-- (A place someone suggested: the trail to it wears their class's color. Else the theme's.)
	you.color = you.to and you.to.stop and you.to.stop.color or nil
	local to = you.to
	-- (Where you are on the map shown, past its edges too: it may be the zone next to yours, with you still in sight.)
	local x, y
	if to and shownMap then x, y = Maps.You(shownMap, true) end
	if to then you.Clears(x, y, layer:GetWidth(), layer:GetHeight()) end
	if you.aloft or you.home then
		Begin(youPen, 1)
		Finish(youPen)
		if you.road then wipe(you.road) end
		return
	end
	if not x then
		-- Not on the map shown, or led nowhere: no trail on it (one laid on another map would stand where it ran there).
		if you.road then wipe(you.road) end
		Begin(youPen, 1)
		Finish(youPen)
		return
	end
	local width, height = layer:GetWidth(), layer:GetHeight()
	local stop = to.stop
	local way, at, short
	-- (Into the cave a stop is in, not onto the hill over it: W.Prefer.)
	if stop and stop.north and W.Known() then way, at, short = ns.TrailWay(stop) end
	-- (Shut in where you stand, no way out on foot: no straight line through the rock either. NoPath.lua.)
	local shut = stop ~= nil and stop.noWay ~= nil and stop.noWay.shut == true
	-- (short: the ground knows no way up to the stop. The line ends at the foot of it, where the way does,
	-- and nothing is drawn on to the pin: that would run through whatever seals it.)
	local path = you.path
	if way and (path.way ~= way or path.shown ~= shownMap) then
		Smoothed(path, way, (short or stop).north, (short or stop).west)
		path.shown = shownMap
		-- Where it is on this map: as fractions wherever that falls (rx, ry), and only on it (fx, fy).
		Maps.LineToMap(shownMap, stop.continent, path.north, path.west, path.n, path.rx, path.ry)
		for i = 1, path.n do
			local fx, fy = path.rx[i], path.ry[i]
			path.fx[i], path.fy[i] = (fx and fx > 0.02 and fx < 0.98 and fy > 0.02 and fy < 0.98) and fx or false, fy
		end
	end
	local onward = way and at ~= "working" and Onward(path, at, W.Here()) or nil
	-- (A place off this map: what the map's window may show, its own edge or as far past it as the ground goes
	-- on, Maps.Beyond.)
	local lo = to.off and Maps.DEPTH.edge - Maps.Beyond() or 0
	local hi = 1 - lo
	-- Along a way the line is laid from the corner behind you, in map space, and stands while you walk the
	-- stretch: only its start follows you (Shy.Maps.Start), on the way or off it. behind: it is. Not where that
	-- corner or the next has no place in sight: then from where you stand, laid again as you move, as a line
	-- with no way is.
	local behind, segStart, segEnd = false, nil, nil
	if onward then
		local a, b = onward > 1 and (onward - 1) or 1, onward > 1 and onward or 2
		if b <= path.n and path.rx[a] and path.rx[b] then
			behind = not to.off or (you.Within(path.rx[a], path.ry[a], lo, hi) and you.Within(path.rx[b], path.ry[b], lo, hi))
			if behind then segStart, segEnd = a, b end
		end
	end
	-- What it was laid for (you.Still). (One table, filled again each time.)
	local record = you.record or {}
	you.record, you.laid = record, record
	record.x, record.y, record.to, record.way, record.at = x, y, to, way, at
	local tr, tg, tb = Maps.TrailColor()
	if not you.Kept(way or false, onward or false, shownMap, width, height, to.unit, to.rim or false, to.x or false, to.y or false,
		to.off or false, you.color or false, short or false, at == "working", stop and stop.north or false, stop and stop.west or false,
		lo, not behind and x, not behind and y, tr, tg, tb, shut) then
		Begin(youPen, to.unit)
		-- (Its strokes are found under the mouse: ns.LEGS.Hit.)
		Maps.Tag(youPen, "you")
		local depth, fall, water = xs.depth, xs.fall, xs.water
		local count, tail = 1, 0
		if behind then
			-- (From the point of that stretch nearest you, not its corner: what lies behind you would be laid only
			-- to be put out of sight.)
			local ax, ay = path.rx[segStart] * width, path.ry[segStart] * height
			local dx, dy = path.rx[segEnd] * width - ax, path.ry[segEnd] * height - ay
			local span = dx * dx + dy * dy
			local share = span > 0 and math.max(0, math.min(1, ((x * width - ax) * dx + (y * height - ay) * dy) / span)) or 0
			xs[1], ys[1], depth[1] = ax + dx * share, ay + dy * share, path.depth[segStart]
		else
			xs[1], ys[1], depth[1] = x * width, y * height, 0
		end
		fall[1], water[1] = 0, 0
		if to.off then
			-- To where the way leaves the window: each stretch in turn, the one that crosses that edge cut there.
			-- With no way known, straight toward the place. Standing on that edge yourself, nothing.
			local lx, ly = x, y
			if behind then lx, ly = path.rx[segStart], path.ry[segStart] end
			local first, final = 1, 0
			local within = you.Within(x, y, lo, hi)
			if within and onward then
				first, final = behind and segEnd or onward, path.n
			elseif within and at ~= "working" and not short and not shut and stop and stop.north then
				local sx, sy = WorldOnMap(shownMap, stop.continent, stop.north, stop.west, true)
				if sx then
					-- (The place itself, kept before the path's first point.)
					path.rx[0], path.ry[0] = sx, sy
					first, final = 0, 0
				end
			end
			for i = first, final do
				local fx, fy = path.rx[i], path.ry[i]
				if not fx then break end
				local share = 1
				if fx < lo then share = math.min(share, (lo - lx) / (fx - lx)) elseif fx > hi then share = math.min(share, (hi - lx) / (fx - lx)) end
				if fy < lo then share = math.min(share, (lo - ly) / (fy - ly)) elseif fy > hi then share = math.min(share, (hi - ly) / (fy - ly)) end
				share = math.max(0, share)
				count = count + 1
				xs[count], ys[count], depth[count] = (lx + (fx - lx) * share) * width, (ly + (fy - ly) * share) * height, way and path.depth[i] or 0
				fall[count], water[count] = way and path.fall[i] or 0, way and path.water[i] or 0
				if share < 1 then break end
				lx, ly = fx, fy
			end
		else
			if onward then
				-- All but its last point: the ribbon ends at the pin, which may have made room for another.
				-- Past the map's edge too, toward a place beyond it (the edge of the map clips it).
				for i = behind and segEnd or onward, short and path.n or path.n - 1 do
					if path.rx[i] then
						count = count + 1
						xs[count], ys[count], depth[count] = path.rx[i] * width, path.ry[i] * height, path.depth[i]
						fall[count], water[count] = path.fall[i], path.water[i]
					end
				end
			end
			-- (While the first way there is being worked out, nothing: not a line through whatever is between.)
			if at ~= "working" and not short then
				count = count + 1
				xs[count], ys[count], depth[count] = to.x, to.y, way and path.depth[path.n] or 0
				fall[count], water[count] = way and path.fall[path.n] or 0, way and path.water[path.n] or 0
				tail = to.rim
			end
		end
		-- (From where you stand: you are on the level the way sets out on.)
		if not behind then depth[1] = depth[2] or 0 end
		-- (Nothing of its start is cut here: Shy.Maps.Start keeps it clear of you.)
		if count > 1 then count = Trim(count, 0, tail) end
		if count > 1 then Ribbon(youPen, count, you.color) end
		Finish(youPen)
	end
	-- Its start: clear of you, where it leaves a circle to.from across round you. Off the way, its link leads on
	-- from where you stand to the way's next corner, as the minimap's does.
	Maps.Start(youPen, x * width, y * height, to.from)
end

-- The stop the arrow was pointed at (the card's "Point the way") when that is a stop of the route other than the
-- one that leads, or nil: both maps' trail runs to it, as the arrow does.
function you.Pointed()
	local target = ns.Arrow and ns.Arrow.Target()
	local stop = target and not target.lead and target.about
	if not (stop and stop.north and stop.kind ~= "zone") or stop == R.stops[1] then return nil end
	return stop
end

-- Whether the trail stands as it was laid: the player where they were, the same place led to and the same
-- way there. (Asked on the map's timer, which would otherwise lay it all again five times a second.)
function you.Still()
	-- (Carried, and laid so: no trail, nothing to follow you along.)
	if you.aloft and ns.Trailless() then return true end
	-- (Onto the lit ground or off it: laid again. On it there is none, and nothing more to ask.)
	local home = you.Home()
	if home ~= you.home then return false end
	if home then return true end
	local laid, to = you.laid, you.to
	if not laid or laid.to ~= to or ns.Trailless() then return false end
	local x, y
	if shownMap then x, y = Maps.You(shownMap, true) end
	if x ~= laid.x or y ~= laid.y then return false end
	local stop = to.stop
	local way, at
	if stop and stop.north and W.Known() then way, at = ns.TrailWay(stop, LEG.youEvery) end
	return way == laid.way and at == laid.at
end

-- A place (a stop, or one of a guide step's places) on a map, as fractions. loose: as WorldOnMap.
local function Spot(map, at, loose)
	if at.map == map and at.x then return at.x / UNITS, at.y / UNITS end
	return WorldOnMap(map, at.continent, at.north, at.west, loose)
end

local function PlaceOnMap(at, loose)
	return Spot(shownMap, at, loose)
end

-- A line of points of map `from` (map units, x then y) as fractions of the shown map, past its edges too
-- (false where a point has no place on it): a walker's way or a step's trail on its zone's continent.
-- Worked out once for each line and map.
local Carried
do
	local carried = setmetatable({}, { __mode = "k" })
	function Carried(points, from)
		local kept = carried[points]
		if kept and kept.map == shownMap then return kept end
		kept = kept or {}
		kept.map = shownMap
		local n = #points
		for i = 1, n, 2 do
			local x, y
			if from == shownMap then
				x, y = points[i] / UNITS, points[i + 1] / UNITS
			else
				local continent, north, west = W.ToWorld(from, points[i], points[i + 1])
				x, y = WorldOnMap(shownMap, continent, north, west, true)
			end
			kept[i], kept[i + 1] = x or false, y or false
		end
		for i = n + 1, #kept do kept[i] = nil end
		carried[points] = kept
		return kept
	end
end

-- A crossing on the world map (a boat, a zeppelin): one solid arc in its sign's color from where it leaves to
-- where it lands, rising over the map, even in width where the walks taper; the walk on from where it lands is a
-- leg as any other. A flight is the line the game flies it along (VOYAGE.Flown), in the flight's teal (Marks.lua's
-- ERRAND.travel): drawn wherever it runs on the shown map, whether its master's pin or its landing is on it or not.
-- (On the addon's table: this file has no local to spare.)
--   bow: the arc's rise as a share of its length; wide, fine: its thickness at either end; alpha, fade:
--   its alpha at its start and, relative to that, at its end; least: no arc shorter than this, in pin sizes.
--   past: how far past the map's edges a flight's line is still drawn, in shares of the map (the rest is out of
--   sight whatever the zoom); kept: flights whose lines are kept.
ns.VOYAGE = { bow = 0.24, wide = 4.6, fine = 3.4, alpha = 0.95, fade = 0.8, least = 0.6, past = 0.25, kept = 40,
	flown = { n = 0 } }

-- The line a route's flight is flown along (pin: the route pin it sets out from): the game's own paths between
-- the two flight points, hop after hop over the points you know (Shy.Way.Flight.Route, .Path), with where each of
-- its points is on the shown map (.x, .y: shares of it, past its edges too). nil for a pin that is no flight's, or
-- a flight whose paths aren't known. Worked out once a flight and kept (forgotten as the map opens: a flight
-- point learned changes the hops).
function ns.VOYAGE.Flown(pin)
	local stop = pin and pin.stop
	local key = stop and stop.leg
	if not key then return nil end
	local flown = ns.VOYAGE.flown
	local kept = flown[key]
	if kept == nil then
		local Flight = Shy.Way.Flight
		local from, to = key:match("^flight(%d+)>(%d+)$")
		local hops = from and Flight and Flight.Route and Flight.Route(tonumber(from), tonumber(to), Shy.Way.Flights())
		local flat = hops and Flight.Path(hops)
		kept = false
		if flat and #flat >= 5 then
			kept = { continent = flat[1], north = {}, west = {}, x = {}, y = {}, n = (#flat - 1) / 2 }
			for i = 1, kept.n do kept.north[i], kept.west[i] = flat[i * 2], flat[i * 2 + 1] end
		end
		if flown.n >= ns.VOYAGE.kept then
			local flights = flown.flights
			wipe(flown)
			flown.n, flown.flights = 0, flights
		end
		flown[key], flown.n = kept, flown.n + 1
	end
	if not kept then return nil end
	if kept.map ~= shownMap then
		kept.map = shownMap
		Maps.LineToMap(shownMap, kept.continent, kept.north, kept.west, kept.n, kept.x, kept.y)
	end
	return kept
end

-- A flight's line on the shown map: each stretch of it in or near view, thinned to the points that shape it at
-- this zoom (LEGS.Simplify), even in width as an arc is.
function ns.VOYAGE.Stretch(pen, count, alpha, color)
	if count >= 2 then
		local LEGS = ns.LEGS
		local xs, ys, keep = LEGS.x, LEGS.y, LEGS.keep
		LEGS.Simplify(count, LEGS.bend * pen.unit)
		local lx, ly = xs[1], ys[1]
		for i = 2, count do
			if keep[i] then
				Segment(pen, lx, ly, xs[i], ys[i], ns.VOYAGE.wide, alpha, color)
				lx, ly = xs[i], ys[i]
			end
		end
	end
end
function ns.VOYAGE.Line(pen, line, strength, color)
	local LEGS, look = ns.LEGS, ns.VOYAGE
	local width, height = layer:GetWidth(), layer:GetHeight()
	local xs, ys, depths = LEGS.x, LEGS.y, LEGS.depth
	local past = math.max(look.past, Maps.Beyond())
	local low, high = -past, 1 + past
	local alpha = (strength or 1) * look.alpha
	color = color or ns.ERRAND and ns.ERRAND.travel
	local count = 0
	for i = 1, line.n do
		local x, y = line.x[i], line.y[i]
		if x and x > low and x < high and y > low and y < high then
			count = count + 1
			xs[count], ys[count], depths[count] = x * width, y * height, 0
		else
			look.Stretch(pen, count, alpha, color)
			count = 0
		end
	end
	look.Stretch(pen, count, alpha, color)
end

-- The arc from a to b, in the pen's units.
function ns.VOYAGE.Arc(pen, ax, ay, bx, by, strength, color)
	local look = ns.VOYAGE
	local dx, dy = bx - ax, by - ay
	local length = math.sqrt(dx * dx + dy * dy)
	if length < PIN.mapSize * look.least * pen.unit then return end
	local nx, ny = -dy / length, dx / length
	if (ny > 0) == (pen.down == true) then nx, ny = -nx, -ny end
	local cx, cy = (ax + bx) / 2 + nx * look.bow * length, (ay + by) / 2 + ny * look.bow * length
	local pieces = math.max(6, math.min(24, math.ceil(length / (8 * pen.unit))))
	color = color or ns.ERRAND and ns.ERRAND.travel
	local lx, ly = ax, ay
	for i = 1, pieces do
		local t = i / pieces
		local u = 1 - t
		local x, y = u * u * ax + 2 * u * t * cx + t * t * bx, u * u * ay + 2 * u * t * cy + t * t * by
		local along = (i - 0.5) / pieces
		Segment(pen, lx, ly, x, y, look.wide + (look.fine - look.wide) * along, (strength or 1) * look.alpha * (1 + (look.fade - 1) * along), color)
		lx, ly = x, y
	end
end

-- For the leg between two of the route's pins (Shown): where a flight or a crossing from the first one
-- lands on the shown map, in canvas units ({ x, y }, the same table each time; nil off it), and whether the two
-- are on different continents (a guide's own boat step, and the step across the sea after it).
ns.VOYAGE.landing = {}
function ns.VOYAGE.Ends(from, to)
	local land = from.stop and from.stop.land
	local spot
	if land then
		local x, y = PlaceOnMap(land)
		if x then
			spot = ns.VOYAGE.landing
			spot[1], spot[2] = x * layer:GetWidth(), y * layer:GetHeight()
		end
	end
	return spot, land ~= nil, to ~= nil and from.continent ~= nil and to.continent ~= nil and from.continent ~= to.continent
end

-- A leg drawn as the route has it: a flight or a crossing as its arc and the walk on from where it lands
-- (flow(ax, ay, bx, by): the walk, in canvas units), two places across the sea as one arc, else the walk.
-- a, b: the two pins' places in canvas units (b nil when off the map).
function ns.VOYAGE.Leg(pen, from, to, a, b, strength, flow)
	local land, lands, crosses = ns.VOYAGE.Ends(from, to)
	local color = from.stop and from.stop.mark and ns.SignColor(from.stop.mark)
	-- A flight: the line it is flown along, then the walk on from where it lands, where that is on this map.
	local flown = lands and ns.VOYAGE.Flown(from)
	if flown then
		ns.VOYAGE.Line(pen, flown, strength, color)
		if land and b then flow(land[1], land[2], b[1], b[2]) end
		return
	end
	if not a then return end
	if land then
		ns.VOYAGE.Arc(pen, a[1], a[2], land[1], land[2], strength, color)
		a = land
	elseif lands or crosses then
		-- (Where it lands is off this map: the walk after it is too, wherever the next pin is.)
		if crosses and b then ns.VOYAGE.Arc(pen, a[1], a[2], b[1], b[2], strength, color) end
		return
	end
	if b then flow(a[1], a[2], b[1], b[2]) end
end

-- The live step's own path under the numbered route: its remaining waypoints (view.path) as a faint
-- line, and any paths the guide draws on this map (view.trails). (No mark at a waypoint: the trail
-- and the pins already show where the step goes.)
local function DrawWay(view, width, height, canvas)
	local lastX, lastY
	for _, at in ipairs(view.path or ns.LEGS.none) do
		local x, y = PlaceOnMap(at)
		if x then
			local px, py = x * width, y * height
			if lastX then Stroke(lastX, lastY, px, py, canvas, LEG.way) end
			lastX, lastY = px, py
		else
			lastX = nil
		end
	end
	for _, trail in ipairs(view.trails or ns.LEGS.none) do
		local points = Carried(trail.points, trail.map)
		local lx, ly
		for i = 1, #points, 2 do
			local px, py = points[i] and points[i] * width, points[i + 1] and points[i + 1] * height
			if lx and px then Stroke(lx, ly, px, py, canvas, LEG.way) end
			lx, ly = px, py
		end
	end
end

-- Walking paths
-- Someone who walks (a trader on the road between two towns) is seldom at their pin, so the way they
-- walk is drawn for every pin that stands for them: a dashed line on a zone's map, a fine one on the
-- minimap, bright for the lit pin's. It has the color of what they are there for, as the ground has:
-- someone to talk to, or something to kill.

-- Adds the walkers a stop is about to `into`: a list of NPCs, by NPC whether a lit pin has them, and
-- in into.kill those that are there to be killed. An escort to accept or to walk is a walker too: the
-- way it goes (Escort.lua, if loaded), in into.escort.
-- (Its helpers read the list and the light from `to` and `shine`, so a call makes nothing.)
local Walkers
do
local to, shine
local NONE = {}
local function Add(npc, kill)
	if npc and npc.walk then
		if to[npc] == nil then to[#to + 1] = npc end
		to[npc] = to[npc] or shine or false
		if kill then
			to.kill = to.kill or {}
			to.kill[npc] = true
		end
	end
end
local function Tokens(tokens)
	for _, token in ipairs(tokens or NONE) do
		if token.kind == "n" then Add(D.Npc(token.id)) end
	end
end
local function Escorted(id)
	local way = id and ns.Escort and ns.Escort.Walker(id)
	if way then
		Add(way)
		to.escort = to.escort or {}
		to.escort[way] = true
	end
end
local function Member(each)
	Add(each.thing)
	-- A quest's objective: whoever walks among those it is got from (ns.WalkersOf).
	for _, action in ipairs(each.actions or NONE) do
		if action.kind == "goal" then
			for index, goal in ipairs(L.Goals(action.id) or NONE) do
				if not goal.finished and (not each.objective or each.objective == index) then
					for _, token in ipairs(L.Asked(goal)) do
						for _, walker in ipairs(ns.WalkersOf(token)) do Add(walker.npc, walker.kill) end
					end
				end
			end
		end
	end
	for _, action in ipairs(each.actions or NONE) do
		if action.kind ~= "turnin" then Escorted(action.id) end
	end
end
local function View(view)
	if not view then return end
	for _, target in ipairs(view.targets or NONE) do
		if target.npc then Add(D.Npc(target.npc), target.kind == "mob") end
	end
	for _, id in ipairs(view.sells or NONE) do Add(D.Npc(id)) end
	for _, id in ipairs(view.buys or NONE) do Add(D.Npc(id)) end
	for _, line in ipairs(view.lines or NONE) do
		local quest = line.id and not line.done and (line.command == "accept" or line.command == "turnin") and D.Quest(line.id)
		if quest then Tokens(line.command == "accept" and quest.starts or quest.ends) end
		if line.id and not line.done and (line.command == "accept" or line.command == "complete") then Escorted(line.id) end
	end
end
function Walkers(stop, lit, into)
	to, shine = into, lit
	if stop.members then
		for _, each in ipairs(stop.members) do Member(each) end
	else
		Member(stop)
	end
	if stop.views then
		for _, view in ipairs(stop.views) do View(view) end
	else
		View(stop.view)
	end
	to = nil
end
-- Empty a list of walkers for another laying, keeping its own tables.
function ns.WalkersClear(into)
	local kill, escort = into.kill, into.escort
	wipe(into)
	if kill then into.kill = wipe(kill) end
	if escort then into.escort = wipe(escort) end
end
end

-- Those who walk among whom an objective's thing is got from: { { npc, kill }, ... }. A creature to kill; for an item,
-- each creature that drops it (the Defias Messenger and his message) or hands it over (kill false). Most have
-- none: kept by thing, as an item may have hundreds of droppers. (On the addon's table: this file has no local
-- to spare.)
do
local walkersOf = { c = {}, i = {}, none = {} }
function ns.WalkersOf(token)
	local kind = (token.kind == "s" or token.kind == "i") and "i" or token.kind == "c" and "c" or nil
	if not kind or not token.id then return walkersOf.none end
	local known = walkersOf[kind][token.id]
	if known then return known end
	known = {}
	if kind == "c" then
		local npc = D.Npc(token.id)
		if npc and npc.walk then known[1] = { npc = npc, kill = true } end
	else
		local item = D.Item(token.id)
		for _, source in ipairs(item and item.sources or {}) do
			local npc = source.kind == "n" and D.Npc(source.id)
			if npc and npc.walk then known[#known + 1] = { npc = npc, kill = source.chance ~= nil or not (npc.gives or npc.takes) } end
		end
	end
	walkersOf[kind][token.id] = known
	return known
end
end

-- A walker's color among `walkers` (Walkers): the ground's for its kind.
local function WalkColor(walkers, npc)
	local kinds = ns.Ground and ns.Ground.KIND
	if not kinds then return nil end
	if walkers.escort and walkers.escort[npc] and kinds.escort then return kinds.escort.color end
	return (walkers.kill and walkers.kill[npc] and kinds.kill or kinds.talk).color
end

-- The world map's walker lines; skips redrawing when map, layout, and walker list are unchanged.
local walkLines = { used = 0, sig = {} }
local function LayWalks(walkers, width, height, canvas)
	local sig = walkLines.sig
	local count = #walkers
	local same = sig.map == shownMap and sig.width == width and sig.height == height and sig.canvas == canvas and sig.n == count
	if same then
		for i = 1, count do
			local npc = walkers[i]
			local color = WalkColor(walkers, npc)
			local at = (i - 1) * 5
			if sig[at + 1] ~= npc or sig[at + 2] ~= (walkers[npc] and true or false)
				or sig[at + 3] ~= (color and color[1] or false)
				or sig[at + 4] ~= (color and color[2] or false)
				or sig[at + 5] ~= (color and color[3] or false) then
				same = false
				break
			end
		end
	end
	if same then return end
	sig.map, sig.width, sig.height, sig.canvas, sig.n = shownMap, width, height, canvas, count
	for i = 1, count do
		local npc = walkers[i]
		local color = WalkColor(walkers, npc)
		local at = (i - 1) * 5
		sig[at + 1], sig[at + 2] = npc, walkers[npc] and true or false
		sig[at + 3], sig[at + 4], sig[at + 5] = color and color[1] or false, color and color[2] or false, color and color[3] or false
	end
	for i = count * 5 + 1, #sig do sig[i] = nil end
	walkLines.used = 0
	for _, npc in ipairs(walkers) do
		local color = WalkColor(walkers, npc)
		for _, stretch in ipairs(D.Path(npc)) do
			local points = Carried(stretch.points, stretch.map)
			for i = 3, #points, 2 do
				if points[i - 2] and points[i] then
					Stroke(points[i - 2] * width, points[i - 1] * height, points[i] * width, points[i + 1] * height,
						canvas, walkers[npc] and 1 or LEG.way, walkLines, color)
				end
			end
		end
	end
	HideRest(walkLines)
end

-- Spawn lights

-- Light a stop's ground on the shown map (Ground.Map; arguments as there). stop may be nil. kept: the
-- stop was clicked, so its light is kept. Returns how many of the stop's spawns are on this map, and the
-- names of what is there.
local Ground = ns.Ground

-- Whether the map shown (a continent's, `width` across in the layer's units) is seen from about as close
-- as the zone a stop's ground is in would be on its own map: the zone at least `afar` of the window
-- across. So panned a little past the zone's edge, or zoomed out a tad, the ground is still there; with
-- the zone a small part of the window it is not.
function ns.LEGS.Near(stop, width)
	local canvas = Maps.Canvas()
	local room, whole = canvas:GetCanvasContainer():GetWidth(), Shy.MapFrame(shownMap)
	local on = width * canvas:GetCanvasScale()
	if not (whole and room > 0 and on > 0) then return false end
	-- (The zone: the stop's own map, or the zone that map lies in, a cave or a keep's floor.)
	local map = stop.map or (stop.places and stop.places[1] and stop.places[1].map)
	for _ = 1, 3 do
		local kind, parent = MapKind(map or 0)
		if not kind or kind <= Enum.UIMapType.Zone then break end
		map = parent
	end
	local zone = map and map > 0 and Shy.MapFrame(map)
	if not zone then return false end
	-- (Yards of the world across the window, and of the zone.)
	return math.abs(zone[5]) >= math.abs(whole[5]) * room / on * ns.LEGS.afar
end

-- shade: the ground is one objective's of a quest of several, pointed at: drawn in its shade (Marks.lua).
local function Shade(stop, live, rest, width, height, kept, shade)
	if not Ground then return 0, {} end
	-- Ground is for a zone's own map, or as near: on a continent's map (or the world's) none is lit and no
	-- spawn pointed at unless the view is about as close as the zone's own map would be (ns.LEGS.Near). From
	-- further off it is too small to read and in the way of the zones; the marks and the route say where.
	if stop and shownMap and Wide(shownMap) and not ns.LEGS.Near(stop, width) then stop = nil end
	return Ground.Map(stop, live, rest, shownMap, width, height, Maps.Canvas():GetCanvasScale(), kept, shade)
end

-- The stop lit unasked.
--   lit: the lit pin's stop, if the map has one. A guide place is used as it is; otherwise the route's
--   first stop is (a merged mark may hold two quests, and only one leads). Ground.Working then
--   moves on from a stop with nothing to look for.
local function Headed(lit)
	local lead = R.stops[1]
	-- While something that can't wait leads (a ghost's way back to its body) no ground is lit: its mark
	-- is all the maps show of it, and the quests' ground waits.
	if lead and lead.urgent then return nil end
	local stop = lit
	if not (lit and lit.view) then
		if lead and lead.kind ~= "zone" and lead.kind ~= "fly" and lead.kind ~= "errand" then stop = lead end
	end
	if Ground then return Ground.Working(stop) end
	return stop
end

-- Lets go of what is kept lit (a clicked pin, a search result, a quest of the map's log), on both maps.
function ns.LetGo()
	picked, found = nil, nil
	-- (A pin's kept hover goes with its light.)
	if ns.CardHover and ns.CardHover.LetGoPin then ns.CardHover.LetGoPin() end
	ns.ApplyPins()
end

-- The note at the top of the map naming what is lit. A click clears it.
local function Note(text)
	if not text then
		if note then note:Hide() end
		return
	end
	if not note then
		-- (Over the window of whatever draws the map, and moved when that changes: Shy.Maps.Over.)
		note = CreateFrame("Frame", nil, Maps.Canvas():GetCanvasContainer())
		note:SetFrameStrata("HIGH")
		note:SetHeight(24)
		Maps.Over(note, "TOP", 0, -10)
		Maps.Top(note)
		-- (The ways' status stands under it while it shows: Ways.lua.)
		ns.MapNote = note
		UI.Panel(note, { brackets = false })
		note.text = UI.Text(note, "", UI.TYPE.body, false, C.text)
		note.text:SetPoint("LEFT", 10, 0)
		note.close = UI.Text(note, "x", UI.TYPE.body, true, C.dim)
		note.close:SetPoint("RIGHT", -9, 0)
		note:EnableMouse(true)
		note:SetScript("OnMouseUp", function() ns.LetGo() end)
		note:SetScript("OnEnter", function(self) UI.Ink(self.close, C.hot) end)
		note:SetScript("OnLeave", function(self) UI.Ink(self.close, C.dim) end)
	end
	note.text:SetText(text)
	note:SetWidth(note.text:GetStringWidth() + 42)
	note:Show()
end

local function NoteFor(stop, drawn, names)
	local who = stop.who or (stop.actions[1] and stop.actions[1].title) or "this step"
	if stop.kind == "zone" then
		return drawn > 0 and ("%s: %d quest giver%s"):format(stop.who, drawn, drawn == 1 and "" or "s")
			or ("%s: open its map to see quest givers"):format(stop.who)
	end
	if drawn == 0 then
		-- A search result names its map.
		local elsewhere = stop.places and stop.places[1] and W.MapName(stop.places[1].map)
		if elsewhere then return ("%s is in %s. Open that map"):format(stop.who, UI.Wrap(C.hot, elsewhere)) end
		if #names > 0 then return ("%s: not on this map"):format(names[1]) end
		return ("Nothing to look for at %s"):format(who)
	end
	local listed = {}
	for i = 1, math.min(PIN.names, #names) do listed[i] = names[i] end
	local text = #listed > 0 and table.concat(listed, ", ") or who
	if #names > PIN.names then text = ("%s and %d more"):format(text, #names - PIN.names) end
	return "Where to look: " .. UI.Wrap(C.hot, text)
end

-- The route ahead
-- Worked out once for both maps, so a place has the same number on each.

-- The route in the card's order: first what comes before the guide's step (R.Before) as { stop = },
-- then the guide's steps, live one first, as { view = }. A live step the route aimed elsewhere
-- (NearerPlace, Here, R.Aim in Route.lua) is placed where the route has it, and a "here" step leads.
local function Ahead(most)
	local way = {}
	-- (Your route not shown, the quest window off: no numbered places. Each quest's own marks stand instead.)
	if not ns.Routed() then return way end
	for _, stop in ipairs(R.Before()) do way[#way + 1] = { stop = stop } end
	local lead = R.stops[1]
	-- (Lists of this file's own, used again: the guide fills the first.)
	look.ahead, look.aimed = look.ahead or {}, look.aimed or {}
	local ahead, aimed = G.Upcoming(most, look.ahead), wipe(look.aimed)
	for _, stop in ipairs(R.stops) do
		if stop.kind == "guide" and stop.north and (stop.nearer or stop.here or stop.aimed) then aimed[stop.view.step.index] = stop end
	end
	if lead and lead.kind == "guide" and lead.here then
		for i = #ahead, 1, -1 do
			if ahead[i].step.index == lead.view.step.index then table.remove(ahead, i) end
		end
		table.insert(ahead, 1, lead.view)
	end
	-- (The guide's step the route leads to may be none of those: a step of an earlier guide gone back for. It
	-- comes first of them, where the route has it. Left out, the pins either side of it were joined by a line
	-- across the continent.)
	for _, stop in ipairs(R.stops) do
		if stop.kind == "guide" and not stop.side and stop.view then
			-- (So does a step you took as the next one, wherever the guide has it: the way led on from its ride to
			-- whatever the guide had first, and came to the step you took after that.)
			local among = false
			for i = #ahead, 1, -1 do
				if ahead[i].step == stop.view.step then
					if stop.taken then table.remove(ahead, i) else among = true end
				end
			end
			if not among and stop.north then
				table.insert(ahead, 1, setmetatable({ map = stop.map, x = stop.x, y = stop.y, continent = stop.continent, north = stop.north,
					west = stop.west }, { __index = stop.view }))
			end
			break
		end
	end
	for _, view in ipairs(ahead) do
		local stop = aimed[view.step.index]
		if stop then
			view = setmetatable({ map = stop.map, x = stop.x, y = stop.y, continent = stop.continent, north = stop.north, west = stop.west },
				{ __index = view })
		end
		if view.north then way[#way + 1] = { view = view } end
	end
	return way
end

-- Actions the route's places already show ("turnin12"): they get no other pin.
-- into: optional scratch table to reuse instead of allocating a new hash table.
look.headingScratch = {}
local function Covers(way, into)
	local covered = into and wipe(into) or {}
	local heading = wipe(look.headingScratch)
	local lead = R.stops[1]
	if lead and lead.kind ~= "guide" and lead.kind ~= "zone" and not (way[1] and way[1].stop == lead) then
		for _, action in ipairs(lead.actions) do heading[action.kind .. action.id] = true end
	end
	for _, step in ipairs(way) do
		if step.stop then
			for _, action in ipairs(step.stop.actions) do covered[action.kind .. action.id] = true end
			if step.stop.errand then covered["errand" .. step.stop.errand] = true end
		else
			for _, action in ipairs(step.view.actions) do
				if not action.done and not heading[action.kind .. action.id] then covered[action.kind .. action.id] = true end
			end
		end
	end
	return covered
end

-- The route's places. Guide steps within PIN.place yards of each other are one place, whatever the map or
-- zoom, so a place's number (its first turn on the route) is the same everywhere; 1 is where the card
-- is heading. A place the guide returns to keeps its pin and number and lists all its steps. A stop
-- from before the guide's step is always a place of its own. `walk` is the order the places are visited.
local function Places(way)
	local places, walk = {}, {}
	for _, step in ipairs(way) do
		local at, home = step.view or step.stop, nil
		for i = #places, 1, -1 do
			local place = places[i]
			if step.view and not place.stop and place.continent == at.continent
				and W.Between(place.north, place.west, at.north, at.west) < PIN.place then
				home = i
				break
			end
		end
		if home then
			local views = places[home].views
			views[#views + 1] = step.view
		else
			places[#places + 1] = { number = #places + 1, views = { step.view }, stop = step.stop,
				continent = at.continent, north = at.north, west = at.west }
			home = #places
		end
		if walk[#walk] ~= home then walk[#walk + 1] = home end
	end
	return places, walk
end

-- The route as one map shows it: places that would overlap there (near(pin, place); nil: none do) become one
-- pin with the first one's number and position, all their steps, and lit if any is. Stops from before the
-- guide's step never merge. Returns the pins and the walk from pin to pin.
-- kept: the last answer for these places (look.shown). Where every place merges as it did, it stands: a zoom
-- asks again, and on a zone's map nothing merges at any zoom.
-- Merge overlapping route places for one map, reusing kept tables to avoid per-lay allocations.
local function Shown(places, walk, near, kept)
	local of, heads, count = kept.of, kept.heads, 0
	local same = kept.pins ~= nil
	for order, place in ipairs(places) do
		local home
		if near and not place.stop then
			for i = count, 1, -1 do
				local head = places[heads[i]]
				if not head.stop and head.continent == place.continent and near(head, place) then
					home = i
					break
				end
			end
		end
		if not home then
			count = count + 1
			home = count
			if heads[count] ~= order then same, heads[count] = false, order end
		end
		if of[order] ~= home then same, of[order] = false, home end
	end
	if same and count == kept.count then return kept.pins, kept.turns end
	for i = count + 1, #heads do heads[i] = nil end
	for i = #places + 1, #of do of[i] = nil end
	kept.count = count
	local pool = kept.pool or {}
	kept.pool = pool
	local pins, turns = {}, {}
	for order, place in ipairs(places) do
		local home = of[order]
		local pin = pins[home]
		if pin then
			local views = pin.views
			for _, view in ipairs(place.views) do views[#views + 1] = view end
			pin.lit = pin.lit or place.lit
		else
			pin = pool[home]
			if not pin then
				pin = { views = {} }
				pool[home] = pin
			else
				wipe(pin.views)
			end
			local views = pin.views
			for i, view in ipairs(place.views) do views[i] = view end
			pin.number, pin.lit, pin.x, pin.y = place.number, place.lit, place.x, place.y
			pin.stop, pin.stands = place.stop, nil
			pin.continent, pin.north, pin.west = place.continent, place.north, place.west
			pins[home] = pin
		end
	end
	for _, order in ipairs(walk) do
		if turns[#turns] ~= of[order] then turns[#turns + 1] = of[order] end
	end
	return pins, turns
end

-- The live guide step's index.
local function Live()
	local live = G.active[1] and not G.active[1].side and G.active[1].step.index
	-- Or the "here" step the card leads with.
	local first = R.stops[1]
	if first and first.kind == "guide" and first.here then live = first.view.step.index end
	return live
end

-- The stop behind a place's pin, reused in place across route rebuilds.
-- Uses straight distance during map lay (no synchronous Shy.Way.Ask for 40 pins); exact walk distance is copied from
-- R.stops when present or computed on hover (PIN.OnEnter).
local standing = setmetatable({}, { __mode = "k" })
local function Stands(place)
	local stop = place.stop
	if stop then
		ns.StopKey(stop)
		return stop
	end
	local view = place.views[1]
	local kept = standing[place]
	if kept and kept.route == R.stops and kept.view == view and kept.count == #place.views then return kept.stop end
	if kept then
		stop = kept.stop
		wipe(stop.actions)
		stop.key = "step" .. view.step.index
	else
		stop = { kind = "guide", actions = {}, key = "step" .. view.step.index }
		kept = { stop = stop }
		standing[place] = kept
	end
	stop.view, stop.views, stop.who = view, place.views, view.who
	stop.map, stop.x, stop.y = view.map, view.x, view.y
	stop.continent, stop.north, stop.west = view.continent, view.north, view.west
	stop.walkYards = nil
	local actions = stop.actions
	for _, each in ipairs(place.views) do
		for _, action in ipairs(each.actions) do actions[#actions + 1] = action end
	end
	if view.continent == W.continent and W.Known() then
		local yards
		for i = 1, math.min(#R.stops, 8) do
			local rs = R.stops[i]
			if rs.kind == "guide" and rs.view == view and rs.yards then
				yards = rs.yards
				stop.walkYards = true
				break
			end
		end
		stop.yards = yards or W.Between(W.north, W.west, view.north, view.west)
	else
		stop.yards = nil
	end
	kept.route, kept.view, kept.count = R.stops, view, #place.views
	return stop
end

-- Whether place `order` is the lit one: the first place when it is a route stop; else the live step's
-- place, unless something leads before it (leading: see Leading).
local function Lit(places, order, stop, live, leading)
	local place = places[order]
	-- While something that can't wait leads (a ghost's body), no numbered place is lit: its own mark is.
	local lead = R.stops[1]
	if lead and lead.urgent then return false end
	if place.stop then return order == 1 end
	if leading then return leading(stop) end
	return place.views[1].step.index == live and not places[1].stop
end

-- Map layout

-- When the route's first stop is not a guide step and not already a numbered place of `way`, returns
-- a test for whether a pin's stop is that stop, so its pin is the lit one. nil otherwise.
-- (The lead's test is made once while it leads: look.leadOf, look.leadTest.)
-- Shared lead predicates to avoid allocating closures and hash tables when the lead changes.
look.leadAsked = {}
function look.LeadUrgent(stop)
	return stop == look.leadOf
end
function look.LeadMatch(stop)
	local lead = look.leadOf
	if lead.thing and stop.thing and lead.thing ~= stop.thing then return false end
	local asked = look.leadAsked
	for _, action in ipairs(stop.actions) do
		if asked[action.kind .. action.id] then return true end
	end
	return false
end

local function Leading(way)
	local lead = R.stops[1]
	if not lead then return nil end
	local urgent = lead.urgent and true or false
	local kept = look.leadOf == lead and look.leadUrgent == urgent and look.leadTest or nil
	if urgent then
		look.leadOf, look.leadTest, look.leadUrgent = lead, look.LeadUrgent, true
		return look.LeadUrgent
	end
	if lead.kind == "guide" or lead.kind == "zone" or lead.kind == "fly" or lead.kind == "errand" or lead.kind == "way" then return nil end
	for _, step in ipairs(way) do
		if step.stop == lead then return nil end
	end
	if kept then return kept end
	local asked = wipe(look.leadAsked)
	for _, action in ipairs(lead.actions) do asked[action.kind .. action.id] = true end
	look.leadOf, look.leadTest, look.leadUrgent = lead, look.LeadMatch, false
	return look.LeadMatch
end

-- Whether a stop, or one of a merged stop's members, has this key.
local function Holds(stop, key)
	if not key then return false end
	if stop.key == key then return true end
	local members = stop.members
	if not members then return false end
	for _, member in ipairs(members) do
		if member.key == key then return true end
	end
	return false
end

-- A merged stop: the first (most important) of `stops` with the rest as .members and all their actions.
local function Together(stops)
	local all = { members = stops, actions = {} }
	for _, stop in ipairs(stops) do
		for _, action in ipairs(stop.actions) do all.actions[#all.actions + 1] = action end
		if stop.chosen then all.chosen = true end
	end
	return setmetatable(all, { __index = stops[1] })
end

-- The route for a map to draw: places (numbered, .lit set), the walk, the steps, and Leading's test.
-- Worked out once per route for each `most`: the card, the minimap and the world map all ask.
local wayFor, ways, wayRouted   -- (worked out again for a new route, or the quest window switched on or off)
local function TheWay(most)
	if wayFor ~= R.stops or wayRouted ~= ns.Routed() then wayFor, ways, wayRouted = R.stops, {}, ns.Routed() end
	local kept = ways[most]
	if not kept then
		local way = Ahead(most)
		local places, walk = Places(way)
		local live, leading = Live(), Leading(way)
		for order, place in ipairs(places) do
			-- (A guide place's stop is built only where something leads before the guide: Lit asks it of that.)
			place.lit = Lit(places, order, (place.stop or leading) and Stands(place), live, leading) or false
		end
		kept = { places, walk, way, leading }
		ways[most] = kept
	end
	return kept[1], kept[2], kept[3], kept[4]
end

-- The same places for the card's rail, so a stop there wears the number its pin has on the map:
-- { number, lit, stop (Stands), own (the route's stop, when the place is one), views }. Worked out
-- once per route.
local railFor, rail, railRouted
function ns.RoutePlaces()
	if railFor ~= R.stops or railRouted ~= ns.Routed() then
		railFor, rail, railRouted = R.stops, {}, ns.Routed()
		for order, place in ipairs((TheWay(PIN.guide))) do
			rail[order] = { number = place.number, lit = place.lit, stop = Stands(place), own = place.stop, views = place.views }
		end
	end
	return rail
end

-- Where the world map's numbered places stand, for another that draws the map (ShyMaps): whether one is within
-- PIN.same yards of x, y (shares) of `map` (its badge wears what is there, so nothing is drawn under it), and a sum
-- that moves with them (kept for the route's places).
-- (The route's places by where they stand, in squares PIN.same yards across, filled once for each route: a pin
-- asks only the squares round it. cells[continent][key]: the places in that square; spare: lists to use again.)
SERVICE.pinOn = { of = false, cells = {}, spare = {} }
function SERVICE.Square(north, west)
	local size = PIN.same
	return (math.floor(north / size) + 65536) * 131072 + math.floor(west / size) + 65536
end
function ns.PinOn(map, x, y)
	if not (T.db.mapPins and map) then return false end
	local continent, north, west = W.ToWorld(map, x * UNITS, y * UNITS)
	if not north then return false end
	local index, places = SERVICE.pinOn, (TheWay(PIN.guideFar))
	if index.of ~= places then
		index.of = places
		for _, squares in pairs(index.cells) do
			for key, list in pairs(squares) do
				index.spare[#index.spare + 1], squares[key] = wipe(list), nil
			end
		end
		for _, place in ipairs(places) do
			if place.continent and place.north then
				local squares = index.cells[place.continent] or {}
				index.cells[place.continent] = squares
				local key = SERVICE.Square(place.north, place.west)
				local list = squares[key]
				if not list then
					list = table.remove(index.spare) or {}
					squares[key] = list
				end
				list[#list + 1] = place
			end
		end
	end
	local squares = index.cells[continent]
	if not squares then return false end
	local key = SERVICE.Square(north, west)
	for row = -131072, 131072, 131072 do
		for col = -1, 1 do
			for _, place in ipairs(squares[key + row + col] or ns.LEGS.none) do
				if W.Between(north, west, place.north, place.west) < PIN.same then return true end
			end
		end
	end
	return false
end
SERVICE.said = { of = false, sum = 0, on = false }
function ns.PinsSaid()
	local places, said = TheWay(PIN.guideFar), SERVICE.said
	local on = T.db.mapPins and true or false
	if said.of ~= places or said.on ~= on then
		local sum = on and #places or -1
		for i, place in ipairs(on and places or ns.LEGS.none) do
			sum = sum + i * (math.floor(place.north or 0) * 3 + math.floor(place.west or 0) * 7 + (place.continent or 0))
		end
		said.of, said.on, said.sum = places, on, sum
	end
	return said.sum
end

-- Whether a route's place is only objectives: a quest's own stop for them, or a guide's step whose lines
-- still to do are objectives and items to collect (no quest to take or hand in, no hearth, no flight).
local OBJECTIVE = { complete = true, collect = true }
local NOT_OBJECTIVE = { accept = true, turnin = true, home = true, hs = true, fly = true, xp = true }
local function Objective(stop)
	if stop.kind == "goal" then return true end
	if stop.kind ~= "guide" or not stop.view then return false end
	local any = false
	for _, line in ipairs(stop.view.lines or ns.LEGS.none) do
		if not line.done then
			if NOT_OBJECTIVE[line.command] then return false end
			if OBJECTIVE[line.command] then any = true end
		end
	end
	return any
end

-- The quests the game marks on a map, and its markers' positions ({ x, y }). Empty while the world
-- map's "Show Quest Objectives" filter (questPOI) is off: there is then nothing to avoid.
--   marked, spots: tables of the caller's to fill again (their old contents go).
local function Theirs(map, marked, spots)
	marked, spots = marked and wipe(marked) or {}, spots or {}
	local n = 0
	if map and C_CVar.GetCVarBool("questPOI") then
		for _, poi in ipairs(C_QuestLog.GetQuestsOnMap(map) or ns.LEGS.none) do
			n = n + 1
			local spot = spots[n] or {}
			spot[1], spot[2] = poi.x, poi.y
			spots[n] = spot
			marked[poi.questID] = true
		end
	end
	for i = #spots, n + 1, -1 do spots[i] = nil end
	return marked, spots
end

-- What Others gathered for a map is kept while all it reads stands: the log and what is on offer (look.read),
-- where you stand, the bags, the settings it reads, the catch-up steps and errands, where the live step aims,
-- and what the route and the game mark there. A route built again at a vendor, a loot or a fight changed none of
-- it, and every giver, turn-in and objective of the zone was gathered again each time. (A continent's zones are
-- gathered once a pass already: look.Zones. A party's marks move: those are asked each time.)
--   ns.OTHERS.by[key]: { sig, n, covered, marked, adds (what it added to covered), list (party marks left out) },
--   key the map's, the minimap's apart. sig: the values it was gathered from, in turn; ns.OTHERS.sig, .n: the
--   ones asked for now. .before: covered as it came, while a gather adds to it.
ns.OTHERS = { by = {}, count = 0, MOST = 8, sig = {}, n = 0, before = {}, none = {}, asked = 0, ASK = 8, aims = { built = false } }
-- Whether the other quest addon marks this kind on that map itself (Yield.lua).
function ns.OTHERS.Given(kind, mini)
	return ns.Yield ~= nil and ns.Yield.To("map", kind, mini) or false
end
function ns.OTHERS.Put(value)
	local O = ns.OTHERS
	O.n = O.n + 1
	O.sig[O.n] = value
end
function ns.OTHERS.Sig(map, mini)
	local O = ns.OTHERS
	local Put = O.Put
	O.n = 0
	Put(map)
	Put(look.read)
	Put(T.db.goals and true or false)
	Put(ns.Pickups() and true or false)
	Put(R.offGuide or false)
	Put(W.continent or false)
	Put(W.north or false)
	Put(W.west or false)
	-- (The log's stamp moves only when a scan reads something new.)
	Put(L.version or false)
	Put(D.dropsVersion or false)
	Put(L.stamp)
	Put(O.Given("pickup", mini) and true or false)
	Put(O.Given("turnin", mini) and true or false)
	Put(O.Given("goal", mini) and true or false)
	for _, stop in ipairs(R.offered or O.none) do
		Put(stop)
		Put(stop.map or false)
		Put(stop.x or false)
		Put(stop.y or false)
	end
	Put("|")
	for _, stop in ipairs(R.stops) do
		if stop.kind == "errand" then
			Put(stop)
			Put(stop.mark or false)
			Put(stop.map or false)
			Put(stop.x or false)
			Put(stop.y or false)
		elseif stop.kind == "guide" and stop.nearer and stop.stands then
			-- (Where the live step aims is where its objective's mark stands: R.Aimed.)
			Put(stop)
			Put(stop.stands.number or false)
			Put(stop.aimed or false)
			Put(stop.map or false)
			Put(stop.x or false)
			Put(stop.y or false)
		end
	end
end
-- Whether two sets have the same keys.
function ns.OTHERS.Same(a, b)
	local count = 0
	for key in pairs(a) do
		if not b[key] then return false end
		count = count + 1
	end
	for _ in pairs(b) do
		count = count - 1
		if count < 0 then return false end
	end
	return count == 0
end
-- The list kept for a map, or nil. A hit adds to covered what the gather added. A miss keeps covered as it came
-- (.before) for Keep, and the values asked for now in .sig.
function ns.OTHERS.Kept(key, map, mini, covered, marked)
	local O = ns.OTHERS
	O.Sig(map, mini)
	local entry = O.by[key]
	local hit = entry ~= nil and look.read ~= nil and O.n == entry.n
	if hit then
		local sig, was = O.sig, entry.sig
		for i = 1, O.n do
			if sig[i] ~= was[i] then
				hit = false
				break
			end
		end
	end
	if hit and O.Same(covered, entry.covered) and O.Same(marked, entry.marked) then
		for _, add in ipairs(entry.adds) do covered[add] = true end
		return entry.list
	end
	wipe(O.before)
	for k in pairs(covered) do O.before[k] = true end
	return nil
end
-- Keep what a map's gather found (after Kept missed for it).
function ns.OTHERS.Keep(key, covered, marked, list)
	local O = ns.OTHERS
	if not look.read then return end
	local entry = O.by[key]
	if not entry then
		if O.count >= O.MOST then O.Forget() end
		entry = { sig = {}, covered = {}, marked = {}, adds = {} }
		O.by[key] = entry
		O.count = O.count + 1
	end
	entry.sig, O.sig, entry.n = O.sig, entry.sig, O.n
	entry.covered, O.before = O.before, entry.covered
	wipe(entry.marked)
	for k in pairs(marked) do entry.marked[k] = true end
	wipe(entry.adds)
	for k in pairs(covered) do
		if not entry.covered[k] then entry.adds[#entry.adds + 1] = k end
	end
	entry.list = list
end
function ns.OTHERS.Forget()
	wipe(ns.OTHERS.by)
	wipe(ns.OTHERS.party)
	ns.OTHERS.count = 0
end
-- The party's marks after the rest: a list of its own where there are any.
-- The marks of a map are made once for where you stand, and the list with them once for what they join: the
-- minimap and the world map ask for the same map, a zoom asks again. News of the group lays the maps again
-- (ns.ApplyPins), which starts over. ns.OTHERS.party[map]: { north, west, zone, marks, list, out }.
ns.OTHERS.party = {}
function ns.OTHERS.Party(list, map, mini)
	local O = ns.OTHERS
	if not (T.db.goals and ns.Party and ns.Party.Marks) or O.Given("party", mini) then return list end
	local north, west = W.Here()
	local made = O.party[map]
	if not (made and made.north == north and made.west == west and made.zone == W.map) then
		made = made or {}
		O.party[map] = made
		made.north, made.west, made.zone, made.marks, made.list = north, west, W.map, ns.Party.Marks(map), nil
	end
	local marks = made.marks
	if #marks == 0 then return list end
	if made.list == list then return made.out end
	local out = made.out
	if out then wipe(out) else out = {}; made.out = out end
	for i, other in ipairs(list) do out[i] = other end
	for _, other in ipairs(marks) do out[#out + 1] = other end
	made.list = list
	return out
end
if Shy.Memory then
	Shy.Memory.Cache("Quest pins: marks gathered off the route", ns.OTHERS.Forget, function() return ns.OTHERS.count end)
end

-- Everything on a zone map besides the route, for both maps: { stop, x, y, kind }, x and y as fractions.
--   covered: from Covers; what is found here is added. marked: from Theirs. mini: for the minimap.
--   within: one zone of the continent shown (its catch-up steps are the continent's own).
--   pass: the world map's gather (MapPass), for GoalsOn.
-- Quest givers, turn-ins and objectives the other quest addon marks on that map with its own setting on are left
-- to it (Yield.lua); the route, errands and catch-up steps stay.
local function Others(map, covered, marked, mini, within, pass)
	local O = ns.OTHERS
	local key = not within and map * 2 + (mini and 1 or 0)
	if key then
		local kept = O.Kept(key, map, mini, covered, marked)
		if kept then return O.Party(kept, map, mini) end
	end
	local list = {}
	local Given = O.Given
	-- Optional catch-up steps off the route (R.offered): the guide's mark with no number and no line.
	for _, stop in ipairs(within and ns.LEGS.none or R.offered) do
		for _, action in ipairs(stop.actions) do covered[action.kind .. action.id] = true end
		local x, y = Spot(map, stop)
		if x then
			ns.StopKey(stop, "catch")
			list[#list + 1] = { stop = stop, x = x, y = y, kind = "guide" }
		end
	end
	-- Errand NPCs (vendor, trainer) without a route number, under their own sign.
	for _, stop in ipairs(R.stops) do
		if stop.kind == "errand" and stop.mark and stop.map == map and stop.x and not covered["errand" .. stop.errand] then
			ns.StopKey(stop, "errand")
			list[#list + 1] = { stop = stop, x = stop.x / UNITS, y = stop.y / UNITS, kind = ns.StopMark(stop) }
		end
	end
	for _, stop in ipairs(StopsOn(map, covered)) do
		-- Guide only (Route.lua, WithoutExtras): quests the guide skips get no pin, except failed
		-- quests, ones whose starting item is held, and class quests (G.Uses).
		local skipped = R.offGuide and stop.kind == "pickup"
		for _, action in ipairs(stop.actions) do
			local quest = D.Quest(action.id)
			if action.failed or action.held or (quest and quest.classes) then skipped = false end
		end
		-- (Skipped while a guide was followed: gone, its marks with it. Route.lua, R.Skip.)
		local kept = R.Unskipped(stop, "gone")
		if kept then stop = kept else skipped = true end
		if not skipped and not Given(stop.kind, mini) then
			list[#list + 1] = { stop = stop, x = stop.x / UNITS, y = stop.y / UNITS, kind = stop.kind }
		end
	end
	if T.db.goals and not Given("goal", mini) then
		for _, stop in ipairs(GoalsOn(map, marked, covered, pass)) do
			list[#list + 1] = { stop = stop, x = stop.x / UNITS, y = stop.y / UNITS, kind = "goal" }
		end
	end
	if key then O.Keep(key, covered, marked, list) end
	-- What the party's members are on (Party.lua).
	return O.Party(list, map, mini)
end

-- A dungeon run keeps the minimap to itself: of everything Others found, only marks for the quests the run asks
-- for, each with just those quests. The route is the run's already. Returns the list as it shows then.
local function RunOnly(list)
	if not R.Running() then return list end
	local asks, kept = G.Asks(G.current), {}
	local function Wanted(action)
		local id = action.id
		return asks.accept[id] or asks.turnin[id] or asks.complete[id] or asks.collect[id]
	end
	for _, other in ipairs(list) do
		local stop = other.stop
		local own = {}
		for _, action in ipairs(not stop.party and stop.actions or ns.LEGS.none) do
			if Wanted(action) then own[#own + 1] = action end
		end
		if #own == (stop.actions and #stop.actions or 0) and #own > 0 then
			kept[#kept + 1] = other
		elseif #own > 0 then
			-- (A giver with other quests besides: shown with the run's alone.)
			local kind = other.kind
			if kind == "pickup" or kind == "turnin" then
				kind = own[1].kind
				for _, action in ipairs(own) do
					if action.kind == "turnin" then kind = "turnin" end
				end
			end
			local only = setmetatable({ actions = own, kind = kind }, { __index = stop })
			kept[#kept + 1] = { stop = only, x = other.x, y = other.y, kind = kind }
		end
	end
	return kept
end

-- Merge marks of one kind that would overlap (near(a, b) of two Others entries). Zones and catch-up
-- steps never merge. Each group: { kind, at (its first entry), stop (merged), lit }.
-- memo: the last grouping, given back while the same entries stand, each as lit, and what `near` reads is the same
-- (memo.a to memo.d, set by the caller).
local function Grouped(list, leading, near, memo)
	local lits = memo and memo.lits
	if memo then
		local entries = memo.entries
		local same = memo.groups ~= nil and memo.n == #list and memo.a == memo.wasA and memo.b == memo.wasB
			and memo.c == memo.wasC and memo.d == memo.wasD
		for i, other in ipairs(list) do
			local lit = other.stop.chosen or (leading ~= nil and other.kind ~= "zone" and leading(other.stop)) or false
			if lits[i] ~= lit or entries[i] ~= other then lits[i], entries[i], same = lit, other, false end
		end
		if same then return memo.groups end
		memo.n, memo.wasA, memo.wasB, memo.wasC, memo.wasD = #list, memo.a, memo.b, memo.c, memo.d
	end
	-- (With a memo, its list and its groups are used again: the last grouping is let go here.)
	local groups, pool, used = {}, nil, 0
	if memo then
		memo.list, memo.pool = memo.list or {}, memo.pool or {}
		groups, pool = memo.list, memo.pool
		wipe(groups)
	end
	for i, other in ipairs(list) do
		local lit
		if lits then
			lit = lits[i]
		else
			lit = other.stop.chosen or (leading ~= nil and other.kind ~= "zone" and leading(other.stop)) or false
		end
		local home
		if other.kind ~= "zone" and not other.stop.offered then
			for _, group in ipairs(groups) do
				-- (A party member's objective merges only with another of theirs.)
				if group.kind == other.kind and not group.at.stop.party == not other.stop.party and near(group.at, other) then
					home = group
					break
				end
			end
		end
		if home then
			home.stops[#home.stops + 1] = other.stop
			home.lit = home.lit or lit
		elseif pool then
			used = used + 1
			local group = pool[used]
			if not group then
				group = { stops = {} }
				pool[used] = group
			end
			group.kind, group.at, group.lit, group.stop = other.kind, other, lit, nil
			wipe(group.stops)
			group.stops[1] = other.stop
			groups[#groups + 1] = group
		else
			groups[#groups + 1] = { kind = other.kind, at = other, stops = { other.stop }, lit = lit }
		end
	end
	for _, group in ipairs(groups) do
		-- (A merged stop keeps its members: its own list, not the pooled group's.)
		group.stop = #group.stops == 1 and group.stops[1] or Together(pool and { unpack(group.stops) } or group.stops)
	end
	if memo then memo.groups = groups end
	return groups
end

-- The lit route: every leg up to one place, while the mouse is on its pin or its card row, or while its
-- pin is clicked.
local laid = {}                        -- the last layout: shown, walk, spots, scale, unit, and the map and its places' count (LayMap)
-- A laying's places, { x, y } (a pin's also weight, rim and .pin): the tables of the last laying, used again by the
-- next. taken, among, spotted: its lists, the same way.
laid.pairs, laid.taken, laid.among, laid.spotted = { used = 0 }, {}, {}, {}
function laid.Pair(x, y)
	local pairs_ = laid.pairs
	local used = pairs_.used + 1
	pairs_.used = used
	local pair = pairs_[used]
	if not pair then
		pair = {}
		pairs_[used] = pair
	end
	pair[1], pair[2], pair[3], pair[4], pair.pin = x, y, nil, nil, nil
	return pair
end
-- The world map's marks merged (Grouped's memo: a, b, c, d are whether the map is wide, its width, height and scale).
laid.grouping = { lits = {}, entries = {}, n = 0 }
function laid.Near(a, b)
	local by = laid.grouping
	if a.kind == "goal" and not by.a and a.stop.north and b.stop.north then
		return a.stop.continent == b.stop.continent and W.Between(a.stop.north, a.stop.west, b.stop.north, b.stop.west) < PIN.same
	end
	return ((a.x - b.x) * by.b / by.d) ^ 2 + ((a.y - b.y) * by.c / by.d) ^ 2 < (PIN.mapSize * PIN.together) ^ 2
end
local ask = { alpha = 0, want = 0 }    -- .stop: the stop lit (.hovered, else .kept: the clicked); current and target alpha
local askLayer                         -- holds its lines, so they fade together

-- Whether route pin `pin` (from Shown) is where `stop` is: the same route stop, a guide step done
-- there, or an action one of its steps has.
local function Asked(pin, stop)
	if pin.stop then return pin.stop == stop or (stop.key ~= nil and pin.stop.key == stop.key) end
	local index = stop.view and stop.view.step and stop.view.step.index
	local wanted = ask.wanted
	if not index then
		if wanted then wipe(wanted) else wanted = {}; ask.wanted = wanted end
		for _, action in ipairs(stop.actions or ns.LEGS.none) do wanted[action.kind .. action.id] = true end
	end
	for _, view in ipairs(pin.views) do
		if view.step.index == index then return true end
		if not index then
			for _, action in ipairs(view.actions) do
				if wanted[action.kind .. action.id] then return true end
			end
		end
	end
	return false
end

local function LayAsk()
	Begin(askPen, laid.unit or 1)
	local goal, last
	if ask.stop and laid.shown then
		for index, pin in ipairs(laid.shown) do
			if Asked(pin, ask.stop) then
				goal = index
				break
			end
		end
		-- Up to its first visit.
		for turn, index in ipairs(laid.walk) do
			if index == goal then
				last = turn
				break
			end
		end
	end
	-- Drawn over the standing legs at full strength, each leg a little finer than the one before. A line
	-- under the mouse (ask.leg) is lit alone, at the broadest.
	local first = 2
	if ask.stop and ask.leg and laid.walk and laid.walk[ask.leg] then first, last = ask.leg, ask.leg end
	for turn = first, last or 1 do
		local from, to = laid.walk[turn - 1], laid.walk[turn]
		local a, b = laid.spots[from], laid.spots[to]
		if a then
			local later, scale = first == last and 0 or (turn - 2) / (last - 1), laid.scale
			local LEGS = ns.LEGS
			local flow = LEGS.asking
			flow.room, flow.start, flow.goal, flow.later = PIN.mapSize * LEG.flowRoom * scale, laid.shown[from], laid.shown[to], later
			ns.VOYAGE.Leg(askPen, flow.start, flow.goal, LEGS.Scaled(LEGS.sa, a, scale), LEGS.Scaled(LEGS.sb, b, scale), 1, LEGS.AskFlow)
			flow.start, flow.goal = nil, nil
		end
	end
	Finish(askPen)
end

-- Light the route to a hovered stop on the world map (nil: the mouse left it), else to the clicked one's
-- (ns.KeepWay); with neither, fade it out. leg: the hovered stop is the end of the line under the mouse,
-- the walk's turn `leg`: that line alone is lit.
function ns.RevealWay(hovered, leg)
	ask.hovered = hovered
	-- (With nothing left to light, the line fades out as it was.)
	if hovered or ask.kept then ask.leg = hovered and leg or nil end
	if not askPen then return end
	if not layer:IsVisible() then look.owed = true end
	local stop = hovered or ask.kept
	if ask.want ~= (stop and 1 or 0) then look.Wake() end
	if stop then
		ask.stop, ask.want = stop, 1
		if layer:IsVisible() then LayAsk() end
	else
		ask.want = 0
		-- Nothing showed yet, so there is nothing to fade.
		if ask.alpha == 0 and ask.stop then
			ask.stop = nil
			LayAsk()
		end
	end
end

-- The clicked pin's stop (nil: none), whose route stays lit.
function ns.KeepWay(stop)
	-- (Laid again for every route built: a stop kept from one to the next is the same table.)
	if ask.kept == stop and ask.keptFor == R.built then return end
	ask.kept, ask.keptFor = stop, R.built
	ns.RevealWay(ask.hovered, ask.leg)
end

-- Lines under the mouse
-- A line takes no mouse, so the world map looks for the one under it (GroundOnMap, ten times a second):
-- the trail ("you") or a leg (its turn in the walk). The line under the mouse is lit alone (RevealWay's
-- leg), and so is the pin it leads to; its hover says where it goes and why (Says). On the addon's table:
-- this file has no local to spare.
--   LEGS.hovered: the line lit. LEGS.hoveredPin: the pin it leads to, lit as if hovered.
--   LEGS.BY: how a leg goes, by the sign of the place it sets out from (a walk where it has none).
ns.LEGS.BY = { flight = "Fly from %s", fly = "Fly from %s", zeppelin = "Fly from %s", sail = "Sail from %s",
	tram = "Ride from %s" }

-- The line at (x, y) of the map's layer, the edge of it within `reach` (both in canvas units).
function ns.LEGS.Hit(x, y, reach)
	if not youPen then return nil end
	local hit = Maps.Hit(youPen, x, y, reach) or Maps.Hit(youPen.link, x, y, reach)
	local pens = ns.LEGS.pens
	for turn = 2, pens.most or 0 do
		if hit then return hit end
		local pen = pens[turn]
		if pen and pen.sigCount then hit = Maps.Hit(pen, x, y, reach) end
	end
	return hit
end

-- The stop a line leads to and the pin it ends at; for a leg also the two route places (laid.shown's) it
-- runs between. Nothing for a line no longer laid.
function ns.LEGS.End(key)
	if key == "you" then
		local to = you.to
		return to and not to.off and to.stop or nil, to and to.pin
	end
	local walk = laid.walk
	if not (key and walk and walk[key] and walk[key - 1]) then return nil end
	local from, to = laid.shown[walk[key - 1]], laid.shown[walk[key]]
	if not (from and to) then return nil end
	local spot = laid.spots[walk[key]]
	return to.stands or Stands(to), spot and spot.pin, from, to
end

-- Yards walked from place a to place b: along the way over the ground where that is known.
function ns.LEGS.Yards(a, b)
	if not (a.north and b.north and a.continent == b.continent) then return nil end
	local kept = ns.LEGS.Path(a, b)
	if not kept then return W.Between(a.north, a.west, b.north, b.west) end
	local path, yards = kept.path, 0
	for i = 2, path.n do yards = yards + W.Between(path.north[i - 1], path.west[i - 1], path.north[i], path.west[i]) end
	return yards
end

-- Light the line `key` (nil: none), and the pin it ends at. Asked again after the map is laid again, as
-- the pins are taken anew: the one it ends at may be another.
function ns.LEGS.Light(key)
	local LEGS = ns.LEGS
	local stop, pin = LEGS.End(key)
	if not stop then key, pin = nil, nil end
	local before = LEGS.hovered
	if key == before and pin == LEGS.hoveredPin then return end
	if LEGS.hoveredPin ~= pin then
		if LEGS.hoveredPin and LEGS.hoveredPin ~= over.pin then LEGS.hoveredPin:SetHovered(false) end
		if pin then pin:SetHovered(true) end
	end
	LEGS.hovered, LEGS.hoveredPin = key, pin
	if key == before then return end
	if type(key) == "number" then
		ns.RevealWay(stop, key)
	elseif type(before) == "number" and ask.leg == before then
		-- (Only the light the line put up: a pin's own, taken since, stays.)
		ns.RevealWay(nil)
	end
end

-- How a leg's journey goes, in a few words ("Fly from 4, then walk"), and about how long it takes. Walks of
-- less than LEGS.stroll seconds are left out: crossing the dock isn't worth saying. nil, nil for a leg
-- walked the whole way, or one whose journey isn't known yet.
ns.LEGS.stroll = 30
ns.LEGS.VERBS = { walk = "walk", flight = "fly", boat = "sail", zeppelin = "take the zeppelin", airboat = "take the airship",
	tram = "take the tram", portal = "take the portal" }
function ns.LEGS.How(from, to)
	local LEGS = ns.LEGS
	local _, rides = LEGS.Path(LEGS.Setout(from), to)
	if not rides then return nil, nil end
	local said, carried = {}, false
	for i = 1, rides.n do
		local piece = rides[i]
		local verb = LEGS.VERBS[piece.by] or "travel"
		if piece.by ~= "walk" then carried = true end
		if said[#said] ~= verb and (piece.by ~= "walk" or (piece.seconds or 0) >= LEGS.stroll) then said[#said + 1] = verb end
	end
	if not carried or #said == 0 then return nil, nil end
	local words = said[1]:gsub("^%l", string.upper) .. " from " .. (from.number or "here")
	for i = 2, #said do words = words .. (i == #said and ", then " or ", ") .. said[i] end
	local minutes = rides.seconds and math.max(1, math.floor(rides.seconds / 60 + 0.5))
	return words, minutes and ("about %d min"):format(minutes) or nil
end

-- What the line `key` says: the hover of the pin it leads to, with how it gets there and how far it runs
-- (CardHover.Leg). Returns content, width; nil for none.
function ns.LEGS.Says(key)
	local LEGS = ns.LEGS
	local stop, _, from, to = LEGS.End(key)
	if not (stop and ns.CardHover and ns.CardHover.Leg) then return nil end
	if key == "you" then return ns.CardHover.Leg(stop, "From here", stop.yards and W.Far(stop), { Maps.TrailColor() }) end
	-- (A ride on the way: how it goes and how long it takes, as its journey has it. Else walked, and how far.)
	local how, long = LEGS.How(from, to)
	if how then return ns.CardHover.Leg(stop, how, long, LEGS.Color(stop)) end
	local start = from.stop
	local by = start and start.land and start.mark and LEGS.BY[start.mark]
	how = (by or "Walk from %s"):format(from.number or "here")
	-- (Carried: how far is the crossing's, not the walk's.)
	local far = not by and W.Yards(LEGS.Yards(LEGS.Setout(from), to)) or nil
	return ns.CardHover.Leg(stop, how, far ~= "" and far or nil, LEGS.Color(stop))
end

-- LayMap is split into several functions because Lua 5.1 (the game's) allows a function at most
-- 60 upvalues. Keep it split: adding upvalues to LayMap can stop the file from loading.

-- The route's legs on the world map: one per distinct pair of pins in walk order, over the ground,
-- each quiet in the color of what it leads to, later ones finer and fainter. Only pins that almost
-- touch (LEG.flowRoom) get none. Only the first LEGS.ahead of them with a line on this map stand; the
-- rest of the route is lit by its pin (LayAsk).
--   shown, walk: from Shown. spots: each pin's position in pin units. scale, unit: LayMap's.
-- Each leg has a pen of its own (LEGS.pens, by its turn) and is laid again only when what it is drawn from
-- changes: the map, the zoom, its turn (how strong it is), where its two pins stand, a flight's landing and
-- sign, its color, and the way over the ground known for it. The route is built again every few steps the
-- player takes and seldom changes a leg; a leg is many pieces, each told where its corners are, so one laid
-- again for nothing was most of the map's work, and most of what it left to collect.
-- (LEGS.leg is the leg's entry in the map's status: asking for its way tells it the way's state.)
function ns.LEGS.Kept(pen, turn, start, goal, a, b, scale, unit, path, rides, state)
	local LEGS = ns.LEGS
	local sig, was, n = pen.sigNext, pen.sig, 19
	local stop = start.stop
	local land = stop and stop.land
	sig[1], sig[2], sig[3], sig[4] = shownMap, scale, unit, turn
	sig[5], sig[6], sig[7] = a and a[1] or false, a and a[2] or false, ns.VOYAGE.Flown(start) or false
	sig[8], sig[9], sig[10] = b and b[1] or false, b and b[2] or false, b and b[4] or false
	sig[11], sig[12], sig[13] = stop and stop.mark or false, land and land.north or false, land and land.west or false
	sig[14], sig[15] = start.continent or false, goal.continent or false
	-- (Its way, its journey, or how it stands: one still to be known is nothing yet, whichever way it waits.)
	sig[16] = path or rides or ((state == "working" or state == "held") and "wait") or state or false
	if b then
		local color = LEGS.Color(goal.stands or Stands(goal))
		sig[17], sig[18], sig[19] = color[1], color[2], color[3]
	else
		n = 16
	end
	local same = n == pen.sigCount
	for i = 1, same and n or 0 do
		if sig[i] ~= was[i] then
			same = false
			break
		end
	end
	pen.sig, pen.sigNext, pen.sigCount = sig, was, n
	return same
end

-- A leg's pen with nothing on it. (sigCount: nil once cleared; false for a leg still to be laid, which may
-- show what it was.)
function ns.LEGS.Clear(pen, unit)
	if pen.sigCount == nil then return end
	Begin(pen, unit)
	Finish(pen)
	pen.sigCount = nil
end

-- What a laying of the legs uses again each time, so it makes nothing: the pairs looked at (done), a pin's place in
-- canvas units (sa, sb: Scaled), and the walk of the leg being laid (flowing, drawn by Flow) or lit (asking, AskFlow).
ns.LEGS.done, ns.LEGS.sa, ns.LEGS.sb, ns.LEGS.flowing, ns.LEGS.asking = {}, {}, {}, {}, {}
function ns.LEGS.Scaled(into, spot, scale)
	if not spot then return nil end
	into[1], into[2] = spot[1] * scale, spot[2] * scale
	return into
end
-- (No line between two pins too near each other for one.)
function ns.LEGS.Flow(ax, ay, bx, by)
	local LEGS = ns.LEGS
	local flow = LEGS.flowing
	if (bx - ax) ^ 2 + (by - ay) ^ 2 < flow.room ^ 2 then return end
	local goal = flow.goal
	LEGS.Draw(flow.pen, LEGS.Setout(flow.start), goal, ax, ay, bx, by, flow.strength, flow.thick, flow.thick, LEG.flowEnd,
		LEGS.Color(goal.stands or Stands(goal)))
end
function ns.LEGS.AskFlow(ax, ay, bx, by)
	local LEGS = ns.LEGS
	local flow = LEGS.asking
	if (bx - ax) ^ 2 + (by - ay) ^ 2 < flow.room ^ 2 then return end
	local goal = flow.goal
	LEGS.Draw(askPen, LEGS.Setout(flow.start), goal, ax, ay, bx, by, 1, LEGS.wide + LEGS.lit - LEGS.later * flow.later, LEGS.fine + LEGS.lit,
		LEG.askEnd, LEGS.Color(goal.stands or Stands(goal)), LEGS.glow)
end

-- Legs to lay are laid in their turn, the nearest first, until LEGS.budget milliseconds of the frame are
-- spent; the rest come in over the next frames (LEGS.more), each kept as it was meanwhile, or hidden if it
-- was laid on another map. Every leg is new on another map: laid at once, a turn of the map stuttered.
local function LayLegs(shown, walk, spots, scale, unit, began)
	local LEGS = ns.LEGS
	LEGS.ways.waiting, LEGS.riding, LEGS.hold, LEGS.laying = false, nil, nil, true
	local status, pens = LEGS.status, LEGS.pens
	status.n = 0
	local done = LEGS.done
	wipe(done)
	local coming, drew = 0, 0
	began = began or debugprofilestop()
	-- (Legs that stand so far, those looked at for it, and the last turn looked at.)
	local standing, looked, last = 0, 0, 1
	for turn = 2, #walk do
		if standing >= LEGS.ahead or looked >= LEGS.ahead * 2 then break end
		last = turn
		local from, to = walk[turn - 1], walk[turn]
		local a, b = spots[from], spots[to]
		local pen = pens[turn]
		if not pen then
			pen = Pen(layer, "TOPLEFT", layer, true)
			-- (A standing leg has no glow round it: that is a lit one's, LayAsk.)
			pen.quiet = true
			pen.sig, pen.sigNext, pen.leg = {}, {}, {}
			pens[turn] = pen
			pens.most = math.max(pens.most or 0, turn)
		end
		-- (A flight is its own line wherever it runs on this map, its master's pin on the map or not.)
		if (a or ns.VOYAGE.Flown(shown[from])) and not done[from * 1000 + to] then
			done[from * 1000 + to] = true
			looked = looked + 1
			local start, goal = shown[from], shown[to]
			-- (Told its state as its way is asked for: a leg with none to ask, a flight's, isn't listed.)
			local leg = pen.leg
			leg.stop, leg.number, leg.state = goal.stands or Stands(goal), goal.number, nil
			LEGS.leg = leg
			-- (The way to each of your next few steps is drawn whole, however many walks and rides it takes: a
			-- flight and the walk on from where it lands are one step's. How many steps is yours to say,
			-- LEGS.Steps. Nothing is asked of a leg past them: the loop ends before its way is asked for.)
			local path, rides, state = LEGS.Path(LEGS.Setout(start), goal)
			if LEGS.Kept(pen, turn, start, goal, a, b, scale, unit, path, rides, state) then
				-- (As it was laid.)
			elseif debugprofilestop() - began > LEGS.budget or (drew > 0 and look.Made()) then
				-- Its turn comes in a later frame: told it differs, so it is laid then.
				if pen.map ~= shownMap then LEGS.Clear(pen, unit) end
				pen.sigCount = false
				coming = coming + 1
			else
				drew = drew + 1
				pen.map = shownMap
				local later = math.min(1, (turn - 2) * LEG.flowFade)
				local strength, room = LEGS.near + (LEGS.far - LEGS.near) * later, PIN.mapSize * LEG.flowRoom * scale
				Begin(pen, unit)
				-- (Its strokes are its turn's, found under the mouse: ns.LEGS.Hit.)
				Maps.Tag(pen, turn)
				-- A flight or a crossing is its arc, then the walk on from where it lands (ns.VOYAGE).
				local flow = LEGS.flowing
				flow.pen, flow.start, flow.goal, flow.room, flow.strength = pen, start, goal, room, strength
				flow.thick = LEGS.wide - LEGS.later * later
				ns.VOYAGE.Leg(pen, start, goal, LEGS.Scaled(LEGS.sa, a, scale), LEGS.Scaled(LEGS.sb, b, scale), strength, LEGS.Flow)
				flow.pen, flow.start, flow.goal = nil, nil, nil
				Maps.Tag(pen, nil)
				Finish(pen)
			end
			LEGS.leg = nil
			-- (One with no line, its pins too near for one, is not one of the few: the next is looked at,
			-- twice as many at most.)
			-- (One still to be known is one of the few: nothing further is looked at in its place.)
			if pen.sigCount == false or pen.lines.used > 0 or leg.state == "working" or leg.state == "held" then standing = standing + 1 end
			if leg.state then
				status.n = status.n + 1
				status[status.n] = leg
			end
		else
			-- (No leg on this turn now: a pair already drawn, or a pin off the map.)
			LEGS.Clear(pen, unit)
		end
	end
	for turn = last + 1, pens.most or 0 do
		if pens[turn] then LEGS.Clear(pens[turn], unit) end
	end
	-- (The rest from the next frame on, from this layout: LEGS.more is this frame's time, GetTime the frame's own.)
	LEGS.more = coming > 0 and GetTime() or nil
	if LEGS.more then look.Wake() end
	-- (Held for this laying alone: whoever asks a way besides, a line's hover, is answered.)
	LEGS.hold, LEGS.laying = nil, nil
	if ns.Ways then ns.Ways.Update(status) end
	laid.shown, laid.walk, laid.spots, laid.scale, laid.unit = shown, walk, spots, scale, unit
	look.litGen = (look.litGen or 0) + 1
	-- The pins have been laid again: a lit line's pin is lit anew (or its line is gone).
	LEGS.Light(LEGS.hovered)
	LayAsk()
end

-- Town service marks (ServicesOn), each on its own place: nothing moves as other marks come and go.
-- A pin hung at cx, cy of the layer (its units, from its top left, y down), `weight` of a pin's size: from a point
-- on the layer, so the zoom carries it there, on the pin layer at laid.size (a pin's size on screen against the
-- map's window). Its hook is a region of the layer's own, made once a pin.
function laid.Hang(pin, cx, cy, weight)
	local at = pin.at
	if not at then
		at = layer:CreateTexture()
		at:SetSize(1, 1)
		pin.at = at
		pin:ClearAllPoints()
		pin:SetPoint("CENTER", at, "CENTER")
		pin.cx = nil
	end
	if pin.cx ~= cx or pin.cy ~= cy then
		at:ClearAllPoints()
		at:SetPoint("CENTER", layer, "TOPLEFT", cx, -cy)
		pin.cx, pin.cy = cx, cy
	end
	pin.weight = weight
end

-- A pin laid at px, py (pin units) and the town service pictures under it. A numbered pin wears its badge
-- (ns.StopBadge): what it is for, or the picture of the service it stands at, whose own picture then goes (run.at:
-- the services the pins stand at). A mark of `kind` with no point wearing a service's very picture (an errand at the
-- flight master) stands on the spot itself: that picture goes within the reach marks merge in (run.covers).
function laid.Badge(pin, stop, px, py, weight, kind, numbered)
	local run = laid.run
	local sign, tone, subject, place, badgeScale
	if numbered then
		sign, tone, subject, place = ns.StopBadge(stop)
		badgeScale = Maps.MARKER.map.badge / weight
		if place then run.at[#run.at + 1] = place end
	end
	local was = pin.was
	if not was or was.bSign ~= sign or was.bTone ~= tone or was.bSubject ~= subject or was.bScale ~= badgeScale then
		if numbered then
			pin:SetBadge(sign, tone, subject, badgeScale)
		else
			pin:SetBadge(nil)
		end
		if was then was.bSign, was.bTone, was.bSubject, was.bScale = sign, tone, subject, badgeScale end
	end
	pin.standsAt = place
	local picture = not pin.pointed and services[1] and Shy.Art.File(kind)
	if not picture then return end
	local reach = (PIN.mapSize * PIN.together) ^ 2
	local across, down = run.width / UNITS / run.scale, run.height / UNITS / run.scale
	for _, service in ipairs(services) do
		if Picture(service.kind) == picture and (service.x * across - px) ^ 2 + (service.y * down - py) ^ 2 < reach then
			run.covers[service] = true
		end
	end
end

-- Whether a service's picture is under a pin (laid.Badge).
function laid.Under(service)
	local run = laid.run
	if run.covers[service] then return true end
	for _, place in ipairs(run.at) do
		if SERVICE.Is(place, service.kind, service.map, service.x, service.y) then return true end
	end
	return false
end

-- Whether the map's layer is still the size it was laid at. (Within half a unit: the game works a size out from
-- the screen's, and a zoom may leave it a hair off.)
function laid.Sized(width, height)
	return laid.width ~= nil and math.abs(laid.width - width) < 0.5 and math.abs(laid.height - height) < 0.5
end

-- The services in the window round the view get a pin, and those out of it give theirs back. One that stays keeps its
-- pin as it is laid.
local function LayServices(width, height)
	local pool = servicePins
	local l, r, t, b = Maps.Seen(SERVICE.margin)
	if not l then l, r, t, b = -math.huge, math.huge, -math.huge, math.huge end
	pool.l, pool.r, pool.t, pool.b, pool.width, pool.height = l * UNITS, r * UNITS, t * UNITS, b * UNITS, width, height
	l, r, t, b = pool.l, pool.r, pool.t, pool.b
	pool.mark = (pool.mark or 0) + 1
	local mark = pool.mark
	for _, service in ipairs(services) do
		-- (One under a pin of ours is not drawn: laid.Badge.)
		if service.x >= l and service.x <= r and service.y >= t and service.y <= b and not laid.Under(service) then
			local picture = Picture(service.kind)
			-- (On the pins' layer, which the zoom doesn't scale: laid.size is a pin's size there.)
			local pin = pool.at[service]
			if not pin then
				pin = ServicePin(laid.pins)
				pool.at[service] = pin
			end
			pin.mark = mark
			-- (The same service, picture, size and map as it was laid for: it stands as it is. The route is built
			-- again for every bag change, and a town has dozens of these.)
			local was = pin.was
			if not was then
				was = {}
				pin.was = was
			end
			-- (A pin is hidden only as it is given back, which leaves it no service: no need to ask the game.)
			if pin.service ~= service or was.picture ~= picture or was.size ~= laid.size or was.width ~= width
				or was.height ~= height or was.on ~= laid.pins then
				pin.service = service
				if picture then
					UI.Mipped(pin.picture, picture)
					pin.picture:SetVertexColor(1, 1, 1)
				else
					-- No tracking icon for it: a steel dot.
					local steel = ns.MARK.steel
					UI.Mipped(pin.picture, ns.MEDIA .. "Dot")
					pin.picture:SetVertexColor(steel[1], steel[2], steel[3])
				end
				pin:SetScale(laid.size)
				laid.Hang(pin, service.x / UNITS * width, service.y / UNITS * height, 1)
				pin:Show()
				was.picture, was.size, was.width, was.height, was.on = picture, laid.size, width, height, laid.pins
			end
		end
	end
	for service, pin in pairs(pool.at) do
		if pin.mark ~= mark then ReleaseService(service) end
	end
end

-- A pan nearing the window's edge: a new window round the view. (While a laying is under way it lays its own.)
local function PanServices()
	local pool = servicePins
	if not pool.width or look.draw.stage or not next(pool.at) and #services == 0 then return end
	local l, r, t, b = Maps.Seen(SERVICE.edge)
	if l and (l * UNITS < pool.l or r * UNITS > pool.r or t * UNITS < pool.t or b * UNITS > pool.b) then
		LayServices(pool.width, pool.height)
	end
end
PanServices = Shy.Clocked("quest pins: services' window", PanServices)

-- The hovered pin's stop on one of the maps, if its light is wanted and the pin is still shown.
local function Asking(mini)
	local pin = over.pin
	if pin and not over.hushed and (over.mini or false) == mini and pin:IsShown() then return pin.stop end
	-- A quest under the mouse in the map's quest log lights the world map as a pin does (ns.LightQuest).
	if not mini then return over.log end
end

-- A kept pickup or guide step whose every task/pickup is already accepted or finished: drop it automatically.
local function StaleKeep(stop)
	if not stop or stop.kind == "found" then return false end
	if stop.view and stop.view.lines then
		local any = false
		for _, line in ipairs(stop.view.lines) do
			if not line.done then return false end
			any = true
		end
		if any then return true end
	end
	if stop.kind == "pickup" and stop.actions and stop.actions[1] then
		for _, action in ipairs(stop.actions) do
			if action.kind ~= "pickup" or (not L.Has(action.id) and not L.Done(action.id)) then
				return false
			end
		end
		return true
	end
	return false
end

-- The ground on the world map, for the layout LayMap left: the clicked pin's quests (with the note),
-- or a search result; over that the hovered pin's (no note); with neither, the leading stop's.
-- Nothing is drawn for the other quests (look.rest is kept for Ground.Map, which no longer reads it).
local function LightMap()
	if not layer or not layer:IsVisible() or not look.width then return end
	look.litGen = (look.litGen or 0) + 1
	local rest, width, height = look.rest, look.width, look.height
	if found and StaleKeep(found) then found = nil end
	if look.map and StaleKeep(look.map) then look.map, picked = nil, nil end
	local kept = look.map or found
	if kept then
		Note(NoteFor(kept, Shade(kept, false, rest, width, height, true)))
	else
		Note(nil)
	end
	local asked = Asking(false)
	if asked and asked ~= kept then
		-- An objective of a quest of several, pointed at (its mark, its row on the card or in the key): its
		-- own ground alone, in its shade.
		-- (Only what lights that objective alone has a key: Ground.Of.)
		local action = asked.objective and asked.key and asked.actions and asked.actions[1]
		local one = action and ns.Objective and ns.Objective(action.id, asked.objective)
		Shade(asked, false, rest, width, height, nil, one and one.shade)
	elseif not kept then
		Shade(look.headed or nil, true, rest, width, height)
	end
end

-- Each piece of the world map's work on the clock (the task manager): the time since `from`, under
-- `name`; the time now, for the next piece.
-- With the Lua memory it left (ns.lapHeap: where the last piece ended; ns.LapStart begins a run of them).
local function Lap(name, from)
	local now, heap = debugprofilestop(), collectgarbage("count")
	Shy.Clock(name):Lap(now - from, heap - (ns.lapHeap or heap))
	ns.lapHeap = heap
	return now
end
function ns.LapStart()
	ns.lapHeap = collectgarbage("count")
	return debugprofilestop()
end

-- Whether a stop stands where a stop of the route does whose ground the player is on (stop.among,
-- Route.lua). That spot is only the nearest of the ground's, so the minimap shows no pin and no way
-- there: it shows the ground, and its spawns as dots (Ground.ChooseMini). Not while the way there changes level
-- ahead (ns.LevelAhead): over its cave, the pin and the trail still lead the way in.
local function Inside(stop)
	if not (stop and stop.north) then return false end
	for _, each in ipairs(R.stops) do
		if each.among and not each.urgent and (each.kind == "goal" or each.kind == "guide" or each.farm)
			and each.north == stop.north and each.west == stop.west then
			return not ns.LevelAhead(stop)
		end
	end
	return false
end

-- zooming: told by a step of a zoom. All the map lays (which pins merge, the legs, the trail, the lit
-- ground: thousands of pieces, each told where its corners are) laid anew at every step, a zoom stuttered
-- and left megabytes to collect. A step lays nothing: the pins hang from their places (laid.Hang), so the
-- zoom carries them, at their size on screen, and the lines grow and shrink with the map. All of it is laid
-- as it should be once the zoom has rested (LEGS.relay), the pins' growth with the zoom too: LEGS.settle
-- seconds on while the lines' width on screen is within LEGS.loose times what it should be, LEGS.pause where
-- it is further off. (Laid whole at every step past LEGS.loose, a turn of the wheel to and fro laid the map
-- several times a second, a leg's hundreds of pieces each time.)
-- The world map is gathered and laid in turns (look.draw), so a change never holds a frame long: your own step and
-- the trail to it first, then the route's legs, then the marks off the route, then the rest. A turn ends once
-- look.TURN milliseconds of the frame are spent, or once the route's pins are laid and the turn has made look.MADE KB
-- (a zone's first sight made hundreds in the frame you crossed into it). The map's frame takes the next. What stands
-- on the map stays until its turn lays it again, so nothing blinks. A new route starts over; a new size or zoom lays
-- again from the route's pins.
--   look.draw: stage, the next to run (nil: all done); gather, the marks off the route are still to gather;
--   full, a whole drawing (look.Seen once it is done).
--   look.heap: the memory in use as the turn under way began (nil between turns).
--   laid.run: what the turns of one laying share.
look.TURN, look.MADE = 3, 12
look.draw = { stage = false, gather = false, full = false, spread = false }
-- Whether the turn under way has made its share of memory.
function look.Made()
	return look.heap ~= nil and look.draw.spread and collectgarbage("count") - look.heap >= look.MADE
end
-- Whether the turn under way, begun at `from`, is spent.
function look.Over(from)
	return debugprofilestop() - from >= look.TURN or look.Made()
end
laid.run = { walkers = {}, heading = false, led = false, headed = false, away = false, picked = false, youLaid = false,
	covered = false, marked = false, guided = false, covers = {}, at = {}, groups = false, groupAt = false,
	routeAt = false, leadIndex = false }

-- Place the next pin for `stop` at (x, y) of the map. A lit pin is full size, others by WEIGHT.
-- Returns { x, y, weight, rim }; rim is how far from its middle a line to it stops.
-- On a zone map a pin is always exactly on its place: making room there moved pins with the zoom.
-- Only continent maps use Clear. way: a route place, which only avoids other route places.
function laid.Place(stop, x, y, kind, lit, count, way)
	local run = laid.run
	local weight = lit and 1 or WEIGHT[kind] or 1
	local pin = mapPins:Next()
	-- The game's own picture of the body stands over every pin: the body's mark goes over that.
	local level = stop.urgent and Maps.PinLevel("PIN_FRAME_LEVEL_CORPSE") + 1 or laid.pins:GetFrameLevel() + pin.rise
	if pin:GetFrameLevel() ~= level then pin:SetFrameLevel(level) end
	local sized = laid.size * weight
	local alpha = stop.party and 0.75 or 1
	-- A quest stop at a vendor wears the buy sign (stop.mark).
	local drawn = kind == "goal" and stop.mark == "buy" and "buy" or kind
	local tone, mood, letter, under = ns.StopTone(stop), ns.StopMood(stop), ns.StopLetter(stop, kind), ns.Underground(stop)
	local held = Holds(stop, picked)
	lit = lit and true or false
	local was = pin.was
	if not was then
		was = { shown = false }
		pin.was = was
	end
	-- Scale before Set: a mark picks its sheet by on-screen size.
	if was.sized ~= sized then
		pin:SetScale(sized)
		was.sized = sized
	end
	pin:Set(drawn, lit, count, tone)
	-- A party member's objective stands back from our own.
	if was.alpha ~= alpha then
		pin:SetAlpha(alpha)
		was.alpha = alpha
	end
	if was.mood ~= mood then
		pin:SetMood(mood)
		was.mood = mood
	end
	if was.letter ~= letter then
		pin:SetLetter(letter)
		was.letter = letter
	end
	if was.under ~= under then
		pin:SetUnder(under)
		was.under = under
	end
	local scale, taken = run.scale, laid.taken
	local px, py = x * run.width / scale, y * run.height / scale
	if run.wide then
		local list = way and laid.among or taken
		px, py = Clear(list, px, py, run.room * (1 + weight) / 2)
		local pair = laid.Pair(px, py)
		list[#list + 1] = pair
		if way then taken[#taken + 1] = pair end
	else
		taken[#taken + 1] = laid.Pair(px, py)
	end
	pin.stop, pin.picked = stop, held
	if was.picked ~= held then
		pin:SetPicked(held)
		was.picked = held
	end
	if held then run.picked = stop end
	Walkers(stop, lit, run.walkers)
	laid.Badge(pin, stop, px, py, weight, drawn, kind == "step" and count ~= nil)
	laid.Hang(pin, px * scale, py * scale, weight)
	if not was.shown then
		pin:Show()
		was.shown = true
	end
	if stop.tone == "body" then laid.body = true end
	local pointed = kind == "step" or kind == "zone"
	local spot = laid.Pair(px, py)
	spot[3], spot[4], spot.pin = weight, pointed and 0 or PIN.mapSize * LEG.rim * weight, pin
	return spot
end

-- Where the trail runs, from what the laying has led to so far. Another table than the trail's now (it is laid again
-- for another): of two, used in turn.
look.tos = { {}, {} }
function look.YouTo()
	local run = laid.run
	if run.finding then return nil end
	local heading, scale = run.heading, run.scale
	local to = look.tos[you.to == look.tos[1] and 2 or 1]
	wipe(to)
	to.from, to.unit = PIN.mapSize * LEG.youRoom * scale, run.unit
	if heading then
		to.x, to.y, to.rim, to.stop, to.pin = heading[1] * scale, heading[2] * scale, heading[4] * scale, run.led or nil, heading.pin
		return to
	end
	-- Nothing on this map leads: the place that does is somewhere else (the player in a city, the next
	-- step outside its gate). The trail runs to where the way there leaves the map.
	local away, lead = run.away, R.stops[1]
	if not (away and away.north) and lead and lead.kind ~= "zone" and lead.kind ~= "fly" and lead.kind ~= "errand" and lead.north
		and not Inside(lead) then
		away = lead
	end
	if away and away.north and away.continent == W.continent then
		to.off, to.stop = true, away
		return to
	end
end
function look.SameTo(a, b)
	if a == nil or b == nil then return a == b end
	return a.x == b.x and a.y == b.y and a.rim == b.rim and a.from == b.from and a.unit == b.unit and a.stop == b.stop
		and a.pin == b.pin and a.off == b.off
end

-- The route's places as this map shows them (Shown): kept while the places, how they merge and the map's layout are
-- the same (the route's places and their positions on the map stand for as long as the route). A zoom asks only
-- whether they merge as they did.
look.shown = { of = {}, heads = {} }
function look.Near(pin, place)
	local at = look.shown
	if at.reach then return W.Between(pin.north, pin.west, place.north, place.west) < at.reach end
	-- A map with no world size (the world map): by map position.
	return pin.x ~= nil and place.x ~= nil
		and ((place.x - pin.x) * at.width / at.scale) ^ 2 + ((place.y - pin.y) * at.height / at.scale) ^ 2 < (PIN.mapSize * PIN.merge) ^ 2
end
function look.Merged(width, height, scale, canvas)
	local run, kept, LEGS = laid.run, look.shown, ns.LEGS
	local wide = run.wide
	-- A zone map never merges them; a continent map merges those within a pin's reach in yards, which also works for
	-- places off the map.
	local span = kept.spanYards
	if kept.spanMap ~= shownMap then
		local c1, n1, w1 = W.ToWorld(shownMap, 0, 5000)
		local c2, n2, w2 = W.ToWorld(shownMap, UNITS, 5000)
		span = (c1 and c2) and W.Between(n1, w1, n2, w2) or false
		kept.spanMap, kept.spanYards = shownMap, span
	end
	local reach = span and PIN.mapSize * PIN.merge * scale / width * span or nil
	-- (Yards of ground to a unit of screen: few enough, and a way's halls and stairs can be seen. LEGS.Path.)
	LEGS.floors = span ~= false and span / (width * canvas) <= LEGS.floorsAt
	if not (kept.places == wayPlaces and kept.walk == wayWalk and kept.map == shownMap and kept.wide == wide) then
		kept.places, kept.walk, kept.map, kept.wide, kept.pins = wayPlaces, wayWalk, shownMap, wide, nil
	elseif not wide or (kept.reach == reach and kept.width == width and kept.height == height and kept.scale == scale) then
		return kept.pins, kept.turns
	end
	kept.reach, kept.width, kept.height, kept.scale = reach, width, height, scale
	kept.pins, kept.turns = Shown(wayPlaces, wayWalk, wide and look.Near or nil, kept)
	return kept.pins, kept.turns
end

-- The first turn of a laying: the map's layout, the route's own pins, the live step's path, and the trail where a pin
-- of the route leads. false: there is nothing to lay at (the map has no size yet).
function look.LayRoute(from)
	local run, LEGS = laid.run, ns.LEGS
	local lap = ns.LapStart()
	from = from or lap
	local spots = laid.spotted   -- each route pin's position (nil for a place off this map)
	if not run.routeAt then
		local width, height = layer:GetWidth(), layer:GetHeight()
		-- (The canvas of whatever draws the map: the game's, or ShyMaps' view.)
		local canvas = Maps.Canvas():GetCanvasScale()
		-- The map is shown before it has a size (and Lua 5.1 errors on a division by zero); LayMap runs
		-- again when the size is set.
		if width <= 0 or height <= 0 or canvas <= 0 then
			-- (Laid at no size: whatever size comes is another, laid.Sized.)
			laid.width = nil
			return false
		end
		-- Undo the canvas scale so pins keep their on-screen size, plus PIN.grow as the map zooms in.
		-- Positions below are in pin units.
		local grow = Grown(Maps.Canvas():GetCanvasZoomPercent(), PIN.grow)
		local scale = T.db.pinSize * grow / canvas
		local unit = grow / canvas   -- one line pixel in canvas units; lines grow with the pins
		laid.width, laid.height = width, height
		laid.body = false
		-- (The pins' layer isn't zoomed: their scale there is the pins' own, with the zoom's growth as it now stands.)
		local pinEff = laid.pins:GetEffectiveScale()
		laid.size = scale * layer:GetEffectiveScale() / pinEff
		run.width, run.height, run.canvas, run.grow, run.scale, run.unit, run.pinEff = width, height, canvas, grow, scale, unit, pinEff
		LEGS.relay = nil
		run.wide, run.room = Wide(shownMap), PIN.mapSize * PIN.room
		-- (The leading pin's place and its stop, the stop whose spawns are lit, the lit place off this map, the pin clicked.)
		run.heading, run.led, run.headed, run.away, run.picked, run.youLaid = false, false, false, false, false, false
		run.groups, run.groupAt = false, false
		-- What a search found is on show (ns.ShowOnMap): the map is for looking at that, and at nothing else. Your
		-- route's lines stand down (no leg is laid, so none of their ways is asked of the ground, and no trail), and no
		-- line is drawn to it either: its place and its ground are the picture. A way there is the route's to draw, once
		-- it is put on it (the finder's "Take me there").
		run.finding = found ~= nil and found.kind == "found"
		ns.WalkersClear(run.walkers)
		wipe(run.covers)
		wipe(run.at)
		mapPins.used = 0
		-- (Every place and list here is laid.Pair's and laid's own, used again at the next laying.)
		laid.pairs.used = 0
		local taken = laid.taken
		wipe(taken)
		for i, spot in ipairs(theirs) do
			taken[i] = laid.Pair(spot[1] * width / scale, spot[2] * height / scale)
		end
		wipe(laid.among)
		run.shown, run.walk = look.Merged(width, height, scale, canvas)
		local live = Live()
		run.leading = Leading(steps)
		lap = Lap("world map laid: the route's places merged", lap)
		lines.used = 0
		-- The live step's own path, on every map.
		for _, step in ipairs(steps) do
			-- canvas / grow: its lines grow with the pins.
			if step.view and step.view.step.index == live then DrawWay(step.view, width, height, canvas / grow) end
		end
		HideRest(lines)
		lap = Lap("world map laid: the live step's path", lap)
		wipe(spots)
		-- Place the leading pin first so the lit step and its trail are always up in the first turn.
		local leadIndex = false
		for index, pin in ipairs(run.shown) do
			if pin.lit then
				leadIndex = index
				if pin.x then
					local stop = Stands(pin)
					pin.stands = stop
					if Inside(stop) then
						run.headed = stop
					else
						spots[index] = laid.Place(stop, pin.x, pin.y, "step", true, pin.number, true)
						run.heading, run.headed, run.led = spots[index], stop, stop
					end
				else
					run.away = Stands(pin) or false
				end
				break
			end
		end
		run.routeAt, run.leadIndex = 1, leadIndex
	end
	local at, placed, leadIndex = run.routeAt, 0, run.leadIndex
	while run.shown[at] do
		local index = at
		at = at + 1
		if index ~= leadIndex then
			local pin = run.shown[index]
			if pin.x then
				local stop = Stands(pin)
				-- (Kept for the legs' colors.)
				pin.stands = stop
				if not T.db.goals and not pin.lit and Objective(stop) then
					-- Objectives switched off (the map's filter): the route's places that are only objectives go,
					-- all but the one led to, which the trail and the arrow still point at.
					spots[index] = nil
				elseif Inside(stop) then
					-- On the ground of this place: its outline and its spawns are the picture, as on the minimap, and
					-- no pin stands on it nor a line runs to or from it.
					if pin.lit and not run.headed then run.headed = stop end
				else
					spots[index] = laid.Place(stop, pin.x, pin.y, "step", pin.lit, pin.number, true)
					if pin.lit and not run.heading then run.heading, run.headed, run.led = spots[index], stop, stop end
				end
			elseif pin.lit and not run.away then
				run.away = Stands(pin) or false
			end
			placed = placed + 1
			if placed % 2 == 0 and run.shown[at] and look.Over(from) then
				run.routeAt = at
				break
			end
		end
	end
	lap = Lap("world map laid: the route's pins", lap)
	-- A pin of the route leads: the trail to it now. (Where a mark off the route leads, it comes with those.)
	if run.heading and not run.youLaid then
		you.to, run.youLaid = look.YouTo(), true
		LayYou()
		lap = Lap("world map laid: the trail", lap)
	end
	if run.shown[at] then
		run.routeAt = at
		look.draw.stage = look.LAY
		return
	end
	run.routeAt, run.leadIndex = false, false
	local stepSig = shownMap or 0
	for i = 1, #run.shown do
		local spot = spots[i]
		if spot then stepSig = stepSig + i * (math.floor(spot[1] * run.scale) * 3 + math.floor(spot[2] * run.scale) * 7) end
	end
	if stepSig ~= laid.stepSig then
		laid.stepSig = stepSig
		laid.stepGen = (laid.stepGen or 0) + 1
	end
	LEGS.relay = nil
	-- And the ground it leads to, lit: what the eye goes to doesn't wait for the marks off the route. (Looked at again
	-- at the laying's end, LayLit: it stands where nothing else leads. A clicked pin's ground waits for it: whether it
	-- is still on show is known then.)
	if run.headed and not (look.map or found) and not look.Over(from) then
		look.headed, look.rest, look.width, look.height = run.headed, T.db.goals, run.width, run.height
		look.late, look.litOn = false, shownMap
		LightMap()
		Lap("world map laid: the lit ground", lap)
	end
end

-- Whether a numbered route step marker on the world map covers canvas point (x, y), so Ground omits a duplicate spot icon.
function ns.MapStepGen()
	return laid.stepGen or 0
end
function ns.MapStepCovers(map, x, y)
	local run = laid.run
	local shown, spots, scale = run.shown, laid.spotted, run.scale
	if not (layer and layer:IsVisible() and shownMap == map and shown and spots and scale) then return false end
	local reach2 = (PIN.mapSize * PIN.together * scale) ^ 2
	for i = 1, #shown do
		local spot = spots[i]
		if spot then
			local dx, dy = x - spot[1] * scale, y - spot[2] * scale
			if dx * dx + dy * dy <= reach2 then return true end
		end
	end
	return false
end

-- The route's legs. (The frame's share counts from where this turn began: the pins may have had it all.)
function look.LayLegs(from)
	local run = laid.run
	local lap = ns.LapStart()
	LayLegs(run.shown, run.finding and ns.LEGS.none or run.walk, laid.spotted, run.scale, run.unit, from)
	laid.map = shownMap
	Lap("world map laid: the legs", lap)
end

-- The marks off the route, overlapping marks of one kind merged (Grouped), placed in turns of their own: a few in the
-- turn this is reached, the rest from the next frame on, until look.TURN milliseconds have gone since `from` each
-- time. On a zone map objectives merge only within PIN.same yards, so marks don't come and go with the zoom.
-- (run.groups: those merged for this laying, run.groupAt the next to place; false until merged.)
function look.LayOthers(from)
	local run = laid.run
	local lap = ns.LapStart()
	local groups = run.groups
	if not groups then
		local grouping = laid.grouping
		grouping.a, grouping.b, grouping.c, grouping.d = run.wide or false, run.width, run.height, run.scale
		groups = Grouped(others, run.leading, laid.Near, grouping)
		run.groups, run.groupAt = groups, 1
	end
	local at = run.groupAt
	while groups[at] do
		local group = groups[at]
		at = at + 1
		if Inside(group.stop) then
			if group.lit and not run.headed then run.headed = group.stop end
		else
			local spot = laid.Place(group.stop, group.at.x, group.at.y, group.kind, group.lit, group.at.count)
			-- A chosen stop leads whatever else is lit.
			if group.lit and (not run.heading or group.stop.chosen) then run.heading, run.headed, run.led = spot, group.stop, group.stop end
		end
		if groups[at] and look.Over(from) then
			run.groupAt = at
			look.draw.stage = look.OTHERS
			Lap("world map laid: the other pins", lap)
			return
		end
	end
	run.groups, run.groupAt = false, false
	Lap("world map laid: the other pins", lap)
end

-- The leading stop's own mark, where nothing laid covers it; the pins not laid again go.
function look.LayLead()
	local run = laid.run
	local lap = ns.LapStart()
	local width, height, scale = run.width, run.height, run.scale
	-- The leading stop always has a pin: if nothing above covers it, it gets its own lit mark, or
	-- the trail runs to the game's marker for that quest (where the stop is on it: one that stands on
	-- the nearest ground of its own, lead.stands, is somewhere else).
	-- A stop the arrow was pointed at takes the trail, whatever leads.
	local pointed = you.Pointed()
	if not run.heading or pointed then
		local lead = pointed or R.stops[1]
		local x, y
		if lead and lead.kind ~= "zone" and lead.north and not Inside(lead) then x, y = PlaceOnMap(lead) end
		run.led = x and lead or false
		if x and lead.kind == "goal" and theirMarks[lead.actions[1].id] and not lead.stands then
			run.heading = laid.Pair(x * width / scale, y * height / scale)
			run.heading[3], run.heading[4] = 1, PIN.mapSize * LEG.rim
		elseif x then
			ns.StopKey(lead, "lead")
			run.heading = laid.Place(lead, x, y, ns.StopMark(lead), true)
		end
	end
	-- With no lit pin here the leading stop's spawns may still be on this map.
	run.headed = Headed(run.headed or nil) or false
	mapPins:Done()
	Lap("world map laid: the leading pin", lap)
end

-- Who walks.
function look.LayWalkers()
	local run = laid.run
	local lap = ns.LapStart()
	-- canvas / grow: as the step's own path.
	LayWalks(run.walkers, run.width, run.height, run.canvas / run.grow)
	Lap("world map laid: who walks", lap)
end

-- The trail where it changed, and what the map's lights are laid for.
function look.LayTrail()
	local run = laid.run
	local lap = ns.LapStart()
	-- (Laid already in the first turn, to the same place: it stands.)
	local to = look.YouTo()
	if not (run.youLaid and look.SameTo(to, you.to)) then
		you.to = to
		LayYou()
	end
	Lap("world map laid: the trail", lap)
	-- A clicked pin on neither map any more is dropped; one the minimap still has stays.
	look.map = run.picked
	if not run.picked and not look.mini then picked = nil end
	ns.KeepWay(run.picked or nil)
	look.headed, look.rest, look.width, look.height = run.headed, T.db.goals, run.width, run.height
end

-- The laying's own last turn: the lit ground (laid in turns of its own, Ground.Map) and the services.
function look.LayLit(from)
	local run, LEGS = laid.run, ns.LEGS
	local lap = ns.LapStart()
	-- The turn's share spent on the pins: the lit ground is laid in the next frame (look.late; the map's
	-- frame lays it), out of sight meanwhile where it lies on another map.
	if debugprofilestop() - from > LEGS.budget then
		if look.litOn ~= shownMap and Ground and Ground.Away then Ground.Away() end
		look.late = true
		look.Wake()
	else
		look.late, look.litOn = false, shownMap
		LightMap()
	end
	lap = Lap("world map laid: the lit ground", lap)

	-- Last: the pins have said which they stand on (laid.Badge).
	LayServices(run.width, run.height)
	Lap("world map laid: the services", lap)
end

-- Lay the map again from the route's pins (a new size, a zoom come to rest, a pin clicked). zooming: told by a step
-- of a zoom. All the map lays (which pins merge, the legs, the trail, the lit ground: thousands of pieces, each told
-- where its corners are) laid anew at every step, a zoom stuttered and left megabytes to collect. A step lays
-- nothing: the pins hang from their places (laid.Hang), so the zoom carries them, at their size on screen, and the
-- lines grow and shrink with the map. All of it is laid as it should be once the zoom has rested (LEGS.relay), the
-- pins' growth with the zoom too: LEGS.settle seconds on while the lines' width on screen is within LEGS.loose times
-- what it should be, LEGS.pause where it is further off. (Laid whole at every step past LEGS.loose, a turn of the
-- wheel to and fro laid the map several times a second, a leg's hundreds of pieces each time.)
local function LayMap(zooming)
	if not layer or not layer:IsVisible() or not shownMap then
		look.owed = true
		return
	end
	if zooming and laid.map == shownMap and laid.unit then
		local width, height = layer:GetWidth(), layer:GetHeight()
		local canvas = Maps.Canvas():GetCanvasScale()
		if width > 0 and height > 0 and canvas > 0 and laid.Sized(width, height) then
			local LEGS = ns.LEGS
			local unit = Grown(Maps.Canvas():GetCanvasZoomPercent(), PIN.grow) / canvas
			local near = unit / laid.unit < LEGS.loose and laid.unit / unit < LEGS.loose
			LEGS.relay = GetTime() + (near and LEGS.settle or LEGS.pause)
			look.Wake()
			return
		end
	end
	local draw = look.draw
	if not draw.stage or draw.stage >= look.LAY then
		draw.stage = look.LAY
		laid.run.routeAt = false
	end
	look.Turn()
end
-- Whether a zoom came to rest where the map was laid: the same map, size and zoom, so the pins' size and every line's
-- width are as laid. Nothing is laid again then (a wheel turned in and back out). Not while a laying is under way.
function look.Unzoomed()
	if look.draw.stage or not (layer and shownMap and laid.map == shownMap and laid.unit and laid.width) then return false end
	local canvas = Maps.Canvas():GetCanvasScale()
	if canvas <= 0 or not laid.Sized(layer:GetWidth(), layer:GetHeight()) then return false end
	return Grown(Maps.Canvas():GetCanvasZoomPercent(), PIN.grow) / canvas == laid.unit
end

-- What the maps' gathers chose, good until the route is built again (ns.ApplyPins): by the map shown,
-- { map, bests = R.Best's choice by its key (one for every map), grounds = the maps each objective's ground is on
-- (GoalsOn), spots = { x, y, yards } or false by map and objective }. A map opened again, or turned to and back,
-- chooses nothing twice; a continent chooses nothing its zone's map has.
local passes, bests, grounds = {}, {}, {}
if Shy.Memory then
	Shy.Memory.Cache("Quest pins: the maps each objective's ground is on", function() wipe(grounds) end, function()
		local count = 0
		for _ in pairs(grounds) do count = count + 1 end
		return count
	end)
end
local function MapPass(map)
	local pass = passes[map]
	if not pass then
		pass = { map = map, bests = bests, grounds = grounds, spots = {}, chose = {} }
		passes[map] = pass
	end
	return pass
end

-- Whether a map's gather has nothing left to ask of the route: no objectives to mark, or what it found stands.
function look.Asks(pass, map, covered, marked, mini)
	local slot = mini and 2 or 1
	local at = pass.chose[slot]
	if at then return at == true end
	local O = ns.OTHERS
	if not (T.db.goals and covered) or O.Given("goal", mini) or O.Kept(map * 2 + (mini and 1 or 0), map, mini, covered, marked) then
		pass.chose[slot] = true
		return true
	end
	pass.chose[slot] = 1
	return false
end

-- The objectives' best camps a map's gather will ask for, chosen ahead of it a few quests at a time: until
-- look.TURN milliseconds have gone since `from`. True once all are (or the gather keeps what it found: nothing to ask).
-- mini: for the minimap (its marks are its own: OTHERS.Kept).
function look.Choose(pass, map, covered, marked, mini, from)
	if look.Asks(pass, map, covered, marked, mini) then return true end
	local slot = mini and 2 or 1
	local at = pass.chose[slot]
	local O = ns.OTHERS
	-- (A turn ends at look.TURN milliseconds, or once it has asked the route for O.ASK camps.)
	local order, asked = L.order, O.asked
	while order[at] do
		local entry = order[at]
		at = at + 1
		local id = entry.id
		if not entry.complete and not entry.failed and not marked[id] and not covered["goal" .. id] then
			-- (As GoalsOn asks: each open objective, and the quest as a whole where none is on this map. Off this map,
			-- the map's own nearest place of it: the route keeps that too.)
			local any = false
			for index, goal in ipairs(L.Goals(id) or ns.LEGS.none) do
				if not goal.finished and goal.tokens and #goal.tokens > 0 then
					local best = Chosen(pass, "pin:" .. id .. ":" .. index, id, index, map)
					if (best and best.map == map) or R.WhereOn(id, index, map)[1] then any = true end
				end
			end
			if not any then
				local best = Chosen(pass, "pin:" .. id .. ":0", id, nil, map)
				if not (best and best.map == map) then R.WhereOn(id, nil, map) end
			end
		end
		if order[at] and (O.asked - asked >= O.ASK or look.Over(from)) then
			pass.chose[slot] = at
			return false
		end
	end
	pass.chose[slot] = true
	return true
end

-- The objectives no map shown asks about (Chosen): asked all the same, a few a frame once the maps are drawn, so
-- the camp each holds (R.Best's key) moves as it would had every map asked. True once none are left.
-- (While you are carried nothing is asked: R.Best would weigh from where you are in the air, a new place each
-- frame, and the route is built again where you land, which drops what was asked. Held says so, and the drivers
-- are woken as you land: ns.OTHERS.Landed.)
ns.OTHERS.later = { at = 1, key = {}, id = {}, index = {}, has = {} }
function ns.OTHERS.Hold(from)
	local later = ns.OTHERS.later
	local keys, asked = later.key, 0
	while keys[later.at] do
		local n = later.at
		later.at = n + 1
		local key, id, index = keys[n], later.id[n], later.index[n] or nil
		if bests[key] == nil then
			bests[key] = R.Aimed(id, index) or R.Best(id, index, key) or false
			asked = asked + 1
		end
		if keys[later.at] and (asked >= ns.OTHERS.ASK or debugprofilestop() - from >= look.TURN) then return false end
	end
	return true
end
function ns.OTHERS.Held()
	local later = ns.OTHERS.later
	return later.key[later.at] == nil or ns.Carried()
end
function ns.OTHERS.Landed()
	if not ns.OTHERS.Held() then ns.OTHERS.Due() end
end

-- A continent's zones' own marks, where they lie on it: every giver, turn-in and objective of some twenty
-- zones, which gathered at once held the frame the map turned to the continent. They are gathered a few
-- zones a frame (LEGS.budget milliseconds; the map's frame goes on with it, look.zoning) and stand on the
-- map once all are in. True when they are (pass.zones).
-- One mark per giver, source or objective: one whose places run over a zone border is in both zones'
-- marks. The nearer is kept, with the other's actions added.
look.zoneHas = {}
function look.ZoneJoin(kept, other)
	local has = look.zoneHas
	wipe(has)
	for _, action in ipairs(kept.actions) do has[action.kind .. action.id] = true end
	for _, action in ipairs(other.actions) do
		if not has[action.kind .. action.id] then kept.actions[#kept.actions + 1] = action end
	end
end
function look.Zones(pass)
	local z = pass.zoning
	if not z then return pass.zones ~= nil end
	local Join = look.ZoneJoin
	local from, seen, zones = debugprofilestop(), z.seen, z.list
	while z.children[z.at] do
		local zone = z.children[z.at]
		z.at = z.at + 1
		for _, other in ipairs(Others(zone.mapID, z.covered, z.marked, nil, true, pass)) do
			local x, y = Spot(z.map, other.stop)
			local key = other.stop.key
			local twin = key and other.stop.actions and seen[key]
			if x and twin then
				local stop = other.stop
				if (stop.yards or math.huge) < (twin.stop.yards or math.huge) then
					Join(stop, twin.stop)
					twin.stop, twin.x, twin.y = stop, x, y
				else
					Join(twin.stop, stop)
				end
			elseif x then
				local moved = { stop = other.stop, x = x, y = y, kind = other.kind, count = other.count }
				zones[#zones + 1] = moved
				if key and other.stop.actions then seen[key] = moved end
			end
		end
		if z.children[z.at] and debugprofilestop() - from >= ns.LEGS.budget then return false end
	end
	pass.zones, pass.zoning = zones, nil
	return true
end

-- What the map was last gathered and laid for (look.seen), and whether that still stands as its layer comes
-- back into sight: nothing asked of it out of sight (look.owed), the same map, canvas, size and zoom, and you in
-- the same zone. Then it is as it would be had the map stayed open. Where you walked meanwhile, only your trail
-- follows, as it does with the map open (look.Moved).
look.seen = {}
function look.Flights()
	local count = 0
	for _ in pairs(Shy.Way.Flights()) do count = count + 1 end
	return count
end
function look.Seen()
	local seen = look.seen
	seen.map, seen.canvas, seen.beyond = shownMap, Maps.Canvas(), Maps.Beyond()
	seen.north, seen.west = W.Here()
	seen.zone, seen.built, seen.flights = W.map, R.built, look.Flights()
	seen.at = GetTime()
	look.owed = false
end
function look.Stands()
	local seen = look.seen
	if look.owed or not seen.at or not seen.map or laid.map ~= seen.map or Maps.ShownMap() ~= seen.map then return false end
	local canvas = Maps.Canvas()
	if canvas ~= seen.canvas or Maps.Beyond() ~= seen.beyond then return false end
	if W.map ~= seen.zone or R.built ~= seen.built then return false end
	-- (The layout: the layer's size, a line's and a pin's size at this zoom.)
	local zoom = canvas:GetCanvasScale()
	if not zoom or zoom <= 0 or not laid.Sized(layer:GetWidth(), layer:GetHeight()) then return false end
	local grow = Grown(canvas:GetCanvasZoomPercent(), PIN.grow)
	if grow / zoom ~= laid.unit or T.db.pinSize * grow / zoom ~= laid.scale then return false end
	if laid.scale * layer:GetEffectiveScale() / laid.pins:GetEffectiveScale() ~= laid.size then return false end
	return look.Flights() == seen.flights
end
-- Whether you stand elsewhere than when the map was last laid or looked at; it is noted for the next look.
function look.Moved()
	local seen = look.seen
	local north, west = W.Here()
	if north == seen.north and west == seen.west then return false end
	seen.north, seen.west = north, west
	return true
end

-- Another map: what stands from the last one goes at once. Its places are nowhere on this one, and it would stand
-- there for the turns before each piece is laid again.
function look.Clear()
	local LEGS = ns.LEGS
	mapPins.used = 0
	mapPins:Done()
	lines.used, walkLines.used = 0, 0
	walkLines.sig.map = nil
	HideRest(lines)
	HideRest(walkLines)
	for service in pairs(servicePins.at) do ReleaseService(service) end
	servicePins.width = false
	for turn = 2, LEGS.pens.most or 0 do
		local pen = LEGS.pens[turn]
		if pen then LEGS.Clear(pen, laid.unit or 1) end
	end
	for _, pen in ipairs(look.PENS) do
		Begin(pen, 1)
		Finish(pen)
	end
	you.laid = nil
	if Ground and Ground.Away then Ground.Away() end
end

-- Gather what belongs on the shown map: the first turn, the route ahead and the game's own marks.
function look.GatherRoute()
	local run = laid.run
	local from = ns.LapStart()
	look.zoning, run.routeAt = false, false
	if laid.map and laid.map ~= Maps.ShownMap() then look.Clear() end
	-- (A flight point learned changes how a flight is flown: the flights' lines are found anew.)
	local flown, flights = ns.VOYAGE.flown, look.Flights()
	if flown.flights ~= flights then
		wipe(flown)
		flown.n, flown.flights = 0, flights
	end
	local map = Maps.ShownMap()
	shownMap = map
	wipe(steps)
	wipe(theirs)
	wipe(services)
	-- (ShyMaps' view draws them with its own places: only the game's map is ours to mark.)
	if map and not Wide(map) and Maps.Canvas() == WorldMapFrame then
		for _, service in ipairs(ServicesOn(map)) do
			service.map = map
			services[#services + 1] = service
		end
	end
	wayPlaces, wayWalk, theirMarks = ns.LEGS.none, ns.LEGS.none, ns.LEGS.none
	run.covered, run.marked, run.guided = false, false, false
	local lap = Lap("world map gathered: the services", from)
	if T.db.mapPins and map then
		look.marked, look.spots = Theirs(map, look.marked, look.spots)
		local marked, spots = look.marked, look.spots
		for i, spot in ipairs(spots) do theirs[i] = spot end
		theirMarks = marked
		lap = Lap("world map gathered: the game's marks", lap)
		-- Every place ahead is kept, on this map or not: numbers count the whole route.
		local places, walk, way = TheWay(PIN.guideFar)
		lap = Lap("world map gathered: the way ahead", lap)
		look.covered = look.covered or {}
		local covered, guided = Covers(way, look.covered), false
		for _, step in ipairs(way) do
			if step.view then guided = true end
			steps[#steps + 1] = step
		end
		run.covered, run.marked, run.guided = covered, marked, guided
		-- Past this map's edges too: zoomed in onto a zone, the route still comes in and goes on out.
		-- (Kept on the place for the map it was found for: the places are the route's, and stand still.)
		for _, place in ipairs(places) do
			if place.onMap ~= map then
				place.onMap = map
				if place.stop then
					place.x, place.y = PlaceOnMap(place.stop, true)
				else
					place.x, place.y = WorldOnMap(map, place.continent, place.north, place.west, true)
				end
			end
		end
		wayPlaces, wayWalk = places, walk
		Lap("world map gathered: the way's places on the map", lap)
	end
end

-- Gather the marks off the route: givers, turn-ins, objectives, a continent's zones, zones to go to.
function look.GatherOthers()
	local draw, run = look.draw, laid.run
	if not draw.gather then return end
	draw.gather = false
	wipe(others)
	local map, covered, marked = shownMap, run.covered, run.marked
	if covered and map then
		local lap = ns.LapStart()
		local pass = MapPass(map)
		for _, other in ipairs(Others(map, covered, marked, nil, nil, pass)) do others[#others + 1] = other end
		lap = Lap("world map gathered: givers and objectives", lap)
		-- On a continent: each of its zones' own marks, where they lie on it. The same marks at every zoom,
		-- only smaller (where they would overlap, LayMap merges them).
		-- (Gathered once for as long as the route, a few zones a frame from the next frame on: look.Zones.)
		if MapKind(map) == Enum.UIMapType.Continent then
			if not pass.zones and not pass.zoning then
				local zCovered = {}
				for k, v in pairs(covered) do zCovered[k] = v end
				pass.zoning = { map = map, at = 1, seen = {}, list = {}, covered = zCovered, marked = marked,
					children = C_Map.GetMapChildrenInfo(map, Enum.UIMapType.Zone) or ns.LEGS.none }
			end
			-- (look.zonesAt: where they stand among the others, for when they come in.)
			look.zoning, look.zonesAt = not pass.zones and pass or false, #others + 1
			if look.zoning then look.Wake() end
			for _, moved in ipairs(pass.zones or ns.LEGS.none) do others[#others + 1] = moved end
			lap = Lap("world map gathered: the continent's zones", lap)
		end
		-- No zone suggestions while a guide leads: its numbers would compete with them.
		if T.db.zones ~= "never" and not run.guided then
			local best = Z.Best(PIN.zones)
			-- The player's own zone too, when seen from another map.
			local here = W.map and Z.Get(W.map)
			if here then table.insert(best, 1, here) end
			for _, zone in ipairs(best) do
				local x, y = nil, nil
				if zone.map ~= map then x, y = OnMap(map, zone) end
				if x then
					local stop = R.ZoneStop(zone)
					stop.chosen = R.pinnedZone == zone.map
					ns.StopKey(stop, "zone")
					others[#others + 1] = { stop = stop, x = x, y = y, kind = "zone", count = #zone.quests }
				end
			end
			Lap("world map gathered: zones to go to", lap)
		end
	end
end

-- The objectives' camps the marks off the route stand at, chosen ahead of their gather in turns of their own: the
-- route's own pins, its legs and your trail are on the map meanwhile, and what was off the route stays till then.
function look.ChooseOthers(from)
	local run = laid.run
	if not (look.draw.gather and shownMap and run.covered) then return end
	local lap = ns.LapStart()
	local done = look.Choose(MapPass(shownMap), shownMap, run.covered, run.marked, nil, from)
	Lap("world map gathered: objectives' camps chosen", lap)
	if not done then look.draw.stage = look.CHOOSE end
end

-- The turns in their order. look.LAY: the first of the laying's, where a new size or zoom starts.
look.STAGES = { look.GatherRoute, look.LayRoute, look.LayLegs, look.ChooseOthers, look.GatherOthers, look.LayOthers,
	look.LayLead, look.LayWalkers, look.LayTrail, look.LayLit }
look.LAY, look.CHOOSE, look.OTHERS = 2, 4, 6

-- One turn of the drawing under way: stages until look.TURN milliseconds are spent. True while some are left (the
-- map's frame runs the next).
function look.Turn()
	local draw = look.draw
	if not draw.stage then return false end
	-- (Out of sight: drawn as it comes back, look.Stands.)
	if not layer:IsVisible() then
		draw.stage, draw.full = false, false
		look.owed = true
		return false
	end
	local from = debugprofilestop()
	local stages = look.STAGES
	look.heap = collectgarbage("count")
	while draw.stage do
		local stage = draw.stage
		draw.stage = stage < #stages and stage + 1 or false
		if stages[stage](from) == false then
			draw.stage, draw.full = false, false
		elseif not draw.stage then
			if draw.full then
				draw.full = false
				look.Seen()
			end
		-- (The route's own pins are laid in the first turn, whatever they make.)
		elseif debugprofilestop() - from >= look.TURN or (stage >= look.LAY and look.Made()) then
			look.Wake()
			break
		end
	end
	look.heap = nil
	look.clock = look.clock or Shy.Clock("world map, gathered and laid")
	look.clock:Lap(debugprofilestop() - from)
	return draw.stage and true or false
end

-- Gather and lay the shown map anew, from its first turn.
-- Whether the world map's drawing has turns still to come (the map's frame runs them).
function ns.MapDrawing()
	return (look.draw.stage or look.late or look.zoning) and true or false
end

-- spread: the map told or opened (a zone line crossed, the map brought up), where its turns end at look.MADE KB too.
local function DrawMap(spread)
	if not layer or not layer:IsVisible() then
		look.owed = true
		return
	end
	local draw = look.draw
	laid.run.routeAt = false
	draw.stage, draw.gather, draw.full, draw.spread = 1, true, true, spread == true
	look.Turn()
end

-- Show a search result on the world map: its places lit and its name in the note, until the note is
-- clicked or a pin is picked. Opens the map at the nearest place (not in combat).
--   places: { { map, x, y }, ... }. exact: single spots, not areas.
--   ground: its spawns as place lists (D.Ground), if the caller has them.
function ns.ShowOnMap(name, places, exact, ground)
	local best, least
	for _, place in ipairs(places) do
		local yards = W.Distance(place.map, place.x, place.y)
		if not best or (yards and (not least or yards < least)) then best, least = place, yards or least end
	end
	if not best then return false end
	found = { kind = "found", who = name, places = places, exact = exact, ground = ground, actions = {} }
	picked = nil
	Shy.Maps.Open(best.map)
	ns.ApplyPins()
	return true
end

-- A quest of the map's quest log (LogRows.lua), as a stop with a key and `log` set.
--   ns.LightQuest(stop)   the one under the mouse there: its ground on the world map, as a hovered
--                         pin's. nil when the mouse has left.
--   ns.KeepQuest(stop)    a clicked one: kept as a search result is, with the note, until the note or a
--                         pin is clicked. nil lets go of it (and of nothing else).
--   ns.KeptQuest()        the kept one's key, or nil.
function ns.LightQuest(stop)
	-- The kept quest under the mouse stays as it is kept.
	if stop and found and found.key == stop.key then stop = found end
	if over.log == stop then return end
	over.log = stop
	LightMap()
end

local keptFromLog
function ns.KeepQuest(stop)
	if stop then
		keptFromLog = stop
		found, picked = stop, nil
	elseif found and (found.log or found == keptFromLog) then
		keptFromLog = nil
		found = nil
	else
		return
	end
	ns.ApplyPins()
end

-- The search result shown on the map and kept (ns.ShowOnMap), or nil (ns.LetGo lets go of it).
function ns.FoundShown() return found end

function ns.KeptQuest()
	return found and found.log and found.key or nil
end

-- An objective under the mouse on the card: its own ground on the world map, as its
-- mark's hover lights it (in its shade, for a quest of several). nil when the mouse has left.
function ns.LightObjective(id, index)
	local entry = id and L.entries[id]
	if not entry then return ns.LightQuest(nil) end
	ns.LightQuest({ log = id, kind = "goal", key = "objective" .. id .. ":" .. index, objective = index,
		actions = { { kind = "goal", id = id, title = entry.title, level = entry.level } } })
end

-- The lit ground under the mouse
-- Lit ground says what it asks for while the mouse is on it and on nothing else of the map's (a pin
-- has its own hover), on the world map and on the minimap: the quest and what is done there
-- (CardHover.Ground), every ground the point is on where they lie over one another; on a spawn's dot or
-- pointer, who or what stands there (CardHover.Spawn). On the world map the hover goes with the cursor;
-- on the minimap it stands beside the minimap (CardHover.Minimap). Looked for ten times a second.
--   lit.anchor: the frame the hover is shown for. lit.shown: one of ours is up.
--   lit.on: the map it is shown for ("map", "mini"). lit.map, lit.mini: seconds since each last looked.
--   lit.said, lit.saidN: what the hover up was said from, value by value (lit.next is the next one's).
--   lit.overMini: the mouse is on the minimap.
-- The mouse moving is looked at only while it moves (Shy.Hover.OnCursor wakes the map's frames: lit.LOOK seconds,
-- enough for a look after its last step).
local lit = { map = 0, mini = 0, said = {}, next = {}, saidN = 0, LOOK = 0.15 }

-- on: the map asking. hits: Ground.Under's for the point under the mouse; nil when the mouse is on
-- none of that map's ground, which takes down the hover that map put up (never the other map's).
-- line: a line of the route under the mouse instead (ns.LEGS.Hit's), which says where it goes.
-- spawn: a spawn's dot or pointer under the mouse instead (Ground.SpawnAt's), which says who stands there.
local function SayGround(on, hits, line, spawn)
	local Hover = Shy.Hover
	-- (Something else took the hover meanwhile: nothing of ours is up.)
	if lit.shown and Hover.Owner() ~= lit.anchor then lit.shown = nil end
	local sig, n = lit.next, 0
	if hits or line or spawn then
		n, sig[1] = 1, on
		if spawn then
			-- (Another spawn says how far it is again.)
			sig[2], sig[3], sig[4], sig[5], sig[6], n = "spawn", spawn.thing, #spawn.whats, spawn.north, spawn.west, 6
		elseif line then
			-- (The stop it leads to: another, with a route worked out again, is said again.)
			sig[2], sig[3], sig[4], n = "line", line, (ns.LEGS.End(line)), 4
		else
			-- (The rows are the lit ground's own: others come with a route worked out again, and are said again.)
			for _, hit in ipairs(hits) do
				sig[n + 1], sig[n + 2], sig[n + 3], n = hit.kind, hit.rows[1], #hit.rows, n + 3
			end
		end
	end
	if n == 0 then
		if not lit.shown or lit.on ~= on then return end
	elseif lit.shown and n == lit.saidN then
		local was, same = lit.said, true
		for i = 1, n do
			if sig[i] ~= was[i] then
				same = false
				break
			end
		end
		if same then return end
	end
	local content, wide
	if spawn then
		content, wide = ns.CardHover.Spawn(spawn)
	elseif line then
		content, wide = ns.LEGS.Says(line)
	elseif hits then
		content, wide = ns.CardHover.Ground(hits)
	end
	if not content then
		if lit.shown then Hover.Hide(lit.anchor) end
		lit.shown = nil
		return
	end
	if not lit.anchor then
		lit.anchor = CreateFrame("Frame", nil, UIParent)
		lit.anchor:SetSize(1, 1)
		lit.anchor:SetPoint("BOTTOMLEFT")
	end
	lit.shown, lit.on = true, on
	lit.next, lit.said, lit.saidN = lit.said, sig, n
	local opts = lit.opts
	if opts then wipe(opts) else opts = {}; lit.opts = opts end
	opts.side, opts.keep, opts.width = "CURSOR", false, wide
	if on == "mini" then ns.CardHover.Minimap(opts) end
	Hover.Show(lit.anchor, content, opts)
end

-- Each frame, for the map whose hover is up: whether it is time to look under the mouse again.
local function FollowGround(on, elapsed)
	lit[on] = lit[on] + elapsed
	if lit[on] < 0.1 then return false end
	lit[on] = 0
	return true
end

local function GroundOnMap(elapsed)
	if not FollowGround("map", elapsed) then return end
	local x, y = GetCursorPosition()
	local container = Maps.Canvas():GetCanvasContainer()
	local overMap = container:IsMouseOver() and true or false
	local sameInput = x == lit.mapX and y == lit.mapY and over.pin == lit.mapPin and overMap == lit.mapOver
		and shownMap == lit.mapOn and look.litGen == lit.mapGen and not lit.mapDirty
	if sameInput and not (lit.shown and lit.on == "map") and not lit.mapBlocked and not ns.LEGS.hovered then
		return
	end
	lit.mapX, lit.mapY, lit.mapPin, lit.mapOver, lit.mapOn, lit.mapGen, lit.mapDirty = x, y, over.pin, overMap, shownMap, look.litGen, false
	local hits
	-- On the bare map: what has the mouse is the map's own container, or a sheet of the game's laid over
	-- the whole canvas (its quest areas, its zone highlights). A pin or a marker is neither. (The map is the
	-- game's or ShyMaps' view: Shy.Maps.Canvas. A forbidden frame of the game's is never asked anything.)
	-- (The mouse's frames are asked last: the game hands over a new list each time.)
	local line, spawn
	local focus = ns.CardHover and not over.pin and overMap and GetMouseFoci()[1]
	local bare = focus and (focus == container
		or (not focus:IsForbidden() and focus:GetParent() == Maps.Canvas():GetCanvas() and focus:GetWidth() >= layer:GetWidth() * 0.9))
	lit.mapBlocked = (focus ~= nil and not bare) and true or false
	-- A spawn's picture under the mouse comes before a line of the route, and that before the ground.
	if bare then
		local scale, left, top = layer:GetEffectiveScale(), layer:GetLeft(), layer:GetTop()
		if sameInput and lit.mapBare and scale == lit.mapScale and left == lit.mapLeft and top == lit.mapTop
			and (not (lit.shown and lit.on == "map") or Shy.Hover.Owner() == lit.anchor) then
			return
		end
		lit.mapBare, lit.mapScale, lit.mapLeft, lit.mapTop = true, scale, left, top
		if left and top then
			local px, py = x / scale - left, top - y / scale
			spawn = Ground and Ground.SpawnAt(px, py)
			if not spawn then line = ns.LEGS.Hit(px, py, ns.LEGS.reach / scale) end
			if not (spawn or line) and Ground then hits = Ground.Under(px, py) end
		end
	else
		lit.mapBare = false
	end
	ns.LEGS.Light(line)
	SayGround("map", hits, line, spawn)
end

local function GroundOnMini(elapsed)
	if not FollowGround("mini", elapsed) then return end
	local x, y = GetCursorPosition()
	local overMap = Minimap:IsMouseOver() and true or false
	if not (lit.shown and lit.on == "mini") and not lit.miniBlocked
		and x == lit.miniX and y == lit.miniY and over.pin == lit.miniPin and overMap == lit.miniOver
		and not lit.miniDirty then
		return
	end
	lit.miniX, lit.miniY, lit.miniPin, lit.miniOver, lit.miniDirty = x, y, over.pin, overMap, false
	local hits, spawn
	local focus = Ground and ns.CardHover and not over.pin and overMap and GetMouseFoci()[1]
	lit.miniBlocked = (focus ~= nil and focus ~= Minimap) and true or false
	if focus == Minimap then
		local scale, radius = Minimap:GetEffectiveScale(), Minimap:GetWidth() / 2
		local middleX, middleY = Minimap:GetCenter()
		if middleX and radius > 0 then
			-- From the minimap's middle, as shares of its range. (Past a round one's rim nothing is drawn.)
			local fx, fy = (x / scale - middleX) / radius, (y / scale - middleY) / radius
			if Shy.MinimapShape() == "SQUARE" or fx * fx + fy * fy <= 1 then
				spawn = Ground.SpawnAtMini(fx, fy)
				if not spawn then hits = Ground.UnderMini(fx, fy) end
			end
		end
	end
	SayGround("mini", hits, nil, spawn)
end

local function SetupMap()
	-- The lines and the lit ground: over the land, under every marker that stands on the map, the map's own
	-- (a flight point, a town, a spirit healer) and the pins. On the game's canvas or ShyMaps' view, whichever
	-- draws the map (Shy.Maps moves it between them).
	layer = Maps.LineLayer(0)
	-- The pins stand at the level of the active-quest pins (under the player), on a layer the zoom never scales,
	-- each hung from its place on this one (laid.Hang): a zoom
	-- carries them to their places, at their size on screen, and no pin is told anything of its steps.
	laid.pins = Maps.PinLayer(0)
	ns.pinLayer = laid.pins
	mapPins = Pool(laid.pins, PIN.mapSize, false)
	laid.pools = { mapPins, servicePins }
	if Ground then Ground.SetupMap(layer) end
	-- The hovered route has a frame of its own, so it fades as one.
	askLayer = CreateFrame("Frame", nil, layer)
	askLayer:SetAllPoints()
	askLayer:SetFrameLevel(layer:GetFrameLevel())
	askLayer:SetAlpha(0)
	youPen = Pen(layer, "TOPLEFT", layer, true, true)
	youPen.link = Pen(layer, "TOPLEFT", layer, true, true)
	askPen = Pen(askLayer, "TOPLEFT", layer, true)
	-- (The trail's pens: another map clears them, look.Clear.)
	look.PENS = { youPen, youPen.link }
	-- Another map, or another canvas (ShyMaps' view taken into use or given up): gather again. Its zoom or
	-- size: lay again. (Shy.Maps tells a new map now and again next frame: its size and zoom come after.)
	-- The map in sight again, or told again: gathered and laid, unless nothing it was laid from has changed
	-- (look.Stands). Then only what follows the mouse and you.
	-- told: a map told by the game (a zone line crossed, the map turned or opened); another map than the one laid is
	-- drawn in turns that end at look.MADE KB too. (As the layer's OnShow, the first argument is the layer.)
	local function Back(told)
		-- (The map opening tells its map, and its layer shows: a whole drawing begun for that same map goes on in its turns.)
		if told ~= true and look.draw.full and look.draw.stage and shownMap == Maps.ShownMap() then return end
		if not look.Stands() then
			-- (In turns for another map than the one laid when told by the game or on ShyMaps' view.)
			DrawMap((told == true or Maps.Canvas() ~= WorldMapFrame) and laid.map ~= Maps.ShownMap())
			return
		end
		if not look.late then LightMap() end
		if look.Moved() or ((you.to or you.aloft or ns.Trailless()) and not you.Still()) then LayYou() end
	end
	Maps.OnMap(function(why)
		-- (Out of sight nothing is laid: note it owed and cancel any stale draw so what the layer comes back to draws fresh.)
		if not layer:IsVisible() then
			look.owed = true
			if why == "map" or why == "use" then look.draw.stage, look.draw.full = false, false end
			return
		end
		-- (The game's map tells its map as it opens, more than once.)
		if why == "scale" then LayMap(true) elseif why == "size" then LayMap() elseif why == "map" then Back(true) else DrawMap() end
		-- (A zoom out may near the services' window's edge before it rests.)
		if why == "scale" and (#services > 0 or next(servicePins.at)) then PanServices() end
	end)
	-- A pan nearing the edge of the town services laid: more of them (LayServices).
	Maps.OnPan(function()
		if layer:IsVisible() and (#services > 0 or next(servicePins.at)) then PanServices() end
	end)
	layer:SetScript("OnShow", Back)
	-- The layer takes the canvas's size a moment after the map opens. (Only for another size. Run for the
	-- size it has, as a zoom's frames run it, this laid the whole map each time behind the zoom's back.)
	layer:SetScript("OnSizeChanged", function(_, width, height)
		if not laid.Sized(width or layer:GetWidth(), height or layer:GetHeight()) then LayMap() end
	end)
	-- While open: re-lay the trail as the player moves, look under the mouse as it moves, lay what a zoom or a
	-- frame's share left, fade the hovered route. Standing still with nothing of that, it rests (look.Wake).
	local since = 0
	-- (The map closed with the mouse on its ground: that hover goes with it.)
	layer:HookScript("OnHide", function()
		look.open = false
		if look.draw.stage then
			look.draw.stage, look.draw.full = false, false
			look.owed = true
		end
		lit.mapDirty = true
		ns.LEGS.Light(nil)
		SayGround("map", nil)
	end)
	layer:HookScript("OnShow", function() look.open = true end)
	look.open = layer:IsVisible()
	look.driver = Shy.Driver(layer, "frame: map layer", function(elapsed)
		GroundOnMap(elapsed)
		-- A zoom has been still a moment: the route's lines laid as they should be (LayMap). Legs still to
		-- come after a frame's share (LayLegs): the next share, on the layout they were laid for.
		local LEGS = ns.LEGS
		local zoning = look.zoning
		-- (A zoom on its way lays nothing, not even the map's next turn: all of it once it rests. Then the map's drawing
		-- in turns comes first: what follows waits for it.)
		if LEGS.relay then
			if GetTime() >= LEGS.relay then
				-- (A zoom that came back to the zoom laid: everything stands as laid. look.Unzoomed.)
				local unzoomed = look.Unzoomed()
				LEGS.relay = nil
				if not unzoomed then LayMap() end
			end
		elseif look.draw.stage then
			look.Turn()
		elseif look.late then
			-- (The lit ground the map's laying had no share of the frame for.)
			look.late, look.litOn = false, shownMap
			LightMap()
		elseif zoning then
			-- (A continent's zones still to gather: the next few; once all are in they join what was gathered,
			-- where they would have stood, and the map is laid with them.)
			if passes[shownMap] ~= zoning then
				look.zoning = false
			elseif look.Zones(zoning) then
				look.zoning = false
				for i, moved in ipairs(zoning.zones) do table.insert(others, look.zonesAt + i - 1, moved) end
				LayMap()
			end
		elseif LEGS.more and GetTime() > LEGS.more and laid.shown then
			LayLegs(laid.shown, laid.walk, laid.spots, laid.scale, laid.unit)
		elseif not ns.OTHERS.Held() then
			ns.OTHERS.Hold(debugprofilestop())
		end
		since = since + elapsed
		if since >= LEG.youEvery then
			since = 0
			-- (Once more after you stop: where you stopped is laid. Carried on a flight, nothing of you is laid.)
			look.youDue = Shy.Moving() and not Shy.Carried()
			if (you.to or you.aloft or ns.Trailless()) and not you.Still() then LayYou() end
		end
		if ask.alpha ~= ask.want then
			local step = elapsed / LEG.reveal
			ask.alpha = ask.want > ask.alpha and math.min(1, ask.alpha + step) or math.max(0, ask.alpha - step)
			askLayer:SetAlpha(ask.alpha)
			if ask.alpha == 0 then
				ask.stop = nil
				LayAsk()
			end
		end
		return look.draw.stage or look.late or look.zoning or LEGS.relay or (LEGS.more and laid.shown) or ask.alpha ~= ask.want
			or look.youDue or not ns.OTHERS.Held()
	end, "afoot")
	-- (Landed standing still: laid once where you are.)
	ns.OnFlight(function() look.driver:Wake() end)
	-- The mouse moving over the open map is looked under (GroundOnMap).
	if Shy.Hover then
		Shy.Hover.OnCursor(function()
			look.driver:Wake(lit.LOOK)
		end, function() return look.open and layer:IsVisible() end)
	end
end

-- Something the map's frame does changed while it rested: it runs from the next frame (for `seconds` at least).
function look.Wake(seconds)
	if look.driver then look.driver:Wake(seconds) end
end

-- Whether your body's mark stands on the world map shown. ShyMaps leaves its own corpse pin off then.
function T:MarksBody()
	return laid.body == true and layer ~= nil and layer:IsVisible()
end

-- Minimap
-- The same route, numbers and lit pin as the world map, with the trail to the leading pin and the
-- walkers' ways. Everything that stands in the world is laid once on a plate (the ground's, or the
-- minimap's own while there is none: miniAt.Carry) and slides with it as the player walks, as the game's
-- own drawn minimap slides one canvas: it is laid again only for a new drawing of the plate (a zoom, a
-- turn, a long walk) or when what it shows changes. Frame by frame only the trail's start (Shy.Maps.Start)
-- and the leading pin waiting at the rim follow the player. A mask cuts the trail and the walks at the rim.
-- Off the trail the line still begins where you stand, as the world map's does: one piece from you to the next
-- corner of the way, and the trail from there (the trail's link, Shy.Maps.Start). Never back to the trail.

local miniPins, miniDriver
local miniYou                    -- the trail from the player, over the pins' ground
local miniHeading                -- the leading pin
local walkPen                    -- draws the walkers' ways on the minimap
local miniWalks = {}             -- their stretches on this continent: { north = {}, west = {}, lit, color }
local miniView                   -- the minimap's range in yards when its pins were last chosen

-- The stop the minimap's trail runs to, as last chosen: the lead, or a stop the arrow was pointed at.
function ns.TrailTo()
	return miniHeading and miniHeading.stop or nil
end
local miniScale, miniGrow = 1, 1 -- pin scale (the setting times miniGrow), and growth with zoom (PIN.miniGrow)
local miniAt = { stale = true }  -- what the minimap was last laid for; .stale: chosen again since
-- The minimap's marks merged (Grouped's memo: a is a pin's reach in yards at this zoom).
miniAt.grouping = { lits = {}, entries = {}, n = 0 }
-- What stood off the route at the last choice (DrawMini), standing while the objectives' camps are chosen anew a few
-- quests a frame (look.Choose): .choosing is the map's pass then, with the map and what the route covers. .othersOn:
-- the map they were chosen for. .owed: all are chosen, and the marks come with them at the next frame.
miniAt.others, miniAt.choosing, miniAt.othersOn, miniAt.owed, miniAt.pins = {}, false, false, false, 0
-- What the spawn lights were last chosen from (LightMini), and how many times the route's places were told since.
miniAt.lit = { told = 0 }
-- Pins and world-map lines made ahead (SetupMini): a few a frame out of combat after login.
miniAt.MADE = { pins = 24, mapPins = 36, trail = 36, walks = 16, leg = 24, each = 2, wait = 5 }
-- (Camps still to ask about, ns.OTHERS.Hold: the open map's frame asks, else the minimap's.)
function ns.OTHERS.Due()
	look.Wake()
	miniAt.Wake()
end
function miniAt.Near(a, b)
	return a.stop.continent == b.stop.continent
		and W.Between(a.stop.north, a.stop.west, b.stop.north, b.stop.west) < (a.kind == "goal" and PIN.same or miniAt.grouping.a)
end
-- What a choice of the minimap's pins uses again each time: who walks, the marks off the route, the game's own marks
-- and their places, the walks' entries. .picked: the clicked pin's stop, if the minimap has it.
miniAt.walkers, miniAt.list, miniAt.walks, miniAt.picked = {}, {}, {}, false
-- The next pin of the minimap's for `stop`. All one size. A line to a pin ends at its rim, or at its point for a
-- numbered place.
function miniAt.Pin(stop, kind, lit, count)
	Walkers(stop, lit, miniAt.walkers)
	local pin = miniPins:Next()
	-- (The body's pin is never smaller than the game's gravestone: miniAt.Cover. Where the trail to it ends is
	-- worked out as the trail is laid: miniAt.Trail.)
	local body = stop.tone == "body"
	local sized = body and math.max(miniScale, miniAt.Cover()) or miniScale
	local drawn = kind == "goal" and stop.mark == "buy" and "buy" or kind
	local tone, mood, letter, under = ns.StopTone(stop), ns.StopMood(stop), ns.StopLetter(stop, kind), ns.Beneath(stop)
	-- A numbered place's badge, as on the card and the world map: the service it stands at goes from under it.
	local sign, signTone, subject, place
	if kind == "step" and count then sign, signTone, subject, place = ns.StopBadge(stop) end
	local held = Holds(stop, picked)
	lit = lit and true or false
	-- (Drawn the same as it stands: the pin is left as it is. A pool's pin let go is hidden: drawn afresh.)
	local was = pin.was
	if not was then
		was = {}
		pin.was = was
	end
	local same = pin.stop ~= nil and was.sized == sized and was.drawn == drawn and was.lit == lit and was.count == count
		and was.tone == tone and was.mood == mood and was.letter == letter and was.under == under and was.sign == sign
		and was.signTone == signTone and was.subject == subject and was.held == held
	pin.stop, pin.next, pin.sized, pin.drawn = stop, false, sized, drawn
	pin.rim = (count or body) and 0 or PIN.miniSize * LEG.rim * sized
	pin.inside = Inside(stop)
	pin.standsAt, pin.picked = place, held
	if held then miniAt.picked = stop end
	if same then return pin end
	was.sized, was.drawn, was.lit, was.count, was.tone, was.mood, was.letter = sized, drawn, lit, count, tone, mood, letter
	was.under, was.sign, was.signTone, was.subject, was.held = under, sign, signTone, subject, held
	-- (Shown, faded and placed afresh at the next placement: PlaceMiniPins sets only what changed.)
	pin.shownAs, pin.alphaAs, pin.hold = nil, nil, nil
	pin:SetScale(sized)
	pin:Set(drawn, lit, count, tone)
	pin:SetMood(mood)
	pin:SetLetter(letter)
	pin:SetUnder(under)
	pin:SetBadge(sign, signTone, subject, Shy.Maps.MARKER.mini.badge / sized)
	pin:SetPicked(held)
	return pin
end
local ChooseMini
-- AHEAD: the trail is laid this many times the minimap's reach (its middle to its furthest corner) along the
-- way ahead of the player, however the way winds, so its end is always well out of sight; AGAIN: once less
-- than this many times the reach is left ahead of them as they walk, it is laid again from where they are,
-- back to AHEAD, before its end can come into sight. (Measured along the way: a way through a city's
-- streets that left a circle round the player and came back into sight was cut where it first left it.)
-- A way that doubles back is long along itself and still close by: the trail is laid on past AHEAD while its
-- end would stand within AGAIN times the reach of the player, and laid again when its end comes within the
-- reach all the same. It never stops short where it can be seen to while more of the way lies ahead.
-- KEEP: yards
-- walked before the minimap's own plate is drawn again (the ground's keeps its own). GLIDING: pixels the
-- pin at the rim may be short of where it is going and be there. WAY_ASKS: times a second the way is asked
-- for again (miniAt.Beat); WAY_WAITS: while the first way there is worked out.
miniAt.AHEAD, miniAt.AGAIN, miniAt.KEEP, miniAt.GLIDING, miniAt.WAY_ASKS = 2, 1.1, 250, 0.1, 5
miniAt.WAY_WAITS = 10
-- SLACK: the share of the room a pin has before it shows otherwise that the player may walk and no pin be looked
-- at again (PlaceMiniPins).
miniAt.SLACK = 0.98
-- STILL: a move shorter than this on screen (screen pixels, squared) moves nothing on the minimap. A walk at 60
-- frames a second moves a few hundredths of a pixel a frame, so the plate, the pins and the trail's start are set
-- again once you have walked half a pixel, not at every frame (PlaceMiniPins). per: screen pixels a minimap unit,
-- read at the beat.
miniAt.STILL, miniAt.per = 0.25, false
-- The player's arrow, for the trail that starts on it (Shy.Maps.ARROW): the direction it points on the minimap
-- (x, y, from the `facing` last read: miniAt.Face) and the game's Icon Scale (read at the beat). The trail's pen
-- holds this table (SetupMini).
miniAt.arrow = { scale = 1, facing = false }

-- The body on the minimap, while a ghost.
-- The game draws its own marks there and no addon can move or hide them: a gravestone on the body's place
-- while it is near, and further off a red arrow toward it, the arrow's middle on a ring BODY_RING of the way out
-- to the rim. The trail leads to the body. The body's pin (the skull) is hidden while the body is far. It shows on
-- the body's own place once that place is on the minimap's face, where it covers the gravestone (miniAt.Cover).
-- It never waits at the rim or beside the game's arrow.
--   SKULL   when the skull shows. "face": the body's place is on the face, far enough in that the skull stays
--           SEAM clear of the game's arrow (miniAt.Ring). "reach": only once the body is in reach, when the card
--           says "Your body is here".
--   HOLD    a skull comes on this share of the radius inside that ring and goes off at the ring, so it does not
--           flicker at the edge
--   TOUCH   the trail ends this far inside the skull's outline, so no ground shows between them
-- In the minimap's units (the game's marks grow with the map and its Icon Scale): the gravestone is 12 by 16 at
-- most (Shy.Maps.BODY.stone); the red arrow's tail and shadow end ARROW_IN in from its middle.
miniAt.SKULL = "face"
miniAt.BODY_RING, miniAt.ARROW_IN, miniAt.SEAM, miniAt.HOLD, miniAt.TOUCH = 0.875, 11, 3, 0.03, 1
-- Whether the skull shows for the leading pin: true (on the body's place), false (the body is too far), or nil
-- when the pin isn't the body's. In "face" mode also the ring it shows inside, as a share of the minimap's radius.
-- shown: whether the skull showed at the last look. sin, cos: how the minimap is turned.
function miniAt.Body(pin, shown, continent, north, west, reach, radius, sin, cos)
	local stop = pin and pin.stop
	if not (stop and stop.tone == "body" and stop.north and stop.continent == continent) then return nil end
	if miniAt.SKULL == "reach" then return stop.among == "body" end
	local east, up = west - stop.west, stop.north - north
	local far = math.sqrt(east * east + up * up)
	local dx, dy = 0, 1
	if far > 0 then dx, dy = (east * cos + up * sin) / far, (up * cos - east * sin) / far end
	local ring = miniAt.Ring(pin, radius, dx, dy)
	return far / reach <= (shown and ring or ring - miniAt.HOLD), ring
end
-- The game's own scale for what it draws on the minimap (Edit Mode's Icon Scale), which its marks of the body take.
function miniAt.Icons()
	local cluster, setting = MinimapCluster, Enum.EditModeMinimapSetting
	if cluster and setting and cluster.GetSettingValue and cluster.HasSetting and cluster:HasSetting(setting.IconScale) then
		local percent = cluster:GetSettingValue(setting.IconScale)
		if type(percent) == "number" and percent > 0 then return percent / 100 end
	end
	return 1
end
-- The least scale the body's pin wears on the minimap: at it the skull just hides the game's gravestone.
function miniAt.Cover()
	return Maps.BODY.stone * miniAt.Icons() / (PIN.miniSize * ns.BODY_SIDE)
end
-- The skull's reach from the middle of the body's pin, in the minimap's units: whichever way, and toward (dx, dy), a
-- direction of length 1 with y up.
function miniAt.Skull(pin)
	return PIN.miniSize * ns.BODY_SIDE * Maps.BODY.half * pin.sized
end
function miniAt.SkullToward(pin, dx, dy)
	return PIN.miniSize * ns.BODY_SIDE * Maps.BodyReach(dx, dy) * pin.sized
end
-- Whether a stop is the body's while no body is led to: the player is alive again and the route is not built
-- again yet. Such a stop gets no pin and no trail.
function miniAt.Past(stop)
	local death = ns.Death
	return stop ~= nil and stop.tone == "body" and death ~= nil and death.Leads ~= nil and not death.Leads()
end
-- The ring the body's pin shows inside, as a share of the minimap's radius, with the body toward (dx, dy) on the
-- minimap. On it the skull is SEAM clear of the tail of the game's red arrow.
function miniAt.Ring(pin, radius, dx, dy)
	local arrow = miniAt.ARROW_IN * miniAt.arrow.scale + miniAt.SEAM
	return math.max(0, miniAt.BODY_RING - (arrow + miniAt.SkullToward(pin, dx, dy)) / radius)
end
-- laid: what the trail was last laid from (miniAt.Stands); lays: how many times it has been; walked: the walks.
miniAt.laid, miniAt.lays, miniAt.walked = {}, 0, { n = 0 }

-- The minimap's reach, in its units: from its middle to its furthest corner (a square one's corner).
function miniAt.Reach(radius, square)
	return radius * Maps.RIM * (square and math.sqrt(2) or 1)
end
miniAt.view, miniAt.own = {}, { gen = 0 }

-- A place on the plate drawn at `shot`: from the plate's middle, in the minimap's units, y up.
function miniAt.On(shot, north, west)
	local east, up = -(west - shot.west) / shot.reach, (north - shot.north) / shot.reach
	return (east * shot.cos + up * shot.sin) * shot.radius, (-east * shot.sin + up * shot.cos) * shot.radius
end

-- The plate everything rides for the view `v` (Shy.Maps.Mini's fields), slid to where the player is.
-- Laid out as the ground's is drawn (Ground.Carry: its own drawing, or one held while it has none), so the
-- two slide as one; else as the minimap's own. The plate itself is ours (SetupMini): a region slides with
-- the frame it is anchored to only within its own frame's tree. Returns the shot and the plate.
function miniAt.Carry(v)
	local shot = Ground and Ground.Carry(v)
	if not shot then
		shot = miniAt.own
		local same = shot.ok and shot.reach == v.reach and shot.radius == v.radius and shot.continent == v.continent
			and shot.square == v.square and math.abs(shot.sin - v.sin) < 0.004 and math.abs(shot.cos - v.cos) < 0.004
			and (v.north - shot.north) ^ 2 + (v.west - shot.west) ^ 2 < miniAt.KEEP ^ 2
		if not same then
			shot.ok, shot.gen = true, shot.gen + 1
			shot.north, shot.west, shot.reach, shot.radius = v.north, v.west, v.reach, v.radius
			shot.sin, shot.cos, shot.square, shot.continent = v.sin, v.cos, v.square, v.continent
		end
	end
	local plate = miniAt.plate
	local x, y = miniAt.On(shot, v.north, v.west)
	if x ~= plate.x or y ~= plate.y then
		plate.x, plate.y = x, y
		plate:SetPoint("CENTER", Minimap, "CENTER", -x, -y)
	end
	return shot, plate
end

-- The mask the trail and the walks are cut by: the minimap's rim, round or square, where they melt away
-- (Shy.Maps.RimMask).
function miniAt.Mask(radius, square)
	Maps.RimMask(miniAt.mask, radius, square)
end

-- A pin put on `parent` at (x, y) of its own units, unless it stands there.
function miniAt.Hold(pin, parent, x, y)
	if pin.hold ~= parent or math.abs(pin.hx - x) > 0.01 or math.abs(pin.hy - y) > 0.01 then
		pin.hold, pin.hx, pin.hy = parent, x, y
		pin:SetPoint("CENTER", parent, "CENTER", x, y)
	end
end

-- The trail's points (xs, ys) on the plate drawn at `shot`, toward the leading pin `to`: along the way over
-- the ground where that is known (W.Way, the trail the world map draws too), straight from the player at
-- (north, west) where it isn't. To the place itself, or AHEAD times the minimap's reach along the way, whichever
-- comes first; clear of the pin at the end.
-- Along a way it begins at the way's corner behind the player, not where they stand: laid again while they
-- walk the same stretch, every piece is where it stood and nothing of it is set again (Shy.Maps' strokes set
-- only what moved). Shy.Maps.Start hides what is behind the player and starts the line on the player's arrow.
-- Returns how many there are. miniAt.short: it stops short of the place. miniAt.onward: the way's smoothed
-- point its second point is (miniAt.Toward). miniAt.leadX, leadY: where its last stretch runs on to, when
-- it was cut short there (the trail's link leads on toward it, not to where the laying stopped).
local miniPath = { north = {}, west = {} }
-- The trail's next point, the way cut short where it has run as far as it is laid (miniAt.adding: how far is
-- left, from the player at px, py, and what is in sight). Whether it was.
miniAt.adding = { count = 0, left = 0, px = 0, py = 0, sight = 0 }
function miniAt.Add(x, y, level, falling, wet)
	local a = miniAt.adding
	local count, left = a.count, a.left
	local dx, dy = x - xs[count], y - ys[count]
	local length = math.sqrt(dx * dx + dy * dy)
	if length <= 0 then return false end
	local cut = length > left
	if cut then
		local cx, cy = xs[count] + dx * left / length, ys[count] + dy * left / length
		if (cx - a.px) ^ 2 + (cy - a.py) ^ 2 < a.sight then
			-- (In sight there: this stretch whole, and the next is looked at.)
			cut = false
		elseif left <= 0 then
			-- (Out of sight where the last stretch ended: it ends there.)
			return true
		else
			miniAt.leadX, miniAt.leadY = x, y
			x, y = cx, cy
		end
	end
	a.left = math.max(0, left - length)
	count = count + 1
	a.count = count
	xs[count], ys[count], xs.depth[count], xs.fall[count], xs.water[count] = x, y, level, falling, wet
	return cut
end
function miniAt.Trail(to, shot, north, west)
	local stop = to.stop
	local way, at, foot
	if stop.north then way, at, foot = ns.TrailWay(stop) end
	-- (What it was laid along: a frame where nothing moved lays it again only when the way is another, PlaceMiniPins.)
	miniAt.way, miniAt.wayAt, miniAt.wayTo, miniAt.wayFoot = way, at, stop, foot
	miniAt.short, miniAt.wayCut = false, false
	miniAt.onward, miniAt.leadX, miniAt.leadY = nil, nil, nil
	-- (While the first way there is being worked out, nothing: not a line through whatever is between.)
	-- (Nor at the foot of a stop the ground knows no way up to: the way ends there, as the world map's does.)
	if at == "working" or (foot and not way) then return 0 end
	local depth, fall, water = xs.depth, xs.fall, xs.water
	local px, py = miniAt.On(shot, north, west)
	local path, onward
	if way then
		path = Smoothed(miniPath, way, (foot or stop).north, (foot or stop).west)
		onward = Onward(path, at, north, west)
		miniAt.onward = onward
	end
	local behind = onward and onward > 1
	if behind then
		local bx, by = miniAt.On(shot, path.north[onward - 1], path.west[onward - 1])
		xs[1], ys[1], depth[1], fall[1], water[1] = bx, by, path.depth[onward - 1], 0, 0
	else
		xs[1], ys[1], depth[1], fall[1], water[1] = px, py, 0, 0, 0
	end
	-- As far along the way as AHEAD times the minimap's reach, however it winds; and on from there while its
	-- end would be in sight (within AGAIN times the reach of the player: a way that doubles back).
	-- (From the player, not from the corner behind them it begins at.)
	local adding, Add = miniAt.adding, miniAt.Add
	adding.count, adding.px, adding.py = 1, px, py
	adding.left = miniAt.AHEAD * miniAt.Reach(shot.radius, shot.square)
	if behind then adding.left = adding.left + math.sqrt((xs[1] - px) ^ 2 + (ys[1] - py) ^ 2) end
	adding.sight = (miniAt.AGAIN * miniAt.Reach(shot.radius, shot.square)) ^ 2
	local short = false
	if way then
		-- (sits[i - onward + 1]: which of the trail's points the path's point i is. One where the last already
		-- stands adds none.)
		local sits = miniAt.sits
		for i = onward, path.n do
			local x, y = miniAt.On(shot, path.north[i], path.west[i])
			local cut = Add(x, y, path.depth[i], path.fall[i], path.water[i])
			sits[i - onward + 1], miniAt.sat = adding.count, i
			if cut then
				short = true
				break
			end
		end
		-- (Only the beginning of the way, or the way to the foot of a sealed place: it ends where that does,
		-- short of the place.)
		if way.cut or foot then
			short, miniAt.wayCut = true, true
		elseif not short then
			-- On to the place itself, as the world map's trail goes: the ground's way may end short of it
			-- (on the nearest floor it knows), and the line is to lead to the pin, not stop on the way there.
			local x, y = miniAt.On(shot, stop.north, stop.west)
			short = Add(x, y, path.depth[path.n], path.fall[path.n], path.water[path.n])
		end
	else
		local x, y = miniAt.On(shot, stop.north, stop.west)
		short = Add(x, y, 0, 0, 0)
	end
	-- (The player is on the level the way sets out on.)
	if not behind then depth[1] = depth[2] or 0 end
	miniAt.short = short
	local tail = short and 0 or to.rim
	-- The body: with its skull shown the trail ends TOUCH inside the skull's outline, on the side the trail comes
	-- from. With no skull it runs to the body's place.
	if not short and stop.tone == "body" and miniAt.skull then
		local count = adding.count
		local dx, dy = xs[count - 1] - xs[count], ys[count - 1] - ys[count]
		local long = math.sqrt(dx * dx + dy * dy)
		if long > 0 then tail = math.max(0, miniAt.SkullToward(to, dx / long, dy / long) - miniAt.TOUCH) end
	end
	-- (Its start is not cut here. Shy.Maps.Start puts it on the player's arrow at every frame. Its points are
	-- counted from its first, too: miniAt.Toward.)
	return Trim(adding.count, 0, tail)
end

-- The trail's point the player walks toward as ShyWay has it (the way's `at`, read at the beat), for
-- Shy.Maps.Start: a bend cut across is led on from its far side at once, as on the world map. The trail's own
-- look along itself goes a stretch at a time, and would lead round the bend. nil where there is nothing to say.
miniAt.sits = {}
function miniAt.Toward(north, west)
	local way, at, first = miniAt.way, miniAt.wayAt, miniAt.onward
	local path = miniYou.trail
	if not (way and first and path and type(at) == "number" and miniPath.way == way) then return nil end
	local ahead = Onward(miniPath, at, north, west)
	if ahead < first then return nil end
	-- (Past where it was laid to, or cut off its end: its last point.)
	local given = ahead <= miniAt.sat and miniAt.sits[ahead - first + 1]
	return given and given <= path.fed and path.of[given] or path.n
end

-- (A minimap line's unit: LEG.miniLine of the world map's, growing as the minimap is zoomed and with a minimap
-- made larger, never finer on screen for one made smaller: a line a pixel or two across is a jagged one.)
function ns.MiniUnit()
	return LEG.miniLine * miniGrow * math.max(1, UIParent:GetEffectiveScale() / Minimap:GetEffectiveScale())
end
-- The trail to the leading pin `to`, laid on the plate (shot, plate) for the player at (north, west).
-- (Carried or walking an escort: no trail. Its own line is drawn, ns.Trailless.)
-- miniAt.laid: all it was laid from (miniAt.Stands).
local function LayMiniLines(to, shot, plate, north, west)
	local unit = ns.MiniUnit()
	Begin(miniYou, unit)
	miniYou.anchor = plate
	-- (Its link runs as far as the trail is laid: out of sight.)
	miniYou.far = miniAt.AHEAD * miniAt.Reach(shot.radius, shot.square)
	miniAt.short = false
	miniAt.lays = miniAt.lays + 1
	local laid = miniAt.laid
	laid.shot, laid.gen, laid.none, laid.way = shot, shot.gen, true, false
	if to and to.stop and to.on and not ns.Trailless() and not ns.Home(to.stop) then
		local stop = to.stop
		local count = miniAt.Trail(to, shot, north, west)
		if count > 1 then
			Ribbon(miniYou, count, stop.color)
			miniYou.trail.leadX, miniYou.trail.leadY = miniAt.leadX, miniAt.leadY
		end
		local foot = miniAt.wayFoot
		laid.none, laid.way, laid.at = false, miniAt.way or false, miniAt.wayAt or false
		laid.north, laid.west, laid.continent = stop.north, stop.west, stop.continent
		laid.footNorth, laid.footWest = foot and foot.north or false, foot and foot.west or false
		laid.color, laid.rim, laid.unit = stop.color or false, to.rim, unit
		laid.fromNorth, laid.fromWest = north, west
		laid.r, laid.g, laid.b = Maps.TrailColor()
	end
	Finish(miniYou)
end

-- Whether the trail stands as it was laid: on the same drawing of the plate, along the same way to the same
-- place, in the same color and width. A route built again changes none of that most times, and laying the trail
-- again sets every stroke of it. It stands then: its start goes on following the player, and it is laid again
-- as one walked along is (PlaceMiniPins). The stop it leads to is the one asked about from now on.
-- (A straight one, where the ground knows no way, runs from where the player stood: it stands only there.)
function miniAt.Stands(to, shot, north, west)
	local laid = miniAt.laid
	if laid.shot ~= shot or laid.gen ~= shot.gen then return false end
	local stop = to and to.on and to.stop
	if not stop or ns.Trailless() or ns.Home(stop) then return laid.none == true end
	if laid.none then return false end
	local way, at, foot
	if stop.north then way, at, foot = ns.TrailWay(stop) end
	if (way or false) ~= laid.way or (at == "working") ~= (laid.at == "working") then return false end
	if not way and at ~= "working" and (north ~= laid.fromNorth or west ~= laid.fromWest) then return false end
	if not (stop.north == laid.north and stop.west == laid.west and stop.continent == laid.continent
		and (foot and foot.north or false) == laid.footNorth and (foot and foot.west or false) == laid.footWest
		and (stop.color or false) == laid.color and to.rim == laid.rim and ns.MiniUnit() == laid.unit) then
		return false
	end
	local r, g, b = Maps.TrailColor()
	if r ~= laid.r or g ~= laid.g or b ~= laid.b then return false end
	miniAt.way, miniAt.wayAt, miniAt.wayTo, miniAt.wayFoot = way, at, stop, foot
	return true
end

-- Where the leading pin waits at the rim, as shares of the minimap's range: where the trail leaves the
-- minimap (at its rim, brought in to PIN.edge), or out along where it ends; with no trail, out along (fx, fy).
-- (px, py): the player on the plate. The way to walk is the one the ribbon shows.
-- A stretch that ends inside the rim does not leave it there: only one that ends outside is asked about. Which
-- one it left by is kept (miniAt.rim.at), with how far the player may walk from where they stood (x, y) and
-- every point before it still be inside (room, the plate's pixels): until then the look begins there, not at
-- the stretch walked on. Kept for one laying of the trail (miniAt.lays).
-- Off the trail the line runs from the player to where its link leads (the trail's toX, toY) and along the
-- trail from there: the link first, then the stretches after the one it stands in for. Looked at whole each time.
miniAt.rim = { at = 0, room = 0, x = 0, y = 0 }
function miniAt.Rim(fx, fy, px, py, radius, square)
	local path = miniYou.trail
	local x, y = fx, fy
	if path and path.n > 1 then
		local from, n = math.max(2, miniYou.seek or 2), path.n
		local alongX, alongY = path.x, path.y
		local edge = Maps.RIM * radius
		local rim = miniAt.rim
		local walked = math.sqrt((px - rim.x) ^ 2 + (py - rim.y) ^ 2)
		local first = from
		local toX, toY = path.toX, path.toY
		if toX then
			rim.lays, walked = nil, 0
			local _, _, bx, by, cut = Maps.Within(0, 0, (toX - px) / radius, (toY - py) / radius, square, Maps.RIM)
			if bx and cut then
				x, y = bx, by
				first = n + 1
			else
				x, y = (alongX[n] - px) / radius, (alongY[n] - py) / radius
				first = from + 1
			end
		elseif rim.lays == miniAt.lays and rim.radius == radius and rim.square == square and rim.at >= from and walked < rim.room then
			first = rim.at
			x, y = (alongX[n] - px) / radius, (alongY[n] - py) / radius
		else
			rim.lays, rim.radius, rim.square, rim.x, rim.y, rim.room = miniAt.lays, radius, square, px, py, math.huge
			walked = 0
			x, y = (alongX[n] - px) / radius, (alongY[n] - py) / radius
		end
		rim.at = n + 1
		for i = first, n do
			local dx, dy = alongX[i] - px, alongY[i] - py
			local spare = edge - (square and math.max(math.abs(dx), math.abs(dy)) or math.sqrt(dx * dx + dy * dy))
			if spare > 0 then
				if spare - walked < rim.room then rim.room = spare - walked end
			else
				local _, _, bx, by, cut = Maps.Within((alongX[i - 1] - px) / radius, (alongY[i - 1] - py) / radius, dx / radius, dy / radius,
					square, Maps.RIM)
				if bx and cut then
					x, y = bx, by
					rim.at = i
					break
				end
				-- (Outside, and not left by here: the trail begins past the rim. Looked at whole each time.)
				rim.room = 0
			end
		end
	end
	local out = square and math.max(math.abs(x), math.abs(y)) or math.sqrt(x * x + y * y)
	if out > 0 then x, y = x * PIN.edge / out, y * PIN.edge / out end
	return x, y
end

-- The leading pin, waiting at the rim. It glides there: where the trail leaves the minimap shifts when
-- another way is found, and a pin that leapt with it would never hold still.
function miniAt.Wait(pin, px, py, radius, square, scale)
	local stop = pin.stop
	scale = pin.sized or scale
	local x, y = miniAt.Rim(pin.fx, pin.fy, px, py, radius, square)
	local now = GetTime()
	if pin.glided == stop and pin.glidedFor == R.built and pin.gx then
		local share = math.min(1, (now - pin.glidedAt) / LEG.glide)
		local tx, ty = x, y
		x, y = pin.gx + (tx - pin.gx) * share, pin.gy + (ty - pin.gy) * share
		-- (Not there yet: placed again next frame, though nothing else has moved.)
		if math.max(math.abs(x - tx), math.abs(y - ty)) * radius > miniAt.GLIDING then miniAt.gliding = true end
	end
	pin.glided, pin.glidedFor, pin.glidedAt, pin.gx, pin.gy = stop, R.built, now, x, y
	pin.fx, pin.fy = x, y
	miniAt.Hold(pin, Minimap, x * radius / scale, y * radius / scale)
end

-- The walkers' ways on the minimap (miniWalks), whole, on the plate drawn at `shot` (the mask cuts them
-- at the rim). With no shot, none.
-- A walker's way is dotted: a small square dot every DOT_EVERY screen pixels along it, in its color,
-- the spacing carried on from one stretch to the next (dotAt: how far into a gap the last one ended).
-- The dots are plain textures of their own (walkDots), laid where the pen lays: one texture a dot, no
-- stroke under them.
miniAt.DOT_EVERY, miniAt.DOT_SIZE = 7, 3
miniAt.stretches = setmetatable({}, { __mode = "k" })   -- (a walker's stretch: its points in world yards, DrawMini)
miniAt.walkDots = { used = 0, shown = 0 }
function miniAt.Dots(ax, ay, bx, by, alpha, color)
	local dx, dy = bx - ax, by - ay
	local length = math.sqrt(dx * dx + dy * dy)
	if not (length > 0) then return end
	local unit = walkPen.unit or 1
	local step, size = miniAt.DOT_EVERY * unit, miniAt.DOT_SIZE * unit
	if not (step > 0) then return end
	local pool = miniAt.walkDots
	-- (A walker of no kind of its own: the trail's color, as a stroke would be.)
	local r, g, b
	if color then r, g, b = color[1], color[2], color[3] else r, g, b = Maps.TrailColor() end
	local start = miniAt.dotAt or 0
	local s = (step - start % step) % step
	-- (Each dot by where it is, a whole step after the last: never more than 400 a stretch.)
	for _ = 1, 400 do
		if s > length then break end
		local used = pool.used + 1
		pool.used = used
		local dot = pool[used]
		if not dot then
			dot = walkPen.owner:CreateTexture(nil, "ARTWORK")
			dot:SetSnapToPixelGrid(false)
			dot:SetTexelSnappingBias(0)
			dot:SetColorTexture(1, 1, 1, 1)
			if walkPen.mask then dot:AddMaskTexture(walkPen.mask) end
			pool[used] = dot
		end
		dot:SetSize(size, size)
		dot:SetPoint("CENTER", walkPen.anchor, "CENTER", ax + dx * s / length, ay + dy * s / length)
		dot:SetVertexColor(r, g, b, alpha)
		if used > pool.shown then
			pool.shown = used
			dot:Show()
		end
		s = s + step
	end
	miniAt.dotAt = start + length
end
-- (miniAt.walked: what they were last laid from. The same stretches on the same drawing of the plate stand.)
local function LayMiniWalks(shot, plate)
	local unit = ns.MiniUnit()
	local walked = miniAt.walked
	local count = shot and #miniWalks or 0
	local same = walked.n == count and walked.shot == shot and walked.gen == (shot and shot.gen) and walked.plate == plate
		and walked.unit == unit
	local EACH = 5
	for i = 1, same and count or 0 do
		local walk, at = miniWalks[i], (i - 1) * EACH
		local color = walk.color
		if walked[at + 1] ~= walk.north or walked[at + 2] ~= (walk.lit and true or false) or walked[at + 3] ~= (color and color[1] or false)
			or walked[at + 4] ~= (color and color[2] or false) or walked[at + 5] ~= (color and color[3] or false) then
			same = false
			break
		end
	end
	-- (No color of their own: the trail's, which may be another now.)
	local r, g, b = Maps.TrailColor()
	if same and walked.r == r and walked.g == g and walked.b == b then return end
	walked.n, walked.shot, walked.gen, walked.plate, walked.unit = count, shot, shot and shot.gen, plate, unit
	walked.r, walked.g, walked.b = r, g, b
	for i = 1, count do
		local walk, at = miniWalks[i], (i - 1) * EACH
		local color = walk.color
		walked[at + 1], walked[at + 2] = walk.north, walk.lit and true or false
		walked[at + 3], walked[at + 4], walked[at + 5] = color and color[1] or false, color and color[2] or false, color and color[3] or false
	end
	for i = count * EACH + 1, #walked do walked[i] = nil end
	Begin(walkPen, unit)
	walkPen.anchor = plate or Minimap
	miniAt.walkDots.used = 0
	for _, walk in ipairs(shot and miniWalks or ns.LEGS.none) do
		local lx, ly
		miniAt.dotAt = 0
		local alpha = walk.lit and 1 or LEG.way
		for i = 1, #walk.north do
			local x, y = miniAt.On(shot, walk.north[i], walk.west[i])
			if lx then miniAt.Dots(lx, ly, x, y, alpha, walk.color) end
			lx, ly = x, y
		end
	end
	Finish(walkPen)
	-- (The dots not laid this time put away.)
	local pool = miniAt.walkDots
	for i = pool.used + 1, pool.shown do pool[i]:Hide() end
	pool.shown = pool.used
end

-- What the minimap reads at its beat, not at every frame: whether it turns with the player, its shape, whether
-- they are home (ns.Home), and the way the trail was laid along, asked of the ground again. ShyWay says nothing
-- of a way found or found anew: whoever draws it asks.
-- WAY_ASKS times a second; WAY_WAITS while the first way there is worked out, so it shows as it is found.
-- (Standing still with nothing new, the way is asked more seldom: ns.TrailWay.)
function miniAt.Beat(now, carried)
	miniAt.turns = C_CVar.GetCVarBool("rotateMinimap") and true or false
	miniAt.square = Shy.MinimapShape() == "SQUARE"
	miniAt.per = UI.Per(Minimap) or false
	-- The Icon Scale sizes the player's arrow. A new one: the arrow's direction is forgotten, so miniAt.Face
	-- reports a change and the trail's start is placed again.
	local arrow, icons = miniAt.arrow, miniAt.Icons()
	if icons ~= arrow.scale then arrow.scale, arrow.facing = icons, false end
	-- Already on the lit ground: the area is the direction. No ribbon is asked for, and none is kept. (Unless the
	-- way in changes level: then it is laid as anywhere, ns.Home.)
	-- Carried: no way to walk.
	local home = ns.Home(miniHeading and miniHeading.stop)
	if home ~= miniAt.home or carried ~= miniAt.carried then miniAt.home, miniAt.carried, miniAt.stale = home, carried, true end
	if home then miniAt.way, miniAt.wayAt, miniAt.wayTo = nil, nil, nil end
	local every = 1 / miniAt.WAY_ASKS
	local trailTo = miniAt.wayTo
	if not home and not miniAt.stale and trailTo and miniHeading and miniHeading.stop == trailTo and trailTo.north then
		local waiting = miniAt.wayAt == "working"
		if waiting then every = 1 / miniAt.WAY_WAITS end
		local way, at = ns.TrailWay(trailTo, 0)
		-- Another way table, or the first answer after "working": not which point they walk toward (that
		-- moves on as they walk; Shy.Maps.Start follows them along the trail laid, and is told of it: miniAt.Toward).
		-- (Laid at the next frame: the ask that brought it and the laying of it are each a frame's work.)
		if way ~= miniAt.way or (waiting and at ~= "working") then
			miniAt.late = true
		elseif type(at) == "number" then
			miniAt.wayAt = at
		end
	end
	miniAt.beatAt = now + every
end

-- Whether the minimap has more to do though you stand still: another way to lay, the pin at the rim still gliding,
-- the ground still being laid or gleaming. Else its frame rests until something wakes it (miniAt.Wake): you moving,
-- a zoom, its size, shape or turning, pins chosen anew, the mouse, news of the ground (a way being found is told so).
function miniAt.Busy()
	return miniAt.late or miniAt.gliding or (Ground ~= nil and not Ground.MiniRests())
end
function miniAt.Wake(seconds)
	if miniAt.driver then miniAt.driver:Wake(seconds) end
end
-- Whether what the minimap shows can be changing as you go: a key moving you, your place moved since the last frame
-- (a flight, a fall), or turning round. A turn shows on a minimap that turns with you, and on any minimap while a
-- trail starts on your arrow (miniAt.faces): the arrow turns, and the trail's start with it.
-- (A loading screen lets every key go.)
miniAt.MOVES = { PLAYER_STARTED_MOVING = true, PLAYER_STOPPED_MOVING = false, PLAYER_ENTERING_WORLD = false,
	PLAYER_STARTED_TURNING = true, PLAYER_STARTED_LOOKING = true }
function miniAt.Going()
	if not Shy.Moving() then return false end
	if miniAt.walking or miniAt.turns or miniAt.faces then return true end
	local north, west = W.Here()
	local moved = north ~= miniAt.wentNorth or west ~= miniAt.wentWest
	miniAt.wentNorth, miniAt.wentWest = north, west
	return moved
end

-- Sets the direction the player's arrow points on the minimap (miniAt.arrow.x, y): up on a minimap that turns
-- with the player, else the player's facing. No direction while the game gives no facing. Returns whether it
-- changed. facing: GetPlayerFacing's answer, or nil.
function miniAt.Face(facing)
	local arrow = miniAt.arrow
	local now = miniAt.turns and 0 or facing
	if now == arrow.facing then return false end
	arrow.facing = now
	if now then arrow.x, arrow.y = -math.sin(now), math.cos(now) else arrow.x, arrow.y = nil, nil end
	return true
end
-- The trail's start placed again on the arrow, for a player who only turned. Nothing else on the minimap moved.
function miniAt.Restart(north, west)
	if miniAt.startX then Maps.Start(miniYou, miniAt.startX, miniAt.startY, LEG.miniYou, miniAt.Toward(north, west)) end
end

-- Every frame while anything shows. Standing still with nothing new, nothing is set. Walking, the
-- plate slides and the trail's start and the pin at the rim follow; the rest is laid again only for a new
-- drawing of the plate, or when what it shows changes (miniAt.stale).
local function PlaceMiniPins()
	local reach = C_Minimap.GetViewRadius()
	-- (Kept as the minimap is sized: SetupMini.)
	local radius = miniAt.radius
	-- (Where the player is this frame, asked of the game once for everyone who draws by it: the card's arrow,
	-- the waypoint arrow, this. Each ask hands over new tables.)
	local north, west = W.Here()
	local continent = W.continent
	if not (north and continent and W.map) or not reach or reach <= 0 or radius <= 0 then
		for _, pin in ipairs(miniPins) do
			pin.shownAs = false
			pin:Hide()
		end
		Begin(miniYou, LEG.miniLine)
		Finish(miniYou)
		miniAt.laid.shot, miniAt.lays = nil, miniAt.lays + 1
		LayMiniWalks()
		miniAt.stale, miniAt.room, miniAt.waiter, miniAt.startX, miniAt.faces = true, nil, nil, nil, false
		if Ground then Ground.PlaceMini() end
		-- (Where you are comes back with a move, or a new place: motion wakes it then.)
		return false
	end
	local clocks = miniAt.clocks
	-- The zoom changed: which marks merge has changed too. Re-choose pins now; ground and trail lay on the next frame.
	if reach ~= miniView then
		local from = debugprofilestop()
		ChooseMini("zoom")
		clocks.zoom:Lap(debugprofilestop() - from)
		if miniAt.lightLater then miniAt.Wake() end
		return true
	end
	local now = GetTime()
	local moved = north ~= miniAt.north or west ~= miniAt.west
	-- (Under half a screen pixel since the last placing: nothing on the minimap would move. miniAt.STILL. Whatever is
	-- placed this frame for another reason, a turn or a beat, is placed from where the rest was, so the plate, the pins
	-- and the trail's start stay together.)
	if moved and miniAt.north and miniAt.per and continent == miniAt.view.continent then
		local dn, dw, k = north - miniAt.north, west - miniAt.west, radius * miniAt.per / reach
		if (dn * dn + dw * dw) * k * k < miniAt.STILL then moved, north, west = false, miniAt.north, miniAt.west end
	end
	-- (Another way, seen at the last frame's beat.)
	if miniAt.late then miniAt.late, miniAt.stale = nil, true end
	-- (Chosen anew, carried or set down: read at once. Else at the beat.)
	local carried = ns.Trailless() and true or false
	local beat = miniAt.stale or carried ~= miniAt.carried or now >= (miniAt.beatAt or 0)
	if beat then
		local from = debugprofilestop()
		miniAt.Beat(now, carried)
		clocks.beat:Lap(debugprofilestop() - from)
	end
	local home, square = miniAt.home, miniAt.square
	-- The player's facing can be nil or secret (an instance): the view is then not turned, and the arrow has no
	-- direction (miniAt.Face).
	local faces = GetPlayerFacing()
	if issecretvalue(faces) then faces = nil end
	local facing = miniAt.turns and faces or 0
	-- faced: the arrow points another way than at the last frame. The trail's start is placed again for it.
	local faced = miniAt.Face(faces)
	local v = miniAt.view
	-- Standing still between two beats with nothing new, the ground at rest (Ground.MiniRests): placed again for
	-- the same view, nothing would be set. (At a beat it is all placed: whatever else is read is seen then.)
	local last = miniAt.shot
	if not (beat or moved or miniAt.stale or miniAt.gliding) and last and last.ok and last.gen == miniAt.gen and facing == miniAt.facing
		and reach == v.reach and radius == v.radius and continent == v.continent and (not Ground or Ground.MiniRests()) then
		if faced then miniAt.Restart(north, west) end
		return miniAt.Busy()
	end
	miniAt.facing = facing
	local sin, cos = 0, 1
	if facing ~= 0 then sin, cos = math.sin(facing), math.cos(facing) end
	if Ground then
		local from = debugprofilestop()
		Ground.PlaceMini(continent, north, west, reach, radius, sin, cos, square)
		clocks.ground:Lap(debugprofilestop() - from)
	end
	v.north, v.west, v.reach, v.radius, v.continent, v.sin, v.cos, v.square = north, west, reach, radius, continent, sin, cos, square
	local shot, plate = miniAt.Carry(v)
	local drawn = shot ~= miniAt.shot or shot.gen ~= miniAt.gen
	-- Standing still with nothing new: the plate has not moved, nor anything on it.
	if not (drawn or miniAt.stale or miniAt.gliding or moved) then
		if faced then miniAt.Restart(north, west) end
		return miniAt.Busy()
	end
	miniAt.north, miniAt.west = north, west
	if moved then lit.miniDirty = true end
	-- The body's skull: shown or not (miniAt.Body). When that changes every pin is looked at again and the trail
	-- is laid again, since it ends at the skull or at the body's place.
	local skull, ring = miniAt.Body(miniHeading, miniAt.skull, continent, north, west, reach, radius, sin, cos)
	local turned = skull ~= miniAt.skull
	miniAt.skull = skull
	miniAt.Mask(radius, square)
	local px, py = miniAt.On(shot, north, west)
	-- SetPoint offsets are in the pin's own scale.
	local scale = miniScale
	-- Pins are exactly on their places and never make room (as on a zone map). One in range stands on the
	-- plate, put there again only for a new drawing of it; out of range only the leading pin shows,
	-- waiting at the rim (miniAt.Wait, once the trail is where it is this frame).
	-- They are looked at again for a new drawing of the plate, when chosen anew, and once the player has walked
	-- as far as any of them had room for (miniAt.room, in the plate's pixels from roomX, roomY): to where one comes
	-- in range or leaves it, or begins to fade over their arrow. Meanwhile each stands as it stood on the plate.
	local waiter, room = miniAt.waiter, miniAt.room
	if drawn or miniAt.stale or turned or not room or (px - miniAt.roomX) ^ 2 + (py - miniAt.roomY) ^ 2 >= room * room then
		waiter, room = nil, math.huge
		for _, pin in ipairs(miniPins) do
			local stop = pin.stop
			if stop then
				-- (A pin on the spot of ground the player is on shows nothing, and no line runs to or from it.)
				local here = stop.continent == continent and not pin.inside and not (home and pin == miniHeading)
				local x, y, out = 0, 0, 0
				if here then
					-- From the player, as shares of the minimap's range.
					x, y = miniAt.On(shot, stop.north, stop.west)
					local lx, ly = (x - px) / radius, (y - py) / radius
					out = square and math.max(math.abs(lx), math.abs(ly)) or math.sqrt(lx * lx + ly * ly)
					pin.fx, pin.fy = lx, ly
				end
				-- The body's pin never waits at the rim. Its skull shows on the body's place or not at all (miniAt.Body).
				-- pin.on stays true while the skull is hidden, so the trail is still laid to the body.
				local body = skull ~= nil and pin == miniHeading
				local waiting = not body and out >= PIN.edge
				local shown = here and (not waiting or pin.next)
				if body then shown = here and skull end
				pin.on, pin.near = body and here or shown, here and not waiting
				local far, touch
				if here then
					local spare = math.abs(out - PIN.edge)
					if body then
						-- Looked at again where the skull comes on or goes off, and where it meets the player's arrow.
						far = math.sqrt(pin.fx * pin.fx + pin.fy * pin.fy)
						spare = math.huge
						if ring then spare = math.abs(far - (skull and ring or ring - miniAt.HOLD)) end
						if skull then
							touch = (Maps.ARROW.tip * miniAt.arrow.scale + miniAt.Skull(pin)) / radius
							-- (It changes only between touching the arrow and being gone under it.)
							local gone = touch * Maps.BODY.gone
							spare = math.min(spare, far > touch and far - touch or far < gone and gone - far or 0)
						end
					elseif not waiting then
						spare = math.min(spare, out - LEG.miniClear)
					end
					if spare < room then room = spare end
				end
				if shown ~= pin.shownAs then
					pin.shownAs = shown
					pin:SetShown(shown)
				end
				if shown then
					-- (A pin over the player's arrow fades with its nearness, so the arrow shows through. The skull on the
					-- gravestone keeps its strength until the two meet: Shy.Maps.Clear.)
					local clear = out < LEG.miniClear and (LEG.miniClearLow + (1 - LEG.miniClearLow) * out / LEG.miniClear) or 1
					if touch then clear = Maps.Clear(far, touch) end
					local alpha = math.floor((waiting and PIN.waiting or (stop.party and 0.75 or 1) * clear) * 255 + 0.5) / 255
					if alpha ~= pin.alphaAs then
						pin.alphaAs = alpha
						pin:SetAlpha(alpha)
					end
					if waiting then
						waiter = pin
					else
						pin.glided = nil
						local own = pin.sized or scale
						miniAt.Hold(pin, plate, x / own, y / own)
					end
				end
			end
		end
		miniAt.waiter = waiter
		miniAt.room, miniAt.roomX, miniAt.roomY = math.max(0, room) * radius * miniAt.SLACK, px, py
	elseif waiter then
		-- (Which way the pin at the rim lies from the player now: miniAt.Wait reads it where there is no trail.)
		local x, y = miniAt.On(shot, waiter.stop.north, waiter.stop.west)
		waiter.fx, waiter.fy = (x - px) / radius, (y - py) / radius
	end
	-- The trail: laid again for a new drawing of the plate, for what it leads to or its way changing, or once
	-- the player walks far enough toward the end of one that stops short to see it. Else only its start follows
	-- them, on it or off it (Shy.Maps.Start: off it, its link leads on from where they stand, and nothing of the
	-- trail is laid again for that). (Chosen anew, and all it was laid from the same: it stands, miniAt.Stands.)
	local to = miniHeading
	local relay = drawn or turned or (to and to.on or false) ~= miniAt.trailOn
	if miniAt.stale and not relay then relay = not miniAt.Stands(to, shot, north, west) end
	-- Its start is put on the player's arrow at every frame that gets here, so it never trails the arrow.
	if not relay then
		Maps.Start(miniYou, px, py, LEG.miniYou, miniAt.Toward(north, west))
		miniAt.startX, miniAt.startY = px, py
		-- Laid short of the place (AHEAD of the reach along the way): laid again from here, back to AHEAD,
		-- once less than AGAIN of the reach is left ahead of the player, before its end comes into sight.
		-- (Ahead of where they are along it, path.walked: off it, it shows from further on.)
		local path = miniYou.trail
		if miniAt.short and path and path.n > 1 then
			local reach = miniAt.Reach(radius, square)
			relay = path.along[path.n] - (path.walked or 0) < miniAt.AGAIN * reach
			-- ... or once its end comes within the reach all the same: the way doubled back toward the player.
			-- (Not where the way itself is only known that far: laying it again would end at the same place.)
			if not relay and not miniAt.wayCut then
				relay = (path.x[path.n] - px) ^ 2 + (path.y[path.n] - py) ^ 2 < reach * reach
			end
		end
	end
	if relay then
		miniAt.trailOn = to and to.on or false
		LayMiniLines(to, shot, plate, north, west)
		Maps.Start(miniYou, px, py, LEG.miniYou)
		miniAt.startX, miniAt.startY = px, py
	end
	-- The walks: laid again for a new drawing of the plate, or walks chosen anew (DrawMini).
	if drawn or not miniAt.walksLaid then
		miniAt.walksLaid = true
		LayMiniWalks(shot, plate)
	end
	miniAt.stale, miniAt.shot, miniAt.gen, miniAt.gliding = false, shot, shot.gen, false
	-- (A trail laid starts on the arrow: the frame also runs while the player only turns, miniAt.Going.)
	miniAt.faces = miniYou.firstPiece ~= nil
	if waiter then miniAt.Wait(waiter, px, py, radius, square, scale) end
	return miniAt.Busy()
end

-- Spawn lights on the minimap, as LightMap: the hovered or clicked pin's quests, else the leading stop's.
-- again: only if what it lights differs from the last time, the route's places told no more since.
local function LightMini(again)
	if not Ground then return end
	local on = T.db.minimapPins
	local asked = on and (Asking(true) or look.mini) or nil
	local stop, goals, chosen, kept, inside
	if asked then
		stop, goals, chosen, kept, inside = asked, T.db.goals, true, asked == look.mini, nil
	else
		stop, goals, chosen, kept, inside = on and look.miniHeaded or nil, on and T.db.goals, nil, nil, on and Inside(look.miniHeaded)
	end
	local was = miniAt.lit
	if again and was.at == was.told and was.stop == stop and was.goals == goals and was.view == miniView and was.chosen == chosen
		and was.kept == kept and was.inside == inside then
		return
	end
	was.at, was.stop, was.goals, was.view, was.chosen, was.kept, was.inside = was.told, stop, goals, miniView, chosen, kept, inside
	lit.miniDirty = true
	-- (Other ground lit: whether the player stands on it is read at the next frame, not the next beat.)
	miniAt.beatAt = nil
	miniAt.Wake()
	Ground.ChooseMini(stop, goals, miniView, chosen, kept, inside)
end

-- Choose the minimap's pins: the route's places with the world map's numbers and lit state, and the
-- same Others list the current zone's map shows.
--   how: "told", the route's places were told anew (ns.ApplyPins): its own pins first, then a piece at a time while
--   the frame's share lasts, the rest in the frames after (miniAt.Turn): the ground under them, the objectives' camps
--   a few at a time, the marks off the route once all are (those of the last choice stand meanwhile), the town
--   services. "others": those marks have come. nil: all of it now.
local function DrawMini(how)
	local from = debugprofilestop()
	-- (It may let go of a clicked pin the world map still shows lit.)
	if layer and not layer:IsVisible() then look.owed = true end
	wipe(miniWalks)
	miniAt.walksLaid = nil   -- (the walks are chosen anew: laid again at the next placement)
	miniHeading = nil
	miniAt.stale = true
	-- (The minimap's own plate is drawn again where the player is: what is chosen anew is laid from there.)
	miniAt.own.ok = false
	miniView = C_Minimap.GetViewRadius()
	local levels = Minimap:GetZoomLevels() or 0
	miniGrow = Grown(levels > 1 and Minimap:GetZoom() / (levels - 1), PIN.miniGrow)
	-- A map made larger is scaled up (the skin's handles): its pins grow with it, as the game's own blips do.
	-- (Its scale is kept to notice a resize: the pins are laid again then.)
	miniAt.grown = Minimap:GetScale()
	miniScale = T.db.pinSize * miniGrow
	miniAt.picked = false
	if T.db.minimapPins then
		local Pin, walkers = miniAt.Pin, miniAt.walkers
		ns.WalkersClear(walkers)
		local lap = ns.LapStart()
		local places, _, way, leading = TheWay(PIN.guide)
		lap = Lap("minimap chosen: the way ahead", lap)
		for _, place in ipairs(places) do
			local stop = Stands(place)
			if not miniAt.Past(stop) then
				local pin = Pin(stop, "step", place.lit, place.number)
				if place.lit and not miniHeading then miniHeading = pin end
			end
		end
		-- Everything else on the current zone's map, merged within a pin's reach in yards at this zoom
		-- (objectives within PIN.same, as on the zone map).
		local radius = Minimap:GetWidth() / 2
		local reach = (miniView and miniView > 0 and radius > 0) and PIN.miniSize * PIN.together * miniScale / radius * miniView or 0
		local list = wipe(miniAt.list)
		-- (What the zone's map chose is the minimap's too, until the route is built again: MapPass.)
		local kept = miniAt.others
		local reuseZoom = how == "zoom" and miniAt.othersOn == W.map and not miniAt.choosing
		if not reuseZoom then miniAt.choosing, miniAt.owed = false, false end
		-- (Another map's marks don't stand on this one.)
		if miniAt.othersOn ~= W.map then wipe(kept) end
		if reuseZoom then
			for i, other in ipairs(kept) do list[i] = other end
		elseif W.map then
			miniAt.marked, miniAt.spots = Theirs(W.map, miniAt.marked, miniAt.spots)
			miniAt.covered = miniAt.covered or {}
			local covered, pass = Covers(way, miniAt.covered), MapPass(W.map)
			local chosen
			if how == "told" then
				chosen = look.Asks(pass, W.map, covered, miniAt.marked, true)
			else
				chosen = look.Choose(pass, W.map, covered, miniAt.marked, true, lap)
			end
			if chosen then
				wipe(kept)
				miniAt.othersOn = W.map
				for _, other in ipairs(RunOnly(Others(W.map, covered, miniAt.marked, true, nil, pass))) do
					if other.stop.north then list[#list + 1], kept[#kept + 1] = other, other end
				end
			else
				miniAt.choosing, miniAt.chooseMap, miniAt.chooseCovered = pass, W.map, covered
				for i, other in ipairs(kept) do list[i] = other end
			end
		else
			wipe(kept)
		end
		lap = Lap("minimap chosen: givers and objectives", lap)
		local grouping = miniAt.grouping
		grouping.a = reach
		local groups = Grouped(list, leading, miniAt.Near, grouping)
		for _, group in ipairs(groups) do
			local pin = Pin(group.stop, group.kind, group.lit)
			-- A chosen stop leads whatever else is lit.
			if group.lit and (not miniHeading or group.stop.chosen) then miniHeading = pin end
		end
		-- The leading stop always has a pin: its own mark if nothing above covers it. A stop the arrow was pointed
		-- at takes the trail instead.
		local pointed = you.Pointed()
		local lead = pointed or R.stops[1]
		if miniAt.Past(lead) then lead = nil end
		if (pointed or not miniHeading) and lead and lead.kind ~= "zone" and lead.north then
			ns.StopKey(lead, "lead")
			miniHeading = Pin(lead, ns.StopMark(lead), true)
		end
		-- .next: it waits at the rim while out of range.
		if miniHeading then miniHeading.next = true end
		-- The walkers' ways in world yards, for LayMiniWalks. (Each stretch's points worked out once a continent:
		-- they never move, and a zoom chose them all again.)
		-- (Each walk's entry is used again: miniAt.walks keeps them.)
		local spare = miniAt.walks
		for _, npc in ipairs(walkers) do
			for _, stretch in ipairs(D.Path(npc)) do
				local yards = miniAt.stretches[stretch]
				if not yards or yards.continent ~= W.continent then
					yards = { continent = W.continent, north = {}, west = {} }
					for i = 1, #stretch.points, 2 do
						local continent, north, west = W.ToWorld(stretch.map, stretch.points[i], stretch.points[i + 1])
						if continent == W.continent and north then
							yards.north[#yards.north + 1], yards.west[#yards.west + 1] = north, west
						end
					end
					miniAt.stretches[stretch] = yards
				end
				if #yards.north > 1 then
					local n = #miniWalks + 1
					local walk = spare[n] or {}
					spare[n] = walk
					walk.north, walk.west, walk.lit, walk.color = yards.north, yards.west, walkers[npc], WalkColor(walkers, npc)
					miniWalks[n] = walk
				end
			end
		end
	end
	local pins = miniPins.used
	miniPins:Done()
	-- A clicked pin gone from the minimap is dropped, unless the open world map still has it.
	local had, pickedStop = look.mini, miniAt.picked
	look.mini = pickedStop
	if had and not pickedStop and not (layer and layer:IsVisible() and look.map) then picked = nil end
	look.miniHeaded = T.db.minimapPins and Headed(miniHeading and miniHeading.stop) or false
	miniAt.pins = pins
	local stepSig = T.db.minimapPins and 1 or 0
	if T.db.minimapPins and miniPins then
		for i = 1, #miniPins do
			local pin = miniPins[i]
			local stop = pin.stop
			if stop and pin.drawn == "step" and pin.was and pin.was.count and not pin.inside and stop.north then
				stepSig = stepSig + i * (math.floor(stop.north) * 3 + math.floor(stop.west) * 7 + (stop.continent or 0))
			end
		end
	end
	if stepSig ~= miniAt.stepSig then
		miniAt.stepSig = stepSig
		miniAt.stepGen = (miniAt.stepGen or 0) + 1
	end
	-- (Told anew or zoomed: the ground under the pins is lit as a piece of its own, miniAt.Turn.)
	miniAt.lightLater = how == "told" or how == "zoom"
	if not miniAt.lightLater then LightMini(how == "others") end
	if how == "told" then miniAt.Turn(from) end
	if how ~= "others" and how ~= "zoom" then miniAt.Show() end
end
ChooseMini = DrawMini

-- Death.lua calls this when the player dies, releases or comes back to life. Alive again, the minimap's pins
-- are chosen again at once, so the body's trail and skull are gone in that frame and not when the route is
-- next built.
function ns.BodyNews()
	if miniAt.Past(miniHeading and miniHeading.stop) then DrawMini() end
end

-- What a told drawing left (DrawMini), a piece at a time until look.TURN milliseconds have gone since `from`: the
-- ground under the pins, the objectives' camps a few at a time, the marks off the route once all are chosen.
-- Whether a piece was done.
function miniAt.Turn(from)
	local did = false
	while debugprofilestop() - from < look.TURN do
		local pass = miniAt.choosing
		if miniAt.lightLater then
			miniAt.lightLater = false
			LightMini()
		elseif pass then
			if look.Choose(pass, miniAt.chooseMap, miniAt.chooseCovered, miniAt.marked, true, from) then
				miniAt.choosing, miniAt.owed = false, true
			end
		elseif miniAt.owed then
			DrawMini("others")
		else
			break
		end
		did, miniAt.stale = true, true
	end
	return did
end

-- The minimap's frame shown while it has anything to place or still to do, and what it has placed.
-- (On a flight the pins wait out of sight: nothing on the ground is yours to reach till it lands, and what slid
-- under you all the way was the minimap's every frame. They come back as it lands: ns.OnFlight.)
-- defer: wake the driver to place pins on the next frame instead of running PlaceMiniPins synchronously.
function miniAt.Show(defer)
	local any = not ns.Flying() and (miniAt.pins > 0 or (Ground ~= nil and Ground.OnMini()) or miniAt.choosing ~= false
		or miniAt.owed or miniAt.lightLater or not ns.OTHERS.Held())
	miniDriver:SetShown(any)
	if miniAt.choosing or miniAt.owed or miniAt.lightLater or (defer and any) then miniAt.Wake() end
	if any then
		if not defer then PlaceMiniPins() end
	else
		for i = 1, #miniPins do
			local pin = miniPins[i]
			if pin.shownAs ~= false or pin:IsShown() then
				pin.shownAs = false
				pin:Hide()
			end
		end
		miniAt.stale = true
		if Ground then Ground.PlaceMini() end
	end
end

-- A click on a pin toggles its lights, on both maps. Returns whether it is lit now.
function Pick(pin)
	local off = Holds(pin.stop, picked)
	picked = not off and pin.stop.key or nil
	-- Clicked off: its light goes at once, though the mouse is still on the pin.
	over.hushed = off
	found = nil
	-- Order matters: the pin's own map first, so the other doesn't drop a pick it has no pin for.
	if pin.minimap then
		DrawMini()
		LayMap()
	else
		LayMap()
		DrawMini()
	end
	return picked ~= nil
end

-- Whether a numbered route step marker on the minimap covers world point (continent, north, west), so Ground omits a duplicate spot icon.
function ns.MiniStepGen()
	return miniAt.stepGen or 0
end
function ns.MiniStepCovers(continent, north, west, reach, radius)
	if not (T.db.minimapPins and miniPins) then return false end
	local span = math.max(PIN.same, (radius and radius > 0 and reach) and (PIN.miniSize * PIN.together * miniScale / radius * reach) or 0)
	for i = 1, #miniPins do
		local pin = miniPins[i]
		local stop = pin.stop
		if stop and pin.drawn == "step" and pin.was and pin.was.count and not pin.inside
			and stop.continent == continent and stop.north and W.Between(stop.north, stop.west, north, west) <= span then
			return true
		end
	end
	return false
end

-- The mouse entered a pin (mini: on the minimap), or left it (pin nil).
function Over(pin, mini)
	over.pin, over.mini, over.hushed = pin, mini, false
	if mini then
		lit.miniDirty = true
		LightMini()
	else
		lit.mapDirty = true
		LightMap()
	end
end

local function SetupMini()
	if Ground then Ground.SetupMini() end
	miniPins = Pool(Minimap, PIN.miniSize, true)
	-- Pins made ahead, a few a frame a while after you log in, never in a fight: a first landing in a busy zone would
	-- make them all in its frame. Then where the town services stand, map by map (SERVICE.Where).
	local made = miniAt.MADE
	C_Timer.After(made.wait, function()
		SERVICE.ahead = Shy.Driver(CreateFrame("Frame"), "quest pins: made ahead", function()
			if InCombatLockdown() then return true end
			if not SERVICE.Where(debugprofilestop()) then return true end
			if #miniPins < made.pins then
				for _ = 1, made.each do
					if #miniPins < made.pins then miniPins:Make():Hide() end
				end
				return true
			end
			if mapPins and #mapPins < made.mapPins then
				local pin = mapPins:Make()
				pin:Set("step", false, 1)
				pin:SetBadge("kill")
				pin:SetBadge(nil)
				if layer and not pin.at then
					local at = layer:CreateTexture()
					at:SetSize(1, 1)
					pin.at = at
					pin:ClearAllPoints()
					pin:SetPoint("CENTER", at, "CENTER")
				end
				pin:Hide()
				return true
			end
			if layer and not layer:IsVisible() then
				if youPen and youPen.lines.used == 0 and #youPen.lines < made.trail then
					youPen.unit = 1
					youPen.lines.used = #youPen.lines
					for _ = 1, 4 do
						if #youPen.lines >= made.trail then break end
						Segment(youPen, 0, 0, 1, 0, 4, 1)
					end
					youPen.lines.shown = #youPen.lines
					Begin(youPen, 1)
					Finish(youPen)
					return true
				end
				if walkLines.used == 0 and #walkLines < made.walks then
					walkLines.used = #walkLines
					for _ = 1, 4 do
						if #walkLines >= made.walks then break end
						Pair(walkLines, DASHES.Make)
					end
					walkLines.shown = #walkLines
					walkLines.used = 0
					HideRest(walkLines)
					return true
				end
				local pens = ns.LEGS.pens
				for turn = 2, 4 do
					local pen = pens[turn]
					if not pen then
						pen = Pen(layer, "TOPLEFT", layer, true)
						pen.quiet = true
						pen.sig, pen.sigNext, pen.leg = {}, {}, {}
						pens[turn] = pen
						pens.most = math.max(pens.most or 0, turn)
					end
					if pen.sigCount == nil and pen.lines.used == 0 and #pen.lines < made.leg then
						pen.unit = 1
						pen.lines.used = #pen.lines
						for _ = 1, 4 do
							if #pen.lines >= made.leg then break end
							Segment(pen, 0, 0, 1, 0, 4, 1)
						end
						pen.lines.shown = #pen.lines
						Begin(pen, 1)
						Finish(pen)
						return true
					end
				end
			end
			return false
		end)
	end)
	-- Holds the lines and drives the per-frame placement.
	miniDriver = CreateFrame("Frame", nil, Minimap)
	miniDriver:SetAllPoints()
	-- The plate carries more than the minimap shows (the trail past the rim, the walks whole): the frame
	-- cuts it to the minimap, and the mask (miniAt.Mask) to its rim.
	miniDriver:SetClipsChildren(true)
	miniDriver:Hide()
	miniAt.mask = miniDriver:CreateMaskTexture()
	miniAt.mask:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
	-- The minimap's own plate, while the ground has none to lend (miniAt.Carry).
	miniAt.plate = CreateFrame("Frame", nil, miniDriver)
	miniAt.plate:SetSize(1, 1)
	miniAt.plate:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
	miniYou = Pen(miniDriver, "CENTER", Minimap, false, true)
	miniYou.mask = miniAt.mask
	-- The trail starts on the player's arrow (Shy.Maps.ARROW).
	miniYou.arrow = miniAt.arrow
	-- (Its link: the piece that leads to it from where the player stands, off it. Shy.Maps.Start.)
	miniYou.link = Pen(miniDriver, "CENTER", Minimap, false, true)
	miniYou.link.mask = miniAt.mask
	-- The minimap's radius, kept as it is sized: read at every frame, it would be a call into the game each time.
	miniAt.radius = Minimap:GetWidth() / 2
	Minimap:HookScript("OnSizeChanged", function(_, width)
		miniAt.radius = (width or Minimap:GetWidth()) / 2
		miniAt.Wake()
	end)
	-- Sized by its scale, the map would grow its pins with it: they are chosen again at the new one.
	Shy:On("SHY_MINIMAP_PLACED", function()
		if miniAt.grown and Minimap:GetScale() ~= miniAt.grown then DrawMini("told") end
		-- (The ground's marks are laid again for it: Ground.SetupMini.)
		miniAt.Wake()
	end)
	walkPen = Pen(miniDriver, "CENTER", Minimap, false)
	walkPen.mask = miniAt.mask
	-- (The clocks kept: looked up by name, each was a call at every frame.)
	local clocks = { placing = Shy.Clock("minimap, placing pins"),
		ground = Shy.Clock("minimap: the quest ground placed"), zoom = Shy.Clock("minimap: chosen again for a zoom"),
		beat = Shy.Clock("minimap: its beat, the way asked again") }
	miniAt.clocks = clocks
	-- It follows you (miniAt.Going), and rests while you stand with nothing new (miniAt.Busy). Time only: counting the
	-- heap here ran three times a frame whenever the minimap showed anything.
	miniAt.driver = Shy.Driver(miniDriver, "minimap, a frame", function(elapsed)
		local from = debugprofilestop()
		-- The objectives' camps still to choose: the next few, and the pins chosen with them once all are.
		-- (What a told drawing left: the next pieces of it.)
		if miniAt.Turn(from) then miniAt.Show() end
		-- (Those no map shows, while the world map isn't drawing them: ns.OTHERS.Hold.)
		local holding = not ns.OTHERS.Held() and not (layer and layer:IsVisible())
		if holding then holding = not ns.OTHERS.Hold(debugprofilestop()) end
		local busy = PlaceMiniPins() or miniAt.choosing ~= false or miniAt.owed or miniAt.lightLater or holding
		clocks.placing:Lap(debugprofilestop() - from)
		GroundOnMini(elapsed or 0)
		return busy or miniAt.Going()
	end)
	-- You on your way, or done: from now on, and once more where you stopped.
	Shy:On("SHY_MOVING", function() miniAt.Wake() end)
	ns.OnFlight(function() miniAt.Show(true) end)
	-- (Camps no map shows wait while you are carried: asked again as you land.)
	ns.OnFlight(ns.OTHERS.Landed)
	Shy:On("SHY_RIDE", ns.OTHERS.Landed)
	-- What else moves a pin: a zoom, the minimap turning with you or not, its shape.
	local events = CreateFrame("Frame")
	events:RegisterEvent("MINIMAP_UPDATE_ZOOM")
	events:RegisterEvent("CVAR_UPDATE")
	for event in pairs(miniAt.MOVES) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", function(_, event, name)
		local move = miniAt.MOVES[event]
		if move ~= nil then
			if event ~= "PLAYER_STARTED_TURNING" and event ~= "PLAYER_STARTED_LOOKING" then miniAt.walking = move end
			-- (Turning or looking round shows on a minimap that turns with you, and where a trail starts on your arrow.)
			if move and (event == "PLAYER_STARTED_MOVING" or miniAt.turns or miniAt.faces) then miniAt.Wake() end
		elseif event == "MINIMAP_UPDATE_ZOOM" then
			miniAt.Wake()
		elseif type(name) == "string" and name:lower() == "rotateminimap" then
			miniAt.beatAt = nil
			miniAt.Wake()
		end
	end)
	-- (A zoom set from code may come with no event.)
	hooksecurefunc(Minimap, "SetZoom", function() miniAt.Wake() end)
	hooksecurefunc(Shy, "SetMinimapShape", function()
		miniAt.beatAt = nil
		miniAt.Wake()
	end)
	-- The mouse on the minimap is looked under as it moves there, and once as it leaves (GroundOnMini).
	Minimap:HookScript("OnEnter", function()
		lit.overMini = true
		miniAt.Wake(lit.LOOK)
	end)
	Minimap:HookScript("OnLeave", function()
		lit.overMini = nil
		lit.miniDirty = true
		miniAt.Wake(lit.LOOK)
	end)
	if Shy.Hover then
		Shy.Hover.OnCursor(function()
			miniAt.Wake(lit.LOOK)
		end, function() return lit.overMini == true end)
	end
	miniDriver:HookScript("OnHide", function()
		lit.miniDirty = true
		SayGround("mini", nil)
	end)
end

-- What decides whether the trail stands on the lit ground, said in chat (finding faults: /shy quest trail).
T:Command("trail", nil, function()
	local lead = R.stops[1]
	local ground = ns.Ground
	local say = {}
	local function Add(text) say[#say + 1] = text end
	Add(("on the lit ground %s, carried %s, lead %s (%s)"):format(tostring(ground and ground.Standing()), tostring(ns.Carried()),
		tostring(lead and lead.kind), tostring(lead and (lead.title or lead.key))))
	if lead and lead.north then
		local level, up = W.Prefer(lead)
		Add(("found here %s, inside %s, level ahead %s, home %s; led to level %s up %s; same world %s, known %s"):format(
			tostring(lead.among ~= nil), tostring(Inside(lead)), tostring(ns.LevelAhead(lead)), tostring(ns.Home(lead)),
			tostring(level), tostring(up), tostring(lead.continent == W.continent), tostring(W.Known())))
		local way, at = W.Way(lead.continent, lead.north, lead.west, level, up)
		if type(way) == "table" then
			local looks, last = {}, nil
			for i = 1, way.n do
				local look = way.look and way.look[i] or 0
				if look ~= last then looks[#looks + 1] = i .. ":" .. tostring(look) end
				last = look
			end
			Add(("way: %d points, walking toward %s, levels %s, last change at %d"):format(way.n, tostring(at), table.concat(looks, " "), LastTurn(way)))
		else
			Add("way: " .. tostring(way) .. " " .. tostring(at))
		end
	end
	Add(("world map trail to %s (%s), minimap leads %s, its pin shown %s, inside %s"):format(tostring(you.to and you.to.stop and you.to.stop.kind),
		you.to and (you.to.off and "off the map" or "on it") or "none", tostring(miniHeading and miniHeading.stop and miniHeading.stop.kind),
		tostring(miniHeading and miniHeading.on), tostring(miniHeading and miniHeading.inside)))
	for _, line in ipairs(say) do T:Print(line) end
end)

-- Draw both maps again. What the ground gathered is forgotten here and nowhere else: it is good for as
-- long as the route and the log are, so opening the map or changing the map shown gathers nothing twice.
--   fresh: the route was just built, so what TheWay kept for it stands (the card has asked already).
function ns.ApplyPins(fresh)
	-- (Whoever else draws them hears when the services switched on change: bus SHY_TOWN_SERVICES.)
	local told, on = SERVICE.told, T.db.services
	local changed = told.version ~= (D.shopsVersion or false)
	for _, kind in ipairs(ns.SERVICES) do
		local now = on and on[kind] and true or false
		if told[kind] ~= now then changed, told[kind] = true, now end
	end
	if changed then
		local first = not told.seen
		told.seen, told.version = true, D.shopsVersion or false
		if not first then Shy:Fire("SHY_TOWN_SERVICES") end
	end
	if not layer then return end
	if not fresh then wayFor = nil end
	ns.TRAIL.Forget()
	-- (What the marks off the route were drawn from: a build that changes only this draws them again.)
	look.read = look.Read()
	if Ground then Ground.Forget() end
	for _, pass in pairs(passes) do
		wipe(pass.spots)
		wipe(pass.chose)
		pass.zones, pass.zoning = nil, nil
	end
	wipe(bests)
	for _, made in pairs(ns.OTHERS.party) do made.zone = false end
	local later = ns.OTHERS.later
	later.at = 1
	wipe(later.key)
	wipe(later.id)
	wipe(later.index)
	wipe(later.has)
	miniAt.lit.told = miniAt.lit.told + 1
	DrawMap()
	DrawMini("told")
	-- The map's quest log wears the route's numbers and lights (LogRows.lua).
	if ns.LogRows then ns.LogRows.Paint() end
	-- (Whoever else draws the map hears that the route's places may have moved: ns.PinOn, ns.PinsSaid.)
	Shy:Fire("SHY_QUEST_PLACES")
end

-- What the marks off the route read besides it, as one text: which quests are on offer (L.version: a quest
-- taken, handed in or abandoned, a level, a standing) and the log's quests, each ready, failed or open with
-- which of its objectives are done. Givers, turn-ins and objective marks come from these, not the route.
-- (Made again only once the log's stamp, L.version or the quests set aside have moved: look.reading keeps what it
-- was made from.)
look.reading = { aside = {} }
look.Read = function()
	local was = look.reading
	-- (A quest skipped, or included again, is drawn so: Route.lua, R.Skip.)
	local aside = type(ns.char and ns.char.aside) == "table" and ns.char.aside or ns.LEGS.none
	local same = was.text ~= nil and was.stamp == L.stamp and was.version == L.version
	if same then
		local count = 0
		for id, how in pairs(aside) do
			count = count + 1
			if was.aside[id] ~= how then
				same = false
				break
			end
		end
		same = same and count == was.count
	end
	if same then return was.text end
	local out = { L.version }
	wipe(was.aside)
	was.count = 0
	for id, how in pairs(aside) do
		out[#out + 1] = id .. how
		was.aside[id], was.count = how, was.count + 1
	end
	for _, entry in ipairs(L.order) do
		out[#out + 1] = entry.id .. (entry.complete and "c" or entry.failed and "f" or "o")
		for _, goal in ipairs(entry.goals or ns.LEGS.none) do out[#out + 1] = goal.finished and "1" or "0" end
	end
	was.text, was.stamp, was.version = table.concat(out, " "), L.stamp, L.version
	return was.text
end

function ns.SetupPins()
	-- (ShyCore's map drawing comes with a restart of the game, not a reload: until then, no pins.)
	if not Shy.Maps then return end
	ns.LEGS.Steps()
	SetupMap()
	SetupMini()
	ns.OnRoute(function(rebuilt, changes)
		if not rebuilt then return end
		-- Another theme, and only that: a guide's lines in their new colors. No pin, line or ground reads those, and
		-- what follows the theme follows it by itself.
		if changes and changes.recolored and look.Read() == look.read then return end
		-- The stops and order stand, and so does what the other marks read: only yards and trails may have
		-- changed (terrain, a remeasure). A giver whose quest was just taken is no stop of the route's, and
		-- would stay on both maps if only the route were asked.
		if changes and changes.same and look.Read() == look.read then
			ns.TRAIL.Forget()
			miniAt.stale = true
			miniAt.Wake()
			look.Wake(LEG.youEvery * 2)
			return
		end
		ns.ApplyPins(true)
	end, true)
	-- A leg's way over the ground came to be known: the legs follow it now.
	Shy:On("SHY_TERRAIN", function(why)
		local LEGS = ns.LEGS
		-- (The minimap reads the way and whether you're home at its next frame. The map's trail looks again too.)
		miniAt.beatAt = nil
		miniAt.Wake()
		look.Wake(LEG.youEvery * 2)
		-- (A flight point learned: a leg's journey may fly now. Each is asked again.)
		if why == "flights" or why == "way" then
			LEGS.Forget()
			LEGS.more = LEGS.more or GetTime()
		end
		-- (The legs alone, in the map's next frame: nothing else on the map reads a leg's way. The whole map was
		-- laid again for each piece of news.)
		if LEGS.ways.waiting then LEGS.more = LEGS.more or GetTime() end
	end)
	-- The finder's lens on the map's bar too (ShyMaps), as on the card: opened from the map, it lists the
	-- quests of the zone the map shows (a continent or the world: of the zone you are in). Asked again as a part
	-- comes in (ShyMaps turned on after this; a key given twice changes nothing), and gone while this one sleeps.
	local function Lens()
		local maps = Shy.addons.Maps
		if not (maps and maps.BarButton and ns.Find) then return end
		maps:BarButton("find", {
			art = "Interface\\Common\\UI-Searchbox-Icon", size = 11,
			shown = function() return Shy.addons.Quest ~= nil end,
			-- (No hover: a lens is plain to anyone.)
			click = function()
				local map = Shy.Maps.ShownMap()
				local info = map and Shy.MapInfo(map)
				ns.Find.Toggle(nil, nil, (info and info.mapType >= Enum.UIMapType.Zone) and map or nil)
			end,
		})
	end
	Lens()
	Shy:On("SHY_JOINED", Lens)
end
