-- The map view: our frames for zooming, panning and holding pins. It never calls or changes Blizzard's map. If
-- addon code made that map create its pins, they'd be tainted.
--
-- There's one view, and it's shown in one of three places: the map window (View.Host), the overlay (a faint map over
-- the whole screen while the window is closed), or nowhere, on a hidden frame.
--
-- In this file:
--   port       the frame that shows the map and clips it. "Port units" are its units.
--   canvas     a frame the size of the map's art. It's scaled and moved inside the port, and holds the art.
--   marks      a frame over the canvas for everything on the map: pins, lines, your arrow
--   s          the canvas scale. It runs from `fit` (the whole map fits) to `deep` (fully zoomed in).
--   cx, cy     the point of the art in the middle of the port
--   x, y       a position on the art, 0 to 1. Many maps can also show past their edges.
--   astray     you moved the map by hand, so it stopped following you
--   layer      a part of the map with callbacks (ns.Layer)
--
--   View.Show(map, how)   nil: the way you left it. "here": centered on you. "home": centered on you, but no wider
--                         than the whole map. "whole": all of it. "into", "out": starts from the map shown and zooms
--                         from there.
--   View.Rebase(map)      switches to another map of the same world without moving what's on screen
--   View.World(map) -> world, north, west, north, west     its top left and bottom right corners, in yards
--   View.Corners(map, world) -> north, west, north, west   the same in the given world. Works for the world map.
--   View.Region(map, world) -> x1, x2, y1, y2              where a world is on the world map
--   View.SetFree(test)    test(map) is true if the view can go past the map's edges
--   View.SetBare(test)    test(map) is true if only the land shows. Everything on the map fades out.
--   View.Open(map)        shows a map, or opens on it next time if the map is closed
--   View.Canvas()         the parent for pins        View.Land()   the parent for the map's art
--   View.Lift()           the parent for pins that stay visible when View.Focus fades the rest
--   View.Chrome()         the parent for things over the map window. They don't show on the overlay.
--   View.Overlaid()       true while the overlay shows
--   View.Faint()          reads the overlay's opacity from the settings again
--   View.Fit(), View.Scale(), View.Zoom()   Zoom is 0 to 1
--   View.Size() -> width, height            of the art
--   View.Cursor() -> x, y                   under the mouse, or nil
--   View.ToPort(x, y)                       converts to port units from the port's top left
--   View.PlayerAt(map, loose) -> x, y       where you are, or nil. `loose` allows positions past the edges.
--   View.Place(frame, x, y, size)           puts a frame on the canvas. It keeps its size on screen.
--   View.Glide(x, y, zoom)                  moves there smoothly
--   View.Seek(zoom)                         moves to you, even while you walk
--   View.Fly(map, done)                     zooms to a whole map in one move, then calls done()
--   View.Following()      true while it keeps you in view (T.db.follow, and not astray)
--   View.Leaning()        true while it looks ahead of you, so you're not in the middle
--   View.SeesYou()        true if you're inside the port
--   View.Moving(), View.Flying(), View.Outward(), View.Busy()   what it's doing. See each function.
--   View.OnChange(fn)     calls fn(why) after the layers
--   View.Again(layer)     a layer's data changed. Returns true if it should redo itself now. If the map is closed, the
--                         layer is redone the next time it opens.
--
--   ns.Layer({ id, Map(map), Scale(s), Pan(), Tick(dt), Open(), Close(), Use(on), later, keep, Kept(map) })
--     Scale runs after a zoom or a resize. See "Loading" for Map, later, keep and Kept, and wake for Tick's return.

local ADDON, ns = ...
local T = ns.T

local View = {}
ns.View = View

local LEVEL = 9100          -- above Blizzard's map pins, which go up to 9000
local ZOOM_SPEED = 34
local PAN_SPEED = 12
local WHEEL = 1.5           -- zoom factor per notch of the wheel
View.WHEEL = WHEEL
local DEEP_LEAST = 2.5      -- you can always zoom in to at least this many times `fit`
local GLIDE = 5             -- how fast the map slows down after you let go
local CLICK = 20            -- moving less than this is a click, not a drag (port units, squared)
local DOUBLE = 0.35         -- seconds between the clicks of a double-click
local FADE = Shy.UI.MOTION.fade          -- seconds for a new map to fade in
local FOLLOW_EDGE = 0.18    -- closer to the port's edge than this counts as leaving it (fraction of its size)
-- After you move the map by hand, it follows you again once you've walked this far.
local FOLLOW_WALK = 0.25    -- fraction of the port's shorter side
local FOLLOW_YARDS = 40     -- or this many yards, whichever comes first
local GROW = Shy.Maps.MARKER.grow - 1   -- how much pins grow at full zoom, like Blizzard's
local MARKS_FADE = 0.3      -- seconds for everything on the map to fade when it's bare (SetBare)
local FOCUS = {             -- View.Focus
	CROWD = 0,              -- alpha of everything else on the map
	FADE = Shy.UI.MOTION.quick,
	DIM = 0.16,             -- how much darker the land gets
	EDGE = 0.5,             -- and how much darker at the port's edges
	REACH = 0.22,           -- how far in that goes (fraction of the port)
}
local REST = { 800, 600 }   -- size of the view while it's hidden
local OVERLAY = {
	HUSH = 0.25,            -- seconds between checks for new frames that take the mouse (Quiet)
	REST = 1,               -- the same while nothing moves. The opacity for the time of day is updated then too.
	ZONE_LOOK = 1,          -- seconds between checks for whether you left the map shown
	DAWN = { 5, 7 },        -- game hours when it goes from night to day opacity
	DUSK = { 19, 21 },
	MARKS_NIGHT = 0.75,     -- pins at night, as a fraction of their opacity by day
}

local LEVELS = {            -- frame levels above LEVEL
	PIN_FRAME_LEVEL_MAP_EXPLORATION = 8,   -- Art.lua uses the 7 below it and 2 above
	PIN_FRAME_LEVEL_MAP_HIGHLIGHT = 11,
	PIN_FRAME_LEVEL_FLIGHT_ROUTES = 12,
	-- Shy.Maps.LineLayer uses the 3 levels below this. A second line layer goes 1 above.
	PIN_FRAME_LEVEL_GUIDE_LINES = 16,
	PIN_FRAME_LEVEL_ZONE_NAMES = 18,
	PIN_FRAME_LEVEL_FLIGHT_POINT = 19,
	PIN_FRAME_LEVEL_TRAVEL = 20,           -- docks and the tram
	PIN_FRAME_LEVEL_AREA_POI = 21,
	PIN_FRAME_LEVEL_SPIRIT_HEALER = 22,
	PIN_FRAME_LEVEL_MAP_LINK = 23,
	PIN_FRAME_LEVEL_ACTIVE_QUEST = 40,
	PIN_FRAME_LEVEL_GROUP_MEMBER = 80,
	PIN_FRAME_LEVEL_CORPSE = 90,
	PIN_FRAME_LEVEL_TOPMOST = 120,
}

local port, back, canvas       -- back: the background color behind the art
local marks
local chrome
local cover                    -- holds the port while the overlay shows. Covers the screen, behind the UI.
local marksAlpha = 1
local focus = {                -- View.Focus
	on = false,
	alpha = 1,                 -- current alpha of `crowd`
	crowd = nil,               -- the part of `marks` that a focus fades (View.Canvas)
	lift = nil,                -- the part it doesn't (View.Lift)
	veil = nil,                -- darkens the land, under the pins
}
local using, open = false, false   -- ShyMaps is on, and the map is showing in the window or overlay
local own                   -- { box, well, strip } from View.Host while the map window is open
local rest                  -- hidden frame that holds the view and `chrome` while the window is closed
local laid = {                 -- the overlay
	on = false,                -- the port is on `cover`
	over = nil,                -- a second cover that holds `marks`, because pins are more opaque than the map
	hushIn = 0,                -- seconds to the next Quiet
	zoneIn = 0,                -- seconds to the next check for whether you left the map
	quietAt = 0,               -- when Quiet last ran
	resting = false,           -- nothing is moving, so checks run every OVERLAY.REST
}
local map, w, h, most          -- the map shown, the size of its art, and its art's maximum zoom (times `fit`)
local fit, deep = 1, 1
local s, cx, cy = 1, 0.5, 0.5
local want = {}                -- s, x, y: where the view is moving to
local anchor                   -- the point that stays under the mouse while zooming
local travel = false           -- came from another map ("into", "out"), so it may be past the edges until it settles
local drag, vx, vy = nil, 0, 0
local touched = 0              -- when you last moved the map
local astray = false
local stood                    -- { map, x, y }: where you were when you moved the map
-- Reused tables for stood, anchor and drag, and your position this frame.
local HELD = { stood = {}, anchor = {}, drag = {}, right = {}, vec = nil, frameMap = nil, frameX = nil, frameY = nil }
function HELD.Stood(on, x, y)
	local t = HELD.stood
	t.map, t.x, t.y = on, x, y
	return t
end
function HELD.Vec(x, y)
	local v = HELD.vec
	if not v then
		v = CreateVector2D(x, y)
		HELD.vec = v
	elseif v.SetXY then
		v:SetXY(x, y)
	else
		v.x, v.y = x, y
	end
	return v
end
local chasing = false          -- `want` is your position
local lastClick = 0
local pending                  -- map to open on next time (View.Open)
local fading, shownAt = false, 0
local settled = true           -- s, cx and cy have reached `want`
local flight                   -- View.Fly in progress
local meX, meY                 -- where you are on the map shown, read every frame
local seek = 0                 -- View.Seek keeps aiming at you until this time
local SEEK = 1.5               -- seconds
-- Frame times of the whole game while the map is open, for ShyMonitor. The first frames after opening are kept
-- separately, and a long one is logged with Shy.Spike.
local seen = {
	AFTER = 6,                 -- how many frames count as "after opening"
	after = {},                -- their times in milliseconds
	since = nil,               -- frames since opening, or nil after the first AFTER
	n = 0, ms = 0, most = 0,   -- frames after that: count, total time, longest
	came = nil,                -- milliseconds until everything had loaded
}

local layers, watchers = {}, {}
local ticking = {}             -- layers with a Tick
-- The view's OnUpdate (Shy.Driver) stops while nothing moves, and starts again when something does. Each time it runs
-- on for a moment, so checks on a timer get a last turn.
--
-- A layer's Tick returns true to run again next frame, or a number of seconds to run again after that.
local wake = {
	driver = nil,
	-- Seconds to keep running:
	TAIL = 1.1,                -- after you stop moving. Must be longer than the slowest Tick timer (Travel.lua).
	CURSOR = 0.15,             -- after the mouse stops
	SETTLE = 0.2,              -- after the view stops. Longer than the timer in Steps.lua (0.15).
	SOON = 0.1,                -- if a layer wants a run sooner than this, don't stop at all
	at = nil,                  -- when the next timed run is due
	moved = nil,               -- when you were last moving
	stirred = nil,             -- when the view was last moving or loading
	over = false,              -- the mouse was over the map
	wasMoving = false,         -- you were moving last frame
}
-- Makes every layer's Tick run next frame, whatever it asked for. `fresh` also forgets the time since their last run.
function wake.Reset(fresh)
	for i = 1, #ticking do
		local layer = ticking[i]
		layer.tickAt = nil
		if fresh then layer.lastTick, layer.skipped = nil, nil end
	end
end
function wake.Driver(seconds)
	if wake.driver then wake.driver:Wake(seconds) end
end
-- Starts the OnUpdate again, for at least `seconds`. Call this when something the map shows has changed.
function View.Wake(seconds)
	wake.Reset()
	wake.Driver(seconds)
end
function wake.Run()
	if wake.at and GetTime() >= wake.at - 0.005 then
		wake.at = nil
		wake.Driver()
	end
end
-- Wakes the view in `seconds`, unless it already will sooner.
function wake.In(seconds)
	local now = GetTime()
	local at = now + seconds
	if wake.at and wake.at > now and wake.at <= at + 0.005 then return end
	wake.at = at
	C_Timer.After(seconds, wake.Run)
end

-- The layer callback for each kind of change. A resize changes the zoom too, so it uses Scale.
local HANDLER = { map = "Map", scale = "Scale", size = "Scale", pan = "Pan", open = "Open", close = "Close", use = "Use" }
local byWhy = { map = {}, scale = {}, size = {}, pan = {}, open = {}, close = {}, use = {} }

function ns.Layer(def)
	layers[#layers + 1] = def
	if def.Tick then ticking[#ticking + 1] = def end
	for why, field in pairs(HANDLER) do
		if def[field] then
			local list = byWhy[why]
			list[#list + 1] = def
		end
	end
	return def
end

function View.OnChange(fn)
	watchers[#watchers + 1] = fn
end

-- Timing for ShyMonitor. The clocks are cached because these run on every step of a pan or zoom.
local clockOf = {}
local function Clock(name, took)
	local clock = clockOf[name]
	if not clock then
		clock = Shy.Clock(name)
		clockOf[name] = clock
	end
	clock:Lap(took)
end

local OTHERS = { id = "other addons" }   -- all watchers, timed together

local function LayerClock(layer, why)
	local byWhyClock = layer._clocks
	if not byWhyClock then
		byWhyClock = {}
		layer._clocks = byWhyClock
	end
	local clock = byWhyClock[why]
	if not clock then
		clock = Shy.Clock((layer.id or "?") .. " " .. why)
		byWhyClock[why] = clock
	end
	return clock
end

-- Loading
--
-- When the map opens or changes, layers marked `later` load over the next frames, BUDGET milliseconds per frame. The
-- others load right away. The watchers (View.OnChange) are called once everything is in.
--
-- A layer's Map can do its work in parts: it returns a function that does the next part, which returns the one after
-- that, or nil when done.
--
-- A layer marked `keep` isn't cleared when the map closes. If the same map opens again, it's reused, unless it called
-- View.Again or its Kept(map) returns false.
--
-- The view sets these on a layer:
--   on      the map it's loaded for, or nil
--   stale   it called View.Again while the map was closed
--   more    its next part
--   wait    what it's waiting for. "map": to load and be told of the opening. "open": already loaded, only to be told.
--           "again": to load after a map change.
local loading               -- while opening: told (the watchers were called), at (the start), zoomed (kept layers
                            -- were placed at another zoom)
local LOAD = {
	BUDGET = 3,
	KEEP = 300,             -- seconds a kept layer can be reused
	SAME = 1e-6,            -- zooms this close count as equal
	s = nil,                -- the zoom the layers were last placed at
	coming = false,         -- layers are waiting after a map change
	state = {},             -- reused table for `loading`
}

-- Runs a layer's callback and returns what it returned.
local function TellLayer(layer, why)
	local fn = layer[HANDLER[why]]
	if not fn then return nil end
	local from = debugprofilestop()
	local ok, said = pcall(fn, (why == "map" and map) or ((why == "scale" or why == "size") and s) or (why == "use" and using) or nil)
	LayerClock(layer, why):Lap(debugprofilestop() - from)
	if not ok then
		geterrorhandler()(said)
		return nil
	end
	return said
end

-- Runs one part of a layer's Map and returns the next, or nil.
local function Part(layer, fn)
	local from = debugprofilestop()
	local ok, more = pcall(fn)
	LayerClock(layer, "map"):Lap(debugprofilestop() - from)
	if not ok then
		geterrorhandler()(more)
		return nil
	end
	return type(more) == "function" and more or nil
end

-- Runs the first part of a layer's Map. Returns true if there's more. While the map is closed, Map clears the layer.
local function Begin(layer)
	layer.stale = nil
	layer.on = using and open and map or nil
	layer.at = GetTime()
	local more = TellLayer(layer, "map")
	layer.more = type(more) == "function" and more or nil
	return layer.more ~= nil
end

-- Runs all of a layer's Map at once.
local function LayNow(layer)
	local more = Begin(layer)
	while more do
		layer.more = Part(layer, layer.more)
		more = layer.more ~= nil
	end
end

-- True if the layer can be reused as it is.
local function Kept(layer)
	if not (layer.keep and layer.on == map and not layer.more and not layer.stale) then return false end
	if GetTime() - layer.at > LOAD.KEEP then return false end
	if not layer.Kept then return true end
	local ok, holds = pcall(layer.Kept, map)
	if not ok then geterrorhandler()(holds) end
	return ok and holds == true
end

function View.Again(layer)
	if using and open then return true end
	if layer.on ~= nil then layer.stale = true end
	return false
end

local function TellWatchers(why)
	local from = debugprofilestop()
	for i = 1, #watchers do
		local ok, err = pcall(watchers[i], why)
		if not ok then geterrorhandler()(err) end
	end
	if #watchers > 0 then LayerClock(OTHERS, why):Lap(debugprofilestop() - from) end
end

-- Clears a layer. Layers clear themselves when Map runs while the map is closed, so pretend it is.
local function Clear(layer)
	local was = open
	open = false
	LayNow(layer)
	open = was
end

-- Tells the layers and then the watchers about a change. `why` is a key of HANDLER.
local function Tell(why)
	-- The callbacks can start something that Tick has to finish. A pan happens every frame, so it leaves the layers'
	-- timers alone.
	if why == "pan" then wake.Driver() else View.Wake() end
	if why == "map" then
		-- `later` layers load now while the budget lasts. The rest are cleared and wait for Serve.
		local from
		for i = 1, #layers do
			local layer = layers[i]
			local unopened = layer.wait ~= nil and layer.wait ~= "again"
			if not (layer.later and open) then
				layer.wait = nil
				LayNow(layer)
				if unopened then TellLayer(layer, "open") end
			else
				from = from or debugprofilestop()
				if debugprofilestop() - from < LOAD.BUDGET then
					if Begin(layer) then
						while layer.more and debugprofilestop() - from < LOAD.BUDGET do
							layer.more = Part(layer, layer.more)
						end
					end
					if layer.more then
						layer.wait = unopened and "map" or "again"
						LOAD.coming = true
					else
						layer.wait = nil
						if unopened then TellLayer(layer, "open") end
					end
				else
					Clear(layer)
					layer.wait = unopened and "map" or "again"
					LOAD.coming = true
				end
			end
		end
	else
		local list = byWhy[why]
		if list then
			for i = 1, #list do TellLayer(list[i], why) end
		end
	end
	if why == "map" or why == "scale" or why == "size" then LOAD.s = s end
	-- While opening, the watchers only get "open", at the end (Serve).
	if not (loading and not loading.told) then TellWatchers(why) end
	-- The new map's pins mustn't take the mouse on the overlay.
	if why == "map" or why == "open" then laid.hushIn = 0 end
end

-- Geometry

local function Ease(now, goal, dt, speed)
	return goal + (now - goal) * math.exp(-dt * speed)
end

-- Returns the port's size. Tick sets roomW and roomH while it runs, because it needs them many times.
local roomW, roomH
local function Room()
	if roomW then return roomW, roomH end
	return math.max(port:GetWidth(), 1), math.max(port:GetHeight(), 1)
end

-- A free map can be panned past its edges and zoomed out a little further.
local free
function View.SetFree(test) free = test end
local function Free() return free ~= nil and map ~= nil and free(map) end

-- A bare map shows only land, like the terrain look's world map. Everything in `marks` fades out.
local bare
function View.SetBare(test) bare = test end
local function Bare() return bare ~= nil and map ~= nil and bare(map) == true end
function View.Bare() return Bare() end

local function Marks(alpha)
	marksAlpha = alpha
	marks:SetAlpha(alpha)
	marks:SetShown(alpha > 0)
end

-- Sets the alpha of everything a focus fades, and darkens the land to match.
local function Crowd(alpha)
	focus.alpha = alpha
	focus.crowd:SetAlpha(alpha)
	focus.crowd:SetShown(alpha > 0)
	local veil = 1 - (alpha - FOCUS.CROWD) / (1 - FOCUS.CROWD)
	focus.veil:SetAlpha(veil)
	focus.veil:SetShown(veil > 0)
end

-- Fades everything on the map except what's on View.Lift(), to look at one thing, like a rare and its spawn points.
-- `room` is the part of the port left free by panels over it, as { left, top, right, bottom } in port units. nil means
-- all of it.
function View.Focus(on, room)
	focus.on = on == true
	focus.room = focus.on and room or nil
	View.Wake()
end
function View.Focused() return focus.on end
-- True once the rest has faded out. Move the view only then: hidden pins don't get updated, so it's smoother.
function View.Clear() return focus.on and focus.alpha <= FOCUS.CROWD end

-- The overlay always follows you, because you can't move it by hand.
local function Follows() return T.db.follow == true or laid.on end

-- The overlay covers the screen, so none of its frames may take the mouse. Hush turns the mouse off on a frame and its
-- children, and Unquiet restores it. Both skip protected frames in combat, where that isn't allowed.
local hushed = setmetatable({}, { __mode = "k" })   -- [frame] = { click, motion, wheel } from before

local Hush
local function HushAll(fight, ...)
	for i = 1, select("#", ...) do Hush(select(i, ...), fight) end
end

Hush = function(frame, fight)
	local skip = false
	if fight then
		local protected = frame:IsProtected()
		skip = issecretvalue(protected) or protected
	end
	if not skip then
		local click, motion, wheel = frame:IsMouseClickEnabled(), frame:IsMouseMotionEnabled(), frame:IsMouseWheelEnabled()
		if click or motion or wheel then
			if not hushed[frame] then hushed[frame] = { click, motion, wheel } end
			if click then frame:SetMouseClickEnabled(false) end
			if motion then frame:SetMouseMotionEnabled(false) end
			if wheel then frame:EnableMouseWheel(false) end
		end
	end
	if frame:GetNumChildren() > 0 then
		HushAll(fight, frame:GetChildren())
	end
end

-- Runs again every OVERLAY.HUSH seconds, because new pins take the mouse.
local function Quiet()
	if not laid.on then return end
	local from = debugprofilestop()
	local fight = InCombatLockdown()
	Hush(port, fight)
	-- On the overlay, `marks` isn't a child of the port (laid.over).
	Hush(marks, fight)
	laid.hushIn, laid.quietAt = OVERLAY.HUSH, GetTime()
	Clock("overlay kept from the mouse", debugprofilestop() - from)
end

local function Unquiet()
	local fight = InCombatLockdown()
	for frame, was in pairs(hushed) do
		local protected = fight and frame:IsProtected()
		if not (fight and (issecretvalue(protected) or protected)) then
			frame:SetMouseClickEnabled(was[1])
			frame:SetMouseMotionEnabled(was[2])
			frame:EnableMouseWheel(was[3])
		end
	end
	wipe(hushed)
end

-- Limits the center `c` on one axis so the art fills the port, or is centered if it's smaller. `span` is the art's size
-- in port units. `me` is your position, which may always be the center, even near the edge. A free map can go
-- FREE_REACH past its edges and zoom out to FREE_LEAST times `fit`.
local FREE_REACH, FREE_LEAST = 0.75, 0.6
local function Hold(c, span, axis, me)
	if Free() then return math.max(-FREE_REACH, math.min(1 + FREE_REACH, c)) end
	local pw, ph = Room()
	local size = axis == "x" and pw or ph
	-- A focus can give it only part of the port.
	local a, b = 0, size
	local room = focus.on and focus.room
	if room then
		if axis == "x" then a, b = room.left, room.right else a, b = room.top, room.bottom end
	end
	local lo = 0.5 - ((a + b) / 2 - size / 2) / span
	local hi = lo
	if span > b - a then
		lo, hi = (size / 2 - a) / span, 1 - (b - size / 2) / span
	end
	if me then lo, hi = math.min(lo, me), math.max(hi, me) end
	return math.max(lo, math.min(hi, c))
end

-- Steps.lua sets these. floor(map) and ceiling(map) return the zoom limits as a multiple of `fit`, or nil for the
-- default. beyond() is called when you zoom out at the limit.
local floor, beyond, ceiling
function View.SetFloor(fn) floor = fn end
function View.SetCeiling(fn) ceiling = fn end
function View.SetBeyond(fn) beyond = fn end

-- Returns the smallest scale allowed.
local function Least()
	local share = floor and map and floor(map)
	local least = share and fit * share or Free() and fit * FREE_LEAST or fit
	-- In a focus, the whole map has to fit in the room it's given.
	local room = focus.on and focus.room
	if room and w then least = math.min(least, (room.right - room.left) / w, (room.bottom - room.top) / h) end
	return least
end

local function Limits()
	local pw, ph = Room()
	fit = math.min(pw / w, ph / h)
	deep = fit * math.max(most or 1, DEEP_LEAST, ceiling and map and ceiling(map) or 0)
end

-- Works out the zoom limits again, for when the look changes. Zooms out if it's now in too far. During a zoom, want.s is
-- where it will end, and only that has to be within the limits.
function View.Relimit()
	if not (map and w) then return end
	Limits()
	if (want.s or s) > deep * 1.0001 then
		want.s, settled = deep, false
		View.Wake()
	end
end

-- Places the canvas for s, cx and cy. Only sets what changed.
local function Lay()
	local pw, ph = Room()
	local left, top = pw / 2 - cx * w * s, ph / 2 - cy * h * s
	local sx, sy = left / s, -top / s
	if canvas._s ~= s then
		canvas._s = s
		canvas:SetScale(s)
	end
	if not canvas._laid then
		canvas._laid = true
		canvas:ClearAllPoints()
	end
	if canvas._sx ~= sx or canvas._sy ~= sy then
		canvas._sx, canvas._sy = sx, sy
		canvas:SetPoint("TOPLEFT", port, "TOPLEFT", sx, sy)
	end
	-- On the overlay, `marks` isn't a child of the canvas, so it needs the scale too.
	if laid.on and marks._s ~= s then
		marks._s = s
		marks:SetScale(s)
	end
end

-- Returns the cursor in port units from the port's top left.
local function CursorPort()
	local x, y = GetCursorPosition()
	local e = port:GetEffectiveScale()
	return x / e - port:GetLeft(), port:GetTop() - y / e
end

-- Returns the position under the mouse. nil past the map's edges unless `loose`, and always nil on the overlay. Pass mx
-- and my if you already have GetCursorPosition's result.
function View.Cursor(loose, mx, my)
	if laid.on or not (map and port:IsVisible()) then return nil end
	local px, py
	if mx then
		local e = port:GetEffectiveScale()
		px, py = mx / e - port:GetLeft(), port:GetTop() - my / e
	else
		px, py = CursorPort()
	end
	local pw, ph = Room()
	local x, y = cx + (px - pw / 2) / (w * s), cy + (py - ph / 2) / (h * s)
	if not loose and (x < 0 or x > 1 or y < 0 or y > 1) then return nil end
	return x, y
end

function View.Center() return cx, cy end

-- Returns the visible part of the art as left, right, top, bottom.
function View.Shown()
	local pw, ph = Room()
	local hx, hy = pw / (2 * w * s), ph / (2 * h * s)
	return cx - hx, cx + hx, cy - hy, cy + hy
end

function View.ToPort(x, y)
	local pw, ph = Room()
	return pw / 2 + (x - cx) * w * s, ph / 2 + (y - cy) * h * s
end

function View.InUse() return using end
function View.IsOpen() return using and open end
function View.Overlaid() return laid.on end
function View.Map() return map end
function View.Canvas() return focus.crowd end
function View.Lift() return focus.lift end
function View.Chrome() return chrome end
function View.Land() return canvas end
function View.Port() return port end
function View.Scale() return s end
function View.Fit() return fit end
function View.Deep() return deep end
function View.Size() return w, h end

function View.Zoom()
	if not map or deep <= fit then return 0 end
	return math.max(0, math.min(1, (s - fit) / (deep - fit)))
end

-- Returns the size of pins at this zoom, from 1 to Shy.Maps.MARKER.grow. Cached, because every pin asks.
local grown = {}
function View.Grow()
	if grown.s ~= s or grown.map ~= map or grown.fit ~= fit or grown.deep ~= deep then
		grown.s, grown.map, grown.fit, grown.deep = s, map, fit, deep
		grown.value = 1 + GROW * View.Zoom()
	end
	return grown.value
end

function View.Level(name)
	return LEVEL + (LEVELS[name] or LEVELS.PIN_FRAME_LEVEL_ACTIVE_QUEST)
end

-- It remembers the frame's anchor and scale on the frame and skips unchanged ones. If you anchor such a frame yourself,
-- call View.Unplace first.
function View.Place(frame, x, y, size)
	local scale = (size or 1) * View.Grow() / s
	local px, py = x * w / scale, -y * h / scale
	if frame._vCanvas == nil then
		frame:ClearAllPoints()
	end
	if frame._vScale ~= scale then
		frame._vScale = scale
		frame:SetScale(scale)
	end
	if frame._vX ~= px or frame._vY ~= py or frame._vCanvas ~= canvas then
		frame._vX, frame._vY, frame._vCanvas = px, py, canvas
		frame:SetPoint("CENTER", canvas, "TOPLEFT", px, py)
	end
end

function View.Unplace(frame)
	frame._vCanvas, frame._vScale, frame._vX, frame._vY = nil, nil, nil, nil
end

-- Scripts shared by all pins.
local PIN = {}
function PIN.Enter(self) self.pinTip(self) end
function PIN.Leave(self) Shy.UI.TipHide(self) end
function PIN.Click(self, button)
	if self.pinClick then self.pinClick(self, button) end
end

-- Creates a hidden pin with an icon. `tip(pin)` shows its tooltip and `click(pin, button)` handles clicks. Without
-- `tip` it's a plain frame that ignores the mouse. Place it with View.Stand.
function View.Pin(level, size, tip, click)
	local pin = CreateFrame(tip and "Button" or "Frame", nil, focus.crowd)
	pin:SetSize(size, size)
	pin:SetFrameLevel(View.Level(level))
	pin.icon = pin:CreateTexture(nil, "ARTWORK")
	pin.icon:SetAllPoints()
	if tip then
		pin.pinTip, pin.pinClick = tip, click
		pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		pin:SetScript("OnEnter", PIN.Enter)
		pin:SetScript("OnLeave", PIN.Leave)
		pin:SetScript("OnClick", PIN.Click)
	else
		pin:EnableMouse(false)
	end
	pin:Hide()
	return pin
end

-- Shows a pin at x, y, or hides it if x is nil.
function View.Stand(pin, x, y)
	if not x then
		if pin:IsShown() then pin:Hide() end
		return
	end
	pin.x, pin.y = x, y
	View.Place(pin, x, y, 1)
	if not pin:IsShown() then pin:Show() end
end

-- Sets the color behind the map, { r, g, b }, or nil for the default. Runs on every pan step.
function View.Ground(color)
	if not back then return end
	local r, g, b
	if color then
		r, g, b = color[1], color[2], color[3]
	else
		local c = Shy.UI.colors.panel
		r, g, b = c[1] * 0.6, c[2] * 0.6, c[3] * 0.6
	end
	if back.r == r and back.g == g and back.b == b then return end
	back.r, back.g, back.b = r, g, b
	back:SetColorTexture(r, g, b, 1)
end

-- Use `loose` to draw something at your position, since you can be in view while the map shown is the next zone. Leave
-- it out to check whether you're on the map.
function View.PlayerAt(on, loose)
	if not on then return nil end
	local x, y
	if on == HELD.frameMap then
		x, y = HELD.frameX, HELD.frameY
	else
		x, y = Shy.Maps.You(on)
	end
	if not x then return nil end
	if not loose and (x < 0 or x > 1 or y < 0 or y > 1) then return nil end
	return x, y
end

-- True while the view moves or you drag it. Layers that check what's under the mouse wait for it to end.
function View.Busy()
	return drag ~= nil or not settled
end

-- Returns a map's art size and its maximum zoom. Cached, because GetMapArtLayers creates tables on every call. artW is
-- false for a map without art.
local artW, artH, artDeep = {}, {}, {}
if Shy.Memory then
	Shy.Memory.Cache("maps: art layer sizes", function()
		wipe(artW)
		wipe(artH)
		wipe(artDeep)
	end)
end
local function Art(id)
	local aw = artW[id]
	if aw ~= nil then
		if aw == false then return nil end
		return aw, artH[id], artDeep[id]
	end
	local art = C_Map.GetMapArtLayers(id)
	local first = art and art[1]
	if not first then
		artW[id] = false
		return nil
	end
	local deepest = 1
	for i = 1, #art do deepest = math.max(deepest, art[i].maxScale or 1) end
	aw = first.layerWidth
	artW[id], artH[id], artDeep[id] = aw, first.layerHeight, deepest
	return aw, artH[id], deepest
end

-- Returns where map `inner` is on map `outer` as x1, x2, y1, y2, or nil.
local function Rect(inner, outer)
	local x1, x2, y1, y2 = C_Map.GetMapRectOnMap(inner, outer)
	if not (x1 and x2 and y1 and y2) or x2 <= x1 or y2 <= y1 then return nil end
	return x1, x2, y1, y2
end

-- Remembers this map's zoom and position.
local function Save()
	if not (map and w and T.db.remember) or travel or flight then return end
	local v = T.db.views[map]
	if v then
		v.zoom, v.x, v.y = s / fit, cx, cy
	else
		T.db.views[map] = { zoom = s / fit, x = cx, y = cy }
	end
end

-- Following
--
-- With T.db.follow on, the view keeps you in the middle. When you drag it, zoom at the mouse, or send it somewhere, it
-- goes astray and stays put. It follows again once you're near the port's edge and have walked FOLLOW_WALK or
-- FOLLOW_YARDS since you moved it.
local function Stray()
	astray, chasing, stood = true, false, nil
	if meX then stood = HELD.Stood(map, meX, meY) end
end

function View.Astray() return astray end
function View.Following() return Follows() and not astray end

function View.SeesYou()
	if not (map and meX) then return false end
	local px, py = View.ToPort(meX, meY)
	local pw, ph = Room()
	return px >= 0 and px <= pw and py >= 0 and py <= ph
end

-- Keeps `want` within the limits, and reads your position on the map.
local function HoldWant()
	local pw, ph = Room()
	want.s = math.max(Least(), math.min(deep, want.s))
	if want.x then
		local lx, ly = Shy.Maps.You(map)
		-- Only Tick clears this cache, so outside of it the position would go stale.
		if roomW then HELD.frameMap, HELD.frameX, HELD.frameY = map, lx, ly end
		if lx and lx >= 0 and lx <= 1 and ly >= 0 and ly <= 1 then
			meX, meY = lx, ly
		else
			meX, meY = nil, nil
		end
		want.x = Hold(want.x, w * want.s, "x", meX)
		want.y = Hold(want.y, h * want.s, "y", meY)
	end
end

-- Looking ahead (T.db.followSmart)
--
-- The view centers a little ahead of you, so you see more of where you're going. `lean` is that offset, in port units.
--
-- With a route (Shy.Maps.Led), picture an ellipse around you, half the port wide and half the port high. The center goes
-- halfway to where the route leaves that ellipse, or halfway to the end of the route if that's inside. So you're never
-- more than a quarter of the port from the middle.
--
-- Without a route, it goes in the direction you're moving, less far, and further the faster you go. If you move away
-- from the route, the offset shifts from the route to your direction.
--
-- It never looks further than LOOK yards, so when zoomed out you stay near the middle.
local lean = {
	LOOK = 150,         -- yards
	REACH = 0.25,       -- the furthest you can be from the middle (fraction of the port)
	TRAVEL = 0.6,       -- the furthest without a route (fraction of REACH)
	PACE = 7,           -- yards per second for the full offset (running speed)
	SLOW = 0.3,         -- yards per second. Slower counts as standing still.
	LEAP = 100,         -- yards per second. Faster means you were teleported.
	SMOOTH = 1,         -- seconds your movement is averaged over
	ALONG = 0.5,        -- cosine. Moving within 60 degrees of the route counts as following it.
	SPEED = 3,          -- how fast the offset changes
	EVERY = 0.15,       -- seconds between updates
	STALE = 0.5,        -- if it wasn't used for this many seconds, it jumps to the target instead of easing
	POINTS = 400,       -- most route points to check
	x = 0, y = 0,       -- the offset now
	tx = 0, ty = 0,     -- the offset it's moving to
	looked = 0,         -- when the target was last updated
	eased = 0,          -- when the offset was last updated
	vn = 0, vw = 0,     -- your averaged movement, in yards per second north and west
	paced = 0,          -- when that was updated. world, north and west are where you were then.
}

-- Updates your averaged movement. With no recent position to compare to, it uses your speed and facing.
function lean.Pace(world, north, west)
	local now = GetTime()
	local dt = now - lean.paced
	if dt <= 0 and lean.world == world then return end
	if lean.world ~= world or dt > lean.STALE then
		lean.vn, lean.vw = 0, 0
		local speed, facing = GetUnitSpeed("player"), GetPlayerFacing()
		if speed and facing and not issecretvalue(speed) and not issecretvalue(facing) and speed > lean.SLOW then
			lean.vn, lean.vw = math.cos(facing) * speed, math.sin(facing) * speed
		end
	else
		local vn, vw = (north - lean.north) / dt, (west - lean.west) / dt
		if vn * vn + vw * vw > lean.LEAP * lean.LEAP then
			vn, vw = 0, 0
		else
			local k = 1 - math.exp(-dt / lean.SMOOTH)
			vn, vw = lean.vn + (vn - lean.vn) * k, lean.vw + (vw - lean.vw) * k
			if vn * vn + vw * vw < lean.SLOW * lean.SLOW then vn, vw = 0, 0 end
		end
		lean.vn, lean.vw = vn, vw
	end
	lean.world, lean.north, lean.west, lean.paced = world, north, west, now
end

-- Returns the offset to aim for at canvas scale `scale`. 0, 0 if you're not on this map, or standing still without a
-- route.
function lean.Aim(scale)
	local world, hereNorth, hereWest = Shy.Here()
	if not hereNorth or not ns.OnMap(map, world, hereNorth, hereWest) then
		lean.world = nil
		return 0, 0
	end
	if not T.db.followSmart then return 0, 0 end
	lean.Pace(world, hereNorth, hereWest)
	local _, n0, w0, n1, w1 = View.World(map)
	local pw, ph = Room()
	-- Yards to ellipse units, where 1 is the edge of the ellipse.
	local kx, ky = w * scale / (w1 - w0) / (pw * lean.REACH * 2), h * scale / (n1 - n0) / (ph * lean.REACH * 2)
	-- Walk along the route to its end or the edge of the ellipse. u, v is how far we got, from you.
	local u, v = 0, 0
	local continent, north, west, line, first, last = Shy.Maps.Led()
	if continent == world then
		local way, at
		if not line then way, at = Shy.Way.Trailed(continent, north, west, hereNorth, hereWest) end
		local from, to = 1, 0
		if line then
			from, to = first or 1, last or line.n
		elseif way then
			from, to = at, way.n
		end
		to = math.min(to, from + lean.POINTS)
		-- Stop after LOOK yards. The last turn (i = to + 1) is the destination itself.
		local walked, lastN, lastW = 0, hereNorth, hereWest
		for i = from, to + 1 do
			local pn, pwest = north, west
			if i <= to then
				if line then pn, pwest = line.north[i], line.west[i] else pn, pwest = way[i * 3 - 2], way[i * 3 - 1] end
			end
			local stretch = math.sqrt((pn - lastN) ^ 2 + (pwest - lastW) ^ 2)
			local capped = walked + stretch > lean.LOOK
			if capped then
				local share = stretch > 0 and (lean.LOOK - walked) / stretch or 0
				pn, pwest = lastN + (pn - lastN) * share, lastW + (pwest - lastW) * share
			end
			walked, lastN, lastW = walked + stretch, pn, pwest
			local nu, nv = (pwest - hereWest) * kx, (pn - hereNorth) * ky
			if nu * nu + nv * nv >= 1 then
				-- Solve for where this stretch crosses the edge.
				local du, dv = nu - u, nv - v
				local a, b, c = du * du + dv * dv, u * du + v * dv, u * u + v * v - 1
				local t = a > 0 and (-b + math.sqrt(math.max(0, b * b - a * c))) / a or 1
				u, v = u + du * t, v + dv * t
				break
			end
			u, v = nu, nv
			if capped then break end
		end
	end
	-- Blend in your direction: more the faster you go, and none if you're following the route.
	local hu, hv = lean.vw * kx, lean.vn * ky
	local long = math.sqrt(hu * hu + hv * hv)
	local speed = math.sqrt(lean.vn * lean.vn + lean.vw * lean.vw)
	local share = math.min(1, speed / lean.PACE)
	if long > 0 and share > 0 then
		-- LOOK yards in ellipse units.
		local look = lean.LOOK * long / speed
		local travel = math.min(lean.TRAVEL, look)
		hu, hv = hu / long * travel, hv / long * travel
		local led = math.sqrt(u * u + v * v)
		if led > 0 then
			local along = (u * hu + v * hv) / (led * travel)
			share = share * (1 - math.max(0, math.min(1, along / lean.ALONG)))
		end
		u, v = u + (hu - u) * share, v + (hv - v) * share
	end
	return u * pw * lean.REACH, v * ph * lean.REACH
end

View.LEAN = lean

-- Updates the offset and returns it as a fraction of the map.
function lean.Now()
	-- On the overlay you're always in the middle, like on screen.
	if laid.on then
		lean.x, lean.y, lean.tx, lean.ty = 0, 0, 0, 0
		return 0, 0
	end
	local now = GetTime()
	local dt = now - lean.eased
	lean.eased = now
	if now - lean.looked >= lean.EVERY then
		lean.looked = now
		lean.tx, lean.ty = lean.Aim(s)
	end
	if lean.soft then
		-- View.Seek puts you in the middle. Ease out from there.
		lean.soft, lean.x, lean.y = nil, 0, 0
	elseif dt > lean.STALE then
		lean.x, lean.y = lean.tx, lean.ty
	elseif dt > 0 then
		local k = math.exp(-dt * lean.SPEED)
		lean.x, lean.y = lean.tx + (lean.x - lean.tx) * k, lean.ty + (lean.y - lean.ty) * k
		if math.abs(lean.x - lean.tx) < 0.25 and math.abs(lean.y - lean.ty) < 0.25 then lean.x, lean.y = lean.tx, lean.ty end
	end
	return lean.x / (w * s), lean.y / (h * s)
end

-- Like lean.Now, but jumps to the target, so the view doesn't drift right after opening.
function lean.Start()
	local now = GetTime()
	lean.tx, lean.ty = lean.Aim(s)
	lean.x, lean.y, lean.looked, lean.eased, lean.soft = lean.tx, lean.ty, now, now, nil
	return lean.x / (w * s), lean.y / (h * s)
end

-- While this is true, Steps.lua picks the map by your position instead of the center.
function View.Leaning()
	return (lean.x ~= 0 or lean.y ~= 0) and Follows() and not astray
end

-- Showing a map

function View.Show(id, how)
	if not (using and id) then return false end
	local nw, nh, nmost = Art(id)
	if not nw then return false end
	View.Wake()
	local was, ws, wx, wy, ww = map, s, cx, cy, w
	if was and open then Save() end
	map, w, h, most = id, nw, nh, nmost
	View.rebased = false
	canvas:SetSize(w, h)
	Limits()

	flight, seek = nil, 0
	lean.x, lean.y, lean.tx, lean.ty = 0, 0, 0, 0

	-- Where to go.
	local saved = T.db.remember and T.db.views[map]
	local zoom, x, y = 1, 0.5, 0.5
	if how ~= "out" and how ~= "whole" and how ~= "into" and saved then zoom, x, y = saved.zoom or 1, saved.x or 0.5, saved.y or 0.5 end
	if how == "home" then zoom = math.max(zoom, 1) end
	local onYou = false
	if how == "here" or how == "home" then
		-- When the whole map shows, it can't move to center on you unless it's free.
		local px, py = View.PlayerAt(map)
		if px and (zoom > 1.01 or Free()) then x, y, onYou = px, py, true end
	end
	want.s, want.x, want.y = zoom * fit, x, y
	HoldWant()

	-- Where to start: "into" and "out" put the new art where it was on the old map.
	local carried = false
	if was and was ~= map and ws and (how == "into" or how == "out") then
		if how == "into" then
			local x1, x2, y1, y2 = Rect(map, was)
			if x1 then
				s = ws * (x2 - x1) * ww / w
				cx, cy = (wx - x1) / (x2 - x1), (wy - y1) / (y2 - y1)
				carried = true
			end
		else
			local x1, x2, y1, y2 = Rect(was, map)
			if x1 then
				s = ws * ww / ((x2 - x1) * w)
				cx, cy = x1 + wx * (x2 - x1), y1 + wy * (y2 - y1)
				carried = true
			end
		end
	end
	anchor, drag, vx, vy, chasing = nil, nil, 0, 0, false
	if carried then
		travel = true
	else
		travel = false
		s, cx, cy = want.s, want.x, want.y
		want.x, want.y = nil, nil
		if onYou and meX and Follows() and not laid.on and not Bare() then
			local pw, ph = Room()
			local ox, oy = lean.Start()
			cx, cy = Hold(meX + ox, w * s, "x"), Hold(meY + oy, h * s, "y")
		end
	end
	settled = false
	fading, shownAt = true, GetTime()
	canvas:SetAlpha(carried and 0.4 or 0)
	Marks(Bare() and 0 or 1)
	Lay()
	-- "map" covers the new zoom too. While opening, Opened tells the layers instead.
	if open then Tell("map") end
	return true
end

-- Returns nil for maps outside any world, like the world map. `worlds` holds false for those.
local worlds = {}
function View.World(id)
	local known = worlds[id]
	if known == nil then
		local world, top = C_Map.GetWorldPosFromMapPos(id, HELD.Vec(0, 0))
		local _, bottom = C_Map.GetWorldPosFromMapPos(id, HELD.Vec(1, 1))
		known = false
		if world and top and bottom then
			local n0, w0 = top:GetXY()
			local n1, w1 = bottom:GetXY()
			if n0 ~= n1 and w0 ~= w1 then known = { world, n0, w0, n1, w1 } end
		end
		worlds[id] = known
	end
	if not known then return nil end
	return known[1], known[2], known[3], known[4], known[5]
end

-- Works out where the world map's corners would be in `world`. The world map shows several worlds, so this samples a grid
-- of points, takes the two in that world that are furthest apart, and extends the line to the corners. `box` is where the
-- world's points are on the map. Returns { north, west, north, west, box = { x1, x2, y1, y2 } }, or nil.
local SAMPLES = 12
local function Sampled(id, world)
	local lo, hi, box
	for i = 1, SAMPLES do
		for j = 1, SAMPLES do
			local x, y = (i - 0.5) / SAMPLES, (j - 0.5) / SAMPLES
			local there, at = C_Map.GetWorldPosFromMapPos(id, HELD.Vec(x, y))
			if there == world and at then
				local north, west = at:GetXY()
				if not lo or x + y < lo[1] + lo[2] then lo = { x, y, north, west } end
				if not hi or x + y > hi[1] + hi[2] then hi = { x, y, north, west } end
				if box then
					box[1], box[2] = math.min(box[1], x), math.max(box[2], x)
					box[3], box[4] = math.min(box[3], y), math.max(box[4], y)
				else
					box = { x, x, y, y }
				end
			end
		end
	end
	if not (lo and hi and hi[1] > lo[1] and hi[2] > lo[2]) then return nil end
	local kw, kn = (hi[4] - lo[4]) / (hi[1] - lo[1]), (hi[3] - lo[3]) / (hi[2] - lo[2])
	if kw == 0 or kn == 0 then return nil end
	local n0, w0 = lo[3] - lo[2] * kn, lo[4] - lo[1] * kw
	return { n0, w0, n0 + kn, w0 + kw, box = box }
end

-- Returns the world map that contains this map. `guard` stops an endless loop.
local function Top(id)
	local info, guard = Shy.MapInfo(id), 0
	while info and info.mapType > Enum.UIMapType.World and guard < 8 do
		info = info.parentMapID and info.parentMapID > 0 and Shy.MapInfo(info.parentMapID) or nil
		guard = guard + 1
	end
	return info and info.mapType == Enum.UIMapType.World and info.mapID or nil
end

-- Returns a map's corners in the yards of `world`, or nil. A map of another world is converted through the world map, so
-- both continents can be used in one set of coordinates.
local corners = {}
local function Corners(id, world)
	if not (id and world) then return nil end
	local key = id * 65536 + world
	local known = corners[key]
	if known == nil then
		known = false
		local info = Shy.MapInfo(id)
		local own, n0, w0, n1, w1 = View.World(id)
		if info and info.mapType == Enum.UIMapType.World then
			known = Sampled(id, world) or false
		elseif own == world then
			known = { n0, w0, n1, w1 }
		elseif own then
			local top = Top(id)
			local a, b = top and Corners(top, own), top and Corners(top, world)
			if a and b then
				local function Carry(north, west)
					local x, y = (west - a[2]) / (a[4] - a[2]), (north - a[1]) / (a[3] - a[1])
					return b[1] + y * (b[3] - b[1]), b[2] + x * (b[4] - b[2])
				end
				local N0, W0 = Carry(n0, w0)
				local N1, W1 = Carry(n1, w1)
				known = { N0, W0, N1, W1 }
			end
		end
		corners[key] = known
	end
	return known or nil
end

function View.Corners(id, world)
	local known = Corners(id, world)
	if not known then return nil end
	return known[1], known[2], known[3], known[4]
end

function View.Region(id, world)
	local known = Corners(id, world)
	local box = known and known.box
	if not box then return nil end
	return box[1], box[2], box[3], box[4]
end

-- Everything that depends on the map's size or position is converted, so the center and the scale in yards don't change.
-- Works between maps of one world, or between the world map and a map on it. Returns false otherwise.
function View.Rebase(id)
	if not (map and id and id ~= map) then return false end
	local world = View.World(map) or View.World(id)
	local n0, w0, n1, w1 = View.Corners(map, world)
	local N0, W0, N1, W1 = View.Corners(id, world)
	local nw, nh, nmost = Art(id)
	if not (n0 and N0 and nw) then return false end
	local function Carry(x, y)
		local north, west = n0 + y * (n1 - n0), w0 + x * (w1 - w0)
		return (west - W0) / (W1 - W0), (north - N0) / (N1 - N0)
	end
	Save()
	cx, cy = Carry(cx, cy)
	if drag then drag.cx, drag.cy = Carry(drag.cx, drag.cy) end
	if want.x then want.x, want.y = Carry(want.x, want.y) end
	vx, vy = vx * (w0 - w1) / (W0 - W1), vy * (n0 - n1) / (N0 - N1)
	s = s * w / (w0 - w1) * (W0 - W1) / nw
	if want.s then want.s = want.s * w / (w0 - w1) * (W0 - W1) / nw end
	if anchor then anchor.x, anchor.y = Carry(anchor.x, anchor.y) end
	View.rebased, View.was = true, map    -- Art.lua fades from the old map's art to the new one
	map, w, h, most = id, nw, nh, nmost
	canvas:SetSize(w, h)
	Limits()
	Lay()
	Tell("map")
	return true
end

-- Sizes and places `frame` as the art of another map of the same world, so it lines up with the map shown. Returns false
-- if the maps aren't in the same world.
function View.LaySheet(frame, id)
	if not map then return false end
	local world, n0, w0, n1, w1 = View.World(map)
	local world2, N0, W0, N1, W1 = View.World(id)
	local aw, ah = Art(id)
	if not (world and world == world2 and aw) then return false end
	local k = s * (w / (w0 - w1)) * ((W0 - W1) / aw)    -- port units per pixel of its art
	local px, py = View.ToPort((W0 - w0) / (w1 - w0), (N0 - n0) / (n1 - n0))
	local sx, sy = px / k, -py / k
	if frame._lsW ~= aw or frame._lsH ~= ah then
		frame._lsW, frame._lsH = aw, ah
		frame:SetSize(aw, ah)
	end
	if frame._lsK ~= k then
		frame._lsK = k
		frame:SetScale(k)
	end
	if not frame._lsInit then
		frame._lsInit = true
		frame:ClearAllPoints()
	end
	if frame._lsX ~= sx or frame._lsY ~= sy then
		frame._lsX, frame._lsY = sx, sy
		frame:SetPoint("TOPLEFT", port, "TOPLEFT", sx, sy)
	end
	return true
end

-- The overlay doesn't count as open, since it always shows the map you're on.
function View.Open(id)
	if using and open and not laid.on then
		View.Show(id)
	else
		pending = id
	end
end

-- `zoom` is a multiple of `fit`. nil keeps the zoom. The view stays there instead of following you (Stray).
function View.Glide(x, y, zoom)
	if not map then return end
	travel, anchor, vx, vy, flight, seek = false, nil, 0, 0, nil, 0
	want.s = zoom and zoom * fit or want.s or s
	want.x, want.y = x, y
	HoldWant()
	settled = false
	Stray()
	View.Wake()
end

-- Moves so all `points` (x, y, x, y ...) are visible, with `edge` of the port free around them. It shows at least `least`
-- of the map each way, and zooms in to at most `most` times `fit`.
local FRAME = { least = 0.2, most = 4, edge = 0.1 }
function View.Frame(points)
	local pw, ph = port and port:GetWidth() or 0, port and port:GetHeight() or 0
	if not (map and w and fit and pw > 0 and ph > 0 and #points >= 2) then return false end
	local x1, x2, y1, y2 = math.huge, -math.huge, math.huge, -math.huge
	for i = 1, #points - 1, 2 do
		x1, x2 = math.min(x1, points[i]), math.max(x2, points[i])
		y1, y2 = math.min(y1, points[i + 1]), math.max(y2, points[i + 1])
	end
	if x2 - x1 < FRAME.least then x1, x2 = (x1 + x2 - FRAME.least) / 2, (x1 + x2 + FRAME.least) / 2 end
	if y2 - y1 < FRAME.least then y1, y2 = (y1 + y2 - FRAME.least) / 2, (y1 + y2 + FRAME.least) / 2 end
	local k = math.min(pw * (1 - 2 * FRAME.edge) / ((x2 - x1) * w), ph * (1 - 2 * FRAME.edge) / ((y2 - y1) * h))
	k = math.max(fit, math.min(fit * FRAME.most, deep or fit * FRAME.most, k))
	View.Glide((x1 + x2) / 2, (y1 + y2) / 2, k / fit)
	return true
end

-- Returns false if you're not on the map shown.
function View.Seek(zoom)
	local x, y = View.PlayerAt(map)
	if not x then return false end
	View.Glide(x, y, zoom)
	seek = GetTime() + SEEK
	astray, stood = false, nil
	lean.soft = true
	return true
end

-- Flying (View.Fly)
--
-- The target is kept in yards when it can be, because Steps.lua may switch maps on the way. Otherwise it's a position on
-- the map shown. Clicking or zooming ends the flight without calling done().
local FLY_LEAST, FLY_MOST, FLY_PER = 0.2, 0.42, 0.035  -- seconds: shortest, longest, and extra per doubling of the zoom

-- Returns the target on the map shown now, and what turns the flight's zoom (f.k0, f.k1) into a canvas scale. nil if the
-- map changed to one where the target can't be placed.
local function Aim(f)
	if f.world then
		local n0, w0, n1, w1 = View.Corners(map, f.world)
		if not n0 then return nil end
		return (f.west - w0) / (w1 - w0), (f.north - n0) / (n1 - n0), (w0 - w1) / w
	end
	if map ~= f.on then return nil end
	return f.x, f.y, 1
end

function View.Fly(id, done)
	if not (using and open and map and id and w) then return false end
	local aw, ah = Art(id)
	if not aw then return false end
	local pw, ph = Room()
	local f = { id = id, done = done, t = 0 }
	local world, n0, w0, n1, w1 = View.World(id)
	local here = View.World(map)
	if id == map then
		f.on, f.x, f.y, f.k1 = map, 0.5, 0.5, fit
	elseif world and (world == here or not here) and View.Corners(map, world) then
		-- Same world, or from the world map. The zoom is in port units per yard.
		f.world, f.north, f.west = world, (n0 + n1) / 2, (w0 + w1) / 2
		f.k1 = math.min(pw / aw, ph / ah) * aw / (w0 - w1)
	else
		local x1, x2, y1, y2 = Rect(id, map)
		if not x1 then return false end
		-- The zoom is a canvas scale.
		f.on, f.x, f.y = map, (x1 + x2) / 2, (y1 + y2) / 2
		f.k1 = math.min(pw / ((x2 - x1) * w), ph / ((y2 - y1) * h))
	end
	local x, y, u = Aim(f)
	f.k0 = s / u
	f.ox, f.oy = (x - cx) * w * s, (y - cy) * h * s
	f.time = math.max(FLY_LEAST, math.min(FLY_MOST, FLY_LEAST + FLY_PER * math.abs(math.log(f.k1 / f.k0) / math.log(2))))
	Save()
	anchor, drag, vx, vy, travel, seek = nil, nil, 0, 0, false, 0
	want.s, want.x, want.y = nil, nil, nil
	settled = false
	flight = f
	Stray()
	View.Wake()
	return true
end

-- Returns the map it's flying to, or nil.
function View.Flying() return flight and flight.id or nil end

-- Moves the flight along. Returns it once it arrives.
local function FlyStep(dt)
	local f = flight
	local x, y, u = Aim(f)
	if not x then
		flight = nil
		return nil
	end
	f.t = math.min(1, f.t + dt / f.time)
	-- Starts fast and slows down.
	local e = 1 - (1 - f.t) ^ 3
	local r = f.k1 / f.k0
	local k = f.k0 * r ^ e
	-- px, py is the target's distance from the port's middle. One point on screen (fx, fy) is in the same place at the
	-- start and the end. Zooming around it keeps the view from swinging sideways. If the zoom barely changes, that point
	-- is too far away, so just slide.
	local px, py
	if math.abs(r - 1) < 0.15 then
		px, py = (1 - e) * f.ox, (1 - e) * f.oy
	else
		local fx, fy = -f.ox * r / (1 - r), -f.oy * r / (1 - r)
		px, py = fx + (f.ox - fx) * k / f.k0, fy + (f.oy - fy) * k / f.k0
	end
	s = k * u
	cx = x - px / (w * s)
	cy = y - py / (h * s)
	want.s = s
	if f.t < 1 then return nil end
	flight = nil
	return f
end

-- True while it flies or goes into or out of a map. You didn't choose what's in the middle then, so don't act on it.
function View.Moving() return flight ~= nil or travel end

-- True while it zooms out.
function View.Outward()
	if flight then return flight.k1 < flight.k0 end
	return want.s ~= nil and want.s < s * 0.999
end

-- Zooms around the mouse, or around the middle if `middle` is set (for gamepads, which have no cursor). While the view
-- follows you, it zooms around you, so it keeps following.
function View.ZoomAt(factor, middle)
	if not map then return end
	flight = nil
	local goal = math.max(Least(), math.min(deep, (want.s or s) * factor))
	if math.abs(goal - (want.s or s)) < 1e-6 then
		if factor < 1 and beyond then beyond() end
		return
	end
	local following = View.Following() and meX ~= nil and not Bare()
	local px, py
	local pw, ph = Room()
	if following then px, py = View.ToPort(meX, meY) elseif middle then px, py = pw / 2, ph / 2 else px, py = CursorPort() end
	travel, vx, vy, seek, chasing = false, 0, 0, 0, false
	anchor = HELD.anchor
	anchor.x, anchor.y, anchor.ox, anchor.oy = cx + (px - pw / 2) / (w * s), cy + (py - ph / 2) / (h * s), px - pw / 2, py - ph / 2
	want.s, want.x, want.y = goal, nil, nil
	touched = GetTime()
	if not following then Stray() end
	settled = false
	View.Wake()
end

-- Loading, frame by frame

local LOAD_MOST = 4         -- seconds to wait for the map's textures before hiding the spinner anyway
local SPIN_AFTER = 0.15     -- seconds before the spinner shows
local SPIN_FADE = Shy.UI.MOTION.slow
local SPIN = 22             -- size of the spinner
local status, statusAlpha = nil, 0      -- the spinner

-- Does the next part of a waiting layer. Returns true when the layer is done.
local function Turn(layer)
	if layer.more then
		layer.more = Part(layer, layer.more)
		if layer.more then return false end
	elseif layer.wait == "open" then
		if loading and loading.zoomed then TellLayer(layer, "scale") end
	elseif Begin(layer) then
		return false
	end
	local opening = layer.wait ~= "again"
	layer.wait = nil
	if opening then TellLayer(layer, "open") end
	return true
end

-- Loads waiting layers until this frame's budget is used up. Returns true if there were any.
local function Serve()
	local from, served = debugprofilestop(), false
	for i = 1, #layers do
		local layer = layers[i]
		while layer.wait do
			if served and debugprofilestop() - from >= LOAD.BUDGET then return true end
			served = true
			Turn(layer)
		end
	end
	return served
end

-- Runs every frame while the map opens: first the layers, then the watchers in a separate frame, then the wait for
-- textures.
local function Load()
	if Serve() then return end
	if not loading.told then
		loading.told = true
		TellWatchers("open")
		laid.hushIn = 0
		return
	end
	if (ns.Art == nil or ns.Art.Loaded()) or GetTime() - loading.at > LOAD_MOST then
		seen.came = (GetTime() - loading.at) * 1000
		loading = nil
	end
end

local function Spin(dt)
	local want = loading and GetTime() - loading.at >= SPIN_AFTER and 1 or 0
	if statusAlpha == want then return end
	statusAlpha = want > statusAlpha and math.min(1, statusAlpha + dt / SPIN_FADE) or math.max(0, statusAlpha - dt / SPIN_FADE)
	status:SetAlpha(statusAlpha)
	status:SetShown(statusAlpha > 0)
end

-- Every frame

-- Moves the view toward you, or a little ahead of you (lean). When the whole map shows, there's nowhere to move.
local function Follow()
	if not Follows() or Bare() or drag or flight or anchor or travel or vx ~= 0 or vy ~= 0 then return end
	if want.x and not chasing then return end
	if not meX then return end
	local pw, ph = Room()
	if astray then
		if not stood or stood.map ~= map then
			stood = HELD.Stood(map, meX, meY)
			return
		end
		local px, py = View.ToPort(meX, meY)
		local mx, my = pw * FOLLOW_EDGE, ph * FOLLOW_EDGE
		if px >= mx and px <= pw - mx and py >= my and py <= ph - my then return end
		local dx, dy = (meX - stood.x) * w * s, (meY - stood.y) * h * s
		local walk = math.min(pw, ph) * FOLLOW_WALK
		local _, _, w0, _, w1 = View.World(map)
		if w0 and w1 and w0 ~= w1 then walk = math.min(walk, FOLLOW_YARDS * w * s / math.abs(w0 - w1)) end
		if dx * dx + dy * dy < walk * walk then return end
		astray, stood = false, nil
	end
	if s < fit * 1.05 and not Free() then return end
	local ox, oy = lean.Now()
	local hx, hy = Hold(meX + ox, w * s, "x"), Hold(meY + oy, h * s, "y")
	if math.abs(hx - cx) * w * s < 0.5 and math.abs(hy - cy) * h * s < 0.5 then return end
	want.x, want.y, chasing, settled = hx, hy, true, false
end

-- Returns 1 by day, 0 at night, and in between at dawn and dusk, by the game's clock. The overlay has an opacity for
-- each, because a map looks brighter over a dark world.
local function Daylight()
	local hour, minute = GetGameTime()
	local t, dawn, dusk = hour + minute / 60, OVERLAY.DAWN, OVERLAY.DUSK
	if t < dawn[1] or t >= dusk[2] then return 0 end
	if t < dawn[2] then return (t - dawn[1]) / (dawn[2] - dawn[1]) end
	if t < dusk[1] then return 1 end
	return 1 - (t - dusk[1]) / (dusk[2] - dusk[1])
end

-- Sets the overlay's opacity. Pins have a separate setting, but are never fainter than the map.
local function Fade()
	local night, day, light = T.db.overlayNight, T.db.overlayOpacity, Daylight()
	local ground = night + (day - night) * light
	cover:SetAlpha(ground)
	laid.over:SetAlpha(math.max(ground, T.db.overlayMarks * (OVERLAY.MARKS_NIGHT + (1 - OVERLAY.MARKS_NIGHT) * light)))
end

function View.Faint()
	if port then Fade() end
end

-- Runs the overlay's timers. Returns true if it switched to another map because you left the one shown.
local function OverlayStep(dt)
	-- dt is too short if the view stopped updating for a while.
	local now = GetTime()
	dt = math.max(dt, now - (laid.stepAt or now))
	laid.stepAt = now
	laid.hushIn = laid.hushIn - dt
	if laid.hushIn <= 0 then Quiet() end
	laid.zoneIn = laid.zoneIn - dt
	if laid.zoneIn > 0 then return false end
	laid.zoneIn = OVERLAY.ZONE_LOOK
	Fade()
	local zone = not meX and not flight and MapUtil.GetDisplayableMapForPlayer()
	return zone ~= nil and zone ~= false and zone ~= map and View.Show(zone, "here")
end

-- Records a frame's time (see `seen`). The first one after opening is skipped, because it's from the frame before.
local function Seen(ms)
	local since = seen.since
	if not since then
		seen.n, seen.ms = seen.n + 1, seen.ms + ms
		if ms > seen.most then seen.most = ms end
		return
	end
	since = since + 1
	seen.since = since
	if since > 1 then seen.after[since - 1] = ms end
	if since <= seen.AFTER then return end
	seen.since = nil
	local worst = 0
	for i = 1, seen.AFTER do worst = math.max(worst, seen.after[i] or 0) end
	local hitch = Shy.HITCH and Shy.HITCH.frame
	if Shy.Spike and hitch and worst >= hitch then
		local a = seen.after
		Shy.Spike("the map opening", worst, ("its first frames %.0f, %.0f, %.0f, %.0f, %.0f, %.0f ms"):format(
			a[1] or 0, a[2] or 0, a[3] or 0, a[4] or 0, a[5] or 0, a[6] or 0))
	end
end

if Shy.Counters then
	Shy.Counters("The map's frames", function(row)
		row("Frames open", seen.n)
		row("A frame open, ms", seen.n > 0 and math.floor(seen.ms / seen.n * 10 + 0.5) / 10 or 0)
		row("Longest frame open, ms", math.floor(seen.most + 0.5))
		for i = 1, seen.AFTER do row(("Frame %d after the last opening, ms"):format(i), math.floor((seen.after[i] or 0) + 0.5)) end
		row("Last opening until all came in, ms", seen.came and math.floor(seen.came + 0.5) or "not yet")
	end, { reset = function() seen.n, seen.ms, seen.most = 0, 0, 0 end })
end

local Step
-- Returns true to run again next frame.
local function Tick(dt)
	roomW, roomH = math.max(port:GetWidth(), 1), math.max(port:GetHeight(), 1)
	HELD.frameMap = nil
	local ok, more = pcall(Step, dt)
	roomW, roomH, HELD.frameMap = nil, nil, nil
	if not ok then
		geterrorhandler()(more)
		return false
	end
	return more
end

-- Combines what a layer's Tick returned with the soonest time so far. 0 means next frame, nil means never.
local function Asked(more, soonest)
	if more == true then return 0 end
	if type(more) == "number" then
		if more < wake.SOON then return 0 end
		if not soonest or more < soonest then return more end
	end
	return soonest
end

-- Returns true if something is still moving, fading or loading.
local function Moves()
	if drag or flight or anchor or want.x or travel or fading or loading or LOAD.coming or seen.since then return true end
	if vx ~= 0 or vy ~= 0 or (want.s and s ~= want.s) then return true end
	if marksAlpha ~= (Bare() and 0 or 1) or focus.alpha ~= (focus.on and FOCUS.CROWD or 1) then return true end
	if statusAlpha ~= 0 then return true end
	if Follows() and not astray and (lean.x ~= lean.tx or lean.y ~= lean.ty
		or (T.db.followSmart and lean.world ~= nil and (lean.vn ~= 0 or lean.vw ~= 0))) then
		return true
	end
	return false
end

-- Runs every layer's Tick and returns the soonest time any wants to run again (see Asked). A layer that asked for a delay
-- is skipped until then, and gets the full elapsed time.
local function Ticks(dt)
	-- Layers are only timed separately while ShyMonitor asks for it.
	local detail = Shy.ClockDetail()
	local from = debugprofilestop()
	local now = GetTime()
	local moving = Shy.Moving()
	if moving and not wake.wasMoving then wake.Reset() end
	wake.wasMoving = moving
	local soonest
	for i = 1, #ticking do
		local layer = ticking[i]
		if layer.tickAt and now < layer.tickAt then
			layer.skipped = true
			soonest = Asked(layer.tickAt - now, soonest)
		else
			local stepDt = layer.skipped and layer.lastTick and math.max(dt, now - layer.lastTick) or dt
			layer.tickAt, layer.skipped, layer.lastTick = nil, nil, now
			local ok, more = pcall(layer.Tick, stepDt)
			if ok then
				soonest = Asked(more, soonest)
				if type(more) == "number" and more >= wake.SOON then
					layer.tickAt = now + more
				end
			else
				geterrorhandler()(more)
			end
			if detail then
				local at = debugprofilestop()
				LayerClock(layer, "each frame"):Lap(at - from)
				from = at
			end
		end
	end
	if not detail then Clock("layers each frame", debugprofilestop() - from) end
	return soonest
end

-- Decides if the view runs next frame. If not, it sets a timer for the soonest time a layer asked for.
local function Again(soonest)
	local now = GetTime()
	if Shy.Moving() then wake.moved = now end
	if Moves() then wake.stirred = now end
	if soonest == 0 or now - (wake.moved or 0) < wake.TAIL or now - (wake.stirred or 0) < wake.SETTLE then
		laid.resting = false
		return true
	end
	if laid.on then
		if not laid.resting then
			laid.resting = true
			Quiet()
		end
		local next = math.max(0, laid.quietAt + OVERLAY.REST - now)
		soonest = soonest and math.min(soonest, next) or next
	end
	if not soonest then return false end
	if soonest < wake.SOON then
		laid.resting = false
		return true
	end
	wake.In(soonest)
	return false
end

function Step(dt)
	if not (using and open and map) then return false end
	Seen(dt * 1000)
	local pw, ph = Room()
	local moved, scaled = false, false
	local landed
	local lx, ly = Shy.Maps.You(map)
	HELD.frameMap, HELD.frameX, HELD.frameY = map, lx, ly
	if lx and lx >= 0 and lx <= 1 and ly >= 0 and ly <= 1 then
		meX, meY = lx, ly
	else
		meX, meY = nil, nil
	end

	if laid.on and OverlayStep(dt) then return true end

	if drag then
		local px, py = CursorPort()
		local dx, dy = px - drag.px, py - drag.py
		if not drag.moved and dx * dx + dy * dy > CLICK then
			drag.moved = true
			touched = GetTime()
			Stray()
		end
		if drag.moved then
			local nx = Hold(drag.cx - dx / (w * s), w * s, "x", meX)
			local ny = Hold(drag.cy - dy / (h * s), h * s, "y", meY)
			if dt > 0 then
				vx = vx * 0.5 + (nx - cx) / dt * 0.5
				vy = vy * 0.5 + (ny - cy) / dt * 0.5
			end
			cx, cy, moved = nx, ny, true
			touched = GetTime()
		end
	elseif flight then
		landed = FlyStep(dt)
		moved, scaled = true, true
	elseif vx ~= 0 or vy ~= 0 then
		cx, cy = cx + vx * dt, cy + vy * dt
		local k = math.exp(-dt * GLIDE)
		vx, vy = vx * k, vy * k
		if math.abs(vx) + math.abs(vy) < 0.002 then vx, vy = 0, 0 end
		moved = true
	end

	if want.s and s ~= want.s then
		if math.abs(s - want.s) < want.s * 0.0005 then s = want.s else s = Ease(s, want.s, dt, ZOOM_SPEED) end
		scaled = true
	end
	if anchor then
		cx = anchor.x - anchor.ox / (w * s)
		cy = anchor.y - anchor.oy / (h * s)
		moved = true
		if not scaled then anchor = nil end
	elseif want.x and not drag then
		-- View.Seek
		if meX and GetTime() < seek then want.x, want.y = meX, meY end
		cx, cy = Ease(cx, want.x, dt, PAN_SPEED), Ease(cy, want.y, dt, PAN_SPEED)
		if math.abs(cx - want.x) * w * s < 0.3 and math.abs(cy - want.y) * h * s < 0.3 then
			cx, cy, want.x, want.y, seek, chasing = want.x, want.y, nil, nil, 0, false
		end
		moved = true
	end
	if travel and not scaled and not want.x then travel = false end
	if not (travel or flight) then
		local hx, hy = Hold(cx, w * s, "x", meX), Hold(cy, h * s, "y", meY)
		if hx ~= cx or hy ~= cy then
			if hx ~= cx then vx = 0 end
			if hy ~= cy then vy = 0 end
			cx, cy, moved = hx, hy, true
		end
	end
	if moved or scaled then Lay() end
	if scaled then Tell("scale") elseif moved then Tell("pan") end
	if landed and landed.done then
		local ok, err = pcall(landed.done)
		if not ok then geterrorhandler()(err) end
	end

	local still = not (drag or anchor or want.x or scaled or vx ~= 0 or vy ~= 0)
	if still and not settled then Save() end
	settled = still
	Follow()

	if fading then
		local a = canvas:GetAlpha()
		if (ns.Art and ns.Art.Loaded()) or GetTime() - shownAt > 0.5 then
			a = math.min(1, a + dt / FADE)
			canvas:SetAlpha(a)
		end
		if a >= 1 then fading = false end
	end
	local marked = Bare() and 0 or 1
	if marksAlpha ~= marked then
		local step = dt / MARKS_FADE
		Marks(marked > marksAlpha and math.min(marked, marksAlpha + step) or math.max(marked, marksAlpha - step))
	end
	local crowded = focus.on and FOCUS.CROWD or 1
	if focus.alpha ~= crowded then
		local step = dt * (1 - FOCUS.CROWD) / FOCUS.FADE
		Crowd(crowded > focus.alpha and math.min(crowded, focus.alpha + step) or math.max(crowded, focus.alpha - step))
	end

	local soonest = Ticks(dt)
	if loading then
		Load()
	elseif LOAD.coming then
		LOAD.coming = Serve()
	end
	Spin(dt)
	return Again(soonest)
end

-- The mouse

local function Click(button)
	local x, y = View.Cursor()
	if ns.Nav and ns.Nav.Click(button, x, y) then return end
	if button == "LeftButton" and x then
		local now = GetTime()
		if now - lastClick < DOUBLE then
			lastClick = 0
			View.ZoomAt(2)
		else
			lastClick = now
		end
	end
end

-- For drawing on the map. While a pen is set, the left button calls fn("down") and fn("up") instead of moving the map,
-- and dragging with the right button moves it. A right-click still zooms out.
local pen
function View.SetPen(fn) pen = fn end
function View.Pen() return pen end

-- A mouse button was released.
local function Let(button)
	if button == "LeftButton" and pen then
		pen("up")
		return
	end
	if button == "RightButton" and drag and drag.right then
		local d = drag
		drag, View.right = nil, nil
		if not d.moved then
			vx, vy = 0, 0
			Click(button)
		elseif GetTime() - touched > 0.08 then
			vx, vy = 0, 0
		end
		return
	end
	if button == "LeftButton" then
		local d = drag
		drag = nil
		if not d then return end
		if d.moved then
			-- If you held it still before letting go, it doesn't keep sliding.
			if GetTime() - touched > 0.08 then vx, vy = 0, 0 end
		else
			vx, vy = 0, 0
			Click(button)
		end
	elseif button == "RightButton" then
		local d = View.right
		View.right = nil
		if d then
			local px, py = CursorPort()
			local dx, dy = px - d[1], py - d[2]
			if dx * dx + dy * dy <= CLICK then Click(button) end
		end
	end
end

local function Build()
	rest = CreateFrame("Frame", nil, UIParent)
	rest:SetSize(REST[1], REST[2])
	rest:SetPoint("CENTER")
	rest:Hide()
	port = CreateFrame("Frame", nil, rest)
	port:SetAllPoints(rest)
	port:SetFrameLevel(LEVEL)
	port:SetClipsChildren(true)
	port:EnableMouse(true)
	port:EnableMouseWheel(true)
	port:Hide()
	back = port:CreateTexture(nil, "BACKGROUND", nil, -8)
	back:SetAllPoints()
	View.Ground(nil)
	canvas = CreateFrame("Frame", nil, port)
	canvas:SetFrameLevel(LEVEL + 1)
	canvas:SetSize(1, 1)
	marks = CreateFrame("Frame", nil, canvas)
	marks:SetAllPoints()
	marks:SetFrameLevel(LEVEL + 1)
	for _, key in ipairs({ "crowd", "lift" }) do
		local frame = CreateFrame("Frame", nil, marks)
		frame:SetAllPoints()
		frame:SetFrameLevel(LEVEL + 1)
		focus[key] = frame
	end
	-- The highlight is the lowest thing the veil must stay under.
	local veil = CreateFrame("Frame", nil, port)
	veil:SetAllPoints()
	veil:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_MAP_HIGHLIGHT") - 1)
	veil:EnableMouse(false)
	local all = veil:CreateTexture(nil, "BACKGROUND")
	all:SetAllPoints()
	all:SetColorTexture(0, 0, 0, FOCUS.DIM)
	for _, edge in ipairs({ { "LEFT", "HORIZONTAL", FOCUS.EDGE, 0 }, { "RIGHT", "HORIZONTAL", 0, FOCUS.EDGE },
		{ "BOTTOM", "VERTICAL", FOCUS.EDGE, 0 }, { "TOP", "VERTICAL", 0, FOCUS.EDGE } }) do
		local band = veil:CreateTexture(nil, "BORDER")
		band:SetColorTexture(1, 1, 1, 1)
		Shy.Gradient(band, edge[2], 0, 0, 0, edge[3], 0, 0, 0, edge[4])
		band:SetPoint(edge[1])
		if edge[2] == "HORIZONTAL" then
			band:SetPoint("TOP")
			band:SetPoint("BOTTOM")
		else
			band:SetPoint("LEFT")
			band:SetPoint("RIGHT")
		end
		veil[edge[1]] = band
	end
	veil:SetScript("OnSizeChanged", function(self, wide, tall)
		self.LEFT:SetWidth(wide * FOCUS.REACH)
		self.RIGHT:SetWidth(wide * FOCUS.REACH)
		self.TOP:SetHeight(tall * FOCUS.REACH)
		self.BOTTOM:SetHeight(tall * FOCUS.REACH)
	end)
	veil:SetAlpha(0)
	veil:Hide()
	focus.veil = veil
	-- Not a child of the port, so it stays behind when the port moves to the overlay.
	chrome = CreateFrame("Frame", nil, rest)
	chrome:SetAllPoints(rest)
	chrome:SetFrameLevel(LEVEL)
	chrome:EnableMouse(false)
	chrome:Hide()
	cover = CreateFrame("Frame", nil, UIParent)
	cover:SetAllPoints(UIParent)
	cover:SetFrameStrata("BACKGROUND")
	cover:EnableMouse(false)
	-- Draws everything first and then fades it as one image. Without this, overlapping textures would each be faded and the
	-- map would look too solid.
	cover:SetIsFrameBuffer(true)
	cover:Hide()
	laid.over = CreateFrame("Frame", nil, UIParent)
	laid.over:SetAllPoints(UIParent)
	laid.over:SetFrameStrata("BACKGROUND")
	laid.over:SetFrameLevel(cover:GetFrameLevel() + 1)
	laid.over:EnableMouse(false)
	laid.over:SetIsFrameBuffer(true)
	laid.over:Hide()
	-- The spinner.
	status = CreateFrame("Frame", nil, chrome)
	status:SetSize(SPIN * 3, SPIN * 3)
	status:SetPoint("BOTTOM", chrome, "BOTTOM", 0, SPIN)
	status:SetFrameLevel(View.Level("PIN_FRAME_LEVEL_TOPMOST") + 100)
	status:EnableMouse(false)
	local shade = status:CreateTexture(nil, "BACKGROUND")
	shade:SetTexture(Shy.MEDIA .. "Glow")
	shade:SetVertexColor(0, 0, 0, 0.5)
	shade:SetAllPoints()
	Shy.UI.Spinner(status, SPIN):SetPoint("CENTER")
	status:SetAlpha(0)
	status:Hide()

	wake.driver = Shy.Driver(port, "view: each frame", Tick, true)
	port:SetScript("OnMouseDown", function(_, button)
		if not map then return end
		View.Wake()
		if button == "LeftButton" and pen then
			pen("down")
		elseif button == "LeftButton" or (button == "RightButton" and pen) then
			local px, py = CursorPort()
			local d = HELD.drag
			d.px, d.py, d.cx, d.cy, d.moved, d.right = px, py, cx, cy, false, button == "RightButton"
			drag = d
			vx, vy, anchor, travel, flight, seek, chasing = 0, 0, nil, false, nil, 0, false
			want.x, want.y = nil, nil
			want.s = s
		elseif button == "RightButton" then
			local rx, ry = CursorPort()
			HELD.right[1], HELD.right[2] = rx, ry
			View.right = HELD.right
		end
	end)
	port:SetScript("OnMouseUp", function(_, button)
		View.Wake()
		Let(button)
	end)
	port:SetScript("OnMouseWheel", function(_, delta) View.ZoomAt(WHEEL ^ delta) end)
	port:SetScript("OnSizeChanged", function()
		if not map then return end
		local pw, ph = Room()
		if HELD.sizeW == pw and HELD.sizeH == ph then return end
		HELD.sizeW, HELD.sizeH = pw, ph
		local zoom, goal = s / fit, (want.s or s) / fit
		Limits()
		s, want.s = zoom * fit, goal * fit
		HoldWant()
		Lay()
		if open then Tell("size") end
	end)
end

-- Opening and closing

-- True for a zone or a map inside one, like a city or cave.
local function ZoneOrIn(id)
	local info = Shy.MapInfo(id)
	return info ~= nil and info.mapType > Enum.UIMapType.Continent
end

local function Opened()
	if not using then return end
	local zone = MapUtil.GetDisplayableMapForPlayer()
	local last = T.db.last[ns.Me()]
	local shown
	-- `open` is still false here, so View.Show doesn't save the old map or tell the layers.
	astray, stood, chasing = false, nil, false
	if laid.on then
		-- The last map if you're on it, or else your zone. `pending` is only for the window.
		shown = T.db.remember and last and last.map and View.PlayerAt(last.map) ~= nil and View.Show(last.map, "here")
	elseif pending then
		shown = View.Show(pending)
		pending = nil
	elseif T.db.remember and last and last.zone == zone and last.map then
		if T.db.follow then
			-- Opens on you, at the last zoom. If you last looked at a continent or the world, it opens on your zone.
			shown = ZoneOrIn(last.map) and View.PlayerAt(last.map) ~= nil and View.Show(last.map, "here")
		else
			shown = View.Show(last.map)
			astray = last.astray == true
		end
	end
	if not shown then View.Show(zone, "home") end
	local from = debugprofilestop()
	-- `open` is still false, so this clears layers that can't be reused.
	for i = 1, #layers do
		local layer = layers[i]
		if layer.later and layer.on ~= nil and not Kept(layer) then LayNow(layer) end
	end
	HELD.sizeW, HELD.sizeH = Room()
	wake.Reset(true)
	open = true
	touched = 0
	seen.since = 0
	wipe(seen.after)
	-- See "Loading" above.
	loading = LOAD.state
	loading.told = false
	loading.at = GetTime()
	loading.zoomed = not (LOAD.s and math.abs(LOAD.s - s) <= LOAD.s * LOAD.SAME)
	for i = 1, #layers do
		local layer = layers[i]
		if layer.later then
			layer.wait = layer.on ~= nil and "open" or "map"
		else
			LayNow(layer)
			TellLayer(layer, "open")
		end
	end
	LOAD.s = s
	-- If the textures are already loaded, skip the fade.
	if ns.Art and ns.Art.Loaded() then
		canvas:SetAlpha(1)
		fading = false
	end
	Clock("opening, at once", debugprofilestop() - from)
end

local function Closed()
	if map and open then
		Save()
		local me = ns.Me()
		local kept = T.db.last[me]
		if kept then
			kept.map, kept.zone, kept.astray = map, MapUtil.GetDisplayableMapForPlayer(), astray
		else
			T.db.last[me] = { map = map, zone = MapUtil.GetDisplayableMapForPlayer(), astray = astray }
		end
	end
	open, drag, vx, vy, anchor, flight = false, nil, 0, 0, nil, nil
	focus.on = false
	Crowd(1)
	loading, statusAlpha, LOAD.coming = nil, 0, false
	status:SetAlpha(0)
	status:Hide()
	Tell("close")
	-- Clear `later` layers, so the next opening doesn't show old pins for a moment. Kept ones stay if they're complete.
	for i = 1, #layers do
		local layer = layers[i]
		local kept = layer.keep and layer.on ~= nil and not layer.more and not layer.wait
		layer.wait = nil
		if layer.later and not kept then LayNow(layer) end
	end
end

-- The map window (Window.lua). While it's closed, View.Strip and View.Window return a hidden frame.
local hosts = {}

-- fn(open) runs after the window opens or closes, to move frames to the new View.Strip().
function View.OnHost(fn) hosts[#hosts + 1] = fn end
-- The parent for the buttons and crumbs along the window's top.
function View.Strip() return own and own.strip or rest end
function View.Window() return own and own.box or rest end
function View.Own() return own ~= nil end

local function Chrome()
	local window = own and own.box or rest
	chrome:SetParent(window)
	chrome:ClearAllPoints()
	chrome:SetAllPoints(own and own.well or rest)
	chrome:SetFrameStrata(window:GetFrameStrata())
	chrome:SetFrameLevel(LEVEL)
	for i = 1, #hosts do
		local ok, err = pcall(hosts[i], own ~= nil)
		if not ok then geterrorhandler()(err) end
	end
end

-- The overlay

-- Moves the port to the overlay, or back to the window or the hidden frame.
local function Lodge(on)
	laid.on = on
	local window = own and own.box or rest
	local home = on and cover or window
	port:SetParent(home)
	port:ClearAllPoints()
	port:SetAllPoints(on and cover or (own and own.well) or rest)
	port:SetFrameStrata(home:GetFrameStrata())
	port:SetFrameLevel(LEVEL)
	-- On the overlay, `marks` has another parent so it can have another opacity. It then no longer gets the canvas's scale,
	-- so Lay sets it.
	marks:SetParent(on and laid.over or canvas)
	marks:ClearAllPoints()
	marks:SetAllPoints(canvas)
	marks._s = on and s or 1
	marks:SetScale(marks._s)
	marks:SetFrameStrata(home:GetFrameStrata())
	marks:SetFrameLevel(LEVEL + 1)
	back:SetShown(not on)
	cover:SetShown(on)
	laid.over:SetShown(on)
	if on then
		laid.zoneIn, laid.stepAt = OVERLAY.ZONE_LOOK, nil
		Quiet()
	else
		Unquiet()
	end
end

-- Shows or hides the overlay. It shows while the setting is on and the window is closed.
local function Home()
	if not port then return end
	Fade()
	local want = using and T.db.overlay == true and not own
	if want == laid.on then return end
	if want then
		Lodge(true)
		Opened()
	else
		if open then Closed() end
		Lodge(false)
	end
end

-- Window.lua calls this with { box, well, strip } when it opens, and nil when it closes. `well` is the map area and
-- `strip` the bar along the top.
function View.Host(to)
	if not port or (to and own and own.box == to.box) or (not to and not own) then return end
	if open then Closed() end
	if laid.on then Lodge(false) end
	own = to
	Lodge(false)
	Chrome()
	if not using then return end
	if own then Opened() else Home() end
end

-- Turns the whole view on or off (T.db.on).
local function Use(on)
	if on == using or not port then return end
	if not on and laid.on then
		if open then Closed() end
		Lodge(false)
	end
	using = on
	if not on and own then
		own = nil
		Lodge(false)
		Chrome()
	end
	chrome:SetShown(on)
	port:SetShown(on)
	if not on then
		-- Layers miss changes while it's off, so none can be reused.
		loading, LOAD.coming = nil, false
		for _, layer in ipairs(layers) do
			layer.wait, layer.more = nil, nil
			if layer.on ~= nil then layer.stale = true end
		end
	end
	Tell("use")
	if on and own then
		Opened()
	elseif on then
		Home()
	else
		open = false
	end
	Shy:Fire("SHY_MAPS", on)
end

local function Apply()
	if not port then Build() end
	Use(T.db.on == true)
	Home()
end

ns.OnApply(Apply)

local events = CreateFrame("Frame")
events:RegisterEvent("GLOBAL_MOUSE_DOWN")
events:RegisterEvent("GLOBAL_MOUSE_UP")
for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, name)
	if event:find("^ZONE") then
		if using and open and laid.on then
			laid.zoneIn = 0
			View.Wake()
		end
		return
	end
	-- A click on anything can change the map.
	if using and open then View.Wake(wake.CURSOR) end
	-- Sometimes the game never calls OnMouseUp. Releasing a button twice does no harm.
	if event == "GLOBAL_MOUSE_UP" and (pen and name == "LeftButton"
		or drag and name == (drag.right and "RightButton" or "LeftButton")) then
		Let(name)
	end
end)

-- Update while the mouse moves over the map, and once more when it leaves.
Shy.Hover.OnCursor(function()
	local over = port:IsMouseOver()
	if not (over or wake.over) then return end
	wake.over = over
	wake.Driver(wake.CURSOR)
end, function()
	return using and open and port ~= nil and not laid.on
end)

-- The same methods as Blizzard's WorldMapFrame, so other addons can use either map (Shy.addons.Maps:View()).

function View:GetCanvas() return focus.crowd end
function View:GetCanvasContainer() return port end
-- Not in WorldMapFrame. The parent for things over the map window that don't belong on the overlay.
function View:GetOverContainer() return chrome end
function View:GetCanvasScale() return s end
function View:GetCanvasZoomPercent() return View.Zoom() end
function View:GetMapID() return map end
function View:IsShown() return using and open end
function View:GetPinFrameLevel(name) return View.Level(name) end
-- Not in WorldMapFrame. Returns how far past the map's edges you can see at this zoom, as a fraction of the map. Lines
-- that leave the map must be drawn that far.
function View:GetBeyond()
	if not (map and w and Free()) then return 0 end
	local pw, ph = Room()
	return FREE_REACH + math.max(pw / (w * s), ph / (h * s)) / 2
end

local levels = { GetValidFrameLevel = function(_, name) return View.Level(name) end }
function View:GetPinFrameLevelsManager() return levels end

function View:GetNormalizedCursorPosition()
	if not map then return 0, 0 end
	local px, py = CursorPort()
	local pw, ph = Room()
	local x, y = cx + (px - pw / 2) / (w * s), cy + (py - ph / 2) / (h * s)
	return math.max(0, math.min(1, x)), math.max(0, math.min(1, y))
end
