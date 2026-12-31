-- Pins and route lines on the world map and the minimap. Marks.lua draws a pin's picture, Ground.lua the lit areas
-- where a quest is done, Shy.Maps (ShyCore) the lines.
--
-- Never add these to the world map's pin pools: addon pins there can block the map's protected actions in combat.
-- They're plain frames on a layer from Shy.Maps, which is over the game's canvas or ShyMaps' view.
--
-- Terms
--   stop      a place and what to do there, from Route.lua: { kind, actions, map, x, y, continent, north, west, ... }.
--             x and y are map units (0 to UNITS), north and west are world yards.
--   view      a guide step, from Guide.lua. It has the same position fields.
--   lead      the stop you're being led to, R.stops[1]
--   trail     the line from you to the lead (Shy.Maps.Ribbon)
--   leg       a line from one numbered pin to the next, on the world map only
--   walk      the order the pins are visited. Legs are numbered by their index in it, "turn" in the leg code.
--   lay       to place or draw what was gathered
--   build     R.built, which changes when the route is built again
--   plate     the minimap frame everything on it is anchored to. It slides as you walk (miniAt.Carry).
--
-- Rules
--   * A place has the same number on every map, at every zoom and on the minimap.
--   * On a zone map a pin is always exactly on its place. On wider maps pins move aside for each other (Clear).
--   * Nothing is shown twice: marks of one kind that overlap merge, and what a numbered pin covers gets no pin.
--   * Work is split over frames (look.Turn, miniAt.Turn). Don't add work or make tables in code that runs per frame.
--
-- This file is close to Lua's limit of 200 locals, and some functions to 60 upvalues. That's why so much is kept in
-- tables: look and laid (world map), you (its trail), miniAt (minimap), ns.LEGS, ns.VOYAGE and ns.OTHERS.

local ADDON, ns = ...
local T = ns.T
local D, W, L, R, Z, G, Tips = ns.Data, ns.World, ns.Log, ns.Route, ns.Zones, ns.Guide, ns.Tips
local UI = Shy.UI
local C = UI.colors

local UNITS = 10000
local PIN = {
	mapSize = 27,
	miniSize = 16,
	grow = Shy.Maps.MARKER.grow - 1,  -- extra pin size at the world map's closest zoom
	miniGrow = 0.3,  -- extra pin size at the minimap's closest zoom
	edge = 0.86,  -- how far toward the minimap's rim a pin can be, as a share of the radius
	waiting = 0.7,  -- alpha of the leading pin while it waits at the rim
	zones = 5,  -- zones suggested on the world map
	guide = 8,  -- guide steps to look ahead on the minimap and the card
	guideFar = 40,  -- and on the world map
	room = 0.92,  -- clearance a pin keeps, in pin sizes
	merge = 1.15,  -- route places nearer than this many pin sizes are one pin
	place = 60,  -- yards: guide steps nearer than this are one route place, on every map
	levels = Shy.MINIMAP_LEVEL.pins,  -- pins that get a separate frame level. The first pins taken are on top.
	names = 3,  -- names listed in the note at the top of the map
	together = 0.8,  -- marks of one kind nearer than this many pin sizes merge
	same = 12,  -- yards: objectives nearer than this are one mark on a zone map
	goalNear = 600,  -- map units: objectives of one quest nearer than this share a mark
	goalArrive = 60,  -- yards: a mark moves to another of its places once you're this near that one
}
-- Picture sizes by marker class, as shares of the pin's size (mark:SetPainted). The picture's file is larger than what
-- is painted in it, hence PAINT.fill.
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
-- The pin scale at a zoom. zoomed: 0 (widest) to 1 (closest). most: PIN.grow or PIN.miniGrow.
local function Grown(zoomed, most)
	-- A map with a single zoom level can give nil or NaN.
	if not zoomed or zoomed ~= zoomed then zoomed = 0 end
	return 1 + most * math.max(0, math.min(1, zoomed))
end
-- Pin size by kind on the world map. Others, and the lit pin, are 1. guide: an optional catch-up step.
local WEIGHT = { pickup = 0.85, goal = 0.85, step = 0.9, guide = 0.85, sell = 0.85, train = 0.85, buy = 0.85,
	weapon = 0.85, aid = 0.85, flight = 0.85, home = 0.85, potion = 0.85, herb = 0.85, sail = 0.85,
	zeppelin = 0.85, bank = 0.85, mail = 0.85, food = 0.85, water = 0.85, arrows = 0.85, bullets = 0.85, quiver = 0.85,
	reagents = 0.85 }
-- The trail and the route's legs between pins.
local LEG = {
	rim = 0.56,  -- a line ends this far from a pin's middle, in pin sizes
	way = 0.5,  -- strength of the live step's path, and of a walker's way that isn't lit
	youRoom = 0.45,  -- the trail starts this far from you, in pin sizes
	youEvery = 0.2,  -- seconds between position checks while the map is open
	bow = 0.16,  -- a bowed leg's bend, as a share of its length
	flowEnd = 0.7,  -- a leg's alpha at its end, relative to its start
	askEnd = 0.8,  -- the same for a leg of a hovered route
	flowFade = 0.25,  -- how much each leg after the first looks more like the last one (LEGS.far, LEGS.later)
	flowRoom = 0.8,  -- a leg needs pins at least this many pin sizes apart
	reveal = 0.16,  -- seconds a hovered route takes to fade in or out
	miniLine = 0.65,  -- scale of lines on the minimap
	miniClear = 0.16,  -- a pin nearer to you than this share of the minimap's range fades
	miniClearLow = 0,  -- its alpha right on you
	miniYou = 10,  -- the minimap's trail is cut this far from you, then joined to your arrow by one piece
	glide = 0.3,  -- seconds the leading pin takes to slide along the rim
	homeEvery = 0.2,  -- seconds ns.LevelAhead keeps an answer
}
-- For Smoothed, in yards. The close values are for parts of a way found floor by floor.
--   wiggle   points are dropped while the line stays this near them (ways follow a grid)
--   round    how much of the way on either side of a corner is rounded
--   steps    pieces in a rounded corner
local TURN = { wiggle = 9, round = 45, closeWiggle = 1.5, closeRound = 8, steps = 8 }

-- Room for pins on wide maps

-- Offsets to try when a pin's place is taken, in multiples of `room`, nearest first.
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

-- Returns the spot nearest (x, y) that is `room` clear of everything in `taken`, or (x, y) if none is. The caller adds
-- it to `taken`.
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

-- Cached actions, { kind, id, title, level }, by kind and quest ID. They're shared between stops, so never write to one.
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

-- StopsOn's working tables, reused. at: a stop by "<kind><id>", or false if it has none on the map.
ACTS.stopsCtx = { at = {}, stops = {} }
-- Adds an action to the stop of an NPC ("n") or object ("o"), at its nearest place on the map. W.Steady stops that place
-- flipping between two about as far away. Returns whether it has a place there.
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

-- Returns every quest giver and turn-in on `map` as stops. The list is reused by the next call.
-- covered: actions to leave out, by "<kind><quest>" (see Covers).
local function StopsOn(map, covered)
	local ctx = ACTS.stopsCtx
	local stops = wipe(ctx.stops)
	ctx.map = map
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
				-- Quests started by an item get one pin, at its nearest source on this map.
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
	return stops
end

-- Objectives on a map
-- Each open objective gets a mark at its best camp (R.Best), or at its nearest place if that camp is on another map.

-- Returns an objective's best camp, or nil if it has none or none of its places is on `map`.
--   pass   answers kept for a map until the next build (MapPass)
--   key    R.Best's key, "pin:<quest>:<objective>"
--   index  the objective, or nil for the whole quest
-- R.Best is slow, so it isn't called when none of the objective's places are on `map`: its camp can't be there.
-- pass.grounds[key] has the maps they're on, or true if the item can be bought, since those places change with your gold.
local function Chosen(pass, key, id, index, map)
	local best = pass.bests[key]
	if best ~= nil then return best or nil end
	-- Where the live guide step already leads for it, cached for one build.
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
		-- Asked later, a few a frame, because R.Best remembers its choice by key and it must stay up to date (OTHERS.Hold).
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
		ns.OTHERS.asked = ns.OTHERS.asked + 1   -- look.Choose limits these per frame
	end
	pass.bests[key] = best
	return best or nil
end
-- GoalsOn's working tables, reused: one quest's marks, and all of them.
ACTS.goalsOwn, ACTS.goalStops = {}, {}
-- Returns where an objective's mark goes on `map`: { map, x, y, yards }, or nil. Without a pass nothing is cached.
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
-- Adds an objective's mark, or shares one of the quest's marks (`own`) nearby. Returns false if it has no place here.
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

-- Returns the objective marks on `map` as stops. The list is reused by the next call.
--   marked: quests the game marks there itself, by ID. covered: as for StopsOn. pass: as for Chosen.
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

local Pick, Over   -- called when a pin is clicked, and when the mouse enters or leaves one (defined at the end)
-- pin: the pin under the mouse. mini: it's on the minimap. log: a quest under the mouse in the quest log or on the card
-- (ns.LightQuest). hushed: the pin was just clicked off, so its ground stays dark until the mouse leaves.
local over = {}
-- The world map's state.
--   map, mini            the clicked pin's stop, on each map that has it
--   headed, miniHeaded   the stop whose ground is lit when nothing is clicked or hovered
--   width, height        the layer's size when it was last laid
--   owed                 something changed while the map was closed, so it must be drawn when it opens
--   late                 the lit ground is still to be laid
--   litOn                the map the lit ground was laid for
--   zoning               the pass whose continent zones are still being gathered (look.Zones)
-- Fields that are off are false, not nil: setting a key again after nil can make the table grow.
local look = { owed = false, late = false, zoning = false, open = false, litOn = false, map = false, mini = false, headed = false,
	miniHeaded = false }

-- Pin scripts, shared by every pin.
function PIN.OnEnter(self)
	local stop = self.stop
	if not stop then return end
	-- Stands only gives a guide pin its straight distance, so the walked one is worked out here.
	if stop.kind == "guide" and not stop.walkYards and stop.north and stop.continent == W.continent and W.Known() then
		stop.yards = W.WalkTo(stop.north, stop.west)
		stop.walkYards = true
	end
	self:SetHovered(true)
	Tips.ShowStop(self, stop, "RIGHT", self.minimap)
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
		Tips.ShowStop(self, self.stop, "RIGHT", self.minimap)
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

-- A pool of pins. Take them in order of importance, since the first is on top. Set pool.used to 0, call Next for each
-- pin, then Done to hide the rest.
local function Pool(parent, size, mini)
	local pool = { used = 0 }
	function pool:Make()
		local n = #self + 1
		local pin = NewPin(parent, size, mini)
		pin:Loosen()   -- off the pixel grid, so it moves smoothly like the lines
		-- Frame level above the layer. The layer's level differs between the game's map and ShyMaps.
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

-- Town services
-- Each kind switched on in T.db.services gets a picture at every such NPC or object on the shown map. A click puts
-- one on your route, or takes it off.

-- what: the label under the name. objects: the kind is objects, not NPCs. file: a texture path is used as it is. Any
-- other value means the kind's picture from Shy.Art.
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
	-- For the finder only, so it isn't in ns.SERVICES.
	bags = { what = "Bags", file = "Interface\\Icons\\INV_Misc_Bag_08" },
}
ns.SERVICES = { "inn", "flight", "repair", "mail", "bank", "auction", "stable", "trainer", "profession", "battle", "spirit",
	"stone", "food", "reagents", "poisons", "ammo", "trade" }
local SERVICE = {
	size = Shy.Maps.MARKER.map.glyph / ns.PAINT.fill,
	near = 120, -- map units: one NPC's spots nearer than this count as one
	-- Only services in view get a pin, plus `margin` times the view's size on every side. A new area is laid when a pan
	-- comes within `edge` views of its edge (LayServices).
	margin = 1,
	edge = 0.5,
}

-- The world map's service pins. [1..n]: all of them. at: the pin by service. spare: unused pins. l, r, t, b: the area
-- laid, in map units, when the layer was width by height.
local servicePins = { at = {}, spare = {}, l = 0, r = 0, t = 0, b = 0, width = false, height = false }
local services = {}          -- on the shown map: { kind, thing, x, y, map }
local pictures               -- texture by kind

local function Picture(kind)
	if not pictures then
		pictures = {}
		for name, service in pairs(SERVICES) do
			local file = service.file
			pictures[name] = file and (file:find("\\", 1, true) and file or Shy.Art.File(name)) or nil
		end
	end
	return pictures[kind]
end
ns.ServicePicture = Picture

-- The switched-on services by map: by[map] = { list = for ServicesOn, shares = for ns.Services }. on, version: the
-- settings and D.shopsVersion they were gathered for.
local gathered = { by = {}, count = 0, KEEP = 16 }

SERVICE.told = {}   -- what ns.ApplyPins last fired SHY_TOWN_SERVICES for
SERVICE.kept = {}   -- used by SERVICE.Gather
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

-- An index of each kind's NPCs and objects by map, so a map doesn't have to go through the whole world's. It's built a
-- bit each frame after login (SetupMini), and again for a kind whose list changes when you meet a new vendor. Class
-- trainers are too few to need it.
--   where.by[kind] = { ids = the D.Town list it's built from, at = the next of those, done,
--     [map] = { id, chunk, from, to, ... } }   the last three let D.ThingOnMap read the row without a search
--   TURN: milliseconds a frame
SERVICE.where = { by = {}, maps = {}, TURN = 1.5 }
-- Returns a kind's index, or nil if it isn't finished or up to date.
function SERVICE.Made(kind)
	local made = SERVICE.where.by[kind]
	return made and made.done and made.ids == D.Town(kind) and made or nil
end
-- Builds more of the index, until TURN milliseconds after `from`. Returns true once it's complete.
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

-- Adds the services on `map` of the kinds in `wanted` to `list`, without your enemies' ones.
--   asShares   adds { kind, name, what, x, y, picture } with x and y as shares of the map, for other addons. Otherwise
--              { kind, thing = { name, title }, x, y } in map units.
-- D.ThingOnMap reads the raw data, so no NPC records are made.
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

-- Returns the switched-on services on a map, for ShyMaps. The entries are the tables of ns.Places, not copies.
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

-- The same for every kind, switched on or not (ns.Places).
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

-- Returns the town service within PIN.same yards of a stop, of any kind, or nil: an ns.Places entry, with its map and
-- world position added. The answer is cached on the stop until D.shopsVersion changes.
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

-- Whether `place`, from SERVICE.At, is this service. x, y: map units.
function SERVICE.Is(place, kind, map, x, y)
	return place.kind == kind and place.map == map and math.abs(place.x * UNITS - x) < 1 and math.abs(place.y * UNITS - y) < 1
end

-- Returns what a numbered stop's badge shows (mark:SetBadge), on the card and both maps: sign, tone, subject and the
-- town service it's at. The badge has either a sign (what the stop is for) or a subject (the service's picture). The
-- picture is used if the stop has no sign, or one that says no more than the picture does.
local BADGE = {
	bare = { way = true, found = true },   -- signs that say nothing about the place
	-- Services that mean the same as a sign.
	same = { flight = { flight = true }, fly = { flight = true }, home = { inn = true }, train = { trainer = true },
		skill = { profession = true }, pet = { stable = true }, bank = { bank = true }, mail = { mail = true },
		buy = { food = true, reagents = true, poisons = true, ammo = true, trade = true }, sell = { repair = true },
		food = { food = true }, arrows = { ammo = true }, reagents = { reagents = true } },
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

-- Returns the service's stop, if you've put it on your route.
local function ServiceStop(service)
	return ns.Plan and ns.Plan.Has(service.map, service.x, service.y)
end

local function ServiceTip(pin)
	local service = pin.service
	if not service then return end
	UI.Tip(pin, service.thing.name, service.thing.title or SERVICES[service.kind].what,
		{ side = "RIGHT", note = W.Yards(W.Distance(service.map, service.x, service.y)) })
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
-- What's on the shown map. Gathered when the map or the route changes (DrawMap), laid again for a new size or zoom
-- (LayMap).
local shownMap
local steps = {}             -- the route ahead (Ahead)
local wayPlaces, wayWalk = {}, {}   -- the numbered places, with x and y on this map, and the walk between them (TheWay)
local others = {}            -- everything else: { stop, x, y, kind, count }
local theirs = {}            -- positions of the game's quest markers: { x, y }
local theirMarks = {}        -- quests the game marks here, by ID
local picked                 -- key of the clicked pin
local found                  -- a search result (ns.ShowOnMap), or a quest kept from the quest log (ns.KeepQuest)

-- Returns a world position as shares of a map, or nil if it's on another continent or out of sight.
-- loose: give positions past the map's edges too, for lines that leave the map.
local function WorldOnMap(map, continent, north, west, loose)
	if not continent or not map then return nil end
	local frame = Shy.MapFrame(map)
	if frame and frame[1] ~= continent then return nil end
	local x, y = Shy.Maps.ToMap(map, continent, north, west)
	if not x then return nil end
	if loose then return x, y end
	-- ShyMaps can show some way past the map's edges (Maps.Beyond).
	local maps = Shy.Maps
	local past = maps and maps.Beyond and maps.Beyond() or 0
	if x > 0.02 - past and x < 0.98 + past and y > 0.02 - past and y < 0.98 + past then return x, y end
end
ns.WorldOnMap = WorldOnMap

local function OnMap(map, zone)
	return WorldOnMap(map, W.ToWorld(zone.map, zone.hub.x, zone.hub.y))
end

-- Returns a map's Enum.UIMapType and its parent map.
local function MapKind(map)
	local info = Shy.MapInfo(map)
	if not info then return nil end
	return info.mapType, info.parentMapID
end

-- Whether a map is a continent or larger.
local function Wide(map)
	local info = Shy.MapInfo(map)
	local kind = info and info.mapType
	return kind == Enum.UIMapType.Continent or kind == Enum.UIMapType.World or kind == Enum.UIMapType.Cosmic
end

-- Returns the next pair of lines from a pool. make(0) creates the lower one, make(1) the upper.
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

-- Hides what a pool no longer uses. pool.shown: how many were in use last time, so only those are looked at.
local function HideRest(pool)
	for i = pool.used + 1, pool.shown or #pool do
		for _, region in ipairs(pool[i]) do region:Hide() end
	end
	pool.shown = pool.used
end

-- Dashed lines: a light one over a dark shadow, with the dash texture repeated along the line.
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
function DASHES.Make(sub)
	return layer:CreateLine(nil, "ARTWORK", nil, sub)
end
-- Points are in canvas units. canvas: screen pixels per canvas unit. strength: 0 to 1, for alpha and thickness.
-- color: the light on the map (Maps.LIGHT) if nil.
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

-- The same, with a line from `pool` (`lines` if nil).
local function Stroke(ax, ay, bx, by, canvas, strength, pool, color)
	local shadow, light = Pair(pool or lines, DASHES.Make)
	Draw(shadow, light, ax, ay, bx, by, canvas, strength, color)
end

-- Route lines
-- Both maps draw the trail from you to the lead. The world map also draws the next few legs of the route, thinner and
-- fainter the later they are. Hovering or clicking a pin, or hovering its card row, lights every leg up to that place.
--
-- A "pen" is a set of lines from Shy.Maps: draw on one between Begin and Finish. pen.unit is one line pixel in the
-- pen's units.
local Maps = Shy.Maps or {}
local Pen, Begin, Finish, Segment = Maps.Pen, Maps.Begin, Maps.Finish, Maps.Segment

-- The legs. Settings:
--   near, far      a leg's alpha at its start, for the first leg and the last
--   wide, later    a leg's thickness, and how much thinner the last one is
--   lit, fine      a lit leg's extra thickness, and its thickness at the end without that
--   glow           a lit leg's halo, times a plain line's
--   reach          screen pixels: a line is under the mouse this near its edge
--   stub           screen pixels: points this near either end of a leg are skipped
--   bend           screen pixels: points are dropped while the line stays this near them
--   round, arc     screen pixels of a corner to round off on each side, and the most radians one piece of it turns
--   close          yards: places nearer than this are joined by a bow
--   ride           yards in a straight line: a longer leg may use a flight or a boat, a shorter one is always walked
--   floorsAt       yards per screen unit: when zoomed in at least this far, legs start floor by floor (LEGS.floors)
--   afar           a zone's ground is lit on a continent map if the zone is at least this share of the window (Near)
--   ahead          how many legs are drawn (LEGS.Steps)
--   budget         milliseconds a frame for laying legs. The rest wait for the next frames.
--   again          seconds before a leg that was too long to work out is asked for again
--   settle, pause  seconds a zoom must rest before the map is laid again: `pause` if lines are more than `loose` times
--                  too thick or thin on screen, else `settle`
--   ways, walks    cached journeys and walks, `most` of each (LEGS.Record)
ns.LEGS = { reach = 6, near = 0.92, far = 0.62, wide = 3.6, fine = 2.4, later = 1.2, lit = 1.2, glow = 1.8, bend = 0.8, close = 30,
	round = 8, arc = 0.2, loose = 2, settle = 0.5, pause = 0.15, budget = 4, ahead = 3, stub = 2, again = 30,
	ride = 1000,
	floorsAt = 2.5,
	afar = 0.45,
	ways = { n = 0 }, walks = { n = 0 }, most = 80,
	x = {}, y = {}, depth = {}, keep = {}, stack = {}, line = { x = {}, y = {}, depth = {} },
	fromPlace = {},
	pens = {}, heard = {}, asks = {} }

-- A leg's color shows what the stop it leads to is for.
function ns.LEGS.Color(stop)
	return stop and ns.StopColor(stop) or ns.ToneColor(nil)
end

-- Draws a bow from a to b, for a leg whose way isn't known. It bends to the right of its direction, so a leg there and
-- one back don't share a line. It tapers from `wide` to `fine`.
--   strength   alpha at the start
--   upto       the share of it to draw
--   fade       alpha at the end, relative to the start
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

-- Turns a way (its format is in ShyWay's Ground.lua) into a smooth line, by dropping points it doesn't need
-- (Douglas-Peucker) and rounding the corners. Fills `path`, reusing its tables, and returns it:
--   n, north, west   the points
--   depth            each one's level: -1 under the ground, 0 on it, 1 above
--   fall, water      0 to 1: how much of the stretch ending there is a drop, or in water
--   first[i]         where the way's point i begins in the path
-- toNorth, toWest: the end point, used in place of the way's last one unless the way is cut short.
-- bare: skip first, fall and water, which legs don't need.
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
	-- Jumps down (Way.Jumps) are drawn like drops.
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
	-- Always keep both ends of a stretch where the level or the water changes, or that is a drop.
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
	-- Each kept corner becomes a curve of `steps` pieces.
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

-- Returns the first of a path's points still ahead of you, when you're walking toward the way's point `at` (W.Way).
-- A rounded corner starts before that point, so points you've passed are skipped, but only up to the corner's middle.
-- Past it, a way that doubles back would look like it's behind you.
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

-- The points of the trail being laid, in its pen's units. Both maps use these. depth, fall, water: as in Smoothed.
local xs, ys = { depth = {}, fall = {}, water = {} }, {}

-- Cuts `head` off the start of the first `count` points and `tail` off the end. Returns how many are left.
local function Trim(count, head, tail)
	return Maps.Trim(xs, ys, count, head, tail)
end

local function Ribbon(pen, count, color)
	Maps.Ribbon(pen, xs, ys, count, color)
end

-- The way each leg follows
-- A long leg asks Shy.Way.Journey, which may use flights or boats: its record in LEGS.ways is { rides = the pieces,
-- ready = all of its walks are known }, or { walked = true } if it's walked after all. Walks, whole legs or pieces of a
-- journey, are in LEGS.walks: { kept = { path, map, x, y, coarse }, or false if there's no way; retry = when to ask again }.
-- coarse: it was found without looking floor by floor.
--
-- States of a leg:
--   "ground"    a walk is known
--   "ride"      a journey is known
--   "none"      there's no known way, so it's drawn as a bow
--   "far"       too long to work out now. A bow, asked again after LEGS.again seconds.
--   "working"   being worked out
--   "held"      waiting for another leg that's being worked out
-- Legs are worked out one at a time, and nothing is drawn of one until all of it is known, so lines don't keep changing.

-- The legs last laid, for the map's status (Ways.lua): [1..n] = { stop, number, state }. LEGS.leg is the one being laid.
ns.LEGS.status = { n = 0 }
ns.LEGS.none = {}            -- an empty list, used wherever one is needed

-- Returns a leg's walk (a record's `kept`), its journey's pieces (LEGS.Pieces) and its state. At most one of the first
-- two is set. a, b: places with continent, north and west.
-- It sets LEGS.ways.waiting if anything is still being worked out, and LEGS.hold to the record that's being worked on
-- while the legs are laid. LEGS.riding is true while the walks of a journey are asked for.
function ns.LEGS.Path(a, b)
	local LEGS, terrain = ns.LEGS, Shy.Way
	if not (a.north and b.north and a.continent and a.continent == b.continent) then return nil end
	local straight = W.Between(a.north, a.west, b.north, b.west)
	if straight < LEGS.close then return nil end
	-- own: the leg whose state is set here. A walk that's part of a journey doesn't set its leg's state.
	local leg, piece = LEGS.leg, LEGS.riding
	local own = not piece and leg or nil
	if piece or straight < LEGS.ride or not (terrain.Journey and terrain.Place) then return LEGS.Walk(a, b, own, leg) end
	local rec = LEGS.Record(LEGS.ways, a, b)
	if rec.walked then
		-- When a "far" walk is due again, ask for the journey again too: it may ride now.
		local retry = LEGS.Record(LEGS.walks, a, b).retry
		if not retry or GetTime() < retry then return LEGS.Walk(a, b, own, leg) end
		rec.walked = nil
	end
	if not rec.rides then
		if LEGS.hold and LEGS.hold ~= rec then
			if own then own.state = "held" end
			return nil, nil, "held"
		end
		-- If LEGS.hold is this record, it was already asked for while laying these legs.
		local going
		if LEGS.hold ~= rec then
			LEGS.asks.done = LEGS.Heard(rec)
			LEGS.fromPlace.up = a.up
			local journey
			journey, going = terrain.Journey(terrain.Place(a.continent, a.north, a.west, LEGS.fromPlace),
				terrain.Place(b.continent, b.north, b.west), LEGS.asks)
			if going ~= "working" then
				LEGS.heard[rec] = nil
				-- A long walk by way of stops (`via`) is split too, since short walks are found quickly.
				for i = 1, journey and journey.n or 0 do
					if journey[i].by ~= "walk" or journey[i].via or journey.n > 1 then
						rec.rides = LEGS.Pieces(journey)
						break
					end
				end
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

-- Returns the record for a to b in `store` (LEGS.ways or LEGS.walks), creating it if needed. A full store is emptied.
function ns.LEGS.Record(store, a, b)
	local floor = math.floor
	-- The keys are both ends in whole yards, as numbers rather than strings so a lookup makes no garbage. They're exact
	-- for yards from -32768 to 32767 and continents under 2^20.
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

-- The same as Path, for a walk. own: the leg to set the state of, nil for a walk in a journey. leg: the leg being laid,
-- which is set to "working" either way.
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
	-- Zoomed in further since: ask again floor by floor, and draw the coarse way (`stands`) until that's known.
	local stands
	if kept and kept.coarse and LEGS.floors then stands, kept = kept, nil end
	local waits
	if kept == nil and LEGS.hold and LEGS.hold ~= rec then
		if not stands then
			if own then own.state = "held" end
			return nil, nil, "held"
		end
		kept = stands
	elseif kept == nil then
		if LEGS.hold == rec then
			waits = true
		else
			-- Asked with `lead`, so ShyWay does it first. "nodes" is about a tenth of the work.
			local fine = LEGS.floors == true
			local way, state = terrain.AskWay(a.continent, a.north, a.west, b.north, b.west, nil, nil, fine or "nodes", nil, LEGS.Heard(rec))
			if state == "working" then
				waits = true
			else
				LEGS.heard[rec] = nil
				if not way and state == "far" then
					rec.retry = GetTime() + LEGS.again
					-- Not "working", or the map would show it's busy until this is found.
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

-- Applies the setting for steps drawn ahead. The trail leads to the first step, so there's one leg fewer.
function ns.LEGS.Steps()
	ns.LEGS.ahead = math.max(1, (T.db.mapSteps or 3) - 1)
end

-- Returns a record's `done` callback for Shy.Way: it has the legs laid again in the map's next frame. Each record needs
-- a separate function, made once, because Shy.Way lets a function wait for one answer only. LEGS.heard: the ones waiting.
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

-- Pieces turns a journey into what a leg is drawn from: { n, seconds, [i] = { by, a, b, seconds, flight, sign } }.
--   by       "walk", or the kind of ride
--   flight   for a flight, a stand-in for the route pin VOYAGE.Flown wants
--   sign     for other rides, gives the color
-- A walk by way of stops becomes one piece for each stretch.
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

-- Has the map drawn again after LEGS.again seconds, for legs that were "far".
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

-- Marks which of the first `count` points in LEGS.x and LEGS.y are needed for a line to stay within `tolerance` of them
-- all (Douglas-Peucker), in LEGS.keep. The ends and every change of level are always kept. Overwrites LEGS.stack.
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
			-- Squared distance from the line first to last, or from first if both are the same spot.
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

-- Draws a leg from place a to place b. (ax, ay) and (bx, by) are their pins, in canvas units. strength, wide, fine and
-- fade are as for Flow. glow: its halo, times a plain line's.
function ns.LEGS.Draw(pen, a, b, ax, ay, bx, by, strength, wide, fine, fade, color, glow)
	local LEGS = ns.LEGS
	local kept, rides, state = LEGS.Path(a, b)
	if rides then return LEGS.Ride(pen, rides, ax, ay, bx, by, strength, wide, fine, fade, color, glow) end
	if not kept then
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
	-- List the kept points in `order` (LEGS.stack is free again), then round the corners into LEGS.line. Points within
	-- `stub` of an end are skipped: a piece that short can't be joined properly, and the one beside it comes to a point.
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

-- Draws a leg that's a journey: walks along the ground, flights along their path, other rides as an arc. `pieces` is
-- from LEGS.Pieces. The rest is as for Draw.
function ns.LEGS.Ride(pen, pieces, ax, ay, bx, by, strength, wide, fine, fade, color, glow)
	local LEGS, look = ns.LEGS, ns.VOYAGE
	local width, height = layer:GetWidth(), layer:GetHeight()
	local least = pen.unit * pen.unit
	-- Two boats by way of another continent are drawn as one arc, from where the first leaves this map to where the last
	-- comes back.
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

-- Returns the way from you to a stop, for the trail on both maps: way, at, short, as from Shy.Way.Trail (W.Way).
--   at      the way's point you're walking toward, or "working" while the first way is worked out
--   short   if the way can't reach the stop, the place it ends at instead
-- It's asked for once a frame for each place, and the last TRAIL.n places are cached.
--   age     how many seconds old the answer may be. nil or 0: from this frame. If you haven't moved, and nothing about
--           the way changed for STILL_AFTER seconds, an answer STILL seconds old will do. It can't be kept for longer,
--           because ShyWay doesn't say when it finds a better way.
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
	local from, heap = debugprofilestop(), collectgarbage("count")
	local way, point, short = W.Way(continent, north, west, level, up)
	if not still or way ~= kept.way or (point == "working") ~= (kept.point == "working") then kept.stirred = now end
	kept.at, kept.fromNorth, kept.fromWest = now, hereNorth, hereWest
	kept.way, kept.point, kept.short = way, point, short
	TRAIL.clock = TRAIL.clock or Shy.Clock("trail: asked of the ground")
	TRAIL.clock:Lap(debugprofilestop() - from, collectgarbage("count") - heap)
	return way, point, short
end
-- Has every trail asked for again. news: the ground changed, so also ask at the normal rate for STILL_AFTER seconds.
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

-- A line on the card when the trail ends short of the stop, or crosses dangerous ground.
ns.cardNotes = ns.cardNotes or {}
table.insert(ns.cardNotes, function(stop)
	if not stop.north or not stop.continent or not W.Known() or stop.continent ~= W.continent then return nil end
	local fromNorth, fromWest = W.Here()
	local way, _, short = Shy.Way.Trailed(stop.continent, stop.north, stop.west, fromNorth, fromWest)
	-- short.stop: a long walk, led one stop at a time.
	if short and short.stop then return "The line leads by " .. (short.via or "a stop on the way") .. " first." end
	if short then
		-- Once you're at the end of the line, the arrow already says to climb.
		local cue = ns.Glide and ns.Glide.Cue(stop.continent, stop.north, stop.west, W.Prefer(stop))
		if cue and cue.kind == "climb" then return nil end
		return "Find the way up from where the line ends. Look for a ladder, a cart or rocks to climb."
	end
	if type(way) == "table" and way.deadly then return "This way crosses ground far above your level." end
end)

-- Where the leg after this route pin starts. After a flight or a boat that's where you land (stop.land), not the pin.
function ns.LEGS.Setout(from)
	return from.stop and from.stop.land or from
end

-- The world map's pens: the trail, and the way to something under the mouse. LEGS.pens has one pen per leg.
local youPen, askPen

-- The trail on the world map. A timer checks it while the map is open (SetupMap). It's laid again when you reach the
-- next stretch of the way, or when the map changes. In between only its start moves, with Shy.Maps.Start.
--   you.to      where it ends, in canvas units, nil if there's nowhere to lead:
--                 stop  the stop it leads to, and pin: that stop's pin
--                 unit  the pen's unit
--                 rim   how far short of the pin it ends
--                 from  how far from you it starts
--                 off   the stop isn't on the shown map, so the trail ends where the way leaves the map
--   you.path    the way, smoothed. rx, ry: each point as fractions of the shown map, also past its edges. fx, fy: the
--               same, but fx is false for a point that isn't on the map.
--   you.road    what it was last laid from, for you.Kept
--   you.record  where you were when it was last laid, for you.Still. you.laid is the same table, or nil if no trail
--               is drawn.
--   you.aloft, you.home   no trail was drawn because you were carried, or already in the stop's area
local you = { path = { north = {}, west = {}, fx = {}, fy = {}, rx = {}, ry = {} } }
-- True if the trail was last laid from these same values, so it needn't be laid again. If not, stores them. They're
-- 21 arguments rather than a table so that nothing is allocated.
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
function you.Within(x, y, lo, hi)
	return x >= lo and x <= hi and y >= lo and y <= hi
end

local turns = setmetatable({}, { __mode = "k" })   -- [way] = the last point where its level changes, 0 if none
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
local ahead = setmetatable({}, { __mode = "k" })   -- [stop] = { at = when it was read, on = the answer }
local again = false
-- Lays both maps again in the next frame.
local function Again()
	if again then return end
	again = true
	C_Timer.After(0, function()
		again = false
		if ns.ApplyPins then ns.ApplyPins(true) end
	end)
end
-- True if the way to a stop still changes level ahead of you, into a cave or to another floor. You can be in the stop's
-- area but on the hill above its cave, and then you still need the trail. The answer is cached for LEG.homeEvery
-- seconds, because the minimap asks every frame.
function ns.LevelAhead(stop)
	if not (stop and stop.north and stop.continent == W.continent and W.Known()) then return false end
	local kept, now = ahead[stop], GetTime()
	if kept and now - kept.at < LEG.homeEvery then return kept.on end
	local way, at = ns.TrailWay(stop, LEG.homeEvery)
	-- You're on the stretch from point at - 1 to point at.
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

-- True if a stop is known to be underground. Its pin then gets a down mark.
function ns.Underground(stop)
	if not (stop and stop.north) then return false end
	local level, maybe = W.Level(stop)
	return level == "under" and not maybe
end
-- The same for the minimap, but false while you're underground yourself, or every pin near you would have the mark.
function ns.Beneath(stop)
	if not ns.Underground(stop) then return false end
	local floor, how = Shy.Way.Floor()
	return not (floor == Shy.Way.UNDER and how ~= "guess")
end

-- True if you've arrived: you're in the area where `stop` is done and on its level. No trail is drawn then.
function ns.Home(stop)
	local ground = ns.Ground
	if ns.Carried() or not (ground and ground.Standing()) then return false end
	-- `among` marks the stops whose area you're in. An area of another quest doesn't count.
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
-- False also while we only guess which floor you're on, so the trail stays until we know.
function ns.OnItsLevel(stop)
	if select(2, Shy.Way.Floor()) == "guess" then return false end
	return not ns.LevelAhead(stop)
end
Shy:On("SHY_TERRAIN", function(why)
	ns.TRAIL.Forget(true)
	look.owed = true
	if why == "floor" or why == "way" then Again() end
end)

function you.Home()
	return ns.Home(you.to and you.to.stop)
end

-- Fades the pin of your corpse as your arrow gets close, so the two don't overlap. x, y: where you are, as fractions of
-- the shown map, or nil. YOU: half the arrow's size, in screen units.
you.YOU = 11
function you.Clears(x, y, width, height)
	local to = you.to
	local pin = to and to.pin
	if not (pin and to.stop and to.stop.tone == "body") then return end
	local alpha = 1
	if x then
		-- Dividing by to.unit turns canvas units into the units the pens use. to.from is the pin's size times youRoom.
		local size = to.from / LEG.youRoom / to.unit
		local far = math.sqrt((x * width - to.x) ^ 2 + (y * height - to.y) ^ 2) / to.unit
		alpha = Maps.Clear(far, you.YOU + size * ns.BODY_SIDE * Maps.BODY.half)
	end
	if math.abs(pin:GetAlpha() - alpha) > 0.004 then pin:SetAlpha(alpha) end
end

local function LayYou()
	you.aloft = ns.Trailless()
	you.home = you.Home()
	you.laid = nil
	-- Tells the maps where the trail leads, so a map that follows you can look ahead along it.
	local led = not you.aloft and not you.home and you.to and you.to.stop
	if led and led.north then Maps.Lead(you, led.continent, led.north, led.west) else Maps.Lead(you) end
	-- Set for a place another player suggested (their class color). nil: the theme's trail color.
	you.color = you.to and you.to.stop and you.to.stop.color or nil
	local to = you.to
	-- Past the edges too, since the shown map can be the zone next to yours.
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
		-- Clear the pen, or a trail laid on another map would still show.
		if you.road then wipe(you.road) end
		Begin(youPen, 1)
		Finish(youPen)
		return
	end
	local width, height = layer:GetWidth(), layer:GetHeight()
	local stop = to.stop
	local way, at, short
	if stop and stop.north and W.Known() then way, at, short = ns.TrailWay(stop) end
	-- shut: there's no way out on foot from where you are, so don't draw a straight line through the walls.
	local shut = stop ~= nil and stop.noWay ~= nil and stop.noWay.shut == true
	-- With `short` the trail ends where the way does, and nothing is drawn from there to the pin.
	local path = you.path
	if way and (path.way ~= way or path.shown ~= shownMap) then
		Smoothed(path, way, (short or stop).north, (short or stop).west)
		path.shown = shownMap
		Maps.LineToMap(shownMap, stop.continent, path.north, path.west, path.n, path.rx, path.ry)
		for i = 1, path.n do
			local fx, fy = path.rx[i], path.ry[i]
			path.fx[i], path.fy[i] = (fx and fx > 0.02 and fx < 0.98 and fy > 0.02 and fy < 0.98) and fx or false, fy
		end
	end
	local onward = way and at ~= "working" and Onward(path, at, W.Here()) or nil
	-- lo, hi: how much of the map can be seen, as fractions. ShyMaps shows land past the map's edges (Maps.Beyond).
	local lo = to.off and Maps.DEPTH.edge - Maps.Beyond() or 0
	local hi = 1 - lo
	-- behind: the trail starts on the stretch you're walking, so it stays as laid until the next stretch. Otherwise it
	-- starts at you and is laid again whenever you move: when there's no way, or the ends of that stretch can't be seen.
	local behind, segStart, segEnd = false, nil, nil
	if onward then
		local a, b = onward > 1 and (onward - 1) or 1, onward > 1 and onward or 2
		if b <= path.n and path.rx[a] and path.rx[b] then
			behind = not to.off or (you.Within(path.rx[a], path.ry[a], lo, hi) and you.Within(path.rx[b], path.ry[b], lo, hi))
			if behind then segStart, segEnd = a, b end
		end
	end
	local record = you.record or {}
	you.record, you.laid = record, record
	record.x, record.y, record.to, record.way, record.at = x, y, to, way, at
	local tr, tg, tb = Maps.TrailColor()
	if not you.Kept(way or false, onward or false, shownMap, width, height, to.unit, to.rim or false, to.x or false, to.y or false,
		to.off or false, you.color or false, short or false, at == "working", stop and stop.north or false, stop and stop.west or false,
		lo, not behind and x, not behind and y, tr, tg, tb, shut) then
		Begin(youPen, to.unit)
		-- Lets LEGS.Hit find the trail under the mouse.
		Maps.Tag(youPen, "you")
		local depth, fall, water = xs.depth, xs.fall, xs.water
		local count, tail = 1, 0
		if behind then
			-- Start at the point of the stretch nearest you. What's behind you would only be hidden again.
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
			-- Follow the way until it leaves what can be seen, and cut the stretch that crosses the edge. With no way,
			-- draw a straight line toward the stop. If you can't be seen yourself, draw nothing.
			local lx, ly = x, y
			if behind then lx, ly = path.rx[segStart], path.ry[segStart] end
			local first, final = 1, 0
			local within = you.Within(x, y, lo, hi)
			if within and onward then
				first, final = behind and segEnd or onward, path.n
			elseif within and at ~= "working" and not short and not shut and stop and stop.north then
				local sx, sy = WorldOnMap(shownMap, stop.continent, stop.north, stop.west, true)
				if sx then
					-- Put the stop in the unused slot 0, so the loop below draws to it.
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
				-- Leave out the last point unless the way is short. The trail ends at the pin, which may have been moved aside
				-- for another pin.
				for i = behind and segEnd or onward, short and path.n or path.n - 1 do
					if path.rx[i] then
						count = count + 1
						xs[count], ys[count], depth[count] = path.rx[i] * width, path.ry[i] * height, path.depth[i]
						fall[count], water[count] = path.fall[i], path.water[i]
					end
				end
			end
			-- Nothing is drawn while the first way is worked out, or the line would go straight through walls.
			if at ~= "working" and not short then
				count = count + 1
				xs[count], ys[count], depth[count] = to.x, to.y, way and path.depth[path.n] or 0
				fall[count], water[count] = way and path.fall[path.n] or 0, way and path.water[path.n] or 0
				tail = to.rim
			end
		end
		-- You're on the same level as the start of the way.
		if not behind then depth[1] = depth[2] or 0 end
		-- The start isn't trimmed here. Shy.Maps.Start keeps it clear of you.
		if count > 1 then count = Trim(count, 0, tail) end
		if count > 1 then Ribbon(youPen, count, you.color) end
		Finish(youPen)
	end
	Maps.Start(youPen, x * width, y * height, to.from)
end

-- The stop you pointed the arrow at from the card, or nil if you didn't or it's the first stop anyway. The trail then
-- leads there on both maps.
function you.Pointed()
	local target = ns.Arrow and ns.Arrow.Target()
	local stop = target and not target.lead and target.about
	if not (stop and stop.north and stop.kind ~= "zone") or stop == R.stops[1] then return nil end
	return stop
end

-- True if the trail needn't be laid again: you haven't moved, and the stop and the way are the same. The map's timer
-- asks this five times a second.
function you.Still()
	if you.aloft and ns.Trailless() then return true end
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

-- Where a stop or a guide's place is on a map, as fractions. nil if it isn't on it. loose: as for WorldOnMap.
local function Spot(map, at, loose)
	if at.map == map and at.x then return at.x / UNITS, at.y / UNITS end
	return WorldOnMap(map, at.continent, at.north, at.west, loose)
end

local function PlaceOnMap(at, loose)
	return Spot(shownMap, at, loose)
end

-- Turns a line's points { x, y, x, y, ... }, in map units of map `from`, into fractions of the shown map, also past its
-- edges. false for a point that has no place on it. Cached for each line until the map changes. Not the same as
-- ns.Carried, which says whether you're on a flight.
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

-- Rides on the world map. A boat or a zeppelin is one solid arc from where it leaves to where it lands. A flight follows
-- the path the game flies.
--   bow          how high the arc rises, as a fraction of its length
--   wide, fine   how thick it is at its start and end
--   alpha, fade  its opacity at the start, and what that's multiplied by at the end
--   least        the shortest arc drawn, in pin sizes
--   past         how far past the map's edges a flight is drawn, as a fraction of the map
--   kept         how many flights to cache
--   flown        the cached flights, by stop.leg. n: how many.
ns.VOYAGE = { bow = 0.24, wide = 4.6, fine = 3.4, alpha = 0.95, fade = 0.8, least = 0.6, past = 0.25, kept = 40,
	flown = { n = 0 } }

-- Returns the path of the flight that starts at a route pin: { n, x, y }, as fractions of the shown map, also past its
-- edges. nil if the pin starts no flight or the path isn't known. Cached until the map is opened again, since a flight
-- point you learn can change the path.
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

-- Line draws a flight's path (from Flown). Stretch draws one part of it that's on or near the map, from the first
-- `count` points in LEGS.x and LEGS.y.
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

-- For the leg between two route pins, returns:
--   where a ride from the first one lands, { x, y } in canvas units, nil if that isn't on the shown map. It's the same
--     table every time.
--   whether a ride starts there at all
--   whether the two are on different continents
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

-- Draws the leg between two route pins, with its ride if there is one. a, b: where the pins are, { x, y } in canvas
-- units, nil if off the map. flow(ax, ay, bx, by): draws the walk.
function ns.VOYAGE.Leg(pen, from, to, a, b, strength, flow)
	local land, lands, crosses = ns.VOYAGE.Ends(from, to)
	local color = from.stop and from.stop.mark and ns.SignColor(from.stop.mark)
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
		-- The ride lands off this map, so the walk after it isn't drawn.
		if crosses and b then ns.VOYAGE.Arc(pen, a[1], a[2], b[1], b[2], strength, color) end
		return
	end
	if b then flow(a[1], a[2], b[1], b[2]) end
end

-- Draws the live guide step's lines, faint: the waypoints left (view.path) and the lines the guide adds (view.trails).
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

-- Walkers
-- An NPC that walks around is seldom at its pin, so its path is drawn too: dashed on the world map, thin on the
-- minimap, brighter for a lit pin. Its color says whether you talk to it or kill it.

-- Adds the walkers of a stop to `into`:
--   into[1..n]     the NPCs. For an escort quest it's a stand-in with the escort's path (ns.Escort.Walker).
--   into[npc]      true if a lit pin has it
--   into.kill, into.escort   [npc] = true for those to kill, and for escorts
-- The helpers use `to` and `shine` instead of closures, so a call allocates nothing.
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
-- Empties a list of walkers but keeps its tables, to use it again.
function ns.WalkersClear(into)
	local kill, escort = into.kill, into.escort
	wipe(into)
	if kill then into.kill = wipe(kill) end
	if escort then into.escort = wipe(escort) end
end
end

-- Returns the walkers an objective is about: { { npc, kill }, ... }. For an item they're the ones that drop it, or give
-- it to you (kill is false). Cached until D.dropsVersion changes, because an item may have hundreds of droppers.
do
local walkersOf = { c = {}, i = {}, none = {}, drops = false }
function ns.WalkersOf(token)
	local kind = (token.kind == "s" or token.kind == "i") and "i" or token.kind == "c" and "c" or nil
	if not kind or not token.id then return walkersOf.none end
	if walkersOf.drops ~= D.dropsVersion then
		wipe(walkersOf.i)
		walkersOf.drops = D.dropsVersion
	end
	local known = walkersOf[kind][token.id]
	if known then return known end
	known = {}
	if kind == "c" then
		local npc = D.Npc(token.id)
		if npc and npc.walk then known[1] = { npc = npc, kill = true } end
	else
		local item = D.Item(token.id)
		for _, source in ipairs(item and item.sources or {}) do
			local npc = source.kind == "n" and not D.Dropless(source.id, token.id) and D.Npc(source.id)
			if npc and npc.walk then known[#known + 1] = { npc = npc, kill = source.chance ~= nil or not (npc.gives or npc.takes) } end
		end
	end
	walkersOf[kind][token.id] = known
	return known
end
end

-- The same colors as the lit areas have.
local function WalkColor(walkers, npc)
	local kinds = ns.Ground and ns.Ground.KIND
	if not kinds then return nil end
	if walkers.escort and walkers.escort[npc] and kinds.escort then return kinds.escort.color end
	return (walkers.kill and walkers.kill[npc] and kinds.kill or kinds.talk).color
end

-- Draws the walkers' paths on the world map, unless nothing changed. sig: what they were last drawn from. Five values
-- for each walker: the npc, whether it's lit, and its color.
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

-- Lit areas

local Ground = ns.Ground

-- For a continent's map: true if it's zoomed in about as far as the stop's zone map, so there's room to light its
-- area. That's when the zone is at least LEGS.afar of the window's width. width: the layer's.
function ns.LEGS.Near(stop, width)
	local canvas = Maps.Canvas()
	local room, whole = canvas:GetCanvasContainer():GetWidth(), Shy.MapFrame(shownMap)
	local on = width * canvas:GetCanvasScale()
	if not (whole and room > 0 and on > 0) then return false end
	-- The stop's map may be a cave or a floor inside the zone, so go up to the zone.
	local map = stop.map or (stop.places and stop.places[1] and stop.places[1].map)
	for _ = 1, 3 do
		local kind, parent = MapKind(map or 0)
		if not kind or kind <= Enum.UIMapType.Zone then break end
		map = parent
	end
	local zone = map and map > 0 and Shy.MapFrame(map)
	if not zone then return false end
	-- [5] is a map's width in yards.
	return math.abs(zone[5]) >= math.abs(whole[5]) * room / on * ns.LEGS.afar
end

-- Lights a stop's area on the shown map, or none if stop is nil. Returns how many of its spawns are on this map, and the
-- names of what's there. The other arguments are for Ground.Map. On a continent's map an area is too small to read, so
-- it's only lit when zoomed in far enough.
local function Shade(stop, live, width, height, kept, shade)
	if not Ground then return 0, {} end
	if stop and shownMap and Wide(shownMap) and not ns.LEGS.Near(stop, width) then stop = nil end
	return Ground.Map(stop, live, shownMap, width, height, Maps.Canvas():GetCanvasScale(), kept, shade)
end

-- Returns the stop to light when you haven't picked one. lit: the lit pin's stop, or nil. It's only used if it's a place
-- of the guide's, because a merged pin can hold two quests while only one leads. Otherwise it's the route's first stop.
-- Ground.Working skips stops that have nothing to look for.
local function Headed(lit)
	local lead = R.stops[1]
	-- Nothing is lit while an urgent stop leads, such as the way back to your corpse.
	if lead and lead.urgent then return nil end
	local stop = lit
	if not (lit and lit.view) then
		if lead and lead.kind ~= "zone" and lead.kind ~= "fly" and lead.kind ~= "errand" then stop = lead end
	end
	if Ground then return Ground.Working(stop) end
	return stop
end

-- Clears what you clicked to keep lit: a pin, a search result or a quest in the map's log.
function ns.LetGo()
	picked, found = nil, nil
	if ns.CardHover and ns.CardHover.LetGoPin then ns.CardHover.LetGoPin() end
	ns.ApplyPins()
end

-- The note at the top of the map that names what's lit. Clicking it calls ns.LetGo. No text hides it.
local function Note(text)
	if not text then
		if note then note:Hide() end
		return
	end
	if not note then
		note = CreateFrame("Frame", nil, Maps.Canvas():GetCanvasContainer())
		note:SetFrameStrata("HIGH")
		note:SetHeight(24)
		Maps.Over(note, "TOP", 0, -10)
		Maps.Top(note)
		-- Ways.lua puts its status below this.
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
		-- `places` is set for a search result.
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
-- A "place" is a numbered spot of the route. Both maps use the same places, so the numbers match.

-- True if everything left in a guide step is a pickup or turn-in that stops before it already do. look.taken: those
-- stops' actions, as [kind .. quest id] = true, such as "turnin12".
look.taken, look.KIND = {}, { accept = "pickup", turnin = "turnin" }
function look.Met(view)
	local any = false
	for _, line in ipairs(view.lines) do
		if line.can and not line.done then
			local kind = look.KIND[line.command]
			if not (kind and line.id and look.taken[kind .. line.id]) then return false end
			any = true
		end
	end
	return any
end

-- Returns the route in the card's order: the stops before the guide's step as { stop = }, then up to `most` guide steps
-- as { view = }, the live one first. If the route goes somewhere else for a step than the guide says, the view gets the
-- route's position. Steps already done by the stops before them are left out, and way.met[step index] is true for those.
local function Ahead(most)
	local way = { met = {} }
	-- With the quest window off there's no route to number.
	if not ns.Routed() then return way end
	local taken = wipe(look.taken)
	for _, stop in ipairs(R.Before()) do
		way[#way + 1] = { stop = stop }
		for _, action in ipairs(stop.actions) do
			if action.id then taken[action.kind .. action.id] = true end
		end
	end
	local lead = R.stops[1]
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
	-- The guide step the route leads to always comes first. It may be missing from `ahead`, if it's from an earlier guide,
	-- or be further down it, if you picked it as your next step (stop.taken).
	for _, stop in ipairs(R.stops) do
		if stop.kind == "guide" and not stop.side and stop.view then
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
		if next(taken) and look.Met(view) then
			way.met[view.step.index] = true
		elseif view.north then
			way[#way + 1] = { view = view }
		end
	end
	return way
end

-- Returns the actions the route's places already show, as [kind .. quest id] = true. They get no other pin. If the lead
-- isn't one of the places, its actions are left out so that it keeps a pin. into: a table to fill, or nil.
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

-- Returns the route's places, and `walk`, the order you visit them in as indexes. Guide steps within PIN.place yards of
-- each other share a place, on every map and at every zoom. So a place you come back to is in `walk` twice. A stop from
-- before the guide's step is always a separate place.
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

-- Merges places that would overlap on one map into one pin, with the first one's number and position and all their steps.
-- Stops from before the guide's step never merge. Returns the pins, and the walk from pin to pin.
--   near(a, b)   true if two places overlap. nil: nothing is merged.
--   kept         a table this uses to cache its answer. If everything merges as it did, the same pins are returned.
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

-- The index of the live guide step, or of the side step that leads because you're close to it (`here`).
local function Live()
	local live = G.active[1] and not G.active[1].side and G.active[1].step.index
	local first = R.stops[1]
	if first and first.kind == "guide" and first.here then live = first.view.step.index end
	return live
end

-- Returns a stop for a place's pin: the route's, or one made from the place's guide steps and reused until the route
-- changes. Its distance is a straight line, since working out the walk to 40 pins at once would stutter. If the route
-- already has the walk, that's used. Otherwise it's worked out when you hover the pin (PIN.OnEnter).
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

-- True if a place's pin is lit: the first place if it's a stop, or else the live step's place. leading: the test from
-- Leading, which decides instead if there is one. While an urgent stop leads, its pin is lit and no place is. While a set
-- route shows (Staged.lua), no guide place is lit: the route can end somewhere else than the place for the same quest.
local function Lit(places, order, stop, live, leading)
	local place = places[order]
	local lead = R.stops[1]
	if lead and lead.urgent then return false end
	if place.stop then return order == 1 end
	if lead and lead.staged then return false end
	if leading then return leading(stop) end
	return place.views[1].step.index == live and not places[1].stop
end

-- What goes on the map

-- If the route's first stop isn't one of the numbered places, Leading returns a function that tells whether a pin's stop
-- is that one, so its pin can be lit. Otherwise nil. The two functions read look.leadOf and look.leadAsked, so a new lead
-- needs no new closure.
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
	if not lead or lead.staged then return nil end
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

-- True if a stop has this key, or one of the stops merged into it does.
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

-- Merges stops into one. It reads as the first, the most important, with all of them in `members` and all their actions.
local function Together(stops)
	local all = { members = stops, actions = {} }
	for _, stop in ipairs(stops) do
		for _, action in ipairs(stop.actions) do all.actions[#all.actions + 1] = action end
		if stop.chosen then all.chosen = true end
	end
	return setmetatable(all, { __index = stops[1] })
end

-- Returns the route for a map to draw: Places' places and walk, Ahead's list and Leading's test. most: how many guide
-- steps. Cached for each `most` until the route changes or the quest window is turned on or off.
local wayFor, ways, wayRouted
local function TheWay(most)
	if wayFor ~= R.stops or wayRouted ~= ns.Routed() then wayFor, ways, wayRouted = R.stops, {}, ns.Routed() end
	local kept = ways[most]
	if not kept then
		local way = Ahead(most)
		local places, walk = Places(way)
		local live, leading = Live(), Leading(way)
		for order, place in ipairs(places) do
			-- Lit needs a guide place's stop only when there's a `leading` test, so don't build it otherwise.
			place.lit = Lit(places, order, (place.stop or leading) and Stands(place), live, leading) or false
		end
		kept = { places, walk, way, leading }
		ways[most] = kept
	end
	return kept[1], kept[2], kept[3], kept[4]
end

-- The same places for the card, so its numbers match the map's: { number, lit, stop, own, views }. own: the route's stop,
-- nil if the place is guide steps.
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

-- The guide steps RoutePlaces leaves out because a stop on the route does them: [step index] = true.
function ns.RouteMet()
	local _, _, way = TheWay(PIN.guide)
	return way.met
end

-- For ShyMaps, which draws no icon under a numbered pin. PinOn: true if a numbered place is within PIN.same
-- yards of x, y on `map` (fractions). PinsSaid returns a number that changes when the places do.
-- The places are kept in squares PIN.same yards wide, so only the squares around a point are searched.
-- cells[continent][key]: the places in a square. spare: empty lists to reuse.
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

-- True if all that's left at a stop is objectives. For a guide step that means no quest to pick up or turn in, no hearth
-- and no flight.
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

-- Returns the quests the game marks on a map, as [quest id] = true, and where its marks are, { { x, y }, ... }. Both are
-- empty if you turned off quest objectives on the world map. marked, spots: tables to fill, or nil.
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

-- A cache for the function Others, which gathers a map's other pins. The route is rebuilt often, at every loot or vendor,
-- and most of the time nothing Others reads has changed. Sig lists the values it reads. Party members' pins move, so
-- they're never cached.
--   by[key]   an entry for each map, and one for the minimap: { sig, n, covered, marked, adds, list }. sig and n: the
--             values it was gathered from. adds: what Others added to `covered`.
--   sig, n    the values for the map asked about now
--   before    a copy of `covered` from before Others adds to it
ns.OTHERS = { by = {}, count = 0, MOST = 8, sig = {}, n = 0, before = {}, none = {}, asked = 0, ASK = 8, aims = { built = false } }
-- True if another quest addon already shows this kind of pin on that map, so we leave it out.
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
			-- R.Aimed puts the objective's pin where this step leads.
			Put(stop)
			Put(stop.stands.number or false)
			Put(stop.aimed or false)
			Put(stop.map or false)
			Put(stop.x or false)
			Put(stop.y or false)
		end
	end
end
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
-- Kept returns the cached list for a map and adds to `covered` what Others added then. If it returns nil, gather the list
-- and pass it to Keep, which uses the `sig` and `before` that Kept left behind.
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
-- Returns `list` with your party's pins after it, in a new table so the cached list isn't changed. Their pins are worked
-- out again when you move. party[map] = { north, west, zone, marks, list, out }. out: `list` with `marks` added.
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

-- Returns the pins a zone has besides the route's: { { stop, x, y, kind }, ... }, with x and y as fractions of `map`.
--   covered   from Covers. What's found here is added to it.
--   marked    from Theirs
--   mini      true for the minimap
--   within    true if the zone is part of a continent's map, which adds the catch-up steps itself
--   pass      what GoalsOn has gathered for the world map so far, or nil
local function Others(map, covered, marked, mini, within, pass)
	local O = ns.OTHERS
	local key = not within and map * 2 + (mini and 1 or 0)
	if key then
		local kept = O.Kept(key, map, mini, covered, marked)
		if kept then return O.Party(kept, map, mini) end
	end
	local list = {}
	local Given = O.Given
	-- The optional catch-up steps. They get a guide pin with no number.
	for _, stop in ipairs(within and ns.LEGS.none or R.offered) do
		for _, action in ipairs(stop.actions) do covered[action.kind .. action.id] = true end
		local x, y = Spot(map, stop)
		if x then
			ns.StopKey(stop, "catch")
			list[#list + 1] = { stop = stop, x = x, y = y, kind = "guide" }
		end
	end
	-- Vendors and trainers on the route that aren't one of its numbered places.
	for _, stop in ipairs(R.stops) do
		if stop.kind == "errand" and stop.mark and stop.map == map and stop.x and not covered["errand" .. stop.errand] then
			ns.StopKey(stop, "errand")
			list[#list + 1] = { stop = stop, x = stop.x / UNITS, y = stop.y / UNITS, kind = ns.StopMark(stop) }
		end
	end
	for _, stop in ipairs(StopsOn(map, covered)) do
		-- With R.offGuide, quests the guide leaves out get no pin, except failed quests, class quests, and those whose
		-- starting item you have (`held`).
		local skipped = R.offGuide and stop.kind == "pickup"
		for _, action in ipairs(stop.actions) do
			local quest = D.Quest(action.id)
			if action.failed or action.held or (quest and quest.classes) then skipped = false end
		end
		-- Leave out quests you skipped ("gone"). Quests you only set aside keep their pin.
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
	return O.Party(list, map, mini)
end

-- During a dungeon run the minimap only shows pins for the run's quests. Returns Others' list with the rest left out, both
-- pins and quests.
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
			-- The NPC also has quests that aren't the run's.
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

-- Merges pins of the same kind that would overlap. Zones and catch-up steps never merge. Returns groups:
-- { { kind, at, stop, lit }, ... }. at: the group's first entry. stop: its stops, merged.
--   list      from Others
--   leading   from Leading
--   near      near(a, b) is true if two entries overlap
--   memo      a table to cache the answer in, or nil. The caller sets memo.a to memo.d to whatever `near` depends on.
--             The groups are reused by the next call, so don't keep them.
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
				-- Your party's pins don't merge with yours.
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
		-- The merged stop keeps this list, so copy it if the group is going to be reused.
		group.stop = #group.stops == 1 and group.stops[1] or Together(pool and { unpack(group.stops) } or group.stops)
	end
	if memo then memo.groups = groups end
	return groups
end

-- What the world map was last laid from:
--   shown, walk   from Shown
--   spots         where each of those pins is, from laid.Pair
--   scale, unit   see look.TURN
local laid = {}
-- Pair returns { x, y, weight, rim, pin }, in pin units, with only x and y set. The tables are reused by the next layout.
-- So are taken, among and spotted.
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
-- For Grouped on the world map. a: whether the map is wide. b, c, d: its width, height and scale.
laid.grouping = { lits = {}, entries = {}, n = 0 }
function laid.Near(a, b)
	local by = laid.grouping
	if a.kind == "goal" and not by.a and a.stop.north and b.stop.north then
		return a.stop.continent == b.stop.continent and W.Between(a.stop.north, a.stop.west, b.stop.north, b.stop.west) < PIN.same
	end
	return ((a.x - b.x) * by.b / by.d) ^ 2 + ((a.y - b.y) * by.c / by.d) ^ 2 < (PIN.mapSize * PIN.together) ^ 2
end
-- The lit route: the legs up to a stop, brighter, while the mouse is on it or you clicked it.
--   alpha, want   its opacity now and the one it's fading to
--   hovered       the stop under the mouse
--   kept          the stop you clicked
--   stop          the one it's drawn for: hovered, or else kept
--   leg           set while the mouse is on a line: only this leg is lit
local ask = { alpha = 0, want = 0 }
local askLayer                         -- the frame its lines are on, so they fade together

-- True if a route pin (from Shown) is for this stop: it's the same stop, or has its guide step or one of its actions.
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
		-- The route may come here more than once. Stop at the first time.
		for turn, index in ipairs(laid.walk) do
			if index == goal then
				last = turn
				break
			end
		end
	end
	-- Each leg is a little thinner than the one before.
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

-- Lights the route to the stop under the mouse, nil if there is none. Then it's the route to the stop you clicked, or it
-- fades out. leg: light only this leg of the walk.
function ns.RevealWay(hovered, leg)
	ask.hovered = hovered
	-- If it's going to fade out, leave ask.leg alone so that what's drawn doesn't change first.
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
		-- It hadn't begun to show, so there's nothing to fade.
		if ask.alpha == 0 and ask.stop then
			ask.stop = nil
			LayAsk()
		end
	end
end

-- Keeps the route to a clicked stop lit. nil for none.
function ns.KeepWay(stop)
	-- A stop can be the same table after the route is rebuilt, so R.built is compared too.
	if ask.kept == stop and ask.keptFor == R.built then return end
	ask.kept, ask.keptFor = stop, R.built
	ns.RevealWay(ask.hovered, ask.leg)
end

-- Lines under the mouse
-- Lines get no mouse events, so GroundOnMap looks for the one under the mouse ten times a second. A line's key is "you"
-- for the trail, or for a leg its index in the walk.
--   LEGS.hovered      the key of the line under the mouse
--   LEGS.hoveredPin   the pin it leads to, which is lit too
-- BY: what the hover says for a ride, by the mark of the place it leaves from.
ns.LEGS.BY = { flight = "Fly from %s", fly = "Fly from %s", zeppelin = "Fly from %s", sail = "Sail from %s",
	tram = "Ride from %s" }

-- Returns the key of the line within `reach` of (x, y), all in canvas units, or nil.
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

-- Returns the stop a line leads to and the pin it ends at. For a leg, also the two pins of laid.shown it's between. nil if
-- the line isn't there anymore.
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

-- How far it is from a to b in yards, along the way if it's known, or else straight.
function ns.LEGS.Yards(a, b)
	if not (a.north and b.north and a.continent == b.continent) then return nil end
	local kept = ns.LEGS.Path(a, b)
	if not kept then return W.Between(a.north, a.west, b.north, b.west) end
	local path, yards = kept.path, 0
	for i = 2, path.n do yards = yards + W.Between(path.north[i - 1], path.west[i - 1], path.north[i], path.west[i]) end
	return yards
end

-- Lights a line and the pin it ends at. nil for none. Call it again after the map is laid again, because the line may then
-- end at a different pin frame.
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
		-- If ask.leg is something else, a pin's hover has replaced this line's light since.
		ns.RevealWay(nil)
	end
end

-- How returns what a leg's journey is, such as "Fly from 4, then walk", and about how long it takes. nil if it's all on
-- foot or not known yet. Walks under LEGS.stroll seconds aren't mentioned.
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

-- The hover for a line: how it goes, how far or how long, then the hover of the pin it leads to. Returns its content and
-- width, or nil.
function ns.LEGS.Says(key)
	local LEGS = ns.LEGS
	local stop, _, from, to = LEGS.End(key)
	if not (stop and ns.CardHover and ns.CardHover.Leg) then return nil end
	if key == "you" then return ns.CardHover.Leg(stop, "From here", stop.yards and W.Far(stop), { Maps.TrailColor() }) end
	local how, long = LEGS.How(from, to)
	if how then return ns.CardHover.Leg(stop, how, long, LEGS.Color(stop)) end
	local start = from.stop
	local by = start and start.land and start.mark and LEGS.BY[start.mark]
	how = (by or "Walk from %s"):format(from.number or "here")
	-- For a ride, the distance would only be the walk after it.
	local far = not by and W.Yards(LEGS.Yards(LEGS.Setout(from), to)) or nil
	return ns.CardHover.Leg(stop, how, far ~= "" and far or nil, LEGS.Color(stop))
end

-- Laying the world map
-- This is split into many functions because Lua 5.1 allows 60 upvalues in one. If a function has more, the whole file
-- doesn't load.

-- True if a leg was last laid from these same values. If not, stores them. The route is rebuilt every few steps you take
-- and seldom changes a leg, and laying a leg is slow and makes garbage, so this saves most of the work.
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
	-- "working" and "held" draw the same thing, nothing, so they count as one value.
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

-- Clears a leg's pen. pen.sigCount: nil if it's clear, false if the leg must be laid again and may still show the old one.
function ns.LEGS.Clear(pen, unit)
	if pen.sigCount == nil then return end
	Begin(pen, unit)
	Finish(pen)
	pen.sigCount = nil
end

-- Tables reused each time the legs are laid:
--   done      the pairs of pins already drawn
--   sa, sb    two pins' places in canvas units, from Scaled
--   flowing   what Flow needs to draw a leg's walk
--   asking    what AskFlow needs to draw a lit one
-- Neither draws anything between pins closer than `room`.
ns.LEGS.done, ns.LEGS.sa, ns.LEGS.sb, ns.LEGS.flowing, ns.LEGS.asking = {}, {}, {}, {}, {}
function ns.LEGS.Scaled(into, spot, scale)
	if not spot then return nil end
	into[1], into[2] = spot[1] * scale, spot[2] * scale
	return into
end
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

-- Lays the route's first LEGS.ahead legs on the world map, nearest first, for at most LEGS.budget ms a frame. The rest
-- follow in the next frames (LEGS.more), and show what they were until then, unless that was on another map. began: when
-- the frame's work started, from debugprofilestop.
local function LayLegs(shown, walk, spots, scale, unit, began)
	local LEGS = ns.LEGS
	LEGS.ways.waiting, LEGS.riding, LEGS.hold, LEGS.laying = false, nil, nil, true
	local status, pens = LEGS.status, LEGS.pens
	status.n = 0
	local done = LEGS.done
	wipe(done)
	local coming, drew = 0, 0
	began = began or debugprofilestop()
	-- The legs with a line so far, the legs tried, and the last index of the walk that was tried.
	local standing, looked, last = 0, 0, 1
	for turn = 2, #walk do
		if standing >= LEGS.ahead or looked >= LEGS.ahead * 2 then break end
		last = turn
		local from, to = walk[turn - 1], walk[turn]
		local a, b = spots[from], spots[to]
		local pen = pens[turn]
		if not pen then
			pen = Pen(layer, "TOPLEFT", layer, true)
			-- No glow. Only a lit leg has one (LayAsk).
			pen.quiet = true
			pen.sig, pen.sigNext, pen.leg = {}, {}, {}
			pens[turn] = pen
			pens.most = math.max(pens.most or 0, turn)
		end
		-- A flight can cross this map even if its flight master isn't on it.
		if (a or ns.VOYAGE.Flown(shown[from])) and not done[from * 1000 + to] then
			done[from * 1000 + to] = true
			looked = looked + 1
			local start, goal = shown[from], shown[to]
			-- LEGS.Path sets leg.state.
			local leg = pen.leg
			leg.stop, leg.number, leg.state = goal.stands or Stands(goal), goal.number, nil
			LEGS.leg = leg
			local path, rides, state = LEGS.Path(LEGS.Setout(start), goal)
			if LEGS.Kept(pen, turn, start, goal, a, b, scale, unit, path, rides, state) then
				-- Nothing changed.
			elseif debugprofilestop() - began > LEGS.budget or (drew > 0 and look.Made()) then
				-- Out of time. sigCount = false has it laid in a later frame.
				if pen.map ~= shownMap then LEGS.Clear(pen, unit) end
				pen.sigCount = false
				coming = coming + 1
			else
				drew = drew + 1
				pen.map = shownMap
				local later = math.min(1, (turn - 2) * LEG.flowFade)
				local strength, room = LEGS.near + (LEGS.far - LEGS.near) * later, PIN.mapSize * LEG.flowRoom * scale
				Begin(pen, unit)
				-- Lets LEGS.Hit find the leg under the mouse.
				Maps.Tag(pen, turn)
				local flow = LEGS.flowing
				flow.pen, flow.start, flow.goal, flow.room, flow.strength = pen, start, goal, room, strength
				flow.thick = LEGS.wide - LEGS.later * later
				ns.VOYAGE.Leg(pen, start, goal, LEGS.Scaled(LEGS.sa, a, scale), LEGS.Scaled(LEGS.sb, b, scale), strength, LEGS.Flow)
				flow.pen, flow.start, flow.goal = nil, nil, nil
				Maps.Tag(pen, nil)
				Finish(pen)
			end
			LEGS.leg = nil
			-- A leg with no line, because its pins are too close, doesn't count toward LEGS.ahead. One still being worked
			-- out does.
			if pen.sigCount == false or pen.lines.used > 0 or leg.state == "working" or leg.state == "held" then standing = standing + 1 end
			if leg.state then
				status.n = status.n + 1
				status[status.n] = leg
			end
		else
			-- This pair is already drawn, or its first pin is off the map.
			LEGS.Clear(pen, unit)
		end
	end
	for turn = last + 1, pens.most or 0 do
		if pens[turn] then LEGS.Clear(pens[turn], unit) end
	end
	-- GetTime is the same all through a frame, so LEGS.more tells the map's OnUpdate to wait for the next one.
	LEGS.more = coming > 0 and GetTime() or nil
	if LEGS.more then look.Wake() end
	LEGS.hold, LEGS.laying = nil, nil
	if ns.Ways then ns.Ways.Update(status) end
	laid.shown, laid.walk, laid.spots, laid.scale, laid.unit = shown, walk, spots, scale, unit
	look.litGen = (look.litGen or 0) + 1
	LEGS.Light(LEGS.hovered)
	LayAsk()
end

-- Puts a pin at cx, cy, in the layer's units from its top left. The pin's parent (laid.pins) doesn't zoom, but it's
-- anchored to an empty texture on the layer, which does. So a zoom moves the pin without changing its size.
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

-- Sets a numbered pin's badge, which shows what the pin is for, and hides town service pictures the pin would cover.
--   run.at       the services shown in a badge, so their pictures aren't needed
--   run.covers   services hidden because an unnumbered pin with the same picture is on top of them
-- px, py: where the pin is, in pin units.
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

-- True if laid.Badge hid this service's picture.
function laid.Under(service)
	local run = laid.run
	if run.covers[service] then return true end
	for _, place in ipairs(run.at) do
		if SERVICE.Is(place, service.kind, service.map, service.x, service.y) then return true end
	end
	return false
end

-- True if the layer still has the size it was laid at. A zoom can change the size the game reports by a tiny bit, so
-- half a unit is allowed.
function laid.Sized(width, height)
	return laid.width ~= nil and math.abs(laid.width - width) < 0.5 and math.abs(laid.height - height) < 0.5
end

-- Gives a pin to each town service in view, plus SERVICE.margin around it, and takes back the others' pins. The area it
-- covered is kept in servicePins, for PanServices.
local function LayServices(width, height)
	local pool = servicePins
	local l, r, t, b = Maps.Seen(SERVICE.margin)
	if not l then l, r, t, b = -math.huge, math.huge, -math.huge, math.huge end
	pool.l, pool.r, pool.t, pool.b, pool.width, pool.height = l * UNITS, r * UNITS, t * UNITS, b * UNITS, width, height
	l, r, t, b = pool.l, pool.r, pool.t, pool.b
	pool.mark = (pool.mark or 0) + 1
	local mark = pool.mark
	for _, service in ipairs(services) do
		if service.x >= l and service.x <= r and service.y >= t and service.y <= b and not laid.Under(service) then
			local picture = Picture(service.kind)
			local pin = pool.at[service]
			if not pin then
				pin = ServicePin(laid.pins)
				pool.at[service] = pin
			end
			pin.mark = mark
			-- Skip a pin that hasn't changed. The route is rebuilt at every bag change, and a town has dozens of these.
			local was = pin.was
			if not was then
				was = {}
				pin.was = was
			end
			-- No need to check that it's shown: ReleaseService hides a pin and clears its service.
			if pin.service ~= service or was.picture ~= picture or was.size ~= laid.size or was.width ~= width
				or was.height ~= height or was.on ~= laid.pins then
				pin.service = service
				if picture then
					UI.Mipped(pin.picture, picture)
					pin.picture:SetVertexColor(1, 1, 1)
				else
					-- It has no picture, so show a gray dot.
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

-- Lays the services again when you've dragged the map near the edge of the area they were laid for. Not while the map is
-- being laid, since that lays them too.
local function PanServices()
	local pool = servicePins
	if not pool.width or look.draw.stage or not next(pool.at) and #services == 0 then return end
	local l, r, t, b = Maps.Seen(SERVICE.edge)
	if l and (l * UNITS < pool.l or r * UNITS > pool.r or t * UNITS < pool.t or b * UNITS > pool.b) then
		LayServices(pool.width, pool.height)
	end
end
PanServices = Shy.Clocked("quest pins: services' window", PanServices)

-- Returns the stop whose area to light because of the mouse: the hovered pin's on this map, or on the world map also a
-- quest under the mouse in the quest log (ns.LightQuest).
local function Asking(mini)
	local pin = over.pin
	if pin and not over.hushed and (over.mini or false) == mini and pin:IsShown() then return pin.stop end
	if not mini then return over.log end
end

-- True if everything at a stop you clicked is done, so it shouldn't stay lit.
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

-- Lights the areas on the world map. What you clicked or searched for is lit and named in the note, and what's under the
-- mouse is lit too. If there's neither, it's the leading stop's area.
local function LightMap()
	if not layer or not layer:IsVisible() or not look.width then return end
	look.litGen = (look.litGen or 0) + 1
	local width, height = look.width, look.height
	if found and StaleKeep(found) then found = nil end
	if look.map and StaleKeep(look.map) then look.map, picked = nil, nil end
	local kept = look.map or found
	if kept then
		Note(NoteFor(kept, Shade(kept, false, width, height, true)))
	else
		Note(nil)
	end
	local asked = Asking(false)
	if asked and asked ~= kept then
		-- If it's one objective of a quest that has several, use that objective's shade. Only a stop that lights a single
		-- objective has a key.
		local action = asked.objective and asked.key and asked.actions and asked.actions[1]
		local one = action and ns.Objective and ns.Objective(action.id, asked.objective)
		Shade(asked, false, width, height, nil, one and one.shade)
	elseif not kept then
		Shade(look.headed or nil, true, width, height)
	end
end

-- Times each part of the map's work for the task manager. LapStart begins, then each Lap records the time since `from`
-- and the memory used since the last one, and returns the time now for the next.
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

-- True if you're already in the area where a stop is done. The stop's position is only the nearest spot of that area, so
-- it gets no pin and no line. The lit area shows where to go. False while the way there still changes level.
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

-- Laying in turns
-- Laying the whole world map in one frame would stutter, so it's split into stages (look.STAGES), which run in turns, one
-- a frame. The live step and the trail come first, then the legs, then the pins off the route. A turn ends after
-- look.TURN ms, or after making look.MADE KB of garbage. What's on the map stays until its stage replaces it, so nothing
-- blinks. A new route starts over from gathering, and a new size or zoom from the route's pins.
--   look.draw   stage: the next one to run, nil when all are done
--               gather: the pins off the route haven't been gathered yet
--               full: everything is being drawn again, not just laid
--               spread: turns may also end because of the memory they used
--   look.heap   memory in use when this turn began, nil between turns
--   laid.run    what the stages share. Set in LayRoute.
-- Units: "canvas units" are the layer's. A "pin unit" is run.scale canvas units, so a pin has the same size in pin units
-- at every zoom. run.unit is one line pixel in canvas units.
look.TURN, look.MADE = 3, 12
look.draw = { stage = false, gather = false, full = false, spread = false }
function look.Made()
	return look.heap ~= nil and look.draw.spread and collectgarbage("count") - look.heap >= look.MADE
end
-- True if the turn that began at `from` has to end.
function look.Over(from)
	return debugprofilestop() - from >= look.TURN or look.Made()
end
laid.run = { walkers = {}, heading = false, led = false, headed = false, away = false, picked = false, youLaid = false,
	covered = false, marked = false, guided = false, covers = {}, at = {}, groups = false, groupAt = false,
	routeAt = false, leadIndex = false }

-- Puts the next pin on the map for a stop at (x, y), as fractions. Returns { x, y, weight, rim, pin } in pin units.
--   weight   its size, 1 for a lit pin
--   rim      how far from its middle a line to it ends
-- On a continent's map a pin moves aside if its place is taken. On a zone's map it doesn't, because then pins would
-- move while you zoom. way: it's one of the route's places, which only make room for each other.
function laid.Place(stop, x, y, kind, lit, count, way)
	local run = laid.run
	local weight = lit and 1 or WEIGHT[kind] or 1
	local pin = mapPins:Next()
	-- The game puts its corpse icon above every pin, and ours has to cover it.
	local level = stop.urgent and Maps.PinLevel("PIN_FRAME_LEVEL_CORPSE") + 1 or laid.pins:GetFrameLevel() + pin.rise
	if pin:GetFrameLevel() ~= level then pin:SetFrameLevel(level) end
	local sized = laid.size * weight
	local alpha = stop.party and 0.75 or 1
	-- An objective you buy from a vendor.
	local drawn = kind == "goal" and stop.mark == "buy" and "buy" or kind
	local tone, mood, letter, under = ns.StopTone(stop), ns.StopMood(stop), ns.StopLetter(stop, kind), ns.Underground(stop)
	local held = Holds(stop, picked)
	lit = lit and true or false
	local was = pin.was
	if not was then
		was = { shown = false }
		pin.was = was
	end
	-- Scale it before Set, which picks its texture by the size on screen.
	if was.sized ~= sized then
		pin:SetScale(sized)
		was.sized = sized
	end
	pin:Set(drawn, lit, count, tone)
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

-- Returns where the trail should end, for you.to, from what's been laid so far. nil: nowhere. It switches between two
-- tables, since you.Still notices a new one by comparing them.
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
	-- The leading stop isn't on this map, so the trail goes to where the way leaves it.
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

-- look.Merged returns the route's pins for this map, from Shown, and look.shown caches them. look.Near is its test for two
-- places that overlap.
look.shown = { of = {}, heads = {} }
function look.Near(pin, place)
	local at = look.shown
	if at.reach then return W.Between(pin.north, pin.west, place.north, place.west) < at.reach end
	-- The map of the whole world has no size in yards, so compare positions on the map.
	return pin.x ~= nil and place.x ~= nil
		and ((place.x - pin.x) * at.width / at.scale) ^ 2 + ((place.y - pin.y) * at.height / at.scale) ^ 2 < (PIN.mapSize * PIN.merge) ^ 2
end
function look.Merged(width, height, scale, canvas)
	local run, kept, LEGS = laid.run, look.shown, ns.LEGS
	local wide = run.wide
	-- Places never merge on a zone's map. On a continent's they're compared in yards, which also works for places that
	-- aren't on it. span: the map's width in yards, false if it has none.
	local span = kept.spanYards
	if kept.spanMap ~= shownMap then
		local c1, n1, w1 = W.ToWorld(shownMap, 0, 5000)
		local c2, n2, w2 = W.ToWorld(shownMap, UNITS, 5000)
		span = (c1 and c2) and W.Between(n1, w1, n2, w2) or false
		kept.spanMap, kept.spanYards = shownMap, span
	end
	local reach = span and PIN.mapSize * PIN.merge * scale / width * span or nil
	-- True when zoomed in far enough to see halls and stairs. Legs are then worked out floor by floor where they start.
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

-- The stages. from: when the turn began, from debugprofilestop. A stage that ran out of time sets look.draw.stage to
-- itself, so it goes on in the next frame. One that returns false stops the laying.

-- The route's pins, the live step's lines, and the trail if one of these pins leads. Returns false if the map has no
-- size yet.
function look.LayRoute(from)
	local run, LEGS = laid.run, ns.LEGS
	local lap = ns.LapStart()
	from = from or lap
	local spots = laid.spotted   -- [index in run.shown] = where the pin is, nil if it has none on this map
	if not run.routeAt then
		local width, height = layer:GetWidth(), layer:GetHeight()
		local canvas = Maps.Canvas():GetCanvasScale()
		-- The map is shown before it has a size. It's laid again when it gets one, because laid.Sized is false without
		-- laid.width.
		if width <= 0 or height <= 0 or canvas <= 0 then
			laid.width = nil
			return false
		end
		-- Dividing by the canvas scale keeps pins the same size on screen, except that they grow a little with the zoom.
		local grow = Grown(Maps.Canvas():GetCanvasZoomPercent(), PIN.grow)
		local scale = T.db.pinSize * grow / canvas
		local unit = grow / canvas
		laid.width, laid.height = width, height
		laid.body = false
		-- laid.size: the scale for pins, whose parent isn't zoomed.
		local pinEff = laid.pins:GetEffectiveScale()
		laid.size = scale * layer:GetEffectiveScale() / pinEff
		run.width, run.height, run.canvas, run.grow, run.scale, run.unit, run.pinEff = width, height, canvas, grow, scale, unit, pinEff
		LEGS.relay = nil
		run.wide, run.room = Wide(shownMap), PIN.mapSize * PIN.room
		--   heading, led   where the leading pin is, and its stop
		--   headed         the stop to light the area of
		--   away           the leading stop, if it isn't on this map
		--   picked         the stop of the pin you clicked
		--   youLaid        the trail is laid
		run.heading, run.led, run.headed, run.away, run.picked, run.youLaid = false, false, false, false, false, false
		run.groups, run.groupAt = false, false
		-- While a search result is shown (ns.ShowOnMap), there are no legs and no trail.
		run.finding = found ~= nil and found.kind == "found"
		ns.WalkersClear(run.walkers)
		wipe(run.covers)
		wipe(run.at)
		mapPins.used = 0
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
		for _, step in ipairs(steps) do
			if step.view and step.view.step.index == live then DrawWay(step.view, width, height, canvas / grow) end
		end
		HideRest(lines)
		lap = Lap("world map laid: the live step's path", lap)
		wipe(spots)
		-- Place the leading pin first, so it and the trail are there after the first turn.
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
				pin.stands = stop
				if not T.db.goals and not pin.lit and Objective(stop) then
					-- You turned objectives off for the map. The leading one still gets a pin.
					spots[index] = nil
				elseif Inside(stop) then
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
	-- If the leading pin isn't one of the route's places, the trail is laid in a later stage.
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
	-- Light its area now rather than in the last stage (LayLit), which does it again. An area you clicked has to wait for
	-- that, because only then is it known whether its pin is still there.
	if run.headed and not (look.map or found) and not look.Over(from) then
		look.headed, look.width, look.height = run.headed, run.width, run.height
		look.late, look.litOn = false, shownMap
		LightMap()
		Lap("world map laid: the lit ground", lap)
	end
end

-- For Ground.lua, which leaves out its icon for a spot under a numbered pin. MapStepGen returns a number that changes when
-- the numbered pins move. MapStepCovers: true if one is over (x, y), in canvas units.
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

function look.LayLegs(from)
	local run = laid.run
	local lap = ns.LapStart()
	LayLegs(run.shown, run.finding and ns.LEGS.none or run.walk, laid.spotted, run.scale, run.unit, from)
	laid.map = shownMap
	Lap("world map laid: the legs", lap)
end

-- The pins off the route. run.groups: the pins after merging, false before that. run.groupAt: the next one to place.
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
			-- A stop you chose leads even if another pin is lit.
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

-- Gives the leading stop a lit pin if no pin so far is for it, and hides the pins that weren't used this time. A stop you
-- pointed the arrow at leads here instead.
function look.LayLead()
	local run = laid.run
	local lap = ns.LapStart()
	local width, height, scale = run.width, run.height, run.scale
	local pointed = you.Pointed()
	if not run.heading or pointed then
		local lead = pointed or R.stops[1]
		local x, y
		if lead and lead.kind ~= "zone" and lead.north and not Inside(lead) then x, y = PlaceOnMap(lead) end
		run.led = x and lead or false
		-- If the game marks the quest at this spot, the trail goes to its mark and we add none. With lead.stands the stop
		-- is somewhere else than the game's mark.
		if x and lead.kind == "goal" and theirMarks[lead.actions[1].id] and not lead.stands then
			run.heading = laid.Pair(x * width / scale, y * height / scale)
			run.heading[3], run.heading[4] = 1, PIN.mapSize * LEG.rim
		elseif x then
			ns.StopKey(lead, "lead")
			run.heading = laid.Place(lead, x, y, ns.StopMark(lead), true)
		end
	end
	-- Even with no lit pin here, part of the leading stop's area may be on this map.
	run.headed = Headed(run.headed or nil) or false
	mapPins:Done()
	Lap("world map laid: the leading pin", lap)
end

function look.LayWalkers()
	local run = laid.run
	local lap = ns.LapStart()
	LayWalks(run.walkers, run.width, run.height, run.canvas / run.grow)
	Lap("world map laid: who walks", lap)
end

-- The trail, unless LayRoute already laid it to the same place, and what LightMap is going to light.
function look.LayTrail()
	local run = laid.run
	local lap = ns.LapStart()
	local to = look.YouTo()
	if not (run.youLaid and look.SameTo(to, you.to)) then
		you.to = to
		LayYou()
	end
	Lap("world map laid: the trail", lap)
	-- Forget the pin you clicked if neither map has it anymore.
	look.map = run.picked
	if not run.picked and not look.mini then picked = nil end
	ns.KeepWay(run.picked or nil)
	look.headed, look.width, look.height = run.headed, run.width, run.height
end

-- The lit areas and the town services.
function look.LayLit(from)
	local run, LEGS = laid.run, ns.LEGS
	local lap = ns.LapStart()
	-- If this turn already took long, light the areas in the next frame (look.late). Until then the last map's are hidden.
	if debugprofilestop() - from > LEGS.budget then
		if look.litOn ~= shownMap and Ground and Ground.Away then Ground.Away() end
		look.late = true
		look.Wake()
	else
		look.late, look.litOn = false, shownMap
		LightMap()
	end
	lap = Lap("world map laid: the lit ground", lap)

	-- After all the pins, because laid.Badge decides which services they hide.
	LayServices(run.width, run.height)
	Lap("world map laid: the services", lap)
end

-- Lays the map again from the route's pins, after a new size, a zoom or a click on a pin. zooming: the map is being
-- zoomed right now. Laying everything at each step of a zoom would stutter, so it waits until the zoom has rested
-- (LEGS.relay). Until then the pins move with the map (laid.Hang) and the lines stretch with it.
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
-- True if a zoom ended where the map was last laid, so nothing needs to be laid again. False while it's being laid.
function look.Unzoomed()
	if look.draw.stage or not (layer and shownMap and laid.map == shownMap and laid.unit and laid.width) then return false end
	local canvas = Maps.Canvas():GetCanvasScale()
	if canvas <= 0 or not laid.Sized(layer:GetWidth(), layer:GetHeight()) then return false end
	return Grown(Maps.Canvas():GetCanvasZoomPercent(), PIN.grow) / canvas == laid.unit
end

-- Gathering
-- A pass caches what was worked out for one shown map, until the route is built again (ns.ApplyPins). passes[map] =
--   map       the map
--   bests     [key] = R.Best's answer, false for none. Shared by every pass.
--   grounds   which maps an objective's places are on, see Chosen. Shared too.
--   spots     [key] = where an objective's pin goes, false for nowhere
--   chose     see look.Asks
--   zoning, zones   for a continent: its zones' pins, while they're gathered and after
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

-- True if there's nothing left for look.Choose to do: all camps are chosen, no objectives are shown, or Others still has
-- its list cached. pass.chose[1] is for the world map and [2] for the minimap: true when done, or the index in L.order to
-- go on from.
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

-- Works out the best camp of each objective before Others needs them, because R.Best is slow. It stops when the turn is
-- over, or after ns.OTHERS.ASK camps, and returns true once all are done.
function look.Choose(pass, map, covered, marked, mini, from)
	if look.Asks(pass, map, covered, marked, mini) then return true end
	local slot = mini and 2 or 1
	local at = pass.chose[slot]
	local O = ns.OTHERS
	local order, asked = L.order, O.asked
	while order[at] do
		local entry = order[at]
		at = at + 1
		local id = entry.id
		if not entry.complete and not entry.failed and not marked[id] and not covered["goal" .. id] then
			-- This has to ask the same things as GoalsOn, or they aren't cached when it needs them: each open objective,
			-- then the whole quest if none of those is on this map. R.WhereOn caches its answer too.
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

-- Chosen puts objectives here that have no place on the shown maps. Hold asks R.Best about them later, a few a frame,
-- because R.Best remembers its last camp for each key and has to be asked every time to keep that up to date. Returns
-- true when none are left.
-- Held: true if there's nothing to do now. That's also so on a flight, since R.Best measures from where you are and the
-- route is rebuilt when you land.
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

-- look.Zones gathers the pins of all zones for a continent's map, for LEGS.budget ms a frame, since there are about twenty
-- zones. They're shown when all are in (pass.zones), and then it returns true.
-- Something near a zone border can be found for both zones. Then the nearer pin is kept, and ZoneJoin adds the actions of
-- the other one.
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

-- Opening the map again without drawing it again
-- Seen notes what the map was drawn for. Stands is true if all of that is still the same when the map is opened again, and
-- nothing asked for a new drawing while it was closed (look.owed). You may have walked, but then only the trail is laid
-- again (look.Moved).
look.seen = {}
-- How many flight points you know. A new one can change the path of a flight.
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
	local zoom = canvas:GetCanvasScale()
	if not zoom or zoom <= 0 or not laid.Sized(layer:GetWidth(), layer:GetHeight()) then return false end
	local grow = Grown(canvas:GetCanvasZoomPercent(), PIN.grow)
	if grow / zoom ~= laid.unit or T.db.pinSize * grow / zoom ~= laid.scale then return false end
	if laid.scale * layer:GetEffectiveScale() / laid.pins:GetEffectiveScale() ~= laid.size then return false end
	return look.Flights() == seen.flights
end
-- True if you moved since the last call, or since Seen.
function look.Moved()
	local seen = look.seen
	local north, west = W.Here()
	if north == seen.north and west == seen.west then return false end
	seen.north, seen.west = north, west
	return true
end

-- Clears everything when another map is shown. Otherwise the last map's pins would stay until their stage runs.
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

-- The first stage: gathers the route's places, the game's marks and the town services.
function look.GatherRoute()
	local run = laid.run
	local from = ns.LapStart()
	look.zoning, run.routeAt = false, false
	if laid.map and laid.map ~= Maps.ShownMap() then look.Clear() end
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
	-- Only on the game's map. ShyMaps shows the services itself.
	if map and not T.asleep and not Wide(map) and Maps.Canvas() == WorldMapFrame then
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
		-- Places on other maps are included, since the numbers count the whole route.
		local places, walk, way = TheWay(PIN.guideFar)
		lap = Lap("world map gathered: the way ahead", lap)
		look.covered = look.covered or {}
		local covered, guided = Covers(way, look.covered), false
		for _, step in ipairs(way) do
			if step.view then guided = true end
			steps[#steps + 1] = step
		end
		run.covered, run.marked, run.guided = covered, marked, guided
		-- Positions past the map's edges are kept too (`true`), so lines still come in from there and go out.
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

-- Gathers the pins off the route: quest givers, turn-ins, objectives, those of a continent's zones, and zones to go to.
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
		if MapKind(map) == Enum.UIMapType.Continent then
			if not pass.zones and not pass.zoning then
				local zCovered = {}
				for k, v in pairs(covered) do zCovered[k] = v end
				pass.zoning = { map = map, at = 1, seen = {}, list = {}, covered = zCovered, marked = marked,
					children = C_Map.GetMapChildrenInfo(map, Enum.UIMapType.Zone) or ns.LEGS.none }
			end
			-- look.zonesAt: the index in `others` to insert them at when they're ready.
			look.zoning, look.zonesAt = not pass.zones and pass or false, #others + 1
			if look.zoning then look.Wake() end
			for _, moved in ipairs(pass.zones or ns.LEGS.none) do others[#others + 1] = moved end
			lap = Lap("world map gathered: the continent's zones", lap)
		end
		-- A guide already says where to go, so don't suggest zones while it leads.
		if T.db.zones ~= "never" and ns.Levelling() and not run.guided then
			local best = Z.Best(PIN.zones)
			-- Your current zone too, if another map is shown.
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

-- Runs look.Choose for the shown map before GatherOthers.
function look.ChooseOthers(from)
	local run = laid.run
	if not (look.draw.gather and shownMap and run.covered) then return end
	local lap = ns.LapStart()
	local done = look.Choose(MapPass(shownMap), shownMap, run.covered, run.marked, nil, from)
	Lap("world map gathered: objectives' camps chosen", lap)
	if not done then look.draw.stage = look.CHOOSE end
end

-- The stages in order. LAY, CHOOSE and OTHERS are the indexes of LayRoute, ChooseOthers and LayOthers. A new size or zoom
-- starts at LAY.
look.STAGES = { look.GatherRoute, look.LayRoute, look.LayLegs, look.ChooseOthers, look.GatherOthers, look.LayOthers,
	look.LayLead, look.LayWalkers, look.LayTrail, look.LayLit }
look.LAY, look.CHOOSE, look.OTHERS = 2, 4, 6

-- Runs stages until the turn is over. Returns true if some are left. The map's OnUpdate runs the next turn.
function look.Turn()
	local draw = look.draw
	if not draw.stage then return false end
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
		-- The memory limit only counts from LayRoute on, so the route's pins are always in the first turn.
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

-- True while the world map isn't completely drawn.
function ns.MapDrawing()
	return (look.draw.stage or look.late or look.zoning) and true or false
end

-- Draws the shown map again, from gathering on. spread: also end a turn after look.MADE KB, for when the map opens or
-- changes, since a zone's first drawing makes the most garbage.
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

-- Shows a search result on the world map until you click the note or a pin: its places are lit and the note names it. Opens
-- the map at the nearest place. Returns false if there are no places.
--   places   { { map, x, y }, ... }
--   exact    the places are single spots, not areas
--   ground   its spawns as D.Ground returns them, or nil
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

-- For quests in the map's quest log (LogRows.lua). stop: the quest as a stop, with `key` and `log` set.
--   ns.LightQuest(stop)   lights the area of the quest under the mouse. nil when the mouse has left.
--   ns.KeepQuest(stop)    keeps a clicked quest lit until you click the note or a pin. nil lets go of it, but not of
--                         anything else that's lit.
--   ns.KeptQuest()        the key of the quest kept lit, or nil
function ns.LightQuest(stop)
	-- If this quest is the one kept lit, use that same table, so it isn't lit twice.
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

-- The search result or quest kept lit on the map, or nil.
function ns.FoundShown() return found end

function ns.KeptQuest()
	return found and found.log and found.key or nil
end

-- Lights the area of the objective under the mouse on the card. nil when the mouse has left.
function ns.LightObjective(id, index)
	local entry = id and L.entries[id]
	if not entry then return ns.LightQuest(nil) end
	ns.LightQuest({ log = id, kind = "goal", key = "objective" .. id .. ":" .. index, objective = index,
		actions = { { kind = "goal", id = id, title = entry.title, level = entry.level } } })
end

-- The hover for lit areas, spawns and lines
-- None of these get mouse events, so both maps look for what's under the mouse ten times a second.
--   anchor          the frame the hover is shown for
--   shown, on       true while our hover is up, and for which map, "map" or "mini"
--   map, mini       seconds since each map last looked
--   said, saidN     the values the hover was made from, and how many. next: the table for the next one.
--   overMini        the mouse is over the minimap
--   LOOK            seconds the maps' OnUpdates run after the mouse moves, enough for one more look
--   mapX, miniX...  the mouse and map at the last look, to skip one if nothing changed. mapDirty and miniDirty: look
--                   again anyway. mapBlocked and miniBlocked: a frame was in the way, and may go without the mouse
--                   moving.
local lit = { map = 0, mini = 0, said = {}, next = {}, saidN = 0, LOOK = 0.15 }

-- Shows the hover for what's under the mouse on one map, or hides the one that map showed if there's nothing.
--   on      "map" or "mini"
--   hits    the areas there, from Ground.Under
--   line    or a line's key, from LEGS.Hit
--   spawn   or a spawn, from Ground.SpawnAt
local function SayGround(on, hits, line, spawn)
	local Hover = Shy.Hover
	if lit.shown and Hover.Owner() ~= lit.anchor then lit.shown = nil end
	local sig, n = lit.next, 0
	if hits or line or spawn then
		n, sig[1] = 1, on
		if spawn then
			sig[2], sig[3], sig[4], sig[5], sig[6], n = "spawn", spawn.thing, #spawn.whats, spawn.north, spawn.west, 6
		elseif line then
			sig[2], sig[3], sig[4], n = "line", line, (ns.LEGS.End(line)), 4
		else
			-- The rows are new tables after the route is rebuilt, so the hover is then made again.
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

-- True ten times a second.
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
	-- bare: the mouse is on the map itself, not on a pin. The game also has frames as big as the canvas, for its quest
	-- areas and zone highlights, and those count as the map. IsForbidden comes first, because calling anything else on a
	-- forbidden frame is an error. GetMouseFoci comes last in its line, since it makes a new table every time.
	local line, spawn
	local focus = ns.CardHover and not over.pin and overMap and GetMouseFoci()[1]
	local bare = focus and (focus == container
		or (not focus:IsForbidden() and focus:GetParent() == Maps.Canvas():GetCanvas() and focus:GetWidth() >= layer:GetWidth() * 0.9))
	lit.mapBlocked = focus and not bare or false
	-- A spawn comes before a line, and a line before an area.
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
	lit.miniBlocked = focus and focus ~= Minimap or false
	if focus == Minimap then
		local scale, radius = Minimap:GetEffectiveScale(), Minimap:GetWidth() / 2
		local middleX, middleY = Minimap:GetCenter()
		if middleX and radius > 0 then
			-- From the minimap's middle, as fractions of its radius.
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
	-- Lines and lit areas are below every pin on the map, the game's too. Shy.Maps moves both layers between the game's
	-- map and ShyMaps.
	layer = Maps.LineLayer(0)
	-- This one doesn't zoom. See laid.Hang.
	laid.pins = Maps.PinLayer(0)
	ns.pinLayer = laid.pins
	mapPins = Pool(laid.pins, PIN.mapSize, false)
	laid.pools = { mapPins, servicePins }
	if Ground then Ground.SetupMap(layer) end
	askLayer = CreateFrame("Frame", nil, layer)
	askLayer:SetAllPoints()
	askLayer:SetFrameLevel(layer:GetFrameLevel())
	askLayer:SetAlpha(0)
	youPen = Pen(layer, "TOPLEFT", layer, true, true)
	youPen.link = Pen(layer, "TOPLEFT", layer, true, true)
	askPen = Pen(askLayer, "TOPLEFT", layer, true)
	-- For look.Clear.
	look.PENS = { youPen, youPen.link }
	-- Draws the map after it was opened or changed, or only the trail and the lit areas if the rest is still right
	-- (look.Stands). told: true if the shown map changed. It's also the layer's OnShow, and then `told` is the layer.
	local function Back(told)
		-- Opening the map calls this for the map and again for OnShow. Don't start over the second time.
		if told ~= true and look.draw.full and look.draw.stage and shownMap == Maps.ShownMap() then return end
		if not look.Stands() then
			DrawMap((told == true or Maps.Canvas() ~= WorldMapFrame) and laid.map ~= Maps.ShownMap())
			return
		end
		if not look.late then LightMap() end
		if look.Moved() or ((you.to or you.aloft or ns.Trailless()) and not you.Still()) then LayYou() end
	end
	-- why: "map" for another map, "use" when ShyMaps takes the map over or gives it back, "scale" or "size".
	Maps.OnMap(function(why)
		-- While the map is closed, note that it has to be drawn, and stop a drawing for the map before this one.
		if not layer:IsVisible() then
			look.owed = true
			if why == "map" or why == "use" then look.draw.stage, look.draw.full = false, false end
			return
		end
		if why == "scale" then LayMap(true) elseif why == "size" then LayMap() elseif why == "map" then Back(true) else DrawMap() end
		-- Zooming out can bring more town services into view before the zoom rests.
		if why == "scale" and (#services > 0 or next(servicePins.at)) then PanServices() end
	end)
	Maps.OnPan(function()
		if layer:IsVisible() and (#services > 0 or next(servicePins.at)) then PanServices() end
	end)
	layer:SetScript("OnShow", Back)
	-- The layer gets its size a moment after the map opens. This also runs in every frame of a zoom with the same size, and
	-- then the map mustn't be laid.
	layer:SetScript("OnSizeChanged", function(_, width, height)
		if not laid.Sized(width or layer:GetWidth(), height or layer:GetHeight()) then LayMap() end
	end)
	local since = 0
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
	-- The open map's OnUpdate. It returns true while there's something left to do. Otherwise it stops until look.Wake, or
	-- until you move.
	look.driver = Shy.Driver(layer, "frame: map layer", function(elapsed)
		GroundOnMap(elapsed)
		local LEGS = ns.LEGS
		local zoning = look.zoning
		-- One of these a frame. While a zoom is going on (LEGS.relay), all the others wait.
		if LEGS.relay then
			if GetTime() >= LEGS.relay then
				local unzoomed = look.Unzoomed()
				LEGS.relay = nil
				if not unzoomed then LayMap() end
			end
		elseif look.draw.stage then
			look.Turn()
		elseif look.late then
			look.late, look.litOn = false, shownMap
			LightMap()
		elseif zoning then
			-- Another map is shown, or the route was rebuilt.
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
			-- Keeps this running for one more check after you stop, so the trail ends up right.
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
	-- After landing you may stand still, and then nothing else would wake it.
	ns.OnFlight(function() look.driver:Wake() end)
	if Shy.Hover then
		Shy.Hover.OnCursor(function()
			look.driver:Wake(lit.LOOK)
		end, function() return look.open and layer:IsVisible() end)
	end
end

-- Starts the map's OnUpdate again, for at least `seconds`.
function look.Wake(seconds)
	if look.driver then look.driver:Wake(seconds) end
end

-- True if the world map has our pin for your corpse. ShyMaps then draws none.
function T:MarksBody()
	return laid.body == true and layer ~= nil and layer:IsVisible()
end

-- Minimap
-- The pins, the trail and the walkers' paths are placed on a "plate", a frame that slides as you walk, so they needn't
-- move one by one. They're only laid again when the plate is made again, after a zoom, a turn or a long walk, or when
-- something they show changes. Each frame moves only the plate, the start of the trail, and the leading pin if it waits at
-- the minimap's edge. A mask cuts lines off at the edge.
-- The plate is the lit areas' one, or miniAt's if nothing is lit (miniAt.Carry).

local miniPins, miniDriver
local miniYou                    -- the trail's pen
local miniHeading                -- the leading pin
local walkPen                    -- the pen for walkers' paths
local miniWalks = {}             -- the paths on this continent: { north = {}, west = {}, lit, color }
local miniView                   -- the minimap's range in yards when its pins were last chosen

-- The stop the minimap's trail leads to, or nil.
function ns.TrailTo()
	return miniHeading and miniHeading.stop or nil
end
local miniScale, miniGrow = 1, 1 -- the pins' scale, and the part of it that comes from the minimap's zoom (PIN.miniGrow)
-- The minimap's state. stale: its pins were chosen again and have to be placed.
local miniAt = { stale = true }
-- For Grouped. a: a pin's size in yards at this zoom.
miniAt.grouping = { lits = {}, entries = {}, n = 0 }
--   others      the pins off the route, from DrawMini. They stay until the new ones are ready.
--   othersOn    the map they're for
--   choosing    the map's pass (MapPass) while look.Choose works on the next ones, a few quests a frame, or false
--   owed        choosing is done, so DrawMini runs again in the next frame
--   pins        how many pins the minimap has
miniAt.others, miniAt.choosing, miniAt.othersOn, miniAt.owed, miniAt.pins = {}, false, false, false, 0
-- What the lit areas were last chosen from, for LightMini. told: goes up each time the pins are chosen.
miniAt.lit = { told = 0 }
-- How many pins and line pieces to create ahead of time, so opening a map doesn't stutter. It starts `wait` seconds after
-- login and makes `each` a frame, out of combat. See SetupMini.
miniAt.MADE = { pins = 24, mapPins = 36, trail = 36, walks = 16, leg = 24, each = 2, wait = 5 }
-- Has whichever map's OnUpdate runs next call ns.OTHERS.Hold.
function ns.OTHERS.Due()
	look.Wake()
	miniAt.Wake()
end
function miniAt.Near(a, b)
	return a.stop.continent == b.stop.continent
		and W.Between(a.stop.north, a.stop.west, b.stop.north, b.stop.west) < (a.kind == "goal" and PIN.same or miniAt.grouping.a)
end
-- Tables DrawMini uses again each time. picked: the stop of the pin you clicked, if the minimap has a pin for it.
miniAt.walkers, miniAt.list, miniAt.walks, miniAt.picked = {}, {}, {}, false
-- Takes the next minimap pin and sets it up for `stop`. PlaceMiniPins places it.
-- pin.rim is how far from the pin's middle a line to it ends: 0 for a numbered pin and your corpse.
function miniAt.Pin(stop, kind, lit, count)
	Walkers(stop, lit, miniAt.walkers)
	local pin = miniPins:Next()
	-- The corpse's pin has to hide the game's gravestone, so it can be larger than the rest (miniAt.Cover).
	local body = stop.tone == "body"
	local sized = body and math.max(miniScale, miniAt.Cover()) or miniScale
	local drawn = kind == "goal" and stop.mark == "buy" and "buy" or kind
	local tone, mood, letter, under = ns.StopTone(stop), ns.StopMood(stop), ns.StopLetter(stop, kind), ns.Beneath(stop)
	-- place: the town service this step is at. The service's icon is left out, since the badge shows it.
	local sign, signTone, subject, place
	if kind == "step" and count then sign, signTone, subject, place = ns.StopBadge(stop) end
	local held = Holds(stop, picked)
	lit = lit and true or false
	-- Don't draw a pin again if it already looks right. A pin that was put back in the pool has no stop.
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
	-- So PlaceMiniPins shows, fades and places it again.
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
-- Only the first part of the trail is laid, long enough that its end is never seen on the minimap. AHEAD and AGAIN are in
-- "reaches", the distance from the minimap's middle to its furthest corner.
--   AHEAD       how much trail is laid, measured along the way. If its end would still be within AGAIN reaches of you, as
--               on a way that doubles back, it's made longer.
--   AGAIN       once less than this is left ahead of you, the trail is laid again
--   KEEP        yards you can walk before miniAt's plate is made again. The areas' plate is up to Ground.lua.
--   GLIDING     the leading pin has finished gliding when it's this many units from its place
--   WAY_ASKS    times a second W.Way is called again, in miniAt.Beat
--   WAY_WAITS   the same while the first way to a stop is still being worked out
miniAt.AHEAD, miniAt.AGAIN, miniAt.KEEP, miniAt.GLIDING, miniAt.WAY_ASKS = 2, 1.1, 250, 0.1, 5
miniAt.WAY_WAITS = 10
-- PlaceMiniPins works out how far you can walk before a pin has to be shown, hidden or faded. This is the part of that
-- distance you walk before it checks the pins again.
miniAt.SLACK = 0.98
-- Nothing on the minimap moves until you've moved half a screen pixel. STILL is that distance squared. A frame of
-- walking is only a few hundredths of a pixel. per: screen pixels in one minimap unit, read in miniAt.Beat.
miniAt.STILL, miniAt.per = 0.25, false
-- The game's player arrow, which the trail starts on (Shy.Maps.ARROW). x, y: where it points, from miniAt.Face.
-- scale: the game's Icon Scale setting. The trail's pen reads this same table.
miniAt.arrow = { scale = 1, facing = false }

-- Your corpse on the minimap, while you're a ghost
-- The game draws marks here that an addon can't move or hide. Near your corpse it's a gravestone on the spot.
-- Further away it's a red arrow toward it, near the minimap's edge. Our skull pin covers the gravestone (miniAt.Cover).
-- It shows once your corpse is far enough inside the minimap to stay clear of the red arrow (miniAt.Ring), and never waits
-- at the edge like other leading pins. Sizes are in minimap units.
--   BODY_RING   how far out the middle of the red arrow is, as a fraction of the minimap's radius
--   ARROW_IN    from the red arrow's middle to the end of its tail and shadow
--   SEAM        the gap kept between the skull and the red arrow
--   HOLD        the skull appears this much further in than where it hides, as a fraction of the radius, so it
--               doesn't flicker
--   TOUCH       how far the trail goes in under the skull, so there's no gap between them
miniAt.BODY_RING, miniAt.ARROW_IN, miniAt.SEAM, miniAt.HOLD, miniAt.TOUCH = 0.875, 11, 3, 0.03, 1
-- Returns true if the skull should show or false if your corpse is too far, and miniAt.Ring's answer. nil if this isn't
-- the corpse's pin.
--   shown      whether the skull is showing now
--   sin, cos   the minimap's rotation
function miniAt.Body(pin, shown, continent, north, west, reach, radius, sin, cos)
	local stop = pin and pin.stop
	if not (stop and stop.tone == "body" and stop.north and stop.continent == continent) then return nil end
	local east, up = west - stop.west, stop.north - north
	local far = math.sqrt(east * east + up * up)
	local dx, dy = 0, 1
	if far > 0 then dx, dy = (east * cos + up * sin) / far, (up * cos - east * sin) / far end
	local ring = miniAt.Ring(pin, radius, dx, dy)
	return far / reach <= (shown and ring or ring - miniAt.HOLD), ring
end
-- The minimap's Icon Scale from Edit Mode, 1 for 100%. The game's gravestone and arrows use it.
function miniAt.Icons()
	local cluster, setting = MinimapCluster, Enum.EditModeMinimapSetting
	if cluster and setting and cluster.GetSettingValue and cluster.HasSetting and cluster:HasSetting(setting.IconScale) then
		local percent = cluster:GetSettingValue(setting.IconScale)
		if type(percent) == "number" and percent > 0 then return percent / 100 end
	end
	return 1
end
-- The smallest scale at which the skull still hides the game's gravestone.
function miniAt.Cover()
	return Maps.BODY.stone * miniAt.Icons() / (PIN.miniSize * ns.BODY_SIDE)
end
-- Half the skull's size, in minimap units.
function miniAt.Skull(pin)
	return PIN.miniSize * ns.BODY_SIDE * Maps.BODY.half * pin.sized
end
-- From the skull's middle to its outline toward (dx, dy), a direction of length 1 with y up.
function miniAt.SkullToward(pin, dx, dy)
	return PIN.miniSize * ns.BODY_SIDE * Maps.BodyReach(dx, dy) * pin.sized
end
-- True for the corpse's stop once you're alive again. The route keeps it until it's rebuilt, so the minimap skips it.
function miniAt.Past(stop)
	local death = ns.Death
	return stop ~= nil and stop.tone == "body" and death ~= nil and death.Leads ~= nil and not death.Leads()
end
-- How far out the skull can be, as a fraction of the minimap's radius, and still be SEAM away from the game's red arrow.
-- (dx, dy): the direction of your corpse on the minimap.
function miniAt.Ring(pin, radius, dx, dy)
	local arrow = miniAt.ARROW_IN * miniAt.arrow.scale + miniAt.SEAM
	return math.max(0, miniAt.BODY_RING - (arrow + miniAt.SkullToward(pin, dx, dy)) / radius)
end
-- laid: what the trail was last laid from, for miniAt.Stands. lays: how many times it was laid. walked: the same as laid,
-- for the walkers' paths.
miniAt.laid, miniAt.lays, miniAt.walked = {}, 0, { n = 0 }

-- From the minimap's middle to its furthest corner, in minimap units.
function miniAt.Reach(radius, square)
	return radius * Maps.RIM * (square and math.sqrt(2) or 1)
end
-- view: filled by Shy.Maps.Mini. own: the shot of miniAt's plate.
miniAt.view, miniAt.own = {}, { gen = 0 }

-- A "shot" is where, how far zoomed and how turned the minimap was when a plate was made. gen goes up with every new one.
-- This returns a place's x and y on the plate, from its middle, in minimap units with y up.
function miniAt.On(shot, north, west)
	local east, up = -(west - shot.west) / shot.reach, (north - shot.north) / shot.reach
	return (east * shot.cos + up * shot.sin) * shot.radius, (-east * shot.sin + up * shot.cos) * shot.radius
end

-- Slides the plate to where you are and returns its shot and the plate. v: the minimap now, from Shy.Maps.Mini.
-- If Ground.lua has a shot it's used here too, so the pins and the lit areas move together. The plate still has to be a
-- frame of this file's: a region only moves with the frame it's anchored to if both are in the same frame tree.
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

-- Fits the mask that fades the lines out at the minimap's edge.
function miniAt.Mask(radius, square)
	Maps.RimMask(miniAt.mask, radius, square)
end

-- Places a pin on `parent` at (x, y), in the pin's scale, unless it's already there.
function miniAt.Hold(pin, parent, x, y)
	if pin.hold ~= parent or math.abs(pin.hx - x) > 0.01 or math.abs(pin.hy - y) > 0.01 then
		pin.hold, pin.hx, pin.hy = parent, x, y
		pin:SetPoint("CENTER", parent, "CENTER", x, y)
	end
end

-- The smoothed way the trail follows.
local miniPath = { north = {}, west = {} }
-- For miniAt.Add. count: points so far. left: how much trail may still be added. px, py: you. sight: the squared distance
-- from you within which the trail's end could be seen.
miniAt.adding = { count = 0, left = 0, px = 0, py = 0, sight = 0 }
-- Adds the trail's next point. Returns true if the trail ends here because it's long enough. The last stretch is then cut,
-- and leadX, leadY is the point it was heading for.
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
			-- You could see the end there, so keep going.
			cut = false
		elseif left <= 0 then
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
-- Works out the trail's points on the plate (xs, ys) from you at (north, west) to the leading pin `to`, and returns how
-- many there are. It's a straight line if no way over the ground is known.
-- It begins at the corner of the way behind you, not at you, so laying it again a few steps later gives the same points
-- and the lines needn't change. Shy.Maps.Start hides the part behind you.
-- Sets these on miniAt:
--   way, wayAt, wayTo, wayFoot   ns.TrailWay's answers and the stop they're for
--   short                        the trail ends before the stop
--   wayCut                       it ends early because the way does, not because of AHEAD
--   onward                       the point of miniPath the trail's second point is, for miniAt.Toward
--   sits, sat                    sits[i - onward + 1] is the trail point for point i of miniPath, up to i = sat
--   leadX, leadY                 where the last stretch was heading if it was cut
function miniAt.Trail(to, shot, north, west)
	local stop = to.stop
	local way, at, foot
	if stop.north then way, at, foot = ns.TrailWay(stop) end
	miniAt.way, miniAt.wayAt, miniAt.wayTo, miniAt.wayFoot = way, at, stop, foot
	miniAt.short, miniAt.wayCut = false, false
	miniAt.onward, miniAt.leadX, miniAt.leadY = nil, nil, nil
	-- No straight line while the way is still being worked out, since it could go through a mountain. The same if you're
	-- already at the foot of a stop that has no known way up.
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
	-- The length is measured from you, so the part behind you is added to it.
	local adding, Add = miniAt.adding, miniAt.Add
	adding.count, adding.px, adding.py = 1, px, py
	adding.left = miniAt.AHEAD * miniAt.Reach(shot.radius, shot.square)
	if behind then adding.left = adding.left + math.sqrt((xs[1] - px) ^ 2 + (ys[1] - py) ^ 2) end
	adding.sight = (miniAt.AGAIN * miniAt.Reach(shot.radius, shot.square)) ^ 2
	local short = false
	if way then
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
		-- The way is only the first part of a longer one (cut), or it ends at the foot of a stop with no known way up.
		if way.cut or foot then
			short, miniAt.wayCut = true, true
		elseif not short then
			-- The way can end a little before the stop, on the nearest known ground. Draw the rest up to the pin.
			local x, y = miniAt.On(shot, stop.north, stop.west)
			short = Add(x, y, path.depth[path.n], path.fall[path.n], path.water[path.n])
		end
	else
		local x, y = miniAt.On(shot, stop.north, stop.west)
		short = Add(x, y, 0, 0, 0)
	end
	-- You're on the level the way starts on.
	if not behind then depth[1] = depth[2] or 0 end
	miniAt.short = short
	local tail = short and 0 or to.rim
	-- If the skull shows, end the trail just inside its outline.
	if not short and stop.tone == "body" and miniAt.skull then
		local count = adding.count
		local dx, dy = xs[count - 1] - xs[count], ys[count - 1] - ys[count]
		local long = math.sqrt(dx * dx + dy * dy)
		if long > 0 then tail = math.max(0, miniAt.SkullToward(to, dx / long, dy / long) - miniAt.TOUCH) end
	end
	-- Nothing is cut from the start. That would shift the points sits counts, and Shy.Maps.Start sets the start anyway.
	return Trim(adding.count, 0, tail)
end

-- The trail point you're walking toward, for Shy.Maps.Start, or nil if not known. It comes from ShyWay's `at`. Without
-- it, Shy.Maps.Start looks one stretch at a time and would lead you back round a bend you cut across.
miniAt.sits = {}
function miniAt.Toward(north, west)
	local way, at, first = miniAt.way, miniAt.wayAt, miniAt.onward
	local path = miniYou.trail
	if not (way and first and path and type(at) == "number" and miniPath.way == way) then return nil end
	local ahead = Onward(miniPath, at, north, west)
	if ahead < first then return nil end
	-- The last point if you're walking toward a part that isn't laid.
	local given = ahead <= miniAt.sat and miniAt.sits[ahead - first + 1]
	return given and given <= path.fed and path.of[given] or path.n
end

-- The unit for line widths on the minimap. It grows as you zoom in. On a minimap scaled below the UI's scale it's made
-- larger to match, because a line only a pixel or two wide looks jagged.
function ns.MiniUnit()
	return LEG.miniLine * miniGrow * math.max(1, UIParent:GetEffectiveScale() / Minimap:GetEffectiveScale())
end
-- Draws the trail to the leading pin `to`, and notes in miniAt.laid what it was drawn from. No trail while you're carried,
-- on an escort (ns.Trailless), or already in the stop's area (ns.Home).
local function LayMiniLines(to, shot, plate, north, west)
	local unit = ns.MiniUnit()
	Begin(miniYou, unit)
	miniYou.anchor = plate
	-- The longest the link from you to the trail can be. Long enough to leave the minimap.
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

-- True if the trail on the minimap is still right, so it needn't be laid again. Usually it is after the route is rebuilt.
-- Only the start then moves with you. The new stop table replaces the old one in miniAt.wayTo.
-- A straight trail, drawn when no way is known, is only right while you haven't moved.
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

-- Where the leading pin waits at the minimap's edge, as fractions of its radius: where the trail leaves the minimap, or
-- toward the trail's end if it doesn't. Without a trail it's toward (fx, fy). (px, py): you on the plate.
-- It looks along the trail for the first point outside. miniAt.rim remembers which that was, so the next frame starts
-- there and not at your feet:
--   at      the point the trail left by
--   x, y    where you were then
--   room    how far you can walk from there with every point before `at` still inside
--   lays    the miniAt.lays this is for
-- If you're off the trail, a link leads from you to the trail (toX, toY). The link is looked at first, and nothing is
-- remembered.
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
				-- The trail starts outside the minimap, so nothing can be remembered.
				rim.room = 0
			end
		end
	end
	local out = square and math.max(math.abs(x), math.abs(y)) or math.sqrt(x * x + y * y)
	if out > 0 then x, y = x * PIN.edge / out, y * PIN.edge / out end
	return x, y
end

-- Places the leading pin at the minimap's edge. It glides to its place, because a newly found way can move the point where
-- the trail leaves the minimap, and the pin would jump around.
function miniAt.Wait(pin, px, py, radius, square, scale)
	local stop = pin.stop
	scale = pin.sized or scale
	local x, y = miniAt.Rim(pin.fx, pin.fy, px, py, radius, square)
	local now = GetTime()
	if pin.glided == stop and pin.glidedFor == R.built and pin.gx then
		local share = math.min(1, (now - pin.glidedAt) / LEG.glide)
		local tx, ty = x, y
		x, y = pin.gx + (tx - pin.gx) * share, pin.gy + (ty - pin.gy) * share
		-- Keeps the OnUpdate running until it's there, even if you stand still.
		if math.max(math.abs(x - tx), math.abs(y - ty)) * radius > miniAt.GLIDING then miniAt.gliding = true end
	end
	pin.glided, pin.glidedFor, pin.glidedAt, pin.gx, pin.gy = stop, R.built, now, x, y
	pin.fx, pin.fy = x, y
	miniAt.Hold(pin, Minimap, x * radius / scale, y * radius / scale)
end

-- A walker's path on the minimap is a row of small square dots, one texture each. DOT_EVERY and DOT_SIZE are in line units
-- (ns.MiniUnit).
miniAt.DOT_EVERY, miniAt.DOT_SIZE = 7, 3
miniAt.stretches = setmetatable({}, { __mode = "k" })   -- each path's points in world yards, from DrawMini
miniAt.walkDots = { used = 0, shown = 0 }
-- Dots from (ax, ay) to (bx, by). miniAt.dotAt is the length of the path so far, so the spacing goes on evenly from one
-- piece to the next.
function miniAt.Dots(ax, ay, bx, by, alpha, color)
	local dx, dy = bx - ax, by - ay
	local length = math.sqrt(dx * dx + dy * dy)
	if not (length > 0) then return end
	local unit = walkPen.unit or 1
	local step, size = miniAt.DOT_EVERY * unit, miniAt.DOT_SIZE * unit
	if not (step > 0) then return end
	local pool = miniAt.walkDots
	local r, g, b
	if color then r, g, b = color[1], color[2], color[3] else r, g, b = Maps.TrailColor() end
	local start = miniAt.dotAt or 0
	local s = (step - start % step) % step
	-- At most 400 dots a piece.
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
-- Draws the walkers' paths, unless they're the same as in miniAt.walked. Without a shot it removes them.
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
	-- Paths without a color use the trail's, which may have changed.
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
	local pool = miniAt.walkDots
	for i = pool.used + 1, pool.shown do pool[i]:Hide() end
	pool.shown = pool.used
end

-- Reads what needn't be read every frame: the minimap's settings and shape, whether you're in the stop's area, and the way
-- to it. The way has to be asked for, because ShyWay doesn't report a new one. Runs WAY_ASKS times a second, or
-- WAY_WAITS times while the first way is being worked out.
function miniAt.Beat(now, carried)
	miniAt.turns = C_CVar.GetCVarBool("rotateMinimap") and true or false
	miniAt.square = Shy.MinimapShape() == "SQUARE"
	miniAt.per = UI.Per(Minimap) or false
	-- Clearing `facing` makes miniAt.Face report a change, so the trail's start is placed for the arrow's new size.
	local arrow, icons = miniAt.arrow, miniAt.Icons()
	if icons ~= arrow.scale then arrow.scale, arrow.facing = icons, false end
	-- No trail once you're in the stop's area.
	local home = ns.Home(miniHeading and miniHeading.stop)
	if home ~= miniAt.home or carried ~= miniAt.carried then miniAt.home, miniAt.carried, miniAt.stale = home, carried, true end
	if home then miniAt.way, miniAt.wayAt, miniAt.wayTo = nil, nil, nil end
	local every = 1 / miniAt.WAY_ASKS
	local trailTo = miniAt.wayTo
	if not home and not miniAt.stale and trailTo and miniHeading and miniHeading.stop == trailTo and trailTo.north then
		local waiting = miniAt.wayAt == "working"
		if waiting then every = 1 / miniAt.WAY_WAITS end
		local way, at = ns.TrailWay(trailTo, 0)
		-- Lay the trail again for a new way, in the next frame since both are a lot of work for one. If only `at` changed,
		-- the trail is still right.
		if way ~= miniAt.way or (waiting and at ~= "working") then
			miniAt.late = true
		elseif type(at) == "number" then
			miniAt.wayAt = at
		end
	end
	miniAt.beatAt = now + every
end

-- True if the minimap has something left to do even if you stand still. Otherwise its OnUpdate stops until miniAt.Wake.
function miniAt.Busy()
	return miniAt.late or miniAt.gliding or (Ground ~= nil and not Ground.MiniRests())
end
function miniAt.Wake(seconds)
	if miniAt.driver then miniAt.driver:Wake(seconds) end
end
-- true: you started to walk or turn. false: you stopped walking. A loading screen stops you without another event.
miniAt.MOVES = { PLAYER_STARTED_MOVING = true, PLAYER_STOPPED_MOVING = false, PLAYER_ENTERING_WORLD = false,
	PLAYER_STARTED_TURNING = true, PLAYER_STARTED_LOOKING = true }
-- True if the minimap may look different in this frame because you moved or turned. Turning only matters if the minimap
-- rotates, or if a trail starts on your arrow (miniAt.faces). On a flight or a fall only your position tells.
function miniAt.Going()
	if not Shy.Moving() then return false end
	if miniAt.walking or miniAt.turns or miniAt.faces then return true end
	local north, west = W.Here()
	local moved = north ~= miniAt.wentNorth or west ~= miniAt.wentWest
	miniAt.wentNorth, miniAt.wentWest = north, west
	return moved
end

-- Sets where your arrow points (miniAt.arrow.x, y) and returns true if that changed. It's always up on a rotating
-- minimap. facing: from GetPlayerFacing, or nil if it gave nothing usable. Then there's no direction.
function miniAt.Face(facing)
	local arrow = miniAt.arrow
	local now = miniAt.turns and 0 or facing
	if now == arrow.facing then return false end
	arrow.facing = now
	if now then arrow.x, arrow.y = -math.sin(now), math.cos(now) else arrow.x, arrow.y = nil, nil end
	return true
end
-- Places only the trail's start again, for when you turned without moving.
function miniAt.Restart(north, west)
	if miniAt.startX then Maps.Start(miniYou, miniAt.startX, miniAt.startY, LEG.miniYou, miniAt.Toward(north, west)) end
end

-- Places everything on the minimap. Runs in the minimap's OnUpdate, so it stops as early as it can.
local function PlaceMiniPins()
	local reach = C_Minimap.GetViewRadius()
	local radius = miniAt.radius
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
		-- Your position isn't known here. Moving wakes the OnUpdate again.
		return false
	end
	local clocks = miniAt.clocks
	-- After a zoom, other pins may be close enough to merge. Choose them now, and lay the areas and the trail next frame.
	if reach ~= miniView then
		local from = debugprofilestop()
		ChooseMini("zoom")
		clocks.zoom:Lap(debugprofilestop() - from)
		if miniAt.lightLater then miniAt.Wake() end
		return true
	end
	local now = GetTime()
	local moved = north ~= miniAt.north or west ~= miniAt.west
	-- For less than half a pixel (miniAt.STILL), go on using the old position. Anything placed in this frame for another
	-- reason then still matches what was placed before.
	if moved and miniAt.north and miniAt.per and continent == miniAt.view.continent then
		local dn, dw, k = north - miniAt.north, west - miniAt.west, radius * miniAt.per / reach
		if (dn * dn + dw * dw) * k * k < miniAt.STILL then moved, north, west = false, miniAt.north, miniAt.west end
	end
	-- The last Beat found a new way.
	if miniAt.late then miniAt.late, miniAt.stale = nil, true end
	local carried = ns.Trailless() and true or false
	local beat = miniAt.stale or carried ~= miniAt.carried or now >= (miniAt.beatAt or 0)
	if beat then
		local from = debugprofilestop()
		miniAt.Beat(now, carried)
		clocks.beat:Lap(debugprofilestop() - from)
	end
	local home, square = miniAt.home, miniAt.square
	-- GetPlayerFacing can return nil or a secret value in an instance.
	local faces = GetPlayerFacing()
	if issecretvalue(faces) then faces = nil end
	local facing = miniAt.turns and faces or 0
	local faced = miniAt.Face(faces)
	local v = miniAt.view
	-- Nothing changed since the last frame, or only the way your arrow points.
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
	-- The same check again, now that it's known whether the plate was made again.
	if not (drawn or miniAt.stale or miniAt.gliding or moved) then
		if faced then miniAt.Restart(north, west) end
		return miniAt.Busy()
	end
	miniAt.north, miniAt.west = north, west
	if moved then lit.miniDirty = true end
	-- The trail's end depends on whether the skull shows, so it's laid again when that changes.
	local skull, ring = miniAt.Body(miniHeading, miniAt.skull, continent, north, west, reach, radius, sin, cos)
	local turned = skull ~= miniAt.skull
	miniAt.skull = skull
	miniAt.Mask(radius, square)
	local px, py = miniAt.On(shot, north, west)
	-- SetPoint's offsets are in the pin's scale.
	local scale = miniScale
	-- Pins on the minimap show where they are, even if they overlap. Off the minimap only the leading pin shows, waiting at
	-- the edge (the waiter).
	-- The pins move with the plate, so they're only checked again once you've walked `room` from (roomX, roomY), in minimap
	-- units. That's how far it is until one of them would appear, disappear or start to fade.
	local waiter, room = miniAt.waiter, miniAt.room
	if drawn or miniAt.stale or turned or not room or (px - miniAt.roomX) ^ 2 + (py - miniAt.roomY) ^ 2 >= room * room then
		waiter, room = nil, math.huge
		for _, pin in ipairs(miniPins) do
			local stop = pin.stop
			if stop then
				-- No pin for the area you're standing in.
				local here = stop.continent == continent and not pin.inside and not (home and pin == miniHeading)
				local x, y, out = 0, 0, 0
				if here then
					-- lx, ly, out: from you, as fractions of the minimap's radius.
					x, y = miniAt.On(shot, stop.north, stop.west)
					local lx, ly = (x - px) / radius, (y - py) / radius
					out = square and math.max(math.abs(lx), math.abs(ly)) or math.sqrt(lx * lx + ly * ly)
					pin.fx, pin.fy = lx, ly
				end
				-- pin.on stays true while the skull is hidden, so there's still a trail to your corpse.
				local body = skull ~= nil and pin == miniHeading
				local waiting = not body and out >= PIN.edge
				local shown = here and (not waiting or pin.next)
				if body then shown = here and skull end
				pin.on, pin.near = body and here or shown, here and not waiting
				local far, touch
				if here then
					local spare = math.abs(out - PIN.edge)
					if body then
						-- The skull changes where it appears or hides, and where it meets your arrow.
						far = math.sqrt(pin.fx * pin.fx + pin.fy * pin.fy)
						spare = math.abs(far - (skull and ring or ring - miniAt.HOLD))
						if skull then
							touch = (Maps.ARROW.tip * miniAt.arrow.scale + miniAt.Skull(pin)) / radius
							-- It fades from where it touches the arrow (touch) to where it's invisible (gone).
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
					-- Pins fade near the middle, so you can see your arrow. The skull waits until it touches the arrow, or the
					-- gravestone would show through.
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
		-- The direction from you now. miniAt.Wait needs it if there's no trail.
		local x, y = miniAt.On(shot, waiter.stop.north, waiter.stop.west)
		waiter.fx, waiter.fy = (x - px) / radius, (y - py) / radius
	end
	-- Lay the trail again only if it has to change. Otherwise Shy.Maps.Start moves its start to you.
	local to = miniHeading
	local relay = drawn or turned or (to and to.on or false) ~= miniAt.trailOn
	if miniAt.stale and not relay then relay = not miniAt.Stands(to, shot, north, west) end
	if not relay then
		Maps.Start(miniYou, px, py, LEG.miniYou, miniAt.Toward(north, west))
		miniAt.startX, miniAt.startY = px, py
		-- Too little trail is left ahead of you (miniAt.AGAIN). path.walked is how far along it you are.
		local path = miniYou.trail
		if miniAt.short and path and path.n > 1 then
			local reach = miniAt.Reach(radius, square)
			relay = path.along[path.n] - (path.walked or 0) < miniAt.AGAIN * reach
			-- Or its end is in view, because the way doubles back. If the way itself ends there, laying it again wouldn't help.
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
	if drawn or not miniAt.walksLaid then
		miniAt.walksLaid = true
		LayMiniWalks(shot, plate)
	end
	miniAt.stale, miniAt.shot, miniAt.gen, miniAt.gliding = false, shot, shot.gen, false
	-- With a trail on screen, turning matters too (miniAt.Going).
	miniAt.faces = miniYou.firstPiece ~= nil
	if waiter then miniAt.Wait(waiter, px, py, radius, square, scale) end
	return miniAt.Busy()
end

-- Lights the areas on the minimap, for the pin under the mouse or the one you clicked, or else for the leading stop. The
-- world map's is LightMap. again: do nothing if it would light the same as last time.
local function LightMini(again)
	if not Ground then return end
	local on = T.db.minimapPins
	local asked = on and (Asking(true) or look.mini) or nil
	local stop, chosen, kept, inside
	if asked then
		stop, chosen, kept, inside = asked, true, asked == look.mini, nil
	else
		stop, chosen, kept, inside = on and look.miniHeaded or nil, nil, nil, on and Inside(look.miniHeaded)
	end
	local was = miniAt.lit
	if again and was.at == was.told and was.stop == stop and was.view == miniView and was.chosen == chosen
		and was.kept == kept and was.inside == inside then
		return
	end
	was.at, was.stop, was.view, was.chosen, was.kept, was.inside = was.told, stop, miniView, chosen, kept, inside
	lit.miniDirty = true
	-- Run miniAt.Beat in the next frame, since you may be standing in one of the new areas.
	miniAt.beatAt = nil
	miniAt.Wake()
	Ground.ChooseMini(stop, miniView, chosen, kept, inside)
end

-- Chooses the minimap's pins: the same ones the current zone's map has. PlaceMiniPins places them.
--   how   "told"     from ns.ApplyPins. The route's pins are chosen now, the rest over the next frames (miniAt.Turn).
--                    Until then the old pins off the route stay.
--         "others"   from miniAt.Turn, once the pins off the route are ready
--         "zoom"     the pins are the same, but may merge differently
--         nil        everything now
local function DrawMini(how)
	local from = debugprofilestop()
	-- This can clear `picked`, and a closed world map wouldn't know.
	if layer and not layer:IsVisible() then look.owed = true end
	wipe(miniWalks)
	miniAt.walksLaid = nil
	miniHeading = nil
	miniAt.stale = true
	-- Make miniAt's plate again, around where you are now.
	miniAt.own.ok = false
	miniView = C_Minimap.GetViewRadius()
	local levels = Minimap:GetZoomLevels() or 0
	miniGrow = Grown(levels > 1 and Minimap:GetZoom() / (levels - 1), PIN.miniGrow)
	-- Kept so SHY_MINIMAP_PLACED can tell if the minimap was resized. ShySkin does that with SetScale.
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
		-- The pins off the route. reach: a pin's size in yards at this zoom. Pins closer than that are merged.
		local radius = Minimap:GetWidth() / 2
		local reach = (miniView and miniView > 0 and radius > 0) and PIN.miniSize * PIN.together * miniScale / radius * miniView or 0
		local list = wipe(miniAt.list)
		local kept = miniAt.others
		local reuseZoom = how == "zoom" and miniAt.othersOn == W.map and not miniAt.choosing
		if not reuseZoom then miniAt.choosing, miniAt.owed = false, false end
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
			-- A stop you chose leads even if another pin is lit.
			if group.lit and (not miniHeading or group.stop.chosen) then miniHeading = pin end
		end
		-- The leading stop always gets a pin. If you pointed the arrow at a stop, that one leads.
		local pointed = you.Pointed()
		local lead = pointed or R.stops[1]
		if miniAt.Past(lead) then lead = nil end
		if (pointed or not miniHeading) and lead and lead.kind ~= "zone" and lead.north then
			ns.StopKey(lead, "lead")
			miniHeading = Pin(lead, ns.StopMark(lead), true)
		end
		-- pin.next: it waits at the edge when it's off the minimap.
		if miniHeading then miniHeading.next = true end
		-- The walkers' paths, for LayMiniWalks. The points in yards are kept for the continent you're on, since they
		-- never change.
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
	-- Forget the clicked pin if neither the minimap nor the open world map has it anymore.
	local had, pickedStop = look.mini, miniAt.picked
	look.mini = pickedStop
	if had and not pickedStop and not (layer and layer:IsVisible() and look.map) then picked = nil end
	look.miniHeaded = T.db.minimapPins and Headed(miniHeading and miniHeading.stop) or false
	miniAt.pins = pins
	-- A number made from the numbered pins' places, to see if any changed. For ns.MiniStepGen.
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
	-- miniAt.Turn lights the areas later.
	miniAt.lightLater = how == "told" or how == "zoom"
	if not miniAt.lightLater then LightMini(how == "others") end
	if how == "told" then miniAt.Turn(from) end
	if how ~= "others" and how ~= "zoom" then miniAt.Show() end
end
ChooseMini = DrawMini

-- Death.lua calls this when you die, release or come back to life. Once you're alive the skull and its trail go right
-- away, without waiting for the route.
function ns.BodyNews()
	if miniAt.Past(miniHeading and miniHeading.stop) then DrawMini() end
end

-- Does what DrawMini("told") or DrawMini("zoom") left for later, a step at a time until look.TURN milliseconds after
-- `from`. Returns true if it did anything.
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

-- Shows the minimap's frame and places the pins if there's anything to show or still to do. Otherwise hides them all. On a
-- flight there are none, since you can't get to anything until you land.
-- defer: place them in the next frame, not now.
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

-- Clicking a pin lights its area on both maps, or turns it off again. Returns true if it's lit now.
function Pick(pin)
	local off = Holds(pin.stop, picked)
	picked = not off and pin.stop.key or nil
	-- The mouse is still over the pin, and would keep it lit.
	over.hushed = off
	found = nil
	-- The map you clicked on goes first. A map without a pin for this stop may clear `picked`.
	if pin.minimap then
		DrawMini()
		LayMap()
	else
		LayMap()
		DrawMini()
	end
	return picked ~= nil
end

-- A number that changes whenever the minimap's numbered pins do, so Ground.lua knows when to ask MiniStepCovers again.
function ns.MiniStepGen()
	return miniAt.stepGen or 0
end
-- True if a numbered pin on the minimap is over this place. Ground.lua then draws no icon there.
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

-- The mouse is now over this pin, or over none (nil). mini: it's the minimap's.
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
	-- See miniAt.MADE. SERVICE.Where is done here too, a little each frame. It finds where each map's town services are.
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
		if Shy.Work then
			Shy.Work.Driver("ahead", SERVICE.ahead, function() return not InCombatLockdown() and "quest pins" or nil end)
		end
	end)
	miniDriver = CreateFrame("Frame", nil, Minimap)
	miniDriver:SetAllPoints()
	-- The trail and the walkers' paths go on past the minimap. This cuts them to its square, and the mask to its shape.
	miniDriver:SetClipsChildren(true)
	miniDriver:Hide()
	miniAt.mask = miniDriver:CreateMaskTexture()
	miniAt.mask:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
	miniAt.plate = CreateFrame("Frame", nil, miniDriver)
	miniAt.plate:SetSize(1, 1)
	miniAt.plate:SetPoint("CENTER", Minimap, "CENTER", 0, 0)
	miniYou = Pen(miniDriver, "CENTER", Minimap, false, true)
	miniYou.mask = miniAt.mask
	miniYou.arrow = miniAt.arrow
	-- The line from you to the trail when you're off it.
	miniYou.link = Pen(miniDriver, "CENTER", Minimap, false, true)
	miniYou.link.mask = miniAt.mask
	-- Kept here because PlaceMiniPins needs it every frame.
	miniAt.radius = Minimap:GetWidth() / 2
	Minimap:HookScript("OnSizeChanged", function(_, width)
		miniAt.radius = (width or Minimap:GetWidth()) / 2
		miniAt.Wake()
	end)
	Shy:On("SHY_MINIMAP_PLACED", function()
		if miniAt.grown and Minimap:GetScale() ~= miniAt.grown then DrawMini("told") end
		miniAt.Wake()
	end)
	walkPen = Pen(miniDriver, "CENTER", Minimap, false)
	walkPen.mask = miniAt.mask
	-- Looked up once here, not every frame.
	local clocks = { placing = Shy.Clock("minimap, placing pins"),
		ground = Shy.Clock("minimap: the quest ground placed"), zoom = Shy.Clock("minimap: chosen again for a zoom"),
		beat = Shy.Clock("minimap: its beat, the way asked again") }
	miniAt.clocks = clocks
	-- The minimap's OnUpdate. It stops when you stand still and nothing is left to do.
	miniAt.driver = Shy.Driver(miniDriver, "minimap, a frame", function(elapsed)
		local from = debugprofilestop()
		if miniAt.Turn(from) then miniAt.Show() end
		-- The world map's OnUpdate calls ns.OTHERS.Hold while the map is open.
		local holding = not ns.OTHERS.Held() and not (layer and layer:IsVisible())
		if holding then holding = not ns.OTHERS.Hold(debugprofilestop()) end
		local busy = PlaceMiniPins() or miniAt.choosing ~= false or miniAt.owed or miniAt.lightLater or holding
		clocks.placing:Lap(debugprofilestop() - from)
		GroundOnMini(elapsed or 0)
		return busy or miniAt.Going()
	end)
	Shy:On("SHY_MOVING", function() miniAt.Wake() end)
	ns.OnFlight(function() miniAt.Show(true) end)
	ns.OnFlight(ns.OTHERS.Landed)
	Shy:On("SHY_RIDE", ns.OTHERS.Landed)
	local events = CreateFrame("Frame")
	events:RegisterEvent("MINIMAP_UPDATE_ZOOM")
	events:RegisterEvent("CVAR_UPDATE")
	for event in pairs(miniAt.MOVES) do events:RegisterEvent(event) end
	events:SetScript("OnEvent", function(_, event, name)
		local move = miniAt.MOVES[event]
		if move ~= nil then
			if event ~= "PLAYER_STARTED_TURNING" and event ~= "PLAYER_STARTED_LOOKING" then miniAt.walking = move end
			if move and (event == "PLAYER_STARTED_MOVING" or miniAt.turns or miniAt.faces) then miniAt.Wake() end
		elseif event == "MINIMAP_UPDATE_ZOOM" then
			miniAt.Wake()
		elseif type(name) == "string" and name:lower() == "rotateminimap" then
			miniAt.beatAt = nil
			miniAt.Wake()
		end
	end)
	-- Zooming from code may not fire MINIMAP_UPDATE_ZOOM.
	hooksecurefunc(Minimap, "SetZoom", function() miniAt.Wake() end)
	hooksecurefunc(Shy, "SetMinimapShape", function()
		miniAt.beatAt = nil
		miniAt.Wake()
	end)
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

-- /shy quest trail prints why there is or isn't a trail, for finding faults.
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

-- Clears everything the pins were made from and draws both maps again. Nothing else clears it, since it only changes with
-- the route and the quest log.
-- fresh: the route was just built, so TheWay's cached answer (wayFor) is still right.
function ns.ApplyPins(fresh)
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
	-- The map's quest log shows the same numbers.
	if ns.LogRows then ns.LogRows.Paint() end
	Shy:Fire("SHY_QUEST_PLACES")
end

-- Returns everything the pins off the route depend on as one string, to see if they changed: L.version (which quests you
-- can take), the quests you skipped or set aside, and each quest in your log with its objectives done or not.
-- look.reading is the last string and what it was made from, so it's only made again when needed.
look.reading = { aside = {} }
look.Read = function()
	local was = look.reading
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
	if not Shy.Maps then return end
	ns.LEGS.Steps()
	SetupMap()
	SetupMini()
	ns.OnRoute(function(rebuilt, changes)
		if not rebuilt then return end
		-- Only the theme changed, and the pins and lines follow that by themselves.
		if changes and changes.recolored and look.Read() == look.read then return end
		-- The same stops in the same order, so only the ways to them may have changed. look.Read is checked too, because a
		-- quest giver off the route may have to go.
		if changes and changes.same and look.Read() == look.read then
			ns.TRAIL.Forget()
			miniAt.stale = true
			miniAt.Wake()
			look.Wake(LEG.youEvery * 2)
			return
		end
		ns.ApplyPins(true)
	end, true)
	-- ShyWay knows more now, such as a way it was still working out.
	Shy:On("SHY_TERRAIN", function(why)
		local LEGS = ns.LEGS
		miniAt.beatAt = nil
		miniAt.Wake()
		look.Wake(LEG.youEvery * 2)
		-- Any leg may go another way now: by air with a new flight point, across water or down a cliff ("moves", also sent
		-- when you die or come back), or by other roads.
		if why == "flights" or why == "way" or why == "moves" or why == "roads" then
			LEGS.Forget()
			LEGS.more = LEGS.more or GetTime()
		end
		-- Only the legs depend on this, so the rest of the map isn't laid again.
		if LEGS.ways.waiting then LEGS.more = LEGS.more or GetTime() end
	end)
	-- A button on ShyMaps' bar that opens the finder for the zone on the map. On a continent or the world map it's the zone
	-- you're in. ShyMaps may be turned on later, so this runs again on SHY_JOINED. A second button with the same key
	-- changes nothing.
	local function Lens()
		local maps = Shy.addons.Maps
		if not (maps and maps.BarButton and ns.Find) then return end
		maps:BarButton("find", {
			art = "Interface\\Common\\UI-Searchbox-Icon", size = 11,
			shown = function() return Shy.addons.Quest ~= nil end,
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
