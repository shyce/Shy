-- Shy.Work: stops and resumes the addons' background work, shows a route that was worked out before, and works routes
-- out ahead of time. For staging a scene, for previews, and for any moment that must not stutter.
--
-- Background work is what an addon spreads over frames. It comes in kinds:
--   "route"   ways and journeys (ShyWay). Holding it holds "guide" too, because the guide asks for ways.
--   "guide"   the quest guide's next route, its stops and distances (ShyQuest)
--   "ahead"   pages, pins and data prepared before they're needed
--   "scan"    the auction house and farm scans
--   "paint"   repaints (Shy.Turns). Can't be held, or frames would stay half painted. Only Busy reports it.
--
-- An owner is what a hold, a route or a wait belongs to. When it ends, everything it asked for ends too:
--   an addon (Shy:NewAddon)   ends when it's turned off
--   a frame                   ends when it hides, in combat too. It must be visible to begin with.
--   a string                  only ends by Release, SetRoute(owner, nil) or a reload
-- Nothing here is saved, so nothing is held after a reload.
--
-- Hold and resume
--   Shy.Work.Hold(owner, kind, ...) -> true, or false and why
--                           These kinds stop, or all of them if none is named. What's on screen stays. An owner can call
--                           it again to hold more kinds.
--   Shy.Work.Release(owner[, fresh])
--                           Ends the holds of that owner. Work goes on once no owner holds its kind. fresh: it starts over
--                           instead of going on from where it stopped.
--   Shy.Work.Held([kind]) -> bool, owner     any kind if none is named
--
-- Show a route
--   Shy.Work.SetRoute(owner, route) -> true, or false and why
--                           The line on the maps, the arrow, the distance and the guide's card show this route. It stays
--                           through level-ups and zone changes. nil: back to the real one. With several owners the last
--                           one set shows, and the one before comes back when it's cleared. A route with another version
--                           or from another zone than you're in is refused, and what was shown stays.
--   Shy.Work.Route() -> route, owner         the one that shows, or nil
--   route = { v = 1, world, zone, level, seconds,
--             points = { north, west, height, north, west, height, ... },     yards. height: false if not known
--             water = { [n] = true }, look = { [n] = level }, lift = { [n] = true }, drop = { [n] = true },
--                           all optional, by point number, as in ShyWay's ways (Ground.lua)
--             step = { title, lines = { text, ... }, kind, icon } }
--                           What the card and arrow say at the end of the route. kind: "pickup", "turnin", or one of
--                           the guide's tones for something to do ("kill", "loot", "gather", "talk", "go"). icon: a
--                           sign for places ("train", "flight", "home", ...), used instead of kind.
--   It's plain data: save it anywhere and set it again later. Don't change it while it's set.
--
-- Work a route out ahead
--   Shy.Work.Plan(ask, done) -> plan         plan:Cancel() stops it, and done is never called
--   ask = { from, to, step, level, zone, now, frames }     all optional
--     from, to    { north, west, world, up }. from: where you are. to: the guide's next stop.
--     step        what to show at the end, as in route.step. nil: the guide's step at your current level. The guide
--                 can't tell which step it would show at another level, so with another level name step and to.
--     level       work it out as if you were this level: it decides which mobs the way avoids. While such a plan is
--                 being worked out, "route" is held, because other answers would be for the wrong level.
--     zone        the zone map the route starts in. Only needed if it isn't found from the position.
--     now         true: the whole way in this frame, however long that takes
--     frames      done within this many frames. What's left is done in the last one.
--   done(route), or done(nil, why)
--   Plans are worked out while "route" is held too.
--
-- Wait until all is done
--   Shy.Work.Busy([kind]) -> kind, what      something is still being worked out, else nil. Held work doesn't count.
--   Shy.Work.WhenReady(owner, fn[, kind])    calls fn once, after two frames in a row in which nothing was busy
--
-- Join in
--   Shy.Work.Kind(kind, spec)                any addon can add work to a kind. All fields are optional:
--     spec.hold(on, fresh)    stop or go on. Called when the first hold begins and after the last one ends.
--     spec.busy() -> what     a short text while there's work left, else nil
--     spec.show(route)        a route was set, or nil when the last one was cleared
--     spec.lead() -> step, to          "guide": the step to do now and its place
--     spec.plan(ask) -> job, or nil and why     "route": starts a plan. job.Step(ms) -> true once done, then route or
--                             nil, why. ms nil: all of it now. job.End() is called once it's done or cancelled.
--   Shy.Work.Frame(kind, frame, what)        joins a frame that works in OnUpdate and hides when it's done
--   Shy.Work.Driver(kind, driver, what)      joins a Shy.Driver
--                           what: the text for `busy`, or a function that returns it, nil while the work waits
--   Shy.Work.Ways(way)                       a table that answers as Shy.Way does. Its Trail, Trailed, Trailing and Ask
--                                            are replaced while a route is set.
-- Without a hold, a route, a plan or a wait, this file runs nothing.

local Shy = Shy

local Work = {}
Shy.Work = Work

Work.VERSION = 1             -- route.v. Goes up when the format changes
local PLAN_MS = 2            -- milliseconds a frame for a plan
local HURRY_MS = 5           -- the same for one with `frames`
local ENDS = 2               -- yards from the route's last point that still count as its end
local OFF = 60               -- yards off the route before all of it is searched for the nearest stretch
local AHEAD = 60             -- yards ahead of you in which the nearest stretch is looked for
local FOOT = 7               -- running speed, yards a second

-- In the order work goes on. Holds begin in the reverse order, so nobody asks a kind that already stopped.
local KINDS = { "route", "guide", "ahead", "scan", "paint" }
local NEEDS = { route = "guide" }          -- a kind -> the one held with it
local FIXED = { paint = true }             -- kinds that can't be held

local specs, counts, freshly = {}, {}, {}  -- by kind: the specs that joined, the number of holds, and `fresh` so far
for _, kind in ipairs(KINDS) do specs[kind], counts[kind] = {}, 0 end
local holds = {}                           -- owner -> { [kind] = true }

local function Call(fn, ...)
	if not fn then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if ok then return a, b, c end
	geterrorhandler()(a)
	return nil
end

-- Owners

local function IsFrame(owner)
	return type(owner) == "table" and type(owner.GetObjectType) == "function" and type(owner.IsVisible) == "function"
end

-- A child of the frame hides with it. Unlike a hook, it still works if that frame's OnHide script is replaced.
local watchers = setmetatable({}, { __mode = "k" })
local End
local function Owner(owner)
	if type(owner) == "string" then return true end
	if type(owner) ~= "table" then return false, "no owner" end
	if IsFrame(owner) then
		if not owner:IsVisible() then return false, "the owner is hidden" end
		if not watchers[owner] then
			local watcher = CreateFrame("Frame", nil, owner)
			watcher:SetScript("OnHide", function() End(owner) end)
			watchers[owner] = watcher
		end
		return true
	end
	if owner.asleep then return false, "the owner is turned off" end
	return true
end

-- Hold and resume

local function Turn(kind, on)
	local fresh = freshly[kind]
	freshly[kind] = nil
	for _, spec in ipairs(specs[kind]) do Call(spec.hold, on, fresh) end
end

local function Holds(owner, kind)
	local mine = holds[owner]
	if not mine then
		mine = {}
		holds[owner] = mine
	end
	if mine[kind] then return end
	mine[kind] = true
	counts[kind] = counts[kind] + 1
	if counts[kind] == 1 then Turn(kind, true) end
end

function Work.Hold(owner, ...)
	local ok, why = Owner(owner)
	if not ok then return false, why end
	local want, count = {}, select("#", ...)
	for i = 1, count do
		local kind = select(i, ...)
		if not specs[kind] then return false, "no such kind: " .. tostring(kind) end
		if FIXED[kind] then return false, kind .. " can't be held" end
		want[kind] = true
		if NEEDS[kind] then want[NEEDS[kind]] = true end
	end
	for i = #KINDS, 1, -1 do
		local kind = KINDS[i]
		if want[kind] or (count == 0 and not FIXED[kind]) then Holds(owner, kind) end
	end
	return true
end

function Work.Release(owner, fresh)
	local mine = holds[owner]
	if not mine then return end
	holds[owner] = nil
	for _, kind in ipairs(KINDS) do
		if mine[kind] then
			-- Another owner may still hold it. Then it starts over once that one is done.
			if fresh then freshly[kind] = true end
			counts[kind] = counts[kind] - 1
			if counts[kind] == 0 then Turn(kind, false) end
		end
	end
end

function Work.Held(kind)
	if kind and (counts[kind] or 0) == 0 then return false end
	for owner, mine in pairs(holds) do
		if not kind or mine[kind] then return true, owner end
	end
	return false
end

-- Show a route

local shown                  -- the route that shows
local set = {}               -- { owner, route }, the last one shows
local ways = {}              -- tables that answer as Shy.Way does
local line = {}              -- the shown route as a way, where you are on it, and the yards to each point
local SETTER = "a route that is set"       -- holds the guide while one is

-- Reads a route's points as a way (the format is in ShyWay's Ground.lua).
local function Way(route)
	local points = route.points
	local n = #points / 3
	local way, yards = { n = n, up = {}, look = {}, fine = {}, lift = route.lift, drop = route.drop, close = true }, { 0 }
	for i = 1, n do
		local at = i * 3
		way[at - 2], way[at - 1], way[at] = points[at - 2], points[at - 1], route.water ~= nil and route.water[i] == true
		way.up[i], way.look[i], way.fine[i] = points[at] or nil, route.look and route.look[i] or 0, true
		if i > 1 then
			yards[i] = yards[i - 1] + math.sqrt((way[at - 2] - way[at - 5]) ^ 2 + (way[at - 1] - way[at - 4]) ^ 2)
		end
	end
	way.yards = yards[n]
	way.seconds = route.seconds or yards[n] / FOOT
	return way, yards
end

-- The distance from a place to the stretch that ends at point `to`.
local function Stretch(way, to, north, west)
	local an, aw = way[to * 3 - 5], way[to * 3 - 4]
	local dn, dw = way[to * 3 - 2] - an, way[to * 3 - 1] - aw
	local long = dn * dn + dw * dw
	local t = long > 0 and math.max(0, math.min(1, ((north - an) * dn + (west - aw) * dw) / long)) or 0
	return math.sqrt((an + dn * t - north) ^ 2 + (aw + dw * t - west) ^ 2)
end

local function Nearest(from, to, north, west)
	local best, off = from, math.huge
	for point = from, to do
		local away = Stretch(line.way, point, north, west)
		if away < off then best, off = point, away end
	end
	return best, off
end

-- The point you're walking toward, and the yards you're off the route. It's looked for just ahead of the last answer, so
-- it doesn't jump where the route passes close to itself.
local function At(north, west)
	if not north then return line.at, 0 end
	if line.north == north and line.west == west then return line.at, line.off end
	local way, yards = line.way, line.yards
	local upTo = line.at
	while upTo < way.n and yards[upTo] - yards[line.at] < AHEAD do upTo = upTo + 1 end
	local at, off = Nearest(math.max(2, line.at - 1), upTo, north, west)
	if off > OFF then at, off = Nearest(2, way.n, north, west) end
	line.at, line.off, line.north, line.west = at, off, north, west
	return at, off
end

local function Ends(world, north, west)
	return world == shown.world and type(north) == "number" and (north - line.toNorth) ^ 2 + (west - line.toWest) ^ 2 <= ENDS * ENDS
end

-- The yards left along the route.
local function Left(north, west)
	local at = At(north, west)
	local way, yards = line.way, line.yards
	return yards[way.n] - yards[at] + math.sqrt((way[at * 3 - 2] - north) ^ 2 + (way[at * 3 - 1] - west) ^ 2)
end

-- What a Shy.Way table answers while a route is set. Places other than its end are still answered by the real functions.
local function Answers(way)
	local was = { Trail = way.Trail, Trailed = way.Trailed, Trailing = way.Trailing, Ask = way.Ask }
	way.Trail = function(world, north, west, toNorth, toWest, ...)
		if Ends(world, toNorth, toWest) then return line.way, (At(north, west)) end
		return was.Trail(world, north, west, toNorth, toWest, ...)
	end
	way.Trailed = function(world, toNorth, toWest, north, west)
		if Ends(world, toNorth, toWest) then return line.way, (At(north, west)) end
		return was.Trailed(world, toNorth, toWest, north, west)
	end
	way.Trailing = function(world, toNorth, toWest, north, west)
		if Ends(world, toNorth, toWest) then return false end
		return was.Trailing(world, toNorth, toWest, north, west)
	end
	way.Ask = function(world, north, west, toNorth, toWest, ...)
		if Ends(world, toNorth, toWest) and select(2, At(north, west)) <= OFF then
			return line.way.seconds * Left(north, west) / math.max(line.way.yards, 1), 1
		end
		return was.Ask(world, north, west, toNorth, toWest, ...)
	end
	return was
end

function Work.Ways(way)
	ways[#ways + 1] = { way = way }
end

local function Show()
	local top = set[#set]
	local route = top and top.route or nil
	if route == shown then return end
	local had = shown ~= nil
	shown = route
	if route then
		local way, yards = Way(route)
		line = { way = way, yards = yards, at = 2, off = 0, toNorth = way[way.n * 3 - 2], toWest = way[way.n * 3 - 1] }
		if not had then
			-- The guide stops, or it would show another route within a moment.
			Holds(SETTER, "guide")
			for _, each in ipairs(ways) do each.was = Answers(each.way) end
		end
	else
		for _, each in ipairs(ways) do
			for name, fn in pairs(each.was or {}) do each.way[name] = fn end
			each.was = nil
		end
	end
	for _, kind in ipairs(KINDS) do
		for _, spec in ipairs(specs[kind]) do Call(spec.show, route) end
	end
	if not route then Work.Release(SETTER, true) end
end

-- The zone map a map belongs to: itself, or for a cave, a floor or a city district the zone around it.
local function ZoneOf(map)
	for _ = 1, 5 do
		local info = map and map > 0 and Shy.MapInfo(map)
		if not info then return nil end
		if info.mapType <= Enum.UIMapType.Zone then return map end
		map = info.parentMapID
	end
	return map
end

local function Zone()
	return ZoneOf(C_Map.GetBestMapForUnit("player"))
end

local function Number(value)
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function Checked(route)
	if type(route) ~= "table" then return false, "not a route" end
	if route.v ~= Work.VERSION then return false, "made for another version" end
	local points = route.points
	if type(points) ~= "table" or #points < 6 or #points % 3 ~= 0 then return false, "no points" end
	for i = 1, #points do
		local value = points[i]
		if not (Number(value) or (value == false and i % 3 == 0)) then return false, "a point isn't a place" end
	end
	if not Number(route.world) or not Number(route.zone) then return false, "no zone" end
	if route.step ~= nil and type(route.step) ~= "table" then return false, "not a step" end
	local world, north = Shy.Here()
	local zone = Zone()
	if not (world and north and zone) then return false, "your position isn't known" end
	if route.world ~= world or (ZoneOf(route.zone) or route.zone) ~= zone then return false, "from another zone" end
	return true
end
Work.Checked = Checked

local function Clear(owner)
	for i = #set, 1, -1 do
		if set[i].owner == owner then table.remove(set, i) end
	end
end

function Work.SetRoute(owner, route)
	if route == nil then
		Clear(owner)
		Show()
		return true
	end
	local ok, why = Owner(owner)
	if ok then ok, why = Checked(route) end
	if not ok then return false, why end
	Clear(owner)
	set[#set + 1] = { owner = owner, route = route }
	Show()
	return true
end

function Work.Route()
	local top = set[#set]
	if top then return top.route, top.owner end
	return nil
end

-- The yards left on the set route from a place, and the yards it's off the route.
function Work.RouteLeft(north, west)
	if not shown or not north then return nil end
	return Left(north, west), line.off
end

-- Work a route out ahead

local plans = {}             -- waiting or being worked out, in order
local planner = CreateFrame("Frame")
planner:Hide()

local function Finish(plan, route, why)
	plan.over = true
	for i = #plans, 1, -1 do
		if plans[i] == plan then table.remove(plans, i) end
	end
	local job = plan.job
	plan.job = nil
	if job then Call(job.End) end
	if plan.done then Call(plan.done, route, why) end
end

-- One turn of a plan. ms nil: all of it.
local function Go(plan, ms)
	if not plan.job then
		local start
		for _, spec in ipairs(specs.route) do start = start or spec.plan end
		if not start then return Finish(plan, nil, "ways are turned off") end
		local ok, job, why = pcall(start, plan.ask)
		if not ok then
			geterrorhandler()(job)
			return Finish(plan, nil, "error")
		end
		if not job then return Finish(plan, nil, why or "no way") end
		plan.job = job
	end
	local ok, over, route, why = pcall(plan.job.Step, ms)
	if not ok then
		geterrorhandler()(over)
		return Finish(plan, nil, "error")
	end
	if not over then return end
	if route then
		route.v, route.zone, route.step = Work.VERSION, plan.ask.zone, plan.ask.step
	end
	Finish(plan, route, not route and (why or "no way") or nil)
end

planner:SetScript("OnUpdate", Shy.Clocked("work: a route worked out ahead", function(self)
	local plan = plans[1]
	if plan then
		plan.frame = plan.frame + 1
		local frames = plan.ask.frames
		if frames and plan.frame >= frames then
			Go(plan, nil)
		else
			Go(plan, frames and HURRY_MS or PLAN_MS)
		end
	end
	if not plans[1] then self:Hide() end
end))

-- The zone map at a position, from the continent map around the player.
local function ZoneAt(world, north, west)
	local map = Zone()
	local mine, myNorth, myWest = Shy.Here()
	if world == mine and north == myNorth and west == myWest then return map end
	while map do
		local info = Shy.MapInfo(map)
		if not info then return nil end
		if info.mapType <= Enum.UIMapType.Continent then break end
		map = info.parentMapID
	end
	local x, y
	if map and map > 0 then x, y = Shy.Maps.ToMap(map, world, north, west) end
	if not x or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
	local info = C_Map.GetMapInfoAtPosition(map, x, y)
	return info and ZoneOf(info.mapID) or nil
end

local function Place(place, world)
	if type(place) ~= "table" or not Number(place.north) or not Number(place.west) then return nil end
	return { world = place.world or world, north = place.north, west = place.west, up = place.up, level = place.level }
end

-- Fills in what the caller left out. Returns nil and why if something is missing.
local function Asked(ask)
	local world, north, west = Shy.Here()
	local level = UnitLevel("player")
	local full = { level = ask.level, step = ask.step, now = ask.now, frames = ask.frames }
	full.from = Place(ask.from or { north = north, west = west }, world)
	if not full.from or not full.from.world then return nil, "no place to start from" end
	full.to = Place(ask.to, full.from.world)
	if ask.to and not full.to then return nil, "no place to go to" end
	if not (full.step and full.to) then
		if ask.level and ask.level ~= level then return nil, "name the step and its place for another level" end
		for _, spec in ipairs(specs.guide) do
			local step, to = Call(spec.lead)
			if step then
				-- A place without a step gets no text of the guide, which leads somewhere else.
				if not full.to then full.step, full.to = full.step or step, Place(to, full.from.world) end
				break
			end
		end
		if not full.to then return nil, "the guide has no place to go to" end
	end
	if full.level == level then full.level = nil end
	full.zone = ask.zone or ZoneAt(full.from.world, full.from.north, full.from.west)
	if not full.zone then return nil, "the zone isn't known" end
	return full
end

function Work.Plan(ask, done)
	local plan = { done = done, frame = 0 }
	function plan:Cancel()
		if self.over then return end
		self.done = nil
		Finish(self)
	end
	local full, why = Asked(ask or {})
	if not full then
		Finish(plan, nil, why)
		return plan
	end
	plan.ask = full
	if full.now then
		Go(plan, nil)
		return plan
	end
	plans[#plans + 1] = plan
	planner:Show()
	return plan
end

-- Wait until all is done

local function BusyWith(kind)
	if kind == "route" and plans[1] then return "a route ahead" end
	if counts[kind] > 0 then return nil end
	for _, spec in ipairs(specs[kind]) do
		local what = Call(spec.busy)
		if what then return what end
	end
end

function Work.Busy(kind)
	if kind then
		local what = specs[kind] and BusyWith(kind)
		if what then return kind, what end
		return nil
	end
	for _, each in ipairs(KINDS) do
		local what = BusyWith(each)
		if what then return each, what end
	end
	return nil
end

local waits = {}             -- { owner, fn, kind, quiet }. quiet: frames in a row without work
local waiter = CreateFrame("Frame")
waiter:Hide()
waiter:SetScript("OnUpdate", function(self)
	local ready
	for i = #waits, 1, -1 do
		local wait = waits[i]
		wait.quiet = Work.Busy(wait.kind) and 0 or wait.quiet + 1
		if wait.quiet >= 2 then
			table.remove(waits, i)
			ready = ready or {}
			table.insert(ready, 1, wait.fn)
		end
	end
	if not waits[1] then self:Hide() end
	for _, fn in ipairs(ready or {}) do Call(fn) end
end)

function Work.WhenReady(owner, fn, kind)
	local ok, why = Owner(owner)
	if not ok then return false, why end
	if kind and not specs[kind] then return false, "no such kind: " .. tostring(kind) end
	waits[#waits + 1] = { owner = owner, fn = fn, kind = kind, quiet = 0 }
	waiter:Show()
	return true
end

-- An owner is gone: its waits, its route and its holds go too.
function End(owner)
	for i = #waits, 1, -1 do
		if waits[i].owner == owner then table.remove(waits, i) end
	end
	Clear(owner)
	Show()
	Work.Release(owner)
end
Shy:On("SHY_SLEPT", End)

-- Join in

function Work.Kind(kind, spec)
	local list = specs[kind]
	if not list then error("Shy.Work.Kind: no kind " .. tostring(kind), 2) end
	list[#list + 1] = spec
	if counts[kind] > 0 then Call(spec.hold, true) end
	if shown then Call(spec.show, shown) end
	return spec
end

function Work.Frame(kind, frame, what)
	local run
	return Work.Kind(kind, {
		hold = function(on)
			if on then
				run = frame:GetScript("OnUpdate")
				frame:SetScript("OnUpdate", nil)
			elseif run then
				frame:SetScript("OnUpdate", run)
				run = nil
			end
		end,
		-- Hidden with its parent it does no work, so nobody should wait for it.
		busy = function()
			if not frame:IsVisible() then return nil end
			if type(what) == "function" then return what() end
			return what
		end,
	})
end

-- While held, Wake only notes that it was called.
function Work.Driver(kind, driver, what)
	local owed = false
	local function Note() owed = true end
	return Work.Kind(kind, {
		hold = function(on)
			if on then
				owed = driver:Awake()
				driver:Rest()
				driver.Wake = Note
			else
				driver.Wake = nil   -- the method of its metatable again
				if owed then driver:Wake() end
			end
		end,
		busy = function()
			if not (driver:Awake() and driver.frame:IsVisible()) then return nil end
			if type(what) == "function" then return what() end
			return what
		end,
	})
end

Work.Kind("paint", { busy = function() return Shy.Turns.Waiting() > 0 and "repaints" or nil end })
